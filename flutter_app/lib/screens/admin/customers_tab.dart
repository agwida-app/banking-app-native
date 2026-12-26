import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/subscription.dart';
import '../../theme/app_theme.dart';
import 'admin_common.dart';
import 'customers_model.dart';

Color _statusColor(CustomerStatus s) => switch (s) {
      CustomerStatus.trial => kAmber,
      CustomerStatus.paid => kGreen,
      CustomerStatus.gift => const Color(0xFF6C4AB6),
      CustomerStatus.expired => kRed,
      CustomerStatus.none => const Color(0xFF58667E),
    };

class AdminCustomersTab extends StatefulWidget {
  const AdminCustomersTab({super.key});

  @override
  State<AdminCustomersTab> createState() => _AdminCustomersTabState();
}

class _AdminCustomersTabState extends State<AdminCustomersTab> {
  String search = '';
  CustomerStatus? filter;

  void _grantSheet(Customer c) {
    final colors = context.read<ThemeController>().colors;
    var days = 30;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('منح اشتراك مجاني', style: TextStyle(color: colors.gold, fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(c.displayName, style: TextStyle(color: colors.textMuted, fontSize: 12)),
              const SizedBox(height: 14),
              audienceChips(colors, const {'7': '7 أيام', '30': '30 يوماً', '90': '90 يوماً', '365': 'سنة'}, '$days', (v) => setSheet(() => days = int.parse(v))),
              const SizedBox(height: 8),
              Text('تبدأ المدة من الآن، ويُضاف الاشتراك إلى اشتراكه الحالي.', style: TextStyle(color: colors.textMuted, fontSize: 11.5)),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary, padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: () {
                  Navigator.pop(ctx);
                  _grant(c, days);
                },
                child: const Text('منح'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _grant(Customer c, int days) {
    final code = 'GIFT_${genCode()}';
    // Fire-and-forget: applies to the local cache at once and syncs when online.
    FirebaseFirestore.instance.collection('subscriptions').doc(code).set({
      'code': code,
      'plan': 'gift',
      'planLabel': 'هدية مجانية ($days يوم)',
      'maxClients': 500,
      'expiresAt': Timestamp.fromDate(DateTime.now().add(Duration(days: days))),
      'usedBy': c.uid,
      'usedAt': FieldValue.serverTimestamp(),
      'usedByEmail': c.email,
      'createdBy': FirebaseAuth.instance.currentUser?.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'notes': 'منحة من المدير',
      'devices': <String, dynamic>{},
    }).then((_) {}, onError: (_) => toast(context, 'تعذّر منح الاشتراك'));
    toast(context, 'تم منح $days يوم لـ ${c.displayName}');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    final db = FirebaseFirestore.instance;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('subscriptions').snapshots(),
      builder: (context, subSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('registeredUsers').snapshots(),
        builder: (context, userSnap) {
          if (!subSnap.hasData || !userSnap.hasData) return Center(child: CircularProgressIndicator(color: colors.gold));
          final subs = subSnap.data!.docs.map((d) => Subscription.fromDoc(d.id, d.data())).toList();
          final all = buildCustomers(userSnap.data!.docs, subs);
          final q = search.trim().toLowerCase();
          final list = all.where((c) {
            if (filter != null && c.status != filter) return false;
            return q.isEmpty || c.name.toLowerCase().contains(q) || c.email.toLowerCase().contains(q);
          }).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                child: TextField(
                  textAlign: TextAlign.right,
                  style: TextStyle(color: colors.fieldText),
                  decoration: InputDecoration(
                    hintText: 'بحث بالاسم أو البريد...',
                    hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
                    prefixIcon: Icon(Icons.search, color: colors.textMuted, size: 20),
                    filled: true,
                    fillColor: colors.fieldBg,
                    contentPadding: const EdgeInsets.all(12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.fieldBorder)),
                  ),
                  onChanged: (v) => setState(() => search = v),
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text('الكل (${all.length})'),
                        selected: filter == null,
                        onSelected: (_) => setState(() => filter = null),
                      ),
                    ),
                    for (final s in CustomerStatus.values)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text('${customerStatusLabels[s]} (${all.where((c) => c.status == s).length})'),
                          selected: filter == s,
                          onSelected: (_) => setState(() => filter = filter == s ? null : s),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(child: Text('لا يوجد عملاء', style: TextStyle(color: colors.textMuted)))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                        itemCount: list.length,
                        itemBuilder: (context, i) => _card(colors, list[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _card(AppColors colors, Customer c) {
    final color = _statusColor(c.status);
    final days = c.daysLeft;
    return adminCard(
      colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(c.displayName, style: TextStyle(color: colors.text, fontWeight: FontWeight.w800, fontSize: 14.5), overflow: TextOverflow.ellipsis)),
              statusChip(customerStatusLabels[c.status]!, color),
            ],
          ),
          if (c.name.isNotEmpty && c.email.isNotEmpty) Text(c.email, style: TextStyle(color: colors.textMuted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 2,
            children: [
              Text('انضم: ${fmtDate(c.createdAt)}', style: TextStyle(color: colors.textMuted, fontSize: 11.5)),
              Text('آخر ظهور: ${fmtDate(c.lastSeenAt)}', style: TextStyle(color: colors.textMuted, fontSize: 11.5)),
              if (c.platform.isNotEmpty) Text(c.platform, style: TextStyle(color: colors.textMuted, fontSize: 11.5)),
              if (c.sub != null && days != null) Text(days > 0 ? 'باقي $days يوم' : 'انتهى', style: TextStyle(color: days > 0 ? colors.textMuted : kRed, fontSize: 11.5, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _grantSheet(c),
                icon: Icon(Icons.card_giftcard, size: 15, color: colors.gold),
                label: Text('منح اشتراك مجاني', style: TextStyle(fontSize: 12, color: colors.gold)),
              ),
              if (c.email.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: c.email));
                    toast(context, 'تم نسخ البريد');
                  },
                  icon: const Icon(Icons.content_copy, size: 14),
                  label: const Text('نسخ البريد', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
