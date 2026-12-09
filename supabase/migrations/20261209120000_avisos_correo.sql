-- Avisos por correo: cada mañana se revisan los documentos de cada cuenta y se manda UN correo con lo que
-- vence en 30 días, en 7 días, mañana o ya venció. Cada aviso se manda una sola vez por documento y umbral.
--
-- Se pega completo en Supabase → SQL Editor → Run (se puede ejecutar más de una vez).
-- Después hay que darle al servidor la clave del servicio de correo (Resend o Brevo): ver supabase/CORREOS.md.
-- La clave NUNCA va en la página: queda en el Vault de Supabase y solo la lee la función de envío.

create extension if not exists pg_net;
create extension if not exists pg_cron;

-- 1) Configuración del envío (una sola fila). Nadie la puede leer desde la app.
create table if not exists public.avisos_config (
  id        integer primary key default 1 check (id = 1),
  proveedor text not null default 'resend' check (proveedor in ('resend', 'brevo')),
  remitente text not null,                      -- correo que envía, ej. avisos@midominio.cl
  nombre    text not null default 'Documentos de vehículos',
  url_app   text not null default 'https://therenadeus.github.io/documentos-vehiculos/',
  activo    boolean not null default true
);
alter table public.avisos_config enable row level security;
revoke all on public.avisos_config from anon, authenticated;

-- 2) Preferencia de cada cuenta (sin fila = sí quiere avisos)
create table if not exists public.avisos_preferencias (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  correo     boolean not null default true,
  actualizado timestamptz not null default now()
);
alter table public.avisos_preferencias enable row level security;
revoke all on public.avisos_preferencias from anon, authenticated;

-- 3) Lo ya avisado, para no repetir
create table if not exists public.avisos_enviados (
  user_id uuid not null references auth.users (id) on delete cascade,
  doc_id  text not null,
  vence   date not null,
  umbral  text not null check (umbral in ('30', '7', '1', 'vencido')),
  enviado timestamptz not null default now(),
  primary key (user_id, doc_id, vence, umbral)
);
alter table public.avisos_enviados enable row level security;
revoke all on public.avisos_enviados from anon, authenticated;

-- 4) Registro de correos enviados
create table if not exists public.avisos_log (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  enviado    timestamptz not null default now(),
  cantidad   integer not null,
  prueba     boolean not null default false,
  request_id bigint
);
create index if not exists avisos_log_user on public.avisos_log (user_id, enviado desc);
alter table public.avisos_log enable row level security;
revoke all on public.avisos_log from anon, authenticated;

