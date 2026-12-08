/// Peso amounts.
///
/// Every amount in this app is a whole number of **centavos** in an `int`.
/// Never a `double`: a day of COD collections is added, subtracted and
/// compared against cash on the table, and a binary fraction must not be able
/// to turn a balanced remittance into a one-centavo "shortfall".
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// Centavos in one peso.
const int centavosPerPeso = 100;

/// The largest single amount accepted: ₱10,000,000.00.
///
/// A COD parcel or a day's cash is nowhere near this; anything bigger is a
/// slipped finger. The cap also keeps parsing far from `int` overflow.
const int maxCentavos = 1000000000;

/// Reads a typed peso amount and returns centavos, or `null` if it is not one.
///
/// Accepts `250`, `1,250`, `1250.5`, `1,250.50`, `₱250`, `P250`, `PHP 250`.
/// More than two decimal places is rejected rather than silently rounded, and
/// so is a negative amount or anything over [maxCentavos].
int? parsePesos(String raw) {
  var s = raw.trim().toLowerCase();
  for (final prefix in const ['₱', 'php', 'p']) {
    if (s.startsWith(prefix)) {
      s = s.substring(prefix.length).trim();
      break;
    }
  }
  s = s.replaceAll(',', '');
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final frac = int.parse((m.group(2) ?? '0').padRight(2, '0'));
  final total = whole * centavosPerPeso + frac;
  return total > maxCentavos ? null : total;
}

/// Formats centavos for people: `₱1,250`, `₱1,250.50`, `-₱75`.
///
/// Centavos are shown only when non-zero, because COD amounts are almost
/// always whole pesos.
String formatPesos(int centavos) {
  final negative = centavos < 0;
  final abs = negative ? -centavos : centavos;
  final whole = _group((abs ~/ centavosPerPeso).toString());
  final frac = abs % centavosPerPeso;
  final body = frac == 0 ? whole : '$whole.${frac.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}₱$body';
}

/// Plain decimal for a field the user is about to edit: `250` or `250.50`.
String centavosToInput(int centavos) {
  final whole = centavos ~/ centavosPerPeso;
  final frac = centavos % centavosPerPeso;
  return frac == 0 ? '$whole' : '$whole.${frac.toString().padLeft(2, '0')}';
}

String _group(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}
