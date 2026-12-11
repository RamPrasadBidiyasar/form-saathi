import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ops/background.dart';
import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/image_ops.dart';
import '../../core/presets.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/editors.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

/// Photo, signature or thumb impression to the exact size a form asks for.
class PhotoSignScreen extends ConsumerStatefulWidget {
  const PhotoSignScreen({super.key});

  @override
  ConsumerState<PhotoSignScreen> createState() => _PhotoSignScreenState();
}

class _PhotoSignScreenState extends ConsumerState<PhotoSignScreen> with PendingFilesMixin {
  PresetKind _kind = PresetKind.photo;
  String _presetId = builtInPresets.first.id;
  String? _src;
  Size? _size;
  NRect _crop = NRect.full;
  int _turns = 0;
  bool _strip = false;
  bool _white = false;
  bool _clean = true;
  final _name = TextEditingController();
  final _date = TextEditingController(text: DateFormat('dd-MM-yyyy').format(DateTime.now()));

  PhotoResult? _result;
  bool _working = false;
  int _run = 0;
  Timer? _debounce;
  bool _saved = false;

  Preset get _preset {
    final all = ref.read(presetsProvider);
    return all.firstWhere((p) => p.id == _presetId, orElse: () => all.firstWhere((p) => p.kind == _kind));
  }

  /// Crop shape: the output shape, minus the name strip if there is one.
  double? get _aspect {
    final p = _preset;
    if (p.width == null || p.height == null) return null;
    if (!_strip) return p.width! / p.height!;
    final band = math.max(28, (p.height! * 0.17).round());
    return p.width! / (p.height! - band);
  }

