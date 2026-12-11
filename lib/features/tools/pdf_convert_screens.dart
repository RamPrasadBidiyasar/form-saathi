import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/pdf_ops.dart';
import '../../core/ops/small_ops.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/password.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

String _clean(String path) => p.basenameWithoutExtension(path).replaceFirst(RegExp(r'^\d+_'), '');

/// Shared frame: pick one PDF, show a file card and options, run.
class _OnePdfFrame extends StatelessWidget {
  const _OnePdfFrame({
    required this.title,
    required this.path,
    required this.onPick,
    required this.options,
    required this.busy,
    required this.progress,
    required this.onCancel,
    required this.action,
    required this.saved,
    this.onClear,
  });

  final String title;
  final String? path;
  final ValueChanged<List<String>> onPick;
  final Widget options;
  final bool busy;
  final double? progress;
  final VoidCallback? onCancel;
  final Widget action;
  final bool saved;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final step = path == null ? 0 : (saved ? 3 : 1);
    Widget body;
    if (busy) {
      body = BusyPanel(key: const ValueKey('busy'), label: context.tr('काम चल रहा है…', 'Working…'), progress: progress, onCancel: onCancel);
    } else if (path == null) {
      body = ListView(
        key: const ValueKey('pick'),
        children: [DropZone(kind: Pick.pdfs, multiple: false, onFiles: onPick)],
      );
    } else {
      body = ListView(
        key: const ValueKey('opts'),
        padding: const EdgeInsets.all(Space.l),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const ToolIcon(Icons.picture_as_pdf_outlined),
            title: Text(_clean(path!), overflow: TextOverflow.ellipsis),
            subtitle: Text(formatBytes(File(path!).lengthSync())),
            trailing: TextButton(onPressed: onClear, child: Text(context.tr('बदलें', 'Change'))),
          ),
          const SizedBox(height: Space.l),
          options,
        ],
      );
    }
    return ToolScaffold(
      title: title,
      step: step,
      body: FadeSwitch(child: body),
      bottom: path == null || busy ? null : ActionBar(primary: action),
    );
  }
}

// ------------------------------------------------------------ PDF → JPG

class PdfToImagesScreen extends ConsumerStatefulWidget {
  const PdfToImagesScreen({super.key});

  @override
  ConsumerState<PdfToImagesScreen> createState() => _PdfToImagesScreenState();
}

class _PdfToImagesScreenState extends ConsumerState<PdfToImagesScreen> with PendingFilesMixin {
  String? _path;
  double _dpi = 150;
  double? _progress;
  bool _busy = false;
  bool _saved = false;
  CancelToken? _cancel;

  @override
  void onFiles(List<String> paths) => _set(paths.first);

  Future<void> _set(String raw) async {
    final path = await openablePdf(context, raw);
    if (path != null && mounted) setState(() => _path = path);
  }

  Future<void> _run() async {
    final token = _cancel = CancelToken();
    setState(() {
      _busy = true;
      _progress = 0;
    });
    try {
      final images = await pdfToImages(
        _path!,
        dpi: _dpi,
        cancel: token,
        onProgress: (d, t) {
          if (mounted) setState(() => _progress = d / t);
        },
      );
      final base = _clean(_path!);
      final files = [for (final (i, b) in images.indexed) await Jobs.instance.save('${base}_page${i + 1}.jpg', b)];
      if (!mounted) return;
      setState(() {
        _busy = false;
        _saved = true;
      });
      await showResult(context, files);
    } on Cancelled {
      if (mounted) setState(() => _busy = false);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, context.tr('बदल नहीं पाए', 'Could not convert'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _OnePdfFrame(
      title: context.tr('PDF से JPG', 'PDF to JPG'),
      path: _path,
      onPick: onFiles,
      busy: _busy,
      progress: _progress,
      saved: _saved,
      onCancel: () => _cancel?.cancel(),
      onClear: () => setState(() => _path = null),
      options: Section(
        label: context.tr('क्वालिटी', 'Quality'),
        help: context.tr('फ़ॉर्म पर अपलोड के लिए 150 काफ़ी है। प्रिंट के लिए 300।', '150 is enough for uploads. 300 for printing.'),
        child: Wrap(
          spacing: Space.s,
          children: [
            for (final d in [100.0, 150.0, 200.0, 300.0])
              ChoiceChip(label: Text('${d.round()} dpi'), selected: _dpi == d, onSelected: (_) => setState(() => _dpi = d)),
          ],
        ),
      ),
      action: FilledButton.icon(onPressed: _run, icon: const Icon(Icons.image_outlined), label: Text(context.tr('JPG बनाएँ', 'Make JPGs'))),
    );
  }
}

// ------------------------------------------------------------ unlock

class UnlockPdfScreen extends ConsumerStatefulWidget {
  const UnlockPdfScreen({super.key});

  @override
  ConsumerState<UnlockPdfScreen> createState() => _UnlockPdfScreenState();
}

class _UnlockPdfScreenState extends ConsumerState<UnlockPdfScreen> with PendingFilesMixin {
  String? _path;
  bool? _locked;
  final _pw = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _saved = false;

  @override
  void onFiles(List<String> paths) => _set(paths.first);

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _set(String path) async {
    setState(() {
      _path = path;
      _locked = null;
      _error = null;
    });
    final locked = await needsPassword(path);
    if (mounted) setState(() => _locked = locked);
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await unlockPdf(_path!, _pw.text);
      final f = await Jobs.instance.save('${_clean(_path!)}_unlocked.pdf', bytes);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _saved = true;
      });
      await showResult(context, [f]);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = context.tr('पासवर्ड सही नहीं है', 'Wrong password');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _OnePdfFrame(
      title: context.tr('PDF का पासवर्ड हटाएँ', 'Remove PDF password'),
      path: _path,
      onPick: onFiles,
      busy: _busy,
      progress: null,
      saved: _saved,
      onCancel: null,
      onClear: () => setState(() => _path = null),
      options: FadeSwitch(
        child: switch (_locked) {
          null => const LinearProgressIndicator(key: ValueKey('check')),
          false => Text(
            key: const ValueKey('open'),
            context.tr('इस PDF पर पासवर्ड नहीं है। इसे सीधे इस्तेमाल करें।', 'This PDF has no password. Use it as it is.'),
            style: context.text.bodyLarge,
          ),
          true => Column(
            key: const ValueKey('locked'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _pw,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: context.tr('पासवर्ड', 'Password'), errorText: _error),
                onSubmitted: (_) => _run(),
              ),
              const SizedBox(height: Space.s),
              Text(aadhaarHint(context), style: context.text.bodySmall),
              const SizedBox(height: Space.m),
              Text(
                context.tr(
                  'सिर्फ़ उन्हीं फ़ाइलों के लिए जिनका पासवर्ड ग्राहक जानता है। पासवर्ड का अंदाज़ा नहीं लगाया जाता।',
                  'Only for files whose password the customer knows. The app never guesses passwords.',
                ),
                style: context.text.bodySmall,
              ),
            ],
          ),
        },
      ),
      action: FilledButton.icon(
        onPressed: _locked == true ? _run : null,
        icon: const Icon(Icons.lock_open_outlined),
        label: Text(context.tr('पासवर्ड हटाकर सेव करें', 'Save without password')),
      ),
    );
  }
}

