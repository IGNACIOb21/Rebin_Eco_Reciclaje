-- Datos de demostración (Trello F1-08). SOLO para una base de desarrollo o local.
-- NO correr en Proyecto_Eco_reciclaje (la nube compartida con usuarios reales).
--
-- Crea 6 usuarios de prueba, 30 puntos alrededor de Santiago, reciclajes (algunos en
-- revisión), canjes, reportes, calificaciones y 2 comunidades con miembros y saldo.
-- Todo lo de demo se reconoce por:
--   usuarios: auth_id que empieza con 'dddddddd-'  (correo demo<N>@demo.local)
--   puntos:   osm_id que empieza con 'demo-'
--   comunidades: nombre que empieza con '[demo]'
-- Repetible: borra la demo anterior y la vuelve a crear (así se "resetea").
-- Requiere 00..14 aplicados.

begin;

-- ---------- Borrar la demo anterior ----------

create temp table demo_usuarios as
select usuario_id from public.usuario where auth_id::text like 'dddddddd-%';

delete from public.movimiento_punto
 where usuario_id in (select usuario_id from demo_usuarios)
    or comunidad_id in (select comunidad_id from public.comunidad where nombre_comunidad like '[demo]%');
delete from public.calificacion_punto where usuario_id in (select usuario_id from demo_usuarios);
delete from public.reporte_punto      where usuario_id in (select usuario_id from demo_usuarios);
delete from public.canjeo             where usuario_id in (select usuario_id from demo_usuarios);
delete from public.reciclaje          where usuario_id in (select usuario_id from demo_usuarios);
delete from public.comunidad          where nombre_comunidad like '[demo]%';
delete from public.sugerencia_punto   where usuario_id in (select usuario_id from demo_usuarios);
delete from public.punto_reciclaje    where osm_id like 'demo-%';
delete from auth.users                where id::text like 'dddddddd-%';
drop table demo_usuarios;

-- ---------- Usuarios (el trigger de auth crea usuario, rol ciudadano y configuración) ----------

insert into auth.users (id, instance_id, aud, role, email, is_anonymous, created_at, updated_at)
select ('dddddddd-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid,
       '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'demo' || n || '@demo.local', false, now(), now()
from generate_series(1, 6) n;

update public.usuario u
   set nombre_usuario = v.alias, comuna = v.comuna
  from (values
    (1, 'demo_ana', 'Santiago'),
    (2, 'demo_benja', 'Providencia'),
    (3, 'demo_carla', 'Ñuñoa'),
    (4, 'demo_diego', 'Maipú'),
    (5, 'demo_elena', 'La Florida'),
    (6, 'demo_franco', 'Puente Alto')
  ) as v(n, alias, comuna)
 where u.auth_id = ('dddddddd-0000-0000-0000-' || lpad(v.n::text, 12, '0'))::uuid;

-- ---------- 30 puntos ----------

insert into public.punto_reciclaje
  (nombre_punto, coordenada_latitud, coordenada_longitud, direccion_completa, comuna,
   entidad_administradora_id, estado_operativo, capacidad_maxima_articulos, osm_id)
select 'Punto demo ' || n,
       round((-33.45 + ((n * 37) % 100 - 50) * 0.002)::numeric, 6),
       round((-70.65 + ((n * 53) % 100 - 50) * 0.002)::numeric, 6),
       'Calle Demo ' || (100 + n),
       (array['Santiago', 'Providencia', 'Ñuñoa', 'Maipú', 'La Florida', 'Puente Alto'])[1 + n % 6],
       (select min(entidad_administradora_id) from public.entidad_administradora),
       (array['operativo', 'operativo', 'operativo', 'operativo', 'lleno', 'mantenimiento'])[1 + n % 6]::public.estado_operativo_enum,
       200,
       'demo-' || n
from generate_series(1, 30) n;

-- Cada punto recibe 3 materiales.
insert into public.punto_categoria (punto_reciclaje_id, categoria_residuo_id)
select p.punto_reciclaje_id, c.categoria_residuo_id
from public.punto_reciclaje p
join lateral (
  select categoria_residuo_id from public.categoria_residuo
   order by (categoria_residuo_id * 7 + p.punto_reciclaje_id) % 11
   limit 3
) c on true
where p.osm_id like 'demo-%'
on conflict do nothing;

-- ---------- Reciclajes (5 por usuario; el último de cada uno queda en revisión) ----------

create temp table demo_reciclaje as
select u.usuario_id,
       p.punto_reciclaje_id,
       c.categoria_residuo_id,
       1 + (k % 3) as cantidad,
       (1 + (k % 3)) * 10 as puntos,
       case when k = 5 then 'en_revision' else 'aprobado' end as estado,
       now() - make_interval(days => k * 2) as fecha
from (select usuario_id, row_number() over (order by usuario_id) as i from public.usuario
       where auth_id::text like 'dddddddd-%') u
cross join generate_series(1, 5) k
join lateral (select punto_reciclaje_id from public.punto_reciclaje where osm_id = 'demo-' || (1 + (u.i * 5 + k) % 30)) p on true
join lateral (select categoria_residuo_id from public.categoria_residuo order by categoria_residuo_id offset (u.i + k) % 11 limit 1) c on true;

with nuevos as (
  insert into public.reciclaje (usuario_id, punto_reciclaje_id, categoria_residuo_id, cantidad_articulos,
                                puntos_obtenidos, estado_validacion, fecha_reciclaje)
  select usuario_id, punto_reciclaje_id, categoria_residuo_id, cantidad, puntos, estado, fecha
  from demo_reciclaje
  returning reciclaje_id, usuario_id, puntos_obtenidos, fecha_reciclaje
)
insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia, fecha_movimiento)
select usuario_id, 'reciclaje_personal', puntos_obtenidos, reciclaje_id, fecha_reciclaje from nuevos;
drop table demo_reciclaje;

