// The file viewer: reading .docx files, and the screen that shows them.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/files.dart';
import 'package:form_saathi/core/ops/doc_formats.dart';
import 'package:form_saathi/core/ops/kruti.dart';
import 'package:form_saathi/core/ops/small_ops.dart';
import 'package:form_saathi/core/ops/word_read.dart';
import 'package:form_saathi/core/router.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:form_saathi/core/widgets/word_view.dart';
import 'package:form_saathi/features/tools/viewer_screen.dart';
import 'package:form_saathi/main.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ns = 'xmlns:w="w" xmlns:r="r" xmlns:a="a" xmlns:wp="wp" xmlns:mc="mc" xmlns:v="v" xmlns:wps="wps"';

/// A .docx with [body], and any other parts by their path.
Uint8List docx(String body, {Map<String, Object> parts = const {}}) {
  final zip = Archive();
  void add(String path, Object content) => zip.add(ArchiveFile.bytes(path, content is String ? utf8.encode(content) : content as List<int>));
  add('word/document.xml', '<w:document $_ns><w:body>$body</w:body></w:document>');
  parts.forEach(add);
  return Uint8List.fromList(ZipEncoder().encodeBytes(zip));
}

String run(String text, [String props = '']) => '<w:r><w:rPr>$props</w:rPr><w:t xml:space="preserve">$text</w:t></w:r>';
String para(String inside, [String props = '']) => '<w:p><w:pPr>$props</w:pPr>$inside</w:p>';
String kruti(String text, [String props = '']) => run(text, '<w:rFonts w:ascii="Kruti Dev 010" w:hAnsi="Kruti Dev 010"/>$props');
const rels = '<Relationships><Relationship Id="rId1" Target="media/a.png"/><Relationship Id="rId2" Target="header1.xml"/></Relationships>';
final png = img.encodePng(img.Image(width: 4, height: 2));

List<WordPara> paras(WordDoc d) => d.blocks.whereType<WordPara>().toList();
Matcher fails(WordProblem p) => throwsA(isA<WordReadException>().having((e) => e.problem, 'problem', p));

