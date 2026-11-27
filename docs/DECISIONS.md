# Decisiones del proyecto

Formato: contexto → decisión → consecuencias. Solo decisiones confirmadas.

## D-001 · Monolito modular organizado por funcionalidad
- Contexto: proyecto individual con previsión multiusuario.
- Decisión: un solo target con `Features/`, `Domain/`, `Core/` e
  `Infrastructure/`. `Core` solo contiene código compartido sin dependencias
  externas (sistema de diseño, utilidades); todo acceso a SwiftData, Supabase,
  Claude o APIs de Apple vive en `Infrastructure`, incluida la sincronización.
  Las carpetas se crean cuando tienen contenido, no antes.
- Consecuencias: cero fricción inicial; el compilador no impide que Domain
  importe frameworks externos. Revisar al iniciar la etapa 02 si conviene un
  paquete Swift local para Domain.

## D-002 · Swift 6 con concurrencia estricta
- Contexto: proyecto nuevo con Xcode 26.2 (Swift 6.2.3).
- Decisión: Swift 6 language mode en todos los targets, Default Actor
  Isolation = MainActor en la app y Approachable Concurrency activado.
- Consecuencias: el código es MainActor por defecto; el trabajo en segundo
  plano (sincronización, red, IA) se marca explícitamente.

## D-003 · Plataforma
- Decisión: Xcode 26.2, Swift 6.2.3, iPhone únicamente, deployment target
  iOS 26.0.
- Consecuencias: sin comprobaciones `#available` para APIs de iOS 17–26.
  Revisar si en el futuro se quiere soportar versiones anteriores de iOS.

## D-004 · Orden de etapas
- Decisión: 01 Fundación · 02 Persistencia y tareas · 03 Backend y
  sincronización · 04 Dashboard y agenda · 05 Bienestar y hábitos ·
  06 Claude y automatización · 07 Integraciones y endurecimiento.
- Consecuencias: la sincronización se diseña con una sola entidad (tareas).
  Supabase solo se configura cuando las tareas funcionan sin conexión.

## D-005 · Registro de decisiones
- Decisión: un único `docs/DECISIONS.md` con entradas breves en formato ADR.

## D-006 · Dominio separado de la persistencia
- Contexto: LifeOS tendrá sincronización en segundo plano, Supabase e IA; el
  contexto del proyecto exige que la lógica de negocio no dependa de SwiftData.
- Decisión: las entidades de dominio son `struct` en `Domain/` (por ejemplo
  `TaskItem`). Los modelos `@Model` de SwiftData viven en `Infrastructure/` y
  un repositorio traduce entre ambos. Las vistas solo conocen el dominio.
- Consecuencias: reglas probables sin base de datos; tipos `Sendable` que
  cruzan hilos sin problemas. Coste: código de conversión y no usar `@Query`
  en las vistas (se refrescan mediante un objeto `@Observable`).

## D-007 · Modelo de tarea
- Nombre `TaskItem`, para no chocar con `Task` de la concurrencia de Swift.
- Campos: `id` (UUID generado en el dispositivo), `title`, `notes`,
  `priority` (baja/media/alta), `dueDate`, `estimatedMinutes`, `completedAt`,
  `createdAt`, `updatedAt`, `deletedAt`.
- Borrado lógico: borrar marca `deletedAt`; el registro se conserva para
  sincronizar el borrado.
- Validación: título obligatorio tras recortar espacios, máximo 200
  caracteres; duración opcional entre 5 y 1440 minutos; fechas límite en el
  pasado permitidas; notas vacías se guardan como ausentes.
- Todo cambio pasa por métodos que validan y actualizan `updatedAt`.
- `dueDate` es un instante (fecha y hora), no un día de calendario. Límite
  conocido: revisar si hacen falta tareas "para un día" sin hora concreta.

## D-008 · Tipos de dominio `nonisolated`
- Contexto: con Default Actor Isolation = MainActor, todo tipo sin anotar
  queda aislado al hilo principal, incluidas sus conformidades (Equatable…).
