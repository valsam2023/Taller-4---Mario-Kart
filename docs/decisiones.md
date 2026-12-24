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
| 17 | **Flutter y la ruta con espacio:** el espacio en `C:\Users\Usuario iTC\...` NO da problemas (APK debug compilado en una carpeta con espacio). El fallo real era el NDK: la plantilla de Flutter 3.50.4 pide el NDK `28.2.13676358` y el SDK solo tiene el `30.0.16248370`; Gradle intenta bajarlo y falla. Solución para la fase 4: en `mobile/android/app/build.gradle.kts` poner `ndkVersion = "30.0.16248370"`. | No hace falta mover el SDK ni el proyecto. Probado: con esa línea el APK debug se compiló (150,7 MB). |
| 18 | Trineo: 4 objetos / 4 materiales (`Carroceria`, `Detalles`, `Patines`, `Piloto`), nombres sin acentos. En Three.js se recolorea buscando el material por nombre. | Un material por parte = 4 llamadas de dibujo, y cambiar de piloto es cambiar 3 colores. |
| 19 | Orientación: en Blender el frente del trineo mira a −Y; el exportador glTF (+Y arriba) lo deja mirando a **+Z**, que es la convención de Three.js. Origen en el centro de la base (X/Y) con los patines tocando Z=0. Transformaciones aplicadas. | Verificado leyendo el JSON del `.glb`: proa en +Z, tamaño 1,32 × 1,45 × 2,07 m (ancho × alto × largo). |
| 20 | El piloto usa un solo color (su material `Piloto`); se distingue por forma (gorro con pompón, cabeza grande). | Con 4 materiales no hay uno para la piel; se evita complicar con vertex colors. Se puede revisar si se quiere cara. |
| 21 | Alerón bajo con DOS estrellas en los extremos (no una al centro). | Una estrella central tapaba al piloto desde la cámara trasera, que es la vista del juego. |
| 22 | Materiales con culling de caras traseras activado (`doubleSided: false` en el `.glb`). | Las mallas son cerradas; dibujar un solo lado ahorra trabajo en celulares de gama media. |
| 23 | Colores de piloto añadidos (el plan no los traía): Luna = azul profundo `#1F3A7A`; Chispa = verde abeto `#1F6B3A`. Patines siempre plata `#B8C2CC`. Los otros 4 pilotos se definen en la fase 6. | El piloto debe contrastar con la carrocería. |
| 24 | El `.blend` se guardó con `libraries.write` (solo la escena `NieveVeloz_Trineo`); la escena original de Blender no se tocó ni se guardó. El `.blend` incluye sol y suelo de previsualización (no se exportan). | Pediste no borrar nada de lo abierto. |
| 25 | **Trineo v2 (aprobada la base):** 2504 triángulos (trineo 1772 + piloto 732), 147 KB. Ancho y largo iguales (1,32 × 2,07 m); la altura sube a 1,53 m por el gorro. | Más detalle dentro del rango 2000-3500 pedido (máximo 5000). |
| 26 | El `.glb` tiene dos grupos raíz: `Trineo` (`Trineo_Carroceria`, `Trineo_Detalles`, `Trineo_Patines`) y `Piloto` (`Piloto_Ropa`, `Piloto_Piel`, `Piloto_Accesorios`). | En la fase 6 cada competidor puede cambiar el grupo `Piloto` (otro gorro, pelo, bufanda) y conservar el trineo, para tener su propia silueta. |
| 27 | 5 materiales: `Carroceria`, `Detalles`, `Patines`, `Piloto`, `Piel`. Bufanda, manoplas, ala y pompón del gorro usan `Detalles`; los ojos usan `Piloto` (color oscuro). | Con 5 materiales los ojos y accesorios heredan color coherente sin añadir un sexto material. |
| 28 | El saco de regalos va en el lado izquierdo de la cubierta trasera y las cajas en el derecho, por debajo de la cabeza del piloto. | Desde la cámara trasera se ve el gorro y la cabeza del piloto sin tapar. |
