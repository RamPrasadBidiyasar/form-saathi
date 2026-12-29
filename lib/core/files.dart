import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Every file the app works on is first copied into a dated job folder.
/// That gives each tool a real path (Android pickers often only give a
/// content URI), and lets the app clear customer files after a few days.
class Jobs {
  Jobs._(this.root);
  final Directory root;

  static Jobs? _instance;
  static Jobs get instance => _instance!;

  static Future<Jobs> init() async {
    final base = await getApplicationSupportDirectory();
    return initAt(Directory(p.join(base.path, 'jobs')));
  }

  /// Starts with an explicit folder (tests).
  static Future<Jobs> initAt(Directory root) async {
    await root.create(recursive: true);
    return _instance = Jobs._(root);
  }

  Directory get _today => Directory(p.join(root.path, DateFormat('yyyy-MM-dd').format(DateTime.now())));
  Directory get inputs => Directory(p.join(root.path, '_inputs'));
  Directory get outputs => _today;
  Directory get received => Directory(p.join(root.path, 'received'));

  /// Deletes job folders (and old inputs) older than [days]. 0 keeps everything.
  Future<int> cleanup(int days) async {
    if (days <= 0) return 0;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    var removed = 0;
    await for (final e in root.list(recursive: true)) {
      if (e is File && (await e.lastModified()).isBefore(cutoff)) {
        await e.delete();
        removed++;
      }
    }
    return removed;
  }

  /// Copies picked bytes into the inputs folder and returns the local path.
  Future<String> stage(String name, Uint8List bytes) async {
    await inputs.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final f = File(p.join(inputs.path, '${stamp}_${_safe(name)}'));
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  }

  /// Writes an output file and returns it. Names never collide.
  Future<File> save(String name, List<int> bytes) async {
    await outputs.create(recursive: true);
    name = _safe(name);
    var f = File(p.join(outputs.path, name));
    var i = 2;
    while (await f.exists()) {
      f = File(p.join(outputs.path, '${p.basenameWithoutExtension(name)} ($i)${p.extension(name)}'));
      i++;
    }
    return f.writeAsBytes(bytes, flush: true);
  }

  static String _safe(String n) => n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
}

enum Pick { images, pdfs, imagesOrPdfs, documents, readable, any }

const _imageExt = ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif', 'tif', 'tiff'];
const _pdfExt = ['pdf'];
// The old .doc is taken too, so the viewer can say what to do with it.
const _wordExt = ['docx', 'docm', 'doc'];

bool isImagePath(String path) => _imageExt.contains(p.extension(path).replaceFirst('.', '').toLowerCase());
bool isPdfPath(String path) => p.extension(path).toLowerCase() == '.pdf';

bool isWordPath(String path) => _wordExt.contains(p.extension(path).replaceFirst('.', '').toLowerCase());

bool acceptsPath(Pick kind, String path) => switch (kind) {
  Pick.images => isImagePath(path),
  Pick.pdfs => isPdfPath(path),
  Pick.imagesOrPdfs => isImagePath(path) || isPdfPath(path),
  Pick.documents => isPdfPath(path) || isWordPath(path),
  Pick.readable => isImagePath(path) || isPdfPath(path) || isWordPath(path),
  Pick.any => true,
};

/// Opens the system picker and returns staged local paths.
Future<List<String>> pickFiles(Pick kind, {bool multiple = true}) async {
  final ext = switch (kind) {
    Pick.images => _imageExt,
    Pick.pdfs => _pdfExt,
    Pick.imagesOrPdfs => [..._imageExt, ..._pdfExt],
    Pick.documents => [..._pdfExt, ..._wordExt],
    Pick.readable => [..._imageExt, ..._pdfExt, ..._wordExt],
    Pick.any => null,
  };
  final type = ext == null ? FileType.any : FileType.custom;
  final List<PlatformFile> picked;
  if (multiple) {
    picked = await FilePicker.pickFiles(type: type, allowedExtensions: ext);
  } else {
    final one = await FilePicker.pickFile(type: type, allowedExtensions: ext);
    picked = [?one];
  }
  final out = <String>[];
  for (final f in picked) {
    out.add(await Jobs.instance.stage(f.name, await f.xFile.readAsBytes()));
  }
  return out;
}

/// Takes a photo with the camera (Android). Returns null when cancelled.
Future<String?> takePhoto() async {
  final x = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 95);
  if (x == null) return null;
  return Jobs.instance.stage(x.name, await x.readAsBytes());
}

bool get hasCamera => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
bool get isDesktop => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.round()} KB';
  return '${(kb / 1024).toStringAsFixed(kb < 10240 ? 2 : 1)} MB';
}

/// Files handed from the home screen ("Choose a file, we'll suggest a tool")
/// to the tool the person picks. The tool takes them once, on open.
class PendingFiles extends Notifier<List<String>> {
  PendingFiles({this.initial = const []});
  final List<String> initial;

  @override
  List<String> build() => initial;
  void set(List<String> paths) => state = paths;
  List<String> take() {
    final v = state;
    state = const [];
    return v;
  }
}

final pendingFilesProvider = NotifierProvider<PendingFiles, List<String>>(PendingFiles.new);
