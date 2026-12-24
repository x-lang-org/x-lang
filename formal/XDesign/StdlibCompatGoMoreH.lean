/-
  XDesign.Stdlib.CompatGoMoreH
  ----------------------------
  Additional Lean 4 contract models for the Go build-constraint compatibility
  module `stdlib/ext/compat-go/goconstraint.x`:

  * constraint expression AST (`GcNode`: tag / not / and / or) and evaluator
    (`goconstraint_eval`);
  * negation pushing to negation-normal form (`goconstraint_push_not`) with
    evaluation-preservation theorems;
  * OR/AND splitting lists with evaluator-equivalence, non-emptiness and
    homogeneous-shape theorems;
  * literal recognition (`goconstraint_is_literal`), operator precedence and
    combination (`op_prec`, `combine`);
  * tag character and tag word validation;
  * `//go:build` and legacy `// +build` line recognizers with prefix
    soundness and concrete cases.

  Earlier ledgers inspected: `StdlibCompatGoMore` through `CompatGoMoreG`
  (`ProofLedgerCompatGoMoreG.md`), `StdlibCompatGoReflectMore`, and the
  `StdlibCompatGo2`/`StdlibCompatPure` ledgers.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatGoMoreH

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace GoConstraintMoreH

inductive GcNode where
  | tag (name : List Nat)
  | not (inner : GcNode)
  | and (left right : GcNode)
  | or (left right : GcNode)
  deriving DecidableEq, Repr

def gGcEval (ok : List Nat → Bool) : GcNode → Bool
  | .tag name => ok name
  | .not inner => !(gGcEval ok inner)
  | .and l r => gGcEval ok l && gGcEval ok r
  | .or l r => gGcEval ok l || gGcEval ok r

def gGcPushNot (negate : Bool) : GcNode → GcNode
  | .tag name => if negate then .not (.tag name) else .tag name
  | .not inner => gGcPushNot (!negate) inner
  | .and l r =>
      if negate then .or (gGcPushNot true l) (gGcPushNot true r)
      else .and (gGcPushNot false l) (gGcPushNot false r)
  | .or l r =>
      if negate then .and (gGcPushNot true l) (gGcPushNot true r)
      else .or (gGcPushNot false l) (gGcPushNot false r)

def gGcSplitOr : GcNode → List GcNode
  | .or l r => gGcSplitOr l ++ gGcSplitOr r
  | x => [x]

def gGcSplitAnd : GcNode → List GcNode
  | .and l r => gGcSplitAnd l ++ gGcSplitAnd r
  | x => [x]

def gGcListOr (ok : List Nat → Bool) : List GcNode → Bool
  | [] => false
  | n :: ns => gGcEval ok n || gGcListOr ok ns

def gGcListAnd (ok : List Nat → Bool) : List GcNode → Bool
  | [] => true
  | n :: ns => gGcEval ok n && gGcListAnd ok ns

def gGcIsLiteral : GcNode → Bool
  | .tag _ => true
  | .not (.tag _) => true
  | .not (.not _) => false
  | .not (.and _ _) => false
  | .not (.or _ _) => false
  | .and _ _ => false
  | .or _ _ => false

def gGcOpPrec (op : List Nat) : Nat :=
  if op = [124, 124] then 1 else if op = [38, 38] then 2 else 3

def gGcCombine (op : List Nat) (l r : GcNode) : GcNode :=
  if op = [38, 38] then .and l r else .or l r

def gGcIsTagChar (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    c = 95 ∨ c = 46)

def gGcIsValidTag (s : List Nat) : Bool :=
  s ≠ [] && s.all gGcIsTagChar

def gGcStripOneNL : List Nat → List Nat
  | [] => []
  | [a] => if a = 10 then [] else [a]
  | a :: rest => a :: gGcStripOneNL rest

def gGcHasNL : List Nat → Bool
  | [] => false
  | c :: cs => (c == 10) || gGcHasNL cs

def gGcPrefixOf (p s : List Nat) : Bool :=
  match p, s with
  | [], _ => true
  | _ :: _, [] => false
  | a :: ps, b :: bs => (a == b) && gGcPrefixOf ps bs

