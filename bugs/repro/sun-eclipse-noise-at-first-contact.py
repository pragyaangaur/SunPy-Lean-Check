"""Near first contact eclipse_amount is rounding noise of about 1e-3 percent and is not monotone in the separation."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
import astropy.units as u
from astropy.coordinates import SkyCoord
import sunpy.coordinates.sun as sun
from sunpy.coordinates import HeliographicStonyhurst

T = "2024-04-08 18:00"
OBS = SkyCoord(0 * u.deg, 0 * u.deg, 1 * u.AU, frame=HeliographicStonyhurst, obstime=T)
state = {"lon": 0.0}


def fake_moon(body, time, observer=None, quiet=False):
    # The Moon on the Sun-observer line, 384400 km from the observer, turned by `lon` about the observer.
    return SkyCoord(state["lon"] * u.deg, 0 * u.deg, 1 * u.AU - 384400 * u.km,
                    frame=HeliographicStonyhurst, obstime=time)


sun.get_body_heliographic_stonyhurst = fake_moon


def amount(lon):
    state["lon"] = lon
    return sun.eclipse_amount(OBS).value


# bisect the longitude of first contact, where the amount goes from > 0 to 0
lo, hi = 0.0, 1.0
for _ in range(200):
    mid = 0.5 * (lo + hi)
    if mid in (lo, hi):
        break
    if amount(mid) > 0:
        lo = mid
    else:
        hi = mid
a7, a9, a15 = amount(lo - 1e-7), amount(lo - 1e-9), amount(lo)
print("contact at lon", repr(hi), "deg")
print("1e-7 deg inside:", a7, "percent")
print("1e-9 deg inside:", a9, "percent (closer to contact, yet larger)")
print("last double inside:", a15, "percent; the exact overlap there is below 1e-10 percent")
if a9 > a7 and a15 > 1e-4:
    print("REPRODUCED")
