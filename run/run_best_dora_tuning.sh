#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Best local profile for the current Quasar 8.6B king on a single 24 GB GPU.
# It uses QDoRA: 4-bit base weights for memory, PEFT DoRA adapters for quality.
WORK_DEFAULT="${TEUTONIC_WORK:-/workspace/teutonic-mining/work-stepwise}"
export TEUTONIC_WORK="${WORK_DEFAULT}"
export KING_DIR="${KING_DIR:-${TEUTONIC_WORK}/king}"
export LORA_OUT_DIR="${LORA_OUT_DIR:-${TEUTONIC_WORK}/lora_out_qdora_best}"
export MERGED_DIR="${MERGED_DIR:-${TEUTONIC_WORK}/merged_qdora_best}"
export METADATA_OUT="${METADATA_OUT:-${TEUTONIC_WORK}/adapter_qdora_best.json}"

export N_SCORE="${N_SCORE:-200000}"
export STEP2_PER_DEVICE_BATCH_SIZE="${STEP2_PER_DEVICE_BATCH_SIZE:-1}"
export LM_HEAD_CHUNK="${LM_HEAD_CHUNK:-32}"
export PYTORCH_CUDA_ALLOC_CONF="${PYTORCH_CUDA_ALLOC_CONF:-expandable_segments:True}"
export TRAIN_PER_ITER="${TRAIN_PER_ITER:-80000}"
export VAL_SIZE="${VAL_SIZE:-2000}"

export N_GPUS="${N_GPUS:-1}"
export MICRO_BATCH="${MICRO_BATCH:-1}"
export GRAD_ACCUM="${GRAD_ACCUM:-16}"
export LR="${LR:-8e-6}"
export EPOCHS="${EPOCHS:-1.5}"
export WARMUP_RATIO="${WARMUP_RATIO:-0.03}"
export WEIGHT_DECAY="${WEIGHT_DECAY:-0.01}"

export LORA_R="${LORA_R:-32}"
export LORA_ALPHA="${LORA_ALPHA:-64}"
export LORA_DROPOUT="${LORA_DROPOUT:-0.03}"
export LORA_INIT="${LORA_INIT:-true}"
export LORA_USE_DORA="${LORA_USE_DORA:-1}"
export LORA_USE_QLORA="${LORA_USE_QLORA:-1}"
export QLORA_QUANT_TYPE="${QLORA_QUANT_TYPE:-nf4}"
export LORA_USE_UNSLOTH="${LORA_USE_UNSLOTH:-0}"
export LORA_USE_RSLORA="${LORA_USE_RSLORA:-1}"
export LORA_USE_LORAPLUS="${LORA_USE_LORAPLUS:-1}"
export LORAPLUS_LR_RATIO="${LORAPLUS_LR_RATIO:-16}"
export LORA_TARGET_MODULES="${LORA_TARGET_MODULES:-q_proj,k_proj,v_proj,o_proj,g_proj,gk_proj.0,gk_proj.1,in_proj_qkv,in_proj_z,in_proj_a,in_proj_b,out_proj,gate_proj,up_proj,down_proj}"

export EVAL_STEPS="${EVAL_STEPS:-100}"
export SAVE_STEPS="${SAVE_STEPS:-100}"
export SAVE_TOTAL_LIMIT="${SAVE_TOTAL_LIMIT:-3}"

export N_EVAL="${N_EVAL:-6000}"
export BATCH_SIZE="${BATCH_SIZE:-1}"
export SEQUENTIAL_MODELS="${SEQUENTIAL_MODELS:-1}"

if [[ $# -gt 0 ]]; then
  steps=("$@")
elif [[ -f "${KING_DIR}/config.json" ]]; then
  steps=(step2 step3 step4 step5 step6)
else
  steps=(all)
fi

exec "${SCRIPT_DIR}/run_mining_steps.sh" "${steps[@]}"
