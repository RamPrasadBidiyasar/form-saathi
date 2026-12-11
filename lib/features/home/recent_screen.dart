import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/widgets/editors.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

/// Every file the app has made, newest first, grouped by day.
class RecentScreen extends StatefulWidget {
  const RecentScreen({super.key});

  @override
  State<RecentScreen> createState() => _RecentScreenState();
}

class _RecentScreenState extends State<RecentScreen> {
  late Future<List<File>> _files = Jobs.instance.recent();

  void _reload() => setState(() => _files = Jobs.instance.recent());

  Future<void> _delete(File f) async {
    await f.delete();
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('हाल की फ़ाइलें', 'Recent files')),
        automaticallyImplyLeading: false,
        actions: [IconButton(tooltip: context.tr('ताज़ा करें', 'Refresh'), onPressed: _reload, icon: const Icon(Icons.refresh))],
      ),
      body: FutureBuilder<List<File>>(
        future: _files,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final files = snap.data!;
          if (files.isEmpty) {
            return EmptyState(
              icon: Icons.history_outlined,
              title: context.tr('अभी कोई फ़ाइल नहीं', 'No files yet'),
              body: context.tr(
                'टूल से बनी फ़ाइलें यहाँ दिखेंगी। सेटिंग में तय दिनों के बाद ये अपने-आप हट जाती हैं।',
                'Files you make appear here. They are removed automatically after the days set in Settings.',
              ),
            );
          }
          final day = DateFormat('d MMM yyyy');
          String? last;
          final rows = <Widget>[];
          for (final (i, f) in files.indexed) {
            final d = day.format(f.lastModifiedSync());
            if (d != last) {
              last = d;
              rows.add(
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.xs),
                  child: Text(d, style: context.text.labelMedium),
                ),
              );
            }
            rows.add(
              EnterFade(
                delay: Duration(milliseconds: 15 * (i.clamp(0, 20))),
                child: ListTile(
                  leading: isImagePath(f.path)
                      ? FileThumb(f.path, size: 44)
                      : ToolIcon(
                          f.path.toLowerCase().endsWith('.pdf')
                              ? Icons.picture_as_pdf_outlined
                              : f.path.toLowerCase().endsWith('.docx')
                              ? Icons.description_outlined
                              : Icons.insert_drive_file_outlined,
                        ),
                  title: Text(p.basename(f.path), overflow: TextOverflow.ellipsis),
                  subtitle: Text('${formatBytes(f.lengthSync())} · ${DateFormat.Hm().format(f.lastModifiedSync())}'),
                  onTap: () => showResult(context, [f]),
                  trailing: IconButton(tooltip: context.tr('हटाएँ', 'Delete'), icon: const Icon(Icons.delete_outline), onPressed: () => _delete(f)),
                ),
              ),
            );
          }
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: ListView(children: rows),
            ),
          );
        },
      ),
    );
  }
}
