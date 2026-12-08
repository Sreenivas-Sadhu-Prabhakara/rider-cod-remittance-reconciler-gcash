import 'package:cod_remit/domain/book.dart';
import 'package:cod_remit/domain/parcel.dart';
import 'package:cod_remit/domain/remittance.dart';
import 'package:cod_remit/domain/shop.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

Dispatch dispatch(String t, String rider, int pesos, String code) => Dispatch(
  tracking: t,
  rider: rider,
  codDue: pesos * 100,
  code: code,
  at: DateTime(2026, 12, 8, 7),
);

RemittanceSheet sheetOf(
  String rider,
  List<Parcel> ps, {
  String day = '2026-12-08',
}) => buildSheet(
  riderName: rider,
  day: day,
  parcels: ps,
  now: DateTime(2026, 12, 8, 18),
);

void main() {
  final shopBase = ShopBook.empty
      .withDispatch(dispatch('JT001', 'Jun', 450, '111111'))
      .withDispatch(dispatch('JT002', 'Jun', 1200, '222222'))
      .withDispatch(dispatch('JT003', 'Jun', 300, '333333'))
      .withDispatch(dispatch('JT009', 'Jun', 650, '999999'))
      .withDispatch(dispatch('LZ100', 'Bong', 500, '555555'));

  final junSheet = sheetOf('Jun', [
    deliveredCash('JT001', 450, otp: '111111'),
    deliveredWallet(
      'JT002',
      1200,
      PayMethod.gcash,
      '9000111122223',
      otp: '222222',
    ),
    deliveredWallet(
      'JT003',
      300,
      PayMethod.maya,
      'MAYA12345678',
      otp: '333333',
    ),
  ]);

  group('cash on hand and shortfall', () {
    test('before counting, all reported cash is on hand and no alert', () {
      final shop = shopBase.withImported(junSheet);
      final s = shop.summaryFor('Jun');
      expect(s.cashCollected, 45000);
      expect(s.cashOnHand, 45000);
      expect(s.sheetsToCount, 1);
      expect(s.walletPending, 150000);
      expect(s.alert, isFalse);
    });

    test('counting the full amount clears the rider', () {
      final shop = shopBase
          .withImported(junSheet)
          .withCashCounted(junSheet.id, 45000);
      final s = shop.summaryFor('Jun');
      expect(s.cashOnHand, 0);
      expect(s.countedShortfall, 0);
      expect(s.alert, isFalse);
      expect(
        shop.issuesFor('jun').where((i) => i.kind == IssueKind.shortRemit),
        isEmpty,
      );
    });

    test('counting less raises a shortfall alert with the amount', () {
      final shop = shopBase
          .withImported(junSheet)
          .withCashCounted(junSheet.id, 40000);
      final s = shop.summaryFor('Jun');
      expect(s.countedShortfall, 5000);
      expect(s.cashOnHand, 5000);
      expect(s.alert, isTrue);
      final short = shop
          .issuesFor('Jun')
          .singleWhere((i) => i.kind == IssueKind.shortRemit);
      expect(short.detail, contains('₱50 short'));
    });

    test('a shortfall within the tolerance does not alert', () {
      final shop = shopBase
          .copyWith(tolerance: 1000)
          .withImported(junSheet)
          .withCashCounted(junSheet.id, 44500);
      expect(shop.summaryFor('Jun').alert, isFalse);
    });

    test('paying back yesterday\'s shortfall today clears it', () {
      final yesterday = sheetOf('Jun', [
        parcel('JT050', 200).delivered(
          Delivery(
            at: DateTime(2026, 12, 7, 10),
            method: PayMethod.cash,
            collected: 20000,
            photoPath: 'p',
          ),
        ),
      ], day: '2026-12-07');
      final shop = shopBase
          .withImported(yesterday)
          .withCashCounted(yesterday.id, 15000) // ₱50 short
          .withImported(junSheet)
          .withCashCounted(junSheet.id, 50000); // ₱50 over
      final s = shop.summaryFor('Jun');
      expect(s.countedShortfall, 0);
      expect(s.cashOnHand, 0);
      expect(s.alert, isFalse);
    });

    test('re-importing the same rider-day replaces it and keeps the count', () {
      final later = sheetOf('Jun', [
        deliveredCash('JT001', 450, otp: '111111'),
        deliveredWallet(
          'JT002',
          1200,
          PayMethod.gcash,
          '9000111122223',
          otp: '222222',
        ),
        deliveredWallet(
          'JT003',
          300,
          PayMethod.maya,
          'MAYA12345678',
          otp: '333333',
        ),
        deliveredCash('JT009', 650, otp: '999999', hour: 16),
      ]);
      final shop = shopBase
          .withImported(junSheet)
          .withCashCounted(junSheet.id, 45000)
          .withImported(later);
      expect(shop.sheets, hasLength(1));
      final s = shop.summaryFor('Jun');
      expect(s.cashCollected, 110000);
      expect(s.cashReceived, 45000);
      expect(s.cashOnHand, 65000);
      expect(
        s.countedShortfall,
        65000,
        reason: 'the new cash is now short until counted again',
      );
    });
  });

  group('e-wallet payments', () {
    test('a wallet payment the shop cannot find is owed by the rider', () {
      final shop = shopBase
          .withImported(junSheet)
          .withCashCounted(junSheet.id, 45000)
          .withWalletCheck(junSheet.id, 'JT002', WalletCheck.confirmed)
          .withWalletCheck(junSheet.id, 'JT003', WalletCheck.notFound);
      final s = shop.summaryFor('Jun');
      expect(s.walletConfirmed, 120000);
      expect(s.walletNotFound, 30000);
      expect(s.walletPending, 0);
      expect(s.owed, 30000);
      expect(s.alert, isTrue);
      expect(
        shop.issuesFor('Jun').map((i) => i.kind),
        contains(IssueKind.walletNotFound),
      );
    });

    test('one reference used for two parcels is flagged on both', () {
      final dup = sheetOf('Bong', [
        deliveredWallet(
          'LZ100',
          500,
          PayMethod.gcash,
          '9000-1111-2222-3',
          otp: '555555',
        ),
      ]);
      final shop = shopBase.withImported(junSheet).withImported(dup);
      bool flagged(String rider) => shop
          .issuesFor(rider)
          .any((i) => i.kind == IssueKind.duplicateWalletRef);
      expect(flagged('Jun'), isTrue);
      expect(flagged('Bong'), isTrue);
    });
  });

  group('parcel checks', () {
    List<IssueKind> kinds(ShopBook b, String r) =>
        b.issuesFor(r).map((i) => i.kind).toList();

    test('a clean day raises only the dispatched-but-missing parcel', () {
      final shop = shopBase.withImported(junSheet);
      final issues = shop.issuesFor('Jun');
      expect(issues.map((i) => i.kind), [IssueKind.unaccounted]);
      expect(issues.single.tracking, 'JT009');
    });

    test('wrong code, no code, short collection and no photo', () {
      final s = sheetOf('Jun', [
        deliveredCash('JT001', 450, otp: '000000'),
        parcel('JT002', 1200).delivered(
          Delivery(
            at: DateTime(2026, 12, 8, 12),
            method: PayMethod.cash,
            collected: 100000,
          ),
        ),
        parcel('JT009', 650),
      ]);
      final shop = shopBase.withImported(s);
      final k = kinds(shop, 'Jun');
      expect(k, contains(IssueKind.codeMismatch));
      expect(k, contains(IssueKind.noCode));
      expect(k, contains(IssueKind.shortCollected));
      expect(k, contains(IssueKind.noPhoto));
      expect(k, contains(IssueKind.stillWithRider));
      expect(k, contains(IssueKind.unaccounted)); // JT003 left off entirely
      final short = shop
          .issuesFor('Jun')
          .firstWhere((i) => i.kind == IssueKind.shortCollected);
      expect(short.detail, contains('₱200 short'));
    });

    test('COD is checked against the dispatch, not what the rider typed', () {
      // Rider entered the parcel as ₱300 COD and collected ₱300; shop said ₱450.
      final s = sheetOf('Jun', [deliveredCash('JT001', 300, otp: '111111')]);
      expect(
        kinds(shopBase.withImported(s), 'Jun'),
        contains(IssueKind.shortCollected),
      );
    });

    test('a parcel the shop never dispatched is flagged, not trusted', () {
      final s = sheetOf('Jun', [deliveredCash('XX777', 100)]);
      expect(
        kinds(shopBase.withImported(s), 'Jun'),
        contains(IssueKind.notDispatched),
      );
    });

    test('a parcel delivered by the wrong rider is flagged', () {
      final s = sheetOf('Jun', [deliveredCash('LZ100', 500, otp: '555555')]);
      expect(
        kinds(shopBase.withImported(s), 'Jun'),
        contains(IssueKind.wrongRider),
      );
    });

    test(
      'still-with-rider yesterday, delivered today: judged as delivered',
      () {
        final y = sheetOf('Jun', [parcel('JT009', 650)], day: '2026-12-07');
        final t = sheetOf('Jun', [deliveredCash('JT009', 650, otp: '999999')]);
        final shop = ShopBook.empty
            .withDispatch(dispatch('JT009', 'Jun', 650, '999999'))
            .withImported(y)
            .withImported(t);
        expect(shop.issuesFor('Jun'), isEmpty);
      },
    );

    test('a dispatch with no sheet yet is not called missing', () {
      expect(shopBase.issuesFor('Bong'), isEmpty);
    });
  });

  test('the worked example on the explainer site', () {
    final s = sheetOf('Jun', [
      deliveredCash('JT001', 450),
      deliveredWallet('JT002', 1200, PayMethod.gcash, '9000111122223'),
      deliveredWallet('JT003', 300, PayMethod.maya, 'MAYA12345678'),
      deliveredCash('JT004', 99),
      parcel(
        'JT005',
        500,
      ).failed('Customer not home', DateTime(2026, 12, 8, 13)),
      parcel('JT006', 800),
    ]);
    expect(s.cashCollected, 54900);
    var shop = ShopBook.empty
        .withImported(s)
        .withCashCounted(s.id, 50000)
        .withWalletCheck(s.id, 'JT002', WalletCheck.confirmed)
        .withWalletCheck(s.id, 'JT003', WalletCheck.notFound);
    var sum = shop.summaryFor('Jun');
    expect(sum.countedShortfall, 4900);
    expect(sum.owed, 34900);
    expect(sum.alert, isTrue);
    // Next day he hands over ₱49 extra on a ₱0-cash sheet.
    final next = sheetOf('Jun', const [], day: '2026-12-09');
    shop = shop.withImported(next).withCashCounted(next.id, 4900);
    sum = shop.summaryFor('Jun');
    expect(sum.countedShortfall, 0);
    expect(sum.owed, 30000, reason: 'only the missing Maya payment remains');
  });

  test('riders are listed from dispatches and sheets, alerts first', () {
    final shop = shopBase
        .withImported(sheetOf('Ana', [deliveredCash('AN1', 100)]))
        .withImported(junSheet)
        .withCashCounted(junSheet.id, 0);
    expect(shop.riders, ['Ana', 'Bong', 'Jun']);
    expect(shop.summaries.first.rider, 'Jun');
  });

  test('the whole book survives a save and load', () {
    final shop = shopBase
        .copyWith(tolerance: 500)
        .withImported(junSheet)
        .withCashCounted(junSheet.id, 40000)
        .withWalletCheck(junSheet.id, 'JT003', WalletCheck.notFound);
    final book = AppBook(
      rider: const RiderBook(riderName: 'Jun').withParcel(parcel('JT001', 450)),
      shop: shop,
    );
    final back = AppBook.fromJson(book.toJson());
    expect(back.rider.riderName, 'Jun');
    expect(back.rider.parcels.single.codDue, 45000);
    expect(back.shop.tolerance, 500);
    expect(back.shop.dispatches, hasLength(5));
    final a = back.shop.summaryFor('Jun');
    final b = shop.summaryFor('Jun');
    expect(
      [a.cashOnHand, a.walletNotFound, a.countedShortfall],
      [b.cashOnHand, b.walletNotFound, b.countedShortfall],
    );
  });

  test('a malformed stored book is a FormatException', () {
    expect(() => AppBook.fromJson('nope'), throwsFormatException);
    expect(
      () => AppBook.fromJson({
        'shop': {
          'sheets': [1],
        },
      }),
      throwsFormatException,
    );
  });
}
