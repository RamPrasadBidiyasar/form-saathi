import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design/tokens.dart';
import '../files.dart';
import '../i18n.dart';
import '../ops/pdf_ops.dart' show singleImagePdf;
import 'motion.dart';

/// The "check" card: the final file size, large, with the marigold mark
/// when it fits the limit. Marigold is used for nothing else in the app.
class SizeCard extends StatelessWidget {
  const SizeCard({super.key, required this.bytes, this.minKb, this.maxKb, this.detail, this.fits});
  final int bytes;
  final int? minKb, maxKb;
  final String? detail;
  final bool? fits;

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final ok = fits ?? ((maxKb == null || bytes <= maxKb! * 1024) && (minKb == null || bytes >= minKb! * 1024));
    final hasLimit = minKb != null || maxKb != null;
    final limit = switch ((minKb, maxKb)) {
      (int a, int b) => '$a–$b KB',
      (null, int b) => context.tr('$b KB से कम', 'under $b KB'),
      (int a, null) => context.tr('$a KB से ज़्यादा', 'over $a KB'),
      _ => '',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(context.tr('फ़ाइल साइज़', 'File size'), style: context.text.labelMedium),
        CountText(value: bytes.toDouble(), format: (v) => formatBytes(v.round()), style: context.text.headlineMedium),
        if (hasLimit) ...[
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: Motion.of(context, Motion.medium),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: ok ? c.marigoldSoft : c.dangerSoft, borderRadius: Radii.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(ok ? Icons.check_rounded : Icons.error_outline_rounded, size: 16, color: ok ? c.onMarigoldSoft : c.danger),
                const SizedBox(width: 4),
                Text(
                  ok ? context.tr('$limit में', 'within $limit') : context.tr('$limit में नहीं', 'not within $limit'),
                  style: context.text.labelMedium?.copyWith(color: ok ? c.onMarigoldSoft : c.danger),
                ),
              ],
            ),
          ),
        ],
        if (detail != null) ...[const SizedBox(height: 6), Text(detail!, style: context.text.bodySmall)],
      ],
    );
  }
}

/// Progress panel shown while a long job runs, with Cancel.
class BusyPanel extends StatelessWidget {
  const BusyPanel({super.key, required this.label, this.progress, this.onCancel});
  final String label;
  final double? progress;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: context.text.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: Space.l),
              ClipRRect(
                borderRadius: Radii.sm,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: progress ?? 0),
                  duration: Motion.of(context, Motion.medium),
                  builder: (_, v, _) => LinearProgressIndicator(value: progress == null ? null : v, minHeight: 6),
                ),
              ),
              if (progress != null) ...[const SizedBox(height: Space.s), Text('${(progress! * 100).round()}%', style: context.text.labelMedium)],
              if (onCancel != null) ...[const SizedBox(height: Space.l), OutlinedButton(onPressed: onCancel, child: Text(context.tr('रोकें', 'Cancel')))],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the saved file(s) with Share, Save as, Print and Open folder.
Future<void> showResult(BuildContext context, List<File> files, {String? note}) {
  if (files.isEmpty) return Future.value();
  final wide = Breakpoints.isWide(context);
  final content = _ResultBody(files: files, note: note);
  if (wide) {
    return showDialog(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: content),
      ),
    );
  }
  return showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => content);
}

class _ResultBody extends StatelessWidget {
  const _ResultBody({required this.files, this.note});
  final List<File> files;
  final String? note;

  bool get _printable => files.every((f) => isPdfPath(f.path) || isImagePath(f.path));

  Future<void> _share(BuildContext context) async {
    await SharePlus.instance.share(ShareParams(files: [for (final f in files) XFile(f.path)]));
  }

  Future<void> _saveAs(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var saved = 0;
    for (final f in files) {
      final uri = await FilePicker.saveFile(fileName: p.basename(f.path), bytes: await f.readAsBytes());
      if (uri != null) saved++;
    }
    if (saved > 0 && context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(context.tr('$saved फ़ाइल सेव हुई', '$saved file(s) saved'))));
    }
  }

  Future<void> _print() async {
    final f = files.first;
    final bytes = await f.readAsBytes();
    if (isPdfPath(f.path)) {
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: p.basename(f.path));
    } else {
      final pdf = await singleImagePdf(bytes, widthMm: 180);
      await Printing.layoutPdf(onLayout: (_) async => pdf, name: p.basename(f.path));
    }
  }

  Future<void> _openFolder() async {
    await launchUrl(Uri.file(files.first.parent.path));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final total = files.fold<int>(0, (a, f) => a + f.lengthSync());
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.s, Space.xl, Space.xl),
        child: EnterFade(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: c.marigoldSoft, shape: BoxShape.circle),
                    child: Icon(Icons.check_rounded, color: c.onMarigoldSoft),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(child: Text(context.tr('तैयार है', 'Ready'), style: context.text.titleLarge)),
                ],
              ),
              const SizedBox(height: Space.m),
              for (final f in files.take(4))
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(p.basename(f.path), style: context.text.titleSmall, overflow: TextOverflow.ellipsis),
                      ),
                      Text(formatBytes(f.lengthSync()), style: context.text.labelMedium),
                    ],
                  ),
                ),
              if (files.length > 4)
                Text(
                  context.tr('और ${files.length - 4} फ़ाइलें · कुल ${formatBytes(total)}', '${files.length - 4} more · ${formatBytes(total)} total'),
                  style: context.text.bodySmall,
                ),
              if (note != null) ...[const SizedBox(height: Space.s), Text(note!, style: context.text.bodySmall)],
              const SizedBox(height: Space.l),
              Wrap(
                spacing: Space.s,
                runSpacing: Space.s,
                children: [
                  FilledButton.icon(onPressed: () => _share(context), icon: const Icon(Icons.share_outlined), label: Text(context.tr('शेयर करें', 'Share'))),
                  OutlinedButton.icon(
                    onPressed: () => _saveAs(context),
                    icon: const Icon(Icons.save_alt_outlined),
                    label: Text(context.tr('यहाँ सेव करें…', 'Save as…')),
                  ),
                  if (_printable) OutlinedButton.icon(onPressed: _print, icon: const Icon(Icons.print_outlined), label: Text(context.tr('प्रिंट', 'Print'))),
                  if (isDesktop)
                    OutlinedButton.icon(
                      onPressed: _openFolder,
                      icon: const Icon(Icons.folder_outlined),
                      label: Text(context.tr('फ़ोल्डर खोलें', 'Open folder')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Snack bar for errors, in plain words.
void showError(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('कॉपी हो गया', 'Copied'))));
  }
}
