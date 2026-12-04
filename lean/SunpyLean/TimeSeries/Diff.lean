import SunpyLean.Common.Handler
import SunpyLean.TimeSeries.Model

namespace SunpyLean.TimeSeries

/-- An entry is `s e tag k c1 .. ck` (columns in `sstr` form); a metadata list is `n` then `n` entries. -/
partial def parseEntries : Nat → List String → Option (Meta × List String)
  | 0, rest => some ([], rest)
  | n + 1, s :: e :: tag :: k :: rest => do
    let s ← s.toInt?
    let e ← e.toInt?
    let tag ← tag.toNat?
    let k ← k.toNat?
    let cols ← (rest.take k).mapM parseStr
    let (more, rest') ← parseEntries n (rest.drop k)
    pure (⟨mkTR s e, cols, tag⟩ :: more, rest')
  | _, _ => none

def parseMeta : List String → Option (Meta × List String)
  | n :: rest => do parseEntries (← n.toNat?) rest
  | _ => none

def showMeta (m : Meta) : String :=
  " ; ".intercalate (m.map fun y => s!"{y.tr.s} {y.tr.e} {y.tag} " ++ ",".intercalate y.cols)

/-- `ts_append <meta> <entry>`: append in order. -/
def appendH : Handler
  | xs => match parseMeta xs with
    | some (m, rest) => match parseEntries 1 rest with
      | some ([x], []) => showMeta (append m x)
      | _ => badInput
    | none => badInput

/-- `ts_find <meta> <t or -> <col or ->` -/
def findH : Handler
  | xs => match parseMeta xs with
    | some (m, [t, c]) =>
      let t := if t == "-" then none else t.toInt?
      let c := if c == "-" then none else parseStr c
      " ".intercalate ((findIndices m t c).map toString)
    | _ => badInput

/-- `ts_truncate <meta> <a> <b>` -/
def truncateH : Handler
  | xs => match parseMeta xs with
    | some (m, [a, b]) => match a.toInt?, b.toInt? with
      | some a, some b => showMeta (truncate m (mkTR a b))
      | _, _ => badInput
    | _ => badInput

/-- `ts_range <meta>` -/
def rangeH : Handler
  | xs => match parseMeta xs with
    | some (m, []) => match timeRange m with
      | some r => s!"{r.s} {r.e}"
      | none => "ERR IndexError"
    | _ => badInput

/-- `ts_remove <meta> <k> <c1..ck>`: then `columns` of the result. -/
def removeH : Handler
  | xs => match parseMeta xs with
    | some (m, k :: rest) => match k.toNat?, rest.mapM parseStr with
      | some _, some cs => let r := removeColumns m cs; showMeta r ++ " | " ++ ",".intercalate (columns r)
      | _, _ => badInput
    | _ => badInput

def handlers : List (String × Handler) :=
  [("ts_append", appendH), ("ts_find", findH), ("ts_truncate", truncateH), ("ts_range", rangeH),
   ("ts_remove", removeH)]

end SunpyLean.TimeSeries
