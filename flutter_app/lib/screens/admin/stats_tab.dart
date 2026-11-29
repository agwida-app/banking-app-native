import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/subscription.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'admin_common.dart';
import 'customers_model.dart';

const _arMonthsShort = ['ينا', 'فبر', 'مار', 'أبر', 'ماي', 'يون', 'يول', 'أغس', 'سبت', 'أكت', 'نوف', 'ديس'];

class AdminStatsTab extends StatelessWidget {
  const AdminStatsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    final db = FirebaseFirestore.instance;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('subscriptions').snapshots(),
      builder: (context, subSnap) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db.collection('registeredUsers').snapshots(),
          builder: (context, userSnap) {
            if (!subSnap.hasData || !userSnap.hasData) {
              return Center(child: CircularProgressIndicator(color: colors.gold));
            }
            final subs = subSnap.data!.docs.map((d) => Subscription.fromDoc(d.id, d.data())).toList();
            final customers = buildCustomers(userSnap.data!.docs, subs);

            int count(CustomerStatus s) => customers.where((c) => c.status == s).length;
            final now = DateTime.now();
            final newThisWeek = customers.where((c) => c.createdAt != null && now.difference(c.createdAt!).inDays < 7).length;
            final freeCodes = subs.where((s) => s.usedBy == null).length;
            final sold = subs.where((s) => s.usedBy != null).toList();
            final totalRevenue = sold.fold<double>(0, (sum, s) => sum + subscriptionRevenue(s));
            final monthRevenue = sold.where((s) {
              final d = s.usedAt?.toDate();
              return d != null && d.year == now.year && d.month == now.month;
            }).fold<double>(0, (sum, s) => sum + subscriptionRevenue(s));

            final growth = _monthlyGrowth(customers);
            final maxGrowth = growth.fold<int>(1, (m, e) => e.value > m ? e.value : m);
            final expiring = customers
                .where((c) => (c.status == CustomerStatus.paid || c.status == CustomerStatus.trial || c.status == CustomerStatus.gift) && (c.daysLeft ?? 99) <= 7)
                .toList()
              ..sort((a, b) => (a.daysLeft ?? 0).compareTo(b.daysLeft ?? 0));

            return ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    StatCard(icon: Icons.people_alt, value: '${customers.length}', label: 'العملاء المسجلون', valueColor: colors.gold, colors: colors),
                    StatCard(icon: Icons.person_add_alt_1, value: '$newThisWeek', label: 'جدد هذا الأسبوع', valueColor: kGreen, colors: colors),
                    StatCard(icon: Icons.hourglass_top, value: '${count(CustomerStatus.trial)}', label: 'في التجربة', valueColor: kAmber, colors: colors),
                    StatCard(icon: Icons.verified, value: '${count(CustomerStatus.paid)}', label: 'مشتركون', valueColor: kGreen, colors: colors),
                    StatCard(icon: Icons.card_giftcard, value: '${count(CustomerStatus.gift)}', label: 'هدايا فعالة', valueColor: colors.gold, colors: colors),
                    StatCard(icon: Icons.cancel, value: '${count(CustomerStatus.expired)}', label: 'منتهية', valueColor: kRed, colors: colors),
                    StatCard(icon: Icons.person_outline, value: '${count(CustomerStatus.none)}', label: 'بلا اشتراك', valueColor: colors.textMuted, colors: colors),
                    StatCard(icon: Icons.lock_open, value: '$freeCodes', label: 'أكواد متاحة', valueColor: kAmber, colors: colors),
                    StatCard(icon: Icons.payments, value: '${totalRevenue.toStringAsFixed(0)} د.ل', label: 'إجمالي الإيرادات', valueColor: colors.gold, colors: colors),
                    StatCard(icon: Icons.calendar_month, value: '${monthRevenue.toStringAsFixed(0)} د.ل', label: 'إيرادات هذا الشهر', valueColor: kGreen, colors: colors),
                    FutureBuilder<AggregateQuerySnapshot>(
                      future: FirebaseFirestore.instance.collection('clients').count().get(),
                      builder: (context, snap) => StatCard(
                        icon: Icons.folder_shared_outlined,
                        value: snap.hasData ? '${snap.data!.count ?? 0}' : '…',
                        label: 'سجلات العملاء المخزّنة',
                        valueColor: colors.gold,
                        colors: colors,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _card(
                  colors,
                  'التسجيلات الجديدة — آخر 6 أشهر',
                  SizedBox(
                    height: 120,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final e in growth)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text('${e.value}', style: TextStyle(fontSize: 10, color: colors.textMuted)),
                                  const SizedBox(height: 4),
                                  Container(
                                    height: 70 * (e.value / maxGrowth).clamp(0.04, 1.0),
                                    decoration: BoxDecoration(color: colors.gold, borderRadius: BorderRadius.circular(4)),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(_arMonthsShort[e.key.month - 1], style: TextStyle(fontSize: 10, color: colors.textSoft)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _card(
                  colors,
                  'تنتهي اشتراكاتهم خلال 7 أيام (${expiring.length})',
                  expiring.isEmpty
                      ? Text('لا يوجد', style: TextStyle(fontSize: 12, color: colors.textMuted))
                      : Column(
                          children: [
                            for (final c in expiring.take(12))
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  children: [
                                    Expanded(child: Text(c.displayName, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: colors.text))),
                                    statusChip(customerStatusLabels[c.status]!, c.status == CustomerStatus.trial ? kAmber : kGreen),
                                    const SizedBox(width: 8),
                                    Text('${c.daysLeft} يوم', style: TextStyle(fontSize: 12, color: colors.textMuted)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  List<MapEntry<DateTime, int>> _monthlyGrowth(List<Customer> customers) {
    final counts = <String, int>{};
    final months = <String, DateTime>{};
    final now = DateTime.now();
    for (var i = 5; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i, 1);
      final key = '${m.year}-${m.month}';
      counts[key] = 0;
      months[key] = m;
    }
    for (final c in customers) {
      final d = c.createdAt;
      if (d == null) continue;
      final key = '${d.year}-${d.month}';
      if (counts.containsKey(key)) counts[key] = counts[key]! + 1;
    }
    return counts.keys.map((k) => MapEntry(months[k]!, counts[k]!)).toList();
  }

  Widget _card(AppColors colors, String title, Widget child) {
    return adminCard(
      colors,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: colors.text)),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
