"""header_to_fits drops a NaN float with a warning but raises ValueError for inf, -inf and float32 NaN,
so Map.save fails on such metadata."""
import os
import tempfile
import warnings

warnings.simplefilter("ignore")
import numpy as np
import sunpy.map
from sunpy.io._fits import header_to_fits
from sunpy.io._header import FileHeader

print("float nan:", "A" in header_to_fits(FileHeader({"A": float("nan")})), "(dropped, as documented by the warning)")
errors = 0
for v in (float("inf"), -np.inf, np.float32("nan")):
    try:
        header_to_fits(FileHeader({"A": v}))
    except ValueError as e:
        print(repr(v), "ValueError:", e)
        errors += 1
m = sunpy.map.Map(np.zeros((4, 4)), {"cdelt1": 1, "cdelt2": 1, "cunit1": "arcsec", "cunit2": "arcsec", "ctype1": "HPLN-TAN", "ctype2": "HPLT-TAN", "exptime": float("inf")})
with tempfile.TemporaryDirectory() as d:
    try:
        m.save(os.path.join(d, "x.fits"))
    except ValueError as e:
        print("Map.save:", e)
        errors += 1
if errors == 4:
    print("REPRODUCED")
