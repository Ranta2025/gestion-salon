# Revisión general: bugs, rendimiento y diseño

Objetivo: revisar la app completa, corregir lo encontrado y mejorar todas las interfaces.
Rama: `feat/cliente-movil-api`, sobre trabajo previo sin commitear (T2/T3 de `cliente-movil-salon`), por eso los commits mezclan ambas cosas.
Runner: `flutter test` · `flutter analyze`.

## Specs

- S1. «una revision completa en terminos de rendimiento y busqueda de bugs»
- S2. «busca informacion en engram»
- S3. «una mejora del diseno dale una pasada a todas las interfaces para mejorarlas, hacerlas mas comodas y mejorables»

Decisiones previas que se respetan: 6 pestañas con Citas propia y Ajustes al final; splash de 2,2 s; Provider + sqflite.

## Tasks

- [x] T1 (S1) Tests que reproducen los bugs — inline
- [x] T2 (S1) Datos, estado y servicios — inline
- [x] T3 (S3) Tema y widgets compartidos — inline
- [x] T4 (S3) Todas las pantallas — inline
- [x] T5 (S1, S3) Verificación: suite, analyze, capturas — inline; verificador independiente (ítem de riesgo 1: datos guardados)

## Log

- L1 (2026-12-23). «acabo de bajar cosas en este proyecto de github ahora, quiero que me le hagas una revision completa en terminos de rendimiento y busqueda de bugs en conclusion una revision completa busca informacion en engram y una mejora del diseno dale una pasada a todas las interfaces para mejorarlas, hacerlas mas comodas y mejorables»
- S2: Engram no tiene memorias de este proyecto; el contexto salió de `odd/tasks/`.
- T1 RED: 13 de 13 tests de `test/app_regression_test.dart` fallan contra el código previo.
- GREEN: 85 tests pasan (`flutter test`), los 14 de regresión también con `TZ=America/Santiago`. `flutter analyze`: sin errores ni warnings; solo quedan infos por la deprecación de `package:flutter/material.dart`. `flutter build bundle` empaqueta las fuentes.
- Capturas revisadas a 360 px y a 320 px con texto al 150 %: un desborde encontrado (título de sección) y corregido.
- Sin resolver, depende de T4 de `cliente-movil-salon`: borrar una clienta del salón la borra solo del teléfono y vuelve al sincronizar; las ediciones quedan en `pending_sync` y todavía no se envían.
- Verificador independiente (respaldo, migración, sincronización, catálogos, cobro): migración, sincronización y catálogos pasan. Encontró y se corrigieron: restaurar un respaldo sin citas duplicaba clientes editados después; un archivo con filas ilegibles o ids repetidos reemplazaba datos buenos; dos cobros simultáneos de una cita generaban dos ingresos. Cada uno tiene su test en `test/data_safety_test.dart`.
- Limitación aceptada: si se restaura un respaldo viejo sin citas, la cita de un cliente ya eliminado queda asociada a quien tenga ese id en el archivo (ya pasaba antes).
- Rechequeo del verificador, limitado a esas tres correcciones: las tres pasan.
- L2 (2026-12-23). «si revisa todo verifica todo para ver que todo este bien cuando este bien compilala y sube un release»
- `origin/master` ya tenía fusionado el PR #1 con otro rediseño. Se integró: de `master` quedan la paleta petróleo, las cinco pestañas con Ajustes en la barra superior, la carga de 0,9 s, los índices y el paginado; de esta rama, el login, la sincronización, las correcciones y las pantallas.
- Las dos ramas usaban la versión 4 de la base con cambios distintos. La versión 5 agrega lo que falte en cualquiera de las dos; cada caso tiene su test.
- Revisión nativa de los tres commits de riesgo alto (datos, respaldo, sesión): los tres quedaron aprobados después de corregir `pending_sync` sin versión propia (la base pasa a la versión 6) y la recarga tras restaurar, que ahora es obligatoria. De los avisos no bloqueantes se corrigieron: homónimos sin teléfono al restaurar, error de almacenamiento informado como archivo dañado, búsqueda sin distinguir acentos, reintento de la lista de cierres y error de cierre de caja tapado por la hoja.
- 102 tests pasan, y los 14 de regresión también con `TZ=America/Santiago`; `flutter analyze` sin errores ni warnings.
- APK 1.1.0 (`flutter build apk --release --split-per-abi`) probada en un emulador con Android 16, sin red: se actualizó sobre una instalación anterior, la base pasó a la versión 6 con `integrity_check` correcto y sus 77 clientes, y un ingreso de «1.500» quedó guardado como 1500 después de reiniciar. Sin probar: teléfono real y servidor real.
