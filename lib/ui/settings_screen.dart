import 'package:flutter/material.dart';

import '../domain/book.dart';
import '../domain/money.dart';
import '../domain/rules.dart';
import 'app_scope.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late Settings _s;
  late final TextEditingController _business, _agent, _code, _start, _end, _cert, _certDate;

  @override
  void initState() {
    super.initState();
    _s = StoreScope.read(context).book.settings;
    _business = TextEditingController(text: _s.businessName);
    _agent = TextEditingController(text: _s.agentName);
    _code = TextEditingController(text: _s.agentCode);
    _start = TextEditingController(text: hhmm(_s.phStartMin));
    _end = TextEditingController(text: hhmm(_s.phEndMin));
    _cert = TextEditingController(text: _s.certificateNo);
    _certDate = TextEditingController(text: _s.certificateDate);
  }

  @override
  void dispose() {
    for (final c in [_business, _agent, _code, _start, _end, _cert, _certDate]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _minutes(String t) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(t.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!), mi = int.parse(m.group(2)!);
    return h > 24 || mi > 59 || h * 60 + mi > 24 * 60 ? null : h * 60 + mi;
  }

  Future<void> _save() async {
    final start = _minutes(_start.text), end = _minutes(_end.text);
    if (_s.country == Country.philippines && _s.kind == CollectorKind.lender && (start == null || end == null)) {
      _say('Write the hours like 06:00 and 22:00.');
      return;
    }
    final next = _s.copyWith(
      businessName: _business.text.trim(),
      agentName: _agent.text.trim(),
      agentCode: _code.text.trim().toUpperCase(),
      phStartMin: start ?? _s.phStartMin,
      phEndMin: end ?? _s.phEndMin,
      certificateNo: _cert.text.trim(),
      certificateDate: _certDate.text.trim(),
    );
    final err = await StoreScope.read(context).apply((b, _, _) => b.withSettings(next));
    _say(err ?? 'Settings saved.');
  }

  /// New hours are unchecked hours until ticked again.
  void _hoursEdited(String _) => setState(() => _s = _s.copyWith(phHoursConfirmed: false));

  void _say(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lender = _s.kind == CollectorKind.lender;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
      Text('Settings', style: t.titleLarge),
      const SizedBox(height: 8),
      TextField(controller: _business, decoration: const InputDecoration(labelText: 'Business you collect for')),
      const SizedBox(height: 8),
      TextField(controller: _agent, decoration: const InputDecoration(labelText: 'Your name (on receipts)')),
      const SizedBox(height: 8),
      TextField(
        controller: _code,
        decoration: const InputDecoration(
          labelText: 'Agent code (letters and digits)',
          helperText: 'Goes into every receipt number. Never use the same code on two phones.',
          helperMaxLines: 2,
        ),
      ),
      const SizedBox(height: 12),
      Text('Country', style: t.titleMedium),
      SegmentedButton<Country>(
        segments: [for (final c in Country.values) ButtonSegment(value: c, label: Text(c.label))],
        selected: {_s.country},
        onSelectionChanged: (v) => setState(() => _s = _s.copyWith(country: v.first)),
      ),
      Text('Currency ${_s.currency.code}; payments by ${_s.modes.map((m) => m.label).join(' or ')}.'),
      const SizedBox(height: 12),
      Text('What you collect', style: t.titleMedium),
      for (final k in CollectorKind.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: ChoiceChip(label: Text(k.label, softWrap: true), selected: _s.kind == k,
              onSelected: (_) => setState(() => _s = _s.copyWith(kind: k))),
        ),
      if (!lender)
        const Notice('Trade mode: no contact-hours rule is applied. The RBI and SEC hours rules bind lenders and '
            'their agents, not a distributor collecting its own invoices.'),
      if (lender && _s.country == Country.india) ...[
        Notice('Contact hours 08:00–19:00, fixed. Source: ${rbiHours.source}.', icon: Icons.gavel_outlined),
        TextField(controller: _cert, decoration: const InputDecoration(labelText: 'Recovery-agent certificate number (IIBF)')),
        const SizedBox(height: 8),
        TextField(controller: _certDate, decoration: const InputDecoration(labelText: 'Certificate date')),
      ],
      if (lender && _s.country == Country.philippines) ...[
        Notice('Default 06:00–22:00 from $phHoursSource. Change it if your lender’s rule differs.',
            strong: !_s.phHoursConfirmed, icon: Icons.gavel_outlined),
        Row(children: [
          Expanded(child: TextField(controller: _start, onChanged: _hoursEdited, decoration: const InputDecoration(labelText: 'From (HH:MM)'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _end, onChanged: _hoursEdited, decoration: const InputDecoration(labelText: 'Until (HH:MM)'))),
        ]),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _s.phHoursConfirmed,
          onChanged: (v) => setState(() => _s = _s.copyWith(phHoursConfirmed: v ?? false)),
          title: const Text('I have checked these hours against the rule that applies to my lender today'),
        ),
      ],
      const SizedBox(height: 12),
      FilledButton(onPressed: _save, child: const Text('Save settings')),
      const SizedBox(height: 20),
      Text('Your data', style: t.titleMedium),
      const Text('Everything stays in this app’s storage on this phone. There is no account, no server, no cloud '
          'backup and no sync: the handover file you share is how the office gets the day. Anyone who can unlock '
          'this phone can open the app and read customer names, amounts and locations. Uninstalling the app erases '
          'it all, so hand over every day’s file first.'),
      const SizedBox(height: 8),
      const Text('India’s DPDP Rules, 2025 bring their main duties (notice, consent, security, breach reporting, '
          'keeping records and logs for at least one year) from 13 May 2027. This app is built to be ready for that; '
          'it does not make anyone compliant.'),
      const SizedBox(height: 20),
      Text('What this app does not do', style: t.titleMedium),
      const Text('It does not send SMS, WhatsApp or email itself: you share a receipt from your own phone and mark it '
          'sent. It does not check UPI or GCash payments with any bank or wallet. It does not track you between '
          'entries: a location is taken only when you open an entry. Its handover file is its own layout, not an '
          'official format. It does not make anyone compliant with RBI, SEC, BSP or privacy rules.'),
    ]);
  }
}

/// Shown instead of the app when the stored record could not be read.
class DamagedScreen extends StatelessWidget {
  const DamagedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('The saved record could not be read')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Notice('The collections record on this phone is damaged: ${store.damagedProblem}. Nothing has been '
              'overwritten, and the app will not write anything until you choose below.', strong: true),
          const Text('Copy the damaged data and send it to whoever looks after the app, so the entries can be '
              'recovered. Then you can set it aside (it is kept on the phone under another name) and start a new record.'),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              await StoreScope.deviceOf(context).copy(store.damaged!);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Damaged data copied.')));
              }
            },
            child: const Text('Copy the damaged data'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              final yes = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Start a new record?'),
                  content: const Text('The damaged data is kept aside on this phone, not deleted, but the app will '
                      'open empty. Copy it first. New receipt numbers continue after the highest one found in it; '
                      'if it was cut short, use a new agent code so no number repeats one a customer holds.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Set aside and start new')),
                  ],
                ),
              );
              if (yes == true && !await store.setAsideDamaged() && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The phone would not store it. Nothing changed.')));
              }
            },
            child: const Text('Set it aside and start a new record'),
          ),
        ]),
      ),
    );
  }
}
