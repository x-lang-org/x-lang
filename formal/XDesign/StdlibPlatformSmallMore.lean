/-
  XDesign.Stdlib.PlatformSmallMore
  --------------------------------
  Additional machine-checked models for pure algorithmic contracts in X's
  platform standard library modules that were only partially covered by
  `StdlibPlatformFS`, `StdlibPlatformNetSync` and `StdlibOS`:

  * `stdlib/platform/process/signal.x`
  * `stdlib/platform/process/pty.x`
  * `stdlib/platform/sync/atomic_ext.x`
  * `stdlib/platform/sync/context.x`
  * `stdlib/platform/os/user.x`
  * `stdlib/platform/os/flagx.x`
  * `stdlib/platform/net/netfile.x`
  * `stdlib/platform/net/netif.x`

  Conventions
  * Text is `List Nat` of character codes; `Res` is `Result<T, Error>` with
    the numeric error-kind code and message text.
  * Runtime, operating-system, clock and mutex calls are abstract boundaries:
    their success/failure statuses and payloads are parameters, and only the
    pure branching, state transitions and record shaping around them are
    proved.
  * All proofs use Lean core (`import Init` only), with no incomplete proofs,
    no extra assumptions and no host-side evaluation.
-/
import Init

namespace XDesign.Stdlib.PlatformSmallMore

abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

abbrev cHash : Nat := 35
abbrev cPlus : Nat := 43
abbrev cComma : Nat := 44
abbrev cMinus : Nat := 45
abbrev cSlash : Nat := 47
abbrev cColon : Nat := 58
abbrev cSpace : Nat := 32

inductive Res (α : Type) where
  | ok (value : α) : Res α
  | err (kind : Nat) (msg : Str) : Res α
deriving DecidableEq, Repr

def ekNotFound : Nat := 0
def ekInvalidInput : Nat := 3
def ekIoFailure : Nat := 9
def ekInterrupted : Nat := 7
def ekOther : Nat := 11

def runtimeErrKind (status : Int) : Nat :=
  if status > 0 then (status - 1).toNat else ekOther

def lowerChar (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def lowerStr : Str → Str
  | [] => []
  | c :: cs => lowerChar c :: lowerStr cs

def natDigitChar (d : Nat) : Nat := 48 + d

def natDigitsAux : Nat → Nat → Str
  | 0, n => [natDigitChar (n % 10)]
  | fuel + 1, n =>
      if n < 10 then [natDigitChar n]
      else natDigitsAux fuel (n / 10) ++ [natDigitChar (n % 10)]

def natToStr (n : Nat) : Str := natDigitsAux (n + 1) n

def intToStr (n : Int) : Str :=
  if n < 0 then cMinus :: natToStr (-n).toNat else natToStr n.toNat

-- ===========================================================================
-- 1. signal (`stdlib/platform/process/signal.x`)
-- ===========================================================================

inductive Signal where
  | interrupt
  | terminate
  | abortProcess
  | floatingPointError
  | illegalInstruction
  | segmentationViolation
deriving DecidableEq, Repr

def signalCode : Signal → Nat
  | .interrupt => 0
  | .terminate => 1
  | .abortProcess => 2
  | .floatingPointError => 3
  | .illegalInstruction => 4
  | .segmentationViolation => 5

def signalName : Signal → Str
  | .interrupt => lit "interrupt"
  | .terminate => lit "terminate"
  | .abortProcess => lit "abort_process"
  | .floatingPointError => lit "floating_point_error"
  | .illegalInstruction => lit "illegal_instruction"
  | .segmentationViolation => lit "segmentation_violation"

def decodeSignal (n : Nat) : Option Signal :=
  if n = 0 then some .interrupt
  else if n = 1 then some .terminate
  else if n = 2 then some .abortProcess
  else if n = 3 then some .floatingPointError
  else if n = 4 then some .illegalInstruction
  else if n = 5 then some .segmentationViolation
  else none

inductive SignalOp where
  | watch
  | raise
  | pending
  | take
  | ignore
  | default
deriving DecidableEq, Repr

def signalOpName : SignalOp → Str
  | .watch => lit "watch"
  | .raise => lit "raise"
  | .pending => lit "pending"
  | .take => lit "take"
  | .ignore => lit "ignore"
  | .default => lit "default"

inductive SignalOutcome where
  | unitOk
  | boolOk (payload : Bool)
  | failed (kind : Nat) (msg : Str)
deriving DecidableEq, Repr

/-- Abstract runtime boundary for the six polling operations: non-zero status
    is `errors.from_runtime(status, payload)`, while status zero returns a
    boolean payload for `pending`/`take` and unit for the other four. -/
def signalRun (status : Int) (payload : Bool) (msg : Str)
    (op : SignalOp) : SignalOutcome :=
  if status ≠ 0 then SignalOutcome.failed (runtimeErrKind status) msg
  else
    match op with
    | .pending => SignalOutcome.boolOk payload
    | .take => SignalOutcome.boolOk payload
    | _ => SignalOutcome.unitOk

/-- Error-free signal table: names, codes and inverse decoding. -/
theorem signal_name_injective (a b : Signal) :
    signalName a = signalName b ↔ a = b := by
  cases a <;> cases b <;> decide

theorem signal_code_table :
    signalCode .interrupt = 0 ∧
    signalCode .terminate = 1 ∧
    signalCode .abortProcess = 2 ∧
    signalCode .floatingPointError = 3 ∧
    signalCode .illegalInstruction = 4 ∧
    signalCode .segmentationViolation = 5 := by decide

theorem decode_signal_out_of_range (n : Nat) (h : 6 ≤ n) :
    decodeSignal n = none := by
  unfold decodeSignal
  have h0 : n ≠ 0 := by omega
  have h1 : n ≠ 1 := by omega
  have h2 : n ≠ 2 := by omega
  have h3 : n ≠ 3 := by omega
  have h4 : n ≠ 4 := by omega
  have h5 : n ≠ 5 := by omega
  rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2,
    ite_eq_right h3, ite_eq_right h4, ite_eq_right h5]

theorem signal_run_failed_all_ops (status : Int) (payload : Bool)
    (msg : Str) (op : SignalOp) (h : status ≠ 0) :
    signalRun status payload msg op =
      SignalOutcome.failed (runtimeErrKind status) msg := by
  unfold signalRun
  rw [ite_eq_left h]

theorem signal_run_bool_ops (payload : Bool) (msg : Str) :
    signalRun 0 payload msg .pending = SignalOutcome.boolOk payload ∧
    signalRun 0 payload msg .take = SignalOutcome.boolOk payload := by
  simp [signalRun]

theorem signal_run_unit_ops (payload : Bool) (msg : Str) :
    signalRun 0 payload msg .watch = SignalOutcome.unitOk ∧
    signalRun 0 payload msg .raise = SignalOutcome.unitOk ∧
    signalRun 0 payload msg .ignore = SignalOutcome.unitOk ∧
    signalRun 0 payload msg .default = SignalOutcome.unitOk := by
  simp [signalRun]

-- ===========================================================================
-- 2. pty (`stdlib/platform/process/pty.x`)
-- ===========================================================================

structure PtySize where
  rows : Int
  cols : Int
deriving DecidableEq, Repr

def ptyMaxDim (windows : Bool) : Int :=
  if windows then 32767 else 65535

def ptyDimOk (windows : Bool) (d : Int) : Bool :=
  decide (0 ≤ d) && decide (d ≤ ptyMaxDim windows)

def ptySizeValid (windows : Bool) (rows cols : Int) : Bool :=
  ptyDimOk windows rows && ptyDimOk windows cols

def ptyDimMsg : Str :=
  lit "pty.resize: dimensions are out of range"

/-- Source `pty_resize` branch contract around `_runtime_pty_resize`. -/
def ptyResizeContract (windows : Bool) (rows cols : Int)
    (runtimeStatus : Int) (msg : Str) : Res Unit :=
  if ptySizeValid windows rows cols then
    if runtimeStatus = 0 then Res.ok ()
    else Res.err (runtimeErrKind runtimeStatus) msg
  else Res.err ekInvalidInput ptyDimMsg

theorem pty_max_dim_windows_le_posix :
    ptyMaxDim true ≤ ptyMaxDim false := by decide

theorem pty_size_valid_iff (windows : Bool) (rows cols : Int) :
    ptySizeValid windows rows cols = true ↔
      0 ≤ rows ∧ rows ≤ ptyMaxDim windows ∧
      0 ≤ cols ∧ cols ≤ ptyMaxDim windows := by
  unfold ptySizeValid ptyDimOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · intro h
    rcases h with ⟨⟨hr0, hrmax⟩, hc0, hcmax⟩
    exact ⟨hr0, hrmax, hc0, hcmax⟩
  · intro h
    rcases h with ⟨hr0, hrmax, hc0, hcmax⟩
    exact ⟨⟨hr0, hrmax⟩, hc0, hcmax⟩

