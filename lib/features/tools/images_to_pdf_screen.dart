import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/pdf_ops.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/editors.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

class ImagesToPdfScreen extends ConsumerStatefulWidget {
  const ImagesToPdfScreen({super.key});

  @override
  ConsumerState<ImagesToPdfScreen> createState() => _ImagesToPdfScreenState();
}

class _ImagesToPdfScreenState extends ConsumerState<ImagesToPdfScreen> with PendingFilesMixin {
  final _images = <String>[];
  PageFit _fit = PageFit.a4;
  double _margin = 10;
  int? _maxKb;
  double? _progress;
  bool _saved = false;

  @override
  void onFiles(List<String> paths) => setState(() => _images.addAll(paths));

  Future<void> _make() async {
    setState(() => _progress = 0);
    try {
      final bytes = <Uint8List>[for (final f in _images) await File(f).readAsBytes()];
      var pdf = await imagesToPdf(
        bytes,
        fit: _fit,
        marginMm: _margin,
        onProgress: (d, t) {
          if (mounted) setState(() => _progress = d / t * (_maxKb == null ? 1 : 0.5));
        },
      );
      String? note;
      if (_maxKb != null && pdf.length > _maxKb! * 1024) {
        final tmp = await Jobs.instance.stage('tmp.pdf', pdf);
        final r = await compressPdf(
          tmp,
          pdf,
          _maxKb!,
          onProgress: (d, t) {
            if (mounted) setState(() => _progress = 0.5 + d / t * 0.5);
          },
        );
        pdf = r.bytes;
        if (!r.fits && mounted) note = context.tr('$_maxKb KB तक नहीं पहुँचा; सबसे छोटा यही बना।', 'Could not reach $_maxKb KB; this is the smallest.');
      }
      final f = await Jobs.instance.save('images_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf', pdf);
      if (!mounted) return;
      setState(() {
        _progress = null;
        _saved = true;
      });
      await showResult(context, [f], note: note);
    } catch (_) {
      if (mounted) {
        setState(() => _progress = null);
        showError(context, context.tr('PDF नहीं बन पाई', 'Could not make the PDF'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _images.isEmpty ? 0 : (_saved ? 3 : 1);
    Widget body;
    if (_progress != null) {
      body = BusyPanel(key: const ValueKey('busy'), label: context.tr('PDF बन रही है…', 'Making PDF…'), progress: _progress);
    } else if (_images.isEmpty) {
      body = ListView(
        key: const ValueKey('pick'),
        children: [DropZone(kind: Pick.images, camera: true, onFiles: onFiles)],
      );
    } else {
      body = ListView(
        key: const ValueKey('list'),
        padding: const EdgeInsets.all(Space.l),
        children: [
          Section(
            label: context.tr('पेज', 'Page'),
            child: SegmentedButton<PageFit>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: PageFit.a4, label: Text(context.tr('A4 खड़ा', 'A4 portrait'))),
                ButtonSegment(value: PageFit.a4Landscape, label: Text(context.tr('A4 आड़ा', 'A4 landscape'))),
                ButtonSegment(value: PageFit.imageSize, label: Text(context.tr('फ़ोटो जितना', 'Fit image'))),
              ],
              selected: {_fit},
              onSelectionChanged: (s) => setState(() => _fit = s.first),
            ),
          ),
          Section(
            label: context.tr('किनारा', 'Margin'),
            child: Wrap(
              spacing: Space.s,
              children: [
                for (final (v, hi, en) in [(0.0, 'नहीं', 'None'), (5.0, 'छोटा', 'Small'), (10.0, 'सामान्य', 'Normal')])
                  ChoiceChip(label: Text(context.tr(hi, en)), selected: _margin == v, onSelected: (_) => setState(() => _margin = v)),
              ],
            ),
          ),
          Section(
            label: context.tr('अधिकतम साइज़', 'Maximum size'),
            child: Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                for (final v in [null, 200, 500, 1024])
                  ChoiceChip(
                    label: Text(v == null ? context.tr('कोई सीमा नहीं', 'No limit') : (v >= 1024 ? '1 MB' : '$v KB')),
                    selected: _maxKb == v,
                    onSelected: (_) => setState(() => _maxKb = v),
                  ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('${_images.length} फ़ोटो · खींचकर क्रम बदलें', '${_images.length} photos · drag to reorder'),
                  style: context.text.labelMedium,
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final f = await pickFiles(Pick.images);
                  setState(() => _images.addAll(f));
                },
                icon: const Icon(Icons.add),
                label: Text(context.tr('और जोड़ें', 'Add more')),
              ),
            ],
          ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _images.length,
            onReorderItem: (a, b) => setState(() {
              _images.insert(b, _images.removeAt(a));
            }),
            itemBuilder: (context, i) => ListTile(
              key: ValueKey(_images[i]),
              contentPadding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
              leading: FileThumb(_images[i], size: 56),
              title: Text(context.tr('पेज ${i + 1}', 'Page ${i + 1}')),
              subtitle: Text(p.basename(_images[i]).replaceFirst(RegExp(r'^\d+_'), ''), overflow: TextOverflow.ellipsis),
              trailing: IconButton(tooltip: context.tr('हटाएँ', 'Remove'), icon: const Icon(Icons.close), onPressed: () => setState(() => _images.removeAt(i))),
            ),
          ),
        ],
      );
    }
    return ToolScaffold(
      title: context.tr('फ़ोटो से PDF', 'Images to PDF'),
      step: step,
      body: FadeSwitch(child: body),
      bottom: _images.isEmpty || _progress != null
          ? null
          : ActionBar(
              primary: FilledButton.icon(onPressed: _make, icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(context.tr('PDF बनाएँ', 'Make PDF'))),
            ),
    );
  }
}
