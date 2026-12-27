import unittest
from host import clean_state

class HighPullPresentation(unittest.TestCase):
    def test_normalized_travel(self):
        for ex in (0, 28, 29, 1, 2, 5, 6, 30, 31, 33):
            for mounted in (0, 1):
                # A mounted full-length bench bar has its real minimum 20 kg.
                # This presentation fixture tests travel, not imaginary zero-mass iron.
                state = [0, 0, 0, 0, mounted, ex, 1.0, 0, 1, 20 if ex == 6 else 0, 0, 0, 1, [0]*6, 0, -1, 0, 0, 0]
                self.assertIsNotNone(clean_state(state))
                state[6] = 1.24
                if mounted and ex in (0, 28, 29):
                    self.assertAlmostEqual(clean_state(state)[6],1.24)
                else:
                    self.assertIsNone(clean_state(state))
    def test_mounted_full_bar_physical_weight(self):
        for ex in (6, 22):
            state = [0, 0, 0, 0, 1, ex, 1., 0, 1, 0, 0, 0, 1, [0]*6, 0, -1, 0, 0, 0]
            for kg in (0, 497.5, 527.5):
                state[9] = kg
                self.assertIsNone(clean_state(state))
            for kg in (20, 300, 525):
                state[9] = kg
                self.assertEqual(clean_state(state)[9], kg)

if __name__ == "__main__":
    unittest.main()
