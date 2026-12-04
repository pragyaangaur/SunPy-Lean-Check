"""CompositeMap stores alpha, zorder and levels on the map objects, so a second composite of the same maps resets the first."""
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
import numpy as np
import sunpy.map
from astropy.coordinates import SkyCoord
from sunpy.coordinates import frames
from sunpy.map.header_helper import make_fitswcs_header

c = SkyCoord(0 * u.arcsec, 0 * u.arcsec, obstime="2020-01-01", observer="earth", frame=frames.Helioprojective)


def mk():
    return sunpy.map.Map(np.zeros((4, 4)), make_fitswcs_header(np.zeros((4, 4)), c, scale=[1, 1] * u.arcsec / u.pix))


a, b = mk(), mk()
first = sunpy.map.Map(a, b, composite=True)
first.set_alpha(1, 0.3)
before = (first.get_alpha(), first.get_zorder())
second = sunpy.map.Map(b, a, composite=True)
after = (first.get_alpha(), first.get_zorder())
print("first composite before:", before, "after building the second:", after)
try:
    sunpy.map.CompositeMap().add_map(a)
    empty = "ok"
except ValueError as e:
    empty = "ValueError: " + str(e)
print("add_map on an empty CompositeMap:", empty)
if before == ([1, 0.3], [0, 10]) and after == ([1, 1], [10, 0]) and empty.startswith("ValueError"):
    print("REPRODUCED")
