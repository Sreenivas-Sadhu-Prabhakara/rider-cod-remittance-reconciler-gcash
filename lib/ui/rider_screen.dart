import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../domain/otp.dart';
import '../domain/parcel.dart';
import 'common.dart';
import 'deliver_sheet.dart';
import 'end_of_day_screen.dart';
import 'scope.dart';
import 'theme.dart';

/// The rider's day: the bag, the cash in the pocket, and the sheet at the end.
class RiderScreen extends StatelessWidget {
  const RiderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final rider = store.rider;
    if (rider.riderName.isEmpty) return const _NameFirst();

    final today = store.today;
    final shown =
        rider.parcels
            .where(
              (p) =>
                  p.status == ParcelStatus.pending ||
                  dayKey(p.closedAt!) == today,
            )
            .toList()
          ..sort((a, b) {
            if (a.status != b.status) {
              return a.status == ParcelStatus.pending ? -1 : 1;
            }
            return a.tracking.compareTo(b.tracking);
          });
    final sheet = store.sheetForToday();

    return Scaffold(
      appBar: AppBar(
        title: Text(rider.riderName),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'name') {
                final name = await _askName(context, rider.riderName);
                if (name != null) await store.setRiderName(name);
              } else if (v == 'clear') {
                final n = await store.clearFinishedBeforeToday();
                if (context.mounted) {
                  showSnack(context, 'Removed $n finished parcels.');
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'name', child: Text('Change rider name')),
              PopupMenuItem(
                value: 'clear',
                child: Text('Clear finished parcels from before today'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addParcel(context),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Add parcel'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Figure('Cash in your pocket today', sheet.cashCollected),
                  const SizedBox(height: 8),
                  Text(
                    'E-wallet to shop ${formatPesos(sheet.walletTotal)} · '
                    'Delivered ${sheet.count(ParcelStatus.delivered)} · '
                    'Failed ${sheet.count(ParcelStatus.failed)} · '
                    'In bag ${sheet.count(ParcelStatus.pending)}',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const EndOfDayScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.receipt_long),
                    label: const Text('End-of-day remittance sheet'),
                  ),
                ],
              ),
            ),
          ),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No parcels yet. Tap "Add parcel" and scan or type each '
                'waybill as you load the bag.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final p in shown) _ParcelTile(p),
        ],
      ),
    );
  }

  Future<void> _addParcel(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddParcelSheet(),
    );
  }
}

class _ParcelTile extends StatelessWidget {
  const _ParcelTile(this.p);
  final Parcel p;

  @override
  Widget build(BuildContext context) {
    final d = p.delivery;
    final String sub;
    final Color? ink;
    switch (p.status) {
      case ParcelStatus.pending:
        sub = p.codDue == 0 ? 'Prepaid' : 'COD ${formatPesos(p.codDue)}';
        ink = null;
      case ParcelStatus.delivered:
        sub = '${d!.method.label} ${formatPesos(d.collected)}';
        ink = AppTheme.okInk;
      case ParcelStatus.failed:
        sub = 'Failed: ${p.failReason}';
        ink = AppTheme.shortInk;
    }
    return Card(
      child: ListTile(
        minTileHeight: 64,
        title: Text(
          p.recipient.isEmpty ? p.tracking : '${p.tracking} · ${p.recipient}',
        ),
        subtitle: Text(sub, style: TextStyle(color: ink)),
        trailing: p.status == ParcelStatus.pending
            ? const Icon(Icons.chevron_right)
            : const Icon(Icons.undo),
        onTap: () => p.status == ParcelStatus.pending
            ? showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => DeliverSheet(parcel: p),
              )
            : _confirmReopen(context),
      ),
    );
  }

  Future<void> _confirmReopen(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Put ${p.tracking} back in the bag?'),
        content: const Text(
          'Use this only if you marked the wrong parcel. The payment record '
          'for it is removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Back to bag'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await BookScope.read(context).reopen(p.tracking);
    }
  }
}

/// Scanning: a Bluetooth/USB barcode scanner types into the focused field and
/// presses Enter, so the tracking field is focused and submits on Enter.
class _AddParcelSheet extends StatefulWidget {
  const _AddParcelSheet();

  @override
  State<_AddParcelSheet> createState() => _AddParcelSheetState();
}

class _AddParcelSheetState extends State<_AddParcelSheet> {
  final _tracking = TextEditingController();
  final _cod = TextEditingController();
  final _recipient = TextEditingController();
  final _codFocus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _tracking.dispose();
    _cod.dispose();
    _recipient.dispose();
    _codFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cod = _cod.text.trim().isEmpty ? 0 : parsePesos(_cod.text);
    if (cod == null) {
      setState(() => _error = 'COD amount is not a peso amount.');
      return;
    }
    final err = await BookScope.read(context).addParcel(
      tracking: _tracking.text,
      codDue: cod,
      recipient: _recipient.text,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    showSnack(context, 'Added ${normalizeTracking(_tracking.text)}.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      16,
      16,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Add parcel', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        TextField(
          controller: _tracking,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Tracking / waybill no.',
            helperText: 'Scan with a barcode scanner or type it',
          ),
          onSubmitted: (_) => _codFocus.requestFocus(),
        ),
        const SizedBox(height: 12),
        PesoField(
          controller: _cod,
          focusNode: _codFocus,
          label: 'COD amount on the label (blank = prepaid)',
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _recipient,
          decoration: const InputDecoration(labelText: 'Recipient (optional)'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: AppTheme.shortInk)),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Add to bag')),
      ],
    ),
  );
}

class _NameFirst extends StatelessWidget {
  const _NameFirst();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Rider')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Riders: enter your name the way the shop knows you. It goes on '
            'every remittance sheet you send.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final name = await _askName(context, '');
              if (name != null && context.mounted) {
                await BookScope.read(context).setRiderName(name);
              }
            },
            child: const Text('Set rider name'),
          ),
        ],
      ),
    ),
  );
}

Future<String?> _askName(BuildContext context, String current) async {
  final c = TextEditingController(text: current);
  final name = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Rider name'),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  return (name == null || name.trim().isEmpty) ? null : name.trim();
}