theorem pty_size_valid_windows_subset_posix (rows cols : Int)
    (h : ptySizeValid true rows cols = true) :
    ptySizeValid false rows cols = true := by
  have hw := (pty_size_valid_iff true rows cols).mp h
  refine (pty_size_valid_iff false rows cols).mpr ?_
  rcases hw with ⟨hr0, hrmax, hc0, hcmax⟩
  have hmax := pty_max_dim_windows_le_posix
  exact ⟨hr0, by omega, hc0, by omega⟩

theorem pty_size_valid_examples :
    ptySizeValid true 24 80 = true ∧
    ptySizeValid true 32767 32767 = true ∧
    ptySizeValid true 32768 24 = false ∧
    ptySizeValid false 32768 24 = true ∧
    ptySizeValid false 65535 65535 = true ∧
    ptySizeValid false 65536 24 = false ∧
    ptySizeValid false (-1) 24 = false := by decide

theorem pty_resize_contract_invalid (windows : Bool) (rows cols : Int)
    (status : Int) (msg : Str)
    (h : ptySizeValid windows rows cols = false) :
    ptyResizeContract windows rows cols status msg =
      Res.err ekInvalidInput ptyDimMsg := by
  unfold ptyResizeContract
  rw [ite_eq_right (by simp [h])]

theorem pty_resize_contract_valid (windows : Bool) (rows cols : Int)
    (msg : Str) (h : ptySizeValid windows rows cols = true) :
    ptyResizeContract windows rows cols 0 msg = Res.ok () ∧
    (∀ status, status ≠ 0 →
      ptyResizeContract windows rows cols status msg =
        Res.err (runtimeErrKind status) msg) := by
  constructor
  · unfold ptyResizeContract
    simp [h]
  · intro status hs
    unfold ptyResizeContract
    simp [h, hs]

-- ===========================================================================
-- 3. atomic_ext (`stdlib/platform/sync/atomic_ext.x`)
-- ===========================================================================

/-- Generic `Option` equality matching `atomic_ext_option_equal`: constructor
    cases and the supplied element equality `eq`. -/
def optEq {α : Type} (eq : α → α → Bool) : Option α → Option α → Bool
  | none, none => true
  | some a, some b => eq a b
  | none, some _ => false
  | some _, none => false

def atomicLoad {α : Type} (cell : Option α) : Option α := cell
def atomicStore {α : Type} (_cell : Option α) (value : Option α) : Option α := value
def atomicSwap {α : Type} (cell desired : Option α) : Option α × Option α :=
  (cell, desired)

def casStep {α : Type} (eq : α → α → Bool) (cell expected desired : Option α) :
    Bool × Option α :=
  if optEq eq cell expected = true then (true, desired) else (false, cell)

theorem opt_eq_cases {α : Type} (eq : α → α → Bool) (a b : α) :
    optEq eq none none = true ∧
    optEq eq (some a) none = false ∧
    optEq eq none (some b) = false ∧
    optEq eq (some a) (some b) = eq a b := by
  simp [optEq]

theorem opt_eq_true_iff {α : Type} {eq : α → α → Bool}
    (hsound : ∀ x y : α, eq x y = true ↔ x = y) (a b : Option α) :
    optEq eq a b = true ↔ a = b := by
  cases a with
  | none =>
      cases b with
      | none => simp [optEq]
      | some y => simp [optEq]
  | some x =>
      cases b with
      | none => simp [optEq]
      | some y => simp [optEq, hsound x y]

theorem opt_eq_self {α : Type} {eq : α → α → Bool}
    (hrefl : ∀ x : α, eq x x = true) : ∀ a : Option α, optEq eq a a = true
  | none => rfl
  | some x => hrefl x

theorem cas_step_success_iff {α : Type} (eq : α → α → Bool)
    (cell expected desired : Option α) :
    (casStep eq cell expected desired = (true, desired)) ↔
      optEq eq cell expected = true := by
  unfold casStep
  by_cases h : optEq eq cell expected = true
  · rw [ite_eq_left h]
    exact ⟨fun _ => h, fun _ => rfl⟩
  · rw [ite_eq_right h]
    simp [h]

theorem cas_step_failure {α : Type} (eq : α → α → Bool)
    (cell expected desired : Option α)
    (h : optEq eq cell expected = false) :
    casStep eq cell expected desired = (false, cell) := by
  unfold casStep
  have hn : ¬ (optEq eq cell expected = true) := by
    rw [h]
    intro ht
    cases ht
  rw [ite_eq_right hn]

theorem atomic_cell_laws {α : Type} {eq : α → α → Bool}
    (hrefl : ∀ x : α, eq x x = true) (cell x desired : Option α) :
    atomicLoad cell = cell ∧
    atomicLoad (atomicStore cell x) = x ∧
    (atomicSwap cell desired).1 = cell ∧
    (atomicSwap cell desired).2 = desired ∧
    casStep eq cell cell desired = (true, desired) := by
  refine ⟨rfl, rfl, rfl, rfl, ?_⟩
  unfold casStep
  rw [ite_eq_left (opt_eq_self hrefl cell)]

-- ===========================================================================
-- 4. context (`stdlib/platform/sync/context.x`)
-- ===========================================================================

structure CtxErr where
  kind : Nat
  message : Str
deriving DecidableEq, Repr

def canceledError : CtxErr :=
  { kind := ekInterrupted, message := lit "context canceled" }

def deadlineExceededError : CtxErr :=
  { kind := ekOther, message := lit "context deadline exceeded" }

structure CtxVal where
  kind : Str
  text : Str
  intValue : Int
  flag : Bool
deriving DecidableEq, Repr

structure CtxFrame where
  name : Str
  values : List (Str × CtxVal)
  deadline : Option Int
  cancelled : Bool
  cause : Option CtxErr
  detached : Bool
  callbacks : List Nat
deriving DecidableEq, Repr

abbrev Ctx := List CtxFrame

def emptyCtxFrame : CtxFrame :=
  { name := [], values := [], deadline := none, cancelled := false,
    cause := none, detached := false, callbacks := [] }

def deadlineFrame (deadline : Int) : CtxFrame :=
  { emptyCtxFrame with deadline := some deadline }

def ctxRoot : Ctx := [emptyCtxFrame]

def ctxName : Ctx → Str
  | [] => []
  | f :: _ => f.name

def ctxChild (parent : Ctx) : Ctx := emptyCtxFrame :: parent

def ctxWithDeadline (parent : Ctx) (deadline : Int) : Ctx :=
  deadlineFrame deadline :: parent

def ctxWithoutCancel (parent : Ctx) : Ctx :=
  { emptyCtxFrame with name := ctxName parent, detached := true } :: parent

def ctxWithValue (parent : Ctx) (key : Str) (value : CtxVal) : Ctx :=
  { emptyCtxFrame with values := [(key, value)] } :: parent

def ctxWithTimeout (now timeout : Int) (parent : Ctx) : Ctx :=
  ctxWithDeadline parent (now + timeout)

def ctxDeadline : Ctx → Option Int
  | [] => none
  | f :: fs =>
      match f.deadline with
      | some d => some d
      | none => if f.detached then none else ctxDeadline fs

def ctxDeadlinePassed (now : Int) (chain : Ctx) : Bool :=
  match ctxDeadline chain with
  | some d => decide (now ≥ d)
  | none => false

def ctxDone (now : Int) : Ctx → Bool
  | [] => false
  | f :: fs =>
      if f.cancelled then true
      else if ctxDeadlinePassed now (f :: fs) then true
      else if f.detached then false
      else ctxDone now fs

def ctxCause (now : Int) : Ctx → Option CtxErr
  | [] => none
  | f :: fs =>
      if f.cancelled then f.cause
      else if ctxDeadlinePassed now (f :: fs) then some deadlineExceededError
      else if f.detached then none
      else ctxCause now fs

def cancelStep (err : CtxErr) : Ctx → Ctx × List Nat
  | [] => ([], [])
  | f :: fs =>
      if f.cancelled then (f :: fs, [])
      else ({ f with cancelled := true, cause := some err } :: fs, f.callbacks)

def ctxAfterFuncStep (now : Int) (cb : Nat) : Ctx → Bool × Ctx
  | [] => (true, [])
  | f :: fs =>
      if ctxDone now (f :: fs) then (true, f :: fs)
      else (false, { f with callbacks := f.callbacks ++ [cb] } :: fs)

