import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../i18n.dart';
import '../ops/word_read.dart';

/// Shows a Word file as white pages that fit the width, with zoom by
/// buttons, two fingers or Ctrl + mouse wheel. Lines break as they would on
/// paper, because the text is always laid out at the page's real width and
/// everything is scaled together.
class WordView extends StatefulWidget {
  const WordView(this.doc, {super.key, required this.zoom, required this.onZoom});
  final WordDoc doc;

  /// 1 fits the page to the width.
  final double zoom;
  final ValueChanged<double> onZoom;

  static const minZoom = 0.5, maxZoom = 5.0;

  @override
  State<WordView> createState() => _WordViewState();
}

class _WordViewState extends State<WordView> {
  final _v = ScrollController(), _h = ScrollController();
  final _fingers = <int, Offset>{};
  double _startGap = 0, _startZoom = 1;

  late List<Widget Function(double scale)> _items = _build();

  @override
  void didUpdateWidget(WordView old) {
    super.didUpdateWidget(old);
    if (old.doc != widget.doc) _items = _build();
    if (old.zoom != widget.zoom) {
      // Stay at the same place in the text.
      final r = widget.zoom / old.zoom;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final c in [_v, _h]) {
          if (!mounted || !c.hasClients) continue;
          final p = c.position, half = p.viewportDimension / 2;
          c.jumpTo(((p.pixels + half) * r - half).clamp(0, p.maxScrollExtent));
        }
      });
    }
  }

  @override
  void dispose() {
    _v.dispose();
    _h.dispose();
    super.dispose();
  }

  void _zoomTo(double z) => widget.onZoom(z.clamp(WordView.minZoom, WordView.maxZoom));

  double get _gap {
    final p = _fingers.values.take(2).toList();
    return (p[0] - p[1]).distance;
  }

  void _down(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.touch) return;
    setState(() => _fingers[e.pointer] = e.position);
    if (_fingers.length == 2) {
      _startGap = _gap;
      _startZoom = widget.zoom;
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.position;
    if (_fingers.length == 2 && _startGap > 0) _zoomTo(_startZoom * _gap / _startGap);
  }

  void _up(PointerEvent e) {
    if (_fingers.containsKey(e.pointer)) setState(() => _fingers.remove(e.pointer));
  }

  /// Registered inside the list, so it wins over scrolling.
  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || !HardwareKeyboard.instance.isControlPressed) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) => _zoomTo(widget.zoom * (e.scrollDelta.dy < 0 ? 1.1 : 1 / 1.1)));
  }

  List<Widget Function(double)> _build() {
    final d = widget.doc;
    Widget Function(double) space(double h) =>
        (s) => SizedBox(height: h * s);
    Widget Function(double) block(WordBlock b) =>
        (s) => WordBlockView(b, width: d.textWidth, scale: s);
    return [
      space(24),
      for (final b in d.header) block(b),
      if (d.header.isNotEmpty) space(12),
      for (final (i, b) in d.blocks.indexed)
        // The last break often only ends the file.
        if (b is WordPageBreak) ...[if (i > 0 && i < d.blocks.length - 1) _pageGap] else block(b),
      if (d.footer.isNotEmpty) space(24),
      for (final b in d.footer) block(b),
      space(24),
    ];
  }

  Widget _pageGap(double s) => Builder(
    key: const ValueKey('page-gap'),
    builder: (context) => Column(
      children: [
        SizedBox(height: 28 * s),
        // As wide as the page: cancel the side margins.
        SizedBox(
          height: 12,
          child: OverflowBox(
            maxWidth: double.infinity,
            child: Container(width: widget.doc.pageWidth * s + 2, color: context.fs.surface),
          ),
        ),
        SizedBox(height: 28 * s),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = widget.doc;
    return ColoredBox(
      color: context.fs.surface,
      child: LayoutBuilder(
        builder: (context, box) {
          // A phone has no room for paper margins.
          final narrow = box.maxWidth < 600;
          final side = narrow ? 16.0 : d.marginLeft, end = narrow ? 16.0 : d.marginRight;
          final page = d.textWidth + side + end;
          final fit = math.min((box.maxWidth - (narrow ? 0 : 2 * Space.xl)) / page, 1.4);
          final s = fit * widget.zoom;
          final sheet = page * s;
          return Listener(
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: MediaQuery.withNoTextScaling(
              child: SelectionArea(
                child: Scrollbar(
                  controller: _h,
                  child: SingleChildScrollView(
                    controller: _h,
                    scrollDirection: Axis.horizontal,
                    physics: _fingers.length > 1 ? const NeverScrollableScrollPhysics() : null,
                    child: SizedBox(
                      width: math.max(sheet, box.maxWidth),
                      child: ListView.builder(
                        controller: _v,
                        physics: _fingers.length > 1 ? const NeverScrollableScrollPhysics() : null,
                        padding: EdgeInsets.symmetric(vertical: narrow ? 0 : Space.l),
                        itemCount: _items.length,
                        itemBuilder: (_, i) => Center(
                          child: Listener(
                            onPointerSignal: _wheel,
                            child: Container(
                              width: sheet,
                              color: Colors.white,
                              padding: EdgeInsets.only(left: side * s, right: end * s),
                              child: _items[i](s),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One paragraph or table. [width] is the room it has, in points.
class WordBlockView extends StatelessWidget {
  const WordBlockView(this.block, {super.key, required this.width, required this.scale});
  final WordBlock block;
  final double width, scale;

  @override
  Widget build(BuildContext context) => switch (block) {
    final WordPara p => _ParaView(p, width: width, s: scale),
    final WordTable t => _TableView(t, width: width, s: scale),
    WordPageBreak() => const SizedBox.shrink(),
  };
}

class _ParaView extends StatelessWidget {
  const _ParaView(this.p, {required this.width, required this.s});
  final WordPara p;
  final double width, s;

  TextStyle _style(BuildContext context, WordStyle w) => context.text.bodyMedium!.copyWith(
    color: Color(w.color ?? (_dark(w.back ?? p.back) ? 0xFFFFFFFF : 0xFF000000)),
    backgroundColor: w.back == null ? null : Color(w.back!),
    fontSize: w.size * s * (w.raise == 0 ? 1 : 0.65),
    height: 1.3 * p.line.clamp(0.8, 4),
    letterSpacing: 0,
    fontWeight: w.bold ? FontWeight.w600 : FontWeight.w400,
    fontStyle: w.italic ? FontStyle.italic : FontStyle.normal,
    decoration: TextDecoration.combine([if (w.underline) TextDecoration.underline, if (w.strike) TextDecoration.lineThrough]),
    decorationColor: Color(w.color ?? 0xFF000000),
    fontFeatures: w.raise == 0 ? null : [if (w.raise > 0) const FontFeature.superscripts() else const FontFeature.subscripts()],
  );

  static bool _dark(int? c) => c != null && Color(c).computeLuminance() < 0.2;

  @override
  Widget build(BuildContext context) {
    var items = p.content;
    // With a hanging indent, the number (or whatever comes before the first
    // tab) stands in the margin and all lines start at the same place.
    Widget? hang;
    final hanging = p.firstLine < 0 ? -p.firstLine : 0.0;
    var x = p.left + (p.firstLine > 0 ? p.firstLine : 0);
    if (p.marker != null) {
      hang = Text('${p.marker} ', style: _style(context, p.markerStyle!), softWrap: false);
    } else if (hanging > 0) {
      final cut = _cutAtTab(items);
      if (cut != null) {
        hang = Text.rich(TextSpan(children: _spans(context, cut.$1, 0)), softWrap: false);
        items = cut.$2;
      } else {
        x = p.left;
      }
    }
    final empty = items.isEmpty;
    Widget text = empty
        ? Text(' ', style: _style(context, (size: p.size, bold: false, italic: false, underline: false, strike: false, color: null, back: null, raise: 0)))
        : Text.rich(
            TextSpan(children: [if (p.firstLine > 0 && p.marker == null) _gap(p.firstLine), ..._spans(context, items, x)]),
            textAlign: switch (p.align) {
              WordAlign.left => TextAlign.left,
              WordAlign.center => TextAlign.center,
              WordAlign.right => TextAlign.right,
              WordAlign.justify => TextAlign.justify,
            },
          );
    if (hang != null) {
      text = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: p.align == WordAlign.center ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: hanging * s),
            child: hang,
          ),
          if (p.align == WordAlign.center) Flexible(child: text) else Expanded(child: text),
        ],
      );
    }
    const line = BorderSide(color: Colors.black87);
    final start = math.max(0.0, hang == null ? p.left : p.left - hanging);
    return Padding(
      padding: EdgeInsets.only(
        top: p.before * s,
        bottom: p.after * s,
        left: math.min(start, width * 0.8) * s,
        right: math.max(0.0, math.min(p.right, width * 0.1)) * s,
      ),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: p.back == null ? null : Color(p.back!),
          border: p.lineAbove || p.lineBelow ? Border(top: p.lineAbove ? line : BorderSide.none, bottom: p.lineBelow ? line : BorderSide.none) : null,
        ),
        child: text,
      ),
    );
  }

  WidgetSpan _gap(double w, {String leader = '', WordStyle? style, BuildContext? context}) {
    final size = w * s;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: SizedBox(
        width: size,
        child: leader.isEmpty || style == null || size < 4
            ? null
            : Text(leader * 400, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: _style(context!, style)),
      ),
    );
  }

  /// What stands before the first tab, and what comes after it.
  static (List<WordInline>, List<WordInline>)? _cutAtTab(List<WordInline> items) {
    for (final (i, w) in items.indexed) {
      if (w is! WordText) continue;
      final t = w.text.indexOf('\t');
      if (w.text.substring(0, t < 0 ? w.text.length : t).contains('\n')) return null;
      if (t < 0) continue;
      final before = w.text.substring(0, t), after = w.text.substring(t + 1);
      return ([...items.take(i), if (before.isNotEmpty) WordText(before, w.style)], [if (after.isNotEmpty) WordText(after, w.style), ...items.skip(i + 1)]);
    }
    return null;
  }

  List<InlineSpan> _spans(BuildContext context, List<WordInline> items, double x) {
    // Cut into text, tabs and line breaks. Widths matter only with tabs.
    final bits = <(WordInline, String)>[
      for (final i in items)
        if (i is WordText)
          for (final m in RegExp(r'\t|\n|[^\t\n]+').allMatches(i.text)) (i, m[0]!)
        else
          (i, ''),
    ];
    final tabbed = bits.any((b) => b.$2 == '\t');

    double measure((WordInline, String) b) {
      if (b.$1 case final WordPicture i) return i.width;
      final t = TextPainter(
        text: TextSpan(text: b.$2, style: _style(context, (b.$1 as WordText).style)),
        textDirection: TextDirection.ltr,
      )..layout();
      final w = t.width / s;
      t.dispose();
      return w;
    }

    final edge = width - p.right;
    final out = <InlineSpan>[];
    for (final (n, b) in bits.indexed) {
      switch (b) {
        case (final WordPicture i, _):
          out.add(WidgetSpan(alignment: PlaceholderAlignment.bottom, child: _picture(context, i)));
          x += i.width;
        case (WordText(:final style), '\n'):
          out.add(TextSpan(text: '\n', style: _style(context, style)));
          x = p.left;
        case (WordText(:final style), '\t'):
          final stop = p.tabs.where((t) => t.pos > x + 0.5).firstOrNull ?? (pos: ((x + 0.5) / 36).floor() * 36 + 36.0, kind: TabKind.left, leader: '');
          var target = math.min(stop.pos, edge);
          if (stop.kind != TabKind.left) {
            final after = bits.skip(n + 1).takeWhile((c) => c.$2 != '\t' && c.$2 != '\n').fold<double>(0, (a, c) => a + measure(c));
            // One point to spare, so rounding never wraps the line.
            target -= stop.kind == TabKind.right ? after + 1 : after / 2;
          }
          final gap = math.max(0.0, target - x);
          out.add(_gap(gap, leader: stop.leader, style: style, context: context));
          x += gap;
        case (WordText(:final style), final text):
          out.add(TextSpan(text: text, style: _style(context, style)));
          if (tabbed) {
            x += measure(b);
            final room = edge - p.left;
            if (x > edge && room > 0) x = p.left + (x - p.left) % room;
          }
      }
    }
    return out;
  }

  Widget _picture(BuildContext context, WordPicture i) {
    final missing = Container(
      width: i.width * s,
      height: i.height * s,
      alignment: Alignment.center,
      color: const Color(0xFFEDEDED),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(context.tr('चित्र', 'Picture'), style: context.text.labelSmall?.copyWith(color: Colors.black54)),
        ),
      ),
    );
    return i.bytes == null
        ? missing
        : Image.memory(i.bytes!, width: i.width * s, height: i.height * s, fit: BoxFit.fill, gaplessPlayback: true, errorBuilder: (_, _, _) => missing);
  }
}

class _TableView extends StatelessWidget {
  const _TableView(this.t, {required this.width, required this.s});
  final WordTable t;
  final double width, s;

  @override
  Widget build(BuildContext context) {
    BorderSide side(bool on) => on ? const BorderSide(color: Colors.black87, width: 0.6) : BorderSide.none;
    return Align(
      alignment: switch (t.align) {
        WordAlign.center => Alignment.topCenter,
        WordAlign.right => Alignment.topRight,
        _ => Alignment.topLeft,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in t.rows)
            Padding(
              padding: EdgeInsets.only(left: r.indent * s),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: r.minHeight * s),
                child: IntrinsicHeight(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final c in r.cells)
                        Container(
                          width: c.width * s,
                          padding: EdgeInsets.symmetric(horizontal: math.min(5.4, c.width / 8) * s),
                          decoration: BoxDecoration(
                            color: c.back == null ? null : Color(c.back!),
                            border: Border(top: side(c.sides.top), left: side(c.sides.left), bottom: side(c.sides.bottom), right: side(c.sides.right)),
                          ),
                          child: Column(
                            mainAxisAlignment: c.middle ? MainAxisAlignment.center : MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [for (final b in c.blocks) WordBlockView(b, width: math.max(c.width - 11, 10), scale: s)],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
