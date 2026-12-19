import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/ledger.dart';
import '../theme/app_theme.dart';
import '../utils/export_utils.dart';
import '../widgets/common.dart';
import '../widgets/currency_switch.dart';
import '../widgets/responsive.dart';

const _arMonths = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
String _fmtDateHuman(DateTime d) => '${d.day} ${_arMonths[d.month - 1]}';
String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class LedgerPersonScreen extends StatefulWidget {
  final LedgerPerson person;
  /// Which section the person was opened from (dinars or dollars).
  final LedgerCurrency currency;
  /// Computer layout: shown as the right-hand pane of the expenses screen
  /// (no app bar; the currency follows the list's switch).
  final bool embedded;
  /// Embedded pane only: called after the person is deleted.
  final VoidCallback? onClosed;
  const LedgerPersonScreen({super.key, required this.person, this.currency = LedgerCurrency.lyd, this.embedded = false, this.onClosed});

  @override
  State<LedgerPersonScreen> createState() => _LedgerPersonScreenState();
}

class _LedgerPersonScreenState extends State<LedgerPersonScreen> {
  bool _animateRows = true;
  late LedgerCurrency cur = widget.currency;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 900), () => _animateRows = false);
  }

  void _openForm({LedgerEntry? existing}) {
    final colors = context.read<ThemeController>().colors;
    final amountCtrl = TextEditingController(text: existing?.amount.toStringAsFixed(2));
    final reasonCtrl = TextEditingController(text: existing?.reason);
    var type = existing?.type ?? LedgerEntryType.lana;
    var date = existing?.date ?? DateTime.now();
    final entryCur = existing?.currency ?? cur;
    String? err;

    showModalBottomSheet(
      context: context,
      backgroundColor: colors.bg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(left: 16, right: 16, top: 10, bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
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
                      child: Icon(existing == null ? Icons.add_circle_outline : Icons.edit_outlined, size: 18, color: colors.gold),
                    ),
                    const SizedBox(width: 10),
                    Text(existing == null ? 'معاملة جديدة' : 'تعديل المعاملة',
                        style: TextStyle(color: colors.text, fontSize: 16, fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 16),
                if (err != null) MessageBanner(text: err!),
                Text('نوع المعاملة', style: TextStyle(fontSize: 12, color: colors.textSoft)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _typeButton(colors, 'دخول ⬇', const Color(0xFF1E8E4E), type == LedgerEntryType.lana,
                          () => setSheetState(() => type = LedgerEntryType.lana)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _typeButton(colors, 'خروج ⬆', const Color(0xFFC0392B), type == LedgerEntryType.lahom,
                          () => setSheetState(() => type = LedgerEntryType.lahom)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ThemedField(
                  label: 'المبلغ (${entryCur.symbol}) *',
                  controller: amountCtrl,
                  colors: colors,
                  hint: '0.00',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
                ThemedField(label: 'السبب *', controller: reasonCtrl, colors: colors, maxLines: 2, hint: 'مثال: ثمن بطاقة، سلفة...'),
                Text('التاريخ', style: TextStyle(fontSize: 12, color: colors.textSoft)),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.all(12),
                    side: BorderSide(color: colors.inputBorder),
                    alignment: Alignment.centerRight,
                  ),
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (picked != null) setSheetState(() => date = picked);
                  },
                  icon: Icon(Icons.calendar_today_outlined, size: 15, color: colors.gold),
                  label: Text(_fmtDate(date), style: TextStyle(color: colors.text)),
                ),
                const SizedBox(height: 14),
                PrimaryButton(
                  label: 'حفظ',
                  colors: colors,
                  onPressed: () {
                    final amount = double.tryParse(amountCtrl.text.trim());
                    if (amount == null || amount <= 0) {
                      setSheetState(() => err = 'أدخل مبلغاً صحيحاً');
                      return;
                    }
                    if (reasonCtrl.text.trim().isEmpty) {
                      setSheetState(() => err = 'أدخل سبب المعاملة');
                      return;
                    }
                    final user = FirebaseAuth.instance.currentUser!;
                    final data = LedgerEntry(
                      personId: widget.person.id!,
                      type: type,
                      amount: amount,
                      reason: reasonCtrl.text.trim(),
                      date: date,
                      currency: entryCur,
                    ).toMap();
                    final col = FirebaseFirestore.instance.collection('ledgerEntries');
                    // Fire-and-forget: see the comment on the same pattern in
                    // expenses_screen.dart — awaiting here would hang the UI
                    // indefinitely while offline.
                    final future = existing != null
                        ? col.doc(existing.id).update(data)
                        : col.add({...data, 'uid': user.uid, 'createdAt': FieldValue.serverTimestamp()});
                    future.catchError((e) {
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('تعذر الحفظ، حاول مرة أخرى')));
                    });
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(existing == null ? 'تمت إضافة المعاملة' : 'تم حفظ التعديلات')),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeButton(AppColors colors, String label, Color color, bool selected, VoidCallback onTap) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12),
        side: BorderSide(color: selected ? color : colors.inputBorder, width: selected ? 2 : 1),
        backgroundColor: selected ? color.withOpacity(0.12) : null,
      ),
      onPressed: onTap,
      child: Text(label, style: TextStyle(color: selected ? color : colors.textMuted, fontWeight: selected ? FontWeight.w800 : FontWeight.normal)),
    );
  }

  Future<void> _deleteEntry(LedgerEntry e) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف المعاملة'),
        content: const Text('هل تريد حذف هذه المعاملة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm == true) {
      FirebaseFirestore.instance.collection('ledgerEntries').doc(e.id).delete().catchError((err) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('تعذر الحذف، حاول مرة أخرى')));
      });
    }
  }

  Future<void> _deletePerson() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف الشخص'),
        content: Text('هل تريد حذف "${widget.person.name}" وكل معاملاته؟\nلا يمكن التراجع عن هذا الإجراء.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف نهائياً', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm != true) return;
    final db = FirebaseFirestore.instance;
    final user = FirebaseAuth.instance.currentUser!;
    try {
      // get() also needs connectivity for a fresh list, but falls back to the
      // local cache when offline, so this still works without a network round
      // trip. The uid filter is required here: the security rules check
      // uid == resource.data.uid per document, and a list query that can't
      // prove that from its own filters is rejected entirely rather than
      // just having the extra docs filtered out.
      final entries = await db
          .collection('ledgerEntries')
          .where('uid', isEqualTo: user.uid)
          .where('personId', isEqualTo: widget.person.id)
          .get();
      final batch = db.batch();
      for (final d in entries.docs) {
        batch.delete(d.reference);
      }
      batch.delete(db.collection('ledgerPeople').doc(widget.person.id));
      batch.commit().catchError((err) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('تعذر الحذف، حاول مرة أخرى')));
      });
      if (!mounted) return;
      if (widget.embedded) {
        widget.onClosed?.call();
      } else {
        Navigator.pop(context);
      }
    } catch (err) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('تعذر الحذف، حاول مرة أخرى')));
    }
  }

  Future<void> _shareStatement() async {
    final user = FirebaseAuth.instance.currentUser!;
    // Not ordered server-side — see the comment on the same pattern in
    // build() below.
    final snap = await FirebaseFirestore.instance
        .collection('ledgerEntries')
        .where('uid', isEqualTo: user.uid)
        .where('personId', isEqualTo: widget.person.id)
        .get();
    final entries = snap.docs.map((d) => LedgerEntry.fromDoc(d.id, d.data())).where((e) => e.currency == cur).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    if (entries.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('لا توجد معاملات ب${cur.label} للمشاركة')));
      return;
    }

    final balance = entries.fold<double>(0, (s, e) => s + (e.type == LedgerEntryType.lana ? e.amount : -e.amount));

    if (!mounted) return;
    final colors = context.read<ThemeController>().colors;
    final choice = await showExportPicker(context, colors);
    if (choice == 'xlsx') await exportLedgerExcel(widget.person, entries, cur);
    if (choice == 'pdf') await exportLedgerPdf(widget.person, entries, balance, cur);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    final user = FirebaseAuth.instance.currentUser!;

    final body = StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        // Not ordered server-side: two equality filters plus an orderBy on a
        // third field needs an explicit Firestore composite index, and
        // without it the query fails silently into an empty list here (no
        // snapshot.hasError handling) — exactly the "transactions vanish"
        // symptom. Sorted client-side instead, which works with just the
        // automatic single-field indexes.
        stream: FirebaseFirestore.instance
            .collection('ledgerEntries')
            .where('uid', isEqualTo: user.uid)
            .where('personId', isEqualTo: widget.person.id)
            .snapshots(includeMetadataChanges: true),
        builder: (context, snapshot) {
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final entries = (snapshot.data?.docs ?? []).map((d) => LedgerEntry.fromDoc(d.id, d.data())).where((e) => e.currency == cur).toList()
            ..sort((a, b) => b.date.compareTo(a.date));
          final balance = entries.fold<double>(0, (s, e) => s + (e.type == LedgerEntryType.lana ? e.amount : -e.amount));
          final isZero = balance.abs() < 0.005;
          final isPositive = balance > 0;
          final color = isZero ? colors.textMuted : (isPositive ? const Color(0xFF1E8E4E) : const Color(0xFFC0392B));
          final label = isZero ? 'الصافي صفر (متعادل)' : (isPositive ? 'صافي الدخول' : 'صافي الخروج');

          return Stack(
            children: [
              // One scrolling page: the switch and balance card scroll away
              // so the transactions get the full screen on a phone.
              CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      children: [
                        if (!widget.embedded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                            child: CurrencySwitch(value: cur, onChanged: (c) => setState(() => cur = c), colors: colors),
                          ),
                        Container(
                          margin: const EdgeInsets.all(16),
                          padding: const EdgeInsets.all(20),
                          width: double.infinity,
                          decoration: BoxDecoration(
                              color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(18), border: Border.all(color: color.withOpacity(0.3))),
                          child: Column(
                            children: [
                              Text(label, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              Text(cur.amount(balance.abs().toStringAsFixed(2)), style: TextStyle(color: color, fontSize: 28, fontWeight: FontWeight.w900)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (loading)
                    SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator(color: colors.gold)))
                  else if (entries.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.receipt_long_outlined, size: 34, color: colors.textMuted.withOpacity(0.6)),
                            const SizedBox(height: 8),
                            Text('لا توجد معاملات ب${cur.label} بعد', style: TextStyle(color: colors.textMuted)),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 100 + MediaQuery.paddingOf(context).bottom),
                      sliver: SliverList.builder(
                        itemCount: entries.length,
                        itemBuilder: (context, i) => FadeSlideIn(index: i, animate: _animateRows, child: _entryCard(colors, entries[i])),
                      ),
                    ),
                ],
              ),
              Positioned(
                bottom: 28 + MediaQuery.paddingOf(context).bottom,
                left: 16,
                child: InkWell(
                  borderRadius: BorderRadius.circular(28),
                  onTap: () => _openForm(),
                  child: Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [colors.primary, const Color(0xFF1B3A80)]),
                      boxShadow: [BoxShadow(color: colors.primary.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    child: Icon(Icons.add, color: colors.onPrimary, size: 28),
                  ),
                ),
              ),
            ],
          );
        },
    );

    if (widget.embedded) {
      return ColoredBox(
        color: colors.bg,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
              decoration: BoxDecoration(color: colors.card, border: Border(bottom: BorderSide(color: colors.borderSoft))),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: colors.goldSoft, borderRadius: BorderRadius.circular(11)),
                    child: Text(widget.person.name.isNotEmpty ? widget.person.name[0] : '؟',
                        style: TextStyle(color: colors.gold, fontWeight: FontWeight.w900, fontSize: 15)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.person.name, style: TextStyle(color: colors.text, fontWeight: FontWeight.w900, fontSize: 17)),
                        Text('كشف حساب ب${cur.label}', style: TextStyle(color: colors.textMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(tooltip: 'تصدير ومشاركة', icon: Icon(Icons.share_outlined, color: colors.gold), onPressed: _shareStatement),
                  IconButton(tooltip: 'حذف الشخص', icon: const Icon(Icons.delete_outline, color: Color(0xFFC0392B)), onPressed: _deletePerson),
                ],
              ),
            ),
            Expanded(child: ReadableWidth(maxWidth: 820, child: body)),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: Text(widget.person.name),
        actions: [
          IconButton(icon: const Icon(Icons.share_outlined), onPressed: _shareStatement),
          IconButton(icon: const Icon(Icons.delete_outline, color: Color(0xFFC0392B)), onPressed: _deletePerson),
        ],
      ),
      body: ReadableWidth(child: body),
    );
  }

  Widget _entryCard(AppColors colors, LedgerEntry e) {
    final isLana = e.type == LedgerEntryType.lana;
    final color = isLana ? const Color(0xFF1E8E4E) : const Color(0xFFC0392B);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: colors.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: colors.borderSoft)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openForm(existing: e),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: color.withOpacity(0.14), borderRadius: BorderRadius.circular(11)),
                  child: Text(isLana ? 'دخول' : 'خروج', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.reason, style: TextStyle(color: colors.text, fontWeight: FontWeight.w700, fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text(_fmtDateHuman(e.date), style: TextStyle(color: colors.textMuted, fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(e.currency.amount(e.amount.toStringAsFixed(0)), style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 14)),
                const SizedBox(width: 2),
                IconButton(
                  tooltip: 'حذف المعاملة',
                  icon: Icon(Icons.delete_outline, size: 20, color: colors.textMuted),
                  onPressed: () => _deleteEntry(e),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
