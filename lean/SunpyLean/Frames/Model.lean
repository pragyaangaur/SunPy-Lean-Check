import SunpyLean.Sun.Model

/-!
# The Frames area: a Lean model of parts of `sunpy.coordinates`

Core Lean only. Source files are under `vendor/sunpy/sunpy/coordinates/`.

## What is modelled

* `wcs_utils.py:136-152` `_sunpy_frame_class_from_ctypes`: the first frame whose two ctype prefixes are all
  present, in the dictionary order of the code.
* `wcs_utils.py:166-174` the observer dispatch of `solar_frame_to_wcs_mapping`: a frame observer, the string
  `'self'`, or any other string, which leaves `observer` unbound (`UnboundLocalError`).
* `offset_frame.py:44-60` the origin and rotation that `NorthOffsetFrame` builds from the `north` coordinate.
* `utils.py:134-152, 175-262` the vector arithmetic of `GreatArc` (`v1`, `v2`, `v3`, `inner_angle`,
  `inner_angles`, `distances`, and the Cartesian points of `coordinates`), from the Cartesian start, end and
  centre that the class computes with astropy transformations (inputs of the test).

## What is left out, and why

The frame transformations themselves (`_transformations.py`, `ephemeris.py`) are long astropy and erfa chains.
They are tested by the sunpy test suite against published ephemerides and are not mirrored here.
-/

namespace SunpyLean.Frames

/-! ## ctype to frame class -/

def frameTable : List (String × List String) :=
  [("Helioprojective", ["HPLN", "HPLT"]), ("HelioprojectiveRadial", ["HRLN", "HRLT"]),
   ("HeliographicStonyhurst", ["HGLN", "HGLT"]), ("HeliographicCarrington", ["CRLN", "CRLT"]),
   ("Heliocentric", ["SOLX", "SOLY"])]

/-- `{c[:4] for c in ctypes}` then the first pair that is a subset. `none` is Python's implicit `None`. -/
def frameFromCtypes (ctypes : List String) : Option String :=
  let pre := ctypes.map (fun c => String.ofList (c.toList.take 4))
  (frameTable.find? fun (_, pair) => pair.all (pre.contains ·)).map (·.1)

/-! ## observer dispatch -/

inductive Obs where
  | frame
  | str (s : String)
  | none

/-- What `_set_wcs_aux_obs_coord` receives: `"frame"`, `"self"`, `"skip"` (no observer), or the
`UnboundLocalError` of a string other than `'self'`. -/
def observerDispatch : Obs → Except String String
  | .none => .ok "skip"
  | .frame => .ok "frame"
  | .str "self" => .ok "self"
  | .str _ => .error "UnboundLocalError"

/-! ## NorthOffsetFrame origin -/

/-- `(origin_lon, origin_lat, rotation)` in degrees; `rotation = none` is Python `None`. The raw formula. -/
def northOrigin (lon lat : Float) : Float × Float × Option Float :=
  if lat > 0.0 then (lon, lat - 90.0, none)
  else (lon - 180.0, -90.0 - lat, some 180.0)

/-- As stored by astropy: `SphericalRepresentation` wraps the longitude into `[0, 360)` (so `-2.8e-14` becomes
`360 - 2.8e-14`, which rounds to 360 and wraps to 0), then the HGS frame wraps at 180 degrees. `None` is read
back as a rotation of 0. -/
def northOriginStored (lon lat : Float) : Float × Float × Float :=
  let (x, y, r) := northOrigin lon lat
  (SunpyLean.Sun.wrapAt (SunpyLean.Sun.wrapDeg x) 180.0 360.0, y, r.getD 0.0)

/-! ## GreatArc vector arithmetic -/

abbrev V3 := Float × Float × Float

def sub (a b : V3) : V3 := (a.1 - b.1, a.2.1 - b.2.1, a.2.2 - b.2.2)
def add (a b : V3) : V3 := (a.1 + b.1, a.2.1 + b.2.1, a.2.2 + b.2.2)
def smul (a : V3) (k : Float) : V3 := (a.1 * k, a.2.1 * k, a.2.2 * k)
def sdiv (a : V3) (k : Float) : V3 := (a.1 / k, a.2.1 / k, a.2.2 / k)
/-- `np.cross` for 3-vectors. -/
def cross (a b : V3) : V3 :=
  (a.2.1 * b.2.2 - a.2.2 * b.2.1, a.2.2 * b.1 - a.1 * b.2.2, a.1 * b.2.1 - a.2.1 * b.1)
/-- `np.dot` for 3-vectors. -/
def dot (a b : V3) : Float := a.1 * b.1 + a.2.1 * b.2.1 + a.2.2 * b.2.2
/-- `np.linalg.norm` of a 3-vector: `sqrt(dot(x, x))`. -/
def norm (a : V3) : Float := Float.sqrt (dot a a)

structure Arc where
  v1 : V3
  v3 : V3
  r : Float
  angle : Float
  center : V3

def greatArc (start «end» center : V3) : Arc :=
  let v1 := sub start center
  let r := norm v1
  let v2 := sub «end» center
  let w := cross (cross v1 v2) v1
  let v3 := sdiv (smul w r) (norm w)
  let angle := Float.atan2 (norm (cross v1 v2)) (dot v1 v2)
  ⟨v1, v3, r, angle, center⟩

/-- `inner_angles`, `distances` and the Cartesian point of `coordinates` at the parameter `p`, with the cosine
as a parameter. The executable uses `Sun.cosB` (a libm call the compiler cannot merge with `sin`, see the Sun
model); properties use `Float.cos`, since `native_decide` cannot run `@[extern]` libm functions. -/
def Arc.atWith (cosF : Float → Float) (a : Arc) (p : Float) : Float × Float × V3 :=
  let t := p * a.angle
  (t, a.r * t, add (add (smul a.v1 (cosF t)) (smul a.v3 (Float.sin t))) a.center)

def Arc.at (a : Arc) (p : Float) : Float × Float × V3 := a.atWith SunpyLean.Sun.cosB p

end SunpyLean.Frames
