import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/doc_formats.dart';
import '../../core/ops/ocr.dart';
import '../../core/ops/small_ops.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

/// The photo reader. Tests swap in a fake.
final ocrEngineProvider = Provider<OcrEngine>((_) => MlKitOcr());

/// Photo of a printed page → editable Word. Known formats (such as the
/// PM Awas affidavit) come out in clean typed wording with a real table,
/// with the names and places filled from the photo; anything else comes
/// out as the text the reader found.
class PhotoWordScreen extends ConsumerStatefulWidget {
  const PhotoWordScreen({super.key});

  @override
  ConsumerState<PhotoWordScreen> createState() => _PhotoWordScreenState();
}

class _PhotoWordScreenState extends ConsumerState<PhotoWordScreen> with PendingFilesMixin {
  bool _busy = false;
  bool _read = false; // a photo was read, or a format was opened by hand
  bool _saved = false;
  final _text = TextEditingController();
  DocFormat? _format;
  bool _useFormat = true;
  bool _female = true;
  Uint8List? _nameLines; // that part of the photo, to check the names against
  final _fields = <String, TextEditingController>{};

  @override
  void dispose() {
    _text.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void onFiles(List<String> paths) => _readPhoto(paths.first);

  void _openFormat(DocFormat f, Map<String, String> values, {bool? female}) {
    for (final c in _fields.values) {
      c.dispose();
    }
    _fields
      ..clear()
      ..addAll({for (final field in f.fields) field.key: TextEditingController(text: values[field.key] ?? '')});
    _format = f;
    _useFormat = true;
    if (female != null) _female = female;
  }

  Future<void> _readPhoto(String path) async {
    final engine = ref.read(ocrEngineProvider);
    setState(() {
      _busy = true;
      _saved = false;
    });
    try {
      final work = await Directory.systemTemp.createTemp('fs_ocr');
      final page = await readUpright(engine, path, work);
      final text = linesToText(page.lines);
      final f = matchFormat(text);
      final names = f == null ? null : await readNameLines(engine, page, f.nameLines.$1, f.nameLines.$2, work);
      work.delete(recursive: true).ignore();
      if (!mounted) return;
      setState(() {
        _text.text = text;
        _read = true;
        _busy = false;
        _format = null;
        _nameLines = names?.image;
        if (f != null) {
          final v = f.extractAll([...?names?.texts, text]);
          final rel = v['relation'] ?? '';
          _openFormat(f, v, female: text.contains('करती') || rel == 'पत्नी' || rel == 'पुत्री' || rel == 'विधवा');
        }
      });
      HapticFeedback.lightImpact();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, context.tr('यह फ़ोटो पढ़ी नहीं जा सकी। दूसरी फ़ोटो लें।', 'Could not read this photo. Try another one.'));
    }
  }

  List<DocBlock> get _blocks =>
      _format != null && _useFormat ? _format!.build({for (final e in _fields.entries) e.key: e.value.text}, female: _female) : plainBlocks(_text.text);

  bool get _canSave => _format != null && _useFormat ? true : _text.text.trim().isNotEmpty;

  Future<void> _save() async {
    final name = _format != null && _useFormat ? 'शपथ पत्र ${_fields['name']?.text.trim() ?? ''}'.trim() : 'फ़ोटो से टेक्स्ट';
    final f = await Jobs.instance.save('$name.docx', buildRichDocx(_blocks));
    if (!mounted) return;
    setState(() => _saved = true);
    await showResult(context, [f], note: context.tr('Word में खोलकर एक बार जाँच लें।', 'Open it in Word and check it once.'));
  }

  void _reset() => setState(() {
    _read = false;
    _format = null;
    _nameLines = null;
    _text.clear();
    _saved = false;
  });

  @override
  Widget build(BuildContext context) {
    final engine = ref.watch(ocrEngineProvider);
    final step = _saved ? 3 : (_read ? 2 : (_busy ? 1 : 0));
    final Widget body;
    if (_busy) {
      body = BusyPanel(key: const ValueKey('busy'), label: context.tr('फ़ोटो पढ़ रहे हैं…', 'Reading the photo…'));
    } else if (!_read) {
      body = _choose(engine);
    } else {
      body = _result();
    }
    return ToolScaffold(
      title: context.tr('फ़ोटो से Word', 'Photo to Word'),
      step: step,
      actions: [if (_read) IconButton(tooltip: context.tr('नई फ़ोटो', 'New photo'), onPressed: _reset, icon: const Icon(Icons.restart_alt))],
      body: FadeSwitch(child: body),
      bottom: !_read
          ? null
          : ActionBar(
              secondary: _format != null && _useFormat
                  ? null
                  : OutlinedButton.icon(
                      onPressed: _text.text.trim().isEmpty ? null : () => copyText(context, _text.text),
                      icon: const Icon(Icons.copy),
                      label: Text(context.tr('कॉपी', 'Copy')),
                    ),
              primary: FilledButton.icon(
                onPressed: _canSave ? _save : null,
                icon: const Icon(Icons.description_outlined),
                label: Text(context.tr('Word बनाएँ', 'Make Word file')),
              ),
            ),
    );
  }

