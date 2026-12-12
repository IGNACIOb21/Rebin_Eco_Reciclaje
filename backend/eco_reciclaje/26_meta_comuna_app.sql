-- F3-13 / F4-12: enlaza las metas del panel con la pestaña Comunidad.
-- Requiere 07_comunidad_comuna.sql y 12_tablas_panel.sql.
-- No modifica metas ni reciclajes existentes.
begin;
create or replace function public.app_comunidad_hoy(p_comuna text)
returns jsonb
language plpgsql security definer
set search_path = pg_catalog
as $$
declare
  v_usuario integer := public.app_usuario_id();
  v_comuna text := nullif(btrim(p_comuna), '');
  v_hoy date := (now() at time zone 'America/Santiago')::date;
  v_mes date := date_trunc('month', v_hoy)::date;
  v_fin date := (v_mes + interval '1 month')::date;
  v_actual integer;
  v_vecinos integer;
  v_tuyo integer;
  v_objetivo integer;
begin
  if v_usuario is null then raise exception 'sesion_requerida'; end if;
  if v_comuna is not null and char_length(v_comuna) <= 60 then
    update public.usuario set comuna = v_comuna
      where usuario_id = v_usuario and comuna is distinct from v_comuna;
  end if;
  select m.objetivo into v_objetivo from public.meta_comuna m
    where m.comuna = v_comuna and m.mes = v_mes;
  select coalesce(sum(coalesce(r.cantidad_articulos, 1)), 0)::integer,
      count(distinct r.usuario_id)::integer
    into v_actual, v_vecinos
    from public.reciclaje r
    join public.usuario u on u.usuario_id = r.usuario_id
    left join public.punto_reciclaje p on p.punto_reciclaje_id = r.punto_reciclaje_id
    where r.estado_validacion = 'aprobado'
      and r.fecha_reciclaje >= (v_mes::timestamp at time zone 'America/Santiago')
      and r.fecha_reciclaje < (v_fin::timestamp at time zone 'America/Santiago')
      and (u.comuna = v_comuna or p.comuna = v_comuna);
  select coalesce(sum(coalesce(r.cantidad_articulos, 1)), 0)::integer
    into v_tuyo from public.reciclaje r
    where r.usuario_id = v_usuario and r.estado_validacion = 'aprobado'
      and r.fecha_reciclaje >= (v_mes::timestamp at time zone 'America/Santiago')
      and r.fecha_reciclaje < (v_fin::timestamp at time zone 'America/Santiago');
  return jsonb_build_object(
    'comuna', v_comuna, 'objetivo', v_objetivo, 'actual', v_actual,
    'vecinos', v_vecinos, 'tu_aporte', v_tuyo,
    'dias_restantes', v_fin - v_hoy, 'mes', v_mes
  );
end
$$;
revoke all on function public.app_comunidad_hoy(text) from public, anon;
grant execute on function public.app_comunidad_hoy(text) to authenticated;
commit;
