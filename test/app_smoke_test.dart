import 'dart:math';

import 'package:cod_remit/data/book_repository.dart';
import 'package:cod_remit/data/book_store.dart';
import 'package:cod_remit/domain/parcel.dart';
import 'package:cod_remit/domain/remittance.dart';
import 'package:cod_remit/domain/shop.dart';
import 'package:cod_remit/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real widget tree over a book held in memory, with a fake camera, a
/// fixed clock and a seeded code generator.
Future<BookStore> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = BookStore(
    BookRepository.unavailable(),
    takePhoto: (t) async => '/fake/$t.jpg',
    clock: () => DateTime(2026, 12, 8, 10),
    random: Random(1),
  );
  await tester.pumpWidget(CodRemitApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('rider: name, add parcel, the save gate, then the sheet', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    expect(find.textContaining('no storage'), findsOneWidget);

    await tester.tap(find.text('Set rider name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Jun Reyes');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Jun Reyes'), findsOneWidget);

    await tester.tap(find.text('Add parcel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'jt 0001');
    await tester.enterText(find.byType(TextField).at(1), '1,200');
    await tester.tap(find.text('Add to bag'));
    await tester.pumpAndSettle();
    expect(store.rider.parcels.single.tracking, 'JT0001');
    expect(store.rider.parcels.single.codDue, 120000);

    // At the door: GCash, but no reference and no photo yet.
    await tester.tap(find.text('JT0001'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GCash'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save delivery');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(find.text('Take the proof-of-delivery photo.'), findsOneWidget);
    expect(
      find.text('Enter the reference number from the GCash receipt.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextField, 'GCash reference no.'),
      '9000 1111 2222 3',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Delivery code from the customer'),
      '123456',
    );
    await tester.tap(find.text('Take proof photo'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final p = store.rider.parcels.single;
    expect(p.status, ParcelStatus.delivered);
    expect(p.delivery!.method, PayMethod.gcash);
    expect(p.delivery!.walletRef, '9000111122223');
    expect(p.delivery!.photoPath, '/fake/JT0001.jpg');
    expect(find.text('GCash ₱1,200'), findsOneWidget);

    await tester.tap(find.text('End-of-day remittance sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Copy sheet for the shop'), findsOneWidget);
    expect(
      find.textContaining('GCash (to shop account): ₱1,200'),
      findsOneWidget,
    );
  });

  testWidgets('shop: dispatch, import, count short, alert', (tester) async {
    final store = await pumpApp(tester);
    await tester.tap(find.text('Shop'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dispatch parcels to riders'), findsOneWidget);

    await tester.tap(find.text('Dispatch'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Rider'), 'Jun');
    await tester.enterText(
      find.widgetWithText(TextField, 'Tracking / waybill no.'),
      'JT1',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'COD amount (blank = prepaid)'),
      '450',
    );
    await tester.tap(find.text('Dispatch and make code'));
    await tester.pumpAndSettle();
    final code = store.shop.dispatchFor('JT1')!.code;
    expect(code, hasLength(6));
    expect(find.text('Code for JT1: $code'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // The rider's phone made this sheet; the shop imports it.
    final sheet = buildSheet(
      riderName: 'Jun',
      day: '2026-12-08',
      now: DateTime(2026, 12, 8, 18),
      parcels: [
        Parcel(
          tracking: 'JT1',
          codDue: 45000,
          addedAt: DateTime(2026, 12, 8),
        ).delivered(
          Delivery(
            at: DateTime(2026, 12, 8, 11),
            method: PayMethod.cash,
            collected: 45000,
            otpGiven: code,
            photoPath: 'x',
          ),
        ),
      ],
    );
    await tester.runAsync(() => store.importSheet(encodeSheet(sheet)));
    await tester.pumpAndSettle();
    expect(find.text('Jun'), findsOneWidget);
    expect(find.textContaining('Cash on hand ₱450'), findsOneWidget);

    await tester.tap(find.text('Jun'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Needs a look'), findsNothing);
    await tester.tap(find.text('Count cash received'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '400');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(store.shop.summaryFor('Jun').alert, isTrue);
    expect(find.text('₱50 short'), findsOneWidget);
    expect(find.textContaining('Cash short'), findsOneWidget);
    expect(store.shop.sheets.single.cashReceived, 40000);
    expect(store.shop.sheets.single.checkFor('JT1'), WalletCheck.pending);
  });
}
