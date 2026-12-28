/// The entries of the collections register. The register is append-only:
/// nothing here can be edited or deleted. A wrong receipt is cancelled by a
/// [VoidEntry] that names it; the original stays in the register, marked.
///
/// Every entry carries two times that mean different things: [Entry.recordedAt]
/// is the phone's clock when the entry was saved, and cannot be chosen. A date
/// the agent asserts (the day a cash handover is for) is its own labelled field.
library;

import 'geo.dart';

enum PayMode {
  cash('Cash'),
  upi('UPI'),
  gcash('GCash');

  const PayMode(this.label);
  final String label;
  bool get isDigital => this != cash;

  static PayMode fromName(String n) => PayMode.values.byName(n);
}

/// Where the agent met the customer. Matters in India's lender mode, where
/// microfinance is collected at the agreed place.
enum Place {
  agreed('Agreed meeting place'),
  home('Customer’s home'),
  workplace('Customer’s workplace'),
  other('Somewhere else');

  const Place(this.label);
  final String label;
}

enum VisitOutcome {
  notMet('Customer not there (missed meeting)'),
  metNotPaid('Met, did not pay');

  const VisitOutcome(this.label);
  final String label;
}

/// Why an entry was made when it was, under the contact-hours rule in force.
enum HoursReason {
  noRule('No contact-hours rule (trade dues)'),
  inside('Inside the allowed hours'),
  borrowerPermission('Outside the hours, with the borrower’s recorded permission'),
  borrowerCameToPay('Outside the hours: the customer came to pay, no recovery visit'),
  pastDue('Outside the hours: account more than 15 days past due (SEC MC 18 s.2019 exception)');

  const HoursReason(this.label);
  final String label;
}

/// `2026-12-29` for a local time.
String dayKey(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';

String clockOf(DateTime local) =>
    '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}:${local.second.toString().padLeft(2, '0')}';

sealed class Entry {
  Entry({required this.id, required this.recordedAt, required this.day, required this.clock});

  final String id;

  /// The phone's clock at save, UTC.
  final DateTime recordedAt;

  /// Local date and time of [recordedAt], fixed at save so a later time-zone
  /// change cannot move an entry to another day.
  final String day;
  final String clock;

  String get kind;
  Map<String, Object?> get fields;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'id': id,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'day': day,
    'clock': clock,
    ...fields,
  };

  static Entry fromJson(Map<String, Object?> j) {
    final id = j['id'] as String;
    final at = DateTime.parse(j['recordedAt'] as String).toUtc();
    final day = j['day'] as String;
    final clock = j['clock'] as String;
    GeoFix? geo() => j['geo'] == null ? null : GeoFix.fromJson((j['geo'] as Map).cast<String, Object?>());
    List<String> strings(String k) => (j[k] as List? ?? const []).cast<String>();
    switch (j['kind']) {
      case 'collection':
        return Collection(
          id: id, recordedAt: at, day: day, clock: clock,
          seq: j['seq'] as int,
          receiptNo: j['receiptNo'] as String,
          accountId: j['accountId'] as String,
          accountName: j['accountName'] as String,
          onList: j['onList'] as bool,
          dueMinor: j['dueMinor'] as int?,
          paidBeforeMinor: j['paidBeforeMinor'] as int,
          amountMinor: j['amountMinor'] as int,
          currency: j['currency'] as String,
          mode: PayMode.fromName(j['mode'] as String),
          reference: j['reference'] as String,
          place: Place.values.byName(j['place'] as String),
          geo: geo(),
          geoFailure: j['geoFailure'] as String?,
          geoIssues: strings('geoIssues'),
          hoursWindow: j['hoursWindow'] as String,
          hoursReason: HoursReason.values.byName(j['hoursReason'] as String),
          missedBefore: j['missedBefore'] as int,
          note: j['note'] as String,
          agentName: j['agentName'] as String,
          agentCode: j['agentCode'] as String,
          businessName: j['businessName'] as String,
        );
      case 'visit':
        return Visit(
          id: id, recordedAt: at, day: day, clock: clock,
          accountId: j['accountId'] as String,
          accountName: j['accountName'] as String,
          onList: j['onList'] as bool,
          outcome: VisitOutcome.values.byName(j['outcome'] as String),
          place: Place.values.byName(j['place'] as String),
          geo: geo(),
          geoFailure: j['geoFailure'] as String?,
          geoIssues: strings('geoIssues'),
          hoursWindow: j['hoursWindow'] as String,
          hoursReason: HoursReason.values.byName(j['hoursReason'] as String),
          missedBefore: j['missedBefore'] as int,
          note: j['note'] as String,
        );
      case 'void':
        return VoidEntry(id: id, recordedAt: at, day: day, clock: clock,
            targetId: j['targetId'] as String, reason: j['reason'] as String);
      case 'confirm':
        return Confirmed(id: id, recordedAt: at, day: day, clock: clock,
            targetId: j['targetId'] as String, note: j['note'] as String);
      case 'sent':
        return MarkedSent(id: id, recordedAt: at, day: day, clock: clock, targetId: j['targetId'] as String);
      case 'handover':
        return Handover(id: id, recordedAt: at, day: day, clock: clock,
            forDay: j['forDay'] as String, amountMinor: j['amountMinor'] as int,
            receivedBy: j['receivedBy'] as String, note: j['note'] as String);
      case 'permission':
        return Permission(id: id, recordedAt: at, day: day, clock: clock,
            accountId: j['accountId'] as String, accountName: j['accountName'] as String, note: j['note'] as String);
      case 'export':
        return Exported(id: id, recordedAt: at, day: day, clock: clock,
            forDay: j['forDay'] as String, entryIds: strings('entryIds'));
      default:
        throw FormatException('Unknown entry kind “${j['kind']}” in entry $id');
    }
  }
}

