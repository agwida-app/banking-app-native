import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' show NumberFormat;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/client.dart';
import '../models/ledger.dart';
import 'export_file.dart';
import 'xlsx.dart';

export 'export_file.dart' show cleanupExportTemp;

pw.Font? _arabicFont;

Future<pw.Font> _loadArabicFont() async {
  if (_arabicFont != null) return _arabicFont!;
  final data = await rootBundle.load('assets/fonts/NotoSansArabic.ttf');
  _arabicFont = pw.Font.ttf(data);
  return _arabicFont!;
}

String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// Excel cells are written as inline strings (never formulas), so text that
// starts with = + - @ cannot run as a formula when the file is opened.

const _clientColumns = <String, String Function(Client)>{
  'الاسم': _cName,
  'المصرف': _cBank,
  'الهاتف 1': _cPhone1,
  'الهاتف 2': _cPhone2,
  'الرقم الوطني': _cNationalId,
  'جواز السفر': _cPassport,
  'رقم الحساب': _cAccount,
  'IBAN': _cIban,
  'المبلغ': _cAmount,
  'العملة': _cCurrency,
  'نوع الحجز': _cPaymentType,
  'حالة البطاقة': _cBookedLabel,
  'تاريخ الحجز': _cBookingDate,
  'الرقم السري': _cPin,
  'تم البيع': _cSoldLabel,
  'بيعت إلى': _cSoldTo,
  'اشترى من طرف': _cPurchasedBy,
  'ملاحظات': _cNotes,
};

String _cName(Client c) => c.name;
String _cBank(Client c) => c.bankLabel;
String _cPhone1(Client c) => c.phone1;
String _cPhone2(Client c) => c.phone2;
String _cNationalId(Client c) => c.nationalId;
String _cPassport(Client c) => c.passportId;
String _cAccount(Client c) => c.accountNumber;
String _cIban(Client c) => c.iban;
String _cAmount(Client c) => c.amount;
String _cCurrency(Client c) => c.currency;
String _cPaymentType(Client c) => c.paymentType;
String _cBookedLabel(Client c) => c.cardBooked ? 'تم الحجز' : 'لم يتم';
String _cBookingDate(Client c) => c.bookingDate;
String _cPin(Client c) => c.pinCode;
String _cSoldLabel(Client c) => c.isSold ? 'نعم' : 'لا';
String _cSoldTo(Client c) => c.soldTo;
String _cPurchasedBy(Client c) => c.purchasedBy;
String _cNotes(Client c) => c.notes;

// ---------- shared look ----------
// Calm brand colours: navy + gold header, soft green for "لنا", soft red for
// "لهم" — muted shades, nothing loud.
const _navy = PdfColor.fromInt(0xFF0E2560);
const _gold = PdfColor.fromInt(0xFFE1C169);
const _ink = PdfColor.fromInt(0xFF1F2A44);
const _muted = PdfColor.fromInt(0xFF6B7385);
const _line = PdfColor.fromInt(0xFFE3DCCB);
const _greenBg = PdfColor.fromInt(0xFFEAF5EE);
const _greenText = PdfColor.fromInt(0xFF2E7D4F);
const _redBg = PdfColor.fromInt(0xFFFBEDED);
const _redText = PdfColor.fromInt(0xFFB04A4A);
const _amberBg = PdfColor.fromInt(0xFFFBF3E2);
const _amberText = PdfColor.fromInt(0xFF9A6A12);
const _sumBg = PdfColor.fromInt(0xFFF6EFDC);

const _xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
final _money = NumberFormat('#,##0.00', 'en');
String _m(double v) => _money.format(v);
String _today() => _fmtDate(DateTime.now());

/// Net position label: who the balance is in favour of.
({String label, bool? lana}) _net(double lana, double lahom) {
  final net = lana - lahom;
  if (net.abs() < 0.005) return (label: 'الحساب متصافٍ', lana: null);
  return net > 0 ? (label: 'الصافي لنا', lana: true) : (label: 'الصافي لهم', lana: false);
}

