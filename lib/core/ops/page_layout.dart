import 'dart:math' as math;

import 'ocr.dart';

/// A read page set out as text: a blank line between paragraphs, " | "
/// between the cells of a table row, and a wide gap between two things at
/// either end of a line.
class PageText {
  const PageText(this.text, this.leftOut);
  final String text;

  /// Stamp-paper print, seals and signatures that are not in [text].
  final List<String> leftOut;
}

/// A line with the tilt of the page taken out of its height.
class _Item {
  _Item(this.line, double slope) : y = line.box.center.dy - slope * line.box.center.dx;
  final OcrLine line;
  final double y;

  String get text => line.text.trim();
  double get left => line.box.left;
  double get right => line.box.right;
  double get width => line.box.width;
}

typedef _Span = (double, double);

double _median(Iterable<double> v) {
  final s = [...v]..sort();
  return s.isEmpty ? 0 : s[s.length ~/ 2];
}

/// Sets out [lines] the way they stand on the page.
PageText layoutPage(List<OcrLine> lines) {
  final found = [
    for (final l in lines)
      if (l.text.trim().isNotEmpty) l,
  ];
  if (found.isEmpty) return const PageText('', []);
  final widest = found.map((l) => l.box.width).reduce(math.max);
  // Long lines tell the tilt of the page; short ones are too rough.
  final tilt = _median([
    for (final l in found)
      if (l.angle != null && l.box.width > widest * 0.4) l.angle!,
  ]);
  final slope = math.tan(tilt * math.pi / 180);
  final items = [for (final l in found) _Item(l, slope)]..sort((a, b) => a.y.compareTo(b.y));

  final noise = _stampPrint(items)..addAll(items.where((i) => _isSeal(i, tilt)));
  final kept = [
    for (final i in items)
      if (!noise.contains(i)) i,
  ];
  if (kept.isEmpty) return PageText('', [for (final i in items) i.text]);

  // A long tilted line has a tall box, so short lines give the letter height.
  final h = _median(kept.map((i) => math.max(8, i.line.box.height - i.width * slope.abs())));
  return PageText(_write(_rows(kept, h), h), [
    for (final i in items)
      if (noise.contains(i)) i.text,
  ]);
}

/// The printed top of a stamp paper, down to its "non judicial" line, and
/// the serial number beside the text.
Set<_Item> _stampPrint(List<_Item> items) {
  final mark = RegExp(r'NON\s*JUDICIAL|गैर\s*न्यायिक', caseSensitive: false);
  final last = items.lastIndexWhere((i) => mark.hasMatch(i.text));
  if (last < 0 || items.length - last < 4) return {};
  final top = items.first.y, end = items.last.y;
  if (items[last].y > top + (end - top) * 0.6) return {};
  final serial = RegExp(r'^[A-Z]{1,2}\s?\d{5,6}$');
  return {...items.take(last + 1), ...items.where((i) => serial.hasMatch(i.text))};
}

/// Seals and signatures are put on by hand, so they stand at another tilt
/// than the print. The angle of a very short line is less certain.
bool _isSeal(_Item i, double tilt) {
  final a = i.line.angle;
  if (a == null || i.text.length > 30) return false;
  return (a - tilt).abs() > (i.text.length < 5 ? 10 : 3);
}

/// Items at the same height, top to bottom, each row left to right.
List<List<_Item>> _rows(List<_Item> items, double h) {
  final rows = <List<_Item>>[];
  for (final i in items) {
    if (rows.isNotEmpty &&
        i.y - _median(rows.last.map((x) => x.y)) < h * 0.5 &&
        rows.last.every((x) => i.left >= x.right - h * 0.5 || i.right <= x.left + h * 0.5)) {
      rows.last.add(i);
    } else {
      rows.add([i]);
    }
  }
  for (final r in rows) {
    r.sort((a, b) => a.left.compareTo(b.left));
  }
  return rows;
}

