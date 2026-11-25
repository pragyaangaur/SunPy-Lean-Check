import SunpyLean.Common.Handler
import SunpyLean.Net.Model
import SunpyLean.Net.ModelScraper
import SunpyLean.Net.ModelChain
import SunpyLean.Net.ModelWalk

/-!
# `spdiff_net` handlers

Line protocol, one case per line. Operation names start with `net_`. Expressions are written in prefix form, one
token per word, see `parseLeaf` and `parseE` in `Model.lean`.
-/

namespace SunpyLean.Net

open SunpyLean

def renderRes : Res → String
  | .ok t => t.render
  | _ => "ERR TypeError"

/-- `net_attr_eval <expr>`: the normal form of an expression of `&` and `|`. -/
def hAttrEval : Handler := fun args =>
  match parseE args with
  | some (e, []) => renderRes e.eval
  | _ => badInput

def evalBoth (args : List String) : Option (Res × Res) := do
  let (e1, r) ← parseE args
  let (e2, r) ← parseE r
  if r.isEmpty then some (e1.eval, e2.eval) else none

/-- `net_attr_eq <expr> <expr>`: `r1 == r2` of the two results. -/
def hAttrEq : Handler := fun args =>
  match evalBoth args with
  | some (.ok a, .ok b) => if tEq a b then "T" else "F"
  | some _ => "ERR TypeError"
  | none => badInput

/-- `net_attr_col <expr> <expr>`: `r1.collides(r2)`. -/
def hAttrCol : Handler := fun args =>
  match evalBoth args with
  | some (.ok a, .ok b) => if tCol a b then "T" else "F"
  | some _ => "ERR TypeError"
  | none => badInput

/-! ## Scraper -/

def renderDT (t : DT) : String :=
  s!"{pad t.y 4}-{pad t.mo 2}-{pad t.d 2}T{pad t.h 2}:{pad t.mi 2}:{pad t.s 2}.{pad t.us 6}"

def renderErr (e : Err) : String := "ERR " ++ e.tag

def stepOf : String → Option Step
  | "s" => some .sec | "m" => some .min | "h" => some .hour | "d" => some .day
  | "mo" => some .mon | "y" => some .year | _ => none

def stepTag : Option Step → String
  | none => "none" | some .sec => "s" | some .min => "m" | some .hour => "h" | some .day => "d"
  | some .mon => "mo" | some .year => "y"

/-- `net_scraper_timestep <str>` -/
def hTimestep : Handler
  | [p] => match parseStr p with
    | some s => stepTag (extractTimestep s)
    | none => badInput
  | _ => badInput

def parseDT (l : List String) : Option DT := do
  match l with
  | [a, b, c, d, e, f] =>
    let y ← a.toInt?; let mo ← b.toInt?; let dd ← c.toInt?; let h ← d.toInt?; let mi ← e.toInt?; let s ← f.toInt?
    some { y, mo, d := dd, h, mi, s, us := 0 }
  | _ => none

/-- `net_scraper_floor y mo d H M S step` -/
def hFloor : Handler := fun args =>
  match args with
  | [a, b, c, d, e, f, st] =>
    match parseDT [a, b, c, d, e, f], stepOf st with
    | some t, some st => renderDT (dateFloor t st)
    | _, _ => badInput
  | _ => badInput

/-- `net_scraper_range <datetime_pattern> y mo d H M S y mo d H M S` -/
def hRange : Handler := fun args =>
  match args with
  | [p, a1, a2, a3, a4, a5, a6, b1, b2, b3, b4, b5, b6] =>
    match parseStr p, parseDT [a1, a2, a3, a4, a5, a6], parseDT [b1, b2, b3, b4, b5, b6] with
    | some pat, some s, some e =>
      match scraperRange pat s e with
      | .ok ds => "OK " ++ "|".intercalate ds
      | .error er => renderErr er
    | _, _, _ => badInput
  | _ => badInput

def parseEx (s : String) : Option (List (String × Int)) :=
  if s == "-" then some [] else
    (s.splitOn ",").mapM fun kv =>
      match kv.splitOn "=" with
      | [k, v] => v.toInt?.map (fun n => (k, n))
      | _ => none

/-- `net_scraper_exdict k=v,k=v,...` (or `-`) -/
def hExdict : Handler
  | [s] => match parseEx s with
    | some ex => match exdictRange ex with
      | .ok (a, b) => renderDT a ++ " " ++ renderDT b
      | .error e => renderErr e
    | none => badInput
  | _ => badInput

