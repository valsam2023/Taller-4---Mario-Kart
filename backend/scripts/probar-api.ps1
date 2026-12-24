# Prueba REAL de los 3 endpoints contra el backend en Docker.
# Uso (desde la carpeta backend):  .\scripts\probar-api.ps1 [-BaseUrl http://localhost:8081]
# Cada ejecución usa un circuito nuevo, así que se puede repetir sin limpiar la base.
param([string]$BaseUrl = "http://localhost:8081")

$ErrorActionPreference = "Stop"
$http = [System.Net.Http.HttpClient]::new()
$script:fallos = 0

function Call([string]$Method, [string]$Path, $Body = $null) {
    $req = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::new($Method), "$BaseUrl$Path")
    if ($null -ne $Body) {
        $json = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 6 -Compress }
        $req.Content = [System.Net.Http.StringContent]::new($json, [System.Text.Encoding]::UTF8, "application/json")
    }
    $resp = $http.SendAsync($req).GetAwaiter().GetResult()
    $text = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    $obj = $null
    try { $obj = $text | ConvertFrom-Json } catch {}
    [pscustomobject]@{ Status = [int]$resp.StatusCode; Json = $obj; Raw = $text }
}

function Check([string]$Nombre, [bool]$Ok, $Detalle = "") {
    if ($Ok) { Write-Host "  OK     $Nombre" -ForegroundColor Green }
    else { Write-Host "  FALLO  $Nombre  $Detalle" -ForegroundColor Red; $script:fallos++ }
}

function Lap($id, $pilot, $track, $ms) { @{ id = "$id"; pilot_id = $pilot; track_id = $track; lap_ms = $ms } }

$track = "prueba_" + ([guid]::NewGuid().ToString("N").Substring(0, 12))
Write-Host "Circuito de esta prueba: $track"

Write-Host "`n[health]"
$r = Call GET "/health"
Check "GET /health responde 200" ($r.Status -eq 200) $r.Raw

Write-Host "`n[POST /laps]"
$id1 = [guid]::NewGuid(); $id2 = [guid]::NewGuid()
$r = Call POST "/laps" (Lap $id1 "luna" $track 52340)
Check "vuelta nueva -> 201 accepted" ($r.Status -eq 201 -and $r.Json.status -eq "accepted" -and $r.Json.duplicate -eq $false) $r.Raw
$horaOriginal = $r.Json.server_updated_at
$r = Call POST "/laps" (Lap $id1 "luna" $track 52340)
Check "mismo UUID y mismos datos -> 200 duplicate (original)" ($r.Status -eq 200 -and $r.Json.duplicate -eq $true -and $r.Json.server_updated_at -eq $horaOriginal) $r.Raw
$r = Call POST "/laps" (Lap $id1 "luna" $track 50000)
Check "mismo UUID y datos distintos -> 409 id_conflict" ($r.Status -eq 409 -and $r.Json.error.code -eq "id_conflict") $r.Raw
$r = Call POST "/laps" (Lap $id2 "luna" $track 39000)
Check "39000 ms -> 422 invalid_lap_time" ($r.Status -eq 422 -and $r.Json.error.code -eq "invalid_lap_time") $r.Raw
$r = Call POST "/laps" (Lap $id2 "luna" $track 40000)
Check "40000 ms -> 422 invalid_lap_time" ($r.Status -eq 422 -and $r.Json.error.code -eq "invalid_lap_time") $r.Raw
$r = Call POST "/laps" (Lap $id2 "luna" $track 40001)
Check "40001 ms -> 201 accepted" ($r.Status -eq 201) $r.Raw
$r = Call POST "/laps" "{esto no es json"
Check "JSON roto -> 400 invalid_json" ($r.Status -eq 400 -and $r.Json.error.code -eq "invalid_json") $r.Raw

