import SunpyLean.Time.ModelDates

/-!
# Time properties

Each property evaluates the executable model, which the difftests check against real sunpy
(`difftest/time_parse_diff.py`, `difftest/time_dates_diff.py`).
-/

namespace SunpyLean.Time

def isMidnight (t : DT) : Bool := t.h == 0 && t.mi == 0 && t.s == 0 && t.us == 0

def parsedSecond (s : String) : Option Int :=
  match parseTimeStr s.toList with
  | some (.ok t _) => some t.s
  | _ => none

/-- PROP time.get_dates.all_midnight : REFUTED
Source: `time/timerange.py:428-437`. The docstring says "all partial days", so each entry should be the
midnight that starts a date. Each step is `TimeDelta(1 day)`, 86400 SI seconds added in TAI, so after a leap
second the dates are `2016-12-31 23:59:60` and then `23:59:59` of every later day. -/
theorem get_dates_leap_instance :
    (getDates ⟨2016, 12, 30, 12, 0, 0, 0⟩ ⟨2017, 1, 3, 12, 0, 0, 0⟩).map (·.all isMidnight) = some false := by
  native_decide

theorem get_dates_all_midnight :
    ¬ ∀ a b : DT, ∀ ds, getDates a b = some ds → ds.all isMidnight = true := by
  intro h
  have hi := get_dates_leap_instance
  revert hi
  cases hd : getDates ⟨2016, 12, 30, 12, 0, 0, 0⟩ ⟨2017, 1, 3, 12, 0, 0, 0⟩ with
  | none => simp
  | some ds => simp [h _ _ ds hd]

/-- PROP time.parse_time.hour_24_is_next_midnight : REFUTED
Source: `time/time.py:230-258`. `24:00:00` is rewritten to `00:00:00` and `TimeDelta(1 day)` is added. On a
leap-second day that lands on `23:59:60` of the same day, not on `00:00:00` of the next. -/
theorem parse_2400_leap_instance : parsedSecond "2016-12-31 24:00:00" = some 60 := by native_decide

theorem parse_2400_next_midnight :
    ¬ ∀ s : String, s.endsWith " 24:00:00" → parsedSecond s = some 0 := by
  intro h
  have := h "2016-12-31 24:00:00" (by native_decide)
  rw [parse_2400_leap_instance] at this
  simp at this

/-- PROP time.parse_time.hour_24_plain_day : PROVEN
On an ordinary day the same path does give the next midnight (a concrete instance). -/
theorem parse_2400_plain_day : parsedSecond "2016-12-30 24:00:00" = some 0 := by native_decide

end SunpyLean.Time
