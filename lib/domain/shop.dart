/// The shop's side: what was dispatched to whom, what came back, and who is
/// still holding the shop's money.
library;

import 'money.dart';
import 'otp.dart';
import 'parcel.dart';
import 'remittance.dart';

/// A parcel the shop handed to a rider, with the code it sent the customer.
class Dispatch {
  const Dispatch({
    required this.tracking,
    required this.rider,
    required this.codDue,
    required this.code,
    required this.at,
    this.recipient = '',
  });

  final String tracking;
  final String rider;
  final int codDue;

  /// The delivery code the shop sent to the customer.
  final String code;
  final DateTime at;
  final String recipient;

  Map<String, Object?> toJson() => {
    'tracking': tracking,
    'rider': rider,
    'codDue': codDue,
    'code': code,
    'at': at.toIso8601String(),
    'recipient': recipient,
  };

  static Dispatch fromJson(Map<String, Object?> j) => Dispatch(
    tracking: j['tracking'] as String,
    rider: j['rider'] as String,
    codDue: (j['codDue'] as num).toInt(),
    code: j['code'] as String? ?? '',
    at: DateTime.parse(j['at'] as String),
    recipient: j['recipient'] as String? ?? '',
  );
}

/// What the shop found when it looked for an e-wallet payment in its own
/// GCash / Maya / bank history.
enum WalletCheck {
  pending('pending'),
  confirmed('confirmed'),
  notFound('notFound');

  const WalletCheck(this.code);
  final String code;

  static WalletCheck fromCode(String? c) =>
      values.firstWhere((v) => v.code == c, orElse: () => pending);
}

/// An imported sheet plus what the shop did with it.
class ShopSheet {
  const ShopSheet({
    required this.sheet,
    this.cashReceived,
    this.walletChecks = const {},
  });

  final RemittanceSheet sheet;

  /// Cash the shop counted from the rider for this sheet; `null` until counted.
  final int? cashReceived;

  /// Tracking no. → what the shop found in its wallet history.
  final Map<String, WalletCheck> walletChecks;

  bool get isCounted => cashReceived != null;

  /// Positive when the rider handed over less cash than the sheet says.
  int get shortfall => isCounted ? sheet.cashCollected - cashReceived! : 0;

  WalletCheck checkFor(String tracking) =>
      walletChecks[tracking] ?? WalletCheck.pending;

  ShopSheet copyWith({
    RemittanceSheet? sheet,
    int? cashReceived,
    Map<String, WalletCheck>? walletChecks,
  }) => ShopSheet(
    sheet: sheet ?? this.sheet,
    cashReceived: cashReceived ?? this.cashReceived,
    walletChecks: walletChecks ?? this.walletChecks,
  );

  Map<String, Object?> toJson() => {
    'sheet': sheet.toJson(),
    if (cashReceived != null) 'cashReceived': cashReceived,
    'walletChecks': {for (final e in walletChecks.entries) e.key: e.value.code},
  };

  static ShopSheet fromJson(Map<String, Object?> j) => ShopSheet(
    sheet: RemittanceSheet.fromJson(
      (j['sheet'] as Map).cast<String, Object?>(),
    ),
    cashReceived: (j['cashReceived'] as num?)?.toInt(),
    walletChecks: {
      for (final e in ((j['walletChecks'] as Map?) ?? const {}).entries)
        e.key as String: WalletCheck.fromCode(e.value as String?),
    },
  );
}

/// Where one rider stands with the shop's money.
class RiderSummary {
  const RiderSummary({
    required this.rider,
    required this.cashCollected,
    required this.cashReceived,
    required this.countedShortfall,
    required this.walletPending,
    required this.walletConfirmed,
    required this.walletNotFound,
    required this.sheetsToCount,
    required this.alert,
  });

  final String rider;

  /// All cash COD the rider reported collecting.
  final int cashCollected;

  /// All cash the shop has counted from them.
  final int cashReceived;

  /// Over counted sheets only: cash short (positive) or over (negative).
  /// Signed, so paying back yesterday's shortfall today clears it.
  final int countedShortfall;

