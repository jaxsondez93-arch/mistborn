import unittest

from spatial_world import Point, Vec, evolve_spatial


class TargetResponseTest(unittest.TestCase):
    def test_immune_target_and_range_boundary(self):
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 1, 0), zero, 70)
        for distance, response, expected in ((1, 1, .002), (1, 0, 0), (1.01, 1, 0)):
            with self.subTest(distance=distance, response=response):
                target = Point(Vec(distance, 1, 0), zero, .005)
                samples = evolve_spatial(player, target, burn=1, gravity=0, dt=.001,
                                         seconds=.001, force_cap_n=.01,
                                         target_response=response, range_limit=(1, 0))
                next(samples)
                sample = next(samples)
                self.assertAlmostEqual(sample['coin_velocity_m_s'][0], expected, delta=1e-12)
                self.assertAlmostEqual(sample['player_velocity_m_s'][0],
                                       -expected*.005/70, delta=1e-12)
