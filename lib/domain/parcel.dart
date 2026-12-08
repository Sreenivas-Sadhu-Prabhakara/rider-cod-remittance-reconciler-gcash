/// A parcel in the rider's bag, and what happened at the door.
library;

/// How the customer paid at the door.
///
/// GCash and Maya are named because they are what riders are handed most;
/// anything else scanned through a QR Ph code (a bank app, another wallet) is
/// [qrph]. All three non-cash methods land in the shop's account, not the
/// rider's pocket, so they are reconciled differently from cash.
enum PayMethod {
  cash('cash', 'Cash'),
  gcash('gcash', 'GCash'),
  maya('maya', 'Maya'),
  qrph('qrph', 'Other QR Ph');

  const PayMethod(this.code, this.label);

  final String code;
  final String label;

  bool get isWallet => this != cash;

  static PayMethod fromCode(String? code) =>
      values.firstWhere((m) => m.code == code, orElse: () => cash);
}

enum ParcelStatus {
  /// Still with the rider.
  pending('pending'),

  /// Handed over and paid for.
  delivered('delivered'),

  /// Attempted and not delivered: comes back to the shop, with no money.
  failed('failed');

  const ParcelStatus(this.code);
  final String code;

  static ParcelStatus fromCode(String? code) =>
      values.firstWhere((s) => s.code == code, orElse: () => pending);
}

/// Waybill / tracking numbers are compared without case or spaces, because
/// one rider types `jt 1234` and the label says `JT1234`.
String normalizeTracking(String raw) =>
    raw.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');

/// What happened at the door when the parcel was handed over.
class Delivery {
  const Delivery({
    required this.at,
    required this.method,
    required this.collected,
    this.walletRef = '',
    this.invoiceNo = '',
    this.otpGiven = '',
    this.photoPath = '',
  });

  final DateTime at;
  final PayMethod method;

  /// Centavos actually received, in [method].
  final int collected;

  /// Reference number from the payer's GCash / Maya / QR Ph receipt screen.
  final String walletRef;

  /// The shop's BIR invoice or official-receipt number for this sale, if the
  /// shop issues one per parcel. Captured, never generated.
  final String invoiceNo;

  /// The delivery code the customer read out at the door.
  final String otpGiven;

  /// Proof-of-delivery photo, a file on this phone.
  final String photoPath;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'method': method.code,
    'collected': collected,
    'walletRef': walletRef,
    'invoiceNo': invoiceNo,
    'otpGiven': otpGiven,
    'photoPath': photoPath,
  };

  static Delivery fromJson(Map<String, Object?> j) => Delivery(
    at: DateTime.parse(j['at'] as String),
    method: PayMethod.fromCode(j['method'] as String?),
    collected: (j['collected'] as num?)?.toInt() ?? 0,
    walletRef: j['walletRef'] as String? ?? '',
    invoiceNo: j['invoiceNo'] as String? ?? '',
    otpGiven: j['otpGiven'] as String? ?? '',
    photoPath: j['photoPath'] as String? ?? '',
  );
}

class Parcel {
  const Parcel({
    required this.tracking,
    required this.codDue,
    required this.addedAt,
    this.recipient = '',
    this.status = ParcelStatus.pending,
    this.delivery,
    this.failReason = '',
    this.failedAt,
  });

  final String tracking;
  final String recipient;

  /// Centavos the label says to collect. Zero for a prepaid parcel.
  final int codDue;
  final DateTime addedAt;
  final ParcelStatus status;
  final Delivery? delivery;
  final String failReason;
  final DateTime? failedAt;

  /// When the parcel stopped being pending, if it has.
  DateTime? get closedAt => delivery?.at ?? failedAt;

  Parcel delivered(Delivery d) => Parcel(
    tracking: tracking,
    recipient: recipient,
    codDue: codDue,
    addedAt: addedAt,
    status: ParcelStatus.delivered,
    delivery: d,
  );

  Parcel failed(String reason, DateTime at) => Parcel(
    tracking: tracking,
    recipient: recipient,
    codDue: codDue,
    addedAt: addedAt,
    status: ParcelStatus.failed,
    failReason: reason.trim(),
    failedAt: at,
  );

  /// Back to the bag, e.g. after marking the wrong parcel.
  Parcel reopened() => Parcel(
    tracking: tracking,
    recipient: recipient,
    codDue: codDue,
    addedAt: addedAt,
  );

  Map<String, Object?> toJson() => {
    'tracking': tracking,
    'recipient': recipient,
    'codDue': codDue,
    'addedAt': addedAt.toIso8601String(),
    'status': status.code,
    if (delivery != null) 'delivery': delivery!.toJson(),
    'failReason': failReason,
    if (failedAt != null) 'failedAt': failedAt!.toIso8601String(),
  };

  static Parcel fromJson(Map<String, Object?> j) => Parcel(
    tracking: j['tracking'] as String,
    recipient: j['recipient'] as String? ?? '',
    codDue: (j['codDue'] as num?)?.toInt() ?? 0,
    addedAt: DateTime.parse(j['addedAt'] as String),
    status: ParcelStatus.fromCode(j['status'] as String?),
    delivery: j['delivery'] == null
        ? null
        : Delivery.fromJson((j['delivery'] as Map).cast<String, Object?>()),
    failReason: j['failReason'] as String? ?? '',
    failedAt: j['failedAt'] == null
        ? null
        : DateTime.parse(j['failedAt'] as String),
  );
}

/// Why a delivery may not be saved yet; empty means it may.
///
/// These are the rules at the door: a photo is the proof the parcel left the
/// rider's hands, a wallet payment needs the reference the shop will look for
/// in its own GCash / Maya history, and a COD parcel cannot be "delivered" for
/// nothing. A code from the customer is not required here — a parcel the shop
/// never dispatched has none — but the shop flags every parcel without a
/// matching code when it reconciles.
List<String> deliveryProblems({
  required int codDue,
  required PayMethod method,
  required int? collected,
  required String walletRef,
  required String photoPath,
}) {
  final out = <String>[];
  if (collected == null) {
    out.add('Enter the amount received.');
  } else if (codDue > 0 && collected == 0) {
    out.add('This is a COD parcel: enter what the customer paid.');
  }
  if (method.isWallet && collected != null && collected > 0) {
    if (!isPlausibleWalletRef(walletRef)) {
      out.add('Enter the reference number from the ${method.label} receipt.');
    }
  }
  if (photoPath.trim().isEmpty) out.add('Take the proof-of-delivery photo.');
  return out;
}

/// Whether [ref] looks like a transaction reference at all.
///
/// shortcut: deliberately loose (6–32 letters or digits) — GCash, Maya and
/// QR Ph banks each print their own format, and a wrong format check here
/// would block real payments; tighten per wallet only once confirmed.
bool isPlausibleWalletRef(String ref) =>
    RegExp(r'^[A-Za-z0-9]{6,32}$').hasMatch(normalizeWalletRef(ref));

/// References are compared without spaces or dashes and in upper case.
String normalizeWalletRef(String ref) =>
    ref.toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');
