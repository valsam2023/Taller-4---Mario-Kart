# Demostración de la API (parte del servidor del guion de la demo). Uso:  .\scripts\demo-api.ps1 [-Api http://localhost:8081]
param([string]$Api = "http://localhost:8081")
function Mostrar($r) { "{0} {1}" -f [int]$r.StatusCode, ($r.Content) }
"1) salud:"; (Invoke-WebRequest "$Api/health").Content
$id = [guid]::NewGuid().ToString()
$vuelta = @{ id=$id; pilot_id="estrella"; track_id="cumbre_aurora"; lap_ms=61234; recorded_at=(Get-Date).ToUniversalTime().ToString("o") } | ConvertTo-Json
"2) vuelta nueva (espero 201):";            Mostrar (Invoke-WebRequest -Method Post "$Api/laps" -ContentType "application/json" -Body $vuelta)
"3) MISMO UUID, mismos datos (espero 200 y duplicate=true):"; Mostrar (Invoke-WebRequest -Method Post "$Api/laps" -ContentType "application/json" -Body $vuelta)
$otra = @{ id=$id; pilot_id="estrella"; track_id="cumbre_aurora"; lap_ms=50000; recorded_at=(Get-Date).ToUniversalTime().ToString("o") } | ConvertTo-Json
"4) MISMO UUID, datos distintos (espero 409):"; Mostrar (Invoke-WebRequest -Method Post "$Api/laps" -ContentType "application/json" -Body $otra -SkipHttpErrorCheck)
$corta = @{ id=[guid]::NewGuid().ToString(); pilot_id="luna"; track_id="colina_nevada"; lap_ms=39000 } | ConvertTo-Json
"5) vuelta de 39000 ms (espero 422):";         Mostrar (Invoke-WebRequest -Method Post "$Api/laps" -ContentType "application/json" -Body $corta -SkipHttpErrorCheck)
$lote = @{ laps = @( @{ id=[guid]::NewGuid().ToString(); pilot_id="pino"; track_id="cumbre_aurora"; lap_ms=64000 }, @{ id=$id; pilot_id="estrella"; track_id="cumbre_aurora"; lap_ms=61234 }, @{ id=[guid]::NewGuid().ToString(); pilot_id="pino"; track_id="cumbre_aurora"; lap_ms=39999 } ) } | ConvertTo-Json -Depth 4
"6) lote de 3 (accepted, duplicate, rejected):"; Mostrar (Invoke-WebRequest -Method Post "$Api/sync/batch" -ContentType "application/json" -Body $lote)
"7) tabla de Cumbre de la Aurora:"; (Invoke-WebRequest "$Api/leaderboard?track_id=cumbre_aurora").Content
