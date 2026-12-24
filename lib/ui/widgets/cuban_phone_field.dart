import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/reminder_rules.dart';
import '../../services/contact_picker.dart';

/// Phone without country code: every number is Cuban, so +53 is fixed.
class CubanPhoneField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool enabled;

  /// A number saved before that isn't Cuban. It is accepted as long as it is
  /// not changed, so the rest of the record can still be edited.
  final String? legacy;

  /// Offers the contacts of the phone below the field, and is called with the
  /// name of the chosen one.
  final ValueChanged<String>? onContact;

  const CubanPhoneField({
    super.key,
    required this.controller,
    required this.label,
    this.enabled = true,
    this.legacy,
    this.onContact,
  });

  @override
  State<CubanPhoneField> createState() => _CubanPhoneFieldState();
}

class _CubanPhoneFieldState extends State<CubanPhoneField> {
  final _field = GlobalKey<FormFieldState<String>>();
  bool _picking = false;
  bool _failed = false;

  String? _validate(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Escribí el número';
    if (text == widget.legacy || cubanDigits(text) != null) return null;
    return 'Son 8 números, sin el 53';
  }

  Future<void> _pick() async {
    if (_picking) return;
    _picking = true;
    PickedContact? contact;
    var failed = false;
    try {
      contact = await ContactPicker.pick();
    } on PlatformException {
      failed = true;
    }
    _picking = false;
    if (!mounted) return;
    setState(() => _failed = failed);
    if (contact == null) return;
    // A foreign number stays in the field, with the reason it isn't valid.
    widget.controller.text = cubanDigits(contact.phone) ?? contact.phone;
    _field.currentState?.validate();
    widget.onContact!(contact.name);
  }

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      key: _field,
      controller: widget.controller,
      enabled: widget.enabled,
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUnfocus,
      validator: _validate,
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: const Icon(Icons.phone_outlined),
        prefixText: '+$countryCode ',
      ),
    );
    if (widget.onContact == null || !ContactPicker.supported) return field;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.contacts_outlined, size: 20),
            label: const Text('Elegir de mis contactos'),
            onPressed: _pick,
          ),
        ),
        if (_failed)
          Text(
            'No se pudieron abrir los contactos. Escribí el número.',
            style: TextStyle(fontSize: 13, color: context.colors.expenseDeep),
          ),
      ],
    );
  }
}
