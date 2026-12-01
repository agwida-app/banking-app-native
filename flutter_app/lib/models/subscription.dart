import 'package:cloud_firestore/cloud_firestore.dart';

class SubPlan {
  final String id;
  final String label;
  final int months;
  final int days;
  final double price;
  const SubPlan({required this.id, required this.label, this.months = 0, this.days = 0, required this.price});
}

/// The only plan that can be sold or granted from now on: one year.
const annualPlan = SubPlan(id: '1y', label: 'سنة', months: 12, price: 99);
const subPlans = [annualPlan];

/// Free trial given automatically after registration.
const trialDays = 3;

const trialPlanId = 'trial';

/// Plans that were sold before the switch to a single annual plan. Kept only
/// so existing subscriptions still show a label and count towards revenue.
const _legacyPlans = [
  SubPlan(id: '7d', label: '7 أيام', days: 7, price: 5),
  SubPlan(id: '1m', label: 'شهر', months: 1, price: 45),
  SubPlan(id: '3m', label: '3 أشهر', months: 3, price: 125),
  SubPlan(id: '6m', label: '6 أشهر', months: 6, price: 250),
  SubPlan(id: '12m', label: '12 شهر', months: 12, price: 475),
];

/// List price of a plan id (0 for trials and gifts).
double planPrice(String planId) {
  for (final p in [...subPlans, ..._legacyPlans]) {
    if (p.id == planId) return p.price;
  }
  return 0;
}

DateTime addPlanDuration(int months, int days) {
  final now = DateTime.now();
  if (days > 0) return now.add(Duration(days: days));
  return DateTime(now.year, now.month + months, now.day, now.hour, now.minute, now.second);
}

class DeviceEntry {
  final String uid;
  final String email;
  final String lastSeen;
  final String type;
  const DeviceEntry({required this.uid, required this.email, required this.lastSeen, required this.type});

  factory DeviceEntry.fromMap(Map<String, dynamic> m) => DeviceEntry(
        uid: m['uid'] ?? '',
        email: m['email'] ?? '',
        lastSeen: m['lastSeen'] ?? '',
        type: m['type'] ?? '',
      );

  Map<String, dynamic> toMap() => {'uid': uid, 'email': email, 'lastSeen': lastSeen, 'type': type};
}

class Subscription {
  final String id;
  final String code;
  final String plan;
  final String planLabel;
  final int maxClients;
  final Timestamp? expiresAt;
  final String? usedBy;
  final Timestamp? usedAt;
  final String? usedByEmail;
  final String? createdBy;
  final Timestamp? createdAt;
  final String notes;

  /// Price actually paid, when recorded (online payments, codes created
  /// after prices became editable). Otherwise the plan's list price.
  final double? price;
  final Map<String, DeviceEntry> devices;

  const Subscription({
    required this.id,
    required this.code,
    required this.plan,
    required this.planLabel,
    this.maxClients = 500,
    this.expiresAt,
    this.usedBy,
    this.usedAt,
    this.usedByEmail,
    this.createdBy,
    this.createdAt,
    this.notes = '',
    this.price,
    this.devices = const {},
  });

  int? get daysLeft {
    if (expiresAt == null) return null;
    final exp = expiresAt!.toDate();
    return (exp.difference(DateTime.now()).inHours / 24).ceil();
  }

  factory Subscription.fromDoc(String id, Map<String, dynamic> d) {
    final devicesMap = <String, DeviceEntry>{};
    final rawDevices = d['devices'];
    if (rawDevices is Map) {
      rawDevices.forEach((k, v) {
        if (v is Map) devicesMap[k] = DeviceEntry.fromMap(Map<String, dynamic>.from(v));
      });
    }
    return Subscription(
      id: id,
      code: d['code'] ?? id,
      plan: d['plan'] ?? '',
      planLabel: d['planLabel'] ?? '',
      maxClients: (d['maxClients'] as num?)?.toInt() ?? 500,
      expiresAt: d['expiresAt'],
      usedBy: d['usedBy'],
      usedAt: d['usedAt'],
      usedByEmail: d['usedByEmail'],
      createdBy: d['createdBy'],
      createdAt: d['createdAt'],
      notes: d['notes'] ?? '',
      price: (d['price'] as num?)?.toDouble(),
      devices: devicesMap,
    );
  }
}

/// Revenue of one subscription: what was recorded, else the plan's price.
double subscriptionRevenue(Subscription s) => s.price ?? planPrice(s.plan);
