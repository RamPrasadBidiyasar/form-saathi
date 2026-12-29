import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'kruti.dart';

// Reads a .docx for viewing: text and its look, lists, tables, pictures,
// header and footer. It is a simple reader, not Word: floating pictures and
// text boxes come in line with the text, and pages break only where the file
// says so. All sizes are in points.

/// Why a file could not be read.
enum WordProblem {
  /// The old binary .doc.
  oldFormat,

  /// Protected with a password.
  locked,

  /// Not a Word file, or damaged.
  broken,
}

class WordReadException implements Exception {
  const WordReadException(this.problem);
  final WordProblem problem;

  @override
  String toString() => 'WordReadException(${problem.name})';
}

class WordDoc {
  const WordDoc({
    required this.blocks,
    this.header = const [],
    this.footer = const [],
    this.pageWidth = 595.3,
    this.marginLeft = 72,
    this.marginRight = 72,
    this.krutiConverted = false,
    this.unknownFont = false,
    this.missingPicture = false,
  });

  final List<WordBlock> blocks, header, footer;
  final double pageWidth, marginLeft, marginRight;

  /// Some text was typed in Kruti Dev and is shown converted.
  final bool krutiConverted;

  /// Some text uses another old Hindi font, which cannot be converted.
  final bool unknownFont;

  /// Some picture is of a kind the app cannot draw (such as WMF).
  final bool missingPicture;

  double get textWidth => pageWidth - marginLeft - marginRight;
}

sealed class WordBlock {
  const WordBlock();
}

class WordPageBreak extends WordBlock {
  const WordPageBreak();
}

enum WordAlign { left, center, right, justify }

enum TabKind { left, center, right }

typedef WordTab = ({double pos, TabKind kind, String leader});

/// The look of a piece of text. A record, so equal looks compare equal.
typedef WordStyle = ({double size, bool bold, bool italic, bool underline, bool strike, int? color, int? back, int raise});

sealed class WordInline {
  const WordInline();
}

/// Text; `\t` is a tab and `\n` a line break.
class WordText extends WordInline {
  const WordText(this.text, this.style);
  final String text;
  final WordStyle style;
}

class WordPicture extends WordInline {
  const WordPicture(this.bytes, this.width, this.height);

  /// Null when the app cannot draw this kind of picture.
  final Uint8List? bytes;
  final double width, height;
}

class WordPara extends WordBlock {
  const WordPara({
    this.content = const [],
    this.align = WordAlign.left,
    this.before = 0,
    this.after = 0,
    this.line = 1,
    this.left = 0,
    this.right = 0,
    this.firstLine = 0,
    this.tabs = const [],
    this.marker,
    this.markerStyle,
    this.size = 11,
    this.lineAbove = false,
    this.lineBelow = false,
    this.back,
  });

  final List<WordInline> content;
  final WordAlign align;
  final double before, after, left, right;

  /// Line spacing as a multiple of single.
  final double line;

  /// Extra indent of the first line; negative for a hanging indent.
  final double firstLine;
  final List<WordTab> tabs;

  /// The number or bullet of a list item.
  final String? marker;
  final WordStyle? markerStyle;

  /// Text size of an empty paragraph.
  final double size;
  final bool lineAbove, lineBelow;
  final int? back;

  String get text => [
    for (final c in content)
      if (c is WordText) c.text,
  ].join();
}

typedef WordSides = ({bool top, bool left, bool bottom, bool right});

class WordCell {
  WordCell(this.blocks, {required this.width, required this.sides, this.back, this.middle = false, this.column = 0, this.continued = false});
  final List<WordBlock> blocks;
  final double width;
  WordSides sides;
  final int? back;

  /// Text sits in the middle of the height.
  final bool middle;
  final int column;

  /// Joined with the cell above.
  final bool continued;
}

class WordRow {
  const WordRow(this.cells, {this.indent = 0, this.minHeight = 0});
  final List<WordCell> cells;
  final double indent, minHeight;
}

class WordTable extends WordBlock {
  const WordTable(this.rows, {this.align = WordAlign.left});
  final List<WordRow> rows;
  final WordAlign align;
}

/// Reads the Word file at [path] away from the UI thread.
/// Throws [WordReadException].
Future<WordDoc> readWordFile(String path) => Isolate.run(() => parseDocx(File(path).readAsBytesSync()));

WordDoc parseDocx(Uint8List bytes) {
  // Old .doc files and password-protected .docx files share one container.
  const ole = [0xD0, 0xCF, 0x11, 0xE0];
  if (bytes.length > 8 && [for (var i = 0; i < 4; i++) bytes[i] == ole[i]].every((x) => x)) {
    final locked = latin1.decode(bytes).contains('EncryptedPackage'.split('').join('\x00'));
    throw WordReadException(locked ? WordProblem.locked : WordProblem.oldFormat);
  }
  try {
    return _Reader(ZipDecoder().decodeBytes(bytes)).read();
  } catch (_) {
    throw const WordReadException(WordProblem.broken);
  }
}

