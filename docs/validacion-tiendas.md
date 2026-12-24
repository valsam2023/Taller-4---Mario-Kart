# Validación para tiendas (App Store y Google Play)

> **Importante.** Esta validación **no garantiza** que Apple o Google aprueben la app: el revisor humano comprueba cosas que un escaneo no ve (cuenta de prueba, ficha de la tienda, capturas, etc.). Además, **iOS no se compiló**: solo se revisaron y prepararon sus archivos (`Info.plist`, `PrivacyInfo.xcprivacy`, iconos). Compilar para iOS exige un Mac con Xcode. Lo probado de verdad es Android (emulador).

## Herramienta
[`mjmirza/app-store-compliance`](https://github.com/mjmirza/app-store-compliance) v2.6.1. Se **clonó en una carpeta temporal y se ejecutó su guard a mano** sobre `mobile/`; **no se instaló su hook** en Claude Code. Antes de ejecutarlo se leyó qué hace: solo lee archivos y borra sus propias carpetas temporales (`ascg.*`); no usa la red.

```powershell
git clone https://github.com/mjmirza/app-store-compliance $env:TEMP\asc
bash $env:TEMP/asc/agent-os/hooks/app-store-compliance-guard.sh "<repo>/mobile"
```

## Antes (salida real, `docs/salidas-compliance/antes.txt`) — BLOQUEADO
Resumen: **critical=1 high=5 medium=2**
```
== App Store Compliance Guard ==
Project. <repo>/mobile
Rule pack. v2.6.1. Its 122 dated sources were verified between 2026-07-13 and 2026-12-24 (newest 0 days ago). The checks run against this dated snapshot, not the live guideline pages.
Rule pack. 1 of 122 dated sources were last verified more than 60 days ago, so their rules may have changed since. Each one carries its date as verified_on in data/regulatory-deadlines.json.
Platforms. iOS=1 Android=1 Web=1
Frameworks. Flutter=1 ReactNative/Expo=0 Ionic/Capacitor/Cordova=0 Unity=0 MAUI=0 Tauri=0 KotlinMultiplatform=0

  [CRITICAL] FLUTTER-PRIVACY-MANIFEST-MISSING  Flutter plugins that touch required-reason APIs but no PrivacyInfo.xcprivacy anywhere in the project
      fix. Add an app-level PrivacyInfo.xcprivacy AND confirm each Flutter plugin ships its own (permission_handler, image_picker, and most first-party plugins added theirs from Flutter 3.19+). A missing plugin-level manifest is invisible to Apple's aggregator unless the app manifest also declares that plugin's reason codes. This check only runs against an iOS target.
  [HIGH]     APPLE-5.1.1-MISSING-PRIVACY-POLICY  No privacy policy reference found in sources
      fix. Publish a privacy policy, link it in App Store Connect, and reach it from inside the app.
  [HIGH]     APPLE-EXPORT-COMPLIANCE-MISSING  ITSAppUsesNonExemptEncryption not set
      fix. Set it in Info.plist or the build stalls in Missing Compliance and never reaches review.
  [HIGH]     APPLE-PRIVACY-NUTRITION-LABELS  Missing Privacy Nutrition Labels data type declarations
      file. assets/game/game.js:3571
      fix. Update the app privacy manifest (PrivacyInfo.xcprivacy) with NSPrivacyCollectedDataTypes and complete corresponding Nutrition Labels in App Store Connect.
  [HIGH]     ANDROID-R8-OPTIMIZATION-MISSING  No release build type with minifyEnabled true
      fix. Enable R8 (isMinifyEnabled = true, isShrinkResources = true) in the release build type before 15 February 2027.
  [HIGH]     GOOGLE-MISSING-PRIVACY-POLICY  No privacy policy reference found
      fix. Publish a privacy policy and set its URL in the Play Console store listing.
  [MEDIUM]   APPLE-2.3-AGE-RATING-2026  Verify the 2026 age rating questionnaire
      fix. Answer the updated age rating questions (13 plus, 16 plus, 18 plus) in App Store Connect.
  [MEDIUM]   GOOGLE-12-TESTER-RULE  Verify the closed testing requirement
      fix. A new personal account needs 12 testers over 14 consecutive days before production.

Manual checks for this project. Not attested. The scan proves code, config and manifests only. It cannot prove a working demo account, a live backend, review notes, screenshots of this build, account deletion on a real device, privacy labels that match runtime, or an in-app purchase the reviewer can reach. Copy templates/app-review-readiness.json to the app folder and record each one.

Regulatory deadline list skipped. python3 not found.

Note. Single-quoted and template strings in JS and TS files were not checked for localhost or staging hosts, because node or @babel/parser was not found. Set BABEL_PARSER_DIR or run npm i -g @babel/parser to check them.
Summary. critical=1 high=5 medium=2
Coverage. complete ios=1 android=1 web=1
Scan time. 20s
Reference. docs/ in the app-store-compliance repo, and data/rejection-patterns.json

BLOCKED. 1 critical rejection risk(s) above. Fix them, or set APP_STORE_GUARD_OK=1 to override.
Next. Fix each [CRITICAL] line using its fix. line, then run the same command again.
```

## Qué se corrigió
| Hallazgo | Corrección |
|---|---|
| **[CRITICAL]** `FLUTTER-PRIVACY-MANIFEST-MISSING` | Se creó `mobile/ios/Runner/PrivacyInfo.xcprivacy` (sin rastreo; dato de «contenido de juego» para la función de la app, no vinculado; razones de UserDefaults y marcas de tiempo de archivos). |
| [HIGH] `APPLE-EXPORT-COMPLIANCE-MISSING` | `ITSAppUsesNonExemptEncryption = false` en `Info.plist` (solo HTTPS estándar). |
| [HIGH] `APPLE-PRIVACY-NUTRITION-LABELS` | Lo cubre el manifiesto de privacidad (`NSPrivacyCollectedDataTypes`). El archivo señalado (`game.js`) es el paquete de three.js. |
| [HIGH] `ANDROID-R8-OPTIMIZATION-MISSING` | `isMinifyEnabled = true` e `isShrinkResources = true` en release. Se recompiló y se comprobó que el juego abre y que atrás vuelve al menú. |
| [HIGH] `*-MISSING-PRIVACY-POLICY` (Apple y Google) | `docs/politica-privacidad.md` + sección «Política de privacidad» dentro de Ajustes con el enlace (`privacyPolicyUrl`). |

## Después (salida real, `docs/salidas-compliance/despues.txt`) — CLEAR
Resumen: **critical=0 high=0 medium=2**
```
== App Store Compliance Guard ==
Project. <repo>/mobile
Rule pack. v2.6.1. Its 122 dated sources were verified between 2026-07-13 and 2026-12-24 (newest 0 days ago). The checks run against this dated snapshot, not the live guideline pages.
Rule pack. 1 of 122 dated sources were last verified more than 60 days ago, so their rules may have changed since. Each one carries its date as verified_on in data/regulatory-deadlines.json.
Platforms. iOS=1 Android=1 Web=1
Frameworks. Flutter=1 ReactNative/Expo=0 Ionic/Capacitor/Cordova=0 Unity=0 MAUI=0 Tauri=0 KotlinMultiplatform=0

  [MEDIUM]   APPLE-2.3-AGE-RATING-2026  Verify the 2026 age rating questionnaire
      fix. Answer the updated age rating questions (13 plus, 16 plus, 18 plus) in App Store Connect.
  [MEDIUM]   GOOGLE-12-TESTER-RULE  Verify the closed testing requirement
      fix. A new personal account needs 12 testers over 14 consecutive days before production.

Manual checks for this project. Not attested. The scan proves code, config and manifests only. It cannot prove a working demo account, a live backend, review notes, screenshots of this build, account deletion on a real device, privacy labels that match runtime, or an in-app purchase the reviewer can reach. Copy templates/app-review-readiness.json to the app folder and record each one.

Regulatory deadline list skipped. python3 not found.

Note. Single-quoted and template strings in JS and TS files were not checked for localhost or staging hosts, because node or @babel/parser was not found. Set BABEL_PARSER_DIR or run npm i -g @babel/parser to check them.
Summary. critical=0 high=0 medium=2
Coverage. complete ios=1 android=1 web=1
Scan time. 23s
Reference. docs/ in the app-store-compliance repo, and data/rejection-patterns.json

CLEAR. 0 critical risks in the code scan. Read any [HIGH] and [MEDIUM] lines above, then walk docs/PRE-SUBMISSION-CHECKLIST.md for the account and listing checks a scan cannot see.
```
(En las salidas se cambió solo la ruta personal por `<repo>`.)

## Pendiente (no lo puede resolver el código)
**App Store**
- Registrar la app en App Store Connect, firmar con un certificado de Apple Developer (de pago) y **compilar en un Mac**.
- Añadir `PrivacyInfo.xcprivacy` al target de Xcode (el archivo existe, pero no se registró en `project.pbxproj` porque iOS no se compiló).
- Poner la URL de la política de privacidad en la ficha y completar las etiquetas de privacidad (datos: contenido de juego, no vinculado, sin rastreo).
- Cuestionario de clasificación por edad 2026.
- Capturas del build real y notas para el revisor. La app no necesita cuenta de prueba (no hay login), pero el revisor necesita un servidor HTTPS accesible para probar «Sincronizar».
- Retirar la dependencia de `localhost`: el servidor de pruebas es local.

**Google Play**
- Cuenta de desarrollador (pago único) y **firma de release con tu propia clave** (hoy el release se firma con la clave de depuración, solo válido para pruebas).
- Ficha: política de privacidad, formulario «Seguridad de los datos», clasificación de contenido, capturas.
- Si la cuenta es personal nueva: prueba cerrada con 12 testers durante 14 días antes de producción.
- Subir como AAB (`flutter build appbundle`), no APK.
- Un servidor **HTTPS** real (el release solo permite HTTP a `127.0.0.1`).

**Ambas:** el juego usa nombres y personajes originales; confirmar que no hay marcas de terceros en la ficha.
