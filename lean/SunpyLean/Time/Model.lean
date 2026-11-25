import SunpyLean.Common.Handler

/-!
# Time model, part 1: string parsing (`time/time.py`)

What is modelled, and from where (all paths relative to `vendor/sunpy/sunpy/`):

* `time.py:94-129` `_regex_parse_time`, with sunpy's own regular expression pieces (`REGEX`, `time.py:30-41`),
  the `$` anchor, the stripping of excess microsecond zeros, and the `24:00:00` rewrite.
* `time.py:132-150` `find_time`.
* `time.py:206-248` the format loop of `convert_time_str` for a single string, `TIME_FORMAT_LIST` (`time.py:44-82`),
  including the scale `tai` rule.
* `time.py:361-385` `is_time_in_given_format`, `time.py:388-397` `julian_centuries` (for string input).

Python's `datetime.strptime` and astropy's `Time.strptime` (which calls the standard library's `_strptime._strptime`)
are part of the path, so the alternatives that the standard library compiles for `%Y %m %d %H %M %S %f %j %b`
are mirrored (`candB`), in the order Python 3.14 tries them. The `re` engine's first-match, backtracking and
greedy behaviour is mirrored by `matchToks`.

What the model leaves out, and why:

* `parse_time` of non-strings, lists, `'now'`, and every format directive other than the ones above. Strings are
  restricted to ASCII (Python's `\d` also matches other Unicode digits).
* The astropy fallback when no sunpy format matches. The model answers `FALLBACK`, and the difftest checks that
  real sunpy also took the fallback (it patches `convert_time.dispatch` to see this).
* Seconds `60` and `61` other than `23:59:60` on a real leap-second day. erfa accepts them on any day and
  carries them over to the next minute. That is astropy's behaviour and the model answers `UNMODELLED`.
* UTC before 1972 for `24:00:00` and for Julian dates (erfa scales the day by the drift rate there).

The leap-second table is erfa's (27 insertions from 1972-06-30 to 2016-12-31).
-/

namespace SunpyLean.Time

/-! ## Calendar helpers -/

def isLeapYear (y : Int) : Bool := (y % 4 == 0 && y % 100 != 0) || y % 400 == 0

def daysInMonth (y m : Int) : Int :=
  if m == 2 then (if isLeapYear y then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31

/-- Days since 1970-01-01 (proleptic Gregorian). -/
def daysFromCivil (y m d : Int) : Int :=
  let y' := if m ≤ 2 then y - 1 else y
  let era := y' / 400
  let yoe := y' - era * 400
  let mp := (m + 9) % 12
  let doy := (153 * mp + 2) / 5 + d - 1
  let doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468

def civilFromDays (z0 : Int) : Int × Int × Int :=
  let z := z0 + 719468
  let era := z / 146097
  let doe := z - era * 146097
  let yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y := yoe + era * 400
  let doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp := (5 * doy + 2) / 153
  let d := doy - (153 * mp + 2) / 5 + 1
  let m := if mp < 10 then mp + 3 else mp - 9
  ((if m ≤ 2 then y + 1 else y), m, d)

/-- The 27 UTC days that end with an inserted leap second (erfa's `dat` table). -/
def leapDays : List (Int × Int × Int) :=
  [(1972,6,30),(1972,12,31),(1973,12,31),(1974,12,31),(1975,12,31),(1976,12,31),(1977,12,31),(1978,12,31),
   (1979,12,31),(1981,6,30),(1982,6,30),(1983,6,30),(1985,6,30),(1987,12,31),(1989,12,31),(1990,12,31),
   (1992,6,30),(1993,6,30),(1994,6,30),(1995,12,31),(1997,6,30),(1998,12,31),(2005,12,31),(2008,12,31),
   (2012,6,30),(2015,6,30),(2016,12,31)]

def isLeapDate (y m d : Int) : Bool := leapDays.any fun (a, b, c) => a == y && b == m && c == d

/-! ## Tokens and a small backtracking matcher -/

inductive Tok where
  | lit (c : Char)
  | dir (c : Char)
  deriving BEq, Repr

def tokenize : List Char → List Tok
  | '%' :: c :: r => .dir c :: tokenize r
  | c :: r => .lit c :: tokenize r
  | [] => []

def isDig (c : Char) : Bool := '0' ≤ c && c ≤ '9'
def isAlpha (c : Char) : Bool := ('a' ≤ c && c ≤ 'z') || ('A' ≤ c && c ≤ 'Z')
def isWs (c : Char) : Bool := c == ' ' || c == '\t' || c == '\n' || c == '\r' || c.toNat == 11 || c.toNat == 12

def nLead (p : Char → Bool) (cs : List Char) : Nat := (cs.takeWhile p).length

/-- `n, n-1, ..., 1`: the lengths a greedy quantifier tries. -/
def descFrom (n : Nat) : List Nat := (List.range n).reverse.map (· + 1)

/-- The lengths at which each alternative of an alternation matches the front of `r`, in order. -/
def altLens (alts : List (List (Char → Bool))) (r : List Char) : List Nat :=
  alts.filterMap fun a =>
    if a.length ≤ r.length && (List.zip a r).all (fun (p, c) => p c) then some a.length else none

/-- Candidate lengths of sunpy's own regular expressions (`REGEX`, `time.py:30-41`), in the order the engine tries them. -/
def candA : Tok → List Char → List Nat
  | .lit c, r => if r.head? == some c then [1] else []
  | .dir 'Y', r => if nLead isDig r ≥ 4 then [4] else []
  | .dir 'j', r => if nLead isDig r ≥ 3 then [3] else []
  | .dir c, r =>
      if c == 'm' || c == 'd' || c == 'H' || c == 'M' || c == 'S' then descFrom (min 2 (nLead isDig r))
      else if c == 'f' then descFrom (nLead isDig r)
      else if c == 'b' then descFrom (nLead isAlpha r)
      else []

def eqc (a : Char) : Char → Bool := fun c => c == a
def rng (lo hi : Char) : Char → Bool := fun c => lo ≤ c && c ≤ hi

def monthNames : List String :=
  ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

/-- Candidate lengths of the regular expressions of Python 3.14's `_strptime.TimeRE` (case-insensitive). -/
def candB : Tok → List Char → List Nat
  | .lit c, r =>
      if isWs c then descFrom (nLead isWs r)
      else if (r.head?.map fun x => x.toLower == c.toLower) == some true then [1] else []
  | .dir 'Y', r => altLens [[isDig, isDig, isDig, isDig]] r
  | .dir 'm', r => altLens [[eqc '1', rng '0' '2'], [eqc '0', rng '1' '9'], [rng '1' '9']] r
  | .dir 'd', r =>
      altLens [[eqc '3', rng '0' '1'], [rng '1' '2', isDig], [eqc '0', rng '1' '9'], [rng '1' '9'],
               [eqc ' ', rng '1' '9']] r
  | .dir 'H', r => altLens [[eqc '2', rng '0' '3'], [rng '0' '1', isDig], [isDig], [eqc ' ', isDig]] r
  | .dir 'M', r => altLens [[rng '0' '5', isDig], [isDig]] r
  | .dir 'S', r => altLens [[eqc '6', rng '0' '1'], [rng '0' '5', isDig], [isDig]] r
  | .dir 'f', r => descFrom (min 6 (nLead isDig r))
  | .dir 'j', r =>
      altLens [[eqc '3', eqc '6', rng '0' '6'], [eqc '3', rng '0' '5', isDig], [rng '1' '2', isDig, isDig],
               [eqc '0', rng '1' '9', isDig], [eqc '0', eqc '0', rng '1' '9'], [rng '1' '9', isDig],
               [eqc '0', rng '1' '9'], [rng '1' '9']] r
  | .dir 'b', r =>
      if r.length ≥ 3 && monthNames.contains (String.ofList (r.take 3)).toLower then [3] else []
  | .dir _, _ => []

/-- A capture: the directive, the start and the length. -/
abbrev Cap := Char × Nat × Nat

/-- First match of the tokens at the front of `rest` (depth first, alternatives in order, as `re` does).
Returns the captures and the end position. `fin` decides whether the end position is acceptable (`$`). -/
def matchAux (cands : Tok → List Char → List Nat) (fin : Nat → Bool) :
    List Tok → List Char → Nat → List Cap → Option (List Cap × Nat)
  | [], _, pos, acc => if fin pos then some (acc.reverse, pos) else none
  | t :: ts, rest, pos, acc =>
      (cands t rest).findSome? fun n =>
        matchAux cands fin ts (rest.drop n) (pos + n)
          (match t with | .dir c => (c, pos, n) :: acc | .lit _ => acc)

def matchToks (cands : Tok → List Char → List Nat) (fin : Nat → Bool) (toks : List Tok) (s : List Char) :
    Option (List Cap × Nat) :=
  matchAux cands fin toks s 0 []

def capOf (c : Char) (caps : List Cap) : Option (Nat × Nat) :=
  (caps.find? fun x => x.1 == c).map fun x => (x.2.1, x.2.2)

def slice (s : List Char) (st l : Nat) : List Char := (s.drop st).take l

def digitsToNat (cs : List Char) : Nat := cs.foldl (fun a c => a * 10 + (c.toNat - '0'.toNat)) 0

/-! ## `_regex_parse_time` -/

/-- The four outcomes of `_regex_parse_time` (`time.py:94-129`). -/
inductive RP where
  /-- `return None, None`. -/
  | noMatch
  /-- `raise ValueError` for hour 24 with a nonzero minute, second or microsecond. -/
  | valueErr
  /-- `AttributeError: 'NoneType' has no attribute 'group'` if the second `re.match` fails. -/
  | attrErr
  | ok (inp : List Char) (addDay : Bool)
  deriving Repr

def regexParse (fmt inp : List Char) : RP :=
  let toks := tokenize fmt
  let n := inp.length
  -- `re.match(f"{format}$", inp)`: `$` also matches before one final newline
  let fin := fun p => p == n || (p + 1 == n && inp.getLast? == some '\n')
  match matchToks candA fin toks inp with
  | none => .noMatch
  | some (caps, _) =>
    -- excess microsecond digits: `re.match(r"\d{6}0+", micro)` is not anchored at the end
    let step1 : Option (List Char × List Cap) :=
      match capOf 'f' caps with
      | some (s, l) =>
          let micro := slice inp s l
          if micro.length ≥ 7 && micro[6]? == some '0' then
            let inp' := inp.take s ++ micro.take 6 ++ inp.drop (s + l)
            (matchToks candA (fun _ => true) toks inp').map fun (c, _) => (inp', c)
          else some (inp, caps)
      | none => some (inp, caps)
    match step1 with
    | none => .attrErr
    | some (inp1, caps1) =>
      match capOf 'H' caps1 with
      | some (s, l) =>
        if slice inp1 s l == ['2', '4'] then
          let allZero := ['M', 'S', 'f'].all fun g =>
            match capOf g caps1 with
            | none => true
            | some (s2, l2) => digitsToNat (slice inp1 s2 l2) == 0
          if allZero then .ok (inp1.take s ++ ['0', '0'] ++ inp1.drop (s + l)) true else .valueErr
        else .ok inp1 false
      | none => .ok inp1 false

/-! ## `_strptime._strptime` and what `datetime` and `Time` do with it -/

/-- Year, month, day, hour, minute, second and microsecond. -/
structure DT where
  y : Int
  mo : Int
  d : Int
  h : Int
  mi : Int
  s : Int
  us : Int
  deriving BEq, Repr

/-- Python's `_strptime._strptime` for the directives `%Y %m %d %H %M %S %f %j %b`. `none` is a `ValueError`. -/
def strptimeRaw (fmt s : List Char) : Option DT := do
  let toks := tokenize fmt
  let (caps, e) ← matchToks candB (fun _ => true) toks s
  if e != s.length then none  -- "unconverted data remains"
  let get (c : Char) : Option Nat := (capOf c caps).map fun (st, l) => digitsToNat (slice s st l)
  let year : Int := (get 'Y').map Int.ofNat |>.getD 1900
  let month : Int ←
    match capOf 'b' caps with
    | some (st, l) =>
        let nm := (String.ofList (slice s st l)).toLower
        some ((monthNames.findIdx? (· == nm)).map (fun i => (i : Int) + 1) |>.getD 1)
    | none => some ((get 'm').map Int.ofNat |>.getD 1)
  let day : Int := (get 'd').map Int.ofNat |>.getD 1
  let hour : Int := (get 'H').map Int.ofNat |>.getD 0
  let mi : Int := (get 'M').map Int.ofNat |>.getD 0
  let sec : Int := (get 'S').map Int.ofNat |>.getD 0
  let us : Int :=
    match capOf 'f' caps with
    | some (st, l) => (digitsToNat (slice s st l ++ List.replicate (6 - l) '0') : Nat)
    | none => 0
  if year < 1 || year > 9999 then none
  match get 'j' with
  | some j =>
      let z := daysFromCivil year 1 1 + ((j : Int) - 1)
      let (y2, m2, d2) := civilFromDays z
      if y2 > 9999 then none
      else some ⟨y2, m2, d2, hour, mi, sec, us⟩
  | none =>
      if day > daysInMonth year month then none
      else some ⟨year, month, day, hour, mi, sec, us⟩

/-- `datetime.strptime` (`is_time_in_given_format`, `find_time`): the `datetime` constructor rejects seconds 60 and 61. -/
def strptimeDatetime (fmt s : List Char) : Option DT :=
  match strptimeRaw fmt s with
  | some t => if t.s > 59 then none else some t
  | none => none

def pad (n : Nat) (w : Nat) : String :=
  let s := toString n
  String.ofList (List.replicate (w - s.length) '0') ++ s

/-- astropy's `isot` with `precision=6`; the year is printed without padding, as astropy does. -/
def isot (t : DT) : String :=
  s!"{t.y}-{pad t.mo.toNat 2}-{pad t.d.toNat 2}T{pad t.h.toNat 2}:{pad t.mi.toNat 2}:{pad t.s.toNat 2}.{pad t.us.toNat 6}"

/-! ## `parse_time` for one string -/

def formatList : List String :=
  ["%Y-%m-%dT%H:%M:%S.%f", "%Y/%m/%dT%H:%M:%S.%f", "%Y-%m-%dT%H:%M:%S.%fZ", "%Y-%m-%dT%H:%M:%S",
   "%Y/%m/%dT%H:%M:%S", "%Y-%m-%dT%H:%M:%SZ", "%Y-%m-%dT%H%M%SZ", "%Y-%m-%dT%H%M%S",
   "%Y%m%dT%H%M%S.%f", "%Y%m%dT%H%M", "%Y%m%dT%H%M%S", "%Y/%m/%d %H:%M:%S", "%Y/%m/%d %H:%M",
   "%Y/%m/%d %H:%M:%S.%f", "%Y-%m-%d %H:%M:%S.%f", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M",
   "%Y-%b-%d %H:%M:%S.%f", "%Y-%b-%d %H:%M:%S", "%Y-%b-%d %H:%M", "%Y-%b-%d", "%Y-%m-%d", "%Y/%m/%d",
   "%d-%b-%Y", "%d-%b-%Y %H:%M:%S", "%d-%b-%Y %H:%M:%S.%f", "%Y%m%d_%H%M", "%Y%m%d_%H%M%S",
   "%Y:%j:%H:%M:%S", "%Y:%j:%H:%M:%S.%f", "%Y%m%d%H%M", "%Y%m%d%H%M%S", "%Y.%m.%d_%H:%M:%S_TAI",
   "%Y.%m.%d_%H:%M:%S.%f_TAI", "%Y.%m.%d_%H:%M:%S_UTC", "%Y.%m.%d_%H:%M:%S", "%Y/%m/%dT%H:%M"]

def isInfix (needle hay : List Char) : Bool :=
  (List.range (hay.length + 1)).any fun i => ((hay.drop i).take needle.length) == needle

/-- What `Time.strptime(ts, fmt)` gives, then optionally `+ TimeDelta(1 day)`: the calendar value and the scale,
`none` for a `ValueError`, or `some none` for a case outside the model. -/
inductive TimeOut where
  | ok (t : DT) (tai : Bool)
  | err
  | unmodelled
  deriving Repr

def nextDay (t : DT) : DT :=
  let (y, m, d) := civilFromDays (daysFromCivil t.y t.mo t.d + 1)
  { t with y := y, mo := m, d := d }

/-- `t + 86400 s` for a UTC calendar time from 1972 on: a leap-second day is 86401 s long, so a time on a
leap-second day more than a second into the day lands one second earlier on the next day. -/
def addSiDay (t : DT) : DT :=
  if isLeapDate t.y t.mo t.d then
    let e := ((t.h * 60 + t.mi) * 60 + t.s) * 1000000 + t.us
    if e + 86400000000 < 86401000000 then
      let r := e + 86400000000 - 86400000000
      { t with h := 23, mi := 59, s := 60 + r / 1000000, us := r % 1000000 }
    else
      let r := e - 1000000
      let n := nextDay t
      { n with h := r / 3600000000, mi := r / 60000000 % 60, s := r / 1000000 % 60, us := r % 1000000 }
  else nextDay t

/-- `Time(isot string)` after `_strptime`, then the optional extra day (`time.py:230-234`). The extra day is
`TimeDelta(1 day)`, 86400 SI seconds, added to the parsed time, which is not midnight when the digits of an
unseparated format regroup after the hour was rewritten to `00`. -/
def finishTime (t : DT) (tai addDay : Bool) : TimeOut :=
  if t.s ≥ 60 then
    if !tai && !addDay && t.h == 23 && t.mi == 59 && t.s == 60 && isLeapDate t.y t.mo t.d then .ok t false
    else .unmodelled
  else if !tai && t.y < 1972 && (addDay || t.y ≥ 1960) then .unmodelled
  else if addDay then
    if tai then .ok (nextDay t) true else .ok (addSiDay t) false
  else .ok t tai

/-- `convert_time_str` for a single string. `none` is the astropy fallback. -/
def parseTimeStr (inp : List Char) : Option TimeOut :=
  let tai := isInfix "TAI".toList inp
  let rec go : List String → Option TimeOut
    | [] => none
    | f :: fs =>
      let fl := f.toList
      match regexParse fl inp with
      | .noMatch => go fs
      | .valueErr => go fs
      | .attrErr => some .err
      | .ok ts add =>
        match strptimeRaw fl ts with
        | none => go fs
        | some t =>
          match finishTime t tai add with
          | .err => go fs
          | r => some r
  go formatList

def showTimeOut : Option TimeOut → String
  | none => "FALLBACK"
  | some (.ok t tai) => s!"OK {if tai then "tai" else "utc"} {isot t}"
  | some .err => "ERR AttributeError"
  | some .unmodelled => "UNMODELLED"

/-! ## `find_time` -/

/-- `re.finditer` over sunpy's expression, then `datetime.strptime` of each hit (`time.py:132-150`). -/
def findTime (fmt s : List Char) : List DT :=
  let toks := tokenize fmt
  let rec go : Nat → Nat → List DT
    | 0, _ => []
    | fuel + 1, pos =>
      if pos > s.length then []
      else
        match matchToks candA (fun _ => true) toks (s.drop pos) with
        | none => go fuel (pos + 1)
        | some (_, e) =>
          if e == 0 then go fuel (pos + 1)
          else
            let hit := (s.drop pos).take e
            match strptimeDatetime fmt hit with
            | some t => t :: go fuel (pos + e)
            | none => go fuel (pos + e)
  go (s.length + 2) 0

/-! ## `julian_centuries` -/

/-- `numpy.round`: halves go to the even neighbour. -/
def roundEven (x : Float) : Float :=
  if x - x.floor == 0.5 then 2 * (x / 2).round else x.round

def twoSum (a b : Float) : Float × Float :=
  let x := a + b
  let eb := x - a
  let ea := x - eb
  (x, (a - ea) + (b - eb))

def split (a : Float) : Float × Float :=
  let c := 134217729.0 * a
  let abig := c - a
  let ah := c - abig
  (ah, a - ah)

def twoProduct (a b : Float) : Float × Float :=
  let x := a * b
  let (ah, al) := split a
  let (bh, bl) := split b
  let y1 := ah * bh
  let y := x - y1
  let y2 := al * bh
  let y := y - y2
  let y3 := ah * bl
  let y := y - y3
  let y4 := al * bl
  (x, y4 - y)

def sgn (x : Float) : Float := if x > 0 then 1 else if x < 0 then -1 else 0

/-- astropy's `day_frac` (`time/utils.py:19-76`). -/
def dayFrac (val1 val2 : Float) (factor divisor : Option Float := none) : Float × Float :=
  let (s12, e12) := twoSum val1 val2
  let (s12, e12) :=
    match factor with
    | none => (s12, e12)
    | some f =>
        let (s, carry) := twoProduct s12 f
        let carry := carry + e12 * f
        twoSum s carry
  let (s12, e12) :=
    match divisor with
    | none => (s12, e12)
    | some dv =>
        let q1 := s12 / dv
        let (p1, p2) := twoProduct q1 dv
        let (d1, d2) := twoSum s12 (-p1)
        let d2 := d2 + e12
        let d2 := d2 - p2
        let q2 := (d1 + d2) / dv
        twoSum q1 q2
  let day := roundEven s12
  let (frac, check) := twoSum (s12 - day) e12
  let excess := if frac * sgn check != 0.5 then roundEven frac else roundEven (frac + 2 * check)
  let day := day + excess
  let frac := s12 - day
  let frac := frac + e12
  (day, frac)

/-- The `jd1, jd2` astropy builds for a UTC time at or after 1972 (erfa `dtf2d`, then `day_frac`):
`(60 (60 h + m) + s) / day length`, with the day 86401 s long on a leap-second day. -/
def jdPair (t : DT) : Float × Float :=
  let mjd := daysFromCivil t.y t.mo t.d + 40587
  let sec : Float := Float.ofInt t.s + Float.ofInt t.us / 1000000.0
  let len : Float := if isLeapDate t.y t.mo t.d then 86401.0 else 86400.0
  let tod := (60.0 * (60.0 * Float.ofInt t.h + Float.ofInt t.mi) + sec) / len
  dayFrac (2400000.5 + Float.ofInt mjd) tod

def julianCenturiesOf (t : DT) : Float :=
  let (j1, j2) := jdPair t
  (j1 + j2 - 2415020.0) / 36525.0

end SunpyLean.Time
