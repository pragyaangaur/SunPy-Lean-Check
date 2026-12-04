/-!
# The IO area: a Lean model of parts of `sunpy.io`

Core Lean only. Source files are under `vendor/sunpy/sunpy/io/`.

## What is modelled

* `_fits.py:222-282` `header_to_fits`: the decision for every key (drop as non-ASCII, drop as too long, drop as
  NaN, comment, history, plain card) and astropy's `ValueError` for non-finite floats that pass the NaN test.
  Values are reduced to their kind; ASCII is decided by astropy's `_ascii_text_re` on `str(v)`.
* `_fits.py:284-345` `extract_waveunit` for integer and string `WAVEUNIT` values and the `WAVEUNIT` comment.
* `special/srs.py:225-241` `parse_latitude` and `parse_longitude` of an SRS location such as `N16W024`.

## Left out

Reading files (astropy), the regular expressions on `WAVELNTH` comments, `genx` (a binary XDR reader).
-/

namespace SunpyLean.IO

inductive Val where
  | str (ascii : Bool) (lines : Nat)
  | int
  | float
  | floatNaN
  | floatInf
  | f32NaN
  | list
  deriving BEq, Repr

/-- The FITS keywords appended for one meta key, or the `ValueError` astropy raises. -/
def keyCards (k : String) (v : Val) : Except String (List String) :=
  let up := k.toUpper
  let commentary := up == "COMMENT" || up == "HV_COMMENT" || up == "HISTORY"
  -- COMMENT, HV_COMMENT and HISTORY are split into lines first, each line checked on its own
  let items : List Val := match v with
    | .str a n => if commentary then List.replicate (max n 1) (.str a 1) else [v]
    -- `str(v).split('\n')`: any other value becomes one ASCII line of text
    | _ => if commentary then [.str true 1] else [v]
  items.foldlM (init := []) fun acc v =>
    -- `_ascii_text_re` does not match a newline, so a multi-line string under another key is "not ASCII"
    let ascii := match v with | .str a n => a && n ≤ 1 | _ => true
    if !ascii then .ok acc
    else if k.length > 8 then .ok acc
    else if v == .floatNaN then .ok acc
    else if up == "COMMENT" || up == "HV_COMMENT" then .ok (acc ++ ["COMMENT"])
    else if up == "HISTORY" then .ok (acc ++ ["HISTORY"])
    else if v == .floatInf || v == .f32NaN then .error "ValueError"
    else .ok (acc ++ [up])

/-- astropy's `Header.append(card)` puts a plain card after the last non-commentary card, so the plain cards come
first, in order. -/
def headerToFits (h : List (String × Val)) : Except String (List String) := do
  let all ← h.foldlM (init := []) fun acc (k, v) => do pure (acc ++ (← keyCards k v))
  let isC (c : String) := c == "COMMENT" || c == "HISTORY"
  -- `add_comment` and `add_history` insert after the last card of the same keyword, so the commentary cards are
  -- grouped by keyword, in the order each keyword first appears
  let cs := all.filter isC
  let order := cs.eraseDups
  pure (all.filter (!isC ·) ++ order.flatMap (fun k => cs.filter (· == k)))

/-! ## extract_waveunit -/

inductive WU where
  | none
  | int (n : Int)
  | str (s : String)

def submultiple : Int → Option String
  | -1 => some "dm" | -2 => some "cm" | -3 => some "mm" | -6 => some "um" | -9 => some "nm"
  | -10 => some "angstrom" | -12 => some "pm" | -15 => some "fm" | -18 => some "am" | -21 => some "zm"
  | -24 => some "ym" | _ => none

def parseComment : Option String → Option String
  | some "in meters" => some "m"
  | _ => none

/-- `extract_waveunit` given `WAVEUNIT` and its comment (with `KEYCOMMENTS` present, no `WAVELNTH` comment). -/
def extractWaveunit (wu : WU) (comment : Option String) : Option String :=
  match wu with
  | .int 0 => parseComment comment
  | .int n => (submultiple n).getD (toString n)
  | .str s => some s.toLower
  | .none => parseComment comment

/-! ## SRS locations -/

def digits (s : List Char) : Option Int :=
  if s.isEmpty || !s.all Char.isDigit then none
  else some (s.foldl (fun a c => a * 10 + (c.toNat - '0'.toNat)) 0)

/-- `parse_latitude`: `{'N': 1, 'S': -1}[value[0]] * float(value[1:3])`, `None` without N or S. -/
def parseLatitude (v : String) : Except String (Option Int) :=
  let cs := v.toList
  if !(cs.contains 'N' || cs.contains 'S') then .ok none
  else match cs[0]? with
    | some 'N' => match digits ((cs.drop 1).take 2) with | some d => .ok (some d) | none => .error "ValueError"
    | some 'S' => match digits ((cs.drop 1).take 2) with | some d => .ok (some (-d)) | none => .error "ValueError"
    | _ => .error "KeyError"

/-- `parse_longitude`: `{'W': 1, 'E': -1}[value[3]] * float(value[4:])`, `None` without W or E. -/
def parseLongitude (v : String) : Except String (Option Int) :=
  let cs := v.toList
  if !(cs.contains 'W' || cs.contains 'E') then .ok none
  else match cs[3]? with
    | some 'W' => match digits (cs.drop 4) with | some d => .ok (some d) | none => .error "ValueError"
    | some 'E' => match digits (cs.drop 4) with | some d => .ok (some (-d)) | none => .error "ValueError"
    | some _ => .error "KeyError"
    | none => .error "IndexError"

end SunpyLean.IO
