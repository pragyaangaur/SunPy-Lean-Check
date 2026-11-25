"""Bresenham, intersected pixels and the loop of pixelate_coord_path against real sunpy.

`_bresenham` and `_intersected_pixels` are called directly. `pixelate_coord_path` is the real function,
run on a stub map whose `wcs.world_to_pixel` returns the generated pixel arrays and whose
`pixel_to_world` returns its arguments, so the segment loop and the `this_pix[1:]` rule are tested.
Time per case is about 0.05 ms, so the full 50,000 cases per seed are used.
"""

import types

import numpy as np

from harness import fbits, run
from map_common import cls, pix_str
from sunpy.map.maputils import _bresenham, _intersected_pixels, pixelate_coord_path


def coord(rng, lim):
    k = rng.random()
    if k < 0.25:
        return float(rng.randint(-lim, lim))
    if k < 0.5:
        return rng.randint(-2 * lim, 2 * lim) / 2.0
    if k < 0.55:
        return rng.choice([0.49999999999999994, 0.5000000000000001, -0.5, 1.5, 2.5, -2.5, 0.0, -0.0])
    return rng.uniform(-lim, lim)


def seg(rng, lim):
    x1, y1 = coord(rng, lim), coord(rng, lim)
    k = rng.random()
    if k < 0.1:
        return x1, y1, x1, y1
    if k < 0.2:
        return x1, y1, x1, coord(rng, lim)
    if k < 0.3:
        return x1, y1, coord(rng, lim), y1
    if k < 0.35:
        d = rng.choice([1.0, 2.0, 3.0])
        return x1, y1, x1 + d * rng.choice([-1, 1]), y1 + d * rng.choice([-1, 1])
    return x1, y1, coord(rng, lim), coord(rng, lim)


def gen_bres(rng):
    x1, y1, x2, y2 = [rng.randint(-30, 30) for _ in range(4)]
    if rng.random() < 0.1:
        x2, y2 = x1, y1
    if rng.random() < 0.1:
        y2 = y1
    if rng.random() < 0.1:
        x2 = x1
    kind = "f" if rng.random() < 0.05 else "i"
    args = (float(x1), y1, x2, y2) if kind == "f" else (x1, y1, x2, y2)
    try:
        want = pix_str(_bresenham(x1=args[0], y1=args[1], x2=args[2], y2=args[3]))
        cl = "pixels"
    except Exception as e:
        want, cl = cls(e), "error"
    return f"map_bresenham {x1} {y1} {x2} {y2} {kind}", want, "bresenham:" + cl


def gen_inter(rng):
    x1, y1, x2, y2 = seg(rng, 12)
    r = _intersected_pixels(x1=np.float64(x1), y1=np.float64(y1), x2=np.float64(x2), y2=np.float64(y2))
    cl = "degenerate-empty" if len(r) == 0 else ("one" if len(r) == 1 else "many")
    return f"map_intersected {fbits(x1)} {fbits(y1)} {fbits(x2)} {fbits(y2)}", pix_str(r), "intersected:" + cl


class _Wcs:
    def __init__(self, px, py):
        self.px, self.py = px, py

    def world_to_pixel(self, _):
        return self.px, self.py

    def pixel_to_world(self, a, b):
        return list(zip(a, b))


def gen_path(rng):
    n = rng.choice([0, 1, 2, 2, 3, 3, 4, 5, 8])
    bres = rng.random() < 0.4
    pts = [(coord(rng, 8), coord(rng, 8))]
    for _ in range(n - 1):
        k = rng.random()
        if k < 0.2:
            pts.append(pts[-1])  # repeated point
        else:
            pts.append((coord(rng, 8), coord(rng, 8)))
    if n == 0:
        pts = []
    px, py = np.array([p[0] for p in pts], dtype=float), np.array([p[1] for p in pts], dtype=float)
    smap = types.SimpleNamespace(wcs=_Wcs(px, py))
    cp = types.SimpleNamespace(shape=(n,))
    try:
        out = pixelate_coord_path(smap, cp, bresenham=bres)
        want = pix_str(out)
        cl = "empty" if not out else "pixels"
    except Exception as e:
        want, cl = cls(e), "error"
    flat = " ".join(f"{fbits(a)} {fbits(b)}" for a, b in pts)
    return f"map_pixelate {int(bres)} {flat}".rstrip(), want, f"pixelate:{'bres' if bres else 'exact'}:{cl}"


def gen(rng):
    k = rng.random()
    if k < 0.3:
        return gen_bres(rng)
    if k < 0.65:
        return gen_inter(rng)
    return gen_path(rng)


run(gen, exe="spdiff_map")