// ------------------------------------------------------------ PDF → Word

class PdfToWordScreen extends ConsumerStatefulWidget {
  const PdfToWordScreen({super.key});

  @override
  ConsumerState<PdfToWordScreen> createState() => _PdfToWordScreenState();
}

class _PdfToWordScreenState extends ConsumerState<PdfToWordScreen> with PendingFilesMixin {
  String? _path;
  List<String>? _text;
  bool _busy = false;
  bool _saved = false;

  @override
  void onFiles(List<String> paths) => _set(paths.first);

  Future<void> _set(String raw) async {
    final path = await openablePdf(context, raw);
    if (path == null || !mounted) return;
    setState(() {
      _path = path;
      _busy = true;
    });
    try {
      final t = await extractText(path);
      if (mounted) {
        setState(() {
          _text = t;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _empty => _text != null && _text!.every((t) => t.trim().isEmpty);

  Future<void> _save() async {
    final f = await Jobs.instance.save('${_clean(_path!)}.docx', buildDocx(_text!));
    if (!mounted) return;
    setState(() => _saved = true);
    await showResult(context, [f]);
  }

  @override
  Widget build(BuildContext context) {
    final all = _text?.join('\n\n') ?? '';
    return _OnePdfFrame(
      title: context.tr('PDF से Word', 'PDF to Word'),
      path: _path,
      onPick: onFiles,
      busy: _busy,
      progress: null,
      saved: _saved,
      onCancel: null,
      onClear: () => setState(() {
        _path = null;
        _text = null;
      }),
      options: _text == null
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_empty)
                  Text(
                    context.tr('इस PDF में टेक्स्ट नहीं मिला। यह शायद स्कैन की हुई फ़ोटो है।', 'No text found. This PDF is probably a scanned image.'),
                    style: context.text.bodyLarge,
                  )
                else ...[
                  Text(
                    context.tr('${_text!.length} पेज · ${all.length} अक्षर', '${_text!.length} pages · ${all.length} characters'),
                    style: context.text.labelMedium,
                  ),
                  const SizedBox(height: Space.s),
                  Container(
                    height: 280,
                    padding: const EdgeInsets.all(Space.m),
                    decoration: BoxDecoration(color: context.fs.surface, borderRadius: Radii.md),
                    child: SingleChildScrollView(child: SelectableText(all.length > 6000 ? '${all.substring(0, 6000)}…' : all)),
                  ),
                  const SizedBox(height: Space.s),
                  Text(
                    context.tr(
                      'सिर्फ़ टेक्स्ट आता है; टेबल और डिज़ाइन नहीं रहता। Word में खोलकर ठीक करें।',
                      'Only the text comes across; tables and layout do not. Tidy it up in Word.',
                    ),
                    style: context.text.bodySmall,
                  ),
                  TextButton.icon(
                    onPressed: () => copyText(context, all),
                    icon: const Icon(Icons.copy),
                    label: Text(context.tr('टेक्स्ट कॉपी करें', 'Copy text')),
                  ),
                ],
              ],
            ),
      action: FilledButton.icon(
        onPressed: _text == null || _empty ? null : _save,
        icon: const Icon(Icons.description_outlined),
        label: Text(context.tr('Word (.docx) सेव करें', 'Save Word (.docx)')),
      ),
    );
  }
}
