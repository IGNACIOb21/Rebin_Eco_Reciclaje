# Documentación de Rebin

Documentación del sistema Rebin: **app móvil** (este repositorio, `app/`), **API web** (`Backend_API-web_Eco-reciclaje`) y **panel de administración** (`Frontend_API-web_Eco-reciclaje`), sobre la base compartida Proyecto_Eco_reciclaje.

Actualizada el 15 de diciembre de 2026. Describe `main` más la rama `integracion/eco-johan` (SQL 17–27 y eventos en la app), que es la versión que usan la API y el panel.

## Documentos

| N.º | Documento | Contenido |
|---|---|---|
| 1 | Descripcion general, objetivos y alcance.docx | Problema, solución, funcionalidades de la app y del panel, objetivos, usuarios y alcance |
| 2 | Requisitos funcionales y no funcionales.docx | Requisitos de la app, la API y el panel, con estado y trazabilidad |
| 3 | Arquitectura del sistema y diagramas.docx | Componentes, capas, flujos, despliegue y decisiones |
| 4 | Modelo de datos y documentacion de la base de datos.docx | Diccionario de datos, enums, RLS, funciones, Storage y migraciones |
| 5 | Seguridad, autenticacion y control de acceso.docx | Supabase Auth y RLS; login, roles, límites y auditoría de la API |
| 6 | Tecnologias utilizadas y procedimiento de instalacion.docx | Tecnologías e instalación de las tres piezas |
| 7 | Diseño, entrenamiento del Machine Learning.docx | Modelo de clasificación de imágenes (TFLite) |

## Notas técnicas

- [`definicion-base-de-datos.md`](definicion-base-de-datos.md): resumen del esquema.
- [`rls-perfil.md`](rls-perfil.md): políticas RLS y acceso de la app.
- [`importacion-osm.md`](importacion-osm.md): origen de los puntos (OpenStreetMap) y su licencia.

## Seguimiento

`Seguimiento de los estudiantes en práctica/` guarda los informes de avance tal como se entregaron; no se modifican.
