import unittest

from calibration import LAW, STRENGTH, analytical_values, run_calibration
from simulate import force


class CalibrationTests(unittest.TestCase):
    def test_analytical_benchmark_and_initial_force_sign(self):
        initial_force, equilibrium, peak = analytical_values()
        self.assertAlmostEqual(initial_force, 1030.05, places=9)
        self.assertAlmostEqual(initial_force, -force(-1.0, STRENGTH, LAW), places=12)
        self.assertAlmostEqual(equilibrium, 6**0.5 - 1.0, places=12)
        self.assertAlmostEqual(peak, 2.0, places=12)

    def test_sampling_refinement_energy_and_contact(self):
        rows = tuple(run_calibration())
        self.assertEqual(tuple(row.rate for row in rows), (120, 240, 480))
        for row in rows:
            with self.subTest(rate=row.rate):
                self.assertFalse(row.impacted)
                self.assertGreater(row.minimum_height, 0.25)
                self.assertAlmostEqual(row.apex, 2.0, delta=1e-4)
                self.assertLess(row.max_energy_error, 1e-6)
                self.assertLess(row.max_momentum_error, 1e-8)
        coarse, medium, fine = (row.max_energy_error for row in rows)
        self.assertLess(fine, medium)
        self.assertLess(medium, coarse)


if __name__ == "__main__":
    unittest.main()
