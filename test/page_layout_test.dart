import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/ops/doc_formats.dart';
import 'package:form_saathi/core/ops/ocr.dart';
import 'package:form_saathi/core/ops/page_layout.dart';
import 'package:form_saathi/core/ops/small_ops.dart';

/// Where the phone's reader found each line on a photo of a stamp-paper
/// affidavit: text, left, top, right, bottom, angle. The slips are the
/// reader's own; the names, places and numbers are made up.
const stampPaper = <(String, double, double, double, double, double)>[
  ('ON', 34, 1394, 60, 1413, 16.6),
  ('S) N', 2, 1497, 60, 1534, 19.2),
  ('\'noA Nज', -1, 1523, 96, 1575, 20.3),
  ('पुक सौ रुपये', 177, 213, 512, 282, -2.3),
  ('18 DEC ZG', 139, 775, 272, 820, -5.4),
  ('क्र.स', 208, 866, 239, 879, 0.0),
  ('02', 211, 944, 227, 957, 0.0),
  ('03', 214, 1005, 228, 1017, 0.0),
  ('04', 215, 1030, 229, 1041, 0.0),
  ('न० 0760रतNDA', 234, 473, 1003, 504, 0.0),
  ('05', 212, 1068, 234, 1083, 0.0),
  ('06', 211, 1108, 236, 1124, 0.0),
  ('भारतीय गैर न्यायिक', 285, 141, 907, 190, 0.0),
  ('राजस्थन्न गीता देवी पलि राम लाल जाति माली निवासी रामपुरा पंचायत समिति फुलेरा', 114, 656, 993, 690, 0.0),
  ('षतिहसील फुलेरा जिला जयपुर (राज.) का शपथपूर्वक बयान करती हूँ कि', 152, 686, 953, 729, -1.0),
  ('1. मैं शपथ पूर्वक बयान करती हूँ कि पंचायत समिति फुलेरा की प्रशासनिक स्वीकृति संख्या....', 206, 720, 899, 755, -0.9),
  ('दवारा मेरे नाम से प्रधानमंत्री आवास योजना ग्रामीण में आवास स्वीकृत हुआ है।', 269, 754, 833, 786, -0.9),
  ('07', 219, 1154, 234, 1165, 0.0),
  ('रु. 100', 260, 337, 515, 413, -1.3),
  ('| 04', 208, 1190, 253, 1208, -3.8),
  ('OO01 OO', 255, 492, 475, 516, 1.9),
  ('मैं शपथ पुर्वक बयान करता हूँ कि उक्त स्वीकृत आवास हेतु मेरे दवारा प्रस्तूत आवेदन पत्र में क्रम संख्या 10 के', 222, 782, 1018, 821, -1.1),
  ('बिन्द्र संख्या/ 01 से 10 तक के बिन्दुओं में वर्णित निम्न सूविधाएं मेरे पास उपलब्ध नहीं है:-', 208, 815, 860, 853, -1.2),
  ('बR', 204, 1212, 258, 1235, 0.0),
  ('09', 211, 1234, 236, 1248, 0.0),
  ('मापदण्ड', 324, 862, 384, 876, 0.0),
  ('स्यमव जयते', 573, 433, 654, 456, -4.3),
  ('NDIA NON JUDICIAL I', 417, 510, 876, 582, -1.4),
  ('मोटर साईकिल दुपहिया / तिपहिया/ चौपहिया वाहन / मछली नाव होने पर', 266, 889, 675, 922, -1.7),
  ('मेकेनाईज्ड़ तिपहिया/ चौपहिया वाहन कृषि उपकरण होने पर।', 274, 934, 615, 961, -1.6),
  ('परिवार का कोई सदस्य सरकारी कर्मचारी होने पर।', 276, 1019, 548, 1046, -1.9),
  ('किसान कैड़िट कार्ड, किसान सीमा 50 हजार या उससे अधिक होने पर।', 275, 975, 652, 1003, -1.7),
  ('शपथ पत्र', 575, 633, 657, 653, -1.2),
  ('इन्कमटैक्स होने पर।', 279, 1149, 393, 1168, -1.3),
  ('परिवार के गैर कृषि उधर्में का सरकार के साथ पंजीकृत होने पर।', 277, 1061, 616, 1086, -1.5),
  ('व्यावसायिक होने पर।', 276, 1192, 395, 1210, -1.2),
  ('परिवार के किसी भी सदस्य की आय अधिकतम रूपये 10 हजार प्रति माह या अधिक होने पर।', 278, 1099, 779, 1126, -1.1),
  ('स्वयं 25 एकड या अधिक सिंचित भूमि।', 273, 1230, 494, 1254, -1.5),
  ('Rs..100', 787, 215, 1005, 282, 0.0),
  ('ONE', 848, 297, 899, 346, -1.1),
  ('HUNDREDRUPEES', 709, 353, 1026, 403, -0.9),
  ('HARI 0 5 एकड़ या अधिक असिचित भूमि।', 183, 1266, 473, 1307, -2.0),
  ('DO', 827, 492, 867, 505, 0.9),
  ('IDETIFIED-BY', 303, 1473, 501, 1530, -9.1),
  ('.यह कि मैने शंपथ पत्र की मद् संख्या 01 से 03 को अपने जाति इल्म व यकिन से सही सही बिना किर्स तश्षे पते के', 221, 1405, 703, 1429, -1.1),
  ('हस्ताक्षर साक्षी', 260, 1451, 342, 1466, 0.0),
  ('नहीं है।', 910, 891, 949, 907, 0.0),
  ('विशेष विवर्ण', 892, 849, 970, 865, 1.5),
  ('नहीं है।', 907, 933, 946, 950, 0.0),
  ('CF 123456', 956, 625, 1080, 659, -2.1),
  ('नहीं है।', 916, 977, 955, 991, 0.0),
  ('दिनाक', 957, 722, 1007, 741, 0.0),
  ('ईश्वर मेरी मदद करें।', 834, 1405, 919, 1417, 0.6),
  ('/NOTARY', 624, 1446, 736, 1480, 4.1),
  ('JA ह०/अगुंठा निशानी आवेदक', 744, 1441, 919, 1461, 0.0),
  ('PHULERA (RAJ.)', 608, 1469, 763, 1508, 5.3),
  ('Reg. No. 12345', 610, 1495, 758, 1528, 4.2),
  ('नहीं है।', 921, 1018, 959, 1034, 0.0),
  ('नहीं है।', 931, 1060, 970, 1076, 0.0),
  ('नहीं है।', 931, 1103, 970, 1116, 0.0),
  ('नहीं है।', 932, 1143, 968, 1159, 0.0),
  (
    '3. मैं शपथ पूर्वक बंयान करती हूँ कि उपरोक्त क्रम संख्या 02 के बिन्दु संख्या 01 से 10 तक के संकय में कोई जानकारी छिपाने के कारण उक्त',
    192,
    1306,
    991,
    1340,
    -1.0,
  ),
  (
    '९प्रधानंती आवास योजना ग्रामीण में स्वीकृत आवास निरस्त करने का अधिकार यथास्थिति ग्राम प्रचायत / पंचायत समिति /जिला परिषद/ राज्य',
    202,
    1327,
    1009,
    1362,
    -1.1,
  ),
  (
    'सरकार /न्यायालय के पास सूरक्षित रहेगा तथा निरस्तीकरण के संबंध में मैं किसी भी क्षातिपुर्ति का दावेदार नहीं होउगा एवं तथ्य छिपाकर लाभ प्राप्त',
    208,
    1352,
    1029,
    1386,
    -1.0,
  ),
  ('करने के दोषी पाये जाने पर राज्य सरकार से प्राप्त अनुदान राशि दण्डनीय ब्यीजफ मुडे पी से ब्सतुरली योगज् होगी6', 216, 1378, 886, 1412, -0.9),
  ('नहीं है।', 929, 1186, 967, 1200, 0.0),
  ('नहीं है।', 929, 1226, 968, 1243, 0.0),
  ('नहीं है।', 934, 1268, 973, 1284, 0.0),
  ('गीतादैवी', 858, 1460, 1022, 1514, -5.0),
];

