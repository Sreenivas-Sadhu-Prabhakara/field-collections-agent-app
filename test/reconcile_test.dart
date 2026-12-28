import 'package:field_collections/domain/entries.dart';
import 'package:field_collections/domain/reconcile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('worked day: dues, per-account shortfall, modes and cash gap (hand-checked)', () {
    // List: AC-1 due 1,000.00; AC-2 due 500.00; AC-3 due 200.00.
    var b = freshBook();
    b = collect(b, 'AC-1', 60000, at(10)).$1; // cash 600.00
    b = collect(b, 'AC-1', 40000, at(10, 30), mode: PayMode.upi, ref: '412356789012').$1; // UPI 400.00
    b = collect(b, 'AC-2', 70000, at(11)).$1; // cash 700.00, 200.00 above due
    b = collect(b, 'ZZ-9', 5000, at(12), name: 'Walk-in Dev').$1; // off-list cash 50.00
    b = b.recordHandover(forDay: today, amountMinor: 135000, receivedBy: 'branch', id: nid(), now: at(18));
    final r = DayReport.build(b, today);

    expect(r.due, 170000); // 1,700.00
    expect(r.collectedOnList, 170000); // 1,000 + 700
    // The naive total says "fully collected". Account by account it is not:
    expect(r.short, 20000, reason: 'AC-3 unpaid 200.00; AC-2’s excess must not hide it');
    expect(r.excess, 20000);
    expect(r.lines.map((l) => l.status), [LineStatus.paid, LineStatus.over, LineStatus.notVisited]);
    expect(r.offListTotal, 5000);
    expect(r.byMode(PayMode.cash), 135000); // 600 + 700 + 50
    expect(r.byMode(PayMode.upi), 40000);
    expect(r.cashCollected, 135000);
    expect(r.cashGap, 0);
    expect(r.unconfirmed, hasLength(1));
    expect(r.openItems.join('\n'), allOf(
      contains('1 of 3 accounts not visited'),
      contains('short by ₹200.00'),
      contains('₹200.00 collected above the dues'),
      contains('not on the list'),
      contains('not yet found in the receiving statement'),
      contains('not marked as sent'),
      contains('in no handover file'),
    ));
    expect(r.openItems.join(), isNot(contains('Cash handed over')));
  });

  test('the docs page worked example: handover 1,300.00 leaves a gap of -50.00', () {
    var b = freshBook();
    b = collect(b, 'AC-1', 60000, at(10)).$1;
    b = collect(b, 'AC-1', 40000, at(10, 30), mode: PayMode.upi, ref: '412356789012').$1;
    b = collect(b, 'AC-2', 70000, at(11)).$1;
    b = collect(b, 'ZZ-9', 5000, at(12), name: 'Walk-in').$1;
    b = b.recordHandover(forDay: today, amountMinor: 130000, receivedBy: 'branch', id: nid(), now: at(18));
    final r = DayReport.build(b, today);
    expect([r.due, r.collectedOnList, r.short, r.excess, r.offListTotal, r.cashCollected, r.cashGap],
        [170000, 170000, 20000, 20000, 5000, 135000, -5000]);
  });

  test('cash not handed over is never shown as a zero gap', () {
    final (b, _) = collect(freshBook(), 'AC-3', 20000, at(10));
    final r = DayReport.build(b, today);
    expect(r.openItems, contains('Cash ₹200.00 not yet handed over.'));
    final r2 = DayReport.build(
        b.recordHandover(forDay: today, amountMinor: 15000, receivedBy: 'branch', id: nid(), now: at(18)), today);
    expect(r2.cashGap, -5000);
    expect(r2.openItems, contains('Cash handed over is ₹50.00 less than cash collected.'));
  });

  test('a visit without payment is visibly visited, not silently unpaid', () {
    final (b, _) = freshBook().recordVisit(listDay: today, accountId: 'AC-2', accountName: '', outcome: VisitOutcome.notMet,
        place: Place.agreed, id: nid(), now: at(10));
    final r = DayReport.build(b, today);
    expect(r.lines[1].status, LineStatus.visitedUnpaid);
    expect(r.lines[1].short, 50000);
  });

  test('replay order: a cancellation recorded a day late gives the same day figures (trap 16)', () {
    final base = freshBook();
    final (b, wrong) = collect(base, 'AC-1', 99000, at(10));
    final (b1, _) = collect(b, 'AC-1', 9900, at(10, 2));
    final onTime = b1.voidReceipt(wrong.id, 'typed 990 for 99', id: nid(), now: at(10, 3));
    final late = b1.voidReceipt(wrong.id, 'typed 990 for 99', id: nid(), now: DateTime(2026, 12, 30, 9));
    final a = DayReport.build(onTime, today), c = DayReport.build(late, today);
    for (final r in [a, c]) {
      expect(r.collectedOnList, 9900);
      expect(r.short, 100000 - 9900 + 70000);
      expect(r.voided.single.$1.id, wrong.id);
    }
    expect(DayReport.build(late, '2026-12-30').lines, isEmpty, reason: 'the void does not invent a new day');
  });

  test('a late cancellation after the handover file reopens the day', () {
    final (b, c) = collect(freshBook(), 'AC-3', 20000, at(10));
    final r = DayReport.build(b, today);
    final exported = b.recordExport(today, r.entryIdsForExport, id: nid(), now: at(19));
    expect(DayReport.build(exported, today).notExported, isEmpty);
    final voided = exported.voidReceipt(c.id, 'duplicate', id: nid(), now: DateTime(2026, 12, 30, 9));
    expect(DayReport.build(voided, today).notExported.single, isA<VoidEntry>());
  });

  test('entries with no list loaded say so instead of reading as all clear', () {
    final b = freshBook().withList('2026-12-31', const [], now: at(7));
    final (b2, _) = collect(b, 'ZZ', 100, DateTime(2026, 12, 31, 10), name: 'X');
    final r = DayReport.build(b2, '2026-12-31');
    expect(r.listMissing, isTrue);
    expect(r.openItems.first, contains('No list was loaded'));
  });

  test('a fully closed day has no open items', () {
    var b = freshBook();
    for (final (id, due) in [('AC-1', 100000), ('AC-2', 50000), ('AC-3', 20000)]) {
      final (b1, c) = collect(b, id, due, at(10));
      b = b1.markSent(c.id, id: nid(), now: at(10));
    }
    b = b.recordHandover(forDay: today, amountMinor: 170000, receivedBy: 'branch', id: nid(), now: at(18));
    b = b.recordExport(today, DayReport.build(b, today).entryIdsForExport, id: nid(), now: at(19));
    expect(DayReport.build(b, today).openItems, isEmpty);
  });
}
