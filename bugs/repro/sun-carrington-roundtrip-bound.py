"""The documented round trip error of carrington_rotation_time (< 0.11 s) is exceeded for early rotations."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
from sunpy.coordinates.sun import carrington_rotation_number, carrington_rotation_time

cr = np.array([8.667512753552685, 22.0, 62.0, 129.0])
err = np.abs(carrington_rotation_number(carrington_rotation_time(cr)) - cr) * 27.2753 * 86400
print("round trip error in seconds:", err)
if (err > 0.11).all():
    print("REPRODUCED")
