import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/router.dart';
import '../../core/tools.dart';
import '../../core/transfer_server.dart';
import '../../core/widgets/editors.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

/// Two-way file transfer between this device and any phone or laptop on
/// the same Wi-Fi, or connected to this phone's hotspot (or the other way
/// round). The other device needs only its browser.
class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  late final TransferServer _server = TransferServer(
    onFile: (f) {
      if (mounted) setState(() => _received.insert(0, f));
    },
  );
  final _received = <File>[];
  List<String> _urls = const [];
  int _urlIndex = 0;
  bool _running = false;
  bool _starting = false;
  String? _error;

  String? get _url => _urls.isEmpty ? null : _urls[_urlIndex.clamp(0, _urls.length - 1)];

  @override
  void dispose() {
    _server.stop();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final urls = await _server.start();
      if (!mounted) return;
      setState(() {
        _urls = urls;
        _urlIndex = 0;
        _starting = false;
        _running = urls.isNotEmpty;
        if (urls.isEmpty) {
          _server.stop();
          _error = context.tr('यह डिवाइस किसी Wi-Fi या हॉटस्पॉट से नहीं जुड़ा है', 'This device is not on a Wi-Fi network or hotspot');
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = context.tr('शुरू नहीं हो पाया', 'Could not start');
        });
      }
    }
  }

  Future<void> _stop() async {
    await _server.stop();
    setState(() {
      _running = false;
      _urls = const [];
    });
  }

  Future<void> _share() async {
    final files = await pickFiles(Pick.any);
    if (files.isEmpty) return;
    setState(() => _server.shared.addAll(files.map(File.new)));
  }

  /// Opens a received file in a tool that can use it.
  Future<void> _useIn(File f) async {
    final options = tools.where((t) => t.takes(f.path)).toList();
    if (options.isEmpty) {
      await showResult(context, [f]);
      return;
    }
    final t = await showModalBottomSheet<ToolDef>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [for (final t in options) ListTile(leading: ToolIcon(t.icon), title: Text(t.title.of(context)), onTap: () => Navigator.pop(context, t))],
        ),
      ),
    );
    if (t == null || !mounted) return;
    final staged = await Jobs.instance.stage(p.basename(f.path), await f.readAsBytes());
    ref.read(pendingFilesProvider.notifier).set([staged]);
    if (mounted) openTool(context, t.id);
  }

  String _clean(String path) => p.basename(path).replaceFirst(RegExp(r'^\d+_'), '');

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final wide = MediaQuery.sizeOf(context).width >= 760;

    final qr = Container(
      width: 260,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: Radii.lg,
        border: Border.all(color: c.rule),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QrImageView(data: _url ?? '-', padding: EdgeInsets.zero, backgroundColor: Colors.white),
          const SizedBox(height: 10),
          SelectableText(
            _url ?? '',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF15171C), fontSize: 13),
          ),
        ],
      ),
    );

    final steps = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, hi, en) in [
          (
            1,
            'दोनों डिवाइस एक ही Wi-Fi पर हों, या लैपटॉप फ़ोन के हॉटस्पॉट से जुड़ा हो',
            'Both devices on the same Wi-Fi, or the laptop on the phone\'s hotspot',
          ),
          (2, 'दूसरे डिवाइस से QR स्कैन करें या लिंक ब्राउज़र में खोलें', 'On the other device, scan the QR or open the link in a browser'),
          (3, 'वहाँ से फ़ाइलें भेजें, या यहाँ से शेयर की फ़ाइलें डाउनलोड करें', 'Send files from there, or download the files shared from here'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: c.blueSoft,
                  child: Text('$i', style: context.text.labelMedium?.copyWith(color: c.blue)),
                ),
                const SizedBox(width: Space.m),
                Expanded(child: Text(context.tr(hi, en), style: context.text.bodyLarge)),
              ],
            ),
          ),
        if (_running && _urls.length > 1) ...[
          Text(context.tr('नेटवर्क (न खुले तो दूसरा चुनें)', 'Network (try another if it does not open)'), style: context.text.labelMedium),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final (i, u) in _urls.indexed)
                ChoiceChip(label: Text(Uri.parse(u).host), selected: i == _urlIndex, onSelected: (_) => setState(() => _urlIndex = i)),
            ],
          ),
          const SizedBox(height: Space.m),
        ],
        Text(
          context.tr(
            'इंटरनेट की ज़रूरत नहीं। Windows पहली बार अनुमति माँगे तो "Allow" दबाएँ।',
            'No internet needed. If Windows asks the first time, choose "Allow".',
          ),
          style: context.text.bodySmall,
        ),
      ],
    );

    Widget fileRow(File f, {required bool sent}) => EnterFade(
      key: ValueKey('${sent ? 's' : 'r'}${f.path}'),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: isImagePath(f.path)
            ? FileThumb(f.path, size: 44)
            : ToolIcon(isPdfPath(f.path) ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined),
        title: Text(_clean(f.path), overflow: TextOverflow.ellipsis),
        subtitle: Text(formatBytes(f.lengthSync())),
        trailing: sent
            ? IconButton(
                tooltip: context.tr('शेयर से हटाएँ', 'Stop sharing'),
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _server.shared.remove(f)),
              )
            : Wrap(
                children: [
                  TextButton(onPressed: () => _useIn(f), child: Text(context.tr('खोलें', 'Open'))),
                  IconButton(tooltip: context.tr('शेयर/सेव', 'Share / save'), onPressed: () => showResult(context, [f]), icon: const Icon(Icons.more_horiz)),
                ],
              ),
      ),
    );

    final received = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('मिली फ़ाइलें (${_received.length})', 'Received (${_received.length})'), style: context.text.titleSmall),
        if (_received.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.m),
            child: Text(_running ? context.tr('फ़ाइलों का इंतज़ार…', 'Waiting for files…') : '—', style: context.text.bodySmall),
          ),
        for (final f in _received) fileRow(f, sent: false),
      ],
    );

    final sending = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('दूसरे डिवाइस को भेजें (${_server.shared.length})', 'Send to the other device (${_server.shared.length})'),
                style: context.text.titleSmall,
              ),
            ),
            TextButton.icon(onPressed: _share, icon: const Icon(Icons.add), label: Text(context.tr('फ़ाइल जोड़ें', 'Add files'))),
          ],
        ),
        if (_server.shared.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.m),
            child: Text(
              context.tr('यहाँ जोड़ी फ़ाइलें दूसरे डिवाइस के पेज पर डाउनलोड के लिए दिखेंगी।', 'Files added here show on the other device\'s page to download.'),
              style: context.text.bodySmall,
            ),
          ),
        for (final f in _server.shared) fileRow(f, sent: true),
      ],
    );

    return ToolScaffold(
      title: context.tr('फ़ोन ↔ कंप्यूटर', 'Phone ↔ computer'),
      step: 0,
      showSteps: false,
      body: ListView(
        padding: const EdgeInsets.all(Space.l),
        children: [
          FadeSwitch(
            child: _running
                ? Wrap(
                    key: ValueKey('on$_urlIndex'),
                    spacing: Space.xl,
                    runSpacing: Space.xl,
                    children: [
                      qr,
                      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: steps),
                    ],
                  )
                : Column(
                    key: const ValueKey('off'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      steps,
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.m),
                          child: Text(_error!, style: context.text.titleSmall?.copyWith(color: c.danger)),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: Space.xl),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: received),
                const SizedBox(width: Space.xl),
                Expanded(child: sending),
              ],
            )
          else ...[
            received,
            const SizedBox(height: Space.xl),
            sending,
          ],
        ],
      ),
      bottom: ActionBar(
        primary: _running
            ? OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_circle_outlined), label: Text(context.tr('बंद करें', 'Stop')))
            : FilledButton.icon(
                onPressed: _starting ? null : _start,
                icon: const Icon(Icons.wifi_tethering),
                label: Text(context.tr('जोड़ना शुरू करें', 'Start connection')),
              ),
      ),
    );
  }
}
