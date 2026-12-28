import 'package:flutter/material.dart';

import '../domain/assignment.dart';
import '../domain/entries.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'theme.dart';

/// Loads the office's list for a day from pasted CSV text. The whole list
/// loads or none of it does.
class ImportScreen extends StatefulWidget {
  const ImportScreen({required this.day, super.key});
  final String day;
  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _text = TextEditingController();
  ListParse? _parsed;
  late String _for = widget.day;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cur = store.book.settings.currency;
    final now = store.clock();
    final tomorrow = dayKey(DateTime(now.year, now.month, now.day + 1));
    final p = _parsed;
    final existing = store.book.lists[_for]?.length ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Load the day’s list')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Paste the list the office sent. The first line names the columns; account_id, name and due '
              'are required, phone, address, lat and lng are optional.'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final d in [dayKey(now), tomorrow])
              ChoiceChip(label: Text(d == dayKey(now) ? 'For today' : 'For tomorrow'), selected: _for == d,
                  onSelected: (_) => setState(() => _for = d)),
          ]),
          if (existing > 0)
            Notice('A list of $existing accounts is already loaded for $_for. Loading replaces it, and is refused '
                'once anything is recorded against it.', strong: true),
          const SizedBox(height: 8),
          TextField(
            controller: _text,
            minLines: 6,
            maxLines: 12,
            decoration: const InputDecoration(
              labelText: 'List (CSV)',
              hintText: 'account_id,name,due\nACC-001,Customer name,1250',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => setState(() => _parsed = null),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => setState(() => _parsed = parseAccountList(_text.text)), child: const Text('Check the list')),
          if (p != null) ...[
            for (final e in p.errors) Notice(e, strong: true, icon: Icons.error_outline),
            for (final w in p.warnings) Notice(w, icon: Icons.warning_amber_outlined),
            if (p.isOk) ...[
              Figure('Accounts', '${p.accounts.length}'),
              Figure('Total due', formatMoney(p.accounts.fold(0, (s, a) => s + a.dueMinor), cur), emphasis: true),
              Figure('With a location', '${p.accounts.where((a) => a.lat != null).length}'),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () async {
                  final err = await store.apply((b, _, now) => b.withList(_for, p.accounts, now: now));
                  if (!context.mounted) return;
                  if (err != null) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                  } else {
                    Navigator.of(context).pop();
                  }
                },
                child: Text('Load ${p.accounts.length} accounts for $_for'),
              ),
            ],
          ],
        ]),
      ),
    );
  }
}
