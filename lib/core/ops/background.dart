import 'dart:isolate';
import 'dart:typed_data';

import 'image_ops.dart';
import 'qr_decode.dart';

// Background entry points. They are top-level on purpose: a closure made
// inside a widget's State can capture the State itself (timers, controllers),
// which cannot be sent to another isolate. These capture only their inputs.

Future<PhotoResult> runPhoto(PhotoJob job) => Isolate.run(() => processPhoto(job));

Future<Uint8List> runScan(ScanJob job) => Isolate.run(() => processScan(job));

Future<PhotoResult> runConvert(ConvertJob job) => Isolate.run(() => convertImage(job));

Future<Uint8List> runNormalise(Uint8List bytes, {int maxDim = 2400, int quality = 92}) =>
    Isolate.run(() => normaliseToJpeg(bytes, maxDim: maxDim, quality: quality));

Future<String?> runQrDecode(Uint8List bytes) => Isolate.run(() => decodeQrFromImage(bytes));
