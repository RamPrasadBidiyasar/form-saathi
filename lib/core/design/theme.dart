import 'package:animations/animations.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Builds the app theme from the tokens. Four text sizes:
/// 28 title, 18 tool name, 15 body, 12 help text. Plus one "figure" style
/// (headlineMedium) used for sizes such as "68 KB".
ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? FsColors.dark : FsColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.blue,
    onPrimary: c.onBlue,
    primaryContainer: c.blueSoft,
    onPrimaryContainer: c.blue,
    secondary: c.marigold,
    onSecondary: const Color(0xFF241A00),
    secondaryContainer: c.marigoldSoft,
    onSecondaryContainer: c.onMarigoldSoft,
    error: c.danger,
    onError: c.bg,
    errorContainer: c.dangerSoft,
    onErrorContainer: c.danger,
    surface: c.bg,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.bg,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.blueSoft,
    outline: c.rule,
    outlineVariant: c.rule,
  );

  const family = 'Mukta';
  final text = TextTheme(
    headlineLarge: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.1, color: c.ink, letterSpacing: -0.4),
    headlineMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.1, color: c.ink, letterSpacing: -0.3),
    titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.2, color: c.ink),
    titleMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, height: 1.3, color: c.ink),
    titleSmall: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.3, color: c.ink),
    bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: c.ink),
    bodyMedium: TextStyle(fontSize: 15, height: 1.45, color: c.ink),
    bodySmall: TextStyle(fontSize: 13, height: 1.4, color: c.muted),
    labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, height: 1.2),
    labelMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.2, color: c.muted),
    labelSmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.2, color: c.muted),
  ).apply(fontFamily: family, fontFamilyFallback: const ['sans-serif']);

  const transitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: SharedAxisPageTransitionsBuilder(transitionType: SharedAxisTransitionType.horizontal),
      TargetPlatform.windows: SharedAxisPageTransitionsBuilder(transitionType: SharedAxisTransitionType.horizontal),
      TargetPlatform.linux: SharedAxisPageTransitionsBuilder(transitionType: SharedAxisTransitionType.horizontal),
      TargetPlatform.macOS: SharedAxisPageTransitionsBuilder(transitionType: SharedAxisTransitionType.horizontal),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    },
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: Radii.md,
    borderSide: BorderSide(color: c.rule),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: family,
    textTheme: text,
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    dividerColor: c.rule,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    pageTransitionsTheme: transitions,
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
      shape: Border(bottom: BorderSide(color: c.rule)),
    ),
    dividerTheme: DividerThemeData(color: c.rule, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 2),
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
      iconColor: c.blue,
      minVerticalPadding: 10,
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(borderSide: BorderSide(color: c.blue, width: 2)),
      errorBorder: inputBorder.copyWith(borderSide: BorderSide(color: c.danger)),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      labelStyle: text.bodyMedium?.copyWith(color: c.muted),
      floatingLabelStyle: text.labelMedium?.copyWith(color: c.blue),
      hintStyle: text.bodyMedium?.copyWith(color: c.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: const RoundedRectangleBorder(borderRadius: Radii.md),
        textStyle: text.labelLarge,
        backgroundColor: c.blue,
        foregroundColor: c.onBlue,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: const RoundedRectangleBorder(borderRadius: Radii.md),
        side: BorderSide(color: c.rule),
        foregroundColor: c.ink,
        textStyle: text.titleSmall,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 44), foregroundColor: c.blue, textStyle: text.titleSmall),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: c.rule)),
        textStyle: WidgetStatePropertyAll(text.titleSmall),
        minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.blueSoft : c.bg),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.blue : c.ink),
        animationDuration: Motion.fast,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onBlue : c.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.blue : c.surface),
      trackOutlineColor: WidgetStatePropertyAll(c.rule),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.bg,
      selectedColor: c.blueSoft,
      side: BorderSide(color: c.rule),
      labelStyle: text.labelMedium?.copyWith(color: c.ink),
      shape: const RoundedRectangleBorder(borderRadius: Radii.sm),
      showCheckmark: false,
    ),
    sliderTheme: SliderThemeData(activeTrackColor: c.blue, thumbColor: c.blue, inactiveTrackColor: c.blueSoft),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.ink,
      contentTextStyle: text.bodyMedium?.copyWith(color: c.bg),
      shape: const RoundedRectangleBorder(borderRadius: Radii.md),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: Radii.lg),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.bg,
      indicatorColor: c.blueSoft,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? text.labelSmall?.copyWith(color: c.blue, fontWeight: FontWeight.w800)
            : text.labelSmall?.copyWith(color: c.muted),
      ),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.blue : c.muted, size: 24)),
      height: 68,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.blue, linearTrackColor: c.blueSoft),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.ink, borderRadius: Radii.sm),
      textStyle: text.labelSmall?.copyWith(color: c.bg),
    ),
  );
}
