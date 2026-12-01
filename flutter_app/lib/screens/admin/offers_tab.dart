import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/offer.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

class AdminOffersTab extends StatelessWidget {
  const AdminOffersTab({super.key});

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance.collection('offers');

  void _openForm(BuildContext context, {Offer? existing}) {
    final colors = context.read<ThemeController>().colors;
    final titleCtrl = TextEditingController(text: existing?.title);
    final bodyCtrl = TextEditingController(text: existing?.body);
    final priceCtrl = TextEditingController(text: existing?.priceText);
    var audience = existing?.audience ?? 'all';
    var validityDays = 0;
    String? err;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(existing == null ? 'عرض جديد' : 'تعديل العرض', style: TextStyle(color: colors.gold, fontSize: 16, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                if (err != null) MessageBanner(text: err!),
                ThemedField(label: 'عنوان العرض *', controller: titleCtrl, colors: colors, hint: 'مثال: خصم الإطلاق'),
                ThemedField(label: 'التفاصيل *', controller: bodyCtrl, colors: colors, maxLines: 3),
                ThemedField(label: 'السعر أو الخصم (اختياري)', controller: priceCtrl, colors: colors, hint: 'مثال: 79 د.ل بدل 99'),
                Text('يظهر لـ', style: TextStyle(fontSize: 12, color: colors.textSoft)),
                const SizedBox(height: 6),
                audienceChips(colors, audienceLabels, audience, (v) => setSheet(() => audience = v)),
                const SizedBox(height: 14),
                Text(existing?.endsAt != null ? 'مدة العرض (تُحدَّد من الآن، اتركها لإبقاء التاريخ الحالي)' : 'مدة العرض', style: TextStyle(fontSize: 12, color: colors.textSoft)),
                const SizedBox(height: 6),
                audienceChips(colors, const {'0': 'بلا نهاية', '7': '7 أيام', '14': '14 يوماً', '30': '30 يوماً'}, '$validityDays', (v) => setSheet(() => validityDays = int.parse(v))),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'حفظ',
                  colors: colors,
                  onPressed: () {
                    if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) {
                      setSheet(() => err = 'أدخل العنوان والتفاصيل');
                      return;
                    }
                    final data = <String, dynamic>{
                      'title': titleCtrl.text.trim(),
                      'body': bodyCtrl.text.trim(),
                      'priceText': priceCtrl.text.trim(),
                      'audience': audience,
                    };
                    if (validityDays > 0) {
                      data['endsAt'] = Timestamp.fromDate(DateTime.now().add(Duration(days: validityDays)));
                    } else if (existing == null) {
                      data['endsAt'] = null;
                    }
                    final future = existing == null
                        ? _col.add({...data, 'active': true, 'createdAt': FieldValue.serverTimestamp(), 'createdBy': FirebaseAuth.instance.currentUser?.uid})
                        : _col.doc(existing.id).update(data);
                    future.then((_) {}, onError: (_) => toast(context, 'تعذّر الحفظ'));
                    Navigator.pop(ctx);
                    toast(context, existing == null ? 'تم نشر العرض' : 'تم حفظ التعديلات');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _col.snapshots(includeMetadataChanges: true),
      builder: (context, snap) {
        final offers = (snap.data?.docs ?? []).map((d) => Offer.fromDoc(d.id, d.data())).toList()
          ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text('العروض تظهر للعملاء داخل التطبيق: ${offers.where((o) => o.visibleTo('all') || (o.active && !o.expired)).length} فعّال',
                        style: TextStyle(fontSize: 12, color: colors.textSoft, fontWeight: FontWeight.w600)),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary),
                    onPressed: () => _openForm(context),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('عرض جديد'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: snap.connectionState == ConnectionState.waiting
                  ? Center(child: CircularProgressIndicator(color: colors.gold))
                  : offers.isEmpty
                      ? Center(child: Text('لا توجد عروض بعد', style: TextStyle(color: colors.textMuted)))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                          itemCount: offers.length,
                          itemBuilder: (context, i) => _card(context, colors, offers[i]),
                        ),
            ),
          ],
        );
      },
    );
  }

  Widget _card(BuildContext context, AppColors colors, Offer o) {
    final live = o.active && !o.expired;
    return adminCard(
      colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(o.title, style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 14.5))),
              statusChip(o.expired ? 'منتهي' : (o.active ? 'فعّال' : 'متوقف'), live ? kGreen : colors.textMuted),
            ],
          ),
          const SizedBox(height: 4),
          Text(o.body, style: TextStyle(color: colors.textSoft, fontSize: 13, height: 1.5)),
          if (o.priceText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(o.priceText, style: TextStyle(color: colors.gold, fontWeight: FontWeight.w900, fontSize: 14)),
          ],
          const SizedBox(height: 6),
          Text('الجمهور: ${audienceLabels[o.audience] ?? o.audience}${o.endsAt != null ? '  ·  ينتهي: ${fmtDate(o.endsAt)}' : ''}',
              style: TextStyle(color: colors.textMuted, fontSize: 11.5)),
          const SizedBox(height: 6),
          Row(
            children: [
              Switch(
                value: o.active,
                activeColor: colors.gold,
                onChanged: (v) => _col.doc(o.id).update({'active': v}).then((_) {}, onError: (_) => toast(context, 'تعذّر التحديث')),
              ),
              Text(o.active ? 'ظاهر للعملاء' : 'مخفي', style: TextStyle(fontSize: 12, color: colors.textMuted)),
              const Spacer(),
              IconButton(tooltip: 'تعديل', icon: Icon(Icons.edit_outlined, size: 20, color: colors.textSoft), onPressed: () => _openForm(context, existing: o)),
              IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline, size: 20, color: kRed),
                onPressed: () async {
                  if (await confirmDialog(context, 'حذف العرض', 'هل تريد حذف "${o.title}"؟', action: 'حذف', danger: true)) {
                    _col.doc(o.id).delete().then((_) {}, onError: (_) {});
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
