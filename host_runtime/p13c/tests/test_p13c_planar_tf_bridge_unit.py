#!/usr/bin/env python3
import ast
import importlib.util
import math
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest import mock


BRIDGE_PATH = Path(__file__).resolve().parents[1] / "tools" / "p13c_planar_tf_bridge.py"


class PlanarTFBridgeUnitTest(unittest.TestCase):
    def test_use_sim_time_is_not_redeclared(self):
        tree = ast.parse(BRIDGE_PATH.read_text(encoding="utf-8"))
        declared_names = []
        for node in ast.walk(tree):
            if not isinstance(node, ast.Call) or not node.args:
                continue
            if isinstance(node.func, ast.Attribute) and node.func.attr == "declare_parameter":
                first_arg = node.args[0]
                if isinstance(first_arg, ast.Constant):
                    declared_names.append(first_arg.value)
        self.assertNotIn("use_sim_time", declared_names)
        print("TEST_NO_DUPLICATE_PARAMETER_EXCEPTION=PASS")

    def test_node_init_accepts_external_use_sim_time_override(self):
        spec = importlib.util.spec_from_file_location("p13c_planar_tf_bridge_init", BRIDGE_PATH)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        defaults = {
            "native_odom_topic": "/aft_mapped_to_init",
            "ground_odom_topic": "/ground/odom",
            "map_frame": "map",
            "odom_frame": "odom",
            "base_frame": "base_footprint",
            "base_link_frame": "base_link",
        }

        def declare_parameter(_self, name, default):
            if name == "use_sim_time":
                raise AssertionError("built-in use_sim_time was redeclared")
            return SimpleNamespace(value=defaults.get(name, default))

        with mock.patch.object(module.Node, "__init__", return_value=None), \
             mock.patch.object(module.PlanarTFBridge, "declare_parameter", new=declare_parameter), \
             mock.patch.object(module.PlanarTFBridge, "create_publisher", return_value=mock.Mock()), \
             mock.patch.object(module.PlanarTFBridge, "create_subscription", return_value=mock.Mock()), \
             mock.patch.object(module.PlanarTFBridge, "publish_static", return_value=None), \
             mock.patch.object(module, "TransformBroadcaster", return_value=mock.Mock()), \
             mock.patch.object(module, "StaticTransformBroadcaster", return_value=mock.Mock()):
            node = module.PlanarTFBridge()
        self.assertEqual(node.ground_odom_topic, "/ground/odom")
        print("TEST_NODE_INIT_WITH_USE_SIM_TIME_OVERRIDE=PASS")

    def test_planar_yaw_round_trip_is_unchanged(self):
        spec = importlib.util.spec_from_file_location("p13c_planar_tf_bridge", BRIDGE_PATH)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        for expected in (-math.pi, -1.0, 0.0, 1.0, math.pi):
            quaternion = module.quat_from_yaw(expected)
            actual = module.yaw_from_quat(quaternion)
            self.assertAlmostEqual(math.sin(actual), math.sin(expected), places=12)
            self.assertAlmostEqual(math.cos(actual), math.cos(expected), places=12)


if __name__ == "__main__":
    unittest.main()
