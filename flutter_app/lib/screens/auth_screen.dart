import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_client.dart';
import '../services/otp_api.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'legal_screen.dart';
import 'email_reset_screen.dart';
import 'phone_otp_screen.dart';
import '../services/app_config.dart';

/// Support WhatsApp link (number set by the owner in the admin panel).
String get whatsappUrl => appConfig.value.whatsappUrl;

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  String tab = 'login';
  bool resetMode = false;
  final nameCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  String err = '';
  String ok = '';
  bool loading = false;
  bool agreed = false;
  // Sign in / sign up with a phone number instead of an email.
  bool byPhone = false;
  final phoneCtrl = TextEditingController();

  @override
  void dispose() {
    nameCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
    phoneCtrl.dispose();
    super.dispose();
  }

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static const _errorMessages = {
    'invalid-credential': 'البريد أو كلمة المرور غير صحيحة',
    'email-already-in-use': 'البريد مسجل مسبقا',
    'weak-password': 'كلمة المرور ضعيفة (8 أحرف على الأقل)',
    'network-request-failed': 'تحقق من اتصالك بالإنترنت',
    'invalid-email': 'البريد غير صالح',
    'too-many-requests': 'محاولات كثيرة، حاول لاحقاً',
  };

  Future<void> _submit() async {
    setState(() {
      err = '';
      ok = '';
      loading = true;
    });
    if (byPhone) {
      await _submitPhone();
      if (mounted) setState(() => loading = false);
      return;
    }

    if (tab == 'register') {
      if (nameCtrl.text.trim().isEmpty || emailCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) {
        setState(() {
          err = 'يرجى ملء جميع الحقول';
          loading = false;
        });
        return;
      }
      if (!_emailRe.hasMatch(emailCtrl.text.trim())) {
        setState(() {
          err = 'البريد غير صالح';
          loading = false;
        });
        return;
      }
      if (passCtrl.text.length < 8) {
        setState(() {
          err = 'كلمة المرور 8 أحرف على الأقل';
          loading = false;
        });
        return;
      }
      if (!agreed) {
        setState(() {
          err = 'يجب الموافقة على سياسة الخصوصية وشروط الاستخدام';
          loading = false;
        });
        return;
      }
    } else if (emailCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) {
      setState(() {
        err = 'يرجى ملء جميع الحقول';
        loading = false;
      });
      return;
    }

    try {
      if (tab == 'login') {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: emailCtrl.text.trim(),
          password: passCtrl.text,
        );
      } else {
        registrationInProgress.value = true;
        try {
          final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: emailCtrl.text.trim(),
            password: passCtrl.text,
          );
          final newUser = cred.user;
          if (newUser != null) {
            final name = nameCtrl.text.trim();
            await newUser.updateDisplayName(name);
            touchProfile(newUser, name: name);
            try {
              // Never let a failed trial grant block the sign-up itself.
              await startFreeTrial(newUser, name).timeout(const Duration(seconds: 10));
            } catch (_) {}
          }
        } finally {
          registrationInProgress.value = false;
        }
      }
    } on FirebaseAuthException catch (e) {
      // Unknown codes keep the code visible so a support screenshot says
      // what actually failed (e.g. a blocked API key or app check).
      if (mounted) setState(() => err = _errorMessages[e.code] ?? 'حدث خطأ (${e.code})');
    } catch (e) {
      if (mounted) setState(() => err = 'تعذّر تسجيل الدخول، تحقق من اتصالك ثم أعد المحاولة');
    }
    if (mounted) setState(() => loading = false);
  }

  /// Phone + password. Sign-up first confirms the number with an SMS code
  /// (the account is created only after that).
  Future<void> _submitPhone() async {
    final phone = normalizePhone(phoneCtrl.text);
    if (phone == null) {
      setState(() => err = 'أدخل رقم هاتف صحيح، مثل 0912345678');
      return;
    }
    if (tab == 'login') {
      if (passCtrl.text.isEmpty) {
        setState(() => err = 'أدخل كلمة المرور');
        return;
      }
      try {
        try {
          // Accounts created with this phone sign in through their alias.
          await FirebaseAuth.instance.signInWithEmailAndPassword(email: phoneAliasEmail(phone), password: passCtrl.text);
        } on FirebaseAuthException catch (e) {
          if (e.code != 'invalid-credential' && e.code != 'user-not-found' && e.code != 'wrong-password') rethrow;
          // A phone linked to an email account (or a phone account that added
          // an email): the server checks the password and returns a token.
          final d = await apiPost('auth/phone-login', {'phone': phone, 'password': passCtrl.text});
          await FirebaseAuth.instance.signInWithCustomToken(d['token'] as String);
        }
      } on ApiException catch (e) {
        setState(() => err = e.message);
      } on FirebaseAuthException catch (e) {
        setState(() => err = e.code == 'invalid-credential' || e.code == 'user-not-found' || e.code == 'wrong-password'
            ? 'رقم الهاتف أو كلمة المرور غير صحيحة'
            : (_errorMessages[e.code] ?? 'حدث خطأ'));
      }
      return;
    }
    if (nameCtrl.text.trim().isEmpty) {
      setState(() => err = 'أدخل اسمك الكامل');
      return;
    }
    if (passCtrl.text.length < 8) {
      setState(() => err = 'كلمة المرور 8 أحرف على الأقل');
      return;
    }
    if (!agreed) {
      setState(() => err = 'يجب الموافقة على سياسة الخصوصية وشروط الاستخدام');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PhoneOtpScreen(
        purpose: PhoneOtpPurpose.register,
        phone: phone,
        name: nameCtrl.text.trim(),
        password: passCtrl.text,
      ),
    ));
  }

  Future<void> _submitReset() async {
    setState(() {
      err = '';
      ok = '';
      loading = true;
    });
    if (emailCtrl.text.trim().isEmpty) {
      setState(() {
        err = 'أدخل بريدك';
        loading = false;
      });
      return;
    }
    // Normally: a 6-digit code by email, typed in the app. If the mail
    // service isn't set up yet, fall back to Firebase's reset link below.
    final email = emailCtrl.text.trim();
    try {
      await OtpApi.emailSend('reset', email: email);
      if (!mounted) return;
      setState(() => loading = false);
      final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => EmailResetScreen(email: email)));
      if (done == true && mounted) setState(() => resetMode = false);
      return;
    } on ApiException catch (e) {
      if (e.reason != 'mail-off') {
        if (mounted) {
          setState(() {
            err = e.message;
            loading = false;
          });
        }
        return;
      }
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: emailCtrl.text.trim());
      setState(() {
        // Same wording whether or not the address is registered, so this
        // form can't be used to find out which emails have accounts.
        ok = 'إن كان البريد مسجلاً لدينا فسيصلك رابط إعادة التعيين';
        resetMode = false;
      });
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-email') {
        setState(() => err = 'البريد غير صالح');
      } else if (e.code == 'network-request-failed') {
        setState(() => err = 'تحقق من اتصالك بالإنترنت');
      } else if (e.code == 'too-many-requests') {
        setState(() => err = 'محاولات كثيرة، حاول لاحقاً');
      } else {
        setState(() => ok = 'إن كان البريد مسجلاً لدينا فسيصلك رابط إعادة التعيين');
      }
    } catch (_) {
      setState(() => err = 'حدث خطأ، حاول لاحقاً');
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    final colors = theme.colors;

    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const AppLogo(size: 96),
                    const SizedBox(height: 12),
                    Text('إدارة بطاقاتك', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: colors.text)),
                    const SizedBox(height: 4),
                    Text('منصة آمنة ومتزامنة عبر جميع الأجهزة',
                        style: TextStyle(fontSize: 13, color: colors.textMuted), textAlign: TextAlign.center),
                    const SizedBox(height: 20),
                    Container(
                      constraints: const BoxConstraints(maxWidth: 420),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: colors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.border),
                      ),
                      child: resetMode ? _buildReset(colors) : _buildAuthForm(colors),
                    ),
                    const SizedBox(height: 16),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0x1A25D366),
                          side: const BorderSide(color: Color(0x4D25D366)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => launchUrl(Uri.parse(whatsappUrl), mode: LaunchMode.externalApplication),
                        child: const Text('تواصل مع خدمة العملاء عبر واتساب',
                            style: TextStyle(color: kWhatsappText, fontSize: 14, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _linkText(colors, 'سياسة الخصوصية', () => openLegal(context, LegalKind.privacy)),
                        Text('  ·  ', style: TextStyle(color: colors.textMuted)),
                        _linkText(colors, 'شروط الاستخدام', () => openLegal(context, LegalKind.terms)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                tooltip: 'تغيير الألوان',
                onPressed: theme.toggle,
                style: IconButton.styleFrom(backgroundColor: colors.card, side: BorderSide(color: colors.border)),
                icon: Icon(Icons.palette_outlined, color: colors.gold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthForm(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: colors.overlay, borderRadius: BorderRadius.circular(10)),
          child: Row(
            children: [
              _tabButton('login', 'تسجيل الدخول', colors),
              _tabButton('register', 'حساب جديد', colors),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (err.isNotEmpty) MessageBanner(text: err),
        if (ok.isNotEmpty) MessageBanner(text: ok, isError: false),
        _methodSwitch(colors),
        const SizedBox(height: 12),
        if (tab == 'register') ThemedField(label: 'الاسم الكامل', controller: nameCtrl, colors: colors, hint: 'اسمك الكامل'),
        if (byPhone)
          ThemedField(
            label: 'رقم الهاتف',
            controller: phoneCtrl,
            colors: colors,
            hint: '0912345678',
            keyboardType: TextInputType.phone,
          )
        else
          ThemedField(
            label: 'البريد الإلكتروني',
            controller: emailCtrl,
            colors: colors,
            hint: 'example@mail.com',
            keyboardType: TextInputType.emailAddress,
          ),
        ThemedField(label: 'كلمة المرور', controller: passCtrl, colors: colors, hint: '••••••••', obscure: true),
        if (tab == 'register') ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: Checkbox(
                    value: agreed,
                    activeColor: colors.gold,
                    onChanged: (v) => setState(() => agreed = v ?? false),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('أوافق على ', style: TextStyle(fontSize: 12, color: colors.textSoft)),
                      _linkText(colors, 'سياسة الخصوصية', () => openLegal(context, LegalKind.privacy)),
                      Text(' و', style: TextStyle(fontSize: 12, color: colors.textSoft)),
                      _linkText(colors, 'شروط الاستخدام', () => openLegal(context, LegalKind.terms)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 4),
        PrimaryButton(
          label: tab == 'login' ? 'تسجيل الدخول' : 'إنشاء حساب',
          onPressed: _submit,
          loading: loading,
          colors: colors,
        ),
        if (tab == 'login')
          TextButton(
            onPressed: () => setState(() {
              resetMode = true;
              err = '';
            }),
            child: Text('نسيت كلمة المرور؟',
                style: TextStyle(color: colors.gold, fontSize: 12, decoration: TextDecoration.underline)),
          ),
      ],
    );
  }

  Widget _buildReset(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('إعادة تعيين كلمة المرور', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: colors.gold)),
        const SizedBox(height: 4),
        Text('برمز على رقم هاتفك المسجّل، أو برابط على بريدك', style: TextStyle(fontSize: 12, color: colors.textMuted)),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'استعادة برمز على رقم الهاتف',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PhoneOtpScreen(purpose: PhoneOtpPurpose.reset)),
          ),
          loading: false,
          colors: colors,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(child: Divider(color: colors.border)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text('أو عبر البريد', style: TextStyle(fontSize: 12, color: colors.textMuted)),
              ),
              Expanded(child: Divider(color: colors.border)),
            ],
          ),
        ),
        if (err.isNotEmpty) MessageBanner(text: err),
        if (ok.isNotEmpty) MessageBanner(text: ok, isError: false),
        ThemedField(
          label: 'البريد الإلكتروني',
          controller: emailCtrl,
          colors: colors,
          hint: 'example@mail.com',
          keyboardType: TextInputType.emailAddress,
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.gold,
            side: BorderSide(color: colors.border),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: loading ? null : _submitReset,
          child: const Text('إرسال رمز إلى البريد'),
        ),
        TextButton(
          onPressed: () => setState(() {
            resetMode = false;
            err = '';
          }),
          child: Text('← العودة', style: TextStyle(color: colors.gold, fontSize: 12)),
        ),
      ],
    );
  }

  /// "بالبريد | برقم الهاتف" — which identifier to use.
  Widget _methodSwitch(AppColors colors) {
    Widget chip(bool phone, IconData icon, String label) {
      final sel = byPhone == phone;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() {
            byPhone = phone;
            err = '';
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: sel ? colors.goldSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: sel ? colors.gold : colors.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: sel ? colors.gold : colors.textMuted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: sel ? FontWeight.w800 : FontWeight.w500, color: sel ? colors.gold : colors.textMuted)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip(false, Icons.alternate_email_rounded, 'بالبريد'),
        const SizedBox(width: 8),
        chip(true, Icons.phone_iphone_rounded, 'برقم الهاتف'),
      ],
    );
  }

  Widget _linkText(AppColors colors, String text, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(text, style: TextStyle(fontSize: 12, color: colors.gold, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
      ),
    );
  }

  Widget _tabButton(String value, String label, AppColors colors) {
    final isSel = tab == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          tab = value;
          err = '';
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isSel ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          alignment: Alignment.center,
          child: Text(label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isSel ? colors.onPrimary : colors.textMuted,
              )),
        ),
      ),
    );
  }
}
