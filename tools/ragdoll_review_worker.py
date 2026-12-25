#!/usr/bin/env python3
"""Run pinned checks and local AI reviews without executing model output."""

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from local_ai_relay import MODELS

TOPICS = (
    "Draft a short Godot GDScript fixture (as text, do not run it) for the airborne damping-off 40 kg case. Compare 20, 40, 80 N·s with delta linear momentum at 120 and 240 Hz over the same physical interval.",
    "Derive the independent angular-impulse reference r cross J about the initial center of mass. Explain how to keep the origin and external gravity impulse consistent. Provide one numerical example.",
    "Draft a Godot GDScript test (text only) comparing motors off and equal-and-opposite torque-limited internal motors on in free flight. State how a broken internal torque pairing would show up.",
    "Design a deterministic planted recovery test. Set feet-only contact, torso tilt under 25 degrees and settlement within two seconds before examining output. Distinguish solver estimates from measured state.",
    "Design a half-second sustained anchored Push fixture, distinguishing commanded impulse from contact estimates and energy-balance residuals. Suggest a small parameter sweep.",
    "Review the other evidence checklist: no damping for airborne tests, same interval at each tick rate, fixed tolerance, preserve failing traces. Suggest a minimal repeatable regression test.",
)


def run_check(command, folder, name, deadline):
    start = time.monotonic()
    path = folder / f"{name}.log"
    with path.open("x", encoding="utf-8") as out:
        try:
            result = subprocess.run(command, stdout=out, stderr=subprocess.STDOUT,
                                    timeout=max(0.01, min(45, deadline - time.time())), check=False)
            code = result.returncode
        except subprocess.TimeoutExpired:
            code = 124
            out.write("\nCheck timed out.\n")
        except OSError as exc:
            code = 127
            out.write(f"\nCheck could not start: {exc}\n")
    return {"name": name, "exit": code, "elapsed_s": round(time.monotonic() - start, 3), "log": path.name}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--deadline", type=int, required=True, help="Unix UTC cutoff; no model calls after it")
    ap.add_argument("--checks-only", action="store_true")
    args = ap.parse_args()
    now = time.time()
    if now >= args.deadline:
        print("Ragdoll review window is closed.")
        return 0
    root = Path(__file__).resolve().parent.parent
    store = root / "recordings" / "ragdoll-worker"
    store.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    folder = Path(tempfile.mkdtemp(prefix=f"{stamp}-", dir=store))
    godot = Path.home() / ".local" / "bin" / "godot"
    base = [str(godot), "--headless", "--path", str(root / "game")]
    checks = [("reference", [sys.executable, "-B", "-m", "unittest", "discover", "-s", str(root / "reference"), "-p", "test_*.py"]),
              ("rigid_rows", base + ["--script", str(root / "tools" / "verify_rigid_rows.gd")]),
              ("floor_geometry", base + ["--script", str(root / "tools" / "verify_floor_plane.gd")])]
    results = []
    for name, command in checks:
        if time.time() >= args.deadline:
            break
        results.append(run_check(command, folder, name, args.deadline))
    (folder / "checks.json").write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    print(folder, flush=True)
    slot = int((now - (args.deadline - 46 * 3600)) // 7200)
    topic = TOPICS[max(0, slot) % len(TOPICS)]
    lead = tuple(MODELS)[max(0, slot) % len(MODELS)]
    summary = ", ".join(f"{r['name']} exit {r['exit']}" for r in results)
    prompt = (f"Mistborn active-ragdoll review. {topic} Existing checks: {summary}. "
              "These checks do not verify a ragdoll. Keep evidence, hypotheses and suggested code separate. "
              "Use SI units and do not claim unrun tests passed.")
    (folder / "web-review.txt").write_text(
        prompt + "\n\nReturn one independently testable correction. Do not request source files or credentials.\n",
        encoding="utf-8")
    ai_status = 0
    if not args.checks_only and args.deadline - time.time() >= 30:
        with (folder / "relay.log").open("x", encoding="utf-8") as out:
            try:
                ai_status = subprocess.run([sys.executable, "-B", str(root / "tools" / "local_ai_relay.py"),
                                            "--turns", "3", "--start", lead,
                                            "--holds-file", str(store / "retry-holds.json"),
                                            "--output", str(folder / "relay.jsonl"), prompt],
                                           stdout=out, stderr=subprocess.STDOUT, check=False,
                                           timeout=min(400, args.deadline - time.time())).returncode
            except subprocess.TimeoutExpired:
                ai_status = 124
                out.write("\nReview timed out.\n")
        print(f"Local review exit: {ai_status}", flush=True)
    return int(bool(ai_status or any(r["exit"] for r in results)))


if __name__ == "__main__":
    raise SystemExit(main())
