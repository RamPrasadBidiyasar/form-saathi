import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/files.dart';
import 'package:form_saathi/core/ops/doc_formats.dart';
import 'package:form_saathi/core/ops/ocr.dart';
import 'package:form_saathi/core/ops/small_ops.dart';
import 'package:form_saathi/core/router.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:form_saathi/features/tools/photo_word_screen.dart';
import 'package:form_saathi/main.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the phone's reader gives for the PM Awas affidavit photo,
/// with the kind of small slips a real reading has.
const affidavitReading = '''
शपथ पत्र
मैं गीता वर्मा पत्नि मोहन लाल जाति माली निवासी रामपुरा पंचायत समिति फुलेरा
तहसील फुलेरा जिला खैरथल-तिजारा (राज.) का शपथपूर्वक बयान करती हूँ कि
1. मैं शपथ पूर्वक बयान करती हूँ कि पंचायत समिति फुलेरा की प्रशासनिक स्वीकृति संख्या...... दिनाक
द्वारा मेरे नाम से प्रधानमंत्री आवास योजना ग्रामीण में आवास स्वीकृत हुआ है।
क्र.स.    मापदण्ड    विशेष विवरण
01    मोटर साईकिल दुपहिया / तिपहिया/चौपहिया वाहन / मछली नाव होने पर    नहीं है।
03    किसान कैडिट कार्ड, किसान सीमा 50 हजार या उससे अधिक होने पर।    नहीं है।
04    परिवार का कोई सदस्य सरकारी कर्मचारी होने पर।    नहीं है।
07    इन्कमटैक्स होने पर।    नहीं है।
10    5 एकड या अधिक असिंचित भूमि।    नहीं है।
''';

String docXml(Uint8List docx) => utf8.decode(ZipDecoder().decodeBytes(docx).findFile('word/document.xml')!.content);

class FakeOcr implements OcrEngine {
  FakeOcr(this.byTurn);

  /// Lines to return for the first, second and third copy read.
  final List<List<OcrLine>> byTurn;
  int calls = 0;

  @override
  bool get available => true;

  @override
  Future<List<OcrLine>> read(String path) async => byTurn[calls++ % byTurn.length];
}

List<OcrLine> linesOf(String text) => [for (final (i, l) in text.trim().split('\n').indexed) OcrLine(l, Rect.fromLTWH(10, 20.0 + i * 30, 600, 22))];

