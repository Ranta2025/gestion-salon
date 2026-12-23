# WhatsApp reminders and pastel palette (1.3.0)

Objective: automatic WhatsApp reminder two days before each appointment, and a selectable pastel palette with its own icon.
Branch: `feat/whatsapp-y-paleta` from `master`. Delivery: merge to `master` and release 1.3.0+5001. Tests: `flutter test`, `flutter analyze`.

## Specs

- **S1 When.** «dos dias antes osea si es a las 9am dos dias antes a las 9am le manda el mensaje». Same wall-clock time two calendar days before.
- **S2 No connection.** «cuando llegue la hora el se va a enviar en cuando tenga conexion». It waits and goes out as soon as there is a connection.
- **S3 Automatic.** «la idea es que sea automatico», like another private backend of the user (linked device); «sino la primero»: if it cannot be automatic, the chat opens with the text written and one tap sends it.
- **S4 Template.** «ese mensaje es una plantilla , ese plantilla se va a poder definir en algun lugar, escoge el lugar logico tu». Lives in Ajustes.
- **S5 Phone.** «todos van a ser +53 asi que el codigo siempre es el mismo no hay que poner selector de codigo solo el numero».
- **S6 Palette.** «que pueda cambiar la paleta de colores, vas a introducir una nueva […] los colores pastel».
- **S7 Icon.** «que el icono cambie tambien a color pastel , es color no es un pastel».

Assumptions (not asked by the user):
- A1 An appointment booked or moved less than two days ahead gets no automatic reminder; the manual one is available.
- A2 A reminder that found no connection before the appointment starts is dropped.
- A3 The current palette stays as the default.
- A4 The library runs inside the phone (whatsmeow), without a server: client data does not leave the phone except the message itself.

## Tasks

- [ ] T1 (S6) Palettes as theme tokens and the selector in Ajustes. Inline.
- [ ] T2 (S7) Pastel icon and splash, switched with the palette. Inline.
- [ ] T3 (S3) Go library with whatsmeow, its build script and CI. Inline.
- [ ] T4 (S1, S2, S5) Reminder rules, storage (schema 7), backup and phone field. Inline.
- [ ] T5 (S1, S2, S3) Android bridge: linking, exact alarm, worker with network constraint. Inline.
- [ ] T6 (S3, S4) Screens: linking, template, state on each appointment, manual send. Inline.
- [ ] T7 Verification, review, release.

## Log

- L1 (2026-12-23) Original request, verbatim: «la nueva funcionalidad que quiero hacer es esta, implementar envios de whatsapp, la cliente saca cita que se agenda con un dia , el cliente lo agregas con nombre y telefono , osea que tiene lo necesario, dos dias antes osea si es a las 9am dos dias antes a las 9am le manda el mensaje , lo que en cuba el problema de la conexion lo conocemos , cuando llegue la hora el se va a enviar en cuando tenga conexion, ahora ese mensaje es una plantilla , ese plantilla se va a poder definir en algun lugar, escoge el lugar logico tu en diseno estoy matao y tu esas muy duro, todos van a ser +53 asi que el codigo siempre es el mismo no hay que poner selector de codigo solo el numero, otra cosa que quiero que hagas , que pueda cambiar la paleta de colores, vas a introducir una nueva […] los colores pastel y que el icono cambie tambien a color pastel , es color no es un pastel, tu sabes de eso, esa es la idea que tengo»
- L2 (2026-12-23) Asked how to send, after telling the user that the official API does not deliver to users in Cuba and that unofficial clients can get the number blocked. Answer, verbatim: «mira busca en este repo […] ahi esta un backend que hice y tiene envio de mensaje no se puede usar algo asi , sino la primero pero la idea es que sea automatico».
- L3 (2026-12-23) That backend links a device, which showed that it works with +53 numbers. This app has no server and no account by the user's decision, so the same kind of client is embedded in the app.
