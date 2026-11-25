"""Map metadata properties against real sunpy: unit validation, scale, rotation_matrix, reference_pixel.

Each case builds a `GenericMap` from a zero array and a header dict (key case randomised, since
`MetaDict` is case insensitive) and reads the property. Mixed angular `CUNIT`s are included on purpose:
astropy then converts a `Quantity` ratio to a number, which the Lean model reproduces. About 0.2 ms per
case, so the full 50,000 per seed are used.
"""

import math

from harness import fbits, fstr, run, sstr
from map_common import cls, flt, mk, opt, optstr, rcase

ANG = ["arcsec", "arcsecond", "arcmin", "arcminute", "deg", "degree", "rad", "radian", "mas"]
ALLU = ANG + ["pix", "pixel", "", "m", "km", "s", "as", "AS", "bogus", "degrees"]


def ucase(rng, s):
    return rcase(rng, s) if rng.random() < 0.5 else s


def units(rng):
    a = rng.choice(ANG)
    b = a if rng.random() < 0.55 else rng.choice(ANG)
    return ucase(rng, a), ucase(rng, b)


def big(rng):
    k = rng.random()
    if k < 0.04:
        return rng.choice([1e200, -1e200, 1e154, 1e160, float("inf"), float("nan"), 0.0, 5e-324])
    return flt(rng)


def gen_validate(rng):
    def one():
        k = rng.random()
        return None if k < 0.2 else ucase(rng, rng.choice(ALLU))

    c1, c2 = one(), one()
    kw = {rcase(rng, "cunit1"): c1, rcase(rng, "cunit2"): c2}
    try:
        mk(**kw)
        want, c = "OK", "ok"
    except Exception as e:
        want, c = cls(e), "error"
    return f"map_validate {optstr(c1)} {optstr(c2)}", want, "validate:" + c


def header_args(rng):
    """Return (kwargs for the map, the 13 Lean tokens)."""
    mode = rng.choice(["pc", "cd", "crota", "crota", "none", "mix"])
    v = {}
    p = lambda q: rng.random() < q
    if mode in ("pc", "mix"):
        for k in ("pc1_1", "pc1_2", "pc2_1", "pc2_2"):
            if p(0.6):
                v[k] = big(rng)
    if mode in ("cd", "mix"):
        for k in ("cd1_1", "cd1_2", "cd2_1", "cd2_2"):
            if p(0.8):
                v[k] = big(rng)
    if mode in ("crota", "mix", "pc", "cd") and p(0.8):
        v["crota2"] = rng.choice([0.0, 90.0, -90.0, 180.0, 30.0, 360.0, float("inf")]) if p(0.3) else flt(rng) * 10
    for k in ("cdelt1", "cdelt2"):
        if p(0.5 if mode != "cd" else 0.25):
            v[k] = big(rng)
    u1, u2 = units(rng)
    kw = {rcase(rng, k): x for k, x in v.items()}
    kw[rcase(rng, "cunit1")] = u1
    kw[rcase(rng, "cunit2")] = u2
    toks = [opt(v.get(k)) for k in ("pc1_1", "pc1_2", "pc2_1", "pc2_2", "cd1_1", "cd1_2", "cd2_1", "cd2_2",
                                     "cdelt1", "cdelt2", "crota2")] + [sstr(u1), sstr(u2)]
    return kw, toks


def gen_scale(rng):
    kw, toks = header_args(rng)
    try:
        s = mk(**kw).scale
        want = f"{fstr(s[0].value)},{s[0].unit} ,{fstr(s[1].value)},{s[1].unit} ".replace(" ,", ",").rstrip()
        want = f"{fstr(s[0].value)},{s[0].unit},{fstr(s[1].value)},{s[1].unit}"
        c = "ok"
    except Exception as e:
        want, c = cls(e), "error:" + type(e).__name__
    return "map_scale " + " ".join(toks), want, "scale:" + c


def gen_rot(rng):
    kw, toks = header_args(rng)
    keys = {k.lower() for k in kw}
    branch = "pc" if keys & {"pc1_1", "pc1_2", "pc2_1", "pc2_2"} else ("cd" if keys & {"cd1_1", "cd1_2", "cd2_1", "cd2_2"} else "crota")
    mixed = kw and len({kw[k] for k in kw if k.lower() in ("cunit1", "cunit2")} ) > 1
    try:
        r = mk(**kw).rotation_matrix
        want = ",".join(fstr(x) for x in r.flatten().tolist())
        c = "ok"
    except Exception as e:
        want, c = cls(e), "error:" + type(e).__name__
    return "map_rotation " + " ".join(toks), want, f"rotation:{branch}:{c}"


def gen_ref(rng):
    ny, nx = rng.randint(0, 6), rng.randint(0, 6)
    v = {}
    for k in ("crpix1", "crpix2", "naxis1", "naxis2"):
        if rng.random() < 0.5:
            v[k] = flt(rng) if k.startswith("crpix") else float(rng.randint(0, 9))
    kw = {rcase(rng, k): x for k, x in v.items()}
    m = mk(shape=(ny, nx), **kw)
    r = m.reference_pixel
    want = f"{fstr(r.x.value)},{fstr(r.y.value)}"
    toks = " ".join(opt(v.get(k)) for k in ("crpix1", "crpix2", "naxis1", "naxis2"))
    return f"map_refpixel {toks} {ny} {nx}", want, f"refpixel:{'naxis' if 'naxis1' in v or 'naxis2' in v else 'shape'}"


def gen(rng):
    k = rng.random()
    if k < 0.1:
        return gen_validate(rng)
    if k < 0.4:
        return gen_scale(rng)
    if k < 0.85:
        return gen_rot(rng)
    return gen_ref(rng)


run(gen, exe="spdiff_map")