- Decisión: los tipos de `Domain/` se declaran `nonisolated`.
- Consecuencias: el dominio se puede usar desde cualquier hilo (sincronización,
  IA) sin cambios. La interfaz sigue siendo MainActor por defecto.

## D-009 · Persistencia local v1 con SwiftData
- Contenedor creado en `AppDependencies` con `cloudKitDatabase: .none`: la
  sincronización será con Supabase (etapa 03), no con iCloud.
- `TaskRecord` (`@Model`) vive en `Infrastructure/Persistence` con `id` único.
- `TaskRepository` es `@MainActor` y trabaja sobre el contexto principal.
  Excepción consciente a D-008: la sincronización en segundo plano de la
  etapa 03 usará su propio acceso a SwiftData.
- Una sola vía de escritura: `save` crea o actualiza según el id. Borrar es
  guardar una tarea con `markDeleted()` aplicado.
- Al leer, los datos se revalidan con las reglas del dominio. Si un registro
  está corrupto, la lectura falla con un error. Límite conocido: revisar si
  conviene omitir el registro dañado en lugar de fallar toda la lista.

## D-010 · Interfaz de tareas v1
- `TaskListViewModel` (`@Observable`) es el único intermediario entre las
  vistas y el repositorio. Recibe la hora como dependencia para poder probarlo.
- El repositorio guarda el `ModelContainer`, no solo el contexto, para que la
  base de datos viva lo mismo que él.
- Orden de pendientes: con fecha límite primero (la más próxima arriba), luego
  mayor prioridad, luego las más antiguas. Completadas: la más reciente arriba.
- Borrar con deslizamiento no pide confirmación: es borrado lógico. Pendiente:
  añadir "deshacer".
- Las pruebas de interfaz arrancan la app con `-ui-testing`, que usa una base de
  datos en memoria vacía.
- `PreviewTaskRepository` (solo `DEBUG`) alimenta las vistas previas de Xcode.

## D-011 · Flujo de Git simplificado
- Durante el desarrollo no se exige un commit por incremento.
- Al terminar cada sesión: `bash scripts/guardar.sh "descripción"`, que hace
  commit de todo, push y borra el token de la memoria.

## D-012 · Evitar deinits aislados anidados
- Contexto: con Default Actor Isolation = MainActor, las clases tienen deinit
  aislado. Al liberar `AppDependencies` (deinit aislado) se liberaba dentro el
  repositorio (otro deinit aislado). En Xcode 26.2 / Swift 6.2.3 eso provocó un
  SIGABRT dentro del runtime de Swift (`swift_task_deinitOnExecutor` →
  `TaskLocal::StopLookupScope` → "pointer being freed was not allocated").
- Decisión: `AppDependencies` es un `struct`. `SwiftDataTaskRepository`,
  `TaskRecord` y `PreviewTaskRepository` son `nonisolated`; solo los métodos que
  usan el contexto de SwiftData son `@MainActor`.
- Consecuencias: ninguna pieza de infraestructura tiene deinit aislado.
  `TaskRecord` queda listo para usarse fuera del hilo principal en la etapa 03.
  Regla para clases nuevas de infraestructura: declararlas `nonisolated`.
  Revisar si una versión futura de Xcode corrige el fallo del runtime.

## D-013 · Deinit explícitamente `nonisolated` en clases MainActor
- Contexto: el fallo de D-012 también ocurre con un único deinit aislado, sin
  anidamiento (observado en `TaskListViewModel` durante las pruebas). Con
  Default Actor Isolation = MainActor, el `deinit` hereda el aislamiento y se
  ejecuta mediante `swift_task_deinitOnExecutor`, que es donde falla el runtime.
- Decisión: toda clase aislada al MainActor que pueda liberarse (ViewModels y
  similares) declara `nonisolated deinit {}`. Su deinit no debe tocar estado
  aislado; si algún día necesita hacerlo, revisar esta decisión.
- Consecuencias: se evita el SIGABRT. Revisar cuando una versión nueva de
  Xcode corrija el fallo: entonces estas líneas se podrán quitar.

