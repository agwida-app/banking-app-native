import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../services/app_config.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/price_tag.dart';
import 'admin_common.dart';

/// Owner controls: price, discount, trial, payments, phone verification,
/// device limit, support number. Saved to Firestore `config/app`; the app
/// and the server read it from there (the server charges this price).
class AdminSettingsTab extends StatefulWidget {
  const AdminSettingsTab({super.key});

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab> {
  final priceCtrl = TextEditingController();
  final saleCtrl = TextEditingController();
  final labelCtrl = TextEditingController();
  final whatsappCtrl = TextEditingController();
  bool discountEnabled = false;
  DateTime? discountEndsAt;
  int trialDays = 3;
  bool paymentsEnabled = false;
  bool phoneVerification = true;
  int maxDevices = 7;
  bool loaded = false;
  bool saving = false;
  String err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    AppConfig c;
    try {
      final snap = await appConfigDoc.get();
      c = AppConfig.fromMap(snap.data());
    } catch (_) {
      c = appConfig.value;
    }
    if (!mounted) return;
    setState(() {
      priceCtrl.text = _num(c.price);
      saleCtrl.text = _num(c.salePrice);
      labelCtrl.text = c.discountLabel;
      whatsappCtrl.text = c.whatsapp;
      discountEnabled = c.discountEnabled;
      discountEndsAt = c.discountEndsAt;
      trialDays = c.trialDays;
      paymentsEnabled = c.paymentsEnabled;
      phoneVerification = c.phoneVerification;
      maxDevices = c.maxDevices;
      loaded = true;
    });
  }