void main() {
  group('known formats', () {
    test('the PM Awas affidavit is recognised from a rough reading', () {
      expect(matchFormat(affidavitReading)?.id, 'pmayg-affidavit');
    });

    test('ordinary text matches no format', () {
      expect(matchFormat('बिजली बिल\nखाता संख्या 1234\nकुल राशि 560 रुपये'), isNull);
      expect(matchFormat('शपथ पत्र\nमैं राम पुत्र श्याम निवासी जयपुर'), isNull, reason: 'one mark is not enough');
    });

    test('names and places are taken from the reading', () {
      final v = pmaygAffidavit.extract!(affidavitReading);
      expect(v['name'], 'गीता वर्मा');
      expect(v['relation'], 'पत्नी');
      expect(v['relative'], 'मोहन लाल');
      expect(v['caste'], 'माली');
      expect(v['village'], 'रामपुरा');
      expect(v['samiti'], 'फुलेरा');
      expect(v['tehsil'], 'फुलेरा');
      expect(v['district'], 'खैरथल-तिजारा');
    });

    test('the Word file has the clean wording, the filled names and a 10-row table', () {
      final v = pmaygAffidavit.extract!(affidavitReading);
      final xml = docXml(buildRichDocx(pmaygAffidavit.build(v, female: true)));
      expect(xml, contains('मैं गीता वर्मा पत्नी मोहन लाल जाति माली निवासी रामपुरा'));
      expect(xml, contains('बयान करती हूँ'));
      expect(xml, isNot(contains('करता हूँ')));
      expect(xml, contains('किसान क्रेडिट कार्ड'), reason: 'typed text, not the reading with its slip');
      expect('<w:tr>'.allMatches(xml).length, 11, reason: 'header and 10 rows');
      expect(xml, contains('<w:tab w:val="right"'), reason: 'the applicant signs on the right');
      expect('नहीं है।'.allMatches(xml).length, 10);
      expect(xml, contains('हस्ताक्षर / अंगूठा निशानी आवेदक'));
    });

    test('for a man the verbs change, and empty blanks become dots', () {
      final xml = docXml(buildRichDocx(pmaygAffidavit.build({'name': 'रमेश', 'relation': 'पुत्र'}, female: false)));
      expect(xml, contains('मैं रमेश पुत्र ..................'));
      expect(xml, contains('बयान करता हूँ'));
      expect(xml, contains('दावेदार नहीं होऊँगा'));
      expect(xml, isNot(contains('करती')));
    });
  });

  group('plain text', () {
    test('lines that sit side by side become one row; a gap starts a paragraph', () {
      final text = linesToText([
        const OcrLine('नहीं है।', Rect.fromLTWH(500, 100, 80, 20)),
        const OcrLine('01', Rect.fromLTWH(10, 102, 20, 20)),
        const OcrLine('मोटर साईकिल होने पर', Rect.fromLTWH(60, 98, 300, 22)),
        const OcrLine('शपथ पत्र', Rect.fromLTWH(200, 10, 100, 22)),
        const OcrLine('दूसरी पंक्ति', Rect.fromLTWH(10, 130, 200, 20)),
      ]);
      expect(text, 'शपथ पत्र\n\n01    मोटर साईकिल होने पर    नहीं है।\nदूसरी पंक्ति');
    });

    test('rows of cells become a Word table, other lines a paragraph', () {
      final blocks = plainBlocks('शपथ पत्र\n\nमैं राम\nनिवासी जयपुर\n01    मोटर    नहीं है।\n02    कार    नहीं है।');
      expect(blocks.whereType<DocPara>().map((p) => p.text), ['शपथ पत्र', 'मैं राम निवासी जयपुर']);
      expect(blocks.whereType<DocTable>().single.rows, [
        ['01', 'मोटर', 'नहीं है।'],
        ['02', 'कार', 'नहीं है।'],
      ]);
    });

    test('a sideways photo is read the way that finds the most text', () async {
      final dir = await Directory.systemTemp.createTemp('fs_ocr_test');
      addTearDown(() => dir.delete(recursive: true));
      final photo = File('${dir.path}/page.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 30)));
      final fake = FakeOcr([
        [const OcrLine('~ ।', Rect.fromLTWH(0, 0, 5, 40))],
        linesOf(affidavitReading),
        [const OcrLine('घ', Rect.fromLTWH(0, 0, 5, 40))],
      ]);
      final page = await readUpright(fake, photo.path, dir);
      expect(fake.calls, 3);
      expect(page.lines.first.text, 'शपथ पत्र');
      expect(dir.listSync().where((f) => f.uri.pathSegments.last.startsWith('ocr_')), isEmpty, reason: 'turned copies are cleaned up');
    });
  });

  group('turned photos', () {
    // The phone's reader reads sideways text well but reports it turned.
    for (final (name, angle) in [('left', 88.8), ('right', -90.7), ('upside down', 178.9)]) {
      test('a page lying $name is straightened and read again, even when it read well', () async {
        final dir = await Directory.systemTemp.createTemp('fs_ocr_turn');
        addTearDown(() => dir.delete(recursive: true));
        final photo = File('${dir.path}/page.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 30)));
        final fake = FakeOcr([
          [for (final l in linesOf(affidavitReading)) OcrLine(l.text, Rect.fromLTWH(l.box.top, 0, 20, 600), angle: angle)],
          linesOf(affidavitReading),
        ]);
        final page = await readUpright(fake, photo.path, dir);
        expect(fake.calls, 2);
        expect(linesToText(page.lines), startsWith('शपथ पत्र\nमैं गीता'));
        final size = img.decodeJpg(page.image)!;
        expect((size.width, size.height), angle > 170 ? (40, 30) : (30, 40));
      });
    }

    test('an upright page is read once', () async {
      final dir = await Directory.systemTemp.createTemp('fs_ocr_up');
      addTearDown(() => dir.delete(recursive: true));
      final photo = File('${dir.path}/page.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 30)));
      final fake = FakeOcr([
        [const OcrLine('छोटा नोट', Rect.fromLTWH(0, 0, 50, 10), angle: -1.2)],
      ]);
      await readUpright(fake, photo.path, dir);
      expect(fake.calls, 1);
    });
  });

  group('real readings of a stamp-paper affidavit', () {
    // As read on Android: "RAJASTHAN" is printed over the start of the line.
    const page =
        'शपथ पत्र    CF 123456\n'
        'राजस्थन्न गौता वरमा पलि मोहन लाल जाति माली निवासी रामपूरा पंचायत समिति फुलेरा\n'
        'षतिहसील फुलेरा जिला खैरथल-तिजारा (राज.) का शपथपूर्वक बयान करती हूँ कि\n'
        '4. यह कि मैने शपथ पत्र की मद संख्या 01 से 03 को अपने जाति इल्म व यकिन से';
    const darkInk =
        '২ज मैं गीत वर्मा पत्नि मोहन लाल जाति माली निवासी रामपूरा पंचायत समिति फुलेरा\n'
        'तहसील फुलेरा जिला खैरथल- तिजारा (राज ) का शपथपूर्वक बयान करती हूँ कि';

    test('the darkest-ink reading wins, and every blank is filled', () {
      expect(pmaygAffidavit.extractAll([darkInk, '', page]), {
        'name': 'गीत वर्मा',
        'relation': 'पत्नी',
        'relative': 'मोहन लाल',
        'caste': 'माली',
        'village': 'रामपूरा',
        'samiti': 'फुलेरा',
        'tehsil': 'फुलेरा',
        'district': 'खैरथल-तिजारा',
      });
    });

    test('the plain reading alone still fills every blank', () {
      final v = pmaygAffidavit.extract!(page);
      expect(v['name'], 'गौता वरमा');
      expect(v['relation'], 'पत्नी');
      expect(v['relative'], 'मोहन लाल');
      expect(v['samiti'], 'फुलेरा');
      expect(v['tehsil'], 'फुलेरा');
    });

    test('Bengali look-alikes in a reading become Hindi letters and plain digits', () {
      expect(bengaliToHindi('ज\u09BEलोर ০৪ Reg. 12345'), 'जालोर 04 Reg. 12345');
    });

    test('garbled forms of "wife" are understood; a surname is not one', () {
      for (final w in ['पत्नि', 'पत्ने', 'पलि', 'पाले', 'पतिनि', 'पल्नि', 'पति']) {
        final v = pmaygAffidavit.extract!('शपथ पत्र मैं गीता देवी $w राम लाल जाति माली निवासी');
        expect((v['name'], v['relation'], v['relative']), ('गीता देवी', 'पत्नी', 'राम लाल'), reason: w);
      }
      final v = pmaygAffidavit.extract!('मैं रमेश पाल पुत्र श्याम पाल जाति गडरिया निवासी');
      expect((v['name'], v['relation'], v['relative']), ('रमेश पाल', 'पुत्र', 'श्याम पाल'));
    });

    test('the sworn points keep the printed meaning', () {
      final xml = docXml(buildRichDocx(pmaygAffidavit.build(const {}, female: true)));
      expect(xml, contains('राज्य सरकार से प्राप्त अनुदान राशि दण्डनीय ब्याज के मुझे प्रार्थी से वसूली योग्य होगी।'));
      expect(xml, contains('दावेदार नहीं होऊँगी'));
      expect(xml, contains('बिना किसी नशे पते के होश हवास में सत्य लिखवाया है।'));
      expect(xml, isNot(contains('दण्डनीय कार्यवाही')));
    });
  });

  group('screen', () {
    late Directory tmp;
    setUpAll(() async {
      tmp = await Directory.systemTemp.createTemp('fs_pw');
      await Jobs.initAt(Directory('${tmp.path}/jobs'));
    });
    tearDownAll(() => tmp.delete(recursive: true));

    Future<void> open(WidgetTester t, OcrEngine engine, {List<String> files = const []}) async {
      t.view.physicalSize = const Size(412, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'onboarded': true});
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            ocrEngineProvider.overrideWithValue(engine),
            pendingFilesProvider.overrideWith(() => PendingFiles(initial: files)),
          ],
          child: FormSaathiApp(router: buildRouter(initial: '/tool/photo-word')),
        ),
      );
      // Reading runs in the background: wait for its result, not a fixed time.
      final ready = files.isEmpty ? find.text('शपथ पत्र फ़ॉर्मेट') : find.text('Word बनाएँ');
      for (var i = 0; i < 40 || (i < 1000 && ready.evaluate().isEmpty); i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('a photo of the affidavit opens the clean format with names filled', (t) async {
      final photo = File('${tmp.path}/aff.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 30)));
      await open(t, FakeOcr([linesOf(affidavitReading)]), files: [photo.path]);
      expect(find.textContaining('पहचाना गया'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'गीता वर्मा'), findsOneWidget);
      expect(find.textContaining('फ़ोटो से मिलाएँ'), findsOneWidget, reason: 'the name lines are shown to check against');
      final district = find.widgetWithText(TextField, 'खैरथल-तिजारा');
      await t.scrollUntilVisible(district, 150, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
      expect(district, findsOneWidget);
      await t.scrollUntilVisible(
        find.text('फ़ोटो का टेक्स्ट'),
        -150,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
      );
      expect(find.text('Word बनाएँ'), findsOneWidget);
      await t.tap(find.text('फ़ोटो का टेक्स्ट'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('रामपुरा पंचायत समिति'), findsOneWidget, reason: 'the raw reading is editable too');
    });

    testWidgets('without a reader (computer), the formats are one tap away', (t) async {
      await open(t, _NoOcr());
      expect(find.textContaining('Android फ़ोन ऐप में है'), findsOneWidget);
      await t.tap(find.text('शपथ पत्र फ़ॉर्मेट'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(pmaygAffidavit.title.hi), findsOneWidget);
    });
  });
}

class _NoOcr implements OcrEngine {
  @override
  bool get available => false;

  @override
  Future<List<OcrLine>> read(String path) => throw UnsupportedError('no reader');
}
