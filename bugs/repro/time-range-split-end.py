"""TimeRange.split adds dt / n n times, so the last piece almost never ends at the end of the range."""
import warnings

warnings.simplefilter("ignore")
from sunpy.time import TimeRange

tr = TimeRange("2020-01-01 00:00", "2020-01-01 00:00:01")
bad = [n for n in range(1, 200) if tr.split(n)[-1].end != tr.end]
print(len(bad), "of 199 values of n; n = 3 is off by", (tr.split(3)[-1].end - tr.end).to("ns"))
if len(bad) > 150:
    print("REPRODUCED")
