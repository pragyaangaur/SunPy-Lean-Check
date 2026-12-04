import Mathlib.Tactic
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Basic
import Mathlib.Analysis.SpecialFunctions.Sqrt
import Mathlib.LinearAlgebra.Matrix.Determinant.Basic

/-!
# Map specification over the reals

* `superpixel` and `resample` (`mapbase.py:897-962, 1407-1513`): the new `CRPIX` puts the reference coordinate
  at the same place on the sky as before. Proven for any positive block size and offset.
* `scale` (`mapmeta.py:634-654`): for a CD matrix built as `diag(cdelt) · R` with `R` a rotation, the row norms
  recover `|cdelt|`. Refuted when one CDELT key is present (bug record `map-scale-partial-cdelt`).
* `_rotation_matrix_from_crota` (`mapmeta.py:711-731`): the PC matrix has determinant 1 for every pixel aspect
  ratio, and is orthogonal only for square pixels or no rotation, so "rotation matrix" is a rotation only then.
-/

namespace SunpyLean.Map.Spec

open Real

/-- Old 0-based pixel coordinate of the 0-based position `x` in the binned image, for block size `d` and offset
`o`: pixel `j` of the new image covers old pixels `o + j d .. o + j d + d - 1`. -/
noncomputable def oldOfNew (d o x : ℝ) : ℝ := (x + 1 / 2) * d - 1 / 2 + o

/-- `crpix_new - 1` from `mapbase.py:1500-1503`. -/
noncomputable def newRef (d o ref : ℝ) : ℝ := (ref + 1 / 2 - o) / d + 1 / 2 - 1

/-- PROP map.superpixel.reference_preserved : PROVEN -/
theorem superpixel_reference (d o ref : ℝ) (hd : d ≠ 0) : oldOfNew d o (newRef d o ref) = ref := by
  unfold oldOfNew newRef; field_simp; ring

/-- PROP map.resample.reference_preserved : PROVEN (`resample` is the same formula with `o = 0` and the scale factor
`n / d` as the block size). -/
theorem resample_reference (n d ref : ℝ) (hn : n ≠ 0) (hd : d ≠ 0) :
    oldOfNew (n / d) 0 (newRef (n / d) 0 ref) = ref := superpixel_reference _ _ _ (div_ne_zero hn hd)

/-- PROP map.scale.cd_row_norm : PROVEN -/
theorem scale_from_rotated_cd (c θ : ℝ) : sqrt ((c * cos θ) ^ 2 + (-(c * sin θ)) ^ 2) = |c| := by
  rw [show (c * cos θ) ^ 2 + (-(c * sin θ)) ^ 2 = c ^ 2 * (sin θ ^ 2 + cos θ ^ 2) by ring, sin_sq_add_cos_sq,
    mul_one, sqrt_sq_eq_abs]

/-- PROP map.scale.partial_cdelt : REFUTED. With `CD = diag(0.6, 0.6)` and only `CDELT1`, the code's second scale is
the default 1, not the row norm 0.6. -/
theorem scale_partial_cdelt : sqrt ((0 : ℝ) ^ 2 + 0.6 ^ 2) ≠ 1 := by
  rw [show (0 : ℝ) ^ 2 + 0.6 ^ 2 = 0.6 ^ 2 by norm_num, sqrt_sq (by norm_num)]; norm_num

/-- The PC matrix of `_pc_matrix(lam, angle)`. -/
noncomputable def pc (lam a : ℝ) : Matrix (Fin 2) (Fin 2) ℝ := !![cos a, -lam * sin a; 1 / lam * sin a, cos a]

/-- PROP map.rotation_matrix.crota_det_one : PROVEN -/
theorem pc_det (lam a : ℝ) (h : lam ≠ 0) : (pc lam a).det = 1 := by
  simp [pc, Matrix.det_fin_two]; field_simp; nlinarith [sin_sq_add_cos_sq a]

/-- PROP map.rotation_matrix.crota_orthogonal : REFUTED for non-square pixels. The first column has squared length
`cos² a + sin² a / lam²`, which is 1 only if `lam² = 1` or `sin a = 0`. -/
theorem pc_not_orthogonal (lam a : ℝ) (h : lam ≠ 0) (hl : lam ^ 2 ≠ 1) (hs : sin a ≠ 0) :
    cos a ^ 2 + (1 / lam * sin a) ^ 2 ≠ 1 := by
  intro e
  have := sin_sq_add_cos_sq a
  have h2 : sin a ^ 2 * (1 / lam ^ 2 - 1) = 0 := by field_simp at e ⊢; nlinarith
  rcases mul_eq_zero.1 h2 with h3 | h3
  · exact hs (pow_eq_zero_iff (n := 2) (by norm_num) |>.1 h3)
  · apply hl; field_simp at h3; linarith

end SunpyLean.Map.Spec
