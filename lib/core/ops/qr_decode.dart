import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

import 'image_ops.dart';

/// Finds and reads a QR code in a photo. Returns null if none is found.
/// Tries a few sizes and both binarizers, since phone photos vary a lot.
String? decodeQrFromImage(Uint8List bytes) {
  final src = decodeUpright(bytes);
  for (final maxDim in [1200, 800, 1800, 500]) {
    var im = src;
    final longest = im.width > im.height ? im.width : im.height;
    if (longest > maxDim) {
      im = im.width >= im.height ? img.copyResize(im, width: maxDim) : img.copyResize(im, height: maxDim);
    }
    final px = Int32List(im.width * im.height);
    var i = 0;
    for (final p in im) {
      px[i++] = (p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt();
    }
    final source = RGBLuminanceSource(im.width, im.height, px);
    for (final bitmap in [BinaryBitmap(HybridBinarizer(source)), BinaryBitmap(GlobalHistogramBinarizer(source))]) {
      try {
        return _text(QRCodeReader().decode(bitmap, hints: DecodeHints()..put(DecodeHintType.tryHarder)));
      } on ReaderException {
        // try the next combination
      }
    }
  }
  return null;
}

/// zxing guesses the text encoding and can get UTF-8 wrong, which garbles
/// Hindi (e.g. a shop name in a UPI QR). If the code holds a single run of
/// bytes that is valid UTF-8, use that; otherwise keep zxing's text.
String _text(Result r) {
  final segs = r.resultMetadata[ResultMetadataType.byteSegments];
  if (segs is! List || segs.length != 1) return r.text;
  final bytes = [for (final b in segs.single as List<int>) b & 0xFF];
  if (bytes.every((b) => b < 0x80)) return r.text;
  try {
    // zxing yields one character per byte, so equal lengths mean the bytes
    // were the whole text (no separate number or letter parts).
    return r.text.length == bytes.length ? utf8.decode(bytes) : r.text;
  } on FormatException {
    return r.text;
  }
}