def gGcDropWhileSpaceTab : List Nat → List Nat
  | c :: cs => if c = 32 ∨ c = 9 then gGcDropWhileSpaceTab cs else c :: cs
  | [] => []

def gGcIsGoBuildDef (t : List Nat) : Bool :=
  if gGcHasNL t then false
  else if t.length < 10 then false
  else if !gGcPrefixOf (strC "//go:build") t then false
  else if t.length = 10 then true
  else
    match t[10]? with
    | some c => decide (c = 32 ∨ c = 9 ∨ c = 13)
    | none => true

def gGcIsGoBuild (s : List Nat) : Bool := gGcIsGoBuildDef (gGcStripOneNL s)

def gGcIsPlusBuildDef (t : List Nat) : Bool :=
  if gGcHasNL t then false
  else if !gGcPrefixOf [47, 47] t then false
  else
    let r := gGcDropWhileSpaceTab (t.drop 2)
    if !gGcPrefixOf (strC "+build") r then false
    else if r.length = 6 then true
    else
      match r[6]? with
      | some c => decide (c = 32 ∨ c = 9 ∨ c = 13)
      | none => true

def gGcIsPlusBuild (s : List Nat) : Bool := gGcIsPlusBuildDef (gGcStripOneNL s)

theorem goconstraint_eval_constructors (ok : List Nat → Bool) (a : List Nat) (x y : GcNode) :
    gGcEval ok (.tag a) = ok a ∧
    gGcEval ok (.not x) = !(gGcEval ok x) ∧
    gGcEval ok (.and x y) = (gGcEval ok x && gGcEval ok y) ∧
    gGcEval ok (.or x y) = (gGcEval ok x || gGcEval ok y) := by
  simp [gGcEval]

theorem goconstraint_eval_examples :
    gGcEval (fun t => decide (t = strC "linux"))
      (.and (.tag (strC "linux")) (.not (.tag (strC "windows")))) = true ∧
    gGcEval (fun t => decide (t = strC "linux"))
      (.and (.tag (strC "linux")) (.tag (strC "windows"))) = false ∧
    gGcEval (fun t => decide (t = strC "a"))
      (.or (.tag (strC "a")) (.tag (strC "b"))) = true ∧
    gGcEval (fun t => decide (t = strC "a"))
      (.not (.tag (strC "b"))) = true := by decide

theorem goconstraint_push_not_eval (ok : List Nat → Bool) (x : GcNode) (negate : Bool) :
    gGcEval ok (gGcPushNot negate x) =
      if negate then !(gGcEval ok x) else gGcEval ok x := by
  induction x generalizing negate with
  | tag t =>
      cases negate <;> simp [gGcPushNot, gGcEval]
  | not inner ih =>
      simp only [gGcPushNot]
      cases negate with
      | false => simp [gGcEval, ih true]
      | true => simp [gGcEval, ih false]
  | and l r ihl ihr =>
      cases negate with
      | false =>
          simp only [gGcPushNot, Bool.false_eq_true, ite_false, gGcEval]
          rw [ihl false, ihr false]
          simp
      | true =>
          simp only [gGcPushNot, ite_true, gGcEval]
          rw [ihl true, ihr true]
          cases h1 : gGcEval ok l <;> cases h2 : gGcEval ok r <;> simp
  | or l r ihl ihr =>
      cases negate with
      | false =>
          simp only [gGcPushNot, Bool.false_eq_true, ite_false, gGcEval]
          rw [ihl false, ihr false]
          simp
      | true =>
          simp only [gGcPushNot, ite_true, gGcEval]
          rw [ihl true, ihr true]
          cases h1 : gGcEval ok l <;> cases h2 : gGcEval ok r <;> simp

theorem goconstraint_push_not_false_eval (ok : List Nat → Bool) (x : GcNode) :
    gGcEval ok (gGcPushNot false x) = gGcEval ok x := by
  rw [goconstraint_push_not_eval]; simp

theorem goconstraint_push_not_true_eval (ok : List Nat → Bool) (x : GcNode) :
    gGcEval ok (gGcPushNot true x) = !(gGcEval ok x) := by
  rw [goconstraint_push_not_eval]; simp

