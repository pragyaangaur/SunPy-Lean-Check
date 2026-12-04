import SunpyLean.Common.Handler
import SunpyLean.Frames.Model

namespace SunpyLean.Frames

def showOpt : Option Float → String
  | none => "None"
  | some x => fshow x

/-- `frames_ctype <n> <s1> ... <sn>` (strings in `sstr` form). -/
def ctypeH : Handler
  | _ :: rest => match rest.mapM parseStr with
    | some cs => (frameFromCtypes cs).getD "None"
    | none => badInput
  | _ => badInput

/-- `frames_observer frame | none | str <s>` -/
def observerH : Handler
  | ["frame"] => match observerDispatch .frame with | .ok s => s | .error e => "ERR " ++ e
  | ["none"] => match observerDispatch .none with | .ok s => s | .error e => "ERR " ++ e
  | ["str", s] => match parseStr s with
    | some s => match observerDispatch (.str s) with | .ok s => s | .error e => "ERR " ++ e
    | none => badInput
  | _ => badInput

/-- `frames_north <lon> <lat>` -/
def northH : Handler
  | [a, b] => match parseFloat a, parseFloat b with
    | some lon, some lat => let (x, y, r) := northOriginStored lon lat; s!"{fshow x} {fshow y} {fshow r}"
    | _, _ => badInput
  | _ => badInput

def showV (v : V3) : String := s!"{fshow v.1} {fshow v.2.1} {fshow v.2.2}"

/-- `frames_arc <9 floats: start end center> <p>`: angle, then inner angle, distance and point at `p`. -/
def arcH : Handler
  | xs => match xs.mapM parseFloat with
    | some [a, b, c, d, e, f, g, h, i, p] =>
      let arc := greatArc (a, b, c) (d, e, f) (g, h, i)
      let (t, dist, pt) := arc.at p
      s!"{fshow arc.angle} {fshow t} {fshow dist} {showV pt}"
    | _ => badInput

def handlers : List (String × Handler) :=
  [("frames_ctype", ctypeH), ("frames_observer", observerH), ("frames_north", northH), ("frames_arc", arcH)]

end SunpyLean.Frames
