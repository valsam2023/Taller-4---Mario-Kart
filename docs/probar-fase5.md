# Probar la fase 5: jugar «Nieve Veloz» en tu celular

## Cómo se juega
1. Abre la app → pestaña **Carrera** → elige piloto y el circuito **Colina Nevada**.
2. Pulsa **Iniciar / Registrar vuelta**. La app gira a horizontal.
3. Cuenta atrás 3-2-1-¡YA!
4. **Joystick (izquierda):** mueve a los lados para girar. **ACELERAR (verde)** y **FRENAR (rojo)** a la derecha.
   Se usan los tres a la vez (tres dedos).
5. Pasa por los **5 puntos de control en orden** (la barra de arriba muestra «PUNTO k/5») y cruza la meta.
6. Al cruzar la meta, la vuelta se guarda **sola** en tu celular (pendiente) y verás tu tiempo.
   Con **✕** o el botón atrás sales **sin guardar nada**.
7. Pestaña **Vueltas** → **Sincronizar** cuando tengas conexión con el servidor.

Trucos: el hielo resbala, frena antes de las curvas; los bordes te frenan; fuera de la pista vas muy lento.

## Instalar en tu celular (Android)
Activa «Depuración USB» (Ajustes → Opciones de desarrollador), conecta el cable y, en PowerShell:

```powershell
cd mobile
flutter devices                 # debe aparecer tu celular
flutter run -d <id-de-tu-celular>
```

Para el backend desde el celular real (mismo Wi-Fi): en la app, **Ajustes → URL del servidor**
(en el emulador es `http://10.0.2.2:8081/`). En modo release la app exige HTTPS (llega en la fase 7).

## Probar sin celular
```powershell
cd mobile\game-src; npm test           # 19 pruebas de la física
cd ..; flutter analyze; flutter test   # 63 pruebas
```
Capturas: `docs/capturas-fase5/`. Herramientas de toques reales: `scripts/emulador/LEEME.md`.
