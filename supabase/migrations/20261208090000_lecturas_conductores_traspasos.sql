-- Mejoras: historial de lecturas de la tarjeta, enlace para que el conductor suba documentos y traspaso del vehículo.
-- Pegar completo en Supabase → SQL Editor → Run, después de los dos archivos anteriores. Se puede ejecutar más de una vez.

------------------------------------------------------------------------------------------------
-- 1) Historial de lecturas: cada vez que alguien abre el enlace público (la tarjeta NFC) queda la hora.
--    No se guarda IP ni ubicación: solo cuándo. Máximo una lectura por minuto y 500 por enlace.
------------------------------------------------------------------------------------------------
create table if not exists public.lecturas (
  id      bigint generated always as identity primary key,
  token   text not null references public.publicaciones (token) on delete cascade,
  momento timestamptz not null default now()
);
create index if not exists lecturas_token_momento on public.lecturas (token, momento desc);
alter table public.lecturas enable row level security;
drop policy if exists "ver las de mis enlaces" on public.lecturas;
create policy "ver las de mis enlaces" on public.lecturas for select to authenticated
  using (exists (select 1 from public.publicaciones p where p.token = lecturas.token and p.user_id = (select auth.uid())));
grant select on public.lecturas to authenticated;
revoke all on public.lecturas from anon;

-- ver_vehiculo ahora también anota la lectura (por eso deja de ser "stable")
drop function if exists public.ver_vehiculo(text);
create function public.ver_vehiculo(t text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare r jsonb;
begin
  select p.datos || jsonb_build_object('actualizado', p.actualizado) into r
  from public.publicaciones p where p.token = t;
  if r is null then return null; end if;
  if not exists (select 1 from public.lecturas l where l.token = t and l.momento > now() - interval '1 minute') then
    insert into public.lecturas (token) values (t);
    delete from public.lecturas where id in (
      select id from public.lecturas where token = t order by momento desc offset 500);
  end if;
  return r;
end $$;
revoke all on function public.ver_vehiculo(text) from public;
grant execute on function public.ver_vehiculo(text) to anon, authenticated;

------------------------------------------------------------------------------------------------
-- 2) Enlace del conductor: quien tiene el enlace puede MANDAR documentos de ese vehículo (no ver ni borrar nada).
--    Lo enviado queda en una bandeja hasta que el dueño lo acepta o lo rechaza en la app.
------------------------------------------------------------------------------------------------
create table if not exists public.enlaces_conductor (
  token       text primary key check (token ~ '^[A-Za-z0-9_-]{20,64}$'),
  user_id     uuid not null references auth.users (id) on delete cascade,
  vehiculo_id text not null,
  patente     text not null,
  nombre      text not null default '',
  creado      timestamptz not null default now()
);
create index if not exists enlaces_conductor_user on public.enlaces_conductor (user_id);
alter table public.enlaces_conductor enable row level security;
drop policy if exists "enlaces conductor: los propios" on public.enlaces_conductor;
create policy "enlaces conductor: los propios" on public.enlaces_conductor for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
grant select, insert, update, delete on public.enlaces_conductor to authenticated;
revoke all on public.enlaces_conductor from anon;

create table if not exists public.envios (
  id          uuid primary key default gen_random_uuid(),
  token       text not null references public.enlaces_conductor (token) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  vehiculo_id text not null,
  tipo        text not null check (tipo in ('permiso','soap','revision','padron','seguro','otro')),
  nombre      text not null default '' check (length(nombre) <= 80),
  emision     date,
  vence       date,
  numero      text not null default '' check (length(numero) <= 60),
  emisor      text not null default '' check (length(emisor) <= 80),
  nota        text not null default '' check (length(nota) <= 300),
  quien       text not null default '' check (length(quien) <= 80),
  archivos    jsonb not null default '[]'::jsonb,
  creado      timestamptz not null default now()
);
create index if not exists envios_user on public.envios (user_id);
alter table public.envios enable row level security;
drop policy if exists "envios: ver los propios" on public.envios;
drop policy if exists "envios: borrar los propios" on public.envios;
create policy "envios: ver los propios" on public.envios for select to authenticated using ((select auth.uid()) = user_id);
create policy "envios: borrar los propios" on public.envios for delete to authenticated using ((select auth.uid()) = user_id);
grant select, delete on public.envios to authenticated;
revoke all on public.envios from anon;

