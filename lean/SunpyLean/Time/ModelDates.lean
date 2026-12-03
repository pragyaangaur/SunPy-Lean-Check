import SunpyLean.Time.Model

/-!
# Time model, part 3: `TimeRange.get_dates` in UTC (`time/timerange.py:430-441`)

`get_dates` takes the calendar dates of the two ends (`to_datetime().date()`), then builds one time per date as
`parse_time(start.strftime('%Y-%m-%d')) + TimeDelta(i * u.day)`. A `TimeDelta` has no scale, and astropy adds it to a UTC
time in TAI, so each step is 86400 SI seconds, not one calendar day. The calendar side is modelled exactly with the
leap-second table (UTC from 1972 on): `addSiDay` of `Model.lean` is one such step. Times with a leap second cannot be
turned into a `datetime`, so `to_datetime` raises `ValueError` for them.

Left out: UTC before 1972, other scales, and times given in formats other than the ISO strings of `parse_time`.
-/

namespace SunpyLean.Time

/-- Order of two UTC calendar times; a leap second `23:59:60` sorts after `23:59:59.999999`. -/
def key (t : DT) : List Int := [t.y, t.mo, t.d, t.h, t.mi, t.s, t.us]

def ltDT (a b : DT) : Bool := (key a).zip (key b) |>.foldr (fun (x, y) acc => if x < y then true else if x > y then false else acc) false

def isLeapSecond (t : DT) : Bool := t.s ≥ 60

/-- `get_dates` of `TimeRange(a, b)`; `none` is the `ValueError` of `to_datetime`. -/
def getDates (a b : DT) : Option (List DT) :=
  let (s, e) := if ltDT a b then (a, b) else (b, a)
  if isLeapSecond e || isLeapSecond s then none
  else
    let delta := daysFromCivil e.y e.mo e.d - daysFromCivil s.y s.mo s.d
    let start : DT := { y := s.y, mo := s.mo, d := s.d, h := 0, mi := 0, s := 0, us := 0 }
    let rec go : Nat → DT → List DT
      | 0, _ => []
      | k + 1, t => t :: go k (addSiDay t)
    some (go (delta.toNat + 1) start)

end SunpyLean.Time