theorem goconstraint_push_not_examples :
    gGcPushNot true (.tag (strC "a")) = .not (.tag (strC "a")) ∧
    gGcPushNot false (.tag (strC "a")) = .tag (strC "a") ∧
    gGcPushNot true (.not (.tag (strC "a"))) = .tag (strC "a") ∧
    gGcPushNot false (.not (.tag (strC "a"))) = .not (.tag (strC "a")) ∧
    gGcPushNot true (.and (.tag (strC "a")) (.tag (strC "b"))) =
      .or (.not (.tag (strC "a"))) (.not (.tag (strC "b"))) ∧
    gGcPushNot true (.or (.tag (strC "a")) (.tag (strC "b"))) =
      .and (.not (.tag (strC "a"))) (.not (.tag (strC "b"))) := by decide

theorem goconstraint_list_or_append (ok : List Nat → Bool) (a b : List GcNode) :
    gGcListOr ok (a ++ b) = (gGcListOr ok a || gGcListOr ok b) := by
  induction a with
  | nil => simp [gGcListOr]
  | cons n ns ih => simp [gGcListOr, ih, Bool.or_assoc]

theorem goconstraint_list_and_append (ok : List Nat → Bool) (a b : List GcNode) :
    gGcListAnd ok (a ++ b) = (gGcListAnd ok a && gGcListAnd ok b) := by
  induction a with
  | nil => simp [gGcListAnd]
  | cons n ns ih => simp [gGcListAnd, ih, Bool.and_assoc]

theorem goconstraint_split_or_eval (ok : List Nat → Bool) (x : GcNode) :
    gGcListOr ok (gGcSplitOr x) = gGcEval ok x := by
  induction x with
  | tag t => simp [gGcSplitOr, gGcListOr, gGcEval]
  | not t ih => simp [gGcSplitOr, gGcListOr, gGcEval]
  | and l r ihl ihr => simp [gGcSplitOr, gGcListOr, gGcEval]
  | or l r ihl ihr =>
      simp [gGcSplitOr, goconstraint_list_or_append, ihl, ihr, gGcEval]

theorem goconstraint_split_and_eval (ok : List Nat → Bool) (x : GcNode) :
    gGcListAnd ok (gGcSplitAnd x) = gGcEval ok x := by
  induction x with
  | tag t => simp [gGcSplitAnd, gGcListAnd, gGcEval]
  | not t ih => simp [gGcSplitAnd, gGcListAnd, gGcEval]
  | and l r ihl ihr =>
      simp [gGcSplitAnd, goconstraint_list_and_append, ihl, ihr, gGcEval]
  | or l r ihl ihr => simp [gGcSplitAnd, gGcListAnd, gGcEval]

theorem goconstraint_split_or_nonempty (x : GcNode) : gGcSplitOr x ≠ [] := by
  induction x with
  | tag t => simp [gGcSplitOr]
  | not t ih => simp [gGcSplitOr]
  | and l r ihl ihr => simp [gGcSplitOr]
  | or l r ihl ihr =>
      change gGcSplitOr l ++ gGcSplitOr r ≠ []
      cases hl : gGcSplitOr l with
      | nil => exact absurd hl ihl
      | cons n ns => simp

theorem goconstraint_split_and_nonempty (x : GcNode) : gGcSplitAnd x ≠ [] := by
  induction x with
  | tag t => simp [gGcSplitAnd]
  | not t ih => simp [gGcSplitAnd]
  | and l r ihl ihr =>
      change gGcSplitAnd l ++ gGcSplitAnd r ≠ []
      cases hl : gGcSplitAnd l with
      | nil => exact absurd hl ihl
      | cons n ns => simp
  | or l r ihl ihr => simp [gGcSplitAnd]

theorem goconstraint_split_or_no_or (x : GcNode) :
    ∀ n ∈ gGcSplitOr x, ∀ l r, n ≠ .or l r := by
  induction x with
  | tag t =>
      intro n hn l r
      simp [gGcSplitOr] at hn
      subst hn
      simp
  | not t =>
      intro n hn l r
      simp [gGcSplitOr] at hn
      subst hn
      simp
  | and l r ihl ihr =>
      intro n hn l' r'
      simp [gGcSplitOr] at hn
      subst hn
      simp
  | or l r ihl ihr =>
      intro n hn l' r'
      simp [gGcSplitOr] at hn
      rcases hn with h | h
      · exact ihl n h l' r'
      · exact ihr n h l' r'

