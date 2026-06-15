#!/usr/bin/env bash
# Quasar-king challenger pipeline with validator-aligned defaults.
#
# Usage:
#   ./run/defeat_king.sh              # steps 1-6
#   ./run/defeat_king.sh step4 step5 step6
#   SKIP_TOKENIZER=1 ./run/defeat_king.sh step2
#
# Overrides: any env var below can be set before invoking this script.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- paths ---
export TEUTONIC_ROOT="${TEUTONIC_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
export TEUTONIC_WORK="${TEUTONIC_WORK:-/workspace/teutonic-mining/work-stepwise}"
export KING_DIR="${KING_DIR:-${TEUTONIC_WORK}/king}"
export DATASET_CACHE="${DATASET_CACHE:-/workspace/teutonic-mining/cache/datasets}"
export DATASETS_CONFIG="${DATASETS_CONFIG:-${SCRIPT_DIR}/defeat_king_datasets.json}"

# --- data / curriculum (finewebedu-heavy plan in defeat_king_datasets.json) ---
export N_SCORE="${N_SCORE:-200000}"
export TRAIN_PER_ITER="${TRAIN_PER_ITER:-100000}"
export VAL_SIZE="${VAL_SIZE:-2000}"
export N_SHARDS_PER_DATASET="${N_SHARDS_PER_DATASET:-20}"
export STEP2_PER_DEVICE_BATCH_SIZE="${STEP2_PER_DEVICE_BATCH_SIZE:-4}"
export DEVICE="${DEVICE:-cuda:0}"
export STEP2_DEVICE="${STEP2_DEVICE:-${DEVICE}}"

# --- LoRA: full Quasar coverage + QLoRA/DoRA on 24GB GPUs ---
export LORA_TARGET_MODULES="${LORA_TARGET_MODULES:-q_proj,k_proj,v_proj,o_proj,in_proj_qkv,in_proj_z,in_proj_a,in_proj_b,out_proj,gate_proj,up_proj,down_proj}"
export LORA_R="${LORA_R:-32}"
export LORA_ALPHA="${LORA_ALPHA:-64}"
export LORA_DROPOUT="${LORA_DROPOUT:-0.05}"
export LORA_INIT="${LORA_INIT:-pissa}"
export LORA_USE_QLORA="${LORA_USE_QLORA:-1}"
export QLORA_QUANT_TYPE="${QLORA_QUANT_TYPE:-nf4}"
export LORA_USE_UNSLOTH="${LORA_USE_UNSLOTH:-1}"
export LORA_USE_DORA="${LORA_USE_DORA:-1}"
export LORA_USE_RSLORA="${LORA_USE_RSLORA:-1}"
export LORA_USE_LORAPLUS="${LORA_USE_LORAPLUS:-1}"
export LORAPLUS_LR_RATIO="${LORAPLUS_LR_RATIO:-16}"

# --- training ---
export N_GPUS="${N_GPUS:-1}"
export MICRO_BATCH="${MICRO_BATCH:-1}"
export GRAD_ACCUM="${GRAD_ACCUM:-16}"
export LR="${LR:-1e-5}"
export EPOCHS="${EPOCHS:-1}"
export WARMUP_RATIO="${WARMUP_RATIO:-0.03}"
export WEIGHT_DECAY="${WEIGHT_DECAY:-0.01}"
export EVAL_STEPS="${EVAL_STEPS:-100}"
export SAVE_TOTAL_LIMIT="${SAVE_TOTAL_LIMIT:-2}"

# --- offline eval aligned closer to validator (still not block-hash seeded) ---
export N_EVAL="${N_EVAL:-5000}"
export N_BOOTSTRAP="${N_BOOTSTRAP:-10000}"
export BATCH_SIZE="${BATCH_SIZE:-4}"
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
    return 0
  fi
}

ensure_tokenizer

exec "${SCRIPT_DIR}/run_mining_steps.sh" "${@:-all}"
