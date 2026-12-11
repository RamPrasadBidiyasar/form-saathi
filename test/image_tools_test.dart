// Scan, image conversion, QR reading, presets and settings.
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/ops/image_ops.dart';
import 'package:form_saathi/core/ops/qr_decode.dart';
import 'package:form_saathi/core/presets.dart';
import 'package:form_saathi/core/settings.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:qr/qr.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A grey "photo of a page": uneven light, a darker table around it, ink lines.
img.Image pagePhoto() {
  final im = img.Image(width: 800, height: 1000, numChannels: 3);
  for (final p in im) {
    final onPaper = p.x > 100 && p.x < 700 && p.y > 100 && p.y < 900;
    final light = 170 - (p.x + p.y) ~/ 40; // shadow towards bottom-right
    final ink = onPaper && p.y % 60 < 6 && p.x > 160 && p.x < 640;
    final v = !onPaper ? 60 : (ink ? 40 : light);
    p
      ..r = v
      ..g = v
      ..b = (v * 0.95).round();
  }
  return im;
}

Uint8List qrPng(String data, {int scale = 8}) {
  final code = QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));
  final n = code.moduleCount, quiet = 4;
  final im = img.Image(width: (n + 2 * quiet) * scale, height: (n + 2 * quiet) * scale, numChannels: 3);
  img.fill(im, color: img.ColorRgb8(255, 255, 255));
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      if (code.isDark(r, c)) {
        img.fillRect(
          im,
          x1: (c + quiet) * scale,
          y1: (r + quiet) * scale,
          x2: (c + quiet + 1) * scale - 1,
          y2: (r + quiet + 1) * scale - 1,
          color: img.ColorRgb8(0, 0, 0),
        );
      }
    }
  }
  return img.encodePng(im);
}

double meanLuma(img.Image im) {
  var s = 0.0;
  for (final p in im) {
    s += (p.r + p.g + p.b) / 3;
  }
  return s / (im.width * im.height);
}

