import 'assignment.dart';
import 'entries.dart';
import 'geo.dart';
import 'money.dart';
import 'rules.dart';

/// A write the book will not take, with the sentence to show the agent.
class Refusal implements Exception {
  const Refusal(this.message);
  final String message;
  @override
  String toString() => message;
}

class Settings {
  const Settings({
    this.businessName = '',
    this.agentName = '',
    this.agentCode = '',
    this.country = Country.india,
    this.kind = CollectorKind.trade,
    this.phStartMin = phDefaultStartMin,
    this.phEndMin = phDefaultEndMin,
    this.phHoursConfirmed = false,
    this.certificateNo = '',
    this.certificateDate = '',
  });

  final String businessName;
  final String agentName;

  /// Goes into every receipt number. Two phones must never share one.
  final String agentCode;
  final Country country;
  final CollectorKind kind;
  final int phStartMin;
  final int phEndMin;

  /// The agent has checked the Philippine hours against the current rule.
  /// Until then the hours are shown as unverified on every screen that uses them.
  final bool phHoursConfirmed;

  /// Recovery-agent certificate (India, lender mode).
  final String certificateNo;
  final String certificateDate;

  bool get isSetUp => businessName.trim().isNotEmpty && agentName.trim().isNotEmpty && agentCode.trim().isNotEmpty;
  Currency get currency => country.currency;
  List<PayMode> get modes =>
      country == Country.india ? const [PayMode.cash, PayMode.upi] : const [PayMode.cash, PayMode.gcash];
  HoursRule? get hoursRule => hoursRuleFor(country, kind, phStartMin: phStartMin, phEndMin: phEndMin);

  Settings copyWith({
    String? businessName, String? agentName, String? agentCode, Country? country, CollectorKind? kind,
    int? phStartMin, int? phEndMin, bool? phHoursConfirmed, String? certificateNo, String? certificateDate,
  }) => Settings(
    businessName: businessName ?? this.businessName,
    agentName: agentName ?? this.agentName,
    agentCode: agentCode ?? this.agentCode,
    country: country ?? this.country,
    kind: kind ?? this.kind,
    phStartMin: phStartMin ?? this.phStartMin,
    phEndMin: phEndMin ?? this.phEndMin,
    phHoursConfirmed: phHoursConfirmed ?? this.phHoursConfirmed,
    certificateNo: certificateNo ?? this.certificateNo,
    certificateDate: certificateDate ?? this.certificateDate,
  );

  Map<String, Object?> toJson() => {
    'businessName': businessName, 'agentName': agentName, 'agentCode': agentCode,
    'country': country.code, 'kind': kind.name, 'phStartMin': phStartMin, 'phEndMin': phEndMin,
    'phHoursConfirmed': phHoursConfirmed, 'certificateNo': certificateNo, 'certificateDate': certificateDate,
  };

  static Settings fromJson(Map<String, Object?> j) => Settings(
    businessName: j['businessName'] as String? ?? '',
    agentName: j['agentName'] as String? ?? '',
    agentCode: j['agentCode'] as String? ?? '',
    country: Country.fromCode(j['country'] as String?),
    kind: CollectorKind.fromName(j['kind'] as String?),
    phStartMin: j['phStartMin'] as int? ?? phDefaultStartMin,
    phEndMin: j['phEndMin'] as int? ?? phDefaultEndMin,
    phHoursConfirmed: j['phHoursConfirmed'] as bool? ?? false,
    certificateNo: j['certificateNo'] as String? ?? '',
    certificateDate: j['certificateDate'] as String? ?? '',
  );
}

/// What the contact-hours rule says about an entry made now.
class ContactCheck {
  const ContactCheck({required this.rule, required this.inside, required this.permission, required this.reasons});
  final HoursRule? rule;
  final bool inside;

  /// A recorded borrower permission that lifts the limit at this moment.
  final bool permission;

  /// The reasons the agent may give when outside the hours. Empty and
  /// outside means the entry is blocked.
  final List<HoursReason> reasons;

  bool get free => rule == null || inside || permission;
  bool get blocked => !free && reasons.isEmpty;

  HoursReason get automaticReason =>
      rule == null ? HoursReason.noRule : (inside ? HoursReason.inside : HoursReason.borrowerPermission);
}

