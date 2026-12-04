/-!
# The TimeSeries area: a Lean model of `TimeSeriesMetaData`

Core Lean only. Source: `vendor/sunpy/sunpy/timeseries/metadata.py`.

Times are integers (seconds from an epoch). The difftest builds every `TimeRange` from whole seconds in UTC away
from leap seconds, where astropy's comparisons are exact, so the order of times is the order of the integers.
The metadata dictionaries are reduced to one integer tag, which is enough to follow which entry goes where.

## What is modelled

* `append` (`metadata.py:161-203`): the insertion position (after every entry with an earlier start) and the
  duplicate check against the entry at that position only.
* `find_indices` (`205-246`): closed time ranges and column filters.
* `_truncate` (`415-453`): the clipping of each range to a truncation range, with its exact comparisons.
* `time_range` (`500-509`): the start of the first entry and the latest end.
* `_remove_columns` (`511-538`) and `columns` (`455-464`).

## Left out

`to_string` (layout only), `update` and `get` (dictionary plumbing), and the pandas side of `TimeSeries`.
-/

namespace SunpyLean.TimeSeries

structure TR where
  s : Int
  e : Int
  deriving BEq, Repr

/-- `TimeRange(a, b)` orders its ends. -/
def mkTR (a b : Int) : TR := if a ≤ b then ⟨a, b⟩ else ⟨b, a⟩

structure Entry where
  tr : TR
  cols : List String
  tag : Nat
  deriving BEq, Repr

abbrev Meta := List Entry

/-- `append`: `pos` is one past the last entry whose start is earlier than the new start. -/
def append (m : Meta) (x : Entry) : Meta :=
  let pos := (m.zipIdx.foldl (fun p (y, i) => if x.tr.s > y.tr.s then i + 1 else p) 0)
  let dup := match m[pos]? with
    | some y => y.tr == x.tr && y.cols == x.cols
    | none => false
  if dup then m else m.take pos ++ [x] ++ m.drop pos

def findIndices (m : Meta) (t : Option Int) (col : Option String) : List Nat :=
  let byTime := m.zipIdx.filter (fun (y, _) => match t with
    | none => true
    | some t => y.tr.s ≤ t && t ≤ y.tr.e)
  (byTime.filter (fun (y, _) => match col with
    | none => true
    | some c => y.cols.contains c)).map (·.2)

/-- `_truncate`, comparison by comparison. -/
def truncate (m : Meta) (r : TR) : Meta :=
  m.filterMap fun y =>
    let (start, out1) :=
      if y.tr.s < r.s && y.tr.e > r.s then (r.s, false)
      else if y.tr.s > r.e then (y.tr.s, true)
      else (y.tr.s, false)
    let (fin, out2) :=
      if y.tr.e > r.e && start < r.e then (r.e, false)
      else if y.tr.e < r.s then (y.tr.e, true)
      else (y.tr.e, false)
    if out1 || out2 then none else some { y with tr := mkTR start fin }

def timeRange (m : Meta) : Option TR :=
  match m with
  | [] => none
  | y :: _ => some (mkTR y.tr.s (m.foldl (fun e z => if e < z.tr.e then z.tr.e else e) y.tr.e))

def removeColumns (m : Meta) (cs : List String) : Meta :=
  -- `list.remove` drops the first occurrence of each name
  (m.map fun y => { y with cols := cs.foldl (fun l c => l.erase c) y.cols }).filter (·.cols.length > 0)

/-- `sorted(set(...))`. -/
def columns (m : Meta) : List String :=
  let all := m.flatMap (·.cols)
  (all.eraseDups).mergeSort (fun a b => decide (a ≤ b))

end SunpyLean.TimeSeries