## D-014 · Pulido de interfaz v1
- Resumen del día (`DaySummary`, lógica pura): pendientes, cuántas vencen hoy,
  tiempo estimado de lo que vence hoy y cuántas tienen fecha anterior. Las de
  fecha anterior se muestran en tono neutro, sin rojo ni alarmas.
- Borrar muestra "Deshacer" durante 5 segundos. El dominio gana `restore(at:)`,
  que quita `deletedAt` y actualiza `updatedAt` (compatible con la
  sincronización por última escritura).
- Búsqueda por título y notas con `localizedStandardContains`: ignora
  mayúsculas y acentos. Mientras se busca, el resumen se oculta.
- Vibración suave (`sensoryFeedback`) solo al completar, no al reabrir.

## D-015 · Nuevo orden: funciones visibles antes que la nube
- Contexto: la app funcionaba pero se veía básica; Supabase no añade nada
  visible.
- Decisión: tras la etapa 02, construir primero los módulos visibles en local,
  uno por incremento: 05.1 Hábitos · 05.2 Bienestar · identidad visual y
  dashboard · agenda y bloques · proyectos. Supabase (etapa 03) después.
- Consecuencias: cada módulo sigue el patrón entidad → repositorio → ViewModel
  → vistas, con borrado lógico y `updatedAt`, para sincronizar más tarde sin
  rehacer nada. Sustituye el orden de D-004.

## D-016 · Hábitos
- `LocalDay` (año, mes, día) representa un día del calendario sin hora; se
  guarda como entero `20261110`. Completar un hábito el martes sigue siendo
  martes aunque cambie la zona horaria.
- Días de la semana como `Set<Int>` del dominio (1 = domingo … 7 = sábado),
  guardados como máscara de bits (todos los días = 127).
- Marcar hoy crea un `HabitLog`; desmarcar lo marca como borrado (borrado
  lógico, igual que las tareas). Volver a marcar lo restaura.
- Progreso sin castigo: la racha ignora los días de descanso y no se corta por
  el día de hoy mientras no termine. Se muestra también "X de Y en 7 días".
- Navegación por pestañas (`TabView`): Hoy · Hábitos.
- Añadir modelos al esquema de SwiftData usa migración ligera automática.

## D-017 · Check-in de bienestar
- Un registro por día (`LocalDay`): energía, ánimo y estrés del 1 al 5, horas
  de sueño opcionales (0–24) y nota opcional (máx. 500 caracteres).
- Guardar un día que ya tiene registro lo actualiza; si estaba borrado, lo
  restaura. Nunca hay dos registros para el mismo día.
- Etiquetas neutras y sin género ("Poca", "Normal", "Mucha").
- El resumen semanal solo describe (promedios y gráfico con Swift Charts, que
  es parte del SDK de Apple, no una dependencia externa). No saca
  conclusiones ni hace diagnósticos; la pantalla lo dice explícitamente.
- Datos sensibles: solo locales por ahora. Antes de sincronizarlos o
  enviarlos a la IA habrá que decidir explícitamente qué se comparte.

## D-018 · Sistema de diseño y dashboard
- Colores propios en `Core/DesignSystem/Theme.swift`, cada uno con versión
  clara y oscura: principal (turquesa), tareas (azul), hábitos (naranja) y
  bienestar (violeta). Las vistas usan estos colores, no valores sueltos.
- Componentes compartidos: `CardHeader` y `ProgressRing`.
- La pestaña "Hoy" reúne tres tarjetas (tareas, hábitos de hoy, cómo estás)
  sobre la lista de tareas. Los ViewModels de cada módulo se comparten entre
  pestañas, así que un cambio en una se ve al instante en la otra.
- Dentro de una fila de `List`, cada botón usa `.buttonStyle(.borderless)`:
  si no, tocar la fila activaría todos los botones a la vez.
- El estado vacío de tareas ya no ocupa toda la pantalla: las tarjetas siempre
  se muestran y el aviso aparece como una fila dentro de "Tareas".

## D-019 · Agenda y bloques de tiempo
- Un bloque pertenece a un `LocalDay` y guarda la hora como minutos del día
  (540 = 9:00; 1440 = medianoche al final del día). No depende de la zona
  horaria. v1: un bloque no cruza la medianoche; elegir 00:00 como fin
  significa "hasta medianoche".
