import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/ops/image_ops.dart';
import 'package:form_saathi/core/ops/kruti.dart';
import 'package:form_saathi/core/ops/pdf_ops.dart' show inkRatio;
import 'package:form_saathi/core/ops/small_ops.dart';
import 'package:image/image.dart' as img;

/// A noisy test photo so JPEG sizes behave like real photos.
Uint8List samplePhoto({int w = 900, int h = 1200}) {
  final im = img.Image(width: w, height: h, numChannels: 3);
  var s = 7;
  for (final p in im) {
    s = s * 16807 % 2147483647;
    final n = s % 40;
    p
      ..r = (p.x * 255 ~/ w + n).clamp(0, 255)
      ..g = (p.y * 255 ~/ h + n).clamp(0, 255)
      ..b = (128 + n).clamp(0, 255);
  }
  return img.encodeJpg(im, quality: 95);
}

void main() {
  group('photo to target size', () {
    test('lands inside the KB range at the exact pixel size', () {
      final r = processPhoto(PhotoJob(bytes: samplePhoto(), width: 350, height: 450, minKb: 20, maxKb: 50));
      expect(r.width, 350);
      expect(r.height, 450);
      expect(r.bytes.length, inInclusiveRange(20 * 1024, 50 * 1024));
      expect(r.fits, isTrue);
    });

    test('pads a file that is too small up to the minimum', () {
      final r = processPhoto(PhotoJob(bytes: samplePhoto(), width: 100, height: 120, minKb: 50, maxKb: 100));
      expect(r.padded, isTrue);
      expect(r.bytes.length, inInclusiveRange(50 * 1024, 100 * 1024));
      expect(img.decodeJpg(r.bytes), isNotNull, reason: 'padded JPEG must still decode');
    });

    test('never steps quality up past the maximum', () {
      // Just under the minimum at q92, far over the maximum at q100.
      final im = img.decodeJpg(samplePhoto(w: 350, h: 450))!;
      int size(int q) => img.encodeJpg(im, quality: q, chroma: img.JpegChroma.yuv420).length;
      final minKb = size(92) ~/ 1024 + 1;
      final maxKb = minKb + 4;
      expect(size(100), greaterThan(maxKb * 1024), reason: 'test setup');
      final r = encodeToTarget(im, OutFormat.jpg, minKb, maxKb);
      expect(r.bytes.length, inInclusiveRange(minKb * 1024, maxKb * 1024));
      expect(r.fits, isTrue);
    });

    test('shrinks pixels when no size is fixed and the limit is tight', () {
      final r = processPhoto(PhotoJob(bytes: samplePhoto(w: 2000, h: 2600), maxKb: 15));
      expect(r.bytes.length, lessThanOrEqualTo(15 * 1024));
      expect(r.width, lessThan(2000));
    });

    test('name strip keeps the requested size', () {
      final r = processPhoto(PhotoJob(bytes: samplePhoto(), width: 350, height: 450, stripName: 'Ramesh Kumar', stripDate: '11-12-2026'));
      expect((r.width, r.height), (350, 450));
    });

    test('signature cleaning makes paper white and trims margins', () {
      final im = img.Image(width: 600, height: 300, numChannels: 3);
      img.fill(im, color: img.ColorRgb8(200, 196, 185));
      img.fillRect(im, x1: 200, y1: 130, x2: 400, y2: 150, color: img.ColorRgb8(30, 40, 90));
      final out = cleanSignature(im);
      expect(out.width, lessThan(600));
      expect(out.getPixel(1, 1).r, 255);
    });
  });

  group('Kruti Dev', () {
    test('Kruti → Unicode, including ि and reph reordering', () {
      expect(krutiToUnicode('Hkkjr'), 'भारत');
      expect(krutiToUnicode('fgUnh'), 'हिन्दी');
      expect(krutiToUnicode('dk;Z'), 'कार्य');
      expect(krutiToUnicode('jktLFkku'), 'राजस्थान');
    });

    test('Unicode → Kruti round trips', () {
      for (final w in ['भारत', 'हिन्दी', 'कार्य', 'राजस्थान', 'प्रमाण पत्र', 'विद्यालय']) {
        expect(krutiToUnicode(unicodeToKruti(w)), w, reason: w);
      }
    });
  });

  group('age', () {
    test('years, months and days on a cut-off date', () {
      final a = ageOn(DateTime(2000, 5, 20), DateTime(2027, 1, 1));
      expect((a.years, a.months, a.days), (26, 7, 12));
    });
    test('birthday on the cut-off date', () {
      final a = ageOn(DateTime(2005, 1, 1), DateTime(2027, 1, 1));
      expect((a.years, a.months, a.days), (22, 0, 0));
    });
    test('leap day', () {
      final a = ageOn(DateTime(2004, 2, 29), DateTime(2025, 2, 28));
      expect(a.years, 20);
    });
  });

  group('page ranges', () {
    test('parses lists and open ranges', () {
      expect(parsePageRanges('1-3, 5, 8-', 10), {1, 2, 3, 5, 8, 9, 10});
      expect(parsePageRanges('2 4', 5), {2, 4});
    });
    test('rejects out-of-range or bad input', () {
      expect(parsePageRanges('0', 5), isNull);
      expect(parsePageRanges('3-9', 5), isNull);
      expect(parsePageRanges('abc', 5), isNull);
      expect(parsePageRanges('', 5), isNull);
    });
  });

  group('small helpers', () {
    test('UPI link', () {
      expect(upiUri(vpa: 'shop@okbank', name: 'Mitra Kendra', amount: 50), 'upi://pay?pa=shop%40okbank&pn=Mitra%20Kendra&am=50.00&cu=INR');
      expect(isValidVpa('shop@okbank'), isTrue);
      expect(isValidVpa('not a vpa'), isFalse);
    });

    test('Wi-Fi QR escapes special characters', () {
      expect(wifiQr(ssid: 'Shop;1', password: 'a:b'), r'WIFI:T:WPA;S:Shop\;1;P:a\:b;;');
    });

    test('docx is a valid zip with the document part', () {
      final z = ZipDecoder().decodeBytes(buildDocx(['पहला पेज\nline 2', 'page <2> & more']));
      final doc = String.fromCharCodes(z.findFile('word/document.xml')!.content);
      expect(doc, contains('&lt;2&gt; &amp; more'));
      expect(z.findFile('[Content_Types].xml'), isNotNull);
    });

    test('csv quotes and has a BOM for Excel', () {
      expect(
        toCsv([
          ['a', 'b,c'],
          ['"x"', 1],
        ]),
        '﻿a,"b,c"\r\n"""x""",1\r\n',
      );
    });
  });
  group('blank pages', () {
    test('white page with scanner dust counts as blank, text page does not', () {
      final white = Uint8List(10000)..fillRange(0, 10000, 250);
      for (var i = 0; i < 10; i++) {
        white[i * 997] = 30; // a few dust specks
      }
      expect(inkRatio(white), lessThanOrEqualTo(0.003));
      final text = Uint8List.fromList(white)..fillRange(2000, 2600, 20);
      expect(inkRatio(text), greaterThan(0.003));
    });
  });
}