Write-Host "`n[POST /sync/batch]"
$a = [guid]::NewGuid(); $b = [guid]::NewGuid(); $c = [guid]::NewGuid()
$lote = @{ laps = @(
    (Lap $a "pino" $track 54010),     # valida
    (Lap $b "pino" $track 39000),     # invalida (<= 40000)
    @{ id = "no-es-uuid" },           # mal formada
    (Lap $c "chispa" $track 49000)    # valida
) }
$r = Call POST "/sync/batch" $lote
$res = $r.Json.results
Check "lote -> 200 con 4 resultados" ($r.Status -eq 200 -and $res.Count -eq 4) $r.Raw
Check "vuelta 0 accepted" ($res[0].status -eq "accepted")
Check "vuelta 1 rejected invalid_lap_time" ($res[1].status -eq "rejected" -and $res[1].code -eq "invalid_lap_time")
Check "vuelta 2 rejected invalid_format" ($res[2].status -eq "rejected" -and $res[2].code -eq "invalid_format")
Check "vuelta 3 accepted (la invalida no la afecto)" ($res[3].status -eq "accepted")
$r2 = Call POST "/sync/batch" $lote
$res2 = $r2.Json.results
Check "REENVIO del mismo lote: 0 y 3 pasan a duplicate" ($res2[0].status -eq "duplicate" -and $res2[3].status -eq "duplicate")
Check "REENVIO: la hora original no cambia" ($res2[0].server_updated_at -eq $res[0].server_updated_at)
Check "REENVIO: las invalidas siguen rejected" ($res2[1].status -eq "rejected" -and $res2[2].status -eq "rejected")

Write-Host "`n[GET /leaderboard]"
$r = Call GET "/leaderboard?track_id=$track"
$e = $r.Json.entries
Check "200 con 3 pilotos (luna, pino, chispa)" ($r.Status -eq 200 -and $e.Count -eq 3) $r.Raw
Check "orden por mejor tiempo: chispa 49000, luna 40001, pino 54010 -> luna primera" ($e[0].pilot_id -eq "luna" -and $e[0].best_lap_ms -eq 40001 -and $e[1].pilot_id -eq "chispa" -and $e[2].pilot_id -eq "pino")
Check "puntos 25, 18, 15" ($e[0].points -eq 25 -and $e[1].points -eq 18 -and $e[2].points -eq 15)
Check "luna: 2 vueltas contadas (52340 y 40001), mejor 40001" ($e[0].laps_count -eq 2)
# Se lee del texto crudo: ConvertFrom-Json convertiria la fecha ISO a formato local.
$cursor = [regex]::Match($r.Raw, '"server_time":"([^"]+)"').Groups[1].Value
$r = Call GET "/leaderboard?track_id=$track&updated_after=$([uri]::EscapeDataString($cursor))"
Check "updated_after = ultima hora del servidor -> sin cambios (lista vacia)" ($r.Status -eq 200 -and $r.Json.entries.Count -eq 0) $r.Raw
$null = Call POST "/laps" (Lap ([guid]::NewGuid()) "bruma" $track 45000)
$r = Call GET "/leaderboard?track_id=$track&updated_after=$([uri]::EscapeDataString($cursor))"
Check "tras una vuelta nueva, updated_after devuelve la tabla (4 pilotos)" ($r.Json.entries.Count -eq 4) $r.Raw
$r = Call GET "/leaderboard"
Check "sin track_id -> 400 missing_track_id" ($r.Status -eq 400 -and $r.Json.error.code -eq "missing_track_id")
$r = Call GET "/leaderboard?track_id=$track&updated_after=ayer"
Check "fecha mala -> 400 invalid_timestamp" ($r.Status -eq 400 -and $r.Json.error.code -eq "invalid_timestamp")

Write-Host ""
if ($script:fallos -eq 0) { Write-Host "TODO BIEN: todas las pruebas pasaron." -ForegroundColor Green; exit 0 }
else { Write-Host "$($script:fallos) prueba(s) fallaron." -ForegroundColor Red; exit 1 }
