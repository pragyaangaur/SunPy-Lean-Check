/-!
# The Image area: a Lean model of `sunpy.image`

Core Lean only. Source files are under `vendor/sunpy/sunpy/image/`.

## What is modelled

* `resample.py:101-111` the sample coordinates of `_resample_nearest_linear` along one axis: the old grid
  `arange(n) + offset`, the scale `(n - m1) / (d - m1)` and the new grid `(arange(d) + offset) * scale`.
* `resample.py:120-134` the coordinates of `_resample_spline` along one axis: `(k + offset) * delta - offset`.
* `resample.py:200-205` the shape of `reshape_image_to_4d_superpixel`.
* `transform.py:96-112` the matrix and shift that `affine_transform` hands to the rotation function, and
  `transform.py:186-188` the order check with its message.

## What is left out, and why

The interpolation itself (`scipy.interpolate.interpn`, `scipy.ndimage.map_coordinates`, the spline prefilter) and
the NaN expansion by convolution are SciPy code. The difftest captures the coordinates SciPy receives.
-/

namespace SunpyLean.Image

/-- `np.arange(d)` for a float `d > 0`: `ceil d` values. -/
def arange (d : Float) : List Float :=
  (List.range (d.ceil.toUInt64.toNat)).map Float.ofNat

/-- `(n - m1) / (d - m1)`, with `n` the old size and `m1` 0 or 1. -/
def scaleOf (n d m1 : Float) : Float := (n - m1) / (d - m1)

/-- New sample positions of the linear and nearest methods along one axis. -/
def linearCoords (n d offset m1 : Float) : List Float :=
  let s := scaleOf n d m1
  (arange d).map fun k => (k + offset) * s

/-- New sample positions of the spline method along one axis (`mgrid` then in-place `+=`, `*=`, `-=`). -/
def splineCoords (n d offset m1 : Float) : List Float :=
  let s := scaleOf n d m1
  (arange d).map fun k => (k + offset) * s - offset

/-- `reshape_image_to_4d_superpixel` shape `(na, d0, nb, d1)`; `none` is the `ValueError` of `reshape` when the
slice holds a different number of elements (a negative offset). -/
def superShape (h w d0 d1 o0 o1 : Int) : Option (Int × Int × Int × Int) :=
  let na := (h - o0) / d0
  let nb := (w - o1) / d1
  -- Python `slice(o, o + k)` on a length `n`: negative bounds count from the end, then both are clamped
  let norm (n i : Int) : Int := if i < 0 then max (i + n) 0 else min i n
  let len (n o k : Int) : Int := max (norm n (o + k) - norm n o) 0
  -- `reshape` checks only the total size, and one negative dimension (any negative, in NumPy 2.5) is inferred from it
  let total := len h o0 (na * d0) * len w o1 (nb * d1)
  let dims := [na, d0, nb, d1]
  let negs := dims.filter (· < 0)
  if negs.isEmpty then
    if total == na * d0 * nb * d1 then some (na, d0, nb, d1) else none
  else if negs.length == 1 then
    let known := (dims.filter (· ≥ 0)).foldl (· * ·) 1
    if known == 0 || total % known != 0 then none
    else
      let f (x : Int) := if x < 0 then total / known else x
      some (f na, f d0, f nb, f d1)
  else none

/-- `affine_transform`: `rmatrix / scale`, the array centre `(shape[::-1] - 1) / 2`, and
`shift = image_center - rmatrix @ rot_center`. Returns `(m00, m01, m10, m11, shift_x, shift_y)`. -/
def affineShift (m00 m01 m10 m11 scale : Float) (ny nx : Nat) (center : Option (Float × Float)) (recenter : Bool) :
    Float × Float × Float × Float × Float × Float :=
  let a := m00 / scale
  let b := m01 / scale
  let c := m10 / scale
  let d := m11 / scale
  let ac : Float × Float := ((Float.ofNat nx - 1.0) / 2.0, (Float.ofNat ny - 1.0) / 2.0)
  let ic := center.getD ac
  let rc := if recenter then ac else ic
  let dx := a * rc.1 + b * rc.2
  let dy := c * rc.1 + d * rc.2
  (a, b, c, d, ic.1 - dx, ic.2 - dy)

def allowedOrders : List Nat := [0, 1, 2, 3, 4, 5]

/-- The order check of the registered `scipy` rotation function, with its message. -/
def checkOrder (order : Nat) : Except String Unit :=
  if allowedOrders.contains order then .ok ()
  else .error s!"{order} is one of the allowed orders for method 'scipy': \{0, 1, 2, 3, 4, 5}"

end SunpyLean.Image
