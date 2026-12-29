import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'shell.dart';
import '../transfer/transfer_session.dart';
import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/router.dart';
import '../../core/settings.dart';
import '../../core/tools.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/suggest.dart';
import '../../core/widgets/tool_scaffold.dart';

/// A tools page. On phones each [group] is its own tab: the main tool as a
/// wide card, the rest as icon cards two to a row. On wide screens there are
/// no tabs, so every group is shown beside the sidebar.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, required this.group});
  final ToolGroup group;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// "Choose a file and we'll suggest the tool."
  Future<void> _suggest(List<String> paths) => suggestTool(context, ref, paths);

  @override
  Widget build(BuildContext context) => Breakpoints.isWide(context) ? _wide() : _phone();

  // ---------------------------------------------------------------- phone

  Widget _phone() {
    final g = widget.group;
    final inGroup = groupTools(g);
    // An odd number of tools: the first one gets the wide card, so the
    // rest pair up with no card left alone.
    final featured = inGroup.length.isOdd ? inGroup.first : null;
    final rest = featured == null ? inGroup : inGroup.skip(1).toList();
    var n = 0;
    Widget fade(Widget child, String id) => EnterFade(
      key: ValueKey('${g.name}-$id'),
      delay: Duration(milliseconds: 24 * n++),
      child: child,
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: Space.xl),
          children: [
            const _PhoneHeader(),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.m),
              child: Text(g.heading.of(context), style: context.text.titleLarge),
            ),
            if (g != ToolGroup.more) fade(_OpenFileStrip(kind: g == ToolGroup.pdf ? Pick.documents : Pick.images, onFiles: _suggest), 'open'),
            if (featured != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, 0),
                child: fade(_FeaturedCard(tool: featured), featured.id),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, 0),
              child: LayoutBuilder(
                builder: (context, box) {
                  final columns = box.maxWidth >= 560 ? 3 : 2;
                  final width = (box.maxWidth - Space.m * (columns - 1)) / columns;
                  return Wrap(
                    spacing: Space.m,
                    runSpacing: Space.m,
                    children: [
                      for (final t in rest)
                        SizedBox(
                          width: width,
                          child: fade(_ToolCard(tool: t), t.id),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- wide

  /// Desktop and wide screens, beside the sidebar: heading with search and
  /// language, a drop bar for "which tool for this file?" next to the
  /// transfer card, then every group of tools as cards.
  Widget _wide() {
    final settings = ref.watch(settingsProvider);
    final searching = _q.trim().isNotEmpty;
    final shown = tools.where((t) => t.matches(_q) && (searching || !toolRoutes.containsKey(t.id))).toList();

    final search = TextField(
      controller: _search,
      onChanged: (v) => setState(() => _q = v),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        prefixIcon: const Icon(Icons.search),
        hintText: context.tr('टूल खोजें… (जैसे: साइन, PDF, QR)', 'Search tools… (e.g. sign, PDF, QR)'),
        suffixIcon: _q.isEmpty
            ? null
            : IconButton(
                tooltip: context.tr('साफ़ करें', 'Clear'),
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  _search.clear();
                  _q = '';
                }),
              ),
      ),
    );
    final language = SegmentedButton<String>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: 'hi', label: Text('हिंदी')),
        ButtonSegment(value: 'en', label: Text('EN')),
      ],
      selected: {settings.language},
      onSelectionChanged: (s) => ref.read(settingsProvider.notifier).setLanguage(s.first),
    );

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: LayoutBuilder(
              builder: (context, box) {
                // Search sits beside the heading when there is room.
                final roomy = box.maxWidth >= 960;
                final inner = box.maxWidth - Space.l * 2;
                final columns = inner >= 6 * 160 ? 6 : (inner >= 5 * 172 ? 5 : (inner >= 4 * 172 ? 4 : 3));
                final width = (inner - Space.m * (columns - 1)) / columns;
                var n = 0;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.xl),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr('आज किस फ़ॉर्म की तैयारी है?', 'What are we preparing today?'),
                            style: context.text.headlineMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (roomy) SizedBox(width: 340, child: search),
                        const SizedBox(width: Space.m),
                        language,
                      ],
                    ),
                    if (!roomy)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.m),
                        child: search,
                      ),
                    if (!searching)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.m),
                        child: SizedBox(
                          height: 104,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: DropZone(
                                  kind: Pick.readable,
                                  onFiles: _suggest,
                                  compact: true,
                                  padding: EdgeInsets.zero,
                                  icon: Icons.auto_awesome_motion_outlined,
                                  title: context.tr('फ़ाइल यहाँ छोड़ें', 'Drop a file here'),
                                  hint: context.tr(
                                    'हम सही टूल बताएँगे · फ़ोटो, PDF या Word · या बटन से चुनें (Ctrl+O)',
                                    'We suggest the tool · photo, PDF or Word · or use the button (Ctrl+O)',
                                  ),
                                ),
                              ),
                              const SizedBox(width: Space.m),
                              const SizedBox(width: 250, child: _TransferCard()),
                            ],
                          ),
                        ),
                      ),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(Space.xxl),
                        child: Text(
                          context.tr('“$_q” से कोई टूल नहीं मिला', 'No tool matches “$_q”'),
                          style: context.text.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final g in ToolGroup.values)
                      if (shown.any((t) => t.group == g)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Space.xs, Space.m, Space.xs, Space.s),
                          child: Text(g.heading.of(context), style: context.text.labelMedium),
                        ),
                        Wrap(
                          spacing: Space.m,
                          runSpacing: Space.m,
                          children: [
                            for (final t in shown.where((t) => t.group == g))
                              SizedBox(
                                width: width,
                                child: EnterFade(
                                  key: ValueKey('card-${t.id}-$_q'),
                                  delay: Duration(milliseconds: 14 * n++),
                                  child: _ToolCard(tool: t, outlined: true),
                                ),
                              ),
                          ],
                        ),
                      ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The tools of a group, in order, without the ones that have a tab.
