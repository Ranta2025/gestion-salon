import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/formatters.dart';

/// Money input. While typing it shows how the amount was understood, so
/// `1.500` can never be recorded as one and a half without anyone noticing.
class AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool autofocus;

  /// Bigger text, for screens where the amount is the main field.
  final bool prominent;

  /// An empty field is valid when the amount is optional.
  final bool optional;
  final VoidCallback? onSubmitted;

  const AmountField({
    super.key,
    required this.controller,
    required this.label,
    this.autofocus = false,
    this.prominent = false,
    this.optional = false,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final amount = Formatters.parseAmount(controller.text);
        return TextFormField(
          controller: controller,
          autofocus: autofocus,
          // So the error goes away as soon as the amount is corrected.
          autovalidateMode: AutovalidateMode.onUserInteraction,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: prominent
              ? const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                )
              : null,
          decoration: InputDecoration(
            labelText: label,
            helperText: amount == null ? null : Formatters.money(amount),
            prefixIcon: const Icon(Icons.payments_outlined),
          ),
          validator: (text) {
            if (optional && (text ?? '').trim().isEmpty) return null;
            final value = Formatters.parseAmount(text ?? '');
            return value == null || value <= 0
                ? 'Ingresá un monto mayor a cero'
                : null;
          },
          onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
        );
      },
    );
  }
}
