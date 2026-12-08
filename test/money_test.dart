import 'package:cod_remit/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parsePesos', () {
    const ok = <String, int>{
      '250': 25000,
      '1,250': 125000,
      '1250.5': 125050,
      '1,250.50': 125050,
      '₱250': 25000,
      'P 99.99': 9999,
      'php 1000': 100000,
      '0': 0,
      ' 12.05 ': 1205,
    };
    ok.forEach((raw, want) {
      test('"$raw" -> $want', () => expect(parsePesos(raw), want));
    });

    for (final bad in ['', 'abc', '-5', '1.234', '12..0', '10000001', '1e3']) {
      test('"$bad" is rejected', () => expect(parsePesos(bad), isNull));
    }

    test('the cap itself is accepted', () {
      expect(parsePesos('10000000'), maxCentavos);
    });
  });

  group('formatPesos', () {
    test('whole pesos hide centavos', () {
      expect(formatPesos(125000), '₱1,250');
      expect(formatPesos(0), '₱0');
      expect(formatPesos(123456700), '₱1,234,567');
    });
    test('centavos are shown when present', () {
      expect(formatPesos(125050), '₱1,250.50');
      expect(formatPesos(5), '₱0.05');
    });
    test('negative keeps the sign in front', () {
      expect(formatPesos(-7500), '-₱75');
    });
  });

  test('input round-trips through parsePesos', () {
    for (final c in [0, 5, 100, 125050, 99999999]) {
      expect(parsePesos(centavosToInput(c)), c);
    }
  });

  test('a day of small amounts adds up exactly (no float drift)', () {
    // 0.10 + 0.20 is not 0.30 in binary floating point; in centavos it is.
    final total = List.filled(1000, parsePesos('0.10')!)
        .followedBy(List.filled(1000, parsePesos('0.20')!))
        .fold(0, (a, b) => a + b);
    expect(total, parsePesos('300')!);
  });
}
