"""Simultaneous 6-DoF link impulses in a frozen world-frame configuration."""
from math import fsum

from power_budget import bounded_kick


def apply_rigid_links(bodies, links, energy_budget_j):
    """Return (scale, post-kick velocity pairs).

    Body: (linear velocity, angular velocity, inverse mass, inverse-inertia
    tensor rows). Use zero mobility for a stationary anchor. Link:
    (source index, target index, source offset, target offset, impulse on target).
    All vectors are world-frame Vecs; offsets are from each center of mass.
    Supply collinear endpoint impulses for isolated angular momentum conservation.
    The nonnegative budget limits net kinetic work, not gross positive link work.
    """
    def cross(a, b):
        return type(a)(a.y*b.z - a.z*b.y, a.z*b.x - a.x*b.z, a.x*b.y - a.y*b.x)

    loads = [[] for _ in bodies]
    for source, target, r_source, r_target, impulse in links:
        opposite = impulse * -1
        loads[source].append((opposite, cross(r_source, opposite)))
        loads[target].append((impulse, cross(r_target, impulse)))

    def total(pairs, index, vector_type):
        return vector_type(*(fsum(getattr(pair[index], axis) for pair in pairs)
                             for axis in ('x', 'y', 'z')))

    updates = []
    for (v, w, inverse_mass, inertia_rows), pairs in zip(bodies, loads, strict=True):
        p = total(pairs, 0, type(v))
        l = total(pairs, 1, type(w))
        dv = p * inverse_mass
        dw = type(w)(*(row.dot(l) for row in inertia_rows))
        updates.append((dv, dw, v.dot(p) + w.dot(l), p.dot(dv) + l.dot(dw)))
    scale = bounded_kick(1., fsum(u[2] for u in updates),
                         .5 * fsum(u[3] for u in updates), energy_budget_j)
    return scale, tuple((v + dv*scale, w + dw*scale)
                        for (v, w, _, _), (dv, dw, _, _) in zip(bodies, updates, strict=True))
