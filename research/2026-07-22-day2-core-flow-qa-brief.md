# Trovara Research Brief — Day 2: Core-flow QA — 2026-07-22

**Phase found:** Day 2 is the earliest phase with unchecked items. Done already: note CRUD QA (iOS sim, HUL-15), import adapters (121 tests green). Remaining: **editor formatting QA, AI chat QA, Drive sync QA, large-set + fresh-install testing**.

---

## Task 1 — QA editor formatting (flutter_quill)

### Sub-step 1.1: Build a formatting test matrix
Every toolbar action × (apply, remove, combine, persist-reload): bold/italic/underline/strike, headers, lists (incl. nested), checklists, links, code blocks, quotes, indent.

- **Manual checklist doc** — Pro: fast to start, catches visual issues. Con: not repeatable, decays after launch.
- **[flutter_quill_test](https://pub.dev/packages/flutter_quill_test)** (official test utils, extends WidgetTester) — Pro: automated, fits your existing `patrol_test` setup. Con: hours to write during a sprint.
- **Hybrid: manual matrix now + automate top-5 formats** — Pro: sprint-realistic coverage. Con: partial automation.

**Pitfall:** paste fidelity — complex styles (nested lists, tables) are known to lose fidelity when pasted in flutter_quill. Test paste-from-Notion/Obsidian-import content specifically, since imports are your wedge.

**Recommendation: Hybrid.** Manual matrix on-device today; add `flutter_quill_test` cases only for delta round-trip (save → reload → identical delta), since silent data corruption is the launch-killing failure mode.

### Sub-step 1.2: Delta persistence round-trip
Save each formatted note, kill app, reopen, verify formatting identical. Especially test notes produced by `MarkdownToQuillConverter` (your import path) then edited then saved.

**Recommendation:** one `patrol_test` that converts a fixture markdown file → Quill delta → serialize → deserialize → compare. Cheap and permanent.

### Sub-step 1.3: Khmer text inside the editor
Type/edit/format Khmer mixed with English; delete across cluster boundaries; line wrapping.

- Khmer line-breaking is **platform-dependent and broken on Android** — Android has no OS API for Khmer break positions ([HarfBuzz discussion](https://github.com/harfbuzz/harfbuzz/discussions/5376)), and Flutter has open issues: [text overflowing its container](https://github.com/flutter/flutter/issues/41086), [overflow cropping](https://github.com/flutter/flutter/issues/33745), [vertical misalignment with Latin](https://github.com/flutter/flutter/issues/120862).
- **Options:** (a) test with bundled Noto Sans Khmer + accept OS breaking — Pro: zero work; Con: mid-syllable breaks possible on Android. (b) Insert zero-width spaces (U+200B) at word boundaries via a Khmer segmenter — Pro: correct wrapping; Con: pollutes stored text/search. (c) `softWrap` + generous padding as mitigation — Pro: hides cropping; Con: cosmetic only.

**Recommendation:** Test on a **real Android device** (this overlaps Day 4 hardware testing — do it once). If breaking is acceptable, ship; if mid-syllable breaks appear, log as known issue rather than fixing pre-launch — option (b) is a post-launch project. This is also your "Khmer rendering edge cases" risk item, so record findings.

---

## Task 2 — QA AI chat over notes (RAG pipeline)

### Sub-step 2.1: Build a small golden question set
15–25 Q/A pairs against a known note corpus (mix: exact-fact lookup, multi-note synthesis, Khmer questions, questions with NO answer in notes).

- **Hand-written goldens** — Pro: highest quality, 1–2 hrs. Con: small sample.
- **LLM-generated synthetic questions from your notes** — Pro: scale fast. Con: risk of overfitting to judge-style questions; per [2025 RAG eval guidance](https://www.getmaxim.ai/articles/complete-guide-to-rag-evaluation-metrics-methods-and-best-practices-for-2025/), mix sources.
- **Full eval framework (Braintrust/Ragas)** — Pro: metrics like NDCG, faithfulness ([Braintrust guide](https://www.braintrust.dev/articles/rag-evaluation-metrics)). Con: overkill for a solo 7-day sprint.

**Recommendation:** 20 hand-written goldens in a markdown file, run manually. Evaluate retrieval and generation **separately** — check "did VectorSearchService return the right notes" before judging the answer ([best practice](https://www.patronus.ai/llm-testing/rag-evaluation-metrics)). Include ≥5 Khmer-language questions and ≥3 "not in my notes" questions (hallucination check — critical for a privacy-positioned app).

### Sub-step 2.2: Failure-path testing
Airplane mode mid-stream, invalid/expired API key, rate-limit hit, empty note library.

**Pitfall:** Gemini free tier is **5–15 RPM, ~1,000 requests/day, resets midnight Pacific, per-project** ([pricing docs](https://ai.google.dev/gemini-api/docs/pricing)). A user importing 500 notes triggers a burst of embedding calls — verify EmbeddingService batches/throttles and that a 429 shows a friendly `tr()` message, not a crash. This also covers your "AI cost/latency" risk item: embedding cost is trivial ($0.15/1M tokens), rate limits are the real constraint.

**Recommendation:** manual on-device passes for the four failure paths + verify the Gemini→OpenAI→OpenRouter fallback chain actually fires by testing with an invalid Gemini key.

### Sub-step 2.3: Streaming UX check
Verify first-token latency feels acceptable, cancel-mid-stream works, and app backgrounding mid-stream doesn't corrupt chat history (test the Drive chat sync afterward).

---

## Task 3 — QA Google Drive sync

### Sub-step 3.1: Auth lifecycle testing
Silent restore on cold start, token expiry, sign-out/sign-in, revoked access from Google account settings.

**Pitfall — check your package version first:** `google_sign_in` v7 is a breaking rewrite (singleton + `initialize()`, `authenticate()` replaces `signIn()`, **auth and authorization are now separate steps**) ([migration guide](https://isaacadariku.medium.com/google-sign-in-flutter-migration-guide-pre-7-0-versions-to-v7-version-cdc9efd7f182)), and there's an open issue where **Drive API access breaks after upgrading to v7** ([flutter#173407](https://github.com/flutter/flutter/issues/173407)). If you're on v6.x: **pin it and don't upgrade during the sprint.** If on v7: test Drive scopes explicitly on both platforms.

### Sub-step 3.2: Conflict & interruption matrix
Edit same note on two devices; edit offline then reconnect; kill app mid-upload; sync with 0 notes vs full library.

- **Two physical devices** — Pro: real behavior. Con: needs hardware.
- **One device + Drive web UI to mutate remote state** — Pro: single device, easy to force conflicts. Con: less realistic timing.
- **Airplane-mode toggling on one device** — Pro: easiest interruption testing. Con: doesn't cover cross-device.

**Recommendation:** device + Drive web UI for conflicts, airplane mode for interruptions. Whatever your conflict policy is (likely last-write-wins), verify it **never deletes data silently** — LWW's known failure is silent overwrite of offline edits ([offline-first guide](https://developer.android.com/topic/architecture/data-layer/offline-first)); worst case for a "your data is safe" app is losing a note. If a conflict loses data, minimum viable fix is "keep both copies" rather than merge logic.

### Sub-step 3.3: Sync observability
Confirm sync status is visible/loggable during QA — a temporary debug panel or `logger` output showing queue state and last-sync result makes the matrix above verifiable instead of guesswork ([common practice](https://dev.to/odunayo_dada/offline-first-mobile-app-architecture-syncing-caching-and-conflict-resolution-518n)).

---

## Task 4 — Test large note set + fresh empty install

### Sub-step 4.1: Generate a large synthetic corpus
- **Dart script writing N markdown files → run Obsidian import adapter** — Pro: exercises import + embedding + ObjectBox in one shot, doubles as import stress test. Con: needs API budget for embeddings (or a stub).
- **Direct ObjectBox seeding via a debug-only method** — Pro: fast, no API calls. Con: skips the real import path.

**Recommendation:** the import-adapter route with ~500–1,000 notes (mix English/Khmer, some very long). It tests your wedge feature at scale and surfaces the embedding rate-limit behavior from Task 2 for free. Use a `--dart-define` flag or staging-only trigger, not shipped code.

### Sub-step 4.2: Measure, don't eyeball
- **DevTools Performance view in profile mode on a physical device** — Pro: frame times, jank source. Con: manual ([profiling guide](https://vibe-studio.ai/insights/advanced-performance-profiling-in-flutter-with-dart-devtools-cpu-and-memory)).
- **`traceAction` + `TimelineSummary` in an integration test** — Pro: repeatable numbers ([2025 best practices](https://flutterexperts.com/flutter-2025-performance-best-practices-what-has-changed-what-still-works/)). Con: setup time.

**Pitfall:** debug-mode numbers are meaningless — always **profile mode on real hardware**. Note ObjectBox HNSW vector search scales to millions of vectors with disk-backed caching ([ObjectBox docs](https://docs.objectbox.io/on-device-vector-search)), so search itself likely won't be the cliff — watch **embedding indexing time** and **notes-list scroll** (confirm `ListView.builder`, `const` widgets) instead.

**Recommendation:** profile-mode manual pass today with the synthetic corpus; record cold start, scroll FPS feel, and full-index wall time as baseline numbers for Day 4. Skip automated perf tests this sprint.

### Sub-step 4.3: Fresh empty install
Uninstall → reinstall staging build → walk first-run with zero notes: empty states, AI chat with no notes (must not error or hallucinate), sign-in prompts, no leftover state. This directly feeds Day 3's empty-state polish — take notes on what looks weak.

---

## Decisions to make

- [ ] Editor QA: hybrid (manual matrix + delta round-trip test) or manual-only?
- [ ] Khmer line-breaking on Android: acceptable as-is, or logged as known issue? (Decide after real-device check.)
- [ ] Golden question set: hand-write ~20 (recommended) — who reviews Khmer answers?
- [ ] `google_sign_in` version: confirm v6 (pin) or v7 (re-test Drive scopes both platforms).
- [ ] Sync conflict policy: is current behavior LWW? Is "keep both copies" needed before launch?
- [ ] Synthetic corpus: import-adapter route with real embeddings (uses API quota) or ObjectBox seeding?
- [ ] Perf baselines: which numbers to record today for Day 4 comparison (cold start, index time, scroll)?
