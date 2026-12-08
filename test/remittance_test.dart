import 'dart:math';

import 'package:cod_remit/domain/otp.dart';
import 'package:cod_remit/domain/parcel.dart';
import 'package:cod_remit/domain/remittance.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

void main() {
  final parcels = [
    deliveredCash('JT001', 450, hour: 9),
    deliveredWallet('JT002', 1200, PayMethod.gcash, '1234567890123', hour: 10),
    deliveredWallet('JT003', 300, PayMethod.maya, 'MAYA88776655', hour: 11),
    deliveredCash('JT004', 99, hour: 12),
    parcel('JT005', 500).failed('Customer not home', DateTime(2026, 12, 8, 13)),
    parcel('JT006', 800), // still in the bag
    // Delivered yesterday: not on today's sheet.
    parcel('JT000', 700).delivered(
      Delivery(
        at: DateTime(2026, 12, 7, 15),
        method: PayMethod.cash,
        collected: 70000,
        photoPath: 'x',
      ),
    ),
  ];
  final sheet = buildSheet(
    riderName: ' Jun Reyes ',
    day: '2026-12-08',
    parcels: parcels,
    now: DateTime(2026, 12, 8, 18),
  );

  test('the sheet covers the day plus whatever is still in the bag', () {
    expect(sheet.lines.map((l) => l.tracking), [
      'JT001', 'JT002', 'JT003', 'JT004', 'JT005', 'JT006', //
    ]);
    expect(sheet.riderName, 'Jun Reyes');
    expect(sheet.count(ParcelStatus.delivered), 4);
    expect(sheet.count(ParcelStatus.failed), 1);
    expect(sheet.count(ParcelStatus.pending), 1);
  });

  test('cash to hand over counts cash only; wallets are split by method', () {
    expect(sheet.cashCollected, 54900); // 450 + 99
    expect(sheet.walletCollected(PayMethod.gcash), 120000);
    expect(sheet.walletCollected(PayMethod.maya), 30000);
    expect(sheet.walletTotal, 150000);
  });

  test('a failed parcel brings in no money', () {
    final failed = sheet.lines.firstWhere((l) => l.tracking == 'JT005');
    expect(failed.cash + failed.wallet, 0);
    expect(failed.failReason, 'Customer not home');
  });

  test('the text sheet leads with the cash to hand over', () {
    final text = sheetText(sheet);
    expect(text, contains('Jun Reyes — 8 Dec 2026'));
    expect(text, contains('CASH TO HAND OVER: ₱549'));
    expect(text, contains('GCash (to shop account): ₱1,200'));
    expect(text, contains('JT002: GCash ₱1,200 ref 1234567890123'));
    expect(text, contains('JT005: FAILED Customer not home'));
    expect(text, contains('JT006: still with rider'));
  });

  test('sheet id is one rider-day, regardless of name spacing/case', () {
    expect(sheet.id, 'jun reyes|2026-12-08');
    expect(riderKey('JUN   reyes'), riderKey('Jun Reyes'));
  });

  group('the pasteable code', () {
    final code = encodeSheet(sheet);

    test('round-trips every line, even inside a chat message', () {
      final back = decodeSheet(
        'Boss, sheet ko po:\n${sheetText(sheet)}\n\n$code\nSalamat',
      );
      expect(back.id, sheet.id);
      expect(back.cashCollected, sheet.cashCollected);
      expect(back.walletTotal, sheet.walletTotal);
      expect(back.lines.length, sheet.lines.length);
      final g = back.lines.firstWhere((l) => l.tracking == 'JT002');
      expect(g.method, PayMethod.gcash);
      expect(g.walletRef, '1234567890123');
      expect(g.hasPhoto, isTrue);
    });

    test('a damaged code is refused, not half-read', () {
      final i = code.length ~/ 2;
      final flipped =
          code.substring(0, i) +
          (code[i] == 'A' ? 'B' : 'A') +
          code.substring(i + 1);
      expect(() => decodeSheet(flipped), throwsFormatException);
    });

    test('a truncated code is refused', () {
      expect(
        () => decodeSheet(code.substring(0, code.length - 3)),
        throwsFormatException,
      );
    });

    test('text with no code says so', () {
      expect(() => decodeSheet('hello'), throwsFormatException);
    });
  });

  group('delivery codes', () {
    test('six digits from the given random source', () {
      final code = newDeliveryCode(_Fixed());
      expect(code, '345678');
    });
    test('match ignores spaces and dashes; empty never matches', () {
      expect(deliveryCodeMatches('482913', '482 913'), isTrue);
      expect(deliveryCodeMatches('482913', '482-913'), isTrue);
      expect(deliveryCodeMatches('482913', '482914'), isFalse);
      expect(deliveryCodeMatches('', ''), isFalse);
    });
    test('dayKey/dayLabel', () {
      expect(dayKey(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
      expect(dayLabel('2026-01-05'), '5 Jan 2026');
      expect(dayLabel('junk'), 'junk');
    });
  });

  group('the gate at the door', () {
    test('a cash COD parcel needs an amount and a photo', () {
      expect(
        deliveryProblems(
          codDue: 45000,
          method: PayMethod.cash,
          collected: null,
          walletRef: '',
          photoPath: '',
        ),
        hasLength(2),
      );
      expect(
        deliveryProblems(
          codDue: 45000,
          method: PayMethod.cash,
          collected: 0,
          walletRef: '',
          photoPath: 'p',
        ),
        ['This is a COD parcel: enter what the customer paid.'],
      );
      expect(
        deliveryProblems(
          codDue: 45000,
          method: PayMethod.cash,
          collected: 45000,
          walletRef: '',
          photoPath: 'p',
        ),
        isEmpty,
      );
    });
    test('a wallet payment needs a plausible reference', () {
      expect(
        deliveryProblems(
          codDue: 100,
          method: PayMethod.gcash,
          collected: 100,
          walletRef: '12',
          photoPath: 'p',
        ),
        ['Enter the reference number from the GCash receipt.'],
      );
      expect(
        deliveryProblems(
          codDue: 100,
          method: PayMethod.maya,
          collected: 100,
          walletRef: '1234 5678 9012',
          photoPath: 'p',
        ),
        isEmpty,
      );
    });
    test('a prepaid parcel may be delivered for nothing', () {
      expect(
        deliveryProblems(
          codDue: 0,
          method: PayMethod.cash,
          collected: 0,
          walletRef: '',
          photoPath: 'p',
        ),
        isEmpty,
      );
    });
    test('tracking numbers compare without case, spaces or dashes', () {
      expect(normalizeTracking(' jt-12 34 '), 'JT1234');
    });
  });
}

class _Fixed implements Random {
  var _n = 3;
  @override
  int nextInt(int max) => _n++ % max;
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
}
