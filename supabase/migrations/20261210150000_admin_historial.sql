-- Historial de cambios de plan: cada vez que el administrador pasa una cuenta a pagada o a gratis queda anotado
-- cuándo, cómo quedó, hasta cuándo, la nota y quién lo hizo. La vista de administración lo muestra en la ficha de la cuenta.
-- Requiere 20261210130000_administrador.sql. Se puede ejecutar más de una vez.

create table if not exists public.planes_historial (
  id      bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  cuando  timestamptz not null default now(),
  pagada  boolean not null,
  hasta   date,
  nota    text,
  por     uuid references auth.users (id) on delete set null
);
create index if not exists planes_historial_user on public.planes_historial (user_id, cuando desc);
alter table public.planes_historial enable row level security;
revoke all on public.planes_historial from anon, authenticated;

create or replace function public.admin_fijar_plan(u uuid, pagada boolean, hasta date default null, texto text default null)
returns void language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not public.es_admin() then raise exception 'solo_admin'; end if;
  if pagada then
    insert into public.planes (user_id, pagado_hasta, nota) values (u, hasta, nullif(trim(texto), ''))
    on conflict (user_id) do update set pagado_hasta = excluded.pagado_hasta, nota = excluded.nota;
  else
    delete from public.planes where user_id = u;
  end if;
  insert into public.planes_historial (user_id, pagada, hasta, nota, por)
  values (u, pagada, case when pagada then hasta end, case when pagada then nullif(trim(texto), '') end, auth.uid());
end $$;
revoke all on function public.admin_fijar_plan(uuid, boolean, date, text) from public, anon;
grant execute on function public.admin_fijar_plan(uuid, boolean, date, text) to authenticated;

drop function if exists public.admin_historial(uuid);
create function public.admin_historial(u uuid)
returns table (cuando timestamptz, pagada boolean, hasta date, nota text, por text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.es_admin() then raise exception 'solo_admin'; end if;
  return query
    select h.cuando, h.pagada, h.hasta, h.nota, a.email::text
    from public.planes_historial h left join auth.users a on a.id = h.por
    where h.user_id = u
    order by h.cuando desc
    limit 50;
end $$;
revoke all on function public.admin_historial(uuid) from public, anon;
grant execute on function public.admin_historial(uuid) to authenticated;