// ------------------------------------------------------------ xml help

extension on XmlElement {
  Iterable<XmlElement> all(String name) => childElements.where((e) => e.localName == name);

  XmlElement? one(String name) {
    for (final e in childElements) {
      if (e.localName == name) return e;
    }
    return null;
  }

  String? attr(String name) {
    for (final a in attributes) {
      if (a.localName == name) return a.value;
    }
    return null;
  }

  String? val(String name) => one(name)?.attr('val');

  /// An on/off setting: absent, on, or explicitly off.
  bool? flag(String name) {
    final e = one(name);
    if (e == null) return null;
    return !const ['0', 'false', 'off', 'none'].contains(e.attr('val'));
  }

  XmlElement? deep(String name) {
    for (final e in descendantElements) {
      if (e.localName == name) return e;
    }
    return null;
  }
}

/// Twentieths of a point to points.
double? _tw(String? s) {
  final v = double.tryParse(s ?? '');
  return v == null ? null : v / 20;
}

int? _hex(String? s) => s != null && s.length == 6 ? int.tryParse('FF$s', radix: 16) : null;

const _highlights = {
  'yellow': 0xFFFFFF00,
  'green': 0xFF00FF00,
  'cyan': 0xFF00FFFF,
  'magenta': 0xFFFF00FF,
  'blue': 0xFF0000FF,
  'red': 0xFFFF0000,
  'darkBlue': 0xFF000080,
  'darkCyan': 0xFF008080,
  'darkGreen': 0xFF008000,
  'darkMagenta': 0xFF800080,
  'darkRed': 0xFF800000,
  'darkYellow': 0xFF808000,
  'darkGray': 0xFF808080,
  'lightGray': 0xFFC0C0C0,
  'black': 0xFF000000,
};

// ---------------------------------------------------------- properties

/// Text settings where null means "not set here".
class _Run {
  String? font;
  double? size, sizeCs;
  bool? bold, boldCs, italic, underline, strike, caps, hidden;
  int? color, back;
  int? raise;

  _Run copy() => _Run()..add(this);

  void add(_Run o) {
    font = o.font ?? font;
    // A size set for one script only must not leave an inherited one behind.
    size = o.size ?? size;
    sizeCs = o.sizeCs ?? sizeCs;
    bold = o.bold ?? bold;
    boldCs = o.boldCs ?? boldCs;
    italic = o.italic ?? italic;
    underline = o.underline ?? underline;
    strike = o.strike ?? strike;
    caps = o.caps ?? caps;
    hidden = o.hidden ?? hidden;
    color = o.color ?? color;
    back = o.back ?? back;
    raise = o.raise ?? raise;
  }

  void read(XmlElement? r) {
    if (r == null) return;
    final f = r.one('rFonts');
    final theme = f?.attr('asciiTheme') ?? f?.attr('hAnsiTheme');
    font = theme != null ? '' : (f?.attr('ascii') ?? f?.attr('hAnsi') ?? font);
    double? half(String name) {
      final v = double.tryParse(r.val(name) ?? '');
      return v == null ? null : v / 2;
    }

    size = half('sz') ?? size;
    sizeCs = half('szCs') ?? sizeCs;
    bold = r.flag('b') ?? bold;
    boldCs = r.flag('bCs') ?? boldCs;
    italic = r.flag('i') ?? italic;
    underline = r.flag('u') ?? underline;
    strike = r.flag('strike') ?? r.flag('dstrike') ?? strike;
    caps = r.flag('caps') ?? caps;
    hidden = r.flag('vanish') ?? hidden;
    color = _hex(r.val('color')) ?? color;
    back = _highlights[r.val('highlight')] ?? _hex(r.one('shd')?.attr('fill')) ?? back;
    raise = switch (r.val('vertAlign')) {
      'superscript' => 1,
      'subscript' => -1,
      'baseline' => 0,
      _ => raise,
    };
  }

  /// Word keeps separate size and bold for Hindi ("complex script") text.
  WordStyle style({bool hindi = false}) => (
    size: (hindi ? sizeCs ?? size : size) ?? 10,
    bold: (hindi ? boldCs ?? bold : bold) ?? false,
    italic: italic ?? false,
    underline: underline ?? false,
    strike: strike ?? false,
    color: color,
    back: back,
    raise: raise ?? 0,
  );
}

class _Para {
  String? align;
  double? before, after, line, left, right, firstLine;
  bool? contextual, pageBefore, lineAbove, lineBelow;
  int? back;
  String? numId;
  int? level;
  Map<double, WordTab> tabs = {};

