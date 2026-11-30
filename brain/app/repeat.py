"""Repeating reminders ("every week", "every 3 months"): the rule and the next due date."""
from __future__ import annotations

import calendar
from datetime import date, timedelta
from typing import Any

FREQS = ("daily", "weekly", "monthly", "yearly")


class RepeatError(ValueError):
    pass


def clean_rule(rule: Any) -> dict[str, Any] | None:
    """{"freq": "weekly", "interval": 2} (validated) or None for "doesn't repeat"."""
    if rule is None:
        return None
    if not isinstance(rule, dict):
        raise RepeatError("repeat must be {freq, interval} or null")
    freq = str(rule.get("freq") or "").lower()
    if freq not in FREQS:
        raise RepeatError(f"repeat freq must be one of {', '.join(FREQS)}")
    try:
        raw = rule.get("interval", 1)
        interval = 1 if raw is None else int(raw)
    except (TypeError, ValueError):
        raise RepeatError("repeat interval must be a number") from None
    if not 1 <= interval <= 99:
        raise RepeatError("repeat interval must be 1–99")
    return {"freq": freq, "interval": interval}


def _add_months(d: date, n: int) -> date:
    m = d.month - 1 + n
    y, m = d.year + m // 12, m % 12 + 1
    return date(y, m, min(d.day, calendar.monthrange(y, m)[1]))


def step(d: date, rule: dict[str, Any]) -> date:
    n = int(rule.get("interval") or 1)
    f = rule["freq"]
    if f == "daily":
        return d + timedelta(days=n)
    if f == "weekly":
        return d + timedelta(weeks=n)
    if f == "monthly":
        return _add_months(d, n)
    return _add_months(d, 12 * n)


def next_due(due: date, rule: dict[str, Any], today: date) -> date:
    """The next occurrence after `due`; when it's late, skip ahead to today or later (no pile of misses)."""
    nxt = step(due, rule)
    guard = 0
    while nxt < today and guard < 10000:
        nxt = step(nxt, rule)
        guard += 1
    return nxt
