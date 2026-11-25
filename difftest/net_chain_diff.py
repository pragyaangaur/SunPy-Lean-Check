"""Differential test of `sunpy.net.helio.chaincode.Chaincode`, bit for bit.

Coordinates, `boundingbox`, `matchend` and `sub_boundingbox` on random chaincodes of the digits 0-7 (and the digits 8 and 9,
which raise `IndexError`), with random origins and scales, including infinities and NaNs. A chaincode with a character
that is not a digit leaves the coordinates uninitialised and is not compared (see bugs/net-chaincode-invalid-silent.yaml).

Time per case: about 25 microseconds.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from harness import fbits, fstr, run, sstr
import net_common  # noqa: F401

import numpy as np

from sunpy.net.helio.chaincode import Chaincode


def rf(rng):
    r = rng.random()
    if r < 0.25:
        return float(rng.randint(-5, 5))
    if r < 0.45:
        return rng.choice([0.5, 1.5, 2.629, -2.629, 0.1, 0.3, 1e-3])
    if r < 0.55:
        return rng.choice([1e300, -1e300, 1e-300, 5e-324, 1.0000000000000002])
    if r < 0.58:
        return rng.choice([math.inf, -math.inf, math.nan])
    return rng.uniform(-100, 100)


def gen(rng):
    ox, oy = rf(rng), rf(rng)
    if rng.random() < 0.5:
        xd = yd = 1.0
    else:
        xd, yd = rf(rng), rf(rng)
    n = rng.choice([0, 1, 2, 5, 10, 20, rng.randint(0, 40)])
    digits = "".join(rng.choice("01234567") for _ in range(n))
    if rng.random() < 0.03 and n:
        i = rng.randrange(n)
        digits = digits[:i] + rng.choice("89") + digits[i + 1:]
    base = f"{fbits(ox)} {fbits(oy)} {fbits(xd)} {fbits(yd)} {sstr(digits) if False else (digits or '-')}"
    kind = rng.choice(["coords", "bbox", "matchend", "sub", "sub"])
    try:
        c = Chaincode([ox, oy], digits, xdelta=xd, ydelta=yd)
    except IndexError:
        return f"net_chain_{kind} {base}" + {"matchend": f" {fbits(0.0)} {fbits(0.0)}", "sub": f" x {fbits(0.0)} {fbits(1.0)}"}.get(kind, ""), "ERR IndexError", "indexerror"
    co = c.coordinates
    if kind == "coords":
        return f"net_chain_coords {base}", " ".join(fstr(v) for v in co[0]) + " | " + " ".join(fstr(v) for v in co[1]), "coords"
    if kind == "bbox":
        bb = c.boundingbox()
        return f"net_chain_bbox {base}", " ".join(fstr(v) for v in (bb[0, 0], bb[0, 1], bb[1, 0], bb[1, 1])), "bbox"
    if kind == "matchend":
        if rng.random() < 0.5:
            ex, ey = co[0, -1], co[1, -1]
            if rng.random() < 0.3:
                ey += 1.0
        else:
            ex, ey = rf(rng), rf(rng)
        r = bool(c.matchend([ex, ey]))
        return f"net_chain_matchend {base} {fbits(ex)} {fbits(ey)}", "T" if r else "F", f"matchend-{r}"
    mode = rng.choice("xy")
    pts = co[0] if mode == "x" else co[1]
    e0 = float(rng.choice(pts)) if rng.random() < 0.6 and not np.isnan(pts).all() else rf(rng)
    e1 = e0 + rng.choice([0.0, 1.0, 3.0, 10.0]) if rng.random() < 0.7 else rf(rng)
    try:
        r = c.sub_boundingbox(xedge=[e0, e1]) if mode == "x" else c.sub_boundingbox(yedge=[e0, e1])
    except Exception as e:  # not expected
        return f"net_chain_sub {base} {mode} {fbits(e0)} {fbits(e1)}", "ERR " + type(e).__name__, "sub-err"
    if r[0] is np.ma.masked:
        out, cls = "masked", "sub-masked"
    else:
        out, cls = fstr(r[0]) + " " + fstr(r[1]), "sub-value"
    return f"net_chain_sub {base} {mode} {fbits(e0)} {fbits(e1)}", out, cls


if __name__ == "__main__":
    run(gen, exe="spdiff_net")
