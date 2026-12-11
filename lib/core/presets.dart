import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ops/image_ops.dart';
import 'settings.dart';

enum PresetKind { photo, sign, thumb }

class Preset {
  const Preset({
    required this.id,
    required this.name,
    required this.kind,
    this.minKb,
    this.maxKb,
    this.width,
    this.height,
    this.format = OutFormat.jpg,
    this.strip = false,
    this.builtIn = false,
  });

  final String id;
  final String name;
  final PresetKind kind;
  final int? minKb, maxKb;
  final int? width, height;
  final OutFormat format;

  /// Adds name and date below the photo.
  final bool strip;
  final bool builtIn;

  double? get aspect => (width != null && height != null) ? width! / height! : null;

  String get summary {
    final parts = <String>[];
    if (minKb != null && maxKb != null) {
      parts.add('$minKb–$maxKb KB');
    } else if (maxKb != null) {
      parts.add('≤ $maxKb KB');
    }
    if (width != null && height != null) parts.add('$width × $height px');
    parts.add(format.name.toUpperCase());
    return parts.join(' · ');
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'minKb': minKb,
    'maxKb': maxKb,
    'width': width,
    'height': height,
    'format': format.name,
    'strip': strip,
  };

  factory Preset.fromJson(Map<String, Object?> j) => Preset(
    id: j['id'] as String,
    name: j['name'] as String,
    kind: PresetKind.values.byName(j['kind'] as String? ?? 'photo'),
    minKb: j['minKb'] as int?,
    maxKb: j['maxKb'] as int?,
    width: j['width'] as int?,
    height: j['height'] as int?,
    format: OutFormat.values.byName(j['format'] as String? ?? 'jpg'),
    strip: j['strip'] as bool? ?? false,
  );
}

/// Starter presets. Sizes come from public guides and vary by notice,
/// so the app labels them "check against the notification".
/// Pixel sizes are sensible defaults, not official values.
const builtInPresets = [
  Preset(id: 'sso-photo', name: 'SSO भर्ती फ़ोटो', kind: PresetKind.photo, minKb: 50, maxKb: 100, width: 350, height: 450, builtIn: true),
  Preset(id: 'sso-sign', name: 'SSO भर्ती साइन', kind: PresetKind.sign, minKb: 20, maxKb: 50, width: 350, height: 150, builtIn: true),
  Preset(id: 'photo-20-50', name: 'फ़ोटो 20–50 KB', kind: PresetKind.photo, minKb: 20, maxKb: 50, width: 240, height: 300, builtIn: true),
  Preset(id: 'sign-10-20', name: 'साइन 10–20 KB', kind: PresetKind.sign, minKb: 10, maxKb: 20, width: 280, height: 120, builtIn: true),
  Preset(id: 'thumb-20-50', name: 'अंगूठा 20–50 KB', kind: PresetKind.thumb, minKb: 20, maxKb: 50, width: 240, height: 240, builtIn: true),
  Preset(
    id: 'photo-name-date',
    name: 'फ़ोटो + नाम और तारीख',
    kind: PresetKind.photo,
    minKb: 20,
    maxKb: 50,
    width: 350,
    height: 450,
    strip: true,
    builtIn: true,
  ),
];

class PresetsNotifier extends Notifier<List<Preset>> {
  static const _key = 'customPresets';

  @override
  List<Preset> build() {
    final raw = ref.read(prefsProvider).getString(_key);
    final custom = <Preset>[];
    if (raw != null) {
      try {
        for (final j in jsonDecode(raw) as List) {
          custom.add(Preset.fromJson((j as Map).cast<String, Object?>()));
        }
      } catch (_) {
        // Ignore a damaged store rather than failing to start.
      }
    }
    return [...custom, ...builtInPresets];
  }

  List<Preset> get custom => state.where((p) => !p.builtIn).toList();

  void _save(List<Preset> custom) {
    ref.read(prefsProvider).setString(_key, jsonEncode(custom.map((p) => p.toJson()).toList()));
    state = [...custom, ...builtInPresets];
  }

  void upsert(Preset p) {
    final list = custom;
    final i = list.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      list[i] = p;
    } else {
      list.insert(0, p);
    }
    _save(list);
  }

  void remove(String id) => _save(custom..removeWhere((p) => p.id == id));

  /// Exports custom presets as JSON text to share with another shop.
  String export() => const JsonEncoder.withIndent('  ').convert(custom.map((p) => p.toJson()).toList());

  /// Imports presets from JSON text. Returns how many were added.
  int import(String text) {
    final list = custom;
    var n = 0;
    for (final j in jsonDecode(text) as List) {
      final p = Preset.fromJson((j as Map).cast<String, Object?>());
      final fresh = Preset(
        id: 'p${DateTime.now().microsecondsSinceEpoch}$n',
        name: p.name,
        kind: p.kind,
        minKb: p.minKb,
        maxKb: p.maxKb,
        width: p.width,
        height: p.height,
        format: p.format,
        strip: p.strip,
      );
      list.insert(0, fresh);
      n++;
    }
    _save(list);
    return n;
  }
}

final presetsProvider = NotifierProvider<PresetsNotifier, List<Preset>>(PresetsNotifier.new);
