/// The two documents the app produces: the customer's receipt and the day's
/// handover file for the office.
///
/// The handover file is THIS APP'S OWN working layout. It is not a format
/// prescribed by RBI, BSP, a lender or any regulator, and the whole layout is
/// defined in this one file.
library;

import 'book.dart';
import 'entries.dart';
import 'geo.dart';
import 'money.dart';
import 'reconcile.dart';

Currency _cur(String code) => code == 'PHP' ? Currency.php : Currency.inr;

/// The receipt as plain text, ready to share. Built only from what the
/// collection froze at save, so it reads the same tomorrow.
String receiptText(Collection c, {bool cancelled = false}) {
  final cur = _cur(c.currency);
  String m(int v) => formatMoney(v, cur);
  final b = StringBuffer()
    ..writeln(c.businessName)
    ..writeln(cancelled ? 'RECEIPT ${c.receiptNo} — CANCELLED' : 'Receipt ${c.receiptNo}')
    ..writeln('${c.day} ${c.clock.substring(0, 5)}')
    ..writeln('Received from: ${c.accountName} (account ${c.accountId})')
    ..writeln('Amount: ${m(c.amountMinor)} by ${c.mode.label}');
  if (c.mode.isDigital) b.writeln('${c.mode.label} reference: ${c.reference}');
  final left = c.stillDueAfterMinor;
  if (c.dueMinor != null && left != null) {
    b.writeln('Due today: ${m(c.dueMinor!)}. Paid today with this receipt: ${m(c.paidBeforeMinor + c.amountMinor)}. '
        'Still due today: ${m(left)}.');
  }
  b
    ..writeln('Collected by: ${c.agentName} (agent ${c.agentCode})')
    ..write('Keep this receipt. Please check the amount before the agent leaves.');
  return b.toString();
}

const String handoverLayout = 'openmsme-field-collections-handover-v1';

String _csv(String s) => RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;

/// The handover file for one day: every entry of the day, cancelled ones
/// included and marked, then the reconciliation figures.
String handoverCsv(Book book, DayReport r, {required String producedAt}) {
  final s = book.settings;
  final cur = r.currency;
  final rows = <List<String>>[
    ['layout', handoverLayout, 'this app’s own working layout, not a prescribed or official format'],
    ['day', r.day, 'produced', producedAt, 'agent', s.agentName, s.agentCode, 'business', s.businessName, 'currency', cur.code],
    if (s.hoursRule != null)
      ['contact_hours', s.hoursRule!.window, s.hoursRule!.verified || s.phHoursConfirmed ? 'source' : 'UNVERIFIED source', s.hoursRule!.source],
    [],
    ['record', 'receipt_no', 'local_time', 'account_id', 'account_name', 'on_list', 'due', 'amount', 'mode', 'reference',
      'status', 'cancel_reason', 'place', 'lat', 'lng', 'accuracy_m', 'location_issues', 'hours_reason', 'statement_check', 'note'],
  ];
  final voidOf = {for (final v in r.voided) v.$1.id: v.$2};
  List<String> geoCols(GeoFix? g, List<String> issues) => [
    g == null ? '' : g.lat.toStringAsFixed(6),
    g == null ? '' : g.lng.toStringAsFixed(6),
    g?.accuracyM == null ? '' : g!.accuracyM!.round().toString(),
    issues.join('; '),
  ];
  final collections = [for (final l in r.lines) ...l.receipts, ...r.offList, for (final v in r.voided) v.$1]
    ..sort((a, b) => a.seq.compareTo(b.seq));
  for (final c in collections) {
    final v = voidOf[c.id];
    rows.add([
      'receipt', c.receiptNo, '${c.day} ${c.clock}', c.accountId, c.accountName, c.onList ? 'yes' : 'no',
      c.dueMinor == null ? '' : minorToDecimal(c.dueMinor!), minorToDecimal(c.amountMinor), c.mode.label, c.reference,
      v == null ? 'valid' : 'CANCELLED', v?.reason ?? '', c.place.label, ...geoCols(c.geo, c.geoIssues), c.hoursReason.label,
      !c.mode.isDigital ? '' : (book.isConfirmed(c.id) ? 'found in statement' : 'NOT YET CHECKED'), c.note,
    ]);
  }
  for (final v in [for (final l in r.lines) ...l.visits, ...r.offListVisits]) {
    rows.add([
      'visit', '', '${v.day} ${v.clock}', v.accountId, v.accountName, v.onList ? 'yes' : 'no', '', '', '', '',
      v.outcome.label, '', v.place.label, ...geoCols(v.geo, v.geoIssues), v.hoursReason.label, '', v.note,
    ]);
  }
  for (final h in r.handovers) {
    rows.add(['cash_handover', '', '${h.day} ${h.clock}', '', h.receivedBy, '', '', minorToDecimal(h.amountMinor),
      'Cash', '', 'for ${h.forDay}', '', '', '', '', '', '', '', '', h.note]);
  }
  rows
    ..add([])
    ..add(['summary', 'accounts', '${r.lines.length}', 'not_visited', '${r.count(LineStatus.notVisited)}'])
    ..add(['summary', 'due', minorToDecimal(r.due), 'collected_on_list', minorToDecimal(r.collectedOnList)])
    ..add(['summary', 'short', minorToDecimal(r.short), 'above_due', minorToDecimal(r.excess)])
    ..add(['summary', 'off_list', minorToDecimal(r.offListTotal)])
    ..add(['summary', for (final m in s.modes) ...[m.label, minorToDecimal(r.byMode(m))]])
    ..add(['summary', 'cash_collected', minorToDecimal(r.cashCollected), 'cash_handed_over', minorToDecimal(r.handedOver),
      'gap', minorToDecimal(r.cashGap)]);
  final open = r.openItemsWith(inFile: true);
  for (final o in open) {
    rows.add(['open', o]);
  }
  if (open.isEmpty) rows.add(['open', 'none recorded on this phone']);
  return rows.map((row) => row.map(_csv).join(',')).join('\n');
}
