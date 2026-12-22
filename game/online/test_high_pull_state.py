import unittest
from host import clean_state

class HighPullPresentation(unittest.TestCase):
    def test_normalized_travel(self):
        for ex in (0, 28, 29, 1, 2, 5, 6, 30, 31, 33):
            for mounted in (0, 1):
                state = [0, 0, 0, 0, mounted, ex, 1.0, 0, 1, 0, 0, 0, 1, [0]*6, 0, -1, 0, 0, 0]
                self.assertIsNotNone(clean_state(state))
                state[6] = 1.24
                if mounted and ex in (0, 28, 29):
                    self.assertAlmostEqual(clean_state(state)[6],1.24)
                else:
                    self.assertIsNone(clean_state(state))
if __name__ == "__main__":
    unittest.main()
