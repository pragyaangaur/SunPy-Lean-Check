/-!
# The scraper helpers of `sunpy.net` (`net/scraper_utils.py` and the pure parts of `net/scraper.py`)

Core Lean only. Modelled, with the same order of checks and the same error cases:

* `extract_timestep` (`net/scraper_utils.py:21-47`), `date_floor` (`:50-85`) and `get_timerange_from_exdict`
  (`:88-127`), including the Python `datetime` range checks and the `KeyError` for a missing year.
* `Scraper.__init__`, the part that builds `pattern` and `datetime_pattern` (`net/scraper.py:93-104`), on top of a model of
  `str.format(**kwargs)` with one keyword `instrument` (`ModelScraper.format`).
* `Scraper.range` (`net/scraper.py:130-152`) with `strftime` for the directives `%Y %y %m %d %j %H %M %S %b %B`, which are
  the ones a directory pattern uses, and the `relativedelta` step.
* Left out: `parse` (an extern library, `sunpy/extern/parse.py`), `filelist` and everything that opens a connection,
  `_check_timerange`, `_extract_files_meta`, `_extract_date` (dead code, not called anywhere in sunpy), `urlsplit` and
  `Scraper.now`.

Dates are civil dates in the proleptic Gregorian calendar, as Python's naive `datetime`.
-/

namespace SunpyLean.Net

/-! ## Calendar -/

def isLeap (y : Int) : Bool := (y % 4 == 0 && y % 100 != 0) || y % 400 == 0

