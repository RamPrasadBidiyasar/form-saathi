import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../design/tokens.dart';
import '../files.dart';
import '../i18n.dart';
import '../ops/pdf_ops.dart';

/// e-Aadhaar PDFs use the first four letters of the name in capitals plus
/// the year of birth, e.g. SURE1990. Shown as a hint, never guessed.
String aadhaarHint(BuildContext context) => context.tr(
  'ई-आधार: नाम के पहले 4 अक्षर अंग्रेज़ी कैपिटल में + जन्म का साल। जैसे SURE1990',
  'e-Aadhaar: first 4 letters of the name in CAPITALS + birth year, e.g. SURE1990',
);

Future<String?> askPassword(BuildContext context, String fileName, {bool wrong = false}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.tr('पासवर्ड डालें', 'Enter password')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(fileName, style: context.text.titleSmall, overflow: TextOverflow.ellipsis),
          const SizedBox(height: Space.m),
          TextField(
            controller: c,
            autofocus: true,
            obscureText: false,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: context.tr('पासवर्ड', 'Password'),
              errorText: wrong ? context.tr('पासवर्ड सही नहीं है', 'Wrong password') : null,
            ),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
          const SizedBox(height: Space.s),
          Text(aadhaarHint(context), style: context.text.bodySmall),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('रद्द करें', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(context, c.text), child: Text(context.tr('खोलें', 'Open'))),
      ],
    ),
  );
}

/// Returns a path to a version of [path] that opens without a password:
/// the file itself, or an unlocked copy if the person types the password.
/// Returns null if they cancel.
Future<String?> openablePdf(BuildContext context, String path) async {
  if (!await needsPassword(path)) return path;
  var wrong = false;
  while (true) {
    if (!context.mounted) return null;
    final pw = await askPassword(context, p.basename(path).replaceFirst(RegExp(r'^\d+_'), ''), wrong: wrong);
    if (pw == null) return null;
    try {
      final bytes = await unlockPdf(path, pw);
      return await Jobs.instance.stage('unlocked.pdf', bytes);
    } catch (_) {
      wrong = true;
    }
  }
}
