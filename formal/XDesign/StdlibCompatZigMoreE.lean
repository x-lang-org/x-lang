/-
  XDesign.Stdlib.CompatZigMoreE
  -----------------------------
  Lean 4 models and machine-checked contracts for pure helpers in eleven
  `stdlib/ext/compat-zig/` modules:

    * `zigmathapi.x`   — checked integer/float utility helpers
    * `zigvalgrind.x`  — Valgrind client-request enumeration and fallbacks
    * `zlzmaalg.x`     — LZMA header/init parameters and state transitions
    * `zigwinapi.x`    — Win32 constants, console/rename/pipe helpers, errors
    * `zigzig3.x`      — Zig compiler helper tables, LCG tokens, libc config
    * `zigposixapi.x`  — POSIX syscall-number guards and error constructors
    * `zstdalg.x`      — Zstandard algorithm parameters, FSE update, Huffman check
    * `zigmemapi.x`    — allocation, max-index scan and equality/filter helpers
    * `zprocess2.x`    — argument iterator state and environment/error contracts
    * `zigsrc.x`       — primitive-name tables, uint parsing, escapes, hex
    * `zigcryptoapi.x` — certificate accessors, zeroing, OID parts parsing

  Conventions
  * Strings and bytes are `List Nat` of character/byte code units, matching
    X's character-as-integer view.  `S "..."` encodes ASCII string literals.
  * X `integer` is Lean `Int`; nonnegative indices/counts/masks use `Nat`.
  * X `Result<T, Error>` shapes use the local `XRes` inductive.
  * Mutable records/loops are modelled functionally.
  * Existing proofs in `StdlibZigAlg.lean`, `StdlibZigDecl1.lean`, and
    `StdlibZigDecl2.lean` cover overlapping parts of these modules; this
    standalone file adds complementary contracts rather than restating them.
  * Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
    no custom axioms, no `native_decide`, no `List.set` or `split_ifs`.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreE

/-! ## Shared helpers -/

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- ASCII/Unicode code-unit list of a Lean string literal. -/
def S (s : String) : Str := s.toList.map Char.toNat

/-- Safe list lookup with an `Int` index: negative or out-of-range yields none. -/
def atI {α : Type} (xs : List α) (i : Int) : Option α :=
  if i < 0 then none else xs[i.toNat]?

theorem atI_of_nonneg {α : Type} (xs : List α) (i : Int) (h : 0 ≤ i) :
    atI xs i = xs[i.toNat]? := by
  unfold atI
  have hneg : ¬ i < 0 := by omega
  rw [ite_eq_right hneg]

/-- Decimal rendering of a natural number as code units. -/
def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

/-- Decimal rendering of an integer as code units. -/
def decInt (n : Int) : Str := (toString n).toList.map Char.toNat

/-- Result wrapper carrying either a payload or an error message list. -/
inductive XRes (α : Type) where
  | ok : α → XRes α
  | err : Str → XRes α

/-! ## zigmathapi — checked integer/ordered helpers -/

def mathAbs (x : Int) : Int := if x < 0 then -x else x

def mathApproxEqAbs (a b tol : Int) : Bool :=
  decide (mathAbs (a - b) ≤ tol)

theorem mathApproxEqAbs_iff (a b tol : Int) :
    mathApproxEqAbs a b tol = true ↔ mathAbs (a - b) ≤ tol := by
  unfold mathApproxEqAbs
  simp

def mathApproxEqRel (a b tol : Int) : Bool :=
  if max (mathAbs a) (mathAbs b) = 0 then true
  else decide (mathAbs (a - b) ≤ tol * max (mathAbs a) (mathAbs b))

theorem mathApproxEqRel_spec (a b tol : Int) :
    ((a = 0 ∧ b = 0) → mathApproxEqRel a b tol = true) ∧
    (max (mathAbs a) (mathAbs b) ≠ 0 →
      (mathApproxEqRel a b tol = true ↔
        mathAbs (a - b) ≤ tol * max (mathAbs a) (mathAbs b))) := by
  constructor
  · intro h
    rcases h with ⟨ha, hb⟩
    subst ha
    subst hb
    unfold mathApproxEqRel mathAbs
    simp
  · intro hn
    unfold mathApproxEqRel
    rw [ite_eq_right hn]
    simp

def mathLerp (a b t : Int) : Int := a + (b - a) * t

theorem mathLerp_endpoints (a b : Int) :
    mathLerp a b 0 = a ∧ mathLerp a b 1 = b := by
  constructor <;> unfold mathLerp <;> omega

def mathGcdAux : Nat → Nat → Nat → Nat
  | 0, x, _ => x
  | f + 1, x, y => if y = 0 then x else mathGcdAux f y (x % y)

def mathGcd (a b : Nat) : Nat := mathGcdAux (a + b + 1) a b

theorem mathGcd_laws (a b : Nat) :
    mathGcd 0 b = b ∧ mathGcd a 0 = a ∧ mathGcd a 1 = 1 := by
  refine ⟨?_, ?_, ?_⟩
  · unfold mathGcd
    cases b with
    | zero => simp [mathGcdAux]
    | succ b' => simp [mathGcdAux]
  · unfold mathGcd
    simp [mathGcdAux]
  · unfold mathGcd
    have hmod : a % 1 = 0 := Nat.mod_one a
    simp [mathGcdAux, hmod]

def mathLcm (a b : Nat) : Nat :=
  if a = 0 ∨ b = 0 then 0 else (a / mathGcd a b) * b

theorem mathLcm_laws (a b : Nat) :
    mathLcm 0 b = 0 ∧ mathLcm a 0 = 0 ∧ mathLcm a 1 = a := by
  refine ⟨?_, ?_, ?_⟩
  · simp [mathLcm]
  · simp [mathLcm]
  · unfold mathLcm
    by_cases ha : a = 0
    · simp [ha]
    · have hg : mathGcd a 1 = 1 := (mathGcd_laws a 1).2.2
      simp [ha, hg]

def mathOrder (a b : Int) : Int :=
  if a < b then -1 else if b < a then 1 else 0

def mathOrderInvert (o : Int) : Int := -o

def mathOrderDiffer (a b : Int) : Bool :=
  decide (mathOrder a b ≠ 0)

def mathSign (x : Int) : Int :=
  if 0 < x then 1 else if x < 0 then -1 else 0

def mathCompare (a b : Int) : Str :=
  if a < b then S "lt" else if b < a then S "gt" else S "eq"

theorem mathOrder_sign_laws (a b : Int) :
    (a < b → mathOrder a b = -1) ∧
    (b < a → mathOrder a b = 1) ∧
    (a = b → mathOrder a b = 0) ∧
    (mathOrderDiffer a b = true ↔ a ≠ b) ∧
    mathOrderInvert (mathOrder a b) = - mathOrder a b ∧
    (0 < a → mathSign a = 1) ∧
    (a < 0 → mathSign a = -1) ∧
    (a = 0 → mathSign a = 0) ∧
    (a < b → mathCompare a b = S "lt") ∧
    (b < a → mathCompare a b = S "gt") ∧
    (a = b → mathCompare a b = S "eq") := by
  have hord0 : (mathOrder a b = 0 ↔ a = b) := by
    unfold mathOrder
    by_cases h1 : a < b
    · have hne : a ≠ b := by omega
      simp [h1, hne]
    · by_cases h2 : b < a
      · have hne : a ≠ b := by omega
        simp [h1, h2, hne]
      · have heq : a = b := by omega
        simp [heq]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold mathOrder
    rw [ite_eq_left h]
  · intro h
    unfold mathOrder
    have h1 : ¬ a < b := by omega
    rw [ite_eq_right h1, ite_eq_left h]
  · intro h
    unfold mathOrder
    have h1 : ¬ a < b := by omega
    have h2 : ¬ b < a := by omega
    rw [ite_eq_right h1, ite_eq_right h2]
  · unfold mathOrderDiffer
    rw [decide_eq_true_eq]
    constructor
    · intro h hEq
      exact h (hord0.mpr hEq)
    · intro hne h0
      exact hne (hord0.mp h0)
  · rfl
  · intro h
    unfold mathSign
    rw [ite_eq_left h]
  · intro h
    unfold mathSign
    have h1 : ¬ 0 < a := by omega
    rw [ite_eq_right h1, ite_eq_left h]
  · intro h
    unfold mathSign
    have h1 : ¬ 0 < a := by omega
    have h2 : ¬ a < 0 := by omega
    rw [ite_eq_right h1, ite_eq_right h2]
  · intro h
    unfold mathCompare
    rw [ite_eq_left h]
  · intro h
    unfold mathCompare
    have h1 : ¬ a < b := by omega
    rw [ite_eq_right h1, ite_eq_left h]
  · intro h
    unfold mathCompare
    have h1 : ¬ a < b := by omega
    have h2 : ¬ b < a := by omega
    rw [ite_eq_right h1, ite_eq_right h2]

/-! ## zigvalgrind — request enumeration, tool tags and zero fallbacks -/

inductive VgRequest where
  | running_on_valgrind | discard_translations | client_call0 | client_call1
  | client_call2 | client_call3 | count_errors | gdb_monitor_command
  | malloclike_block | resizeinplace_block | freelike_block | create_mempool
  | destroy_mempool | mempool_alloc | mempool_free | mempool_trim
  | move_mempool | mempool_change | mempool_exists | printf_request
  | printf_backtrace | stack_register | stack_deregister | stack_change
  | map_ip_to_srcloc | change_err_disablement | inner_threads
  deriving DecidableEq

def vgRequestNames : List Str :=
  [S "running_on_valgrind", S "discard_translations", S "client_call0",
   S "client_call1", S "client_call2", S "client_call3", S "count_errors",
   S "gdb_monitor_command", S "malloclike_block", S "resizeinplace_block",
   S "freelike_block", S "create_mempool", S "destroy_mempool",
   S "mempool_alloc", S "mempool_free", S "mempool_trim",
   S "move_mempool", S "mempool_change", S "mempool_exists",
   S "printf_request", S "printf_backtrace", S "stack_register",
   S "stack_deregister", S "stack_change", S "map_ip_to_srcloc",
   S "change_err_disablement", S "inner_threads"]

def vgRequestIndex : VgRequest → Nat
  | .running_on_valgrind => 0
  | .discard_translations => 1
  | .client_call0 => 2
  | .client_call1 => 3
  | .client_call2 => 4
  | .client_call3 => 5
  | .count_errors => 6
  | .gdb_monitor_command => 7
  | .malloclike_block => 8
  | .resizeinplace_block => 9
  | .freelike_block => 10
  | .create_mempool => 11
  | .destroy_mempool => 12
  | .mempool_alloc => 13
  | .mempool_free => 14
  | .mempool_trim => 15
  | .move_mempool => 16
  | .mempool_change => 17
  | .mempool_exists => 18
  | .printf_request => 19
  | .printf_backtrace => 20
  | .stack_register => 21
  | .stack_deregister => 22
  | .stack_change => 23
  | .map_ip_to_srcloc => 24
  | .change_err_disablement => 25
  | .inner_threads => 26

theorem vgRequestTable_spec :
    vgRequestNames.length = 27 ∧
    vgRequestNames.Nodup ∧
    vgRequestNames[0]? = some (S "running_on_valgrind") ∧
    vgRequestNames[26]? = some (S "inner_threads") ∧
    vgRequestIndex .running_on_valgrind = 0 ∧
    vgRequestIndex .inner_threads = 26 := by
  decide

def vgMempoolAutoFree : Nat := 1
def vgMempoolMetaPool : Nat := 2

theorem vgMempoolFlags_spec :
    vgMempoolAutoFree = 1 ∧ vgMempoolMetaPool = 2 ∧
    vgMempoolAutoFree ≠ vgMempoolMetaPool ∧
    (vgMempoolAutoFree ||| vgMempoolMetaPool) = 3 := by
  decide

def vgToolBase : Str → Nat
  | [] => 0
  | [c] => (c &&& 255) <<< 24
  | c :: d :: _ => ((c &&& 255) <<< 24) ||| ((d &&& 255) <<< 16)

theorem vgToolBase_formula (c d : Nat) (rest : Str) :
    vgToolBase [] = 0 ∧
    vgToolBase [c] = ((c &&& 255) <<< 24) ∧
    vgToolBase (c :: d :: rest) =
      (((c &&& 255) <<< 24) ||| ((d &&& 255) <<< 16)) ∧
    vgToolBase (c :: d :: rest) = vgToolBase [c, d] := by
  exact ⟨rfl, rfl, rfl, rfl⟩

def vgIsTool (base : Str) (code : Nat) : Bool :=
  vgToolBase base == (code &&& 4294901760)

theorem vgIsTool_iff (base : Str) (code : Nat) :
    vgIsTool base code = true ↔
      vgToolBase base = (code &&& 4294901760) := by
  unfold vgIsTool
  simp

def vgDoClientRequestCore (defaultValue _request _a1 _a2 _a3 _a4 _a5 : Int) : Int :=
  defaultValue

def vgRunningOnValgrind : Int := 0
def vgCountErrors : Int := 0
def vgDiscardTranslations (_ : List Int) : Int := 0
def vgInnerThreads (_ : List Int) : Int := 0
def vgMemcheckGetVbits (_ : List Int) : Int := 0
def vgCallgrindDumpStats (_ : List Int) : Int := 0
def vgDoClientRequest (defaultValue request a1 a2 a3 a4 a5 : Int) : Int :=
  vgDoClientRequestCore defaultValue request a1 a2 a3 a4 a5

