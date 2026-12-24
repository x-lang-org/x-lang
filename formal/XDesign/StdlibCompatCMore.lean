/-
  XDesign.Stdlib.CompatCMore
  --------------------------
  Lean 4 models and machine-checked contracts for additional pure helpers
  in X's C-compatibility layer (`stdlib/ext/compat-c/`):

  * `fenvx.x`   — C23 ties-away rounding mode constants and dispatch
  * `cfloat.x`  — binary64 NaN bit patterns, sentinels and runtime predicate
  * `cstddef.x` — alignment, `offsetof`, `layout_size`, `alignas`, `alignof`
  * `ciso646.x` — alternative operator spellings (`and_eq`, `bitor`, ...)
  * `stdint.x`  — fixed-width conversion pass-throughs and version constant

  Integer arithmetic uses Lean's `Int` with `Int.tmod` to match the X/C
  truncating remainder (same sign as the dividend).  Arrays of `integer`
  are modelled as `List Int`; the mutable single-element `slot` parameter of
  `ciso646` is modelled as the value held at index 0.  Runtime failure /
  `Result.error` paths become explicit `Option` / `CstddefResult` constructors;
  error message strings and 64-bit signed overflow are abstracted.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.CompatCMore

/-! ## `fenvx.x` — C23 ties-away rounding direction -/

/-- Rounding mode constants from `stdlib/ext/compat-c/fenvx.x:16-20`. -/
def FENVX_TONEARESTFROMZERO : Int := 256
def FENVX_DOWNWARD : Int := 768
def FENVX_TONEAREST : Int := 0
def FENVX_UPWARD : Int := 1024
def FENVX_TOWARDZERO : Int := 3072

/-- The five rounding directions, in source dispatch order. -/
inductive FenvxOp | tiesAway | toEven | down | up | toZero
  deriving DecidableEq, Repr

/-- Numeric mode code attached to each operation. -/
def FenvxOp.code : FenvxOp → Int
  | .tiesAway => FENVX_TONEARESTFROMZERO
  | .toEven => FENVX_TONEAREST
  | .down => FENVX_DOWNWARD
  | .up => FENVX_UPWARD
  | .toZero => FENVX_TOWARDZERO

/-- Mapping from `fenvx` mode code to the corresponding `math.round_mode`
    selector code (`stdlib/core/math/math.x:1096-1110`:
    0 = roundeven, 1 = floor, 2 = ceil, 3 = trunc, 4 = round). -/
def FenvxOp.mathCode : FenvxOp → Int
  | .tiesAway => 4
  | .toEven => 0
  | .down => 1
  | .up => 2
  | .toZero => 3

/-- Model of the source if-chain dispatch in `fenvx_round_mode`
    (`fenvx.x:25-43`); `none` represents `_runtime_fail`. -/
def fenvxOpOfMode (mode : Int) : Option FenvxOp :=
  if mode = FENVX_TONEARESTFROMZERO then some .tiesAway
  else if mode = FENVX_TONEAREST then some .toEven
  else if mode = FENVX_DOWNWARD then some .down
  else if mode = FENVX_UPWARD then some .up
  else if mode = FENVX_TOWARDZERO then some .toZero
  else none

/-- Each operation's code decodes back to itself. -/
theorem fenvxOpOfMode_code (op : FenvxOp) :
    fenvxOpOfMode op.code = some op := by
  cases op <;> decide

/-- Any successful decode yields the mode equal to the operation's code. -/
theorem fenvxOpOfMode_some_code (mode : Int) (op : FenvxOp)
    (h : fenvxOpOfMode mode = some op) : mode = op.code := by
  unfold fenvxOpOfMode at h
  by_cases h1 : mode = FENVX_TONEARESTFROMZERO
  · rw [ite_eq_left h1] at h
    injection h with h'
    subst h'
    exact h1
  · rw [ite_eq_right h1] at h
    by_cases h2 : mode = FENVX_TONEAREST
    · rw [ite_eq_left h2] at h
      injection h with h'
      subst h'
      exact h2
    · rw [ite_eq_right h2] at h
      by_cases h3 : mode = FENVX_DOWNWARD
      · rw [ite_eq_left h3] at h
        injection h with h'
        subst h'
        exact h3
      · rw [ite_eq_right h3] at h
        by_cases h4 : mode = FENVX_UPWARD
        · rw [ite_eq_left h4] at h
          injection h with h'
          subst h'
          exact h4
        · rw [ite_eq_right h4] at h
          by_cases h5 : mode = FENVX_TOWARDZERO
          · rw [ite_eq_left h5] at h
            injection h with h'
            subst h'
            exact h5
          · rw [ite_eq_right h5] at h
            simp at h

/-- Successful decoding is equivalent to the mode being the operation code. -/
theorem fenvxOpOfMode_some_iff (mode : Int) (op : FenvxOp) :
    fenvxOpOfMode mode = some op ↔ mode = op.code := by
  constructor
  · exact fenvxOpOfMode_some_code mode op
  · intro h
    rw [h]
    exact fenvxOpOfMode_code op

/-- Decoding fails exactly for the modes outside the five constants. -/
theorem fenvxOpOfMode_none_iff (mode : Int) :
    fenvxOpOfMode mode = none ↔
      mode ≠ FENVX_TONEARESTFROMZERO ∧ mode ≠ FENVX_TONEAREST ∧
      mode ≠ FENVX_DOWNWARD ∧ mode ≠ FENVX_UPWARD ∧
      mode ≠ FENVX_TOWARDZERO := by
  unfold fenvxOpOfMode
  by_cases h1 : mode = FENVX_TONEARESTFROMZERO
  · rw [ite_eq_left h1]; simp [h1]
  · rw [ite_eq_right h1]
    by_cases h2 : mode = FENVX_TONEAREST
    · rw [ite_eq_left h2]; simp [h2]
    · rw [ite_eq_right h2]
      by_cases h3 : mode = FENVX_DOWNWARD
      · rw [ite_eq_left h3]; simp [h3]
      · rw [ite_eq_right h3]
        by_cases h4 : mode = FENVX_UPWARD
        · rw [ite_eq_left h4]; simp [h4]
        · rw [ite_eq_right h4]
          by_cases h5 : mode = FENVX_TOWARDZERO
          · rw [ite_eq_left h5]; simp [h5]
          · rw [ite_eq_right h5]; simp [h1, h2, h3, h4, h5]

/-- Abstract operations supplied by `math.round`, `math.round_ties_even`,
    `math.floor`, `math.ceil` and `math.trunc`. -/
