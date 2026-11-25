"""`TimeRange` against `spdiff_time` (`time_range_*`), in the TAI scale.

Times are built as `Time(jd1, jd2, format='jd', scale='tai')`, so the model and sunpy see the same two floats. Only TAI
is tested: in UTC the arithmetic goes through erfa's `utctai` and `taiutc`, which the model does not mirror (the
calendar side of UTC is covered by `time_parse_diff.py` and `time_dates_diff.py`). Every float of every answer must
agree bit for bit (`jd1`, `jd2` of the results; `.value` of the unit properties).

Operations: construction with a Time, a Quantity, a TimeDelta and a `datetime.timedelta` as second argument (including
negative ones and swapped endpoints), `dt`, `center`, `hours`, `days`, `minutes`, `seconds`, `split(n)` (also n <= 0),
`window` (cadence > 0, or a window that already covers the range), `next` and `previous` in sequences, `shift`
with every argument type, `in` at and next to the endpoints, `intersects` and `==` / `!=` with times a few
picoseconds to a few nanoseconds apart. Python costs about 100 microseconds per case.
"""
import datetime
import math
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
from astropy.time import Time, TimeDelta
from sunpy.time import TimeRange

from harness import fstr, run

UNITS = {"s": u.s, "min": u.min, "h": u.h, "d": u.d, "ms": u.ms}


def rtime(rng, near=None):
    """A time as two floats: mostly a modern TAI date with a fractional day, sometimes not normalised."""
    if near is not None and rng.random() < 0.6:
        a, b = near
        k = rng.choice([0, 0, 1, -1, 2, -2])
        step = rng.choice([1e-17, 5e-18, 1e-14, 1.16e-14 * 0.5, 1.157e-14, 2.3e-14, 1e-9 / 86400, 0.5e-9 / 86400,
                           1.5e-9 / 86400, 2e-9 / 86400, 1.0 / 86400, 1e-6 / 86400, 1e-12, 1e-10])
        return a, b + k * step
    n = rng.randint(40000, 80000) + 2400000.5
    r = rng.random()
    if r < 0.5:
        b = rng.random()
    elif r < 0.7:
        b = rng.randint(0, 86400 * 1000) / (86400.0 * 1000)
    elif r < 0.8:
        b = rng.choice([0.0, 0.5, -0.5, 0.25, 1.0, 0.999999])
    else:
        b = rng.uniform(-3, 3)
    if rng.random() < 0.1:
        return n + b, 0.0
    return n, b


def rarg_time(rng, near=None):
    a, b = rtime(rng, near)
    return ("T", a, b)


def qty_value(rng, unit):
    r = rng.random()
    if r < 0.2:
        return float(rng.randint(-400, 400))
    if r < 0.4:
        return rng.uniform(-1e3, 1e3)
    if r < 0.55:
        return rng.uniform(0, 10)
    if r < 0.65:
        return rng.choice([0.0, -0.0, 1.0, 3600.0, 86400.0, 0.1, 1e-9, 12.0, 400.0])
    if r < 0.8:
        return float(rng.randint(1, 100000))
    return rng.uniform(-1e5, 1e5) * (1 if unit != "d" else 1e-2)


def rarg_delta(rng, positive=False):
    k = rng.random()
    if k < 0.5:
        unit = rng.choice(list(UNITS))
        v = qty_value(rng, unit)
        if positive:
            v = abs(v) + (1.0 if v == 0 else 0)
        return ("Q", v, unit)
    if k < 0.75:
        a, b = rng.choice([0.0, 1.0, 2.0, -1.0, 400.0]), rng.uniform(-1, 1) * rng.choice([1, 1e-3, 1e-9])
        if positive:
            a, b = abs(a), abs(b) + 1e-12
        return ("D", a, b)
    days = rng.randint(-5, 5) if not positive else rng.randint(0, 5)
    secs = rng.randint(0, 86399)
    us = rng.randint(0, 999999)
    if not positive and rng.random() < 0.3:
        days = -rng.randint(0, 3)
    return ("P", days, secs, us)


