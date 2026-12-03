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

end SunpyLean.Map
