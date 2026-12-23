import '../../core/utils/date_helpers.dart';

enum MovementType { income, expense }

extension MovementTypeX on MovementType {
  String get dbValue => this == MovementType.income ? 'income' : 'expense';

  String get labelEs => this == MovementType.income ? 'Ingreso' : 'Gasto';

  static MovementType fromDb(String value) =>
      value == 'income' ? MovementType.income : MovementType.expense;
}

/// A single income or expense entry.
///
/// `categoryName` and `clientName` are join-time display fields: they are
/// populated by read queries, never written to the movements table.
class Movement {
  final int? id;
  final MovementType type;
  final double amount;
  final DateTime date;
  final int? serviceId;
  final int? expenseCategoryId;
  final int? clientId;
  final String? employee;
  final String? supplier;
  final String paymentMethod;
  final String? note;
  final DateTime createdAt;

  // Display-only join fields.
  final String? categoryName;
  final String? clientName;

  const Movement({
    this.id,
    required this.type,
    required this.amount,
    required this.date,
    this.serviceId,
    this.expenseCategoryId,
    this.clientId,
    this.employee,
    this.supplier,
    this.paymentMethod = 'efectivo',
    this.note,
    required this.createdAt,
    this.categoryName,
    this.clientName,
  });

  bool get isIncome => type == MovementType.income;

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.dbValue,
        'amount': amount,
        'date': DateHelpers.dateTimeKey(date),
        'service_id': serviceId,
        'expense_category_id': expenseCategoryId,
        'client_id': clientId,
        'employee': employee,
        'supplier': supplier,
        'payment_method': paymentMethod,
        'note': note,
        'created_at': DateHelpers.dateTimeKey(createdAt),
      };

  factory Movement.fromMap(Map<String, Object?> map) => Movement(
        id: map['id'] as int?,
        type: MovementTypeX.fromDb(map['type'] as String),
        amount: (map['amount'] as num).toDouble(),
        date: DateTime.parse(map['date'] as String),
        serviceId: map['service_id'] as int?,
        expenseCategoryId: map['expense_category_id'] as int?,
        clientId: map['client_id'] as int?,
        employee: map['employee'] as String?,
        supplier: map['supplier'] as String?,
        paymentMethod: map['payment_method'] as String? ?? 'efectivo',
        note: map['note'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
        categoryName: map['category_name'] as String?,
        clientName: map['client_name'] as String?,
      );

  Movement copyWith({
    int? id,
    MovementType? type,
    double? amount,
    DateTime? date,
    int? serviceId,
    int? expenseCategoryId,
    int? clientId,
    String? employee,
    String? supplier,
    String? paymentMethod,
    String? note,
    DateTime? createdAt,
    String? categoryName,
    String? clientName,
  }) =>
      Movement(
        id: id ?? this.id,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        date: date ?? this.date,
        serviceId: serviceId ?? this.serviceId,
        expenseCategoryId: expenseCategoryId ?? this.expenseCategoryId,
        clientId: clientId ?? this.clientId,
        employee: employee ?? this.employee,
        supplier: supplier ?? this.supplier,
        paymentMethod: paymentMethod ?? this.paymentMethod,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
        categoryName: categoryName ?? this.categoryName,
        clientName: clientName ?? this.clientName,
      );
}

class Client {
  final int? id;
  final String name;
  final String? phone;
  final String? notes;
  final DateTime createdAt;

