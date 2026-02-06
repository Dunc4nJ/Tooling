# BP: Bead Polisher — Step 2/3 Bead Refinement CLI + Library

## Goal & Success Criteria
- Provide a project-local `bp` tool that decomposes a plan into beads, iteratively refines them, validates until convergence, and writes bead files + a convergence report.
- Done when: `bp decompose` produces beads from a plan, `bp converge` runs multi-round refinement with validation + diff stability, and a report (JSON + Markdown) is emitted with per-round metrics, diffs, and final status.
- Convergence uses hybrid criteria (validation clean + stability threshold + max rounds) and is configurable per project.

## Non-goals / Out of Scope
- Step 1 "create plan" generation (bp starts from an existing plan file).
- Full UI/web app; v1 is CLI + library.
- Provider-specific tuning beyond Claude/Codex CLIs in v1.

## Assumptions
- Python is the implementation language (robust + maintainable).
- Primary source of truth is `br` CLI + repo bead files; `bp` integrates via `br`/`bv` commands where possible.
- Config is project-local (e.g., `bp.yaml`) committed to VCS.
- Claude/Codex CLIs are available; `bp` shells out via provider adapters.

## Proposed Solution
- Build a Python package + CLI in `/data/projects/tooling/bp` with commands for setup, decompose, validate, refine, converge, and report.
- Use a provider abstraction to invoke Claude/Codex CLIs with JSON-typed prompts for each phase (decompose, refine, validate).
- Convergence loop uses validation output + diff stability + max rounds, with a final report of metrics and changes.

Alternatives considered:
- Bash-only CLI: faster to prototype but fragile parsing, limited structure, poor testability.
- Direct API calls: more control but requires secrets management and diverges from local CLI workflow.

## System Design
- Components:
  - CLI layer (Typer/Click) orchestrates commands.
  - Core library (`bp/core`) for pipeline logic, convergence rules, diff metrics.
  - Provider adapters (`bp/providers`) for Claude/Codex CLIs.
  - Integrations (`bp/integrations`) for `br`/`bv` invocation + parsing.
  - Reporting (`bp/reporting`) for JSON + Markdown output.
- Data flow:
  1) `bp decompose`: read plan -> prompt LLM -> produce bead set -> write to `br`/bead files.
  2) `bp validate`: run validator (validate-beads / `br` checks) -> collect issues.
  3) `bp refine`: prompt LLM with issues + `bv` insights -> updated beads.
  4) `bp converge`: iterate refine/validate until convergence or max rounds.
- Edge cases / failure modes:
  - LLM invalid output: enforce strict JSON schema + retry with repair prompt.
  - `br`/`bv` command failures: surface actionable error + fallback to file-based ops if possible.
  - Non-convergence: stop at max rounds; report last stable bead set and unresolved issues.

## Interfaces & Data Contracts
- `bp.yaml` (project-local):
  - `plan_path`, `beads_path`
  - `providers`: { `claude`: { model, cli_path }, `codex`: { model, cli_path } }
  - `convergence`: { `max_rounds`, `stability_threshold`, `validation_required` }
  - `prompts`: template names/paths
- LLM output schema (strict JSON):
  - `beads[]`: { id, title, description, acceptance_criteria[], dependencies[], inputs[], outputs[], risks[] }
- Report artifacts:
  - `bp-report.json` (round-by-round metrics, issues, diff stats)
  - `bp-report.md` (human-readable summary + decisions)

## Execution Details
1) Discovery pass (evidence-first):
   - Inspect `~/.claude` bead pipeline and any agent workflow docs for current prompts/format.
   - Review `/automated_plan_reviser_pro` for convergence/iteration patterns and reuse ideas.
   - Enumerate `br`/`bv` capabilities with `br --help` and `bv --help`; capture usable commands.
2) Project scaffold:
   - Create `/data/projects/tooling/bp` with `pyproject.toml`, `src/bp`, `tests/`, `README.md`.
   - Define CLI entrypoint `bp` with subcommands: `setup`, `decompose`, `validate`, `refine`, `converge`, `report`, `doctor`.
3) Provider adapters:
   - Implement CLI runner with timeouts, retries, and output capture for Claude/Codex.
   - Add prompt templates with strict JSON contract and repair prompt.
4) `br`/`bv` integration:
   - Implement wrappers to read/write beads, run validation, and capture `bv` insights for prompt context.
5) Convergence engine:
   - Implement diff metrics (bead count, titles, acceptance criteria similarity).
   - Hybrid stop condition: validation passes + stability threshold met, else max rounds.
6) Reporting:
   - Emit JSON/Markdown with metrics, issues, and diffs per round.
7) Docs:
   - Usage examples, config schema, and recommended workflow.

## Testing & Quality
- Unit tests:
  - JSON schema validation, diff metrics, convergence logic.
- Integration tests:
  - Mock provider adapter; verify pipeline with fixture bead sets.
- CLI tests:
  - Smoke tests for `bp setup`, `bp decompose`, `bp converge` (mocked providers).
- Local verification:
  - Run `bp converge` on a small fixture plan and confirm stable output + report.

## Rollout, Observability, and Ops
- Provide `bp doctor` to validate environment (CLI paths, config integrity).
- Logging: structured logs per round with timing, provider, validation counts.
- Rollback: keep last stable bead set + report in `bp-artifacts/` for easy restore.

## Risks & Mitigations
- Prompt drift or weak convergence: use strict JSON schema + repair prompts; add multiple evaluators if needed.
- `br`/`bv` API mismatch: fall back to file-based operations; keep integrations isolated.
- Provider CLI changes: version-check and `bp doctor` warnings.

## Open Questions
- Exact bead file format and `br`/`bv` command contract (to be resolved in discovery pass).
