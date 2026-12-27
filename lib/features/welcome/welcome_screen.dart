import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/i18n.dart';
import '../../core/settings.dart';
import '../home/shell.dart' show AppLogo;

/// Prefs key: set once the guide has been seen or skipped.
const onboardedKey = 'onboarded';

class _Page {
  const _Page(this.icon, this.title, this.body, this.points);
  final IconData icon;
  final Txt title;
  final Txt body;
  final List<(IconData, Txt)> points;
}

const _pages = [
  _Page(
    Icons.portrait_outlined,
    Txt('फ़ोटो और साइन, सही KB में', 'Photo and signature at the exact KB'),
    Txt('फ़ॉर्म जो साइज़ माँगे, वही बनाएँ। पीला निशान मतलब फ़ाइल सही है।', 'Make exactly the size the form asks for. The yellow mark means the file fits.'),
    [
      (Icons.crop_outlined, Txt('काटें और पिक्सेल साइज़ सेट करें', 'Crop and set the pixel size')),
      (Icons.straighten_outlined, Txt('KB की सीमा अपने-आप, जैसे 20–50 KB', 'KB limit done for you, e.g. 20–50 KB')),
      (Icons.badge_outlined, Txt('फ़ोटो के नीचे नाम और तारीख', 'Name and date under the photo')),
    ],
  ),
  _Page(
    Icons.picture_as_pdf_outlined,
    Txt('PDF का हर काम', 'Every PDF job'),
    Txt('जोड़ें, अलग करें, छोटा करें, स्कैन करें, प्रिंट करें।', 'Merge, split, shrink, scan and print.'),
    [
      (Icons.layers_outlined, Txt('PDF जोड़ें, पेज चुनें, 1 MB के हिस्से', 'Merge, pick pages, parts under 1 MB')),
      (Icons.compress_outlined, Txt('PDF या फ़ोटो 200 KB से कम', 'PDF or photo under 200 KB')),
      (Icons.badge_outlined, Txt('ID कार्ड और पासपोर्ट फ़ोटो शीट', 'ID card and passport photo sheets')),
    ],
  ),
  _Page(
    Icons.wifi_outlined,
    Txt('फ़ोन और कंप्यूटर, बिना इंटरनेट', 'Phone and computer, no internet'),
    Txt(
      'एक ही Wi-Fi या हॉटस्पॉट पर फ़ाइलें दोनों तरफ़ भेजें। दूसरे डिवाइस पर सिर्फ़ ब्राउज़र चाहिए।',
      'Send files both ways over the same Wi-Fi or hotspot. The other device needs only a browser.',
    ),
    [
      (Icons.share_outlined, Txt('WhatsApp में Share दबाकर फ़ॉर्म साथी चुनें', 'In WhatsApp, tap Share and pick Form Saathi')),
      (Icons.qr_code_2_outlined, Txt('कंप्यूटर पर QR स्कैन करें या लिंक खोलें', 'On the computer, scan the QR or open the link')),
      (Icons.lock_outline, Txt('फ़ाइलें इसी डिवाइस पर रहती हैं', 'Files stay on this device')),
    ],
  ),
];

/// Three short screens on first start. Skippable; can be seen again from
/// Settings.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _pager = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _finish() {
    ref.read(prefsProvider).setBool(onboardedKey, true);
    context.go('/');
  }

  void _next() {
    if (_page == _pages.length - 1) {
      _finish();
    } else {
      final d = Motion.of(context, Motion.page);
      // Reduced motion: no slide.
      d == Duration.zero ? _pager.jumpToPage(_page + 1) : _pager.nextPage(duration: d, curve: Motion.curve);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final last = _page == _pages.length - 1;
    final lang = ref.watch(settingsProvider).language;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, 0),
                  child: Row(
                    children: [
                      const AppLogo(size: 32),
                      const SizedBox(width: Space.m),
                      Expanded(child: Text(context.tr('फ़ॉर्म साथी', 'Form Saathi'), style: context.text.titleLarge)),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'hi', label: Text('हिंदी')),
                          ButtonSegment(value: 'en', label: Text('EN')),
                        ],
                        selected: {lang},
                        onSelectionChanged: (v) => ref.read(settingsProvider.notifier).setLanguage(v.first),
                      ),
                      AnimatedOpacity(
                        opacity: last ? 0 : 1,
                        duration: Motion.of(context, Motion.fast),
                        child: TextButton(onPressed: last ? null : _finish, child: Text(context.tr('छोड़ें', 'Skip'))),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pager,
                    itemCount: _pages.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, i) => _PageView(page: _pages[i]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.l),
                  child: Row(
                    children: [
                      for (var i = 0; i < _pages.length; i++)
                        AnimatedContainer(
                          duration: Motion.of(context, Motion.medium),
                          curve: Motion.curve,
                          margin: const EdgeInsets.only(right: 6),
                          width: i == _page ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(color: i == _page ? c.blue : c.rule, borderRadius: BorderRadius.circular(4)),
                        ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: _next,
                        icon: Icon(last ? Icons.check : Icons.arrow_forward),
                        label: Text(last ? context.tr('शुरू करें', 'Get started') : context.tr('आगे', 'Next')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PageView extends StatelessWidget {
  const _PageView({required this.page});
  final _Page page;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(color: c.blueSoft, borderRadius: Radii.lg),
            child: Icon(page.icon, size: 44, color: c.blue),
          ),
          const SizedBox(height: Space.xl),
          Text(page.title.of(context), style: context.text.headlineMedium),
          const SizedBox(height: Space.m),
          Text(page.body.of(context), style: context.text.bodyLarge?.copyWith(color: c.muted)),
          const SizedBox(height: Space.xl),
          for (final (icon, text) in page.points)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.l),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: c.blue),
                  const SizedBox(width: Space.m),
                  Expanded(child: Text(text.of(context), style: context.text.titleSmall)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
