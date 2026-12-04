"""TimeSeries.truncate leaves a metadata range untruncated when it starts exactly at the end of the new range
(or ends exactly at its start)."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
import astropy.units as u
from astropy.table import QTable
from astropy.time import Time, TimeDelta
from sunpy.timeseries import TimeSeries


def series(t0, name):
    t = Time(t0) + TimeDelta(np.arange(10) * 60, format="sec")
    return TimeSeries(QTable({"time": t, "flux": np.arange(10.0) * u.W}), {"source": name})


a = series("2020-01-01 00:00", "A")   # 00:00 to 00:09
b = series("2020-01-01 00:10", "B")   # 00:10 to 00:19
ab = a.concatenate(b)
x = ab.truncate("2020-01-01 00:00", "2020-01-01 00:10")
print("data ends", x.time_range.end.iso)
for tr, cols, meta in x.meta.metadata:
    print(meta["source"], tr.start.iso, "to", tr.end.iso)
ends = [tr.end for tr, _, _ in x.meta.metadata]
if max(ends) > x.time_range.end:
    print("REPRODUCED")