theorem ctx_child_inherits_state (now : Int) (parent : Ctx) :
    ctxDeadline (ctxChild parent) = ctxDeadline parent ∧
    ctxDone now (ctxChild parent) = ctxDone now parent ∧
    (ctxDeadlinePassed now parent = false →
      ctxCause now (ctxChild parent) = ctxCause now parent) ∧
    (ctxDeadlinePassed now parent = true →
      ctxCause now (ctxChild parent) = some deadlineExceededError) := by
  have hdl : ctxDeadline (emptyCtxFrame :: parent) = ctxDeadline parent := by
    cases parent <;> rfl
  have hpas : ctxDeadlinePassed now (emptyCtxFrame :: parent) =
      ctxDeadlinePassed now parent := by
    unfold ctxDeadlinePassed
    rw [hdl]
  have hdone : ctxDone now (emptyCtxFrame :: parent) = ctxDone now parent := by
    change ctxDone now (emptyCtxFrame :: parent) = ctxDone now parent
    cases parent with
    | nil =>
        simp only [ctxDone]
        rw [ite_eq_right (by simp [emptyCtxFrame])]
        rw [ite_eq_right (by simp [ctxDeadlinePassed, ctxDeadline, emptyCtxFrame])]
        rw [ite_eq_right (by simp [emptyCtxFrame])]
    | cons f fs =>
        change ctxDone now (emptyCtxFrame :: f :: fs) = ctxDone now (f :: fs)
        simp only [ctxDone]
        rw [ite_eq_right (by simp [emptyCtxFrame])]
        by_cases hp : ctxDeadlinePassed now (f :: fs) = true
        · have hpc : ctxDeadlinePassed now (emptyCtxFrame :: f :: fs) = true := by
            rw [hpas, hp]
          have hparent : ctxDone now (f :: fs) = true := by
            change ctxDone now (f :: fs) = true
            simp only [ctxDone]
            by_cases hf : f.cancelled = true
            · rw [ite_eq_left hf]
            · rw [ite_eq_right hf]
              rw [ite_eq_left hp]
          rw [ite_eq_left hpc]
          exact hparent.symm
        · have hpf : ctxDeadlinePassed now (f :: fs) = false := by
            cases hb : ctxDeadlinePassed now (f :: fs) <;> simp_all
          have hpc : ctxDeadlinePassed now (emptyCtxFrame :: f :: fs) = false := by
            rw [hpas, hpf]
          rw [ite_eq_right (by simp [hpc])]
          rw [ite_eq_right (by simp [emptyCtxFrame])]
  have hcause : (ctxDeadlinePassed now parent = false →
      ctxCause now (emptyCtxFrame :: parent) = ctxCause now parent) ∧
      (ctxDeadlinePassed now parent = true →
      ctxCause now (emptyCtxFrame :: parent) = some deadlineExceededError) := by
    constructor
    · intro hpf
      have hpc : ctxDeadlinePassed now (emptyCtxFrame :: parent) = false := by
        rw [hpas, hpf]
      change ctxCause now (emptyCtxFrame :: parent) = ctxCause now parent
      simp only [ctxCause]
      rw [ite_eq_right (by simp [emptyCtxFrame])]
      rw [ite_eq_right (by simp [hpc])]
      rw [ite_eq_right (by simp [emptyCtxFrame])]
    · intro hpt
      have hpc : ctxDeadlinePassed now (emptyCtxFrame :: parent) = true := by
        rw [hpas, hpt]
      change ctxCause now (emptyCtxFrame :: parent) = some deadlineExceededError
      simp only [ctxCause]
      rw [ite_eq_right (by simp [emptyCtxFrame])]
      rw [ite_eq_left hpc]
  exact ⟨hdl, hdone, hcause.1, hcause.2⟩

theorem ctx_with_deadline_done (now deadline : Int) (parent : Ctx) :
    (now ≥ deadline → ctxDone now (ctxWithDeadline parent deadline) = true) ∧
    (now < deadline →
      ctxDone now (ctxWithDeadline parent deadline) = ctxDone now parent) := by
  have hpassTrue : now ≥ deadline →
      ctxDeadlinePassed now (deadlineFrame deadline :: parent) = true := by
    intro hge
    unfold ctxDeadlinePassed
    rw [show ctxDeadline (deadlineFrame deadline :: parent) = some deadline from rfl]
    rw [decide_eq_true_eq]
    exact hge
  have hpassFalse : now < deadline →
      ctxDeadlinePassed now (deadlineFrame deadline :: parent) = false := by
    intro hlt
    unfold ctxDeadlinePassed
    rw [show ctxDeadline (deadlineFrame deadline :: parent) = some deadline from rfl]
    rw [decide_eq_false_iff_not]
    omega
  constructor
  · intro hge
    have hp := hpassTrue hge
    cases parent with
    | nil =>
        change ctxDone now (deadlineFrame deadline :: []) = true
        simp only [ctxDone]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_left hp]
    | cons f fs =>
        change ctxDone now (deadlineFrame deadline :: f :: fs) = true
        simp only [ctxDone]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_left hp]
  · intro hlt
    have hp := hpassFalse hlt
    cases parent with
    | nil =>
        change ctxDone now (deadlineFrame deadline :: []) = ctxDone now []
        simp only [ctxDone]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_right (by simp [hp])]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
    | cons f fs =>
        change ctxDone now (deadlineFrame deadline :: f :: fs) = ctxDone now (f :: fs)
        simp only [ctxDone]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_right (by simp [hp])]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]

theorem ctx_deadline_exceeded_cause (now deadline : Int) (parent : Ctx)
    (hge : now ≥ deadline) :
    ctxCause now (ctxWithDeadline parent deadline) =
      some deadlineExceededError := by
  have hp : ctxDeadlinePassed now (deadlineFrame deadline :: parent) = true := by
    unfold ctxDeadlinePassed
    rw [show ctxDeadline (deadlineFrame deadline :: parent) = some deadline from rfl]
    rw [decide_eq_true_eq]
    exact hge
  cases parent with
  | nil =>
      change ctxCause now (deadlineFrame deadline :: []) = some deadlineExceededError
      simp only [ctxCause]
      rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
      rw [ite_eq_left hp]
  | cons f fs =>
      change ctxCause now (deadlineFrame deadline :: f :: fs) = some deadlineExceededError
      simp only [ctxCause]
      rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
      rw [ite_eq_left hp]

theorem ctx_cancel_runs_callbacks_exact (err : CtxErr) (f : CtxFrame)
    (fs : Ctx) :
    (f.cancelled = false →
      (cancelStep err (f :: fs)).1 =
        ({ f with cancelled := true, cause := some err } :: fs) ∧
      (cancelStep err (f :: fs)).2 = f.callbacks) ∧
    (f.cancelled = true → cancelStep err (f :: fs) = (f :: fs, [])) := by
  constructor
  · intro hf
    have hstep : cancelStep err (f :: fs) =
        ({ f with cancelled := true, cause := some err } :: fs, f.callbacks) := by
      simp only [cancelStep]
      rw [ite_eq_right (by simp [hf])]
    rw [hstep]
    exact ⟨rfl, rfl⟩
  · intro ht
    have hstep : cancelStep err (f :: fs) = (f :: fs, []) := by
      simp only [cancelStep]
      rw [ite_eq_left ht]
    exact hstep

theorem ctx_after_func_enqueue_then_cancel (now : Int) (cb : Nat)
    (err : CtxErr) (f : CtxFrame) (fs : Ctx)
    (hdone : ctxDone now (f :: fs) = false) :
    (ctxAfterFuncStep now cb (f :: fs)).1 = false ∧
    (cancelStep err (ctxAfterFuncStep now cb (f :: fs)).2).2 =
      f.callbacks ++ [cb] := by
  have hc : f.cancelled = false := by
    cases h : f.cancelled with
    | false => rfl
    | true =>
        exfalso
        have hd : ctxDone now (f :: fs) = true := by
          change ctxDone now (f :: fs) = true
          simp only [ctxDone]
          rw [ite_eq_left h]
        rw [hdone] at hd
        cases hd
  have hstep : ctxAfterFuncStep now cb (f :: fs) =
      (false, { f with callbacks := f.callbacks ++ [cb] } :: fs) := by
    change ctxAfterFuncStep now cb (f :: fs) = _
    simp only [ctxAfterFuncStep]
    rw [ite_eq_right (by simp [hdone])]
  rw [hstep]
  constructor
  · rfl
  · change (cancelStep err
      ({ f with callbacks := f.callbacks ++ [cb] } :: fs)).2 = _
    simp only [cancelStep]
    rw [ite_eq_right (by simp [hc])]

theorem ctx_with_timeout_zero_immediate (now : Int) (parent : Ctx) :
    ctxDeadline (ctxWithTimeout now 0 parent) = some now ∧
    ctxDone now (ctxWithTimeout now 0 parent) = true ∧
    ctxCause now (ctxWithTimeout now 0 parent) =
      some deadlineExceededError := by
  have hsum : now + 0 = now := by omega
  have hp : ctxDeadlinePassed now
      (deadlineFrame (now + 0) :: parent) = true := by
    unfold ctxDeadlinePassed
    rw [show ctxDeadline (deadlineFrame (now + 0) :: parent) =
      some (now + 0) from rfl]
    rw [decide_eq_true_eq]
    omega
  have hdl : ctxDeadline (deadlineFrame (now + 0) :: parent) = some (now + 0) := rfl
  constructor
  · rw [ctxWithTimeout]
    simp only [ctxWithDeadline]
    rw [hdl, hsum]
  constructor
  · cases parent with
    | nil =>
        change ctxDone now (deadlineFrame (now + 0) :: []) = true
        simp only [ctxDone]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_left hp]
    | cons f fs =>
        change ctxDone now (deadlineFrame (now + 0) :: f :: fs) = true
        simp only [ctxDone]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_left hp]
  · cases parent with
    | nil =>
        change ctxCause now (deadlineFrame (now + 0) :: []) =
          some deadlineExceededError
        simp only [ctxCause]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_left hp]
    | cons f fs =>
        change ctxCause now (deadlineFrame (now + 0) :: f :: fs) =
          some deadlineExceededError
        simp only [ctxCause]
        rw [ite_eq_right (by simp [deadlineFrame, emptyCtxFrame])]
        rw [ite_eq_left hp]

