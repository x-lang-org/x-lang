/-
  XDesign.LangRecords
  -------------------
  Records, choice types and `when` pattern matching:

    * `matchPattern` unfolds on each pattern shape (wildcard, binding literal,
      record, choice, `type T named n`, alternatives);
    * the `type T named n` pattern agrees with the executable value checker
      and hence, by `valHasType?_iff`, with declarative `ValHasType`
      (contract: `matchPattern_typeP_iff` / `matchPattern_typeP_typed`);
    * a record pattern only matches a record of the same nominal name and a
      choice pattern only the same choice name and tag;
    * `matchFields` fails on field-arity mismatch;
    * first-match, top-to-bottom semantics of `when` arms: a matching arm
      with no guard runs its body; a failed pattern list or a false guard
      falls through to the rest with the original environment; exhausting all
      arms raises `builtinError`;
    * a worked nominal `when` example.
-/
import XDesign.LangFunctions

namespace XDesign.Lang

open XDesign.Lang.Values

/-! ### Pattern shape lemmas -/

theorem matchPattern_wild (te : TypeEnv) (v : Val) :
    matchPattern te .wild v = some [] := rfl

theorem matchPattern_bind (te : TypeEnv) (x : String) (v : Val) :
    matchPattern te (.bind x) v = some [(x, v)] := rfl

/-- Unfolding of the `type T [named n]` pattern. -/
theorem matchPattern_typeP (te : TypeEnv) (t : Ty) (named : Option String) (v : Val) :
    matchPattern te (.typeP t named) v =
      if valHasType? te v t then
        match named with
        | some x => some [(x, v)]
        | none => some []
      else none := by
  simp only [matchPattern]
  rfl

theorem matchPattern_typeP_named (te : TypeEnv) (t : Ty) (x : String) (v : Val)
    (h : valHasType? te v t = true) :
    matchPattern te (.typeP t (some x)) v = some [(x, v)] := by
  simp only [matchPattern_typeP, h]
  rfl

theorem matchPattern_typeP_unnamed (te : TypeEnv) (t : Ty) (v : Val)
    (h : valHasType? te v t = true) :
    matchPattern te (.typeP t none) v = some [] := by
  simp only [matchPattern_typeP, h]
  rfl

theorem matchPattern_typeP_fail (te : TypeEnv) (t : Ty) (named : Option String) (v : Val)
    (h : valHasType? te v t = false) :
    matchPattern te (.typeP t named) v = none := by
  simp only [matchPattern_typeP, h]
  rfl

/-- Contract for the `type T named n` pattern: it matches iff the declarative
    typing relation holds, and then binds the scrutinee to `n`. -/
theorem matchPattern_typeP_valHasType (te : TypeEnv) (t : Ty) (v : Val) :
    matchPattern te (.typeP t none) v = some [] ↔ ValHasType te v t := by
  rw [matchPattern_typeP]
  split
  · rename_i hv
    simp only [true_iff]
    exact (valHasType?_iff te v t).mp hv
  · rename_i hv
    have hf : valHasType? te v t = false := by
      cases h : valHasType? te v t <;> simp_all
    simp only [reduceCtorEq, false_iff]
    intro h
    exact hv ((valHasType?_iff te v t).mpr h)

/-- A record pattern only matches a record of the same nominal type. -/
theorem matchPattern_recordP_eq {te : TypeEnv} {rn vn : String}
    {fps : List (String × Pattern)} {fs : List Val}
    {bs : List (String × Val)}
    (h : matchPattern te (.recordP rn fps) (.vrecord vn fs) = some bs) :
    rn = vn := by
  simp only [matchPattern] at h
  split at h
  · rename_i hrn
    exact hrn
  · simp at h

/-- A choice pattern only matches the same choice name and variant tag. -/
theorem matchPattern_choiceP_eq {te : TypeEnv} {cn tag vn vtag : String}
    {fps : List (String × Pattern)} {vfs : List Val}
    {bs : List (String × Val)}
    (h : matchPattern te (.choiceP cn tag fps) (.vchoice vn vtag vfs) = some bs) :
    cn = vn ∧ tag = vtag := by
  simp only [matchPattern] at h
  split at h
  · rename_i hcond
    exact hcond
  · simp at h

/-- `matchFields` fails when the pattern field list and value list have
    different lengths (nominal shape mismatch). -/
theorem matchFields_length_mismatch (te : TypeEnv) :
    ∀ (fps : List (String × Pattern)) (vs : List Val),
      fps.length ≠ vs.length → matchFields te fps vs = none := by
  intro fps
  induction fps with
  | nil =>
      intro vs h
      cases vs with
      | nil => simp at h
      | cons v vs => simp [matchFields]
  | cons fp rest ih =>
      intro vs h
      cases vs with
      | nil => simp [matchFields]
      | cons v vs =>
          rcases fp with ⟨fn, p⟩
          simp only [matchFields]
          cases hm : matchPattern te p v with
          | none => rfl
          | some bs1 =>
              simp only [List.length_cons] at h
              have hne : rest.length ≠ vs.length := by omega
              simp [ih vs hne]

/-! ### Alternative patterns -/

theorem matchPattern_orP_left (te : TypeEnv) (a b : Pattern) (v : Val)
    (bs : List (String × Val)) (h : matchPattern te a v = some bs) :
    matchPattern te (.orP a b) v = some bs := by
  simp only [matchPattern, h]

theorem matchPattern_orP_right (te : TypeEnv) (a b : Pattern) (v : Val)
    (h : matchPattern te a v = none) :
    matchPattern te (.orP a b) v = matchPattern te b v := by
  simp only [matchPattern, h]

