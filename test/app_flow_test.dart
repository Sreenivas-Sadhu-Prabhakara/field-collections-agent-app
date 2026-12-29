import 'dart:convert';

import 'package:field_collections/data/book_repository.dart';
import 'package:field_collections/data/book_store.dart';
import 'package:field_collections/data/device.dart';
import 'package:field_collections/domain/book.dart';
import 'package:field_collections/domain/entries.dart';
import 'package:field_collections/domain/geo.dart';
import 'package:field_collections/domain/rules.dart';
import 'package:field_collections/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeDevice extends Device {
  FakeDevice(this.when);
  DateTime Function() when;
  final shared = <String>[];
  final copied = <String>[];
  LocateResult? next;

  @override
  Future<LocateResult> locate() async =>
      next ?? LocateResult.fix(GeoFix(lat: 12.9716, lng: 77.5946, at: when().toUtc(), accuracyM: 9));

  @override
  Future<bool> share(String text, {String subject = ''}) async {
    shared.add(text);
    return true;
  }

  @override
  Future<void> copy(String text) async => copied.add(text);
}

/// A repository that refuses every write, as a full phone would.
class FullRepo extends BookRepository {
  FullRepo(super.prefs);
  @override
  Future<bool> save(Book book) async => false;
}

DateTime clockNow = DateTime(2026, 12, 29, 10, 15);

Future<(BookStore, FakeDevice)> pumpApp(WidgetTester tester,
    {double textScale = 1.0, BookRepository? repo, Map<String, Object> stored = const {}}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues(stored);
  final prefs = await SharedPreferences.getInstance();
  final store = BookStore(repo ?? BookRepository(prefs), clock: () => clockNow);
  final device = FakeDevice(() => clockNow);
  await tester.pumpWidget(FieldCollectionsApp(store: store, device: device));
  await tester.pumpAndSettle();
  return (store, device);
}

Future<void> setUpAgent(WidgetTester tester) async {
  await tapIt(tester, find.text('Settings').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextField, 'Business you collect for'), 'Made-up Microfinance');
  await tester.enterText(find.widgetWithText(TextField, 'Your name (on receipts)'), 'Test Agent');
  await tester.enterText(find.widgetWithText(TextField, 'Agent code (letters and digits)'), 'a7');
  await tester.scrollUntilVisible(find.text('Save settings'), 200, scrollable: find.byType(Scrollable).first);
  await tapIt(tester, find.text('Save settings'));
  await tester.pumpAndSettle();
  closeSnack(tester);
  await tester.pumpAndSettle();
  await tapIt(tester, find.text('Today').last);
  await tester.pumpAndSettle();
}

