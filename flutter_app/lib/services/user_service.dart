import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/subscription.dart';
import 'app_config.dart';

/// True from the moment sign-up starts until the profile and free trial have
/// been written, so the gate shows the splash instead of flashing the
/// activation screen for a user who is about to receive a trial.
final registrationInProgress = ValueNotifier<bool>(false);


/// Accounts created with a phone number sign in with phone + password.
/// Firebase password sign-in needs an email, so they get a fixed alias that is
/// never written to. The server builds the same alias.
const phoneAccountDomain = 'phone.bitaqatak.app';

String phoneAliasEmail(String e164) => '${e164.replaceAll('+', '')}@$phoneAccountDomain';

bool isPhoneAccount(User user) => (user.email ?? '').endsWith('@$phoneAccountDomain');

/// What to show for an account: the phone for phone accounts, else the email.
String accountLabel(User user) {
  if (isPhoneAccount(user)) return user.phoneNumber ?? '+${user.email!.split('@').first}';
  return user.email ?? user.uid;
}

/// Turns what people type (0912345678, 912345678, 00218..., +218...) into
/// the international form Firebase expects. Libya is the default country.
String? normalizePhone(String input) {
  var d = input.replaceAll(RegExp(r'[\s\-()]'), '');
  if (d.startsWith('00')) d = '+${d.substring(2)}';
  if (!d.startsWith('+')) {
    if (d.startsWith('0')) d = d.substring(1);
    d = '+218$d';
  }
  return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(d) ? d : null;
}

const maxTrialsPerDevice = 3;

String platformName() => kIsWeb ? 'Web' : (defaultTargetPlatform == TargetPlatform.iOS ? 'iPhone' : 'Android');

String _generateDeviceId() {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final rnd = Random.secure();
  final rand = List.generate(9, (_) => chars[rnd.nextInt(chars.length)]).join();
  return 'dev_${rand}_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
}

Future<String> getOrCreateDeviceId() async {
  final prefs = await SharedPreferences.getInstance();
  var id = prefs.getString('deviceId');
  if (id == null) {
    id = _generateDeviceId();
    await prefs.setString('deviceId', id);
  }
  return id;
}

/// Creates (or refreshes) the customer record the owner console reads.
/// Fire-and-forget: it must never block or break sign-in.
void touchProfile(User user, {String? name}) {
  final ref = FirebaseFirestore.instance.collection('registeredUsers').doc(user.uid);
  ref.update({'lastSeenAt': FieldValue.serverTimestamp(), 'platform': platformName()}).then((_) {}, onError: (e) {
    if (e is FirebaseException && e.code == 'not-found') {
      ref.set({
        'uid': user.uid,
        'name': name ?? user.displayName ?? '',
        'email': accountLabel(user),
        'createdAt': FieldValue.serverTimestamp(),
        'lastSeenAt': FieldValue.serverTimestamp(),
        'platform': platformName(),
      }).then((_) {}, onError: (_) {});
    }
  });
}

/// Gives a newly registered account its 3-day free trial: one TRIAL_<uid>
/// subscription per account, and at most [maxTrialsPerDevice] per device.
/// The Firestore rules bound the expiry and the fields it may contain.
Future<void> startFreeTrial(User user, String name) async {
  final db = FirebaseFirestore.instance;
  final deviceId = await getOrCreateDeviceId();
  final deviceRef = db.collection('usedTrialDevices').doc(deviceId);
  final deviceSnap = await deviceRef.get();
  final used = deviceSnap.exists ? ((deviceSnap.data()?['count'] as num?)?.toInt() ?? 0) : 0;
  if (used >= maxTrialsPerDevice) return;

  final days = appConfig.value.trialDays;
  if (days <= 0) return; // trial turned off by the owner
  final expires = DateTime.now().add(Duration(days: days));
  final batch = db.batch();
  batch.set(db.collection('subscriptions').doc('TRIAL_${user.uid}'), {
    'code': 'TRIAL_${user.uid}',
    'plan': trialPlanId,
    'planLabel': 'تجربة مجانية ($days أيام)',
    'maxClients': 500,
    'expiresAt': Timestamp.fromDate(expires),
    'usedBy': user.uid,
    'usedAt': FieldValue.serverTimestamp(),
    'usedByEmail': accountLabel(user),
    'createdBy': 'system_trial',
    'createdAt': FieldValue.serverTimestamp(),
    'notes': name,
    'devices': <String, dynamic>{},
  });
  if (deviceSnap.exists) {
    batch.update(deviceRef, {'count': used + 1, 'lastUid': user.uid, 'updatedAt': FieldValue.serverTimestamp()});
  } else {
    batch.set(deviceRef, {'deviceId': deviceId, 'count': 1, 'firstUid': user.uid, 'lastUid': user.uid, 'createdAt': FieldValue.serverTimestamp(), 'updatedAt': FieldValue.serverTimestamp()});
  }
  await batch.commit();
}
