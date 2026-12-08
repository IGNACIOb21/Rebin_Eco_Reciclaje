-- Proyecto_Eco_reciclaje (shkdlkbhpkbrfxemctdj)
-- Esquema base (Trello F1-01): volcado del esquema public de la nube con
--   supabase db dump --linked --project-ref shkdlkbhpkbrfxemctdj -s public
-- tomado el 2026-12-08, después de aplicar 00..14. Solo estructura: tablas, enums,
-- claves, índices, funciones, vistas, políticas RLS y permisos. Sin datos.
-- No incluye lo que vive fuera de public (trigger sobre auth.users, buckets de storage):
-- eso lo agregan 01 y 03, que crear_base.ps1 corre después de este archivo.
-- NO correr en la nube: es para crear una base nueva (local o de desarrollo).
-- Para regenerarlo, repetir el comando de arriba (necesita Docker).




SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE TYPE "public"."destino_puntos_enum" AS ENUM (
    'personal',
    'comunidad'
);


ALTER TYPE "public"."destino_puntos_enum" OWNER TO "postgres";


CREATE TYPE "public"."estado_beneficio_enum" AS ENUM (
    'pendiente',
    'disponible',
    'entregado',
    'cancelado'
);


ALTER TYPE "public"."estado_beneficio_enum" OWNER TO "postgres";


CREATE TYPE "public"."estado_canje_enum" AS ENUM (
    'pendiente',
    'aprobado',
    'entregado',
    'cancelado',
    'rechazado'
);


ALTER TYPE "public"."estado_canje_enum" OWNER TO "postgres";


CREATE TYPE "public"."estado_meta_enum" AS ENUM (
    'en_progreso',
    'completada',
    'vencida',
    'cancelada'
);


ALTER TYPE "public"."estado_meta_enum" OWNER TO "postgres";


CREATE TYPE "public"."estado_operativo_enum" AS ENUM (
    'operativo',
    'lleno',
    'mantenimiento',
    'fuera_servicio'
);


ALTER TYPE "public"."estado_operativo_enum" OWNER TO "postgres";


CREATE TYPE "public"."estado_reporte_enum" AS ENUM (
    'pendiente',
    'en_revision',
    'resuelto',
    'rechazado'
);


ALTER TYPE "public"."estado_reporte_enum" OWNER TO "postgres";


CREATE TYPE "public"."estado_ticket_enum" AS ENUM (
    'pendiente',
    'en_proceso',
    'resuelto',
    'cancelado'
);


ALTER TYPE "public"."estado_ticket_enum" OWNER TO "postgres";


CREATE TYPE "public"."rol_miembro_enum" AS ENUM (
    'administrador',
    'moderador',
    'miembro'
);


ALTER TYPE "public"."rol_miembro_enum" OWNER TO "postgres";


CREATE TYPE "public"."tipo_comunidad_enum" AS ENUM (
    'escuela',
    'junta_vecinos',
    'empresa',
    'organizacion',
    'comunidad',
    'otro'
);


ALTER TYPE "public"."tipo_comunidad_enum" OWNER TO "postgres";


CREATE TYPE "public"."tipo_elemento_enum" AS ENUM (
    'icono_mapa',
    'marco_avatar',
    'icono_app'
);


ALTER TYPE "public"."tipo_elemento_enum" OWNER TO "postgres";


CREATE TYPE "public"."tipo_entidad_enum" AS ENUM (
    'municipalidad',
    'empresa',
    'organizacion',
    'centro_reciclaje',
    'otra'
);


ALTER TYPE "public"."tipo_entidad_enum" OWNER TO "postgres";


CREATE TYPE "public"."tipo_movimiento_enum" AS ENUM (
    'reciclaje_personal',
    'aporte_comunidad',
    'canje_beneficio',
    'recompensa_logro',
    'reporte_punto',
    'calificacion_punto',
    'devolucion_canje'
);


ALTER TYPE "public"."tipo_movimiento_enum" OWNER TO "postgres";


CREATE TYPE "public"."tipo_notificacion_enum" AS ENUM (
    'punto_lleno',
    'reporte_actualizado',
    'logro_desbloqueado',
    'evento',
    'canje',
    'mantenimiento'
);


ALTER TYPE "public"."tipo_notificacion_enum" OWNER TO "postgres";


CREATE TYPE "public"."tipo_reporte_enum" AS ENUM (
    'contenedor_lleno',
    'danio_estructura',
    'suciedad_alrededor',
    'ubicacion_incorrecta',
    'otro'
);


ALTER TYPE "public"."tipo_reporte_enum" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."_progreso_logro"("p_usuario" integer, "p_metrica" "text") RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select case
    when p_metrica = 'reciclajes' then
      (select coalesce(sum(cantidad_articulos), count(*))::int from reciclaje where usuario_id = p_usuario)
    when p_metrica = 'reportes' then
      (select count(*)::int from reporte_punto where usuario_id = p_usuario)
    when p_metrica = 'calificaciones' then
      (select count(*)::int from calificacion_punto where usuario_id = p_usuario)
    when p_metrica = 'racha' then
      public._racha_maxima(p_usuario)
    when p_metrica like 'categoria:%' then
      (select coalesce(sum(coalesce(r.cantidad_articulos, 1)), 0)::int
         from reciclaje r
         join categoria_residuo c on c.categoria_residuo_id = r.categoria_residuo_id
        where r.usuario_id = p_usuario
          and c.codigo = substr(p_metrica, 11))
    else 0
  end
$$;