- Tipos: clase, trabajo, estudio, ejercicio, descanso, personal, otro. Un tipo
  desconocido al leer (por ejemplo, de una versión futura) se trata como "otro".
- `DayPlan` (lógica pura) calcula, dentro de la ventana 7:00–23:00: tiempo
  ocupado, descanso y libre (sin contar dos veces lo que se solapa), los
  conflictos entre bloques y si caben las tareas estimadas de hoy
  (holgado / justo con menos del 20 % de margen / no cabe).
- El descanso es un tipo de bloque propio: no cuenta como tiempo libre para
  tareas.
- Mensajes en tono tranquilo: sugieren mover tareas, nunca alarman.
- La ventana 7:00–23:00 es fija por ahora; pasará a ser configurable cuando
  exista la configuración inicial del usuario.
- `AppModels` agrupa los ViewModels de todos los módulos.

## D-020 · Perfil, bienvenida y ajustes
- Un único `UserProfile` por dispositivo, guardado en SwiftData (no en
  `UserDefaults`) para poder sincronizarlo más adelante con la tabla `profiles`.
- Campos: nombre opcional (máx. 40), hora de levantarse y de acostarse en
  minutos del día (el día activo dura al menos 4 h; 00:00 al acostarse =
  medianoche) y si se completó la bienvenida.
- La agenda calcula el tiempo libre con el horario del perfil: `RootView`
  copia `profile.dayWindow` en `AgendaViewModel.dayWindow` cada vez que cambia.
- La bienvenida aparece solo la primera vez y se puede saltar ("Ahora no"
  guarda los valores por defecto y no vuelve a mostrarla).
- Pruebas de interfaz: con `-ui-testing` la bienvenida se omite para no tapar
  las demás pruebas; `-show-onboarding` la fuerza en las pruebas que la verifican.

## D-021 · Notificaciones locales
- Tres recordatorios, todos desactivados por defecto: hábitos (diario, 20:00),
  check-in de bienestar (diario, 21:00) y avisos de bloques de la agenda
  (5/10/15/30 min antes, para hoy y mañana).
- El permiso de iOS se pide solo al activar el primer recordatorio. Si se
  deniega, todo vuelve a apagado y Ajustes explica cómo activarlo en el iPhone.
- Las preferencias se guardan en `UserDefaults` (JSON), no en SwiftData: son
  de cada dispositivo y no se sincronizan. Si el formato guardado no se puede
  leer, se usan los valores por defecto.
- `ReminderPlanner` (lógica pura) decide qué notificaciones programar; cada vez
  se sustituyen todas las pendientes. Se recalculan al abrir la app, al volver
  a ella y al cambiar la agenda. Máximo 60 (iOS admite 64 por app).
- `NotificationPresenter` muestra los avisos también con la app abierta.
- Pruebas de interfaz: con `-ui-testing` se usa un programador que no hace nada
  y preferencias en memoria, así no aparece el diálogo de permiso.
- Textos suaves y sin culpa ("Si te apetece…", "Un paso pequeño también cuenta").

## D-022 · Proyectos (y categorías)
- Proyectos y categorías son un solo concepto, `Project`: sirve para algo con
  final ("Proyecto final APPS") y para un área permanente ("Universidad",
  "Casa"). Dos conceptos casi iguales obligarían a decidir cada vez cuál usar.
- Un proyecto tiene nombre (máx. 40), icono y color de una paleta fija. Un
  color desconocido al leer se trata como gris.
- Una tarea pertenece a lo sumo a un proyecto (`TaskItem.projectID`, opcional).
  Se cambia con `assign(toProject:)`, separado de `update`, para que editar el
  resto de campos nunca quite el proyecto por accidente.
- `TaskRecord.projectID` es opcional: SwiftData lo añade a las bases de datos
  existentes sin perder datos (migración ligera).
- Borrar un proyecto no borra sus tareas: quedan sin proyecto.
- `ProjectProgress` (lógica pura) calcula pendientes, hechas, minutos
  estimados pendientes y fracción completada.
