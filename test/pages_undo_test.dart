// Merge & split screen with a real PDF: remove pages, then Undo.
// Locally: PDFIUM_PATH=build/linux/x64/debug/bundle/lib/libpdfium.so flutter test
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/files.dart';
import 'package:form_saathi/core/router.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:form_saathi/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx_engine/pdfrx_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

late String pdfPath;

Future<void> settle(WidgetTester t, [int n = 20]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 60));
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
    await pdfrxInitialize();
    final tmp = await Directory.systemTemp.createTemp('fs_undo');
    await Jobs.initAt(Directory('${tmp.path}/jobs'));
    final doc = pw.Document();
    for (final n in ['One', 'Two', 'Three']) {
      doc.addPage(pw.Page(build: (_) => pw.Text(n)));
    }
    pdfPath = '${tmp.path}/three.pdf';
    await File(pdfPath).writeAsBytes(await doc.save());
  });

  testWidgets('remove page 2, Undo puts it back in place', (t) async {
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          pendingFilesProvider.overrideWith(() => PendingFiles(initial: [pdfPath])),
        ],
        child: FormSaathiApp(router: buildRouter(initial: '/tool/pdf-pages')),
      ),
    );
    await settle(t);
    expect(find.textContaining('3 पेज'), findsOneWidget);

    // Select page 2 by number.
    await t.tap(find.byTooltip('पेज नंबर से चुनें (जैसे 1-3, 5)'));
    await settle(t, 5);
    await t.enterText(find.byType(TextField), '2');
    await t.tap(find.text('चुनें').last);
    await settle(t, 5);
    expect(find.textContaining('1 पेज चुने'), findsOneWidget);

    await t.tap(find.byTooltip('चुने पेज हटाएँ'));
    await settle(t, 5);
    expect(find.textContaining('2 पेज'), findsOneWidget);
    expect(find.text('1 पेज हटाए'), findsOneWidget);

    await t.tap(find.text('वापस लाएँ'));
    await settle(t, 5);
    expect(find.textContaining('3 पेज'), findsOneWidget);
    // Page numbers under the tiles read 1, 2, 3 again.
    for (final n in ['1', '2', '3']) {
      expect(find.text(n), findsWidgets);
    }
  });
}
