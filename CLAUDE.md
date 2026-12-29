# Claude Code Project Rules — pmtOpen

Follow all engineering standards, architecture guidelines, and verification rules in [AGENTS.md](./AGENTS.md).

## Claude Code Reminders
- Keep all UI strings bilingual (`en` and `es`) in `lib/l10n/app_strings.dart`.
- Never hardcode personal hosts, cluster URLs, or credentials anywhere in the codebase.
- Run `flutter analyze && flutter test` after code changes.
- Use Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`) and only commit/push when explicitly asked.
