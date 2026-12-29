import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// One line of text found in a photo, with where it sits.
class OcrLine {
  const OcrLine(this.text, this.box, {this.angle});
  final String text;
  final Rect box;

  /// Degrees the line is turned clockwise, if the reader can tell.
  final double? angle;
}

/// Reads text out of a photo. Android uses Google's on-device reader with
/// the Hindi (Devanagari) model, which also reads English. Nothing leaves
/// the phone. Other platforms have no reader yet: [available] is false.
abstract class OcrEngine {
  bool get available;

  /// Lines found in the image at [path], as it is (no rotation).
  Future<List<OcrLine>> read(String path);
}

class MlKitOcr implements OcrEngine {
  @override
  bool get available => !kIsWeb && Platform.isAndroid;

  @override
  Future<List<OcrLine>> read(String path) async {
    final r = TextRecognizer(script: TextRecognitionScript.devanagiri);
    try {
      final found = await r.processImage(InputImage.fromFilePath(path));
      return [
        for (final b in found.blocks)
          for (final l in b.lines) OcrLine(bengaliToHindi(l.text), l.boundingBox, angle: l.angle),
      ];
    } finally {
      await r.close();
    }
  }
}

/// The Hindi reader sometimes puts a look-alike Bengali letter or digit in
/// a Hindi word. Both scripts keep the same order in Unicode, so each
/// letter has its Hindi twin; digits become ordinary ones.
String bengaliToHindi(String s) => s.replaceAllMapped(RegExp(r'[\u0981-\u09CD\u09DC-\u09E3\u09E6-\u09EF]'), (m) {
  final c = m[0]!.codeUnitAt(0);
  return String.fromCharCode(c >= 0x09E6 ? c - 0x09E6 + 0x30 : c - 0x80);
});

/// Letters that count as "real text": Devanagari and Latin.
final _letter = RegExp(r'[\u0900-\u097Fa-zA-Z]');

/// How much real text a reading holds. A sideways photo reads as a few
/// scattered marks, an upright one as many letters.
int textScore(List<OcrLine> lines) => lines.fold(0, (n, l) => n + _letter.allMatches(l.text).length);

/// Which way the text runs: how many clockwise quarter turns the page has
/// been given (0 is upright). Longer lines count for more. Null when there
/// is no text to go by, or the reader gave no angles.
int? pageTurn(List<OcrLine> lines) {
  final votes = [0, 0, 0, 0];
  for (final l in lines) {
    final a = l.angle;
    if (a != null) votes[(a / 90).round() % 4] += _letter.allMatches(l.text).length;
  }
  final most = votes.reduce(math.max);
  return most == 0 ? null : votes.indexOf(most);
}

/// A photo read the right way up.
class OcrPage {
  const OcrPage(this.lines, this.image);
  final List<OcrLine> lines;

  /// The upright grey copy (JPEG) that [lines] were read from.
  final Uint8List image;
}

/// Readies a photo for reading: upright from EXIF, at most 2400 px on the
/// long side, grey with stretched contrast so coloured stamp paper and
/// faint print read better.
Uint8List _prepare(Uint8List bytes) {
  var im = img.decodeImage(bytes);
  if (im == null) throw const FormatException('not an image');
  im = img.bakeOrientation(im);
  final long = math.max(im.width, im.height);
  if (long > 2400) {
    im = im.width >= im.height
        ? img.copyResize(im, width: 2400, interpolation: img.Interpolation.average)
        : img.copyResize(im, height: 2400, interpolation: img.Interpolation.average);
  }
  im = img.grayscale(im);
  im = img.normalize(im, min: 0, max: 255);
  return img.encodeJpg(im, quality: 92);
}

Uint8List _rotate((Uint8List, int) a) => img.encodeJpg(img.copyRotate(img.decodeJpg(a.$1)!, angle: 90 * a.$2), quality: 92);

Future<List<OcrLine>> _readBytes(OcrEngine engine, Uint8List jpg, Directory work) async {
  final f = File(p.join(work.path, 'ocr_${DateTime.now().microsecondsSinceEpoch}.jpg'));
  await f.writeAsBytes(jpg);
  try {
    return await engine.read(f.path);
  } finally {
    f.delete().ignore();
  }
}

