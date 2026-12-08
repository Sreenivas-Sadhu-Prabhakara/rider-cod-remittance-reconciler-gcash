/// The rider's end-of-day remittance sheet, and the code that carries it to
/// the shop's phone.
library;

import 'dart:convert';

import 'money.dart';
import 'otp.dart';
import 'parcel.dart';

/// Rider names are matched without case or extra spaces, so "Jun  Reyes" on
/// the rider's phone and "jun reyes" on the shop's are one rider.
String riderKey(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// One parcel as it stood when the sheet was made.
class SheetLine {
  const SheetLine({
    required this.tracking,
    required this.codDue,
    required this.status,
    this.recipient = '',
    this.method = PayMethod.cash,
    this.collected = 0,
    this.walletRef = '',
    this.invoiceNo = '',
    this.otpGiven = '',
    this.hasPhoto = false,
    this.at,
    this.failReason = '',
  });

  factory SheetLine.of(Parcel p) {
    final d = p.delivery;
    return SheetLine(
      tracking: p.tracking,
      recipient: p.recipient,
      codDue: p.codDue,
      status: p.status,
      method: d?.method ?? PayMethod.cash,
      collected: d?.collected ?? 0,
      walletRef: d?.walletRef ?? '',
      invoiceNo: d?.invoiceNo ?? '',
      otpGiven: d?.otpGiven ?? '',
      hasPhoto: (d?.photoPath ?? '').isNotEmpty,
      at: p.closedAt,
      failReason: p.failReason,
    );
  }

  final String tracking;
  final String recipient;
  final int codDue;
  final ParcelStatus status;
  final PayMethod method;
  final int collected;
  final String walletRef;
  final String invoiceNo;
  final String otpGiven;
  final bool hasPhoto;
  final DateTime? at;
  final String failReason;

  bool get isDelivered => status == ParcelStatus.delivered;

  /// Cash the rider is holding for this parcel.
  int get cash => isDelivered && method == PayMethod.cash ? collected : 0;

  /// Money that went straight to the shop's wallet or bank for this parcel.
  int get wallet => isDelivered && method.isWallet ? collected : 0;

  // Short keys: the sheet travels as a pasted code in a chat message.
  Map<String, Object?> toJson() => {
    't': tracking,
    if (recipient.isNotEmpty) 'r': recipient,
    'd': codDue,
    's': status.code,
    if (isDelivered) ...{
      'm': method.code,
      'c': collected,
      if (walletRef.isNotEmpty) 'w': walletRef,
      if (invoiceNo.isNotEmpty) 'i': invoiceNo,
      if (otpGiven.isNotEmpty) 'o': otpGiven,
      'p': hasPhoto,
    },
    if (at != null) 'a': at!.toIso8601String(),
    if (failReason.isNotEmpty) 'f': failReason,
  };

  static SheetLine fromJson(Map<String, Object?> j) {
    final collected = (j['c'] as num?)?.toInt() ?? 0;
    final codDue = (j['d'] as num?)?.toInt() ?? 0;
    if (collected < 0 || collected > maxCentavos) {
      throw const FormatException('An amount on the sheet is out of range.');
    }
    if (codDue < 0 || codDue > maxCentavos) {
      throw const FormatException('A COD amount on the sheet is out of range.');
    }
    final tracking = normalizeTracking(j['t'] as String? ?? '');
    if (tracking.isEmpty) {
      throw const FormatException('A parcel on the sheet has no tracking no.');
    }
    return SheetLine(
      tracking: tracking,
      recipient: j['r'] as String? ?? '',
      codDue: codDue,
      status: ParcelStatus.fromCode(j['s'] as String?),
      method: PayMethod.fromCode(j['m'] as String?),
      collected: collected,
      walletRef: j['w'] as String? ?? '',
      invoiceNo: j['i'] as String? ?? '',
      otpGiven: j['o'] as String? ?? '',
      hasPhoto: j['p'] as bool? ?? false,
      at: j['a'] == null ? null : DateTime.parse(j['a'] as String),
      failReason: j['f'] as String? ?? '',
    );
  }
}

class RemittanceSheet {
  const RemittanceSheet({
    required this.riderName,
    required this.day,
    required this.createdAt,
    required this.lines,
  });

  final String riderName;

  /// The [dayKey] this sheet covers.
  final String day;
  final DateTime createdAt;
  final List<SheetLine> lines;

  /// One rider, one day. Re-sending the sheet later the same day replaces the
  /// earlier one at the shop instead of counting its cash twice.
  String get id => '${riderKey(riderName)}|$day';

  Iterable<SheetLine> get delivered => lines.where((l) => l.isDelivered);

  /// Cash the rider must hand over for this day.
  int get cashCollected => lines.fold(0, (s, l) => s + l.cash);

  int walletCollected(PayMethod m) =>
      delivered.where((l) => l.method == m).fold(0, (s, l) => s + l.collected);

  int get walletTotal => lines.fold(0, (s, l) => s + l.wallet);

  int count(ParcelStatus s) => lines.where((l) => l.status == s).length;

  Map<String, Object?> toJson() => {
    'v': 1,
    'rider': riderName,
    'day': day,
    'made': createdAt.toIso8601String(),
    'lines': [for (final l in lines) l.toJson()],
  };

  static RemittanceSheet fromJson(Map<String, Object?> j) {
    final rider = (j['rider'] as String? ?? '').trim();
    final day = j['day'] as String? ?? '';
    if (rider.isEmpty) throw const FormatException('The sheet has no rider.');
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) {
      throw const FormatException('The sheet has no valid date.');
    }
    return RemittanceSheet(
      riderName: rider,
      day: day,
      createdAt: DateTime.parse(j['made'] as String),
      lines: [
        for (final l in (j['lines'] as List? ?? const []))
          SheetLine.fromJson((l as Map).cast<String, Object?>()),
      ],
    );
  }
}

