import '../i18n.dart';
import 'affidavits.dart';
import 'small_ops.dart';

/// A blank in a known format, such as the applicant's name.
class FormatField {
  const FormatField(this.key, this.label, {this.hint = '', this.choices = const [], this.whenEmpty, this.dots = 18});

  /// Son, daughter or wife of. Left empty, it offers the words that fit.
  const FormatField.relation()
    : key = 'relation',
      label = const Txt('संबंध', 'Relation'),
      hint = '',
      choices = const ['पुत्र', 'पुत्री', 'पत्नी'],
      whenEmpty = '[पुत्र|पुत्री/पत्नी]',
      dots = 0;

  final String key;
  final Txt label;
  final String hint;

  /// Usual answers, offered as buttons.
  final List<String> choices;

  /// What the page says while this is empty; dotted when null.
  final String? whenEmpty;

  /// How long the dotted blank is, so there is room to write by hand.
  final int dots;
}

enum FormatGroup {
  housing(Txt('आवास', 'Housing')),
  ration(Txt('राशन और खाद्य सुरक्षा', 'Ration and food security')),
  residence(Txt('मूल निवास और जाति', 'Residence and caste')),
  income(Txt('आय और पेंशन', 'Income and pension')),
  family(Txt('जन्म, विवाह और परिवार', 'Birth, marriage and family')),
  other(Txt('दूसरे काम', 'Other needs'));

  const FormatGroup(this.label);
  final Txt label;
}

/// Where a format's wording comes from.
enum FormatSource {
  /// A printed form in use in Rajasthan.
  printed,

  /// No fixed form exists; a general draft.
  draft,
}

/// A format the app knows by heart, so the Word file has the exact wording
/// and real tables. It can be made blank, filled by hand, or (when it has
/// [marks] and [extract]) recognised in a photo and filled from it.
class DocFormat {
  const DocFormat({
    required this.id,
    required this.group,
    required this.title,
    required this.fields,
    required this.body,
    this.source = FormatSource.printed,
    this.keywords = '',
    this.note,
    this.marks = const [],
    this.nameLines,
    this.extract,
  });
  final String id;
  final FormatGroup group;
  final Txt title;
  final FormatSource source;
  final String keywords;

  /// Something to know before using it.
  final Txt? note;
  final List<FormatField> fields;

  /// The page. In its text, `{key}` is a blank, `[a|b]` the word for a man
  /// or a woman, and `<a|b>` the same for the child it is about.
  final List<DocBlock> body;

  /// Phrases that identify the format in a photo. Each entry lists ways it
  /// may be spelled; spaces and nuktas are ignored when comparing.
  final List<List<String>> marks;

  /// The first and last printed line that hold the names and places.
  final (RegExp, RegExp)? nameLines;

  /// Fills what it can from the photo's text.
  final Map<String, String> Function(String text)? extract;

  DocFormat withBody(List<DocBlock> body) => DocFormat(
    id: id,
    group: group,
    title: title,
    fields: fields,
    body: body,
    source: source,
    keywords: keywords,
    note: note,
    marks: marks,
    nameLines: nameLines,
    extract: extract,
  );

  /// Whether the wording depends on who is swearing.
  bool get hasGender => _texts.any((t) => t.contains('[')) || fields.any((f) => f.whenEmpty?.contains('[') ?? false);

  Iterable<String> get _texts => body.expand(
    (b) => switch (b) {
      DocPara() => [b.text],
      DocEnds() => [b.left, b.right],
      DocTable() => b.rows.expand((r) => r),
      DocPageBreak() => const <String>[],
    },
  );

  /// Every word of [query] must start some word of the title or keywords,
  /// so "ration" does not find "declaration".
  bool matches(String query) {
    Iterable<String> words(String s) => s.split(RegExp(r'[\s\p{P}]+', unicode: true)).map(squash).where((w) => w.isNotEmpty);
    final have = words('${title.hi} ${title.en} ${group.label.hi} ${group.label.en} $keywords').toList();
    return words(query).every((q) => have.any((w) => w.startsWith(q)));
  }

