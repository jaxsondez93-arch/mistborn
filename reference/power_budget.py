"""Finite-kick mechanical power budgets for translational Allomancy."""
from math import fsum, sqrt


def bounded_kick(limit, linear, quadratic, budget):
    """Largest nonnegative kick up to limit with work <= budget.

    The work model is linear*kick + quadratic*kick**2; budget and
    quadratic are nonnegative. Callers supply consistent units.
    """
    if limit * (linear + quadratic * limit) <= budget:
        return limit
    root = sqrt(linear*linear + 4*quadratic*budget)
    return (2*budget / (root + linear) if linear >= 0
            else (root - linear) / (2*quadratic))


def shared_impulse_scale(impulses, relative_velocities, target_inverse_masses,
                         player_inverse_mass, energy_budget_j):
    """Uniform scale for simultaneous impulses on distinct targets.

    Inputs are proposed impulses on the targets (N s), matching pre-kick
    target-minus-player velocities (m/s), and inverse masses (1/kg).
    A fixed target has zero inverse mass. Excludes external work and contacts.
    """
    links = tuple(zip(impulses, relative_velocities, target_inverse_masses, strict=True))
    linear = fsum(j.dot(v) for j, v, _ in links)
    recoil_squared = sum(fsum(getattr(j, axis) for j, _, _ in links)**2 for axis in ('x', 'y', 'z'))
    quadratic = .5 * (fsum(j.dot(j)*inv for j, _, inv in links)
                      + player_inverse_mass * recoil_squared)
    return bounded_kick(1.0, linear, quadratic, energy_budget_j)


def apply_shared_impulses(player_velocity, target_velocities, impulses,
                          player_inverse_mass, target_inverse_masses, energy_budget_j):
    """Return scaled simultaneous post-kick velocities, without contact or drag.

    Target velocities and impulses are matching reusable sequences of Vec
    values, one per distinct target. Use zero inverse mass for fixed anchors.
    """
    scale = shared_impulse_scale(
        impulses, (v - player_velocity for v in target_velocities),
        target_inverse_masses, player_inverse_mass, energy_budget_j)
    recoil = type(player_velocity)(
        *(fsum(getattr(j, axis) for j in impulses) for axis in ('x', 'y', 'z')))
    return (player_velocity - recoil * (scale * player_inverse_mass),
            tuple(v + j * (scale * inv)
                  for v, j, inv in zip(target_velocities, impulses, target_inverse_masses, strict=True)))
