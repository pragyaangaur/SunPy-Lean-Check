"""TimeRange.get_dates returns 23:59:60 and 23:59:59 instead of midnights once the range crosses a leap second."""
import warnings

warnings.simplefilter("ignore")
from sunpy.time import TimeRange

dates = [d.iso for d in TimeRange("2016-12-30 12:00", "2017-01-03 12:00").get_dates()]
print(dates)
if dates[2] == "2016-12-31 23:59:60.000" and dates[3] == "2017-01-01 23:59:59.000":
    print("REPRODUCED")
