---
name: bp-validate
description: Validate and refine beads using br/bv, ensuring coverage and self-containment.
---

# BP Validate

## Purpose

Validate the bead set against the plan and fix issues using `br` and `bv`.

## Inputs

- Plan path
- Report path
- Round number

## Instructions

1) Read the plan file and identify requirements.
2) Use `br list`, `br show`, and `bv --robot-suggest` to inspect the current bead set.
3) Perform checks:
   - Self-containment (Task + Acceptance Criteria)
   - Coverage (each requirement has a bead)
   - Orphans (beads map back to plan)
   - Dependency validity (no cycles; epic direction correct)
4) Fix issues with `br update`, `br create`, `br dep add/remove` as needed.
5) Write a report to the provided path with the required format.

## Required Report Format

```
## Summary
## Issues Found
## Fixes Applied
## Commands Run
## Convergence Notes
```

## Bundled Resources

- `references/validation-checklist.md`
