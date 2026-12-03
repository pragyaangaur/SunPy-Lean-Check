"""sun_crnum and sun_crtime: ``carrington_rotation_number`` and ``carrington_rotation_time``
(coordinates/sun.py:109-185), the real functions.

* sun_crnum: ``L0`` is replaced by a stand-in returning the given Longitude (the ephemeris and the Sun-Earth
  geometry are Frames-area work). The Time arithmetic, the TimeDelta division, ``divmod``, ``np.around`` and
  the wrap adjustment are tested exactly, with time given as the two doubles (TT scale) of the Time.
* sun_crtime: ``carrington_rotation_number`` is replaced by a smooth stand-in function of the Time
  (``Stub.eval`` in Model.lean, with random parameters), and ``Time`` is replaced by a recorder so that the
  TT estimate before the ``.utc`` conversion (jd1 and jd2) is compared. The validation (integral rotation
  numbers with a longitude, longitude in (0, 360]) and the two refinements are tested exactly, with astropy's
  ``Time + Quantity`` arithmetic mirrored by ``day_frac``.
Time per case in sunpy: about 0.5 ms.
"""
import random as _random

from sun_common import *  # noqa: F401,F403
from astropy.coordinates import Longitude
from astropy.time import Time
from sunpy.coordinates import sun

REAL_NUMBER = sun.carrington_rotation_number

P = 27.275261151446653


def gen_num(rng):
    k = rng.random()
    if k < 0.85:
        jd = rng.uniform(2398167.4 - 20 * P, 2398167.4 + 12000 * P)
    elif k < 0.95:
        jd = rng.uniform(2300000.0, 2700000.0)
    else:
        jd = rng.choice([2398167.4, 2398167.5, 2451545.0, 2398167.4 + P, 2398167.4 - P, 0.0, 1e7, -1e7])
    j1 = float(int(jd))
    t = Time(j1, jd - j1, format="jd", scale="tt")
    # the fractional part of the estimate, to put the stand-in L0 near, or far from, the fractional rotation
    est = ((t.jd1 - 2398167.4) + t.jd2) / P + 1
    frac = est - math.floor(est)
    k = rng.random()
    if k < 0.45:
        l0 = 360.0 * (1 - frac) + rng.uniform(-3.0, 3.0)
    elif k < 0.7:
        l0 = 360.0 * (1 - frac) + rng.uniform(-300.0, 300.0)
    elif k < 0.8:
        l0 = rng.choice([0.0, 360.0, 359.99999999999994, 1e-300, 180.0, 1e-14, -1e-14, 360.0 * (1 - frac) + 180.0])
    else:
        l0 = rng.uniform(-720, 720)
    l0 = float(Longitude(l0 * u.deg).value)
    sun.L0 = lambda time, **kw: Longitude(l0 * u.deg)
    n = sun.carrington_rotation_number(t)
    d1, d2 = float(t.jd1), float(t.jd2)
    out = fstr(n)
    wrap = "wrap" if abs(est - n) > 0.5 else "nowrap"
    return f"sun_crnum {fbits(d1)} {fbits(d2)} {fbits(l0)}", out, "crnum-" + wrap


class Rec:
    """Stands in for ``Time`` in ``carrington_rotation_time`` and records the TT estimate."""
    last = None

    def __init__(self, est, **kw):
        Rec.last = est

    @property
    def utc(self):
        return self

    format = None


def gen_time(rng):
    p = P * (1 + rng.uniform(-2e-3, 2e-3))
    off = rng.uniform(-0.02, 0.02)
    amp = rng.uniform(0.0, 0.05)
    w = rng.uniform(0.0, 0.05)

    def stub(t):
        v = (float(t.jd1) - 2398167.0) + float(t.jd2)
        return (v / p + off) + amp * math.sin(w * v)

    k = rng.random()
    if k < 0.45:  # integer rotation with longitude
        crot = float(rng.randint(-100, 3000)) if rng.random() < 0.9 else rng.choice([0.0, 1.0, 1e9, -1e6, 2e15])
        lon = rng.uniform(0.0, 360.0) if rng.random() < 0.8 else rng.choice([360.0, 1e-300, 0.0, -0.0, -5.0, 360.0000000000001, 361.0, math.nan, 180.0, 90.0])
    elif k < 0.9:
        crot = rng.uniform(-100, 3000) if rng.random() < 0.9 else rng.choice([0.0, 1.0, 0.5, 2000.25, 1e-300, 1e6, math.nan, math.inf, -math.inf])
        lon = None
    else:  # fractional crot with a longitude: ValueError
        crot = rng.choice([2000.5, 2000.0000000001, 1999.9999999999, math.nan, math.inf, -0.5, 1e-300, 2000.0])
        lon = rng.uniform(0.0, 360.0)
    sun.carrington_rotation_number = stub
    sun.Time = Rec
    try:
        Rec.last = None
        sun.carrington_rotation_time(crot, None if lon is None else lon * u.deg)
        est = Rec.last
        out = f"{fstr(est.jd1)} {fstr(est.jd2)}"
        cls = "crtime-ok-lon" if lon is not None else "crtime-ok"
    except ValueError:
        out = "ERR ValueError"
        cls = "crtime-ERR"
    finally:
        import astropy.time as at
        sun.Time = at.Time
        sun.carrington_rotation_number = REAL_NUMBER
    lonw = "N" if lon is None else fbits(lon)
    return f"sun_crtime {fbits(crot)} {lonw} {fbits(p)} {fbits(off)} {fbits(amp)} {fbits(w)}", out, cls


def gen(rng):
    return gen_num(rng) if rng.random() < 0.5 else gen_time(rng)


if __name__ == "__main__":
    run(gen, exe="spdiff_sun")
