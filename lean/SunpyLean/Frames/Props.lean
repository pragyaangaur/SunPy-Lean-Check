import SunpyLean.Frames.Model

/-!
# Frames properties

Each property evaluates the executable model, which `difftest/frames_diff.py` checks against real sunpy.
-/

namespace SunpyLean.Frames

/-- PROP frames.solar_frame_to_wcs_mapping.total_on_string_observer : REFUTED
Source: `coordinates/wcs_utils.py:169-174`. A frame created without `obstime` keeps a string observer such as
`'earth'`. The dispatch handles a frame and `'self'` only, so `observer` is never bound and
`celestial_frame_to_wcs(Helioprojective(observer='earth'))` raises `UnboundLocalError`. -/
theorem observer_dispatch_total : ¬ ∀ s : String, (observerDispatch (.str s)).toOption.isSome = true := by
  intro h
  have := h "earth"
  revert this
  decide

/-- PROP frames.ctype.order_independent : PROVEN
The ctype lookup does not depend on the order of the ctypes (a concrete instance with both axes swapped). -/
theorem ctype_swap : frameFromCtypes ["HPLT-TAN", "HPLN-TAN"] = some "Helioprojective" := by decide

def isNaN3 (v : V3) : Bool := v.1.isNaN && v.2.1.isNaN && v.2.2.isNaN

/-- PROP frames.great_arc.degenerate_start_equals_end : REFUTED
Source: `coordinates/utils.py:145-146, 255-257`. When start and end coincide, `cross(v1, v2)` is zero, so
`v3 = r * 0 / 0` is NaN and every point of `coordinates()` is NaN, while `inner_angles` and `distances` are 0. -/
theorem great_arc_same_point_nan :
    isNaN3 ((greatArc (1.0, 2.0, 3.0) (1.0, 2.0, 3.0) (0.0, 0.0, 0.0)).atWith Float.cos 0.0).2.2 = true := by
  native_decide

theorem great_arc_same_point_angle_zero :
    ((greatArc (1.0, 2.0, 3.0) (1.0, 2.0, 3.0) (0.0, 0.0, 0.0)).atWith Float.cos 0.5).1 = 0.0 := by native_decide

end SunpyLean.Frames