String _write(List<List<_Item>> rows, double h) {
  final all = rows.expand((r) => r);
  final left = all.map((i) => i.left).reduce(math.min), right = all.map((i) => i.right).reduce(math.max);
  final full = right - left;
  final out = StringBuffer();
  List<_Item>? before;
  var apart = false; // the last thing written stands on its own
  for (var i = 0; i < rows.length;) {
    final end = _tableEnd(rows, i, h);
    if (end > i) {
      if (out.isNotEmpty) out.write('\n\n');
      out.write(_table(rows.sublist(i, end), h).map((r) => r.join(' | ')).join('\n'));
      before = null;
      apart = true;
      i = end;
      continue;
    }
    final row = rows[i++];
    final (l, r) = (row.first.left, row.last.right);
    final ends = row.length == 2 && row[1].left - row[0].right > h * 3 && row.every((x) => x.width < full * 0.4);
    // A title or a place to sign: short, and away from the left edge.
    final alone = ends || (r - l < full * 0.5 && l - left > full * 0.2);
    if (out.isNotEmpty) {
      final gap = before != null && _median(row.map((x) => x.y)) - _median(before.map((x) => x.y)) > h * 2.6;
      final done = before != null && RegExp(r'[।:\-]$').hasMatch(before.last.text) && before.last.right < right - full * 0.08;
      final point = RegExp(r'^(\d{1,2}\s*[.)]|\.)\s*[^\d\s.]').hasMatch(row.first.text);
      out.write(apart || alone || gap || done || point ? '\n\n' : '\n');
    }
    // A bar in the reading is a full stop; here it would mean a table.
    out.write(row.map((x) => x.text.replaceAll('|', '।')).join(ends ? '    ' : ' '));
    before = row;
    apart = alone;
  }
  return out.toString();
}

/// Where the table that starts at row [from] ends, or [from] if none does.
/// Its rows leave the same gap free between columns, all the way down.
int _tableEnd(List<List<_Item>> rows, int from, double h) {
  if (rows[from].length < 2) return from;
  var free = _gaps(rows[from]);
  var end = from, many = 0;
  for (var i = from; i < rows.length; i++) {
    final next = [
      for (final f in rows[i].fold(free, _without))
        if (f.$2 - f.$1 > h * 0.8) f,
    ];
    if (next.isEmpty) break;
    if (rows[i].length > 1) {
      // Things side by side must stand on both sides of a shared gap.
      if (!next.any((f) => rows[i].first.right <= f.$1 && rows[i].last.left >= f.$2)) break;
      many++;
      end = i + 1;
    } else if (i > end && rows[i].first.y - rows[i - 1].first.y > h * 3) {
      break;
    }
    free = next;
  }
  if (many < 3) return from;
  // The last cell may run on to more lines, in line with its column.
  while (end < rows.length && rows[end].length == 1) {
    final x = rows[end].first;
    final above = rows[end - 1];
    if (x.y - above.first.y > h * 1.8 || !above.any((a) => a != above.first && (a.left - x.left).abs() < h)) break;
    end++;
  }
  return end;
}

List<_Span> _gaps(List<_Item> row) => [for (var i = 1; i < row.length; i++) (row[i - 1].right, row[i].left)];

/// [free] with the width of [i] taken out.
List<_Span> _without(List<_Span> free, _Item i) => [
  for (final (a, b) in free)
    if (i.right <= a || i.left >= b) (a, b) else ...[if (i.left > a) (a, i.left), if (i.right < b) (i.right, b)],
];

