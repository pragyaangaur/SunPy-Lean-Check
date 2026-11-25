/-!
# The attribute algebra of `sunpy.net` (`net/attr.py`)

Core Lean only. This file models the AND and OR operators on attributes with the exact Python dispatch, the
collision rules, equality and the normal form that results. What is modelled and what is left out:

* Modelled: `Attr.__and__`, `Attr.__or__`, `DummyAttr`, `AttrAnd.__and__`, `AttrOr.__or__`, `AttrOr.__and__`, the
  reflected operators `__rand__` (`AttrAnd`, `AttrOr`), `collides` for each leaf class, `Attr.__eq__` (which
  compares `vars()` and ignores the class), `AttrAnd.__eq__` and `AttrOr.__eq__` (set equality), the
  `EventType.__or__` merge of `net/hek/attrs.py:71-75`, and the TypeError that Python raises when `__and__`
  returns `NotImplemented` and the other side has no reflected method.
* A leaf is one of the classes `Instrument`, `Detector`, `Level`, `Provider`, cdaweb `Dataset` and soar `Product` (all
  `SimpleAttr`), jsoc `Segment` and `PrimeKey`, hek `Contains` and `SpatialRegion`,
  `Time`, `Wavelength` in Angstrom with integer bounds, hek `EventType`, `AR`, `FL` and `HEKAttr`. A leaf carries a
  class tag and the payload, so `vars(self)` is the pair of a schema tag and the payload (`Leaf.key`).
* Left out: `AttrWalker` dispatch on arbitrary Python classes (the walkers of hek, jsoc, soar and cdaweb are
  modelled in `ModelWalk.lean` on this term type), `ValueAttr`, the registry, `update_values` and the printing.

Source lines are cited as `net/attr.py:<line>` relative to `vendor/sunpy/sunpy/`.
-/

namespace SunpyLean.Net

/-- The classes of leaf attributes the model knows. `ar` and `fl` are the module level instances `hek.attrs.AR` and
`FL`, subclasses of `EventType`. -/
inductive Cls
  | instrument | detector | level | segment | primekey | time | wave | evt | ar | fl | hek
  | provider | dataset | product | contains | region
  deriving DecidableEq, Repr, Inhabited

/-- A leaf attribute. `val` is the payload that `vars(self)` holds (the value, the item, `lo.hi` of a range, the
label and value of a prime key, the value of a `HEKAttr`), `name` and `op` are used by `HEKAttr` only. -/
structure Leaf where
  cls : Cls
  val : String
  name : String := ""
  op : String := ""
  deriving DecidableEq, Repr, Inhabited

/-- The fingerprint of `vars(self)`. `Attr.__eq__` (net/attr.py:121-124) compares `vars(self) == vars(other)` and never
looks at the class, so two classes with the same instance variable names and equal values are equal. -/
def Leaf.key (l : Leaf) : String :=
  match l.cls with
  | .instrument | .detector | .level | .segment | .provider | .dataset | .product => "V|" ++ l.val
  | .contains => "C|" ++ l.val
  | .region => "R|" ++ l.val
  | .primekey => "P|" ++ l.val
  | .time => "T|" ++ l.val
  | .wave => "W|" ++ l.val
  | .evt | .ar | .fl => "E|" ++ l.val
  | .hek => "H|" ++ l.name ++ "|" ++ l.op ++ "|" ++ l.val

/-- How a leaf prints in the difftest. -/
def Leaf.render (l : Leaf) : String :=
  match l.cls with
  | .instrument => "I." ++ l.val
  | .detector => "D." ++ l.val
  | .level => "L." ++ l.val
  | .segment => "S." ++ l.val
  | .primekey => "P." ++ l.val
  | .time => "T." ++ l.val
  | .wave => "W." ++ ".".intercalate ((l.val.splitOn ".").take 2)
  | .evt => "E." ++ l.val
  | .ar => "A"
  | .fl => "F"
  | .hek => "H." ++ l.name ++ "." ++ l.op ++ "." ++ l.val
  | .provider => "O." ++ l.val
  | .dataset => "Z." ++ l.val
  | .product => "Q." ++ l.val
  | .contains => "C" ++ (if l.val.isEmpty then "" else "." ++ l.val)
  | .region => "R." ++ l.val

def Cls.isEvt : Cls → Bool
  | .evt | .ar | .fl => true
  | _ => false

