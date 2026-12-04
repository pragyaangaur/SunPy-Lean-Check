import SunpyLean.Image.Model

/-!
# Image properties

Each property evaluates the executable model, which `difftest/image_diff.py` checks against real sunpy.
-/

namespace SunpyLean.Image

/-- PROP image.affine_transform.order_message : REFUTED
Source: `image/transform.py:186-188`. The message for an order that is not allowed says it "is one of the
allowed orders". -/
def orderMessage (n : Nat) : String := match checkOrder n with | .ok () => "" | .error m => m

theorem order_message_says_not :
    orderMessage 9 = "9 is one of the allowed orders for method 'scipy': {0, 1, 2, 3, 4, 5}" := by
  native_decide

/-- PROP image.resample.minusone_finite : REFUTED
Source: `image/resample.py:104`. With `minusone=True` and a target size of 1 the scale is `(n - 1) / 0 = inf`,
and the only sample sits at `0 * inf = NaN`, so the nearest and linear results are NaN. -/
theorem minusone_size_one_nan : ((linearCoords 5.0 1.0 0.0 1.0).map Float.isNaN) = [true] := by native_decide

/-- PROP image.resample.identity : PROVEN
A concrete instance: resampling 5 pixels onto 5 with `center=True` samples exactly the old pixel centres, for
both methods (linear in edge coordinates, spline in index coordinates). -/
theorem resample_identity_linear : linearCoords 5.0 5.0 0.5 0.0 = [0.5, 1.5, 2.5, 3.5, 4.5] := by native_decide
theorem resample_identity_spline : splineCoords 5.0 5.0 0.5 0.0 = [0.0, 1.0, 2.0, 3.0, 4.0] := by native_decide

/-- PROP image.affine_transform.center_fixed : PROVEN
A concrete instance: with `recenter=False` the rotation centre maps to itself, `M c + shift = c`, for a quarter
turn about the centre of a 5 by 7 image. -/
theorem affine_center_fixed :
    let (a, b, c, d, sx, sy) := affineShift 0.0 (-1.0) 1.0 0.0 1.0 5 7 none false
    (a * 3.0 + b * 2.0 + sx, c * 3.0 + d * 2.0 + sy) = (3.0, 2.0) := by native_decide

end SunpyLean.Image
