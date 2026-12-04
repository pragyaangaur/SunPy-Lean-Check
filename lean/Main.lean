import SunpyLean.Common.Driver
import SunpyLean.Time.Diff
import SunpyLean.Sun.Diff
import SunpyLean.Frames.Diff
import SunpyLean.Map.Diff
import SunpyLean.Image.Diff
import SunpyLean.Net.Diff
import SunpyLean.TimeSeries.Diff
import SunpyLean.IO.Diff

/-! `spdiff`: every wired-in area. One case per stdin line, one answer per stdout line. -/

open SunpyLean

def allHandlers : List (String × Handler) :=
  SunpyLean.Time.handlers ++
  SunpyLean.Sun.handlers ++
  SunpyLean.Frames.handlers ++
  SunpyLean.Map.handlers ++
  SunpyLean.Image.handlers ++
  SunpyLean.Net.handlers ++
  SunpyLean.TimeSeries.handlers ++
  SunpyLean.IO.handlers

def main : IO Unit := do
  -- Two areas must never claim the same operation name, because lookup takes the first.
  let names := allHandlers.map (·.1)
  if names.eraseDups.length != names.length then
    IO.eprintln "duplicate handler names"
    IO.Process.exit 2
  runHandlers allHandlers
