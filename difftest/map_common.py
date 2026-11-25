"""Shared helpers for the Map difftests: build maps in memory and render floats and lists."""

import math
import warnings

import numpy as np

warnings.simplefilter("ignore")
np.seterr(all="ignore")

from harness import fbits, fstr, sstr  # noqa: E402,F401

BASE = dict(ctype1="HPLN-TAN", ctype2="HPLT-TAN", cunit1="arcsec", cunit2="arcsec", date_obs="2020-01-01T00:00:00")


def mk(shape=(4, 6), **header):
    """A GenericMap built from zeros and a header dict (no sample data, no network)."""
    from sunpy.map import GenericMap

    h = dict(BASE)
    for k, v in header.items():  # a value of None removes the key; keys match case-insensitively
        for old in [o for o in h if o.lower() == k.lower()]:
            del h[old]
        if v is not None:
            h[k] = v
    return GenericMap(np.zeros(shape), h)


def cls(e):
    """The Python exception class name, as the Lean side prints it."""
    return "ERR " + type(e).__name__


def pix_str(pairs):
    """A list of integer pixel pairs as ``x,y;x,y`` (``-`` when empty)."""
    return ";".join(f"{int(a)},{int(b)}" for a, b in pairs) or "-"


def opt(x):
    """An optional float as bits or ``N``."""
    return "N" if x is None else fbits(x)


def optstr(s):
    return "N" if s is None else sstr(s)


def flt(rng, special=True):
    """A float biased toward edge values."""
    k = rng.random()
    if special and k < 0.06:
        return rng.choice([0.0, -0.0, 1.0, -1.0, 0.5, math.pi, 1e-300, 1e300, 1e-5, 3600.0])
    if k < 0.4:
        return float(rng.randint(-20, 20))
    if k < 0.55:
        return rng.randint(-40, 40) / 2.0
    if k < 0.9:
        return rng.uniform(-10, 10)
    return rng.uniform(-1e4, 1e4)


def rcase(rng, s):
    """Random upper and lower case of a key, since MetaDict is case insensitive."""
    return "".join(c.upper() if rng.random() < 0.5 else c.lower() for c in s)
