import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/pay_now_card.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/offers_banner.dart';
import 'auth_screen.dart' show whatsappUrl;
import '../services/app_config.dart';
import '../widgets/price_tag.dart';

extension UserIdentity on User {
  /// A human-readable identity for a user — never null, unlike [User.email].
  String get identity => email ?? uid;
}

class ActivationScreen extends StatefulWidget {
  final User user;
  final String subStatus;
  final bool wasTrial;
  const ActivationScreen({super.key, required this.user, required this.subStatus, this.wasTrial = false});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final codeCtrl = TextEditingController();
  bool loading = false;
  int _failures = 0;
  DateTime? _lockedUntil;

  @override
  void dispose() {
    codeCtrl.dispose();
    super.dispose();
  }

  void _showMsg(String title, String msg) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(msg),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('حسناً'))],
      ),
    );
  }

  Future<void> _activate() async {
    final trimmed = codeCtrl.text.trim().toUpperCase();
    if (trimmed.isEmpty) {
      _showMsg('خطأ', 'أدخل كود التفعيل');
      return;
    }
    // Slows down code guessing from the app (the server enforces the real limit).
    if (_lockedUntil != null && DateTime.now().isBefore(_lockedUntil!)) {
      _showMsg('محاولات كثيرة', 'انتظر قليلاً ثم حاول مرة أخرى');
      return;
    }
    setState(() => loading = true);
    final db = FirebaseFirestore.instance;
    final user = widget.user;
    try {
      final ref = db.collection('subscriptions').doc(trimmed);
      final snap = await ref.get();
      if (!snap.exists) {
        if (++_failures >= 5) {
          _failures = 0;
          _lockedUntil = DateTime.now().add(const Duration(seconds: 60));
        }
        _showMsg('خطأ', 'الكود غير صحيح');
        setState(() => loading = false);
        return;
      }
      final data = snap.data()!;
      final usedBy = data['usedBy'] as String?;
      if (usedBy != null && usedBy != user.uid) {
        _showMsg('خطأ', 'هذا الكود مستخدم مسبقاً');
        setState(() => loading = false);
        return;
      }
      final expTs = data['expiresAt'] as Timestamp?;
      final exp = expTs?.toDate() ?? DateTime.now();
      if (exp.isBefore(DateTime.now())) {
        _showMsg('خطأ', 'هذا الكود منتهي الصلاحية');
        setState(() => loading = false);
        return;
      }

      await ref.update({
        'usedBy': user.uid,
        'usedAt': FieldValue.serverTimestamp(),
        'usedByEmail': user.identity,
      });
      _showMsg('تم التفعيل', 'مرحباً بك في إدارة بطاقاتك!');
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' && ++_failures >= 5) {
        _failures = 0;
        _lockedUntil = DateTime.now().add(const Duration(seconds: 60));
      }
      _showMsg('خطأ', e.code == 'unavailable' ? 'تحقق من اتصالك بالإنترنت ثم حاول مرة أخرى' : 'تعذّر تفعيل الكود، تأكد منه وحاول مرة أخرى');
    } catch (_) {
      _showMsg('خطأ', 'حدث خطأ غير متوقع، حاول مرة أخرى');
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
                    Icon(Icons.credit_card, size: 50, color: colors.gold),
                    const SizedBox(height: 12),
                    Text('تفعيل الاشتراك', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: colors.text)),
                    const SizedBox(height: 4),
                    Text(widget.user.identity, style: TextStyle(fontSize: 13, color: colors.textMuted)),
                    const SizedBox(height: 20),
                    if (widget.subStatus == 'expired')
                      MessageBanner(text: widget.wasTrial ? 'انتهت تجربتك المجانية — اشترك للمتابعة' : 'انتهى اشتراكك — جدّد للمتابعة'),
                    ValueListenableBuilder<AppConfig>(
                      valueListenable: appConfig,
                      builder: (context, cfg, _) => cfg.paymentsEnabled
                          ? Column(children: [
                              PayNowCard(colors: colors),
                              const SizedBox(height: 14),
                              Text('أو فعّل بكود (هدية أو اشتراك مدفوع مسبقاً)', style: TextStyle(fontSize: 12, color: colors.textMuted)),
                              const SizedBox(height: 10),
                            ])
                          : Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: colors.goldSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: colors.border)),
                        child: Column(
                          children: [
                            Text('الاشتراك السنوي', style: TextStyle(fontSize: 13, color: colors.textSoft, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            PriceTag(colors: colors, size: 24, showPeriod: true, alignment: MainAxisAlignment.center),
                            const SizedBox(height: 4),
                            Text('احصل على كود التفعيل عبر واتساب ثم أدخله هنا', style: TextStyle(fontSize: 12, color: colors.textMuted)),
                          ],
                        ),
                      ),
                    ),
                    OffersBanner(colors: colors),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: colors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ThemedField(
                            label: 'كود التفعيل *',
                            controller: codeCtrl,
                            colors: colors,
                            hint: 'XXXXXXXX',
                            capitalization: TextCapitalization.characters,
                          ),
                          const SizedBox(height: 4),
                          PrimaryButton(label: 'تفعيل الاشتراك', onPressed: _activate, loading: loading, colors: colors),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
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
                    const SizedBox(height: 14),
                    TextButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child:
                          Text('تسجيل خروج', style: TextStyle(color: colors.textMuted, fontSize: 13, decoration: TextDecoration.underline)),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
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
}
