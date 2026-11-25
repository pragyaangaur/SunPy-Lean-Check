import SunpyLean.Common.Driver
import SunpyLean.Net.Diff

/-! `spdiff_net`: the differential test executable of the Net area. -/

def main : IO Unit := SunpyLean.runHandlers SunpyLean.Net.handlers
