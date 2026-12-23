import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../data/db/app_database.dart';
import 'notification_service.dart';
import 'reminder_sender.dart';
import 'whatsapp_gateway.dart';

/// Started by ReminderWorker.kt without any screen, in its own isolate.
@pragma('vm:entry-point')
Future<void> whatsappWorker() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  const channel = MethodChannel('gestion_salon/whatsapp_worker');
  // If anything unexpected fails it is tried again later.
  var retry = true;
  try {
    AppDatabase.useOwnConnection();
    await initializeDateFormatting('es');
    final keepAlive = await channel.invokeMethod<bool>('keepAlive') ?? false;
    retry = await ReminderSender(
      gateway: PlatformWhatsApp(),
      warn: NotificationService().showWhatsAppProblem,
    ).run(keepAlive: keepAlive);
  } finally {
    try {
      await AppDatabase.close();
    } finally {
      await channel.invokeMethod<void>('finished', {'retry': retry});
    }
  }
}
