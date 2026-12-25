from math import asin, cos, sin, tan
import unittest

from spatial_world import Point, Vec, evolve_spatial


class PullTrajectoryTest(unittest.TestCase):
    def test_softened_pull_crosses_center_with_harmonic_motion(self):
        # With the 10 N cap active before the 5 cm fade, two 1 kg
        # bodies have relative acceleration -400 x, in SI room coordinates.
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 1, 0), zero, 1)
        coin = Point(Vec(.025, 1, 0), zero, 1)
        end = .15
        for dt in (.0002, .0001):
            with self.subTest(dt=dt):
                theta = 2*asin(10*dt)
                samples = evolve_spatial(player, coin, burn=-1, seconds=end, dt=dt,
                                         gravity=0, force_cap_n=10, pull_softening_m=.05,
                                         allomantic_strength=100)
                for n, sample in enumerate(samples):
                    t = sample['time_s']
                    x = sample['coin_position_m'][0] - sample['player_position_m'][0]
                    v = sample['coin_velocity_m_s'][0] - sample['player_velocity_m_s'][0]
                    # Closed form of the semi-implicit Euler oscillator, not
                    # the continuum velocity evaluated at the sample time.
                    phase = n*theta
                    self.assertAlmostEqual(x, .025*(cos(phase)-tan(theta/2)*sin(phase)),
                                           delta=1e-12)
                    self.assertAlmostEqual(v, -.5*sin(phase)/cos(theta/2), delta=1e-12)
                    self.assertAlmostEqual(x, .025*cos(20*t), delta=.26*dt)
                self.assertAlmostEqual(sample['time_s'], end, delta=1e-12)
                self.assertLess(x, 0)
