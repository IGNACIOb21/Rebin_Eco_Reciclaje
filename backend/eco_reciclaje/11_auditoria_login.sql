-- Proyecto_Eco_reciclaje (shkdlkbhpkbrfxemctdj)
-- Paso 11 (Trello F1-04): auditoría y control de intentos de login.
--   - Tabla auditoria: quién hizo qué, sobre qué tabla y registro, antes y después,
--     cuándo y desde qué IP. La escriben las funciones api_* del panel.
--   - registrar_auditoria(): función interna para las funciones api_* (no se expone).
--   - usuario.intentos_fallidos y usuario.bloqueado_hasta: bloqueo temporal tras
--     contraseñas incorrectas (lo usa el login propio de la API web).
--   - refresh_token ya existe (lo creó la migración 0003_login de la API web).
--   - Hay un solo tipo de administrador (rol "administrador"): no se liga a una entidad.
--   - _migraciones (tabla de control de la API web) no tenía RLS: quedaba expuesta a
--     la API pública. Se activa sin políticas y, como a codigo_verificacion y
--     refresh_token, se le quitan los permisos a anon y authenticated.
-- Idempotente: se puede correr de nuevo sin efectos extra.

begin;

create table if not exists public.auditoria (
  auditoria_id bigint generated always as identity primary key,
  usuario_id   integer references public.usuario (usuario_id) on delete set null,
  accion       varchar(40) not null,
  tabla        varchar(60) not null,
  registro_id  text,
  antes        jsonb,
  despues      jsonb,
  ip           text,
  fecha        timestamptz not null default now()
);

create index if not exists idx_auditoria_fecha    on public.auditoria (fecha desc);
create index if not exists idx_auditoria_registro on public.auditoria (tabla, registro_id);
create index if not exists idx_auditoria_usuario  on public.auditoria (usuario_id);

-- Solo la usan funciones security definer: nadie la lee ni escribe por la API pública.
alter table public.auditoria enable row level security;
revoke all on table public.auditoria from anon, authenticated;

create or replace function public.registrar_auditoria(
  p_accion text,
  p_tabla text,
  p_registro_id text,
  p_antes jsonb default null,
  p_despues jsonb default null
)
returns void
language plpgsql
security definer
set search_path = pg_catalog
as $$
begin
  insert into public.auditoria (usuario_id, accion, tabla, registro_id, antes, despues, ip)
  values (
    (select u.usuario_id from public.usuario u where u.auth_id = auth.uid()),
    p_accion,
    p_tabla,
    p_registro_id,
    p_antes,
    p_despues,
    -- Primera IP de x-forwarded-for, si la petición vino por la API de Supabase.
    nullif(split_part(coalesce(current_setting('request.headers', true)::json ->> 'x-forwarded-for', ''), ',', 1), '')
  );
end;
$$;

revoke all on function public.registrar_auditoria(text, text, text, jsonb, jsonb) from public, anon, authenticated;

-- Intentos de login.
alter table public.usuario add column if not exists intentos_fallidos integer not null default 0;
alter table public.usuario add column if not exists bloqueado_hasta timestamptz;

do $$
begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.usuario'::regclass
                  and conname = 'chk_usuario_intentos') then
    alter table public.usuario add constraint chk_usuario_intentos check (intentos_fallidos >= 0);
  end if;
end $$;

-- Tablas internas de la API web (_migraciones, codigo_verificacion, refresh_token): se
-- crearon después de 09_seguridad y quedaron con permisos de escritura para la app.
-- RLS sin políticas ya las bloqueaba; se quitan también los permisos.
do $$
declare
  t text;
begin
  foreach t in array array['_migraciones', 'codigo_verificacion', 'refresh_token'] loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('revoke all on table public.%I from anon, authenticated', t);
    end if;
  end loop;
end $$;

-- Las tablas que se creen de aquí en adelante (como postgres) no dan escritura directa a
-- la app: la APK escribe solo por funciones app_* (09_seguridad).
alter default privileges for role postgres in schema public
  revoke insert, update, delete, truncate on tables from anon, authenticated;

commit;
