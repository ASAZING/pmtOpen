# pmtOpen

Cliente móvil de bases de datos **PostgreSQL** y **MySQL** para **Android**, construido con **Flutter** y un puente nativo en **Go** (`gomobile`) que integra autenticación **Teleport** (usuario, contraseña y 2FA TOTP con Google Authenticator) y túneles locales automáticos directamente en el dispositivo.

> Desarrollado con **Antigravity** (asistente de IA de Google DeepMind con **Gemini**).

---

## Características principales

- **Autenticación Teleport nativa (2FA TOTP)**:
  - Inicia sesión contra tu Proxy Teleport (por ejemplo `auth.fibrazo.com.co` o `ssh.42m.work`) usando usuario, contraseña y código de 6 dígitos de **Google Authenticator**.
- **Túnel SSH local parametrizable (`tsh ssh -N -L`)**:
  - Reenvío de puertos seguro desde el teléfono (`127.0.0.1:<puerto_local>`) hacia nodos bastión y bases de datos remotas (ej. Amazon RDS PostgreSQL / MySQL) sin depender de Termux ni herramientas externas.
- **Descubrimiento de bases de datos Teleport (`--tunnel`)**:
  - Lista bases de datos registradas en el clúster y abre túneles locales mTLS + ALPN.
- **Explorador y editor SQL (PostgreSQL y MySQL)**:
  - Listado de tablas e inspección de columnas y *Primary Keys*.
  - Lectura de registros paginada y ordenable por columna.
  - Formularios dinámicos para **`INSERT`** y **`UPDATE`** (al tocar una fila con *Primary Key*).
  - Consola SQL libre para consultas personalizadas.
- **Conexión directa**:
  - Soporte adicional para conexiones directas TCP/SSL sin Teleport.

---

## Arquitectura

```text
Flutter UI (Dart)
  ├── DbClient (postgres 3.9.0 / mysql_client 0.0.27) ──► 127.0.0.1:<puerto_local>
  └── MethodChannel ("com.openpsg/teleport")
        └── Android MainActivity.kt
              └── teleport_bridge.aar (Go + gomobile + teleport/api)
                    ├── Login MFA TOTP (/v1/webapi/mfa/login/finish)
                    ├── Túnel SSH -L (proxy.Client.DialHost + ssh.Client.Dial)
                    └── Túnel DB mTLS + ALPN (GenerateUserCerts + tls.Dial)
```

---

## Requisitos de compilación

- **Flutter** `3.47+` (Dart `3.13+`)
- **Java JDK 17**
- **Android SDK** (`cmdline-tools`, `platforms`, `build-tools`) y **Android NDK** (`27.x`)
- **Go** `1.25+` y **`gomobile`**

---

## Compilación e instalación en Android

1. **Compilar el puente nativo Go (`teleport_bridge.aar`)**:
   ```bash
   go install golang.org/x/mobile/cmd/gomobile@latest
   gomobile init
   ./go_bridge/build_android.sh
   ```
   Esto genera `android/app/libs/teleport_bridge.aar` (enlazado automáticamente en `android/app/build.gradle.kts`).

2. **Ejecutar análisis y pruebas**:
   ```bash
   flutter analyze
   flutter test
   ```

3. **Compilar el APK e instalar por ADB**:
   ```bash
   flutter build apk --debug
   adb install -r build/app/outputs/flutter-apk/app-debug.apk
   ```

---

## Créditos

Proyecto **pmtOpen** diseñado, programado y compilado con **Antigravity** (Google DeepMind / **Gemini**).

---

## Licencia

Distribuido bajo la licencia **MIT**. Consulta el archivo [LICENSE](LICENSE) para más información.
