import 'package:flutter/material.dart';

/// Full-screen form: scrolling fields with the save button always in reach,
/// also above the keyboard.
class FormScaffold extends StatelessWidget {
  final String title;
  final GlobalKey<FormState> formKey;
  final String saveLabel;
  final bool saving;
  final VoidCallback onSave;
  final List<Widget> children;

  const FormScaffold({
    super.key,
    required this.title,
    required this.formKey,
    required this.saveLabel,
    required this.saving,
    required this.onSave,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                // Not a lazy list: a field scrolled out of sight must still
                // take part in the validation.
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton(
                  onPressed: saving ? null : onSave,
                  child: Text(saving ? 'Guardando…' : saveLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
