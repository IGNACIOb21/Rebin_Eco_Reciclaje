-- F3-13: misiones semanales configuradas por el panel, visibles y reclamables
-- desde la app. Requiere 12_tablas_panel.sql y 22_tipo_recompensa_mision.sql.
-- Los escaneos son reciclajes aprobados sin punto; depósitos, con punto.
-- Alinear esas dos métricas si cambia el registro F2 de la app.
begin;

create table if not exists public.mision_reclamo (
  usuario_id integer not null references public.usuario(usuario_id) on delete cascade,
  mision_id integer not null references public.mision(mision_id) on delete cascade,
  semana date not null,
  puntos_otorgados integer not null check (puntos_otorgados >= 0),
  reclamado_en timestamptz not null default now(),
  primary key (usuario_id, mision_id, semana)
);
alter table public.mision_reclamo enable row level security;
revoke all on public.mision_reclamo from public, anon, authenticated;

create or replace function public._progreso_mision_semana(
  p_usuario integer, p_metrica text, p_inicio timestamptz, p_fin timestamptz
) returns integer
language plpgsql stable security definer
set search_path = pg_catalog
as $$
begin
  return case p_metrica
    when 'materiales_distintos' then (
      select count(distinct r.categoria_residuo_id)::int from public.reciclaje r
      where r.usuario_id = p_usuario and r.estado_validacion = 'aprobado'
        and r.fecha_reciclaje >= p_inicio and r.fecha_reciclaje < p_fin)
    when 'escaneos' then (
      select count(*)::int from public.reciclaje r
      where r.usuario_id = p_usuario and r.estado_validacion = 'aprobado'
        and r.punto_reciclaje_id is null
        and r.fecha_reciclaje >= p_inicio and r.fecha_reciclaje < p_fin)
    when 'depositos' then (
      select count(*)::int from public.reciclaje r
      where r.usuario_id = p_usuario and r.estado_validacion = 'aprobado'
        and r.punto_reciclaje_id is not null
        and r.fecha_reciclaje >= p_inicio and r.fecha_reciclaje < p_fin)
    when 'reportes' then (
      select count(*)::int from public.reporte_punto r
      where r.usuario_id = p_usuario
        and r.fecha_reporte >= p_inicio and r.fecha_reporte < p_fin)
    when 'sugerencias' then (
      select count(*)::int from public.sugerencia_punto s
      where s.usuario_id = p_usuario
        and s.fecha_sugerencia >= p_inicio and s.fecha_sugerencia < p_fin)
    when 'calificaciones' then (
      select count(*)::int from public.calificacion_punto c
      where c.usuario_id = p_usuario
        and c.fecha_calificacion >= p_inicio and c.fecha_calificacion < p_fin)
    else 0
  end;
end
$$;
revoke all on function public._progreso_mision_semana(integer,text,timestamptz,timestamptz)
  from public, anon, authenticated;

create or replace function public.app_misiones_semana()
returns jsonb
language plpgsql stable security definer
set search_path = pg_catalog
as $$
declare
  v_usuario integer := public.app_usuario_id();
  v_inicio timestamptz :=
    date_trunc('week', now() at time zone 'America/Santiago') at time zone 'America/Santiago';
begin
  if v_usuario is null then raise exception 'sesion_requerida'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id_mision', m.mision_id, 'codigo', m.codigo, 'titulo', m.titulo,
      'detalle', m.detalle, 'progreso', public._progreso_mision_semana(
        v_usuario, m.metrica, v_inicio,
        ((v_inicio at time zone 'America/Santiago') + interval '7 days')
          at time zone 'America/Santiago'),
      'meta', m.meta, 'puntos', m.puntos + m.bonus, 'bonus', m.bonus > 0,
      'reclamada', mr.mision_id is not null
    ) order by m.mision_id)
    from public.mision m
    left join public.mision_reclamo mr
      on mr.mision_id = m.mision_id and mr.usuario_id = v_usuario
      and mr.semana = (v_inicio at time zone 'America/Santiago')::date
    where m.activa
  ), '[]'::jsonb);
end
$$;
revoke all on function public.app_misiones_semana() from public, anon;
grant execute on function public.app_misiones_semana() to authenticated;

create or replace function public.app_reclamar_mision(p_id_mision integer)
returns jsonb
language plpgsql security definer
set search_path = pg_catalog
as $$
declare
  v_usuario integer := public.app_usuario_id();
  v_inicio timestamptz :=
    date_trunc('week', now() at time zone 'America/Santiago') at time zone 'America/Santiago';
  v_mision public.mision%rowtype;
  v_semana date := (v_inicio at time zone 'America/Santiago')::date;
  v_puntos integer;
begin
  if v_usuario is null then raise exception 'sesion_requerida'; end if;
  select * into v_mision from public.mision
    where mision_id = p_id_mision and activa for share;
  if not found then raise exception 'mision_no_encontrada'; end if;
  if exists (
    select 1 from public.mision_reclamo
    where usuario_id = v_usuario and mision_id = p_id_mision and semana = v_semana
  ) then raise exception 'mision_ya_reclamada'; end if;
  if public._progreso_mision_semana(v_usuario, v_mision.metrica, v_inicio,
    ((v_inicio at time zone 'America/Santiago') + interval '7 days')
      at time zone 'America/Santiago') < v_mision.meta then
    raise exception 'mision_no_alcanzada';
  end if;
  v_puntos := v_mision.puntos + v_mision.bonus;
  insert into public.mision_reclamo(usuario_id, mision_id, semana, puntos_otorgados)
    values (v_usuario, p_id_mision, v_semana, v_puntos)
    on conflict do nothing;
  if not found then raise exception 'mision_ya_reclamada'; end if;
  if v_puntos > 0 then
    insert into public.movimiento_punto(usuario_id, tipo_movimiento,
      cantidad_puntos, id_referencia)
    values (v_usuario, 'recompensa_mision', v_puntos, p_id_mision);
  end if;
  return jsonb_build_object('puntos', v_puntos);
end
$$;
revoke all on function public.app_reclamar_mision(integer) from public, anon;
grant execute on function public.app_reclamar_mision(integer) to authenticated;

commit;
