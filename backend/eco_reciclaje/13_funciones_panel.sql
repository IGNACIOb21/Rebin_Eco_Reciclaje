-- Proyecto_Eco_reciclaje (shkdlkbhpkbrfxemctdj)
-- Paso 13 (Trello F1-06): reglas de negocio en la base.
--   - registrar_reciclaje y canjear_beneficio ya existen para la app
--     (app_registrar_reciclaje y app_generar_canje, con bloqueo contra doble envío).
--   - Saldo: vista saldo_usuario y función saldo_de(usuario). Sigue siendo la suma de
--     movimiento_punto; la vista respeta RLS (cada usuario ve solo su saldo).
--   - Panel (solo administrador, quedan en auditoria):
--       api_revisar_reciclaje   aprueba o rechaza un depósito en revisión; al rechazar
--                               descuenta los puntos que se habían dado.
--       api_validar_canje       marca un canje como entregado.
--       api_cancelar_canje      cancela un canje pendiente y devuelve los puntos.
--       api_repartir_puntos_comunidad  reparte puntos del saldo de una comunidad entre
--                               sus miembros en partes iguales.
--       api_rotar_qr            cambia el secreto del QR de un punto.
--   - La app: app_niveles lee la tabla nivel y app_opiniones_punto no muestra los
--     comentarios ocultos por moderación (mismas firmas que antes).
-- Idempotente: se puede correr de nuevo sin efectos extra.

begin;

-- ---------- Saldo ----------

create or replace view public.saldo_usuario
with (security_invoker = true) as
select m.usuario_id, coalesce(sum(m.cantidad_puntos), 0)::integer as saldo
from public.movimiento_punto m
where m.usuario_id is not null
group by m.usuario_id;

revoke all on table public.saldo_usuario from anon, authenticated;
grant select on table public.saldo_usuario to authenticated;

create or replace function public.saldo_de(p_usuario integer)
returns integer
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select coalesce(sum(m.cantidad_puntos), 0)::integer
  from public.movimiento_punto m
  where m.usuario_id = p_usuario
$$;
revoke all on function public.saldo_de(integer) from public, anon, authenticated;

-- ---------- Depósitos ----------

create or replace function public.api_revisar_reciclaje(p_id integer, p_aprobar boolean, p_motivo text default null)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_antes public.reciclaje%rowtype;
  v_despues public.reciclaje%rowtype;
  v_admin integer;
  v_motivo text := nullif(btrim(p_motivo), '');
begin
  perform public.api_exigir_administrador();
  select u.usuario_id into v_admin from public.usuario u where u.auth_id = auth.uid();

  select * into v_antes from public.reciclaje where reciclaje_id = p_id for update;
  if not found then
    raise exception 'reciclaje_no_encontrado' using errcode = 'P0002';
  end if;
  if v_antes.estado_validacion <> 'en_revision' then
    raise exception 'reciclaje_ya_revisado' using errcode = '55000';
  end if;
  if p_aprobar is null or (not p_aprobar and v_motivo is null) then
    raise exception 'motivo_requerido' using errcode = '22023';
  end if;

  update public.reciclaje
     set estado_validacion = case when p_aprobar then 'aprobado' else 'rechazado' end,
         motivo_rechazo = case when p_aprobar then null else v_motivo end,
         revisado_por = v_admin,
         revisado_en = now()
   where reciclaje_id = p_id
  returning * into v_despues;

  -- Al rechazar se descuentan los puntos que el depósito había dado.
  if not p_aprobar and v_antes.puntos_obtenidos > 0 then
    insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
    values (v_antes.usuario_id, 'reciclaje_personal', -v_antes.puntos_obtenidos, p_id);
  end if;

  perform public.registrar_auditoria(
    case when p_aprobar then 'aprobar' else 'rechazar' end,
    'reciclaje', p_id::text, to_jsonb(v_antes), to_jsonb(v_despues));
  return to_jsonb(v_despues);
end;
$$;

