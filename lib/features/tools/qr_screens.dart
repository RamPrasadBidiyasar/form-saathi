import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/ops/background.dart';
import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/pdf_ops.dart';
import '../../core/ops/small_ops.dart';
import '../../core/settings.dart';
import '../../core/widgets/drop_zone.dart';
import '../../core/widgets/editors.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/pending.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

enum QrType { link, upi, text, wifi, phone }

class QrMakerScreen extends ConsumerStatefulWidget {
  const QrMakerScreen({super.key});

  @override
  ConsumerState<QrMakerScreen> createState() => _QrMakerScreenState();
}

class _QrMakerScreenState extends ConsumerState<QrMakerScreen> {
  QrType _type = QrType.link;
  final _a = TextEditingController();
  final _b = TextEditingController();
  final _c = TextEditingController();
  final _title = TextEditingController();
  final _card = GlobalKey();
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _title.text = s.shopName;
    for (final c in [_a, _b, _c, _title]) {
      c.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() => _saved = false);
  }

  @override
  void dispose() {
    for (final c in [_a, _b, _c, _title]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setType(QrType t) {
    final s = ref.read(settingsProvider);
    setState(() {
      _type = t;
      _a.clear();
      _b.clear();
      _c.clear();
      if (t == QrType.upi) {
        _a.text = s.upiId;
        _b.text = s.shopName;
      }
      _saved = false;
    });
  }

  String? get _data {
    final a = _a.text.trim();
    switch (_type) {
      case QrType.link:
        if (a.isEmpty) return null;
        return a.contains('://') ? a : 'https://$a';
      case QrType.upi:
        if (!isValidVpa(a)) return null;
        return upiUri(vpa: a, name: _b.text, amount: double.tryParse(_c.text.trim()));
      case QrType.text:
        return a.isEmpty ? null : _a.text;
      case QrType.wifi:
        return a.isEmpty ? null : wifiQr(ssid: a, password: _b.text);
      case QrType.phone:
        return a.isEmpty ? null : 'tel:${a.replaceAll(' ', '')}';
    }
  }

  String get _caption => switch (_type) {
    QrType.upi => [
      context.tr('UPI से भुगतान करें', 'Pay with UPI'),
      if ((double.tryParse(_c.text.trim()) ?? 0) > 0) '₹ ${_c.text.trim()}',
      _a.text.trim(),
    ].join('  ·  '),
    QrType.wifi => 'Wi-Fi: ${_a.text.trim()}',
    QrType.link => _a.text.trim(),
    QrType.phone => _a.text.trim(),
    QrType.text => '',
  };

  Future<ui.Image> _capture() async {
    final boundary = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return boundary.toImage(pixelRatio: 4);
  }

  Future<void> _savePng() async {
    final img = await _capture();
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = await Jobs.instance.save('qr_${_type.name}.png', data!.buffer.asUint8List());
    if (!mounted) return;
    setState(() => _saved = true);
    await showResult(context, [f]);
  }

  Future<void> _print() async {
    final img = await _capture();
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final pdf = await singleImagePdf(data!.buffer.asUint8List(), widthMm: 120);
    await Printing.layoutPdf(onLayout: (_) async => pdf, name: 'qr-card');
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final c = context.fs;

    List<Widget> fields() => switch (_type) {
      QrType.link => [
        TextField(
          controller: _a,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(labelText: context.tr('वेबसाइट या लिंक', 'Website or link'), hintText: 'sso.rajasthan.gov.in'),
        ),
      ],
      QrType.upi => [
        TextField(
          controller: _a,
          decoration: InputDecoration(
            labelText: 'UPI ID',
            hintText: 'shopname@okbank',
            errorText: _a.text.isNotEmpty && !isValidVpa(_a.text) ? context.tr('UPI ID सही नहीं लग रही', 'This does not look like a UPI ID') : null,
          ),
        ),
        const SizedBox(height: Space.m),
        TextField(
          controller: _b,
          decoration: InputDecoration(labelText: context.tr('दुकान या नाम', 'Shop or name')),
        ),
        const SizedBox(height: Space.m),
        TextField(
          controller: _c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: context.tr('राशि (चाहें तो)', 'Amount (optional)'), prefixText: '₹ '),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () {
              ref.read(settingsProvider.notifier).setShop(upi: _a.text, name: _b.text);
              showError(context, context.tr('सेटिंग में सेव हो गया', 'Saved in settings'));
            },
            child: Text(context.tr('यह UPI ID हमेशा के लिए सेव करें', 'Remember this UPI ID')),
          ),
        ),
      ],
      QrType.text => [
        TextField(
          controller: _a,
          maxLines: 4,
          decoration: InputDecoration(labelText: context.tr('टेक्स्ट', 'Text')),
        ),
      ],
      QrType.wifi => [
        TextField(
          controller: _a,
          decoration: InputDecoration(labelText: context.tr('Wi-Fi का नाम', 'Wi-Fi name')),
        ),
        const SizedBox(height: Space.m),
        TextField(
          controller: _b,
          decoration: InputDecoration(labelText: context.tr('पासवर्ड', 'Password')),
        ),
      ],
      QrType.phone => [
        TextField(
          controller: _a,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: context.tr('मोबाइल नंबर', 'Mobile number')),
        ),
      ],
    };

    // The card is always black on white so any phone can scan it.
    final card = RepaintBoundary(
      key: _card,
      child: Container(
        width: 300,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: Radii.lg,
          border: Border.all(color: c.rule),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_title.text.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _title.text.trim(),
                  textAlign: TextAlign.center,
                  style: context.text.titleLarge?.copyWith(color: const Color(0xFF15171C)),
                ),
              ),
            AspectRatio(
              aspectRatio: 1,
              child: FadeSwitch(
                child: data == null
                    ? Container(
                        key: const ValueKey('empty'),
                        color: const Color(0xFFF4F6FA),
                        alignment: Alignment.center,
                        child: Text(context.tr('जानकारी भरें', 'Fill in the details'), style: const TextStyle(color: Color(0xFF5B6270))),
                      )
                    : QrImageView(
                        key: const ValueKey('qr'),
                        data: data,
                        padding: EdgeInsets.zero,
                        backgroundColor: Colors.white,
                        errorCorrectionLevel: QrErrorCorrectLevel.M,
                        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF15171C)),
                        dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF15171C)),
                      ),
              ),
            ),
            if (_caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _caption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF15171C), fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
      ),
    );

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Space.s,
          runSpacing: Space.s,
          children: [
            for (final (t, hi, en) in [
              (QrType.link, 'लिंक', 'Link'),
              (QrType.upi, 'UPI भुगतान', 'UPI payment'),
              (QrType.text, 'टेक्स्ट', 'Text'),
              (QrType.wifi, 'Wi-Fi', 'Wi-Fi'),
              (QrType.phone, 'फ़ोन', 'Phone'),
            ])
              ChoiceChip(label: Text(context.tr(hi, en)), selected: _type == t, onSelected: (_) => _setType(t)),
          ],
        ),
        const SizedBox(height: Space.l),
        AnimatedSize(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          child: Column(key: ValueKey(_type), crossAxisAlignment: CrossAxisAlignment.stretch, children: fields()),
        ),
        const SizedBox(height: Space.m),
        TextField(
          controller: _title,
          decoration: InputDecoration(labelText: context.tr('ऊपर का शीर्षक (चाहें तो)', 'Heading on the card (optional)')),
        ),
      ],
    );

    return ToolScaffold(
      title: context.tr('QR कोड बनाएँ', 'Make a QR code'),
      step: data == null ? 1 : (_saved ? 3 : 2),
      body: ListView(
        padding: const EdgeInsets.all(Space.l),
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: form),
                const SizedBox(width: Space.xl),
                card,
              ],
            )
          else ...[
            Center(child: card),
            const SizedBox(height: Space.xl),
            form,
          ],
        ],
      ),
      bottom: ActionBar(
        secondary: OutlinedButton.icon(
          onPressed: data == null ? null : _print,
          icon: const Icon(Icons.print_outlined),
          label: Text(context.tr('प्रिंट', 'Print')),
        ),
        primary: FilledButton.icon(
          onPressed: data == null ? null : _savePng,
          icon: const Icon(Icons.download_outlined),
          label: Text(context.tr('फ़ोटो सेव करें', 'Save image')),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ reader

class QrReaderScreen extends ConsumerStatefulWidget {
  const QrReaderScreen({super.key});

  @override
  ConsumerState<QrReaderScreen> createState() => _QrReaderScreenState();
}

class _QrReaderScreenState extends ConsumerState<QrReaderScreen> with PendingFilesMixin {
  String? _image;
  String? _text;
  bool _busy = false;

  @override
  void onFiles(List<String> paths) => _read(paths.first);

  Future<void> _read(String path) async {
    setState(() {
      _image = path;
      _text = null;
      _busy = true;
    });
    final bytes = await File(path).readAsBytes();
    final t = await runQrDecode(bytes);
    if (mounted) {
      setState(() {
        _text = t;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _text;
    final uri = t == null ? null : Uri.tryParse(t);
    final isWeb = uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
    final isUpi = uri != null && uri.scheme == 'upi';
    return ToolScaffold(
      title: context.tr('QR पढ़ें', 'Read a QR code'),
      step: _image == null ? 0 : (t == null ? 1 : 2),
      body: FadeSwitch(
        child: _image == null
            ? ListView(
                key: const ValueKey('pick'),
                children: [DropZone(kind: Pick.images, multiple: false, camera: true, icon: Icons.qr_code_scanner_outlined, onFiles: onFiles)],
              )
            : ListView(
                key: const ValueKey('res'),
                padding: const EdgeInsets.all(Space.l),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FileThumb(_image!, size: 96),
                      const SizedBox(width: Space.l),
                      Expanded(
                        child: _busy
                            ? Text(context.tr('पढ़ रहे हैं…', 'Reading…'), style: context.text.bodyLarge)
                            : t == null
                            ? Text(
                                context.tr(
                                  'इस फ़ोटो में QR नहीं मिला। QR पास से, सीधा और साफ़ लें।',
                                  'No QR code found. Take it closer, straight and in focus.',
                                ),
                                style: context.text.bodyLarge,
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(context.tr('QR में लिखा है', 'The QR says'), style: context.text.labelMedium),
                                  const SizedBox(height: 4),
                                  SelectableText(t, style: context.text.titleMedium),
                                  if (isUpi) ...[
                                    const SizedBox(height: Space.m),
                                    Text('UPI: ${uri.queryParameters['pa'] ?? ''}', style: context.text.titleSmall),
                                    if (uri.queryParameters['pn'] != null) Text(uri.queryParameters['pn']!, style: context.text.bodyMedium),
                                    if (uri.queryParameters['am'] != null) Text('₹ ${uri.queryParameters['am']}', style: context.text.bodyMedium),
                                  ],
                                ],
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.l),
                  Wrap(
                    spacing: Space.s,
                    runSpacing: Space.s,
                    children: [
                      if (t != null)
                        OutlinedButton.icon(onPressed: () => copyText(context, t), icon: const Icon(Icons.copy), label: Text(context.tr('कॉपी', 'Copy'))),
                      if (isWeb)
                        FilledButton.icon(
                          onPressed: () => launchUrl(uri, mode: LaunchMode.externalApplication),
                          icon: const Icon(Icons.open_in_new),
                          label: Text(context.tr('लिंक खोलें', 'Open link')),
                        ),
                      TextButton.icon(
                        onPressed: () => setState(() => _image = null),
                        icon: const Icon(Icons.refresh),
                        label: Text(context.tr('दूसरी फ़ोटो', 'Another photo')),
                      ),
                      TextButton(onPressed: () => context.go('/tool/qr'), child: Text(context.tr('नया QR बनाएँ', 'Make a QR'))),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
