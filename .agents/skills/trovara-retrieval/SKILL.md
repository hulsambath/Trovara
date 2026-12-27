---
name: trovara-retrieval
description: Change or debug Trovara ask-your-notes retrieval, embedding selection, prompt assembly or chat citations. Skip for purely visual chat edits.
---

Run `python3 scripts/agent.py context ai` from the repository root. Verify the active retrieval path and provider selection in this checkout before relying on pipeline diagrams.

- Reproduce with a small synthetic corpus and a deterministic fake client. Include one expected note, a distractor, a trashed note and another owner's note.
- Compare candidate IDs, resolved notes, context passed to the client and cited sources. Locate the first mismatch. Excluded content must never reach the model, even when the UI hides it.
- For provider changes check missing credentials, offline behavior and embedding compatibility. Preserve user-selected provider boundaries. Avoid live requests with private notes.
- For streaming changes exercise cancellation and errors. Check persisted history for duplicate or partial responses.
- Run the closest test under `patrol_test/core/services/` and a chat ViewModel test if the output contract changed. Report retrieval and generated-answer evidence separately.
