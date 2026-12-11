import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ops/background.dart';
import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/image_ops.dart';
import '../../core/ops/pdf_ops.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/editors.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

class _Page {
  _Page(this.path, this.size);
  final String path;
  final Size size;
  List<(double, double)> corners = CornerEditor.defaults;
  int turns = 0;
  ScanFilter filter = ScanFilter.clean;
}

/// Photos of paper documents → straight, clean pages → one PDF or JPGs.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> with PendingFilesMixin {
  final _pages = <_Page>[];
  int _sel = 0;
  bool _preview = false;
  Uint8List? _previewBytes;
  bool _loading = false;
  double? _progress;
  bool _saved = false;

  @override
  void onFiles(List<String> paths) => _add(paths);

  Future<void> _add(List<String> paths) async {
    setState(() => _loading = true);
    for (final p in paths) {
      try {
        final prepared = await prepareForEdit(p, maxDim: 2200);
        _pages.add(_Page(prepared, await imageSizeOf(prepared)));
      } catch (_) {
        if (mounted) showError(context, context.tr('एक फ़ोटो नहीं खुली', 'One image could not be opened'));
      }
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _sel = _pages.isEmpty ? 0 : _pages.length - 1;
      _preview = false;
      _saved = false;
    });
  }

  Future<Uint8List> _render(_Page p) async {
    final job = ScanJob(bytes: await File(p.path).readAsBytes(), corners: p.corners, quarterTurns: p.turns, filter: p.filter);
    return runScan(job);
  }

  Future<void> _showPreview() async {
    setState(() {
      _preview = true;
      _previewBytes = null;
    });
    final b = await _render(_pages[_sel]);
    if (mounted && _preview) setState(() => _previewBytes = b);
  }

  Future<void> _export({required bool pdf}) async {
    setState(() => _progress = 0);
    try {
      final out = <Uint8List>[];
      for (var i = 0; i < _pages.length; i++) {
        out.add(await _render(_pages[i]));
        if (mounted) setState(() => _progress = (i + 1) / (_pages.length + (pdf ? 1 : 0)));
      }
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final files = <File>[];
      if (pdf) {
        final bytes = await imagesToPdf(out, fit: PageFit.a4, marginMm: 0);
        files.add(await Jobs.instance.save('scan_$stamp.pdf', bytes));
      } else {
        for (var i = 0; i < out.length; i++) {
          files.add(await Jobs.instance.save('scan_${stamp}_${i + 1}.jpg', out[i]));
        }
      }
      if (!mounted) return;
      setState(() {
        _progress = null;
        _saved = true;
      });
      await showResult(context, files);
    } catch (_) {
      if (mounted) {
        setState(() => _progress = null);
        showError(context, context.tr('सेव नहीं हो पाया', 'Could not save'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _pages.isEmpty ? 0 : (_saved ? 3 : (_preview ? 2 : 1));
    Widget body;
    if (_progress != null) {
      body = BusyPanel(key: const ValueKey('busy'), label: context.tr('पेज बन रहे हैं…', 'Preparing pages…'), progress: _progress);
    } else if (_pages.isEmpty) {
      body = ListView(
        key: const ValueKey('pick'),
        children: [
          DropZone(kind: Pick.images, camera: true, icon: Icons.document_scanner_outlined, onFiles: _add),
          if (_loading) const Padding(padding: EdgeInsets.all(Space.l), child: LinearProgressIndicator()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xl),
            child: Text(
              context.tr(
                'सुझाव: कागज़ को गहरे रंग की सतह पर रखें और ऊपर से सीधी फ़ोटो लें।',
                'Tip: place the paper on a dark surface and shoot straight from above.',
              ),
              style: context.text.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    } else {
      final p = _pages[_sel];
      body = ListView(
        key: const ValueKey('edit'),
        padding: const EdgeInsets.all(Space.l),
        children: [
          FadeSwitch(
            child: _preview
                ? SizedBox(
                    key: const ValueKey('preview'),
                    height: 420,
                    child: _previewBytes == null
                        ? const Center(child: CircularProgressIndicator())
                        : RotatedBox(quarterTurns: 0, child: Image.memory(_previewBytes!, fit: BoxFit.contain)),
                  )
                : CornerEditor(
                    key: ValueKey('corners-$_sel'),
                    path: p.path,
                    imageSize: p.size,
                    corners: p.corners,
                    onChanged: (c) => setState(() => p.corners = c),
                  ),
          ),
          const SizedBox(height: Space.m),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            alignment: WrapAlignment.center,
            children: [
              for (final (f, hi, en) in [
                (ScanFilter.clean, 'साफ़', 'Clean'),
                (ScanFilter.photocopy, 'फ़ोटोकॉपी', 'Photocopy'),
                (ScanFilter.gray, 'ग्रे', 'Gray'),
                (ScanFilter.original, 'असली', 'Original'),
              ])
                ChoiceChip(
                  label: Text(context.tr(hi, en)),
                  selected: p.filter == f,
                  onSelected: (_) {
                    setState(() => p.filter = f);
                    if (_preview) _showPreview();
                  },
                ),
            ],
          ),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () {
                  setState(() => p.turns = (p.turns + 1) % 4);
                  if (_preview) {
                    _showPreview();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        duration: const Duration(seconds: 2),
                        content: Text(context.tr('घुमाव पूर्वावलोकन और सेव में दिखेगा', 'Rotation shows in preview and output')),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.rotate_right),
                label: Text(context.tr('घुमाएँ', 'Rotate')),
              ),
              TextButton.icon(
                onPressed: () => setState(() => p.corners = p.corners == CornerEditor.full ? CornerEditor.defaults : CornerEditor.full),
                icon: const Icon(Icons.crop_free),
                label: Text(context.tr('पूरी फ़ोटो', 'Whole photo')),
              ),
              TextButton.icon(
                onPressed: _preview ? () => setState(() => _preview = false) : _showPreview,
                icon: Icon(_preview ? Icons.edit_outlined : Icons.visibility_outlined),
                label: Text(_preview ? context.tr('किनारे बदलें', 'Edit corners') : context.tr('पूर्वावलोकन', 'Preview')),
              ),
            ],
          ),
          const SizedBox(height: Space.l),
          Text(context.tr('पेज (${_pages.length})', 'Pages (${_pages.length})'), style: context.text.labelMedium),
          const SizedBox(height: Space.s),
          SizedBox(
            height: 92,
            child: ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              buildDefaultDragHandles: false,
              itemCount: _pages.length,
              onReorderItem: (a, b) => setState(() {
                final x = _pages.removeAt(a);
                _pages.insert(b, x);
                _sel = b;
              }),
              footer: Padding(
                padding: const EdgeInsets.only(left: Space.s),
                child: _AddTile(onFiles: _add),
              ),
              itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
                key: ValueKey(_pages[i].path),
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(right: Space.s),
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _sel = i;
                      _preview = false;
                    }),
                    child: Stack(
                      children: [
                        AnimatedContainer(
                          duration: Motion.of(context, Motion.fast),
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            borderRadius: Radii.sm,
                            border: Border.all(color: i == _sel ? context.fs.blue : Colors.transparent, width: 2),
                          ),
                          child: FileThumb(_pages[i].path, size: 80),
                        ),
                        Positioned(
                          right: 2,
                          top: 2,
                          child: InkWell(
                            onTap: () => setState(() {
                              _pages.removeAt(i);
                              _sel = _sel.clamp(0, (_pages.length - 1).clamp(0, 999));
                              _preview = false;
                            }),
                            child: const CircleAvatar(
                              radius: 11,
                              backgroundColor: Colors.black54,
                              child: Icon(Icons.close, size: 14, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ToolScaffold(
      title: context.tr('दस्तावेज़ स्कैन', 'Scan document'),
      step: step,
      body: FadeSwitch(child: body),
      bottom: _pages.isEmpty || _progress != null
          ? null
          : ActionBar(
              secondary: OutlinedButton(onPressed: () => _export(pdf: false), child: const Text('JPG')),
              primary: FilledButton.icon(
                onPressed: () => _export(pdf: true),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(context.tr('PDF बनाएँ (${_pages.length} पेज)', 'Make PDF (${_pages.length} pages)')),
              ),
            ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onFiles});
  final ValueChanged<List<String>> onFiles;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return InkWell(
      borderRadius: Radii.sm,
      onTap: () async {
        if (hasCamera) {
          final f = await takePhoto();
          if (f != null) onFiles([f]);
        } else {
          final f = await pickFiles(Pick.images);
          if (f.isNotEmpty) onFiles(f);
        }
      },
      onLongPress: () async {
        final f = await pickFiles(Pick.images);
        if (f.isNotEmpty) onFiles(f);
      },
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(
          borderRadius: Radii.sm,
          border: Border.all(color: c.rule),
          color: c.surface,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(hasCamera ? Icons.add_a_photo_outlined : Icons.add, color: c.blue),
            const SizedBox(height: 4),
            Text(context.tr('पेज जोड़ें', 'Add page'), style: context.text.labelSmall),
          ],
        ),
      ),
    );
  }
}
