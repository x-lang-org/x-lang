import XDesign.Core

/-
  XDesign.Feasibility
  -------------------
  Feasibility properties of the X core fragment:

    * decidable, sound and complete type checking (`checkStmt_sound/complete`),
    * expression evaluation respects types (`eval_has_type`),
    * big-step execution preserves well-typedness (`exec_preserves_types`),
    * big-step execution is deterministic (`exec_deterministic`).
-/
namespace XDesign

theorem lookupCtx_eq_of_some {ctx : List Ty} {i : Nat} {t1 t2 : Ty}
    (h1 : lookupCtx ctx i = some t1) (h2 : lookupCtx ctx i = some t2) : t1 = t2 := by
  rw [h1] at h2
  exact Option.some.inj h2

theorem storeOk_set {ctx : List Ty} {st : Store} {i v : Nat} {t : Ty}
    (hst : StoreOk ctx st) (hi : lookupCtx ctx i = some t) (hv : ValHasType t v) :
    StoreOk ctx (st.set i v) := by
  intro j tj hj
  by_cases hji : j = i
  · subst hji
    have hteq : t = tj := lookupCtx_eq_of_some hi hj
    subst hteq
    simpa [Store.set_same] using hv
  · rw [Store.set_other hji]
    exact hst j tj hj

theorem eval_has_type (ctx : List Ty) (st : Store) {e : Expr} {t : Ty}
    (h : HasType ctx e t) (hst : StoreOk ctx st) : ValHasType t (Expr.eval st e) := by
  induction e generalizing t with
  | lit n =>
      cases h
      simp [ValHasType]
  | bool b =>
      cases h
      cases b <;> simp [Expr.eval, ValHasType]
  | var i =>
      cases h with
      | var hlook => exact hst i _ hlook
  | add a b iha ihb =>
      cases h
      simp [ValHasType]
  | sub a b iha ihb =>
      cases h
      simp [ValHasType]
  | mul a b iha ihb =>
      cases h
      simp [ValHasType]
  | div a b iha ihb =>
      cases h
      simp [ValHasType]
  | mod a b iha ihb =>
      cases h
      simp [ValHasType]
  | eq a b iha ihb =>
      cases h with
      | eq ha hb =>
          by_cases hEq : Expr.eval st a = Expr.eval st b <;>
            simp [Expr.eval, hEq, ValHasType]
  | ne a b iha ihb =>
      cases h with
      | ne ha hb =>
          by_cases hNe : Expr.eval st a ≠ Expr.eval st b <;>
            simp [Expr.eval, hNe, ValHasType]
  | lt a b iha ihb =>
      cases h with
      | lt ha hb =>
          by_cases hLt : Expr.eval st a < Expr.eval st b <;>
            simp [Expr.eval, hLt, ValHasType]
  | le a b iha ihb =>
      cases h with
      | le ha hb =>
          by_cases hLe : Expr.eval st a ≤ Expr.eval st b <;>
            simp [Expr.eval, hLe, ValHasType]
  | band a b iha ihb =>
      cases h with
      | band ha hb =>
          by_cases hB : Expr.eval st a ≠ 0 ∧ Expr.eval st b ≠ 0 <;>
            simp [Expr.eval, hB, ValHasType]
  | bor a b iha ihb =>
      cases h with
      | bor ha hb =>
          by_cases hB : Expr.eval st a ≠ 0 ∨ Expr.eval st b ≠ 0 <;>
            simp [Expr.eval, hB, ValHasType]
  | bnot a iha =>
      cases h with
      | bnot ha =>
          by_cases hB : Expr.eval st a = 0 <;>
            simp [Expr.eval, hB, ValHasType]
  | ite c a b ihc iha ihb =>
      cases h with
      | ite hc ha hb =>
          have hcv := ihc hc
          dsimp [ValHasType] at hcv
          rcases hcv with h0 | h1
          · simp [Expr.eval, h0]
            exact ihb hb
          · simp [Expr.eval, h1]
            exact iha ha

