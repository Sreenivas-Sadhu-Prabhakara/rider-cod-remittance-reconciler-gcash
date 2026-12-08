import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/money.dart';

/// A peso amount field. The value is read with [parsePesos], never as a
/// double.
class PesoField extends StatelessWidget {
  const PesoField({
    required this.controller,
    required this.label,
    this.onChanged,
    this.autofocus = false,
    this.focusNode,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    focusNode: focusNode,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    decoration: InputDecoration(labelText: label, prefixText: '₱ '),
    onChanged: onChanged,
  );
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<void> copyText(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showSnack(context, done);
}

/// A label over a big number, for the totals that matter.
class Figure extends StatelessWidget {
  const Figure(this.label, this.centavos, {this.color, super.key});

  final String label;
  final int centavos;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.bodyMedium),
        Text(
          formatPesos(centavos),
          style: t.headlineMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}

/// A warning line shown at the top of a screen.
class WarningBanner extends StatelessWidget {
  const WarningBanner(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Theme.of(context).colorScheme.errorContainer,
    padding: const EdgeInsets.all(12),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
    ),
  );
}
