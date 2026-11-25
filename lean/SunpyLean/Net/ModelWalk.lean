import SunpyLean.Net.Model
import SunpyLean.Net.ModelScraper

/-!
# The attribute walkers of the clients (`hek/attrs.py`, `jsoc/attrs.py`, `soar/_attrs.py`, `cdaweb/walker.py`, `vso/attrs.py`)

Core Lean only. A walker turns the normal form of `Model.lean` into the query a client sends. `AttrWalker` dispatches on the
class of the second argument (`seconddispatch`), so a class with no registered creator or applier raises `TypeError`; the
model mirrors that with a match on the leaf class. Each walker is modelled exactly as written, including the shared `state`
of the HEK walker and the `+= n` bookkeeping of `Contains`.

Left out: the network clients themselves, `Cutout`, `Keyword`, `Extent` and `ValueAttr` as input, the `Time.near` value
(always `None` in the difftest), and `Distance` and `SOOP`, `Sensor` of SOAR.

A walker result is a `V`: a string, a list or an ordered dictionary. Dictionary assignment replaces a value in place.
-/

namespace SunpyLean.Net

inductive V
  | s (x : String)
  | l (xs : List V)
  | d (kvs : List (String × V))
  deriving Inhabited

partial def V.render : V → String
  | .s x => x
  | .l xs => "[" ++ ",".intercalate (xs.map render) ++ "]"
  | .d kvs => "{" ++ ",".intercalate (kvs.map fun (k, v) => k ++ "=" ++ render v) ++ "}"

/-- The error a walker raises. -/
inductive WErr | type | value
  deriving DecidableEq

def WErr.tag : WErr → String | .type => "TypeError" | .value => "ValueError"

/-- `dct[k] = v`: replace in place, else append. -/
def dset (d : List (String × V)) (k : String) (v : V) : List (String × V) :=
  if d.any (·.1 == k) then d.map (fun p => if p.1 == k then (k, v) else p) else d ++ [(k, v)]

/-- A payload as `str(value)`: `#3` is the integer 3. -/
def vstr (v : String) : String := if v.startsWith "#" then (v.drop 1).toString else v

def isDataAttr : Leaf → Bool
  | l => !(l.cls.isEvt || l.cls == .contains || l.cls == .region)

/-! ## Times -/

def baseUs : Int := daysFromCivil 2020 1 1 * 86400000000

def timeAt (lo : Int) : DT := DT.ofUs (baseUs + lo * 1000000)

def loHi (val : String) : Int × Int :=
  match val.splitOn "." with
  | a :: b :: _ => (a.toInt?.getD 0, b.toInt?.getD 0)
  | _ => (0, 0)

def fmtIso (t : DT) : String :=
  s!"{pad t.y 4}-{pad t.mo 2}-{pad t.d 2}T{pad t.h 2}:{pad t.mi 2}:{pad t.s 2}"

def fmtSp (t : DT) : String :=
  s!"{pad t.y 4}-{pad t.mo 2}-{pad t.d 2} {pad t.h 2}:{pad t.mi 2}:{pad t.s 2}"

def fmtCompact (t : DT) : String :=
  s!"{pad t.y 4}{pad t.mo 2}{pad t.d 2}{pad t.h 2}{pad t.mi 2}{pad t.s 2}"

/-- The `isot` of an `astropy.time.Time` with the default precision 3. -/
def fmtIsot (t : DT) : String := fmtIso t ++ ".000"

/-- `Wavelength` payload `ulo.uhi.min.max`, the converted bounds as a float string (`3` is `3.0`). -/
def waveMinMax (val : String) : String × String :=
  match val.splitOn "." with
  | [_, _, mn, mx] => (mn ++ ".0", mx ++ ".0")
  | _ => ("", "")

/-! ## HEK -/

/-- The walker `state` of net/hek/hek.py:132, `walker.create(query, {})`: the next `Contains` index and the next `HEKAttr`
index, absent until first used. -/
structure HSt where
  contains : Option Int := none
  hek : Option Int := none