theorem vgFallbackRequest_contract :
    vgRunningOnValgrind = 0 ∧ vgCountErrors = 0 ∧
    (∀ a, vgDiscardTranslations a = 0) ∧
    (∀ a, vgInnerThreads a = 0) ∧
    (∀ a, vgMemcheckGetVbits a = 0) ∧
    (∀ a, vgCallgrindDumpStats a = 0) ∧
    (∀ d r a1 a2 a3 a4 a5,
      vgDoClientRequest d r a1 a2 a3 a4 a5 = d) := by
  refine ⟨rfl, rfl, ?_, ?_, ?_, ?_, ?_⟩
  all_goals (intros; rfl)

/-! ## zlzmaalg — init tables, reset, state transitions and lengths -/

structure LzmaInitTables where
  literalRows : Nat
  literalCols : Nat
  posSlotLen : Nat
  alignLen : Nat
  posDecodersLen : Nat
  isMatchLen : Nat
  isRepLen : Nat
  isRepG0Len : Nat
  isRepG1Len : Nat
  isRepG2Len : Nat
  isRep0LongLen : Nat
  lowLen : Nat
  midLen : Nat
  highLen : Nat
  state : Nat
  reps : List Nat
  deriving DecidableEq

def lzmaDecodeInitTables (lc lp pb : Nat) : Option LzmaInitTables :=
  if lc ≤ 8 ∧ lp ≤ 4 ∧ pb ≤ 4 then
    some ⟨(1 <<< (lc + lp)) * 768, 768, 256, 16, 115, 192, 12, 12, 12, 12,
      192, 128, 128, 256, 0, [0, 0, 0, 0]⟩
  else none

theorem lzmaDecodeInitTableSizes (lc lp pb : Nat) :
    (lc ≤ 8 ∧ lp ≤ 4 ∧ pb ≤ 4 →
      ∃ t, lzmaDecodeInitTables lc lp pb = some t ∧
        t.literalRows = (1 <<< (lc + lp)) * 768 ∧ t.literalCols = 768 ∧
        t.posSlotLen = 256 ∧ t.alignLen = 16 ∧
        t.posDecodersLen = 115 ∧ t.isMatchLen = 192 ∧
        t.isRepLen = 12 ∧ t.isRepG0Len = 12 ∧ t.isRepG1Len = 12 ∧
        t.isRepG2Len = 12 ∧ t.isRep0LongLen = 192 ∧
        t.lowLen = 128 ∧ t.midLen = 128 ∧ t.highLen = 256 ∧
        t.state = 0 ∧ t.reps = [0, 0, 0, 0]) ∧
    (¬ (lc ≤ 8 ∧ lp ≤ 4 ∧ pb ≤ 4) →
      lzmaDecodeInitTables lc lp pb = none) := by
  constructor
  · intro h
    unfold lzmaDecodeInitTables
    rw [ite_eq_left h]
    exact ⟨_, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
      rfl, rfl, rfl, rfl, rfl, rfl⟩
  · intro h
    unfold lzmaDecodeInitTables
    rw [ite_eq_right h]

def lzmaResetLit (oldCols oldLc oldLp lc lp pb : Nat)
    (oldData : List Nat) : Option (List Nat × Nat) :=
  if lc ≤ 8 ∧ lp ≤ 4 ∧ pb ≤ 4 then
    if oldLc + oldLp ≠ lc + lp then
      some (List.replicate ((1 <<< (lc + lp)) * 768) 1024, 768)
    else
      some (oldData.map (fun _ => 1024), oldCols)
  else none

theorem lzmaResetLit_spec (oldCols oldLc oldLp lc lp pb : Nat)
    (oldData : List Nat) :
    (lc ≤ 8 ∧ lp ≤ 4 ∧ pb ≤ 4 ∧ oldLc + oldLp ≠ lc + lp →
      lzmaResetLit oldCols oldLc oldLp lc lp pb oldData =
        some (List.replicate ((1 <<< (lc + lp)) * 768) 1024, 768)) ∧
    (lc ≤ 8 ∧ lp ≤ 4 ∧ pb ≤ 4 ∧ oldLc + oldLp = lc + lp →
      ∃ d, lzmaResetLit oldCols oldLc oldLp lc lp pb oldData =
          some (d, oldCols) ∧
        d.length = oldData.length ∧ (∀ x ∈ d, x = 1024)) ∧
    (¬ (lc ≤ 8 ∧ lp ≤ 4 ∧ pb ≤ 4) →
      lzmaResetLit oldCols oldLc oldLp lc lp pb oldData = none) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    rcases h with ⟨h1, h2, h3, hne⟩
    unfold lzmaResetLit
    rw [ite_eq_left ⟨h1, h2, h3⟩]
    rw [ite_eq_left hne]
  · intro h
    rcases h with ⟨h1, h2, h3, heq⟩
    unfold lzmaResetLit
    rw [ite_eq_left ⟨h1, h2, h3⟩]
    rw [ite_eq_right (by omega : ¬ oldLc + oldLp ≠ lc + lp)]
    refine ⟨oldData.map (fun _ => 1024), rfl, by simp, ?_⟩
    intro x hx
    rcases List.mem_map.mp hx with ⟨y, hy, rfl⟩
    rfl
  · intro h
    unfold lzmaResetLit
    rw [ite_eq_right h]

def lzmaLitNextState (s : Nat) : Nat :=
  if s < 4 then 0 else if s < 10 then s - 3 else s - 6

def lzmaMatchNextState (s : Nat) : Nat := if s < 7 then 7 else 10
def lzmaRepNextState (s : Nat) : Nat := if s < 7 then 8 else 11
def lzmaShortRepNextState (s : Nat) : Nat := if s < 7 then 9 else 11

theorem lzmaStateTransitions_spec (s : Nat) :
    (s < 4 → lzmaLitNextState s = 0) ∧
    (4 ≤ s → s < 10 → lzmaLitNextState s = s - 3) ∧
    (10 ≤ s → lzmaLitNextState s = s - 6) ∧
    lzmaLitNextState s ≤ s ∧
    (s < 7 → lzmaMatchNextState s = 7 ∧ lzmaRepNextState s = 8 ∧
      lzmaShortRepNextState s = 9) ∧
    (7 ≤ s → lzmaMatchNextState s = 10 ∧ lzmaRepNextState s = 11 ∧
      lzmaShortRepNextState s = 11) ∧
    lzmaMatchNextState s ≤ 10 ∧ lzmaRepNextState s ≤ 11 ∧
    lzmaShortRepNextState s ≤ 11 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold lzmaLitNextState
    rw [ite_eq_left h]
  · intro h1 h2
    unfold lzmaLitNextState
    have hlt : ¬ s < 4 := by omega
    rw [ite_eq_right hlt, ite_eq_left h2]
  · intro h
    unfold lzmaLitNextState
    have h1 : ¬ s < 4 := by omega
    have h2 : ¬ s < 10 := by omega
    rw [ite_eq_right h1, ite_eq_right h2]
  · unfold lzmaLitNextState
    by_cases h1 : s < 4
    · rw [ite_eq_left h1]; omega
    · rw [ite_eq_right h1]
      by_cases h2 : s < 10
      · rw [ite_eq_left h2]; omega
      · rw [ite_eq_right h2]; omega
  · intro h
    unfold lzmaMatchNextState lzmaRepNextState lzmaShortRepNextState
    rw [ite_eq_left h, ite_eq_left h, ite_eq_left h]
    exact ⟨rfl, rfl, rfl⟩
  · intro h
    unfold lzmaMatchNextState lzmaRepNextState lzmaShortRepNextState
    have hn : ¬ s < 7 := by omega
    rw [ite_eq_right hn, ite_eq_right hn, ite_eq_right hn]
    exact ⟨rfl, rfl, rfl⟩
  · unfold lzmaMatchNextState
    by_cases h : s < 7
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  · unfold lzmaRepNextState
    by_cases h : s < 7
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  · unfold lzmaShortRepNextState
    by_cases h : s < 7
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega

def lzmaLenValue (choice1 : Bool) (low : Nat) (choice2 : Bool)
    (mid high : Nat) : Nat :=
  if !choice1 then low else if !choice2 then mid + 8 else high + 16

theorem lzmaLenValue_spec (c1 c2 : Bool) (low mid high : Nat)
    (hl : low < 8) (hm : mid < 8) (hh : high < 256) :
    (c1 = false →
      lzmaLenValue c1 low c2 mid high = low ∧
      lzmaLenValue c1 low c2 mid high < 8) ∧
    (c1 = true → c2 = false →
      lzmaLenValue c1 low c2 mid high = mid + 8 ∧
      8 ≤ lzmaLenValue c1 low c2 mid high ∧
      lzmaLenValue c1 low c2 mid high < 16) ∧
    (c1 = true → c2 = true →
      lzmaLenValue c1 low c2 mid high = high + 16 ∧
      16 ≤ lzmaLenValue c1 low c2 mid high ∧
      lzmaLenValue c1 low c2 mid high < 272) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h1
    subst h1
    unfold lzmaLenValue
    simp [hl]
  · intro h1 h2
    subst h1
    subst h2
    unfold lzmaLenValue
    simp
    omega
  · intro h1 h2
    subst h1
    subst h2
    unfold lzmaLenValue
    simp
    omega

def lzmaHeaderProps (props : Nat) : Option (Nat × Nat × Nat) :=
  if props < 225 then
    some (props % 9, (props / 9) % 5, props / 9 / 5)
  else none

def lzmaDictSize (raw : Nat) : Nat := if raw < 4096 then 4096 else raw

def lzmaUnpackedSize (raw : Int) : Option Int :=
  if raw = -1 then none else some raw

theorem lzmaHeaderModel_laws (props : Nat) (rawDict : Nat) (rawSize : Int) :
    (props < 225 →
      ∃ lc lp pb, lzmaHeaderProps props = some (lc, lp, pb) ∧
        lc < 9 ∧ lp < 5 ∧ pb < 5 ∧ 9 * (5 * pb + lp) + lc = props) ∧
    (225 ≤ props → lzmaHeaderProps props = none) ∧
    4096 ≤ lzmaDictSize rawDict ∧
    (rawDict < 4096 → lzmaDictSize rawDict = 4096) ∧
    (4096 ≤ rawDict → lzmaDictSize rawDict = rawDict) ∧
    (rawSize = -1 → lzmaUnpackedSize rawSize = none) ∧
    (rawSize ≠ -1 → lzmaUnpackedSize rawSize = some rawSize) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold lzmaHeaderProps
    rw [ite_eq_left h]
    refine ⟨props % 9, (props / 9) % 5, props / 9 / 5, rfl, ?_, ?_, ?_, ?_⟩
    · exact Nat.mod_lt _ (by decide)
    · exact Nat.mod_lt _ (by decide)
    · have hdiv : props / 9 < 25 := by
        rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 9)]
        omega
      rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 5)]
      omega
    · have h1 := Nat.div_add_mod props 9
      have h2 := Nat.div_add_mod (props / 9) 5
      omega
  · intro h
    unfold lzmaHeaderProps
    rw [ite_eq_right (by omega : ¬ props < 225)]
  · unfold lzmaDictSize
    by_cases h : rawDict < 4096
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  · intro h
    unfold lzmaDictSize
    rw [ite_eq_left h]
  · intro h
    unfold lzmaDictSize
    rw [ite_eq_right (by omega : ¬ rawDict < 4096)]
  · intro h
    unfold lzmaUnpackedSize
    rw [ite_eq_left h]
  · intro h
    unfold lzmaUnpackedSize
    rw [ite_eq_right h]


/-! ## zigwinapi — reparse tags, console requests, rename layout, pipe buffers -/

def winIoReparseTagCloud : Nat := 2415919130
def winIoReparseTagWci : Nat := 2147483672
def winIoReparseTagWciLink : Nat := 2147483673

theorem winReparseTag_laws :
    winIoReparseTagCloud = 2415919130 ∧
    winIoReparseTagWci = 2147483672 ∧
    winIoReparseTagWciLink = 2147483673 ∧
    winIoReparseTagWciLink = winIoReparseTagWci + 1 ∧
    winIoReparseTagCloud ≠ winIoReparseTagWci ∧
    winIoReparseTagCloud = 0x9000001A := by
  decide

structure WinConsoleRequest where
  code : Int
  payload : Bytes
  deriving DecidableEq

def winConsoleInit (code : Int) (payload : Bytes := []) : WinConsoleRequest :=
  ⟨code, payload⟩

def winConsoleHeaderWith (request : Int) (payload : Bytes) : WinConsoleRequest :=
  ⟨request, payload⟩

def winConsoleHeaderWithInit (request : Int) (payload : Bytes) : WinConsoleRequest :=
  ⟨request, payload⟩

def winConsoleHeaderRequest (r : WinConsoleRequest) : Int := r.code

inductive WinConsoleOp where
  | write (payload : Bytes)
  | setMode (mode : Int)
  | unsupported
  deriving DecidableEq

def winConsoleOperate (r : WinConsoleRequest) : WinConsoleOp :=
  if r.code = 1 then .write r.payload
  else if r.code = 2 then .setMode 0
  else .unsupported

