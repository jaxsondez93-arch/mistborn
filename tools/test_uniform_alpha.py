"""Reference test for *preclamped* candidates, not a Godot solver test."""
import math
import unittest


PLAYER_KG = 70.0
COIN_KG = 0.005
DT = 1 / 120
LIMIT = 8.0
CAP_N = 1200.0


def candidate(along):
    q = min(1.0, max(0.0, (along / LIMIT - 0.75) / 0.25))
    fade = (1 - q)**2 * (1 + 2*q)
    reduced_mass = 1 / (1 / PLAYER_KG + 1 / COIN_KG)
    return min(CAP_N * DT * fade, reduced_mass * max(0.0, LIMIT - along))


def resolve_aligned(links, *, tolerate_recoil=False):
    """Each row is (identity, initial along-speed, candidate impulse)."""
    player_recoil = math.fsum(j for _, _, j in links) / PLAYER_KG
    alpha = 1.0
    for _, speed, j in links:
        growth = j / COIN_KG + player_recoil
        if speed < LIMIT and growth > 0:
            headroom = LIMIT - speed
            if tolerate_recoil:
                headroom = max(headroom, player_recoil - j / PLAYER_KG)
            alpha = min(alpha, headroom / growth)
    return alpha, {identity: alpha * j for identity, _, j in links}


class UniformAlphaReferenceTest(unittest.TestCase):
    def test_recoil_budget_and_sharp_bound(self):
        inv_mass = 1 / COIN_KG + 1 / PLAYER_KG
        second = LIMIT / inv_mass
        recoil = second / PLAYER_KG
        # At the fade/clamp crossing: (3 - epsilon) * epsilon = 1/(2.5*a).
        crossing = (2 / (2.5 * inv_mass)) / (3 + math.sqrt(9 - 4 / (2.5 * inv_mass)))
        scales = {}
        near_peak = 0.0006173
        for epsilon in (0.0, 1e-6, 1e-4, recoil, near_peak, crossing, 2.0):
            with self.subTest(epsilon=epsilon):
                speed = LIMIT - epsilon
                first = candidate(speed)
                # Independent two-row matrix calculation; row 2's nominal
                # 8 m/s headroom always exceeds the recoil from row 1 here.
                c1 = inv_mass * first + recoil
                c2 = first / PLAYER_KG + LIMIT
                expected = min(1.0, LIMIT / c2,
                               max(LIMIT - speed, recoil) / c1 if epsilon else 1.0)
                links = [('near', speed, first), ('rest', 0.0, second)]
                strict = min(1.0, LIMIT / c2, (LIMIT - speed) / c1 if epsilon else 1.0)
                scales[epsilon] = expected
                for ordered in (links, links[::-1]):
                    strict_alpha, strict_applied = resolve_aligned(ordered)
                    self.assertAlmostEqual(strict_alpha, strict, delta=1e-12)
                    self.assertAlmostEqual(strict_applied['near'], strict * first, delta=1e-14)
                    self.assertAlmostEqual(strict_applied['rest'], strict * second, delta=1e-14)
                    alpha, applied = resolve_aligned(ordered, tolerate_recoil=True)
                    self.assertAlmostEqual(alpha, expected, delta=1e-12)
                    self.assertGreater(alpha, 0.5)  # Concrete fade does not attain the class bound.
                    self.assertAlmostEqual(applied['near'], alpha * first, delta=1e-14)
                    self.assertAlmostEqual(applied['rest'], alpha * second, delta=1e-14)
                    post_speed = speed + inv_mass * applied['near'] + applied['rest'] / PLAYER_KG
                    self.assertLessEqual(post_speed, LIMIT + recoil + 1e-12)
        self.assertLess(scales[recoil], scales[crossing])
        self.assertLess(scales[crossing], scales[near_peak])
        self.assertLess(scales[crossing], scales[2.0])
        self.assertLess(scales[recoil], scales[1e-4])
        self.assertEqual(scales[0.0], 1.0)
        # An admissible candidate outside this concrete fade attains 1/2.
        speed = LIMIT - recoil
        alpha, _ = resolve_aligned(
            [('near', speed, (LIMIT - speed) / inv_mass), ('rest', 0.0, second)],
            tolerate_recoil=True,
        )
        self.assertAlmostEqual(alpha, 0.5, delta=1e-12)

    def test_strict_scale_collapses_below_but_not_at_limit(self):
        mu = PLAYER_KG * COIN_KG / (PLAYER_KG + COIN_KG)
        second = mu * LIMIT
        recoil = second / PLAYER_KG
        for epsilon in (1e-4, 1e-6, 0.0):
            with self.subTest(epsilon=epsilon):
                speed = LIMIT - epsilon
                headroom = LIMIT - speed
                # The fade binds at both positive epsilons. Expand it about
                # its endpoint independently of the candidate implementation.
                z = headroom / 2.0
                first = CAP_N * DT * (3*z*z - 2*z*z*z)
                self.assertLessEqual(first, mu * headroom)
                expected = headroom / (recoil + first / mu) if headroom else 1.0
                for order in ([('near', speed), ('rest', 0.0)],
                              [('rest', 0.0), ('near', speed)]):
                    alpha, final = resolve_aligned([
                        (identity, s, candidate(s)) for identity, s in order
                    ])
                    self.assertAlmostEqual(alpha, expected, delta=1e-12)
                    self.assertAlmostEqual(final['near'], expected * first, delta=1e-14)
                    self.assertAlmostEqual(final['rest'], expected * second, delta=1e-14)

    def test_aligned_coins_at_and_below_threshold(self):
        # In this fixture both nonzero candidates bind individually. Write the
        # oracle in terms of the independent headrooms and mass ratio:
        # growth_1 = h1 + h2*m_coin/(m_player+m_coin), not just h1.
        mu = PLAYER_KG * COIN_KG / (PLAYER_KG + COIN_KG)
        h1 = 0.001
        h2 = 8.0
        off_diagonal = h2 * COIN_KG / (PLAYER_KG + COIN_KG)
        expected_below = h1 / (h1 + off_diagonal)
        self.assertAlmostEqual(expected_below, 0.636380, places=6)
        for speed, headroom, expected in [(7.999, h1, expected_below), (8.0, 0.0, 1.0)]:
            with self.subTest(speed=speed):
                links = [('near', speed, candidate(speed)), ('rest', 0.0, candidate(0.0))]
                for ordered in (links, links[::-1]):
                    alpha, impulses = resolve_aligned(ordered)
                    self.assertAlmostEqual(alpha, expected, delta=1e-12)
                    self.assertAlmostEqual(impulses['near'], expected * mu * headroom, delta=1e-14)
                    self.assertAlmostEqual(impulses['rest'], expected * mu * h2, delta=1e-14)
                    recoil = math.fsum(impulses.values()) / PLAYER_KG
                    self.assertLessEqual(impulses['rest'] / COIN_KG + recoil, LIMIT + 1e-12)
                    if headroom:
                        self.assertAlmostEqual(speed + impulses['near'] / COIN_KG + recoil, LIMIT, delta=1e-12)
                    else:
                        self.assertGreater(recoil, 0.0)  # Saturated row is deliberately excluded.
