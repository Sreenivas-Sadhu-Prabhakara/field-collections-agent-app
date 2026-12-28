import 'package:flutter/material.dart';

import '../domain/assignment.dart';
import '../domain/book.dart';
import '../domain/entries.dart';
import '../domain/money.dart';
import '../domain/reconcile.dart';
import '../domain/rules.dart';
import 'app_scope.dart';
import 'collect_screen.dart';
import 'import_screen.dart';
import 'theme.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({required this.openSettings, super.key});
  final VoidCallback openSettings;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    final s = book.settings;
    final now = store.clock();
    final day = dayKey(now);
    final r = DayReport.build(book, day);
    final cur = s.currency;
    String m(int v) => formatMoney(v, cur);
    final t = Theme.of(context).textTheme;

    void open(Widget w) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text('Today, $day', style: t.titleLarge),
        if (!store.isPersistent)
          const Notice('This phone gave the app no storage. Nothing you enter will be kept.', strong: true),
        if (!s.isSetUp) ...[
          const Notice('Set up the business, your name and your agent code before the first collection. '
              'They go on every receipt.', strong: true),
          FilledButton(onPressed: openSettings, child: const Text('Open settings')),
        ],
        _HoursBanner(settings: s, now: now),
        const SizedBox(height: 8),
        if (book.lists[day] == null || book.lists[day]!.isEmpty)
          const Notice('No list for today. Load the list the office gave you, or add accounts one by one.')
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Figure('Accounts on the list', '${r.lines.length}'),
                Figure('Due today', m(r.due)),
                Figure('Collected against the list', m(r.collectedOnList)),
                Figure('Still short (account by account)', m(r.short), emphasis: true),
                Figure('Not visited yet', '${r.count(LineStatus.notVisited)}'),
                Figure('Cash collected (all)', m(r.cashCollected)),
              ]),
            ),
          ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: () => open(ImportScreen(day: day)),
            icon: const Icon(Icons.playlist_add),
            label: const Text('Load list'),
          ),
          OutlinedButton.icon(
            onPressed: () => _addAccount(context, day),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Add account'),
          ),
          OutlinedButton.icon(
            onPressed: s.isSetUp ? () => open(CollectScreen(listDay: day)) : null,
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Payment not on list'),
          ),
          if (s.kind == CollectorKind.lender)
            OutlinedButton.icon(
              onPressed: () => _permission(context),
              icon: const Icon(Icons.schedule),
              label: const Text('Borrower’s permission for other hours'),
            ),
        ]),
        const SizedBox(height: 8),
        for (final l in r.lines) _AccountCard(line: l, day: day, currency: cur, enabled: s.isSetUp),
        if (r.offList.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Payments from accounts not on the list', style: t.titleMedium),
          for (final c in r.offList)
            Text('${c.receiptNo} · ${c.accountName} (${c.accountId}) · ${m(c.amountMinor)} ${c.mode.label}'),
        ],
      ],
    );
  }

  Future<void> _addAccount(BuildContext context, String day) async {
    final id = TextEditingController(), name = TextEditingController(), due = TextEditingController();
    final store = StoreScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Add an account to today'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: id, decoration: const InputDecoration(labelText: 'Account id')),
            const SizedBox(height: 8),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 8),
            TextField(
              controller: due,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Due today (${store.book.settings.currency.code})'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final amount = parseAmount(due.text);
    final err = amount.isOk
        ? await store.apply((b, _, now) => b.addAccount(
            dayKey(now),
            Account(id: id.text.trim(), name: name.text.trim(), dueMinor: amount.minor!),
            now: now,
          ))
        : amount.error;
    if (context.mounted && err != null) _say(context, err);
  }

  Future<void> _permission(BuildContext context) async {
    final id = TextEditingController(), name = TextEditingController(), note = TextEditingController();
    final store = StoreScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Borrower’s permission for other hours'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Record only an express permission the borrower gave, and how. '
                'In India it lifts the 08:00–19:00 limit only from 1 Jan 2027.'),
            const SizedBox(height: 8),
            TextField(controller: id, decoration: const InputDecoration(labelText: 'Account id')),
            const SizedBox(height: 8),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Borrower’s name')),
            const SizedBox(height: 8),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'How it was given (e.g. signed note, date)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Record')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final err = await store.apply((b, eid, now) => b.recordPermission(id.text, name.text, note.text, id: eid, now: now));
    if (context.mounted) _say(context, err ?? 'Permission recorded.');
  }
}

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

class _HoursBanner extends StatelessWidget {
  const _HoursBanner({required this.settings, required this.now});
  final Settings settings;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final rule = settings.hoursRule;
    if (rule == null) return const SizedBox.shrink();
    final inside = rule.allows(now);
    final unverified = !rule.verified && !settings.phHoursConfirmed;
    final cert = settings.country == Country.india && settings.certificateNo.trim().isEmpty
        ? 'No recovery-agent certificate is recorded in Settings; under RBI’s directions existing agents '
            'must get the IIBF certificate within one year of 1 Jan 2027.'
        : '';
    return Notice(
      [
        '${inside ? 'Inside' : 'OUTSIDE'} the contact hours ${rule.window}'
            '${unverified ? ' (UNVERIFIED — check current rules and confirm in Settings)' : ''}.',
        if (!inside) 'Recovery visits cannot be recorded now.',
        if (cert.isNotEmpty) cert,
      ].join(' '),
      strong: !inside || unverified,
      icon: Icons.schedule,
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.line, required this.day, required this.currency, required this.enabled});
  final DayLine line;
  final String day;
  final Currency currency;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final a = line.account;
    final s = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final done = line.status == LineStatus.paid || line.status == LineStatus.over;
    String m(int v) => formatMoney(v, currency);
    void open(bool paying) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CollectScreen(listDay: day, account: a, startAsVisit: !paying),
    ));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(a.name, style: t.titleMedium),
          Text('Account ${a.id}${a.address.isEmpty ? '' : ' · ${a.address}'}',
              style: t.bodyMedium?.copyWith(color: s.onSurfaceVariant)),
          const SizedBox(height: 6),
          Figure('Due today', m(a.dueMinor)),
          Figure('Collected', m(line.collected)),
          if (line.short > 0) Figure('Still due', m(line.short), emphasis: true),
          if (line.excess > 0) Figure('Above due', m(line.excess), emphasis: true),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: Chip(
              label: Text(line.status.label),
              backgroundColor: done ? s.primaryContainer : s.surfaceContainerHighest,
              labelStyle: TextStyle(color: done ? s.onPrimaryContainer : s.onSurface),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(onPressed: enabled ? () => open(true) : null, child: const Text('Collect')),
            OutlinedButton(onPressed: enabled ? () => open(false) : null, child: const Text('No payment')),
          ]),
        ]),
      ),
    );
  }
}
