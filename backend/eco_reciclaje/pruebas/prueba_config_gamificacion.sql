-- Comprueba los ajustes y sus límites sin escribir datos persistentes.
begin;
do $$
begin
  if (select count(*) from public.config_gamificacion
    where (clave = 'max_misiones_semana' and jsonb_typeof(valor) = 'number')
      or (clave = 'bonus_misiones_habilitado' and jsonb_typeof(valor) = 'boolean')) <> 2 then
    raise exception 'Faltan ajustes tipados de gamificación';
  end if;
  if has_table_privilege('authenticated', 'public.config_gamificacion', 'SELECT') then
    raise exception 'La app no debe leer directamente la configuración';
  end if;
end
$$;
rollback;
