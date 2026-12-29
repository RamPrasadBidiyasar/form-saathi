import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// One line of text found in a photo, with where it sits.
class OcrLine {
  const OcrLine(this.text, this.box);
  final String text;
  final Rect box;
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
          for (final l in b.lines) OcrLine(l.text, l.boundingBox),
      ];
    } finally {
      await r.close();
    }
  }
}

/// Letters that count as "real text": Devanagari and Latin.
final _letter = RegExp(r'[\u0900-\u097Fa-zA-Z]');

/// How much real text a reading holds. A sideways photo reads as a few
/// scattered marks, an upright one as many letters.
int textScore(List<OcrLine> lines) => lines.fold(0, (n, l) => n + _letter.allMatches(l.text).length);

/// Readies a photo for reading: upright from EXIF, at most 2400 px on the
/// long side, grey with stretched contrast so coloured stamp paper and
/// faint print read better. Writes [turns] quarter-turn copies too.
Future<List<String>> prepareForOcr(String path, Directory work, {List<int> turns = const [0, 1, 3]}) async {
  final bytes = await File(path).readAsBytes();
  final out = await compute(_prepare, (bytes, turns));
  final paths = <String>[];
  for (final (i, b) in out.indexed) {
    final f = File(p.join(work.path, 'ocr_${DateTime.now().microsecondsSinceEpoch}_$i.jpg'));
    await f.writeAsBytes(b);
    paths.add(f.path);
  }
  return paths;
}

List<Uint8List> _prepare((Uint8List, List<int>) a) {
  final (bytes, turns) = a;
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
  return [for (final t in turns) img.encodeJpg(t == 0 ? im : img.copyRotate(im, angle: 90 * t), quality: 92)];
}

/// Reads [path] the right way up: tries the photo as it is and turned a
/// quarter each way, and keeps whichever reading has the most text.
Future<List<OcrLine>> readUpright(OcrEngine engine, String path, Directory work) async {
  final copies = await prepareForOcr(path, work);
  List<OcrLine> best = const [];
  var bestScore = -1;
  try {
    for (final c in copies) {
      final lines = await engine.read(c);
      final s = textScore(lines);
      if (s > bestScore) {
        best = lines;
        bestScore = s;
      }
      // An upright page reads clearly the first time: no need to turn it.
      if (c == copies.first && s > 400) break;
    }
  } finally {
    for (final c in copies) {
      File(c).delete().ignore();
    }
  }
  return best;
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
