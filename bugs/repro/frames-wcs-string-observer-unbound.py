"""celestial_frame_to_wcs raises UnboundLocalError for a frame whose observer is still a string."""
import warnings

warnings.simplefilter("ignore")
from astropy.wcs.utils import celestial_frame_to_wcs
from sunpy.coordinates import frames

f = frames.Helioprojective(observer="earth")  # no obstime, so the observer stays the string 'earth'
print("observer:", repr(f.observer))
try:
    celestial_frame_to_wcs(f)
except UnboundLocalError as e:
    print("UnboundLocalError:", e)
    print("REPRODUCED")
