import Lean.Meta.WHNF
open Lean

def main : IO Unit := do
  let env ← importModules #[{module := `Lean.Meta.WHNF}] {} 0
  IO.println s!"env ok, constants={env.constants.map₁.size}"
  for n in [`Nat, `Nat.zero, `Nat.succ, `Nat.add, `Nat.rec, `List, `List.cons, `List.nil, `List.rec, `Bool, `Bool.true, `Bool.false] do
    match env.find? n with
    | none => IO.println s!"{n} : <none>"
    | some ci =>
      match ci with
      | .defnInfo v =>
        IO.println s!"{n} : defn levelParams={v.levelParams.length} type={v.type} valueIsSome={true}"
      | .axiomInfo _ => IO.println s!"{n} : axiom"
      | .thmInfo _ => IO.println s!"{n} : thm"
      | .opaqueInfo _ => IO.println s!"{n} : opaque"
      | .quotInfo _ => IO.println s!"{n} : quot"
      | .inductInfo v =>
        IO.println s!"{n} : induct nparams={v.numParams} nindices={v.numIndices} ctors={v.ctors.length}"
      | .ctorInfo v =>
        IO.println s!"{n} : ctor induct={v.induct} nparams={v.numParams} nfields={v.numFields}"
      | .recInfo v =>
        IO.println s!"{n} : rec nparams={v.numParams} nmotives={v.numMotives} nminors={v.numMinors} majorIdx={v.getMajorIdx} rules={v.rules.length}"
  IO.println "DONE"
