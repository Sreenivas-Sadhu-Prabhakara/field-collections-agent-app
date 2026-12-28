import 'package:field_collections/domain/book.dart';
import 'package:field_collections/domain/entries.dart';
import 'package:field_collections/domain/geo.dart';
import 'package:field_collections/domain/money.dart';
import 'package:field_collections/domain/rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  group('RBI contact hours, India lender mode', () {
    test('boundaries: 08:00:00 and 19:00:00 allowed, a second either side not', () {
      expect(rbiHours.allows(at(7, 59, 59)), isFalse);
      expect(rbiHours.allows(at(8)), isTrue);
      expect(rbiHours.allows(at(19)), isTrue);
      expect(rbiHours.allows(at(19, 0, 1)), isFalse);
    });

    test('trade mode has no hours rule at all', () {
      final b = freshBook();
      final (_, c) = collect(b, 'AC-1', 100, at(21));
      expect(c.hoursReason, HoursReason.noRule);
      expect(c.hoursWindow, '');
    });

    test('outside hours a visit is blocked and a payment needs the reason', () {
      final b = freshBook(kind: CollectorKind.lender);
      expect(
        () => b.recordVisit(listDay: today, accountId: 'AC-1', accountName: '', outcome: VisitOutcome.notMet,
            place: Place.agreed, id: nid(), now: at(19, 30)),
        throwsA(isA<Refusal>().having((r) => r.message, 'm', contains('08:00–19:00'))),
      );
      expect(() => collect(b, 'AC-1', 100, at(7, 30)), throwsA(isA<Refusal>()));
      final (_, c) = collect(b, 'AC-1', 100, at(7, 30), reason: HoursReason.borrowerCameToPay);
      expect(c.hoursReason, HoursReason.borrowerCameToPay);
      expect(c.hoursWindow, '08:00–19:00', reason: 'the rule in force is frozen into the entry');
      expect(() => collect(b, 'AC-1', 100, at(7, 30), reason: HoursReason.pastDue), throwsA(isA<Refusal>()),
          reason: 'the SEC exception is not an Indian reason');
      expect(collect(b, 'AC-1', 100, at(12)).$2.hoursReason, HoursReason.inside);
    });

    test('a borrower’s permission lifts the limit only from 1 Jan 2027', () {
      final b = freshBook(kind: CollectorKind.lender)
          .recordPermission('AC-1', 'Asha Rao', 'signed note dated 20 Dec 2026', id: nid(), now: at(12));
      expect(
        () => b.recordVisit(listDay: today, accountId: 'AC-1', accountName: '', outcome: VisitOutcome.notMet,
            place: Place.agreed, id: nid(), now: at(20)),
        throwsA(isA<Refusal>().having((r) => r.message, 'm', contains('1 Jan 2027'))),
      );
      final jan = DateTime(2027, 1, 2, 20);
      final b2 = b.withList('2027-01-02', b.lists[today]!, now: jan);
      final (_, v) = b2.recordVisit(listDay: '2027-01-02', accountId: 'AC-1', accountName: '',
          outcome: VisitOutcome.notMet, place: Place.agreed, id: nid(), now: jan);
      expect(v.hoursReason, HoursReason.borrowerPermission);
    });
  });

  group('Philippines lender mode', () {
    test('default 06:00–22:00 is marked unverified and editable', () {
      final b = freshBook(country: Country.philippines, kind: CollectorKind.lender);
      expect(b.settings.hoursRule!.window, '06:00–22:00');
      expect(b.settings.hoursRule!.verified, isFalse);
      final b2 = b.withSettings(b.settings.copyWith(phStartMin: 8 * 60, phEndMin: 20 * 60));
      expect(b2.settings.hoursRule!.window, '08:00–20:00');
    });

    test('the past-due exception allows a visit, and consent counts at once', () {
      final b = freshBook(country: Country.philippines, kind: CollectorKind.lender);
      expect(() => b.recordVisit(listDay: today, accountId: 'AC-2', accountName: '', outcome: VisitOutcome.metNotPaid,
          place: Place.home, id: nid(), now: at(22, 30)), throwsA(isA<Refusal>()));
      final (_, v) = b.recordVisit(listDay: today, accountId: 'AC-2', accountName: '', outcome: VisitOutcome.metNotPaid,
          place: Place.home, hoursReason: HoursReason.pastDue, id: nid(), now: at(22, 30));
      expect(v.hoursReason, HoursReason.pastDue);
      final p = b.recordPermission('AC-3', 'Chitra M', 'text message from borrower 28 Dec', id: nid(), now: at(12));
      expect(p.contactCheck('AC-3', at(23), collecting: false).free, isTrue);
    });
  });

  group('missed meetings (India, microfinance)', () {
    test('counted in a row, reset when the borrower is met', () {
      var b = freshBook(kind: CollectorKind.lender);
      Book visit(Book b, VisitOutcome o, int h) => b.recordVisit(listDay: today, accountId: 'AC-1', accountName: '',
          outcome: o, place: Place.agreed, id: nid(), now: at(h)).$1;
      b = visit(b, VisitOutcome.notMet, 9);
      expect(b.placeWarning('AC-1', Place.home, at(10)), contains('This account has 1'));
      expect(b.placeWarning('AC-1', Place.home, at(10)), startsWith('From 1 Jan 2027'));
      b = visit(b, VisitOutcome.notMet, 10);
      expect(b.missedInARow('AC-1'), 2);
      expect(b.placeWarning('AC-1', Place.home, at(11)), isNull);
      expect(b.placeWarning('AC-1', Place.agreed, at(11)), isNull);
      final (b2, c) = collect(b, 'AC-1', 100, at(12), place: Place.home);
      expect(c.missedBefore, 2, reason: 'the count at the time is frozen into the receipt');
      expect(b2.missedInARow('AC-1'), 0);
      expect(visit(b2, VisitOutcome.metNotPaid, 13).missedInARow('AC-1'), 0);
      expect(freshBook().placeWarning('AC-1', Place.home, at(10)), isNull, reason: 'trade mode');
    });
  });

  group('geotag doubts', () {
    final when = at(10).toUtc();
    test('a good fix near the account has no issues', () {
      expect(geoIssues(fix: goodFix(at(10)), failure: null, recordedAt: when, accountLat: 12.9716, accountLng: 77.5946),
          isEmpty);
    });

    test('missing, zero, cached, vague, mocked and far fixes are all named', () {
      expect(geoIssues(fix: null, failure: 'Location permission was refused.', recordedAt: when).single,
          contains('permission was refused'));
      expect(geoIssues(fix: GeoFix(lat: 0, lng: 0, at: when, accuracyM: 5), failure: null, recordedAt: when).single,
          contains('No usable location'));
      final stale = GeoFix(lat: 12.97, lng: 77.59, at: when.subtract(const Duration(minutes: 9)), accuracyM: 10);
      expect(geoIssues(fix: stale, failure: null, recordedAt: when).single, contains('9 min older'));
      final vague = GeoFix(lat: 12.97, lng: 77.59, at: when, accuracyM: 850);
      expect(geoIssues(fix: vague, failure: null, recordedAt: when).single, contains('850 m'));
      final noAcc = GeoFix(lat: 12.97, lng: 77.59, at: when);
      expect(geoIssues(fix: noAcc, failure: null, recordedAt: when).single, contains('no accuracy'));
      final mock = GeoFix(lat: 12.97, lng: 77.59, at: when, accuracyM: 5, mocked: true);
      expect(geoIssues(fix: mock, failure: null, recordedAt: when).single, contains('mock'));
      // About 1.1 km north of the listed location.
      final far = GeoFix(lat: 12.9816, lng: 77.5946, at: when, accuracyM: 5);
      expect(geoIssues(fix: far, failure: null, recordedAt: when, accountLat: 12.9716, accountLng: 77.5946).single,
          contains('1.1 km'));
    });

    test('the issues are frozen into the entry at save', () {
      final b = freshBook();
      final (_, c) = b.recordCollection(
        const CollectionDraft(listDay: today, accountId: 'AC-1', accountName: '', amountMinor: 100,
            mode: PayMode.cash, geoFailure: 'No GPS fix within 25 seconds.'),
        id: nid(), now: at(10));
      expect(c.geoIssues.single, contains('No GPS fix'));
    });

    test('distance is right to the metre at field scale', () {
      // 0.001 degree of latitude is 111.2 m.
      expect(distanceMetres(12, 77, 12.001, 77), closeTo(111.2, 0.5));
    });
  });
}