def hekApply : T → HSt → List (String × V) → Except WErr (HSt × List (String × V))
  | .leaf l, st, dct =>
    match l.cls with
    | .contains =>
      -- net/hek/attrs.py:129-140
      let ts := if l.val.isEmpty then [] else l.val.splitOn "."
      let nid := st.contains.getD 1
      let dct := (ts.zipIdx.foldl (fun d (t, n) => dset d s!"event_type{nid + n}" (.s t)) (dset dct "type" (.s "contains")))
      let n : Int := if ts.isEmpty then 0 else ts.length - 1
      .ok ({ st with contains := some (nid + n) }, dct)
    | .time =>
      let (lo, hi) := loHi l.val
      .ok (st, dset (dset dct "event_starttime" (.s (fmtIso (timeAt lo)))) "event_endtime" (.s (fmtIso (timeAt hi))))
    | .region =>
      match l.val.splitOn "." with
      | [x1, y1, x2, y2, sys] =>
        .ok (st, dset (dset (dset (dset (dset dct "x1" (.s x1)) "y1" (.s y1)) "x2" (.s x2)) "y2" (.s y2)) "event_coordsys" (.s sys))
      | _ => .error .type
    | .evt | .ar | .fl =>
      match dct.lookup "type" with
      | some (.s "contains") => .error .value
      | _ => .ok (st, dset dct "event_type" (.s l.val))
    | .hek =>
      let nid := st.hek.getD 0
      let dct := dset (dset (dset dct s!"param{nid}" (.s l.name)) s!"operator{nid}" (.s l.op)) s!"value{nid}" (.s (vstr l.val))
      .ok ({ st with hek := some (nid + 1) }, dct)
    | _ => .error .type
  | .and xs, st, dct =>
    let rec go : List T → HSt → List (String × V) → Except WErr (HSt × List (String × V))
      | [], st, d => .ok (st, d)
      | x :: r, st, d => match hekApply x st d with
        | .ok (st', d') => go r st' d'
        | .error e => .error e
    go xs st dct
  | _, _, _ => .error .type