- Nueva pestaña "Proyectos" entre "Agenda" y "Hábitos".

## D-023 · Nube: autenticación y SDK
- Inicio de sesión con código de 6 dígitos por correo (Supabase Auth, OTP).
  No requiere la cuenta de pago de Apple ni configurar enlaces especiales.
  "Iniciar sesión con Apple" queda para más adelante si se contrata el
  Apple Developer Program.
- La cuenta es opcional: LifeOS sigue funcionando sin conexión y sin cuenta.
- Se usa el SDK oficial `supabase-swift` (solo Auth, PostgREST y Functions),
  añadido con Swift Package Manager y fijado "hasta la siguiente versión
  mayor". Motivo: gestiona sesión, renovación de tokens y Llavero; hacerlo a
  mano sería más código sensible propio.
- Aislamiento: solo `Infrastructure/` importa Supabase. Dominio y vistas usan
  protocolos propios, como con SwiftData.
- Qué datos verá la IA: pendiente de decidir antes del paso 03.4.

## D-024 · Esquema remoto inicial
- Migraciones SQL versionadas en `supabase/migrations/`, aplicadas desde el
  editor SQL de Supabase (sin instalar la CLI en el equipo compartido).
- Primera versión: `profiles`, `projects`, `tasks`. Hábitos, agenda y
  bienestar en migraciones posteriores (bienestar requiere decidir antes qué
  se comparte, por ser datos sensibles).
- Ids generados en el iPhone; `created_at`/`updated_at`/`deleted_at` del
  dominio; `server_updated_at` lo pone Postgres para sincronizar sin
  depender del reloj del teléfono.
- RLS en todas las tablas: cada usuario solo lee, crea y actualiza sus filas.
  `anon` no tiene permisos; `authenticated` no tiene DELETE (solo borrado
  lógico). Borrar la cuenta elimina todo en cascada.
- Una tarea solo puede apuntar a un proyecto del mismo usuario (clave
  foránea compuesta). Al sincronizar, los proyectos se suben antes que las
  tareas.
- Los límites de longitud del servidor son más amplios que los de la app:
  son una red de seguridad, no las reglas de negocio.
- RLS se comprueba con `supabase/tests/` antes de conectar la app.

## D-025 · Configuración de Supabase e inicio de sesión
- La URL y la clave PÚBLICA de Supabase se guardan en
  `LifeOS/Resources/Supabase.plist`, creado por `scripts/configurar_supabase.sh`
  e ignorado por Git. Se descartó `Secrets.xcconfig` porque conectarlo exige
  modificar el archivo del proyecto de Xcode. Sin ese archivo, la app
  funciona en modo solo local.
- El script y la app rechazan claves secretas (`sb_secret_…` o un JWT con
  rol `service_role`).
- Se usa el producto `Supabase` completo del SDK (no los módulos sueltos):
  su API es la documentada y estable. Actualiza D-023. Sigue aislado: solo
  `SupabaseAuthService` lo importa.
- `AuthService` es el contrato; `UnconfiguredAuthService` se usa sin
  configuración y en pruebas de interfaz (nunca se conectan a Supabase).
- La sesión la guarda el SDK en el Llavero y se restaura al abrir la app.
- `AccountViewModel` se inyecta con `.environment` para que Ajustes lo use
  sin pasarlo por todas las vistas intermedias.
- Iniciar sesión todavía no sincroniza datos: eso es el paso 03.3.

## D-026 · Correo y contraseña en lugar de código por correo
- Contexto: en el plan gratuito, Supabase no permite editar las plantillas de
  correo sin un servidor SMTP propio, y la plantilla por defecto solo trae un
  enlace (no el código). Configurar SMTP añadía otra cuenta externa.
- Decisión: inicio de sesión con correo y contraseña, con **Confirm email**
  desactivado en Supabase. LifeOS no envía ningún correo. Sustituye la parte
  de autenticación de D-023.
- Contraseña de al menos 8 caracteres al crear la cuenta. LifeOS nunca la
  guarda: la envía a Supabase, que la almacena cifrada; la sesión vive en el
  Llavero (SDK).
