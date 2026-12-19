import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

export 'api_client.dart' show ApiException;


class PaymentStart {
  final String paymentId;

  /// Ezone Pay page to open; null when the year was granted for free.
  final String? url;
  final bool free;
  const PaymentStart(this.paymentId, this.url, {this.free = false});
}

class PayMethod {
  final int id;
  final String name;
  final String? logoUrl;
  const PayMethod(this.id, this.name, this.logoUrl);
}

class PayApi {
  static const _pendingKey = 'pending_payment_id';

  /// Online payment methods to offer (may be empty: then the customer
  /// chooses on the payment page).
  static Future<List<PayMethod>> methods() async {
    final d = await apiPost('pay/methods', {}, withAuth: true);
    final raw = (d['methods'] as List?) ?? const [];
    return [
      for (final m in raw)
        if (m is Map && m['id'] is num && m['name'] is String)
          PayMethod((m['id'] as num).toInt(), m['name'] as String, m['logoUrl'] as String?),
    ];
  }

  /// Starts a payment (optionally for one [methodId]); the price is decided
  /// by the server.
  static Future<PaymentStart> create({int? methodId}) async {
    final d = await apiPost('pay/create', {if (methodId != null) 'methodId': methodId}, withAuth: true);
    if (d['free'] == true) return PaymentStart(d['paymentId'] as String, null, free: true);
    final start = PaymentStart(d['paymentId'] as String, d['url'] as String);
    await _setPending(start.paymentId);
    return start;
  }

  /// 'paid' | 'pending' | 'failed' | 'expired'. When 'paid' the year has
  /// already been added to the account.
  static Future<String> status(String paymentId) async {
    final d = await apiPost('pay/status', {'paymentId': paymentId}, withAuth: true);
    final s = (d['status'] as String?) ?? 'pending';
    if (s != 'pending') await _setPending(null);
    return s;
  }

  /// A payment started earlier (e.g. the app was closed while paying).
  static Future<String?> pending() async {
    try {
      return (await SharedPreferences.getInstance()).getString(_pendingKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _setPending(String? id) async {
    try {
      final p = await SharedPreferences.getInstance();
      id == null ? await p.remove(_pendingKey) : await p.setString(_pendingKey, id);
    } catch (_) {}
  }
}
