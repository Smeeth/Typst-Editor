---
name: write-adr
description: >-
  Authors sequential Architecture Decision Records (ADRs) in docs/adr/ covering
  context, rejected alternatives, trade-offs, and superseding status updates.
  Activate for architecture, stack, security, license, or structure decisions.
  Do not use for isolated implementation details without lasting architectural impact.
---

# Write Architecture Decision Record (ADR)

Capture lasting technical and structural decisions in `docs/adr/` to prevent architecture drift.

## Steps

1. **Determine Sequence:** List `docs/adr/`, compute next 4-digit ID (`0002`, `0003`, ...), and check whether an existing ADR is affected or superseded.
2. **Draft from Template:** Read `docs/adr/0000-template.md` and create `docs/adr/NNNN-<kebab-title>.md` (lowercase ASCII + hyphens). Fill every section tersely:
   - **Status** (`Proposed` or `Accepted`), **Date** (`YYYY-MM-DD`), **Refs**.
   - **Context:** Problem, constraints, drivers.
   - **Decision:** Binding imperative choice.
   - **Rejected Alternatives:** `>= 2` real options with concrete rejection rationale.
   - **Consequences:** Trade-offs scored across `Security`, `Performance`, `Usability`.
3. **Sync References:**
   - If superseding an older ADR, update only its status line to `Superseded by ADR-NNNN` (do not rewrite its body).
   - Update pointers in `docs/context.md` / `docs/specs.md` if affected.
   - Record the ADR in the next `docs/development_log.md` entry (`<= 3` lines).

## Exit Criteria

- [ ] Sequential filename `docs/adr/NNNN-<kebab-title>.md` with zero ID collision.
- [ ] `>= 2` rejected alternatives documented with concrete reasons.
- [ ] Security, Performance, and Usability impacts explicitly stated.
- [ ] Zero leftover template placeholders.
