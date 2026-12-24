# Performance Investigation Playbook

Use for evidence-driven latency, throughput, memory, I/O, or startup optimization. Never optimize on intuition alone, and never weaken security (`Security > Performance > Usability`).

## 1. Measure Before Changing Code

- **Reproducible Workload:** Define exact command, input size, environment, and cold vs. warm conditions.
- **Target Metric:** Record concrete baseline numbers (p50/p95 latency, wall time, RSS memory, allocations, I/O ops) and objective success threshold.
- **Profile First:** Capture real profiler/trace output (CPU, memory, query plan, syscall/I/O) to pinpoint the top bottleneck before proposing edits.

## 2. Execution Steps

1. **Isolate Hypothesis:** State one testable bottleneck hypothesis per change (e.g., algorithmic complexity, N+1 I/O, redundant serialization, lock contention).
2. **Check Security Boundaries:** Verify caching, pooling, batching, or parallelism cannot introduce cross-tenant leaks, race conditions, unbounded memory growth (DoS), or skipped input validation.
3. **Implement Minimal Fix:** Apply the smallest targeted change inside an isolated worktree.
4. **Measure After:** Re-run the identical benchmark workload (`>= 3` runs) and record concrete delta (absolute + percentage). Reject changes with negligible gain and added complexity.
5. **Add Regression Guard:** Add a lightweight benchmark or regression test where practical; log lasting architectural trade-offs in `docs/adr/`.

## 3. Compact Task Brief Template

```text
Playbook: Performance Investigation
Symptom & Metric: <metric, baseline value, target value>
Repro Command & Dataset: <exact command + fixed input>
Profiler Evidence: <top hotspot(s) with % time/allocs>
Hypothesis: <single bottleneck cause + proposed fix>
Security Guardrails: <bounds, validation, no DoS/cache-leak regressions>
Verification: <before/after numbers + correctness tests>
```

## 4. Exit Checklist

- [ ] Reproducible before/after measurements documented with exact commands.
- [ ] Correctness tests and security bounds verified unchanged or stronger.
- [ ] No unpinned/incompatible dependencies introduced (`GPL-3.0-or-later`).
- [ ] L1 verify + L2 `auditor` report `0` Blockers.