-- ===========================================================================
-- 5. user (`stdlib/platform/os/user.x`)
-- ===========================================================================

def countColon : Str → Nat
  | [] => 0
  | c :: cs => (if c = cColon then 1 else 0) + countColon cs

def splitColonAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = cColon then cur.reverse :: splitColonAux [] cs
      else splitColonAux (c :: cur) cs

def splitColon (s : Str) : List Str := splitColonAux [] s

theorem split_colon_length : ∀ (s : Str) (cur : Str),
    (splitColonAux cur s).length = countColon s + 1
  | [], cur => rfl
  | c :: cs, cur => by
      by_cases h : c = cColon
      · subst c
        simp [splitColonAux, countColon, List.length_cons]
        rw [split_colon_length cs []]
        omega
      · simp [splitColonAux, countColon, h]
        exact split_colon_length cs (c :: cur)

theorem split_colon_no_colon (s : Str) (h : countColon s = 0) :
    splitColon s = [s] := by
  have haux : ∀ (t : Str) (cur : Str),
      countColon t = 0 → splitColonAux cur t = [cur.reverse ++ t] := by
    intro t
    induction t with
    | nil =>
        intro cur _
        simp [splitColonAux]
    | cons c cs ih =>
        intro cur ht
        have hc : c ≠ cColon := by
          intro he
          subst c
          simp [countColon] at ht
        have hcs : countColon cs = 0 := by
          unfold countColon at ht
          rw [ite_eq_right hc] at ht
          omega
        simp only [splitColonAux]
        rw [ite_eq_right hc]
        rw [ih (c :: cur) hcs]
        simp [List.reverse_cons, List.append_assoc]
  unfold splitColon
  have hs := haux s [] h
  simpa using hs

structure UserRec where
  uid : Str
  gid : Str
  username : Str
  name : Str
  homeDir : Str
deriving DecidableEq, Repr

structure GroupRec where
  gid : Str
  name : Str
deriving DecidableEq, Repr

def parsePasswdParts : List Str → Option UserRec
  | p0 :: _p1 :: p2 :: p3 :: p4 :: p5 :: _ =>
      if p0 = [] ∨ p2 = [] then none
      else some { uid := p2, gid := p3, username := p0,
                  name := p4, homeDir := p5 }
  | _ => none

def parseGroupParts : List Str → Option GroupRec
  | p0 :: _p1 :: p2 :: _ =>
      if p0 = [] ∨ p2 = [] then none
      else some { gid := p2, name := p0 }
  | _ => none

def parsePasswdLine (line : Str) : Option UserRec :=
  match line with
  | [] => none
  | c :: _ =>
      if c = cHash then none
      else parsePasswdParts (splitColon line)

def parseGroupLine (line : Str) : Option GroupRec :=
  match line with
  | [] => none
  | c :: _ =>
      if c = cHash then none
      else parseGroupParts (splitColon line)

theorem parse_passwd_parts_accept (p0 p1 p2 p3 p4 p5 : Str)
    (rest : List Str) (h0 : p0 ≠ []) (h2 : p2 ≠ []) :
    parsePasswdParts (p0 :: p1 :: p2 :: p3 :: p4 :: p5 :: rest) =
      some { uid := p2, gid := p3, username := p0,
             name := p4, homeDir := p5 } := by
  simp only [parsePasswdParts]
  have hnot : ¬ (p0 = [] ∨ p2 = []) := by
    intro h
    rcases h with h | h
    · exact h0 h
    · exact h2 h
  rw [ite_eq_right hnot]

theorem parse_passwd_line_rejects :
    parsePasswdLine [] = none ∧
    (∀ (c : Nat) (cs : Str), c = cHash →
      parsePasswdLine (c :: cs) = none) ∧
    (∀ line : Str, countColon line < 5 →
      parsePasswdLine line = none) := by
  have hparts : ∀ parts : List Str, parts.length < 6 →
      parsePasswdParts parts = none := by
    intro parts hp
    match parts, hp with
    | [], _ => rfl
    | [_], _ => rfl
    | [_, _], _ => rfl
    | [_, _, _], _ => rfl
    | [_, _, _, _], _ => rfl
    | [_, _, _, _, _], _ => rfl
    | _ :: _ :: _ :: _ :: _ :: _ :: _, hp =>
        exfalso
        simp [List.length_cons] at hp
        omega
  constructor
  · rfl
  constructor
  · intro c cs hc
    unfold parsePasswdLine
    change (if c = cHash then none else
      parsePasswdParts (splitColon (c :: cs))) = none
    rw [ite_eq_left hc]
  · intro line hshort
    cases line with
    | nil => rfl
    | cons c cs =>
        unfold parsePasswdLine
        change (if c = cHash then none else
          parsePasswdParts (splitColon (c :: cs))) = none
        by_cases hc : c = cHash
        · rw [ite_eq_left hc]
        · rw [ite_eq_right hc]
          have hlen : (splitColon (c :: cs)).length < 6 := by
            have hs : (splitColon (c :: cs)).length =
                countColon (c :: cs) + 1 := by
              unfold splitColon
              exact split_colon_length (c :: cs) []
            omega
          exact hparts (splitColon (c :: cs)) hlen

theorem parse_group_parts_line :
    (∀ p0 p1 p2 : Str, ∀ rest : List Str,
      p0 ≠ [] → p2 ≠ [] →
      parseGroupParts (p0 :: p1 :: p2 :: rest) =
        some { gid := p2, name := p0 }) ∧
    (∀ (c : Nat) (cs : Str), c = cHash →
      parseGroupLine (c :: cs) = none) ∧
    (∀ line : Str, countColon line < 2 →
      parseGroupLine line = none) := by
  have hparts : ∀ parts : List Str, parts.length < 3 →
      parseGroupParts parts = none := by
    intro parts hp
    match parts, hp with
    | [], _ => rfl
    | [_], _ => rfl
    | [_, _], _ => rfl
    | _ :: _ :: _ :: _, hp =>
        exfalso
        simp [List.length_cons] at hp
        omega
  constructor
  · intro p0 p1 p2 rest h0 h2
    simp only [parseGroupParts]
    have hnot : ¬ (p0 = [] ∨ p2 = []) := by
      intro h
      rcases h with h | h
      · exact h0 h
      · exact h2 h
    rw [ite_eq_right hnot]
  constructor
  · intro c cs hc
    unfold parseGroupLine
    change (if c = cHash then none else
      parseGroupParts (splitColon (c :: cs))) = none
    rw [ite_eq_left hc]
  · intro line hshort
    cases line with
    | nil => rfl
    | cons c cs =>
        unfold parseGroupLine
        change (if c = cHash then none else
          parseGroupParts (splitColon (c :: cs))) = none
        by_cases hc : c = cHash
        · rw [ite_eq_left hc]
        · rw [ite_eq_right hc]
          have hlen : (splitColon (c :: cs)).length < 3 := by
            have hs : (splitColon (c :: cs)).length =
                countColon (c :: cs) + 1 := by
              unfold splitColon
              exact split_colon_length (c :: cs) []
            omega
          exact hparts (splitColon (c :: cs)) hlen

def trimSpacesL : Str → Str
  | [] => []
  | c :: cs => if c = cSpace then trimSpacesL cs else c :: cs

def trimSpacesR (s : Str) : Str := (trimSpacesL s.reverse).reverse

def trimSpaces (s : Str) : Str := trimSpacesR (trimSpacesL s)

def splitCommaAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = cComma then cur.reverse :: splitCommaAux [] cs
      else splitCommaAux (c :: cur) cs

def splitComma (s : Str) : List Str := splitCommaAux [] s

def memberAppears (username : Str) : List Str → Bool
  | [] => false
  | m :: ms => (trimSpaces m == username) || memberAppears username ms

def memberGid (gid members username : Str) : Option Str :=
  if gid = [] ∨ username = [] then none
  else if memberAppears username (splitComma members) then some gid
  else none

