/-!
# The `spdiff` line protocol

`spdiff` reads one case per line on stdin and prints one answer per line. A line is
`<op> <arg> <arg> ...` separated by single spaces. Shared argument encodings, matched by
`difftest/harness.py`:

- float64: 16 hex digits of the IEEE 754 bits (`fbits` in Python), so every value is exact.
  Answers print floats with `fshow`, which writes `nan` for every NaN.
- string: UTF-8 bytes in hex, or `-` for the empty string (`sstr` in Python).
- optional value: `N` for Python `None`.
- rational: `p` or `p/q` (`rat_str` in Python).
-/

namespace SunpyLean

abbrev Handler := List String → String

def badInput : String := "BADINPUT"

private def hexVal (c : Char) : Option Nat :=
  if '0' ≤ c ∧ c ≤ '9' then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c ∧ c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else none

def parseHexNat (s : String) : Option Nat :=
  if s.isEmpty then none else s.toList.foldlM (fun acc c => (hexVal c).map (acc * 16 + ·)) 0

def parseFloat (s : String) : Option Float :=
  if s.length != 16 then none else (parseHexNat s).map (fun n => Float.ofBits n.toUInt64)

private def hex16 (n : UInt64) : String :=
  let digits := "0123456789abcdef".toList
  String.ofList <| (List.range 16).reverse.map fun i =>
    digits.getD ((n >>> (4 * i).toUInt64) &&& 15).toNat '0'

/-- A float64 as its bits, or `nan`. Equal strings mean bit-for-bit equal floats. -/
def fshow (x : Float) : String := if x.isNaN then "nan" else hex16 x.toBits

def parseStr (s : String) : Option String :=
  if s == "-" then some "" else do
    let cs := s.toList
    if cs.length % 2 != 0 then none
    let rec go : List Char → Option (List UInt8)
      | a :: b :: r => do
          let x ← hexVal a; let y ← hexVal b
          let rest ← go r
          some ((x * 16 + y).toUInt8 :: rest)
      | _ => some []
    let bytes ← go cs
    String.fromUTF8? ⟨bytes.toArray⟩

def showStr (s : String) : String := if s.isEmpty then "-" else
  String.join (s.toUTF8.toList.map fun b => (hex16 b.toUInt64).drop 14 |>.toString)

def parseRat (s : String) : Option Rat :=
  match s.splitOn "/" with
  | [p] => p.toInt?.map (fun n => (n : Rat))
  | [p, q] => do
      let n ← p.toInt?; let d ← q.toNat?
      if d == 0 then none else some ((n : Rat) / (d : Rat))
  | _ => none

def showRat (r : Rat) : String := if r.den == 1 then toString r.num else s!"{r.num}/{r.den}"

def parseOpt {α} (p : String → Option α) (s : String) : Option (Option α) :=
  if s == "N" then some none else (p s).map some

end SunpyLean