theorem winConsoleRequest_laws (code : Int) (payload : Bytes)
    (r : WinConsoleRequest) :
    (winConsoleInit code payload).code = code ∧
    (winConsoleInit code payload).payload = payload ∧
    (winConsoleHeaderWith code payload).code = code ∧
    (winConsoleHeaderWith code payload).payload = payload ∧
    (winConsoleHeaderWithInit code payload).code = code ∧
    (winConsoleHeaderWithInit code payload).payload = payload ∧
    winConsoleHeaderRequest r = r.code ∧
    (r.code = 1 → winConsoleOperate r = .write r.payload) ∧
    (r.code = 2 → winConsoleOperate r = .setMode 0) ∧
    (r.code ≠ 1 → r.code ≠ 2 → winConsoleOperate r = .unsupported) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_⟩
  · intro h
    unfold winConsoleOperate
    rw [ite_eq_left h]
  · intro h
    unfold winConsoleOperate
    have hn : ¬ r.code = 1 := by omega
    rw [ite_eq_right hn, ite_eq_left h]
  · intro h1 h2
    unfold winConsoleOperate
    rw [ite_eq_right h1, ite_eq_right h2]

def winBoolByte (flag : Bool) : Nat := if flag then 1 else 0

def winU32Bytes (value : Nat) : Bytes :=
  [value &&& 255, (value >>> 8) &&& 255,
   (value >>> 16) &&& 255, (value >>> 24) &&& 255]

def winU64Bytes (value : Nat) : Bytes :=
  (List.range 8).map (fun i => (value >>> (8 * i)) &&& 255)

def winRenamePrefix (replace : Bool) (root : Nat) (encLen : Nat) : Bytes :=
  [winBoolByte replace] ++ List.replicate 7 0 ++ winU64Bytes root ++
    winU32Bytes (encLen - 2)

def winRenameInfo (replace : Bool) (root : Nat) (enc : Bytes) : Bytes :=
  winRenamePrefix replace root enc.length ++ enc

theorem winRenameInfo_layout (replace : Bool) (root : Nat) (enc : Bytes) :
    (winRenameInfo replace root enc).length = 20 + enc.length ∧
    winRenameInfo replace root enc =
      winRenamePrefix replace root enc.length ++ enc ∧
    (winRenamePrefix replace root enc.length).length = 20 ∧
    (winRenamePrefix replace root enc.length).length + enc.length =
      (winRenameInfo replace root enc).length := by
  have hpre : (winRenamePrefix replace root enc.length).length = 20 := by
    unfold winRenamePrefix winU64Bytes winU32Bytes
    simp [List.length_append, List.length_range]
  refine ⟨?_, rfl, hpre, ?_⟩
  · unfold winRenameInfo
    rw [List.length_append, hpre]
  · unfold winRenameInfo
    rw [List.length_append, hpre]

def winUtf16Enc : Str → Bytes
  | [] => []
  | c :: rest => [c &&& 255, (c >>> 8) &&& 255] ++ winUtf16Enc rest

def winUtf16LeFromString (text : Str) : Bytes :=
  winUtf16Enc text ++ [0, 0]

def winPipeWaitInitName (name : Str) : Str := name
def winPipeWaitGetName (name : Str) : Str := name
def winPipeWaitToBuffer (name : Str) : Bytes := winUtf16LeFromString name

theorem winPipeWaitBuffer_laws (name : Str) :
    winPipeWaitInitName name = name ∧
    winPipeWaitGetName name = name ∧
    winPipeWaitToBuffer name = winUtf16LeFromString name ∧
    (winUtf16Enc name).length = 2 * name.length ∧
    (winUtf16LeFromString name).length = 2 * name.length + 2 ∧
    winUtf16LeFromString name = winUtf16Enc name ++ [0, 0] := by
  have henc : (winUtf16Enc name).length = 2 * name.length := by
    induction name with
    | nil => simp [winUtf16Enc]
    | cons c rest ih =>
        simp [winUtf16Enc, ih]
        omega
  refine ⟨rfl, rfl, rfl, henc, ?_, rfl⟩
  unfold winUtf16LeFromString
  rw [List.length_append, henc]
  simp

structure WinError where
  kind : Str
  message : Str
  code : Int
  deriving DecidableEq

def winErrorBug (code : Int) : WinError :=
  ⟨S "other", S "windows error bug " ++ decInt code, code⟩

def winStatusBugWith (hexOf : Int → Str) (code : Int) : WinError :=
  ⟨S "other", S "windows status bug 0x" ++ hexOf code, code⟩

def winUnexpectedError (code : Int) : WinError := winErrorBug code
def winUnexpectedStatusWith (hexOf : Int → Str) (code : Int) : WinError :=
  winStatusBugWith hexOf code
def winHcertChainEngineFromHandle (h : Int) : Int := h

theorem winErrorBug_laws (code : Int) (hexOf : Int → Str) (h : Int) :
    (winErrorBug code).kind = S "other" ∧
    (winErrorBug code).message = S "windows error bug " ++ decInt code ∧
    (winErrorBug code).code = code ∧
    winUnexpectedError code = winErrorBug code ∧
    (winStatusBugWith hexOf code).kind = S "other" ∧
    (winStatusBugWith hexOf code).message =
      S "windows status bug 0x" ++ hexOf code ∧
    (winStatusBugWith hexOf code).code = code ∧
    winUnexpectedStatusWith hexOf code = winStatusBugWith hexOf code ∧
    winHcertChainEngineFromHandle h = h := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

/-! ## zigzig3 — builtin/token tables, server tags, libc config, executor -/

def zig3BuiltinFns : List Str :=
  [S "@addWithOverflow", S "@alignCast", S "@alignOf", S "@as",
   S "@atomicLoad", S "@atomicRmw", S "@atomicStore", S "@bitCast",
   S "@bitOffsetOf", S "@bitSizeOf", S "@bitreverse", S "@boolToInt",
   S "@branchHint", S "@breakpoint", S "@byteSwap", S "@bitField",
   S "@call", S "@cDefine", S "@cImport", S "@cInclude",
   S "@clz", S "@cmpxchgStrong", S "@cmpxchgWeak", S "@compileError",
   S "@compileLog", S "@constCast", S "@ctz", S "@cUndef",
   S "@divExact", S "@divFloor", S "@divTrunc", S "@embedFile",
   S "@enumFromInt", S "@errorFromInt", S "@errorName", S "@errorReturnTrace",
   S "@export", S "@extern", S "@field", S "@fieldParentPtr",
   S "@floatCast", S "@floatFromInt", S "@frameAddress", S "@hasDecl",
   S "@hasField", S "@import", S "@intCast", S "@intFromBool",
   S "@intFromEnum", S "@intFromError", S "@intFromFloat", S "@intFromPtr",
   S "@len", S "@memcpy", S "@memset", S "@mod",
   S "@mulAdd", S "@offsetOf", S "@panic", S "@popCount",
   S "@ptrCast", S "@ptrFromInt", S "@reduce", S "@rem",
   S "@returnAddress", S "@shlExact", S "@shlWithOverflow", S "@shrExact",
   S "@shuffle", S "@sizeOf", S "@splat", S "@sqrt",
   S "@src", S "@tagName", S "@This", S "@trap",
   S "@truncate", S "@typeInfo", S "@typeName", S "@TypeOf",
   S "@unionInit", S "@Vector", S "@wasmMemorySize"]

theorem zig3BuiltinList_spec :
    zig3BuiltinFns.length = 83 ∧
    zig3BuiltinFns.Nodup ∧
    zig3BuiltinFns.all (fun s => s.head? = some 64) = true ∧
    S "@addWithOverflow" ∈ zig3BuiltinFns ∧
    S "@import" ∈ zig3BuiltinFns ∧
    S "@wasmMemorySize" ∈ zig3BuiltinFns ∧
    S "@notABuiltin" ∉ zig3BuiltinFns := by
  decide

def zig3TokenKinds : List Str :=
  [S "identifier", S "number_literal", S "string_literal", S "char_literal",
   S "builtin", S "keyword_fn", S "keyword_const", S "keyword_var",
   S "keyword_if", S "keyword_while", S "keyword_for", S "keyword_return",
   S "l_paren", S "r_paren", S "l_brace", S "r_brace", S "l_bracket",
   S "r_bracket", S "semicolon", S "comma", S "equal", S "plus",
   S "minus", S "asterisk"]

def zig3LcgStep (state : Nat) : Nat :=
  (state * 1103515245 + 12345) % 2147483648

def zig3TokenGenAux : Nat → Nat → List Str × Nat
  | 0, state => ([], state)
  | n + 1, state =>
      let s := zig3LcgStep state
      let tok := zig3TokenKinds.getD (s % zig3TokenKinds.length) []
      let rest := zig3TokenGenAux n s
      (tok :: rest.1, rest.2)

def zig3TokenGen (seed count : Nat) : List Str :=
  (zig3TokenGenAux count (zig3LcgStep seed)).1

theorem zig3TokenSmith_spec (seed count : Nat) :
    zig3TokenKinds.length = 24 ∧
    zig3TokenKinds.Nodup ∧
    (zig3TokenGen seed count).length = count ∧
    (∀ t ∈ zig3TokenGen seed count, t ∈ zig3TokenKinds) ∧
    zig3LcgStep seed < 2147483648 ∧
    zig3TokenGen seed 0 = [] := by
  have hklen : zig3TokenKinds.length = 24 := by decide
  have hknod : zig3TokenKinds.Nodup := by decide
  have hstep : ∀ s, zig3LcgStep s < 2147483648 := by
    intro s
    unfold zig3LcgStep
    exact Nat.mod_lt _ (by decide)
  have hget : ∀ i, i < zig3TokenKinds.length →
      zig3TokenKinds.getD i [] ∈ zig3TokenKinds := by
    intro i hi
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hi]
    simp [List.getElem_mem hi]
  have hlen : ∀ n st, (zig3TokenGenAux n st).1.length = n := by
    intro n
    induction n with
    | zero =>
        intro st
        simp [zig3TokenGenAux]
    | succ k ih =>
        intro st
        unfold zig3TokenGenAux
        simp [ih]
  have hmem : ∀ n st, ∀ t ∈ (zig3TokenGenAux n st).1, t ∈ zig3TokenKinds := by
    intro n
    induction n with
    | zero =>
        intro st t ht
        simp [zig3TokenGenAux] at ht
    | succ k ih =>
        intro st t ht
        unfold zig3TokenGenAux at ht
        have hs := hstep st
        have hidx : zig3LcgStep st % zig3TokenKinds.length <
            zig3TokenKinds.length := by
          rw [hklen]
          exact Nat.mod_lt _ (by decide)
        have hsel := hget (zig3LcgStep st % zig3TokenKinds.length) hidx
        simp only [List.mem_cons] at ht
        rcases ht with rfl | hrest
        · exact hsel
        · exact ih (zig3LcgStep st) t hrest
  refine ⟨hklen, hknod, ?_, ?_, hstep seed, ?_⟩
  · unfold zig3TokenGen
    exact hlen count (zig3LcgStep seed)
  · intro t ht
    unfold zig3TokenGen at ht
    exact hmem count (zig3LcgStep seed) t ht
  · simp [zig3TokenGen, zig3TokenGenAux]

inductive Zig3ServerMsg where
  | config | coverage_id | emit_digest | broadcast_fuzz_input
  | test_metadata | test_results | run_fuzz_test | run_test
  deriving DecidableEq

def zig3ServerTag : Zig3ServerMsg → Nat
  | .config => 1
  | .coverage_id => 2
  | .emit_digest => 3
  | .broadcast_fuzz_input => 4
  | .test_metadata => 5
  | .test_results => 6
  | .run_fuzz_test => 7
  | .run_test => 8

def zig3ServerTagList : List Nat :=
  [zig3ServerTag .config, zig3ServerTag .coverage_id,
   zig3ServerTag .emit_digest, zig3ServerTag .broadcast_fuzz_input,
   zig3ServerTag .test_metadata, zig3ServerTag .test_results,
   zig3ServerTag .run_fuzz_test, zig3ServerTag .run_test]

theorem zig3ServerTagMap_spec :
    (zig3ServerTag .config = 1 ∧ zig3ServerTag .coverage_id = 2 ∧
     zig3ServerTag .emit_digest = 3 ∧
     zig3ServerTag .broadcast_fuzz_input = 4 ∧
     zig3ServerTag .test_metadata = 5 ∧ zig3ServerTag .test_results = 6 ∧
     zig3ServerTag .run_fuzz_test = 7 ∧ zig3ServerTag .run_test = 8) ∧
    zig3ServerTagList = [1, 2, 3, 4, 5, 6, 7, 8] ∧
    zig3ServerTagList.Nodup ∧
    (∀ m : Zig3ServerMsg, 1 ≤ zig3ServerTag m ∧ zig3ServerTag m ≤ 8) ∧
    zig3ServerTagList.length = 8 := by
  refine ⟨⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩, rfl, ?_, ?_, ?_⟩
  · decide
  · intro m
    cases m <;> decide
  · decide

structure Zig3LibcInst where
  includeDir : Str
  sysIncludeDir : Str
  crtDir : Str
  msvcLibDir : Str
  kernel32LibDir : Str
  gccDir : Str
  deriving DecidableEq

def zig3LibcInit : Zig3LibcInst := ⟨[], [], [], [], [], []⟩

def zig3LibcRender (inst : Zig3LibcInst) : Str :=
  S "include_dir=" ++ inst.includeDir ++
  S "\nsys_include_dir=" ++ inst.sysIncludeDir ++
  S "\ncrt_dir=" ++ inst.crtDir ++
  S "\nmsvc_lib_dir=" ++ inst.msvcLibDir ++
  S "\nkernel32_lib_dir=" ++ inst.kernel32LibDir ++
  S "\ngcc_dir=" ++ inst.gccDir ++
  S "\n"

