"""Differential test of the scraper helpers against real sunpy.

Five groups of cases, all offline:

* ``timestep``: `sunpy.net.scraper_utils.extract_timestep` on random patterns of datetime directives and text.
* ``floor``: `date_floor` of an astropy `Time` (including the leap seconds of 2015 and 2016) for each timestep.
* ``exdict``: `get_timerange_from_exdict` on random dictionaries of integer metadata, including the keys it ignores.
* ``range``: `Scraper.range` on a `TimeRange`, from the directory part of the pattern, with `%Y %y %m %d %j %H %M %S %b %B`.
* ``init``: `Scraper.__init__`, the `pattern` and `datetime_pattern` it builds from a format string and keywords, and the
  exceptions of `str.format`.

Time per case: about 150 microseconds for `range` (TimeRange and Time construction dominate), about 30 for the others.
`TimeRange` and `Time` are built by sunpy and astropy, nothing here is mocked.
"""
import datetime
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from harness import run, sstr
import net_common  # noqa: F401  (silences warnings)

from astropy.time import Time
from dateutil.relativedelta import relativedelta

from sunpy.net.scraper import Scraper
from sunpy.net.scraper_utils import date_floor, extract_timestep, get_timerange_from_exdict
from sunpy.time import TimeRange

LEAPS = ["2016-12-31", "2015-06-30", "2012-06-30", "2008-12-31"]
STEPS = {"s": relativedelta(seconds=1), "m": relativedelta(minutes=1), "h": relativedelta(hours=1),
         "d": relativedelta(days=1), "mo": relativedelta(months=1), "y": relativedelta(years=1)}


def tag_of(rd):
    if rd is None:
        return "none"
    for k, v in STEPS.items():
        if rd == v:
            return k
    raise AssertionError(rd)


def fields(dt):
    return f"{dt.year} {dt.month} {dt.day} {dt.hour} {dt.minute} {dt.second}"


# ---------------------------------------------------------------- timestep
DIRECTIVES = ["%Y", "%y", "%m", "%d", "%j", "%H", "%M", "%S", "%b", "%B", "%I", "%e", "%f", "%W", "%%"]


def rand_pattern(rng, directives=DIRECTIVES, lo=0, hi=5):
    parts = []
    for _ in range(rng.randint(lo, hi)):
        parts.append(rng.choice(directives) if rng.random() < 0.7 else rng.choice(["/", "_", ".", "x", "data", "-"]))
    return "".join(parts)


def gen_timestep(rng):
    p = rand_pattern(rng)
    tag = tag_of(extract_timestep(p))
    return f"net_scraper_timestep {sstr(p)}", tag, "timestep-" + tag


# ---------------------------------------------------------------- floor
def rand_time(rng, leap=0.1):
    if rng.random() < leap:
        d = rng.choice(LEAPS)
        return d + "T23:59:60", (int(d[:4]), int(d[5:7]), int(d[8:]), 23, 59, 60)
    dt = datetime.datetime(rng.choice([1990, 2000, 2016, 2020, 2024, 2100, rng.randint(1980, 2150)]),
                           rng.randint(1, 12), 1) + datetime.timedelta(
        days=rng.randint(0, 30), hours=rng.choice([0, 23, rng.randint(0, 23)]),
        minutes=rng.choice([0, 59, rng.randint(0, 59)]), seconds=rng.choice([0, 59, rng.randint(0, 59)]))
    return dt.isoformat(), (dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second)


def render_dt(dt):
    return f"{dt.year:04d}-{dt.month:02d}-{dt.day:02d}T{dt.hour:02d}:{dt.minute:02d}:{dt.second:02d}.{dt.microsecond:06d}"


def gen_floor(rng):
    iso, f = rand_time(rng)
    tag = rng.choice(list(STEPS))
    out = date_floor(Time(iso), STEPS[tag])
    return f"net_scraper_floor {' '.join(map(str, f))} {tag}", render_dt(out), "floor-" + ("leap" if f[5] == 60 else tag)


# ---------------------------------------------------------------- exdict
KEYS = ["year", "month", "day", "hour", "minute", "second", "millisecond", "day_of_year", "microsecond", "week_number"]


def rand_ex(rng):
    ex = {}
    base = rng.choice([[], ["year"], ["year", "month"], ["year", "month", "day"], ["year", "month", "day", "hour"],
                       ["year", "month", "day", "hour", "minute"], ["year", "month", "day", "hour", "minute", "second"]])
    for k in base:
        ex[k] = None
    for k in KEYS:
        if rng.random() < 0.12:
            ex[k] = None
    if rng.random() < 0.04:
        ex.pop("year", None)
    def pick(good, bad):
        return lambda: rng.choice(bad) if rng.random() < 0.02 else good()

    ranges = {"year": pick(lambda: rng.choice([2020, 2000, 1900, 2100, 2024, 2023, 1, 9999, rng.randint(1, 2200)]), [0, 10000]),
              "month": pick(lambda: rng.choice([1, 2, 12, rng.randint(1, 12)]), [0, 13]),
              "day": pick(lambda: rng.choice([1, 28, 29, 31, rng.randint(1, 28)]), [0, 32, 31]),
              "hour": pick(lambda: rng.choice([0, 23, rng.randint(0, 23)]), [24]),
              "minute": pick(lambda: rng.choice([0, 59, rng.randint(0, 59)]), [60]),
              "second": pick(lambda: rng.choice([0, 59, rng.randint(0, 59)]), [60]),
              "millisecond": pick(lambda: rng.choice([0, 1, 500, 999, rng.randint(0, 999)]), [1000]),
              "day_of_year": lambda: rng.randint(1, 366), "microsecond": lambda: rng.randint(0, 999999),
              "week_number": lambda: rng.randint(0, 53)}
    out = {k: ranges[k]() for k in ex}
    # astropy reads a UTC time of 1960-1971 back with a rubber-second offset (Time(...).datetime is 1 hour off in 1965),
    # which is astropy and not sunpy, so those years are left out.
    if 1960 <= out.get("year", 0) <= 1971:
        out["year"] = 1959
    return out


