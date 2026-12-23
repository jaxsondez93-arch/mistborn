"""Reproducible fixed-anchor calibration benchmark for the simulator."""

from math import sqrt
from typing import NamedTuple

from simulate import Body, ForceLaw, trajectory

LAW = ForceLaw(delta=1.0, epsilon=0.1)
PLAYER_MASS = 70.0
COIN_MASS = 0.005
K = 824040.0
STRENGTH = K * COIN_MASS
GRAVITY = 9.81
DURATION = 4.0
RATES = (120, 240, 480)


def analytical_values():
    """Return exact force, equilibrium height, and energy-predicted turning point."""
    initial_force = STRENGTH / (1.0 + LAW.delta)**2
    weight = PLAYER_MASS * GRAVITY
    equilibrium = sqrt(STRENGTH / weight) - LAW.delta
    initial_energy = weight + STRENGTH / (1.0 + LAW.delta)
    # The roots are y=1 and y=initial_energy/weight-delta-1.
    other_root = initial_energy / weight - LAW.delta - 1.0
    return initial_force, equilibrium, other_root


class CalibrationRun(NamedTuple):
    rate: int
    apex: float
    minimum_height: float
    max_energy_error: float
    max_momentum_error: float
    impacted: bool


def run_calibration():
    """Yield the measured turning point and balance errors at three step sizes."""
    for rate in RATES:
        player = Body(y=1.0, v=0.0, mass=PLAYER_MASS, floor=0.25)
        coin = Body(y=0.0, v=0.0, mass=COIN_MASS, bolted=True)
        events = []
        low = high = player.y
        for sample in trajectory(player, coin, strength=STRENGTH, duration=DURATION,
                                 dt=1.0 / rate, law=LAW, gravity=GRAVITY,
                                 on_event=events.append):
            low = min(low, sample.player_y)
            high = max(high, sample.player_y)
        yield CalibrationRun(rate, high, low, sample.max_abs_energy_residual,
                             sample.max_abs_momentum_residual,
                             any(event.kind == 'impact' for event in events))


def main():
    initial_force, equilibrium, analytic_peak = analytical_values()
    print(f"initial force on player: {initial_force:.9f} N")
    print(f"equilibrium height: {equilibrium:.9f} m")
    print(f"analytic turning height: {analytic_peak:.9f} m")
    print("rate (Hz) | sampled peak (m) | max energy error (J) | no impact")
    for row in run_calibration():
        print(f"{row.rate:>9} | {row.apex:.9f} | "
              f"{row.max_energy_error:.9g} | {not row.impacted}")


if __name__ == "__main__":
    main()
