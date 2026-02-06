#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: bp-score.sh --insights <file> --suggest <file>" >&2
  exit 1
}

insights=""
suggest=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --insights) insights="$2"; shift 2 ;;
    --suggest) suggest="$2"; shift 2 ;;
    *) usage ;;
  esac
 done

if [[ -z "$insights" || -z "$suggest" ]]; then
  usage
fi

orphan_count=$(jq '.orphan_count // 0' "$insights")
total_beads=$(jq '.total_beads // 0' "$insights")

if [[ "$total_beads" -le 0 ]]; then
  structural="0.50"
else
  structural=$(awk -v o="$orphan_count" -v t="$total_beads" 'BEGIN{score=1-(o/t); if(score<0)score=0; if(score>1)score=1; printf "%.2f", score}')
fi

cycles=$(jq '[.suggestions[]? | select(.type=="cycle")] | length' "$suggest")
missing=$(jq '[.suggestions[]? | select(.type=="dependency")] | length' "$suggest")
dupes=$(jq '[.suggestions[]? | select(.type=="duplicate")] | length' "$suggest")
weighted=$((cycles*3 + missing*2 + dupes))
max_expected=15
validation=$(awk -v w="$weighted" -v m="$max_expected" 'BEGIN{score=1-(w/m); if(score<0)score=0; if(score>1)score=1; printf "%.2f", score}')

# quality placeholder (0.70) until a better metric is defined
quality="0.70"

score=$(awk -v q="$quality" -v s="$structural" -v v="$validation" 'BEGIN{printf "%.2f", (q*0.40)+(s*0.30)+(v*0.30)}')

jq -nc --argjson score "$score" --argjson q "$quality" --argjson s "$structural" --argjson v "$validation" '{score:$score, signals:{quality:$q, structural:$s, validation:$v}}'
