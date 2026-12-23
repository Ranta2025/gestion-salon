import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/repositories/catalog_repository.dart';
import 'data/repositories/client_repository.dart';
import 'data/repositories/finance_repository.dart';
import 'data/repositories/movement_repository.dart';
import 'state/appointments_controller.dart';
import 'state/catalog_controller.dart';
import 'state/clients_controller.dart';
import 'state/dashboard_controller.dart';
import 'state/movements_controller.dart';
import 'state/settings_controller.dart';
import 'state/update_controller.dart';
import 'state/whatsapp_controller.dart';
import 'ui/screens/splash/splash_gate.dart';

/// App composition root: repositories (plain) + controllers (notifier).
/// Controllers are created and kicked off in main() before runApp, so
/// their first notifyListeners happens with zero listeners attached.
class GestionSalonApp extends StatelessWidget {
  final SettingsController settings;
  final DashboardController dashboard;
  final MovementsController movements;
  final ClientsController clients;
  final CatalogController catalogs;
  final AppointmentsController appointments;
  final UpdateController updates;
  final WhatsAppController whatsApp;

  const GestionSalonApp({
    super.key,
    required this.settings,
    required this.dashboard,
    required this.movements,
    required this.clients,
    required this.catalogs,
    required this.appointments,
    required this.updates,
    required this.whatsApp,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider(create: (_) => MovementRepository()),
        Provider(create: (_) => ClientRepository()),
        Provider(create: (_) => CatalogRepository()),
        Provider(create: (_) => FinanceRepository()),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: dashboard),
        ChangeNotifierProvider.value(value: movements),
        ChangeNotifierProvider.value(value: clients),
        ChangeNotifierProvider.value(value: catalogs),
        ChangeNotifierProvider.value(value: appointments),
        ChangeNotifierProvider.value(value: updates),
        ChangeNotifierProvider.value(value: whatsApp),
      ],
      // Listens to the settings: they hold the chosen palette.
      child: ListenableBuilder(
        listenable: settings,
        builder: (_, home) => MaterialApp(
          title: 'Gestión Salón',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.of(settings.palette),
          locale: const Locale('es'),
          supportedLocales: const [Locale('es'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: home,
        ),
        child: const SplashGate(),
      ),
    );
  }
}
