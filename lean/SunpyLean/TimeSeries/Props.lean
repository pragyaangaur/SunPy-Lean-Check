import SunpyLean.TimeSeries.Model

/-!
# TimeSeries properties

Each property is about the executable model, which `difftest/timeseries_diff.py` checks against real sunpy.
-/

namespace SunpyLean.TimeSeries

def within (r : TR) (y : Entry) : Bool := r.s ≤ y.tr.s && y.tr.e ≤ r.e

/-- PROP timeseries.metadata.truncate_within : REFUTED
Source: `timeseries/metadata.py:415-453`. After `_truncate(r)` every range should lie inside `r`. A range that
starts exactly at `r.end` passes both tests (`start > r.end` is false, and `start < r.end` is false so the end is
not clipped), and keeps its whole length: `[100, 190]` truncated to `[0, 100]` stays `[100, 190]`. The mirror case,
a range ending exactly at `r.start`, keeps its start. -/
theorem truncate_within :
    ¬ ∀ (m : Meta) (r : TR), (truncate m r).all (within r) = true := by
  intro h
  have := h [⟨⟨100, 190⟩, ["flux"], 0⟩] ⟨0, 100⟩
  revert this
  decide

theorem truncate_within_mirror :
    (truncate [⟨⟨0, 100⟩, ["flux"], 0⟩] ⟨100, 190⟩).all (within ⟨100, 190⟩) = false := by decide

/-- PROP timeseries.metadata.truncate_shrinks : PROVEN
`_truncate` never adds entries. -/
theorem truncate_length_le (m : Meta) (r : TR) : (truncate m r).length ≤ m.length := by
  unfold truncate
  exact List.length_filterMap_le _ _

/-- PROP timeseries.metadata.append_grows_by_at_most_one : PROVEN -/
theorem append_length_le (m : Meta) (x : Entry) : (append m x).length ≤ m.length + 1 := by
  unfold append
  dsimp only
  split <;> (try split) <;> (try simp only [List.length_append, List.length_take, List.length_drop,
    List.length_singleton]) <;> omega

/-- PROP timeseries.metadata.remove_columns_shrinks : PROVEN -/
theorem remove_length_le (m : Meta) (cs : List String) : (removeColumns m cs).length ≤ m.length := by
  unfold removeColumns
  exact Nat.le_trans (List.length_filter_le _ _) (by simp)

end SunpyLean.TimeSeries
