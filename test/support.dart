import 'package:field_collections/domain/assignment.dart';
import 'package:field_collections/domain/book.dart';
import 'package:field_collections/domain/entries.dart';
import 'package:field_collections/domain/geo.dart';
import 'package:field_collections/domain/money.dart';
import 'package:field_collections/domain/rules.dart';

/// All tests run with local times; the book stores UTC and converts back.
DateTime at(int h, [int m = 0, int s = 0, int day = 29, int month = 12, int year = 2026]) =>
    DateTime(year, month, day, h, m, s);

const String today = '2026-12-29';

int _n = 0;
String nid() => 'id-${++_n}';

Book freshBook({Country country = Country.india, CollectorKind kind = CollectorKind.trade}) {
  final b = Book().withSettings(Settings(
    businessName: 'Made-up Traders',
    agentName: 'Test Agent',
    agentCode: 'A7',
    country: country,
    kind: kind,
  ));
  return b.withList(today, const [
    Account(id: 'AC-1', name: 'Asha Rao', dueMinor: 100000, lat: 12.9716, lng: 77.5946),
    Account(id: 'AC-2', name: 'Bala K', dueMinor: 50000),
    Account(id: 'AC-3', name: 'Chitra M', dueMinor: 20000),
  ], now: at(7));
}

GeoFix goodFix(DateTime when, {double lat = 12.9716, double lng = 77.5946}) =>
    GeoFix(lat: lat, lng: lng, at: when.toUtc(), accuracyM: 12);

(Book, Collection) collect(Book b, String account, int minor, DateTime when,
    {PayMode mode = PayMode.cash, String ref = '', HoursReason? reason, String name = '', Place place = Place.agreed}) =>
    b.recordCollection(
      CollectionDraft(
        listDay: dayKey(when),
        accountId: account,
        accountName: name,
        amountMinor: minor,
        mode: mode,
        reference: ref,
        place: place,
        geo: goodFix(when),
        hoursReason: reason,
      ),
      id: nid(),
      now: when,
    );