ALTER FUNCTION "public"."_progreso_logro"("p_usuario" integer, "p_metrica" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."_racha"("p_usuario" integer) RETURNS integer
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_hoy date := (now() at time zone 'America/Santiago')::date;
  v_dia date;
  v_racha integer := 0;
begin
  if exists (
    select 1 from reciclaje
     where usuario_id = p_usuario
       and (fecha_reciclaje at time zone 'America/Santiago')::date = v_hoy
  ) then
    v_dia := v_hoy;
  else
    v_dia := v_hoy - 1;
  end if;
  while exists (
    select 1 from reciclaje
     where usuario_id = p_usuario
       and (fecha_reciclaje at time zone 'America/Santiago')::date = v_dia
  ) loop
    v_racha := v_racha + 1;
    v_dia := v_dia - 1;
  end loop;
  return v_racha;
end;
$$;


ALTER FUNCTION "public"."_racha"("p_usuario" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."_racha_maxima"("p_usuario" integer) RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce(max(largo), 0)::int
    from (
      select count(*) as largo
        from (
          select d, d - (row_number() over (order by d))::int as grupo
            from (
              select distinct (fecha_reciclaje at time zone 'America/Santiago')::date as d
                from reciclaje
               where usuario_id = p_usuario
            ) dias
        ) islas
       group by grupo
    ) rachas
$$;


ALTER FUNCTION "public"."_racha_maxima"("p_usuario" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_cancelar_canje"("p_id" integer, "p_motivo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
declare
  v_antes public.canjeo%rowtype;
  v_despues public.canjeo%rowtype;
  v_cobrado integer;
  v_motivo text := nullif(btrim(p_motivo), '');
begin
  perform public.api_exigir_administrador();
  if v_motivo is null then
    raise exception 'motivo_requerido' using errcode = '22023';
  end if;

  select * into v_antes from public.canjeo where canjeo_id = p_id for update;
  if not found then
    raise exception 'canje_no_encontrado' using errcode = 'P0002';
  end if;
  if v_antes.estado_canje not in ('pendiente', 'aprobado') then
    raise exception 'canje_no_cancelable' using errcode = '55000';
  end if;

  update public.canjeo
     set estado_canje = 'cancelado',
         motivo_cancelacion = v_motivo,
         validado_por = (select u.usuario_id from public.usuario u where u.auth_id = auth.uid())
   where canjeo_id = p_id
  returning * into v_despues;

  -- Devuelve exactamente lo que se cobró por este canje.
  select -coalesce(sum(m.cantidad_puntos), 0) into v_cobrado
    from public.movimiento_punto m
   where m.tipo_movimiento = 'canje_beneficio' and m.id_referencia = p_id
     and m.usuario_id = v_antes.usuario_id;
  if v_cobrado > 0 then
    insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
    values (v_antes.usuario_id, 'devolucion_canje', v_cobrado, p_id);
  end if;

  perform public.registrar_auditoria('cancelar', 'canjeo', p_id::text,
    to_jsonb(v_antes), to_jsonb(v_despues) || jsonb_build_object('puntos_devueltos', v_cobrado));
  return to_jsonb(v_despues) || jsonb_build_object('puntos_devueltos', v_cobrado);
end;
$$;


ALTER FUNCTION "public"."api_cancelar_canje"("p_id" integer, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_crear_punto"("p_nombre" "text", "p_direccion" "text", "p_comuna" "text", "p_latitud" numeric, "p_longitud" numeric, "p_entidad" integer, "p_materiales" integer[]) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
DECLARE v_punto public.punto_reciclaje%ROWTYPE;
BEGIN
  PERFORM public.api_exigir_administrador();
  IF p_nombre IS NULL OR length(trim(p_nombre)) = 0 OR length(p_nombre) > 100 OR
     p_direccion IS NULL OR length(trim(p_direccion)) = 0 OR length(p_direccion) > 200 OR
     p_comuna IS NULL OR length(trim(p_comuna)) = 0 OR length(p_comuna) > 60 OR
     p_latitud IS NULL OR p_latitud NOT BETWEEN -90 AND 90 OR
     p_longitud IS NULL OR p_longitud NOT BETWEEN -180 AND 180 OR
     p_entidad IS NULL OR NOT EXISTS (SELECT 1 FROM public.entidad_administradora WHERE entidad_administradora_id = p_entidad) OR
     p_materiales IS NULL OR cardinality(p_materiales) NOT BETWEEN 1 AND 25 OR
     (SELECT count(DISTINCT x) FROM unnest(p_materiales) AS x) <> cardinality(p_materiales) OR
     (SELECT count(*) FROM public.categoria_residuo WHERE categoria_residuo_id = ANY(p_materiales)) <> cardinality(p_materiales) THEN
    RAISE EXCEPTION 'Datos inválidos' USING ERRCODE = '22023';
  END IF;
  INSERT INTO public.punto_reciclaje(nombre_punto,direccion_completa,comuna,coordenada_latitud,coordenada_longitud,entidad_administradora_id)
  VALUES (trim(p_nombre),trim(p_direccion),trim(p_comuna),p_latitud,p_longitud,p_entidad)
  RETURNING * INTO v_punto;
  INSERT INTO public.punto_categoria(punto_reciclaje_id,categoria_residuo_id)
    SELECT v_punto.punto_reciclaje_id,x FROM unnest(p_materiales) AS x;
  RETURN to_jsonb(v_punto) || jsonb_build_object('materiales',to_jsonb(p_materiales));
END;
$$;


ALTER FUNCTION "public"."api_crear_punto"("p_nombre" "text", "p_direccion" "text", "p_comuna" "text", "p_latitud" numeric, "p_longitud" numeric, "p_entidad" integer, "p_materiales" integer[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_desactivar_punto"("p_id" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
DECLARE v_punto public.punto_reciclaje%ROWTYPE;
BEGIN
  PERFORM public.api_exigir_administrador();
  UPDATE public.punto_reciclaje SET estado_operativo = 'fuera_servicio'
    WHERE punto_reciclaje_id = p_id RETURNING * INTO v_punto;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN to_jsonb(v_punto);
END;
$$;


ALTER FUNCTION "public"."api_desactivar_punto"("p_id" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_exigir_administrador"() RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
BEGIN
  IF auth.uid() IS NULL OR coalesce((auth.jwt() ->> 'is_anonymous')::boolean, true) THEN
    RAISE EXCEPTION 'Acceso denegado' USING ERRCODE = '42501';
  END IF;
  PERFORM 1 FROM public.usuario u
  JOIN public.usuario_rol ur ON ur.usuario_id = u.usuario_id
  JOIN public.rol r ON r.rol_id = ur.rol_id
  WHERE u.auth_id = auth.uid() AND u.activo IS TRUE AND r.nombre = 'administrador'
  FOR SHARE OF u, ur, r;
  IF NOT FOUND THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE = '42501'; END IF;
END;
$$;


ALTER FUNCTION "public"."api_exigir_administrador"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_reactivar_punto"("p_id" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
DECLARE v_punto public.punto_reciclaje%ROWTYPE;
BEGIN
  PERFORM public.api_exigir_administrador();
  UPDATE public.punto_reciclaje SET estado_operativo = 'operativo'
    WHERE punto_reciclaje_id = p_id AND estado_operativo = 'fuera_servicio' RETURNING * INTO v_punto;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN to_jsonb(v_punto);
END;
$$;


ALTER FUNCTION "public"."api_reactivar_punto"("p_id" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_repartir_puntos_comunidad"("p_comunidad" integer, "p_puntos" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
declare
  v_saldo integer;
  v_miembros integer;
  v_parte integer;
  v_total integer;
begin
  perform public.api_exigir_administrador();
  if p_puntos is null or p_puntos <= 0 then
    raise exception 'puntos_invalidos' using errcode = '22023';
  end if;

  -- Bloquea la comunidad: dos repartos a la vez no pueden gastar el mismo saldo.
  perform 1 from public.comunidad where comunidad_id = p_comunidad for update;
  if not found then
    raise exception 'comunidad_no_encontrada' using errcode = 'P0002';
  end if;

  select coalesce(sum(cantidad_puntos), 0) into v_saldo
    from public.movimiento_punto where comunidad_id = p_comunidad;
  if v_saldo < p_puntos then
    raise exception 'saldo_insuficiente' using errcode = '55000';
  end if;

  select count(*) into v_miembros from public.miembro_comunidad where comunidad_id = p_comunidad;
  if v_miembros = 0 then
    raise exception 'comunidad_sin_miembros' using errcode = '55000';
  end if;
  v_parte := p_puntos / v_miembros;
  if v_parte = 0 then
    raise exception 'puntos_insuficientes_para_repartir' using errcode = '22023';
  end if;
  v_total := v_parte * v_miembros;  -- el resto de la división queda en la comunidad

  insert into public.movimiento_punto (comunidad_id, tipo_movimiento, cantidad_puntos, id_referencia)
  values (p_comunidad, 'aporte_comunidad', -v_total, p_comunidad);
  insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
  select mc.usuario_id, 'aporte_comunidad', v_parte, p_comunidad
    from public.miembro_comunidad mc where mc.comunidad_id = p_comunidad;

  perform public.registrar_auditoria('repartir', 'comunidad', p_comunidad::text, null,
    jsonb_build_object('miembros', v_miembros, 'por_miembro', v_parte, 'total', v_total));
  return jsonb_build_object('miembros', v_miembros, 'por_miembro', v_parte, 'total', v_total,
                            'saldo_comunidad', v_saldo - v_total);
end;
$$;


ALTER FUNCTION "public"."api_repartir_puntos_comunidad"("p_comunidad" integer, "p_puntos" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_revisar_reciclaje"("p_id" integer, "p_aprobar" boolean, "p_motivo" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
declare
  v_antes public.reciclaje%rowtype;
  v_despues public.reciclaje%rowtype;
  v_admin integer;
  v_motivo text := nullif(btrim(p_motivo), '');
begin
  perform public.api_exigir_administrador();
  select u.usuario_id into v_admin from public.usuario u where u.auth_id = auth.uid();

  select * into v_antes from public.reciclaje where reciclaje_id = p_id for update;
  if not found then
    raise exception 'reciclaje_no_encontrado' using errcode = 'P0002';
  end if;
  if v_antes.estado_validacion <> 'en_revision' then
    raise exception 'reciclaje_ya_revisado' using errcode = '55000';
  end if;
  if p_aprobar is null or (not p_aprobar and v_motivo is null) then
    raise exception 'motivo_requerido' using errcode = '22023';
  end if;

  update public.reciclaje
     set estado_validacion = case when p_aprobar then 'aprobado' else 'rechazado' end,
         motivo_rechazo = case when p_aprobar then null else v_motivo end,
         revisado_por = v_admin,
         revisado_en = now()
   where reciclaje_id = p_id
  returning * into v_despues;

  -- Al rechazar se descuentan los puntos que el depósito había dado.
  if not p_aprobar and v_antes.puntos_obtenidos > 0 then
    insert into public.movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
    values (v_antes.usuario_id, 'reciclaje_personal', -v_antes.puntos_obtenidos, p_id);
  end if;

  perform public.registrar_auditoria(
    case when p_aprobar then 'aprobar' else 'rechazar' end,
    'reciclaje', p_id::text, to_jsonb(v_antes), to_jsonb(v_despues));
  return to_jsonb(v_despues);
end;
$$;


ALTER FUNCTION "public"."api_revisar_reciclaje"("p_id" integer, "p_aprobar" boolean, "p_motivo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_rotar_qr"("p_punto" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
declare
  v_qr public.punto_qr%rowtype;
begin
  perform public.api_exigir_administrador();
  insert into public.punto_qr as q (punto_reciclaje_id)
  select p.punto_reciclaje_id from public.punto_reciclaje p where p.punto_reciclaje_id = p_punto
  on conflict (punto_reciclaje_id) do update
    set secreto = replace(gen_random_uuid()::text, '-', ''), actualizado_en = now()
  returning * into v_qr;
  if v_qr.punto_reciclaje_id is null then
    raise exception 'punto_no_encontrado' using errcode = 'P0002';
  end if;
  -- El secreto no se guarda en la auditoría.
  perform public.registrar_auditoria('rotar_qr', 'punto_qr', p_punto::text, null,
    jsonb_build_object('codigo', v_qr.codigo, 'actualizado_en', v_qr.actualizado_en));
  return to_jsonb(v_qr);
end;
$$;


ALTER FUNCTION "public"."api_rotar_qr"("p_punto" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."api_validar_canje"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
declare
  v_antes public.canjeo%rowtype;
  v_despues public.canjeo%rowtype;
begin
  perform public.api_exigir_administrador();

  select * into v_antes from public.canjeo
   where codigo_canje = upper(btrim(p_codigo))
     for update;
  if not found then
    raise exception 'canje_no_encontrado' using errcode = 'P0002';
  end if;
  if v_antes.estado_canje not in ('pendiente', 'aprobado') then
    raise exception 'canje_no_valido' using errcode = '55000';
  end if;

  update public.canjeo
     set estado_canje = 'entregado',
         fecha_validacion = now(),
         validado_por = (select u.usuario_id from public.usuario u where u.auth_id = auth.uid())
   where canjeo_id = v_antes.canjeo_id
  returning * into v_despues;

  perform public.registrar_auditoria('validar', 'canjeo', v_antes.canjeo_id::text,
    to_jsonb(v_antes), to_jsonb(v_despues));
  return to_jsonb(v_despues);
end;
$$;


ALTER FUNCTION "public"."api_validar_canje"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_actividad_comuna"("p_comuna" "text", "p_limite" integer DEFAULT 30) RETURNS TABLE("tipo" "text", "alias" "text", "texto" "text", "fecha" timestamp with time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select * from (
    select
      'reciclaje'::text,
      case when u.oculto_ranking then 'Un vecino' else u.nombre_usuario::text end,
      'recicló ' || coalesce(r.cantidad_articulos, 1) || ' ' ||
        case when coalesce(r.cantidad_articulos, 1) = 1 then 'objeto' else 'objetos' end ||
        ' de ' || lower(c.nombre_categoria),
      r.fecha_reciclaje
    from reciclaje r
    join usuario u on u.usuario_id = r.usuario_id
    join categoria_residuo c on c.categoria_residuo_id = r.categoria_residuo_id
    left join punto_reciclaje p on p.punto_reciclaje_id = r.punto_reciclaje_id
    where r.fecha_reciclaje > now() - interval '14 days'
      and (u.comuna = p_comuna or p.comuna = p_comuna)
    union all
    select
      'reporte'::text,
      case when u.oculto_ranking then 'Un vecino' else u.nombre_usuario::text end,
      'avisó un problema en ' || p.nombre_punto,
      rp.fecha_reporte
    from reporte_punto rp
    join usuario u on u.usuario_id = rp.usuario_id
    join punto_reciclaje p on p.punto_reciclaje_id = rp.punto_reciclaje_id
    where rp.fecha_reporte > now() - interval '14 days'
      and p.comuna = p_comuna
  ) a (tipo, alias, texto, fecha)
  order by fecha desc
  limit greatest(least(coalesce(p_limite, 30), 100), 1)
$$;


ALTER FUNCTION "public"."app_actividad_comuna"("p_comuna" "text", "p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_beneficios"() RETURNS TABLE("id_beneficio" integer, "nombre" "text", "descripcion" "text", "costo_en_puntos" integer, "tipo" "text", "entidad" "text", "vigencia_fin" timestamp with time zone, "tope_por_usuario" integer, "stock" integer, "canjeados" integer)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    b.canjeo_beneficio_id,
    b.nombre_beneficio::text,
    b.descripcion,
    b.costo_puntos,
    'canje',
    e.nombre_entidad::text,
    timestamptz '2099-12-31 23:59:59-03',
    null::integer,
    b.cantidad_disponible,
    (select count(*)::int from canjeo c
      where c.canjeo_beneficio_id = b.canjeo_beneficio_id
        and c.estado_canje not in ('cancelado', 'rechazado'))
  from canjeo_beneficio b
  join entidad_administradora e on e.entidad_administradora_id = b.entidad_administradora_id
  where coalesce(b.activo, true)
  order by b.costo_puntos
$$;


ALTER FUNCTION "public"."app_beneficios"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_calificar"("p_id_punto" integer, "p_puntuacion" integer, "p_etiquetas" "text"[] DEFAULT NULL::"text"[], "p_comentario" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_comentario text := nullif(btrim(p_comentario), '');
  v_nueva boolean;
  v_puntos integer := 0;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if not exists (select 1 from punto_reciclaje where punto_reciclaje_id = p_id_punto) then
    raise exception 'punto_no_encontrado';
  end if;
  if p_puntuacion is null or p_puntuacion < 1 or p_puntuacion > 5 then
    raise exception 'puntuacion_invalida';
  end if;
  if v_comentario is not null and char_length(v_comentario) > 500 then
    raise exception 'comentario_invalido';
  end if;
  if p_etiquetas is not null and (
    cardinality(p_etiquetas) > 6
    or exists (select 1 from unnest(p_etiquetas) e where char_length(e) not between 1 and 40)
  ) then
    raise exception 'etiquetas_invalidas';
  end if;

  -- Bloquea al usuario: dos llamadas simultáneas no pueden ver ambas la
  -- calificación como nueva y pagar dos veces.
  perform 1 from usuario where usuario_id = v_usuario for update;

  v_nueva := not exists (
    select 1 from calificacion_punto
     where punto_reciclaje_id = p_id_punto and usuario_id = v_usuario
  );

  insert into calificacion_punto (punto_reciclaje_id, usuario_id, puntuacion, comentario, etiquetas)
  values (p_id_punto, v_usuario, p_puntuacion, v_comentario, p_etiquetas)
  on conflict (punto_reciclaje_id, usuario_id) do update
    set puntuacion = excluded.puntuacion,
        comentario = excluded.comentario,
        etiquetas = excluded.etiquetas,
        fecha_calificacion = now();

  -- Solo la primera calificación de cada punto da puntos.
  if v_nueva then
    v_puntos := 3;
    insert into movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
    values (v_usuario, 'calificacion_punto', v_puntos, p_id_punto);
  end if;

  return jsonb_build_object('puntos', v_puntos);
end;
$$;


ALTER FUNCTION "public"."app_calificar"("p_id_punto" integer, "p_puntuacion" integer, "p_etiquetas" "text"[], "p_comentario" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_comunidad_hoy"("p_comuna" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_comuna text := nullif(btrim(p_comuna), '');
  v_hoy date := (now() at time zone 'America/Santiago')::date;
  v_mes date := date_trunc('month', v_hoy)::date;
  v_actual integer;
  v_vecinos integer;
  v_tuyo integer;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if v_comuna is not null and char_length(v_comuna) <= 60 then
    update usuario set comuna = v_comuna
     where usuario_id = v_usuario and comuna is distinct from v_comuna;
  end if;

  select coalesce(sum(coalesce(r.cantidad_articulos, 1)), 0),
         count(distinct r.usuario_id)
    into v_actual, v_vecinos
    from reciclaje r
    join usuario u on u.usuario_id = r.usuario_id
    left join punto_reciclaje p on p.punto_reciclaje_id = r.punto_reciclaje_id
   where (r.fecha_reciclaje at time zone 'America/Santiago')::date >= v_mes
     and (u.comuna = v_comuna or p.comuna = v_comuna);

  select coalesce(sum(coalesce(cantidad_articulos, 1)), 0) into v_tuyo
    from reciclaje
   where usuario_id = v_usuario
     and (fecha_reciclaje at time zone 'America/Santiago')::date >= v_mes;

  return jsonb_build_object(
    'comuna', v_comuna,
    -- Sin metas por comuna en este esquema: la app muestra solo el total.
    'objetivo', null,
    'actual', v_actual,
    'vecinos', v_vecinos,
    'tu_aporte', v_tuyo,
    'dias_restantes', ((v_mes + interval '1 month')::date - v_hoy),
    'mes', v_mes
  );
end;
$$;


ALTER FUNCTION "public"."app_comunidad_hoy"("p_comuna" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_comunidades"("p_comuna" "text" DEFAULT NULL::"text") RETURNS TABLE("id" integer, "nombre" "text", "descripcion" "text", "comuna" "text", "tipo" "text", "miembros" integer, "es_miembro" boolean, "mi_rol" "text", "puntos_semana" integer)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    c.comunidad_id,
    c.nombre_comunidad::text,
    c.descripcion_comunidad,
    c.comuna::text,
    c.tipo_comunidad::text,
    (select count(*)::int from miembro_comunidad m where m.comunidad_id = c.comunidad_id),
    exists (select 1 from miembro_comunidad m
             where m.comunidad_id = c.comunidad_id and m.usuario_id = public.app_usuario_id()),
    (select m.rol_miembro::text from miembro_comunidad m
      where m.comunidad_id = c.comunidad_id and m.usuario_id = public.app_usuario_id()),
    (select coalesce(sum(r.puntos_obtenidos), 0)::int
       from reciclaje r
       join miembro_comunidad m on m.usuario_id = r.usuario_id and m.comunidad_id = c.comunidad_id
      where r.fecha_reciclaje > now() - interval '7 days')
  from comunidad c
  where p_comuna is null or c.comuna = p_comuna
  order by 7 desc, 6 desc, c.nombre_comunidad
  limit 100
$$;


ALTER FUNCTION "public"."app_comunidades"("p_comuna" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_crear_comunidad"("p_nombre" "text", "p_descripcion" "text" DEFAULT NULL::"text", "p_comuna" "text" DEFAULT NULL::"text") RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_nombre text := btrim(p_nombre);
  v_id integer;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if v_nombre is null or char_length(v_nombre) not between 3 and 100 then
    raise exception 'nombre_invalido';
  end if;
  if char_length(coalesce(p_descripcion, '')) > 500 then
    raise exception 'descripcion_invalida';
  end if;
  if (select count(*) from comunidad where creador_id = v_usuario) >= 3 then
    raise exception 'limite_comunidades';
  end if;

  insert into comunidad (nombre_comunidad, descripcion_comunidad, tipo_comunidad, creador_id, comuna)
  values (v_nombre, nullif(btrim(p_descripcion), ''), 'junta_vecinos', v_usuario, nullif(btrim(p_comuna), ''))
  returning comunidad_id into v_id;

  insert into foro (comunidad_id, nombre) values (v_id, 'Anuncios de ' || left(v_nombre, 80));
  insert into miembro_comunidad (comunidad_id, usuario_id, rol_miembro)
  values (v_id, v_usuario, 'administrador');
  return v_id;
end;
$$;


ALTER FUNCTION "public"."app_crear_comunidad"("p_nombre" "text", "p_descripcion" "text", "p_comuna" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_generar_canje"("p_id_beneficio" integer) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_beneficio canjeo_beneficio%rowtype;
  v_saldo integer;
  v_canjeados integer;
  v_codigo text;
  v_canje integer;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  -- Las cuentas anónimas no canjean: hay que registrar un correo primero.
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    raise exception 'requiere_cuenta';
  end if;

  -- Bloquea al usuario para que dos canjes simultáneos no gasten el mismo saldo.
  perform 1 from usuario where usuario_id = v_usuario for update;

  -- Bloquea también el beneficio: dos usuarios no pueden llevarse la última
  -- unidad del stock al mismo tiempo.
  select * into v_beneficio from canjeo_beneficio
   where canjeo_beneficio_id = p_id_beneficio
     for update;
  if not found or not coalesce(v_beneficio.activo, true) then
    raise exception 'beneficio_no_disponible';
  end if;
  if v_beneficio.cantidad_disponible is not null then
    select count(*) into v_canjeados from canjeo
     where canjeo_beneficio_id = p_id_beneficio
       and estado_canje not in ('cancelado', 'rechazado');
    if v_canjeados >= v_beneficio.cantidad_disponible then
      raise exception 'sin_stock';
    end if;
  end if;
  select coalesce(sum(cantidad_puntos), 0) into v_saldo
    from movimiento_punto where usuario_id = v_usuario;
  if v_saldo < v_beneficio.costo_puntos then
    raise exception 'saldo_insuficiente';
  end if;

  loop
    v_codigo := upper(substr(md5(gen_random_uuid()::text), 1, 8));
    exit when not exists (select 1 from canjeo where codigo_canje = v_codigo);
  end loop;

  insert into canjeo (usuario_id, canjeo_beneficio_id, estado_canje, codigo_canje)
  values (v_usuario, p_id_beneficio, 'pendiente', v_codigo)
  returning canjeo_id into v_canje;

  insert into movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
  values (v_usuario, 'canje_beneficio', -v_beneficio.costo_puntos, v_canje);

  return jsonb_build_object(
    'codigo_canje', v_codigo,
    'costo', v_beneficio.costo_puntos,
    'saldo', v_saldo - v_beneficio.costo_puntos
  );
end;
$$;


ALTER FUNCTION "public"."app_generar_canje"("p_id_beneficio" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_guardar_alias"("p_alias" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_alias text := btrim(p_alias);
begin
  if public.app_usuario_id() is null then
    raise exception 'sesion_requerida';
  end if;
  if v_alias is null or char_length(v_alias) < 3 or char_length(v_alias) > 30 then
    raise exception 'alias_invalido';
  end if;
  update usuario set nombre_usuario = v_alias where auth_id = auth.uid();
end;
$$;


ALTER FUNCTION "public"."app_guardar_alias"("p_alias" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_logros"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'codigo', g.codigo,
             'nombre', g.nombre,
             'descripcion', g.descripcion,
             'progreso', public._progreso_logro(v_usuario, g.metrica),
             'niveles', g.niveles,
             'nivel_obtenido', g.obtenidos
           ) order by g.orden)
      from (
        select
          l.codigo,
          (array_agg(l.nombre order by l.umbral_logro))[1] as nombre,
          (array_agg(l.descripcion order by l.umbral_logro))[1] as descripcion,
          max(l.metrica) as metrica,
          jsonb_agg(jsonb_build_object('meta', l.umbral_logro, 'puntos', l.puntos_recompensa)
                    order by l.umbral_logro) as niveles,
          count(lu.logro_usuario_id) as obtenidos,
          min(l.logro_id) as orden
        from logro l
        left join logro_usuario lu
          on lu.logro_id = l.logro_id and lu.usuario_id = v_usuario
        where l.codigo is not null and l.metrica is not null
        group by l.codigo
      ) g
  ), '[]'::jsonb);
end;
$$;


ALTER FUNCTION "public"."app_logros"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_mi_perfil"("p_movimientos" integer DEFAULT 10) RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario usuario%rowtype;
  v_resumen record;
begin
  select * into v_usuario from usuario where auth_id = auth.uid();
  if not found then
    raise exception 'usuario_no_registrado';
  end if;
  select * into v_resumen from public.app_mi_resumen();

  return jsonb_build_object(
    'id_usuario', auth.uid()::text,
    'correo_electronico', v_usuario.correo_electronico,
    'alias', v_usuario.nombre_usuario,
    'url_imagen_perfil', v_usuario.url_imagen_perfil,
    'fecha_creacion', v_usuario.fecha_registro,
    'saldo', greatest(v_resumen.saldo, 0),
    'acumulado', greatest(v_resumen.acumulado, 0),
    'racha', v_resumen.racha,
    'escaneados', (select count(*) from reciclaje where usuario_id = v_usuario.usuario_id),
    'reportes', (select count(*) from reporte_punto where usuario_id = v_usuario.usuario_id),
    'logros', (select count(*) from logro_usuario where usuario_id = v_usuario.usuario_id),
    'movimientos', coalesce((
      select jsonb_agg(x order by x.fecha desc)
        from (
          select
            case m.tipo_movimiento::text
              when 'reciclaje_personal' then
                case when r.punto_reciclaje_id is null then 'escaneo' else 'deposito' end
              when 'canje_beneficio' then 'canje'
              when 'devolucion_canje' then 'canje'
              when 'reporte_punto' then 'reporte'
              when 'calificacion_punto' then 'valoracion'
              when 'recompensa_logro' then 'racha'
              else 'ajuste'
            end as tipo_referencia,
            m.cantidad_puntos as cantidad,
            m.fecha_movimiento as fecha
          from movimiento_punto m
          left join reciclaje r
            on m.tipo_movimiento = 'reciclaje_personal'
           and r.reciclaje_id = m.id_referencia
          where m.usuario_id = v_usuario.usuario_id
          order by m.fecha_movimiento desc
          limit greatest(least(p_movimientos, 50), 0)
        ) x
    ), '[]'::jsonb)
  );
end;
$$;


ALTER FUNCTION "public"."app_mi_perfil"("p_movimientos" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_mi_resumen"() RETURNS TABLE("saldo" integer, "acumulado" integer, "racha" integer)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    coalesce(sum(m.cantidad_puntos), 0)::integer,
    coalesce(sum(m.cantidad_puntos) filter (
      where m.cantidad_puntos > 0
        and m.tipo_movimiento not in ('canje_beneficio', 'devolucion_canje')
    ), 0)::integer,
    public._racha(public.app_usuario_id())
  from movimiento_punto m
  where m.usuario_id = public.app_usuario_id()
$$;


ALTER FUNCTION "public"."app_mi_resumen"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_miembros_comunidad"("p_id" integer) RETURNS TABLE("alias" "text", "puntos" integer, "rol" "text", "es_yo" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    u.nombre_usuario::text,
    coalesce((select sum(mp.cantidad_puntos)::int from movimiento_punto mp
               where mp.usuario_id = u.usuario_id and mp.cantidad_puntos > 0
                 and mp.tipo_movimiento not in ('canje_beneficio', 'devolucion_canje')), 0),
    m.rol_miembro::text,
    u.usuario_id = public.app_usuario_id()
  from miembro_comunidad m
  join usuario u on u.usuario_id = m.usuario_id
  where m.comunidad_id = p_id
  order by 2 desc
  limit 100
$$;


ALTER FUNCTION "public"."app_miembros_comunidad"("p_id" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_mis_canjes"() RETURNS TABLE("id_canje" integer, "codigo_canje" "text", "estado" "text", "beneficio" "text", "entidad" "text", "costo" integer, "fecha_generacion" timestamp with time zone, "fecha_validacion" timestamp with time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    c.canjeo_id,
    coalesce(c.codigo_canje, '')::text,
    case c.estado_canje::text
      when 'entregado' then 'validado'
      when 'cancelado' then 'cancelado'
      when 'rechazado' then 'cancelado'
      else 'pendiente'
    end,
    b.nombre_beneficio::text,
    e.nombre_entidad::text,
    b.costo_puntos,
    c.fecha,
    c.fecha_validacion
  from canjeo c
  join canjeo_beneficio b on b.canjeo_beneficio_id = c.canjeo_beneficio_id
  join entidad_administradora e on e.entidad_administradora_id = b.entidad_administradora_id
  where c.usuario_id = public.app_usuario_id()
  order by c.fecha desc
$$;


ALTER FUNCTION "public"."app_mis_canjes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_mis_postulaciones"() RETURNS TABLE("id" "text", "nombre" "text", "estado" "text", "motivo_rechazo" "text", "fecha_registro" timestamp with time zone)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select s.servicio_tercero_id::text, s.nombre::text, s.estado::text, s.motivo_rechazo, s.fecha_registro
    from servicio_tercero s
   where s.usuario_id = public.app_usuario_id()
   order by s.fecha_registro desc
$$;


ALTER FUNCTION "public"."app_mis_postulaciones"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_mis_reportes"() RETURNS TABLE("id_punto" integer, "punto" "text", "tipo_reporte" "text", "comentario" "text", "fecha" timestamp with time zone, "estado_alerta" "text", "fue_fundada" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    r.punto_reciclaje_id,
    p.nombre_punto::text,
    coalesce(r.subtipo, r.tipo_reporte::text),
    r.descripcion_reporte,
    r.fecha_reporte,
    case r.estado_reporte::text
      when 'pendiente' then 'recibida'
      when 'en_revision' then 'en_atencion'
      else 'resuelta'
    end,
    case r.estado_reporte::text
      when 'resuelto' then true
      when 'rechazado' then false
    end
  from reporte_punto r
  join punto_reciclaje p on p.punto_reciclaje_id = r.punto_reciclaje_id
  where r.usuario_id = public.app_usuario_id()
  order by r.fecha_reporte desc
  limit 100
$$;


ALTER FUNCTION "public"."app_mis_reportes"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_misiones_semana"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    AS $$
  select '[]'::jsonb
$$;


ALTER FUNCTION "public"."app_misiones_semana"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_niveles"() RETURNS TABLE("nombre" "text", "puntos_minimos" integer)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select n.nombre::text, n.puntos_minimos from nivel n order by n.puntos_minimos
$$;


ALTER FUNCTION "public"."app_niveles"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_ocultar_ranking"("p_oculto" boolean) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if public.app_usuario_id() is null then
    raise exception 'sesion_requerida';
  end if;
  update usuario set oculto_ranking = coalesce(p_oculto, false)
   where usuario_id = public.app_usuario_id();
end;
$$;


ALTER FUNCTION "public"."app_ocultar_ranking"("p_oculto" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_opiniones_punto"("p_id_punto" integer) RETURNS "jsonb"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select jsonb_build_object(
    'etiquetas', coalesce((
      select jsonb_agg(jsonb_build_object('etiqueta', e.etiqueta, 'cantidad', e.cantidad) order by e.cantidad desc)
        from (
          select et as etiqueta, count(*) as cantidad
            from calificacion_punto cp, unnest(cp.etiquetas) et
           where cp.punto_reciclaje_id = p_id_punto
           group by et
        ) e
    ), '[]'::jsonb),
    'opiniones', coalesce((
      select jsonb_agg(jsonb_build_object(
               'alias', u.nombre_usuario,
               'puntuacion', cp.puntuacion,
               'comentario', cp.comentario,
               'fecha', cp.fecha_calificacion
             ) order by cp.fecha_calificacion desc)
        from calificacion_punto cp
        join usuario u on u.usuario_id = cp.usuario_id
       where cp.punto_reciclaje_id = p_id_punto
         and cp.comentario is not null
         and cp.estado_moderacion <> 'oculto'
    ), '[]'::jsonb)
  )
$$;


ALTER FUNCTION "public"."app_opiniones_punto"("p_id_punto" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_postular_servicio"("p_nombre" "text", "p_contacto" "text", "p_comunas" "text"[], "p_materiales" "text"[], "p_descripcion" "text" DEFAULT NULL::"text", "p_retira_a_domicilio" boolean DEFAULT false, "p_horario" "jsonb" DEFAULT NULL::"jsonb") RETURNS "text"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_id integer;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if char_length(coalesce(btrim(p_nombre), '')) not between 3 and 100 then
    raise exception 'nombre_invalido';
  end if;
  if char_length(coalesce(btrim(p_contacto), '')) not between 5 and 150 then
    raise exception 'contacto_invalido';
  end if;
  if char_length(coalesce(p_descripcion, '')) > 500 then
    raise exception 'descripcion_invalida';
  end if;
  if coalesce(cardinality(p_comunas), 0) not between 1 and 10 then
    raise exception 'comunas_invalidas';
  end if;
  if coalesce(cardinality(p_materiales), 0) not between 1 and 10
     or exists (select 1 from unnest(p_materiales) m
                 where m not in (select codigo from categoria_residuo where codigo is not null)) then
    raise exception 'categorias_invalidas';
  end if;
  if p_horario is not null and jsonb_typeof(p_horario) <> 'object' then
    raise exception 'horario_invalido';
  end if;
  if (select count(*) from servicio_tercero where usuario_id = v_usuario and estado = 'pendiente') >= 3 then
    raise exception 'limite_postulaciones';
  end if;

  insert into servicio_tercero (usuario_id, nombre, contacto, descripcion, comunas, materiales, retira_a_domicilio, horario)
  values (v_usuario, btrim(p_nombre), btrim(p_contacto), nullif(btrim(p_descripcion), ''),
          p_comunas, p_materiales, coalesce(p_retira_a_domicilio, false), p_horario)
  returning servicio_tercero_id into v_id;
  return v_id::text;
end;
$$;


ALTER FUNCTION "public"."app_postular_servicio"("p_nombre" "text", "p_contacto" "text", "p_comunas" "text"[], "p_materiales" "text"[], "p_descripcion" "text", "p_retira_a_domicilio" boolean, "p_horario" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_publicaciones_comunidad"("p_id" integer, "p_limite" integer DEFAULT 50) RETURNS TABLE("id" integer, "autor" "text", "texto" "text", "fecha" timestamp with time zone, "es_propio" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    pf.publicacion_foro_id,
    u.nombre_usuario::text,
    pf.contenido,
    pf.fecha_publicacion,
    pf.usuario_id = public.app_usuario_id()
  from publicacion_foro pf
  join foro f on f.foro_id = pf.foro_id
  join usuario u on u.usuario_id = pf.usuario_id
  where f.comunidad_id = p_id
  order by pf.fecha_publicacion desc
  limit greatest(least(p_limite, 100), 1)
$$;


ALTER FUNCTION "public"."app_publicaciones_comunidad"("p_id" integer, "p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_publicar_comunidad"("p_id" integer, "p_texto" "text") RETURNS integer
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_texto text := btrim(p_texto);
  v_foro integer;
  v_id integer;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if not exists (select 1 from miembro_comunidad where comunidad_id = p_id and usuario_id = v_usuario) then
    raise exception 'no_es_miembro';
  end if;
  if v_texto is null or char_length(v_texto) not between 1 and 1000 then
    raise exception 'texto_invalido';
  end if;
  if (select count(*) from publicacion_foro
       where usuario_id = v_usuario and fecha_publicacion > now() - interval '24 hours') >= 20 then
    raise exception 'limite_publicaciones';
  end if;

  select foro_id into v_foro from foro where comunidad_id = p_id;
  if v_foro is null then
    insert into foro (comunidad_id, nombre) values (p_id, 'Anuncios') returning foro_id into v_foro;
  end if;

  insert into publicacion_foro (foro_id, usuario_id, titulo, contenido)
  values (v_foro, v_usuario, left(v_texto, 150), v_texto)
  returning publicacion_foro_id into v_id;
  return v_id;
end;
$$;


ALTER FUNCTION "public"."app_publicar_comunidad"("p_id" integer, "p_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_puntos_cercanos"("p_lat" double precision, "p_lng" double precision, "radio_km" double precision DEFAULT 10, "comuna_filtro" "text" DEFAULT NULL::"text", "materiales_filtro" "text"[] DEFAULT NULL::"text"[], "solo_disponibles" boolean DEFAULT false, "calificacion_minima" double precision DEFAULT 0) RETURNS TABLE("id" "text", "nombre" "text", "comuna" "text", "direccion" "text", "lat" double precision, "lng" double precision, "fuente" "text", "materiales" "text"[], "estado_actual" "text", "calificacion_promedio" double precision, "num_calificaciones" integer, "avisos" "text"[], "distancia_km" double precision)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  with base as (
    select
      p.punto_reciclaje_id,
      p.nombre_punto,
      p.comuna as comuna_punto,
      p.direccion_completa,
      p.coordenada_latitud::float8 as plat,
      p.coordenada_longitud::float8 as plng,
      p.osm_id,
      p.estado_operativo,
      2 * 6371 * asin(sqrt(
        power(sin(radians(p.coordenada_latitud::float8 - p_lat) / 2), 2)
        + cos(radians(p_lat)) * cos(radians(p.coordenada_latitud::float8))
        * power(sin(radians(p.coordenada_longitud::float8 - p_lng) / 2), 2)
      )) as dist
    from punto_reciclaje p
    where p.estado_operativo <> 'fuera_servicio'
  ),
  detalle as (
    select
      b.*,
      coalesce((
        select array_agg(c.codigo::text order by c.codigo)
          from punto_categoria pc
          join categoria_residuo c on c.categoria_residuo_id = pc.categoria_residuo_id
         where pc.punto_reciclaje_id = b.punto_reciclaje_id
           and c.codigo is not null
      ), '{}') as mats,
      (select avg(cp.puntuacion)::float8 from calificacion_punto cp
        where cp.punto_reciclaje_id = b.punto_reciclaje_id) as prom,
      (select count(*)::int from calificacion_punto cp
        where cp.punto_reciclaje_id = b.punto_reciclaje_id) as n
    from base b
    where b.dist <= coalesce(radio_km, 10)
      and (comuna_filtro is null or b.comuna_punto = comuna_filtro)
      and (not coalesce(solo_disponibles, false) or b.estado_operativo = 'operativo')
  )
  select
    d.punto_reciclaje_id::text,
    d.nombre_punto::text,
    d.comuna_punto::text,
    d.direccion_completa,
    d.plat,
    d.plng,
    case when d.osm_id is null then 'oficial' else 'osm' end,
    d.mats,
    case d.estado_operativo::text
      when 'operativo' then 'disponible'
      when 'lleno' then 'lleno'
      when 'mantenimiento' then 'mal_mantenimiento'
      else 'fuera_de_uso'
    end,
    coalesce(d.prom, 0),
    d.n,
    '{}'::text[],
    d.dist
  from detalle d
  where (materiales_filtro is null or d.mats && materiales_filtro)
    and coalesce(d.prom, 0) >= coalesce(calificacion_minima, 0)
  order by d.dist
  limit 300
$$;


ALTER FUNCTION "public"."app_puntos_cercanos"("p_lat" double precision, "p_lng" double precision, "radio_km" double precision, "comuna_filtro" "text", "materiales_filtro" "text"[], "solo_disponibles" boolean, "calificacion_minima" double precision) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_ranking_semana"("p_limite" integer DEFAULT 20) RETURNS TABLE("posicion" integer, "alias" "text", "puntos" integer, "es_tuyo" boolean)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  with semana as (
    select
      m.usuario_id,
      sum(m.cantidad_puntos)::int as pts
    from movimiento_punto m
    join usuario u on u.usuario_id = m.usuario_id
    where m.fecha_movimiento >= date_trunc('week', now() at time zone 'America/Santiago') at time zone 'America/Santiago'
      and m.cantidad_puntos > 0
      and m.tipo_movimiento not in ('canje_beneficio', 'devolucion_canje')
      and not u.oculto_ranking
    group by m.usuario_id
  ),
  ordenado as (
    select
      (row_number() over (order by s.pts desc, s.usuario_id))::int as pos,
      u.nombre_usuario::text as alias,
      s.pts,
      s.usuario_id = public.app_usuario_id() as yo
    from semana s
    join usuario u on u.usuario_id = s.usuario_id
  )
  select pos, alias, pts, yo
    from ordenado
   where pos <= greatest(least(coalesce(p_limite, 20), 100), 1) or yo
   order by pos
$$;


ALTER FUNCTION "public"."app_ranking_semana"("p_limite" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_reclamar_logro"("p_codigo" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_logro logro%rowtype;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  -- Evita cobrar dos veces el mismo nivel con dos toques simultáneos.
  perform 1 from usuario where usuario_id = v_usuario for update;

  select l.* into v_logro
    from logro l
   where l.codigo = p_codigo
     and not exists (
       select 1 from logro_usuario lu
        where lu.logro_id = l.logro_id and lu.usuario_id = v_usuario
     )
   order by l.umbral_logro
   limit 1;
  if not found then
    if exists (select 1 from logro where codigo = p_codigo) then
      raise exception 'logro_maximo';
    end if;
    raise exception 'logro_no_encontrado';
  end if;
  if public._progreso_logro(v_usuario, v_logro.metrica) < v_logro.umbral_logro then
    raise exception 'logro_no_alcanzado';
  end if;

  insert into logro_usuario (usuario_id, logro_id) values (v_usuario, v_logro.logro_id);
  insert into movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
  values (v_usuario, 'recompensa_logro', v_logro.puntos_recompensa, v_logro.logro_id);

  return jsonb_build_object('puntos', v_logro.puntos_recompensa);
end;
$$;


ALTER FUNCTION "public"."app_reclamar_logro"("p_codigo" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_registrar_reciclaje"("p_codigo_categoria" "text", "p_id_punto" integer DEFAULT NULL::integer, "p_cantidad" integer DEFAULT 1, "p_confianza_ia" double precision DEFAULT NULL::double precision) RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_cantidad integer := coalesce(p_cantidad, 1);
  v_categoria integer;
  v_unitarios integer;
  v_puntos integer;
  v_reciclaje integer;
  v_hoy date := (now() at time zone 'America/Santiago')::date;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if v_cantidad < 1 or v_cantidad > 5 then
    raise exception 'cantidad_invalida';
  end if;
  select categoria_residuo_id into v_categoria
    from categoria_residuo where codigo = p_codigo_categoria;
  if v_categoria is null then
    raise exception 'categoria_invalida';
  end if;
  if p_id_punto is not null
     and not exists (select 1 from punto_reciclaje where punto_reciclaje_id = p_id_punto) then
    raise exception 'punto_no_encontrado';
  end if;
  -- Tope anti-abuso sobre lo que se acredita, no sobre la cantidad de
  -- llamadas: el escaneo no prueba el depósito, así que se limitan los
  -- artículos (y con eso los puntos) por día. Se bloquea la fila del usuario
  -- para que dos llamadas simultáneas no pasen el tope.
  perform 1 from usuario where usuario_id = v_usuario for update;
  if (select coalesce(sum(coalesce(cantidad_articulos, 1)), 0) from reciclaje
       where usuario_id = v_usuario
         and (fecha_reciclaje at time zone 'America/Santiago')::date = v_hoy)
     + v_cantidad > 30 then
    raise exception 'limite_diario';
  end if;

  select r.puntos_unitarios into v_unitarios
    from regla_puntuacion r
   where r.categoria_residuo_id = v_categoria
     and r.fecha_inicio_vigencia <= current_date
     and (r.fecha_fin_vigencia is null or r.fecha_fin_vigencia >= current_date)
   order by r.fecha_inicio_vigencia desc
   limit 1;
  v_puntos := coalesce(v_unitarios, 5) * v_cantidad;

  insert into reciclaje (usuario_id, punto_reciclaje_id, categoria_residuo_id, cantidad_articulos, puntos_obtenidos)
  values (v_usuario, p_id_punto, v_categoria, v_cantidad, v_puntos)
  returning reciclaje_id into v_reciclaje;

  insert into movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
  values (v_usuario, 'reciclaje_personal', v_puntos, v_reciclaje);

  return jsonb_build_object(
    'id_reciclaje', v_reciclaje,
    'puntos', v_puntos,
    'saldo', (select coalesce(sum(cantidad_puntos), 0) from movimiento_punto where usuario_id = v_usuario)
  );
end;
$$;


ALTER FUNCTION "public"."app_registrar_reciclaje"("p_codigo_categoria" "text", "p_id_punto" integer, "p_cantidad" integer, "p_confianza_ia" double precision) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_reportar_estado"("p_id_punto" integer, "p_tipo" "text", "p_comentario" "text" DEFAULT NULL::"text", "p_lat" double precision DEFAULT NULL::double precision, "p_lng" double precision DEFAULT NULL::double precision, "p_precision_gps" double precision DEFAULT NULL::double precision, "p_ubicacion_simulada" boolean DEFAULT NULL::boolean, "p_foto_ruta" "text" DEFAULT NULL::"text") RETURNS "jsonb"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_comentario text := nullif(btrim(p_comentario), '');
  v_grupo tipo_reporte_enum;
  v_hoy date := (now() at time zone 'America/Santiago')::date;
  v_puntos integer := 5;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if not exists (select 1 from punto_reciclaje where punto_reciclaje_id = p_id_punto) then
    raise exception 'punto_no_encontrado';
  end if;

  v_grupo := case p_tipo
    when 'lleno_saturado' then 'contenedor_lleno'
    when 'sucio_residuos_afuera' then 'suciedad_alrededor'
    when 'dañado_destruido' then 'danio_estructura'
    when 'ubicacion_incorrecta' then 'ubicacion_incorrecta'
    else 'otro'
  end::tipo_reporte_enum;

  if v_comentario is not null and char_length(v_comentario) > 500 then
    raise exception 'comentario_invalido';
  end if;
  if p_tipo = 'otro' and v_comentario is null then
    raise exception 'comentario_obligatorio';
  end if;

  if p_foto_ruta is null then
    raise exception 'foto_obligatoria';
  end if;
  -- La foto debe estar en la carpeta del propio usuario y no estar usada.
  if (storage.foldername(p_foto_ruta))[1] is distinct from auth.uid()::text
     or not exists (select 1 from storage.objects where bucket_id = 'reportes' and name = p_foto_ruta)
     or exists (select 1 from reporte_punto where ruta_foto = p_foto_ruta) then
    raise exception 'foto_invalida';
  end if;

  if exists (
    select 1 from reporte_punto
     where usuario_id = v_usuario
       and punto_reciclaje_id = p_id_punto
       and subtipo = p_tipo
       and fecha_reporte > now() - interval '24 hours'
  ) then
    raise exception 'reporte_repetido';
  end if;
  if (select count(*) from reporte_punto
       where usuario_id = v_usuario
         and (fecha_reporte at time zone 'America/Santiago')::date = v_hoy) >= 5 then
    raise exception 'limite_diario_reportes';
  end if;

  insert into reporte_punto (punto_reciclaje_id, usuario_id, tipo_reporte, subtipo, descripcion_reporte, ruta_foto)
  values (p_id_punto, v_usuario, v_grupo, p_tipo, v_comentario, p_foto_ruta);

  insert into movimiento_punto (usuario_id, tipo_movimiento, cantidad_puntos, id_referencia)
  values (v_usuario, 'reporte_punto', v_puntos, p_id_punto);

  -- Dos personas distintas lo reportan lleno en 12 h: el mapa lo marca lleno.
  if p_tipo = 'lleno_saturado' and (
    select count(distinct usuario_id) from reporte_punto
     where punto_reciclaje_id = p_id_punto
       and subtipo = 'lleno_saturado'
       and fecha_reporte > now() - interval '12 hours'
  ) >= 2 then
    update punto_reciclaje
       set estado_operativo = 'lleno'
     where punto_reciclaje_id = p_id_punto
       and estado_operativo = 'operativo';
  end if;

  return jsonb_build_object('puntos', v_puntos);
end;
$$;


ALTER FUNCTION "public"."app_reportar_estado"("p_id_punto" integer, "p_tipo" "text", "p_comentario" "text", "p_lat" double precision, "p_lng" double precision, "p_precision_gps" double precision, "p_ubicacion_simulada" boolean, "p_foto_ruta" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_resumen_hoy"() RETURNS "jsonb"
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
  v_hoy date := (now() at time zone 'America/Santiago')::date;
  v_lunes date := date_trunc('week', v_hoy)::date;
  v_objetivo constant integer := 3;
  v_actual integer;
  v_maxima integer;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;

  select count(*) into v_actual
    from reciclaje
   where usuario_id = v_usuario
     and (fecha_reciclaje at time zone 'America/Santiago')::date = v_hoy;

  -- Racha más larga: islas de días consecutivos con al menos un reciclaje.
  select coalesce(max(largo), 0) into v_maxima
    from (
      select count(*) as largo
        from (
          select d, d - (row_number() over (order by d))::int as grupo
            from (
              select distinct (fecha_reciclaje at time zone 'America/Santiago')::date as d
                from reciclaje
               where usuario_id = v_usuario
            ) dias
        ) islas
       group by grupo
    ) rachas;

  return jsonb_build_object(
    'meta', jsonb_build_object(
      'cumplida', v_actual >= v_objetivo,
      'actual', v_actual,
      'objetivo', v_objetivo
    ),
    'racha', jsonb_build_object(
      'actual', public._racha(v_usuario),
      'maxima', v_maxima,
      'semana', (
        select jsonb_agg(jsonb_build_object(
                 'fecha', dia,
                 'estado', case
                   when dia > v_hoy then 'futuro'
                   when exists (
                     select 1 from reciclaje r
                      where r.usuario_id = v_usuario
                        and (r.fecha_reciclaje at time zone 'America/Santiago')::date = dia
                   ) then 'hecho'
                   when dia = v_hoy then 'hoy'
                   else 'perdido'
                 end
               ) order by dia)
          from generate_series(v_lunes, v_lunes + 6, interval '1 day') as g(dia_ts),
               lateral (select g.dia_ts::date as dia) x
      )
    ),
    'congeladores', jsonb_build_object('tienes', 0, 'maximo', 0, 'costo', 0)
  );
end;
$$;


ALTER FUNCTION "public"."app_resumen_hoy"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_salir_comunidad"("p_id" integer) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  delete from miembro_comunidad
   where comunidad_id = p_id and usuario_id = public.app_usuario_id();
end;
$$;


ALTER FUNCTION "public"."app_salir_comunidad"("p_id" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_servicios"("comuna_filtro" "text" DEFAULT NULL::"text", "materiales_filtro" "text"[] DEFAULT NULL::"text"[]) RETURNS TABLE("id" "text", "nombre" "text", "materiales" "text"[], "comunas" "text"[], "descripcion" "text", "contacto" "text", "retira_a_domicilio" boolean, "horario" "jsonb", "puntos" "jsonb")
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select
    s.servicio_tercero_id::text,
    s.nombre::text,
    s.materiales,
    s.comunas,
    s.descripcion,
    s.contacto::text,
    s.retira_a_domicilio,
    s.horario,
    '[]'::jsonb
  from servicio_tercero s
  where s.estado = 'activo'
    and (comuna_filtro is null or comuna_filtro = any (s.comunas))
    and (materiales_filtro is null or s.materiales && materiales_filtro)
  order by s.nombre
$$;


ALTER FUNCTION "public"."app_servicios"("comuna_filtro" "text", "materiales_filtro" "text"[]) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_sorpresa_hoy"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    AS $$
  select jsonb_build_object('disponible', false, 'abierta', false, 'puntos', 0)
$$;


ALTER FUNCTION "public"."app_sorpresa_hoy"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_unirse_comunidad"("p_id" integer) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_usuario integer := public.app_usuario_id();
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if not exists (select 1 from comunidad where comunidad_id = p_id) then
    raise exception 'comunidad_no_encontrada';
  end if;
  insert into miembro_comunidad (comunidad_id, usuario_id)
  values (p_id, v_usuario)
  on conflict (comunidad_id, usuario_id) do nothing;
end;
$$;


ALTER FUNCTION "public"."app_unirse_comunidad"("p_id" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."app_usuario_id"() RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select usuario_id from usuario where auth_id = auth.uid()
$$;


ALTER FUNCTION "public"."app_usuario_id"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."crear_qr_punto"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
begin
  insert into public.punto_qr (punto_reciclaje_id) values (new.punto_reciclaje_id)
  on conflict (punto_reciclaje_id) do nothing;
  return new;
end;
$$;


ALTER FUNCTION "public"."crear_qr_punto"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."handle_auth_user_email_change"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  update usuario
     set correo_electronico = nullif(new.email, '')
   where auth_id = new.id;
  return new;
end;
$$;


ALTER FUNCTION "public"."handle_auth_user_email_change"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."handle_new_auth_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  v_id integer;
begin
  insert into usuario (auth_id, nombre_usuario, correo_electronico)
  values (
    new.id,
    'Reciclador-' || upper(substr(replace(new.id::text, '-', ''), 1, 5)),
    nullif(new.email, '')
  )
  on conflict (auth_id) do nothing
  returning usuario_id into v_id;

  if v_id is not null then
    insert into usuario_rol (usuario_id, rol_id)
    select v_id, rol_id from rol where nombre = 'ciudadano'
    on conflict do nothing;

    insert into configuracion_usuario (usuario_id)
    values (v_id)
    on conflict do nothing;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."handle_new_auth_user"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."registrar_auditoria"("p_accion" "text", "p_tabla" "text", "p_registro_id" "text", "p_antes" "jsonb" DEFAULT NULL::"jsonb", "p_despues" "jsonb" DEFAULT NULL::"jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
begin
  insert into public.auditoria (usuario_id, accion, tabla, registro_id, antes, despues, ip)
  values (
    (select u.usuario_id from public.usuario u where u.auth_id = auth.uid()),
    p_accion,
    p_tabla,
    p_registro_id,
    p_antes,
    p_despues,
    -- Primera IP de x-forwarded-for, si la petición vino por la API de Supabase.
    nullif(split_part(coalesce(current_setting('request.headers', true)::json ->> 'x-forwarded-for', ''), ',', 1), '')
  );
end;
$$;


ALTER FUNCTION "public"."registrar_auditoria"("p_accion" "text", "p_tabla" "text", "p_registro_id" "text", "p_antes" "jsonb", "p_despues" "jsonb") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."saldo_de"("p_usuario" integer) RETURNS integer
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'pg_catalog'
    AS $$
  select coalesce(sum(m.cantidad_puntos), 0)::integer
  from public.movimiento_punto m
  where m.usuario_id = p_usuario
$$;


ALTER FUNCTION "public"."saldo_de"("p_usuario" integer) OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."_migraciones" (
    "nombre" "text" NOT NULL,
    "aplicada_en" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."_migraciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."auditoria" (
    "auditoria_id" bigint NOT NULL,
    "usuario_id" integer,
    "accion" character varying(40) NOT NULL,
    "tabla" character varying(60) NOT NULL,
    "registro_id" "text",
    "antes" "jsonb",
    "despues" "jsonb",
    "ip" "text",
    "fecha" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."auditoria" OWNER TO "postgres";


ALTER TABLE "public"."auditoria" ALTER COLUMN "auditoria_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."auditoria_auditoria_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."beneficio_comunidad" (
    "beneficio_comunidad_id" integer NOT NULL,
    "meta_comunidad_id" integer NOT NULL,
    "descripcion_beneficio" "text" NOT NULL,
    "estado_beneficio" "public"."estado_beneficio_enum" DEFAULT 'pendiente'::"public"."estado_beneficio_enum",
    "fecha_asignacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."beneficio_comunidad" OWNER TO "postgres";


ALTER TABLE "public"."beneficio_comunidad" ALTER COLUMN "beneficio_comunidad_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."beneficio_comunidad_beneficio_comunidad_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."calificacion_punto" (
    "calificacion_punto_id" integer NOT NULL,
    "punto_reciclaje_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "puntuacion" smallint,
    "comentario" "text",
    "fecha_calificacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "etiquetas" "text"[],
    "estado_moderacion" character varying(10) DEFAULT 'pendiente'::character varying NOT NULL,
    "motivo_moderacion" character varying(50),
    "moderado_por" integer,
    "moderado_en" timestamp with time zone,
    CONSTRAINT "calificacion_punto_puntuacion_check" CHECK ((("puntuacion" >= 1) AND ("puntuacion" <= 5))),
    CONSTRAINT "chk_calificacion_moderacion" CHECK ((("estado_moderacion")::"text" = ANY ((ARRAY['pendiente'::character varying, 'mantenido'::character varying, 'oculto'::character varying])::"text"[])))
);


ALTER TABLE "public"."calificacion_punto" OWNER TO "postgres";


ALTER TABLE "public"."calificacion_punto" ALTER COLUMN "calificacion_punto_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."calificacion_punto_calificacion_punto_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."canjeo" (
    "canjeo_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "canjeo_beneficio_id" integer NOT NULL,
    "estado_canje" "public"."estado_canje_enum" DEFAULT 'pendiente'::"public"."estado_canje_enum",
    "fecha" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "codigo_canje" character varying(12),
    "fecha_validacion" timestamp with time zone,
    "validado_por" integer,
    "motivo_cancelacion" "text"
);


ALTER TABLE "public"."canjeo" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."canjeo_beneficio" (
    "canjeo_beneficio_id" integer NOT NULL,
    "nombre_beneficio" character varying(100) NOT NULL,
    "descripcion" "text",
    "costo_puntos" integer NOT NULL,
    "cantidad_disponible" integer,
    "entidad_administradora_id" integer NOT NULL,
    "activo" boolean DEFAULT true,
    CONSTRAINT "chk_beneficio_costo" CHECK (("costo_puntos" > 0)),
    CONSTRAINT "chk_beneficio_stock" CHECK ((("cantidad_disponible" IS NULL) OR ("cantidad_disponible" >= 0)))
);


ALTER TABLE "public"."canjeo_beneficio" OWNER TO "postgres";


ALTER TABLE "public"."canjeo_beneficio" ALTER COLUMN "canjeo_beneficio_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."canjeo_beneficio_canjeo_beneficio_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



ALTER TABLE "public"."canjeo" ALTER COLUMN "canjeo_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."canjeo_canjeo_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."categoria_residuo" (
    "categoria_residuo_id" integer NOT NULL,
    "nombre_categoria" character varying(50) NOT NULL,
    "codigo_color" character(7) NOT NULL,
    "descripcion_categoria" "text",
    "destino_reciclaje" "text",
    "codigo" character varying(30),
    "icono" character varying(40),
    CONSTRAINT "chk_categoria_color" CHECK (("codigo_color" ~ '^#[0-9A-Fa-f]{6}$'::"text"))
);


ALTER TABLE "public"."categoria_residuo" OWNER TO "postgres";


ALTER TABLE "public"."categoria_residuo" ALTER COLUMN "categoria_residuo_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."categoria_residuo_categoria_residuo_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."codigo_verificacion" (
    "codigo_verificacion_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "codigo_hash" "text" NOT NULL,
    "expira_en" timestamp with time zone NOT NULL,
    "intentos" integer DEFAULT 0 NOT NULL,
    "usado" boolean DEFAULT false NOT NULL,
    "creado_en" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."codigo_verificacion" OWNER TO "postgres";


ALTER TABLE "public"."codigo_verificacion" ALTER COLUMN "codigo_verificacion_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."codigo_verificacion_codigo_verificacion_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."comentario_foro" (
    "comentario_foro_id" integer NOT NULL,
    "publicacion_foro_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "contenido" "text" NOT NULL,
    "fecha_comentario" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."comentario_foro" OWNER TO "postgres";


ALTER TABLE "public"."comentario_foro" ALTER COLUMN "comentario_foro_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."comentario_foro_comentario_foro_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."comunidad" (
    "comunidad_id" integer NOT NULL,
    "nombre_comunidad" character varying(100) NOT NULL,
    "descripcion_comunidad" "text",
    "tipo_comunidad" "public"."tipo_comunidad_enum",
    "creador_id" integer NOT NULL,
    "url_icono" "text",
    "fecha_creacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "comuna" character varying(60)
);


ALTER TABLE "public"."comunidad" OWNER TO "postgres";


ALTER TABLE "public"."comunidad" ALTER COLUMN "comunidad_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."comunidad_comunidad_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."configuracion_usuario" (
    "usuario_id" integer NOT NULL,
    "elemento_mapa_id" integer,
    "elemento_avatar_id" integer,
    "elemento_app_id" integer,
    "codigo_color_fondo" character(7),
    "notificaciones_activas" boolean DEFAULT true,
    CONSTRAINT "chk_configuracion_color" CHECK ((("codigo_color_fondo" IS NULL) OR ("codigo_color_fondo" ~ '^#[0-9A-Fa-f]{6}$'::"text")))
);


ALTER TABLE "public"."configuracion_usuario" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."distribucion_punto" (
    "distribucion_punto_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "destino" "public"."destino_puntos_enum" NOT NULL,
    "comunidad_destino_id" integer,
    "porcentaje_asignacion" smallint,
    "fecha_actualizacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "chk_destino_coherente" CHECK (((("destino" = 'personal'::"public"."destino_puntos_enum") AND ("comunidad_destino_id" IS NULL)) OR (("destino" = 'comunidad'::"public"."destino_puntos_enum") AND ("comunidad_destino_id" IS NOT NULL)))),
    CONSTRAINT "distribucion_punto_porcentaje_asignacion_check" CHECK ((("porcentaje_asignacion" >= 0) AND ("porcentaje_asignacion" <= 100)))
);


ALTER TABLE "public"."distribucion_punto" OWNER TO "postgres";


ALTER TABLE "public"."distribucion_punto" ALTER COLUMN "distribucion_punto_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."distribucion_punto_distribucion_punto_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."elemento_personalizado" (
    "elemento_personalizado_id" integer NOT NULL,
    "tipo_elemento" "public"."tipo_elemento_enum" NOT NULL,
    "nombre" character varying(100) NOT NULL,
    "url_recurso" "text" NOT NULL
);


ALTER TABLE "public"."elemento_personalizado" OWNER TO "postgres";


ALTER TABLE "public"."elemento_personalizado" ALTER COLUMN "elemento_personalizado_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."elemento_personalizado_elemento_personalizado_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."elemento_usuario" (
    "elemento_usuario_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "elemento_personalizado_id" integer NOT NULL,
    "esta_equipado" boolean DEFAULT false,
    "fecha_desbloqueo" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."elemento_usuario" OWNER TO "postgres";


ALTER TABLE "public"."elemento_usuario" ALTER COLUMN "elemento_usuario_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."elemento_usuario_elemento_usuario_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."entidad_administradora" (
    "entidad_administradora_id" integer NOT NULL,
    "nombre_entidad" character varying(100) NOT NULL,
    "tipo_entidad" "public"."tipo_entidad_enum" NOT NULL,
    "correo_contacto" character varying(150),
    "fecha_registro" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."entidad_administradora" OWNER TO "postgres";


ALTER TABLE "public"."entidad_administradora" ALTER COLUMN "entidad_administradora_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."entidad_administradora_entidad_administradora_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."evento_reciclaje" (
    "evento_reciclaje_id" integer NOT NULL,
    "entidad_administradora_id" integer NOT NULL,
    "punto_reciclaje_id" integer,
    "nombre_evento" character varying(100) NOT NULL,
    "descripcion" "text",
    "fecha_inicio" timestamp with time zone NOT NULL,
    "fecha_fin" timestamp with time zone NOT NULL,
    "puntos_bonificacion" integer DEFAULT 0,
    CONSTRAINT "chk_evento_bonificacion" CHECK ((("puntos_bonificacion" IS NULL) OR ("puntos_bonificacion" >= 0))),
    CONSTRAINT "chk_evento_fechas" CHECK (("fecha_fin" >= "fecha_inicio"))
);


ALTER TABLE "public"."evento_reciclaje" OWNER TO "postgres";


ALTER TABLE "public"."evento_reciclaje" ALTER COLUMN "evento_reciclaje_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."evento_reciclaje_evento_reciclaje_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."evento_usuario" (
    "evento_reciclaje_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "fecha_inscripcion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."evento_usuario" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."foro" (
    "foro_id" integer NOT NULL,
    "comunidad_id" integer NOT NULL,
    "nombre" character varying(100) NOT NULL,
    "fecha_creacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."foro" OWNER TO "postgres";


ALTER TABLE "public"."foro" ALTER COLUMN "foro_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."foro_foro_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."logro" (
    "logro_id" integer NOT NULL,
    "nombre" character varying(100) NOT NULL,
    "descripcion" "text",
    "umbral_logro" integer NOT NULL,
    "icono" character varying(255),
    "elemento_personalizado_id" integer,
    "codigo" character varying(40),
    "metrica" character varying(30),
    "puntos_recompensa" integer DEFAULT 20 NOT NULL,
    CONSTRAINT "chk_logro_recompensa" CHECK (("puntos_recompensa" >= 0)),
    CONSTRAINT "chk_logro_umbral" CHECK (("umbral_logro" > 0))
);


ALTER TABLE "public"."logro" OWNER TO "postgres";


ALTER TABLE "public"."logro" ALTER COLUMN "logro_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."logro_logro_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."logro_usuario" (
    "logro_usuario_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "logro_id" integer NOT NULL,
    "fecha_obtenido" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."logro_usuario" OWNER TO "postgres";


ALTER TABLE "public"."logro_usuario" ALTER COLUMN "logro_usuario_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."logro_usuario_logro_usuario_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."meta_comuna" (
    "comuna" character varying(60) NOT NULL,
    "mes" "date" NOT NULL,
    "objetivo" integer NOT NULL,
    "creado_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "meta_comuna_mes_check" CHECK ((EXTRACT("day" FROM "mes") = (1)::numeric)),
    CONSTRAINT "meta_comuna_objetivo_check" CHECK (("objetivo" > 0))
);


ALTER TABLE "public"."meta_comuna" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."meta_comunidad" (
    "meta_comunidad_id" integer NOT NULL,
    "comunidad_id" integer NOT NULL,
    "descripcion_meta" "text" NOT NULL,
    "puntos_objetivo" integer NOT NULL,
    "entidad_administradora_id" integer,
    "estado_meta" "public"."estado_meta_enum" DEFAULT 'en_progreso'::"public"."estado_meta_enum",
    "fecha_limite" "date",
    CONSTRAINT "chk_meta_objetivo" CHECK (("puntos_objetivo" > 0))
);


ALTER TABLE "public"."meta_comunidad" OWNER TO "postgres";


ALTER TABLE "public"."meta_comunidad" ALTER COLUMN "meta_comunidad_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."meta_comunidad_meta_comunidad_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."miembro_comunidad" (
    "miembro_comunidad_id" integer NOT NULL,
    "comunidad_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "rol_miembro" "public"."rol_miembro_enum" DEFAULT 'miembro'::"public"."rol_miembro_enum",
    "fecha_ingreso" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."miembro_comunidad" OWNER TO "postgres";


ALTER TABLE "public"."miembro_comunidad" ALTER COLUMN "miembro_comunidad_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."miembro_comunidad_miembro_comunidad_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."mision" (
    "mision_id" integer NOT NULL,
    "codigo" character varying(40) NOT NULL,
    "titulo" character varying(100) NOT NULL,
    "detalle" "text",
    "metrica" character varying(30) NOT NULL,
    "meta" integer NOT NULL,
    "puntos" integer NOT NULL,
    "bonus" integer DEFAULT 0 NOT NULL,
    "activa" boolean DEFAULT true NOT NULL,
    "creado_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "mision_bonus_check" CHECK (("bonus" >= 0)),
    CONSTRAINT "mision_meta_check" CHECK (("meta" > 0)),
    CONSTRAINT "mision_metrica_check" CHECK ((("metrica")::"text" = ANY ((ARRAY['materiales_distintos'::character varying, 'escaneos'::character varying, 'depositos'::character varying, 'reportes'::character varying, 'sugerencias'::character varying, 'calificaciones'::character varying])::"text"[]))),
    CONSTRAINT "mision_puntos_check" CHECK (("puntos" >= 0))
);


ALTER TABLE "public"."mision" OWNER TO "postgres";


ALTER TABLE "public"."mision" ALTER COLUMN "mision_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."mision_mision_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."movimiento_punto" (
    "movimiento_punto_id" bigint NOT NULL,
    "usuario_id" integer,
    "comunidad_id" integer,
    "tipo_movimiento" "public"."tipo_movimiento_enum" NOT NULL,
    "cantidad_puntos" integer NOT NULL,
    "id_referencia" integer,
    "fecha_movimiento" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "chk_movimiento_cantidad" CHECK (("cantidad_puntos" <> 0)),
    CONSTRAINT "chk_movimiento_un_dueno" CHECK (("num_nonnulls"("usuario_id", "comunidad_id") = 1))
);


ALTER TABLE "public"."movimiento_punto" OWNER TO "postgres";


ALTER TABLE "public"."movimiento_punto" ALTER COLUMN "movimiento_punto_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."movimiento_punto_movimiento_punto_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."nivel" (
    "nivel_id" integer NOT NULL,
    "nombre" character varying(30) NOT NULL,
    "puntos_minimos" integer NOT NULL,
    CONSTRAINT "nivel_puntos_minimos_check" CHECK (("puntos_minimos" >= 0))
);


ALTER TABLE "public"."nivel" OWNER TO "postgres";


ALTER TABLE "public"."nivel" ALTER COLUMN "nivel_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."nivel_nivel_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."notificacion" (
    "notificacion_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "tipo_notificacion" "public"."tipo_notificacion_enum" NOT NULL,
    "mensaje" "text" NOT NULL,
    "fecha_envio" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."notificacion" OWNER TO "postgres";


ALTER TABLE "public"."notificacion" ALTER COLUMN "notificacion_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."notificacion_notificacion_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."publicacion_foro" (
    "publicacion_foro_id" integer NOT NULL,
    "foro_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "titulo" character varying(150) NOT NULL,
    "contenido" "text" NOT NULL,
    "fecha_publicacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."publicacion_foro" OWNER TO "postgres";


ALTER TABLE "public"."publicacion_foro" ALTER COLUMN "publicacion_foro_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."publicacion_foro_publicacion_foro_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."punto_categoria" (
    "punto_reciclaje_id" integer NOT NULL,
    "categoria_residuo_id" integer NOT NULL
);


ALTER TABLE "public"."punto_categoria" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."punto_qr" (
    "punto_reciclaje_id" integer NOT NULL,
    "codigo" character varying(12) DEFAULT "upper"("substr"("replace"(("gen_random_uuid"())::"text", '-'::"text", ''::"text"), 1, 12)) NOT NULL,
    "secreto" "text" DEFAULT "replace"(("gen_random_uuid"())::"text", '-'::"text", ''::"text") NOT NULL,
    "actualizado_en" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."punto_qr" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."punto_reciclaje" (
    "punto_reciclaje_id" integer NOT NULL,
    "nombre_punto" character varying(100) NOT NULL,
    "coordenada_latitud" numeric(9,6) NOT NULL,
    "coordenada_longitud" numeric(9,6) NOT NULL,
    "direccion_completa" "text",
    "entidad_administradora_id" integer NOT NULL,
    "estado_operativo" "public"."estado_operativo_enum" DEFAULT 'operativo'::"public"."estado_operativo_enum" NOT NULL,
    "capacidad_maxima_articulos" integer,
    "fecha_registro" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "comuna" character varying(60),
    "osm_id" character varying(40),
    "horario" "jsonb",
    "contacto" character varying(150),
    "actualizado_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "chk_punto_capacidad" CHECK ((("capacidad_maxima_articulos" IS NULL) OR ("capacidad_maxima_articulos" >= 0))),
    CONSTRAINT "chk_punto_latitud" CHECK ((("coordenada_latitud" >= ('-90'::integer)::numeric) AND ("coordenada_latitud" <= (90)::numeric))),
    CONSTRAINT "chk_punto_longitud" CHECK ((("coordenada_longitud" >= ('-180'::integer)::numeric) AND ("coordenada_longitud" <= (180)::numeric)))
);


ALTER TABLE "public"."punto_reciclaje" OWNER TO "postgres";


ALTER TABLE "public"."punto_reciclaje" ALTER COLUMN "punto_reciclaje_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."punto_reciclaje_punto_reciclaje_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."reciclaje" (
    "reciclaje_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "punto_reciclaje_id" integer,
    "categoria_residuo_id" integer NOT NULL,
    "cantidad_articulos" integer,
    "puntos_obtenidos" integer DEFAULT 0 NOT NULL,
    "fecha_reciclaje" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "estado_validacion" character varying(12) DEFAULT 'aprobado'::character varying NOT NULL,
    "motivo_rechazo" "text",
    "revisado_por" integer,
    "revisado_en" timestamp with time zone,
    CONSTRAINT "chk_reciclaje_cantidad" CHECK ((("cantidad_articulos" IS NULL) OR ("cantidad_articulos" >= 1))),
    CONSTRAINT "chk_reciclaje_estado_validacion" CHECK ((("estado_validacion")::"text" = ANY ((ARRAY['aprobado'::character varying, 'en_revision'::character varying, 'rechazado'::character varying])::"text"[]))),
    CONSTRAINT "chk_reciclaje_puntos" CHECK (("puntos_obtenidos" >= 0))
);


ALTER TABLE "public"."reciclaje" OWNER TO "postgres";


ALTER TABLE "public"."reciclaje" ALTER COLUMN "reciclaje_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."reciclaje_reciclaje_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."refresh_token" (
    "refresh_token_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "familia_id" "uuid" NOT NULL,
    "token_hash" "text" NOT NULL,
    "expira_en" timestamp with time zone NOT NULL,
    "revocado" boolean DEFAULT false NOT NULL,
    "identificador_dispositivo" character varying,
    "creado_en" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."refresh_token" OWNER TO "postgres";


ALTER TABLE "public"."refresh_token" ALTER COLUMN "refresh_token_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."refresh_token_refresh_token_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."regla_puntuacion" (
    "regla_puntuacion_id" integer NOT NULL,
    "categoria_residuo_id" integer NOT NULL,
    "entidad_administradora_id" integer,
    "puntos_unitarios" integer NOT NULL,
    "fecha_inicio_vigencia" "date" NOT NULL,
    "fecha_fin_vigencia" "date",
    CONSTRAINT "chk_regla_puntos" CHECK (("puntos_unitarios" >= 0)),
    CONSTRAINT "chk_regla_vigencia" CHECK ((("fecha_fin_vigencia" IS NULL) OR ("fecha_fin_vigencia" >= "fecha_inicio_vigencia")))
);


ALTER TABLE "public"."regla_puntuacion" OWNER TO "postgres";


ALTER TABLE "public"."regla_puntuacion" ALTER COLUMN "regla_puntuacion_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."regla_puntuacion_regla_puntuacion_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."reporte_punto" (
    "reporte_punto_id" integer NOT NULL,
    "punto_reciclaje_id" integer NOT NULL,
    "usuario_id" integer NOT NULL,
    "tipo_reporte" "public"."tipo_reporte_enum" NOT NULL,
    "descripcion_reporte" "text",
    "estado_reporte" "public"."estado_reporte_enum" DEFAULT 'pendiente'::"public"."estado_reporte_enum",
    "fecha_reporte" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "subtipo" character varying(40),
    "ruta_foto" "text"
);


ALTER TABLE "public"."reporte_punto" OWNER TO "postgres";


ALTER TABLE "public"."reporte_punto" ALTER COLUMN "reporte_punto_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."reporte_punto_reporte_punto_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."rol" (
    "rol_id" integer NOT NULL,
    "nombre" character varying(30) NOT NULL,
    "descripcion" "text"
);


ALTER TABLE "public"."rol" OWNER TO "postgres";


ALTER TABLE "public"."rol" ALTER COLUMN "rol_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."rol_rol_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE OR REPLACE VIEW "public"."saldo_usuario" WITH ("security_invoker"='true') AS
 SELECT "usuario_id",
    (COALESCE("sum"("cantidad_puntos"), (0)::bigint))::integer AS "saldo"
   FROM "public"."movimiento_punto" "m"
  WHERE ("usuario_id" IS NOT NULL)
  GROUP BY "usuario_id";


ALTER VIEW "public"."saldo_usuario" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."servicio_tercero" (
    "servicio_tercero_id" integer NOT NULL,
    "usuario_id" integer,
    "nombre" character varying(100) NOT NULL,
    "contacto" character varying(150) NOT NULL,
    "descripcion" "text",
    "comunas" "text"[] NOT NULL,
    "materiales" "text"[] NOT NULL,
    "retira_a_domicilio" boolean DEFAULT false NOT NULL,
    "horario" "jsonb",
    "estado" character varying(20) DEFAULT 'pendiente'::character varying NOT NULL,
    "motivo_rechazo" "text",
    "fecha_registro" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "servicio_tercero_estado_check" CHECK ((("estado")::"text" = ANY ((ARRAY['pendiente'::character varying, 'activo'::character varying, 'rechazado'::character varying, 'inactivo'::character varying])::"text"[])))
);


ALTER TABLE "public"."servicio_tercero" OWNER TO "postgres";


ALTER TABLE "public"."servicio_tercero" ALTER COLUMN "servicio_tercero_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."servicio_tercero_servicio_tercero_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."sugerencia_punto" (
    "sugerencia_punto_id" integer NOT NULL,
    "usuario_id" integer,
    "nombre_punto" character varying(100) NOT NULL,
    "direccion_completa" "text",
    "comuna" character varying(60),
    "coordenada_latitud" numeric NOT NULL,
    "coordenada_longitud" numeric NOT NULL,
    "categorias" integer[] DEFAULT '{}'::integer[] NOT NULL,
    "ruta_foto" "text",
    "comentario" "text",
    "estado" character varying(10) DEFAULT 'pendiente'::character varying NOT NULL,
    "motivo_rechazo" "text",
    "punto_reciclaje_id" integer,
    "revisado_por" integer,
    "revisado_en" timestamp with time zone,
    "fecha_sugerencia" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "sugerencia_punto_coordenada_latitud_check" CHECK ((("coordenada_latitud" >= ('-90'::integer)::numeric) AND ("coordenada_latitud" <= (90)::numeric))),
    CONSTRAINT "sugerencia_punto_coordenada_longitud_check" CHECK ((("coordenada_longitud" >= ('-180'::integer)::numeric) AND ("coordenada_longitud" <= (180)::numeric))),
    CONSTRAINT "sugerencia_punto_estado_check" CHECK ((("estado")::"text" = ANY ((ARRAY['pendiente'::character varying, 'aprobada'::character varying, 'rechazada'::character varying])::"text"[])))
);


ALTER TABLE "public"."sugerencia_punto" OWNER TO "postgres";


ALTER TABLE "public"."sugerencia_punto" ALTER COLUMN "sugerencia_punto_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."sugerencia_punto_sugerencia_punto_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."ticket_mantenimiento" (
    "ticket_mantenimiento_id" integer NOT NULL,
    "reporte_punto_id" integer,
    "trabajador_id" integer,
    "estado_ticket" "public"."estado_ticket_enum" DEFAULT 'pendiente'::"public"."estado_ticket_enum",
    "fecha_creacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "fecha_resolucion" timestamp with time zone,
    "notas_mantenimiento" "text"
);


ALTER TABLE "public"."ticket_mantenimiento" OWNER TO "postgres";


ALTER TABLE "public"."ticket_mantenimiento" ALTER COLUMN "ticket_mantenimiento_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."ticket_mantenimiento_ticket_mantenimiento_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."usuario" (
    "usuario_id" integer NOT NULL,
    "correo_electronico" character varying(150),
    "contrasena_hash" character varying(255),
    "nombre_usuario" character varying(50) NOT NULL,
    "url_imagen_perfil" "text",
    "identificador_dispositivo" character varying(64),
    "activo" boolean DEFAULT true,
    "fecha_registro" timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    "auth_id" "uuid",
    "comuna" character varying(60),
    "oculto_ranking" boolean DEFAULT false NOT NULL,
    "correo_verificado_en" timestamp with time zone,
    "intentos_fallidos" integer DEFAULT 0 NOT NULL,
    "bloqueado_hasta" timestamp with time zone,
    CONSTRAINT "chk_usuario_intentos" CHECK (("intentos_fallidos" >= 0))
);


ALTER TABLE "public"."usuario" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."usuario_rol" (
    "usuario_id" integer NOT NULL,
    "rol_id" integer NOT NULL,
    "fecha_asignacion" timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


ALTER TABLE "public"."usuario_rol" OWNER TO "postgres";


ALTER TABLE "public"."usuario" ALTER COLUMN "usuario_id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."usuario_usuario_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



ALTER TABLE ONLY "public"."_migraciones"
    ADD CONSTRAINT "_migraciones_pkey" PRIMARY KEY ("nombre");



ALTER TABLE ONLY "public"."auditoria"
    ADD CONSTRAINT "auditoria_pkey" PRIMARY KEY ("auditoria_id");



ALTER TABLE ONLY "public"."beneficio_comunidad"
    ADD CONSTRAINT "beneficio_comunidad_pkey" PRIMARY KEY ("beneficio_comunidad_id");



ALTER TABLE ONLY "public"."calificacion_punto"
    ADD CONSTRAINT "calificacion_punto_pkey" PRIMARY KEY ("calificacion_punto_id");



ALTER TABLE ONLY "public"."canjeo_beneficio"
    ADD CONSTRAINT "canjeo_beneficio_pkey" PRIMARY KEY ("canjeo_beneficio_id");



ALTER TABLE ONLY "public"."canjeo"
    ADD CONSTRAINT "canjeo_codigo_canje_key" UNIQUE ("codigo_canje");



ALTER TABLE ONLY "public"."canjeo"
    ADD CONSTRAINT "canjeo_pkey" PRIMARY KEY ("canjeo_id");



ALTER TABLE ONLY "public"."categoria_residuo"
    ADD CONSTRAINT "categoria_residuo_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."categoria_residuo"
    ADD CONSTRAINT "categoria_residuo_nombre_categoria_key" UNIQUE ("nombre_categoria");



ALTER TABLE ONLY "public"."categoria_residuo"
    ADD CONSTRAINT "categoria_residuo_pkey" PRIMARY KEY ("categoria_residuo_id");



ALTER TABLE ONLY "public"."codigo_verificacion"
    ADD CONSTRAINT "codigo_verificacion_pkey" PRIMARY KEY ("codigo_verificacion_id");



ALTER TABLE ONLY "public"."comentario_foro"
    ADD CONSTRAINT "comentario_foro_pkey" PRIMARY KEY ("comentario_foro_id");



ALTER TABLE ONLY "public"."comunidad"
    ADD CONSTRAINT "comunidad_pkey" PRIMARY KEY ("comunidad_id");



ALTER TABLE ONLY "public"."configuracion_usuario"
    ADD CONSTRAINT "configuracion_usuario_pkey" PRIMARY KEY ("usuario_id");



ALTER TABLE ONLY "public"."distribucion_punto"
    ADD CONSTRAINT "distribucion_punto_pkey" PRIMARY KEY ("distribucion_punto_id");



ALTER TABLE ONLY "public"."elemento_personalizado"
    ADD CONSTRAINT "elemento_personalizado_pkey" PRIMARY KEY ("elemento_personalizado_id");



ALTER TABLE ONLY "public"."elemento_usuario"
    ADD CONSTRAINT "elemento_usuario_pkey" PRIMARY KEY ("elemento_usuario_id");



ALTER TABLE ONLY "public"."entidad_administradora"
    ADD CONSTRAINT "entidad_administradora_pkey" PRIMARY KEY ("entidad_administradora_id");



ALTER TABLE ONLY "public"."evento_reciclaje"
    ADD CONSTRAINT "evento_reciclaje_pkey" PRIMARY KEY ("evento_reciclaje_id");



ALTER TABLE ONLY "public"."evento_usuario"
    ADD CONSTRAINT "evento_usuario_pkey" PRIMARY KEY ("evento_reciclaje_id", "usuario_id");



ALTER TABLE ONLY "public"."foro"
    ADD CONSTRAINT "foro_comunidad_id_key" UNIQUE ("comunidad_id");



ALTER TABLE ONLY "public"."foro"
    ADD CONSTRAINT "foro_pkey" PRIMARY KEY ("foro_id");



ALTER TABLE ONLY "public"."logro"
    ADD CONSTRAINT "logro_pkey" PRIMARY KEY ("logro_id");



ALTER TABLE ONLY "public"."logro_usuario"
    ADD CONSTRAINT "logro_usuario_pkey" PRIMARY KEY ("logro_usuario_id");



ALTER TABLE ONLY "public"."meta_comuna"
    ADD CONSTRAINT "meta_comuna_pkey" PRIMARY KEY ("comuna", "mes");



ALTER TABLE ONLY "public"."meta_comunidad"
    ADD CONSTRAINT "meta_comunidad_pkey" PRIMARY KEY ("meta_comunidad_id");



ALTER TABLE ONLY "public"."miembro_comunidad"
    ADD CONSTRAINT "miembro_comunidad_pkey" PRIMARY KEY ("miembro_comunidad_id");



ALTER TABLE ONLY "public"."mision"
    ADD CONSTRAINT "mision_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."mision"
    ADD CONSTRAINT "mision_pkey" PRIMARY KEY ("mision_id");



ALTER TABLE ONLY "public"."movimiento_punto"
    ADD CONSTRAINT "movimiento_punto_pkey" PRIMARY KEY ("movimiento_punto_id");



ALTER TABLE ONLY "public"."nivel"
    ADD CONSTRAINT "nivel_nombre_key" UNIQUE ("nombre");



ALTER TABLE ONLY "public"."nivel"
    ADD CONSTRAINT "nivel_pkey" PRIMARY KEY ("nivel_id");



ALTER TABLE ONLY "public"."nivel"
    ADD CONSTRAINT "nivel_puntos_minimos_key" UNIQUE ("puntos_minimos");



ALTER TABLE ONLY "public"."notificacion"
    ADD CONSTRAINT "notificacion_pkey" PRIMARY KEY ("notificacion_id");



ALTER TABLE ONLY "public"."publicacion_foro"
    ADD CONSTRAINT "publicacion_foro_pkey" PRIMARY KEY ("publicacion_foro_id");



ALTER TABLE ONLY "public"."punto_categoria"
    ADD CONSTRAINT "punto_categoria_pkey" PRIMARY KEY ("punto_reciclaje_id", "categoria_residuo_id");



ALTER TABLE ONLY "public"."punto_qr"
    ADD CONSTRAINT "punto_qr_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."punto_qr"
    ADD CONSTRAINT "punto_qr_pkey" PRIMARY KEY ("punto_reciclaje_id");



ALTER TABLE ONLY "public"."punto_reciclaje"
    ADD CONSTRAINT "punto_reciclaje_osm_id_key" UNIQUE ("osm_id");



ALTER TABLE ONLY "public"."punto_reciclaje"
    ADD CONSTRAINT "punto_reciclaje_pkey" PRIMARY KEY ("punto_reciclaje_id");



ALTER TABLE ONLY "public"."reciclaje"
    ADD CONSTRAINT "reciclaje_pkey" PRIMARY KEY ("reciclaje_id");



ALTER TABLE ONLY "public"."refresh_token"
    ADD CONSTRAINT "refresh_token_pkey" PRIMARY KEY ("refresh_token_id");



ALTER TABLE ONLY "public"."refresh_token"
    ADD CONSTRAINT "refresh_token_token_hash_key" UNIQUE ("token_hash");



ALTER TABLE ONLY "public"."regla_puntuacion"
    ADD CONSTRAINT "regla_puntuacion_pkey" PRIMARY KEY ("regla_puntuacion_id");



ALTER TABLE ONLY "public"."reporte_punto"
    ADD CONSTRAINT "reporte_punto_pkey" PRIMARY KEY ("reporte_punto_id");



ALTER TABLE ONLY "public"."rol"
    ADD CONSTRAINT "rol_nombre_key" UNIQUE ("nombre");



ALTER TABLE ONLY "public"."rol"
    ADD CONSTRAINT "rol_pkey" PRIMARY KEY ("rol_id");



ALTER TABLE ONLY "public"."servicio_tercero"
    ADD CONSTRAINT "servicio_tercero_pkey" PRIMARY KEY ("servicio_tercero_id");



ALTER TABLE ONLY "public"."sugerencia_punto"
    ADD CONSTRAINT "sugerencia_punto_pkey" PRIMARY KEY ("sugerencia_punto_id");



ALTER TABLE ONLY "public"."ticket_mantenimiento"
    ADD CONSTRAINT "ticket_mantenimiento_pkey" PRIMARY KEY ("ticket_mantenimiento_id");



ALTER TABLE ONLY "public"."calificacion_punto"
    ADD CONSTRAINT "uq_calificacion_usuario_punto" UNIQUE ("punto_reciclaje_id", "usuario_id");



ALTER TABLE ONLY "public"."elemento_usuario"
    ADD CONSTRAINT "uq_elemento_usuario" UNIQUE ("usuario_id", "elemento_personalizado_id");



ALTER TABLE ONLY "public"."logro_usuario"
    ADD CONSTRAINT "uq_logro_usuario" UNIQUE ("usuario_id", "logro_id");



ALTER TABLE ONLY "public"."miembro_comunidad"
    ADD CONSTRAINT "uq_miembro_comunidad" UNIQUE ("comunidad_id", "usuario_id");



ALTER TABLE ONLY "public"."usuario"
    ADD CONSTRAINT "usuario_auth_id_key" UNIQUE ("auth_id");



ALTER TABLE ONLY "public"."usuario"
    ADD CONSTRAINT "usuario_correo_electronico_key" UNIQUE ("correo_electronico");



ALTER TABLE ONLY "public"."usuario"
    ADD CONSTRAINT "usuario_identificador_dispositivo_key" UNIQUE ("identificador_dispositivo");



ALTER TABLE ONLY "public"."usuario"
    ADD CONSTRAINT "usuario_pkey" PRIMARY KEY ("usuario_id");



ALTER TABLE ONLY "public"."usuario_rol"
    ADD CONSTRAINT "usuario_rol_pkey" PRIMARY KEY ("usuario_id", "rol_id");



CREATE INDEX "codigo_verificacion_usuario_idx" ON "public"."codigo_verificacion" USING "btree" ("usuario_id", "creado_en" DESC);



CREATE INDEX "idx_auditoria_fecha" ON "public"."auditoria" USING "btree" ("fecha" DESC);



CREATE INDEX "idx_auditoria_registro" ON "public"."auditoria" USING "btree" ("tabla", "registro_id");



CREATE INDEX "idx_auditoria_usuario" ON "public"."auditoria" USING "btree" ("usuario_id");



CREATE INDEX "idx_beneficio_comunidad_meta" ON "public"."beneficio_comunidad" USING "btree" ("meta_comunidad_id");



CREATE INDEX "idx_calificacion_moderacion" ON "public"."calificacion_punto" USING "btree" ("estado_moderacion") WHERE ("comentario" IS NOT NULL);



CREATE INDEX "idx_calificacion_punto" ON "public"."calificacion_punto" USING "btree" ("punto_reciclaje_id");



CREATE INDEX "idx_canjeo_beneficio" ON "public"."canjeo" USING "btree" ("canjeo_beneficio_id");



CREATE INDEX "idx_canjeo_beneficio_entidad" ON "public"."canjeo_beneficio" USING "btree" ("entidad_administradora_id");



CREATE INDEX "idx_canjeo_estado" ON "public"."canjeo" USING "btree" ("estado_canje", "fecha" DESC);



CREATE INDEX "idx_canjeo_usuario" ON "public"."canjeo" USING "btree" ("usuario_id");



CREATE INDEX "idx_comentario_foro_publicacion" ON "public"."comentario_foro" USING "btree" ("publicacion_foro_id");



CREATE INDEX "idx_comentario_foro_usuario" ON "public"."comentario_foro" USING "btree" ("usuario_id");



CREATE INDEX "idx_comunidad_creador" ON "public"."comunidad" USING "btree" ("creador_id");



CREATE INDEX "idx_distribucion_usuario" ON "public"."distribucion_punto" USING "btree" ("usuario_id");



CREATE INDEX "idx_elemento_usuario_elemento" ON "public"."elemento_usuario" USING "btree" ("elemento_personalizado_id");



CREATE INDEX "idx_evento_entidad" ON "public"."evento_reciclaje" USING "btree" ("entidad_administradora_id");



CREATE INDEX "idx_evento_inicio" ON "public"."evento_reciclaje" USING "btree" ("fecha_inicio");



CREATE INDEX "idx_evento_punto" ON "public"."evento_reciclaje" USING "btree" ("punto_reciclaje_id");



CREATE INDEX "idx_evento_usuario_usuario" ON "public"."evento_usuario" USING "btree" ("usuario_id");



CREATE INDEX "idx_logro_usuario_logro" ON "public"."logro_usuario" USING "btree" ("logro_id");



CREATE INDEX "idx_meta_comunidad_comunidad" ON "public"."meta_comunidad" USING "btree" ("comunidad_id");



CREATE INDEX "idx_miembro_usuario" ON "public"."miembro_comunidad" USING "btree" ("usuario_id");



CREATE INDEX "idx_movimiento_comunidad" ON "public"."movimiento_punto" USING "btree" ("comunidad_id");



CREATE INDEX "idx_movimiento_fecha" ON "public"."movimiento_punto" USING "btree" ("fecha_movimiento");



CREATE INDEX "idx_movimiento_usuario" ON "public"."movimiento_punto" USING "btree" ("usuario_id");



CREATE INDEX "idx_notificacion_usuario" ON "public"."notificacion" USING "btree" ("usuario_id", "fecha_envio" DESC);



CREATE INDEX "idx_publicacion_foro_foro" ON "public"."publicacion_foro" USING "btree" ("foro_id");



CREATE INDEX "idx_publicacion_foro_usuario" ON "public"."publicacion_foro" USING "btree" ("usuario_id");



CREATE INDEX "idx_punto_categoria_categoria" ON "public"."punto_categoria" USING "btree" ("categoria_residuo_id");



CREATE INDEX "idx_punto_comuna" ON "public"."punto_reciclaje" USING "btree" ("comuna");



CREATE INDEX "idx_punto_entidad" ON "public"."punto_reciclaje" USING "btree" ("entidad_administradora_id");



CREATE INDEX "idx_punto_reciclaje_estado" ON "public"."punto_reciclaje" USING "btree" ("estado_operativo");



CREATE INDEX "idx_reciclaje_categoria" ON "public"."reciclaje" USING "btree" ("categoria_residuo_id");



CREATE INDEX "idx_reciclaje_en_revision" ON "public"."reciclaje" USING "btree" ("fecha_reciclaje") WHERE (("estado_validacion")::"text" = 'en_revision'::"text");



CREATE INDEX "idx_reciclaje_fecha" ON "public"."reciclaje" USING "btree" ("fecha_reciclaje");



CREATE INDEX "idx_reciclaje_punto" ON "public"."reciclaje" USING "btree" ("punto_reciclaje_id");



CREATE INDEX "idx_reciclaje_usuario" ON "public"."reciclaje" USING "btree" ("usuario_id");



CREATE INDEX "idx_reciclaje_usuario_fecha" ON "public"."reciclaje" USING "btree" ("usuario_id", "fecha_reciclaje");



CREATE INDEX "idx_regla_categoria_vigencia" ON "public"."regla_puntuacion" USING "btree" ("categoria_residuo_id", "fecha_inicio_vigencia" DESC);



CREATE INDEX "idx_regla_entidad" ON "public"."regla_puntuacion" USING "btree" ("entidad_administradora_id");



CREATE INDEX "idx_reporte_estado" ON "public"."reporte_punto" USING "btree" ("estado_reporte", "fecha_reporte" DESC);



CREATE INDEX "idx_reporte_punto" ON "public"."reporte_punto" USING "btree" ("punto_reciclaje_id");



CREATE INDEX "idx_reporte_usuario" ON "public"."reporte_punto" USING "btree" ("usuario_id");



CREATE INDEX "idx_sugerencia_estado" ON "public"."sugerencia_punto" USING "btree" ("estado", "fecha_sugerencia" DESC);



CREATE INDEX "idx_sugerencia_usuario" ON "public"."sugerencia_punto" USING "btree" ("usuario_id");



CREATE INDEX "idx_ticket_estado" ON "public"."ticket_mantenimiento" USING "btree" ("estado_ticket");



CREATE INDEX "idx_ticket_reporte" ON "public"."ticket_mantenimiento" USING "btree" ("reporte_punto_id");



CREATE INDEX "idx_ticket_trabajador" ON "public"."ticket_mantenimiento" USING "btree" ("trabajador_id");



CREATE INDEX "idx_usuario_rol_rol" ON "public"."usuario_rol" USING "btree" ("rol_id");



CREATE INDEX "refresh_token_familia_idx" ON "public"."refresh_token" USING "btree" ("familia_id");



CREATE INDEX "refresh_token_usuario_idx" ON "public"."refresh_token" USING "btree" ("usuario_id");



CREATE UNIQUE INDEX "usuario_correo_unico" ON "public"."usuario" USING "btree" ("lower"(("correo_electronico")::"text"));



CREATE OR REPLACE TRIGGER "trg_crear_qr_punto" AFTER INSERT ON "public"."punto_reciclaje" FOR EACH ROW EXECUTE FUNCTION "public"."crear_qr_punto"();



ALTER TABLE ONLY "public"."auditoria"
    ADD CONSTRAINT "auditoria_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."beneficio_comunidad"
    ADD CONSTRAINT "beneficio_comunidad_meta_comunidad_id_fkey" FOREIGN KEY ("meta_comunidad_id") REFERENCES "public"."meta_comunidad"("meta_comunidad_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."calificacion_punto"
    ADD CONSTRAINT "calificacion_punto_moderado_por_fkey" FOREIGN KEY ("moderado_por") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."calificacion_punto"
    ADD CONSTRAINT "calificacion_punto_punto_reciclaje_id_fkey" FOREIGN KEY ("punto_reciclaje_id") REFERENCES "public"."punto_reciclaje"("punto_reciclaje_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."calificacion_punto"
    ADD CONSTRAINT "calificacion_punto_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id");



ALTER TABLE ONLY "public"."canjeo_beneficio"
    ADD CONSTRAINT "canjeo_beneficio_entidad_administradora_id_fkey" FOREIGN KEY ("entidad_administradora_id") REFERENCES "public"."entidad_administradora"("entidad_administradora_id");



ALTER TABLE ONLY "public"."canjeo"
    ADD CONSTRAINT "canjeo_canjeo_beneficio_id_fkey" FOREIGN KEY ("canjeo_beneficio_id") REFERENCES "public"."canjeo_beneficio"("canjeo_beneficio_id");



ALTER TABLE ONLY "public"."canjeo"
    ADD CONSTRAINT "canjeo_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id");



ALTER TABLE ONLY "public"."canjeo"
    ADD CONSTRAINT "canjeo_validado_por_fkey" FOREIGN KEY ("validado_por") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."codigo_verificacion"
    ADD CONSTRAINT "codigo_verificacion_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."comentario_foro"
    ADD CONSTRAINT "comentario_foro_publicacion_foro_id_fkey" FOREIGN KEY ("publicacion_foro_id") REFERENCES "public"."publicacion_foro"("publicacion_foro_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."comentario_foro"
    ADD CONSTRAINT "comentario_foro_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id");



ALTER TABLE ONLY "public"."comunidad"
    ADD CONSTRAINT "comunidad_creador_id_fkey" FOREIGN KEY ("creador_id") REFERENCES "public"."usuario"("usuario_id");



ALTER TABLE ONLY "public"."configuracion_usuario"
    ADD CONSTRAINT "configuracion_usuario_elemento_app_id_fkey" FOREIGN KEY ("elemento_app_id") REFERENCES "public"."elemento_usuario"("elemento_usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."configuracion_usuario"
    ADD CONSTRAINT "configuracion_usuario_elemento_avatar_id_fkey" FOREIGN KEY ("elemento_avatar_id") REFERENCES "public"."elemento_usuario"("elemento_usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."configuracion_usuario"
    ADD CONSTRAINT "configuracion_usuario_elemento_mapa_id_fkey" FOREIGN KEY ("elemento_mapa_id") REFERENCES "public"."elemento_usuario"("elemento_usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."configuracion_usuario"
    ADD CONSTRAINT "configuracion_usuario_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."distribucion_punto"
    ADD CONSTRAINT "distribucion_punto_comunidad_destino_id_fkey" FOREIGN KEY ("comunidad_destino_id") REFERENCES "public"."comunidad"("comunidad_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."distribucion_punto"
    ADD CONSTRAINT "distribucion_punto_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."elemento_usuario"
    ADD CONSTRAINT "elemento_usuario_elemento_personalizado_id_fkey" FOREIGN KEY ("elemento_personalizado_id") REFERENCES "public"."elemento_personalizado"("elemento_personalizado_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."elemento_usuario"
    ADD CONSTRAINT "elemento_usuario_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."evento_reciclaje"
    ADD CONSTRAINT "evento_reciclaje_entidad_administradora_id_fkey" FOREIGN KEY ("entidad_administradora_id") REFERENCES "public"."entidad_administradora"("entidad_administradora_id");



ALTER TABLE ONLY "public"."evento_reciclaje"
    ADD CONSTRAINT "evento_reciclaje_punto_reciclaje_id_fkey" FOREIGN KEY ("punto_reciclaje_id") REFERENCES "public"."punto_reciclaje"("punto_reciclaje_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."evento_usuario"
    ADD CONSTRAINT "evento_usuario_evento_reciclaje_id_fkey" FOREIGN KEY ("evento_reciclaje_id") REFERENCES "public"."evento_reciclaje"("evento_reciclaje_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."evento_usuario"
    ADD CONSTRAINT "evento_usuario_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."foro"
    ADD CONSTRAINT "foro_comunidad_id_fkey" FOREIGN KEY ("comunidad_id") REFERENCES "public"."comunidad"("comunidad_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."logro"
    ADD CONSTRAINT "logro_elemento_personalizado_id_fkey" FOREIGN KEY ("elemento_personalizado_id") REFERENCES "public"."elemento_personalizado"("elemento_personalizado_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."logro_usuario"
    ADD CONSTRAINT "logro_usuario_logro_id_fkey" FOREIGN KEY ("logro_id") REFERENCES "public"."logro"("logro_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."logro_usuario"
    ADD CONSTRAINT "logro_usuario_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."meta_comunidad"
    ADD CONSTRAINT "meta_comunidad_comunidad_id_fkey" FOREIGN KEY ("comunidad_id") REFERENCES "public"."comunidad"("comunidad_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."meta_comunidad"
    ADD CONSTRAINT "meta_comunidad_entidad_administradora_id_fkey" FOREIGN KEY ("entidad_administradora_id") REFERENCES "public"."entidad_administradora"("entidad_administradora_id");



ALTER TABLE ONLY "public"."miembro_comunidad"
    ADD CONSTRAINT "miembro_comunidad_comunidad_id_fkey" FOREIGN KEY ("comunidad_id") REFERENCES "public"."comunidad"("comunidad_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."miembro_comunidad"
    ADD CONSTRAINT "miembro_comunidad_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."movimiento_punto"
    ADD CONSTRAINT "movimiento_punto_comunidad_id_fkey" FOREIGN KEY ("comunidad_id") REFERENCES "public"."comunidad"("comunidad_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."movimiento_punto"
    ADD CONSTRAINT "movimiento_punto_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."notificacion"
    ADD CONSTRAINT "notificacion_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."publicacion_foro"
    ADD CONSTRAINT "publicacion_foro_foro_id_fkey" FOREIGN KEY ("foro_id") REFERENCES "public"."foro"("foro_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."publicacion_foro"
    ADD CONSTRAINT "publicacion_foro_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id");



ALTER TABLE ONLY "public"."punto_categoria"
    ADD CONSTRAINT "punto_categoria_categoria_residuo_id_fkey" FOREIGN KEY ("categoria_residuo_id") REFERENCES "public"."categoria_residuo"("categoria_residuo_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."punto_categoria"
    ADD CONSTRAINT "punto_categoria_punto_reciclaje_id_fkey" FOREIGN KEY ("punto_reciclaje_id") REFERENCES "public"."punto_reciclaje"("punto_reciclaje_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."punto_qr"
    ADD CONSTRAINT "punto_qr_punto_reciclaje_id_fkey" FOREIGN KEY ("punto_reciclaje_id") REFERENCES "public"."punto_reciclaje"("punto_reciclaje_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."punto_reciclaje"
    ADD CONSTRAINT "punto_reciclaje_entidad_administradora_id_fkey" FOREIGN KEY ("entidad_administradora_id") REFERENCES "public"."entidad_administradora"("entidad_administradora_id");



ALTER TABLE ONLY "public"."reciclaje"
    ADD CONSTRAINT "reciclaje_categoria_residuo_id_fkey" FOREIGN KEY ("categoria_residuo_id") REFERENCES "public"."categoria_residuo"("categoria_residuo_id");



ALTER TABLE ONLY "public"."reciclaje"
    ADD CONSTRAINT "reciclaje_punto_reciclaje_id_fkey" FOREIGN KEY ("punto_reciclaje_id") REFERENCES "public"."punto_reciclaje"("punto_reciclaje_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."reciclaje"
    ADD CONSTRAINT "reciclaje_revisado_por_fkey" FOREIGN KEY ("revisado_por") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."reciclaje"
    ADD CONSTRAINT "reciclaje_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id");



ALTER TABLE ONLY "public"."refresh_token"
    ADD CONSTRAINT "refresh_token_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."regla_puntuacion"
    ADD CONSTRAINT "regla_puntuacion_categoria_residuo_id_fkey" FOREIGN KEY ("categoria_residuo_id") REFERENCES "public"."categoria_residuo"("categoria_residuo_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."regla_puntuacion"
    ADD CONSTRAINT "regla_puntuacion_entidad_administradora_id_fkey" FOREIGN KEY ("entidad_administradora_id") REFERENCES "public"."entidad_administradora"("entidad_administradora_id");



ALTER TABLE ONLY "public"."reporte_punto"
    ADD CONSTRAINT "reporte_punto_punto_reciclaje_id_fkey" FOREIGN KEY ("punto_reciclaje_id") REFERENCES "public"."punto_reciclaje"("punto_reciclaje_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reporte_punto"
    ADD CONSTRAINT "reporte_punto_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id");



ALTER TABLE ONLY "public"."servicio_tercero"
    ADD CONSTRAINT "servicio_tercero_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."sugerencia_punto"
    ADD CONSTRAINT "sugerencia_punto_punto_reciclaje_id_fkey" FOREIGN KEY ("punto_reciclaje_id") REFERENCES "public"."punto_reciclaje"("punto_reciclaje_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."sugerencia_punto"
    ADD CONSTRAINT "sugerencia_punto_revisado_por_fkey" FOREIGN KEY ("revisado_por") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."sugerencia_punto"
    ADD CONSTRAINT "sugerencia_punto_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."ticket_mantenimiento"
    ADD CONSTRAINT "ticket_mantenimiento_reporte_punto_id_fkey" FOREIGN KEY ("reporte_punto_id") REFERENCES "public"."reporte_punto"("reporte_punto_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."ticket_mantenimiento"
    ADD CONSTRAINT "ticket_mantenimiento_trabajador_id_fkey" FOREIGN KEY ("trabajador_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."usuario"
    ADD CONSTRAINT "usuario_auth_id_fkey" FOREIGN KEY ("auth_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."usuario_rol"
    ADD CONSTRAINT "usuario_rol_rol_id_fkey" FOREIGN KEY ("rol_id") REFERENCES "public"."rol"("rol_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."usuario_rol"
    ADD CONSTRAINT "usuario_rol_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "public"."usuario"("usuario_id") ON DELETE CASCADE;



ALTER TABLE "public"."_migraciones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "app_lectura_propia" ON "public"."calificacion_punto" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."canjeo" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."configuracion_usuario" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."distribucion_punto" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."elemento_usuario" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."evento_usuario" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."logro_usuario" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."miembro_comunidad" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."movimiento_punto" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."notificacion" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."reciclaje" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."reporte_punto" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."sugerencia_punto" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_propia" ON "public"."usuario" FOR SELECT TO "authenticated" USING (("auth_id" = ( SELECT "auth"."uid"() AS "uid")));



CREATE POLICY "app_lectura_propia" ON "public"."usuario_rol" FOR SELECT TO "authenticated" USING (("usuario_id" = ( SELECT "public"."app_usuario_id"() AS "app_usuario_id")));



CREATE POLICY "app_lectura_publica" ON "public"."beneficio_comunidad" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."canjeo_beneficio" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."categoria_residuo" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."comunidad" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."elemento_personalizado" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."entidad_administradora" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."evento_reciclaje" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."foro" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."logro" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."meta_comuna" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."meta_comunidad" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."mision" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."nivel" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."punto_categoria" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."punto_reciclaje" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."regla_puntuacion" FOR SELECT TO "authenticated", "anon" USING (true);



CREATE POLICY "app_lectura_publica" ON "public"."rol" FOR SELECT TO "authenticated", "anon" USING (true);



ALTER TABLE "public"."auditoria" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."beneficio_comunidad" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."calificacion_punto" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."canjeo" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."canjeo_beneficio" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."categoria_residuo" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."codigo_verificacion" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."comentario_foro" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."comunidad" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."configuracion_usuario" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."distribucion_punto" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."elemento_personalizado" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."elemento_usuario" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."entidad_administradora" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."evento_reciclaje" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."evento_usuario" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."foro" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."logro" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."logro_usuario" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."meta_comuna" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."meta_comunidad" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."miembro_comunidad" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."mision" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."movimiento_punto" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."nivel" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."notificacion" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."publicacion_foro" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."punto_categoria" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."punto_qr" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."punto_reciclaje" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."reciclaje" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."refresh_token" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."regla_puntuacion" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."reporte_punto" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."rol" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."servicio_tercero" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."sugerencia_punto" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."ticket_mantenimiento" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."usuario" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."usuario_rol" ENABLE ROW LEVEL SECURITY;


GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



REVOKE ALL ON FUNCTION "public"."_progreso_logro"("p_usuario" integer, "p_metrica" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."_progreso_logro"("p_usuario" integer, "p_metrica" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."_racha"("p_usuario" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."_racha"("p_usuario" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."_racha_maxima"("p_usuario" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."_racha_maxima"("p_usuario" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."api_cancelar_canje"("p_id" integer, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_cancelar_canje"("p_id" integer, "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."api_cancelar_canje"("p_id" integer, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."api_crear_punto"("p_nombre" "text", "p_direccion" "text", "p_comuna" "text", "p_latitud" numeric, "p_longitud" numeric, "p_entidad" integer, "p_materiales" integer[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_crear_punto"("p_nombre" "text", "p_direccion" "text", "p_comuna" "text", "p_latitud" numeric, "p_longitud" numeric, "p_entidad" integer, "p_materiales" integer[]) TO "service_role";
GRANT ALL ON FUNCTION "public"."api_crear_punto"("p_nombre" "text", "p_direccion" "text", "p_comuna" "text", "p_latitud" numeric, "p_longitud" numeric, "p_entidad" integer, "p_materiales" integer[]) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."api_desactivar_punto"("p_id" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_desactivar_punto"("p_id" integer) TO "service_role";
GRANT ALL ON FUNCTION "public"."api_desactivar_punto"("p_id" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."api_exigir_administrador"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_exigir_administrador"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."api_reactivar_punto"("p_id" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_reactivar_punto"("p_id" integer) TO "service_role";
GRANT ALL ON FUNCTION "public"."api_reactivar_punto"("p_id" integer) TO "authenticated";



REVOKE ALL ON FUNCTION "public"."api_repartir_puntos_comunidad"("p_comunidad" integer, "p_puntos" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_repartir_puntos_comunidad"("p_comunidad" integer, "p_puntos" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."api_repartir_puntos_comunidad"("p_comunidad" integer, "p_puntos" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."api_revisar_reciclaje"("p_id" integer, "p_aprobar" boolean, "p_motivo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_revisar_reciclaje"("p_id" integer, "p_aprobar" boolean, "p_motivo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."api_revisar_reciclaje"("p_id" integer, "p_aprobar" boolean, "p_motivo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."api_rotar_qr"("p_punto" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_rotar_qr"("p_punto" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."api_rotar_qr"("p_punto" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."api_validar_canje"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."api_validar_canje"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."api_validar_canje"("p_codigo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_actividad_comuna"("p_comuna" "text", "p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_actividad_comuna"("p_comuna" "text", "p_limite" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_actividad_comuna"("p_comuna" "text", "p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_beneficios"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_beneficios"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_beneficios"() TO "service_role";
GRANT ALL ON FUNCTION "public"."app_beneficios"() TO "anon";



REVOKE ALL ON FUNCTION "public"."app_calificar"("p_id_punto" integer, "p_puntuacion" integer, "p_etiquetas" "text"[], "p_comentario" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_calificar"("p_id_punto" integer, "p_puntuacion" integer, "p_etiquetas" "text"[], "p_comentario" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_calificar"("p_id_punto" integer, "p_puntuacion" integer, "p_etiquetas" "text"[], "p_comentario" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_comunidad_hoy"("p_comuna" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_comunidad_hoy"("p_comuna" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_comunidad_hoy"("p_comuna" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_comunidades"("p_comuna" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_comunidades"("p_comuna" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_comunidades"("p_comuna" "text") TO "service_role";
GRANT ALL ON FUNCTION "public"."app_comunidades"("p_comuna" "text") TO "anon";



REVOKE ALL ON FUNCTION "public"."app_crear_comunidad"("p_nombre" "text", "p_descripcion" "text", "p_comuna" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_crear_comunidad"("p_nombre" "text", "p_descripcion" "text", "p_comuna" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_crear_comunidad"("p_nombre" "text", "p_descripcion" "text", "p_comuna" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_generar_canje"("p_id_beneficio" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_generar_canje"("p_id_beneficio" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_generar_canje"("p_id_beneficio" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_guardar_alias"("p_alias" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_guardar_alias"("p_alias" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_guardar_alias"("p_alias" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_logros"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_logros"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_logros"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_mi_perfil"("p_movimientos" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_mi_perfil"("p_movimientos" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_mi_perfil"("p_movimientos" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_mi_resumen"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_mi_resumen"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_mi_resumen"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_miembros_comunidad"("p_id" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_miembros_comunidad"("p_id" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_miembros_comunidad"("p_id" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_mis_canjes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_mis_canjes"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_mis_canjes"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_mis_postulaciones"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_mis_postulaciones"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_mis_postulaciones"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_mis_reportes"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_mis_reportes"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_mis_reportes"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_misiones_semana"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_misiones_semana"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_misiones_semana"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_niveles"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_niveles"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_niveles"() TO "service_role";
GRANT ALL ON FUNCTION "public"."app_niveles"() TO "anon";



REVOKE ALL ON FUNCTION "public"."app_ocultar_ranking"("p_oculto" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_ocultar_ranking"("p_oculto" boolean) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_ocultar_ranking"("p_oculto" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_opiniones_punto"("p_id_punto" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_opiniones_punto"("p_id_punto" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_opiniones_punto"("p_id_punto" integer) TO "service_role";
GRANT ALL ON FUNCTION "public"."app_opiniones_punto"("p_id_punto" integer) TO "anon";



REVOKE ALL ON FUNCTION "public"."app_postular_servicio"("p_nombre" "text", "p_contacto" "text", "p_comunas" "text"[], "p_materiales" "text"[], "p_descripcion" "text", "p_retira_a_domicilio" boolean, "p_horario" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_postular_servicio"("p_nombre" "text", "p_contacto" "text", "p_comunas" "text"[], "p_materiales" "text"[], "p_descripcion" "text", "p_retira_a_domicilio" boolean, "p_horario" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_postular_servicio"("p_nombre" "text", "p_contacto" "text", "p_comunas" "text"[], "p_materiales" "text"[], "p_descripcion" "text", "p_retira_a_domicilio" boolean, "p_horario" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_publicaciones_comunidad"("p_id" integer, "p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_publicaciones_comunidad"("p_id" integer, "p_limite" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_publicaciones_comunidad"("p_id" integer, "p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_publicar_comunidad"("p_id" integer, "p_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_publicar_comunidad"("p_id" integer, "p_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_publicar_comunidad"("p_id" integer, "p_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_puntos_cercanos"("p_lat" double precision, "p_lng" double precision, "radio_km" double precision, "comuna_filtro" "text", "materiales_filtro" "text"[], "solo_disponibles" boolean, "calificacion_minima" double precision) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_puntos_cercanos"("p_lat" double precision, "p_lng" double precision, "radio_km" double precision, "comuna_filtro" "text", "materiales_filtro" "text"[], "solo_disponibles" boolean, "calificacion_minima" double precision) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_puntos_cercanos"("p_lat" double precision, "p_lng" double precision, "radio_km" double precision, "comuna_filtro" "text", "materiales_filtro" "text"[], "solo_disponibles" boolean, "calificacion_minima" double precision) TO "service_role";
GRANT ALL ON FUNCTION "public"."app_puntos_cercanos"("p_lat" double precision, "p_lng" double precision, "radio_km" double precision, "comuna_filtro" "text", "materiales_filtro" "text"[], "solo_disponibles" boolean, "calificacion_minima" double precision) TO "anon";



REVOKE ALL ON FUNCTION "public"."app_ranking_semana"("p_limite" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_ranking_semana"("p_limite" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_ranking_semana"("p_limite" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_reclamar_logro"("p_codigo" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_reclamar_logro"("p_codigo" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_reclamar_logro"("p_codigo" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_registrar_reciclaje"("p_codigo_categoria" "text", "p_id_punto" integer, "p_cantidad" integer, "p_confianza_ia" double precision) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_registrar_reciclaje"("p_codigo_categoria" "text", "p_id_punto" integer, "p_cantidad" integer, "p_confianza_ia" double precision) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_registrar_reciclaje"("p_codigo_categoria" "text", "p_id_punto" integer, "p_cantidad" integer, "p_confianza_ia" double precision) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_reportar_estado"("p_id_punto" integer, "p_tipo" "text", "p_comentario" "text", "p_lat" double precision, "p_lng" double precision, "p_precision_gps" double precision, "p_ubicacion_simulada" boolean, "p_foto_ruta" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_reportar_estado"("p_id_punto" integer, "p_tipo" "text", "p_comentario" "text", "p_lat" double precision, "p_lng" double precision, "p_precision_gps" double precision, "p_ubicacion_simulada" boolean, "p_foto_ruta" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_reportar_estado"("p_id_punto" integer, "p_tipo" "text", "p_comentario" "text", "p_lat" double precision, "p_lng" double precision, "p_precision_gps" double precision, "p_ubicacion_simulada" boolean, "p_foto_ruta" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_resumen_hoy"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_resumen_hoy"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_resumen_hoy"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_salir_comunidad"("p_id" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_salir_comunidad"("p_id" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_salir_comunidad"("p_id" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_servicios"("comuna_filtro" "text", "materiales_filtro" "text"[]) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_servicios"("comuna_filtro" "text", "materiales_filtro" "text"[]) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_servicios"("comuna_filtro" "text", "materiales_filtro" "text"[]) TO "service_role";
GRANT ALL ON FUNCTION "public"."app_servicios"("comuna_filtro" "text", "materiales_filtro" "text"[]) TO "anon";



REVOKE ALL ON FUNCTION "public"."app_sorpresa_hoy"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_sorpresa_hoy"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_sorpresa_hoy"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_unirse_comunidad"("p_id" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_unirse_comunidad"("p_id" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_unirse_comunidad"("p_id" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."app_usuario_id"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."app_usuario_id"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."app_usuario_id"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."crear_qr_punto"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."crear_qr_punto"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."handle_auth_user_email_change"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."handle_auth_user_email_change"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."handle_new_auth_user"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."handle_new_auth_user"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."registrar_auditoria"("p_accion" "text", "p_tabla" "text", "p_registro_id" "text", "p_antes" "jsonb", "p_despues" "jsonb") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."registrar_auditoria"("p_accion" "text", "p_tabla" "text", "p_registro_id" "text", "p_antes" "jsonb", "p_despues" "jsonb") TO "service_role";



REVOKE ALL ON FUNCTION "public"."saldo_de"("p_usuario" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."saldo_de"("p_usuario" integer) TO "service_role";



GRANT ALL ON TABLE "public"."_migraciones" TO "service_role";



GRANT ALL ON TABLE "public"."auditoria" TO "service_role";



GRANT ALL ON SEQUENCE "public"."auditoria_auditoria_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."auditoria_auditoria_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."auditoria_auditoria_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."beneficio_comunidad" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."beneficio_comunidad" TO "authenticated";
GRANT ALL ON TABLE "public"."beneficio_comunidad" TO "service_role";



GRANT ALL ON SEQUENCE "public"."beneficio_comunidad_beneficio_comunidad_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."beneficio_comunidad_beneficio_comunidad_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."beneficio_comunidad_beneficio_comunidad_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."calificacion_punto" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."calificacion_punto" TO "authenticated";
GRANT ALL ON TABLE "public"."calificacion_punto" TO "service_role";



GRANT ALL ON SEQUENCE "public"."calificacion_punto_calificacion_punto_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."calificacion_punto_calificacion_punto_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."calificacion_punto_calificacion_punto_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."canjeo" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."canjeo" TO "authenticated";
GRANT ALL ON TABLE "public"."canjeo" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."canjeo_beneficio" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."canjeo_beneficio" TO "authenticated";
GRANT ALL ON TABLE "public"."canjeo_beneficio" TO "service_role";



GRANT ALL ON SEQUENCE "public"."canjeo_beneficio_canjeo_beneficio_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."canjeo_beneficio_canjeo_beneficio_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."canjeo_beneficio_canjeo_beneficio_id_seq" TO "service_role";



GRANT ALL ON SEQUENCE "public"."canjeo_canjeo_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."canjeo_canjeo_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."canjeo_canjeo_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."categoria_residuo" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."categoria_residuo" TO "authenticated";
GRANT ALL ON TABLE "public"."categoria_residuo" TO "service_role";



GRANT ALL ON SEQUENCE "public"."categoria_residuo_categoria_residuo_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."categoria_residuo_categoria_residuo_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."categoria_residuo_categoria_residuo_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."codigo_verificacion" TO "service_role";



GRANT ALL ON SEQUENCE "public"."codigo_verificacion_codigo_verificacion_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."codigo_verificacion_codigo_verificacion_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."codigo_verificacion_codigo_verificacion_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."comentario_foro" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."comentario_foro" TO "authenticated";
GRANT ALL ON TABLE "public"."comentario_foro" TO "service_role";



GRANT ALL ON SEQUENCE "public"."comentario_foro_comentario_foro_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."comentario_foro_comentario_foro_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."comentario_foro_comentario_foro_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."comunidad" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."comunidad" TO "authenticated";
GRANT ALL ON TABLE "public"."comunidad" TO "service_role";



GRANT ALL ON SEQUENCE "public"."comunidad_comunidad_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."comunidad_comunidad_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."comunidad_comunidad_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."configuracion_usuario" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."configuracion_usuario" TO "authenticated";
GRANT ALL ON TABLE "public"."configuracion_usuario" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."distribucion_punto" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."distribucion_punto" TO "authenticated";
GRANT ALL ON TABLE "public"."distribucion_punto" TO "service_role";



GRANT ALL ON SEQUENCE "public"."distribucion_punto_distribucion_punto_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."distribucion_punto_distribucion_punto_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."distribucion_punto_distribucion_punto_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."elemento_personalizado" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."elemento_personalizado" TO "authenticated";
GRANT ALL ON TABLE "public"."elemento_personalizado" TO "service_role";



GRANT ALL ON SEQUENCE "public"."elemento_personalizado_elemento_personalizado_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."elemento_personalizado_elemento_personalizado_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."elemento_personalizado_elemento_personalizado_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."elemento_usuario" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."elemento_usuario" TO "authenticated";
GRANT ALL ON TABLE "public"."elemento_usuario" TO "service_role";



GRANT ALL ON SEQUENCE "public"."elemento_usuario_elemento_usuario_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."elemento_usuario_elemento_usuario_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."elemento_usuario_elemento_usuario_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."entidad_administradora" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."entidad_administradora" TO "authenticated";
GRANT ALL ON TABLE "public"."entidad_administradora" TO "service_role";



GRANT ALL ON SEQUENCE "public"."entidad_administradora_entidad_administradora_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."entidad_administradora_entidad_administradora_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."entidad_administradora_entidad_administradora_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."evento_reciclaje" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."evento_reciclaje" TO "authenticated";
GRANT ALL ON TABLE "public"."evento_reciclaje" TO "service_role";



GRANT ALL ON SEQUENCE "public"."evento_reciclaje_evento_reciclaje_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."evento_reciclaje_evento_reciclaje_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."evento_reciclaje_evento_reciclaje_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."evento_usuario" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."evento_usuario" TO "authenticated";
GRANT ALL ON TABLE "public"."evento_usuario" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."foro" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."foro" TO "authenticated";
GRANT ALL ON TABLE "public"."foro" TO "service_role";



GRANT ALL ON SEQUENCE "public"."foro_foro_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."foro_foro_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."foro_foro_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."logro" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."logro" TO "authenticated";
GRANT ALL ON TABLE "public"."logro" TO "service_role";



GRANT ALL ON SEQUENCE "public"."logro_logro_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."logro_logro_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."logro_logro_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."logro_usuario" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."logro_usuario" TO "authenticated";
GRANT ALL ON TABLE "public"."logro_usuario" TO "service_role";



GRANT ALL ON SEQUENCE "public"."logro_usuario_logro_usuario_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."logro_usuario_logro_usuario_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."logro_usuario_logro_usuario_id_seq" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."meta_comuna" TO "anon";
GRANT SELECT,MAINTAIN ON TABLE "public"."meta_comuna" TO "authenticated";
GRANT ALL ON TABLE "public"."meta_comuna" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."meta_comunidad" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."meta_comunidad" TO "authenticated";
GRANT ALL ON TABLE "public"."meta_comunidad" TO "service_role";



GRANT ALL ON SEQUENCE "public"."meta_comunidad_meta_comunidad_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."meta_comunidad_meta_comunidad_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."meta_comunidad_meta_comunidad_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."miembro_comunidad" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."miembro_comunidad" TO "authenticated";
GRANT ALL ON TABLE "public"."miembro_comunidad" TO "service_role";



GRANT ALL ON SEQUENCE "public"."miembro_comunidad_miembro_comunidad_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."miembro_comunidad_miembro_comunidad_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."miembro_comunidad_miembro_comunidad_id_seq" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."mision" TO "anon";
GRANT SELECT,MAINTAIN ON TABLE "public"."mision" TO "authenticated";
GRANT ALL ON TABLE "public"."mision" TO "service_role";



GRANT ALL ON SEQUENCE "public"."mision_mision_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."mision_mision_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."mision_mision_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."movimiento_punto" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."movimiento_punto" TO "authenticated";
GRANT ALL ON TABLE "public"."movimiento_punto" TO "service_role";



GRANT ALL ON SEQUENCE "public"."movimiento_punto_movimiento_punto_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."movimiento_punto_movimiento_punto_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."movimiento_punto_movimiento_punto_id_seq" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."nivel" TO "anon";
GRANT SELECT,MAINTAIN ON TABLE "public"."nivel" TO "authenticated";
GRANT ALL ON TABLE "public"."nivel" TO "service_role";



GRANT ALL ON SEQUENCE "public"."nivel_nivel_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."nivel_nivel_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."nivel_nivel_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."notificacion" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."notificacion" TO "authenticated";
GRANT ALL ON TABLE "public"."notificacion" TO "service_role";



GRANT ALL ON SEQUENCE "public"."notificacion_notificacion_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."notificacion_notificacion_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."notificacion_notificacion_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."publicacion_foro" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."publicacion_foro" TO "authenticated";
GRANT ALL ON TABLE "public"."publicacion_foro" TO "service_role";



GRANT ALL ON SEQUENCE "public"."publicacion_foro_publicacion_foro_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."publicacion_foro_publicacion_foro_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."publicacion_foro_publicacion_foro_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."punto_categoria" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."punto_categoria" TO "authenticated";
GRANT ALL ON TABLE "public"."punto_categoria" TO "service_role";



GRANT MAINTAIN ON TABLE "public"."punto_qr" TO "anon";
GRANT MAINTAIN ON TABLE "public"."punto_qr" TO "authenticated";
GRANT ALL ON TABLE "public"."punto_qr" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."punto_reciclaje" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."punto_reciclaje" TO "authenticated";
GRANT ALL ON TABLE "public"."punto_reciclaje" TO "service_role";



GRANT ALL ON SEQUENCE "public"."punto_reciclaje_punto_reciclaje_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."punto_reciclaje_punto_reciclaje_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."punto_reciclaje_punto_reciclaje_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."reciclaje" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."reciclaje" TO "authenticated";
GRANT ALL ON TABLE "public"."reciclaje" TO "service_role";



GRANT ALL ON SEQUENCE "public"."reciclaje_reciclaje_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."reciclaje_reciclaje_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."reciclaje_reciclaje_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."refresh_token" TO "service_role";



GRANT ALL ON SEQUENCE "public"."refresh_token_refresh_token_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."refresh_token_refresh_token_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."refresh_token_refresh_token_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."regla_puntuacion" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."regla_puntuacion" TO "authenticated";
GRANT ALL ON TABLE "public"."regla_puntuacion" TO "service_role";



GRANT ALL ON SEQUENCE "public"."regla_puntuacion_regla_puntuacion_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."regla_puntuacion_regla_puntuacion_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."regla_puntuacion_regla_puntuacion_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."reporte_punto" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."reporte_punto" TO "authenticated";
GRANT ALL ON TABLE "public"."reporte_punto" TO "service_role";



GRANT ALL ON SEQUENCE "public"."reporte_punto_reporte_punto_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."reporte_punto_reporte_punto_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."reporte_punto_reporte_punto_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."rol" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."rol" TO "authenticated";
GRANT ALL ON TABLE "public"."rol" TO "service_role";



GRANT ALL ON SEQUENCE "public"."rol_rol_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."rol_rol_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."rol_rol_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."saldo_usuario" TO "service_role";
GRANT SELECT ON TABLE "public"."saldo_usuario" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."servicio_tercero" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."servicio_tercero" TO "authenticated";
GRANT ALL ON TABLE "public"."servicio_tercero" TO "service_role";



GRANT ALL ON SEQUENCE "public"."servicio_tercero_servicio_tercero_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."servicio_tercero_servicio_tercero_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."servicio_tercero_servicio_tercero_id_seq" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."sugerencia_punto" TO "anon";
GRANT SELECT,MAINTAIN ON TABLE "public"."sugerencia_punto" TO "authenticated";
GRANT ALL ON TABLE "public"."sugerencia_punto" TO "service_role";



GRANT ALL ON SEQUENCE "public"."sugerencia_punto_sugerencia_punto_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."sugerencia_punto_sugerencia_punto_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."sugerencia_punto_sugerencia_punto_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."ticket_mantenimiento" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."ticket_mantenimiento" TO "authenticated";
GRANT ALL ON TABLE "public"."ticket_mantenimiento" TO "service_role";



GRANT ALL ON SEQUENCE "public"."ticket_mantenimiento_ticket_mantenimiento_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."ticket_mantenimiento_ticket_mantenimiento_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."ticket_mantenimiento_ticket_mantenimiento_id_seq" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."usuario" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."usuario" TO "authenticated";
GRANT ALL ON TABLE "public"."usuario" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."usuario_rol" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."usuario_rol" TO "authenticated";
GRANT ALL ON TABLE "public"."usuario_rol" TO "service_role";



GRANT ALL ON SEQUENCE "public"."usuario_usuario_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."usuario_usuario_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."usuario_usuario_id_seq" TO "service_role";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";







