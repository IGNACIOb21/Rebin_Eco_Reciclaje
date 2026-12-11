-- F3-16: garantiza cupos aunque haya inscripciones simultáneas desde la app.
-- Requiere 21_eventos_cupos.sql. No cambia inscripciones existentes.
begin;
create or replace function public.verificar_cupo_evento()
returns trigger language plpgsql security definer
set search_path = pg_catalog
as $$
declare
  v_cupos integer;
  v_inscritos integer;
begin
  if tg_op = 'UPDATE'
    and new.evento_reciclaje_id = old.evento_reciclaje_id then
    return new;
  end if;
  -- Todos los inscritos del mismo evento esperan el mismo bloqueo.
  select cupos into v_cupos from public.evento_reciclaje
    where evento_reciclaje_id = new.evento_reciclaje_id for update;
  if not found then return new; end if; -- La FK comunicará evento inexistente.
  if v_cupos is not null then
    select count(*)::integer into v_inscritos from public.evento_usuario
      where evento_reciclaje_id = new.evento_reciclaje_id;
    if v_inscritos >= v_cupos then raise exception 'evento_sin_cupos'; end if;
  end if;
  return new;
end
$$;
revoke all on function public.verificar_cupo_evento() from public, anon, authenticated;
drop trigger if exists trg_verificar_cupo_evento on public.evento_usuario;
create trigger trg_verificar_cupo_evento
  before insert or update of evento_reciclaje_id on public.evento_usuario
  for each row execute function public.verificar_cupo_evento();

create or replace function public.impedir_reducir_cupos_evento()
returns trigger language plpgsql security definer
set search_path = pg_catalog
as $$
begin
  if new.cupos is not null and
    (old.cupos is distinct from new.cupos) and
    new.cupos < (select count(*) from public.evento_usuario
      where evento_reciclaje_id = new.evento_reciclaje_id) then
    raise exception 'cupos_menores_a_inscritos';
  end if;
  return new;
end
$$;
revoke all on function public.impedir_reducir_cupos_evento() from public, anon, authenticated;
drop trigger if exists trg_impedir_reducir_cupos_evento on public.evento_reciclaje;
create trigger trg_impedir_reducir_cupos_evento
  before update of cupos on public.evento_reciclaje
  for each row execute function public.impedir_reducir_cupos_evento();
commit;
