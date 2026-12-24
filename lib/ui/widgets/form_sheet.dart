import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Opens a [FormSheet], or another sheet with fields.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: builder,
    );

/// Short form in a bottom sheet: the counterpart of `FormScaffold` for a few
/// fields. The save button stays in reach, also above the keyboard.
class FormSheet extends StatelessWidget {
  final String title;
  final GlobalKey<FormState>? formKey;
  final String saveLabel;
  final String savingLabel;
  final IconData? saveIcon;
  final bool saving;
  final VoidCallback onSave;

  /// Why it could not be saved. Shown here because a snack bar would stay
  /// hidden behind the sheet.
  final String? error;
  final List<Widget> children;

  const FormSheet({
    super.key,
    required this.title,
    required this.onSave,
    required this.children,
    this.formKey,
    this.saveLabel = 'Guardar',
    this.savingLabel = 'Guardando…',
    this.saveIcon,
    this.saving = false,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    // As wide as the button, to center the title.
                    const SizedBox(width: 48),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(
                    error!,
                    style: TextStyle(color: context.colors.expenseDeep),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  icon: saveIcon == null ? null : Icon(saveIcon),
                  label: Text(saving ? savingLabel : saveLabel),
                  onPressed: saving ? null : onSave,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
