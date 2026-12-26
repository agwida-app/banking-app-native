import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ledger.dart';
import '../theme/app_theme.dart';
import '../utils/export_utils.dart';
import '../widgets/common.dart';
import '../widgets/currency_switch.dart';
import '../widgets/responsive.dart';
import 'ledger_person_screen.dart';

class ExpensesScreen extends StatefulWidget {
  final bool embedded;
  const ExpensesScreen({super.key, this.embedded = false});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  static const _curKey = 'expenses_currency';
  String search = '';
  bool _animateRows = true;
  LedgerCurrency cur = LedgerCurrency.lyd;
  /// Computer layout: the person shown in the right-hand pane.
  String? selectedId;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 900), () => _animateRows = false);
    SharedPreferences.getInstance().then((p) {
      if (mounted && p.getString(_curKey) == 'usd') setState(() => cur = LedgerCurrency.usd);
    }).catchError((_) {});
  }

  void _setCurrency(LedgerCurrency c) {
    setState(() => cur = c);
    SharedPreferences.getInstance().then((p) => p.setString(_curKey, c.code)).catchError((_) => false);
  }

  /// Totals of the selected currency: money in (دخول), out (خروج) and the net.
  Widget _summary(AppColors colors, List<LedgerEntry> entries) {
    double lana = 0, lahom = 0;
    for (final e in entries) {
      if (e.type == LedgerEntryType.lana) {
        lana += e.amount;
      } else {
        lahom += e.amount;
      }
    }
    final net = lana - lahom;
    final zero = net.abs() < 0.005;
    const green = Color(0xFF1E8E4E), red = Color(0xFFC0392B);
    final netColor = zero ? colors.textMuted : (net > 0 ? green : red);
    Widget cell(String label, double v, Color color, {bool strong = false}) => Expanded(
          child: Column(
            children: [
              Text(label, style: TextStyle(color: strong ? color : colors.textMuted, fontSize: 11, fontWeight: strong ? FontWeight.w800 : FontWeight.w600)),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(cur.amount(v.toStringAsFixed(0)), style: TextStyle(color: color, fontSize: strong ? 15 : 13.5, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(13), border: Border.all(color: colors.borderSoft)),
      child: Row(
        children: [
          cell('إجمالي الدخول', lana, green),
          Container(width: 1, height: 30, color: colors.borderSoft),
          cell('إجمالي الخروج', lahom, red),
          Container(width: 1, height: 30, color: colors.borderSoft),
          cell(zero ? 'الصافي' : (net > 0 ? 'الصافي (دخول)' : 'الصافي (خروج)'), net.abs(), netColor, strong: true),
        ],
      ),
    );
  }

  void _addPerson() {
    final colors = context.read<ThemeController>().colors;
    final nameCtrl = TextEditingController();
    String? err;

    showModalBottomSheet(
      context: context,
      backgroundColor: colors.bg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(left: 16, right: 16, top: 10, bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(color: colors.borderSoft, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: colors.goldSoft, borderRadius: BorderRadius.circular(10)),
                    child: Icon(Icons.person_add_alt_outlined, size: 18, color: colors.gold),
                  ),
                  const SizedBox(width: 10),
                  Text('شخص جديد', style: TextStyle(color: colors.text, fontSize: 16, fontWeight: FontWeight.w900)),
                ],
              ),
              const SizedBox(height: 16),
              if (err != null) MessageBanner(text: err!),
              ThemedField(label: 'الاسم', controller: nameCtrl, colors: colors, hint: 'اسم الشخص'),
              const SizedBox(height: 8),
              PrimaryButton(
                label: 'إضافة',
                colors: colors,
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) {
                    setSheetState(() => err = 'أدخل الاسم');
                    return;
                  }
                  final user = FirebaseAuth.instance.currentUser!;
                  // Fire-and-forget: Firestore applies this to the local cache
                  // immediately and syncs once online, but the returned Future
                  // doesn't resolve until the server acks it — awaiting it
                  // would hang the UI indefinitely while offline.
                  FirebaseFirestore.instance.collection('ledgerPeople').add({
                    'name': name,
                    'uid': user.uid,
                    'createdAt': FieldValue.serverTimestamp(),
                  }).then((_) {}, onError: (_) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر الحفظ، حاول مرة أخرى')));
                  });
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppColors colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined, size: 20, color: colors.gold),
              const SizedBox(width: 6),
              Text('المصروفات', style: TextStyle(color: colors.text, fontSize: 19, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 3),
          Text('دفتر حسابات — من له ومن عليه', style: TextStyle(color: colors.textMuted, fontSize: 12)),
        ],
      ),
    );
  }

  Future<void> _export(List<LedgerPerson> people, List<LedgerEntry> entries) async {
    final colors = context.read<ThemeController>().colors;
    final choice = await showExportPicker(context, colors);
    if (choice == 'xlsx') await exportAllLedgerExcel(people, entries, cur);
    if (choice == 'pdf') await exportAllLedgerPdf(people, entries, cur);
  }

  Widget _exportButton(AppColors colors, List<LedgerPerson> people, List<LedgerEntry> entries) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: OutlinedButton.icon(
        onPressed: entries.isEmpty ? null : () => _export(people, entries),
        icon: Icon(Icons.ios_share_outlined, size: 16, color: colors.gold),
        label: Text('تصدير ومشاركة معاملات ${cur.label}', style: TextStyle(color: colors.gold, fontSize: 13)),
      ),
    );
  }

  Widget _searchField(AppColors colors) {
    return TextField(
      textAlign: TextAlign.right,
      style: TextStyle(color: colors.fieldText),
      decoration: InputDecoration(
        hintText: 'بحث بالاسم...',
        hintStyle: TextStyle(color: colors.textMuted, fontSize: 13),
        prefixIcon: Icon(Icons.search, color: colors.textMuted, size: 20),
        filled: true,
        fillColor: colors.fieldBg,
        contentPadding: const EdgeInsets.all(12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.fieldBorder)),
      ),
      onChanged: (v) => setState(() => search = v),
    );
  }

  Widget _addFab(AppColors colors) {
    return Positioned(
      bottom: 28 + MediaQuery.paddingOf(context).bottom,
      left: 16,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: _addPerson,
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [colors.primary, const Color(0xFF1B3A80)]),
            boxShadow: [BoxShadow(color: colors.primary.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: Icon(Icons.person_add_alt_1, color: colors.onPrimary, size: 26),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    final user = FirebaseAuth.instance.currentUser!;

    final body = StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      // Not ordered server-side: createdAt is a serverTimestamp(), which is
      // still null in the local cache for a person added while offline —
      // Firestore's query engine excludes docs with a null sort-field value
      // from an orderBy, so the new person would vanish from the list until
      // the server resolves the real timestamp. Sorted client-side instead.
      stream: FirebaseFirestore.instance
          .collection('ledgerPeople')
          .where('uid', isEqualTo: user.uid)
          .snapshots(includeMetadataChanges: true),
      builder: (context, peopleSnap) {
        final loading = peopleSnap.connectionState == ConnectionState.waiting;
        final isOffline = peopleSnap.data?.metadata.isFromCache ?? false;
        final people = (peopleSnap.data?.docs ?? []).map((d) => LedgerPerson.fromDoc(d.id, d.data())).toList()
          ..sort((a, b) => (b.createdAt?.toDate() ?? DateTime.now()).compareTo(a.createdAt?.toDate() ?? DateTime.now()));

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('ledgerEntries').where('uid', isEqualTo: user.uid).snapshots(includeMetadataChanges: true),
          builder: (context, entriesSnap) {
            final allEntries = (entriesSnap.data?.docs ?? [])
                .map((d) => LedgerEntry.fromDoc(d.id, d.data()))
                .where((e) => e.currency == cur)
                .toList();

            // One pass over all entries instead of one pass per person row.
            final balances = <String, double>{};
            for (final e in allEntries) {
              balances[e.personId] = (balances[e.personId] ?? 0) + (e.type == LedgerEntryType.lana ? e.amount : -e.amount);
            }
            double balanceFor(String? personId) => balances[personId] ?? 0;

            final q = search.trim().toLowerCase();
            final filteredPeople = q.isEmpty ? people : people.where((p) => p.name.toLowerCase().contains(q)).toList();

            final wide = widget.embedded && isWide(context);
            final selected = wide ? people.where((p) => p.id == selectedId).firstOrNull : null;
            // Everything scrolls as one page, so on a phone the switch,
            // totals and search move out of the way and the names get the
            // whole screen (instead of a small box under a fixed header).
            Widget centered(Widget child) => SliverFillRemaining(hasScrollBody: false, child: Center(child: child));
            final list = Column(
              children: [
                OfflineBanner(isOffline: isOffline),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _header(colors),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                              child: CurrencySwitch(value: cur, onChanged: _setCurrency, colors: colors),
                            ),
                            if (people.isNotEmpty) _summary(colors, allEntries),
                            if (people.isNotEmpty) Center(child: _exportButton(colors, people, allEntries)),
                            if (people.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                                child: _searchField(colors),
                              ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                      if (loading)
                        centered(CircularProgressIndicator(color: colors.gold))
                      else if (people.isEmpty)
                        centered(Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.people_outline, size: 34, color: colors.textMuted.withOpacity(0.6)),
                            const SizedBox(height: 8),
                            Text('لا يوجد أشخاص بعد — اضغط + لإضافة أول شخص', style: TextStyle(color: colors.textMuted)),
                          ],
                        ))
                      else if (filteredPeople.isEmpty)
                        centered(Text('لا توجد نتائج', style: TextStyle(color: colors.textMuted)))
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(16, 4, 16, 100 + MediaQuery.paddingOf(context).bottom),
                          sliver: SliverList.builder(
                            itemCount: filteredPeople.length,
                            itemBuilder: (context, i) => FadeSlideIn(
                                index: i,
                                animate: _animateRows,
                                child: _personCard(colors, filteredPeople[i], balanceFor(filteredPeople[i].id), wide)),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
            if (!wide) return list;
            // Computer: people on the right, the chosen person's ledger beside.
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 400, child: Stack(children: [list, _addFab(colors)])),
                VerticalDivider(width: 1, thickness: 1, color: colors.borderSoft),
                Expanded(
                  child: selected == null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.menu_book_outlined, size: 40, color: colors.textMuted.withValues(alpha: 0.5)),
                              const SizedBox(height: 10),
                              Text('اختر شخصاً من القائمة لعرض كشف حسابه', style: TextStyle(color: colors.textMuted)),
                            ],
                          ),
                        )
                      : LedgerPersonScreen(
                          key: ValueKey('${selected.id}-${cur.code}'),
                          person: selected,
                          currency: cur,
                          embedded: true,
                          onClosed: () => setState(() => selectedId = null),
                        ),
                ),
              ],
            );
          },
        );
      },
    );

    if (widget.embedded) {
      if (isWide(context)) return Container(color: colors.bg, child: body);
      return Container(color: colors.bg, child: Stack(children: [body, _addFab(colors)]));
    }

    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: const Text('المصروفات'),
      ),
      body: Stack(children: [body, _addFab(colors)]),
    );
  }

  Widget _personCard(AppColors colors, LedgerPerson p, double balance, [bool wide = false]) {
    final isSelected = wide && p.id == selectedId;
    final isZero = balance.abs() < 0.005;
    final isPositive = balance > 0;
    final color = isZero ? colors.textMuted : (isPositive ? const Color(0xFF1E8E4E) : const Color(0xFFC0392B));
    final label = isZero ? 'متعادل' : (isPositive ? 'دخول' : 'خروج');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected ? colors.goldSoft : colors.card,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: isSelected ? colors.gold : colors.borderSoft),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => wide
              ? setState(() => selectedId = p.id)
              : Navigator.push(context, MaterialPageRoute(builder: (_) => LedgerPersonScreen(person: p, currency: cur))),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: colors.goldSoft, borderRadius: BorderRadius.circular(10)),
                  child: Text(p.name.isNotEmpty ? p.name[0] : '؟', style: TextStyle(color: colors.gold, fontWeight: FontWeight.w900, fontSize: 13)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(p.name, style: TextStyle(color: colors.text, fontWeight: FontWeight.w700, fontSize: 13.5))),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(cur.amount(balance.abs().toStringAsFixed(0)), style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12.5)),
                    Text(label, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_left, size: 16, color: colors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
