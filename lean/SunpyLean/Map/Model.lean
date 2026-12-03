import SunpyLean.Map.Libm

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

/-- Python `x ** 2` on a Python float: libm `pow(x, 2.0)` (which is not always `x * x` on macOS, one ulp
apart), and `OverflowError` when a finite `x` overflows (NumPy would give `inf`). -/
def pySq (x : Float) : Except Err Float :=
  let r := Float.pow x 2.0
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


/-! ## Units and the metadata of a map -/

/-- The units that appear in `CUNITi` values of the tests (`mapmeta.py:656`). -/
inductive AU
  | arcsec | arcmin | deg | rad | mas | pix | dimless | metre | km | sec | atto
  deriving DecidableEq, Repr

/-- `u.Unit(s.lower())` for the unit strings of the tests; `none` is a `ValueError`. -/
def parseUnit (s : String) : Option AU :=
  match s.toLower with
  | "arcsec" | "arcsecond" => some .arcsec
  | "arcmin" | "arcminute" => some .arcmin
  | "deg" | "degree" => some .deg
  | "rad" | "radian" => some .rad
  | "mas" => some .mas
  | "pix" | "pixel" => some .pix
  | "" => some .dimless
  | "m" => some .metre
  | "km" => some .km
  | "s" => some .sec
  | "as" => some .atto
  | _ => none

/-- `str(unit)`. -/
def AU.name : AU → String
  | .arcsec => "arcsec" | .arcmin => "arcmin" | .deg => "deg" | .rad => "rad" | .mas => "mas"
  | .pix => "pix" | .dimless => "" | .metre => "m" | .km => "km" | .sec => "s" | .atto => "as"

/-- Angular units, those equivalent to `arcsec`. -/
def AU.isAngular : AU → Bool
  | .arcsec | .arcmin | .deg | .rad | .mas => true
  | _ => false