  @override
  void dispose() {
    priceCtrl.dispose();
    saleCtrl.dispose();
    labelCtrl.dispose();
    whatsappCtrl.dispose();
    super.dispose();
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  /// What the form currently describes (for the live preview and saving).
  AppConfig? _draft() {
    final price = double.tryParse(priceCtrl.text.trim());
    final sale = double.tryParse(saleCtrl.text.trim());
    if (price == null || price < 1 || price > 10000) return null;
    if (discountEnabled && (sale == null || sale < 1 || sale >= price)) return null;
    return AppConfig(
      price: price,
      discountEnabled: discountEnabled,
      salePrice: sale ?? price,
      discountLabel: labelCtrl.text.trim().isEmpty ? 'عرض خاص' : labelCtrl.text.trim(),
      discountEndsAt: discountEndsAt,
      trialDays: trialDays,
      paymentsEnabled: paymentsEnabled,
      phoneVerification: phoneVerification,
      maxDevices: maxDevices,
      whatsapp: whatsappCtrl.text.replaceAll(RegExp(r'\D'), ''),
    );
  }

  Future<void> _save() async {
    final d = _draft();
    if (d == null) {
      setState(() => err = discountEnabled ? 'سعر التخفيض يجب أن يكون أقل من السعر الأصلي (ولا يقل عن 1 د.ل)' : 'أدخل سعراً صحيحاً (1 د.ل على الأقل)');
      return;
    }
    if (d.whatsapp.length < 9) {
      setState(() => err = 'أدخل رقم واتساب صحيحاً بالصيغة الدولية، مثل 218945888844');
      return;
    }
    setState(() {
      err = '';
      saving = true;
    });
    try {
      await appConfigDoc.set({...d.toMap(), 'updatedAt': FieldValue.serverTimestamp()});
      if (mounted) toast(context, 'تم حفظ الإعدادات، وتظهر للعملاء فوراً');
    } catch (_) {
      if (mounted) setState(() => err = 'تعذّر الحفظ، تحقق من اتصالك ومن نشر قواعد Firestore الجديدة');
    }
    if (mounted) setState(() => saving = false);
  }

  Future<void> _pickEnd() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: discountEndsAt ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'ينتهي التخفيض في',
    );
    if (d != null) setState(() => discountEndsAt = DateTime(d.year, d.month, d.day, 23, 59));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    if (!loaded) return Center(child: CircularProgressIndicator(color: colors.gold));
    final draft = _draft();
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        _section(colors, Icons.sell_outlined, 'سعر الاشتراك السنوي', [
          _numField(colors, 'السعر (د.ل)', priceCtrl),
          _switch(colors, 'تفعيل تخفيض', 'يظهر للعملاء السعر القديم مشطوباً مع علامة التخفيض', discountEnabled, (v) => setState(() => discountEnabled = v)),
          if (discountEnabled) ...[
            _numField(colors, 'السعر بعد التخفيض (د.ل)', saleCtrl),
            ThemedField(label: 'نص علامة التخفيض', controller: labelCtrl, colors: colors, hint: 'عرض خاص، عرض رمضان…', onChanged: (_) => setState(() {})),
            Row(
              children: [
                Expanded(
                  child: Text(
                    discountEndsAt == null ? 'بدون تاريخ انتهاء' : 'ينتهي في ${fmtDate(discountEndsAt)}',
                    style: TextStyle(fontSize: 13, color: colors.textSoft),
                  ),
                ),
                TextButton(onPressed: _pickEnd, child: Text('تحديد تاريخ', style: TextStyle(color: colors.gold))),
                if (discountEndsAt != null)
                  TextButton(onPressed: () => setState(() => discountEndsAt = null), child: Text('إزالة', style: TextStyle(color: colors.textMuted))),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text('معاينة كما يراها العميل:', style: TextStyle(fontSize: 12, color: colors.textMuted)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: colors.goldSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: colors.border)),
            child: draft == null
                ? Text('السعر غير صالح', style: TextStyle(color: kRed, fontSize: 13))
                : _PreviewPrice(colors: colors, config: draft),
          ),
        ]),
        _section(colors, Icons.card_giftcard_outlined, 'التجربة المجانية', [
          _stepper(colors, 'عدد الأيام بعد التسجيل', trialDays, 0, 30, (v) => setState(() => trialDays = v), zeroLabel: 'بدون تجربة'),
        ]),
        _section(colors, Icons.payments_outlined, 'الدفع داخل التطبيق', [
          _switch(colors, 'تفعيل الدفع الإلكتروني (Ezone Pay)', 'لا تفعّله قبل إضافة مفتاح Ezone Pay في Vercel', paymentsEnabled, (v) => setState(() => paymentsEnabled = v)),
        ]),
        _section(colors, Icons.verified_user_outlined, 'التسجيل والأمان', [
          _switch(colors, 'تأكيد رقم الهاتف برمز SMS', 'للحسابات الجديدة فقط (عبر رسالة)', phoneVerification, (v) => setState(() => phoneVerification = v)),
          _stepper(colors, 'الحد الأقصى للأجهزة لكل اشتراك', maxDevices, 1, 20, (v) => setState(() => maxDevices = v)),
        ]),
        _section(colors, Icons.support_agent_outlined, 'الدعم', [
          ThemedField(
            label: 'رقم واتساب الدعم (بالصيغة الدولية)',
            controller: whatsappCtrl,
            colors: colors,
            hint: '218945888844',
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ]),
        if (err.isNotEmpty) MessageBanner(text: err),
        PrimaryButton(label: 'حفظ الإعدادات', onPressed: _save, loading: saving, colors: colors),
      ],
    );
  }

  Widget _section(AppColors colors, IconData icon, String title, List<Widget> children) {
    return adminCard(
      colors,
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: colors.gold),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: colors.text)),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _numField(AppColors colors, String label, TextEditingController c) {
    return ThemedField(
      label: label,
      controller: c,
      colors: colors,
      hint: '99',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _switch(AppColors colors, String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    // Own Material so the tile's ink isn't hidden behind the card colour.
    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        value: value,
        onChanged: onChanged,
        activeThumbColor: colors.gold,
        title: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: colors.text)),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: colors.textMuted)),
      ),
    );
  }

  Widget _stepper(AppColors colors, String label, int value, int min, int max, ValueChanged<int> onChanged, {String? zeroLabel}) {
    return Row(
      children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: colors.textSoft))),
        IconButton(
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: Icon(Icons.remove_circle_outline, color: colors.gold),
        ),
        SizedBox(
          width: 70,
          child: Text(value == 0 && zeroLabel != null ? zeroLabel : '$value',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: colors.text)),
        ),
        IconButton(
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: Icon(Icons.add_circle_outline, color: colors.gold),
        ),
      ],
    );
  }
}

/// Same look as [PriceTag], for a config that isn't saved yet.
class _PreviewPrice extends StatelessWidget {
  final AppColors colors;
  final AppConfig config;
  const _PreviewPrice({required this.colors, required this.config});

  @override
  Widget build(BuildContext context) {
    final main = Text('${config.priceText} / سنة', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: colors.gold));
    if (!config.hasDiscount) return Center(child: main);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        main,
        Text(AppConfig.money(config.price),
            style: TextStyle(fontSize: 14, color: colors.textMuted, decoration: TextDecoration.lineThrough, decorationThickness: 2)),
        DiscountBadge(config: config),
      ],
    );
  }
}
