-- Proyecto_Eco_reciclaje (shkdlkbhpkbrfxemctdj)
-- Paso 12 (Trello F1-05): tablas y columnas que el panel de administración necesita.
--   - nivel: niveles de la app (antes fijos dentro de app_niveles; 14_seed los carga).
--   - reciclaje: estado de validación para la cola de depósitos dudosos.
--   - sugerencia_punto: puntos propuestos por los usuarios, con su revisión.
--   - punto_reciclaje: horario, contacto y fecha de actualización.
--   - punto_qr: código QR de cada punto y su secreto rotable. Va en una tabla aparte
--     porque punto_reciclaje se lee públicamente y el secreto no debe verse.
--   - calificacion_punto: estado de moderación del comentario.
--   - canjeo: quién validó o canceló el canje y por qué.
--   - mision y meta_comuna: misiones y metas mensuales por comuna que configura el panel.
--   - El tipo de movimiento para devolver un canje (devolucion_canje) ya existe (00_tipos).
--   - servicio_tercero ya existe (01_conexion_app).
-- Las tablas nuevas tienen RLS. Las de catálogo (nivel, mision, meta_comuna) se leen
-- públicamente; nadie escribe directo: el panel escribe por funciones api_*.
-- Idempotente: se puede correr de nuevo sin efectos extra.

begin;

create or replace function pg_temp.restriccion(p_tabla regclass, p_nombre text, p_definicion text)
returns void
language plpgsql
as $$
begin
  if not exists (select 1 from pg_constraint where conrelid = p_tabla and conname = p_nombre) then
    execute format('alter table %s add constraint %I %s', p_tabla, p_nombre, p_definicion);
  end if;
end;
$$;

-- ---------- nivel ----------

create table if not exists public.nivel (
  nivel_id       integer generated always as identity primary key,
  nombre         varchar(30) not null unique,
  puntos_minimos integer not null unique check (puntos_minimos >= 0)
);

-- ---------- reciclaje: validación ----------

alter table public.reciclaje add column if not exists estado_validacion varchar(12) not null default 'aprobado';
alter table public.reciclaje add column if not exists motivo_rechazo text;
alter table public.reciclaje add column if not exists revisado_por integer references public.usuario (usuario_id) on delete set null;
alter table public.reciclaje add column if not exists revisado_en timestamptz;
select pg_temp.restriccion('public.reciclaje', 'chk_reciclaje_estado_validacion',
  $c$check (estado_validacion in ('aprobado', 'en_revision', 'rechazado'))$c$);
create index if not exists idx_reciclaje_en_revision on public.reciclaje (fecha_reciclaje)
  where estado_validacion = 'en_revision';

-- ---------- sugerencia_punto ----------

create table if not exists public.sugerencia_punto (
  sugerencia_punto_id integer generated always as identity primary key,
  usuario_id          integer references public.usuario (usuario_id) on delete set null,
  nombre_punto        varchar(100) not null,
  direccion_completa  text,
  comuna              varchar(60),
  coordenada_latitud  numeric not null check (coordenada_latitud between -90 and 90),
  coordenada_longitud numeric not null check (coordenada_longitud between -180 and 180),
  categorias          integer[] not null default '{}',
  ruta_foto           text,
  comentario          text,
  estado              varchar(10) not null default 'pendiente'
                      check (estado in ('pendiente', 'aprobada', 'rechazada')),
  motivo_rechazo      text,
  punto_reciclaje_id  integer references public.punto_reciclaje (punto_reciclaje_id) on delete set null,
  revisado_por        integer references public.usuario (usuario_id) on delete set null,
  revisado_en         timestamptz,
  fecha_sugerencia    timestamptz not null default now()
);
create index if not exists idx_sugerencia_estado  on public.sugerencia_punto (estado, fecha_sugerencia desc);
create index if not exists idx_sugerencia_usuario on public.sugerencia_punto (usuario_id);

-- ---------- punto_reciclaje: horario y contacto ----------

alter table public.punto_reciclaje add column if not exists horario jsonb;
alter table public.punto_reciclaje add column if not exists contacto varchar(150);
-- La usa la API web (migración 0004_panel) para ordenar la lista del panel.
alter table public.punto_reciclaje add column if not exists actualizado_en timestamptz not null default now();

-- ---------- punto_qr ----------

