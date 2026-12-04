import Mathlib.Tactic
import Mathlib.LinearAlgebra.Matrix.Notation

/-!
# Image specification over the reals

* `affine_transform` (`transform.py:96-112`): the output pixel `rot_center` samples the input at `image_center`,
  for every matrix.
* `resample` (`resample.py:101-134`): with `center=True` the outer edges map onto the outer edges, and with
  `minusone=True` the first and last pixel centres map onto each other. The latter needs a target size other than 1
  (bug record `image-resample-minusone-size-one`).
-/

namespace SunpyLean.Image.Spec

open Matrix

/-- PROP image.affine_transform.center_maps_to_center : PROVEN -/
theorem affine_center (M : Matrix (Fin 2) (Fin 2) ℝ) (ic rc : Fin 2 → ℝ) :
    M *ᵥ rc + (ic - M *ᵥ rc) = ic := by abel

/-- PROP image.resample.edges_align : PROVEN -/
theorem resample_edges (n d : ℝ) (hd : d ≠ 0) : (d + 0) * ((n - 0) / (d - 0)) = n := by
  simp only [add_zero, sub_zero]; field_simp

/-- PROP image.resample.minusone_corners_align : PROVEN for a target size other than 1. -/
theorem resample_corners (n d : ℝ) (hd : d ≠ 1) : (d - 1 + 0) * ((n - 1) / (d - 1)) = n - 1 := by
  have : d - 1 ≠ 0 := sub_ne_zero.2 hd
  simp only [add_zero]; field_simp

/-- PROP image.resample.minusone_size_one : REFUTED. For a target size of 1 the formula divides by zero. -/
theorem resample_size_one (n : ℝ) (hn : n ≠ 1) : ¬ ((1 - 1 + 0) * ((n - 1) / (1 - 1)) = n - 1) := by
  simp; exact fun h => hn (by linarith)

end SunpyLean.Image.Spec