pw.Widget _pdfHeader(String title, {String? subtitle}) => pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(10))),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(title, style: const pw.TextStyle(fontSize: 17, color: _gold)),
                if (subtitle != null) pw.Text(subtitle, style: const pw.TextStyle(fontSize: 12, color: PdfColors.white)),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text('إدارة بطاقاتك', style: const pw.TextStyle(fontSize: 11, color: _gold)),
              pw.Text(_today(), style: const pw.TextStyle(fontSize: 9, color: PdfColors.white)),
            ],
          ),
        ],
      ),
    );

/// A table whose rows can be tinted. [cells] are in reading order (right to
/// left); the pdf package lays columns out left to right, so they are
/// reversed here. [tint] gives each row's background (null = white) and
/// [emphasis] which column index (reading order) gets bold coloured text.
pw.Widget _pdfTable({
  required List<String> headers,
  required List<List<String>> cells,
  required List<double> flex,
  List<PdfColor?>? rowBg,
  List<PdfColor?>? rowFg,
  int? emphasis,
  Set<int> numeric = const {},
}) {
  final n = headers.length;
  pw.Widget cell(String t, {PdfColor color = _ink, bool bold = false, bool center = false, bool header = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: pw.Text(
          t,
          textAlign: center ? pw.TextAlign.center : pw.TextAlign.right,
          style: pw.TextStyle(fontSize: header ? 10.5 : 10, color: color, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal),
        ),
      );
  return pw.Table(
    border: pw.TableBorder.all(color: _line, width: 0.6),
    columnWidths: {for (var i = 0; i < n; i++) i: pw.FlexColumnWidth(flex.reversed.toList()[i])},
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _navy),
        repeat: true,
        children: [for (final h in headers.reversed) cell(h, color: _gold, center: true, header: true)],
      ),
      for (var r = 0; r < cells.length; r++)
        pw.TableRow(
          decoration: pw.BoxDecoration(color: rowBg?[r] ?? (r.isOdd ? const PdfColor.fromInt(0xFFFCFBF8) : PdfColors.white)),
          children: [
            for (var c = n - 1; c >= 0; c--)
              cell(
                cells[r][c],
                color: c == emphasis && rowFg?[r] != null ? rowFg![r]! : _ink,
                bold: c == emphasis,
                center: c == emphasis || numeric.contains(c),
              ),
          ],
        ),
    ],
  );
}

pw.Widget _pdfSummary(double lana, double lahom, [LedgerCurrency cur = LedgerCurrency.lyd]) {
  final net = _net(lana, lahom);
  final netColor = net.lana == null ? _navy : (net.lana! ? _greenText : _redText);
  final netBg = net.lana == null ? _sumBg : (net.lana! ? _greenBg : _redBg);
  pw.Widget line(String label, double v, PdfColor color) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(label, style: const pw.TextStyle(fontSize: 12, color: _ink))),
          pw.Text(cur.amount(_m(v)), style: pw.TextStyle(fontSize: 12, color: color, fontWeight: pw.FontWeight.bold)),
        ]),
      );
  return pw.Container(
    margin: const pw.EdgeInsets.only(top: 18),
    decoration: pw.BoxDecoration(
      color: _sumBg,
      border: pw.Border.all(color: _line),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
    ),
    padding: const pw.EdgeInsets.all(14),
    child: pw.Column(children: [
      line('إجمالي لنا', lana, _greenText),
      line('إجمالي لهم', lahom, _redText),
      pw.SizedBox(height: 8),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: pw.BoxDecoration(color: netBg, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)), border: pw.Border.all(color: netColor, width: 0.8)),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(net.label, style: pw.TextStyle(fontSize: 14, color: netColor, fontWeight: pw.FontWeight.bold))),
          if (net.lana != null)
            pw.Text(cur.amount(_m((lana - lahom).abs())), style: pw.TextStyle(fontSize: 15, color: netColor, fontWeight: pw.FontWeight.bold)),
        ]),
      ),
    ]),
  );
}

Future<void> _sharePdf(pw.Document doc, String fileName, String subject) async {
  final file = await exportBytes(fileName, await doc.save(), 'application/pdf');
  await SharePlus.instance.share(ShareParams(files: [file], subject: subject));
}

