# Systematic Debugging Playbook

Use for reproducible bug investigation and root-cause fixes without guesswork. Enforce `Security > Performance > Usability`.

## 1. Evidence & Minimal Reproduction

- **Observe Exact Failure:** Capture full command, inputs, environment (WSL2 vs. PowerShell 7+), stack trace, and exit code.
- **Minimal Repro Test:** Write a failing automated test (or minimal deterministic script) that triggers the bug cleanly before editing production code.
- **Security Check:** Assess whether the bug exposes injection, bypass, crash/DoS, or secret leakage (if yes, escalate to Tier 2).

## 2. Execution Steps

1. **Form Falsifiable Hypothesis:** State one concrete root-cause hypothesis backed by code/logs (not symptoms).
2. **Verify Cause First:** Inspect or instrument the exact boundary to confirm the hypothesis before patching.
3. **Minimal Targeted Fix:** Fix the root cause (not just symptoms) inside an isolated worktree; keep unrelated code untouched.
4. **Prove Regression Guard:** Confirm the new test fails before the fix and passes after the fix; run the full L1 verify + test suite.

## 3. Compact Task Brief Template

```text
Playbook: Systematic Debugging
Failure Symptom & Env: <exact error + OS/runtime>
Minimal Repro: <command or failing test path>
Confirmed Root Cause: <file:line + mechanism>
Security Impact: <none | boundary impact + hardening>
Fix & Regression Guard: <minimal change + permanent test>
```

## 4. Exit Checklist

- [ ] Failing reproduction test added/verified before fix and passing after fix.
- [ ] Root cause verified; no speculative workarounds or suppressed errors.
- [ ] L1 verify + L2 `auditor` (for Tier 1/2) report `0` Blockers.
