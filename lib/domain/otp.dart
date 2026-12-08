/// Delivery codes and calendar days.
library;

import 'dart:math';

/// A fresh delivery code of [digits] digits.
///
/// The shop makes it when it dispatches a parcel and sends it to the customer
/// itself. The rider never sees it in advance: they type what the customer
/// reads out at the door, and the shop checks the two match when the
/// remittance comes in. Pass `Random.secure()` in the app; tests pass a seeded
/// [Random].
String newDeliveryCode(Random rng, {int digits = 6}) {
  final b = StringBuffer();
  for (var i = 0; i < digits; i++) {
    b.write(rng.nextInt(10));
  }
  return b.toString();
}

/// Whether the code the customer gave matches the one the shop issued.
/// Spaces and dashes the rider typed are ignored; an empty side never matches.
bool deliveryCodeMatches(String issued, String given) {
  String clean(String s) => s.replaceAll(RegExp(r'[\s\-]'), '');
  final a = clean(issued);
  final b = clean(given);
  return a.isNotEmpty && a == b;
}

/// `2026-12-08` for the local calendar day of [t]. A remittance sheet covers
/// one rider for one such day.
String dayKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-'
    '${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

/// `8 Dec 2026` for a [dayKey].
String dayLabel(String key) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final p = key.split('-');
  if (p.length != 3) return key;
  final m = int.tryParse(p[1]);
  if (m == null || m < 1 || m > 12) return key;
  return '${int.parse(p[2])} ${months[m - 1]} ${p[0]}';
}
