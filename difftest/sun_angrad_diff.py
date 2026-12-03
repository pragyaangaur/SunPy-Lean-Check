"""sun_angrad: ``sunpy.coordinates.sun._angular_radius`` (coordinates/sun.py:60-65), the real function.

Lengths in m, km, AU and Rsun (the first radius and distance in any units). Ratios above 1 give nan, as arcsin does.
Time per case in sunpy: about 0.1 ms.
"""
from sun_common import *  # noqa: F401,F403
from sunpy.coordinates import sun

UNITS = [("0", u.m, 1.0), ("1", u.km, 1e3), ("2", u.AU, 149597870700.0), ("3", u.Rsun, 695700000.0)]
RSUN = 695700000.0
AU = 149597870700.0


def gen(rng):
    ri, ru, rs = rng.choice(UNITS)
    di, du, ds = rng.choice(UNITS)
    r = RSUN / rs * rng.uniform(0.9, 1.1)
    d = AU / ds * rng.uniform(0.0098, 1.02) if rng.random() < 0.05 else AU / ds * rng.uniform(0.98, 1.02)
    k = rng.random()
    if k < 0.05:
        d = r * rs / ds * rng.choice([1.0, 1.0000000000000002, 0.9999999999999999, 2.0])  # ratio at 1
    elif k < 0.08:
        r = rng.choice([0.0, -r, math.inf, math.nan])
    elif k < 0.10:
        d = rng.choice([0.0, -d, math.inf, math.nan])
    line = f"sun_angrad {fbits(r)} {ri} {fbits(d)} {di}"
    ang = sun._angular_radius(r * ru, d * du).value
    out = fstr(ang)
    cls = "nan" if out == "nan" else ("big" if ang > 1e5 else "ok")
    return line, out, cls


if __name__ == "__main__":
    run(gen, exe="spdiff_sun")