  /// The page with [values] in its blanks; empty ones stay dotted. With no
  /// [female], both words are printed, to strike one out by hand.
  List<DocBlock> build(Map<String, String> values, {bool? female}) {
    final empty = {for (final f in fields) f.key: f.whenEmpty ?? '.' * f.dots};
    final child = values['child_relation'] ?? '';
    final daughter = child.trim().isEmpty ? null : !const ['पुत्र', 'लड़का'].contains(child.trim());
    String pick(Match m, bool? second) => second == null ? '${m[1]}/${m[2]}' : (second ? m[2]! : m[1]!);
    String words(String t) => t
        .replaceAllMapped(RegExp(r'\[([^|\]]*)\|([^\]]*)\]'), (m) => pick(m, female))
        .replaceAllMapped(RegExp(r'<([^|>]*)\|([^>]*)>'), (m) => pick(m, daughter));
    // Typed values go in last, so nothing in them is taken for a mark.
    String fill(String t) => words(t).replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) {
      final v = (values[m[1]!] ?? '').trim();
      return v.isEmpty ? words(empty[m[1]!]!) : v;
    });
    return [
      for (final b in body)
        switch (b) {
          DocPara() => DocPara(fill(b.text), bold: b.bold, center: b.center, right: b.right, size: b.size, spaceAfter: b.spaceAfter),
          DocEnds() => DocEnds(fill(b.left), fill(b.right), half: b.half),
          DocTable() => DocTable([for (final r in b.rows) r.map(fill).toList()], widths: b.widths, headerRows: b.headerRows),
          DocPageBreak() => b,
        },
    ];
  }

  /// The empty form, to print or to fill in Word.
  List<DocBlock> get blank => build(const {});

  /// The blanks from several readings of one photo: each comes from the
  /// first reading that has it.
  Map<String, String> extractAll(List<String> readings) => {for (final r in readings.reversed) ...?extract?.call(r)};

  /// Share of [marks] found in [text], 0 to 1.
  double score(String text) {
    if (marks.isEmpty) return 0;
    final t = squash(text);
    final hit = marks.where((alts) => alts.any((a) => t.contains(squash(a)))).length;
    return hit / marks.length;
  }
}

/// Text with spaces, punctuation and nukta dots removed, and the common
/// spelling twins made equal, for loose comparison.
String squash(String s) => s
    .replaceAll('\u093C', '')
    .replaceAll(RegExp(r'[\s\p{P}।|]', unicode: true), '')
    .replaceAll('ई', 'इ')
    .replaceAll('ी', 'ि')
    .replaceAll('ू', 'ु')
    .replaceAll('ँ', 'ं')
    .toLowerCase();

/// The best known format for [text], if it matches well enough.
DocFormat? matchFormat(String text, {double minScore = 0.5}) {
  DocFormat? best;
  var bestScore = 0.0;
  for (final f in docFormats) {
    final s = f.score(text);
    if (s > bestScore) {
      best = f;
      bestScore = s;
    }
  }
  return bestScore >= minScore ? best : null;
}

/// Text between [after] and the first of [before], cleaned up; null when
/// either is missing or the result does not look like a short value.
String? between(String text, String after, List<String> before, {int maxLength = 40}) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ');
  final start = RegExp(after).firstMatch(t);
  if (start == null) return null;
  final rest = t.substring(start.end);
  int? end;
  for (final b in before) {
    final m = RegExp(b).firstMatch(rest);
    if (m != null && (end == null || m.start < end)) end = m.start;
  }
  if (end == null) return null;
  final v = rest.substring(0, end).replaceAll(RegExp(r'^[\s,.:\-–]+|[\s,.:\-–]+$'), '');
  if (v.isEmpty || v.length > maxLength) return null;
  return v;
}

/// Everything the app knows. New ones go in affidavits.dart.
final docFormats = <DocFormat>[pmaygAffidavit, ...affidavits];

