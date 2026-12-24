import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import 'amount_field.dart';
import 'form_sheet.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Asks before something that cannot be undone. true only when confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.colors.expenseDeep,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Asks for one amount greater than zero. null when cancelled.
Future<double?> showAmountSheet(
  BuildContext context, {
  required String title,
  required String label,
  String saveLabel = 'Guardar',
  double? initial,
}) =>
    showFormSheet<double>(
      context,
      builder: (_) => _AmountSheet(
        title: title,
        label: label,
        saveLabel: saveLabel,
        initial: initial,
      ),
    );

class _AmountSheet extends StatefulWidget {
  final String title;
  final String label;
  final String saveLabel;
  final double? initial;

  const _AmountSheet({
    required this.title,
    required this.label,
    required this.saveLabel,
    this.initial,
  });

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.initial == null ? '' : Formatters.amountInput(widget.initial!),
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, Formatters.parseAmount(_amount.text));
  }

  @override
  Widget build(BuildContext context) {
    return FormSheet(
      title: widget.title,
      formKey: _formKey,
      saveLabel: widget.saveLabel,
      onSave: _submit,
      children: [
        AmountField(
          controller: _amount,
          label: widget.label,
          autofocus: true,
          prominent: true,
          onSubmitted: _submit,
        ),
      ],
    );
  }
}
