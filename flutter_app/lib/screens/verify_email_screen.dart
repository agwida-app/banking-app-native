import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// Shown to a new account until its email is confirmed. Firebase emails a
/// confirmation link; this screen checks for it every few seconds (and when
/// the user taps "I confirmed"), so it moves on by itself once confirmed.
class VerifyEmailScreen extends StatefulWidget {
  final User user;
  final VoidCallback onVerified;
  const VerifyEmailScreen({super.key, required this.user, required this.onVerified});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> with WidgetsBindingObserver {
  static const _cooldown = 60;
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
    _send(initial: true);
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check(silent: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the mail app is the usual moment it gets confirmed.
    if (state == AppLifecycleState.resumed) _check(silent: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _send({bool initial = false}) async {
    if (_wait > 0) return;
    setState(() {
      err = '';
      ok = '';
    });
    try {
      await widget.user.sendEmailVerification();
      if (!initial && mounted) setState(() => ok = 'أعدنا إرسال رابط التأكيد');
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      // On first open the email may already have been sent a moment ago.
      if (!initial) {
        setState(() => err = e.code == 'too-many-requests' ? 'محاولات كثيرة، انتظر قليلاً ثم أعد المحاولة' : 'تعذّر الإرسال، تحقق من اتصالك');
      }
    } catch (_) {}
    _startCooldown();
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
                  Text('أرسلنا رابط تأكيد إلى',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: colors.textMuted)),
                  const SizedBox(height: 4),
                  Text(widget.user.email ?? '',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: colors.gold)),
                  const SizedBox(height: 10),
                  Text('افتح البريد واضغط على الرابط، وسيتابع التطبيق تلقائياً.\nإن لم تجده فتحقق من مجلد الرسائل غير المرغوب فيها (Spam).',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.6, color: colors.textSoft)),
                  const SizedBox(height: 20),
                  if (err.isNotEmpty) MessageBanner(text: err),
                  if (ok.isNotEmpty) MessageBanner(text: ok, isError: false),
                  PrimaryButton(label: 'أكّدت بريدي', onPressed: () => _check(), loading: false, colors: colors),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _wait > 0 ? null : () => _send(),
                    child: Text(_wait > 0 ? 'إعادة الإرسال بعد $_wait ث' : 'إعادة إرسال الرابط',
                        style: TextStyle(color: _wait > 0 ? colors.textMuted : colors.gold, fontSize: 13)),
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
