import 'package:flutter/material.dart';

import '../domain/entries.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'receipt_screen.dart';

/// Every entry on this phone, newest first. Nothing here can be edited or
/// deleted; a cancelled receipt stays, marked.
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final book = StoreScope.of(context).book;
    final cur = book.settings.currency;
    final voided = book.voidedIds;
    final entries = book.entries.reversed.toList();
    final t = Theme.of(context).textTheme;
    String describe(Entry e) => switch (e) {
      Collection c => '${c.receiptNo} · ${c.accountName} (${c.accountId}) · '
          '${formatMoney(c.amountMinor, cur)} ${c.mode.label}${voided.contains(c.id) ? ' · CANCELLED' : ''}'
          '${c.geoIssues.isEmpty ? '' : ' · location doubtful'}',
      Visit v => 'Visit · ${v.accountName} (${v.accountId}) · ${v.outcome.label}',
      VoidEntry v => 'Cancelled ${(book.byId(v.targetId) as Collection).receiptNo}: ${v.reason}',
      Confirmed c => 'Found in statement: ${(book.byId(c.targetId) as Collection).receiptNo}',
      MarkedSent s => 'Marked sent by you: ${(book.byId(s.targetId) as Collection).receiptNo}',
      Handover h => 'Cash handover for ${h.forDay}: ${formatMoney(h.amountMinor, cur)} to ${h.receivedBy}',
      Permission p => 'Permission for other hours: ${p.accountName} (${p.accountId}) — ${p.note}',
      Exported x => 'Handover file for ${x.forDay} produced (${x.entryIds.length} entries)',
    };
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
      Text('Register', style: t.titleLarge),
      const Text('Append-only: entries are never edited or deleted. Times are this phone’s clock when saved.'),
      const SizedBox(height: 8),
      if (entries.isEmpty) const Text('Nothing recorded yet.'),
      for (final e in entries)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(describe(e)),
          subtitle: Text('Recorded ${e.day} ${e.clock}'),
          onTap: e is Collection
              ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(receiptId: e.id)))
              : null,
        ),
    ]);
  }
}
