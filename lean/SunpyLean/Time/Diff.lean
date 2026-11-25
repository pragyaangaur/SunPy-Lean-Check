import SunpyLean.Common.Handler
import SunpyLean.Time.Model

/-! Handlers of `spdiff_time` for the string parsing part of the Time area. -/

namespace SunpyLean.Time

open SunpyLean

private def showRP : RP → String
  | .noMatch => "NONE"
  | .valueErr => "ERR ValueError"
  | .attrErr => "ERR AttributeError"
  | .ok inp add => s!"OK {showStr (String.ofList inp)} {if add then 1 else 0}"

/-- `time_regex_parse <format index> <string>` -/
def regexParseH : Handler
  | [i, s] =>
    match i.toNat?, parseStr s with
    | some k, some str =>
      match formatList[k]? with
      | some f => showRP (regexParse f.toList str.toList)
      | none => badInput
    | _, _ => badInput
  | _ => badInput

/-- `time_parse <string>` -/
def parseH : Handler
  | [s] => match parseStr s with
    | some str => showTimeOut (parseTimeStr str.toList)
    | none => badInput
  | _ => badInput

/-- `time_in_format <format> <string>` -/
def inFormatH : Handler
  | [f, s] => match parseStr f, parseStr s with
    | some fmt, some str => if (strptimeDatetime fmt.toList str.toList).isSome then "true" else "false"
    | _, _ => badInput
  | _ => badInput

private def dtStr (t : DT) : String := isot t

/-- `time_find <format> <string>` -/
def findH : Handler
  | [f, s] => match parseStr f, parseStr s with
    | some fmt, some str =>
      let hits := findTime fmt.toList str.toList
      if hits.isEmpty then "none" else ",".intercalate (hits.map dtStr)
    | _, _ => badInput
  | _ => badInput

/-- `time_julian <string>` -/
def julianH : Handler
  | [s] => match parseStr s with
    | some str =>
      match parseTimeStr str.toList with
      | none => "FALLBACK"
      | some (.ok t false) => fshow (julianCenturiesOf t)
      | some (.ok _ true) => "UNMODELLED"
      | some .err => "ERR AttributeError"
      | some .unmodelled => "UNMODELLED"
    | none => badInput
  | _ => badInput

def handlersParse : List (String × Handler) :=
  [("time_regex_parse", regexParseH), ("time_parse", parseH), ("time_in_format", inFormatH),
   ("time_find", findH), ("time_julian", julianH)]

def handlers : List (String × Handler) := handlersParse

end SunpyLean.Time