structure FenvxRoundImpl (α : Type) where
  round : α → α
  roundEven : α → α
  floor : α → α
  ceil : α → α
  trunc : α → α

def FenvxOp.apply {α : Type} (impl : FenvxRoundImpl α) : FenvxOp → α → α
  | .tiesAway, x => impl.round x
  | .toEven, x => impl.roundEven x
  | .down, x => impl.floor x
  | .up, x => impl.ceil x
  | .toZero, x => impl.trunc x

/-- Model of `fenvx_round_mode`: decode the mode and apply the selected
    rounding operation; `none` is the `_runtime_fail` branch. -/
def fenvxRound {α : Type} (impl : FenvxRoundImpl α) (x : α) (mode : Int) : Option α :=
  match fenvxOpOfMode mode with
  | some op => some (op.apply impl x)
  | none => none

/-- Dispatch table: all five mode constants select the expected operation. -/
theorem fenvxRound_all_modes {α : Type} (impl : FenvxRoundImpl α) (x : α) :
    fenvxRound impl x FENVX_TONEARESTFROMZERO = some (impl.round x) ∧
    fenvxRound impl x FENVX_TONEAREST = some (impl.roundEven x) ∧
    fenvxRound impl x FENVX_DOWNWARD = some (impl.floor x) ∧
    fenvxRound impl x FENVX_UPWARD = some (impl.ceil x) ∧
    fenvxRound impl x FENVX_TOWARDZERO = some (impl.trunc x) := by
  unfold fenvxRound
  have h1 : fenvxOpOfMode FENVX_TONEARESTFROMZERO = some .tiesAway := by decide
  have h2 : fenvxOpOfMode FENVX_TONEAREST = some .toEven := by decide
  have h3 : fenvxOpOfMode FENVX_DOWNWARD = some .down := by decide
  have h4 : fenvxOpOfMode FENVX_UPWARD = some .up := by decide
  have h5 : fenvxOpOfMode FENVX_TOWARDZERO = some .toZero := by decide
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rw [h1]; rfl
  · rw [h2]; rfl
  · rw [h3]; rfl
  · rw [h4]; rfl
  · rw [h5]; rfl

/-- An unrecognised mode fails rather than silently returning the input. -/
theorem fenvxRound_unknown {α : Type} (impl : FenvxRoundImpl α) (x : α) (mode : Int)
    (h1 : mode ≠ FENVX_TONEARESTFROMZERO) (h2 : mode ≠ FENVX_TONEAREST)
    (h3 : mode ≠ FENVX_DOWNWARD) (h4 : mode ≠ FENVX_UPWARD)
    (h5 : mode ≠ FENVX_TOWARDZERO) :
    fenvxRound impl x mode = none := by
  unfold fenvxRound
  rw [(fenvxOpOfMode_none_iff mode).mpr ⟨h1, h2, h3, h4, h5⟩]

/-- Failure is equivalent to decode failure. -/
theorem fenvxRound_none_iff {α : Type} (impl : FenvxRoundImpl α) (x : α) (mode : Int) :
    fenvxRound impl x mode = none ↔ fenvxOpOfMode mode = none := by
  unfold fenvxRound
  by_cases h : fenvxOpOfMode mode = none
  · rw [h]; simp
  · cases hop : fenvxOpOfMode mode with
    | none => exact absurd hop h
    | some op => simp

/-- Generic dispatch law: any decoded mode applies exactly that operation. -/
theorem fenvxRound_of_op {α : Type} (impl : FenvxRoundImpl α) (x : α) (mode : Int)
    (op : FenvxOp) (h : fenvxOpOfMode mode = some op) :
    fenvxRound impl x mode = some (op.apply impl x) := by
  unfold fenvxRound
  rw [h]

/-- The classic `fenv.x` codes, `fenvx` ordering, and `math.round_mode`
    selector mapping all agree with the source tables. -/
theorem fenvx_mode_mappings :
    FENVX_TONEAREST = 0 ∧ FENVX_DOWNWARD = 768 ∧
    FENVX_UPWARD = 1024 ∧ FENVX_TOWARDZERO = 3072 ∧
    (0 : Int) < FENVX_TONEARESTFROMZERO ∧
    FENVX_TONEARESTFROMZERO < FENVX_DOWNWARD ∧
    FENVX_DOWNWARD < FENVX_UPWARD ∧
    FENVX_UPWARD < FENVX_TOWARDZERO ∧
    FenvxOp.mathCode .tiesAway = 4 ∧ FenvxOp.mathCode .toEven = 0 ∧
    FenvxOp.mathCode .down = 1 ∧ FenvxOp.mathCode .up = 2 ∧
    FenvxOp.mathCode .toZero = 3 := by
  unfold FENVX_TONEAREST FENVX_DOWNWARD FENVX_UPWARD FENVX_TOWARDZERO
    FENVX_TONEARESTFROMZERO FenvxOp.mathCode
  decide

/-- Model of `fenvx_is_ties_away` (`fenvx.x:46-48`). -/
def fenvxIsTiesAway (mode : Int) : Bool :=
  decide (mode = FENVX_TONEARESTFROMZERO)

theorem fenvx_is_ties_away_spec (mode : Int) :
    (fenvxIsTiesAway mode = true ↔ mode = FENVX_TONEARESTFROMZERO) ∧
    (fenvxIsTiesAway mode = true ↔ fenvxOpOfMode mode = some .tiesAway) := by
  unfold fenvxIsTiesAway
  constructor
  · exact ⟨of_decide_eq_true, decide_eq_true⟩
  · constructor
    · intro h
      have hm : mode = FENVX_TONEARESTFROMZERO := of_decide_eq_true h
      have hop : fenvxOpOfMode FENVX_TONEARESTFROMZERO = some .tiesAway := by decide
      rw [hm]
      exact hop
    · intro h
      have hm : mode = FENVX_TONEARESTFROMZERO :=
        (fenvxOpOfMode_some_iff mode .tiesAway).mp h
      exact decide_eq_true hm

/-! ## `cfloat.x` — C `<float.h>` NaN sentinels -/

/-- IEEE-754 binary64 signaling-NaN pattern (`cfloat.x:15`) and canonical
    quiet-NaN pattern (`cfloat.x:16`). -/
def CFLOAT_SNAN_BITS : Nat := 9218868437227405313
def CFLOAT_NAN_BITS : Nat := 9221120237041090560

