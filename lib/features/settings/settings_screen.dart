import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/settings.dart';
import '../../core/widgets/tool_scaffold.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final _shop = TextEditingController(text: ref.read(settingsProvider).shopName);
  late final _upi = TextEditingController(text: ref.read(settingsProvider).upiId);

  @override
  void dispose() {
    _shop.dispose();
    _upi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('सेटिंग', 'Settings')), automaticallyImplyLeading: false),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(Space.l),
            children: [
              Section(
                label: context.tr('भाषा', 'Language'),
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'hi', label: Text('हिंदी')),
                    ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {s.language},
                  onSelectionChanged: (v) => n.setLanguage(v.first),
                ),
              ),
              Section(
                label: context.tr('रंग', 'Appearance'),
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: ThemeMode.system, label: Text(context.tr('फ़ोन जैसा', 'System'))),
                    ButtonSegment(value: ThemeMode.light, label: Text(context.tr('दिन', 'Light'))),
                    ButtonSegment(value: ThemeMode.dark, label: Text(context.tr('रात', 'Dark'))),
                  ],
                  selected: {s.themeMode},
                  onSelectionChanged: (v) => n.setThemeMode(v.first),
                ),
              ),
              Section(
                label: context.tr('ग्राहक की फ़ाइलें अपने-आप हटाएँ', 'Delete customer files automatically'),
                help: context.tr(
                  'ऐप से बनी और खोली गई फ़ाइलें इतने दिन बाद हट जाती हैं। ग्राहक की निजता के लिए।',
                  'Files made or opened in the app are removed after this many days, for customer privacy.',
                ),
                child: Wrap(
                  spacing: Space.s,
                  children: [
                    for (final (d, hi, en) in [(1, '1 दिन', '1 day'), (7, '7 दिन', '7 days'), (30, '30 दिन', '30 days'), (0, 'कभी नहीं', 'Never')])
                      ChoiceChip(label: Text(context.tr(hi, en)), selected: s.autoDeleteDays == d, onSelected: (_) => n.setAutoDeleteDays(d)),
                  ],
                ),
              ),
              Section(
                label: context.tr('दुकान', 'Shop'),
                help: context.tr('QR कार्ड पर छपता है। कहीं भेजा नहीं जाता।', 'Printed on QR cards. Never sent anywhere.'),
                child: Column(
                  children: [
                    TextField(
                      controller: _shop,
                      decoration: InputDecoration(labelText: context.tr('दुकान का नाम', 'Shop name')),
                      onChanged: (v) => n.setShop(name: v),
                    ),
                    const SizedBox(height: Space.m),
                    TextField(
                      controller: _upi,
                      decoration: const InputDecoration(labelText: 'UPI ID', hintText: 'shopname@okbank'),
                      onChanged: (v) => n.setShop(upi: v),
                    ),
                  ],
                ),
              ),
              const Divider(height: Space.xl),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const ToolIcon(Icons.tune),
                title: Text(context.tr('फ़ोटो-साइन प्रीसेट', 'Photo & sign presets')),
                subtitle: Text(context.tr('अपने फ़ॉर्म के साइज़ जोड़ें, बदलें, शेयर करें', 'Add, edit and share your form sizes')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/settings/presets'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const ToolIcon(Icons.school_outlined),
                title: Text(context.tr('शुरुआती गाइड फिर देखें', 'Show the welcome guide again')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/welcome'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const ToolIcon(Icons.cleaning_services_outlined),
                title: Text(context.tr('अभी सारी फ़ाइलें हटाएँ', 'Delete all files now')),
                subtitle: Text(context.tr('हाल की फ़ाइलें और खोली गई फ़ाइलें', 'Recent and opened files')),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(context.tr('सारी फ़ाइलें हटाएँ?', 'Delete all files?')),
                      content: Text(context.tr('यह वापस नहीं होगा। सेटिंग और प्रीसेट नहीं हटेंगे।', 'This cannot be undone. Settings and presets stay.')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('रद्द करें', 'Cancel'))),
                        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.tr('हटाएँ', 'Delete'))),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  final root = Jobs.instance.root;
                  await for (final e in root.list()) {
                    await e.delete(recursive: true);
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('सब हट गया', 'All deleted'))));
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const ToolIcon(Icons.info_outline),
                title: Text(context.tr('ऐप के बारे में', 'About')),
                subtitle: Text(context.tr('ऑफ़लाइन · कोई खाता नहीं · कोई विज्ञापन नहीं', 'Offline · no account · no ads')),
                onTap: () => showLicensePage(context: context, applicationName: 'Form Saathi', applicationVersion: '1.0.0'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
