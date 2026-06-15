#!/usr/bin/env python3
"""Full-parameter causal LM fine-tuning on pretokenized JSONL (seq_len=2048).

Updates every trainable weight while keeping the Quasar architecture fixed
(same config.json + custom modeling files as the king). Use torchrun for
multi-GPU; enable FSDP when more than one process is launched.
"""
from __future__ import annotations

import argparse
import os
import random

import torch
from transformers import AutoModelForCausalLM, Trainer, TrainingArguments

from train_lora_token_ids import (
    Collator,
    TokenIdsDataset,
    add_model_dir_to_pythonpath,
    load_tokenizer_optional,
    patch_transformers_masking_utils,
    preload_cuda_runtime,
    set_training_seed,
)


def _world_size() -> int:
    return int(os.environ.get("WORLD_SIZE", "1"))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-model", required=True)
    ap.add_argument("--train-data", required=True)
    ap.add_argument("--val-data", required=True)
    ap.add_argument("--output-dir", required=True)
    ap.add_argument("--seq-len", type=int, default=2048)
    ap.add_argument("--micro-batch-size", type=int, default=1)
    ap.add_argument("--grad-accum", type=int, default=8)
    ap.add_argument("--learning-rate", type=float, default=5e-6)
    ap.add_argument("--epochs", type=float, default=1.0)
    ap.add_argument("--warmup-ratio", type=float, default=0.03)
    ap.add_argument("--weight-decay", type=float, default=0.01)
    ap.add_argument("--max-grad-norm", type=float, default=1.0)
    ap.add_argument("--eval-steps", type=int, default=200)
    ap.add_argument("--save-steps", type=int, default=200)
    ap.add_argument("--save-total-limit", type=int, default=2)
    ap.add_argument("--seed", type=int, default=None)
    ap.add_argument(
        "--fsdp-wrap-class",
        default="QuasarDecoderLayer",
        help="Transformer layer class name for FSDP auto-wrap",
    )
    ap.add_argument(
        "--use-fsdp",
        action="store_true",
        help="Shard model/optimizer with FSDP (recommended for multi-GPU full FT)",
    )
    args = ap.parse_args()

    if args.seed is None:
        args.seed = random.SystemRandom().randint(101, 2**32 - 1)
        print(f"no --seed provided; generated training seed={args.seed}", flush=True)

    set_training_seed(args.seed)
    preload_cuda_runtime()
    add_model_dir_to_pythonpath(args.base_model)
    patch_transformers_masking_utils()

    tokenizer = load_tokenizer_optional(args.base_model)
    model = AutoModelForCausalLM.from_pretrained(
        args.base_model,
        torch_dtype=torch.bfloat16 if torch.cuda.is_available() else torch.float32,
        use_safetensors=True,
        trust_remote_code=True,
    )
    model.config.use_cache = False
    trainable = 0
    total = 0
    for param in model.parameters():
        total += param.numel()
        param.requires_grad = True
        trainable += param.numel()
    print(
        f"full fine-tune: trainable {trainable / 1e9:.4f}B / {total / 1e9:.4f}B params",
        flush=True,
    )

    use_fsdp = args.use_fsdp or _world_size() > 1
    fsdp = ""
    fsdp_config = None
    if use_fsdp:
        fsdp = "full_shard auto_wrap"
        fsdp_config = {
            "fsdp_transformer_layer_cls_to_wrap": [args.fsdp_wrap_class],
            "fsdp_min_num_params": 0,
        }
        print(f"FSDP enabled (world_size={_world_size()}, wrap={args.fsdp_wrap_class})", flush=True)

    training_args = TrainingArguments(
        output_dir=args.output_dir,
        per_device_train_batch_size=args.micro_batch_size,
        per_device_eval_batch_size=args.micro_batch_size,
        gradient_accumulation_steps=args.grad_accum,
        learning_rate=args.learning_rate,
        num_train_epochs=args.epochs,
        warmup_ratio=args.warmup_ratio,
        weight_decay=args.weight_decay,
        max_grad_norm=args.max_grad_norm,
        lr_scheduler_type="cosine",
        logging_steps=10,
        eval_strategy="steps",
        eval_steps=args.eval_steps,
        save_steps=args.save_steps,
        save_total_limit=args.save_total_limit or None,
        bf16=torch.cuda.is_available(),
        fp16=False,
        gradient_checkpointing=True,
        report_to="none",
        ddp_find_unused_parameters=False,
        load_best_model_at_end=True,
        metric_for_best_model="eval_loss",
        greater_is_better=False,
        seed=args.seed,
        data_seed=args.seed,
        fsdp=fsdp,
        fsdp_config=fsdp_config,
    )

    train_ds = TokenIdsDataset(args.train_data, args.seq_len)
    val_ds = TokenIdsDataset(args.val_data, args.seq_len)
    if len(train_ds) == 0:
        raise ValueError(f"no training rows in {args.train_data}")
    if len(val_ds) == 0:
        raise ValueError(f"no validation rows in {args.val_data}")

    trainer = Trainer(
        model=model,
        args=training_args,
        train_dataset=train_ds,
        eval_dataset=val_ds,
        data_collator=Collator(),
    )
    trainer.train()
    best_dir = os.path.join(args.output_dir, "best_model")
    trainer.save_model(best_dir)
    if tokenizer is not None:
        tokenizer.save_pretrained(best_dir)
    print(f"saved best full model to {best_dir}", flush=True)


if __name__ == "__main__":
    main()
