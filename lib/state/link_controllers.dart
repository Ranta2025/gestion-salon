import 'dart:async';

import 'appointments_controller.dart';
import 'catalog_controller.dart';
import 'clients_controller.dart';
import 'dashboard_controller.dart';
import 'movements_controller.dart';
import 'whatsapp_controller.dart';

/// One place that says who reloads when something changes, so a screen that
/// saves data does not have to know which other tabs show it.
///
/// Client and catalog names appear in movements; movements feed the dashboard;
/// the reminders follow the appointments and the phones of the clients.
void linkControllers({
  required DashboardController dashboard,
  required MovementsController movements,
  required ClientsController clients,
  required CatalogController catalogs,
  required AppointmentsController appointments,
  required WhatsAppController whatsApp,
}) {
  movements.revision.addListener(() => unawaited(dashboard.refresh()));
  catalogs.revision.addListener(() => unawaited(movements.refresh()));
  clients.revision.addListener(() {
    unawaited(movements.refresh());
    unawaited(appointments.refresh());
  });
  appointments.addListener(() {
    if (!appointments.loading) unawaited(whatsApp.sync());
  });
}