/-- The scale of an angular unit in radians, `unit.decompose().scale` (the bit patterns are astropy's). -/
def AU.sc : AU → Float
  | .arcsec => Float.ofBits 0x3ed455a5b2ff8f9d
  | .arcmin => Float.ofBits 0x3f33104b57cf96a3
  | .deg => Float.ofBits 0x3f91df46a2529d39
  | .mas => Float.ofBits 0x3e34d295322c9b41
  | _ => 1.0

/-- `Quantity(v, a).to_value(b)` for angular `a` and `b`: astropy multiplies by `scale_a / scale_b`. -/
def convTo (a b : AU) (v : Float) : Float := if a == b then v else v * (a.sc / b.sc)

/-- `float(Quantity(v, a / b))` for angular `a` and `b`: astropy converts the composite unit `a/b` to
dimensionless with the factor `scale_a * (1 / scale_b)`. When `a == b` the unit is already dimensionless. -/
def dimless (a b : AU) (v : Float) : Float := if a == b then v else v * (a.sc * (1 / b.sc))

/-- The metadata keys the map properties read. `none` means the key is absent from the `MetaDict`. -/
structure Hdr where
  cdelt1 : Option Float := none
  cdelt2 : Option Float := none
  cd11 : Option Float := none
  cd12 : Option Float := none
  cd21 : Option Float := none
  cd22 : Option Float := none
  pc11 : Option Float := none
  pc12 : Option Float := none
  pc21 : Option Float := none
  pc22 : Option Float := none
  crota2 : Option Float := none
  crpix1 : Option Float := none
  crpix2 : Option Float := none
  naxis1 : Option Float := none
  naxis2 : Option Float := none
  /-- `spatial_units` of the map, valid angular units once the map is constructed. -/
  u1 : AU := .arcsec
  u2 : AU := .arcsec
  deriving Repr

def need (x : Option Float) : Except Err Float := match x with | some v => .ok v | none => .error .keyError

/-- `_validate_meta` (`mapmeta.py:796`), the unit part, on the raw `CUNIT1`, `CUNIT2` strings.
Both units are parsed first (`spatial_units`), so a bad second unit raises `ValueError` before a
missing first one raises `MapMetaValidationError`. -/
def validate (c1 c2 : Option String) : Except Err (AU × AU) := do
  let p (c : Option String) : Except Err (Option AU) := match c with
    | none => .ok none
    | some s => match parseUnit s with | some u => .ok (some u) | none => .error .valueError
  let a ← p c1
  let b ← p c2
  match a, b with
  | some a, some b => if a.isAngular && b.isAngular then .ok (a, b) else .error .metaValidation
  | _, _ => .error .metaValidation

/-- `reference_pixel` (`mapmeta.py:621`), zero-based. `ny nx` is the data shape. -/
def referencePixel (h : Hdr) (ny nx : Nat) : Float × Float :=
  let n1 := h.naxis1.getD (Float.ofNat nx)
  let n2 := h.naxis2.getD (Float.ofNat ny)
  (h.crpix1.getD ((n1 + 1) / 2.0) - 1, h.crpix2.getD ((n2 + 1) / 2.0) - 1)

/-- `scale` (`mapmeta.py:634`): the two numbers (`cdelt1`, `cdelt2`); the units are `h.u1 / pix`, `h.u2 / pix`. -/
def scaleVals (h : Hdr) : Except Err (Float × Float) :=
  if h.cd11.isSome && h.cdelt1.isNone && h.cdelt2.isNone then do
    let a ← pySq (← need h.cd11)
    let b ← pySq (← need h.cd12)
    let c ← pySq (← need h.cd21)
    let d ← pySq (← need h.cd22)
    -- Python computes cdelt1 completely before it reads the keys of cdelt2
    pure (Float.sqrt (a + b), Float.sqrt (c + d))
  else pure (h.cdelt1.getD 1.0, h.cdelt2.getD 1.0)

/-- `rotation_matrix` (`mapmeta.py:665`) as `(m00, m01, m10, m11)`. -/
def rotationMatrix (h : Hdr) : Except Err (Float × Float × Float × Float) :=
  if h.pc11.isSome || h.pc12.isSome || h.pc21.isSome || h.pc22.isSome then
    .ok (h.pc11.getD 1, h.pc12.getD 0, h.pc21.getD 0, h.pc22.getD 1)
  else if h.cd11.isSome || h.cd12.isSome || h.cd21.isSome || h.cd22.isSome then do
    let (v1, v2) ← scaleVals h
    -- `u.Quantity(self.scale).value` converts the second scale to the unit of the first
    let v2 := convTo h.u2 h.u1 v2
    let cd := fun (x : Option Float) => x.getD 0
    .ok (cd h.cd11 / v1, cd h.cd12 / v1, cd h.cd21 / v2, cd h.cd22 / v2)
  else do
    -- `_rotation_matrix_from_crota`: `lam = scale[1] / scale[0]` is a Quantity of unit `u2 / u1`
    let (v1, v2) ← scaleVals h
    let lam := v2 / v1
    let p := h.crota2.getD 0 * (Float.ofBits 0x3f91df46a2529d39)
    let s := sinNI p
    pure (cosNI p, dimless h.u2 h.u1 ((-1 * lam) * s), dimless h.u1 h.u2 ((1 / lam) * s), cosNI p)


/-! ## Index and metadata arithmetic of `superpixel`, `resample` and `submap` (mapbase.py) -/

/-- The data shape and header after an operation: `(rows, cols)` and the new keys. -/
structure Out where
  rows : Nat
  cols : Nat
  hdr : Hdr
  deriving Repr

/-- The metadata update shared by `superpixel` (mapbase.py:1485-1493) and `resample` (:951-957):
`cdelt1`, `cd1_1`, `cd2_1` are multiplied by `fx`, `cdelt2`, `cd1_2`, `cd2_2` by `fy`, and, when `pc1_1`
is present, `pc1_2` by `fy / fx` and `pc2_1` by `fx / fy` (`KeyError` when one of them is absent). -/
def scaleMeta (h : Hdr) (fx fy : Float) : Except Err Hdr := do
  let mul (f : Float) (x : Option Float) := x.map (· * f)
  let h := { h with cdelt1 := mul fx h.cdelt1, cd11 := mul fx h.cd11, cd21 := mul fx h.cd21,
                    cdelt2 := mul fy h.cdelt2, cd12 := mul fy h.cd12, cd22 := mul fy h.cd22 }
  if h.pc11.isSome then
    let a ← need h.pc12
    let b ← need h.pc21
    pure { h with pc12 := some (a * (fy / fx)), pc21 := some (b * (fx / fy)) }
  else pure h

/-- Python `int(x)` on a float: truncation toward zero; `nan` is a `ValueError`, `inf` an `OverflowError`. -/
def pyInt (x : Float) : Except Err Int :=
  if x.isNaN then .error .valueError
  else if x.isInf then .error .overflowError
  else .ok (toInt (if x < 0 then x.ceil else x.floor))

/-- `GenericMap.superpixel` (mapbase.py:1407) with pixel units, for non-negative integer dimensions and
offsets not beyond the array. `(dx, dy)` are the dimensions, `(ox, oy)` the offset, `ny nx` the data shape. -/
def superpixel (h : Hdr) (ny nx : Nat) (dx dy ox oy : Float) : Except Err Out := do
  if ox < 0 || oy < 0 then throw .valueError
  let dxi ← pyInt dx
  let dyi ← pyInt dy
  let oxi ← pyInt ox
  let oyi ← pyInt oy
  -- `reshape_image_to_4d_superpixel`: `na = floor((H - oy) / dy)` divides first by `dy`, then `dx`
  if dyi == 0 then throw .zeroDivision
  if dxi == 0 then throw .zeroDivision
  let na := ((Int.ofNat ny - oyi) / dyi).toNat
  let nb := ((Int.ofNat nx - oxi) / dxi).toNat
  let h' ← scaleMeta h (Float.ofInt dxi) (Float.ofInt dyi)
  let (rx, ry) := referencePixel h ny nx
  pure ⟨na, nb, { h' with
    crpix1 := some (((rx + 0.5 - Float.ofInt oxi) / Float.ofInt dxi) + 0.5)
    crpix2 := some (((ry + 0.5 - Float.ofInt oyi) / Float.ofInt dyi) + 0.5)
    naxis1 := some (Float.ofNat nb), naxis2 := some (Float.ofNat na) }⟩

/-- `GenericMap.resample` (mapbase.py:897) metadata, `dx dy` positive. The new array has
`len(np.arange(d)) = ceil d` samples along an axis, and the scale factor uses `d` itself. -/
def resample (h : Hdr) (ny nx : Nat) (dx dy : Float) : Except Err Out := do
  let sfx := Float.ofNat nx / dx
  let sfy := Float.ofNat ny / dy
  let h' ← scaleMeta h sfx sfy
  let (rx, ry) := referencePixel h ny nx
  let cols := (toInt dx.ceil).toNat
  let rows := (toInt dy.ceil).toNat
  pure ⟨rows, cols, { h' with
    crpix1 := some ((rx + 0.5) / sfx + 0.5), crpix2 := some ((ry + 0.5) / sfy + 0.5)
    naxis1 := some (Float.ofNat cols), naxis2 := some (Float.ofNat rows) }⟩

/-- How `submap` is called with pixel quantities. -/
inductive SubIn
  /-- `bottom_left` and `top_right`. -/
  | corners (tx ty : Float)
  /-- `bottom_left`, `width` and `height`. -/
  | size (w h : Float)
  /-- Any other combination of arguments, a `ValueError`. -/
  | other
  deriving Repr

/-- `min` and `max` of two floats that are not `nan`. -/
def fmin (a b : Float) : Float := if b < a then b else a

/-- See `fmin`. -/
def fmax (a b : Float) : Float := if b > a then b else a

/-- `np.clip(x, 0, hi)` for a float that is not `nan`. -/
def clip0 (x hi : Float) : Float := if x < 0 then 0 else if x > hi then hi else x

/-- `GenericMap.submap` (mapbase.py:1163) with pixel quantities. -/
def submap (h : Hdr) (ny nx : Nat) (bx by_ : Float) (inp : SubIn) : Except Err Out := do
  match inp with
  | .other => throw .valueError
  | _ => pure ()
  let (tx, ty) := match inp with
    | .corners a b => (a, b)
    | .size w hh => (bx + w, by_ + hh)
    | .other => (0, 0)
  if bx.isNaN || by_.isNaN || tx.isNaN || ty.isNaN then throw .valueError
  let left := Float.floor (fmin bx tx + 0.5)
  let right := Float.ceil (fmax bx tx - 0.5) + 1
  let bottom := Float.floor (fmin by_ ty + 0.5)
  let top := Float.ceil (fmax by_ ty - 0.5) + 1
  let bottom := toInt (clip0 bottom (Float.ofNat ny))
  let top := toInt (clip0 top (Float.ofNat ny))
  let left := toInt (clip0 left (Float.ofNat nx))
  let right := toInt (clip0 right (Float.ofNat nx))
  let rows := (top - bottom).toNat
  let cols := (right - left).toNat
  let (rx, ry) := referencePixel h ny nx
  pure ⟨rows, cols, { h with
    crpix1 := some (rx + 1 - Float.ofInt left), crpix2 := some (ry + 1 - Float.ofInt bottom)
    naxis1 := some (Float.ofNat cols), naxis2 := some (Float.ofNat rows) }⟩


/-! ## Dates (mapmeta.py:98-257) -/

/-- Days since 1970-01-01 of a proleptic Gregorian date (Hinnant's algorithm). -/
def daysFromCivil (y : Int) (m d : Nat) : Int :=
  let y := if m ≤ 2 then y - 1 else y
  let era := (if y ≥ 0 then y else y - 399) / 400
  let yoe := y - era * 400
  let mp : Int := if m > 2 then m - 3 else m + 9
  let doy := (153 * mp + 2) / 5 + d - 1
  let doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468

/-- The inverse of `daysFromCivil`. -/
def civilFromDays (z : Int) : Int × Nat × Nat :=
  let z := z + 719468
  let era := (if z ≥ 0 then z else z - 146096) / 146097
  let doe := z - era * 146097
  let yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y := yoe + era * 400
  let doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp := (5 * doy + 2) / 153
  let d := doy - (153 * mp + 2) / 5 + 1
  let m : Int := if mp < 10 then mp + 3 else mp - 9
  ((if m ≤ 2 then y + 1 else y), m.toNat, d.toNat)

def isLeap (y : Int) : Bool := y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)

def daysInMonth (y : Int) (m : Nat) : Nat :=
  match m with
  | 2 => if isLeap y then 29 else 28
  | 4 | 6 | 9 | 11 => 30
  | _ => 31

/-- An instant: the time scale (`"utc"`, `"tai"`, `"tt"`) and milliseconds since 1970-01-01 in that scale. -/
structure Inst where
  scale : String
  ms : Int
  deriving DecidableEq, Repr

private def digitsN (n : Nat) (l : List Char) : Option (Nat × List Char) :=
  let ds := l.take n
  if ds.length == n && ds.all Char.isDigit then
    some (ds.foldl (fun a c => a * 10 + (c.toNat - '0'.toNat)) 0, l.drop n)
  else none

private def expect (c : Char) : List Char → Option (List Char)
  | x :: r => if x == c then some r else none
  | [] => none

/-- `.f`, one to three digits, as milliseconds (the tests use at most three digits). -/
private def fracMs : List Char → Option (Nat × List Char)
  | '.' :: r =>
    let ds := r.takeWhile Char.isDigit
    if ds.length == 0 || ds.length > 3 then none
    else
      let v := ds.foldl (fun a c => a * 10 + (c.toNat - '0'.toNat)) 0
      some (v * (10 ^ (3 - ds.length)), r.drop ds.length)
  | l => some (0, l)

/-- A calendar date and a time of day to milliseconds, `none` for an impossible date. -/
private def toMs (y m d hh mi ss ms : Nat) : Option Int :=
  if m < 1 || m > 12 || d < 1 || d > daysInMonth y m || hh > 23 || mi > 59 || ss > 59 then none
  else some ((daysFromCivil y m d * 86400 + hh * 3600 + mi * 60 + ss) * 1000 + ms)

/-- The two time strings of the tests: `YYYY-MM-DDTHH:MM:SS[.fff]` (also with a space, optionally ending
in `Z`) in the scale that `scale` gives, and the JSOC form `YYYY.MM.DD_HH:MM:SS[.fff]_TAI`, which is always
TAI. `none` is the `ValueError` of `parse_time`. -/
def parseTime (str : String) (scale : String) : Option Inst := do
  let l := str.toList
  let (y, l) ← digitsN 4 l
  match l with
  | '-' :: l =>
    let (m, l) ← digitsN 2 l
    let l ← expect '-' l
    let (d, l) ← digitsN 2 l
    let l ← match l with | 'T' :: r => some r | ' ' :: r => some r | _ => none
    let (hh, l) ← digitsN 2 l
    let l ← expect ':' l
    let (mi, l) ← digitsN 2 l
    let l ← expect ':' l
    let (ss, l) ← digitsN 2 l
    let (f, l) ← fracMs l
    if !(l.isEmpty || l == ['Z']) then none
    let ms ← toMs y m d hh mi ss f
    pure ⟨scale, ms⟩
  | '.' :: l =>
    let (m, l) ← digitsN 2 l
    let l ← expect '.' l
    let (d, l) ← digitsN 2 l
    let l ← expect '_' l
    let (hh, l) ← digitsN 2 l
    let l ← expect ':' l
    let (mi, l) ← digitsN 2 l
    let l ← expect ':' l
    let (ss, l) ← digitsN 2 l
    let (f, l) ← fracMs l
    if l != "_TAI".toList then none
    let ms ← toMs y m d hh mi ss f
    pure ⟨"tai", ms⟩
  | _ => none

/-- `Time.isot` with the default precision 3. -/
def Inst.isot (t : Inst) : String :=
  let days := t.ms / 86400000
  let rem := (t.ms % 86400000).toNat
  let (y, m, d) := civilFromDays days
  let pad (n w : Nat) : String := let s := toString n; String.ofList (List.replicate (w - s.length) '0') ++ s
  let yy := if y ≥ 0 then pad y.toNat 4 else "-" ++ pad (-y).toNat 4
  s!"{yy}-{pad m 2}-{pad d 2}T{pad (rem / 3600000) 2}:{pad (rem / 60000 % 60) 2}:{pad (rem / 1000 % 60) 2}.{pad (rem % 1000) 3}"

def Inst.show (t : Inst) : String := t.scale ++ " " ++ t.isot

/-- The scales `parse_time(..., scale=)` accepts that the model can add: offset from TAI in ms. -/
def scaleShift : String → Option Int
  | "utc" => some 37000  -- TAI - UTC, constant from 2017-01-01 (the tests stay after it)
  | "tai" => some 0
  | "tt" => some (-32184)
  | _ => none

/-- The time-related metadata: raw strings of `date-obs`, `date_obs`, `date-beg`, `date-avg`, `date-end`
and `timesys`. -/
structure DateMeta where
  obs : Option String := none
  obsU : Option String := none
  beg : Option String := none
  avg : Option String := none
  fin : Option String := none
  timesys : Option String := none

/-- `_get_date` (mapmeta.py:98). `none` is the Python `None`, an error a `ValueError`. -/
def getDate (m : DateMeta) (key : Option String) : Except Err (Option Inst) :=
  match key with
  | none => .ok none
  | some "" => .ok none
  | some s =>
    let scale :=
      if (s.splitOn "TAI").length > 1 then "tai" else (m.timesys.getD "UTC").toLower
    if !(["local", "tai", "tcb", "tcg", "tdb", "tt", "ut1", "utc"].contains scale) then .error .valueError
    else match parseTime s scale with
      | some t => .ok (some t)
      | none => .error .valueError

/-- `is_time` on a string or `None`: whether `parse_time` accepts it (the scale plays no part). -/
def isTime (s : Option String) : Bool := match s with
  | none => false
  | some s => (parseTime s "utc").isSome

def date_start (m : DateMeta) := getDate m m.beg
def date_end (m : DateMeta) := getDate m m.fin

/-- `a or b` of two `Time` values or `None`, with the second computed only when needed. -/
def orElse (a : Except Err (Option Inst)) (b : Unit → Except Err (Option Inst)) : Except Err (Option Inst) :=
  match a with
  | .error e => .error e
  | .ok (some t) => .ok (some t)
  | .ok none => b ()

/-- `date_average` (mapmeta.py:145): `DATE-AVG`, else the midpoint of `DATE-BEG` and `DATE-END`,
`start + (end - start) / 2`, which astropy does in TAI after converting both ends. -/
def dateAverage (m : DateMeta) : Except Err (Option Inst) :=
  orElse (getDate m m.avg) fun _ => do
    let s ← date_start m
    let e ← date_end m
    match s, e with
    | some s, some e =>
      match scaleShift s.scale, scaleShift e.scale with
      | some a, some b =>
        let diff := (e.ms + b) - (s.ms + a)
        pure (some ⟨s.scale, s.ms + diff / 2⟩)
      | _, _ => pure none
    | _, _ => pure none

/-- `_date_obs` (mapmeta.py:162). -/
def dateObs (m : DateMeta) : Except Err (Option Inst) :=
  if isTime m.obs then getDate m m.obs
  else if isTime m.obsU then getDate m m.obsU
  else .ok none

/-- `date` (mapmeta.py:221); `none` stands for the current time (the default time). -/
def dateOf (m : DateMeta) : Except Err (Option Inst) :=
  orElse (dateObs m) fun _ => orElse (date_start m) fun _ => orElse (dateAverage m) fun _ => date_end m

/-- `reference_date` (mapmeta.py:170). -/
def referenceDate (m : DateMeta) : Except Err (Option Inst) :=
  orElse (getDate m m.avg) fun _ => orElse (dateObs m) fun _ => orElse (getDate m m.beg) fun _ =>
    orElse (getDate m m.fin) fun _ => dateOf m

end SunpyLean.Map
