import 'assignment.dart';
import 'book.dart';
import 'entries.dart';
import 'money.dart';

String _n(int n, String one, String many) => '$n ${n == 1 ? one : many}';

enum LineStatus {
  paid('Paid in full'),
  part('Part paid'),
  over('Paid more than due'),
  visitedUnpaid('Visited, not paid'),
  notVisited('Not visited');

  const LineStatus(this.label);
  final String label;
}

/// One assigned account on one day, rebuilt from the register.
class DayLine {
  DayLine(this.account, this.receipts, this.visits);
  final Account account;
  final List<Collection> receipts;
  final List<Visit> visits;

  int get collected => receipts.fold(0, (s, c) => s + c.amountMinor);
  int get cash => receipts.where((c) => !c.mode.isDigital).fold(0, (s, c) => s + c.amountMinor);
  int get digital => collected - cash;
  int get short => collected >= account.dueMinor ? 0 : account.dueMinor - collected;
  int get excess => collected > account.dueMinor ? collected - account.dueMinor : 0;

  LineStatus get status {
    if (collected == 0) return visits.isEmpty ? LineStatus.notVisited : LineStatus.visitedUnpaid;
    if (collected < account.dueMinor) return LineStatus.part;
    return collected == account.dueMinor ? LineStatus.paid : LineStatus.over;
  }
}

/// A day's collections against that day's list, rebuilt from scratch from
/// the register every time. Nothing here is a stored running total, so a
/// cancellation recorded a day late gives the same figures as one recorded
/// at once.
class DayReport {
  DayReport._(this.day, this.currency, this.lines, this.offList, this.offListVisits, this.voided,
      this.handovers, this.unconfirmed, this.geoDoubts, this.unsent, this.notExported, this.listMissing);

  final String day;
  final Currency currency;
  final List<DayLine> lines;

  /// Payments from accounts that are not on the day's list. Counted in the
  /// cash to hand over, never against the list's dues.
  final List<Collection> offList;
  final List<Visit> offListVisits;

  /// Receipts of this day that were cancelled, with the cancellation.
  final List<(Collection, VoidEntry)> voided;
  final List<Handover> handovers;

  /// UPI/GCash receipts not yet found in the receiving statement.
  final List<Collection> unconfirmed;
  final List<Entry> geoDoubts;

  /// Receipts the agent has not marked as sent to the customer.
  final List<Collection> unsent;

  /// Entries of this day that are in no handover file yet.
  final List<Entry> notExported;

  /// True when there are entries on this day but no list was loaded for it.
  final bool listMissing;

  int get due => lines.fold(0, (s, l) => s + l.account.dueMinor);
  int get collectedOnList => lines.fold(0, (s, l) => s + l.collected);

  /// Shortfalls added up account by account. One account's overpayment never
  /// hides another's shortfall.
  int get short => lines.fold(0, (s, l) => s + l.short);
  int get excess => lines.fold(0, (s, l) => s + l.excess);
  int get offListTotal => offList.fold(0, (s, c) => s + c.amountMinor);

  Iterable<Collection> get _all => [for (final l in lines) ...l.receipts, ...offList];
  int byMode(PayMode m) => _all.where((c) => c.mode == m).fold(0, (s, c) => s + c.amountMinor);
  int get cashCollected => _all.where((c) => !c.mode.isDigital).fold(0, (s, c) => s + c.amountMinor);
  int get handedOver => handovers.fold(0, (s, h) => s + h.amountMinor);

  /// Positive: more cash handed over than collected. Negative: cash still with
  /// the agent or missing.
  int get cashGap => handedOver - cashCollected;

  int count(LineStatus s) => lines.where((l) => l.status == s).length;

  /// Every reason the day is not closed, in plain words. An empty list is
  /// the only "nothing open" state, and even that covers only this phone.
  List<String> get openItems => openItemsWith();

