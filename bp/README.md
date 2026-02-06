# bp (Bead Polisher) — Agent/Skill Workflow

BP is now an **agent‑driven workflow** built on the OpenSkills framework. There is no required CLI: the orchestrator agent spawns decompose/validate subagents using skills and writes reports to `.bp/`.

## Install Skills (any project)

Install locally in a repo:
```bash
npx openskills install /data/projects/tooling/bp/skills/bp-orchestrator
npx openskills install /data/projects/tooling/bp/skills/bp-decompose
npx openskills install /data/projects/tooling/bp/skills/bp-validate
npx openskills sync
```

Install globally:
```bash
npx openskills install /data/projects/tooling/bp/skills/bp-orchestrator --global
npx openskills install /data/projects/tooling/bp/skills/bp-decompose --global
npx openskills install /data/projects/tooling/bp/skills/bp-validate --global
npx openskills sync --global
```

## Usage (Agent‑only)

1) Load the **bp-orchestrator** skill in Claude or Codex.
2) Provide plan path, max rounds, threshold, and provider.
3) The orchestrator spawns **bp-decompose** once, then **bp-validate** until convergence.
4) Reports are written to `.bp/` in the repo:
   - `.bp/decomposition/<workflow>.md`
   - `.bp/rounds/<workflow>/round_N.md`

## Convergence Script

A helper script is included:

```bash
bp/scripts/bp-score.sh --insights .bp/tmp/insights.json --suggest .bp/tmp/suggest.json
```

This computes the hybrid score and outputs JSON.
