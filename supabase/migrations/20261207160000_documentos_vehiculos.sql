-- Documentos de vehículos: tabla "flotas" (datos de cada cuenta) y bucket privado "documentos-vehiculos" (fotos y PDF).
-- Se aplica sola con la integración de Supabase con GitHub al llegar a main.
-- También se puede pegar completo en Supabase → SQL Editor → Run (se puede ejecutar más de una vez).

-- 1) Datos: un documento JSON por cuenta
create table if not exists public.flotas (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  datos       jsonb not null,
  version     integer not null default 1,
  actualizado timestamptz not null default now()
);

alter table public.flotas enable row level security;

drop policy if exists "ver la propia" on public.flotas;
drop policy if exists "crear la propia" on public.flotas;
drop policy if exists "cambiar la propia" on public.flotas;
drop policy if exists "borrar la propia" on public.flotas;

create policy "ver la propia" on public.flotas
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "crear la propia" on public.flotas
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "cambiar la propia" on public.flotas
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "borrar la propia" on public.flotas
  for delete to authenticated using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.flotas to authenticated;
revoke all on public.flotas from anon;

-- 2) Archivos: bucket privado, máximo 15 MB por archivo, solo fotos y PDF.
--    Cada cuenta solo puede tocar su carpeta: documentos-vehiculos/<id de la cuenta>/...
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documentos-vehiculos', 'documentos-vehiculos', false, 15728640,
        array['image/jpeg','image/png','image/webp','image/gif','image/heic','image/heif','application/pdf'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "docs vehiculos: ver los propios" on storage.objects;
drop policy if exists "docs vehiculos: subir los propios" on storage.objects;
drop policy if exists "docs vehiculos: cambiar los propios" on storage.objects;
drop policy if exists "docs vehiculos: borrar los propios" on storage.objects;

create policy "docs vehiculos: ver los propios" on storage.objects
  for select to authenticated
  using (bucket_id = 'documentos-vehiculos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "docs vehiculos: subir los propios" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documentos-vehiculos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "docs vehiculos: cambiar los propios" on storage.objects
  for update to authenticated
  using (bucket_id = 'documentos-vehiculos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'documentos-vehiculos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "docs vehiculos: borrar los propios" on storage.objects
  for delete to authenticated
  using (bucket_id = 'documentos-vehiculos' and (storage.foldername(name))[1] = (select auth.uid())::text);
