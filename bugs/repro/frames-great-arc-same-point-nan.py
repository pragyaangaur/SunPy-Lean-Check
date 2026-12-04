"""GreatArc with equal start and end gives NaN coordinates, while its angles and distances are 0."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
import astropy.units as u
from astropy.coordinates import SkyCoord
from sunpy.coordinates import frames
from sunpy.coordinates.utils import GreatArc

a = SkyCoord(100 * u.arcsec, 200 * u.arcsec, frame=frames.Helioprojective, observer="earth", obstime="2020-01-01")
g = GreatArc(a, a)
c = g.coordinates(5)
print("Tx:", c.Tx)
print("inner angles:", g.inner_angles(5).ravel(), "distances:", g.distances(5).ravel())
if np.isnan(c.Tx.value).all() and (g.inner_angles(5).value == 0).all():
    print("REPRODUCED")
