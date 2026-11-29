import 'api_client.dart';

export 'api_client.dart' show ApiException;

/// SMS codes, sent and checked by our server through the Libyan SMS provider.
class OtpApi {
  /// Sends a code. [purpose] is 'link' (signed-in user confirms the phone)
  /// or 'reset' (forgotten password). Returns the number as the server saw it.
  static Future<String> send(String phone, String purpose) async {
    final data = await apiPost('otp/send', {'phone': phone, 'purpose': purpose}, withAuth: purpose == 'link');
    return (data['phone'] as String?) ?? phone;
  }

  /// Confirms the code and saves the number on the signed-in account.
  static Future<void> verifyLink(String phone, String code) async {
    await apiPost('otp/verify', {'phone': phone, 'purpose': 'link', 'code': code}, withAuth: true);
  }

  /// Confirms the code and sets [newPassword]; returns the account's email.
  static Future<String?> verifyReset(String phone, String code, String newPassword) async {
    final data = await apiPost('otp/verify', {'phone': phone, 'purpose': 'reset', 'code': code, 'newPassword': newPassword});
    return data['email'] as String?;
  }
}
