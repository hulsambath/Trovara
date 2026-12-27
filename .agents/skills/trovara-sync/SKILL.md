---
name: trovara-sync
description: Diagnose or change Trovara note ownership, Drive merge, offline retries, trash, restore and permanent deletion semantics.
---

Run `python3 scripts/agent.py context sync` from the repository root. Trace only the affected transition. For chat history follow ChatDriveSyncService separately.

1. Record the signed-in owner, local ID, stable sync identity and trash or deletion state in a synthetic fixture. Follow the write into the repository and the corresponding read on the next sync.
2. Reproduce the transition with a fake remote. Replay the same payload twice and simulate a failed upload followed by retry. Assert note count, content and identity after each step.
3. For deletion changes, distinguish recoverable trash from a tombstone. Test stale remote data after permanent deletion and an explicit restore from trash. Use fixtures only.
4. For ownership changes, switch A → B → A while work is pending. Check that B cannot see or upload A's records. Treat missing ownership as a separate migration case.
5. Run the focused test and explain the outcome for both local and remote state. Identify any untested live Drive behavior.
