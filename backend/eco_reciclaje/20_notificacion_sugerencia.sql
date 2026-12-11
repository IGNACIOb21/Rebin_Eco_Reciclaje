-- F4-07: categoría específica para avisar aprobación/rechazo al autor.
-- Sin BEGIN: el nuevo valor del enum debe confirmarse antes de usarse.
-- Revisar y respaldar la base de destino antes de aplicarlo.
alter type public.tipo_notificacion_enum add value if not exists 'sugerencia_punto';
