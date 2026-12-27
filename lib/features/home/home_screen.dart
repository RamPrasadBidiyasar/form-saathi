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

/// Home. On phones: every tool on one screen as a grid, two shortcuts
/// above it (open a file, phone ↔ computer), settings in the corner.
/// On wide screens: the drop area and a two-column list beside the sidebar.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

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

  void _clear() => setState(() {
    _search.clear();
    _q = '';
  });

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isWide(context);
    final shown = tools.where((t) => t.matches(_q)).toList();

    final search = Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.s),
      child: TextField(
        controller: _search,
        onChanged: (v) => setState(() => _q = v),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          prefixIcon: const Icon(Icons.search),
          hintText: context.tr('टूल खोजें… (जैसे: साइन, PDF, QR)', 'Search tools… (e.g. sign, PDF, QR)'),
          suffixIcon: _q.isEmpty ? null : IconButton(tooltip: context.tr('साफ़ करें', 'Clear'), icon: const Icon(Icons.close), onPressed: _clear),
        ),
      ),
    );

    final noMatch = Padding(
      padding: const EdgeInsets.all(Space.xxl),
      child: Text(context.tr('“$_q” से कोई टूल नहीं मिला', 'No tool matches “$_q”'), style: context.text.bodySmall, textAlign: TextAlign.center),
    );

    if (wide) return _wide(search, shown, noMatch);

    final searching = _q.trim().isNotEmpty;
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: _PhoneHeader()),
            SliverToBoxAdapter(child: search),
            if (!searching) ...[
              SliverToBoxAdapter(child: _Shortcuts(onFiles: _suggest)),
              SliverToBoxAdapter(child: _ToolGrid(tools: shown)),
            ] else if (shown.isEmpty)
              SliverToBoxAdapter(child: noMatch)
            else
              SliverList.list(
                children: [
                  for (final (i, t) in shown.indexed)
                    EnterFade(
                      key: ValueKey('${t.id}-$_q'),
                      delay: Duration(milliseconds: 18 * i),
                      child: _ToolRow(tool: t),
                    ),
                ],
              ),
            const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
          ],
        ),
      ),
    );
  }

  Widget _wide(Widget search, List<ToolDef> shown, Widget noMatch) {
    final settings = ref.watch(settingsProvider);
    final list = <Widget>[];
    var n = 0;
    for (final g in ToolGroup.values) {
      final inGroup = shown.where((t) => t.group == g).toList();
      if (inGroup.isEmpty) continue;
      list.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.xs),
          child: Text(g.label.of(context), style: context.text.labelMedium),
        ),
      );
      for (final t in inGroup) {
        list.add(
          EnterFade(
            key: ValueKey('${t.id}-$_q'),
            delay: Duration(milliseconds: 18 * n++),
            child: _ToolRow(tool: t),
          ),
        );
      }
    }
    if (list.isEmpty) list.add(noMatch);

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.s),
                    child: Row(
                      children: [
                        Expanded(child: Text(context.tr('आज किस फ़ॉर्म की तैयारी है?', 'What are we preparing today?'), style: context.text.headlineMedium)),
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 'hi', label: Text('हिंदी')),
                            ButtonSegment(value: 'en', label: Text('EN')),
                          ],
                          selected: {settings.language},
                          onSelectionChanged: (s) => ref.read(settingsProvider.notifier).setLanguage(s.first),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: DropZone(
                    kind: Pick.imagesOrPdfs,
                    onFiles: _suggest,
                    icon: Icons.auto_awesome_motion_outlined,
                    title: context.tr('फ़ाइल चुनें, हम सही टूल बताएँगे', 'Choose a file, we will suggest the tool'),
                    hint: context.tr('फ़ोटो या PDF · सब कुछ इसी डिवाइस पर रहता है', 'Photo or PDF · everything stays on this device'),
                  ),
                ),
                SliverToBoxAdapter(child: search),
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: Space.xl),
                  sliver: SliverToBoxAdapter(
                    child: Wrap(
                      children: [for (final w in list) SizedBox(width: w is EnterFade ? 490 : double.infinity, child: w)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo and name, then a one-tap language switch and settings.
class _PhoneHeader extends ConsumerWidget {
  const _PhoneHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hindi = ref.watch(settingsProvider.select((s) => s.language)) == 'hi';
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.xs, 0),
      child: Row(
        children: [
          const AppLogo(size: 34),
          const SizedBox(width: Space.m),
          Expanded(
            child: Text(context.tr('फ़ॉर्म साथी', 'Form Saathi'), style: context.text.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          TextButton(
            onPressed: () => ref.read(settingsProvider.notifier).setLanguage(hindi ? 'en' : 'hi'),
            child: Text(hindi ? 'English' : 'हिंदी', semanticsLabel: hindi ? 'Switch to English' : 'हिंदी में बदलें'),
          ),
          IconButton(tooltip: context.tr('सेटिंग', 'Settings'), icon: const Icon(Icons.settings_outlined), onPressed: () => openPage(context, '/settings')),
        ],
      ),
    );
  }
}

/// The two ways in that are not a single tool: start from a file, or move
/// files between phone and computer (shows when it is running).
class _Shortcuts extends ConsumerStatefulWidget {
  const _Shortcuts({required this.onFiles});
  final ValueChanged<List<String>> onFiles;

  @override
  ConsumerState<_Shortcuts> createState() => _ShortcutsState();
}

class _ShortcutsState extends ConsumerState<_Shortcuts> {
  bool _busy = false;

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final files = await pickFiles(Pick.imagesOrPdfs);
      if (files.isNotEmpty) widget.onFiles(files);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final live = ref.watch(transferProvider.select((s) => s.running));
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.xs, Space.l, 0),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _ShortcutCard(
                key: const ValueKey('open-file'),
                background: c.blue,
                foreground: c.onBlue,
                icon: _busy
                    ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.onBlue))
                    : Icon(Icons.folder_open_outlined, color: c.onBlue),
                title: context.tr('फ़ाइल खोलें', 'Open a file'),
                subtitle: context.tr('सही टूल हम बताएँगे', 'We suggest the tool'),
                onTap: _busy ? null : _pick,
              ),
            ),
            const SizedBox(width: Space.m),
            Expanded(
              child: _ShortcutCard(
                key: const ValueKey('transfer'),
                background: c.blueSoft,
                foreground: c.ink,
                icon: LiveDot(child: Icon(live ? Icons.wifi : Icons.wifi_outlined, color: c.blue)),
                title: context.tr('फ़ोन ↔ कंप्यूटर', 'Phone ↔ computer'),
                subtitle: live ? context.tr('चालू है', 'Connected') : context.tr('Wi-Fi से भेजें-लें', 'Send over Wi-Fi'),
                onTap: () => openTool(context, 'transfer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard({
    super.key,
    required this.background,
    required this.foreground,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Color background, foreground;
  final Widget icon;
  final String title, subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: Radii.lg,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              icon,
              const SizedBox(height: 6),
              Text(
                title,
                style: context.text.titleSmall?.copyWith(color: foreground, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: context.text.bodySmall?.copyWith(color: foreground.withValues(alpha: 0.8))),
            ],
          ),
        ),
      ),
    );
  }
}

