import 'package:animations/animations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/home/home_screen.dart';
import '../features/home/recent_screen.dart';
import '../features/home/shell.dart';
import '../features/transfer/transfer_screen.dart';
import '../features/welcome/welcome_screen.dart';
import '../features/settings/presets_screen.dart';
import '../features/settings/settings_screen.dart';
import 'design/tokens.dart';
import 'tools.dart';

/// Top-level sections reached from the tabs or sidebar fade through each
/// other; tools slide in on a shared axis on phones.
CustomTransitionPage<void> _fade(GoRouterState s, Widget child) => CustomTransitionPage(
  key: s.pageKey,
  child: child,
  transitionDuration: Motion.page,
  reverseTransitionDuration: Motion.medium,
  transitionsBuilder: (context, a, sa, child) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return FadeThroughTransition(animation: a, secondaryAnimation: sa, fillColor: Colors.transparent, child: child);
  },
);

CustomTransitionPage<void> _axis(GoRouterState s, Widget child) => CustomTransitionPage(
  key: s.pageKey,
  child: child,
  transitionDuration: Motion.page,
  reverseTransitionDuration: Motion.page,
  transitionsBuilder: (context, a, sa, child) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    if (Breakpoints.isWide(context)) {
      return FadeThroughTransition(animation: a, secondaryAnimation: sa, fillColor: Colors.transparent, child: child);
    }
    return SharedAxisTransition(
      animation: a,
      secondaryAnimation: sa,
      transitionType: SharedAxisTransitionType.horizontal,
      fillColor: Theme.of(context).scaffoldBackgroundColor,
      child: child,
    );
  },
);

GoRouter buildRouter({String initial = '/'}) => GoRouter(
  initialLocation: initial,
  // Old links and `--tool=transfer` land on the tab.
  redirect: (context, state) {
    final p = state.uri.path;
    return p.startsWith('/tool/') ? tabRoutes[p.substring(6)] : null;
  },
  routes: [
    GoRoute(path: '/welcome', pageBuilder: (c, s) => _fade(s, const WelcomeScreen())),
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/', pageBuilder: (c, s) => _fade(s, const HomeScreen())),
        GoRoute(path: '/transfer', pageBuilder: (c, s) => _fade(s, const TransferScreen())),
        GoRoute(path: '/recent', pageBuilder: (c, s) => _fade(s, const RecentScreen())),
        GoRoute(
          path: '/settings',
          pageBuilder: (c, s) => _fade(s, const SettingsScreen()),
          routes: [GoRoute(path: 'presets', pageBuilder: (c, s) => _axis(s, const PresetsScreen()))],
        ),
        GoRoute(
          path: '/tool/:id',
          pageBuilder: (c, s) {
            final t = toolById(s.pathParameters['id'] ?? '');
            return _axis(s, t == null ? const HomeScreen() : t.builder());
          },
        ),
      ],
    ),
  ],
);

/// Opens a tool: pushed on phones (so Back returns home), replaced on
/// Windows where the sidebar is always there.
void openTool(BuildContext context, String id) {
  final tab = tabRoutes[id];
  if (tab != null) {
    context.go(tab);
  } else if (Breakpoints.isWide(context)) {
    context.go('/tool/$id');
  } else {
    context.push('/tool/$id');
  }
}
