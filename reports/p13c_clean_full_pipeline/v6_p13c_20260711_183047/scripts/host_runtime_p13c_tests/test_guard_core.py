#!/usr/bin/env python3
import math
import sys
from pathlib import Path
from types import SimpleNamespace

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "p13" / "tools"))
from p13_explore_goal_guard import GuardCore  # noqa: E402


def make_snapshot(width=20, height=20, res=1.0, origin_x=0.0, origin_y=0.0, fill=0):
    data = np.full((height, width), fill, dtype=np.int16)
    return SimpleNamespace(
        stamp_sec=1.0,
        frame_id="map",
        width=width,
        height=height,
        resolution=res,
        origin_x=origin_x,
        origin_y=origin_y,
        data=data,
    )


def assert_state(name, condition):
    if not condition:
        raise AssertionError(name)


def main():
    core = GuardCore(robot_radius=1.0, maximum_relocation_radius=2.0, throttle_sec=0.0)
    robot = (5.5, 5.5)

    snap = make_snapshot()
    selected, state, *_ = core.validate_or_relocate(6.5, 5.5, robot, snap)
    assert_state("map inside free goal", state == "RAW_GOAL_SAFE" and selected is not None)

    snap = make_snapshot()
    snap.data[8, 8] = -1
    selected, state, raw_state, *_ = core.validate_or_relocate(8.5, 8.5, robot, snap)
    assert_state("unknown frontier goal relocates or rejects explicitly", raw_state == "UNKNOWN" and state in ("RAW_GOAL_RELOCATED", "RAW_GOAL_REJECTED_NO_RELOCATION_CANDIDATE"))

    snap = make_snapshot()
    snap.data[8, 8] = 100
    selected, state, raw_state, *_ = core.validate_or_relocate(8.5, 8.5, robot, snap)
    assert_state("occupied goal classified", raw_state == "OCCUPIED")

    for label, x, y in [
        ("left boundary", 0.1, 5.5),
        ("right boundary", 19.1, 5.5),
        ("bottom boundary", 5.5, 0.1),
        ("top boundary", 5.5, 19.1),
    ]:
        snap = make_snapshot()
        selected, state, *_ = core.validate_or_relocate(x, y, robot, snap)
        assert_state(label, state in ("RAW_GOAL_SAFE", "RAW_GOAL_RELOCATED", "RAW_GOAL_REJECTED_NO_RELOCATION_CANDIDATE"))

    snap = make_snapshot()
    selected, state, raw_state, *_ = core.validate_or_relocate(-10.0, 5.0, robot, snap)
    assert_state("outside map goal", selected is None and raw_state == "OUT_OF_BOUNDS")

    snap = make_snapshot()
    selected, state, *_ = core.validate_or_relocate(math.nan, 5.0, robot, snap)
    assert_state("nan goal", selected is None and state == "RAW_GOAL_NONFINITE")

    snap = make_snapshot()
    snap2 = make_snapshot()
    snap2.data[:, :] = 0
    selected, state, *_ = core.validate_or_relocate(6.5, 6.5, robot, snap2)
    assert_state("map update concurrent snapshot copy", selected is not None)

    snap = make_snapshot(fill=-1)
    snap.data[5, 5] = 0
    selected, state, *_ = core.validate_or_relocate(10.5, 10.5, robot, snap)
    assert_state("relocation no candidate", selected is None and state == "RAW_GOAL_REJECTED_NO_RELOCATION_CANDIDATE")

    snap = make_snapshot()
    snap.data[8, 8] = -1
    selected, state, *_ = core.validate_or_relocate(8.5, 8.5, robot, snap)
    assert_state("relocation found candidate", state == "RAW_GOAL_RELOCATED" and selected is not None)

    print("GUARD_CORE_UNIT_TESTS_PASS")


if __name__ == "__main__":
    main()