/// Money received, with the receipt issued for it. Everything the receipt
/// showed is frozen here, including the due and the rule in force, so a later
/// change to the day's list or the settings cannot rewrite it.
class Collection extends Entry {
  Collection({
    required super.id, required super.recordedAt, required super.day, required super.clock,
    required this.seq,
    required this.receiptNo,
    required this.accountId,
    required this.accountName,
    required this.onList,
    required this.dueMinor,
    required this.paidBeforeMinor,
    required this.amountMinor,
    required this.currency,
    required this.mode,
    required this.reference,
    required this.place,
    required this.geo,
    required this.geoFailure,
    required this.geoIssues,
    required this.hoursWindow,
    required this.hoursReason,
    required this.missedBefore,
    required this.note,
    required this.agentName,
    required this.agentCode,
    required this.businessName,
  });

  final int seq;
  final String receiptNo;
  final String accountId;
  final String accountName;

  /// False for a payment from an account not on that day's list.
  final bool onList;

  /// The day's due when the receipt was issued; null off the list.
  final int? dueMinor;

  /// What this account had already paid that day when the receipt was issued.
  final int paidBeforeMinor;
  final int amountMinor;
  final String currency;
  final PayMode mode;

  /// UPI transaction reference (UTR) or GCash reference number, as the
  /// customer's screen showed it. Empty for cash.
  final String reference;
  final Place place;
  final GeoFix? geo;
  final String? geoFailure;
  final List<String> geoIssues;

  /// The contact-hours window in force when saved, e.g. `08:00–19:00`, or ''.
  final String hoursWindow;
  final HoursReason hoursReason;

  /// Missed meetings in a row before this one.
  final int missedBefore;
  final String note;
  final String agentName;
  final String agentCode;
  final String businessName;

  int? get stillDueAfterMinor {
    final due = dueMinor;
    if (due == null) return null;
    final left = due - paidBeforeMinor - amountMinor;
    return left < 0 ? 0 : left;
  }

  @override
  String get kind => 'collection';

  @override
  Map<String, Object?> get fields => {
    'seq': seq, 'receiptNo': receiptNo, 'accountId': accountId, 'accountName': accountName,
    'onList': onList, 'dueMinor': dueMinor, 'paidBeforeMinor': paidBeforeMinor,
    'amountMinor': amountMinor, 'currency': currency, 'mode': mode.name, 'reference': reference,
    'place': place.name, 'geo': geo?.toJson(), 'geoFailure': geoFailure, 'geoIssues': geoIssues,
    'hoursWindow': hoursWindow, 'hoursReason': hoursReason.name, 'missedBefore': missedBefore,
    'note': note, 'agentName': agentName, 'agentCode': agentCode, 'businessName': businessName,
  };
}

