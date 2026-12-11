-- F3-13: ajustes globales para las misiones semanales de la app.
-- Requiere 22_tipo_recompensa_mision.sql y 23_misiones_app.sql.
begin;
create table if not exists public.config_gamificacion (
  clave text primary key check (clave in
    ('max_misiones_semana', 'bonus_misiones_habilitado')),
  valor jsonb not null,
  actualizado_en timestamptz not null default now(),
  constraint chk_config_gamificacion_valor check (
    (clave = 'max_misiones_semana' and jsonb_typeof(valor) = 'number'
      and valor::text ~ '^[0-9]+$'
      and (valor::text)::integer between 1 and 50)
    or (clave = 'bonus_misiones_habilitado'
      and jsonb_typeof(valor) = 'boolean')
  )
);
insert into public.config_gamificacion(clave, valor)
values ('max_misiones_semana', '10'::jsonb),
  ('bonus_misiones_habilitado', 'true'::jsonb)
on conflict (clave) do nothing;
alter table public.config_gamificacion enable row level security;
revoke all on public.config_gamificacion from public, anon, authenticated;

create or replace function public.app_misiones_semana()
returns jsonb
language plpgsql stable security definer
set search_path = pg_catalog
as $$
declare
  v_usuario integer := public.app_usuario_id();
  v_inicio timestamptz :=
    date_trunc('week', now() at time zone 'America/Santiago') at time zone 'America/Santiago';
  v_maximo integer := coalesce((select (valor::text)::integer
    from public.config_gamificacion where clave = 'max_misiones_semana'), 10);
  v_bonus boolean := coalesce((select (valor::text)::boolean
    from public.config_gamificacion where clave = 'bonus_misiones_habilitado'), true);
begin
  if v_usuario is null then raise exception 'sesion_requerida'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id_mision', m.mision_id, 'codigo', m.codigo, 'titulo', m.titulo,
      'detalle', m.detalle, 'progreso', public._progreso_mision_semana(
        v_usuario, m.metrica, v_inicio,
        ((v_inicio at time zone 'America/Santiago') + interval '7 days')
          at time zone 'America/Santiago'),
      'meta', m.meta, 'puntos', m.puntos + case when v_bonus then m.bonus else 0 end,
      'bonus', v_bonus and m.bonus > 0, 'reclamada', mr.mision_id is not null
    ) order by m.mision_id)
    from (select * from public.mision where activa
      order by mision_id limit v_maximo) m
    left join public.mision_reclamo mr
      on mr.mision_id = m.mision_id and mr.usuario_id = v_usuario
      and mr.semana = (v_inicio at time zone 'America/Santiago')::date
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
  v_maximo integer := coalesce((select (valor::text)::integer
    from public.config_gamificacion where clave = 'max_misiones_semana'), 10);
  v_bonus boolean := coalesce((select (valor::text)::boolean
    from public.config_gamificacion where clave = 'bonus_misiones_habilitado'), true);
begin
  if v_usuario is null then raise exception 'sesion_requerida'; end if;
  if not exists (select 1 from (select mision_id from public.mision
    where activa order by mision_id limit v_maximo) visibles
    where mision_id = p_id_mision) then
    raise exception 'mision_no_encontrada';
  end if;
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
  v_puntos := v_mision.puntos + case when v_bonus then v_mision.bonus else 0 end;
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