theorem goconstraint_split_and_no_and (x : GcNode) :
    ∀ n ∈ gGcSplitAnd x, ∀ l r, n ≠ .and l r := by
  induction x with
  | tag t =>
      intro n hn l r
      simp [gGcSplitAnd] at hn
      subst hn
      simp
  | not t =>
      intro n hn l r
      simp [gGcSplitAnd] at hn
      subst hn
      simp
  | and l r ihl ihr =>
      intro n hn l' r'
      simp [gGcSplitAnd] at hn
      rcases hn with h | h
      · exact ihl n h l' r'
      · exact ihr n h l' r'
  | or l r ihl ihr =>
      intro n hn l' r'
      simp [gGcSplitAnd] at hn
      subst hn
      simp

theorem goconstraint_is_literal_contract (x : GcNode) :
    gGcIsLiteral x = true ↔
      (∃ t, x = .tag t) ∨ (∃ t, x = .not (.tag t)) := by
  cases x with
  | tag t => simp [gGcIsLiteral]
  | not inner =>
      cases inner <;> simp [gGcIsLiteral]
  | and l r => simp [gGcIsLiteral]
  | or l r => simp [gGcIsLiteral]

theorem goconstraint_is_literal_examples :
    gGcIsLiteral (.tag (strC "linux")) = true ∧
    gGcIsLiteral (.not (.tag (strC "linux"))) = true ∧
    gGcIsLiteral (.not (.not (.tag (strC "linux")))) = false ∧
    gGcIsLiteral (.and (.tag (strC "a")) (.tag (strC "b"))) = false ∧
    gGcIsLiteral (.or (.tag (strC "a")) (.tag (strC "b"))) = false := by decide

theorem goconstraint_op_prec_contract (op : List Nat) :
    (gGcOpPrec op = 1 ↔ op = [124, 124]) ∧
    (gGcOpPrec op = 2 ↔ op = [38, 38]) ∧
    (gGcOpPrec op = 3 ↔ op ≠ [124, 124] ∧ op ≠ [38, 38]) := by
  unfold gGcOpPrec
  by_cases h1 : op = [124, 124]
  · subst h1; simp
  · by_cases h2 : op = [38, 38]
    · subst h2; simp [h1]
    · simp [h1, h2]

theorem goconstraint_op_prec_examples :
    gGcOpPrec (strC "||") = 1 ∧ gGcOpPrec (strC "&&") = 2 ∧
    gGcOpPrec (strC "!") = 3 ∧ gGcOpPrec [] = 3 := by decide

theorem goconstraint_combine_and (l r : GcNode) :
    gGcCombine [38, 38] l r = .and l r := by
  simp [gGcCombine]

theorem goconstraint_combine_or (l r : GcNode) :
    gGcCombine [124, 124] l r = .or l r := by
  simp [gGcCombine]

theorem goconstraint_combine_default (op : List Nat) (l r : GcNode) (h : op ≠ [38, 38]) :
    gGcCombine op l r = .or l r := by
  unfold gGcCombine
  simp [h]

theorem goconstraint_is_tag_char_contract (c : Nat) :
    gGcIsTagChar c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
        c = 95 ∨ c = 46 := by
  simp [gGcIsTagChar]

theorem goconstraint_is_tag_char_examples :
    gGcIsTagChar 48 = true ∧ gGcIsTagChar 57 = true ∧
    gGcIsTagChar 65 = true ∧ gGcIsTagChar 90 = true ∧
    gGcIsTagChar 97 = true ∧ gGcIsTagChar 122 = true ∧
    gGcIsTagChar 95 = true ∧ gGcIsTagChar 46 = true ∧
    gGcIsTagChar 45 = false ∧ gGcIsTagChar 47 = false ∧
    gGcIsTagChar 32 = false ∧ gGcIsTagChar 91 = false := by decide

