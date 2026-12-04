import Mathlib.Tactic
import SunpyLean.TimeSeries.Model

/-!
# TimeSeries specification

A corrected `_truncate` that clips with `max` and `min` keeps every range inside the truncation range, and the code
agrees with it on every entry that does not touch a boundary of the truncation range. So the refutation
`truncate_within` in `Props.lean` is exactly the boundary case of bug record `timeseries-truncate-boundary-meta`.
-/

namespace SunpyLean.TimeSeries.Spec

def fixedOne (r : TR) (y : Entry) : Option Entry :=
  if y.tr.e < r.s || y.tr.s > r.e then none else some { y with tr := ⟨max y.tr.s r.s, min y.tr.e r.e⟩ }

/-- PROP timeseries.metadata.fixed_truncate_within : PROVEN -/
theorem fixed_within (r : TR) (y z : Entry) (h : fixedOne r y = some z) : r.s ≤ z.tr.s ∧ z.tr.e ≤ r.e := by
  unfold fixedOne at h
  split_ifs at h
  cases h
  exact ⟨le_max_right _ _, min_le_right _ _⟩

/-- PROP timeseries.metadata.truncate_agrees_off_boundary : PROVEN
For a truncation range of positive length. A zero-length range (truncating to a single sample) is a further case
where the code keeps an entry unclipped: `[0, 10]` truncated to `[5, 5]` stays `[5, 10]`. -/
theorem truncate_agrees (r : TR) (y : Entry) (hr : r.s < r.e) (hy : y.tr.s ≤ y.tr.e)
    (h1 : y.tr.s ≠ r.e) (h2 : y.tr.e ≠ r.s) :
    truncate [y] r = (fixedOne r y).toList := by
  obtain ⟨⟨s, e⟩, c, t⟩ := y
  obtain ⟨a, b⟩ := r
  simp only at hr hy h1 h2
  simp only [truncate, fixedOne, List.filterMap_cons, List.filterMap_nil, mkTR, max_def, min_def]
  split_ifs <;> simp [TR.mk.injEq] at * <;> omega

theorem zero_length_range :
    (truncate [⟨⟨0, 10⟩, ["flux"], 0⟩] ⟨5, 5⟩ == [⟨⟨5, 10⟩, ["flux"], 0⟩]) = true := by native_decide

end SunpyLean.TimeSeries.Spec
