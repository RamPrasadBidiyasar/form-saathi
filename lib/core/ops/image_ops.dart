import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Pure image functions. Everything here is synchronous and free of Flutter,
/// so callers run it with `Isolate.run` and the UI never stalls.

enum OutFormat { jpg, png }

/// A crop in normalised (0..1) image coordinates.
class NRect {
  const NRect(this.left, this.top, this.width, this.height);
  final double left, top, width, height;
  static const full = NRect(0, 0, 1, 1);
}

class PhotoJob {
  const PhotoJob({
    required this.bytes,
    this.crop = NRect.full,
    this.quarterTurns = 0,
    this.width,
    this.height,
    this.minKb,
    this.maxKb,
    this.format = OutFormat.jpg,
    this.stripName,
    this.stripDate,
    this.cleanSignature = false,
    this.whiteBackground = false,
  });

  final Uint8List bytes;
  final NRect crop;
  final int quarterTurns;

  /// Output size in pixels. When both are null the cropped size is kept and
  /// the image may be scaled down to reach [maxKb].
  final int? width, height;
  final int? minKb, maxKb;
  final OutFormat format;
  final String? stripName, stripDate;
  final bool cleanSignature;
  final bool whiteBackground;
}

class PhotoResult {
  const PhotoResult({required this.bytes, required this.width, required this.height, required this.fits, this.quality, this.padded = false});
  final Uint8List bytes;
  final int width, height;
  final bool fits;
  final int? quality;

  /// True when the file was below the minimum even at best quality, and
  /// empty comment bytes were added to reach it.
  final bool padded;
}

img.Image decodeUpright(Uint8List bytes) {
  final d = img.decodeImage(bytes);
  if (d == null) throw const FormatException('Not an image');
  return img.bakeOrientation(d);
}

img.Image _rotate(img.Image s, int quarterTurns) {
  final t = quarterTurns % 4;
  return t == 0 ? s : img.copyRotate(s, angle: 90 * t);
}

img.Image _crop(img.Image s, NRect r) {
  if (r.left <= 0 && r.top <= 0 && r.width >= 1 && r.height >= 1) return s;
  final x = (r.left * s.width).round().clamp(0, s.width - 1);
  final y = (r.top * s.height).round().clamp(0, s.height - 1);
  final w = (r.width * s.width).round().clamp(1, s.width - x);
  final h = (r.height * s.height).round().clamp(1, s.height - y);
  return img.copyCrop(s, x: x, y: y, width: w, height: h);
}

/// Resizes to exactly [w]×[h], cropping the centre to keep the aspect ratio.
img.Image coverResize(img.Image s, int w, int h) {
  final target = w / h, src = s.width / s.height;
  img.Image c = s;
  if ((src - target).abs() > 0.01) {
    if (src > target) {
      final cw = (s.height * target).round();
      c = img.copyCrop(s, x: (s.width - cw) ~/ 2, y: 0, width: cw, height: s.height);
    } else {
      final ch = (s.width / target).round();
      c = img.copyCrop(s, x: 0, y: (s.height - ch) ~/ 2, width: s.width, height: ch);
    }
  }
  return img.copyResize(c, width: w, height: h, interpolation: img.Interpolation.average);
}

PhotoResult processPhoto(PhotoJob job) {
  var im = _crop(_rotate(decodeUpright(job.bytes), job.quarterTurns), job.crop);
  if (job.cleanSignature) im = cleanSignature(im);

  final hasStrip = (job.stripName?.trim().isNotEmpty ?? false) || (job.stripDate?.trim().isNotEmpty ?? false);
  final w = job.width, h = job.height;
  if (w != null && h != null) {
    if (hasStrip) {
      final band = math.max(28, (h * 0.17).round());
      final photo = coverResize(im, w, h - band);
      if (job.whiteBackground) whitenBackground(photo);
      im = _withStrip(photo, band, job.stripName ?? '', job.stripDate ?? '');
    } else {
      im = coverResize(im, w, h);
      if (job.whiteBackground) whitenBackground(im);
    }
  } else {
    if (job.whiteBackground) whitenBackground(im);
    if (hasStrip) {
      final band = math.max(28, (im.height * 0.17).round());
      im = _withStrip(im, band, job.stripName ?? '', job.stripDate ?? '');
    }
  }
  return encodeToTarget(im, job.format, job.minKb, job.maxKb, allowScale: w == null || h == null);
}

