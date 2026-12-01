import 'package:cloud_firestore/cloud_firestore.dart';

/// Who an offer or notification is meant for. A customer's own segment is one
/// of trial / paid / expired / none (no subscription yet).
const audienceLabels = {
  'all': 'الجميع',
  'trial': 'في التجربة',
  'paid': 'المشتركون',
  'expired': 'المنتهية / بلا اشتراك',
};

bool audienceMatches(String audience, String segment) {
  switch (audience) {
    case 'trial':
      return segment == 'trial';
    case 'paid':
      return segment == 'paid';
    case 'expired':
      return segment == 'expired' || segment == 'none';
    default:
      return true;
  }
}

DateTime? _dt(dynamic v) => v is Timestamp ? v.toDate() : null;

class Offer {
  final String id;
  final String title;
  final String body;
  final String priceText;
  final String audience;
  final bool active;
  final DateTime? endsAt;
  final DateTime? createdAt;

  const Offer({
    required this.id,
    required this.title,
    required this.body,
    this.priceText = '',
    this.audience = 'all',
    this.active = true,
    this.endsAt,
    this.createdAt,
  });

  factory Offer.fromDoc(String id, Map<String, dynamic> d) => Offer(
        id: id,
        title: d['title'] ?? '',
        body: d['body'] ?? '',
        priceText: d['priceText'] ?? '',
        audience: d['audience'] ?? 'all',
        active: d['active'] ?? true,
        endsAt: _dt(d['endsAt']),
        createdAt: _dt(d['createdAt']),
      );

  bool get expired => endsAt != null && endsAt!.isBefore(DateTime.now());

  bool visibleTo(String segment) => active && !expired && audienceMatches(audience, segment);
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String audience;
  final DateTime? createdAt;
  final bool pushSent;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.audience = 'all',
    this.createdAt,
    this.pushSent = false,
  });

  factory AppNotification.fromDoc(String id, Map<String, dynamic> d) => AppNotification(
        id: id,
        title: d['title'] ?? '',
        body: d['body'] ?? '',
        audience: d['audience'] ?? 'all',
        createdAt: _dt(d['createdAt']),
        pushSent: d['pushSent'] ?? false,
      );
}
