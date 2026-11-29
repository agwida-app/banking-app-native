import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

enum PhoneOtpPurpose {
  /// New account: confirm the phone number and attach it to the account.
  link,

  /// Forgot password: sign in with a code sent to the account's phone, then
  /// choose a new password.
  reset,
}

/// Sends a 6-digit SMS code with Firebase Phone Auth and checks it.
class PhoneOtpScreen extends StatefulWidget {
  final PhoneOtpPurpose purpose;

  /// Called after success. For [PhoneOtpPurpose.link] when used inside the
  /// gate; when pushed as a page it pops with `true` instead.
  final VoidCallback? onDone;
  const PhoneOtpScreen({super.key, required this.purpose, this.onDone});

  @override
  State<PhoneOtpScreen> createState() => _PhoneOtpScreenState();
}

class _PhoneOtpScreenState extends State<PhoneOtpScreen> {
  static const _cooldown = 60;

  final phoneCtrl = TextEditingController();
  final codeCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();

  // phone -> code -> (reset only) password -> done
  String step = 'phone';
  String? _phone;
  String? _verificationId;
  int? _resendToken;
  int _wait = 0;
  Timer? _tick;
  bool loading = false;
  String err = '';

  bool get _isReset => widget.purpose == PhoneOtpPurpose.reset;

  @override
  void dispose() {
    _tick?.cancel();
    phoneCtrl.dispose();
    codeCtrl.dispose();
    passCtrl.dispose();
    confirmCtrl.dispose();
    if (_isReset && step != 'done') _abandonReset();
    super.dispose();
  }

  /// Leaving the reset flow half-way must not leave the user signed in.
  void _abandonReset() {
    if (phoneResetInProgress) {
      phoneResetInProgress = false;
      if (step == 'password') FirebaseAuth.instance.signOut();
    }
  }

  static const _errors = {
    'invalid-phone-number': 'رقم الهاتف غير صحيح',
    'invalid-verification-code': 'الرمز غير صحيح',
    'session-expired': 'انتهت صلاحية الرمز، اطلب رمزاً جديداً',
    'too-many-requests': 'محاولات كثيرة، حاول لاحقاً',
    'quota-exceeded': 'تعذّر إرسال الرسائل حالياً، حاول لاحقاً',
    'network-request-failed': 'تحقق من اتصالك بالإنترنت',
    'credential-already-in-use': 'هذا الرقم مرتبط بحساب آخر',
    'provider-already-linked': 'تم ربط رقم هاتف بهذا الحساب مسبقاً',
    'weak-password': 'كلمة المرور ضعيفة (8 أحرف على الأقل)',
    'requires-recent-login': 'انتهت الجلسة، أعد المحاولة من البداية',
  };

  String _msg(Object e) => e is FirebaseAuthException ? (_errors[e.code] ?? 'حدث خطأ، حاول لاحقاً') : 'حدث خطأ، حاول لاحقاً';

  void _startCooldown() {
    _tick?.cancel();
    setState(() => _wait = _cooldown);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _sendCode({bool resend = false}) async {
    final phone = resend ? _phone : normalizePhone(phoneCtrl.text);
    if (phone == null) {
      setState(() => err = 'أدخل رقم هاتف صحيح، مثل 0912345678');
      return;
    }
    setState(() {
      err = '';
      loading = true;
    });
    _phone = phone;
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phone,
      forceResendingToken: resend ? _resendToken : null,
      timeout: const Duration(seconds: 60),
      // Android can sometimes read the SMS itself and finish without typing.
      verificationCompleted: (cred) => _useCredential(cred),
      verificationFailed: (e) {
        if (mounted) {
          setState(() {
            err = _msg(e);
            loading = false;
          });
        }
      },
      codeSent: (id, token) {
        if (!mounted) return;
        _verificationId = id;
        _resendToken = token;
        setState(() {
          step = 'code';
          loading = false;
        });
        _startCooldown();
      },
      codeAutoRetrievalTimeout: (id) => _verificationId = id,
    );
  }

  Future<void> _submitCode() async {
    final code = codeCtrl.text.trim();
    if (code.length != 6 || _verificationId == null) {
      setState(() => err = 'أدخل الرمز المكوّن من 6 أرقام');
      return;
    }
    await _useCredential(PhoneAuthProvider.credential(verificationId: _verificationId!, smsCode: code));
  }

  bool _busyWithCredential = false;

  Future<void> _useCredential(PhoneAuthCredential cred) async {
    if (_busyWithCredential || step == 'password' || step == 'done') return;
    _busyWithCredential = true;
    setState(() {
      err = '';
      loading = true;
    });
    try {
      if (_isReset) {
        phoneResetInProgress = true;
        final result = await FirebaseAuth.instance.signInWithCredential(cred);
        final u = result.user;
        final hasPassword = u?.providerData.any((p) => p.providerId == 'password') ?? false;
        if (u == null || result.additionalUserInfo?.isNewUser == true || !hasPassword) {
          // The number isn't attached to any account: remove what the
          // sign-in just created and say so.
          try {
            if (result.additionalUserInfo?.isNewUser == true) await u?.delete();
          } catch (_) {}
          await FirebaseAuth.instance.signOut();
          phoneResetInProgress = false;
          setState(() {
            err = 'هذا الرقم غير مرتبط بأي حساب';
            step = 'phone';
            loading = false;
          });
          return;
        }
        setState(() {
          step = 'password';
          loading = false;
        });
      } else {
        await FirebaseAuth.instance.currentUser!.linkWithCredential(cred);
        await FirebaseAuth.instance.currentUser!.reload();
        _finish();
      }
    } catch (e) {
      if (_isReset) {
        phoneResetInProgress = false;
      }
      if (mounted) {
        setState(() {
          err = _msg(e);
          loading = false;
        });
      }
    } finally {
      _busyWithCredential = false;
    }
  }

