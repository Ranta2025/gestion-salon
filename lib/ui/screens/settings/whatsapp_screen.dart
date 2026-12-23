import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/reminder_rules.dart';
import '../../../state/whatsapp_controller.dart';
import '../../widgets/cuban_phone_field.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/ios_card.dart';
import '../../widgets/section_title.dart';

/// The WhatsApp account the reminders go out from, and what they say.
class WhatsAppScreen extends StatelessWidget {
  const WhatsAppScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WhatsAppController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Recordatorios por WhatsApp')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            'Dos días antes de cada cita, a la misma hora, el cliente recibe '
            'un mensaje. Si en ese momento no hay conexión, sale en cuanto '
            'vuelva.',
            style: TextStyle(color: context.colors.textSecondary),
          ),
          const SizedBox(height: 20),
          const SectionTitle('Número del salón'),
          const SizedBox(height: 8),
          if (controller.code != null)
            _CodeCard(code: controller.code!)
          else if (controller.linked)
            const _LinkedCard()
          else
            const _LinkCard(),
          const SizedBox(height: 20),
          const SectionTitle('Mensaje'),
          const SizedBox(height: 8),
          const _TemplateCard(),
        ],
      ),
    );
  }
}

class _LinkCard extends StatefulWidget {
  const _LinkCard();

  @override
  State<_LinkCard> createState() => _LinkCardState();
}

class _LinkCardState extends State<_LinkCard> {
  final _formKey = GlobalKey<FormState>();
  late final _phone = TextEditingController(
    text: context.read<WhatsAppController>().phone ?? '',
  );

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  void _link() {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    context.read<WhatsAppController>().link(cubanDigits(_phone.text)!);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WhatsAppController>();
    final error = controller.error ??
        (controller.dropped
            ? 'WhatsApp desvinculó este número y los recordatorios no están '
                'saliendo. Volvé a vincularlo.'
            : null);
    return IosCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              Text(error, style: TextStyle(color: context.colors.expenseDeep)),
              const SizedBox(height: 12),
            ],
            CubanPhoneField(
              controller: _phone,
              label: 'Número de WhatsApp',
              required: true,
              enabled: !controller.busy,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.link),
              label: Text(
                controller.busy ? 'Pidiendo el código…' : 'Vincular WhatsApp',
              ),
              onPressed: controller.busy ? null : _link,
            ),
            const SizedBox(height: 12),
            Text(
              'La app se suma como un dispositivo más, igual que WhatsApp Web. '
              'WhatsApp no ofrece esto de forma oficial y podría restringir '
              'el número: si podés, usá uno que no sea el personal.',
              style: TextStyle(
                fontSize: 13,
                color: context.colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  final String code;

  const _CodeCard({required this.code});

  static const List<String> _steps = [
    'Abrí WhatsApp en el teléfono de ese número.',
    'Entrá a Dispositivos vinculados y tocá Vincular un dispositivo.',
    'Elegí Vincular con número de teléfono y escribí el código.',
  ];

  @override
  Widget build(BuildContext context) {
    return IosCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: context.colors.accent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                code,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                  color: context.colors.accentDeep,
                ),
              ),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.copy_outlined, size: 18),
            label: const Text('Copiar'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) showMessage(context, 'Código copiado');
            },
          ),
          for (final (index, step) in _steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${index + 1}.',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: context.colors.accentDeep,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(step)),
                ],
              ),
            ),
          const SizedBox(height: 4),
          const LinearProgressIndicator(semanticsLabel: 'Esperando el código'),
          const SizedBox(height: 8),
          Text(
            'El código dura unos dos minutos. Al terminar, esperá unos '
            'segundos a que se complete.',
            style: TextStyle(
              fontSize: 13,
              color: context.colors.textSecondary,
            ),
          ),
          TextButton(
            onPressed: context.read<WhatsAppController>().cancelLinking,
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }
}

class _LinkedCard extends StatelessWidget {
  const _LinkedCard();

  Future<void> _unlink(BuildContext context) async {
    final controller = context.read<WhatsAppController>();
    final confirmed = await confirmDialog(
      context,
      title: 'Desvincular WhatsApp',
      message: 'Los recordatorios dejan de salir hasta que vuelvas a '
          'vincular un número.',
      confirmLabel: 'Desvincular',
    );
    if (!confirmed) return;
    final done = await controller.unlink();
    if (!done && context.mounted) {
      showMessage(context, 'No se pudo desvincular. Intentá de nuevo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<WhatsAppController>();
    return IosCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: context.colors.incomeDeep),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '+$countryCode ${controller.phone ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Vinculado',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: controller.busy ? null : () => _unlink(context),
            child: Text(controller.busy ? 'Esperá…' : 'Desvincular'),
          ),
        ],
      ),
    );
  }
}

class _TemplateCard extends StatefulWidget {
  const _TemplateCard();

  @override
  State<_TemplateCard> createState() => _TemplateCardState();
}

class _TemplateCardState extends State<_TemplateCard> {
  late final _text = TextEditingController(
    text: context.read<WhatsAppController>().template,
  )..addListener(() => setState(() {}));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Where the cursor is, or at the end if the field was never touched.
  void _insert(String field) {
    final selection = _text.selection;
    final text = _text.text;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    _text.value = TextEditingValue(
      text: text.replaceRange(start, end, field),
      selection: TextSelection.collapsed(offset: start + field.length),
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    await context.read<WhatsAppController>().setTemplate(_text.text);
    if (mounted) showMessage(context, 'Mensaje guardado');
  }

  @override
  Widget build(BuildContext context) {
    final saved = context.watch<WhatsAppController>().template;
    final text = _text.text.trim();
    final now = DateTime.now();
    return IosCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 8,
            maxLength: 600,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Texto del recordatorio',
              alignLabelWithHint: true,
              errorText: text.isEmpty ? 'Escribí el mensaje' : null,
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(key: field, value: label)
                  in ReminderTemplate.fields.entries)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text(label),
                  onPressed: () => _insert(field),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Así lo recibe el cliente',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.colors.accent,
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
            ),
            child: Text(
              ReminderTemplate.render(
                text,
                name: 'María',
                dateTime:
                    DateTime(now.year, now.month, now.day + reminderDays, 9),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: text.isEmpty || text == saved ? null : _save,
            child: const Text('Guardar mensaje'),
          ),
          if (text != ReminderTemplate.initial)
            TextButton(
              onPressed: () => _text.text = ReminderTemplate.initial,
              child: const Text('Volver al mensaje original'),
            ),
        ],
      ),
    );
  }
}
