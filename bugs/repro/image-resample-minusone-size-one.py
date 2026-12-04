"""resample with minusone=True and a target size of 1 divides by zero: NaN for nearest and linear, 0 for spline."""
import warnings

warnings.simplefilter("ignore")
import numpy as np
from sunpy.image.resample import resample

a = np.arange(25, dtype=float).reshape(5, 5) + 1
out = {m: resample(a, (1, 3), m, minusone=True) for m in ("nearest", "linear", "spline")}
for k, v in out.items():
    print(k, v)
if np.isnan(out["linear"]).all() and np.isnan(out["nearest"]).all() and (out["spline"] == 0).all():
    print("REPRODUCED")
