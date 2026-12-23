import 'dart:math';

import '../core/utils/reminder_rules.dart';
import '../data/models/models.dart';
import '../data/repositories/reminder_repository.dart';
import 'whatsapp_gateway.dart';
import 'whatsapp_preferences.dart';

/// Sends the WhatsApp reminders that are due. It runs in the background (see
/// `whatsapp_worker.dart`) and only one at a time.
class ReminderSender {
  final WhatsAppGateway _gateway;
  final ReminderRepository _reminders;
  final WhatsAppPreferences _preferences;
  final Future<void> Function(WhatsAppError error) _warn;
  final Future<void> Function(Duration) _wait;
  final DateTime Function() _now;

  ReminderSender({
    required WhatsAppGateway gateway,
    required Future<void> Function(WhatsAppError error) warn,
    ReminderRepository? reminders,
    WhatsAppPreferences? preferences,
    Future<void> Function(Duration)? wait,
    DateTime Function()? now,
  })  : _gateway = gateway,
        _warn = warn,
        _reminders = reminders ?? ReminderRepository(),
        _preferences = preferences ?? WhatsAppPreferences(),
        _wait = wait ?? Future.delayed,
        _now = now ?? DateTime.now;

  /// Refusals of the server for one message before giving up on it.
  static const int maxAttempts = 5;

  /// Returns true if something is left to send and it is worth trying again
  /// soon. [keepAlive] connects even with nothing to send: WhatsApp drops the
  /// devices that go a long time without connecting, and phones that could not
  /// read a message ask for it again.
  Future<bool> run({bool keepAlive = false}) async {
    if (await _preferences.phone() == null) {
      await _gateway.scheduleNext(null);
      return false;
    }
    var retry = false;
    final tried = <int>{};
    var time = _now();
    try {
      var due = await _due(time, tried);
      if (due.isNotEmpty || keepAlive) {
        await _gateway.connect();
        await _preferences.setWarned(false);
        do {
          for (final appointment in due) {
            tried.add(appointment.id!);
            retry = !await _send(appointment) || retry;
          }
          // Time for the phones that could not read a message to say so.
          await _wait(const Duration(seconds: 10));
          // Meanwhile others may have become due, and their alarm does nothing
          // while this is running.
          time = _now();
          due = await _due(time, tried);
        } while (due.isNotEmpty);
      }
    } on WhatsAppException catch (e) {
      retry = e.error == WhatsAppError.offline ||
          e.error == WhatsAppError.unexpected;
      if (!retry && !await _preferences.warned()) {
        await _warn(e.error);
        await _preferences.setWarned(true);
      }
    } finally {
      await _gateway.disconnect();
      // Counted from the last look, so nothing falls between the two.
      await _gateway.scheduleNext(await _reminders.nextTime(time));
    }
    return retry;
  }

  Future<List<Appointment>> _due(DateTime time, Set<int> tried) async => [
        for (final appointment in await _reminders.due(time))
          if (cubanDigits(appointment.clientPhone) != null &&
              !tried.contains(appointment.id))
            appointment,
      ];

  /// Returns false if it has to be tried again. Throws when the problem is the
  /// account or the connection, which affects every other message too.
  Future<bool> _send(Appointment appointment) async {
    final previous = (await _reminders.current())[appointment.id];
    final id = previous?.messageId ?? await _gateway.newMessageId();
    final attempts = previous?.attempts ?? 0;

    // The id is stored before sending: if the app dies halfway, the next
    // attempt repeats it and the client doesn't get the message twice.
    final claimed = await _reminders.claim(
      appointment,
      messageId: id,
      attempts: attempts,
      now: _now(),
    );
    // It changed since it was read: the next run looks at it again.
    if (!claimed) return false;
    try {
      await _gateway.send(
        phone: '$countryCode${cubanDigits(appointment.clientPhone)}',
        text: ReminderTemplate.render(
          await _preferences.template(),
          name: appointment.clientName ?? '',
          dateTime: appointment.dateTime,
        ),
        id: id,
      );
    } on WhatsAppException catch (e) {
      switch (e.error) {
        case WhatsAppError.noWhatsapp:
          await _settle(id, ReminderStatus.failed, attempts, e.error);
          return true;
        case WhatsAppError.rejected:
          final failed = attempts + 1 >= maxAttempts;
          await _settle(
            id,
            failed ? ReminderStatus.failed : ReminderStatus.sending,
            attempts + 1,
            e.error,
          );
          return failed;
        default:
          rethrow;
      }
    }
    await _settle(id, ReminderStatus.sent, attempts);
    // Not all at once, like a person would.
    await _wait(Duration(milliseconds: 3000 + Random().nextInt(4000)));
    return true;
  }

  /// Insists, because the app may be writing at that moment and forgetting
  /// that a message went out would send it again.
  Future<void> _settle(
    String id,
    ReminderStatus status,
    int attempts, [
    WhatsAppError? error,
  ]) async {
    for (var left = 5;; left--) {
      try {
        return await _reminders.settle(
          id,
          status,
          attempts: attempts,
          error: error?.name,
          now: _now(),
        );
      } catch (_) {
        if (left == 0) rethrow;
        await _wait(const Duration(seconds: 1));
      }
    }
  }
}
