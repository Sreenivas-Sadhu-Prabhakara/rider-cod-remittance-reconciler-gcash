import 'package:cod_remit/domain/parcel.dart';

final DateTime morning = DateTime(2026, 12, 8, 8);

Parcel parcel(String tracking, int codPesos, {String recipient = ''}) => Parcel(
  tracking: tracking,
  recipient: recipient,
  codDue: codPesos * 100,
  addedAt: morning,
);

Parcel deliveredCash(String t, int pesos, {int hour = 10, String otp = ''}) =>
    parcel(t, pesos).delivered(
      Delivery(
        at: DateTime(2026, 12, 8, hour),
        method: PayMethod.cash,
        collected: pesos * 100,
        otpGiven: otp,
        photoPath: '/p/$t.jpg',
      ),
    );

Parcel deliveredWallet(
  String t,
  int pesos,
  PayMethod m,
  String ref, {
  int hour = 11,
  String otp = '',
}) => parcel(t, pesos).delivered(
  Delivery(
    at: DateTime(2026, 12, 8, hour),
    method: m,
    collected: pesos * 100,
    walletRef: ref,
    otpGiven: otp,
    photoPath: '/p/$t.jpg',
  ),
);
