# Base de datos: Proyecto_Eco_reciclaje

Proyecto Supabase `shkdlkbhpkbrfxemctdj` (us-east-1). Su esquema de 31 tablas en singular (`usuario`, `punto_reciclaje`, `reciclaje`, `comunidad`…) ya existía. Estos archivos lo conectan con la APK sin cambiar sus tablas originales: solo agregan columnas, funciones, permisos y datos base.

## Orden de aplicación

Todos son idempotentes (se pueden volver a correr). 00..09 ya están aplicados en la nube. El detalle del esquema está en [`esquema.md`](esquema.md).

| Archivo | Qué hace |
|---|---|
| `00_tipos.sql` | Valores nuevos de `tipo_movimiento_enum` (reporte, calificación, devolución de canje). Va solo porque un valor nuevo de enum no se puede usar en la misma transacción. |
| `01_conexion_app.sql` | `usuario.auth_id` ligado a Supabase Auth, trigger que crea la fila de `usuario` al abrir sesión (también anónima), columnas de apoyo, tabla `servicio_tercero` y políticas RLS de lectura. |
| `02_funciones_app.sql` | Funciones `app_*` que llama la APK: perfil y puntos, mapa (`app_puntos_cercanos`), escaneo (`app_registrar_reciclaje`, máx. 5 artículos por registro y 30 por día), reportes, calificaciones, beneficios y canjes, comunidades y servicios. |
| `03_storage.sql` | Buckets `reportes` (privado), `avatares`, `comunidades`, `elementos` y `descargas` (públicos) con sus políticas. |
| `04_seed.sql` | Roles, 11 categorías con su código, reglas de puntuación, entidades y 46 puntos de reciclaje de OpenStreetMap. |
| `05_inicio.sql` | `app_resumen_hoy`: meta del día (3 objetos) y racha, para la cabecera del mapa. |
| `06_logros.sql` | Insignias sobre `logro` y `logro_usuario` (columnas `codigo`, `metrica`, `puntos_recompensa`). |
| `07_comunidad_comuna.sql` | Pestañas Hoy, Actividad y Ranking de Comunidad (`usuario.comuna`, `usuario.oculto_ranking`). |
| `08_seed_beneficios_servicios.sql` | Datos de ejemplo: 6 beneficios y 6 servicios de recolectores (ficticios). |
| `09_seguridad.sql` | Quita `_racha` a `authenticated`, bloquea el beneficio al canjear y al usuario al calificar, y revoca la escritura directa en tablas. |
| `10_restricciones_indices.sql` | Fase 1 (F1-02/F1-03): CHECK de rangos (lat/lng, puntos, colores `#RRGGBB`, fechas), un solo dueño por movimiento, correo único sin importar mayúsculas, un logro por usuario e índices en claves foráneas y filtros del panel. |
| `11_auditoria_login.sql` | Fase 1 (F1-04): tabla `auditoria`, `registrar_auditoria()`, `usuario.intentos_fallidos` / `bloqueado_hasta` y cierre de las tablas internas de la API web. |
| `12_tablas_panel.sql` | Fase 1 (F1-05): `nivel`, `sugerencia_punto`, `punto_qr` (QR y secreto rotable), `mision`, `meta_comuna`, validación de depósitos, moderación de comentarios, horario y contacto del punto. |
| `13_funciones_panel.sql` | Fase 1 (F1-06): vista `saldo_usuario`, `saldo_de()` y funciones del panel (`api_revisar_reciclaje`, `api_validar_canje`, `api_cancelar_canje`, `api_repartir_puntos_comunidad`, `api_rotar_qr`). |
| `14_seed_catalogos.sql` | Fase 1 (F1-07): roles, iconos de categorías, niveles y elementos de avatar por defecto. |
| `15_puntos_cercanos.sql` | Deja en el repositorio la versión de `app_puntos_cercanos` que ya estaba en la nube: el mapa nunca muestra puntos fuera de servicio. |
| `17_beneficios_vigencia.sql` | F3-09: URL de imagen y fechas opcionales de beneficios, restricciones de formato/rango, catálogo de la app limitado a beneficios vigentes y bloqueo de nuevos canjes fuera de fecha. Preparado en la rama de Johan; pendiente de aplicar al entorno compartido. |
| `18_alertas_mantenimiento.sql` | F3-10: administrador asignado, fecha de asignación y estado previo del punto; índice único por reporte e índice para la bandeja. Preparado en la rama de Johan, no aplicado al entorno compartido. |
| `19_moderacion_calificaciones.sql` | F3-11: tabla de alertas únicas por usuario/comentario y `id` en `app_opiniones_punto`; las opiniones ocultas tampoco contribuyen al conteo de etiquetas. Pendiente de aplicar. |
| `20_notificacion_sugerencia.sql` | F4-07: agrega `sugerencia_punto` al tipo de notificación para avisar al usuario al aprobar o rechazar. Ejecutar fuera de transacción; pendiente de aplicar. |
| `21_eventos_cupos.sql` | F3-16: añade lugar y cupos opcionales a `evento_reciclaje` sin alterar eventos anteriores. Pendiente de aplicar. |
| `22_tipo_recompensa_mision.sql` | F3-13: añade `recompensa_mision` al enum de movimientos. Ejecutar y confirmar por separado antes de 23; pendiente de aplicar. |
| `23_misiones_app.sql` | F3-13: reemplaza la lista vacía de misiones de la app, añade progreso semanal y reclamo único con pago transaccional. Pendiente de aplicar. |
| `24_config_gamificacion.sql` | F3-13: instala los ajustes globales de máximo visible (1–50) y bonus habilitado, y los aplica a lista y reclamo de la app; requiere 22 y 23. Pendiente de aplicar. |
| `25_eventos_aforo.sql` | F3-16: serializa las inscripciones concurrentes por evento y evita reducir cupos bajo inscritos. Requiere 21; pendiente de aplicar. |
| `26_meta_comuna_app.sql` | F3-13/F4-12: conecta `meta_comuna` con `app_comunidad_hoy` y cuenta solo artículos aprobados del mes local de Chile. Requiere 07 y 12; pendiente de aplicar. |
| `27_eventos_app.sql` | F3-16: RPC de eventos próximos e inscripción propia, con cupos y bloqueo concurrente. Requiere 21 y 25; pendiente de aplicar. No entrega puntos por inscripción. |

