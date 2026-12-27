# Trovara Dart standards

- Use the Flutter pin in `.tool-versions` and formatting in `analysis_options.yaml` (120 columns). Prefer single quotes, const constructors, explicit types at boundaries and typed errors. Use snake_case filenames, UpperCamelCase types and lowerCamelCase members.
- Keep one primary class per file and stay within 300 lines. Use [extraction recipes](File_Organization_Rules.md) when a change would cross the limit. Keep feature helpers private until another feature needs them.
- Follow [Provider MVVM](State_Management_Rules.md). Wire services and repository implementations in `lib/core/di/service_locator.dart`. Depend on repository interfaces. Keep ObjectBox and BuildContext out of each other's layers.
- Edit entity sources under `lib/models/`. Run `./scripts/build_runner.sh` after schema changes. Review generated UID and migration changes for data loss. Never hand-edit generated Dart or `lib/objectbox-model.json`.
- Use the project logger with sanitized diagnostics. Keep note text, prompts, credentials and personal identifiers out of logs.
- For screens use the [view layout](Views_Style_Guide.md) and [design system](UI_Design_System_Rules.md). Cover changed behavior with a focused regression test.
