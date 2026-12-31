/-
  XDesign.XIRInterpAndLowering
  ----------------------------
  XIR operational semantics, interpreter alignment, Debug/Release
  observational equivalence, AOT (XIR -> LLVM and XIR -> x86-64) and JIT
  semantic consistency, and an abstract Stage0 -> Stage1 -> Stage2 bootstrap
  fixed-point theorem.

  The XIR fragment reuses the core FTLC CFG representation and its six-pass
  optimizer.  Only Lean core Init is used.  No sorry, admit, custom axiom or
  native_decide.
-/

import XDesign.FTLCPipelineSoundness

namespace XDesign.XIRI

open XDesign.FTLC

abbrev XirObs := List Int × Int

def xirRunFuel (fuel : Nat) (p : Program) (env : Env) (tr : List Int)
    (b : Block) : Option XirObs :=
  runFuel fuel p env tr b

def xirRun (p : Program) (fuel : Nat) (env : Env) : Option XirObs :=
  run p fuel env

/-! ## Inductive operational semantics of XIR -/

inductive XirExec (p : Program) :
    Nat → Block → Env → List Int → Option XirObs → Prop
  | result {fuel b env tr env' tr' v} :
      execInstrs env tr b.instrs = (env', tr') →
      b.term.outcome (nextLabelAfter p.blocks b.label) env' = .ret v →
      XirExec p fuel b env tr (some (tr', v))
  | stop {fuel b env tr env' tr'} :
      execInstrs env tr b.instrs = (env', tr') →
      b.term.outcome (nextLabelAfter p.blocks b.label) env' = .stop →
      XirExec p fuel b env tr none
  | noFuel {b env tr env' tr' l} :
      execInstrs env tr b.instrs = (env', tr') →
      b.term.outcome (nextLabelAfter p.blocks b.label) env' = .goto l →
      XirExec p 0 b env tr none
  | missingBlock {n b env tr env' tr' l} :
      execInstrs env tr b.instrs = (env', tr') →
      b.term.outcome (nextLabelAfter p.blocks b.label) env' = .goto l →
      findBlock? p.blocks l = none →
      XirExec p (n + 1) b env tr none
  | goto {n b env tr env' tr' l nb obs} :
      execInstrs env tr b.instrs = (env', tr') →
      b.term.outcome (nextLabelAfter p.blocks b.label) env' = .goto l →
      findBlock? p.blocks l = some nb →
      XirExec p n nb env' tr' obs →
      XirExec p (n + 1) b env tr obs

theorem xirExec_iff_runFuel (p : Program) :
    ∀ (fuel : Nat) (b : Block) (env : Env) (tr : List Int)
      (r : Option XirObs),
      XirExec p fuel b env tr r ↔ runFuel fuel p env tr b = r := by
  intro fuel
  induction fuel with
  | zero =>
      intro b env tr r
      constructor
      · intro h
        cases h with
        | result hexec hout => simp [runFuel, runStep, hexec, hout]
        | stop hexec hout => simp [runFuel, runStep, hexec, hout]
        | noFuel hexec hout => simp [runFuel, runStep, hexec, hout]
      · intro h
        -- runFuel with zero fuel
        unfold runFuel at h
        generalize hexec : execInstrs env tr b.instrs = e at h
        rcases e with ⟨env', tr'⟩
        dsimp only at h
        have hexec' : execInstrs env tr b.instrs = (env', tr') := hexec
        cases ho : b.term.outcome (nextLabelAfter p.blocks b.label) env' with
        | ret v =>
            rw [ho] at h
            simp only [runStep, Option.some.injEq] at h
            subst h
            exact XirExec.result hexec' ho
        | stop =>
            rw [ho] at h
            simp only [runStep] at h
            rw [← h]
            exact XirExec.stop hexec' ho
        | goto l =>
            rw [ho] at h
            simp only [runStep] at h
            rw [← h]
            exact XirExec.noFuel hexec' ho
  | succ n ih =>
      intro b env tr r
      constructor
      · intro h
        cases h with
        | result hexec hout => simp [runFuel, runStep, hexec, hout]
        | stop hexec hout => simp [runFuel, runStep, hexec, hout]
        | missingBlock hexec hout hf => simp [runFuel, runStep, hexec, hout, hf]
        | goto hexec hout hfind hrec =>
            have hrec' := (ih _ _ _ _).mp hrec
            simp [runFuel, runStep, hexec, hout, hfind, hrec']
      · intro h
        unfold runFuel at h
        generalize hexec : execInstrs env tr b.instrs = e at h
        rcases e with ⟨env', tr'⟩
        dsimp only at h
        have hexec' : execInstrs env tr b.instrs = (env', tr') := hexec
        cases ho : b.term.outcome (nextLabelAfter p.blocks b.label) env' with
        | ret v =>
            rw [ho] at h
            simp only [runStep, Option.some.injEq] at h
            subst h
            exact XirExec.result hexec' ho
        | stop =>
            rw [ho] at h
            simp only [runStep] at h
            rw [← h]
            exact XirExec.stop hexec' ho
        | goto l =>
            rw [ho] at h
            simp only [runStep] at h
            cases hf : findBlock? p.blocks l with
            | none =>
                simp [hf] at h
                rw [← h]
                exact XirExec.missingBlock hexec' ho hf
            | some nb =>
                simp only [hf, Option.some.injEq] at h
                subst h
                exact XirExec.goto hexec' ho hf ((ih _ _ _ _).mpr rfl)

inductive XirProgramExec (p : Program) :
    Nat → Env → Option XirObs → Prop
  | noEntry {fuel env} :
      findBlock? p.blocks p.entry = none →
      XirProgramExec p fuel env none
  | block {fuel env b r} :
      findBlock? p.blocks p.entry = some b →
      XirExec p fuel b env [] r →
      XirProgramExec p fuel env r

theorem xirExec_run_iff (p : Program) (fuel : Nat) (env : Env)
    (r : Option XirObs) :
    XirProgramExec p fuel env r ↔ xirRun p fuel env = r := by
  unfold xirRun run
  constructor
  · intro h
    cases h with
    | noEntry hb => simp [hb]
    | block hb hexec =>
        simp only [hb]
        exact (xirExec_iff_runFuel p fuel _ env [] r).mp hexec
  · intro h
    cases hb : findBlock? p.blocks p.entry with
    | none =>
        rw [hb] at h
        have hr : r = none := h.symm
        subst hr
        exact XirProgramExec.noEntry hb
    | some b =>
        rw [hb] at h
        have hexec : XirExec p fuel b env [] r :=
          (xirExec_iff_runFuel p fuel b env [] r).mpr h
        exact XirProgramExec.block hb hexec

/-! ## Pure interpreter alignment and determinism -/

theorem xirRun_interpreter_alignment (p : Program) (fuel : Nat) (env : Env)
    (r : Option XirObs) :
    xirRun p fuel env = r ↔ XirProgramExec p fuel env r :=
  (xirExec_run_iff p fuel env r).symm

theorem xirRun_deterministic (p : Program) (fuel : Nat) (env : Env)
    {r1 r2 : Option XirObs} (h1 : xirRun p fuel env = r1)
    (h2 : xirRun p fuel env = r2) : r1 = r2 := by
  rw [← h1, ← h2]

/-! ## Debug vs Release observational equivalence -/

def debugXir (p : Program) : Program := p

noncomputable def releaseXir (p : Program) : Program := optPipeline p

theorem debug_release_equiv (p : Program) (hwf : WellFormed p)
    (fuel : Nat) (env : Env) :
    xirRun (releaseXir p) fuel env = xirRun (debugXir p) fuel env := by
  unfold xirRun releaseXir debugXir
  exact optPipeline_sound p hwf fuel env

theorem debug_release_observational_equiv (p : Program) (hwf : WellFormed p)
    (fuel : Nat) (env : Env) (r : Option XirObs) :
    xirRun (releaseXir p) fuel env = r ↔ xirRun (debugXir p) fuel env = r := by
  rw [debug_release_equiv p hwf fuel env]


/-! ## Generic target IR for AOT/JIT lowerings -/

inductive TExpr (Op : Type) where
  | const : Int → TExpr Op
  | var : Nat → TExpr Op
  | bin : Op → TExpr Op → TExpr Op → TExpr Op
  | un : Op → TExpr Op → TExpr Op

def TExpr.eval {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) (env : Env) : TExpr Op → Int
  | .const n => n
  | .var x => lookup env x
  | .bin op a b => binEval op
      (TExpr.eval binEval unEval env a) (TExpr.eval binEval unEval env b)
  | .un op a => unEval op (TExpr.eval binEval unEval env a)

inductive TInstr (Op : Type) where
  | nop : TInstr Op
  | assign : Nat → TExpr Op → TInstr Op
  | emit : TExpr Op → TInstr Op

inductive TTerm (Op : Type) where
  | jump : Nat → TTerm Op
  | branch : TExpr Op → Nat → Nat → TTerm Op
  | ret : TExpr Op → TTerm Op
  | fallthrough : TTerm Op
  | halt : TTerm Op

structure TBlock (Op : Type) where
  label : Nat
  instrs : List (TInstr Op)
  term : TTerm Op

structure TProgram (Op : Type) where
  blocks : List (TBlock Op)
  entry : Nat

def tFindBlock? {Op : Type} : List (TBlock Op) → Nat → Option (TBlock Op)
  | [], _ => none
  | b :: bs, l => if b.label = l then some b else tFindBlock? bs l

def tNextAfter? {Op : Type} : List (TBlock Op) → Nat → Option (TBlock Op)
  | [], _ => none
  | [_], _ => none
  | b :: c :: rest, l =>
      if b.label = l then some c else tNextAfter? (c :: rest) l

def tNextLabelAfter {Op : Type} (blocks : List (TBlock Op)) (l : Nat) : Option Nat :=
  (tNextAfter? blocks l).map (fun b => b.label)

def tExecInstrs {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) : Env → List Int → List (TInstr Op) → Env × List Int
  | env, tr, [] => (env, tr)
  | env, tr, .nop :: rest => tExecInstrs binEval unEval env tr rest
  | env, tr, .assign dst rhs :: rest =>
      tExecInstrs binEval unEval
        (set env dst (TExpr.eval binEval unEval env rhs)) tr rest
  | env, tr, .emit e :: rest =>
      tExecInstrs binEval unEval env (tr ++ [TExpr.eval binEval unEval env e]) rest

def tTermOutcome {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) (next : Option Nat) (env : Env) :
    TTerm Op → TermOutcome
  | .jump l => .goto l
  | .branch c t f =>
      .goto (if TExpr.eval binEval unEval env c ≠ 0 then t else f)
  | .ret e => .ret (TExpr.eval binEval unEval env e)
  | .fallthrough =>
      match next with
      | some l => .goto l
      | none => .stop
  | .halt => .stop

mutual
  def tRunStep {Op : Type} (binEval : Op → Int → Int → Int)
      (unEval : Op → Int → Int) (fuel : Nat) (p : TProgram Op)
      (env : Env) (tr : List Int) (o : TermOutcome) : Option XirObs :=
    match o with
    | .ret v => some (tr, v)
    | .stop => none
    | .goto l =>
        match fuel with
        | 0 => none
        | n + 1 =>
            match tFindBlock? p.blocks l with
            | some nb => tRunFuel binEval unEval n p env tr nb
            | none => none

  def tRunFuel {Op : Type} (binEval : Op → Int → Int → Int)
      (unEval : Op → Int → Int) (fuel : Nat) (p : TProgram Op)
      (env : Env) (tr : List Int) (b : TBlock Op) : Option XirObs :=
    tRunStep binEval unEval fuel p
      (tExecInstrs binEval unEval env tr b.instrs).1
      (tExecInstrs binEval unEval env tr b.instrs).2
      (tTermOutcome binEval unEval
        (tNextLabelAfter p.blocks b.label)
        (tExecInstrs binEval unEval env tr b.instrs).1 b.term)
end

def tRun {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) (p : TProgram Op)
    (fuel : Nat) (env : Env) : Option XirObs :=
  match tFindBlock? p.blocks p.entry with
  | some b => tRunFuel binEval unEval fuel p env [] b
  | none => none

def lowerTInstr {Op : Type} (lowerE : Expr → TExpr Op) : Instr → TInstr Op
  | .nop => .nop
  | .assign d e => .assign d (lowerE e)
  | .emit e => .emit (lowerE e)

def lowerTTerm {Op : Type} (lowerE : Expr → TExpr Op) : Term → TTerm Op
  | .jump l => .jump l
  | .branch c t f => .branch (lowerE c) t f
  | .ret e => .ret (lowerE e)
  | .fallthrough => .fallthrough
  | .halt => .halt

def lowerTBlock {Op : Type} (lowerE : Expr → TExpr Op) (b : Block) : TBlock Op :=
  { label := b.label, instrs := b.instrs.map (lowerTInstr lowerE),
    term := lowerTTerm lowerE b.term }

def lowerTProgram {Op : Type} (lowerE : Expr → TExpr Op) (p : Program) : TProgram Op :=
  { blocks := p.blocks.map (lowerTBlock lowerE), entry := p.entry }

theorem tFindBlock?_lower {Op : Type} (lowerE : Expr → TExpr Op)
    (bs : List Block) (l : Nat) :
    tFindBlock? (bs.map (lowerTBlock lowerE)) l =
      Option.map (lowerTBlock lowerE) (findBlock? bs l) := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      simp only [List.map, findBlock?, tFindBlock?]
      by_cases h : b.label = l
      · simp [lowerTBlock, h]
      · simp [lowerTBlock, h, ih]

theorem tNextAfter?_cons_of_ne {Op : Type} {b : TBlock Op}
    {rest : List (TBlock Op)} {l : Nat} (h : b.label ≠ l) :
    tNextAfter? (b :: rest) l = tNextAfter? rest l := by
  cases rest with
  | nil => simp [tNextAfter?]
  | cons c tail => simp [tNextAfter?, h]

theorem tNextAfter?_lower {Op : Type} (lowerE : Expr → TExpr Op)
    (bs : List Block) (l : Nat) :
    tNextLabelAfter (bs.map (lowerTBlock lowerE)) l = nextLabelAfter bs l := by
  induction bs with
  | nil => rfl
  | cons b rest ih =>
      cases rest with
      | nil => simp [tNextLabelAfter, tNextAfter?, nextLabelAfter, nextAfter?]
      | cons c tail =>
          by_cases h : b.label = l
          · simp [tNextLabelAfter, tNextAfter?, nextLabelAfter, nextAfter?, lowerTBlock, h]
          · have h' : (lowerTBlock lowerE b).label ≠ l := by
              simpa [lowerTBlock] using h
            calc
              tNextLabelAfter ((b :: c :: tail).map (lowerTBlock lowerE)) l
                  = tNextLabelAfter ((c :: tail).map (lowerTBlock lowerE)) l := by
                    simp only [List.map, tNextLabelAfter]
                    rw [tNextAfter?_cons_of_ne h']
              _ = nextLabelAfter (c :: tail) l := by
                    -- ih is instantiated at l automatically
                    exact ih
              _ = nextLabelAfter (b :: c :: tail) l := by
                    simp [nextLabelAfter, nextAfter?, h]

theorem tExecInstrs_lower {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) (lowerE : Expr → TExpr Op)
    (hEval : ∀ env e,
      TExpr.eval binEval unEval env (lowerE e) = FTLC.eval env e)
    (xs : List Instr) (env : Env) (tr : List Int) :
    tExecInstrs binEval unEval env tr (xs.map (lowerTInstr lowerE)) =
      execInstrs env tr xs := by
  induction xs generalizing env tr with
  | nil => rfl
  | cons i rest ih =>
      cases i with
      | nop => simp [lowerTInstr, tExecInstrs, execInstrs, ih]
      | assign d e =>
          simp [lowerTInstr, tExecInstrs, execInstrs, hEval, ih]
      | emit e =>
          simp [lowerTInstr, tExecInstrs, execInstrs, hEval, ih]

theorem tTermOutcome_lower {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) (lowerE : Expr → TExpr Op)
    (hEval : ∀ env e,
      TExpr.eval binEval unEval env (lowerE e) = FTLC.eval env e)
    (next : Option Nat) (env : Env) (t : Term) :
    tTermOutcome binEval unEval next env (lowerTTerm lowerE t) =
      t.outcome next env := by
  cases t with
  | jump l => rfl
  | branch c a b =>
      simp [lowerTTerm, tTermOutcome, Term.outcome, hEval]
  | ret e => simp [lowerTTerm, tTermOutcome, Term.outcome, hEval]
  | fallthrough => rfl
  | halt => rfl

theorem tRunFuel_lower {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) (lowerE : Expr → TExpr Op)
    (hEval : ∀ env e,
      TExpr.eval binEval unEval env (lowerE e) = FTLC.eval env e) :
    ∀ (fuel : Nat) (p : Program) (env : Env) (tr : List Int) (b : Block),
      tRunFuel binEval unEval fuel (lowerTProgram lowerE p) env tr
          (lowerTBlock lowerE b) =
        runFuel fuel p env tr b := by
  intro fuel
  induction fuel with
  | zero =>
      intro p env tr b
      unfold tRunFuel runFuel
      dsimp only [lowerTBlock]
      rw [tExecInstrs_lower binEval unEval lowerE hEval]
      -- use outcome equality and next label equality
      have hnext : tNextLabelAfter (lowerTProgram lowerE p).blocks b.label =
            nextLabelAfter p.blocks b.label := by
        unfold lowerTProgram
        simpa using tNextAfter?_lower lowerE p.blocks b.label
      rw [hnext]
      rw [tTermOutcome_lower binEval unEval lowerE hEval
        (nextLabelAfter p.blocks b.label)
        (execInstrs env tr b.instrs).1 b.term]
      generalize b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env tr b.instrs).1 = o
      cases o with
      | ret v => simp [tRunStep, runStep]
      | stop => simp [tRunStep, runStep]
      | goto l => simp [tRunStep, runStep]
  | succ n ih =>
      intro p env tr b
      unfold tRunFuel runFuel
      dsimp only [lowerTBlock]
      rw [tExecInstrs_lower binEval unEval lowerE hEval]
      have hnext : tNextLabelAfter (lowerTProgram lowerE p).blocks b.label =
            nextLabelAfter p.blocks b.label := by
        unfold lowerTProgram
        simpa using tNextAfter?_lower lowerE p.blocks b.label
      rw [hnext]
      rw [tTermOutcome_lower binEval unEval lowerE hEval
        (nextLabelAfter p.blocks b.label)
        (execInstrs env tr b.instrs).1 b.term]
      generalize ho : b.term.outcome (nextLabelAfter p.blocks b.label)
          (execInstrs env tr b.instrs).1 = o
      cases o with
      | ret v => simp [tRunStep, runStep]
      | stop => simp [tRunStep, runStep]
      | goto l =>
          simp only [tRunStep, runStep]
          cases hf : findBlock? p.blocks l with
          | none =>
              have htf : tFindBlock? (lowerTProgram lowerE p).blocks l = none := by
                unfold lowerTProgram
                rw [tFindBlock?_lower]
                simp [hf]
              simp [htf, hf]
          | some nb =>
              have htf : tFindBlock? (lowerTProgram lowerE p).blocks l =
                  some (lowerTBlock lowerE nb) := by
                unfold lowerTProgram
                rw [tFindBlock?_lower]
                simp [hf]
              simp only [htf, hf, Option.some.injEq]
              rw [ih p (execInstrs env tr b.instrs).1
                (execInstrs env tr b.instrs).2 nb]

theorem tRun_lower {Op : Type} (binEval : Op → Int → Int → Int)
    (unEval : Op → Int → Int) (lowerE : Expr → TExpr Op)
    (hEval : ∀ env e,
      TExpr.eval binEval unEval env (lowerE e) = FTLC.eval env e)
    (p : Program) (fuel : Nat) (env : Env) :
    tRun binEval unEval (lowerTProgram lowerE p) fuel env =
      run p fuel env := by
  unfold tRun run
  unfold lowerTProgram
  rw [tFindBlock?_lower]
  cases hf : findBlock? p.blocks p.entry with
  | none => rfl
  | some b =>
      simp only [Option.map]
      exact tRunFuel_lower binEval unEval lowerE hEval fuel p env [] b


/-! ## AOT target 1: abstract LLVM IR subset -/

inductive LlvmOp where
  | add
  | sub
  | mul
  | eq
  | lt
  | and
  | or
  | not
  deriving DecidableEq, Repr

def llvmBinEval : LlvmOp → Int → Int → Int
  | .add, a, b => a + b
  | .sub, a, b => a - b
  | .mul, a, b => a * b
  | .eq, a, b => if a = b then 1 else 0
  | .lt, a, b => if a < b then 1 else 0
  | .and, a, b => if a = 0 then 0 else (if b = 0 then 0 else 1)
  | .or, a, b => if a = 0 then (if b = 0 then 0 else 1) else 1
  | .not, a, _ => if a = 0 then 1 else 0

def llvmUnEval : LlvmOp → Int → Int
  | .not, a => if a = 0 then 1 else 0
  | _, a => a

def lowerLlvmExpr : Expr → TExpr LlvmOp
  | .const n => .const n
  | .var x => .var x
  | .add a b => .bin .add (lowerLlvmExpr a) (lowerLlvmExpr b)
  | .sub a b => .bin .sub (lowerLlvmExpr a) (lowerLlvmExpr b)
  | .mul a b => .bin .mul (lowerLlvmExpr a) (lowerLlvmExpr b)
  | .eq a b => .bin .eq (lowerLlvmExpr a) (lowerLlvmExpr b)
  | .lt a b => .bin .lt (lowerLlvmExpr a) (lowerLlvmExpr b)
  | .not a => .un .not (lowerLlvmExpr a)
  | .and a b => .bin .and (lowerLlvmExpr a) (lowerLlvmExpr b)
  | .or a b => .bin .or (lowerLlvmExpr a) (lowerLlvmExpr b)

theorem lowerLlvmExpr_sound (env : Env) (e : Expr) :
    TExpr.eval llvmBinEval llvmUnEval env (lowerLlvmExpr e) = FTLC.eval env e := by
  induction e with
  | const n => rfl
  | var x => rfl
  | add a b iha ihb => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmBinEval, iha, ihb]
  | sub a b iha ihb => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmBinEval, iha, ihb]
  | mul a b iha ihb => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmBinEval, iha, ihb]
  | eq a b iha ihb => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmBinEval, iha, ihb]
  | lt a b iha ihb => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmBinEval, iha, ihb]
  | not a iha => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmUnEval, iha]
  | and a b iha ihb => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmBinEval, iha, ihb]
  | or a b iha ihb => simp [lowerLlvmExpr, TExpr.eval, FTLC.eval, llvmBinEval, iha, ihb]

