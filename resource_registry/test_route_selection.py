from datetime import datetime, timezone

try:
    from .route_selection import FailureHolds, Route, rank_routes
except ImportError:
    from route_selection import FailureHolds, Route, rank_routes

NOW = datetime(2026, 12, 22, tzinfo=timezone.utc)


def route(name, **changes):
    values = dict(authorized=True, verified=True, zero_cost=True, task_fit=True,
                  family="alpha", reliability=0.8, latency_s=2.0)
    values.update(changes)
    return Route(name=name, **values)


def test_failure_hold_skips_until_retry_after_and_explicit_reset():
    holds = FailureHolds()
    holds.fail("a", NOW.replace(hour=1))
    assert rank_routes([route("a")], now=NOW, holds=holds) == []
    assert rank_routes([route("a")], now=NOW.replace(hour=0, minute=30), holds=holds) == []
    assert [r.name for r in rank_routes([route("a")], now=NOW.replace(hour=1), holds=holds)] == ["a"]
    holds.fail("a")
    assert rank_routes([route("a")], now=NOW, holds=holds) == []
    holds.reset("a")
    assert [r.name for r in rank_routes([route("a")], now=NOW, holds=holds)] == ["a"]


def test_requires_authorized_verified_zero_cost_and_task_fit():
    candidates = [route("ok"), route("unauthorized", authorized=False),
                  route("unverified", verified=False), route("paid", zero_cost=False),
                  route("wrong-task", task_fit=False), route("spent", quota_exhausted=True)]
    assert [r.name for r in rank_routes(candidates, now=NOW)] == ["ok"]


def test_independent_selection_requires_known_different_family():
    candidates = [route("same", family="alpha"), route("unknown", family=None),
                  route("other", family="beta")]
    assert [r.name for r in rank_routes(candidates, now=NOW, independent_from="alpha")] == ["other"]


def test_ranking_is_reliability_then_known_quota_then_latency_then_name():
    candidates = [route("slow", reliability=.9, latency_s=8, remaining_requests=1),
                  route("z", reliability=.9, latency_s=2, remaining_requests=3),
                  route("a", reliability=.9, latency_s=2, remaining_requests=3),
                  route("unknown", reliability=.9, latency_s=1),
                  route("reliable", reliability=.95, latency_s=20)]
    assert [r.name for r in rank_routes(candidates, now=NOW)] == [
        "reliable", "a", "z", "slow", "unknown"
    ]


def test_known_zero_remaining_requests_is_ineligible():
    candidates = [route("unknown"), route("empty", remaining_requests=0)]
    assert [r.name for r in rank_routes(candidates, now=NOW)] == ["unknown"]
