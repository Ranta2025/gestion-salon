import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_salon/data/models/models.dart';
import 'package:gestion_salon/data/repositories/client_repository.dart';
import 'package:gestion_salon/ui/widgets/form_sheet.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/harness.dart';

const _contacts = MethodChannel('gestion_salon/contacts');

void main() {
  Future<AppHarness> start(WidgetTester tester, {Client? client}) async {
    late Database db;
    final app = (await tester.runAsync(() async {
      db = await openTestDatabase();
      final h = await AppHarness.create();
      if (client != null) await ClientRepository().insert(client);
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
    await tester.pumpAndSettle();
  }

  /// What the contacts app of the phone answers.
  void contactsAnswer(
    WidgetTester tester,
    Future<Object?> Function() answer,
  ) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_contacts, (call) {
      expect(call.method, 'pick');
      return answer();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_contacts, null));
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  String textOf(WidgetTester tester, String label) =>
      tester.widget<TextFormField>(field(label)).controller!.text;

  Future<void> newClient(WidgetTester tester) async {
    await tap(tester, find.text('Clientes'));
    await tap(tester, find.byTooltip('Nuevo cliente'));
  }

  final pick = find.text('Elegir de mis contactos');

  group('the phone of a client', () {
    testWidgets('is required', (tester) async {
      final h = await start(tester);
      await newClient(tester);
      await tester.enterText(field('Nombre'), 'Ana');
      await tap(tester, find.text('Guardar'));
      expect(find.text('Escribí el número'), findsOneWidget);
      expect(h.clients.all, isEmpty);

      await tester.enterText(field('Teléfono'), '52222222');
      await tap(tester, find.text('Guardar'));
      expect(h.clients.all.single.phone, '52222222');
    });

    testWidgets('is required when editing a client saved without one',
        (tester) async {
      final h = await start(
        tester,
        client: Client(name: 'Ana', createdAt: DateTime(2026)),
      );
      await tap(tester, find.text('Clientes'));
      await tap(tester, find.text('Ana'));
      await tap(tester, find.byTooltip('Editar'));
      await tap(tester, find.text('Guardar'));
      expect(find.text('Escribí el número'), findsOneWidget);

      await tester.enterText(field('Teléfono'), '52222222');
      await tap(tester, find.text('Guardar'));
      expect(h.clients.all.single.phone, '52222222');
    });

    testWidgets('comes from the contacts, with the name', (tester) async {
      final h = await start(tester);
      contactsAnswer(
        tester,
        () async => {'name': 'Ana Pérez', 'phone': '+53 5222-2222'},
      );
      await newClient(tester);
      await tap(tester, pick);
      expect(textOf(tester, 'Teléfono'), '52222222');
      await tap(tester, find.text('Guardar'));
      expect(h.clients.all.single.name, 'Ana Pérez');
      expect(h.clients.all.single.phone, '52222222');
    });

    testWidgets('keeps the name already typed', (tester) async {
      await start(tester);
      contactsAnswer(
        tester,
        () async => {'name': 'Ana Pérez', 'phone': '52222222'},
      );
      await newClient(tester);
      await tester.enterText(field('Nombre'), 'Anita');
      await tap(tester, pick);
      expect(textOf(tester, 'Nombre'), 'Anita');
    });

    testWidgets('is not used as the name of a contact without one',
        (tester) async {
      await start(tester);
      contactsAnswer(
        tester,
        () async => {'name': '+53 5222-2222', 'phone': '+53 5222-2222'},
      );
      await newClient(tester);
      await tap(tester, pick);
      expect(textOf(tester, 'Nombre'), '');
      expect(textOf(tester, 'Teléfono'), '52222222');
    });

    testWidgets('says why a foreign contact is not valid', (tester) async {
      await start(tester);
      contactsAnswer(
        tester,
        () async => {'name': 'Lola', 'phone': '+34 612 345 678'},
      );
      await newClient(tester);
      await tap(tester, pick);
      expect(textOf(tester, 'Teléfono'), '+34 612 345 678');
      expect(find.text('Son 8 números, sin el 53'), findsOneWidget);
    });

    testWidgets('stays when no contact is chosen or they cannot be opened',
        (tester) async {
      await start(tester);
      await newClient(tester);
      await tester.enterText(field('Teléfono'), '53333333');

      contactsAnswer(tester, () async => null);
      await tap(tester, pick);
      expect(textOf(tester, 'Teléfono'), '53333333');
      expect(find.textContaining('No se pudieron abrir'), findsNothing);

      contactsAnswer(
        tester,
        () async => throw PlatformException(code: 'unavailable'),
      );
      await tap(tester, pick);
      expect(textOf(tester, 'Teléfono'), '53333333');
      expect(find.textContaining('No se pudieron abrir'), findsOneWidget);
    });
  });

  testWidgets('the error of the client goes away once chosen', (tester) async {
    await start(
      tester,
      client: Client(
        name: 'Ana',
        phone: '52222222',
        createdAt: DateTime(2026),
      ),
    );
    await tap(tester, find.text('Citas'));
    await tap(tester, find.byTooltip('Agendar cita'));
    await tap(tester, find.text('Agendar'));
    expect(find.text('Elegí un cliente'), findsOneWidget);
    await tap(tester, find.text('Cliente'));
    await tap(tester, find.text('Ana'));
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Elegí un cliente'), findsNothing);
  });

  testWidgets('the currency cannot be left empty', (tester) async {
    final h = await start(tester);
    await tap(tester, find.byTooltip('Ajustes'));
    await tap(tester, find.text('Moneda'));
    await tester.enterText(field('Símbolo'), ' ');
    await tap(tester, find.text('Guardar'));
    expect(find.text('Escribí el símbolo'), findsOneWidget);
    await tester.enterText(field('Símbolo'), 'CUP');
    await tap(tester, find.text('Guardar'));
    expect(h.settings.currencySymbol, 'CUP');
    expect(find.byType(FormSheet), findsNothing);
  });

  testWidgets('a repeated service says so and keeps the form open',
      (tester) async {
    final h = await start(tester);
    final existing = h.catalogs.services.first.name;
    await tap(tester, find.byTooltip('Ajustes'));
    await tap(tester, find.text('Servicios y categorías'));
    await tap(tester, find.text('Agregar servicio'));
    await tester.enterText(field('Nombre'), existing);
    await tap(tester, find.text('Guardar'));
    expect(find.textContaining('Ya existe uno con ese nombre'), findsOneWidget);
    expect(find.byType(FormSheet), findsOneWidget);
  });

  testWidgets('sheets fit a small phone with big text and the keyboard open',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester);

    Future<void> check(Finder open) async {
      await tap(tester, open);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      final save = find.descendant(
        of: find.byType(FormSheet),
        matching: find.bySubtype<FilledButton>(),
      );
      // Above the keyboard, without scrolling.
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(568 - 240));
      expect(tester.takeException(), isNull);
      await tap(tester, find.byTooltip('Cerrar'));
      expect(find.byType(FormSheet), findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
    }

    await tap(tester, find.byIcon(Icons.people_outline));
    await check(find.byTooltip('Nuevo cliente'));
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Ajustes'));
    await check(find.text('Moneda'));
    await check(find.text('Meta mensual'));
    await tap(tester, find.text('Servicios y categorías'));
    await check(find.text('Agregar servicio'));
  });
}
