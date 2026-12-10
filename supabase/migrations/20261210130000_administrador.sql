-- Administrador: una cuenta que ve todas las cuentas y les cambia el plan (gratis o pagada) desde la app.
-- Quién es administrador se guarda en la tabla "admins"; nadie la puede leer ni cambiar desde la app.
-- Para agregar uno: en SQL Editor, insert into public.admins (user_id) values ('<User UID de Authentication → Users>');
-- Requiere 20261210120000_plan_gratis.sql. Se puede ejecutar más de una vez.

create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  creado  timestamptz not null default now()
);
alter table public.admins enable row level security;
revoke all on public.admins from anon, authenticated;

create or replace function public.es_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.admins a where a.user_id = auth.uid()) $$;
revoke all on function public.es_admin() from public, anon;
grant execute on function public.es_admin() to authenticated;

-- El administrador no tiene límite de vehículos.
create or replace function public.limite_vehiculos(u uuid)
returns integer language sql stable security definer set search_path = ''
as $$
  select case when exists (
    select 1 from public.planes p
    where p.user_id = u and (p.pagado_hasta is null or p.pagado_hasta >= current_date)
  ) or exists (select 1 from public.admins a where a.user_id = u) then null else 1 end
$$;
revoke all on function public.limite_vehiculos(uuid) from public, anon, authenticated;

-- Lista de cuentas (solo administrador)
drop function if exists public.admin_cuentas();
create function public.admin_cuentas()
returns table (user_id uuid, email text, creada timestamptz, ultimo_acceso timestamptz, vehiculos integer,
               pagado_hasta date, pagada boolean, nota text, admin boolean)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.es_admin() then raise exception 'solo_admin'; end if;
  return query
    select u.id, u.email::text, u.created_at, u.last_sign_in_at,
           coalesce(public.cuantos_vehiculos(f.datos), 0),
           p.pagado_hasta,
           p.user_id is not null and (p.pagado_hasta is null or p.pagado_hasta >= current_date),
           p.nota,
           exists (select 1 from public.admins a where a.user_id = u.id)
    from auth.users u
    left join public.flotas f on f.user_id = u.id
    left join public.planes p on p.user_id = u.id
    order by u.created_at;
end $$;
revoke all on function public.admin_cuentas() from public, anon;
grant execute on function public.admin_cuentas() to authenticated;

-- Cambiar el plan de una cuenta (solo administrador). pagada = false la deja gratis.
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
end $$;
revoke all on function public.admin_fijar_plan(uuid, boolean, date, text) from public, anon;
grant execute on function public.admin_fijar_plan(uuid, boolean, date, text) to authenticated;