/-- IEEE-754 binary64 field projections on a 64-bit pattern. -/
def cfExpField (b : Nat) : Nat := (b / 2 ^ 52) % 2048
def cfFracField (b : Nat) : Nat := b % 2 ^ 52
def cfQuietBit (b : Nat) : Nat := (b / 2 ^ 51) % 2

def cfIsNaN (b : Nat) : Bool :=
  decide (cfExpField b = 2047 ∧ cfFracField b ≠ 0)

def cfIsSignaling (b : Nat) : Bool :=
  decide (cfExpField b = 2047 ∧ cfFracField b ≠ 0 ∧ cfQuietBit b = 0)

def cfIsQuietNaN (b : Nat) : Bool :=
  decide (cfExpField b = 2047 ∧ cfFracField b ≠ 0 ∧ cfQuietBit b = 1)

/-- The `CFLOAT_SNAN_BITS` constant is exactly 0x7FF0000000000001, with a
    signaling-NaN exponent, mantissa and quiet bit. -/
theorem cfloat_snan_bits_spec :
    CFLOAT_SNAN_BITS = 0x7FF0000000000001 ∧
    cfExpField CFLOAT_SNAN_BITS = 2047 ∧
    cfFracField CFLOAT_SNAN_BITS = 1 ∧
    cfQuietBit CFLOAT_SNAN_BITS = 0 ∧
    cfIsSignaling CFLOAT_SNAN_BITS = true ∧
    cfIsNaN CFLOAT_SNAN_BITS = true := by decide

/-- The `CFLOAT_NAN_BITS` constant is 0x7FF8000000000000, a quiet NaN with
    the top mantissa bit set. -/
theorem cfloat_nan_bits_spec :
    CFLOAT_NAN_BITS = 0x7FF8000000000000 ∧
    cfExpField CFLOAT_NAN_BITS = 2047 ∧
    cfFracField CFLOAT_NAN_BITS = 2 ^ 51 ∧
    cfQuietBit CFLOAT_NAN_BITS = 1 ∧
    cfIsQuietNaN CFLOAT_NAN_BITS = true ∧
    cfIsSignaling CFLOAT_NAN_BITS = false ∧
    cfIsNaN CFLOAT_NAN_BITS = true := by decide

theorem cfloat_snan_nan_distinct :
    CFLOAT_SNAN_BITS ≠ CFLOAT_NAN_BITS := by decide

/-- Signaling NaN implies NaN. -/
theorem cfIsSignaling_imp_isNaN (b : Nat)
    (h : cfIsSignaling b = true) : cfIsNaN b = true := by
  unfold cfIsSignaling at h
  have hp := of_decide_eq_true h
  unfold cfIsNaN
  exact decide_eq_true ⟨hp.1, hp.2.1⟩

/-- A signaling NaN is not a quiet NaN (quiet bit 0 vs 1). -/
theorem cfIsSignaling_not_quiet (b : Nat)
    (h : cfIsSignaling b = true) : cfIsQuietNaN b = false := by
  unfold cfIsSignaling at h
  have hp := of_decide_eq_true h
  unfold cfIsQuietNaN
  apply decide_eq_false
  intro hq
  have hq1 : cfQuietBit b = 1 := hq.2.2
  have hq0 : cfQuietBit b = 0 := hp.2.2
  omega

/-- Every NaN bit pattern is either signaling or quiet. -/
theorem cfIsNaN_cases (b : Nat) (h : cfIsNaN b = true) :
    cfIsSignaling b = true ∨ cfIsQuietNaN b = true := by
  unfold cfIsNaN at h
  have hp := of_decide_eq_true h
  have hqlt : cfQuietBit b < 2 := Nat.mod_lt _ (by decide)
  by_cases hq : cfQuietBit b = 0
  · left
    unfold cfIsSignaling
    exact decide_eq_true ⟨hp.1, hp.2, hq⟩
  · right
    unfold cfIsQuietNaN
    have hq1 : cfQuietBit b = 1 := by omega
    exact decide_eq_true ⟨hp.1, hp.2, hq1⟩

/-- Model of `math.is_signaling` (`math.x:1854-1858`): X canonicalises every
    NaN at creation, so the runtime predicate is constantly false. -/
def mathIsSignaling {α : Type} (_x : α) : Bool := false

/-- Model of `cfloat_is_snan` (`cfloat.x:49-51`). -/
def cfloatIsSnan {α : Type} (x : α) : Bool := mathIsSignaling x

/-- Runtime contract: `cfloat_is_snan` is false for every value, even though
    `CFLOAT_SNAN_BITS` is a signaling-NaN bit pattern at the bit level. -/
theorem cfloat_runtime_is_snan_contract :
    (∀ (x : Nat), cfloatIsSnan x = false) ∧
    cfloatIsSnan CFLOAT_SNAN_BITS = false ∧
    cfIsSignaling CFLOAT_SNAN_BITS = true := by
  refine ⟨?_, ?_, ?_⟩
  · intro x; rfl
  · rfl
  · decide

/-- Model of the X `float` values as canonicalised binary64 patterns. -/
abbrev XFloat := Nat

def cfloatCanonicalNaN : XFloat := CFLOAT_NAN_BITS

/-- Constants `CFLOAT_SNAN`, `CFLOAT_NAN`, `CFLOAT_FLT_SNAN`,
    `CFLOAT_DBL_SNAN`, `CFLOAT_LDBL_SNAN` (`cfloat.x:21-25`). -/
def CFLOAT_SNAN : XFloat := cfloatCanonicalNaN
def CFLOAT_NAN : XFloat := cfloatCanonicalNaN
def CFLOAT_FLT_SNAN : XFloat := cfloatCanonicalNaN
def CFLOAT_DBL_SNAN : XFloat := cfloatCanonicalNaN
def CFLOAT_LDBL_SNAN : XFloat := cfloatCanonicalNaN

/-- Getters `cfloat_snan`, `cfloat_nan`, `cfloat_flt_snan`,
    `cfloat_dbl_snan`, `cfloat_ldbl_snan` (`cfloat.x:27-45`). -/
def cfloatSnan : XFloat := CFLOAT_DBL_SNAN
def cfloatNan : XFloat := CFLOAT_NAN
def cfloatFltSnan : XFloat := CFLOAT_SNAN
def cfloatDblSnan : XFloat := CFLOAT_SNAN
def cfloatLdblSnan : XFloat := CFLOAT_SNAN

/-- `cfloat_snan_bits` (`cfloat.x:54-56`). -/
def cfloatSnanBits : Nat := CFLOAT_SNAN_BITS

/-- All five sentinels and their getters return the same canonical quiet NaN
    (the runtime canonicalises `0.0 / 0.0`), which is not signaling. -/
