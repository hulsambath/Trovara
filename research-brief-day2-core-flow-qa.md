# Trovara Research Brief — Day 2: Core-flow QA

**Phase:** Day 2 — Core-flow QA · **Date:** 2026-07-12 · **Owner:** Sambath

_Earliest phase with unchecked items. Day 1 (Stabilize) is fully checked. Four Day-2 tasks remain unchecked: QA editor formatting, QA AI chat over notes, QA Google Drive sync, and test large note set + fresh empty install. This brief breaks each into concrete sub-steps with tool/approach options and a recommendation tuned to Trovara's local-first + Khmer + solo-dev reality._

Guiding principle for the whole day: you have a 3–7 day window and one pair of hands. Automate the regression-prone, silent-failure paths (import/serialization round-trips, retrieval quality, sync merges); manual-test the visual/subjective ones (formatting rendering, Khmer glyphs, empty states). Don't build test infrastructure you'll throw away after launch.

---

## Task 1 — QA editor formatting

The editor is flutter_quill over the Quill Delta format. The real risk isn't "does bold look bold" — it's that formatting survives the round-trips that Trovara puts it through: **type → Delta → ObjectBox → Markdown export → import back → embed for RAG**. A dropped attribute here becomes silent data loss.

**Sub-steps**
1. Verify each format renders and toggles on-device (bold, italic, underline, strike, headings, lists, checkboxes, code block, quote, links, indent).
2. Round-trip test: Delta → your `MarkdownToQuillConverter` → Delta, asserting no attribute loss (this is your `markdown_to_quill_test.dart` surface).
3. Edge cases: mixed Khmer+English runs inside one formatted span, nested lists, empty formatted blocks, very long lines.
4. Undo/redo and cursor/selection behavior after applying formats.

**Options for the automated layer**

- **`flutter_quill_test` package** — provides `WidgetTester` extensions (`quillEnterText`, `quillMoveCursorTo`, `quillExpandSelectionTo`, `quillReplaceText`). *Pro:* purpose-built, drives the actual editor widget. *Con:* the maintainers themselves note test support is "limited," so it won't cover every attribute path. ([pub.dev](https://pub.dev/packages/flutter_quill_test), [flutter_quill](https://pub.dev/packages/flutter_quill))
- **Pure Delta/Markdown round-trip unit tests (patrol_test)** — assert on the Document/Delta JSON directly, no widget. *Pro:* fast, deterministic, catches the actual data-loss risk, fits your existing `patrol_test/core/import/converters/` suite. *Con:* doesn't prove the pixels render correctly.
- **Golden (screenshot) tests** — snapshot the rendered editor. *Pro:* catches visual regressions incl. Khmer glyphs. *Con:* brittle across OS/font versions, high maintenance for a solo dev in a launch sprint; there's no established golden-test recipe for flutter_quill. ([Medium — flutter_quill testing overview](https://himanshu-agarwal.medium.com/flutter-quill-the-ultimate-rich-text-editor-for-your-flutter-apps-5ce1c5dace49))

**Best practice / pitfall:** the common failure is treating "renders correctly" and "serializes correctly" as the same test. They're not — bold can display fine yet be dropped on Markdown export. Test the serialization boundary explicitly.

