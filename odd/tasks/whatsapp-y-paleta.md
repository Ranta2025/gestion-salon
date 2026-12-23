# WhatsApp reminders and pastel palette (1.3.0)

Objective: automatic WhatsApp reminder two days before each appointment, and a selectable pastel palette with its own icon.
Branch: `feat/whatsapp-y-paleta` from `master`. Delivery: merge to `master` and release 1.3.0+5001. Tests: `flutter test`, `flutter analyze`.

## Specs

- **S1 When.** «dos dias antes osea si es a las 9am dos dias antes a las 9am le manda el mensaje». Same wall-clock time two calendar days before.
- **S2 No connection.** «cuando llegue la hora el se va a enviar en cuando tenga conexion». It waits and goes out as soon as there is a connection.
- **S3 Automatic.** «la idea es que sea automatico», like another private backend of the user (linked device); «sino la primero»: if it cannot be automatic, the chat opens with the text written and one tap sends it.
- **S4 Template.** «ese mensaje es una plantilla , ese plantilla se va a poder definir en algun lugar, escoge el lugar logico tu». Lives in Ajustes. Initial text (L8): «Holis, quiero confirmar tu cita del {fecha} a las {hora}».
- **S5 Phone.** «todos van a ser +53 asi que el codigo siempre es el mismo no hay que poner selector de codigo solo el numero».
- **S6 Palette.** «que pueda cambiar la paleta de colores, vas a introducir una nueva […] los colores pastel».
- **S7 Icon.** «que el icono cambie tambien a color pastel , es color no es un pastel».

Assumptions (not asked by the user):
- A1 An appointment booked or moved less than two days ahead gets no automatic reminder; the manual one is available.
- A2 A reminder that found no connection before the appointment starts is dropped.
- A3 The current palette stays as the default.
- A4 The library runs inside the phone (whatsmeow), without a server: client data does not leave the phone except the message itself.

## Tasks

- [x] T1 (S6) Palettes as theme tokens and the selector in Ajustes. Inline. `fb56ae6`
- [x] T2 (S7) Pastel icon and splash, switched with the palette. Inline. `fb56ae6`
- [x] T3 (S3) Go library with whatsmeow, its build script and CI. Inline. `9cabe6b`
- [x] T4 (S1, S2, S5) Reminder rules, storage (schema 7), backup and phone field. Inline. `99e77c8`
- [x] T5 (S1, S2, S3) Android bridge: linking, exact alarm, worker with network constraint. Inline. `99e77c8`
- [x] T6 (S3, S4) Screens: linking, template, state on each appointment, manual send. Inline. `e01f079`
- [x] T7 Verification, review, release.

## Log

- L1 (2026-12-23) Original request, verbatim: «la nueva funcionalidad que quiero hacer es esta, implementar envios de whatsapp, la cliente saca cita que se agenda con un dia , el cliente lo agregas con nombre y telefono , osea que tiene lo necesario, dos dias antes osea si es a las 9am dos dias antes a las 9am le manda el mensaje , lo que en cuba el problema de la conexion lo conocemos , cuando llegue la hora el se va a enviar en cuando tenga conexion, ahora ese mensaje es una plantilla , ese plantilla se va a poder definir en algun lugar, escoge el lugar logico tu en diseno estoy matao y tu esas muy duro, todos van a ser +53 asi que el codigo siempre es el mismo no hay que poner selector de codigo solo el numero, otra cosa que quiero que hagas , que pueda cambiar la paleta de colores, vas a introducir una nueva […] los colores pastel y que el icono cambie tambien a color pastel , es color no es un pastel, tu sabes de eso, esa es la idea que tengo»
- L2 (2026-12-23) Asked how to send, after telling the user that the official API does not deliver to users in Cuba and that unofficial clients can get the number blocked. Answer, verbatim: «mira busca en este repo […] ahi esta un backend que hice y tiene envio de mensaje no se puede usar algo asi , sino la primero pero la idea es que sea automatico».
- L3 (2026-12-23) That backend links a device, which showed that it works with +53 numbers. This app has no server and no account by the user's decision, so the same kind of client is embedded in the app.
- L4 (2026-12-23) Checks: 142 tests pass, analyzer without errors or warnings, `go vet` and `go test -race` pass (also against WhatsApp's server, without an account).
- L5 (2026-12-23) Emulator (Android 16), updated over an older version with 77 clients, all kept: the pastel palette and launcher icon change; with the app killed and in airplane mode the alarm fired at its time, the work waited for the connection, ran once when it came back, and warned once that the account was not linked, keeping the reminder pending.
- L6 (2026-12-23) Found there: an appointment stored with an unexpected date format set an alarm in the past every 5 seconds. The app never writes that format, but `nextTime` now refuses past alarms.
- L7 Pending: linking and sending with a real account, which needs the user's phone. Risk: items 1 (schema 7, backup), 4 (background work) and 5 (new native dependency, CI, release script).
- L8 (2026-12-23) User, verbatim: «a ver pon por ahora de plantilla| holis quiero confirmar tu cita del {el dia} a las {hora} algo asi por ahora».
- L9 (2026-12-23) Native review: three severe findings, fixed with tests in 6581ff6 and 20d6726. An open app restarted a failed send without waiting; an interrupted link could send late reminders; late events of one connection could be taken for the next one's outcome.
- L10 (2026-12-23) Independent verifier (real schemas 1-6, backups, concurrency): no data lost. Its five defects: three were already fixed (L9 and d0c688d); the other two, changes of client or phone and an appointment moved during its own send, are fixed with tests. Its probes were run again on the result. Left out: its case from an unreleased build of version 1.
- L11 (2026-12-23) Review of the last corrections approved; two of its warnings fixed in fe9774a. Final build in the emulator: offline alarm, single run and warning again as in L5, pastel splash and icon, update keeping the 77 clients. Left: a real message from the user's phone, then publish.
- L12 (2026-12-23) User, verbatim: «publicala para yo probarla, si tienes algo sacas una release arreglandolo». Published before the test with a real account; problems found there go in the next release.
