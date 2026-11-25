import SunpyLean.Common.Handler
import SunpyLean.Net.Model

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

def handlers : List (String × Handler) :=
  [("net_attr_eval", hAttrEval), ("net_attr_eq", hAttrEq), ("net_attr_col", hAttrCol)]

end SunpyLean.Net
