import SunpyLean.Common.Driver
import SunpyLean.TimeSeries.Diff

/-! `spdiff_timeseries`: the TimeSeries area. -/

def main : IO Unit := SunpyLean.runHandlers SunpyLean.TimeSeries.handlers
