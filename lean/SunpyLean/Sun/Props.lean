import SunpyLean.Sun.Model

/-!
# Sun properties

Each property evaluates the executable model, which `difftest/sun_diffrot_diff.py` checks bit for bit.
-/

namespace SunpyLean.Sun

/-- PROP sun.differential_rotation.frame_time_validated : REFUTED
Source: `sun/models.py:202`. The docstring lists `'sidereal'` and `'synodic'`, but only `== 'synodic'` is tested,
so a misspelt value such as `'Synodic'` gives exactly the sidereal answer instead of an error. Proven for every
duration, latitude and model, without evaluating floats. -/
theorem diffrot_frame_time_validated (dur : Float) (du : DurUnit) (lat : Float) (lu : LatUnit) (m : String) :
    differentialRotation dur du lat lu m "Synodic" = differentialRotation dur du lat lu m "sidereal" := by
  unfold differentialRotation
  simp

/- The wrap of a negative duration (`sun-diffrot-negative-wraps`) is shown by the Python reproducer only:
`wrapDeg` calls libm `fmod` through `@[extern]`, which `native_decide` cannot evaluate. -/

end SunpyLean.Sun
