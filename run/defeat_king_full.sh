#!/usr/bin/env bash
# Ultimate Teutonic king challenger: FULL fine-tune (all 8.6B Quasar weights).
#
# Architecture is frozen (config + modeling_qwen3_5.py byte-identical to king).
# Only weights change. Requires multi-GPU + FSDP (default 8 GPUs).
#
# Usage:
#   N_GPUS=8 ./run/defeat_king_full.sh all
#   ./run/defeat_king_full.sh step2 step3 step4 step5 step6
#   ./run/defeat_king_full_iter.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export TEUTONIC_ROOT="${TEUTONIC_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
export TEUTONIC_WORK="${TEUTONIC_WORK:-/workspace/teutonic-mining/work-full}"
export KING_DIR="${KING_DIR:-${TEUTONIC_WORK}/king}"
export DATASET_CACHE="${DATASET_CACHE:-/workspace/teutonic-mining/cache/datasets}"
export DATASETS_CONFIG="${DATASETS_CONFIG:-${SCRIPT_DIR}/defeat_king_max_datasets.json}"

export TRAIN_MODE=full
export TRAIN_OUT_DIR="${TRAIN_OUT_DIR:-${TEUTONIC_WORK}/train_out}"

# --- scoring ---
export N_GPUS="${N_GPUS:-8}"
export N_SCORE="${N_SCORE:-500000}"
export N_SHARDS_PER_DATASET="${N_SHARDS_PER_DATASET:-50}"
export STEP2_PER_DEVICE_BATCH_SIZE="${STEP2_PER_DEVICE_BATCH_SIZE:-16}"
if [[ -z "${STEP2_DEVICE:-}" ]]; then
  _gpus=()
  for ((i = 0; i < N_GPUS; i++)); do _gpus+=("cuda:${i}"); done
  export STEP2_DEVICE="$(IFS=,; echo "${_gpus[*]}")"
fi
export DEVICE="${DEVICE:-cuda:0}"

# --- curriculum ---
export TRAIN_PER_ITER="${TRAIN_PER_ITER:-400000}"
export VAL_SIZE="${VAL_SIZE:-10000}"

# --- full fine-tune (FSDP on 8× H100/B200) ---
export LR="${LR:-5e-6}"
export EPOCHS="${EPOCHS:-1}"
export MICRO_BATCH="${MICRO_BATCH:-1}"
export GRAD_ACCUM="${GRAD_ACCUM:-8}"
export WARMUP_RATIO="${WARMUP_RATIO:-0.03}"
export WEIGHT_DECAY="${WEIGHT_DECAY:-0.01}"
export MAX_GRAD_NORM="${MAX_GRAD_NORM:-1.0}"
export EVAL_STEPS="${EVAL_STEPS:-200}"
export SAVE_TOTAL_LIMIT="${SAVE_TOTAL_LIMIT:-2}"
export FSDP_WRAP_CLASS="${FSDP_WRAP_CLASS:-QuasarDecoderLayer}"
export USE_FSDP="${USE_FSDP:-1}"

# --- eval ---
export N_EVAL="${N_EVAL:-5000}"
export N_BOOTSTRAP="${N_BOOTSTRAP:-10000}"
export BATCH_SIZE="${BATCH_SIZE:-16}"
export RANDOM_SHARDS="${RANDOM_SHARDS:-0}"
export EVAL_SHARD_START="${EVAL_SHARD_START:-0}"

TOKENIZER_REPO="${TOKENIZER_REPO:-silx-ai/Quasar-10B}"

ensure_tokenizer() {
  if [[ "${SKIP_TOKENIZER:-0}" == "1" || -f "${KING_DIR}/tokenizer.json" ]]; then
    return 0
  fi
  echo "Downloading tokenizer from ${TOKENIZER_REPO}"
  if command -v hf >/dev/null 2>&1; then
    hf download "${TOKENIZER_REPO}" \
      tokenizer.json tokenizer_config.json special_tokens_map.json \
      --local-dir "${KING_DIR}"
  elif command -v huggingface-cli >/dev/null 2>&1; then
    huggingface-cli download "${TOKENIZER_REPO}" \
      tokenizer.json tokenizer_config.json special_tokens_map.json \
      --local-dir "${KING_DIR}"
  else
    echo "WARNING: install hf CLI or place tokenizer files in ${KING_DIR}" >&2
  fi
}

ensure_tokenizer

exec "${SCRIPT_DIR}/run_mining_steps.sh" "${@:-all}"
