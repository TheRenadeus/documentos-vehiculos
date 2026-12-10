-- Más información de cada cuenta para el administrador: cómo entra, si confirmó el correo, patentes, documentos
-- (vencidos y por vencer en 30 días), archivos y espacio usado, enlaces NFC y sus lecturas, último cambio y avisos por correo.
-- Requiere 20261209120000_avisos_correo.sql, 20261210120000_plan_gratis.sql y 20261210130000_administrador.sql.
-- Se puede ejecutar más de una vez.

drop function if exists public.admin_cuentas();
create function public.admin_cuentas()
returns table (
  user_id uuid, email text, creada timestamptz, ultimo_acceso timestamptz, proveedor text, confirmado boolean,
  vehiculos integer, patentes text[], documentos integer, vencidos integer, por_vencer integer,
  archivos integer, espacio bigint, enlaces integer, lecturas_30 integer, ultima_lectura timestamptz,
  ultimo_cambio timestamptz, avisos_correo boolean,
  pagado_hasta date, pagada boolean, nota text, admin boolean)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.es_admin() then raise exception 'solo_admin'; end if;
  return query
    select u.id, u.email::text, u.created_at, u.last_sign_in_at,
           coalesce(u.raw_app_meta_data ->> 'provider', 'email'),
           u.email_confirmed_at is not null,
           coalesce(public.cuantos_vehiculos(f.datos), 0),
           coalesce((select array_agg(v ->> 'patente' order by v ->> 'patente')
                     from jsonb_array_elements(case when jsonb_typeof(f.datos -> 'vehiculos') = 'array' then f.datos -> 'vehiculos' else '[]'::jsonb end) v), '{}'),
           coalesce((select sum(case when jsonb_typeof(v -> 'docs') = 'array' then jsonb_array_length(v -> 'docs') else 0 end)::integer
                     from jsonb_array_elements(case when jsonb_typeof(f.datos -> 'vehiculos') = 'array' then f.datos -> 'vehiculos' else '[]'::jsonb end) v), 0),
           coalesce((select count(*)::integer from public._av_documentos(f.datos, current_date) d where d.dias < 0), 0),
           coalesce((select count(*)::integer from public._av_documentos(f.datos, current_date) d where d.dias between 0 and 30), 0),
           (select count(*)::integer from storage.objects o
             where o.bucket_id = 'documentos-vehiculos' and (storage.foldername(o.name))[1] = u.id::text),
           (select coalesce(sum((o.metadata ->> 'size')::bigint), 0)::bigint from storage.objects o
             where o.bucket_id = 'documentos-vehiculos' and (storage.foldername(o.name))[1] = u.id::text),
           (select count(*)::integer from public.publicaciones p2 where p2.user_id = u.id),
           (select count(*)::integer from public.lecturas l join public.publicaciones p3 on p3.token = l.token
             where p3.user_id = u.id and l.momento > now() - interval '30 days'),
           (select max(l.momento) from public.lecturas l join public.publicaciones p4 on p4.token = l.token where p4.user_id = u.id),
           f.actualizado,
           coalesce((select ap.correo from public.avisos_preferencias ap where ap.user_id = u.id), true),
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
