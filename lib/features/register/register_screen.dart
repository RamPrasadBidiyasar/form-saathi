import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/tokens.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ops/small_ops.dart';
import '../../core/register_store.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/results.dart';
import '../../core/widgets/tool_scaffold.dart';

final _money = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// A simple day book: who came, for what, how much, paid or pending.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  DateTime _day = DateTime.now();
  bool _pendingOnly = false;

  Future<void> _edit([Entry? e]) async {
    final saved = await showModalBottomSheet<Entry>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EntryForm(entry: e, day: _day),
    );
    if (saved != null) await ref.read(registerProvider.notifier).upsert(saved);
  }

  Future<void> _export(List<Entry> list) async {
    final rows = <List<Object?>>[
      ['Date', 'Time', 'Name', 'Mobile', 'Service', 'Charge', 'Paid', 'Note'],
      for (final e in list.reversed)
        [DateFormat('dd-MM-yyyy').format(e.at), DateFormat.Hm().format(e.at), e.name, e.mobile, e.service, e.charge, e.paid ? 'Yes' : 'No', e.note],
    ];
    final f = await Jobs.instance.save('register_${DateFormat('yyyy-MM').format(_day)}.csv', toCsv(rows).codeUnits.isEmpty ? [] : _utf8(toCsv(rows)));
    if (mounted) await showResult(context, [f], note: context.tr('Excel में खुल जाएगी', 'Opens in Excel'));
  }

  static List<int> _utf8(String s) => const Utf8Encoder().convert(s);

  @override
  Widget build(BuildContext context) {
    final c = context.fs;
    final async = ref.watch(registerProvider);
    final all = async.value ?? const <Entry>[];
    final today = all.where((e) => _sameDay(e.at, _day)).toList();
    final shown = _pendingOnly ? all.where((e) => !e.paid).toList() : today;
    final total = today.fold<double>(0, (a, e) => a + e.charge);
    final got = today.where((e) => e.paid).fold<double>(0, (a, e) => a + e.charge);
    final pendingAll = all.where((e) => !e.paid).fold<double>(0, (a, e) => a + e.charge);
    final month = all.where((e) => e.at.year == _day.year && e.at.month == _day.month).toList();
    final isToday = _sameDay(_day, DateTime.now());

    Widget figure(String label, double v, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.labelMedium),
          CountText(
            value: v,
            format: (x) => _money.format(x),
            style: context.text.titleLarge?.copyWith(color: color),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(context.tr('ग्राहक रजिस्टर', 'Customer register')),
        actions: [
          IconButton(
            tooltip: context.tr('इस महीने का Excel (CSV)', 'This month as Excel (CSV)'),
            onPressed: month.isEmpty ? null : () => _export(month),
            icon: const Icon(Icons.table_view_outlined),
          ),
          const SizedBox(width: Space.s),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(context.tr('नई एंट्री', 'New entry')),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.s, Space.m, Space.s, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context.tr('पिछला दिन', 'Previous day'),
                      onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1))),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: Radii.sm,
                        onTap: () async {
                          final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime.now());
                          if (d != null) setState(() => _day = d);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            isToday
                                ? context.tr('आज · ${DateFormat('d MMM').format(_day)}', 'Today · ${DateFormat('d MMM').format(_day)}')
                                : DateFormat('EEE, d MMM yyyy').format(_day),
                            textAlign: TextAlign.center,
                            style: context.text.titleMedium,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('अगला दिन', 'Next day'),
                      onPressed: isToday ? null : () => setState(() => _day = _day.add(const Duration(days: 1))),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.all(Space.l),
                padding: const EdgeInsets.all(Space.l),
                decoration: BoxDecoration(color: c.surface, borderRadius: Radii.lg),
                child: Row(
                  children: [
                    figure(context.tr('कुल काम', 'Billed'), total),
                    figure(context.tr('मिले', 'Received'), got),
                    figure(context.tr('बाकी (सब दिन)', 'Pending (all)'), pendingAll, color: pendingAll > 0 ? c.danger : null),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.l),
                child: Wrap(
                  spacing: Space.s,
                  children: [
                    ChoiceChip(
                      label: Text(context.tr('इस दिन (${today.length})', 'This day (${today.length})')),
                      selected: !_pendingOnly,
                      onSelected: (_) => setState(() => _pendingOnly = false),
                    ),
                    ChoiceChip(
                      label: Text(context.tr('सारे बाकी (${all.where((e) => !e.paid).length})', 'All pending (${all.where((e) => !e.paid).length})')),
                      selected: _pendingOnly,
                      onSelected: (_) => setState(() => _pendingOnly = true),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.s),
              if (async.isLoading)
                const Padding(
                  padding: EdgeInsets.all(Space.xl),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (shown.isEmpty)
                EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: _pendingOnly ? context.tr('कोई बकाया नहीं', 'Nothing pending') : context.tr('इस दिन कोई एंट्री नहीं', 'No entries this day'),
                  body: context.tr('रजिस्टर सिर्फ़ इसी डिवाइस में रहता है।', 'The register stays on this device only.'),
                )
              else
                for (final (i, e) in shown.indexed)
                  EnterFade(
                    key: ValueKey(e.id),
                    delay: Duration(milliseconds: 15 * i.clamp(0, 20)),
                    child: Dismissible(
                      key: ValueKey('d${e.id}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: Space.xl),
                        color: c.dangerSoft,
                        child: Icon(Icons.delete_outline, color: c.danger),
                      ),
                      onDismissed: (_) {
                        ref.read(registerProvider.notifier).remove(e.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(context.tr('एंट्री हटाई', 'Entry removed')),
                            action: SnackBarAction(label: context.tr('वापस लाएँ', 'Undo'), onPressed: () => ref.read(registerProvider.notifier).upsert(e)),
                          ),
                        );
                      },
                      child: ListTile(
                        onTap: () => _edit(e),
                        title: Text(e.name.isEmpty ? e.service : '${e.name} · ${e.service}', overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          [
                            if (_pendingOnly) DateFormat('d MMM').format(e.at),
                            DateFormat.Hm().format(e.at),
                            if (e.mobile.isNotEmpty) e.mobile,
                            if (e.note.isNotEmpty) e.note,
                          ].join(' · '),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(_money.format(e.charge), style: context.text.titleSmall),
                            InkWell(
                              onTap: () => ref.read(registerProvider.notifier).upsert(e.copyWith(paid: !e.paid)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  e.paid ? context.tr('मिल गया', 'Paid') : context.tr('बाकी', 'Pending'),
                                  style: context.text.labelMedium?.copyWith(color: e.paid ? c.muted : c.danger),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryForm extends StatefulWidget {
  const _EntryForm({this.entry, required this.day});
  final Entry? entry;
  final DateTime day;

  @override
  State<_EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<_EntryForm> {
  late final _name = TextEditingController(text: widget.entry?.name);
  late final _mobile = TextEditingController(text: widget.entry?.mobile);
  late final _charge = TextEditingController(text: widget.entry == null ? '' : widget.entry!.charge.toStringAsFixed(0));
  late final _note = TextEditingController(text: widget.entry?.note);
  late String _service = widget.entry?.service ?? defaultServices.first;
  late bool _paid = widget.entry?.paid ?? true;

  @override
  void dispose() {
    for (final c in [_name, _mobile, _charge, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final now = DateTime.now();
    final at = widget.entry?.at ?? DateTime(widget.day.year, widget.day.month, widget.day.day, now.hour, now.minute);
    Navigator.pop(
      context,
      Entry(
        id: widget.entry?.id ?? 'e${now.microsecondsSinceEpoch}',
        at: at,
        name: _name.text.trim(),
        mobile: _mobile.text.trim(),
        service: _service,
        charge: double.tryParse(_charge.text.trim()) ?? 0,
        paid: _paid,
        note: _note.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.entry == null ? context.tr('नई एंट्री', 'New entry') : context.tr('एंट्री बदलें', 'Edit entry'), style: context.text.titleLarge),
              const SizedBox(height: Space.l),
              Wrap(
                spacing: Space.s,
                runSpacing: Space.s,
                children: [
                  for (final s in defaultServices) ChoiceChip(label: Text(s), selected: _service == s, onSelected: (_) => setState(() => _service = s)),
                ],
              ),
              const SizedBox(height: Space.l),
              TextField(
                controller: _name,
                autofocus: widget.entry == null,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: context.tr('ग्राहक का नाम', 'Customer name')),
              ),
              const SizedBox(height: Space.m),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _mobile,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(labelText: context.tr('मोबाइल', 'Mobile')),
                    ),
                  ),
                  const SizedBox(width: Space.m),
                  SizedBox(
                    width: 130,
                    child: TextField(
                      controller: _charge,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: context.tr('शुल्क', 'Charge'), prefixText: '₹ '),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.m),
              TextField(
                controller: _note,
                decoration: InputDecoration(labelText: context.tr('नोट (जैसे आवेदन संख्या)', 'Note (e.g. application no.)')),
              ),
              SwitchRow(title: context.tr('पैसे मिल गए', 'Paid'), value: _paid, onChanged: (v) => setState(() => _paid = v)),
              const SizedBox(height: Space.m),
              FilledButton(onPressed: _save, child: Text(context.tr('सेव करें', 'Save'))),
            ],
          ),
        ),
      ),
    );
  }
}
