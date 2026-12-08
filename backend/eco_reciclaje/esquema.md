# Esquema de Proyecto_Eco_reciclaje (decisiones de la Fase 1)

Base compartida por la APK (Supabase SDK bajo RLS) y el panel de administración (API web).
Resumen de las decisiones de 10..14; el detalle está en cada archivo SQL.

## Decisiones (F1-02)

| Tema | Decisión |
|---|---|
| Ubicación | **Sin PostGIS.** `punto_reciclaje` y `sugerencia_punto` guardan `coordenada_latitud` y `coordenada_longitud` como `numeric`, con CHECK de rango (−90..90 y −180..180). La búsqueda por cercanía (`app_puntos_cercanos`) calcula la distancia en SQL. |
| Colores | `codigo_color` y `codigo_color_fondo` son `char(7)` con CHECK `^#[0-9A-Fa-f]{6}$`. |
| Entidad del punto | `punto_reciclaje.entidad_administradora_id` es obligatoria. Los puntos importados de OpenStreetMap usan la entidad "OpenStreetMap (por confirmar)". |
| Movimientos | Cada fila de `movimiento_punto` tiene exactamente un dueño: usuario **o** comunidad (`num_nonnulls(...) = 1`), y la cantidad nunca es 0. |
| Saldo | Es la suma de `movimiento_punto`. La vista `saldo_usuario` (respeta RLS) y `saldo_de(usuario)` (interna) lo calculan; no hay columna de saldo que se pueda desincronizar. |
| Fechas | `timestamptz` con `default now()`. Las vigencias de `regla_puntuacion` y `meta_comunidad.fecha_limite` son `date` a propósito. |
| Alias | `usuario.nombre_usuario` **no** es único: es un alias visible y ya hay repetidos. El correo sí es único sin importar mayúsculas (`usuario_correo_unico`). |

## Restricciones e índices (F1-03)

- UNIQUE: correo (minúsculas), `auth_id`, `rol.nombre`, `(usuario, rol)`, `(comunidad, usuario)`, `(punto, categoría)`, una calificación por usuario y punto, un logro por usuario, un elemento por usuario, un QR por punto.
- CHECK: puntos y cantidades no negativos, calificación 1–5, lat/lng en rango, fechas fin ≥ inicio, estados de texto con valores cerrados.
- Índices en todas las claves foráneas y en los filtros del panel (estado + fecha en canjes, reportes, depósitos en revisión, comentarios por moderar).

## Seguridad y auditoría (F1-04)

- `auditoria(usuario_id, accion, tabla, registro_id, antes, despues, ip, fecha)`. La escribe `registrar_auditoria()` desde las funciones `api_*`; no se puede leer ni escribir por la API pública.
- Login de la API web: `refresh_token` (rotación por familia), `codigo_verificacion`, y en `usuario` las columnas `intentos_fallidos` y `bloqueado_hasta` para el bloqueo temporal. Todas cerradas a `anon` y `authenticated`.
- Un solo rol de panel: `administrador` (`api_exigir_administrador()`).
- La app escribe solo por funciones `security definer`. Las tablas nuevas no dan escritura directa (también por defecto, desde 11).

## Tablas del panel (F1-05)

| Tabla / columnas | Para qué |
|---|---|
| `nivel(nombre, puntos_minimos)` | Niveles; `app_niveles()` los lee. |
| `reciclaje.estado_validacion` (`aprobado` / `en_revision` / `rechazado`), `motivo_rechazo`, `revisado_por`, `revisado_en` | Cola de depósitos dudosos. |
| `sugerencia_punto` (`pendiente` / `aprobada` / `rechazada`) | Puntos propuestos por usuarios. |
| `punto_reciclaje.horario`, `contacto`, `actualizado_en` | Ficha del punto. |
| `punto_qr(codigo, secreto)` | QR único por punto con secreto rotable (tabla aparte: el punto es público, el secreto no). |
| `calificacion_punto.estado_moderacion` (`pendiente` / `mantenido` / `oculto`) | Moderación de comentarios; los ocultos no salen en la app. |
| `canjeo.validado_por`, `motivo_cancelacion` | Validar y cancelar canjes. |
| `mision`, `meta_comuna(comuna, mes, objetivo)` | Misiones y metas mensuales por comuna. |
| `servicio_tercero` | Ya existía (01). |

## Reglas de negocio (F1-06)

| Función | Quién | Qué hace |
|---|---|---|
| `app_registrar_reciclaje` | app | Registra un depósito y da puntos (tope diario, bloqueo por usuario). |
| `app_generar_canje` | app | Canjea si hay saldo y stock (bloquea usuario y beneficio). |
| `api_revisar_reciclaje(id, aprobar, motivo)` | panel | Aprueba o rechaza un depósito en revisión; al rechazar descuenta sus puntos. |
| `api_validar_canje(codigo)` | panel | Marca el canje como entregado. |
| `api_cancelar_canje(id, motivo)` | panel | Cancela y devuelve los puntos (`devolucion_canje`). |
| `api_repartir_puntos_comunidad(comunidad, puntos)` | panel | Reparte saldo de la comunidad en partes iguales entre sus miembros. |
| `api_rotar_qr(punto)` | panel | Cambia el secreto del QR. |

Todas las `api_*` exigen administrador, bloquean las filas que cambian y dejan registro en `auditoria`.
