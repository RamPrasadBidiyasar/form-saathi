import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' show PdfColors, PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

import 'image_ops.dart';

const double mm = PdfPageFormat.mm;

class CancelToken {
  bool cancelled = false;
  void cancel() => cancelled = true;
}

class Cancelled implements Exception {
  const Cancelled();
}

typedef Progress = void Function(int done, int total);

// ---------------------------------------------------------------- building

enum PageFit { a4, a4Landscape, imageSize }

class _ImgPage {
  const _ImgPage(this.jpg, this.wPt, this.hPt);
  final Uint8List jpg;
  final double wPt, hPt;
}

Future<Uint8List> _buildImagePdfAsync(List<_ImgPage> pages, double marginPt, bool contain) async {
  final doc = pw.Document(compress: true);
  for (final p in pages) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(p.wPt, p.hPt, marginAll: marginPt),
        build: (_) => pw.Center(child: pw.Image(pw.MemoryImage(p.jpg), fit: contain ? pw.BoxFit.contain : pw.BoxFit.fill)),
      ),
    );
  }
  return doc.save();
}

/// One PDF from many images. Images are normalised to JPEG first.
Future<Uint8List> imagesToPdf(List<Uint8List> images, {PageFit fit = PageFit.a4, double marginMm = 10, Progress? onProgress}) async {
  final pages = <_ImgPage>[];
  for (var i = 0; i < images.length; i++) {
    final src = images[i];
    final (jpg, w, h) = await Isolate.run(() {
      final j = normaliseToJpeg(src, maxDim: 2200, quality: 85);
      final d = img.decodeJpg(j)!;
      return (j, d.width, d.height);
    });
    switch (fit) {
      case PageFit.a4:
        pages.add(_ImgPage(jpg, PdfPageFormat.a4.width, PdfPageFormat.a4.height));
      case PageFit.a4Landscape:
        pages.add(_ImgPage(jpg, PdfPageFormat.a4.height, PdfPageFormat.a4.width));
      case PageFit.imageSize:
        // Treat the image as 150 dpi so a phone photo becomes roughly A4.
        final scale = 72 / 150;
        pages.add(_ImgPage(jpg, w * scale + 2 * marginMm * mm, h * scale + 2 * marginMm * mm));
    }
    onProgress?.call(i + 1, images.length);
  }
  final margin = marginMm * mm;
  return Isolate.run(() => _buildImagePdfAsync(pages, margin, true));
}

// ---------------------------------------------------------------- pdfrx

/// Opens a PDF. Throws [PdfPasswordException] when a password is needed
/// or the given one is wrong.
Future<PdfDocument> openPdf(String path, {String? password}) {
  // PDFium asks again after a wrong password; answer once, then give up,
  // or a wrong password would loop forever.
  var asked = false;
  return PdfDocument.openFile(
    path,
    passwordProvider: password == null
        ? null
        : () {
            if (asked) return null;
            asked = true;
            return password;
          },
    firstAttemptByEmptyPassword: password == null,
  );
}

class PageRef {
  const PageRef(this.path, this.index, {this.quarterTurns = 0});
  final String path;

  /// 0-based page index.
  final int index;
  final int quarterTurns;
  PageRef rotated() => PageRef(path, index, quarterTurns: (quarterTurns + 1) % 4);
}

/// Builds a new PDF from pages of one or more PDFs, keeping text and
/// vector content (no re-rendering). Used for merge, split, reorder,
/// rotate and delete.
Future<Uint8List> assemblePages(List<PageRef> refs) async {
  final docs = <String, PdfDocument>{};
  try {
    for (final r in refs) {
      docs[r.path] ??= await openPdf(r.path);
    }
    final out = await PdfDocument.createNew(sourceName: 'assembled-${DateTime.now().microsecondsSinceEpoch}');
    try {
      out.pages = [
        for (final r in refs)
          r.quarterTurns == 0 ? docs[r.path]!.pages[r.index] : docs[r.path]!.pages[r.index].rotatedBy(PdfPageRotation.values[r.quarterTurns % 4]),
      ];
      return await out.encodePdf();
    } finally {
      await out.dispose();
    }
  } finally {
    for (final d in docs.values) {
      await d.dispose();
    }
  }
}

