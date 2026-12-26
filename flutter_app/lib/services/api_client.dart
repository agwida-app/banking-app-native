import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// Our server (holds the SMS and payment provider keys). The web version is
/// served from the same site, so it calls it on its own origin.
String get apiBase => kIsWeb ? '${Uri.base.origin}/api' : 'https://bitaqatak.ly/api';

class ApiException implements Exception {
  final String message;

  /// Machine-readable reason from the server, when given (e.g. 'mail-off').
  final String? reason;
  const ApiException(this.message, {this.reason});
  @override
  String toString() => message;
}

/// POSTs JSON to [path] (e.g. 'otp/send'); with [withAuth] the signed-in
/// user's Firebase ID token proves who is calling. Errors come back as
/// [ApiException] with a message ready to show.
Future<Map<String, dynamic>> apiPost(String path, Map<String, dynamic> body, {bool withAuth = false}) async {
  try {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (withAuth) {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token != null) headers['Authorization'] = 'Bearer $token';
    }
    final res = await http
        .post(Uri.parse('$apiBase/$path'), headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 25));
    Map<String, dynamic> data;
    try {
      data = Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)) as Map);
    } catch (_) {
      data = {};
    }
    if (res.statusCode != 200) {
      throw ApiException((data['error'] as String?) ?? 'حدث خطأ، حاول لاحقاً', reason: data['reason'] as String?);
    }
    return data;
  } on ApiException {
    rethrow;
  } on TimeoutException {
    throw const ApiException('انتهت المهلة، تحقق من اتصالك وحاول مجدداً');
  } on http.ClientException {
    throw const ApiException('تحقق من اتصالك بالإنترنت');
  } catch (_) {
    throw const ApiException('حدث خطأ، حاول لاحقاً');
  }
}
