import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_gate.dart' show adminUid;
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'auth_screen.dart' show whatsappUrl;
import 'legal_screen.dart';
import '../services/user_service.dart' show isPhoneAccount, phoneAccountDomain;
import 'phone_otp_screen.dart';
import '../widgets/responsive.dart';
import 'email_reset_screen.dart';
import '../services/otp_api.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController nameCtrl;
  final currentPwCtrl = TextEditingController();
  final newPwCtrl = TextEditingController();
  final confirmPwCtrl = TextEditingController();

  bool savingName = false;
  bool savingPassword = false;
  String? nameMsg;
  bool nameMsgIsError = false;
  String? pwMsg;
  bool pwMsgIsError = false;
  bool profileOpen = false;
  bool passwordOpen = false;

  @override
  void initState() {
    super.initState();
    nameCtrl = TextEditingController(text: FirebaseAuth.instance.currentUser?.displayName ?? '');
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    currentPwCtrl.dispose();
    newPwCtrl.dispose();
    confirmPwCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    if (nameCtrl.text.trim().isEmpty) {
      setState(() {
        nameMsg = 'أدخل الاسم';
        nameMsgIsError = true;
      });
      return;
    }
    setState(() {
      savingName = true;
      nameMsg = null;
    });
    try {
      await FirebaseAuth.instance.currentUser?.updateDisplayName(nameCtrl.text.trim());
      setState(() {
        nameMsg = 'تم حفظ الاسم';
        nameMsgIsError = false;
      });
    } catch (_) {
      setState(() {
        nameMsg = 'تعذّر حفظ الاسم، حاول مرة أخرى';
        nameMsgIsError = true;
      });
    }
    if (mounted) setState(() => savingName = false);
  }

  Future<void> _changePassword() async {
    if (currentPwCtrl.text.isEmpty) {
      setState(() {
        pwMsg = 'أدخل كلمة المرور الحالية';
        pwMsgIsError = true;
      });
      return;
    }
    if (newPwCtrl.text.length < 8) {
      setState(() {
        pwMsg = 'كلمة المرور الجديدة 8 أحرف على الأقل';
        pwMsgIsError = true;
      });
      return;
    }
    if (newPwCtrl.text != confirmPwCtrl.text) {
      setState(() {
        pwMsg = 'كلمتا المرور غير متطابقتان';
        pwMsgIsError = true;
      });
      return;
    }
    setState(() {
      savingPassword = true;
      pwMsg = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final cred = EmailAuthProvider.credential(email: user.email!, password: currentPwCtrl.text);
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPwCtrl.text);
      currentPwCtrl.clear();
      newPwCtrl.clear();
      confirmPwCtrl.clear();
      setState(() {
        pwMsg = 'تم تغيير كلمة المرور';
        pwMsgIsError = false;
      });
    } on FirebaseAuthException catch (e) {
      const m = {
        'wrong-password': 'كلمة المرور الحالية غير صحيحة',
        'invalid-credential': 'كلمة المرور الحالية غير صحيحة',
        'too-many-requests': 'محاولات كثيرة، حاول لاحقاً',
        'network-request-failed': 'تحقق من اتصالك بالإنترنت',
        'weak-password': 'كلمة المرور ضعيفة',
      };
      setState(() {
        pwMsg = m[e.code] ?? 'تعذّر تغيير كلمة المرور';
        pwMsgIsError = true;
      });
    }
    if (mounted) setState(() => savingPassword = false);
  }

  /// Forgot the current password while signed in: a code to the account's
  /// email (or phone), then a new password — no current password needed.
  Future<void> _forgotPassword() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final email = isPhoneAccount(user) ? null : user.email;
    void show(String m, {bool error = true}) {
      if (!mounted) return;
      setState(() {
        pwMsg = m;
        pwMsgIsError = error;
        savingPassword = false;
      });
    }

    setState(() {
      pwMsg = null;
      savingPassword = true;
    });
    if (email != null && email.isNotEmpty) {
      try {
        await OtpApi.emailSend('reset', email: email);
        if (!mounted) return;
        setState(() => savingPassword = false);
        final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => EmailResetScreen(email: email)));
        if (done == true) {
          currentPwCtrl.clear();
          newPwCtrl.clear();
          confirmPwCtrl.clear();
          show('تم تعيين كلمة المرور الجديدة', error: false);
        }
      } on ApiException catch (e) {
        if (e.reason != 'mail-off') return show(e.message);
        try {
          await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
          show('أرسلنا رابط إعادة التعيين إلى بريدك', error: false);
        } catch (_) {
          show('تعذّر الإرسال، حاول لاحقاً');
        }
      } catch (_) {
        show('تحقق من اتصالك بالإنترنت');
      }
      return;
    }
    final phone = user.phoneNumber;
    setState(() => savingPassword = false);
    if (phone == null || phone.isEmpty) return show('لا يوجد بريد أو رقم مرتبط بحسابك، تواصل مع الدعم');
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PhoneOtpScreen(purpose: PhoneOtpPurpose.reset, phone: phone)),
    );
  }

  Future<void> _deleteAllOwned(FirebaseFirestore db, String collection, String uid) async {
    while (true) {
      final snap = await db.collection(collection).where('uid', isEqualTo: uid).limit(400).get();
      if (snap.docs.isEmpty) return;
      final batch = db.batch();
      for (final d in snap.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  Future<void> _deleteAccount() async {
    final password = await showDialog<String>(context: context, builder: (_) => const _DeleteAccountDialog());
    if (password == null || !mounted) return;

    final rootNav = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
    );
    var failed = '';
    try {
      final user = FirebaseAuth.instance.currentUser!;
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: password));
      final db = FirebaseFirestore.instance;
      // Keep the redeemed-code record (so a code can't be reused) but strip
      // the personal data from it.
      final subs = await db.collection('subscriptions').where('usedBy', isEqualTo: user.uid).get();
      for (final d in subs.docs) {
        await d.reference.update({'usedByEmail': null, 'devices': {}});
      }
      for (final c in ['clients', 'ledgerEntries', 'ledgerPeople']) {
        await _deleteAllOwned(db, c, user.uid);
      }
      for (final path in ['users/${user.uid}', 'registeredUsers/${user.uid}']) {
        try {
          await db.doc(path).delete();
        } catch (_) {}
      }
      await user.delete();
    } on FirebaseAuthException catch (e) {
      failed = (e.code == 'wrong-password' || e.code == 'invalid-credential')
          ? 'كلمة المرور غير صحيحة'
          : (e.code == 'network-request-failed' ? 'تحقق من اتصالك بالإنترنت' : 'تعذّر حذف الحساب، حاول مرة أخرى');
    } catch (_) {
      failed = 'تعذّر حذف الحساب، حاول مرة أخرى';
    }
    rootNav.pop();
    if (failed.isNotEmpty) messenger.showSnackBar(SnackBar(content: Text(failed)));
  }

  Widget _legalRow(AppColors colors, IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 18, color: colors.textSoft),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: TextStyle(color: colors.text, fontSize: 14))),
            Icon(Icons.chevron_left, size: 20, color: colors.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(
    AppColors colors, {
    required String title,
    required IconData icon,
    required List<Widget> children,
    bool? expanded,
    VoidCallback? onToggle,
  }) {
    final collapsible = onToggle != null;
    final isOpen = expanded ?? true;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: colors.borderSoft)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: colors.gold),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: TextStyle(color: colors.text, fontSize: 14, fontWeight: FontWeight.w700))),
                if (collapsible)
                  AnimatedRotation(
                    turns: isOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.keyboard_arrow_down, size: 20, color: colors.textMuted),
                  ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: !isOpen
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 14),
                      ...children,
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _linkRow(AppColors colors,
      {required IconData icon,
      required String label,
      required String? value,
      required String actionLabel,
      required VoidCallback onAction}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration:
          BoxDecoration(color: colors.inputBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: colors.inputBorder)),
      child: Row(
        children: [
          Icon(icon, size: 20, color: value == null ? colors.textMuted : colors.gold),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11.5, color: colors.textSoft)),
                const SizedBox(height: 2),
                Text(value ?? 'غير مربوط',
                    textDirection: value == null ? null : TextDirection.ltr,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: value == null ? colors.textMuted : colors.text)),
              ],
            ),
          ),
          if (value != null)
            Icon(Icons.verified_rounded, size: 18, color: kGreen)
          else
            TextButton(
                onPressed: onAction,
                child: Text(actionLabel, style: TextStyle(color: colors.gold, fontSize: 12.5, fontWeight: FontWeight.w800))),
        ],
      ),
    );
  }

  /// Phone account adds an email: Firebase sends a link to the new address
  /// and switches the account's email once it is opened.
  Future<void> _linkEmail(User user) async {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final colors = context.read<ThemeController>().colors;
    String err = '';
    bool busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('ربط بريد إلكتروني'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ThemedField(
                  label: 'البريد الإلكتروني',
                  controller: emailCtrl,
                  colors: colors,
                  hint: 'example@mail.com',
                  keyboardType: TextInputType.emailAddress),
              ThemedField(label: 'كلمة المرور الحالية', controller: passCtrl, colors: colors, hint: '••••••••', obscure: true),
              if (err.isNotEmpty) MessageBanner(text: err),
            ],
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('إلغاء')),
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      final email = emailCtrl.text.trim();
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) || email.endsWith('@$phoneAccountDomain')) {
                        setD(() => err = 'البريد غير صالح');
                        return;
                      }
                      setD(() {
                        busy = true;
                        err = '';
                      });
                      try {
                        await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: passCtrl.text));
                        await user.verifyBeforeUpdateEmail(email);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showDialog<void>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('تحقق من بريدك'),
                              content: Text(
                                  'أرسلنا رابط تأكيد إلى $email.\nافتحه لإتمام الربط، وبعدها سجّل الدخول من جديد ببريدك أو برقم هاتفك.'),
                              actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('حسناً'))],
                            ),
                          );
                        }
                      } on FirebaseAuthException catch (e) {
                        setD(() {
                          busy = false;
                          err = switch (e.code) {
                            'invalid-credential' || 'wrong-password' => 'كلمة المرور غير صحيحة',
                            'email-already-in-use' => 'هذا البريد مستخدم في حساب آخر',
                            'invalid-email' => 'البريد غير صالح',
                            'too-many-requests' => 'محاولات كثيرة، حاول لاحقاً',
                            'network-request-failed' => 'تحقق من اتصالك بالإنترنت',
                            _ => 'تعذّر الربط، حاول لاحقاً',
                          };
                        });
                      }
                    },
              child: busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('إرسال رابط التأكيد'),
            ),
          ],
        ),
      ),
    );
    emailCtrl.dispose();
    passCtrl.dispose();
  }

  /// Email account adds a phone: confirmed by SMS code.
  Future<void> _linkPhone() async {
    final linked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const PhoneOtpScreen(purpose: PhoneOtpPurpose.link)),
    );
    await FirebaseAuth.instance.currentUser?.reload();
    if (!mounted) return;
    setState(() {});
    if (linked == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم ربط رقم الهاتف، يمكنك الدخول به الآن')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    final user = FirebaseAuth.instance.currentUser;

    return Container(
      color: colors.bg,
      child: ReadableWidth(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Icon(Icons.settings_outlined, size: 20, color: colors.gold),
              const SizedBox(width: 6),
              Text('الإعدادات', style: TextStyle(color: colors.text, fontSize: 19, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 16),
          _sectionCard(
            colors,
            title: 'الملف الشخصي',
            icon: Icons.person_outline,
            expanded: profileOpen,
            onToggle: () => setState(() => profileOpen = !profileOpen),
            children: [
              if (user != null) ...[
                _linkRow(
                  colors,
                  icon: Icons.alternate_email_rounded,
                  label: 'البريد الإلكتروني',
                  value: isPhoneAccount(user) ? null : user.email,
                  actionLabel: 'ربط بريد إلكتروني',
                  onAction: () => _linkEmail(user),
                ),
                const SizedBox(height: 10),
                _linkRow(
                  colors,
                  icon: Icons.phone_iphone_rounded,
                  label: 'رقم الهاتف',
                  value: user.phoneNumber,
                  actionLabel: 'ربط رقم هاتف',
                  onAction: _linkPhone,
                ),
                const SizedBox(height: 6),
                Text('يمكنك الدخول واستعادة حسابك بأي منهما بعد ربطه.', style: TextStyle(fontSize: 11.5, color: colors.textMuted)),
                const SizedBox(height: 14),
              ],
              ThemedField(label: 'الاسم', controller: nameCtrl, colors: colors, hint: 'اسمك الكامل'),
              if (nameMsg != null) MessageBanner(text: nameMsg!, isError: nameMsgIsError),
              PrimaryButton(label: 'حفظ الاسم', colors: colors, loading: savingName, onPressed: _saveName),
            ],
          ),
          _sectionCard(
            colors,
            title: 'تغيير كلمة المرور',
            icon: Icons.lock_outline,
            expanded: passwordOpen,
            onToggle: () => setState(() => passwordOpen = !passwordOpen),
            children: [
              ThemedField(label: 'كلمة المرور الحالية', controller: currentPwCtrl, colors: colors, obscure: true),
              ThemedField(label: 'كلمة المرور الجديدة', controller: newPwCtrl, colors: colors, obscure: true),
              ThemedField(label: 'تأكيد كلمة المرور الجديدة', controller: confirmPwCtrl, colors: colors, obscure: true),
              if (pwMsg != null) MessageBanner(text: pwMsg!, isError: pwMsgIsError),
              PrimaryButton(label: 'تغيير كلمة المرور', colors: colors, loading: savingPassword, onPressed: _changePassword),
              Center(
                child: TextButton(
                  onPressed: savingPassword ? null : _forgotPassword,
                  child: Text('نسيت كلمة المرور الحالية؟', style: TextStyle(color: colors.gold, fontSize: 13, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          _sectionCard(
            colors,
            title: 'الدعم',
            icon: Icons.support_agent_outlined,
            children: [
              Text('هل تواجه مشكلة أو لديك استفسار؟ تواصل معنا مباشرة.', style: TextStyle(color: colors.textMuted, fontSize: 12)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0x1A25D366),
                  side: const BorderSide(color: Color(0x4D25D366)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () => launchUrl(Uri.parse(whatsappUrl), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.chat_outlined, size: 18, color: kWhatsappText),
                label: const Text('تواصل مع خدمة العملاء عبر واتساب', style: TextStyle(color: kWhatsappText, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          _sectionCard(
            colors,
            title: 'قانوني',
            icon: Icons.gavel_outlined,
            children: [
              _legalRow(colors, Icons.privacy_tip_outlined, 'سياسة الخصوصية', () => openLegal(context, LegalKind.privacy)),
              Divider(height: 1, color: colors.borderSoft),
              _legalRow(colors, Icons.description_outlined, 'شروط الاستخدام', () => openLegal(context, LegalKind.terms)),
            ],
          ),
          if (user != null && user.uid != adminUid)
            _sectionCard(
              colors,
              title: 'حذف الحساب',
              icon: Icons.delete_forever_outlined,
              children: [
                Text('يحذف حسابك وجميع بياناتك (العملاء ودفتر الحسابات) نهائياً ولا يمكن التراجع عنه.',
                    style: TextStyle(color: colors.textMuted, fontSize: 12, height: 1.6)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: kRed.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _deleteAccount,
                  icon: const Icon(Icons.delete_outline, size: 18, color: kRed),
                  label: const Text('حذف حسابي نهائياً', style: TextStyle(color: kRed, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
        ],
      )),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _pw = TextEditingController();

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    return AlertDialog(
      title: const Text('حذف الحساب نهائياً؟'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('سيُحذف حسابك وكل عملائك ودفتر حساباتك ولا يمكن استرجاعها. أدخل كلمة المرور للتأكيد.',
              style: TextStyle(fontSize: 13, height: 1.6, color: colors.textSoft)),
          const SizedBox(height: 14),
          ThemedField(label: 'كلمة المرور', controller: _pw, colors: colors, obscure: true),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        TextButton(
          onPressed: () {
            if (_pw.text.isEmpty) return;
            Navigator.pop(context, _pw.text);
          },
          child: const Text('حذف نهائياً', style: TextStyle(color: kRed, fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }
}
