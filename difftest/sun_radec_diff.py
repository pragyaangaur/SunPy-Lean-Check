"""sun_ra and sun_dec: the Meeus chapter 13 conversions of ``true_rightascension`` / ``true_declination`` (kind 0)
and ``apparent_rightascension`` / ``apparent_declination`` (kind 1) (coordinates/sun.py:301-436), the real functions.

The ecliptic longitude, latitude and obliquity, which come from astropy coordinate transforms in the real code,
are replaced by stand-ins that return the given values (as a ``Longitude`` in [0, 360), a ``Latitude`` and an
``Angle`` in arcsec). The test then covers the trigonometry, astropy's Longitude wrap in hour angle (the wrap
angle is 24.000000000000004, not 24) and the Latitude range check that makes ``arcsin`` rounding to
90.00000000000001 degrees raise ValueError.
Time per case in sunpy: about 0.4 ms.
"""
from sun_common import *  # noqa: F401,F403
from astropy.coordinates import Angle, Latitude, Longitude
from sunpy.coordinates import sun

CUR = {}


def install(kind):
    stubs = {
        "obl": lambda t: Angle(CUR["obl"] * u.arcsec),
        "lon": lambda t: Longitude(CUR["lon"] * u.deg),
        "lat": lambda t: Latitude(CUR["lat"] * u.deg),
    }
    if kind == 0:
        sun.mean_obliquity_of_ecliptic = stubs["obl"]
        sun.true_longitude = stubs["lon"]
        sun.true_latitude = stubs["lat"]
    else:
        sun.true_obliquity_of_ecliptic = stubs["obl"]
        sun.apparent_longitude = stubs["lon"]
        sun.apparent_latitude = stubs["lat"]


def gen(rng):
    kind = rng.randrange(2)
    which = rng.randrange(2)
    install(kind)
    obl = rng.uniform(84380.0, 84382.0) if rng.random() < 0.9 else rng.choice([0.0, 324000.0, 1e5, -84381.0, 1296000.0])
    r = rng.random()
    if r < 0.8:
        lon = rng.uniform(-30.0, 390.0)
    elif r < 0.9:
        lon = rng.choice([0.0, 90.0, 180.0, 270.0, 360.0, -1e-14, 359.99999999999994, 1e-300, -1e-300, 720.0])
    else:
        lon = rng.uniform(-1e6, 1e6)
    r = rng.random()
    if r < 0.75:
        lat = rng.uniform(-0.01, 0.01)
    elif r < 0.9:
        lat = rng.uniform(-90.0, 90.0)
    else:
        lat = rng.choice([90.0, -90.0, 0.0, 1e-300, 89.99999999999999, 45.0])
    lon = float(Longitude(lon * u.deg).value)
    lat = float(Latitude(lat * u.deg).value)
    CUR.update(obl=obl, lon=lon, lat=lat)
    fn = [[sun.true_rightascension, sun.true_declination], [sun.apparent_rightascension, sun.apparent_declination]][kind][which]
    try:
        v = fn("2000-01-01", equinox_of_date=True).value
        out = fstr(v)
        cls = f"{'ra' if which == 0 else 'dec'}-kind{kind}" + ("-wrapedge" if which == 0 and v >= 23.999 else "")
    except ValueError:
        out = "ERR ValueError"
        cls = f"{'ra' if which == 0 else 'dec'}-ERR"
    return f"sun_{'ra' if which == 0 else 'dec'} {kind} {fbits(obl)} {fbits(lon)} {fbits(lat)}", out, cls


if __name__ == "__main__":
    run(gen, exe="spdiff_sun")