/-- `net_scraper_init <format> <instrument or N>` -/
def hInit : Handler
  | [f, i] => match parseStr f, parseOpt parseStr i with
    | some fmt, some ins => match scraperInit fmt ins with
      | .ok (p, d) => showStr p ++ " " ++ showStr d
      | .error e => renderErr e
    | _, _ => badInput
  | _ => badInput

/-! ## Chaincode -/

def parseDigits (s : String) : Option (List Nat) :=
  if s == "-" then some [] else s.toList.mapM fun c => if c.isDigit then some (c.toNat - '0'.toNat) else none

/-- `net_chain_<op> ox oy xdelta ydelta <digits or -> <extra>...` -/
def chainArgs (args : List String) : Option (Float × Float × Float × Float × String × List String) :=
  match args with
  | ox :: oy :: xd :: yd :: code :: rest => do
    some (← parseFloat ox, ← parseFloat oy, ← parseFloat xd, ← parseFloat yd, code, rest)
  | _ => none

def showPair (a b : Float) : String := fshow a ++ " " ++ fshow b

def hChainCoords : Handler := fun args =>
  match chainArgs args with
  | some (ox, oy, xd, yd, code, []) =>
    match parseDigits code with
    | none => badInput
    | some ds => match chainCoords ox oy xd yd ds with
      | none => "ERR IndexError"
      | some c => " ".intercalate (c.map (fun p => fshow p.1)) ++ " | " ++ " ".intercalate (c.map (fun p => fshow p.2))
  | _ => badInput

def hChainBBox : Handler := fun args =>
  match chainArgs args with
  | some (ox, oy, xd, yd, code, []) =>
    match parseDigits code with
    | none => badInput
    | some ds => match chainCoords ox oy xd yd ds with
      | none => "ERR IndexError"
      | some c => let (a, b, d, e) := chainBBox c; " ".intercalate [fshow a, fshow b, fshow d, fshow e]
  | _ => badInput

def hChainMatchEnd : Handler := fun args =>
  match chainArgs args with
  | some (ox, oy, xd, yd, code, [ex, ey]) =>
    match parseDigits code, parseFloat ex, parseFloat ey with
    | some ds, some ex, some ey => match chainCoords ox oy xd yd ds with
      | none => "ERR IndexError"
      | some c => if chainMatchEnd c ex ey then "T" else "F"
    | _, _, _ => badInput
  | _ => badInput

def hChainSub : Handler := fun args =>
  match chainArgs args with
  | some (ox, oy, xd, yd, code, [mode, e0, e1]) =>
    match parseDigits code, parseFloat e0, parseFloat e1 with
    | some ds, some a, some b => match chainCoords ox oy xd yd ds with
      | none => "ERR IndexError"
      | some c => match chainSubBBox c (mode == "x") a b with
        | none => "masked"
        | some (lo, hi) => showPair lo hi
    | _, _, _ => badInput
  | _ => badInput

/-! ## Walkers -/

/-- `net_walk_<client> <expr>`: build the attribute with the operators, then run the client's walker. -/
def walkHandler (w : T → Except WErr V) : Handler := fun args =>
  match parseE args with
  | some (e, []) =>
    match e.eval with
    | .ok t => match w t with
      | .ok v => v.render
      | .error er => "ERR " ++ er.tag
    | _ => "ERR TypeError"
  | _ => badInput

def handlers : List (String × Handler) :=
  [("net_attr_eval", hAttrEval), ("net_attr_eq", hAttrEq), ("net_attr_col", hAttrCol),
   ("net_scraper_timestep", hTimestep), ("net_scraper_floor", hFloor), ("net_scraper_range", hRange),
   ("net_scraper_exdict", hExdict), ("net_scraper_init", hInit),
   ("net_chain_coords", hChainCoords), ("net_chain_bbox", hChainBBox), ("net_chain_matchend", hChainMatchEnd),
   ("net_chain_sub", hChainSub),
   ("net_walk_hek", walkHandler hekWalk), ("net_walk_soar", walkHandler soarCreate),
   ("net_walk_cdaweb", walkHandler cdaCreate), ("net_walk_jsoc", walkHandler (fun t => (jsocCreate t).map .l)),
   ("net_walk_vso", walkHandler (fun t => (vsoCreate t).map .l))]

end SunpyLean.Net
