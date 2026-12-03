"""parse_time turns 24:00 at the end of a leap-second day into 23:59:60 of that day, not 00:00 of the next."""
import warnings

warnings.simplefilter("ignore")
from sunpy.time import parse_time

got = [parse_time(s).iso for s in ("2016-12-31 24:00:00", "2015-06-30T24:00:00", "2016/12/31 24:00")]
print(got)
if all(g.endswith("23:59:60.000") for g in got):
    print("REPRODUCED")
