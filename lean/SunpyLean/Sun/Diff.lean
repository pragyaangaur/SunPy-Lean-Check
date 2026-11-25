import SunpyLean.Common.Handler
import SunpyLean.Sun.Model

/-! The `spdiff_sun` handlers. Operation names start with `sun_`. See `difftest/sun_*_diff.py` for the generators. -/

namespace SunpyLean.Sun

private def fl (s : String) : Option Float := parseFloat s

private def durUnit? : String → Option DurUnit
  | "0" => some .s | "1" => some .min | "2" => some .h | "3" => some .d | _ => none

private def latUnit? : String → Option LatUnit
  | "0" => some .deg | "1" => some .rad | "2" => some .arcsec | _ => none

private def lenUnit? : String → Option LenUnit
  | "0" => some .m | "1" => some .km | "2" => some .au | "3" => some .rsun | _ => none

private def showE (r : Except Err Float) : String :=
  match r with
  | .ok v => fshow v
  | .error e => s!"ERR {e.tag}"

/-- `sun_diffrot dur durUnit lat latUnit model frame` -/
def diffrotH : Handler
  | [d, du, l, lu, m, f] =>
    match fl d, durUnit? du, fl l, latUnit? lu, parseStr m, parseStr f with
    | some d, some du, some l, some lu, some m, some f => showE (differentialRotation d du l lu m f)
    | _, _, _, _, _, _ => badInput
  | _ => badInput

/-- `sun_angrad r rUnit d dUnit` -/
def angradH : Handler
  | [r, ru, d, du] =>
    match fl r, lenUnit? ru, fl d, lenUnit? du with
    | some r, some ru, some d, some du => fshow (angularRadius r ru d du)
    | _, _, _, _ => badInput
  | _ => badInput

/-- `sun_meanobl jd1 jd2` -/
def meanoblH : Handler
  | [a, b] => match fl a, fl b with
    | some a, some b => fshow (meanObliquity a b)
    | _, _ => badInput
  | _ => badInput

/-- `sun_trueobl jd1 jd2 nutobl` -/
def trueoblH : Handler
  | [a, b, n] => match fl a, fl b, fl n with
    | some a, some b, some n => fshow (trueObliquity a b n)
    | _, _, _ => badInput
  | _ => badInput

/-- `sun_ra kind obl lon lat` (`kind` 0 true, 1 apparent: the two functions share the formula) -/
def raH : Handler
  | [_, o, lo, la] => match fl o, fl lo, fl la with
    | some o, some lo, some la => fshow (rightAscension o lo la)
    | _, _, _ => badInput
  | _ => badInput

/-- `sun_dec kind obl lon lat` -/
def decH : Handler
  | [_, o, lo, la] => match fl o, fl lo, fl la with
    | some o, some lo, some la => showE (declination o lo la)
    | _, _, _ => badInput
  | _ => badInput

/-- `sun_crnum jd1 jd2 l0` -/
def crnumH : Handler
  | [a, b, l] => match fl a, fl b, fl l with
    | some a, some b, some l => fshow (carringtonNumber (a, b) l)
    | _, _, _ => badInput
  | _ => badInput

/-- `sun_crtime crot lon|N p off amp w` -/
def crtimeH : Handler
  | [c, lo, p, off, amp, w] =>
    match fl c, parseOpt fl lo, fl p, fl off, fl amp, fl w with
    | some c, some lo, some p, some off, some amp, some w =>
      match carringtonTime c lo ⟨p, off, amp, w⟩ with
      | .ok (a, b) => s!"{fshow a} {fshow b}"
      | .error e => s!"ERR {e.tag}"
    | _, _, _, _, _, _ => badInput
  | _ => badInput

/-- `sun_eclipse moon olon olat orad mlon mlat mrad` -/
def eclipseH : Handler
  | [mo, a, b, c, d, e, f] =>
    match parseStr mo, fl a, fl b, fl c, fl d, fl e, fl f with
    | some mo, some a, some b, some c, some d, some e, some f => showE (eclipseAmount mo a b c d e f)
    | _, _, _, _, _, _, _ => badInput
  | _ => badInput

/-- `sun_const index` -/
def constH : Handler
  | [i] => match i.toNat? with
    | some i => match constTable[i]? with
      | some c => s!"{fshow c.value} {showStr c.unit}"
      | none => badInput
    | none => badInput
  | _ => badInput

/-- `sun_synodic rate` -/
def synodicH : Handler
  | [r] => match fl r with
    | some r => fshow (synodicPeriod r)
    | none => badInput
  | _ => badInput

def handlers : List (String × Handler) :=
  [("sun_diffrot", diffrotH), ("sun_angrad", angradH), ("sun_meanobl", meanoblH), ("sun_trueobl", trueoblH),
   ("sun_ra", raH), ("sun_dec", decH), ("sun_crnum", crnumH), ("sun_crtime", crtimeH),
   ("sun_eclipse", eclipseH), ("sun_const", constH), ("sun_synodic", synodicH)]

end SunpyLean.Sun
