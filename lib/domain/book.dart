/// Everything this phone keeps: the rider's bag and the shop's ledger.
///
/// A phone usually plays one role — a rider's phone, or the shop's — but a
/// one-person shop that also delivers uses both on the same phone, so both
/// live in one document.
library;

import 'parcel.dart';
import 'shop.dart';

class RiderBook {
  const RiderBook({this.riderName = '', this.parcels = const []});

  static const RiderBook empty = RiderBook();

  final String riderName;
  final List<Parcel> parcels;

  Parcel? parcel(String tracking) {
    final t = normalizeTracking(tracking);
    for (final p in parcels) {
      if (p.tracking == t) return p;
    }
    return null;
  }

  RiderBook copyWith({String? riderName, List<Parcel>? parcels}) => RiderBook(
    riderName: riderName ?? this.riderName,
    parcels: parcels ?? this.parcels,
  );

  /// Adds or replaces the parcel with the same tracking no.
  RiderBook withParcel(Parcel p) => copyWith(
    parcels: [
      for (final x in parcels)
        if (x.tracking != p.tracking) x,
      p,
    ],
  );

  RiderBook withoutParcel(String tracking) => copyWith(
    parcels: [
      for (final x in parcels)
        if (x.tracking != tracking) x,
    ],
  );

  Map<String, Object?> toJson() => {
    'riderName': riderName,
    'parcels': [for (final p in parcels) p.toJson()],
  };

  static RiderBook fromJson(Map<String, Object?> j) => RiderBook(
    riderName: j['riderName'] as String? ?? '',
    parcels: [
      for (final p in (j['parcels'] as List? ?? const []))
        Parcel.fromJson((p as Map).cast<String, Object?>()),
    ],
  );
}

class AppBook {
  const AppBook({this.rider = RiderBook.empty, this.shop = ShopBook.empty});

  static const AppBook empty = AppBook();

  final RiderBook rider;
  final ShopBook shop;

  AppBook copyWith({RiderBook? rider, ShopBook? shop}) =>
      AppBook(rider: rider ?? this.rider, shop: shop ?? this.shop);

  Map<String, Object?> toJson() => {
    'v': 1,
    'rider': rider.toJson(),
    'shop': shop.toJson(),
  };

  /// Reads a stored book. Throws [FormatException] on anything malformed, so
  /// the caller can decide what to do rather than open half a book.
  static AppBook fromJson(Object? json) {
    try {
      final j = (json as Map).cast<String, Object?>();
      return AppBook(
        rider: RiderBook.fromJson(
          ((j['rider'] as Map?) ?? const {}).cast<String, Object?>(),
        ),
        shop: ShopBook.fromJson(
          ((j['shop'] as Map?) ?? const {}).cast<String, Object?>(),
        ),
      );
    } on FormatException {
      rethrow;
    } on Object catch (e) {
      throw FormatException('Stored book is malformed: $e');
    }
  }
}