/// Rajasthan: affidavit for a house under Pradhan Mantri Awas Yojana
/// (Gramin), saying the family meets none of the ten exclusion rules.
final pmaygAffidavit = DocFormat(
  id: 'pmayg-affidavit',
  group: FormatGroup.housing,
  title: const Txt('प्रधानमंत्री आवास योजना (ग्रामीण)', 'PM Awas Yojana (Gramin)'),
  keywords: 'pmay awas aawas makan ghar house मकान',
  marks: const [
    ['शपथ पत्र', 'शपथपत्र', 'शपथ पूर्वक'],
    ['प्रधानमंत्री आवास', 'प्रधान मंत्री आवास'],
    ['मोटर साईकिल', 'मोटर साइकिल', 'मोटरसाइकिल', 'दुपहिया'],
    ['किसान क्रेडिट', 'क्रेडिट कार्ड'],
    ['सरकारी कर्मचारी'],
    ['इन्कमटैक्स', 'इनकमटैक्स', 'इन्कम टैक्स', 'आयकर'],
    ['असिंचित', 'सिंचित भूमि'],
    ['मछली नाव', 'मेकेनाईज्ड', 'मैकेनाइज्ड', 'कृषि उपकरण'],
  ],
  fields: const [
    FormatField('name', Txt('आवेदक का नाम', "Applicant's name"), dots: 36),
    FormatField.relation(),
    FormatField('relative', Txt('पति / पिता का नाम', "Husband's / father's name"), dots: 36),
    FormatField('caste', Txt('जाति', 'Caste')),
    FormatField('village', Txt('गाँव (निवासी)', 'Village')),
    FormatField('samiti', Txt('पंचायत समिति', 'Panchayat samiti')),
    FormatField('tehsil', Txt('तहसील', 'Tehsil')),
    FormatField('district', Txt('जिला', 'District')),
    FormatField('sanction', Txt('प्रशासनिक स्वीकृति संख्या (हो तो)', 'Sanction number (if any)')),
    FormatField('date', Txt('स्वीकृति दिनांक (हो तो)', 'Sanction date (if any)')),
  ],
  nameLines: (RegExp('जाति.*निवासी'), RegExp('जिला')),
  extract: _pmaygExtract,
  body: _pmaygBody,
);

/// "Son of" and the like, as printed.
final _relation = RegExp(r'^(?:पत्नि|पत्नी|धर्मपत्नी|पुत्र|पुत्री|पति|विधवा)$');

/// "पत्नि" as the photo reader garbles it: पलि, पत्ने, पतिनि, पाले...
final _wifeGarbled = RegExp(r'^प[ाौ]?[तल][तलन्]*[िीे][तलन्िीे]*$');

/// "तहसील", also with bits of a stamp read into its front.
const _tehsil = r'\S*ति?हसील';

Map<String, String> _pmaygExtract(String text) {
  final t = text.replaceAll('\u093C', '').replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'\s*[-–—]\s*'), '-');
  final (name, relation, relative) = _people(t);
  var samiti = between(t, r'पंचायत समिति\s', [_tehsil, 'जिला']);
  var tehsil = between(t, '$_tehsil\\s', ['जिला']);
  // Often the same town: a lost final dot in one is filled from the other.
  if (samiti != null && tehsil != null && samiti.replaceAll('ं', '') == tehsil.replaceAll('ं', '')) {
    samiti = tehsil = samiti.length > tehsil.length ? samiti : tehsil;
  }
  final v = <String, String?>{
    'name': name,
    'relation': relation,
    'relative': relative,
    'caste': between(t, r'जाति\s', ['निवासी']),
    'village': between(t, r'निवासी\s', ['पंचायत समिति', 'ग्राम पंचायत', _tehsil]),
    'samiti': samiti,
    'tehsil': tehsil,
    'district': between(t, r'जिला\s', [r'\(', 'का शपथ', 'राज']),
  };
  return {
    for (final e in v.entries)
      if (e.value != null) e.key: e.value!,
  };
}