/// Reads [path] the right way up. The reader also understands sideways and
/// upside-down text, but then its boxes are turned too and the lines cannot
/// be put in order, so a turned page is straightened and read again.
Future<OcrPage> readUpright(OcrEngine engine, String path, Directory work) async {
  final image = await compute(_prepare, await File(path).readAsBytes());
  final first = OcrPage(await _readBytes(engine, image, work), image);
  final turn = pageTurn(first.lines);
  if (turn == 0) return first;

  Future<OcrPage> turned(int quarters) async {
    final t = await compute(_rotate, (image, quarters));
    return OcrPage(await _readBytes(engine, t, work), t);
  }

  if (turn != null) return turned(4 - turn);
  // No angle to go by: keep whichever way finds the most text.
  var best = first;
  for (final q in const [1, 3]) {
    final page = await turned(q);
    if (textScore(page.lines) > textScore(best.lines)) best = page;
  }
  return best;
}

/// The part of a page that holds the names, read again on its own.
class NameLines {
  const NameLines(this.image, this.texts);

  /// The lines as they are in the photo (JPEG), to check the names against.
  final Uint8List image;

  /// Fresh readings, the most trusted first.
  final List<String> texts;
}

/// Finds the lines from [from] to [to] and reads them again with only the
/// darkest ink kept: names are typed in bold black, often over the grey
/// print of stamp paper. Null when [from] is not on the page.
Future<NameLines?> readNameLines(OcrEngine engine, OcrPage page, RegExp from, RegExp to, Directory work) async {
  final start = page.lines.where((l) => from.hasMatch(l.text)).firstOrNull;
  if (start == null) return null;
  final h = start.box.height;
  final end = page.lines.where((l) => to.hasMatch(l.text) && l.box.top >= start.box.top && l.box.top < start.box.bottom + h * 3).firstOrNull;
  final (shown, dark) = await compute(_cropNames, (page.image, start.box.top - h * 0.6, (end ?? start).box.bottom + h * 0.4));
  return NameLines(shown, [for (final d in dark) linesToText(await _readBytes(engine, d, work))]);
}

(Uint8List, List<Uint8List>) _cropNames((Uint8List, double, double) a) {
  final im = img.decodeJpg(a.$1)!;
  final top = a.$2.floor().clamp(0, im.height - 1);
  final band = img.copyCrop(im, x: 0, y: top, width: im.width, height: a.$3.ceil().clamp(top + 1, im.height) - top);
  // Darkest ink only, then a gentler cut for paler print.
  return (
    img.encodeJpg(band, quality: 90),
    [
      for (final (lo, hi) in const [(20, 80), (0, 120)]) img.encodeJpg(_levels(band, lo, hi), quality: 95),
    ],
  );
}

/// Everything darker than [lo] turns black and lighter than [hi] white.
img.Image _levels(img.Image src, int lo, int hi) {
  final out = src.clone();
  for (final px in out) {
    final v = ((px.r - lo) * 255 / (hi - lo)).round().clamp(0, 255);
    px.setRgb(v, v, v);
  }
  return out;
}

/// Puts lines in reading order and joins them into text: lines that sit
/// side by side (table cells) share a row, joined with wide gaps; a large
/// vertical gap starts a new paragraph.
String linesToText(List<OcrLine> lines) {
  final rows = groupRows(lines);
  if (rows.isEmpty) return '';
  final heights = [for (final l in lines) l.box.height]..sort();
  final h = heights[heights.length ~/ 2];
  final out = StringBuffer();
  double? lastBottom;
  for (final row in rows) {
    final top = row.map((l) => l.box.top).reduce(math.min);
    if (lastBottom != null) out.write(top - lastBottom > h * 1.1 ? '\n\n' : '\n');
    out.write(row.map((l) => l.text.trim()).join('    '));
    lastBottom = row.map((l) => l.box.bottom).reduce(math.max);
  }
  return out.toString();
}

/// Lines grouped into rows (top to bottom), each row left to right.
List<List<OcrLine>> groupRows(List<OcrLine> lines) {
  final sorted = [...lines.where((l) => l.text.trim().isNotEmpty)]..sort((a, b) => a.box.center.dy.compareTo(b.box.center.dy));
  final rows = <List<OcrLine>>[];
  for (final l in sorted) {
    final row = rows.isEmpty ? null : rows.last;
    if (row != null) {
      final top = row.map((x) => x.box.top).reduce(math.max);
      final bottom = row.map((x) => x.box.bottom).reduce(math.min);
      final overlap = math.min(bottom, l.box.bottom) - math.max(top, l.box.top);
      if (overlap > math.min(l.box.height, bottom - top) * 0.5) {
        row.add(l);
        continue;
      }
    }
    rows.add([l]);
  }
  for (final r in rows) {
    r.sort((a, b) => a.box.left.compareTo(b.box.left));
  }
  return rows;
}
