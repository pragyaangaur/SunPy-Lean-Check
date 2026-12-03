"""sun_meanobl and sun_trueobl: ``mean_obliquity_of_ecliptic`` and ``true_obliquity_of_ecliptic``
(coordinates/sun.py:285-298, 336-352), the real functions.

erfa's ``obl06`` is a polynomial and is reproduced exactly in the model. ``nut06a`` is a long series and
is replaced here by a stand-in that returns the given nutation in obliquity (an input of the test), so the
addition and the radian to arcsec conversion are tested exactly. The time is given as the two doubles that
``get_jd12(time, 'tt')`` returns, from Times built in the TT scale around J2000 and out to the year 3000 and -4000.
Time per case in sunpy: about 0.3 ms.
"""
import types

from sun_common import *  # noqa: F401,F403
import erfa
from astropy.time import Time
from astropy.coordinates.builtin_frames.utils import get_jd12
from sunpy.coordinates import sun

NUTVAL = [0.0]
FAKE = types.SimpleNamespace(obl06=erfa.obl06, nut06a=lambda a, b: (0.0, NUTVAL[0]))
REAL = sun.erfa


def gen(rng):
    k = rng.random()
    if k < 0.6:
        jd = rng.uniform(2451545.0 - 36525 * 3, 2451545.0 + 36525 * 3)
    elif k < 0.9:
        jd = rng.uniform(2451545.0 - 36525 * 60, 2451545.0 + 36525 * 60)
    else:
        jd = rng.choice([2451545.0, 2451545.5, 2451544.5, 0.0, 2400000.5, 2.5e6, -1e6]) + rng.choice([0.0, 1e-9, 0.5])
    j1 = float(int(jd))
    j2 = jd - j1
    t = Time(j1, j2, format="jd", scale="tt")
    d1, d2 = get_jd12(t, "tt")
    d1, d2 = float(d1), float(d2)
    if rng.random() < 0.5:
        out = fstr(sun.mean_obliquity_of_ecliptic(t).value)
        return f"sun_meanobl {fbits(d1)} {fbits(d2)}", out, "mean"
    nut = rng.uniform(-1.2e-4, 1.2e-4) if rng.random() < 0.9 else rng.choice([0.0, 1.0, -1.0, 1e-300])
    NUTVAL[0] = nut
    sun.erfa = FAKE
    try:
        out = fstr(sun.true_obliquity_of_ecliptic(t).value)
    finally:
        sun.erfa = REAL
    return f"sun_trueobl {fbits(d1)} {fbits(d2)} {fbits(nut)}", out, "true"


if __name__ == "__main__":
    run(gen, exe="spdiff_sun")
