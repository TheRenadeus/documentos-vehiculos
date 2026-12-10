-- Versión gratis: 1 vehículo por cuenta. Las cuentas pagadas no tienen límite (como antes).
-- Una cuenta es pagada si tiene una fila en "planes" con pagado_hasta vacío (sin vencimiento) o desde hoy en adelante.
-- Las filas las agrega el dueño de la app en Supabase → Table Editor → planes; cada usuario solo puede leer la suya.
-- Se puede ejecutar más de una vez.

-- 1) Cuentas pagadas
create table if not exists public.planes (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  pagado_hasta date,
  nota         text,
  creado       timestamptz not null default now()
);
comment on table public.planes is 'Cuentas pagadas: sin límite de vehículos mientras pagado_hasta esté vacío o no haya pasado.';

alter table public.planes enable row level security;
drop policy if exists "planes: ver el propio" on public.planes;
create policy "planes: ver el propio" on public.planes
  for select to authenticated using ((select auth.uid()) = user_id);
grant select on public.planes to authenticated;
revoke insert, update, delete on public.planes from authenticated;
revoke all on public.planes from anon;

-- 2) Límite de la cuenta: null = sin límite (pagada), 1 = gratis
create or replace function public.limite_vehiculos(u uuid)
returns integer language sql stable security definer set search_path = ''
as $$
  select case when exists (
    select 1 from public.planes p
    where p.user_id = u and (p.pagado_hasta is null or p.pagado_hasta >= current_date)
  ) then null else 1 end
$$;
revoke all on function public.limite_vehiculos(uuid) from public, anon, authenticated;

create or replace function public.cuantos_vehiculos(d jsonb)
returns integer language sql immutable set search_path = ''
as $$
  select case when jsonb_typeof(d -> 'vehiculos') = 'array' then jsonb_array_length(d -> 'vehiculos') else 0 end
$$;

-- 3) Al guardar: una cuenta gratis no puede pasar de 1 vehículo.
--    Si ya tenía más antes de este cambio, puede seguir usándolos, pero no sumar otros.
create or replace function public.revisar_limite_vehiculos()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare lim integer; n integer; antes integer := 0;
begin
  n := public.cuantos_vehiculos(new.datos);
  lim := public.limite_vehiculos(new.user_id);
  if lim is null or n <= lim then return new; end if;
  if tg_op = 'UPDATE' then antes := public.cuantos_vehiculos(old.datos); end if;
  if n <= antes then return new; end if;
  raise exception 'limite_gratis' using detail = 'La versión gratis es para 1 vehículo.';
end $$;
revoke all on function public.revisar_limite_vehiculos() from public, anon, authenticated;

drop trigger if exists limite_vehiculos on public.flotas;
create trigger limite_vehiculos before insert or update of datos on public.flotas
  for each row execute function public.revisar_limite_vehiculos();

-- 4) Traspaso: una cuenta gratis que ya tiene su vehículo no puede recibir otro
--    (sí puede si el vehículo que recibe ya está en su cuenta con la misma patente).
create or replace function public.tomar_traspaso(c text)
returns jsonb language plpgsql volatile security definer set search_path = ''
as $$
declare r public.traspasos; yo uuid := auth.uid(); lim integer; n integer; ya boolean;
begin
  if yo is null then raise exception 'sin sesion'; end if;
  select * into r from public.traspasos where codigo = upper(c) for update;
  if not found or r.expira < now() then return null; end if;
  if r.user_id = yo then raise exception 'es tuyo'; end if;
  if r.receptor is not null and r.receptor <> yo then return null; end if;
  lim := public.limite_vehiculos(yo);
  if lim is not null then
    select public.cuantos_vehiculos(f.datos),
           exists (select 1 from jsonb_array_elements(case when jsonb_typeof(f.datos -> 'vehiculos') = 'array' then f.datos -> 'vehiculos' else '[]'::jsonb end) x
                   where x ->> 'patente' = r.patente)
      into n, ya
      from public.flotas f where f.user_id = yo;
    if coalesce(n, 0) >= lim and not coalesce(ya, false) then raise exception 'limite_gratis'; end if;
  end if;
  update public.traspasos set receptor = yo, tomado = coalesce(tomado, now()) where codigo = r.codigo;
  if r.token_pub is not null then
    update public.publicaciones set user_id = yo where token = r.token_pub and user_id = r.user_id;
    delete from public.lecturas where token = r.token_pub;
  end if;
  return r.datos || jsonb_build_object('codigo', r.codigo, 'token_pub', r.token_pub);
end $$;
revoke all on function public.tomar_traspaso(text) from public;
grant execute on function public.tomar_traspaso(text) to authenticated;
