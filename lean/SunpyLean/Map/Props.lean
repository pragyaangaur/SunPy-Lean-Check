import SunpyLean.Map.Model

/-!
# Map properties

Each property evaluates the executable model, which `difftest/map_meta_diff.py` and `difftest/map_ops_diff.py`
check against real sunpy.
-/

namespace SunpyLean.Map

def isKeyError {α} : Except Err α → Bool
  | .error .keyError => true
  | _ => false

def cdOnly : Hdr := { cd11 := some 0.6, cd12 := some 0.0, cd21 := some 0.0, cd22 := some 0.6, cdelt1 := some 0.6 }

/-- PROP map.scale.matches_cd_matrix : REFUTED
Source: `map/mixins/mapmeta.py:634-654`. With a CD matrix the effective CDELT values are the row norms of CD, but
that branch needs both CDELT keys to be absent. With only `cdelt1` present, `cdelt2` falls back to 1, so the scale
is `(0.6, 1)` while the WCS (which ignores CDELT next to CD) has `(0.6, 0.6)`. -/
theorem scale_matches_cd : ¬ (scaleVals cdOnly).toOption = some (0.6, 0.6) := by native_decide

/-- PROP map.rotation_matrix.unit_rows_for_cd : REFUTED
Source: `mapmeta.py:684-698`. The CD matrix divided by that wrong scale has a second row of norm 0.6. -/
theorem rotation_matrix_unit_rows : ¬ (rotationMatrix cdOnly).toOption = some (1.0, 0.0, 0.0, 1.0) := by
  native_decide

def diagPc : Hdr := { cdelt1 := some 0.6, cdelt2 := some 0.6, pc11 := some 1.0, pc22 := some 1.0 }

/-- PROP map.superpixel.total_on_valid_pc : REFUTED
Source: `map/mapbase.py:1494-1497` (and `resample`, `mapbase.py:952-955`). FITS lets absent off-diagonal PC
keys default to 0, and `rotation_matrix` does so, but the update indexes `meta['pc1_2']` and raises `KeyError`. -/
theorem superpixel_total_on_diag_pc : isKeyError (superpixel diagPc 10 10 2 2 0 0) = true := by native_decide

theorem resample_total_on_diag_pc : isKeyError (resample diagPc 10 10 5 5) = true := by native_decide

/-- Every step of a path moves to one of the eight neighbours. -/
def adj8 : List (Int × Int) → Bool
  | a :: b :: rest => (a.1 - b.1).natAbs ≤ 1 && (a.2 - b.2).natAbs ≤ 1 && a != b && adj8 (b :: rest)
  | _ => true

/-- The path of `_bresenham` starts and ends at the given pixels, steps to a neighbour each time and has
`max dx dy + 1` pixels. -/
def bresOk (x1 y1 x2 y2 : Int) : Bool :=
  let p := bresenham x1 y1 x2 y2
  p.head? == some (x1, y1) && p.getLast? == some (x2, y2) && adj8 p &&
    p.length == max (x2 - x1).natAbs (y2 - y1).natAbs + 1

/-- PROP map.bresenham.endpoints_adjacent : PROVEN
  For all pixel pairs with coordinates in [-6, 6], the `_bresenham` path joins the two ends through
  8-neighbours with exactly `max dx dy + 1` pixels, the single point included. So the `bresenham=True` path of
  `pixelate_coord_path` has no gap and keeps a one-point path. -/
theorem bresenham_endpoints_adjacent :
    ((List.range 13).all fun a => (List.range 13).all fun b => (List.range 13).all fun c =>
      (List.range 13).all fun d =>
        bresOk ((a : Int) - 6) ((b : Int) - 6) ((c : Int) - 6) ((d : Int) - 6)) = true := by
  native_decide

end SunpyLean.Map
