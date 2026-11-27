-- LifeOS · Migración: límite diario de consultas al asistente (paso 03.4).
--
-- Aplicar UNA sola vez en el editor SQL de Supabase. Ver docs/ASSISTANT.md y D-029.
--
-- * assistant_usage cuenta las consultas de cada usuario por día (UTC).
-- * Nadie puede leerla ni escribirla directamente: RLS activado y sin políticas.
-- * La única vía es consume_assistant_quota(), que suma una consulta al usuario
--   autenticado y devuelve cuántas lleva hoy, o NULL si ya alcanzó el límite.
-- * El límite (20) debe coincidir con DAILY_LIMIT de la Edge Function.

begin;

create table public.assistant_usage (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  request_count integer not null default 0 check (request_count >= 0),
  primary key (user_id, day)
);

alter table public.assistant_usage enable row level security;
revoke all on table public.assistant_usage from anon, authenticated;

create or replace function public.consume_assistant_quota()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  daily_limit constant integer := 20;
  uid uuid := auth.uid();
  used integer;
begin
  if uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;

  insert into public.assistant_usage as u (user_id, day, request_count)
  values (uid, (now() at time zone 'utc')::date, 1)
  on conflict (user_id, day) do update
    set request_count = u.request_count + 1
    where u.request_count < daily_limit
  returning u.request_count into used;

  -- Si ya estaba en el límite, el UPDATE no afecta filas y used queda NULL.
  return used;
end;
$$;

revoke all on function public.consume_assistant_quota() from public, anon;
grant execute on function public.consume_assistant_quota() to authenticated;

commit;
