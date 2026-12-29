import 'package:animations/animations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/home/home_screen.dart';
import '../features/home/search_screen.dart';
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
  // `/tool/transfer` and old links land on Transfer's own page.
  redirect: (context, state) {
    final p = state.uri.path;
    return p.startsWith('/tool/') ? toolRoutes[p.substring(6)] : null;
  },
  routes: [
    GoRoute(path: '/welcome', pageBuilder: (c, s) => _fade(s, const WelcomeScreen())),
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        for (final g in ToolGroup.values)
          GoRoute(
            path: g.path,
            pageBuilder: (c, s) => _fade(s, HomeScreen(group: g)),
          ),
        GoRoute(path: '/search', pageBuilder: (c, s) => _axis(s, const SearchScreen())),
        GoRoute(path: '/transfer', pageBuilder: (c, s) => _fade(s, const TransferScreen())),
        GoRoute(
          path: '/settings',
          pageBuilder: (c, s) => _fade(s, const SettingsScreen()),
          routes: [GoRoute(path: 'presets', pageBuilder: (c, s) => _axis(s, const PresetsScreen()))],
        ),
        GoRoute(
          path: '/tool/:id',
          pageBuilder: (c, s) {
            final t = toolById(s.pathParameters['id'] ?? '');
            return _axis(s, t == null ? const HomeScreen(group: ToolGroup.photo) : t.builder());
          },
        ),
      ],
    ),
  ],
);

/// Opens a page: tabs are switched to; anything else is pushed on phones
/// (so Back returns to the tab) and replaced on wide screens, where the
/// sidebar is always there.
void openPage(BuildContext context, String path) {
  if (Breakpoints.isWide(context) || AppShell.tabs.contains(path)) {
    context.go(path);
  } else {
    context.push(path);
  }
}

/// Opens a tool by id. If it is already on the screen it stays: waiting files
/// go to it (see [PendingFilesMixin]) and not to a second, empty copy.
void openTool(BuildContext context, String id) {
  final path = toolRoutes[id] ?? '/tool/$id';
  if (GoRouter.of(context).state.uri.path != path) openPage(context, path);
}
