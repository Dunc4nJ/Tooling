# bp (Bead Polisher) - Comprehensive Implementation Plan

## Executive Summary

**bp** (Bead Polisher) is a Bash CLI tool that iteratively refines beads until convergence. It implements a complete pipeline: decompose plan → refine beads through multiple rounds → apply to br. The tool is modeled after APR (Automated Plan Reviser Pro) and uses graph-based convergence signals combined with quality metrics to determine when beads have reached sufficient polish.

### Key Differentiators from Existing Tools

| Tool | Purpose | bp's Relationship |
|------|---------|-------------------|
| **bead-pipeline** | Claude plugin for decompose → validate × 2 | bp is standalone CLI, adds iterative refinement until convergence |
| **APR** | Iterate plans via GPT Pro until convergence | bp adapts APR's convergence patterns for bead refinement |
| **br** | CRUD operations for beads | bp uses br for final apply phase |
| **bv** | Graph analysis and visualization | bp uses bv for convergence signals |

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Command Reference](#2-command-reference)
3. [File Structure](#3-file-structure)
4. [Configuration Schema](#4-configuration-schema)
5. [Pipeline Flow](#5-pipeline-flow)
6. [Convergence Algorithm](#6-convergence-algorithm)
7. [Agent Invocation](#7-agent-invocation)
8. [Prompt Templates](#8-prompt-templates)
9. [bv Integration](#9-bv-integration)
10. [Robot Mode API](#10-robot-mode-api)
11. [Error Handling](#11-error-handling)
12. [Implementation Phases](#12-implementation-phases)
13. [Testing Strategy](#13-testing-strategy)
14. [Reference Materials](#14-reference-materials)

---

## 1. Architecture Overview

### 1.1 Design Decisions

| Aspect | Decision | Rationale |
|--------|----------|-----------|
| **Language** | Pure Bash | Matches APR pattern, no compilation needed, portable |
| **Agent Invocation** | `claude`/`codex` CLI exec | Cross-platform agent support, not tied to Claude plugins |
| **Storage** | `.bp/` directory | Separate from `.beads/` to avoid conflicts |
| **Workflows** | Multiple per project | Support different plans/features simultaneously |
| **Execution** | Always background | Long-running refinement shouldn't block terminal |
| **Convergence** | Hybrid scoring | Quality + structural + validation signals |
| **Threshold** | 0.70 default | Balanced quality vs iteration count |
| **Max Rounds** | 10 default | Prevent runaway costs while allowing thorough polish |

### 1.2 System Context Diagram

```
┌─────────────────────────────────────────────────────────────────────┐
│                           User Terminal                              │
├─────────────────────────────────────────────────────────────────────┤
│  bp setup    bp run    bp status    bp stats    bp robot <cmd>      │
└─────────────────────────────────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────┐
│                         bp (Bash CLI)                                │
├─────────────────────────────────────────────────────────────────────┤
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐               │
│  │ Setup Wizard │  │   Pipeline   │  │  Robot Mode  │               │
│  │              │  │  Orchestrator│  │  JSON API    │               │
│  └──────────────┘  └──────────────┘  └──────────────┘               │
│         │                  │                  │                      │
│         ▼                  ▼                  ▼                      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐               │
│  │    Config    │  │  Convergence │  │   Metrics    │               │
│  │   Manager    │  │    Engine    │  │   Storage    │               │
│  └──────────────┘  └──────────────┘  └──────────────┘               │
└─────────────────────────────────────────────────────────────────────┘
           │                  │                  │
           ▼                  ▼                  ▼
┌──────────────┐    ┌──────────────┐    ┌──────────────┐
│   .bp/       │    │ claude/codex │    │   bv/br      │
│   config     │    │   CLI exec   │    │   commands   │
└──────────────┘    └──────────────┘    └──────────────┘
```

### 1.3 Data Flow

```
Plan File (.plans/*.md or specs/*.md)
         │
         ▼
┌─────────────────────────────────────┐
│      PHASE 1: DECOMPOSITION         │
├─────────────────────────────────────┤
│ 1. Read plan content                │
│ 2. Run bv --robot-triage            │
│ 3. Build decompose prompt           │
│ 4. Execute claude/codex             │
│ 5. Parse JSON output                │
│ 6. Save round_0_beads.json          │
│ 7. Calculate initial metrics        │
└─────────────────────────────────────┘
         │
         ▼
┌─────────────────────────────────────┐
│     PHASE 2: ITERATIVE REFINEMENT   │
├─────────────────────────────────────┤
│ REPEAT until converged or max_rounds│
│                                     │
│ 1. Determine focus (rotation):      │
│    - completeness (round 1,4,7...)  │
│    - quality (round 2,5,8...)       │
│    - coverage (round 3,6,9...)      │
│                                     │
│ 2. Run bv pre-round commands        │
│ 3. Build focus-specific prompt      │
│ 4. Execute claude/codex             │
│ 5. Parse JSON output                │
│ 6. Save round_N_beads.json          │
│ 7. Run bv post-round commands       │
│ 8. Calculate convergence score      │
│ 9. Check: score >= threshold?       │
│    YES → exit loop                  │
│    NO  → continue                   │
└─────────────────────────────────────┘
         │
         ▼
┌─────────────────────────────────────┐
│        PHASE 3: APPLY               │
├─────────────────────────────────────┤
│ 1. Load final round beads JSON      │
│ 2. For each bead:                   │
│    - br create --title=... --type=..│
│    - Map bp-id to br-id             │
│ 3. For each epic:                   │
│    - br create --type=epic          │
│    - Link children                  │
│ 4. For each dependency:             │
│    - br dep add <from> <to>         │
│ 5. Write decomposition log          │
│ 6. Send completion notification     │
└─────────────────────────────────────┘
         │
         ▼
    Beads in br ready for work
```

---

## 2. Command Reference

### 2.1 Main Commands

#### `bp setup`

Interactive wizard to configure a workflow.

```bash
bp setup [options]

Options:
  -w, --workflow <name>    Workflow name (default: prompts for input)
  --non-interactive        Use defaults, no prompts

Wizard Steps:
  1. Workflow name (default: 'default')
  2. Plan file path (file picker or manual entry)
  3. Agent type: claude | codex
  4. Model selection (based on agent)
  5. Convergence threshold (default: 0.70)
  6. Max rounds (default: 10)

Creates:
  .bp/config.yaml (if first workflow)
  .bp/workflows/<name>.yaml
```

#### `bp run`

Execute the full polish pipeline (always runs in background).

```bash
bp run [options]

Options:
  -w, --workflow <name>    Workflow to run (default: from config)
  -a, --agent <type>       Override agent: claude | codex
  -m, --model <id>         Override model
  --max-rounds <n>         Override max rounds
  --threshold <0.0-1.0>    Override convergence threshold
  --dry-run                Generate prompts without executing
  -v, --verbose            Debug logging

Output:
  Started pipeline in background (PID: <pid>)
  Run 'bp status' to check progress

Background Process:
  - Writes PID to .bp/run.pid
  - Logs to .bp/logs/<workflow>_<timestamp>.log
  - Sends notification on completion
```

#### `bp status`

Check progress of running or completed pipelines.

```bash
bp status [options]

Options:
  -w, --workflow <name>    Check specific workflow
  --json                   Output as JSON

Output (running):
  Workflow: feature-auth
  Status: running
  Phase: refine
  Round: 3/10
  Focus: quality
  Convergence: 0.62 (threshold: 0.70)
  Elapsed: 5m 32s
  PID: 12345

Output (completed):
  Workflow: feature-auth
  Status: converged
  Final Round: 5
  Convergence: 0.73
  Beads Created: 12
  Duration: 8m 15s
```

#### `bp stats`

Show detailed convergence metrics and analytics.

```bash
bp stats [options]

Options:
  -w, --workflow <name>    Workflow to analyze
  --json                   Output as JSON
  --csv                    Output as CSV
  --export <file>          Export to file

Output:
  ══════════════════════════════════════════════════════
   bp stats: feature-auth
  ══════════════════════════════════════════════════════

  Convergence Score: 0.73 ████████████████░░░░ 73%

  Signals:
    Quality:    0.78 ████████████████░░░░ (weight: 40%)
    Structural: 0.68 ██████████████░░░░░░ (weight: 30%)
    Validation: 0.72 ███████████████░░░░░ (weight: 30%)

  Round History:
    R0 (decompose):   12 beads, 2 epics
    R1 (completeness): 0.45 ▲
    R2 (quality):      0.58 ▲▲
    R3 (coverage):     0.65 ▲
    R4 (completeness): 0.71 ▲
    R5 (quality):      0.73 ▲ ← converged

  Estimated if not converged: ~2 rounds remaining
```

#### `bp show <round>`

View a specific round's output.

```bash
bp show <round> [options]

Options:
  -w, --workflow <name>    Workflow
  --prompt                 Show prompt instead of output
  --json                   Raw JSON output
  --summary                Summary only (default: full)

Arguments:
  <round>                  Round number (0 = decomposition)

Output:
  ══════════════════════════════════════════════════════
   Round 3: coverage focus
  ══════════════════════════════════════════════════════

  Beads (12):
    bp-001: Setup JWT middleware [P0, task]
    bp-002: Implement login endpoint [P1, task]
    ...

  Changes from Round 2:
    + Added: bp-012 (password reset flow)
    ~ Modified: bp-003 (added acceptance criteria)
    - Removed: bp-008 (merged into bp-002)

  Coverage Map:
    ✓ "User can log in" → bp-002
    ✓ "Token expires" → bp-001, bp-003
    ⚠ "Password reset" → bp-012 (new)
```

#### `bp diff <r1> <r2>`

Compare two rounds.

```bash
bp diff <r1> <r2> [options]

Options:
  -w, --workflow <name>    Workflow
  --json                   JSON diff output
  --unified                Unified diff format

Output:
  ══════════════════════════════════════════════════════
   Diff: Round 2 → Round 3
  ══════════════════════════════════════════════════════

  Convergence: 0.58 → 0.65 (+0.07)

  Beads Added (1):
    + bp-012: Password reset flow

  Beads Modified (3):
    ~ bp-003: Added verification command
    ~ bp-005: Enhanced edge cases
    ~ bp-007: Fixed dependency

  Dependencies Added (2):
    + bp-012 → bp-001
    + bp-012 → bp-002
```

#### `bp apply`

Apply final polished beads to br (usually auto-runs after convergence).

```bash
bp apply [options]

Options:
  -w, --workflow <name>    Workflow
  --round <n>              Apply specific round (default: latest)
  --dry-run                Show what would be created
  --force                  Apply even if not converged

Output:
  Applying 12 beads from round 5...

  Created:
    bp-001 → br-101: Setup JWT middleware
    bp-002 → br-102: Implement login endpoint
    ...

  Epics:
    bp-epic-001 → br-110: Phase 1 Authentication

  Dependencies:
    br-102 → br-101 (blocks)
    br-103 → br-102 (blocks)
    ...

  Decomposition log: .beads/decomposition-logs/2026-01-26T12-00-00Z-feature-auth.md
```

#### `bp robot <cmd>`

JSON API mode for programmatic use.

```bash
bp robot <subcommand>

Subcommands:
  status              System and workflow status
  workflows           List all workflows
  init                Initialize .bp directory
  validate [round]    Pre-run validation
  run                 Start pipeline (returns immediately)
  progress            Current round progress
  metrics             Full metrics history
  round <n>           Specific round data
  diff <r1> <r2>      Compare rounds as JSON
  apply               Apply beads to br
  help                Robot mode help

All output follows JSON envelope:
{
  "ok": true|false,
  "code": "ok|error_code",
  "data": { ... },
  "hint": "optional guidance",
  "meta": { "v": "1.0.0", "ts": "ISO-8601" }
}
```

---

## 3. File Structure

### 3.1 Directory Layout

```
project-root/
├── .bp/                              # bp working directory
│   ├── config.yaml                   # Global configuration
│   ├── run.pid                       # Current running pipeline PID
│   │
│   ├── workflows/                    # Workflow configurations
│   │   ├── default.yaml
│   │   ├── feature-auth.yaml
│   │   └── refactor-db.yaml
│   │
│   ├── rounds/                       # Round artifacts (per workflow)
│   │   ├── default/
│   │   │   ├── round_0_prompt.md     # Decomposition prompt
│   │   │   ├── round_0_beads.json    # Decomposition output
│   │   │   ├── round_1_prompt.md     # Refinement prompt
│   │   │   ├── round_1_beads.json    # Refinement output
│   │   │   └── ...
│   │   └── feature-auth/
│   │       └── ...
│   │
│   ├── prompts/                      # Custom prompt templates (optional)
│   │   ├── decompose.md
│   │   ├── refine-completeness.md
│   │   ├── refine-quality.md
│   │   └── refine-coverage.md
│   │
│   ├── analytics/                    # Convergence metrics (per workflow)
│   │   ├── default/
│   │   │   └── metrics.json
│   │   └── feature-auth/
│   │       └── metrics.json
│   │
│   └── logs/                         # Execution logs
│       ├── default_2026-01-26T12-00-00Z.log
│       └── feature-auth_2026-01-26T14-30-00Z.log
│
├── .beads/                           # Beads data (managed by br)
│   ├── beads.db
│   ├── issues.jsonl
│   └── decomposition-logs/           # bp writes here after apply
│       └── 2026-01-26T12-00-00Z-feature-auth.md
│
└── specs/                            # Plan files (user's choice)
    └── feature-auth.md
```

### 3.2 File Formats

#### `round_N_beads.json` - Round Output

```json
{
  "round": 1,
  "type": "refine",
  "focus": "completeness",
  "timestamp": "2026-01-26T12:05:00Z",
  "beads": [
    {
      "id": "bp-001",
      "title": "Setup JWT middleware",
      "type": "task",
      "priority": 0,
      "description": "## Task\n\nImplement JWT middleware...\n\n## Background...",
      "depends_on": [],
      "labels": ["auth", "middleware"]
    },
    {
      "id": "bp-002",
      "title": "Implement login endpoint",
      "type": "task",
      "priority": 1,
      "description": "## Task\n\nCreate POST /api/auth/login...",
      "depends_on": ["bp-001"],
      "labels": ["auth", "api"]
    }
  ],
  "epics": [
    {
      "id": "bp-epic-001",
      "title": "Phase 1: Authentication",
      "children": ["bp-001", "bp-002", "bp-003"]
    }
  ],
  "changes": [
    {
      "bead_id": "bp-001",
      "section": "acceptance_criteria",
      "action": "added",
      "detail": "Added verification command: npm test -- --grep jwt"
    }
  ]
}
```

#### `metrics.json` - Analytics

```json
{
  "schema_version": "1.0.0",
  "workflow": "feature-auth",
  "plan_file": "specs/feature-auth.md",
  "created_at": "2026-01-26T12:00:00Z",
  "updated_at": "2026-01-26T12:30:00Z",
  "agent": {
    "type": "claude",
    "model": "claude-sonnet-4-20250514"
  },
  "config": {
    "max_rounds": 10,
    "threshold": 0.70,
    "weights": {
      "quality": 0.40,
      "structural": 0.30,
      "validation": 0.30
    }
  },
  "rounds": [
    {
      "round": 0,
      "type": "decompose",
      "timestamp": "2026-01-26T12:05:00Z",
      "duration_seconds": 45,
      "beads": {
        "created": 12,
        "epics": 2
      },
      "agent_response": {
        "tokens_in": 2500,
        "tokens_out": 8000
      }
    },
    {
      "round": 1,
      "type": "refine",
      "focus": "completeness",
      "timestamp": "2026-01-26T12:10:00Z",
      "duration_seconds": 60,
      "convergence": {
        "score": 0.45,
        "signals": {
          "quality": 0.50,
          "structural": 0.40,
          "validation": 0.45
        }
      },
      "changes": {
        "sections_added": 15,
        "beads_modified": 8,
        "beads_added": 0,
        "beads_removed": 0
      },
      "bv_metrics": {
        "orphan_count": 3,
        "cycle_count": 0,
        "missing_deps": 2,
        "pagerank_variance": 0.15
      }
    }
  ],
  "convergence": {
    "detected": true,
    "final_round": 5,
    "final_score": 0.73,
    "signals": {
      "quality": 0.78,
      "structural": 0.68,
      "validation": 0.72
    }
  },
  "apply": {
    "applied_at": "2026-01-26T12:30:00Z",
    "beads_created": 12,
    "epics_created": 2,
    "id_mapping": {
      "bp-001": "br-101",
      "bp-002": "br-102"
    }
  }
}
```

---

## 4. Configuration Schema

### 4.1 Global Config (`.bp/config.yaml`)

```yaml
# .bp/config.yaml
# bp global configuration

# Default workflow when -w not specified
default_workflow: default

# Default agent settings (can be overridden per workflow)
defaults:
  agent: claude
  model: claude-sonnet-4-20250514
  timeout: 300  # seconds per agent call

# Notification settings
notifications:
  enabled: true
  on_convergence: true
  on_error: true
  sound: true  # macOS only

# Background execution
background:
  log_retention_days: 30
  max_concurrent_workflows: 1  # Future: support parallel workflows
```

### 4.2 Workflow Config (`.bp/workflows/<name>.yaml`)

```yaml
# .bp/workflows/feature-auth.yaml
# Workflow configuration for feature-auth

# Metadata
name: feature-auth
description: "Authentication feature decomposition and polishing"
created_at: 2026-01-26T12:00:00Z

# Source plan document
plan:
  path: specs/feature-auth.md
  format: markdown  # markdown | json (future)

# Agent configuration (overrides global defaults)
agent:
  type: claude         # claude | codex
  model: claude-sonnet-4-20250514
  timeout: 300         # seconds per round

# Polishing configuration
rounds:
  max_rounds: 10
  output_dir: .bp/rounds/feature-auth

# Convergence settings
convergence:
  threshold: 0.70           # Score required to stop
  min_rounds: 3             # Minimum before checking convergence
  weights:
    quality: 0.40           # Bead description quality
    structural: 0.30        # Graph stability
    validation: 0.30        # Issue count

# Round focus rotation
focus_rotation:
  - completeness    # Round 1, 4, 7...
  - quality         # Round 2, 5, 8...
  - coverage        # Round 3, 6, 9...

# Custom prompt templates (optional, defaults to built-in)
prompts:
  decompose: null           # Use built-in
  refine_completeness: null
  refine_quality: null
  refine_coverage: null

# bv integration settings
bv:
  enabled: true
  pre_round:
    - "--robot-triage"
  post_round:
    - "--robot-insights"
    - "--robot-suggest"
```

---

## 5. Pipeline Flow

### 5.1 Phase 1: Decomposition

```bash
run_decompose_phase() {
    local workflow="$1"
    local config_file=".bp/workflows/${workflow}.yaml"

    log_phase "decompose" "Starting decomposition"

    # 1. Read plan file
    local plan_path=$(get_config_value "path" "$config_file" "plan")
    local plan_content=$(cat "$plan_path")

    # 2. Run bv for context
    local bv_context=$(bv --robot-triage 2>/dev/null || echo '{}')
    local bv_priority=$(bv --robot-priority 2>/dev/null || echo '{}')

    # 3. Load bead template reference
    local bead_template=$(cat_bead_template)

    # 4. Build prompt
    local prompt_file=".bp/rounds/${workflow}/round_0_prompt.md"
    build_decompose_prompt \
        "$plan_content" \
        "$bv_context" \
        "$bv_priority" \
        "$bead_template" \
        > "$prompt_file"

    # 5. Execute agent
    local output_file=".bp/rounds/${workflow}/round_0_beads.json"
    local agent=$(get_config_value "type" "$config_file" "agent")

    run_agent_with_retry "$agent" "$prompt_file" "$output_file" || {
        log_error "Decomposition failed"
        return 1
    }

    # 6. Validate output
    validate_beads_json "$output_file" || {
        log_error "Invalid JSON output from agent"
        return 1
    }

    # 7. Initialize metrics
    local bead_count=$(jq '.beads | length' "$output_file")
    local epic_count=$(jq '.epics | length' "$output_file")

    metrics_add_round "$workflow" 0 "decompose" null \
        "{\"created\": $bead_count, \"epics\": $epic_count}"

    log_success "Decomposition complete: $bead_count beads, $epic_count epics"
}
```

### 5.2 Phase 2: Iterative Refinement

```bash
run_refine_phase() {
    local workflow="$1"
    local max_rounds="$2"
    local threshold="$3"

    local round=1
    local converged=false

    while [[ $round -le $max_rounds ]]; do
        log_phase "refine" "Round $round of $max_rounds"

        # 1. Determine focus
        local focus=$(get_round_focus "$round")
        log_info "Focus: $focus"

        # 2. Run bv pre-round
        local bv_pre=$(run_bv_pre_round "$workflow" "$round")

        # 3. Load previous round beads
        local prev_round=$((round - 1))
        local prev_beads=".bp/rounds/${workflow}/round_${prev_round}_beads.json"

        # 4. Load plan for coverage focus
        local plan_content=""
        if [[ "$focus" == "coverage" ]]; then
            local plan_path=$(get_config_value "path" ".bp/workflows/${workflow}.yaml" "plan")
            plan_content=$(cat "$plan_path")
        fi

        # 5. Build prompt
        local prompt_file=".bp/rounds/${workflow}/round_${round}_prompt.md"
        build_refine_prompt \
            "$focus" \
            "$prev_beads" \
            "$bv_pre" \
            "$plan_content" \
            > "$prompt_file"

        # 6. Execute agent
        local output_file=".bp/rounds/${workflow}/round_${round}_beads.json"
        local agent=$(get_config_value "type" ".bp/workflows/${workflow}.yaml" "agent")

        run_agent_with_retry "$agent" "$prompt_file" "$output_file" || {
            log_error "Round $round failed"
            return 1
        }

        # 7. Validate output
        validate_beads_json "$output_file" || {
            log_error "Invalid JSON output from agent"
            return 1
        }

        # 8. Run bv post-round
        # First, temporarily apply beads to get accurate bv metrics
        apply_beads_temp "$output_file"
        local bv_post=$(run_bv_post_round "$workflow" "$round")
        cleanup_temp_beads

        # 9. Calculate convergence
        local score=$(calculate_convergence_score "$workflow" "$round" "$output_file" "$bv_post")

        # 10. Update metrics
        local changes=$(calculate_changes "$prev_beads" "$output_file")
        metrics_add_round "$workflow" "$round" "refine" "$focus" \
            "$score" "$changes" "$bv_post"

        log_info "Convergence score: $score (threshold: $threshold)"

        # 11. Check convergence
        if is_converged "$score" "$threshold"; then
            log_success "Converged at round $round!"
            converged=true
            break
        fi

        ((round++))
    done

    if [[ "$converged" == "false" ]]; then
        log_warning "Max rounds reached without convergence"
    fi

    return 0
}

get_round_focus() {
    local round="$1"
    local focus_rotation=("completeness" "quality" "coverage")
    local index=$(( (round - 1) % 3 ))
    echo "${focus_rotation[$index]}"
}
```

### 5.3 Phase 3: Apply

```bash
run_apply_phase() {
    local workflow="$1"
    local round="$2"

    log_phase "apply" "Applying beads to br"

    local beads_file=".bp/rounds/${workflow}/round_${round}_beads.json"
    local id_mapping="{}"

    # 1. Create beads
    local beads=$(jq -c '.beads[]' "$beads_file")
    while IFS= read -r bead; do
        local bp_id=$(echo "$bead" | jq -r '.id')
        local title=$(echo "$bead" | jq -r '.title')
        local type=$(echo "$bead" | jq -r '.type')
        local priority=$(echo "$bead" | jq -r '.priority')
        local description=$(echo "$bead" | jq -r '.description')
        local labels=$(echo "$bead" | jq -r '.labels // [] | join(",")')

        # Create in br
        local br_id=$(br create \
            --title="$title" \
            --type="$type" \
            --priority="$priority" \
            --description="$description" \
            ${labels:+--labels="$labels"} \
            2>/dev/null | grep -oE 'br-[0-9]+')

        log_info "Created: $bp_id → $br_id"

        # Track mapping
        id_mapping=$(echo "$id_mapping" | jq --arg bp "$bp_id" --arg br "$br_id" \
            '. + {($bp): $br}')
    done <<< "$beads"

    # 2. Create epics
    local epics=$(jq -c '.epics[]' "$beads_file" 2>/dev/null || echo "")
    while IFS= read -r epic; do
        [[ -z "$epic" ]] && continue

        local bp_id=$(echo "$epic" | jq -r '.id')
        local title=$(echo "$epic" | jq -r '.title')
        local children=$(echo "$epic" | jq -r '.children[]')

        local br_id=$(br create \
            --title="$title" \
            --type="epic" \
            2>/dev/null | grep -oE 'br-[0-9]+')

        log_info "Created epic: $bp_id → $br_id"

        id_mapping=$(echo "$id_mapping" | jq --arg bp "$bp_id" --arg br "$br_id" \
            '. + {($bp): $br}')
    done <<< "$epics"

    # 3. Add dependencies
    local beads_again=$(jq -c '.beads[]' "$beads_file")
    while IFS= read -r bead; do
        local bp_id=$(echo "$bead" | jq -r '.id')
        local br_id=$(echo "$id_mapping" | jq -r --arg bp "$bp_id" '.[$bp]')
        local deps=$(echo "$bead" | jq -r '.depends_on[]' 2>/dev/null || true)

        while IFS= read -r dep_bp_id; do
            [[ -z "$dep_bp_id" ]] && continue
            local dep_br_id=$(echo "$id_mapping" | jq -r --arg bp "$dep_bp_id" '.[$bp]')

            br dep add "$br_id" "$dep_br_id" 2>/dev/null || true
            log_info "Dependency: $br_id → $dep_br_id"
        done <<< "$deps"
    done <<< "$beads_again"

    # 4. Write decomposition log
    local log_file=".beads/decomposition-logs/$(date -u +%Y-%m-%dT%H-%M-%SZ)-${workflow}.md"
    write_decomposition_log "$workflow" "$round" "$beads_file" "$id_mapping" > "$log_file"

    # 5. Update metrics
    metrics_set_apply "$workflow" "$id_mapping"

    log_success "Applied $(echo "$id_mapping" | jq 'keys | length') beads"
    echo "$log_file"
}
```

---

## 6. Convergence Algorithm

### 6.1 Hybrid Score Formula

```
convergence_score = (quality_signal × 0.40) + (structural_signal × 0.30) + (validation_signal × 0.30)
```

### 6.2 Quality Signal (40% weight)

Measures bead description completeness and clarity.

```bash
calculate_quality_signal() {
    local beads_file="$1"
    local total_score=0
    local bead_count=0

    # Parse each bead
    local beads=$(jq -c '.beads[]' "$beads_file")
    while IFS= read -r bead; do
        local description=$(echo "$bead" | jq -r '.description')
        local score=0

        # Required sections (base 0.5)
        if echo "$description" | grep -q "## Task"; then
            score=$(echo "$score + 0.25" | bc -l)
        fi
        if echo "$description" | grep -q "## Acceptance Criteria"; then
            score=$(echo "$score + 0.25" | bc -l)
        fi

        # Recommended sections (+0.3)
        local recommended=("## Background" "## Key Files" "## Implementation Details"
                          "## Considerations" "## Notes for Future Self")
        local found=0
        for section in "${recommended[@]}"; do
            if echo "$description" | grep -q "$section"; then
                ((found++))
            fi
        done
        local rec_score=$(echo "scale=2; ($found / 5) * 0.3" | bc -l)
        score=$(echo "$score + $rec_score" | bc -l)

        # Verification commands (+0.1)
        if echo "$description" | grep -qE '`[^`]+`|```'; then
            score=$(echo "$score + 0.1" | bc -l)
        fi

        # Appropriate length (+0.1)
        local word_count=$(echo "$description" | wc -w)
        if [[ $word_count -ge 100 && $word_count -le 2000 ]]; then
            score=$(echo "$score + 0.1" | bc -l)
        fi

        total_score=$(echo "$total_score + $score" | bc -l)
        ((bead_count++))
    done <<< "$beads"

    # Average
    if [[ $bead_count -gt 0 ]]; then
        echo "scale=2; $total_score / $bead_count" | bc -l
    else
        echo "0"
    fi
}
```

### 6.3 Structural Signal (30% weight)

Graph-based metrics from bv.

```bash
calculate_structural_signal() {
    local workflow="$1"
    local round="$2"
    local bv_insights="$3"

    # Component 1: PageRank variance (lower = more balanced = better)
    # Extract PageRank values and calculate variance
    local pagerank_values=$(echo "$bv_insights" | jq -r '.insights.pagerank[]? // empty')
    local pagerank_variance=0
    if [[ -n "$pagerank_values" ]]; then
        pagerank_variance=$(echo "$pagerank_values" | awk '{
            sum += $1; sumsq += $1*$1; n++
        } END {
            if (n > 0) {
                mean = sum/n
                variance = sumsq/n - mean*mean
                print variance
            } else {
                print 0
            }
        }')
    fi
    # Normalize: max expected variance ~0.5
    local pagerank_score=$(echo "scale=2; 1 - ($pagerank_variance / 0.5)" | bc -l)
    pagerank_score=$(clamp "$pagerank_score" 0 1)

    # Component 2: Orphan count (fewer = better)
    local orphan_count=$(echo "$bv_insights" | jq '.insights.orphan_count // 0')
    local total_beads=$(echo "$bv_insights" | jq '.insights.total_beads // 1')
    local orphan_score=$(echo "scale=2; 1 - ($orphan_count / $total_beads)" | bc -l)
    orphan_score=$(clamp "$orphan_score" 0 1)

    # Component 3: Dependency stability (compare to previous round)
    local dep_stability=1.0
    if [[ $round -gt 1 ]]; then
        local prev_metrics=$(get_round_metrics "$workflow" $((round - 1)))
        local prev_deps=$(echo "$prev_metrics" | jq '.bv_metrics.dep_count // 0')
        local curr_deps=$(echo "$bv_insights" | jq '.insights.dep_count // 0')
        local dep_delta=$(echo "scale=2; ($curr_deps - $prev_deps)" | bc -l)
        dep_delta=${dep_delta#-}  # Absolute value
        local max_delta=5  # Expected max change
        dep_stability=$(echo "scale=2; 1 - ($dep_delta / $max_delta)" | bc -l)
        dep_stability=$(clamp "$dep_stability" 0 1)
    fi

    # Combine: (pagerank * 0.4) + (orphan * 0.3) + (stability * 0.3)
    local structural=$(echo "scale=2; ($pagerank_score * 0.4) + ($orphan_score * 0.3) + ($dep_stability * 0.3)" | bc -l)
    echo "$structural"
}

clamp() {
    local value="$1"
    local min="$2"
    local max="$3"

    if (( $(echo "$value < $min" | bc -l) )); then
        echo "$min"
    elif (( $(echo "$value > $max" | bc -l) )); then
        echo "$max"
    else
        echo "$value"
    fi
}
```

### 6.4 Validation Signal (30% weight)

Issue count from bv --robot-suggest.

```bash
calculate_validation_signal() {
    local bv_suggest="$1"

    # Count issues by severity
    local cycles=$(echo "$bv_suggest" | jq '[.suggestions[]? | select(.type == "cycle")] | length')
    local missing=$(echo "$bv_suggest" | jq '[.suggestions[]? | select(.type == "dependency")] | length')
    local duplicates=$(echo "$bv_suggest" | jq '[.suggestions[]? | select(.type == "duplicate")] | length')

    # Weight by severity
    # cycles: critical (weight 3)
    # missing_deps: warning (weight 2)
    # duplicates: info (weight 1)
    local weighted_issues=$(echo "($cycles * 3) + ($missing * 2) + ($duplicates * 1)" | bc)

    # Max expected weighted issues
    local max_expected=15

    # Score: 1.0 - (weighted_issue_count / max_expected)
    local score=$(echo "scale=2; 1 - ($weighted_issues / $max_expected)" | bc -l)
    score=$(clamp "$score" 0 1)

    echo "$score"
}
```

### 6.5 Combined Convergence

```bash
calculate_convergence_score() {
    local workflow="$1"
    local round="$2"
    local beads_file="$3"
    local bv_post="$4"

    # Get weights from config
    local config_file=".bp/workflows/${workflow}.yaml"
    local w_quality=$(get_config_value "quality" "$config_file" "convergence" "weights" || echo "0.40")
    local w_structural=$(get_config_value "structural" "$config_file" "convergence" "weights" || echo "0.30")
    local w_validation=$(get_config_value "validation" "$config_file" "convergence" "weights" || echo "0.30")

    # Calculate signals
    local quality_signal=$(calculate_quality_signal "$beads_file")

    local bv_insights=$(echo "$bv_post" | jq '.insights // {}')
    local structural_signal=$(calculate_structural_signal "$workflow" "$round" "$bv_insights")

    local bv_suggest=$(echo "$bv_post" | jq '.suggest // {}')
    local validation_signal=$(calculate_validation_signal "$bv_suggest")

    # Combine with weights
    local score=$(echo "scale=2; ($quality_signal * $w_quality) + ($structural_signal * $w_structural) + ($validation_signal * $w_validation)" | bc -l)

    # Output as JSON
    jq -nc \
        --argjson score "$score" \
        --argjson quality "$quality_signal" \
        --argjson structural "$structural_signal" \
        --argjson validation "$validation_signal" \
        '{
            score: $score,
            signals: {
                quality: $quality,
                structural: $structural,
                validation: $validation
            }
        }'
}

is_converged() {
    local score="$1"
    local threshold="$2"

    (( $(echo "$score >= $threshold" | bc -l) ))
}
```

### 6.6 Estimated Remaining Rounds

```bash
estimate_remaining_rounds() {
    local workflow="$1"
    local current_score="$2"
    local threshold="$3"

    # Get historical improvement rate
    local metrics_file=".bp/analytics/${workflow}/metrics.json"
    local improvements=$(jq -r '[.rounds[].convergence.score // 0] |
        [., .[1:]] | transpose | map(select(.[1] != null) | .[1] - .[0]) |
        add / length' "$metrics_file" 2>/dev/null || echo "0.10")

    # Default to 0.10 if no history
    if [[ -z "$improvements" || "$improvements" == "null" ]]; then
        improvements=0.10
    fi

    # Calculate gap
    local gap=$(echo "$threshold - $current_score" | bc -l)

    # Estimate
    if (( $(echo "$gap <= 0" | bc -l) )); then
        echo 0
    else
        local remaining=$(echo "scale=0; $gap / $improvements + 1" | bc)
        echo "$remaining"
    fi
}
```

---

## 7. Agent Invocation

### 7.1 Agent Detection

```bash
detect_available_agents() {
    local agents=()

    # Check Claude
    if command -v claude &>/dev/null; then
        agents+=("claude")
    fi

    # Check Codex
    if command -v codex &>/dev/null; then
        agents+=("codex")
    fi

    printf '%s\n' "${agents[@]}"
}

get_default_agent() {
    local agents=($(detect_available_agents))

    if [[ ${#agents[@]} -eq 0 ]]; then
        echo ""
        return 1
    fi

    # Prefer claude if available
    if [[ " ${agents[*]} " =~ " claude " ]]; then
        echo "claude"
    else
        echo "${agents[0]}"
    fi
}
```

### 7.2 Agent Execution

```bash
run_agent_with_retry() {
    local agent="$1"
    local prompt_file="$2"
    local output_file="$3"
    local max_retries="${4:-3}"
    local initial_delay="${5:-10}"

    local attempt=1
    local delay="$initial_delay"

    while [[ $attempt -le $max_retries ]]; do
        verbose "Attempt $attempt of $max_retries"

        local result=0
        local temp_output=$(mktemp)

        case "$agent" in
            claude)
                run_claude "$prompt_file" "$temp_output" || result=$?
                ;;
            codex)
                run_codex "$prompt_file" "$temp_output" || result=$?
                ;;
            *)
                log_error "Unknown agent: $agent"
                return 1
                ;;
        esac

        if [[ $result -eq 0 ]]; then
            # Validate JSON
            if jq -e '.' "$temp_output" >/dev/null 2>&1; then
                # Check for required fields
                if jq -e '.beads' "$temp_output" >/dev/null 2>&1; then
                    mv "$temp_output" "$output_file"
                    return 0
                else
                    verbose "Output missing 'beads' field"
                fi
            else
                verbose "Output is not valid JSON"
            fi
        fi

        rm -f "$temp_output"

        if [[ $attempt -lt $max_retries ]]; then
            log_warning "Attempt $attempt failed, retrying in ${delay}s..."
            sleep "$delay"
            delay=$((delay * 2))  # Exponential backoff
        fi

        ((attempt++))
    done

    log_error "All $max_retries attempts failed"
    return 1
}

run_claude() {
    local prompt_file="$1"
    local output_file="$2"
    local timeout="${3:-300}"

    # Build prompt instruction for JSON output
    local full_prompt=$(cat "$prompt_file")
    full_prompt="$full_prompt

IMPORTANT: You MUST respond with ONLY valid JSON. No markdown, no code blocks, just the raw JSON object.
The JSON must have a 'beads' array at minimum."

    timeout "$timeout" claude -p "$full_prompt" --print 2>/dev/null > "$output_file"
}

run_codex() {
    local prompt_file="$1"
    local output_file="$2"
    local timeout="${3:-300}"

    local full_prompt=$(cat "$prompt_file")
    full_prompt="$full_prompt

IMPORTANT: You MUST respond with ONLY valid JSON. No markdown, no code blocks, just the raw JSON object.
The JSON must have a 'beads' array at minimum."

    timeout "$timeout" codex exec "$full_prompt" 2>/dev/null > "$output_file"
}
```

### 7.3 Output Validation

```bash
validate_beads_json() {
    local file="$1"

    # Check file exists and is not empty
    if [[ ! -s "$file" ]]; then
        log_error "Output file is empty or missing"
        return 1
    fi

    # Check valid JSON
    if ! jq -e '.' "$file" >/dev/null 2>&1; then
        log_error "Output is not valid JSON"
        return 1
    fi

    # Check required structure
    if ! jq -e '.beads | type == "array"' "$file" >/dev/null 2>&1; then
        log_error "Output missing 'beads' array"
        return 1
    fi

    # Check each bead has required fields
    local invalid=$(jq '[.beads[] | select(.id == null or .title == null or .description == null)] | length' "$file")
    if [[ "$invalid" -gt 0 ]]; then
        log_error "Found $invalid beads missing required fields (id, title, description)"
        return 1
    fi

    return 0
}
```

---

## 8. Prompt Templates

### 8.1 Decompose Prompt

```markdown
# Bead Decomposition

You are decomposing a feature plan into structured, self-contained beads that can be implemented independently.

## Plan Document

```
{PLAN_CONTENT}
```

## Current Project Context

### bv Triage Analysis
```json
{BV_TRIAGE}
```

### bv Priority Analysis
```json
{BV_PRIORITY}
```

## Bead Template

Every bead description MUST follow this template structure:

```
## Task
[Clear, actionable statement starting with a verb: "Implement...", "Add...", "Create..."]

## Background & Reasoning
[Why this task exists, business value, alternatives considered]

## Key Files
- `path/to/file.ts` - Purpose
- `path/to/other.ts` - Purpose

## Implementation Details
[Patterns to follow, API signatures, integration points, code snippets]

## Acceptance Criteria
- [ ] Specific testable criterion with `verification command`
- [ ] Another criterion with `npm test -- --grep 'feature'`

## Considerations & Edge Cases
[Security, performance, edge cases, backwards compatibility]

## Notes for Future Self
[Helpful context, related work, decisions made]
```

## Your Task

1. **Analyze the Plan**: Read the entire plan carefully. Identify all features, requirements, and acceptance criteria.

2. **Identify Boundaries**: Find natural task boundaries:
   - Different files or modules
   - Different concerns (UI, API, database)
   - Sequential dependencies
   - Parallelizable work

3. **Determine Granularity**:
   - Tiny spec (1 file): 1-2 beads
   - Small spec (2-3 files): 2-4 beads
   - Medium spec (feature): 4-8 beads
   - Large spec (system): 8-15 beads

4. **Create Beads**: For each task, create a complete bead with ALL template sections filled.

5. **Establish Dependencies**: Identify what must complete before what.

6. **Create Epics**: Group related beads under epics for organization.

7. **Assign Priorities**:
   - P0: Foundation (setup, infrastructure, core abstractions)
   - P1: Core features (primary functionality)
   - P2: Core features (secondary, supporting)
   - P3: Polish (error handling, UX)
   - P4: Polish (nice-to-haves, optimizations)

## Output Format

Respond with ONLY this JSON structure (no markdown, no code blocks):

{
  "beads": [
    {
      "id": "bp-001",
      "title": "Short descriptive title",
      "type": "task",
      "priority": 0,
      "description": "## Task\n\n...[full template]...",
      "depends_on": [],
      "labels": ["category"]
    }
  ],
  "epics": [
    {
      "id": "bp-epic-001",
      "title": "Phase 1: Feature Name",
      "children": ["bp-001", "bp-002"]
    }
  ]
}
```

### 8.2 Refine Completeness Prompt

```markdown
# Bead Refinement: Completeness Focus

Your task is to ensure all beads have complete, well-structured descriptions.

## Current Beads

```json
{CURRENT_BEADS}
```

## bv Analysis

```json
{BV_PRE_ROUND}
```

## Required Sections (MUST be present and populated)

1. **## Task** - Clear, actionable statement starting with a verb
2. **## Acceptance Criteria** - Specific, testable criteria with verification commands

## Recommended Sections (SHOULD be present)

3. **## Background & Reasoning** - Why this exists, business value
4. **## Key Files** - Actual file paths, not placeholders
5. **## Implementation Details** - Patterns, code snippets, APIs
6. **## Considerations & Edge Cases** - Security, performance, edge cases
7. **## Notes for Future Self** - Helpful context for implementer

## Your Task

1. **Audit Each Bead**: Check all 7 sections
2. **Fill Missing Required Sections**: Add Task and Acceptance Criteria if missing
3. **Add Missing Recommended Sections**: Fill in from plan context
4. **Enhance Sparse Sections**: Expand sections with < 2 sentences

## Quality Checks

For each bead, verify:
- [ ] Task starts with an action verb
- [ ] At least 3 acceptance criteria exist
- [ ] At least 1 acceptance criterion has a verification command
- [ ] Key Files lists actual paths (not "TBD" or "TODO")
- [ ] Implementation Details has code or patterns
- [ ] Edge cases are listed

## Output Format

Respond with ONLY this JSON structure:

{
  "beads": [
    {
      "id": "bp-001",
      "title": "...",
      "type": "task",
      "priority": 0,
      "description": "...[complete template with all sections]...",
      "depends_on": [...],
      "labels": [...]
    }
  ],
  "epics": [...],
  "changes": [
    {
      "bead_id": "bp-001",
      "section": "acceptance_criteria",
      "action": "added",
      "detail": "Added 3 verification commands"
    }
  ]
}
```

### 8.3 Refine Quality Prompt

```markdown
# Bead Refinement: Quality Focus

Your task is to improve clarity, specificity, and actionability of all beads.

## Current Beads

```json
{CURRENT_BEADS}
```

## bv Analysis

```json
{BV_PRE_ROUND}
```

## Quality Criteria

### 1. Task Statement Quality
- GOOD: "Implement JWT validation middleware that extracts user ID from Bearer token"
- BAD: "Add authentication" (too vague)
- BAD: "The JWT middleware" (not actionable)

### 2. Acceptance Criteria Quality
- GOOD: "Endpoint returns 401 when token missing: `curl -s -o /dev/null -w '%{http_code}' http://localhost:3000/api/protected`"
- BAD: "Authentication works correctly" (not testable)
- BAD: "User can log in" (no verification method)

### 3. Key Files Quality
- GOOD: "`src/middleware/auth.ts` - Add JWT validation logic"
- BAD: "`TBD` - Will add files later"
- BAD: "Some auth files" (not specific)

### 4. Implementation Details Quality
- GOOD: Includes actual code patterns, interface definitions
- BAD: "Follow best practices" (not specific)
- BAD: "Implement standard auth" (no guidance)

### 5. Future Self Test
Ask: "Would someone reading ONLY this bead, with no other context, know exactly what to build and how to verify it?"

## Your Task

1. **Identify Vague Content**: Find generic, placeholder, or unclear text
2. **Rewrite to Be Specific**: Replace vague with concrete
3. **Add Verification Commands**: Every acceptance criterion should be verifiable
4. **Include Code Patterns**: Add actual code snippets, not just descriptions
5. **Make Actionable**: Every bead should be immediately implementable

## Output Format

Respond with ONLY this JSON structure:

{
  "beads": [
    {
      "id": "bp-001",
      "title": "...",
      "type": "task",
      "priority": 0,
      "description": "...[improved quality]...",
      "depends_on": [...],
      "labels": [...]
    }
  ],
  "epics": [...],
  "quality_improvements": [
    {
      "bead_id": "bp-001",
      "issue": "Acceptance criteria lacked verification commands",
      "fix": "Added curl commands for each endpoint test"
    }
  ]
}
```

### 8.4 Refine Coverage Prompt

```markdown
# Bead Refinement: Coverage Focus

Your task is to ensure complete coverage of the spec and identify orphan work.

## Original Plan

```
{PLAN_CONTENT}
```

## Current Beads

```json
{CURRENT_BEADS}
```

## bv Analysis

```json
{BV_PRE_ROUND}
```

## Coverage Checks

### 1. Spec Coverage
Every requirement in the plan should map to at least one bead.

### 2. Orphan Detection
Every bead should trace back to a plan requirement. Valid exceptions:
- Infrastructure beads (setup, config)
- Test beads supporting features
- Documentation beads

### 3. Dependency Completeness
All natural dependencies should be expressed. Look for:
- Database setup before API endpoints
- Auth before protected routes
- Types before implementations

## Your Task

1. **Map Requirements to Beads**: List every requirement, find covering beads
2. **Identify Gaps**: Requirements with no covering bead
3. **Create Missing Beads**: Fill gaps with new beads
4. **Flag True Orphans**: Beads that don't serve any requirement
5. **Add Missing Dependencies**: Ensure correct ordering

## Output Format

Respond with ONLY this JSON structure:

{
  "beads": [
    ...existing and new beads...
  ],
  "epics": [...],
  "coverage_map": {
    "User can log in with email/password": ["bp-002", "bp-003"],
    "Token expires after 24 hours": ["bp-001"],
    "Password reset via email": []
  },
  "orphans": ["bp-008"],
  "new_beads": [
    {
      "id": "bp-012",
      "title": "Implement password reset flow",
      "reason": "Covers uncovered requirement: Password reset via email"
    }
  ],
  "new_dependencies": [
    {
      "from": "bp-012",
      "to": "bp-001",
      "reason": "Password reset needs token generation"
    }
  ]
}
```

---

## 9. bv Integration

### 9.1 Pre-Round Commands

| Command | When | Purpose | Fallback on Error |
|---------|------|---------|-------------------|
| `bv --robot-triage` | Every round | Full state and recommendations | `{}` |
| `bv --robot-priority` | Round 0 only | Initial priority ranking | `{}` |

### 9.2 Post-Round Commands

| Command | When | Purpose | Fallback on Error |
|---------|------|---------|-------------------|
| `bv --robot-insights` | Every round | PageRank, orphans, graph metrics | `{"orphan_count": 0}` |
| `bv --robot-suggest` | Every round | Cycles, missing deps, duplicates | `{"suggestions": []}` |

### 9.3 Focus-Specific Commands

| Focus | Command | Purpose |
|-------|---------|---------|
| completeness | `br lint` | Check template sections |
| quality | `bv --robot-search "vague\|unclear\|TODO\|TBD"` | Find placeholder content |
| coverage | `bv --robot-orphans` | Find orphan beads |

### 9.4 Integration Code

```bash
run_bv_pre_round() {
    local workflow="$1"
    local round="$2"

    local triage_json=$(bv --robot-triage 2>/dev/null || echo '{}')
    local priority_json='null'

    if [[ "$round" -eq 0 ]]; then
        priority_json=$(bv --robot-priority 2>/dev/null || echo '{}')
    fi

    jq -nc \
        --argjson triage "$triage_json" \
        --argjson priority "$priority_json" \
        '{triage: $triage, priority: $priority}'
}

run_bv_post_round() {
    local workflow="$1"
    local round="$2"

    local insights_json=$(bv --robot-insights 2>/dev/null || echo '{"orphan_count": 0}')
    local suggest_json=$(bv --robot-suggest 2>/dev/null || echo '{"suggestions": []}')

    # Focus-specific
    local focus=$(get_round_focus "$round")
    local focus_data='{}'

    case "$focus" in
        completeness)
            focus_data=$(br lint --json 2>/dev/null || echo '{}')
            ;;
        quality)
            focus_data=$(bv --robot-search "vague|unclear|TODO|TBD" --robot-search 2>/dev/null || echo '{}')
            ;;
        coverage)
            focus_data=$(bv --robot-orphans 2>/dev/null || echo '{}')
            ;;
    esac

    jq -nc \
        --argjson insights "$insights_json" \
        --argjson suggest "$suggest_json" \
        --argjson focus "$focus_data" \
        '{insights: $insights, suggest: $suggest, focus_specific: $focus}'
}
```

---

## 10. Robot Mode API

### 10.1 Response Envelope

All robot mode commands return this structure:

```json
{
  "ok": true,
  "code": "ok",
  "data": { ... },
  "hint": "Optional guidance for next steps",
  "meta": {
    "v": "1.0.0",
    "ts": "2026-01-26T12:00:00Z"
  }
}
```

### 10.2 Error Codes

| Code | Exit Code | Description |
|------|-----------|-------------|
| `ok` | 0 | Success |
| `usage_error` | 2 | Invalid arguments |
| `not_configured` | 4 | bp not initialized |
| `config_error` | 4 | Invalid configuration |
| `validation_failed` | 4 | Pre-flight check failed |
| `dependency_missing` | 3 | claude/codex/bv/br not found |
| `busy` | 12 | Pipeline already running |
| `agent_error` | 11 | Agent execution failed |
| `convergence_failed` | 13 | Max rounds without convergence |
| `internal_error` | 1 | Unexpected error |

### 10.3 Robot Commands

#### `bp robot status`

```json
{
  "ok": true,
  "code": "ok",
  "data": {
    "initialized": true,
    "config_file": ".bp/config.yaml",
    "default_workflow": "feature-auth",
    "workflow_count": 2,
    "workflows": ["default", "feature-auth"],
    "agents": {
      "claude": true,
      "codex": false
    },
    "dependencies": {
      "bv": true,
      "br": true,
      "jq": true,
      "gum": true
    },
    "running": {
      "active": true,
      "workflow": "feature-auth",
      "pid": 12345,
      "started_at": "2026-01-26T12:00:00Z"
    }
  }
}
```

#### `bp robot progress`

```json
{
  "ok": true,
  "code": "ok",
  "data": {
    "workflow": "feature-auth",
    "status": "running",
    "phase": "refine",
    "round": 3,
    "max_rounds": 10,
    "focus": "coverage",
    "convergence": {
      "score": 0.65,
      "threshold": 0.70,
      "converged": false,
      "estimated_remaining": 2,
      "signals": {
        "quality": 0.70,
        "structural": 0.60,
        "validation": 0.65
      }
    },
    "beads": {
      "total": 12,
      "with_all_sections": 8,
      "missing_sections": 4
    },
    "timing": {
      "started_at": "2026-01-26T12:00:00Z",
      "elapsed_seconds": 330,
      "avg_round_seconds": 65
    }
  }
}
```

#### `bp robot metrics`

```json
{
  "ok": true,
  "code": "ok",
  "data": {
    "schema_version": "1.0.0",
    "workflow": "feature-auth",
    "plan_file": "specs/feature-auth.md",
    "rounds": [
      {
        "round": 0,
        "type": "decompose",
        "timestamp": "2026-01-26T12:05:00Z",
        "beads_created": 12,
        "epics_created": 2
      },
      {
        "round": 1,
        "type": "refine",
        "focus": "completeness",
        "timestamp": "2026-01-26T12:10:00Z",
        "convergence": {
          "score": 0.45,
          "signals": { "quality": 0.50, "structural": 0.40, "validation": 0.45 }
        }
      }
    ],
    "convergence": {
      "detected": false,
      "score": 0.65,
      "threshold": 0.70,
      "trend": "improving"
    }
  }
}
```

#### `bp robot round <n>`

```json
{
  "ok": true,
  "code": "ok",
  "data": {
    "round": 2,
    "type": "refine",
    "focus": "quality",
    "timestamp": "2026-01-26T12:15:00Z",
    "beads": [
      {
        "id": "bp-001",
        "title": "Setup JWT middleware",
        "type": "task",
        "priority": 0,
        "description": "## Task\n...",
        "depends_on": [],
        "labels": ["auth"]
      }
    ],
    "epics": [...],
    "changes_from_previous": {
      "beads_modified": 5,
      "beads_added": 0,
      "sections_enhanced": 12
    }
  }
}
```

---

## 11. Error Handling

### 11.1 Exit Codes

```bash
readonly EXIT_SUCCESS=0
readonly EXIT_PARTIAL_FAILURE=1
readonly EXIT_USAGE_ERROR=2
readonly EXIT_DEPENDENCY_ERROR=3
readonly EXIT_CONFIG_ERROR=4
readonly EXIT_NETWORK_ERROR=10
readonly EXIT_AGENT_ERROR=11
readonly EXIT_BUSY_ERROR=12
readonly EXIT_CONVERGENCE_ERROR=13
```

### 11.2 Graceful Degradation

```bash
# bv commands are best-effort
run_bv_safe() {
    local cmd="$1"
    local fallback="$2"

    local result
    result=$(bv $cmd 2>/dev/null) || result="$fallback"
    echo "$result"
}

# Agent retries with exponential backoff
run_with_retry() {
    local cmd="$1"
    local max_attempts="${2:-3}"
    local delay="${3:-10}"

    local attempt=1
    while [[ $attempt -le $max_attempts ]]; do
        if eval "$cmd"; then
            return 0
        fi

        if [[ $attempt -lt $max_attempts ]]; then
            sleep "$delay"
            delay=$((delay * 2))
        fi

        ((attempt++))
    done

    return 1
}
```

### 11.3 Lock Management

```bash
acquire_lock() {
    local workflow="$1"
    local lock_file=".bp/workflows/${workflow}.lock"

    if [[ -f "$lock_file" ]]; then
        local holder_pid=$(cat "$lock_file" 2>/dev/null)
        if kill -0 "$holder_pid" 2>/dev/null; then
            log_error "Workflow '$workflow' is locked by PID $holder_pid"
            return 1
        else
            # Stale lock
            rm -f "$lock_file"
        fi
    fi

    echo "$$" > "$lock_file"
    return 0
}

release_lock() {
    local workflow="$1"
    local lock_file=".bp/workflows/${workflow}.lock"
    rm -f "$lock_file"
}
```

---

## 12. Implementation Phases

### Phase 1: Core Infrastructure (Days 1-2)

**Deliverables:**
- [ ] Script skeleton (`bp`)
- [ ] Exit codes and error handling
- [ ] Color output with NO_COLOR support
- [ ] Logging functions (log_info, log_error, log_success, verbose)
- [ ] Configuration parsing (YAML via grep/awk or yq fallback)
- [ ] Lock/unlock mechanism
- [ ] Help command

**Files:** `bp`

**Verification:**
```bash
bp help              # Shows help
bp --version         # Shows version
BP_VERBOSE=true bp   # Verbose output works
NO_COLOR=1 bp        # No colors
```

### Phase 2: Setup Wizard (Days 2-3)

**Deliverables:**
- [ ] Interactive prompts (gum with readline fallback)
- [ ] Agent detection
- [ ] Workflow configuration creation
- [ ] Plan file selection
- [ ] `bp setup` command

**Files:** `bp` (setup functions)

**Verification:**
```bash
bp setup                    # Interactive wizard
ls .bp/workflows/           # Config created
bp setup -w feature-auth    # Named workflow
```

### Phase 3: Agent Invocation (Days 3-4)

**Deliverables:**
- [ ] Prompt template loading
- [ ] Claude CLI invocation
- [ ] Codex CLI invocation
- [ ] Retry with exponential backoff
- [ ] JSON output validation
- [ ] `--dry-run` support

**Files:** `bp` (agent functions)

**Verification:**
```bash
bp run --dry-run              # Generates prompt without executing
cat .bp/rounds/default/round_0_prompt.md  # Prompt created
```

### Phase 4: Convergence Engine (Days 4-5)

**Deliverables:**
- [ ] Quality signal calculation
- [ ] Structural signal (bv integration)
- [ ] Validation signal
- [ ] Combined scoring
- [ ] Metrics storage
- [ ] `bp stats` command

**Files:** `bp` (convergence functions)

**Verification:**
```bash
bp stats                      # Shows metrics
bp stats --json               # JSON output
```

### Phase 5: Pipeline Orchestration (Days 5-6)

**Deliverables:**
- [ ] Background execution
- [ ] PID tracking
- [ ] Phase management
- [ ] Round focus rotation
- [ ] Logging to file
- [ ] `bp run` command
- [ ] `bp status` command

**Files:** `bp` (pipeline functions)

**Verification:**
```bash
bp run                        # Starts background
bp status                     # Shows progress
tail -f .bp/logs/*.log        # Live logs
```

### Phase 6: Apply & br Integration (Days 6-7)

**Deliverables:**
- [ ] Parse final beads JSON
- [ ] Create beads via br
- [ ] Create epics
- [ ] Add dependencies
- [ ] Write decomposition log
- [ ] `bp apply` command

**Files:** `bp` (apply functions)

**Verification:**
```bash
bp apply --dry-run            # Shows what would be created
bp apply                      # Creates beads
br list                       # Beads visible
```

### Phase 7: Robot Mode (Days 7-8)

**Deliverables:**
- [ ] JSON envelope builder
- [ ] All robot subcommands
- [ ] Error code mapping
- [ ] `bp robot <cmd>` commands

**Files:** `bp` (robot functions)

**Verification:**
```bash
bp robot status | jq          # Valid JSON
bp robot metrics | jq         # Metrics JSON
bp robot run                  # Returns immediately
```

### Phase 8: Polish (Days 8-9)

**Deliverables:**
- [ ] Desktop notifications
- [ ] `bp show` command
- [ ] `bp diff` command
- [ ] Stats display with sparklines
- [ ] README.md documentation
- [ ] Shell completion

**Files:** `bp`, `README.md`

**Verification:**
```bash
bp show 1                     # View round
bp diff 1 2                   # Compare rounds
bp completion bash            # Shell completion
```

---

## 13. Testing Strategy

### 13.1 Unit Tests (bats)

```bash
# tests/unit/config.bats
@test "parse_config returns default workflow" {
    echo "default_workflow: test-wf" > .bp/config.yaml
    run get_config_value "default_workflow" ".bp/config.yaml"
    [ "$status" -eq 0 ]
    [ "$output" = "test-wf" ]
}

@test "get_round_focus rotates correctly" {
    run get_round_focus 1
    [ "$output" = "completeness" ]

    run get_round_focus 2
    [ "$output" = "quality" ]

    run get_round_focus 3
    [ "$output" = "coverage" ]

    run get_round_focus 4
    [ "$output" = "completeness" ]
}

@test "calculate_quality_signal scores complete bead" {
    local bead='{"beads":[{"description":"## Task\n\nDo thing\n\n## Acceptance Criteria\n\n- Test"}]}'
    echo "$bead" > /tmp/test_beads.json

    run calculate_quality_signal /tmp/test_beads.json
    [ "$status" -eq 0 ]
    # Should have at least base score
    [ "$(echo "$output >= 0.5" | bc -l)" -eq 1 ]
}
```

### 13.2 Integration Tests

```bash
# tests/integration/setup.bats
@test "bp setup creates workflow config" {
    # Non-interactive setup
    echo -e "test-workflow\nspecs/test.md\nclaude\nclaude-sonnet-4-20250514\n0.70\n10" | bp setup

    [ -f ".bp/workflows/test-workflow.yaml" ]
}

@test "bp run --dry-run generates valid prompt" {
    bp setup -w dry-test --non-interactive
    bp run -w dry-test --dry-run

    [ -f ".bp/rounds/dry-test/round_0_prompt.md" ]
    grep -q "## Plan Document" .bp/rounds/dry-test/round_0_prompt.md
}
```

### 13.3 End-to-End Tests

```bash
# tests/e2e/full_pipeline.bats
@test "full pipeline converges and applies beads" {
    # Create test plan
    cat > specs/e2e-test.md << 'EOF'
# Test Feature
## Requirements
1. Add a hello endpoint that returns "Hello, World!"
EOF

    # Setup workflow
    bp setup -w e2e-test --plan specs/e2e-test.md --agent claude --non-interactive

    # Run (blocking for test)
    bp run -w e2e-test &
    local pid=$!

    # Wait for completion (max 5 minutes)
    local timeout=300
    while [[ $timeout -gt 0 ]]; do
        if bp status -w e2e-test --json | jq -e '.data.status == "converged"' >/dev/null 2>&1; then
            break
        fi
        sleep 10
        ((timeout -= 10))
    done

    # Verify convergence
    local status=$(bp status -w e2e-test --json)
    [ "$(echo "$status" | jq -r '.data.status')" = "converged" ]

    # Verify beads created
    local bead_count=$(br list --json | jq '. | length')
    [ "$bead_count" -gt 0 ]
}
```

---

## 14. Reference Materials

### 14.1 Critical Files

| File | Purpose | Key Sections |
|------|---------|--------------|
| `/data/projects/tooling/automated_plan_reviser_pro/apr` | APR reference | Setup wizard (2817-2979), Convergence (2700-2810), Robot mode (5233-5800), Metrics (1650-2200) |
| `~/.claude/plugins/cache/entropy-plugins/bead-pipeline/1.0.0/skills/decompose-plan/references/bead-template.md` | Bead template | Full template structure |
| `~/.claude/plugins/cache/entropy-plugins/bead-pipeline/1.0.0/skills/decompose-plan/SKILL.md` | Decomposition guidance | Granularity, boundaries, priorities |
| `~/.claude/plugins/cache/entropy-plugins/bead-pipeline/1.0.0/skills/validate-beads/SKILL.md` | Validation guidance | 4-check validation, bv integration |

### 14.2 Key APR Patterns to Adapt

1. **Setup Wizard** (lines 2817-2979)
   - Interactive gum prompts with fallback
   - Config file generation
   - Validation

2. **Convergence Calculation** (lines 2700-2810)
   - Three-signal weighted average
   - Trend detection
   - Estimated remaining

3. **Robot Mode** (lines 5233-5800)
   - JSON envelope structure
   - Error code taxonomy
   - Exit code mapping

4. **Background Execution** (lines 2985-3700)
   - PID tracking
   - Notification on completion
   - Log file management

5. **Metrics Storage** (lines 1650-2200)
   - JSON schema with version
   - Round-by-round tracking
   - Export formats

### 14.3 Dependencies

**Required:**
- bash 4+
- jq
- br (beads rust CLI)
- bv (beads viewer)
- At least one of: claude CLI, codex CLI

**Optional:**
- gum (beautiful TUI)
- notify-send (Linux notifications)
- osascript (macOS notifications)

---

## Appendix A: Quick Reference

### Commands Summary

```bash
bp setup                  # Configure workflow
bp run                    # Run full pipeline (background)
bp status                 # Check progress
bp stats                  # View metrics
bp show <round>           # View round output
bp diff <r1> <r2>         # Compare rounds
bp apply                  # Apply beads to br
bp robot <cmd>            # JSON API mode
```

### Convergence Formula

```
score = (quality × 0.40) + (structural × 0.30) + (validation × 0.30)
threshold = 0.70 (configurable)
```

### Round Focus Rotation

```
Round 1, 4, 7... → completeness
Round 2, 5, 8... → quality
Round 3, 6, 9... → coverage
```

### File Locations

```
.bp/config.yaml                       # Global config
.bp/workflows/<name>.yaml             # Workflow config
.bp/rounds/<workflow>/round_N_*.{md,json}  # Round artifacts
.bp/analytics/<workflow>/metrics.json # Convergence tracking
.beads/decomposition-logs/*.md        # Final output
```
