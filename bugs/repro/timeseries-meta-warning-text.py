"""TimeSeriesMetaData warns "No time range given" when a time range was given and only the column names are missing."""
import warnings

from sunpy.time import TimeRange
from sunpy.timeseries import TimeSeriesMetaData

with warnings.catch_warnings(record=True) as w:
    warnings.simplefilter("always")
    TimeSeriesMetaData(timerange=TimeRange("2020-01-01", "2020-01-02"))
msgs = [str(x.message) for x in w]
print(msgs)
if any(m.startswith("No time range given") for m in msgs):
    print("REPRODUCED")
