import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../i18n.dart';
import '../ops/doc_formats.dart';
import '../ops/small_ops.dart';

/// A format being filled in: what is typed in each blank, and whether the
/// words are for a man, a woman, or still both.
class FormatDraft {
  FormatDraft(this.format, {Map<String, String> values = const {}, this.female})
    : _boxes = {for (final f in format.fields) f.key: TextEditingController(text: values[f.key] ?? '')};

  final DocFormat format;
  final Map<String, TextEditingController> _boxes;
  bool? female;

  List<DocBlock> get blocks => format.build({for (final e in _boxes.entries) e.key: e.value.text}, female: female);

  /// Name for the saved file: the format and whose it is.
  String get fileName => '${formatFileName(format)} ${_boxes['name']?.text.trim() ?? ''}'.trim();

  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
  }
}

/// The format's title, safe in a file name.
String formatFileName(DocFormat f) => 'शपथ पत्र ${f.title.hi.replaceAll(RegExp(r'\s*[/:,]\s*'), '-')}';

/// The boxes to fill for a format. [check] goes above them, such as the
/// strip of the photo to compare names with.
class FormatForm extends StatefulWidget {
  const FormatForm({super.key, required this.draft, this.check});
  final FormatDraft draft;
  final Widget? check;

  @override
  State<FormatForm> createState() => _FormatFormState();
}

class _FormatFormState extends State<FormatForm> {
  void _choose(FormatField field, String word) => setState(() {
    widget.draft._boxes[field.key]!.text = word;
    if (field.key == 'relation') widget.draft.female = word != 'पुत्र';
  });

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final f = draft.format;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (f.hasGender) ...[
          Text(context.tr('शपथ लेने वाला', 'Person swearing'), style: context.text.labelMedium),
          const SizedBox(height: Space.xs),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(value: true, label: Text(context.tr('महिला (करती हूँ)', 'Woman'))),
              ButtonSegment(value: false, label: Text(context.tr('पुरुष (करता हूँ)', 'Man'))),
            ],
            selected: {?draft.female},
            onSelectionChanged: (s) => setState(() => draft.female = s.firstOrNull),
          ),
          const SizedBox(height: Space.m),
        ],
        ?widget.check,
        for (final field in f.fields)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: draft._boxes[field.key],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(labelText: field.label.of(context), hintText: field.hint.isEmpty ? null : field.hint),
                ),
                if (field.choices.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: Wrap(
                      spacing: Space.s,
                      children: [for (final w in field.choices) ActionChip(label: Text(w), onPressed: () => _choose(field, w))],
                    ),
                  ),
              ],
            ),
          ),
        Text(
          context.tr(
            'बाकी पूरा मसौदा ऐप में पहले से टाइप है। खाली छोड़ा खाना Word में बिंदु (.....) बनकर आएगा।',
            'The rest of the wording is already typed in the app. Empty boxes come out as dots (.....) in Word.',
          ),
          style: context.text.bodySmall,
        ),
      ],
    );
  }
}

/// How the Word page will look: black on white, in dark mode too.
class DocPreview extends StatelessWidget {
  const DocPreview(this.blocks, {super.key});
  final List<DocBlock> blocks;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.xl),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: context.fs.rule),
        borderRadius: Radii.sm,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final b in blocks) _block(context, b)]),
    );
  }

  TextStyle? _style(BuildContext context, double size, {bool bold = false}) =>
      context.text.bodyMedium?.copyWith(color: Colors.black, fontSize: size + 2, height: 1.5, fontWeight: bold ? FontWeight.w700 : FontWeight.w400);

  Widget _block(BuildContext context, DocBlock b) => switch (b) {
    DocPara() => Padding(
      padding: EdgeInsets.only(bottom: b.spaceAfter),
      child: Text(
        b.text,
        textAlign: b.center ? TextAlign.center : (b.right ? TextAlign.right : TextAlign.left),
        style: _style(context, b.size, bold: b.bold),
      ),
    ),
    DocEnds() => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(b.left, style: _style(context, 11))),
        const SizedBox(width: Space.m),
        Expanded(
          child: Text(b.right, textAlign: b.half ? TextAlign.left : TextAlign.right, style: _style(context, 11)),
        ),
      ],
    ),
    DocTable() => Table(
      border: TableBorder.all(color: Colors.black54),
      columnWidths: {for (final (i, w) in (b.widths ?? const <double>[]).indexed) i: FlexColumnWidth(w)},
      children: [
        for (final (i, r) in b.rows.indexed)
          TableRow(
            children: [
              for (final cell in r)
                Padding(
                  padding: const EdgeInsets.all(Space.xs),
                  child: Text(cell, style: _style(context, 10, bold: i < b.headerRows)),
                ),
            ],
          ),
      ],
    ),
    DocPageBreak() => const Divider(height: Space.xl),
  };
}
