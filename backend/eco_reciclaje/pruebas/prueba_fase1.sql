-- Prueba de 10..14 (Trello F1-02 a F1-07). Correr después de aplicarlos. Termina con ROLLBACK.
-- Si algo falla, se detiene con una excepción que dice qué.
begin;

-- Ejecuta p_sql y exige que falle con el código (o mensaje) esperado.
create or replace function pg_temp.debe_fallar(p_sql text, p_estado text, p_que text)
returns void
language plpgsql
as $$
begin
  execute p_sql;
  raise exception 'FALLO: % debió rechazarse', p_que;
exception when others then
  if sqlstate <> p_estado and sqlerrm not like p_estado then
    raise exception 'FALLO: % dio % (%), se esperaba %', p_que, sqlstate, sqlerrm, p_estado;
  end if;
end;
$$;

-- ---------- Estructura ----------

do $$
begin
  if to_regclass('public.auditoria') is null or to_regclass('public.nivel') is null
     or to_regclass('public.sugerencia_punto') is null or to_regclass('public.punto_qr') is null
     or to_regclass('public.mision') is null or to_regclass('public.meta_comuna') is null then
    raise exception 'FALLO: faltan tablas nuevas';
  end if;
  if exists (select 1 from public.punto_reciclaje p
              where not exists (select 1 from public.punto_qr q where q.punto_reciclaje_id = p.punto_reciclaje_id)) then
    raise exception 'FALLO: hay puntos sin QR';
  end if;
  if (select count(*) from public.nivel) < 5 then
    raise exception 'FALLO: no se cargaron los niveles';
  end if;
  if exists (select 1 from public.categoria_residuo where icono is null) then
    raise exception 'FALLO: hay categorías sin icono';
  end if;
  if (select relrowsecurity from pg_class where oid = 'public._migraciones'::regclass) is not true then
    raise exception 'FALLO: _migraciones sigue sin RLS';
  end if;
end $$;

-- ---------- Usuarios de prueba: un ciudadano, otro ciudadano y un administrador ----------

insert into auth.users (id, instance_id, aud, role, email, is_anonymous, created_at, updated_at) values
  ('f1f1f1f1-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'f1.ciudadano@prueba.local', false, now(), now()),
  ('f1f1f1f1-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'f1.otro@prueba.local', false, now(), now()),
  ('f1f1f1f1-0000-0000-0000-000000000003', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'f1.admin@prueba.local', false, now(), now());

insert into public.usuario_rol (usuario_id, rol_id)
select u.usuario_id, r.rol_id from public.usuario u, public.rol r
 where u.auth_id = 'f1f1f1f1-0000-0000-0000-000000000003' and r.nombre = 'administrador';

create temp table ids as
select (select usuario_id from public.usuario where auth_id = 'f1f1f1f1-0000-0000-0000-000000000001') as ciudadano,
       (select usuario_id from public.usuario where auth_id = 'f1f1f1f1-0000-0000-0000-000000000002') as otro,
       (select usuario_id from public.usuario where auth_id = 'f1f1f1f1-0000-0000-0000-000000000003') as admin,
       (select min(punto_reciclaje_id) from public.punto_reciclaje) as punto;
grant select on ids to authenticated;

-- Comunidad con dos miembros y 100 puntos.
insert into public.comunidad (nombre_comunidad, creador_id) select 'Comunidad prueba F1', ciudadano from ids;
insert into public.miembro_comunidad (comunidad_id, usuario_id)
select c.comunidad_id, u from public.comunidad c, ids, unnest(array[ids.ciudadano, ids.otro]) u
 where c.nombre_comunidad = 'Comunidad prueba F1';
insert into public.movimiento_punto (comunidad_id, tipo_movimiento, cantidad_puntos)
select comunidad_id, 'aporte_comunidad', 100 from public.comunidad where nombre_comunidad = 'Comunidad prueba F1';

-- ---------- F1-03: duplicados y valores fuera de rango ----------

select pg_temp.debe_fallar($q$
  insert into public.punto_reciclaje (nombre_punto, coordenada_latitud, coordenada_longitud, entidad_administradora_id)
  values ('x', 95, -70, 1)$q$, '23514', 'latitud 95');
select pg_temp.debe_fallar($q$
  insert into public.punto_reciclaje (nombre_punto, coordenada_latitud, coordenada_longitud, entidad_administradora_id)
  values ('x', -33, -190, 1)$q$, '23514', 'longitud -190');
select pg_temp.debe_fallar($q$
  update public.usuario set correo_electronico = 'F1.CIUDADANO@prueba.local'
   where usuario_id = (select otro from ids)$q$, '23505', 'correo repetido con otras mayúsculas');
select pg_temp.debe_fallar($q$
  insert into public.logro_usuario (usuario_id, logro_id)
  select ciudadano, (select min(logro_id) from public.logro) from ids, generate_series(1, 2)$q$,
  '23505', 'logro repetido');
select pg_temp.debe_fallar($q$
  insert into public.movimiento_punto (usuario_id, comunidad_id, tipo_movimiento, cantidad_puntos)
  values ((select ciudadano from ids),
          (select comunidad_id from public.comunidad where nombre_comunidad = 'Comunidad prueba F1'), 'aporte_comunidad', 5)$q$,
  '23514', 'movimiento con dos dueños');
select pg_temp.debe_fallar($q$
  insert into public.movimiento_punto (tipo_movimiento, cantidad_puntos) values ('aporte_comunidad', 5)$q$,
  '23514', 'movimiento sin dueño');
select pg_temp.debe_fallar($q$
  insert into public.calificacion_punto (punto_reciclaje_id, usuario_id, puntuacion)
  values ((select punto from ids), (select ciudadano from ids), 6)$q$, '23514', 'calificación 6');
select pg_temp.debe_fallar($q$
  update public.canjeo_beneficio set costo_puntos = -1
   where canjeo_beneficio_id = (select min(canjeo_beneficio_id) from public.canjeo_beneficio)$q$,
  '23514', 'costo negativo');
select pg_temp.debe_fallar($q$
  update public.categoria_residuo set codigo_color = 'verde'
   where categoria_residuo_id = (select min(categoria_residuo_id) from public.categoria_residuo)$q$,
  '23514', 'color sin formato');
select pg_temp.debe_fallar($q$
  insert into public.regla_puntuacion (categoria_residuo_id, puntos_unitarios, fecha_inicio_vigencia, fecha_fin_vigencia)
  values ((select min(categoria_residuo_id) from public.categoria_residuo), 5, '2026-02-01', '2026-01-01')$q$,
  '23514', 'vigencia al revés');

-- Los puntos nuevos reciben QR solos.
do $$
declare v integer;
begin
  insert into public.punto_reciclaje (nombre_punto, coordenada_latitud, coordenada_longitud, entidad_administradora_id)
  values ('Punto prueba F1', -33.4, -70.6, 1) returning punto_reciclaje_id into v;
  if not exists (select 1 from public.punto_qr where punto_reciclaje_id = v) then
    raise exception 'FALLO: el punto nuevo no recibió QR';
  end if;
end $$;

-- ---------- Ciudadano: deposita y canjea ----------

insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos)
select ciudadano, 'recompensa_logro', 1000 from ids;

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"f1f1f1f1-0000-0000-0000-000000000001","role":"authenticated","is_anonymous":false}', true);

