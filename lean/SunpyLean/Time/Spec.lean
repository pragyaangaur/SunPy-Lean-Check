import Mathlib.Tactic

/-!
# Time specification

UTC days are 86400 or 86401 SI seconds long (86399 is allowed but has never happened). `TimeDelta(1 day)` is 86400 SI
seconds. A time is a day number and the SI seconds elapsed in that day.

* `TimeRange.get_dates` and the `24:00` path of `parse_time` add 86400 SI seconds to a midnight. The result is the
  next midnight exactly when the day has 86400 seconds; on a leap-second day it is second 86400 of the same day,
  which is `23:59:60` (bug records `time-get-dates-leap-second` and `time-parse-2400-leap-second`).
-/

namespace SunpyLean.Time.Spec

/-- Add `s` SI seconds to `(day, sec)` given the length of that day, for `sec + s` below two day lengths. -/
def addSI (len : ℕ) (day sec s : ℕ) : ℕ × ℕ :=
  if sec + s < len then (day, sec + s) else (day + 1, sec + s - len)

/-- PROP time.one_si_day_is_next_midnight : PROVEN iff the day has 86400 seconds. -/
theorem next_midnight_iff (len day : ℕ) (h : 86400 ≤ len) :
    addSI len day 0 86400 = (day + 1, 0) ↔ len = 86400 := by
  unfold addSI
  constructor
  · intro e; split_ifs at e with h1
    · simp at e
    · simp at e; omega
  · intro e; subst e; simp

/-- PROP time.leap_day_lands_on_leap_second : PROVEN -/
theorem leap_day (day : ℕ) : addSI 86401 day 0 86400 = (day, 86400) := by simp [addSI]

end SunpyLean.Time.Spec