/// The columns: stretches of the width that more than a stray row covers.
List<_Span> _columns(List<_Item> items, int rows, double h) {
  final stray = rows ~/ 5;
  final edges = <(double, int)>[
    for (final i in items) ...[(i.left, 1), (i.right, -1)],
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final out = <_Span>[];
  var depth = 0;
  double? start;
  for (final (x, d) in edges) {
    depth += d;
    if (depth > stray) {
      start ??= x;
    } else if (start != null) {
      if (out.isNotEmpty && start - out.last.$2 < h * 0.3) {
        out.last = (out.last.$1, x);
      } else {
        out.add((start, x));
      }
      start = null;
    }
  }
  return out;
}

int _columnOf(_Item i, List<_Span> cols) {
  double shared(_Span c) => math.min(i.right, c.$2) - math.max(i.left, c.$1);
  var best = 0;
  for (var c = 1; c < cols.length; c++) {
    if (shared(cols[c]) > shared(cols[best])) best = c;
  }
  return best;
}

/// The cells of a table, every row with every column.
List<List<String>> _table(List<List<_Item>> rows, double h) {
  final items = [for (final r in rows) ...r];
  final cols = _columns(items, rows.where((r) => r.length > 1).length, h);
  final byCol = [for (final _ in cols) <_Item>[]];
  for (final i in items) {
    byCol[_columnOf(i, cols)].add(i);
  }
  // The widest column may hold cells of several lines; the others mark
  // where each row is.
  var wide = 0;
  for (var c = 1; c < cols.length; c++) {
    if (cols[c].$2 - cols[c].$1 > cols[wide].$2 - cols[wide].$1) wide = c;
  }
  final others = [
    for (final (c, l) in byCol.indexed)
      if (c != wide) l,
  ]..sort((a, b) => b.length.compareTo(a.length));
  final marks = [for (final i in others.first) i.y]..sort();
  final pitch = _median([for (var i = 1; i < marks.length; i++) marks[i] - marks[i - 1]]);
  for (final i in others.skip(1).expand((l) => l)) {
    if (marks.every((m) => (m - i.y).abs() > pitch * 0.6)) marks.add(i.y);
  }
  marks.sort();

  final cuts = [for (var m = 1; m < marks.length; m++) _cut(marks[m - 1], marks[m], byCol[wide], h)];
  final cells = [
    for (final _ in marks) [for (final _ in cols) <_Item>[]],
  ];
  for (final (c, l) in byCol.indexed) {
    for (final i in l) {
      final r = c == wide ? cuts.where((y) => i.y > y).length : _nearest(marks, i.y);
      cells[r][c].add(i);
    }
  }
  final text = [
    for (final r in cells) [for (final c in r) c.map((i) => i.text.replaceAll('|', '')).join(' ').trim()],
  ];
  _fixCount(text, [for (final r in cells) r.length > 1 && r[1].any((i) => i.left < cols[0].$2)]);
  return text;
}

int _nearest(List<double> marks, double y) {
  var best = 0;
  for (var m = 1; m < marks.length; m++) {
    if ((marks[m] - y).abs() < (marks[best] - y).abs()) best = m;
  }
  return best;
}

/// Where one row ends and the next begins between two marks: the widest
/// space between lines of the [wide] column.
double _cut(double a, double b, List<_Item> wide, double h) {
  final ys = [
    for (final i in wide)
      if (i.y > a - h * 0.6 && i.y < b + h * 0.6) i.y,
  ];
  var cut = (a + b) / 2, space = 0.0;
  for (var i = 1; i < ys.length; i++) {
    if (ys[i] - ys[i - 1] > space) {
      space = ys[i] - ys[i - 1];
      cut = (ys[i] + ys[i - 1]) / 2;
    }
  }
  return cut;
}

/// When the first column is plainly a running count (01, 02, 03…), fills in
/// the numbers that were missed or misread. [joined] rows had their number
/// read as one with the text beside it.
void _fixCount(List<List<String>> rows, List<bool> joined) {
  int? number(String s) => RegExp(r'^\d{1,3}\.?$').hasMatch(s) ? int.parse(s.replaceAll('.', '')) : null;
  final votes = <int, int>{};
  for (final (r, cells) in rows.indexed) {
    final n = number(cells.first);
    if (n != null) votes[n - r] = (votes[n - r] ?? 0) + 1;
  }
  if (votes.isEmpty) return;
  final first = votes.entries.reduce((a, b) => b.value > a.value ? b : a);
  final counted = rows.length - math.max(0, 1 - first.key);
  if (first.value < 3 || first.value * 2 <= counted) return;
  final sample = rows.map((r) => r.first).firstWhere((s) => number(s) != null);
  final zero = sample.startsWith('0'), dot = sample.endsWith('.');
  for (final (r, cells) in rows.indexed) {
    final n = r + first.key;
    if (n < 1 || number(cells.first) == n) continue;
    final missed = cells.first.isEmpty;
    cells[0] = '${zero ? '$n'.padLeft(2, '0') : n}${dot ? '.' : ''}';
    if (missed && joined[r]) {
      // "HARI 0 5 एकड़": seal letters and a piece of the number.
      final m = RegExp(r'^(?:[A-Z]+\s+)?(\d{1,2})\s+(?=\S)').firstMatch(cells[1]);
      if (m != null && cells[0].contains(m[1]!) && RegExp(r'^[A-Z]').hasMatch(cells[1])) cells[1] = cells[1].substring(m.end);
    }
  }
}
