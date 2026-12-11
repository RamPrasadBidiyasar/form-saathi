import 'package:flutter/widgets.dart';

/// Hindi-first bilingual text. Strings live next to the UI that uses them:
/// `context.tr('साइज़ कम करें', 'Reduce size')`.
extension Tr on BuildContext {
  bool get isHindi => Localizations.localeOf(this).languageCode == 'hi';
  String tr(String hi, String en) => isHindi ? hi : en;
}

/// A pair of strings for places without a BuildContext (models, registries).
class Txt {
  const Txt(this.hi, this.en);
  final String hi;
  final String en;
  String of(BuildContext context) => context.tr(hi, en);
}
