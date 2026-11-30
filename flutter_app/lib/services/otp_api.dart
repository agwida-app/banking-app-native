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

  /// New account with a phone number: confirms the code and creates the
  /// account; returns the alias email to sign in with.
  static Future<String> verifyRegister(String phone, String code, String name, String password) async {
    final data = await apiPost('otp/verify', {'phone': phone, 'purpose': 'register', 'code': code, 'name': name, 'password': password});
    return data['email'] as String;
  }

  /// Confirms the code and sets [newPassword]; returns the account's email.
  static Future<String?> verifyReset(String phone, String code, String newPassword) async {
    final data = await apiPost('otp/verify', {'phone': phone, 'purpose': 'reset', 'code': code, 'newPassword': newPassword});
    return data['email'] as String?;
  }

  /// Email code: 'verify' (the signed-in user's own email) or 'reset'
  /// (forgotten password, [email] required).
  static Future<void> emailSend(String purpose, {String? email}) async {
    await apiPost('otp/email-send', {'purpose': purpose, if (email != null) 'email': email}, withAuth: purpose == 'verify');
  }

  static Future<void> emailVerify(String code) async {
    await apiPost('otp/email-verify', {'purpose': 'verify', 'code': code}, withAuth: true);
  }

  /// Confirms the emailed code and sets [newPassword]; returns the email.
  static Future<String?> emailReset(String email, String code, String newPassword) async {
    final d = await apiPost('otp/email-verify', {'purpose': 'reset', 'email': email, 'code': code, 'newPassword': newPassword});
    return d['email'] as String?;
  }
}
