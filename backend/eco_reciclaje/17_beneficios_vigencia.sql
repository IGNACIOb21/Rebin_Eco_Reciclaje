-- F3-09: imagen por URL y vigencia opcional. NULL significa sin límite.
-- Conserva la firma de app_beneficios para no romper clientes existentes.
begin;

alter table public.canjeo_beneficio
  add column if not exists imagen_url text,
  add column if not exists vigencia_inicio timestamptz,
  add column if not exists vigencia_fin timestamptz;

do $$
begin
  if not exists (select 1 from pg_constraint
                  where conrelid = 'public.canjeo_beneficio'::regclass and conname = 'chk_beneficio_vigencia') then
    alter table public.canjeo_beneficio add constraint chk_beneficio_vigencia
      check (vigencia_inicio is null or vigencia_fin is null or vigencia_fin >= vigencia_inicio);
  end if;
  if not exists (select 1 from pg_constraint
                  where conrelid = 'public.canjeo_beneficio'::regclass and conname = 'chk_beneficio_imagen_url') then
    alter table public.canjeo_beneficio add constraint chk_beneficio_imagen_url
      check (imagen_url is null or (length(imagen_url) <= 2048 and imagen_url ~* '^https?://[^[:space:]]+$'));
  end if;
end;
$$;

-- La regla se aplica también a clientes antiguos de app_generar_canje y futuras
-- rutas de alta de F3-07. No impide entregar/cancelar canjes emitidos previamente.
create or replace function public.comprobar_vigencia_canje()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_inicio timestamptz;
  v_fin timestamptz;
begin
  select b.vigencia_inicio, b.vigencia_fin into v_inicio, v_fin
    from public.canjeo_beneficio b
   where b.canjeo_beneficio_id = new.canjeo_beneficio_id
     for share;
  if (v_inicio is not null and v_inicio > statement_timestamp())
     or (v_fin is not null and v_fin < statement_timestamp()) then
    raise exception 'beneficio_fuera_vigencia' using errcode = '55000';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_canje_vigencia on public.canjeo;
create trigger trg_canje_vigencia before insert on public.canjeo
  for each row execute function public.comprobar_vigencia_canje();

create or replace function public.app_beneficios()
returns table (
  id_beneficio integer, nombre text, descripcion text, costo_en_puntos integer,
  tipo text, entidad text, vigencia_fin timestamptz, tope_por_usuario integer,
  stock integer, canjeados integer
)
language sql
stable
security definer
set search_path = pg_catalog
as $$
  select b.canjeo_beneficio_id, b.nombre_beneficio::text, b.descripcion,
         b.costo_puntos, 'canje'::text, e.nombre_entidad::text,
         coalesce(b.vigencia_fin, timestamptz '2099-12-31 23:59:59-03'),
         null::integer, b.cantidad_disponible,
         (select count(*)::int from public.canjeo c
           where c.canjeo_beneficio_id = b.canjeo_beneficio_id
             and c.estado_canje not in ('cancelado', 'rechazado'))
    from public.canjeo_beneficio b
    join public.entidad_administradora e using (entidad_administradora_id)
   where coalesce(b.activo, true)
     and (b.vigencia_inicio is null or b.vigencia_inicio <= statement_timestamp())
     and (b.vigencia_fin is null or b.vigencia_fin >= statement_timestamp())
   order by b.costo_puntos, b.canjeo_beneficio_id;
$$;

commit;
