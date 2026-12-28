/// Every rule figure the app acts on, in this one file, each with its source.
///
/// Nothing here makes anyone compliant: these are the figures the app checks
/// entries against, so an agent sees when an entry falls outside them.
library;

import 'money.dart';

/// Who the agent collects for. The contact-hours rules bind lenders and their
/// agents, not a distributor collecting its own trade dues, so trade mode has
/// no hours rule at all.
enum CollectorKind {
  trade('Trade dues (distributor collecting its own invoices)'),
  lender('Loan repayments (a lender or its recovery agent)');

  const CollectorKind(this.label);
  final String label;

  static CollectorKind fromName(String? n) =>
      n == 'lender' ? CollectorKind.lender : CollectorKind.trade;
}

/// A contact-hours window, in minutes after local midnight, with where it
/// comes from. [verified] is false where the figure is from a secondary
/// source or typed by the user, and the UI says so.
class HoursRule {
  const HoursRule({
    required this.startMin,
    required this.endMin,
    required this.source,
    required this.url,
    required this.verified,
    this.permissionCountsFrom,
  });

  final int startMin;
  final int endMin;
  final String source;
  final String url;
  final bool verified;

  /// From when a borrower's express permission for other hours lifts the
  /// limit. Null means it always does.
  final DateTime? permissionCountsFrom;

  String get window => '${hhmm(startMin)}–${hhmm(endMin)}';

  /// Allowed from the first second of [startMin] to the last second of
  /// [endMin] itself: "before 8:00 a.m. and after 7:00 p.m." are barred, so
  /// 19:00:00 is allowed and 19:00:01 is not.
  bool allows(DateTime local) {
    final s = local.hour * 3600 + local.minute * 60 + local.second;
    return s >= startMin * 60 && s <= endMin * 60;
  }

  bool permissionCounts(DateTime local) =>
      permissionCountsFrom == null || !local.isBefore(permissionCountsFrom!);
}

String hhmm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

/// India, lender mode. In force since the RBI circular of 12 August 2022; the
/// RBI (NBFC – Responsible Business Conduct) Third Amendment Directions, 2026
/// keep it from 1 January 2027 and add that a borrower may expressly allow
/// other hours. Fixed, not editable: the only edit would be to relax it.
final HoursRule rbiHours = HoursRule(
  startMin: 8 * 60,
  endMin: 19 * 60,
  source:
      'RBI circular RBI/2022-23/108, “Outsourcing of Financial Services – '
      'Responsibilities of regulated entities employing Recovery Agents”, '
      '12 Aug 2022; RBI (NBFC – Responsible Business Conduct) Third Amendment '
      'Directions, 2026, from 1 Jan 2027',
  url: 'https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=12378',
  verified: true,
  permissionCountsFrom: DateTime(2027, 1, 1),
);

/// Philippines, lender mode: the default only. SEC Memorandum Circular No. 18,
/// s. 2019 treats contact before 6 a.m. or after 10 p.m. as unfair, unless the
/// account is more than 15 days past due or the borrower expressly consented.
/// Read from a law firm's summary, not the SEC text, and it covers SEC-licensed
/// lending and financing companies only, so it is editable and marked
/// unverified.
const int phDefaultStartMin = 6 * 60;
const int phDefaultEndMin = 22 * 60;
const String phHoursSource =
    'SEC Memorandum Circular No. 18, s. 2019 (lending and financing '
    'companies), as summarised by ACCRA Law, 8 Oct 2019 — check current rules; '
    'BSP-supervised lenders may have other rules';
const String phHoursUrl =
    'https://accralaw.com/2019/10/08/stop-debt-collection-harassment/';

HoursRule phHours(int startMin, int endMin) => HoursRule(
  startMin: startMin,
  endMin: endMin,
  source: phHoursSource,
  url: phHoursUrl,
  verified: false,
);

/// The hours rule that applies, or null when none does (trade mode).
HoursRule? hoursRuleFor(
  Country country,
  CollectorKind kind, {
  int phStartMin = phDefaultStartMin,
  int phEndMin = phDefaultEndMin,
}) {
  if (kind == CollectorKind.trade) return null;
  return country == Country.india ? rbiHours : phHours(phStartMin, phEndMin);
}

/// India, microfinance: collection is at the agreed place, and at the home or
/// workplace only after this many missed meetings in a row (from 1 Jan 2027).
const int rbiMissedMeetingsBeforeHomeVisit = 2;
final DateTime rbiConductDirectionsFrom = DateTime(2027, 1, 1);
const String rbiConductUrl =
    'https://www.rbi.org.in/Scripts/NotificationUser.aspx?Id=13672&Mode=0';

/// The SEC circular's own exception, offered as a reason in PH lender mode.
const int secPastDueDaysException = 15;
