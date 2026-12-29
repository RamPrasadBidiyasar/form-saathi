import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/doc_formats.dart';
import '../../core/ops/small_ops.dart';
import '../../core/widgets/format_form.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

enum _View { blank, fill, filled }

/// Affidavits people ask for at an e-Mitra. Each can be looked at and
/// saved blank as a Word file, or filled in here first.
class AffidavitsScreen extends StatefulWidget {
  const AffidavitsScreen({super.key});

  @override
  State<AffidavitsScreen> createState() => _AffidavitsScreenState();
}

class _AffidavitsScreenState extends State<AffidavitsScreen> {
  final _query = TextEditingController();
  FormatDraft? _draft; // null: the list
  _View _view = _View.blank;

  @override
  void dispose() {
    _query.dispose();
    _draft?.dispose();
    super.dispose();
  }

  void _open(DocFormat f) => setState(() {
    _draft = FormatDraft(f);
    _view = _View.blank;
  });

  void _back() {
    final old = _draft;
    setState(() {
      if (_view == _View.blank) {
        _draft = null;
      } else {
        _view = _View.values[_view.index - 1];
      }
    });
    // After the frame: the page fading out still shows its boxes.
    if (_draft == null && old != null) Future.delayed(const Duration(seconds: 1), old.dispose);
  }

  Future<void> _save(String name, List<DocBlock> blocks) async {
    final file = await Jobs.instance.save('$name.docx', buildRichDocx(blocks));
    if (!mounted) return;
    await showResult(context, [file], note: context.tr('Word में खोलकर एक बार जाँच लें।', 'Open it in Word and check it once.'));
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return PopScope(
      canPop: draft == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: ToolScaffold(
        title: draft?.format.title.of(context) ?? context.tr('शपथ पत्र फ़ॉर्मेट', 'Affidavit formats'),
        step: 0,
        showSteps: false,
        maxWidth: 760,
        actions: [
          if (draft != null && Breakpoints.isWide(context))
            IconButton(tooltip: context.tr('पीछे', 'Back'), onPressed: _back, icon: const Icon(Icons.arrow_back)),
        ],
        body: FadeSwitch(child: draft == null ? _list() : _page(draft)),
        bottom: draft == null ? null : _actions(draft),
      ),
    );
  }

  Widget _list() {
    final found = docFormats.where((f) => f.matches(_query.text)).toList();
    return ListView(
      key: const ValueKey('list'),
      padding: const EdgeInsets.all(Space.l),
      children: [
        TextField(
          controller: _query,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('खोजें: राशन, जाति, जन्म…', 'Search: ration, caste, birth…')),
        ),
        const SizedBox(height: Space.s),
        Text(
          context.tr('खोलकर देखें, खाली Word लें, या यहीं भरकर बनाएँ।', 'Open one to see it, save it blank, or fill it in here.'),
          style: context.text.bodySmall,
        ),
        if (found.isEmpty)
          EmptyState(
            icon: Icons.search_off,
            title: context.tr('यह फ़ॉर्मेट नहीं मिला', 'No such format'),
            body: context.tr('दूसरे शब्द से खोजें।', 'Try another word.'),
          ),
        for (final g in FormatGroup.values)
          if (found.any((f) => f.group == g)) ...[
            Padding(
              padding: const EdgeInsets.only(top: Space.l, bottom: Space.xs),
              child: Text(g.label.of(context), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ),
            for (final f in found.where((f) => f.group == g))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(f.title.of(context)),
                subtitle: f.source == FormatSource.draft ? Text(context.tr('सामान्य मसौदा', 'General draft')) : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(f),
              ),
          ],
      ],
    );
  }

  Widget _page(FormatDraft draft) {
    final f = draft.format;
    return ListView(
      key: ValueKey(_view),
      padding: const EdgeInsets.all(Space.l),
      children: switch (_view) {
        _View.blank => [
          _note(
            f.source == FormatSource.draft
                ? context.tr(
                    'यह सामान्य मसौदा है, सरकारी फ़ॉर्म नहीं। जमा करने से पहले दफ़्तर या नोटरी से शब्द मिला लें।',
                    'This is a general draft, not a government form. Check the wording with the office or notary first.',
                  )
                : context.tr(
                    'शब्द राजस्थान में चल रहे छपे फ़ॉर्म से लिए हैं। दफ़्तर नया फ़ॉर्म माँगे तो उसी को मानें।',
                    'The wording follows a printed form used in Rajasthan. If the office has a newer form, use that.',
                  ),
          ),
          if (f.note != null) _note(f.note!.of(context)),
          const SizedBox(height: Space.s),
          DocPreview(f.blank),
        ],
        _View.fill => [if (f.note != null) _note(f.note!.of(context)), FormatForm(draft: draft)],
        _View.filled => [DocPreview(draft.blocks)],
      },
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.m),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 18, color: context.fs.muted),
        const SizedBox(width: Space.s),
        Expanded(child: Text(text, style: context.text.bodySmall)),
      ],
    ),
  );

  Widget _actions(FormatDraft draft) => switch (_view) {
    _View.blank => ActionBar(
      secondary: OutlinedButton.icon(
        onPressed: () => _save('${formatFileName(draft.format)} (खाली)', draft.format.blank),
        icon: const Icon(Icons.download_outlined),
        label: Text(context.tr('खाली Word', 'Blank Word')),
      ),
      primary: FilledButton.icon(
        onPressed: () => setState(() => _view = _View.fill),
        icon: const Icon(Icons.edit_outlined),
        label: Text(context.tr('भरकर बनाएँ', 'Fill it in')),
      ),
    ),
    _View.fill => ActionBar(
      secondary: OutlinedButton(
        onPressed: () {
          FocusScope.of(context).unfocus();
          setState(() => _view = _View.filled);
        },
        child: Text(context.tr('देखें', 'Preview')),
      ),
      primary: _makeWord(draft),
    ),
    _View.filled => ActionBar(
      secondary: OutlinedButton(onPressed: _back, child: Text(context.tr('बदलें', 'Edit'))),
      primary: _makeWord(draft),
    ),
  };

  Widget _makeWord(FormatDraft draft) => FilledButton.icon(
    onPressed: () => _save(draft.fileName, draft.blocks),
    icon: const Icon(Icons.description_outlined),
    label: Text(context.tr('Word बनाएँ', 'Make Word file')),
  );
}
