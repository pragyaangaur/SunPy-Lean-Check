/-!
# Map: the executable model

Core Lean only (`Float`, `Int`, `String`, `List`). Everything is checked bit for bit against real
sunpy by `difftest/map_*_diff.py`; the operations are `map_*` in `Diff.lean`.

## What is modelled

* `sunpy/map/maputils.py`: `_bresenham` (:447), `_intersected_pixels` (:486) and the loop of
  `pixelate_coord_path` (:519), whose `world_to_pixel` and `pixel_to_world` calls are stubbed in the
  difftest (the real function runs, with a stub map that returns the given pixel arrays).
* `sunpy/map/mixins/mapmeta.py`: `_validate_meta` (:796, unit part), `spatial_units` (:656), `scale`
  (:634), `reference_pixel` (:621), `rotation_matrix` (:665) with `_pc_matrix` and
  `_rotation_matrix_from_crota`, including what astropy does to a `Quantity` ratio of two different
  angular units, and the date logic: `_get_date` (:98), `date_average` (:145), `_date_obs` (:162),
  `reference_date` (:170) and `date` (:221), for the plain ISO and JSOC time formats.
* `sunpy/map/mapbase.py`: the index and metadata arithmetic of `submap` (:1163), `superpixel` (:1407)
  and `resample` (:897), for pixel-unit inputs.
* `sunpy/map/header_helper.py`: the arithmetic of `make_fitswcs_header` (:15): reference pixel to FITS,
  scale conversion, `crval`, `lonpole`, the PC matrix from a rotation angle, and the instrument keys.
* `sunpy/map/mapsequence.py`: sorting and slicing (:62-:100). `sunpy/map/compositemap.py`: the list
  bookkeeping of `add_map`, `remove_map`, `set_zorder` and `set_alpha`.
* `sunpy/map/sources`: the overrides that change metadata arithmetic: `HMISynopticMap.scale` and
  `MDISynopticMap.scale` (sdo.py:268, soho.py), `LASCOMap.rotation_matrix` and `.date`,
  `MDIMap._date_obs`.

## What is left out, and why

* Everything that needs an astropy WCS or a coordinate transform (`wcs`, `observer_coordinate`,
  `coordinate_frame`, `submap` with a `SkyCoord`, `contains_coordinate`, `coordinate_is_on_solar_disk`).
  The arithmetic around them is modelled; the transform itself belongs to the Frames area.
* `rotate`, `reproject_to`, plotting, `find_contours`, `_parse_fits_unit` (unit parsing of arbitrary
  strings), time strings beyond ISO and JSOC forms, leap seconds (dates in the tests are after 2017),
  the data part of `resample` (SciPy; the test runs the real call and reads back the shape).
* Python ints in metadata: values are floats here. NumPy `NaN` payloads are all printed `nan`.

Float operations are done in the same order as the Python source. An `Except Err` carries the Python
exception class as `tag`, rendered `ERR <Class>`.
-/

namespace SunpyLean.Map

/-- The Python exception class an operation raised. -/
inductive Err
  /-- `KeyError`: a metadata key that the code indexes directly is missing. -/
  | keyError
  /-- `ValueError`. -/
  | valueError
  /-- `TypeError`. -/
  | typeError
  /-- `OverflowError`: Python `float ** 2` overflowing (NumPy would give `inf`). -/
  | overflowError
  /-- `ZeroDivisionError`. -/
  | zeroDivision
  /-- `IndexError`. -/
  | indexError
  /-- `UnitConversionError` (astropy). -/
  | unitConversion
  /-- `MapMetaValidationError` (sunpy). -/
  | metaValidation
  /-- `OutOfRangeAlphaValue` (sunpy `CompositeMap`). -/
  | outOfRangeAlpha
  deriving DecidableEq, Repr

def Err.tag : Err → String
  | .keyError => "KeyError"
  | .valueError => "ValueError"
  | .typeError => "TypeError"
  | .overflowError => "OverflowError"
  | .zeroDivision => "ZeroDivisionError"
  | .indexError => "IndexError"
  | .unitConversion => "UnitConversionError"
  | .metaValidation => "MapMetaValidationError"
  | .outOfRangeAlpha => "OutOfRangeAlphaValue"