theorem member_gid_spec (gid members username : Str) :
    (username = [] → memberGid gid members username = none) ∧
    (gid = [] → memberGid gid members username = none) ∧
    (gid ≠ [] → username ≠ [] →
      (memberGid gid members username = some gid ↔
        memberAppears username (splitComma members) = true) ∧
      (memberGid gid members username = none ↔
        memberAppears username (splitComma members) = false)) ∧
    (memberGid (lit "4") (lit "root, alice") (lit "alice") =
        some (lit "4") ∧
     memberGid (lit "4") (lit "root, alice") (lit "bob") = none) := by
  constructor
  · intro hu
    unfold memberGid
    rw [ite_eq_left (Or.inr hu)]
  constructor
  · intro hg
    unfold memberGid
    rw [ite_eq_left (Or.inl hg)]
  constructor
  · intro hg hu
    have hnot : ¬ (gid = [] ∨ username = []) := by
      intro h
      rcases h with h | h
      · exact hg h
      · exact hu h
    have hbody : memberGid gid members username =
        if memberAppears username (splitComma members) then some gid else none := by
      unfold memberGid
      rw [ite_eq_right hnot]
    constructor
    · constructor
      · intro hsome
        rw [hbody] at hsome
        by_cases hm : memberAppears username (splitComma members) = true
        · exact hm
        · have hf : memberAppears username (splitComma members) = false := by
            cases hb : memberAppears username (splitComma members) <;> simp_all
          rw [ite_eq_right (by simp [hf])] at hsome
          cases hsome
      · intro hm
        rw [hbody]
        rw [ite_eq_left hm]
    · constructor
      · intro hnone
        rw [hbody] at hnone
        by_cases hm : memberAppears username (splitComma members) = true
        · rw [ite_eq_left hm] at hnone
          cases hnone
        · have hf : memberAppears username (splitComma members) = false := by
            cases hb : memberAppears username (splitComma members) <;> simp_all
          exact hf
      · intro hf
        rw [hbody]
        rw [ite_eq_right (by simp [hf])]
  · decide

def findUserByName (users : List UserRec) (name : Str) : Option UserRec :=
  match users with
  | [] => none
  | u :: us => if u.username = name then some u else findUserByName us name

theorem find_user_by_name_none_iff (users : List UserRec) (name : Str) :
    findUserByName users name = none ↔
      ∀ u ∈ users, u.username ≠ name := by
  induction users with
  | nil => simp [findUserByName]
  | cons u us ih =>
      unfold findUserByName
      by_cases h : u.username = name
      · rw [ite_eq_left h]
        constructor
        · intro hnone
          cases hnone
        · intro hall
          exact absurd h (hall u (by simp))
      · rw [ite_eq_right h]
        rw [ih]
        constructor
        · intro hall v hv
          rcases List.mem_cons.mp hv with rfl | hv'
          · exact h
          · exact hall v hv'
        · intro hall v hv
          exact hall v (List.mem_cons.mpr (Or.inr hv))

def appendIfAbsent (ids : List Str) (gid : Str) : List Str :=
  if gid = [] ∨ gid ∈ ids then ids else ids ++ [gid]

def mergeSupp (ids : List Str) : List Str → List Str
  | [] => ids
  | g :: gs => mergeSupp (appendIfAbsent ids g) gs

def mergeGroupIds (base : List Str) (gid : Str) (supp : List Str) : List Str :=
  mergeSupp (appendIfAbsent base gid) supp

theorem merge_group_ids_spec (base : List Str) (gid : Str)
    (supp : List Str) :
    (∀ x : Str, x ∈ mergeGroupIds base gid supp ↔
      x ∈ base ∨ (gid ≠ [] ∧ x = gid) ∨
        ∃ g ∈ supp, g ≠ [] ∧ x = g) ∧
    (mergeGroupIds base gid supp).length ≤ base.length + 1 + supp.length := by
  have happ_mem : ∀ (ids : List Str) (g x : Str),
      x ∈ appendIfAbsent ids g ↔
        x ∈ ids ∨ (g ≠ [] ∧ x = g) := by
    intro ids g x
    unfold appendIfAbsent
    by_cases h : g = [] ∨ g ∈ ids
    · rw [ite_eq_left h]
      constructor
      · intro hx
        exact Or.inl hx
      · intro hx
        rcases hx with hm | ⟨hne, hxeq⟩
        · exact hm
        · subst hxeq
          rcases h with hempty | hmem
          · exact absurd hempty hne
          · exact hmem
    · rw [ite_eq_right h]
      rw [List.mem_append, List.mem_singleton]
      constructor
      · intro hx
        rcases hx with hm | heq
        · exact Or.inl hm
        · exact Or.inr ⟨fun hg => h (Or.inl hg), heq⟩
      · intro hx
        rcases hx with hm | ⟨hne, heq⟩
        · exact Or.inl hm
        · exact Or.inr heq
  have happ_len : ∀ (ids : List Str) (g : Str),
      (appendIfAbsent ids g).length ≤ ids.length + 1 := by
    intro ids g
    unfold appendIfAbsent
    by_cases h : g = [] ∨ g ∈ ids
    · rw [ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      rw [List.length_append]
      have hlen : ([g] : List Str).length = 1 := rfl
      omega
  have hmerge_mem : ∀ (supp : List Str) (ids : List Str) (x : Str),
      x ∈ mergeSupp ids supp ↔
        x ∈ ids ∨ ∃ g ∈ supp, g ≠ [] ∧ x = g := by
    intro supp
    induction supp with
    | nil =>
        intro ids x
        simp [mergeSupp]
    | cons g gs ih =>
        intro ids x
        unfold mergeSupp
        rw [ih, happ_mem]
        constructor
        · intro h
          rcases h with hleft | hs
          · rcases hleft with hm | hg
            · exact Or.inl hm
            · exact Or.inr ⟨g, by simp, hg.1, hg.2⟩
          · rcases hs with ⟨g', hmem, hne, hx⟩
            exact Or.inr ⟨g', List.mem_cons.mpr (Or.inr hmem), hne, hx⟩
        · intro h
          rcases h with hm | ⟨g', hmem, hne, hx⟩
          · exact Or.inl (Or.inl hm)
          · rcases List.mem_cons.mp hmem with rfl | htail
            · exact Or.inl (Or.inr ⟨hne, hx⟩)
            · exact Or.inr ⟨g', htail, hne, hx⟩
  have hmerge_len : ∀ (supp : List Str) (ids : List Str),
      (mergeSupp ids supp).length ≤ ids.length + supp.length := by
    intro supp
    induction supp with
    | nil =>
        intro ids
        simp [mergeSupp]
    | cons g gs ih =>
        intro ids
        unfold mergeSupp
        have h1 := ih (appendIfAbsent ids g)
        have h2 := happ_len ids g
        simp only [List.length_cons]
        omega
  constructor
  · intro x
    unfold mergeGroupIds
    rw [hmerge_mem, happ_mem]
    constructor
    · intro h
      rcases h with hleft | hs
      · rcases hleft with hm | hg
        · exact Or.inl hm
        · exact Or.inr (Or.inl hg)
      · exact Or.inr (Or.inr hs)
    · intro h
      rcases h with hm | hright
      · exact Or.inl (Or.inl hm)
      · rcases hright with hg | hs
        · exact Or.inl (Or.inr hg)
        · exact Or.inr hs
  · unfold mergeGroupIds
    have h1 := hmerge_len supp (appendIfAbsent base gid)
    have h2 := happ_len base gid
    omega

-- ===========================================================================
-- 6. flagx (`stdlib/platform/os/flagx.x`)
-- ===========================================================================

inductive ErrorHandling where
  | continueOnError
  | exitOnError
  | panicOnError
deriving DecidableEq, Repr

def handlingCode : ErrorHandling → Nat
  | .continueOnError => 0
  | .exitOnError => 1
  | .panicOnError => 2

def handlingOfCode (n : Nat) : Option ErrorHandling :=
  if n = 0 then some .continueOnError
  else if n = 1 then some .exitOnError
  else if n = 2 then some .panicOnError
  else none

def handlingLabel : ErrorHandling → Str
  | .continueOnError => lit "continue_on_error"
  | .exitOnError => lit "exit_on_error"
  | .panicOnError => lit "panic_on_error"

structure FlagSet where
  name : Str
  output : Int
  handling : ErrorHandling
  parsedFlag : Bool
  usageTag : Nat
deriving DecidableEq, Repr

def fsNew (name : Str) (handling : ErrorHandling) : FlagSet :=
  { name := name, output := 2, handling := handling,
    parsedFlag := false, usageTag := 0 }

def fsNewDefault (name : Str) : FlagSet :=
  fsNew name .continueOnError

def fsInit (fs : FlagSet) (name : Str) : FlagSet :=
  { fs with name := name, parsedFlag := false, handling := ErrorHandling.continueOnError }

def fsSetOutput (fs : FlagSet) (writer : Int) : FlagSet :=
  { fs with output := writer }

def fsSetParsed (fs : FlagSet) (value : Bool) : FlagSet :=
  { fs with parsedFlag := value }

def fsName (fs : FlagSet) : Str := fs.name
def fsOutput (fs : FlagSet) : Int := fs.output
def fsParsed (fs : FlagSet) : Bool := fs.parsedFlag
def fsHandling (fs : FlagSet) : ErrorHandling := fs.handling
def fsUsageTag (fs : FlagSet) : Nat := fs.usageTag

theorem flag_handling_decode (h : ErrorHandling) (n : Nat) (hn : 3 ≤ n) :
    handlingOfCode (handlingCode h) = some h ∧ handlingOfCode n = none := by
  constructor
  · cases h <;> decide
  · unfold handlingOfCode
    have h0 : n ≠ 0 := by omega
    have h1 : n ≠ 1 := by omega
    have h2 : n ≠ 2 := by omega
    rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2]