def xirToLlvm (p : Program) : TProgram LlvmOp :=
  lowerTProgram lowerLlvmExpr p

def llvmRun (p : TProgram LlvmOp) (fuel : Nat) (env : Env) : Option XirObs :=
  tRun llvmBinEval llvmUnEval p fuel env

theorem llvm_aot_semantic_consistency (p : Program) (fuel : Nat) (env : Env) :
    llvmRun (xirToLlvm p) fuel env = xirRun p fuel env :=
  tRun_lower llvmBinEval llvmUnEval lowerLlvmExpr lowerLlvmExpr_sound p fuel env

/-! ## AOT target 2: abstract x86-64 macro IR -/

inductive X64Op where
  | add
  | sub
  | mul
  | eq
  | lt
  | and
  | or
  | not
  deriving DecidableEq, Repr

def x64BinEval : X64Op → Int → Int → Int
  | .add, a, b => a + b
  | .sub, a, b => a - b
  | .mul, a, b => a * b
  | .eq, a, b => if a = b then 1 else 0
  | .lt, a, b => if a < b then 1 else 0
  | .and, a, b => if a = 0 then 0 else (if b = 0 then 0 else 1)
  | .or, a, b => if a = 0 then (if b = 0 then 0 else 1) else 1
  | .not, a, _ => if a = 0 then 1 else 0