theorem cfloat_sentinels_and_getters :
    CFLOAT_SNAN = CFLOAT_NAN ∧ CFLOAT_NAN = CFLOAT_FLT_SNAN ∧
    CFLOAT_FLT_SNAN = CFLOAT_DBL_SNAN ∧
    CFLOAT_DBL_SNAN = CFLOAT_LDBL_SNAN ∧
    cfloatSnan = cfloatCanonicalNaN ∧ cfloatNan = cfloatCanonicalNaN ∧
    cfloatFltSnan = cfloatCanonicalNaN ∧ cfloatDblSnan = cfloatCanonicalNaN ∧
    cfloatLdblSnan = cfloatCanonicalNaN ∧
    cfIsQuietNaN cfloatCanonicalNaN = true ∧
    cfIsSignaling cfloatCanonicalNaN = false := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · decide
  · decide

/-- The `cfloat_snan_bits` accessor returns the signaling-NaN pattern. -/
theorem cfloat_snan_bits_accessor :
    cfloatSnanBits = 0x7FF0000000000001 ∧
    cfIsSignaling cfloatSnanBits = true := by decide

/-! ## `cstddef.x` — byte layout, alignment and offsetof -/

inductive CstddefErr | outOfRange | invalidInput
  deriving DecidableEq, Repr

inductive CstddefResult | ok (value : Int) | error (kind : CstddefErr)
  deriving DecidableEq, Repr

def CSTDDEF_MAX_ALIGN_SIZE : Int := 16
def CSTDDEF_MAX_ALIGNMENT : Int := 8
def CSTDDEF_VERSION : String := "C23"

/-- Source power-of-two alignment predicate: `align > 0` and
    `align & (align - 1) == 0` (bit test via `Nat.land` on the positive
    magnitude). -/
def isPow2Pos (a : Int) : Bool :=
  decide (0 < a) && decide (Nat.land a.toNat (a.toNat - 1) = 0)

theorem isPow2Pos_pos (a : Int) (h : isPow2Pos a = true) : 0 < a := by
  unfold isPow2Pos at h
  rw [Bool.and_eq_true] at h
  exact of_decide_eq_true h.1

/-- Align `off` up to the next multiple of `align`, using C truncating
    remainder (`Int.tmod`) exactly like the X `%` operator. -/
def alignUp (off align : Int) : Int :=
  let r := off.tmod align
  if r = 0 then off else off + (align - r)

/-- `alignUp off align = off` exactly when `off` is already aligned. -/
theorem alignUp_eq_self_iff (off align : Int) (ha : 0 < align) :
    alignUp off align = off ↔ off.tmod align = 0 := by
  unfold alignUp
  by_cases hr : off.tmod align = 0
  · rw [ite_eq_left hr]
    simp [hr]
  · rw [ite_eq_right hr]
    constructor
    · intro heq
      exfalso
      have hlt : off.tmod align < align := Int.tmod_lt_of_pos off ha
      have hpos : 0 < align - off.tmod align := by omega
      omega
    · intro h
      exact absurd h hr

/-- Aligning any value to any modulus produces an aligned value. -/
theorem alignUp_tmod_self (off align : Int) :
    (alignUp off align).tmod align = 0 := by
  unfold alignUp
  by_cases hr : off.tmod align = 0
  · rw [ite_eq_left hr]
    exact hr
  · rw [ite_eq_right hr]
    have harg : off + (align - off.tmod align) =
        (off.tdiv align + 1) * align := by
      have hd := Int.tdiv_mul_add_tmod off align
      have h1 : off + (align - off.tmod align) =
          (off.tdiv align * align + off.tmod align) +
            (align - off.tmod align) :=
        congrArg (fun t => t + (align - off.tmod align)) hd.symm
      have h2 : (off.tdiv align * align + off.tmod align) +
            (align - off.tmod align) = (off.tdiv align + 1) * align := by
        rw [Int.add_mul, Int.one_mul]
        omega
      exact h1.trans h2
    rw [harg]
    simp

/-- For non-negative offsets and a positive alignment, alignment-up stays in
    `[off, off + align)`. -/
theorem alignUp_bounds (off align : Int) (ha : 0 < align) (ho : 0 ≤ off) :
    off ≤ alignUp off align ∧ alignUp off align < off + align := by
  unfold alignUp
  by_cases hr : off.tmod align = 0
  · rw [ite_eq_left hr]
    omega
  · rw [ite_eq_right hr]
    have hrnn : 0 ≤ off.tmod align := Int.tmod_nonneg align ho
    have hrpos : 0 < off.tmod align := by omega
    have hlt : off.tmod align < align := Int.tmod_lt_of_pos off ha
    omega

/-- Validity of the fields before `field_index` in `offsetof`: each alignment
    is a positive power of two and each size is non-negative. -/
def fieldsValid : List Int → List Int → Bool
  | [], [] => true
  | s :: ss, a :: as => isPow2Pos a && decide (0 ≤ s) && fieldsValid ss as
  | _, _ => false

theorem fieldsValid_cons (s : Int) (ss : List Int) (a : Int) (as : List Int) :
    fieldsValid (s :: ss) (a :: as) = true ↔
      isPow2Pos a = true ∧ 0 ≤ s ∧ fieldsValid ss as = true := by
  have hdef : fieldsValid (s :: ss) (a :: as) =
      ((isPow2Pos a && decide (0 ≤ s)) && fieldsValid ss as) := rfl
  rw [hdef, Bool.and_eq_true, Bool.and_eq_true]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩
    exact ⟨h1, of_decide_eq_true h2, h3⟩
  · rintro ⟨h1, h2, h3⟩
    exact ⟨⟨h1, decide_eq_true h2⟩, h3⟩

def foldOffset : List Int → List Int → Int → Int
  | [], [], off => off
  | s :: ss, a :: as, off => foldOffset ss as (alignUp off a + s)
  | _, _, off => off

/-- Loop model of `cstddef_offsetof` (`cstddef.x:55-70`): processes prefix
    fields, validating alignment then size and padding each field. -/
def offsetofLoop : List Int → List Int → Int → Option Int
  | [], [], off => some off
  | s :: ss, a :: as, off =>
      if isPow2Pos a && decide (0 ≤ s) then
        offsetofLoop ss as (alignUp off a + s)
      else none
  | _, _, _ => none

/-- `offsetofLoop` succeeds exactly on valid field prefixes and returns the
    `foldOffset` folded offset. -/