create or replace function public.enlace_conductor_valido(t text)
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.enlaces_conductor e where e.token = t) $$;
revoke all on function public.enlace_conductor_valido(text) from public;
grant execute on function public.enlace_conductor_valido(text) to anon, authenticated;

-- lo que ve el conductor al abrir su enlace: solo la patente y la descripción
create or replace function public.datos_envio(t text)
returns jsonb language sql stable security definer set search_path = ''
as $$ select jsonb_build_object('patente', e.patente, 'nombre', e.nombre) from public.enlaces_conductor e where e.token = t $$;
revoke all on function public.datos_envio(text) from public;
grant execute on function public.datos_envio(text) to anon, authenticated;

-- mandar un documento: los archivos ya tienen que estar subidos en documentos-entrantes/<token>/<id>
create or replace function public.enviar_documento(t text, d jsonb)
returns uuid language plpgsql volatile security definer set search_path = ''
as $$
declare e public.enlaces_conductor; a jsonb; arch jsonb := '[]'::jsonb; nuevo uuid;
begin
  select * into e from public.enlaces_conductor where token = t;
  if not found then raise exception 'enlace no existe'; end if;
  if (select count(*) from public.envios where token = t) >= 20 then raise exception 'bandeja llena'; end if;
  if jsonb_typeof(d->'archivos') <> 'array' or jsonb_array_length(d->'archivos') not between 1 and 6 then raise exception 'archivos'; end if;
  for a in select * from jsonb_array_elements(d->'archivos') loop
    if coalesce(a->>'id', '') !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'archivo'; end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'documentos-entrantes' and o.name = t || '/' || (a->>'id')) then
      raise exception 'archivo no subido';
    end if;
    arch := arch || jsonb_build_array(jsonb_build_object('id', a->>'id', 'nombre', left(coalesce(a->>'nombre', 'archivo'), 160),
      'mime', left(coalesce(a->>'mime', ''), 80), 'tam', coalesce((a->>'tam')::bigint, 0)));
  end loop;
  insert into public.envios (token, user_id, vehiculo_id, tipo, nombre, emision, vence, numero, emisor, nota, quien, archivos)
  values (t, e.user_id, e.vehiculo_id, coalesce(d->>'tipo', 'otro'), left(coalesce(d->>'nombre', ''), 80),
    nullif(d->>'emision', '')::date, nullif(d->>'vence', '')::date, left(coalesce(d->>'numero', ''), 60),
    left(coalesce(d->>'emisor', ''), 80), left(coalesce(d->>'nota', ''), 300), left(coalesce(d->>'quien', ''), 80), arch)
  returning id into nuevo;
  return nuevo;
end $$;
revoke all on function public.enviar_documento(text, jsonb) from public;
grant execute on function public.enviar_documento(text, jsonb) to anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documentos-entrantes', 'documentos-entrantes', false, 15728640,
        array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif','application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "entrantes: subir con enlace" on storage.objects;
drop policy if exists "entrantes: ver los propios" on storage.objects;
drop policy if exists "entrantes: borrar los propios" on storage.objects;
create policy "entrantes: subir con enlace" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'documentos-entrantes' and public.enlace_conductor_valido((storage.foldername(name))[1]));
create policy "entrantes: ver los propios" on storage.objects for select to authenticated
  using (bucket_id = 'documentos-entrantes' and exists (select 1 from public.enlaces_conductor e where e.token = (storage.foldername(name))[1] and e.user_id = (select auth.uid())));