  void read(XmlElement? p) {
    if (p == null) return;
    align = p.val('jc') ?? align;
    final s = p.one('spacing');
    if (s != null) {
      before = _tw(s.attr('before')) ?? before;
      after = _tw(s.attr('after')) ?? after;
      final l = double.tryParse(s.attr('line') ?? '');
      if (l != null) line = (s.attr('lineRule') ?? 'auto') == 'auto' ? l / 240 : 1;
    }
    indent(p.one('ind'));
    contextual = p.flag('contextualSpacing') ?? contextual;
    pageBefore = p.flag('pageBreakBefore') ?? pageBefore;
    back = _hex(p.one('shd')?.attr('fill')) ?? back;
    final b = p.one('pBdr');
    if (b != null) {
      lineAbove = _border(b.one('top')) ?? lineAbove;
      lineBelow = _border(b.one('bottom')) ?? lineBelow;
    }
    final n = p.one('numPr');
    if (n != null) {
      numId = n.val('numId') ?? numId;
      level = int.tryParse(n.val('ilvl') ?? '') ?? level;
    }
    for (final t in p.one('tabs')?.all('tab') ?? const <XmlElement>[]) {
      final pos = _tw(t.attr('pos'));
      if (pos == null) continue;
      switch (t.attr('val')) {
        case 'clear':
          tabs.remove(pos);
        case 'bar':
          break;
        case final v:
          tabs[pos] = (
            pos: pos,
            kind: switch (v) {
              'right' || 'end' || 'decimal' => TabKind.right,
              'center' => TabKind.center,
              _ => TabKind.left,
            },
            leader: switch (t.attr('leader')) {
              'dot' || 'middleDot' => '.',
              'underscore' || 'heavy' => '_',
              'hyphen' => '-',
              _ => '',
            },
          );
      }
    }
  }

  void indent(XmlElement? i) {
    if (i == null) return;
    left = _tw(i.attr('left') ?? i.attr('start')) ?? left;
    right = _tw(i.attr('right') ?? i.attr('end')) ?? right;
    final hang = _tw(i.attr('hanging'));
    firstLine = hang != null ? -hang : _tw(i.attr('firstLine')) ?? firstLine;
  }
}

/// True for a line, false for "none", null when not set.
bool? _border(XmlElement? e) => e == null ? null : !const ['none', 'nil'].contains(e.attr('val'));

class _Level {
  _Level(XmlElement e) : format = e.val('numFmt') ?? 'decimal', text = e.val('lvlText') ?? '', start = int.tryParse(e.val('start') ?? '') ?? 1, xml = e;
  final String format, text;
  final int start;
  final XmlElement xml;
}

// -------------------------------------------------------------- reader

class _Reader {
  _Reader(this.zip);
  final Archive zip;

  final _styles = <String, XmlElement>{};
  XmlElement? _defaults;
  String? _defaultPara;
  final _levels = <String, List<_Level>>{}; // by numId
  final _counterKey = <String, String>{}; // numId → list it counts with
  final _starts = <String, Map<int, int>>{};
  final _counts = <String, List<int?>>{};
  var _rels = <String, String>{};
  bool _kruti = false, _unknownFont = false, _missingPicture = false;

  XmlElement? _xml(String path) {
    final f = zip.findFile(path);
    return f == null ? null : XmlDocument.parse(utf8.decode(f.content, allowMalformed: true)).rootElement;
  }

  /// Links of one part of the file (to its pictures, header and footer).
  Map<String, String> _relsOf(String part) {
    final cut = part.lastIndexOf('/');
    final dir = part.substring(0, cut + 1);
    final root = _xml('${dir}_rels/${part.substring(cut + 1)}.rels');
    return {
      for (final r in root?.childElements ?? const <XmlElement>[])
        if (r.attr('TargetMode') != 'External')
          r.attr('Id') ?? '': (r.attr('Target') ?? '').startsWith('/') ? r.attr('Target')!.substring(1) : Uri.parse(dir).resolve(r.attr('Target') ?? '').path,
    };
  }

