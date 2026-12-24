/-
  XDesign.Core
  ------------
  Verified core fragment of the redesigned X language.

  This fragment is a strict subset of the surface syntax in
  `doc/x-language-from-scratch-design.md`:

    - mutable integer / boolean variables (indexed 0..n-1),
    - expressions with arithmetic, comparisons, boolean operators and `if` expressions,
    - blocks, assignment, `if ... then ... else`, `while`, `return`.

  The fragment is expressive enough for the Turing-completeness proof
  (see `XDesign.Turing`) and is used to state and prove feasibility
  properties (determinism, type preservation, decidable type checking).
-/
namespace XDesign

/-- Value types of the core fragment. -/
inductive Ty where
  | integer : Ty
  | boolean : Ty
  deriving Repr, DecidableEq, BEq

/-- Pure expressions over indexed variables. -/
inductive Expr where
  | lit (n : Nat)
  | bool (b : Bool)
  | var (i : Nat)
  | add (a b : Expr)
  | sub (a b : Expr)
  | mul (a b : Expr)
  | div (a b : Expr)
  | mod (a b : Expr)
  | eq (a b : Expr)
  | ne (a b : Expr)
  | lt (a b : Expr)
  | le (a b : Expr)
  | band (a b : Expr)
  | bor (a b : Expr)
  | bnot (a : Expr)
  | ite (c a b : Expr)
  deriving Repr, DecidableEq, BEq

/-- Statements of the core fragment. -/
inductive Stmt where
  | skip
  | assign (i : Nat) (e : Expr)
  | seq (s1 s2 : Stmt)
  | ifStmt (c : Expr) (s1 s2 : Stmt)
  | whileStmt (c : Expr) (body : Stmt)
  | returnStmt (e : Expr)

/-- A block written as a statement sequence is desugared to `seq` ending in `skip`. -/
def block : List Stmt → Stmt
  | [] => .skip
  | s :: ss => .seq s (block ss)

/-- A core program: a fixed list of variable types plus a body statement. -/
structure Program where
  ctx : List Ty
  body : Stmt

/-- Type lookup for indexed variables. -/
def lookupCtx : List Ty → Nat → Option Ty
  | [], _ => none
  | t :: _, 0 => some t
  | _ :: ts, i + 1 => lookupCtx ts i

/-- A store maps variable indices to natural numbers (booleans are 0 or 1). -/
abbrev Store := Nat → Nat

/-- Pointwise store update. -/
def Store.set (st : Store) (i : Nat) (v : Nat) : Store :=
  fun j => if j = i then v else st j

@[simp] theorem Store.set_same (st : Store) (i v : Nat) : (st.set i v) i = v := by
  simp [Store.set]

theorem Store.set_other {st : Store} {i j v : Nat} (h : j ≠ i) : (st.set i v) j = st j := by
  simp [Store.set, h]

/-- A value has a type: integers are unconstrained, booleans are 0 or 1. -/
def ValHasType : Ty → Nat → Prop
  | .integer, _ => True
  | .boolean, v => v = 0 ∨ v = 1

/-- A store is well-typed under a variable context. -/
def StoreOk (ctx : List Ty) (st : Store) : Prop :=
  ∀ (i : Nat) (t : Ty), lookupCtx ctx i = some t → ValHasType t (st i)

/-- Total expression evaluation. Division by zero follows Lean's `Nat` convention (result 0). -/
def Expr.eval (st : Store) : Expr → Nat
  | .lit n => n
  | .bool b => if b then 1 else 0
  | .var i => st i
  | .add a b => Expr.eval st a + Expr.eval st b
  | .sub a b => Expr.eval st a - Expr.eval st b
  | .mul a b => Expr.eval st a * Expr.eval st b
  | .div a b => Expr.eval st a / Expr.eval st b
  | .mod a b => Expr.eval st a % Expr.eval st b
  | .eq a b => if Expr.eval st a = Expr.eval st b then 1 else 0
  | .ne a b => if Expr.eval st a ≠ Expr.eval st b then 1 else 0
  | .lt a b => if Expr.eval st a < Expr.eval st b then 1 else 0
  | .le a b => if Expr.eval st a ≤ Expr.eval st b then 1 else 0
  | .band a b => if Expr.eval st a ≠ 0 ∧ Expr.eval st b ≠ 0 then 1 else 0
  | .bor a b => if Expr.eval st a ≠ 0 ∨ Expr.eval st b ≠ 0 then 1 else 0
  | .bnot a => if Expr.eval st a = 0 then 1 else 0
  | .ite c a b => if Expr.eval st c ≠ 0 then Expr.eval st a else Expr.eval st b

