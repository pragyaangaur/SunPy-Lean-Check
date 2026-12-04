"""get_rectangle_coordinates rejects width, height and top_right together, but silently ignores a width or height passed with top_right."""
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
from astropy.coordinates import SkyCoord
from sunpy.coordinates import frames
from sunpy.coordinates.utils import get_rectangle_coordinates

f = dict(obstime="2020-01-01", observer="earth", frame=frames.Helioprojective)
bl = SkyCoord(0 * u.arcsec, 0 * u.arcsec, **f)
tr = SkyCoord(10 * u.arcsec, 10 * u.arcsec, **f)
try:
    get_rectangle_coordinates(bl, top_right=tr, width=1 * u.arcsec, height=1 * u.arcsec)
    both = "accepted"
except ValueError:
    both = "ValueError"
_, top = get_rectangle_coordinates(bl, top_right=tr, width=500 * u.arcsec)
print(both, top.Tx)
if both == "ValueError" and abs(top.Tx.to_value(u.arcsec) - 10) < 1e-6:
    print("REPRODUCED")
