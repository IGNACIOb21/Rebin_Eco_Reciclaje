-- F3-11: alertas individuales y visibilidad de comentarios moderados.
-- Aplicar solo después de revisión y respaldo; no borra opiniones existentes.
begin;

create table if not exists public.alerta_calificacion (
  alerta_calificacion_id integer generated always as identity primary key,
  calificacion_punto_id integer not null references public.calificacion_punto(calificacion_punto_id) on delete cascade,
  usuario_id integer not null references public.usuario(usuario_id),
  motivo varchar(500) not null check (length(btrim(motivo)) > 0),
  fecha timestamptz not null default now(),
  unique (calificacion_punto_id, usuario_id)
);
create index if not exists idx_alerta_calificacion
  on public.alerta_calificacion(calificacion_punto_id);

-- Solo el backend autorizado escribe alertas: ni anon ni authenticated
-- obtienen acceso directo a esta tabla nueva por PostgREST.
alter table public.alerta_calificacion enable row level security;
revoke all on public.alerta_calificacion from anon, authenticated;
revoke all on sequence public.alerta_calificacion_alerta_calificacion_id_seq from anon, authenticated;

-- Añade el id para poder alertar una opinión desde un cliente con JWT de la
-- API. Conserva las otras claves y la regla que oculta comentarios moderados.
create or replace function public.app_opiniones_punto(p_id_punto integer)
returns jsonb
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select jsonb_build_object(
    'etiquetas', coalesce((
      select jsonb_agg(jsonb_build_object('etiqueta', e.etiqueta, 'cantidad', e.cantidad)
        order by e.cantidad desc)
        from (
          select et as etiqueta, count(*) as cantidad
            from public.calificacion_punto cp, unnest(cp.etiquetas) et
           where cp.punto_reciclaje_id = p_id_punto
             and cp.estado_moderacion <> 'oculto'
            group by et
        ) e
    ), '[]'::jsonb),
    'opiniones', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', cp.calificacion_punto_id,
               'alias', u.nombre_usuario,
               'puntuacion', cp.puntuacion,
               'comentario', cp.comentario,
               'fecha', cp.fecha_calificacion
             ) order by cp.fecha_calificacion desc)
        from public.calificacion_punto cp
        join public.usuario u on u.usuario_id = cp.usuario_id
       where cp.punto_reciclaje_id = p_id_punto
         and cp.comentario is not null
         and cp.estado_moderacion <> 'oculto'
    ), '[]'::jsonb)
  )
$$;

commit;