theorem flag_handling_label_injective (a b : ErrorHandling) :
    handlingLabel a = handlingLabel b ↔ a = b := by
  cases a <;> cases b <;> decide

theorem flag_fs_new_accessors (name : Str) (handling : ErrorHandling) :
    fsName (fsNew name handling) = name ∧
    fsOutput (fsNew name handling) = 2 ∧
    fsParsed (fsNew name handling) = false ∧
    fsHandling (fsNew name handling) = handling ∧
    fsUsageTag (fsNewDefault name) = 0 ∧
    fsHandling (fsNewDefault name) = ErrorHandling.continueOnError := by
  simp [fsName, fsOutput, fsParsed, fsHandling, fsUsageTag,
    fsNew, fsNewDefault]

theorem flag_fs_update_sequence (fs : FlagSet) (name : Str)
    (writer : Int) (value : Bool) :
    let s1 := fsSetParsed (fsSetOutput fs writer) value
    let s2 := fsInit s1 name
    fsName s1 = fs.name ∧ fsOutput s1 = writer ∧
    fsHandling s1 = fs.handling ∧ fsParsed s1 = value ∧
    fsUsageTag s1 = fs.usageTag ∧
    fsName s2 = name ∧ fsOutput s2 = writer ∧
    fsHandling s2 = ErrorHandling.continueOnError ∧ fsParsed s2 = false ∧
    fsUsageTag s2 = fs.usageTag := by
  simp [fsSetParsed, fsSetOutput, fsInit, fsName, fsOutput,
    fsHandling, fsParsed, fsUsageTag]

structure FlagValue where
  textValue : Str
  setterTag : Nat
deriving DecidableEq, Repr

structure FlagGetter where
  textValue : Str
  getterResult : Str
  getterTag : Nat
  setterTag : Nat
deriving DecidableEq, Repr

def valueSet (apply : Str → Res Unit) (v : FlagValue) (text : Str) :
    Res Unit × FlagValue :=
  match apply text with
  | Res.ok _ => (Res.ok (), { v with textValue := text })
  | Res.err k m => (Res.err k m, v)

def getterSet (apply : Str → Res Unit) (g : FlagGetter) (text : Str) :
    Res Unit × FlagGetter :=
  match apply text with
  | Res.ok _ => (Res.ok (), { g with textValue := text })
  | Res.err k m => (Res.err k m, g)

theorem flag_value_getter_set_tags (apply : Str → Res Unit)
    (v : FlagValue) (g : FlagGetter) (text : Str) :
    (∀ u, apply text = Res.ok u →
      (valueSet apply v text).1 = Res.ok () ∧
      (valueSet apply v text).2.textValue = text ∧
      (valueSet apply v text).2.setterTag = v.setterTag) ∧
    (∀ k m, apply text = Res.err k m →
      (valueSet apply v text).1 = Res.err k m ∧
      (valueSet apply v text).2 = v) ∧
    (∀ u, apply text = Res.ok u →
      (getterSet apply g text).1 = Res.ok () ∧
      (getterSet apply g text).2.textValue = text ∧
      (getterSet apply g text).2.getterTag = g.getterTag ∧
      (getterSet apply g text).2.getterResult = g.getterResult ∧
      (getterSet apply g text).2.setterTag = g.setterTag) ∧
    (∀ k m, apply text = Res.err k m →
      (getterSet apply g text).2 = g) := by
  constructor
  · intro u h
    simp [valueSet, h]
  constructor
  · intro k m h
    simp [valueSet, h]
  constructor
  · intro u h
    simp [getterSet, h]
  · intro k m h
    simp [getterSet, h]

structure FlagxGlobalState where
  parsedFlag : Bool
  usageConfigured : Bool
  usageTag : Nat
deriving DecidableEq, Repr

def flagxGlobalInitial : FlagxGlobalState :=
  { parsedFlag := false, usageConfigured := false, usageTag := 0 }

def globalSetParsed (st : FlagxGlobalState) (value : Bool) :
    FlagxGlobalState :=
  { st with parsedFlag := value }

def globalSetUsage (st : FlagxGlobalState) (tag : Nat) :
    FlagxGlobalState :=
  { st with usageTag := tag, usageConfigured := true }

def globalParsed (st : FlagxGlobalState) : Bool := st.parsedFlag
def globalUsage (st : FlagxGlobalState) : Nat := st.usageTag
def globalUsageConfigured (st : FlagxGlobalState) : Bool :=
  st.usageConfigured

theorem flag_global_state_laws (st : FlagxGlobalState) (value : Bool)
    (tag : Nat) :
    flagxGlobalInitial.parsedFlag = false ∧
    flagxGlobalInitial.usageConfigured = false ∧
    flagxGlobalInitial.usageTag = 0 ∧
    globalParsed (globalSetParsed st value) = value ∧
    globalUsage (globalSetUsage st tag) = tag ∧
    globalUsageConfigured (globalSetUsage st tag) = true ∧
    globalUsageConfigured
        (globalSetParsed (globalSetUsage st tag) value) = true ∧
    globalUsage (globalSetParsed (globalSetUsage st tag) value) = tag ∧
    globalSetUsage (globalSetParsed st value) tag =
      globalSetParsed (globalSetUsage st tag) value := by
  simp [flagxGlobalInitial, globalSetParsed, globalSetUsage,
    globalParsed, globalUsage, globalUsageConfigured]

-- ===========================================================================
-- 7. netfile (`stdlib/platform/net/netfile.x`)
-- ===========================================================================

inductive ConnPlan where
  | unix (network : Str) (recordConnected : Bool)
  | tcp
  | udp (connected : Bool)
  | ip (connected : Bool)
  | invalid
deriving DecidableEq, Repr

/-- Pure branch plan of `netfile_file_conn` before the runtime socket
    constructors.  `familyCode = 1` is the Unix address family (`is_unix`).
    Accepted `tcp`/`udp` conversions and rejected conversion errors are
    abstract boundaries noted in the ledger. -/
def planConn (socketType familyCode : Nat)
    (peerConnected : Bool) : ConnPlan :=
  if socketType = 1 then
    if familyCode = 1 then ConnPlan.unix (lit "unix") true
    else ConnPlan.tcp
  else if socketType = 5 then
    if familyCode = 1 then ConnPlan.unix (lit "unixpacket") true
    else ConnPlan.invalid
  else if socketType = 2 then
    if familyCode = 1 then ConnPlan.unix (lit "unixgram") peerConnected
    else ConnPlan.udp peerConnected
  else if socketType = 3 then
    if familyCode = 1 then ConnPlan.invalid
    else ConnPlan.ip peerConnected
  else ConnPlan.invalid

inductive ListenerPlan where
  | unix (label : Str)
  | tcp
  | invalid
deriving DecidableEq, Repr

/-- Pure branch plan of `netfile_file_listener`. -/
def planListener (socketType familyCode : Nat) : ListenerPlan :=
  if socketType = 1 ∨ socketType = 5 then
    if familyCode = 1 then
      if socketType = 5 then ListenerPlan.unix (lit "unixpacket")
      else ListenerPlan.unix (lit "unix")
    else if socketType = 1 then ListenerPlan.tcp
    else ListenerPlan.invalid
  else ListenerPlan.invalid

/-- Pure branch plan of `netfile_file_packet_conn`. -/
def planPacket (socketType familyCode : Nat)
    (peerConnected : Bool) : ConnPlan :=
  if socketType ≠ 2 then ConnPlan.invalid
  else if familyCode = 1 then ConnPlan.unix (lit "unixgram") peerConnected
  else ConnPlan.udp peerConnected

structure UnixAddrM where
  name : Str
  net : Str
deriving DecidableEq, Repr

def remoteUnixAddr (connected : Bool) (peer : Option Str)
    (network : Str) : UnixAddrM :=
  match connected, peer with
  | true, some path => { name := path, net := network }
  | _, _ => { name := [], net := network }

/-- Explicit close count on a post-duplicate pre-construction failure:
    the source calls `netconn.socket_close(fd)` once when type or local
    address lookup fails, and not on success or before duplication. -/
def cleanupCount (dupDone ok : Bool) : Nat :=
  if dupDone && (!ok) then 1 else 0

theorem netfile_conn_plan_stream (familyCode : Nat) (peer : Bool) :
    planConn 1 1 peer = ConnPlan.unix (lit "unix") true ∧
    (familyCode ≠ 1 → planConn 1 familyCode peer = ConnPlan.tcp) := by
  constructor
  · simp [planConn]
  · intro h
    simp [planConn, h]

