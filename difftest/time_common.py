"""Shared helpers of the Time area difftests: string generators and the expected values from real sunpy."""
import datetime
import os
import sys
import warnings

warnings.simplefilter("ignore")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import astropy.time.core as _atc  # noqa: E402
import sunpy.time.time as _st  # noqa: E402
from harness import fbits, fstr, sstr  # noqa: E402,F401

FORMATS = list(_st.TIME_FORMAT_LIST)
LEAP_DAYS = [(1972, 6, 30), (1972, 12, 31), (1973, 12, 31), (1974, 12, 31), (1975, 12, 31), (1976, 12, 31),
             (1977, 12, 31), (1978, 12, 31), (1979, 12, 31), (1981, 6, 30), (1982, 6, 30), (1983, 6, 30),
             (1985, 6, 30), (1987, 12, 31), (1989, 12, 31), (1990, 12, 31), (1992, 6, 30), (1993, 6, 30),
             (1994, 6, 30), (1995, 12, 31), (1997, 6, 30), (1998, 12, 31), (2005, 12, 31), (2008, 12, 31),
             (2012, 6, 30), (2015, 6, 30), (2016, 12, 31)]
MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

# ---- instrumentation of real sunpy: did it take the astropy fallback, and what did strptime and the regex return?
STATE = {"fallback": False, "secs": [], "adds": []}
_orig_dispatch = _st.convert_time.dispatch


def _dispatch(cls):
    if cls is object:
        STATE["fallback"] = True
    return _orig_dispatch(cls)


_st.convert_time.dispatch = _dispatch
_orig_regex = _st._regex_parse_time


def _regex_spy(inp, fmt):
    r = _orig_regex(inp, fmt)
    STATE["adds"].append(r[1])
    return r


_st._regex_parse_time = _regex_spy
_orig_strp = _atc._strptime._strptime


class _StrpProxy:
    """`astropy.time.core._strptime` is the stdlib module, so wrap only the one function in the namespace of core."""

    def __getattr__(self, name):
        return getattr(__import__("_strptime"), name)

    @staticmethod
    def _strptime(s, f):
        r = _orig_strp(s, f)
        STATE["secs"].append((r[0][:6], r[1]))
        return r


_atc._strptime = _StrpProxy()


def reset():
    STATE["fallback"] = False
    STATE["secs"] = []
    STATE["adds"] = []


def py_parse(s):
    """`parse_time(s)` as `OK scale isot`, `FALLBACK`, `UNMODELLED` or `ERR <class>`."""
    from sunpy.time import parse_time

    reset()
    try:
        t = parse_time(s)
    except Exception as e:  # noqa: BLE001
        if STATE["fallback"]:
            return "FALLBACK"
        return f"ERR {type(e).__name__}"
    if STATE["fallback"]:
        return "FALLBACK"
    tai = t.scale == "tai"
    for (y, mo, d, h, mi, sec), _ in STATE["secs"]:
        if sec >= 60 and not (not tai and not STATE["adds"][-1] and (h, mi, sec) == (23, 59, 60)
                              and (y, mo, d) in LEAP_DAYS):
            return "UNMODELLED"
    if not tai and STATE["secs"]:
        y0 = STATE["secs"][-1][0][0]
        if y0 < 1972 and (STATE["adds"][-1] or y0 >= 1960):
            return "UNMODELLED"
    t.precision = 6
    return f"OK {t.scale} {t.isot}"


def py_regex(i, s):
    try:
        inp, add = _orig_regex(s, FORMATS[i])
    except ValueError:
        return "ERR ValueError"
    except AttributeError:
        return "ERR AttributeError"
    if inp is None:
        return "NONE"
    return f"OK {sstr(inp)} {int(add)}"


# ---- generators

def pick_year(rng):
    r = rng.random()
    if r < 0.55:
        return rng.randint(1972, 2030)
    if r < 0.8:
        return rng.randint(1000, 9999)
    if r < 0.9:
        return rng.randint(1900, 1971)
    return rng.randint(1, 999)