**Recommendation:** Two-layer. Put the weight on **Delta↔Markdown round-trip unit tests** (extend the converter suite you already have — it's cheap regression insurance against import/export data loss, your #1 stated risk) and do a **scripted 15-minute manual pass** on device for the visual/rendering checks including Khmer-in-formatted-spans. Add a couple of `flutter_quill_test` widget tests for the highest-traffic actions (bold, checklist, heading) but **skip golden tests** — the maintenance cost isn't worth it before launch.

---

## Task 2 — QA AI chat over notes (RAG)

This is Trovara's wedge, so "it gave a plausible answer once" is not QA. The failure modes are retrieval (wrong/no chunks surfaced) and generation (model ignores or fabricates around correct context) — and they need to be diagnosed separately.

**Sub-steps**
1. Build a small **golden Q&A set** from real notes: factual (answer in one note), synthesis (spans multiple notes), ambiguous, and "not in my notes" (must refuse, not hallucinate).
2. Evaluate **retrieval** separately from **generation** — for each question, know which note(s) should be retrieved and check hit rate.
3. Test grounding/refusal: does it say "I don't know" when the answer isn't in the corpus?
4. Verify cost/latency and provider fallback (Gemini→OpenAI→OpenRouter) — your stated risk item — including a cold first-query after fresh indexing.
5. Khmer-specific: does retrieval work when the note is Khmer and the question is Khmer (and cross-language EN question → KH note)?

**Options**

- **RAGAS / ARES-style framework** — automated faithfulness, answer-relevance, context-precision/recall metrics. *Pro:* rigorous, industry-standard. *Con:* Python-centric, adds an LLM-as-judge dependency and cost, and is overkill to wire up mid-sprint for a Dart app. ([Braintrust — RAG evaluation](https://www.braintrust.dev/articles/what-is-rag-evaluation), [How to evaluate your RAG system](https://dev.to/kuldeep_paul/how-to-evaluate-your-rag-system-a-complete-guide-to-metrics-methods-and-best-practices-18ne))
- **Hand-curated golden set + manual scoring** — 30–50 questions (a solo-dev-appropriate size; 80–100 is the fuller target) with known correct source notes, scored by hand on retrieval hit + answer quality. *Pro:* fast to stand up, no new infra, doubles as a regression checklist and as demo material. *Con:* manual, subjective, doesn't scale. ([Braintrust — RAG metrics](https://www.braintrust.dev/articles/rag-evaluation-metrics))
- **Separate-the-spans debugging** — log retrieved chunk IDs + scores next to the final answer so you can see whether a bad answer was a retrieval miss or a generation miss. *Pro:* pinpoints the bottleneck; cheap (just logging). *Con:* a diagnostic aid, not a pass/fail metric on its own.

**Best practice / pitfall:** include "the answer is not in the notes" cases explicitly — offline eval sets that omit them miss the most damaging failure (confident hallucination), which is exactly the trust-killer for a privacy/own-your-notes product. Always separate retrieval scoring from generation scoring.

**Recommendation:** Build a **~30-question hand-curated golden set** stored as a JSON/markdown fixture in the repo (covering factual, multi-note, ambiguous, not-in-corpus, and at least 5 Khmer + 2 cross-language cases). Add **retrieval logging** (chunk IDs + cosine scores) so misses are diagnosable. Score manually this sprint. Skip RAGAS/ARES for launch — note it as a post-launch automation candidate. Separately, run a **latency/cost/fallback check**: force each provider path and record first-query-after-index latency against your token budgets.

---

## Task 3 — QA Google Drive sync

Bidirectional sync is where silent corruption and lost edits live. Trovara syncs to the *user's own* Drive, so the merge logic and interruption handling are yours to prove.

**Sub-steps**
1. Happy path: edit on device A → syncs up → pulls down on device B (or fresh reinstall restoring from Drive).
2. Conflict: same note edited on two devices while offline, then both sync — verify the resolution rule (last-write-wins vs. merge) behaves as designed and doesn't silently drop the loser without trace.
3. Interruption resilience: kill network mid-sync, airplane mode, app backgrounded/killed during upload — confirm no partial/corrupt state and that it recovers on next sync.
4. Auth edge: expired/revoked Drive token, silent sign-in restore on cold start.

**Options for simulating bad networks**

- **Charles Proxy / Xcode Network Link Conditioner / Android Studio Network Profiler** — throttle, drop, and interrupt connections. *Pro:* realistic, controls exactly when the failure lands. *Con:* manual setup per scenario. ([Wezom — Mobile app testing best practices 2025](https://wezom.com/blog/mobile-app-testing-best-practices-in-2025-how-to-deliver-quality-apps))
- **Emulator/simulator offline + throttle modes** — quick toggle for offline journeys. *Pro:* zero setup, fast iteration. *Con:* misses real-radio behavior (flaky handoff, partial packets); emulators alone are insufficient. ([DEV — Offline-first sync & conflict resolution](https://dev.to/odunayo_dada/offline-first-mobile-app-architecture-syncing-caching-and-conflict-resolution-518n))
- **Real two-device manual test** — the actual user scenario. *Pro:* only way to truly validate cross-device merge. *Con:* needs two devices and is slow to repeat.

**Conflict-strategy note:** the mobile-standard default is **last-write-wins with timestamp metadata** (simplest, predictable); three-way merge and CRDTs are more robust but far heavier to build/verify and are overkill for single-user, few-device note sync in a launch sprint. Whatever you use, the pitfall is a conflict silently discarding an edit — make the losing version recoverable (keep a copy / log it) so a user never loses a note without a trail. ([DEV — offline-first architecture](https://dev.to/odunayo_dada/offline-first-mobile-app-architecture-syncing-caching-and-conflict-resolution-518n), [Android Developers — offline-first](https://developer.android.com/topic/architecture/data-layer/offline-first))

**Best practice / pitfall:** test on **real devices, not just emulators**, and script the interruption cases rather than hoping to hit them by chance. The scariest bug class is "partial upload → corrupt remote state," so explicitly kill the app mid-upload.

**Recommendation:** Manual, checklist-driven this sprint — automated sync E2E is expensive and low-ROI before launch. Run a **fixed scenario checklist** (happy path, offline-edit-both-sides conflict, mid-sync network kill, token expiry) using **Network Link Conditioner (iOS) + emulator offline toggle (Android)** for interruptions, and do the **conflict case on two real devices** since that's the one emulators can't fake. Confirm your resolution rule is documented and that the losing edit is recoverable. This directly retires your "import/data loss" and gives confidence on the Drive risk.

---

## Task 4 — Test large note set + fresh empty install

Two opposite ends of the experience: the power user with thousands of notes, and the brand-new user with zero. Both are first-impression moments.

**Sub-steps**
1. Generate a large synthetic library (e.g. 1k–5k notes, mixed EN/KH, varied lengths) via a seed script — reuse your import adapters or a debug seeder.
2. Measure list scroll (frame build/raster times), search latency, embedding/indexing time for the whole library, and first-AI-query latency on a cold index.
3. Fresh empty install: first-run flow, empty states, and that indexing/permissions/Drive sign-in all behave from zero.
4. Memory/battery sanity on a mid-range (not flagship) Android device.

**Options for measuring performance**

- **`integration_test` + `traceAction()` / `IntegrationTestWidgetsFlutterBinding`** — records a Timeline with skipped frames, slowest build times, etc.; fits your existing Patrol/integration_test setup. *Pro:* automatable, repeatable, CI-friendly numbers. *Con:* some setup; needs a device/emulator. ([Flutter docs — measure performance with an integration test](https://docs.flutter.dev/cookbook/testing/integration/profiling))
- **DevTools performance/profile-mode manual profiling** — watch the frame chart while scrolling. *Pro:* immediate visual diagnosis of jank, zero test code. *Con:* manual, not regression-proof. ([Flutter docs — UI performance](https://docs.flutter.dev/perf/ui-performance))
- **ObjectBox's own benchmark harness** as a reference — `objectbox-dart-performance`. *Pro:* isolates whether a slowdown is DB or UI. *Con:* benchmarks the DB in isolation, not your real screens. ([objectbox-dart-performance](https://github.com/objectbox/objectbox-dart-performance), [objectbox pub.dev](https://pub.dev/packages/objectbox))

**Best practice / pitfall:** the frame budget is **~16 ms (60 Hz) and just 8–11 ms on the 90/120 Hz screens now common** — profile on a *mid-range* device, not your dev flagship, or you'll ship jank you never saw. The usual culprit is list rendering: make sure the notes list is `ListView.builder`/`SliverList` (lazy), not a mapped column, and that list items aren't doing heavy per-item layout. Always profile in **profile mode**, never debug. ([Startup House — Flutter performance 2026](https://startup-house.com/blog/flutter-app-performance), [Medium — optimizing Flutter 2025](https://medium.com/@chandru1918g/optimizing-flutter-app-performance-in-2025-a-developers-guide-c2c32e6f9f21))

**Recommendation:** Write a **one-off seed script** to generate ~2–3k mixed EN/KH notes (throwaway, debug-only). Do a **manual DevTools profile-mode pass** on a mid-range Android for scroll + search + indexing — that's the fastest signal. If any screen janks, capture a repeatable number with **one `integration_test` + `traceAction()`** on just that screen so you can confirm the fix. Watch **indexing/embedding time** specifically (it's your "performance cliff" risk and gates first-AI-query latency). Run the **fresh-empty-install** pass separately and cold, checking every empty state and first-run permission/sign-in — this also front-loads the Day 3 empty-states and first-run work.

---

## Decisions to make

- [ ] **Editor tests:** confirm the two-layer plan — converter round-trip unit tests + scripted manual visual pass, and explicitly decide to **skip golden tests** for launch. (Recommended: yes.)
- [ ] **RAG eval:** approve the **~30-question hand-curated golden set** approach (incl. Khmer + not-in-corpus cases) and **defer RAGAS/ARES** to post-launch. Decide where the fixture lives in the repo.
- [ ] **RAG diagnostics:** decide to add **retrieval logging** (chunk IDs + scores) now vs. after launch.
- [ ] **Sync conflict rule:** confirm your resolution strategy (**last-write-wins** recommended) and the requirement that **losing edits stay recoverable**. Decide if two-device manual testing is feasible this sprint or if you note it as a gap.
- [ ] **Perf testing depth:** approve **manual DevTools profiling first, `integration_test`+`traceAction` only where something janks**, on a **mid-range Android** target device — name the device.
- [ ] **Seed data:** approve building a throwaway **~2–3k-note seed script**; decide the note count and EN/KH mix.
- [ ] **Sequencing:** fold the **fresh-install/empty-state** pass into Day 2 (as scoped) or let it bleed into Day 3's empty-states task.

---

### Sources
- [flutter_quill_test — pub.dev](https://pub.dev/packages/flutter_quill_test)
- [flutter_quill — pub.dev](https://pub.dev/packages/flutter_quill)
- [Flutter Quill testing overview — Medium](https://himanshu-agarwal.medium.com/flutter-quill-the-ultimate-rich-text-editor-for-your-flutter-apps-5ce1c5dace49)
- [What is RAG evaluation? — Braintrust](https://www.braintrust.dev/articles/what-is-rag-evaluation)
- [RAG evaluation metrics — Braintrust](https://www.braintrust.dev/articles/rag-evaluation-metrics)
- [How to evaluate your RAG system — DEV](https://dev.to/kuldeep_paul/how-to-evaluate-your-rag-system-a-complete-guide-to-metrics-methods-and-best-practices-18ne)
- [Offline-first sync, caching & conflict resolution — DEV](https://dev.to/odunayo_dada/offline-first-mobile-app-architecture-syncing-caching-and-conflict-resolution-518n)
- [Build an offline-first app — Android Developers](https://developer.android.com/topic/architecture/data-layer/offline-first)
- [Mobile app testing best practices 2025 — Wezom](https://wezom.com/blog/mobile-app-testing-best-practices-in-2025-how-to-deliver-quality-apps)
- [Measure performance with an integration test — Flutter docs](https://docs.flutter.dev/cookbook/testing/integration/profiling)
- [Flutter UI performance profiling — Flutter docs](https://docs.flutter.dev/perf/ui-performance)
- [objectbox-dart-performance — GitHub](https://github.com/objectbox/objectbox-dart-performance)
- [Flutter app performance 2026 — Startup House](https://startup-house.com/blog/flutter-app-performance)
- [Optimizing Flutter app performance in 2025 — Medium](https://medium.com/@chandru1918g/optimizing-flutter-app-performance-in-2025-a-developers-guide-c2c32e6f9f21)
