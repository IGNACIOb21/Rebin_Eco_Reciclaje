-- Verifica que la notificación pueda guardarse. Todo queda en rollback.
begin;
do $$
declare
  v_usuario integer;
begin
  insert into public.usuario(nombre_usuario)
    values ('prueba_sugerencia_' || substr(md5(random()::text), 1, 10))
    returning usuario_id into v_usuario;
  insert into public.notificacion(usuario_id, tipo_notificacion, mensaje)
    values (v_usuario, 'sugerencia_punto', 'Sugerencia revisada');
  if not exists (select 1 from public.notificacion where usuario_id = v_usuario
    and tipo_notificacion = 'sugerencia_punto') then
    raise exception 'No se creó la notificación de sugerencia';
  end if;
end
$$;
rollback;