theorem goconstraint_is_valid_tag_contract (s : List Nat) :
    gGcIsValidTag s = true ↔ s ≠ [] ∧ ∀ c ∈ s, gGcIsTagChar c = true := by
  unfold gGcIsValidTag
  simp [List.all_eq_true]

theorem goconstraint_is_valid_tag_examples :
    gGcIsValidTag (strC "linux") = true ∧
    gGcIsValidTag (strC "go1.21") = true ∧
    gGcIsValidTag (strC "_") = true ∧
    gGcIsValidTag (strC "a.b") = true ∧
    gGcIsValidTag (strC "") = false ∧
    gGcIsValidTag (strC "-") = false ∧
    gGcIsValidTag (strC "a-b") = false ∧
    gGcIsValidTag (strC "a/b") = false ∧
    gGcIsValidTag (strC "a b") = false := by decide

theorem goconstraint_has_nl_iff (s : List Nat) :
    gGcHasNL s = true ↔ 10 ∈ s := by
  induction s with
  | nil => simp [gGcHasNL]
  | cons c cs ih =>
      simp only [gGcHasNL, Bool.or_eq_true, beq_iff_eq, ih, List.mem_cons]
      constructor
      · rintro (h | h)
        · exact Or.inl h.symm
        · exact Or.inr h
      · rintro (h | h)
        · exact Or.inl h.symm
        · exact Or.inr h

theorem goconstraint_prefix_of_nil (s : List Nat) : gGcPrefixOf [] s = true := by
  cases s <;> rfl

theorem goconstraint_is_go_build_prefix (s : List Nat) (h : gGcIsGoBuild s = true) :
    gGcPrefixOf (strC "//go:build") (gGcStripOneNL s) = true := by
  unfold gGcIsGoBuild gGcIsGoBuildDef at h
  by_cases hn : gGcHasNL (gGcStripOneNL s) = true
  · simp [hn] at h
  · by_cases hl : (gGcStripOneNL s).length < 10
    · simp [hn, hl] at h
    · by_cases hp : gGcPrefixOf (strC "//go:build") (gGcStripOneNL s) = true
      · exact hp
      · simp [hn, hl, hp] at h

theorem goconstraint_prefix_of_spec (p s : List Nat) (h : gGcPrefixOf p s = true) :
    ∃ t, s = p ++ t := by
  induction p generalizing s with
  | nil => exact ⟨s, by simp⟩
  | cons a ps ih =>
      cases s with
      | nil => simp [gGcPrefixOf] at h
      | cons b bs =>
          simp [gGcPrefixOf] at h
          obtain ⟨hbeq, hpre⟩ := h
          have hab : a = b := by simpa using hbeq
          subst hab
          obtain ⟨t, ht⟩ := ih bs hpre
          exact ⟨t, by simp [ht]⟩

theorem goconstraint_is_plus_build_prefix (s : List Nat) (h : gGcIsPlusBuild s = true) :
    gGcPrefixOf [47, 47] (gGcStripOneNL s) = true ∧
    gGcPrefixOf (strC "+build")
      (gGcDropWhileSpaceTab ((gGcStripOneNL s).drop 2)) = true := by
  unfold gGcIsPlusBuild gGcIsPlusBuildDef at h
  by_cases hn : gGcHasNL (gGcStripOneNL s) = true
  · simp [hn] at h
  · by_cases hp2 : gGcPrefixOf [47, 47] (gGcStripOneNL s) = true
    · by_cases hp1 : gGcPrefixOf (strC "+build")
          (gGcDropWhileSpaceTab ((gGcStripOneNL s).drop 2)) = true
      · exact ⟨hp2, hp1⟩
      · simp [hn, hp2, hp1] at h
    · simp [hn, hp2] at h

theorem goconstraint_is_go_build_examples :
    gGcIsGoBuild (strC "//go:build") = true ∧
    gGcIsGoBuild (strC "//go:build linux") = true ∧
    gGcIsGoBuild (strC "//go:build\tlinux") = true ∧
    gGcIsGoBuild (strC "//go:build\r") = true ∧
    gGcIsGoBuild (strC "//go:build\n") = true ∧
    gGcIsGoBuild (strC "//go:build linux\n") = true ∧
    gGcIsGoBuild (strC "//go:build a b") = true ∧
    gGcIsGoBuild (strC "//go:build\nlinux") = false ∧
    gGcIsGoBuild (strC "//go:buildx") = false ∧
    gGcIsGoBuild (strC " //go:build") = false ∧
    gGcIsGoBuild (strC "//go:buil") = false ∧
    gGcIsGoBuild (strC "") = false := by decide

