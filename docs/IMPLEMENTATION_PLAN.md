# TARQIX v1 implementation plan

Use REQUIREMENT_TRACEABILITY.md for current evidence and IMPLEMENTATION_STATUS.md for the next action.
For each open item, inspect the current implementation, compare alternatives, plan the smallest compatible change, implement, reproduce failures, run focused and integration tests, measure, optimize, review permissions and isolation, then record evidence and release blockers. Preserve user changes. No commits, publication, system installs or further model downloads without authorization.

1. M0–M1. Validate the root, example and optional Metal package independently. Exercise host confirmation, denial, retry, cancellation and recovery through the public facade.
2. M2–M3. Gate all three stores on scope, migration, replacement, filtering, model identity, cancellation and stable ranking.
3. M4–M5. Test tensor preparation against Core ML, real local embedding weights and quantized generation. Record assets and hardware.
4. M6 is APPROVED_DEFERRED and excluded from v1 acceptance.
5. M7–M8. Verify managed runtime eviction, download integrity, authorization, context budgets, grounded answers, skills, memory and durable recovery.
6. M9. Exercise file import, source inspection, deletion, model consent, diagnostics, native offline speech and cancellation on supported hosts.
7. M10–M11. Run security and quality fixtures, benchmark 100 through 50,000 records, measure release binaries and memory, reconcile licensing with the owner, verify CI and update consumer documentation before release.
