import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/otp_api.dart';
import '../theme/app_theme.dart';
import '../widgets/code_field.dart';
import '../widgets/common.dart';

/// Shown to an email account until its email is confirmed.
///
/// Normally our server emails a 6-digit code (branded message) that is typed
/// here. If the mail service isn't set up, it falls back to Firebase's
/// confirmation link and checks for it every few seconds.
class VerifyEmailScreen extends StatefulWidget {
  final User user;
  final VoidCallback onVerified;
  const VerifyEmailScreen({super.key, required this.user, required this.onVerified});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> with WidgetsBindingObserver {
  static const _cooldown = 60;
  final codeCtrl = TextEditingController();
  bool _linkMode = false; // fallback: Firebase link
  bool _sending = true;
  bool _busy = false;
  Timer? _poll;
  Timer? _tick;
  int _wait = 0;
  bool _checking = false;
  String err = '';
  String ok = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sendCode(initial: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _linkMode) _check(silent: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tick?.cancel();
    codeCtrl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _tick?.cancel();
    setState(() => _wait = _cooldown);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  // ---------- code (normal) ----------

  Future<void> _sendCode({bool initial = false}) async {
    if (_wait > 0) return;
    setState(() {
      _sending = true;
      err = '';
      ok = '';
    });
    try {
      await OtpApi.emailSend('verify');
      if (!mounted) return;
      setState(() {
        _sending = false;
        if (!initial) ok = 'أرسلنا رمزاً جديداً إلى بريدك';
      });
      _startCooldown();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.reason == 'already') {
        await _check(silent: true);
        return;
      }
      if (e.reason == 'mail-off') {
        _switchToLink();
        return;
      }
      setState(() {
        _sending = false;
        err = e.message;
      });
    }
  }

  Future<void> _submitCode([String? value]) async {
    final code = (value ?? codeCtrl.text).trim();
    if (code.length != 6 || _busy) return;
    setState(() {
      _busy = true;
      err = '';
      ok = '';
    });
    try {
      await OtpApi.emailVerify(code);
      await widget.user.reload();
      // The ID token carries email_verified; refresh it for Firestore too.
      await FirebaseAuth.instance.currentUser?.getIdToken(true);
      widget.onVerified();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          err = e.message;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          err = 'حدث خطأ، حاول لاحقاً';
          _busy = false;
        });
      }
    }
  }

  // ---------- link (fallback) ----------

  void _switchToLink() {
    setState(() {
      _linkMode = true;
      _sending = false;
    });
    _sendLink(initial: true);
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check(silent: true));
  }

  Future<void> _sendLink({bool initial = false}) async {
    if (_wait > 0) return;
    setState(() {
      err = '';
      ok = '';
    });
    try {
      await widget.user.sendEmailVerification();
      if (!initial && mounted) setState(() => ok = 'أعدنا إرسال رابط التأكيد');
    } on FirebaseAuthException catch (e) {
      if (!initial && mounted) {
        setState(() => err = e.code == 'too-many-requests' ? 'محاولات كثيرة، انتظر قليلاً ثم أعد المحاولة' : 'تعذّر الإرسال، تحقق من اتصالك');
      }
    } catch (_) {}
    _startCooldown();
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;
    _checking = true;
    if (!silent) setState(() => err = '');
    try {
      await widget.user.reload();
      final fresh = FirebaseAuth.instance.currentUser;
      if (fresh != null && fresh.emailVerified) {
        _poll?.cancel();
        widget.onVerified();
        return;
      }
      if (!silent && mounted) setState(() => err = 'لم يتم التأكيد بعد. افتح الرابط في البريد ثم عد إلى هنا');
    } catch (_) {
      if (!silent && mounted) setState(() => err = 'تحقق من اتصالك بالإنترنت');
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.mark_email_unread_outlined, size: 64, color: colors.gold),
                  const SizedBox(height: 16),
                  Text('تأكيد البريد الإلكتروني',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: colors.text)),
                  const SizedBox(height: 10),
                  Text(_linkMode ? 'أرسلنا رابط تأكيد إلى' : 'أرسلنا رمزاً من 6 أرقام إلى',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: colors.textMuted)),
                  const SizedBox(height: 4),
                  Text(widget.user.email ?? '',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: colors.gold)),
                  const SizedBox(height: 10),
                  Text(
                    _linkMode
                        ? 'افتح البريد واضغط على الرابط، وسيتابع التطبيق تلقائياً.\nإن لم تجده فتحقق من مجلد الرسائل غير المرغوب فيها (Spam).'
                        : 'اكتب الرمز هنا لتأكيد بريدك.\nإن لم تجده فتحقق من مجلد الرسائل غير المرغوب فيها (Spam).',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, height: 1.6, color: colors.textSoft),
                  ),
                  const SizedBox(height: 20),
                  if (err.isNotEmpty) MessageBanner(text: err),
                  if (ok.isNotEmpty) MessageBanner(text: ok, isError: false),
                  if (_linkMode)
                    PrimaryButton(label: 'أكّدت بريدي', onPressed: () => _check(), loading: false, colors: colors)
                  else if (_sending)
                    Center(child: Padding(padding: const EdgeInsets.all(12), child: CircularProgressIndicator(color: colors.gold)))
                  else ...[
                    CodeField(controller: codeCtrl, colors: colors, onCompleted: _submitCode),
                    const SizedBox(height: 14),
                    PrimaryButton(label: 'تأكيد', onPressed: () => _submitCode(), loading: _busy, colors: colors),
                  ],
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _wait > 0 || _sending ? null : () => _linkMode ? _sendLink() : _sendCode(),
                    child: Text(
                      _wait > 0 ? 'إعادة الإرسال بعد $_wait ث' : (_linkMode ? 'إعادة إرسال الرابط' : 'إعادة إرسال الرمز'),
                      style: TextStyle(color: _wait > 0 ? colors.textMuted : colors.gold, fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    child: Text('استخدام بريد آخر / تسجيل خروج', style: TextStyle(color: colors.textMuted, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
