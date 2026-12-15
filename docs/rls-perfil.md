# Seguridad a nivel de fila (RLS) — Rebin

Cómo lee y escribe la app móvil en la base **Proyecto_Eco_reciclaje**. El detalle completo está en **«Seguridad, autenticacion y control de acceso.docx»** y **«Modelo de datos y documentacion de la base de datos.docx»**.

> La versión anterior de este archivo trataba de las políticas de otra base (`usuarios`, `movimientos_puntos`, error `42501`). Ya no aplica: las políticas actuales están en `backend/eco_reciclaje/01_conexion_app.sql`, `09_seguridad.sql` y `esquema_base.sql`.

## Modelo

- RLS activo en **todas** las tablas del esquema `public`.
- No hay políticas de escritura y `09_seguridad.sql` revoca `INSERT`, `UPDATE` y `DELETE` para `anon` y `authenticated`: la app escribe **solo** con funciones `app_*` (`security definer`, `search_path` fijo).
- `app_usuario_id()` traduce `auth.uid()` (uuid del JWT de Supabase) al `usuario_id` entero mediante `usuario.auth_id`.

## Políticas

| Política | Regla | Tablas |
|---|---|---|
| `app_lectura_publica` (17) | `select` para `anon` y `authenticated`, `using (true)` | `beneficio_comunidad`, `canjeo_beneficio`, `categoria_residuo`, `comunidad`, `elemento_personalizado`, `entidad_administradora`, `evento_reciclaje`, `foro`, `logro`, `meta_comuna`, `meta_comunidad`, `mision`, `nivel`, `punto_categoria`, `punto_reciclaje`, `regla_puntuacion`, `rol` |
| `app_lectura_propia` (15) | `select` para `authenticated`, `using (usuario_id = app_usuario_id())` | `calificacion_punto`, `canjeo`, `configuracion_usuario`, `distribucion_punto`, `elemento_usuario`, `evento_usuario`, `logro_usuario`, `miembro_comunidad`, `movimiento_punto`, `notificacion`, `reciclaje`, `reporte_punto`, `sugerencia_punto`, `usuario`, `usuario_rol` |
| Sin política | Nadie las lee directo desde la app | `publicacion_foro`, `comentario_foro`, `servicio_tercero`, `ticket_mantenimiento`, `punto_qr`, `alerta_calificacion`, `mision_reclamo`, `config_gamificacion`, `codigo_verificacion`, `refresh_token`, `token_recuperacion`, `auditoria` |

Los datos de otros usuarios (ranking, actividad, miembros, opiniones) se exponen agregados o con alias a través de funciones `app_*`, nunca como filas completas.

## Qué hace el Perfil de la app

`app/lib/repositories/usuario_repository_supabase.dart` (sesión anónima o con correo, ambas con rol `authenticated`):

- Lee el perfil, el saldo y los últimos movimientos con `app_mi_perfil` (el saldo nunca se muestra negativo).
- Guarda el alias con `app_guardar_alias`. Ocultarse del ranking usa `app_ocultar_ranking` (repositorio de comunidad).
- Otros repositorios leen lo propio (reportes, canjes, postulaciones) con `app_mis_reportes`, `app_mis_canjes` y `app_mis_postulaciones`.

## Panel de administración

El panel **no** usa RLS ni la clave de Supabase: entra por la API web, que se conecta con un rol de servidor y exige el rol `administrador` en cada petición. Las tablas internas de la API (`refresh_token`, `codigo_verificacion`, `token_recuperacion`, `auditoria`) quedan cerradas a `anon` y `authenticated`.
