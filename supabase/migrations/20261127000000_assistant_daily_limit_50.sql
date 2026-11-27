-- LifeOS · Migración: el límite diario del asistente pasa de 20 a 50 (paso 08.2).
--
-- La conversación con Choppa consume una consulta por mensaje, así que el
-- límite de 20 se quedaba corto. Debe coincidir con DAILY_LIMIT de la Edge
-- Function. Aplicar UNA vez en el editor SQL de Supabase. Ver D-035.

begin;

create or replace function public.consume_assistant_quota()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  daily_limit constant integer := 50;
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

  return used;
end;
$$;

revoke all on function public.consume_assistant_quota() from public, anon;
grant execute on function public.consume_assistant_quota() to authenticated;

commit;
