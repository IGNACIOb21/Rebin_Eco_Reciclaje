-- Proyecto_Eco_reciclaje (shkdlkbhpkbrfxemctdj)
-- Paso 14 (Trello F1-07): datos base que el sistema necesita para funcionar.
--   - Roles: administrador (panel) y ciudadano (app). "trabajador" ya existe y no se toca.
--   - Categorías: ya tienen color (04_seed); se agrega la columna icono y se llena.
--   - Niveles: los mismos que la app tenía fijos en app_niveles.
--   - Reglas de puntuación, logros base y beneficios ya los cargan 04, 06 y 08.
--   - Elementos de avatar por defecto.
--   - La entidad inicial ya existe (04_seed: "Eco Reciclaje").
--   - El primer administrador NO se crea aquí: es una cuenta de Supabase Auth y su
--     contraseña no debe quedar en el repositorio. Ver README (sección Administrador).
-- Repetible: correrlo de nuevo no duplica nada.

begin;

insert into public.rol (nombre, descripcion) values
  ('administrador', 'Acceso al panel de administración'),
  ('ciudadano', 'Usuario de la app')
on conflict (nombre) do nothing;

-- ---------- Categorías: icono ----------

alter table public.categoria_residuo add column if not exists icono varchar(40);

update public.categoria_residuo c
   set icono = v.icono
  from (values
    ('vidrio', 'wine_bar'),
    ('papel', 'description'),
    ('plastico', 'local_drink'),
    ('metal', 'hardware'),
    ('pilas', 'battery_full'),
    ('latas', 'sports_bar'),
    ('tetra_pak', 'inventory_2'),
    ('aceite', 'opacity'),
    ('textil', 'checkroom'),
    ('electronicos', 'devices'),
    ('calzado', 'hiking')
  ) as v(codigo, icono)
 where c.codigo = v.codigo
   and c.icono is distinct from v.icono;

-- ---------- Niveles ----------

insert into public.nivel (nombre, puntos_minimos) values
  ('Novato', 0),
  ('Aprendiz', 200),
  ('Pro', 600),
  ('Experto', 1500),
  ('Maestro', 3000)
on conflict (nombre) do nothing;

-- ---------- Elementos de avatar por defecto ----------

insert into public.elemento_personalizado (tipo_elemento, nombre, url_recurso)
select v.tipo::public.tipo_elemento_enum, v.nombre, v.url
from (values
  ('marco_avatar', 'Marco básico', 'avatar/marcos/basico.png'),
  ('marco_avatar', 'Marco hoja', 'avatar/marcos/hoja.png'),
  ('icono_mapa', 'Pin clásico', 'mapa/pines/clasico.png'),
  ('icono_app', 'Ícono por defecto', 'app/iconos/defecto.png')
) as v(tipo, nombre, url)
where not exists (
  select 1 from public.elemento_personalizado e
   where e.tipo_elemento = v.tipo::public.tipo_elemento_enum and e.nombre = v.nombre
);

commit;
