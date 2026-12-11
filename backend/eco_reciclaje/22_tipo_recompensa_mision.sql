-- F3-13: ejecutar y confirmar por separado antes de 23_misiones_app.sql.
-- PostgreSQL no deja usar un valor nuevo de enum en la misma transacción.
alter type public.tipo_movimiento_enum add value if not exists 'recompensa_mision';
