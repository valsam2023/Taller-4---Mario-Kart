# ❄ Nieve Veloz

Juego 3D de carreras de trineos (estilo karts) con nieve y Navidad. Tiene 6 pilotos, 5 circuitos, una app móvil que **funciona sin internet** y un servidor en Rust con 3 capas que guarda los tiempos y calcula la tabla de puntos. Todo es original.

| Menú | Carrera | Meta | Sincronizar |
|---|---|---|---|
| ![menu](docs/capturas-fase5/0_menu_release_sin_botones_debug.png) | ![carrera](docs/capturas-fase6/pueblo_navidad_conduciendo.png) | ![meta](docs/capturas-fase5/3_meta_guardada_en_modo_avion.png) | ![sync](docs/capturas-fase6/vueltas_sincronizadas.png) |

Los 6 competidores vistos por detrás: ![competidores](docs/capturas-fase6/competidores_atras.png)

## ✅ Validación de tiendas (app-store-compliance)
Se validó `mobile/` con [mjmirza/app-store-compliance](https://github.com/mjmirza/app-store-compliance) v2.6.1, ejecutando su guard a mano (**sin instalar su hook**). Informe completo: **[VALIDACION.md](VALIDACION.md)**.

| | Críticos | Altos | Medios | Veredicto | Salida real |
|---|---|---|---|---|---|
| **Antes** | 1 | 5 | 2 | BLOCKED | [antes.txt](docs/salidas-compliance/antes.txt) |
| **Después** | **0** | **0** | 2 (revisión manual) | **CLEAR** | [despues.txt](docs/salidas-compliance/despues.txt) |

Qué se corrigió: manifiesto de privacidad de iOS (`PrivacyInfo.xcprivacy`, el crítico), cifrado exento en `Info.plist`, R8 activado en el release de Android y política de privacidad ([docs/politica-privacidad.md](docs/politica-privacidad.md)) enlazada dentro de Ajustes.

Para repetirla:
```powershell
git clone https://github.com/mjmirza/app-store-compliance $env:TEMP\asc
bash $env:TEMP/asc/agent-os/hooks/app-store-compliance-guard.sh "$(pwd)/mobile"
```
> Honestidad: esto **no garantiza** que Apple o Google aprueben la app (el revisor humano comprueba más), e **iOS no se compiló** (hace falta un Mac con Xcode). Lo pendiente para cada tienda está en [VALIDACION.md](VALIDACION.md).

## Qué contiene
| Carpeta | Qué es |
|---|---|
| `backend/` | Servidor Rust (axum, sqlx, PostgreSQL) en 3 capas: `presentation/`, `business/`, `persistence/`. Docker Compose. |
| `mobile/` | App Flutter (Android e iOS; probada en Android) con SQLite. `mobile/game-src/` es el juego (Three.js + física), `mobile/assets/game/` el juego ya empaquetado y los modelos `.glb`. |
| `assets-src/` | Archivos de Blender (`.blend`) y los scripts que construyen trineos, circuitos e icono. |
| `docs/` | Plan, decisiones, guion de la demo, validación de tiendas, capturas. |
| `scripts/` | Demostración de la API y herramientas de prueba con toques reales en el emulador. |

Más detalle: [arquitectura.md](arquitectura.md) · [docs/guion-demo.md](docs/guion-demo.md) · [VALIDACION.md](VALIDACION.md) · [docs/decisiones.md](docs/decisiones.md)

## Instalación desde cero (Windows 11, PowerShell)
Necesitas: Git, Docker Desktop, Flutter 3.50 (con Android SDK y un emulador o un celular con depuración USB), Node.js 22, Rust (solo si quieres correr `cargo test` sin Docker). Blender 5.3 solo si quieres regenerar los modelos.

```powershell
git clone https://github.com/valsam2023/Taller-4---Mario-Kart.git
cd Taller-4---Mario-Kart

# 1) Servidor
cd backend
Copy-Item .env.example .env          # abre .env y cambia POSTGRES_PASSWORD (el .env NO se sube a git)
docker compose up --build -d         # API en http://localhost:8081 (cambia API_PORT en .env si el puerto está ocupado)
Invoke-RestMethod http://localhost:8081/health      # debe responder: ok
cd ..

# 2) Juego (ya viene empaquetado en mobile/assets/game/game.js; solo hace falta si cambias el código)
cd mobile\game-src; npm ci; npm run build; npm test; cd ..\..

# 3) App
cd mobile
flutter pub get
flutter analyze; flutter test
flutter emulators --launch Pixel_9   # o conecta tu celular
flutter run                          # URL del servidor por defecto: http://10.0.2.2:8081/ (emulador)
```

En un celular real: Ajustes de la app → URL del servidor (la IP de tu PC en la misma red Wi-Fi). El release exige **HTTPS** (o `http://127.0.0.1` con `adb reverse tcp:8081 tcp:8081`, ver la guía de la demo).

## Cómo se juega
Elige piloto y circuito → **Iniciar / Registrar vuelta** → la pantalla gira a horizontal. Joystick a la izquierda, **ACELERAR** y **FRENAR** a la derecha (los tres a la vez). Pasa los 5 puntos de control en orden y cruza la meta: la vuelta se guarda sola en el celular. En **Vueltas → Sincronizar** se envía al servidor. Salir a mitad de carrera no guarda nada.

## Pruebas
```powershell
cd backend; cargo test                  # 27 pruebas, sin PostgreSQL
cd ..\mobile\game-src; npm test         # 47 pruebas de física y de los 5 circuitos
cd ..; flutter test                     # 66 pruebas de la app
.\scripts\demo-api.ps1 -Api http://localhost:8081   # prueba la API real (idempotencia, 409, 422, lote)
```

## Problemas frecuentes
| Problema | Solución |
|---|---|
| `docker compose` dice que falta `POSTGRES_PASSWORD` | Copia `.env.example` a `.env` y ponle contraseña. |
| El puerto 8081 está ocupado | En `backend/.env` cambia `API_PORT` (p. ej. 8082) y usa esa URL en la app (Ajustes). |
| El emulador no llega al servidor | Dentro del emulador el PC es `10.0.2.2` (no `localhost`). |
| En release no sincroniza | Es a propósito: solo HTTPS o `http://127.0.0.1`. Usa `adb reverse tcp:8081 tcp:8081` y la URL `http://127.0.0.1:8081/`. |
| El juego va lento en el emulador | El emulador depende de tu PC; en un celular real va mucho mejor. Prueba a bajar la resolución o a cerrar otras apps. |
| `flutter build` falla con la carpeta con espacios | No debería (probado). Si pasa, mueve el repo a una ruta corta como `C:\dev\nieve`. |
| El aviso "no responde" en el APK debug | Solo con el APK de depuración y telemetría; el release se probó 5 veces sin el aviso. |

## Licencias
three.js (MIT). Ver [docs/licencias.md](docs/licencias.md). Personajes, nombres, modelos y circuitos son originales.
