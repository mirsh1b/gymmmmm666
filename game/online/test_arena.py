"""Workout-only transport invariants; original command kept for older CI callers."""
import unittest
from host import World, valid_height, clean_motion, valid_save


class WorkoutTransportTest(unittest.TestCase):
    def test_height_validation(self):
        for value in (167, 178, 195):
            self.assertTrue(valid_height(value))
            self.assertEqual(clean_motion({"height_cm":value})["height_cm"],value)
            self.assertTrue(valid_save({"strength":[30]*6,"endurance":[30]*6,"height_cm":value}))
        for value in (166, 196, 170.5, None, "180", float("nan"), True):
            self.assertFalse(valid_height(value))
            self.assertNotIn("height_cm",clean_motion({"height_cm":value}))
            self.assertFalse(valid_save({"strength":[30]*6,"endurance":[30]*6,"height_cm":value}))

    def test_no_fight_authority_or_commands(self):
        for method in ("arena_claim","arena_frame","party_command","party_input"):
            self.assertFalse(hasattr(World,method),method)
