-- F3-16: contrato RPC para que la app consulte e inscriba eventos.
-- Requiere 21_eventos_cupos.sql y 25_eventos_aforo.sql.
-- No otorga puntos por inscribirse: la asistencia se valida por separado.
begin;

create or replace function public.app_eventos_proximos(
  p_pagina integer default 1, p_por_pagina integer default 20
) returns jsonb
language plpgsql stable security definer
set search_path = pg_catalog
as $$
declare
  v_usuario integer := public.app_usuario_id();
  v_resultado jsonb;
begin
  if v_usuario is null then raise exception 'sesion_requerida'; end if;
  if p_pagina is null or p_pagina < 1 or p_pagina > 10000
    or p_por_pagina is null or p_por_pagina < 1 or p_por_pagina > 100 then
    raise exception 'paginacion_invalida';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id_evento', e.evento_reciclaje_id,
    'entidad_administradora_id', e.entidad_administradora_id,
    'punto_reciclaje_id', e.punto_reciclaje_id,
    'nombre', e.nombre_evento, 'descripcion', e.descripcion,
    'lugar', e.lugar, 'fecha_inicio', e.fecha_inicio, 'fecha_fin', e.fecha_fin,
    'puntos_bonificacion', e.puntos_bonificacion,
    'cupos', e.cupos, 'inscritos', e.inscritos,
    'cupos_disponibles', case when e.cupos is null then null
      else greatest(e.cupos - e.inscritos, 0) end,
    'inscrito', e.inscrito
  ) order by e.fecha_inicio, e.evento_reciclaje_id), '[]'::jsonb)
    into v_resultado
    from (
      select ev.*, (select count(*)::integer from public.evento_usuario eu
        where eu.evento_reciclaje_id = ev.evento_reciclaje_id) as inscritos,
        exists (select 1 from public.evento_usuario eu
          where eu.evento_reciclaje_id = ev.evento_reciclaje_id
            and eu.usuario_id = v_usuario) as inscrito
      from public.evento_reciclaje ev
      where ev.fecha_fin > now()
      order by ev.fecha_inicio, ev.evento_reciclaje_id
      limit p_por_pagina offset (p_pagina - 1) * p_por_pagina
    ) e;
  return v_resultado;
end
$$;
revoke all on function public.app_eventos_proximos(integer,integer) from public, anon;
grant execute on function public.app_eventos_proximos(integer,integer) to authenticated;

create or replace function public.app_inscribirse_evento(p_id_evento integer)
returns jsonb
language plpgsql security definer
set search_path = pg_catalog
as $$
declare
  v_usuario integer := public.app_usuario_id();
  v_evento public.evento_reciclaje%rowtype;
begin
  if v_usuario is null then raise exception 'sesion_requerida'; end if;
  -- La misma fila serializa las altas concurrentes y la edición de cupos.
  select * into v_evento from public.evento_reciclaje
    where evento_reciclaje_id = p_id_evento for update;
  if not found then raise exception 'evento_no_encontrado'; end if;
  if v_evento.fecha_inicio <= now() then raise exception 'evento_ya_iniciado'; end if;
  if exists (select 1 from public.evento_usuario
    where evento_reciclaje_id = p_id_evento and usuario_id = v_usuario) then
    raise exception 'evento_ya_inscrito';
  end if;
  if v_evento.cupos is not null and
    (select count(*) from public.evento_usuario
      where evento_reciclaje_id = p_id_evento) >= v_evento.cupos then
    raise exception 'evento_sin_cupos';
  end if;
  insert into public.evento_usuario(evento_reciclaje_id, usuario_id)
    values (p_id_evento, v_usuario);
  return jsonb_build_object('id_evento', p_id_evento, 'inscrito', true);
exception when unique_violation then
  raise exception 'evento_ya_inscrito';
end
$$;
revoke all on function public.app_inscribirse_evento(integer) from public, anon;
grant execute on function public.app_inscribirse_evento(integer) to authenticated;

commit;
