import unittest

from free_links import evolve_free_links
from power_budget import apply_shared_impulses, shared_impulse_scale
from spatial_world import Point, Vec, evolve_spatial


class SpatialPowerTest(unittest.TestCase):
    def test_shared_recoil_and_cancellation(self):
        x = Vec(1, 0, 0)
        zero = Vec(0, 0, 0)
        for impulses, expected in (((x, x), .5), ((x, x * -1), .75**.5)):
            with self.subTest(impulses=impulses):
                for order in (impulses, impulses[::-1]):
                    scale = shared_impulse_scale(order, (zero, zero), (1, 1), 1, .75)
                    self.assertAlmostEqual(scale, expected, delta=1e-12)
 
    def test_shared_budget_includes_initial_relative_motion(self):
        # Two 1 kg targets moving away at 1 and 2 m/s. Their impulses
        # point in opposite directions, so the player receives no net kick.
        # At scale a their combined energy increase is 3a + a² joules.
        x = Vec(1, 0, 0)
        links = ((x, x, 1), (x * -1, x * -2, 1))
        for order in (links, links[::-1]):
            impulses, velocities, inverses = zip(*order)
            self.assertAlmostEqual(
                shared_impulse_scale(impulses, velocities, inverses, 1, 1.75),
                .5, delta=1e-12)
 
    def test_shared_kick_updates_free_target_and_fixed_anchor_together(self):
        # Equal proposed impulses in +x. The fixed target does not move.
        # At scale 1/2 the unit-mass player recoils at 1 m/s and the
        # unit-mass free target moves at 0.5 m/s: 0.625 J in total.
        zero = Vec(0, 0, 0)
        x = Vec(1, 0, 0)
        for inverse in ((0, 1), (1, 0)):
            player, targets = apply_shared_impulses(zero, (zero, zero), (x, x),
                                                     1, inverse, .625)
            self.assertEqual(player, x * -1)
            self.assertEqual(targets, tuple(x * (.5 * i) for i in inverse))

    def test_simultaneous_push_and_pull_share_trajectory_budget(self):
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 1, 0), zero, 1)
        metals = (Point(Vec(1, 1, 0), zero, 1), Point(Vec(2, 1, 0), zero, 1))
        for reverse in (False, True):
            order = slice(None, None, -1 if reverse else 1)
            frames = list(evolve_free_links(player, metals[order], (1, -1)[order],
                                            seconds=.15, dt=.1, force_cap_n=10,
                                            power_cap_w=2.5))
            # Equal opposite kicks leave the unit-mass player at rest.
            # Each target's speed squared equals total work divided by 1 kg.
            _, user, targets = frames[-1]
            push, pull = targets[order]
            speed = .375**.5
            drift = .5*.1 + speed*.05
            self.assertEqual(user.position, player.position)
            self.assertAlmostEqual(push.velocity.x, speed, delta=1e-12)
            self.assertAlmostEqual(pull.velocity.x, -speed, delta=1e-12)
            self.assertAlmostEqual(push.position.x, 1 + drift, delta=1e-12)
            self.assertAlmostEqual(pull.position.x, 2 - drift, delta=1e-12)

    def test_resting_pair_is_limited_by_mean_power(self):
        # Two initially stationary 1 kg bodies get impulses ±J. Their
        # combined kinetic energy is J²/(1 kg). A 1 W budget over 0.01 s
        # therefore permits 0.1 N s, even though initial power is zero.
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 1, 0), zero, 1)
        coin = Point(Vec(1, 1, 0), zero, 1)
        for burn in (-1, 1):
            with self.subTest(burn=burn):
                samples = evolve_spatial(player, coin, burn=burn, gravity=0,
                                         seconds=.01, dt=.01, power_cap_w=1)
                next(samples)
                sample = next(samples)
                self.assertAlmostEqual(sample['coin_velocity_m_s'][0], burn*.1, delta=1e-12)
                self.assertAlmostEqual(sample['player_velocity_m_s'][0], -burn*.1, delta=1e-12)
