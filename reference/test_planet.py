import unittest

from spatial_world import Point, Vec, evolve_spatial


class PlanetTest(unittest.TestCase):
    def test_altitude_changes_gravity_for_both_bodies(self):
        # The planet center is 10 m below the floor. Positions on its
        # vertical axis at heights 10 and 30 m are at radii 20 and 40 m.
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 10, 0), zero, 70)
        coin = Point(Vec(0, 30, 0), zero, .005)
        dt = .01
        samples = evolve_spatial(player, coin, planet=(400, 10), seconds=dt, dt=dt)
        next(samples)
        sample = next(samples)
        self.assertAlmostEqual(sample['player_velocity_m_s'][1], -.01, delta=1e-12)
        self.assertAlmostEqual(sample['coin_velocity_m_s'][1], -.0025, delta=1e-12)
