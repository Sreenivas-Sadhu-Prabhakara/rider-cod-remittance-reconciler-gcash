import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/money.dart';
import '../domain/shop.dart';
import 'common.dart';
import 'rider_detail_screen.dart';
import 'scope.dart';
import 'theme.dart';

/// The shop's dashboard: who is holding how much of the shop's money.
class ShopScreen extends StatelessWidget {
  const ShopScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final shop = BookScope.of(context).shop;
    final all = shop.summaries;
    final owed = all.fold(0, (s, r) => s + r.owed);
    final alerts = all.where((r) => r.alert).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop'),
        actions: [
          IconButton(
            tooltip: 'Shortfall tolerance',
            icon: const Icon(Icons.tune),
            onPressed: () => _tolerance(context, shop.tolerance),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Figure(
                    'Owed by riders',
                    owed,
                    color: alerts > 0 ? AppTheme.shortInk : null,
                  ),
                  if (alerts > 0)
                    Text(
                      '$alerts rider${alerts == 1 ? '' : 's'} with a '
                      'shortfall alert',
                      style: const TextStyle(color: AppTheme.shortInk),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _dispatch(context),
                  icon: const Icon(Icons.local_shipping),
                  label: const Text('Dispatch'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _import(context),
                  icon: const Icon(Icons.content_paste),
                  label: const Text('Import sheet'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (all.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Dispatch parcels to riders here, then import each rider\'s '
                'end-of-day sheet to see who is holding what.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final r in all) _RiderTile(r),
        ],
      ),
    );
  }

  Future<void> _tolerance(BuildContext context, int current) async {
    final c = TextEditingController(text: centavosToInput(current));
    final v = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Shortfall tolerance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'A counted shortfall up to this amount does not raise an alert '
              '(e.g. loose change). Your own policy.',
            ),
            const SizedBox(height: 12),
            PesoField(controller: c, label: 'Tolerance', autofocus: true),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, parsePesos(c.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (v != null && context.mounted) {
      await BookScope.read(context).setTolerance(v);
    }
  }

  Future<void> _import(BuildContext context) async {
    final c = TextEditingController();
    final store = BookScope.read(context);
    final text = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Import a rider\'s sheet'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Paste the whole message the rider sent.'),
            const SizedBox(height: 8),
            TextField(controller: c, maxLines: 5, minLines: 3),
            TextButton.icon(
              onPressed: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                c.text = data?.text ?? '';
              },
              icon: const Icon(Icons.content_paste),
              label: const Text('Paste from clipboard'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    try {
      final s = await store.importSheet(text);
      if (context.mounted) {
        showSnack(
          context,
          'Imported ${s.riderName}, ${s.day}: cash '
          '${formatPesos(s.cashCollected)} to collect.',
        );
      }
    } on FormatException catch (e) {
      if (context.mounted) showSnack(context, e.message);
    }
  }

  Future<void> _dispatch(BuildContext context) async {
    final store = BookScope.read(context);
    final d = await showModalBottomSheet<Dispatch>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DispatchSheet(riders: store.shop.riders),
    );
    if (d == null || !context.mounted) return;
    final msg =
        'Your parcel ${d.tracking} is out for delivery with ${d.rider}. '
        '${d.codDue == 0 ? 'It is prepaid.' : 'Cash on delivery: ${formatPesos(d.codDue)} (cash, GCash, Maya or QR Ph).'} '
        'Give the rider this code only after you receive the parcel: ${d.code}';
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Code for ${d.tracking}: ${d.code}'),
        content: Text(
          'Send this to the customer yourself (SMS or chat). The rider does '
          'not see it.\n\n$msg',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Done'),
          ),
          FilledButton(
            onPressed: () {
              copyText(c, msg, 'Message copied.');
              Navigator.pop(c);
            },
            child: const Text('Copy message'),
          ),
        ],
      ),
    );
  }
}

class _RiderTile extends StatelessWidget {
  const _RiderTile(this.r);
  final RiderSummary r;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      minTileHeight: 72,
      leading: r.alert
          ? const Icon(Icons.warning_amber, color: AppTheme.shortInk)
          : const Icon(Icons.person),
      title: Text(r.rider),
      subtitle: Text(
        'Cash on hand ${formatPesos(r.cashOnHand)}'
        '${r.walletPending > 0 ? ' · wallet to check ${formatPesos(r.walletPending)}' : ''}'
        '${r.sheetsToCount > 0 ? ' · ${r.sheetsToCount} to count' : ''}',
      ),
      trailing: Text(
        formatPesos(r.owed),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: r.alert ? AppTheme.shortInk : null,
        ),
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RiderDetailScreen(rider: r.rider),
        ),
      ),
    ),
  );
}

class _DispatchSheet extends StatefulWidget {
  const _DispatchSheet({required this.riders});
  final List<String> riders;

  @override
  State<_DispatchSheet> createState() => _DispatchSheetState();
}

class _DispatchSheetState extends State<_DispatchSheet> {
  final _rider = TextEditingController();
  final _tracking = TextEditingController();
  final _cod = TextEditingController();
  final _recipient = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [_rider, _tracking, _cod, _recipient]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final cod = _cod.text.trim().isEmpty ? 0 : parsePesos(_cod.text);
    if (cod == null) {
      setState(() => _error = 'COD amount is not a peso amount.');
      return;
    }
    final (d, err) = await BookScope.read(context).dispatch(
      tracking: _tracking.text,
      riderName: _rider.text,
      codDue: cod,
      recipient: _recipient.text,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.pop(context, d);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      16,
      16,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Dispatch a parcel',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rider,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Rider'),
          ),
          if (widget.riders.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [
                for (final r in widget.riders)
                  ActionChip(label: Text(r), onPressed: () => _rider.text = r),
              ],
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _tracking,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Tracking / waybill no.',
              helperText: 'Scan with a barcode scanner or type it',
            ),
          ),
          const SizedBox(height: 12),
          PesoField(controller: _cod, label: 'COD amount (blank = prepaid)'),
          const SizedBox(height: 12),
          TextField(
            controller: _recipient,
            decoration: const InputDecoration(
              labelText: 'Recipient (optional)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppTheme.shortInk)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _save,
            child: const Text('Dispatch and make code'),
          ),
        ],
      ),
    ),
  );
}