/// Encodes [im] so the file lands inside [minKb]..[maxKb].
/// JPEG: binary search on quality, then (if allowed) shrink the image.
/// If the file is too small even at full quality, pad with a JPEG comment.
PhotoResult encodeToTarget(img.Image im, OutFormat fmt, int? minKb, int? maxKb, {bool allowScale = true}) {
  Uint8List enc(img.Image i, int q) => fmt == OutFormat.png ? img.encodePng(i, level: 9) : img.encodeJpg(i, quality: q, chroma: img.JpegChroma.yuv420);

  final maxB = maxKb == null ? null : maxKb * 1024;
  final minB = minKb == null ? null : minKb * 1024;
  PhotoResult res(Uint8List b, img.Image i, int? q, {bool padded = false}) => PhotoResult(
    bytes: b,
    width: i.width,
    height: i.height,
    quality: fmt == OutFormat.png ? null : q,
    padded: padded,
    fits: (maxB == null || b.length <= maxB) && (minB == null || b.length >= minB),
  );

  var cur = im;
  for (var attempt = 0; attempt < 12; attempt++) {
    if (fmt == OutFormat.png) {
      final b = enc(cur, 0);
      if (maxB == null || b.length <= maxB || !allowScale) return res(b, cur, null);
    } else {
      final top = enc(cur, 92);
      if (maxB == null || top.length <= maxB) {
        if (minB == null || top.length >= minB) return res(top, cur, 92);
        // Too small at 92: take the highest quality above it that stays under max.
        var best = top;
        var bestQ = 92;
        for (var q = 93; q <= 100; q++) {
          final b = enc(cur, q);
          if (maxB != null && b.length > maxB) break;
          best = b;
          bestQ = q;
          if (b.length >= minB) return res(best, cur, bestQ);
        }
        final goal = maxB == null ? minB + 2048 : math.min(maxB, minB + ((maxB - minB) ~/ 3));
        return res(padJpeg(best, goal), cur, bestQ, padded: true);
      }
      // Highest quality that fits under max.
      var lo = 8, hi = 91;
      Uint8List? fit;
      int? fitQ;
      while (lo <= hi) {
        final mid = (lo + hi) ~/ 2;
        final b = enc(cur, mid);
        if (b.length <= maxB) {
          fit = b;
          fitQ = mid;
          lo = mid + 1;
        } else {
          hi = mid - 1;
        }
      }
      if (fit != null) {
        if (minB != null && fit.length < minB) return res(padJpeg(fit, minB + 1024), cur, fitQ, padded: true);
        return res(fit, cur, fitQ);
      }
      if (!allowScale) {
        final b = enc(cur, 8);
        return res(b, cur, 8);
      }
    }
    if (cur.width < 40 || cur.height < 40) break;
    cur = img.copyResize(cur, width: (cur.width * 0.85).round(), interpolation: img.Interpolation.average);
  }
  final b = enc(cur, 8);
  return res(b, cur, 8);
}

/// Adds empty JPEG comment (COM) segments right after SOI until [target] bytes.
Uint8List padJpeg(Uint8List jpg, int target) {
  if (jpg.length >= target || jpg.length < 2) return jpg;
  final out = BytesBuilder(copy: false)..add(jpg.sublist(0, 2));
  var need = target - jpg.length;
  while (need > 4) {
    final payload = math.min(65533, need - 4);
    final len = payload + 2;
    out
      ..add([0xFF, 0xFE, len >> 8, len & 0xFF])
      ..add(Uint8List(payload));
    need -= payload + 4;
  }
  out.add(jpg.sublist(2));
  return out.toBytes();
}

img.Image _withStrip(img.Image photo, int band, String name, String date) {
  final out = img.Image(width: photo.width, height: photo.height + band, numChannels: 3);
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(out, photo, dstX: 0, dstY: 0);
  img.drawLine(out, x1: 0, y1: photo.height, x2: photo.width, y2: photo.height, color: img.ColorRgb8(200, 200, 200));
  final lines = [name.trim().toUpperCase(), date.trim()].where((s) => s.isNotEmpty).toList();
  final font = _fitFont(lines, photo.width - 8, band ~/ math.max(1, lines.length));
  final lineH = font.lineHeight;
  var y = photo.height + ((band - lineH * lines.length) ~/ 2).clamp(0, band);
  for (final l in lines) {
    final tw = textWidth(font, l);
    img.drawString(out, l, font: font, x: ((photo.width - tw) ~/ 2).clamp(0, photo.width), y: y, color: img.ColorRgb8(0, 0, 0));
    y += lineH;
  }
  return out;
}

img.BitmapFont _fitFont(List<String> lines, int maxW, int maxLineH) {
  for (final f in [img.arial48, img.arial24, img.arial14]) {
    if (f.lineHeight <= maxLineH && lines.every((l) => textWidth(f, l) <= maxW)) return f;
  }
  return img.arial14;
}

