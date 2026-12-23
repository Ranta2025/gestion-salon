# App sin cuenta, ícono nuevo y actualización desde la app

Rama `feat/offline-e-icono`. Verificación: `flutter analyze`, `flutter test`.

## Specs

- S1. «la aplicacion es completamente offline , no necesita usuario y contrasena quitalo»
- S2. «el icono mejoralo igual que la pantalla de carga»
- S3. «incluyele la funcionalidad de actualizarse como mismo funciona la del repo el impostor [...] para que cuando saquemos un release se actualice desde la aplicacion»
- S4. «sube esta y luego vamos con una funcionalidad nueva que es otro release»

## Tasks

- [x] T1 (S1) Quitar login, API y sincronización; borrar la sesión guardada — inline
- [x] T2 (S2) Ícono vectorial (`tool/icon`), capas de Android y pantalla de carga continua con la nativa — inline
- [x] T3 (S3) Actualizador en Ajustes, firma estable y `tool/release.sh` — inline
- [x] T4 (S4) Publicar 1.2.0 — inline, tag `v1.2.0`

## Log

- L1 (2026-12-23). «mira vamos a modificar algo de lo que hiciste la aplicacion es completamente offline , no necesita usuario y contrasena quitalo, y el icono mejoralo igual que la pantalla de carga»
- L2 (2026-12-23). «incluyele la funcionalidad de actualizarse como mismo funciona la del repo el impostor busca informacion en engram para que cuando saquemos un release se actualice desde la aplicacion , sube esta y luego vamos con una funcionalidad nueva que es otro release»
- Los clientes que vinieron del salón quedan como clientes comunes. Las columnas `remote_id` y `pending_sync` se conservan para poder restaurar respaldos de la 1.1.0.
- La 1.1.0 salió dividida por procesador (códigos 1002, 2002 y 4002): los códigos siguen desde 5000 en una sola APK.
- Se mantiene la clave con la que se firmó la 1.1.0; con otra habría que desinstalar la app y se perderían los datos.
- Revisión nativa de los tres commits: aprobada. 111 tests pasan.
- 1.2.0 (código 5000) publicada con `tool/release.sh`. Prueba de punta a punta en un emulador con Android 16: una compilación con código 4999 encontró el release, descargó la APK, comprobó la huella, pidió el permiso, abrió el instalador y quedó en 1.2.0 con la base sana y sus 77 clientes. Sin probar en un teléfono real.
