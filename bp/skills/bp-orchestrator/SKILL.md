---
name: bp-orchestrator
description: Orchestrates bead polishing by spawning decompose/validate subagents, tracking convergence, and writing .bp reports.
---

# BP Orchestrator

## Purpose

Run the bead‑polish workflow without a CLI. Control the loop, spawn subagents, and compute convergence.

## When to Use

Load this skill when you want to:
- Decompose a plan into beads
- Iterate validation/refinement until convergence
- Produce round reports and convergence metrics in `.bp/`

## Required Inputs

- Plan path (e.g., `.plans/feature.md`)
- Max rounds (default 10)
- Convergence threshold (default 0.70)
- Provider (Claude or Codex)

## Workflow

1) Ensure `.bp/` exists:
   - Create `.bp/decomposition/` and `.bp/rounds/<workflow>/` directories
2) Ensure beads workspace exists:
   - If `.beads` missing, run `br init`
3) Decompose (single pass):
   - Spawn a subagent using the **bp-decompose** skill
   - Pass plan path and report path
4) Validation loop:
   - For each round (1..max_rounds):
     - Spawn a subagent using the **bp-validate** skill
     - Pass plan path and round report path
     - After it completes, compute convergence score using `bv` outputs
     - Stop when score ≥ threshold or max rounds reached
5) Write convergence summary to `.bp/rounds/<workflow>/converged_round`

## Convergence Scoring (simple)

Use `scripts/bp-score.sh` to compute a hybrid score:
- Structural signal from `bv --robot-insights`
- Validation signal from `bv --robot-suggest`

Example:
```
mkdir -p .bp/tmp
bv --robot-insights > .bp/tmp/insights.json
bv --robot-suggest > .bp/tmp/suggest.json
bp/scripts/bp-score.sh --insights .bp/tmp/insights.json --suggest .bp/tmp/suggest.json
```

## Report Locations

- Decompose report: `.bp/decomposition/<workflow>.md`
- Round reports: `.bp/rounds/<workflow>/round_N.md`
- Convergence marker: `.bp/rounds/<workflow>/converged_round`

## Bundled Resources

- `references/orchestrator-checklist.md`
- `scripts/bp-score.sh`
