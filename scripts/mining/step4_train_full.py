#!/usr/bin/env python3
"""Step 4 (full FT): train all Quasar weights from curriculum JSONL."""
from __future__ import annotations

import argparse
import random
from pathlib import Path

from challenger_step_lib import read_json, write_json
from train_challenger import log, run_full_training


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default="/workspace/teutonic-mining/work")
    ap.add_argument("--king-dir", default="")
    ap.add_argument("--bundle", default="/workspace/teutonic-mining/bundle")
    ap.add_argument("--train-data", default="")
    ap.add_argument("--val-data", default="")
    ap.add_argument("--output-dir", default="")
    ap.add_argument("--n-gpus", type=int, default=8)
    ap.add_argument("--micro-batch", type=int, default=1)
    ap.add_argument("--grad-accum", type=int, default=8)
    ap.add_argument("--lr", type=float, default=5e-6)
    ap.add_argument("--epochs", type=float, default=1.0)
    ap.add_argument("--warmup-ratio", type=float, default=0.03)
    ap.add_argument("--weight-decay", type=float, default=0.01)
    ap.add_argument("--max-grad-norm", type=float, default=1.0)
    ap.add_argument("--eval-steps", type=int, default=200)
    ap.add_argument("--save-steps", type=int, default=200)
    ap.add_argument("--save-total-limit", type=int, default=2)
    ap.add_argument("--fsdp-wrap-class", default="QuasarDecoderLayer")
    ap.add_argument("--use-fsdp", action="store_true")
    ap.add_argument("--seed", type=int, default=None)
    ap.add_argument("--metadata-out", default="")
    args = ap.parse_args()
    if args.seed is None:
        args.seed = random.SystemRandom().randint(101, 2**32 - 1)
        log.info("no --seed provided; generated step4 seed=%d", args.seed)

    work = Path(args.work)
    if args.king_dir:
        king_dir = Path(args.king_dir)
    else:
        meta_path = work / "king.json"
        king_dir = Path(read_json(meta_path)["king_dir"]) if meta_path.exists() else work / "king"
    train_data = Path(args.train_data) if args.train_data else work / "curriculum" / "train.jsonl"
    val_data = Path(args.val_data) if args.val_data else work / "curriculum" / "val.jsonl"
    output_dir = Path(args.output_dir) if args.output_dir else work / "train_out"
    metadata_out = Path(args.metadata_out) if args.metadata_out else work / "train.json"

    checkpoint = run_full_training(
        str(king_dir),
        train_data,
        val_data,
        output_dir,
        args.n_gpus,
        args,
        Path(args.bundle),
    )
    write_json(metadata_out, {
        "mode": "full",
        "king_dir": str(king_dir),
        "train_data": str(train_data),
        "val_data": str(val_data),
        "train_output_dir": str(output_dir),
        "checkpoint_dir": str(checkpoint),
        "micro_batch": args.micro_batch,
        "grad_accum": args.grad_accum,
        "lr": args.lr,
        "epochs": args.epochs,
        "warmup_ratio": args.warmup_ratio,
        "weight_decay": args.weight_decay,
        "max_grad_norm": args.max_grad_norm,
        "eval_steps": args.eval_steps,
        "save_steps": args.save_steps,
        "save_total_limit": args.save_total_limit,
        "fsdp_wrap_class": args.fsdp_wrap_class,
        "use_fsdp": args.use_fsdp or args.n_gpus > 1,
        "seed": args.seed,
    })
    log.info("step4 (full) complete: checkpoint=%s metadata=%s", checkpoint, metadata_out)


if __name__ == "__main__":
    main()
