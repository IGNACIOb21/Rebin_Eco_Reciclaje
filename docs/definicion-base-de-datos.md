# Definición de la base de datos — Rebin

Resumen de la base **Proyecto_Eco_reciclaje** (Supabase/PostgreSQL, `shkdlkbhpkbrfxemctdj`, us-east-1), que comparten la app móvil y la API web. El detalle completo (diccionario de datos, enums, RLS, funciones, Storage y migraciones) está en **«Modelo de datos y documentacion de la base de datos.docx»**.

> La versión anterior de este archivo describía el esquema de la versión anterior de Rebin (`materiales`, `puntos_reciclaje` con `uuid`, base `telgqotqvjzobuucahca`). Ese esquema **no** es el de este proyecto.

## Dónde vive el esquema

| Lugar | Qué contiene |
|---|---|
| `backend/eco_reciclaje/esquema_base.sql` | Volcado del esquema `public` de la nube (sin datos) |
| `backend/eco_reciclaje/00_*.sql` … `15_*.sql` | SQL oficial aplicado en la nube |
| `backend/eco_reciclaje/17_*.sql` … `27_*.sql` | Rama `integracion/eco-johan`: **pendiente de aplicar** a la base compartida |
| `backend/eco_reciclaje/pruebas/` | Pruebas SQL que terminan en `ROLLBACK` |
| `Backend_API-web_Eco-reciclaje/db/migrations/` | Migraciones de la API web (`0001`–`0016`): solo agregan lo que falta |

## Convenciones

- Tablas en singular y en español (`usuario`, `punto_reciclaje`, `movimiento_punto`), PK `<tabla>_id` entera.
- Coordenadas `numeric(9,6)` sin PostGIS; distancia con haversine.
- Fechas `timestamptz`; cortes diarios en `America/Santiago`.
- El saldo no se guarda: es la suma de `movimiento_punto` (vista `saldo_usuario`).
- Los scripts son idempotentes y solo agregan (columnas, tablas, índices).

## Tablas por dominio

| Dominio | Tablas |
|---|---|
| Usuarios y acceso | `usuario`, `rol`, `usuario_rol`, `configuracion_usuario`, `codigo_verificacion`, `refresh_token`, `token_recuperacion` (API), `auditoria` |
| Puntos de reciclaje | `entidad_administradora`, `punto_reciclaje`, `punto_qr`, `categoria_residuo`, `punto_categoria`, `sugerencia_punto` |
| Reportes y moderación | `reporte_punto`, `ticket_mantenimiento`, `calificacion_punto`, `alerta_calificacion` (19) |
| Reciclaje y puntos | `reciclaje`, `regla_puntuacion`, `movimiento_punto`, `distribucion_punto`, `nivel` |
| Gamificación | `logro`, `logro_usuario`, `mision`, `mision_reclamo` (23), `config_gamificacion` (24), `elemento_personalizado`, `elemento_usuario` |
| Beneficios | `canjeo_beneficio`, `canjeo` |
| Comunidad | `comunidad`, `miembro_comunidad`, `meta_comunidad`, `beneficio_comunidad`, `meta_comuna`, `foro`, `publicacion_foro`, `comentario_foro` |
| Eventos, notificaciones y servicios | `evento_reciclaje`, `evento_usuario`, `notificacion`, `servicio_tercero` |

40 tablas de negocio en `main`, 43 con los scripts 17–27 y 44 con `token_recuperacion` de la API.

## Acceso

- **App móvil:** clave publicable + JWT de Supabase. Lee bajo RLS (`app_lectura_publica`, `app_lectura_propia`) y escribe solo con funciones `app_*` (`security definer`). Ver [`rls-perfil.md`](rls-perfil.md).
- **API web:** conexión de servidor (`DATABASE_URL`). Comprueba el rol `administrador` en cada petición y deja registro en `auditoria`. No usa las funciones `api_*` porque dependen de `auth.uid()`.