theorem goconstraint_is_plus_build_examples :
    gGcIsPlusBuild (strC "// +build linux") = true ∧
    gGcIsPlusBuild (strC "//+build linux") = true ∧
    gGcIsPlusBuild (strC "//   +build") = true ∧
    gGcIsPlusBuild (strC "// +build linux\n") = true ∧
    gGcIsPlusBuild (strC "// +build\tlinux") = true ∧
    gGcIsPlusBuild (strC "// +build\r") = true ∧
    gGcIsPlusBuild (strC "//\t+build x") = true ∧
    gGcIsPlusBuild (strC "//  +buildx") = false ∧
    gGcIsPlusBuild (strC "//build") = false ∧
    gGcIsPlusBuild (strC "// +build\nlinux") = false ∧
    gGcIsPlusBuild (strC "// -build") = false ∧
    gGcIsPlusBuild (strC " /// +build") = false ∧
    gGcIsPlusBuild (strC "") = false := by decide

def gGcExprString : GcNode → List Nat
  | .tag name => name
  | .not (.and l r) => 33 :: (40 :: (gGcExprString (.and l r) ++ [41]))
  | .not (.or l r) => 33 :: (40 :: (gGcExprString (.or l r) ++ [41]))
  | .not inner => 33 :: gGcExprString inner
  | .and l r =>
      let lt := gGcExprString l
      let lt' := match l with | .or _ _ => 40 :: (lt ++ [41]) | _ => lt
      let rt := gGcExprString r
      let rt' := match r with | .or _ _ => 40 :: (rt ++ [41]) | _ => rt
      lt' ++ ([32, 38, 38, 32] ++ rt')
  | .or l r =>
      let lt := gGcExprString l
      let lt' := match l with | .and _ _ => 40 :: (lt ++ [41]) | _ => lt
      let rt := gGcExprString r
      let rt' := match r with | .and _ _ => 40 :: (rt ++ [41]) | _ => rt
      lt' ++ ([32, 124, 124, 32] ++ rt')

theorem goconstraint_expr_string_tag (name : List Nat) :
    gGcExprString (.tag name) = name := rfl

theorem goconstraint_expr_string_examples :
    gGcExprString (.tag (strC "a")) = strC "a" ∧
    gGcExprString (.not (.tag (strC "a"))) = strC "!a" ∧
    gGcExprString (.not (.and (.tag (strC "a")) (.tag (strC "b")))) = strC "!(a && b)" ∧
    gGcExprString (.not (.or (.tag (strC "a")) (.tag (strC "b")))) = strC "!(a || b)" ∧
    gGcExprString (.and (.or (.tag (strC "a")) (.tag (strC "b"))) (.tag (strC "c"))) =
      strC "(a || b) && c" ∧
    gGcExprString (.and (.tag (strC "c")) (.or (.tag (strC "a")) (.tag (strC "b")))) =
      strC "c && (a || b)" ∧
    gGcExprString (.or (.and (.tag (strC "a")) (.tag (strC "b"))) (.tag (strC "c"))) =
      strC "(a && b) || c" ∧
    gGcExprString (.or (.or (.tag (strC "a")) (.tag (strC "b"))) (.tag (strC "c"))) =
      strC "a || b || c" := by decide

