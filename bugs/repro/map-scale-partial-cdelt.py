"""With a CD matrix and only one CDELT key, Map.scale and Map.rotation_matrix disagree with Map.wcs."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
import astropy.wcs.utils
import sunpy.map

h = {"naxis": 2, "naxis1": 10, "naxis2": 10, "ctype1": "HPLN-TAN", "ctype2": "HPLT-TAN", "cunit1": "arcsec",
     "cunit2": "arcsec", "crpix1": 5, "crpix2": 5, "crval1": 0, "crval2": 0, "cd1_1": 0.6, "cd1_2": 0.0,
     "cd2_1": 0.0, "cd2_2": 0.6, "cdelt1": 0.6, "date-obs": "2020-01-01", "hgln_obs": 0, "hglt_obs": 0,
     "dsun_obs": 1.5e11}
m = sunpy.map.Map(np.zeros((10, 10)), h)
wcs_scale = astropy.wcs.utils.proj_plane_pixel_scales(m.wcs) * 3600
print("Map.scale", m.scale)
print("Map.rotation_matrix", m.rotation_matrix.tolist())
print("pixel scale of Map.wcs", wcs_scale)
if m.scale[1].value == 1.0 and np.isclose(wcs_scale[1], 0.6) and m.rotation_matrix[1, 1] == 0.6:
    print("REPRODUCED")