- Consecuencia: Supabase no comprueba que el correo pertenezca al usuario.
  Aceptable para uso personal; con más usuarios habría que configurar SMTP y
  reactivar la confirmación.
- Si Supabase sigue pidiendo confirmación, la app lo detecta (registro sin
  sesión) y explica qué interruptor desactivar.

## D-027 · Sincronización v1
- Alcance: tareas, proyectos y perfil. Hábitos, agenda y bienestar después.
- Capa Application: `SyncEngine` coordina subir y bajar con protocolos
  (`LocalSyncStore`, `RemoteSyncGateway`, `SyncStateStore`). No conoce
  Supabase ni SwiftData; se prueba con un servidor falso.
- Subir: se envía lo modificado (borrados incluidos) después del inicio de la
  última subida correcta. Primero proyectos, luego tareas (clave foránea),
  luego perfil. `upsert` por id: repetir una subida no duplica nada.
- Bajar: se pide lo que tiene `server_updated_at` posterior al cursor de cada
  tabla (marca del servidor, no del reloj del iPhone), por páginas de 500.
- Conflictos: gana el `updated_at` más reciente, con 1 ms de tolerancia (Postgres
  guarda microsegundos). Lo que acabamos de subir vuelve igual y no se aplica.
- Una fila remota que no cumple las reglas del dominio se omite sin detener
  la sincronización.
- El progreso (`SyncState`) se guarda por usuario en `UserDefaults`.
- Cuándo: al restaurar o iniciar sesión, al volver a la app, al pasarla a
  segundo plano (sin garantía de terminar) y con "Sincronizar ahora".
  Una sola sincronización a la vez.
- Un único `SupabaseClient` compartido por autenticación y sincronización
  (`CloudServices`). Los archivos que importan Supabase están todos en
  `Infrastructure/Supabase`.
- Límites conocidos: depende de relojes bien ajustados; una cuenta por
  dispositivo; la subida al pasar a segundo plano puede no completarse.

## D-028 · Datos que ve el asistente de IA
- Se envía solo lo necesario para planificar el día: tareas pendientes (título,
  prioridad, duración estimada, si vencen hoy o están atrasadas), bloques de
  hoy, horario y tiempo libre, y hábitos de hoy (cuántos tocan, cuántos hechos
  y nombres de los pendientes).
- Energía, ánimo y estrés (1–5) solo si el usuario activa "Compartir mi
  bienestar"; desactivado por defecto y guardado en el dispositivo.
- Las notas (de tareas y del check-in) nunca se envían: `AssistantContext` no
  tiene ningún campo para ellas, así que no pueden enviarse por accidente.
- Límites: 30 tareas, 30 bloques, 15 hábitos pendientes por consulta.

## D-029 · Edge Function del asistente
- `supabase/functions/assistant`: verifica el JWT del usuario, valida y recorta
  el contexto (descarta campos desconocidos), descuenta una consulta y llama a
  la API de Claude con la clave guardada como secreto `ANTHROPIC_API_KEY`.
- Límite de 20 consultas por usuario y día (UTC) con `assistant_usage` y la
  función SQL `consume_assistant_quota()` (security definer; la tabla no es
  accesible directamente). La consulta se descuenta antes de llamar a Claude:
  si la IA falla, cuenta igual (evita reintentos que generen costo).
- Modelo por defecto `claude-haiku-5-5` (económico), cambiable con el secreto
  `ANTHROPIC_MODEL`; respuesta limitada a 500 tokens; tiempo máximo 25 s.
- Ni la app ni la función registran datos del usuario ni la respuesta: solo
  códigos de estado.
- El resumen se muestra con el aviso "Generado por IA: puede equivocarse. No
  es consejo médico." Las propuestas de plan con confirmación llegan en 03.5.

## D-030 · Propuestas de plan del asistente
- Acción `plan_day` de la Edge Function: Claude responde con una herramienta
  obligatoria (`propose_plan`), así la salida siempre tiene forma de datos.
  La función descarta propuestas mal formadas o con tareas inexistentes.
