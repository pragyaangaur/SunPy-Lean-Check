"""Difftest of TimeRange.get_dates (time/timerange.py:428-437) against the Lean model time_get_dates.

Ends are UTC strings from 1972 on, biased to ranges that cross a leap second, where every step of
`TimeDelta(1 day)` is 86400 SI seconds and the dates stop being midnights.
"""
import datetime
import warnings

warnings.simplefilter("ignore")
from time_common import LEAP_DAYS  # noqa: E402
from sunpy.time import TimeRange  # noqa: E402
from harness import run, sstr  # noqa: E402


def stamp(rng, day):
    h, mi, s = rng.randrange(0, 24), rng.randrange(0, 60), rng.randrange(0, 60)
    if rng.random() < 0.2:
        h, mi, s = 0, 0, 0
    return f"{day:%Y-%m-%d} {h:02d}:{mi:02d}:{s:02d}"


def gen(rng):
    if rng.random() < 0.6:
        y, m, d = LEAP_DAYS[rng.randrange(len(LEAP_DAYS))]
        base = datetime.date(y, m, d) + datetime.timedelta(days=rng.randrange(-4, 2))
        kind = "leap"
    else:
        base = datetime.date(1972, 1, 1) + datetime.timedelta(days=rng.randrange(0, 20000))
        kind = "plain"
    a = stamp(rng, base)
    b = stamp(rng, base + datetime.timedelta(days=rng.randrange(0, 7)))
    if rng.random() < 0.3:
        a, b = b, a
    try:
        ds = TimeRange(a, b).get_dates()
        out = []
        for t in ds:
            t.precision = 6
            out.append(t.isot)
        exp = "OK " + ",".join(out)
        cls = kind + ("-shifted" if any(not o.endswith("T00:00:00.000000") for o in out) else "-midnight")
    except ValueError:
        exp, cls = "ERR ValueError", kind + "-err"
    return f"time_get_dates {sstr(a)} {sstr(b)}", exp, cls


if __name__ == "__main__":
    run(gen, exe="spdiff_time")
