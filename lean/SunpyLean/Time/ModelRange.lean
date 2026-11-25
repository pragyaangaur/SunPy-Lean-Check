import SunpyLean.Time.Model

/-!
# Time model, part 2: `TimeRange` (`time/timerange.py`)

Times are astropy's two-float pairs `(jd1, jd2)` in the TAI scale. In TAI nothing but the arithmetic of astropy's
`Time` and `TimeDelta` is involved, and it is mirrored operation by operation (`dayFrac` and friends in `Model.lean`):

* `Time + TimeDelta` and `Time - Time` (`astropy/time/core.py:2626-2735`): add or subtract the parts, then `day_frac`.
* `TimeDelta / n` and `TimeDelta * n` (`core.py:3058-3127`): `day_frac` with a divisor or a factor.
* comparisons (`core.py:1815-1840`): `(jd1 - jd1') + (jd2 - jd2')` against 0.
* a `Quantity` becomes a `TimeDelta` through `quantity_day_frac` (`time/utils.py:79`) and a second `day_frac`;
  a `datetime.timedelta` through `divmod` by one day (`formats.py:2284`).

Modelled: `TimeRange.__init__` (`timerange.py:101-148`), `dt`, `center`, `hours`, `days`, `minutes`, `seconds`, `split`,
`window`, `next`, `previous`, `shift`, `__contains__`, `intersects`, `__eq__`, `__ne__` and `is_time_equal`
(`time.py:84-92`). Left out: UTC and the other scales (conversion goes through erfa; the calendar side of UTC is in
`Model.lean`), `__repr__`, and `get_dates`, whose calendar logic is in `ModelDates.lean`.
-/

namespace SunpyLean.Time

/-- astropy's `Time` in TAI: a normalised `(jd1, jd2)`. -/
structure Tm where
  a : Float
  b : Float

/-- A `TimeDelta` (jd1, jd2). -/
abbrev Td := Tm

/-- `Time(jd1, jd2, format='jd', scale='tai')`. -/
def mkTime (a b : Float) : Tm := let (x, y) := dayFrac a b; ⟨x, y⟩

/-- `TimeDelta(jd1, jd2, format='jd')` normalises once more (`TimeDeltaNumeric.set_jds`, `formats.py:2239`). -/
def normTd (a b : Float) : Td := let (x, y) := dayFrac a b (divisor := some 1.0); ⟨x, y⟩

/-- The units of a `Quantity` handed to `TimeRange` and `shift`. -/
inductive Unit' where | s | min | h | d | ms
  deriving BEq

def Unit'.ofString? : String → Option Unit'
  | "s" => some .s | "min" => some .min | "h" => some .h | "d" => some .d | "ms" => some .ms
  | _ => none

/-- `quantity_day_frac` (`time/utils.py:79-120`): below one day per unit, divide by the number of units per day. -/
def quantityDayFrac (v : Float) : Unit' → Float × Float
  | .s => dayFrac v 0.0 (divisor := some 86400.0)
  | .min => dayFrac v 0.0 (divisor := some 1440.0)
  | .h => dayFrac v 0.0 (divisor := some 24.0)
  | .d => dayFrac v 0.0
  | .ms => dayFrac v 0.0 (divisor := some 86400000.0)

