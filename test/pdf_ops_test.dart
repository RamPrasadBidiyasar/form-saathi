// PDF tools, run against the real PDF engine (PDFium).
// Locally: PDFIUM_PATH=build/linux/x64/debug/bundle/lib/libpdfium.so flutter test
// On CI the engine downloads PDFium by itself.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/ops/pdf_ops.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx_engine/pdfrx_engine.dart';

late Directory tmp;

/// A PDF with one page per entry; null makes a blank page.
Future<String> textPdf(String name, List<String?> pages, {PdfPageFormat format = PdfPageFormat.a4}) async {
  final doc = pw.Document();
  for (final t in pages) {
    doc.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) => t == null
            ? pw.SizedBox()
            : pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(t, style: const pw.TextStyle(fontSize: 28)),
                  for (var i = 0; i < 20; i++) pw.Text('Line $i of the test document for $t'),
                ],
              ),
      ),
    );
  }
  final f = File('${tmp.path}/$name.pdf');
  await f.writeAsBytes(await doc.save());
  return f.path;
}

/// A noisy colour photo, like a phone picture of a document.
Uint8List photo({int w = 1200, int h = 1600, int seed = 7}) {
  final im = img.Image(width: w, height: h, numChannels: 3);
  var s = seed;
  for (final p in im) {
    s = s * 16807 % 2147483647;
    final n = s % 50;
    p
      ..r = (p.x * 255 ~/ w + n).clamp(0, 255)
      ..g = (p.y * 255 ~/ h + n).clamp(0, 255)
      ..b = (150 + n).clamp(0, 255);
  }
  return img.encodeJpg(im, quality: 92);
}

Future<String> save(String name, Uint8List bytes) async {
  final f = File('${tmp.path}/$name');
  await f.writeAsBytes(bytes);
  return f.path;
}

Future<List<(double, double)>> pageSizes(Uint8List pdf) async {
  final doc = await PdfDocument.openData(pdf);
  try {
    return [for (final p in doc.pages) (p.width, p.height)];
  } finally {
    await doc.dispose();
  }
}

Future<List<String>> pageTexts(String path) => extractText(path);

