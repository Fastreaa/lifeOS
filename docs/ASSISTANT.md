# Asistente de IA · Configuración (pasos 03.4, 03.5 y 08.2)

El asistente usa una Edge Function de Supabase que llama a la API de Claude.
La clave de Claude vive **solo** como secreto en Supabase. Decisiones: D-028
(qué datos se envían) y D-029 (diseño de la función).

## Reglas de credenciales

- La clave de Anthropic (`sk-ant-…`) nunca va en la app, el repositorio, el chat
  ni un archivo del iMac. Se pega directamente en Supabase (paso 3).
- Si se expone por error: revócala en la consola de Anthropic y crea otra.
- En un equipo compartido: cierra sesión en Anthropic y Supabase al terminar.

## 1. Cuenta y clave de Anthropic

1. En https://console.anthropic.com, revisa tus créditos.
2. Configura un **límite de gasto mensual** (Settings → Limits).
3. Crea una clave en **API Keys → Create Key** (nombre: `lifeos-supabase`).
   Cópiala: no la guardes en ningún sitio, la pegarás en el paso 3.

## 2. Aplicar la migración del límite diario

En Supabase → **SQL Editor → New query**, pega el contenido de
`supabase/migrations/20261119000000_assistant_usage.sql` y pulsa **Run**.
Para copiarlo sin abrirlo:

    pbcopy < supabase/migrations/20261119000000_assistant_usage.sql

## 3. Guardar la clave como secreto

Supabase → **Edge Functions → Secrets** (o **Project Settings → Edge
Functions**). Añade:

| Nombre | Valor |
|---|---|
| `ANTHROPIC_API_KEY` | la clave `sk-ant-…` |
| `ANTHROPIC_MODEL` | opcional; por defecto `claude-haiku-5-5` |

`SUPABASE_URL` y la clave pública ya están disponibles en las funciones: no
hay que añadirlas.

## 4. Desplegar la función desde el panel

1. Supabase → **Edge Functions → Deploy a new function → Via Editor**.
2. Nombre de la función: `assistant` (exactamente así).
3. Borra el código de ejemplo y pega `supabase/functions/assistant/index.ts`:

       pbcopy < supabase/functions/assistant/index.ts

4. Pulsa **Deploy**. Deja activada la verificación de JWT (**Verify JWT**).

## 5. Probar desde LifeOS

Con la sesión iniciada, en **Hoy** aparece la tarjeta **Asistente**. Pulsa
**Resumir mi día**. El icono ⓘ explica qué se comparte y permite activar
"Compartir energía, ánimo y estrés".

## 6. Plan sugerido (paso 03.5)

La misma función atiende dos acciones: `daily_summary` (resumen) y `plan_day`
(propuestas de horario). Al actualizar a 03.5 hay que **volver a desplegar**
la función con el código nuevo (paso 4); la migración no cambia.

En la tarjeta **Asistente**, **Planificar** abre las propuestas. Cada una
muestra su horario, la tarea y el motivo. Las que no cumplen las reglas de la
agenda aparecen con un aviso y no se pueden marcar. **Añadir** crea en la
agenda de hoy solo los bloques marcados.

## 7. Conversación con Choppa (paso 08.2)

La función atiende una tercera acción, `chat`. Al actualizar a 08.2:

1. Aplica la migración `supabase/migrations/20261127000000_assistant_daily_limit_50.sql`
   (sube el límite diario de 20 a 50 consultas):

       pbcopy < supabase/migrations/20261127000000_assistant_daily_limit_50.sql

2. Vuelve a desplegar la función con el código nuevo (paso 4).

En el panel de Choppa, **Conversar con Choppa** abre el chat. Cada mensaje
cuenta como una consulta. Las acciones que propone (crear una tarea, añadir un
bloque, marcar un hábito o registrar el check-in) aparecen como tarjetas con
**Aplicar** y **Descartar**. La conversación se guarda solo en el iPhone y se
borra desde el menú ⋯ del chat.

## Si algo falla

Supabase → **Edge Functions → assistant → Logs**. Mensajes posibles (nunca
incluyen tus datos):

| Log | Causa |
|---|---|
| `missing configuration` | Falta el secreto `ANTHROPIC_API_KEY`. |
| `quota error` | No se aplicó la migración del paso 2. |
| `anthropic status 401` | Clave de Anthropic incorrecta o revocada. |
| `anthropic status 400` / `404` | Nombre de modelo inválido en `ANTHROPIC_MODEL`. |
| `anthropic status 429` | Límite o créditos de Anthropic agotados. |

Si **Planificar** dice que no pudo contactar al asistente pero **Resumir**
funciona, revisa que desplegaste el código de 03.5 (la versión anterior no
conoce la acción `plan_day` y responde con un error 400).

Para ver tu uso de hoy:

    select day, request_count from public.assistant_usage order by day desc;
