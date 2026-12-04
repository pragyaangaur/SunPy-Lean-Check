"""Map.wcs rebuilds the WCS from a FITS header for frames with an observer, which rounds CDELT to 13 digits, so full-sphere Carrington maps from make_heliographic_header get NaN corners."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
import sunpy.map
from sunpy.coordinates import get_earth
from sunpy.map.header_helper import make_heliographic_header
from sunpy.map.maputils import all_corner_coords_from_map

obs = get_earth("2020-01-01")
bad = {}
for frame in ("stonyhurst", "carrington"):
    bad[frame] = []
    for n in range(2, 100):
        h = make_heliographic_header("2020-01-01", obs, [n, 2 * n], frame=frame)
        m = sunpy.map.Map(np.zeros((n, 2 * n)), h)
        if np.isnan(all_corner_coords_from_map(m).lat.deg).any():
            bad[frame].append(n)
h = make_heliographic_header("2020-01-01", obs, [7, 14], frame="carrington")
m = sunpy.map.Map(np.zeros((7, 14)), h)
print("NaN corners, n of 98 sizes:", {k: len(v) for k, v in bad.items()}, "first:", bad["carrington"][:5])
print("meta CDELT1", repr(h["cdelt1"]), "Map.wcs CDELT1", repr(m.wcs.wcs.cdelt[0]))
if not bad["stonyhurst"] and bad["carrington"] and m.wcs.wcs.cdelt[0] != h["cdelt1"]:
    print("REPRODUCED")
