import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/i18n.dart';
import '../../core/ops/image_ops.dart';
import '../../core/presets.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

class PresetsScreen extends ConsumerWidget {
  const PresetsScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Preset? p]) async {
    final out = await showModalBottomSheet<Preset>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PresetForm(preset: p),
    );
    if (out != null) ref.read(presetsProvider.notifier).upsert(out);
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!context.mounted) return;
    try {
      final n = ref.read(presetsProvider.notifier).import(data?.text ?? '');
      showError(context, context.tr('$n प्रीसेट जोड़े', '$n presets added'));
    } catch (_) {
      showError(context, context.tr('क्लिपबोर्ड में प्रीसेट नहीं मिले', 'No presets found on the clipboard'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(presetsProvider);
    final kindLabel = {
      PresetKind.photo: context.tr('फ़ोटो', 'Photo'),
      PresetKind.sign: context.tr('साइन', 'Sign'),
      PresetKind.thumb: context.tr('अंगूठा', 'Thumb'),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('फ़ोटो-साइन प्रीसेट', 'Photo & sign presets')),
        actions: [
          PopupMenuButton<int>(
            onSelected: (v) {
              if (v == 0) {
                copyText(context, ref.read(presetsProvider.notifier).export());
              } else {
                _import(context, ref);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 0, child: Text(context.tr('अपने प्रीसेट कॉपी करें (शेयर के लिए)', 'Copy my presets (to share)'))),
              PopupMenuItem(value: 1, child: Text(context.tr('कॉपी किए प्रीसेट जोड़ें', 'Add presets from clipboard'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add),
        label: Text(context.tr('नया प्रीसेट', 'New preset')),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.all(Space.l),
                child: Text(
                  context.tr(
                    'पहले से दिए प्रीसेट सार्वजनिक गाइड से हैं और हर विज्ञापन में बदल सकते हैं। हमेशा आधिकारिक सूचना से मिलाएँ।',
                    'Built-in presets come from public guides and can change with each notice. Always check the official notification.',
                  ),
                  style: context.text.bodySmall,
                ),
              ),
              for (final (i, p) in all.indexed)
                EnterFade(
                  key: ValueKey(p.id),
                  delay: Duration(milliseconds: 15 * i),
                  child: ListTile(
                    leading: ToolIcon(switch (p.kind) {
                      PresetKind.photo => Icons.portrait_outlined,
                      PresetKind.sign => Icons.draw_outlined,
                      PresetKind.thumb => Icons.fingerprint,
                    }),
                    title: Text(p.name),
                    subtitle: Text('${kindLabel[p.kind]} · ${p.summary}${p.builtIn ? context.tr(' · पहले से', ' · built in') : ''}'),
                    trailing: p.builtIn
                        ? IconButton(
                            tooltip: context.tr('कॉपी करके बदलें', 'Copy and edit'),
                            icon: const Icon(Icons.copy_outlined),
                            onPressed: () => _edit(context, ref, p),
                          )
                        : IconButton(
                            tooltip: context.tr('हटाएँ', 'Delete'),
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => ref.read(presetsProvider.notifier).remove(p.id),
                          ),
                    onTap: () => _edit(context, ref, p),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetForm extends StatefulWidget {
  const _PresetForm({this.preset});
  final Preset? preset;

  @override
  State<_PresetForm> createState() => _PresetFormState();
}

class _PresetFormState extends State<_PresetForm> {
  late final p = widget.preset;
  late final _name = TextEditingController(text: p == null ? '' : (p!.builtIn ? '${p!.name} (मेरा)' : p!.name));
  late final _min = TextEditingController(text: p?.minKb?.toString() ?? '');
  late final _max = TextEditingController(text: p?.maxKb?.toString() ?? '');
  late final _w = TextEditingController(text: p?.width?.toString() ?? '');
  late final _h = TextEditingController(text: p?.height?.toString() ?? '');
  late PresetKind _kind = p?.kind ?? PresetKind.photo;
  late OutFormat _format = p?.format ?? OutFormat.jpg;
  late bool _strip = p?.strip ?? false;
  bool _cm = false;

  @override
  void dispose() {
    for (final c in [_name, _min, _max, _w, _h]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _px(String s) {
    final v = double.tryParse(s.trim());
    if (v == null) return null;
    return _cm ? (v / 2.54 * 300).round() : v.round();
  }

  @override
  Widget build(BuildContext context) {
    final min = int.tryParse(_min.text), max = int.tryParse(_max.text);
    final bad = min != null && max != null && min >= max;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr('प्रीसेट', 'Preset'), style: context.text.titleLarge),
              const SizedBox(height: Space.l),
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: context.tr('नाम (जैसे: पटवारी भर्ती फ़ोटो)', 'Name (e.g. Patwari exam photo)')),
              ),
              const SizedBox(height: Space.l),
              SegmentedButton<PresetKind>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: PresetKind.photo, label: Text(context.tr('फ़ोटो', 'Photo'))),
                  ButtonSegment(value: PresetKind.sign, label: Text(context.tr('साइन', 'Sign'))),
                  ButtonSegment(value: PresetKind.thumb, label: Text(context.tr('अंगूठा', 'Thumb'))),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: Space.l),
              Row(
                children: [
                  Expanded(
                    child: NumberField(label: context.tr('कम से कम', 'Minimum'), controller: _min, suffix: 'KB', onChanged: (_) => setState(() {})),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: NumberField(label: context.tr('ज़्यादा से ज़्यादा', 'Maximum'), controller: _max, suffix: 'KB', onChanged: (_) => setState(() {})),
                  ),
                ],
              ),
              if (bad)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(context.tr('कम से कम, ज़्यादा से छोटा होना चाहिए', 'Minimum must be below maximum'), style: TextStyle(color: context.fs.danger)),
                ),
              const SizedBox(height: Space.l),
              Row(
                children: [
                  Expanded(
                    child: NumberField(label: context.tr('चौड़ाई', 'Width'), controller: _w, suffix: _cm ? 'cm' : 'px', decimal: _cm),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: NumberField(label: context.tr('ऊँचाई', 'Height'), controller: _h, suffix: _cm ? 'cm' : 'px', decimal: _cm),
                  ),
                  const SizedBox(width: Space.m),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('px')),
                      ButtonSegment(value: true, label: Text('cm')),
                    ],
                    selected: {_cm},
                    onSelectionChanged: (s) => setState(() => _cm = s.first),
                  ),
                ],
              ),
              if (_cm)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(context.tr('cm को 300 DPI पर px में बदला जाता है', 'cm is converted to px at 300 DPI'), style: context.text.bodySmall),
                ),
              const SizedBox(height: Space.l),
              SegmentedButton<OutFormat>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: OutFormat.jpg, label: Text('JPG')),
                  ButtonSegment(value: OutFormat.png, label: Text('PNG')),
                ],
                selected: {_format},
                onSelectionChanged: (s) => setState(() => _format = s.first),
              ),
              if (_kind == PresetKind.photo)
                SwitchRow(title: context.tr('नाम और तारीख नीचे', 'Name and date below'), value: _strip, onChanged: (v) => setState(() => _strip = v)),
              const SizedBox(height: Space.l),
              FilledButton(
                onPressed: _name.text.trim().isEmpty && false || bad
                    ? null
                    : () {
                        final w = _px(_w.text), h = _px(_h.text);
                        Navigator.pop(
                          context,
                          Preset(
                            id: p == null || p!.builtIn ? 'p${DateTime.now().microsecondsSinceEpoch}' : p!.id,
                            name: _name.text.trim().isEmpty ? context.tr('मेरा प्रीसेट', 'My preset') : _name.text.trim(),
                            kind: _kind,
                            minKb: min,
                            maxKb: max,
                            width: w != null && h != null ? w : null,
                            height: w != null && h != null ? h : null,
                            format: _format,
                            strip: _kind == PresetKind.photo && _strip,
                          ),
                        );
                      },
                child: Text(context.tr('सेव करें', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
