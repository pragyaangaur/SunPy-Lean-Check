"""Smoke test of the protocol and of libm agreement between Lean, Python math and NumPy."""

import math

import numpy as np

from harness import fbits, fstr, run, sstr

OPS = {
    "smoke_id": (lambda x: x, None),
    "smoke_sin": (math.sin, np.sin),
    "smoke_cos": (math.cos, np.cos),
    "smoke_atan": (math.atan, np.arctan),
    "smoke_exp": (math.exp, np.exp),
    "smoke_sqrt": (math.sqrt, np.sqrt),
}


def rnd(rng):
    k = rng.random()
    if k < 0.1:
        return rng.choice([0.0, -0.0, 1.0, math.pi, 1e-300, 700.0, float("inf"), float("nan")])
    if k < 0.5:
        return rng.uniform(-10, 10)
    return rng.uniform(-1e6, 1e6)


def gen(rng):
    k = rng.random()
    if k < 0.1:
        s = "".join(rng.choice("ab é☉ \n") for _ in range(rng.randrange(0, 6)))
        return f"smoke_str {sstr(s)}", sstr(s + "!"), "str"
    if k < 0.25:
        y, x = rnd(rng), rnd(rng)
        m, n = math.atan2(y, x), float(np.arctan2(y, x))
        return f"smoke_atan2 {fbits(y)} {fbits(x)}", fstr(m), "atan2" + ("" if fstr(m) == fstr(n) else ":numpy-differs")
    op = rng.choice(list(OPS))
    x = rnd(rng)
    f, g = OPS[op]
    if op == "smoke_sqrt":
        x = abs(x)
    try:
        m = f(x)
    except (ValueError, OverflowError):
        m = float("inf") if op == "smoke_exp" else float("nan")
    cls = op
    if g is not None:
        with np.errstate(all="ignore"):
            n = float(g(np.float64(x)))
        if fstr(n) != fstr(m):
            cls += ":numpy-differs"
    return f"{op} {fbits(x)}", fstr(m), cls


if __name__ == "__main__":
    run(gen, default_cases=200000, exe="spdiff_smoke")
