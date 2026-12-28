import 'package:flutter/material.dart';

import '../domain/documents.dart';
import '../domain/entries.dart';
import '../domain/money.dart';
import '../domain/reconcile.dart';
import 'app_scope.dart';
import 'receipt_screen.dart';
import 'theme.dart';

/// The day close: the day's collections reconciled against that day's dues,
/// the cash against what was handed over, and everything still open.
class DayScreen extends StatefulWidget {
  const DayScreen({super.key});
  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> {
  String? _day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    final today = dayKey(store.clock());
    final days = {today, ...book.lists.keys, ...book.entries.map((e) => e.day)}
        .where((d) => d.compareTo(today) <= 0)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    final day = _day != null && days.contains(_day) ? _day! : today;
    final r = DayReport.build(book, day);
    final cur = r.currency;
    String m(int v) => formatMoney(v, cur);
    final t = Theme.of(context).textTheme;
    final open = r.openItems;
    final exports = book.entries.whereType<Exported>().where((x) => x.forDay == day).toList();

    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
      Text('Day close', style: t.titleLarge),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final d in days.take(10))
          ChoiceChip(label: Text(d == today ? 'Today' : d), selected: d == day, onSelected: (_) => setState(() => _day = d)),
      ]),
      const SizedBox(height: 8),
      if (open.isEmpty)
        Notice('Nothing open in this phone’s record for $day. This covers only what was recorded on this phone.',
            icon: Icons.check_circle_outline)
      else ...[
        Text('Still open for $day', style: t.titleMedium),
        for (final o in open) Notice(o, strong: true, icon: Icons.error_outline),
      ],
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Against the list', style: t.titleMedium),
            Figure('Accounts', '${r.lines.length} (${r.count(LineStatus.notVisited)} not visited)'),
            Figure('Due', m(r.due)),
            Figure('Collected against dues', m(r.collectedOnList)),
            Figure('Short, account by account', m(r.short), emphasis: true),
            Figure('Above due', m(r.excess)),
            Figure('From accounts not on the list', m(r.offListTotal)),
            const Divider(height: 20),
            Text('By how it was paid', style: t.titleMedium),
            for (final mode in book.settings.modes) Figure(mode.label, m(r.byMode(mode))),
            Figure('UPI/GCash not yet found in statement', '${r.unconfirmed.length}'),
            const Divider(height: 20),
            Text('Cash', style: t.titleMedium),
            Figure('Cash collected', m(r.cashCollected)),
            Figure('Handed over', r.handovers.isEmpty ? 'nothing recorded' : m(r.handedOver)),
            Figure('Difference', r.handovers.isEmpty ? '—' : m(r.cashGap), emphasis: true),
          ]),
        ),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: () => _handover(context, day), icon: const Icon(Icons.savings_outlined), label: const Text('Record cash handover')),
        OutlinedButton.icon(onPressed: () => _export(context, r), icon: const Icon(Icons.ios_share), label: const Text('Handover file')),
      ]),
      for (final x in exports)
        Text('Handover file produced ${x.day} ${x.clock.substring(0, 5)} with ${x.entryIds.length} entries. '
            'The app cannot know the office received it.'),
      const SizedBox(height: 12),
      Text('Accounts', style: t.titleMedium),
      if (r.lines.isEmpty) const Text('No list for this day.'),
      for (final l in r.lines)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${l.account.name} · ${l.account.id}', style: t.titleMedium),
              Text(l.status.label),
              Figure('Due', m(l.account.dueMinor)),
              Figure('Collected', '${m(l.collected)}${l.digital > 0 ? ' (${m(l.digital)} digital)' : ''}'),
              if (l.short > 0) Figure('Short', m(l.short), emphasis: true),
              if (l.excess > 0) Figure('Above due', m(l.excess), emphasis: true),
              for (final c in l.receipts) _ReceiptLink(c, cur),
              for (final v in l.visits) Text('Visit ${v.clock.substring(0, 5)}: ${v.outcome.label}'),
            ]),
          ),
        ),
      if (r.offList.isNotEmpty) ...[
        Text('Not on the list', style: t.titleMedium),
        for (final c in r.offList) _ReceiptLink(c, cur),
      ],
      if (r.voided.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Cancelled receipts', style: t.titleMedium),
        for (final (c, v) in r.voided)
          _ReceiptLink(c, cur, suffix: ' — CANCELLED ${v.day}: ${v.reason}'),
      ],
    ]);
  }

  Future<void> _handover(BuildContext context, String day) async {
    final store = StoreScope.read(context);
    final amount = TextEditingController(), who = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Cash handed over for $day'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Cash counted and handed over (${store.book.settings.currency.code})'),
            ),
            const SizedBox(height: 8),
            TextField(controller: who, decoration: const InputDecoration(labelText: 'Received by, or deposited where')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Record')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final a = parseAmount(amount.text);
    final err = a.isOk
        ? await store.apply((b, id, now) =>
            b.recordHandover(forDay: day, amountMinor: a.minor!, receivedBy: who.text, id: id, now: now))
        : a.error;
    if (context.mounted && err != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
  }

  Future<void> _export(BuildContext context, DayReport r) async {
    final store = StoreScope.read(context);
    final device = StoreScope.deviceOf(context);
    final now = store.clock();
    final csv = handoverCsv(store.book, r, producedAt: '${dayKey(now)} ${clockOf(now)}');
    final how = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Handover file for ${r.day}'),
        content: const Text('A CSV of every entry of the day and the figures above, in this app’s own layout '
            '(not an official format). Share it to the office, or copy it. There is no sync: this file is how the '
            'office gets the day.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Back')),
          OutlinedButton(onPressed: () => Navigator.pop(c, 'copy'), child: const Text('Copy')),
          FilledButton(onPressed: () => Navigator.pop(c, 'share'), child: const Text('Share')),
        ],
      ),
    );
    if (how == null) return;
    bool done;
    if (how == 'copy') {
      await device.copy(csv);
      done = true;
    } else {
      done = await device.share(csv, subject: 'Collections ${r.day}');
    }
    if (!context.mounted) return;
    if (!done) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The share was closed or failed. No file was produced.')));
      return;
    }
    final err = await store.apply((b, id, now) => b.recordExport(r.day, r.entryIdsForExport, id: id, now: now));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err ??
          (how == 'copy' ? 'Copied. Paste it to the office.' : 'Shared. The app cannot know the office received it.'))));
    }
  }
}

class _ReceiptLink extends StatelessWidget {
  const _ReceiptLink(this.c, this.cur, {this.suffix = ''});
  final Collection c;
  final Currency cur;
  final String suffix;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(receiptId: c.id))),
      child: Text('${c.receiptNo} · ${c.clock.substring(0, 5)} · ${formatMoney(c.amountMinor, cur)} ${c.mode.label}'
          '${c.onList ? '' : ' · ${c.accountName}'}$suffix'),
    ),
  );
}