def gen_exdict(rng):
    ex = rand_ex(rng)
    line = "net_scraper_exdict " + (",".join(f"{k}={v}" for k, v in ex.items()) or "-")
    try:
        tr = get_timerange_from_exdict(ex)
        out = render_dt(tr.start.datetime) + " " + render_dt(tr.end.datetime)
        cls = "exdict-ok" + ("-ms" if "millisecond" in ex else "") + ("-doy" if "day_of_year" in ex else "")
    except Exception as e:
        out = "ERR " + type(e).__name__
        cls = "exdict-" + type(e).__name__
    return line, out, cls


# ---------------------------------------------------------------- range
RANGE_DIRS = ["%Y", "%y", "%m", "%d", "%j", "%H", "%M", "%S", "%b", "%B"]


def gen_range(rng):
    nd = rng.randint(1, 3)
    comps = []
    for _ in range(nd):
        parts = []
        for _ in range(rng.choice([0, 1, 1, 2, 3])):
            parts.append(rng.choice(RANGE_DIRS))
            parts.append(rng.choice(["", "", "_", "-", "."]))
        comps.append("".join(parts) + rng.choice(["", "d", "data"]))
    pat = "https://x/" + "/".join(comps) + "/f_" + rng.choice(["%Y", "%d"]) + ".fits"
    if rng.random() < 0.04:
        pat = "file_%Y%m%d"
    tag = tag_of(extract_timestep("/".join(pat.split("/")[:-1]) + "/")) if "/" in pat else "unbound"
    scale = {"s": 40, "m": 2400, "h": 3600 * 30, "d": 86400 * 40, "mo": 86400 * 400, "y": 86400 * 366 * 6}.get(tag, 86400)
    iso, f = rand_time(rng, leap=0.08)
    t0 = Time(iso)
    if f[5] == 60:
        t1 = t0 if rng.random() < 0.5 else Time((datetime.datetime(*f[:3]) + datetime.timedelta(
            seconds=86400 + rng.randint(0, min(scale, 90000)))).isoformat())
    else:
        base = datetime.datetime(*f)
        t1 = Time((base + datetime.timedelta(seconds=rng.randint(0, scale))).isoformat())
    t1iso = t1.isot.split(".")[0] if t1.isot[17:19] != "60" else t1.isot[:19]
    g = [int(t1iso[0:4]), int(t1iso[5:7]), int(t1iso[8:10]), int(t1iso[11:13]), int(t1iso[14:16]), int(t1iso[17:19])]
    try:
        out = "OK " + "|".join(Scraper(pat).range(TimeRange(t0, t1)))
        cls = "range-" + tag
    except Exception as e:
        out = "ERR " + type(e).__name__
        cls = "range-" + type(e).__name__
    return f"net_scraper_range {sstr(pat)} {' '.join(map(str, f))} {' '.join(map(str, g))}", out, cls


# ---------------------------------------------------------------- init
FIELDS = ["{{year:4d}}", "{{year:2d}}", "{{month:2d}}", "{{month_name:l}}", "{{month_name_abbr:l}}", "{{day:2d}}",
          "{{day_of_year:3d}}", "{{hour:2d}}", "{{minute:2d}}", "{{second:2d}}", "{{microsecond:6d}}",
          "{{millisecond:3d}}", "{{week_number:2d}}", "{{}}", "{{Level:1d}}", "{instrument}", "{instrument}"]
BAD = ["{year:4d}", "{}", "{0}", "{", "}", "{instrument:4d}", "{{", "}}", "{x", "{{{instrument}}}", "{ }", "{instrument}}"]
LIT = ["https://x/", "/", "f_", "_", ".fits", "a.b", "ABC", "ftp://h/", "file:///d/"]


def gen_init(rng):
    parts = []
    for _ in range(rng.randint(1, 8)):
        r = rng.random()
        parts.append(rng.choice(FIELDS) if r < 0.55 else rng.choice(LIT) if r < 0.93 else rng.choice(BAD))
    fmt = "".join(parts)
    ins = rng.choice(["swap", "AIA", "x_y"]) if rng.random() < 0.8 else None
    try:
        s = Scraper(fmt, **({"instrument": ins} if ins is not None else {}))
        out = sstr(s.pattern) + " " + sstr(s.datetime_pattern)
        cls = "init-ok"
    except Exception as e:
        out = "ERR " + type(e).__name__
        cls = "init-" + type(e).__name__
    return f"net_scraper_init {sstr(fmt)} {sstr(ins) if ins is not None else 'N'}", out, cls


def gen(rng):
    k = rng.choices(["timestep", "floor", "exdict", "range", "init"], weights=[2, 2, 3, 3, 3])[0]
    return {"timestep": gen_timestep, "floor": gen_floor, "exdict": gen_exdict, "range": gen_range, "init": gen_init}[k](rng)


if __name__ == "__main__":
    run(gen, exe="spdiff_net")
