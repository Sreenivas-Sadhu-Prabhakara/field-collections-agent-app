import 'dart:convert';

import 'package:field_collections/domain/assignment.dart';
import 'package:field_collections/domain/book.dart';
import 'package:field_collections/domain/entries.dart';
import 'package:field_collections/domain/money.dart';
import 'package:field_collections/domain/rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  group('receipts', () {
    test('numbers run on and are never reused, even after a cancellation', () {
      var b = freshBook();
      final (b1, c1) = collect(b, 'AC-1', 40000, at(10));
      b = b1.voidReceipt(c1.id, 'typed wrong amount', id: nid(), now: at(10, 5));
      final (b2, c2) = collect(b, 'AC-1', 4000, at(10, 6));
      expect(c1.receiptNo, 'R-A7-00001');
      expect(c2.receiptNo, 'R-A7-00002');
      expect(b2.entries.whereType<Collection>(), hasLength(2), reason: 'the cancelled receipt stays');
    });

    test('the due and what was paid before are frozen into the receipt', () {
      var b = freshBook();
      final (b1, first) = collect(b, 'ac 1', 40000, at(10));
      final (_, second) = collect(b1, 'AC-1', 30000, at(11));
      expect(first.accountId, 'AC-1', reason: 'look-alike id matched to the list');
      expect(first.onList, isTrue);
      expect(second.dueMinor, 100000);
      expect(second.paidBeforeMinor, 40000);
      expect(second.stillDueAfterMinor, 30000);
    });

    test('a receipt cannot be cancelled twice and a reason is required', () {
      final (b, c) = collect(freshBook(), 'AC-2', 50000, at(10));
      expect(() => b.voidReceipt(c.id, '', id: nid(), now: at(10)), throwsA(isA<Refusal>()));
      final v = b.voidReceipt(c.id, 'wrong account', id: nid(), now: at(10));
      expect(() => v.voidReceipt(c.id, 'again', id: nid(), now: at(10)), throwsA(isA<Refusal>()));
    });

    test('nothing can be recorded before the agent is set up', () {
      final b = Book().withList(today, const [Account(id: 'X', name: 'Y', dueMinor: 100)], now: at(7));
      expect(() => collect(b, 'X', 100, at(10)), throwsA(isA<Refusal>()));
    });
  });

  group('digital payments', () {
    test('a UPI payment needs its reference and the same reference cannot count twice', () {
      final b = freshBook();
      expect(() => collect(b, 'AC-1', 100000, at(10), mode: PayMode.upi), throwsA(isA<Refusal>()));
      final (b1, c) = collect(b, 'AC-1', 100000, at(10), mode: PayMode.upi, ref: '4123 5678 9012');
      expect(
        () => collect(b1, 'AC-2', 50000, at(11), mode: PayMode.upi, ref: '412356789012'),
        throwsA(isA<Refusal>().having((r) => r.message, 'message', contains(c.receiptNo))),
      );
      // Once cancelled, the reference can be used on the corrected receipt.
      final b2 = b1.voidReceipt(c.id, 'wrong account', id: nid(), now: at(11));
      expect(collect(b2, 'AC-2', 50000, at(11), mode: PayMode.upi, ref: '412356789012').$2.receiptNo, 'R-A7-00002');
    });

    test('GCash is offered only in the Philippines and UPI only in India', () {
      expect(() => collect(freshBook(), 'AC-1', 100, at(10), mode: PayMode.gcash, ref: '1234567890123'),
          throwsA(isA<Refusal>()));
      final ph = freshBook(country: Country.philippines);
      expect(() => collect(ph, 'AC-1', 100, at(10), mode: PayMode.upi, ref: '123456789012'), throwsA(isA<Refusal>()));
      expect(collect(ph, 'AC-1', 100, at(10), mode: PayMode.gcash, ref: '1234567890123').$2.currency, 'PHP');
    });

    test('confirmation is a separate entry and only for live digital receipts', () {
      final (b, c) = collect(freshBook(), 'AC-1', 100000, at(10), mode: PayMode.upi, ref: '412356789012');
      expect(b.isConfirmed(c.id), isFalse);
      final b1 = b.confirmDigital(c.id, 'seen in statement', id: nid(), now: at(18));
      expect(b1.isConfirmed(c.id), isTrue);
      expect(() => b1.confirmDigital(c.id, '', id: nid(), now: at(18)), throwsA(isA<Refusal>()));
      final (b2, cash) = collect(b1, 'AC-2', 100, at(11));
      expect(() => b2.confirmDigital(cash.id, '', id: nid(), now: at(18)), throwsA(isA<Refusal>()));
    });
  });

  group('the date is taken at the moment of entry', () {
    test('a screen opened yesterday cannot save into today', () {
      final b = freshBook();
      final late = DateTime(2026, 12, 30, 0, 5);
      expect(
        () => b.recordCollection(
          const CollectionDraft(listDay: today, accountId: 'AC-1', accountName: '', amountMinor: 100, mode: PayMode.cash),
          id: nid(),
          now: late,
        ),
        throwsA(isA<Refusal>().having((r) => r.message, 'message', contains('2026-12-30'))),
      );
    });

    test('an off-list payment is kept apart from the list', () {
      final (_, c) = collect(freshBook(), 'ZZ-9', 7000, at(10), name: 'Walk-in Dev');
      expect(c.onList, isFalse);
      expect(c.dueMinor, isNull);
      expect(c.stillDueAfterMinor, isNull);
    });
  });

  group('lists', () {
    test('a list cannot be replaced once entries are recorded against it (trap 24)', () {
      final (b, _) = collect(freshBook(), 'AC-1', 100, at(10));
      expect(
        () => b.withList(today, const [Account(id: 'AC-1', name: 'Asha Rao', dueMinor: 1)], now: at(11)),
        throwsA(isA<Refusal>().having((r) => r.message, 'message', contains('1 entry is already'))),
      );
      expect(() => b.withList('2026-12-28', const [], now: at(11)), throwsA(isA<Refusal>()));
    });

    test('adding an account refuses a look-alike id', () {
      final b = freshBook();
      expect(() => b.addAccount(today, const Account(id: 'ac1', name: 'Other', dueMinor: 100), now: at(9)),
          throwsA(isA<Refusal>().having((r) => r.message, 'message', contains('AC-1'))));
      expect(b.addAccount(today, const Account(id: 'AC-4', name: 'Dev', dueMinor: 100), now: at(9)).lists[today], hasLength(4));
    });
  });

  group('handover', () {
    test('cannot be for a future day and needs who received it', () {
      final b = freshBook();
      expect(() => b.recordHandover(forDay: '2026-12-30', amountMinor: 100, receivedBy: 'office', id: nid(), now: at(18)),
          throwsA(isA<Refusal>()));
      expect(() => b.recordHandover(forDay: today, amountMinor: 100, receivedBy: ' ', id: nid(), now: at(18)),
          throwsA(isA<Refusal>()));
      final b1 = b.recordHandover(forDay: '2026-12-28', amountMinor: 100, receivedBy: 'office', id: nid(), now: at(18));
      expect((b1.entries.last as Handover).day, today, reason: 'recorded today, for yesterday: two fields');
    });
  });

  group('storage', () {
    test('a book survives a round trip unchanged', () {
      var (b, c) = collect(freshBook(), 'AC-1', 40000, at(10), mode: PayMode.upi, ref: '412356789012');
      b = b.voidReceipt(c.id, 'wrong', id: nid(), now: at(11)).markSent(c.id, id: nid(), now: at(11));
      b = b.recordHandover(forDay: today, amountMinor: 100, receivedBy: 'office', id: nid(), now: at(18));
      b = b.recordPermission('AC-2', 'Bala K', 'signed note 1 Jan', id: nid(), now: at(12));
      b = b.recordExport(today, ['x'], id: nid(), now: at(19));
      final (b2, _) = b.recordVisit(listDay: today, accountId: 'AC-3', accountName: '', outcome: VisitOutcome.notMet,
          place: Place.agreed, geoFailure: 'Location is switched off on this phone.', id: nid(), now: at(13));
      final text = jsonEncode(b2.toJson());
      expect(jsonEncode(Book.fromJson(jsonDecode(text)).toJson()), text);
    });

    test('damaged data is refused, never read as an empty book', () {
      expect(() => Book.fromJson(null), throwsFormatException);
      expect(() => Book.fromJson({'format': 'something-else'}), throwsFormatException);
      final good = freshBook().toJson();
      final cut = Map<String, Object?>.from(good)..remove('entries');
      expect(() => Book.fromJson(cut), throwsFormatException);
      final badEntry = Map<String, Object?>.from(good)..['entries'] = [{'kind': 'collection', 'id': 'x'}];
      expect(() => Book.fromJson(badEntry), throwsFormatException);
    });
  });

  test('settings refuse impossible hours and bad agent codes', () {
    final b = Book();
    expect(() => b.withSettings(const Settings(phStartMin: 600, phEndMin: 600)), throwsA(isA<Refusal>()));
    expect(() => b.withSettings(const Settings(agentCode: 'A 7')), throwsA(isA<Refusal>()));
    expect(b.withSettings(const Settings(agentCode: 'a7')).receiptNoFor(3), 'R-A7-00003');
    expect(rbiHours.window, '08:00–19:00');
    final (withReceipt, _) = collect(freshBook(), 'AC-1', 100, at(10));
    expect(() => withReceipt.withSettings(withReceipt.settings.copyWith(country: Country.philippines)),
        throwsA(isA<Refusal>()), reason: 'a currency must not change under recorded receipts');
  });
}