/// Saves a copy without the password (the person must know it).
Future<Uint8List> unlockPdf(String path, String password) async {
  final doc = await openPdf(path, password: password);
  try {
    return await doc.encodePdf(removeSecurity: true);
  } finally {
    await doc.dispose();
  }
}

Future<bool> needsPassword(String path) async {
  try {
    final d = await openPdf(path);
    await d.dispose();
    return false;
  } on PdfPasswordException {
    return true;
  }
}

/// Renders one page to JPEG at [dpi].
Future<(Uint8List, double, double)> renderPageJpeg(PdfPage page, {double dpi = 150, int quality = 85, bool gray = false}) async {
  final scale = dpi / 72;
  final w = (page.width * scale).round().clamp(1, 8000), h = (page.height * scale).round().clamp(1, 8000);
  final image = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), width: w, height: h, backgroundColor: 0xFFFFFFFF);
  if (image == null) throw StateError('Could not render page ${page.pageNumber}');
  final px = Uint8List.fromList(image.pixels);
  final iw = image.width, ih = image.height;
  image.dispose();
  final jpg = await Isolate.run(() {
    var im = img.Image.fromBytes(width: iw, height: ih, bytes: px.buffer, numChannels: 4, order: img.ChannelOrder.bgra);
    if (gray) im = img.grayscale(im);
    return img.encodeJpg(im, quality: quality);
  });
  return (jpg, page.width, page.height);
}

/// Each page as a JPEG.
Future<List<Uint8List>> pdfToImages(String path, {double dpi = 150, int quality = 90, Progress? onProgress, CancelToken? cancel}) async {
  final doc = await openPdf(path);
  try {
    final out = <Uint8List>[];
    for (var i = 0; i < doc.pages.length; i++) {
      if (cancel?.cancelled ?? false) throw const Cancelled();
      out.add((await renderPageJpeg(doc.pages[i], dpi: dpi, quality: quality)).$1);
      onProgress?.call(i + 1, doc.pages.length);
    }
    return out;
  } finally {
    await doc.dispose();
  }
}

class CompressResult {
  const CompressResult(this.bytes, this.fits, this.dpi, this.quality, {this.original = false});
  final Uint8List bytes;
  final bool fits;
  final int dpi, quality;

  /// True when the input was already under the target and is returned as is.
  final bool original;
}

/// Shrinks a PDF under [targetKb] by re-rendering pages as images, starting
/// at good quality and stepping down. Stops at the first step that fits.
Future<CompressResult> compressPdf(String path, Uint8List original, int targetKb, {bool gray = false, Progress? onProgress, CancelToken? cancel}) async {
  final target = targetKb * 1024;
  if (original.length <= target) return CompressResult(original, true, 0, 0, original: true);
  const ladder = [(150, 75), (130, 65), (110, 58), (96, 52), (85, 46), (72, 40), (60, 34), (50, 28)];
  final doc = await openPdf(path);
  CompressResult? best;
  try {
    final n = doc.pages.length;
    for (var s = 0; s < ladder.length; s++) {
      final (dpi, q) = ladder[s];
      final pages = <_ImgPage>[];
      var total = 0;
      var over = false;
      for (var i = 0; i < n; i++) {
        if (cancel?.cancelled ?? false) throw const Cancelled();
        final (jpg, w, h) = await renderPageJpeg(doc.pages[i], dpi: dpi.toDouble(), quality: q, gray: gray);
        pages.add(_ImgPage(jpg, w, h));
        total += jpg.length;
        onProgress?.call(s * n + i + 1, ladder.length * n);
        // ~1.5 KB of PDF structure per page; leave room for it.
        if (total + n * 1500 > target && s < ladder.length - 1) {
          over = true;
          break;
        }
      }
      if (over) continue;
      final bytes = await Isolate.run(() => _buildImagePdfAsync(pages, 0, false));
      best = CompressResult(bytes, bytes.length <= target, dpi, q);
      if (best.fits) break;
    }
  } finally {
    await doc.dispose();
  }
  return best!;
}

/// Plain text of every page.
Future<List<String>> extractText(String path, {String? password}) async {
  final doc = await openPdf(path, password: password);
  try {
    final out = <String>[];
    for (final p in doc.pages) {
      out.add((await p.loadText())?.fullText ?? '');
    }
    return out;
  } finally {
    await doc.dispose();
  }
}

// ---------------------------------------------------------------- print sheets

