# COD Remit — rider COD remittance reconciler (cash, GCash, Maya, QR Ph)

Philippine last-mile delivery runs on cash on delivery. Riders come back with a mix of cash
and e-wallet payments, and the shop loses track of who remitted what. This Flutter app gives
the rider an end-of-day remittance sheet and gives the shop a dashboard of **cash on hand
per rider** with a **shortfall alert**. Offline, on-device, no account.

Explainer site: **https://sreenivas-sadhu-prabhakara.github.io/rider-cod-remittance-reconciler-gcash/** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/), open-source tools
for micro and small businesses in India and the Philippines.

## What it does

**Rider tab** (the rider's phone)
- Add each parcel at loading: tracking/waybill no. (typed, or from a keyboard-style barcode
  scanner), COD amount on the label, recipient.
- At the door, record the payment: **Cash, GCash, Maya or Other QR Ph**, amount received,
  the wallet **reference number** from the customer's receipt screen, the **delivery code**
  the customer reads out, an optional **invoice / OR no.**, and a **proof-of-delivery photo**.
  Save stays disabled until the photo is taken, an amount is entered (non-zero for a COD
  parcel) and a wallet payment has a reference.
- Or mark the parcel failed, with a reason.
- **End-of-day remittance sheet**: cash to hand over, e-wallet totals per wallet, and every
  delivered, failed and still-in-the-bag parcel. One tap copies it as readable text plus a
  `CODREMIT1:…` code, to send to the shop through any chat app.

**Shop tab** (the shop's phone)
- **Dispatch** a parcel to a rider with its COD amount. The app makes a six-digit delivery
  code for the customer and a ready message for the shop to send them. The rider never sees
  the code.
- **Import** a rider's sheet by pasting their message.
- Per rider: **cash on hand** (reported − counted, all days), signed **shortfall** on counted
  days, e-wallet payments confirmed / still to check / not found, and what the rider **owes**
  (cash on hand + wallet payments not found). An **alert** fires when the counted shortfall is
  over the shop's tolerance (default ₱0) or any wallet payment is marked not found.
- **Count cash** per sheet, and mark each GCash / Maya / QR Ph reference *found* or *not found*
  after looking in the shop's own transaction history.
- **Needs a look** list per rider: wrong or missing delivery code, collected less than the
  dispatched COD, the same wallet reference on two parcels (any rider), no proof photo,
  parcel never dispatched by the shop, dispatched to another rider, dispatched but left off
  the rider's sheet, and parcels still with the rider.

## Who it's for

Small delivery fleets, hyperlocal couriers and reseller shops in Metro Manila and Cebu that
send their own riders out with COD parcels and settle up at the end of the day.

## The named rules it implements

| Rule | What the app does about it |
| --- | --- |
| BSP Circular No. 649 (2009), guidelines on e-money issuance — GCash and Maya are e-money wallets | A wallet payment is the shop's money in the shop's wallet, not cash in the rider's pocket: it is never counted in cash on hand, and the rider must record its transaction reference so the shop can find it. A payment the shop cannot find becomes the rider's to make good. |
| BSP Circular No. 1055 (2019), national QR code standard (QR Ph) | An "Other QR Ph" method for payments made by scanning from a bank or other wallet app, reconciled exactly like GCash and Maya. |
| Republic Act No. 11976 (Ease of Paying Taxes Act) — the invoice replaced the official receipt as the primary sales document | An optional "Invoice / OR no." field on each delivery, carried onto the sheet, so the shop can tie a COD collection to its own sales document. Captured only; never generated. |

Wallet reference formats differ between GCash, Maya and QR Ph banks, so the reference check is
deliberately loose (6–32 letters or digits after removing spaces and dashes). Check current
rules with your accountant for anything tax-related.

## Install and run

Flutter 3.44 or newer with Dart 3.12.

```sh
flutter pub get
flutter run                 # on a connected phone or emulator

flutter test                # domain rules + widget flows
flutter analyze

flutter build apk --release # Android
flutter build ios --release # iOS, on a Mac with Xcode
```

### How the code is laid out

```
lib/domain/   pure Dart, no Flutter imports (a test enforces it)
  money.dart       centavos as int; parse/format ₱
  parcel.dart      parcel, delivery, pay methods, the save gate at the door
  otp.dart         delivery codes, day keys
  remittance.dart  build the end-of-day sheet; text form; CODREMIT1 code with FNV-1a check
  shop.dart        dispatches, imported sheets, cash on hand, shortfall, issues
  book.dart        the one JSON document per phone
lib/data/     shared_preferences storage, camera photo, the ChangeNotifier store
lib/ui/       rider and shop screens
test/         unit tests per rule + widget tests of both flows
docs/         the explainer site (GitHub Pages)
```

Money is integer **centavos** everywhere — never floating point.

### Dependencies

| Package | Why |
| --- | --- |
| `shared_preferences` | Keeps the book (one JSON document) on the phone. |
| `image_picker` | Opens the camera for the proof-of-delivery photo. |
| `path_provider` | Copies the photo out of the cache folder into the app's own folder so it is not cleared. |

No HTTP, analytics, state-management or barcode package. The Android app requests no internet
permission (a test checks the manifest).

## Scope and accuracy — what it does NOT do

- **Not connected to GCash, Maya, any bank, courier or BIR system.** It does not verify any
  payment; the shop marks each reference found / not found from its own history.
- **Sends nothing.** The shop sends the delivery code to the customer itself (the app writes
  the message); the rider sends the sheet through their own chat app.
- **No camera barcode scanning.** Waybills come in by typing or from a Bluetooth/USB
  barcode scanner acting as a keyboard. A camera scanner would add a large native dependency;
  left out deliberately.
- **One payment method per delivery.** A split cash + GCash payment cannot be recorded as two
  parts; record the main method and the shop will see any under-collection.
- **Photos stay on the rider's phone.** The shop's copy of the sheet only says whether a photo
  was taken.
- **The sheet code is checksummed, not signed.** It catches a code damaged in transit. Someone
  who knows the format could edit a sheet; what stops an invented delivery is the delivery
  code, which only the shop and the customer know. Parcels the shop did not dispatch have no
  code and are flagged as such.
- **Cash-on-hand cap, rider expenses (fuel, parking), delivery fees and rider commission are
  not modelled.** The sheet is COD collections only.
- **No cloud backup or multi-device sync.** Each phone keeps its own book; if a phone is lost,
  its book goes with it.
- **Not an accounting or tax tool.** It issues no invoices or receipts and computes no VAT or
  withholding.
- English-only interface; peso (PHP) only.

MIT licensed.
