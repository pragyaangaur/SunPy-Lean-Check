import SunpyLean.Common.Driver

/-! `spdiff`: every wired-in area. One case per stdin line, one answer per stdout line. -/

open SunpyLean

def allHandlers : List (String × Handler) := []

def main : IO Unit := do
  -- Two areas must never claim the same operation name, because lookup takes the first.
  let names := allHandlers.map (·.1)
  if names.eraseDups.length != names.length then
    IO.eprintln "duplicate handler names"
    IO.Process.exit 2
  runHandlers allHandlers