def x64UnEval : X64Op → Int → Int
  | .not, a => if a = 0 then 1 else 0
  | _, a => a

def lowerX64Expr : Expr → TExpr X64Op
  | .const n => .const n
  | .var x => .var x
  | .add a b => .bin .add (lowerX64Expr a) (lowerX64Expr b)
  | .sub a b => .bin .sub (lowerX64Expr a) (lowerX64Expr b)
  | .mul a b => .bin .mul (lowerX64Expr a) (lowerX64Expr b)
  | .eq a b => .bin .eq (lowerX64Expr a) (lowerX64Expr b)
  | .lt a b => .bin .lt (lowerX64Expr a) (lowerX64Expr b)
  | .not a => .un .not (lowerX64Expr a)
  | .and a b => .bin .and (lowerX64Expr a) (lowerX64Expr b)
  | .or a b => .bin .or (lowerX64Expr a) (lowerX64Expr b)

theorem lowerX64Expr_sound (env : Env) (e : Expr) :
    TExpr.eval x64BinEval x64UnEval env (lowerX64Expr e) = FTLC.eval env e := by
  induction e with
  | const n => rfl
  | var x => rfl
  | add a b iha ihb => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64BinEval, iha, ihb]
  | sub a b iha ihb => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64BinEval, iha, ihb]
  | mul a b iha ihb => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64BinEval, iha, ihb]
  | eq a b iha ihb => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64BinEval, iha, ihb]
  | lt a b iha ihb => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64BinEval, iha, ihb]
  | not a iha => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64UnEval, iha]
  | and a b iha ihb => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64BinEval, iha, ihb]
  | or a b iha ihb => simp [lowerX64Expr, TExpr.eval, FTLC.eval, x64BinEval, iha, ihb]