int textWidth(img.BitmapFont f, String s) => s.codeUnits.fold(0, (w, c) => w + (f.characters[c]?.xAdvance ?? f.base ~/ 2));

/// Turns a photo of a signature on paper into dark ink on pure white,
/// then trims the empty margins.
img.Image cleanSignature(img.Image src) {
  final g = img.grayscale(img.Image.from(src));
  final t = otsu(g);
  final out = img.Image(width: g.width, height: g.height, numChannels: 3);
  var minX = g.width, minY = g.height, maxX = -1, maxY = -1;
  for (final p in g) {
    final l = p.r.toInt();
    int v;
    if (l >= t + 12) {
      v = 255;
    } else if (l <= t - 18) {
      v = (l * 0.35).round();
    } else {
      final k = (l - (t - 18)) / 30.0;
      v = ((1 - k) * l * 0.35 + k * 255).round();
    }
    out.setPixelRgb(p.x, p.y, v, v, v);
    if (v < 160) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
  }
  if (maxX < 0) return out;
  final mx = ((maxX - minX) * 0.06).round() + 4, my = ((maxY - minY) * 0.12).round() + 4;
  final x = math.max(0, minX - mx), y = math.max(0, minY - my);
  return img.copyCrop(out, x: x, y: y, width: math.min(out.width - x, maxX - minX + 2 * mx), height: math.min(out.height - y, maxY - minY + 2 * my));
}

/// Otsu's threshold on the red channel of a grayscale image.
int otsu(img.Image gray) {
  final hist = List<int>.filled(256, 0);
  for (final p in gray) {
    hist[p.r.toInt().clamp(0, 255)]++;
  }
  final total = gray.width * gray.height;
  var sum = 0.0;
  for (var i = 0; i < 256; i++) {
    sum += i * hist[i];
  }
  var sumB = 0.0, wB = 0, best = 0.0, t = 127;
  for (var i = 0; i < 256; i++) {
    wB += hist[i];
    if (wB == 0) continue;
    final wF = total - wB;
    if (wF == 0) break;
    sumB += i * hist[i];
    final mB = sumB / wB, mF = (sum - sumB) / wF;
    final between = wB * wF * (mB - mF) * (mB - mF);
    if (between > best) {
      best = between;
      t = i;
    }
  }
  return t;
}

/// Replaces a plain background that touches the image border with white.
/// Works for passport-style photos taken against a wall; it is a simple
/// colour flood fill, not a person detector.
void whitenBackground(img.Image im, {int tolerance = 38}) {
  final w = im.width, h = im.height;
  // Average border colour.
  var r = 0, g = 0, b = 0, n = 0;
  void acc(int x, int y) {
    final p = im.getPixel(x, y);
    r += p.r.toInt();
    g += p.g.toInt();
    b += p.b.toInt();
    n++;
  }

  for (var x = 0; x < w; x++) {
    acc(x, 0);
  }
  for (var y = 0; y < h ~/ 2; y++) {
    acc(0, y);
    acc(w - 1, y);
  }
  final br = r / n, bg = g / n, bb = b / n;
  final tol2 = tolerance * tolerance;
  bool isBg(int x, int y) {
    final p = im.getPixel(x, y);
    final dr = p.r - br, dg = p.g - bg, db = p.b - bb;
    return dr * dr + dg * dg + db * db <= tol2;
  }

  final seen = Uint8List(w * h);
  final stack = <int>[];
  void seed(int x, int y) {
    final i = y * w + x;
    if (seen[i] == 0 && isBg(x, y)) {
      seen[i] = 1;
      stack.add(i);
    }
  }

  // Seed from the top and the upper part of the sides only: the bottom
  // edge is usually clothing.
  for (var x = 0; x < w; x++) {
    seed(x, 0);
  }
  for (var y = 0; y < (h * 0.7).round(); y++) {
    seed(0, y);
    seed(w - 1, y);
  }
  while (stack.isNotEmpty) {
    final i = stack.removeLast();
    final x = i % w, y = i ~/ w;
    if (x > 0) seed(x - 1, y);
    if (x < w - 1) seed(x + 1, y);
    if (y > 0) seed(x, y - 1);
    if (y < h - 1) seed(x, y + 1);
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (seen[y * w + x] == 1) im.setPixelRgb(x, y, 255, 255, 255);
    }
  }
}

// ---------------------------------------------------------------- scanning

enum ScanFilter { original, clean, gray, photocopy }

class ScanJob {
  const ScanJob({required this.bytes, this.corners, this.quarterTurns = 0, this.filter = ScanFilter.clean, this.maxDim = 2200});
  final Uint8List bytes;