void main() {
  setUpAll(() async {
    await pdfrxInitialize();
    tmp = await Directory.systemTemp.createTemp('fs_pdf');
  });
  tearDownAll(() => tmp.delete(recursive: true));

  group('photos to PDF', () {
    test('one A4 page per photo, landscape and image-size fits too', () async {
      final pics = [photo(), photo(w: 1600, h: 1000, seed: 3)];
      final a4 = await pageSizes(await imagesToPdf(pics));
      expect(a4, hasLength(2));
      for (final (w, h) in a4) {
        expect(w, closeTo(595.3, 1));
        expect(h, closeTo(841.9, 1));
      }
      final land = await pageSizes(await imagesToPdf(pics, fit: PageFit.a4Landscape));
      expect(land.first.$1, greaterThan(land.first.$2));
      // Image-size pages are the photo plus a 10 mm white border.
      final own = await pageSizes(await imagesToPdf(pics, fit: PageFit.imageSize));
      const border = 2 * 10 * 72 / 25.4;
      expect((own[0].$1 - border) / (own[0].$2 - border), closeTo(1200 / 1600, 0.01));
      expect((own[1].$1 - border) / (own[1].$2 - border), closeTo(1600 / 1000, 0.01));
    });
  });

  group('merge, split and pages', () {
    test('merge two files, reorder and rotate; text stays real text', () async {
      final a = await textPdf('a', ['Alpha one', 'Alpha two']);
      final b = await textPdf('b', ['Beta one']);
      final out = await save('merged.pdf', await assemblePages([PageRef(b, 0), PageRef(a, 1, quarterTurns: 1), PageRef(a, 0)]));
      final texts = await pageTexts(out);
      expect(texts, hasLength(3));
      expect(texts[0], contains('Beta one'));
      expect(texts[1], contains('Alpha two'));
      expect(texts[2], contains('Alpha one'));
      final sizes = await pageSizes(await File(out).readAsBytes());
      expect(sizes[1].$1, greaterThan(sizes[1].$2), reason: 'rotated page is landscape');
    });

    test('split by size keeps every page, in order, and each part under the limit', () async {
      final pics = [for (var i = 0; i < 6; i++) photo(w: 700, h: 900, seed: i + 1)];
      final src = await save('photos.pdf', await imagesToPdf(pics));
      final refs = [for (var i = 0; i < 6; i++) PageRef(src, i)];
      final whole = await assemblePages(refs);
      final limitKb = (whole.length / 1024 / 2.5).ceil();
      final parts = await splitBySize(refs, limitKb);
      expect(parts.length, greaterThan(1));
      var pages = 0;
      for (final part in parts) {
        expect(part.length, lessThanOrEqualTo(limitKb * 1024));
        pages += (await pageSizes(part)).length;
      }
      expect(pages, 6);
    });

    test('finds blank pages only', () async {
      final path = await textPdf('blanks', ['Page one', null, 'Page three', null]);
      expect(await findBlankPages(path), [1, 3]);
    });

    test('2 per sheet is landscape, 4 per sheet is portrait, sheet count rounds up', () async {
      final path = await textPdf('five', ['1', '2', '3', '4', '5']);
      final two = await pageSizes(await nUpPdf(path, 2, dpi: 60));
      expect(two, hasLength(3));
      expect(two.first.$1, greaterThan(two.first.$2));
      final four = await pageSizes(await nUpPdf(path, 4, dpi: 60));
      expect(four, hasLength(2));
      expect(four.first.$2, greaterThan(four.first.$1));
    });
  });

  group('PDF to JPG', () {
    test('one JPEG per page at the asked DPI', () async {
      final path = await textPdf('jpg', ['One', 'Two']);
      final jpgs = await pdfToImages(path, dpi: 100);
      expect(jpgs, hasLength(2));
      final first = img.decodeJpg(jpgs.first)!;
      expect(first.width, closeTo(595 * 100 / 72, 2));
    });

    test('can be cancelled', () async {
      final path = await textPdf('cancel', ['One', 'Two', 'Three']);
      final token = CancelToken()..cancel();
      expect(pdfToImages(path, cancel: token), throwsA(isA<Cancelled>()));
    });
  });

  group('compress', () {
    test('a small file is returned untouched', () async {
      final path = await textPdf('small', ['Hello']);
      final bytes = await File(path).readAsBytes();
      final r = await compressPdf(path, bytes, 5000);
      expect(r.original, isTrue);
      expect(r.bytes, bytes);
    });

    test('a photo-heavy PDF comes down under the target', () async {
      final pics = [for (var i = 0; i < 3; i++) photo(seed: i + 11)];
      final bytes = await imagesToPdf(pics);
      final path = await save('heavy.pdf', bytes);
      final targetKb = (bytes.length / 1024 / 4).round();
      final r = await compressPdf(path, bytes, targetKb);
      expect(r.fits, isTrue);
      expect(r.bytes.length, lessThanOrEqualTo(targetKb * 1024));
      expect(await pageSizes(r.bytes), hasLength(3));
    });
  });

  group('password', () {
    const locked = 'test/fixtures/locked_1234.pdf';

    test('detects a locked PDF and unlocks it with the right password', () async {
      expect(await needsPassword(locked), isTrue);
      final out = await save('unlocked.pdf', await unlockPdf(locked, '1234'));
      expect(await needsPassword(out), isFalse);
      expect(await pageSizes(await File(out).readAsBytes()), hasLength(4));
      expect(await pdfToImages(out, dpi: 30), hasLength(4), reason: 'pages render');
    });

    test('a wrong password fails quickly instead of hanging', () async {
      await expectLater(unlockPdf(locked, '0000').timeout(const Duration(seconds: 10)), throwsA(isA<PdfPasswordException>()));
    });

    test('an open PDF does not need a password', () async {
      expect(await needsPassword(await textPdf('open', ['x'])), isFalse);
    });
  });

  group('PDF to Word', () {
    test('extracts each page text in order', () async {
      final path = await textPdf('words', ['First page text', 'Second page text']);
      final t = await extractText(path);
      expect(t, hasLength(2));
      expect(t[0], contains('First page text'));
      expect(t[1], contains('Second page text'));
    });
  });

  group('print sheets', () {
    test('ID card: 8 cards per A4; front and back both count', () async {
      final card = photo(w: 856, h: 540);
      expect(await pageSizes(await idCardSheet(front: card)), hasLength(1));
      final many = await pageSizes(await idCardSheet(front: card, back: card, copies: 5));
      expect(many, hasLength(2), reason: '10 card sides need 2 pages');
      expect(many.first.$1, closeTo(595.3, 1));
    });

    test('passport sheet capacity and page size', () async {
      expect(passportCapacity(Paper.a4, 35, 45), 30);
      expect(passportCapacity(Paper.photo4x6, 35, 45), greaterThanOrEqualTo(4));
      final four6 = await pageSizes(await passportSheet(photo: photo(w: 350, h: 450), count: 4, paper: Paper.photo4x6));
      expect(four6, hasLength(1));
      expect(four6.first.$1, closeTo(101.6 * 72 / 25.4, 1));
      expect(four6.first.$2, closeTo(152.4 * 72 / 25.4, 1));
    });

    test('single image PDF keeps the width in mm', () async {
      final png = img.encodePng(img.Image(width: 300, height: 300, numChannels: 3));
      final s = await pageSizes(await singleImagePdf(png, widthMm: 100));
      expect(s, hasLength(1));
      expect(s.first.$1, greaterThanOrEqualTo(100 * 72 / 25.4 - 1));
    });
  });
}
