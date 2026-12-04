import Mathlib.Tactic
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Basic
import Mathlib.Analysis.SpecialFunctions.Sqrt
import Mathlib.LinearAlgebra.CrossProduct
import Physlib.Mathematics.Modules.CrossProductMatrix

/-!
# Frames specification over the reals

The mathematics behind `Frames/Model.lean`, stated over `ℝ` with Mathlib and Physlib.

* `NorthOffsetFrame` (`offset_frame.py:44-60`): the origin it builds is a valid latitude and lies exactly a
  quarter turn from the requested north, in both branches of the code.
* `GreatArc` (`utils.py:134-152, 255-257`): the points `v1 cos t + v3 sin t` lie on the sphere of radius `|v1|`
  whenever `v3` is defined, and `v3` is undefined (its direction vector vanishes) exactly in the degenerate case the
  bug record `frames-great-arc-same-point-nan` describes. The cross product is Physlib's cross-product matrix.
-/

namespace SunpyLean.Frames.Spec

open Real Matrix

/-- Cosine of the great-circle distance between `(λ₁, φ₁)` and `(λ₂, φ₂)`. -/
noncomputable def cosDist (l1 p1 l2 p2 : ℝ) : ℝ := sin p1 * sin p2 + cos p1 * cos p2 * cos (l1 - l2)

/-- PROP frames.north_offset.origin_quarter_turn : PROVEN
For `φ > 0` the origin is `(λ, φ - π/2)`, otherwise `(λ - π, -π/2 - φ)`; both are at distance `π/2` from north. -/
theorem north_origin_quarter_turn (l p : ℝ) :
    (0 < p → cosDist l (p - π / 2) l p = 0) ∧ (p ≤ 0 → cosDist (l - π) (-(π / 2) - p) l p = 0) := by
  refine ⟨fun _ => ?_, fun _ => ?_⟩
  · simp [cosDist, sin_sub_pi_div_two, cos_sub_pi_div_two]; ring
  · have h1 : sin (-(π / 2) - p) = -cos p := by rw [sin_sub, sin_neg, cos_neg, sin_pi_div_two, cos_pi_div_two]; ring
    have h2 : cos (-(π / 2) - p) = -sin p := by rw [cos_sub, sin_neg, cos_neg, sin_pi_div_two, cos_pi_div_two]; ring
    have h3 : cos (l - π - l) = -1 := by rw [show l - π - l = -π by ring, cos_neg, cos_pi]
    simp only [cosDist, h1, h2, h3]; ring

/-- PROP frames.north_offset.origin_valid_latitude : PROVEN -/
theorem north_origin_latitude (p : ℝ) (hp : -(π / 2) ≤ p ∧ p ≤ π / 2) :
    (0 < p → -(π / 2) ≤ p - π / 2 ∧ p - π / 2 ≤ π / 2) ∧
      (p ≤ 0 → -(π / 2) ≤ -(π / 2) - p ∧ -(π / 2) - p ≤ π / 2) := by
  have := pi_pos
  constructor <;> intro h <;> constructor <;> linarith [hp.1, hp.2]

/-! ## GreatArc -/

/-- `np.cross(a, b)` as Physlib's cross-product matrix applied to `b`. -/
def cross (a b : Fin 3 → ℝ) : Fin 3 → ℝ := crossProductMatrix a *ᵥ b

theorem cross_eq (a b : Fin 3 → ℝ) : cross a b = a ⨯₃ b := by
  unfold cross; rw [crossProductMatrix_mulVec]

/-- `w = cross(cross(v1, v2), v1)`, the direction of `v3`. -/
def w (v1 v2 : Fin 3 → ℝ) : Fin 3 → ℝ := cross (cross v1 v2) v1

theorem w_orth (v1 v2 : Fin 3 → ℝ) : v1 ⬝ᵥ w v1 v2 = 0 := by
  simp [w, cross_eq, dot_cross_self]

theorem dot_self_nonneg (v : Fin 3 → ℝ) : 0 ≤ v ⬝ᵥ v :=
  Finset.sum_nonneg fun i _ => mul_self_nonneg (v i)

/-- `v3 = r * w / |w|`. -/
noncomputable def v3 (v1 v2 : Fin 3 → ℝ) : Fin 3 → ℝ :=
  (sqrt (v1 ⬝ᵥ v1) / sqrt (w v1 v2 ⬝ᵥ w v1 v2)) • w v1 v2

/-- PROP frames.great_arc.points_on_sphere : PROVEN
When `w ≠ 0`, every point `v1 cos t + v3 sin t` has the squared length `|v1|²` of the start. -/
theorem great_arc_on_sphere (v1 v2 : Fin 3 → ℝ) (hw : w v1 v2 ⬝ᵥ w v1 v2 ≠ 0) (t : ℝ) :
    let p := cos t • v1 + sin t • v3 v1 v2
    p ⬝ᵥ p = v1 ⬝ᵥ v1 := by
  intro p
  have h0 : v1 ⬝ᵥ v3 v1 v2 = 0 := by simp [v3, dotProduct_smul, w_orth]
  have hpos : 0 ≤ w v1 v2 ⬝ᵥ w v1 v2 := dot_self_nonneg _
  have hpos' : 0 < w v1 v2 ⬝ᵥ w v1 v2 := lt_of_le_of_ne hpos (Ne.symm hw)
  have h1 : v3 v1 v2 ⬝ᵥ v3 v1 v2 = v1 ⬝ᵥ v1 := by
    simp only [v3, smul_dotProduct, dotProduct_smul, smul_eq_mul]
    have hv : 0 ≤ v1 ⬝ᵥ v1 := dot_self_nonneg _
    rw [← mul_assoc, div_mul_div_comm, mul_self_sqrt hv, mul_self_sqrt hpos]
    field_simp
  have h0' : v3 v1 v2 ⬝ᵥ v1 = 0 := by rw [dotProduct_comm]; exact h0
  simp only [p, add_dotProduct, dotProduct_add, smul_dotProduct, dotProduct_smul, smul_eq_mul, h0, h0', h1]
  have := sin_sq_add_cos_sq t
  linear_combination (v1 ⬝ᵥ v1) * this

/-- PROP frames.great_arc.same_point_degenerate : PROVEN
When the end equals the start, the direction `w` is zero, so `v3 = r * w / |w|` has no value (`0 / 0` in floating
point, NaN), which is the bug record `frames-great-arc-same-point-nan`. -/
theorem great_arc_same_point (v1 : Fin 3 → ℝ) : w v1 v1 = 0 := by
  simp [w, cross_eq]

end SunpyLean.Frames.Spec
