"""Audit the existing airborne coin CSV; do not infer missing impulses."""
import argparse
import csv
import math
from pathlib import Path


# SI units, room Y axis. Keep the first 0.19 s (before the earliest
# support report, with clearance checked at both ends). Lateral axes are locked.
MASS_KG = {'player': 70.0, 'coin': 0.005}
G = 9.81
END_S = 0.19


def group_tests(residuals, unknown_edges):
    """Return independent sums over components not connected to world (None)."""
    neighbors = {body: set() for body in (*residuals, None)}
    for a, b in unknown_edges:
        neighbors[a].add(b)
        neighbors[b].add(a)
    unseen = set(neighbors)
    while unseen:
        pending = [unseen.pop()]
        group = set(pending)
        while pending:
            for body in neighbors[pending.pop()] - group:
                group.add(body)
                unseen.remove(body)
                pending.append(body)
        if None not in group:
            yield tuple(sorted(group)), math.fsum(residuals[b] for b in group)


def audit(trace, hz):
    dt = 1 / hz
    with trace.open(newline='') as f:
        rows = list(csv.DictReader(f))
    if len(rows) != 4 * hz + 1:
        raise ValueError('expected all four seconds and the final sample')
    # Engineering budget, not a rigorous bound on Jolt internals: eight
    # binary32 half-ulps at a 4 m/s scale per endpoint/update, per step.
    budget = {body: 8 * mass * 2**-22 for body, mass in MASS_KG.items()}
    peaks = dict.fromkeys(MASS_KG, 0.0)
    tested = 0
    post_error = pre_error = 0.0
    for index, (a, b) in enumerate(zip(rows, rows[1:])):
        if not math.isclose(float(b['time_s']), (index+1)*dt, abs_tol=1e-12, rel_tol=0):
            raise ValueError('nonconsecutive samples')
        # Beyond the controlled free-flight interval no complete unknown-edge
        # graph was recorded. Conservatively connect both bodies to the world.
        known_free = (index+1)*dt <= END_S
        if not known_free:
            assert not list(group_tests(dict.fromkeys(MASS_KG, 0.0),
                                        [(body, None) for body in MASS_KG]))
            continue
        for row in (a, b):
            if (row['coin_on_floor'] != 'false' or float(row['coin_height_m']) <= 0.025
                    or float(row['height_m']) <= 0.25
                    or float(row['height_m']) - float(row['coin_height_m']) <= 0.275):
                raise ValueError('free-flight geometry assumption failed')
        f_y = float(a['force_on_player_y_n'])
        residuals = {}
        for body, column, sign in [('player', 'vertical_speed_m_s', 1),
                                   ('coin', 'coin_vertical_speed_m_s', -1)]:
            m = MASS_KG[body]
            v0, v1 = float(a[column]), float(b[column])
            if not (abs(v0) < 4 and abs(v1) < 4 and math.isfinite(f_y)):
                raise ValueError('nonfinite input or velocity outside declared budget')
            residuals[body] = m*(v1-v0) - (sign*f_y-m*G)*dt
        for (body,), residual in group_tests(residuals, []):
            peaks[body] = max(peaks[body], abs(residual))
        tested += 1
        dy = float(b['height_m']) - float(a['height_m'])
        post_error = max(post_error, abs(dy - float(b['vertical_speed_m_s'])*dt))
        pre_error = max(pre_error, abs(dy - float(a['vertical_speed_m_s'])*dt))
    if tested == 0:
        raise ValueError('no testable steps')
    print(f'{hz} Hz: {tested}/{len(rows)-1} steps testable ({tested/(len(rows)-1):.2%}); '
          f'{len(rows)-1-tested} UNTESTABLE; X/Z UNTESTABLE (guide reactions)')
    print(f'Position step agreement: updated v {post_error:.3g} m; old v {pre_error:.3g} m')
    for body, peak in peaks.items():
        print(f'{body} Y: {"PASS" if peak <= budget[body] else "FAIL"}, '
              f'{peak:.6g} / {budget[body]:.6g} N s, normalized {peak/budget[body]:.4g}')
    return all(peaks[b] <= budget[b] for b in peaks)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('trace', type=Path)
    parser.add_argument('hz', type=int, choices=(120, 240))
    args = parser.parse_args()
    raise SystemExit(0 if audit(args.trace, args.hz) else 1)