def enc(a):
    """Encode an argument for the line protocol."""
    from harness import fbits
    k = a[0]
    if k in ("T", "D"):
        return f"{k} {fbits(a[1])} {fbits(a[2])}"
    if k == "Q":
        return f"Q {fbits(a[1])} {a[2]}"
    return f"P {a[1]} {a[2]} {a[3]}"


def py_time(a):
    return Time(a[1], a[2], format="jd", scale="tai")


def py_delta(a):
    k = a[0]
    if k == "Q":
        return a[1] * UNITS[a[2]]
    if k == "D":
        return TimeDelta(a[1], a[2], format="jd")
    return datetime.timedelta(days=a[1], seconds=a[2], microseconds=a[3])


def py_range(t1, t2):
    return TimeRange(py_time(t1), py_time(t2))


def tj(t):
    return f"{fstr(t._time.jd1)} {fstr(t._time.jd2)}"


def rj(r):
    return f"{tj(r.start)} {tj(r.end)}"


def rrange(rng):
    """Two Time args making a range: lengths from zero to years, sometimes swapped."""
    a = rarg_time(rng)
    r = rng.random()
    if r < 0.1:
        b = a
    elif r < 0.5:
        b = ("T", a[1] + rng.choice([-1, 1]) * rng.choice([1, 2, 10, 100, 400]), a[2] + rng.choice([0, 0.1, -0.2, rng.random() * 1e-3]))
    elif r < 0.7:
        b = ("T", a[1], a[2] + rng.choice([-1, 1]) * rng.choice([1e-4, 1e-7, 3e-10]) * rng.random())
    else:
        b = rarg_time(rng)
    return a, b


