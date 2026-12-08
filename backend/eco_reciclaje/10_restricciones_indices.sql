-- Proyecto_Eco_reciclaje (shkdlkbhpkbrfxemctdj)
-- Paso 10 (Trello F1-02 y F1-03): correcciones del esquema, restricciones e índices.
--
-- F1-02, revisado contra la base real (2026-12-07):
--   - codigo_color ya es char(7) en categoria_residuo y configuracion_usuario: alcanza
--     para #RRGGBB. Se agrega un CHECK del formato.
--   - PostGIS: descartado. Los puntos siguen con latitud y longitud numéricas
--     (app_puntos_cercanos ya busca por cercanía así); se validan los rangos.
--   - punto_reciclaje.entidad_administradora_id sigue obligatoria: todo punto tiene
--     una entidad responsable (los de OpenStreetMap usan la entidad de 04_seed).
--   - movimiento_punto: cada movimiento pertenece a exactamente un dueño (usuario o
--     comunidad), nunca a los dos. Antes bastaba con tener al menos uno.
--   - Las fechas ya son timestamptz; la vigencia de regla_puntuacion es date (a propósito).
-- F1-03: CHECK de rangos, UNIQUE que faltaban e índices en claves foráneas y filtros
-- frecuentes del panel.
--   - nombre_usuario NO se vuelve único: es un alias visible y ya hay repetidos.
-- Idempotente: se puede correr de nuevo sin efectos extra. Los datos actuales cumplen
-- todas las restricciones (verificado antes de escribirlas).

begin;

-- Agrega una restricción solo si todavía no existe.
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

-- ---------- F1-02 ----------

select pg_temp.restriccion('public.categoria_residuo', 'chk_categoria_color',
  $c$check (codigo_color ~ '^#[0-9A-Fa-f]{6}$')$c$);
select pg_temp.restriccion('public.configuracion_usuario', 'chk_configuracion_color',
  $c$check (codigo_color_fondo is null or codigo_color_fondo ~ '^#[0-9A-Fa-f]{6}$')$c$);

-- Exactamente un dueño por movimiento.
alter table public.movimiento_punto drop constraint if exists chk_movimiento_con_destino;
select pg_temp.restriccion('public.movimiento_punto', 'chk_movimiento_un_dueno',
  'check (num_nonnulls(usuario_id, comunidad_id) = 1)');

-- ---------- F1-03: CHECK ----------

select pg_temp.restriccion('public.punto_reciclaje', 'chk_punto_latitud',
  'check (coordenada_latitud between -90 and 90)');
select pg_temp.restriccion('public.punto_reciclaje', 'chk_punto_longitud',
  'check (coordenada_longitud between -180 and 180)');
select pg_temp.restriccion('public.punto_reciclaje', 'chk_punto_capacidad',
  'check (capacidad_maxima_articulos is null or capacidad_maxima_articulos >= 0)');

select pg_temp.restriccion('public.movimiento_punto', 'chk_movimiento_cantidad',
  'check (cantidad_puntos <> 0)');

select pg_temp.restriccion('public.reciclaje', 'chk_reciclaje_cantidad',
  'check (cantidad_articulos is null or cantidad_articulos >= 1)');
select pg_temp.restriccion('public.reciclaje', 'chk_reciclaje_puntos',
  'check (puntos_obtenidos >= 0)');

select pg_temp.restriccion('public.regla_puntuacion', 'chk_regla_puntos',
  'check (puntos_unitarios >= 0)');
select pg_temp.restriccion('public.regla_puntuacion', 'chk_regla_vigencia',
  'check (fecha_fin_vigencia is null or fecha_fin_vigencia >= fecha_inicio_vigencia)');

select pg_temp.restriccion('public.canjeo_beneficio', 'chk_beneficio_costo',
  'check (costo_puntos > 0)');
select pg_temp.restriccion('public.canjeo_beneficio', 'chk_beneficio_stock',
  'check (cantidad_disponible is null or cantidad_disponible >= 0)');

select pg_temp.restriccion('public.evento_reciclaje', 'chk_evento_fechas',
  'check (fecha_fin >= fecha_inicio)');
select pg_temp.restriccion('public.evento_reciclaje', 'chk_evento_bonificacion',
  'check (puntos_bonificacion is null or puntos_bonificacion >= 0)');