-- Bono para que alcance a canjear.
insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos)
select usuario_id, 'recompensa_logro', 300 from public.usuario
 where auth_id::text like 'dddddddd-%';

-- ---------- Canjes (uno por usuario, estados variados) ----------

with b as (
  select canjeo_beneficio_id, costo_puntos from public.canjeo_beneficio
   where activo is not false order by costo_puntos limit 1
),
nuevos as (
  insert into public.canjeo (usuario_id, canjeo_beneficio_id, estado_canje, codigo_canje)
  select u.usuario_id, b.canjeo_beneficio_id,
         (array['pendiente', 'entregado', 'pendiente'])[1 + (row_number() over (order by u.usuario_id))::int % 3]::public.estado_canje_enum,
         'DEMO' || lpad((row_number() over (order by u.usuario_id))::text, 4, '0')
  from public.usuario u cross join b
  where u.auth_id::text like 'dddddddd-%'
  returning canjeo_id, usuario_id, canjeo_beneficio_id
)
insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
select n.usuario_id, 'canje_beneficio', -b.costo_puntos, n.canjeo_id
from nuevos n join b using (canjeo_beneficio_id);

-- ---------- Reportes y calificaciones ----------

insert into public.reporte_punto (punto_reciclaje_id, usuario_id, tipo_reporte, descripcion_reporte, estado_reporte)
select p.punto_reciclaje_id, u.usuario_id,
       (array['contenedor_lleno', 'danio_estructura', 'suciedad_alrededor'])[1 + i % 3]::public.tipo_reporte_enum,
       'Reporte de demostración',
       (array['pendiente', 'en_revision', 'resuelto'])[1 + i % 3]::public.estado_reporte_enum
from (select usuario_id, row_number() over (order by usuario_id) as i from public.usuario
       where auth_id::text like 'dddddddd-%') u
join public.punto_reciclaje p on p.osm_id = 'demo-' || u.i;

insert into public.calificacion_punto (punto_reciclaje_id, usuario_id, puntuacion, comentario, estado_moderacion)
select p.punto_reciclaje_id, u.usuario_id, 1 + (u.i % 5),
       case when u.i % 2 = 0 then 'Comentario de demostración ' || u.i end,
       'pendiente'
from (select usuario_id, row_number() over (order by usuario_id) as i from public.usuario
       where auth_id::text like 'dddddddd-%') u
join public.punto_reciclaje p on p.osm_id = 'demo-' || (u.i + 10);

-- ---------- Comunidades ----------

insert into public.comunidad (nombre_comunidad, descripcion_comunidad, tipo_comunidad, creador_id, comuna)
select v.nombre, 'Comunidad de demostración', v.tipo::public.tipo_comunidad_enum,
       (select min(usuario_id) from public.usuario where auth_id::text like 'dddddddd-%'), v.comuna
from (values ('[demo] Liceo Verde', 'escuela', 'Santiago'),
             ('[demo] Junta Los Robles', 'junta_vecinos', 'Ñuñoa')) as v(nombre, tipo, comuna);

insert into public.miembro_comunidad (comunidad_id, usuario_id)
select c.comunidad_id, u.usuario_id
from public.comunidad c
join (select usuario_id, row_number() over (order by usuario_id) as i from public.usuario
       where auth_id::text like 'dddddddd-%') u
  on (c.nombre_comunidad = '[demo] Liceo Verde' and u.i <= 3)
  or (c.nombre_comunidad = '[demo] Junta Los Robles' and u.i > 3)
on conflict do nothing;

insert into public.movimiento_punto (comunidad_id, tipo_movimiento, cantidad_puntos)
select comunidad_id, 'aporte_comunidad', 150 from public.comunidad where nombre_comunidad like '[demo]%';

commit;
