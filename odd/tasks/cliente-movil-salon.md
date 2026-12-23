# Cliente móvil del salón

> Descartado el 2026-12-23: la app vuelve a ser 100 % offline y sin cuenta. Ver
> `offline-y-actualizacion.md`.

Convierte `gestion-salon` en el cliente móvil del API de `salon-saas`: el
servidor pasa a ser la fuente de verdad y SQLite queda como caché y cola de
escrituras offline. Es un cambio de arquitectura, no una capa de red encima de
lo que hay.

Hoy la app es offline-first pura: SQLite (`appointments`, `clients`, `services`,
`cash_closes`, `movements`, `goals`, `expense_categories`), repositorios locales
y cero llamadas HTTP aunque `http` esté declarado en `pubspec`.

## Specs

S1. La app se autentica contra la API con email y contraseña y guarda el token
de sesión. Sin sesión válida no se muestran datos del salón.

S2. El servidor es la fuente de verdad: turnos, clientas y servicios se leen de
la API. SQLite deja de ser el origen de esos datos y pasa a ser caché.

S3. Sin red la app muestra el último estado cacheado y lo marca visiblemente
como desactualizado. Nunca inventa datos ni deja la pantalla en blanco.

S4. Toda escritura hecha sin red entra en una cola local y se envía al recuperar
conexión. Cada operación lleva un identificador propio para que el servidor
pueda deduplicarla, el mismo patrón de idempotencia que ya usan las ventas del
salón.

S5. Si el servidor rechaza una escritura encolada por conflicto —turno ya
ocupado, horario inválido, sesión vencida— la app la saca de la cola, avisa al
usuario con el motivo y no reintenta sola.

S6. La base local existente se conserva y migra. Ningún dato del usuario se
descarta sin una confirmación explícita.

S7. El cierre de caja y los movimientos usan los endpoints de POS del salón,
tanto para leer como para escribir.

S8. Todo lo que la app ya hace —citas, clientas, catálogo, reportes, PDF— sigue
funcionando. Este trabajo no quita funcionalidad.

## Tasks

| ID | Spec | Qué | Ruta | Commit |
|---|---|---|---|---|
| T1 | S1 | Capa HTTP, configuración de la API y login con token persistido | inline | — |
| T2 | S2 | Turnos y clientas contra la API, con SQLite degradado a caché | inline | — |
| T3 | S3 | Estado «sin conexión / desactualizado» visible y lectura desde caché | inline | — |
| T4 | S4 | Cola de escrituras con idempotencia y reintento al recuperar red | inline | — |
| T5 | S5 | Conflictos y sesión vencida: salir de la cola, avisar, no reintentar | inline | — |
| T6 | S6 | Migración de la base local existente | inline | — |
| T7 | S7 | POS y cierre de caja contra la API | inline | — |
| T8 | S8 | Verificación funcional completa y APK de release | inline | — |

## Log

L1. «ya se instalo flutter revisa que este todo lo necesario y continua el trabajo»

L2. Camino elegido para el frente mobile: convertir `gestion-salon` en el
cliente del salón, no un cliente nuevo delgado. Consecuencia aceptada de forma
explícita: 4-8 semanas de trabajo, con sincronización offline y conflictos.

L3. «dale metele»