  WordDoc read() {
    var main = 'word/document.xml';
    for (final r in _xml('_rels/.rels')?.childElements ?? const <XmlElement>[]) {
      if ((r.attr('Type') ?? '').endsWith('/officeDocument')) main = (r.attr('Target') ?? main).replaceFirst(RegExp('^/'), '');
    }
    final body = _xml(main)!.one('body')!;
    final rels = _rels = _relsOf(main);
    String part(String type, String fallback) => rels.values.firstWhere((t) => t.endsWith('/$type.xml'), orElse: () => fallback);
    _readStyles(_xml(part('styles', 'word/styles.xml')));
    _readNumbering(_xml(part('numbering', 'word/numbering.xml')));

    final sect = body.one('sectPr') ?? body.deep('sectPr');
    final size = sect?.one('pgSz'), margin = sect?.one('pgMar');
    final width = _tw(size?.attr('w')) ?? 595.3;
    var left = _tw(margin?.attr('left') ?? margin?.attr('start')) ?? 72, right = _tw(margin?.attr('right') ?? margin?.attr('end')) ?? 72;
    if (width - left - right < 100) left = right = 36;
    final textWidth = width - left - right;

    final blocks = _blocks(body, textWidth, _Run());

    List<WordBlock> edge(String kind) {
      final all = [
        for (final s in [?sect, ...body.descendantElements.where((e) => e.localName == 'sectPr')]) ...s.all('${kind}Reference'),
      ];
      XmlElement? pick(String type) => all.where((e) => (e.attr('type') ?? 'default') == type).firstOrNull;
      final ref = ((sect?.flag('titlePg') ?? false) ? pick('first') : null) ?? pick('default');
      final path = rels[ref?.attr('id')];
      final root = path == null ? null : _xml(path);
      if (root == null) return const [];
      _rels = _relsOf(path!);
      final out = _blocks(root, textWidth, _Run());
      _rels = rels;
      return out.every((b) => b is WordPara && b.content.every((c) => c is WordText && c.text.trim().isEmpty)) ? const [] : out;
    }

    final header = edge('header'), footer = edge('footer');
    return WordDoc(
      blocks: blocks,
      header: header,
      footer: footer,
      pageWidth: width,
      marginLeft: left,
      marginRight: right,
      krutiConverted: _kruti,
      unknownFont: _unknownFont,
      missingPicture: _missingPicture,
    );
  }

  void _readStyles(XmlElement? root) {
    if (root == null) return;
    _defaults = root.one('docDefaults');
    for (final s in root.all('style')) {
      final id = s.attr('styleId');
      if (id == null) continue;
      _styles[id] = s;
      if (s.attr('type') == 'paragraph' && const ['1', 'true'].contains(s.attr('default'))) _defaultPara = id;
    }
  }

  void _readNumbering(XmlElement? root) {
    if (root == null) return;
    final abstract = {for (final a in root.all('abstractNum')) a.attr('abstractNumId'): a};
    for (final n in root.all('num')) {
      final id = n.attr('numId'), aid = n.val('abstractNumId');
      if (id == null || abstract[aid] == null) continue;
      final byLevel = {for (final l in abstract[aid]!.all('lvl')) int.tryParse(l.attr('ilvl') ?? '') ?? 0: _Level(l)};
      final starts = <int, int>{};
      for (final o in n.all('lvlOverride')) {
        final i = int.tryParse(o.attr('ilvl') ?? '') ?? 0;
        if (o.one('lvl') != null) byLevel[i] = _Level(o.one('lvl')!);
        final s = int.tryParse(o.val('startOverride') ?? '');
        if (s != null) starts[i] = s;
      }
      _levels[id] = [
        for (var i = 0; i < 9; i++)
          if (byLevel[i] != null) byLevel[i]!,
      ];
      _starts[id] = starts;
      _counterKey[id] = starts.isEmpty ? 'a$aid' : 'n$id';
    }
  }

  /// A style and the ones it is based on, the most basic first.
  List<XmlElement> _chain(String? id) {
    final out = <XmlElement>[];
    var s = _styles[id];
    while (s != null && !out.contains(s)) {
      out.insert(0, s);
      s = _styles[s.val('basedOn')];
    }
    return out;
  }

  // ---------------------------------------------------------- blocks

  List<WordBlock> _blocks(XmlElement parent, double width, _Run tableRun) {
    final out = <WordBlock>[];
    String? lastStyle;
    var lastContextual = false;
    void walk(XmlElement parent) {
      for (final e in parent.childElements) {
        switch (e.localName) {
          case 'p':
            final style = e.one('pPr')?.val('pStyle') ?? _defaultPara;
            final p = _paraProps(e, style);
            final joined = (p.contextual ?? false) && lastContextual && style == lastStyle;
            if (joined) {
              // "Don't add space between paragraphs of the same style."
              p.before = 0;
              if (out.lastOrNull case final WordPara last) out[out.length - 1] = _without(last);
            }
            out.addAll(_paragraph(e, p, style, width, tableRun));
            lastStyle = style;
            lastContextual = p.contextual ?? false;
          case 'tbl':
            out.add(_table(e, width));
            lastStyle = null;
          case 'sdt':
            if (e.one('sdtContent') case final c?) walk(c);
          case 'ins' || 'customXml' || 'smartTag':
            walk(e);
          case 'AlternateContent':
            if (e.one('Choice') ?? e.one('Fallback') case final c?) walk(c);
        }
      }
    }

    walk(parent);
    return out;
  }

