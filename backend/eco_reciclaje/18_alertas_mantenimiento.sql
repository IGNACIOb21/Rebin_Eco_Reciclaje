-- F3-10: conservar el responsable, la asignación y el estado anterior del punto.
-- Aplicar solamente en un entorno acordado, después de revisión y respaldo.
begin;

alter table public.ticket_mantenimiento
  add column if not exists asignado_admin_id integer references public.usuario(usuario_id),
  add column if not exists fecha_asignacion timestamptz,
  add column if not exists estado_previo_punto text;

-- Un reporte solo puede convertirse en un ticket. No se modifican reportes
-- ni tickets existentes; si existen duplicados, revisar antes de migrar.
create unique index if not exists uq_ticket_reporte
  on public.ticket_mantenimiento(reporte_punto_id)
  where reporte_punto_id is not null;
create index if not exists idx_ticket_admin_estado
  on public.ticket_mantenimiento(asignado_admin_id, estado_ticket);

commit;