/-- The three kinds of second argument of `TimeRange`, and of the arguments of `shift` and `window`. -/
inductive Arg where
  /-- a `Time` in TAI -/
  | time (a b : Float)
  /-- a `Quantity` -/
  | qty (v : Float) (u : Unit')
  /-- a `TimeDelta(jd1, jd2, format='jd')` -/
  | delta (a b : Float)
  /-- a `datetime.timedelta(days, seconds, microseconds)` -/
  | pydelta (days secs us : Int)

/-- `TimeDelta(x)` for the three delta kinds; `none` for a `Time`. -/
def toDelta : Arg → Option Td
  | .time _ _ => none
  | .qty v u => let (d, f) := quantityDayFrac v u; some (mkTimeDelta d f)
  | .delta a b => some (mkTimeDelta a b)
  | .pydelta days secs us =>
      -- `divmod(td, day)` gives whole days and a remainder `r`; `jd2 = r / day` as a ratio of integer microseconds
      let tot : Int := (days * 86400 + secs) * 1000000 + us
      let q : Int := tot / 86400000000
      let r : Int := tot - q * 86400000000
      let (x, y) := dayFrac (Float.ofInt q) (Float.ofInt r / 86400000000.0)
      some ⟨x, y⟩
where
  mkTimeDelta (a b : Float) : Td := normTd a b

def addTd (t : Tm) (d : Td) : Tm := let (x, y) := dayFrac (t.a + d.a) (t.b + d.b); ⟨x, y⟩

/-- `Time - Time`: the left side goes through `TimeDelta(jd1, jd2, format='jd')` first (`core.py:2655-2661`). -/
def subTm (t u : Tm) : Td :=
  let l := normTd t.a t.b
  let (x, y) := dayFrac (l.a - u.a) (l.b - u.b)
  ⟨x, y⟩
def divTd (d : Td) (n : Float) : Td := let (x, y) := dayFrac d.a d.b (divisor := some n); normTd x y
def mulTd (d : Td) (n : Float) : Td := let (x, y) := dayFrac d.a d.b (factor := some n); normTd x y

/-- `jd1 + jd2` of a `TimeDelta` (its `.jd`). -/
def jdOf (d : Td) : Float := d.a + d.b

def diff (t u : Tm) : Float := (t.a - u.a) + (t.b - u.b)
def ltT (t u : Tm) : Bool := diff t u < 0
def gtT (t u : Tm) : Bool := diff t u > 0
def leT (t u : Tm) : Bool := diff t u ≤ 0
def geT (t u : Tm) : Bool := diff t u ≥ 0

/-- A `TimeRange`: `_t1` and `_t2`. -/
structure Rng where
  t1 : Tm
  t2 : Tm

/-- `TimeRange(x, y)` with `y` a `Time`: the smaller one first (`timerange.py:140-148`). Equal times go the else way. -/
def mkRangeTT (x y : Tm) : Rng := if ltT x y then ⟨x, y⟩ else ⟨y, x⟩

/-- `TimeRange(x, y)` (`timerange.py:101-148`). -/
def mkRange (x : Tm) : Arg → Rng
  | .time a b => mkRangeTT x (mkTime a b)
  | y => match toDelta y with
    | some d => if jdOf d ≥ 0 then ⟨x, addTd x d⟩ else ⟨addTd x d, x⟩
    | none => ⟨x, x⟩

def Rng.dt (r : Rng) : Td := subTm r.t2 r.t1

def Rng.center (r : Rng) : Tm := addTd r.t1 (divTd r.dt 2.0)

/-- `split(n)` (`timerange.py:309-331`); `none` for `n <= 0`. -/
def Rng.split (r : Rng) (n : Nat) : Option (List Rng) :=
  if n == 0 then none
  else
    let rec go : Nat → Tm → List Rng
      | 0, _ => []
      | k + 1, prev =>
        let next := addTd prev (divTd r.dt n.toFloat)
        mkRangeTT prev next :: go k next
    some (go n r.t1)

/-- `window(cadence, window)` (`timerange.py:333-390`). The loop has no guard: with a cadence that is not
positive it never ends, which the model reports as `none` after `fuel` rounds. -/
def Rng.window (r : Rng) (cad win : Td) (fuel : Nat := 5000) : Option (List Rng) :=
  let first := mkRangeTT r.t1 (addTd r.t1 win)
  let rec go : Nat → Nat → List Rng → Option (List Rng)
    | 0, _, _ => none
    | f + 1, n, acc =>
      match acc.getLast? with
      | some last =>
        if ltT last.t2 r.t2 then
          let s := addTd r.t1 (mulTd cad n.toFloat)
          go f (n + 1) (acc ++ [mkRangeTT s (addTd s win)])
        else some acc
      | none => some acc
  go fuel 1 [first]

def Rng.next (r : Rng) : Rng := let d := r.dt; ⟨addTd r.t1 d, addTd r.t2 d⟩
def Rng.previous (r : Rng) : Rng :=
  let d := r.dt
  let neg (x : Tm) : Tm := let (p, q) := dayFrac (x.a - d.a) (x.b - d.b); ⟨p, q⟩
  ⟨neg r.t1, neg r.t2⟩

/-- `shift(dt_start, dt_end)` (`timerange.py:407-428`): shift both ends, swap if they crossed. -/
def Rng.shift (r : Rng) (ds de : Td) : Rng :=
  let t1 := addTd r.t1 ds
  let t2 := addTd r.t2 de
  if gtT t1 t2 then ⟨t2, t1⟩ else ⟨t1, t2⟩

/-- `__contains__` (`timerange.py:451-476`). -/
def Rng.contains (r : Rng) (t : Tm) : Bool := geT t r.t1 && leT t r.t2

/-- `intersects` (`timerange.py:478-491`). -/
def Rng.intersects (r o : Rng) : Bool :=
  let (f, s) := if gtT o.t1 r.t1 then (r, o) else (o, r)
  leT s.t1 f.t2

/-- `is_time_equal` (`time.py:84-92`): `abs(t1 - t2) < 1 ns`. -/
def isTimeEqual (t u : Tm) : Bool :=
  let d := subTm t u
  let ad : Td := if d.a + d.b < 0 then ⟨-d.a, -d.b⟩ else d
  let (x, y) := dayFrac 1.0 0.0 (divisor := some 86400000000000.0)
  let (x, y) := dayFrac x y (divisor := some 1.0)
  ((ad.a - x) + (ad.b - y)) < 0

def Rng.eq (r o : Rng) : Bool := isTimeEqual r.t1 o.t1 && isTimeEqual r.t2 o.t2

end SunpyLean.Time
