-- F3-09: ejecutar después de 17_beneficios_vigencia.sql. No conserva datos de prueba.
begin;

do $$
declare
  v_entidad integer;
  v_usuario integer;
  v_libre integer;
  v_vigente integer;
  v_futuro integer;
  v_vencido integer;
  v_canje integer;
  v_cantidad integer;
begin
  insert into public.entidad_administradora (nombre_entidad, tipo_entidad)
    values ('Prueba temporal F3-09', 'otra') returning entidad_administradora_id into v_entidad;
  insert into public.usuario (nombre_usuario)
    values ('prueba_f309_' || substr(md5(random()::text), 1, 12)) returning usuario_id into v_usuario;
  insert into public.canjeo_beneficio (nombre_beneficio, costo_puntos, entidad_administradora_id)
    values ('Sin limite', 10, v_entidad) returning canjeo_beneficio_id into v_libre;
  insert into public.canjeo_beneficio
    (nombre_beneficio, costo_puntos, entidad_administradora_id, imagen_url, vigencia_inicio, vigencia_fin)
    values ('Vigente', 20, v_entidad, 'https://example.com/beneficio.png', now() - interval '1 day', now() + interval '1 day')
    returning canjeo_beneficio_id into v_vigente;
  insert into public.canjeo_beneficio (nombre_beneficio, costo_puntos, entidad_administradora_id, vigencia_inicio)
    values ('Futuro', 30, v_entidad, now() + interval '1 day') returning canjeo_beneficio_id into v_futuro;
  insert into public.canjeo_beneficio (nombre_beneficio, costo_puntos, entidad_administradora_id, vigencia_fin)
    values ('Vencido', 40, v_entidad, now() - interval '1 day') returning canjeo_beneficio_id into v_vencido;

  select count(*) into v_cantidad from public.app_beneficios()
    where id_beneficio = any(array[v_libre, v_vigente, v_futuro, v_vencido]);
  if v_cantidad <> 2 then raise exception 'La app debe listar solo los dos beneficios vigentes'; end if;
  if (select vigencia_fin from public.app_beneficios() where id_beneficio = v_vigente)
     is distinct from (select vigencia_fin from public.canjeo_beneficio where canjeo_beneficio_id = v_vigente) then
    raise exception 'La app debe recibir la fecha real de vencimiento';
  end if;

  begin
    insert into public.canjeo (usuario_id, canjeo_beneficio_id) values (v_usuario, v_futuro);
    raise exception 'Se permitio canjear antes del inicio';
  exception when sqlstate '55000' then
    if sqlerrm <> 'beneficio_fuera_vigencia' then raise; end if;
  end;
  begin
    insert into public.canjeo (usuario_id, canjeo_beneficio_id) values (v_usuario, v_vencido);
    raise exception 'Se permitio canjear despues del fin';
  exception when sqlstate '55000' then
    if sqlerrm <> 'beneficio_fuera_vigencia' then raise; end if;
  end;

  insert into public.canjeo (usuario_id, canjeo_beneficio_id) values (v_usuario, v_libre);
  insert into public.canjeo (usuario_id, canjeo_beneficio_id)
    values (v_usuario, v_vigente) returning canjeo_id into v_canje;
  update public.canjeo_beneficio set vigencia_fin = now() - interval '1 hour'
    where canjeo_beneficio_id = v_vigente;
  update public.canjeo set estado_canje = 'entregado' where canjeo_id = v_canje;
  if not exists (select 1 from public.canjeo where canjeo_id = v_canje and estado_canje = 'entregado') then
    raise exception 'No se debe impedir la entrega de canjes ya emitidos';
  end if;

  begin
    update public.canjeo_beneficio set vigencia_fin = now() - interval '2 days'
      where canjeo_beneficio_id = v_vigente;
    raise exception 'Se permitio una vigencia invertida';
  exception when check_violation then null;
  end;
  begin
    update public.canjeo_beneficio set imagen_url = 'javascript:alert(1)' where canjeo_beneficio_id = v_libre;
    raise exception 'Se permitio una imagen que no es HTTP/HTTPS';
  exception when check_violation then null;
  end;
end;
$$;

rollback;
