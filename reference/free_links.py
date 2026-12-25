"""Contact-free 3D trajectory reference for simultaneous Push and Pull."""
from dataclasses import replace
from math import isfinite

from power_budget import apply_shared_impulses
from spatial_world import Vec
from world import PUSH_LAW, allomantic_coupling, radial_force_law


def evolve_free_links(player, targets, burns, *, seconds, dt, force_cap_n,
                      power_cap_w, falloff='baseline', anchored=()):
    """Yield (room time, player Point, target Points) after each drift.

    Distinct targets and constant burns; no gravity, drag or contact.
    ``anchored`` contains indices of stationary, externally supported targets.
    The cap is per link; the positive mean power limit is shared.
    """
    targets = tuple(targets)
    burns = tuple(burns)
    if len(targets) != len(burns) or any(not -1 <= b <= 1 for b in burns):
        raise ValueError('expected one signed burn in [-1, 1] per target')
    if (any(not isfinite(p.mass) or p.mass <= 0 for p in (player, *targets))
            or not isfinite(dt) or dt <= 0
            or any(not isfinite(x) or x < 0 for x in (seconds, force_cap_n, power_cap_w))):
        raise ValueError('expected positive masses and step, finite nonnegative duration and caps')
    force = radial_force_law(falloff)
    strengths = tuple(allomantic_coupling(player.mass, q.mass, b, 1, 0, 1)
                      for q, b in zip(targets, burns))
    anchored = frozenset(anchored)
    if any(i not in range(len(targets)) or targets[i].velocity.norm() for i in anchored):
        raise ValueError('anchors must identify stationary targets')
    inverse_masses = tuple(0 if i in anchored else 1/q.mass for i, q in enumerate(targets))
    inverse_player = 1/player.mass
    zero = Vec(0, 0, 0)
    t = 0.0
    step = 0
    yield t, player, targets
    while t < seconds:
        step += 1
        end = min(seconds, step*dt)
        h = end - t
        impulses = []
        for q, strength in zip(targets, strengths):
            offset = q.position - player.position
            d = offset.norm()
            if d and strength:
                magnitude = min(force_cap_n, force(d, abs(strength), PUSH_LAW))
                axis = Vec(offset.x/d, offset.y/d, offset.z/d)
                impulses.append(axis * ((1 if strength > 0 else -1) * magnitude*h))
            else:
                impulses.append(zero)
        v, target_velocities = apply_shared_impulses(
            player.velocity, tuple(q.velocity for q in targets), impulses,
            inverse_player, inverse_masses, power_cap_w*h)
        player = replace(player, position=player.position + v*h, velocity=v)
        targets = tuple(replace(q, position=q.position + w*h, velocity=w)
                        for q, w in zip(targets, target_velocities))
        t = end
        yield t, player, targets
