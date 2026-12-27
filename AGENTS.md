# Trovara

Trovara is a local-first Flutter notebook. People write or import rich notes, organize them, find them through search or cited chat, and optionally sync through Google Drive. Protect offline editing, account boundaries and recoverability. See [project direction](docs/project-direction.md) for planning only.

## Keep each task small

1. Run `git status -sb`. Identify the requested behavior, its owner and one test that could disprove the fix. Preserve unrelated edits. Get confirmation before destructive commands, including delete, remove and reset.
2. Run `python3 scripts/agent.py context <topic>` for one of `ui`, `notes`, `import`, `sync`, `ai`, `pro` or `core`. Start with the relevant entry point and nearest test. Read applicable local CLAUDE.md rules along the edited path. Expand only to resolve a named dependency, failing test or requested cross-feature effect.
3. Skip archived plans, research, generated code, build output and unrelated guides by default. Search symbols within the owning folder. Verify historical claims against this branch. Never print config secrets, user notes or tokens.
4. Keep changes reviewable. Avoid unrelated formatting, dependency churn and broad refactors. Use staging for local runs. Release and production actions require an explicit request.

## Code and verification

- Follow [Dart standards](docs/style_guide/Coding_Standards_for_AI.md). Views render, ViewModels coordinate, services own domain logic, repositories persist. Use ServiceLocator for wiring.
- UI uses Material 3 theme roles, Lucide icons and English/Khmer translations. Run `python3 scripts/agent.py i18n` for copy changes.
- Load only the matching skill when useful. `$trovara-ui` covers screens, `$trovara-sync` covers note identity and Drive, `$trovara-retrieval` covers AI evidence and citations. Claude commands live in `.claude/commands/`.
- Follow [focused checks](docs/style_guide/Testing_and_CI_Expectations.md). Review status, staged and unstaged diffs and new files. Finish with a summary of results and skipped checks, then a change review with risks.