  WordPara _without(WordPara p) => WordPara(
    content: p.content,
    align: p.align,
    before: p.before,
    line: p.line,
    left: p.left,
    right: p.right,
    firstLine: p.firstLine,
    tabs: p.tabs,
    marker: p.marker,
    markerStyle: p.markerStyle,
    size: p.size,
    lineAbove: p.lineAbove,
    lineBelow: p.lineBelow,
    back: p.back,
  );

  _Para _paraProps(XmlElement e, String? style) {
    final p = _Para()..read(_defaults?.one('pPrDefault')?.one('pPr'));
    final chain = [for (final s in _chain(style)) s.one('pPr')];
    final own = e.one('pPr');
    // The list's own indent sits between the style that names the list and
    // whatever is set after it.
    for (final x in [...chain, own]) {
      if (x?.one('numPr') != null) {
        final n = _Para()
          ..numId = p.numId
          ..level = p.level
          ..read(x);
        p.indent(_level(n.numId, n.level)?.xml.one('pPr')?.one('ind'));
      }
      p.read(x);
    }
    return p;
  }

  _Level? _level(String? numId, int? level) {
    final l = _levels[numId];
    final i = level ?? 0;
    return l == null || i >= l.length ? null : l[i];
  }

  List<WordBlock> _paragraph(XmlElement e, _Para p, String? style, double width, _Run tableRun) {
    final base = _Run()..read(_defaults?.one('rPrDefault')?.one('rPr'));
    base.add(tableRun);
    for (final s in _chain(style)) {
      base.read(s.one('rPr'));
    }
    final mark = base.copy()..read(e.one('pPr')?.one('rPr'));

    String? marker;
    WordStyle? markerStyle;
    if (_level(p.numId, p.level) case final level?) {
      marker = _marker(p.numId!, p.level ?? 0, level);
      final r = mark.copy();
      final fontBefore = r.font;
      r.read(level.xml.one('rPr'));
      if (_isKruti(r.font ?? fontBefore) && level.format != 'bullet') marker = krutiToUnicode(marker);
      markerStyle = r.style(hindi: _hindi.hasMatch(marker));
    }

    // Pieces of the paragraph, cut where a page break sits inside it.
    final parts = <List<WordInline>>[[]];
    final boxes = <WordBlock>[];
    _Collect(this, base, parts, boxes, width).walk(e);

    WordPara make(int i) => WordPara(
      content: _finish(parts[i]),
      align: switch (p.align) {
        'center' => WordAlign.center,
        'right' || 'end' => WordAlign.right,
        'both' || 'distribute' => WordAlign.justify,
        _ => WordAlign.left,
      },
      before: i == 0 ? p.before ?? 0 : 0,
      after: i == parts.length - 1 ? p.after ?? 0 : 0,
      line: p.line ?? 1,
      left: p.left ?? 0,
      right: p.right ?? 0,
      firstLine: i == 0 ? p.firstLine ?? 0 : 0,
      tabs: p.tabs.values.toList()..sort((a, b) => a.pos.compareTo(b.pos)),
      marker: i == 0 ? marker : null,
      markerStyle: markerStyle,
      size: mark.style().size,
      lineAbove: p.lineAbove ?? false,
      lineBelow: p.lineBelow ?? false,
      back: p.back,
    );

    final sect = e.one('pPr')?.one('sectPr');
    return [
      if (p.pageBefore ?? false) const WordPageBreak(),
      for (var i = 0; i < parts.length; i++) ...[
        if (i > 0) const WordPageBreak(),
        // A paragraph that only holds a page break adds no empty lines.
        if (parts.length == 1 || parts[i].isNotEmpty) make(i),
      ],
      ...boxes,
      if (sect != null && sect.val('type') != 'continuous') const WordPageBreak(),
    ];
  }

  /// Joins neighbouring text of one look, then turns Kruti Dev into Unicode.
  /// Joining comes first: Kruti Dev types ि before its letter and the reph
  /// after it, and Word may cut a word anywhere.
  List<WordInline> _finish(List<WordInline> items) {
    final out = <WordInline>[];
    for (final i in items) {
      final last = out.lastOrNull;
      if (i is _Raw && last is _Raw && last.style == i.style && last.kruti == i.kruti) {
        out.last = _Raw(last.text + i.text, i.style, i.kruti);
      } else {
        out.add(i);
      }
    }
    return [
      for (final i in out)
        if (i is _Raw && i.kruti) WordText(_fromKruti(i.text), _smaller(i.style)) else if (i is _Raw) WordText(i.text, i.style) else i,
    ];
  }

