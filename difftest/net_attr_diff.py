"""Differential test of the attribute algebra: `&` and `|` on random expressions, `==` and `collides` of the results.

Python side: real sunpy objects from a pool, evaluated with the real operators. Lean side: `net_attr_eval`,
`net_attr_eq` and `net_attr_col` of `spdiff_net`. A `TypeError` from Python (a collision, or an `__and__` that
returns `NotImplemented`) is `ERR TypeError`. The values are drawn from tiny domains so that equal attributes, equal
values in different classes and collisions are all frequent.

Time per case: about 10 microseconds for Python (the leaves are pooled), the run of 50,000 cases takes a few seconds.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from harness import run
from net_common import build, render

VALS = ["a", "b", "#1", "#2"]
STRVALS = ["a", "b", "c"]


def rand_leaf(rng):
    k = rng.choices("IDLSPTWEAFH_OZQCR", weights=[10, 8, 8, 4, 3, 6, 5, 4, 2, 2, 6, 3, 2, 2, 2, 3, 2])[0]
    if k == "I":
        return "I." + rng.choice(STRVALS)
    if k in "DLS":
        return f"{k}." + rng.choice(VALS)
    if k == "P":
        return "P." + rng.choice("xy") + "." + rng.choice(VALS)
    if k == "T":
        lo = rng.randint(0, 3)
        return f"T.{lo}.{lo + rng.randint(0, 3)}"
    if k == "W":
        return f"W.{rng.randint(1, 3)}.{rng.randint(1, 3)}"
    if k == "E":
        return "E." + rng.choice(["ar", "fl"])
    if k == "O":
        return "O." + rng.choice(STRVALS)
    if k == "Z":
        return "Z." + rng.choice(STRVALS)
    if k == "Q":
        return "Q." + rng.choice(STRVALS)
    if k == "C":
        return "C" + "".join("." + rng.choice(["ar", "fl", "ce"]) for _ in range(rng.randint(0, 2)))
    if k == "R":
        return f"R.{rng.randint(0, 1)}.0.{rng.randint(1, 2)}.5.{rng.choice(['hpc', 'hgs'])}"
    if k in "AF_":
        return "_" if k == "_" else k
    return "H." + rng.choice(["n1", "n2"]) + "." + rng.choice(["<", ">"]) + "." + rng.choice(VALS)


def rand_expr(rng, depth):
    if depth == 0 or rng.random() < 0.25:
        return [rand_leaf(rng)]
    op = rng.choice("&&|")
    return [op] + rand_expr(rng, depth - 1) + rand_expr(rng, depth - 1)


def evaluate(toks):
    try:
        o, rest = build(toks)
        assert not rest
        return o, None
    except TypeError:
        return None, "ERR TypeError"


def gen(rng):
    kind = rng.choices(["eval", "eq", "col"], weights=[6, 2, 1])[0]
    t1 = rand_expr(rng, rng.randint(0, 4))
    if kind == "eval":
        o, err = evaluate(t1)
        if err:
            return "net_attr_eval " + " ".join(t1), err, "eval-typeerror"
        r = render(o)
        cls = "eval-and" if r.startswith("&") else "eval-or" if r.startswith("|") else "eval-leaf"
        return "net_attr_eval " + " ".join(t1), r, cls
    t2 = rand_expr(rng, rng.randint(0, 3))
    if rng.random() < 0.4:
        t2 = list(t1)   # an expression against itself
    o1, e1 = evaluate(t1)
    o2, e2 = evaluate(t2)
    line = f"net_attr_{kind} " + " ".join(t1) + " " + " ".join(t2)
    if e1 or e2:
        return line, "ERR TypeError", f"{kind}-typeerror"
    if kind == "eq":
        v = o1 == o2
        return line, "T" if v else "F", f"eq-{'T' if v else 'F'}"
    v = o1.collides(o2)
    return line, "T" if v else "F", f"col-{'T' if v else 'F'}"


if __name__ == "__main__":
    run(gen, exe="spdiff_net")