Future<void> _shareXlsx(String fileName, String sheet, List<List<XCell>> rows, List<double> widths, String subject) async {
  final bytes = buildXlsx(sheetName: sheet, rows: rows, widths: widths);
  final file = await exportBytes(fileName, bytes, _xlsxMime);
  await SharePlus.instance.share(ShareParams(files: [file], subject: subject));
}

List<XCell> _xlsxTitle(String t, int cols) => [XCell(t, XStyle.title), for (var i = 1; i < cols; i++) const XCell(null, XStyle.normal)];
List<XCell> _xlsxNote(String t, int cols) => [XCell(t, XStyle.muted), for (var i = 1; i < cols; i++) const XCell(null, XStyle.normal)];

List<List<XCell>> _xlsxSummary(double lana, double lahom, int cols, [LedgerCurrency cur = LedgerCurrency.lyd]) {
  final net = _net(lana, lahom);
  List<XCell> pad(List<XCell> r) => [...r, for (var i = r.length; i < cols; i++) const XCell(null, XStyle.normal)];
  return [
    pad([]),
    pad([XCell('إجمالي لنا (${cur.symbol})', XStyle.sumLabel), XCell(lana, XStyle.sumGreenNum)]),
    pad([XCell('إجمالي لهم (${cur.symbol})', XStyle.sumLabel), XCell(lahom, XStyle.sumRedNum)]),
    pad([
      XCell(net.lana == null ? net.label : '${net.label} (${cur.symbol})', net.lana == null ? XStyle.sumNeutral : (net.lana! ? XStyle.sumGreenText : XStyle.sumRedText)),
      net.lana == null ? const XCell(0, XStyle.sumLabel) : XCell((lana - lahom).abs(), net.lana! ? XStyle.sumGreenNum : XStyle.sumRedNum),
    ]),
  ];
}

// ---------- clients ----------

String _clientStatus(Client c) => c.isSold ? 'مباع' : (c.cardBooked ? 'تم الحجز' : 'انتظار');

Future<void> exportClientsExcel(List<Client> clients) async {
  final cols = _clientColumns.length;
  final statusCol = _clientColumns.keys.toList().indexOf('حالة البطاقة');
  final rows = <List<XCell>>[
    _xlsxTitle('قائمة العملاء — إدارة بطاقاتك', cols),
    _xlsxNote('تاريخ التصدير: ${_today()} · عدد العملاء: ${clients.length}', cols),
    [for (final h in _clientColumns.keys) XCell(h, XStyle.header)],
    for (final c in clients)
      [
        for (final e in _clientColumns.entries)
          if (e.key == 'حالة البطاقة')
            XCell(_clientStatus(c), c.isSold ? XStyle.redTag : (c.cardBooked ? XStyle.greenTag : XStyle.amberTag))
          else if (e.key == 'المبلغ' && double.tryParse(c.amount) != null)
            XCell(double.parse(c.amount), XStyle.plainNum)
          else
            XCell(e.value(c)),
      ],
  ];
  assert(statusCol >= 0);
  final widths = [for (final h in _clientColumns.keys) h == 'الاسم' || h == 'IBAN' || h == 'ملاحظات' ? 24.0 : 15.0];
  await _shareXlsx('clients_export.xlsx', 'العملاء', rows, widths, 'قائمة العملاء');
}

