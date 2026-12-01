import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// App-wide settings the owner controls from the admin panel
/// (Firestore `config/app`). Every field has a safe default, so the app
/// works before the owner has saved anything.
@immutable
class AppConfig {
  /// Regular annual price (LYD).
  final double price;

  /// Discount shown to customers and charged by the server while active.
  final bool discountEnabled;
  final double salePrice;
  final String discountLabel;
  final DateTime? discountEndsAt;

  final int trialDays;
  final int maxDevices;

  /// Support WhatsApp number, international digits only (e.g. 218945888844).
  final String whatsapp;

  const AppConfig({
    this.price = 99,
    this.discountEnabled = false,
    this.salePrice = 79,
    this.discountLabel = 'عرض خاص',
    this.discountEndsAt,
    this.trialDays = 3,
    this.maxDevices = 7,
    this.whatsapp = '218945888844',
  });

  static const defaults = AppConfig();

  /// Prices are 0 (free) or at least 1 LYD (the payment gateway's minimum).
  static bool validPrice(double v) => v.isFinite && (v == 0 || v >= 1);

  /// True while a valid discount is running.
  bool get hasDiscount =>
      discountEnabled && validPrice(salePrice) && salePrice < price && (discountEndsAt == null || discountEndsAt!.isAfter(DateTime.now()));

  /// Nothing to pay right now (price or discount set to 0).
  bool get isFree => effectivePrice == 0;

  /// What the customer pays now.
  double get effectivePrice => hasDiscount ? salePrice : price;

  int get discountPercent => hasDiscount ? ((1 - salePrice / price) * 100).round() : 0;

  String get whatsappUrl => 'https://wa.me/$whatsapp';

  static String money(double v) => v == 0 ? 'مجاناً' : '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2)} د.ل';

  String get priceText => money(effectivePrice);

  /// Price with its period, e.g. "79 د.ل / سنة" or "سنة كاملة مجاناً".
  String get periodText => isFree ? 'سنة كاملة مجاناً' : '$priceText / سنة';

  factory AppConfig.fromMap(Map<String, dynamic>? m) {
    if (m == null) return defaults;
    double d(String k, double def) => (m[k] is num && validPrice((m[k] as num).toDouble())) ? (m[k] as num).toDouble() : def;
    int i(String k, int def, int min, int max) => (m[k] is num) ? (m[k] as num).toInt().clamp(min, max) : def;
    bool b(String k, bool def) => m[k] is bool ? m[k] as bool : def;
    String s(String k, String def) => (m[k] is String && (m[k] as String).trim().isNotEmpty) ? (m[k] as String).trim() : def;
    final ends = m['discountEndsAt'];
    return AppConfig(
      price: d('price', defaults.price),
      discountEnabled: b('discountEnabled', defaults.discountEnabled),
      salePrice: d('salePrice', defaults.salePrice),
      discountLabel: s('discountLabel', defaults.discountLabel),
      discountEndsAt: ends is Timestamp ? ends.toDate() : null,
      trialDays: i('trialDays', defaults.trialDays, 0, 30),
      maxDevices: i('maxDevices', defaults.maxDevices, 1, 20),
      whatsapp: s('whatsapp', defaults.whatsapp).replaceAll(RegExp(r'\D'), ''),
    );
  }

  Map<String, dynamic> toMap() => {
        'price': price,
        'discountEnabled': discountEnabled,
        'salePrice': salePrice,
        'discountLabel': discountLabel,
        'discountEndsAt': discountEndsAt == null ? null : Timestamp.fromDate(discountEndsAt!),
        'trialDays': trialDays,
        'maxDevices': maxDevices,
        'whatsapp': whatsapp,
      };
}

final appConfig = ValueNotifier<AppConfig>(AppConfig.defaults);
StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _configSub;

DocumentReference<Map<String, dynamic>> get appConfigDoc => FirebaseFirestore.instance.collection('config').doc('app');

/// Keeps [appConfig] in sync with what the owner saved. Safe to call again.
void startAppConfig() {
  _configSub ??= appConfigDoc.snapshots().listen(
    (snap) => appConfig.value = AppConfig.fromMap(snap.data()),
    onError: (_) {},
  );
}
