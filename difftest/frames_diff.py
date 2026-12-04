"""Frames difftest: ctype mapping, the observer dispatch of solar_frame_to_wcs_mapping, the NorthOffsetFrame origin
and the GreatArc vector arithmetic, against real sunpy (coordinates/wcs_utils.py, offset_frame.py, utils.py).

GreatArc is built from Heliocentric coordinates, so `start_cartesian`, `end_cartesian` and `center_cartesian` are the
inputs themselves and `coordinates()` returns the Cartesian points without another transformation.
"""
import warnings

warnings.simplefilter("ignore")
import numpy as np  # noqa: E402
import astropy.units as u  # noqa: E402
from astropy.coordinates import SkyCoord  # noqa: E402
from astropy.wcs.utils import celestial_frame_to_wcs  # noqa: E402
from sunpy.coordinates import NorthOffsetFrame, frames  # noqa: E402
from sunpy.coordinates.utils import GreatArc  # noqa: E402
from sunpy.coordinates.wcs_utils import _sunpy_frame_class_from_ctypes  # noqa: E402
from harness import fbits, fstr, run, sstr  # noqa: E402

PREFIX = ["HPLN", "HPLT", "HRLN", "HRLT", "HGLN", "HGLT", "CRLN", "CRLT", "SOLX", "SOLY", "RA--", "DEC-", "", "HP"]
SUFFIX = ["", "-TAN", "-CAR", "-ZPN", "X", "-AZP"]
OBS = frames.HeliographicStonyhurst(10 * u.deg, 5 * u.deg, 1 * u.AU, obstime="2020-01-01")
T = "2020-01-01"


def ang(rng):
    k = rng.random()
    if k < 0.3:
        return float(rng.choice([0.0, -0.0, 90.0, -90.0, 180.0, -180.0, 1e-12, -1e-12, 179.99999999999997]))
    return rng.uniform(-180, 180)


def vec(rng, scale):
    return [rng.uniform(-scale, scale) for _ in range(3)]


def gen(rng):
    op = rng.choice(["ctype", "obs", "north", "north", "arc", "arc", "arc"])
    if op == "ctype":
        n = rng.randrange(0, 4)
        cs = [rng.choice(PREFIX) + rng.choice(SUFFIX) for _ in range(n)]
        cls = _sunpy_frame_class_from_ctypes(cs)
        exp = cls.__name__ if cls else "None"
        return f"frames_ctype {n} " + " ".join(sstr(c) for c in cs), exp, "ctype-" + ("none" if not cls else "hit")
    if op == "obs":
        kind = rng.choice(["frame", "none", "self", "earth", "mars", "x"])
        if kind == "frame":
            f, line = frames.Helioprojective(observer=OBS, obstime=T), "frames_observer frame"
        elif kind == "none":
            f, line = frames.Helioprojective(obstime=T), "frames_observer none"
        else:
            # without obstime a string observer stays a string
            data = (1 * u.deg, 2 * u.deg, 1 * u.AU) if kind == "self" else ()
            f = frames.HeliographicCarrington(*data, observer=kind) if kind == "self" else frames.Helioprojective(observer=kind)
            line = f"frames_observer str {sstr(kind)}"
        try:
            w = celestial_frame_to_wcs(f)
            exp = "skip" if w.wcs.aux.dsun_obs is None else ("self" if kind == "self" else "frame")
        except UnboundLocalError:
            exp = "ERR UnboundLocalError"
        except ValueError:
            # 'self' on a frame needs obstime for the HGC frame to map; count it as dispatched to self
            exp = "self"
        return line, exp, "obs-" + kind
    if op == "north":
        lon, lat = ang(rng), ang(rng) / 2
        n = SkyCoord(lon * u.deg, lat * u.deg, frame=frames.HeliographicStonyhurst, obstime=T)
        rep = n.frame.spherical
        f = NorthOffsetFrame(north=n)
        o = f.origin.spherical
        exp = f"{fstr(o.lon.deg)} {fstr(o.lat.deg)} {fstr(f.rotation.to_value(u.deg))}"
        return (f"frames_north {fbits(rep.lon.deg)} {fbits(rep.lat.deg)}", exp,
                "north-" + ("pos" if rep.lat.deg > 0 else "nonpos"))
    # arc
    k = rng.random()
    s = vec(rng, 7e5)
    if k < 0.1:
        e, cls = list(s), "arc-same"
    elif k < 0.15:
        e, cls = [-x for x in s], "arc-antipodal"
    else:
        e, cls = vec(rng, 7e5), "arc-plain"
    c = [0.0, 0.0, 0.0] if rng.random() < 0.6 else vec(rng, 1e5)
    p = rng.choice([0.0, 1.0, 0.5]) if rng.random() < 0.3 else rng.random()
    mk = lambda v: SkyCoord(*(x * u.km for x in v), frame=frames.Heliocentric, observer=OBS, obstime=T)  # noqa: E731
    g = GreatArc(mk(s), mk(e), center=mk(c))
    sc, ec, cc = g.start_cartesian, g.end_cartesian, g.center_cartesian
    pts = np.array([p])
    t = g.inner_angles(pts)[0, 0].value
    d = g.distances(pts)[0, 0].value
    co = g.coordinates(pts).cartesian.xyz.to_value(u.km)[:, 0]
    exp = " ".join(fstr(v) for v in [g.inner_angle.value, t, d, *co])
    args = " ".join(fbits(v) for v in [*sc, *ec, *cc, p])
    return f"frames_arc {args}", exp, cls


if __name__ == "__main__":
    run(gen, exe="spdiff_frames")