def gGcParseDigitsAux (acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then gGcParseDigitsAux (acc * 10 + (c - 48)) cs
      else none

def gGcParseGo1Tag (name : List Nat) : Int :=
  if name = strC "go1" then 0
  else if name.length ≤ 4 then -1
  else if !gGcPrefixOf (strC "go1.") name then -1
  else
    let digits := name.drop 4
    match digits with
    | [] => -1
    | first :: rest =>
        if first = 48 ∧ rest.length > 0 then -1
        else
          match gGcParseDigitsAux 0 digits with
          | some v => Int.ofNat v
          | none => -1

def gGcMinVersion (sign : Int) : GcNode → Int
  | .tag name => if sign < 0 then -1 else gGcParseGo1Tag name
  | .not inner => gGcMinVersion (-sign) inner
  | .and l r =>
      let a := gGcMinVersion sign l
      let b := gGcMinVersion sign r
      if sign < 0 then (if a < b then a else b) else (if a > b then a else b)
  | .or l r =>
      let a := gGcMinVersion sign l
      let b := gGcMinVersion sign r
      if sign < 0 then (if a > b then a else b) else (if a < b then a else b)

def gGcGoVersionNat (x : GcNode) : Option Nat :=
  let v := gGcMinVersion 1 x
  if v < 0 then none else some (Int.toNat v)

theorem goconstraint_parse_go1_tag_examples :
    gGcParseGo1Tag (strC "go1") = 0 ∧
    gGcParseGo1Tag (strC "go1.0") = 0 ∧
    gGcParseGo1Tag (strC "go1.1") = 1 ∧
    gGcParseGo1Tag (strC "go1.21") = 21 ∧
    gGcParseGo1Tag (strC "go1.999") = 999 ∧
    gGcParseGo1Tag (strC "go1.01") = -1 ∧
    gGcParseGo1Tag (strC "go1.00") = -1 ∧
    gGcParseGo1Tag (strC "go1.") = -1 ∧
    gGcParseGo1Tag (strC "go2") = -1 ∧
    gGcParseGo1Tag (strC "linux") = -1 ∧
    gGcParseGo1Tag (strC "go1.x") = -1 ∧
    gGcParseGo1Tag (strC "go1.2x") = -1 := by decide

theorem goconstraint_min_version_not (sign : Int) (x : GcNode) :
    gGcMinVersion sign (.not x) = gGcMinVersion (-sign) x := rfl

theorem goconstraint_min_version_neg_tag (name : List Nat) :
    gGcMinVersion (-1) (.tag name) = -1 := by
  unfold gGcMinVersion
  simp

theorem goconstraint_min_version_examples :
    gGcMinVersion 1 (.tag (strC "go1.20")) = 20 ∧
    gGcMinVersion 1 (.tag (strC "go1")) = 0 ∧
    gGcMinVersion (-1) (.tag (strC "go1.20")) = -1 ∧
    gGcMinVersion 1 (.not (.tag (strC "go1.20"))) = -1 ∧
    gGcMinVersion 1 (.not (.not (.tag (strC "go1.20")))) = 20 ∧
    gGcMinVersion 1 (.and (.tag (strC "go1.20")) (.tag (strC "go1.18"))) = 20 ∧
    gGcMinVersion 1 (.and (.tag (strC "go1.18")) (.tag (strC "go1.20"))) = 20 ∧
    gGcMinVersion 1 (.or (.tag (strC "go1.20")) (.tag (strC "go1.18"))) = 18 ∧
    gGcMinVersion 1 (.or (.tag (strC "go1.18")) (.tag (strC "go1.20"))) = 18 ∧
    gGcMinVersion (-1) (.and (.tag (strC "go1.20")) (.tag (strC "go1.18"))) = -1 ∧
    gGcMinVersion (-1) (.or (.tag (strC "go1.20")) (.tag (strC "go1.18"))) = -1 := by decide

theorem goconstraint_go_version_examples :
    gGcGoVersionNat (.tag (strC "go1.20")) = some 20 ∧
    gGcGoVersionNat (.tag (strC "go1")) = some 0 ∧
    gGcGoVersionNat (.tag (strC "go1.01")) = none ∧
    gGcGoVersionNat (.tag (strC "linux")) = none ∧
    gGcGoVersionNat (.and (.tag (strC "go1.20")) (.tag (strC "go1.18"))) = some 20 ∧
    gGcGoVersionNat (.or (.tag (strC "go1.20")) (.tag (strC "go1.18"))) = some 18 ∧
    gGcGoVersionNat (.not (.tag (strC "go1.20"))) = none := by decide



end GoConstraintMoreH

end XDesign.Stdlib.CompatGoMoreH
