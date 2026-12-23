import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../state/dashboard_controller.dart';
import '../../state/settings_controller.dart';
import '../widgets/action_tile.dart';
import '../widgets/client_form_dialog.dart';
import 'appointments/appointment_form_screen.dart';
import 'appointments/appointments_screen.dart';
import 'catalogs/catalogs_screen.dart';
import 'clients/clients_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'movements/movement_form_screen.dart';
import 'movements/movements_screen.dart';
import 'reports/reports_screen.dart';
import 'settings/settings_screen.dart';

enum HomeTab {
  dashboard('Inicio', Icons.home_outlined, Icons.home),
  movements('Movimientos', Icons.receipt_long_outlined, Icons.receipt_long),
  appointments('Citas', Icons.event_available_outlined, Icons.event_available),
  clients('Clientes', Icons.people_outline, Icons.people),
  reports('Reportes', Icons.bar_chart_outlined, Icons.bar_chart);

  final String label;
  final IconData icon;
  final IconData activeIcon;

  const HomeTab(this.label, this.icon, this.activeIcon);
}

/// Bottom-tab navigation with the quick-add "+" floating button.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  HomeTab _tab = HomeTab.dashboard;

  /// Tabs are built the first time they are opened and kept alive afterwards,
  /// so launching the app only pays for Inicio.
  final Set<HomeTab> _opened = {HomeTab.dashboard};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The app can stay open for days: "today" and "this month" may have changed
  /// since the last time it was on screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(context.read<DashboardController>().refresh());
    }
  }

  void _open(HomeTab tab) => setState(() {
    _tab = tab;
    _opened.add(tab);
  });

  Future<void> _push(Widget screen) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => screen, fullscreenDialog: true),
  );

  Future<void> _quickAdd() async {
    final screen = await showModalBottomSheet<Widget>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '¿Qué querés registrar?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              ActionTile(
                icon: Icons.arrow_upward,
                label: 'Ingreso',
                color: context.colors.incomeDeep,
                onTap: () =>
                    Navigator.pop(sheetContext, const MovementFormScreen()),
              ),
              const SizedBox(height: 8),
              ActionTile(
                icon: Icons.arrow_downward,
                label: 'Gasto',
                color: context.colors.expenseDeep,
                onTap: () => Navigator.pop(
                  sheetContext,
                  const MovementFormScreen(initialType: MovementType.expense),
                ),
              ),
              const SizedBox(height: 8),
              ActionTile(
                icon: Icons.event_available_outlined,
                label: 'Cita',
                color: context.colors.accentDeep,
                onTap: () =>
                    Navigator.pop(sheetContext, const AppointmentFormScreen()),
              ),
            ],
          ),
        ),
      ),
    );
    if (screen != null && mounted) await _push(screen);
  }

  Widget? _buildFab() {
    final (tooltip, icon, onPressed) = switch (_tab) {
      HomeTab.dashboard ||
      HomeTab.movements => ('Agregar movimiento', Icons.add, _quickAdd),
      HomeTab.clients => (
        'Nuevo cliente',
        Icons.person_add_alt,
        () => showClientForm(context),
      ),
      HomeTab.appointments => (
        'Agendar cita',
        Icons.add,
        () => _push(const AppointmentFormScreen()),
      ),
      HomeTab.reports => (null, null, null),
    };
    if (onPressed == null) return null;
    return FloatingActionButton(
      onPressed: onPressed,
      tooltip: tooltip,
      child: Icon(icon, size: 28),
    );
  }

  // Not const on purpose: when this widget rebuilds because the currency
  // changed, the open tabs have to repaint their amounts too.
  // ignore_for_file: prefer_const_constructors
  Widget _screen(HomeTab tab) => switch (tab) {
    HomeTab.dashboard => DashboardScreen(onOpenTab: _open),
    HomeTab.movements => MovementsScreen(),
    HomeTab.clients => ClientsScreen(),
    HomeTab.reports => ReportsScreen(),
    HomeTab.appointments => AppointmentsScreen(),
  };

  @override
  Widget build(BuildContext context) {
    context.select<SettingsController, String>((s) => s.currencySymbol);

    return PopScope(
      // The back button returns to Inicio before leaving the app.
      canPop: _tab == HomeTab.dashboard,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _open(HomeTab.dashboard);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_tab == HomeTab.dashboard ? 'Gestión Salón' : _tab.label),
          actions: [
            if (_tab == HomeTab.dashboard)
              IconButton(
                tooltip: 'Catálogos',
                icon: const Icon(Icons.dashboard_customize_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CatalogsScreen(),
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Ajustes',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: IndexedStack(
          index: _tab.index,
          children: [
            for (final tab in HomeTab.values)
              _opened.contains(tab) ? _screen(tab) : const SizedBox.shrink(),
          ],
        ),
        floatingActionButton: _buildFab(),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.colors.line)),
          ),
          child: BottomNavigationBar(
            currentIndex: _tab.index,
            onTap: (index) => _open(HomeTab.values[index]),
            items: [
              for (final tab in HomeTab.values)
                BottomNavigationBarItem(
                  icon: Icon(tab.icon),
                  activeIcon: Icon(tab.activeIcon),
                  label: tab.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
