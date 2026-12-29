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
import 'package:form_saathi/core/widgets/results.dart';
import 'package:form_saathi/features/home/home_screen.dart';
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
      expect(find.text('Photo & signature'), findsOneWidget);
      expect(find.text('Open a photo'), findsOneWidget);
      expect(find.text('More tools'), findsOneWidget);
      await openApp(t, prefs: {'language': 'en'}, at: '/pdf');
      expect(find.text('Open a PDF or Word file'), findsOneWidget);
    });
  });

  Finder tab(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  group('phone tabs', () {
    testWidgets('five tabs, each opens its own page', (t) async {
      await openApp(t);
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      expect(find.text('फ़ोटो, साइन और प्रिंट'), findsOneWidget);
      await t.tap(tab('PDF'));
      await settle(t);
      expect(find.text('PDF का हर काम'), findsOneWidget);
      await t.tap(tab('और टूल'));
      await settle(t);
      expect(find.text('शपथ पत्र, QR और हिंदी टाइपिंग'), findsOneWidget);
      await t.tap(tab('ट्रांसफ़र'));
      await settle(t);
      expect(find.text('जोड़ना शुरू करें'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing, reason: 'a tab, not a page on top');
      await t.tap(tab('सेटिंग'));
      await settle(t);
      expect(find.text('रंग'), findsOneWidget);
      await t.tap(tab('फ़ोटो'));
      await settle(t);
      expect(find.text('फ़ोटो, साइन और प्रिंट'), findsOneWidget);
    });

    for (final width in [360.0, 412.0]) {
      testWidgets('every tool of each tab fits above the tab bar at ${width.round()} wide', (t) async {
        for (final g in ToolGroup.values) {
          await openApp(t, at: g.path, size: Size(width, 760));
          expect(t.takeException(), isNull);
          final barTop = t.getRect(find.byType(NavigationBar)).top;
          for (final tool in tools.where((x) => x.group == g && !toolRoutes.containsKey(x.id))) {
            final name = find.text(tool.title.hi);
            expect(name, findsOneWidget, reason: tool.id);
            expect(t.getRect(name).bottom, lessThan(barTop), reason: '${tool.id} should be visible without scrolling');
          }
        }
      });
    }

    for (final lang in ['hi', 'en']) {
      testWidgets('no tool name is cut off on a small phone ($lang)', (t) async {
        for (final g in ToolGroup.values) {
          await openApp(t, at: g.path, size: const Size(360, 760), prefs: {'language': lang});
          for (final tool in tools.where((x) => x.group == g && !toolRoutes.containsKey(x.id))) {
            final p = t.renderObject<RenderParagraph>(find.text(lang == 'hi' ? tool.title.hi : tool.title.en));
            expect(p.didExceedMaxLines, isFalse, reason: '${tool.id} does not fit');
          }
        }
      });
    }

    testWidgets('one tap switches the language', (t) async {
      await openApp(t);
      await t.tap(find.text('English'));
      await settle(t);
      expect(find.text('Form Saathi'), findsOneWidget);
      await t.tap(find.text('हिंदी'));
      await settle(t);
      expect(find.text('फ़ॉर्म साथी'), findsOneWidget);
    });

    testWidgets('search opens from the header and finds any tool', (t) async {
      await openApp(t, at: '/more');
      await t.tap(find.byTooltip('टूल खोजें'));
      await settle(t);
      expect(find.byType(NavigationBar), findsNothing);
      await t.enterText(find.byType(TextField), 'pdf');
      await settle(t);
      expect(find.text('PDF से JPG'), findsOneWidget);
      expect(find.text('QR पढ़ें'), findsNothing);
      await t.tap(find.text('PDF से JPG'));
      await settle(t);
      expect(find.byType(BackButton), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.text('शपथ पत्र, QR और हिंदी टाइपिंग'), findsOneWidget, reason: 'back lands on the tab it started from');
    });

    testWidgets('no payment, history or arrow symbols anywhere', (t) async {
      for (final tool in tools) {
        for (final s in [tool.title.hi, tool.title.en, tool.subtitle.hi, tool.subtitle.en]) {
          expect(s.contains('↔'), isFalse, reason: s);
        }
      }
      for (final g in ToolGroup.values) {
        await openApp(t, at: g.path);
        expect(find.textContaining('UPI'), findsNothing);
        expect(find.textContaining('हाल'), findsNothing);
        expect(find.textContaining('↔'), findsNothing);
      }
      await openApp(t, at: '/tool/qr');
      expect(find.textContaining('UPI'), findsNothing);
      await openApp(t, at: '/settings');
      expect(find.textContaining('UPI'), findsNothing);
      expect(find.text('दुकान'), findsNothing);
    });
  });

  group('navigation', () {
    testWidgets('a tool hides the tabs; back returns to them', (t) async {
      await openApp(t);
      await t.tap(find.text('फ़ोटो और साइन'));
      await settle(t);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
      // The phone's back button.
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('old transfer links open the Transfer tab', (t) async {
      await openApp(t, at: '/tool/transfer');
      expect(find.text('जोड़ना शुरू करें'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('desktop shows the sidebar instead of tabs', (t) async {
      await openApp(t, size: const Size(1280, 800));
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('पासपोर्ट फ़ोटो शीट'), findsWidgets);
      expect(find.text('सेटिंग'), findsOneWidget);
    });

    for (final size in [const Size(1280, 800), const Size(1366, 768)]) {
      testWidgets('desktop home shows every tool without scrolling at ${size.width.round()}×${size.height.round()}', (t) async {
        await openApp(t, size: size);
        expect(t.takeException(), isNull);
        final home = find.byType(HomeScreen);
        for (final tool in tools.where((x) => !toolRoutes.containsKey(x.id))) {
          final card = find.descendant(of: home, matching: find.text(tool.title.hi));
          expect(card, findsOneWidget, reason: tool.id);
          expect(t.getRect(card).bottom + 56, lessThan(size.height), reason: '${tool.id} card should be fully visible');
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

    testWidgets('desktop search filters the tool cards', (t) async {
      await openApp(t, size: const Size(1280, 800));
      await t.enterText(find.byType(TextField).first, 'qr');
      await settle(t);
      final home = find.byType(HomeScreen);
      expect(find.descendant(of: home, matching: find.text('QR पढ़ें')), findsOneWidget);
      expect(find.descendant(of: home, matching: find.text('ID कार्ड प्रिंट')), findsNothing);
    });
  });

  group('finish', () {
    testWidgets('saving shows the done mark, the size and Share first', (t) async {
      await openApp(t, at: '/tool/compress');
      final f = File('${Directory.systemTemp.createTempSync('fs').path}/form.pdf')..writeAsBytesSync(List.filled(2048, 1));
      showResult(t.element(find.byType(Scaffold).last), [f]);
      await settle(t);
      expect(find.byType(SuccessMark), findsOneWidget);
      expect(find.text('तैयार है'), findsOneWidget);
      expect(find.text('2 KB'), findsWidgets);
      expect(find.text('1 फ़ाइल सेव हुई'), findsOneWidget);
      final share = t.getRect(find.text('शेयर करें'));
      expect(share.top, lessThan(t.getRect(find.text('यहाँ सेव करें…')).top), reason: 'Share is the main action, on top');
    });

    testWidgets('every tool says files stay on the device before a file is chosen', (t) async {
      for (final id in ['photo-sign', 'pdf-pages', 'compress', 'qr-read']) {
        await openApp(t, at: '/tool/$id');
        expect(find.textContaining('इसी'), findsWidgets, reason: id);
        expect(t.takeException(), isNull);
      }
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
