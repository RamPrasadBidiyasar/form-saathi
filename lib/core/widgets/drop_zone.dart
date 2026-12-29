import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../files.dart';
import '../i18n.dart';

/// The empty state of every tool: a large area to drop files on (Windows)
/// or tap to choose (phone), with an optional camera button.
class DropZone extends StatefulWidget {
  const DropZone({
    super.key,
    required this.kind,
    required this.onFiles,
    this.multiple = true,
    this.title,
    this.hint,
    this.camera = false,
    this.icon = Icons.upload_file_outlined,
    this.compact = false,
    this.padding = const EdgeInsets.all(Space.l),
  });

  final Pick kind;
  final bool multiple;
  final bool camera;
  final String? title;
  final String? hint;
  final IconData icon;
  final ValueChanged<List<String>> onFiles;

  /// One row instead of a tall area: icon, text, button. For the desktop home.
  final bool compact;
  final EdgeInsetsGeometry padding;

  @override
  State<DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<DropZone> {
  bool _hover = false;
  bool _busy = false;

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final files = await pickFiles(widget.kind, multiple: widget.multiple);
      if (files.isNotEmpty) widget.onFiles(files);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _camera() async {
    final f = await takePhoto();
    if (f != null) widget.onFiles([f]);
  }

  Future<void> _dropped(DropDoneDetails d) async {
    setState(() => _hover = false);
    final paths = <String>[];
    for (final x in d.files) {
      if (!acceptsPath(widget.kind, x.name)) continue;
      paths.add(await Jobs.instance.stage(x.name, await x.readAsBytes()));
      if (!widget.multiple) break;
    }
    if (paths.isNotEmpty) widget.onFiles(paths);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final what = switch (widget.kind) {
      Pick.images => context.tr('फ़ोटो', 'photos'),
      Pick.pdfs => 'PDF',
      Pick.imagesOrPdfs => context.tr('फ़ोटो या PDF', 'photos or PDFs'),
      Pick.documents => context.tr('PDF या Word फ़ाइल', 'PDF or Word files'),
      Pick.readable || Pick.any => context.tr('फ़ाइलें', 'files'),
    };
    final title = Text(
      widget.title ?? (isDesktop ? context.tr('$what यहाँ छोड़ें', 'Drop $what here') : context.tr('$what चुनें', 'Choose $what')),
      style: widget.compact ? context.text.titleMedium : context.text.titleLarge,
      textAlign: widget.compact ? TextAlign.start : TextAlign.center,
      maxLines: widget.compact ? 1 : null,
      overflow: widget.compact ? TextOverflow.ellipsis : null,
    );
    final hintText =
        widget.hint ??
        (isDesktop
            ? context.tr('या नीचे बटन से चुनें (Ctrl+O)', 'or use the button below (Ctrl+O)')
            : context.tr('गैलरी या फ़ाइलों से चुनें', 'From your gallery or files'));
    final hint = Text(
      hintText,
      style: context.text.bodySmall,
      textAlign: widget.compact ? TextAlign.start : TextAlign.center,
      maxLines: widget.compact ? 2 : null,
      overflow: widget.compact ? TextOverflow.ellipsis : null,
    );
    final size = widget.compact ? 56.0 : 76.0;
    final icon = AnimatedScale(
      scale: _hover ? 1.08 : 1,
      duration: Motion.of(context, Motion.fast),
      curve: Motion.curve,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c.blueSoft, shape: BoxShape.circle),
        child: Icon(widget.icon, size: size * 0.5, color: c.blue),
      ),
    );
    final choose = FilledButton.icon(
      onPressed: _busy ? null : _pick,
      icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.folder_open_outlined),
      label: Text(context.tr('फ़ाइल चुनें', 'Choose file')),
    );
    final cam = widget.camera && hasCamera
        ? OutlinedButton.icon(onPressed: _camera, icon: const Icon(Icons.photo_camera_outlined), label: Text(context.tr('कैमरा', 'Camera')))
        : null;
    // Files never leave the device: said quietly under every empty tool.
    final trust = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.lock_outline_rounded, size: 14, color: c.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            isDesktop
                ? context.tr('फ़ाइलें इसी कंप्यूटर पर रहती हैं', 'Files stay on this computer')
                : context.tr('फ़ाइलें इसी फ़ोन में रहती हैं', 'Files stay on this phone'),
            style: context.text.labelSmall?.copyWith(color: c.muted),
          ),
        ),
      ],
    );

    final zone = AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      curve: Motion.curve,
      padding: widget.compact
          ? const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.l)
          : const EdgeInsets.fromLTRB(Space.xl, Space.xxl, Space.xl, Space.xl),
      decoration: BoxDecoration(
        color: _hover ? c.blueSoft : (widget.compact ? c.surface : c.bg),
        borderRadius: BorderRadius.circular(widget.compact ? Radii.l : 20),
        border: Border.all(color: _hover ? c.blue : c.rule, width: _hover ? 2 : 1),
        boxShadow: widget.compact || _hover ? null : [BoxShadow(color: c.blue.withValues(alpha: 0.06), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: widget.compact
          ? Row(
              children: [
                icon,
                const SizedBox(width: Space.l),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, const SizedBox(height: 4), hint],
                  ),
                ),
                const SizedBox(width: Space.l),
                Wrap(spacing: Space.s, runSpacing: Space.s, children: [choose, ?cam]),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(height: Space.l),
                title,
                const SizedBox(height: 6),
                hint,
                const SizedBox(height: Space.xl),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 48, child: choose),
                      if (cam != null) ...[const SizedBox(height: Space.s), SizedBox(height: 48, child: cam)],
                    ],
                  ),
                ),
                const SizedBox(height: Space.l),
                trust,
              ],
            ),
    );

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.keyO, control: true): _pick},
      child: Focus(
        autofocus: isDesktop,
        child: DropTarget(
          onDragEntered: (_) => setState(() => _hover = true),
          onDragExited: (_) => setState(() => _hover = false),
          onDragDone: _dropped,
          child: Padding(padding: widget.padding, child: zone),
        ),
      ),
    );
  }
}