def gen(rng):
    op = rng.choice(["new", "new", "new", "props", "split", "split", "window", "window", "walk", "shift", "shift",
                     "contains", "pair", "pair"])
    if op == "new":
        x = rarg_time(rng)
        r = rng.random()
        y = rarg_time(rng, (x[1], x[2])) if r < 0.3 else rarg_delta(rng)
        try:
            want = "OK " + rj(TimeRange(py_time(x), py_time(y) if y[0] == "T" else py_delta(y)))
        except Exception as e:  # noqa: BLE001
            want = f"ERR {type(e).__name__}"
        return f"time_range_new {enc(x)} {enc(y)}", want, "new " + y[0]
    a, b = rrange(rng)
    rg = f"{enc(a)} {enc(b)}"
    r = py_range(a, b)
    if op == "props":
        q = r.dt.to_value("d") if False else None
        want = (f"OK {tj_td(r.dt)} {tj(r.center)} {fstr(r.hours.value)} {fstr(r.days.value)} "
                f"{fstr(r.minutes.value)} {fstr(r.seconds.value)}")
        return f"time_range_props {rg}", want, "props"
    if op == "split":
        n = rng.choice([1, 2, 3, 4, 5, 7, 10, 12, 33, 100, 0, -1, -5]) if rng.random() < 0.9 else rng.randint(1, 60)
        if n <= 0:
            try:
                r.split(n)
                want = "NO ERROR"
            except ValueError:
                want = "ERR ValueError"
            return f"time_range_split {rg} {n}", want, "split err"
        want = "OK " + ",".join(rj(p) for p in r.split(n))
        return f"time_range_split {rg} {n}", want, "split ok"
    if op == "window":
        dt_days = float((r.end - r.start).jd)
        # keep the number of windows modest: cadence at least dt / 300 days
        unit = rng.choice(["s", "min", "h", "d", "ms"])
        scale = {"s": 86400.0, "min": 1440.0, "h": 24.0, "d": 1.0, "ms": 86400000.0}[unit]
        kind = rng.random()
        if dt_days <= 0 or kind < 0.05:
            c = ("Q", rng.choice([0.0, -1.0, -5.0]), unit)
            w = ("Q", (dt_days + 1.0) * scale, unit)   # one window covers the range
        else:
            lo = dt_days / 300.0 * scale
            cv = rng.uniform(max(lo, 1e-3), max(lo, 1e-3) * rng.choice([1.5, 5, 50]) + 1e-3) if rng.random() < 0.6 else float(max(1, int(lo) + 1))
            c = ("Q", cv, unit) if rng.random() < 0.7 else rarg_delta_pos_from(rng, cv, unit)
            w = rarg_delta(rng)
            if rng.random() < 0.7:
                w = ("Q", abs(w[1]) if w[0] == "Q" else rng.uniform(0, cv), w[2] if w[0] == "Q" else unit)
        cd, wd = py_delta(c), py_delta(w)
        want = "OK " + ",".join(rj(p) for p in r.window(cd, wd))
        return f"time_range_window {rg} {enc(c)} {enc(w)}", want, "window"
    if op == "walk":
        ops = "".join(rng.choice("np") for _ in range(rng.randint(1, 8)))
        rr = py_range(a, b)
        for ch in ops:
            rr = rr.next() if ch == "n" else rr.previous()
        return f"time_range_walk {rg} {ops}", "OK " + rj(rr), "walk"
    if op == "shift":
        d1, d2 = rarg_delta(rng), rarg_delta(rng)
        rr = py_range(a, b)
        rr.shift(py_delta(d1), py_delta(d2))
        return f"time_range_shift {rg} {enc(d1)} {enc(d2)}", "OK " + rj(rr), "shift"
    if op == "contains":
        pick = rng.choice([r.start, r.end, None])
        if pick is None:
            t = rarg_time(rng)
        else:
            t = rarg_time(rng, (float(pick._time.jd1), float(pick._time.jd2)))
        want = "true" if py_time(t) in r else "false"
        return f"time_range_contains {rg} {enc(t)}", want, "contains " + want
    # pair
    c, d = (rrange(rng) if rng.random() < 0.3 else (None, None))
    if c is None:
        # a range sharing or neighbouring an endpoint of r
        e1 = ("T", float(r.start._time.jd1), float(r.start._time.jd2))
        e2 = ("T", float(r.end._time.jd1), float(r.end._time.jd2))
        k = rng.random()
        if k < 0.3:
            c = rarg_time(rng, (e2[1], e2[2]))
            d = rarg_time(rng, (e2[1], e2[2] + rng.choice([1e-3, 0.5, 2.0])))
        elif k < 0.6:
            c, d = rarg_time(rng, (e1[1], e1[2])), rarg_time(rng, (e1[1], e1[2]))
        else:
            c, d = rarg_time(rng, (e1[1], e1[2])), rarg_time(rng, (e2[1], e2[2]))
    o = py_range(c, d)
    bl = lambda x: "1" if x else "0"  # noqa: E731
    want = f"OK {bl(r.intersects(o))} {bl(o.intersects(r))} {bl(r == o)} {bl(r != o)}"
    return f"time_range_pair {rg} {enc(c)} {enc(d)}", want, "pair " + want[3:]


def tj_td(d):
    return f"{fstr(d._time.jd1)} {fstr(d._time.jd2)}"


def rarg_delta_pos_from(rng, cv, unit):
    """A cadence as a TimeDelta or timedelta of roughly the size of `cv` units."""
    days = cv / {"s": 86400.0, "min": 1440.0, "h": 24.0, "d": 1.0, "ms": 86400000.0}[unit]
    if rng.random() < 0.5:
        return ("D", float(int(days)), days - int(days))
    tot_us = max(1, int(days * 86400e6))
    return ("P", tot_us // 86400000000, (tot_us // 1000000) % 86400, tot_us % 1000000)


if __name__ == "__main__":
    run(gen, exe="spdiff_time")
