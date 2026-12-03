"""differential_rotation accepts any frame_time and silently treats every value but 'synodic' as sidereal."""
import warnings

warnings.simplefilter("ignore")
import astropy.units as u
from sunpy.sun.models import differential_rotation as d

a = d(1 * u.day, 0 * u.deg, frame_time="Synodic")
b = d(1 * u.day, 0 * u.deg, frame_time="sidereal")
c = d(1 * u.day, 0 * u.deg, frame_time="synodic")
print("Synodic:", a, " sidereal:", b, " synodic:", c)
if a == b and a != c:
    print("REPRODUCED")
