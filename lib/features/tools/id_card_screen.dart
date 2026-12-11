import 'dart:io';
import 'dart:typed_data';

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

/// One side of a card: an upright photo and a crop at card shape.
class CardSide {
  String? path;
  Size? size;
  NRect crop = NRect.full;
  bool get ready => path != null && size != null;
}

const _cardAspect = 85.6 / 54;

/// Crops a side to card shape at about 300 dpi.
Future<Uint8List> renderSide(CardSide s, {int w = 1012, int h = 638}) async {
  final job = PhotoJob(bytes: await File(s.path!).readAsBytes(), crop: s.crop, width: w, height: h);
  return runPhoto(job).then((r) => r.bytes);
}

/// A slot that takes a photo of one side and lets the person crop it.
class SideEditor extends StatelessWidget {
  const SideEditor({super.key, required this.label, required this.side, required this.onChanged, this.aspect = _cardAspect, this.height = 260});
  final String label;
  final CardSide side;
  final VoidCallback onChanged;
  final double aspect;
  final double height;

  Future<void> _pick(BuildContext context, {bool camera = false}) async {
    final picked = camera ? await takePhoto() : (await pickFiles(Pick.images, multiple: false)).firstOrNull;
    if (picked == null) return;
    final prepared = await prepareForEdit(picked);
    side
      ..path = prepared
      ..size = await imageSizeOf(prepared);
    side.crop = CropBox.initial(side.size!, aspect);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: context.text.titleSmall)),
            if (side.ready) TextButton(onPressed: () => _pick(context), child: Text(context.tr('बदलें', 'Change'))),
          ],
        ),
        const SizedBox(height: Space.s),
        FadeSwitch(
          child: side.ready
              ? CropBox(
                  key: ValueKey(side.path),
                  path: side.path!,
                  imageSize: side.size!,
                  rect: side.crop,
                  aspect: aspect,
                  height: height,
                  onChanged: (r) {
                    side.crop = r;
                    onChanged();
                  },
                )
              : InkWell(
                  key: const ValueKey('empty'),
                  borderRadius: Radii.lg,
                  onTap: () => _pick(context),
                  child: Container(
                    width: double.infinity,
                    height: 140,
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: Radii.lg,
                      border: Border.all(color: c.rule),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined, color: c.blue, size: 32),
                        const SizedBox(height: Space.s),
                        Text(context.tr('फ़ोटो चुनें', 'Choose photo'), style: context.text.titleSmall),
                        if (hasCamera)
                          TextButton.icon(
                            onPressed: () => _pick(context, camera: true),
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: Text(context.tr('कैमरा', 'Camera')),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class IdCardScreen extends ConsumerStatefulWidget {
  const IdCardScreen({super.key});

  @override
  ConsumerState<IdCardScreen> createState() => _IdCardScreenState();
}

class _IdCardScreenState extends ConsumerState<IdCardScreen> with PendingFilesMixin {
  final _front = CardSide();
  final _back = CardSide();
  int _copies = 1;
  bool _busy = false;
  bool _saved = false;

  @override
  void onFiles(List<String> paths) async {
    for (final (i, path) in paths.take(2).indexed) {
      final side = i == 0 ? _front : _back;
      final prepared = await prepareForEdit(path);
      side
        ..path = prepared
        ..size = await imageSizeOf(prepared);
      side.crop = CropBox.initial(side.size!, _cardAspect);
    }
    if (mounted) setState(() {});
  }

  Future<Uint8List> _build() async {
    final f = await renderSide(_front);
    final b = _back.ready ? await renderSide(_back) : null;
    return idCardSheet(front: f, back: b, copies: _copies);
  }

  Future<void> _run({required bool print}) async {
    setState(() => _busy = true);
    try {
      final pdf = await _build();
      if (print) {
        await Printing.layoutPdf(onLayout: (_) async => pdf, name: 'id-card');
        if (mounted) setState(() => _busy = false);
        return;
      }
      final file = await Jobs.instance.save('id_card_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf', pdf);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _saved = true;
      });
      await showResult(context, [file]);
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
    final step = !_front.ready ? 0 : (_saved ? 3 : 1);
    final front = SideEditor(label: context.tr('आगे का हिस्सा', 'Front'), side: _front, onChanged: () => setState(() => _saved = false));
    final back = SideEditor(label: context.tr('पीछे का हिस्सा (चाहें तो)', 'Back (optional)'), side: _back, onChanged: () => setState(() => _saved = false));
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Section(
          label: context.tr('कितनी कॉपी', 'Copies'),
          help: context.tr('असली साइज़ 85.6 × 54 mm। प्रिंट करते समय "Actual size / 100%" चुनें।', 'True size 85.6 × 54 mm. Print at "Actual size / 100%".'),
          child: Row(
            children: [
              IconButton.outlined(onPressed: _copies > 1 ? () => setState(() => _copies--) : null, icon: const Icon(Icons.remove)),
              SizedBox(
                width: 48,
                child: Text('$_copies', textAlign: TextAlign.center, style: context.text.titleLarge),
              ),
              IconButton.outlined(onPressed: _copies < 8 ? () => setState(() => _copies++) : null, icon: const Icon(Icons.add)),
            ],
          ),
        ),
        _SheetPreview(copies: _copies, back: _back.ready),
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
                    Expanded(child: front),
                    const SizedBox(width: Space.l),
                    Expanded(child: back),
                  ],
                )
              else ...[
                front,
                const SizedBox(height: Space.l),
                back,
              ],
              const SizedBox(height: Space.xl),
              options,
            ],
          );

    return ToolScaffold(
      title: context.tr('ID कार्ड प्रिंट', 'ID card print'),
      step: step,
      maxWidth: 1100,
      body: FadeSwitch(child: body),
      bottom: !_front.ready || _busy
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

class _SheetPreview extends StatelessWidget {
  const _SheetPreview({required this.copies, required this.back});
  final int copies;
  final bool back;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final cards = copies * (back ? 2 : 1);
    final pages = (cards / 8).ceil();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 120,
          height: 170,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: Radii.sm,
            border: Border.all(color: c.rule),
          ),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (var i = 0; i < cards.clamp(0, 8); i++)
                AnimatedContainer(
                  duration: Motion.of(context, Motion.medium),
                  width: 46,
                  height: 29,
                  decoration: BoxDecoration(
                    color: i.isEven || !back ? c.blueSoft : const Color(0xFFF3EBD3),
                    border: Border.all(color: const Color(0xFFB9C4D6)),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: Space.l),
        Expanded(
          child: Text(context.tr('$cards कार्ड · $pages A4 पेज', '$cards cards · $pages A4 page${pages == 1 ? '' : 's'}'), style: context.text.titleSmall),
        ),
      ],
    );
  }
}
