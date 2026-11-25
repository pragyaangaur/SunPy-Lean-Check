import SunpyLean.Common.Driver
import SunpyLean.Time.Diff

/-! `spdiff_time`: the differential test executable of the Time area. -/

def main : IO Unit := SunpyLean.runHandlers SunpyLean.Time.handlers
