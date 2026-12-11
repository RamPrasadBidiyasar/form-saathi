import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/design/theme.dart';
import 'core/files.dart';
import 'core/router.dart';
import 'core/settings.dart';
import 'features/welcome/welcome_screen.dart';

/// Files and tool given on the command line, e.g.
/// `form_saathi --tool=compress C:\scan.pdf` (Windows "Open with" / "Send to").
List<String> launchFiles = const [];
String? launchTool;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  final prefs = await SharedPreferences.getInstance();
  final jobs = await Jobs.init();
  // Customer files are cleared after the chosen number of days.
  await jobs.cleanup(prefs.getInt('autoDeleteDays') ?? 7);
  firstStart = !(prefs.getBool(onboardedKey) ?? false);
  for (final a in args) {
    if (a.startsWith('--tool=')) {
      launchTool = a.substring(7);
    } else if (File(a).existsSync()) {
      launchFiles = [...launchFiles, await jobs.stage(p.basename(a), await File(a).readAsBytes())];
    }
  }
  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        pendingFilesProvider.overrideWith(() => PendingFiles(initial: launchFiles)),
      ],
      child: const FormSaathiApp(),
    ),
  );
}

/// True on the very first start; the welcome guide is shown then.
bool firstStart = false;

final _router = buildRouter(
  initial: launchTool != null
      ? '/tool/$launchTool'
      : firstStart
      ? '/welcome'
      : '/',
);

class FormSaathiApp extends ConsumerWidget {
  const FormSaathiApp({super.key, this.router});

  /// Tests pass their own router; the app uses the one built from launch args.
  final GoRouter? router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    return MaterialApp.router(
      title: 'Form Saathi',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: s.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 220),
      locale: Locale(s.language),
      supportedLocales: const [Locale('hi'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router ?? _router,
    );
  }
}
