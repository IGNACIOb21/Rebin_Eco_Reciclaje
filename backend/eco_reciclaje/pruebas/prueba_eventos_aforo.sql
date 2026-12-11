-- Verifica triggers de aforo sin dejar cambios.
begin;
do $$
begin
  if not exists (select 1 from pg_trigger
    where tgrelid = 'public.evento_usuario'::regclass
      and tgname = 'trg_verificar_cupo_evento' and not tgisinternal) then
    raise exception 'Falta el control de inscripciones';
  end if;
  if not exists (select 1 from pg_trigger
    where tgrelid = 'public.evento_reciclaje'::regclass
      and tgname = 'trg_impedir_reducir_cupos_evento' and not tgisinternal) then
    raise exception 'Falta el control de reducción de cupos';
  end if;
end
$$;
rollback;
