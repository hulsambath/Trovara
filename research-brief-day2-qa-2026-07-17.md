# Trovara Research Brief — Day 2: Core-flow QA — Friday, July 17, 2026

**Phase:** Day 2 is the earliest phase with unchecked items. Remaining: QA editor formatting · QA AI chat over notes · QA Google Drive sync · Test large note set + fresh empty install. (Sources: [Trovara Launch page](https://app.notion.com/p/39412ececab4817eb90bfa33900f118a))

---

## Task 1 — QA editor formatting (flutter_quill)

### 1a. Run a manual formatting matrix on-device
Test every toolbar action × create/edit/reopen: bold, italic, headers, lists, checklists, links, indent, undo/redo — in both EN and KM text.

- **Option A — Ad-hoc tapping.** Pro: zero setup. Con: no record of what was covered; misses regressions.
- **Option B — Written checklist matrix (format × action × language).** Pro: repeatable on Day 4 real-device pass; ~1hr to build. Con: manual time each run.
- **Recommendation:** B. A one-page matrix is the cheapest artifact that survives to Day 4's re-verify. Solo-dev context: you'll run this at least twice more before launch.

**Pitfall:** flutter_quill has documented mobile copy/paste formatting corruption ([issue #1704](https://github.com/singerdmx/flutter-quill/issues/1704)) and platform exceptions on some inits ([issue #2584](https://github.com/singerdmx/flutter-quill/issues/2584)). Explicitly test paste-from-Notion/Obsidian-imported notes and paste-from-clipboard, not just typed input. Check the [changelog](https://pub.dev/packages/flutter_quill/changelog) for fixes landed since your pinned version — but do **not** upgrade the package mid-sprint unless a P0 forces it.

### 1b. Add automated formatting regression tests
- **Option A — [flutter_quill_test](https://pub.dev/packages/flutter_quill_test)** (`quillEnterText`, `quillMoveCursorTo`, etc.). Pro: purpose-built tester extensions; fits your existing `patrol_test/` no-emulator setup. Con: testing support is officially "limited."
- **Option B — Delta-level unit tests** (assert on `Document.toDelta()` after controller ops, no widget pumping). Pro: fast, stable, no rendering flake. Con: doesn't catch visual/toolbar bugs.
- **Option C — Golden tests of rendered editor.** Pro: catches visual regressions incl. Khmer rendering. Con: brittle across font/platform; poor ROI in a 7-day sprint.
- **Recommendation:** B for the core delta invariants (your import pipeline already ends in Quill deltas — reuse `markdown_to_quill_test` patterns), plus a couple of A-style widget tests for toolbar toggles. Skip C.

### 1c. Verify Khmer text inside the editor specifically
Flutter has a track record of Khmer-specific bugs: overflow/cropping ([#33745](https://github.com/flutter/flutter/issues/33745)), text escaping widget bounds ([#41086](https://github.com/flutter/flutter/issues/41086)), vertical misalignment with Latin ([#120862](https://github.com/flutter/flutter/issues/120862)), and font-weight anomalies on newer Flutter ([#157154](https://github.com/flutter/flutter/issues/157154)), including 2025 reports of weak rendering on Pixel-class devices ([#175702](https://github.com/flutter/flutter/issues/175702)).

- **Test:** long Khmer paragraphs (wrapping), mixed KM/EN lines, Khmer inside bold/headers/lists, tall cluster stacks (e.g. ស្ត្រី, ហ្វ្រង្ក).
- **Pitfall:** emulator ≠ device for Khmer font rendering (per #175702). Day 2 simulator pass is fine, but flag anything suspicious for the Day 4 physical-device pass — don't sign off Khmer rendering on emulator alone.
- **Recommendation:** fold Khmer cases into the 1a matrix rather than a separate pass; this also pre-loads Day 3's "verify Khmer parity + on-device rendering" task.

---

## Task 2 — QA AI chat over notes (RAG pipeline)

### 2a. Build a small golden question set
- **Option A — 15–30 hand-written Q&A pairs** over a known seed corpus: question, note(s) that should be retrieved, expected answer behavior. Pro: 2025-26 guidance says ~30 examples is the floor for directionally useful signal ([Maxim RAG guide](https://www.getmaxim.ai/articles/rag-evaluation-a-complete-guide-for-2025/), [RAG eval checklist](https://dev.to/jackm-singularity/rag-evaluation-checklist-for-ai-saas-catch-bad-answers-before-users-do-3hlo)). Con: an hour of writing.
- **Option B — LLM-generated questions from your notes.** Pro: fast. Con: tends toward questions the retriever trivially answers; skews optimistic.
- **Recommendation:** A, seeded across all three import sources (Obsidian/Notion/Storypad corpora) + Khmer-language questions + questions whose answer spans 2+ notes. Save it as a fixture — it becomes your regression set for Day 4 perf and Day 6-7 hotfixes.

### 2b. Manually judge faithfulness + retrieval
For each golden question check: (1) did the right notes get retrieved (DocumentResolver output), (2) is every claim in the answer supported by retrieved chunks, (3) does it refuse gracefully when nothing relevant exists. Faithfulness first — hallucination over the user's *own notes* is the trust-killer for your privacy positioning ([Confident AI metrics](https://www.confident-ai.com/blog/rag-evaluation-metrics-answer-relevancy-faithfulness-and-more)).

- **Option A — Manual scoring in a spreadsheet.** Pro: zero infra; enough for 30 questions. Con: subjective, one-shot.
- **Option B — [Ragas](https://qaskills.sh/blog/deepeval-vs-ragas-rag-evaluation-2026)/[DeepEval](https://genai.qa/blog/deepeval-vs-ragas/) scripted eval.** Pro: repeatable metrics, CI-gateable. Con: Python-side harness against a Dart pipeline = a day of plumbing you don't have.
- **Recommendation:** A for this sprint. B is a good post-launch investment; note it and move on.

### 2c. Test failure modes and fallback paths
Concrete cases: empty library (no embeddings), query with zero relevant notes, very long note exceeding token budget (PromptBuilderService clipping), Khmer query → Khmer answer, provider fallback (Gemini key removed → OpenAI → OpenRouter), airplane mode mid-stream, rapid successive queries.

- **Pitfall:** the Gemini→OpenAI→OpenRouter selection happens at ServiceLocator init — test that a *misconfigured* key fails loudly and early, not with a silent dead chat. This doubles as the "Top risks: verify AI cost/latency" item.
- **Recommendation:** run the fallback matrix via `--dart-define` variations of `./scripts/run_app.sh`; log token counts per query while you're in there to sanity-check cost.

---

## Task 3 — QA Google Drive sync

### 3a. Happy-path bidirectional sync
Two installs (simulator + device, or two simulators) on one Google account: create/edit/delete on A → verify on B, and reverse. Include chat history (chat_drive_sync_service) — it's a separate sync path and easy to forget.

### 3b. Conflict + offline scenarios
Edit the same note on both devices while offline, reconnect both — the classic conflict generator ([CloudFuze on offline Drive issues](https://www.cloudfuze.com/google-drive-offline-access-and-upload-issues/)).

- **Option A — Last-write-wins verification.** Pro: quick — just confirm whatever your service does is deterministic and never *loses* the losing version silently. Con: data loss risk stays.
- **Option B — Duplicate-on-conflict check.** If the service keeps both versions, verify both survive and the UI shows something sane.
- **Recommendation:** don't build new conflict handling in the sprint — determine which behavior you currently have, verify it never destroys data (this is Top-risk "import data loss"'s sibling), and document the behavior for the store-listing privacy/FAQ text.

### 3c. Auth lifecycle
Test: token refresh after expiry, user revokes access mid-session, silent sign-in restore after app kill, sign-out → re-sign-in ([Google's OAuth troubleshooting](https://developers.google.com/workspace/drive/api/troubleshoot-authentication-authorization), [OAuth mobile QA patterns](https://yrkan.com/blog/oauth-jwt-mobile-testing/)).

- **Pitfall (high-value):** if your Google Cloud OAuth consent screen is still in **Testing** status, refresh tokens expire after **7 days** ([best practices](https://developers.google.com/identity/protocols/oauth2/resources/best-practices)) — real users would be forcibly signed out weekly. Check the console **today**; publishing/verification can take days and you submit to stores on Day 5. This is arguably the single most important finding in this brief.
- **Recommendation:** verify consent-screen publishing status first, then run the revoke/restore cases. Simulate expiry by revoking at [myaccount.google.com/permissions](https://myaccount.google.com/permissions) rather than waiting.

---

## Task 4 — Large note set + fresh empty install

### 4a. Generate a large seed corpus
- **Option A — [faker](https://pub.dev/packages/faker) / [faker_dart](https://pub.dev/packages/faker_dart)** script writing straight into ObjectBox. Pro: 5-min setup, seedable = reproducible. Con: lorem text only, no Khmer.
- **Option B — [smart_faker](https://pub.dev/packages/smart_faker)** with i18n support + schema generation. Pro: closer-to-real multilingual data. Con: still unlikely to have quality Khmer.
- **Option C — Script that duplicates/permutes your real Obsidian vault export + hand-made Khmer notes.** Pro: realistic deltas, real Khmer, exercises the import path at scale simultaneously. Con: small script to write.
- **Recommendation:** C, targeting ~500–1,000 notes incl. a few very large ones (50k+ chars) and ~10% Khmer. Feeding it through the import adapters kills two birds: scale test + adapter stress test (Top-risk #1).

### 4b. Measure performance properly
- **Option A — `integration_test` + `traceAction()`** timeline capture for list scroll ([Flutter cookbook](https://docs.flutter.dev/cookbook/testing/integration/profiling)). Pro: scripted, repeatable numbers for Day 4 comparison. Con: setup time.
- **Option B — DevTools Performance view, manual profile-mode session** ([DevTools guide](https://docs.flutter.dev/tools/devtools/performance)). Pro: immediate; frame-analysis tab points at causes. Con: not repeatable.
- **Recommendation:** B today (find cliffs), A only if you find jank worth tracking. **Always `--profile` mode** — debug-mode numbers are meaningless ([UI performance docs](https://docs.flutter.dev/perf/ui-performance)). Budget: 16ms/frame. Also time: embedding indexing of the full corpus (watch API cost — SHA-256 skip logic should make re-index near-free; verify it does), and first-AI-query latency at 1,000 notes.

### 4c. Fresh empty install
Delete app (not just data) → cold start → check: no crash on empty ObjectBox store, sensible empty states (feeds Day 3 task), first-run without Google sign-in, then import-as-first-action. On Android: `adb shell pm clear` for quick data-only resets between runs; full uninstall for the true first-run.

- **Pitfall:** silent Google Drive session restore on startup (initializer step 5) must fail gracefully on a machine that has never signed in — a hang here blocks cold start, which is a Day 4 release criterion.

---

## Decisions to make

- [ ] **Editor tests:** delta-level unit tests + flutter_quill_test widget tests (recommended) — or manual-only for the sprint?
- [ ] **Golden question set:** hand-write ~20–30 incl. Khmer + multi-note questions (recommended) — how many, and where to store the fixture?
- [ ] **Sync conflict policy:** confirm current behavior (LWW vs duplicate) and accept it for v1 — or is any data-loss finding a launch blocker?
- [ ] **⚠️ OAuth consent screen:** check Testing vs Published status today — this gates Day 5 submission.
- [ ] **Seed corpus:** permuted-real-vault script at ~1,000 notes via import adapters (recommended) — or quick faker lorem?
- [ ] **Perf tooling:** manual DevTools profile-mode today, scripted `traceAction` only if jank found (recommended)?
- [ ] **Defer:** Ragas/DeepEval harness and any flutter_quill upgrade → post-launch backlog.

*Notes: Notion connector worked; all research via WebSearch (2025–2026 sources favored). No write actions taken — the launch page was left untouched.*
