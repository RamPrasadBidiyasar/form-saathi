import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'shell.dart';
import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/router.dart';
import '../../core/settings.dart';
import '../../core/tools.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tool_scaffold.dart';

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
  Future<void> _suggest(List<String> paths) async {
    final suggestions = tools.where((t) => paths.every(t.takes)).toList();
    if (suggestions.isEmpty) return;
    final picked = await showModalBottomSheet<ToolDef>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: Space.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.s),
                child: Text(
                  paths.length == 1 ? p.basename(paths.first) : context.tr('${paths.length} फ़ाइलें', '${paths.length} files'),
                  style: context.text.titleMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.s),
                child: Text(context.tr('इसके साथ क्या करना है?', 'What do you want to do with it?'), style: context.text.bodySmall),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (i, t) in suggestions.indexed)
                      EnterFade(
                        delay: Duration(milliseconds: 30 * i),
                        child: ListTile(
                          leading: ToolIcon(t.icon),
                          title: Text(t.title.of(context)),
                          subtitle: Text(t.subtitle.of(context)),
                          onTap: () => Navigator.pop(context, t),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    ref.read(pendingFilesProvider.notifier).set(paths);
    openTool(context, picked.id);
  }

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isWide(context);
    final settings = ref.watch(settingsProvider);
    final shown = tools.where((t) => t.matches(_q)).toList();

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.s),
      child: Row(
        children: [
          if (!wide) ...[const AppLogo(size: 36), const SizedBox(width: Space.m)],
          Expanded(
            child: Text(
              wide ? context.tr('आज किस फ़ॉर्म की तैयारी है?', 'What are we preparing today?') : context.tr('फ़ॉर्म साथी', 'Form Saathi'),
              style: wide ? context.text.headlineMedium : context.text.headlineMedium,
            ),
          ),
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
    );

    final search = Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.s),
      child: TextField(
        controller: _search,
        onChanged: (v) => setState(() => _q = v),
        decoration: InputDecoration(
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
      ),
    );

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
    if (list.isEmpty) {
      list.add(
        Padding(
          padding: const EdgeInsets.all(Space.xxl),
          child: Text(context.tr('“$_q” से कोई टूल नहीं मिला', 'No tool matches “$_q”'), style: context.text.bodySmall, textAlign: TextAlign.center),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: header),
                SliverToBoxAdapter(
                  child: DropZone(
                    kind: Pick.imagesOrPdfs,
                    onFiles: _suggest,
                    camera: true,
                    icon: Icons.auto_awesome_motion_outlined,
                    title: context.tr('फ़ाइल चुनें, हम सही टूल बताएँगे', 'Choose a file, we will suggest the tool'),
                    hint: context.tr('फ़ोटो या PDF · सब कुछ इसी डिवाइस पर रहता है', 'Photo or PDF · everything stays on this device'),
                  ),
                ),
                SliverToBoxAdapter(child: search),
                if (wide)
                  SliverPadding(
                    padding: const EdgeInsets.only(bottom: Space.xl),
                    sliver: SliverToBoxAdapter(
                      child: Wrap(
                        children: [for (final w in list) SizedBox(width: w is EnterFade ? 490 : double.infinity, child: w)],
                      ),
                    ),
                  )
                else
                  SliverList.list(
                    children: [
                      ...list,
                      const SizedBox(height: Space.xl),
                    ],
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
