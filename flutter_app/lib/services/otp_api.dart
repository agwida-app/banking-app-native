import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';

/// Server that sends and checks SMS codes through the Libyan SMS provider.
/// The provider key lives only on the server.
const _otpBase = 'https://banking-app-pink-six.vercel.app/api/otp';

class OtpException implements Exception {
  final String message;
  const OtpException(this.message);
  @override
  String toString() => message;
}

class OtpApi {
  static Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, {bool withAuth = false}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(Uri.parse('$_otpBase/$path'));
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
        throw OtpException((data['error'] as String?) ?? 'حدث خطأ، حاول لاحقاً');
      }
      return data;
    } on OtpException {
      rethrow;
    } on SocketException {
      throw const OtpException('تحقق من اتصالك بالإنترنت');
    } on TimeoutException {
      throw const OtpException('انتهت المهلة، تحقق من اتصالك وحاول مجدداً');
    } catch (_) {
      throw const OtpException('حدث خطأ، حاول لاحقاً');
    } finally {
      client.close();
    }
  }

  /// Sends a code. [purpose] is 'link' (signed-in user confirms the phone)
  /// or 'reset' (forgotten password). Returns the number as the server saw it.
  static Future<String> send(String phone, String purpose) async {
    final data = await _post('send', {'phone': phone, 'purpose': purpose}, withAuth: purpose == 'link');
    return (data['phone'] as String?) ?? phone;
  }

  /// Confirms the code and saves the number on the signed-in account.
  static Future<void> verifyLink(String phone, String code) async {
    await _post('verify', {'phone': phone, 'purpose': 'link', 'code': code}, withAuth: true);
  }

  /// Confirms the code and sets [newPassword]; returns the account's email.
  static Future<String?> verifyReset(String phone, String code, String newPassword) async {
    final data = await _post('verify', {'phone': phone, 'purpose': 'reset', 'code': code, 'newPassword': newPassword});
    return data['email'] as String?;
  }
}