def Err.render (e : Err) : String := "ERR " ++ e.tag

/-! ## Float helpers -/

/-- `np.rint`: round half to even. -/
def rint (x : Float) : Float :=
  let f := x.floor
  let d := x - f
  if d < 0.5 then f
  else if d > 0.5 then f + 1
  else if (f / 2).floor * 2 == f then f else f + 1

/-- Python `x ** 2` on a Python float: `OverflowError` when a finite `x` overflows. -/
def pySq (x : Float) : Except Err Float :=
  let r := x * x
  if r.isInf && !x.isInf then .error .overflowError else .ok r

/-- `np.sign` of a float (`nan` stays `nan`). -/
def sign (x : Float) : Float :=
  if x.isNaN then x else if x > 0 then 1 else if x < 0 then -1 else 0

/-- The integer value of a float that holds an integer (callers keep it within 2^62). -/
def toInt (x : Float) : Int := x.toInt64.toInt

/-! ## `maputils._bresenham` (maputils.py:447) -/

/-- The loop of `_bresenham` with a step budget (it needs at most `max dx dy` steps). -/
def bresLoop (x2 y2 dx dy sx sy : Int) : Nat → Int → Int → Int → List (Int × Int) → List (Int × Int)
  | 0, _, _, _, acc => acc
  | fuel + 1, err, x, y, acc =>
    let acc := acc ++ [(x, y)]
    if x == x2 && y == y2 then acc
    else
      let e2 := 2 * err
      let (err, x) := if e2 > -dy then (err - dy, x + sx) else (err, x)
      let (err, y) := if e2 < dx then (err + dx, y + sy) else (err, y)
      bresLoop x2 y2 dx dy sx sy fuel err x y acc

/-- `_bresenham(x1, y1, x2, y2)` for integer arguments. -/
def bresenham (x1 y1 x2 y2 : Int) : List (Int × Int) :=
  let dx := (x2 - x1).natAbs
  let dy := (y2 - y1).natAbs
  let sx : Int := if x1 < x2 then 1 else -1
  let sy : Int := if y1 < y2 then 1 else -1
  bresLoop x2 y2 dx dy sx sy (dx + dy + 2) (dx - dy) x1 y1 []

/-! ## `maputils._intersected_pixels` (maputils.py:486) -/

/-- The pixels `_intersected_pixels` returns, as integers (the Python result is a float array holding
integers). `x1 y1 x2 y2` must be finite. -/
def intersected (x1 y1 x2 y2 : Float) : List (Int × Int) :=
  let dx := x2 - x1
  let dy := y2 - y1
  let dr := Float.sqrt (dx * dx + dy * dy)
  let ix1 := toInt (rint x1)
  let iy1 := toInt (rint y1)
  let ix2 := toInt (rint x2)
  let iy2 := toInt (rint y2)
  let nx := (ix2 - ix1).natAbs + 1
  let ny := (iy2 - iy1).natAbs + 1
  let threshold := 0.5 * (dx.abs + dy.abs) / dr
  let sx := sign dx
  let sy := sign dy
  (List.range nx).flatMap fun i =>
    (List.range ny).filterMap fun j =>
      let x := Float.ofNat i * sx + Float.ofInt ix1
      let y := Float.ofNat j * sy + Float.ofInt iy1
      let distance := (dy * (x - x1) - dx * (y - y1)).abs / dr
      if distance ≤ threshold then some (toInt x, toInt y) else none

/-! ## The loop of `pixelate_coord_path` (maputils.py:519) -/

/-- Pixel list of `pixelate_coord_path` once `world_to_pixel` has produced `pts`. `bres` is the flag. -/
def pixelate (pts : List (Float × Float)) (bres : Bool) : Except Err (List (Int × Int)) :=
  if pts.length < 2 then .error .valueError
  else
    let segs := (pts.zip pts.tail).zipIdx
    .ok (segs.foldl (fun acc ((a, b), i) =>
      let this :=
        if bres then
          bresenham (toInt (rint a.1)) (toInt (rint a.2)) (toInt (rint b.1)) (toInt (rint b.2))
        else intersected a.1 a.2 b.1 b.2
      acc ++ (if i > 0 then this.drop 1 else this)) [])

end SunpyLean.Map
