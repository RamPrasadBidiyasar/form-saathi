// "Share → Form Saathi": the Android side is simulated on its channel.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/files.dart';
import 'package:form_saathi/core/router.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:form_saathi/core/share_intake.dart';
import 'package:form_saathi/features/transfer/transfer_session.dart';
import 'package:form_saathi/main.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const channel = MethodChannel('form_saathi/share');
late Directory tmp;

/// What Android's MainActivity would hand over: a copy in the app cache.
String sharedCopy(String name, List<int> bytes) {
  final f = File('${tmp.path}/cache/${DateTime.now().microsecondsSinceEpoch}_$name')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  return f.path;
}

final jpg = img.encodeJpg(img.Image(width: 60, height: 80, numChannels: 3));

Future<ProviderContainer> openApp(WidgetTester t, {List<String> initial = const []}) async {
  final sheet = initial.isEmpty ? null : find.byType(BottomSheet);
  t.view.physicalSize = const Size(412, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
    return call.method == 'initial' ? initial : null;
  });
  SharedPreferences.setMockInitialValues({'onboarded': true});
  final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())]);
  addTearDown(c.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: FormSaathiApp(router: buildRouter()),
    ),
  );
  await settle(t, until: sheet);
  return c;
}

/// Pumps frames and lets the real file copying finish.
Future<void> settle(WidgetTester t, {Finder? until}) async {
  // Each file step (exists, read, write, delete) needs a real-time turn.
  // A slow machine may need more turns, so wait for [until] (up to ~10 s).
  for (var i = 0; i < (until == null ? 30 : 200); i++) {
    if (i >= 30 && until != null && until.evaluate().isNotEmpty) break;
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Android calling into Flutter, as onNewIntent does.
Future<void> shareWhileRunning(WidgetTester t, List<String> paths) async {
  final msg = const StandardMethodCodec().encodeMethodCall(MethodCall('shared', paths));
  await t.runAsync(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage('form_saathi/share', msg, (_) {}));
  await settle(t, until: find.byType(BottomSheet));
}

void main() {
  setUpAll(() async {
    ShareIntake.enabled = true;
    tmp = await Directory.systemTemp.createTemp('fs_share');
    await Jobs.initAt(Directory('${tmp.path}/jobs'));
  });
  tearDownAll(() => tmp.delete(recursive: true));

  testWidgets('opened with a shared photo: suggests photo tools and opens the chosen one', (t) async {
    final src = sharedCopy('IMG-20261211-WA0007.jpg', jpg);
    await openApp(t, initial: [src]);
    expect(find.text('IMG-20261211-WA0007.jpg'), findsOneWidget);
    expect(find.text('इसके साथ क्या करना है?'), findsOneWidget);
    Finder inSheet(String s) => find.descendant(of: find.byType(BottomSheet), matching: find.text(s));
    expect(inSheet('फ़ोटो और साइन'), findsOneWidget);
    expect(inSheet('PDF जोड़ें और अलग करें'), findsNothing, reason: 'PDF tools do not take photos');
    expect(File(src).existsSync(), isFalse, reason: 'cache copy is moved into the app');

    await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('फ़ोटो से PDF')));
    await settle(t);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(BackButton), findsOneWidget, reason: 'the tool is open');
    expect(find.text('फ़ोटो से PDF'), findsWidgets);
  });

  testWidgets('shared while running: a PDF suggests PDF tools', (t) async {
    await openApp(t);
    expect(find.byType(BottomSheet), findsNothing);
    await shareWhileRunning(t, [sharedCopy('form.pdf', '%PDF-1.4'.codeUnits)]);
    expect(find.text('form.pdf'), findsOneWidget);
    Finder inSheet(String s) => find.descendant(of: find.byType(BottomSheet), matching: find.text(s));
    expect(inSheet('PDF जोड़ें और अलग करें'), findsOneWidget);
    expect(inSheet('साइज़ कम करें'), findsOneWidget);
    expect(inSheet('फ़ोन और कंप्यूटर'), findsOneWidget);
    expect(inSheet('फ़ोटो और साइन'), findsNothing);
  });

  testWidgets('a Word file can be read here, or go to the computer and land in its send list', (t) async {
    final c = await openApp(t);
    await shareWhileRunning(t, [
      sharedCopy('marksheet.docx', [1, 2, 3]),
    ]);
    final sheet = find.byType(BottomSheet);
    final titles = t.widgetList<ListTile>(find.descendant(of: sheet, matching: find.byType(ListTile))).map((w) => (w.title! as Text).data);
    expect(titles, ['फ़ाइल देखें', 'फ़ोन और कंप्यूटर']);
    await t.tap(find.descendant(of: sheet, matching: find.text('फ़ोन और कंप्यूटर')));
    await settle(t);
    final shared = c.read(transferProvider).shared;
    expect(shared, hasLength(1));
    expect(shared.single.path, endsWith('marksheet.docx'));
    expect(find.textContaining('marksheet.docx'), findsOneWidget);
  });

  testWidgets('opened normally: nothing pops up', (t) async {
    await openApp(t);
    expect(find.byType(BottomSheet), findsNothing);
  });
}
