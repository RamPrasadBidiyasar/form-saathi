import '../i18n.dart';
import 'small_ops.dart';

/// A blank in a known format, such as the applicant's name.
class FormatField {
  const FormatField(this.key, this.label, {this.hint = ''});
  final String key;
  final Txt label;
  final String hint;
}

/// A printed format the app knows by heart, so the Word file has the
/// exact wording and a real table instead of whatever the photo reader
/// made of small print. Only the blanks come from the photo.
class DocFormat {
  const DocFormat({required this.id, required this.title, required this.marks, required this.fields, required this.nameLines, required this.extract, required this.build});
  final String id;
  final Txt title;

  /// Phrases that identify the format. Each entry lists ways it may be
  /// spelled; spaces and nuktas are ignored when comparing.
  final List<List<String>> marks;
  final List<FormatField> fields;

  /// The first and last printed line that hold the names and places.
  final (RegExp, RegExp) nameLines;

  /// Fills what it can from the photo's text.
  final Map<String, String> Function(String text) extract;
  final List<DocBlock> Function(Map<String, String> v, {required bool female}) build;

  /// The blanks from several readings of one photo: each comes from the
  /// first reading that has it.
  Map<String, String> extractAll(List<String> readings) => {
    for (final r in readings.reversed) ...extract(r),
  };

  /// Share of [marks] found in [text], 0 to 1.
  double score(String text) {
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

/// Everything the app knows. Add new formats here.
final docFormats = <DocFormat>[pmaygAffidavit];

/// Rajasthan: affidavit for a house under Pradhan Mantri Awas Yojana
/// (Gramin), saying the family meets none of the ten exclusion rules.
final pmaygAffidavit = DocFormat(
  id: 'pmayg-affidavit',
  title: const Txt('शपथ पत्र: प्रधानमंत्री आवास योजना (ग्रामीण)', 'Affidavit: PM Awas Yojana (Gramin)'),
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
    FormatField('name', Txt('आवेदक का नाम', "Applicant's name")),
    FormatField('relation', Txt('संबंध', 'Relation'), hint: 'पत्नी / पुत्र / पुत्री'),
    FormatField('relative', Txt('पति / पिता का नाम', "Husband's / father's name")),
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
  build: _pmaygBuild,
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
List<DocBlock> _pmaygBuild(Map<String, String> v, {required bool female}) {
  String f(String key) {
    final s = (v[key] ?? '').trim();
    return s.isEmpty ? '..................' : s;
  }

  final karti = female ? 'करती' : 'करता';
  final hounga = female ? 'होऊँगी' : 'होऊँगा';
  final relation = (v['relation'] ?? '').trim().isNotEmpty ? v['relation']!.trim() : (female ? 'पत्नी' : 'पुत्र');
  return [
    const DocPara('शपथ पत्र', bold: true, center: true, size: 16, spaceAfter: 10),
    DocPara(
      'मैं ${f('name')} $relation ${f('relative')} जाति ${f('caste')} निवासी ${f('village')} पंचायत समिति ${f('samiti')} '
      'तहसील ${f('tehsil')} जिला ${f('district')} (राज.) का शपथपूर्वक बयान $karti हूँ कि',
      spaceAfter: 6,
    ),
    DocPara(
      '1. मैं शपथ पूर्वक बयान $karti हूँ कि पंचायत समिति ${f('samiti')} की प्रशासनिक स्वीकृति संख्या ${f('sanction')} '
      'दिनांक ${f('date')} द्वारा मेरे नाम से प्रधानमंत्री आवास योजना ग्रामीण में आवास स्वीकृत हुआ है।',
      spaceAfter: 6,
    ),
    DocPara(
      '2. मैं शपथ पूर्वक बयान $karti हूँ कि उक्त स्वीकृत आवास हेतु मेरे द्वारा प्रस्तुत आवेदन पत्र में क्रम संख्या 10 के '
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
      '3. मैं शपथ पूर्वक बयान $karti हूँ कि उपरोक्त क्रम संख्या 02 के बिन्दु संख्या 01 से 10 तक के संबंध में कोई जानकारी '
      'छिपाने के कारण उक्त प्रधानमंत्री आवास योजना ग्रामीण में स्वीकृत आवास निरस्त करने का अधिकार यथास्थिति ग्राम पंचायत / '
      'पंचायत समिति / जिला परिषद / राज्य सरकार / न्यायालय के पास सुरक्षित रहेगा तथा निरस्तीकरण के संबंध में मैं किसी भी '
      'क्षतिपूर्ति का दावेदार नहीं $hounga एवं तथ्य छिपाकर लाभ प्राप्त करने के दोषी पाये जाने पर राज्य सरकार से प्राप्त '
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
}

/// Any photo that matches no format: its text as paragraphs. Rows of
/// side-by-side pieces (joined by wide gaps in [text]) become a table.
List<DocBlock> plainBlocks(String text) {
  final out = <DocBlock>[];
  final cells = RegExp(r' {4,}');
  for (final para in text.split(RegExp(r'\n\s*\n'))) {
    final words = <String>[];
    final table = <List<String>>[];
    void flush() {
      if (words.isNotEmpty) out.add(DocPara(words.join(' '), spaceAfter: 6));
      if (table.isNotEmpty) out.add(DocTable([...table], headerRows: 0, widths: _widths(table)));
      words.clear();
      table.clear();
    }

    for (final raw in para.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (cells.hasMatch(line)) {
        if (words.isNotEmpty) {
          out.add(DocPara(words.join(' '), spaceAfter: 6));
          words.clear();
        }
        table.add(line.split(cells));
      } else {
        if (table.isNotEmpty) {
          out.add(DocTable([...table], headerRows: 0, widths: _widths(table)));
          table.clear();
        }
        words.add(line);
      }
    }
    flush();
  }
  return out;
}

/// Column widths that follow how much each column holds.
List<double> _widths(List<List<String>> rows) {
  final cols = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
  final need = [for (var c = 0; c < cols; c++) rows.map((r) => c < r.length ? r[c].length : 0).fold<int>(0, (m, n) => n > m ? n : m).clamp(3, 60).toDouble()];
  final total = need.fold<double>(0, (a, b) => a + b);
  return [for (final n in need) n / total];
}
