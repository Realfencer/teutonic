#!/usr/bin/env bash
# Multi-seed full fine-tune refinement loop.
#
# Usage:
#   N_GPUS=8 MAX_ROUNDS=6 ./run/defeat_king_full_iter.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PARENT_WORK="${TEUTONIC_WORK:-/workspace/teutonic-mining/work-full}"
MAX_ROUNDS="${MAX_ROUNDS:-6}"
TARGET_LCB="${TARGET_LCB:-0.0030}"
BASE_SEED="${BASE_SEED:-$(date +%s)}"

best_lcb="-999"
best_round=""

for round in $(seq 1 "${MAX_ROUNDS}"); do
  export SEED=$((BASE_SEED + round * 9973))
  export STEP4_SEED="${SEED}"
  round_work="${PARENT_WORK}/round_${round}"
  export TEUTONIC_WORK="${round_work}"
  export TRAIN_OUT_DIR="${round_work}/train_out"
  export MERGED_DIR="${round_work}/merged"

  echo "=== full FT round ${round}/${MAX_ROUNDS} seed=${SEED} ==="

  if [[ ! -d "${round_work}/king" && -d "${PARENT_WORK}/king" ]]; then
    mkdir -p "${round_work}"
    ln -sfn "${PARENT_WORK}/king" "${round_work}/king"
  elif [[ ! -d "${round_work}/king" && -d /workspace/teutonic-mining/work-stepwise/king ]]; then
    mkdir -p "${round_work}"
    ln -sfn /workspace/teutonic-mining/work-stepwise/king "${round_work}/king"
  fi

  if [[ ! -f "${round_work}/curriculum/train.jsonl" ]]; then
    if [[ -f "${PARENT_WORK}/curriculum/train.jsonl" ]]; then
      mkdir -p "${round_work}/curriculum"
      ln -sfn "${PARENT_WORK}/curriculum/train.jsonl" "${round_work}/curriculum/train.jsonl"
      ln -sfn "${PARENT_WORK}/curriculum/val.jsonl" "${round_work}/curriculum/val.jsonl"
    else
      echo "Run defeat_king_full.sh step2 step3 first." >&2
      exit 1
    fi
  fi

  "${SCRIPT_DIR}/defeat_king_full.sh" step4 step5 step6

  verdict="${round_work}/verdict.json"
  read -r lcb accepted mu_hat < <(
    python3 -c "import json; v=json.load(open('${verdict}')); print(v.get('lcb',-999), v.get('accepted',False), v.get('mu_hat',0))"
  )
  echo "round ${round}: mu_hat=${mu_hat} lcb=${lcb} accepted=${accepted}"

  if python3 -c "exit(0 if float('${lcb}') > float('${best_lcb}') else 1)"; then
    best_lcb="${lcb}"
    best_round="${round}"
    rm -rf "${PARENT_WORK}/best_merged"
    cp -a "${round_work}/merged" "${PARENT_WORK}/best_merged"
    cp "${verdict}" "${PARENT_WORK}/best_verdict.json"
  fi

  if [[ "${accepted}" == "True" ]] && python3 -c "exit(0 if float('${lcb}') >= float('${TARGET_LCB}') else 1)"; then
    echo "SUCCESS round ${round}: lcb=${lcb} — challenger at ${round_work}/merged"
    exit 0
  fi
done

echo "Done. Best round ${best_round} lcb=${best_lcb} → ${PARENT_WORK}/best_merged"
exit 1
