-- Comprobación estructural sin cambios persistentes.
begin;
do $$
begin
  if to_regprocedure('public.app_comunidad_hoy(text)') is null then
    raise exception 'Falta la función de Comunidad';
  end if;
  if not has_function_privilege('authenticated', 'public.app_comunidad_hoy(text)', 'EXECUTE') then
    raise exception 'La app no puede consultar la meta comunal';
  end if;
end
$$;
rollback;
