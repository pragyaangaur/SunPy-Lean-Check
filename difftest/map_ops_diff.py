"""Index and metadata arithmetic of GenericMap.superpixel, resample and submap against real sunpy.

The real methods run on small zero arrays with random headers (including headers with only some of the
PCi_j, CDi_j or CDELTi keys, which is where the arithmetic is delicate). The result is the new data
shape and the metadata keys the methods update. About 0.3 ms per case, so the full 50,000 cases per seed
are used. `superpixel` is tested with non-negative integer-valued dimensions and offsets not beyond the
array (and a few NaN, infinite, zero and negative ones), `resample` with positive dimensions, whose data
part is the real SciPy call.
"""

import astropy.units as u
import numpy as np

from harness import fbits, fstr, run
from map_common import cls, flt, mk, opt, rcase

KEYS = ["pc1_1", "pc1_2", "pc2_1", "pc2_2", "cd1_1", "cd1_2", "cd2_1", "cd2_2", "cdelt1", "cdelt2", "crpix1",
        "crpix2", "naxis1", "naxis2"]
OUT = ["cdelt1", "cdelt2", "cd1_1", "cd1_2", "cd2_1", "cd2_2", "pc1_1", "pc1_2", "pc2_1", "pc2_2", "crpix1", "crpix2",
       "naxis1", "naxis2"]


def sc(rng):
    k = rng.random()
    if k < 0.3:
        return float(rng.choice([1, 2, 3, 0.5, -1, -2, 1.5]))
    if k < 0.9:
        return rng.uniform(0.05, 9) * rng.choice([1, 1, 1, -1])
    return flt(rng)


def header(rng, naxis_ok=True):
    mode = rng.choice(["full", "full", "pc_partial", "pc_partial", "pc_off", "cd", "cd", "cdelt", "bare", "pc_nocdelt"])
    v = {}
    pc = ["pc1_1", "pc1_2", "pc2_1", "pc2_2"]
    if mode in ("full", "pc_nocdelt"):
        for k in pc:
            v[k] = sc(rng)
    elif mode == "pc_partial":
        for k in rng.sample(pc, rng.randint(1, 3)):
            v[k] = sc(rng)
    elif mode == "pc_off":
        v["pc1_2"], v["pc2_1"] = sc(rng), sc(rng)
        if rng.random() < 0.3:
            del v[rng.choice(["pc1_2", "pc2_1"])]
    elif mode == "cd":
        for k in ["cd1_1", "cd1_2", "cd2_1", "cd2_2"]:
            if rng.random() < 0.85:
                v[k] = sc(rng)
    if mode in ("full", "pc_partial", "pc_off", "cdelt", "cd") and mode != "pc_nocdelt":
        for k in ("cdelt1", "cdelt2"):
            if rng.random() < (0.85 if mode != "cd" else 0.15):
                v[k] = sc(rng)
    if rng.random() < 0.7:
        v["crpix1"], v["crpix2"] = flt(rng), flt(rng)
    if naxis_ok and rng.random() < 0.3:
        v["naxis1"], v["naxis2"] = float(rng.randint(1, 9)), float(rng.randint(1, 9))
    return v


def toks(v):
    return " ".join(opt(v.get(k)) for k in KEYS)


def out_str(sm):
    m = sm.meta
    return f"{sm.data.shape[0]},{sm.data.shape[1]};" + ",".join(
        "N" if k not in m else fstr(float(m[k])) for k in OUT)


def build(rng, shape, v):
    return mk(shape=shape, **{rcase(rng, k): x for k, x in v.items()})