/// Front and back of an ID card at true size (85.6 × 54 mm), several copies
/// on A4 with thin cut lines.
Future<Uint8List> idCardSheet({required Uint8List front, Uint8List? back, int copies = 1, double wMm = 85.6, double hMm = 54}) {
  return Isolate.run(() async {
    final f = pw.MemoryImage(normaliseToJpeg(front, maxDim: 1400, quality: 90));
    final b = back == null ? null : pw.MemoryImage(normaliseToJpeg(back, maxDim: 1400, quality: 90));
    final doc = pw.Document();
    final cards = <pw.ImageProvider>[];
    for (var i = 0; i < copies; i++) {
      cards.add(f);
      if (b != null) cards.add(b);
    }
    pw.Widget card(pw.ImageProvider p) => pw.Container(
      width: wMm * mm,
      height: hMm * mm,
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey500, width: 0.3)),
      child: pw.Image(p, fit: pw.BoxFit.cover),
    );
    const perPage = 8; // 2 across × 4 down
    for (var start = 0; start < cards.length; start += perPage) {
      final slice = cards.sublist(start, math.min(cards.length, start + perPage));
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.copyWith(marginTop: 15 * mm, marginBottom: 15 * mm, marginLeft: 12 * mm, marginRight: 12 * mm),
          build: (_) => pw.Wrap(spacing: 8 * mm, runSpacing: 8 * mm, children: slice.map(card).toList()),
        ),
      );
    }
    return doc.save();
  });
}

enum Paper { a4, photo4x6 }

int passportCapacity(Paper paper, double wMm, double hMm, {double gapMm = 2, double marginMm = 5}) {
  final (pw_, ph) = paper == Paper.a4 ? (210.0, 297.0) : (101.6, 152.4);
  final cols = ((pw_ - 2 * marginMm + gapMm) / (wMm + gapMm)).floor();
  final rows = ((ph - 2 * marginMm + gapMm) / (hMm + gapMm)).floor();
  return math.max(0, cols) * math.max(0, rows);
}

/// A sheet of passport photos with cut lines.
Future<Uint8List> passportSheet({required Uint8List photo, int count = 8, Paper paper = Paper.a4, double wMm = 35, double hMm = 45}) {
  return Isolate.run(() async {
    final im = pw.MemoryImage(normaliseToJpeg(photo, maxDim: 1000, quality: 92));
    final fmt = paper == Paper.a4 ? PdfPageFormat.a4 : const PdfPageFormat(101.6 * mm, 152.4 * mm);
    final cap = passportCapacity(paper, wMm, hMm);
    final doc = pw.Document();
    for (var start = 0; start < count; start += math.max(1, cap)) {
      final n = math.min(cap, count - start);
      doc.addPage(
        pw.Page(
          pageFormat: fmt.copyWith(marginTop: 5 * mm, marginBottom: 5 * mm, marginLeft: 5 * mm, marginRight: 5 * mm),
          build: (_) => pw.Wrap(
            spacing: 2 * mm,
            runSpacing: 2 * mm,
            children: List.generate(
              n,
              (_) => pw.Container(
                width: wMm * mm,
                height: hMm * mm,
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey500, width: 0.3)),
                child: pw.Image(im, fit: pw.BoxFit.cover),
              ),
            ),
          ),
        ),
      );
    }
    return doc.save();
  });
}

/// One image centred on A4 (used for printing a rendered QR card or a photo).
Future<Uint8List> singleImagePdf(Uint8List png, {double widthMm = 150}) {
  return Isolate.run(() async {
    final doc = pw.Document();
    final im = pw.MemoryImage(png);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Center(
          child: pw.SizedBox(
            width: widthMm * mm,
            child: pw.Image(im, fit: pw.BoxFit.contain),
          ),
        ),
      ),
    );
    return doc.save();
  });
}

// ---- Ideas taken from Stirling-PDF's tool list (MIT); our own implementation. ----

/// Share of "ink" pixels (darker than light grey) in an 8-bit grey buffer.
double inkRatio(Uint8List gray, {int threshold = 200}) {
  if (gray.isEmpty) return 0;
  var ink = 0;
  for (final v in gray) {
    if (v < threshold) ink++;
  }
  return ink / gray.length;
}