select pg_temp.restriccion('public.meta_comunidad', 'chk_meta_objetivo',
  'check (puntos_objetivo > 0)');

select pg_temp.restriccion('public.logro', 'chk_logro_umbral',
  'check (umbral_logro > 0)');
select pg_temp.restriccion('public.logro', 'chk_logro_recompensa',
  'check (puntos_recompensa >= 0)');

-- ---------- F1-03: UNIQUE ----------

select pg_temp.restriccion('public.logro_usuario', 'uq_logro_usuario',
  'unique (usuario_id, logro_id)');
select pg_temp.restriccion('public.elemento_usuario', 'uq_elemento_usuario',
  'unique (usuario_id, elemento_personalizado_id)');

-- Un correo = una cuenta, sin importar mayúsculas. Mismo nombre que usa la migración
-- 0003_login.sql de la API web, para que no se cree dos veces.
create unique index if not exists usuario_correo_unico on public.usuario (lower(correo_electronico));

-- ---------- F1-03: índices ----------

create index if not exists idx_beneficio_comunidad_meta   on public.beneficio_comunidad (meta_comunidad_id);
create index if not exists idx_canjeo_usuario             on public.canjeo (usuario_id);
create index if not exists idx_canjeo_beneficio           on public.canjeo (canjeo_beneficio_id);
create index if not exists idx_canjeo_estado              on public.canjeo (estado_canje, fecha desc);
create index if not exists idx_canjeo_beneficio_entidad   on public.canjeo_beneficio (entidad_administradora_id);
create index if not exists idx_comentario_foro_publicacion on public.comentario_foro (publicacion_foro_id);
create index if not exists idx_comentario_foro_usuario    on public.comentario_foro (usuario_id);
create index if not exists idx_comunidad_creador          on public.comunidad (creador_id);
create index if not exists idx_distribucion_usuario       on public.distribucion_punto (usuario_id);
create index if not exists idx_elemento_usuario_elemento  on public.elemento_usuario (elemento_personalizado_id);
create index if not exists idx_evento_entidad             on public.evento_reciclaje (entidad_administradora_id);
create index if not exists idx_evento_punto               on public.evento_reciclaje (punto_reciclaje_id);
create index if not exists idx_evento_inicio              on public.evento_reciclaje (fecha_inicio);
create index if not exists idx_logro_usuario_logro        on public.logro_usuario (logro_id);
create index if not exists idx_meta_comunidad_comunidad   on public.meta_comunidad (comunidad_id);
create index if not exists idx_miembro_usuario            on public.miembro_comunidad (usuario_id);
create index if not exists idx_movimiento_fecha           on public.movimiento_punto (fecha_movimiento);
create index if not exists idx_notificacion_usuario       on public.notificacion (usuario_id, fecha_envio desc);
create index if not exists idx_publicacion_foro_foro      on public.publicacion_foro (foro_id);
create index if not exists idx_publicacion_foro_usuario   on public.publicacion_foro (usuario_id);
create index if not exists idx_punto_categoria_categoria  on public.punto_categoria (categoria_residuo_id);
create index if not exists idx_punto_entidad              on public.punto_reciclaje (entidad_administradora_id);
create index if not exists idx_punto_comuna               on public.punto_reciclaje (comuna);
create index if not exists idx_reciclaje_categoria        on public.reciclaje (categoria_residuo_id);
create index if not exists idx_reciclaje_usuario_fecha    on public.reciclaje (usuario_id, fecha_reciclaje);
create index if not exists idx_reciclaje_fecha            on public.reciclaje (fecha_reciclaje);
create index if not exists idx_regla_categoria_vigencia   on public.regla_puntuacion (categoria_residuo_id, fecha_inicio_vigencia desc);
create index if not exists idx_regla_entidad              on public.regla_puntuacion (entidad_administradora_id);
create index if not exists idx_reporte_punto              on public.reporte_punto (punto_reciclaje_id);
create index if not exists idx_reporte_usuario            on public.reporte_punto (usuario_id);
create index if not exists idx_reporte_estado             on public.reporte_punto (estado_reporte, fecha_reporte desc);
create index if not exists idx_ticket_reporte             on public.ticket_mantenimiento (reporte_punto_id);
create index if not exists idx_ticket_trabajador          on public.ticket_mantenimiento (trabajador_id);
create index if not exists idx_ticket_estado              on public.ticket_mantenimiento (estado_ticket);

commit;