  String _fromKruti(String s) {
    _kruti = true;
    return s.splitMapJoin(RegExp(r'[\t\n]'), onNonMatch: krutiToUnicode);
  }

  /// Kruti Dev letters are drawn small, so it is typed about a fifth larger.
  WordStyle _smaller(WordStyle s) =>
      (size: s.size * 0.8, bold: s.bold, italic: s.italic, underline: s.underline, strike: s.strike, color: s.color, back: s.back, raise: s.raise);

  String _marker(String numId, int level, _Level l) {
    if (l.format == 'bullet') return l.text.isEmpty ? '' : _symbols(l.text, 'symbol');
    final counts = _counts.putIfAbsent(_counterKey[numId]!, () => List.filled(9, null));
    int start(int i) => _starts[numId]?[i] ?? _level(numId, i)?.start ?? 1;
    counts[level] = (counts[level] ?? start(level) - 1) + 1;
    for (var i = level + 1; i < 9; i++) {
      counts[i] = null;
    }
    return l.text.replaceAllMapped(RegExp(r'%(\d)'), (m) {
      final i = int.parse(m[1]!) - 1;
      return _number(counts[i] ??= start(i), _level(numId, i)?.format ?? 'decimal');
    });
  }

  // ----------------------------------------------------------- table

  WordTable _table(XmlElement t, double width) {
    final pr = t.one('tblPr');
    final chain = _chain(pr?.val('tblStyle'));
    final borders = <String, bool>{};
    final run = _Run();
    for (final b in [for (final s in chain) s.one('tblPr')?.one('tblBorders'), pr?.one('tblBorders')]) {
      for (final e in b?.childElements ?? const <XmlElement>[]) {
        final side = switch (e.localName) {
          'start' => 'left',
          'end' => 'right',
          final n => n,
        };
        borders[side] = _border(e)!;
      }
    }
    for (final s in chain) {
      run.read(s.one('rPr'));
    }

    Iterable<XmlElement> inside(XmlElement e, String name) sync* {
      for (final c in e.childElements) {
        if (c.localName == name) yield c;
        if (c.localName == 'sdt') yield* inside(c.one('sdtContent') ?? c, name);
        if (c.localName == 'ins' || c.localName == 'customXml') yield* inside(c, name);
      }
    }

    final trs = inside(t, 'tr').toList();
    int span(XmlElement tc) => math.max(1, int.tryParse(tc.one('tcPr')?.val('gridSpan') ?? '') ?? 1);
    int skip(XmlElement tr) => int.tryParse(tr.one('trPr')?.val('gridBefore') ?? '') ?? 0;
    var grid = [for (final c in t.one('tblGrid')?.all('gridCol') ?? const <XmlElement>[]) _tw(c.attr('w')) ?? 0.0];
    final columns = trs.fold<int>(0, (m, tr) => math.max(m, skip(tr) + inside(tr, 'tc').fold<int>(0, (n, tc) => n + span(tc))));
    if (grid.length < columns || grid.any((w) => w <= 0)) {
      // No usable grid: take the widths of a row with one cell per column.
      final row = trs.where((tr) => inside(tr, 'tc').length == columns).firstOrNull;
      final w = [
        for (final tc in row == null ? const <XmlElement>[] : inside(row, 'tc'))
          tc.one('tcPr')?.one('tcW')?.attr('type') == 'dxa' ? _tw(tc.one('tcPr')?.one('tcW')?.attr('w')) ?? 0.0 : 0.0,
      ];
      grid = w.isNotEmpty && w.every((x) => x > 0) ? w : List.filled(math.max(columns, 1), width / math.max(columns, 1));
    }
    final total = grid.fold<double>(0, (a, b) => a + b);
    if (total > width) grid = [for (final w in grid) w * width / total];

    final rows = <WordRow>[];
    for (final (ri, tr) in trs.indexed) {
      var col = skip(tr);
      final indent = grid.take(col).fold<double>(0, (a, b) => a + b);
      final cells = <WordCell>[];
      for (final tc in inside(tr, 'tc')) {
        final p = tc.one('tcPr');
        final n = span(tc);
        final w = grid.skip(col).take(n).fold<double>(0, (a, b) => a + b);
        final own = p?.one('tcBorders');
        bool side(String name, String other, String fallback) => _border(own?.one(name) ?? own?.one(other)) ?? borders[fallback] ?? false;
        final merge = p?.one('vMerge');
        final continued = merge != null && merge.attr('val') != 'restart';
        cells.add(
          WordCell(
            continued ? const [] : _blocks(tc, math.max(w - 11, 10), run),
            width: w,
            back: _hex(p?.one('shd')?.attr('fill')),
            middle: p?.val('vAlign') == 'center',
            column: col,
            continued: continued,
            sides: (
              top: !continued && side('top', 'top', ri == 0 ? 'top' : 'insideH'),
              left: side('left', 'start', col == 0 ? 'left' : 'insideV'),
              bottom: side('bottom', 'bottom', ri == trs.length - 1 ? 'bottom' : 'insideH'),
              right: side('right', 'end', col + n >= grid.length ? 'right' : 'insideV'),
            ),
          ),
        );
        if (continued) {
          for (final above in rows.lastOrNull?.cells ?? const <WordCell>[]) {
            final s = above.sides;
            if (above.column == col) above.sides = (top: s.top, left: s.left, bottom: false, right: s.right);
          }
        }
        col += n;
      }
      rows.add(WordRow(cells, indent: indent, minHeight: _tw(tr.one('trPr')?.val('trHeight')) ?? 0));
    }
    return WordTable(
      rows,
      align: switch (pr?.val('jc')) {
        'center' => WordAlign.center,
        'right' || 'end' => WordAlign.right,
        _ => WordAlign.left,
      },
    );
  }

