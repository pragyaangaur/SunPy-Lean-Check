/-!
# The HELIO chaincode (`net/helio/chaincode.py`)

Core Lean only. Models `Chaincode.__init__` for a chaincode made of digits (net/helio/chaincode.py:53-65), `matchend`
(:67-68), `boundingbox` (:74-84) and `sub_boundingbox` (:94-113) with the same float operations in the same order, so that
the difftest compares bit for bit. A digit 8 or 9 raises `IndexError` (the step tables have eight entries).

Left out: a chaincode string with a character that is not a digit. `chaincode.isdigit()` is then false, the loop is
skipped, and `self.coordinates` is an uninitialised `np.ndarray`, so there is nothing to compare, see
`bugs/net-chaincode-invalid-silent.yaml`. `matchany`, `area` and `length` are also left out (`area` and `length` raise
`NotImplementedError`, `matchany` is `np.allclose`).
-/

namespace SunpyLean.Net

def xSteps : List Int := [-1, -1, 0, 1, 1, 1, 0, -1]
def ySteps : List Int := [0, -1, -1, -1, 0, 1, 1, 1]

/-- The `(x, y)` columns of `self.coordinates`. Every step is `prev + step * delta`, where Python computes
`x_steps[k] * xdelta` first. -/
def chainCoords (ox oy xd yd : Float) (digits : List Nat) : Option (List (Float × Float)) :=
  let rec go : List Nat → Float × Float → List (Float × Float) → Option (List (Float × Float))
    | [], _, acc => some acc.reverse
    | k :: r, (x, y), acc =>
      match xSteps[k]?, ySteps[k]? with
      | some a, some b =>
        let nx := x + Float.ofInt a * xd
        let ny := y + Float.ofInt b * yd
        go r (nx, ny) ((nx, ny) :: acc)
      | _, _ => none
  go digits (ox, oy) [(ox, oy)]

/-- `np.min` and `np.max` over a row propagate a NaN. -/
def npMin (l : List Float) : Float :=
  if l.any Float.isNaN then 0.0 / 0.0 else l.foldl (fun a b => if b < a then b else a) (l.headD 0.0)

def npMax (l : List Float) : Float :=
  if l.any Float.isNaN then 0.0 / 0.0 else l.foldl (fun a b => if b > a then b else a) (l.headD 0.0)

/-- `boundingbox`: `[[xmin, xmax], [ymin, ymax]]`, returned as `(xmin, xmax, ymin, ymax)`. -/
def chainBBox (c : List (Float × Float)) : Float × Float × Float × Float :=
  (npMin (c.map Prod.fst), npMax (c.map Prod.fst), npMin (c.map Prod.snd), npMax (c.map Prod.snd))

/-- `matchend(end)`: `np.all(np.equal(coordinates[:, -1], end))`. -/
def chainMatchEnd (c : List (Float × Float)) (ex ey : Float) : Bool :=
  match c.getLast? with
  | some (x, y) => x == ex && y == ey
  | none => false

/-- `sub_boundingbox`: with `byX` the mask is on the x row and the values are the y row (`xedge` given), otherwise the
reverse. `none` is the masked constant, returned when no entry is inside the edge. -/
def chainSubBBox (c : List (Float × Float)) (byX : Bool) (e0 e1 : Float) : Option (Float × Float) :=
  let sel := c.filterMap fun (x, y) =>
    let m := if byX then x else y
    let v := if byX then y else x
    if m ≥ e0 && m ≤ e1 then some v else none
  if sel.isEmpty then none else some (npMin sel, npMax sel)

end SunpyLean.Net
