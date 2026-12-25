"""Strength reserve accounting in baseline-strength seconds."""
from math import isfinite


def step_strength(reserve, requested_fraction, seconds, *, capacity):
    """Return (remaining reserve, mean strength multiplier over this interval).

    Negative fractions store strength; positive fractions tap it above baseline.
    The prototype compression tariff is piecewise linear through the supplied
    author examples: +50%, +100%, +150% cost 0.5, 1.2, 3 reserve units/s.
    Beyond +150% it continues the last slope; this extrapolation is not canon.
    """
    if not (all(map(isfinite, (reserve, requested_fraction, seconds, capacity)))
            and 0 <= reserve <= capacity and seconds > 0 and requested_fraction >= -1):
        raise ValueError('invalid strength reserve, request, duration, or capacity')
    rate = requested_fraction
    if rate <= 0:
        stored = min(capacity - reserve, -rate * seconds)
        return min(capacity, reserve + stored), 1 - stored / seconds
    cost = rate + .4 * max(0, rate - .5) + 2.2 * max(0, rate - 1)
    active_seconds = min(seconds, reserve / cost)
    remaining = 0.0 if active_seconds < seconds else max(0., reserve - cost * seconds)
    return remaining, 1 + rate * (active_seconds / seconds)
