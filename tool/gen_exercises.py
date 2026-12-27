#!/usr/bin/env python3
"""Builds assets/exercises.json from free-exercise-db (public domain).

Usage:
  python3 tool/gen_exercises.py path/to/dist/exercises.json

Source: https://github.com/yuhonas/free-exercise-db

Stretching and cardio are left out because they do not fit sets of reps and
weight. Exercise ids are stable: workouts and routines refer to them.
"""
import json
import pathlib
import sys

SKIP_CATEGORIES = {"stretching", "cardio"}

# Tagged "other" or similar upstream, but the load is the lifter's own body.
BODYWEIGHT_IDS = {
    "Dips_-_Chest_Version",
    "Gironda_Sternum_Chins",
    "Inverted_Row",
    "Inverted_Row_with_Straps",
    "Kipping_Muscle_Up",
    "Mixed_Grip_Chin",
    "Muscle_Up",
    "One_Arm_Chin-Up",
    "Parallel_Bar_Dip",
    "Push-Ups_With_Feet_On_An_Exercise_Ball",
    "Ring_Dips",
    "Rocky_Pull-Ups_Pulldowns",
    "Side_To_Side_Chins",
    "Suspended_Push-Up",
}
ASSISTED_IDS = {"Band_Assisted_Pull-Up"}
# Measured in seconds held, and in metres carried.
TIMED_IDS = {"Plank", "Side_Bridge"}
DISTANCE_IDS = {"Farmers_Walk"}
RENAMES = {"Side_Bridge": "Side Plank"}

# Movements the upstream set lacks.
EXTRA = [
    ("Assisted_Pull-Up_Machine", "Assisted Pull-Up (Machine)", "lats", "machine", "assisted"),
    ("Assisted_Chin-Up_Machine", "Assisted Chin-Up (Machine)", "lats", "machine", "assisted"),
    ("Assisted_Dip_Machine", "Assisted Dip (Machine)", "triceps", "machine", "assisted"),
    ("Dead_Hang", "Dead Hang", "forearms", "body only", "timed"),
    ("Hanging_Knee_Raise", "Hanging Knee Raise", "abdominals", "body only", "bodyweight"),
    ("Negative_Pull-Up", "Negative Pull-Up", "lats", "body only", "bodyweight"),
]


def tracking_type(ex):
    if ex["id"] in TIMED_IDS:
        return "timed"
    if ex["id"] in DISTANCE_IDS:
        return "distance"
    if ex["id"] in ASSISTED_IDS:
        return "assisted"
    if ex["id"] in BODYWEIGHT_IDS or ex.get("equipment") == "body only":
        return "bodyweight"
    return "weighted"


def main():
    source = json.loads(pathlib.Path(sys.argv[1]).read_text())
    out = [
        {
            "id": ex["id"],
            "name": RENAMES.get(ex["id"], ex["name"]),
            "muscle": ex["primaryMuscles"][0],
            "equipment": ex.get("equipment") or "other",
            "type": tracking_type(ex),
        }
        for ex in source
        if ex["category"] not in SKIP_CATEGORIES
    ]
    out += [
        {"id": i, "name": n, "muscle": m, "equipment": e, "type": t}
        for i, n, m, e, t in EXTRA
    ]
    out.sort(key=lambda e: e["name"].lower())
    target = pathlib.Path(__file__).resolve().parent.parent / "assets" / "exercises.json"
    target.parent.mkdir(exist_ok=True)
    target.write_text(json.dumps(out, separators=(",", ":")) + "\n")
    print(f"wrote {len(out)} exercises to {target}")


if __name__ == "__main__":
    main()