def zig3LibcApply (inst : Zig3LibcInst) (key value : Str) : Zig3LibcInst :=
  if key == S "include_dir" then { inst with includeDir := value }
  else if key == S "sys_include_dir" then
    { inst with sysIncludeDir := value }
  else if key == S "crt_dir" then { inst with crtDir := value }
  else if key == S "msvc_lib_dir" then { inst with msvcLibDir := value }
  else if key == S "kernel32_lib_dir" then
    { inst with kernel32LibDir := value }
  else if key == S "gcc_dir" then { inst with gccDir := value }
  else inst

def zig3LibcResolveCrt (inst : Zig3LibcInst) : Zig3LibcInst :=
  if inst.crtDir.length = 0 ∧ 0 < inst.includeDir.length then
    { inst with crtDir := inst.includeDir }
  else inst

theorem zig3LibcInstallation_laws (inst : Zig3LibcInst) :
    zig3LibcInit.includeDir = [] ∧ zig3LibcInit.sysIncludeDir = [] ∧
    zig3LibcInit.crtDir = [] ∧ zig3LibcInit.msvcLibDir = [] ∧
    zig3LibcInit.kernel32LibDir = [] ∧ zig3LibcInit.gccDir = [] ∧
    zig3LibcRender zig3LibcInit =
      S "include_dir=\nsys_include_dir=\ncrt_dir=\nmsvc_lib_dir=\nkernel32_lib_dir=\ngcc_dir=\n" ∧
    (∀ v, (zig3LibcApply zig3LibcInit (S "include_dir") v).includeDir = v) ∧
    (∀ v, (zig3LibcApply zig3LibcInit (S "sys_include_dir") v).sysIncludeDir = v) ∧
    (∀ v, (zig3LibcApply zig3LibcInit (S "crt_dir") v).crtDir = v) ∧
    (∀ v, (zig3LibcApply zig3LibcInit (S "msvc_lib_dir") v).msvcLibDir = v) ∧
    (∀ v, (zig3LibcApply zig3LibcInit (S "kernel32_lib_dir") v).kernel32LibDir = v) ∧
    (∀ v, (zig3LibcApply zig3LibcInit (S "gcc_dir") v).gccDir = v) ∧
    (∀ v, zig3LibcApply zig3LibcInit (S "unknown_key") v = zig3LibcInit) ∧
    (inst.crtDir.length = 0 → 0 < inst.includeDir.length →
      (zig3LibcResolveCrt inst).crtDir = inst.includeDir ∧
      (zig3LibcResolveCrt inst).includeDir = inst.includeDir ∧
      (zig3LibcResolveCrt inst).gccDir = inst.gccDir) ∧
    (¬ (inst.crtDir.length = 0 ∧ 0 < inst.includeDir.length) →
      zig3LibcResolveCrt inst = inst) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · decide
  · intro v; rfl
  · intro v; rfl
  · intro v; rfl
  · intro v; rfl
  · intro v; rfl
  · intro v; rfl
  · intro v; rfl
  · intro h0 hpos
    unfold zig3LibcResolveCrt
    rw [ite_eq_left (show inst.crtDir.length = 0 ∧ 0 < inst.includeDir.length from ⟨h0, hpos⟩)]
    simp
  · intro h
    unfold zig3LibcResolveCrt
    rw [ite_eq_right h]

structure Zig3WindowsSdk where
  path : Str
  version : Str
  valid : Bool
  deriving DecidableEq

def zig3WinSdkDeinit : Zig3WindowsSdk := ⟨[], [], false⟩

def zig3WinSdkFree (_sdk : Zig3WindowsSdk) : Zig3WindowsSdk :=
  zig3WinSdkDeinit

def zig3WinSdkSwap (a b : Zig3WindowsSdk) :
    Zig3WindowsSdk × Zig3WindowsSdk := (b, a)

inductive Zig3ExecKind where
  | native | rosetta | wsl | qemu
  deriving DecidableEq

def zig3NativeCond (ta tos ha hos : Str) : Bool :=
  (ta == ha) && (tos == hos)
def zig3RosettaCond (ta tos ha hos : Str) : Bool :=
  (hos == S "macos") && (tos == S "macos") &&
    (ta == S "x86_64") && (ha == S "aarch64")
def zig3WslCond (hos tos : Str) : Bool :=
  (hos == S "windows") && (tos == S "linux")

def zig3ExternalExecutor (ta tos ha hos : Str) :
    Zig3ExecKind × Str :=
  if zig3NativeCond ta tos ha hos = true then
    (.native, S "host target matches")
  else if zig3RosettaCond ta tos ha hos = true then
    (.rosetta, S "x86_64 on arm64 macOS")
  else if zig3WslCond hos tos = true then
    (.wsl, S "Linux target on Windows host")
  else
    (.qemu, S "cross-target execution requires emulation")

theorem zig3ExternalExecutor_laws (ta tos ha hos : Str) :
    (zig3NativeCond ta tos ha hos = true →
      zig3ExternalExecutor ta tos ha hos =
        (.native, S "host target matches")) ∧
    (zig3NativeCond ta tos ha hos = false →
      zig3RosettaCond ta tos ha hos = true →
      zig3ExternalExecutor ta tos ha hos =
        (.rosetta, S "x86_64 on arm64 macOS")) ∧
    (zig3NativeCond ta tos ha hos = false →
      zig3RosettaCond ta tos ha hos = false →
      zig3WslCond hos tos = true →
      zig3ExternalExecutor ta tos ha hos =
        (.wsl, S "Linux target on Windows host")) ∧
    (zig3NativeCond ta tos ha hos = false →
      zig3RosettaCond ta tos ha hos = false →
      zig3WslCond hos tos = false →
      zig3ExternalExecutor ta tos ha hos =
        (.qemu, S "cross-target execution requires emulation")) ∧
    zig3WinSdkDeinit.path = [] ∧ zig3WinSdkDeinit.version = [] ∧
    zig3WinSdkDeinit.valid = false ∧
    (∀ s, zig3WinSdkFree s = zig3WinSdkDeinit) ∧
    (∀ a b, zig3WinSdkSwap a b = (b, a)) ∧
    (∀ a b, (zig3WinSdkSwap a b).1 = b ∧
      (zig3WinSdkSwap a b).2 = a) := by
  refine ⟨?_, ?_, ?_, ?_, rfl, rfl, rfl, ?_, ?_, ?_⟩
  · intro h
    unfold zig3ExternalExecutor
    rw [ite_eq_left h]
  · intro h1 h2
    have hn1 : ¬ zig3NativeCond ta tos ha hos = true := by
      rw [h1]; decide
    unfold zig3ExternalExecutor
    rw [ite_eq_right hn1, ite_eq_left h2]
  · intro h1 h2 h3
    have hn1 : ¬ zig3NativeCond ta tos ha hos = true := by
      rw [h1]; decide
    have hn2 : ¬ zig3RosettaCond ta tos ha hos = true := by
      rw [h2]; decide
    unfold zig3ExternalExecutor
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_left h3]
  · intro h1 h2 h3
    have hn1 : ¬ zig3NativeCond ta tos ha hos = true := by
      rw [h1]; decide
    have hn2 : ¬ zig3RosettaCond ta tos ha hos = true := by
      rw [h2]; decide
    have hn3 : ¬ zig3WslCond hos tos = true := by
      rw [h3]; decide
    unfold zig3ExternalExecutor
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_right hn3]
  · intro s; rfl
  · intro a b; rfl
  · intro a b; exact ⟨rfl, rfl⟩

/-! ## zigposixapi — syscall numbers/path guards, errors and aliases -/

structure PosixCall where
  nr : Int
  a1 : Int
  a2 : Int
  a3 : Int
  a4 : Int
  a5 : Int
  a6 : Int
  deriving DecidableEq

structure PosixError where
  kind : Str
  message : Str
  code : Int
  deriving DecidableEq

inductive PosixOut where
  | call (c : PosixCall)
  | fail (e : PosixError)
  deriving DecidableEq

def posixFanotifyInitCall (flags eventFlags : Int) : PosixCall :=
  ⟨300, flags, eventFlags, 0, 0, 0, 0⟩

def posixFanotifyMark (fd flags mask dirfd : Int) (path : Str) : PosixOut :=
  if path.length = 0 then
    .call ⟨301, fd, flags, mask, dirfd, 0, 0⟩
  else
    .fail ⟨S "unsupported",
      S "fanotify_mark pathname needs a C string buffer", 0⟩

def posixNameToHandleAt (dfd : Int) (path : Str) (handleBytes mountId : Int) :
    PosixOut :=
  if path.length = 0 then
    .call ⟨303, dfd, 0, handleBytes, mountId, 0, 0⟩
  else
    .fail ⟨S "unsupported",
      S "name_to_handle_at pathname needs a C string buffer", 0⟩

theorem posixSyscallConstants_spec :
    posixFanotifyInitCall 7 9 = ⟨300, 7, 9, 0, 0, 0, 0⟩ ∧
    posixFanotifyMark 3 1 2 4 [] = .call ⟨301, 3, 1, 2, 4, 0, 0⟩ ∧
    posixFanotifyMark 3 1 2 4 (S "x") =
      .fail ⟨S "unsupported",
        S "fanotify_mark pathname needs a C string buffer", 0⟩ ∧
    posixNameToHandleAt 5 [] 64 9 = .call ⟨303, 5, 0, 64, 9, 0, 0⟩ ∧
    posixNameToHandleAt 5 (S "x") 64 9 =
      .fail ⟨S "unsupported",
        S "name_to_handle_at pathname needs a C string buffer", 0⟩ := by
  decide

def posixUnexpectedErrno (code : Int) : PosixError :=
  ⟨S "other", S "unexpected errno " ++ decInt code, code⟩

def posixRebootError : PosixError :=
  ⟨S "permission_denied",
    S "reboot requires privileged system administration", 0⟩

def posixSysctlError : PosixError :=
  ⟨S "unsupported", S "sysctl is not available in this X runtime", 0⟩

theorem posixErrorConstructors_laws (code : Int) :
    (posixUnexpectedErrno code).kind = S "other" ∧
    (posixUnexpectedErrno code).message =
      S "unexpected errno " ++ decInt code ∧
    (posixUnexpectedErrno code).code = code ∧
    posixRebootError.kind = S "permission_denied" ∧
    posixRebootError.message =
      S "reboot requires privileged system administration" ∧
    posixRebootError.code = 0 ∧
    posixSysctlError.kind = S "unsupported" ∧
    posixSysctlError.message =
      S "sysctl is not available in this X runtime" ∧
    posixSysctlError.code = 0 := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

def posixFanotifyMarkZ := posixFanotifyMark
def posixNameToHandleAtZ := posixNameToHandleAt

def posixPpollModel {α : Type}
    (poll : Bytes → Int → Int → α) (fds : Bytes) (nfds timeout : Int) : α :=
  poll fds nfds timeout

def posixPollModel {α : Type}
    (poll : Bytes → Int → Int → α) (fds : Bytes) (nfds timeout : Int) : α :=
  poll fds nfds timeout

def posixGetSelfPhdrsModel {α : Type} (dl : α) : α := dl
def posixDlIteratePhdrModel {α : Type} (dl : α) : α := dl

theorem posixAlias_laws :
    (∀ fd flags mask dirfd path,
      posixFanotifyMarkZ fd flags mask dirfd path =
        posixFanotifyMark fd flags mask dirfd path) ∧
    (∀ dfd path hb mi,
      posixNameToHandleAtZ dfd path hb mi =
        posixNameToHandleAt dfd path hb mi) ∧
    (∀ (α : Type) (poll : Bytes → Int → Int → α) fds nfds timeout,
      posixPpollModel poll fds nfds timeout =
        posixPollModel poll fds nfds timeout) ∧
    (∀ (α : Type) (dl : α),
      posixGetSelfPhdrsModel dl = posixDlIteratePhdrModel dl) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  all_goals (intros; rfl)


/-! ## zstdalg — parameters, literal/match tables, FSE update, Huffman check -/

def zstdDefaultBlockMax : Nat := 131072
def zstdDefaultWindowMax : Nat := 8388608
def zstdLiteralsRegenMax : Nat := 131072
def zstdDecompressDefaultVerify : Bool := false

def zstdSeqKindMaxAcc (kind : Str) : Nat :=
  if kind = S "offset" then 8 else 9

def zstdSeqKindExpected (kind : Str) : Nat :=
  if kind = S "match" then 53
  else if kind = S "offset" then 32
  else 36

def zstdSeqKindDefaultTotal (kind : Str) : Nat :=
  if kind = S "offset" then 32 else 64

theorem zstdAlgorithmParams_spec :
    zstdDefaultBlockMax = 131072 ∧
    zstdDefaultWindowMax = 8388608 ∧
    zstdLiteralsRegenMax = 131072 ∧
    zstdDecompressDefaultVerify = false ∧
    zstdDefaultBlockMax = 2 ^ 17 ∧
    zstdDefaultWindowMax = 2 ^ 23 ∧
    zstdLiteralsRegenMax = 2 ^ 17 ∧
    zstdSeqKindMaxAcc (S "literal") = 9 ∧
    zstdSeqKindMaxAcc (S "match") = 9 ∧
    zstdSeqKindMaxAcc (S "offset") = 8 ∧
    zstdSeqKindExpected (S "literal") = 36 ∧
    zstdSeqKindExpected (S "match") = 53 ∧
    zstdSeqKindExpected (S "offset") = 32 ∧
    zstdSeqKindDefaultTotal (S "literal") = 64 ∧
    zstdSeqKindDefaultTotal (S "match") = 64 ∧
    zstdSeqKindDefaultTotal (S "offset") = 32 := by
  decide

