import unittest

from spatial_world import Point, Vec, evolve_spatial


class IronFrameTest(unittest.TestCase):
    def test_mass_jump_uses_declared_conservation_frame(self):
        player = Point(Vec(0, 1, 0), Vec(20, 0, 0), 80)
        coin = Point(Vec(10, 1, 0), Vec(0, 0, 0), .005)
        for frame, speed, impulse, energy in ((0, 10, 0, -8000),
                                               (15, 17.5, 1200, 8500)):
            with self.subTest(frame=frame):
                samples = evolve_spatial(player, coin, gravity=0, seconds=.02, dt=.02,
                                         mass_changes=((.01, 160),),
                                         iron_frame_velocity=Vec(frame, 0, 0))
                event = next(s for s in samples if s['time_s'] == .01)
                self.assertEqual(event['player_velocity_m_s'][0], speed)
                self.assertEqual(event['iron_room_frame_impulse_ns'][0], impulse)
                self.assertEqual(event['mass_change_kinetic_j'], energy)