create table if not exists public.punto_qr (
  punto_reciclaje_id integer primary key references public.punto_reciclaje (punto_reciclaje_id) on delete cascade,
  codigo             varchar(12) not null unique
                     default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12)),
  secreto            text not null default replace(gen_random_uuid()::text, '-', ''),
  actualizado_en     timestamptz not null default now()
);

-- Un QR para cada punto que todavía no tenga.
insert into public.punto_qr (punto_reciclaje_id)
select p.punto_reciclaje_id from public.punto_reciclaje p
on conflict (punto_reciclaje_id) do nothing;

-- Los puntos nuevos reciben su QR al crearse.
create or replace function public.crear_qr_punto()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog
as $$
begin
  insert into public.punto_qr (punto_reciclaje_id) values (new.punto_reciclaje_id)
  on conflict (punto_reciclaje_id) do nothing;
  return new;
end;
$$;
revoke all on function public.crear_qr_punto() from public, anon, authenticated;

drop trigger if exists trg_crear_qr_punto on public.punto_reciclaje;
create trigger trg_crear_qr_punto
  after insert on public.punto_reciclaje
  for each row execute function public.crear_qr_punto();

-- ---------- calificacion_punto: moderación ----------

alter table public.calificacion_punto add column if not exists estado_moderacion varchar(10) not null default 'pendiente';
alter table public.calificacion_punto add column if not exists motivo_moderacion varchar(50);
alter table public.calificacion_punto add column if not exists moderado_por integer references public.usuario (usuario_id) on delete set null;
alter table public.calificacion_punto add column if not exists moderado_en timestamptz;
select pg_temp.restriccion('public.calificacion_punto', 'chk_calificacion_moderacion',
  $c$check (estado_moderacion in ('pendiente', 'mantenido', 'oculto'))$c$);
create index if not exists idx_calificacion_moderacion on public.calificacion_punto (estado_moderacion)
  where comentario is not null;

-- ---------- canjeo: validación y cancelación ----------

alter table public.canjeo add column if not exists validado_por integer references public.usuario (usuario_id) on delete set null;
alter table public.canjeo add column if not exists motivo_cancelacion text;

-- ---------- mision ----------

create table if not exists public.mision (
  mision_id integer generated always as identity primary key,
  codigo    varchar(40) not null unique,
  titulo    varchar(100) not null,
  detalle   text,
  metrica   varchar(30) not null check (metrica in (
              'materiales_distintos', 'escaneos', 'depositos', 'reportes',
              'sugerencias', 'calificaciones')),
  meta      integer not null check (meta > 0),
  puntos    integer not null check (puntos >= 0),
  bonus     integer not null default 0 check (bonus >= 0),
  activa    boolean not null default true,
  creado_en timestamptz not null default now()
);

-- ---------- meta_comuna ----------

create table if not exists public.meta_comuna (
  comuna    varchar(60) not null,
  mes       date not null check (extract(day from mes) = 1),
  objetivo  integer not null check (objetivo > 0),
  creado_en timestamptz not null default now(),
  primary key (comuna, mes)
);

-- ---------- Permisos y RLS de las tablas nuevas ----------

do $$
declare
  t text;
begin
  -- Catálogos: lectura pública, como el resto de los catálogos (01_conexion_app).
  foreach t in array array['nivel', 'mision', 'meta_comuna'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists app_lectura_publica on public.%I', t);
    execute format('create policy app_lectura_publica on public.%I for select to anon, authenticated using (true)', t);
  end loop;

  -- Las sugerencias: cada usuario ve solo las suyas.
  alter table public.sugerencia_punto enable row level security;
  drop policy if exists app_lectura_propia on public.sugerencia_punto;
  create policy app_lectura_propia on public.sugerencia_punto
    for select to authenticated using (usuario_id = (select public.app_usuario_id()));

  -- El secreto del QR no lo lee nadie por la API pública.
  alter table public.punto_qr enable row level security;

  -- Nadie escribe directo (igual que 09_seguridad): solo funciones security definer.
  foreach t in array array['nivel', 'mision', 'meta_comuna', 'sugerencia_punto', 'punto_qr'] loop
    execute format('revoke insert, update, delete, truncate, references, trigger on table public.%I from anon, authenticated', t);
  end loop;
  revoke select on table public.punto_qr from anon, authenticated;
end $$;

commit;
