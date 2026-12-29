import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/open_with.dart';
import '../../core/ops/word_read.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/password.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/suggest.dart';
import '../../core/widgets/tool_scaffold.dart';
import '../../core/widgets/word_view.dart';

/// Opens a PDF or a Word file to read it. PDFs are exact; Word files go
/// through the app's own simple reader.
class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key});

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> with PendingFilesMixin {
  /// The file as it was given.
  String? _path;

  /// The PDF to show: [_path], or its copy without the password.
  String? _pdf;
  WordDoc? _word;
  WordProblem? _problem;
  double _zoom = 1;

  PdfViewerController _controller = PdfViewerController();
  PdfTextSearcher? _searcher;
  final _query = TextEditingController();
  final _queryFocus = FocusNode();
  bool _searching = false;
  int _page = 1, _pages = 0;

  @override
  void onFiles(List<String> paths) => _open(paths.first);

  @override
  void dispose() {
    _searcher?.dispose();
    _query.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  void _clear() {
    _searcher?.dispose();
    _searcher = null;
    _controller = PdfViewerController();
    _query.clear();
    _searching = false;
    _path = _pdf = _word = _problem = null;
    _zoom = 1;
    _page = 1;
    _pages = 0;
  }

  Future<void> _open(String path) async {
    setState(() {
      _clear();
      _path = path;
    });
    // Another file may be opened while this one is still being read.
    bool current() => mounted && _path == path;
    try {
      if (isPdfPath(path)) {
        final pdf = await openablePdf(context, path);
        if (current()) setState(() => pdf == null ? _clear() : _pdf = pdf);
      } else {
        final word = await readWordFile(path);
        if (current()) setState(() => _word = word);
      }
    } catch (e) {
      if (current()) setState(() => _problem = e is WordReadException ? e.problem : WordProblem.broken);
    }
  }

  Future<void> _pick() async {
    final files = await pickFiles(Pick.documents, multiple: false);
    if (files.isNotEmpty && mounted) await _open(files.first);
  }

  Future<void> _openOutside() async {
    final ok = await openWithOtherApp(_path!);
    if (!ok && mounted) showError(context, context.tr('इस फ़ाइल को खोलने वाला ऐप नहीं मिला', 'No app found that opens this file'));
  }

  Future<void> _share() => SharePlus.instance.share(ShareParams(files: [XFile(_path!, name: displayName(_path!))]));

  Future<void> _print() async {
    final bytes = await File(_pdf!).readAsBytes();
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: displayName(_path!));
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (_searching) {
      // The page itself has the focus (for its shortcuts), so autofocus on the
      // field would do nothing.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _searching) _queryFocus.requestFocus();
      });
    } else {
      _query.clear();
      _searcher?.resetTextSearch();
    }
  }

  void _zoomBy(double by) {
    if (_pdf == null) {
      setState(() => _zoom = (_zoom * by).clamp(WordView.minZoom, WordView.maxZoom));
    } else if (_controller.isReady) {
      unawaited(by > 1 ? _controller.zoomUp() : _controller.zoomDown());
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = context.tr('फ़ाइल देखें', 'View a file');
    final path = _path;
    if (path == null) {
      return ToolScaffold(
        title: title,
        step: 0,
        showSteps: false,
        body: ListView(
          children: [
            DropZone(
              kind: Pick.documents,
              multiple: false,
              onFiles: onFiles,
              icon: Icons.visibility_outlined,
              hint: context.tr('PDF और Word (.docx) खोलकर पढ़ें', 'Open and read PDF and Word (.docx) files'),
            ),
          ],
        ),
      );
    }
    final ready = _pdf != null || _word != null;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _pick,
        if (_pdf != null) ...{
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): _toggleSearch,
          const SingleActivator(LogicalKeyboardKey.keyP, control: true): _print,
        },
      },
      child: Focus(
        autofocus: true,
        child: ToolScaffold(
          title: displayName(path),
          step: 0,
          showSteps: false,
          maxWidth: double.infinity,
          actions: [
            if (_pdf != null) ...[
              IconButton(
                tooltip: context.tr('PDF में खोजें', 'Search in the PDF'),
                icon: Icon(_searching ? Icons.search_off : Icons.search),
                onPressed: _toggleSearch,
              ),
              IconButton(tooltip: context.tr('प्रिंट', 'Print'), icon: const Icon(Icons.print_outlined), onPressed: _print),
            ],
            PopupMenuButton<VoidCallback>(
              tooltip: context.tr('और विकल्प', 'More'),
              onSelected: (f) => f(),
              itemBuilder: (context) => [
                PopupMenuItem(value: _openOutside, child: Text(context.tr('दूसरे ऐप में खोलें', 'Open in another app'))),
                PopupMenuItem(value: _share, child: Text(context.tr('शेयर करें', 'Share'))),
                PopupMenuItem(value: _pick, child: Text(context.tr('दूसरी फ़ाइल खोलें', 'Open another file'))),
              ],
            ),
          ],
          bottom: ready ? _bar(context) : null,
          body: _problem != null
              ? _ProblemView(_problem!, pdf: isPdfPath(path), onOpenOutside: _openOutside, onPick: _pick)
              : Column(
                  children: [
                    if (_searching && _searcher != null) _SearchBar(searcher: _searcher!, query: _query, focus: _queryFocus, onClose: _toggleSearch),
                    Expanded(
                      child: _pdf != null
                          ? _pdfView(context)
                          : _word != null
                          ? WordView(_word!, zoom: _zoom, onZoom: (z) => setState(() => _zoom = z))
                          : const Center(child: CircularProgressIndicator()),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _pdfView(BuildContext context) => PdfViewer.file(
    _pdf!,
    key: ValueKey(_pdf),
    controller: _controller,
    params: PdfViewerParams(
      backgroundColor: context.fs.surface,
      pagePaintCallbacks: [if (_searcher != null) _searcher!.pageTextMatchPaintCallback],
      onViewerReady: (doc, controller) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pdf == null || controller != _controller) return;
        setState(() {
          _pages = doc.pages.length;
          _searcher ??= PdfTextSearcher(_controller);
        });
      }),
      onPageChanged: (n) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && n != null && n != _page) setState(() => _page = n);
      }),
      errorBannerBuilder: (context, _, _, _) => _ProblemView(WordProblem.broken, pdf: true, onOpenOutside: _openOutside, onPick: _pick),
    ),
  );

  Widget _bar(BuildContext context) {
    final word = _word;
    final zoom = [
      IconButton(tooltip: context.tr('छोटा दिखाएँ', 'Zoom out'), icon: const Icon(Icons.zoom_out), onPressed: () => _zoomBy(1 / 1.25)),
      IconButton(tooltip: context.tr('बड़ा दिखाएँ', 'Zoom in'), icon: const Icon(Icons.zoom_in), onPressed: () => _zoomBy(1.25)),
    ];
    final String note;
    if (word == null) {
      note = _pages == 0 ? '' : context.tr('पेज $_page / $_pages', 'Page $_page of $_pages');
    } else {
      note = [
        if (word.unknownFont)
          context.tr('कुछ हिंदी पुराने फ़ॉन्ट में है, जो यहाँ सही नहीं दिखेगी।', 'Some Hindi uses an old font and will not read right here.')
        else if (word.krutiConverted)
          context.tr('कृतिदेव को यूनिकोड में बदलकर दिखाया है।', 'Kruti Dev is shown converted to Unicode.'),
        if (word.missingPicture) context.tr('कोई चित्र नहीं दिख पाया।', 'A picture could not be shown.'),
        context.tr('Word से थोड़ा अलग दिख सकता है। प्रिंट Word से करें।', 'May look a little different from Word. Print from Word.'),
      ].join(' ');
    }
    return ActionBar(
      info: Text(note, style: word == null ? context.text.titleSmall : context.text.bodySmall),
      primary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...zoom,
          if (word != null) ...[
            const SizedBox(width: Space.s),
            OutlinedButton(onPressed: _openOutside, child: Text(context.tr('Word में खोलें', 'Open in Word'))),
          ],
        ],
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.searcher, required this.query, required this.focus, required this.onClose});
  final PdfTextSearcher searcher;
  final TextEditingController query;
  final FocusNode focus;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.s, Space.s),
      child: ListenableBuilder(
        listenable: searcher,
        builder: (context, _) {
          final n = searcher.matches.length, at = (searcher.currentIndex ?? -1) + 1;
          final typed = query.text.trim().isNotEmpty;
          return Row(
            children: [
              Expanded(
                child: TextField(
                  controller: query,
                  focusNode: focus,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: context.tr('PDF में खोजें', 'Search in the PDF'),
                    suffixText: !typed || (searcher.isSearching && n == 0)
                        ? null
                        : n > 0
                        ? '$at / $n'
                        : searcher.isSearchComplete
                        ? context.tr('नहीं मिला', 'Not found')
                        : null,
                  ),
                  onChanged: (v) => v.trim().isEmpty ? searcher.resetTextSearch() : searcher.startTextSearch(v.trim()),
                  onSubmitted: (_) => searcher.goToNextMatch(),
                ),
              ),
              IconButton(
                tooltip: context.tr('पिछला', 'Previous'),
                icon: const Icon(Icons.keyboard_arrow_up),
                onPressed: n == 0 ? null : searcher.goToPrevMatch,
              ),
              IconButton(tooltip: context.tr('अगला', 'Next'), icon: const Icon(Icons.keyboard_arrow_down), onPressed: n == 0 ? null : searcher.goToNextMatch),
              IconButton(tooltip: context.tr('बंद करें', 'Close'), icon: const Icon(Icons.close), onPressed: onClose),
            ],
          );
        },
      ),
    );
  }
}

