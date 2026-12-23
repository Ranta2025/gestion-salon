import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../data/db/app_database.dart';
import '../../data/models/models.dart';
import '../../data/repositories/appointment_repository.dart';
import '../../data/repositories/movement_repository.dart';
import '../../data/repositories/reminder_repository.dart';
import '../../core/utils/date_helpers.dart';
import '../../services/notification_service.dart';

class AppointmentsController extends ChangeNotifier {
  final AppointmentRepository _repository;
  final NotificationService _notificationService;
  final MovementRepository _movementRepository;
  final ReminderRepository _reminderRepository;

  AppointmentsController({
    AppointmentRepository? repository,
    NotificationService? notificationService,
    MovementRepository? movementRepository,
    ReminderRepository? reminderRepository,
  })  : _repository = repository ?? AppointmentRepository(),
        _notificationService = notificationService ?? NotificationService(),
        _movementRepository = movementRepository ?? MovementRepository(),
        _reminderRepository = reminderRepository ?? ReminderRepository();

  static const int pageSize = 50;

  /// Appointments still to be attended, the oldest first: an overdue one stays
  /// on top until it is charged or cancelled.
  List<Appointment> pending = const [];

  /// Finished ones (completed or cancelled), newest first, page by page.
  List<Appointment> history = const [];
  bool hasMoreHistory = false;
  bool loading = true;

  bool _loadingMore = false;
  int _request = 0;

  /// Scheduled appointments that have not started yet, the next one first.
  List<Appointment> get upcoming {
    final now = DateTime.now();
    return pending.where((a) => !a.dateTime.isBefore(now)).toList();
  }

