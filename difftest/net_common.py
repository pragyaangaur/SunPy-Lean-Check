"""Shared helpers of the Net difftests: the attribute pool and the term renderer.

Every leaf attribute is built once from its token and reused, which keeps the Python side fast (a `Time` or a
`Wavelength` costs far more to build than to combine). The tokens are the ones of `parseLeaf` in
``lean/SunpyLean/Net/Model.lean``.
"""
import datetime
import warnings

warnings.simplefilter("ignore")

import astropy.units as u

from sunpy.net import attrs as a
from sunpy.net import attr as A
from sunpy.net.hek import attrs as hek
from sunpy.net.jsoc import attrs as jsoc
from sunpy.net.cdaweb.attrs import Dataset
from sunpy.net.soar import _attrs as soar

BASE = datetime.datetime(2020, 1, 1)
_pool = {}


def _val(v):
    """`#3` is the integer 3, anything else is a string."""
    return int(v[1:]) if v.startswith("#") else v


def leaf(tok):
    """The real sunpy attribute for a token."""
    if tok in _pool:
        return _pool[tok]
    p = tok.split(".")
    k = p[0]
    if k == "_":
        o = A.DummyAttr()
    elif k == "A":
        o = hek.AR
    elif k == "F":
        o = hek.FL
    elif k == "I":
        o = a.Instrument(p[1])
    elif k == "D":
        o = a.Detector(_val(p[1]))
    elif k == "L":
        o = a.Level(_val(p[1]))
    elif k == "S":
        o = jsoc.Segment(_val(p[1]))
    elif k == "P":
        o = jsoc.PrimeKey(p[1], _val(p[2]))
    elif k == "T":
        lo, hi = int(p[1]), int(p[2])
        o = a.Time((BASE + datetime.timedelta(seconds=lo)).isoformat(),
                   (BASE + datetime.timedelta(seconds=hi)).isoformat())
    elif k == "W":
        o = a.Wavelength(int(p[1]) * u.AA, int(p[2]) * u.AA)
    elif k == "E":
        o = hek.EventType(p[1])
    elif k == "H":
        o = hek.HEKAttr(p[1], p[2], _val(p[3]))
    elif k == "O":
        o = a.Provider(p[1])
    elif k == "Z":
        o = Dataset(p[1])
    elif k == "Q":
        o = soar.Product(p[1])
    elif k == "C":
        o = hek.Contains(*p[1:])
    elif k == "R":
        o = hek.SpatialRegion(int(p[1]), int(p[2]), int(p[3]), int(p[4]), p[5])
    else:
        raise ValueError(tok)
    _pool[tok] = o
    return o


def build(toks):
    """Evaluate a prefix expression with the real operators. Returns (object, rest)."""
    t = toks[0]
    if t in ("&", "|"):
        x, r = build(toks[1:])
        y, r = build(r)
        return (x & y if t == "&" else x | y), r
    return leaf(t), toks[1:]


def render(o):
    """Same text as `T.render` in Lean."""
    if isinstance(o, A.AttrAnd):
        return "&[" + ",".join(render(x) for x in o.attrs) + "]"
    if isinstance(o, A.AttrOr):
        return "|[" + ",".join(render(x) for x in o.attrs) + "]"
    if isinstance(o, A.DummyAttr):
        return "_"
    if o is hek.AR:
        return "A"
    if o is hek.FL:
        return "F"
    if type(o) is hek.EventType:
        return "E." + o.item
    if type(o) is a.Instrument:
        return "I." + o.value
    cn = type(o)
    sv = (lambda v: f"#{v}" if isinstance(v, int) else v)
    if cn is a.Provider:
        return "O." + sv(o.value)
    if cn is Dataset:
        return "Z." + sv(o.value)
    if cn is soar.Product:
        return "Q." + sv(o.value)
    if cn is hek.Contains:
        return "C" + ("." + ".".join(o.types) if o.types else "")
    if cn is hek.SpatialRegion:
        return f"R.{o.x1}.{o.y1}.{o.x2}.{o.y2}.{o.sys}"
    if cn is a.Detector:
        return "D." + sv(o.value)
    if cn is a.Level:
        return "L." + sv(o.value)
    if cn is jsoc.Segment:
        return "S." + sv(o.value)
    if cn is jsoc.PrimeKey:
        return "P." + o.label + "." + sv(o.value)
    if cn is a.Time:
        lo = int((o.start.datetime - BASE).total_seconds())
        hi = int((o.end.datetime - BASE).total_seconds())
        return f"T.{lo}.{hi}"
    if cn is a.Wavelength:
        return f"W.{int(o.unconverted_value[0].value)}.{int(o.unconverted_value[1].value)}"
    if cn is hek.HEKAttr:
        return "H." + o.name + "." + o.operator + "." + sv(o.value)
    raise ValueError(cn)
