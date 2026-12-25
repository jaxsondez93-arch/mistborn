"""Offline, deterministic selection of already-authorized zero-cost routes.

This module ranks metadata only. It performs no dispatch, retries, or quota refresh.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Iterable


@dataclass(frozen=True)
class Route:
    name: str
    authorized: bool
    verified: bool
    zero_cost: bool
    task_fit: bool
    family: str | None
    reliability: float
    latency_s: float
    quota_exhausted: bool = False
    remaining_requests: int | None = None


@dataclass
class FailureHolds:
    """Route hold deadlines. A missing deadline means held indefinitely."""
    _until: dict[str, datetime | None] = field(default_factory=dict)

    def fail(self, route: str, retry_after: datetime | None = None) -> None:
        self._until[route] = _utc(retry_after) if retry_after is not None else None

    def reset(self, route: str) -> None:
        self._until.pop(route, None)

    def is_held(self, route: str, now: datetime) -> bool:
        if route not in self._until:
            return False
        deadline = self._until[route]
        return deadline is None or _utc(now) < deadline


def _utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def rank_routes(
    routes: Iterable[Route],
    *,
    now: datetime,
    holds: FailureHolds | None = None,
    independent_from: str | None = None,
) -> list[Route]:
    """Return eligible routes best-first; unknown family cannot prove independence.

    Ranking prefers reliability, then known remaining quota, then lower latency,
    then stable route name. Unknown quota is not treated as zero. Inputs
    are not mutated and no route is attempted or automatically retried.
    """
    eligible = []
    for route in routes:
        if not (route.authorized and route.verified and route.zero_cost and route.task_fit):
            continue
        if route.quota_exhausted or route.remaining_requests == 0 or (holds is not None and holds.is_held(route.name, now)):
            continue
        if not 0 <= route.reliability <= 1 or route.latency_s < 0:
            continue
        if independent_from is not None and (
            route.family is None or route.family == independent_from
        ):
            continue
        eligible.append(route)
    return sorted(eligible, key=lambda route: (
        -route.reliability,
        -(route.remaining_requests if route.remaining_requests is not None else -1),
        route.latency_s,
        route.name,
    ))