  final int walletPending;
  final int walletConfirmed;

  /// E-wallet payments the rider reported that the shop could not find.
  final int walletNotFound;

  final int sheetsToCount;

  /// True when the shortfall is over the shop's tolerance or a wallet payment
  /// could not be found.
  final bool alert;

  /// Cash still in the rider's hands: reported but not yet counted in.
  int get cashOnHand => cashCollected - cashReceived;

  /// Everything the rider has to make good: cash on hand plus wallet payments
  /// that never reached the shop.
  int get owed => cashOnHand + walletNotFound;
}

enum IssueKind {
  shortRemit('Cash short'),
  walletNotFound('Wallet payment not found'),
  codeMismatch('Wrong delivery code'),
  noCode('No delivery code'),
  shortCollected('Collected less than COD'),
  duplicateWalletRef('Same wallet reference twice'),
  noPhoto('No proof photo'),
  notDispatched('Not dispatched by the shop'),
  wrongRider('Dispatched to another rider'),
  unaccounted('Missing from rider\'s sheet'),
  stillWithRider('Still with rider');

  const IssueKind(this.label);
  final String label;
}

class Issue {
  const Issue(this.kind, this.rider, this.detail, {this.tracking = ''});

  final IssueKind kind;
  final String rider;
  final String tracking;
  final String detail;

  @override
  String toString() => '${kind.name} $rider $tracking: $detail';
}

class ShopBook {
  const ShopBook({
    this.dispatches = const [],
    this.sheets = const [],
    this.tolerance = 0,
  });

  static const ShopBook empty = ShopBook();

  final List<Dispatch> dispatches;
  final List<ShopSheet> sheets;

  /// Centavos of cash shortfall the shop lets pass without an alert (e.g.
  /// loose change). Default zero.
  final int tolerance;

  ShopBook copyWith({
    List<Dispatch>? dispatches,
    List<ShopSheet>? sheets,
    int? tolerance,
  }) => ShopBook(
    dispatches: dispatches ?? this.dispatches,
    sheets: sheets ?? this.sheets,
    tolerance: tolerance ?? this.tolerance,
  );

  Dispatch? dispatchFor(String tracking) {
    final t = normalizeTracking(tracking);
    for (final d in dispatches) {
      if (d.tracking == t) return d;
    }
    return null;
  }

  /// Adds or replaces the dispatch for the same tracking no.
  ShopBook withDispatch(Dispatch d) => copyWith(
    dispatches: [
      for (final x in dispatches)
        if (x.tracking != d.tracking) x,
      d,
    ],
  );

  ShopBook withoutDispatch(String tracking) => copyWith(
    dispatches: [
      for (final x in dispatches)
        if (x.tracking != tracking) x,
    ],
  );

  ShopSheet? sheetById(String id) {
    for (final s in sheets) {
      if (s.sheet.id == id) return s;
    }
    return null;
  }

  /// Takes in a rider's sheet. A newer copy of the same rider-day replaces the
  /// old one but keeps the cash already counted and the wallet checks already
  /// done, so re-sending a sheet never double-counts or forgets.
  ShopBook withImported(RemittanceSheet s) {
    final old = sheetById(s.id);
    final next = old == null ? ShopSheet(sheet: s) : old.copyWith(sheet: s);
    return copyWith(
      sheets: [
        for (final x in sheets)
          if (x.sheet.id != s.id) x,
        next,
      ]..sort((a, b) => b.sheet.day.compareTo(a.sheet.day)),
    );
  }

  ShopBook withCashCounted(String sheetId, int centavos) => _mapSheet(
    sheetId,
    (s) => ShopSheet(
      sheet: s.sheet,
      cashReceived: centavos,
      walletChecks: s.walletChecks,
    ),
  );

  ShopBook withWalletCheck(String sheetId, String tracking, WalletCheck c) =>
      _mapSheet(
        sheetId,
        (s) => s.copyWith(walletChecks: {...s.walletChecks, tracking: c}),
      );

