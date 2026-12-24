# Comprueba que los datos SOBREVIVEN a reinicios (el volumen de Docker guarda PostgreSQL).
# Uso (desde la carpeta backend):  .\scripts\probar-reinicio.ps1 [-BaseUrl http://localhost:8081]
# Usa un circuito fijo ("persistencia") con UUID fijos, asi que se puede repetir.
param([string]$BaseUrl = "http://localhost:8081")
$ErrorActionPreference = "Stop"
$track = "persistencia"
$ids = @("11111111-1111-4111-8111-111111111111", "22222222-2222-4222-8222-222222222222")

function Post($id, $pilot, $ms) {
    $body = @{ id = $id; pilot_id = $pilot; track_id = $track; lap_ms = $ms } | ConvertTo-Json -Compress
    Invoke-RestMethod -Method Post -Uri "$BaseUrl/laps" -ContentType "application/json" -Body $body | Out-Null
}
function Tabla { (Invoke-RestMethod "$BaseUrl/leaderboard?track_id=$track").entries | ForEach-Object { "$($_.rank). $($_.pilot_id) $($_.best_lap_ms) ms ($($_.points) pts)" } }
function Esperar-Api {
    for ($i = 0; $i -lt 40; $i++) { try { Invoke-RestMethod "$BaseUrl/health" | Out-Null; return } catch { Start-Sleep -Seconds 1 } }
    throw "La API no volvio a responder"
}

Post $ids[0] "luna" 52000   # 200/201 segun sea la primera vez o no
Post $ids[1] "pino" 53000
$antes = (Tabla) -join "`n"
Write-Host "ANTES:`n$antes"

Write-Host "`n--- docker compose restart (reinicia los contenedores) ---"
docker compose restart | Out-Null; Esperar-Api
$t1 = (Tabla) -join "`n"
Write-Host "DESPUES de restart:`n$t1"

Write-Host "`n--- docker compose down + up (borra los contenedores, conserva el volumen) ---"
docker compose down | Out-Null; docker compose up -d | Out-Null; Esperar-Api
$t2 = (Tabla) -join "`n"
Write-Host "DESPUES de down/up:`n$t2"

if ($antes -eq $t1 -and $antes -eq $t2 -and $antes) { Write-Host "`nTODO BIEN: los datos sobrevivieron." -ForegroundColor Green; exit 0 }
Write-Host "`nFALLO: la tabla cambio." -ForegroundColor Red; exit 1
