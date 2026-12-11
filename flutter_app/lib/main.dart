import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_gate.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'utils/export_utils.dart' show cleanupExportTemp;
import 'services/app_config.dart';

final navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (kIsWeb) {
    // Keep the user's data in the browser too (as the phone app does), so
    // the web app opens instantly and keeps working through short network
    // drops; several tabs share one cache. Cleared on sign-out (AppGate).
    FirebaseFirestore.instance.settings = Settings(
      persistenceEnabled: true,
      webPersistentTabManager: WebPersistentMultipleTabManager(),
    );
  }
  cleanupExportTemp();
  startAppConfig();
  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeController(),
      child: const BankingApp(),
    ),
  );
}

class BankingApp extends StatelessWidget {
  const BankingApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.watch<ThemeController>().colors;
    final scheme = ColorScheme.fromSeed(seedColor: colors.primary, brightness: Brightness.light).copyWith(
      primary: colors.primary,
      surface: colors.bg,
    );
    // Slide transitions with an edge-swipe back gesture on every platform
    // (the WhatsApp feel), instead of Android's default zoom/fade.
    const transitions = PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    });
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'إدارة بطاقاتك',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: colors.bg,
        colorScheme: scheme,
        pageTransitionsTheme: transitions,
        // The classic ripple is lighter than M3's sparkle shader, which
        // stutters on mid-range Android phones.
        splashFactory: InkRipple.splashFactory,
        visualDensity: VisualDensity.standard,
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: colors.text,
          contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: colors.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: colors.bg,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
          // On a computer, sheets stay form-sized instead of spanning the window.
          constraints: const BoxConstraints(maxWidth: 640),
        ),
      ),
      builder: (context, child) {
        // Large system font sizes keep working but can't break fixed-height
        // layouts such as the bottom bar.
        final clamped = MediaQuery.of(context).textScaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.35);
        final app = MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: clamped),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        );
        return app;
      },
      home: const AppGate(),
    );
  }
}
