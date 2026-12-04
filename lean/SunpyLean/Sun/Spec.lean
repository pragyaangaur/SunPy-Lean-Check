import Mathlib.Tactic
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Basic

/-!
# Sun specification over the reals

* `differential_rotation` (`sun/models.py:98-205`): the rate `A + B sin²φ + C sin⁴φ` is even in latitude, is largest
  at the equator for the four models (all have `B, C ≤ 0`), and the synodic correction lowers it. The returned
  `Longitude` is the change modulo 360 degrees, which differs from the change for every negative change
  (bug record `sun-diffrot-negative-wraps`).
-/

namespace SunpyLean.Sun.Spec

open Real

noncomputable def rate (A B C φ : ℝ) : ℝ := A + B * sin φ ^ 2 + C * sin φ ^ 4

/-- PROP sun.differential_rotation.even : PROVEN -/
theorem rate_even (A B C φ : ℝ) : rate A B C (-φ) = rate A B C φ := by
  simp only [rate, sin_neg]; ring

/-- PROP sun.differential_rotation.equator_fastest : PROVEN for `B ≤ 0`, `C ≤ 0` (howard, snodgrass, allen, rigid). -/
theorem rate_le_equator (A B C φ : ℝ) (hB : B ≤ 0) (hC : C ≤ 0) : rate A B C φ ≤ rate A B C 0 := by
  simp only [rate, sin_zero]
  have h1 : 0 ≤ sin φ ^ 2 := sq_nonneg _
  have h2 : 0 ≤ sin φ ^ 4 := by positivity
  nlinarith

/-- PROP sun.differential_rotation.synodic_slower : PROVEN -/
theorem synodic_slower (r dur : ℝ) (hd : 0 < dur) : r * dur - 0.9856 * dur < r * dur := by nlinarith

/-- `Longitude` wrapping into `[0, 360)`. -/
noncomputable def wrap (x : ℝ) : ℝ := x - 360 * ⌊x / 360⌋

/-- PROP sun.differential_rotation.change_preserved : REFUTED for every negative change. -/
theorem wrap_negative (x : ℝ) (hx : x < 0) : wrap x ≠ x := by
  unfold wrap
  have : ⌊x / 360⌋ < 0 := Int.floor_lt.2 (by push_cast; linarith)
  intro h
  have : (⌊x / 360⌋ : ℝ) = 0 := by linarith
  exact absurd (by exact_mod_cast this) (ne_of_lt ‹⌊x / 360⌋ < 0›)

end SunpyLean.Sun.Spec
