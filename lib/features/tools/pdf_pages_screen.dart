import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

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

class _Tile {
  _Tile(this.ref, this.doc, this.id);
  PageRef ref;
  final PdfDocument doc;
  final int id;
  bool selected = false;
}

/// Merge, split, reorder, rotate and remove pages. Pages are copied as they
/// are (text stays selectable), not re-rendered.
class PdfPagesScreen extends ConsumerStatefulWidget {
  const PdfPagesScreen({super.key});

  @override
  ConsumerState<PdfPagesScreen> createState() => _PdfPagesScreenState();
}

class _PdfPagesScreenState extends ConsumerState<PdfPagesScreen> with PendingFilesMixin {
  final _docs = <String, PdfDocument>{};
  final _tiles = <_Tile>[];
  int _nextId = 0;
  bool _loading = false;
  bool _working = false;
  bool _saved = false;

  @override
  void onFiles(List<String> paths) => _add(paths);

  @override
  void dispose() {
    for (final d in _docs.values) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _add(List<String> paths) async {
    setState(() => _loading = true);
    for (final raw in paths) {
      if (!mounted) return;
      final path = await openablePdf(context, raw);
      if (path == null) continue;
      try {
        final doc = await openPdf(path);
        _docs[path] = doc;
        for (var i = 0; i < doc.pages.length; i++) {
          _tiles.add(_Tile(PageRef(path, i), doc, _nextId++));
        }
      } catch (_) {
        if (mounted) showError(context, context.tr('${p.basename(raw)} नहीं खुली', 'Could not open ${p.basename(raw)}'));
      }
    }
    if (mounted) {
      setState(() {
        _loading = false;
        _saved = false;
      });
    }
  }

  List<_Tile> get _selected => _tiles.where((t) => t.selected).toList();

  void _move(int from, int to) {
    if (from == to) return;
    setState(() {
      final t = _tiles.removeAt(from);
      _tiles.insert(to > from ? to - 1 : to, t);
      _saved = false;
    });
  }

  Future<void> _selectByNumbers() async {
    final c = TextEditingController();
    String? error;
    final set = await showDialog<Set<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          void submit() {
            final r = parsePageRanges(c.text, _tiles.length);
            if (r == null) {
              setLocal(() => error = context.tr('जैसे: 1-3, 5, 8 (कुल ${_tiles.length} पेज)', 'e.g. 1-3, 5, 8 (${_tiles.length} pages)'));
            } else {
              Navigator.pop(context, r);
            }
          }

          return AlertDialog(
            title: Text(context.tr('पेज नंबर से चुनें', 'Select by page numbers')),
            content: TextField(
              controller: c,
              autofocus: true,
              decoration: InputDecoration(hintText: '1-3, 5, 8', errorText: error, helperText: context.tr('अभी के क्रम के हिसाब से', 'In the current order')),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('रद्द करें', 'Cancel'))),
              FilledButton(onPressed: submit, child: Text(context.tr('चुनें', 'Select'))),
            ],
          );
        },
      ),
    );
    if (set == null) return;
    setState(() {
      for (final (i, t) in _tiles.indexed) {
        t.selected = set.contains(i + 1);
      }
    });
  }

  String get _stamp => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

  Future<void> _run(Future<List<File>> Function() job) async {
    setState(() => _working = true);
    try {
      final files = await job();
      if (!mounted) return;
      setState(() {
        _working = false;
        _saved = true;
      });
      await showResult(context, files);
    } catch (_) {
      if (mounted) {
        setState(() => _working = false);
        showError(context, context.tr('PDF नहीं बन पाई', 'Could not make the PDF'));
      }
    }
  }

  Future<void> _saveAll() => _run(
    () async => [
      await Jobs.instance.save('pages_$_stamp.pdf', await assemblePages([for (final t in _tiles) t.ref])),
    ],
  );

  Future<void> _saveSelected() => _run(
    () async => [
      await Jobs.instance.save('selected_${_selected.length}_pages_$_stamp.pdf', await assemblePages([for (final t in _selected) t.ref])),
    ],
  );

  Future<void> _splitEach() => _run(
    () async => [
      for (final (i, t) in _tiles.indexed) await Jobs.instance.save('page_${i + 1}_$_stamp.pdf', await assemblePages([t.ref])),
    ],
  );

  /// Removes the selected pages, with Undo in case of a wrong tap.
  void _removeSelected() {
    final removed = [
      for (final (i, t) in _tiles.indexed)
        if (t.selected) (i, t),
    ];
    if (removed.isEmpty) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _tiles.removeWhere((t) => t.selected);
      _saved = false;
    });
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(context.tr('${removed.length} पेज हटाए', '${removed.length} pages removed')),
        action: SnackBarAction(
          label: context.tr('वापस लाएँ', 'Undo'),
          onPressed: () {
            if (!mounted) return;
            setState(() {
              // Ascending order puts each page back exactly where it was.
              for (final (i, t) in removed) {
                _tiles.insert(i.clamp(0, _tiles.length), t);
              }
            });
          },
        ),
      ),
    );
  }

  Future<void> _selectBlank() async {
    setState(() => _loading = true);
    final blank = <(String, int)>{};
    try {
      for (final path in {for (final t in _tiles) t.ref.path}) {
        for (final i in await findBlankPages(path)) {
          blank.add((path, i));
        }
      }
    } catch (_) {}
    if (!mounted) return;
    var n = 0;
    setState(() {
      _loading = false;
      for (final t in _tiles) {
        t.selected = blank.contains((t.ref.path, t.ref.index));
        if (t.selected) n++;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          n == 0
              ? context.tr('कोई खाली पेज नहीं मिला', 'No blank pages found')
              : context.tr('$n खाली पेज चुने गए। देखकर हटाएँ।', '$n blank pages selected. Check, then remove.'),
        ),
      ),
    );
  }

  Future<void> _splitBySize() async {
    final c = TextEditingController(text: '1000');
    final kb = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('साइज़ के हिसाब से हिस्से', 'Split by file size')),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            suffixText: 'KB',
            helperText: context.tr('हर हिस्सा इससे छोटा रहेगा। 1 MB = 1000 KB लिखें।', 'Each part stays under this. For 1 MB write 1000.'),
          ),
          onSubmitted: (v) => Navigator.pop(context, int.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('रद्द करें', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, int.tryParse(c.text)), child: Text(context.tr('बनाएँ', 'Make'))),
        ],
      ),
    );
    if (kb == null || kb <= 0) return;
    await _run(() async {
      final parts = await splitBySize([for (final t in _tiles) t.ref], kb);
      return [for (final (i, b) in parts.indexed) await Jobs.instance.save('part_${i + 1}_of_${parts.length}_$_stamp.pdf', b)];
    });
  }

  Future<void> _nUp(int n) => _run(() async {
    final merged = await Jobs.instance.stage('nup.pdf', await assemblePages([for (final t in _tiles) t.ref]));
    return [await Jobs.instance.save('${n}_per_sheet_$_stamp.pdf', await nUpPdf(merged, n))];
  });

  @override
  Widget build(BuildContext context) {
    final sel = _selected.length;
    final step = _tiles.isEmpty ? 0 : (_saved ? 3 : 1);
    Widget body;
    if (_working) {
      body = BusyPanel(key: const ValueKey('busy'), label: context.tr('PDF बन रही है…', 'Making PDF…'));
    } else if (_tiles.isEmpty) {
      body = ListView(
        key: const ValueKey('pick'),
        children: [
          DropZone(kind: Pick.pdfs, onFiles: _add, title: context.tr('एक या कई PDF चुनें', 'Choose one or more PDFs')),
          if (_loading) const Padding(padding: EdgeInsets.all(Space.l), child: LinearProgressIndicator()),
        ],
      );
    } else {
      body = Column(
        key: const ValueKey('grid'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.s),
            child: Row(
              children: [
                Expanded(
                  child: FadeSwitch(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      key: ValueKey(sel),
                      sel == 0
                          ? context.tr(
                              '${_tiles.length} पेज · चुनने के लिए टैप, क्रम बदलने के लिए खींचें',
                              '${_tiles.length} pages · tap to select, drag to move',
                            )
                          : context.tr('$sel पेज चुने', '$sel selected'),
                      style: context.text.labelMedium,
                    ),
                  ),
                ),
                if (sel > 0) ...[
                  IconButton(
                    tooltip: context.tr('चुने पेज घुमाएँ', 'Rotate selected'),
                    onPressed: () => setState(() {
                      for (final t in _selected) {
                        t.ref = t.ref.rotated();
                      }
                    }),
                    icon: const Icon(Icons.rotate_right),
                  ),
                  IconButton(tooltip: context.tr('चुने पेज हटाएँ', 'Remove selected'), onPressed: _removeSelected, icon: const Icon(Icons.delete_outline)),
                ],
                IconButton(
                  tooltip: context.tr('खाली पेज चुनें (स्कैन के पीछे वाले)', 'Select blank pages (empty scan backs)'),
                  onPressed: _selectBlank,
                  icon: const Icon(Icons.check_box_outline_blank),
                ),
                IconButton(
                  tooltip: context.tr('पेज नंबर से चुनें (जैसे 1-3, 5)', 'Select by numbers (e.g. 1-3, 5)'),
                  onPressed: _selectByNumbers,
                  icon: const Icon(Icons.pin_outlined),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    final all = sel < _tiles.length;
                    for (final t in _tiles) {
                      t.selected = all;
                    }
                  }),
                  child: Text(sel < _tiles.length ? context.tr('सब चुनें', 'Select all') : context.tr('कोई नहीं', 'None')),
                ),
                IconButton(
                  tooltip: context.tr('और PDF जोड़ें', 'Add more PDFs'),
                  onPressed: () async => _add(await pickFiles(Pick.pdfs)),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.xl),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                childAspectRatio: 0.62,
                crossAxisSpacing: Space.m,
                mainAxisSpacing: Space.m,
              ),
              itemCount: _tiles.length,
              itemBuilder: (context, i) => _PageTile(
                key: ValueKey(_tiles[i].id),
                tile: _tiles[i],
                number: i + 1,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _tiles[i].selected = !_tiles[i].selected);
                },
                onRotate: () {
                  HapticFeedback.lightImpact();
                  setState(() => _tiles[i].ref = _tiles[i].ref.rotated());
                },
                onDropBefore: (from) => _move(from, i),
                index: i,
              ),
            ),
          ),
        ],
      );
    }

    return ToolScaffold(
      title: context.tr('PDF जोड़ें और अलग करें', 'Merge & split PDF'),
      step: step,
      maxWidth: 1180,
      body: FadeSwitch(child: body),
      bottom: _tiles.isEmpty || _working
          ? null
          : ActionBar(
              secondary: PopupMenuButton<int>(
                tooltip: context.tr('और विकल्प', 'More options'),
                onSelected: (v) => switch (v) {
                  0 => _splitEach(),
                  1 => _saveSelected(),
                  2 => _splitBySize(),
                  _ => _nUp(v - 100),
                },
                itemBuilder: (context) => [
                  PopupMenuItem(value: 0, child: Text(context.tr('हर पेज अलग PDF', 'Each page as its own PDF'))),
                  PopupMenuItem(value: 1, enabled: sel > 0, child: Text(context.tr('सिर्फ़ चुने $sel पेज', 'Only the $sel selected pages'))),
                  PopupMenuItem(value: 2, child: Text(context.tr('साइज़ के हिसाब से हिस्से (जैसे 1 MB)', 'Parts under a size (e.g. 1 MB)'))),
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 102, child: Text(context.tr('प्रिंट: 1 शीट पर 2 पेज', 'Print: 2 pages per sheet'))),
                  PopupMenuItem(value: 104, child: Text(context.tr('प्रिंट: 1 शीट पर 4 पेज', 'Print: 4 pages per sheet'))),
                ],
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: Space.l),
                  decoration: BoxDecoration(
                    border: Border.all(color: context.fs.rule),
                    borderRadius: Radii.md,
                  ),
                  child: Row(
                    children: [
                      Text(context.tr('अलग करें', 'Split'), style: context.text.titleSmall),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
              primary: FilledButton.icon(
                onPressed: _saveAll,
                icon: const Icon(Icons.check),
                label: Text(
                  sel > 0 ? context.tr('सभी ${_tiles.length} पेज सेव', 'Save all ${_tiles.length}') : context.tr('एक PDF में सेव करें', 'Save as one PDF'),
                ),
              ),
            ),
    );
  }
}