  /// [inFile] leaves out the "not in a handover file" line, for the file itself.
  List<String> openItemsWith({bool inFile = false}) {
    String m(int v) => formatMoney(v, currency);
    final out = <String>[];
    if (listMissing) out.add('No list was loaded for $day, so nothing can be checked against dues.');
    final nv = count(LineStatus.notVisited);
    if (nv > 0) out.add('$nv of ${lines.length} accounts not visited.');
    final unpaid = lines.where((l) => l.short > 0).length;
    if (unpaid > 0) out.add('${_n(unpaid, 'account', 'accounts')} short by ${m(short)} in total.');
    if (excess > 0) out.add('${m(excess)} collected above the dues — check which account it belongs to.');
    if (offList.isNotEmpty) out.add('${_n(offList.length, 'payment', 'payments')} (${m(offListTotal)}) from accounts not on the list.');
    if (cashCollected > 0 && handovers.isEmpty) {
      out.add('Cash ${m(cashCollected)} not yet handed over.');
    } else if (cashGap < 0) {
      out.add('Cash handed over is ${m(-cashGap)} less than cash collected.');
    } else if (cashGap > 0) {
      out.add('Cash handed over is ${m(cashGap)} more than cash collected.');
    }
    if (unconfirmed.isNotEmpty) {
      out.add('${_n(unconfirmed.length, 'UPI/GCash payment', 'UPI/GCash payments')} not yet found in the receiving statement.');
    }
    if (geoDoubts.isNotEmpty) out.add('${_n(geoDoubts.length, 'entry', 'entries')} with a missing or doubtful location.');
    if (unsent.isNotEmpty) out.add('${_n(unsent.length, 'receipt', 'receipts')} not marked as sent to the customer.');
    if (!inFile && notExported.isNotEmpty) out.add('${_n(notExported.length, 'entry is', 'entries are')} in no handover file yet.');
    return out;
  }

  static DayReport build(Book book, String day) {
    final voidOf = {for (final v in book.entries.whereType<VoidEntry>()) v.targetId: v};
    final list = book.lists[day] ?? const <Account>[];
    final dayCollections = book.collections.where((c) => c.day == day).toList();
    final valid = dayCollections.where((c) => !voidOf.containsKey(c.id)).toList();
    final visits = book.entries.whereType<Visit>().where((v) => v.day == day).toList();

    final lines = <DayLine>[];
    final claimed = <String>{};
    for (final a in list) {
      final k = normKey(a.id);
      // By id, not the frozen onList flag: a payment taken before its account
      // was added to the day's list still belongs to that account.
      final r = valid.where((c) => normKey(c.accountId) == k).toList();
      claimed.addAll(r.map((c) => c.id));
      lines.add(DayLine(a, r, visits.where((v) => normKey(v.accountId) == k).toList()));
    }
    final offList = valid.where((c) => !claimed.contains(c.id)).toList();
    final listedVisits = {for (final l in lines) ...l.visits.map((v) => v.id)};
    final offVisits = visits.where((v) => !listedVisits.contains(v.id)).toList();
    final voided = [for (final c in dayCollections) if (voidOf.containsKey(c.id)) (c, voidOf[c.id]!)];
    final handovers = book.entries.whereType<Handover>().where((h) => h.forDay == day).toList();

    final exported = {for (final x in book.entries.whereType<Exported>()) ...x.entryIds};
    final belongs = <Entry>[...dayCollections, ...visits, for (final v in voided) v.$2, ...handovers];
    return DayReport._(
      day,
      book.settings.currency,
      lines,
      offList,
      offVisits,
      voided,
      handovers,
      valid.where((c) => c.mode.isDigital && !book.isConfirmed(c.id)).toList(),
      [...valid.where((c) => c.geoIssues.isNotEmpty), ...visits.where((v) => v.geoIssues.isNotEmpty)],
      valid.where((c) => !book.isMarkedSent(c.id)).toList(),
      belongs.where((e) => !exported.contains(e.id)).toList(),
      list.isEmpty && (dayCollections.isNotEmpty || visits.isNotEmpty),
    );
  }

  /// The ids a handover file for this day holds.
  List<String> get entryIdsForExport => [
    for (final l in lines) ...[...l.receipts.map((c) => c.id), ...l.visits.map((v) => v.id)],
    ...offList.map((c) => c.id),
    ...offListVisits.map((v) => v.id),
    for (final v in voided) ...[v.$1.id, v.$2.id],
    ...handovers.map((h) => h.id),
  ];
}
