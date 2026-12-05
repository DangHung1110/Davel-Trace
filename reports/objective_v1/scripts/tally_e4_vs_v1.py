#!/usr/bin/env python3
"""Tally blind E4-vs-v1 labels using the chunk keys; label ids stay unprefixed."""
from __future__ import annotations

import argparse
import json
from pathlib import Path


def tally(folder: Path) -> dict:
    chunks = json.loads((folder / "chunks.json").read_text(encoding="utf-8"))["chunks"]
    counts = {"v1": 0, "e4": 0, "tie": 0, "inconsistent": 0, "unjudged": 0}
    details = {}
    for chunk in chunks:
        name = chunk["name"]
        key_path = folder / "keys" / f"{name}.md.key.json"
        label_path = folder / "labels" / f"{name}.labels.jsonl"
        keys = json.loads(key_path.read_text(encoding="utf-8"))
        labels = ([json.loads(line) for line in label_path.read_text(encoding="utf-8").splitlines() if line.strip()]
                  if label_path.exists() else [])
        votes: dict[str, dict[int, str]] = {}
        for label in labels:
            pair, attempt = label.get("pair"), label.get("pass")
            if not isinstance(pair, int) or not isinstance(attempt, int):
                raise ValueError(f"{name}: pair/pass must be integers")
            key = keys.get(f"P{pair}-{attempt}")
            if not key:
                raise ValueError(f"{name}: no key for pair={pair}, pass={attempt}")
            winner = label.get("winner")
            if winner == "tie":
                choice = "tie"
            elif winner in ("left", "right"):
                left = key["left"]
                winner_side = left if winner == "left" else ("perturbed" if left == "base" else "base")
                choice = "v1" if winner_side == "base" else "e4"
            else:
                raise ValueError(f"{name}: invalid winner {winner!r}")
            votes.setdefault(str(key["id"]), {})[attempt] = choice
        for rid in {str(pair_key["id"]) for pair_key in keys.values()}:
            pair_votes = votes.get(rid, {})
            if len(pair_votes) < 2:
                outcome = "unjudged"
            else:
                a, b = pair_votes[1], pair_votes[2]
                outcome = a if a == b else ("inconsistent" if "tie" not in (a, b) else "tie")
            counts[outcome] += 1
            details[rid] = outcome
    return {"counts": counts, "ids": details}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("judge_folder", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    result = tally(args.judge_folder)
    rendered = json.dumps(result, ensure_ascii=False, indent=2)
    if args.out:
        args.out.write_text(rendered + "\n", encoding="utf-8")
    print(rendered)


if __name__ == "__main__":
    main()
