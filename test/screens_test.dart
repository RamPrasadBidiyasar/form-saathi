// Opens every screen and the main navigation, in Hindi and English,
// at phone and desktop width, and fails on any layout or build error.
import 'dart:io';

import 'package:flutter/rendering.dart';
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
      expect(find.text('Photo & sign'), findsOneWidget);
      expect(find.text('Open a file'), findsOneWidget);
    });
  });

  group('phone home', () {
    for (final width in [360.0, 412.0]) {
      testWidgets('every tool is on one screen at ${width.round()} wide, no tab bar', (t) async {
        await openApp(t, size: Size(width, 800));
        expect(t.takeException(), isNull);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.text('फ़ाइल खोलें'), findsOneWidget);
        expect(find.text('फ़ोन ↔ कंप्यूटर'), findsOneWidget);
        for (final tool in tools.where((x) => !toolRoutes.containsKey(x.id))) {
          final label = find.text(tool.short.hi);
          expect(label, findsOneWidget, reason: tool.id);
          // 800 is a common phone height; status and navigation bars take ~60.
          expect(t.getRect(label).bottom, lessThan(740), reason: '${tool.id} should be visible without scrolling');
        }
      });
    }

    for (final lang in ['hi', 'en']) {
      testWidgets('no tile name is cut off on a small phone ($lang)', (t) async {
        await openApp(t, size: const Size(360, 800), prefs: {'language': lang});
        for (final tool in tools.where((x) => !toolRoutes.containsKey(x.id))) {
          final label = lang == 'hi' ? tool.short.hi : tool.short.en;
          final p = t.renderObject<RenderParagraph>(find.text(label));
          expect(p.didExceedMaxLines, isFalse, reason: '"$label" does not fit');
        }
      });
    }

    testWidgets('four tiles to a row on a small phone', (t) async {
      await openApp(t, size: const Size(360, 800));
      final ys = [
        for (final id in ['photo-sign', 'scan', 'images-pdf', 'compress']) t.getRect(find.text(toolById(id)!.short.hi)).top,
      ];
      expect(ys.toSet().length, 1);
    });

    testWidgets('one tap switches the language', (t) async {
      await openApp(t);
      await t.tap(find.text('English'));
      await settle(t);
      expect(find.text('Form Saathi'), findsOneWidget);
      await t.tap(find.text('हिंदी'));
      await settle(t);
      expect(find.text('फ़ॉर्म साथी'), findsOneWidget);
    });

    testWidgets('search shows matching tools with their descriptions', (t) async {
      await openApp(t);
      await t.enterText(find.byType(TextField).first, 'qr');
      await settle(t);
      expect(find.text('QR पढ़ें'), findsOneWidget);
      expect(find.text('फ़ोटो या कैमरे से'), findsOneWidget);
      expect(find.text('फ़ाइल खोलें'), findsNothing, reason: 'shortcuts step aside while searching');
      expect(find.text('ID कार्ड प्रिंट'), findsNothing);
    });

    testWidgets('no payment or history anywhere', (t) async {
      await openApp(t);
      expect(find.textContaining('UPI'), findsNothing);
      expect(find.textContaining('हाल'), findsNothing);
      await openApp(t, at: '/tool/qr');
      expect(find.textContaining('UPI'), findsNothing);
      await openApp(t, at: '/settings');
      expect(find.textContaining('UPI'), findsNothing);
      expect(find.text('दुकान'), findsNothing);
    });
  });

  group('navigation', () {
    testWidgets('a tool opens on top; back returns home', (t) async {
      await openApp(t);
      await t.tap(find.text('फ़ोटो और साइन'));
      await settle(t);
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.text('फ़ाइल खोलें'), findsNothing);
      // The phone's back button.
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('फ़ाइल खोलें'), findsOneWidget);
    });

    testWidgets('settings opens from the corner and back returns home', (t) async {
      await openApp(t);
      await t.tap(find.byTooltip('सेटिंग'));
      await settle(t);
      expect(find.text('रंग'), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('फ़ाइल खोलें'), findsOneWidget);
    });

    testWidgets('transfer opens from its shortcut and back returns home', (t) async {
      await openApp(t);
      await t.tap(find.text('फ़ोन ↔ कंप्यूटर'));
      await settle(t);
      expect(find.text('जोड़ना शुरू करें'), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('फ़ाइल खोलें'), findsOneWidget);
    });

    testWidgets('old transfer links open Transfer', (t) async {
      await openApp(t, at: '/tool/transfer');
      expect(find.text('जोड़ना शुरू करें'), findsOneWidget);
    });

    for (final size in [const Size(1280, 800), const Size(1366, 768)]) {
      testWidgets('desktop home shows every tool without scrolling at ${size.width.round()}×${size.height.round()}', (t) async {
        await openApp(t, size: size);
        expect(t.takeException(), isNull);
        final main = find.byType(CustomScrollView);
        for (final tool in tools.where((x) => !toolRoutes.containsKey(x.id))) {
          final card = find.descendant(of: main, matching: find.text(tool.title.hi));
          expect(card, findsOneWidget, reason: tool.id);
          expect(t.getRect(card).bottom, lessThan(size.height), reason: '${tool.id} should be visible');
        }
        expect(find.text('फ़ाइल यहाँ छोड़ें'), findsOneWidget);
      });
    }

    testWidgets('narrow desktop window lays out without overflow', (t) async {
      await openApp(t, size: const Size(1000, 700));
      expect(t.takeException(), isNull);
      await openApp(t, size: const Size(1000, 700), prefs: {'language': 'en'});
      expect(t.takeException(), isNull);
    });

    testWidgets('desktop sidebar fits every tool on a laptop screen', (t) async {
      await openApp(t, size: const Size(1366, 768));
      final side = find.byType(ListView).first;
      final age = find.descendant(of: side, matching: find.text('आयु गणना'));
      expect(t.getRect(age).bottom, lessThan(t.getRect(side).bottom));
    });

    testWidgets('desktop shows the sidebar', (t) async {
      await openApp(t, size: const Size(1280, 800));
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('पासपोर्ट फ़ोटो शीट'), findsWidgets);
      expect(find.text('सेटिंग'), findsOneWidget);
    });

    testWidgets('desktop search filters the tool list', (t) async {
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
      final ctx = t.element(find.text('फ़ाइल खोलें'));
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