def zstdLitInfo (code : Nat) : Nat × Nat :=
  if code < 16 then (code, 0)
  else if code ≤ 19 then (16 + (code - 16) * 2, 1)
  else if code ≤ 21 then (24 + (code - 20) * 4, 2)
  else if code ≤ 23 then (32 + (code - 22) * 8, 3)
  else if code = 24 then (48, 4)
  else if code = 25 then (64, 6)
  else if code = 26 then (128, 7)
  else if code ≤ 35 then (256 <<< (code - 27), code - 19)
  else (0, 0)

theorem zstdLiteralInfo_ranges (code : Nat) :
    (code < 16 → zstdLitInfo code = (code, 0)) ∧
    (16 ≤ code → code ≤ 19 →
      zstdLitInfo code = (16 + (code - 16) * 2, 1)) ∧
    (20 ≤ code → code ≤ 21 →
      zstdLitInfo code = (24 + (code - 20) * 4, 2)) ∧
    (22 ≤ code → code ≤ 23 →
      zstdLitInfo code = (32 + (code - 22) * 8, 3)) ∧
    (code = 24 → zstdLitInfo code = (48, 4)) ∧
    (code = 25 → zstdLitInfo code = (64, 6)) ∧
    (code = 26 → zstdLitInfo code = (128, 7)) ∧
    (27 ≤ code → code ≤ 35 →
      zstdLitInfo code = (256 <<< (code - 27), code - 19)) ∧
    (36 ≤ code → zstdLitInfo code = (0, 0)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold zstdLitInfo
    rw [ite_eq_left h]
  · intro h1 h2
    unfold zstdLitInfo
    have h0 : ¬ code < 16 := by omega
    rw [ite_eq_right h0, ite_eq_left h2]
  · intro h1 h2
    unfold zstdLitInfo
    have h0 : ¬ code < 16 := by omega
    have h19 : ¬ code ≤ 19 := by omega
    rw [ite_eq_right h0, ite_eq_right h19, ite_eq_left h2]
  · intro h1 h2
    unfold zstdLitInfo
    have h0 : ¬ code < 16 := by omega
    have h19 : ¬ code ≤ 19 := by omega
    have h21 : ¬ code ≤ 21 := by omega
    rw [ite_eq_right h0, ite_eq_right h19, ite_eq_right h21, ite_eq_left h2]
  · intro h
    subst h
    unfold zstdLitInfo
    rw [ite_eq_right (by omega : ¬ 24 < 16),
      ite_eq_right (by omega : ¬ 24 ≤ 19),
      ite_eq_right (by omega : ¬ 24 ≤ 21),
      ite_eq_right (by omega : ¬ 24 ≤ 23),
      ite_eq_left rfl]
  · intro h
    subst h
    unfold zstdLitInfo
    rw [ite_eq_right (by omega : ¬ 25 < 16),
      ite_eq_right (by omega : ¬ 25 ≤ 19),
      ite_eq_right (by omega : ¬ 25 ≤ 21),
      ite_eq_right (by omega : ¬ 25 ≤ 23),
      ite_eq_right (by omega : ¬ 25 = 24),
      ite_eq_left rfl]
  · intro h
    subst h
    unfold zstdLitInfo
    rw [ite_eq_right (by omega : ¬ 26 < 16),
      ite_eq_right (by omega : ¬ 26 ≤ 19),
      ite_eq_right (by omega : ¬ 26 ≤ 21),
      ite_eq_right (by omega : ¬ 26 ≤ 23),
      ite_eq_right (by omega : ¬ 26 = 24),
      ite_eq_right (by omega : ¬ 26 = 25),
      ite_eq_left rfl]
  · intro h1 h2
    unfold zstdLitInfo
    have h0 : ¬ code < 16 := by omega
    have h19 : ¬ code ≤ 19 := by omega
    have h21 : ¬ code ≤ 21 := by omega
    have h23 : ¬ code ≤ 23 := by omega
    have h24 : ¬ code = 24 := by omega
    have h25 : ¬ code = 25 := by omega
    have h26 : ¬ code = 26 := by omega
    rw [ite_eq_right h0, ite_eq_right h19, ite_eq_right h21,
      ite_eq_right h23, ite_eq_right h24, ite_eq_right h25,
      ite_eq_right h26, ite_eq_left h2]
  · intro h
    unfold zstdLitInfo
    have h0 : ¬ code < 16 := by omega
    have h19 : ¬ code ≤ 19 := by omega
    have h21 : ¬ code ≤ 21 := by omega
    have h23 : ¬ code ≤ 23 := by omega
    have h24 : ¬ code = 24 := by omega
    have h25 : ¬ code = 25 := by omega
    have h26 : ¬ code = 26 := by omega
    have h35 : ¬ code ≤ 35 := by omega
    rw [ite_eq_right h0, ite_eq_right h19, ite_eq_right h21,
      ite_eq_right h23, ite_eq_right h24, ite_eq_right h25,
      ite_eq_right h26, ite_eq_right h35]

def zstdMatchTable : List (Nat × Nat) :=
  [(35, 1), (37, 1), (39, 1), (41, 1), (43, 2), (47, 2), (51, 3),
   (59, 3), (67, 4), (83, 4), (99, 5), (131, 7), (259, 8), (515, 9),
   (1027, 10), (2051, 11), (4099, 12), (8195, 13), (16387, 14),
   (32771, 15), (65539, 16)]

def zstdMatchInfoTable (code : Nat) : Nat × Nat :=
  if code < 32 then (code + 3, 0)
  else if code ≤ 52 then zstdMatchTable.getD (code - 32) (0, 0)
  else (0, 0)

theorem zstdMatchInfo_ranges (code : Nat) :
    (code < 32 → zstdMatchInfoTable code = (code + 3, 0)) ∧
    (32 ≤ code → code ≤ 52 →
      zstdMatchInfoTable code = zstdMatchTable.getD (code - 32) (0, 0)) ∧
    (53 ≤ code → zstdMatchInfoTable code = (0, 0)) ∧
    zstdMatchTable.length = 21 ∧
    zstdMatchTable[0]? = some (35, 1) ∧
    zstdMatchTable[11]? = some (131, 7) ∧
    zstdMatchTable[20]? = some (65539, 16) ∧
    (∀ e ∈ zstdMatchTable, 1 ≤ e.2 ∧ e.2 ≤ 16) := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide, ?_⟩
  · intro h
    unfold zstdMatchInfoTable
    rw [ite_eq_left h]
  · intro h1 h2
    unfold zstdMatchInfoTable
    have h0 : ¬ code < 32 := by omega
    rw [ite_eq_right h0, ite_eq_left h2]
  · intro h
    unfold zstdMatchInfoTable
    have h0 : ¬ code < 32 := by omega
    have h52 : ¬ code ≤ 52 := by omega
    rw [ite_eq_right h0, ite_eq_right h52]
  · simp [zstdMatchTable]

structure ZstdFseEntry where
  symbol : Int
  baseline : Nat
  bits : Nat
  deriving DecidableEq

structure ZstdSeqTable where
  entries : List ZstdFseEntry
  accuracyLog : Nat
  isRle : Bool
  deriving DecidableEq

inductive ZstdUpdateRes where
  | ok (state : Nat)
  | err (msg : Str)
  deriving DecidableEq

def zstdSeqTableUpdate (tbl : ZstdSeqTable) (state bitsVal : Nat) :
    ZstdUpdateRes :=
  if tbl.isRle then .ok 0
  else if tbl.entries.length ≤ state then .err (S "MalformedFseBits")
  else
    match tbl.entries[state]? with
    | none => .err (S "MalformedFseBits")
    | some e =>
        let next := e.baseline + bitsVal
        if next < tbl.entries.length then .ok next
        else .err (S "MalformedFseBits")

theorem zstdSeqTableUpdate_spec (tbl : ZstdSeqTable) (state bitsVal : Nat) :
    (tbl.isRle = true → zstdSeqTableUpdate tbl state bitsVal = .ok 0) ∧
    (tbl.isRle = false → tbl.entries[state]? = none →
      zstdSeqTableUpdate tbl state bitsVal = .err (S "MalformedFseBits")) ∧
    (tbl.isRle = false → ∀ e, tbl.entries[state]? = some e →
      e.baseline + bitsVal < tbl.entries.length →
      zstdSeqTableUpdate tbl state bitsVal = .ok (e.baseline + bitsVal)) ∧
    (tbl.isRle = false → ∀ e, tbl.entries[state]? = some e →
      tbl.entries.length ≤ e.baseline + bitsVal →
      zstdSeqTableUpdate tbl state bitsVal = .err (S "MalformedFseBits")) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    unfold zstdSeqTableUpdate
    rw [ite_eq_left h]
  · intro his hnone
    unfold zstdSeqTableUpdate
    have hn : ¬ tbl.isRle = true := by rw [his]; decide
    have hle : tbl.entries.length ≤ state := List.getElem?_eq_none_iff.mp hnone
    rw [ite_eq_right hn, ite_eq_left hle]
  · intro his e hsome hlt
    unfold zstdSeqTableUpdate
    have hn : ¬ tbl.isRle = true := by rw [his]; decide
    have hltState : state < tbl.entries.length := by
      rcases List.getElem?_eq_some_iff.mp hsome with ⟨hidx, _⟩
      exact hidx
    have hle : ¬ tbl.entries.length ≤ state := by omega
    rw [ite_eq_right hn, ite_eq_right hle]
    simp only [hsome]
    rw [ite_eq_left hlt]
  · intro his e hsome hge
    unfold zstdSeqTableUpdate
    have hn : ¬ tbl.isRle = true := by rw [his]; decide
    have hltState : state < tbl.entries.length := by
      rcases List.getElem?_eq_some_iff.mp hsome with ⟨hidx, _⟩
      exact hidx
    have hle : ¬ tbl.entries.length ≤ state := by omega
    rw [ite_eq_right hn, ite_eq_right hle]
    simp only [hsome]
    have hnot : ¬ e.baseline + bitsVal < tbl.entries.length := by omega
    rw [ite_eq_right hnot]

def zstdLog2N (v : Nat) : Nat := if v ≤ 1 then 0 else Nat.log2 v

def zstdPowerSum (weights : List Nat) (symbolCount : Nat) : Nat :=
  let relevant := (weights.take (symbolCount - 1)).filter
    (fun w => decide (0 < w ∧ w < 16))
  relevant.foldl (fun acc w => acc + ((1 <<< w) / 2)) 0

inductive ZstdHufCheck where
  | ok (maxBits lastWeight : Nat)
  | err (msg : Str)
  deriving DecidableEq

def zstdHufCheck (weights : List Nat) (symbolCount : Nat) : ZstdHufCheck :=
  if symbolCount < 1 ∨ symbolCount > 256 then
    .err (S "MalformedHuffmanTree")
  else
    let ps := zstdPowerSum weights symbolCount
    if 2048 ≤ ps then .err (S "MalformedHuffmanTree")
    else
      let maxBits := if ps = 0 then 1 else zstdLog2N ps + 1
      let nextPower := 1 <<< maxBits
      let lastWeight := zstdLog2N (nextPower - ps) + 1
      .ok maxBits lastWeight

theorem zstdHuffmanCheck_spec (weights : List Nat) (symbolCount : Nat) :
    (symbolCount < 1 ∨ symbolCount > 256 →
      zstdHufCheck weights symbolCount = .err (S "MalformedHuffmanTree")) ∧
    (2048 ≤ zstdPowerSum weights symbolCount →
      zstdHufCheck weights symbolCount = .err (S "MalformedHuffmanTree")) ∧
    (1 ≤ symbolCount → symbolCount ≤ 256 →
      zstdPowerSum weights symbolCount = 0 →
      zstdHufCheck weights symbolCount = .ok 1 2) ∧
    zstdPowerSum weights 1 = 0 ∧
    zstdPowerSum [] symbolCount = 0 := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro hinv
    unfold zstdHufCheck
    rw [ite_eq_left hinv]
  · intro hps
    unfold zstdHufCheck
    by_cases hinv : symbolCount < 1 ∨ symbolCount > 256
    · rw [ite_eq_left hinv]
    · rw [ite_eq_right hinv, ite_eq_left hps]
  · intro h1 h2 hps0
    unfold zstdHufCheck
    have hinv : ¬ (symbolCount < 1 ∨ symbolCount > 256) := by omega
    rw [ite_eq_right hinv]
    have hpsnot : ¬ 2048 ≤ zstdPowerSum weights symbolCount := by omega
    rw [ite_eq_right hpsnot]
    simp [hps0, zstdLog2N]
  · simp [zstdPowerSum]
  · simp [zstdPowerSum]

/-! ## zigmemapi — allocation, resize, max scan, equality and filtering -/

def memAllocZeroed (count : Int) : Bytes :=
  if 0 < count then List.replicate count.toNat 0 else []

theorem memAllocZeroed_spec (count : Int) :
    (count ≤ 0 → memAllocZeroed count = []) ∧
    (0 < count →
      (memAllocZeroed count).length = count.toNat ∧
      ∀ b ∈ memAllocZeroed count, b = 0) := by
  constructor
  · intro h
    unfold memAllocZeroed
    have hn : ¬ 0 < count := by omega
    rw [ite_eq_right hn]
  · intro h
    unfold memAllocZeroed
    rw [ite_eq_left h]
    refine ⟨by simp, ?_⟩
    intro b hb
    have hmem := (List.mem_replicate.mp hb).2
    exact hmem

def memAllocResize (data : Bytes) (newLen : Int) : Bytes :=
  if newLen < (data.length : Int) then data.take newLen.toNat
  else if (data.length : Int) < newLen then
    data ++ List.replicate (newLen.toNat - data.length) 0
  else data

theorem memAllocResize_spec (data : Bytes) (newLen : Int) :
    (newLen < (data.length : Int) →
      memAllocResize data newLen = data.take newLen.toNat ∧
      (memAllocResize data newLen).length = min newLen.toNat data.length) ∧
    (newLen = (data.length : Int) →
      memAllocResize data newLen = data) ∧
    ((data.length : Int) < newLen →
      memAllocResize data newLen =
        data ++ List.replicate (newLen.toNat - data.length) 0 ∧
      (memAllocResize data newLen).length = newLen.toNat ∧
      ∀ b ∈ memAllocResize data newLen, b ∈ data ∨ b = 0) := by
  constructor
  · intro h
    unfold memAllocResize
    rw [ite_eq_left h]
    refine ⟨rfl, ?_⟩
    rw [List.length_take]
  · constructor
    · intro h
      unfold memAllocResize
      have h1 : ¬ newLen < (data.length : Int) := by omega
      have h2 : ¬ (data.length : Int) < newLen := by omega
      rw [ite_eq_right h1, ite_eq_right h2]
    · intro h
      unfold memAllocResize
      have h1 : ¬ newLen < (data.length : Int) := by omega
      rw [ite_eq_right h1, ite_eq_left h]
      refine ⟨rfl, ?_, ?_⟩
      · rw [List.length_append, List.length_replicate]
        have hto : data.length ≤ newLen.toNat := by omega
        have hsub : newLen.toNat - data.length + data.length = newLen.toNat := by
          omega
        rw [Nat.add_comm, hsub]
      · intro b hb
        rw [List.mem_append] at hb
        rcases hb with hb | hb
        · exact Or.inl hb
        · exact Or.inr (List.mem_replicate.mp hb).2

def memMaxScan (pre : List Int) : List Int → Int → Nat → Int × Nat
  | [], best, bi => (best, bi)
  | x :: xs, best, bi =>
      if best < x then memMaxScan (pre ++ [x]) xs x pre.length
      else memMaxScan (pre ++ [x]) xs best bi

def memFindMax (items : List Int) : Int :=
  match items with
  | [] => -1
  | x :: xs => Int.ofNat (memMaxScan [x] xs x 0).2

theorem memFindMax_spec (items : List Int) :
    memFindMax [] = -1 ∧
    memFindMax [7] = 0 ∧
    memFindMax [1, 5, 3] = 1 ∧
    memFindMax [5, 1, 5] = 0 ∧
    (items = [] → memFindMax items = -1) ∧
    (∀ x xs, items = x :: xs →
      memFindMax items = Int.ofNat (memMaxScan [x] xs x 0).2 ∧
      (memMaxScan [x] xs x 0).2 < items.length ∧
      items.getD (memMaxScan [x] xs x 0).2 0 =
        (memMaxScan [x] xs x 0).1 ∧
      (∀ p ∈ items, p ≤ (memMaxScan [x] xs x 0).1)) := by
  have hgetL : ∀ (pre rest : List Int) (i : Nat) (d : Int),
      i < pre.length → (pre ++ rest).getD i d = pre.getD i d := by
    intro pre rest i d hi
    rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
      List.getElem?_append]
    simp [hi]
  have hgetA : ∀ (pre rest : List Int) (d : Int),
      (pre ++ rest).getD pre.length d = rest.getD 0 d := by
    intro pre rest d
    rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
      List.getElem?_append_right (Nat.le_refl _)]
    simp
  have hspec : ∀ (rest : List Int) (pre : List Int) (best : Int)
      (bi : Nat),
      bi < pre.length → pre.getD bi 0 = best →
      (∀ p ∈ pre, p ≤ best) →
      (memMaxScan pre rest best bi).2 < (pre ++ rest).length ∧
      (pre ++ rest).getD (memMaxScan pre rest best bi).2 0 =
        (memMaxScan pre rest best bi).1 ∧
      (∀ p ∈ pre ++ rest, p ≤ (memMaxScan pre rest best bi).1) ∧
      bi ≤ (memMaxScan pre rest best bi).2 := by
    intro rest
    induction rest with
    | nil =>
        intro pre best bi hbi hget hmax
        have hred : memMaxScan pre [] best bi = (best, bi) := rfl
        rw [hred]
        refine ⟨?_, ?_, ?_, ?_⟩
        · simpa using hbi
        · simpa using hget
        · intro p hp
          exact hmax p (by simpa using hp)
        · exact Nat.le_refl bi
    | cons x xs ih =>
        intro pre best bi hbi hget hmax
        unfold memMaxScan
        by_cases hlt : best < x
        · rw [ite_eq_left hlt]
          have hbi' : pre.length < (pre ++ [x]).length := by simp
          have hget' : (pre ++ [x]).getD pre.length 0 = x := by
            rw [hgetA]
            simp
          have hmax' : ∀ p ∈ pre ++ [x], p ≤ x := by
            intro p hp
            rw [List.mem_append] at hp
            rcases hp with hp | hp
            · have := hmax p hp
              omega
            · simp at hp
              subst hp
              omega
          have hres := ih (pre ++ [x]) x pre.length hbi' hget' hmax'
          obtain ⟨h1, h2, h3, h4⟩ := hres
          refine ⟨?_, ?_, ?_, ?_⟩
          · simpa [List.append_assoc] using h1
          · simpa [List.append_assoc] using h2
          · intro p hp
            have hp' : p ∈ (pre ++ [x]) ++ xs := by
              simpa [List.append_assoc] using hp
            exact h3 p hp'
          · omega
        · rw [ite_eq_right hlt]
          have hxle : x ≤ best := by omega
          have hbi' : bi < (pre ++ [x]).length := by
            simp
            omega
          have hget' : (pre ++ [x]).getD bi 0 = best := by
            rw [hgetL pre [x] bi 0 hbi]
            exact hget
          have hmax' : ∀ p ∈ pre ++ [x], p ≤ best := by
            intro p hp
            rw [List.mem_append] at hp
            rcases hp with hp | hp
            · exact hmax p hp
            · simp at hp
              subst hp
              exact hxle
          have hres := ih (pre ++ [x]) best bi hbi' hget' hmax'
          obtain ⟨h1, h2, h3, h4⟩ := hres
          refine ⟨?_, ?_, ?_, ?_⟩
          · simpa [List.append_assoc] using h1
          · simpa [List.append_assoc] using h2
          · intro p hp
            have hp' : p ∈ (pre ++ [x]) ++ xs := by
              simpa [List.append_assoc] using hp
            exact h3 p hp'
          · exact h4
  refine ⟨by decide, by decide, by decide, by decide, ?_, ?_⟩
  · intro h
    subst h
    simp [memFindMax]
  · intro x xs h
    subst h
    have hspecx := hspec xs [x] x 0 (by simp)
      (by rfl) (by intro p hp; simp at hp; subst hp; omega)
    simp only [memFindMax]
    refine ⟨trivial, ?_, ?_, ?_⟩
    · simpa using hspecx.1
    · simpa using hspecx.2.1
    · intro p hp
      have hp' : p ∈ ([x] : List Int) ++ xs := by simpa using hp
      exact hspecx.2.2.1 p hp'