def xirToX64 (p : Program) : TProgram X64Op :=
  lowerTProgram lowerX64Expr p

def x86Run (p : TProgram X64Op) (fuel : Nat) (env : Env) : Option XirObs :=
  tRun x64BinEval x64UnEval p fuel env

theorem x86_aot_semantic_consistency (p : Program) (fuel : Nat) (env : Env) :
    x86Run (xirToX64 p) fuel env = xirRun p fuel env :=
  tRun_lower x64BinEval x64UnEval lowerX64Expr lowerX64Expr_sound p fuel env

/-! ## JIT execution semantic consistency -/

structure JitCode where
  code : TProgram X64Op

def jitCompile (p : Program) : JitCode := { code := xirToX64 p }

def jitExec (c : JitCode) (fuel : Nat) (env : Env) : Option XirObs :=
  x86Run c.code fuel env

theorem jit_compile_xir_equiv (p : Program) (fuel : Nat) (env : Env) :
    jitExec (jitCompile p) fuel env = xirRun p fuel env :=
  x86_aot_semantic_consistency p fuel env

theorem jit_vs_aot_x64_equiv (p : Program) (fuel : Nat) (env : Env) :
    jitExec (jitCompile p) fuel env = x86Run (xirToX64 p) fuel env := rfl

/-! ## Stage0 -> Stage1 -> Stage2 bootstrap fixed point -/

