import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import 'files.dart';

/// A tiny web server on the shop Wi-Fi. The phone scans a QR, opens the
/// page in its browser and uploads files straight to this device.
/// Only someone with the random link can upload; it stops when closed.
class TransferServer {
  TransferServer({required this.onFile});
  final void Function(File) onFile;

  HttpServer? _server;

  /// Files this device offers; the other device downloads them from the page.
  final List<File> shared = [];
  final String token = List.generate(10, (_) => 'abcdefghjkmnpqrstuvwxyz23456789'[Random.secure().nextInt(31)]).join();

  bool get running => _server != null;

  /// Starts the server and returns one link per usable network address
  /// (for example Wi-Fi and this phone's own hotspot). Empty if offline.
  Future<List<String>> start() async {
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _server!.listen(_handle, onError: (_) {});
    return [for (final ip in await lanAddresses()) 'http://$ip:${_server!.port}/$token'];
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  /// Private IPv4 addresses, most likely first. Covers a shared Wi-Fi
  /// router (192.168.x, 10.x) and phone hotspots (Android 192.168.x /
  /// 10.x, iPhone 172.20.10.x).
  static Future<List<String>> lanAddresses() async {
    final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final private = <String>[], other = <String>[];
    for (final i in ifaces) {
      for (final a in i.addresses) {
        if (a.isLoopback || a.isLinkLocal) continue;
        final s = a.address;
        if (s.startsWith('192.168.') || s.startsWith('10.') || RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(s)) {
          private.add(s);
        } else {
          other.add(s);
        }
      }
    }
    private.sort((x, y) => (y.startsWith('192.168.') ? 1 : 0) - (x.startsWith('192.168.') ? 1 : 0));
    return [...private, ...other];
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path;
    try {
      if (path == '/$token' && req.method == 'GET') {
        _html(req, _page());
      } else if (path.startsWith('/$token/d/') && req.method == 'GET') {
        final i = int.tryParse(path.substring('/$token/d/'.length)) ?? -1;
        if (i < 0 || i >= shared.length || !await shared[i].exists()) {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }
        final f = shared[i];
        req.response.headers
          ..contentType = ContentType.parse(lookupMimeType(f.path) ?? 'application/octet-stream')
          ..set('Content-Disposition', contentDisposition(p.basename(f.path)))
          ..contentLength = await f.length();
        await req.response.addStream(f.openRead());
        await req.response.close();
      } else if (path == '/$token' && req.method == 'POST') {
        final n = await _receive(req);
        _html(req, _page(received: n));
      } else {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      }
    } catch (_) {
      req.response.statusCode = HttpStatus.badRequest;
      await req.response.close();
    }
  }

  Future<int> _receive(HttpRequest req) async {
    final type = req.headers.contentType;
    final boundary = type?.parameters['boundary'];
    if (type?.mimeType != 'multipart/form-data' || boundary == null) return 0;
    await Jobs.instance.received.create(recursive: true);
    var count = 0;
    await for (final part in req.cast<List<int>>().transform(MimeMultipartTransformer(boundary))) {
      final disp = part.headers['content-disposition'] ?? '';
      final m = RegExp(r'filename="([^"]*)"').firstMatch(disp);
      if (m == null || m[1]!.isEmpty) {
        await part.drain<void>();
        continue;
      }
      final name = p.basename(m[1]!).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      var f = File(p.join(Jobs.instance.received.path, name));
      var i = 2;
      while (await f.exists()) {
        f = File(p.join(Jobs.instance.received.path, '${p.basenameWithoutExtension(name)} ($i)${p.extension(name)}'));
        i++;
      }
      final sink = f.openWrite();
      await sink.addStream(part);
      await sink.close();
      count++;
      onFile(f);
    }
    return count;
  }

  void _html(HttpRequest req, String body) {
    req.response
      ..headers.contentType = ContentType.html
      ..headers.set('Cache-Control', 'no-store')
      ..write(body);
    req.response.close();
  }

  String _page({int? received}) {
    const esc = HtmlEscape();
    final list = shared.isEmpty
        ? ''
        : '<h2>${esc.convert('इस डिवाइस से लें · Download from this device')}</h2><ul>'
              '${[for (final (i, f) in shared.indexed) '<li><a href="/$token/d/$i">${esc.convert(p.basename(f.path))}</a></li>'].join()}</ul>';
    final done = received == null ? '' : '<p class="ok">${esc.convert('$received फ़ाइल मिल गई · $received file(s) received')}</p>';
    return '''<!doctype html><html lang="hi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Form Saathi</title><style>
body{margin:0;font:17px/1.5 system-ui,sans-serif;color:#15171c;background:#fff}
main{max-width:520px;margin:0 auto;padding:28px 18px}
h1{font-size:28px;margin:0 0 6px}h2{font-size:19px;margin:28px 0 8px}
ul{list-style:none;padding:0;margin:0}li{border-bottom:1px solid #dde2ea}li a{display:block;padding:14px 4px;color:#1b3c8c;font-weight:600;text-decoration:none;word-break:break-all}p{margin:0 0 16px;color:#5b6270}
label{display:block;border:2px dashed #dde2ea;border-radius:16px;padding:36px 16px;text-align:center;background:#f4f6fa;font-weight:600;color:#1b3c8c}
input[type=file]{margin-top:12px;max-width:100%}
button{width:100%;margin-top:16px;padding:15px;border:0;border-radius:12px;background:#1b3c8c;color:#fff;font-size:17px;font-weight:800}
.ok{background:#fff4cc;color:#5c4000;padding:10px 14px;border-radius:8px;font-weight:600}
</style></head><body><main>
<h1>फ़ॉर्म साथी</h1><p>फ़ाइलें भेजें या नीचे से डाउनलोड करें। सब कुछ इसी Wi-Fi या हॉटस्पॉट पर रहता है।<br>Send files, or download the ones below. Everything stays on this Wi-Fi or hotspot.</p>
$done
<form method="post" enctype="multipart/form-data">
<label>फ़ाइलें चुनें · Choose files<br><input type="file" name="f" multiple ></label>
<button type="submit">भेजें · Send</button></form>
$list
<p style="margin-top:24px;font-size:14px">${esc.convert('नई फ़ाइलें देखने के लिए पेज रीफ़्रेश करें · Refresh to see new files')}</p></main></body></html>''';
  }
}

/// Header value that keeps Hindi (non-ASCII) file names: an ASCII fallback
/// plus the RFC 6266 `filename*` form that browsers prefer.
String contentDisposition(String name) {
  final dot = name.lastIndexOf('.');
  final ext = dot > 0 ? name.substring(dot).replaceAll(RegExp(r'[^A-Za-z0-9.]'), '') : '';
  var ascii = (dot > 0 ? name.substring(0, dot) : name).replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '').trim();
  if (ascii.isEmpty) ascii = 'file';
  return "attachment; filename=\"$ascii$ext\"; filename*=UTF-8''${Uri.encodeComponent(name)}";
}