Future<void> exportClientsPdf(List<Client> clients) async {
  final font = await _loadArabicFont();
  final doc = pw.Document();
  final cells = [
    for (final c in clients)
      [
        c.name,
        c.bankLabel,
        c.phone1,
        c.nationalId,
        _clientStatus(c),
        '${c.amountValue.toStringAsFixed(0)} ${c.currency}',
        c.isSold && c.soldTo.isNotEmpty ? c.soldTo : '—',
      ],
  ];
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: font, bold: font),
      header: (ctx) => ctx.pageNumber == 1 ? _pdfHeader('قائمة العملاء', subtitle: 'عدد العملاء: ${clients.length}') : pw.SizedBox(),
      footer: (ctx) => pw.Align(alignment: pw.Alignment.center, child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 9, color: _muted))),
      build: (ctx) => [
        _pdfTable(
          headers: const ['الاسم', 'المصرف', 'الهاتف', 'الرقم الوطني', 'الحالة', 'المبلغ', 'بيعت إلى'],
          cells: cells,
          flex: const [2.2, 1.6, 1.4, 1.6, 1.1, 1.2, 1.6],
          emphasis: 4,
          rowBg: [for (final c in clients) c.isSold ? _redBg : (c.cardBooked ? _greenBg : _amberBg)],
          rowFg: [for (final c in clients) c.isSold ? _redText : (c.cardBooked ? _greenText : _amberText)],
          numeric: const {5},
        ),
      ],
    ),
  );
  await _sharePdf(doc, 'clients_export.pdf', 'قائمة العملاء');
}

// ---------- ledger (expenses) ----------

List<LedgerEntry> _sortedByName(List<LedgerEntry> entries, Map<String?, String> names) => [...entries]..sort((a, b) {
    final byName = (names[a.personId] ?? '').compareTo(names[b.personId] ?? '');
    return byName != 0 ? byName : b.date.compareTo(a.date);
  });

({double lana, double lahom}) _totals(List<LedgerEntry> entries) => (
      lana: entries.where((e) => e.type == LedgerEntryType.lana).fold<double>(0, (s, e) => s + e.amount),
      lahom: entries.where((e) => e.type == LedgerEntryType.lahom).fold<double>(0, (s, e) => s + e.amount),
    );

List<XCell> _xlsxEntryRow(LedgerEntry e, {String? name}) {
  final lana = e.type == LedgerEntryType.lana;
  final row = lana ? XStyle.greenRow : XStyle.redRow;
  return [
    if (name != null) XCell(name, row),
    XCell(_fmtDate(e.date), row),
    XCell(lana ? 'لنا' : 'لهم', lana ? XStyle.greenTag : XStyle.redTag),
    XCell(e.amount, lana ? XStyle.greenNum : XStyle.redNum),
    XCell(e.reason, row),
  ];
}

Future<void> exportAllLedgerExcel(List<LedgerPerson> people, List<LedgerEntry> entries, [LedgerCurrency cur = LedgerCurrency.lyd]) async {
  final file = await exportBytes('expenses_${cur.code}.xlsx', allLedgerXlsxBytes(people, entries, cur), _xlsxMime);
  await SharePlus.instance.share(ShareParams(files: [file], subject: 'المصروفات — ${cur.label}'));
}

/// The colourful Excel file for all transactions (built, not shared).
Uint8List allLedgerXlsxBytes(List<LedgerPerson> people, List<LedgerEntry> entries, [LedgerCurrency cur = LedgerCurrency.lyd]) {
  final names = {for (final p in people) p.id: p.name};
  final sorted = _sortedByName(entries, names);
  final t = _totals(entries);
  final rows = <List<XCell>>[
    _xlsxTitle('المصروفات — ${cur.label}', 5),
    _xlsxNote('تاريخ التصدير: ${_today()} · عدد المعاملات: ${entries.length}', 5),
    [for (final h in ['الاسم', 'التاريخ', 'النوع', 'المبلغ (${cur.symbol})', 'السبب']) XCell(h, XStyle.header)],
    for (final e in sorted) _xlsxEntryRow(e, name: names[e.personId] ?? '—'),
    ..._xlsxSummary(t.lana, t.lahom, 5, cur),
  ];
  return buildXlsx(sheetName: 'المصروفات', rows: rows, widths: const [20, 13, 9, 16, 34]);
}

Future<void> exportAllLedgerPdf(List<LedgerPerson> people, List<LedgerEntry> entries, [LedgerCurrency cur = LedgerCurrency.lyd]) async {
  final file = await exportBytes('expenses_${cur.code}.pdf', await allLedgerPdfBytes(people, entries, cur), 'application/pdf');
  await SharePlus.instance.share(ShareParams(files: [file], subject: 'المصروفات — ${cur.label}'));
}

