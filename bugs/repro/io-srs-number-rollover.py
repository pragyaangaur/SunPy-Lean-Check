"""read_srs adds 10000 to every region number in reports issued after 2002-06-15, so regions numbered before the rollover become 199xx."""
import os
import warnings

warnings.simplefilter("ignore")
import sunpy
from sunpy.io.special import srs

path = os.path.join(os.path.dirname(sunpy.__file__), "data", "test", "SRS", "20020624SRS.txt")
t = srs.read_srs(path)
nums = sorted(int(n) for n in t["Number"])
print(nums)
# The file lists region 9997 (section IA) and 9973, 9975, 9978 (section II), all numbered before 10000.
if 19997 in nums and 19973 in nums and 10001 in nums:
    print("REPRODUCED")
