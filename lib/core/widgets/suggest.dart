import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../design/tokens.dart';
import '../files.dart';
import '../i18n.dart';
import '../router.dart';
import '../tools.dart';
import 'motion.dart';
import 'tool_scaffold.dart';

/// "What do you want to do with it?" Shows the tools that can take [paths]
/// and opens the chosen one with the files. Used by the home screen's file
/// picker and by files shared into the app from WhatsApp and other apps.
Future<void> suggestTool(BuildContext context, WidgetRef ref, List<String> paths) async {
  if (paths.isEmpty) return;
  final fit = tools.where((t) => paths.every(t.takes));
  // Reading comes first: it is what "Open with" is mostly for.
  final suggestions = [...fit.where((t) => t.id == 'view' && paths.length == 1), ...fit.where((t) => t.id != 'view')];
  if (suggestions.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('इस फ़ाइल के लिए कोई टूल नहीं है', 'No tool can open this file'))));
    return;
  }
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
                paths.length == 1 ? displayName(paths.first) : context.tr('${paths.length} फ़ाइलें', '${paths.length} files'),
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
  if (picked == null || !context.mounted) return;
  ref.read(pendingFilesProvider.notifier).set(paths);
  openTool(context, picked.id);
}

/// File name without the timestamp prefix added when a file is staged.
String displayName(String path) => p.basename(path).replaceFirst(RegExp(r'^(\d+_)+'), '');
