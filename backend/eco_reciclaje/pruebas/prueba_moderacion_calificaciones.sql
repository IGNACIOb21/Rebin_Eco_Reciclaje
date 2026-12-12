-- Prueba de visibilidad, sin conservar datos. Requiere 19_moderacion_calificaciones.sql.
begin;
do $$
declare
  v_punto integer;
  v_usuario integer;
  v_opinion integer;
begin
  insert into public.entidad_administradora(nombre_entidad, tipo_entidad)
    values ('Prueba temporal moderación', 'otra');
  insert into public.punto_reciclaje
    (nombre_punto, coordenada_latitud, coordenada_longitud, entidad_administradora_id)
    values ('Punto temporal moderación', 0, 0,
      (select max(entidad_administradora_id) from public.entidad_administradora))
    returning punto_reciclaje_id into v_punto;
  insert into public.usuario(nombre_usuario)
    values ('moderacion_' || substr(md5(random()::text), 1, 12))
    returning usuario_id into v_usuario;
  insert into public.calificacion_punto(punto_reciclaje_id, usuario_id, puntuacion, comentario, etiquetas)
    values (v_punto, v_usuario, 3, 'Comentario de prueba F3-11', array['oculta_temporal'])
    returning calificacion_punto_id into v_opinion;
  if not (public.app_opiniones_punto(v_punto) -> 'opiniones')::text like '%' || v_opinion || '%' then
    raise exception 'La app debe mostrar el id de opiniones visibles';
  end if;
  update public.calificacion_punto
    set estado_moderacion = 'oculto', motivo_moderacion = 'Prueba'
    where calificacion_punto_id = v_opinion;
  if (public.app_opiniones_punto(v_punto) -> 'opiniones')::text like '%Comentario de prueba F3-11%' then
    raise exception 'La app muestra un comentario oculto';
  end if;
  if (public.app_opiniones_punto(v_punto) -> 'etiquetas')::text like '%oculta_temporal%' then
    raise exception 'La app muestra etiquetas de un comentario oculto';
  end if;
end
$$;
rollback;
