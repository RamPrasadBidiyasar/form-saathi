import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'files.dart';

/// Files sent to the app from other apps on Android: "Share → Form Saathi"
/// from WhatsApp, Gallery or Files, and "Open with → Form Saathi".
/// The Android side copies each shared file into the app's cache and hands
/// over the paths; here they are moved into the app's own input folder.
class ShareIntake {
  ShareIntake._();

  static const _channel = MethodChannel('form_saathi/share');
  static final _incoming = StreamController<List<String>>.broadcast();
  static bool _listening = false;

  /// Only Android shares files into the app; tests switch it on.
  @visibleForTesting
  static bool enabled = Platform.isAndroid;

  /// Files shared while the app is already running.
  static Stream<List<String>> get incoming {
    if (!_listening && enabled) {
      _listening = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'shared') {
          final staged = await _stage((call.arguments as List).cast<String>());
          if (staged.isNotEmpty) _incoming.add(staged);
        }
      });
    }
    return _incoming.stream;
  }

  /// Files the app was opened with. Empty when it was opened normally.
  static Future<List<String>> initial() async {
    if (!enabled) return const [];
    try {
      final raw = await _channel.invokeListMethod<String>('initial');
      return await _stage(raw ?? const []);
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  static Future<List<String>> _stage(List<String> paths) async {
    final out = <String>[];
    for (final path in paths) {
      final f = File(path);
      if (!await f.exists()) continue;
      // Drop the cache's number prefix; stage() adds its own.
      final name = p.basename(path).replaceFirst(RegExp(r'^\d+_'), '');
      out.add(await Jobs.instance.stage(name, await f.readAsBytes()));
      await f.delete().catchError((_) => f);
    }
    return out;
  }
}