  // --------------------------------------------------------- picture

  WordPicture? _picture(XmlElement e, double maxWidth) {
    String? id;
    double? w, h;
    if (e.localName == 'drawing') {
      id = e.deep('blip')?.attr('embed');
      final x = e.deep('extent');
      w = double.tryParse(x?.attr('cx') ?? '')?.let((v) => v / 12700);
      h = double.tryParse(x?.attr('cy') ?? '')?.let((v) => v / 12700);
    } else {
      final data = e.deep('imagedata');
      id = data?.attr('id');
      final css = (data?.parentElement?.attr('style') ?? '').split(';');
      double? size(String name) {
        for (final c in css) {
          final m = RegExp('^\\s*$name:\\s*([\\d.]+)(pt|in|px)?').firstMatch(c);
          if (m != null) return double.parse(m[1]!) * (m[2] == 'in' ? 72 : (m[2] == 'px' ? 0.75 : 1));
        }
        return null;
      }

      w = size('width');
      h = size('height');
    }
    final path = _rels[id];
    if (path == null) return null;
    w = w == null || w <= 0 ? 100 : w;
    h = h == null || h <= 0 ? 100 : h;
    if (w > maxWidth) {
      h = h * maxWidth / w;
      w = maxWidth;
    }
    final ok = RegExp(r'\.(png|jpe?g|gif|bmp|webp)$', caseSensitive: false).hasMatch(path);
    final file = ok ? zip.findFile(path) : null;
    if (file == null) _missingPicture = true;
    return WordPicture(file == null ? null : Uint8List.fromList(file.content), w, h);
  }
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

/// Text before neighbouring pieces are joined and Kruti Dev is converted.
class _Raw extends WordText {
  const _Raw(super.text, super.style, this.kruti);
  final bool kruti;
}

/// Walks the insides of one paragraph in reading order.
class _Collect {
  _Collect(this.r, this.base, this.parts, this.boxes, this.width);
  final _Reader r;
  final _Run base;
  final List<List<WordInline>> parts;
  final List<WordBlock> boxes;
  final double width;

  void walk(XmlElement parent) {
    for (final e in parent.childElements) {
      switch (e.localName) {
        case 'r':
          _run(e);
        case 'sdt':
          if (e.one('sdtContent') case final c?) walk(c);
        case 'hyperlink' || 'ins' || 'moveTo' || 'smartTag' || 'fldSimple' || 'customXml' || 'dir' || 'bdo':
          walk(e);
        case 'oMath' || 'oMathPara':
          final text = [
            for (final t in e.descendantElements)
              if (t.localName == 't') t.innerText,
          ].join();
          parts.last.add(_Raw(text, base.style(), false));
      }
    }
  }

  void _run(XmlElement e) {
    final rp = e.one('rPr');
    final p = base.copy();
    for (final s in r._chain(rp?.val('rStyle'))) {
      p.read(s.one('rPr'));
    }
    p.read(rp);
    if (p.hidden ?? false) return;
    _content(e, p);
  }

  void _content(XmlElement e, _Run p) {
    for (final c in e.childElements) {
      switch (c.localName) {
        case 't':
          _text(c.innerText, p);
        case 'tab' || 'ptab':
          _text('\t', p);
        case 'cr':
          _text('\n', p);
        case 'br':
          if (c.attr('type') == 'page') {
            parts.add([]);
          } else {
            _text('\n', p);
          }
        case 'noBreakHyphen':
          _text(_isKruti(p.font) ? '&' : '-', p);
        case 'sym':
          final code = int.tryParse(c.attr('char') ?? '', radix: 16);
          if (code != null) parts.last.add(_Raw(_symbols(String.fromCharCode(code), c.attr('font') ?? ''), p.style(), false));
        case 'fldChar':
          final box = c.one('ffData')?.one('checkBox');
          if (box != null) parts.last.add(_Raw((box.flag('checked') ?? box.flag('default') ?? false) ? '☑' : '☐', p.style(), false));
        case 'AlternateContent':
          // The same thing twice, for new and old Word; take one.
          if (c.one('Choice') ?? c.one('Fallback') case final x?) _content(x, p);
        case 'drawing' || 'pict' || 'object':
          final box = c.deep('txbxContent');
          if (box != null) {
            for (final b in c.descendantElements.where((x) => x.localName == 'txbxContent')) {
              boxes.addAll(r._blocks(b, width, _Run()));
            }
          } else if (r._picture(c, width) case final pic?) {
            parts.last.add(pic);
          }
      }
    }
  }

