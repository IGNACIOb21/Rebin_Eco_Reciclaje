-- Ejecutar después de 18_alertas_mantenimiento.sql. No modifica datos.
begin;

do $$
begin
  if not exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'ticket_mantenimiento'
      and column_name = 'asignado_admin_id')
    or not exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'ticket_mantenimiento'
      and column_name = 'fecha_asignacion')
    or not exists (select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'ticket_mantenimiento'
      and column_name = 'estado_previo_punto') then
    raise exception 'Faltan columnas F3-10 del ticket';
  end if;
  if not exists (select 1 from pg_indexes
    where schemaname = 'public' and tablename = 'ticket_mantenimiento'
      and indexname = 'uq_ticket_reporte' and indexdef ilike '%unique%') then
    raise exception 'Falta unicidad de ticket por reporte';
  end if;
end
$$;

rollback;
