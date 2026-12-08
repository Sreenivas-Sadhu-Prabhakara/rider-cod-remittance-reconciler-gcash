import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../domain/otp.dart';
import '../domain/remittance.dart';
import '../domain/shop.dart';
import 'common.dart';
import 'scope.dart';
import 'theme.dart';

/// One rider, as the shop sees them: what they owe, each day's sheet to count
/// and check, and every parcel that needs a person to look.
class RiderDetailScreen extends StatelessWidget {
  const RiderDetailScreen({required this.rider, super.key});

  final String rider;

  @override
  Widget build(BuildContext context) {
    final shop = BookScope.of(context).shop;
    final s = shop.summaryFor(rider);
    final issues = shop.issuesFor(rider);
    final sheets = shop.sheetsFor(rider).toList();
    final dispatched = shop.dispatches
        .where((d) => riderKey(d.rider) == riderKey(rider))
        .toList();
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(rider)),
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
                    'Owes the shop',
                    s.owed,
                    color: s.alert ? AppTheme.shortInk : null,
                  ),
                  const SizedBox(height: 8),
                  Text('Cash reported ${formatPesos(s.cashCollected)}'),
                  Text('Cash counted in ${formatPesos(s.cashReceived)}'),
                  Text('Cash on hand ${formatPesos(s.cashOnHand)}'),
                  if (s.countedShortfall != 0)
                    Text(
                      s.countedShortfall > 0
                          ? 'Short on counted days ${formatPesos(s.countedShortfall)}'
                          : 'Over on counted days ${formatPesos(-s.countedShortfall)}',
                      style: TextStyle(
                        color: s.countedShortfall > shop.tolerance
                            ? AppTheme.shortInk
                            : null,
                      ),
                    ),
                  Text(
                    'E-wallet: confirmed ${formatPesos(s.walletConfirmed)} · '
                    'to check ${formatPesos(s.walletPending)} · '
                    'not found ${formatPesos(s.walletNotFound)}',
                  ),
                ],
              ),
            ),
          ),
          if (issues.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Needs a look (${issues.length})', style: t.titleMedium),
            for (final i in issues)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.error_outline,
                  color: AppTheme.shortInk,
                ),
                title: Text(
                  i.tracking.isEmpty
                      ? i.kind.label
                      : '${i.kind.label} · ${i.tracking}',
                ),
                subtitle: Text(i.detail),
              ),
          ],
          const SizedBox(height: 16),
          Text('Sheets', style: t.titleMedium),
          if (sheets.isEmpty) const Text('No sheet imported yet.'),
          for (final sh in sheets) _SheetCard(sh),
          const SizedBox(height: 16),
          Text('Dispatched (${dispatched.length})', style: t.titleMedium),
          for (final d in dispatched)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${d.tracking}${d.recipient.isEmpty ? '' : ' · ${d.recipient}'}',
              ),
              subtitle: Text(
                '${dayLabel(dayKey(d.at))} · COD ${formatPesos(d.codDue)} · '
                'code ${d.code}',
              ),
              trailing: IconButton(
                tooltip: 'Remove dispatch',
                icon: const Icon(Icons.delete_outline),
                onPressed: () =>
                    BookScope.read(context).removeDispatch(d.tracking),
              ),
            ),
        ],
      ),
    );
  }
}

class _SheetCard extends StatelessWidget {
  const _SheetCard(this.s);
  final ShopSheet s;

  @override
  Widget build(BuildContext context) {
    final sheet = s.sheet;
    final wallets = sheet.delivered.where((l) => l.method.isWallet).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              dayLabel(sheet.day),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'Cash to collect ${formatPesos(sheet.cashCollected)} · '
              '${s.isCounted ? 'counted ${formatPesos(s.cashReceived!)}' : 'not counted yet'}',
            ),
            if (s.isCounted && s.shortfall != 0)
              Text(
                s.shortfall > 0
                    ? '${formatPesos(s.shortfall)} short'
                    : '${formatPesos(-s.shortfall)} over',
                style: TextStyle(
                  color: s.shortfall > 0 ? AppTheme.shortInk : AppTheme.okInk,
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _count(context),
              child: Text(s.isCounted ? 'Recount cash' : 'Count cash received'),
            ),
            for (final l in wallets)
              _WalletRow(sheetId: sheet.id, line: l, s: s),
          ],
        ),
      ),
    );
  }

  Future<void> _count(BuildContext context) async {
    final c = TextEditingController(
      text: centavosToInput(s.cashReceived ?? s.sheet.cashCollected),
    );
    final v = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Cash counted from the rider'),
        content: PesoField(controller: c, label: 'Amount', autofocus: true),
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
      await BookScope.read(context).countCash(s.sheet.id, v);
    }
  }
}

/// One e-wallet payment for the shop to find in its own GCash / Maya / bank
/// history and mark.
class _WalletRow extends StatelessWidget {
  const _WalletRow({
    required this.sheetId,
    required this.line,
    required this.s,
  });

  final String sheetId;
  final SheetLine line;
  final ShopSheet s;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${line.tracking}: ${line.method.label} ${formatPesos(line.collected)}'
          ' ref ${line.walletRef}',
        ),
        SegmentedButton<WalletCheck>(
          segments: const [
            ButtonSegment(value: WalletCheck.pending, label: Text('To check')),
            ButtonSegment(value: WalletCheck.confirmed, label: Text('Found')),
            ButtonSegment(
              value: WalletCheck.notFound,
              label: Text('Not found'),
            ),
          ],
          selected: {s.checkFor(line.tracking)},
          showSelectedIcon: false,
          onSelectionChanged: (v) => BookScope.read(
            context,
          ).checkWallet(sheetId, line.tracking, v.first),
        ),
      ],
    ),
  );
}
