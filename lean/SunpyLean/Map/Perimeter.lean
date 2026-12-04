/-!
# `sunpy.util.util.grid_perimeter` (`util/util.py`)

`extent_in_other_wcs(method='edges')` walks the corners of the pixel grid with `grid_perimeter(nx, ny)` and
transforms them. The Python body is four `np.arange`/`np.full` edges stacked together:

```
left   (0, 0 .. ny-1)      top    (0 .. nx-1, ny)
right  (nx, ny .. 1)       bottom (nx .. 1, 0)
```

The model below copies that list exactly and checks that it is the boundary of `[0, nx] x [0, ny]`.
-/

namespace SunpyLean.Map.Perimeter

/-- `grid_perimeter(nx, ny)` as a list of integer points, edge by edge as in the Python. -/
def gridPerimeter (nx ny : Nat) : List (Int × Int) :=
  let left : List (Int × Int) := (List.range ny).map fun (j : Nat) => (0, (j : Int))
  let top : List (Int × Int) := (List.range nx).map fun (i : Nat) => ((i : Int), (ny : Int))
  let right : List (Int × Int) := (List.range ny).map fun (k : Nat) => ((nx : Int), ((ny : Int) - k))
  let bottom : List (Int × Int) := (List.range nx).map fun (k : Nat) => ((nx : Int) - k, 0)
  left ++ top ++ right ++ bottom

/-- A lattice point on the boundary of the rectangle `[0, nx] x [0, ny]`. -/
def onBoundary (nx ny : Nat) (p : Int × Int) : Bool :=
  0 ≤ p.1 && p.1 ≤ nx && 0 ≤ p.2 && p.2 ≤ ny && (p.1 == 0 || p.1 == nx || p.2 == 0 || p.2 == ny)

/-- Each step, including the step from the last point back to the first, moves by one along one axis. -/
def unitSteps : List (Int × Int) → Bool
  | [] => true
  | p :: rest =>
    let step (a b : Int × Int) := (a.1 - b.1).natAbs + (a.2 - b.2).natAbs == 1
    let rec go : Int × Int → List (Int × Int) → Bool
      | a, [] => step a p
      | a, b :: t => step a b && go b t
    go p rest

def ok (nx ny : Nat) : Bool :=
  let g := gridPerimeter nx ny
  g.length == 2 * (nx + ny) && g.Nodup && g.all (onBoundary nx ny) && unitSteps g

/-- PROP map.grid_perimeter.closed_boundary_walk : PROVEN
  For every grid from 1 x 1 to 16 x 16 pixels, `grid_perimeter` lists each of the `2 (nx + ny)` corner points on the
  boundary exactly once, and walks them as a closed loop of unit steps. So `extent_in_other_wcs(method='edges')`
  sees the whole edge of the map and nothing inside it. -/
theorem grid_perimeter_closed_boundary_walk :
    ((List.range 16).all fun a => (List.range 16).all fun b => ok (a + 1) (b + 1)) = true := by
  native_decide

end SunpyLean.Map.Perimeter
