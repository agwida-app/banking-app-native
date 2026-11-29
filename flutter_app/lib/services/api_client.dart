import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

/// Our server on Vercel (holds the SMS and payment provider keys).
const apiBase = 'https://banking-app-pink-six.vercel.app/api';

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);
  @override
  String toString() => message;
}

/// POSTs JSON to [path] (e.g. 'otp/send'); with [withAuth] the signed-in
/// user's Firebase ID token proves who is calling. Errors come back as
/// [ApiException] with a message ready to show.
Future<Map<String, dynamic>> apiPost(String path, Map<String, dynamic> body, {bool withAuth = false}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.postUrl(Uri.parse('$apiBase/$path'));
    req.headers.contentType = ContentType.json;
    if (withAuth) {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close().timeout(const Duration(seconds: 25));
    final text = await res.transform(utf8.decoder).join();
    Map<String, dynamic> data;
    try {
      data = Map<String, dynamic>.from(jsonDecode(text) as Map);
    } catch (_) {
      data = {};
    }
    if (res.statusCode != 200) {
      throw ApiException((data['error'] as String?) ?? 'حدث خطأ، حاول لاحقاً');
    }
    return data;
  } on ApiException {
    rethrow;
  } on SocketException {
    throw const ApiException('تحقق من اتصالك بالإنترنت');
  } on TimeoutException {
    throw const ApiException('انتهت المهلة، تحقق من اتصالك وحاول مجدداً');
  } catch (_) {
    throw const ApiException('حدث خطأ، حاول لاحقاً');
  } finally {
    client.close();
  }
}
