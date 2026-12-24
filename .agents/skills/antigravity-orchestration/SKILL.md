---
name: antigravity-orchestration
description: >-
  Selects Antigravity multi-agent modes (/swarm, /boost, /teamwork, /grill-me,
  /goal, run_workflow) and quota-aware Claude pinning in /swarm for Tier-2 tasks.
  Skip for Tier-0 or routine edits.
---

# Antigravity Multi-Agent Orchestration

Scale Tier-2 tasks across Antigravity's native machinery while preserving `Security > Performance > Usability` and limited model quotas.

## Platform Honesty Rule

- Standard Orchestrator (`Neon` + `Hydrogen`), `invoke_subagent`, and `run_workflow` use Gemini tiers only; explicit Claude model pinning works inside **`/swarm`**.
- **Never** invoke `swarm` unless the user started `/swarm` (or a skill explicitly instructs it). When a task qualifies for Tier-2 orchestration, **propose the matching slash command and concrete worker/Claude role plan upfront** before starting implementation.

## Mode Routing Matrix (Tier 2)

| Task Shape | Recommend / Use | Why |
| :--- | :--- | :--- |
| Broad, cleanly divisible multi-module build or cross-model audit | **`/swarm`** (+ Claude protocol) | Parallel named workers on shared board + explicit Claude model pinning |
| Single acute hard defect (race condition, crypto, deep perf/bug) | **`/boost`** | Concentrates deep reasoning on one hard problem |
| Long-horizon autonomous multi-phase build or migration | **`/teamwork`** or **`/goal`** | Persistent multi-step autonomous execution with checkpoints |
| High-stakes or ambiguous Tier-2 requirements/architecture | **`/grill-me`** + `discover-and-spec` | Interactive interview resolving threat & design bounds first |
| Deterministic code-driven fan-out over N files/checks | **`run_workflow`** (`parallel`/`pipeline`) | Programmatic orchestration without manual subagent loops |

## Swarm + Claude Execution Rules

1. Inside `/swarm`, load [references/claude-swarm-protocol.md](./references/claude-swarm-protocol.md) before calling `swarm(action="add", ...)`.
2. Reserve limited Claude models strictly for high-leverage roles (Cross-Model L2 Auditor, Architecture/ADR Challenger, or one complex security/core author); keep routine implementation, tests, and docs on Gemini.
3. Require `workspace: "share"` for parallel editing workers and `workspace: "inherit"` for read-only reviewers/verifiers.
4. Land all worker changes, run L1 `scripts/verify.*`, and verify L2 `0` Blockers before killing workers.
