import Lean.Meta.WHNF
open Lean

/-- 名称哈希：与 C# 侧完全一致 -/
def nameHash (n : Name) : Nat :=
  n.toString.foldl (fun acc c => (acc * 131 + c.toNat) % 1000000007) 0

def putU64 (b : Array UInt8) (x : UInt64) : Array UInt8 :=
  let byte (s : UInt64) : UInt8 := UInt8.ofNat ((x >>> s) &&& 0xFF).toNat
  b.push (byte 0) |>.push (byte 8) |>.push (byte 16) |>.push (byte 24)
   |>.push (byte 32) |>.push (byte 40) |>.push (byte 48) |>.push (byte 56)

def mkN (b : Array UInt8) (tag a bb c : UInt64) : Array UInt8 :=
  putU64 (putU64 (putU64 (putU64 b tag) a) bb) c

partial def encLevel (b : Array UInt8) (l : Level) : Array UInt8 × Nat :=
  match l with
  | .zero => (mkN b 20 0 0 0, b.size)
  | .param n => (mkN b 24 (UInt64.ofNat (nameHash n)) 0 0, b.size)
  | .mvar m => (mkN b 25 (UInt64.ofNat (nameHash m.name)) 0 0, b.size)
  | .succ c => let (b1, o1) := encLevel b c; (mkN b1 21 (UInt64.ofNat o1) 0 0, b1.size)
  | .max a c => let (b1, o1) := encLevel b a; let (b2, o2) := encLevel b1 c; (mkN b2 22 (UInt64.ofNat o1) (UInt64.ofNat o2) 0, b2.size)
  | .imax a c => let (b1, o1) := encLevel b a; let (b2, o2) := encLevel b1 c; (mkN b2 23 (UInt64.ofNat o1) (UInt64.ofNat o2) 0, b2.size)

partial def encLevels (b : Array UInt8) (us : List Level) : Array UInt8 × Nat :=
  match us with
  | [] => (mkN b 31 0 0 0, b.size)
  | u :: rest => let (b1, o1) := encLevel b u; let (b2, o2) := encLevels b1 rest; (mkN b2 30 (UInt64.ofNat o1) (UInt64.ofNat o2) 0, b2.size)

partial def encExpr (b : Array UInt8) (e : Expr) : Array UInt8 × Nat :=
  match e with
  | .bvar i => (mkN b 1 i.toUInt64 0 0, b.size)
  | .fvar id => (mkN b 2 (UInt64.ofNat (nameHash id.name)) 0 0, b.size)
  | .mvar id => (mkN b 3 (UInt64.ofNat (nameHash id.name)) 0 0, b.size)
  | .const n us => let (b1, o1) := encLevels b us; (mkN b1 4 (UInt64.ofNat (nameHash n)) (UInt64.ofNat o1) 0, b1.size)
  | .lit (.natVal v) => (mkN b 9 v.toUInt64 0 0, b.size)
  | .sort l => let (b1, o1) := encLevel b l; (mkN b1 10 (UInt64.ofNat o1) 0 0, b1.size)
  | .proj n i s => let (b1, o1) := encExpr b s; (mkN b1 11 (UInt64.ofNat (nameHash n)) (UInt64.ofNat i) (UInt64.ofNat o1), b1.size)
  | .app f a => let (b1, o1) := encExpr b f; let (b2, o2) := encExpr b1 a; (mkN b2 5 (UInt64.ofNat o1) (UInt64.ofNat o2) 0, b2.size)
  | .lam _ t bd bi => let (b1, o1) := encExpr b t; let (b2, o2) := encExpr b1 bd; (mkN b2 6 (UInt64.ofNat o1) (UInt64.ofNat o2) (UInt64.ofNat (biNat bi)), b2.size)
  | .forallE _ t bd bi => let (b1, o1) := encExpr b t; let (b2, o2) := encExpr b1 bd; (mkN b2 7 (UInt64.ofNat o1) (UInt64.ofNat o2) (UInt64.ofNat (biNat bi)), b2.size)
  | .letE _ t v bd _ => let (b1, o1) := encExpr b t; let (b2, o2) := encExpr b1 v; let (b3, o3) := encExpr b2 bd; (mkN b3 8 (UInt64.ofNat o1) (UInt64.ofNat o2) (UInt64.ofNat o3), b3.size)
  | .mdata _ e => encExpr b e
  | _ => (mkN b 0 0 0 0, b.size)
where
  biNat : BinderInfo → Nat
    | .default => 0
    | .implicit => 1
    | .strictImplicit => 2
    | .instImplicit => 3

def hexDigit (x : Nat) : Char :=
  if x < 10 then Char.ofNat (48 + x) else Char.ofNat (87 + x)

def toHex (b : Array UInt8) : String :=
  let rec go (i : Nat) (acc : String) : String :=
    if i >= b.size then acc
    else
      let x := (b[i]!).toNat
      go (i + 1) (acc.push (hexDigit (x / 16)) |>.push (hexDigit (x % 16)))
  go 0 ""

def main : IO Unit := do
  let env ← importModules #[{module := `Lean.Meta.WHNF}] {} 0
  let mut b : Array UInt8 := #[]
  let mut out : Array String := #[]
  let mut seen : Std.HashSet Name := {}
  let mut queue : Array Name := #[`Nat.add, `Nat.mul]
  let mut qi : Nat := 0
  let mut defCount := 0
  let mut recCount := 0
  let mut ctorCount := 0
  while qi < queue.size && defCount + recCount + ctorCount < 120 do
    let n := queue[qi]!
    qi := qi + 1
    if seen.contains n then continue
    seen := seen.insert n
    out := out.push s!"NAME {nameHash n} {n}"
    match env.find? n with
    | some (.defnInfo v) =>
      let (b1, r) := encExpr b v.value
      b := b1
      out := out.push s!"DEF {nameHash n} {r}"
      defCount := defCount + 1
      for c in v.value.getUsedConstants do
        if !seen.contains c then queue := queue.push c
    | some (.recInfo v) =>
      out := out.push s!"REC {nameHash n} {v.numParams} {v.numMotives} {v.numMinors} {v.getMajorIdx}"
      recCount := recCount + 1
      for rule in v.rules do
        let (b1, r) := encExpr b rule.rhs
        b := b1
        out := out.push s!"RULE {nameHash n} {nameHash rule.ctor} {rule.nfields} {r}"
        for c in rule.rhs.getUsedConstants do
          if !seen.contains c then queue := queue.push c
    | some (.ctorInfo v) =>
      out := out.push s!"CTOR {nameHash n} {v.numParams} {v.numFields}"
      ctorCount := ctorCount + 1
      for c in v.type.getUsedConstants do
        if !seen.contains c then queue := queue.push c
    | some (.inductInfo v) =>
      for c in v.ctors do
        if !seen.contains c then queue := queue.push c
    | _ => pure ()
  -- 测试用例
  let cases : Array Expr := #[
    mkApp2 (.const `Nat.add []) (.lit (.natVal 2)) (.lit (.natVal 3)),
    mkApp2 (.const `Nat.add []) (.app (.const `Nat.succ []) (.const `Nat.zero [])) (.lit (.natVal 3)),
    mkApp2 (.const `Nat.mul []) (.app (.const `Nat.succ []) (.const `Nat.zero [])) (.lit (.natVal 5))
  ]
  for c in cases do
    let (b1, r) := encExpr b c
    b := b1
    out := out.push s!"CASE {r}"
  out := out.push s!"BUFFER {toHex b}"
  for line in out do IO.println line
  IO.println s!"DONE defs={defCount} recs={recCount} ctors={ctorCount} buf={b.size}"
