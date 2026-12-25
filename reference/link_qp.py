"""Small translational multi-link reference, independent of Godot's contact solver."""
from itertools import product
from math import fsum, isfinite


def _solve(matrix, rhs):
    rows = [list(row) + [value] for row, value in zip(matrix, rhs)]
    for i in range(len(rows)):
        pivot = max(range(i, len(rows)), key=lambda j: abs(rows[j][i]))
        rows[i], rows[pivot] = rows[pivot], rows[i]
        if rows[i][i] == 0.0:
            return None
        for j in range(i + 1, len(rows)):
            scale = rows[j][i] / rows[i][i]
            for k in range(i + 1, len(rows) + 1):
                rows[j][k] -= scale * rows[i][k]
    solution = [0.0] * len(rows)
    for i in reversed(range(len(rows))):
        solution[i] = (rows[i][-1] - fsum(rows[i][j] * solution[j]
                         for j in range(i + 1, len(rows)))) / rows[i][i]
    return solution


def solve_links(axes, player_inverse, target_inverses, headrooms, caps):
    """Minimize ½jᵀAj − hᵀj, 0 ≤ j ≤ caps, for at most eight links.

    Axes are unit vectors pointing along force on the player. A zero target
    inverse mass represents a fixed anchor. Redundant anchors can make the
    solution nonunique; singular free sets are skipped in favor of a vertex
    of the optimal set. Shared budgets and strict caps on *all* post-step speeds
    are not constraints in this reference. A lower-bound link can overshoot
    from shared recoil even when its own impulse is zero.
    """
    n = len(axes)
    if not (n <= 8 and n == len(target_inverses) == len(headrooms) == len(caps)):
        raise ValueError('expected matching inputs for at most eight links')
    if (not isfinite(player_inverse) or player_inverse <= 0
            or any(not isfinite(x) or x < 0 for x in target_inverses)
            or any(not isfinite(x) for x in headrooms)
            or any(not isfinite(x) or x < 0 for x in caps)
            or any(len(axis) != 3 or not abs(fsum(x*x for x in axis)-1) <= 1e-12 for axis in axes)):
        raise ValueError('expected unit axes, valid inverse masses and finite bounds')
    matrix = [[player_inverse * fsum(x*y for x, y in zip(a, b))
               + (target_inverses[i] if i == j else 0.0)
               for j, b in enumerate(axes)] for i, a in enumerate(axes)]
    for states in product(*((0,) if cap == 0 else (1, 0, 2) for cap in caps)):
        free = [i for i, state in enumerate(states) if state == 1]
        upper = [i for i, state in enumerate(states) if state == 2]
        impulses = [caps[i] if states[i] == 2 else 0.0 for i in range(n)]
        values = _solve([[matrix[i][j] for j in free] for i in free],
                        [headrooms[i] - fsum(matrix[i][j] * caps[j] for j in upper) for i in free])
        if values is None or any(not 0 <= value <= caps[i] for i, value in zip(free, values)):
            continue
        for i, value in zip(free, values):
            impulses[i] = value
        for i, state in enumerate(states):
            if state == 1 or caps[i] == 0:
                continue
            terms = [matrix[i][j] * impulses[j] for j in range(n)]
            gradient = fsum(terms) - headrooms[i]
            tolerance = 1e-12 * max(abs(headrooms[i]), fsum(map(abs, terms)))
            if (gradient if state == 0 else -gradient) < -tolerance:
                break
        else:
            return tuple(impulses)
    raise ArithmeticError('no active set satisfied the link QP')