select public.app_registrar_reciclaje('vidrio', (select punto from ids), 2)::text as deposito;
select public.app_generar_canje(
  (select canjeo_beneficio_id from public.canjeo_beneficio where activo is not false order by costo_puntos limit 1)
)::text as canje;

-- La vista de saldo muestra solo el propio.
do $$
begin
  if (select count(*) from public.saldo_usuario) <> 1 then
    raise exception 'FALLO: saldo_usuario muestra saldos ajenos';
  end if;
end $$;

-- Un ciudadano no puede usar el panel ni leer tablas internas.
select pg_temp.debe_fallar('select public.api_validar_canje(''XXXX'')', '42501', 'api_* sin ser administrador');
select pg_temp.debe_fallar('select * from public.auditoria', '42501', 'leer auditoria');
select pg_temp.debe_fallar('select * from public.punto_qr', '42501', 'leer secreto QR');
select pg_temp.debe_fallar('select public.registrar_auditoria(''x'', ''x'', ''1'')', '42501', 'registrar_auditoria directo');
select pg_temp.debe_fallar('select public.saldo_de(1)', '42501', 'saldo_de directo');

-- ---------- Saldo insuficiente ----------

select set_config('request.jwt.claims',
  '{"sub":"f1f1f1f1-0000-0000-0000-000000000002","role":"authenticated","is_anonymous":false}', true);
select pg_temp.debe_fallar($q$
  select public.app_generar_canje(
    (select canjeo_beneficio_id from public.canjeo_beneficio where activo is not false order by costo_puntos limit 1))$q$,
  'saldo_insuficiente', 'canje sin saldo');

reset role;

-- El depósito queda en revisión (lo haría la app cuando el escaneo sea dudoso).
update public.reciclaje set estado_validacion = 'en_revision'
 where usuario_id = (select ciudadano from ids);

create temp table saldo_antes as
select public.saldo_de(ciudadano) as s,
       (select puntos_obtenidos from public.reciclaje where usuario_id = ids.ciudadano) as deposito,
       (select reciclaje_id from public.reciclaje where usuario_id = ids.ciudadano) as id_reciclaje,
       (select canjeo_id from public.canjeo where usuario_id = ids.ciudadano) as id_canje,
       (select codigo_canje from public.canjeo where usuario_id = ids.ciudadano) as codigo,
       (select count(*) from public.auditoria) as auditorias
from ids;
grant select on saldo_antes to authenticated;

-- ---------- Administrador ----------

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"f1f1f1f1-0000-0000-0000-000000000003","role":"authenticated","is_anonymous":false}', true);

