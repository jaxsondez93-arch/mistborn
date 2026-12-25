import unittest

from spatial_world import Bubble, Point, Vec, evolve_spatial


class BubbleCrossingTest(unittest.TestCase):
    def test_clock_integrates_partial_steps_without_changing_mechanics(self):
        # Room frame: the coin crosses a 2 m chord at 2 m/s, entering
        # at t=0.5 s and leaving at t=1.5 s. No forces act on the coin.
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 4, 0), zero, 70)
        coin = Point(Vec(-2, 1, 0), Vec(2, 0, 0), .005)
        bubble = Bubble(Vec(0, 1, 0), 1, 8)
        for dt in (.4, .125):
            with self.subTest(dt=dt):
                last = None
                for last in evolve_spatial(player, coin, seconds=2, dt=dt,
                                           gravity=0, bubbles=(bubble,)):
                    pass
                self.assertAlmostEqual(last['target_local_time_s'], 9, delta=1e-12)
                self.assertAlmostEqual(last['player_local_time_s'], 2, delta=1e-12)
                self.assertAlmostEqual(last['coin_position_m'][0], 2, delta=1e-12)
                self.assertEqual(last['coin_velocity_m_s'], [2, 0, 0])

    def test_impact_signal_crosses_bubble_diameter(self):
        # Impact at t=1 s, then 4 m to the receiver: 2 m in the 8x
        # bubble and 2 m outside. Set sound speed to 4 m/s for this fixture.
        player = Point(Vec(0, 4, 0), Vec(0, 0, 0), 70)
        coin = Point(Vec(-2, 1, 0), Vec(0, -1, 0), .005)
        bubble = Bubble(Vec(0, 0, 0), 1, 8)
        for dt in (.25, .125):
            with self.subTest(dt=dt):
                samples = evolve_spatial(player, coin, seconds=2, dt=dt,
                                         gravity=0, bubbles=(bubble,),
                                         receiver=Vec(2, 0, 0), sound_speed=4)
                first = next(s for s in samples if s['impact_signal_arrived'])
                self.assertAlmostEqual(first['first_impact_arrival_s'], 1.5625, delta=1e-12)
                self.assertEqual(first['time_s'], 1.75 if dt == .25 else 1.625)
                samples = evolve_spatial(player, coin, seconds=2, dt=dt,
                                         gravity=0, bubbles=(bubble,),
                                         receiver=Vec(2, 0, 0), sound_speed=4,
                                         bubble_signal_transport=False)
                first = next(s for s in samples if s['impact_signal_arrived'])
                self.assertEqual(first['first_impact_arrival_s'], 2)

    def test_pulsed_lamp_across_bubble_arrives_earlier(self):
        # Four metre ray in vacuum: 13.34 ns normally, 7.51 ns when
        # the middle two metres are traversed at eight times the ray speed.
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 4, 0), zero, 70)
        coin = Point(Vec(2, 1, 0), zero, .005)
        bubble = Bubble(Vec(0, 1, 0), 1, 8)
        for bubbles, transport, expected in (((), True, 15e-9), ((bubble,), True, 10e-9),
                                              ((bubble,), False, 15e-9)):
            with self.subTest(bubbles=bubbles, transport=transport):
                samples = evolve_spatial(player, coin, seconds=20e-9, dt=5e-9,
                                         gravity=0, bubbles=bubbles, lamp_on_s=0,
                                         lamp=Vec(-2, 1, 0), refractive_index=1,
                                         bubble_signal_transport=transport)
                first = next(s for s in samples if s['direct_irradiance_w_m2'] > 0)
                self.assertAlmostEqual(first['time_s'], expected, delta=1e-20)

    def test_clocks_only_does_not_disable_overlapping_clocks(self):
        zero = Vec(0, 0, 0)
        player = Point(Vec(0, 1, 0), zero, 70)
        coin = Point(Vec(3, 1, 0), zero, .005)
        fast = Bubble(player.position, 1, 8)
        slow = Bubble(player.position, 1, .25)
        for transport in (False, True):
            with self.subTest(transport=transport):
                samples = evolve_spatial(player, coin, seconds=.25, dt=.25,
                                         gravity=0, bubbles=(fast, slow),
                                         bubble_signal_transport=transport)
                next(samples)
                sample = next(samples)
                self.assertEqual(sample['player_local_time_s'], .5)
                self.assertEqual(sample['target_local_time_s'], .25)