  @override
  void onFiles(List<String> paths) => _load(paths.first);

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _date.dispose();
    super.dispose();
  }

  Future<void> _load(String path) async {
    setState(() => _working = true);
    try {
      final prepared = await prepareForEdit(path);
      final size = await imageSizeOf(prepared);
      if (!mounted) return;
      setState(() {
        _src = prepared;
        _size = size;
        _turns = 0;
        _crop = CropBox.initial(size, _aspect);
        _saved = false;
      });
      _schedule();
    } catch (_) {
      if (mounted) showError(context, context.tr('यह फ़ोटो नहीं खुली', 'Could not open this image'));
      setState(() => _working = false);
    }
  }

  void _applyPreset(String id) {
    setState(() {
      _presetId = id;
      _strip = _preset.strip || _strip && _kind == PresetKind.photo;
      if (_size != null) _crop = CropBox.initial(_size!, _aspect);
    });
    _schedule();
  }

  void _setKind(PresetKind k) {
    final first = ref.read(presetsProvider).firstWhere((p) => p.kind == k);
    setState(() {
      _kind = k;
      _presetId = first.id;
      _strip = first.strip;
      _clean = k != PresetKind.photo;
      if (_size != null) _crop = CropBox.initial(_size!, _aspect);
    });
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _process);
  }

  Future<void> _process() async {
    final src = _src;
    if (src == null) return;
    final run = ++_run;
    setState(() => _working = true);
    final p = _preset;
    final job = PhotoJob(
      bytes: await File(src).readAsBytes(),
      crop: _crop,
      quarterTurns: _turns,
      width: p.width,
      height: p.height,
      minKb: p.minKb,
      maxKb: p.maxKb,
      format: p.format,
      stripName: _strip ? _name.text : null,
      stripDate: _strip ? _date.text : null,
      cleanSignature: _kind == PresetKind.sign && _clean,
      whiteBackground: _kind == PresetKind.photo && _white,
    );
    try {
      final r = await runPhoto(job);
      if (!mounted || run != _run) return;
      setState(() {
        _result = r;
        _working = false;
        _saved = false;
      });
    } catch (e) {
      if (mounted && run == _run) setState(() => _working = false);
    }
  }

  Future<void> _save() async {
    final r = _result;
    if (r == null) return;
    final kind = switch (_kind) {
      PresetKind.photo => 'photo',
      PresetKind.sign => 'sign',
      PresetKind.thumb => 'thumb',
    };
    final ext = _preset.format == OutFormat.png ? 'png' : 'jpg';
    final f = await Jobs.instance.save('${kind}_${r.width}x${r.height}_${(r.bytes.length / 1024).round()}KB.$ext', r.bytes);
    if (!mounted) return;
    setState(() => _saved = true);
    await showResult(
      context,
      [f],
      note: r.padded
          ? context.tr(
              'फ़ाइल बहुत छोटी बन रही थी, इसलिए न्यूनतम साइज़ तक खाली डेटा जोड़ा गया। फ़ोटो पर असर नहीं।',
              'The file came out too small, so empty data was added to reach the minimum. The picture is unchanged.',
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final presets = ref.watch(presetsProvider).where((p) => p.kind == _kind).toList();
    if (!presets.any((p) => p.id == _presetId) && presets.isNotEmpty) _presetId = presets.first.id;
    final step = _src == null ? 0 : (_saved ? 3 : (_result == null ? 1 : 2));
    final wide = MediaQuery.sizeOf(context).width >= 760;

    final kindPicker = SegmentedButton<PresetKind>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: PresetKind.photo, label: Text(context.tr('फ़ोटो', 'Photo')), icon: const Icon(Icons.portrait_outlined)),
        ButtonSegment(value: PresetKind.sign, label: Text(context.tr('साइन', 'Sign')), icon: const Icon(Icons.draw_outlined)),
        ButtonSegment(value: PresetKind.thumb, label: Text(context.tr('अंगूठा', 'Thumb')), icon: const Icon(Icons.fingerprint)),
      ],
      selected: {_kind},
      onSelectionChanged: (s) => _setKind(s.first),
    );

    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(label: context.tr('क्या बनाना है', 'What to make'), child: kindPicker),
        Section(
          label: context.tr('प्रीसेट', 'Preset'),
          help: context.tr('साइज़ हर फ़ॉर्म में अलग होता है। भर्ती विज्ञापन से मिलाकर देखें।', 'Sizes differ by form. Check against the notification.'),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _presetId,
                  isExpanded: true,
                  items: [
                    for (final p in presets)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text('${p.name}  ·  ${p.summary}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => v == null ? null : _applyPreset(v),
                ),
              ),
              const SizedBox(width: Space.s),
              IconButton.outlined(
                tooltip: context.tr('प्रीसेट बदलें या जोड़ें', 'Edit or add presets'),
                onPressed: () => context.push('/settings/presets'),
                icon: const Icon(Icons.tune),
              ),
            ],
          ),
        ),
        if (_kind == PresetKind.photo) ...[
          SwitchRow(
            title: context.tr('फ़ोटो के नीचे नाम और तारीख', 'Name and date under photo'),
            value: _strip,
            onChanged: (v) {
              setState(() {
                _strip = v;
                if (_size != null) _crop = CropBox.initial(_size!, _aspect);
              });
              _schedule();
            },
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.medium),
            curve: Motion.curve,
            child: _strip
                ? Padding(
                    padding: const EdgeInsets.only(top: Space.s, bottom: Space.m),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _name,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(labelText: context.tr('नाम (अंग्रेज़ी में)', 'Name (in English)')),
                            onChanged: (_) => _schedule(),
                          ),
                        ),
                        const SizedBox(width: Space.s),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _date,
                            decoration: InputDecoration(labelText: context.tr('तारीख', 'Date')),
                            onChanged: (_) => _schedule(),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          SwitchRow(
            title: context.tr('बैकग्राउंड सफ़ेद करें', 'Make background white'),
            help: context.tr('सादी दीवार के सामने ली गई फ़ोटो पर अच्छा काम करता है', 'Works best on photos taken against a plain wall'),
            value: _white,
            onChanged: (v) {
              setState(() => _white = v);
              _schedule();
            },
          ),
        ],
        if (_kind == PresetKind.sign)
          SwitchRow(
            title: context.tr('साइन साफ़ करें', 'Clean the signature'),
            help: context.tr('कागज़ सफ़ेद, स्याही गहरी, खाली किनारे हटें', 'White paper, darker ink, empty edges trimmed'),
            value: _clean,
            onChanged: (v) {
              setState(() => _clean = v);
              _schedule();
            },
          ),
      ],
    );

    Widget editor() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CropBox(
          path: _src!,
          imageSize: _size!,
          rect: _crop,
          aspect: _aspect,
          height: wide ? 420 : 320,
          onChanged: (r) {
            setState(() => _crop = r);
            _schedule();
          },
        ),
        const SizedBox(height: Space.s),
        Wrap(
          spacing: Space.s,
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () async {
                // Rotating changes the image shape; reload the rotated copy.
                final bytes = await File(_src!).readAsBytes();
                final rotated = await runPhoto(PhotoJob(bytes: bytes, quarterTurns: 1)).then((r) => r.bytes);
                final path = await Jobs.instance.stage('rot.jpg', rotated);
                await _load(path);
              },
              icon: const Icon(Icons.rotate_right),
              label: Text(context.tr('घुमाएँ', 'Rotate')),
            ),
            TextButton.icon(
              onPressed: () => setState(() {
                _src = null;
                _result = null;
              }),
              icon: const Icon(Icons.swap_horiz),
              label: Text(context.tr('दूसरी फ़ोटो', 'Other photo')),
            ),
          ],
        ),
      ],
    );

    Widget preview() {
      final r = _result;
      return Container(
        padding: const EdgeInsets.all(Space.l),
        decoration: BoxDecoration(color: context.fs.surface, borderRadius: Radii.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 112,
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(color: context.fs.rule),
                color: Colors.white,
              ),
              child: r == null
                  ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                  : FadeSwitch(
                      child: Image.memory(r.bytes, key: ValueKey(r.bytes.length), fit: BoxFit.contain, gaplessPlayback: true),
                    ),
            ),
            const SizedBox(width: Space.l),
            Expanded(
              child: r == null
                  ? Text(context.tr('बन रही है…', 'Preparing…'), style: context.text.bodySmall)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizeCard(bytes: r.bytes.length, minKb: _preset.minKb, maxKb: _preset.maxKb, fits: r.fits),
                        const SizedBox(height: Space.m),
                        Text('${r.width} × ${r.height} px', style: context.text.titleSmall),
                        Text(
                          [
                            _preset.format.name.toUpperCase(),
                            if (r.quality != null) context.tr('क्वालिटी ${r.quality}', 'quality ${r.quality}'),
                            if (_working) context.tr('अपडेट हो रहा है…', 'updating…'),
                          ].join(' · '),
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      );
    }

    final Widget body;
    if (_src == null || _size == null) {
      body = ListView(
        key: const ValueKey('pick'),
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, 0), child: kindPicker),
          DropZone(kind: Pick.images, multiple: false, camera: true, icon: Icons.add_a_photo_outlined, onFiles: (f) => _load(f.first)),
          if (_working) const Padding(padding: EdgeInsets.all(Space.l), child: LinearProgressIndicator()),
        ],
      );
    } else if (wide) {
      body = SingleChildScrollView(
        key: const ValueKey('edit'),
        padding: const EdgeInsets.all(Space.l),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                children: [
                  editor(),
                  const SizedBox(height: Space.l),
                  preview(),
                ],
              ),
            ),
            const SizedBox(width: Space.xl),
            Expanded(flex: 4, child: options),
          ],
        ),
      );
    } else {
      body = ListView(
        key: const ValueKey('edit'),
        padding: const EdgeInsets.all(Space.l),
        children: [
          editor(),
          const SizedBox(height: Space.l),
          preview(),
          const SizedBox(height: Space.xl),
          options,
        ],
      );
    }

    return ToolScaffold(
      title: context.tr('फ़ोटो और साइन', 'Photo & signature'),
      step: step,
      maxWidth: 1180,
      body: FadeSwitch(child: body),
      bottom: _src == null
          ? null
          : ActionBar(
              primary: FilledButton.icon(
                onPressed: _result == null || _working ? null : _save,
                icon: const Icon(Icons.check),
                label: Text(context.tr('सेव करें और शेयर करें', 'Save and share')),
              ),
            ),
    );
  }
}
