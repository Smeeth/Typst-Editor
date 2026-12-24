# Claude Quota-Aware `/swarm` Protocol (Reference)

Use **only** inside an active `/swarm` session. Enforce `Security > Performance > Usability`.

## 1. Discover Available Account Models First

1. Run `swarm(action="models", all=true)` before spawning workers; never hardcode stale model IDs.
2. Check which Anthropic Claude models are currently enabled and available on the active account alongside Gemini models.

## 2. High-Leverage Role Allocation

Reserve limited Claude quota exclusively for roles where cross-model diversity or peak reasoning prevents severe defects:

| Swarm Role | Model Choice | Workspace | Mandate |
| :--- | :--- | :--- | :--- |
| **Cross-Model L2 Auditor** | **Claude (flagship/high-tier)** | `inherit` | Read-only Layer-2 audit of Gemini-authored diffs against `docs/specs.md`, ADRs, security, and `GPL-3.0-or-later`. |
| **Architecture / ADR Challenger** | **Claude** (optional on Tier-2 design) | `inherit` | Stress-test threat boundaries, failure modes, and rejected alternatives before code edits. |
| **Critical Core Author** | **Claude** (at most 1 module) | `share` | Only when a single module has extreme security, concurrency, or parser complexity. |
| **Parallel Module Authors** | **Default Gemini** | `share` | Independent feature slices, tests, refactors, and doc updates. |
| **L1 / Test Verifiers** | **Default Gemini** | `inherit` | Run `scripts/verify.*` and project test suites; report exact exit codes. |

- **Never** pin Claude workers to boilerplate, formatting, routine unit tests, or doc-sync tasks.

## 3. Graceful Quota & Capacity Fallback

- If a Claude worker hits quota or capacity limits, **never** `kill` and recreate it (which destroys its conversation context).
- Switch the waiting/stopped worker in-place via `swarm(action="model", name="<worker>", model="<gemini-fallback>")` and note the quota fallback reason in the board/handoff.

## 4. Landing & Cleanup

1. Merge/integrate all approved `share` worker branches into the coordinator working copy.
2. Run L1 (`scripts/verify.*` + tests) and verify L2 `auditor` / Cross-Model Claude Auditor returns `0` Blockers.
3. Only after verification passes and edits are landed, run `swarm(action="kill", name="<worker>")` (killing deletes `share`/`branch` workspaces).