class _PageTile extends StatefulWidget {
  const _PageTile({
    super.key,
    required this.tile,
    required this.number,
    required this.onTap,
    required this.onRotate,
    required this.onDropBefore,
    required this.index,
  });
  final _Tile tile;
  final int number;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onRotate;
  final ValueChanged<int> onDropBefore;

  @override
  State<_PageTile> createState() => _PageTileState();
}

class _PageTileState extends State<_PageTile> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final t = widget.tile;
    final page = AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: Radii.sm,
        border: Border.all(color: t.selected ? c.blue : c.rule, width: t.selected ? 3 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnimatedRotation(
        turns: t.ref.quarterTurns / 4,
        duration: Motion.of(context, Motion.medium),
        curve: Motion.curve,
        child: PdfPageView(document: t.doc, pageNumber: t.ref.index + 1, maximumDpi: 60),
      ),
    );

    final tile = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: page),
              if (t.selected)
                Positioned(
                  left: 6,
                  top: 6,
                  child: CircleAvatar(
                    radius: 12,
                    backgroundColor: c.blue,
                    child: Icon(Icons.check, size: 16, color: c.onBlue),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text('${widget.number}', style: context.text.labelMedium, textAlign: TextAlign.center),
            ),
            SizedBox(
              width: 32,
              height: 32,
              child: IconButton(
                padding: EdgeInsets.zero,
                iconSize: 18,
                tooltip: context.tr('घुमाएँ', 'Rotate'),
                onPressed: widget.onRotate,
                icon: const Icon(Icons.rotate_right),
              ),
            ),
          ],
        ),
      ],
    );

    final draggable = isDesktop
        ? Draggable<int>(
            data: widget.index,
            feedback: SizedBox(width: 110, height: 150, child: Opacity(opacity: 0.85, child: page)),
            childWhenDragging: Opacity(opacity: 0.3, child: tile),
            child: tile,
          )
        : LongPressDraggable<int>(
            data: widget.index,
            feedback: SizedBox(width: 110, height: 150, child: Opacity(opacity: 0.85, child: page)),
            childWhenDragging: Opacity(opacity: 0.3, child: tile),
            child: tile,
          );

    return DragTarget<int>(
      onWillAcceptWithDetails: (d) {
        final ok = d.data != widget.index;
        if (ok) setState(() => _over = true);
        return ok;
      },
      onLeave: (_) => setState(() => _over = false),
      onAcceptWithDetails: (d) {
        setState(() => _over = false);
        widget.onDropBefore(d.data);
      },
      builder: (context, _, _) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        padding: EdgeInsets.only(left: _over ? 10 : 0),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: _over ? c.blue : Colors.transparent, width: 3)),
        ),
        child: GestureDetector(onTap: widget.onTap, child: draggable),
      ),
    );
  }
}