def gen_super(rng):
    ny, nx = rng.randint(1, 9), rng.randint(1, 9)
    v = header(rng)

    def dim():
        k = rng.random()
        if k < 0.7:
            return float(rng.randint(1, 4))
        if k < 0.9:
            return rng.uniform(0.2, 4.9)
        return rng.choice([0.0, 1e-9, float("nan"), float("inf"), -1.0 * rng.randint(0, 3)]) if k > 0.97 else float(rng.randint(1, 6))

    dx, dy = dim(), dim()
    if min(dx, dy) < 0:  # negative dimensions are outside the modelled range (reshape errors)
        dx, dy = abs(dx), abs(dy)

    def off(n):
        k = rng.random()
        if k < 0.6:
            return 0.0
        if k < 0.9:
            return float(rng.randint(0, n))
        if k < 0.97:
            return rng.uniform(0, n)
        return rng.choice([-1.0, float("nan"), -0.5])

    ox, oy = off(nx), off(ny)
    m = build(rng, (ny, nx), v)
    try:
        sm = m.superpixel(u.Quantity([dx, dy], u.pix), offset=u.Quantity([ox, oy], u.pix))
        want, c = out_str(sm), "ok:" + ("pc-scaled" if "pc1_1" in v else "plain")
    except Exception as e:
        want, c = cls(e), "error:" + type(e).__name__
    return f"map_superpixel {ny} {nx} {toks(v)} {fbits(dx)} {fbits(dy)} {fbits(ox)} {fbits(oy)}", want, "superpixel:" + c


def gen_resample(rng):
    ny, nx = rng.randint(2, 9), rng.randint(2, 9)
    v = header(rng)

    def dim():
        k = rng.random()
        if k < 0.6:
            return float(rng.randint(1, 12))
        if k < 0.9:
            return rng.uniform(0.3, 11)
        return rng.choice([0.5, 2.5, 1.0, 1e-3 + 1])

    dx, dy = dim(), dim()
    m = build(rng, (ny, nx), v)
    try:
        sm = m.resample(u.Quantity([dx, dy], u.pix), method="nearest")
        want, c = out_str(sm), "ok:" + ("noninteger" if dx != int(dx) or dy != int(dy) else "integer")
    except Exception as e:
        want, c = cls(e), "error:" + type(e).__name__
    return f"map_resample {ny} {nx} {toks(v)} {fbits(dx)} {fbits(dy)}", want, "resample:" + c


def edge(rng, n):
    k = rng.random()
    if k < 0.3:
        return rng.randint(-2, n + 2) / 2.0
    if k < 0.5:
        return float(rng.randint(-1, n + 1)) + rng.choice([-0.5, 0.5, 0.0])
    if k < 0.58:
        return rng.choice([0.49999999999999994, 0.5000000000000001, -0.49999999999999994, n - 0.5 - 1e-16 * n,
                           n + 0.49999999999999994, n - 0.5, n - 0.4999999999999999])
    if k < 0.62:
        return rng.choice([float("nan"), float("inf"), float("-inf")])
    return rng.uniform(-2, n + 2)


def gen_sub(rng):
    ny, nx = rng.randint(1, 9), rng.randint(1, 9)
    v = {k: x for k, x in header(rng).items() if k in ("crpix1", "crpix2", "naxis1", "naxis2")}
    toks14 = " ".join(opt(v.get(k)) if k in v else "N" for k in KEYS)
    bx, by = edge(rng, nx), edge(rng, ny)
    mode = rng.choice(["tr", "tr", "wh", "wh", "other"])
    a, b = (edge(rng, nx), edge(rng, ny)) if mode == "tr" else (rng.uniform(-3, 8), rng.uniform(-3, 8))
    if mode == "wh" and rng.random() < 0.4:
        a, b = float(rng.randint(-3, 8)), float(rng.randint(-3, 8))
    m = build(rng, (ny, nx), v)
    bl = u.Quantity([bx, by], u.pix)
    try:
        if mode == "tr":
            sm = m.submap(bl, top_right=u.Quantity([a, b], u.pix))
        elif mode == "wh":
            sm = m.submap(bl, width=a * u.pix, height=b * u.pix)
        else:
            sm = rng.choice([lambda: m.submap(bl, top_right=bl, width=1 * u.pix),
                             lambda: m.submap(bl, width=1 * u.pix), lambda: m.submap(bl)])()
            a = b = 0.0
        want, c = out_str(sm), "ok:" + ("empty" if sm.data.size == 0 else "data")
    except Exception as e:
        want, c = cls(e), "error:" + type(e).__name__
    return f"map_submap {ny} {nx} {toks14} {mode} {fbits(bx)} {fbits(by)} {fbits(a)} {fbits(b)}", want, "submap:" + c


def gen(rng):
    k = rng.random()
    if k < 0.34:
        return gen_super(rng)
    if k < 0.55:
        return gen_resample(rng)
    return gen_sub(rng)


run(gen, exe="spdiff_map")
