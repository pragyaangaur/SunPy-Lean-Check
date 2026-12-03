import SunpyLean.Common.Handler
import SunpyLean.Time.Model
import SunpyLean.Time.ModelRange
import SunpyLean.Time.ModelDates

/-! Handlers of `spdiff_time` for the string parsing part of the Time area. -/

namespace SunpyLean.Time

open SunpyLean

private def showRP : RP → String
  | .noMatch => "NONE"
  | .valueErr => "ERR ValueError"
  | .attrErr => "ERR AttributeError"
  | .ok inp add => s!"OK {showStr (String.ofList inp)} {if add then 1 else 0}"

/-- `time_regex_parse <format index> <string>` -/
def regexParseH : Handler
  | [i, s] =>
    match i.toNat?, parseStr s with
    | some k, some str =>
      match formatList[k]? with
      | some f => showRP (regexParse f.toList str.toList)
      | none => badInput
    | _, _ => badInput
  | _ => badInput

/-- `time_parse <string>` -/
def parseH : Handler
  | [s] => match parseStr s with
    | some str => showTimeOut (parseTimeStr str.toList)
    | none => badInput
  | _ => badInput

/-- `time_in_format <format> <string>` -/
def inFormatH : Handler
  | [f, s] => match parseStr f, parseStr s with
    | some fmt, some str => if (strptimeDatetime fmt.toList str.toList).isSome then "true" else "false"
    | _, _ => badInput
  | _ => badInput

private def dtStr (t : DT) : String := isot t

/-- `time_find <format> <string>` -/
def findH : Handler
  | [f, s] => match parseStr f, parseStr s with
    | some fmt, some str =>
      let hits := findTime fmt.toList str.toList
      if hits.isEmpty then "none" else ",".intercalate (hits.map dtStr)
    | _, _ => badInput
  | _ => badInput

/-- `time_julian <string>` -/
def julianH : Handler
  | [s] => match parseStr s with
    | some str =>
      match parseTimeStr str.toList with
      | none => "FALLBACK"
      | some (.ok t false) => fshow (julianCenturiesOf t)
      | some (.ok _ true) => "UNMODELLED"
      | some .err => "ERR AttributeError"
      | some .unmodelled => "UNMODELLED"
    | none => badInput
  | _ => badInput

def handlersParse : List (String × Handler) :=
  [("time_regex_parse", regexParseH), ("time_parse", parseH), ("time_in_format", inFormatH),
   ("time_find", findH), ("time_julian", julianH)]

/-! ## `TimeRange` handlers

Arguments: `T a b` is a `Time`, `Q v unit` a `Quantity`, `D a b` a `TimeDelta`, `P days secs us` a `timedelta`;
a range is two `Time`s. Answers list the floats as bits; a range is `t1.a t1.b t2.a t2.b`. -/

