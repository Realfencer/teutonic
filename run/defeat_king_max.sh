#!/usr/bin/env bash
# Maximum-scale Quasar king challenger pipeline (multi-GPU, bf16 LoRA).
#
# Target hardware: 8× H100 80GB or 8× B200 (matches train_challenger.py defaults).
# Set N_GPUS and STEP2_DEVICE to match your box before running.
#
# Usage:
#   N_GPUS=8 ./run/defeat_king_max.sh all
#   ./run/defeat_king_max.sh step2 step3 step4 step5 step6
#   ./run/defeat_king_max_iter.sh          # multi-seed refinement loop

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

export TEUTONIC_ROOT="${TEUTONIC_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
export TEUTONIC_WORK="${TEUTONIC_WORK:-/workspace/teutonic-mining/work-max}"
export KING_DIR="${KING_DIR:-${TEUTONIC_WORK}/king}"
export DATASET_CACHE="${DATASET_CACHE:-/workspace/teutonic-mining/cache/datasets}"
export DATASETS_CONFIG="${DATASETS_CONFIG:-${SCRIPT_DIR}/defeat_king_max_datasets.json}"

# --- scoring: use every GPU ---
export N_GPUS="${N_GPUS:-8}"
export N_SCORE="${N_SCORE:-500000}"
export N_SHARDS_PER_DATASET="${N_SHARDS_PER_DATASET:-50}"
export STEP2_PER_DEVICE_BATCH_SIZE="${STEP2_PER_DEVICE_BATCH_SIZE:-16}"
# Comma-separated device ids, e.g. 0,1,2,3,4,5,6,7
if [[ -z "${STEP2_DEVICE:-}" ]]; then
  _gpus=()
  for ((i = 0; i < N_GPUS; i++)); do _gpus+=("cuda:${i}"); done
  export STEP2_DEVICE="$(
    IFS=,
    echo "${_gpus[*]}"
  )"
fi
export DEVICE="${DEVICE:-cuda:0}"

# --- curriculum: large hard-example pool ---
export TRAIN_PER_ITER="${TRAIN_PER_ITER:-400000}"
export VAL_SIZE="${VAL_SIZE:-10000}"

# --- bf16 LoRA (no QLoRA quant loss) + DoRA at high rank ---
export LORA_TARGET_MODULES="${LORA_TARGET_MODULES:-q_proj,k_proj,v_proj,o_proj,in_proj_qkv,in_proj_z,in_proj_a,in_proj_b,out_proj,gate_proj,up_proj,down_proj}"
export LORA_R="${LORA_R:-64}"
export LORA_ALPHA="${LORA_ALPHA:-128}"
export LORA_DROPOUT="${LORA_DROPOUT:-0.05}"
export LORA_INIT="${LORA_INIT:-pissa}"
export LORA_USE_QLORA="${LORA_USE_QLORA:-0}"
export LORA_USE_UNSLOTH="${LORA_USE_UNSLOTH:-0}"
export LORA_USE_DORA="${LORA_USE_DORA:-1}"
export LORA_USE_RSLORA="${LORA_USE_RSLORA:-1}"
export LORA_USE_LORAPLUS="${LORA_USE_LORAPLUS:-1}"
export LORAPLUS_LR_RATIO="${LORAPLUS_LR_RATIO:-16}"

# --- training throughput (effective batch ≈ N_GPUS × MICRO_BATCH × GRAD_ACCUM) ---
export MICRO_BATCH="${MICRO_BATCH:-4}"
export GRAD_ACCUM="${GRAD_ACCUM:-4}"
export LR="${LR:-2e-5}"
export EPOCHS="${EPOCHS:-2}"
export WARMUP_RATIO="${WARMUP_RATIO:-0.03}"
export WEIGHT_DECAY="${WEIGHT_DECAY:-0.01}"
export EVAL_STEPS="${EVAL_STEPS:-200}"
export SAVE_TOTAL_LIMIT="${SAVE_TOTAL_LIMIT:-3}"

# --- offline eval (validator uses N=5000; run production dry-run separately) ---
export N_EVAL="${N_EVAL:-5000}"
export N_BOOTSTRAP="${N_BOOTSTRAP:-10000}"
export BATCH_SIZE="${BATCH_SIZE:-16}"
export RANDOM_SHARDS="${RANDOM_SHARDS:-0}"
export EVAL_SHARD_START="${EVAL_SHARD_START:-0}"

TOKENIZER_REPO="${TOKENIZER_REPO:-silx-ai/Quasar-10B}"

ensure_tokenizer() {
  if [[ "${SKIP_TOKENIZER:-0}" == "1" ]]; then
    return 0
  fi
  if [[ -f "${KING_DIR}/tokenizer.json" ]]; then
    return 0
  fi
  echo "King dir missing tokenizer — downloading from ${TOKENIZER_REPO}"
  if command -v hf >/dev/null 2>&1; then
    hf download "${TOKENIZER_REPO}" \
      tokenizer.json tokenizer_config.json special_tokens_map.json \
      --local-dir "${KING_DIR}"
  elif command -v huggingface-cli >/dev/null 2>&1; then
    huggingface-cli download "${TOKENIZER_REPO}" \
      tokenizer.json tokenizer_config.json special_tokens_map.json \
      --local-dir "${KING_DIR}"
  else
    echo "WARNING: hf / huggingface-cli not found; install tokenizer into ${KING_DIR} manually." >&2
  fi
}

ensure_tokenizer

exec "${SCRIPT_DIR}/run_mining_steps.sh" "${@:-all}"