/-- Type checker soundness for expressions. -/
theorem typeCheck_sound (ctx : List Ty) : ∀ (e : Expr) (t : Ty),
    Expr.typeCheck ctx e = some t → HasType ctx e t := by
  intro e
  induction e with
  | lit n =>
      intro t h
      simp [Expr.typeCheck] at h
      subst h
      exact HasType.lit n
  | bool b =>
      intro t h
      simp [Expr.typeCheck] at h
      subst h
      exact HasType.bool b
  | var i =>
      intro t h
      simp [Expr.typeCheck] at h
      exact HasType.var h
  | add a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .integer := hcond.1
        have hb : Expr.typeCheck ctx b = some .integer := hcond.2
        injection h with ht
        cases ht
        exact HasType.add (iha _ ha) (ihb _ hb)
      · simp at h
  | sub a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .integer := hcond.1
        have hb : Expr.typeCheck ctx b = some .integer := hcond.2
        injection h with ht
        cases ht
        exact HasType.sub (iha _ ha) (ihb _ hb)
      · simp at h
  | mul a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .integer := hcond.1
        have hb : Expr.typeCheck ctx b = some .integer := hcond.2
        injection h with ht
        cases ht
        exact HasType.mul (iha _ ha) (ihb _ hb)
      · simp at h
  | div a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .integer := hcond.1
        have hb : Expr.typeCheck ctx b = some .integer := hcond.2
        injection h with ht
        cases ht
        exact HasType.div (iha _ ha) (ihb _ hb)
      · simp at h
  | mod a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .integer := hcond.1
        have hb : Expr.typeCheck ctx b = some .integer := hcond.2
        injection h with ht
        cases ht
        exact HasType.mod (iha _ ha) (ihb _ hb)
      · simp at h
  | eq a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        cases ha : Expr.typeCheck ctx a with
        | none => simp [ha] at hcond
        | some ta =>
            have hb : Expr.typeCheck ctx b = some ta := by
              simpa [ha] using hcond.2.symm
            injection h with ht
            cases ht
            exact HasType.eq (iha _ ha) (ihb _ hb)
      · simp at h
  | ne a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        cases ha : Expr.typeCheck ctx a with
        | none => simp [ha] at hcond
        | some ta =>
            have hb : Expr.typeCheck ctx b = some ta := by
              simpa [ha] using hcond.2.symm
            injection h with ht
            cases ht
            exact HasType.ne (iha _ ha) (ihb _ hb)
      · simp at h
  | lt a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .integer := hcond.1
        have hb : Expr.typeCheck ctx b = some .integer := hcond.2
        injection h with ht
        cases ht
        exact HasType.lt (iha _ ha) (ihb _ hb)
      · simp at h
  | le a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .integer := hcond.1
        have hb : Expr.typeCheck ctx b = some .integer := hcond.2
        injection h with ht
        cases ht
        exact HasType.le (iha _ ha) (ihb _ hb)
      · simp at h
  | band a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .boolean := hcond.1
        have hb : Expr.typeCheck ctx b = some .boolean := hcond.2
        injection h with ht
        cases ht
        exact HasType.band (iha _ ha) (ihb _ hb)
      · simp at h
  | bor a b iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .boolean := hcond.1
        have hb : Expr.typeCheck ctx b = some .boolean := hcond.2
        injection h with ht
        cases ht
        exact HasType.bor (iha _ ha) (ihb _ hb)
      · simp at h
  | bnot a iha =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have ha : Expr.typeCheck ctx a = some .boolean := hcond
        injection h with ht
        cases ht
        exact HasType.bnot (iha _ ha)
      · simp at h
  | ite c a b ihc iha ihb =>
      intro t h
      simp only [Expr.typeCheck] at h
      split at h
      · rename_i hcond
        have hc : Expr.typeCheck ctx c = some .boolean := hcond.1
        cases ha : Expr.typeCheck ctx a with
        | none => simp [ha] at hcond
        | some ta =>
            have hb : Expr.typeCheck ctx b = some ta := by
              simpa [ha] using hcond.2.2.symm
            have h' := h
            rw [ha] at h'
            cases h'
            exact HasType.ite (ihc _ hc) (iha _ ha) (ihb _ hb)
      · simp at h