/-- Declarative expression typing relation. -/
inductive HasType (ctx : List Ty) : Expr → Ty → Prop
  | lit (n : Nat) : HasType ctx (.lit n) .integer
  | bool (b : Bool) : HasType ctx (.bool b) .boolean
  | var {i t} : lookupCtx ctx i = some t → HasType ctx (.var i) t
  | add {a b} : HasType ctx a .integer → HasType ctx b .integer → HasType ctx (.add a b) .integer
  | sub {a b} : HasType ctx a .integer → HasType ctx b .integer → HasType ctx (.sub a b) .integer
  | mul {a b} : HasType ctx a .integer → HasType ctx b .integer → HasType ctx (.mul a b) .integer
  | div {a b} : HasType ctx a .integer → HasType ctx b .integer → HasType ctx (.div a b) .integer
  | mod {a b} : HasType ctx a .integer → HasType ctx b .integer → HasType ctx (.mod a b) .integer
  | eq {a b t} : HasType ctx a t → HasType ctx b t → HasType ctx (.eq a b) .boolean
  | ne {a b t} : HasType ctx a t → HasType ctx b t → HasType ctx (.ne a b) .boolean
  | lt {a b} : HasType ctx a .integer → HasType ctx b .integer → HasType ctx (.lt a b) .boolean
  | le {a b} : HasType ctx a .integer → HasType ctx b .integer → HasType ctx (.le a b) .boolean
  | band {a b} : HasType ctx a .boolean → HasType ctx b .boolean → HasType ctx (.band a b) .boolean
  | bor {a b} : HasType ctx a .boolean → HasType ctx b .boolean → HasType ctx (.bor a b) .boolean
  | bnot {a} : HasType ctx a .boolean → HasType ctx (.bnot a) .boolean
  | ite {c a b t} : HasType ctx c .boolean → HasType ctx a t → HasType ctx b t → HasType ctx (.ite c a b) t

/-- Algorithmic expression type checker. -/
def Expr.typeCheck (ctx : List Ty) : Expr → Option Ty
  | .lit _ => some .integer
  | .bool _ => some .boolean
  | .var i => lookupCtx ctx i
  | .add a b =>
      if Expr.typeCheck ctx a = some .integer ∧ Expr.typeCheck ctx b = some .integer
      then some .integer else none
  | .sub a b =>
      if Expr.typeCheck ctx a = some .integer ∧ Expr.typeCheck ctx b = some .integer
      then some .integer else none
  | .mul a b =>
      if Expr.typeCheck ctx a = some .integer ∧ Expr.typeCheck ctx b = some .integer
      then some .integer else none
  | .div a b =>
      if Expr.typeCheck ctx a = some .integer ∧ Expr.typeCheck ctx b = some .integer
      then some .integer else none
  | .mod a b =>
      if Expr.typeCheck ctx a = some .integer ∧ Expr.typeCheck ctx b = some .integer
      then some .integer else none
  | .eq a b =>
      if (Expr.typeCheck ctx a).isSome ∧ Expr.typeCheck ctx a = Expr.typeCheck ctx b
      then some .boolean else none
  | .ne a b =>
      if (Expr.typeCheck ctx a).isSome ∧ Expr.typeCheck ctx a = Expr.typeCheck ctx b
      then some .boolean else none
  | .lt a b =>
      if Expr.typeCheck ctx a = some .integer ∧ Expr.typeCheck ctx b = some .integer
      then some .boolean else none
  | .le a b =>
      if Expr.typeCheck ctx a = some .integer ∧ Expr.typeCheck ctx b = some .integer
      then some .boolean else none
  | .band a b =>
      if Expr.typeCheck ctx a = some .boolean ∧ Expr.typeCheck ctx b = some .boolean
      then some .boolean else none
  | .bor a b =>
      if Expr.typeCheck ctx a = some .boolean ∧ Expr.typeCheck ctx b = some .boolean
      then some .boolean else none
  | .bnot a =>
      if Expr.typeCheck ctx a = some .boolean then some .boolean else none
  | .ite c a b =>
      if Expr.typeCheck ctx c = some .boolean ∧
         (Expr.typeCheck ctx a).isSome ∧
         Expr.typeCheck ctx a = Expr.typeCheck ctx b
      then Expr.typeCheck ctx a else none

