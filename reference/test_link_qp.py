import math
import unittest

from link_qp import solve_links


X = (1, 0, 0)
Y = (0, 1, 0)


class LinkQPTest(unittest.TestCase):
    def test_saturation_and_inactive_link_under_shared_recoil(self):
        result = solve_links([X, X, Y], 1, [1, 1, 1], [4, .1, 2], [.25, 1, 2])
        self.assertEqual(result, (.25, 0, 1))

    def test_near_collinear_two_link_order(self):
        c = math.cos(1e-5)
        axis = (c, math.sin(1e-5), 0)
        a, b, off = 3, 4, c
        h, k = 1.5, 2
        expected = ((b*h-off*k)/(a*b-off*off), (a*k-off*h)/(a*b-off*off))
        direct = solve_links([X, axis], 1, [2, 3], [h, k], [2, 3])
        reverse = solve_links([axis, X], 1, [3, 2], [k, h], [3, 2])
        for j, r, ref in zip(direct, reversed(reverse), expected):
            self.assertAlmostEqual(j, ref, delta=1e-12)
            self.assertAlmostEqual(r, ref, delta=1e-12)

    def test_anchor_to_free_and_redundant_anchors(self):
        for inverse in (0, 2):
            j, = solve_links([X], 1, [inverse], [1], [2])
            self.assertAlmostEqual(j, 1/(1+inverse), delta=1e-12)
        redundant = solve_links([X, X], 1, [0, 0], [1, 1], [.75, .75])
        self.assertAlmostEqual(sum(redundant), 1, delta=1e-12)

    def test_eight_saturated_links(self):
        self.assertEqual(solve_links([X]*8, 1, [1]*8, [10]*8, [.5]*8), (.5,)*8)

    def test_size_and_nonfinite_input(self):
        with self.assertRaises(ValueError):
            solve_links([X]*9, 1, [1]*9, [1]*9, [1]*9)
        with self.assertRaises(ValueError):
            solve_links([X], 1, [1], [1], [float('nan')])