def memFilterNonempty : List Str → List Str
  | [] => []
  | p :: ps =>
      if p.length = 0 then memFilterNonempty ps
      else p :: memFilterNonempty ps

def memAllEqual : List Nat → Nat → Bool
  | [], _ => true
  | x :: xs, v => if x = v then memAllEqual xs v else false

theorem memAllEqual_filter_spec (items : List Nat) (value : Nat)
    (parts : List Str) :
    (memAllEqual items value = true ↔ ∀ x ∈ items, x = value) ∧
    (∀ p ∈ memFilterNonempty parts, p.length ≠ 0) ∧
    (∀ p ∈ parts, p.length ≠ 0 → p ∈ memFilterNonempty parts) ∧
    (memFilterNonempty parts).length ≤ parts.length ∧
    memFilterNonempty [] = [] := by
  have hall : memAllEqual items value = true ↔
      ∀ x ∈ items, x = value := by
    induction items with
    | nil => simp [memAllEqual]
    | cons x xs ih =>
        unfold memAllEqual
        by_cases hx : x = value
        · rw [ite_eq_left hx]
          simp [hx, ih]
        · rw [ite_eq_right hx]
          simp [hx]
  have hfilt : ∀ (ps : List Str),
      (∀ p ∈ memFilterNonempty ps, p.length ≠ 0) ∧
      (∀ p ∈ ps, p.length ≠ 0 → p ∈ memFilterNonempty ps) ∧
      (memFilterNonempty ps).length ≤ ps.length := by
    intro ps
    induction ps with
    | nil =>
        simp [memFilterNonempty]
    | cons p ps ih =>
        unfold memFilterNonempty
        by_cases hp : p.length = 0
        · rw [ite_eq_left hp]
          refine ⟨?_, ?_, ?_⟩
          · exact ih.1
          · intro q hq hqn
            simp only [List.mem_cons] at hq
            rcases hq with rfl | hq
            · exact absurd hp hqn
            · exact ih.2.1 q hq hqn
          · have := ih.2.2
            simp
            omega
        · rw [ite_eq_right hp]
          refine ⟨?_, ?_, ?_⟩
          · intro q hq
            simp only [List.mem_cons] at hq
            rcases hq with rfl | hq
            · exact hp
            · exact ih.1 q hq
          · intro q hq hqn
            simp only [List.mem_cons] at hq
            rcases hq with rfl | hq
            · simp
            · exact List.mem_cons_of_mem p (ih.2.1 q hq hqn)
          · have := ih.2.2
            simp [this]
  exact ⟨hall, hfilt parts |>.1, hfilt parts |>.2.1,
    hfilt parts |>.2.2, rfl⟩

/-! ## zprocess2 — iterator take-all, environment lookup, aliases/errors -/

structure Proc2ArgIter where
  args : List Str
  index : Int
  deriving DecidableEq

def proc2ArgsNext (it : Proc2ArgIter) : Option Str × Proc2ArgIter :=
  if it.index < 0 ∨ (it.args.length : Int) ≤ it.index then (none, it)
  else (atI it.args it.index, ⟨it.args, it.index + 1⟩)

def proc2ArgsTakeAll : Nat → Proc2ArgIter → List Str × Proc2ArgIter
  | 0, it => ([], it)
  | n + 1, it =>
      match proc2ArgsNext it with
      | (none, it') => ([], it')
      | (some s, it') =>
          let rest := proc2ArgsTakeAll n it'
          (s :: rest.1, rest.2)

theorem proc2ArgsTakeAll_spec (args : List Str) (extra : Nat) :
    (proc2ArgsTakeAll (args.length + extra) ⟨args, 0⟩).1 = args ∧
    (proc2ArgsTakeAll (args.length + extra) ⟨args, 0⟩).2.args = args ∧
    (proc2ArgsTakeAll (args.length + extra) ⟨args, 0⟩).2.index =
      (args.length : Int) ∧
    (proc2ArgsTakeAll 0 ⟨args, 0⟩).1 = [] := by
  have hgen : ∀ (fuel : Nat) (it : Proc2ArgIter),
      0 ≤ it.index → it.index ≤ (it.args.length : Int) →
      it.args.length ≤ it.index.toNat + fuel →
      (proc2ArgsTakeAll fuel it).1 = it.args.drop it.index.toNat ∧
      (proc2ArgsTakeAll fuel it).2.args = it.args ∧
      (proc2ArgsTakeAll fuel it).2.index = (it.args.length : Int) := by
    intro fuel
    induction fuel with
    | zero =>
        intro it h0 hle hrem
        have hidx : it.index = (it.args.length : Int) := by omega
        refine ⟨?_, rfl, hidx⟩
        simp only [proc2ArgsTakeAll]
        symm
        rw [List.drop_eq_nil_iff]
        rw [hidx, Int.toNat_natCast]
        exact Nat.le_refl _
    | succ n ih =>
        intro it h0 hle hrem
        by_cases hlt : it.index < (it.args.length : Int)
        · have hcond : ¬ (it.index < 0 ∨ (it.args.length : Int) ≤ it.index) :=
            by omega
          have hidxlt : it.index.toNat < it.args.length := by omega
          have hnext : proc2ArgsNext it =
              (some it.args[it.index.toNat], ⟨it.args, it.index + 1⟩) := by
            unfold proc2ArgsNext
            rw [ite_eq_right hcond, atI_of_nonneg it.args it.index h0]
            rw [List.getElem?_eq_getElem hidxlt]
          unfold proc2ArgsTakeAll
          rw [hnext]
          dsimp only
          have hto1 : (it.index + 1).toNat = it.index.toNat + 1 := by
            have hto := Int.toNat_of_nonneg h0
            omega
          have h0' : 0 ≤ ({ args := it.args, index := it.index + 1 } :
              Proc2ArgIter).index := by
            change 0 ≤ it.index + 1
            omega
          have hle' : ({ args := it.args, index := it.index + 1 } :
              Proc2ArgIter).index ≤
              ({ args := it.args, index := it.index + 1 } :
                Proc2ArgIter).args.length := by
            change it.index + 1 ≤ (it.args.length : Int)
            omega
          have hrem' : it.args.length ≤
              ({ args := it.args, index := it.index + 1 } :
                Proc2ArgIter).index.toNat + n := by
            change it.args.length ≤ (it.index + 1).toNat + n
            omega
          have restSpec := ih ⟨it.args, it.index + 1⟩ h0' hle' hrem'
          refine ⟨?_, ?_, ?_⟩
          · rw [restSpec.1, hto1]
            exact (List.drop_eq_getElem_cons hidxlt).symm
          · rw [restSpec.2.1]
          · exact restSpec.2.2
        · have hidx : it.index = (it.args.length : Int) := by omega
          have hcond : it.index < 0 ∨ (it.args.length : Int) ≤ it.index := by
            omega
          have hnext : proc2ArgsNext it = (none, it) := by
            unfold proc2ArgsNext
            rw [ite_eq_left hcond]
          unfold proc2ArgsTakeAll
          rw [hnext]
          dsimp only
          refine ⟨?_, rfl, hidx⟩
          symm
          rw [List.drop_eq_nil_iff]
          rw [hidx, Int.toNat_natCast]
          exact Nat.le_refl _
  have h0 : 0 ≤ ({ args := args, index := 0 } : Proc2ArgIter).index := by
    change 0 ≤ (0 : Int)
    decide
  have hle : ({ args := args, index := 0 } : Proc2ArgIter).index ≤
      ({ args := args, index := 0 } : Proc2ArgIter).args.length := by
    change (0 : Int) ≤ (args.length : Int)
    exact Int.ofNat_le.mpr (Nat.zero_le _)
  have hrem : args.length ≤
      ({ args := args, index := 0 } : Proc2ArgIter).index.toNat +
        (args.length + extra) := by
    change args.length ≤ 0 + (args.length + extra)
    rw [Nat.zero_add]
    exact Nat.le_add_right _ _
  have h := hgen (args.length + extra) ⟨args, 0⟩ h0 hle hrem
  refine ⟨?_, h.2.1, h.2.2, ?_⟩
  · simpa using h.1
  · rfl