/-- Declarative statement well-typedness. -/
inductive WellTyped (ctx : List Ty) : Stmt → Prop
  | skip : WellTyped ctx .skip
  | assign {i e t} : lookupCtx ctx i = some t → HasType ctx e t → WellTyped ctx (.assign i e)
  | seq {s1 s2} : WellTyped ctx s1 → WellTyped ctx s2 → WellTyped ctx (.seq s1 s2)
  | ifStmt {c s1 s2} : HasType ctx c .boolean → WellTyped ctx s1 → WellTyped ctx s2 →
      WellTyped ctx (.ifStmt c s1 s2)
  | whileStmt {c body} : HasType ctx c .boolean → WellTyped ctx body →
      WellTyped ctx (.whileStmt c body)
  | returnStmt {e t} : HasType ctx e t → WellTyped ctx (.returnStmt e)

/-- Algorithmic statement type checker. -/
def checkStmt (ctx : List Ty) : Stmt → Bool
  | .skip => true
  | .assign i e =>
      match lookupCtx ctx i, Expr.typeCheck ctx e with
      | some ti, some te => decide (ti = te)
      | _, _ => false
  | .seq s1 s2 => checkStmt ctx s1 && checkStmt ctx s2
  | .ifStmt c s1 s2 =>
      decide (Expr.typeCheck ctx c = some .boolean) && checkStmt ctx s1 && checkStmt ctx s2
  | .whileStmt c body =>
      decide (Expr.typeCheck ctx c = some .boolean) && checkStmt ctx body
  | .returnStmt e => (Expr.typeCheck ctx e).isSome

/-- Big-step outcome of a statement. -/
inductive Outcome where
  | done (st : Store)
  | returned (st : Store) (v : Nat)

/-- Big-step operational semantics for the core fragment. -/
inductive Exec : Stmt → Store → Outcome → Prop
  | skip {st} : Exec .skip st (.done st)
  | assign {i e st} : Exec (.assign i e) st (.done (st.set i (Expr.eval st e)))
  | seq_done {s1 s2 st st1 out} :
      Exec s1 st (.done st1) → Exec s2 st1 out → Exec (.seq s1 s2) st out
  | seq_return {s1 s2 st st1 v} :
      Exec s1 st (.returned st1 v) → Exec (.seq s1 s2) st (.returned st1 v)
  | if_true {c s1 s2 st out} :
      Expr.eval st c ≠ 0 → Exec s1 st out → Exec (.ifStmt c s1 s2) st out
  | if_false {c s1 s2 st out} :
      Expr.eval st c = 0 → Exec s2 st out → Exec (.ifStmt c s1 s2) st out
  | while_false {c body st} :
      Expr.eval st c = 0 → Exec (.whileStmt c body) st (.done st)
  | while_true {c body st st1 out} :
      Expr.eval st c ≠ 0 → Exec body st (.done st1) →
      Exec (.whileStmt c body) st1 out → Exec (.whileStmt c body) st out
  | while_return {c body st st1 v} :
      Expr.eval st c ≠ 0 → Exec body st (.returned st1 v) →
      Exec (.whileStmt c body) st (.returned st1 v)
  | returnStmt {e st} :
      Exec (.returnStmt e) st (.returned st (Expr.eval st e))

end XDesign