/// Builds [riderName]'s sheet for [day] from the parcels on their phone.
///
/// It lists every parcel delivered or failed on that day, plus every parcel
/// still in the bag (whatever day it was picked up), so the shop sees what is
/// still out as well as what was paid.
RemittanceSheet buildSheet({
  required String riderName,
  required String day,
  required Iterable<Parcel> parcels,
  required DateTime now,
}) {
  final lines = [
    for (final p in parcels)
      if (p.status == ParcelStatus.pending ||
          (p.closedAt != null && dayKey(p.closedAt!) == day))
        SheetLine.of(p),
  ];
  lines.sort((a, b) {
    // Closed parcels in the order they were closed, the bag at the end.
    if (a.at == null || b.at == null) {
      if (a.at == b.at) return a.tracking.compareTo(b.tracking);
      return a.at == null ? 1 : -1;
    }
    return a.at!.compareTo(b.at!);
  });
  return RemittanceSheet(
    riderName: riderName.trim(),
    day: day,
    createdAt: now,
    lines: lines,
  );
}

/// The sheet as a person reads it: totals first, then one line per parcel.
String sheetText(RemittanceSheet s) {
  final b = StringBuffer()
    ..writeln('COD remittance — ${s.riderName} — ${dayLabel(s.day)}')
    ..writeln(
      'Delivered ${s.count(ParcelStatus.delivered)} · '
      'Failed ${s.count(ParcelStatus.failed)} · '
      'Still with rider ${s.count(ParcelStatus.pending)}',
    )
    ..writeln('CASH TO HAND OVER: ${formatPesos(s.cashCollected)}');
  for (final m in PayMethod.values.where((m) => m.isWallet)) {
    final v = s.walletCollected(m);
    if (v > 0) b.writeln('${m.label} (to shop account): ${formatPesos(v)}');
  }
  b.writeln();
  for (final l in s.lines) {
    final who = l.recipient.isEmpty ? '' : ' ${l.recipient}';
    switch (l.status) {
      case ParcelStatus.delivered:
        final ref = l.walletRef.isEmpty ? '' : ' ref ${l.walletRef}';
        final inv = l.invoiceNo.isEmpty ? '' : ' inv ${l.invoiceNo}';
        b.writeln(
          '${l.tracking}$who: ${l.method.label} '
          '${formatPesos(l.collected)}$ref$inv',
        );
      case ParcelStatus.failed:
        b.writeln('${l.tracking}$who: FAILED ${l.failReason}'.trimRight());
      case ParcelStatus.pending:
        b.writeln('${l.tracking}$who: still with rider');
    }
  }
  return b.toString().trimRight();
}

const String _prefix = 'CODREMIT1';

/// The sheet as one pasteable token: `CODREMIT1:<data>:<check>`.
///
/// The check is an FNV-1a hash, which catches a code that was cut short or
/// mangled in a chat app. It is **not** a signature — someone who knows the
/// format could edit a sheet and recompute it. What stops a rider inventing a
/// delivery is the delivery code, which only the shop and the customer know.
String encodeSheet(RemittanceSheet s) {
  final data = base64Url
      .encode(utf8.encode(jsonEncode(s.toJson())))
      .replaceAll('=', '');
  return '$_prefix:$data:${_fnv1a(data)}';
}

/// Finds a sheet code anywhere in [pasted] (the whole chat message is fine)
/// and decodes it. Throws [FormatException] with a sentence a shop owner can
/// act on.
RemittanceSheet decodeSheet(String pasted) {
  final m = RegExp(
    '$_prefix:([A-Za-z0-9_-]+):([0-9a-f]{8})',
  ).firstMatch(pasted);
  if (m == null) {
    throw const FormatException(
      'No remittance code found. Ask the rider to copy the sheet again.',
    );
  }
  final data = m.group(1)!;
  if (_fnv1a(data) != m.group(2)) {
    throw const FormatException(
      'The code is damaged (check failed). Ask the rider to copy it again.',
    );
  }
  try {
    final padded = data.padRight((data.length + 3) ~/ 4 * 4, '=');
    final json = jsonDecode(utf8.decode(base64Url.decode(padded)));
    return RemittanceSheet.fromJson((json as Map).cast<String, Object?>());
  } on FormatException {
    rethrow;
  } on Object {
    throw const FormatException('The code could not be read.');
  }
}

String _fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in utf8.encode(s)) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}