`pruebas/prueba_alertas_mantenimiento.sql` comprueba columnas e índice F3-10,
termina en `ROLLBACK` y no crea reportes ni modifica tickets existentes.
`pruebas/prueba_moderacion_calificaciones.sql` comprueba el id de opiniones
visibles y que un comentario oculto desaparezca de la app; termina en `ROLLBACK`.
`pruebas/prueba_notificacion_sugerencia.sql` comprueba que el nuevo tipo se
pueda insertar en `notificacion` y termina en `ROLLBACK`.
`pruebas/prueba_eventos_cupos.sql` comprueba columnas y restricción del
aforo; termina en `ROLLBACK`.
`pruebas/prueba_misiones_app.sql` comprueba funciones, permisos y clave
semanal; termina en `ROLLBACK`. La prueba de flujo y concurrencia se ejecuta
además con PostgreSQL temporal desde el backend API.
`pruebas/prueba_config_gamificacion.sql` revisa los valores tipados y
que `authenticated` no lea directamente la tabla; termina en `ROLLBACK`.
`pruebas/prueba_eventos_aforo.sql` revisa que existan ambos triggers; termina
en `ROLLBACK`. La concurrencia se prueba además con PostgreSQL temporal
desde la API backend.
`pruebas/prueba_meta_comuna_app.sql` comprueba la función y sus permisos;
termina en `ROLLBACK`. El cálculo y el mes local se prueban además en
PostgreSQL temporal desde la API backend.
`pruebas/prueba_eventos_app.sql` comprueba RPC y permisos; termina en
`ROLLBACK`. La lista, identidad, aforo y concurrencia se prueban en
PostgreSQL temporal desde la API backend.

**Misiones de la app:** `23_misiones_app.sql` reemplaza el stub vacío de
`app_misiones_semana()` y crea `app_reclamar_mision(integer)`. Usa semanas
de lunes a lunes en `America/Santiago`, pagos únicos por usuario, misión y
semana, y `puntos + bonus` como recompensa. Un escaneo se cuenta como
`reciclaje` aprobado sin punto; un depósito como reciclaje aprobado con punto.
Esa distinción deberá verificarse contra el SQL definitivo de registro de
escaneos y depósitos de F2 antes de aplicar en el entorno compartido.

Para aplicarlos con la CLI (sesión iniciada con `supabase login`), usando rutas absolutas:

```
supabase db query --linked --project-ref shkdlkbhpkbrfxemctdj -f <ruta absoluta>\01_conexion_app.sql
```

`pruebas/` tiene pruebas de humo que crean un usuario de prueba y terminan con `ROLLBACK` (no dejan datos).

`pruebas/prueba_fase1.sql` prueba 10..14: duplicados y valores fuera de rango, camino feliz, saldo insuficiente, doble envío, permisos y auditoría.

