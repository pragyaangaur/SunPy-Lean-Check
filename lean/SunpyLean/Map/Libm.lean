/-!
# `sin` and `cos` as separate library calls

On macOS clang turns `sin(p)` and `cos(p)` of the same argument in one C function into the single call
`__sincos_stret`, whose `sin` differs from libm's `sin` by one ulp for some arguments. NumPy and
Python call the two functions separately, so the model must too. A function in its own module is
compiled to its own C file, and clang cannot inline it across that boundary (`@[noinline]` alone is
not enough, because the C compiler inlines the generated function).
-/

namespace SunpyLean.Map

/-- `Float.sin`, kept out of line. -/
@[noinline] def sinNI (x : Float) : Float := Float.sin x

/-- `Float.cos`, kept out of line. -/
@[noinline] def cosNI (x : Float) : Float := Float.cos x

end SunpyLean.Map
