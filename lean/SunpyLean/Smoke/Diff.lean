import SunpyLean.Common.Handler

/-! A smoke test of the protocol: float round trips and which libm the model sees. Not an area. -/

namespace SunpyLean.Smoke

def unary (f : Float → Float) : Handler
  | [x] => match parseFloat x with
    | some v => fshow (f v)
    | none => badInput
  | _ => badInput

def handlers : List (String × Handler) :=
  [("smoke_id", unary id), ("smoke_sin", unary Float.sin), ("smoke_cos", unary Float.cos),
   ("smoke_atan", unary Float.atan), ("smoke_exp", unary Float.exp), ("smoke_sqrt", unary Float.sqrt),
   ("smoke_atan2", fun
      | [y, x] => match parseFloat y, parseFloat x with
        | some a, some b => fshow (Float.atan2 a b)
        | _, _ => badInput
      | _ => badInput),
   ("smoke_str", fun
      | [s] => match parseStr s with
        | some t => showStr (t ++ "!")
        | none => badInput
      | _ => badInput)]

end SunpyLean.Smoke
