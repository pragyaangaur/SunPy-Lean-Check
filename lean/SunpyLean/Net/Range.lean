/-!
# `Range.__xor__` of `sunpy.net.attr` (`net/attr.py`, class `Range`)

`a ^ b` on two ranges of the same class is meant to be the part of `a` that is not in `b`. The Python body is

```
new = DummyAttr()
if self.min < other.min:
    new |= type(self)(self.min, min(other.min, self.max))
if other.max < self.max:
    new |= type(self)(other.max, self.max)
```

The second piece starts at `other.max` with no clamp to `self.min`, so when `other` lies wholly below `self` the
result reaches down into `other` and past it. `a.Time` and `a.Wavelength` inherit this operator. Bounds are integers
here; the bug only needs the order of the four bounds.
-/

namespace SunpyLean.Net.RangeXor

/-- A closed range `[lo, hi]`. -/
structure R where
  lo : Int
  hi : Int
  deriving DecidableEq, Repr

/-- `Range.__xor__` exactly as written, returning the list of pieces that the `DummyAttr` OR collects. -/
def xor (a b : R) : List R :=
  (if a.lo < b.lo then [⟨a.lo, min b.lo a.hi⟩] else []) ++
  (if b.hi < a.hi then [⟨b.hi, a.hi⟩] else [])

/-- The fix: clamp the second piece to `self.min`. -/
def xorFixed (a b : R) : List R :=
  (if a.lo < b.lo then [⟨a.lo, min b.lo a.hi⟩] else []) ++
  (if b.hi < a.hi then [⟨max b.hi a.lo, a.hi⟩] else [])

def R.sub (p a : R) : Prop := a.lo ≤ p.lo ∧ p.hi ≤ a.hi
instance (p a : R) : Decidable (p.sub a) := by unfold R.sub; infer_instance

/-- PROP net.range.xor.subset : REFUTED
  Every piece of `a ^ b` lies inside `a`.
Counterexample `a = [20, 30]`, `b = [0, 10]`: the result is `[10, 30]`. -/
theorem xor_not_subset :
    ¬ ∀ a b : R, a.lo ≤ a.hi → b.lo ≤ b.hi → ∀ p ∈ xor a b, p.sub a := by
  intro h
  have := h ⟨20, 30⟩ ⟨0, 10⟩ (by decide) (by decide) ⟨10, 30⟩ (by decide)
  revert this; decide

/-- The counterexample, evaluated. -/
theorem xor_below_value : xor ⟨20, 30⟩ ⟨0, 10⟩ = [⟨10, 30⟩] := by decide

/-- PROP net.range.xor.fixed_subset : PROVEN
  With the clamp, every piece lies inside `a`, for all integer bounds. -/
theorem xorFixed_subset (a b : R) (_ha : a.lo ≤ a.hi) :
    ∀ p ∈ xorFixed a b, p.sub a := by
  intro p hp
  simp only [xorFixed, List.mem_append] at hp
  rcases hp with hp | hp
  · split at hp
    · simp at hp; subst hp; exact ⟨Int.le_refl _, Int.min_le_right _ _⟩
    · simp at hp
  · split at hp
    · simp at hp; subst hp; exact ⟨Int.le_max_right _ _, Int.le_refl _⟩
    · simp at hp

/-- PROP net.range.xor.fixed_agrees : PROVEN
  The fix changes nothing unless `b` ends below where `a` starts. -/
theorem xorFixed_eq_of_overlap (a b : R) (h : a.lo ≤ b.hi) : xorFixed a b = xor a b := by
  simp [xorFixed, xor, Int.max_eq_left h]

end SunpyLean.Net.RangeXor