def procEnvGetAll (lookup : Str → Option Str) : List Str → List Str
  | [] => []
  | n :: ns =>
      (match lookup n with
       | some v => v
       | none => []) :: procEnvGetAll lookup ns

theorem proc2EnvGetAll_spec (lookup : Str → Option Str) (names : List Str) :
    procEnvGetAll lookup [] = [] ∧
    (∀ n ns, procEnvGetAll lookup (n :: ns) =
      (match lookup n with
       | some v => v
       | none => []) :: procEnvGetAll lookup ns) ∧
    (procEnvGetAll lookup names).length = names.length ∧
    (∀ n, procEnvGetAll lookup [n] =
      [match lookup n with
       | some v => v
       | none => []]) := by
  have hlen : ∀ ns, (procEnvGetAll lookup ns).length = ns.length := by
    intro ns
    induction ns with
    | nil => rfl
    | cons n ns ih =>
        simp [procEnvGetAll, ih]
  exact ⟨rfl, fun _ _ => rfl, hlen names,
    fun n => by
      cases h : lookup n with
      | none => simp [procEnvGetAll, h]
      | some v => simp [procEnvGetAll, h]⟩

structure Proc2Err where
  kind : Str
  message : Str
  deriving DecidableEq

def proc2LockMemoryErr : Proc2Err :=
  ⟨S "unsupported",
    S "process.lockMemory is not exposed by the X runtime"⟩

def proc2UnlockMemoryErr : Proc2Err :=
  ⟨S "unsupported",
    S "process.unlockMemory is not exposed by the X runtime"⟩

def proc2ProtectMemoryErr (protection : Str) : Proc2Err :=
  if protection.length = 0 then
    ⟨S "invalid_input", S "empty memory protection"⟩
  else
    ⟨S "unsupported",
      S "process.protectMemory is not exposed by the X runtime"⟩

def proc2RaiseFdLimitErr : Proc2Err :=
  ⟨S "unsupported",
    S "process.raiseFileDescriptorLimit is not exposed by the X runtime"⟩

def proc2TotalSystemMemoryErr : Proc2Err :=
  ⟨S "unsupported",
    S "process.totalSystemMemory is not exposed by the X runtime"⟩

def proc2FatalErr (message : Str) : Proc2Err :=
  ⟨S "invalid_state", message⟩

def proc2LockMemoryAllErr : Proc2Err := proc2LockMemoryErr
def proc2UnlockMemoryAllErr : Proc2Err := proc2UnlockMemoryErr

def proc2CreateBlockPosixModel {α : Type}
    (encode : α → Bytes) (m : α) : Bytes := encode m
def proc2CreateBlockWindowsModel {α : Type}
    (encode : α → Bytes) (m : α) : Bytes := encode m
def proc2PutBlockPosixModel {α : Type}
    (put : α → Bytes → α) (m : α) (d : Bytes) : α := put m d
def proc2PutBlockWindowsModel {α : Type}
    (put : α → Bytes → α) (m : α) (d : Bytes) : α := put m d

theorem proc2EnvAliasError_spec (protection : Str) (message : Str) :
    (protection.length = 0 →
      proc2ProtectMemoryErr protection =
        ⟨S "invalid_input", S "empty memory protection"⟩) ∧
    (protection.length ≠ 0 →
      proc2ProtectMemoryErr protection =
        ⟨S "unsupported",
          S "process.protectMemory is not exposed by the X runtime"⟩) ∧
    proc2LockMemoryAllErr = proc2LockMemoryErr ∧
    proc2UnlockMemoryAllErr = proc2UnlockMemoryErr ∧
    proc2LockMemoryErr.kind = S "unsupported" ∧
    proc2LockMemoryErr.message =
      S "process.lockMemory is not exposed by the X runtime" ∧
    proc2UnlockMemoryErr.message =
      S "process.unlockMemory is not exposed by the X runtime" ∧
    proc2RaiseFdLimitErr.message =
      S "process.raiseFileDescriptorLimit is not exposed by the X runtime" ∧
    proc2TotalSystemMemoryErr.message =
      S "process.totalSystemMemory is not exposed by the X runtime" ∧
    (proc2FatalErr message).kind = S "invalid_state" ∧
    (proc2FatalErr message).message = message ∧
    (∀ (α : Type) (encode : α → Bytes) (m : α),
      proc2CreateBlockWindowsModel encode m =
        proc2CreateBlockPosixModel encode m) ∧
    (∀ (α : Type) (put : α → Bytes → α) (m : α) (d : Bytes),
      proc2PutBlockWindowsModel put m d =
        proc2PutBlockPosixModel put m d) := by
  refine ⟨?_, ?_, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro h
    unfold proc2ProtectMemoryErr
    rw [ite_eq_left h]
  · intro h
    unfold proc2ProtectMemoryErr
    rw [ite_eq_right h]
  · intro α encode m; rfl
  · intro α put m d; rfl


/-! ## zigsrc — primitive names, uint parts, semver validation, hex/escape -/

def zigSrcPrimitiveBase : List Str :=
  [S "anyerror", S "anyframe", S "anyopaque", S "bool", S "c_char",
   S "c_int", S "c_long", S "c_longdouble", S "c_longlong", S "c_short",
   S "c_uint", S "c_ulong", S "c_ulonglong", S "c_ushort",
   S "comptime_bool", S "comptime_float", S "comptime_int", S "f128",
   S "f16", S "f32", S "f64", S "f80", S "isize", S "noreturn",
   S "type", S "usize", S "void"]

def zigSrcIntNamesFrom : Nat → List Str
  | 0 => []
  | n + 1 => zigSrcIntNamesFrom n ++
      [S "i" ++ decNat n, S "u" ++ decNat n]

def zigSrcIntNames : List Str := zigSrcIntNamesFrom 128

def zigSrcPrimitiveNames : List Str :=
  zigSrcPrimitiveBase ++ zigSrcIntNames

theorem zigsrcPrimitiveNames_spec :
    zigSrcPrimitiveBase.length = 27 ∧
    zigSrcIntNames.length = 256 ∧
    zigSrcPrimitiveNames.length = 283 ∧
    S "anyerror" ∈ zigSrcPrimitiveNames ∧
    S "usize" ∈ zigSrcPrimitiveNames ∧
    (∀ n < 128,
      S "i" ++ decNat n ∈ zigSrcPrimitiveNames ∧
      S "u" ++ decNat n ∈ zigSrcPrimitiveNames) ∧
    (∀ b ∈ zigSrcPrimitiveBase, b ∈ zigSrcPrimitiveNames) := by
  have hlenInt : ∀ n, (zigSrcIntNamesFrom n).length = 2 * n := by
    intro n
    induction n with
    | zero => simp [zigSrcIntNamesFrom]
    | succ k ih =>
        simp [zigSrcIntNamesFrom, ih]
        omega
  have hmem : ∀ k n, n < k →
      S "i" ++ decNat n ∈ zigSrcIntNamesFrom k ∧
      S "u" ++ decNat n ∈ zigSrcIntNamesFrom k := by
    intro k
    induction k with
    | zero => intro n hn; omega
    | succ k ih =>
        intro n hn
        by_cases hnk : n = k
        · subst hnk
          simp [zigSrcIntNamesFrom]
        · have hlt : n < k := by omega
          have hs := ih n hlt
          simp [zigSrcIntNamesFrom, hs.1, hs.2]
  have hbase : ∀ b ∈ zigSrcPrimitiveBase, b ∈ zigSrcPrimitiveNames := by
    intro b hb
    exact List.mem_append.mpr (Or.inl hb)
  refine ⟨by decide, ?_, ?_, ?_, ?_, ?_, hbase⟩
  · rw [zigSrcIntNames]
    simpa using hlenInt 128
  · rw [zigSrcPrimitiveNames, List.length_append, zigSrcIntNames]
    have hb : zigSrcPrimitiveBase.length = 27 := by decide
    have hi := hlenInt 128
    rw [hb]
    show 27 + (zigSrcIntNamesFrom 128).length = 283
    rw [hi]
  · exact hbase (S "anyerror") (by decide)
  · exact hbase (S "usize") (by decide)
  · intro n hn
    have hs := hmem 128 n hn
    constructor
    · exact List.mem_append.mpr (Or.inr hs.1)
    · exact List.mem_append.mpr (Or.inr hs.2)

inductive SrcParseRes where
  | ok (n : Nat)
  | err (msg : Str)
  deriving DecidableEq

def zigSrcAllDigits (text : Str) : Bool :=
  if text = [] then false
  else text.all (fun c => decide (48 ≤ c ∧ c ≤ 57))

def zigSrcParseDecimalAux (acc : Nat) : List Nat → Nat
  | [] => acc
  | d :: ds => zigSrcParseDecimalAux (acc * 10 + (d - 48)) ds

def zigSrcParseDecimal (text : List Nat) : Nat :=
  zigSrcParseDecimalAux 0 text

def zigSrcParseUintPart (text : Str) : SrcParseRes :=
  if zigSrcAllDigits text = false then
    .err (S "zigsrc: invalid version component")
  else if 1 < text.length ∧ text.getD 0 0 = 48 then
    .err (S "zigsrc: invalid leading zero in version component")
  else .ok (zigSrcParseDecimal text)

theorem zigsrcParseUintPart_spec :
    zigSrcParseUintPart [] =
      .err (S "zigsrc: invalid version component") ∧
    zigSrcParseUintPart (S "01") =
      .err (S "zigsrc: invalid leading zero in version component") ∧
    zigSrcParseUintPart (S "1a") =
      .err (S "zigsrc: invalid version component") ∧
    zigSrcParseUintPart (S "0") = .ok 0 ∧
    zigSrcParseUintPart (S "12") = .ok 12 ∧
    zigSrcParseUintPart (S "999") = .ok 999 ∧
    (∀ rest, zigSrcAllDigits (48 :: rest) = true → rest ≠ [] →
      zigSrcParseUintPart (48 :: rest) =
        .err (S "zigsrc: invalid leading zero in version component")) ∧
    (∀ c rest, ¬ (48 ≤ c ∧ c ≤ 57) →
      zigSrcParseUintPart (c :: rest) =
        .err (S "zigsrc: invalid version component")) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    ?_, ?_⟩
  · intro rest hall hne
    unfold zigSrcParseUintPart
    have hnf : ¬ (zigSrcAllDigits (48 :: rest) = false) := by
      rw [hall]; decide
    rw [ite_eq_right hnf]
    have hcond : 1 < (48 :: rest).length ∧ (48 :: rest).getD 0 0 = 48 := by
      cases rest with
      | nil => contradiction
      | cons r rs => simp
    rw [ite_eq_left hcond]
  · intro c rest hnd
    unfold zigSrcParseUintPart
    have hall : zigSrcAllDigits (c :: rest) = false := by
      unfold zigSrcAllDigits
      simp [hnd]
    rw [ite_eq_left hall]

def zigSrcSemverIdentChar (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨
    (97 ≤ c ∧ c ≤ 122) ∨ c = 45)

def zigSrcPartAllIdent (part : Str) : Bool :=
  part.all zigSrcSemverIdentChar

def zigSrcValidateParts (numeric : Bool) : List Str → XRes Bool
  | [] => .ok true
  | p :: ps =>
      if p = [] then
        .err (S "zigsrc: empty version identifier")
      else if zigSrcPartAllIdent p = false then
        .err (S "zigsrc: invalid character in version identifier")
      else if numeric && zigSrcAllDigits p then
        match zigSrcParseUintPart p with
        | .ok _ => zigSrcValidateParts numeric ps
        | .err m => .err m
      else zigSrcValidateParts numeric ps

