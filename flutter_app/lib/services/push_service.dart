
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// The segment the signed-in customer currently belongs to: trial, paid,
/// expired or none. Offers and notifications are filtered by it, and push
/// notifications are delivered through one FCM topic per segment.
final userSegment = ValueNotifier<String>('none');

const _segments = ['trial', 'paid', 'expired', 'none'];

/// Push notifications are set up for the Android app only.
bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class PushService {
  static String? _topic;
  static bool _started = false;

  /// Asks for notification permission (Android 13+) and subscribes to the
  /// "all" topic. Android only for now: iOS has no push set-up yet.
  static Future<void> start() async {
    if (!_android || _started) return;
    _started = true;
    try {
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      await m.subscribeToTopic('all');
    } catch (_) {
      _started = false;
    }
  }

  /// Keeps the segment topic in step with the customer's subscription.
  static Future<void> setSegment(String segment) async {
    userSegment.value = segment;
    if (!_android || !_started) return;
    final topic = 'seg_$segment';
    if (_topic == topic) return;
    try {
      final m = FirebaseMessaging.instance;
      for (final s in _segments) {
        if ('seg_$s' != topic) await m.unsubscribeFromTopic('seg_$s');
      }
      await m.subscribeToTopic(topic);
      _topic = topic;
    } catch (_) {}
  }

  /// On sign-out, so the next person on this phone doesn't inherit the topics.
  static Future<void> stop() async {
    userSegment.value = 'none';
    if (!_android || !_started) return;
    try {
      final m = FirebaseMessaging.instance;
      await m.unsubscribeFromTopic('all');
      for (final s in _segments) {
        await m.unsubscribeFromTopic('seg_$s');
      }
    } catch (_) {}
    _topic = null;
    _started = false;
  }
}
