import 'package:flutter/material.dart';

import '../domain/documents.dart';
import '../domain/entries.dart';
import 'app_scope.dart';
import 'theme.dart';

/// One receipt: the text the customer gets, and what has been done with it.
class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({required this.receiptId, super.key});
  final String receiptId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    final c = book.byId(receiptId) as Collection;
    final voids = book.entries.whereType<VoidEntry>().where((v) => v.targetId == c.id);
    final cancel = voids.isEmpty ? null : voids.first;
    final sent = book.entries.whereType<MarkedSent>().where((s) => s.targetId == c.id);
    final confirmed = book.entries.whereType<Confirmed>().where((s) => s.targetId == c.id);
    final text = receiptText(c, cancelled: cancel != null);
    final device = StoreScope.deviceOf(context);

    void say(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

    return Scaffold(
      appBar: AppBar(title: Text(c.receiptNo)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (cancel != null)
            Notice('CANCELLED on ${cancel.day} ${cancel.clock.substring(0, 5)}: ${cancel.reason}. '
                'Not counted in any total.', strong: true),
          Card(child: Padding(padding: const EdgeInsets.all(14), child: SelectionArea(child: Text(text)))),
          if (c.geoIssues.isNotEmpty) Notice('Location: ${c.geoIssues.join('; ')}', strong: true, icon: Icons.place_outlined),
          if (c.hoursReason != HoursReason.noRule && c.hoursReason != HoursReason.inside)
            Notice('Recorded outside ${c.hoursWindow}: ${c.hoursReason.label}', icon: Icons.schedule),
          Notice(sent.isEmpty
              ? 'Prepared, not marked as sent. The app cannot send anything itself: share it, then mark it sent.'
              : 'You marked this as sent on ${sent.first.day} ${sent.first.clock.substring(0, 5)}. '
                  'The app cannot confirm the customer received it.'),
          if (c.mode.isDigital)
            Notice(confirmed.isEmpty
                ? '${c.mode.label} payment NOT yet found in the receiving statement. Until it is, it is only what '
                    'the customer’s screen showed.'
                : 'Marked as found in the statement on ${confirmed.first.day}.'
                    '${confirmed.first.note.isEmpty ? '' : ' ${confirmed.first.note}'}',
                strong: confirmed.isEmpty),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: () async {
                final ok = await device.share(text, subject: 'Receipt ${c.receiptNo}');
                if (context.mounted && !ok) say('The share sheet was closed or failed. Nothing was sent.');
              },
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await device.copy(text);
                if (context.mounted) say('Receipt copied.');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy'),
            ),
            if (sent.isEmpty)
              OutlinedButton(
                onPressed: () async {
                  final err = await store.apply((b, id, now) => b.markSent(c.id, id: id, now: now));
                  if (context.mounted && err != null) say(err);
                },
                child: const Text('I have sent it'),
              ),
            if (c.mode.isDigital && confirmed.isEmpty && cancel == null)
              OutlinedButton(
                onPressed: () => _confirm(context, c),
                child: const Text('Found in statement'),
              ),
            if (cancel == null)
              TextButton(onPressed: () => _cancel(context, c), child: const Text('Cancel this receipt')),
          ]),
        ]),
      ),
    );
  }

  Future<void> _ask(BuildContext context, String title, String label, String button,
      Future<String?> Function(String text) act) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, decoration: InputDecoration(labelText: label)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(button)),
        ],
      ),
    );
    if (ok != true) return;
    final err = await act(ctrl.text);
    if (context.mounted && err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _cancel(BuildContext context, Collection c) {
    final store = StoreScope.read(context);
    return _ask(context, 'Cancel ${c.receiptNo}?', 'Why (kept in the register)', 'Cancel receipt',
        (t) => store.apply((b, id, now) => b.voidReceipt(c.id, t, id: id, now: now)));
  }

  Future<void> _confirm(BuildContext context, Collection c) {
    final store = StoreScope.read(context);
    return _ask(context, 'Found ${c.reference} in the statement?', 'Note (optional), e.g. which statement',
        'Mark as found', (t) => store.apply((b, id, now) => b.confirmDigital(c.id, t, id: id, now: now)));
  }
}