theorem offsetofLoop_some_iff (sizes aligns : List Int) (off v : Int) :
    offsetofLoop sizes aligns off = some v ↔
      fieldsValid sizes aligns = true ∧ v = foldOffset sizes aligns off := by
  induction sizes generalizing aligns off v with
  | nil =>
      cases aligns with
      | nil =>
          have hloop : offsetofLoop [] [] off = some off := rfl
          have hvalid : fieldsValid [] [] = true := rfl
          have hfold : foldOffset [] [] off = off := rfl
          rw [hloop, hvalid, hfold]
          constructor
          · intro h
            exact ⟨rfl, (Option.some.inj h).symm⟩
          · rintro ⟨_, h⟩
            exact congrArg some h.symm
      | cons a as =>
          have hloop : offsetofLoop [] (a :: as) off = none := rfl
          have hvalid : fieldsValid [] (a :: as) = false := rfl
          rw [hloop, hvalid]
          simp
  | cons s ss ih =>
      cases aligns with
      | nil =>
          have hloop : offsetofLoop (s :: ss) [] off = none := rfl
          have hvalid : fieldsValid (s :: ss) [] = false := rfl
          rw [hloop, hvalid]
          simp
      | cons a as =>
          have hloop : offsetofLoop (s :: ss) (a :: as) off =
              if isPow2Pos a && decide (0 ≤ s) then
                offsetofLoop ss as (alignUp off a + s) else none := rfl
          have hfold : foldOffset (s :: ss) (a :: as) off =
              foldOffset ss as (alignUp off a + s) := rfl
          rw [hloop, hfold]
          by_cases hc : (isPow2Pos a && decide (0 ≤ s)) = true
          · rw [ite_eq_left hc]
            rw [ih as (alignUp off a + s) v, fieldsValid_cons]
            have hc' : isPow2Pos a = true ∧ 0 ≤ s := by
              rw [Bool.and_eq_true] at hc
              exact ⟨hc.1, of_decide_eq_true hc.2⟩
            constructor
            · rintro ⟨hfv, hv⟩
              exact ⟨⟨hc'.1, hc'.2, hfv⟩, hv⟩
            · rintro ⟨⟨h1, h2, hfv⟩, hv⟩
              exact ⟨hfv, hv⟩
          · rw [ite_eq_right hc]
            constructor
            · intro h; simp at h
            · rintro ⟨hfv, _⟩
              rw [fieldsValid_cons] at hfv
              have hct : (isPow2Pos a && decide (0 ≤ s)) = true := by
                rw [Bool.and_eq_true]
                exact ⟨hfv.1, decide_eq_true hfv.2.1⟩
              exact absurd hct hc

/-- Folding a valid prefix from a non-negative offset keeps the offset
    non-negative (all validated field sizes are non-negative). -/
theorem foldOffset_nonneg (sizes aligns : List Int) (off : Int)
    (hvalid : fieldsValid sizes aligns = true) (hoff : 0 ≤ off) :
    0 ≤ foldOffset sizes aligns off := by
  induction sizes generalizing aligns off with
  | nil =>
      cases aligns with
      | nil =>
          have hfold : foldOffset [] [] off = off := rfl
          rw [hfold]
          exact hoff
      | cons a as =>
          have hfalse : fieldsValid [] (a :: as) = false := rfl
          rw [hfalse] at hvalid
          simp at hvalid
  | cons s ss ih =>
      cases aligns with
      | nil =>
          have hfalse : fieldsValid (s :: ss) [] = false := rfl
          rw [hfalse] at hvalid
          simp at hvalid
      | cons a as =>
          rw [fieldsValid_cons] at hvalid
          have ha : 0 < a := isPow2Pos_pos a hvalid.1
          have hs : 0 ≤ s := hvalid.2.1
          have hrest : fieldsValid ss as = true := hvalid.2.2
          have hfold : foldOffset (s :: ss) (a :: as) off =
              foldOffset ss as (alignUp off a + s) := rfl
          rw [hfold]
          apply ih as (alignUp off a + s) hrest
          have hb := alignUp_bounds off a ha hoff
          omega

/-- Completion step of `offsetof` (`cstddef.x:71-81`): align the offset to
    the requested field's alignment when that alignment is positive, and
    reject a positive non-power-of-two alignment. -/
def finishOffset (off a : Int) : CstddefResult :=
  if 0 < a then
    if isPow2Pos a then .ok (alignUp off a)
    else .error .invalidInput
  else .ok off

/-- Model of `cstddef_offsetof` (`cstddef.x:46-82`). -/
def cstddefOffsetof (sizes aligns : List Int) (fieldIndex : Int) : CstddefResult :=
  if fieldIndex < 0 ∨ (sizes.length : Int) ≤ fieldIndex then
    .error .outOfRange
  else if aligns.length ≠ sizes.length then
    .error .invalidInput
  else
    match offsetofLoop (sizes.take fieldIndex.toNat) (aligns.take fieldIndex.toNat) 0 with
    | none => .error .invalidInput
    | some off => finishOffset off (aligns.getD fieldIndex.toNat 0)

/-- Error branches of `cstddef_offsetof`: out-of-range index (first check),
    length mismatch, and invalid prefix fields. -/
theorem cstddefOffsetof_error_cases :
    (∀ (sizes aligns : List Int) (fi : Int),
      fi < 0 ∨ (sizes.length : Int) ≤ fi →
      cstddefOffsetof sizes aligns fi = .error .outOfRange) ∧
    (∀ (sizes aligns : List Int) (fi : Int),
      0 ≤ fi → fi < (sizes.length : Int) → aligns.length ≠ sizes.length →
      cstddefOffsetof sizes aligns fi = .error .invalidInput) ∧
    (∀ (sizes aligns : List Int) (fi : Int),
      0 ≤ fi → fi < (sizes.length : Int) → aligns.length = sizes.length →
      fieldsValid (sizes.take fi.toNat) (aligns.take fi.toNat) = false →
      cstddefOffsetof sizes aligns fi = .error .invalidInput) := by
  refine ⟨?_, ?_, ?_⟩
  · intro sizes aligns fi h
    unfold cstddefOffsetof
    rw [ite_eq_left h]
  · intro sizes aligns fi hfi0 hfi hlen
    unfold cstddefOffsetof
    have hout : ¬ (fi < 0 ∨ (sizes.length : Int) ≤ fi) := by omega
    rw [ite_eq_right hout]
    rw [ite_eq_left hlen]
  · intro sizes aligns fi hfi0 hfi hlen hpre
    unfold cstddefOffsetof
    have hout : ¬ (fi < 0 ∨ (sizes.length : Int) ≤ fi) := by omega
    rw [ite_eq_right hout]
    have hmis : ¬ (aligns.length ≠ sizes.length) := by omega
    rw [ite_eq_right hmis]
    have hnone : offsetofLoop (sizes.take fi.toNat) (aligns.take fi.toNat) 0 = none := by
      cases h : offsetofLoop (sizes.take fi.toNat) (aligns.take fi.toNat) 0 with
      | none => rfl
      | some v =>
          have htrue := ((offsetofLoop_some_iff _ _ _ _).mp h).1
          rw [hpre] at htrue
          simp at htrue
    rw [hnone]