-- ---------- Canjes ----------

create or replace function public.api_validar_canje(p_codigo text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_antes public.canjeo%rowtype;
  v_despues public.canjeo%rowtype;
begin
  perform public.api_exigir_administrador();

  select * into v_antes from public.canjeo
   where codigo_canje = upper(btrim(p_codigo))
     for update;
  if not found then
    raise exception 'canje_no_encontrado' using errcode = 'P0002';
  end if;
  if v_antes.estado_canje not in ('pendiente', 'aprobado') then
    raise exception 'canje_no_valido' using errcode = '55000';
  end if;

  update public.canjeo
     set estado_canje = 'entregado',
         fecha_validacion = now(),
         validado_por = (select u.usuario_id from public.usuario u where u.auth_id = auth.uid())
   where canjeo_id = v_antes.canjeo_id
  returning * into v_despues;

  perform public.registrar_auditoria('validar', 'canjeo', v_antes.canjeo_id::text,
    to_jsonb(v_antes), to_jsonb(v_despues));
  return to_jsonb(v_despues);
end;
$$;

create or replace function public.api_cancelar_canje(p_id integer, p_motivo text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_antes public.canjeo%rowtype;
  v_despues public.canjeo%rowtype;
  v_cobrado integer;
  v_motivo text := nullif(btrim(p_motivo), '');
begin
  perform public.api_exigir_administrador();
  if v_motivo is null then
    raise exception 'motivo_requerido' using errcode = '22023';
  end if;

  select * into v_antes from public.canjeo where canjeo_id = p_id for update;
  if not found then
    raise exception 'canje_no_encontrado' using errcode = 'P0002';
  end if;
  if v_antes.estado_canje not in ('pendiente', 'aprobado') then
    raise exception 'canje_no_cancelable' using errcode = '55000';
  end if;

  update public.canjeo
     set estado_canje = 'cancelado',
         motivo_cancelacion = v_motivo,
         validado_por = (select u.usuario_id from public.usuario u where u.auth_id = auth.uid())
   where canjeo_id = p_id
  returning * into v_despues;

  -- Devuelve exactamente lo que se cobró por este canje.
  select -coalesce(sum(m.cantidad_puntos), 0) into v_cobrado
    from public.movimiento_punto m
   where m.tipo_movimiento = 'canje_beneficio' and m.id_referencia = p_id
     and m.usuario_id = v_antes.usuario_id;
  if v_cobrado > 0 then
    insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
    values (v_antes.usuario_id, 'devolucion_canje', v_cobrado, p_id);
  end if;

  perform public.registrar_auditoria('cancelar', 'canjeo', p_id::text,
    to_jsonb(v_antes), to_jsonb(v_despues) || jsonb_build_object('puntos_devueltos', v_cobrado));
  return to_jsonb(v_despues) || jsonb_build_object('puntos_devueltos', v_cobrado);
end;
$$;

-- ---------- Comunidades ----------

create or replace function public.api_repartir_puntos_comunidad(p_comunidad integer, p_puntos integer)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_saldo integer;
  v_miembros integer;
  v_parte integer;
  v_total integer;
begin
  perform public.api_exigir_administrador();
  if p_puntos is null or p_puntos <= 0 then
    raise exception 'puntos_invalidos' using errcode = '22023';
  end if;

  -- Bloquea la comunidad: dos repartos a la vez no pueden gastar el mismo saldo.
  perform 1 from public.comunidad where comunidad_id = p_comunidad for update;
  if not found then
    raise exception 'comunidad_no_encontrada' using errcode = 'P0002';
  end if;

  select coalesce(sum(cantidad_puntos), 0) into v_saldo
    from public.movimiento_punto where comunidad_id = p_comunidad;
  if v_saldo < p_puntos then
    raise exception 'saldo_insuficiente' using errcode = '55000';
  end if;

  select count(*) into v_miembros from public.miembro_comunidad where comunidad_id = p_comunidad;
  if v_miembros = 0 then
    raise exception 'comunidad_sin_miembros' using errcode = '55000';
  end if;
  v_parte := p_puntos / v_miembros;
  if v_parte = 0 then
    raise exception 'puntos_insuficientes_para_repartir' using errcode = '22023';
  end if;
  v_total := v_parte * v_miembros;  -- el resto de la división queda en la comunidad

  insert into public.movimiento_punto (comunidad_id, tipo_movimiento, cantidad_puntos, id_referencia)
  values (p_comunidad, 'aporte_comunidad', -v_total, p_comunidad);
  insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
  select mc.usuario_id, 'aporte_comunidad', v_parte, p_comunidad
    from public.miembro_comunidad mc where mc.comunidad_id = p_comunidad;

  perform public.registrar_auditoria('repartir', 'comunidad', p_comunidad::text, null,
    jsonb_build_object('miembros', v_miembros, 'por_miembro', v_parte, 'total', v_total));
  return jsonb_build_object('miembros', v_miembros, 'por_miembro', v_parte, 'total', v_total,
                            'saldo_comunidad', v_saldo - v_total);
end;
$$;

-- ---------- QR de puntos ----------

create or replace function public.api_rotar_qr(p_punto integer)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_qr public.punto_qr%rowtype;
begin
  perform public.api_exigir_administrador();
  insert into public.punto_qr as q (punto_reciclaje_id)
  select p.punto_reciclaje_id from public.punto_reciclaje p where p.punto_reciclaje_id = p_punto
  on conflict (punto_reciclaje_id) do update
    set secreto = replace(gen_random_uuid()::text, '-', ''), actualizado_en = now()
  returning * into v_qr;
  if v_qr.punto_reciclaje_id is null then
    raise exception 'punto_no_encontrado' using errcode = 'P0002';
  end if;
  -- El secreto no se guarda en la auditoría.
  perform public.registrar_auditoria('rotar_qr', 'punto_qr', p_punto::text, null,
    jsonb_build_object('codigo', v_qr.codigo, 'actualizado_en', v_qr.actualizado_en));
  return to_jsonb(v_qr);
end;
$$;

-- Las api_* las llama el panel con una sesión de administrador (las mismas reglas que
-- api_crear_punto): authenticated puede ejecutarlas y api_exigir_administrador filtra.
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.api_revisar_reciclaje(integer, boolean, text)',
    'public.api_validar_canje(text)',
    'public.api_cancelar_canje(integer, text)',
    'public.api_repartir_puntos_comunidad(integer, integer)',
    'public.api_rotar_qr(integer)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
end $$;

-- ---------- Ajustes de la app (mismas firmas) ----------

create or replace function public.app_niveles()
returns table(nombre text, puntos_minimos integer)
language sql
stable
security definer
set search_path = public
as $$
  select n.nombre::text, n.puntos_minimos from nivel n order by n.puntos_minimos
$$;

create or replace function public.app_opiniones_punto(p_id_punto integer)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'etiquetas', coalesce((
      select jsonb_agg(jsonb_build_object('etiqueta', e.etiqueta, 'cantidad', e.cantidad) order by e.cantidad desc)
        from (
          select et as etiqueta, count(*) as cantidad
            from calificacion_punto cp, unnest(cp.etiquetas) et
           where cp.punto_reciclaje_id = p_id_punto
           group by et
        ) e
    ), '[]'::jsonb),
    'opiniones', coalesce((
      select jsonb_agg(jsonb_build_object(
               'alias', u.nombre_usuario,
               'puntuacion', cp.puntuacion,
               'comentario', cp.comentario,
               'fecha', cp.fecha_calificacion
             ) order by cp.fecha_calificacion desc)
        from calificacion_punto cp
        join usuario u on u.usuario_id = cp.usuario_id
       where cp.punto_reciclaje_id = p_id_punto
         and cp.comentario is not null
         and cp.estado_moderacion <> 'oculto'
    ), '[]'::jsonb)
  )
$$;

commit;