List<OcrLine> linesFrom(List<(String, double, double, double, double, double)> l) => [
  for (final (text, left, top, right, bottom, angle) in l) OcrLine(text, Rect.fromLTRB(left, top, right, bottom), angle: angle),
];

OcrLine at(String text, double left, double top, double width, {double angle = 0}) => OcrLine(text, Rect.fromLTWH(left, top, width, 20), angle: angle);

void main() {
  group('a stamp-paper affidavit', () {
    final page = layoutPage(linesFrom(stampPaper));
    final blocks = plainBlocks(page.text);

    test('has one table with every row whole', () {
      final table = blocks.whereType<DocTable>().single;
      expect(table.rows.length, 11);
      expect(table.headerRows, 1);
      expect(table.rows.first, ['क्र.स', 'मापदण्ड', 'विशेष विवर्ण']);
      expect([for (final r in table.rows.skip(1)) r[0]], ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10']);
      expect([for (final r in table.rows.skip(1)) r[2]], everyElement('नहीं है।'));
      expect(table.rows[3][1], startsWith('किसान'));
      expect(table.rows[7][1], 'इन्कमटैक्स होने पर।');
      expect(table.rows[8][1], 'व्यावसायिक होने पर।');
      expect(table.rows[10][1], '5 एकड़ या अधिक असिचित भूमि।', reason: 'the 5 is part of the wording');
    });

    test('keeps ordinary lines as paragraphs, each point on its own', () {
      final paras = [for (final b in blocks.whereType<DocPara>()) b.text];
      expect(paras.first, 'शपथ पत्र');
      expect(paras[1], allOf(contains('गीता देवी'), endsWith('करती हूँ कि')));
      expect(paras[2], allOf(startsWith('1. मैं शपथ'), contains('संख्या.... दिनाक दवारा'), endsWith('स्वीकृत हुआ है।')));
      expect(paras[3], allOf(startsWith('मैं शपथ पुर्वक'), endsWith('उपलब्ध नहीं है:-')));
      expect(paras[4], startsWith('3. मैं शपथ'));
      expect(paras[5], allOf(startsWith('.यह कि'), endsWith('ईश्वर मेरी मदद करें।')));
      expect(paras.length, 6);
    });

    test('the title is centred and the two places to sign share a line', () {
      expect(blocks.first, isA<DocPara>().having((p) => p.center, 'center', true));
      final ends = blocks.whereType<DocEnds>().single;
      expect(ends.left, 'हस्ताक्षर साक्षी');
      expect(ends.right, endsWith('निशानी आवेदक'));
    });

    test('leaves out the stamp print, seals and signature, and says so', () {
      for (final w in ['न्यायिक', 'HUNDRED', 'JUDICIAL', 'CF 123456', 'DEC', 'NOTARY', 'IDETIFIED', 'Reg. No.', 'गीतादैवी']) {
        expect(page.text, isNot(contains(w)));
        expect(page.leftOut.join(' '), contains(w));
      }
    });

    test('loses no line: each is in the text or in what was left out', () {
      final all = '${page.text} ${page.leftOut.join(' ')}';
      for (final (text, _, _, _, _, _) in stampPaper) {
        if (RegExp(r'^(\d\d|\| 04|बR|HARI.*)$').hasMatch(text)) continue; // row numbers, checked above
        expect(all, contains(text));
      }
    });
  });

  group('other pages', () {
    test('a plain letter keeps everything and has no table', () {
      final page = layoutPage([
        at('सेवा में,', 50, 50, 90),
        at('श्रीमान तहसीलदार महोदय, जयपुर', 50, 80, 300),
        at('विषय : मूल निवास बनवाने हेतु', 50, 130, 320),
        at('दिनांक 01.02.2026', 50, 300, 150),
        at('प्रार्थी', 600, 300, 60),
      ]);
      expect(page.leftOut, isEmpty);
      final blocks = plainBlocks(page.text);
      expect(blocks.whereType<DocTable>(), isEmpty);
      expect(blocks.whereType<DocEnds>().single.right, 'प्रार्थी');
      expect(page.text, contains('सेवा में,'));
    });

    test('an empty cell stays empty instead of pulling the next one over', () {
      final page = layoutPage([
        at('नाम', 50, 50, 60), at('पिता', 250, 50, 60), at('गाँव', 450, 50, 60), //
        at('राम', 50, 90, 60), at('जयपुर', 450, 90, 70),
        at('श्याम', 50, 130, 60), at('मोहन', 250, 130, 60), at('अजमेर', 450, 130, 70),
        at('गीता', 50, 170, 60), at('सोहन', 250, 170, 60), at('सीकर', 450, 170, 70),
      ]);
      expect(plainBlocks(page.text).whereType<DocTable>().single.rows, [
        ['नाम', 'पिता', 'गाँव'],
        ['राम', '', 'जयपुर'],
        ['श्याम', 'मोहन', 'अजमेर'],
        ['गीता', 'सोहन', 'सीकर'],
      ]);
    });

    test('a cell of two lines stays in one row', () {
      final page = layoutPage([
        for (final (i, t) in ['पहला', 'दूसरा', 'तीसरा'].indexed) ...[
          at('${i + 1}', 50, 50.0 + i * 70, 15),
          at('$t लंबा विवरण यहाँ से', 100, 50.0 + i * 70, 300),
          at('यहाँ तक', 100, 74.0 + i * 70, 100),
          at('हाँ', 500, 50.0 + i * 70, 40),
        ],
      ]);
      expect(plainBlocks(page.text).whereType<DocTable>().single.rows, [
        ['1', 'पहला लंबा विवरण यहाँ से यहाँ तक', 'हाँ'],
        ['2', 'दूसरा लंबा विवरण यहाँ से यहाँ तक', 'हाँ'],
        ['3', 'तीसरा लंबा विवरण यहाँ से यहाँ तक', 'हाँ'],
      ]);
    });

    test('numbers that are not a running count are never changed', () {
      final page = layoutPage([
        for (final (i, n) in ['12', '47', '9', '31'].indexed) ...[at(n, 50, 50.0 + i * 40, 30), at('मद ${'क' * (i + 3)}', 150, 50.0 + i * 40, 200)],
      ]);
      expect([for (final r in plainBlocks(page.text).whereType<DocTable>().single.rows) r[0]], ['12', '47', '9', '31']);
    });

    test('a tilted page is not mistaken for seals', () {
      final page = layoutPage([for (var i = 0; i < 5; i++) at('यह पूरी पंक्ति तिरछे पेज पर है $i', 50, 50.0 + i * 30, 600, angle: 6)]);
      expect(page.leftOut, isEmpty);
    });

    test('no text gives no text', () => expect(layoutPage(const []).text, ''));
  });
}
