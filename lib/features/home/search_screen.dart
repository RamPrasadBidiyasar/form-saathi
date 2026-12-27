import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/i18n.dart';
import '../../core/router.dart';
import '../../core/tools.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tool_scaffold.dart';

/// Phones: search every tool from any tab. Shows all tools until you type.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = tools.where((t) => t.matches(_q)).toList();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _search,
          autofocus: true,
          onChanged: (v) => setState(() => _q = v),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: Space.m),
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
        actions: const [SizedBox(width: Space.l)],
      ),
      body: shown.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(Space.xxl),
              child: Text(context.tr('“$_q” से कोई टूल नहीं मिला', 'No tool matches “$_q”'), style: context.text.bodySmall, textAlign: TextAlign.center),
            )
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              children: [
                for (final (i, t) in shown.indexed)
                  EnterFade(
                    key: ValueKey('${t.id}-$_q'),
                    delay: Duration(milliseconds: 14 * i),
                    child: ListTile(
                      leading: ToolIcon(t.icon),
                      title: Text(t.title.of(context)),
                      subtitle: Text(t.subtitle.of(context)),
                      trailing: Icon(Icons.chevron_right, color: context.fs.muted),
                      onTap: () => openTool(context, t.id),
                    ),
                  ),
              ],
            ),
    );
  }
}
