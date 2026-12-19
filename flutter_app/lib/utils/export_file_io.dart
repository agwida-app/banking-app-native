import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<XFile> exportText(String name, String content, String mimeType) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  await file.writeAsString(content, encoding: utf8);
  return XFile(file.path, mimeType: mimeType, name: name);
}

Future<XFile> exportBytes(String name, List<int> bytes, String mimeType) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes);
  return XFile(file.path, mimeType: mimeType, name: name);
}

/// Exports contain personal data; the share sheet needs the file to exist
/// until the receiving app has read it, so stale export files are purged at
/// the next launch rather than right after sharing.
Future<void> cleanupExportTemp() async {
  try {
    final dir = await getTemporaryDirectory();
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (name == 'clients_export.csv' ||
          name == 'clients_export.pdf' ||
          name == 'expenses_export.csv' ||
          name == 'expenses_export.pdf' ||
          name.startsWith('ledger_')) {
        await e.delete();
      }
    }
  } catch (_) {}
}
