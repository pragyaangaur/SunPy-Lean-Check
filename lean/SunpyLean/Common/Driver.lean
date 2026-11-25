import SunpyLean.Common.Handler


/-! The read-eval loop shared by `spdiff` and the per-area executables `spdiff_<area>`. -/

namespace SunpyLean

partial def runHandlers (hs : List (String × Handler)) : IO Unit := do
  let stdin ← IO.getStdin
  let stdout ← IO.getStdout
  let rec loop : IO Unit := do
    let line ← stdin.getLine
    if line.isEmpty then return
    let words := line.trimAsciiEnd.toString.splitOn " "
    let out := match words with
      | op :: args => match hs.lookup op with
        | some h => h args
        | none => s!"UNKNOWN {op}"
      | [] => badInput
    stdout.putStrLn out
    stdout.flush
    loop
  loop

end SunpyLean