/// Applicant, relation and relative from "मैं ... पत्नि ... जाति".
(String?, String?, String?) _people(String t) {
  final caste = RegExp(r'\sजाति\s.{1,40}?निवासी').firstMatch(t);
  if (caste == null) return (null, null, null);
  // Only what stands between the heading and the caste.
  var head = t.substring(0, caste.start);
  final title = head.lastIndexOf(RegExp('शपथ ?पत्र'));
  if (title >= 0) head = head.substring(title).replaceFirst(RegExp('शपथ ?पत्र'), '');
  var words = head.split(' ').where((w) => RegExp(r'^[\u0900-\u097F.]+$').hasMatch(w)).toList();
  final me = words.lastIndexWhere((w) => const ['मैं', 'मै', 'मं', 'में', 'मे'].contains(w));
  words = words.sublist(me + 1);
  // "मैं" lost under the stamp paper's own print.
  if (me < 0) words = words.skipWhile((w) => w.startsWith('राजस्थ')).toList();

  var at = words.indexWhere(_relation.hasMatch);
  if (at < 0) at = words.indexWhere(_wifeGarbled.hasMatch);
  if (at < 0) return (null, null, null);
  final word = words[at];
  // "X पति Y" names the husband, so X is the wife.
  final relation = const ['पुत्र', 'पुत्री', 'विधवा'].contains(word) ? word : 'पत्नी';
  String? value(List<String> w) => w.isEmpty || w.length > 5 ? null : w.join(' ');
  return (value(words.sublist(0, at)), relation, value(words.sublist(at + 1)));
}

/// The ten things the family must not have, as printed in the format.
const pmaygCriteria = [
  'मोटर साईकिल दुपहिया / तिपहिया / चौपहिया वाहन / मछली नाव होने पर।',
  'मेकेनाईज्ड तिपहिया / चौपहिया वाहन कृषि उपकरण होने पर।',
  'किसान क्रेडिट कार्ड, किसान सीमा 50 हजार या उससे अधिक होने पर।',
  'परिवार का कोई सदस्य सरकारी कर्मचारी होने पर।',
  'परिवार के गैर कृषि उद्यमों का सरकार के साथ पंजीकृत होने पर।',
  'परिवार के किसी भी सदस्य की आय अधिकतम रुपये 10 हजार प्रति माह या अधिक होने पर।',
  'इन्कमटैक्स होने पर।',
  'व्यावसायिक होने पर।',
  'स्वयं 25 एकड़ या अधिक सिंचित भूमि।',
  '5 एकड़ या अधिक असिंचित भूमि।',
];

/// The wording is sworn to, so it follows the printed affidavit word for
/// word; only spelling slips and the verbs for a man or woman differ.
final _pmaygBody = <DocBlock>[
  const DocPara('शपथ पत्र', bold: true, center: true, size: 16, spaceAfter: 10),
  DocPara(
    'मैं {name} {relation} {relative} जाति {caste} निवासी {village} पंचायत समिति {samiti} '
    'तहसील {tehsil} जिला {district} (राज.) का शपथपूर्वक बयान [करता|करती] हूँ कि',
    spaceAfter: 6,
  ),
  DocPara(
    '1. मैं शपथ पूर्वक बयान [करता|करती] हूँ कि पंचायत समिति {samiti} की प्रशासनिक स्वीकृति संख्या {sanction} '
    'दिनांक {date} द्वारा मेरे नाम से प्रधानमंत्री आवास योजना ग्रामीण में आवास स्वीकृत हुआ है।',
    spaceAfter: 6,
  ),
  DocPara(
    '2. मैं शपथ पूर्वक बयान [करता|करती] हूँ कि उक्त स्वीकृत आवास हेतु मेरे द्वारा प्रस्तुत आवेदन पत्र में क्रम संख्या 10 के '
    'बिन्दु संख्या 01 से 10 तक के बिन्दुओं में वर्णित निम्न सुविधाएँ मेरे पास उपलब्ध नहीं हैं :-',
    spaceAfter: 6,
  ),
  DocTable(
    [
      ['क्र.स.', 'मापदण्ड', 'विशेष विवरण'],
      for (final (i, c) in pmaygCriteria.indexed) [(i + 1).toString().padLeft(2, '0'), c, 'नहीं है।'],
    ],
    widths: const [0.1, 0.68, 0.22],
  ),
  const DocPara('', spaceAfter: 4),
  DocPara(
    '3. मैं शपथ पूर्वक बयान [करता|करती] हूँ कि उपरोक्त क्रम संख्या 02 के बिन्दु संख्या 01 से 10 तक के संबंध में कोई जानकारी '
    'छिपाने के कारण उक्त प्रधानमंत्री आवास योजना ग्रामीण में स्वीकृत आवास निरस्त करने का अधिकार यथास्थिति ग्राम पंचायत / '
    'पंचायत समिति / जिला परिषद / राज्य सरकार / न्यायालय के पास सुरक्षित रहेगा तथा निरस्तीकरण के संबंध में मैं किसी भी '
    'क्षतिपूर्ति का दावेदार नहीं [होऊँगा|होऊँगी] एवं तथ्य छिपाकर लाभ प्राप्त करने के दोषी पाये जाने पर राज्य सरकार से प्राप्त '
    'अनुदान राशि दण्डनीय ब्याज के मुझे प्रार्थी से वसूली योग्य होगी।',
    spaceAfter: 6,
  ),
  const DocPara(
    '4. यह कि मैंने शपथ पत्र की मद संख्या 01 से 03 को अपने जाती इल्म व यकीन से सही सही बिना किसी नशे पते के '
    'होश हवास में सत्य लिखवाया है। ईश्वर मेरी मदद करें।',
    spaceAfter: 36,
  ),
  const DocEnds('हस्ताक्षर साक्षी', 'हस्ताक्षर / अंगूठा निशानी आवेदक'),
];

