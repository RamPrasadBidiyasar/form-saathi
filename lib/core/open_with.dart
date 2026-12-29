import 'dart:io';

import 'package:flutter/services.dart';
import 'package:mime/mime.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [path] in the app the system uses for that kind of file, such as
/// Word. Returns false when there is none.
Future<bool> openWithOtherApp(String path) async {
  try {
    if (Platform.isAndroid) {
      // Android needs a content:// link, which the native side makes.
      const channel = MethodChannel('form_saathi/share');
      return await channel.invokeMethod<bool>('open', {'path': path, 'type': lookupMimeType(path) ?? 'application/octet-stream'}) ?? false;
    }
    return await launchUrl(Uri.file(path));
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
