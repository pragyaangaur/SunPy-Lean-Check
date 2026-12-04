"""The error for an unsupported interpolation order says the order "is one of the allowed orders"."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
from sunpy.image.transform import affine_transform

try:
    affine_transform(np.zeros((4, 4)), np.eye(2), order=9)
except ValueError as e:
    print(e)
    if "is one of the allowed orders" in str(e):
        print("REPRODUCED")