/// One collection the agent is about to save.
class CollectionDraft {
  const CollectionDraft({
    required this.listDay,
    required this.accountId,
    required this.accountName,
    required this.amountMinor,
    required this.mode,
    this.reference = '',
    this.place = Place.agreed,
    this.geo,
    this.geoFailure,
    this.hoursReason,
    this.note = '',
  });

  /// The day of the list the screen showed when the agent started.
  final String listDay;
  final String accountId;
  final String accountName;
  final int amountMinor;
  final PayMode mode;
  final String reference;
  final Place place;
  final GeoFix? geo;
  final String? geoFailure;
  final HoursReason? hoursReason;
  final String note;
}

/// Everything on this phone: the settings, the office's lists by day, and the
/// register. Immutable; each write returns a new book.
class Book {
  Book({this.settings = const Settings(), Map<String, List<Account>>? lists, List<Entry>? entries, this.seqFloor = 0})
      : lists = Map.unmodifiable(lists ?? const {}),
        entries = List.unmodifiable(entries ?? const []);

  static const String format = 'field-collections-book-v1';

  final Settings settings;
  final Map<String, List<Account>> lists;
  final List<Entry> entries;

  /// Receipt numbers already used outside this record (a damaged record set
  /// aside): numbering continues after it so no number is issued twice.
  final int seqFloor;

  /// The highest receipt sequence readable in [raw], damaged or not.
  static int highestSeqIn(String raw) => RegExp(r'"seq"\s*:\s*(\d{1,9})')
      .allMatches(raw)
      .fold(0, (m, x) => int.parse(x.group(1)!) > m ? int.parse(x.group(1)!) : m);

  Book _with({Settings? settings, Map<String, List<Account>>? lists, Entry? add}) => Book(
    settings: settings ?? this.settings,
    lists: lists ?? this.lists,
    entries: add == null ? entries : [...entries, add],
    seqFloor: seqFloor,
  );

  Book withSettings(Settings s) {
    if (s.phStartMin < 0 || s.phEndMin > 24 * 60 || s.phStartMin >= s.phEndMin) {
      throw const Refusal('The allowed hours must start before they end.');
    }
    if (s.agentCode.trim().isNotEmpty && !RegExp(r'^[A-Za-z0-9]{1,12}$').hasMatch(s.agentCode.trim())) {
      throw const Refusal('The agent code may hold only letters and digits (at most 12).');
    }
    if (s.country != settings.country && collections.isNotEmpty) {
      throw const Refusal('Receipts are already recorded in this currency, so the country cannot change on this phone.');
    }
    return _with(settings: s);
  }

  // ----- reading ---------------------------------------------------------

  Iterable<Collection> get collections => entries.whereType<Collection>();

  Set<String> get voidedIds => {for (final v in entries.whereType<VoidEntry>()) v.targetId};

  /// Collections that count: every receipt not cancelled.
  Iterable<Collection> get validCollections {
    final voided = voidedIds;
    return collections.where((c) => !voided.contains(c.id));
  }