def fields(rng):
    """Random fields, biased to edges."""
    if rng.random() < 0.25:
        y, mo, d = rng.choice(LEAP_DAYS)
        if rng.random() < 0.3:  # the day after a leap day, or the day itself
            pass
    else:
        y = pick_year(rng)
        mo = rng.randint(1, 12)
        dim = [31, 29 if (y % 4 == 0 and (y % 100 != 0 or y % 400 == 0)) else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][mo - 1]
        d = rng.choice([rng.randint(1, dim), dim, 1, rng.randint(1, 31)])
    r = rng.random()
    if r < 0.12:
        h, mi, sec, ndig = 24, 0, 0, 0
    elif r < 0.2:
        h, mi, sec = 23, 59, 60 if rng.random() < 0.5 else 59
        ndig = 0
    else:
        h, mi, sec = rng.randint(0, 23), rng.randint(0, 59), rng.randint(0, 59)
        ndig = 0
    # fractional digits: mostly 1-6 digits, sometimes trailing zeros, sometimes more than 6
    kind = rng.random()
    if kind < 0.35:
        frac = "".join(rng.choice("0123456789") for _ in range(rng.randint(1, 6)))
    elif kind < 0.5:
        frac = "".join(rng.choice("0123456789") for _ in range(6)) + "0" * rng.randint(1, 4)
    elif kind < 0.6:
        frac = "".join(rng.choice("0123456789") for _ in range(6)) + "0" + "".join(rng.choice("0123456789") for _ in range(rng.randint(1, 3)))
    elif kind < 0.7:
        frac = "".join(rng.choice("0123456789") for _ in range(rng.randint(7, 9)))
    elif kind < 0.78:
        frac = "0" * rng.randint(1, 9)
    else:
        frac = "".join(rng.choice("0123456789") for _ in range(6))
    if h == 24 and rng.random() < 0.2:
        sec = rng.choice([0, 0, 1, 30])
        mi = rng.choice([0, 0, 0, 1, 59])
    if h == 24 and rng.random() < 0.8 and sec == 0 and mi == 0:
        frac = "0" * rng.randint(1, 6)
    return y, mo, d, h, mi, sec, frac


def num(rng, v, w):
    """A number rendered with width w, occasionally unpadded."""
    if w == 2 and v < 10 and rng.random() < 0.15:
        return str(v)
    return f"{v:0{w}d}"


def render(rng, fmt, f):
    y, mo, d, h, mi, sec, frac = f
    out = []
    i = 0
    while i < len(fmt):
        c = fmt[i]
        if c == "%":
            k = fmt[i + 1]
            i += 2
            if k == "Y":
                out.append(f"{y:04d}")
            elif k == "m":
                out.append(num(rng, mo, 2))
            elif k == "d":
                out.append(num(rng, d, 2))
            elif k == "H":
                out.append(num(rng, h, 2))
            elif k == "M":
                out.append(num(rng, mi, 2))
            elif k == "S":
                out.append(num(rng, sec, 2))
            elif k == "f":
                out.append(frac)
            elif k == "j":
                doy = (datetime.date(y if 1 <= y <= 9999 else 2000, mo, min(d, 28)) - datetime.date(y if 1 <= y <= 9999 else 2000, 1, 1)).days + 1
                if rng.random() < 0.15:
                    doy = rng.choice([366, 365, 0, 1])
                out.append(f"{doy:03d}")
            elif k == "b":
                nm = MONTHS[mo - 1]
                out.append(rng.choice([nm, nm.lower(), nm.upper()]))
        else:
            out.append(c)
            i += 1
    return "".join(out)


NOISE = "0123456789 :-/T.Z\n_ZUTCAIx"


def mutate(rng, s):
    r = rng.random()
    if not s:
        return s
    p = rng.randrange(len(s))
    if r < 0.2:
        return s[:p] + s[p + 1:]
    if r < 0.4:
        return s[:p] + rng.choice(NOISE) + s[p:]
    if r < 0.55:
        return s[:p] + rng.choice(NOISE) + s[p + 1:]
    if r < 0.65:
        return s + "\n"
    if r < 0.72:
        return s + rng.choice("0123456789")
    if r < 0.78:
        return s[:-1]
    if r < 0.85:
        return s.replace("-", "/", 1) if "-" in s else s.replace("/", "-", 1)
    if r < 0.9:
        return s.replace("T", " ", 1) if "T" in s else s.replace(" ", "T", 1)
    if r < 0.95:
        return " " + s
    return s + " "


def gen_string(rng, fmt=None):
    if fmt is None:
        fmt = rng.choice(FORMATS)
    f = fields(rng)
    s = render(rng, fmt, f)
    if rng.random() < 0.25:
        s = mutate(rng, s)
        if rng.random() < 0.2:
            s = mutate(rng, s)
    return s
