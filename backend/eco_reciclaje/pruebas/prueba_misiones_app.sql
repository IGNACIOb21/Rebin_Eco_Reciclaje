-- Comprobación de funciones y restricción de reclamo. Sin cambios persistentes.
-- Las pruebas de progreso, pago y concurrencia corren en PostgreSQL temporal
-- desde Backend_API-web_Eco-reciclaje/tests/misiones-app-sql.test.ts.
begin;
do $$
begin
  if to_regprocedure('public.app_misiones_semana()') is null
    or to_regprocedure('public.app_reclamar_mision(integer)') is null
    or to_regprocedure('public._progreso_mision_semana(integer,text,timestamptz,timestamptz)') is null then
    raise exception 'Faltan funciones de misiones de la app';
  end if;
  if not exists (select 1 from pg_constraint
    where conrelid = 'public.mision_reclamo'::regclass and contype = 'p') then
    raise exception 'Falta unicidad de reclamo por semana';
  end if;
  if not has_function_privilege('authenticated', 'public.app_reclamar_mision(integer)', 'EXECUTE') then
    raise exception 'La app no puede reclamar una misión';
  end if;
end
$$;
rollback;