Future<void> loadList(WidgetTester tester) async {
  await tapIt(tester, find.text('Load list'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'account_id,name,due,lat,lng\n'
      'AC-1,Asha Rao,"1,000",12.9716,77.5946\nAC-2,Bala K,500,,\n');
  await tapIt(tester, find.text('Check the list'));
  await tester.pumpAndSettle();
  expect(await reveal(tester, find.text('₹1,500.00')), findsOneWidget);
  await tapIt(tester, find.text('Load 2 accounts for 2026-12-29'));
  await tester.pumpAndSettle();
}

/// Scrolls [f] into view, building it first if the list has not yet.
Future<Finder> reveal(WidgetTester t, Finder f) async {
  final scroll = find.byType(Scrollable).first;
  for (final delta in [200.0, -200.0]) {
    if (f.evaluate().isNotEmpty) break;
    try {
      await t.scrollUntilVisible(f, delta, scrollable: scroll, maxScrolls: 40);
    } on StateError {
      // not found scrolling this way; try the other
    }
  }
  if (f.evaluate().isNotEmpty) {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
  }
  return f;
}

Future<void> tapIt(WidgetTester t, Finder f) async {
  await reveal(t, f);
  await t.tap(f.first);
  await t.pumpAndSettle();
}

void closeSnack(WidgetTester tester) =>
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();

void main() {
  setUp(() => clockNow = DateTime(2026, 12, 29, 10, 15));

  for (final scale in [1.0, 1.3]) {
    testWidgets('every screen opens without overflow at 390x844, text ×$scale', (tester) async {
      await pumpApp(tester, textScale: scale);
      expect(await reveal(tester, find.textContaining('Set up the business')), findsOneWidget);
      await setUpAgent(tester);
      await loadList(tester);
      // Collect screen, both ways, and the off-list payment screen.
      await tapIt(tester, find.text('Collect'));
      await tester.pumpAndSettle();
      await tapIt(tester, find.text('No payment'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Payment not on list'), -200, scrollable: find.byType(Scrollable).first);
      await tapIt(tester, find.text('Payment not on list'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      for (final tab in ['Day close', 'Register', 'Settings', 'Today']) {
        await tapIt(tester, find.text(tab).last);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the main job: collect, receipt, day close, handover file, and it survives a restart', (tester) async {
    final (store, device) = await pumpApp(tester);
    await setUpAgent(tester);
    await loadList(tester);

    await tapIt(tester, find.text('Collect'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.textContaining('within 9 m')), findsOneWidget);
    // A decimal comma is refused on screen, not read as 6,050.
    await tester.enterText(find.widgetWithText(TextField, 'Amount received (INR)'), '60,50');
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.textContaining('“60,50” is not a number')), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Amount received (INR)'), '600');
    await tapIt(tester, find.text('Save and issue receipt'));
    await tester.pumpAndSettle();

    expect(await reveal(tester, find.text('R-A7-00001')), findsOneWidget);
    expect(await reveal(tester, find.textContaining('Still due today: ₹400.00')), findsOneWidget);
    expect(await reveal(tester, find.textContaining('Prepared, not marked as sent')), findsOneWidget);
    await tapIt(tester, find.text('Share'));
    await tester.pumpAndSettle();
    expect(device.shared.single, contains('Amount: ₹600.00 by Cash'));
    expect(await reveal(tester, find.textContaining('Prepared, not marked as sent')), findsOneWidget, reason: 'sharing is not sending');
    await tapIt(tester, find.text('I have sent it'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.textContaining('You marked this as sent')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Bala: UPI 500.
    clockNow = DateTime(2026, 12, 29, 11, 0);
    await tapIt(tester, find.descendant(
        of: find.ancestor(of: find.text('Bala K'), matching: find.byType(Card)), matching: find.text('Collect')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Amount received (INR)'), '500');
    await tapIt(tester, find.text('UPI'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'UPI reference number'), '412356789012');
    await tapIt(tester, find.text('Save and issue receipt'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.textContaining('NOT yet found in the receiving statement')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tapIt(tester, find.text('Day close').last);
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.text('Cash ₹600.00 not yet handed over.')), findsOneWidget);
    expect(await reveal(tester, find.textContaining('1 account short by ₹400.00')), findsOneWidget);
    expect(await reveal(tester, find.textContaining('1 UPI/GCash payment not yet found')), findsOneWidget);

    await tapIt(tester, find.text('Record cash handover'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Cash counted and handed over (INR)'), '550');
    await tester.enterText(find.widgetWithText(TextField, 'Received by, or deposited where'), 'Branch cashier');
    await tapIt(tester, find.text('Record'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.text('Cash handed over is ₹50.00 less than cash collected.')), findsOneWidget);

    await tapIt(tester, find.text('Handover file'));
    await tester.pumpAndSettle();
    await tapIt(tester, find.widgetWithText(FilledButton, 'Share'));
    await tester.pumpAndSettle();
    expect(device.shared.last, startsWith('layout,openmsme-field-collections-handover-v1'));
    expect(device.shared.last, contains('summary,cash_collected,600.00,cash_handed_over,550.00,gap,-50.00'));
    closeSnack(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('in no handover file'), findsNothing);

    // Restart: a new store over the same storage shows the same day.
    final saved = store.book.toJson();
    final prefs = await SharedPreferences.getInstance();
    final reopened = BookStore(BookRepository(prefs), clock: () => clockNow);
    expect(jsonEncode(reopened.book.toJson()), jsonEncode(saved));
    expect(reopened.book.collections.map((c) => c.receiptNo), ['R-A7-00001', 'R-A7-00002']);
  });

  testWidgets('India lender mode blocks a recovery visit after 19:00', (tester) async {
    final (store, _) = await pumpApp(tester);
    await setUpAgent(tester);
    await store.apply((b, _, _) => b.withSettings(b.settings.copyWith(kind: CollectorKind.lender)));
    await loadList(tester);
    clockNow = DateTime(2026, 12, 29, 19, 30);
    await tapIt(tester, find.text('No payment'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.textContaining('A recovery visit cannot be recorded now')), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Record the visit');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(store.book.entries.whereType<Visit>(), isEmpty);
  });

  testWidgets('a GPS failure is shown loudly and stored with the receipt', (tester) async {
    final (store, device) = await pumpApp(tester);
    await setUpAgent(tester);
    await loadList(tester);
    device.next = const LocateResult.failed('Location permission was refused.');
    await tapIt(tester, find.text('Collect'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.textContaining('Location doubtful: No location: Location permission was refused.')), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Amount received (INR)'), '100');
    await tapIt(tester, find.text('Save and issue receipt'));
    await tester.pumpAndSettle();
    expect(store.book.collections.single.geoIssues.single, contains('permission was refused'));
    expect(await reveal(tester, find.textContaining('Location: No location')), findsOneWidget);
  });

  testWidgets('an entry the phone would not store is not shown as recorded', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final good = BookRepository(prefs);
    await good.save(Book().withSettings(const Settings(businessName: 'B', agentName: 'A', agentCode: 'A7')));
    final (store, _) = await pumpApp(tester, repo: FullRepo(prefs), stored: {
      BookRepository.key: prefs.getString(BookRepository.key)!,
    });
    await tapIt(tester, find.text('Payment not on list'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Account id'), 'ZZ-1');
    await tester.enterText(find.widgetWithText(TextField, 'Customer name'), 'Walk-in');
    await tester.enterText(find.widgetWithText(TextField, 'Amount received (INR)'), '100');
    await tapIt(tester, find.text('Save and issue receipt'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.textContaining('was NOT recorded')), findsOneWidget);
    expect(store.book.entries, isEmpty);
  });

  testWidgets('setting a damaged record aside keeps receipt numbering past it, across a restart (review)', (tester) async {
    SharedPreferences.setMockInitialValues({BookRepository.key: '{"format":"field-collections-book-v1","entries":[{"kind":"collection","seq":41,'});
    final prefs = await SharedPreferences.getInstance();
    final store = BookStore(BookRepository(prefs), clock: () => clockNow);
    expect(store.damaged, isNotNull);
    expect(await store.setAsideDamaged(), isTrue);
    expect(store.book.nextSeq, 42);
    expect(BookStore(BookRepository(prefs), clock: () => clockNow).book.nextSeq, 42, reason: 'stored, not only in memory');
  });

  testWidgets('damaged storage is never opened as an empty record', (tester) async {
    final (store, device) = await pumpApp(tester, stored: {BookRepository.key: '{"format":"field-collections-book-v1","entr'});
    expect(await reveal(tester, find.text('The saved record could not be read')), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    expect(await store.apply((b, _, _) => b), contains('could not be read'));
    await tapIt(tester, find.text('Copy the damaged data'));
    await tester.pumpAndSettle();
    expect(device.copied.single, startsWith('{"format"'));
    await tapIt(tester, find.text('Set it aside and start a new record'));
    await tester.pumpAndSettle();
    await tapIt(tester, find.text('Set aside and start new'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, find.text('Today').last), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((k) => k.contains('.damaged.')), hasLength(1), reason: 'kept, not deleted');
  });
}
