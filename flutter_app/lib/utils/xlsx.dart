import 'dart:convert';
import 'dart:typed_data';

/// A minimal .xlsx writer (one sheet, right-to-left, a fixed set of calm
/// styles). Pure Dart with no dependencies, so it works on Android and web.
///
/// The file is an uncompressed ("stored") zip of the few XML parts Excel,
/// Google Sheets and Numbers need.

/// Cell styles, matching `_stylesXml` (the index is the `s` attribute).
enum XStyle {
  normal, // 0
  header, // 1 navy fill, gold bold text
  greenRow, // 2 soft green fill
  redRow, // 3 soft red fill
  greenTag, // 4 soft green fill, green bold text
  redTag, // 5 soft red fill, red bold text
  greenNum, // 6 soft green fill, number
  redNum, // 7 soft red fill, number
  sumLabel, // 8 soft gold fill, bold
  sumGreenNum, // 9 soft gold fill, green bold number
  sumRedNum, // 10 soft gold fill, red bold number
  plain, // 11 bordered
  plainNum, // 12 bordered number
  title, // 13 big bold navy
  sumGreenText, // 14 soft gold fill, green bold text
  sumRedText, // 15 soft gold fill, red bold text
  sumNeutral, // 16 soft gold fill, bold navy text
  muted, // 17 small grey text
  amberTag, // 18 soft amber fill, amber bold text
}

class XCell {
  final Object? value; // String, num or null
  final XStyle style;
  const XCell(this.value, [this.style = XStyle.plain]);
}