structure BootstrapRuntime where
  apply : Program → Program → Program

structure BootstrapSystem where
  rt : BootstrapRuntime
  C0 : Program → Program
  s0 : Program

def stage1 (sys : BootstrapSystem) : Program :=
  sys.C0 sys.s0

def stage2 (sys : BootstrapSystem) : Program :=
  sys.rt.apply (stage1 sys) sys.s0

theorem bootstrap_stage1_implements_C0 (sys : BootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s) :
    ∀ s, sys.rt.apply (stage1 sys) s = sys.C0 s := by
  intro s
  unfold stage1
  rw [hC0 sys.s0 s, hs0 s]

theorem bootstrap_fixed_point (sys : BootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s) :
    stage2 sys = stage1 sys := by
  unfold stage2
  rw [bootstrap_stage1_implements_C0 sys hC0 hs0 sys.s0]
  rfl

def defaultObservation (p : Program) : Option XirObs :=
  xirRun p 1024 []

def CompilerSemanticsPreserving (C : Program → Program) : Prop :=
  ∀ p, defaultObservation (C p) = defaultObservation p

theorem bootstrap_stage1_observational_correct (sys : BootstrapSystem)
    (hC0 : CompilerSemanticsPreserving sys.C0) :
    defaultObservation (stage1 sys) = defaultObservation sys.s0 :=
  hC0 sys.s0

theorem bootstrap_stage2_observational_correct (sys : BootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s) :
    defaultObservation (stage2 sys) = defaultObservation (stage1 sys) := by
  rw [bootstrap_fixed_point sys hC0 hs0]

theorem bootstrap_fixed_point_observational_eq (sys : BootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s) :
    defaultObservation (stage2 sys) = defaultObservation (stage1 sys) ∧
    stage2 sys = stage1 sys :=
  ⟨bootstrap_stage2_observational_correct sys hC0 hs0,
    bootstrap_fixed_point sys hC0 hs0⟩

end XDesign.XIRI
