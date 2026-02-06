# BP Orchestrator Checklist

## Inputs
- [ ] Plan path exists
- [ ] Workflow name chosen
- [ ] Max rounds + threshold chosen
- [ ] Provider chosen (Claude or Codex)

## Setup
- [ ] Create `.bp/decomposition/`
- [ ] Create `.bp/rounds/<workflow>/`
- [ ] Ensure `.beads` exists (run `br init` if needed)

## Decompose
- [ ] Spawn decompose subagent (bp-decompose skill)
- [ ] Verify `.bp/decomposition/<workflow>.md` created

## Validation Loop
- [ ] For round N: spawn validate subagent (bp-validate skill)
- [ ] Verify `.bp/rounds/<workflow>/round_N.md`
- [ ] Compute convergence score using `bv --robot-insights` + `bv --robot-suggest`
- [ ] Stop if score ≥ threshold

## Outputs
- [ ] Write `.bp/rounds/<workflow>/converged_round`
