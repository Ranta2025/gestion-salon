import 'package:flutter/material.dart';

import '../../core/utils/reminder_rules.dart';

/// Phone without country code: every number is Cuban, so +53 is fixed.
class CubanPhoneField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool required;
  final bool enabled;

  /// A number saved before that isn't Cuban. It is accepted as long as it is
  /// not changed, so the rest of the record can still be edited.
  final String? legacy;

  const CubanPhoneField({
    super.key,
    required this.controller,
    required this.label,
    this.required = false,
    this.enabled = true,
    this.legacy,
  });

  String? _validate(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return required ? 'Escribí el número' : null;
    if (text == legacy || cubanDigits(text) != null) return null;
    return 'Son 8 números, sin el 53';
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUnfocus,
      validator: _validate,
      decoration: InputDecoration(
        labelText: label,
        prefixText: '+$countryCode ',
      ),
    );
  }
}
