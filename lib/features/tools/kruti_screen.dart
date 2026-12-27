import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/i18n.dart';
import '../../core/ops/kruti.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

class KrutiScreen extends StatefulWidget {
  const KrutiScreen({super.key});

  @override
  State<KrutiScreen> createState() => _KrutiScreenState();
}

class _KrutiScreenState extends State<KrutiScreen> {
  bool _toUnicode = true;
  final _in = TextEditingController();
  String _out = '';

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  void _convert() => setState(() => _out = _in.text.isEmpty ? '' : (_toUnicode ? krutiToUnicode(_in.text) : unicodeToKruti(_in.text)));

  void _swap() {
    setState(() {
      _toUnicode = !_toUnicode;
      _in.text = _out;
    });
    _convert();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final from = _toUnicode ? 'Kruti Dev 010' : 'Unicode (Mangal)';
    final to = _toUnicode ? 'Unicode (Mangal)' : 'Kruti Dev 010';
    final wide = MediaQuery.sizeOf(context).width >= 760;

    final input = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(from, style: context.text.labelMedium),
        const SizedBox(height: Space.s),
        TextField(
          controller: _in,
          maxLines: wide ? 14 : 7,
          minLines: wide ? 14 : 7,
          onChanged: (_) => _convert(),
          decoration: InputDecoration(hintText: _toUnicode ? 'Hkkjr esa vkidk Lokxr gS' : 'भारत में आपका स्वागत है'),
        ),
      ],
    );
    final output = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(to, style: context.text.labelMedium)),
            TextButton.icon(
              onPressed: _out.isEmpty ? null : () => copyText(context, _out),
              icon: const Icon(Icons.copy, size: 18),
              label: Text(context.tr('कॉपी', 'Copy')),
            ),
          ],
        ),
        Container(
          height: wide ? 14 * 24.0 + 28 : 7 * 24.0 + 28,
          padding: const EdgeInsets.all(Space.m),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: Radii.md,
            border: Border.all(color: c.rule),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              _out.isEmpty ? context.tr('बदला हुआ टेक्स्ट यहाँ आएगा', 'The converted text appears here') : _out,
              style: context.text.bodyLarge?.copyWith(color: _out.isEmpty ? c.muted : c.ink),
            ),
          ),
        ),
      ],
    );

    return ToolScaffold(
      title: context.tr('कृतिदेव और यूनिकोड', 'Kruti Dev and Unicode'),
      step: _out.isEmpty ? 0 : 2,
      showSteps: false,
      maxWidth: 1180,
      body: ListView(
        padding: const EdgeInsets.all(Space.l),
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(child: Text(from, style: context.text.titleMedium)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.s),
                      child: Icon(Icons.arrow_forward, size: 20, color: context.fs.blue, semanticLabel: context.tr('से', 'to')),
                    ),
                    Flexible(child: Text(to, style: context.text.titleMedium)),
                  ],
                ),
              ),
              OutlinedButton.icon(onPressed: _swap, icon: const Icon(Icons.swap_horiz), label: Text(context.tr('उल्टा करें', 'Swap'))),
            ],
          ),
          const SizedBox(height: Space.l),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: input),
                const SizedBox(width: Space.l),
                Expanded(child: output),
              ],
            )
          else ...[
            input,
            const SizedBox(height: Space.l),
            output,
          ],
          const SizedBox(height: Space.l),
          Text(
            _toUnicode
                ? context.tr(
                    'Kruti Dev का टेक्स्ट वैसे ही पेस्ट करें जैसा Word में टाइप हुआ था (अंग्रेज़ी अक्षरों जैसा दिखता है)।',
                    'Paste Kruti Dev text exactly as typed in Word (it looks like English letters).',
                  )
                : context.tr('नतीजा Word में पेस्ट करके फ़ॉन्ट "Kruti Dev 010" चुनें।', 'Paste the result in Word and set the font to "Kruti Dev 010".'),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'दुर्लभ संयुक्ताक्षर में फ़र्क हो सकता है; ज़रूरी दस्तावेज़ में एक बार पढ़कर जाँचें।',
              'Rare conjuncts may differ; proofread important documents once.',
            ),
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}
