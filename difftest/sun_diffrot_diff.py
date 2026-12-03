"""sun_diffrot: ``sunpy.sun.models.differential_rotation`` (sun/models.py:98-204), the real function.

The model takes astropy's unit conversion factors as a table (`rotScale` in Model.lean); everything else,
the sine powers, the polynomial, the synodic correction and the Longitude wrap, is mirrored. Includes invalid
model names (ValueError), frame_time values other than 'sidereal' and 'synodic' (silently sidereal in the code),
latitudes outside +-90, and nan and inf.
Time per case in sunpy: about 0.25 ms.
"""
from sun_common import *  # noqa: F401,F403
from sunpy.sun import models

DUR = [("0", u.s), ("1", u.min), ("2", u.h), ("3", u.day)]
LAT = [("0", u.deg), ("1", u.rad), ("2", u.arcsec)]
MODELS = ["howard", "snodgrass", "allen", "rigid"]
BAD_MODELS = ["Howard", "", "rigid ", "diff", "snodgrass1983"]
FRAMES = ["sidereal", "synodic", "synodic", "synodic", "Synodic", "foo", "", "sidereal "]


def gen(rng):
    model = rng.choice(MODELS) if rng.random() < 0.9 else rng.choice(BAD_MODELS)
    frame = rng.choice(FRAMES)
    di, du = rng.choice(DUR)
    li, lu = rng.choice(LAT)
    dur = pick_float(rng, -1e6, 1e6, edges=(1e-300, 1e300, 360.0))
    if rng.random() < 0.3:
        dur = rng.uniform(-100, 100)
    lat_deg = pick_float(rng, -90, 90, edges=(90.0, -90.0, 100.0, 1e-9))
    if rng.random() < 0.1:
        lat_deg = rng.uniform(-200, 200)
    lat = lat_deg if li == "0" else (lat_deg * 0.017453292519943295 if li == "1" else lat_deg * 3600.0)
    line = f"sun_diffrot {fbits(dur)} {di} {fbits(lat)} {li} {sstr(model)} {sstr(frame)}"
    try:
        r = models.differential_rotation(dur * du, lat * lu, model=model, frame_time=frame)
        out = fstr(r.value)
        cls = ("ok-" + ("synodic" if frame == "synodic" else "sidereal-like"))
    except ValueError:
        out = "ERR ValueError"
        cls = "ERR-model"
    return line, out, cls


if __name__ == "__main__":
    run(gen, exe="spdiff_sun")