theorem zigsrcSemverValidateParts_spec (numeric : Bool) (parts : List Str) :
    (parts = [] → zigSrcValidateParts numeric parts = .ok true) ∧
    (∀ p ps, parts = p :: ps → p = [] →
      zigSrcValidateParts numeric parts =
        .err (S "zigsrc: empty version identifier")) ∧
    (∀ p ps, parts = p :: ps → p ≠ [] → zigSrcPartAllIdent p = false →
      zigSrcValidateParts numeric parts =
        .err (S "zigsrc: invalid character in version identifier")) ∧
    (∀ p ps, parts = p :: ps → p ≠ [] → zigSrcPartAllIdent p = true →
      ¬ (numeric = true ∧ zigSrcAllDigits p = true) →
      zigSrcValidateParts numeric parts = zigSrcValidateParts numeric ps) ∧
    (∀ p ps, parts = p :: ps → p ≠ [] → zigSrcPartAllIdent p = true →
      numeric = true → zigSrcAllDigits p = true →
      zigSrcValidateParts numeric parts =
        (match zigSrcParseUintPart p with
         | .ok _ => zigSrcValidateParts numeric ps
         | .err m => .err m)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h
    subst h
    rfl
  · intro p ps h hp
    subst h
    conv => lhs; unfold zigSrcValidateParts
    rw [ite_eq_left hp]
  · intro p ps h hp hall
    subst h
    conv => lhs; unfold zigSrcValidateParts
    rw [ite_eq_right hp]
    have hc : zigSrcPartAllIdent p = false := hall
    rw [ite_eq_left hc]
  · intro p ps h hp hall hna
    subst h
    conv => lhs; unfold zigSrcValidateParts
    rw [ite_eq_right hp]
    have hfalse : ¬ (zigSrcPartAllIdent p = false) := by
      rw [hall]; decide
    rw [ite_eq_right hfalse]
    have hcond : ¬ ((numeric && zigSrcAllDigits p) = true) := by
      intro hc
      apply hna
      constructor
      · cases numeric with
        | false => simp at hc
        | true => rfl
      · cases numeric with
        | false => simp at hc
        | true =>
            simpa using hc
    rw [ite_eq_right hcond]
  · intro p ps h hp hall hnum hdig
    subst h
    conv => lhs; unfold zigSrcValidateParts
    rw [ite_eq_right hp]
    have hfalse : ¬ (zigSrcPartAllIdent p = false) := by
      rw [hall]; decide
    rw [ite_eq_right hfalse]
    have hcond : (numeric && zigSrcAllDigits p) = true := by
      rw [hnum, hdig]; rfl
    rw [ite_eq_left hcond]

def zigSrcHexValue (c : Nat) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then Int.ofNat (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then Int.ofNat (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then Int.ofNat (c - 55)
  else -1

theorem zigsrcHexValue_spec (c : Nat) :
    (48 ≤ c → c ≤ 57 → zigSrcHexValue c = Int.ofNat (c - 48)) ∧
    (97 ≤ c → c ≤ 102 → zigSrcHexValue c = Int.ofNat (c - 87)) ∧
    (65 ≤ c → c ≤ 70 → zigSrcHexValue c = Int.ofNat (c - 55)) ∧
    ((c < 48 ∨ (57 < c ∧ c < 65) ∨ (70 < c ∧ c < 97) ∨ 102 < c) →
      zigSrcHexValue c = -1) ∧
    zigSrcHexValue 48 = 0 ∧ zigSrcHexValue 57 = 9 ∧
    zigSrcHexValue 97 = 10 ∧ zigSrcHexValue 70 = 15 ∧
    zigSrcHexValue 103 = -1 := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide, by decide⟩
  · intro h1 h2
    unfold zigSrcHexValue
    rw [ite_eq_left ⟨h1, h2⟩]
  · intro h1 h2
    unfold zigSrcHexValue
    have n1 : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
    rw [ite_eq_right n1, ite_eq_left ⟨h1, h2⟩]
  · intro h1 h2
    unfold zigSrcHexValue
    have n1 : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
    have n2 : ¬ (97 ≤ c ∧ c ≤ 102) := by omega
    rw [ite_eq_right n1, ite_eq_right n2, ite_eq_left ⟨h1, h2⟩]
  · intro h
    unfold zigSrcHexValue
    have n1 : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
    have n2 : ¬ (97 ≤ c ∧ c ≤ 102) := by omega
    have n3 : ¬ (65 ≤ c ∧ c ≤ 70) := by omega
    rw [ite_eq_right n1, ite_eq_right n2, ite_eq_right n3]

def zigSrcPad2With (hexOf : Nat → Str) (v : Nat) : Str :=
  if v < 16 then 48 :: hexOf v else hexOf v

def zigSrcEscapeCharWith (hexOf : Nat → Str) (ch : Nat) : Str :=
  if ch = 10 then [92, 110]
  else if ch = 13 then [92, 114]
  else if ch = 9 then [92, 116]
  else if ch = 92 then [92, 92]
  else if ch = 39 then [92, 39]
  else if ch = 34 then [92, 34]
  else if 32 ≤ ch ∧ ch ≤ 126 then [ch]
  else if ch ≤ 255 then [92, 120] ++ zigSrcPad2With hexOf ch
  else [92, 117, 123] ++ hexOf ch ++ [125]

def zigSrcFmtCharWith (hexOf : Nat → Str) (ch : Nat)
    (inString : Bool) : Str :=
  if inString ∧ ch = 34 then [34]
  else zigSrcEscapeCharWith hexOf ch

theorem zigsrcEscapeAndFmt_laws (hexOf : Nat → Str) :
    (∀ c, 127 ≤ c → c ≤ 255 →
      zigSrcEscapeCharWith hexOf c =
        [92, 120] ++ zigSrcPad2With hexOf c) ∧
    (∀ c, 255 < c →
      zigSrcEscapeCharWith hexOf c =
        [92, 117, 123] ++ hexOf c ++ [125]) ∧
    (∀ c, 32 ≤ c → c ≤ 126 → c ≠ 92 → c ≠ 39 → c ≠ 34 →
      zigSrcEscapeCharWith hexOf c = [c]) ∧
    (zigSrcFmtCharWith hexOf 34 true = [34]) ∧
    (zigSrcFmtCharWith hexOf 34 false = [92, 34]) ∧
    (∀ c inString, c ≠ 34 →
      zigSrcFmtCharWith hexOf c inString = zigSrcEscapeCharWith hexOf c) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro c h1 h2
    unfold zigSrcEscapeCharWith
    rw [ite_eq_right (by omega : ¬ c = 10),
      ite_eq_right (by omega : ¬ c = 13),
      ite_eq_right (by omega : ¬ c = 9),
      ite_eq_right (by omega : ¬ c = 92),
      ite_eq_right (by omega : ¬ c = 39),
      ite_eq_right (by omega : ¬ c = 34),
      ite_eq_right (by omega : ¬ (32 ≤ c ∧ c ≤ 126)),
      ite_eq_left h2]
  · intro c h
    unfold zigSrcEscapeCharWith
    rw [ite_eq_right (by omega : ¬ c = 10),
      ite_eq_right (by omega : ¬ c = 13),
      ite_eq_right (by omega : ¬ c = 9),
      ite_eq_right (by omega : ¬ c = 92),
      ite_eq_right (by omega : ¬ c = 39),
      ite_eq_right (by omega : ¬ c = 34),
      ite_eq_right (by omega : ¬ (32 ≤ c ∧ c ≤ 126)),
      ite_eq_right (by omega : ¬ c ≤ 255)]
  · intro c h1 h2 h92 h39 h34
    unfold zigSrcEscapeCharWith
    rw [ite_eq_right (by omega : ¬ c = 10),
      ite_eq_right (by omega : ¬ c = 13),
      ite_eq_right (by omega : ¬ c = 9),
      ite_eq_right (by omega : ¬ c = 92),
      ite_eq_right (by omega : ¬ c = 39),
      ite_eq_right (by omega : ¬ c = 34),
      ite_eq_left ⟨h1, h2⟩]
  · unfold zigSrcFmtCharWith
    rw [ite_eq_left (by decide : true ∧ 34 = 34)]
  · unfold zigSrcFmtCharWith zigSrcEscapeCharWith
    rw [ite_eq_right (by decide : ¬ (false ∧ 34 = 34))]
    rw [ite_eq_right (by decide : ¬ 34 = 10),
      ite_eq_right (by decide : ¬ 34 = 13),
      ite_eq_right (by decide : ¬ 34 = 9),
      ite_eq_right (by decide : ¬ 34 = 92),
      ite_eq_right (by decide : ¬ 34 = 39),
      ite_eq_left (by decide : 34 = 34)]
  · intro c inString h34
    unfold zigSrcFmtCharWith
    rw [ite_eq_right (by intro hc; exact h34 hc.2)]

/-! ## zigcryptoapi — certificate accessors, zeroing, OID part parsing -/

structure CryptoCert where
  commonName : Str
  issuerName : Str
  subjectName : Str
  pubKey : Nat
  signature : Bytes
  raw : Bytes
  rawTbs : Bytes
  dnsNames : List Str
  deriving DecidableEq

def cryptoParsedCommonName (c : CryptoCert) : Str := c.commonName
def cryptoParsedIssuer (c : CryptoCert) : Str := c.issuerName
def cryptoParsedSubject (c : CryptoCert) : Str := c.subjectName
def cryptoParsedPubKey (c : CryptoCert) : Nat := c.pubKey
def cryptoParsedSignature (c : CryptoCert) : Bytes := c.signature
def cryptoParsedSlice (c : CryptoCert) : Bytes := c.raw
def cryptoParsedSubjectAltName (c : CryptoCert) : List Str := c.dnsNames
def cryptoParsedMessage (c : CryptoCert) : Bytes := c.rawTbs
def cryptoCertificateContents (c : CryptoCert) : Bytes := c.raw

theorem cryptoCert_accessors_spec (c : CryptoCert) :
    cryptoParsedCommonName c = c.commonName ∧
    cryptoParsedIssuer c = c.issuerName ∧
    cryptoParsedSubject c = c.subjectName ∧
    cryptoParsedPubKey c = c.pubKey ∧
    cryptoParsedSignature c = c.signature ∧
    cryptoParsedSlice c = c.raw ∧
    cryptoCertificateContents c = c.raw ∧
    cryptoParsedSlice c = cryptoCertificateContents c ∧
    cryptoParsedSubjectAltName c = c.dnsNames ∧
    cryptoParsedMessage c = c.rawTbs := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

def cryptoSecureZero (data : Bytes) : Bytes :=
  List.replicate data.length 0

structure CryptoBitString where
  bitLength : Nat
  deriving DecidableEq

def cryptoBitStringBitLen (bits : CryptoBitString) : Nat := bits.bitLength

theorem cryptoSecureZeroAndBitLen_laws (data : Bytes)
    (bits : CryptoBitString) :
    (cryptoSecureZero data).length = data.length ∧
    (∀ b ∈ cryptoSecureZero data, b = 0) ∧
    (data = [] → cryptoSecureZero data = []) ∧
    cryptoBitStringBitLen bits = bits.bitLength := by
  refine ⟨by simp [cryptoSecureZero], ?_, ?_, rfl⟩
  · intro b hb
    exact (List.mem_replicate.mp hb).2
  · intro h
    subst h
    simp [cryptoSecureZero]

def cryptoParseOidParts (parseInt : Str → Option Int) :
    List Str → XRes (List Int)
  | [] => .ok []
  | p :: ps =>
      match parseInt p with
      | none => .err (S "zigcryptoapi: invalid oid component")
      | some n =>
          match cryptoParseOidParts parseInt ps with
          | .ok ns => .ok (n :: ns)
          | .err e => .err e

theorem cryptoOidPartsParse_spec (parseInt : Str → Option Int) :
    cryptoParseOidParts parseInt [] = .ok [] ∧
    (∀ p ps, parseInt p = none →
      cryptoParseOidParts parseInt (p :: ps) =
        .err (S "zigcryptoapi: invalid oid component")) ∧
    (∀ p ps n, parseInt p = some n → ∀ ns,
      cryptoParseOidParts parseInt ps = .ok ns →
      cryptoParseOidParts parseInt (p :: ps) = .ok (n :: ns)) ∧
    (∀ p ps n, parseInt p = some n → ∀ e,
      cryptoParseOidParts parseInt ps = .err e →
      cryptoParseOidParts parseInt (p :: ps) = .err e) ∧
    (∀ p n, parseInt p = some n →
      cryptoParseOidParts parseInt [p] = .ok [n]) ∧
    (∀ p, parseInt p = none →
      cryptoParseOidParts parseInt [p] =
        .err (S "zigcryptoapi: invalid oid component")) := by
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_⟩
  · intro p ps hp
    unfold cryptoParseOidParts
    rw [hp]
  · intro p ps n hp ns htail
    unfold cryptoParseOidParts
    rw [hp, htail]
  · intro p ps n hp e htail
    unfold cryptoParseOidParts
    rw [hp, htail]
  · intro p n hp
    unfold cryptoParseOidParts
    rw [hp]
    simp [cryptoParseOidParts]
  · intro p hp
    unfold cryptoParseOidParts
    rw [hp]

end XDesign.Stdlib.CompatZigMoreE