  Future<void> refresh() async {
    final request = ++_request;
    final limit = max(history.length, pageSize);
    loading = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repository.pending(),
        _repository.finished(limit: limit),
      ]);
      if (request != _request) return;
      pending = results[0];
      history = results[1];
      hasMoreHistory = history.length == limit;
    } finally {
      if (request == _request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreHistory() async {
    if (!hasMoreHistory || loading || _loadingMore) return;
    _loadingMore = true;
    final request = _request;
    try {
      final page =
          await _repository.finished(limit: pageSize, offset: history.length);
      if (request != _request) return;
      history = [...history, ...page];
      hasMoreHistory = page.length == pageSize;
      notifyListeners();
    } finally {
      _loadingMore = false;
    }
  }

  /// After restoring a backup the reminders of the previous data no longer
  /// apply and the restored appointments have none on this phone yet. Best
  /// effort, as everywhere else in this file: the data is restored anyway.
  Future<void> rebuildReminders() async {
    try {
      await _notificationService.cancelAllReminders();
    } catch (_) {
      // The old reminders may still fire.
    }
    await _reminderRepository.skipOverdue(DateTime.now());
    for (final appointment in await _repository.upcoming()) {
      try {
        final notificationId =
            await _notificationService.scheduleAppointmentReminder(
          appointmentId: appointment.id!,
          appointmentAt: appointment.dateTime,
          clientName: appointment.clientName ?? 'tu cliente',
          description: appointment.description,
        );
        if (notificationId != null) {
          await _repository.update(
            appointment.copyWith(notificationId: notificationId),
          );
        }
      } catch (_) {
        // No reminder for this one; the next may still get theirs.
      }
    }
    await refresh();
  }

  Future<int> add(Appointment appointment, {required String clientName}) async {
    final id = await _repository.insert(appointment);
    await _skipLateReminder(id);

    // Notification scheduling may fail (permissions denied, platform channel
    // issues, etc. — see NotificationService/main.dart for the same failure
    // mode). The appointment is already persisted at this point, so a
    // scheduling failure must not propagate: losing the reminder is an
    // acceptable degradation, losing the appointment or leaving in-memory
    // state stale relative to the database is not.
    try {
      final notificationId =
          await _notificationService.scheduleAppointmentReminder(
        appointmentId: id,
        appointmentAt: appointment.dateTime,
        clientName: clientName,
        description: appointment.description,
      );
      if (notificationId != null) {
        await _repository.update(
          appointment.copyWith(id: id, notificationId: notificationId),
        );
      }
    } catch (_) {
      // No reminder will fire for this appointment, but it stays saved.
    }

    await refresh();
    return id;
  }

  /// Persists an edited [appointment] (client/date-time/description changed
  /// by the user; `id` is non-null since this always edits an existing
  /// appointment). Status is never touched here — that's `cancel`/`complete`'s
  /// job.
  ///
  /// If `dateTime` or the client changed relative to the previously stored
  /// appointment (the reminder text names the client), any live reminder is cancelled (best-effort, same as elsewhere in this
  /// file) and a new one is scheduled for the new `dateTime` (also
  /// best-effort, same as [add]) — the resulting `notificationId` (possibly
  /// `null`, if `shouldSchedule` rejects the new time) is what gets
  /// persisted. Otherwise the existing `notificationId` is left untouched.
  Future<void> update(
    Appointment appointment, {
    required String clientName,
  }) async {
    final id = appointment.id!;
    final previous = await _repository.byId(id);
    if (previous == null) return;

    var notificationId = previous.notificationId;
    final reminderChanged = appointment.clientId != previous.clientId ||
        DateHelpers.dateTimeKey(appointment.dateTime) !=
            DateHelpers.dateTimeKey(previous.dateTime);

    if (reminderChanged) {
      if (previous.notificationId != null) {
        try {
          await _notificationService.cancelReminder(previous.notificationId!);
        } catch (_) {
          // No live reminder will be cancelled, but the edit proceeds.
        }
      }
      try {
        notificationId = await _notificationService.scheduleAppointmentReminder(
          appointmentId: id,
          appointmentAt: appointment.dateTime,
          clientName: clientName,
          description: appointment.description,
        );
      } catch (_) {
        // No reminder will fire for the new time, but the edit proceeds.
        notificationId = null;
      }
    }

    await _repository.update(
      Appointment(
        id: id,
        clientId: appointment.clientId,
        dateTime: appointment.dateTime,
        description: appointment.description,
        notificationId: notificationId,
        createdAt: previous.createdAt,
        status: previous.status,
        // `clientName` is a display-only join field (never persisted —
        // see Appointment.toMap), but keep it accurate in this in-memory
        // object anyway: the caller's `clientName` param is the fresh,
        // possibly-changed value, unlike `appointment.clientName`, which
        // the form never sets and would otherwise silently read null.
        clientName: clientName,
      ),
    );
    if (reminderChanged) await _skipLateReminder(id);
    await refresh();
  }

  /// An appointment made for less than two days ahead is already late for its
  /// WhatsApp reminder. Best effort: at worst the client gets it anyway.
  Future<void> _skipLateReminder(int id) async {
    try {
      await _reminderRepository.skipOverdue(DateTime.now(), id: id);
    } catch (_) {
      // The appointment is saved, which is what matters here.
    }
  }

  Future<void> delete(int id) async {
    final appointment = await _repository.byId(id);
    if (appointment?.notificationId != null) {
      try {
        await _notificationService.cancelReminder(appointment!.notificationId!);
      } catch (_) {
        // No live reminder will be cancelled, but the deletion proceeds.
      }
    }
    await _repository.delete(id);
    await refresh();
  }

  Future<void> cancel(int id) => _setStatus(id, AppointmentStatus.cancelled);

  /// Marks appointment [id] as completed and records the real business
  /// event behind it: the client was charged [amountCharged] for it. The
  /// `Movement` insert and the appointment's status update run inside one
  /// database transaction — either both commit or neither does. Without
  /// that, a failure between the two writes (transient DB error, app kill)
  /// could leave a `Movement` inserted while the appointment stays
  /// `scheduled`; the UI's retry-on-failure path would then insert a
  /// *second* `Movement` for the same charge once the retry succeeded,
  /// silently double-counting income. Unlike the notification-scheduling
  /// failures elsewhere in this file, this write is NOT best-effort — if
  /// the transaction throws, it propagates and the appointment is left
  /// `scheduled` with no `Movement` recorded at all, so a retry is always
  /// safe.
  Future<void> complete(int id, {required double amountCharged}) async {
    final appointment = await _repository.byId(id);
    if (appointment == null) return;
    // Already charged (or cancelled) from another tap: never charge it twice.
    if (appointment.status != AppointmentStatus.scheduled) return;

    // Best-effort, same as elsewhere in this file: a notification-cancel
    // failure must not block completing the appointment, and it doesn't
    // need to be atomic with the DB writes below.
    if (appointment.notificationId != null) {
      try {
        await _notificationService.cancelReminder(appointment.notificationId!);
      } catch (_) {
        // No live reminder will be cancelled, but completion proceeds.
      }
    }

    final noteBuffer = StringBuffer(
      'Cita – ${appointment.clientName ?? 'cliente'}',
    );
    final description = appointment.description;
    if (description != null && description.isNotEmpty) {
      noteBuffer.write(' ($description)');
    }

    final db = await AppDatabase.database;
    await db.transaction((txn) async {
      // Checked again here: two calls at once both pass the check above.
      final current = await _repository.byId(id, executor: txn);
      if (current?.status != AppointmentStatus.scheduled) return;
      await _movementRepository.insert(
        Movement(
          type: MovementType.income,
          amount: amountCharged,
          date: appointment.dateTime,
          clientId: appointment.clientId,
          note: noteBuffer.toString(),
          createdAt: DateTime.now(),
        ),
        executor: txn,
      );
      await _repository.update(
        Appointment(
          id: appointment.id,
          clientId: appointment.clientId,
          dateTime: appointment.dateTime,
          description: appointment.description,
          notificationId: null,
          createdAt: appointment.createdAt,
          status: AppointmentStatus.completed,
          clientName: appointment.clientName,
        ),
        executor: txn,
      );
    });

    await refresh();
  }

  /// Persists [status] for the appointment [id]. A `scheduled` appointment
  /// leaving that status no longer needs its reminder (it was either
  /// cancelled, or it already happened), so any live reminder is cancelled
  /// first — best-effort, same as [add]'s scheduling: a notification-cancel
  /// failure (already fired, plugin issue, etc.) must not block the status
  /// change. `notificationId` is then cleared: `Appointment.copyWith` uses a
  /// naive `value ?? this.value` pattern for its nullable fields, which
  /// cannot distinguish "not passed" from "explicitly cleared to null", so
  /// clearing it requires building the updated appointment via the
  /// constructor directly instead of through copyWith.
  Future<void> _setStatus(int id, AppointmentStatus status) async {
    final appointment = await _repository.byId(id);
    if (appointment == null) return;

    if (appointment.notificationId != null) {
      try {
        await _notificationService.cancelReminder(appointment.notificationId!);
      } catch (_) {
        // No live reminder will be cancelled, but the status change proceeds.
      }
    }

    await _repository.update(
      Appointment(
        id: appointment.id,
        clientId: appointment.clientId,
        dateTime: appointment.dateTime,
        description: appointment.description,
        notificationId: null,
        createdAt: appointment.createdAt,
        status: status,
        clientName: appointment.clientName,
      ),
    );
    await refresh();
  }
}
