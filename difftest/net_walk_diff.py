"""Differential test of the client attribute walkers: hek, soar, cdaweb, jsoc and vso.

An expression is built with the real `&` and `|` from a pool of real attributes, then the real walker of the client runs on
it and the resulting dictionaries and lists are rendered (nested lists and dictionaries as `[..]` and `{k=v,..}`, a
`Time` as its `isot`, a `Quantity` with `str`). Only the walker is called, nothing touches a network. The VSO walker gets a
stand-in for the zeep API whose blocks are dictionaries that answer `None` for a missing field, like the zeep type.

Outcomes: a result, `ERR TypeError` (an attribute class with no creator or applier, or a collision in `&`), `ERR ValueError`.

Time per case: about 20 microseconds.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from harness import run
from net_common import build, leaf, A, hek, jsoc, a
import net_attr_diff as nad

from astropy.time import Time as ATime
import astropy.units as u

from sunpy.net.cdaweb.walker import walker as cda_walker
from sunpy.net.soar import _attrs as soar
from sunpy.net.vso import attrs as vso_attrs


class Block(dict):
    def __missing__(self, key):
        return None


class FakeApi:
    def set_ns_prefix(self, *args):
        pass

    def get_type(self, name):
        return Block


def rv(o):
    if isinstance(o, dict):
        return "{" + ",".join(f"{k}={rv(v)}" for k, v in o.items()) + "}"
    if isinstance(o, list):
        return "[" + ",".join(rv(x) for x in o) + "]"
    if isinstance(o, ATime):
        return o.isot
    if isinstance(o, u.Quantity):
        return str(o)
    return str(o)


def walk(client, obj):
    if client == "hek":
        return hek.walker.create(obj, {})
    if client == "soar":
        return soar.walker.create(obj)
    if client == "cdaweb":
        return cda_walker.create(obj)
    if client == "jsoc":
        return jsoc.walker.create(obj)
    return vso_attrs._walker.create(obj, FakeApi())


ALPHA = {
    "hek": "TTEAFHHCCR_ILWO",
    "soar": "TLLIQOODWW_SE",
    "cdaweb": "TTTZZZZZZZZZZZZ_IL",
    "jsoc": "ITLSSPWDOZQ_E",
    "vso": "ITLSDWOZQP_E",
}


def leaf_for(rng, client):
    k = rng.choice(ALPHA[client])
    if k == "T":
        lo = rng.randint(0, 5)
        return f"T.{lo}.{lo + rng.randint(0, 5)}"
    if k == "W":
        x = rng.randint(1, 3)
        return f"W.{x}.{x if rng.random() < 0.6 else rng.randint(1, 3)}"
    if k == "L":
        return "L." + rng.choice(["a", "l1", "ll01", "#1", "#2", "#0"])
    if k == "H":
        return "H." + rng.choice(["n1", "n2"]) + "." + rng.choice(["<", ">"]) + "." + rng.choice(["a", "#1", "#2"])
    if k == "C":
        return "C" + "".join("." + rng.choice(["ar", "fl", "ce"]) for _ in range(rng.choice([0, 1, 1, 2, 3])))
    if k == "R":
        return f"R.{rng.randint(0, 1)}.0.{rng.randint(1, 2)}.5.{rng.choice(['hpc', 'hgs'])}"
    if k == "E":
        return "E." + rng.choice(["ar", "fl"])
    if k in "AF_":
        return k if k != "_" else "_"
    if k == "P":
        return "P." + rng.choice("xy") + "." + rng.choice(["a", "#1"])
    if k in "IQOZ":
        return f"{k}." + rng.choice(["a", "b", "ab"])
    if k in "DS":
        return f"{k}." + rng.choice(["a", "#1", "b"])
    raise AssertionError(k)


def rand_expr(rng, client, depth):
    if depth == 0 or rng.random() < 0.3:
        return [leaf_for(rng, client)]
    return [rng.choice("&&|")] + rand_expr(rng, client, depth - 1) + rand_expr(rng, client, depth - 1)


def gen(rng):
    client = rng.choice(["hek", "hek", "soar", "cdaweb", "jsoc", "vso"])
    toks = rand_expr(rng, client, rng.randint(1 if client == "cdaweb" else 0, 4))
    if client == "cdaweb" and rng.random() < 0.7:
        # an OR of AND blocks of a time and a dataset, the shape the CDAWeb client builds
        parts = []
        for _ in range(rng.randint(1, 3)):
            b = ["&", leaf_for(rng, "cdaweb"), leaf_for(rng, "cdaweb")] if rng.random() < 0.3 else \
                ["&", f"T.{rng.randint(0, 3)}.{rng.randint(3, 6)}", "Z." + rng.choice(["a", "b"])]
            parts.append(b)
        toks = parts[0]
        for p in parts[1:]:
            toks = ["|"] + toks + p
    line = f"net_walk_{client} " + " ".join(toks)
    try:
        obj, rest = build(toks)
    except TypeError:
        return line, "ERR TypeError", f"{client}-op-typeerror"
    try:
        out = rv(walk(client, obj))
        cls = f"{client}-ok"
    except (TypeError, ValueError) as e:
        out = "ERR " + type(e).__name__
        cls = f"{client}-{type(e).__name__}"
    return line, out, cls


if __name__ == "__main__":
    run(gen, exe="spdiff_net")
