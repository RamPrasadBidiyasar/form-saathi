// Opens every screen and the main navigation, in Hindi and English,
// at phone and desktop width, and fails on any layout or build error.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/files.dart';
import 'package:form_saathi/core/router.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:form_saathi/core/tools.dart';
import 'package:form_saathi/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

late Directory tmp;

Future<void> openApp(WidgetTester t, {String at = '/', Size size = const Size(412, 860), Map<String, Object> prefs = const {}}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'onboarded': true, ...prefs});
  final p = await SharedPreferences.getInstance();
  await t.pumpWidget(
    ProviderScope(
      overrides: [prefsProvider.overrideWithValue(p)],
      child: FormSaathiApp(router: buildRouter(initial: at)),
    ),
  );
  await settle(t);
}

/// Lets transitions and staggered fades finish without waiting on spinners.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    // Real fonts, so text widths (and any overflow) match the app.
    TestWidgetsFlutterBinding.ensureInitialized();
    final mukta = FontLoader('Mukta');
    for (final w in ['Regular', 'SemiBold', 'ExtraBold']) {
      mukta.addFont(rootBundle.load('assets/fonts/Mukta-$w.ttf'));
    }
    await mukta.load();
    tmp = await Directory.systemTemp.createTemp('fs_screens');
    await Jobs.initAt(Directory('${tmp.path}/jobs'));
  });
  tearDownAll(() => tmp.delete(recursive: true));

  group('every tool opens', () {
    for (final tool in tools) {
      for (final (label, size) in [('phone', const Size(412, 860)), ('desktop', const Size(1280, 800))]) {
        testWidgets('${tool.id} on $label', (t) async {
          await openApp(t, at: tool.route, size: size);
          expect(t.takeException(), isNull);
          expect(find.text(tool.title.hi), findsWidgets);
        });
      }
    }

    testWidgets('English labels', (t) async {
      await openApp(t, prefs: {'language': 'en'});
      expect(find.text('Photo & signature'), findsWidgets);
      expect(find.text('Tools'), findsOneWidget);
    });
  });

  group('navigation', () {
    testWidgets('phone has four tabs and each opens its screen', (t) async {
      await openApp(t);
      expect(find.byType(NavigationDestination), findsNWidgets(4));
      await t.tap(find.text('ट्रांसफ़र'));
      await settle(t);
      expect(find.text('फ़ोन ↔ कंप्यूटर'), findsWidgets);
      await t.tap(find.text('हालिया'));
      await settle(t);
      expect(find.text('हाल की फ़ाइलें'), findsOneWidget);
      await t.tap(find.text('सेटिंग').last);
      await settle(t);
      expect(find.byType(NavigationBar), findsOneWidget);
      await t.tap(find.text('टूल'));
      await settle(t);
      expect(find.text('फ़ॉर्म साथी'), findsWidgets);
    });

    testWidgets('a tool hides the tabs; back returns to them', (t) async {
      await openApp(t);
      await t.tap(find.text('फ़ोटो और साइन').first);
      await settle(t);
      expect(find.byType(NavigationBar), findsNothing);
      // The phone's back button.
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('old transfer links open the Transfer tab', (t) async {
      await openApp(t, at: '/tool/transfer');
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('फ़ोन ↔ कंप्यूटर'), findsWidgets);
    });

    testWidgets('desktop shows the sidebar instead of tabs', (t) async {
      await openApp(t, size: const Size(1280, 800));
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('हाल की फ़ाइलें'), findsOneWidget);
    });

    testWidgets('search filters the tool list', (t) async {
      await openApp(t, size: const Size(1280, 800));
      await t.enterText(find.byType(TextField).first, 'qr');
      await settle(t);
      expect(find.text('QR पढ़ें'), findsWidgets);
      expect(find.text('ID कार्ड प्रिंट'), findsOneWidget, reason: 'only the sidebar entry is left');
    });
  });

  group('dark mode', () {
    testWidgets('home and a tool build in dark mode', (t) async {
      await openApp(t, prefs: {'themeMode': ThemeMode.dark.index});
      expect(t.takeException(), isNull);
      final ctx = t.element(find.byType(NavigationBar));
      expect(Theme.of(ctx).brightness, Brightness.dark);
    });
  });

  group('files', () {
    test('auto-delete removes only files older than the limit', () async {
      final jobs = Jobs.instance;
      final old = await jobs.save('old.pdf', [1, 2, 3]);
      final fresh = await jobs.save('new.pdf', [4, 5, 6]);
      await old.setLastModified(DateTime.now().subtract(const Duration(days: 10)));
      expect(await jobs.cleanup(7), 1);
      expect(old.existsSync(), isFalse);
      expect(fresh.existsSync(), isTrue);
      expect(await jobs.cleanup(0), 0, reason: '0 means keep everything');
    });
  });
}