  /// Normalised corners: top-left, top-right, bottom-right, bottom-left.
  final List<(double, double)>? corners;
  final int quarterTurns;
  final ScanFilter filter;
  final int maxDim;
}

/// Straighten, filter and return a JPEG of one scanned page.
Uint8List processScan(ScanJob job) {
  var im = decodeUpright(job.bytes);
  final longest = math.max(im.width, im.height);
  if (longest > job.maxDim) {
    im = im.width >= im.height
        ? img.copyResize(im, width: job.maxDim, interpolation: img.Interpolation.average)
        : img.copyResize(im, height: job.maxDim, interpolation: img.Interpolation.average);
  }
  if (job.corners != null) im = rectify(im, job.corners!);
  im = _rotate(im, job.quarterTurns);
  im = applyScanFilter(im, job.filter);
  return img.encodeJpg(im, quality: job.filter == ScanFilter.photocopy ? 80 : 85);
}

img.Image rectify(img.Image im, List<(double, double)> c) {
  img.Point pt((double, double) v) => img.Point(v.$1 * (im.width - 1), v.$2 * (im.height - 1));
  final tl = pt(c[0]), tr = pt(c[1]), br = pt(c[2]), bl = pt(c[3]);
  double d(img.Point a, img.Point b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
  final w = math.max(d(tl, tr), d(bl, br)).round().clamp(16, 6000);
  final h = math.max(d(tl, bl), d(tr, br)).round().clamp(16, 6000);
  final to = img.Image(width: w, height: h, numChannels: 3);
  return img.copyRectify(im, topLeft: tl, topRight: tr, bottomLeft: bl, bottomRight: br, interpolation: img.Interpolation.linear, toImage: to);
}

img.Image applyScanFilter(img.Image im, ScanFilter f) {
  switch (f) {
    case ScanFilter.original:
      return im;
    case ScanFilter.gray:
      return img.grayscale(img.Image.from(im));
    case ScanFilter.clean:
      return _divideBackground(im, gray: false);
    case ScanFilter.photocopy:
      final g = _divideBackground(im, gray: true);
      for (final p in g) {
        final v = p.r.toInt();
        final o = ((v - 150) * 255 / 70).round().clamp(0, 255);
        p
          ..r = o
          ..g = o
          ..b = o;
      }
      return g;
  }
}

/// Removes shadows and uneven light: divides each pixel by a blurred copy
/// of the page (the "paper"), so paper becomes white and ink stays dark.
img.Image _divideBackground(img.Image src, {required bool gray}) {
  final base = gray ? img.grayscale(img.Image.from(src)) : img.Image.from(src);
  final small = img.copyResize(base, width: math.max(8, base.width ~/ 8), interpolation: img.Interpolation.average);
  final blurred = img.gaussianBlur(small, radius: 6);
  final bgFull = img.copyResize(blurred, width: base.width, height: base.height, interpolation: img.Interpolation.linear);
  for (final p in base) {
    final q = bgFull.getPixel(p.x, p.y);
    int div(num c, num b) => (c * 255 / math.max(1, b) * 1.02).round().clamp(0, 255);
    p
      ..r = div(p.r, q.r)
      ..g = div(p.g, q.g)
      ..b = div(p.b, q.b);
  }
  return base;
}

/// Decodes any image, fixes orientation, limits size and returns a JPEG.
Uint8List normaliseToJpeg(Uint8List bytes, {int maxDim = 2400, int quality = 88}) {
  var im = decodeUpright(bytes);
  if (math.max(im.width, im.height) > maxDim) {
    im = im.width >= im.height ? img.copyResize(im, width: maxDim) : img.copyResize(im, height: maxDim);
  }
  if (im.hasAlpha) {
    final flat = img.Image(width: im.width, height: im.height, numChannels: 3);
    img.fill(flat, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(flat, im);
    im = flat;
  }
  return img.encodeJpg(im, quality: quality);
}

/// Image converter/resizer used by the "Reduce size" tool for images.
class ConvertJob {
  const ConvertJob({required this.bytes, this.format = OutFormat.jpg, this.maxKb, this.scalePercent = 100});
  final Uint8List bytes;
  final OutFormat format;
  final int? maxKb;
  final int scalePercent;
}

PhotoResult convertImage(ConvertJob j) {
  var im = decodeUpright(j.bytes);
  if (j.scalePercent != 100) {
    im = img.copyResize(im, width: math.max(1, im.width * j.scalePercent ~/ 100), interpolation: img.Interpolation.average);
  }
  return encodeToTarget(im, j.format, null, j.maxKb);
}
