import XDesign.Core
import XDesign.TM
import XDesign.Feasibility

/-
  XDesign.Turing
  --------------
  Compiler from Turing machines to the X core fragment and a proof that
  every halting Turing-machine run is simulated exactly.

  The generated X program uses eight integer variables:
    0 state, 1 left, 2 right, 3 sym, 4 running, 5 next state,
    6 write symbol, 7 move direction (1 = right, 0 = left).

  The loop reads the current symbol as `right % k`, searches the finite
  transition table with a chain of `if ... then ... else`, updates the
  tape encoding and state, and repeats until no transition matches.
-/
namespace XDesign

def stateVar : Nat := 0
def leftVar : Nat := 1
def rightVar : Nat := 2
def symVar : Nat := 3
def runningVar : Nat := 4
def nstateVar : Nat := 5
def writeVar : Nat := 6
def moveVar : Nat := 7

def coreCtx : List Ty :=
  [.integer, .integer, .integer, .integer, .integer, .integer, .integer, .integer]

def dirCode : Dir → Nat
  | .left => 0
  | .right => 1

@[simp] theorem stateVar_eq : stateVar = 0 := rfl
@[simp] theorem leftVar_eq : leftVar = 1 := rfl
@[simp] theorem rightVar_eq : rightVar = 2 := rfl
@[simp] theorem symVar_eq : symVar = 3 := rfl
@[simp] theorem runningVar_eq : runningVar = 4 := rfl
@[simp] theorem nstateVar_eq : nstateVar = 5 := rfl
@[simp] theorem writeVar_eq : writeVar = 6 := rfl
@[simp] theorem moveVar_eq : moveVar = 7 := rfl
@[simp] theorem dirCode_left : dirCode .left = 0 := rfl
@[simp] theorem dirCode_right : dirCode .right = 1 := rfl

def scratchUpdate (tr : Transition) (st : Store) : Store :=
  ((((st.set nstateVar tr.toState).set writeVar tr.writeSym).set moveVar (dirCode tr.move)).set runningVar 1)

def transitionCond (tr : Transition) : Expr :=
  .band (.eq (.var stateVar) (.lit tr.fromState))
        (.eq (.var symVar) (.lit tr.fromSym))

def assignTransition (tr : Transition) : Stmt :=
  block [
    .assign nstateVar (.lit tr.toState),
    .assign writeVar (.lit tr.writeSym),
    .assign moveVar (.lit (dirCode tr.move)),
    .assign runningVar (.lit 1)
  ]

def compileTransitions : List Transition → Stmt
  | [] => .skip
  | tr :: rest =>
      .ifStmt (transitionCond tr) (assignTransition tr) (compileTransitions rest)

def loopCond : Expr := .ne (.var runningVar) (.lit 0)

def rightExpr (k : Nat) : Expr :=
  .add (.mul (.div (.var rightVar) (.lit k)) (.lit k)) (.var writeVar)

def symExpr (k : Nat) : Expr :=
  .mod (.var rightVar) (.lit k)

def applyTransition (k : Nat) : Stmt :=
  block [
    .assign rightVar (rightExpr k),
    .ifStmt (.eq (.var moveVar) (.lit 1))
      (block [
        .assign leftVar (.add (.mul (.var leftVar) (.lit k)) (.var writeVar)),
        .assign rightVar (.div (.var rightVar) (.lit k))
      ])
      (block [
        .assign rightVar (.add (.mod (.var leftVar) (.lit k)) (.mul (.lit k) (.var rightVar))),
        .assign leftVar (.div (.var leftVar) (.lit k))
      ]),
    .assign stateVar (.var nstateVar)
  ]

def compileLoopBody (tm : TM) : Stmt :=
  block [
    .assign symVar (symExpr tm.k),
    .assign runningVar (.lit 0),
    compileTransitions tm.transitions,
    .ifStmt loopCond (applyTransition tm.k) .skip
  ]

def compileTM (tm : TM) : Program :=
  { ctx := coreCtx
    body := block [.assign runningVar (.lit 1), .whileStmt loopCond (compileLoopBody tm)] }

