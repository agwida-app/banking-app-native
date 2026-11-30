import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/otp_api.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

enum PhoneOtpPurpose {
  /// New account: confirm the phone number and attach it to the account.
  link,

  /// Forgot password: sign in with a code sent to the account's phone, then
  /// choose a new password.
  reset,

  /// Sign-up with a phone number: the code confirms the number, then the
  /// account is created (name and password come from the sign-up form).
  register,
}

/// Sends a 6-digit SMS code (through our server and the Libyan SMS
/// provider) and checks it.
class PhoneOtpScreen extends StatefulWidget {
  final PhoneOtpPurpose purpose;

  /// Called after success. For [PhoneOtpPurpose.link] when used inside the
  /// gate; when pushed as a page it pops with `true` instead.
  final VoidCallback? onDone;

  /// For [PhoneOtpPurpose.register]: details from the sign-up form.
  final String? phone;
  final String? name;
  final String? password;
  const PhoneOtpScreen({super.key, required this.purpose, this.onDone, this.phone, this.name, this.password});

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
  int _wait = 0;
  Timer? _tick;
  bool loading = false;
  String err = '';

  bool get _isReset => widget.purpose == PhoneOtpPurpose.reset;
  bool get _isRegister => widget.purpose == PhoneOtpPurpose.register;
  String get _purpose => _isReset ? 'reset' : (_isRegister ? 'register' : 'link');

  @override
  void initState() {
    super.initState();
    // Number already known (sign-up, or reset from settings): send right away.
    if ((_isRegister || _isReset) && widget.phone != null) {
      phoneCtrl.text = widget.phone!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _sendCode());
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    phoneCtrl.dispose();
    codeCtrl.dispose();
    passCtrl.dispose();
    confirmCtrl.dispose();
    super.dispose();
  }

  String _msg(Object e) => e is ApiException ? e.message : 'حدث خطأ، حاول لاحقاً';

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
    try {
      _phone = await OtpApi.send(phone, _purpose);
      if (!mounted) return;
      setState(() {
        step = 'code';
        loading = false;
        if (resend) codeCtrl.clear();
      });
      _startCooldown();
    } catch (e) {
      if (mounted) {
        setState(() {
          err = _msg(e);
          loading = false;
        });
      }
    }
  }

  Future<void> _submitCode() async {
    if (loading) return;
    final code = codeCtrl.text.trim();
    if (code.length != 6) {
      setState(() => err = 'أدخل الرمز المكوّن من 6 أرقام');
      return;
    }
    if (_isReset) {
      // The code is checked together with the new password in one request.
      setState(() {
        err = '';
        step = 'password';
      });
      return;
    }
    setState(() {
      err = '';
      loading = true;
    });
    if (_isRegister) {
      await _register(code);
      return;
    }
    try {
      await OtpApi.verifyLink(_phone!, code);
      await FirebaseAuth.instance.currentUser?.reload();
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

  /// Creates the phone account, signs in and starts the free trial.
  Future<void> _register(String code) async {
    final name = widget.name ?? '';
    String email;
    try {
      email = await OtpApi.verifyRegister(_phone!, code, name, widget.password ?? '');
    } catch (e) {
      if (mounted) {
        setState(() {
          err = _msg(e);
          loading = false;
        });
      }
      return;
    }
    registrationInProgress.value = true;
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: widget.password ?? '');
      final u = cred.user;
      if (u != null) {
        touchProfile(u, name: name);
        try {
          await startFreeTrial(u, name).timeout(const Duration(seconds: 10));
        } catch (_) {}
      }
    } catch (_) {
      // The account exists; signing in can be done from the sign-in screen.
    } finally {
      registrationInProgress.value = false;
    }
    _finish();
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
    String? email;
    try {
      email = await OtpApi.verifyReset(_phone!, codeCtrl.text.trim(), passCtrl.text);
    } catch (e) {
      // Most failures are about the code: go back so it can be fixed.
      if (mounted) {
        setState(() {
          err = _msg(e);
          loading = false;
          step = 'code';
        });
      }
      return;
    }
    try {
      if (email != null) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: passCtrl.text);
      }
    } catch (_) {
      // The password was changed; signing in can still be done by hand.
    }
    _finish();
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
                : _isRegister
                    // The number came from the sign-up form: go back to it.
                    ? () => Navigator.of(context).pop(false)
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