  const Client({
    this.id,
    required this.name,
    this.phone,
    this.notes,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'notes': notes,
        'created_at': DateHelpers.dateTimeKey(createdAt),
      };

  factory Client.fromMap(Map<String, Object?> map) => Client(
        id: map['id'] as int?,
        name: map['name'] as String,
        phone: map['phone'] as String?,
        notes: map['notes'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}

enum AppointmentStatus { scheduled, cancelled, completed }

extension AppointmentStatusX on AppointmentStatus {
  String get dbValue => name;

  static AppointmentStatus fromDb(String value) =>
      AppointmentStatus.values.byName(value);
}

/// A scheduled salon appointment (client + date/time + optional note).
///
/// `clientName` is a join-time display field, populated by read queries,
/// never written to the appointments table. `notificationId` is nullable:
/// it starts unset and is populated once the OS notification for this
/// appointment has been scheduled.
class Appointment {
  final int? id;
  final int clientId;
  final DateTime dateTime;
  final String? description;
  final int? notificationId;
  final DateTime createdAt;
  final AppointmentStatus status;

  // Display-only join fields.
  final String? clientName;
  final String? clientPhone;

  const Appointment({
    this.id,
    required this.clientId,
    required this.dateTime,
    this.description,
    this.notificationId,
    required this.createdAt,
    this.status = AppointmentStatus.scheduled,
    this.clientName,
    this.clientPhone,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'client_id': clientId,
        'date_time': DateHelpers.dateTimeKey(dateTime),
        'description': description,
        'notification_id': notificationId,
        'created_at': DateHelpers.dateTimeKey(createdAt),
        'status': status.dbValue,
      };

  factory Appointment.fromMap(Map<String, Object?> map) => Appointment(
        id: map['id'] as int?,
        clientId: map['client_id'] as int,
        dateTime: DateTime.parse(map['date_time'] as String),
        description: map['description'] as String?,
        notificationId: map['notification_id'] as int?,
        createdAt: DateTime.parse(map['created_at'] as String),
        status: AppointmentStatusX.fromDb(map['status'] as String),
        clientName: map['client_name'] as String?,
        clientPhone: map['client_phone'] as String?,
      );

  Appointment copyWith({
    int? id,
    int? clientId,
    DateTime? dateTime,
    String? description,
    int? notificationId,
    DateTime? createdAt,
    AppointmentStatus? status,
    String? clientName,
  }) =>
      Appointment(
        id: id ?? this.id,
        clientId: clientId ?? this.clientId,
        dateTime: dateTime ?? this.dateTime,
        description: description ?? this.description,
        notificationId: notificationId ?? this.notificationId,
        createdAt: createdAt ?? this.createdAt,
        status: status ?? this.status,
        clientName: clientName ?? this.clientName,
        clientPhone: clientPhone,
      );
}

/// `sending` is not final: it was tried and has to be tried again.
enum ReminderStatus { sending, sent, failed, skipped }

/// What happened with the WhatsApp message of an appointment. There is none
/// until it is first tried.
///
/// It belongs to the date the appointment had: moving the appointment leaves
/// this record behind and the new date gets its own reminder.
class WhatsAppReminder {
  final int appointmentId;
  final DateTime dateTime;
  final ReminderStatus status;

  /// Repeated on every attempt, so the client never gets the message twice.
  final String? messageId;
  final int attempts;

  /// Code of the failure (see `WhatsAppError`).
  final String? error;
  final DateTime updatedAt;

  const WhatsAppReminder({
    required this.appointmentId,
    required this.dateTime,
    required this.status,
    this.messageId,
    this.attempts = 0,
    this.error,
    required this.updatedAt,
  });

  Map<String, Object?> toMap() => {
        'appointment_id': appointmentId,
        'date_time': DateHelpers.dateTimeKey(dateTime),
        'status': status.name,
        'message_id': messageId,
        'attempts': attempts,
        'error': error,
        'updated_at': DateHelpers.dateTimeKey(updatedAt),
      };

  factory WhatsAppReminder.fromMap(Map<String, Object?> map) =>
      WhatsAppReminder(
        appointmentId: map['appointment_id'] as int,
        dateTime: DateTime.parse(map['date_time'] as String),
        status: ReminderStatus.values.byName(map['status'] as String),
        messageId: map['message_id'] as String?,
        attempts: map['attempts'] as int,
        error: map['error'] as String?,
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

class ServiceItem {
  final int? id;
  final String name;
  final double price;
  final bool active;

  const ServiceItem({
    this.id,
    required this.name,
    this.price = 0,
    this.active = true,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'price': price,
        'active': active ? 1 : 0,
      };

  factory ServiceItem.fromMap(Map<String, Object?> map) => ServiceItem(
        id: map['id'] as int?,
        name: map['name'] as String,
        price: (map['price'] as num).toDouble(),
        active: (map['active'] as int) == 1,
      );
}

class ExpenseCategory {
  final int? id;
  final String name;
  final bool active;

  const ExpenseCategory({this.id, required this.name, this.active = true});

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'active': active ? 1 : 0,
      };

  factory ExpenseCategory.fromMap(Map<String, Object?> map) =>
      ExpenseCategory(
        id: map['id'] as int?,
        name: map['name'] as String,
        active: (map['active'] as int) == 1,
      );
}

class CashClose {
  final int? id;
  final DateTime date;
  final double totalIncome;
  final double totalExpense;
  final double net;
  final DateTime closedAt;
  final String? note;

  const CashClose({
    this.id,
    required this.date,
    required this.totalIncome,
    required this.totalExpense,
    required this.net,
    required this.closedAt,
    this.note,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'date': DateHelpers.dayKey(date),
        'total_income': totalIncome,
        'total_expense': totalExpense,
        'net': net,
        'closed_at': DateHelpers.dateTimeKey(closedAt),
        'note': note,
      };

  factory CashClose.fromMap(Map<String, Object?> map) => CashClose(
        id: map['id'] as int?,
        date: DateTime.parse(map['date'] as String),
        totalIncome: (map['total_income'] as num).toDouble(),
        totalExpense: (map['total_expense'] as num).toDouble(),
        net: (map['net'] as num).toDouble(),
        closedAt: DateTime.parse(map['closed_at'] as String),
        note: map['note'] as String?,
      );
}

class MonthlyGoal {
  final String month; // yyyy-MM
  final double amount;

  const MonthlyGoal({required this.month, required this.amount});

  Map<String, Object?> toMap() => {'month': month, 'amount': amount};

  factory MonthlyGoal.fromMap(Map<String, Object?> map) => MonthlyGoal(
        month: map['month'] as String,
        amount: (map['amount'] as num).toDouble(),
      );
}

/// Aggregated totals used across dashboard, reports and cash close.
class Totals {
  final double income;
  final double expense;

  const Totals({required this.income, required this.expense});

  double get net => income - expense;

  static const zero = Totals(income: 0, expense: 0);
}

/// One point of the monthly trend chart.
class MonthPoint {
  final String month; // yyyy-MM
  final double income;
  final double expense;

  const MonthPoint({
    required this.month,
    required this.income,
    required this.expense,
  });
}

/// One slice of the "expenses by category" pie.
class CategorySlice {
  final String name;
  final double total;

  const CategorySlice({required this.name, required this.total});
}