`pruebas/prueba_beneficios_vigencia.sql` prueba el SQL 17 y termina en `ROLLBACK`:
catálogo vigente, fecha real de vencimiento, bloqueo de canjes futuros/vencidos,
entrega de canjes ya emitidos y rechazo de fechas/URLs inválidas. Las fechas
son `timestamptz`; `null` representa un límite abierto. La imagen se almacena
como URL HTTP/HTTPS; la subida de archivos y su visualización en el cliente
se integran aparte. La firma de `app_beneficios()` conserva sus columnas.

## Datos de demostración y reinicio de una base de desarrollo

`datos_demo/datos_demo.sql` carga 6 usuarios, 30 puntos, reciclajes (algunos en revisión), canjes, reportes, calificaciones y 2 comunidades. **No se corre en la nube compartida** (tiene usuarios reales): es para una base local o de desarrollo. Volver a correrlo borra la demo anterior y la crea de nuevo.

### Crear la base desde cero (F1-01)

`esquema_base.sql` es el volcado del esquema `public` de la nube (estructura, sin datos). `crear_base.ps1` lo corre junto con los SQL numerados presentes, los datos demo y las pruebas, con un solo comando. Necesita Docker Desktop abierto:

```powershell
supabase start                                   # en una carpeta con supabase/config.toml (puede ser otra)
.\crear_base.ps1 -Demo                           # desde esta carpeta
```

Para reiniciar la base de desarrollo: `supabase db reset` (la deja vacía) y volver a correr `.\crear_base.ps1 -Demo`. El script se niega a correr contra la nube.

Para regenerar `esquema_base.sql` después de cambiar la nube (solo lee):

```
supabase db dump --linked --project-ref shkdlkbhpkbrfxemctdj -s public -f esquema_base.sql
```

(y volver a poner el comentario de cabecera).

## Administrador del panel

Hay un solo rol de panel: `administrador`. No se crea por SQL porque es una cuenta de Supabase Auth y la contraseña no puede quedar en el repositorio:

1. Crear la cuenta con correo y contraseña (Supabase → *Authentication → Users → Add user*, o registrarse desde la APK). El trigger crea su fila en `usuario`.
2. Asignarle el rol:

   ```sql
   insert into usuario_rol (usuario_id, rol_id)
   select u.usuario_id, r.rol_id from usuario u, rol r
    where u.correo_electronico = '<correo>' and r.nombre = 'administrador'
   on conflict do nothing;
   ```

## Reglas

- La APK solo **lee** catálogos y lo propio (RLS) y **escribe** por funciones `app_*` (`security definer`, validan `auth.uid()`).
- La APK usa la **publishable key**. La secret key (service role) nunca va en la app ni en el repositorio.
- Las cuentas anónimas no pueden canjear beneficios: primero se registra un correo desde Perfil.

## Auth (configurado con `supabase config push` desde esta carpeta)

`supabase/config.toml` deja activado: inicio de sesión anónimo, código de 8 dígitos que vence en 15 min, contraseña de 8+ caracteres con mayúscula, minúscula, número y símbolo.

**Registro con correo (SMTP propio):** en el plan gratuito Supabase no deja cambiar la plantilla sin un SMTP propio; sin ella, el correo de "cambiar email" trae un enlace en vez del código de 8 dígitos que pide la app. `supabase/config.toml` ya trae la plantilla (`supabase/templates/codigo_verificacion.html`) y el SMTP de Resend (misma cuenta que Rebin); los secretos se leen de variables de entorno. Pasos:

1. En Resend → *Domains*, tener un dominio con estado *Verified* (sin dominio, Resend solo entrega al correo dueño de la cuenta).
2. En Resend → *API Keys* crear una key propia de este proyecto con permiso *Sending access*.
3. Copiar `.env.example` como `.env` en esta carpeta y completarlo (`.env` no se versiona).
4. Desde esta carpeta, en PowerShell, cargar el `.env` y subir la configuración:

   ```powershell
   Get-Content .env | Where-Object { $_ -match '^\s*[^#].*=' } | ForEach-Object { $k, $v = $_ -split '=', 2; Set-Item "env:$($k.Trim())" $v.Trim() }
   supabase config push --project-ref shkdlkbhpkbrfxemctdj
   ```

5. Comprobar en *Authentication → Emails* que el SMTP quedó activo y probar el registro desde Perfil en la APK.

## Lo que no existe en este esquema (oculto en la app)

Sorpresa diaria y congeladores de racha. Desde 12_tablas_panel ya existen las tablas para sugerir puntos (`sugerencia_punto`), misiones (`mision`) y el QR de cada punto (`punto_qr`), pero la app todavía no las usa: siguen ocultas hasta que se agreguen sus funciones `app_*`.
