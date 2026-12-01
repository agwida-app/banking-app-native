import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/otp_api.dart';
import '../theme/app_theme.dart';
import '../widgets/code_field.dart';
import '../widgets/common.dart';

/// Forgotten password by email code: the code was just sent to [email];
/// type it, choose a new password, and you're signed in.
class EmailResetScreen extends StatefulWidget {
  final String email;
  const EmailResetScreen({super.key, required this.email});

  @override
  State<EmailResetScreen> createState() => _EmailResetScreenState();
}

class _EmailResetScreenState extends State<EmailResetScreen> {
  static const _cooldown = 60;
  final codeCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool loading = false;
  String err = '';
  String ok = '';
  int _wait = _cooldown;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    _tick?.cancel();
    codeCtrl.dispose();
    passCtrl.dispose();
    confirmCtrl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _tick?.cancel();
    _wait = _cooldown;
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _resend() async {
    setState(() {
      err = '';
      ok = '';
    });
    try {
      await OtpApi.emailSend('reset', email: widget.email);
      if (mounted) setState(() => ok = 'أرسلنا رمزاً جديداً');
      _startCooldown();
    } on ApiException catch (e) {
      if (mounted) setState(() => err = e.message);
    }
  }

  Future<void> _save() async {
    if (codeCtrl.text.trim().length != 6) {
      setState(() => err = 'أدخل الرمز المكوّن من 6 أرقام');
      return;
    }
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
      ok = '';
      loading = true;
    });
    try {
      final email = await OtpApi.emailReset(widget.email, codeCtrl.text.trim(), passCtrl.text) ?? widget.email;
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: passCtrl.text);
      } catch (_) {}
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          err = e.message;
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.bg,
        foregroundColor: colors.text,
        elevation: 0,
        title: const Text('استعادة كلمة المرور', style: TextStyle(fontSize: 16)),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.lock_reset, size: 60, color: colors.gold),
                  const SizedBox(height: 12),
                  Text('إن كان هذا البريد مسجّلاً لدينا فسيصله رمز من 6 أرقام:',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: colors.textMuted)),
                  const SizedBox(height: 4),
                  Text(widget.email,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: colors.gold)),
                  const SizedBox(height: 18),
                  if (err.isNotEmpty) MessageBanner(text: err),
                  if (ok.isNotEmpty) MessageBanner(text: ok, isError: false),
                  CodeField(controller: codeCtrl, colors: colors),
                  const SizedBox(height: 14),
                  ThemedField(label: 'كلمة المرور الجديدة', controller: passCtrl, colors: colors, hint: '••••••••', obscure: true),
                  ThemedField(label: 'تأكيد كلمة المرور', controller: confirmCtrl, colors: colors, hint: '••••••••', obscure: true),
                  PrimaryButton(label: 'حفظ والدخول', onPressed: _save, loading: loading, colors: colors),
                  TextButton(
                    onPressed: _wait > 0 ? null : _resend,
                    child: Text(_wait > 0 ? 'إعادة الإرسال بعد $_wait ث' : 'إعادة إرسال الرمز',
                        style: TextStyle(color: _wait > 0 ? colors.textMuted : colors.gold, fontSize: 13)),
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
