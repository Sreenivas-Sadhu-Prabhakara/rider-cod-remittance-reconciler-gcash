import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../domain/parcel.dart';
import 'common.dart';
import 'scope.dart';
import 'theme.dart';

/// At the door: how the customer paid, the code they read out, the photo.
/// Save stays disabled until [deliveryProblems] has nothing left to say.
class DeliverSheet extends StatefulWidget {
  const DeliverSheet({required this.parcel, super.key});

  final Parcel parcel;

  @override
  State<DeliverSheet> createState() => _DeliverSheetState();
}

class _DeliverSheetState extends State<DeliverSheet> {
  PayMethod _method = PayMethod.cash;
  late final TextEditingController _amount = TextEditingController(
    text: centavosToInput(widget.parcel.codDue),
  );
  final _ref = TextEditingController();
  final _invoice = TextEditingController();
  final _code = TextEditingController();
  String _photo = '';
  bool _failing = false;
  final _reason = TextEditingController();

  @override
  void dispose() {
    for (final c in [_amount, _ref, _invoice, _code, _reason]) {
      c.dispose();
    }
    super.dispose();
  }

  int? get _collected => parsePesos(_amount.text);

  List<String> get _problems => deliveryProblems(
    codDue: widget.parcel.codDue,
    method: _method,
    collected: _collected,
    walletRef: _ref.text,
    photoPath: _photo,
  );

  Future<void> _takePhoto() async {
    final store = BookScope.read(context);
    try {
      final path = await store.takePhoto(widget.parcel.tracking);
      if (path != null && mounted) setState(() => _photo = path);
    } on Exception catch (e) {
      if (mounted) showSnack(context, 'Camera failed: $e');
    }
  }

  Future<void> _save() async {
    final store = BookScope.read(context);
    await store.deliver(
      widget.parcel.tracking,
      Delivery(
        at: store.now(),
        method: _method,
        collected: _collected!,
        walletRef: _method.isWallet ? normalizeWalletRef(_ref.text) : '',
        invoiceNo: _invoice.text.trim(),
        otpGiven: _code.text.trim(),
        photoPath: _photo,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _fail() async {
    if (_reason.text.trim().isEmpty) return;
    await BookScope.read(context).fail(widget.parcel.tracking, _reason.text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.parcel;
    final problems = _problems;
    final collected = _collected;
    final under = collected != null && collected < p.codDue;
    return Padding(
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
              '${p.tracking}${p.recipient.isEmpty ? '' : ' · ${p.recipient}'}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(p.codDue == 0 ? 'Prepaid' : 'COD ${formatPesos(p.codDue)}'),
            const SizedBox(height: 12),
            if (_failing) ..._failFields() else ..._deliverFields(under),
            if (!_failing) ...[
              for (final msg in problems)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    msg,
                    style: const TextStyle(color: AppTheme.shortInk),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: problems.isEmpty ? _save : null,
                child: const Text('Save delivery'),
              ),
              TextButton(
                onPressed: () => setState(() => _failing = true),
                child: const Text('Could not deliver'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _deliverFields(bool under) => [
    SegmentedButton<PayMethod>(
      segments: [
        for (final m in PayMethod.values)
          ButtonSegment(value: m, label: Text(m.label)),
      ],
      selected: {_method},
      showSelectedIcon: false,
      onSelectionChanged: (s) => setState(() => _method = s.first),
    ),
    const SizedBox(height: 12),
    PesoField(
      controller: _amount,
      label: 'Amount received',
      onChanged: (_) => setState(() {}),
    ),
    if (under)
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text(
          'Less than the COD on the label. The shop will see the difference.',
        ),
      ),
    if (_method.isWallet) ...[
      const SizedBox(height: 12),
      TextField(
        controller: _ref,
        decoration: InputDecoration(
          labelText: '${_method.label} reference no.',
          helperText: 'From the payment receipt on the customer\'s phone',
        ),
        onChanged: (_) => setState(() {}),
      ),
    ],
    const SizedBox(height: 12),
    TextField(
      controller: _code,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(
        labelText: 'Delivery code from the customer',
        helperText: 'The code the shop sent them; ask for it at handover',
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _invoice,
      decoration: const InputDecoration(
        labelText: 'Invoice / OR no. (if the shop issues one)',
      ),
    ),
    const SizedBox(height: 12),
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _takePhoto,
            icon: const Icon(Icons.photo_camera),
            label: Text(_photo.isEmpty ? 'Take proof photo' : 'Retake photo'),
          ),
        ),
        if (_photo.isNotEmpty && File(_photo).existsSync()) ...[
          const SizedBox(width: 12),
          Image.file(File(_photo), width: 64, height: 64, fit: BoxFit.cover),
        ],
      ],
    ),
  ];

  List<Widget> _failFields() => [
    TextField(
      controller: _reason,
      autofocus: true,
      decoration: const InputDecoration(
        labelText: 'Why not delivered?',
        helperText: 'e.g. not home, refused, wrong address',
      ),
      onChanged: (_) => setState(() {}),
    ),
    const SizedBox(height: 12),
    FilledButton(
      onPressed: _reason.text.trim().isEmpty ? null : _fail,
      child: const Text('Mark as failed'),
    ),
    TextButton(
      onPressed: () => setState(() => _failing = false),
      child: const Text('Back'),
    ),
  ];
}
