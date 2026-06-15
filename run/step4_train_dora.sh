#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# DoRA is implemented through PEFT's regular LoRA backend. Keep Unsloth off
# because this repository's Unsloth path rejects DoRA-specific options.
export LORA_USE_DORA="${LORA_USE_DORA:-1}"
export LORA_USE_QLORA="${LORA_USE_QLORA:-1}"
export LORA_USE_UNSLOTH="${LORA_USE_UNSLOTH:-0}"
export LORA_USE_RSLORA="${LORA_USE_RSLORA:-1}"
export LORA_USE_LORAPLUS="${LORA_USE_LORAPLUS:-1}"
export LORA_INIT="${LORA_INIT:-true}"
export MICRO_BATCH="${MICRO_BATCH:-1}"
export GRAD_ACCUM="${GRAD_ACCUM:-16}"
export LR="${LR:-8e-6}"
export LORA_TARGET_MODULES="${LORA_TARGET_MODULES:-q_proj,k_proj,v_proj,o_proj,g_proj,gk_proj.0,gk_proj.1,in_proj_qkv,in_proj_z,in_proj_a,in_proj_b,out_proj,gate_proj,up_proj,down_proj}"

exec "${SCRIPT_DIR}/step4_train_lora.sh" "$@"
