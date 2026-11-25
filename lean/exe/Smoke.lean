import SunpyLean.Common.Driver
import SunpyLean.Smoke.Diff

/-! `spdiff_smoke`: protocol and libm smoke test. -/

def main : IO Unit := SunpyLean.runHandlers SunpyLean.Smoke.handlers
