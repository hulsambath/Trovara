---
name: trovara-ui
description: Build or review a Trovara Flutter screen, theme change or bilingual layout. Use for rendered UI and widget behavior.
---

Run `python3 scripts/agent.py context ui` from the repository root. Pick the nearest sibling screen and follow its route and provider setup. Keep the change local unless the request concerns a shared primitive.

- For a new screen, use the file layout in `lib/views/CLAUDE.md`. Put actions on the ViewModel. Preserve existing Patrol keys and add stable keys to new controls.
- For a visual change, read `docs/style_guide/UI_Design_System_Rules.md`. Compare the same state before and after. Exercise the longest Khmer label on a narrow viewport and check dark mode with increased text size.
- When pumping ViewModelProvider in isolation, include its InAppUpdateProvider ancestor or reuse a neighboring harness. Check the relevant loading, empty, populated and error states.
- For changed copy run `python3 scripts/agent.py i18n`. Report which combinations were rendered and any that remain unverified.
