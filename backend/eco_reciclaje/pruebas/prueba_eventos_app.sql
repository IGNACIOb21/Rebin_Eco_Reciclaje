-- Humo estructural; el flujo y la concurrencia se prueban en PostgreSQL temporal.
begin;
do $$
begin
  if to_regprocedure('public.app_eventos_proximos(integer,integer)') is null
    or to_regprocedure('public.app_inscribirse_evento(integer)') is null then
    raise exception 'Faltan funciones de eventos para la app';
  end if;
  if not has_function_privilege('authenticated', 'public.app_inscribirse_evento(integer)', 'EXECUTE') then
    raise exception 'La app no puede inscribirse';
  end if;
  if has_function_privilege('anon', 'public.app_inscribirse_evento(integer)', 'EXECUTE') then
    raise exception 'Una sesión anónima no debe inscribirse';
  end if;
end
$$;
rollback;
