# Crea la base de Eco Reciclaje desde cero (Trello F1-01). Un solo comando:
#
#   supabase start                 # en cualquier carpeta con supabase/config.toml
#   .\crear_base.ps1 -Demo         # esquema + SQL numerados + datos demo + pruebas
#
# Corre con el psql que trae el contenedor de Supabase local (no hace falta instalar
# PostgreSQL). Con -DbUrl apunta a otra base vacía de desarrollo (el contenedor se usa
# solo como cliente psql).
# Orden: esquema_base.sql -> SQL numerados (idempotentes: agregan lo que vive fuera de public y
# los datos base) -> datos_demo (con -Demo) -> pruebas (terminan en ROLLBACK).
# Se niega a correr contra la nube compartida.
param(
  [string]$DbUrl = "postgresql://postgres:postgres@127.0.0.1:5432/postgres",
  [string]$Contenedor = "",
  [switch]$Demo
)
$ErrorActionPreference = "Stop"
if ($DbUrl -match "shkdlkbhpkbrfxemctdj") {
  throw "Este script es para una base nueva. No se corre contra Proyecto_Eco_reciclaje (la nube)."
}
if (-not $Contenedor) {
  $Contenedor = docker ps --format "{{.Names}}" | Where-Object { $_ -like "supabase_db_*" } | Select-Object -First 1
}
if (-not $Contenedor) { throw "No hay Supabase local corriendo. Ejecuta 'supabase start' primero." }

$aqui = $PSScriptRoot
$archivos = @("esquema_base.sql")
$archivos += Get-ChildItem $aqui -Filter "*.sql" | Where-Object { $_.Name -match '^\d\d_' } | Sort-Object Name | ForEach-Object { $_.Name }
if ($Demo) { $archivos += "datos_demo/datos_demo.sql" }
$archivos += "pruebas/prueba_seguridad.sql", "pruebas/prueba_fase1.sql"
$archivos += "pruebas/prueba_beneficios_vigencia.sql"
$archivos += "pruebas/prueba_alertas_mantenimiento.sql"
$archivos += "pruebas/prueba_moderacion_calificaciones.sql"
$archivos += "pruebas/prueba_notificacion_sugerencia.sql"
$archivos += "pruebas/prueba_eventos_cupos.sql"
$archivos += "pruebas/prueba_misiones_app.sql"
$archivos += "pruebas/prueba_config_gamificacion.sql"
$archivos += "pruebas/prueba_eventos_aforo.sql"
$archivos += "pruebas/prueba_meta_comuna_app.sql"
$archivos += "pruebas/prueba_eventos_app.sql"

# Copia los SQL al contenedor (así psql los lee en UTF-8, sin pasar por la consola).
docker exec $Contenedor rm -rf /tmp/eco_reciclaje | Out-Null
docker cp "$aqui" "${Contenedor}:/tmp/eco_reciclaje" | Out-Null

foreach ($a in $archivos) {
  Write-Host "== $a"
  $ErrorActionPreference = "Continue"
  $salida = docker exec $Contenedor psql $DbUrl -v ON_ERROR_STOP=1 -q -X -f "/tmp/eco_reciclaje/$a" 2>&1 | Out-String
  $codigo = $LASTEXITCODE
  $ErrorActionPreference = "Stop"
  if ($codigo -ne 0) {
    Write-Host $salida
    throw "Falló $a"
  }
}
docker exec $Contenedor rm -rf /tmp/eco_reciclaje | Out-Null
Write-Host "Base creada y probada."
