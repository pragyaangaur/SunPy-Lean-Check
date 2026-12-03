"""superpixel and resample raise KeyError on a header with PC1_1 and PC2_2 but no off-diagonal PC keys."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
import astropy.units as u
import sunpy.map

h = {"naxis": 2, "naxis1": 10, "naxis2": 10, "ctype1": "HPLN-TAN", "ctype2": "HPLT-TAN", "cunit1": "arcsec",
     "cunit2": "arcsec", "crpix1": 5, "crpix2": 5, "crval1": 0, "crval2": 0, "cdelt1": 0.6, "cdelt2": 0.6,
     "pc1_1": 1.0, "pc2_2": 1.0, "date-obs": "2020-01-01", "hgln_obs": 0, "hglt_obs": 0, "dsun_obs": 1.5e11}
m = sunpy.map.Map(np.zeros((10, 10)), h)
print("rotation_matrix", m.rotation_matrix.tolist(), "(the missing keys default to 0, as FITS says)")
errors = []
for name, op in (("superpixel", lambda: m.superpixel([2, 2] * u.pix)), ("resample", lambda: m.resample([5, 5] * u.pix))):
    try:
        op()
    except KeyError as e:
        print(name, "KeyError", e)
        errors.append(name)
if len(errors) == 2:
    print("REPRODUCED")