partial def hekCreate : T → HSt → Except WErr (HSt × List V)
  | .or xs, st =>
    let rec go : List T → HSt → List V → Except WErr (HSt × List V)
      | [], st, acc => .ok (st, acc)
      | x :: r, st, acc => match hekCreate x st with
        | .ok (st', vs) => go r st' (acc ++ vs)
        | .error e => .error e
    go xs st []
  | t, st =>
    match t with
    | .leaf l =>
      if l.cls == .time || l.cls == .region || l.cls.isEvt || l.cls == .hek || l.cls == .contains then
        (match hekApply t st [] with | .ok (st', d) => .ok (st', [.d d]) | .error e => .error e)
      else .error .type
    | .and _ => (match hekApply t st [] with | .ok (st', d) => .ok (st', [.d d]) | .error e => .error e)
    | _ => .error .type

def hekWalk (t : T) : Except WErr V := (hekCreate t {}).map (fun (_, vs) => .l vs)

/-! ## SOAR -/

def soarApply : T → List String → Except WErr (List String)
  | .leaf l, ps =>
    match l.cls with
    | .time =>
      let (lo, hi) := loHi l.val
      .ok (ps ++ [s!"begin_time>='{fmtSp (timeAt lo)}' AND begin_time<='{fmtSp (timeAt hi)}'"])
    | .level =>
      -- net/soar/_attrs.py:150-160: an int becomes `L<n>`, then the string is upper-cased
      let lv := if l.val.startsWith "#" then "L" ++ vstr l.val else l.val
      .ok (ps ++ [s!"level='{lv.toUpper}'"])
    | .instrument => .ok (ps ++ [s!"instrument='{l.val}'"])
    | .product => .ok (ps ++ [s!"descriptor='{l.val}'"])
    | .provider => .ok (ps ++ [s!"provider='{l.val}'"])
    | .detector => .ok (ps ++ [s!"Detector='{vstr l.val}'"])
    | .wave => let (mn, mx) := waveMinMax l.val; .ok (ps ++ [s!"Wavemin='{mn}' AND Wavemax='{mx}'"])
    | _ => .error .type
  | .and xs, ps =>
    let rec go : List T → List String → Except WErr (List String)
      | [], p => .ok p
      | x :: r, p => match soarApply x p with | .ok p' => go r p' | .error e => .error e
    go xs ps
  | _, _ => .error .type

/-- net/soar/_attrs.py:84-109: `create_or` makes a list of the creators of its elements, which are lists themselves. -/
partial def soarCreate : T → Except WErr V
  | .or xs => (xs.mapM soarCreate).map .l
  | t =>
    match t with
    | .leaf l => if isDataAttr l then (soarApply t []).map (fun p => .l [.l (p.map .s)]) else .error .type
    | .and _ => (soarApply t []).map (fun p => .l [.l (p.map .s)])
    | _ => .error .type

/-! ## CDAWeb -/

def cdaApply : T → List (String × V) → Except WErr (List (String × V))
  | .leaf l, d =>
    match l.cls with
    | .time =>
      let (lo, hi) := loHi l.val
      .ok (dset (dset d "begin_time" (.s (fmtIsot (timeAt lo)))) "end_time" (.s (fmtIsot (timeAt hi))))
    | .dataset => .ok (dset d "dataset" (.s (vstr l.val)))
    | _ => .error .type
  | .and xs, d =>
    let rec go : List T → List (String × V) → Except WErr (List (String × V))
      | [], p => .ok p
      | x :: r, p => match cdaApply x p with | .ok p' => go r p' | .error e => .error e
    go xs d
  | _, _ => .error .type

/-- net/cdaweb/walker.py:9-20: `create_or` collects the creators of its elements, each of which is a list. -/
partial def cdaCreate : T → Except WErr V
  | .or xs => (xs.mapM cdaCreate).map .l
  | .and xs => (cdaApply (.and xs) []).map (fun d => .l [.d d])
  | _ => .error .type

/-! ## JSOC -/

def jsocApply : T → List (String × V) → Except WErr (List (String × V))
  | .leaf l, d =>
    match l.cls with
    | .instrument => .ok (dset d "instrument" (.s l.val))
    | .detector => .ok (dset d "detector" (.s (vstr l.val)))
    | .level => .ok (dset d "level" (.s (vstr l.val)))
    | .provider => .ok (dset d "provider" (.s l.val))
    | .dataset => .ok (dset d "dataset" (.s l.val))
    | .product => .ok (dset d "product" (.s l.val))
    | .segment =>
      (match d.lookup "segment" with
       | some (.l xs) => .ok (dset d "segment" (.l (xs ++ [.s (vstr l.val)])))
       | _ => .ok (dset d "segment" (.l [.s (vstr l.val)])))
    | .primekey =>
      let (lab, v) := match l.val.splitOn "." with | [a, b] => (a, b) | _ => ("", "")
      (match d.lookup "primekey" with
       | some (.d kv) => .ok (dset d "primekey" (.d (dset kv lab (.s (vstr v)))))
       | _ => .ok (dset d "primekey" (.d [(lab, .s (vstr v))])))
    | .time =>
      let (lo, hi) := loHi l.val
      .ok (dset (dset d "start_time" (.s (fmtIsot (timeAt lo)))) "end_time" (.s (fmtIsot (timeAt hi))))
    | .wave =>
      let (mn, mx) := waveMinMax l.val
      if mn != mx then .error .value else .ok (dset d "wavelength" (.s (mn ++ " Angstrom")))
    | _ => .error .type
  | .and xs, d =>
    let rec go : List T → List (String × V) → Except WErr (List (String × V))
      | [], p => .ok p
      | x :: r, p => match jsocApply x p with | .ok p' => go r p' | .error e => .error e
    go xs d
  | _, _ => .error .type

/-- net/jsoc/attrs.py:213-230: `create_or` extends the list, so the result is a flat list of dictionaries. -/
partial def jsocCreate : T → Except WErr (List V)
  | .or xs =>
    let rec go : List T → List V → Except WErr (List V)
      | [], acc => .ok acc
      | x :: r, acc => match jsocCreate x with | .ok vs => go r (acc ++ vs) | .error e => .error e
    go xs []
  | t =>
    match t with
    | .leaf l => if isDataAttr l then (jsocApply t []).map (fun d => [.d d]) else .error .type
    | .and _ => (jsocApply t []).map (fun d => [.d d])
    | _ => .error .type

/-! ## VSO -/

/-- A leaf as the `ValueAttr` the VSO converters build (net/vso/attrs.py:178-206). -/
def vsoConv (l : Leaf) : Except WErr (List (String × V)) :=
  match l.cls with
  | .time =>
    let (lo, hi) := loHi l.val
    .ok [("time", .d [("start", .s (fmtCompact (timeAt lo))), ("end", .s (fmtCompact (timeAt hi))), ("near", .s "None")])]
  | .wave =>
    let (mn, mx) := waveMinMax l.val
    .ok [("wave", .d [("wavemin", .s mn), ("wavemax", .s mx), ("waveunit", .s "Angstrom")])]
  | .instrument => .ok [("instrument", .s l.val)]
  | .detector => .ok [("detector", .s (vstr l.val))]
  | .level => .ok [("level", .s (vstr l.val))]
  | .segment => .ok [("segment", .s (vstr l.val))]
  | .provider => .ok [("provider", .s l.val)]
  | .dataset => .ok [("dataset", .s l.val)]
  | .product => .ok [("product", .s l.val)]
  | _ => .error .type

def vsoApply : T → List (String × V) → Except WErr (List (String × V))
  | .leaf l, d => match vsoConv l with
    | .ok kvs => .ok (kvs.foldl (fun acc (k, v) => dset acc k v) d)
    | .error e => .error e
  | .and xs, d =>
    let rec go : List T → List (String × V) → Except WErr (List (String × V))
      | [], p => .ok p
      | x :: r, p => match vsoApply x p with | .ok p' => go r p' | .error e => .error e
    go xs d
  | _, _ => .error .type

partial def vsoCreate : T → Except WErr (List V)
  | .or xs =>
    let rec go : List T → List V → Except WErr (List V)
      | [], acc => .ok acc
      | x :: r, acc => match vsoCreate x with | .ok vs => go r (acc ++ vs) | .error e => .error e
    go xs []
  | t =>
    match t with
    | .leaf _ | .and _ => (vsoApply t []).map (fun d => [.d d])
    | _ => .error .type

end SunpyLean.Net