  Entry? byId(String id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  Account? accountOn(String day, String accountId) {
    final k = normKey(accountId);
    for (final a in lists[day] ?? const <Account>[]) {
      if (normKey(a.id) == k) return a;
    }
    return null;
  }

  int get nextSeq => collections.fold(seqFloor, (m, c) => c.seq > m ? c.seq : m) + 1;

  String receiptNoFor(int seq) => 'R-${settings.agentCode.trim().toUpperCase()}-${seq.toString().padLeft(5, '0')}';

  bool hasPermission(String accountId) =>
      entries.whereType<Permission>().any((p) => normKey(p.accountId) == normKey(accountId));

  /// Missed meetings in a row: visits where the customer was not there, since
  /// the last time they were met (a payment or a "met, did not pay" visit).
  int missedInARow(String accountId) {
    final k = normKey(accountId);
    final voided = voidedIds;
    var n = 0;
    for (final e in entries) {
      if (e is Visit && normKey(e.accountId) == k) {
        n = e.outcome == VisitOutcome.notMet ? n + 1 : 0;
      } else if (e is Collection && normKey(e.accountId) == k && !voided.contains(e.id)) {
        n = 0;
      }
    }
    return n;
  }

  ContactCheck contactCheck(String accountId, DateTime local, {required bool collecting}) {
    final rule = settings.hoursRule;
    if (rule == null) return const ContactCheck(rule: null, inside: true, permission: false, reasons: []);
    final inside = rule.allows(local);
    final permission = !inside && hasPermission(accountId) && rule.permissionCounts(local);
    final ph = settings.country == Country.philippines;
    final reasons = <HoursReason>[
      if (collecting) HoursReason.borrowerCameToPay,
      if (ph) HoursReason.pastDue,
    ];
    return ContactCheck(rule: rule, inside: inside, permission: permission, reasons: reasons);
  }

  /// India lender mode: a warning (not a block) for a home or workplace call
  /// before the borrower has missed enough meetings at the agreed place.
  String? placeWarning(String accountId, Place place, DateTime local) {
    if (settings.kind != CollectorKind.lender || settings.country != Country.india) return null;
    if (place != Place.home && place != Place.workplace) return null;
    final missed = missedInARow(accountId);
    if (missed >= rbiMissedMeetingsBeforeHomeVisit) return null;
    final when = local.isBefore(rbiConductDirectionsFrom) ? 'From 1 Jan 2027, under' : 'Under';
    return '$when RBI’s conduct directions, a microfinance repayment is collected at the '
        'agreed place, and at the home or workplace only after '
        '$rbiMissedMeetingsBeforeHomeVisit or more missed meetings in a row. '
        'This account has $missed recorded on this phone.';
  }

  Collection? duplicateReference(String reference) {
    final k = normKey(reference);
    if (k.isEmpty) return null;
    for (final c in validCollections) {
      if (c.mode.isDigital && normKey(c.reference) == k) return c;
    }
    return null;
  }

  // ----- writing ---------------------------------------------------------

  static void _sameDay(String listDay, DateTime local) {
    final today = dayKey(local);
    if (listDay != today) {
      throw Refusal('The date is now $today, but this screen was opened for $listDay. '
          'Go back and open today’s list; nothing was saved.');
    }
  }

  HoursReason _hours(String accountId, DateTime local, {required bool collecting, HoursReason? given}) {
    final check = contactCheck(accountId, local, collecting: collecting);
    if (check.free) return check.automaticReason;
    final rule = check.rule!;
    if (check.reasons.isEmpty) {
      throw Refusal('It is ${clockOf(local).substring(0, 5)}, outside the allowed contact hours '
          '(${rule.window}). A recovery visit cannot be recorded now'
          '${rule.permissionCountsFrom != null && hasPermission(accountId) ? '; the borrower’s permission counts only from 1 Jan 2027' : ''}.');
    }
    if (given == null || !check.reasons.contains(given)) {
      throw Refusal('It is ${clockOf(local).substring(0, 5)}, outside the allowed contact hours '
          '(${rule.window}). Choose why this entry is being made now.');
    }
    return given;
  }

  (Book, Collection) recordCollection(CollectionDraft d, {required String id, required DateTime now}) {
    if (!settings.isSetUp) throw const Refusal('Fill in the business, agent name and agent code in Settings first.');
    final local = now.toLocal();
    _sameDay(d.listDay, local);
    if (d.amountMinor <= 0 || d.amountMinor > maxAmountMinor) throw const Refusal('Enter the amount received.');
    if (!settings.modes.contains(d.mode)) throw Refusal('${d.mode.label} is not offered for ${settings.country.label}.');
    final ref = d.reference.trim();
    if (d.mode.isDigital) {
      if (normKey(ref).length < 6) {
        throw Refusal('Type the ${d.mode.label} reference number from the customer’s payment screen.');
      }
      final dup = duplicateReference(ref);
      if (dup != null) {
        throw Refusal('Reference “$ref” is already on receipt ${dup.receiptNo} (${dup.accountName}, '
            '${dup.day}). One payment cannot be recorded twice.');
      }
    }
    final account = accountOn(d.listDay, d.accountId);
    final name = account?.name ?? d.accountName.trim();
    if (d.accountId.trim().isEmpty || name.isEmpty) throw const Refusal('Give the account id and name.');
    final reason = _hours(d.accountId, local, collecting: true, given: d.hoursReason);
    final paidBefore = account == null
        ? 0
        : validCollections
            .where((c) => c.day == d.listDay && normKey(c.accountId) == normKey(account.id))
            .fold(0, (s, c) => s + c.amountMinor);
    final seq = nextSeq;
    final c = Collection(
      id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local),
      seq: seq,
      receiptNo: receiptNoFor(seq),
      accountId: account?.id ?? d.accountId.trim(),
      accountName: name,
      onList: account != null,
      dueMinor: account?.dueMinor,
      paidBeforeMinor: paidBefore,
      amountMinor: d.amountMinor,
      currency: settings.currency.code,
      mode: d.mode,
      reference: d.mode.isDigital ? ref : '',
      place: d.place,
      geo: d.geo,
      geoFailure: d.geoFailure,
      geoIssues: geoIssues(fix: d.geo, failure: d.geoFailure, recordedAt: now, accountLat: account?.lat, accountLng: account?.lng),
      hoursWindow: settings.hoursRule?.window ?? '',
      hoursReason: reason,
      missedBefore: missedInARow(d.accountId),
      note: d.note.trim(),
      agentName: settings.agentName.trim(),
      agentCode: settings.agentCode.trim().toUpperCase(),
      businessName: settings.businessName.trim(),
    );
    return (_with(add: c), c);
  }

