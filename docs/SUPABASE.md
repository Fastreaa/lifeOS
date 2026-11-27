# Supabase · Configuración (etapa 03)

Guía para crear y preparar el backend de LifeOS. No requiere instalar nada:
todo se hace desde el navegador. Decisiones: D-023 y D-024.

## Reglas de credenciales

- **Nunca** pegues claves en el chat, en el código ni en commits.
- La **service role key / secret key** de Supabase **nunca** se usa en la app.
- En un equipo compartido: no guardes la contraseña en el navegador y cierra
  sesión al terminar.
- Si una clave secreta se expone por error: revócala y genera otra en el panel.

## 1. Crear la cuenta y el proyecto

1. Entra en https://supabase.com y crea una cuenta con tu correo personal.
2. **New project**:
   - Name: `lifeos`
   - Database password: genera una segura y guárdala en un gestor de
     contraseñas (no en el iMac). La app no la necesita.
   - Region: la más cercana a ti (por ejemplo, una de Estados Unidos si
     estás en México).
   - Plan: Free.
3. Espera a que el proyecto termine de crearse (uno o dos minutos).

Nota del plan gratuito: un proyecto sin actividad durante un tiempo se pausa.
Se reactiva desde el panel con un clic.

## 2. Aplicar la migración inicial

1. Panel del proyecto → **SQL Editor** → **New query**.
2. Copia todo el contenido de
   `supabase/migrations/20261111000000_initial_schema.sql` y pégalo.
3. Pulsa **Run**. Debe terminar con "Success. No rows returned".
4. Comprueba en **Table Editor** que existen `profiles`, `projects` y `tasks`,
   y que cada una muestra el candado de **RLS enabled**.

Aplica la migración una sola vez. Si la ejecutas dos veces, fallará con
"already exists": no pasa nada, la primera ya quedó aplicada.

## 3. Comprobar RLS (obligatorio antes de conectar la app)

En el SQL Editor, ejecuta cada archivo de `supabase/tests/` en una consulta
nueva y en este orden:

| Archivo | Resultado esperado |
|---|---|
| `rls_check_1_isolation.sql` | Una fila: `0 · 0 · 0 · 1` |
| `rls_check_2_impersonation.sql` | Un ERROR: `new row violates row-level security policy` |
| `rls_check_3_cleanup.sql` | Una fila: `0` |

Si el resultado no coincide, **no conectes la app**: copia el mensaje y
revísalo antes de seguir.

## 4. Activar el inicio de sesión con correo y contraseña

1. **Authentication → Sign In / Providers → Email**: debe estar activado.
2. Desactiva **Confirm email** y guarda.

LifeOS no envía correos (D-026): así no hace falta configurar un servidor de
correo (SMTP). En el plan gratuito, Supabase no permite editar las plantillas
de correo sin SMTP propio, y sus plantillas por defecto solo traen un enlace.

Si algún día se quiere confirmar el correo (por ejemplo, con más usuarios),
habrá que configurar SMTP propio (Resend, Gmail…) y volver a activar
**Confirm email**.

## 5. Datos que necesitará la app (en el paso 03.2, no ahora)

En **Project Settings → API** (o **API Keys**) están:

- **Project URL**
- **Clave pública**: `anon` o `publishable`

Son públicas por diseño (los datos los protege RLS), pero aun así se guardan
en un archivo que Git ignora. Configúralas con el script de la sección 7.

## 6. Añadir el SDK de Supabase en Xcode (una sola vez)

1. Abre `LifeOS.xcodeproj`.
2. **File → Add Package Dependencies…**
3. En el buscador (arriba a la derecha) pega:
   `https://github.com/supabase/supabase-swift`
4. Dependency Rule: **Up to Next Major Version** (lo que propone por defecto).
5. **Add Package** y espera a que descargue.
6. En la lista de productos, marca **Supabase** con destino **LifeOS**. Deja
   los demás en **None**. Pulsa **Add Package**.

## 7. Configurar la app

    bash scripts/configurar_supabase.sh

Pide la Project URL y la clave pública (no se ve al escribirla), comprueba que
no sea una clave secreta y crea `LifeOS/Resources/Supabase.plist`, que Git
ignora. Sin ese archivo, LifeOS funciona en modo solo local.

## 8. Sincronización (paso 03.3)

No hay nada que configurar. Con la sesión iniciada, LifeOS sincroniza tareas,
proyectos y perfil al abrir la app, al volver a ella, al pasarla a segundo
plano y con **Ajustes → Cuenta → Sincronizar ahora**.

Para comprobarlo: en el panel, **Table Editor → tasks** muestra tus tareas
(una fila por tarea, con `deleted_at` si la borraste). RLS garantiza que cada
usuario solo ve las suyas.

Límites de la versión 1 (D-027):

- Si el mismo registro cambia en dos dispositivos, gana el `updated_at` más
  reciente: depende de que los relojes estén bien ajustados.
- Un dispositivo, una cuenta: si inicias sesión con otra cuenta en el mismo
  iPhone, sus datos locales se subirían a esa otra cuenta.
- Hábitos, agenda y bienestar todavía no se sincronizan.
