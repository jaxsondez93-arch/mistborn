"""Acceptance coverage for the gameplay speed limiter and momentum accounting.

These tests intentionally exercise the public trajectory API. The capped pair
is not a conservative potential system: work is checked against force and
actual displacement, while momentum includes gravity, support, and impact
impulses explicitly.
"""

import unittest

from simulate import Body, ForceLaw, potential, trajectory


LAW = ForceLaw(delta=1.0, epsilon=0.1)
LIMIT = 8.0
STRENGTH = 4120.2


def samples(player, target, duration, dt, strength=STRENGTH, **kwargs):
    return list(trajectory(player, target, strength=strength,
                           duration=duration, dt=dt, law=LAW,
                           speed_limit=LIMIT, **kwargs))


class LimiterAcceptanceTests(unittest.TestCase):
    def test_supported_player_launch_and_coin_support_momentum(self):
        # The coin is pinned to its floor; the equal-and-opposite impulse lifts
        # the player. The floor's support impulse is part of pair momentum.
        result = samples(Body(1.0, 0.0, 70.0, floor=1.0),
                         Body(0.0, 0.0, 0.005, floor=0.0), 0.12, 1 / 120)
        end = result[-1]
        self.assertGreater(end.player_v, 0.5, "the Push should produce useful liftoff")
        self.assertEqual(end.target_y, 0.0)
        self.assertEqual(end.target_v, 0.0)
        self.assertAlmostEqual(end.momentum,
                               end.impulse_gravity + end.impulse_support + end.impulse_impact,
                               delta=2e-8)
        self.assertLess(end.max_abs_momentum_residual, 2e-8)

        # With force reported over the last output interval, its work must be
        # associated with the displacement actually traveled, not a potential
        # difference from the uncapped force law.
        applied_work = sum(
            state.mean_force_on_target *
            ((state.target_y - state.player_y) -
             (before.target_y - before.player_y))
            for before, state in zip(result, result[1:])
        )
        self.assertGreater(end.work_allo, 1.0)
        self.assertAlmostEqual(end.work_allo, applied_work, delta=1e-8)
        self.assertLess(end.max_abs_energy_residual, 1e-8)

    def test_free_pair_relative_limit_and_small_recoil(self):
        player_mass, coin_mass = 70.0, 0.005
        duration = 0.08
        capped = samples(Body(1.0, 0.0, player_mass),
                         Body(0.0, 0.0, coin_mass), duration, 1 / 120)
        for state in capped:
            self.assertLessEqual(abs(state.target_v - state.player_v), LIMIT + 1e-9)
            self.assertAlmostEqual(state.momentum, -(player_mass + coin_mass) * 9.81 * state.time,
                                   delta=2e-7)
            self.assertLess(state.max_abs_momentum_residual, 2e-7)
            self.assertAlmostEqual(state.energy_residual, 0.0, delta=2e-5)
        end = capped[-1]
        recoil = end.player_v + 9.81 * end.time
        self.assertGreater(recoil, 0.0)
        self.assertLess(recoil, 0.0006)
        self.assertAlmostEqual(capped[1].player_v - capped[1].target_v, LIMIT, places=9)
        uncapped_drop = potential(-1.0, STRENGTH, LAW) - potential(end.target_y - end.player_y, STRENGTH, LAW)
        self.assertLess(end.work_allo, uncapped_drop / 100)
        pull = samples(Body(0.0, 0.0, player_mass), Body(1.0, 0.0, coin_mass),
                       0.04, 1 / 120, strength=-STRENGTH)
        self.assertAlmostEqual(pull[1].player_v - pull[1].target_v, LIMIT, places=9)
        self.assertLessEqual(abs(pull[-1].target_v - pull[-1].player_v), LIMIT + 1e-9)

    def test_force_fades_and_recovers_with_relative_speed(self):
        def applied_at(separation_speed):
            return samples(Body(1.0, separation_speed, 70.0), Body(0.0, 0.0, 25.0),
                           0.002, 0.002, gravity=0.0)[-1].mean_force_on_target

        full = applied_at(0.0)
        self.assertLess(full, 0.0)
        self.assertAlmostEqual(applied_at(-4.0), full)
        self.assertAlmostEqual(applied_at(1.4), full)
        self.assertAlmostEqual(applied_at(6.0), full)
        self.assertAlmostEqual(applied_at(7.0), full / 2)
        self.assertLess(abs(applied_at(7.99)), abs(full) / 1000)
        self.assertEqual(applied_at(8.0), 0.0)

    def test_external_gravity_can_exceed_the_limit_without_a_pair_kick(self):
        end = samples(Body(1.0, 0.0, 70.0, bolted=True),
                      Body(0.0, -7.95, 0.005), 0.01, 0.01)[-1]
        self.assertLess(end.target_v, -LIMIT)
        self.assertAlmostEqual(end.target_v, -7.95 - 9.81 * end.time)
        self.assertEqual(end.mean_force_on_target, 0.0)
        self.assertEqual(end.work_allo, 0.0)
        self.assertAlmostEqual(end.momentum_residual, 0.0, places=10)

    def test_wall_impact_stops_target_without_chatter(self):
        events = []
        # Along the wall-normal axis, the target's lower bound is floor=0.
        # Push points the coin toward the wall; its inelastic stop transfers
        # the constraint reaction to the player after contact.
        result = samples(Body(1.0, 0.0, 70.0), Body(0.12, 0.0, 0.005, floor=0.0),
                         0.16, 1 / 240, gravity=0.0, restitution=0.0,
                         strength=STRENGTH, on_event=events.append)
        impacts = [event for event in events if event.kind == 'impact']
        self.assertEqual(len(impacts), 1)
        self.assertTrue(all(state.target_y >= -1e-12 for state in result))
        self.assertEqual(result[-1].target_y, 0.0)
        self.assertEqual(result[-1].target_v, 0.0)
        first_impact = impacts[0]
        self.assertAlmostEqual(first_impact.player_v_before - first_impact.target_v_before, LIMIT, places=9)
        self.assertEqual(first_impact.target_v_after, 0.0)
        # An instantaneous stop must not snap the force back to full strength.
        before = [s.mean_force_on_target for s in result[2:] if s.time < first_impact.time]
        recovery_end = first_impact.time + 0.05
        recovering = [abs(s.mean_force_on_target) for a, s in zip(result, result[1:])
                      if a.time >= first_impact.time and s.time <= recovery_end]
        recovered = [abs(s.mean_force_on_target) for a, s in zip(result, result[1:]) if a.time >= recovery_end]
        self.assertLess(max(map(abs, before)), 1.)
        self.assertLess(recovering[0], recovering[-1] / 5)
        self.assertTrue(all(a < b for a, b in zip(recovering, recovering[1:])))
        self.assertGreater(recovered[0], 500.)
        self.assertTrue(all(0 < a - b < 50.0 for a, b in zip(recovered, recovered[1:])))
        self.assertGreater(result[-1].impulse_support, 0.)
        self.assertAlmostEqual(result[-1].impulse_impact, -0.005 * first_impact.target_v_before, places=9)
        self.assertLess(result[-1].max_abs_momentum_residual, 2e-7)

    def test_unclamped_trajectory_converges_as_timestep_is_refined(self):
        def final(dt):
            return samples(Body(1.0, 4.5, 70.0), Body(0.0, -1.7, 25.0),
                           0.1, dt)[-1]

        coarse, medium, fine = (final(dt) for dt in (1 / 120, 1 / 240, 1 / 480))
        # This moderate-mass case does not immediately saturate the relative
        # speed bound. Compare successive refinements instead of pinning a
        # solver-specific trajectory value.
        self.assertLess(abs(coarse.target_v - coarse.player_v), LIMIT)
        coarse_change = abs(coarse.target_y - medium.target_y) + abs(coarse.player_y - medium.player_y)
        fine_change = abs(medium.target_y - fine.target_y) + abs(medium.player_y - fine.player_y)
        self.assertGreater(coarse_change, 1e-9)
        self.assertLess(fine_change, coarse_change * 0.7)


if __name__ == '__main__':
    unittest.main()
