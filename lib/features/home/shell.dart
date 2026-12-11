import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../transfer/transfer_session.dart';
import '../../core/share_intake.dart';
import '../../core/widgets/suggest.dart';
import '../../core/design/tokens.dart';
import '../../core/i18n.dart';
import '../../core/tools.dart';

/// Adapts to the screen: a fixed sidebar of tools on Windows and wide
/// screens, bottom tabs on phones (hidden inside a tool).
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  static const _tabs = ['/', '/transfer', '/recent', '/settings'];

  int get _tabIndex {
    if (location.startsWith('/transfer')) return 1;
    if (location.startsWith('/recent')) return 2;
    if (location.startsWith('/settings')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) => ShareListener(child: _layout(context));

  Widget _layout(BuildContext context) {
    if (Breakpoints.isWide(context)) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(width: 264, child: _Sidebar(location: location)),
            VerticalDivider(width: 1, color: context.fs.rule),
            Expanded(child: child),
          ],
        ),
      );
    }
    final showTabs = _tabs.contains(location);
    return Scaffold(
      body: child,
      bottomNavigationBar: AnimatedSwitcher(
        duration: Motion.of(context, Motion.medium),
        transitionBuilder: (c, a) => SizeTransition(sizeFactor: a, alignment: Alignment.topCenter, child: c),
        child: showTabs
            ? NavigationBar(
                key: const ValueKey('tabs'),
                selectedIndex: _tabIndex,
                onDestinationSelected: (i) => context.go(_tabs[i]),
                destinations: [
                  NavigationDestination(icon: const Icon(Icons.apps_outlined), selectedIcon: const Icon(Icons.apps), label: context.tr('टूल', 'Tools')),
                  NavigationDestination(
                    icon: const LiveDot(child: Icon(Icons.wifi_outlined)),
                    selectedIcon: const LiveDot(child: Icon(Icons.wifi)),
                    label: context.tr('ट्रांसफ़र', 'Transfer'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.history_outlined),
                    selectedIcon: const Icon(Icons.history),
                    label: context.tr('हालिया', 'Recent'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.settings_outlined),
                    selectedIcon: const Icon(Icons.settings),
                    label: context.tr('सेटिंग', 'Settings'),
                  ),
                ],
              )
            : const SizedBox.shrink(key: ValueKey('none')),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.location});
  final String location;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    Widget item({required IconData icon, required String label, required String path, bool live = false}) {
      final selected = location == path || (path != '/' && location.startsWith('$path/'));
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: 1),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: Radii.sm,
            onTap: () => context.go(path),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(color: selected ? c.blue : Colors.transparent, borderRadius: Radii.sm),
              child: Row(
                children: [
                  if (live)
                    LiveDot(child: Icon(icon, size: 20, color: selected ? c.onBlue : c.blue))
                  else
                    Icon(icon, size: 20, color: selected ? c.onBlue : c.blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(color: selected ? c.onBlue : c.ink, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(Space.l + 2, Space.l, Space.l, Space.xs),
      child: Text(t, style: context.text.labelSmall),
    );

    return ColoredBox(
      color: c.surface,
      child: SafeArea(
        child: Column(
          children: [
            InkWell(
              onTap: () => context.go('/'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.s),
                child: Row(
                  children: [
                    const AppLogo(size: 34),
                    const SizedBox(width: Space.m),
                    Flexible(
                      child: Text(context.tr('फ़ॉर्म साथी', 'Form Saathi'), style: context.text.titleLarge, overflow: TextOverflow.ellipsis, maxLines: 1),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: Space.l),
                children: [
                  item(icon: Icons.home_outlined, label: context.tr('शुरू करें', 'Start'), path: '/'),
                  for (final g in ToolGroup.values) ...[
                    head(g.label.of(context)),
                    for (final t in tools.where((t) => t.group == g && !tabRoutes.containsKey(t.id)))
                      item(icon: t.icon, label: t.title.of(context), path: t.route),
                  ],
                ],
              ),
            ),
            Divider(height: 1, color: c.rule),
            const SizedBox(height: Space.s),
            item(icon: Icons.wifi_outlined, label: context.tr('फ़ोन ↔ कंप्यूटर', 'Phone ↔ computer'), path: '/transfer', live: true),
            item(icon: Icons.history_outlined, label: context.tr('हाल की फ़ाइलें', 'Recent files'), path: '/recent'),
            item(icon: Icons.settings_outlined, label: context.tr('सेटिंग', 'Settings'), path: '/settings'),
            const SizedBox(height: Space.s),
          ],
        ),
      ),
    );
  }
}

/// The app icon, used as the logo in the sidebar and the phone header.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset('assets/icon/logo.png', width: size, height: size, filterQuality: FilterQuality.medium);
}

/// Puts a small dot on [child] while a phone ↔ computer connection is open.
class LiveDot extends ConsumerWidget {
  const LiveDot({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(transferProvider.select((s) => s.running));
    final c = context.fs;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: -3,
          top: -2,
          child: AnimatedScale(
            scale: live ? 1 : 0,
            duration: Motion.of(context, Motion.medium),
            curve: Motion.curve,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: c.blue,
                shape: BoxShape.circle,
                border: Border.all(color: c.surface, width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Receives files shared from other apps (Android) and asks which tool to
/// open them in. Sits in the shell, so it works on every screen.
class ShareListener extends ConsumerStatefulWidget {
  const ShareListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<ShareListener> createState() => _ShareListenerState();
}

class _ShareListenerState extends ConsumerState<ShareListener> {
  StreamSubscription<List<String>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = ShareIntake.incoming.listen(_open);
    ShareIntake.initial().then(_open);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _open(List<String> paths) {
    if (paths.isEmpty || !mounted) return;
    // Show it after the current frame, and ask for one: an idle app draws
    // no frames, so without this the sheet would wait for a touch.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) suggestTool(context, ref, paths);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
