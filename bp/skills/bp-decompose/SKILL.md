---
name: bp-decompose
description: Decompose a plan into beads using br/bv and write a decomposition report.
---

# BP Decompose

## Purpose

Turn a plan document into a set of beads using `br` commands.

## Inputs

- Plan path (e.g., `.plans/feature.md`)
- Report path (e.g., `.bp/decomposition/<workflow>.md`)

## Instructions

1) Read the plan file at the given path.
2) Ensure `.beads` exists (run `br init` if needed).
3) Create beads with `br create`.
4) Create epics where appropriate and set dependencies with `br dep add`.
5) Use `bv --robot-suggest` if needed to detect dependency issues.
6) Write a report to the provided report path with the required format.

## Required Report Format

```
## Summary
## Beads Created
## Dependencies Added
## Issues / Notes
## Commands Run
```

## Bundled Resources

- `references/bead-template.md`
