# Trovara interface

Keep the note or answer visually dominant. Use a clear title, quieter metadata and one obvious primary action. Match the neighboring screen before introducing a new pattern.

- **Color.** ThemeConfig builds light and dark Material 3 schemes from ConfigConstants.brandColor. Consume Theme.of(context).colorScheme. Pair surface with onSurface, use onSurfaceVariant for metadata, primary with onPrimary for emphasis and error for failures. Give errors a text cue.
- **Typography.** AppTypography applies Garet centrally. Use textTheme roles such as titleMedium, bodyMedium and labelSmall. Let Khmer glyphs and scaled text determine line height. Avoid fixed-height text boxes.
- **Components.** Keep the compact, start-aligned app bar and borderless inputs from ThemeConfig. Reuse TrovaraCard for grouped content with its existing surfaceContainerLow, 12 px radius and themed shadow. Avoid nesting cards. Use LucideIcons and localized tooltips for icon actions.
- **Layout.** Default to 4, 8, 16 and 24 logical pixels for related details, small gaps, page padding and section breaks. Adapt with constraints, Flexible and Wrap. Preserve touch targets and keyboard access.
- **Copy.** Use easy_localization with matching nested keys and placeholders in en.json and km.json. Check long labels, empty states, loading, failures and recovery actions. Key parity cannot establish translation quality.
- **Scope.** Shared theme changes belong in `lib/core/theme/`. Verify both brightness modes and inspect another screen using the changed role. Keep feature-only changes in the feature.
