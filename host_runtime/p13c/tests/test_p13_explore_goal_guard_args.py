#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import sys
import unittest


GUARD_PATH = Path(__file__).resolve().parents[2] / "p13" / "tools" / "p13_explore_goal_guard.py"
SPEC = importlib.util.spec_from_file_location("p13_explore_goal_guard", GUARD_PATH)
GUARD = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = GUARD
SPEC.loader.exec_module(GUARD)


class GuardArgumentTest(unittest.TestCase):
    def setUp(self):
        self.cli_args = [
            "p13_explore_goal_guard.py",
            "--navigate-action", "/navigate_to_pose",
            "--compute-action", "/p13c/compute_path_to_pose",
            "--map-topic", "/map",
            "--output-dir", "/tmp/p13-guard-args-test",
            "--ros-args",
            "-r", "__ns:=/p13c",
            "-r", "__node:=explore_goal_guard",
            "-p", "use_sim_time:=true",
        ]

    def test_application_and_ros_arguments_are_separated(self):
        parsed, preserved = GUARD.split_cli_args(self.cli_args)
        self.assertEqual(parsed.output_dir, "/tmp/p13-guard-args-test")
        self.assertEqual(parsed.map_topic, "/map")
        self.assertEqual(preserved, self.cli_args)
        print("TEST_APPLICATION_ARGS_PARSED=PASS")
        print("TEST_ROS_ARGS_NOT_REJECTED_BY_ARGPARSE=PASS")
        print("TEST_ROS_ARGS_PRESERVED_FOR_RCLPY=PASS")

    def test_ros_overrides_are_preserved(self):
        _, preserved = GUARD.split_cli_args(self.cli_args)
        joined = " ".join(preserved)
        source = GUARD_PATH.read_text(encoding="utf-8")
        self.assertIn("__node:=explore_goal_guard", joined)
        self.assertIn("__ns:=/p13c", joined)
        self.assertIn("use_sim_time:=true", joined)
        self.assertIn('super().__init__("explore_goal_guard")', source)
        self.assertNotIn('declare_parameter("use_sim_time"', source)
        print("TEST_NODE_NAME_OVERRIDE_ACCEPTED=PASS")
        print("TEST_NAMESPACE_OVERRIDE_ACCEPTED=PASS")
        print("TEST_USE_SIM_TIME_OVERRIDE_ACCEPTED=PASS")

    def test_unknown_application_argument_still_fails(self):
        with self.assertRaises(SystemExit) as caught:
            GUARD.split_cli_args([
                "p13_explore_goal_guard.py",
                "--output-dir", "/tmp/p13-guard-args-test",
                "--definitely-invalid-app-option",
            ])
        self.assertNotEqual(caught.exception.code, 0)

    def test_action_names_remain_absolute(self):
        parsed, _ = GUARD.split_cli_args(self.cli_args)
        source = GUARD_PATH.read_text(encoding="utf-8")
        self.assertEqual(parsed.navigate_action, "/navigate_to_pose")
        self.assertTrue(parsed.navigate_action.startswith("/"))
        self.assertEqual(parsed.compute_action, "/p13c/compute_path_to_pose")
        self.assertTrue(parsed.compute_action.startswith("/"))
        self.assertIn("ActionServer(self, NavigateToPose, args.navigate_action", source)
        self.assertIn("ActionClient(self, ComputePathToPose, args.compute_action", source)
        print("TEST_NAVIGATE_ACTION_ABSOLUTE=PASS")
        print("TEST_COMPUTE_ACTION_ABSOLUTE=PASS")


if __name__ == "__main__":
    unittest.main()
