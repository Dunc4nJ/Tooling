#!/usr/bin/env bats

@test "bp help exits 0" {
  run ./bp help
  [ "$status" -eq 0 ]
}

@test "bp robot status outputs json" {
  run ./bp robot status
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.ok' >/dev/null
}