/// The formatted PDF for all transactions (built, not shared).
Future<Uint8List> allLedgerPdfBytes(List<LedgerPerson> people, List<LedgerEntry> entries, [LedgerCurrency cur = LedgerCurrency.lyd]) async {
  final font = await _loadArabicFont();
  final names = {for (final p in people) p.id: p.name};
  final sorted = _sortedByName(entries, names);
  final t = _totals(entries);
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: font, bold: font),
      header: (ctx) => ctx.pageNumber == 1 ? _pdfHeader('المصروفات — ${cur.label}', subtitle: 'عدد المعاملات: ${entries.length}') : pw.SizedBox(),
      footer: (ctx) => pw.Align(alignment: pw.Alignment.center, child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 9, color: _muted))),
      build: (ctx) => [
        _pdfTable(
          headers: ['الاسم', 'التاريخ', 'النوع', 'المبلغ (${cur.symbol})', 'السبب'],
          cells: [for (final e in sorted) [names[e.personId] ?? '—', _fmtDate(e.date), e.type == LedgerEntryType.lana ? 'لنا' : 'لهم', _m(e.amount), e.reason]],
          flex: const [1.6, 1.3, 0.8, 1.4, 2.6],
          emphasis: 2,
          rowBg: [for (final e in sorted) e.type == LedgerEntryType.lana ? _greenBg : _redBg],
          rowFg: [for (final e in sorted) e.type == LedgerEntryType.lana ? _greenText : _redText],
          numeric: const {1, 3},
        ),
        _pdfSummary(t.lana, t.lahom, cur),
      ],
    ),
  );
  return doc.save();
}

Future<void> exportLedgerExcel(LedgerPerson person, List<LedgerEntry> entries, [LedgerCurrency cur = LedgerCurrency.lyd]) async {
  final t = _totals(entries);
  final rows = <List<XCell>>[
    _xlsxTitle('كشف حساب — ${person.name} (${cur.label})', 4),
    _xlsxNote('تاريخ التصدير: ${_today()} · عدد المعاملات: ${entries.length}', 4),
    [for (final h in ['التاريخ', 'النوع', 'المبلغ (${cur.symbol})', 'السبب']) XCell(h, XStyle.header)],
    for (final e in entries) _xlsxEntryRow(e),
    ..._xlsxSummary(t.lana, t.lahom, 4, cur),
  ];
  final safeName = person.name.replaceAll(RegExp(r'[\\/]'), '_');
  await _shareXlsx('ledger_${safeName}_${cur.code}.xlsx', 'كشف حساب', rows, const [16, 9, 16, 36], 'كشف حساب - ${person.name}');
}

Future<void> exportLedgerPdf(LedgerPerson person, List<LedgerEntry> entries, double balance, [LedgerCurrency cur = LedgerCurrency.lyd]) async {
  final font = await _loadArabicFont();
  final t = _totals(entries);
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: font, bold: font),
      header: (ctx) => ctx.pageNumber == 1 ? _pdfHeader('كشف حساب — ${cur.label}', subtitle: person.name) : pw.SizedBox(),
      footer: (ctx) => pw.Align(alignment: pw.Alignment.center, child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 9, color: _muted))),
      build: (ctx) => [
        _pdfTable(
          headers: ['التاريخ', 'النوع', 'المبلغ (${cur.symbol})', 'السبب'],
          cells: [for (final e in entries) [_fmtDate(e.date), e.type == LedgerEntryType.lana ? 'لنا' : 'لهم', _m(e.amount), e.reason]],
          flex: const [1.3, 0.8, 1.4, 3],
          emphasis: 1,
          rowBg: [for (final e in entries) e.type == LedgerEntryType.lana ? _greenBg : _redBg],
          rowFg: [for (final e in entries) e.type == LedgerEntryType.lana ? _greenText : _redText],
          numeric: const {0, 2},
        ),
        _pdfSummary(t.lana, t.lahom, cur),
      ],
    ),
  );
  final safeName = person.name.replaceAll(RegExp(r'[\\/]'), '_');
  await _sharePdf(doc, 'ledger_${safeName}_${cur.code}.pdf', 'كشف حساب - ${person.name}');
}
