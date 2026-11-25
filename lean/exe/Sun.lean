import SunpyLean.Common.Driver
import SunpyLean.Sun.Diff

/-! `spdiff_sun`: differential tests of the Sun area against sunpy. -/

def main : IO Unit := SunpyLean.runHandlers SunpyLean.Sun.handlers