def parseArg : List String → Option (Arg × List String)
  | "T" :: a :: b :: r => do pure (.time (← parseFloat a) (← parseFloat b), r)
  | "Q" :: v :: u :: r => do pure (.qty (← parseFloat v) (← Unit'.ofString? u), r)
  | "D" :: a :: b :: r => do pure (.delta (← parseFloat a) (← parseFloat b), r)
  | "P" :: d :: s :: us :: r => do pure (.pydelta (← d.toInt?) (← s.toInt?) (← us.toInt?), r)
  | _ => none

def parseTm : List String → Option (Tm × List String)
  | "T" :: a :: b :: r => do pure (mkTime (← parseFloat a) (← parseFloat b), r)
  | _ => none

def parseRng (ws : List String) : Option (Rng × List String) := do
  let (x, r) ← parseTm ws
  let (y, r) ← parseTm r
  pure (mkRangeTT x y, r)

def showTm (t : Tm) : String := s!"{fshow t.a} {fshow t.b}"
def showRng (r : Rng) : String := s!"{showTm r.t1} {showTm r.t2}"

/-- `time_range_new <T x> <arg>` -/
def rangeNewH : Handler := fun ws => Id.run do
  let some (x, r) := parseTm ws | return badInput
  let some (y, _) := parseArg r | return badInput
  return s!"OK {showRng (mkRange x y)}"

/-- `time_range_props <range>`: dt, center, hours, days, minutes, seconds. -/
def rangePropsH : Handler := fun ws => Id.run do
  let some (r, _) := parseRng ws | return badInput
  let q := r.dt.a + r.dt.b
  return s!"OK {showTm r.dt} {showTm r.center} {fshow (q * 24.0)} {fshow q} {fshow (q * 1440.0)} {fshow (q * 86400.0)}"

/-- `time_range_split <range> <n>` -/
def rangeSplitH : Handler := fun ws => Id.run do
  let some (r, rest) := parseRng ws | return badInput
  let [ns] := rest | return badInput
  let some n := ns.toInt? | return badInput
  if n ≤ 0 then return "ERR ValueError"
  match r.split n.toNat with
  | some ps => return "OK " ++ ",".intercalate (ps.map showRng)
  | none => return badInput

/-- `time_range_window <range> <cadence> <window>` -/
def rangeWindowH : Handler := fun ws => Id.run do
  let some (r, rest) := parseRng ws | return badInput
  let some (c, rest) := parseArg rest | return badInput
  let some (w, _) := parseArg rest | return badInput
  let some cd := toDelta c | return badInput
  let some wd := toDelta w | return badInput
  match r.window cd wd with
  | some ps => return "OK " ++ ",".intercalate (ps.map showRng)
  | none => return "HANG"

/-- `time_range_walk <range> <ops>` with ops a string of `n` (`next`) and `p` (`previous`) -/
def rangeWalkH : Handler := fun ws => Id.run do
  let some (r, rest) := parseRng ws | return badInput
  let [ops] := rest | return badInput
  let mut cur := r
  for c in ops.toList do
    cur := if c == 'n' then cur.next else cur.previous
  return s!"OK {showRng cur}"

/-- `time_range_shift <range> <dt_start> <dt_end>` -/
def rangeShiftH : Handler := fun ws => Id.run do
  let some (r, rest) := parseRng ws | return badInput
  let some (a, rest) := parseArg rest | return badInput
  let some (b, _) := parseArg rest | return badInput
  let some ad := toDelta a | return badInput
  let some bd := toDelta b | return badInput
  return s!"OK {showRng (r.shift ad bd)}"

/-- `time_range_contains <range> <T a b>` -/
def rangeContainsH : Handler := fun ws => Id.run do
  let some (r, rest) := parseRng ws | return badInput
  let some (t, _) := parseTm rest | return badInput
  return if r.contains t then "true" else "false"

/-- `time_range_pair <range> <range>`: `intersects` (both ways), `==`, `!=` -/
def rangePairH : Handler := fun ws => Id.run do
  let some (r, rest) := parseRng ws | return badInput
  let some (o, _) := parseRng rest | return badInput
  let b (x : Bool) := if x then "1" else "0"
  return s!"OK {b (r.intersects o)} {b (o.intersects r)} {b (r.eq o)} {b (!r.eq o)}"

def handlersRange : List (String × Handler) :=
  [("time_range_new", rangeNewH), ("time_range_props", rangePropsH), ("time_range_split", rangeSplitH),
   ("time_range_window", rangeWindowH), ("time_range_walk", rangeWalkH), ("time_range_shift", rangeShiftH),
   ("time_range_contains", rangeContainsH), ("time_range_pair", rangePairH)]

/-- `time_get_dates <string> <string>`: `get_dates` of `TimeRange(a, b)` for two UTC strings from 1972 on. -/
def getDatesH : Handler
  | [a, b] => match parseStr a, parseStr b with
    | some x, some y =>
      match parseTimeStr x.toList, parseTimeStr y.toList with
      | some (.ok p false), some (.ok q false) =>
        if p.y < 1972 || q.y < 1972 then "UNMODELLED"
        else match getDates p q with
          | none => "ERR ValueError"
          | some ds => "OK " ++ ",".intercalate (ds.map isot)
      | _, _ => "UNMODELLED"
    | _, _ => badInput
  | _ => badInput

def handlersDates : List (String × Handler) := [("time_get_dates", getDatesH)]

def handlers : List (String × Handler) := handlersParse ++ handlersRange ++ handlersDates

end SunpyLean.Time