/-- `a.collides(b)` for two leaves. `SimpleAttr.collides` is `isinstance(other, self.__class__)`
(net/attr.py:268-269), `Time.collides` uses the exact type (net/_attrs.py:55-59), `Wavelength.collides` is
`isinstance` (net/_attrs.py:136), `Segment` and `PrimeKey` never collide (jsoc/attrs.py), `EventType.collides` is
`isinstance(other, EventType)` and `AttrComparison.collides` needs the same operator and name
(net/attr.py:289-292). -/
def leafCollides (a b : Leaf) : Bool :=
  match a.cls with
  | .instrument => b.cls == .instrument
  | .detector => b.cls == .detector
  | .level => b.cls == .level
  | .segment | .primekey => false
  | .time => b.cls == .time
  | .wave => b.cls == .wave
  | .evt | .ar | .fl => b.cls.isEvt
  | .hek => b.cls == .hek && a.op == b.op && a.name == b.name
  | .provider => b.cls == .provider
  | .dataset => b.cls == .dataset
  | .product => b.cls == .product
  | .contains => false
  | .region => b.cls == .region

/-- An attribute term: a leaf, `DummyAttr`, `AttrAnd` or `AttrOr`. -/
inductive T
  | leaf (l : Leaf)
  | dummy
  | and (xs : List T)
  | or (xs : List T)
  deriving Repr, Inhabited

/-- The result of calling a Python method: `NotImplemented`, a raised `TypeError`, or a value. -/
inductive Res
  | ni
  | err
  | ok (t : T)
  deriving Inhabited

namespace T

/-- How a term prints in the difftest, the same as the Python `render` of `difftest/net_attr_diff.py`. -/
partial def render : T → String
  | .leaf l => l.render
  | .dummy => "_"
  | .and xs => "&[" ++ ",".intercalate (xs.map render) ++ "]"
  | .or xs => "|[" ++ ",".intercalate (xs.map render) ++ "]"

end T

/-! ## Collision and equality -/

/-- `a.collides(b)`: `Attr.collides` of the leaf classes, `DummyAttr.collides` is `False` (net/attr.py:215-216),
`AttrAnd.collides` is `any(...)` (net/attr.py:350-351) and `AttrOr.collides` is `all(...)` (net/attr.py:427-428). A leaf
never collides with a composite. -/
def tcol : Nat → T → T → Bool
  | 0, _, _ => false
  | n + 1, a, b =>
    match a with
    | .leaf x => (match b with | .leaf y => leafCollides x y | _ => false)
    | .dummy => false
    | .and xs => xs.any (fun e => tcol n e b)
    | .or xs => xs.all (fun e => tcol n e b)

/-- `a == b`. Leaves compare `vars` (net/attr.py:121-124), `DummyAttr` compares by type (net/attr.py:218-219),
`AttrAnd` and `AttrOr` compare the sets of their elements (net/attr.py:340-343 and 414-417). -/
def teq : Nat → T → T → Bool
  | 0, _, _ => false
  | n + 1, a, b =>
    match a, b with
    | .leaf x, .leaf y => x.key == y.key
    | .dummy, .dummy => true
    | .and xs, .and ys =>
        xs.all (fun x => ys.any (fun y => teq n x y)) && ys.all (fun y => xs.any (fun x => teq n y x))
    | .or xs, .or ys =>
        xs.all (fun x => ys.any (fun y => teq n x y)) && ys.all (fun y => xs.any (fun x => teq n y x))
    | _, _ => false

def isOr : T → Bool | .or _ => true | _ => false

/-- Combine the results of a list comprehension: the first `TypeError` wins. -/
def allOk : List Res → Option (List T)
  | [] => some []
  | .ok t :: r => (allOk r).map (t :: ·)
  | _ :: _ => none

/-! ## The operators -/

mutual
/-- `a.__and__(b)`, the method of the class of `a` (net/attr.py:55-62, 215-216, 330-338, 395-396 and 408-409). -/
def andM : Nat → T → T → Res
  | 0, _, _ => .err
  | n + 1, a, b =>
    match a with
    | .dummy => .ok b
    | .leaf _ =>
      match b with
      | .or ys =>
          match allOk (ys.map (fun e => opAnd n e a)) with
          | some zs => .ok (.or zs)
          | none => .err
      | _ =>
          if tcol n a b then .ni
          else match b with
            | .and ys => .ok (.and (a :: ys))
            | _ => .ok (.and [a, b])
    | .and xs =>
        if xs.any (fun e => tcol n b e) then .ni
        else match b with
          | .and ys => .ok (.and (xs ++ ys))
          | .or ys =>
              match allOk (ys.map (fun e => opAnd n e a)) with
              | some zs => .ok (.or zs)
              | none => .err
          | _ => .ok (.and (xs ++ [b]))
    | .or xs =>
        match allOk (xs.map (fun e => opAnd n e b)) with
        | some zs => .ok (.or zs)
        | none => .err

/-- `a & b`: call `a.__and__(b)`, and on `NotImplemented` call the reflected `b.__rand__(a)` when `b` is an
`AttrAnd` or an `AttrOr` (net/attr.py:345 and 410), otherwise Python raises `TypeError`. -/
def opAnd : Nat → T → T → Res
  | 0, _, _ => .err
  | n + 1, a, b =>
    match andM n a b with
    | .ok t => .ok t
    | .err => .err
    | .ni =>
      match b with
      | .and _ | .or _ => (match andM n b a with | .ok t => .ok t | _ => .err)
      | _ => .err
