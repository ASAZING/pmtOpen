# PMTOpen

Mobile **PostgreSQL** and **MySQL** database client for **Android**, built with **Flutter** and a native **Go** (`gomobile`) bridge that integrates **Teleport** authentication (username, password, and TOTP 2FA with Google Authenticator or password-only) and automatic on-device local tunnels.

> Website: **[asazing.github.io/pmtOpen](https://asazing.github.io/pmtOpen/)** · Built with **Antigravity** (Google DeepMind AI assistant powered by **Gemini**).

---

## Key Features

- **Native Teleport Authentication (2FA TOTP or Password-Only)**:
  - Sign in to your Teleport Proxy (e.g., `teleport.example.com`) using username, password, and an optional 6-digit **Google Authenticator** code.
- **On-Device DB Tunnel (`tsh proxy db --tunnel`)**:
  - Automatic mTLS + ALPN local port forwarding on `127.0.0.1:<local_port>` without requiring a DB password.
- **Configurable SSH Tunnel (`tsh ssh -N -L`)**:
  - Secure port forwarding from your phone through a Teleport SSH bastion node to Amazon RDS or remote PostgreSQL/MySQL hosts—no Termux or external tools needed.
- **PostgreSQL & MySQL Explorer**:
  - Searchable table picker for databases with many tables.
  - **Card View** (mobile-first) and **Table View** with bidirectional scrolling.
  - Server-side sorting (`ORDER BY` ASC/DESC), visible column selector, quick row filter, and pagination.
  - Dynamic forms for **`INSERT`** and **`UPDATE`** (tap any row with a Primary Key).
  - Free-form **SQL Console** with a responsive 2-pane split layout in landscape mode.
- **Direct Connection & Mock Mode**:
  - Direct PostgreSQL connections with selectable SSL/TLS modes (`Off`, `SSL`, `Verify CA`), MySQL encrypted connections, encrypted Android Keystore storage for optional saved passwords, and a built-in **Mock / Demo** mode to preview the UI immediately.
- **Bilingual (EN / ES)**:
  - Automatic system locale detection with a one-tap `EN / ES` language switcher.

---

## Screenshots

| Direct Connection | Table Explorer | SQL Console |
| :---: | :---: | :---: |
| ![Direct Connection](docs/screenshots/direct_connection.jpg) | ![Table Explorer](docs/screenshots/table_explorer.jpg) | ![SQL Console](docs/screenshots/sql_console.jpg) |

| ER Diagram | Table Schema | Schema Tables |
| :---: | :---: | :---: |
| ![ER Diagram](docs/screenshots/er_diagram.jpg) | ![Table Schema](docs/screenshots/table_schema.jpg) | ![Schema Tables](docs/screenshots/schema_tables.jpg) |

---

## Architecture

```text
Flutter UI (Dart)
  ├── DbClient (postgres 3.9.0 / mysql_client 0.0.27) ──► 127.0.0.1:<local_port>
  └── MethodChannel ("com.openpsg/teleport")
        └── Android MainActivity.kt
              └── teleport_bridge.aar (Go + gomobile + teleport/api)
                    ├── MFA / Password Login (/v1/webapi/mfa/login/finish)
                    ├── SSH -L Tunnel (proxy.Client.DialHost + ssh.Client.Dial)
                    └── DB mTLS + ALPN Tunnel (GenerateUserCerts + tls.Dial)
```

---

## Build Requirements

- **Flutter** `3.47+` (Dart `3.13+`)
- **Java JDK 17**
- **Android SDK** (`cmdline-tools`, `platforms`, `build-tools`) and **Android NDK** (`27.x`)
- **Go** `1.25+` and **`gomobile`**

---

## Building & Installing on Android

1. **Compile the Go Teleport bridge (`teleport_bridge.aar`)**:
   ```bash
   go install golang.org/x/mobile/cmd/gomobile@latest
   gomobile init
   ./go_bridge/build_android.sh
   ```
   This outputs `android/app/libs/teleport_bridge.aar` (automatically linked in `android/app/build.gradle.kts`).

2. **Run static analysis and tests**:
   ```bash
   flutter analyze
   flutter test
   ```

3. **Build the APK and install via ADB**:
   ```bash
   flutter build apk --release
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

---

## Credits

**PMTOpen** was designed, programmed, and compiled with **Antigravity** (Google DeepMind / **Gemini**).

---

## License

Distributed under the **MIT** License. See [LICENSE](LICENSE) for more information.