theorem netfile_conn_plan_seqpacket (familyCode : Nat) (peer : Bool) :
    planConn 5 1 peer = ConnPlan.unix (lit "unixpacket") true ∧
    (familyCode ≠ 1 → planConn 5 familyCode peer = ConnPlan.invalid) := by
  constructor
  · simp [planConn]
  · intro h
    simp [planConn, h]

theorem netfile_conn_plan_datagram (familyCode : Nat) (peer : Bool) :
    planConn 2 1 peer = ConnPlan.unix (lit "unixgram") peer ∧
    (familyCode ≠ 1 → planConn 2 familyCode peer = ConnPlan.udp peer) := by
  constructor
  · simp [planConn]
  · intro h
    simp [planConn, h]

theorem netfile_conn_plan_raw_and_unknown (peer : Bool) :
    planConn 3 2 peer = ConnPlan.ip peer ∧
    planConn 3 1 peer = ConnPlan.invalid ∧
    planConn 0 1 peer = ConnPlan.invalid ∧
    planConn 4 2 peer = ConnPlan.invalid ∧
    (∀ socketType familyCode : Nat,
      socketType ≠ 1 → socketType ≠ 2 → socketType ≠ 3 →
      socketType ≠ 5 → planConn socketType familyCode peer =
        ConnPlan.invalid) := by
  constructor
  · simp [planConn]
  constructor
  · simp [planConn]
  constructor
  · simp [planConn]
  constructor
  · simp [planConn]
  · intro socketType familyCode h1 h2 h3 h5
    simp [planConn, h1, h2, h3, h5]

theorem netfile_listener_packet_plan :
    planListener 1 1 = ListenerPlan.unix (lit "unix") ∧
    planListener 5 1 = ListenerPlan.unix (lit "unixpacket") ∧
    planListener 1 2 = ListenerPlan.tcp ∧
    planListener 5 2 = ListenerPlan.invalid ∧
    planListener 2 1 = ListenerPlan.invalid ∧
    (∀ familyCode : Nat, ∀ peer : Bool,
      planPacket 2 1 peer = ConnPlan.unix (lit "unixgram") peer ∧
      (familyCode ≠ 1 →
        planPacket 2 familyCode peer = ConnPlan.udp peer) ∧
      planPacket 1 1 peer = ConnPlan.invalid ∧
      planPacket 3 2 peer = ConnPlan.invalid) := by
  constructor
  · simp [planListener]
  constructor
  · simp [planListener]
  constructor
  · simp [planListener]
  constructor
  · simp [planListener]
  constructor
  · simp [planListener]
  · intro familyCode peer
    constructor
    · simp [planPacket]
    constructor
    · intro h
      simp [planPacket, h]
    constructor
    · simp [planPacket]
    · simp [planPacket]

theorem netfile_unix_remote_and_cleanup :
    (∀ (path network : Str),
      remoteUnixAddr true (some path) network =
        { name := path, net := network }) ∧
    (∀ network : Str,
      remoteUnixAddr false (some (lit "/x")) network =
        { name := [], net := network } ∧
      remoteUnixAddr true none network = { name := [], net := network } ∧
      remoteUnixAddr false none network = { name := [], net := network }) ∧
    (∀ dupDone : Bool, cleanupCount dupDone true = 0) ∧
    (∀ ok : Bool, cleanupCount true ok = if ok then 0 else 1) ∧
    (∀ ok : Bool, cleanupCount false ok = 0) := by
  constructor
  · intro path network
    simp [remoteUnixAddr]
  constructor
  · intro network
    simp [remoteUnixAddr]
  constructor
  · intro dupDone
    cases dupDone <;> simp [cleanupCount]
  constructor
  · intro ok
    cases ok <;> simp [cleanupCount]
  · intro ok
    cases ok <;> simp [cleanupCount]

-- ===========================================================================
-- 8. netif (`stdlib/platform/net/netif.x`)
-- ===========================================================================

def isDigitNat (c : Nat) : Bool := 48 ≤ c && c ≤ 57

def parseDecAux (acc : Nat) : Str → Option Nat
  | [] => some acc
  | c :: cs =>
      if isDigitNat c then parseDecAux (acc * 10 + (c - 48)) cs
      else none

def parseIntOpt : Str → Option Int
  | [] => none
  | c :: cs =>
      if c = cMinus then
        match parseDecAux 0 cs with
        | some n => some (-(n : Int))
        | none => none
      else if c = cPlus then
        match parseDecAux 0 cs with
        | some n => some (n : Int)
        | none => none
      else
        match parseDecAux 0 (c :: cs) with
        | some n => some (n : Int)
        | none => none

def parseIntDefault (s : Str) : Int := (parseIntOpt s).getD 0

structure NetifEntry where
  name : Str
  index : Int
  flags : Int
  family : Str
  addrText : Str
  maskText : Str
  bcastText : Str
  macText : Str
  mtu : Int
deriving DecidableEq, Repr

/-- `netif_fetch_entries` line parser: a line needs at least nine `|`
    separated fields; failed integer parses default to zero and the family
    string is lowercased. -/
def netifEntryFromParts : List Str → Option NetifEntry
  | name :: idxS :: flagsS :: fam :: addr :: mask :: bcast :: mac ::
      mtuS :: _ =>
      some
        { name := name, index := parseIntDefault idxS,
          flags := parseIntDefault flagsS, family := lowerStr fam,
          addrText := addr, maskText := mask, bcastText := bcast,
          macText := mac, mtu := parseIntDefault mtuS }
  | _ => none

def selectIfacesAux (seen : List Int) : List NetifEntry → List NetifEntry
  | [] => []
  | e :: es =>
      if e.family = lit "multicast" ∨ e.index ∈ seen then
        selectIfacesAux seen es
      else
        e :: selectIfacesAux (e.index :: seen) es

def selectIfaces (entries : List NetifEntry) : List NetifEntry :=
  selectIfacesAux [] entries

structure InterfaceRec where
  name : Str
  flags : Int
  index : Int
  mtu : Int
  hardwareAddr : Str
deriving DecidableEq, Repr

def interfaceFromEntry (lookupMtu : Str → Int → Int)
    (normMac : Str → Str) (e : NetifEntry) : InterfaceRec :=
  { name := e.name, flags := e.flags, index := e.index,
    mtu := if e.mtu ≤ 0 then lookupMtu e.name e.index else e.mtu,
    hardwareAddr := normMac e.macText }

def maskFromText (parse : Str → Option (List Nat)) (text : Str) :
    List Nat :=
  match parse text with
  | some octets => octets
  | none => []

structure IPVal where
  text : Str
deriving DecidableEq, Repr

structure IfaceAddrRec where
  networkName : Str
  text : Str
  ip : IPVal
  mask : List Nat
deriving DecidableEq, Repr

def entryToAddr (parseIp : Str → Option IPVal)
    (maskOf : Str → List Nat) (onesOf : List Nat → Int)
    (e : NetifEntry) : Option IfaceAddrRec :=
  if lowerStr e.family ≠ lit "ipv4" ∧
      lowerStr e.family ≠ lit "ipv6" then none
  else
    match parseIp e.addrText with
    | none => none
    | some ip =>
        some
          { networkName := lit "ip+net",
            text := ip.text ++ [cSlash] ++
              intToStr (onesOf (maskOf e.maskText)),
            ip := ip, mask := maskOf e.maskText }

theorem netif_entry_from_parts_accept (name idxS flagsS fam addr mask bcast mac
    mtuS : Str) (rest : List Str) :
    netifEntryFromParts
      (name :: idxS :: flagsS :: fam :: addr :: mask :: bcast :: mac ::
        mtuS :: rest) =
      some
        { name := name, index := parseIntDefault idxS,
          flags := parseIntDefault flagsS, family := lowerStr fam,
          addrText := addr, maskText := mask, bcastText := bcast,
          macText := mac, mtu := parseIntDefault mtuS } := rfl

theorem netif_entry_parts_reject_and_parse_defaults :
    (∀ parts : List Str, parts.length < 9 →
      netifEntryFromParts parts = none) ∧
    (∀ s : Str,
      (parseIntOpt s = none → parseIntDefault s = 0) ∧
      (∀ n : Int, parseIntOpt s = some n →
        parseIntDefault s = n)) ∧
    parseIntDefault (lit "42") = 42 ∧
    parseIntDefault (lit "-7") = -7 ∧
    parseIntDefault (lit "not-a-number") = 0 := by
  have hshort : ∀ parts : List Str, parts.length < 9 →
      netifEntryFromParts parts = none := by
    intro parts hp
    match parts, hp with
    | [], _ => rfl
    | [_], _ => rfl
    | [_, _], _ => rfl
    | [_, _, _], _ => rfl
    | [_, _, _, _], _ => rfl
    | [_, _, _, _, _], _ => rfl
    | [_, _, _, _, _, _], _ => rfl
    | [_, _, _, _, _, _, _], _ => rfl
    | [_, _, _, _, _, _, _, _], _ => rfl
    | _ :: _ :: _ :: _ :: _ :: _ :: _ :: _ :: _ :: _, hp =>
        exfalso
        simp [List.length_cons] at hp
        omega
  refine ⟨hshort, ?_, ?_, ?_, ?_⟩
  · intro s
    constructor
    · intro h
      unfold parseIntDefault
      rw [h]
      rfl
    · intro n h
      unfold parseIntDefault
      rw [h]
      rfl
  · decide
  · decide
  · decide

