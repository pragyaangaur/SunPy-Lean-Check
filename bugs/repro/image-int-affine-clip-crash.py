"""affine_transform crashes on an integer image with a finite `missing` and the default clip=True,
and with the default missing=nan it silently fills the missing pixels with 0."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
from sunpy.image.transform import affine_transform

r = np.array([[0.8, -0.6], [0.6, 0.8]])
img = np.arange(100, dtype=np.int32).reshape(10, 10)
crashed = False
try:
    affine_transform(img, r, missing=0.0)
except TypeError as e:  # numpy's UFuncTypeError
    print("missing=0.0:", type(e).__name__, str(e)[:90])
    crashed = True
out = affine_transform(img, r)
print("default missing=nan: dtype", out.dtype, "corner", out[0, 0], "(no NaN is possible in int32)")
if crashed and out.dtype == np.int32:
    print("REPRODUCED")
