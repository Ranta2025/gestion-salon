import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/utils/reminder_rules.dart';
import '../data/models/models.dart';
import '../data/repositories/reminder_repository.dart';
import '../services/whatsapp_gateway.dart';
import '../services/whatsapp_preferences.dart';

/// What the screens say about the reminder of an appointment.
enum ReminderState {
  /// WhatsApp isn't linked and nothing was ever sent: nothing to say.
  none,
  scheduled,
  queued,
  sent,
  skipped,
  noPhone,
  noWhatsApp,
  failed,
}

/// The linked WhatsApp account, the template and the state of the reminders.
/// The sending itself is in `ReminderSender`, in the background.
class WhatsAppController extends ChangeNotifier {
  final WhatsAppGateway _gateway;
  final WhatsAppPreferences _preferences;
  final ReminderRepository _repository;

  WhatsAppController(
    this._gateway, {
    WhatsAppPreferences? preferences,
    ReminderRepository? repository,
  })  : _preferences = preferences ?? WhatsAppPreferences(),
        _repository = repository ?? ReminderRepository() {
    // Only to show it: what is left already has its next attempt scheduled, and
    // asking for another one now would skip that wait, over and over.
    _gateway.onChanged(() => unawaited(refresh(send: false)));
  }

  /// Only Android lets an app wake up on its own to send.
  bool get supported => defaultTargetPlatform == TargetPlatform.android;

  String template = ReminderTemplate.initial;

  /// The 8 digits of the account the user linked, even if WhatsApp dropped it.
  String? phone;

  /// Whether that account can still send.
  bool linked = false;
  bool get dropped => phone != null && !linked;

  /// The code to type in WhatsApp while linking.
  String? code;
  bool busy = false;
  String? error;

  Map<int, WhatsAppReminder> _reminders = const {};

  /// Reads everything and sends what is overdue. For the start of the app and
  /// every time it comes back to the screen.
  Future<void> refresh({bool send = true}) async {
    if (!supported) return;
    template = await _preferences.template();
    try {
      final account = await _gateway.linkedPhone();
      if (account != null && await _preferences.phone() == null && !busy) {
        // It was linked, but the app died before writing it down.
        await _repository.skipOverdue(DateTime.now());
        await _preferences.setPhone(cubanDigits(account) ?? account);
      }
      linked = account != null;
    } on WhatsAppException {
      linked = false;
    }
    phone = await _preferences.phone();
    await sync(send: send);
  }

  /// Brings the alarm and the state of each reminder up to date with the
  /// appointments, and unless [send] is false sends what is overdue.
  Future<void> sync({bool send = true}) async {
    if (!supported) return;
    final now = DateTime.now();
    _reminders = await _repository.current();
    if (phone != null) {
      await _gateway.scheduleNext(await _repository.nextTime(now));
      final due = await _repository.due(now);
      if (send &&
          linked &&
          due.any((a) => cubanDigits(a.clientPhone) != null)) {
        await _gateway.sendNow();
      }
    }
    notifyListeners();
  }

  /// Asks for the [code] and waits until it is typed in WhatsApp.
  Future<void> link(String digits) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      code = await _gateway.requestCode('$countryCode$digits');
      notifyListeners();
      await _gateway.waitLinked();
      // Reminders whose time passed before the first link are not sent now;
      // the ones waiting since WhatsApp dropped the account are. Before writing
      // the number, because from then on they can go out at any moment.
      if (await _preferences.phone() == null) {
        await _repository.skipOverdue(DateTime.now());
      }
      await _preferences.setPhone(digits);
    } on WhatsAppException catch (e) {
      if (!_cancelled) error = _linkError(e.error);
    } finally {
      _cancelled = false;
      code = null;
      busy = false;
      await refresh();
    }
  }

  bool _cancelled = false;

  Future<void> cancelLinking() async {
    _cancelled = true;
    await _gateway.cancelLinking();
  }

  String _linkError(WhatsAppError error) => switch (error) {
        WhatsAppError.offline =>
          'No hay conexión con WhatsApp. Probá de nuevo cuando tengas internet.',
        WhatsAppError.notLinked =>
          'El código venció sin usarse. Pedí uno nuevo.',
        WhatsAppError.outdated =>
          'WhatsApp ya no acepta esta versión de la app. Buscá una '
              'actualización en Ajustes.',
        WhatsAppError.banned =>
          'WhatsApp restringió este número. Abrí WhatsApp para ver qué pasó.',
        _ => 'WhatsApp no aceptó el pedido. Revisá el número y esperá unos '
            'minutos antes de probar de nuevo.',
      };

  /// Returns false if it could not be done.
  Future<bool> unlink() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await _gateway.unlink();
      await _preferences.setPhone(null);
      await _gateway.scheduleNext(null);
      return true;
    } on WhatsAppException {
      return false;
    } finally {
      busy = false;
      await refresh();
    }
  }

  Future<void> setTemplate(String value) async {
    await _preferences.setTemplate(value.trim());
    template = value.trim();
    notifyListeners();
  }

  /// Opens the chat of the client with the reminder written. Returns false
  /// without WhatsApp on this phone.
  Future<bool> openChat(Appointment appointment) => _gateway.openChat(
        phone: '$countryCode${cubanDigits(appointment.clientPhone)}',
        text: ReminderTemplate.render(
          template,
          name: appointment.clientName ?? '',
          dateTime: appointment.dateTime,
        ),
      );

  ReminderState stateOf(Appointment appointment) {
    final record = _reminders[appointment.id];
    if (record != null && record.dateTime == appointment.dateTime) {
      switch (record.status) {
        case ReminderStatus.sent:
          return ReminderState.sent;
        case ReminderStatus.skipped:
          return phone == null ? ReminderState.none : ReminderState.skipped;
        case ReminderStatus.failed:
          return record.error == WhatsAppError.noWhatsapp.name
              ? ReminderState.noWhatsApp
              : ReminderState.failed;
        case ReminderStatus.sending:
          break;
      }
    }
    if (phone == null) return ReminderState.none;
    if (cubanDigits(appointment.clientPhone) == null) {
      return ReminderState.noPhone;
    }
    return reminderTimeFor(appointment.dateTime).isAfter(DateTime.now())
        ? ReminderState.scheduled
        : ReminderState.queued;
  }
}
