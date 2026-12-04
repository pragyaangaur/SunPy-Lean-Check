"""TimeSeries.remove_column drops the column from the data but keeps it in the metadata."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
import astropy.units as u
from astropy.table import QTable
from astropy.time import Time, TimeDelta
from sunpy.timeseries import TimeSeries

t = Time("2020-01-01") + TimeDelta(np.arange(10) * 60, format="sec")
ts = TimeSeries(QTable({"time": t, "flux": np.arange(10.0) * u.W, "flux_err": np.ones(10) * u.W}), {"k": 1})
r = ts.remove_column("flux_err")
print("data columns", r.columns, " metadata columns", r.meta.columns)
print("find(colname='flux_err') still returns", len(r.meta.find(colname="flux_err").metadata), "entry")
if "flux_err" not in r.columns and "flux_err" in r.meta.columns:
    print("REPRODUCED")
