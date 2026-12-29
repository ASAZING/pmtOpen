# pmtOpen — Engineering Rules & Agent Guide

This document defines the architecture, coding standards, and workflow rules for **pmtOpen** (compatible with **Antigravity (`agy`)**, **OpenCode**, and **Claude Code**).

---

## 1. Project Overview & Architecture

**pmtOpen** is a mobile **PostgreSQL** and **MySQL** database client for **Android** built with **Flutter**, featuring native **Teleport** authentication and on-device tunneling:

- **`lib/models/db_types.dart`**: Core data models (`DbEngine`, `DbConnectionConfig`, `TeleportSession`, `TeleportDatabase`, `TeleportTunnel`, `TableInfo`, `ColumnInfo`, `QueryResult`).
- **`lib/services/db/`**: Unified `DbClient` abstraction with `PostgresDbClient` (`postgres`), `MysqlDbClient` (`mysql_client`), and `MockDbClient` (in-memory demo mode).
- **`lib/services/teleport/teleport_bridge.dart`**: `TeleportBridge` abstraction (`MethodChannelTeleportBridge` on Android via `com.openpsg/teleport`, `CliTeleportBridge` on desktop).
- **`lib/state/app_state.dart`**: Central `ChangeNotifier` managing Teleport sessions, active tunnels, DB connections, pagination/sorting, and `SharedPreferences` persistence.
- **`lib/l10n/app_strings.dart`**: Bilingual (`EN` / `ES`) localization strings (`AppLocale`, `AppStrings`).
- **`lib/screens/` & `lib/widgets/`**: Apple HIG-inspired Material 3 + Cupertino UI (`ConnectScreen`, `ExplorerScreen`, `RowEditorSheet`).
- **`go_bridge/bridge.go`**: `gomobile`-compatible Go bridge using `github.com/gravitational/teleport/api` for TOTP/password login (`/v1/webapi/mfa/login/finish`), DB mTLS+ALPN tunnels (`--tunnel`), and SSH `-L` port forwarding (`proxy.Client.DialHost` + `ssh.Client.Dial`).
- **`android/app/src/main/kotlin/com/openpsg/openpsg/MainActivity.kt`**: Kotlin `MethodChannel` dispatcher invoking `teleport_bridge.aar`.

---

## 2. Coding Standards & Best Practices

### Security & Privacy
- **Never hardcode credentials, private hosts, cluster URLs, or personal usernames** in source files, tests, or documentation. Keep form defaults empty or use generic placeholders (`teleport.example.com`, `bastion-node`).
- **Parameterized SQL only**: Never concatenate user values into SQL strings for `INSERT` or `UPDATE`. Use `Sql.named` (`@param`) in `PostgresDbClient` and `:param` bindings in `MysqlDbClient`.
- **Safe updates**: UI `UPDATE` operations must identify rows strictly by Primary Key (`isPrimaryKey`).

### Flutter, UI & Responsiveness
- **Localization required**: Never hardcode user-facing UI text in widgets. Add every new label, button, tooltip, and error message to `AppStrings` in `lib/l10n/app_strings.dart` for **both** English (`en`) and Spanish (`es`).
- **Apple HIG / iOS-inspired design**: Preserve the grouped theme in `lib/main.dart`, `CupertinoSlidingSegmentedControl`, `Switch.adaptive`, `CupertinoAlertDialog` for destructive confirmations, `HapticFeedback.selectionClick()`, and `ScrollViewKeyboardDismissBehavior.onDrag`.
- **Portrait & Landscape**: Test layouts in both orientations. Use `SafeArea`, `LayoutBuilder`, and scrollable containers so landscape mode (especially with the soft keyboard open) never triggers `RenderFlex` overflows.

### Go Native Bridge (`go_bridge/`)
- Keep all exported Go symbols in `go_bridge/bridge.go` strictly `gomobile`-compatible (only primitive types: `string`, `int`, `error`).
- Always run `./go_bridge/build_android.sh` to regenerate `android/app/libs/teleport_bridge.aar` whenever `go_bridge/bridge.go` is modified.
- Avoid `defer cancel()` on contexts that must outlive the function returning a tunnel port; bind tunnel lifetimes to `StopTunnel` / `StopAllTunnels`.

---

## 3. Verification & Git Workflow

- **Required checks before finishing any code change**:
  ```bash
  flutter analyze
  flutter test
  ```
- **Android APK build**:
  ```bash
  flutter build apk --debug   # or --release
  ```
- **Conventional Commits**: Use `feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`.
- **Explicit commit consent**: Do not run `git commit` or `git push` unless explicitly requested by the user.