theorem netif_select_ifaces_spec (entries : List NetifEntry) :
    (∀ e ∈ selectIfaces entries,
      e ∈ entries ∧ e.family ≠ lit "multicast") ∧
    (∀ idx : Int,
      (∃ e ∈ entries, e.family ≠ lit "multicast" ∧ e.index = idx) →
      ∃ e' ∈ selectIfaces entries, e'.index = idx) ∧
    List.Nodup ((selectIfaces entries).map
      (fun e : NetifEntry => e.index)) := by
  have hsnd : ∀ (es : List NetifEntry) (seen : List Int),
      ∀ e : NetifEntry, e ∈ selectIfacesAux seen es →
        e ∈ es ∧ e.family ≠ lit "multicast" := by
    intro es
    induction es with
    | nil =>
        intro seen e he
        simp [selectIfacesAux] at he
    | cons x xs ih =>
        intro seen e he
        unfold selectIfacesAux at he
        by_cases hc : x.family = lit "multicast" ∨ x.index ∈ seen
        · rw [ite_eq_left hc] at he
          have hx := ih seen e he
          exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
        · rw [ite_eq_right hc] at he
          rcases List.mem_cons.mp he with rfl | htail
          · exact ⟨List.mem_cons.mpr (Or.inl rfl),
              fun hm => hc (Or.inl hm)⟩
          · have hx := ih (x.index :: seen) e htail
            exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
  have hcomp : ∀ (es : List NetifEntry) (seen : List Int) (idx : Int),
      idx ∉ seen →
      (∃ e ∈ es, e.family ≠ lit "multicast" ∧ e.index = idx) →
      ∃ e' ∈ selectIfacesAux seen es, e'.index = idx := by
    intro es
    induction es with
    | nil =>
        intro seen idx _ hex
        rcases hex with ⟨e, he, _⟩
        simp at he
    | cons x xs ih =>
        intro seen idx hnotseen hex
        rcases hex with ⟨e, he, hfam, hidx⟩
        unfold selectIfacesAux
        by_cases hc : x.family = lit "multicast" ∨ x.index ∈ seen
        · rw [ite_eq_left hc]
          have hex' : ∃ e ∈ xs,
              e.family ≠ lit "multicast" ∧ e.index = idx := by
            rcases List.mem_cons.mp he with rfl | htail
            · exfalso
              rcases hc with hm | hmem
              · exact hfam hm
              · rw [hidx] at hmem
                exact hnotseen hmem
            · exact ⟨e, htail, hfam, hidx⟩
          exact ih seen idx hnotseen hex'
        · rw [ite_eq_right hc]
          by_cases hxi : x.index = idx
          · exact ⟨x, List.mem_cons.mpr (Or.inl rfl), hxi⟩
          · have hnotseen' : idx ∉ x.index :: seen := by
              intro hm
              rcases List.mem_cons.mp hm with heq | htail
              · exact hxi heq.symm
              · exact hnotseen htail
            have hex' : ∃ e ∈ xs,
                e.family ≠ lit "multicast" ∧ e.index = idx := by
              rcases List.mem_cons.mp he with rfl | htail
              · exact absurd hidx hxi
              · exact ⟨e, htail, hfam, hidx⟩
            rcases ih (x.index :: seen) idx hnotseen' hex' with
              ⟨e', he'mem, he'idx⟩
            exact ⟨e', List.mem_cons.mpr (Or.inr he'mem), he'idx⟩
  have hnotin : ∀ (es : List NetifEntry) (seen : List Int),
      ∀ e : NetifEntry, e ∈ selectIfacesAux seen es →
        e.index ∉ seen := by
    intro es
    induction es with
    | nil =>
        intro seen e he
        simp [selectIfacesAux] at he
    | cons x xs ih =>
        intro seen e he
        unfold selectIfacesAux at he
        by_cases hc : x.family = lit "multicast" ∨ x.index ∈ seen
        · rw [ite_eq_left hc] at he
          exact ih seen e he
        · rw [ite_eq_right hc] at he
          rcases List.mem_cons.mp he with rfl | htail
          · intro hm
            exact hc (Or.inr hm)
          · have h1 := ih (x.index :: seen) e htail
            intro hm
            exact h1 (List.mem_cons.mpr (Or.inr hm))
  have hnod : ∀ (es : List NetifEntry) (seen : List Int),
      List.Nodup ((selectIfacesAux seen es).map
        (fun e : NetifEntry => e.index)) := by
    intro es
    induction es with
    | nil =>
        intro seen
        simp [selectIfacesAux]
    | cons x xs ih =>
        intro seen
        unfold selectIfacesAux
        by_cases hc : x.family = lit "multicast" ∨ x.index ∈ seen
        · rw [ite_eq_left hc]
          exact ih seen
        · rw [ite_eq_right hc]
          simp only [List.map_cons]
          rw [List.nodup_cons]
          constructor
          · intro hmem
            rcases List.mem_map.mp hmem with ⟨e, he, hidx⟩
            have hni := hnotin xs (x.index :: seen) e he
            exact hni (List.mem_cons.mpr (Or.inl hidx))
          · exact ih (x.index :: seen)
  refine ⟨?_, ?_, ?_⟩
  · intro e he
    exact hsnd entries [] e he
  · intro idx hex
    exact hcomp entries [] idx (by simp) hex
  · exact hnod entries []

theorem netif_interface_from_entry_spec (lookupMtu : Str → Int → Int)
    (normMac : Str → Str) (e : NetifEntry) :
    (interfaceFromEntry lookupMtu normMac e).name = e.name ∧
    (interfaceFromEntry lookupMtu normMac e).flags = e.flags ∧
    (interfaceFromEntry lookupMtu normMac e).index = e.index ∧
    (interfaceFromEntry lookupMtu normMac e).hardwareAddr =
      normMac e.macText ∧
    (e.mtu > 0 →
      (interfaceFromEntry lookupMtu normMac e).mtu = e.mtu) ∧
    (e.mtu ≤ 0 →
      (interfaceFromEntry lookupMtu normMac e).mtu =
        lookupMtu e.name e.index) := by
  refine ⟨rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro hpos
    have hnot : ¬ (e.mtu ≤ 0) := by omega
    unfold interfaceFromEntry
    rw [ite_eq_right hnot]
  · intro hle
    unfold interfaceFromEntry
    rw [ite_eq_left hle]

theorem netif_mask_from_text_spec
    (parse : Str → Option (List Nat)) (text : Str) :
    (parse text = none → maskFromText parse text = []) ∧
    (∀ octets : List Nat, parse text = some octets →
      maskFromText parse text = octets) ∧
    (∀ octets : List Nat,
      maskFromText (fun _ => some octets) (lit "255.255.0.0") = octets) := by
  constructor
  · intro h
    simp [maskFromText, h]
  constructor
  · intro octets h
    simp [maskFromText, h]
  · intro octets
    rfl

theorem netif_entry_to_addr_spec (parseIp : Str → Option IPVal)
    (maskOf : Str → List Nat) (onesOf : List Nat → Int)
    (e : NetifEntry) :
    ((lowerStr e.family ≠ lit "ipv4" ∧
        lowerStr e.family ≠ lit "ipv6") →
      entryToAddr parseIp maskOf onesOf e = none) ∧
    ((lowerStr e.family = lit "ipv4" ∨
        lowerStr e.family = lit "ipv6") →
      parseIp e.addrText = none →
      entryToAddr parseIp maskOf onesOf e = none) ∧
    (∀ ip : IPVal,
      (lowerStr e.family = lit "ipv4" ∨
          lowerStr e.family = lit "ipv6") →
      parseIp e.addrText = some ip →
      entryToAddr parseIp maskOf onesOf e =
        some
          { networkName := lit "ip+net",
            text := ip.text ++ [cSlash] ++
              intToStr (onesOf (maskOf e.maskText)),
            ip := ip, mask := maskOf e.maskText }) := by
  have hbad : (lowerStr e.family = lit "ipv4" ∨
      lowerStr e.family = lit "ipv6") →
      ¬ (lowerStr e.family ≠ lit "ipv4" ∧
        lowerStr e.family ≠ lit "ipv6") := by
    intro hfam hne
    rcases hfam with h4 | h6
    · exact hne.1 h4
    · exact hne.2 h6
  constructor
  · intro hne
    unfold entryToAddr
    rw [ite_eq_left hne]
  constructor
  · intro hfam hparse
    unfold entryToAddr
    rw [ite_eq_right (hbad hfam)]
    simp [hparse]
  · intro ip hfam hparse
    unfold entryToAddr
    rw [ite_eq_right (hbad hfam)]
    simp [hparse]
