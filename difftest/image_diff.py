"""Image difftest against real sunpy (image/resample.py, image/transform.py).

The interpolation is SciPy's, so the test captures what SciPy receives: `interpn` and `map_coordinates` are
replaced by stubs that record the sample coordinates, and the registered scipy rotation function by a stub that
records the matrix and shift `affine_transform` hands it. The order check runs the real registered wrapper.
"""
import warnings

warnings.simplefilter("ignore")
import numpy as np  # noqa: E402
import scipy  # noqa: E402
import sunpy.image.resample as R  # noqa: E402
import sunpy.image.transform as T  # noqa: E402
from harness import fbits, fstr, run  # noqa: E402

CAP = {}


def fake_interpn(old, orig, new, **kw):
    CAP["new"] = new
    return np.zeros(new.shape[:-1])


def fake_mapc(orig, coords):
    CAP["new"] = coords
    return np.zeros(coords.shape[1:])


R.scipy = type("S", (), {"interpolate": type("I", (), {"interpn": staticmethod(fake_interpn)}),
                         "ndimage": type("N", (), {"map_coordinates": staticmethod(fake_mapc)})})
REAL = T._rotation_registry["scipy"]


def fake_rot(image, matrix, shift, order, missing, clip):
    CAP["m"], CAP["s"] = matrix, shift
    return image


def gen(rng):
    op = rng.choice(["coords", "coords", "super", "affine", "affine", "order"])
    if op == "coords":
        n = rng.randrange(1, 12)
        d = float(rng.choice([rng.randrange(1, 12), rng.uniform(0.5, 12), 1.0]))
        center, m1 = rng.random() < 0.5, rng.random() < 0.3
        kind = rng.choice(["linear", "spline"])
        orig = np.zeros((n, 3))
        R.resample(orig, (d, 3.0), "linear" if kind == "linear" else "spline", center=center, minusone=m1)
        new = CAP["new"]
        xs = new[:, 0, 0] if kind == "linear" else new[0, :, 0]
        line = f"image_coords {kind} {fbits(n)} {fbits(d)} {fbits(0.5 if center else 0.0)} {fbits(1.0 if m1 else 0.0)}"
        return line, " ".join(fstr(x) for x in xs), f"coords-{kind}" + ("-m1d1" if m1 and d == 1.0 else "")
    if op == "super":
        h, w = rng.randrange(0, 9), rng.randrange(0, 9)
        d0, d1 = rng.randrange(0, 4), rng.randrange(1, 4)
        o0, o1 = rng.randrange(-3, 5), rng.randrange(0, 4)
        try:
            exp = " ".join(str(x) for x in R.reshape_image_to_4d_superpixel(np.zeros((h, w)), [d0, d1], [o0, o1]).shape)
            cls = "super-ok"
        except ZeroDivisionError:
            exp, cls = "ERR ZeroDivisionError", "super-zero"
        except ValueError:
            exp, cls = "ERR ValueError", "super-reshape"
        return f"image_super {h} {w} {d0} {d1} {o0} {o1}", exp, cls
    if op == "affine":
        th = rng.uniform(-np.pi, np.pi)
        m = np.array([[np.cos(th), -np.sin(th)], [np.sin(th), np.cos(th)]])
        if rng.random() < 0.3:
            m = m + np.array([[rng.uniform(-0.2, 0.2), 0], [0, rng.uniform(-0.2, 0.2)]])
        scale = rng.choice([1.0, 2.0, 0.5, rng.uniform(0.1, 3)])
        ny, nx = rng.randrange(1, 40), rng.randrange(1, 40)
        ctr = None if rng.random() < 0.5 else (rng.uniform(-5, 45), rng.uniform(-5, 45))
        rec = rng.random() < 0.5
        T._rotation_registry["scipy"] = T._rotation_method(function=fake_rot, allowed_orders=REAL.allowed_orders)
        try:
            T.affine_transform(np.zeros((ny, nx)), m, scale=scale, image_center=ctr, recenter=rec)
        finally:
            T._rotation_registry["scipy"] = REAL
        exp = " ".join(fstr(x) for x in [*CAP["m"].ravel(), *CAP["s"]])
        line = (f"image_affine {' '.join(fbits(x) for x in m.ravel())} {fbits(scale)} {ny} {nx} {int(rec)}"
                + ("" if ctr is None else f" {fbits(ctr[0])} {fbits(ctr[1])}"))
        return line, exp, "affine-" + ("center" if ctr else "default")
    order = rng.randrange(0, 9)
    try:
        T.affine_transform(np.zeros((3, 3)), np.eye(2), order=order)
        exp = "OK"
    except ValueError as e:
        exp = "ERR " + str(e)
    return f"image_order {order}", exp, "order-" + ("ok" if exp == "OK" else "err")


if __name__ == "__main__":
    run(gen, exe="spdiff_image")
