import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One customer visit at the counter.
class Entry {
  const Entry({
    required this.id,
    required this.at,
    required this.name,
    this.mobile = '',
    required this.service,
    this.charge = 0,
    this.paid = true,
    this.note = '',
  });

  final String id;
  final DateTime at;
  final String name;
  final String mobile;
  final String service;
  final double charge;
  final bool paid;
  final String note;

  Entry copyWith({String? name, String? mobile, String? service, double? charge, bool? paid, String? note, DateTime? at}) => Entry(
    id: id,
    at: at ?? this.at,
    name: name ?? this.name,
    mobile: mobile ?? this.mobile,
    service: service ?? this.service,
    charge: charge ?? this.charge,
    paid: paid ?? this.paid,
    note: note ?? this.note,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toIso8601String(),
    'name': name,
    'mobile': mobile,
    'service': service,
    'charge': charge,
    'paid': paid,
    'note': note,
  };

  factory Entry.fromJson(Map<String, Object?> j) => Entry(
    id: j['id'] as String,
    at: DateTime.parse(j['at'] as String),
    name: j['name'] as String? ?? '',
    mobile: j['mobile'] as String? ?? '',
    service: j['service'] as String? ?? '',
    charge: (j['charge'] as num?)?.toDouble() ?? 0,
    paid: j['paid'] as bool? ?? true,
    note: j['note'] as String? ?? '',
  );
}

const defaultServices = [
  'जन आधार',
  'आधार अपडेट',
  'जाति प्रमाण पत्र',
  'मूल निवास',
  'आय प्रमाण पत्र',
  'भर्ती फ़ॉर्म',
  'छात्रवृत्ति',
  'पेंशन',
  'बिल भुगतान',
  'प्रिंट / फ़ोटोकॉपी',
  'अन्य',
];

/// The register lives in one JSON file in the app's private folder.
/// It is never sent anywhere.
class RegisterNotifier extends AsyncNotifier<List<Entry>> {
  File? _file;

  Future<File> _f() async => _file ??= File(p.join((await getApplicationSupportDirectory()).path, 'register.json'));

  @override
  Future<List<Entry>> build() async {
    final f = await _f();
    if (!await f.exists()) return [];
    try {
      final list = (jsonDecode(await f.readAsString()) as List).map((j) => Entry.fromJson((j as Map).cast())).toList();
      list.sort((a, b) => b.at.compareTo(a.at));
      return list;
    } catch (_) {
      // Keep the damaged file aside instead of overwriting it.
      await f.rename('${f.path}.damaged-${DateTime.now().millisecondsSinceEpoch}');
      return [];
    }
  }

  Future<void> _write(List<Entry> list) async {
    list.sort((a, b) => b.at.compareTo(a.at));
    state = AsyncData(list);
    final f = await _f();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(list.map((e) => e.toJson()).toList()), flush: true);
    await tmp.rename(f.path);
  }

  Future<void> upsert(Entry e) async {
    final list = [...(state.value ?? <Entry>[])];
    final i = list.indexWhere((x) => x.id == e.id);
    if (i >= 0) {
      list[i] = e;
    } else {
      list.add(e);
    }
    await _write(list);
  }

  Future<void> remove(String id) async => _write([...(state.value ?? <Entry>[])]..removeWhere((e) => e.id == id));
}

final registerProvider = AsyncNotifierProvider<RegisterNotifier, List<Entry>>(RegisterNotifier.new);