/// All tools, grouped, as icon tiles. Phone ↔ computer has its own
/// shortcut above, so it is left out here.
class _ToolGrid extends StatelessWidget {
  const _ToolGrid({required this.tools});
  final List<ToolDef> tools;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final inner = box.maxWidth - Space.l * 2;
        final columns = (inner / 80).floor().clamp(3, 6);
        final tileWidth = inner / columns;
        var n = 0;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final g in ToolGroup.values)
                if (tools.any((t) => t.group == g && !toolRoutes.containsKey(t.id))) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.xs, Space.m, Space.xs, 2),
                    child: Text(g.label.of(context), style: context.text.labelMedium),
                  ),
                  Wrap(
                    children: [
                      for (final t in tools.where((t) => t.group == g && !toolRoutes.containsKey(t.id)))
                        SizedBox(
                          width: tileWidth,
                          child: EnterFade(
                            key: ValueKey('tile-${t.id}'),
                            delay: Duration(milliseconds: 14 * n++),
                            child: _ToolTile(tool: t),
                          ),
                        ),
                    ],
                  ),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool});
  final ToolDef tool;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${tool.title.of(context)}. ${tool.subtitle.of(context)}',
      excludeSemantics: true,
      child: Tooltip(
        message: tool.subtitle.of(context),
        triggerMode: TooltipTriggerMode.longPress,
        child: InkWell(
          borderRadius: Radii.md,
          onTap: () => openTool(context, tool.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 4),
            child: Column(
              children: [
                ToolIcon(tool.icon, size: 50),
                const SizedBox(height: 6),
                SizedBox(
                  height: 34,
                  child: Text(
                    tool.short.of(context),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelMedium?.copyWith(color: context.fs.ink, height: 1.25),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tool});
  final ToolDef tool;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: ToolIcon(tool.icon),
      title: Text(tool.title.of(context)),
      subtitle: Text(tool.subtitle.of(context)),
      trailing: Icon(Icons.chevron_right, color: context.fs.muted),
      onTap: () => openTool(context, tool.id),
    );
  }
}
