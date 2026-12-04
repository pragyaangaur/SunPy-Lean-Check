import SunpyLean.IO.Model

/-!
# IO properties

Each property is about the executable model, which `difftest/io_diff.py` checks against real sunpy.
-/

namespace SunpyLean.IO

def render : Except String (List String) → String
  | .ok ks => "OK " ++ ",".intercalate ks
  | .error e => "ERR " ++ e

theorem foldlM_const {α β : Type} (f : β → α → Except String β) (hf : ∀ b a, f b a = .ok b) :
    ∀ (l : List α) (b : β), l.foldlM f b = .ok b
  | [], _ => rfl
  | x :: xs, b => by
    show (f b x >>= fun b' => xs.foldlM f b') = _
    rw [hf]
    exact foldlM_const f hf xs b

/-- PROP io.header_to_fits.hv_comment_written : REFUTED
Source: `io/_fits.py:237-262`. The code has a branch that writes `HV_COMMENT` as a FITS comment, but the
length check before it drops every key longer than 8 characters, and `HV_COMMENT` has 10. The branch is dead and
Helioviewer comments are dropped with a "too long" warning. -/
theorem hv_comment_dropped : render (headerToFits [("HV_COMMENT", .str true 2)]) = "OK " := by native_decide

/-- PROP io.header_to_fits.long_keys_dropped : PROVEN
Every key longer than 8 characters is dropped whatever its value, so no value can make it raise. -/
theorem long_key_dropped (k : String) (h : k.length > 8) (v : Val) : keyCards k v = .ok [] := by
  unfold keyCards
  apply foldlM_const
  intro b a
  dsimp only
  split <;> simp [h]

/-- PROP io.header_to_fits.non_finite_dropped : REFUTED
Source: `io/_fits.py:254-258`. A NaN float is dropped with a warning, but `inf`, `-inf` and a NumPy `float32` NaN
pass that test (`isinstance(v, float)` is false for `float32`) and astropy raises `ValueError`. -/
theorem inf_raises : render (headerToFits [("EXPTIME", .floatInf)]) = "ERR ValueError" := by native_decide
theorem f32_nan_raises : render (headerToFits [("EXPTIME", .f32NaN)]) = "ERR ValueError" := by native_decide
theorem nan_dropped : render (headerToFits [("EXPTIME", .floatNaN)]) = "OK " := by native_decide

/-- PROP io.extract_waveunit.exponent_zero_is_metre : REFUTED
Source: `io/_fits.py:334-348`. Every other integer `WAVEUNIT` is read as a power of ten of a metre, but 0 is
read only through the comment, so `WAVEUNIT = 0` without the comment `in meters` gives no unit. -/
theorem waveunit_zero_none : extractWaveunit (.int 0) none = none := by native_decide
theorem waveunit_minus_nine : extractWaveunit (.int (-9)) none = some "nm" := by native_decide

end SunpyLean.IO