  (Book, Visit) recordVisit({
    required String listDay, required String accountId, required String accountName,
    required VisitOutcome outcome, required Place place, GeoFix? geo, String? geoFailure,
    HoursReason? hoursReason, String note = '', required String id, required DateTime now,
  }) {
    if (!settings.isSetUp) throw const Refusal('Fill in the business, agent name and agent code in Settings first.');
    final local = now.toLocal();
    _sameDay(listDay, local);
    final account = accountOn(listDay, accountId);
    final name = account?.name ?? accountName.trim();
    if (accountId.trim().isEmpty || name.isEmpty) throw const Refusal('Give the account id and name.');
    final reason = _hours(accountId, local, collecting: false, given: hoursReason);
    final v = Visit(
      id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local),
      accountId: account?.id ?? accountId.trim(), accountName: name, onList: account != null,
      outcome: outcome, place: place, geo: geo, geoFailure: geoFailure,
      geoIssues: geoIssues(fix: geo, failure: geoFailure, recordedAt: now, accountLat: account?.lat, accountLng: account?.lng),
      hoursWindow: settings.hoursRule?.window ?? '', hoursReason: reason,
      missedBefore: missedInARow(accountId), note: note.trim(),
    );
    return (_with(add: v), v);
  }

  Book voidReceipt(String targetId, String reason, {required String id, required DateTime now}) {
    final t = byId(targetId);
    if (t is! Collection) throw const Refusal('Only a receipt can be cancelled.');
    if (voidedIds.contains(targetId)) throw Refusal('Receipt ${t.receiptNo} is already cancelled.');
    if (reason.trim().length < 3) throw const Refusal('Say why the receipt is cancelled.');
    final local = now.toLocal();
    return _with(add: VoidEntry(id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local),
        targetId: targetId, reason: reason.trim()));
  }

  Book confirmDigital(String targetId, String note, {required String id, required DateTime now}) {
    final t = byId(targetId);
    if (t is! Collection || !t.mode.isDigital) throw const Refusal('Only a UPI or GCash receipt can be confirmed.');
    if (voidedIds.contains(targetId)) throw Refusal('Receipt ${t.receiptNo} is cancelled.');
    if (isConfirmed(targetId)) throw Refusal('Receipt ${t.receiptNo} is already confirmed.');
    final local = now.toLocal();
    return _with(add: Confirmed(id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local),
        targetId: targetId, note: note.trim()));
  }

  bool isConfirmed(String id) => entries.whereType<Confirmed>().any((c) => c.targetId == id);
  bool isMarkedSent(String id) => entries.whereType<MarkedSent>().any((c) => c.targetId == id);

  Book markSent(String targetId, {required String id, required DateTime now}) {
    final t = byId(targetId);
    if (t is! Collection) throw const Refusal('Only a receipt can be marked sent.');
    if (isMarkedSent(targetId)) return this;
    final local = now.toLocal();
    return _with(add: MarkedSent(id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local), targetId: targetId));
  }

  Book recordHandover({required String forDay, required int amountMinor, required String receivedBy,
      String note = '', required String id, required DateTime now}) {
    final local = now.toLocal();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(forDay) || forDay.compareTo(dayKey(local)) > 0) {
      throw const Refusal('A handover can only be for today or an earlier day.');
    }
    if (amountMinor <= 0 || amountMinor > maxAmountMinor) throw const Refusal('Enter the cash handed over.');
    if (receivedBy.trim().isEmpty) throw const Refusal('Say who received the cash, or where it was deposited.');
    return _with(add: Handover(id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local),
        forDay: forDay, amountMinor: amountMinor, receivedBy: receivedBy.trim(), note: note.trim()));
  }

  Book recordPermission(String accountId, String accountName, String note, {required String id, required DateTime now}) {
    if (accountId.trim().isEmpty) throw const Refusal('Give the account id.');
    if (note.trim().length < 5) throw const Refusal('Say how the borrower gave permission (for example, a signed note and its date).');
    final local = now.toLocal();
    return _with(add: Permission(id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local),
        accountId: accountId.trim(), accountName: accountName.trim(), note: note.trim()));
  }

  Book recordExport(String forDay, List<String> entryIds, {required String id, required DateTime now}) {
    final local = now.toLocal();
    return _with(add: Exported(id: id, recordedAt: now.toUtc(), day: dayKey(local), clock: clockOf(local),
        forDay: forDay, entryIds: entryIds));
  }

  /// Entries recorded against [day]'s list. Once there are any, the list
  /// cannot be replaced: dues already shown on receipts would change under them.
  int entriesOn(String day) =>
      entries.where((e) => (e is Collection || e is Visit) && e.day == day).length;

  Book withList(String day, List<Account> accounts, {required DateTime now}) {
    if (day.compareTo(dayKey(now.toLocal())) < 0) throw const Refusal('A list can only be loaded for today or a later day.');
    final n = entriesOn(day);
    // Only replacing a list can change dues already shown on receipts.
    if (n > 0 && (lists[day]?.isNotEmpty ?? false)) {
      throw Refusal('$n ${n == 1 ? 'entry is' : 'entries are'} already recorded against the $day list, so it cannot be replaced. '
          'Add any new account one at a time instead.');
    }
    return _with(lists: {...lists, day: List.unmodifiable(accounts)});
  }

  Book addAccount(String day, Account a, {required DateTime now}) {
    if (day.compareTo(dayKey(now.toLocal())) < 0) throw const Refusal('Accounts can only be added to today or a later day.');
    if (a.id.trim().isEmpty || a.name.trim().isEmpty) throw const Refusal('Give the account id and name.');
    if (a.dueMinor <= 0) throw const Refusal('Enter the amount due.');
    final same = accountOn(day, a.id);
    if (same != null) throw Refusal('“${a.id}” is already on this list as ${same.id} (${same.name}).');
    return _with(lists: {...lists, day: List.unmodifiable([...?lists[day], a])});
  }

  // ----- storage ---------------------------------------------------------

  Map<String, Object?> toJson() => {
    'format': format,
    'settings': settings.toJson(),
    'lists': {for (final e in lists.entries) e.key: [for (final a in e.value) a.toJson()]},
    'entries': [for (final e in entries) e.toJson()],
    'seqFloor': seqFloor,
  };

  /// Throws [FormatException] for anything that is not a whole book of this
  /// format; never returns a partial or empty book for damaged data.
  static Book fromJson(Object? json) {
    try {
      final j = (json as Map).cast<String, Object?>();
      if (j['format'] != format) throw FormatException('Not a $format document (format: ${j['format']}).');
      final lists = <String, List<Account>>{};
      for (final e in (j['lists'] as Map).cast<String, Object?>().entries) {
        lists[e.key] = [for (final a in e.value as List) Account.fromJson((a as Map).cast<String, Object?>())];
      }
      final entries = [for (final e in j['entries'] as List) Entry.fromJson((e as Map).cast<String, Object?>())];
      // A cancellation naming a receipt that is not there would put that
      // receipt back into every total: refuse it as damage.
      final ids = <String>{}, receipts = <String>{}, numbers = <String>{};
      for (final e in entries) {
        if (!ids.add(e.id)) throw FormatException('Entry id ${e.id} appears twice');
        if (e is Collection) {
          receipts.add(e.id);
          if (!numbers.add(e.receiptNo)) throw FormatException('Receipt ${e.receiptNo} appears twice');
        }
        final target = switch (e) {
          VoidEntry v => v.targetId,
          Confirmed c => c.targetId,
          MarkedSent m => m.targetId,
          _ => null,
        };
        if (target != null && !receipts.contains(target)) {
          throw FormatException('Entry ${e.id} refers to receipt $target, which is not earlier in the record');
        }
      }
      return Book(
        settings: Settings.fromJson((j['settings'] as Map).cast<String, Object?>()),
        lists: lists,
        entries: entries,
        seqFloor: j['seqFloor'] as int? ?? 0,
      );
    } on FormatException {
      rethrow;
    } on Object catch (e) {
      throw FormatException('The saved book has the wrong shape: $e');
    }
  }
}
