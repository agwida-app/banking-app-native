import 'package:cloud_firestore/cloud_firestore.dart';

enum LedgerEntryType { lana, lahom } // دخول (in, green) / خروج (out, red) — stored names kept for existing data

/// Each expenses entry is in dinars or dollars; the two are kept apart
/// (separate balances, totals and exports), never mixed or converted.
/// Entries saved before this existed have no currency field: dinars.
enum LedgerCurrency { lyd, usd }

extension LedgerCurrencyText on LedgerCurrency {
  String get symbol => this == LedgerCurrency.usd ? r'$' : 'د.ل';
  String get label => this == LedgerCurrency.usd ? 'الدولار' : 'الدينار';
  String get code => this == LedgerCurrency.usd ? 'usd' : 'lyd';
  /// "1,250 د.ل" / "1,250 $"
  String amount(String number) => '$number $symbol';
}

class LedgerPerson {
  final String? id;
  final String name;
  final String? uid;
  final Timestamp? createdAt;

  const LedgerPerson({this.id, required this.name, this.uid, this.createdAt});

  factory LedgerPerson.fromDoc(String id, Map<String, dynamic> d) => LedgerPerson(
        id: id,
        name: d['name'] ?? '',
        uid: d['uid'],
        createdAt: d['createdAt'],
      );

  Map<String, dynamic> toMap() => {'name': name};
}

class LedgerEntry {
  final String? id;
  final String personId;
  final LedgerEntryType type;
  final double amount;
  final String reason;
  final DateTime date;
  final LedgerCurrency currency;
  final String? uid;
  final Timestamp? createdAt;

  const LedgerEntry({
    this.id,
    required this.personId,
    required this.type,
    required this.amount,
    required this.reason,
    required this.date,
    this.currency = LedgerCurrency.lyd,
    this.uid,
    this.createdAt,
  });

  factory LedgerEntry.fromDoc(String id, Map<String, dynamic> d) {
    final rawDate = d['date'];
    DateTime date;
    if (rawDate is Timestamp) {
      date = rawDate.toDate();
    } else if (rawDate is String) {
      date = DateTime.tryParse(rawDate) ?? DateTime.now();
    } else {
      date = DateTime.now();
    }
    return LedgerEntry(
      id: id,
      personId: d['personId'] ?? '',
      type: (d['type'] ?? 'lana') == 'lahom' ? LedgerEntryType.lahom : LedgerEntryType.lana,
      amount: (d['amount'] as num?)?.toDouble() ?? 0,
      reason: d['reason'] ?? '',
      date: date,
      currency: d['currency'] == 'usd' ? LedgerCurrency.usd : LedgerCurrency.lyd,
      uid: d['uid'],
      createdAt: d['createdAt'],
    );
  }

  Map<String, dynamic> toMap() => {
        'personId': personId,
        'type': type == LedgerEntryType.lahom ? 'lahom' : 'lana',
        'amount': amount,
        'reason': reason,
        'date': Timestamp.fromDate(date),
        'currency': currency.code,
      };
}
