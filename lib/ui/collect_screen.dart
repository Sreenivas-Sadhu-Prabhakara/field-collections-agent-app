import 'package:flutter/material.dart';

import '../data/device.dart';
import '../domain/assignment.dart';
import '../domain/book.dart';
import '../domain/entries.dart';
import '../domain/geo.dart';
import '../domain/money.dart';
import '../domain/rules.dart';
import 'app_scope.dart';
import 'receipt_screen.dart';
import 'theme.dart';

/// Records one call at an account: money received (and its receipt), or a
/// visit with no payment. Without [account] it records a payment from an
/// account that is not on the day's list.
class CollectScreen extends StatefulWidget {
  const CollectScreen({required this.listDay, this.account, this.startAsVisit = false, super.key});
  final String listDay;
  final Account? account;
  final bool startAsVisit;

  @override
  State<CollectScreen> createState() => _CollectScreenState();
}

class _CollectScreenState extends State<CollectScreen> {
  late bool _visit = widget.startAsVisit && widget.account != null;
  final _amount = TextEditingController();
  final _ref = TextEditingController();
  final _note = TextEditingController();
  final _id = TextEditingController();
  final _name = TextEditingController();
  PayMode _mode = PayMode.cash;
  Place _place = Place.agreed;
  VisitOutcome _outcome = VisitOutcome.notMet;
  HoursReason? _reason;
  LocateResult? _loc;
  bool _locating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
  }

  @override
  void dispose() {
    for (final c in [_amount, _ref, _note, _id, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _locate() async {
    if (!mounted) return;
    setState(() => _locating = true);
    final r = await StoreScope.deviceOf(context).locate();
    if (mounted) setState(() { _loc = r; _locating = false; });
  }

  String get _accountId => widget.account?.id ?? _id.text.trim();

  Future<void> _save() async {
    final store = StoreScope.read(context);
    setState(() => _saving = true);
    String? err;
    if (_visit) {
      err = await store.apply((b, id, now) => b.recordVisit(
        listDay: widget.listDay, accountId: _accountId, accountName: _name.text, outcome: _outcome,
        place: _place, geo: _loc?.fix, geoFailure: _loc?.problem ?? (_loc == null ? 'location still being taken' : null),
        hoursReason: _reason, note: _note.text, id: id, now: now,
      ).$1);
    } else {
      final amount = parseAmount(_amount.text);
      err = amount.isOk
          ? await store.apply((b, id, now) => b.recordCollection(CollectionDraft(
              listDay: widget.listDay, accountId: _accountId, accountName: _name.text, amountMinor: amount.minor!,
              mode: _mode, reference: _ref.text, place: _place, geo: _loc?.fix,
              geoFailure: _loc?.problem ?? (_loc == null ? 'location still being taken' : null),
              hoursReason: _reason, note: _note.text,
            ), id: id, now: now).$1)
          : amount.error;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    final last = store.book.entries.last;
    if (last is Collection) {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => ReceiptScreen(receiptId: last.id)));
    } else {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Visit recorded.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final book = store.book;
    final s = book.settings;
    final now = store.clock();
    final a = widget.account;
    final amount = _amount.text.isEmpty ? null : parseAmount(_amount.text);
    final check = book.contactCheck(_accountId, now, collecting: !_visit);
    final placeWarn = book.placeWarning(_accountId, _place, now);
    final lender = s.kind == CollectorKind.lender;

    return Scaffold(
      appBar: AppBar(title: Text(a == null ? 'Payment not on the list' : a.name)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (a != null) ...[
            Text('Account ${a.id} · due today ${formatMoney(a.dueMinor, s.currency)}'),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Payment received')),
                ButtonSegment(value: true, label: Text('No payment')),
              ],
              selected: {_visit},
              onSelectionChanged: (v) => setState(() { _visit = v.first; _reason = null; }),
            ),
          ] else ...[
            const Notice('For a customer who pays but is not on today’s list. It is counted in the cash you hand '
                'over, and against a due only if this account is later added to today’s list.'),
            TextField(controller: _id, decoration: const InputDecoration(labelText: 'Account id'), onChanged: (_) => setState(() {})),
            const SizedBox(height: 8),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Customer name')),
          ],
          const SizedBox(height: 12),
          if (!_visit) ...[
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Amount received (${s.currency.code})',
                hintText: 'e.g. 1250 or 1,250.50',
                errorText: amount?.error,
                errorMaxLines: 4,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            SegmentedButton<PayMode>(
              segments: [for (final m in s.modes) ButtonSegment(value: m, label: Text(m.label))],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
            if (_mode.isDigital) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _ref,
                decoration: InputDecoration(
                  labelText: '${_mode.label} reference number',
                  helperText: 'From the customer’s payment screen. The payment counts as unchecked until you '
                      'find it in the receiving statement.',
                  helperMaxLines: 3,
                ),
              ),
            ],
          ] else ...[
            Text('What happened', style: Theme.of(context).textTheme.titleMedium),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final o in VisitOutcome.values)
                ChoiceChip(label: Text(o.label), selected: _outcome == o, onSelected: (_) => setState(() => _outcome = o)),
            ]),
          ],
          if (lender) ...[
            const SizedBox(height: 12),
            Text('Where you met', style: Theme.of(context).textTheme.titleMedium),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final p in Place.values)
                ChoiceChip(label: Text(p.label), selected: _place == p, onSelected: (_) => setState(() => _place = p)),
            ]),
            if (placeWarn != null) Notice(placeWarn, icon: Icons.home_outlined),
          ],
          if (!check.free) ...[
            Notice(
              'It is ${clockText(now)}, outside the contact hours ${check.rule!.window}. '
              '${check.blocked ? 'A recovery visit cannot be recorded now.' : 'Choose why this entry is made now:'}',
              strong: true,
              icon: Icons.schedule,
            ),
            for (final r in check.reasons)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ChoiceChip(
                  label: Text(r.label, softWrap: true),
                  selected: _reason == r,
                  onSelected: (_) => setState(() => _reason = r),
                ),
              ),
          ],
          const SizedBox(height: 12),
          _LocationRow(result: _loc, locating: _locating, retry: _locate, account: a, now: now),
          const SizedBox(height: 12),
          TextField(controller: _note, decoration: const InputDecoration(labelText: 'Note (optional)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving || check.blocked ? null : _save,
            child: Text(_visit ? 'Record the visit' : 'Save and issue receipt'),
          ),
          const SizedBox(height: 8),
          const Text('A saved receipt cannot be edited. A mistake is fixed by cancelling the receipt, which stays '
              'in the register, and issuing a new one.'),
        ]),
      ),
    );
  }
}

String clockText(DateTime local) => clockOf(local).substring(0, 5);

class _LocationRow extends StatelessWidget {
  const _LocationRow({required this.result, required this.locating, required this.retry, required this.account, required this.now});
  final LocateResult? result;
  final bool locating;
  final VoidCallback retry;
  final Account? account;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final fix = result?.fix;
    final issues = result == null
        ? const <String>[]
        : geoIssues(fix: fix, failure: result!.problem, recordedAt: now, accountLat: account?.lat, accountLng: account?.lng);
    final String text;
    if (locating) {
      text = 'Getting a fresh location…';
    } else if (result == null) {
      text = 'No location yet.';
    } else if (fix != null && issues.isEmpty) {
      text = 'Location ${formatLatLng(fix.lat, fix.lng)}, within ${fix.accuracyM!.round()} m.';
    } else {
      text = 'Location doubtful: ${issues.join('; ')}. The entry can still be saved and will be marked.';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Notice(text, strong: !locating && issues.isNotEmpty, icon: Icons.place_outlined),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: locating ? null : retry, icon: const Icon(Icons.my_location), label: const Text('Take location again')),
      ),
    ]);
  }
}