def dim (y m : Int) : Int :=
  if m == 2 then (if isLeap y then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31

/-- Days since 0000-03-01 style epoch shift of Howard Hinnant's `days_from_civil`; only differences matter. -/
def daysFromCivil (y m d : Int) : Int :=
  let y' := if m ≤ 2 then y - 1 else y
  let era := (if y' ≥ 0 then y' else y' - 399) / 400
  let yoe := y' - era * 400
  let mp := (m + 9) % 12
  let doy := (153 * mp + 2) / 5 + d - 1
  let doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468

def civilFromDays (z0 : Int) : Int × Int × Int :=
  let z := z0 + 719468
  let era := (if z ≥ 0 then z else z - 146096) / 146097
  let doe := z - era * 146097
  let yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y := yoe + era * 400
  let doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp := (5 * doy + 2) / 153
  let d := doy - (153 * mp + 2) / 5 + 1
  let m := if mp < 10 then mp + 3 else mp - 9
  ((if m ≤ 2 then y + 1 else y), m, d)

/-- A naive `datetime`: year, month, day, hour, minute, second, microsecond. -/
structure DT where
  y : Int
  mo : Int
  d : Int
  h : Int
  mi : Int
  s : Int
  us : Int
  deriving DecidableEq, Repr

/-- Microseconds since 1970-01-01. -/
def DT.toUs (t : DT) : Int :=
  ((daysFromCivil t.y t.mo t.d * 24 + t.h) * 60 + t.mi) * 60 * 1000000 + t.s * 1000000 + t.us

def DT.ofUs (u : Int) : DT :=
  let days := u / 86400000000
  let r := u % 86400000000
  let (y, m, d) := civilFromDays days
  { y, mo := m, d, h := r / 3600000000, mi := (r / 60000000) % 60, s := (r / 1000000) % 60, us := r % 1000000 }

/-- The range check of `datetime.datetime(...)`, which raises `ValueError`. -/
def DT.valid (t : DT) : Bool :=
  1 ≤ t.y && t.y ≤ 9999 && 1 ≤ t.mo && t.mo ≤ 12 && 1 ≤ t.d && t.d ≤ dim t.y t.mo &&
  0 ≤ t.h && t.h ≤ 23 && 0 ≤ t.mi && t.mi ≤ 59 && 0 ≤ t.s && t.s ≤ 59 && 0 ≤ t.us && t.us ≤ 999999

/-- `datetime + timedelta` raises `OverflowError` outside the years 1 to 9999. -/
def DT.addUs (t : DT) (n : Int) : Option DT :=
  let r := DT.ofUs (t.toUs + n)
  if 1 ≤ r.y && r.y ≤ 9999 then some r else none

/-! ## `extract_timestep` and `date_floor` -/

/-- The unit of a `relativedelta` that `extract_timestep` returns. -/
inductive Step | sec | min | hour | day | mon | year
  deriving DecidableEq, Repr

def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- net/scraper_utils.py:21-47. The `if` chain tests `%S`, `%M`, `%H`, `%d` or `%j`, `%b` `%B` or `%m`, `%Y` or `%y`.
`%I`, `%e`, `%f` and `%W` are not tested. -/
def extractTimestep (p : String) : Option Step :=
  if has p "%S" then some .sec
  else if has p "%M" then some .min
  else if has p "%H" then some .hour
  else if has p "%d" || has p "%j" then some .day
  else if has p "%b" || has p "%B" || has p "%m" then some .mon
  else if has p "%Y" || has p "%y" then some .year
  else none

/-- net/scraper_utils.py:50-85. The seconds are taken modulo 60 first (a leap second 60 becomes 0). The timestep
`seconds=1` matches no branch and leaves the time as it is. -/
def dateFloor (t : DT) (st : Step) : DT :=
  let t := { t with s := t.s % 60, us := 0 }
  match st with
  | .sec => t
  | .min => { t with s := 0 }
  | .hour => { t with mi := 0, s := 0 }
  | .day => { t with h := 0, mi := 0, s := 0 }
  | .mon => { t with d := 1, h := 0, mi := 0, s := 0 }
  | .year => { t with mo := 1, d := 1, h := 0, mi := 0, s := 0 }

/-- `cur + relativedelta(...)` for a naive datetime: months and years first with the day clipped to the month, then the
`timedelta` part. -/
def stepAdd (t : DT) (st : Step) : Option DT :=
  match st with
  | .sec => t.addUs 1000000
  | .min => t.addUs 60000000
  | .hour => t.addUs 3600000000
  | .day => t.addUs 86400000000
  | .mon =>
      let m := t.mo + 1
      let (y, m) := if m > 12 then (t.y + 1, 1) else (t.y, m)
      if y > 9999 then none else some { t with y, mo := m, d := if t.d > dim y m then dim y m else t.d }
  | .year =>
      let y := t.y + 1
      if y > 9999 then none else some { t with y, d := if t.d > dim y t.mo then dim y t.mo else t.d }

/-! ## `strftime` -/

def monthNames : List String :=
  ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
   "December"]

def pad (n : Int) (w : Nat) : String :=
  let s := toString n
  "".pushn '0' (w - s.length) ++ s

/-- `datetime.strftime` for the directives `%Y %y %m %d %j %H %M %S %b %B`. Anything else is copied. A directive that is
not in this list never occurs in the difftest. -/
def strftime (t : DT) (p : String) : String :=
  let doy := daysFromCivil t.y t.mo t.d - daysFromCivil t.y 1 1 + 1
  let name := (monthNames.getD (t.mo - 1).toNat "")
  let rec go : List Char → String
    | '%' :: c :: r =>
        (match c with
         | 'Y' => pad t.y 4
         | 'y' => pad (t.y % 100) 2
         | 'm' => pad t.mo 2
         | 'd' => pad t.d 2
         | 'j' => pad doy 3
         | 'H' => pad t.h 2
         | 'M' => pad t.mi 2
         | 'S' => pad t.s 2
         | 'b' => (name.take 3).toString
         | 'B' => name
         | c => "%" ++ c.toString) ++ go r
    | c :: r => c.toString ++ go r
    | [] => ""
  go p.toList

/-! ## `Scraper.range` -/

inductive Err
  /-- `UnboundLocalError`: `directorypattern` is only set when the pattern contains a `/` (net/scraper.py:146-147). -/
  | unbound
  /-- `ValueError`. -/
  | value
  /-- `OverflowError`. -/
  | overflow
  /-- `KeyError`. -/
  | key
  /-- `IndexError`. -/
  | index
  deriving DecidableEq, Repr

def Err.tag : Err → String
  | .unbound => "UnboundLocalError"
  | .value => "ValueError"
  | .overflow => "OverflowError"
  | .key => "KeyError"
  | .index => "IndexError"

/-- net/scraper.py:130-152. -/
def scraperRange (dp : String) (start stop : DT) : Except Err (List String) :=
  if !(has dp "/") then .error .unbound
  else
    let dirpat := "/".intercalate ((dp.splitOn "/").dropLast) ++ "/"
    match extractTimestep dirpat with
    | none => .ok [dirpat]
    | some st =>
      match stepAdd (dateFloor stop st) st with
      | none => .error .overflow
      | some e =>
        let rec loop (fuel : Nat) (cur : DT) (acc : List String) : Except Err (List String) :=
          match fuel with
          | 0 => .ok acc.reverse
          | f + 1 =>
            if cur.toUs < e.toUs then
              match stepAdd cur st with
              | none => .error .overflow
              | some nxt => loop f nxt (strftime cur dirpat :: acc)
            else .ok acc.reverse
        loop 100000 (dateFloor start st) []

/-! ## `get_timerange_from_exdict` -/

/-- net/scraper_utils.py:88-127 on a dictionary of integer values. Returns the start and end of the time range, or the
error Python raises. Keys other than the seven it reads (`day_of_year`, `week_number`, `microsecond`, ...) are ignored. -/
def exdictRange (ex : List (String × Int)) : Except Err (DT × DT) :=
  let get (k : String) (dflt : Int) : Int := (ex.lookup k).getD dflt
  let hasK (k : String) : Bool := (ex.lookup k).isSome
  -- `datetime(*dtlist)`: the millisecond lands in the microsecond slot (net/scraper_utils.py:112-113)
  let st : DT := { y := get "year" 1, mo := get "month" 1, d := get "day" 1, h := get "hour" 0, mi := get "minute" 0,
                   s := get "second" 0, us := get "millisecond" 0 }
  if !st.valid then .error .value
  else
    let tdelta : Except Err Int :=
      if hasK "second" then .ok 1000000
      else if hasK "minute" then .ok 60000000
      else if hasK "hour" then .ok 3600000000
      else if hasK "day" then .ok 86400000000
      else if hasK "month" then
        if !(hasK "year") then .error .key else .ok (dim (get "year" 0) (get "month" 0) * 86400000000)
      else if hasK "year" then .ok ((if isLeap (get "year" 0) then 366 else 365) * 86400000000)
      else .ok 1000
    match tdelta with
    | .error e => .error e
    | .ok td =>
      match st.addUs td with
      | none => .error .overflow
      | some e1 =>
        match e1.addUs (-1000) with
        | none => .error .overflow
        | some e2 => .ok (st, e2)

/-! ## `Scraper.__init__` -/

/-- `str.format(**kwargs)` with the keyword `instrument` only. `{{` and `}}` are braces, `{instrument}` is replaced,
`{}` and `{0}` raise `IndexError`, any other name `KeyError`, an unbalanced brace `ValueError`, and a format spec on a
string value (`{instrument:4d}`) raises `ValueError`. The first error in reading order wins. -/
def pyFormat (fmt : String) (instrument : Option String) : Except Err String :=
  let rec go : Nat → List Char → String → Except Err String
    | 0, _, _ => .error .value
    | _ + 1, [], acc => .ok acc
    | n + 1, '{' :: '{' :: r, acc => go n r (acc.push '{')
    | n + 1, '}' :: '}' :: r, acc => go n r (acc.push '}')
    | _ + 1, '}' :: _, _ => .error .value
    | n + 1, '{' :: r, acc =>
        -- scan to the matching `}`, counting nested braces
        let rec scan : Nat → List Char → Int → List Char → Option (List Char × List Char)
          | 0, _, _, _ => none
          | _ + 1, [], _, _ => none
          | k + 1, '{' :: t, depth, cur => scan k t (depth + 1) ('{' :: cur)
          | k + 1, '}' :: t, depth, cur =>
              if depth == 0 then some (cur.reverse, t) else scan k t (depth - 1) ('}' :: cur)
          | k + 1, c :: t, depth, cur => scan k t depth (c :: cur)
        match scan 100000 r 0 [] with
        | none => .error .value
        | some (field, rest) =>
          let fs := String.ofList field
          let name := (fs.takeWhile (fun c => c != ':' && c != '!')).toString
          let spec := if has fs ":" then (fs.splitOn ":").drop 1 |> ":".intercalate else ""
          if has name "{" then .error .value
          else if name.isEmpty || name.all Char.isDigit then .error .index
          else if name == "instrument" then
            match instrument with
            | none => .error .key
            | some v => if spec.isEmpty then go n rest (acc ++ v) else .error .value
          else .error .key
    | n + 1, c :: r, acc => go n r (acc.push c)
  go 1000000 fmt.toList ""

/-- net/scraper.py:51-71 and 93-104. `PARSE_TIME_CONVERSIONS` in dictionary order, then the `year:2d` clash fix. Returns
`(pattern, datetime_pattern)`. -/
def parseTimeConversions : List (String × String) :=
  [("{year:4d}", "%Y"), ("{year:2d}", "%y"), ("{month:2d}", "%m"), ("{month_name:l}", "%B"),
   ("{month_name_abbr:l}", "%b"), ("{day:2d}", "%d"), ("{day_of_year:3d}", "%j"), ("{hour:2d}", "%H"),
   ("{minute:2d}", "%M"), ("{second:2d}", "%S"), ("{microsecond:6d}", "%f"), ("{millisecond:3d}", "%e"),
   ("{week_number:2d}", "%W")]

def scraperInit (fmt : String) (instrument : Option String) : Except Err (String × String) :=
  match pyFormat fmt instrument with
  | .error e => .error e
  | .ok pat =>
    let dtp := parseTimeConversions.foldl (fun s kv => s.replace kv.1 kv.2) pat
    let pat2 := if has pat "year:4d" && has pat "year:2d" then pat.replace "year:2d" ":2d" else pat
    .ok (pat2, dtp)

end SunpyLean.Net