-- ---------- ayudantes ----------
create or replace function public._av_esc(t text) returns text
language sql immutable set search_path = '' as $$
  select replace(replace(replace(replace(coalesce(t, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;')
$$;

create or replace function public._av_pat(p text) returns text
language sql immutable set search_path = '' as $$
  select case length(coalesce(p, ''))
    when 6 then substr(p, 1, 2) || '·' || substr(p, 3, 2) || '·' || substr(p, 5)
    when 5 then substr(p, 1, 3) || '·' || substr(p, 4)
    else coalesce(p, '') end
$$;

create or replace function public._av_fecha(d date) returns text
language sql immutable set search_path = '' as $$
  select extract(day from d)::int || ' de '
    || (array['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'])[extract(month from d)::int]
    || ' de ' || extract(year from d)::int
$$;

create or replace function public._av_estado(dias integer, tipo text) returns text
language sql immutable set search_path = '' as $$
  select case
    when dias < -1 then (case when tipo = 'revision' then 'vencida' else 'vencido' end) || ' hace ' || -dias || ' días'
    when dias = -1 then 'venció ayer'
    when dias = 0  then 'vence hoy'
    when dias = 1  then 'vence mañana'
    else 'vence en ' || dias || ' días' end
$$;

-- La versión vigente de cada documento (la que vence más tarde, igual que en la app) con fecha de vencimiento.
create or replace function public._av_documentos(p_datos jsonb, p_hoy date)
returns table (vehiculo_id text, patente text, vehiculo text, conductor text, doc_id text, tipo text, documento text, vence date, dias integer)
language sql stable set search_path = '' as $$
  with docs as (
    select v->>'id' as vehiculo_id, v->>'patente' as patente,
           coalesce(nullif(v->>'nombre', ''), 'Sin descripción') as vehiculo, nullif(v->>'conductor', '') as conductor,
           d->>'id' as doc_id, d->>'tipo' as tipo,
           case d->>'tipo'
             when 'permiso' then 'Permiso de circulación' when 'soap' then 'SOAP' when 'revision' then 'Revisión técnica'
             when 'padron' then 'Padrón (inscripción)' when 'seguro' then 'Seguro'
             else coalesce(nullif(d->>'nombre', ''), 'Otro documento') end as documento,
           case when d->>'tipo' = 'otro'
             then 'otro:' || btrim(regexp_replace(translate(lower(coalesce(d->>'nombre', '')), 'áéíóúüñàèìòù', 'aeiouunaeiou'), '\s+', ' ', 'g'))
             else d->>'tipo' end as clave,
           nullif(d->>'vence', '') as vence_txt, coalesce(d->>'emision', '') as emision, coalesce(d->>'ts', '') as ts
    from jsonb_array_elements(coalesce(p_datos->'vehiculos', '[]'::jsonb)) v
    cross join lateral jsonb_array_elements(coalesce(v->'docs', '[]'::jsonb)) d
  ), vig as (
    select *, row_number() over (partition by vehiculo_id, clave order by coalesce(vence_txt, '9999') desc, emision desc, ts desc) as n
    from docs
  )
  select vehiculo_id, patente, vehiculo, conductor, doc_id, tipo, documento, vence_txt::date, (vence_txt::date - p_hoy)
  from vig
  where n = 1 and vence_txt ~ '^\d{4}-\d{2}-\d{2}$'
$$;

-- ---------- envío ----------
-- p_solo: solo esa cuenta. p_prueba: manda lo que vence en 30 días o ya venció aunque ya se haya avisado, sin marcarlo.
create or replace function public.enviar_avisos(p_solo uuid default null, p_prueba boolean default false)
returns integer
language plpgsql security definer set search_path = '' as $$
declare
  cfg public.avisos_config;
  clave text;
  hoy date := (now() at time zone 'America/Santiago')::date;
  u record; it record;
  items jsonb; n integer; nv integer; total integer := 0;
  asunto text; filas text; texto text; html text; color text; rid bigint;
begin
  select * into cfg from public.avisos_config where id = 1;
  if cfg is null or not cfg.activo then return 0; end if;
  select decrypted_secret into clave from vault.decrypted_secrets where name = 'avisos_api_key' limit 1;
  if clave is null or clave = '' then return 0; end if;

  for u in
    select f.user_id, f.datos, au.email
    from public.flotas f
    join auth.users au on au.id = f.user_id
    left join public.avisos_preferencias p on p.user_id = f.user_id
    where au.email is not null and coalesce(p.correo, true)
      and (p_solo is null or f.user_id = p_solo)
  loop
    -- qué toca avisar hoy
    select coalesce(jsonb_agg(to_jsonb(x) order by x.dias, x.patente), '[]'::jsonb) into items
    from (
      select d.*, case when d.dias < 0 then 'vencido' when d.dias <= 1 then '1' when d.dias <= 7 then '7' else '30' end as umbral
      from public._av_documentos(u.datos, hoy) d
      where d.dias <= 30
    ) x
    where p_prueba or not exists (
      select 1 from public.avisos_enviados e
      where e.user_id = u.user_id and e.doc_id = x.doc_id and e.vence = x.vence and e.umbral = x.umbral);

    n := jsonb_array_length(items);
    if n = 0 and not p_prueba then continue; end if;
    nv := (select count(*) from jsonb_array_elements(items) i where (i->>'dias')::int < 0);

    if n = 0 then
      asunto := 'todo al día: nada vence en los próximos 30 días';
    elsif n = 1 then
      asunto := (items->0->>'documento') || ' de ' || public._av_pat(items->0->>'patente') || ' ' || public._av_estado((items->0->>'dias')::int, items->0->>'tipo');
    else
      asunto := concat_ws(' y ',
        case when nv > 0 then nv || case when nv = 1 then ' documento vencido' else ' documentos vencidos' end end,
        case when n - nv > 0 then (n - nv) || ' por vencer' end);
    end if;
    asunto := upper(left(asunto, 1)) || substr(asunto, 2);
    if p_prueba then asunto := 'Prueba: ' || asunto; end if;

    filas := ''; texto := '';
    if n = 0 then
      filas := '<tr><td style="padding:12px 0;border-top:1px solid #DFE4E1;color:#1C774A;font-weight:700">Los avisos por correo funcionan. Te escribiremos cuando algo esté por vencer.</td></tr>';
      texto := E'Los avisos por correo funcionan. Te escribiremos cuando algo esté por vencer.\n';
    end if;
    for it in select * from jsonb_to_recordset(items) as t(patente text, vehiculo text, conductor text, tipo text, documento text, vence date, dias integer) loop
      color := case when it.dias < 0 then '#B3362A' else '#8C5900' end;
      filas := filas || '<tr>'
        || '<td style="padding:12px 0;border-top:1px solid #DFE4E1;vertical-align:top;width:96px"><span style="display:inline-block;font-weight:700;letter-spacing:.05em;font-size:13px;border:1.5px solid #111;border-radius:5px;padding:1px 6px;background:#FBFBF7;color:#111;white-space:nowrap">'
        || public._av_esc(public._av_pat(it.patente)) || '</span></td>'
        || '<td style="padding:12px 0 12px 12px;border-top:1px solid #DFE4E1;vertical-align:top"><b style="color:#14212A">' || public._av_esc(it.documento) || '</b><br>'
        || '<span style="color:#566570;font-size:13px">' || public._av_esc(it.vehiculo) || case when it.conductor is not null then ' · ' || public._av_esc(it.conductor) else '' end || '</span></td>'
        || '<td style="padding:12px 0 12px 12px;border-top:1px solid #DFE4E1;vertical-align:top;text-align:right;white-space:nowrap"><b style="color:' || color || '">'
        || public._av_estado(it.dias, it.tipo) || '</b><br><span style="color:#566570;font-size:13px">' || public._av_fecha(it.vence) || '</span></td></tr>';
      texto := texto || '- ' || public._av_pat(it.patente) || ' · ' || it.documento || ' (' || it.vehiculo || '): '
        || public._av_estado(it.dias, it.tipo) || ', ' || public._av_fecha(it.vence) || E'\n';
    end loop;

    html := '<!doctype html><html lang="es"><body style="margin:0;background:#F3F5F4;font-family:Inter,Segoe UI,Arial,sans-serif;color:#14212A">'
      || '<div style="max-width:560px;margin:0 auto;padding:24px 16px">'
      || '<p style="margin:0 0 16px;font-weight:700;font-size:15px">' || public._av_esc(cfg.nombre) || '</p>'
      || '<div style="background:#fff;border:1px solid #DFE4E1;border-radius:14px;padding:24px">'
      || '<h1 style="margin:0 0 6px;font-size:20px;line-height:1.25">' || public._av_esc(asunto) || '</h1>'
      || '<p style="margin:0 0 16px;color:#566570;font-size:14px">Renuévalos a tiempo y sube el documento nuevo a la app.</p>'
      || '<table role="presentation" style="width:100%;border-collapse:collapse;font-size:14px">' || filas || '</table>'
      || '<p style="margin:20px 0 0"><a href="' || public._av_esc(cfg.url_app) || '" style="display:inline-block;background:#2457C2;color:#fff;text-decoration:none;font-weight:700;padding:12px 18px;border-radius:12px">Abrir la app</a></p>'
      || '</div><p style="color:#87949A;font-size:12px;margin:16px 4px 0">Te avisamos 30 días antes, 7 días antes, el día anterior y al vencer. '
      || 'Para dejar de recibir estos correos, entra a la app → Cuenta → Avisos por correo.</p></div></body></html>';
    texto := asunto || E'\n\n' || texto || E'\nAbrir la app: ' || cfg.url_app
      || E'\n\nPara dejar de recibir estos correos, entra a la app → Cuenta → Avisos por correo.';

    if cfg.proveedor = 'brevo' then
      select net.http_post(
        url := 'https://api.brevo.com/v3/smtp/email',
        headers := jsonb_build_object('Content-Type', 'application/json', 'api-key', clave),
        body := jsonb_build_object('sender', jsonb_build_object('name', cfg.nombre, 'email', cfg.remitente),
          'to', jsonb_build_array(jsonb_build_object('email', u.email)), 'subject', asunto, 'htmlContent', html, 'textContent', texto)
      ) into rid;
    else
      select net.http_post(
        url := 'https://api.resend.com/emails',
        headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || clave),
        body := jsonb_build_object('from', cfg.nombre || ' <' || cfg.remitente || '>', 'to', jsonb_build_array(u.email),
          'subject', asunto, 'html', html, 'text', texto)
      ) into rid;
    end if;

    if not p_prueba then
      insert into public.avisos_enviados (user_id, doc_id, vence, umbral)
      select u.user_id, i->>'doc_id', (i->>'vence')::date, i->>'umbral' from jsonb_array_elements(items) i
      on conflict do nothing;
    end if;
    insert into public.avisos_log (user_id, cantidad, prueba, request_id) values (u.user_id, n, p_prueba, rid);
    total := total + 1;
  end loop;

  delete from public.avisos_enviados where vence < hoy - 120;   -- limpieza
  return total;
end $$;
revoke all on function public.enviar_avisos(uuid, boolean) from public, anon, authenticated;

-- ---------- lo que usa la app (solo sobre la propia cuenta) ----------
create or replace function public.estado_avisos()
returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'configurado', exists (select 1 from public.avisos_config where id = 1 and activo)
                   and exists (select 1 from vault.decrypted_secrets where name = 'avisos_api_key' and coalesce(decrypted_secret, '') <> ''),
    'correo', coalesce((select correo from public.avisos_preferencias where user_id = auth.uid()), true),
    'ultimo', (select max(enviado) from public.avisos_log where user_id = auth.uid() and not prueba))
  where auth.uid() is not null
$$;

create or replace function public.fijar_avisos_correo(p_correo boolean)
returns void
language sql security definer set search_path = '' as $$
  insert into public.avisos_preferencias (user_id, correo, actualizado)
  select auth.uid(), p_correo, now() where auth.uid() is not null
  on conflict (user_id) do update set correo = excluded.correo, actualizado = now()
$$;

create or replace function public.probar_aviso_correo()
returns text
language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); n integer;
begin
  if yo is null then raise exception 'sin sesión'; end if;
  if exists (select 1 from public.avisos_log where user_id = yo and prueba and enviado > now() - interval '5 minutes') then
    return 'espera';
  end if;
  if not exists (select 1 from public.flotas where user_id = yo) then return 'sin datos'; end if;
  if not exists (select 1 from public.avisos_config where id = 1 and activo) then return 'sin configurar'; end if;
  n := public.enviar_avisos(yo, true);
  return case when n > 0 then 'enviado' else 'nada' end;
end $$;

revoke all on function public.estado_avisos() from public, anon;
revoke all on function public.fijar_avisos_correo(boolean) from public, anon;
revoke all on function public.probar_aviso_correo() from public, anon;
grant execute on function public.estado_avisos() to authenticated;
grant execute on function public.fijar_avisos_correo(boolean) to authenticated;
grant execute on function public.probar_aviso_correo() to authenticated;

-- ---------- todos los días a las 12:00 UTC (9:00 en verano y 8:00 en invierno en Chile) ----------
select cron.schedule('avisos-vencimientos', '0 12 * * *', 'select public.enviar_avisos()');
