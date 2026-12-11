-- Solo lectura de metadatos; no deja datos ni cambios.
begin;
do $$
begin
  if not exists (select 1 from information_schema.columns
    where table_schema = current_schema() and table_name = 'evento_reciclaje' and column_name = 'cupos') then
    raise exception 'Falta cupos de evento';
  end if;
  if not exists (select 1 from pg_constraint
    where conrelid = 'public.evento_reciclaje'::regclass and conname = 'chk_evento_cupos') then
    raise exception 'Falta restricción de cupos';
  end if;
end
$$;
rollback;
