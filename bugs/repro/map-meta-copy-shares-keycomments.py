"""MetaDict.copy() shares the keycomments dict, so Map.rotate prunes the comments of the map it was called on."""
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
import numpy as np
import sunpy.map
from astropy.coordinates import SkyCoord
from sunpy.coordinates import frames
from sunpy.map.header_helper import make_fitswcs_header
from sunpy.util.metadata import MetaDict

m = MetaDict({"a": 1, "b": 2, "keycomments": {"a": "ca", "b": "cb"}})
c = m.copy()
del c["a"]
print("original after deleting a from the copy:", m["keycomments"])

c0 = SkyCoord(0 * u.arcsec, 0 * u.arcsec, obstime="2020-01-01", observer="earth", frame=frames.Helioprojective)
h = make_fitswcs_header(np.zeros((8, 8)), c0, scale=[1, 1] * u.arcsec / u.pix)
h["crota2"] = 0.0
h["keycomments"] = {"CROTA2": "rotation", "CDELT1": "scale"}
amap = sunpy.map.Map(np.zeros((8, 8)), h)
amap.rotate(10 * u.deg)
print("input map after rotate:", amap.meta["keycomments"])
if "a" not in m["keycomments"] and "CROTA2" not in amap.meta["keycomments"] and "crota2" in amap.meta:
    print("REPRODUCED")