void main() {
  group('document scan', () {
    final photo = img.encodeJpg(pagePhoto(), quality: 92);
    const corners = [(0.125, 0.1), (0.875, 0.1), (0.875, 0.9), (0.125, 0.9)];

    test('corners crop and straighten to the page', () {
      final out = img.decodeJpg(processScan(ScanJob(bytes: photo, corners: corners, filter: ScanFilter.original)))!;
      expect(out.width, closeTo(600, 4));
      expect(out.height, closeTo(800, 4));
    });

    test('clean filter makes paper white and keeps ink dark', () {
      final orig = img.decodeJpg(processScan(ScanJob(bytes: photo, corners: corners, filter: ScanFilter.original)))!;
      final clean = img.decodeJpg(processScan(ScanJob(bytes: photo, corners: corners, filter: ScanFilter.clean)))!;
      expect(meanLuma(clean), greaterThan(meanLuma(orig) + 40));
      // Ink rows are at page y % 60 < 6, i.e. 380..385 after the 100 px crop.
      final paper = clean.getPixel(300, 330), ink = clean.getPixel(300, 382);
      expect(paper.r, greaterThan(230));
      expect(ink.r, lessThan(paper.r - 80));
    });

    test('grey and photocopy have no colour', () {
      for (final f in [ScanFilter.gray, ScanFilter.photocopy]) {
        final out = img.decodeJpg(processScan(ScanJob(bytes: photo, corners: corners, filter: f)))!;
        final px = out.getPixel(200, 200);
        expect((px.r - px.b).abs(), lessThan(6), reason: '$f');
      }
    });

    test('size limit, then rotation', () {
      final out = img.decodeJpg(processScan(ScanJob(bytes: photo, quarterTurns: 1, maxDim: 500, filter: ScanFilter.original)))!;
      expect(out.width, 500);
      expect(out.height, 400);
    });
  });

  group('image convert and resize', () {
    final png = img.encodePng(pagePhoto());

    test('PNG to JPG under a size, at a smaller scale', () {
      final r = convertImage(ConvertJob(bytes: png, maxKb: 40, scalePercent: 50));
      expect(img.decodeJpg(r.bytes), isNotNull);
      expect(r.width, 400);
      expect(r.bytes.length, lessThanOrEqualTo(40 * 1024));
      expect(r.fits, isTrue);
    });

    test('JPG to PNG', () {
      final r = convertImage(ConvertJob(bytes: img.encodeJpg(pagePhoto()), format: OutFormat.png));
      expect(img.decodePng(r.bytes), isNotNull);
    });

    test('normalise limits size and flattens transparency onto white', () {
      final rgba = img.Image(width: 3000, height: 1000, numChannels: 4); // fully transparent
      final out = img.decodeJpg(normaliseToJpeg(img.encodePng(rgba), maxDim: 1200))!;
      expect(out.width, 1200);
      expect(out.getPixel(10, 10).r, greaterThan(245));
    });

    test('photo whitening turns a plain wall white and leaves the face', () {
      final im = img.Image(width: 300, height: 400, numChannels: 3);
      img.fill(im, color: img.ColorRgb8(200, 205, 190)); // light wall
      img.fillCircle(im, x: 150, y: 170, radius: 70, color: img.ColorRgb8(190, 130, 100)); // face
      final r = processPhoto(PhotoJob(bytes: img.encodeJpg(im, quality: 95), whiteBackground: true));
      final out = img.decodeJpg(r.bytes)!;
      expect(out.getPixel(10, 10).r, greaterThan(240));
      expect(out.getPixel(150, 170).g, lessThan(170));
    });
  });

  group('QR reader', () {
    test('reads a link and Hindi text', () {
      expect(decodeQrFromImage(qrPng('https://sso.rajasthan.gov.in')), 'https://sso.rajasthan.gov.in');
      expect(decodeQrFromImage(qrPng('upi://pay?pa=shop@okbank&pn=ई-मित्र')), 'upi://pay?pa=shop@okbank&pn=ई-मित्र');
    });

    test('reads a small QR inside a big photo', () {
      final big = img.Image(width: 1600, height: 1200, numChannels: 3);
      img.fill(big, color: img.ColorRgb8(180, 180, 175));
      img.compositeImage(big, img.decodePng(qrPng('hello', scale: 5))!, dstX: 900, dstY: 600);
      expect(decodeQrFromImage(img.encodeJpg(big, quality: 90)), 'hello');
    });

    test('returns null when there is no QR', () {
      expect(decodeQrFromImage(img.encodePng(pagePhoto())), isNull);
    });
  });

  group('presets', () {
    late ProviderContainer c;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    });
    tearDown(() => c.dispose());

    const mine = Preset(id: 'x1', name: 'SSC फ़ोटो', kind: PresetKind.photo, minKb: 20, maxKb: 50, width: 200, height: 230);

    test('built-ins are always there; custom ones come first and persist', () async {
      expect(c.read(presetsProvider).where((p) => p.builtIn), isNotEmpty);
      c.read(presetsProvider.notifier).upsert(mine);
      expect(c.read(presetsProvider).first.name, 'SSC फ़ोटो');
      final again = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())]);
      expect(again.read(presetsProvider).first.maxKb, 50);
      again.dispose();
    });

    test('export then import copies presets with new ids', () {
      final n = c.read(presetsProvider.notifier);
      n.upsert(mine);
      final text = n.export();
      expect(n.import(text), 1);
      final custom = n.custom;
      expect(custom, hasLength(2));
      expect(custom.map((p) => p.id).toSet(), hasLength(2));
      expect(custom.every((p) => p.name == 'SSC फ़ोटो' && p.width == 200), isTrue);
    });

    test('remove deletes only that preset; a damaged store is ignored', () async {
      final n = c.read(presetsProvider.notifier)..upsert(mine);
      n.remove('x1');
      expect(n.custom, isEmpty);
      SharedPreferences.setMockInitialValues({'customPresets': '{not json'});
      final broken = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())]);
      expect(broken.read(presetsProvider), builtInPresets);
      broken.dispose();
    });
  });

  group('settings', () {
    test('defaults, then changes are saved', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
      final s = c.read(settingsProvider);
      expect(s.language, 'hi');
      expect(s.autoDeleteDays, 7);
      c.read(settingsProvider.notifier).setThemeMode(ThemeMode.dark);
      expect(prefs.getInt('themeMode'), ThemeMode.dark.index);
      c.dispose();
    });
  });
}
