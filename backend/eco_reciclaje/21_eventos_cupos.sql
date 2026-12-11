-- F3-16: lugar y aforo para eventos existentes; NULL = sin límite explícito.
-- No modifica inscripciones ni eventos existentes.
alter table public.evento_reciclaje add column if not exists lugar varchar(200);
alter table public.evento_reciclaje add column if not exists cupos integer;
do $$
begin
  if not exists (select 1 from pg_constraint
    where conrelid = 'public.evento_reciclaje'::regclass
      and conname = 'chk_evento_cupos') then
    alter table public.evento_reciclaje
      add constraint chk_evento_cupos check (cupos is null or cupos > 0);
  end if;
end
$$;