/// Builds the workbook. [rows] are written top to bottom; [widths] are the
/// column widths in characters (first column first; the sheet is RTL so the
/// first column shows on the right).
Uint8List buildXlsx({required String sheetName, required List<List<XCell>> rows, required List<double> widths}) {
  final files = <String, List<int>>{
    '[Content_Types].xml': utf8.encode(_contentTypes),
    '_rels/.rels': utf8.encode(_rootRels),
    'xl/workbook.xml': utf8.encode(_workbook(sheetName)),
    'xl/_rels/workbook.xml.rels': utf8.encode(_workbookRels),
    'xl/styles.xml': utf8.encode(_stylesXml),
    'xl/worksheets/sheet1.xml': utf8.encode(_sheet(rows, widths)),
  };
  return _zipStored(files);
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // XML 1.0 forbids most control characters.
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _colName(int i) {
  var n = i + 1;
  var s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _sheet(List<List<XCell>> rows, List<double> widths) {
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
    ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
    ..write('<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>')
    ..write('<sheetViews><sheetView workbookViewId="0" rightToLeft="1"/></sheetViews>')
    ..write('<sheetFormatPr defaultRowHeight="20"/>')
    ..write('<cols>');
  for (var i = 0; i < widths.length; i++) {
    b.write('<col min="${i + 1}" max="${i + 1}" width="${widths[i]}" customWidth="1"/>');
  }
  b.write('</cols><sheetData>');
  for (var r = 0; r < rows.length; r++) {
    final big = rows[r].any((c) => c.style == XStyle.title || c.style == XStyle.header);
    b.write('<row r="${r + 1}"${big ? ' ht="26" customHeight="1"' : ''}>');
    for (var c = 0; c < rows[r].length; c++) {
      final cell = rows[r][c];
      final ref = '${_colName(c)}${r + 1}';
      final s = cell.style.index;
      final v = cell.value;
      if (v == null || (v is String && v.isEmpty)) {
        b.write('<c r="$ref" s="$s"/>');
      } else if (v is num) {
        b.write('<c r="$ref" s="$s"><v>$v</v></c>');
      } else {
        b.write('<c r="$ref" s="$s" t="inlineStr"><is><t xml:space="preserve">${_esc(v.toString())}</t></is></c>');
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData><pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.3" footer="0.3"/><pageSetup orientation="portrait" fitToWidth="1" fitToHeight="0"/></worksheet>');
  return b.toString();
}

const _contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
    '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
    '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
    '</Types>';

const _rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
    '</Relationships>';

String _workbook(String name) {
  // Sheet names: max 31 chars, none of []:*?/\
  final safe = name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ');
  final n = safe.length > 31 ? safe.substring(0, 31) : safe;
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<bookViews><workbookView/></bookViews>'
      '<sheets><sheet name="${_esc(n)}" sheetId="1" r:id="rId1"/></sheets></workbook>';
}

const _workbookRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
    '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
    '</Relationships>';

// Calm colours: soft fills, muted text — nothing loud.
//  navy 0E2560 · gold E1C169 · green text 2E7D4F on EAF5EE
//  red text B04A4A on FBEDED · amber text 9A6A12 on FBF3E2 · summary F6EFDC
const _stylesXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.00"/></numFmts>'
    '<fonts count="7">'
    '<font><sz val="11"/><color rgb="FF1F2A44"/><name val="Arial"/></font>' // 0
    '<font><b/><sz val="11"/><color rgb="FFE1C169"/><name val="Arial"/></font>' // 1 header
    '<font><b/><sz val="11"/><color rgb="FF2E7D4F"/><name val="Arial"/></font>' // 2 green
    '<font><b/><sz val="11"/><color rgb="FFB04A4A"/><name val="Arial"/></font>' // 3 red
    '<font><b/><sz val="11"/><color rgb="FF0E2560"/><name val="Arial"/></font>' // 4 bold navy
    '<font><b/><sz val="15"/><color rgb="FF0E2560"/><name val="Arial"/></font>' // 5 title
    '<font><sz val="10"/><color rgb="FF6B7385"/><name val="Arial"/></font>' // 6 muted
    '</fonts>'
    '<fills count="7">'
    '<fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF0E2560"/></patternFill></fill>' // 2 navy
    '<fill><patternFill patternType="solid"><fgColor rgb="FFEAF5EE"/></patternFill></fill>' // 3 green
    '<fill><patternFill patternType="solid"><fgColor rgb="FFFBEDED"/></patternFill></fill>' // 4 red
    '<fill><patternFill patternType="solid"><fgColor rgb="FFF6EFDC"/></patternFill></fill>' // 5 gold
    '<fill><patternFill patternType="solid"><fgColor rgb="FFFBF3E2"/></patternFill></fill>' // 6 amber
    '</fills>'
    '<borders count="2">'
    '<border><left/><right/><top/><bottom/><diagonal/></border>'
    '<border><left style="thin"><color rgb="FFE3DCCB"/></left><right style="thin"><color rgb="FFE3DCCB"/></right>'
    '<top style="thin"><color rgb="FFE3DCCB"/></top><bottom style="thin"><color rgb="FFE3DCCB"/></bottom><diagonal/></border>'
    '</borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="19">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>' // 0 normal
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>' // 1 header
    '<xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 2
    '<xf numFmtId="0" fontId="0" fillId="4" borderId="1" xfId="0" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 3
    '<xf numFmtId="0" fontId="2" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>' // 4
    '<xf numFmtId="0" fontId="3" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>' // 5
    '<xf numFmtId="164" fontId="0" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 6
    '<xf numFmtId="164" fontId="0" fillId="4" borderId="1" xfId="0" applyNumberFormat="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 7
    '<xf numFmtId="0" fontId="4" fillId="5" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 8
    '<xf numFmtId="164" fontId="2" fillId="5" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 9
    '<xf numFmtId="164" fontId="3" fillId="5" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 10
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 11
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 12
    '<xf numFmtId="0" fontId="5" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 13
    '<xf numFmtId="0" fontId="2" fillId="5" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 14
    '<xf numFmtId="0" fontId="3" fillId="5" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 15
    '<xf numFmtId="0" fontId="4" fillId="5" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>' // 16
    '<xf numFmtId="0" fontId="6" fillId="0" borderId="0" xfId="0" applyFont="1"/>' // 17
    '<xf numFmtId="0" fontId="4" fillId="6" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>' // 18
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

// ---------- zip (stored, no compression) ----------

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

Uint8List _zipStored(Map<String, List<int>> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  var offset = 0;
  void u16(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
  const dosTime = 0, dosDate = 0x21; // 1980-01-01
  for (final e in files.entries) {
    final name = utf8.encode(e.key);
    final data = e.value;
    final crc = _crc32(data);
    final local = BytesBuilder();
    u32(local, 0x04034b50);
    u16(local, 20);
    u16(local, 0x0800); // UTF-8 names
    u16(local, 0); // stored
    u16(local, dosTime);
    u16(local, dosDate);
    u32(local, crc);
    u32(local, data.length);
    u32(local, data.length);
    u16(local, name.length);
    u16(local, 0);
    local.add(name);
    local.add(data);
    final bytes = local.takeBytes();
    out.add(bytes);

    u32(central, 0x02014b50);
    u16(central, 20);
    u16(central, 20);
    u16(central, 0x0800);
    u16(central, 0);
    u16(central, dosTime);
    u16(central, dosDate);
    u32(central, crc);
    u32(central, data.length);
    u32(central, data.length);
    u16(central, name.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0);
    u32(central, offset);
    central.add(name);
    offset += bytes.length;
  }
  final cd = central.takeBytes();
  out.add(cd);
  final end = BytesBuilder();
  u32(end, 0x06054b50);
  u16(end, 0);
  u16(end, 0);
  u16(end, files.length);
  u16(end, files.length);
  u32(end, cd.length);
  u32(end, offset);
  u16(end, 0);
  out.add(end.takeBytes());
  return out.takeBytes();
}
