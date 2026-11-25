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

def parseOF (s : String) : Option (Option Float) := parseOpt parseFloat s

def fl (x : Float) : String := fshow x

/-- `map_validate cunit1 cunit2`: construct a map with these raw `CUNIT` strings (`N` for absent). -/
def hValidate : Handler
  | [a, b] =>
    match parseOpt parseStr a, parseOpt parseStr b with
    | some c1, some c2 => match validate c1 c2 with
      | .ok _ => "OK"
      | .error e => e.render
    | _, _ => badInput
  | _ => badInput

/-- The 13 arguments `pc11 pc12 pc21 pc22 cd11 cd12 cd21 cd22 cdelt1 cdelt2 crota2 u1 u2`. -/
def parseHdr13 : List String → Option (Except Err Hdr)
  | [a, b, c, d, e, f, g, h, i, j, k, u1, u2] => do
    let pc11 ← parseOF a; let pc12 ← parseOF b; let pc21 ← parseOF c; let pc22 ← parseOF d
    let cd11 ← parseOF e; let cd12 ← parseOF f; let cd21 ← parseOF g; let cd22 ← parseOF h
    let cdelt1 ← parseOF i; let cdelt2 ← parseOF j; let crota2 ← parseOF k
    let s1 ← parseStr u1; let s2 ← parseStr u2
    pure (match validate (some s1) (some s2) with
      | .error e => .error e
      | .ok (x, y) => .ok { pc11, pc12, pc21, pc22, cd11, cd12, cd21, cd22, cdelt1, cdelt2, crota2, u1 := x, u2 := y })
  | _ => none

def hScale : Handler := fun args =>
  match parseHdr13 args with
  | none => badInput
  | some (.error e) => e.render
  | some (.ok h) => match scaleVals h with
    | .error e => e.render
    | .ok (a, b) => s!"{fl a},{h.u1.name} / pix,{fl b},{h.u2.name} / pix"

def hRotation : Handler := fun args =>
  match parseHdr13 args with
  | none => badInput
  | some (.error e) => e.render
  | some (.ok h) => match rotationMatrix h with
    | .error e => e.render
    | .ok (a, b, c, d) => s!"{fl a},{fl b},{fl c},{fl d}"

/-- `map_refpixel crpix1 crpix2 naxis1 naxis2 ny nx`. -/
def hRefPixel : Handler
  | [a, b, c, d, ny, nx] =>
    match parseOF a, parseOF b, parseOF c, parseOF d, ny.toNat?, nx.toNat? with
    | some crpix1, some crpix2, some naxis1, some naxis2, some ny, some nx =>
      let (x, y) := referencePixel { crpix1, crpix2, naxis1, naxis2 } ny nx
      s!"{fl x},{fl y}"
    | _, _, _, _, _, _ => badInput
  | _ => badInput

/-- The 14 optional floats `pc11 pc12 pc21 pc22 cd11 cd12 cd21 cd22 cdelt1 cdelt2 crpix1 crpix2 naxis1 naxis2`. -/
def parseHdr14 (l : List String) : Option Hdr :=
  match l.mapM parseOF with
  | some [pc11, pc12, pc21, pc22, cd11, cd12, cd21, cd22, cdelt1, cdelt2, crpix1, crpix2, naxis1, naxis2] =>
    some { pc11, pc12, pc21, pc22, cd11, cd12, cd21, cd22, cdelt1, cdelt2, crpix1, crpix2, naxis1, naxis2 }
  | _ => none

def showOF (x : Option Float) : String := match x with | none => "N" | some v => fshow v

def showOut (o : Out) : String :=
  let h := o.hdr
  s!"{o.rows},{o.cols};" ++ ",".intercalate ([h.cdelt1, h.cdelt2, h.cd11, h.cd12, h.cd21, h.cd22, h.pc11, h.pc12,
    h.pc21, h.pc22, h.crpix1, h.crpix2, h.naxis1, h.naxis2].map showOF)

def showOutR : Except Err Out → String
  | .ok o => showOut o
  | .error e => e.render

/-- `map_superpixel ny nx <14 header floats> dx dy ox oy`. -/
def hSuperpixel : Handler := fun args =>
  match args with
  | ny :: nx :: rest =>
    if rest.length != 18 then badInput else
    match ny.toNat?, nx.toNat?, parseHdr14 (rest.take 14), parseFloats (rest.drop 14) with
    | some ny, some nx, some h, some [dx, dy, ox, oy] => showOutR (superpixel h ny nx dx dy ox oy)
    | _, _, _, _ => badInput
  | _ => badInput

/-- `map_resample ny nx <14 header floats> dx dy`. -/
def hResample : Handler := fun args =>
  match args with
  | ny :: nx :: rest =>
    if rest.length != 16 then badInput else
    match ny.toNat?, nx.toNat?, parseHdr14 (rest.take 14), parseFloats (rest.drop 14) with
    | some ny, some nx, some h, some [dx, dy] => showOutR (resample h ny nx dx dy)
    | _, _, _, _ => badInput
  | _ => badInput

/-- `map_submap ny nx <14 header floats> mode bx by a b` with mode `tr`, `wh` or `other`. -/
def hSubmap : Handler := fun args =>
  match args with
  | ny :: nx :: rest =>
    if rest.length != 19 then badInput else
    match ny.toNat?, nx.toNat?, parseHdr14 (rest.take 14), rest.drop 14 with
    | some ny, some nx, some h, mode :: more =>
      match parseFloats more with
      | some [bx, by_, a, b] =>
        let inp := if mode == "tr" then SubIn.corners a b else if mode == "wh" then SubIn.size a b else SubIn.other
        showOutR (submap h ny nx bx by_ inp)
      | _ => badInput
    | _, _, _, _ => badInput
  | _ => badInput

def handlers : List (String × Handler) :=
  [("map_bresenham", hBresenham), ("map_intersected", hIntersected), ("map_pixelate", hPixelate),
   ("map_validate", hValidate), ("map_scale", hScale), ("map_rotation", hRotation),
   ("map_refpixel", hRefPixel), ("map_superpixel", hSuperpixel), ("map_resample", hResample),
   ("map_submap", hSubmap)]

end SunpyLean.Map
