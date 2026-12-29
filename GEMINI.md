# Antigravity (agy) Project Rules — pmtOpen

Follow all engineering standards, architecture guidelines, and verification rules in [AGENTS.md](./AGENTS.md).

## Antigravity-Specific Reminders
- Before modifying `lib/screens/` or `lib/widgets/`, ensure all strings are localized in `lib/l10n/app_strings.dart` (`en` and `es`).
- Before modifying `go_bridge/bridge.go`, verify `gomobile` type compatibility and rebuild `android/app/libs/teleport_bridge.aar` with `./go_bridge/build_android.sh`.
- Always run `flutter analyze && flutter test` after edits and before reporting completion.
- Never commit or push changes unless the user explicitly asks to do so.
