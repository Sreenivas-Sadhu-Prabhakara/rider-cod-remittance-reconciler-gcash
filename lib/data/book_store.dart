import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/book.dart';
import '../domain/otp.dart';
import '../domain/parcel.dart';
import '../domain/remittance.dart';
import '../domain/shop.dart';
import 'book_repository.dart';
import 'photo_capture.dart';

/// Holds the book on screen and writes every change straight to the phone.
/// The rules live in `lib/domain`; this class decides when to save.
class BookStore extends ChangeNotifier {
  BookStore(
    this._repository, {
    required this.takePhoto,
    DateTime Function()? clock,
    Random? random,
  }) : _book = _repository.load(),
       _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure();

  final BookRepository _repository;
  final TakePhoto takePhoto;
  final DateTime Function() _clock;
  final Random _random;

  AppBook _book;
  AppBook get book => _book;
  RiderBook get rider => _book.rider;
  ShopBook get shop => _book.shop;

  DateTime now() => _clock();
  String get today => dayKey(_clock());

  String? get loadError => _repository.loadError;
  bool get isPersistent => _repository.isPersistent;

  String? _saveError;
  String? get saveError => _saveError;

  Future<void> _commit(AppBook next) async {
    _book = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final err = ok ? null : 'This phone would not store the last change.';
    if (err != _saveError) {
      _saveError = err;
      notifyListeners();
    }
  }

  Future<void> _rider(RiderBook r) => _commit(_book.copyWith(rider: r));
  Future<void> _shop(ShopBook s) => _commit(_book.copyWith(shop: s));

  // ---- Rider ----

  Future<void> setRiderName(String name) =>
      _rider(rider.copyWith(riderName: name.trim()));

  /// Adds a parcel to the bag. Returns an error sentence, or null when added.
  Future<String?> addParcel({
    required String tracking,
    required int codDue,
    String recipient = '',
  }) async {
    final t = normalizeTracking(tracking);
    if (t.isEmpty) return 'Scan or type the tracking number.';
    if (rider.parcel(t) != null) return '$t is already in the list.';
    await _rider(
      rider.withParcel(
        Parcel(
          tracking: t,
          recipient: recipient.trim(),
          codDue: codDue,
          addedAt: now(),
        ),
      ),
    );
    return null;
  }

  Future<void> deliver(String tracking, Delivery d) async {
    final p = rider.parcel(tracking);
    if (p == null || p.status != ParcelStatus.pending) return;
    final problems = deliveryProblems(
      codDue: p.codDue,
      method: d.method,
      collected: d.collected,
      walletRef: d.walletRef,
      photoPath: d.photoPath,
    );
    // The sheet is the only door into the record; a delivery the gate refuses
    // never gets through it, whatever the UI did.
    if (problems.isNotEmpty) return;
    await _rider(rider.withParcel(p.delivered(d)));
  }

  Future<void> fail(String tracking, String reason) async {
    final p = rider.parcel(tracking);
    if (p == null || p.status != ParcelStatus.pending) return;
    await _rider(rider.withParcel(p.failed(reason, now())));
  }

  Future<void> reopen(String tracking) async {
    final p = rider.parcel(tracking);
    if (p == null) return;
    await _rider(rider.withParcel(p.reopened()));
  }

  Future<void> removeParcel(String tracking) =>
      _rider(rider.withoutParcel(tracking));

  /// Drops delivered and failed parcels closed before today. Run after the
  /// sheets for those days have reached the shop.
  Future<int> clearFinishedBeforeToday() async {
    final keep = [
      for (final p in rider.parcels)
        if (p.closedAt == null || dayKey(p.closedAt!) == today) p,
    ];
    final removed = rider.parcels.length - keep.length;
    if (removed > 0) await _rider(rider.copyWith(parcels: keep));
    return removed;
  }

  RemittanceSheet sheetForToday() => buildSheet(
    riderName: rider.riderName,
    day: today,
    parcels: rider.parcels,
    now: now(),
  );

  // ---- Shop ----

  /// Records a dispatch and returns it with its fresh delivery code, or an
  /// error sentence.
  Future<(Dispatch?, String?)> dispatch({
    required String tracking,
    required String riderName,
    required int codDue,
    String recipient = '',
  }) async {
    final t = normalizeTracking(tracking);
    if (t.isEmpty) return (null, 'Scan or type the tracking number.');
    if (riderName.trim().isEmpty) return (null, 'Choose the rider.');
    if (shop.dispatchFor(t) != null) {
      return (null, '$t was already dispatched.');
    }
    final d = Dispatch(
      tracking: t,
      rider: riderName.trim(),
      codDue: codDue,
      code: newDeliveryCode(_random),
      at: now(),
      recipient: recipient.trim(),
    );
    await _shop(shop.withDispatch(d));
    return (d, null);
  }

  Future<void> removeDispatch(String tracking) =>
      _shop(shop.withoutDispatch(tracking));

  /// Imports a pasted sheet. Throws [FormatException] with a readable message.
  Future<RemittanceSheet> importSheet(String pasted) async {
    final s = decodeSheet(pasted);
    await _shop(shop.withImported(s));
    return s;
  }

  Future<void> countCash(String sheetId, int centavos) =>
      _shop(shop.withCashCounted(sheetId, centavos));

  Future<void> checkWallet(String sheetId, String tracking, WalletCheck c) =>
      _shop(shop.withWalletCheck(sheetId, tracking, c));

  Future<void> removeSheet(String sheetId) => _shop(shop.withoutSheet(sheetId));

  Future<void> setTolerance(int centavos) =>
      _shop(shop.copyWith(tolerance: centavos));
}