/// Any photo that matches no format: its text as paragraphs. Lines with
/// cells between bars (" | "), or two or more lines in a row with wide gaps,
/// become a table; one line with a single wide gap keeps its two ends apart.
List<DocBlock> plainBlocks(String text) {
  final out = <DocBlock>[];
  final wide = RegExp(r' {4,}');
  for (final para in text.split(RegExp(r'\n\s*\n'))) {
    final words = <String>[];
    final table = <List<String>>[];
    var bars = false;
    void flush() {
      if (words.isNotEmpty) out.add(DocPara(words.join(' '), spaceAfter: 6));
      if (table.length > 1 || bars) {
        out.add(DocTable([...table], headerRows: _hasHeader(table) ? 1 : 0, widths: _widths(table)));
      } else if (table.isNotEmpty) {
        final row = table.single;
        out.add(row.length == 2 ? DocEnds(row[0], row[1]) : DocPara(row.join(' '), spaceAfter: 6));
      }
      words.clear();
      table.clear();
      bars = false;
    }

    for (final raw in para.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final bar = raw.contains('|');
      if (bar || wide.hasMatch(line)) {
        if (words.isNotEmpty || bar != bars) flush();
        bars = bar;
        table.add(bar ? [for (final c in raw.split('|')) c.trim()] : line.split(wide));
      } else {
        if (table.isNotEmpty) flush();
        words.add(line);
      }
    }
    flush();
  }
  // The heading of the page, such as "शपथ पत्र".
  if (out.length > 1 && out.first is DocPara) {
    final t = (out.first as DocPara).text;
    if (t.length <= 40 && RegExp(r'(पत्र|प्रमाण|फॉर्म|फ़ॉर्म|affidavit|certificate|form|application)$', caseSensitive: false).hasMatch(t)) {
      out.first = DocPara(t, bold: true, center: true, size: 14, spaceAfter: 6);
    }
  }
  return out;
}

/// Whether the count in the first column starts only on the second row.
bool _hasHeader(List<List<String>> rows) => rows.length > 1 && int.tryParse(rows[0][0]) == null && int.tryParse(rows[1][0]) == 1;

/// Column widths that follow how much each column holds.
List<double> _widths(List<List<String>> rows) {
  final cols = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
  final need = [for (var c = 0; c < cols; c++) rows.map((r) => c < r.length ? r[c].length : 0).fold<int>(0, (m, n) => n > m ? n : m).clamp(3, 60).toDouble()];
  final total = need.fold<double>(0, (a, b) => a + b);
  return [for (final n in need) n / total];
}