List<ToolDef> groupTools(ToolGroup g) => [
  for (final t in tools)
    if (t.group == g && !toolRoutes.containsKey(t.id)) t,
];

/// Logo and name, then a one-tap language switch and search.
class _PhoneHeader extends ConsumerWidget {
  const _PhoneHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hindi = ref.watch(settingsProvider.select((s) => s.language)) == 'hi';
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.xs, 0),
      child: Row(
        children: [
          const AppLogo(size: 32),
          const SizedBox(width: Space.m),
          Expanded(
            child: Text(context.tr('फ़ॉर्म साथी', 'Form Saathi'), style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          TextButton(
            onPressed: () => ref.read(settingsProvider.notifier).setLanguage(hindi ? 'en' : 'hi'),
            child: Text(hindi ? 'English' : 'हिंदी', semanticsLabel: hindi ? 'Switch to English' : 'हिंदी में बदलें'),
          ),
          IconButton(tooltip: context.tr('टूल खोजें', 'Search tools'), icon: const Icon(Icons.search), onPressed: () => openPage(context, '/search')),
        ],
      ),
    );
  }
}

/// "Open a file and we'll suggest the tool", as one slim row.
class _OpenFileStrip extends StatefulWidget {
  const _OpenFileStrip({required this.kind, required this.onFiles});
  final Pick kind;
  final ValueChanged<List<String>> onFiles;

  @override
  State<_OpenFileStrip> createState() => _OpenFileStripState();
}

class _OpenFileStripState extends State<_OpenFileStrip> {
  bool _busy = false;

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final files = await pickFiles(widget.kind);
      if (files.isNotEmpty) widget.onFiles(files);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final what = widget.kind == Pick.documents ? context.tr('PDF या Word', 'PDF or Word file') : context.tr('फ़ोटो', 'photo');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.l),
      child: Material(
        color: c.blue,
        borderRadius: Radii.lg,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy ? null : _pick,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: _busy ? CircularProgressIndicator(strokeWidth: 2.5, color: c.onBlue) : Icon(Icons.folder_open_outlined, color: c.onBlue),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('$what खोलें', 'Open a $what'),
                        style: context.text.titleSmall?.copyWith(color: c.onBlue, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        context.tr('सही टूल हम बताएँगे', 'We suggest the tool'),
                        style: context.text.bodySmall?.copyWith(color: c.onBlue.withValues(alpha: 0.85)),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: c.onBlue),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The main tool of a tab, as a wide card.
class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.tool});
  final ToolDef tool;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return Material(
      color: c.blueSoft,
      borderRadius: Radii.lg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openTool(context, tool.id),
        child: Padding(
          padding: const EdgeInsets.all(Space.l),
          child: Row(
            children: [
              ToolIcon(tool.icon, size: 52, selected: true),
              const SizedBox(width: Space.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tool.title.of(context), style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(tool.subtitle.of(context), style: context.text.bodySmall),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: c.blue),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tool as a card: icon on top, name, and what it does.
class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, this.outlined = false});
  final ToolDef tool;

  /// Desktop cards sit on white with a hairline; phone cards are filled.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return Material(
      color: outlined ? c.bg : c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.lg,
        side: outlined ? BorderSide(color: c.rule) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openTool(context, tool.id),
        hoverColor: c.blueSoft,
        child: Padding(
          padding: EdgeInsets.all(outlined ? Space.m : Space.m + 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ToolIcon(tool.icon, size: outlined ? 40 : 44),
              SizedBox(height: outlined ? Space.s : Space.m),
              SizedBox(
                height: 40,
                child: Text(
                  tool.title.of(context),
                  style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800, height: 1.25),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 36,
                child: Text(tool.subtitle.of(context), style: context.text.bodySmall?.copyWith(height: 1.3), maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Phone and computer, for the desktop home; says so while connected.
class _TransferCard extends ConsumerWidget {
  const _TransferCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.fs;
    final live = ref.watch(transferProvider.select((s) => s.running));
    return Material(
      color: c.blueSoft,
      borderRadius: Radii.lg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openTool(context, 'transfer'),
        child: Padding(
          padding: const EdgeInsets.all(Space.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiveDot(child: Icon(live ? Icons.wifi : Icons.wifi_outlined, color: c.blue)),
              const SizedBox(height: 6),
              Text(context.tr('फ़ोन और कंप्यूटर', 'Phone and computer'), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(live ? context.tr('चालू है', 'Connected') : context.tr('Wi-Fi से भेजें-लें', 'Send over Wi-Fi'), style: context.text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
