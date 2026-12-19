import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

// On the web nothing is written to disk: the file lives in memory and the
// browser shares or downloads it.

Future<XFile> exportText(String name, String content, String mimeType) async {
  // BOM so Excel opens Arabic CSV text correctly.
  final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(content)]);
  return XFile.fromData(bytes, name: name, mimeType: mimeType);
}

Future<XFile> exportBytes(String name, List<int> bytes, String mimeType) async {
  return XFile.fromData(Uint8List.fromList(bytes), name: name, mimeType: mimeType);
}

Future<void> cleanupExportTemp() async {}
