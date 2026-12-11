import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:form_saathi/core/transfer_server.dart';

void main() {
  test('other device can download a shared file, and only with the token', () async {
    final dir = await Directory.systemTemp.createTemp('fs_xfer');
    final f = File('${dir.path}/रसीद.pdf')..writeAsBytesSync(List.generate(5000, (i) => i % 251));
    final server = TransferServer(onFile: (_) {});
    final urls = await server.start();
    addTearDown(() async {
      await server.stop();
      await dir.delete(recursive: true);
    });
    server.shared.add(f);
    final port = Uri.parse(urls.isNotEmpty ? urls.first : 'http://x:0').port;
    final base = urls.isNotEmpty ? 'http://127.0.0.1:$port/${server.token}' : null;
    if (base == null) return; // no network interface in this environment
    final client = HttpClient();
    addTearDown(client.close);

    Future<(int, List<int>, HttpHeaders)> get(String url) async {
      final res = await (await client.getUrl(Uri.parse(url))).close();
      final body = await res.fold<List<int>>([], (a, b) => a..addAll(b));
      return (res.statusCode, body, res.headers);
    }

    final page = await get(base);
    expect(page.$1, 200);
    expect(String.fromCharCodes(page.$2), contains('/d/0'));

    final dl = await get('$base/d/0');
    expect(dl.$1, 200);
    expect(dl.$2, f.readAsBytesSync());
    expect(dl.$3.value('content-disposition'), contains("filename*=UTF-8''${Uri.encodeComponent('रसीद.pdf')}"));

    expect((await get('http://127.0.0.1:$port/wrongtoken/d/0')).$1, 404);
    expect((await get('$base/d/9')).$1, 404);
  });

  test('content disposition keeps Hindi names and has an ASCII fallback', () {
    expect(contentDisposition('रसीद.pdf'), startsWith('attachment; filename="file.pdf"; filename*=UTF-8\'\'%E0'));
    expect(contentDisposition('form 2.pdf'), contains('filename="form 2.pdf"'));
  });
}
