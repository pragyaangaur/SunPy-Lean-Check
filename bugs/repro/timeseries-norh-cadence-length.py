"""NoRHTimeSeries builds length / cadence time stamps spread over length - 1 seconds, so any CDELT1 other than 1 fails."""
import os
import warnings

warnings.simplefilter("ignore")
import sunpy
from astropy.io import fits
from sunpy.timeseries.sources.norh import NoRHTimeSeries

path = os.path.join(os.path.dirname(sunpy.__file__), "data", "test", "tca110810_truncated")
hdul = fits.open(path)
out = {}
for cadence in (1.0, 0.1, 2.0):
    hdul[0].header["CDELT1"] = cadence
    try:
        out[cadence] = len(NoRHTimeSeries._parse_hdus(hdul)[0])
    except ValueError as e:
        out[cadence] = "ValueError: " + str(e)
print(out)
if out[1.0] == 10 and str(out[0.1]).startswith("ValueError") and str(out[2.0]).startswith("ValueError"):
    print("REPRODUCED")
