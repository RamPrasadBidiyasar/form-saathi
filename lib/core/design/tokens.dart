import 'package:material_ui/material_ui.dart';

/// Design tokens for Form Saathi.
///
/// One blue for actions, one marigold that only ever means "fits the limit",
/// red only for errors. Everything else is ink on paper.
@immutable
class FsColors extends ThemeExtension<FsColors> {
  const FsColors({
    required this.bg,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.rule,
    required this.blue,
    required this.onBlue,
    required this.blueSoft,
    required this.marigold,
    required this.marigoldSoft,
    required this.onMarigoldSoft,
    required this.danger,
    required this.dangerSoft,
  });

  final Color bg;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color rule;
  final Color blue;
  final Color onBlue;
  final Color blueSoft;
  final Color marigold;
  final Color marigoldSoft;
  final Color onMarigoldSoft;
  final Color danger;
  final Color dangerSoft;

  static const light = FsColors(
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFF4F6FA),
    ink: Color(0xFF15171C),
    muted: Color(0xFF5B6270),
    rule: Color(0xFFDDE2EA),
    blue: Color(0xFF1B3C8C),
    onBlue: Color(0xFFFFFFFF),
    blueSoft: Color(0xFFEAF0FC),
    marigold: Color(0xFFF4B400),
    marigoldSoft: Color(0xFFFFF4CC),
    onMarigoldSoft: Color(0xFF5C4000),
    danger: Color(0xFFC62828),
    dangerSoft: Color(0xFFFDECEC),
  );

  static const dark = FsColors(
    bg: Color(0xFF0D1120),
    surface: Color(0xFF131A30),
    ink: Color(0xFFECEFF7),
    muted: Color(0xFFA4ABBB),
    rule: Color(0xFF283252),
    blue: Color(0xFF8FB0FF),
    onBlue: Color(0xFF0D1120),
    blueSoft: Color(0xFF1A2547),
    marigold: Color(0xFFF4B400),
    marigoldSoft: Color(0xFF3A2E00),
    onMarigoldSoft: Color(0xFFFFE08A),
    danger: Color(0xFFFF8A80),
    dangerSoft: Color(0xFF3A1616),
  );

  @override
  FsColors copyWith() => this;

  @override
  FsColors lerp(FsColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return FsColors(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      rule: l(rule, other.rule),
      blue: l(blue, other.blue),
      onBlue: l(onBlue, other.onBlue),
      blueSoft: l(blueSoft, other.blueSoft),
      marigold: l(marigold, other.marigold),
      marigoldSoft: l(marigoldSoft, other.marigoldSoft),
      onMarigoldSoft: l(onMarigoldSoft, other.onMarigoldSoft),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
    );
  }
}

/// 4-point spacing scale.
abstract final class Space {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class Radii {
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const BorderRadius sm = BorderRadius.all(Radius.circular(s));
  static const BorderRadius md = BorderRadius.all(Radius.circular(m));
  static const BorderRadius lg = BorderRadius.all(Radius.circular(l));
}

/// Motion: short and purposeful. 150 ms for small state changes,
/// 220 ms for content swaps, 300 ms for page transitions.
abstract final class Motion {
  static const fast = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 220);
  static const page = Duration(milliseconds: 300);
  static const Curve curve = Curves.easeOutCubic;
  static const Curve emphasized = Cubic(0.2, 0, 0, 1);

  /// Returns [d], or zero when the system asks for reduced motion.
  static Duration of(BuildContext context, Duration d) => MediaQuery.maybeDisableAnimationsOf(context) ?? false ? Duration.zero : d;
}

/// Layout breakpoints.
abstract final class Breakpoints {
  /// At or above this width the app shows the sidebar layout.
  static const double wide = 900;
  static bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= wide;
}

extension FsTheme on BuildContext {
  FsColors get fs => Theme.of(this).extension<FsColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
}