-- Rechazar sin motivo falla; con motivo descuenta los puntos del depósito.
select pg_temp.debe_fallar('select public.api_revisar_reciclaje((select id_reciclaje from saldo_antes), false)',
  'motivo_requerido', 'rechazo sin motivo');
select public.api_revisar_reciclaje((select id_reciclaje from saldo_antes), false, 'Foto no corresponde')->>'estado_validacion' as revision;
-- Doble envío: el mismo depósito no se revisa dos veces.
select pg_temp.debe_fallar('select public.api_revisar_reciclaje((select id_reciclaje from saldo_antes), true)',
  'reciclaje_ya_revisado', 'revisar dos veces');

-- Cancelar el canje devuelve los puntos; una segunda cancelación falla.
select public.api_cancelar_canje((select id_canje from saldo_antes), 'Sin stock en tienda')->>'puntos_devueltos' as devueltos;
select pg_temp.debe_fallar('select public.api_cancelar_canje((select id_canje from saldo_antes), ''otra vez'')',
  'canje_no_cancelable', 'cancelar dos veces');
select pg_temp.debe_fallar('select public.api_validar_canje((select codigo from saldo_antes))',
  'canje_no_valido', 'validar un canje cancelado');

-- Repartir más de lo que tiene la comunidad falla; 100 entre 2 = 50 cada uno.
select pg_temp.debe_fallar($q$select public.api_repartir_puntos_comunidad(
  (select comunidad_id from public.comunidad where nombre_comunidad = 'Comunidad prueba F1'), 101)$q$,
  'saldo_insuficiente', 'repartir sin saldo');
select public.api_repartir_puntos_comunidad(
  (select comunidad_id from public.comunidad where nombre_comunidad = 'Comunidad prueba F1'), 100)::text as reparto;

select public.api_rotar_qr((select punto from ids))->>'codigo' as qr;

reset role;

do $$
declare
  v_antes saldo_antes%rowtype;
  v_ahora integer;
  v_canje integer;
begin
  select * into v_antes from saldo_antes;
  select public.saldo_de(ciudadano) into v_ahora from ids;
  select -sum(cantidad_puntos) into v_canje from public.movimiento_punto
   where tipo_movimiento = 'canje_beneficio' and id_referencia = v_antes.id_canje;
  -- saldo = antes - depósito rechazado + canje devuelto + 50 del reparto
  if v_ahora <> v_antes.s - v_antes.deposito + v_canje + 50 then
    raise exception 'FALLO: saldo final % (antes %, depósito %, canje %)', v_ahora, v_antes.s, v_antes.deposito, v_canje;
  end if;
  if (select public.saldo_de(otro) from ids) <> 50 then
    raise exception 'FALLO: el otro miembro no recibió 50';
  end if;
  if (select sum(cantidad_puntos) from public.movimiento_punto m join public.comunidad c using (comunidad_id)
       where c.nombre_comunidad = 'Comunidad prueba F1') <> 0 then
    raise exception 'FALLO: la comunidad debió quedar en 0';
  end if;
  if (select count(*) from public.auditoria) - v_antes.auditorias <> 4 then
    raise exception 'FALLO: se esperaban 4 registros nuevos de auditoría';
  end if;
  if exists (select 1 from public.auditoria where despues ? 'secreto') then
    raise exception 'FALLO: el secreto del QR quedó en la auditoría';
  end if;
  if (select usuario_id from public.auditoria order by auditoria_id desc limit 1) <> (select admin from ids) then
    raise exception 'FALLO: la auditoría no guardó quién lo hizo';
  end if;
end $$;

-- ---------- La app sigue funcionando ----------

do $$
begin
  if (select count(*) from public.app_niveles()) <> (select count(*) from public.nivel) then
    raise exception 'FALLO: app_niveles no lee la tabla nivel';
  end if;
end $$;

insert into public.calificacion_punto (punto_reciclaje_id, usuario_id, puntuacion, comentario, estado_moderacion)
select punto, otro, 1, 'comentario ofensivo de prueba', 'oculto' from ids;
do $$
begin
  if (public.app_opiniones_punto((select punto from ids)) -> 'opiniones')::text like '%ofensivo de prueba%' then
    raise exception 'FALLO: app_opiniones_punto muestra un comentario oculto';
  end if;
end $$;

-- Las funciones que cobran o reparten bloquean filas (concurrencia).
do $$
begin
  if position('for update' in pg_get_functiondef('public.api_repartir_puntos_comunidad(integer,integer)'::regprocedure)) = 0
     or position('for update' in pg_get_functiondef('public.api_cancelar_canje(integer,text)'::regprocedure)) = 0
     or position('for update' in pg_get_functiondef('public.api_revisar_reciclaje(integer,boolean,text)'::regprocedure)) = 0 then
    raise exception 'FALLO: falta bloqueo de filas';
  end if;
end $$;

select 'prueba_fase1: OK' as resultado;

rollback;