  ShopBook withoutSheet(String sheetId) => copyWith(
    sheets: [
      for (final s in sheets)
        if (s.sheet.id != sheetId) s,
    ],
  );

  ShopBook _mapSheet(String id, ShopSheet Function(ShopSheet) f) =>
      copyWith(sheets: [for (final s in sheets) s.sheet.id == id ? f(s) : s]);

  /// Every rider the shop has dispatched to or heard from, by display name.
  List<String> get riders {
    final byKey = <String, String>{};
    for (final d in dispatches) {
      byKey.putIfAbsent(riderKey(d.rider), () => d.rider.trim());
    }
    for (final s in sheets) {
      byKey.putIfAbsent(riderKey(s.sheet.riderName), () => s.sheet.riderName);
    }
    return byKey.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Iterable<ShopSheet> sheetsFor(String rider) =>
      sheets.where((s) => riderKey(s.sheet.riderName) == riderKey(rider));

  RiderSummary summaryFor(String rider) {
    var cash = 0, received = 0, shortfall = 0, toCount = 0;
    var pending = 0, confirmed = 0, notFound = 0;
    for (final s in sheetsFor(rider)) {
      cash += s.sheet.cashCollected;
      received += s.cashReceived ?? 0;
      shortfall += s.shortfall;
      if (!s.isCounted) toCount++;
      for (final l in s.sheet.delivered.where((l) => l.method.isWallet)) {
        switch (s.checkFor(l.tracking)) {
          case WalletCheck.pending:
            pending += l.collected;
          case WalletCheck.confirmed:
            confirmed += l.collected;
          case WalletCheck.notFound:
            notFound += l.collected;
        }
      }
    }
    return RiderSummary(
      rider: rider,
      cashCollected: cash,
      cashReceived: received,
      countedShortfall: shortfall,
      walletPending: pending,
      walletConfirmed: confirmed,
      walletNotFound: notFound,
      sheetsToCount: toCount,
      alert: shortfall > tolerance || notFound > 0,
    );
  }

  /// Riders with the most money outstanding first; alerts before everyone.
  List<RiderSummary> get summaries {
    final list = [for (final r in riders) summaryFor(r)];
    list.sort((a, b) {
      if (a.alert != b.alert) return a.alert ? -1 : 1;
      return b.owed.compareTo(a.owed);
    });
    return list;
  }

  /// Everything about [rider]'s parcels and cash that needs a person to look.
  ///
  /// Each parcel is judged by the newest sheet it appears on, so a parcel that
  /// was "still with rider" yesterday and delivered today is judged as
  /// delivered.
  List<Issue> issuesFor(String rider) {
    final key = riderKey(rider);
    final mine = sheetsFor(rider).toList()
      ..sort((a, b) => a.sheet.day.compareTo(b.sheet.day));
    final out = <Issue>[];

    for (final s in mine) {
      if (s.shortfall > tolerance) {
        out.add(
          Issue(
            IssueKind.shortRemit,
            rider,
            '${dayLabel(s.sheet.day)}: handed over '
            '${formatPesos(s.cashReceived!)} of '
            '${formatPesos(s.sheet.cashCollected)}, '
            '${formatPesos(s.shortfall)} short.',
          ),
        );
      }
    }

    // Latest line per tracking no., with the sheet it came from.
    final latest = <String, (SheetLine, ShopSheet)>{};
    for (final s in mine) {
      for (final l in s.sheet.lines) {
        latest[l.tracking] = (l, s);
      }
    }

    // Wallet references across every rider: one payment screenshot shown for
    // two parcels is the classic e-wallet leak.
    final refUse = <String, int>{};
    for (final s in sheets) {
      for (final l in s.sheet.delivered) {
        if (l.method.isWallet && l.walletRef.isNotEmpty) {
          final r = normalizeWalletRef(l.walletRef);
          refUse[r] = (refUse[r] ?? 0) + 1;
        }
      }
    }

    for (final (line, s) in latest.values) {
      final t = line.tracking;
      if (line.status == ParcelStatus.pending) {
        out.add(
          Issue(
            IssueKind.stillWithRider,
            rider,
            'Not delivered as of ${dayLabel(s.sheet.day)}; should come back '
            'to the shop or out again.',
            tracking: t,
          ),
        );
        continue;
      }
      if (!line.isDelivered) continue;

      final d = dispatchFor(t);
      if (d == null) {
        out.add(
          Issue(
            IssueKind.notDispatched,
            rider,
            'No dispatch record: COD amount and delivery code cannot be '
            'checked.',
            tracking: t,
          ),
        );
      } else {
        if (riderKey(d.rider) != key) {
          out.add(
            Issue(
              IssueKind.wrongRider,
              rider,
              'Dispatched to ${d.rider}.',
              tracking: t,
            ),
          );
        }
        if (d.code.isNotEmpty) {
          if (line.otpGiven.trim().isEmpty) {
            out.add(
              Issue(
                IssueKind.noCode,
                rider,
                'Delivered without the customer\'s code.',
                tracking: t,
              ),
            );
          } else if (!deliveryCodeMatches(d.code, line.otpGiven)) {
            out.add(
              Issue(
                IssueKind.codeMismatch,
                rider,
                'Code given ${line.otpGiven} does not match the code sent '
                'to the customer.',
                tracking: t,
              ),
            );
          }
        }
      }

      final due = d?.codDue ?? line.codDue;
      if (line.collected < due) {
        out.add(
          Issue(
            IssueKind.shortCollected,
            rider,
            'COD ${formatPesos(due)}, collected '
            '${formatPesos(line.collected)} '
            '(${formatPesos(due - line.collected)} short).',
            tracking: t,
          ),
        );
      }

      if (line.method.isWallet) {
        if (s.checkFor(t) == WalletCheck.notFound) {
          out.add(
            Issue(
              IssueKind.walletNotFound,
              rider,
              '${line.method.label} ${formatPesos(line.collected)} ref '
              '${line.walletRef} is not in the shop\'s history.',
              tracking: t,
            ),
          );
        }
        final r = normalizeWalletRef(line.walletRef);
        if (r.isNotEmpty && (refUse[r] ?? 0) > 1) {
          out.add(
            Issue(
              IssueKind.duplicateWalletRef,
              rider,
              'Reference ${line.walletRef} is used for more than one parcel.',
              tracking: t,
            ),
          );
        }
      }

      if (!line.hasPhoto) {
        out.add(
          Issue(
            IssueKind.noPhoto,
            rider,
            'Delivered with no proof photo.',
            tracking: t,
          ),
        );
      }
    }

    // A parcel dispatched to this rider that their own sheet for that day or
    // later leaves out entirely — not delivered, not failed, not in the bag.
    for (final d in dispatches.where((d) => riderKey(d.rider) == key)) {
      if (latest.containsKey(d.tracking)) continue;
      final dDay = dayKey(d.at);
      final later = mine.where((s) => s.sheet.day.compareTo(dDay) >= 0);
      if (later.isEmpty) continue;
      out.add(
        Issue(
          IssueKind.unaccounted,
          rider,
          'Dispatched ${dayLabel(dDay)} with COD ${formatPesos(d.codDue)}, '
          'but not on the rider\'s sheet for ${dayLabel(later.last.sheet.day)}.',
          tracking: d.tracking,
        ),
      );
    }

    return out;
  }

  Map<String, Object?> toJson() => {
    'dispatches': [for (final d in dispatches) d.toJson()],
    'sheets': [for (final s in sheets) s.toJson()],
    'tolerance': tolerance,
  };

  static ShopBook fromJson(Map<String, Object?> j) => ShopBook(
    dispatches: [
      for (final d in (j['dispatches'] as List? ?? const []))
        Dispatch.fromJson((d as Map).cast<String, Object?>()),
    ],
    sheets: [
      for (final s in (j['sheets'] as List? ?? const []))
        ShopSheet.fromJson((s as Map).cast<String, Object?>()),
    ],
    tolerance: (j['tolerance'] as num?)?.toInt() ?? 0,
  );
}