/-- Success contract of `cstddef_offsetof`: a valid prefix and a final
    alignment that is either non-positive or a power of two yields the folded
    offset aligned up to the requested field's alignment. -/
theorem cstddefOffsetof_ok_of_valid (sizes aligns : List Int) (fi : Int)
    (hfi0 : 0 ≤ fi) (hfi : fi < (sizes.length : Int))
    (hlen : aligns.length = sizes.length)
    (hpre : fieldsValid (sizes.take fi.toNat) (aligns.take fi.toNat) = true)
    (hfin : ∀ (_ : 0 < aligns.getD fi.toNat 0),
      isPow2Pos (aligns.getD fi.toNat 0) = true) :
    cstddefOffsetof sizes aligns fi =
      .ok (if 0 < aligns.getD fi.toNat 0 then
            alignUp (foldOffset (sizes.take fi.toNat) (aligns.take fi.toNat) 0)
              (aligns.getD fi.toNat 0)
          else foldOffset (sizes.take fi.toNat) (aligns.take fi.toNat) 0) := by
  unfold cstddefOffsetof
  have hout : ¬ (fi < 0 ∨ (sizes.length : Int) ≤ fi) := by omega
  rw [ite_eq_right hout]
  have hmis : ¬ (aligns.length ≠ sizes.length) := by omega
  rw [ite_eq_right hmis]
  have hloop := (offsetofLoop_some_iff (sizes.take fi.toNat) (aligns.take fi.toNat) 0
      (foldOffset (sizes.take fi.toNat) (aligns.take fi.toNat) 0)).mpr ⟨hpre, rfl⟩
  rw [hloop]
  dsimp only
  unfold finishOffset
  by_cases ha : 0 < aligns.getD fi.toNat 0
  · rw [ite_eq_left ha, ite_eq_left ha, ite_eq_left (hfin ha)]
  · rw [ite_eq_right ha, ite_eq_right ha]

theorem cstddefOffsetof_examples :
    cstddefOffsetof [1, 4, 1] [1, 4, 1] 0 = .ok 0 ∧
    cstddefOffsetof [1, 4, 1] [1, 4, 1] 1 = .ok 4 ∧
    cstddefOffsetof [1, 4, 1] [1, 4, 1] 2 = .ok 8 ∧
    cstddefOffsetof [1, 1] [1, 8] 1 = .ok 8 ∧
    cstddefOffsetof [2, 3] [2, 4] 1 = .ok 4 ∧
    cstddefOffsetof [8, 8] [3, 8] 1 = .error .invalidInput ∧
    cstddefOffsetof [8, 8] [0, 8] 1 = .error .invalidInput ∧
    cstddefOffsetof [-1, 8] [4, 8] 1 = .error .invalidInput ∧
    cstddefOffsetof [1, 4] [1, 4] (-1) = .error .outOfRange ∧
    cstddefOffsetof [1, 4] [1, 4] 2 = .error .outOfRange ∧
    cstddefOffsetof [1, 4] [1] 1 = .error .invalidInput ∧
    cstddefOffsetof [8] [0] 0 = .ok 0 ∧
    cstddefOffsetof [8] [3] 0 = .error .invalidInput := by decide

/-- Validity of alignments in `layout_size`: every alignment is a positive
    power of two.  Note that `layout_size` does not validate field sizes
    (`cstddef.x:85-112`), so sizes are intentionally not constrained here. -/
def layoutValid : List Int → List Int → Bool
  | [], [] => true
  | _ :: ss, a :: as => isPow2Pos a && layoutValid ss as
  | _, _ => false

def foldLayout (sizes aligns : List Int) (off maxA : Int) : Int :=
  match sizes, aligns with
  | [], [] => alignUp off maxA
  | s :: ss, a :: as => foldLayout ss as (alignUp off a + s) (max maxA a)
  | _, _ => alignUp off maxA

/-- Loop model of `cstddef_layout_size` (`cstddef.x:89-111`). -/
def layoutLoop : List Int → List Int → Int → Int → Option Int
  | [], [], off, maxA => some (alignUp off maxA)
  | s :: ss, a :: as, off, maxA =>
      if isPow2Pos a then
        layoutLoop ss as (alignUp off a + s) (max maxA a)
      else none
  | _, _, _, _ => none

/-- `layoutLoop` succeeds exactly on equal-length lists with valid alignment
    fields and returns the folded layout size. -/
theorem layoutLoop_some_iff (sizes aligns : List Int) (off maxA v : Int) :
    layoutLoop sizes aligns off maxA = some v ↔
      layoutValid sizes aligns = true ∧ v = foldLayout sizes aligns off maxA := by
  induction sizes generalizing aligns off maxA v with
  | nil =>
      cases aligns with
      | nil =>
          have hloop : layoutLoop [] [] off maxA = some (alignUp off maxA) := rfl
          have hvalid : layoutValid [] [] = true := rfl
          have hfold : foldLayout [] [] off maxA = alignUp off maxA := rfl
          rw [hloop, hvalid, hfold]
          constructor
          · intro h
            exact ⟨rfl, (Option.some.inj h).symm⟩
          · rintro ⟨_, h⟩
            exact congrArg some h.symm
      | cons a as =>
          have hloop : layoutLoop [] (a :: as) off maxA = none := rfl
          have hvalid : layoutValid [] (a :: as) = false := rfl
          rw [hloop, hvalid]
          simp
  | cons s ss ih =>
      cases aligns with
      | nil =>
          have hloop : layoutLoop (s :: ss) [] off maxA = none := rfl
          have hvalid : layoutValid (s :: ss) [] = false := rfl
          rw [hloop, hvalid]
          simp
      | cons a as =>
          have hloop : layoutLoop (s :: ss) (a :: as) off maxA =
              if isPow2Pos a then
                layoutLoop ss as (alignUp off a + s) (max maxA a)
              else none := rfl
          have hfold : foldLayout (s :: ss) (a :: as) off maxA =
              foldLayout ss as (alignUp off a + s) (max maxA a) := rfl
          have hvalid : layoutValid (s :: ss) (a :: as) =
              (isPow2Pos a && layoutValid ss as) := rfl
          rw [hloop, hfold, hvalid]
          by_cases hc : isPow2Pos a = true
          · rw [ite_eq_left hc]
            rw [ih as (alignUp off a + s) (max maxA a) v]
            rw [Bool.and_eq_true]
            constructor
            · rintro ⟨hv, hval⟩
              exact ⟨⟨hc, hv⟩, hval⟩
            · rintro ⟨⟨_, hv⟩, hval⟩
              exact ⟨hv, hval⟩
          · rw [ite_eq_right hc]
            constructor
            · intro h; simp at h
            · rintro ⟨hval, _⟩
              rw [Bool.and_eq_true] at hval
              exact absurd hval.1 hc

