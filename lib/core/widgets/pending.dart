import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../files.dart';

/// Lets a tool pick up files chosen on the home screen.
mixin PendingFilesMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  void onFiles(List<String> paths);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final files = ref.read(pendingFilesProvider.notifier).take();
      if (files.isNotEmpty) onFiles(files);
    });
    // Files sent while this tool is already open (e.g. shared again).
    ref.listenManual(pendingFilesProvider, (_, next) {
      if (next.isEmpty || !mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // A tool lying under the one just opened must not take its files.
        if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
        final files = ref.read(pendingFilesProvider.notifier).take();
        if (files.isNotEmpty) onFiles(files);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    });
  }
}
