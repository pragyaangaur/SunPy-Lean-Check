import SunpyLean.Common.Handler
import SunpyLean.IO.Model

namespace SunpyLean.IO

def parseVal : String → Option Val
  | "int" => some .int | "float" => some .float | "nan" => some .floatNaN | "inf" => some .floatInf
  | "f32nan" => some .f32NaN | "list" => some .list | "nonascii" => some (.str false 1)
  | s => if s.startsWith "str" then (s.drop 3).toString.toNat?.map (.str true) else none

/-- `io_header <k1> <v1> ...` with keys in `sstr` form. -/
def headerH : Handler
  | xs =>
    let rec pairs : List String → Option (List (String × Val))
      | [] => some []
      | k :: v :: rest => do pure ((← parseStr k, ← parseVal v) :: (← pairs rest))
      | _ => none
    match pairs xs with
    | some h => match headerToFits h with
      | .ok ks => "OK " ++ ",".intercalate ks
      | .error e => "ERR " ++ e
    | none => badInput

def showOptS : Option String → String
  | none => "None"
  | some s => s

/-- `io_waveunit none|int <n>|str <s> <comment or ->` -/
def waveH : Handler
  | ["none", c] => showOptS (extractWaveunit .none (if c == "-" then none else parseStr c))
  | ["int", n, c] => match n.toInt? with
    | some n => showOptS (extractWaveunit (.int n) (if c == "-" then none else parseStr c))
    | none => badInput
  | ["str", s, c] => match parseStr s with
    | some s => showOptS (extractWaveunit (.str s) (if c == "-" then none else parseStr c))
    | none => badInput
  | _ => badInput

def showLoc : Except String (Option Int) → String
  | .ok none => "None"
  | .ok (some d) => toString d
  | .error e => "ERR " ++ e

/-- `io_srs <location>` -/
def srsH : Handler
  | [s] => match parseStr s with
    | some s => showLoc (parseLatitude s) ++ " " ++ showLoc (parseLongitude s)
    | none => badInput
  | _ => badInput

def handlers : List (String × Handler) := [("io_header", headerH), ("io_waveunit", waveH), ("io_srs", srsH)]

end SunpyLean.IO
