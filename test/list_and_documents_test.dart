import 'package:field_collections/domain/assignment.dart';
import 'package:field_collections/domain/documents.dart';
import 'package:field_collections/domain/entries.dart';
import 'package:field_collections/domain/reconcile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  group('the office list', () {
    test('columns in any order, quoted names, both groupings', () {
      final p = parseAccountList('name,due,account_id,lat,lng\n'
          '"Rao, Asha","1,00,000",AC-1,12.97,77.59\n'
          'Bala K,"100,000.50",AC-2,,\n');
      expect(p.isOk, isTrue, reason: p.errors.join());
      expect(p.accounts.map((a) => a.dueMinor), [10000000, 10000050]);
      expect(p.accounts.first.name, 'Rao, Asha');
      expect(p.accounts.last.lat, isNull);
    });

    test('an unquoted thousands comma is refused, not read as a due of 1 (review)', () {
      final p = parseAccountList('account_id,name,due\nAC-1,Asha,1,250\nAC-2,Bala,500\n');
      expect(p.isOk, isFalse);
      expect(p.accounts, isEmpty);
      expect(p.errors.single, allOf(contains('Line 2'), contains('"1,250"')));
      expect(parseAccountList('account_id,name,due\nAC-1,Asha,"1,250"\n').accounts.single.dueMinor, 125000);
    });

    test('one bad row refuses the whole list, naming the line', () {
      final p = parseAccountList('account_id,name,due\nAC-1,Asha,500\nAC-2,Bala,"80,50"\n');
      expect(p.isOk, isFalse);
      expect(p.accounts, isEmpty, reason: 'never a half-loaded day');
      expect(p.errors.single, contains('Line 3'));
      expect(p.errors.single, contains('“80,50”'));
    });

    test('ids typed two ways are one account; look-alike names are flagged', () {
      final p = parseAccountList('account_id,name,due\nAC-1,Asha Rao,5\nac 1,Other,5\nAC-3,asha  rao.,5\n');
      expect(p.errors.single, contains('already on line 2'));
      expect(p.warnings.single, contains('looks like line 2'));
    });

    test('missing columns, empty lists, bad coordinates and open quotes are refused', () {
      expect(parseAccountList('id,name,amount\n1,a,5').errors.first, contains('“account_id” is missing'));
      expect(parseAccountList('').errors.single, 'The list is empty.');
      expect(parseAccountList('account_id,name,due\n').errors.single, contains('no accounts'));
      expect(parseAccountList('account_id,name,due,lat,lng\nA,B,5,0,0').errors.single, contains('not a location'));
      expect(parseAccountList('account_id,name,due\nA,"B,5').errors.single, contains('quote'));
    });
  });

  group('receipt', () {
    test('shows the frozen figures and the reference', () {
      final (b, first) = collect(freshBook(), 'AC-1', 40000, at(10));
      final (_, c) = collect(b, 'AC-1', 25050, at(11, 15), mode: PayMode.upi, ref: '412356789012');
      final t = receiptText(c);
      expect(t, contains('Receipt R-A7-00002'));
      expect(t, contains('2026-12-29 11:15'));
      expect(t, contains('Asha Rao (account AC-1)'));
      expect(t, contains('Amount: ₹250.50 by UPI'));
      expect(t, contains('UPI reference: 412356789012'));
      expect(t, contains('Due today: ₹1,000.00. Paid today with this receipt: ₹650.50. Still due today: ₹349.50.'));
      expect(receiptText(first, cancelled: true), contains('CANCELLED'));
    });
  });

  group('handover file', () {
    test('states it is the app’s own layout and carries every entry', () {
      var (b, c) = collect(freshBook(), 'AC-1', 40000, at(10), mode: PayMode.upi, ref: '412356789012');
      b = b.voidReceipt(c.id, 'wrong, "see note"', id: nid(), now: at(10, 5));
      b = collect(b, 'AC-1', 40000, at(10, 6)).$1;
      b = b.recordHandover(forDay: today, amountMinor: 40000, receivedBy: 'branch', id: nid(), now: at(18));
      final csv = handoverCsv(b, DayReport.build(b, today), producedAt: '2026-12-29 18:30');
      final lines = csv.split('\n');
      expect(lines.first, contains('not a prescribed or official format'));
      expect(csv, contains('R-A7-00001'));
      expect(csv, contains('CANCELLED,"wrong, ""see note"""'));
      expect(csv, contains('summary,cash_collected,400.00,cash_handed_over,400.00,gap,0.00'));
      expect(csv, contains('summary,Cash,400.00,UPI,0.00'));
      expect(csv, isNot(contains('no handover file')), reason: 'the file does not report itself missing');
      expect(csv, contains('open,2 of 3 accounts not visited.'));
    });
  });
}
