import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/files.dart';
import 'package:form_saathi/core/ops/affidavits.dart';
import 'package:form_saathi/core/ops/doc_formats.dart';
import 'package:form_saathi/core/ops/small_ops.dart';
import 'package:form_saathi/core/router.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:form_saathi/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

String textOf(List<DocBlock> blocks) => blocks
    .expand(
      (b) => switch (b) {
        DocPara() => [b.text],
        DocEnds() => [b.left, b.right],
        DocTable() => b.rows.expand((r) => r),
        DocPageBreak() => const <String>[],
      },
    )
    .join('\n');

void main() {
  test('ids are unique', () => expect({for (final f in docFormats) f.id}.length, docFormats.length));

  for (final f in docFormats) {
    group(f.id, () {
      test('every blank in the text has a box, and every box is used', () {
        final used = RegExp(r'\{(\w+)\}').allMatches(textOf(f.body)).map((m) => m[1]).toSet();
        expect(used, {for (final x in f.fields) x.key});
      });

      test('blank, man and woman: no marks are left behind', () {
        for (final female in [null, true, false]) {
          for (final child in ['', 'पुत्र', 'पुत्री']) {
            final text = textOf(f.build({'child_relation': child}, female: female));
            expect(text, isNot(matches(RegExp(r'[\[\]{}<>|]'))));
          }
        }
        expect(textOf(f.blank), contains('....'));
      });

      test('what is typed is printed as it is', () {
        final text = textOf(f.build({for (final x in f.fields) x.key: 'क[अ|ब]{name}'}, female: true));
        expect('क[अ|ब]{name}'.allMatches(text).length, RegExp(r'\{\w+\}').allMatches(textOf(f.body)).length);
      });

      test('makes a Word file with sound XML', () {
        final doc = ZipDecoder().decodeBytes(buildRichDocx(f.blank)).findFile('word/document.xml')!;
        expect(utf8.decode(doc.content), endsWith('</w:document>'));
      });
    });
  }

  test('a blank form offers both words; a filled one has the right word', () {
    final f = affidavits.firstWhere((f) => f.id == 'ration-add');
    expect(textOf(f.blank), allOf(contains('पुत्र/पुत्री/पत्नी श्री'), contains('करता/करती हूँ')));
    final man = textOf(f.build({'name': 'रमेश', 'relation': 'पुत्र'}, female: false));
    expect(man, allOf(contains('मैं, रमेश पुत्र श्री'), contains('चाहता हूँ'), isNot(contains('करती'))));
    final woman = textOf(f.build(const {}, female: true));
    expect(woman, allOf(contains('पुत्री/पत्नी श्री'), contains('चाहती हूँ')));
  });

  test("a child's words follow the child, not the parent", () {
    final f = affidavits.firstWhere((f) => f.id == 'residence-minor');
    final text = textOf(f.build({'child_relation': 'पुत्री'}, female: false));
    expect(text, allOf(contains('मेरी पुत्री है'), contains('पेश कर रहा हूँ'), contains('कर रही है')));
  });

  test('a PM Awas photo is still the only one recognised', () {
    expect(docFormats.where((f) => f.score(textOf(pmaygAffidavit.blank)) > 0.5).map((f) => f.id), ['pmayg-affidavit']);
    for (final f in affidavits) {
      expect(matchFormat(textOf(f.blank)), isNull, reason: f.id);
    }
  });

  test('search finds formats in Hindi and in English letters', () {
    List<String> ids(String q) => [
      for (final f in docFormats)
        if (f.matches(q)) f.id,
    ];
    expect(ids('राशन'), containsAll(['ration-add', 'ration-remove', 'ration-cancel', 'food-security']));
    expect(ids('ration'), ['ration-add', 'ration-remove', 'ration-cancel', 'food-security'], reason: 'not declaration');
    expect(ids(' '), hasLength(docFormats.length));
    expect(ids('mool niwas'), ['residence-adult', 'residence-minor', 'residence-wife']);
    expect(ids('OBC'), ['caste-obc']);
    expect(ids('gap'), ['gap-year']);
    expect(ids('xyz'), isEmpty);
  });

  group('screen', () {
    late Directory tmp;
    setUpAll(() async {
      tmp = await Directory.systemTemp.createTemp('fs_aff');
      await Jobs.initAt(Directory('${tmp.path}/jobs'));
    });
    tearDownAll(() => tmp.delete(recursive: true));

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 12; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> openFormat(WidgetTester t, Size size, String query, String title) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'onboarded': true});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: FormSaathiApp(router: buildRouter(initial: '/tool/affidavits')),
        ),
      );
      await settle(t);
      await t.enterText(find.byType(TextField), query);
      await settle(t);
      await t.tap(find.text(title));
      await settle(t);
    }

    Iterable<String> saved() => Jobs.instance.outputs.listSync().whereType<File>().map((f) => f.uri.pathSegments.last);

    testWidgets('a blank form is seen and saved without filling anything', (t) async {
      await openFormat(t, const Size(412, 900), 'sc st', 'जाति प्रमाण पत्र (SC / ST)');
      expect(find.textContaining('करता/करती हूँ'), findsWidgets, reason: 'the page is shown');
      await t.tap(find.text('खाली Word'));
      await settle(t);
      expect(saved(), contains('शपथ पत्र जाति प्रमाण पत्र (SC-ST) (खाली).docx'));
    });

    for (final (name, size) in [('phone', const Size(412, 900)), ('computer', const Size(1280, 800))]) {
      testWidgets('fill, look, go back and make Word on a $name', (t) async {
        await openFormat(t, size, 'gehu', 'खाद्य सुरक्षा (NFSA) स्वघोषणा');
        await t.tap(find.text('भरकर बनाएँ'));
        await settle(t);
        await t.enterText(find.widgetWithText(TextField, 'आवेदक का नाम'), 'गीता $name');
        await t.tap(find.widgetWithText(ActionChip, 'पत्नी'));
        await t.tap(find.text('देखें'));
        await settle(t);
        expect(find.textContaining('मैं गीता $name पत्नी श्री'), findsOneWidget);
        expect(find.textContaining('घोषणा करती हूँ'), findsOneWidget, reason: 'the relation sets the verbs');
        await t.tap(find.text('बदलें'));
        await settle(t);
        expect(find.widgetWithText(TextField, 'गीता $name'), findsOneWidget, reason: 'nothing typed is lost');
        await t.tap(find.text('Word बनाएँ'));
        await settle(t);
        expect(saved(), contains('शपथ पत्र खाद्य सुरक्षा (NFSA) स्वघोषणा गीता $name.docx'));
      });
    }

    testWidgets('the phone Back button goes to the list, not out of the tool', (t) async {
      await openFormat(t, const Size(412, 900), 'gap', 'पढ़ाई में गैप');
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('पढ़ाई में गैप'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
    });
  });
}
