import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/ops/background.dart';
import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/image_ops.dart';
import '../../core/ops/pdf_ops.dart';
import '../../core/widgets/editors.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';
import 'id_card_screen.dart';

class _PhotoSize {
  const _PhotoSize(this.label, this.w, this.h);
  final String label;
  final double w, h;
}

const _sizes = [_PhotoSize('3.5 × 4.5 cm', 35, 45), _PhotoSize('2 × 2 inch', 50.8, 50.8), _PhotoSize('3 × 4 cm', 30, 40), _PhotoSize('2.5 × 3.5 cm', 25, 35)];

class PassportScreen extends ConsumerStatefulWidget {
  const PassportScreen({super.key});

  @override
  ConsumerState<PassportScreen> createState() => _PassportScreenState();
}

class _PassportScreenState extends ConsumerState<PassportScreen> with PendingFilesMixin {
  final _side = CardSide();
  _PhotoSize _size = _sizes.first;
  Paper _paper = Paper.a4;
  int? _count;
  bool _white = false;
  bool _busy = false;
  bool _saved = false;

  int get _capacity => passportCapacity(_paper, _size.w, _size.h);
  int get _n => (_count ?? _capacity).clamp(1, _capacity * 4);

  @override
  void onFiles(List<String> paths) async {
    final prepared = await prepareForEdit(paths.first);
    _side
      ..path = prepared
      ..size = await imageSizeOf(prepared);
    _side.crop = CropBox.initial(_side.size!, _size.w / _size.h);
    if (mounted) setState(() {});
  }

  Future<void> _run({required bool print}) async {
    setState(() => _busy = true);
    try {
      final w = (_size.w / 25.4 * 300).round(), h = (_size.h / 25.4 * 300).round();
      final job = PhotoJob(bytes: await File(_side.path!).readAsBytes(), crop: _side.crop, width: w, height: h, whiteBackground: _white);
      final photo = await runPhoto(job).then((r) => r.bytes);
      final pdf = await passportSheet(photo: photo, count: _n, paper: _paper, wMm: _size.w, hMm: _size.h);
      if (print) {
        await Printing.layoutPdf(onLayout: (_) async => pdf, name: 'passport-photos');
        if (mounted) setState(() => _busy = false);
        return;
      }
      final f = await Jobs.instance.save('passport_${_n}x_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf', pdf);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _saved = true;
      });
      await showResult(context, [f]);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showError(context, context.tr('शीट नहीं बन पाई', 'Could not make the sheet'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final step = !_side.ready ? 0 : (_saved ? 3 : 1);
    final aspect = _size.w / _size.h;
    final editor = SideEditor(
      key: ValueKey(_size.label),
      label: context.tr('फ़ोटो', 'Photo'),
      side: _side,
      aspect: aspect,
      height: wide ? 420 : 320,
      onChanged: () => setState(() => _saved = false),
    );
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(
          label: context.tr('फ़ोटो का साइज़', 'Photo size'),
          child: Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final s in _sizes)
                ChoiceChip(
                  label: Text(s.label),
                  selected: _size == s,
                  onSelected: (_) => setState(() {
                    _size = s;
                    _count = null;
                    if (_side.ready) _side.crop = CropBox.initial(_side.size!, s.w / s.h);
                  }),
                ),
            ],
          ),
        ),
        Section(
          label: context.tr('कागज़', 'Paper'),
          child: SegmentedButton<Paper>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(value: Paper.a4, label: Text('A4')),
              ButtonSegment(value: Paper.photo4x6, label: Text(context.tr('4×6 फ़ोटो पेपर', '4×6 photo paper'))),
            ],
            selected: {_paper},
            onSelectionChanged: (s) => setState(() {
              _paper = s.first;
              _count = null;
            }),
          ),
        ),
        Section(
          label: context.tr('कितनी फ़ोटो: $_n (एक पेज पर $_capacity)', 'How many: $_n ($_capacity fit on a page)'),
          child: Slider(
            value: _n.toDouble(),
            min: 1,
            max: (_capacity * 2).toDouble(),
            divisions: _capacity * 2 - 1,
            label: '$_n',
            onChanged: (v) => setState(() => _count = v.round()),
          ),
        ),
        SwitchRow(
          title: context.tr('बैकग्राउंड सफ़ेद करें', 'Make background white'),
          help: context.tr('सादी दीवार के सामने ली गई फ़ोटो पर', 'For photos taken against a plain wall'),
          value: _white,
          onChanged: (v) => setState(() => _white = v),
        ),
      ],
    );

    final Widget body = _busy
        ? BusyPanel(key: const ValueKey('busy'), label: context.tr('शीट बन रही है…', 'Making the sheet…'))
        : ListView(
            key: const ValueKey('edit'),
            padding: const EdgeInsets.all(Space.l),
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: editor),
                    const SizedBox(width: Space.xl),
                    Expanded(flex: 4, child: options),
                  ],
                )
              else ...[
                editor,
                const SizedBox(height: Space.xl),
                options,
              ],
            ],
          );

    return ToolScaffold(
      title: context.tr('पासपोर्ट फ़ोटो शीट', 'Passport photo sheet'),
      step: step,
      maxWidth: 1100,
      body: FadeSwitch(child: body),
      bottom: !_side.ready || _busy
          ? null
          : ActionBar(
              secondary: OutlinedButton(onPressed: () => _run(print: false), child: Text(context.tr('PDF सेव', 'Save PDF'))),
              primary: FilledButton.icon(
                onPressed: () => _run(print: true),
                icon: const Icon(Icons.print_outlined),
                label: Text(context.tr('प्रिंट करें', 'Print')),
              ),
            ),
    );
  }
}