create policy "entrantes: borrar los propios" on storage.objects for delete to authenticated
  using (bucket_id = 'documentos-entrantes' and exists (select 1 from public.enlaces_conductor e where e.token = (storage.foldername(name))[1] and e.user_id = (select auth.uid())));

------------------------------------------------------------------------------------------------
-- 3) Traspaso: el dueño genera un código; el comprador lo escribe en su cuenta y recibe el vehículo con sus
--    documentos y archivos. La tarjeta NFC sigue funcionando: el enlace pasa a la cuenta del comprador.
------------------------------------------------------------------------------------------------
create table if not exists public.traspasos (
  codigo      text primary key check (codigo ~ '^[A-Z0-9]{12}$'),
  user_id     uuid not null references auth.users (id) on delete cascade,
  vehiculo_id text not null,
  patente     text not null,
  datos       jsonb not null,
  token_pub   text,
  creado      timestamptz not null default now(),
  expira      timestamptz not null default now() + interval '30 days',
  receptor    uuid references auth.users (id) on delete set null,
  tomado      timestamptz
);
create index if not exists traspasos_user on public.traspasos (user_id);
alter table public.traspasos enable row level security;
drop policy if exists "traspasos: ver" on public.traspasos;
drop policy if exists "traspasos: crear" on public.traspasos;
drop policy if exists "traspasos: borrar" on public.traspasos;
create policy "traspasos: ver" on public.traspasos for select to authenticated
  using ((select auth.uid()) = user_id or (select auth.uid()) = receptor);
create policy "traspasos: crear" on public.traspasos for insert to authenticated
  with check ((select auth.uid()) = user_id and receptor is null and tomado is null);
create policy "traspasos: borrar" on public.traspasos for delete to authenticated
  using ((select auth.uid()) = user_id or (select auth.uid()) = receptor);
grant select, insert, delete on public.traspasos to authenticated;
revoke all on public.traspasos from anon;

create or replace function public.tomar_traspaso(c text)
returns jsonb language plpgsql volatile security definer set search_path = ''
as $$
declare r public.traspasos; yo uuid := auth.uid();
begin
  if yo is null then raise exception 'sin sesion'; end if;
  select * into r from public.traspasos where codigo = upper(c) for update;
  if not found or r.expira < now() then return null; end if;
  if r.user_id = yo then raise exception 'es tuyo'; end if;
  if r.receptor is not null and r.receptor <> yo then return null; end if;
  update public.traspasos set receptor = yo, tomado = coalesce(tomado, now()) where codigo = r.codigo;
  if r.token_pub is not null then
    update public.publicaciones set user_id = yo where token = r.token_pub and user_id = r.user_id;
    delete from public.lecturas where token = r.token_pub;
  end if;
  return r.datos || jsonb_build_object('codigo', r.codigo, 'token_pub', r.token_pub);
end $$;
revoke all on function public.tomar_traspaso(text) from public;
grant execute on function public.tomar_traspaso(text) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('traspasos', 'traspasos', false, 15728640,
        array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif','application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "traspasos: subir el que vende" on storage.objects;
drop policy if exists "traspasos: ver vendedor o comprador" on storage.objects;
drop policy if exists "traspasos: borrar vendedor o comprador" on storage.objects;
create policy "traspasos: subir el que vende" on storage.objects for insert to authenticated
  with check (bucket_id = 'traspasos' and exists (select 1 from public.traspasos x where x.codigo = (storage.foldername(name))[1] and x.user_id = (select auth.uid())));
create policy "traspasos: ver vendedor o comprador" on storage.objects for select to authenticated
  using (bucket_id = 'traspasos' and exists (select 1 from public.traspasos x where x.codigo = (storage.foldername(name))[1] and (x.user_id = (select auth.uid()) or x.receptor = (select auth.uid()))));
create policy "traspasos: borrar vendedor o comprador" on storage.objects for delete to authenticated
  using (bucket_id = 'traspasos' and exists (select 1 from public.traspasos x where x.codigo = (storage.foldername(name))[1] and (x.user_id = (select auth.uid()) or x.receptor = (select auth.uid()))));
