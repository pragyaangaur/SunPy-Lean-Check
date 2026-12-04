"""pixelate_coord_path returns no pixels for a path whose two ends are the same point, although that point lies in a pixel."""
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
import numpy as np
import sunpy.map
from astropy.coordinates import SkyCoord
from sunpy.coordinates import frames
from sunpy.map.header_helper import make_fitswcs_header
from sunpy.map.maputils import pixelate_coord_path

c0 = SkyCoord(0 * u.arcsec, 0 * u.arcsec, obstime="2020-01-01", observer="earth", frame=frames.Helioprojective)
amap = sunpy.map.Map(np.zeros((8, 8)), make_fitswcs_header(np.zeros((8, 8)), c0, scale=[1, 1] * u.arcsec / u.pix))
p = amap.pixel_to_world([2, 2] * u.pix, [3, 3] * u.pix)
q = amap.pixel_to_world([2, 2.2] * u.pix, [3, 3] * u.pix)
same = pixelate_coord_path(amap, p)
near = pixelate_coord_path(amap, q)
bres = pixelate_coord_path(amap, p, bresenham=True)
print(len(same), len(near), len(bres))
if len(same) == 0 and len(near) == 1 and len(bres) == 1:
    print("REPRODUCED")
