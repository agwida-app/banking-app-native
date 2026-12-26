import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'main.dart' show navigatorKey;
import 'models/subscription.dart' show trialPlanId;
import 'screens/activation_screen.dart';
import 'screens/admin_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/reset_password_confirm_screen.dart';
import 'screens/verify_email_screen.dart';
import 'services/push_service.dart';
import 'services/user_service.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';
import 'widgets/welcome_overlay.dart';
import 'utils/web_page.dart';
import 'services/app_config.dart';

const adminUid = 'yel5HGeqTfXRUmraIzfZK4XVhrS2';

class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  User? user;
  bool ready = false;
  String? subStatus; // null(loading) | none | expired | active | device_limit
  int? subDays;
  bool isTrial = false;
  bool wasTrial = false;
  String? _registeredSubId;
  // Greet the user with the logo animation each time they enter the app.
  bool _welcomePending = false;
  // New accounts confirm their email (and phone, when SMS codes are on).
  bool _emailOk = true;

  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSub;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subSub;

  Future<void> _clearWebCache() async {
    try {
      await FirebaseFirestore.instance.terminate();
      await FirebaseFirestore.instance.clearPersistence();
    } catch (_) {}
    reloadPage();
  }

  @override
  void initState() {
    super.initState();
    _authSub = FirebaseAuth.instance.authStateChanges().listen((u) {
      // Web: signing out wipes this browser's copy of the data (shared or
      // public computers), then reloads into a fresh, signed-out app.
      if (kIsWeb && u == null && user != null) {
        _clearWebCache();
        return;
      }
      // Always drop the previous user's subscription listener first, so a
      // stale stream can never push state for an account that signed out.
      _subSub?.cancel();
      _subSub = null;
      final isNewEntry = u != null && u.uid != user?.uid;
      setState(() {
        user = u;
        ready = true;
        subStatus = null;
        subDays = null;
        isTrial = false;
        wasTrial = false;
        if (isNewEntry) _welcomePending = true;
        _emailOk = u == null || _emailConfirmed(u);
      });
      _registeredSubId = null;
      if (u != null) {
        touchProfile(u);
        PushService.start();
        _watchSubscription(u);
      } else {
        PushService.stop();
      }
    });
    registrationInProgress.addListener(_onRegistrationChanged);
    _initDeepLinks();
  }

  // Email accounts confirm their email (link); phone accounts were confirmed
  // by SMS code before the account was created.
  bool _emailConfirmed(User u) => u.uid == adminUid || isPhoneAccount(u) || u.emailVerified;

  void _onRegistrationChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initDeepLinks() async {
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) _handleLink(initial);
    } catch (_) {}
    _linkSub = _appLinks.uriLinkStream.listen(_handleLink, onError: (_) {});
  }

  void _handleLink(Uri uri) {
    // Only act on the password-reset links Firebase emails for this project.
    if (uri.scheme != 'https' || uri.host != 'agwida-39e21.firebaseapp.com') return;
    final mode = uri.queryParameters['mode'];
    final oobCode = uri.queryParameters['oobCode'];
    if (oobCode == null) return;
    if (mode == 'verifyEmail' || mode == 'verifyAndChangeEmail') {
      _applyEmailVerification(oobCode, changed: mode == 'verifyAndChangeEmail');
      return;
    }
    if (mode != 'resetPassword') return;
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => ResetPasswordConfirmScreen(oobCode: oobCode)),
    );
  }

  /// The confirmation link from the email opened the app instead of the
  /// browser: confirm it here.
  Future<void> _applyEmailVerification(String oobCode, {bool changed = false}) async {
    try {
      await FirebaseAuth.instance.applyActionCode(oobCode);
      if (changed) {
        // The account's email was switched (email linked from settings);
        // Firebase ends the current session.
        await FirebaseAuth.instance.signOut();
        _toast('تم ربط بريدك الإلكتروني، سجّل الدخول من جديد ببريدك أو برقم هاتفك');
        return;
      }
      await FirebaseAuth.instance.currentUser?.reload();
      final u = FirebaseAuth.instance.currentUser;
      if (mounted && u != null && u.emailVerified) setState(() => _emailOk = true);
      _toast('تم تأكيد بريدك الإلكتروني');
    } catch (_) {
      _toast('رابط التأكيد غير صالح أو منتهي، اطلب رابطاً جديداً');
    }
  }

  void _toast(String msg) {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;
    ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    registrationInProgress.removeListener(_onRegistrationChanged);
    _linkSub?.cancel();
    _authSub?.cancel();
    _subSub?.cancel();
    super.dispose();
  }

  void _watchSubscription(User u) {
    if (u.uid == adminUid) {
      setState(() {
        subStatus = 'active';
        subDays = 9999;
      });
      PushService.setSegment('paid');
      return;
    }

    _subSub = FirebaseFirestore.instance
        .collection('subscriptions')
        .where('usedBy', isEqualTo: u.uid)
        .snapshots()
        .listen((snap) async {
      if (!mounted || user?.uid != u.uid) return;
      if (snap.docs.isEmpty) {
        setState(() => subStatus = 'none');
        PushService.setSegment('none');
        return;
      }

      // A user can hold several subscription documents (trial, then a paid
      // year, or old plans): the one that lasts longest decides access.
      DateTime expiryOf(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
          (d.data()['expiresAt'] as Timestamp?)?.toDate() ?? DateTime(9999);
      final docs = snap.docs.toList()..sort((a, b) => expiryOf(b).compareTo(expiryOf(a)));
      final subDoc = docs.first;
      final data = subDoc.data();
      final expTs = data['expiresAt'] as Timestamp?;
      final exp = expTs?.toDate();
      final days = exp == null ? null : (exp.difference(DateTime.now()).inHours / 24).ceil();
      setState(() {
        subDays = days;
        isTrial = data['plan'] == trialPlanId;
        wasTrial = isTrial;
      });

      if (days != null && days <= 0) {
        setState(() => subStatus = 'expired');
        PushService.setSegment('expired');
        return;
      }
      PushService.setSegment(isTrial ? 'trial' : 'paid');

      try {
        final deviceId = await getOrCreateDeviceId();
        final devices = Map<String, dynamic>.from(data['devices'] ?? {});
        final known = devices.containsKey(deviceId);
        if (!known && devices.length >= appConfig.value.maxDevices) {
          if (mounted) setState(() => subStatus = 'device_limit');
          return;
        }
        // Register this device once per session (or when it is new). Writing
        // on every snapshot would retrigger this very listener in a loop, and
        // awaiting the write would hang the splash screen while offline.
        if (!known || _registeredSubId != subDoc.id) {
          _registeredSubId = subDoc.id;
          subDoc.reference.update({
            'devices.$deviceId': {
              'uid': u.uid,
              'email': accountLabel(u),
              'lastSeen': DateTime.now().toIso8601String(),
              'type': platformName(),
            },
          }).then((_) {}, onError: (_) {});
        }
        if (mounted) setState(() => subStatus = 'active');
      } catch (_) {
        if (mounted) setState(() => subStatus = 'active');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    // Every switch between the entry screens (splash, sign-in, activation,
    // home) cross-fades the same way instead of cutting abruptly.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: fadeSlideTransition,
      child: _screen(colors),
    );
  }

  Widget _screen(AppColors colors) {
    // While an account is being created, keep the sign-up form mounted until
    // Firebase has actually created it: swapping to the splash right away
    // threw away the form and its error message (e.g. email already in use),
    // so a failed sign-up silently landed back on an empty login tab.
    if (!ready || (registrationInProgress.value && user != null)) {
      return _SplashLoading(key: const ValueKey('splash'), colors: colors);
    }
    if (user != null && !_emailOk) {
      return VerifyEmailScreen(
        key: const ValueKey('verify_email'),
        user: user!,
        onVerified: () {
          if (mounted) setState(() => _emailOk = true);
        },
      );
    }
    if (user != null && subStatus == null) {
      return _SplashLoading(key: const ValueKey('splash'), colors: colors);
    }

    if (user != null && subStatus == 'device_limit') {
      return Scaffold(
        key: const ValueKey('device_limit'),
        backgroundColor: colors.bg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.phonelink_erase, size: 50, color: colors.textMuted),
                const SizedBox(height: 16),
                Text('تجاوزت الحد الأقصى للأجهزة',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: colors.text)),
                const SizedBox(height: 10),
                Text(
                  'اشتراكك مسجّل على ${appConfig.value.maxDevices} أجهزة وهو الحد الأقصى.\nتواصل مع المسؤول لإعادة ضبط أجهزتك.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: colors.textMuted, height: 1.5),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary),
                  onPressed: () => FirebaseAuth.instance.signOut(),
                  child: const Text('تسجيل خروج'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (user == null) return const AuthScreen(key: ValueKey('auth'));
    if (subStatus == 'none' || subStatus == 'expired') {
      return ActivationScreen(key: const ValueKey('activation'), user: user!, subStatus: subStatus!, wasTrial: wasTrial);
    }
    return Stack(
      key: ValueKey('home_${user!.uid}'),
      children: [
        HomeScreen(subDays: subDays, isAdmin: user!.uid == adminUid, isTrial: isTrial),
        if (_welcomePending)
          Positioned.fill(
            child: WelcomeOverlay(
              onDone: () {
                if (mounted) setState(() => _welcomePending = false);
              },
            ),
          ),
      ],
    );
  }
}

class AdminRoute extends StatelessWidget {
  const AdminRoute({super.key});
  @override
  Widget build(BuildContext context) => const AdminScreen();
}

class _SplashLoading extends StatefulWidget {
  final AppColors colors;
  const _SplashLoading({super.key, required this.colors});

  @override
  State<_SplashLoading> createState() => _SplashLoadingState();
}

class _SplashLoadingState extends State<_SplashLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
  late final Animation<double> _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  late final Animation<double> _scale = Tween(begin: 0.85, end: 1.0).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Same navy as the logo and the welcome intro, so the hand-over between
    // them is seamless.
    return Scaffold(
      backgroundColor: const Color(0xFF070E24),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -0.1), radius: 1.0, colors: [Color(0xFF0E2560), Color(0xFF070E24)]),
        ),
        alignment: Alignment.center,
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppLogo(size: 150),
                const SizedBox(height: 28),
                const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFFE1C169))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
