import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/ops/background.dart';
import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/image_ops.dart';
import '../../core/ops/pdf_ops.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

/// "Make this under 200 KB", for a PDF or a photo.
class CompressScreen extends ConsumerStatefulWidget {
  const CompressScreen({super.key});

  @override
  ConsumerState<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends ConsumerState<CompressScreen> with PendingFilesMixin {
  String? _path;
  Uint8List? _orig;
  int _targetKb = 200;
  final _custom = TextEditingController();
  bool _gray = false;
  OutFormat _format = OutFormat.jpg;
  int _scale = 100;

  Uint8List? _out;
  bool? _fits;
  String? _note;
  double? _progress;
  CancelToken? _cancel;
  bool _saved = false;
  Timer? _debounce;

  bool get _isPdf => _path != null && isPdfPath(_path!);

  @override
  void onFiles(List<String> paths) => _load(paths.first);

  @override
  void dispose() {
    _custom.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load(String path) async {
    final b = await File(path).readAsBytes();
    setState(() {
      _path = path;
      _orig = b;
      _out = null;
      _saved = false;
    });
    if (!_isPdf) _runImage();
  }

  void _scheduleImage() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _runImage);
  }

  Future<void> _runImage() async {
    final job = ConvertJob(bytes: _orig!, format: _format, maxKb: _targetKb, scalePercent: _scale);
    final r = await runConvert(job);
    if (!mounted) return;
    setState(() {
      _out = r.bytes;
      _fits = r.fits;
      _note = '${r.width} × ${r.height} px${r.quality != null ? ' · ${context.tr('क्वालिटी', 'quality')} ${r.quality}' : ''}';
      _saved = false;
    });
  }

  Future<void> _runPdf() async {
    final token = _cancel = CancelToken();
    setState(() => _progress = 0);
    try {
      final r = await compressPdf(
        _path!,
        _orig!,
        _targetKb,
        gray: _gray,
        cancel: token,
        onProgress: (d, t) {
          if (mounted) setState(() => _progress = d / t);
        },
      );
      if (!mounted) return;
      setState(() {
        _progress = null;
        _out = r.bytes;
        _fits = r.fits;
        _note = r.original
            ? context.tr('यह फ़ाइल पहले से ही छोटी है, बदलाव की ज़रूरत नहीं।', 'Already under the limit; nothing changed.')
            : context.tr('${r.dpi} dpi पर पेज दोबारा बने। टेक्स्ट अब चुना नहीं जा सकेगा।', 'Pages re-made at ${r.dpi} dpi. Text is no longer selectable.');
      });
    } on Cancelled {
      if (mounted) setState(() => _progress = null);
    } catch (_) {
      if (mounted) {
        setState(() => _progress = null);
        showError(
          context,
          context.tr('यह PDF नहीं खुली। पासवर्ड वाली हो तो पहले पासवर्ड हटाएँ।', 'Could not open this PDF. If it has a password, remove it first.'),
        );
      }
    }
  }

  Future<void> _save() async {
    final base = p.basenameWithoutExtension(_path!).replaceFirst(RegExp(r'^\d+_'), '');
    final ext = _isPdf ? 'pdf' : (_format == OutFormat.png ? 'png' : 'jpg');
    final f = await Jobs.instance.save('${base}_${(_out!.length / 1024).round()}KB.$ext', _out!);
    if (!mounted) return;
    setState(() => _saved = true);
    await showResult(context, [f]);
  }