def initStore (c : Config) : Store :=
  fun i =>
    match i with
    | 0 => c.state
    | 1 => c.left
    | 2 => c.right
    | _ => 0

/-- Derived big-step rules for desugared statement blocks. -/
theorem exec_block_done {s : Stmt} {ss : List Stmt} {st st1 : Store} {out : Outcome}
    (h1 : Exec s st (.done st1)) (h2 : Exec (block ss) st1 out) :
    Exec (block (s :: ss)) st out := by
  simpa only [block] using Exec.seq_done (s2 := block ss) h1 h2

theorem exec_block_return {s : Stmt} {ss : List Stmt} {st st1 : Store} {v : Nat}
    (h1 : Exec s st (.returned st1 v)) :
    Exec (block (s :: ss)) st (.returned st1 v) := by
  simpa only [block] using Exec.seq_return (s2 := block ss) h1

/-- Evaluation of a transition condition matches `findTrans`'s comparison. -/
theorem eval_transitionCond (st : Store) (tr : Transition) (state sym : Nat)
    (hs : st stateVar = state) (hy : st symVar = sym) :
    Expr.eval st (transitionCond tr) =
      if state = tr.fromState ∧ sym = tr.fromSym then 1 else 0 := by
  unfold transitionCond
  simp only [Expr.eval, hs, hy]
  by_cases hp : state = tr.fromState <;> by_cases hq : sym = tr.fromSym <;>
    simp [hp, hq]

/-- Executing `assignTransition tr` sets the four scratch variables. -/
theorem exec_assignTransition (tr : Transition) (st : Store) :
    Exec (assignTransition tr) st (.done (scratchUpdate tr st)) := by
  unfold assignTransition
  apply exec_block_done
  · exact Exec.assign
  · apply exec_block_done
    · exact Exec.assign
    · apply exec_block_done
      · exact Exec.assign
      · apply exec_block_done
        · exact Exec.assign
        · exact Exec.skip

/-- If no transition matches, `compileTransitions` leaves the store unchanged. -/
theorem exec_transitions_none (ts : List Transition) (st : Store) (state sym : Nat)
    (hs : st stateVar = state) (hy : st symVar = sym)
    (h : findTrans ts state sym = none) :
    Exec (compileTransitions ts) st (.done st) := by
  induction ts generalizing st with
  | nil => exact Exec.skip
  | cons t rest ih =>
      by_cases hc : state = t.fromState ∧ sym = t.fromSym
      · have hsome : findTrans (t :: rest) state sym = some t := by simp [findTrans, hc]
        rw [hsome] at h
        cases h
      · have hzero : Expr.eval st (transitionCond t) = 0 := by
          have he := eval_transitionCond st t state sym hs hy
          simpa [hc] using he
        have hrest : findTrans rest state sym = none := by
          simpa [findTrans, hc] using h
        exact Exec.if_false (c := transitionCond t) (s1 := assignTransition t)
          (s2 := compileTransitions rest) hzero (ih st hs hy hrest)

/-- If a transition matches, `compileTransitions` executes it and sets the scratch vars. -/
theorem exec_transitions_some (ts : List Transition) (st : Store) (state sym : Nat) (tr : Transition)
    (hs : st stateVar = state) (hy : st symVar = sym)
    (h : findTrans ts state sym = some tr) :
    Exec (compileTransitions ts) st (.done (scratchUpdate tr st)) := by
  induction ts generalizing st with
  | nil => simp [findTrans] at h
  | cons t rest ih =>
      by_cases hc : state = t.fromState ∧ sym = t.fromSym
      · have hsome : findTrans (t :: rest) state sym = some t := by simp [findTrans, hc]
        rw [hsome] at h
        have ht : t = tr := Option.some.inj h
        subst ht
        have hcond : Expr.eval st (transitionCond t) ≠ 0 := by
          have he := eval_transitionCond st t state sym hs hy
          simp [hc] at he
          rw [he]
          decide
        exact Exec.if_true (c := transitionCond t) (s1 := assignTransition t)
          (s2 := compileTransitions rest) hcond (exec_assignTransition t st)
      · have hzero : Expr.eval st (transitionCond t) = 0 := by
          have he := eval_transitionCond st t state sym hs hy
          simpa [hc] using he
        have hrest : findTrans rest state sym = some tr := by
          simpa [findTrans, hc] using h
        exact Exec.if_false (c := transitionCond t) (s1 := assignTransition t)
          (s2 := compileTransitions rest) hzero (ih st hs hy hrest)