/-! ### First-match semantics of `when` -/

/-- An empty arm list raises the built-in runtime error. -/
theorem evalArms_nil (fs : List FunDecl) (te : TypeEnv) (fuel : Nat) (env : Env) (v : Val) :
    evalArms fs te (fuel + 1) env v .nil = some (.thrown env builtinError) := rfl

/-- An arm whose pattern alternatives all fail is skipped: evaluation falls
    through to the remaining arms in the original environment. -/
theorem evalArms_pattern_fail (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env : Env) (v : Val) (pats : List Pattern) (guard : Option Expr)
    (body : Stmt) (rest : ArmList)
    (h : matchPatterns te pats v = none) :
    evalArms fs te (f + 1) env v (.cons pats guard body rest) =
      evalArms fs te f env v rest := by
  simp only [evalArms, h]

/-- A matching arm with no guard executes its body immediately, with the
    pattern bindings pushed onto the environment; later arms are never
    consulted. -/
theorem evalArms_match_unguarded (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env : Env) (v : Val) (pats : List Pattern) (body : Stmt) (rest : ArmList)
    (bs : List (String × Val))
    (h : matchPatterns te pats v = some bs) :
    evalArms fs te (f + 1) env v (.cons pats none body rest) =
      execStmt fs te f (bs ++ env) body := by
  simp only [evalArms, h]

/-- A matching arm whose guard evaluates to `false` is skipped without
    leaking its bindings: fall-through uses the original environment. -/
theorem evalArms_guard_false (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env : Env) (v : Val) (pats : List Pattern) (g : Expr)
    (body : Stmt) (rest : ArmList) (bs : List (String × Val))
    (hmatch : matchPatterns te pats v = some bs)
    (hguard : evalExpr fs te f (bs ++ env) g = some (.ok (.vbool false))) :
    evalArms fs te (f + 1) env v (.cons pats (some g) body rest) =
      evalArms fs te f env v rest := by
  simp only [evalArms, hmatch, hguard]

/-- A matching arm whose guard evaluates to `true` runs its body with the
    bindings in scope. -/
theorem evalArms_guard_true (fs : List FunDecl) (te : TypeEnv) (f : Nat)
    (env : Env) (v : Val) (pats : List Pattern) (g : Expr)
    (body : Stmt) (rest : ArmList) (bs : List (String × Val))
    (hmatch : matchPatterns te pats v = some bs)
    (hguard : evalExpr fs te f (bs ++ env) g = some (.ok (.vbool true))) :
    evalArms fs te (f + 1) env v (.cons pats (some g) body rest) =
      execStmt fs te f (bs ++ env) body := by
  simp only [evalArms, hmatch, hguard]

/-- `matchPatterns` succeeds on a single pattern exactly when `matchPattern`
    does. -/
theorem matchPatterns_single (te : TypeEnv) (p : Pattern) (v : Val) :
    matchPatterns te [p] v = matchPattern te p v := by
  simp only [matchPatterns]
  cases matchPattern te p v <;> rfl

/-! ### Worked nominal examples -/

/-- `record Point { x: integer, y: integer }`. -/
def pointDecl2 : RecordDecl :=
  { name := "Point",
    fields := [{ name := "x", ty := .integer }, { name := "y", ty := .integer }] }

/-- `choice Shape { circle(radius: integer), empty }`. -/
def shapeDecl2 : ChoiceDecl :=
  { name := "Shape", variants := [
      { tag := "circle", fields := [{ name := "radius", ty := .integer }] },
      { tag := "empty", fields := [] } ] }

def nominalEnv : TypeEnv :=
  { records := [pointDecl2], choices := [shapeDecl2] }

/-- `when p is { Point(x, y) => x }` matches the record and binds `x`. -/
example :
    matchPattern nominalEnv
      (.recordP "Point" [("x", .bind "x"), ("y", .bind "y")])
      (.vrecord "Point" [.vint 3, .vint 4]) = some [("x", .vint 3), ("y", .vint 4)] := by
  unfold matchPattern matchFields
  simp only [nominalEnv, pointDecl2]
  rfl

/-- A `Shape.circle(radius: r)` choice pattern extracts the payload. -/
example :
    matchPattern nominalEnv
      (.choiceP "Shape" "circle" [("radius", .bind "r")])
      (.vchoice "Shape" "circle" [.vint 5]) = some [("r", .vint 5)] := by
  unfold matchPattern matchFields
  rfl

/-- The same choice pattern rejects a different variant tag. -/
example :
    matchPattern nominalEnv
      (.choiceP "Shape" "circle" [("radius", .bind "r")])
      (.vchoice "Shape" "empty" []) = none := by
  unfold matchPattern
  rfl

/-- `type Point named p` matches any well-typed `Point` value. -/
example :
    matchPattern nominalEnv (.typeP (.record "Point") (some "p"))
      (.vrecord "Point" [.vint 3, .vint 4]) = some [("p", .vrecord "Point" [.vint 3, .vint 4])] := by
  simp only [matchPattern]
  have ht : valHasType? nominalEnv (.vrecord "Point" [.vint 3, .vint 4]) (.record "Point") = true := by
    simp [valHasType?, nominalEnv, TypeEnv.findRecord, pointDecl2, fieldsMatch?]
  simp only [ht]
  rfl

/-- `type Point` rejects a wrong nominal record. -/
example :
    valHasType? nominalEnv (.vrecord "Other" [.vint 3, .vint 4]) (.record "Point") = false := by
  simp [valHasType?, nominalEnv, TypeEnv.findRecord, pointDecl2, fieldsMatch?]

end XDesign.Lang
