import unittest

from simulate import Body, DELTA, EPSILON, ForceLaw, G, force, potential, run, trajectory


class MechanicsTests(unittest.TestCase):
    def test_potential_matches_signed_force_across_cutoff(self):
        h = 1e-7
        for strength in (-2.0, 2.0):
            for d in (-1.0, -EPSILON, -EPSILON / 2, 0, EPSILON / 2, EPSILON, 1.0):
                numerical = (potential(d - h, strength) - potential(d + h, strength)) / (2 * h)
                self.assertAlmostEqual(numerical, force(d, strength), delta=2e-5)
        self.assertEqual(force(0, 2.0), 0.0)

    def test_liftoff_threshold_and_landing(self):
        for ratio in (0.9, 1.0):
            for sample in run('floor', 0.1, ratio, duration=0.1, dt=0.001):
                self.assertAlmostEqual(sample.player_y, 1.0)
                self.assertAlmostEqual(sample.player_v, 0.0)
        samples = list(run('floor', 0.1, 1.1, duration=1.0, dt=0.001, switch=(0.25, 0.0)))
        self.assertAlmostEqual(samples[1].player_v / 0.001, 0.1 * G, delta=1e-4)
        self.assertGreater(max(s.player_y for s in samples), 1.0)
        self.assertLess(samples[-1].work_impact, 0.0)
        self.assertEqual((samples[-1].player_y, samples[-1].player_v), (1.0, 0.0))
        self.assertTrue(all(s.player_y >= 1.0 and s.target_y == 0.0 for s in samples))

    def test_soft_core_can_both_lift_and_lose_support_before_cutoff(self):
        # With epsilon > delta the peak is inside the soft core, and the
        # weight can exceed the force at epsilon without preventing liftoff.
        law = ForceLaw(delta=1.0, epsilon=2.0)
        for height, rises in ((0.5, False), (1.0, True), (1.8, False)):
            with self.subTest(height=height):
                end = list(trajectory(Body(height, 0.0, 1.0, floor=height),
                                      Body(0.0, 0.0, 1.0, bolted=True),
                                      strength=32.0, gravity=3.75,
                                      duration=0.05, dt=0.005, law=law))[-1]
                if rises:
                    self.assertGreater(end.player_y, height)
                    self.assertGreater(end.player_v, 0.0)
                else:
                    self.assertEqual((end.player_y, end.player_v), (height, 0.0))

    def test_bolt_holds_under_pull_while_floor_releases(self):
        kwargs = dict(duration=0.02, dt=0.001)
        floor = list(run('floor', 0.1, -2.0, **kwargs))[-1]
        bolt = list(run('bolt', 0.1, -2.0, **kwargs))[-1]
        self.assertGreater(floor.target_y, 0.0)
        self.assertEqual((bolt.target_y, bolt.target_v), (0.0, 0.0))
        self.assertEqual(bolt.player_y, 1.0)
        self.assertEqual(bolt.work_allo, 0.0)

    def test_airborne_momentum_accounts_for_gravity(self):
        samples = run('free', 0.25, 1.5, duration=0.25, dt=0.001)
        for s in samples:
            self.assertAlmostEqual(s.player_v + 0.25 * s.target_v, -1.25 * G * s.time)

    def test_impact_at_end_of_step_and_rebound(self):
        for restitution in (0.0, 0.5, 1.0):
            samples = list(trajectory(Body(0.25, -2.0, 3.0, floor=0.0), Body(1.0, 0.0, 1.0),
                                      strength=0, duration=0.25, dt=0.125, gravity=0,
                                      restitution=restitution))
            self.assertEqual(samples[1].player_y, 0.0)
            self.assertEqual(samples[1].player_v, 2.0 * restitution)
            self.assertEqual(samples[-1].work_impact, -6.0 * (1 - restitution**2))
            self.assertEqual(samples[-1].energy_residual, 0.0)

    def test_accelerating_bodies_hit_before_end_of_step(self):
        events = []
        samples = trajectory(Body(1.0, 0.0, 2.0, floor=0.0),
                             Body(1.0, 0.0, 3.0, floor=0.0),
                             strength=0, duration=0.75, dt=0.75, gravity=8,
                             restitution=0.5, on_event=events.append)
        end = list(samples)[-1]
        for height, speed in ((end.player_y, end.player_v), (end.target_y, end.target_v)):
            self.assertAlmostEqual(height, 0.25)
            self.assertAlmostEqual(speed, 0.0)
        self.assertAlmostEqual(end.work_impact, -30.0)
        self.assertAlmostEqual(end.energy_residual, 0.0)
        self.assertEqual((end.player_mode, end.target_mode), ('rebound', 'rebound'))
        self.assertEqual([(e.kind, e.body, e.detail) for e in events],
                         [('impact', 'player', 'rebound'), ('impact', 'target', 'rebound')])
        for event in events:
            self.assertAlmostEqual(event.time, 0.5)
            for speed in (event.player_v_before, event.target_v_before):
                self.assertAlmostEqual(speed, -4.0)
            for speed in (event.player_v_after, event.target_v_after):
                self.assertAlmostEqual(speed, 2.0)

    def test_inelastic_collapse_is_accounted_for_as_impact_work(self):
        def at(time, rest_speed):
            samples = trajectory(Body(1.0, 0.0, 2.0, floor=0.0), Body(0.0, 0.0, 1.0),
                                 strength=0, duration=time, dt=0.2, gravity=8,
                                 restitution=0.5, rest_speed=rest_speed)
            return list(samples)[-1]

        self.assertEqual(at(1.485, 0.05).player_mode, 'stick')
        self.assertEqual(at(1.485, 0.005).player_mode, 'rebound')
        for rest_speed in (0.05, 0.005):
            end = at(1.6, rest_speed)
            self.assertEqual((end.player_mode, end.player_y, end.player_v), ('stick', 0.0, 0.0))
            self.assertAlmostEqual(end.work_impact, -16.0)
            self.assertAlmostEqual(end.max_abs_energy_residual, 0.0)

    def test_contact_releases_mid_step_when_pull_changes_direction(self):
        events = []
        samples = list(run('floor', 0.01, -2.0, duration=0.1, dt=0.01, on_event=events.append))
        self.assertEqual(samples[0].player_mode, 'stick')
        self.assertTrue(any(s.player_mode == 'liftoff' and s.player_y > 1.0 for s in samples))
        release = next(e for e in events if e.kind == 'liftoff' and e.body == 'player')
        self.assertGreater(release.time, 0.0)
        self.assertLess(release.time, 0.1)
        self.assertEqual((release.player_v_before, release.player_v_after), (0.0, 0.0))

    def test_switch_sums_potential_drops_at_off_grid_time(self):
        switch_time = 0.075
        samples = list(run('bolt', 0.1, 3.0, duration=0.2, dt=0.01, switch=(switch_time, -1.0)))
        middle = next(s for s in samples if s.time == switch_time)
        end = samples[-1]
        scale = G * (1.0 + DELTA)**2
        first = potential(-1.0, 3 * scale) - potential(-middle.player_y, 3 * scale)
        second = potential(-middle.player_y, -scale) - potential(-end.player_y, -scale)
        self.assertGreater(first, 0.0)
        self.assertLess(second, 0.0)
        self.assertAlmostEqual(end.work_allo, first + second)
        self.assertLess(abs(end.energy_residual), 0.01)

    def test_bolted_push_apex_matches_energy_prediction(self):
        ratio = 1.5
        expected_y = 1.0 + (ratio - 1.0) * (1.0 + DELTA)
        samples = run('bolt', 0.1, ratio, duration=1.0, dt=0.001)
        self.assertAlmostEqual(max(s.player_y for s in samples), expected_y, delta=1e-5)

    def test_light_target_can_pass_through_cutoff_without_large_energy_error(self):
        events = []
        samples = list(run('free', 0.01, -2.0, duration=0.25, dt=0.004, on_event=events.append))
        self.assertTrue(any(s.target_y > s.player_y for s in samples))
        self.assertLess(samples[-1].max_abs_energy_residual, 0.01)
        self.assertEqual([e.detail for e in events[:3]], [-EPSILON, 0.0, EPSILON])
        for event in events:
            self.assertAlmostEqual(event.separation, event.detail)
            self.assertEqual((event.player_v_before, event.target_v_before),
                             (event.player_v_after, event.target_v_after))

    def test_fixed_burn_work_and_smooth_segment_convergence(self):
        def final(dt):
            return list(run('bolt', 0.1, 2.0, duration=0.3, dt=dt))[-1]

        coarse, fine = final(0.006), final(0.003)
        strength = 2 * G * (1.0 + DELTA)**2
        self.assertAlmostEqual(fine.work_allo, strength * (1 / (1 + DELTA)
                                                          - 1 / (fine.player_y + DELTA)))
        self.assertLess(fine.work_allo, strength / (1 + DELTA))
        self.assertLess(abs(fine.energy_residual), 0.3 * abs(coarse.energy_residual))


if __name__ == '__main__':
    unittest.main()