/-- Right-moving tape update. -/
theorem exec_applyTransition_right (k : Nat) (st : Store) (tr : Transition)
    (left right : Nat)
    (hleft : st leftVar = left) (hright : st rightVar = right)
    (hnstate : st nstateVar = tr.toState) (hwrite : st writeVar = tr.writeSym)
    (hmove : st moveVar = 1) :
    ∃ st', Exec (applyTransition k) st (.done st') ∧
      st' stateVar = tr.toState ∧
      st' runningVar = st runningVar ∧
      st' leftVar = left * k + tr.writeSym ∧
      st' rightVar = ((right / k) * k + tr.writeSym) / k := by
  unfold applyTransition
  let eR : Expr := rightExpr k
  let eLeft : Expr := .add (.mul (.var leftVar) (.lit k)) (.var writeVar)
  let s1 := st.set rightVar (Expr.eval st eR)
  let s2 := s1.set leftVar (Expr.eval s1 eLeft)
  let s3 := s2.set rightVar (Expr.eval s2 (.div (.var rightVar) (.lit k)))
  let sf := s3.set stateVar (Expr.eval s3 (.var nstateVar))
  refine ⟨sf, ?_, ?_, ?_, ?_, ?_⟩
  · apply exec_block_done
    · exact Exec.assign
    · apply exec_block_done
      · apply Exec.if_true
        · have h1 : st 7 = 1 := by simpa using hmove
          simp [Expr.eval, Store.set, h1]
        · apply exec_block_done
          · exact Exec.assign
          · apply exec_block_done
            · exact Exec.assign
            · exact Exec.skip
      · apply exec_block_done
        · exact Exec.assign
        · exact Exec.skip
  · simp [sf, s3, s2, s1, Store.set, Expr.eval]
    exact hnstate
  · simp [sf, s3, s2, s1, Store.set]
  · simp [sf, s3, s2, s1, eLeft, eR, rightExpr, Expr.eval, Store.set]
    rw [← hleft, ← hwrite]
    rfl
  · simp [sf, s3, s2, s1, eR, rightExpr, Expr.eval, Store.set]
    rw [← hright, ← hwrite]
    rfl

/-- Left-moving tape update. -/
theorem exec_applyTransition_left (k : Nat) (st : Store) (tr : Transition)
    (left right : Nat)
    (hleft : st leftVar = left) (hright : st rightVar = right)
    (hnstate : st nstateVar = tr.toState) (hwrite : st writeVar = tr.writeSym)
    (hmove : st moveVar = 0) :
    ∃ st', Exec (applyTransition k) st (.done st') ∧
      st' stateVar = tr.toState ∧
      st' runningVar = st runningVar ∧
      st' leftVar = left / k ∧
      st' rightVar = (left % k) + k * ((right / k) * k + tr.writeSym) := by
  unfold applyTransition
  let eR : Expr := rightExpr k
  let eNewRight : Expr :=
    .add (.mod (.var leftVar) (.lit k)) (.mul (.lit k) (.var rightVar))
  let s1 := st.set rightVar (Expr.eval st eR)
  let s2 := s1.set rightVar (Expr.eval s1 eNewRight)
  let s3 := s2.set leftVar (Expr.eval s2 (.div (.var leftVar) (.lit k)))
  let sf := s3.set stateVar (Expr.eval s3 (.var nstateVar))
  refine ⟨sf, ?_, ?_, ?_, ?_, ?_⟩
  · apply exec_block_done
    · exact Exec.assign
    · apply exec_block_done
      · apply Exec.if_false
        · have h0 : st 7 = 0 := by simpa using hmove
          simp [Expr.eval, Store.set, h0]
        · apply exec_block_done
          · exact Exec.assign
          · apply exec_block_done
            · exact Exec.assign
            · exact Exec.skip
      · apply exec_block_done
        · exact Exec.assign
        · exact Exec.skip
  · simp [sf, s3, s2, s1, Store.set, Expr.eval]
    exact hnstate
  · simp [sf, s3, s2, s1, Store.set]
  · simp [sf, s3, s2, s1, eNewRight, eR, rightExpr, Expr.eval, Store.set]
    rw [← hleft]
    rfl
  · simp [sf, s3, s2, s1, eNewRight, eR, rightExpr, Expr.eval, Store.set]
    rw [← hleft, ← hright, ← hwrite]
    rfl