/// A file the app cannot show, with a way on.
class _ProblemView extends StatelessWidget {
  const _ProblemView(this.problem, {required this.pdf, required this.onOpenOutside, required this.onPick});
  final WordProblem problem;
  final bool pdf;
  final VoidCallback onOpenOutside, onPick;

  @override
  Widget build(BuildContext context) {
    final text = switch (problem) {
      WordProblem.oldFormat => context.tr(
        'यह पुरानी Word फ़ाइल (.doc) है। इसे Word या WPS में खोलें। वहाँ .docx में सेव करेंगे तो यहाँ भी खुलेगी।',
        'This is an old Word file (.doc). Open it in Word or WPS. Saved there as .docx, it opens here too.',
      ),
      WordProblem.locked => context.tr('इस Word फ़ाइल पर पासवर्ड है। इसे Word या WPS में खोलें।', 'This Word file has a password. Open it in Word or WPS.'),
      WordProblem.broken when pdf => context.tr('यह PDF नहीं खुली। शायद फ़ाइल अधूरी या ख़राब है।', 'This PDF did not open. It may be incomplete or damaged.'),
      WordProblem.broken => context.tr(
        'यह फ़ाइल नहीं खुली। शायद यह .docx नहीं है या ख़राब है।',
        'This file did not open. It may not be a .docx, or it is damaged.',
      ),
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.description_outlined, size: 48, color: context.fs.muted),
              const SizedBox(height: Space.l),
              Text(text, style: context.text.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: Space.xl),
              FilledButton.icon(
                onPressed: onOpenOutside,
                icon: const Icon(Icons.open_in_new),
                label: Text(context.tr('दूसरे ऐप में खोलें', 'Open in another app')),
              ),
              const SizedBox(height: Space.s),
              TextButton(onPressed: onPick, child: Text(context.tr('दूसरी फ़ाइल खोलें', 'Open another file'))),
            ],
          ),
        ),
      ),
    );
  }
}
