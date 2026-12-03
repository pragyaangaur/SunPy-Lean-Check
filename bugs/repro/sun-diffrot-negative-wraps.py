"""differential_rotation returns a Longitude, so a negative or long duration gives a wrapped 'change in longitude'."""
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
from sunpy.sun.models import differential_rotation as d

neg = d(-1 * u.day, 0 * u.deg).deg
pos = d(1 * u.day, 0 * u.deg).deg
long_ = d(30 * u.day, 0 * u.deg).deg
print("-1 day:", neg, " +1 day:", pos, " 30 days:", long_)
if neg > 300 and long_ < 360:
    print("REPRODUCED")
