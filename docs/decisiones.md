# Decisiones menores

Cada decisión con su porqué. Si alguna te parece mal, se cambia.

| # | Decisión | Porqué |
|---|---|---|
| 1 | `pilot_id` y `track_id` se validan solo por formato (`a-z0-9_`, 1-32), no contra un catálogo fijo. | El backend debe servir con cualquier número de pilotos (la prueba pide 11) y los circuitos pueden crecer sin redesplegar. |
| 2 | "Mismos datos" para idempotencia = mismo `pilot_id`, `track_id` y `lap_ms`. `recorded_at` no se compara. | Es la hora del celular, informativa; un reintento no debería chocar por eso. |
| 3 | Límite superior de `lap_ms`: 3 600 000 (1 h). | Evita números absurdos o desbordes; no cambia la regla de > 40000. |
| 4 | Desempate en el ranking: gana quien logró primero ese tiempo (hora del servidor); luego `pilot_id`. No hay puestos compartidos. | Resultado determinista y fácil de explicar. |
| 5 | Con `updated_after`, si algo cambió en el circuito se devuelve el ranking completo; si no, lista vacía. | Un tiempo nuevo cambia puestos y puntos de otros pilotos; mandar solo la fila cambiada dejaría puntos viejos en el celular. |
| 6 | `server_time` de la respuesta = mayor `server_updated_at` del circuito (o el `updated_after` recibido si no hay datos). | Todo el cursor depende de la hora del servidor, nunca del celular. |
| 7 | `/sync/batch` responde 200 con un resultado por vuelta; máx. 200 vueltas. | Una vuelta inválida no debe afectar a las demás. |
| 8 | Errores de base de datos dentro de un lote → `status: error`, `code: temporary_failure`. | Así el celular las deja `pending` y las reintenta. |
| 9 | `RaceRepository` usa funciones `async` nativas de Rust (sin la librería `async-trait`) y el servicio es genérico sobre el repositorio. | Menos dependencias; la capa de negocio no importa nada de HTTP ni SQL. |
| 10 | Consultas `sqlx` en tiempo de ejecución (no macros `query!`). | No hace falta base de datos para compilar ni archivos de caché. |
| 11 | Defensa doble: la regla `lap_ms > 40000` está en la capa de negocio y también como `CHECK` en la tabla. | La regla vive en negocio; el CHECK solo protege si alguien escribe a la base a mano. |
| 12 | El backend en Docker habla HTTP en `localhost`; HTTPS se agrega con un proxy inverso al preparar el release (fase 7). | TLS es de despliegue, no de reglas. Se documenta en la fase 7. |
| 13 | El `.env` real se genera en local con una contraseña aleatoria y está en `.gitignore`; solo se sube `.env.example`. | No subir secretos. |
| 14 | En esta computadora el puerto 8080 lo usa un servicio de Oracle (`TNSLSNR`, no del proyecto), así que el `.env` local usa `API_PORT=8081`. El `.env.example` conserva 8080. | No se cierra lo que ya ocupa un puerto. La app móvil usará `http://10.0.2.2:8081` en el emulador. |
| 15 | `server_updated_at` usa `clock_timestamp()` de PostgreSQL (hora real de cada inserción), no `now()`. | `now()` es la hora de inicio de la transacción; `clock_timestamp()` da un orden más fiel para el desempate. |
| 16 | PostgreSQL solo se publica en `127.0.0.1`; el contenedor de la API corre sin privilegios (usuario `appuser`). | Menos superficie de ataque en la computadora del estudiante. |
