import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/subscription.dart';

enum CustomerStatus { trial, paid, gift, expired, none }

const customerStatusLabels = {
  CustomerStatus.trial: 'تجربة',
  CustomerStatus.paid: 'مشترك',
  CustomerStatus.gift: 'هدية',
  CustomerStatus.expired: 'منتهي',
  CustomerStatus.none: 'بلا اشتراك',
};

class Customer {
  final String uid;
  final String name;
  final String email;
  final DateTime? createdAt;
  final DateTime? lastSeenAt;
  final String platform;
  final Subscription? sub;
  final CustomerStatus status;
  final int? daysLeft;

  const Customer({
    required this.uid,
    required this.name,
    required this.email,
    this.createdAt,
    this.lastSeenAt,
    this.platform = '',
    this.sub,
    required this.status,
    this.daysLeft,
  });

  String get displayName => name.isNotEmpty ? name : (email.isNotEmpty ? email : uid);
}

DateTime _expiry(Subscription s) => s.expiresAt?.toDate() ?? DateTime(9999);

DateTime? _ts(dynamic v) => v is Timestamp ? v.toDate() : null;

/// Joins the customer records with their subscriptions. A customer can hold
/// several subscription documents (trial, gifts, paid years): the one that
/// lasts longest decides the status. People who only appear as the user of a
/// subscription (accounts created before customer records existed) are
/// included too.
List<Customer> buildCustomers(List<QueryDocumentSnapshot<Map<String, dynamic>>> userDocs, List<Subscription> subs) {
  final best = <String, Subscription>{};
  for (final s in subs) {
    final u = s.usedBy;
    if (u == null) continue;
    final cur = best[u];
    if (cur == null || _expiry(s).isAfter(_expiry(cur))) best[u] = s;
  }

  Customer make(String uid, {String name = '', String email = '', DateTime? createdAt, DateTime? lastSeenAt, String platform = ''}) {
    final sub = best[uid];
    final days = sub?.daysLeft;
    final status = sub == null
        ? CustomerStatus.none
        : (days != null && days <= 0)
            ? CustomerStatus.expired
            : sub.plan == trialPlanId
                ? CustomerStatus.trial
                : sub.plan == 'gift'
                    ? CustomerStatus.gift
                    : CustomerStatus.paid;
    return Customer(
      uid: uid,
      name: name,
      email: email.isNotEmpty ? email : (sub?.usedByEmail ?? ''),
      createdAt: createdAt ?? _ts(sub?.usedAt),
      lastSeenAt: lastSeenAt,
      platform: platform,
      sub: sub,
      status: status,
      daysLeft: days,
    );
  }

  final out = <Customer>[];
  final seen = <String>{};
  for (final d in userDocs) {
    final m = d.data();
    seen.add(d.id);
    out.add(make(d.id,
        name: m['name'] ?? '',
        email: m['email'] ?? '',
        createdAt: _ts(m['createdAt']),
        lastSeenAt: _ts(m['lastSeenAt']),
        platform: m['platform'] ?? ''));
  }
  for (final uid in best.keys) {
    if (!seen.contains(uid)) out.add(make(uid));
  }
  out.sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
  return out;
}
