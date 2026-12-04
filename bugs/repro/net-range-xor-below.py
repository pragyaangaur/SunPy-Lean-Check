"""Range.__xor__ should give the part of the left range outside the right one, but a right range wholly below it widens the result."""
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
from sunpy.net import attrs as a
from sunpy.net.attr import Range

r = Range(20, 30) ^ Range(0, 10)
w = a.Wavelength(20 * u.AA, 30 * u.AA) ^ a.Wavelength(0 * u.AA, 10 * u.AA)
t = a.Time("2020-01-01", "2020-01-10") ^ a.Time("2019-01-01", "2019-01-05")
print((r.min, r.max), w, t)
if (r.min, r.max) == (10, 30) and w.min == 10 * u.AA and t.start.iso.startswith("2019-01-05"):
    print("REPRODUCED")
