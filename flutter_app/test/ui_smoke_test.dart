import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:banking_app/screens/auth_screen.dart';
import 'package:banking_app/screens/legal_screen.dart';
import 'package:banking_app/theme/app_theme.dart';
import 'package:banking_app/widgets/common.dart';

Widget _wrap(Widget child) => ChangeNotifierProvider(
      create: (_) => ThemeController(),
      child: MaterialApp(
        locale: const Locale('ar'),
        builder: (context, c) => Directionality(textDirection: TextDirection.rtl, child: c!),
        home: child,
      ),
    );

void main() {
  testWidgets('register form shows consent checkbox and policy links, no overflow', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(const AuthScreen()));
    await tester.tap(find.text('حساب جديد'));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.text('سياسة الخصوصية'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final kind in LegalKind.values) {
    testWidgets('legal screen $kind renders all sections', (tester) async {
      await tester.pumpWidget(_wrap(LegalScreen(kind: kind)));
      await tester.pumpAndSettle();
      expect(find.textContaining('1. '), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('FadeSlideIn ends fully visible', (tester) async {
    await tester.pumpWidget(_wrap(const Scaffold(body: FadeSlideIn(index: 3, child: Text('row')))));
    await tester.pumpAndSettle();
    final o = tester.widget<Opacity>(find.byType(Opacity));
    expect(o.opacity, 1.0);
  });
}
