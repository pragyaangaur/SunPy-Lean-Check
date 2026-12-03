"""Shared helpers for the Sun area difftests (``spdiff_sun``)."""
import math
import os
import sys
import warnings

warnings.simplefilter("ignore")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np  # noqa: E402
import astropy.units as u  # noqa: E402

from harness import fbits, fstr, sstr, run  # noqa: E402,F401

SPECIAL = [0.0, -0.0, math.inf, -math.inf, math.nan]


def pick_float(rng, lo, hi, special_p=0.03, edges=()):
    """A uniform float in [lo, hi], sometimes one of ``edges`` or a special value (0, inf, nan)."""
    r = rng.random()
    if r < special_p:
        return rng.choice(SPECIAL)
    if r < 2 * special_p and edges:
        return rng.choice(edges)
    return rng.uniform(lo, hi)


def val(x):
    """A float result of sunpy as the expected string: bits, or ``nan``."""
    return fstr(float(x))