/-- Model of `cstddef_layout_size` (`cstddef.x:85-112`). -/
def cstddefLayoutSize (sizes aligns : List Int) : CstddefResult :=
  if sizes.length ≠ aligns.length then
    .error .invalidInput
  else
    match layoutLoop sizes aligns 0 1 with
    | none => .error .invalidInput
    | some v => .ok v

theorem cstddefLayoutSize_length_mismatch (sizes aligns : List Int)
    (h : sizes.length ≠ aligns.length) :
    cstddefLayoutSize sizes aligns = .error .invalidInput := by
  unfold cstddefLayoutSize
  rw [ite_eq_left h]

/-- A non-power-of-two alignment anywhere in the list makes `layout_size`
    fail with `invalid_input`. -/
theorem cstddefLayoutSize_invalid_align (sizes aligns : List Int)
    (hlen : sizes.length = aligns.length) (hval : layoutValid sizes aligns = false) :
    cstddefLayoutSize sizes aligns = .error .invalidInput := by
  unfold cstddefLayoutSize
  have hmis : ¬ (sizes.length ≠ aligns.length) := by omega
  rw [ite_eq_right hmis]
  have hnone : layoutLoop sizes aligns 0 1 = none := by
    cases h : layoutLoop sizes aligns 0 1 with
    | none => rfl
    | some v =>
        have htrue := ((layoutLoop_some_iff sizes aligns 0 1 v).mp h).1
        rw [hval] at htrue
        simp at htrue
  rw [hnone]

/-- Success contract of `cstddef_layout_size`: equal lengths and valid
    alignments yield the folded layout size. -/
theorem cstddefLayoutSize_ok_of_valid (sizes aligns : List Int)
    (hlen : sizes.length = aligns.length) (hval : layoutValid sizes aligns = true) :
    cstddefLayoutSize sizes aligns = .ok (foldLayout sizes aligns 0 1) := by
  unfold cstddefLayoutSize
  have hmis : ¬ (sizes.length ≠ aligns.length) := by omega
  rw [ite_eq_right hmis]
  have hloop := (layoutLoop_some_iff sizes aligns 0 1
    (foldLayout sizes aligns 0 1)).mpr ⟨hval, rfl⟩
  rw [hloop]

/-- Single-field layout: exact formula and padding bounds (the tail padding
    rounds `s` up to `a`). -/
theorem cstddefLayoutSize_single_contract :
    (∀ (s a : Int), isPow2Pos a = true →
      cstddefLayoutSize [s] [a] = .ok (alignUp s a)) ∧
    (∀ (s a : Int), isPow2Pos a = true → 0 ≤ s →
      ∃ v : Int, cstddefLayoutSize [s] [a] = .ok v ∧
        s ≤ v ∧ v.tmod a = 0 ∧ v < s + a) := by
  have hsingle : ∀ (s a : Int), isPow2Pos a = true →
      cstddefLayoutSize [s] [a] = .ok (alignUp s a) := by
    intro s a ha
    unfold cstddefLayoutSize
    have hmis : ¬ ([s].length ≠ [a].length) := by simp
    rw [ite_eq_right hmis]
    have hloop : layoutLoop [s] [a] 0 1 = some (alignUp s a) := by
      unfold layoutLoop
      rw [ite_eq_left ha]
      unfold layoutLoop
      have hpos := isPow2Pos_pos a ha
      have hmax : max (1 : Int) a = a := by
        rw [Int.max_def]
        rw [ite_eq_left (by omega : (1 : Int) ≤ a)]
      have hzero : alignUp 0 a = 0 := by
        unfold alignUp
        simp
      rw [hmax, hzero]
      simp
    rw [hloop]
  refine ⟨hsingle, ?_⟩
  intro s a ha hs
  refine ⟨alignUp s a, hsingle s a ha, ?_, ?_, ?_⟩
  · exact (alignUp_bounds s a (isPow2Pos_pos a ha) hs).1
  · exact alignUp_tmod_self s a
  · exact (alignUp_bounds s a (isPow2Pos_pos a ha) hs).2

/-- Example layouts, including the documented source gap that
    `layout_size` does not reject a negative field size (`[-1] [1]` gives
    `ok (-1)`), unlike `offsetof`. -/
theorem cstddefLayoutSize_examples :
    cstddefLayoutSize [] [] = .ok 0 ∧
    cstddefLayoutSize [1, 4, 1] [1, 4, 1] = .ok 12 ∧
    cstddefLayoutSize [1, 1] [1, 8] = .ok 16 ∧
    cstddefLayoutSize [4] [4] = .ok 4 ∧
    cstddefLayoutSize [1, 2] [1, 4] = .ok 8 ∧
    cstddefLayoutSize [1, 2] [1, 3] = .error .invalidInput ∧
    cstddefLayoutSize [1] [] = .error .invalidInput ∧
    cstddefLayoutSize [-1] [1] = .ok (-1) := by decide

/-- Model of `cstddef_alignas` (`cstddef.x:118-123`).  The implementation
    validates only a non-zero power of two; it does not enforce the "at least
    the natural alignment" sentence in the preceding comment. -/
def cstddefAlignas (alignment : Int) : CstddefResult :=
  if isPow2Pos alignment then .ok alignment else .error .invalidInput