/// Pages that look empty (blank backs from a scanner), 0-based.
/// Renders each page small and counts dark pixels; a light border is ignored.
Future<List<int>> findBlankPages(String path, {double maxInk = 0.003, Progress? onProgress}) async {
  final doc = await openPdf(path);
  try {
    final blank = <int>[];
    for (var i = 0; i < doc.pages.length; i++) {
      final page = doc.pages[i];
      const dpi = 30.0;
      final w = (page.width * dpi / 72).round().clamp(8, 600), h = (page.height * dpi / 72).round().clamp(8, 600);
      final im = await page.render(fullWidth: w.toDouble(), fullHeight: h.toDouble(), width: w, height: h, backgroundColor: 0xFFFFFFFF);
      if (im != null) {
        final px = im.pixels;
        final bw = im.width, bh = im.height;
        final mx = (bw * 0.05).round(), my = (bh * 0.05).round();
        final gray = Uint8List((bw - 2 * mx) * (bh - 2 * my));
        var k = 0;
        for (var y = my; y < bh - my; y++) {
          for (var x = mx; x < bw - mx; x++) {
            final o = (y * bw + x) * 4; // BGRA
            gray[k++] = (px[o] * 29 + px[o + 1] * 150 + px[o + 2] * 77) >> 8;
          }
        }
        im.dispose();
        if (inkRatio(gray) <= maxInk) blank.add(i);
      }
      onProgress?.call(i + 1, doc.pages.length);
    }
    return blank;
  } finally {
    await doc.dispose();
  }
}

/// Splits pages into consecutive parts that each stay under [maxKb] where
/// possible. Pages are copied as they are (no quality loss). A single page
/// bigger than the limit becomes its own part; check `length` of each part.
Future<List<Uint8List>> splitBySize(List<PageRef> refs, int maxKb, {Progress? onProgress}) async {
  final limit = maxKb * 1024;
  final parts = <Uint8List>[];
  var start = 0;
  while (start < refs.length) {
    var best = await assemblePages(refs.sublist(start, start + 1));
    var end = start + 1;
    while (end < refs.length && best.length <= limit) {
      final next = await assemblePages(refs.sublist(start, end + 1));
      if (next.length > limit) break;
      best = next;
      end++;
    }
    parts.add(best);
    start = end;
    onProgress?.call(start, refs.length);
  }
  return parts;
}

/// Puts 2 or 4 pages on each A4 sheet to save paper.
/// 2 per sheet: landscape A4, side by side. 4 per sheet: portrait A4, 2 × 2.
Future<Uint8List> nUpPdf(String path, int perSheet, {double dpi = 200, Progress? onProgress, CancelToken? cancel}) async {
  assert(perSheet == 2 || perSheet == 4);
  final doc = await openPdf(path);
  final pages = <Uint8List>[];
  try {
    for (var i = 0; i < doc.pages.length; i++) {
      if (cancel?.cancelled ?? false) throw const Cancelled();
      pages.add((await renderPageJpeg(doc.pages[i], dpi: dpi, quality: 88)).$1);
      onProgress?.call(i + 1, doc.pages.length);
    }
  } finally {
    await doc.dispose();
  }
  return _nUpBuild(pages, perSheet);
}

Future<Uint8List> _nUpBuild(List<Uint8List> pages, int perSheet) => Isolate.run(() async {
  final out = pw.Document();
  final format = (perSheet == 2 ? PdfPageFormat.a4.landscape : PdfPageFormat.a4).copyWith(
    marginTop: 8 * mm,
    marginBottom: 8 * mm,
    marginLeft: 8 * mm,
    marginRight: 8 * mm,
  );
  final cols = 2, rows = perSheet == 2 ? 1 : 2;
  for (var s = 0; s < pages.length; s += perSheet) {
    final slice = pages.sublist(s, math.min(pages.length, s + perSheet));
    out.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(
          children: [
            for (var r = 0; r < rows; r++)
              pw.Expanded(
                child: pw.Row(
                  children: [
                    for (var c = 0; c < cols; c++)
                      pw.Expanded(
                        child: pw.Padding(
                          padding: const pw.EdgeInsets.all(3 * mm),
                          child: r * cols + c < slice.length
                              ? pw.Container(
                                  decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 0.3)),
                                  child: pw.Image(pw.MemoryImage(slice[r * cols + c]), fit: pw.BoxFit.contain),
                                )
                              : pw.SizedBox(),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
  return out.save();
});