  Future<void> _savePassword() async {
    if (passCtrl.text.length < 8) {
      setState(() => err = 'كلمة المرور 8 أحرف على الأقل');
      return;
    }
    if (passCtrl.text != confirmCtrl.text) {
      setState(() => err = 'كلمتا المرور غير متطابقتين');
      return;
    }
    setState(() {
      err = '';
      loading = true;
    });
    try {
      final u = FirebaseAuth.instance.currentUser!;
      await u.updatePassword(passCtrl.text);
      phoneResetInProgress = false;
      // The gate skipped this while the sign-in was unconfirmed.
      touchProfile(u);
      _finish();
    } catch (e) {
      if (mounted) {
        setState(() {
          err = _msg(e);
          loading = false;
        });
      }
    }
  }

  void _finish() {
    if (!mounted) return;
    setState(() {
      step = 'done';
      loading = false;
    });
    if (widget.onDone != null) {
      widget.onDone!();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    final title = _isReset ? 'استعادة الحساب برقم الهاتف' : 'تأكيد رقم الهاتف';
    final pushed = widget.onDone == null;
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: pushed
          ? AppBar(backgroundColor: colors.bg, foregroundColor: colors.text, elevation: 0, title: Text(title, style: const TextStyle(fontSize: 16)))
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: fadeSlideTransition,
                child: KeyedSubtree(key: ValueKey(step), child: _body(colors, title, pushed)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppColors colors, String title, bool pushed) {
    final header = <Widget>[
      Icon(step == 'password' ? Icons.lock_reset : Icons.sms_outlined, size: 60, color: colors.gold),
      const SizedBox(height: 14),
      if (!pushed)
        Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: colors.text)),
      const SizedBox(height: 8),
    ];
    final banner = [if (err.isNotEmpty) MessageBanner(text: err)];

    switch (step) {
      case 'code':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ...header,
          Text('أدخل الرمز المرسل برسالة نصية إلى', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: colors.textMuted)),
          const SizedBox(height: 4),
          Text(_phone ?? '',
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: colors.gold)),
          const SizedBox(height: 18),
          ...banner,
          TextField(
            controller: codeCtrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: TextStyle(fontSize: 26, letterSpacing: 12, fontWeight: FontWeight.w800, color: colors.text),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••',
              hintStyle: TextStyle(color: colors.textMuted),
              filled: true,
              fillColor: colors.card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: colors.border)),
            ),
            onChanged: (v) {
              if (v.length == 6) _submitCode();
            },
          ),
          const SizedBox(height: 14),
          PrimaryButton(label: 'تأكيد', onPressed: _submitCode, loading: loading, colors: colors),
          TextButton(
            onPressed: _wait > 0 || loading ? null : () => _sendCode(resend: true),
            child: Text(_wait > 0 ? 'إعادة الإرسال بعد $_wait ث' : 'إعادة إرسال الرمز',
                style: TextStyle(color: _wait > 0 ? colors.textMuted : colors.gold, fontSize: 13)),
          ),
          TextButton(
            onPressed: loading
                ? null
                : () => setState(() {
                      step = 'phone';
                      err = '';
                      codeCtrl.clear();
                    }),
            child: Text('تغيير الرقم', style: TextStyle(color: colors.textMuted, fontSize: 12)),
          ),
        ]);
      case 'password':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ...header,
          Text('تم التحقق. اختر كلمة مرور جديدة', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: colors.textSoft)),
          const SizedBox(height: 18),
          ...banner,
          ThemedField(label: 'كلمة المرور الجديدة', controller: passCtrl, colors: colors, hint: '••••••••', obscure: true),
          ThemedField(label: 'تأكيد كلمة المرور', controller: confirmCtrl, colors: colors, hint: '••••••••', obscure: true),
          PrimaryButton(label: 'حفظ والدخول', onPressed: _savePassword, loading: loading, colors: colors),
        ]);
      default:
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ...header,
          Text(
            _isReset ? 'أدخل رقم الهاتف المرتبط بحسابك وسنرسل لك رمز تحقق' : 'أدخل رقم هاتفك وسنرسل لك رمز تحقق من 6 أرقام',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.6, color: colors.textSoft),
          ),
          const SizedBox(height: 18),
          ...banner,
          ThemedField(label: 'رقم الهاتف', controller: phoneCtrl, colors: colors, hint: '0912345678', keyboardType: TextInputType.phone),
          PrimaryButton(label: 'إرسال الرمز', onPressed: () => _sendCode(), loading: loading, colors: colors),
          if (!pushed)
            TextButton(
              onPressed: () => FirebaseAuth.instance.signOut(),
              child: Text('تسجيل خروج', style: TextStyle(color: colors.textMuted, fontSize: 12)),
            ),
        ]);
    }
  }
}
