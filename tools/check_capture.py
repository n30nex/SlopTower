"""Independently check a complete Transit Lab capture with Python's standard library."""

import argparse
import csv
import json
import math
from collections import defaultdict
from pathlib import Path


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def check_capture(folder):
    project = Path(__file__).resolve().parents[1] / "benchmark"
    golden = read_json(project / "expected_results.json")["baseline"]
    fixture = read_json(project / "morning_220.json")
    failures = []
    for speed in (1, 4):
        report = read_json(folder / f"report-{speed}x.json")
        travel = report["travel"]
        if (
            report["speed"] != speed
            or report["debug_build"]
            or report["viewport"] != [1920, 1080]
            or travel["digest"] != golden
            or travel["states"]["completed"] != fixture["population"]
            or travel["peak_active"] != fixture["wave_size"]
            or report["simulation_tick_ms"]["samples"] != travel["ticks"]
        ):
            failures.append(f"{speed}× did not reproduce the reference scenario or display")
        frames = defaultdict(list)
        peak_active = 0
        with (folder / f"frames-{speed}x.csv").open(newline="", encoding="utf-8") as source:
            for row in csv.DictReader(source):
                frames[row["view"]].append(float(row["frame_ms"]))
                active = int(row["active"])
                if not 0 <= int(row["queued"]) <= active <= fixture["wave_size"]:
                    raise ValueError(f"Invalid traveler count at tick {row['end_sim_tick']}")
                peak_active = max(peak_active, active)
        if peak_active != fixture["wave_size"] or set(frames) != {"Room", "Lobby", "Skyline"}:
            failures.append(f"{speed}× trace omitted views or peak traffic")
        for view, measurements in report["views"].items():
            samples = sorted(frames[view])
            if not samples or len(samples) != measurements["frame_ms"]["samples"]:
                failures.append(f"{speed}× {view} frame count does not match the trace")
                continue
            p95 = samples[math.ceil(0.95 * len(samples)) - 1]
            if abs(p95 - measurements["frame_ms"]["p95"]) > 0.002:
                failures.append(f"{speed}× {view} p95 differs from the raw trace")
            if speed == 1 and p95 > 16.7:
                failures.append(f"{view} missed the 16.7 ms frame budget")
            if speed == 4:
                clicks = measurements["selection_ms"]
                if not clicks["samples"] or clicks["samples"] != measurements["selection_attempts"]:
                    failures.append(f"{view} floor selection missed a probe")
                elif clicks["p95"] >= 100:
                    failures.append(f"{view} missed the 100 ms input budget")
    return failures


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    errors = check_capture(parser.parse_args().folder)
    if errors:
        raise SystemExit("\n".join(errors))
    print("Both full-HD rushes, all three frame distributions and all floor selection probes passed.")