/-- Loop condition helpers. -/
theorem eval_loopCond_ne_zero {st : Store} (h : st runningVar ≠ 0) :
    Expr.eval st loopCond ≠ 0 := by
  have h' : st 4 ≠ 0 := by simpa using h
  simp [loopCond, Expr.eval, h']

theorem eval_loopCond_eq_zero {st : Store} (h : st runningVar = 0) :
    Expr.eval st loopCond = 0 := by
  have h' : st 4 = 0 := by simpa using h
  simp [loopCond, Expr.eval, h']

/-- Executing the loop body when a transition fires updates the configuration. -/
theorem exec_loopBody_some (tm : TM) (c c' : Config) (st : Store)
    (hstep : tm.step c = some c')
    (hstate : st stateVar = c.state) (hleft : st leftVar = c.left)
    (hright : st rightVar = c.right) :
    ∃ st1, Exec (compileLoopBody tm) st (.done st1) ∧
      st1 stateVar = c'.state ∧ st1 leftVar = c'.left ∧
      st1 rightVar = c'.right ∧ st1 runningVar = 1 := by
  unfold TM.step at hstep
  cases hf : findTrans tm.transitions c.state (c.right % tm.k) with
  | none =>
      simp [hf] at hstep
  | some tr =>
      cases hm : tr.move with
      | right =>
          simp [hf, hm] at hstep
          subst hstep
          let sA := st.set symVar (Expr.eval st (symExpr tm.k))
          let sB := sA.set runningVar 0
          have hsA_state : sA stateVar = c.state := by
            simp [sA, symExpr, Expr.eval, Store.set]
            exact hstate
          have hsA_sym : sA symVar = c.right % tm.k := by
            simp [sA, symExpr, Expr.eval]
            exact congrArg (fun x => x % tm.k) hright
          have hsB_state : sB stateVar = c.state := by
            simp [sB, sA, symExpr, Expr.eval, Store.set]
            exact hstate
          have hsB_sym : sB symVar = c.right % tm.k := by
            simp [sB, sA, symExpr, Expr.eval, Store.set]
            exact congrArg (fun x => x % tm.k) hright
          let sT := scratchUpdate tr sB
          have htrans : Exec (compileTransitions tm.transitions) sB (.done sT) :=
            exec_transitions_some tm.transitions sB c.state (c.right % tm.k) tr
              hsB_state hsB_sym hf
          have hT_state : sT stateVar = c.state := by
            simp [sT, scratchUpdate, sB, sA, symExpr, Expr.eval, Store.set]
            exact hstate
          have hT_left : sT leftVar = c.left := by
            simp [sT, scratchUpdate, sB, sA, symExpr, Expr.eval, Store.set]
            exact hleft
          have hT_right : sT rightVar = c.right := by
            simp [sT, scratchUpdate, sB, sA, symExpr, Expr.eval, Store.set]
            exact hright
          have hT_nstate : sT nstateVar = tr.toState := by
            simp [sT, scratchUpdate, Store.set]
          have hT_write : sT writeVar = tr.writeSym := by
            simp [sT, scratchUpdate, Store.set]
          have hT_move : sT moveVar = 1 := by
            simp [sT, scratchUpdate, Store.set, hm]
          have hT_run : sT runningVar = 1 := by
            simp [sT, scratchUpdate]
          have hrun_ne : sT runningVar ≠ 0 := by
            rw [hT_run]
            decide
          have hcond : Expr.eval sT loopCond ≠ 0 := eval_loopCond_ne_zero hrun_ne
          obtain ⟨stF, hApply, hF_state, hF_run, hF_left, hF_right⟩ :=
            exec_applyTransition_right tm.k sT tr c.left c.right
              hT_left hT_right hT_nstate hT_write hT_move
          refine ⟨stF, ?_, ?_, ?_, ?_, ?_⟩
          · apply exec_block_done
            · exact Exec.assign
            · apply exec_block_done
              · exact Exec.assign
              · apply exec_block_done
                · exact htrans
                · apply exec_block_done
                  · exact Exec.if_true hcond hApply
                  · exact Exec.skip
          · exact hF_state
          · exact hF_left
          · exact hF_right
          · rw [hF_run, hT_run]
      | left =>
          simp [hf, hm] at hstep
          subst hstep
          let sA := st.set symVar (Expr.eval st (symExpr tm.k))
          let sB := sA.set runningVar 0
          have hsB_state : sB stateVar = c.state := by
            simp [sB, sA, symExpr, Expr.eval, Store.set]
            exact hstate
          have hsB_sym : sB symVar = c.right % tm.k := by
            simp [sB, sA, symExpr, Expr.eval, Store.set]
            exact congrArg (fun x => x % tm.k) hright
          let sT := scratchUpdate tr sB
          have htrans : Exec (compileTransitions tm.transitions) sB (.done sT) :=
            exec_transitions_some tm.transitions sB c.state (c.right % tm.k) tr
              hsB_state hsB_sym hf
          have hT_left : sT leftVar = c.left := by
            simp [sT, scratchUpdate, sB, sA, symExpr, Expr.eval, Store.set]
            exact hleft
          have hT_right : sT rightVar = c.right := by
            simp [sT, scratchUpdate, sB, sA, symExpr, Expr.eval, Store.set]
            exact hright
          have hT_nstate : sT nstateVar = tr.toState := by
            simp [sT, scratchUpdate, Store.set]
          have hT_write : sT writeVar = tr.writeSym := by
            simp [sT, scratchUpdate, Store.set]
          have hT_move : sT moveVar = 0 := by
            simp [sT, scratchUpdate, Store.set, hm]
          have hT_run : sT runningVar = 1 := by
            simp [sT, scratchUpdate]
          have hrun_ne : sT runningVar ≠ 0 := by
            rw [hT_run]
            decide
          have hcond : Expr.eval sT loopCond ≠ 0 := eval_loopCond_ne_zero hrun_ne
          obtain ⟨stF, hApply, hF_state, hF_run, hF_left, hF_right⟩ :=
            exec_applyTransition_left tm.k sT tr c.left c.right
              hT_left hT_right hT_nstate hT_write hT_move
          refine ⟨stF, ?_, ?_, ?_, ?_, ?_⟩
          · apply exec_block_done
            · exact Exec.assign
            · apply exec_block_done
              · exact Exec.assign
              · apply exec_block_done
                · exact htrans
                · apply exec_block_done
                  · exact Exec.if_true hcond hApply
                  · exact Exec.skip
          · exact hF_state
          · exact hF_left
          · exact hF_right
          · rw [hF_run, hT_run]

/-- Executing the loop body when no transition matches halts the loop. -/
theorem exec_loopBody_none (tm : TM) (c : Config) (st : Store)
    (hstep : tm.step c = none)
    (hstate : st stateVar = c.state) (hleft : st leftVar = c.left)
    (hright : st rightVar = c.right) :
    ∃ st0, Exec (compileLoopBody tm) st (.done st0) ∧
      st0 stateVar = c.state ∧ st0 leftVar = c.left ∧
      st0 rightVar = c.right ∧ st0 runningVar = 0 := by
  unfold TM.step at hstep
  cases hf : findTrans tm.transitions c.state (c.right % tm.k) with
  | some tr =>
      cases hm : tr.move <;> simp [hf, hm] at hstep
  | none =>
      let sA := st.set symVar (Expr.eval st (symExpr tm.k))
      let sB := sA.set runningVar 0
      have hsB_state : sB stateVar = c.state := by
        simp [sB, sA, symExpr, Expr.eval, Store.set]
        exact hstate
      have hsB_sym : sB symVar = c.right % tm.k := by
        simp [sB, sA, symExpr, Expr.eval, Store.set]
        exact congrArg (fun x => x % tm.k) hright
      have htrans : Exec (compileTransitions tm.transitions) sB (.done sB) :=
        exec_transitions_none tm.transitions sB c.state (c.right % tm.k)
          hsB_state hsB_sym hf
      have hB_run : sB runningVar = 0 := by
        simp [sB]
      have hcond0 : Expr.eval sB loopCond = 0 := eval_loopCond_eq_zero hB_run
      refine ⟨sB, ?_, ?_, ?_, ?_, ?_⟩
      · apply exec_block_done
        · exact Exec.assign
        · apply exec_block_done
          · exact Exec.assign
          · apply exec_block_done
            · exact htrans
            · apply exec_block_done
              · exact Exec.if_false hcond0 Exec.skip
              · exact Exec.skip
      · simp [sB, sA, symExpr, Expr.eval, Store.set]
        exact hstate
      · simp [sB, sA, symExpr, Expr.eval, Store.set]
        exact hleft
      · simp [sB, sA, symExpr, Expr.eval, Store.set]
        exact hright
      · simp [sB]

/-- Halting runs of the Turing machine are simulated by the compiled loop. -/
theorem exec_loop_halts (tm : TM) {c cf : Config} (h : TMHalts tm c cf) :
    ∀ st : Store, st stateVar = c.state → st leftVar = c.left →
      st rightVar = c.right → st runningVar ≠ 0 →
      ∃ stf, Exec (.whileStmt loopCond (compileLoopBody tm)) st (.done stf) ∧
        stf stateVar = cf.state ∧ stf leftVar = cf.left ∧ stf rightVar = cf.right := by
  let motive : (a a1 : Config) → TMHalts tm a a1 → Prop :=
    fun a a1 _ =>
      ∀ st : Store, st stateVar = a.state → st leftVar = a.left →
        st rightVar = a.right → st runningVar ≠ 0 →
        ∃ stf, Exec (.whileStmt loopCond (compileLoopBody tm)) st (.done stf) ∧
          stf stateVar = a1.state ∧ stf leftVar = a1.left ∧ stf rightVar = a1.right
  refine TMHalts.rec (motive := motive) ?stop ?step h
  · intro c hnone st hs hl hr hrun
    obtain ⟨st0, hbody, hs0, hl0, hr0, hrun0⟩ :=
      exec_loopBody_none tm c st hnone hs hl hr
    have hcond : Expr.eval st loopCond ≠ 0 := eval_loopCond_ne_zero hrun
    have hcond0 : Expr.eval st0 loopCond = 0 := eval_loopCond_eq_zero hrun0
    exact ⟨st0, Exec.while_true hcond hbody (Exec.while_false hcond0), hs0, hl0, hr0⟩
  · intro c c' cf hstep hrest ih st hs hl hr hrun
    obtain ⟨st1, hbody, hs1, hl1, hr1, hrun1⟩ :=
      exec_loopBody_some tm c c' st hstep hs hl hr
    have hcond : Expr.eval st loopCond ≠ 0 := eval_loopCond_ne_zero hrun
    have hrun1' : st1 runningVar ≠ 0 := by
      rw [hrun1]
      decide
    obtain ⟨stf, hrestExec, hsf_s, hsf_l, hsf_r⟩ :=
      ih st1 hs1 hl1 hr1 hrun1'
    exact ⟨stf, Exec.while_true hcond hbody hrestExec, hsf_s, hsf_l, hsf_r⟩

/-- Checker facts for the compiled pieces. -/
theorem checkStmt_assignTransition (tr : Transition) :
    checkStmt coreCtx (assignTransition tr) = true := by
  simp [checkStmt, assignTransition, block, Expr.typeCheck, lookupCtx, coreCtx]

theorem typeCheck_transitionCond (tr : Transition) :
    Expr.typeCheck coreCtx (transitionCond tr) = some .boolean := by
  simp [transitionCond, Expr.typeCheck, lookupCtx, coreCtx]

theorem checkStmt_compileTransitions (ts : List Transition) :
    checkStmt coreCtx (compileTransitions ts) = true := by
  induction ts with
  | nil => simp [compileTransitions, checkStmt]
  | cons tr rest ih =>
      simp [compileTransitions, checkStmt, checkStmt_assignTransition,
        typeCheck_transitionCond, ih]

theorem checkStmt_applyTransition (k : Nat) :
    checkStmt coreCtx (applyTransition k) = true := by
  simp [checkStmt, applyTransition, block, rightExpr, Expr.typeCheck, lookupCtx, coreCtx]

theorem checkStmt_compileLoopBody (tm : TM) :
    checkStmt coreCtx (compileLoopBody tm) = true := by
  have hct := checkStmt_compileTransitions tm.transitions
  have ha := checkStmt_applyTransition tm.k
  simp [compileLoopBody, block, checkStmt, symExpr, loopCond,
    Expr.typeCheck, lookupCtx, coreCtx]
  exact ⟨hct, ha⟩

theorem checkStmt_compileTM (tm : TM) :
    checkStmt (compileTM tm).ctx (compileTM tm).body = true := by
  have hb := checkStmt_compileLoopBody tm
  simp [compileTM, block, checkStmt, loopCond, Expr.typeCheck, lookupCtx, coreCtx]
  exact hb

theorem compileTM_wellTyped (tm : TM) :
    WellTyped (compileTM tm).ctx (compileTM tm).body :=
  checkStmt_sound (compileTM tm).ctx (compileTM tm).body (checkStmt_compileTM tm)

/-- The compiled program executes from the initial configuration store. -/
theorem compileTM_exec (tm : TM) (c cf : Config) (h : TMHalts tm c cf) :
    ∃ stf, Exec (compileTM tm).body (initStore c) (.done stf) ∧
      stf stateVar = cf.state ∧ stf leftVar = cf.left ∧ stf rightVar = cf.right := by
  let st1 := (initStore c).set runningVar 1
  have hs1 : st1 stateVar = c.state := by
    simp [st1, Store.set, initStore]
  have hl1 : st1 leftVar = c.left := by
    simp [st1, Store.set, initStore]
  have hr1 : st1 rightVar = c.right := by
    simp [st1, Store.set, initStore]
  have hrun : st1 runningVar = 1 := by
    simp [st1]
  have hne : st1 runningVar ≠ 0 := by
    rw [hrun]
    decide
  obtain ⟨stf, hloop, hsf_s, hsf_l, hsf_r⟩ :=
    exec_loop_halts tm h st1 hs1 hl1 hr1 hne
  refine ⟨stf, ?_, hsf_s, hsf_l, hsf_r⟩
  have hblock : Exec (compileTM tm).body (initStore c) (.done stf) := by
    unfold compileTM
    apply exec_block_done
    · exact Exec.assign
    · apply exec_block_done
      · exact hloop
      · exact Exec.skip
  exact hblock

/-- Main theorem: every halting Turing-machine run is exactly simulated by a
    well-typed X core program. -/
theorem turing_complete (tm : TM) (c cf : Config) (h : TMHalts tm c cf) :
    checkStmt (compileTM tm).ctx (compileTM tm).body = true ∧
    WellTyped (compileTM tm).ctx (compileTM tm).body ∧
    ∃ stf, Exec (compileTM tm).body (initStore c) (.done stf) ∧
      stf stateVar = cf.state ∧ stf leftVar = cf.left ∧ stf rightVar = cf.right := by
  obtain ⟨stf, hexec, hs, hl, hr⟩ := compileTM_exec tm c cf h
  exact ⟨checkStmt_compileTM tm, compileTM_wellTyped tm, stf, hexec, hs, hl, hr⟩

end XDesign
