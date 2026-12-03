/-!
# The Sun area: a Lean model of the solar-physics code of sunpy

Core Lean only. Everything is `Float`, mirrored operation by operation, so the difftests compare bit for bit.
Source files are under `vendor/sunpy/sunpy/`; every definition cites `path:line`.

## What is modelled

* `sun/models.py:98-204` `differential_rotation` for the four models, sidereal and synodic frame time, with
  the unit arithmetic of astropy `Quantity` (the conversion factors are astropy's own, see `rotScale`).
* `coordinates/sun.py:60-65` `_angular_radius` (arcsin of a ratio of two lengths in any unit).
* `coordinates/sun.py:285-298`, `336-352` the mean and true obliquity of the ecliptic around erfa's `obl06`
  (a polynomial that is reproduced exactly) and `nut06a` (a long series, passed in as an input).
* `coordinates/sun.py:301-354`, `384-436` the Meeus chapter 13 right ascension and declination of
  `true_*` and `apparent_*`, including astropy's `Longitude` wrap in hour angle and the `Latitude` range check.
  The inputs `obl`, `lon`, `lat` come from the real functions in the test and are passed in.
* `coordinates/sun.py:109-185` `carrington_rotation_time` and `carrington_rotation_number`: the iteration around
  the rotation number, with astropy's `Time` arithmetic (`day_frac`, `two_sum`). The longitude of the central
  meridian `L0` and the rotation number inside `carrington_rotation_time` are inputs (stubs).
* `coordinates/sun.py:586-681` `eclipse_amount`: the geometry from the Sun, Moon and observer positions.
* `sun/_constants.py` and `sun/constants.py`: the table of constants with their units, and the mean synodic period.

## What is left out, and why

* `true_longitude`, `apparent_longitude`, `true_latitude`, `apparent_latitude`, `B0`, `L0`, `P`, `earth_distance`,
  `orientation`: they are whole astropy coordinate transformations (erfa nutation, aberration, JPL-free
  ephemeris `epv00`), thousands of lines. `Props.lean` and `bugs/` test their documented ranges through real
  sunpy only (Python reproducers), and the code around them is tested with their outputs as inputs.
* `physics/differential_rotation.py` `solar_rotate_coordinate` and the image warping: coordinate transforms
  and `skimage`, which belong to the Frames and Map areas.
* `models.interior` and `models.evolution` tables: data only.

## The C library

`fmod` and `rint` are linked from libm (`@[extern]`) because numpy's `%`, `//` and `np.round` are built on them.
-/

namespace SunpyLean.Sun

@[extern "fmod"] opaque cfmod : Float → Float → Float
@[extern "rint"] opaque crint : Float → Float
@[extern "nextafter"] opaque cnextafter : Float → Float → Float

/-- Identity on every float, but opaque to the C compiler. The compiler merges `sin x` and `cos x` of one value into
Apple's `__sincos_stret`, which sometimes differs in the last bit from separate `sin` and `cos` calls
(which are what Python's `math` and NumPy use). `cosB x` passes `x` through `nextafter x x` so that the two
calls are not merged. -/
def nb (x : Float) : Float := cnextafter x x

/-- `Float.cos`, not mergeable with a `Float.sin` of the same argument. -/
def cosB (x : Float) : Float := Float.cos (nb x)

/-! ## astropy conversion factors, as the exact doubles astropy computes -/

/-- `(1*u.deg).to_value(u.rad)` = 0.017453292519943295 -/
def deg2rad : Float := Float.ofBits 0x3f91df46a2529d39
/-- `(1*u.rad).to_value(u.deg)` = 57.29577951308232 -/
def rad2deg : Float := Float.ofBits 0x404ca5dc1a63c1f8
/-- `(1*u.arcsec).to_value(u.rad)` = 4.84813681109536e-06 (also erfa's `DAS2R`) -/
def arcsec2rad : Float := Float.ofBits 0x3ed455a5b2ff8f9d
/-- `(1*u.rad).to_value(u.arcsec)` = 206264.80624709636 -/
def rad2arcsec : Float := Float.ofBits 0x41092dc67331ad7b
/-- `(1*u.rad).to_value(u.hourangle)` = 3.8197186342054885 -/
def rad2ha : Float := Float.ofBits 0x400e8ec8a4aeacc5
/-- `u.degree.to(u.hourangle, 360.0)` = 24.000000000000004, not 24 (astropy `Longitude._wrap_at`) -/
def a360ha : Float := Float.ofBits 0x4038000000000001
def pi : Float := Float.ofBits 0x400921fb54442d18

def signBit (x : Float) : Bool := x.toBits >>> 63 == 1

/-- `copysign 0 x` -/
def zeroLike (x : Float) : Float := if signBit x then -0.0 else 0.0

/-- numpy's `npy_divmod` for float64: `(a // b, a % b)` with Python's floor semantics. -/
def npyDivmod (a b : Float) : Float × Float :=
  if b == 0 then (a / b, cfmod a b)
  else
    let m0 := cfmod a b
    let d0 := (a - m0) / b
    let (m1, d1) :=
      if m0 != 0 then
        (if (b < 0) != (m0 < 0) then (m0 + b, d0 - 1.0) else (m0, d0))
      else (zeroLike b, d0)
    let fd :=
      if d1 != 0 then
        let f := d1.floor
        if d1 - f > 0.5 then f + 1.0 else f
      else zeroLike (a / b)
    (fd, m1)

/-- astropy `Longitude._wrap_at` for a value already in the target unit. `a360` is 360 degrees in that unit
and `wrapAngle` the wrap angle in that unit. (`astropy/coordinates/angles/core.py:389-422`) -/
def wrapAt (x wrapAngle a360 : Float) : Float :=
  let fl := wrapAngle - a360
  if !(x < fl || x ≥ wrapAngle) then x
  else
    let wraps := (npyDivmod (x - fl) a360).1
    let x1 := x - wraps * a360
    let x2 := if x1 ≥ wrapAngle then x1 - a360 else x1
    if x2 < fl then x2 + a360 else x2

/-- The wrap of a `Longitude` in degrees, default wrap angle 360. -/
def wrapDeg (x : Float) : Float := wrapAt x 360.0 360.0

/-! ## Errors -/

/-- The Python exception classes raised in this area. -/
inductive Err
  /-- `ValueError`: unsupported model, unintegral Carrington rotation, longitude out of range, latitude out of range -/
  | valueError
deriving Repr, DecidableEq

def Err.tag : Err → String
  | .valueError => "ValueError"

/-! ## `sun/models.py` differential rotation -/

/-- The duration units used by the difftest, and the latitude units. -/
inductive DurUnit | s | min | h | d
deriving Repr, DecidableEq

inductive LatUnit | deg | rad | arcsec
deriving Repr, DecidableEq

inductive RotModel | howard | snodgrass | allen | rigid
deriving Repr, DecidableEq

/-- `sun/models.py:182` coefficient triple, in the model's own rate unit (µrad/s or deg/day). -/
def RotModel.coeffs : RotModel → Float × Float × Float
  | .howard => (2.894, -0.428, -0.370)
  | .snodgrass => (2.851, -0.343, -0.474)
  | .allen => (14.44, -3.0, 0.0)
  | .rigid => (14.1844, 0.0, 0.0)

def RotModel.ofString? : String → Option RotModel
  | "howard" => some .howard
  | "snodgrass" => some .snodgrass
  | "allen" => some .allen
  | "rigid" => some .rigid
  | _ => none

/-- astropy's scale factors. `rotScale m u = (s1, s2)`: `s1` converts `(rate unit) * (duration unit)` to degrees
(`rotation.to(u.deg)`), `s2` converts `(1 deg/day) * (duration unit)` to the unit of `rotation`
(the in-place subtraction of `0.9856 deg/day * duration`). The 32 numbers were read from astropy
(`((1*rate)*(1*dur)).to_value(u.deg)`) and are the only astropy output this part of the model takes as data. -/
def rotScale : RotModel → DurUnit → Float × Float
  | .howard, .s | .snodgrass, .s => (5.729577951308232e-05, 0.20200570046230665)
  | .howard, .min | .snodgrass, .min => (0.003437746770784939, 0.20200570046230665)
  | .howard, .h | .snodgrass, .h => (0.20626480624709637, 0.20200570046230668)
  | .howard, .d | .snodgrass, .d => (4.950355349930312, 0.20200570046230668)
  | .allen, .s | .rigid, .s => (1.1574074074074073e-05, 1.0)
  | .allen, .min | .rigid, .min => (0.0006944444444444444, 1.0)
  | .allen, .h | .rigid, .h => (0.041666666666666664, 1.0)
  | .allen, .d | .rigid, .d => (1.0, 1.0)

/-- `latitude.to(u.deg)` -/
def latToDeg (v : Float) : LatUnit → Float
  | .deg => v
  | .rad => v * rad2deg
  | .arcsec => v * 2.7777777777777778e-4

/-- `sun/models.py:98-204`. `model` and `frameTime` are the strings the caller passed. Any `frameTime` other
than `"synodic"` is treated as sidereal, as the code does (line 199 tests only `== 'synodic'`).
The result is `Longitude(rotation.to(u.deg))`, wrapped to `[0, 360)`. -/
def differentialRotation (dur : Float) (du : DurUnit) (lat : Float) (lu : LatUnit)
    (model frameTime : String) : Except Err Float :=
  let latd := latToDeg lat lu
  let sn := Float.sin (latd * deg2rad)
  let sin2 := sn * sn
  let sin4 := sin2 * sin2
  match RotModel.ofString? model with
  | none => .error .valueError
  | some m =>
    let (a, b, c) := m.coeffs
    let rate := (a + b * sin2) + c * sin4
    let rot0 := rate * dur
    let (sc1, sc2) := rotScale m du
    let rot1 := if frameTime == "synodic" then rot0 - (0.9856 * dur) * sc2 else rot0
    .ok (wrapDeg (rot1 * sc1))

/-! ## `coordinates/sun.py:60-65` angular radius -/

/-- The length units of `_angular_radius`, with their size in metres as astropy stores it. -/
inductive LenUnit | m | km | au | rsun
deriving Repr, DecidableEq

def LenUnit.si : LenUnit → Float
  | .m => 1.0
  | .km => 1000.0
  | .au => 149597870700.0
  | .rsun => 695700000.0

/-- `Quantity(m / n).to(dimensionless)`: factor 1 for equal units, else `s_a * (1 / s_b)` (astropy decomposes
the composite unit as a product of powers). -/
def lenRatioScale (a b : LenUnit) : Float :=
  if a == b then 1.0 else a.si * (1.0 / b.si)

/-- `sun.py:60-65`: `Angle(np.arcsin(sol_radius / distance).to(u.arcsec))`, the value in arcsec. -/
def angularRadius (r : Float) (ru : LenUnit) (d : Float) (du : LenUnit) : Float :=
  Float.asin ((r / d) * lenRatioScale ru du) * rad2arcsec

/-! ## Obliquity of the ecliptic -/

/-- erfa `obl06` (IAU 2006 mean obliquity, a polynomial in Julian centuries), in radians. -/
def obl06 (d1 d2 : Float) : Float :=
  let t := ((d1 - 2451545.0) + d2) / 36525.0
  -- erfa is compiled with fused multiply-add: every `a + b * t` of the Horner chain is one `fma`
  let p5 := Float.fma (-0.0000000434) t (-0.000000576)
  let p4 := Float.fma p5 t 0.00200340
  let p3 := Float.fma p4 t (-0.0001831)
  let p2 := Float.fma p3 t (-46.836769)
  let p1 := Float.fma p2 t 84381.406
  p1 * arcsec2rad

/-- `sun.py:285-298` `mean_obliquity_of_ecliptic`, in arcsec. -/
def meanObliquity (d1 d2 : Float) : Float := obl06 d1 d2 * rad2arcsec

/-- `sun.py:336-352` `true_obliquity_of_ecliptic`, in arcsec; `nutObl` is `nut06a(...)[1]` in radians. -/
def trueObliquity (d1 d2 nutObl : Float) : Float := (obl06 d1 d2 + nutObl) * rad2arcsec

/-! ## Meeus chapter 13 -/

/-- `sun.py:325-329` / `372-376`: `Longitude(np.arctan2(y, x), u.hourangle)` as a value in hour angle.
`oblArcsec`, `lonDeg` (a `Longitude`, already in `[0, 360)`) and `latDeg` (a `Latitude`). -/
def rightAscension (oblArcsec lonDeg latDeg : Float) : Float :=
  let obl := oblArcsec * arcsec2rad
  let lon := lonDeg * deg2rad
  let lat := latDeg * deg2rad
  let y := Float.sin lon * cosB obl - Float.tan lat * Float.sin obl
  let x := cosB lon
  wrapAt (Float.atan2 y x * rad2ha) a360ha a360ha

/-- `sun.py:353-361` / `399-407`: `Latitude(np.arcsin(...), u.deg)`; astropy raises `ValueError` outside ±90 degrees. -/
def declination (oblArcsec lonDeg latDeg : Float) : Except Err Float :=
  let obl := oblArcsec * arcsec2rad
  let lon := lonDeg * deg2rad
  let lat := latDeg * deg2rad
  let r := Float.asin (Float.sin lat * cosB obl + cosB lat * Float.sin obl * Float.sin lon)
  let dg := r * rad2deg
  if dg < -90.0 || dg > 90.0 then .error .valueError else .ok dg

/-! ## Two-double time arithmetic (astropy `time/utils.py`, `time/core.py`) -/

/-- Shewchuk's `two_sum` (`astropy/time/utils.py:117`). -/
def twoSum (a b : Float) : Float × Float :=
  let x := a + b
  let eb := x - a
  let ea := x - eb
  let eb2 := b - eb
  let ea2 := a - ea
  (x, ea2 + eb2)

def npySign (x : Float) : Float :=
  if x.isNaN then x else if x > 0 then 1.0 else if x < 0 then -1.0 else 0.0

/-- `day_frac(val1, val2)` without factor or divisor (`astropy/time/utils.py:19`). -/
def dayFrac (v1 v2 : Float) : Float × Float :=
  let (s12, e12) := twoSum v1 v2
  let day := crint s12
  let (frac, check) := twoSum (s12 - day) e12
  let excess := if frac * npySign check != 0.5 then crint frac else crint (frac + 2.0 * check)
  let day2 := day + excess
  let frac2 := s12 - day2
  (day2, frac2 + e12)

/-- A `Time` as its two doubles. -/
abbrev TT := Float × Float

/-- `Time + Quantity[day]`: `TimeDelta(q)` is `day_frac(q, 0)`, then `day_frac(jd1 + dj1, jd2 + dj2)`. -/
def timeAddDays (t : TT) (q : Float) : TT :=
  let td := dayFrac q 0.0
  dayFrac (t.1 + td.1) (t.2 + td.2)

/-- `Time - Time` in one scale: a `TimeDelta` as two doubles. -/
def timeSub (a b : TT) : TT := dayFrac (a.1 - b.1) (a.2 - b.2)

/-! ## Carrington rotation -/

/-- `constants.mean_synodic_period` in days (`_constants.py:176-181`). -/
def meanSynodicPeriod : Float := 27.275261151446653

/-- `constants.first_carrington_rotation` = `Time(2398167.4, format='jd', scale='tt')`. -/
def firstCarrington : TT := dayFrac 2398167.4 0.0

/-- `sun.py:168-185` `carrington_rotation_number`, given the time in TT and the value of `L0(time)` in degrees
(a `Longitude`, in `[0, 360)`). -/
def carringtonNumber (t : TT) (l0 : Float) : Float :=
  let td := timeSub t firstCarrington
  let est := (td.1 + td.2) / meanSynodicPeriod + 1.0
  let (ei, ef) := npyDivmod est 1.0
  let af := 1.0 - l0 / 360.0
  let wrap := crint (ef - af)
  (ei + af) + wrap

/-- The stand-in for `carrington_rotation_number` that the `carrington_rotation_time` test installs:
`(((jd1 - 2398167) + jd2) / p + off) + amp * sin (w * ((jd1 - 2398167) + jd2))`. -/
structure Stub where
  p : Float
  off : Float
  amp : Float
  w : Float

def Stub.eval (s : Stub) (t : TT) : Float :=
  let v := (t.1 - 2398167.0) + t.2
  (v / s.p + s.off) + s.amp * Float.sin (s.w * v)

/-- `sun.py:109-146` `carrington_rotation_time` up to the line before `Time(estimate, scale='tt').utc`:
the TT estimate after two refinements. `lon` is the optional Carrington longitude in degrees. -/
def carringtonTime (crot : Float) (lon : Option Float) (stub : Stub) : Except Err TT :=
  let step1 : Except Err Float :=
    match lon with
    | none => .ok crot
    | some l =>
      -- `u.allclose(crot % 1, 0)`: rtol * |0| + atol 0, so only an exactly zero remainder passes
      if !((npyDivmod crot 1.0).2 == 0) then .error .valueError
      else if l ≤ 0.0 || l > 360.0 then .error .valueError
      else .ok (crot + (1.0 - l / 360.0))
  match step1 with
  | .error e => .error e
  | .ok c =>
    let est0 := timeAddDays firstCarrington (meanSynodicPeriod * (c - 1.0))
    let refine (e : TT) : TT :=
      let dcrot := c - stub.eval e
      timeAddDays e (dcrot * meanSynodicPeriod)
    .ok (refine (refine est0))

/-! ## Eclipse amount -/

/-- erfa `s2p` of heliographic spherical `(lon, lat, r)` stored in degrees (`lon` already wrapped): the Cartesian triple. -/
def sph2cart (lon lat r : Float) : Float × Float × Float :=
  let cl := cosB (lon * deg2rad)
  let sl := Float.sin (lon * deg2rad)
  let cp := cosB (lat * deg2rad)
  let sp := Float.sin (lat * deg2rad)
  (r * (cl * cp), r * (sl * cp), r * sp)

/-- erfa `pdp` -/
def dot3 (a b : Float × Float × Float) : Float := a.1 * b.1 + a.2.1 * b.2.1 + a.2.2 * b.2.2

/-- The eclipse as a fraction in `[0, 1]` (NaN stays NaN), before `.to(u.percent)`. -/
def eclipseFraction (olon olat orad mlon mlat mrad : Float) (rMoon : Float) : Float :=
  let oc := sph2cart olon olat orad
  let mc := sph2cart mlon mlat mrad
  let vs : Float × Float × Float := (-oc.1, -oc.2.1, -oc.2.2)
  let vm : Float × Float × Float := (mc.1 - oc.1, mc.2.1 - oc.2.1, mc.2.2 - oc.2.2)
  let dist := Float.sqrt (dot3 vm vm)
  let kmToOne := 1.0 * (1.0 / 1000.0)
  let rSun : Float := 695700000.0
  let s := Float.asin ((rSun / orad) * kmToOne)
  let m := Float.asin ((rMoon / dist) * kmToOne)
  let d := Float.acos (dot3 vs vm / (orad * dist))
  let cs := cosB s
  let ss := Float.sin s
  let cm := cosB m
  let sm := Float.sin m
  let cd := cosB d
  let sd := Float.sin d
  let areaS := 2.0 * pi * (1.0 - cs)
  let areaM := 2.0 * pi * (1.0 - cm)
  let a1 := (cd - cs * cm) / (ss * sm)
  let a2 := (cm - cd * cs) / (sd * ss)
  let a3 := (cs - cd * cm) / (sd * sm)
  let ai0 := 2.0 * (((pi - Float.acos a1) - Float.acos a2 * cs) - Float.acos a3 * cm)
  let ai1 := if d ≥ s + m then 0.0 else ai0
  let ai2 := if m ≥ s + d then areaS else ai1
  let ai3 := if s ≥ m + d then areaM else ai2
  let fr := ai3 / areaS
  -- np.clip(fraction, 0, 1): NaN is not clipped
  if fr.isNaN then fr else if fr < 0.0 then 0.0 else if fr > 1.0 then 1.0 else fr

/-- `R_moon / R_earth` of the two options of `eclipse_amount`, times `R_earth` = 6378100 m (`sun.py:643-646`). -/
def moonRadius : String → Option Float
  | "IAU" => some (0.2725076 * 6378100.0)
  | "minimum" => some (0.272281 * 6378100.0)
  | _ => none

/-- `eclipse_amount(...).value` in percent. -/
def eclipseAmount (moonOpt : String) (olon olat orad mlon mlat mrad : Float) : Except Err Float :=
  match moonRadius moonOpt with
  | none => .error .valueError
  | some rm => .ok (eclipseFraction olon olat orad mlon mlat mrad rm * 100.0)

/-! ## Constants -/

/-- `sun/_constants.py:176-181`: `1 / (rate / 360 deg - 1 / yr)` in days, `yr` = 365.25 d. -/
def synodicPeriod (rate : Float) : Float := 1.0 / (rate / 360.0 - 1.0 / 365.25)

/-- One row of `sunpy.sun.constants.constants`: key, value, `str(unit)`, in the dictionary order of `_constants.py`. -/
structure Const where
  key : String
  value : Float
  unit : String

def constTable : List Const :=
  [⟨"mass", 1.9884754153381438e+30, "kg"⟩, ⟨"radius", 695700000.0, "m"⟩, ⟨"luminosity", 3.828e+26, "W"⟩,
   ⟨"mean distance", 149597870700.0, "m"⟩, ⟨"perihelion distance", 1.471e11, "m"⟩,
   ⟨"aphelion distance", 1.521e11, "m"⟩, ⟨"age", 4.6e9, "yr"⟩, ⟨"solar flux unit", 1e-22, "W / (Hz m2)"⟩,
   ⟨"visual magnitude", -26.75, ""⟩, ⟨"average angular size", 959.63, "arcsec"⟩,
   ⟨"surface area", 6.087e18, "m2"⟩, ⟨"average density", 1409.0, "kg / m3"⟩,
   ⟨"surface gravity", 274.0, "m / s2"⟩, ⟨"moment of inertia", 5.7e54, "kg / m2"⟩,
   ⟨"volume", 1.4122e27, "m3"⟩, ⟨"escape velocity", 6.177e5, "m / s"⟩, ⟨"oblateness", 8.01, "marcsec"⟩,
   ⟨"metallicity", 0.0122, ""⟩, ⟨"sunspot cycle", 11.4, "yr"⟩,
   ⟨"average intensity", 2.009e7, "W / (sr m2)"⟩, ⟨"effective temperature", 5778.0, "K"⟩,
   ⟨"mass conversion rate", 4300e6, "kg / s"⟩, ⟨"center density", 1.622e5, "kg / m3"⟩,
   ⟨"center temperature", 1.571e7, "K"⟩, ⟨"absolute magnitude", 4.83, ""⟩,
   ⟨"mean energy production", 193.7e-6, "J / kg"⟩, ⟨"ellipticity", 5e-5, ""⟩,
   ⟨"GM", 132.712e6, "km3 / s2"⟩, ⟨"W_0", 84.176, "deg"⟩, ⟨"sidereal rotation rate", 14.1844, "deg / d"⟩,
   ⟨"first Carrington rotation (JD TT)", 2398167.4, "d"⟩, ⟨"mean synodic period", meanSynodicPeriod, "d"⟩,
   ⟨"alpha_0", 286.13, "deg"⟩, ⟨"delta_0", 63.87, "deg"⟩]

end SunpyLean.Sun
