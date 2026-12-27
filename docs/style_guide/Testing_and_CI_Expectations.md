# Focused checks

Run from the repository root with the Flutter version in `.tool-versions`. Use `flutter pub get` for initial setup. Replace example paths with the files affected.

| Change | Example check |
| --- | --- |
| Dart source | `dart format --output=none --set-exit-if-changed lib/views/notes/notes_view.dart` and `flutter analyze --no-pub` |
| Import or persistence | `flutter test --no-pub patrol_test/core/import/converters/round_trip_test.dart` or a focused repository test using an isolated store |
| Chat | `flutter test --no-pub patrol_test/core/services/rag_service_test.dart` |
| Screen | `flutter test --no-pub test/views/chat/chat_view_model_test.dart` plus a widget test for rendering |
| Copy | `python3 scripts/agent.py i18n` and inspect English and Khmer rendering |
| Agent guides or commands | `python3 scripts/agent.py check` |
| Device flow | `./scripts/patrol_test.sh --target patrol_test/e2e/note_crud_test.dart` with Patrol CLI and a disposable staging test profile |

For shared changes expand to `flutter test --no-pub test` and relevant host suites under `patrol_test/core` and `patrol_test/views`. Device E2E runs separately. Check the relevant workflow in `.github/workflows/` for CI coverage. Preserve exit codes and distinguish local tests, device evidence and remote CI.
