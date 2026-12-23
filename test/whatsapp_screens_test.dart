import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/core/utils/date_helpers.dart';
import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/appointment_repository.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/services/whatsapp_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/harness.dart';

void main() {
  late Database db;

  Future<AppHarness> start(
    WidgetTester tester, {
    FakeWhatsApp? gateway,
    Future<void> Function()? seed,
  }) async {
    final app = (await tester.runAsync(() async {
      db = await openTestDatabase();
      final h = await AppHarness.create(gateway: gateway);
      if (gateway?.account != null) {
        await WhatsAppPreferences().setPhone('51111111');
      }
      await seed?.call();
      await h.refreshAll();
      return h;
    }))!;
    addTearDown(() => tester.runAsync(db.close));
    await openApp(tester, app);
    return app;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> openScreen(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Recordatorios por WhatsApp'));
  }

  testWidgets('linking shows the code until it is typed', (tester) async {
    final gateway = FakeWhatsApp();
    await start(tester, gateway: gateway);
    await openScreen(tester);

    await tester.enterText(find.byType(TextFormField), '5123');
    await tester.tap(find.text('Vincular WhatsApp'));
    await tester.pump();
    expect(find.text('Son 8 números, sin el 53'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '5111 1111');
    await tester.tap(find.text('Vincular WhatsApp'));
    await settle(tester);
    expect(gateway.requestedPhone, '5351111111');
    expect(find.text('ABCD-1234'), findsOneWidget);

    gateway.typed.complete();
    await settle(tester);
    expect(find.text('ABCD-1234'), findsNothing);
    expect(find.text('+53 51111111'), findsOneWidget);
    expect(find.text('Desvincular'), findsOneWidget);
  });

  testWidgets('the message is edited with a preview', (tester) async {
    final h = await start(tester);
    await openScreen(tester);
    final field = find.widgetWithText(TextField, 'Texto del recordatorio');
    await tester.enterText(field, 'Hola ');
    await tap(tester, find.widgetWithText(ActionChip, 'Nombre'));
    expect(find.text('Hola María'), findsOneWidget);

    await tap(tester, find.text('Guardar mensaje'));
    expect(h.whatsApp.template, 'Hola {nombre}');
    expect(
      await tester.runAsync(WhatsAppPreferences().template),
      'Hola {nombre}',
    );

    await tester.enterText(field, '  ');
    await tester.pump();
    final save = find.widgetWithText(FilledButton, 'Guardar mensaje');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
  });

  testWidgets('each appointment tells what happens with its reminder',
      (tester) async {
    final now = DateTime.now();
    final at = DateTime(now.year, now.month, now.day + 6, 9);
    final gateway = FakeWhatsApp(account: '5351111111');
    await start(
      tester,
      gateway: gateway,
      seed: () async {
        for (final (name, phone) in [('Ana', '52222222'), ('Eva', null)]) {
          final id = await ClientRepository()
              .insert(Client(name: name, phone: phone, createdAt: now));
          await AppointmentRepository().insert(
            Appointment(clientId: id, dateTime: at, createdAt: now),
          );
        }
      },
    );
    await tester.tap(find.text('Citas'));
    await settle(tester);
    final day = DateHelpers.relativeDay(at.subtract(const Duration(days: 2)));
    expect(find.text('Recordatorio: $day 09:00'), findsOneWidget);
    expect(find.text('Sin recordatorio: falta el teléfono'), findsOneWidget);

    await tap(tester, find.text('Ana'));
    await tap(tester, find.text('Escribirle por WhatsApp'));
    expect(gateway.opened.single, startsWith('5352222222: Hola Ana, '));

    await tap(tester, find.text('Eva'));
    expect(find.text('Escribirle por WhatsApp'), findsNothing);
  });

  testWidgets('a dropped account is announced in Citas', (tester) async {
    final gateway = FakeWhatsApp(account: '5351111111');
    final h = await start(tester, gateway: gateway);
    gateway.account = null;
    await tester.runAsync(h.whatsApp.refresh);
    await tester.tap(find.text('Citas'));
    await settle(tester);
    await tap(tester, find.text('Arreglar'));
    expect(find.textContaining('desvinculó este número'), findsOneWidget);
    expect(find.text('51111111'), findsOneWidget);
  });

  testWidgets('a client is saved with 8 digits; an old number can stay',
      (tester) async {
    final h = await start(
      tester,
      seed: () async {
        await ClientRepository().insert(
          Client(
            name: 'Lola',
            phone: '+34 612 345 678',
            createdAt: DateTime(2026),
          ),
        );
      },
    );
    await tester.tap(find.text('Clientes'));
    await settle(tester);
    await tap(tester, find.text('Lola'));
    await tap(tester, find.byTooltip('Editar'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre'),
      'Lola P',
    );
    await tap(tester, find.text('Guardar'));
    expect(h.clients.all.single.name, 'Lola P');
    expect(h.clients.all.single.phone, '+34 612 345 678');

    await tap(tester, find.byTooltip('Editar'));
    final phone = find.widgetWithText(TextFormField, 'Teléfono (opcional)');
    await tester.enterText(phone, '123');
    await tap(tester, find.text('Guardar'));
    expect(find.text('Son 8 números, sin el 53'), findsOneWidget);
    await tester.enterText(phone, '+53 5222-2222');
    await tap(tester, find.text('Guardar'));
    expect(h.clients.all.single.phone, '52222222');
  });
}
