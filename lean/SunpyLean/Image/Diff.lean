import SunpyLean.Common.Handler
import SunpyLean.Image.Model

namespace SunpyLean.Image

def showList (xs : List Float) : String := " ".intercalate (xs.map fshow)

/-- `image_coords linear|spline <n> <d> <offset> <m1>` -/
def coordsH : Handler
  | [k, n, d, o, m] => match parseFloat n, parseFloat d, parseFloat o, parseFloat m with
    | some n, some d, some o, some m =>
      if k == "linear" then showList (linearCoords n d o m)
      else if k == "spline" then showList (splineCoords n d o m) else badInput
    | _, _, _, _ => badInput
  | _ => badInput

/-- `image_super <h> <w> <d0> <d1> <o0> <o1>` -/
def superH : Handler
  | xs => match xs.mapM String.toInt? with
    | some [h, w, d0, d1, o0, o1] =>
      if d0 == 0 || d1 == 0 then "ERR ZeroDivisionError" else
      match superShape h w d0 d1 o0 o1 with
      | some (a, b, c, d) => s!"{a} {b} {c} {d}"
      | none => "ERR ValueError"
    | _ => badInput

/-- `image_affine <m00> <m01> <m10> <m11> <scale> <ny> <nx> <recenter 0|1> [<cx> <cy>]` -/
def affineH : Handler
  | a :: b :: c :: d :: s :: ny :: nx :: r :: rest =>
    match parseFloat a, parseFloat b, parseFloat c, parseFloat d, parseFloat s, ny.toNat?, nx.toNat? with
      | some a, some b, some c, some d, some s, some ny, some nx =>
        let ctr := match rest.mapM parseFloat with
          | some [x, y] => some (x, y)
          | _ => none
        let (p, q, u, v, sx, sy) := affineShift a b c d s ny nx ctr (r == "1")
        showList [p, q, u, v, sx, sy]
      | _, _, _, _, _, _, _ => badInput
  | _ => badInput

/-- `image_order <n>` -/
def orderH : Handler
  | [n] => match n.toNat? with
    | some n => match checkOrder n with | .ok () => "OK" | .error m => "ERR " ++ m
    | none => badInput
  | _ => badInput

def handlers : List (String × Handler) :=
  [("image_coords", coordsH), ("image_super", superH), ("image_affine", affineH), ("image_order", orderH)]

end SunpyLean.Image
