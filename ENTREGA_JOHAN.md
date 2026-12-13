# Entrega de Johan — app y SQL

Esta rama reúne los cambios de Johan que complementan la API web
(`integracion-backend-johan`) y el panel (`integracion/frontend-johan`).
**No está integrada a `main` ni aplicada a la base compartida.** Joaquín
puede revisar y combinarla cuando integre las tarjetas del equipo.

## Contenido

- `backend/eco_reciclaje/17_*.sql`–`27_*.sql`: vigencia de beneficios,
  alertas de mantenimiento, moderación, notificación de sugerencias,
  misiones, metas comunales, aforo y RPC de eventos. El detalle y el
  orden de aplicación están en `backend/eco_reciclaje/README.md`.
- `app/lib/screens/eventos_screen.dart` y sus modelos/repositorios:
  listado de eventos próximos con cupos e inscripción desde Comunidad.
  Sin configuración Supabase usa un repositorio mock.
- `app/README.md`: alcance del flujo de eventos y dependencias de SQL.

## Antes de integrar

1. Revisar los SQL sobre el esquema oficial y coordinar su aplicación.
   `20_notificacion_sugerencia.sql` y `22_tipo_recompensa_mision.sql`
   agregan valores de enum: seguir sus instrucciones antes de ejecutar
   las funciones que los usan. **No ejecutar estos archivos automáticamente
   al fusionar la rama.**
2. Para eventos en la app se requieren `21_eventos_cupos.sql`,
   `25_eventos_aforo.sql` y `27_eventos_app.sql`, en ese orden.
   Inscribirse reserva un cupo; los puntos extra requieren validación de
   asistencia y no se otorgan al inscribirse.
3. Los archivos de eventos pasan `dart analyze`; no se compiló la APK en
   este equipo porque Flutter en Windows exige enlaces simbólicos de
   plugins y el Modo desarrollador está desactivado. No se probó contra
   Supabase real.

Los permisos por entidad F2-05, la API de archivos F2-07 y los canjes desde
la app F3-07 corresponden al trabajo de Joaquín; esta rama no los sustituye.
