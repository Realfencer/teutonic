#!/usr/bin/env bash
# Multi-seed refinement: re-run train → merge → eval until LCB clears the bar
# or MAX_ROUNDS is exhausted. Requires step1–3 already done (or king + curriculum).
#
# Usage:
#   N_GPUS=8 ./run/defeat_king_max_iter.sh
#   TARGET_LCB=0.0035 MAX_ROUNDS=10 ./run/defeat_king_max_iter.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export TEUTONIC_WORK="${TEUTONIC_WORK:-/workspace/teutonic-mining/work-max}"
PARENT_WORK="${TEUTONIC_WORK}"
MAX_ROUNDS="${MAX_ROUNDS:-8}"
TARGET_LCB="${TARGET_LCB:-0.0030}"
BASE_SEED="${BASE_SEED:-$(date +%s)}"

best_lcb="-999"
best_round=""

for round in $(seq 1 "${MAX_ROUNDS}"); do
  export SEED=$((BASE_SEED + round * 9973))
  export STEP4_SEED="${SEED}"
  round_work="${TEUTONIC_WORK}/round_${round}"
  export TEUTONIC_WORK="${round_work}"
  export LORA_OUT_DIR="${round_work}/lora_out"
  export MERGED_DIR="${round_work}/merged"

  echo "=== round ${round}/${MAX_ROUNDS} seed=${SEED} work=${round_work} ==="

  if [[ ! -d "${round_work}/king" && -d "/workspace/teutonic-mining/work-stepwise/king" ]]; then
    mkdir -p "${round_work}"
    ln -sfn /workspace/teutonic-mining/work-stepwise/king "${round_work}/king"
  fi
  if [[ ! -f "${round_work}/curriculum/train.jsonl" ]]; then
    src="${PARENT_WORK}/curriculum"
    if [[ -f "${src}/train.jsonl" ]]; then
      mkdir -p "${round_work}/curriculum"
      ln -sfn "${src}/train.jsonl" "${round_work}/curriculum/train.jsonl"
      ln -sfn "${src}/val.jsonl" "${round_work}/curriculum/val.jsonl"
    else
      echo "No curriculum at ${round_work}/curriculum — run defeat_king_max.sh step3 first." >&2
      exit 1
    fi
  fi

  "${SCRIPT_DIR}/defeat_king_max.sh" step4 step5 step6

  verdict="${round_work}/verdict.json"
  if [[ ! -f "${verdict}" ]]; then
    echo "missing ${verdict}" >&2
    continue
  fi

  read -r lcb accepted mu_hat < <(
    python3 - <<PY
import json
v = json.load(open("${verdict}"))
print(v.get("lcb", -999), v.get("accepted", False), v.get("mu_hat", 0))
PY
  )

  echo "round ${round}: mu_hat=${mu_hat} lcb=${lcb} accepted=${accepted}"

  if python3 - <<PY
lcb = float("${lcb}")
print("1" if lcb > float("${best_lcb}") else "0")
PY
  | grep -q 1; then
    best_lcb="${lcb}"
    best_round="${round}"
    cp -a "${round_work}/merged" "${PARENT_WORK}/best_merged"
    cp "${verdict}" "${PARENT_WORK}/best_verdict.json"
  fi

  if [[ "${accepted}" == "True" ]] && python3 - <<PY
print("1" if float("${lcb}") >= float("${TARGET_LCB}") else "0")
PY
  | grep -q 1; then
    echo "SUCCESS: round ${round} lcb=${lcb} >= target ${TARGET_LCB}"
    echo "Merged model: ${round_work}/merged"
    exit 0
  fi
done

echo "Exhausted ${MAX_ROUNDS} rounds. Best: round ${best_round} lcb=${best_lcb}"
echo "Check best_merged/ and best_verdict.json under work-max/"
exit 1
