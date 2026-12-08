import 'package:flutter/material.dart';

import '../domain/remittance.dart';
import 'common.dart';
import 'scope.dart';

/// Today's sheet, built from the bag, ready to hand to the shop: readable text
/// on top, and a code the shop's phone imports, in one copy.
class EndOfDayScreen extends StatelessWidget {
  const EndOfDayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sheet = BookScope.of(context).sheetForToday();
    final text = sheetText(sheet);
    final message = '$text\n\n${encodeSheet(sheet)}';
    return Scaffold(
      appBar: AppBar(title: const Text('Remittance sheet')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Figure('Cash to hand over', sheet.cashCollected),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                text,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => copyText(
              context,
              message,
              'Copied. Paste it into your chat with the shop.',
            ),
            icon: const Icon(Icons.copy),
            label: const Text('Copy sheet for the shop'),
          ),
          const SizedBox(height: 8),
          const Text(
            'The copy ends with a CODREMIT1 code. The shop pastes the whole '
            'message into its Shop tab to check it. Copy again after any '
            'later delivery today; the shop keeps only the newest copy.',
          ),
        ],
      ),
    );
  }
}
