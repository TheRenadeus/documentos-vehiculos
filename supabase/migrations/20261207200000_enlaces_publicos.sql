-- Enlaces públicos de solo lectura por vehículo (para tarjetas NFC).
-- Pegar completo en Supabase → SQL Editor → Run, en el proyecto de documentos de vehículos.
-- Se puede ejecutar más de una vez.
--
-- Cómo funciona: cada vehículo con enlace tiene un token secreto (22 caracteres al azar).
--  * public.publicaciones guarda una copia de los documentos vigentes de ese vehículo.
--    Nadie puede listar la tabla: solo se lee con ver_vehiculo(token), sabiendo el token.
--  * El bucket público "documentos-publicos/<token>/" guarda los archivos de esos documentos.
--    Se abren solo sabiendo el token; nadie puede listar la carpeta.
--  * Solo el dueño puede crear, cambiar o borrar sus publicaciones y sus archivos.

create table if not exists public.publicaciones (
  token       text primary key check (token ~ '^[A-Za-z0-9_-]{20,64}$'),
  user_id     uuid not null references auth.users (id) on delete cascade,
  vehiculo_id text not null,
  datos       jsonb not null,
  actualizado timestamptz not null default now()
);
create index if not exists publicaciones_user_id on public.publicaciones (user_id);

alter table public.publicaciones enable row level security;

drop policy if exists "ver las propias" on public.publicaciones;
drop policy if exists "crear las propias" on public.publicaciones;
drop policy if exists "cambiar las propias" on public.publicaciones;
drop policy if exists "borrar las propias" on public.publicaciones;
create policy "ver las propias" on public.publicaciones for select to authenticated using ((select auth.uid()) = user_id);
create policy "crear las propias" on public.publicaciones for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "cambiar las propias" on public.publicaciones for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "borrar las propias" on public.publicaciones for delete to authenticated using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.publicaciones to authenticated;
revoke all on public.publicaciones from anon;

-- lectura pública, solo con el token
create or replace function public.ver_vehiculo(t text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select p.datos || jsonb_build_object('actualizado', p.actualizado)
  from public.publicaciones p
  where p.token = t;
$$;
revoke all on function public.ver_vehiculo(text) from public;
grant execute on function public.ver_vehiculo(text) to anon, authenticated;

-- archivos públicos (solo se abren conociendo el token)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documentos-publicos', 'documentos-publicos', true, 15728640,
        array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif','application/pdf'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "docs publicos: ver los propios" on storage.objects;
drop policy if exists "docs publicos: subir los propios" on storage.objects;
drop policy if exists "docs publicos: cambiar los propios" on storage.objects;
drop policy if exists "docs publicos: borrar los propios" on storage.objects;
create policy "docs publicos: ver los propios" on storage.objects for select to authenticated
  using (bucket_id = 'documentos-publicos' and exists (select 1 from public.publicaciones p where p.token = (storage.foldername(name))[1] and p.user_id = (select auth.uid())));
create policy "docs publicos: subir los propios" on storage.objects for insert to authenticated
  with check (bucket_id = 'documentos-publicos' and exists (select 1 from public.publicaciones p where p.token = (storage.foldername(name))[1] and p.user_id = (select auth.uid())));
create policy "docs publicos: cambiar los propios" on storage.objects for update to authenticated
  using (bucket_id = 'documentos-publicos' and exists (select 1 from public.publicaciones p where p.token = (storage.foldername(name))[1] and p.user_id = (select auth.uid())))
  with check (bucket_id = 'documentos-publicos' and exists (select 1 from public.publicaciones p where p.token = (storage.foldername(name))[1] and p.user_id = (select auth.uid())));
create policy "docs publicos: borrar los propios" on storage.objects for delete to authenticated
  using (bucket_id = 'documentos-publicos' and exists (select 1 from public.publicaciones p where p.token = (storage.foldername(name))[1] and p.user_id = (select auth.uid())));