end

/-- `a | b`, which never returns `NotImplemented`. `Attr.__or__` (net/attr.py:64-71) returns `self` when `self == other`;
`AttrOr.__or__` (net/attr.py:376-380) never removes duplicates; `EventType.__or__` (hek/attrs.py:71-75) merges two event
types into one with a comma joined item. `AttrAnd` has no `__or__` of its own and uses `Attr.__or__`. -/
def opOr (n : Nat) (a b : T) : Res :=
  match a with
  | .dummy => .ok b
  | .or xs => (match b with | .or ys => .ok (.or (xs ++ ys)) | _ => .ok (.or (xs ++ [b])))
  | _ =>
    let attrOr : Res :=
      if teq n a b then .ok a
      else match b with
        | .or ys => .ok (.or (a :: ys))
        | _ => .ok (.or [a, b])
    match a, b with
    | .leaf x, .leaf y =>
        if x.cls.isEvt && y.cls.isEvt then .ok (.leaf { cls := .evt, val := x.val ++ "," ++ y.val })
        else attrOr
    | _, _ => attrOr

/-- The fuel used by the executable model. The terms in the difftest are far shallower. -/
def fuel : Nat := 64

def tand (a b : T) : Res := opAnd fuel a b
def tor (a b : T) : Res := opOr fuel a b
def tEq (a b : T) : Bool := teq fuel a b
def tCol (a b : T) : Bool := tcol fuel a b

/-! ## Expressions -/

/-- An expression over leaves with `&` and `|`. -/
inductive E
  | lf (t : T)
  | band (a b : E)
  | bor (a b : E)

def E.eval : E → Res
  | .lf t => .ok t
  | .band a b =>
    match a.eval, b.eval with
    | .ok x, .ok y => tand x y
    | _, _ => .err
  | .bor a b =>
    match a.eval, b.eval with
    | .ok x, .ok y => tor x y
    | _, _ => .err

/-- A leaf from its difftest token: `I.<s>`, `D.<s>`, `L.<v>`, `S.<v>`, `P.<label>.<v>`, `T.<lo>.<hi>`,
`W.<ulo>.<uhi>`, `E.<item>`, `A`, `F`, `H.<name>.<op>.<v>`, and `_` for `DummyAttr`. -/
def parseLeaf (tok : String) : Option T :=
  match tok.splitOn "." with
  | ["_"] => some .dummy
  | ["A"] => some (.leaf { cls := .ar, val := "ar" })
  | ["F"] => some (.leaf { cls := .fl, val := "fl" })
  | ["I", v] => some (.leaf { cls := .instrument, val := v })
  | ["D", v] => some (.leaf { cls := .detector, val := v })
  | ["L", v] => some (.leaf { cls := .level, val := v })
  | ["S", v] => some (.leaf { cls := .segment, val := v })
  | ["P", l, v] => some (.leaf { cls := .primekey, val := l ++ "." ++ v })
  | ["T", lo, hi] => do
      let a ← lo.toInt?; let b ← hi.toInt?
      some (.leaf { cls := .time, val := s!"{a}.{b}" })
  | ["W", lo, hi] => do
      let a ← lo.toInt?; let b ← hi.toInt?
      let mn := if b < a then b else a
      let mx := if b < a then a else b
      some (.leaf { cls := .wave, val := s!"{a}.{b}.{mn}.{mx}" })
  | ["E", it] => some (.leaf { cls := .evt, val := it })
  | ["O", v] => some (.leaf { cls := .provider, val := v })
  | ["Z", v] => some (.leaf { cls := .dataset, val := v })
  | ["Q", v] => some (.leaf { cls := .product, val := v.toLower })
  | ["C"] => some (.leaf { cls := .contains, val := "" })
  | "C" :: ts => some (.leaf { cls := .contains, val := ".".intercalate ts })
  | "R" :: ts => if ts.length == 5 then some (.leaf { cls := .region, val := ".".intercalate ts }) else none
  | ["H", n, o, v] => some (.leaf { cls := .hek, val := v, name := n, op := o })
  | _ => none

/-- Prefix parser: `&` and `|` take two operands, anything else is a leaf. -/
partial def parseE : List String → Option (E × List String)
  | [] => none
  | "&" :: r => do
      let (a, r) ← parseE r
      let (b, r) ← parseE r
      some (.band a b, r)
  | "|" :: r => do
      let (a, r) ← parseE r
      let (b, r) ← parseE r
      some (.bor a b, r)
  | tok :: r => (parseLeaf tok).map (fun t => (.lf t, r))

end SunpyLean.Net