/-- Type checker completeness for expressions. -/
theorem typeCheck_complete (ctx : List Ty) {e : Expr} {t : Ty}
    (h : HasType ctx e t) : Expr.typeCheck ctx e = some t := by
  induction h with
  | lit n => simp [Expr.typeCheck]
  | bool b => simp [Expr.typeCheck]
  | var hlook => simp [Expr.typeCheck, hlook]
  | add _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | sub _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | mul _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | div _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | mod _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | eq _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | ne _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | lt _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | le _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | band _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | bor _ _ iha ihb => simp [Expr.typeCheck, iha, ihb]
  | bnot _ iha => simp [Expr.typeCheck, iha]
  | ite _ _ _ ihc iha ihb => simp [Expr.typeCheck, ihc, iha, ihb]

/-- Statement type checker soundness. -/
theorem checkStmt_sound (ctx : List Ty) : ∀ (s : Stmt),
    checkStmt ctx s = true → WellTyped ctx s := by
  intro s
  induction s with
  | skip => intro _; exact WellTyped.skip
  | assign i e =>
      intro h
      simp only [checkStmt] at h
      cases hi : lookupCtx ctx i with
      | none => simp [hi] at h
      | some ti =>
          cases he : Expr.typeCheck ctx e with
          | none => simp [hi, he] at h
          | some te =>
              have hte : ti = te := by simpa [hi, he] using h
              cases hte
              exact WellTyped.assign hi (typeCheck_sound ctx e _ he)
  | seq s1 s2 ih1 ih2 =>
      intro h
      simp only [checkStmt, Bool.and_eq_true] at h
      exact WellTyped.seq (ih1 h.1) (ih2 h.2)
  | ifStmt c s1 s2 ih1 ih2 =>
      intro h
      simp only [checkStmt, Bool.and_eq_true] at h
      obtain ⟨⟨hc, hs1⟩, hs2⟩ := h
      have hc' : Expr.typeCheck ctx c = some .boolean := of_decide_eq_true hc
      exact WellTyped.ifStmt (typeCheck_sound ctx c .boolean hc') (ih1 hs1) (ih2 hs2)
  | whileStmt c body ih =>
      intro h
      simp only [checkStmt, Bool.and_eq_true] at h
      have hc' : Expr.typeCheck ctx c = some .boolean := of_decide_eq_true h.1
      exact WellTyped.whileStmt (typeCheck_sound ctx c .boolean hc') (ih h.2)
  | returnStmt e =>
      intro h
      simp only [checkStmt, Option.isSome_iff_exists] at h
      obtain ⟨t, ht⟩ := h
      exact WellTyped.returnStmt (typeCheck_sound ctx e t ht)

/-- Statement type checker completeness. -/
theorem checkStmt_complete (ctx : List Ty) {s : Stmt}
    (h : WellTyped ctx s) : checkStmt ctx s = true := by
  induction h with
  | skip => simp [checkStmt]
  | assign hlook hty =>
      simp [checkStmt, typeCheck_complete ctx hty, hlook]
  | seq h1 h2 ih1 ih2 =>
      simp [checkStmt, ih1, ih2]
  | ifStmt hc hs1 hs2 ih1 ih2 =>
      simp [checkStmt, typeCheck_complete ctx hc, ih1, ih2]
  | whileStmt hc hbody ih =>
      simp [checkStmt, typeCheck_complete ctx hc, ih]
  | returnStmt hty =>
      simp [checkStmt, typeCheck_complete ctx hty]

/-- Well-typedness of an outcome. -/
def OutcomeOk (ctx : List Ty) : Outcome → Prop
  | .done st => StoreOk ctx st
  | .returned st v => StoreOk ctx st ∧ ∃ t, ValHasType t v

/-- Big-step execution preserves well-typedness (type preservation). -/
theorem exec_preserves_types (ctx : List Ty) :
    ∀ {s : Stmt} {st : Store} {out : Outcome},
      Exec s st out → WellTyped ctx s → StoreOk ctx st → OutcomeOk ctx out := by
  intro s st out he
  induction he with
  | skip =>
      intro _ hst; exact hst
  | assign =>
      intro ht hst
      cases ht with
      | assign hi hty =>
          exact storeOk_set hst hi (eval_has_type ctx _ hty hst)
  | seq_done h1 h2 ih1 ih2 =>
      intro ht hst
      cases ht with
      | seq hws1 hws2 =>
          exact ih2 hws2 (ih1 hws1 hst)
  | seq_return h1 ih1 =>
      intro ht hst
      cases ht with
      | seq hws1 hws2 =>
          exact ih1 hws1 hst
  | if_true hc h1 ih1 =>
      intro ht hst
      cases ht with
      | ifStmt hct hws1 hws2 => exact ih1 hws1 hst
  | if_false hc h1 ih1 =>
      intro ht hst
      cases ht with
      | ifStmt hct hws1 hws2 => exact ih1 hws2 hst
  | while_false hc =>
      intro _ hst; exact hst
  | while_true hc hbody hrest ihbody ihrest =>
      intro ht hst
      cases ht with
      | whileStmt hct hwbody =>
          exact ihrest (WellTyped.whileStmt hct hwbody) (ihbody hwbody hst)
  | while_return hc hbody ihbody =>
      intro ht hst
      cases ht with
      | whileStmt hct hwbody => exact ihbody hwbody hst
  | returnStmt =>
      intro ht hst
      cases ht with
      | returnStmt hty =>
          exact ⟨hst, _, eval_has_type ctx _ hty hst⟩

/-- Big-step execution is deterministic. -/
theorem exec_deterministic {s : Stmt} {st : Store} {out1 out2 : Outcome}
    (h1 : Exec s st out1) (h2 : Exec s st out2) : out1 = out2 := by
  induction h1 generalizing out2 with
  | skip => cases h2; rfl
  | assign => cases h2; rfl
  | seq_done h1 h2 ih1 ih2 =>
      cases h2 with
      | seq_done h1' h2' =>
          have heq := ih1 h1'
          injection heq with hst
          subst hst
          exact ih2 h2'
      | seq_return hr =>
          have heq := ih1 hr
          cases heq
  | seq_return h1 ih1 =>
      cases h2 with
      | seq_done h1' _ =>
          have heq := ih1 h1'
          cases heq
      | seq_return h1' =>
          exact ih1 h1'
  | if_true hc h1 ih1 =>
      cases h2 with
      | if_true _ h1' => exact ih1 h1'
      | if_false h0 _ => exact (hc h0).elim
  | if_false hc h1 ih1 =>
      cases h2 with
      | if_true hc' _ => exact (hc' hc).elim
      | if_false _ h1' => exact ih1 h1'
  | while_false hc =>
      cases h2 with
      | while_false _ => rfl
      | while_true hc' _ _ => exact (hc' hc).elim
      | while_return hc' _ => exact (hc' hc).elim
  | while_true hc hbody hrest ihbody ihrest =>
      cases h2 with
      | while_false h0 => exact (hc h0).elim
      | while_true _ hbody' hrest' =>
          have hb := ihbody hbody'
          injection hb with hst
          subst hst
          exact ihrest hrest'
      | while_return _ hbody' =>
          have hb := ihbody hbody'
          cases hb
  | while_return hc hbody ihbody =>
      cases h2 with
      | while_false h0 => exact (hc h0).elim
      | while_true _ hbody' _ =>
          have hb := ihbody hbody'
          cases hb
      | while_return _ hbody' => exact ihbody hbody'
  | returnStmt => cases h2; rfl

end XDesign