- Las tareas se nombran con referencias cortas ("t1", "t2"…) válidas solo para
  esa consulta; los identificadores reales no salen del iPhone.
- La IA sugiere; la app decide: `PlanProposalValidator` revisa cada propuesta
  con las reglas de la agenda (dentro del horario, no en el pasado, sin
  cruzarse con bloques ni con otras propuestas, una propuesta por tarea, al
  menos 5 minutos) y explica por qué una no es aplicable.
- Nada se añade sin confirmación: las válidas empiezan marcadas y el usuario
  elige. Justo antes de añadir se vuelven a comprobar con la agenda actual.
- Los bloques creados son normales: se editan o borran como cualquier otro.
- Resumen y plan comparten el límite de 20 consultas diarias.

## D-031 · Avatar del asistente (planificado)
- El asistente tendrá un avatar flotante dentro de la app: un espíritu de luz
  original dibujado con SwiftUI (degradados, brillo y animaciones según su
  estado), arrastrable a cualquier esquina, que abre el asistente al tocarlo.
- Se construirá detrás de una vista intercambiable, para poder sustituirlo más
  adelante por un modelo 3D real (`.usdz` con RealityKit).
- iOS no permite elementos flotantes fuera de la app; fuera de ella se
  valorarán un widget de pantalla de inicio o una Actividad en vivo.
- Respetará "Reducir movimiento", tendrá etiqueta de VoiceOver y se podrá ocultar.

## D-032 · Choppa, el espíritu de luz (paso 08.1)
- El asistente se llama **Choppa** y vive como un avatar flotante sobre todas
  las pestañas: un espíritu de luz original dibujado con SwiftUI (degradados
  radiales, núcleo, borde de luz y reflejo para simular volumen).
- Estados: tranquilo (respira), pensando (su luz gira), contento (al terminar
  un resumen o añadir un plan) y con sueño (de 23:00 a 6:00). Nunca triste ni
  enfadado, coherente con el tono sin culpa de LifeOS.
- Se arrastra y se acomoda en la esquina más cercana, que se recuerda. Las
  esquinas dejan libres el título y la barra de pestañas.
- Al tocarlo abre su panel (resumen y plan). Sustituye a la tarjeta del
  dashboard; el resumen ya no se corta (sin selección de texto en la lista).
- No aparece sin cuenta configurada ni en las pruebas de interfaz. Se puede
  ocultar en Ajustes → Asistente. Respeta "Reducir movimiento" y tiene
  etiqueta de VoiceOver.
- Siguiente (08.2): conversación con Choppa, especializado en LifeOS. Podrá
  proponer crear tareas, planificar bloques, marcar hábitos y registrar el
  check-in, siempre con confirmación. La conversación se guarda solo en el
  iPhone hasta que el usuario la borre.

## D-033 · Choppa es un osito (paso 08.1.3)
- Choppa pasa de espíritu de luz a un **osito café chocolate con gorrito de
  lana turquesa** (el color de LifeOS), con puño de lana a rayas y pompón crema.
  Diseño original: no se basa en ningún personaje existente.
- Sin halo ni brillo: volumen suave con degradados y contorno de caricatura.
- Ojos con parte blanca fija y pupila que se mueve dentro (la mirada nunca
  desplaza el ojo completo).
- Estados: tranquilo (respira, inclina la cabeza, mece el pompón), pensando
  (tres puntitos y mirada hacia arriba), contento (ojos sonrientes y boca
  abierta) y con sueño (ojos cerrados y una "z").
- `ChoppaAvatarView` sustituye a `LightSpiritView`; el resto (arrastre,
  esquinas, panel, ajustes) no cambia.

## D-034 · Choppa vuelve a ser el espíritu de luz (paso 08.1.5)
- Tras probar el osito en dos estilos, se vuelve al diseño inicial de D-032:
  el espíritu de luz turquesa con carita sonriente. D-033 queda sin efecto.
- `LightSpiritView` vuelve a ser la vista del avatar; `ChoppaAvatarView` se retira.

