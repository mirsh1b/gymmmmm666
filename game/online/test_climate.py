"""Climate clocks, two-player wire snapshots and persisted residual surface water."""
import json
import math
from pathlib import Path
import tempfile
import unittest

from host import World
from host_climate import climate_at


class ClimateModelTests(unittest.TestCase):
    def test_partition_and_long_suspend(self):
        for mode in range(8):
            age, wet = 0., .18
            for _ in range(1479):
                age, wet = climate_at(mode, age, wet, 1.)
            bulk = climate_at(mode, 0., .18, 1479.)
            self.assertAlmostEqual(age, bulk[0], places=9)
            self.assertAlmostEqual(wet, bulk[1], places=10)
        self.assertAlmostEqual(climate_at(1, 0, 0, 32.)[1], 1.-math.exp(-1))
        self.assertLess(climate_at(6, 0, .8, 60)[1], climate_at(5, 0, .8, 60)[1])
        self.assertAlmostEqual(climate_at(7, 0., 0., 480.*922+260.)[1], climate_at(7, 0., 1., 480.*22+260.)[1])

    def test_legacy_and_invalid_saved_weather(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            for raw, expected in ((2, 2), (4.5, 0), (False, 0), (7, 7), (99, 0)):
                (path / "world_sync.json").write_text(json.dumps({"weather": raw}))
                world = World(path, path)
                self.assertEqual(world.weather, expected)
                self.assertEqual(world.water_anchor, 0.)
