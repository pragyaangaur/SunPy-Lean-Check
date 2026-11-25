import SunpyLean.Common.Handler
import SunpyLean.Map.Model

/-!
# `spdiff_map` handlers

Floats travel as hex bits (`parseFloat`, `fshow`), an absent value as `N`, strings with `parseStr`.
Answers are comma-separated, or `ERR <PythonClass>`.
-/

namespace SunpyLean.Map

def showPix (l : List (Int × Int)) : String :=
  if l.isEmpty then "-" else ";".intercalate (l.map fun (a, b) => s!"{a},{b}")

def parseFloats (l : List String) : Option (List Float) := l.mapM parseFloat

def pixelPairs : List Float → Option (List (Float × Float))
  | [] => some []
  | a :: b :: r => (pixelPairs r).map ((a, b) :: ·)
  | _ => none

/-- `map_bresenham x1 y1 x2 y2 kind`, kind `i` for ints and `f` for floats (a `TypeError`). -/
def hBresenham : Handler
  | [a, b, c, d, k] =>
    match a.toInt?, b.toInt?, c.toInt?, d.toInt? with
    | some x1, some y1, some x2, some y2 =>
      if k == "f" then Err.typeError.render else showPix (bresenham x1 y1 x2 y2)
    | _, _, _, _ => badInput
  | _ => badInput

/-- `map_intersected x1 y1 x2 y2`. -/
def hIntersected : Handler
  | [a, b, c, d] =>
    match parseFloat a, parseFloat b, parseFloat c, parseFloat d with
    | some x1, some y1, some x2, some y2 => showPix (intersected x1 y1 x2 y2)
    | _, _, _, _ => badInput
  | _ => badInput

/-- `map_pixelate flag x0 y0 x1 y1 ...`. -/
def hPixelate : Handler
  | f :: rest =>
    match parseFloats rest with
    | some fs => match pixelPairs fs with
      | some pts => match pixelate pts (f == "1") with
        | .ok l => showPix l
        | .error e => e.render
      | none => badInput
    | none => badInput
  | _ => badInput

def handlers : List (String × Handler) :=
  [("map_bresenham", hBresenham), ("map_intersected", hIntersected), ("map_pixelate", hPixelate)]

end SunpyLean.Map