## D-035 · Conversación con Choppa (paso 08.2)
- Acción `chat` de la Edge Function: Claude responde con una herramienta
  obligatoria (`respond`) que trae el texto y hasta 4 acciones propuestas. Su
  instrucción de sistema lo especializa en LifeOS (funciones de cada pantalla)
  y en el día del usuario (contexto mínimo de D-028, nunca notas).
- Acciones posibles: crear tarea, añadir un bloque a la agenda de hoy, marcar un
  hábito pendiente y registrar el check-in. La función descarta las imposibles
  (tareas o hábitos inexistentes, horas o niveles inválidos); la app las
  resuelve (`ChatActionResolver`) y, al aplicar, las valida otra vez con las
  reglas de siempre (por ejemplo, `PlanProposalValidator` para los bloques).
- Nada se aplica sin pulsar **Aplicar**, y cada tarjeta se aplica una sola vez.
  El check-in parte del de hoy si existe, para conservar la nota.
- Se envían como contexto solo los últimos 12 mensajes (máximo 1000
  caracteres cada uno). Si el usuario expresa una crisis, Choppa responde con
  empatía, no propone acciones y recomienda pedir ayuda (911 o Línea de la Vida).
- La conversación se guarda solo en el iPhone (`FileChatStore`, archivo con
  protección de datos, máximo 200 mensajes) hasta que el usuario la borra.
- El límite diario sube de 20 a 50 consultas (cada mensaje cuenta como una).

## D-036 · Estilo de documento (paso 09.1)
- LifeOS adopta un estilo propio de documento minimalista: cada pantalla es
  una página con título grande en tipografía serif del sistema (respeta el
  tamaño de texto del usuario), secciones con emoji y listas limpias en lugar
  de tarjetas.
- Piezas comunes en `Core/DesignSystem/DocumentStyle.swift`: `PageTitle`,
  `PageSectionHeader`, `DocumentCheckbox` (casillas cuadradas), `AddRowButton`
  ("+ Nueva tarea") y `.pageRow()` (filas sin separador ni fondo).
- La página Hoy queda: título con saludo y fecha, resumen, Tareas (con
  "Completadas" plegable y fila para añadir), Agenda, Hábitos y Cómo estás.
- Plan: 09.2 emojis como iconos de proyectos y hábitos; 09.3 el mismo estilo en
  el resto de pantallas; 09.4 botón para crear cualquier cosa y secciones de
  Hoy configurables.

## D-037 · Se vuelve al estilo de tarjetas (paso 09.1.1)
- El estilo de documento de D-036 no convenció: la pantalla Hoy vuelve a sus
  tarjetas y D-036 queda sin efecto (`DocumentStyle.swift` se retira).
- Siguiente: mejorar la experiencia de uso (orden, acciones rápidas, botones)
  manteniendo el estilo visual de tarjetas. Choppa no cambia.

## D-038 · Experiencia de la pantalla Hoy (paso 09.2)
- Se mantiene el estilo de tarjetas; cambia cómo se usa la pantalla.
- **Acciones rápidas** bajo la fecha: Tarea, Bloque (siempre para hoy),
  Hábito, Check-in y Choppa (solo si el asistente está disponible; abre su
  panel). Botones redondos que se encogen al pulsarlos.
- **Ahora toca**: una sola sugerencia con un botón grande (`FocusPlanner`,
  lógica pura). Prioridad: bloque en curso; bloque que empieza en 30 min o
  menos; de noche, el check-in si falta; tareas que quedaron de antes; tareas
  que vencen hoy; de noche, hábitos pendientes; tareas de prioridad alta;
  hábitos; cualquier tarea; y si no queda nada, "Todo en orden".
- **Tarjetas según la hora** (`DashboardLayout`, con las franjas del saludo):
  mañana agenda primero; tarde tareas; noche bienestar y hábitos.
- **Completar se siente bien**: rebote de la casilla, vibración (también en
  hábitos) y un mensaje breve y positivo que desaparece a los 2 segundos;
  "¡Día completado!" si ya no queda nada.
- Choppa no cambia: el estado de su panel pasa a `RootView` para poder abrirlo
  desde las acciones rápidas.
