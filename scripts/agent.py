"""Read-only Trovara context and validation commands. Requires Python 3.8+."""

import argparse
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
TOPICS = {
    "ui": (
        "lib/views/CLAUDE.md", "docs/style_guide/UI_Design_System_Rules.md",
        "lib/core/theme/theme_config.dart", "lib/widgets/trovara_card.dart", "test/widgets",
    ),
    "notes": (
        "lib/views/notes/note/note_view_model.dart", "lib/core/services/notes/note_service.dart",
        "lib/core/repository/interfaces/note_repository.dart", "patrol_test/e2e/note_crud_test.dart",
    ),
    "import": (
        "lib/core/import/adapters", "lib/core/import/converters",
        "lib/core/services/notes/note_import_from_adapter.dart", "patrol_test/core/import",
    ),
    "sync": (
        "lib/core/services/sync/google_drive_sync_service.dart", "lib/core/services/notes/note_merge_engine.dart",
        "lib/core/services/notes/note_tombstone_registry.dart", "lib/core/services/chat/chat_drive_sync_service.dart",
        "patrol_test/core/services/drive_note_sync_test.dart",
    ),
    "ai": (
        "lib/core/services/ai/CLAUDE.md", "lib/core/services/ai/rag_service.dart",
        "lib/core/services/ai/rag_retriever.dart", "lib/views/chat/chat_view_model.dart",
        "patrol_test/core/services/rag_service_test.dart",
    ),
    "pro": (
        "lib/views/pro/paywall_view_model.dart", "lib/core/services/pro/pro_access_service.dart",
        "lib/core/services/billing/i_billing_service.dart", "patrol_test/core/services/pro/pro_access_service_test.dart",
    ),
    "core": (
        "lib/core/CLAUDE.md", "lib/core/di/service_locator.dart", "lib/core/repository/interfaces",
        "lib/core/repository/implementations", "test/core",
    ),
}


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate translation key {key}")
        result[key] = value
    return result


def leaves(value, path=()):
    if isinstance(value, dict) and value:
        for key, child in value.items():
            yield from leaves(child, path + (key,))
    elif isinstance(value, str) and path:
        yield path, sorted(re.findall(r"\{\w*\}", value))
    else:
        raise ValueError(f"Expected translation text at {'.'.join(path)}")


def translations():
    def load(locale):
        file = ROOT / f"assets/translations/{locale}.json"
        return dict(leaves(json.loads(file.read_text(encoding="utf-8"), object_pairs_hook=unique_keys)))

    en, km = load("en"), load("km")
    print(f"English {len(en)} keys, Khmer {len(km)} keys")
    for key in sorted(en.keys() | km.keys()):
        if en.get(key) != km.get(key):
            reason = "missing in en" if key not in en else "missing in km" if key not in km else "placeholder mismatch"
            print(f"{'.'.join(key)} — {reason}")
    return en == km


def check():
    paths = {path for group in TOPICS.values() for path in group}
    for skill in ("ui", "sync", "retrieval"):
        paths.add(f".agents/skills/trovara-{skill}/SKILL.md")
    for guide in ["AGENTS.md", *[str(p.relative_to(ROOT)) for p in (ROOT / "docs/style_guide").glob("*.md")]]:
        for link in re.findall(r"\]\(([^)#]+)", (ROOT / guide).read_text(encoding="utf-8")):
            if "://" not in link:
                paths.add(str(Path(guide).parent / link))
    missing = sorted(path for path in paths if not (ROOT / path).exists())
    for path in missing:
        print(f"Missing {path}")
    print(f"Checked {len(TOPICS)} topics and {len(paths)} paths")
    return not missing


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    context = commands.add_parser("context", help="List entry points for one task")
    context.add_argument("topic", choices=TOPICS)
    commands.add_parser("check", help="Check topic paths, skill files and local guide links")
    commands.add_parser("i18n", help="Compare nested translation keys and brace placeholders")
    args = parser.parse_args()
    if args.command == "context":
        print(*TOPICS[args.topic], sep="\n")
        return 0
    return 0 if (check() if args.command == "check" else translations()) else 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, OSError) as error:
        sys.exit(str(error))
