#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import unittest

import numpy as np


MODULE_PATH = Path(__file__).resolve().parents[1] / "tools" / "p13i_offline_frontier_audit.py"
SPEC = importlib.util.spec_from_file_location("p13i_offline_frontier_audit", MODULE_PATH)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class OfflineFrontierAuditTest(unittest.TestCase):
    def test_connected_frontier_is_detected(self):
        grid = np.full((12, 12), -1, dtype=np.int16)
        grid[3:9, 3:9] = 0
        metrics, clusters = MODULE.analyze_grid(grid, 0.2, 0.0, 0.0, 1.1, 1.1, 0.5)
        self.assertEqual(metrics["robot_cell_state"], "FREE")
        self.assertEqual(metrics["robot_connected_free_cell_count"], 36)
        self.assertGreater(metrics["frontier_cell_count_4_neighbor"], 0)
        self.assertGreaterEqual(metrics["valid_frontier_cluster_count_at_0p5m"], 1)
        self.assertTrue(clusters)

    def test_disconnected_free_space_is_excluded(self):
        grid = np.full((12, 12), -1, dtype=np.int16)
        grid[1:3, 1:3] = 0
        grid[8:11, 8:11] = 0
        metrics, _ = MODULE.analyze_grid(grid, 0.2, 0.0, 0.0, 0.3, 0.3, 10.0)
        self.assertEqual(metrics["robot_connected_free_cell_count"], 4)
        self.assertEqual(metrics["valid_frontier_cluster_count_at_0p5m"], 0)


if __name__ == "__main__":
    unittest.main()