/// A call at an account that took no money: the customer was not there, or
/// was there and did not pay. Kept so a day's unpaid accounts are visibly
/// visited or visibly not, and so missed meetings can be counted.
class Visit extends Entry {
  Visit({
    required super.id, required super.recordedAt, required super.day, required super.clock,
    required this.accountId,
    required this.accountName,
    required this.onList,
    required this.outcome,
    required this.place,
    required this.geo,
    required this.geoFailure,
    required this.geoIssues,
    required this.hoursWindow,
    required this.hoursReason,
    required this.missedBefore,
    required this.note,
  });

  final String accountId;
  final String accountName;
  final bool onList;
  final VisitOutcome outcome;
  final Place place;
  final GeoFix? geo;
  final String? geoFailure;
  final List<String> geoIssues;
  final String hoursWindow;
  final HoursReason hoursReason;
  final int missedBefore;
  final String note;

  @override
  String get kind => 'visit';

  @override
  Map<String, Object?> get fields => {
    'accountId': accountId, 'accountName': accountName, 'onList': onList,
    'outcome': outcome.name, 'place': place.name, 'geo': geo?.toJson(),
    'geoFailure': geoFailure, 'geoIssues': geoIssues, 'hoursWindow': hoursWindow,
    'hoursReason': hoursReason.name, 'missedBefore': missedBefore, 'note': note,
  };
}

/// Cancels one receipt. The receipt stays in the register, marked cancelled,
/// and drops out of every total.
class VoidEntry extends Entry {
  VoidEntry({required super.id, required super.recordedAt, required super.day, required super.clock,
      required this.targetId, required this.reason});
  final String targetId;
  final String reason;
  @override
  String get kind => 'void';
  @override
  Map<String, Object?> get fields => {'targetId': targetId, 'reason': reason};
}

/// The agent (or office) found this UPI/GCash payment in the receiving
/// account's statement. Until then a digital collection is only what the
/// customer's screen showed.
class Confirmed extends Entry {
  Confirmed({required super.id, required super.recordedAt, required super.day, required super.clock,
      required this.targetId, required this.note});
  final String targetId;
  final String note;
  @override
  String get kind => 'confirm';
  @override
  Map<String, Object?> get fields => {'targetId': targetId, 'note': note};
}

/// The agent says they sent the receipt to the customer. The app cannot see
/// whether it was sent; this is the agent's word, and is shown as such.
class MarkedSent extends Entry {
  MarkedSent({required super.id, required super.recordedAt, required super.day, required super.clock,
      required this.targetId});
  final String targetId;
  @override
  String get kind => 'sent';
  @override
  Map<String, Object?> get fields => {'targetId': targetId};
}

/// Cash handed to the office or deposited, for the collections of [forDay].
class Handover extends Entry {
  Handover({required super.id, required super.recordedAt, required super.day, required super.clock,
      required this.forDay, required this.amountMinor, required this.receivedBy, required this.note});

  /// The agent's statement of which day's cash this is.
  final String forDay;
  final int amountMinor;
  final String receivedBy;
  final String note;
  @override
  String get kind => 'handover';
  @override
  Map<String, Object?> get fields =>
      {'forDay': forDay, 'amountMinor': amountMinor, 'receivedBy': receivedBy, 'note': note};
}

/// A borrower's express permission to be contacted outside the usual hours,
/// and how it was given.
class Permission extends Entry {
  Permission({required super.id, required super.recordedAt, required super.day, required super.clock,
      required this.accountId, required this.accountName, required this.note});
  final String accountId;
  final String accountName;
  final String note;
  @override
  String get kind => 'permission';
  @override
  Map<String, Object?> get fields => {'accountId': accountId, 'accountName': accountName, 'note': note};
}

/// A handover file was produced for [forDay] holding exactly [entryIds].
/// Producing the file is not delivery: the app cannot know the office got it.
class Exported extends Entry {
  Exported({required super.id, required super.recordedAt, required super.day, required super.clock,
      required this.forDay, required this.entryIds});
  final String forDay;
  final List<String> entryIds;
  @override
  String get kind => 'export';
  @override
  Map<String, Object?> get fields => {'forDay': forDay, 'entryIds': entryIds};
}