  void _text(String s, _Run p) {
    if (s.isEmpty) return;
    final font = (p.font ?? '').toLowerCase();
    if (font.contains('wingdings') || font == 'symbol') {
      parts.last.add(_Raw(_symbols(s, font), p.style(), false));
      return;
    }
    final hindi = _hindi.hasMatch(s);
    final kruti = _isKruti(font) && !hindi;
    if (!kruti && !hindi && s.trim().isNotEmpty && _otherOldFont.hasMatch(font)) r._unknownFont = true;
    // Capitals would turn Kruti Dev into other letters.
    parts.last.add(_Raw((p.caps ?? false) && !kruti ? s.toUpperCase() : s, p.style(hindi: hindi), kruti));
  }
}

final _hindi = RegExp(r'[\u0900-\u097F]');

/// Fonts with the Kruti Dev keyboard: DevLys shares it.
bool _isKruti(String? font) => RegExp(r'kruti|krutidev|devlys', caseSensitive: false).hasMatch(font ?? '');

/// Other old Hindi fonts, each with its own layout.
final _otherOldFont = RegExp(r'chanakya|shusha|shivaji|aps-|gandhi|bhaskar|naidunia|agra|richa|susha|dv-?tt|dvb|shree-?dev|walkman');

/// Letters of the symbol fonts, as Unicode.
String _symbols(String s, String font) {
  const wing = {
    0xFC: '✓',
    0xFB: '✗',
    0xA8: '☐',
    0x6F: '☐',
    0xFE: '☑',
    0xFD: '☒',
    0x52: '☐',
    0xA7: '▪',
    0x6E: '■',
    0x71: '❑',
    0x76: '❖',
    0xD8: '➢',
    0xE0: '→',
    0xF0: '⇨',
    0x6C: '●', //
  };
  return String.fromCharCodes(
    s.runes.expand((c) {
      final private = c >= 0xF000 && c <= 0xF0FF;
      final code = private ? c - 0xF000 : c;
      if (font.toLowerCase().contains('wingdings') || private) return (wing[code] ?? (code == 0x20 ? ' ' : '•')).runes;
      return code == 0xB7 ? '•'.runes : (code == 0x6F && s.length == 1 && font == 'symbol' ? '○'.runes : [c]);
    }),
  );
}

String _number(int n, String format) {
  String letters(List<String> of) {
    if (n < 1) return '$n';
    return of[(n - 1) % of.length] * ((n - 1) ~/ of.length + 1);
  }

  switch (format) {
    case 'none':
      return '';
    case 'lowerLetter':
      return letters('abcdefghijklmnopqrstuvwxyz'.split(''));
    case 'upperLetter':
      return letters('ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''));
    case 'lowerRoman':
      return _roman(n);
    case 'upperRoman':
      return _roman(n).toUpperCase();
    case 'decimalZero':
      return '$n'.padLeft(2, '0');
    case 'hindiNumbers':
      return String.fromCharCodes('$n'.codeUnits.map((c) => c - 0x30 + 0x0966));
    case 'hindiVowels':
      return letters('अ आ इ ई उ ऊ ऋ ए ऐ ओ औ'.split(' '));
    case 'hindiConsonants':
      return letters('क ख ग घ ङ च छ ज झ ञ ट ठ ड ढ ण त थ द ध न प फ ब भ म य र ल व श ष स ह'.split(' '));
    default:
      return '$n';
  }
}

String _roman(int n) {
  if (n < 1 || n > 3999) return '$n';
  const parts = [
    (1000, 'm'),
    (900, 'cm'),
    (500, 'd'),
    (400, 'cd'),
    (100, 'c'),
    (90, 'xc'),
    (50, 'l'),
    (40, 'xl'),
    (10, 'x'),
    (9, 'ix'),
    (5, 'v'),
    (4, 'iv'),
    (1, 'i'),
  ];
  final out = StringBuffer();
  for (final (v, s) in parts) {
    while (n >= v) {
      out.write(s);
      n -= v;
    }
  }
  return out.toString();
}