  @override
  Widget build(BuildContext context) {
    final step = _path == null ? 0 : (_saved ? 3 : (_out == null ? 1 : 2));
    final targets = _isPdf ? [100, 200, 300, 500, 1024, 2048] : [20, 50, 100, 200, 500];

    Widget body;
    if (_progress != null) {
      body = BusyPanel(
        key: const ValueKey('busy'),
        label: context.tr('$_targetKb KB से कम करने की कोशिश…', 'Trying to get under $_targetKb KB…'),
        progress: _progress,
        onCancel: () => _cancel?.cancel(),
      );
    } else if (_path == null) {
      body = ListView(
        key: const ValueKey('pick'),
        children: [DropZone(kind: Pick.imagesOrPdfs, multiple: false, onFiles: onFiles)],
      );
    } else {
      body = ListView(
        key: const ValueKey('opts'),
        padding: const EdgeInsets.all(Space.l),
        children: [
          Container(
            padding: const EdgeInsets.all(Space.l),
            decoration: BoxDecoration(color: context.fs.surface, borderRadius: Radii.lg),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr('अभी', 'Now'), style: context.text.labelMedium),
                      Text(formatBytes(_orig!.length), style: context.text.headlineMedium),
                      Text(p.basename(_path!).replaceFirst(RegExp(r'^\d+_'), ''), style: context.text.bodySmall, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.l),
                  child: Icon(Icons.arrow_forward, color: context.fs.muted),
                ),
                Expanded(
                  child: FadeSwitch(
                    child: _out == null
                        ? Text(context.tr('सीमा चुनें', 'Pick a limit'), key: const ValueKey('none'), style: context.text.bodySmall)
                        : SizeCard(key: const ValueKey('out'), bytes: _out!.length, maxKb: _targetKb, fits: _fits, detail: _note),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          Section(
            label: context.tr('कितने से कम चाहिए', 'Get it under'),
            child: Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                for (final t in targets)
                  ChoiceChip(
                    label: Text(t >= 1024 ? '${t ~/ 1024} MB' : '$t KB'),
                    selected: _targetKb == t,
                    onSelected: (_) {
                      setState(() {
                        _targetKb = t;
                        _out = null;
                      });
                      if (!_isPdf) _scheduleImage();
                    },
                  ),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _custom,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: context.tr('अपना', 'Custom'), suffixText: 'KB'),
                    onChanged: (v) {
                      final n = int.tryParse(v);
                      if (n != null && n > 0) {
                        setState(() {
                          _targetKb = n;
                          _out = null;
                        });
                        if (!_isPdf) _scheduleImage();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          if (_isPdf)
            SwitchRow(
              title: context.tr('काला-सफ़ेद', 'Black and white'),
              help: context.tr('टेक्स्ट वाले दस्तावेज़ और छोटे बनते हैं', 'Text documents get much smaller'),
              value: _gray,
              onChanged: (v) => setState(() {
                _gray = v;
                _out = null;
              }),
            )
          else ...[
            Section(
              label: context.tr('फ़ॉर्मेट', 'Format'),
              child: SegmentedButton<OutFormat>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: OutFormat.jpg, label: Text('JPG')),
                  ButtonSegment(value: OutFormat.png, label: Text('PNG')),
                ],
                selected: {_format},
                onSelectionChanged: (s) {
                  setState(() => _format = s.first);
                  _scheduleImage();
                },
              ),
            ),
            Section(
              label: context.tr('पिक्सल साइज़: $_scale%', 'Pixel size: $_scale%'),
              child: Slider(
                value: _scale.toDouble(),
                min: 10,
                max: 100,
                divisions: 18,
                label: '$_scale%',
                onChanged: (v) => setState(() => _scale = v.round()),
                onChangeEnd: (_) => _scheduleImage(),
              ),
            ),
          ],
          TextButton.icon(
            onPressed: () => setState(() {
              _path = null;
              _out = null;
            }),
            icon: const Icon(Icons.swap_horiz),
            label: Text(context.tr('दूसरी फ़ाइल', 'Other file')),
          ),
        ],
      );
    }

    return ToolScaffold(
      title: context.tr('साइज़ कम करें', 'Reduce size'),
      step: step,
      body: FadeSwitch(child: body),
      bottom: _path == null || _progress != null
          ? null
          : ActionBar(
              secondary: _isPdf && _out != null ? OutlinedButton(onPressed: _runPdf, child: Text(context.tr('फिर से', 'Again'))) : null,
              primary: _out == null
                  ? FilledButton.icon(onPressed: _isPdf ? _runPdf : null, icon: const Icon(Icons.compress), label: Text(context.tr('छोटा करें', 'Reduce')))
                  : FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(context.tr('सेव करें', 'Save'))),
            ),
    );
  }
}
