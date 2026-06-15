#!/usr/bin/env python3
"""Step 5 (full FT): export best checkpoint as challenger weights."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from challenger_step_lib import finalize_full_checkpoint, read_json, write_json
from train_challenger import _has_model_weights, _checkpoint_step, log, sha256_dir


def find_best_full_checkpoint(train_out: Path) -> tuple[Path, dict]:
    candidates = []
    if (train_out / "trainer_state.json").exists():
        candidates.append(train_out / "trainer_state.json")
    candidates.extend(sorted(train_out.glob("checkpoint-*/trainer_state.json")))

    info: dict = {"train_output_dir": str(train_out)}
    for state_path in sorted(candidates, key=lambda p: _checkpoint_step(p.parent), reverse=True):
        state = json.loads(state_path.read_text())
        best_checkpoint = state.get("best_model_checkpoint")
        if not best_checkpoint:
            continue
        checkpoint_dir = Path(best_checkpoint)
        if _has_model_weights(checkpoint_dir):
            info.update({
                "checkpoint_dir": str(checkpoint_dir),
                "best_metric": state.get("best_metric"),
                "best_global_step": state.get("best_global_step"),
                "trainer_state": str(state_path),
                "selection": "trainer_best_model_checkpoint",
            })
            return checkpoint_dir, info

    best = train_out / "best_model"
    if _has_model_weights(best):
        info.update({"checkpoint_dir": str(best), "selection": "best_model_dir"})
        return best, info

    for checkpoint_dir in sorted(train_out.glob("checkpoint-*"), key=_checkpoint_step, reverse=True):
        if _has_model_weights(checkpoint_dir):
            info.update({
                "checkpoint_dir": str(checkpoint_dir),
                "selection": "latest_checkpoint_with_model_weights",
            })
            return checkpoint_dir, info

    raise FileNotFoundError(
        f"Could not find full model weights in {train_out}. "
        "Expected model.safetensors or model.safetensors.index.json in best_model or checkpoint-*."
    )


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", default="/workspace/teutonic-mining/work")
    ap.add_argument("--king-dir", default="")
    ap.add_argument("--train-out-dir", default="")
    ap.add_argument("--checkpoint-dir", default="")
    ap.add_argument("--merged-dir", default="")
    ap.add_argument("--max-shard-size", default="4.3GB")
    ap.add_argument("--metadata-out", default="")
    args = ap.parse_args()

    work = Path(args.work)
    if args.king_dir:
        king_dir = Path(args.king_dir)
    else:
        king_meta = work / "king.json"
        king_dir = Path(read_json(king_meta)["king_dir"]) if king_meta.exists() else work / "king"

    if args.checkpoint_dir:
        checkpoint_dir = Path(args.checkpoint_dir)
        selection = {"checkpoint_dir": str(checkpoint_dir), "selection": "explicit_checkpoint_dir"}
    else:
        train_out = Path(args.train_out_dir) if args.train_out_dir else work / "train_out"
        checkpoint_dir, selection = find_best_full_checkpoint(train_out)

    merged_dir = Path(args.merged_dir) if args.merged_dir else work / "merged"
    metadata_out = Path(args.metadata_out) if args.metadata_out else work / "merged.json"

    finalize_full_checkpoint(
        king_dir,
        checkpoint_dir,
        merged_dir,
        max_shard_size=args.max_shard_size,
    )
    write_json(metadata_out, {
        "mode": "full",
        "king_dir": str(king_dir),
        "checkpoint_dir": str(checkpoint_dir),
        "checkpoint_selection": selection,
        "merged_dir": str(merged_dir),
        "challenger_hash": sha256_dir(merged_dir),
    })
    log.info("step5 (full) complete: merged=%s metadata=%s", merged_dir, metadata_out)


if __name__ == "__main__":
    main()