void main() {
  group('reads Word files', () {
    for (final f in docFormats) {
      test('our own format ${f.id}: every word comes back', () {
        final d = parseDocx(buildRichDocx(f.blank));
        final got = <String>[
          for (final b in d.blocks)
            if (b is WordPara)
              b.text
            else if (b is WordTable)
              for (final r in b.rows)
                for (final c in r.cells) (c.blocks.single as WordPara).text,
        ];
        final want = <String>[
          for (final b in f.blank)
            ...switch (b) {
              DocPara() => [b.text],
              DocEnds() => ['${b.left}\t${b.right}'],
              DocTable() => b.rows.expand((r) => r),
              DocPageBreak() => const [],
            },
        ];
        expect(got, want);
      });
    }

    test('styles: own settings beat the style, the style beats the default', () {
      final d = parseDocx(
        docx(
          para(run('Head'), '<w:pStyle w:val="H"/>') + para(run('Off', '<w:b w:val="0"/>'), '<w:pStyle w:val="H"/><w:jc w:val="left"/>') + para(run('Plain')),
          parts: {
            'word/styles.xml':
                '<w:styles $_ns><w:docDefaults><w:rPrDefault><w:rPr><w:sz w:val="22"/></w:rPr></w:rPrDefault></w:docDefaults>'
                '<w:style w:type="paragraph" w:default="1" w:styleId="N"><w:pPr><w:spacing w:after="160"/></w:pPr></w:style>'
                '<w:style w:type="paragraph" w:styleId="H"><w:basedOn w:val="N"/><w:pPr><w:jc w:val="center"/></w:pPr><w:rPr><w:b/><w:sz w:val="32"/></w:rPr></w:style></w:styles>',
          },
        ),
      );
      final p = paras(d);
      WordStyle style(int i) => (p[i].content.single as WordText).style;
      expect((p[0].align, p[0].after, style(0).bold, style(0).size), (WordAlign.center, 8, true, 16));
      expect((p[1].align, style(1).bold), (WordAlign.left, false));
      expect((p[2].align, style(2).bold, style(2).size), (WordAlign.left, false, 11));
    });

    test('Hindi uses its own size and bold', () {
      final d = parseDocx(
        docx(para(run('नाम', '<w:sz w:val="20"/><w:szCs w:val="28"/><w:bCs/>') + run('Name', '<w:sz w:val="20"/><w:szCs w:val="28"/><w:bCs/>'))),
      );
      final c = paras(d).single.content.cast<WordText>();
      expect((c[0].style.size, c[0].style.bold), (14, true));
      expect((c[1].style.size, c[1].style.bold), (10, false));
    });

    test('Kruti Dev is shown in Unicode, even when Word cuts a word in two', () {
      const text = 'fgUnh dk;Z';
      for (var cut = 1; cut < text.length; cut++) {
        final d = parseDocx(docx(para(kruti(text.substring(0, cut)) + kruti(text.substring(cut)))));
        expect(paras(d).single.text, krutiToUnicode(text));
        expect(paras(d).single.text, 'हिन्दी कार्य');
        expect(d.krutiConverted, isTrue);
      }
    });

    test('Kruti Dev set by a style; English and Unicode beside it stay', () {
      final d = parseDocx(
        docx(
          para('${run('fgUnh')}${run(' PAN ', '<w:rFonts w:ascii="Arial"/>')}${run('नाम')}', '<w:pStyle w:val="K"/>'),
          parts: {
            'word/styles.xml': '<w:styles $_ns><w:style w:type="paragraph" w:styleId="K"><w:rPr><w:rFonts w:ascii="DevLys 010"/></w:rPr></w:style></w:styles>',
          },
        ),
      );
      expect(paras(d).single.text, 'हिन्दी PAN नाम');
    });

    test('another old Hindi font is reported, not guessed', () {
      final d = parseDocx(docx(para(run('abc', '<w:rFonts w:ascii="Chanakya"/>'))));
      expect((d.unknownFont, d.krutiConverted), (true, false));
    });

    test('lists: numbers, levels, restart and bullets', () {
      String item(String text, String num, [int level = 0]) => para(run(text), '<w:numPr><w:ilvl w:val="$level"/><w:numId w:val="$num"/></w:numPr>');
      final d = parseDocx(
        docx(
          item('a', '1') + item('b', '1', 1) + item('c', '1', 1) + item('d', '1') + item('e', '1', 1) + item('f', '2') + item('g', '3') + item('h', '0'),
          parts: {
            'word/numbering.xml':
                '<w:numbering $_ns><w:abstractNum w:abstractNumId="0">'
                '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl>'
                '<w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="lowerRoman"/><w:lvlText w:val="%1.(%2)"/></w:lvl></w:abstractNum>'
                '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/><w:lvlText w:val="\uF0B7"/></w:lvl></w:abstractNum>'
                '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
                '<w:num w:numId="2"><w:abstractNumId w:val="0"/><w:lvlOverride w:ilvl="0"><w:startOverride w:val="5"/></w:lvlOverride></w:num>'
                '<w:num w:numId="3"><w:abstractNumId w:val="1"/></w:num></w:numbering>',
          },
        ),
      );
      expect([for (final p in paras(d)) p.marker], ['1.', '1.(i)', '1.(ii)', '2.', '2.(i)', '5.', '•', null]);
      expect((paras(d).first.left, paras(d).first.firstLine), (36, -18));
    });

    test('tables: merged cells, widths and lines', () {
      String cell(String t, [String props = '']) => '<w:tc><w:tcPr>$props</w:tcPr>${para(run(t))}</w:tc>';
      const line = 'w:val="single"';
      final d = parseDocx(
        docx(
          '<w:tbl><w:tblPr><w:tblBorders><w:top $line/><w:left $line/><w:bottom $line/><w:right $line/><w:insideH $line/><w:insideV $line/></w:tblBorders></w:tblPr>'
          '<w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="1000"/><w:gridCol w:w="1000"/></w:tblGrid>'
          '<w:tr>${cell('A', '<w:vMerge w:val="restart"/>')}${cell('B', '<w:gridSpan w:val="2"/>')}</w:tr>'
          '<w:tr>${cell('', '<w:vMerge/>')}${cell('C')}${cell('D', '<w:tcBorders><w:right w:val="nil"/></w:tcBorders>')}</w:tr></w:tbl>',
        ),
      );
      final t = d.blocks.single as WordTable;
      expect([for (final c in t.rows[0].cells) c.width], [100, 100]);
      expect([for (final c in t.rows[1].cells) c.width], [100, 50, 50]);
      expect((t.rows[0].cells[0].sides.bottom, t.rows[1].cells[0].sides.top, t.rows[1].cells[0].sides.bottom), (false, false, true));
      expect(t.rows[1].cells[2].sides.right, isFalse);
    });

    test('deleted, hidden and field code text is left out; links and content boxes stay', () {
      final d = parseDocx(
        docx(
          para(
            '${run('a')}<w:del>${run('X')}</w:del><w:ins>${run('b')}</w:ins>${run('X', '<w:vanish/>')}<w:hyperlink>${run('c')}</w:hyperlink>'
            '<w:sdt><w:sdtContent>${run('d')}</w:sdtContent></w:sdt><w:r><w:instrText>PAGE</w:instrText></w:r><w:r><w:t>e</w:t><w:tab/><w:t>f</w:t><w:br/><w:t>g</w:t></w:r>',
          ),
        ),
      );
      expect(paras(d).single.text, 'abcde\tf\ng');
    });

    test('a page break inside a paragraph splits it', () {
      final d = parseDocx(
        docx(para('${run('one')}<w:r><w:br w:type="page"/></w:r>${run('two')}') + para('<w:r><w:br w:type="page"/></w:r>') + para(run('three'))),
      );
      expect([for (final b in d.blocks) b is WordPara ? b.text : '|'], ['one', '|', 'two', '|', 'three']);
    });

    test('pictures, header, and a text box taken once', () {
      String drawing(String id) => '<w:r><w:drawing><wp:inline><wp:extent cx="1270000" cy="635000"/><a:blip r:embed="$id"/></wp:inline></w:drawing></w:r>';
      final box = '<w:txbxContent>${para(run('box'))}</w:txbxContent>';
      final d = parseDocx(
        docx(
          '${para(drawing('rId1'))}${para('<w:r><mc:AlternateContent><mc:Choice><w:drawing>$box</w:drawing></mc:Choice><mc:Fallback><w:pict>$box</w:pict></mc:Fallback></mc:AlternateContent></w:r>')}'
          '<w:sectPr><w:headerReference w:type="default" r:id="rId2"/><w:pgSz w:w="12240"/><w:pgMar w:left="1440" w:right="1440"/></w:sectPr>',
          parts: {'word/_rels/document.xml.rels': rels, 'word/media/a.png': png, 'word/header1.xml': '<w:hdr $_ns>${para(run('Top'))}</w:hdr>'},
        ),
      );
      final pic = paras(d).first.content.single as WordPicture;
      expect((pic.width, pic.height), (100, 50));
      expect(pic.bytes, png);
      expect(paras(d).where((p) => p.text == 'box'), hasLength(1));
      expect((d.header.single as WordPara).text, 'Top');
      expect((d.pageWidth, d.textWidth, d.missingPicture), (612, 468, false));
    });

    test('files it cannot read say why', () {
      const ole = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];
      expect(() => parseDocx(Uint8List.fromList([...ole, 0, 0])), fails(WordProblem.oldFormat));
      expect(
        () => parseDocx(
          Uint8List.fromList([
            ...ole,
            for (final c in 'EncryptedPackage'.codeUnits) ...[c, 0],
          ]),
        ),
        fails(WordProblem.locked),
      );
      expect(() => parseDocx(Uint8List.fromList(utf8.encode('hello'))), fails(WordProblem.broken));
      expect(() => parseDocx(Uint8List(0)), fails(WordProblem.broken));
      final whole = docx(para(run('x')));
      expect(() => parseDocx(Uint8List.sublistView(whole, 0, whole.length ~/ 2)), fails(WordProblem.broken));
    });
  });

  group('screen', () {
    late Directory tmp;
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final mukta = FontLoader('Mukta');
      for (final w in ['Regular', 'SemiBold', 'ExtraBold']) {
        mukta.addFont(rootBundle.load('assets/fonts/Mukta-$w.ttf'));
      }
      await mukta.load();
      tmp = await Directory.systemTemp.createTemp('fs_viewer');
      await Jobs.initAt(Directory('${tmp.path}/jobs'));
    });
    tearDownAll(() => tmp.delete(recursive: true));

    Future<void> open(WidgetTester t, String name, List<int> bytes, {Size size = const Size(412, 860), required Finder until}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'onboarded': true});
      final prefs = await SharedPreferences.getInstance();
      final path = '${tmp.path}/123_$name';
      File(path).writeAsBytesSync(bytes);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            pendingFilesProvider.overrideWith(() => PendingFiles(initial: [path])),
          ],
          child: FormSaathiApp(router: buildRouter(initial: '/tool/view')),
        ),
      );
      for (var i = 0; i < 200 && until.evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pump(const Duration(milliseconds: 500));
      expect(until, findsWidgets);
    }

    for (final (label, size) in [('phone', const Size(412, 860)), ('small phone', const Size(320, 640)), ('desktop', const Size(1280, 800))]) {
      testWidgets('shows every format on $label without layout errors', (t) async {
        for (final f in docFormats) {
          await open(t, '${f.id}.docx', buildRichDocx(f.blank), size: size, until: find.byType(WordView));
          expect(t.takeException(), isNull, reason: f.id);
          await t.drag(find.byType(ListView).last, const Offset(0, -3000));
          await t.pump(const Duration(seconds: 1));
          expect(t.takeException(), isNull, reason: f.id);
          await t.pumpWidget(const SizedBox());
        }
      });
    }

    final ends = docx(para('${run('Date')}<w:r><w:tab/></w:r>${run('Sign')}', '<w:tabs><w:tab w:val="right" w:pos="9026"/></w:tabs>'));

    testWidgets('a right tab puts the text at the right margin, on one line', (t) async {
      await open(t, 'a.docx', ends, until: find.textContaining('Sign', findRichText: true));
      final para = t.renderObject<RenderBox>(find.textContaining('Sign', findRichText: true).last);
      expect(para.size.height, lessThan(20));
      expect(para.size.width, greaterThan(350));
    });

    testWidgets('zooms by button and by two fingers, within limits', (t) async {
      await open(t, 'a.docx', ends, until: find.byType(WordView));
      double zoom() => t.widget<WordView>(find.byType(WordView)).zoom;
      await t.tap(find.byIcon(Icons.zoom_in));
      await t.pump();
      expect(zoom(), 1.25);
      final a = await t.startGesture(const Offset(180, 300), pointer: 1), b = await t.startGesture(const Offset(220, 300), pointer: 2);
      await t.pump();
      await b.moveBy(const Offset(40, 0));
      await t.pump();
      expect(zoom(), closeTo(2.5, 0.01));
      await b.moveBy(const Offset(400, 0));
      await t.pump();
      expect(zoom(), WordView.maxZoom);
      await a.up();
      await b.up();
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('an old .doc explains itself and offers another app', (t) async {
      const channel = MethodChannel('form_saathi/share');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => false);
      await open(t, 'old.doc', [0xD0, 0xCF, 0x11, 0xE0, 0, 0, 0, 0, 0, 0], until: find.textContaining('पुरानी Word फ़ाइल'));
      expect(find.text('दूसरे ऐप में खोलें'), findsOneWidget);
      expect(find.text('old.doc'), findsWidgets);
    });

    testWidgets('a second file opens in the viewer that is already open', (t) async {
      final next = '${tmp.path}/456_next.docx';
      File(next).writeAsBytesSync(docx(para(run('Second'))));
      await open(t, 'a.docx', ends, until: find.byType(WordView));
      final page = t.element(find.byType(WordView));
      ProviderScope.containerOf(page).read(pendingFilesProvider.notifier).set([next]);
      openTool(page, 'view');
      for (var i = 0; i < 100 && find.text('Second', findRichText: true).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Second', findRichText: true), findsWidgets);
      expect(find.byType(ViewerScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('a tool left open underneath does not take the files of the next one', (t) async {
      await open(t, 'a.docx', ends, until: find.byType(WordView));
      final page = t.element(find.byType(WordView));
      final next = '${tmp.path}/456_next.docx';
      File(next).writeAsBytesSync(docx(para(run('Second'))));
      final got = ProviderScope.containerOf(page);
      openTool(page, 'pdf-pages');
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      got.read(pendingFilesProvider.notifier).set([next]);
      openTool(t.element(find.byType(Scaffold).last), 'view');
      for (var i = 0; i < 100 && find.text('Second', findRichText: true).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Second', findRichText: true), findsWidgets);
    });

    testWidgets('a damaged .docx and a damaged PDF say so', (t) async {
      await open(t, 'bad.docx', utf8.encode('nope'), until: find.textContaining('यह फ़ाइल नहीं खुली'));
      await t.pumpWidget(const SizedBox());
      await open(t, 'bad.pdf', utf8.encode('nope'), until: find.textContaining('यह PDF नहीं खुली'));
    });
  });
}
