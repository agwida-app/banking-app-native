import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/offer.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';

class AdminNotifyTab extends StatefulWidget {
  const AdminNotifyTab({super.key});

  @override
  State<AdminNotifyTab> createState() => _AdminNotifyTabState();
}

class _AdminNotifyTabState extends State<AdminNotifyTab> {
  final titleCtrl = TextEditingController();
  final bodyCtrl = TextEditingController();
  String audience = 'all';
  String? err;

  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance.collection('notifications');

  @override
  void dispose() {
    titleCtrl.dispose();
    bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) {
      setState(() => err = 'أدخل العنوان والنص');
      return;
    }
    final ok = await confirmDialog(context, 'إرسال الإشعار', 'سيُرسل إلى: ${audienceLabels[audience]}.\nلا يمكن سحب إشعار وصل للهاتف.', action: 'إرسال');
    if (!ok) return;
    _col.add({
      'title': titleCtrl.text.trim(),
      'body': bodyCtrl.text.trim(),
      'audience': audience,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': FirebaseAuth.instance.currentUser?.uid,
      'pushSent': false,
    }).then((_) {}, onError: (_) => toast(context, 'تعذّر الإرسال'));
    titleCtrl.clear();
    bodyCtrl.clear();
    setState(() => err = null);
    toast(context, 'تم إرسال الإشعار');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _col.snapshots(includeMetadataChanges: true),
      builder: (context, snap) {
        final items = (snap.data?.docs ?? []).map((d) => AppNotification.fromDoc(d.id, d.data())).toList()
          ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            adminCard(
              colors,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('إشعار جديد', style: TextStyle(color: colors.gold, fontSize: 15, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 12),
                  if (err != null) MessageBanner(text: err!),
                  ThemedField(label: 'العنوان *', controller: titleCtrl, colors: colors),
                  ThemedField(label: 'النص *', controller: bodyCtrl, colors: colors, maxLines: 3),
                  Text('يُرسل إلى', style: TextStyle(fontSize: 12, color: colors.textSoft)),
                  const SizedBox(height: 6),
                  audienceChips(colors, audienceLabels, audience, (v) => setState(() => audience = v)),
                  const SizedBox(height: 16),
                  PrimaryButton(label: 'إرسال', colors: colors, onPressed: _send),
                  const SizedBox(height: 10),
                  Text('يظهر الإشعار فوراً في صندوق الإشعارات داخل التطبيق. الإشعار الفوري على شاشة الهاتف يحتاج تشغيل دالة الخادم (Cloud Function) بعد تفعيل خطة Blaze.',
                      style: TextStyle(fontSize: 11.5, height: 1.6, color: colors.textMuted)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Text('الإشعارات السابقة (${items.length})', style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
            for (final n in items)
              adminCard(
                colors,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(n.title, style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 14))),
                        statusChip(n.pushSent ? 'وصل للهواتف' : 'داخل التطبيق', n.pushSent ? kGreen : colors.textMuted),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(n.body, style: TextStyle(color: colors.textSoft, fontSize: 13, height: 1.5)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(child: Text('${audienceLabels[n.audience] ?? n.audience}  ·  ${fmtDateTime(n.createdAt)}', style: TextStyle(color: colors.textMuted, fontSize: 11.5))),
                        IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Icons.delete_outline, size: 20, color: kRed),
                          onPressed: () async {
                            if (await confirmDialog(context, 'حذف الإشعار', 'سيختفي من صندوق الإشعارات لدى الجميع.', action: 'حذف', danger: true)) {
                              _col.doc(n.id).delete().then((_) {}, onError: (_) {});
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