  Widget _choose(OcrEngine engine) {
    return ListView(
      key: const ValueKey('choose'),
      children: [
        if (engine.available)
          DropZone(
            kind: Pick.images,
            multiple: false,
            camera: true,
            icon: Icons.text_snippet_outlined,
            title: context.tr('छपे पेज की फ़ोटो चुनें', 'Choose a photo of a printed page'),
            hint: context.tr('हिंदी और अंग्रेज़ी पढ़ता है · साइन और मोहर छोड़ देता है', 'Reads Hindi and English · skips signatures and seals'),
            onFiles: onFiles,
          )
        else
          Padding(
            padding: const EdgeInsets.all(Space.l),
            child: Container(
              padding: const EdgeInsets.all(Space.l),
              decoration: BoxDecoration(color: context.fs.surface, borderRadius: Radii.lg),
              child: Row(
                children: [
                  const ToolIcon(Icons.phone_android_outlined, size: 44),
                  const SizedBox(width: Space.l),
                  Expanded(
                    child: Text(
                      context.tr(
                        'फ़ोटो से टेक्स्ट पढ़ना अभी Android फ़ोन ऐप में है। यहाँ नीचे वाला फ़ॉर्मेट खुद भरकर Word बना सकते हैं।',
                        'Reading text from photos is in the Android app for now. Here you can fill a format below and make the Word file.',
                      ),
                      style: context.text.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.s),
          child: Text(context.tr('या बिना फ़ोटो के फ़ॉर्मेट भरें', 'Or fill a format without a photo'), style: context.text.labelMedium),
        ),
        for (final f in docFormats)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.l),
            child: Material(
              color: context.fs.blueSoft,
              borderRadius: Radii.lg,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.gavel_outlined),
                title: Text(f.title.of(context)),
                subtitle: Text(context.tr('राजस्थान · Word में तैयार टेबल के साथ', 'Rajasthan · Word file with the table ready')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() {
                  _text.clear();
                  _read = true;
                  _openFormat(f, const {});
                }),
              ),
            ),
          ),
        const SizedBox(height: Space.xl),
      ],
    );
  }

  Widget _result() {
    final c = context.fs;
    final f = _format;
    final emptyRead = _text.text.trim().isEmpty && f == null;
    return ListView(
      key: const ValueKey('result'),
      padding: const EdgeInsets.all(Space.l),
      children: [
        if (f != null) ...[
          if (_text.text.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.all(Space.m),
              decoration: BoxDecoration(color: c.marigoldSoft, borderRadius: Radii.md),
              child: Row(
                children: [
                  Icon(Icons.verified_outlined, color: c.onMarigoldSoft),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: Text(
                      context.tr('पहचाना गया: ${f.title.hi}', 'Recognised: ${f.title.en}'),
                      style: context.text.titleSmall?.copyWith(color: c.onMarigoldSoft, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          if (_text.text.trim().isNotEmpty) ...[
            const SizedBox(height: Space.m),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: true, label: Text(context.tr('साफ़ फ़ॉर्मेट', 'Clean format'))),
                ButtonSegment(value: false, label: Text(context.tr('फ़ोटो का टेक्स्ट', 'Text from photo'))),
              ],
              selected: {_useFormat},
              onSelectionChanged: (s) => setState(() => _useFormat = s.first),
            ),
          ] else
            Text(f.title.of(context), style: context.text.titleMedium),
          const SizedBox(height: Space.m),
        ],
        if (emptyRead)
          EmptyState(
            icon: Icons.text_snippet_outlined,
            title: context.tr('कोई टेक्स्ट नहीं मिला', 'No text found'),
            body: context.tr('पेज की सीधी, साफ़ और पास से फ़ोटो लें, अच्छी रोशनी में।', 'Take a straight, sharp, close photo in good light.'),
            action: OutlinedButton(onPressed: _reset, child: Text(context.tr('दूसरी फ़ोटो', 'Another photo'))),
          )
        else if (f != null && _useFormat)
          ..._formatFields(f)
        else ...[
          Text(context.tr('जो पढ़ा गया, वह नीचे है। यहीं ठीक कर सकते हैं।', 'This is what was read. You can correct it here.'), style: context.text.bodySmall),
          const SizedBox(height: Space.s),
          TextField(
            controller: _text,
            minLines: 12,
            maxLines: null,
            onChanged: (_) => setState(() {}),
            style: context.text.bodyLarge,
            decoration: const InputDecoration(alignLabelWithHint: true),
          ),
        ],
      ],
    );
  }

  List<Widget> _formatFields(DocFormat f) => [
    Text(context.tr('लिंग', 'Applicant is'), style: context.text.labelMedium),
    const SizedBox(height: Space.xs),
    SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: true, label: Text(context.tr('महिला (करती हूँ)', 'Woman'))),
        ButtonSegment(value: false, label: Text(context.tr('पुरुष (करता हूँ)', 'Man'))),
      ],
      selected: {_female},
      onSelectionChanged: (s) => setState(() => _female = s.first),
    ),
    const SizedBox(height: Space.m),
    if (_nameLines != null) ...[
      Text(
        context.tr('नाम और जगह फ़ोटो से मिलाएँ। पढ़ने में मात्रा छूट सकती है।', 'Check names and places against the photo. A vowel sign can be missed.'),
        style: context.text.labelMedium,
      ),
      const SizedBox(height: Space.xs),
      ClipRRect(
        borderRadius: Radii.md,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Image.memory(_nameLines!, height: 96, semanticLabel: context.tr('फ़ोटो में नाम वाली लाइन', 'The line with the names in the photo')),
        ),
      ),
      const SizedBox(height: Space.l),
    ],
    for (final field in f.fields)
      Padding(
        padding: const EdgeInsets.only(bottom: Space.m),
        child: TextField(
          controller: _fields[field.key],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: field.label.of(context), hintText: field.hint.isEmpty ? null : field.hint),
        ),
      ),
    Text(
      context.tr(
        'बाकी पूरा मसौदा और 10 बिंदुओं की टेबल ऐप में पहले से टाइप है। खाली छोड़ा खाना Word में बिंदु (.....) बनकर आएगा।',
        'The rest of the wording and the 10-point table are already typed in the app. Empty boxes come out as dots (.....) in Word.',
      ),
      style: context.text.bodySmall,
    ),
  ];
}