/-- `alignas` accepts exactly positive powers of two; in particular 1 is
    accepted (the comment's natural-alignment minimum is not implemented). -/
theorem cstddefAlignas_spec :
    (∀ (a : Int), cstddefAlignas a = .ok a ↔ isPow2Pos a = true) ∧
    cstddefAlignas 1 = .ok 1 ∧ cstddefAlignas 8 = .ok 8 ∧
    cstddefAlignas 0 = .error .invalidInput ∧
    cstddefAlignas (-1) = .error .invalidInput ∧
    cstddefAlignas 3 = .error .invalidInput ∧
    cstddefAlignas 6 = .error .invalidInput := by
  constructor
  · intro a
    unfold cstddefAlignas
    by_cases h : isPow2Pos a = true
    · rw [ite_eq_left h]
      simp [h]
    · rw [ite_eq_right h]
      constructor
      · intro heq
        simp at heq
      · intro hh
        exact absurd hh h
  · decide

structure CstddefMaxAlign where
  size : Int
  align : Int
  deriving DecidableEq, Repr

def cstddefMaxAlign : CstddefMaxAlign :=
  { size := CSTDDEF_MAX_ALIGN_SIZE, align := CSTDDEF_MAX_ALIGNMENT }

def cstddefAlignof (_α : Type) : Int := CSTDDEF_MAX_ALIGNMENT

def cstddefAlignofValue {α : Type} (_value : α) : Int := CSTDDEF_MAX_ALIGNMENT

def cstddefAlignofInteger : Int := CSTDDEF_MAX_ALIGNMENT

/-- Constants, `max_align_t` layout and `alignof` family all match the source
    values 16/8/"C23" (`cstddef.x:24-41, 126-128`). -/
theorem cstddef_constants_and_alignof :
    CSTDDEF_MAX_ALIGN_SIZE = 16 ∧ CSTDDEF_MAX_ALIGNMENT = 8 ∧
    CSTDDEF_VERSION = "C23" ∧
    cstddefMaxAlign.size = 16 ∧ cstddefMaxAlign.align = 8 ∧
    cstddefAlignof Unit = 8 ∧ cstddefAlignofValue (0 : Int) = 8 ∧
    cstddefAlignofInteger = 8 := by decide

/-! ## `ciso646.x` — C `<iso646.h>` alternative spellings -/

def cis646Bitand (a b : BitVec 64) : BitVec 64 := a &&& b
def cis646Bitor (a b : BitVec 64) : BitVec 64 := a ||| b
def cis646Bitxor (a b : BitVec 64) : BitVec 64 := a ^^^ b
def cis646Compl (a : BitVec 64) : BitVec 64 := ~~~a
def cis646NotEq {α : Type} [DecidableEq α] (a b : α) : Bool := decide (a ≠ b)
def cis646AndEq (slot value : BitVec 64) : BitVec 64 := slot &&& value
def cis646OrEq (slot value : BitVec 64) : BitVec 64 := slot ||| value
def cis646XorEq (slot value : BitVec 64) : BitVec 64 := slot ^^^ value

theorem cis646NotEq_true_iff {α : Type} [DecidableEq α] (a b : α) :
    cis646NotEq a b = true ↔ a ≠ b := by
  unfold cis646NotEq
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem cis646NotEq_refl {α : Type} [DecidableEq α] (a : α) :
    cis646NotEq a a = false := by
  unfold cis646NotEq
  simp

/-- The compound assignment spellings return the same value as the
    corresponding bitwise operator applied to slot[0]. -/
theorem cis646_eq_aliases (slot value : BitVec 64) :
    cis646AndEq slot value = cis646Bitand slot value ∧
    cis646OrEq slot value = cis646Bitor slot value ∧
    cis646XorEq slot value = cis646Bitxor slot value := by
  exact ⟨rfl, rfl, rfl⟩

theorem cis646_boolean_idempotents (slot value : BitVec 64) :
    cis646AndEq (cis646AndEq slot value) value = cis646AndEq slot value ∧
    cis646OrEq (cis646OrEq slot value) value = cis646OrEq slot value := by
  constructor
  · simp [cis646AndEq, BitVec.and_assoc]
  · simp [cis646OrEq, BitVec.or_assoc]

theorem cis646XorEq_twice (slot value : BitVec 64) :
    cis646XorEq (cis646XorEq slot value) value = slot := by
  simp [cis646XorEq, BitVec.xor_assoc]

theorem cis646Compl_involutive (a : BitVec 64) :
    cis646Compl (cis646Compl a) = a := by
  unfold cis646Compl
  simp

theorem cis646DeMorgan_and (a b : BitVec 64) :
    cis646Compl (cis646Bitand a b) =
      cis646Bitor (cis646Compl a) (cis646Compl b) := by
  ext i
  simp [cis646Compl, cis646Bitand, cis646Bitor,
    BitVec.getElem_and, BitVec.getElem_or, BitVec.getElem_not, Bool.not_and]

theorem cis646_examples :
    cis646Bitand 12 10 = 8 ∧ cis646Bitor 12 10 = 14 ∧
    cis646Bitxor 12 10 = 6 ∧
    cis646Compl (0 : BitVec 64) = 18446744073709551615 := by
  decide

/-! ## `stdint.x` — fixed-width names and pass-through conversions -/

def stdintInt8 (v : Int) : Int := v
def stdintInt16 (v : Int) : Int := v
def stdintInt32 (v : Int) : Int := v
def stdintInt64 (v : Int) : Int := v
def stdintUint8 (v : Int) : Int := v
def stdintUint16 (v : Int) : Int := v
def stdintUint32 (v : Int) : Int := v
def stdintUint64 (v : Int) : Int := v
def stdintIntmax (v : Int) : Int := v
def stdintUintmax (v : Int) : Int := v

/-- All ten conversion wrappers in `stdint.x:40-49` are the identity. -/
theorem stdint_conversions_identity (v : Int) :
    stdintInt8 v = v ∧ stdintInt16 v = v ∧ stdintInt32 v = v ∧
    stdintInt64 v = v ∧ stdintUint8 v = v ∧ stdintUint16 v = v ∧
    stdintUint32 v = v ∧ stdintUint64 v = v ∧
    stdintIntmax v = v ∧ stdintUintmax v = v := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

/-- The wrappers perform no range check or truncation: values outside the
    nominal 8/16/32/64-bit ranges pass through unchanged. -/
theorem stdint_no_truncation_examples :
    stdintUint8 256 = 256 ∧ stdintInt8 128 = 128 ∧
    stdintUint8 (-1) = -1 ∧ stdintInt8 (-129) = -129 ∧
    stdintUint32 4294967296 = 4294967296 := by
  decide

theorem stdint_int8_injective : Function.Injective stdintInt8 := by
  intro a b h
  exact h

def STDINT_VERSION : String := "C23"

theorem stdint_version : STDINT_VERSION = "C23" := rfl

end XDesign.Stdlib.CompatCMore
