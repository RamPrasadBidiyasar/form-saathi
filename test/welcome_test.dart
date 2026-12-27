// First-run guide and undo for removed pages.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/files.dart';
import 'package:form_saathi/core/router.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:form_saathi/features/welcome/welcome_screen.dart';
import 'package:form_saathi/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SharedPreferences> openGuide(WidgetTester t, {bool reduceMotion = false}) async {
  t.view.physicalSize = const Size(412, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final app = ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: FormSaathiApp(router: buildRouter(initial: '/welcome')),
  );
  await t.pumpWidget(reduceMotion ? MediaQuery(data: const MediaQueryData(disableAnimations: true), child: app) : app);
  await settle(t);
  return prefs;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final mukta = FontLoader('Mukta');
    for (final w in ['Regular', 'SemiBold', 'ExtraBold']) {
      mukta.addFont(rootBundle.load('assets/fonts/Mukta-$w.ttf'));
    }
    await mukta.load();
    final tmp = await Directory.systemTemp.createTemp('fs_welcome');
    await Jobs.initAt(Directory('${tmp.path}/jobs'));
  });

  testWidgets('three pages with Next, then Get started opens the app and is remembered', (t) async {
    final prefs = await openGuide(t);
    expect(find.text('फ़ोटो और साइन, सही KB में'), findsOneWidget);
    await t.tap(find.text('आगे'));
    await settle(t);
    expect(find.text('PDF का हर काम'), findsOneWidget);
    await t.tap(find.text('आगे'));
    await settle(t);
    expect(find.text('फ़ोन और कंप्यूटर, बिना इंटरनेट'), findsOneWidget);
    expect(find.text('WhatsApp में Share दबाकर फ़ॉर्म साथी चुनें'), findsOneWidget);
    await t.tap(find.text('शुरू करें'));
    await settle(t);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(prefs.getBool(onboardedKey), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('Skip goes straight in; swiping works too', (t) async {
    final prefs = await openGuide(t);
    await t.drag(find.byType(PageView), const Offset(-400, 0));
    await settle(t);
    expect(find.text('PDF का हर काम'), findsOneWidget);
    await t.tap(find.text('छोड़ें'));
    await settle(t);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(prefs.getBool(onboardedKey), isTrue);
  });

  testWidgets('language switch on the guide', (t) async {
    await openGuide(t);
    await t.tap(find.text('EN'));
    await settle(t);
    expect(find.text('Photo and signature at the exact KB'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('reduced motion: Next still moves on', (t) async {
    await openGuide(t, reduceMotion: true);
    await t.tap(find.text('आगे'));
    await settle(t);
    expect(find.text('PDF का हर काम'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Settings can show the guide again', (t) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({onboardedKey: true});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: FormSaathiApp(router: buildRouter(initial: '/settings')),
      ),
    );
    await settle(t);
    await t.scrollUntilVisible(find.text('शुरुआती गाइड फिर देखें'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('शुरुआती गाइड फिर देखें'));
    await settle(t);
    expect(find.text('फ़ोटो और साइन, सही KB में'), findsOneWidget);
  });
}
