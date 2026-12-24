/-
  XDesign.Stdlib.CompatPure
  -------------------------
  Lean 4 models and machine-checked contracts for deterministic pure helper
  algorithms in X's Go/Rust compatibility layers:

  * `stdlib/ext/compat-go/{goslices,gostrings,gosort,gostrconv,gobytesx,}`
  * `stdlib/ext/compat-go/{goconstraint,goconstant,gobuild}.x`
  * `stdlib/ext/compat-rust/{str2x,slicex,bstr,cstr,cmpx,opsx}.x`
  * `stdlib/ext/compat-rust/{intops,numbers,numx,rangex}.x`

  Strings/bytes are modelled as `List Nat` of code units/bytes; integer
  arithmetic uses Lean `Int`/`Nat` with truncating division where X uses
  C-style integer division. Fixed-width 64-bit wrap/overflow paths of
  `intops.x` are abstracted as documented in `ProofLedgerCompatPure.md`.

  Only Lean core (`Init`) is imported. No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.CompatPure

/-! ## Shared list/string helpers -/

/-- Prefix test on code-unit lists (model of `strings.starts_with`). -/
def startsWithL (pre text : List Nat) : Bool :=
  decide (text.take pre.length = pre)

/-- Suffix test on code-unit lists (model of `strings.stops_with`). -/
def endsWithL (text suf : List Nat) : Bool :=
  decide (text.drop (text.length - suf.length) = suf)

theorem startsWithL_iff (pre text : List Nat) :
    startsWithL pre text = true ↔ ∃ rest, text = pre ++ rest := by
  unfold startsWithL
  constructor
  · intro h
    have h' : text.take pre.length = pre := of_decide_eq_true h
    refine ⟨text.drop pre.length, ?_⟩
    have ht := (List.take_append_drop pre.length text).symm
    rw [h'] at ht
    exact ht
  · rintro ⟨rest, rfl⟩
    exact decide_eq_true (List.take_left)

theorem startsWithL_append (pre rest : List Nat) :
    startsWithL pre (pre ++ rest) = true :=
  (startsWithL_iff _ _).mpr ⟨rest, rfl⟩

theorem startsWithL_nil (text : List Nat) : startsWithL [] text = true := by
  simp [startsWithL]

theorem startsWithL_take_self (text : List Nat) : startsWithL text text = true := by
  simp [startsWithL]

theorem endsWithL_iff (text suf : List Nat) :
    endsWithL text suf = true ↔ ∃ pre, text = pre ++ suf := by
  unfold endsWithL
  constructor
  · intro h
    have h' := of_decide_eq_true h
    refine ⟨text.take (text.length - suf.length), ?_⟩
    have hle : suf.length ≤ text.length := by
      by_cases hlt : suf.length ≤ text.length
      · exact hlt
      · exfalso
        have h0 : text.length - suf.length = 0 := by omega
        rw [h0] at h'
        have hlen := congrArg List.length h'
        simp at hlen
        omega
    have hd : text.drop (text.length - suf.length) = suf := h'
    calc
      text = text.take (text.length - suf.length) ++
          text.drop (text.length - suf.length) :=
        (List.take_append_drop (text.length - suf.length) text).symm
      _ = text.take (text.length - suf.length) ++ suf := by rw [hd]
  · rintro ⟨pre, rfl⟩
    apply decide_eq_true
    have hsub : (pre ++ suf).length - suf.length = pre.length := by
      simp [List.length_append]
    rw [hsub]
    exact List.drop_left

theorem endsWithL_append (pre suf : List Nat) :
    endsWithL (pre ++ suf) suf = true :=
  (endsWithL_iff _ _).mpr ⟨pre, rfl⟩

theorem endsWithL_nil (text : List Nat) : endsWithL text [] = true := by
  simp [endsWithL]

/-- Trim leading and trailing space/tab/CR/LF (ASCII model of `strings.trim`). -/
def isAsciiBlank (c : Nat) : Bool :=
  decide (c = 32 ∨ c = 9 ∨ c = 13 ∨ c = 10)

def trimStartL (l : List Nat) : List Nat :=
  l.dropWhile isAsciiBlank

def trimEndL (l : List Nat) : List Nat :=
  l.reverse.dropWhile isAsciiBlank |>.reverse

def trimL (l : List Nat) : List Nat :=
  trimEndL (trimStartL l)

theorem trimL_nil : trimL [] = [] := rfl

theorem trimStartL_append_spaces (l : List Nat) :
    trimStartL (32 :: l) = trimStartL l := by
  have hb : isAsciiBlank 32 = true := by decide
  simp [trimStartL, List.dropWhile, hb]

/-- Lowercase hex digit character for values `0 ≤ n < 16`. -/
def hexDigitNat (n : Nat) (upper : Bool) : Nat :=
  if n < 10 then 48 + n
  else if upper then 65 + (n - 10)
  else 97 + (n - 10)

/-- Value of a hex digit character, `-1` when invalid (`gostrconv_hex_val`). -/
def hexValNat (c : Nat) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then Int.ofNat (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then Int.ofNat (c - 97 + 10)
  else if 65 ≤ c ∧ c ≤ 70 then Int.ofNat (c - 65 + 10)
  else -1

theorem hexValNat_hexDigitNat (n : Nat) (h : n < 16) (upper : Bool) :
    hexValNat (hexDigitNat n upper) = Int.ofNat n := by
  unfold hexDigitNat
  by_cases h10 : n < 10
  · have hc : (if n < 10 then 48 + n
        else if upper then 65 + (n - 10) else 97 + (n - 10)) = 48 + n := by
      simp [h10]
    rw [hc]
    have hlo : 48 ≤ 48 + n := by omega
    have hhi : 48 + n ≤ 57 := by omega
    have hcalc : 48 + n - 48 = n := by omega
    simp [hexValNat, hlo, hhi, hcalc]
  · cases upper with
    | false =>
      have hc : (if n < 10 then 48 + n
          else if false then 65 + (n - 10) else 97 + (n - 10)) = 97 + (n - 10) := by
        simp [h10]
      rw [hc]
      have hlo : 97 ≤ 97 + (n - 10) := by omega
      have hhi : 97 + (n - 10) ≤ 102 := by omega
      have hnot1 : ¬ (48 ≤ 97 + (n - 10) ∧ 97 + (n - 10) ≤ 57) := by omega
      have hcalc : 97 + (n - 10) - 97 + 10 = n := by omega
      simp [hexValNat, hnot1, hlo, hhi]
      have hcast : ((n - 10 : Nat) : Int) + 10 = (n : Int) := by
        exact_mod_cast (show n - 10 + 10 = n by omega)
      exact hcast
    | true =>
      have hc : (if n < 10 then 48 + n
          else if true then 65 + (n - 10) else 97 + (n - 10)) = 65 + (n - 10) := by
        simp [h10]
      rw [hc]
      have hlo : 65 ≤ 65 + (n - 10) := by omega
      have hhi : 65 + (n - 10) ≤ 70 := by omega
      have hnot1 : ¬ (48 ≤ 65 + (n - 10) ∧ 65 + (n - 10) ≤ 57) := by omega
      have hnot2 : ¬ (97 ≤ 65 + (n - 10) ∧ 65 + (n - 10) ≤ 102) := by omega
      have hcalc : 65 + (n - 10) - 65 + 10 = n := by omega
      simp [hexValNat, hnot1, hnot2, hlo, hhi]
      have hcast : ((n - 10 : Nat) : Int) + 10 = (n : Int) := by
        exact_mod_cast (show n - 10 + 10 = n by omega)
      exact hcast

/-! ## `cmpx.x` — ordering helpers and min/max/minmax -/

namespace CmpX

inductive Ordering | less | equal | greater
  deriving DecidableEq, Repr

def orderingFromCode (code : Int) : Ordering :=
  if code < 0 then .less else if code > 0 then .greater else .equal

def orderingToCode : Ordering → Int
  | .less => -1
  | .equal => 0
  | .greater => 1

def isEq : Ordering → Bool
  | .equal => true | _ => false

def isNe (o : Ordering) : Bool := !isEq o

def isLt : Ordering → Bool
  | .less => true | _ => false

def isLe : Ordering → Bool
  | .greater => false | _ => true

def isGt : Ordering → Bool
  | .greater => true | _ => false

def isGe : Ordering → Bool
  | .less => false | _ => true

def reverse : Ordering → Ordering
  | .less => .greater | .equal => .equal | .greater => .less

def ordThen : Ordering → Ordering → Ordering
  | .less, _ => .less
  | .equal, b => b
  | .greater, _ => .greater

def ordThenWith (a : Ordering) (action : Unit → Ordering) : Ordering :=
  ordThen a (action ())

theorem fromCode_toCode (o : Ordering) : orderingFromCode (orderingToCode o) = o := by
  cases o <;> rfl

theorem toCode_fromCode_code (c : Int) :
    orderingToCode (orderingFromCode c) =
      if c < 0 then -1 else if c > 0 then 1 else 0 := by
  unfold orderingFromCode orderingToCode
  by_cases h1 : c < 0
  · simp [h1]
  · by_cases h2 : c > 0
    · simp [h1, h2]
    · simp [h1, h2]

theorem isEq_iff_toCode_zero (o : Ordering) :
    isEq o = true ↔ orderingToCode o = 0 := by
  cases o <;> decide

theorem isNe_iff_not_isEq (o : Ordering) : isNe o = true ↔ ¬ isEq o = true := by
  cases o <;> decide

theorem isLt_iff_toCode_neg_one (o : Ordering) :
    isLt o = true ↔ orderingToCode o = -1 := by
  cases o <;> decide

theorem isGt_iff_toCode_one (o : Ordering) :
    isGt o = true ↔ orderingToCode o = 1 := by
  cases o <;> decide

theorem isLe_iff_not_isGt (o : Ordering) : isLe o = true ↔ ¬ isGt o = true := by
  cases o <;> decide

theorem isGe_iff_not_isLt (o : Ordering) : isGe o = true ↔ ¬ isLt o = true := by
  cases o <;> decide

theorem isLt_or_isEq_iff_isLe (o : Ordering) :
    (isLt o || isEq o) = true ↔ isLe o = true := by
  cases o <;> decide

theorem isGt_or_isEq_iff_isGe (o : Ordering) :
    (isGt o || isEq o) = true ↔ isGe o = true := by
  cases o <;> decide

theorem not_isLt_and_isGt (o : Ordering) :
    ¬ (isLt o = true ∧ isGt o = true) := by
  cases o <;> decide

theorem reverse_involutive (o : Ordering) : reverse (reverse o) = o := by
  cases o <;> rfl

theorem reverse_eq_self_iff (o : Ordering) :
    reverse o = o ↔ o = .equal := by
  cases o <;> constructor <;> intro h <;> simp_all [reverse]

theorem isLt_reverse_iff (o : Ordering) : isLt (reverse o) = isGt o := by
  cases o <;> rfl

theorem isGt_reverse_iff (o : Ordering) : isGt (reverse o) = isLt o := by
  cases o <;> rfl

theorem isLe_reverse_iff (o : Ordering) : isLe (reverse o) = isGe o := by
  cases o <;> rfl

theorem isGe_reverse_iff (o : Ordering) : isGe (reverse o) = isLe o := by
  cases o <;> rfl

theorem toCode_reverse (o : Ordering) :
    orderingToCode (reverse o) = -orderingToCode o := by
  cases o <;> rfl

theorem ordThen_less (b : Ordering) : ordThen .less b = .less := rfl
theorem ordThen_equal (b : Ordering) : ordThen .equal b = b := rfl
theorem ordThen_greater (b : Ordering) : ordThen .greater b = .greater := rfl

theorem ordThen_assoc (a b c : Ordering) :
    ordThen (ordThen a b) c = ordThen a (ordThen b c) := by
  cases a <;> cases b <;> rfl

theorem ordThenWith_eq (a : Ordering) (f : Unit → Ordering) :
    ordThenWith a f = ordThen a (f ()) := rfl

/-- Integer min/max helpers (source `cmpx_min` / `cmpx_max` on ordered T). -/
def minI (a b : Int) : Int := if a ≤ b then a else b
def maxI (a b : Int) : Int := if a ≥ b then a else b

def minmaxI (a b : Int) : Int × Int := if a ≤ b then (a, b) else (b, a)

def compareInt (a b : Int) : Int :=
  if a < b then -1 else if a > b then 1 else 0

def minBy (cmp : Int → Int → Int) (a b : Int) : Int :=
  if cmp a b ≤ 0 then a else b

def maxBy (cmp : Int → Int → Int) (a b : Int) : Int :=
  if cmp a b ≥ 0 then a else b

theorem minI_le_left (a b : Int) : minI a b ≤ a := by
  unfold minI; split <;> omega

theorem minI_le_right (a b : Int) : minI a b ≤ b := by
  unfold minI; split <;> omega

theorem maxI_ge_left (a b : Int) : maxI a b ≥ a := by
  unfold maxI; split <;> omega

theorem maxI_ge_right (a b : Int) : maxI a b ≥ b := by
  unfold maxI; split <;> omega

theorem minI_comm (a b : Int) : minI a b = minI b a := by
  unfold minI; split <;> split <;> omega

theorem maxI_comm (a b : Int) : maxI a b = maxI b a := by
  unfold maxI; split <;> split <;> omega

theorem minI_idempotent (a : Int) : minI a a = a := by
  simp [minI]

theorem maxI_idempotent (a : Int) : maxI a a = a := by
  simp [maxI]

theorem minBy_compareInt (a b : Int) : minBy compareInt a b = minI a b := by
  unfold minBy compareInt minI
  split <;> split <;> omega

theorem maxBy_compareInt (a b : Int) : maxBy compareInt a b = maxI a b := by
  unfold maxBy compareInt maxI
  split <;> split <;> omega

theorem minmaxI_fst_le_snd (a b : Int) : (minmaxI a b).1 ≤ (minmaxI a b).2 := by
  unfold minmaxI
  by_cases h : a ≤ b
  · simp [h]
  · simp [h]; omega

theorem minmaxI_eq (a b : Int) : minmaxI a b = (minI a b, maxI a b) := by
  by_cases h : a ≤ b
  · have hmin : minI a b = a := by simp [minI, h]
    have hmax : maxI a b = b := by
      unfold maxI
      by_cases hge : a ≥ b
      · simp [hge]; omega
      · simp [hge]
    simp [minmaxI, h, hmin, hmax]
  · have hb : b ≤ a := by omega
    have hmin : minI a b = b := by simp [minI, h]
    have hge : a ≥ b := by omega
    have hmax : maxI a b = a := by simp [maxI, hge]
    simp [minmaxI, h, hmin, hmax]

theorem minmaxI_comm (a b : Int) : minmaxI b a = minmaxI a b := by
  rw [minmaxI_eq b a, minmaxI_eq a b]
  simp [minI_comm b a, maxI_comm b a]

theorem minmaxI_idempotent (a : Int) : minmaxI a a = (a, a) := by
  simp [minmaxI]

end CmpX

/-! ## `opsx.x` — Bound / ControlFlow / CoroutineState helpers -/

namespace OpsX

inductive Bound (α : Type) where
  | included (value : α)
  | excluded (value : α)
  | unbounded

inductive ControlFlow (β γ : Type) where
  | cont (value : γ)
  | brk (value : β)

inductive CoroutineState (γ ρ : Type) where
  | yielded (value : γ)
  | complete (value : ρ)

def boundAsRef : Bound Int → Int
  | .included v => v
  | .excluded v => v
  | .unbounded => 0

def boundMap (f : Int → Int) : Bound Int → Bound Int
  | .included v => .included (f v)
  | .excluded v => .excluded (f v)
  | .unbounded => .unbounded

def controlIsBreak : ControlFlow Int Int → Bool
  | .brk _ => true
  | .cont _ => false

def controlIsContinue : ControlFlow Int Int → Bool
  | .brk _ => false
  | .cont _ => true

def controlIntoValue : ControlFlow Int Int → Int
  | .brk v => v
  | .cont v => v

def controlBreakValue : ControlFlow Int Int → Option Int
  | .brk v => some v
  | .cont _ => none

def controlContinueValue : ControlFlow Int Int → Option Int
  | .brk _ => none
  | .cont v => some v

def controlMapBreak (f : Int → Int) : ControlFlow Int Int → ControlFlow Int Int
  | .brk v => .brk (f v)
  | .cont v => .cont v

def controlMapContinue (f : Int → Int) : ControlFlow Int Int → ControlFlow Int Int
  | .brk v => .brk v
  | .cont v => .cont (f v)

theorem boundAsRef_included (v : Int) : boundAsRef (.included v) = v := rfl
theorem boundAsRef_excluded (v : Int) : boundAsRef (.excluded v) = v := rfl
theorem boundAsRef_unbounded : boundAsRef (.unbounded : Bound Int) = 0 := rfl

theorem boundMap_id (b : Bound Int) : boundMap (fun x => x) b = b := by
  cases b <;> rfl

theorem boundMap_comp (f g : Int → Int) (b : Bound Int) :
    boundMap f (boundMap g b) = boundMap (fun x => f (g x)) b := by
  cases b <;> rfl

theorem boundMap_unbounded (f : Int → Int) :
    boundMap f (.unbounded : Bound Int) = .unbounded := rfl

theorem boundAsRef_boundMap_included (f : Int → Int) (v : Int) :
    boundAsRef (boundMap f (.included v)) = f v := rfl

theorem boundAsRef_boundMap_excluded (f : Int → Int) (v : Int) :
    boundAsRef (boundMap f (.excluded v)) = f v := rfl

theorem boundAsRef_boundMap_unbounded (f : Int → Int) :
    boundAsRef (boundMap f (.unbounded : Bound Int)) = 0 := rfl

theorem control_isBreak_iff_not_isContinue (flow : ControlFlow Int Int) :
    controlIsBreak flow = true ↔ ¬ controlIsContinue flow = true := by
  cases flow <;> simp [controlIsBreak, controlIsContinue]

theorem control_isContinue_iff_not_isBreak (flow : ControlFlow Int Int) :
    controlIsContinue flow = true ↔ ¬ controlIsBreak flow = true := by
  cases flow <;> simp [controlIsBreak, controlIsContinue]

theorem controlIntoValue_brk (v : Int) : controlIntoValue (.brk v) = v := rfl
theorem controlIntoValue_cont (v : Int) : controlIntoValue (.cont v) = v := rfl

theorem controlBreakValue_isSome_iff (flow : ControlFlow Int Int) :
    (controlBreakValue flow).isSome = true ↔ controlIsBreak flow = true := by
  cases flow <;> simp [controlBreakValue, controlIsBreak]

theorem controlContinueValue_isSome_iff (flow : ControlFlow Int Int) :
    (controlContinueValue flow).isSome = true ↔ controlIsContinue flow = true := by
  cases flow <;> simp [controlContinueValue, controlIsContinue]

theorem controlBreakValue_cont_none (v : Int) :
    controlBreakValue (.cont v) = none := rfl

theorem control_mapBreak_id (flow : ControlFlow Int Int) :
    controlMapBreak (fun x => x) flow = flow := by
  cases flow <;> rfl

theorem control_mapBreak_comp (f g : Int → Int) (flow : ControlFlow Int Int) :
    controlMapBreak f (controlMapBreak g flow) =
      controlMapBreak (fun x => f (g x)) flow := by
  cases flow <;> rfl

theorem control_mapBreak_cont (f : Int → Int) (v : Int) :
    controlMapBreak f (.cont v) = .cont v := rfl

theorem control_mapBreak_brk (f : Int → Int) (v : Int) :
    controlMapBreak f (.brk v) = .brk (f v) := rfl

theorem control_mapContinue_id (flow : ControlFlow Int Int) :
    controlMapContinue (fun x => x) flow = flow := by
  cases flow <;> rfl

theorem control_mapContinue_comp (f g : Int → Int) (flow : ControlFlow Int Int) :
    controlMapContinue f (controlMapContinue g flow) =
      controlMapContinue (fun x => f (g x)) flow := by
  cases flow <;> rfl

theorem control_mapContinue_brk (f : Int → Int) (v : Int) :
    controlMapContinue f (.brk v) = .brk v := rfl

theorem control_mapContinue_cont (f : Int → Int) (v : Int) :
    controlMapContinue f (.cont v) = .cont (f v) := rfl

/-- Mirror of base integer operator wrappers for unbounded `Int` (overflow is
    not modelled; see ledger). -/
def opsAdd (a b : Int) : Int := a + b
def opsSub (a b : Int) : Int := a - b
def opsMul (a b : Int) : Int := a * b
def opsNeg (a : Int) : Int := 0 - a

theorem opsNeg_neg (a : Int) : opsNeg (opsNeg a) = a := by
  unfold opsNeg; omega

theorem opsSub_self (a : Int) : opsSub a a = 0 := by
  unfold opsSub; omega

theorem opsAdd_zero (a : Int) : opsAdd a 0 = a := by
  unfold opsAdd; omega

theorem opsMul_one (a : Int) : opsMul a 1 = a := by
  unfold opsMul; omega

theorem opsAdd_comm (a b : Int) : opsAdd a b = opsAdd b a := by
  unfold opsAdd; omega

theorem opsMul_comm (a b : Int) : opsMul a b = opsMul b a := by
  unfold opsMul; rw [Int.mul_comm]

end OpsX

/-! ## `rangex.x` — range wrappers, remaining sizes, from-iterator -/

namespace RangeX

structure Range where
  start : Int
  stop : Int

structure RangeInclusive where
  start : Int
  stop : Int

structure RangeFrom where
  start : Int

structure RangeTo where
  stop : Int

structure RangeToInclusive where
  stop : Int

structure RangeFull where
  marker : Int

structure RangeIter where
  value : Int
  done : Bool
  stop : Int
  inclusiveEnd : Bool

structure RangeInclusiveIter where
  value : Int
  done : Bool
  stop : Int

structure RangeFromIter where
  value : Int

def rangeFromContains (r : RangeFrom) (v : Int) : Bool := decide (v ≥ r.start)

def rangeToContains (r : RangeTo) (v : Int) : Bool := decide (v < r.stop)

def rangeToInclusiveContains (r : RangeToInclusive) (v : Int) : Bool :=
  decide (v ≤ r.stop)

def rangeIsSubset (a b : Range) : Bool :=
  decide (a.start ≥ b.start ∧ a.stop ≤ b.stop)

def rangeFullNew : RangeFull := { marker := 0 }

def rangeInclusiveIntoInner (r : RangeInclusive) : Int × Int := (r.start, r.stop)

def rangeIterRemainder (it : RangeIter) : Int :=
  if it.done then 0
  else if it.inclusiveEnd then
    if it.value > it.stop then 0 else it.stop - it.value + 1
  else
    if it.value ≥ it.stop then 0 else it.stop - it.value

def rangeInclusiveIterRemainder (it : RangeInclusiveIter) : Int :=
  if it.done then 0
  else if it.value > it.stop then 0 else it.stop - it.value + 1

def rangeFromIterNext (it : RangeFromIter) : Option Int × RangeFromIter :=
  (some it.value, { value := it.value + 1 })

def rangeFromIterRemainder (_it : RangeFromIter) : Int := -1

theorem rangeFromContains_iff (r : RangeFrom) (v : Int) :
    rangeFromContains r v = true ↔ v ≥ r.start := by
  simp [rangeFromContains]

theorem rangeToContains_iff (r : RangeTo) (v : Int) :
    rangeToContains r v = true ↔ v < r.stop := by
  simp [rangeToContains]

theorem rangeToInclusiveContains_iff (r : RangeToInclusive) (v : Int) :
    rangeToInclusiveContains r v = true ↔ v ≤ r.stop := by
  simp [rangeToInclusiveContains]

theorem rangeIsSubset_refl (a : Range) : rangeIsSubset a a = true := by
  simp [rangeIsSubset]

theorem rangeIsSubset_trans (a b c : Range)
    (hab : rangeIsSubset a b = true) (hbc : rangeIsSubset b c = true) :
    rangeIsSubset a c = true := by
  simp [rangeIsSubset] at *
  omega

theorem rangeIsSubset_antisymm (a b : Range)
    (hab : rangeIsSubset a b = true) (hba : rangeIsSubset b a = true) :
    a = b := by
  simp [rangeIsSubset] at *
  cases a; cases b; simp_all
  omega

theorem rangeFullNew_marker : rangeFullNew.marker = 0 := rfl

theorem rangeInclusiveIntoInner_eq (r : RangeInclusive) :
    rangeInclusiveIntoInner r = (r.start, r.stop) := rfl

theorem rangeIterRemainder_done (it : RangeIter) (h : it.done = true) :
    rangeIterRemainder it = 0 := by
  simp [rangeIterRemainder, h]

theorem rangeIterRemainder_exclusive (it : RangeIter)
    (hd : it.done = false) (hi : it.inclusiveEnd = false) :
    rangeIterRemainder it = if it.value ≥ it.stop then 0 else it.stop - it.value := by
  simp [rangeIterRemainder, hd, hi]

theorem rangeIterRemainder_inclusive (it : RangeIter)
    (hd : it.done = false) (hi : it.inclusiveEnd = true) :
    rangeIterRemainder it = if it.value > it.stop then 0 else it.stop - it.value + 1 := by
  simp [rangeIterRemainder, hd, hi]

theorem rangeIterRemainder_exclusive_pos_iff (it : RangeIter)
    (hd : it.done = false) (hi : it.inclusiveEnd = false) :
    0 < rangeIterRemainder it ↔ it.value < it.stop := by
  rw [rangeIterRemainder_exclusive it hd hi]
  by_cases h : it.value ≥ it.stop <;> simp [h] <;> omega

theorem rangeIterRemainder_inclusive_pos_iff (it : RangeIter)
    (hd : it.done = false) (hi : it.inclusiveEnd = true) :
    0 < rangeIterRemainder it ↔ it.value ≤ it.stop := by
  rw [rangeIterRemainder_inclusive it hd hi]
  by_cases h : it.value > it.stop <;> simp [h] <;> omega

theorem rangeInclusiveIterRemainder_pos_iff (it : RangeInclusiveIter)
    (hd : it.done = false) :
    0 < rangeInclusiveIterRemainder it ↔ it.value ≤ it.stop := by
  unfold rangeInclusiveIterRemainder
  simp only [hd, Bool.false_eq_true, if_false]
  by_cases h : it.value > it.stop <;> simp [h] <;> omega

theorem rangeFromIterNext_spec (it : RangeFromIter) :
    rangeFromIterNext it = (some it.value, { value := it.value + 1 }) := rfl

theorem rangeFromIterNext_advances (it : RangeFromIter) :
    (rangeFromIterNext it).2.value = it.value + 1 := rfl

theorem rangeFromIterRemainder_neg_one (it : RangeFromIter) :
    rangeFromIterRemainder it = -1 := rfl

end RangeX

/-! ## `cstr.x` — NUL-terminated byte strings -/

namespace CStr

inductive CStrError where
  | interiorNul
  | notNulTerminated
  deriving DecidableEq, Repr

inductive CResult (α : Type) where
  | ok (value : α)
  | error (problem : CStrError)

/-- Index of the first zero byte, or the length when none is present
    (`cstr_content_end`). -/
def contentEnd : List Nat → Nat
  | [] => 0
  | x :: xs => if x = 0 then 0 else 1 + contentEnd xs

theorem contentEnd_cons_zero (xs : List Nat) : contentEnd (0 :: xs) = 0 := by
  simp [contentEnd]

theorem contentEnd_cons_nonzero (x : Nat) (xs : List Nat) (h : x ≠ 0) :
    contentEnd (x :: xs) = 1 + contentEnd xs := by
  simp [contentEnd, h]

theorem contentEnd_le_length (data : List Nat) :
    contentEnd data ≤ data.length := by
  induction data with
  | nil => simp [contentEnd]
  | cons x xs ih =>
    by_cases h : x = 0
    · simp [contentEnd, h]
    · simp [contentEnd, h]; omega

theorem contentEnd_eq_length_iff (data : List Nat) :
    contentEnd data = data.length ↔ ∀ x ∈ data, x ≠ 0 := by
  induction data with
  | nil => simp [contentEnd]
  | cons x xs ih =>
    by_cases h : x = 0
    · simp [contentEnd, h]
    · rw [contentEnd_cons_nonzero x xs h]
      constructor
      · intro hlen y hy
        rcases List.mem_cons.mp hy with hxy | hy
        · rw [hxy]; exact h
        · have hxslen : contentEnd xs = xs.length := by
            simp at hlen; omega
          exact (ih.mp hxslen) y hy
      · intro hall
        have hxs : ∀ y ∈ xs, y ≠ 0 :=
          fun y hy => hall y (List.mem_cons_of_mem x hy)
        have hlen := ih.mpr hxs
        simp; omega

theorem contentEnd_eq_zero_iff (data : List Nat) :
    contentEnd data = 0 ↔ data = [] ∨ ∃ rest, data = 0 :: rest := by
  cases data with
  | nil => simp [contentEnd]
  | cons x xs =>
    by_cases h : x = 0
    · simp [contentEnd, h]
    · rw [contentEnd_cons_nonzero x xs h]
      constructor
      · intro hc; omega
      · intro hr
        rcases hr with hnil | ⟨rest, hrest⟩
        · simp at hnil
        · have hx : x = 0 := by injection hrest
          exact absurd hx h

/-- `hasInteriorNul` scans for any zero byte; note that this includes a trailing
    NUL, so `cstr_new` uses it on raw content before appending the terminator. -/
def hasInteriorNul : List Nat → Bool
  | [] => false
  | x :: xs => decide (x = 0) || hasInteriorNul xs

theorem hasInteriorNul_eq_true_iff (data : List Nat) :
    hasInteriorNul data = true ↔ 0 ∈ data := by
  induction data with
  | nil => simp [hasInteriorNul]
  | cons x xs ih =>
    by_cases h : x = 0
    · subst x; simp [hasInteriorNul]
    · have hd : decide (x = 0) = false := by simp [h]
      rw [hasInteriorNul, hd]
      simp only [Bool.false_or]
      rw [ih]
      constructor
      · intro hx
        exact List.mem_cons_of_mem x hx
      · intro hx
        rcases List.mem_cons.mp hx with h0 | hx
        · exact absurd h0.symm h
        · exact hx

theorem hasInteriorNul_iff_contentEnd_lt (data : List Nat) :
    hasInteriorNul data = true ↔ contentEnd data < data.length := by
  induction data with
  | nil => simp [hasInteriorNul, contentEnd]
  | cons x xs ih =>
    by_cases h : x = 0
    · subst x; simp [hasInteriorNul, contentEnd]
    · have hd : decide (x = 0) = false := by simp [h]
      rw [hasInteriorNul, hd, Bool.false_or]
      rw [contentEnd_cons_nonzero x xs h]
      simp only [List.length_cons]
      rw [ih]
      constructor <;> intro hh <;> omega

/-- Content prefix before the first NUL (`cstr_to_bytes`). -/
def toBytes (data : List Nat) : List Nat :=
  data.take (contentEnd data)

theorem toBytes_cons_nonzero (x : Nat) (xs : List Nat) (h : x ≠ 0) :
    toBytes (x :: xs) = x :: toBytes xs := by
  unfold toBytes
  rw [contentEnd_cons_nonzero x xs h]
  rw [show 1 + contentEnd xs = contentEnd xs + 1 by omega]
  rw [List.take_succ_cons]

theorem toBytes_cons_zero (xs : List Nat) : toBytes (0 :: xs) = [] := by
  simp [toBytes, contentEnd]

theorem toBytes_length (data : List Nat) : (toBytes data).length = contentEnd data := by
  rw [toBytes, List.length_take]
  have h := contentEnd_le_length data
  omega

theorem toBytes_no_zero (data : List Nat) : ∀ x ∈ toBytes data, x ≠ 0 := by
  induction data with
  | nil => simp [toBytes, contentEnd]
  | cons x xs ih =>
    by_cases h : x = 0
    · simp [toBytes_cons_zero, h]
    · rw [toBytes_cons_nonzero x xs h]
      intro y hy
      rcases List.mem_cons.mp hy with hxy | hy
      · rw [hxy]; exact h
      · exact ih y hy

theorem toBytes_idempotent (data : List Nat) :
    toBytes (toBytes data) = toBytes data := by
  have hlen : contentEnd (toBytes data) = (toBytes data).length :=
    (contentEnd_eq_length_iff (toBytes data)).mpr (toBytes_no_zero data)
  unfold toBytes at hlen ⊢
  rw [hlen]
  exact List.take_length

theorem toBytes_of_no_zero (data : List Nat)
    (h : ∀ x ∈ data, x ≠ 0) : toBytes data = data := by
  unfold toBytes
  rw [(contentEnd_eq_length_iff data).mpr h]
  exact List.take_length

theorem noZero_of_hasInteriorNul_false (data : List Nat)
    (h : hasInteriorNul data = false) : ∀ x ∈ data, x ≠ 0 := by
  intro x hx hx0
  have hmem : hasInteriorNul data = true := by
    rw [hasInteriorNul_eq_true_iff]
    rw [← hx0]
    exact hx
  rw [h] at hmem
  contradiction

theorem contentEnd_append_zero (data : List Nat) :
    contentEnd (data ++ [0]) = contentEnd data := by
  induction data with
  | nil => simp [contentEnd]
  | cons x xs ih =>
    by_cases h : x = 0
    · simp [contentEnd, h]
    · simp [contentEnd, h, ih]

theorem contentEnd_append_zero_of_no_zero (data : List Nat)
    (h : ∀ x ∈ data, x ≠ 0) :
    contentEnd (data ++ [0]) = data.length := by
  rw [contentEnd_append_zero, (contentEnd_eq_length_iff data).mpr h]

/-- `cstr_new`: reject input containing NUL, otherwise append a terminator. -/
def newCStr (data : List Nat) : CResult (List Nat) :=
  if hasInteriorNul data then .error .interiorNul
  else .ok (data ++ [0])

theorem newCStr_error_iff (data : List Nat) :
    newCStr data = .error .interiorNul ↔ hasInteriorNul data = true := by
  unfold newCStr
  by_cases h : hasInteriorNul data = true
  · simp [h]
  · simp [h]

theorem newCStr_ok_iff (data : List Nat) (out : List Nat) :
    newCStr data = .ok out ↔ hasInteriorNul data = false ∧ out = data ++ [0] := by
  unfold newCStr
  by_cases h : hasInteriorNul data = true
  · simp [h]
  · have hf : hasInteriorNul data = false := by
      cases hb : hasInteriorNul data <;> simp_all
    simp [hf]
    exact ⟨Eq.symm, Eq.symm⟩

theorem newCStr_contentEnd (data : List Nat) (h : hasInteriorNul data = false) :
    contentEnd (data ++ [0]) = data.length := by
  apply contentEnd_append_zero_of_no_zero
  intro x hx h0
  rw [h0] at hx
  have hmem : hasInteriorNul data = true :=
    (hasInteriorNul_eq_true_iff data).mpr hx
  rw [h] at hmem
  contradiction

theorem newCStr_toBytes (data : List Nat) (h : hasInteriorNul data = false) :
    toBytes (data ++ [0]) = data := by
  unfold toBytes
  rw [newCStr_contentEnd data h]
  exact List.take_left

theorem newCStr_toBytes_idempotent (data : List Nat)
    (h : hasInteriorNul data = false) :
    toBytes (toBytes (data ++ [0])) = data := by
  rw [newCStr_toBytes data h,
    toBytes_of_no_zero data (noZero_of_hasInteriorNul_false data h)]

/-- Index of the first zero byte (`cstr_nul_position`). -/
def firstNul? : List Nat → Option Nat
  | [] => none
  | x :: xs => if x = 0 then some 0 else (firstNul? xs).map (· + 1)

theorem firstNul?_lt_length (data : List Nat) (i : Nat)
    (h : firstNul? data = some i) : i < data.length := by
  induction data generalizing i with
  | nil => simp [firstNul?] at h
  | cons x xs ih =>
    by_cases hx : x = 0
    · simp [firstNul?, hx] at h
      subst h
      simp
    · simp [firstNul?, hx] at h
      cases hfind : firstNul? xs with
      | none => simp [hfind] at h
      | some j =>
        simp [hfind] at h
        subst h
        have hj := ih j hfind
        simp; omega

theorem firstNul?_eq_some_contentEnd (data : List Nat)
    (h : hasInteriorNul data = true) :
    firstNul? data = some (contentEnd data) := by
  induction data with
  | nil => simp [hasInteriorNul] at h
  | cons x xs ih =>
    by_cases hx : x = 0
    · simp [firstNul?, contentEnd, hx]
    · have hd : decide (x = 0) = false := by simp [hx]
      rw [hasInteriorNul, hd, Bool.false_or] at h
      simp [firstNul?, contentEnd, hx, ih h]
      omega

theorem firstNul?_some_implies_hasInteriorNul (data : List Nat) (i : Nat)
    (h : firstNul? data = some i) : hasInteriorNul data = true := by
  induction data generalizing i with
  | nil => simp [firstNul?] at h
  | cons x xs ih =>
    by_cases hx : x = 0
    · simp [hasInteriorNul, hx]
    · simp [firstNul?, hx] at h
      rw [hasInteriorNul]
      have hd : decide (x = 0) = false := by simp [hx]
      rw [hd, Bool.false_or]
      cases hfind : firstNul? xs with
      | none => simp [hfind] at h
      | some j =>
        simp [hfind] at h
        exact ih j hfind

theorem firstNul?_eq_none_of_no_nul (data : List Nat)
    (h : hasInteriorNul data = false) : firstNul? data = none := by
  cases hn : firstNul? data with
  | none => rfl
  | some i =>
    exfalso
    have hmem := firstNul?_some_implies_hasInteriorNul data i hn
    rw [h] at hmem
    contradiction

theorem firstNul?_append_zero_of_no_nul (pre post : List Nat)
    (h : hasInteriorNul pre = false) :
    firstNul? (pre ++ [0] ++ post) = some pre.length := by
  induction pre with
  | nil => simp [firstNul?]
  | cons x xs ih =>
    have hx : x ≠ 0 := by
      intro hxz; subst hxz
      have : hasInteriorNul (0 :: xs) = true := by simp [hasInteriorNul]
      rw [h] at this; contradiction
    have hxs : hasInteriorNul xs = false := by
      have hd : decide (x = 0) = false := by simp [hx]
      rw [hasInteriorNul, hd, Bool.false_or] at h
      exact h
    have hpre : x :: xs ++ [0] ++ post = x :: (xs ++ [0] ++ post) := by simp
    rw [hpre]
    have htail : firstNul? (xs ++ 0 :: post) = some xs.length := by
      have hih := ih hxs
      simpa [List.append_assoc] using hih
    have hfx : firstNul? (x :: (xs ++ [0] ++ post)) =
        (firstNul? (xs ++ [0] ++ post)).map (· + 1) := by
      simp [firstNul?, hx]
    rw [hfx]
    have htail' : firstNul? (xs ++ [0] ++ post) = some xs.length := by
      simpa [List.append_assoc] using htail
    rw [htail']
    rfl

/-- `cstr_from_bytes_with_nul`: validate terminator and absence of interior NUL. -/
def fromBytesWithNul (data : List Nat) : CResult (List Nat) :=
  if data.isEmpty then .error .notNulTerminated
  else
    match data.getLast? with
    | none => .error .notNulTerminated
    | some last =>
      if last ≠ 0 then .error .notNulTerminated
      else if hasInteriorNul data.dropLast then .error .interiorNul
      else .ok data

theorem fromBytesWithNul_nil :
    fromBytesWithNul [] = .error .notNulTerminated := by
  simp [fromBytesWithNul]

theorem fromBytesWithNul_last_nonzero (pre : List Nat) (x : Nat) (hx : x ≠ 0) :
    fromBytesWithNul (pre ++ [x]) = .error .notNulTerminated := by
  unfold fromBytesWithNul
  have hne : (pre ++ [x]).isEmpty = false := by simp
  simp [hne, List.getLast?_append, hx]

theorem fromBytesWithNul_ok (pre : List Nat) (h : hasInteriorNul pre = false) :
    fromBytesWithNul (pre ++ [0]) = .ok (pre ++ [0]) := by
  unfold fromBytesWithNul
  have hne : (pre ++ [0]).isEmpty = false := by simp
  simp [hne, List.getLast?_append, List.dropLast_append, h]

theorem fromBytesWithNul_interior (pre : List Nat) (h : hasInteriorNul pre = true) :
    fromBytesWithNul (pre ++ [0]) = .error .interiorNul := by
  unfold fromBytesWithNul
  have hne : (pre ++ [0]).isEmpty = false := by simp
  simp [hne, List.getLast?_append, List.dropLast_append, h]

/-- `cstr_from_bytes_until_nul`: take bytes through the first NUL. -/
def fromBytesUntilNul (data : List Nat) : CResult (List Nat) :=
  match firstNul? data with
  | some i => .ok (data.take (i + 1))
  | none => .error .notNulTerminated

theorem fromBytesUntilNul_no_nul (data : List Nat)
    (h : hasInteriorNul data = false) :
    fromBytesUntilNul data = .error .notNulTerminated := by
  unfold fromBytesUntilNul
  rw [firstNul?_eq_none_of_no_nul data h]

theorem fromBytesUntilNul_some (data : List Nat) (i : Nat)
    (h : firstNul? data = some i) :
    fromBytesUntilNul data = .ok (data.take (i + 1)) := by
  unfold fromBytesUntilNul; simp [h]

theorem fromBytesUntilNul_append_zero (pre post : List Nat)
    (h : hasInteriorNul pre = false) :
    fromBytesUntilNul (pre ++ [0] ++ post) = .ok (pre ++ [0]) := by
  unfold fromBytesUntilNul
  rw [firstNul?_append_zero_of_no_nul pre post h]
  have htake : (pre ++ [0] ++ post).take (pre.length + 1) = pre ++ [0] := by
    have hlen : (pre ++ [0]).length = pre.length + 1 := by simp
    rw [← hlen]
    exact List.take_left
  exact congrArg CResult.ok htake

theorem isEmpty_iff (data : List Nat) :
    contentEnd data = 0 ↔ data = [] ∨ ∃ rest, data = 0 :: rest :=
  contentEnd_eq_zero_iff data

end CStr

/-! ## `numx.x` — unsigned/signed bounds, u8/i8 bytes, bool/char helpers -/

namespace NumX

def NUMX_F32_EXPONENT_MASK : Nat := 2139095040
def NUMX_F32_MANTISSA_MASK : Nat := 8388607
def NUMX_F32_SIGN_MASK : Int := -2147483648
def NUMX_F64_EXPONENT_MASK : Nat := 9218868437227405312
def NUMX_F64_MANTISSA_MASK : Nat := 4503599627370495
def NUMX_F64_SIGN_MASK : Int := -9223372036854775807 - 1
def NUMX_I8_MAX : Int := 127
def NUMX_I8_MIN : Int := -128
def NUMX_I16_MAX : Int := 32767
def NUMX_I16_MIN : Int := -32768
def NUMX_I32_MAX : Int := 2147483647
def NUMX_I32_MIN : Int := -2147483648
def NUMX_I64_MAX : Int := 9223372036854775807
def NUMX_I64_MIN : Int := -9223372036854775807 - 1
def NUMX_U8_MAX : Int := 255
def NUMX_U16_MAX : Int := 65535
def NUMX_U32_MAX : Int := 4294967295
def NUMX_U64_MAX : Int := -1

theorem f32_masks_decompose :
    NUMX_F32_EXPONENT_MASK + NUMX_F32_MANTISSA_MASK + 1 = 2 ^ 31 := by decide

theorem f32_masks_disjoint :
    NUMX_F32_EXPONENT_MASK &&& NUMX_F32_MANTISSA_MASK = 0 := by decide

theorem f64_masks_decompose :
    NUMX_F64_EXPONENT_MASK + NUMX_F64_MANTISSA_MASK + 1 = 2 ^ 63 := by decide

theorem f64_masks_disjoint :
    NUMX_F64_EXPONENT_MASK &&& NUMX_F64_MANTISSA_MASK = 0 := by decide

theorem f32_sign_mask_eq : NUMX_F32_SIGN_MASK = -(2 ^ 31) := by decide

theorem f64_sign_mask_eq : NUMX_F64_SIGN_MASK = -(2 ^ 63) := by decide

theorem u64_max_eq_neg_one : NUMX_U64_MAX = -1 := rfl

def signedAddUnsigned (a b max : Int) : Option Int :=
  if b < 0 then none
  else if a > max - b then none
  else some (a + b)

def signedSubUnsigned (a b max : Int) : Option Int :=
  if b < 0 then none
  else if a < (0 - max - 1) + b then none
  else some (a - b)

theorem signedAddUnsigned_some_of_bounds {a b m : Int}
    (hb : 0 ≤ b) (hle : a + b ≤ m) :
    signedAddUnsigned a b m = some (a + b) := by
  unfold signedAddUnsigned
  have hb' : ¬ b < 0 := by omega
  have hgt : ¬ a > m - b := by omega
  simp [hb', hgt]

theorem signedAddUnsigned_spec {a b m v : Int}
    (h : signedAddUnsigned a b m = some v) :
    0 ≤ b ∧ a + b ≤ m ∧ v = a + b := by
  unfold signedAddUnsigned at h
  by_cases hb : b < 0
  · simp [hb] at h
  · by_cases hgt : a > m - b
    · simp [hb, hgt] at h
    · simp [hb, hgt] at h
      omega

theorem signedAddUnsigned_none_iff (a b m : Int) :
    signedAddUnsigned a b m = none ↔ b < 0 ∨ a + b > m := by
  unfold signedAddUnsigned
  by_cases hb : b < 0
  · simp [hb]
  · by_cases hgt : a > m - b
    · have : a + b > m := by omega
      simp [hb, hgt, this]
    · have hle : ¬ a + b > m := by omega
      simp [hb, hgt, hle]

theorem signedSubUnsigned_some_of_bounds {a b m : Int}
    (hb : 0 ≤ b) (hge : (0 - m - 1) + b ≤ a) :
    signedSubUnsigned a b m = some (a - b) := by
  unfold signedSubUnsigned
  have hb' : ¬ b < 0 := by omega
  have hlt : ¬ a < (0 - m - 1) + b := by omega
  rw [if_neg hb', if_neg hlt]

theorem signedSubUnsigned_spec {a b m v : Int}
    (h : signedSubUnsigned a b m = some v) :
    0 ≤ b ∧ v = a - b ∧ a ≥ (0 - m - 1) + b := by
  unfold signedSubUnsigned at h
  by_cases hb : b < 0
  · rw [if_pos hb] at h; simp at h
  · rw [if_neg hb] at h
    by_cases hlt : a < (0 - m - 1) + b
    · rw [if_pos hlt] at h; simp at h
    · rw [if_neg hlt] at h
      simp at h
      omega

theorem signedSubUnsigned_none_iff (a b m : Int) :
    signedSubUnsigned a b m = none ↔ b < 0 ∨ a < (0 - m - 1) + b := by
  unfold signedSubUnsigned
  by_cases hb : b < 0
  · simp [hb]
  · by_cases hlt : a < (0 - m - 1) + b
    · simp [hb, hlt]
    · simp [hb, hlt]

theorem signedSub_signedAdd_roundtrip (a b m : Int)
    (hb : 0 ≤ b) (hle : a + b ≤ m) (hmin : 0 - m - 1 ≤ a) :
    signedSubUnsigned (a + b) b m = some a := by
  have h := signedSubUnsigned_some_of_bounds (a := a + b) (b := b) (m := m) hb (by omega)
  have hsub : a + b - b = a := by omega
  rwa [hsub] at h

def numx_i8_checked_add_unsigned (a b : Int) : Option Int :=
  signedAddUnsigned a b 127
def numx_i8_checked_sub_unsigned (a b : Int) : Option Int :=
  signedSubUnsigned a b 127
def numx_i16_checked_add_unsigned (a b : Int) : Option Int :=
  signedAddUnsigned a b 32767
def numx_i16_checked_sub_unsigned (a b : Int) : Option Int :=
  signedSubUnsigned a b 32767
def numx_i32_checked_add_unsigned (a b : Int) : Option Int :=
  signedAddUnsigned a b 2147483647
def numx_i32_checked_sub_unsigned (a b : Int) : Option Int :=
  signedSubUnsigned a b 2147483647
def numx_i64_checked_add_unsigned (a b : Int) : Option Int :=
  signedAddUnsigned a b 9223372036854775807
def numx_i64_checked_sub_unsigned (a b : Int) : Option Int :=
  signedSubUnsigned a b 9223372036854775807

theorem i8_add_unsigned_boundary :
    numx_i8_checked_add_unsigned 100 27 = some 127 := by
  apply signedAddUnsigned_some_of_bounds <;> omega

theorem i8_add_unsigned_overflow :
    numx_i8_checked_add_unsigned 100 28 = none := by
  rw [numx_i8_checked_add_unsigned, signedAddUnsigned_none_iff]
  omega

theorem i8_sub_unsigned_boundary :
    numx_i8_checked_sub_unsigned (-128) 0 = some (-128) := by
  apply signedSubUnsigned_some_of_bounds <;> omega

theorem i8_sub_unsigned_underflow :
    numx_i8_checked_sub_unsigned (-128) 1 = none := by
  rw [numx_i8_checked_sub_unsigned, signedSubUnsigned_none_iff]
  omega

theorem i16_add_unsigned_boundary :
    numx_i16_checked_add_unsigned 32767 0 = some 32767 := by
  apply signedAddUnsigned_some_of_bounds <;> omega

theorem i16_sub_unsigned_underflow :
    numx_i16_checked_sub_unsigned (-32768) 1 = none := by
  rw [numx_i16_checked_sub_unsigned, signedSubUnsigned_none_iff]
  omega

theorem i32_add_unsigned_overflow :
    numx_i32_checked_add_unsigned 2147483647 1 = none := by
  rw [numx_i32_checked_add_unsigned, signedAddUnsigned_none_iff]
  omega

theorem i64_add_unsigned_boundary :
    numx_i64_checked_add_unsigned 9223372036854775800 7 =
      some 9223372036854775807 := by
  apply signedAddUnsigned_some_of_bounds <;> omega

theorem i64_sub_unsigned_underflow :
    numx_i64_checked_sub_unsigned (-9223372036854775807 - 1) 1 = none := by
  rw [numx_i64_checked_sub_unsigned, signedSubUnsigned_none_iff]
  omega

def u8ToBytes (value : Int) : List Nat :=
  [((value % 256).toNat)]

def u8FromBytes (data : List Nat) : Option Nat :=
  data[0]?

def i8FromBytesByte (raw : Nat) : Int :=
  if raw ≥ 128 then (raw : Int) - 256 else (raw : Int)

def i8FromBytes (data : List Nat) : Option Int :=
  match data[0]? with
  | some raw => some (i8FromBytesByte raw)
  | none => none

theorem u8ToBytes_length (value : Int) : (u8ToBytes value).length = 1 := rfl

theorem u8FromBytes_u8ToBytes (value : Int) :
    u8FromBytes (u8ToBytes value) = some (value % 256).toNat := by
  simp [u8FromBytes, u8ToBytes]

theorem u8FromBytes_u8ToBytes_of_range (value : Int)
    (h0 : 0 ≤ value) (h1 : value < 256) :
    u8FromBytes (u8ToBytes value) = some value.toNat := by
  rw [u8FromBytes_u8ToBytes, Int.emod_eq_of_lt h0 h1]

theorem u8ToBytes_mod_256 (value : Int) :
    u8ToBytes (value + 256) = u8ToBytes value := by
  unfold u8ToBytes
  have h : (value + 256) % 256 = value % 256 := by
    have := Int.add_mul_emod_self_left value 256 1
    simpa using this
  rw [h]

theorem u8FromBytes_nil : u8FromBytes [] = none := rfl

theorem u8FromBytes_cons (b : Nat) (rest : List Nat) :
    u8FromBytes (b :: rest) = some b := rfl

theorem i8FromBytesByte_range (raw : Nat) (h : raw < 256) :
    -128 ≤ i8FromBytesByte raw ∧ i8FromBytesByte raw ≤ 127 := by
  unfold i8FromBytesByte
  by_cases hge : raw ≥ 128 <;> simp [hge] <;> omega

theorem i8FromBytes_u8ToBytes_roundtrip (value : Int)
    (hlo : -128 ≤ value) (hhi : value ≤ 127) :
    i8FromBytes (u8ToBytes value) = some value := by
  have hmod : value % 256 = if 0 ≤ value then value else value + 256 := by
    by_cases h : 0 ≤ value
    · rw [if_pos h]; exact Int.emod_eq_of_lt h (by omega)
    · rw [if_neg h]
      have hle1 : value / 256 ≤ -1 := by
        rw [Int.ediv_le_iff_le_mul (by decide : (0:Int) < 256)]
        omega
      have hge1 : -1 ≤ value / 256 := by
        rw [Int.le_ediv_iff_mul_le (by decide : (0:Int) < 256)]
        omega
      have hdiv : value / 256 = -1 := by omega
      have hdef := Int.mul_ediv_add_emod value 256
      rw [hdiv] at hdef
      omega
  unfold i8FromBytes u8ToBytes i8FromBytesByte
  simp only [List.getElem?_cons_zero]
  rw [hmod]
  by_cases hpos : 0 ≤ value
  · rw [if_pos hpos]
    have htn : (value.toNat : Int) = value := Int.toNat_of_nonneg hpos
    have hlt128 : ¬ value.toNat ≥ 128 := by
      intro hh
      have hcast : (value.toNat : Int) ≥ 128 := by exact_mod_cast hh
      omega
    rw [if_neg hlt128]
    exact congrArg some htn
  · rw [if_neg hpos]
    have hval0 : 0 ≤ value + 256 := by omega
    have htn : ((value + 256).toNat : Int) = value + 256 := Int.toNat_of_nonneg hval0
    have hge128 : (value + 256).toNat ≥ 128 := by
      have hcast : ((value + 256).toNat : Int) ≥ 128 := by rw [htn]; omega
      exact (Int.ofNat_le).mp hcast
    rw [if_pos hge128, htn]
    congr 1
    omega

def boolThen (condition : Bool) (action : Unit → Int) : Option Int :=
  if condition then some (action ()) else none

def boolThenSome (condition : Bool) (value : Int) : Option Int :=
  if condition then some value else none

inductive ResB (ε α : Type) where
  | ok (value : α)
  | error (problem : ε)

def boolOkOr (condition : Bool) (problem : Int) : ResB Int Unit :=
  if condition then .ok () else .error problem

def boolOkOrElse (condition : Bool) (makeError : Unit → Int) : ResB Int Unit :=
  if condition then .ok () else .error (makeError ())

def boolToggle (condition : Bool) : Bool := !condition

theorem boolThen_true (action : Unit → Int) :
    boolThen true action = some (action ()) := rfl

theorem boolThen_false (action : Unit → Int) :
    boolThen false action = none := rfl

theorem boolThenSome_true (value : Int) :
    boolThenSome true value = some value := rfl

theorem boolThenSome_false (value : Int) :
    boolThenSome false value = none := rfl

theorem boolOkOr_true (problem : Int) :
    boolOkOr true problem = .ok () := rfl

theorem boolOkOr_false (problem : Int) :
    boolOkOr false problem = .error problem := rfl

theorem boolOkOr_ok_iff (condition : Bool) (problem : Int) :
    boolOkOr condition problem = .ok () ↔ condition = true := by
  cases condition <;> simp [boolOkOr]

theorem boolOkOrElse_false (makeError : Unit → Int) :
    boolOkOrElse false makeError = .error (makeError ()) := rfl

theorem boolToggle_involutive (b : Bool) : boolToggle (boolToggle b) = b := by
  cases b <;> rfl

theorem boolToggle_eq_not (b : Bool) : boolToggle b = !b := rfl

def charFromDigit (value radix : Int) : Option Nat :=
  if radix < 2 ∨ radix > 36 then none
  else if value < 0 ∨ value ≥ radix then none
  else if value < 10 then some (48 + value).toNat
  else some (87 + value).toNat

theorem charFromDigit_invalid_radix (value radix : Int)
    (h : radix < 2 ∨ radix > 36) :
    charFromDigit value radix = none := by
  simp [charFromDigit, h]

theorem charFromDigit_invalid_value (value radix : Int)
    (hr0 : 2 ≤ radix) (hr1 : radix ≤ 36) (h : value < 0 ∨ value ≥ radix) :
    charFromDigit value radix = none := by
  have hb : ¬ (radix < 2 ∨ radix > 36) := by omega
  simp [charFromDigit, hb, h]

theorem charFromDigit_digit (value radix : Int)
    (hr0 : 2 ≤ radix) (hr1 : radix ≤ 36)
    (hv0 : 0 ≤ value) (h10 : value < 10) (hvr : value < radix) :
    charFromDigit value radix = some (48 + value).toNat := by
  have hb : ¬ (radix < 2 ∨ radix > 36) := by omega
  have hv : ¬ (value < 0 ∨ value ≥ radix) := by omega
  simp [charFromDigit, hb, hv, h10]

theorem charFromDigit_alpha (value radix : Int)
    (hr0 : 2 ≤ radix) (hr1 : radix ≤ 36)
    (hv0 : 10 ≤ value) (hvr : value < radix) :
    charFromDigit value radix = some (87 + value).toNat := by
  have hb : ¬ (radix < 2 ∨ radix > 36) := by omega
  have hv : ¬ (value < 0 ∨ value ≥ radix) := by omega
  have hn10 : ¬ value < 10 := by omega
  simp [charFromDigit, hb, hv, hn10]

theorem charFromDigit_examples :
    charFromDigit 0 10 = some 48 ∧ charFromDigit 9 10 = some 57 ∧
    charFromDigit 10 16 = some 97 ∧ charFromDigit 15 16 = some 102 ∧
    charFromDigit 16 16 = none ∧ charFromDigit 0 1 = none ∧
    charFromDigit 0 37 = none ∧ charFromDigit (-1) 10 = none := by
  decide

def charIsAssigned (code : Int) : Bool :=
  decide (0 ≤ code ∧ code ≤ 1114111 ∧ ¬ (55296 ≤ code ∧ code ≤ 57343))

theorem charIsAssigned_iff (code : Int) :
    charIsAssigned code = true ↔
      0 ≤ code ∧ code ≤ 1114111 ∧ ¬ (55296 ≤ code ∧ code ≤ 57343) := by
  unfold charIsAssigned
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

def charIsPrivateUse (code : Int) : Bool :=
  decide ((57344 ≤ code ∧ code ≤ 63743) ∨
    (983040 ≤ code ∧ code ≤ 1048573) ∨
    (1048576 ≤ code ∧ code ≤ 1114109))

theorem charIsPrivateUse_iff (code : Int) :
    charIsPrivateUse code = true ↔
      (57344 ≤ code ∧ code ≤ 63743) ∨
      (983040 ≤ code ∧ code ≤ 1048573) ∨
      (1048576 ≤ code ∧ code ≤ 1114109) := by
  unfold charIsPrivateUse
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem charAssigned_boundaries :
    charIsAssigned 0 = true ∧ charIsAssigned 55295 = true ∧
    charIsAssigned 55296 = false ∧ charIsAssigned 57343 = false ∧
    charIsAssigned 57344 = true ∧ charIsAssigned 1114111 = true ∧
    charIsAssigned 1114112 = false := by decide

theorem charPrivateUse_boundaries :
    charIsPrivateUse 57343 = false ∧ charIsPrivateUse 57344 = true ∧
    charIsPrivateUse 63743 = true ∧ charIsPrivateUse 63744 = false ∧
    charIsPrivateUse 983040 = true ∧ charIsPrivateUse 1048573 = true ∧
    charIsPrivateUse 1048574 = false ∧ charIsPrivateUse 1048576 = true ∧
    charIsPrivateUse 1114109 = true ∧ charIsPrivateUse 1114110 = false := by
  decide

end NumX

/-! ## `numbers.x` — NonZero / Wrapping / Saturating numeric wrappers -/

namespace Numbers

def nonzeroNew (value : Int) : Option Int :=
  if value = 0 then none else some value

def nonzeroNewUnchecked (value : Int) : Int := value

def nonzeroGet (value : Int) : Int :=
  if value = 0 then 1 else value  -- `_runtime_fail` else-branch modelled by 1

def nonzeroFromMut : Option Int → Option Int
  | none => none
  | some v => nonzeroNew v

def nonzeroFromStrRadix (parsed : Option Int) : Option Int :=
  match parsed with
  | none => none
  | some v => nonzeroNew v

def nonzeroOrOne (result : Int) : Int :=
  if result = 0 then 1 else result

theorem nonzeroNew_none_iff (v : Int) : nonzeroNew v = none ↔ v = 0 := by
  unfold nonzeroNew; by_cases h : v = 0 <;> simp [h]

theorem nonzeroNew_some_iff (v o : Int) :
    nonzeroNew v = some o ↔ v ≠ 0 ∧ o = v := by
  unfold nonzeroNew
  by_cases h : v = 0
  · simp [h]
  · simp only [if_neg h, Option.some.injEq]
    exact ⟨fun hv => ⟨h, hv.symm⟩, fun hh => hh.2.symm⟩

theorem nonzeroNew_some_ne_zero (v w : Int) (h : nonzeroNew v = some w) : w ≠ 0 := by
  unfold nonzeroNew at h
  by_cases hv : v = 0
  · simp [hv] at h
  · simp [hv] at h; omega

theorem nonzeroNew_unchecked_id (v : Int) : nonzeroNewUnchecked v = v := rfl

theorem nonzeroFromMut_none_iff (o : Option Int) :
    nonzeroFromMut o = none ↔ o = none ∨ o = some 0 := by
  cases o with
  | none => simp [nonzeroFromMut]
  | some v => simp [nonzeroFromMut, nonzeroNew]

theorem nonzeroFromMut_some_ne_zero (o : Option Int) (w : Int)
    (h : nonzeroFromMut o = some w) : w ≠ 0 := by
  cases o with
  | none => simp [nonzeroFromMut] at h
  | some v =>
    simp [nonzeroFromMut] at h
    exact nonzeroNew_some_ne_zero v w h

theorem nonzeroFromStrRadix_none_iff (o : Option Int) :
    nonzeroFromStrRadix o = none ↔ o = none ∨ o = some 0 := by
  cases o with
  | none => simp [nonzeroFromStrRadix]
  | some v => simp [nonzeroFromStrRadix, nonzeroNew]

theorem nonzeroOrOne_ne_zero (r : Int) : nonzeroOrOne r ≠ 0 := by
  unfold nonzeroOrOne; split <;> omega

def satAddNonzero (a b : Int) : Int := nonzeroOrOne (a + b)
def satMulNonzero (a b : Int) : Int := nonzeroOrOne (a * b)
def satAbsNonzero (a : Int) : Int := nonzeroOrOne (if a < 0 then -a else a)
def satNegNonzero (a : Int) : Int := nonzeroOrOne (-a)
def satPowNonzero (base exponent : Int) : Int :=
  nonzeroOrOne (if exponent < 0 then 0 else base ^ exponent.toNat)

theorem satAddNonzero_ne_zero (a b : Int) : satAddNonzero a b ≠ 0 :=
  nonzeroOrOne_ne_zero (a + b)
theorem satMulNonzero_ne_zero (a b : Int) : satMulNonzero a b ≠ 0 :=
  nonzeroOrOne_ne_zero (a * b)
theorem satAbsNonzero_ne_zero (a : Int) : satAbsNonzero a ≠ 0 :=
  nonzeroOrOne_ne_zero _
theorem satNegNonzero_ne_zero (a : Int) : satNegNonzero a ≠ 0 :=
  nonzeroOrOne_ne_zero _
theorem satPowNonzero_ne_zero (base exponent : Int) : satPowNonzero base exponent ≠ 0 :=
  nonzeroOrOne_ne_zero _

def nonzeroCheck : Option Int → Option Int
  | none => none
  | some v => if v = 0 then none else some v

theorem nonzeroCheck_some_iff (o : Option Int) (v : Int) :
    nonzeroCheck o = some v ↔ o = some v ∧ v ≠ 0 := by
  unfold nonzeroCheck
  cases o with
  | none => simp
  | some x =>
    by_cases hx : x = 0
    · subst x
      constructor
      · intro h
        unfold nonzeroCheck at h
        simp at h
      · rintro ⟨h1, h2⟩
        have hv : v = 0 := by simpa using h1.symm
        exact absurd hv h2
    · simp only [if_neg hx, Option.some.injEq]
      constructor
      · intro h
        exact ⟨h, by intro hv; apply hx; rw [h, hv]⟩
      · intro h; exact h.1

theorem nonzeroCheck_none_iff (o : Option Int) :
    nonzeroCheck o = none ↔ o = none ∨ o = some 0 := by
  cases o with
  | none => simp [nonzeroCheck]
  | some x =>
    by_cases hx : x = 0 <;> simp [nonzeroCheck, hx]

def checkedAddI (a b : Int) : Option Int := some (a + b)
def checkedMulI (a b : Int) : Option Int := some (a * b)
def checkedNegI (a : Int) : Option Int := some (-a)
def checkedAbsI (a : Int) : Option Int := some (if a < 0 then -a else a)
def checkedPowI (b e : Int) : Option Int :=
  if e < 0 then none else some (b ^ e.toNat)

def nonzeroCheckedAdd (a b : Int) : Option Int := nonzeroCheck (checkedAddI a b)
def nonzeroCheckedMul (a b : Int) : Option Int := nonzeroCheck (checkedMulI a b)
def nonzeroCheckedNeg (a : Int) : Option Int := nonzeroCheck (checkedNegI a)
def nonzeroCheckedAbs (a : Int) : Option Int := nonzeroCheck (checkedAbsI a)
def nonzeroCheckedPow (b e : Int) : Option Int := nonzeroCheck (checkedPowI b e)

theorem nonzeroCheckedAdd_none_iff (a b : Int) :
    nonzeroCheckedAdd a b = none ↔ a + b = 0 := by
  unfold nonzeroCheckedAdd checkedAddI
  rw [nonzeroCheck_none_iff]
  constructor
  · intro h
    rcases h with h | h
    · simp at h
    · simpa using h
  · intro h
    exact Or.inr (by rw [h])

theorem nonzeroCheckedAdd_spec (a b v : Int) :
    nonzeroCheckedAdd a b = some v ↔ a + b = v ∧ v ≠ 0 := by
  unfold nonzeroCheckedAdd checkedAddI
  rw [nonzeroCheck_some_iff]
  simp

theorem nonzeroCheckedMul_none_iff (a b : Int) :
    nonzeroCheckedMul a b = none ↔ a = 0 ∨ b = 0 := by
  unfold nonzeroCheckedMul checkedMulI
  rw [nonzeroCheck_none_iff]
  simp [Int.mul_eq_zero]

theorem nonzeroCheckedMul_spec (a b v : Int) :
    nonzeroCheckedMul a b = some v ↔ a * b = v ∧ v ≠ 0 := by
  unfold nonzeroCheckedMul checkedMulI
  rw [nonzeroCheck_some_iff]
  simp

theorem nonzeroCheckedNeg_none_iff (a : Int) :
    nonzeroCheckedNeg a = none ↔ a = 0 := by
  unfold nonzeroCheckedNeg checkedNegI
  rw [nonzeroCheck_none_iff]
  simp

theorem nonzeroCheckedNeg_spec (a v : Int) :
    nonzeroCheckedNeg a = some v ↔ -a = v ∧ v ≠ 0 := by
  unfold nonzeroCheckedNeg checkedNegI
  rw [nonzeroCheck_some_iff]
  simp

theorem nonzeroCheckedAbs_none_iff (a : Int) :
    nonzeroCheckedAbs a = none ↔ a = 0 := by
  unfold nonzeroCheckedAbs checkedAbsI
  rw [nonzeroCheck_none_iff]
  by_cases h : a < 0 <;> simp [h] <;> omega

theorem nonzeroCheckedAbs_spec (a v : Int) :
    nonzeroCheckedAbs a = some v ↔ (if a < 0 then -a else a) = v ∧ v ≠ 0 := by
  unfold nonzeroCheckedAbs checkedAbsI
  rw [nonzeroCheck_some_iff]
  simp

theorem nonzeroCheckedPow_neg_exp (b e : Int) (h : e < 0) :
    nonzeroCheckedPow b e = none := by
  simp [nonzeroCheckedPow, checkedPowI, nonzeroCheck, h]

theorem nonzeroCheckedPow_none_iff (b e : Int) :
    nonzeroCheckedPow b e = none ↔
      e < 0 ∨ (b = 0 ∧ e > 0) := by
  unfold nonzeroCheckedPow checkedPowI
  by_cases he : e < 0
  · simp [nonzeroCheck, he]
  · rw [if_neg he]
    rw [nonzeroCheck_none_iff]
    constructor
    · intro h
      rcases h with h | h
      · simp at h
      · right
        have hp : b ^ e.toNat = 0 := by simpa using h
        have hb : b = 0 := by
          by_cases hb0 : b = 0
          · exact hb0
          · exfalso
            exact absurd hp (Int.pow_ne_zero hb0)
        have he0 : e ≠ 0 := by
          intro hzero
          rw [hzero] at hp
          simp at hp
        omega
    · intro h
      rcases h with h | ⟨hb, hpos⟩
      · omega
      · right
        have hpow : b ^ e.toNat = 0 := by
          rw [hb]
          cases hnat : e.toNat with
          | zero => omega
          | succ k => simp [Int.pow_succ]
        simpa using hpow

end Numbers

/-! ## `goslices.x` — slice search/compare/compact/repeat helpers -/

namespace GoSlices

def minInteger (a b : Int) : Int := if a < b then a else b

theorem minInteger_le_left (a b : Int) : minInteger a b ≤ a := by
  unfold minInteger; split <;> omega

theorem minInteger_le_right (a b : Int) : minInteger a b ≤ b := by
  unfold minInteger; split <;> omega

theorem minInteger_comm (a b : Int) : minInteger a b = minInteger b a := by
  unfold minInteger; split <;> split <;> omega

theorem minInteger_idempotent (a : Int) : minInteger a a = a := by
  simp [minInteger]

def contains : List Nat → Nat → Bool
  | [], _ => false
  | x :: xs, t => if x = t then true else contains xs t

theorem contains_eq_true_iff (l : List Nat) (t : Nat) :
    contains l t = true ↔ t ∈ l := by
  induction l with
  | nil => simp [contains]
  | cons x xs ih =>
    by_cases h : x = t
    · subst x; simp [contains]
    · have htx : t ≠ x := fun hh => h hh.symm
      simp [contains, h, htx, ih]

def indexOfAux (t : Nat) : Nat → List Nat → Option Nat
  | _, [] => none
  | i, x :: xs => if x = t then some i else indexOfAux t (i + 1) xs

def indexOf (l : List Nat) (t : Nat) : Option Nat := indexOfAux t 0 l

theorem indexOfAux_isSome_iff (t : Nat) (i : Nat) (l : List Nat) :
    (indexOfAux t i l).isSome = true ↔ t ∈ l := by
  induction l generalizing i with
  | nil => simp [indexOfAux]
  | cons x xs ih =>
    by_cases h : x = t
    · subst x; simp [indexOfAux]
    · have htx : t ≠ x := fun hh => h hh.symm
      simp [indexOfAux, h, htx, ih]

theorem indexOf_isSome_iff (l : List Nat) (t : Nat) :
    (indexOf l t).isSome = true ↔ t ∈ l :=
  indexOfAux_isSome_iff t 0 l

theorem indexOfAux_lt (t : Nat) (i : Nat) (l : List Nat) (j : Nat)
    (h : indexOfAux t i l = some j) : i ≤ j ∧ j < i + l.length := by
  induction l generalizing i j with
  | nil => simp [indexOfAux] at h
  | cons x xs ih =>
    by_cases hx : x = t
    · subst x
      have hij : i = j := by simpa [indexOfAux] using h
      have hlen : (t :: xs).length = xs.length + 1 := rfl
      constructor <;> omega
    · have h' : indexOfAux t (i + 1) xs = some j := by
        simpa [indexOfAux, hx] using h
      have hlt := ih (i + 1) j h'
      have hlen : (x :: xs).length = xs.length + 1 := rfl
      constructor <;> omega

theorem indexOf_some_bound (l : List Nat) (t j : Nat)
    (h : indexOf l t = some j) : j < l.length := by
  have := indexOfAux_lt t 0 l j h
  simpa using this.2

theorem indexOf_none_iff (l : List Nat) (t : Nat) :
    indexOf l t = none ↔ t ∉ l := by
  constructor
  · intro h hmem
    have hs := (indexOf_isSome_iff l t).mpr hmem
    rw [h] at hs
    simp at hs
  · intro h
    cases hh : indexOf l t with
    | none => rfl
    | some j =>
      exfalso
      apply h
      exact (indexOf_isSome_iff l t).mp (by simp [hh])

def equalList : List Nat → List Nat → Bool
  | [], [] => true
  | [], _ :: _ => false
  | _ :: _, [] => false
  | x :: xs, y :: ys => if x = y then equalList xs ys else false

theorem equalList_eq_true_iff (a b : List Nat) :
    equalList a b = true ↔ a = b := by
  induction a generalizing b with
  | nil => cases b <;> simp [equalList]
  | cons x xs ih =>
    cases b with
    | nil => simp [equalList]
    | cons y ys =>
      by_cases h : x = y
      · subst y; simp [equalList, ih]
      · have hne : x ≠ y := h
        simp [equalList, hne]

theorem equalList_self (a : List Nat) : equalList a a = true :=
  (equalList_eq_true_iff a a).mpr rfl

def AdjacentSorted : List Nat → Prop
  | [] => True
  | [_] => True
  | a :: b :: rest => a ≤ b ∧ AdjacentSorted (b :: rest)

def isSorted : List Nat → Bool
  | [] => true
  | [_] => true
  | a :: b :: rest => decide (a ≤ b) && isSorted (b :: rest)

theorem isSorted_eq_true_iff (l : List Nat) :
    isSorted l = true ↔ AdjacentSorted l := by
  induction l with
  | nil => simp [isSorted, AdjacentSorted]
  | cons a l ih =>
    cases l with
    | nil => simp [isSorted, AdjacentSorted]
    | cons b rest =>
      simp [isSorted, AdjacentSorted, ih]

theorem isSorted_nil : isSorted [] = true := rfl
theorem isSorted_single (a : Nat) : isSorted [a] = true := rfl

def compareList : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
      if a < b then -1 else if a > b then 1 else compareList as bs

theorem compareList_self (l : List Nat) : compareList l l = 0 := by
  induction l with
  | nil => rfl
  | cons a as ih =>
    simp only [compareList]
    have h1 : ¬ a < a := by omega
    have h2 : ¬ a > a := by omega
    simp [h1, h2, ih]

theorem compareList_antisym (a b : List Nat) :
    compareList a b = -compareList b a := by
  induction a generalizing b with
  | nil => cases b <;> simp [compareList]
  | cons x xs ih =>
    cases b with
    | nil => simp [compareList]
    | cons y ys =>
      simp only [compareList]
      by_cases hxy : x < y
      · have hyx : ¬ y < x := by omega
        have hygt : y > x := by omega
        simp [hxy, hyx, hygt]
      · by_cases hyx : y < x
        · have hxgt : x > y := by omega
          simp [hxy, hyx, hxgt]
        · have heq : x = y := by omega
          subst x
          simp [hxy, hyx, ih]

theorem compareList_eq_zero_iff (a b : List Nat) :
    compareList a b = 0 ↔ a = b := by
  induction a generalizing b with
  | nil => cases b <;> simp [compareList]
  | cons x xs ih =>
    cases b with
    | nil => simp [compareList]
    | cons y ys =>
      simp only [compareList]
      by_cases hlt : x < y
      · have hne : x ≠ y := by omega
        simp [hlt, hne]
      · by_cases hgt : x > y
        · have hne : x ≠ y := by omega
          simp [hlt, hgt, hne]
        · have heq : x = y := by omega
          subst y
          have h1 : ¬ x < x := by omega
          have h2 : ¬ x > x := by omega
          simp [h1, h2, ih]

def reverseList (l : List Nat) : List Nat := l.reverse

theorem reverseList_length (l : List Nat) : (reverseList l).length = l.length := by
  simp [reverseList]

theorem reverseList_mem_iff (l : List Nat) (x : Nat) :
    x ∈ reverseList l ↔ x ∈ l := by
  simp [reverseList]

theorem reverseList_involutive (l : List Nat) :
    reverseList (reverseList l) = l := by
  simp [reverseList]

def concatList (parts : List (List Nat)) : List Nat := parts.flatten

theorem concatList_mem_iff (parts : List (List Nat)) (x : Nat) :
    x ∈ concatList parts ↔ ∃ p ∈ parts, x ∈ p := by
  unfold concatList
  induction parts with
  | nil => simp [List.flatten]
  | cons p ps ih =>
    simp [List.flatten, List.mem_append, ih]

theorem concatList_length (parts : List (List Nat)) :
    (concatList parts).length = (parts.map List.length).sum := by
  unfold concatList
  induction parts with
  | nil => simp [List.flatten]
  | cons p ps ih =>
    simp [List.flatten, List.length_append, ih, Nat.add_comm]

def deleteRange (l : List Nat) (start stop : Nat) : List Nat :=
  l.take start ++ l.drop stop

theorem deleteRange_length {l : List Nat} {start stop : Nat}
    (hse : start ≤ stop) (he : stop ≤ l.length) :
    (deleteRange l start stop).length = l.length - (stop - start) := by
  unfold deleteRange
  rw [List.length_append, List.length_take, List.length_drop]
  have hs : start ≤ l.length := by omega
  rw [Nat.min_eq_left hs]
  omega

theorem deleteRange_noop (l : List Nat) (i : Nat) :
    deleteRange l i i = l := by
  unfold deleteRange
  exact List.take_append_drop i l

theorem deleteRange_full (l : List Nat) :
    deleteRange l 0 l.length = [] := by
  unfold deleteRange
  simp

theorem deleteRange_mem_iff (l : List Nat) (start stop x : Nat) :
    x ∈ deleteRange l start stop ↔ x ∈ l.take start ∨ x ∈ l.drop stop := by
  unfold deleteRange
  exact List.mem_append

def repeatList (items : List Nat) (count : Nat) : List Nat :=
  (List.replicate count items).flatten

theorem repeatList_zero (items : List Nat) : repeatList items 0 = [] := rfl

theorem repeatList_length (items : List Nat) (count : Nat) :
    (repeatList items count).length = count * items.length := by
  induction count with
  | zero => simp [repeatList, List.flatten]
  | succ n ih =>
    simp only [repeatList, List.replicate_succ, List.flatten_cons, List.length_append]
    have hprev : (List.replicate n items).flatten.length = n * items.length := ih
    rw [hprev, Nat.succ_mul, Nat.add_comm]

theorem repeatList_mem_iff (items : List Nat) (count : Nat) (x : Nat) :
    x ∈ repeatList items count ↔ count ≠ 0 ∧ x ∈ items := by
  induction count with
  | zero => simp [repeatList, List.flatten]
  | succ n ih =>
    have hrep : repeatList items (n + 1) = items ++ repeatList items n := by
      rw [repeatList, repeatList, List.replicate_succ]
      rfl
    rw [hrep, List.mem_append, ih]
    constructor
    · rintro (hx | ⟨hn, hx⟩)
      · exact ⟨by omega, hx⟩
      · exact ⟨by omega, hx⟩
    · rintro ⟨hcnt, hx⟩
      by_cases hn : n = 0
      · exact Or.inl hx
      · exact Or.inr ⟨hn, hx⟩

def compactAux : Option Nat → List Nat → List Nat
  | _, [] => []
  | none, x :: xs => x :: compactAux (some x) xs
  | some p, x :: xs =>
      if x = p then compactAux (some p) xs
      else x :: compactAux (some x) xs

def compact (l : List Nat) : List Nat := compactAux none l

theorem compactAux_length_le (prev : Option Nat) (l : List Nat) :
    (compactAux prev l).length ≤ l.length := by
  induction l generalizing prev with
  | nil => simp [compactAux]
  | cons x xs ih =>
    cases prev with
    | none =>
      simp only [compactAux, List.length_cons]
      have := ih (some x); omega
    | some p =>
      by_cases h : x = p
      · simp only [compactAux, if_pos h, List.length_cons]
        have := ih (some p); omega
      · simp only [compactAux, if_neg h, List.length_cons]
        have := ih (some x); omega

theorem compact_length_le (l : List Nat) : (compact l).length ≤ l.length :=
  compactAux_length_le none l

theorem compactAux_mem_subset (prev : Option Nat) (l : List Nat) (y : Nat)
    (h : y ∈ compactAux prev l) : y ∈ l := by
  induction l generalizing prev with
  | nil => simp [compactAux] at h
  | cons x xs ih =>
    cases prev with
    | none =>
      simp only [compactAux, List.mem_cons] at h
      rcases h with hyx | htail
      · rw [hyx]; simp
      · exact List.mem_cons_of_mem x (ih (some x) htail)
    | some p =>
      by_cases hxp : x = p
      · simp only [compactAux, if_pos hxp] at h
        exact List.mem_cons_of_mem x (ih (some p) h)
      · simp only [compactAux, if_neg hxp, List.mem_cons] at h
        rcases h with hyx | htail
        · rw [hyx]; simp
        · exact List.mem_cons_of_mem x (ih (some x) htail)

theorem compact_mem_subset (l : List Nat) (y : Nat)
    (h : y ∈ compact l) : y ∈ l :=
  compactAux_mem_subset none l y h

theorem compact_nil : compact [] = [] := rfl
theorem compact_singleton (x : Nat) : compact [x] = [x] := rfl

theorem compact_cons_cons_head (x y : Nat) (rest : List Nat) :
    compact (x :: y :: rest) = x :: compactAux (some x) (y :: rest) := rfl

def midOf (low high : Nat) : Nat := low + (high - low) / 2

theorem midOf_ge (low high : Nat) (h : low < high) : low ≤ midOf low high := by
  unfold midOf; omega

theorem midOf_lt (low high : Nat) (h : low < high) : midOf low high < high := by
  unfold midOf
  have hpos : 0 < high - low := by omega
  have hdiv : (high - low) / 2 < high - low := by
    exact Nat.div_lt_self hpos (by decide)
  omega

theorem midOf_adjacent (low : Nat) : midOf low (low + 1) = low := by
  unfold midOf; simp

-- Deepening additions: mutation-free models for Func variants, min/max,
-- insert/replace, grow/clip validation and compaction by callback.

def containsFunc (p : Nat → Bool) : List Nat → Bool
  | [] => false
  | x :: xs => if p x then true else containsFunc p xs

theorem containsFunc_eq_true_iff (p : Nat → Bool) (l : List Nat) :
    containsFunc p l = true ↔ ∃ x ∈ l, p x = true := by
  induction l with
  | nil => simp [containsFunc]
  | cons x xs ih =>
      by_cases hx : p x = true
      · simp [containsFunc, hx]
      · have hf : p x = false := by
          cases hp : p x <;> simp_all
        simp [containsFunc, hf, ih]

def indexOfFuncAux (p : Nat → Bool) : Nat → List Nat → Option Nat
  | _, [] => none
  | i, x :: xs => if p x then some i else indexOfFuncAux p (i + 1) xs

def indexOfFunc (p : Nat → Bool) (l : List Nat) : Option Nat :=
  indexOfFuncAux p 0 l

theorem indexOfFuncAux_isSome_iff (p : Nat → Bool) (i : Nat) (l : List Nat) :
    (indexOfFuncAux p i l).isSome = true ↔ ∃ x ∈ l, p x = true := by
  induction l generalizing i with
  | nil => simp [indexOfFuncAux]
  | cons x xs ih =>
      by_cases hx : p x = true
      · simp [indexOfFuncAux, hx]
      · have hf : p x = false := by
          cases hp : p x <;> simp_all
        simp [indexOfFuncAux, hf, ih]

theorem indexOfFunc_isSome_iff (p : Nat → Bool) (l : List Nat) :
    (indexOfFunc p l).isSome = true ↔ ∃ x ∈ l, p x = true :=
  indexOfFuncAux_isSome_iff p 0 l

theorem indexOfFuncAux_lt (p : Nat → Bool) (i : Nat) (l : List Nat)
    (j : Nat) (h : indexOfFuncAux p i l = some j) :
    i ≤ j ∧ j < i + l.length := by
  induction l generalizing i j with
  | nil => simp [indexOfFuncAux] at h
  | cons x xs ih =>
      by_cases hx : p x = true
      · simp [indexOfFuncAux, hx] at h
        have hij : i = j := h
        simp only [List.length_cons]
        omega
      · have hf : p x = false := by
          cases hp : p x <;> simp_all
        simp [indexOfFuncAux, hf] at h
        have hlt := ih (i + 1) j h
        simp only [List.length_cons]
        omega

theorem indexOfFunc_some_bound (p : Nat → Bool) (l : List Nat) (j : Nat)
    (h : indexOfFunc p l = some j) : j < l.length := by
  have := (indexOfFuncAux_lt p 0 l j h).2
  simpa using this

def SortedCmp (cmp : Nat → Nat → Int) : List Nat → Prop
  | [] => True
  | [_] => True
  | a :: b :: rest => cmp b a ≥ 0 ∧ SortedCmp cmp (b :: rest)

def isSortedCmp (cmp : Nat → Nat → Int) (l : List Nat) : Bool :=
  match l with
  | [] => true
  | [_] => true
  | a :: b :: rest => decide (cmp b a ≥ 0) && isSortedCmp cmp (b :: rest)

theorem isSortedCmp_eq_true_iff (cmp : Nat → Nat → Int) (l : List Nat) :
    isSortedCmp cmp l = true ↔ SortedCmp cmp l := by
  induction l with
  | nil => simp [isSortedCmp, SortedCmp]
  | cons a l ih =>
      cases l with
      | nil => simp [isSortedCmp, SortedCmp]
      | cons b rest =>
          simp [isSortedCmp, SortedCmp, ih]

def maxAcc (acc : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs => maxAcc (if acc < x then x else acc) xs

def minAcc (acc : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs => minAcc (if x < acc then x else acc) xs

def maxList? : List Nat → Option Nat
  | [] => none
  | x :: xs => some (maxAcc x xs)

def minList? : List Nat → Option Nat
  | [] => none
  | x :: xs => some (minAcc x xs)

theorem maxAcc_ge_acc (acc : Nat) (l : List Nat) : acc ≤ maxAcc acc l := by
  induction l generalizing acc with
  | nil => simp [maxAcc]
  | cons x xs ih =>
      simp only [maxAcc]
      by_cases h : acc < x
      · simp only [h, if_true]
        exact Nat.le_trans (Nat.le_of_lt h) (ih x)
      · simp only [h, if_false]
        exact ih acc

theorem maxAcc_ge_all (acc : Nat) (l : List Nat) (x : Nat)
    (hx : x ∈ l) : x ≤ maxAcc acc l := by
  induction l generalizing acc with
  | nil => simp at hx
  | cons a xs ih =>
      simp only [maxAcc]
      rcases List.mem_cons.mp hx with hxa | hmem
      · rw [hxa]
        by_cases h : acc < a
        · simp only [h, if_true]
          exact maxAcc_ge_acc a xs
        · simp only [h, if_false]
          have ha : a ≤ acc := by omega
          exact Nat.le_trans ha (maxAcc_ge_acc acc xs)
      · by_cases h : acc < a
        · simp only [h, if_true]
          exact ih a hmem
        · simp only [h, if_false]
          exact ih acc hmem

theorem maxAcc_eq_or_mem (acc : Nat) (l : List Nat) :
    maxAcc acc l = acc ∨ maxAcc acc l ∈ l := by
  induction l generalizing acc with
  | nil => simp [maxAcc]
  | cons a xs ih =>
      simp only [maxAcc]
      by_cases h : acc < a
      · simp only [h, if_true]
        rcases ih a with heq | hmem
        · exact Or.inr (by simp [heq])
        · exact Or.inr (List.mem_cons_of_mem a hmem)
      · simp only [h, if_false]
        rcases ih acc with heq | hmem
        · exact Or.inl heq
        · exact Or.inr (List.mem_cons_of_mem a hmem)

theorem minAcc_le_acc (acc : Nat) (l : List Nat) : minAcc acc l ≤ acc := by
  induction l generalizing acc with
  | nil => simp [minAcc]
  | cons x xs ih =>
      simp only [minAcc]
      by_cases h : x < acc
      · simp only [h, if_true]
        exact Nat.le_trans (ih x) (Nat.le_of_lt h)
      · simp only [h, if_false]
        exact ih acc

theorem minAcc_le_all (acc : Nat) (l : List Nat) (x : Nat)
    (hx : x ∈ l) : minAcc acc l ≤ x := by
  induction l generalizing acc with
  | nil => simp at hx
  | cons a xs ih =>
      simp only [minAcc]
      rcases List.mem_cons.mp hx with hxa | hmem
      · rw [hxa]
        by_cases h : a < acc
        · simp only [h, if_true]
          exact minAcc_le_acc a xs
        · simp only [h, if_false]
          exact Nat.le_trans (minAcc_le_acc acc xs) (by omega)
      · by_cases h : a < acc
        · simp only [h, if_true]
          exact ih a hmem
        · simp only [h, if_false]
          exact ih acc hmem

theorem minAcc_eq_or_mem (acc : Nat) (l : List Nat) :
    minAcc acc l = acc ∨ minAcc acc l ∈ l := by
  induction l generalizing acc with
  | nil => simp [minAcc]
  | cons a xs ih =>
      simp only [minAcc]
      by_cases h : a < acc
      · simp only [h, if_true]
        rcases ih a with heq | hmem
        · exact Or.inr (by simp [heq])
        · exact Or.inr (List.mem_cons_of_mem a hmem)
      · simp only [h, if_false]
        rcases ih acc with heq | hmem
        · exact Or.inl heq
        · exact Or.inr (List.mem_cons_of_mem a hmem)

theorem maxList?_none_iff (l : List Nat) :
    maxList? l = none ↔ l = [] := by
  cases l <;> simp [maxList?]

theorem minList?_none_iff (l : List Nat) :
    minList? l = none ↔ l = [] := by
  cases l <;> simp [minList?]

theorem maxList?_some_mem (l : List Nat) (m : Nat)
    (h : maxList? l = some m) : m ∈ l := by
  cases l with
  | nil => simp [maxList?] at h
  | cons x xs =>
      simp [maxList?] at h
      subst h
      rcases maxAcc_eq_or_mem x xs with heq | hmem
      · rw [heq]; simp
      · exact List.mem_cons_of_mem x hmem

theorem maxList?_ge_all (l : List Nat) (m x : Nat)
    (hm : maxList? l = some m) (hx : x ∈ l) : x ≤ m := by
  cases l with
  | nil => simp at hx
  | cons a xs =>
      simp [maxList?] at hm
      subst hm
      rcases List.mem_cons.mp hx with hxa | hmem
      · rw [hxa]
        exact maxAcc_ge_acc a xs
      · exact maxAcc_ge_all a xs x hmem

theorem minList?_some_mem (l : List Nat) (m : Nat)
    (h : minList? l = some m) : m ∈ l := by
  cases l with
  | nil => simp [minList?] at h
  | cons x xs =>
      simp [minList?] at h
      subst h
      rcases minAcc_eq_or_mem x xs with heq | hmem
      · rw [heq]; simp
      · exact List.mem_cons_of_mem x hmem

theorem minList?_le_all (l : List Nat) (m x : Nat)
    (hm : minList? l = some m) (hx : x ∈ l) : m ≤ x := by
  cases l with
  | nil => simp at hx
  | cons a xs =>
      simp [minList?] at hm
      subst hm
      rcases List.mem_cons.mp hx with hxa | hmem
      · rw [hxa]
        exact minAcc_le_acc a xs
      · exact minAcc_le_all a xs x hmem

def insertAt (l vals : List Nat) (idx : Nat) : List Nat :=
  l.take idx ++ vals ++ l.drop idx

theorem insertAt_length (l vals : List Nat) (idx : Nat) :
    (insertAt l vals idx).length = l.length + vals.length := by
  unfold insertAt
  rw [List.length_append, List.length_append]
  have h := congrArg List.length (List.take_append_drop idx l)
  simp only [List.length_append] at h
  omega

theorem insertAt_mem_iff (l vals : List Nat) (idx x : Nat) :
    x ∈ insertAt l vals idx ↔ x ∈ l ∨ x ∈ vals := by
  unfold insertAt
  constructor
  · intro h
    unfold insertAt at h
    rcases List.mem_append.mp h with h1 | hd
    · rcases List.mem_append.mp h1 with ht | hvals
      · exact Or.inl (List.mem_of_mem_take ht)
      · exact Or.inr hvals
    · exact Or.inl (List.mem_of_mem_drop hd)
  · intro h
    rcases h with hl | hvals
    · have hmem : x ∈ l.take idx ++ l.drop idx := by
        rw [List.take_append_drop]; exact hl
      rcases List.mem_append.mp hmem with ht | hd
      · show x ∈ l.take idx ++ vals ++ l.drop idx
        exact List.mem_append_left _ (List.mem_append_left _ ht)
      · show x ∈ l.take idx ++ vals ++ l.drop idx
        exact List.mem_append_right _ hd
    · show x ∈ l.take idx ++ vals ++ l.drop idx
      exact List.mem_append_left _ (List.mem_append_right _ hvals)

theorem insertAt_zero (l vals : List Nat) :
    insertAt l vals 0 = vals ++ l := by
  simp [insertAt]

theorem insertAt_end (vals : List Nat) (l : List Nat) :
    insertAt l vals l.length = l ++ vals := by
  simp [insertAt]

def replaceRange (l repl : List Nat) (start stop : Nat) : List Nat :=
  l.take start ++ repl ++ l.drop stop

theorem replaceRange_mem_subset (l repl : List Nat) (start stop x : Nat)
    (h : x ∈ replaceRange l repl start stop) : x ∈ l ∨ x ∈ repl := by
  unfold replaceRange at h
  rcases List.mem_append.mp h with h1 | hd
  · rcases List.mem_append.mp h1 with ht | hr
    · exact Or.inl (List.mem_of_mem_take ht)
    · exact Or.inr hr
  · exact Or.inl (List.mem_of_mem_drop hd)

theorem replaceRange_length {l repl : List Nat} {start stop : Nat}
    (hse : start ≤ stop) (he : stop ≤ l.length) :
    (replaceRange l repl start stop).length =
      l.length - (stop - start) + repl.length := by
  unfold replaceRange
  rw [List.length_append, List.length_append]
  rw [List.length_take, List.length_drop]
  rw [Nat.min_eq_left (by omega)]
  omega

def deleteFunc (p : Nat → Bool) (l : List Nat) : List Nat :=
  l.filter (fun x => !p x)

theorem deleteFunc_length_le (p : Nat → Bool) (l : List Nat) :
    (deleteFunc p l).length ≤ l.length := by
  unfold deleteFunc
  exact List.length_filter_le _ l

theorem deleteFunc_mem_iff (p : Nat → Bool) (l : List Nat) (x : Nat) :
    x ∈ deleteFunc p l ↔ x ∈ l ∧ p x = false := by
  unfold deleteFunc
  rw [List.mem_filter]
  constructor
  · rintro ⟨hx, hp⟩
    exact ⟨hx, by simpa using hp⟩
  · rintro ⟨hx, hp⟩
    exact ⟨hx, by simp [hp]⟩

def compactFuncAux (eq : Nat → Nat → Bool) : Option Nat → List Nat → List Nat
  | _, [] => []
  | none, x :: xs => x :: compactFuncAux eq (some x) xs
  | some p, x :: xs =>
      if eq p x then compactFuncAux eq (some p) xs
      else x :: compactFuncAux eq (some x) xs

def compactFunc (eq : Nat → Nat → Bool) (l : List Nat) : List Nat :=
  compactFuncAux eq none l

theorem compactFuncAux_length_le (eq : Nat → Nat → Bool) (prev : Option Nat)
    (l : List Nat) : (compactFuncAux eq prev l).length ≤ l.length := by
  induction l generalizing prev with
  | nil => simp [compactFuncAux]
  | cons x xs ih =>
      cases prev with
      | none =>
          simp only [compactFuncAux, List.length_cons]
          have := ih (some x); omega
      | some p =>
          by_cases h : eq p x = true
          · simp only [compactFuncAux, h, if_true, List.length_cons]
            have := ih (some p); omega
          · have hf : eq p x = false := by
              cases hq : eq p x <;> simp_all
            simp only [compactFuncAux, hf, Bool.false_eq_true, if_false,
              List.length_cons]
            have := ih (some x); omega

theorem compactFunc_length_le (eq : Nat → Nat → Bool) (l : List Nat) :
    (compactFunc eq l).length ≤ l.length :=
  compactFuncAux_length_le eq none l

theorem compactFuncAux_mem_subset (eq : Nat → Nat → Bool) (prev : Option Nat)
    (l : List Nat) (y : Nat) (h : y ∈ compactFuncAux eq prev l) : y ∈ l := by
  induction l generalizing prev with
  | nil => simp [compactFuncAux] at h
  | cons x xs ih =>
      cases prev with
      | none =>
          simp only [compactFuncAux, List.mem_cons] at h
          rcases h with rfl | htail
          · simp
          · exact List.mem_cons_of_mem x (ih (some x) htail)
      | some p =>
          by_cases hpx : eq p x = true
          · simp only [compactFuncAux, hpx, if_true] at h
            exact List.mem_cons_of_mem x (ih (some p) h)
          · have hpf : eq p x = false := by
              cases hq : eq p x <;> simp_all
            simp only [compactFuncAux, hpf, Bool.false_eq_true, if_false,
              List.mem_cons] at h
            rcases h with rfl | htail
            · simp
            · exact List.mem_cons_of_mem x (ih (some x) htail)

theorem compactFunc_mem_subset (eq : Nat → Nat → Bool) (l : List Nat)
    (y : Nat) (h : y ∈ compactFunc eq l) : y ∈ l :=
  compactFuncAux_mem_subset eq none l y h

def growModel (l : List Nat) (count : Int) : Option (List Nat) :=
  if count < 0 then none else some l

theorem growModel_none_iff (l : List Nat) (count : Int) :
    growModel l count = none ↔ count < 0 := by
  unfold growModel
  split <;> simp_all

theorem growModel_some_iff (l : List Nat) (count : Int) (out : List Nat) :
    growModel l count = some out ↔ 0 ≤ count ∧ out = l := by
  unfold growModel
  by_cases h : count < 0
  · have hge : ¬ 0 ≤ count := by omega
    simp [h, hge]
  · have hge : 0 ≤ count := by omega
    have hnot : ¬ count < 0 := h
    simp [hnot, hge, eq_comm]

def clipModel (l : List Nat) : List Nat := l

theorem clipModel_eq (l : List Nat) : clipModel l = l := rfl

end GoSlices

/-! ## `gosort.x` — insertion sort / sortedness / reverse comparator -/

namespace GoSort

def lessNat (a b : Nat) : Bool := decide (a < b)

def SortedBy (less : Nat → Nat → Bool) : List Nat → Prop
  | [] => True
  | [_] => True
  | a :: b :: rest => less b a = false ∧ SortedBy less (b :: rest)

def isSortedBy (less : Nat → Nat → Bool) : List Nat → Bool
  | [] => true
  | [_] => true
  | a :: b :: rest => (!less b a) && isSortedBy less (b :: rest)

theorem isSortedBy_eq_true_iff (less : Nat → Nat → Bool) (l : List Nat) :
    isSortedBy less l = true ↔ SortedBy less l := by
  induction l with
  | nil => simp [isSortedBy, SortedBy]
  | cons a l ih =>
    cases l with
    | nil => simp [isSortedBy, SortedBy]
    | cons b rest =>
      simp [isSortedBy, SortedBy, ih]

def isDescendingBy (less : Nat → Nat → Bool) : List Nat → Bool
  | [] => true
  | [_] => true
  | a :: b :: rest => (!less a b) && isDescendingBy less (b :: rest)

theorem isSortedBy_reverse_less (less : Nat → Nat → Bool) (l : List Nat) :
    isSortedBy (fun a b => less b a) l = isDescendingBy less l := by
  induction l with
  | nil => rfl
  | cons a l ih =>
    cases l with
    | nil => rfl
    | cons b rest => simp [isSortedBy, isDescendingBy, ih]

def insertBy (less : Nat → Nat → Bool) (x : Nat) : List Nat → List Nat
  | [] => [x]
  | y :: ys => if less x y then x :: y :: ys else y :: insertBy less x ys

def sortLoop (less : Nat → Nat → Bool) (acc : List Nat) : List Nat → List Nat
  | [] => acc
  | x :: xs => sortLoop less (insertBy less x acc) xs

def sortBy (less : Nat → Nat → Bool) (l : List Nat) : List Nat :=
  sortLoop less [] l

theorem insertBy_length (less : Nat → Nat → Bool) (x : Nat) (l : List Nat) :
    (insertBy less x l).length = l.length + 1 := by
  induction l with
  | nil => rfl
  | cons y ys ih =>
    by_cases h : less x y = true
    · simp [insertBy, h]
    · have hf : less x y = false := by
        cases hl : less x y <;> simp_all
      simp only [insertBy, hf, Bool.false_eq_true, if_false, List.length_cons, ih]

theorem insertBy_mem_iff (less : Nat → Nat → Bool) (x : Nat) (l : List Nat)
    (y : Nat) :
    y ∈ insertBy less x l ↔ y = x ∨ y ∈ l := by
  induction l with
  | nil => simp [insertBy]
  | cons z zs ih =>
    by_cases h : less x z = true
    · simp [insertBy, h]
    · have hf : less x z = false := by
        cases hl : less x z <;> simp_all
      simp only [insertBy, hf, Bool.false_eq_true, if_false, List.mem_cons, ih]
      constructor
      · intro hy
        rcases hy with hz | hx | hxs
        · exact Or.inr (Or.inl hz)
        · exact Or.inl hx
        · exact Or.inr (Or.inr hxs)
      · intro hy
        rcases hy with hx | hz | hxs
        · exact Or.inr (Or.inl hx)
        · exact Or.inl hz
        · exact Or.inr (Or.inr hxs)

theorem sortLoop_length (less : Nat → Nat → Bool) (acc l : List Nat) :
    (sortLoop less acc l).length = acc.length + l.length := by
  induction l generalizing acc with
  | nil => simp [sortLoop]
  | cons x xs ih =>
    simp only [sortLoop, ih (insertBy less x acc), insertBy_length, List.length_cons]
    omega

theorem sortBy_length (less : Nat → Nat → Bool) (l : List Nat) :
    (sortBy less l).length = l.length := by
  unfold sortBy
  simpa using sortLoop_length less [] l

theorem sortLoop_mem_iff (less : Nat → Nat → Bool) (acc l : List Nat)
    (y : Nat) :
    y ∈ sortLoop less acc l ↔ y ∈ acc ∨ y ∈ l := by
  induction l generalizing acc with
  | nil => simp [sortLoop]
  | cons x xs ih =>
    simp only [sortLoop, ih (insertBy less x acc), insertBy_mem_iff, List.mem_cons]
    constructor
    · intro h
      rcases h with (hx | hacc) | hxs
      · exact Or.inr (Or.inl hx)
      · exact Or.inl hacc
      · exact Or.inr (Or.inr hxs)
    · intro h
      rcases h with hacc | hx | hxs
      · exact Or.inl (Or.inr hacc)
      · exact Or.inl (Or.inl hx)
      · exact Or.inr hxs

theorem sortBy_mem_iff (less : Nat → Nat → Bool) (l : List Nat) (y : Nat) :
    y ∈ sortBy less l ↔ y ∈ l := by
  unfold sortBy
  rw [sortLoop_mem_iff]
  simp

theorem sortedBy_lessNat_cons_iff (y : Nat) (ys : List Nat) :
    SortedBy lessNat (y :: ys) ↔ SortedBy lessNat ys ∧ ∀ z ∈ ys, y ≤ z := by
  induction ys generalizing y with
  | nil => simp [SortedBy]
  | cons z zs ih =>
    have hzy : lessNat z y = false ↔ y ≤ z := by
      unfold lessNat
      simp only [decide_eq_false_iff_not]
      omega
    have hstep : SortedBy lessNat (y :: z :: zs) ↔
        y ≤ z ∧ SortedBy lessNat (z :: zs) := by
      rw [show SortedBy lessNat (y :: z :: zs) =
          (lessNat z y = false ∧ SortedBy lessNat (z :: zs)) from rfl, hzy]
    rw [hstep]
    constructor
    · rintro ⟨hyz, hs⟩
      refine ⟨hs, ?_⟩
      intro w hw
      rcases List.mem_cons.mp hw with rfl | hw
      · exact hyz
      · have hzw := ((ih z).mp hs).2 w hw
        exact Nat.le_trans hyz hzw
    · rintro ⟨hs, hall⟩
      exact ⟨hall z (by simp), hs⟩

theorem insertBy_lessNat_sorted (l : List Nat) (x : Nat)
    (hs : SortedBy lessNat l) :
    SortedBy lessNat (insertBy lessNat x l) := by
  induction l with
  | nil => simp [insertBy, SortedBy]
  | cons y ys ih =>
    have hs' := (sortedBy_lessNat_cons_iff y ys).mp hs
    by_cases hxy : x < y
    · have hres : insertBy lessNat x (y :: ys) = x :: y :: ys := by
        simp [insertBy, lessNat, hxy]
      rw [hres, sortedBy_lessNat_cons_iff]
      refine ⟨hs, ?_⟩
      intro w hw
      rcases List.mem_cons.mp hw with rfl | hw
      · omega
      · have := hs'.2 w hw; omega
    · have hxyf : lessNat x y = false := by
        unfold lessNat
        simp only [decide_eq_false_iff_not]
        omega
      have hres : insertBy lessNat x (y :: ys) =
          y :: insertBy lessNat x ys := by
        simp [insertBy, hxyf]
      rw [hres, sortedBy_lessNat_cons_iff]
      refine ⟨ih hs'.1, ?_⟩
      intro w hw
      rw [insertBy_mem_iff] at hw
      rcases hw with rfl | hw
      · omega
      · exact hs'.2 w hw

theorem sortLoop_lessNat_sorted (acc l : List Nat)
    (hacc : SortedBy lessNat acc) :
    SortedBy lessNat (sortLoop lessNat acc l) := by
  induction l generalizing acc with
  | nil => exact hacc
  | cons x xs ih =>
    exact ih (insertBy lessNat x acc) (insertBy_lessNat_sorted acc x hacc)

theorem sortBy_lessNat_sorted (l : List Nat) :
    SortedBy lessNat (sortBy lessNat l) := by
  unfold sortBy
  exact sortLoop_lessNat_sorted [] l True.intro

/-! ### Binary search models (`gosort_search` and `gosort_find`) -/

/-- Fuel-bounded model of `gosort_search` over callback `f`. -/
def searchAux (f : Nat → Bool) (fuel low high : Nat) : Nat :=
  match fuel with
  | 0 => low
  | k + 1 =>
      if low < high then
        let mid := GoSlices.midOf low high
        if f mid then searchAux f k low mid
        else searchAux f k (mid + 1) high
      else low

def gosortSearchModel (n : Nat) (f : Nat → Bool) : Nat :=
  searchAux f n 0 n

theorem searchAux_bounds (f : Nat → Bool) (fuel low high : Nat)
    (hle : low ≤ high) :
    low ≤ searchAux f fuel low high ∧ searchAux f fuel low high ≤ high := by
  induction fuel generalizing low high with
  | zero => simp [searchAux]; omega
  | succ k ih =>
    unfold searchAux
    by_cases hlt : low < high
    · rw [if_pos hlt]
      dsimp only
      have hmid_ge : low ≤ GoSlices.midOf low high :=
        GoSlices.midOf_ge low high hlt
      have hmid_lt : GoSlices.midOf low high < high :=
        GoSlices.midOf_lt low high hlt
      by_cases hf : f (GoSlices.midOf low high) = true
      · rw [if_pos hf]
        have hb := ih low (GoSlices.midOf low high) (by omega)
        exact ⟨hb.1, Nat.le_trans hb.2 (by omega)⟩
      · have hf' : ¬ f (GoSlices.midOf low high) = true := by simp [hf]
        rw [if_neg hf']
        have hb := ih (GoSlices.midOf low high + 1) high (by omega)
        exact ⟨Nat.le_trans (by omega) hb.1, hb.2⟩
    · rw [if_neg hlt]
      omega

theorem searchAux_spec (f : Nat → Bool)
    (hmono : ∀ i j, i ≤ j → f i = true → f j = true)
    (fuel low high : Nat) (hle : low ≤ high) (hfuel : high - low ≤ fuel) :
    low ≤ searchAux f fuel low high ∧
    searchAux f fuel low high ≤ high ∧
    (∀ i, low ≤ i → i < searchAux f fuel low high → f i = false) ∧
    (searchAux f fuel low high < high → f (searchAux f fuel low high) = true) := by
  induction fuel generalizing low high with
  | zero =>
    have heq : low = high := by omega
    subst heq
    simp [searchAux]
    intro i hi0 hir
    omega
  | succ k ih =>
    unfold searchAux
    by_cases hlt : low < high
    · rw [if_pos hlt]
      dsimp only
      have hmid_ge : low ≤ GoSlices.midOf low high :=
        GoSlices.midOf_ge low high hlt
      have hmid_lt : GoSlices.midOf low high < high :=
        GoSlices.midOf_lt low high hlt
      by_cases hf : f (GoSlices.midOf low high) = true
      · rw [if_pos hf]
        have hsub : GoSlices.midOf low high - low ≤ k := by omega
        have ih' := ih low (GoSlices.midOf low high) (by omega) hsub
        obtain ⟨hb1, hb2, hfalse, htrue⟩ := ih'
        refine ⟨hb1, Nat.le_trans hb2 (by omega), ?_, ?_⟩
        · intro i hi0 hir
          exact hfalse i hi0 hir
        · intro _
          by_cases hrm : searchAux f k low (GoSlices.midOf low high) < GoSlices.midOf low high
          · exact htrue hrm
          · have hreq : searchAux f k low (GoSlices.midOf low high) =
                GoSlices.midOf low high := by omega
            rw [hreq]
            exact hf
      · have hf' : ¬ f (GoSlices.midOf low high) = true := by simp [hf]
        rw [if_neg hf']
        have hsub : high - (GoSlices.midOf low high + 1) ≤ k := by omega
        have ih' := ih (GoSlices.midOf low high + 1) high (by omega) hsub
        obtain ⟨hb1, hb2, hfalse, htrue⟩ := ih'
        have hmid_false : ∀ i, i ≤ GoSlices.midOf low high → f i = false := by
          intro i hi
          cases hfi : f i with
          | false => rfl
          | true =>
            have hfm : f (GoSlices.midOf low high) = true := hmono i _ hi hfi
            simp [hf] at hfm
        refine ⟨Nat.le_trans (by omega) hb1, hb2, ?_, htrue⟩
        · intro i hi0 hir
          by_cases him : i ≤ GoSlices.midOf low high
          · exact hmid_false i him
          · exact hfalse i (by omega) hir
    · rw [if_neg hlt]
      have heq : low = high := by omega
      subst heq
      refine ⟨Nat.le_refl low, Nat.le_refl low, ?_, ?_⟩
      · intro i hi0 hir
        omega
      · intro h
        omega

theorem gosortSearch_bounds (n : Nat) (f : Nat → Bool) :
    gosortSearchModel n f ≤ n :=
  (searchAux_bounds f n 0 n (by omega)).2

theorem gosortSearch_spec (n : Nat) (f : Nat → Bool)
    (hmono : ∀ i j, i ≤ j → f i = true → f j = true) :
    (∀ i, i < gosortSearchModel n f → f i = false) ∧
    (gosortSearchModel n f < n → f (gosortSearchModel n f) = true) := by
  have h := searchAux_spec f hmono n 0 n (by omega) (by omega)
  refine ⟨?_, ?_⟩
  · intro i hi
    exact h.2.2.1 i (Nat.zero_le i) hi
  · intro hi
    exact h.2.2.2 hi

theorem gosortSearch_examples :
    gosortSearchModel 4 (fun i => decide (2 ≤ i)) = 2 ∧
    gosortSearchModel 4 (fun _ => false) = 4 ∧
    gosortSearchModel 0 (fun _ => true) = 0 ∧
    gosortSearchModel 5 (fun i => decide (0 < i)) = 1 := by decide

/-- Fuel-bounded model of `gosort_find` over comparison callback `cmp`. -/
def findAux (cmp : Nat → Int) (fuel low high : Nat) : Nat :=
  match fuel with
  | 0 => low
  | k + 1 =>
      if low < high then
        let mid := GoSlices.midOf low high
        if cmp mid > 0 then findAux cmp k (mid + 1) high
        else findAux cmp k low mid
      else low

def gosortFindModel (n : Nat) (cmp : Nat → Int) : Nat × Bool :=
  let idx := findAux cmp n 0 n
  (idx, decide (idx < n ∧ cmp idx = 0))

theorem findAux_bounds (cmp : Nat → Int) (fuel low high : Nat)
    (hle : low ≤ high) :
    low ≤ findAux cmp fuel low high ∧ findAux cmp fuel low high ≤ high := by
  induction fuel generalizing low high with
  | zero => simp [findAux]; omega
  | succ k ih =>
    unfold findAux
    by_cases hlt : low < high
    · rw [if_pos hlt]
      dsimp only
      have hmid_ge : low ≤ GoSlices.midOf low high :=
        GoSlices.midOf_ge low high hlt
      have hmid_lt : GoSlices.midOf low high < high :=
        GoSlices.midOf_lt low high hlt
      by_cases hc : cmp (GoSlices.midOf low high) > 0
      · rw [if_pos hc]
        have hb := ih (GoSlices.midOf low high + 1) high (by omega)
        exact ⟨Nat.le_trans (by omega) hb.1, hb.2⟩
      · rw [if_neg hc]
        have hb := ih low (GoSlices.midOf low high) (by omega)
        exact ⟨hb.1, Nat.le_trans hb.2 (by omega)⟩
    · rw [if_neg hlt]
      omega

theorem gosortFind_bounds (n : Nat) (cmp : Nat → Int) :
    (gosortFindModel n cmp).1 ≤ n :=
  (findAux_bounds cmp n 0 n (by omega)).2

theorem gosortFind_found_iff (n : Nat) (cmp : Nat → Int) :
    (gosortFindModel n cmp).2 = true ↔
      (gosortFindModel n cmp).1 < n ∧ cmp (gosortFindModel n cmp).1 = 0 := by
  simp [gosortFindModel]

theorem gosortFind_found_false_iff (n : Nat) (cmp : Nat → Int) :
    (gosortFindModel n cmp).2 = false ↔
      ¬ ((gosortFindModel n cmp).1 < n ∧ cmp (gosortFindModel n cmp).1 = 0) := by
  unfold gosortFindModel
  dsimp only
  by_cases h : findAux cmp n 0 n < n ∧ cmp (findAux cmp n 0 n) = 0
  · simp [h]
  · simp [h]

theorem gosortFind_examples :
    gosortFindModel 4 (fun i => (2 : Int) - Int.ofNat i) = (2, true) ∧
    gosortFindModel 4 (fun _ => (1 : Int)) = (4, false) ∧
    gosortFindModel 4 (fun i => (1 : Int) - Int.ofNat i) = (1, true) ∧
    gosortFindModel 4 (fun _ => (-1 : Int)) = (0, false) := by decide

end GoSort

/-! ## `goconstraint.x` — build constraint AST, evaluation, line/tag helpers -/

namespace GoConstraint

inductive CNode where
  | tag (name : List Nat)
  | not (inner : CNode)
  | and (left right : CNode)
  | or (left right : CNode)

def isTagChar (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨
    (97 ≤ c ∧ c ≤ 122) ∨ c = 95 ∨ c = 46)

def validTagAux : List Nat → Bool
  | [] => true
  | c :: cs => isTagChar c && validTagAux cs

def isValidTag (word : List Nat) : Bool :=
  !word.isEmpty && validTagAux word

theorem isTagChar_iff (c : Nat) :
    isTagChar c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨
      (97 ≤ c ∧ c ≤ 122) ∨ c = 95 ∨ c = 46 := by
  unfold isTagChar
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem validTagAux_eq_all (word : List Nat) :
    validTagAux word = word.all isTagChar := by
  induction word with
  | nil => rfl
  | cons c cs ih =>
    unfold validTagAux
    rw [List.all, ih]

theorem validTagAux_eq_true_iff (word : List Nat) :
    validTagAux word = true ↔ ∀ c ∈ word, isTagChar c = true := by
  rw [validTagAux_eq_all, List.all_eq_true]

theorem isValidTag_eq_true_iff (word : List Nat) :
    isValidTag word = true ↔ word ≠ [] ∧ ∀ c ∈ word, isTagChar c = true := by
  unfold isValidTag
  cases word with
  | nil => simp
  | cons c cs =>
    simp only [List.isEmpty_cons, Bool.not_false, Bool.true_and,
      validTagAux_eq_true_iff]
    constructor
    · intro h; exact ⟨by simp, h⟩
    · intro h; exact h.2

theorem validTag_examples :
    isValidTag [108, 105, 110, 117, 120] = true ∧
    isValidTag [103, 111, 49, 46, 50, 49] = true ∧
    isValidTag [46] = true ∧
    isValidTag ([] : List Nat) = false ∧
    isValidTag [97, 45, 98] = false ∧
    isValidTag [97, 32, 98] = false := by decide

def opPrec (op : List Nat) : Int :=
  if op = [124, 124] then 1
  else if op = [38, 38] then 2
  else 3

theorem opPrec_or : opPrec [124, 124] = 1 := by decide
theorem opPrec_and : opPrec [38, 38] = 2 := by decide
theorem opPrec_other (op : List Nat)
    (h1 : op ≠ [124, 124]) (h2 : op ≠ [38, 38]) : opPrec op = 3 := by
  simp [opPrec, h1, h2]

theorem opPrec_or_lt_and : opPrec [124, 124] < opPrec [38, 38] := by decide

def combine (op : List Nat) (l r : CNode) : CNode :=
  if op = [38, 38] then .and l r else .or l r

theorem combine_and (l r : CNode) : combine [38, 38] l r = .and l r := rfl
theorem combine_or (l r : CNode) : combine [124, 124] l r = .or l r := rfl
theorem combine_other (op : List Nat) (h : op ≠ [38, 38]) (l r : CNode) :
    combine op l r = .or l r := by
  simp [combine, h]

def eval : CNode → (List Nat → Bool) → Bool
  | .tag s, ok => ok s
  | .not x, ok => !eval x ok
  | .and l r, ok => eval l ok && eval r ok
  | .or l r, ok => eval l ok || eval r ok

theorem eval_tag (s : List Nat) (ok : List Nat → Bool) :
    eval (.tag s) ok = ok s := rfl
theorem eval_not (x : CNode) (ok : List Nat → Bool) :
    eval (.not x) ok = !eval x ok := rfl
theorem eval_and (l r : CNode) (ok : List Nat → Bool) :
    eval (.and l r) ok = (eval l ok && eval r ok) := rfl
theorem eval_or (l r : CNode) (ok : List Nat → Bool) :
    eval (.or l r) ok = (eval l ok || eval r ok) := rfl

def splitAnd : CNode → List CNode
  | .and l r => splitAnd l ++ splitAnd r
  | x => [x]

def splitOr : CNode → List CNode
  | .or l r => splitOr l ++ splitOr r
  | x => [x]

theorem eval_splitAnd_all (x : CNode) (ok : List Nat → Bool) :
    (splitAnd x).all (fun p => eval p ok) = eval x ok := by
  induction x with
  | tag s => simp [splitAnd, eval]
  | not x ih => simp [splitAnd, eval]
  | and l r ihl ihr =>
    simp [splitAnd, eval, List.all_append, ihl, ihr]
  | or l r ihl ihr => simp [splitAnd, eval]

theorem eval_splitOr_any (x : CNode) (ok : List Nat → Bool) :
    (splitOr x).any (fun p => eval p ok) = eval x ok := by
  induction x with
  | tag s => simp [splitOr, eval]
  | not x ih => simp [splitOr, eval]
  | and l r ihl ihr => simp [splitOr, eval]
  | or l r ihl ihr =>
    simp [splitOr, eval, List.any_append, ihl, ihr]

def pushNot : CNode → Bool → CNode
  | .tag s, neg => if neg then .not (.tag s) else .tag s
  | .not inner, neg =>
      match inner with
      | .tag _ => if neg then inner else .not inner
      | _ => pushNot inner (!neg)
  | .and l r, neg =>
      if neg then .or (pushNot l neg) (pushNot r neg)
      else .and (pushNot l neg) (pushNot r neg)
  | .or l r, neg =>
      if neg then .and (pushNot l neg) (pushNot r neg)
      else .or (pushNot l neg) (pushNot r neg)

theorem pushNot_eval (x : CNode) (neg : Bool) (ok : List Nat → Bool) :
    eval (pushNot x neg) ok = if neg then !eval x ok else eval x ok := by
  induction x generalizing neg with
  | tag s =>
    cases neg <;> simp [pushNot, eval]
  | not inner ih =>
    by_cases htag : ∃ s, inner = .tag s
    · rcases htag with ⟨s, rfl⟩
      cases neg <;> simp [pushNot, eval]
    · have hred : ∀ neg, pushNot (.not inner) neg = pushNot inner (!neg) := by
        intro neg
        cases inner with
        | tag s => exact absurd ⟨s, rfl⟩ htag
        | not inner2 => cases neg <;> rfl
        | and l r => cases neg <;> rfl
        | or l r => cases neg <;> rfl
      rw [hred neg, ih (!neg)]
      cases neg <;> simp [eval]
  | and l r ihl ihr =>
    cases neg
    · simp [pushNot, eval, ihl, ihr]
    · simp [pushNot, eval, ihl, ihr]
  | or l r ihl ihr =>
    cases neg
    · simp [pushNot, eval, ihl, ihr]
    · simp [pushNot, eval, ihl, ihr]

def isLiteral : CNode → Bool
  | .tag _ => true
  | .not (.tag _) => true
  | _ => false

theorem isLiteral_iff (x : CNode) :
    isLiteral x = true ↔
      (∃ s, x = .tag s) ∨ (∃ s, x = .not (.tag s)) := by
  cases x with
  | tag s => simp [isLiteral]
  | not inner =>
    cases inner <;> simp [isLiteral]
  | and l r => simp [isLiteral]
  | or l r => simp [isLiteral]

theorem isLiteral_not_iff (x : CNode) :
    isLiteral (.not x) = true ↔ ∃ s, x = .tag s := by
  cases x <;> simp [isLiteral]

def goBuildPrefix : List Nat :=
  [47, 47, 103, 111, 58, 98, 117, 105, 108, 100]

def plusBuildPrefix : List Nat :=
  [43, 98, 117, 105, 108, 100]

def stripTrailingLf (line : List Nat) : List Nat :=
  if line.getLast? = some 10 then line.dropLast else line

def isGoBuildLine (line : List Nat) : Bool :=
  let text := stripTrailingLf line
  if text.any (fun c => decide (c = 10)) then false
  else if !startsWithL goBuildPrefix text then false
  else if text.length = goBuildPrefix.length then true
  else
    match text[goBuildPrefix.length]? with
    | some c => decide (c = 32 ∨ c = 9 ∨ c = 13)
    | none => false

def isPlusBuildLine (line : List Nat) : Bool :=
  let text := stripTrailingLf line
  if text.any (fun c => decide (c = 10)) then false
  else
    match text with
    | 47 :: 47 :: rest =>
        let rest' := rest.dropWhile (fun c => decide (c = 32 ∨ c = 9))
        if !startsWithL plusBuildPrefix rest' then false
        else if rest'.length = plusBuildPrefix.length then true
        else
          match rest'[plusBuildPrefix.length]? with
          | some c => decide (c = 32 ∨ c = 9 ∨ c = 13)
          | none => false
    | _ => false

theorem isGoBuildLine_exact : isGoBuildLine goBuildPrefix = true := by decide

theorem isGoBuildLine_examples :
    isGoBuildLine (goBuildPrefix ++ [10]) = true ∧
    isGoBuildLine (goBuildPrefix ++ [32, 108, 105, 110, 117, 120]) = true ∧
    isGoBuildLine (goBuildPrefix ++ [9, 120]) = true ∧
    isGoBuildLine (goBuildPrefix ++ [13]) = true ∧
    isGoBuildLine (goBuildPrefix ++ [120]) = false ∧
    isGoBuildLine (goBuildPrefix ++ [10, 10]) = false ∧
    isGoBuildLine (goBuildPrefix ++ [10, 32]) = false ∧
    isGoBuildLine (0 :: goBuildPrefix) = false ∧
    isGoBuildLine [47, 47, 32, 43, 98, 117, 105, 108, 100] = false := by
  decide

theorem isPlusBuildLine_examples :
    isPlusBuildLine [47, 47, 32, 43, 98, 117, 105, 108, 100] = true ∧
    isPlusBuildLine [47, 47, 43, 98, 117, 105, 108, 100] = true ∧
    isPlusBuildLine [47, 47, 32, 32, 43, 98, 117, 105, 108, 100, 10] = true ∧
    isPlusBuildLine [47, 47, 32, 43, 98, 117, 105, 108, 100, 120] = false ∧
    isPlusBuildLine [47, 47, 32, 103, 111, 58, 98, 117, 105, 108, 100] = false ∧
    isPlusBuildLine [32, 47, 47, 32, 43, 98, 117, 105, 108, 100] = false ∧
    isPlusBuildLine [47, 47, 43, 98, 117, 105, 108, 100, 10, 32] = false := by
  decide

def tagVersion (tag : List Nat) : Int :=
  if tag = [103, 111, 49] then 0
  else
    let pref := [103, 111, 49, 46]
    if !startsWithL pref tag then -1
    else if tag.length ≤ pref.length then -1
    else
      let digits := tag.drop pref.length
      if digits.any (fun c => decide (c < 48 ∨ c > 57)) then -1
      else if 1 < digits.length ∧ digits[0]? = some 48 then -1
      else
        let value := digits.foldl (fun acc c => acc * 10 + (c - 48)) 0
        Int.ofNat value

def minVersion : CNode → Int → Int
  | .tag t, s => if s < 0 then -1 else tagVersion t
  | .not x, s => minVersion x (-s)
  | .and l r, s =>
      let a := minVersion l s
      let b := minVersion r s
      if s < 0 then (if a < b then a else b) else (if a > b then a else b)
  | .or l r, s =>
      let a := minVersion l s
      let b := minVersion r s
      if s < 0 then (if a > b then a else b) else (if a < b then a else b)

theorem tagVersion_go1 : tagVersion [103, 111, 49] = 0 := by decide
theorem tagVersion_go10 : tagVersion [103, 111, 49, 46, 48] = 0 := by decide
theorem tagVersion_go121 : tagVersion [103, 111, 49, 46, 50, 49] = 21 := by decide
theorem tagVersion_go118 : tagVersion [103, 111, 49, 46, 49, 56] = 18 := by decide
theorem tagVersion_leading_zero : tagVersion [103, 111, 49, 46, 48, 49] = -1 := by decide
theorem tagVersion_non_digit : tagVersion [103, 111, 49, 46, 50, 120] = -1 := by decide
theorem tagVersion_empty_digits : tagVersion [103, 111, 49, 46] = -1 := by decide
theorem tagVersion_other_prefix : tagVersion [103, 111, 50] = -1 := by decide

theorem minVersion_not (x : CNode) (s : Int) :
    minVersion (.not x) s = minVersion x (-s) := rfl

theorem minVersion_not_not (x : CNode) (s : Int) :
    minVersion (.not (.not x)) s = minVersion x s := by
  rw [minVersion_not, minVersion_not]
  congr 1; omega

theorem minVersion_tag_pos (t : List Nat) (s : Int) (h : 0 ≤ s) :
    minVersion (.tag t) s = tagVersion t := by
  have hneg : ¬ s < 0 := by omega
  simp [minVersion, hneg]

theorem minVersion_tag_neg (t : List Nat) (s : Int) (h : s < 0) :
    minVersion (.tag t) s = -1 := by
  simp [minVersion, h]

theorem minVersion_and_pos (l r : CNode) (s : Int) (h : 0 ≤ s) :
    minVersion (.and l r) s = CmpX.maxI (minVersion l s) (minVersion r s) := by
  have hneg : ¬ s < 0 := by omega
  simp only [minVersion, hneg, if_false]
  unfold CmpX.maxI
  by_cases hlt : minVersion r s < minVersion l s
  · have hle : minVersion r s ≤ minVersion l s := by omega
    simp [hlt, hle]
  · by_cases heq : minVersion r s = minVersion l s
    · simp [hlt, heq]
    · have hle : ¬ minVersion r s ≤ minVersion l s := by
        intro hle'
        have hstrict : minVersion r s < minVersion l s := by omega
        exact hlt hstrict
      simp [hlt, hle]

theorem minVersion_or_pos (l r : CNode) (s : Int) (h : 0 ≤ s) :
    minVersion (.or l r) s = CmpX.minI (minVersion l s) (minVersion r s) := by
  have hneg : ¬ s < 0 := by omega
  simp only [minVersion, hneg, if_false]
  unfold CmpX.minI
  by_cases hlt : minVersion l s < minVersion r s
  · have hle : minVersion l s ≤ minVersion r s := by omega
    simp [hlt, hle]
  · by_cases heq : minVersion l s = minVersion r s
    · simp [hlt, heq]
    · have hle : ¬ minVersion l s ≤ minVersion r s := by
        intro hle'
        have hstrict : minVersion l s < minVersion r s := by omega
        exact hlt hstrict
      simp [hlt, hle]

theorem minVersion_and_neg (l r : CNode) (s : Int) (h : s < 0) :
    minVersion (.and l r) s = CmpX.minI (minVersion l s) (minVersion r s) := by
  simp only [minVersion, h, if_true]
  unfold CmpX.minI
  by_cases hlt : minVersion l s < minVersion r s
  · have hle : minVersion l s ≤ minVersion r s := by omega
    simp [hlt, hle]
  · by_cases heq : minVersion l s = minVersion r s
    · simp [hlt, heq]
    · have hle : ¬ minVersion l s ≤ minVersion r s := by
        intro hle'
        have hstrict : minVersion l s < minVersion r s := by omega
        exact hlt hstrict
      simp [hlt, hle]

theorem minVersion_or_neg (l r : CNode) (s : Int) (h : s < 0) :
    minVersion (.or l r) s = CmpX.maxI (minVersion l s) (minVersion r s) := by
  simp only [minVersion, h, if_true]
  unfold CmpX.maxI
  by_cases hlt : minVersion r s < minVersion l s
  · have hle : minVersion r s ≤ minVersion l s := by omega
    simp [hlt, hle]
  · by_cases heq : minVersion r s = minVersion l s
    · simp [hlt, heq]
    · have hle : ¬ minVersion r s ≤ minVersion l s := by
        intro hle'
        have hstrict : minVersion r s < minVersion l s := by omega
        exact hlt hstrict
      simp [hlt, hle]

theorem minVersion_go1_21 (s : Int) (h : 0 ≤ s) :
    minVersion (.tag [103, 111, 49, 46, 50, 49]) s = 21 := by
  rw [minVersion_tag_pos _ _ h, tagVersion_go121]

theorem minVersion_and_go1_21_18 :
    minVersion (.and (.tag [103, 111, 49, 46, 50, 49])
        (.tag [103, 111, 49, 46, 49, 56])) 1 = 21 := by
  rw [minVersion_and_pos _ _ 1 (by decide), minVersion_go1_21 1 (by decide),
    minVersion_tag_pos _ 1 (by decide), tagVersion_go118]
  decide

theorem minVersion_or_go1_21_18 :
    minVersion (.or (.tag [103, 111, 49, 46, 50, 49])
        (.tag [103, 111, 49, 46, 49, 56])) 1 = 18 := by
  rw [minVersion_or_pos _ _ 1 (by decide),
    minVersion_tag_pos _ 1 (by decide),
    minVersion_tag_pos _ 1 (by decide), tagVersion_go121, tagVersion_go118]
  decide

theorem minVersion_not_go1_21 :
    minVersion (.not (.tag [103, 111, 49, 46, 50, 49])) 1 = -1 := by
  decide

def exprString : CNode → List Nat
  | .tag t => t
  | .not x =>
      let s := exprString x
      match x with
      | .and _ _ => 33 :: (40 :: (s ++ [41]))
      | .or _ _ => 33 :: (40 :: (s ++ [41]))
      | _ => 33 :: s
  | .and l r =>
      let lt := exprString l
      let rt := exprString r
      let lt' := match l with | .or _ _ => 40 :: (lt ++ [41]) | _ => lt
      let rt' := match r with | .or _ _ => 40 :: (rt ++ [41]) | _ => rt
      lt' ++ [32, 38, 38, 32] ++ rt'
  | .or l r =>
      let lt := exprString l
      let rt := exprString r
      let lt' := match l with | .and _ _ => 40 :: (lt ++ [41]) | _ => lt
      let rt' := match r with | .and _ _ => 40 :: (rt ++ [41]) | _ => rt
      lt' ++ [32, 124, 124, 32] ++ rt'

theorem exprString_tag (t : List Nat) : exprString (.tag t) = t := rfl

theorem exprString_not_tag (t : List Nat) :
    exprString (.not (.tag t)) = 33 :: t := rfl

theorem exprString_not_not_tag (t : List Nat) :
    exprString (.not (.not (.tag t))) = [33, 33] ++ t := by
  simp [exprString]

theorem exprString_and_tags (a b : List Nat) :
    exprString (.and (.tag a) (.tag b)) = a ++ [32, 38, 38, 32] ++ b := rfl

theorem exprString_or_tags (a b : List Nat) :
    exprString (.or (.tag a) (.tag b)) = a ++ [32, 124, 124, 32] ++ b := rfl

theorem exprString_and_or_parenthesizes (a b c : List Nat) :
    exprString (.and (.or (.tag a) (.tag b)) (.tag c)) =
      [40] ++ (a ++ [32, 124, 124, 32] ++ b) ++ [41] ++
        [32, 38, 38, 32] ++ c := by
  simp [exprString]

end GoConstraint

/-! ## Go `strconv` compatibility helpers (`compat-go/gostrconv.x`) -/

namespace GoStrConv

/-- `gostrconv_format_bool`: canonical Boolean strings. -/
def formatBoolL : Bool → List Nat
  | true => [116, 114, 117, 101]
  | false => [102, 97, 108, 115, 101]

/-- `gostrconv_parse_bool` accepted input table. -/
def parseBool? (s : List Nat) : Option Bool :=
  if s = [49] ∨ s = [116] ∨ s = [84] ∨ s = [116, 114, 117, 101]
      ∨ s = [84, 82, 85, 69] ∨ s = [84, 114, 117, 101] then
    some true
  else if s = [48] ∨ s = [102] ∨ s = [70] ∨ s = [102, 97, 108, 115, 101]
      ∨ s = [70, 65, 76, 83, 69] ∨ s = [70, 97, 108, 115, 101] then
    some false
  else none

theorem parseBool?_formatBoolL (b : Bool) :
    parseBool? (formatBoolL b) = some b := by
  cases b <;> simp [parseBool?, formatBoolL]

theorem parseBool?_true_iff (s : List Nat) :
    parseBool? s = some true ↔
      s = [49] ∨ s = [116] ∨ s = [84] ∨ s = [116, 114, 117, 101]
        ∨ s = [84, 82, 85, 69] ∨ s = [84, 114, 117, 101] := by
  unfold parseBool?
  by_cases h : s = [49] ∨ s = [116] ∨ s = [84] ∨ s = [116, 114, 117, 101]
      ∨ s = [84, 82, 85, 69] ∨ s = [84, 114, 117, 101]
  · simp [h]
  · by_cases hf : s = [48] ∨ s = [102] ∨ s = [70] ∨ s = [102, 97, 108, 115, 101]
        ∨ s = [70, 65, 76, 83, 69] ∨ s = [70, 97, 108, 115, 101]
    · simp [h, hf]
    · simp [h, hf]

theorem parseBool?_false_iff (s : List Nat) :
    parseBool? s = some false ↔
      s = [48] ∨ s = [102] ∨ s = [70] ∨ s = [102, 97, 108, 115, 101]
        ∨ s = [70, 65, 76, 83, 69] ∨ s = [70, 97, 108, 115, 101] := by
  unfold parseBool?
  by_cases h : s = [49] ∨ s = [116] ∨ s = [84] ∨ s = [116, 114, 117, 101]
      ∨ s = [84, 82, 85, 69] ∨ s = [84, 114, 117, 101]
  · have hf : ¬ (s = [48] ∨ s = [102] ∨ s = [70] ∨ s = [102, 97, 108, 115, 101]
        ∨ s = [70, 65, 76, 83, 69] ∨ s = [70, 97, 108, 115, 101]) := by
      rcases h with h' | h' | h' | h' | h' | h'
      all_goals (rw [h']; decide)
    simp [h, hf]
  · by_cases hf : s = [48] ∨ s = [102] ∨ s = [70] ∨ s = [102, 97, 108, 115, 101]
        ∨ s = [70, 65, 76, 83, 69] ∨ s = [70, 97, 108, 115, 101]
    · simp [h, hf]
    · simp [h, hf]

theorem parseBool?_none_iff (s : List Nat) :
    parseBool? s = none ↔
      ¬ (s = [49] ∨ s = [116] ∨ s = [84] ∨ s = [116, 114, 117, 101]
          ∨ s = [84, 82, 85, 69] ∨ s = [84, 114, 117, 101])
      ∧ ¬ (s = [48] ∨ s = [102] ∨ s = [70] ∨ s = [102, 97, 108, 115, 101]
          ∨ s = [70, 65, 76, 83, 69] ∨ s = [70, 97, 108, 115, 101]) := by
  unfold parseBool?
  by_cases h : s = [49] ∨ s = [116] ∨ s = [84] ∨ s = [116, 114, 117, 101]
      ∨ s = [84, 82, 85, 69] ∨ s = [84, 114, 117, 101]
  · simp [h]
  · by_cases hf : s = [48] ∨ s = [102] ∨ s = [70] ∨ s = [102, 97, 108, 115, 101]
        ∨ s = [70, 65, 76, 83, 69] ∨ s = [70, 97, 108, 115, 101]
    · simp [h, hf]
    · simp [h, hf]

theorem parseBool?_true_example : parseBool? [116, 114, 117, 101] = some true := rfl
theorem parseBool?_false_example : parseBool? [70, 65, 76, 83, 69] = some false := rfl
theorem parseBool?_reject_example : parseBool? [116, 114, 117] = none := rfl

/-- `gostrconv_range_check` limit `1 << (bit_size - 1)`. -/
def strconvLimit (bitSize : Int) : Int :=
  (2 : Int) ^ (bitSize - 1).toNat

/-- `gostrconv_range_check` faithful signed range predicate. -/
def strconvRangeCheck (v bitSize : Int) : Bool :=
  if bitSize = 0 then true
  else if bitSize < 8 ∨ bitSize > 64 then false
  else if bitSize = 64 then true
  else decide (v ≥ -strconvLimit bitSize ∧ v < strconvLimit bitSize)

theorem strconvRangeCheck_zero (v : Int) :
    strconvRangeCheck v 0 = true := by
  simp [strconvRangeCheck]

theorem strconvRangeCheck_64 (v : Int) :
    strconvRangeCheck v 64 = true := by
  simp [strconvRangeCheck]

theorem strconvRangeCheck_lt8 (v b : Int) (h0 : b ≠ 0) (h : b < 8) :
    strconvRangeCheck v b = false := by
  have hor : b < 8 ∨ b > 64 := Or.inl h
  simp [strconvRangeCheck, h0, hor]

theorem strconvRangeCheck_gt64 (v b : Int) (h : b > 64) :
    strconvRangeCheck v b = false := by
  have h0 : b ≠ 0 := by omega
  have hor : b < 8 ∨ b > 64 := Or.inr h
  simp [strconvRangeCheck, h0, hor]

theorem strconvRangeCheck_bounds (v b : Int) (h0 : b ≠ 0) (hge : b ≥ 8)
    (hle : b ≤ 64) (h64 : b ≠ 64) :
    strconvRangeCheck v b = decide (v ≥ -strconvLimit b ∧ v < strconvLimit b) := by
  have hbad : ¬ (b < 8 ∨ b > 64) := by
    intro h
    rcases h with h | h <;> omega
  simp [strconvRangeCheck, h0, hbad, h64]

theorem strconvLimit_8 : strconvLimit 8 = 128 := by decide
theorem strconvLimit_16 : strconvLimit 16 = 32768 := by decide

theorem strconvRangeCheck_8_iff (v : Int) :
    strconvRangeCheck v 8 = true ↔ -128 ≤ v ∧ v < 128 := by
  have h := strconvRangeCheck_bounds v 8 (by decide) (by decide) (by decide) (by decide)
  rw [h, strconvLimit_8]
  simp

theorem strconvRangeCheck_8_min_example : strconvRangeCheck (-128) 8 = true := by
  rw [strconvRangeCheck_8_iff]; omega
theorem strconvRangeCheck_8_max_example : strconvRangeCheck 127 8 = true := by
  rw [strconvRangeCheck_8_iff]; omega
theorem strconvRangeCheck_8_below_example : strconvRangeCheck (-129) 8 = false := by
  by_cases h : strconvRangeCheck (-129) 8 = true
  · have := (strconvRangeCheck_8_iff (-129)).mp h; omega
  · cases hb : strconvRangeCheck (-129) 8 <;> simp_all
theorem strconvRangeCheck_8_above_example : strconvRangeCheck 128 8 = false := by
  by_cases h : strconvRangeCheck 128 8 = true
  · have := (strconvRangeCheck_8_iff 128).mp h; omega
  · cases hb : strconvRangeCheck 128 8 <;> simp_all

/-- Result of the synthetic parse-and-check pipeline (`parse.int` result abstracted). -/
inductive StrconvIntRes
  | ok (v : Int)
  | invalid
  | outOfRange
  deriving DecidableEq

/-- `gostrconv_parse_int` base validation + range check around parsed value. -/
def strconvParseIntCheck (base bitSize : Int) (parsed : Option Int) : StrconvIntRes :=
  if base ≠ 0 ∧ (base < 2 ∨ base > 36) then .invalid
  else
    match parsed with
    | none => .invalid
    | some v => if strconvRangeCheck v bitSize then .ok v else .outOfRange

theorem strconvParseIntCheck_badBase (base bitSize : Int) (parsed : Option Int)
    (h : base ≠ 0 ∧ (base < 2 ∨ base > 36)) :
    strconvParseIntCheck base bitSize parsed = .invalid := by
  unfold strconvParseIntCheck
  simp [h]

theorem strconvParseIntCheck_none (base bitSize : Int)
    (hvalid : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36))) :
    strconvParseIntCheck base bitSize none = .invalid := by
  unfold strconvParseIntCheck
  simp [hvalid]

theorem strconvParseIntCheck_some_ok_iff (base bitSize v : Int)
    (hvalid : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36))) :
    strconvParseIntCheck base bitSize (some v) = .ok v ↔
      strconvRangeCheck v bitSize = true := by
  unfold strconvParseIntCheck
  simp only [hvalid, if_false]
  by_cases hr : strconvRangeCheck v bitSize = true
  · simp [hr]
  · have hf : strconvRangeCheck v bitSize = false := by
      cases hb : strconvRangeCheck v bitSize <;> simp_all
    simp [hf]

theorem strconvParseIntCheck_some_outOfRange_iff (base bitSize v : Int)
    (hvalid : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36))) :
    strconvParseIntCheck base bitSize (some v) = .outOfRange ↔
      strconvRangeCheck v bitSize = false := by
  unfold strconvParseIntCheck
  simp only [hvalid, if_false]
  cases hr : strconvRangeCheck v bitSize <;> simp [hr]

theorem strconvParseIntCheck_base0_valid (v : Int) :
    strconvParseIntCheck 0 64 (some v) = .ok v := by
  have h := (strconvParseIntCheck_some_ok_iff 0 64 v (by decide)).mpr
    (strconvRangeCheck_64 v)
  exact h

theorem strconvParseIntCheck_base1_invalid :
    strconvParseIntCheck 1 64 (some 5) = .invalid := by
  exact strconvParseIntCheck_badBase 1 64 (some 5) (by decide)

theorem strconvParseIntCheck_base37_invalid :
    strconvParseIntCheck 37 64 (some 5) = .invalid := by
  exact strconvParseIntCheck_badBase 37 64 (some 5) (by decide)

/-- `1 << bit_size` for the unsigned bound in `gostrconv_parse_uint`. -/
def strconvUintLimit (bitSize : Int) : Int :=
  (2 : Int) ^ bitSize.toNat

inductive StrconvUintRes
  | ok
  | invalid
  | outOfRange
  deriving DecidableEq

/-- `gostrconv_parse_uint`: leading `-` rejection, base/range checks. -/
def strconvParseUintCheck (s : List Nat) (base bitSize : Int)
    (parsed : Option Int) : StrconvUintRes :=
  if s.head? = some 45 then .invalid
  else if base ≠ 0 ∧ (base < 2 ∨ base > 36) then .invalid
  else
    match parsed with
    | none => .invalid
    | some v =>
        if v < 0 then .invalid
        else if bitSize > 0 ∧ bitSize < 64 then
          if v ≥ strconvUintLimit bitSize then .outOfRange else .ok
        else .ok

theorem strconvParseUintCheck_negPrefix (rest : List Nat) (base bitSize : Int)
    (parsed : Option Int) :
    strconvParseUintCheck (45 :: rest) base bitSize parsed = .invalid := by
  simp [strconvParseUintCheck]

theorem strconvParseUintCheck_ok_iff (s : List Nat) (base bitSize : Int)
    (parsed : Option Int) (v : Int)
    (hhead : s.head? ≠ some 45)
    (hvalid : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36)))
    (hp : parsed = some v) :
    strconvParseUintCheck s base bitSize parsed = .ok ↔
      0 ≤ v ∧ (¬ (0 < bitSize ∧ bitSize < 64) ∨ v < strconvUintLimit bitSize) := by
  unfold strconvParseUintCheck
  simp only [hhead, if_false, hvalid, hp]
  by_cases hv : v < 0
  · have hnonneg : ¬ 0 ≤ v := by omega
    simp [hv, hnonneg]
  · have hnonneg : 0 ≤ v := by omega
    by_cases hb : 0 < bitSize ∧ bitSize < 64
    · by_cases hge : v ≥ strconvUintLimit bitSize
      · have hlt : ¬ v < strconvUintLimit bitSize := by omega
        simp [hv, hnonneg, hb, hge, hlt]
      · have hlt : v < strconvUintLimit bitSize := by omega
        simp [hv, hnonneg, hb, hge, hlt]
    · simp [hv, hnonneg, hb]

theorem strconvParseUintCheck_negParsed (s : List Nat) (base bitSize : Int)
    (hhead : s.head? ≠ some 45)
    (hvalid : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36))) :
    strconvParseUintCheck s base bitSize (some (-1)) = .invalid := by
  unfold strconvParseUintCheck
  simp [hhead, hvalid]

theorem strconvParseUintCheck_bitSize0_accept (rest : List Nat) (base : Int)
    (v : Int) (hbase : base ≠ 0 ∧ (base < 2 ∨ base > 36) → False)
    (hv : 0 ≤ v) :
    strconvParseUintCheck (49 :: rest) base 0 (some v) = .ok := by
  have hhead : (49 :: rest).head? ≠ some 45 := by simp
  have hb0 : ¬ (0 < (0 : Int) ∧ (0 : Int) < 64) := by omega
  have h := (strconvParseUintCheck_ok_iff (49 :: rest) base 0 (some v) v
    hhead hbase rfl).mpr (And.intro hv (Or.inl hb0))
  exact h

theorem strconvParseUintCheck_bitSize64_accept (rest : List Nat) (base : Int)
    (v : Int)
    (hhead : (49 :: rest).head? ≠ some 45)
    (hbase : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36)))
    (hv : 0 ≤ v) :
    strconvParseUintCheck (49 :: rest) base 64 (some v) = .ok := by
  have hb64 : ¬ (0 < (64 : Int) ∧ (64 : Int) < 64) := by omega
  have h := (strconvParseUintCheck_ok_iff (49 :: rest) base 64 (some v) v
    hhead hbase rfl).mpr (And.intro hv (Or.inl hb64))
  exact h

theorem strconvParseUintCheck_8_bound (rest : List Nat) (base : Int) (v : Int)
    (hhead : (49 :: rest).head? ≠ some 45)
    (hbase : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36)))
    (hv : 0 ≤ v) :
    strconvParseUintCheck (49 :: rest) base 8 (some v) =
      if v ≥ 256 then .outOfRange else .ok := by
  unfold strconvParseUintCheck
  simp only [hhead, if_false, hbase]
  have hlim : strconvUintLimit 8 = 256 := by decide
  have hb : (0 < (8 : Int) ∧ (8 : Int) < 64) := by decide
  have hvlt : ¬ v < 0 := by omega
  simp [hvlt, hb, hlim]

theorem strconvParseUintCheck_8_examples :
    strconvParseUintCheck [49] 10 8 (some 123) = .ok ∧
    strconvParseUintCheck [49] 10 8 (some 255) = .ok ∧
    strconvParseUintCheck [49] 10 8 (some 256) = .outOfRange := by
  decide

theorem strconvParseUintCheck_negPrefix_example :
    strconvParseUintCheck [45, 49] 10 8 (some 1) = .invalid := by
  simp [strconvParseUintCheck]

/-- `gostrconv_can_backquote` byte condition. -/
def canBackquoteByte (c : Nat) : Bool :=
  decide (¬ (c = 96 ∨ c = 13 ∨ c = 127 ∨ (c < 32 ∧ c ≠ 9) ∨ c = 65533))

def canBackquoteL : List Nat → Bool
  | [] => true
  | c :: rest => canBackquoteByte c && canBackquoteL rest

theorem canBackquoteL_nil : canBackquoteL [] = true := rfl

theorem canBackquoteL_cons_iff (c : Nat) (rest : List Nat) :
    canBackquoteL (c :: rest) = true ↔
      canBackquoteByte c = true ∧ canBackquoteL rest = true := by
  simp [canBackquoteL]

theorem canBackquoteL_append_iff (a b : List Nat) :
    canBackquoteL (a ++ b) = true ↔
      canBackquoteL a = true ∧ canBackquoteL b = true := by
  induction a with
  | nil => simp [canBackquoteL]
  | cons c cs ih =>
    simp only [List.cons_append, canBackquoteL, Bool.and_eq_true, ih]
    constructor
    · intro h
      exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩
    · intro h
      exact ⟨h.1.1, h.1.2, h.2⟩

theorem canBackquoteL_ascii_example : canBackquoteL [65, 97, 32, 9] = true := by decide
theorem canBackquoteL_backtick_example : canBackquoteL [96] = false := by decide
theorem canBackquoteL_cr_example : canBackquoteL [13] = false := by decide
theorem canBackquoteL_del_example : canBackquoteL [127] = false := by decide
theorem canBackquoteL_ctrl_example : canBackquoteL [10] = false := by decide
theorem canBackquoteL_replacement_example : canBackquoteL [65533] = false := by decide

/-- `gostrconv_hex_digit` character code (`value & 15`). -/
def strconvHexDigit (value : Nat) (upper : Bool) : Nat :=
  hexDigitNat (value % 16) upper

theorem strconvHexDigit_value (value : Nat) (upper : Bool) :
    hexValNat (strconvHexDigit value upper) = Int.ofNat (value % 16) := by
  unfold strconvHexDigit
  have h : value % 16 < 16 := Nat.mod_lt value (by decide)
  exact hexValNat_hexDigitNat (value % 16) h upper

theorem strconvHexDigit_examples :
    strconvHexDigit 10 false = 97 ∧ strconvHexDigit 10 true = 65 ∧
    strconvHexDigit 26 false = 97 ∧ strconvHexDigit 0 true = 48 := by
  decide

/-- `gostrconv_code_to_string` for code points. -/
def strconvCodeToString (r : Int) : List Nat :=
  if r < 0 ∨ r > 1114111 then [65533] else [r.toNat]

theorem strconvCodeToString_length (r : Int) :
    (strconvCodeToString r).length = 1 := by
  unfold strconvCodeToString
  split <;> simp

theorem strconvCodeToString_negative (r : Int) (h : r < 0) :
    strconvCodeToString r = [65533] := by
  unfold strconvCodeToString
  simp [h]

theorem strconvCodeToString_tooHigh (r : Int) (h : r > 1114111) :
    strconvCodeToString r = [65533] := by
  unfold strconvCodeToString
  simp [h]

theorem strconvCodeToString_valid (r : Int) (h0 : 0 ≤ r) (h1 : r ≤ 1114111) :
    strconvCodeToString r = [r.toNat] := by
  unfold strconvCodeToString
  have hnot : ¬ (r < 0 ∨ r > 1114111) := by omega
  simp [hnot]

theorem strconvCodeToString_ascii_example :
    strconvCodeToString 65 = [65] := by decide

/-! ### Escaping, quoting and quoted-prefix helpers -/

def escapeShortByte (code : Nat) : Option Nat :=
  if code = 10 then some 110
  else if code = 13 then some 114
  else if code = 9 then some 116
  else if code = 7 then some 97
  else if code = 8 then some 98
  else if code = 12 then some 102
  else if code = 11 then some 118
  else none

def hex4Digits (code : Nat) : List Nat :=
  (List.range 4).map (fun k => strconvHexDigit (code / 2 ^ (12 - 4 * k)) false)

def hex8Digits (code : Nat) : List Nat :=
  (List.range 8).map (fun k => strconvHexDigit (code / 2 ^ (28 - 4 * k)) false)

def charNeedsEscape (isGraphic : Nat → Bool) (code : Nat)
    (asciiOnly graphicOnly : Bool) : Bool :=
  decide (code < 32 ∨ code = 127 ∨
    (asciiOnly = true ∧ code ≥ 128) ∨
    (graphicOnly = true ∧ isGraphic code = false))

/-- `gostrconv_append_escaped_char` on one code unit. `isGraphic` abstracts
`gostrconv_is_graphic`; printable code units are represented by a single
element as in the string model. -/
def escapeCharL (isGraphic : Nat → Bool) (code quote : Nat)
    (asciiOnly graphicOnly : Bool) : List Nat :=
  if code = quote ∨ code = 92 then [92, code]
  else
    match escapeShortByte code with
    | some e => [92, e]
    | none =>
      if charNeedsEscape isGraphic code asciiOnly graphicOnly = false then [code]
      else if code < 256 ∧ (code < 32 ∨ code = 127 ∨
          (asciiOnly = true ∧ code < 128) ∨
          (graphicOnly = true ∧ code < 128)) then
        [92, 120, strconvHexDigit (code / 16) false,
          strconvHexDigit code false]
      else if code ≤ 65535 then [92, 117] ++ hex4Digits code
      else [92, 85] ++ hex8Digits code

def escapeStringL (isGraphic : Nat → Bool) : List Nat → Nat → Bool → Bool →
    List Nat
  | [], _, _, _ => []
  | c :: cs, quote, asciiOnly, graphicOnly =>
      escapeCharL isGraphic c quote asciiOnly graphicOnly ++
        escapeStringL isGraphic cs quote asciiOnly graphicOnly

def quoteModel (isGraphic : Nat → Bool) (s : List Nat) (quote : Nat)
    (asciiOnly graphicOnly : Bool) : List Nat :=
  quote :: (escapeStringL isGraphic s quote asciiOnly graphicOnly ++ [quote])

theorem escapeCharL_newline :
    escapeCharL (fun _ => true) 10 34 false false = [92, 110] := by decide

theorem escapeCharL_tab :
    escapeCharL (fun _ => true) 9 34 false false = [92, 116] := by decide

theorem escapeCharL_cr :
    escapeCharL (fun _ => true) 13 34 false false = [92, 114] := by decide

theorem escapeCharL_bell :
    escapeCharL (fun _ => true) 7 34 false false = [92, 97] := by decide

theorem escapeCharL_backspace :
    escapeCharL (fun _ => true) 8 34 false false = [92, 98] := by decide

theorem escapeCharL_formfeed :
    escapeCharL (fun _ => true) 12 34 false false = [92, 102] := by decide

theorem escapeCharL_vtab :
    escapeCharL (fun _ => true) 11 34 false false = [92, 118] := by decide

theorem escapeCharL_quote :
    escapeCharL (fun _ => true) 34 34 false false = [92, 34] := by decide

theorem escapeCharL_backslash :
    escapeCharL (fun _ => true) 92 34 false false = [92, 92] := by decide

theorem escapeCharL_printable :
    escapeCharL (fun _ => true) 65 34 false false = [65] := by decide

theorem escapeCharL_control_hex :
    escapeCharL (fun _ => true) 1 34 false false = [92, 120, 48, 49] := by decide

theorem escapeCharL_del_hex :
    escapeCharL (fun _ => true) 127 34 false false = [92, 120, 55, 102] := by decide

theorem escapeCharL_plain_high :
    escapeCharL (fun _ => true) 233 34 false false = [233] := by decide

theorem escapeCharL_ascii_only_high :
    escapeCharL (fun _ => true) 233 34 true false =
      [92, 117, 48, 48, 101, 57] := by decide

theorem escapeCharL_graphic_only :
    escapeCharL (fun _ => false) 200 34 false true = [92, 117, 48, 48, 99, 56] ∧
    escapeCharL (fun _ => true) 200 34 false true = [200] := by decide

theorem escapeCharL_astral :
    escapeCharL (fun _ => true) 128512 34 true false =
      [92, 85, 48, 48, 48, 49, 102, 54, 48, 48] := by decide

theorem escapeStringL_nil (g : Nat → Bool) (q : Nat) (a gr : Bool) :
    escapeStringL g [] q a gr = [] := rfl

theorem escapeStringL_append (g : Nat → Bool) (a b : List Nat) (q : Nat)
    (asciiOnly graphicOnly : Bool) :
    escapeStringL g (a ++ b) q asciiOnly graphicOnly =
      escapeStringL g a q asciiOnly graphicOnly ++
        escapeStringL g b q asciiOnly graphicOnly := by
  induction a with
  | nil => simp [escapeStringL]
  | cons c cs ih =>
    simp [escapeStringL, ih, List.append_assoc]

theorem quoteModel_nil (g : Nat → Bool) (q : Nat) (a gr : Bool) :
    quoteModel g [] q a gr = [q, q] := by
  simp [quoteModel, escapeStringL]

theorem quoteModel_length (g : Nat → Bool) (s : List Nat) (q : Nat)
    (a gr : Bool) :
    (quoteModel g s q a gr).length =
      (escapeStringL g s q a gr).length + 2 := by
  simp [quoteModel]

theorem quoteModel_starts_with_quote (g : Nat → Bool) (s : List Nat)
    (q : Nat) (a gr : Bool) :
    startsWithL [q] (quoteModel g s q a gr) = true := by
  apply (startsWithL_iff [q] _).mpr
  exact ⟨escapeStringL g s q a gr ++ [q], rfl⟩

theorem quoteModel_example :
    quoteModel (fun _ => true) [65, 10] 34 false false =
      [34, 65, 92, 110, 34] := by decide

def scanQuoted (q : Nat) (input acc : List Nat) : Option (List Nat) :=
  match input with
  | [] => none
  | c :: cs =>
      if c = q then some (acc ++ [c])
      else if c = 92 ∧ q ≠ 96 then
        match cs with
        | [] => none
        | d :: ds => scanQuoted q ds (acc ++ [c, d])
      else scanQuoted q cs (acc ++ [c])

def quotedPrefixL (s : List Nat) : Option (List Nat) :=
  match s with
  | [] => none
  | q :: rest =>
      if q = 34 ∨ q = 39 ∨ q = 96 then scanQuoted q rest [q]
      else none

theorem scanQuoted_prefix (q : Nat) (input acc out : List Nat)
    (h : scanQuoted q input acc = some out) :
    ∃ rest, acc ++ input = out ++ rest := by
  suffices H : ∀ n (input : List Nat), input.length ≤ n →
      ∀ acc out, scanQuoted q input acc = some out →
        ∃ rest, acc ++ input = out ++ rest from
    H input.length input (Nat.le_refl _) acc out h
  intro n
  induction n with
  | zero =>
    intro input hlen acc out h
    cases input with
    | nil => simp [scanQuoted] at h
    | cons c cs => simp at hlen
  | succ n ih =>
    intro input hlen acc out h
    cases input with
    | nil => simp [scanQuoted] at h
    | cons c cs =>
      unfold scanQuoted at h
      by_cases hq : c = q
      · rw [if_pos hq] at h
        simp only [Option.some.injEq] at h
        refine ⟨cs, ?_⟩
        rw [← h]
        simp [List.append_assoc]
      · rw [if_neg hq] at h
        by_cases hesc : c = 92 ∧ q ≠ 96
        · rcases hesc with ⟨rfl, hqne⟩
          simp only [true_and] at h
          rw [if_pos hqne] at h
          cases cs with
          | nil => simp [scanQuoted] at h
          | cons d ds =>
            dsimp only at h
            have hlen' : ds.length ≤ n := by simp at hlen; omega
            have ih' := ih ds hlen' (acc ++ [92, d]) out h
            rcases ih' with ⟨rest, hpre⟩
            refine ⟨rest, ?_⟩
            have heq : acc ++ (92 :: d :: ds) = (acc ++ [92, d]) ++ ds := by
              simp [List.append_assoc]
            rw [heq]
            exact hpre
        · rw [if_neg hesc] at h
          have hlen' : cs.length ≤ n := by simp at hlen; omega
          have ih' := ih cs hlen' (acc ++ [c]) out h
          rcases ih' with ⟨rest, hpre⟩
          refine ⟨rest, ?_⟩
          have heq : acc ++ (c :: cs) = (acc ++ [c]) ++ cs := by
            simp [List.append_assoc]
          rw [heq]
          exact hpre

theorem quotedPrefixL_some_prefix (s out : List Nat)
    (h : quotedPrefixL s = some out) :
    ∃ rest, s = out ++ rest := by
  unfold quotedPrefixL at h
  cases s with
  | nil => simp at h
  | cons q rest =>
    by_cases hq : q = 34 ∨ q = 39 ∨ q = 96
    · simp only [hq, if_true] at h
      have hp := scanQuoted_prefix q rest [q] out h
      rcases hp with ⟨tail, ht⟩
      exact ⟨tail, by simpa using ht⟩
    · simp [hq] at h

theorem quotedPrefixL_examples :
    quotedPrefixL [34, 97, 98, 34, 32] = some [34, 97, 98, 34] ∧
    quotedPrefixL [96, 92, 96] = some [96, 92, 96] ∧
    quotedPrefixL [34, 92, 34, 34] = some [34, 92, 34, 34] ∧
    quotedPrefixL [34, 97] = none ∧
    quotedPrefixL [97, 34] = none ∧
    quotedPrefixL [] = none := by decide

end GoStrConv

/-! ## Go `strings` Reader helpers (`compat-go/gostrings.x`) -/

namespace GoStrings

/-- Slice starting at `start` for `take` units using non-negative conversions;
callers restrict to reachable non-negative offsets. -/
def listSliceInt (l : List Nat) (start take : Int) : List Nat :=
  (l.drop start.toNat).take take.toNat

structure GoStringReader where
  data : List Nat
  index : Int
  prevRuneSize : Int
  deriving DecidableEq, Repr

def stringReaderLen (r : GoStringReader) : Int :=
  if (r.data.length : Int) - r.index < 0 then 0
  else (r.data.length : Int) - r.index

theorem stringReaderLen_nonneg (r : GoStringReader) :
    0 ≤ stringReaderLen r := by
  unfold stringReaderLen
  split <;> omega

theorem stringReaderLen_eq (r : GoStringReader)
    (h : r.index ≤ (r.data.length : Int)) :
    stringReaderLen r = (r.data.length : Int) - r.index := by
  unfold stringReaderLen
  have hrem : ¬ ((r.data.length : Int) - r.index < 0) := by omega
  simp [hrem]

theorem stringReaderLen_zero_of_ge (r : GoStringReader)
    (h : (r.data.length : Int) ≤ r.index) :
    stringReaderLen r = 0 := by
  unfold stringReaderLen
  by_cases hlt : (r.data.length : Int) - r.index < 0
  · simp [hlt]
  · have heq : (r.data.length : Int) - r.index = 0 := by omega
    simp [hlt, heq]

def stringReaderRead (r : GoStringReader) (count : Int) :
    List Nat × GoStringReader :=
  if count ≤ 0 then ([], r)
  else if stringReaderLen r ≤ 0 then ([], r)
  else if count > stringReaderLen r then
    (listSliceInt r.data r.index (stringReaderLen r),
     { r with index := r.index + stringReaderLen r, prevRuneSize := 0 })
  else
    (listSliceInt r.data r.index count,
     { r with index := r.index + count, prevRuneSize := 0 })

theorem stringReaderRead_nonpositive (r : GoStringReader) (count : Int)
    (h : count ≤ 0) :
    stringReaderRead r count = ([], r) := by
  simp [stringReaderRead, h]

theorem stringReaderRead_atEnd (r : GoStringReader) (count : Int)
    (h : (r.data.length : Int) ≤ r.index) :
    stringReaderRead r count = ([], r) := by
  unfold stringReaderRead
  by_cases hc : count ≤ 0
  · simp [hc]
  · have hlen : stringReaderLen r = 0 := stringReaderLen_zero_of_ge r h
    simp [hc, hlen]

theorem stringReaderRead_within (r : GoStringReader) (count : Int)
    (hpos : 0 < count) (hstart : 0 ≤ r.index)
    (hfit : r.index + count ≤ (r.data.length : Int)) :
    stringReaderRead r count =
      (listSliceInt r.data r.index count,
       { r with index := r.index + count, prevRuneSize := 0 }) := by
  have hle : r.index ≤ (r.data.length : Int) := by omega
  have hav : stringReaderLen r = (r.data.length : Int) - r.index :=
    stringReaderLen_eq r hle
  have hnotpos : ¬ count ≤ 0 := by omega
  have havpos : ¬ stringReaderLen r ≤ 0 := by rw [hav]; omega
  have hnotgt : ¬ count > stringReaderLen r := by rw [hav]; omega
  unfold stringReaderRead
  simp [hnotpos, havpos, hnotgt]

theorem stringReaderRead_clamped (r : GoStringReader) (count : Int)
    (hpos : 0 < count) (hstart : 0 ≤ r.index)
    (hlt : r.index < (r.data.length : Int))
    (hbig : count > (r.data.length : Int) - r.index) :
    stringReaderRead r count =
      (listSliceInt r.data r.index ((r.data.length : Int) - r.index),
       { r with index := (r.data.length : Int), prevRuneSize := 0 }) := by
  have hle : r.index ≤ (r.data.length : Int) := by omega
  have hav : stringReaderLen r = (r.data.length : Int) - r.index :=
    stringReaderLen_eq r hle
  have hnotpos : ¬ count ≤ 0 := by omega
  have havpos : ¬ stringReaderLen r ≤ 0 := by rw [hav]; omega
  have hgt : count > stringReaderLen r := by rw [hav]; exact hbig
  have havpos' : ¬ (r.data.length : Int) - r.index ≤ 0 := by omega
  unfold stringReaderRead
  rw [hav]
  simp only [hnotpos, if_false, havpos', hbig, if_true]
  have hidx : r.index + ((r.data.length : Int) - r.index) = (r.data.length : Int) := by omega
  rw [hidx]

theorem stringReaderRead_consumes (r : GoStringReader) (count : Int)
    (hpos : 0 < count) (hstart : 0 ≤ r.index)
    (hlt : r.index < (r.data.length : Int)) :
    (stringReaderRead r count).2.prevRuneSize = 0 ∧
      0 < (stringReaderRead r count).2.index := by
  by_cases hfit : count ≤ (r.data.length : Int) - r.index
  · have hfit' : r.index + count ≤ (r.data.length : Int) := by omega
    rw [stringReaderRead_within r count hpos hstart hfit']
    simp
    omega
  · have hbig : count > (r.data.length : Int) - r.index := by omega
    rw [stringReaderRead_clamped r count hpos hstart hlt hbig]
    simp
    omega

def stringReaderReadAt (r : GoStringReader) (offset count : Int) : List Nat :=
  if offset < 0 ∨ offset ≥ (r.data.length : Int) ∨ count ≤ 0 then []
  else if offset + count > (r.data.length : Int) then
    listSliceInt r.data offset ((r.data.length : Int) - offset)
  else listSliceInt r.data offset count

theorem stringReaderReadAt_nonpositive (r : GoStringReader) (offset count : Int)
    (h : count ≤ 0) :
    stringReaderReadAt r offset count = [] := by
  unfold stringReaderReadAt
  by_cases hb : offset < 0 ∨ offset ≥ (r.data.length : Int) ∨ count ≤ 0
  · simp [hb]
  · exfalso; exact hb (Or.inr (Or.inr h))

theorem stringReaderReadAt_negative (r : GoStringReader) (offset count : Int)
    (h : offset < 0) :
    stringReaderReadAt r offset count = [] := by
  simp [stringReaderReadAt, h]

theorem stringReaderReadAt_atEnd (r : GoStringReader) (offset count : Int)
    (h : offset ≥ (r.data.length : Int)) :
    stringReaderReadAt r offset count = [] := by
  by_cases hneg : offset < 0
  · exact stringReaderReadAt_negative r offset count hneg
  · have hb : offset < 0 ∨ offset ≥ (r.data.length : Int) ∨ count ≤ 0 := by
      exact Or.inr (Or.inl h)
    simp [stringReaderReadAt, hb]

theorem stringReaderReadAt_within (r : GoStringReader) (offset count : Int)
    (h0 : 0 ≤ offset) (hpos : 0 < count)
    (hfit : offset + count ≤ (r.data.length : Int)) :
    stringReaderReadAt r offset count = listSliceInt r.data offset count := by
  have hnotlt : ¬ offset < 0 := by omega
  have hnotge : ¬ offset ≥ (r.data.length : Int) := by omega
  have hnotpos : ¬ count ≤ 0 := by omega
  have hnotbig : ¬ offset + count > (r.data.length : Int) := by omega
  unfold stringReaderReadAt
  simp [hnotlt, hnotge, hnotpos, hnotbig]

theorem stringReaderReadAt_clamped (r : GoStringReader) (offset count : Int)
    (h0 : 0 ≤ offset) (hlt : offset < (r.data.length : Int))
    (hbig : offset + count > (r.data.length : Int)) :
    stringReaderReadAt r offset count =
      listSliceInt r.data offset ((r.data.length : Int) - offset) := by
  have hnotlt : ¬ offset < 0 := by omega
  have hnotge : ¬ offset ≥ (r.data.length : Int) := by omega
  have hnotpos : ¬ count ≤ 0 := by omega
  unfold stringReaderReadAt
  simp [hnotlt, hnotge, hnotpos, hbig]

theorem stringReaderReadAt_ignores_index (r : GoStringReader) (idx offset count : Int) :
    stringReaderReadAt { r with index := idx } offset count =
      stringReaderReadAt r offset count := by
  rfl

def listGetNat (l : List Nat) (i : Nat) : Option Nat := l[i]?

def stringReaderReadByte (r : GoStringReader) : Option Nat × GoStringReader :=
  if r.index >= (r.data.length : Int) then (none, r)
  else if r.index < 0 then (none, r)
  else
    match listGetNat r.data r.index.toNat with
    | some c => (some c, { r with index := r.index + 1, prevRuneSize := 0 })
    | none => (none, r)

theorem stringReaderReadByte_valid (r : GoStringReader)
    (h0 : 0 ≤ r.index) (hlt : r.index < (r.data.length : Int)) :
    (∃ c, (stringReaderReadByte r).1 = some c) ∧
    (stringReaderReadByte r).2 = { r with index := r.index + 1, prevRuneSize := 0 } := by
  have hto : (r.index.toNat : Int) = r.index := Int.toNat_of_nonneg h0
  have hltNat : r.index.toNat < r.data.length := by omega
  have hge : ¬ r.index ≥ (r.data.length : Int) := by omega
  have hneg : ¬ r.index < 0 := by omega
  have hget : listGetNat r.data r.index.toNat =
      some (r.data[r.index.toNat]'hltNat) := by
    unfold listGetNat
    exact List.getElem?_eq_getElem hltNat
  unfold stringReaderReadByte
  rw [if_neg hge, if_neg hneg, hget]
  exact ⟨⟨_, rfl⟩, rfl⟩

theorem stringReaderReadByte_eof (r : GoStringReader)
    (h : (r.data.length : Int) ≤ r.index) :
    stringReaderReadByte r = (none, r) := by
  unfold stringReaderReadByte
  simp [h]

def stringReaderReadRune (r : GoStringReader) : Option Nat × GoStringReader :=
  if r.index >= (r.data.length : Int) then (none, r)
  else if r.index < 0 then (none, r)
  else
    match listGetNat r.data r.index.toNat with
    | some c => (some c, { r with index := r.index + 1, prevRuneSize := 1 })
    | none => (none, r)

theorem stringReaderReadRune_valid (r : GoStringReader)
    (h0 : 0 ≤ r.index) (hlt : r.index < (r.data.length : Int)) :
    (∃ c, (stringReaderReadRune r).1 = some c) ∧
    (stringReaderReadRune r).2 = { r with index := r.index + 1, prevRuneSize := 1 } := by
  have hto : (r.index.toNat : Int) = r.index := Int.toNat_of_nonneg h0
  have hltNat : r.index.toNat < r.data.length := by omega
  have hge : ¬ r.index ≥ (r.data.length : Int) := by omega
  have hneg : ¬ r.index < 0 := by omega
  have hget : listGetNat r.data r.index.toNat =
      some (r.data[r.index.toNat]'hltNat) := by
    unfold listGetNat
    exact List.getElem?_eq_getElem hltNat
  unfold stringReaderReadRune
  rw [if_neg hge, if_neg hneg, hget]
  exact ⟨⟨_, rfl⟩, rfl⟩

theorem stringReaderReadRune_eof (r : GoStringReader)
    (h : (r.data.length : Int) ≤ r.index) :
    stringReaderReadRune r = (none, r) := by
  unfold stringReaderReadRune
  simp [h]

def stringReaderUnreadByte (r : GoStringReader) : Bool × GoStringReader :=
  if r.index ≤ 0 then (false, r)
  else
    let r1 := if r.index > (r.data.length : Int) then
      { r with index := (r.data.length : Int) } else r
    if r1.index ≤ 0 then (false, r1)
    else (true, { r1 with index := r1.index - 1, prevRuneSize := 0 })

theorem stringReaderUnreadByte_atStart (r : GoStringReader) (h : r.index ≤ 0) :
    stringReaderUnreadByte r = (false, r) := by
  simp [stringReaderUnreadByte, h]

theorem stringReaderUnreadByte_within (r : GoStringReader)
    (hpos : 0 < r.index) (hle : r.index ≤ (r.data.length : Int)) :
    stringReaderUnreadByte r =
      (true, { r with index := r.index - 1, prevRuneSize := 0 }) := by
  have hnotle : ¬ r.index ≤ 0 := by omega
  have hnotgt : ¬ r.index > (r.data.length : Int) := by omega
  unfold stringReaderUnreadByte
  simp [hnotle, hnotgt]

theorem stringReaderUnreadByte_oversized (r : GoStringReader)
    (hpos : 0 < r.index) (hgt : r.index > (r.data.length : Int))
    (hlen : 0 < r.data.length) :
    stringReaderUnreadByte r =
      (true, { r with index := (r.data.length : Int) - 1, prevRuneSize := 0 }) := by
  have hnotle : ¬ r.index ≤ 0 := by omega
  have hne : r.data ≠ [] := by
    intro hd
    rw [hd] at hlen
    simp at hlen
  unfold stringReaderUnreadByte
  simp [hnotle, hgt, hne]

/-- Oversized unread on an empty reader clamps to zero and reports false
instead of decrementing to `-1`. -/
theorem stringReaderUnreadByte_oversized_empty (index : Int) (h : 0 < index) :
    (stringReaderUnreadByte { data := [], index := index, prevRuneSize := 0 }).1 = false ∧
    (stringReaderUnreadByte { data := [], index := index, prevRuneSize := 0 }).2.index = 0 := by
  have hnotle : ¬ index ≤ (0 : Int) := by omega
  unfold stringReaderUnreadByte
  simp [hnotle, h]

theorem stringReaderUnreadByte_after_readByte (r : GoStringReader)
    (h0 : 0 ≤ r.index) (hlt : r.index < (r.data.length : Int)) :
    (stringReaderUnreadByte (stringReaderReadByte r).2).1 = true ∧
    (stringReaderUnreadByte (stringReaderReadByte r).2).2.index = r.index ∧
    (stringReaderUnreadByte (stringReaderReadByte r).2).2.prevRuneSize = 0 := by
  have hv := stringReaderReadByte_valid r h0 hlt
  have hstate : (stringReaderReadByte r).2 =
      { r with index := r.index + 1, prevRuneSize := 0 } := hv.2
  rw [hstate]
  have hpos : 0 < r.index + 1 := by omega
  have hle : r.index + 1 ≤ (r.data.length : Int) := by omega
  have hu := stringReaderUnreadByte_within
    { r with index := r.index + 1, prevRuneSize := 0 } hpos hle
  rw [hu]
  simp

def stringReaderUnreadRune (r : GoStringReader) : Bool × GoStringReader :=
  if r.prevRuneSize ≤ 0 ∨ r.index < r.prevRuneSize then (false, r)
  else (true, { r with index := r.index - r.prevRuneSize, prevRuneSize := 0 })

theorem stringReaderUnreadRune_noPrev (r : GoStringReader)
    (h : r.prevRuneSize ≤ 0) :
    stringReaderUnreadRune r = (false, r) := by
  simp [stringReaderUnreadRune, h]

theorem stringReaderUnreadRune_tooShort (r : GoStringReader)
    (hpos : 0 < r.prevRuneSize) (hshort : r.index < r.prevRuneSize) :
    stringReaderUnreadRune r = (false, r) := by
  simp [stringReaderUnreadRune, hpos, hshort]

theorem stringReaderUnreadRune_success (r : GoStringReader)
    (hpos : 0 < r.prevRuneSize) (hle : r.prevRuneSize ≤ r.index) :
    stringReaderUnreadRune r =
      (true, { r with index := r.index - r.prevRuneSize, prevRuneSize := 0 }) := by
  have hnotshort : ¬ r.index < r.prevRuneSize := by omega
  have hnotle : ¬ r.prevRuneSize ≤ 0 := by omega
  unfold stringReaderUnreadRune
  simp [hnotle, hnotshort]

theorem stringReaderUnreadRune_after_readRune (r : GoStringReader)
    (h0 : 0 ≤ r.index) (hlt : r.index < (r.data.length : Int)) :
    (stringReaderUnreadRune (stringReaderReadRune r).2).1 = true ∧
    (stringReaderUnreadRune (stringReaderReadRune r).2).2.index = r.index ∧
    (stringReaderUnreadRune (stringReaderReadRune r).2).2.prevRuneSize = 0 := by
  have hv := stringReaderReadRune_valid r h0 hlt
  have hstate : (stringReaderReadRune r).2 =
      { r with index := r.index + 1, prevRuneSize := 1 } := hv.2
  rw [hstate]
  have hpos : 0 < ({ r with index := r.index + 1, prevRuneSize := 1 } : GoStringReader).prevRuneSize := by simp
  have hle : ({ r with index := r.index + 1, prevRuneSize := 1 } : GoStringReader).prevRuneSize ≤
      ({ r with index := r.index + 1, prevRuneSize := 1 } : GoStringReader).index := by simp; omega
  have hu := stringReaderUnreadRune_success _ hpos hle
  rw [hu]
  simp

inductive StringSeekResult
  | ok (pos : Int)
  | negative
  deriving DecidableEq

def stringReaderSeek (r : GoStringReader) (offset whence : Int) :
    StringSeekResult × GoStringReader :=
  let target := if whence = 1 then r.index + offset
    else if whence = 2 then (r.data.length : Int) + offset else offset
  if target < 0 then (.negative, r)
  else (.ok target, { r with index := target, prevRuneSize := 0 })

theorem stringReaderSeek_start (r : GoStringReader) (offset : Int) (h : 0 ≤ offset) :
    stringReaderSeek r offset 0 =
      (.ok offset, { r with index := offset, prevRuneSize := 0 }) := by
  unfold stringReaderSeek
  have hw0 : (0 : Int) ≠ 1 := by decide
  have hw2 : (0 : Int) ≠ 2 := by decide
  have hnotneg : ¬ offset < 0 := by omega
  simp [hw0, hw2, hnotneg]

theorem stringReaderSeek_startNeg (r : GoStringReader) (offset : Int) (h : offset < 0) :
    stringReaderSeek r offset 0 = (.negative, r) := by
  unfold stringReaderSeek
  have hw0 : (0 : Int) ≠ 1 := by decide
  have hw2 : (0 : Int) ≠ 2 := by decide
  simp [hw0, hw2, h]

theorem stringReaderSeek_current (r : GoStringReader) (offset : Int)
    (h : 0 ≤ r.index + offset) :
    stringReaderSeek r offset 1 =
      (.ok (r.index + offset), { r with index := r.index + offset, prevRuneSize := 0 }) := by
  unfold stringReaderSeek
  have hw1 : (1 : Int) = 1 := rfl
  have hnotneg : ¬ r.index + offset < 0 := by omega
  simp [hw1, hnotneg]

theorem stringReaderSeek_end (r : GoStringReader) (offset : Int)
    (h : 0 ≤ (r.data.length : Int) + offset) :
    stringReaderSeek r offset 2 =
      (.ok ((r.data.length : Int) + offset),
       { r with index := (r.data.length : Int) + offset, prevRuneSize := 0 }) := by
  unfold stringReaderSeek
  have hw1 : (2 : Int) ≠ 1 := by decide
  have hw2 : (2 : Int) = 2 := rfl
  have hnotneg : ¬ (r.data.length : Int) + offset < 0 := by omega
  simp [hw1, hw2, hnotneg]

theorem stringReaderSeek_negative (r : GoStringReader) (offset whence : Int)
    (h : (if whence = 1 then r.index + offset
      else if whence = 2 then (r.data.length : Int) + offset else offset) < 0) :
    stringReaderSeek r offset whence = (.negative, r) := by
  unfold stringReaderSeek
  simp [h]

theorem stringReaderSeek_otherWhence (r : GoStringReader) (offset whence : Int)
    (hw1 : whence ≠ 1) (hw2 : whence ≠ 2) (h : 0 ≤ offset) :
    stringReaderSeek r offset whence =
      (.ok offset, { r with index := offset, prevRuneSize := 0 }) := by
  unfold stringReaderSeek
  have hnotneg : ¬ offset < 0 := by omega
  simp [hw1, hw2, hnotneg]

def stringReaderReset (r : GoStringReader) (s : List Nat) : GoStringReader :=
  { data := s, index := 0, prevRuneSize := 0 }

theorem stringReaderReset_state (r : GoStringReader) (s : List Nat) :
    (stringReaderReset r s).data = s ∧
    (stringReaderReset r s).index = 0 ∧
    (stringReaderReset r s).prevRuneSize = 0 := by
  simp [stringReaderReset]

def stringReaderWriteTo (r : GoStringReader) : List Nat × GoStringReader :=
  stringReaderRead r (stringReaderLen r)

theorem stringReaderWriteTo_within (r : GoStringReader)
    (h0 : 0 ≤ r.index) (hlt : r.index < (r.data.length : Int)) :
    (stringReaderWriteTo r).1 =
      listSliceInt r.data r.index ((r.data.length : Int) - r.index) ∧
    (stringReaderWriteTo r).2.index = (r.data.length : Int) ∧
    (stringReaderWriteTo r).2.prevRuneSize = 0 := by
  have hle : r.index ≤ (r.data.length : Int) := by omega
  have hpos : 0 < stringReaderLen r := by
    rw [stringReaderLen_eq r hle]; omega
  have hfit : r.index + stringReaderLen r ≤ (r.data.length : Int) := by
    rw [stringReaderLen_eq r hle]; omega
  have hr := stringReaderRead_within r (stringReaderLen r) hpos h0 hfit
  unfold stringReaderWriteTo
  rw [hr, stringReaderLen_eq r hle]
  have hidx : r.index + ((r.data.length : Int) - r.index) = (r.data.length : Int) := by omega
  rw [hidx]
  simp

theorem stringReaderWriteTo_atEnd (r : GoStringReader)
    (h : (r.data.length : Int) ≤ r.index) :
    stringReaderWriteTo r = ([], r) := by
  unfold stringReaderWriteTo
  exact stringReaderRead_atEnd r (stringReaderLen r) h

/-! ### Replacer and Builder/case-mapping helpers -/

/-- `gostrings_new_replacer` / `gostrings_replacer_write_string`: first
matching non-empty old string wins; empty old strings are skipped; the last
odd pair without a replacement is ignored. -/
def findReplacement (pairs : List (List Nat)) (input : List Nat) :
    Option (Nat × List Nat) :=
  match pairs with
  | [] => none
  | _ :: [] => none
  | old :: new :: rest =>
      if decide (0 < old.length) && startsWithL old input then
        some (old.length, new)
      else findReplacement rest input

def replaceAux (pairs : List (List Nat)) : Nat → List Nat → List Nat
  | 0, _ => []
  | f + 1, [] => []
  | f + 1, s =>
      match findReplacement pairs s with
      | some (k, new) => new ++ replaceAux pairs f (s.drop k)
      | none =>
          match s with
          | [] => []
          | c :: cs => c :: replaceAux pairs f cs

def replacerReplace (pairs : List (List Nat)) (s : List Nat) : List Nat :=
  replaceAux pairs s.length s

theorem startsWithL_nil_right_iff (pre : List Nat) :
    startsWithL pre [] = true ↔ pre = [] := by
  rw [startsWithL_iff]
  constructor
  · rintro ⟨rest, h⟩
    have hlen := congrArg List.length h
    simp only [List.length_nil, List.length_append] at hlen
    have hpre : pre.length = 0 := by omega
    exact List.length_eq_zero_iff.mp hpre
  · rintro rfl
    exact ⟨[], rfl⟩

theorem findReplacement_nil_input (pairs : List (List Nat)) :
    findReplacement pairs [] = none := by
  suffices h : ∀ n (ps : List (List Nat)), ps.length ≤ n →
      findReplacement ps [] = none from h pairs.length pairs (Nat.le_refl _)
  intro n
  induction n with
  | zero =>
    intro ps hlen
    cases ps with
    | nil => rfl
    | cons old rest => simp at hlen
  | succ n ih =>
    intro ps hlen
    cases ps with
    | nil => rfl
    | cons old rest =>
      cases rest with
      | nil => rfl
      | cons new tail =>
        unfold findReplacement
        by_cases hc : (decide (0 < old.length) && startsWithL old []) = true
        · exfalso
          have h1 := (Bool.and_eq_true _ _).mp hc
          have hlen' : 0 < old.length := of_decide_eq_true h1.1
          have hnil := (startsWithL_nil_right_iff old).mp h1.2
          rw [hnil] at hlen'
          simp at hlen'
        · have hf : (decide (0 < old.length) && startsWithL old []) = false := by
            cases hb : (decide (0 < old.length) && startsWithL old []) <;> simp_all
          simp [hf]
          apply ih tail
          simp at hlen
          omega

theorem findReplacement_head_match (old new input : List Nat)
    (rest : List (List Nat))
    (hpos : 0 < old.length) (hsw : startsWithL old input = true) :
    findReplacement (old :: new :: rest) input = some (old.length, new) := by
  unfold findReplacement
  have hcond : (decide (0 < old.length) && startsWithL old input) = true := by
    simp [hpos, hsw]
  simp [hcond]

theorem findReplacement_head_skip (old new input : List Nat)
    (rest : List (List Nat))
    (hnot : ¬ (0 < old.length ∧ startsWithL old input = true)) :
    findReplacement (old :: new :: rest) input = findReplacement rest input := by
  have hstep : findReplacement (old :: new :: rest) input =
      if (decide (0 < old.length) && startsWithL old input) then
        some (old.length, new) else findReplacement rest input := rfl
  rw [hstep]
  have hf : (decide (0 < old.length) && startsWithL old input) = false := by
    cases hb : (decide (0 < old.length) && startsWithL old input)
    · rfl
    · exfalso
      have h1 := (Bool.and_eq_true _ _).mp hb
      exact hnot ⟨of_decide_eq_true h1.1, h1.2⟩
  simp [hf]

theorem replaceAux_nil_pairs (f : Nat) (s : List Nat) :
    replaceAux [] f s = s.take f := by
  induction f generalizing s with
  | zero => simp [replaceAux]
  | succ f ih =>
    cases s with
    | nil => simp [replaceAux]
    | cons c cs => simp [replaceAux, findReplacement, ih]

theorem replaceAux_empty_old_pair (new : List Nat) (f : Nat) (s : List Nat) :
    replaceAux ([] :: new :: []) f s = s.take f := by
  induction f generalizing s with
  | zero => simp [replaceAux]
  | succ f ih =>
    cases s with
    | nil => simp [replaceAux]
    | cons c cs =>
      have hfind : findReplacement ([] :: new :: []) (c :: cs) = none := rfl
      simp [replaceAux, hfind, ih]

theorem replaceAux_match_head (old new input : List Nat)
    (rest : List (List Nat)) (f : Nat)
    (hpos : 0 < old.length) (hsw : startsWithL old input = true) :
    replaceAux (old :: new :: rest) (f + 1) input =
      new ++ replaceAux (old :: new :: rest) f (input.drop old.length) := by
  cases input with
  | nil =>
    have hnil := (startsWithL_nil_right_iff old).mp hsw
    rw [hnil] at hpos
    simp at hpos
  | cons c cs =>
    have hfind := findReplacement_head_match old new (c :: cs) rest hpos hsw
    simp [replaceAux, hfind]

theorem replacerReplace_nil_pairs (s : List Nat) :
    replacerReplace [] s = s := by
  unfold replacerReplace
  rw [replaceAux_nil_pairs]
  simp

theorem replacerReplace_nil_input (pairs : List (List Nat)) :
    replacerReplace pairs [] = [] := rfl

theorem replacerReplace_empty_old (new s : List Nat) :
    replacerReplace ([] :: new :: []) s = s := by
  unfold replacerReplace
  rw [replaceAux_empty_old_pair]
  simp

theorem replacerReplace_examples :
    replacerReplace [[97, 98], [88]] [97, 97, 98] = [97, 88] ∧
    replacerReplace [[97, 97], [98]] [97, 97, 97] = [98, 97] ∧
    replacerReplace [[97], [120], [97, 98], [121]] [97, 98, 97] = [120, 98, 120] ∧
    replacerReplace [[], [120]] [97, 98] = [97, 98] ∧
    replacerReplace [[97], [120], [98]] [97, 98] = [120, 98] := by
  decide

def mapSpecialL (f : Nat → Nat) (s : List Nat) : List Nat :=
  s.map f

theorem mapSpecialL_length (f : Nat → Nat) (s : List Nat) :
    (mapSpecialL f s).length = s.length := by
  simp [mapSpecialL]

theorem mapSpecialL_id (s : List Nat) :
    mapSpecialL (fun x => x) s = s := by
  simp [mapSpecialL]

theorem mapSpecialL_comp (f g : Nat → Nat) (s : List Nat) :
    mapSpecialL f (mapSpecialL g s) = mapSpecialL (fun x => f (g x)) s := by
  simp [mapSpecialL, List.map_map]

/-- `gostrings_map_special` selecting upper (0), lower (1), or title (other)
mapping callbacks per code unit. -/
def mapSpecialWhich (which : Int) (upper lower title : Nat → Nat)
    (s : List Nat) : List Nat :=
  s.map (if which = 0 then upper else if which = 1 then lower else title)

theorem mapSpecialWhich_zero (upper lower title : Nat → Nat) (s : List Nat) :
    mapSpecialWhich 0 upper lower title s = s.map upper := by
  simp [mapSpecialWhich]

theorem mapSpecialWhich_one (upper lower title : Nat → Nat) (s : List Nat) :
    mapSpecialWhich 1 upper lower title s = s.map lower := by
  simp [mapSpecialWhich]

theorem mapSpecialWhich_other (which : Int) (upper lower title : Nat → Nat)
    (s : List Nat) (h0 : which ≠ 0) (h1 : which ≠ 1) :
    mapSpecialWhich which upper lower title s = s.map title := by
  simp [mapSpecialWhich, h0, h1]

theorem mapSpecialWhich_length (which : Int) (upper lower title : Nat → Nat)
    (s : List Nat) :
    (mapSpecialWhich which upper lower title s).length = s.length := by
  simp [mapSpecialWhich]

/-- Builder append-returning-length model (`gostrings_builder_write_string`,
`gostrings_builder_write` success path). -/
def builderWriteStringModel (sb s : List Nat) : List Nat × Int :=
  (sb ++ s, Int.ofNat s.length)

theorem builderWriteStringModel_fst (sb s : List Nat) :
    (builderWriteStringModel sb s).1 = sb ++ s := rfl

theorem builderWriteStringModel_snd (sb s : List Nat) :
    (builderWriteStringModel sb s).2 = Int.ofNat s.length := rfl

theorem builderWriteStringModel_length (sb s : List Nat) :
    (builderWriteStringModel sb s).1.length = sb.length + s.length := by
  simp [builderWriteStringModel]

theorem builderWriteStringModel_nil_right (sb : List Nat) :
    builderWriteStringModel sb [] = (sb, 0) := by
  simp [builderWriteStringModel]

/-- `gostrings_builder_write_byte` appends one code unit. -/
def builderWriteByteModel (sb : List Nat) (v : Nat) : List Nat :=
  sb ++ [v]

theorem builderWriteByteModel_length (sb : List Nat) (v : Nat) :
    (builderWriteByteModel sb v).length = sb.length + 1 := by
  simp [builderWriteByteModel]

theorem builderWriteByteModel_snoc (sb : List Nat) (v : Nat) :
    (builderWriteByteModel sb v).getLast? = some v := by
  simp [builderWriteByteModel]

-- Byte-accurate UTF-8 reader corrections applied in gostrings.x:
-- continuation bytes satisfy (b & 192) == 128; a read ending inside a
-- multi-byte scalar clamps backwards to the scalar boundary.

/-- Walk an end offset backwards over UTF-8 continuation bytes (top two bits
10), bounded by fuel, never moving past the slice start. -/
def utf8BoundaryGo (data : List Nat) (start : Nat) : Nat → Nat → Nat
  | 0, e => e
  | fuel + 1, e =>
      if start < e ∧ e < data.length ∧ (data.getD e 0 &&& 192) = 128 then
        utf8BoundaryGo data start fuel (e - 1)
      else e

def utf8BoundaryBack (data : List Nat) (start stop : Nat) : Nat :=
  utf8BoundaryGo data start (stop + 1) stop

theorem utf8BoundaryGo_le (data : List Nat) (start : Nat) :
    ∀ (fuel e : Nat), utf8BoundaryGo data start fuel e ≤ e
  | 0, e => by simp [utf8BoundaryGo]
  | fuel + 1, e => by
      have hrec : utf8BoundaryGo data start (fuel + 1) e =
          (if start < e ∧ e < data.length ∧ (data.getD e 0 &&& 192) = 128 then
            utf8BoundaryGo data start fuel (e - 1) else e) := rfl
      rw [hrec]
      split
      · rename_i hc
        have ih := utf8BoundaryGo_le data start fuel (e - 1)
        omega
      · simp

theorem utf8BoundaryBack_le (data : List Nat) (start stop : Nat) :
    utf8BoundaryBack data start stop ≤ stop :=
  utf8BoundaryGo_le data start (stop + 1) stop

theorem utf8BoundaryGo_start (data : List Nat) (start : Nat) :
    ∀ (fuel : Nat), utf8BoundaryGo data start fuel start = start
  | 0 => by simp [utf8BoundaryGo]
  | fuel + 1 => by
      have hrec : utf8BoundaryGo data start (fuel + 1) start =
          (if start < start ∧ start < data.length ∧ (data.getD start 0 &&& 192) = 128 then
            utf8BoundaryGo data start fuel (start - 1) else start) := rfl
      rw [hrec]
      have hnot : ¬ (start < start ∧ start < data.length ∧ (data.getD start 0 &&& 192) = 128) := by
        omega
      simp [hnot]

theorem utf8BoundaryBack_start (data : List Nat) (start : Nat) :
    utf8BoundaryBack data start start = start :=
  utf8BoundaryGo_start data start (start + 1)

theorem utf8BoundaryGo_stops_at_boundary_or_stop (data : List Nat) (start : Nat) :
    ∀ (fuel e : Nat) (r : Nat), utf8BoundaryGo data start fuel e = r →
      start ≤ e → start ≤ r ∧ r ≤ e
  | 0, e, r, h, he => by
      simp [utf8BoundaryGo] at h
      subst h
      exact ⟨he, Nat.le_refl e⟩
  | fuel + 1, e, r, h, he => by
      have hrec : utf8BoundaryGo data start (fuel + 1) e =
          (if start < e ∧ e < data.length ∧ (data.getD e 0 &&& 192) = 128 then
            utf8BoundaryGo data start fuel (e - 1) else e) := rfl
      rw [hrec] at h
      split at h
      · rename_i hc
        have ih := utf8BoundaryGo_stops_at_boundary_or_stop data start fuel (e - 1) r h (by omega)
        omega
      · rename_i hc
        subst h
        exact ⟨he, Nat.le_refl e⟩

theorem utf8BoundaryBack_ge_start (data : List Nat) (start stop : Nat)
    (h : start ≤ stop) : start ≤ utf8BoundaryBack data start stop :=
  (utf8BoundaryGo_stops_at_boundary_or_stop data start (stop + 1) stop
    (utf8BoundaryBack data start stop) rfl h).1

/-- Byte-accurate ReadByte over a UTF-8 scalar list: a scalar < 128 yields one
byte; otherwise the leading UTF-8 byte is derived from the scalar. -/
def utf8LeadByte (code : Nat) : Nat :=
  if code < 128 then code
  else if code < 2048 then 192 + (code / 64)
  else if code < 65536 then 224 + (code / 4096)
  else 240 + (code / 262144)

theorem utf8LeadByte_ascii (code : Nat) (h : code < 128) :
    utf8LeadByte code = code := by simp [utf8LeadByte, h]

theorem utf8LeadByte_two (code : Nat) (h1 : 128 ≤ code) (h2 : code < 2048) :
    utf8LeadByte code = 192 + code / 64 := by
  have h0 : ¬ code < 128 := by omega
  simp [utf8LeadByte, h0, h2]

theorem utf8LeadByte_two_range (code : Nat) (h1 : 128 ≤ code) (h2 : code < 2048) :
    194 ≤ utf8LeadByte code ∧ utf8LeadByte code ≤ 223 := by
  rw [utf8LeadByte_two code h1 h2]
  omega

theorem utf8LeadByte_three_range (code : Nat) (h1 : 2048 ≤ code) (h2 : code < 65536) :
    224 ≤ utf8LeadByte code ∧ utf8LeadByte code ≤ 239 := by
  have h0 : ¬ code < 128 := by omega
  have h1' : ¬ code < 2048 := by omega
  simp [utf8LeadByte, h0, h1', h2]
  omega

theorem utf8LeadByte_four_range (code : Nat) (h1 : 65536 ≤ code) (h2 : code ≤ 1114111) :
    240 ≤ utf8LeadByte code ∧ utf8LeadByte code ≤ 244 := by
  have h0 : ¬ code < 128 := by omega
  have h1' : ¬ code < 2048 := by omega
  have h2' : ¬ code < 65536 := by omega
  simp [utf8LeadByte, h0, h1', h2']
  omega

theorem utf8LeadByte_examples :
    utf8LeadByte 97 = 97 ∧ utf8LeadByte 233 = 195 ∧
    utf8LeadByte 20013 = 228 ∧ utf8LeadByte 128512 = 240 := by decide

/-- Rune decode width from a leading byte, matching Go utf8.DecodeRune rules
used by gostrings_reader_read_rune. -/
def utf8RuneWidth (first : Nat) : Nat :=
  if first < 128 then 1
  else if 194 ≤ first ∧ first ≤ 223 then 2
  else if 224 ≤ first ∧ first ≤ 239 then 3
  else if 240 ≤ first ∧ first ≤ 244 then 4
  else 1

theorem utf8RuneWidth_ascii (b : Nat) (h : b < 128) : utf8RuneWidth b = 1 := by
  simp [utf8RuneWidth, h]

theorem utf8RuneWidth_continuation (b : Nat) (h : 128 ≤ b ∧ b ≤ 191) :
    utf8RuneWidth b = 1 := by
  unfold utf8RuneWidth
  have h1 : ¬ b < 128 := by omega
  have h2 : ¬ (194 ≤ b ∧ b ≤ 223) := by omega
  have h3 : ¬ (224 ≤ b ∧ b ≤ 239) := by omega
  have h4 : ¬ (240 ≤ b ∧ b ≤ 244) := by omega
  simp [h1, h2, h3, h4]

theorem utf8RuneWidth_two (b : Nat) (h1 : 194 ≤ b) (h2 : b ≤ 223) :
    utf8RuneWidth b = 2 := by
  unfold utf8RuneWidth
  have h0 : ¬ b < 128 := by omega
  simp [h0, h1, h2]

theorem utf8RuneWidth_three (b : Nat) (h1 : 224 ≤ b) (h2 : b ≤ 239) :
    utf8RuneWidth b = 3 := by
  unfold utf8RuneWidth
  have h0 : ¬ b < 128 := by omega
  have h1' : ¬ (194 ≤ b ∧ b ≤ 223) := by omega
  simp [h0, h1', h1, h2]

theorem utf8RuneWidth_four (b : Nat) (h1 : 240 ≤ b) (h2 : b ≤ 244) :
    utf8RuneWidth b = 4 := by
  unfold utf8RuneWidth
  have h0 : ¬ b < 128 := by omega
  have h1' : ¬ (194 ≤ b ∧ b ≤ 223) := by omega
  have h2' : ¬ (224 ≤ b ∧ b ≤ 239) := by omega
  simp [h0, h1', h2', h1, h2]

theorem utf8RuneWidth_one_bound (b : Nat) (h : ¬ b < 128)
    (h1 : ¬ (194 ≤ b ∧ b ≤ 223)) (h2 : ¬ (224 ≤ b ∧ b ≤ 239))
    (h3 : ¬ (240 ≤ b ∧ b ≤ 244)) : utf8RuneWidth b = 1 := by
  unfold utf8RuneWidth
  simp [h, h1, h2, h3]

end GoStrings

/-! ## Go `bytes` Buffer helpers (`compat-go/gobytesx.x`) -/

namespace GoBytesX

/-- One doubling round of `gobytesx_buffer_ensure` (fuel-bounded model). -/
def doubleUntil (fuel cap needed : Nat) : Nat :=
  match fuel with
  | 0 => cap
  | k + 1 => if cap < needed then doubleUntil k (cap * 2) needed else cap

theorem doubleUntil_ge_cap (fuel cap needed : Nat) :
    cap ≤ doubleUntil fuel cap needed := by
  induction fuel generalizing cap with
  | zero => simp [doubleUntil]
  | succ k ih =>
    unfold doubleUntil
    by_cases h : cap < needed
    · simp only [h, if_true]
      have hstep : cap ≤ cap * 2 := by omega
      exact Nat.le_trans hstep (ih (cap * 2))
    · simp [h]

theorem doubleUntil_ge (fuel cap needed : Nat)
    (h : needed ≤ cap * 2 ^ fuel) :
    needed ≤ doubleUntil fuel cap needed := by
  induction fuel generalizing cap with
  | zero =>
    simp [doubleUntil] at h ⊢
    exact h
  | succ k ih =>
    unfold doubleUntil
    by_cases hlt : cap < needed
    · simp only [hlt, if_true]
      apply ih
      have hp : cap * 2 ^ (k + 1) = (cap * 2) * 2 ^ k := by
        rw [Nat.pow_succ]
        ac_rfl
      rw [hp] at h
      exact h
    · simp [hlt]
      omega

theorem two_pow_ge_self (n : Nat) : n ≤ 2 ^ n := by
  induction n with
  | zero => simp
  | succ k ih =>
    have hpos : 1 ≤ 2 ^ k := by
      clear ih
      induction k with
      | zero => simp
      | succ j ihj => rw [Nat.pow_succ]; omega
    calc
      k + 1 ≤ 2 ^ k + 1 := by omega
      _ ≤ 2 ^ k + 2 ^ k := by omega
      _ = 2 ^ (k + 1) := by
        rw [Nat.pow_succ]
        omega

/-- `gobytesx_buffer_ensure` capacity growth rule (Nat capacities). -/
def ensureCapNat (capacity needed : Nat) : Nat :=
  if needed ≤ capacity then capacity
  else
    let base := if capacity < 64 then 64 else capacity
    doubleUntil needed base needed

theorem ensureCapNat_no_growth (capacity needed : Nat) (h : needed ≤ capacity) :
    ensureCapNat capacity needed = capacity := by
  simp [ensureCapNat, h]

theorem ensureCapNat_ge_capacity (capacity needed : Nat) :
    capacity ≤ ensureCapNat capacity needed := by
  unfold ensureCapNat
  by_cases h : needed ≤ capacity
  · simp [h]
  · simp only [h, if_false]
    have hbase : capacity ≤ (if capacity < 64 then 64 else capacity) := by
      split <;> omega
    exact Nat.le_trans hbase (doubleUntil_ge_cap needed _ needed)

theorem ensureCapNat_ge_needed (capacity needed : Nat) :
    needed ≤ ensureCapNat capacity needed := by
  unfold ensureCapNat
  by_cases h : needed ≤ capacity
  · simp [h]
  · simp only [h, if_false]
    have hbase1 : 1 ≤ (if capacity < 64 then 64 else capacity) := by
      split <;> omega
    have hbound1 : 2 ^ needed ≤
        (if capacity < 64 then 64 else capacity) * 2 ^ needed := by
      have hm := Nat.mul_le_mul_right (2 ^ needed) hbase1
      simpa using hm
    have hbound2 : needed ≤
        (if capacity < 64 then 64 else capacity) * 2 ^ needed :=
      Nat.le_trans (two_pow_ge_self needed) hbound1
    exact doubleUntil_ge needed _ needed hbound2

theorem ensureCapNat_idempotent (capacity needed : Nat) :
    ensureCapNat (ensureCapNat capacity needed) needed =
      ensureCapNat capacity needed := by
  by_cases h : needed ≤ capacity
  · simp [ensureCapNat, h]
  · have hle : needed ≤ doubleUntil needed
        (if capacity < 64 then 64 else capacity) needed := by
      have hh := ensureCapNat_ge_needed capacity needed
      unfold ensureCapNat at hh
      simpa [h] using hh
    have hright : ensureCapNat capacity needed =
        doubleUntil needed (if capacity < 64 then 64 else capacity) needed := by
      unfold ensureCapNat
      simp [h]
    rw [hright]
    unfold ensureCapNat
    simp [hle]

theorem ensureCapNat_growth_atLeast64 (capacity needed : Nat)
    (h : capacity < needed) :
    64 ≤ ensureCapNat capacity needed := by
  have hnot : ¬ needed ≤ capacity := by omega
  unfold ensureCapNat
  simp only [hnot, if_false]
  by_cases hc : capacity < 64
  · simp only [hc, if_true]
    have hbase : 64 ≤ 64 := by omega
    exact Nat.le_trans hbase (doubleUntil_ge_cap needed 64 needed)
  · simp only [hc, if_false]
    have hge64 : 64 ≤ capacity := by omega
    exact Nat.le_trans hge64 (doubleUntil_ge_cap needed capacity needed)

theorem ensureCapNat_examples :
    ensureCapNat 0 10 = 64 ∧ ensureCapNat 0 100 = 128 ∧
    ensureCapNat 128 100 = 128 ∧ ensureCapNat 100 200 = 200 ∧
    ensureCapNat 65 100 = 130 := by
  decide

structure GoBytesBuffer where
  data : List Nat
  off : Nat
  capacity : Nat
  lastOp : Nat
  lastRuneSize : Nat
  deriving DecidableEq, Repr

def sliceNat (l : List Nat) (start take : Nat) : List Nat :=
  (l.drop start).take take

theorem list_take_length_le (l : List Nat) (n : Nat) : (l.take n).length ≤ n := by
  rw [List.length_take]
  exact Nat.min_le_left _ _

def bufferLen (b : GoBytesBuffer) : Nat :=
  b.data.length - b.off

theorem bufferLen_zero_of_ge (b : GoBytesBuffer) (h : b.data.length ≤ b.off) :
    bufferLen b = 0 := by
  unfold bufferLen
  omega

theorem bufferLen_eq (b : GoBytesBuffer) (h : b.off ≤ b.data.length) :
    bufferLen b = b.data.length - b.off := rfl

def bufferCap (b : GoBytesBuffer) : Nat := b.capacity

def bufferAvailable (b : GoBytesBuffer) : Nat :=
  if b.capacity < b.data.length then 0 else b.capacity - b.data.length

theorem bufferAvailable_eq (b : GoBytesBuffer) (h : b.data.length ≤ b.capacity) :
    bufferAvailable b = b.capacity - b.data.length := by
  unfold bufferAvailable
  have hnot : ¬ b.capacity < b.data.length := by omega
  simp [hnot]

theorem bufferAvailable_zero (b : GoBytesBuffer) (h : b.capacity ≤ b.data.length) :
    bufferAvailable b = 0 := by
  unfold bufferAvailable
  by_cases hlt : b.capacity < b.data.length
  · simp [hlt]
  · have heq : b.capacity = b.data.length := by omega
    simp [hlt, heq]

theorem bufferAvailable_le_capacity (b : GoBytesBuffer) :
    bufferAvailable b ≤ b.capacity := by
  unfold bufferAvailable
  split <;> omega

def bufferEnsure (b : GoBytesBuffer) (needed : Nat) : GoBytesBuffer :=
  { b with capacity := ensureCapNat b.capacity needed }

theorem bufferEnsure_capacity (b : GoBytesBuffer) (needed : Nat) :
    (bufferEnsure b needed).capacity = ensureCapNat b.capacity needed := rfl

theorem bufferEnsure_ge_capacity (b : GoBytesBuffer) (needed : Nat) :
    b.capacity ≤ (bufferEnsure b needed).capacity :=
  ensureCapNat_ge_capacity b.capacity needed

theorem bufferEnsure_ge_needed (b : GoBytesBuffer) (needed : Nat) :
    needed ≤ (bufferEnsure b needed).capacity :=
  ensureCapNat_ge_needed b.capacity needed

theorem bufferEnsure_data_off (b : GoBytesBuffer) (needed : Nat) :
    (bufferEnsure b needed).data = b.data ∧
    (bufferEnsure b needed).off = b.off ∧
    (bufferEnsure b needed).lastOp = b.lastOp ∧
    (bufferEnsure b needed).lastRuneSize = b.lastRuneSize := by
  simp [bufferEnsure]

theorem bufferEnsure_idempotent (b : GoBytesBuffer) (needed : Nat) :
    bufferEnsure (bufferEnsure b needed) needed = bufferEnsure b needed := by
  unfold bufferEnsure
  simp only [ensureCapNat_idempotent]

def bufferGrow (b : GoBytesBuffer) (n : Nat) : GoBytesBuffer :=
  bufferEnsure b (b.data.length + n)

theorem bufferGrow_capacity_ge (b : GoBytesBuffer) (n : Nat) :
    b.data.length + n ≤ (bufferGrow b n).capacity :=
  bufferEnsure_ge_needed b (b.data.length + n)

theorem bufferGrow_data (b : GoBytesBuffer) (n : Nat) :
    (bufferGrow b n).data = b.data := rfl

def bufferReset (b : GoBytesBuffer) : GoBytesBuffer :=
  { b with data := [], off := 0, lastOp := 0, lastRuneSize := 0 }

theorem bufferReset_fields (b : GoBytesBuffer) :
    (bufferReset b).data = [] ∧ (bufferReset b).off = 0 ∧
    (bufferReset b).lastOp = 0 ∧ (bufferReset b).lastRuneSize = 0 := by
  simp [bufferReset]

theorem bufferReset_capacity (b : GoBytesBuffer) :
    (bufferReset b).capacity = b.capacity := rfl

theorem bufferReset_available (b : GoBytesBuffer) :
    bufferAvailable (bufferReset b) = b.capacity := by
  simp [bufferAvailable, bufferReset]

def bufferReadNat (b : GoBytesBuffer) (count : Nat) : List Nat × GoBytesBuffer :=
  if count > bufferLen b then
    (sliceNat b.data b.off (bufferLen b),
     { b with off := b.off + bufferLen b, lastOp := 1, lastRuneSize := 0 })
  else
    (sliceNat b.data b.off count,
     { b with off := b.off + count, lastOp := 1, lastRuneSize := 0 })

def bufferRead (b : GoBytesBuffer) (count : Int) : List Nat × GoBytesBuffer :=
  if count ≤ 0 then ([], b) else bufferReadNat b count.toNat

theorem bufferRead_nonpositive (b : GoBytesBuffer) (count : Int)
    (h : count ≤ 0) :
    bufferRead b count = ([], b) := by
  simp [bufferRead, h]

theorem bufferRead_positive (b : GoBytesBuffer) (count : Int)
    (h : 0 < count) :
    bufferRead b count = bufferReadNat b count.toNat := by
  unfold bufferRead
  have hnot : ¬ count ≤ 0 := by omega
  simp [hnot]

theorem bufferReadNat_atEnd (b : GoBytesBuffer) (count : Nat)
    (h : b.data.length ≤ b.off) (hcount : 0 < count) :
    bufferReadNat b count =
      ([], { b with off := b.off, lastOp := 1, lastRuneSize := 0 }) := by
  unfold bufferReadNat
  have hlen : bufferLen b = 0 := bufferLen_zero_of_ge b h
  have hgt : count > bufferLen b := by omega
  rw [if_pos hgt, hlen]
  simp [sliceNat]

theorem bufferReadNat_within (b : GoBytesBuffer) (count : Nat)
    (hcount : 0 < count) (hoff : b.off ≤ b.data.length)
    (hfit : count ≤ b.data.length - b.off) :
    bufferReadNat b count =
      (sliceNat b.data b.off count,
       { b with off := b.off + count, lastOp := 1, lastRuneSize := 0 }) := by
  unfold bufferReadNat
  have hnotgt : ¬ count > bufferLen b := by
    unfold bufferLen
    omega
  simp [hnotgt]

theorem bufferReadNat_clamped (b : GoBytesBuffer) (count : Nat)
    (hcount : 0 < count) (hoff : b.off < b.data.length)
    (hbig : count > b.data.length - b.off) :
    bufferReadNat b count =
      (sliceNat b.data b.off (b.data.length - b.off),
       { b with off := b.data.length, lastOp := 1, lastRuneSize := 0 }) := by
  unfold bufferReadNat
  have hgt : count > bufferLen b := by unfold bufferLen; exact hbig
  simp only [hgt, if_true]
  unfold bufferLen
  have hidx : b.off + (b.data.length - b.off) = b.data.length := by omega
  rw [hidx]

theorem bufferReadNat_length_le (b : GoBytesBuffer) (count : Nat) :
    (bufferReadNat b count).1.length ≤ count ∧
    (bufferReadNat b count).1.length ≤ bufferLen b := by
  unfold bufferReadNat
  by_cases hgt : count > bufferLen b
  · simp only [hgt, if_true]
    constructor
    · have hlt := list_take_length_le (b.data.drop b.off) (bufferLen b)
      unfold sliceNat
      omega
    · have hlt := list_take_length_le (b.data.drop b.off) (bufferLen b)
      unfold sliceNat
      exact hlt
  · simp only [hgt, if_false]
    have hle : count ≤ bufferLen b := by omega
    constructor
    · exact list_take_length_le (b.data.drop b.off) count
    · have hlt := list_take_length_le (b.data.drop b.off) count
      unfold sliceNat
      exact Nat.le_trans hlt hle

theorem bufferRead_state_lastOp (b : GoBytesBuffer) (count : Int)
    (h : 0 < count) :
    (bufferRead b count).2.lastOp = 1 ∧
    (bufferRead b count).2.lastRuneSize = 0 := by
  rw [bufferRead_positive b count h]
  unfold bufferReadNat
  split <;> simp

def bufferReadAt (b : GoBytesBuffer) (offset count : Int) : List Nat :=
  if offset < 0 ∨ offset ≥ (b.data.length : Int) ∨ count ≤ 0 then []
  else if offset + count > (b.data.length : Int) then
    GoStrings.listSliceInt b.data offset ((b.data.length : Int) - offset)
  else GoStrings.listSliceInt b.data offset count

theorem bufferReadAt_nonpositive (b : GoBytesBuffer) (offset count : Int)
    (h : count ≤ 0) :
    bufferReadAt b offset count = [] := by
  unfold bufferReadAt
  by_cases hb : offset < 0 ∨ offset ≥ (b.data.length : Int) ∨ count ≤ 0
  · simp [hb]
  · exfalso; exact hb (Or.inr (Or.inr h))

theorem bufferReadAt_negative (b : GoBytesBuffer) (offset count : Int)
    (h : offset < 0) :
    bufferReadAt b offset count = [] := by
  simp [bufferReadAt, h]

theorem bufferReadAt_atEnd (b : GoBytesBuffer) (offset count : Int)
    (h : offset ≥ (b.data.length : Int)) :
    bufferReadAt b offset count = [] := by
  by_cases hneg : offset < 0
  · exact bufferReadAt_negative b offset count hneg
  · have hb : offset < 0 ∨ offset ≥ (b.data.length : Int) ∨ count ≤ 0 :=
      Or.inr (Or.inl h)
    simp [bufferReadAt, hb]

theorem bufferReadAt_within (b : GoBytesBuffer) (offset count : Int)
    (h0 : 0 ≤ offset) (hpos : 0 < count)
    (hfit : offset + count ≤ (b.data.length : Int)) :
    bufferReadAt b offset count = GoStrings.listSliceInt b.data offset count := by
  unfold bufferReadAt
  have hnotlt : ¬ offset < 0 := by omega
  have hnotge : ¬ offset ≥ (b.data.length : Int) := by omega
  have hnotpos : ¬ count ≤ 0 := by omega
  have hnotbig : ¬ offset + count > (b.data.length : Int) := by omega
  simp [hnotlt, hnotge, hnotpos, hnotbig]

theorem bufferReadAt_clamped (b : GoBytesBuffer) (offset count : Int)
    (h0 : 0 ≤ offset) (hlt : offset < (b.data.length : Int))
    (hbig : offset + count > (b.data.length : Int)) :
    bufferReadAt b offset count =
      GoStrings.listSliceInt b.data offset ((b.data.length : Int) - offset) := by
  unfold bufferReadAt
  have hnotlt : ¬ offset < 0 := by omega
  have hnotge : ¬ offset ≥ (b.data.length : Int) := by omega
  have hnotpos : ¬ count ≤ 0 := by omega
  simp [hnotlt, hnotge, hnotpos, hbig]

theorem bufferReadAt_ignores_off (b : GoBytesBuffer) (off offset count : Int) :
    bufferReadAt { b with off := off.toNat } offset count =
      bufferReadAt b offset count := rfl

def bufferBytes (b : GoBytesBuffer) : List Nat :=
  b.data.drop b.off

theorem bufferBytes_length (b : GoBytesBuffer) :
    (bufferBytes b).length = bufferLen b := by
  simp [bufferBytes, bufferLen, List.length_drop]

theorem bufferBytes_within (b : GoBytesBuffer) (h : b.off ≤ b.data.length) :
    bufferLen b = b.data.length - b.off ∧
    (bufferBytes b).length = b.data.length - b.off := by
  simp [bufferLen, bufferBytes, List.length_drop]

def bufferPeek (b : GoBytesBuffer) (n : Int) : List Nat :=
  if n ≤ 0 then []
  else
    let avail := bufferLen b
    let take := if n.toNat > avail then avail else n.toNat
    sliceNat b.data b.off take

theorem bufferPeek_nonpositive (b : GoBytesBuffer) (n : Int) (h : n ≤ 0) :
    bufferPeek b n = [] := by
  simp [bufferPeek, h]

theorem bufferPeek_atEnd (b : GoBytesBuffer) (n : Int)
    (h : b.data.length ≤ b.off) :
    bufferPeek b n = [] := by
  unfold bufferPeek
  by_cases hn : n ≤ 0
  · simp [hn]
  · have hlen : bufferLen b = 0 := bufferLen_zero_of_ge b h
    have hto : 0 < n.toNat := by
      have hpos : 0 < n := by omega
      omega
    have hgt : n.toNat > bufferLen b := by omega
    simp [hn, sliceNat, List.drop_eq_nil_of_le h, hlen, hgt]

theorem bufferPeek_within (b : GoBytesBuffer) (n : Int)
    (hpos : 0 < n) (hoff : b.off ≤ b.data.length)
    (hfit : n.toNat ≤ b.data.length - b.off) :
    bufferPeek b n = sliceNat b.data b.off n.toNat := by
  unfold bufferPeek
  have hnot : ¬ n ≤ 0 := by omega
  have hnotgt : ¬ n.toNat > bufferLen b := by
    unfold bufferLen
    omega
  simp [hnot, hnotgt]

theorem bufferPeek_ignores_lastOp (b : GoBytesBuffer) (n op sz : Nat) :
    bufferPeek { b with lastOp := op, lastRuneSize := sz } n = bufferPeek b n := rfl

def bufferTruncate (b : GoBytesBuffer) (n : Nat) : GoBytesBuffer :=
  if n < bufferLen b then { b with data := b.data.take (b.off + n) } else b

theorem bufferTruncate_noop (b : GoBytesBuffer) (n : Nat)
    (h : bufferLen b ≤ n) :
    bufferTruncate b n = b := by
  unfold bufferTruncate
  have hnot : ¬ n < bufferLen b := by omega
  simp [hnot]

theorem bufferTruncate_len (b : GoBytesBuffer) (n : Nat)
    (hoff : b.off ≤ b.data.length) (h : n < bufferLen b) :
    bufferLen (bufferTruncate b n) = n := by
  unfold bufferTruncate
  have hnotGeo : b.off + n ≤ b.data.length := by
    unfold bufferLen at h
    omega
  simp only [h, if_true]
  unfold bufferLen
  have htakeLen : (b.data.take (b.off + n)).length = b.off + n := by
    rw [List.length_take]
    omega
  simp [htakeLen]

theorem bufferTruncate_preserves_off_cap (b : GoBytesBuffer) (n : Nat) :
    (bufferTruncate b n).off = b.off ∧
    (bufferTruncate b n).capacity = b.capacity ∧
    (bufferTruncate b n).lastOp = b.lastOp ∧
    (bufferTruncate b n).lastRuneSize = b.lastRuneSize := by
  unfold bufferTruncate
  split <;> simp

def bufferWrite (b : GoBytesBuffer) (data : List Nat) : GoBytesBuffer :=
  { b with
    data := b.data ++ data,
    capacity := ensureCapNat b.capacity (b.data.length + data.length),
    lastOp := 0 }

theorem bufferWrite_data (b : GoBytesBuffer) (data : List Nat) :
    (bufferWrite b data).data = b.data ++ data := rfl

theorem bufferWrite_mem (b : GoBytesBuffer) (data : List Nat) (x : Nat) :
    x ∈ (bufferWrite b data).data ↔ x ∈ b.data ∨ x ∈ data := by
  simp [bufferWrite]

theorem bufferWrite_total_le_capacity (b : GoBytesBuffer) (data : List Nat) :
    (bufferWrite b data).data.length ≤ (bufferWrite b data).capacity := by
  unfold bufferWrite
  simp only
  rw [List.length_append]
  exact ensureCapNat_ge_needed b.capacity (b.data.length + data.length)

theorem bufferWrite_capacity_ge_old (b : GoBytesBuffer) (data : List Nat) :
    b.capacity ≤ (bufferWrite b data).capacity :=
  ensureCapNat_ge_capacity b.capacity (b.data.length + data.length)

theorem bufferWrite_preserves_off_rune (b : GoBytesBuffer) (data : List Nat) :
    (bufferWrite b data).off = b.off ∧
    (bufferWrite b data).lastRuneSize = b.lastRuneSize := by
  simp [bufferWrite]

def bufferReadByte (b : GoBytesBuffer) : Option Nat × GoBytesBuffer :=
  if h : b.off < b.data.length then
    (some (b.data[b.off]'h),
     { b with off := b.off + 1, lastOp := 1, lastRuneSize := 0 })
  else (none, b)

theorem bufferReadByte_eof (b : GoBytesBuffer) (h : b.data.length ≤ b.off) :
    bufferReadByte b = (none, b) := by
  unfold bufferReadByte
  have hnot : ¬ b.off < b.data.length := by omega
  simp [hnot]

theorem bufferReadByte_valid (b : GoBytesBuffer) (h : b.off < b.data.length) :
    (bufferReadByte b).1 = some (b.data[b.off]'h) ∧
    (bufferReadByte b).2 =
      { b with off := b.off + 1, lastOp := 1, lastRuneSize := 0 } := by
  unfold bufferReadByte
  simp [h]

def bufferUnreadByte (b : GoBytesBuffer) : Bool × GoBytesBuffer :=
  if b.lastOp ≠ 1 ∨ b.off = 0 then (false, b)
  else (true, { b with off := b.off - 1, lastOp := 0 })

theorem bufferUnreadByte_rejects (b : GoBytesBuffer)
    (h : b.lastOp ≠ 1 ∨ b.off = 0) :
    bufferUnreadByte b = (false, b) := by
  simp [bufferUnreadByte, h]

theorem bufferUnreadByte_accepts (b : GoBytesBuffer)
    (hop : b.lastOp = 1) (hoff : 0 < b.off) :
    bufferUnreadByte b =
      (true, { b with off := b.off - 1, lastOp := 0 }) := by
  have hnot : ¬ (b.lastOp ≠ 1 ∨ b.off = 0) := by
    intro h
    rcases h with h | h
    · exact h hop
    · omega
  unfold bufferUnreadByte
  simp [hnot]

theorem bufferUnreadByte_keeps_runeSize (b : GoBytesBuffer)
    (hop : b.lastOp = 1) (hoff : 0 < b.off) :
    (bufferUnreadByte b).2.lastRuneSize = b.lastRuneSize := by
  simp [bufferUnreadByte_accepts b hop hoff]

theorem bufferUnreadByte_after_readByte (b : GoBytesBuffer)
    (h : b.off < b.data.length) :
    let after := (bufferReadByte b).2
    (bufferUnreadByte after).1 = true ∧
    (bufferUnreadByte after).2.off = b.off ∧
    (bufferUnreadByte after).2.lastOp = 0 := by
  have hv := bufferReadByte_valid b h
  have hafter : (bufferReadByte b).2 =
      { b with off := b.off + 1, lastOp := 1, lastRuneSize := 0 } := hv.2
  dsimp only
  rw [hafter]
  have hop : ({ b with off := b.off + 1, lastOp := 1, lastRuneSize := 0 } : GoBytesBuffer).lastOp = 1 := rfl
  have hoff : 0 < ({ b with off := b.off + 1, lastOp := 1, lastRuneSize := 0 } : GoBytesBuffer).off := by simp
  rw [bufferUnreadByte_accepts _ hop hoff]
  simp

def bufferUnreadRune (b : GoBytesBuffer) : Bool × GoBytesBuffer :=
  if b.lastOp ≠ 2 ∨ b.lastRuneSize = 0 ∨ b.off < b.lastRuneSize then (false, b)
  else
    (true, { b with off := b.off - b.lastRuneSize, lastOp := 0, lastRuneSize := 0 })

theorem bufferUnreadRune_rejects (b : GoBytesBuffer)
    (h : b.lastOp ≠ 2 ∨ b.lastRuneSize = 0 ∨ b.off < b.lastRuneSize) :
    bufferUnreadRune b = (false, b) := by
  simp [bufferUnreadRune, h]

theorem bufferUnreadRune_accepts (b : GoBytesBuffer)
    (hop : b.lastOp = 2) (hsize : 0 < b.lastRuneSize)
    (hle : b.lastRuneSize ≤ b.off) :
    bufferUnreadRune b =
      (true, { b with off := b.off - b.lastRuneSize, lastOp := 0, lastRuneSize := 0 }) := by
  have hnot : ¬ (b.lastOp ≠ 2 ∨ b.lastRuneSize = 0 ∨ b.off < b.lastRuneSize) := by
    intro h
    rcases h with h | h | h
    · exact h hop
    · omega
    · omega
  unfold bufferUnreadRune
  simp [hnot]

theorem bufferUnreadRune_example_roundtrip :
    let b0 : GoBytesBuffer :=
      { data := [65], off := 1, capacity := 64, lastOp := 2, lastRuneSize := 1 }
    let res := bufferUnreadRune b0
    res.1 = true ∧ res.2.off = 0 ∧ res.2.lastOp = 0 ∧ res.2.lastRuneSize = 0 := by
  decide

/-! ### Buffer write-byte/read-bytes and `bytes.Reader` helpers -/

def bufferWriteByte (b : GoBytesBuffer) (v : Nat) : GoBytesBuffer :=
  { b with
    data := b.data ++ [v],
    capacity := ensureCapNat b.capacity (b.data.length + 1),
    lastOp := 0 }

theorem bufferWriteByte_data (b : GoBytesBuffer) (v : Nat) :
    (bufferWriteByte b v).data = b.data ++ [v] := rfl

theorem bufferWriteByte_mem (b : GoBytesBuffer) (v x : Nat) :
    x ∈ (bufferWriteByte b v).data ↔ x ∈ b.data ∨ x = v := by
  simp [bufferWriteByte]

theorem bufferWriteByte_length (b : GoBytesBuffer) (v : Nat) :
    (bufferWriteByte b v).data.length = b.data.length + 1 := by
  simp [bufferWriteByte]

theorem bufferWriteByte_total_le_capacity (b : GoBytesBuffer) (v : Nat) :
    (bufferWriteByte b v).data.length ≤ (bufferWriteByte b v).capacity := by
  unfold bufferWriteByte
  simp only
  rw [List.length_append]
  simp only [List.length_singleton]
  exact ensureCapNat_ge_needed b.capacity (b.data.length + 1)

theorem bufferWriteByte_capacity_ge_old (b : GoBytesBuffer) (v : Nat) :
    b.capacity ≤ (bufferWriteByte b v).capacity :=
  ensureCapNat_ge_capacity b.capacity (b.data.length + 1)

theorem bufferWriteByte_off_rune (b : GoBytesBuffer) (v : Nat) :
    (bufferWriteByte b v).off = b.off ∧
    (bufferWriteByte b v).lastRuneSize = b.lastRuneSize ∧
    (bufferWriteByte b v).lastOp = 0 := by
  simp [bufferWriteByte]

def findDelimAux (delim : Nat) : List Nat → Nat → Nat
  | [], i => i
  | c :: cs, i => if c = delim then i + 1 else findDelimAux delim cs (i + 1)

theorem findDelimAux_bounds (delim : Nat) (l : List Nat) (i : Nat) :
    i ≤ findDelimAux delim l i ∧
      findDelimAux delim l i ≤ i + l.length := by
  induction l generalizing i with
  | nil => simp [findDelimAux]
  | cons c cs ih =>
    unfold findDelimAux
    by_cases hc : c = delim
    · simp [hc]
    · simp only [hc, if_false]
      have h := ih (i + 1)
      simp only [List.length_cons]
      constructor <;> omega

theorem findDelimAux_head_eq (delim : Nat) (cs : List Nat) (i : Nat) :
    findDelimAux delim (delim :: cs) i = i + 1 := by
  simp [findDelimAux]

theorem findDelimAux_none (delim : Nat) (l : List Nat) (i : Nat)
    (h : ∀ x ∈ l, x ≠ delim) :
    findDelimAux delim l i = i + l.length := by
  induction l generalizing i with
  | nil => simp [findDelimAux]
  | cons c cs ih =>
    have hc : c ≠ delim := h c (by simp)
    have hcs : ∀ x ∈ cs, x ≠ delim := by
      intro x hx
      exact h x (by simp [hx])
    unfold findDelimAux
    simp only [hc, if_false]
    rw [ih (i + 1) hcs]
    simp
    omega

def bufferReadEnd (b : GoBytesBuffer) (delim : Nat) : Nat :=
  if b.data.length ≤ b.off then b.data.length
  else findDelimAux delim (b.data.drop b.off) b.off

theorem bufferReadEnd_le_length (b : GoBytesBuffer) (delim : Nat) :
    bufferReadEnd b delim ≤ b.data.length := by
  unfold bufferReadEnd
  by_cases h : b.data.length ≤ b.off
  · simp [h]
  · simp only [h, if_false]
    have hb := findDelimAux_bounds delim (b.data.drop b.off) b.off
    have hdrop : (b.data.drop b.off).length = b.data.length - b.off :=
      List.length_drop
    omega

theorem bufferReadEnd_ge_off (b : GoBytesBuffer) (delim : Nat)
    (h : b.off ≤ b.data.length) :
    b.off ≤ bufferReadEnd b delim := by
  unfold bufferReadEnd
  by_cases hlen : b.data.length ≤ b.off
  · have heq : b.off = b.data.length := by omega
    simp [hlen, heq]
  · simp only [hlen, if_false]
    exact (findDelimAux_bounds delim (b.data.drop b.off) b.off).1

def bufferReadBytes (b : GoBytesBuffer) (delim : Nat) :
    List Nat × GoBytesBuffer :=
  let e := bufferReadEnd b delim
  (sliceNat b.data b.off (e - b.off),
   { b with off := e, lastOp := 1, lastRuneSize := 0 })

theorem bufferReadBytes_off (b : GoBytesBuffer) (delim : Nat) :
    (bufferReadBytes b delim).2.off = bufferReadEnd b delim := rfl

theorem bufferReadBytes_lastOp (b : GoBytesBuffer) (delim : Nat) :
    (bufferReadBytes b delim).2.lastOp = 1 ∧
    (bufferReadBytes b delim).2.lastRuneSize = 0 := by
  simp [bufferReadBytes]

theorem bufferReadBytes_atEnd (b : GoBytesBuffer) (delim : Nat)
    (h : b.data.length ≤ b.off) :
    (bufferReadBytes b delim).1 = [] ∧
    (bufferReadBytes b delim).2.off = b.data.length := by
  unfold bufferReadBytes bufferReadEnd
  simp [h, sliceNat]

theorem bufferReadBytes_length_le (b : GoBytesBuffer) (delim : Nat)
    (h : b.off ≤ b.data.length) :
    (bufferReadBytes b delim).1.length ≤ b.data.length - b.off := by
  unfold bufferReadBytes
  dsimp only
  have ht := list_take_length_le (b.data.drop b.off) (bufferReadEnd b delim - b.off)
  have hdrop : (b.data.drop b.off).length = b.data.length - b.off :=
    List.length_drop
  have htake : bufferReadEnd b delim - b.off ≤ b.data.length - b.off :=
    Nat.sub_le_sub_right (bufferReadEnd_le_length b delim) b.off
  unfold sliceNat
  exact Nat.le_trans ht htake

theorem bufferReadBytes_no_delim (b : GoBytesBuffer) (delim : Nat)
    (h : b.off ≤ b.data.length)
    (hnone : ∀ x ∈ b.data.drop b.off, x ≠ delim) :
    (bufferReadBytes b delim).1 = b.data.drop b.off ∧
    (bufferReadBytes b delim).2.off = b.data.length := by
  unfold bufferReadBytes bufferReadEnd
  by_cases hlen : b.data.length ≤ b.off
  · have heq : b.off = b.data.length := by omega
    simp [hlen, heq, sliceNat]
  · simp only [hlen, if_false]
    rw [findDelimAux_none delim (b.data.drop b.off) b.off hnone]
    have hlen' : (b.data.drop b.off).length = b.data.length - b.off :=
      List.length_drop
    have hoff : b.off + (b.data.length - b.off) = b.data.length := by omega
    rw [hlen', hoff]
    have hslice : sliceNat b.data b.off (b.data.length - b.off) =
        b.data.drop b.off := by
      unfold sliceNat
      apply List.take_of_length_le
      rw [List.length_drop]
      omega
    simp [hslice]

theorem bufferReadBytes_examples :
    let b0 : GoBytesBuffer :=
      { data := [65, 66, 10, 67], off := 0, capacity := 64, lastOp := 0, lastRuneSize := 0 }
    (bufferReadBytes b0 10).1 = [65, 66, 10] ∧
    (bufferReadBytes b0 10).2.off = 3 ∧
    (bufferReadBytes { b0 with off := 3 } 10).1 = [67] ∧
    (bufferReadBytes { b0 with off := 3 } 10).2.off = 4 := by
  decide

/-! `GoBytesReader` model (`bytes.Reader` subset). -/

structure GoBytesReader where
  data : List Nat
  index : Nat
  lastOp : Nat
  lastRuneSize : Nat
  deriving DecidableEq, Repr

def bytesReaderLen (r : GoBytesReader) : Nat :=
  r.data.length - r.index

theorem bytesReaderLen_zero_of_ge (r : GoBytesReader)
    (h : r.data.length ≤ r.index) :
    bytesReaderLen r = 0 := by
  unfold bytesReaderLen; omega

theorem bytesReaderLen_eq (r : GoBytesReader) (h : r.index ≤ r.data.length) :
    bytesReaderLen r = r.data.length - r.index := rfl

theorem bytesReaderLen_le_length (r : GoBytesReader) :
    bytesReaderLen r ≤ r.data.length := by
  unfold bytesReaderLen; omega

def bytesReaderRead (r : GoBytesReader) (count : Int) :
    List Nat × GoBytesReader :=
  if count ≤ 0 then ([], r)
  else
    let take := Nat.min count.toNat (bytesReaderLen r)
    (sliceNat r.data r.index take,
     { r with index := r.index + take, lastOp := 1, lastRuneSize := 0 })

theorem bytesReaderRead_nonpositive (r : GoBytesReader) (count : Int)
    (h : count ≤ 0) :
    bytesReaderRead r count = ([], r) := by
  simp [bytesReaderRead, h]

theorem bytesReaderRead_atEnd (r : GoBytesReader) (count : Int)
    (hpos : 0 < count) (h : r.data.length ≤ r.index) :
    (bytesReaderRead r count).1 = [] ∧
    (bytesReaderRead r count).2.index = r.index ∧
    (bytesReaderRead r count).2.lastOp = 1 ∧
    (bytesReaderRead r count).2.lastRuneSize = 0 := by
  have hnot : ¬ count ≤ 0 := by omega
  have hlen : bytesReaderLen r = 0 := bytesReaderLen_zero_of_ge r h
  unfold bytesReaderRead
  simp [hnot, hlen, sliceNat]

theorem bytesReaderRead_within (r : GoBytesReader) (count : Int)
    (hpos : 0 < count) (hfit : count.toNat ≤ bytesReaderLen r) :
    (bytesReaderRead r count).1 = sliceNat r.data r.index count.toNat ∧
    (bytesReaderRead r count).2.index = r.index + count.toNat ∧
    (bytesReaderRead r count).2.lastOp = 1 ∧
    (bytesReaderRead r count).2.lastRuneSize = 0 := by
  have hnot : ¬ count ≤ 0 := by omega
  unfold bytesReaderRead
  simp [hnot, Nat.min_eq_left hfit]

theorem bytesReaderRead_clamped (r : GoBytesReader) (count : Int)
    (hpos : 0 < count) (hbig : bytesReaderLen r < count.toNat) :
    (bytesReaderRead r count).1 = sliceNat r.data r.index (bytesReaderLen r) ∧
    (bytesReaderRead r count).2.index = r.index + bytesReaderLen r ∧
    (bytesReaderRead r count).2.lastOp = 1 ∧
    (bytesReaderRead r count).2.lastRuneSize = 0 := by
  have hnot : ¬ count ≤ 0 := by omega
  have hmin : Nat.min count.toNat (bytesReaderLen r) = bytesReaderLen r :=
    Nat.min_eq_right (Nat.le_of_lt hbig)
  unfold bytesReaderRead
  simp [hnot, hmin]

def bytesReaderReadAt (r : GoBytesReader) (offset count : Int) : List Nat :=
  if offset < 0 ∨ offset ≥ (r.data.length : Int) ∨ count ≤ 0 then []
  else
    let off := offset.toNat
    let take := Nat.min count.toNat (r.data.length - off)
    sliceNat r.data off take

theorem bytesReaderReadAt_negative (r : GoBytesReader) (offset count : Int)
    (h : offset < 0) :
    bytesReaderReadAt r offset count = [] := by
  simp [bytesReaderReadAt, h]

theorem bytesReaderReadAt_atEnd (r : GoBytesReader) (offset count : Int)
    (h : offset ≥ (r.data.length : Int)) :
    bytesReaderReadAt r offset count = [] := by
  by_cases hneg : offset < 0
  · exact bytesReaderReadAt_negative r offset count hneg
  · have hb : offset < 0 ∨ offset ≥ (r.data.length : Int) ∨ count ≤ 0 :=
      Or.inr (Or.inl h)
    simp [bytesReaderReadAt, hb]

theorem bytesReaderReadAt_nonpositive (r : GoBytesReader) (offset count : Int)
    (h : count ≤ 0) :
    bytesReaderReadAt r offset count = [] := by
  by_cases hneg : offset < 0
  · exact bytesReaderReadAt_negative r offset count hneg
  · have hb : offset < 0 ∨ offset ≥ (r.data.length : Int) ∨ count ≤ 0 :=
      Or.inr (Or.inr h)
    simp [bytesReaderReadAt, hb]

theorem bytesReaderReadAt_within (r : GoBytesReader) (offset count : Int)
    (hoff0 : 0 ≤ offset) (hofflt : offset < (r.data.length : Int))
    (hcount : 0 < count)
    (hfit : (offset.toNat) + count.toNat ≤ r.data.length) :
    bytesReaderReadAt r offset count =
      sliceNat r.data offset.toNat count.toNat := by
  have hnotneg : ¬ offset < 0 := by omega
  have hnotend : ¬ offset ≥ (r.data.length : Int) := by omega
  have hnotcount : ¬ count ≤ 0 := by omega
  have hmin : Nat.min count.toNat (r.data.length - offset.toNat) = count.toNat := by
    apply Nat.min_eq_left
    omega
  unfold bytesReaderReadAt
  simp [hnotneg, hnotend, hnotcount, hmin]

theorem bytesReaderReadAt_ignores_state (r : GoBytesReader) (idx op sz : Nat)
    (offset count : Int) :
    bytesReaderReadAt { r with index := idx, lastOp := op, lastRuneSize := sz }
        offset count =
      bytesReaderReadAt r offset count := by
  rfl

def bytesReaderReadByte (r : GoBytesReader) : Option Nat × GoBytesReader :=
  if h : r.index < r.data.length then
    (some (r.data[r.index]'h),
     { r with index := r.index + 1, lastOp := 1, lastRuneSize := 0 })
  else (none, r)

theorem bytesReaderReadByte_valid (r : GoBytesReader)
    (h : r.index < r.data.length) :
    (bytesReaderReadByte r).1 = some (r.data[r.index]'h) ∧
    (bytesReaderReadByte r).2 =
      { r with index := r.index + 1, lastOp := 1, lastRuneSize := 0 } := by
  unfold bytesReaderReadByte
  simp [h]

theorem bytesReaderReadByte_eof (r : GoBytesReader)
    (h : r.data.length ≤ r.index) :
    bytesReaderReadByte r = (none, r) := by
  unfold bytesReaderReadByte
  have hnot : ¬ r.index < r.data.length := by omega
  simp [hnot]

/-- One-byte model of `gobytesx_reader_read_rune` (the UTF-8 decoder is
abstracted; valid code units advance by one byte with `lastOp = 2`). -/
def bytesReaderReadRune (r : GoBytesReader) : Option Nat × GoBytesReader :=
  if h : r.index < r.data.length then
    (some (r.data[r.index]'h),
     { r with index := r.index + 1, lastOp := 2, lastRuneSize := 1 })
  else (none, r)

theorem bytesReaderReadRune_eof (r : GoBytesReader)
    (h : r.data.length ≤ r.index) :
    bytesReaderReadRune r = (none, r) := by
  unfold bytesReaderReadRune
  have hnot : ¬ r.index < r.data.length := by omega
  simp [hnot]

def bytesReaderReset (r : GoBytesReader) (data : List Nat) : GoBytesReader :=
  { data := data, index := 0, lastOp := 0, lastRuneSize := 0 }

theorem bytesReaderReset_state (r : GoBytesReader) (data : List Nat) :
    (bytesReaderReset r data).data = data ∧
    (bytesReaderReset r data).index = 0 ∧
    (bytesReaderReset r data).lastOp = 0 ∧
    (bytesReaderReset r data).lastRuneSize = 0 := by
  simp [bytesReaderReset]

inductive BytesSeekResult
  | ok (pos : Int)
  | negative
  deriving DecidableEq

def bytesReaderSeek (r : GoBytesReader) (offset whence : Int) :
    BytesSeekResult × GoBytesReader :=
  let target :=
    if whence = 1 then Int.ofNat r.index + offset
    else if whence = 2 then Int.ofNat r.data.length + offset
    else offset
  if target < 0 then (.negative, r)
  else
    (.ok target,
     { r with index := target.toNat, lastOp := 0, lastRuneSize := 0 })

theorem bytesReaderSeek_start (r : GoBytesReader) (offset : Int)
    (h : 0 ≤ offset) :
    bytesReaderSeek r offset 0 =
      (.ok offset, { r with index := offset.toNat, lastOp := 0, lastRuneSize := 0 }) := by
  unfold bytesReaderSeek
  dsimp only
  have hw0 : ¬ (0 : Int) = 1 := by decide
  have hw2 : ¬ (0 : Int) = 2 := by decide
  have hnot : ¬ offset < 0 := by omega
  rw [if_neg hw0, if_neg hw2, if_neg hnot]

theorem bytesReaderSeek_current (r : GoBytesReader) (offset : Int)
    (h : 0 ≤ Int.ofNat r.index + offset) :
    bytesReaderSeek r offset 1 =
      (.ok (Int.ofNat r.index + offset),
       { r with index := (Int.ofNat r.index + offset).toNat,
                lastOp := 0, lastRuneSize := 0 }) := by
  unfold bytesReaderSeek
  dsimp only
  have hw1 : (1 : Int) = 1 := rfl
  have hnot : ¬ Int.ofNat r.index + offset < 0 := by omega
  rw [if_pos hw1, if_neg hnot]

theorem bytesReaderSeek_end (r : GoBytesReader) (offset : Int)
    (h : 0 ≤ Int.ofNat r.data.length + offset) :
    bytesReaderSeek r offset 2 =
      (.ok (Int.ofNat r.data.length + offset),
       { r with index := (Int.ofNat r.data.length + offset).toNat,
                lastOp := 0, lastRuneSize := 0 }) := by
  unfold bytesReaderSeek
  dsimp only
  have hw1 : ¬ (2 : Int) = 1 := by decide
  have hw2 : (2 : Int) = 2 := rfl
  have hnot : ¬ Int.ofNat r.data.length + offset < 0 := by omega
  rw [if_neg hw1, if_pos hw2, if_neg hnot]

theorem bytesReaderSeek_negative (r : GoBytesReader) (offset whence : Int)
    (h : (if whence = 1 then Int.ofNat r.index + offset
          else if whence = 2 then Int.ofNat r.data.length + offset
          else offset) < 0) :
    bytesReaderSeek r offset whence = (.negative, r) := by
  unfold bytesReaderSeek
  dsimp only
  rw [if_pos h]

theorem bytesReaderSeek_otherWhence (r : GoBytesReader) (offset whence : Int)
    (hw1 : whence ≠ 1) (hw2 : whence ≠ 2) (h : 0 ≤ offset) :
    bytesReaderSeek r offset whence =
      (.ok offset, { r with index := offset.toNat, lastOp := 0, lastRuneSize := 0 }) := by
  unfold bytesReaderSeek
  dsimp only
  have hnot : ¬ offset < 0 := by omega
  rw [if_neg hw1, if_neg hw2, if_neg hnot]

def bytesReaderUnreadByte (r : GoBytesReader) : Bool × GoBytesReader :=
  if r.lastOp ≠ 1 ∨ r.index = 0 then (false, r)
  else (true, { r with index := r.index - 1, lastOp := 0 })

theorem bytesReaderUnreadByte_rejects (r : GoBytesReader)
    (h : r.lastOp ≠ 1 ∨ r.index = 0) :
    bytesReaderUnreadByte r = (false, r) := by
  simp [bytesReaderUnreadByte, h]

theorem bytesReaderUnreadByte_accepts (r : GoBytesReader)
    (hop : r.lastOp = 1) (hidx : 0 < r.index) :
    bytesReaderUnreadByte r = (true, { r with index := r.index - 1, lastOp := 0 }) := by
  have hnot : ¬ (r.lastOp ≠ 1 ∨ r.index = 0) := by
    intro hh
    rcases hh with hh | hh
    · exact hh hop
    · omega
  unfold bytesReaderUnreadByte
  simp [hnot]

theorem bytesReaderUnreadByte_keeps_runeSize (r : GoBytesReader)
    (hop : r.lastOp = 1) (hidx : 0 < r.index) :
    (bytesReaderUnreadByte r).2.lastRuneSize = r.lastRuneSize := by
  simp [bytesReaderUnreadByte_accepts r hop hidx]

theorem bytesReaderUnreadByte_after_readByte (r : GoBytesReader)
    (h : r.index < r.data.length) :
    (bytesReaderUnreadByte (bytesReaderReadByte r).2).1 = true ∧
    (bytesReaderUnreadByte (bytesReaderReadByte r).2).2.index = r.index ∧
    (bytesReaderUnreadByte (bytesReaderReadByte r).2).2.lastOp = 0 := by
  have hv := bytesReaderReadByte_valid r h
  have hstate : (bytesReaderReadByte r).2 =
      { r with index := r.index + 1, lastOp := 1, lastRuneSize := 0 } := hv.2
  rw [hstate]
  have hop : ({ r with index := r.index + 1, lastOp := 1, lastRuneSize := 0 } : GoBytesReader).lastOp = 1 := rfl
  have hidx : 0 < ({ r with index := r.index + 1, lastOp := 1, lastRuneSize := 0 } : GoBytesReader).index := by simp
  rw [bytesReaderUnreadByte_accepts _ hop hidx]
  simp

def bytesReaderUnreadRune (r : GoBytesReader) : Bool × GoBytesReader :=
  if r.lastOp ≠ 2 ∨ r.lastRuneSize = 0 ∨ r.index < r.lastRuneSize then (false, r)
  else
    (true, { r with index := r.index - r.lastRuneSize, lastOp := 0, lastRuneSize := 0 })

theorem bytesReaderUnreadRune_rejects (r : GoBytesReader)
    (h : r.lastOp ≠ 2 ∨ r.lastRuneSize = 0 ∨ r.index < r.lastRuneSize) :
    bytesReaderUnreadRune r = (false, r) := by
  simp [bytesReaderUnreadRune, h]

theorem bytesReaderUnreadRune_accepts (r : GoBytesReader)
    (hop : r.lastOp = 2) (hsize : 0 < r.lastRuneSize)
    (hle : r.lastRuneSize ≤ r.index) :
    bytesReaderUnreadRune r =
      (true, { r with index := r.index - r.lastRuneSize, lastOp := 0, lastRuneSize := 0 }) := by
  have hnot : ¬ (r.lastOp ≠ 2 ∨ r.lastRuneSize = 0 ∨ r.index < r.lastRuneSize) := by
    intro hh
    rcases hh with hh | hh | hh
    · exact hh hop
    · omega
    · omega
  unfold bytesReaderUnreadRune
  simp [hnot]

theorem bytesReaderUnreadRune_after_readRune (r : GoBytesReader)
    (h : r.index < r.data.length) :
    (bytesReaderUnreadRune (bytesReaderReadRune r).2).1 = true ∧
    (bytesReaderUnreadRune (bytesReaderReadRune r).2).2.index = r.index ∧
    (bytesReaderUnreadRune (bytesReaderReadRune r).2).2.lastOp = 0 ∧
    (bytesReaderUnreadRune (bytesReaderReadRune r).2).2.lastRuneSize = 0 := by
  have hstate : (bytesReaderReadRune r).2 =
      { r with index := r.index + 1, lastOp := 2, lastRuneSize := 1 } := by
    unfold bytesReaderReadRune
    simp [h]
  rw [hstate]
  have hop : ({ r with index := r.index + 1, lastOp := 2, lastRuneSize := 1 } : GoBytesReader).lastOp = 2 := rfl
  have hsize : 0 < ({ r with index := r.index + 1, lastOp := 2, lastRuneSize := 1 } : GoBytesReader).lastRuneSize := by simp
  have hle : ({ r with index := r.index + 1, lastOp := 2, lastRuneSize := 1 } : GoBytesReader).lastRuneSize ≤
      ({ r with index := r.index + 1, lastOp := 2, lastRuneSize := 1 } : GoBytesReader).index := by simp
  rw [bytesReaderUnreadRune_accepts _ hop hsize hle]
  simp

def bytesReaderWriteTo (r : GoBytesReader) : List Nat × GoBytesReader :=
  (sliceNat r.data r.index (r.data.length - r.index),
   { r with index := r.data.length, lastOp := 0 })

theorem bytesReaderWriteTo_rest (r : GoBytesReader) (h : r.index ≤ r.data.length) :
    (bytesReaderWriteTo r).1 = r.data.drop r.index := by
  unfold bytesReaderWriteTo
  unfold sliceNat
  rw [List.take_of_length_le]
  rw [List.length_drop]
  omega

theorem bytesReaderWriteTo_state (r : GoBytesReader) :
    (bytesReaderWriteTo r).2.index = r.data.length ∧
    (bytesReaderWriteTo r).2.lastOp = 0 ∧
    (bytesReaderWriteTo r).2.lastRuneSize = r.lastRuneSize := by
  simp [bytesReaderWriteTo]

theorem bytesReaderWriteTo_example :
    let r0 : GoBytesReader :=
      { data := [65, 66, 67], index := 1, lastOp := 1, lastRuneSize := 0 }
    (bytesReaderWriteTo r0).1 = [66, 67] ∧
    (bytesReaderWriteTo r0).2.index = 3 ∧
    (bytesReaderWriteTo r0).2.lastOp = 0 := by
  decide

end GoBytesX

/-! ## Go `build` pure metadata helpers (`compat-go/gobuild.x`) -/

namespace GoBuild

/-- ASCII code-unit view of a Lean string for concrete source constants. -/
def asciiL (s : String) : List Nat :=
  s.toList.map (fun c => c.toNat)

/-- String splitter used for `strings.split(s, "_")` / `";"` (non-empty input). -/
def splitInc (sep : Nat) : List Nat → List (List Nat)
  | [] => [[]]
  | c :: cs =>
      if c = sep then
        [] :: splitInc sep cs
      else
        match splitInc sep cs with
        | part :: rest => (c :: part) :: rest
        | [] => [[c]]

theorem splitInc_nil (sep : Nat) : splitInc sep [] = [[]] := rfl

theorem splitInc_single_nonSep (sep c : Nat) (h : c ≠ sep) :
    splitInc sep [c] = [[c]] := by
  simp [splitInc, h]

theorem splitInc_single_sep (sep : Nat) :
    splitInc sep [sep] = [[], []] := by
  simp [splitInc]

/-- `gobuild_is_local_import` on code units. -/
def isLocalImportL : List Nat → Bool
  | [] => false
  | [46] => true
  | [46, 46] => true
  | 46 :: 47 :: _ => true
  | 46 :: 46 :: 47 :: _ => true
  | 46 :: _ => false
  | c :: _ => c = 47 ∨ c = 92

theorem isLocalImportL_nil : isLocalImportL [] = false := rfl
theorem isLocalImportL_dot_example : isLocalImportL (asciiL ".") = true := by decide
theorem isLocalImportL_dotdot_example : isLocalImportL (asciiL "..") = true := by decide
theorem isLocalImportL_dotSlash_example : isLocalImportL (asciiL "./x") = true := by decide
theorem isLocalImportL_dotdotSlash_example : isLocalImportL (asciiL "../x") = true := by decide
theorem isLocalImportL_dotName_example : isLocalImportL (asciiL ".foo") = false := by decide
theorem isLocalImportL_slash_example : isLocalImportL (asciiL "/abs") = true := by decide
theorem isLocalImportL_backslash_example : isLocalImportL (asciiL "\\abs") = true := by decide
theorem isLocalImportL_name_example : isLocalImportL (asciiL "foo/bar") = false := by decide

theorem isLocalImportL_slash_cons (rest : List Nat) :
    isLocalImportL (47 :: rest) = true := by cases rest <;> rfl

theorem isLocalImportL_backslash_cons (rest : List Nat) :
    isLocalImportL (92 :: rest) = true := by cases rest <;> rfl

/-- `gobuild_is_dir` structural directory predicate. -/
def isDirL (p : List Nat) : Bool :=
  if p = [] then true
  else if p = [46] ∨ p = [46, 46] then true
  else
    match p.getLast? with
    | some c => c = 47 ∨ c = 92
    | none => true

theorem isDirL_nil : isDirL [] = true := by simp [isDirL]
theorem isDirL_dot : isDirL (asciiL ".") = true := by decide
theorem isDirL_dotdot : isDirL (asciiL "..") = true := by decide
theorem isDirL_slash_example : isDirL (asciiL "a/") = true := by decide
theorem isDirL_backslash_example : isDirL (asciiL "a\\") = true := by decide
theorem isDirL_file_example : isDirL (asciiL "a/b.txt") = false := by decide
theorem isDirL_hidden_example : isDirL (asciiL ".hidden") = false := by decide

/-- `gobuild_to_slash` replaces backslash (92) with slash (47). -/
def toSlashL : List Nat → List Nat
  | [] => []
  | c :: cs => (if c = 92 then 47 else c) :: toSlashL cs

theorem toSlashL_nil : toSlashL [] = [] := rfl

theorem toSlashL_length (l : List Nat) :
    (toSlashL l).length = l.length := by
  induction l with
  | nil => rfl
  | cons c cs ih => simp [toSlashL, ih]

theorem toSlashL_idempotent (l : List Nat) :
    toSlashL (toSlashL l) = toSlashL l := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    simp only [toSlashL]
    by_cases hc : c = 92 <;> simp [hc, ih]

theorem toSlashL_example :
    toSlashL (asciiL "a\\b\\c") = asciiL "a/b/c" := by decide

/-- Go build context fields relevant to pure tag/file matching. -/
structure GoBuildContext where
  goarch : List Nat
  goos : List Nat
  compiler : List Nat
  cgoEnabled : Bool
  buildTags : List (List Nat)
  toolTags : List (List Nat)
  releaseTags : List (List Nat)
  deriving DecidableEq, Repr

def emptyContext : GoBuildContext :=
  { goarch := [], goos := [], compiler := [],
    cgoEnabled := false, buildTags := [], toolTags := [], releaseTags := [] }

def ctxWith (goos goarch compiler : List Nat) : GoBuildContext :=
  { emptyContext with goos := goos, goarch := goarch, compiler := compiler }

def knownGoosNames : List String :=
  ["aix", "android", "darwin", "dragonfly", "freebsd", "hurd", "illumos",
   "ios", "js", "linux", "nacl", "netbsd", "openbsd", "plan9",
   "solaris", "wasip1", "windows", "zos"]

def knownGoarchNames : List String :=
  ["386", "amd64", "amd64p32", "arm", "armbe", "arm64", "arm64be",
   "loong64", "mips", "mipsle", "mips64", "mips64le", "mips64p32",
   "mips64p32le", "ppc", "ppc64", "ppc64le", "riscv", "riscv64",
   "s390", "s390x", "sparc", "sparc64", "wasm"]

def unixGoosNames : List String :=
  ["linux", "android", "darwin", "ios", "freebsd", "netbsd",
   "openbsd", "dragonfly", "solaris", "illumos", "aix", "hurd"]

def knownGoosCodes : List (List Nat) := knownGoosNames.map asciiL
def knownGoarchCodes : List (List Nat) := knownGoarchNames.map asciiL
def unixGoosCodes : List (List Nat) := unixGoosNames.map asciiL

def isKnownGoosL (s : List Nat) : Bool := decide (s ∈ knownGoosCodes)
def isKnownGoarchL (s : List Nat) : Bool := decide (s ∈ knownGoarchCodes)
def isUnixGoosL (s : List Nat) : Bool := decide (s ∈ unixGoosCodes)

theorem knownGoosNames_length : knownGoosNames.length = 18 := rfl
theorem knownGoarchNames_length : knownGoarchNames.length = 24 := rfl
theorem unixGoosNames_length : unixGoosNames.length = 12 := rfl

theorem isKnownGoosL_linux : isKnownGoosL (asciiL "linux") = true := by decide
theorem isKnownGoosL_windows : isKnownGoosL (asciiL "windows") = true := by decide
theorem isKnownGoosL_wasip1 : isKnownGoosL (asciiL "wasip1") = true := by decide
theorem isKnownGoosL_unknown : isKnownGoosL (asciiL "linux2") = false := by decide
theorem isKnownGoosL_case : isKnownGoosL (asciiL "Linux") = false := by decide

theorem isKnownGoarchL_amd64 : isKnownGoarchL (asciiL "amd64") = true := by decide
theorem isKnownGoarchL_arm64 : isKnownGoarchL (asciiL "arm64") = true := by decide
theorem isKnownGoarchL_wasm : isKnownGoarchL (asciiL "wasm") = true := by decide
theorem isKnownGoarchL_unknown : isKnownGoarchL (asciiL "x86_64") = false := by decide

theorem isUnixGoosL_linux : isUnixGoosL (asciiL "linux") = true := by decide
theorem isUnixGoosL_darwin : isUnixGoosL (asciiL "darwin") = true := by decide
theorem isUnixGoosL_windows : isUnixGoosL (asciiL "windows") = false := by decide
theorem isUnixGoosL_js : isUnixGoosL (asciiL "js") = false := by decide

/-- `gobuild_match_tag` in its source order, including the early `unix` return. -/
def matchTagL (ctx : GoBuildContext) (tag : List Nat) : Bool :=
  if tag = ctx.goos ∨ tag = ctx.goarch ∨ tag = ctx.compiler then true
  else if tag = asciiL "unix" then isUnixGoosL ctx.goos
  else if ctx.cgoEnabled ∧ tag = asciiL "cgo" then true
  else decide (tag ∈ ctx.buildTags ∨ tag ∈ ctx.toolTags ∨ tag ∈ ctx.releaseTags)

theorem matchTagL_goos (ctx : GoBuildContext) :
    matchTagL ctx ctx.goos = true := by
  simp [matchTagL]

theorem matchTagL_goarch (ctx : GoBuildContext) :
    matchTagL ctx ctx.goarch = true := by
  simp [matchTagL]

theorem matchTagL_compiler (ctx : GoBuildContext) :
    matchTagL ctx ctx.compiler = true := by
  simp [matchTagL]

theorem matchTagL_unix_branch (ctx : GoBuildContext)
    (h1 : asciiL "unix" ≠ ctx.goos)
    (h2 : asciiL "unix" ≠ ctx.goarch)
    (h3 : asciiL "unix" ≠ ctx.compiler) :
    matchTagL ctx (asciiL "unix") = isUnixGoosL ctx.goos := by
  unfold matchTagL
  have hnot : ¬ (asciiL "unix" = ctx.goos ∨ asciiL "unix" = ctx.goarch ∨
      asciiL "unix" = ctx.compiler) := by
    intro h
    rcases h with h | h | h
    · exact h1 h
    · exact h2 h
    · exact h3 h
  simp [hnot]

theorem matchTagL_unix_ignores_custom_tags (ctx : GoBuildContext)
    (h1 : asciiL "unix" ≠ ctx.goos)
    (h2 : asciiL "unix" ≠ ctx.goarch)
    (h3 : asciiL "unix" ≠ ctx.compiler)
    (hgoos : isUnixGoosL ctx.goos = false)
    (hcustom : asciiL "unix" ∈ ctx.buildTags) :
    matchTagL ctx (asciiL "unix") = false := by
  rw [matchTagL_unix_branch ctx h1 h2 h3]
  exact hgoos

theorem matchTagL_custom_build (ctx : GoBuildContext) (tag : List Nat)
    (h1 : tag ≠ ctx.goos) (h2 : tag ≠ ctx.goarch) (h3 : tag ≠ ctx.compiler)
    (hu : tag ≠ asciiL "unix")
    (hc : ¬ (ctx.cgoEnabled ∧ tag = asciiL "cgo"))
    (hmem : tag ∈ ctx.buildTags) :
    matchTagL ctx tag = true := by
  unfold matchTagL
  have hnot : ¬ (tag = ctx.goos ∨ tag = ctx.goarch ∨ tag = ctx.compiler) := by
    intro h; rcases h with h | h | h; exact h1 h; exact h2 h; exact h3 h
  simp [hnot, hu, hc, hmem]

theorem matchTagL_custom_tool (ctx : GoBuildContext) (tag : List Nat)
    (h1 : tag ≠ ctx.goos) (h2 : tag ≠ ctx.goarch) (h3 : tag ≠ ctx.compiler)
    (hu : tag ≠ asciiL "unix")
    (hc : ¬ (ctx.cgoEnabled ∧ tag = asciiL "cgo"))
    (hmem : tag ∈ ctx.toolTags) :
    matchTagL ctx tag = true := by
  unfold matchTagL
  have hnot : ¬ (tag = ctx.goos ∨ tag = ctx.goarch ∨ tag = ctx.compiler) := by
    intro h; rcases h with h | h | h; exact h1 h; exact h2 h; exact h3 h
  simp [hnot, hu, hc, hmem]

theorem matchTagL_custom_release (ctx : GoBuildContext) (tag : List Nat)
    (h1 : tag ≠ ctx.goos) (h2 : tag ≠ ctx.goarch) (h3 : tag ≠ ctx.compiler)
    (hu : tag ≠ asciiL "unix")
    (hc : ¬ (ctx.cgoEnabled ∧ tag = asciiL "cgo"))
    (hmem : tag ∈ ctx.releaseTags) :
    matchTagL ctx tag = true := by
  unfold matchTagL
  have hnot : ¬ (tag = ctx.goos ∨ tag = ctx.goarch ∨ tag = ctx.compiler) := by
    intro h; rcases h with h | h | h; exact h1 h; exact h2 h; exact h3 h
  simp [hnot, hu, hc, hmem]

theorem matchTagL_not_matched (ctx : GoBuildContext) (tag : List Nat)
    (h1 : tag ≠ ctx.goos) (h2 : tag ≠ ctx.goarch) (h3 : tag ≠ ctx.compiler)
    (hu : tag ≠ asciiL "unix")
    (hc : ¬ (ctx.cgoEnabled ∧ tag = asciiL "cgo"))
    (hb : tag ∉ ctx.buildTags) (ht : tag ∉ ctx.toolTags)
    (hr : tag ∉ ctx.releaseTags) :
    matchTagL ctx tag = false := by
  unfold matchTagL
  have hnot : ¬ (tag = ctx.goos ∨ tag = ctx.goarch ∨ tag = ctx.compiler) := by
    intro h; rcases h with h | h | h; exact h1 h; exact h2 h; exact h3 h
  simp [hnot, hu, hc, hb, ht, hr]

theorem matchTagL_cgo_enabled (ctx : GoBuildContext)
    (h1 : asciiL "cgo" ≠ ctx.goos)
    (h2 : asciiL "cgo" ≠ ctx.goarch)
    (h3 : asciiL "cgo" ≠ ctx.compiler)
    (hen : ctx.cgoEnabled = true) :
    matchTagL ctx (asciiL "cgo") = true := by
  unfold matchTagL
  have hnot : ¬ (asciiL "cgo" = ctx.goos ∨ asciiL "cgo" = ctx.goarch ∨
      asciiL "cgo" = ctx.compiler) := by
    intro h; rcases h with h | h | h; exact h1 h; exact h2 h; exact h3 h
  have hcu : asciiL "cgo" ≠ asciiL "unix" := by decide
  have hc : ctx.cgoEnabled ∧ asciiL "cgo" = asciiL "cgo" := ⟨hen, rfl⟩
  simp [hnot, hcu, hc]

theorem matchTagL_context_example :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    matchTagL ctx (asciiL "windows") = true ∧
    matchTagL ctx (asciiL "amd64") = true ∧
    matchTagL ctx (asciiL "gc") = true ∧
    matchTagL ctx (asciiL "linux") = false := by
  decide

/-- Drop the extension and prefix through the first underscore, as in Go's
`goodOSArchFile`; `none` means there is no underscore suffix to inspect. -/
def dropThroughFirstUnderscore? : List Nat → Option (List Nat)
  | [] => none
  | c :: cs => if c = 95 then some (c :: cs) else dropThroughFirstUnderscore? cs

def stripTrailingTestL (parts : List (List Nat)) : List (List Nat) :=
  if parts.length > 1 ∧ parts.getLast? = some (asciiL "test") then
    parts.dropLast
  else parts

/-- `gobuild_has_go_os_arch_suffix` (Go `goodOSArchFile` suffix rules). -/
def hasGoOsArchSuffixL (ctx : GoBuildContext) (name : List Nat) : Bool :=
  let stem := name.takeWhile (fun c => c ≠ 46)
  match dropThroughFirstUnderscore? stem with
  | none => true
  | some suffix =>
      let parts := stripTrailingTestL (splitInc 95 suffix)
      match parts.reverse with
      | [] => true
      | [last] =>
          if isKnownGoosL last ∨ isKnownGoarchL last then
            matchTagL ctx last
          else true
      | last :: prev :: _ =>
          if isKnownGoosL prev ∧ isKnownGoarchL last then
            matchTagL ctx prev && matchTagL ctx last
          else if isKnownGoosL last ∨ isKnownGoarchL last then
            matchTagL ctx last
          else true

theorem hasGoOsArchSuffixL_mismatchedGoos_amd64 :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_linux_amd64") = false := by
  decide

theorem hasGoOsArchSuffixL_mismatched_test :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_linux_test") = false := by
  decide

theorem hasGoOsArchSuffixL_mismatched_amd64_test :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_linux_amd64_test") = false := by
  decide

theorem hasGoOsArchSuffixL_matching_pair :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_windows_amd64") = true ∧
    hasGoOsArchSuffixL ctx (asciiL "foo_windows_amd64_test") = true := by
  decide

theorem hasGoOsArchSuffixL_matching_single :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_windows") = true ∧
    hasGoOsArchSuffixL ctx (asciiL "foo_amd64") = true ∧
    hasGoOsArchSuffixL ctx (asciiL "foo_windows_test") = true ∧
    hasGoOsArchSuffixL ctx (asciiL "foo_amd64_test") = true ∧
    hasGoOsArchSuffixL ctx (asciiL "foo_test") = true := by
  decide

theorem hasGoOsArchSuffixL_linux_pair :
    let ctx := ctxWith (asciiL "linux") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_linux_amd64") = true ∧
    hasGoOsArchSuffixL ctx (asciiL "foo_linux_amd64_test") = true := by
  decide

theorem hasGoOsArchSuffixL_knownMismatch :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_linux") = false := by
  decide

theorem hasGoOsArchSuffixL_archMismatch :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_linux_arm64") = false := by
  decide

theorem hasGoOsArchSuffixL_noUnderscore :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "main") = true := by
  decide

theorem hasGoOsArchSuffixL_unknownPart :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    hasGoOsArchSuffixL ctx (asciiL "foo_custom") = true := by
  decide

/-- Simplified `path.base_name` on both slash and backslash separators. -/
def isPathSep (c : Nat) : Bool := c = 47 ∨ c = 92

def baseNameL (path : List Nat) : List Nat :=
  if path = [] then [46]
  else
    let trimmed := (path.reverse.dropWhile isPathSep).reverse
    if trimmed = [] then [47]
    else (trimmed.reverse.takeWhile (fun c => !isPathSep c)).reverse

/-- `gobuild_match_file` over modeled base names and suffix matching. -/
def matchFileL (ctx : GoBuildContext) (filename : List Nat) : Bool :=
  let base := baseNameL filename
  if base = [] then false
  else
    match base.head? with
    | none => false
    | some c =>
        if c = 95 ∨ c = 46 then false
        else if base.length > 3 ∧ endsWithL base (asciiL ".syso") then
          ctx.goos ≠ []
        else if endsWithL base (asciiL ".go") then
          hasGoOsArchSuffixL ctx (base.take (base.length - 3))
        else hasGoOsArchSuffixL ctx base

theorem matchFileL_underscore_rejected :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    matchFileL ctx (asciiL "_foo.go") = false := by
  decide

theorem matchFileL_dot_rejected :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    matchFileL ctx (asciiL ".hidden.go") = false := by
  decide

theorem matchFileL_syso_requires_goos :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    let empty := ctxWith [] (asciiL "amd64") (asciiL "gc")
    matchFileL ctx (asciiL "foo.syso") = true ∧
    matchFileL empty (asciiL "foo.syso") = false := by
  decide

/-- `.go` suffix uses the fixed GOOS/GOARCH suffix check: mismatched pair rejected. -/
theorem matchFileL_go_mismatched_goos :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    matchFileL ctx (asciiL "foo_linux_amd64.go") = false := by
  decide

theorem matchFileL_go_mismatched_test :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    matchFileL ctx (asciiL "foo_linux_test.go") = false ∧
    matchFileL ctx (asciiL "foo_linux_amd64_test.go") = false := by
  decide

theorem matchFileL_go_matching_pair :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    matchFileL ctx (asciiL "foo_windows_amd64.go") = true ∧
    matchFileL ctx (asciiL "foo_windows_amd64_test.go") = true := by
  decide

theorem matchFileL_go_known_mismatch :
    let ctx := ctxWith (asciiL "windows") (asciiL "amd64") (asciiL "gc")
    matchFileL ctx (asciiL "foo_linux.go") = false := by
  decide

structure GoBuildPackageMini where
  name : List Nat
  importPath : List Nat
  deriving DecidableEq, Repr

def packageIsCommandL (p : GoBuildPackageMini) : Bool :=
  if p.name = [] then false
  else if p.name = asciiL "main" then true
  else p.importPath = asciiL "main"

theorem packageIsCommandL_empty (p : GoBuildPackageMini) :
    packageIsCommandL { p with name := [] } = false := by
  simp [packageIsCommandL]

theorem packageIsCommandL_main (p : GoBuildPackageMini) :
    packageIsCommandL { p with name := asciiL "main" } = true := by
  have hne : asciiL "main" ≠ [] := by decide
  simp [packageIsCommandL, hne]

theorem packageIsCommandL_nonmain_iff (p : GoBuildPackageMini)
    (h : p.name ≠ [] ∧ p.name ≠ asciiL "main") :
    packageIsCommandL p = true ↔ p.importPath = asciiL "main" := by
  unfold packageIsCommandL
  have hnot : ¬ (p.name = []) := h.1
  have hnotmain : ¬ (p.name = asciiL "main") := h.2
  simp [hnot, hnotmain]

/-- `gobuild_quoted_at` scanning helper. -/
def findQuoteIdx : Nat → List Nat → Option Nat
  | _, [] => none
  | i, c :: cs => if c = 34 then some i else findQuoteIdx (i + 1) cs

def quotedAtL (line : List Nat) (start : Nat) : List Nat :=
  let rest := line.drop start
  match findQuoteIdx 0 rest with
  | none => []
  | some i =>
      let after := rest.drop (i + 1)
      match findQuoteIdx 0 after with
      | some j => after.take j
      | none => []

theorem quotedAtL_normal_example :
    quotedAtL (asciiL "\"abc\"") 0 = asciiL "abc" := by decide

/-- Fixed bounds check: an unclosed quote yields the empty string. -/
theorem quotedAtL_unclosed_quote_empty :
    quotedAtL (asciiL "\"abc") 0 = [] := by decide

theorem quotedAtL_lone_quote_example :
    quotedAtL (asciiL "\"") 0 = [] := by decide

theorem quotedAtL_unclosed_after_prefix :
    quotedAtL (asciiL "import \"abc") 0 = [] := by decide

theorem quotedAtL_no_quote_example :
    quotedAtL (asciiL "abc") 0 = [] := by decide

theorem quotedAtL_start_offset_example :
    quotedAtL (asciiL "ab\"cd\"") 1 = asciiL "cd" := by decide

/-- `gobuild_list_contains`. -/
def listContainsL (items : List (List Nat)) (value : List Nat) : Bool :=
  decide (value ∈ items)

theorem listContainsL_iff (items : List (List Nat)) (value : List Nat) :
    listContainsL items value = true ↔ value ∈ items := by
  simp [listContainsL]

theorem listContainsL_nil (value : List Nat) :
    listContainsL [] value = false := by
  simp [listContainsL]

/-- `gobuild_merge_strings` uniqueness-preserving append. -/
def mergeStringsL : List (List Nat) → List (List Nat) → List (List Nat)
  | dst, [] => dst
  | dst, x :: xs =>
      if listContainsL dst x then mergeStringsL dst xs
      else mergeStringsL (dst ++ [x]) xs

theorem mergeStringsL_nil (dst : List (List Nat)) :
    mergeStringsL dst [] = dst := rfl

theorem mergeStringsL_mem_iff (dst src : List (List Nat)) (x : List Nat) :
    x ∈ mergeStringsL dst src ↔ x ∈ dst ∨ x ∈ src := by
  induction src generalizing dst with
  | nil => simp [mergeStringsL]
  | cons y ys ih =>
    unfold mergeStringsL
    by_cases hc : listContainsL dst y = true
    · have hy : y ∈ dst := (listContainsL_iff dst y).mp hc
      simp only [hc, if_true]
      rw [ih dst]
      simp only [List.mem_cons]
      constructor
      · rintro (h | h)
        · exact Or.inl h
        · exact Or.inr (Or.inr h)
      · rintro (h | h | h)
        · exact Or.inl h
        · rw [h]; exact Or.inl hy
        · exact Or.inr h
    · have hc' : listContainsL dst y = false := by
        cases h : listContainsL dst y <;> simp_all
      simp only [hc', Bool.false_eq_true, if_false]
      rw [ih (dst ++ [y])]
      simp only [List.mem_append, List.mem_cons, List.not_mem_nil, or_false]
      constructor
      · rintro ((h | h) | h)
        · exact Or.inl h
        · exact Or.inr (Or.inl h)
        · exact Or.inr (Or.inr h)
      · rintro (h | h | h)
        · exact Or.inl (Or.inl h)
        · exact Or.inl (Or.inr h)
        · exact Or.inr h

theorem mergeStringsL_preserves_dst (dst src : List (List Nat)) (x : List Nat)
    (h : x ∈ dst) : x ∈ mergeStringsL dst src :=
  (mergeStringsL_mem_iff dst src x).mpr (Or.inl h)

theorem mergeStringsL_contains_src (dst src : List (List Nat)) (x : List Nat)
    (h : x ∈ src) : x ∈ mergeStringsL dst src :=
  (mergeStringsL_mem_iff dst src x).mpr (Or.inr h)

theorem mergeStringsL_subset (dst src : List (List Nat)) (x : List Nat)
    (h : x ∈ mergeStringsL dst src) : x ∈ dst ∨ x ∈ src :=
  (mergeStringsL_mem_iff dst src x).mp h

theorem mergeStringsL_idempotent_if_subset (dst src : List (List Nat))
    (hsub : ∀ x, x ∈ src → x ∈ dst) :
    mergeStringsL dst src = dst := by
  induction src generalizing dst with
  | nil => rfl
  | cons y ys ih =>
    unfold mergeStringsL
    have hy : listContainsL dst y = true :=
      (listContainsL_iff dst y).mpr (hsub y (by simp))
    simp only [hy, if_true]
    exact ih dst (fun x hx => hsub x (List.mem_cons_of_mem y hx))

theorem mergeStringsL_example :
    mergeStringsL [asciiL "a", asciiL "b"] [asciiL "b", asciiL "c"] =
      [asciiL "a", asciiL "b", asciiL "c"] := by
  decide

/-- `gobuild_split_path_list` (`;` separator, empty input special-cased). -/
def splitPathListL (text : List Nat) : List (List Nat) :=
  if text = [] then [] else splitInc 59 text

theorem splitPathListL_empty : splitPathListL [] = [] := by
  simp [splitPathListL]

theorem splitPathListL_example :
    splitPathListL (asciiL "a;b") = [asciiL "a", asciiL "b"] := by decide

theorem splitPathListL_semicolon_example :
    splitPathListL (asciiL ";") = [[], []] := by decide

end GoBuild

/-! ## Rust `slicex` helpers (`compat-rust/slicex.x`) -/

namespace SliceX

/-- `slicex_align_to`: both branches return the same stub split. -/
def alignToL (items : List Nat) (alignment : Int) :
    List Nat × List Nat × List Nat :=
  if alignment ≤ 0 then ([], items, []) else ([], items, [])

theorem alignToL_eq (items : List Nat) (alignment : Int) :
    alignToL items alignment = ([], items, []) := by
  unfold alignToL
  split <;> rfl

theorem alignToL_positive (items : List Nat) (alignment : Int) (h : 0 < alignment) :
    alignToL items alignment = ([], items, []) := alignToL_eq items alignment

theorem alignToL_nonpositive (items : List Nat) (alignment : Int)
    (h : alignment ≤ 0) :
    alignToL items alignment = ([], items, []) := alignToL_eq items alignment

/-- `slicex_new_uninit_slice` neutral element for negative lengths. -/
def newUninitSlice (length : Int) : List (Option Nat) :=
  List.replicate length.toNat none

theorem newUninitSlice_length (length : Int) :
    (newUninitSlice length).length = length.toNat := by
  simp [newUninitSlice]

theorem newUninitSlice_nonpositive (length : Int) (h : length ≤ 0) :
    newUninitSlice length = [] := by
  unfold newUninitSlice
  have hto : length.toNat = 0 := by omega
  rw [hto]
  rfl

theorem newUninitSlice_positive_length (length : Int) (h : 0 < length) :
    (newUninitSlice length).length = length.toNat :=
  newUninitSlice_length length

theorem newUninitSlice_mem_iff (length : Int) (x : Option Nat) :
    x ∈ newUninitSlice length ↔ x = none ∧ length.toNat ≠ 0 := by
  unfold newUninitSlice
  constructor
  · intro h
    rw [List.mem_replicate] at h
    rcases h with ⟨hne, hx⟩
    exact ⟨hx, hne⟩
  · rintro ⟨rfl, hne⟩
    exact List.mem_replicate.mpr ⟨hne, rfl⟩

inductive SliceListRes
  | ok (value : List (Option Nat))
  | invalid
  deriving DecidableEq

def tryNewUninitSlice (length : Int) : SliceListRes :=
  if length < 0 then .invalid else .ok (newUninitSlice length)

theorem tryNewUninitSlice_negative (length : Int) (h : length < 0) :
    tryNewUninitSlice length = .invalid := by
  simp [tryNewUninitSlice, h]

theorem tryNewUninitSlice_nonnegative (length : Int) (h : 0 ≤ length) :
    tryNewUninitSlice length = .ok (newUninitSlice length) := by
  unfold tryNewUninitSlice
  have hnot : ¬ length < 0 := by omega
  simp [hnot]

theorem tryNewUninitSlice_ok_length (length : Int) (h : 0 ≤ length) :
    tryNewUninitSlice length = .ok (newUninitSlice length) ∧
    (newUninitSlice length).length = length.toNat :=
  ⟨tryNewUninitSlice_nonnegative length h, newUninitSlice_length length⟩

inductive AssumeInitRes
  | ok (values : List Nat)
  | uninit
  deriving DecidableEq

def assumeInitList : List (Option Nat) → AssumeInitRes
  | [] => .ok []
  | none :: _ => .uninit
  | some v :: rest =>
      match assumeInitList rest with
      | .ok vs => .ok (v :: vs)
      | .uninit => .uninit

theorem assumeInitList_nil : assumeInitList [] = .ok [] := rfl

theorem assumeInitList_none_head (rest : List (Option Nat)) :
    assumeInitList (none :: rest) = .uninit := rfl

theorem assumeInitList_some_nil (v : Nat) :
    assumeInitList [some v] = .ok [v] := rfl

theorem assumeInitList_first_none (rest : List (Option Nat)) (v : Nat) :
    assumeInitList (some v :: none :: rest) = .uninit := by
  simp [assumeInitList]

theorem assumeInitList_allSome_ok (slots : List (Option Nat))
    (hall : ∀ x ∈ slots, ∃ v, x = some v) :
    ∃ vs, assumeInitList slots = .ok vs ∧ vs.length = slots.length := by
  induction slots with
  | nil => exact ⟨[], rfl, rfl⟩
  | cons x xs ih =>
    rcases hall x (by simp) with ⟨v, rfl⟩
    have htail : ∀ y ∈ xs, ∃ w, y = some w := by
      intro y hy
      exact hall y (by simp [hy])
    rcases ih htail with ⟨vs, hres, hlen⟩
    refine ⟨v :: vs, ?_, ?_⟩
    · simp [assumeInitList, hres]
    · simp [hlen]

theorem assumeInitList_example :
    assumeInitList [some 1, some 2] = .ok [1, 2] := rfl

def assumeInitDrop (slots : List (Option Nat)) : List (Option Nat) :=
  List.replicate slots.length none

theorem assumeInitDrop_length (slots : List (Option Nat)) :
    (assumeInitDrop slots).length = slots.length := by
  simp [assumeInitDrop]

theorem assumeInitDrop_mem (slots : List (Option Nat)) (x : Option Nat) :
    x ∈ assumeInitDrop slots ↔ x = none ∧ slots.length ≠ 0 := by
  unfold assumeInitDrop
  constructor
  · intro h
    rw [List.mem_replicate] at h
    rcases h with ⟨hne, hx⟩
    exact ⟨hx, hne⟩
  · rintro ⟨rfl, hne⟩
    exact List.mem_replicate.mpr ⟨hne, rfl⟩

def fromRefL (v : Nat) : List Nat := [v]
def fromMutL (v : Nat) : List Nat := [v]

theorem fromRefL_length (v : Nat) : (fromRefL v).length = 1 := rfl
theorem fromRefL_mem_iff (v x : Nat) : x ∈ fromRefL v ↔ x = v := by
  simp [fromRefL]
theorem fromMutL_eq_fromRefL (v : Nat) : fromMutL v = fromRefL v := rfl

structure PtrL where
  items : List Nat
  pos : Nat
  deriving DecidableEq, Repr

/-- `slicex_from_raw_parts`: take `length` items from `ptr.pos`. -/
def fromRawPartsL (ptr : PtrL) (length : Int) : List Nat :=
  (ptr.items.drop ptr.pos).take length.toNat

theorem fromRawPartsL_zero (ptr : PtrL) : fromRawPartsL ptr 0 = [] := by
  simp [fromRawPartsL]

theorem fromRawPartsL_negative (ptr : PtrL) (length : Int) (h : length < 0) :
    fromRawPartsL ptr length = [] := by
  unfold fromRawPartsL
  have hto : length.toNat = 0 := by omega
  simp [hto]

theorem fromRawPartsL_length (ptr : PtrL) (length : Int)
    (h0 : 0 ≤ length)
    (hbound : ptr.pos + length.toNat ≤ ptr.items.length) :
    (fromRawPartsL ptr length).length = length.toNat := by
  unfold fromRawPartsL
  rw [List.length_take, List.length_drop]
  have hle : length.toNat ≤ ptr.items.length - ptr.pos := by omega
  exact Nat.min_eq_left hle

theorem fromRawPartsL_mem (ptr : PtrL) (length : Int) (x : Nat)
    (h : x ∈ fromRawPartsL ptr length) : x ∈ ptr.items := by
  unfold fromRawPartsL at h
  have hdrop : x ∈ ptr.items.drop ptr.pos := List.mem_of_mem_take h
  exact List.mem_of_mem_drop hdrop

def fromPtrRangeL (first last : PtrL) : List Nat :=
  fromRawPartsL first ((last.pos : Int) - (first.pos : Int))

theorem fromPtrRangeL_same (ptr : PtrL) : fromPtrRangeL ptr ptr = [] := by
  unfold fromPtrRangeL
  have hz : (ptr.pos : Int) - (ptr.pos : Int) = 0 := by omega
  rw [hz]
  exact fromRawPartsL_zero ptr

theorem fromPtrRangeL_negative (first last : PtrL) (h : last.pos < first.pos) :
    fromPtrRangeL first last = [] := by
  unfold fromPtrRangeL
  apply fromRawPartsL_negative
  omega

/-- Indexed element lookup with explicit negative-index rejection. -/
def intIndexGet (items : List Nat) (i : Int) : Option Nat :=
  if i < 0 then none else items[i.toNat]?

/-- `slicex_get_disjoint_mut`: rejects out-of-bounds and duplicate indices. -/
def getDisjointMutAux (items : List Nat) : List Int → Option (List (List Nat))
  | [] => some []
  | i :: is =>
      match intIndexGet items i with
      | none => none
      | some v =>
          if decide (i ∈ is) then none
          else
            match getDisjointMutAux items is with
            | some rest => some ([v] :: rest)
            | none => none

def getDisjointMutL (items : List Nat) (indices : List Int) :
    Option (List (List Nat)) :=
  getDisjointMutAux items indices

theorem getDisjointMutL_nil (items : List Nat) :
    getDisjointMutL items [] = some [] := rfl

theorem intIndexGet_none_of_oob (items : List Nat) (i : Int)
    (h : i < 0 ∨ items.length ≤ i.toNat) :
    intIndexGet items i = none := by
  unfold intIndexGet
  by_cases hneg : i < 0
  · simp [hneg]
  · have hle : items.length ≤ i.toNat := by
      rcases h with h | h
      · omega
      · exact h
    have hn : items[i.toNat]? = none := List.getElem?_eq_none (by omega)
    simp [hneg, hn]

theorem intIndexGet_zero_cons (x : Nat) (tail : List Nat) :
    intIndexGet (x :: tail) 0 = some x := by
  unfold intIndexGet
  have hnot : ¬ (0 : Int) < 0 := by omega
  simp [hnot]

theorem getDisjointMutL_oob_head (items : List Nat) (i : Int)
    (is : List Int) (h : ¬ (0 ≤ i ∧ i.toNat < items.length)) :
    getDisjointMutL items (i :: is) = none := by
  have hoor : i < 0 ∨ items.length ≤ i.toNat := by omega
  unfold getDisjointMutL
  simp [getDisjointMutAux, intIndexGet_none_of_oob items i hoor]

theorem getDisjointMutL_oob_examples :
    getDisjointMutL [10, 20] [-1] = none ∧
    getDisjointMutL [10, 20] [2] = none := by
  decide

theorem getDisjointMutL_valid_example :
    getDisjointMutL [10, 20] [1, 0] = some [[20], [10]] := by
  decide

/-- Duplicate-index regression: duplicate indices are rejected. -/
theorem getDisjointMutL_duplicate_zero (x : Nat) (tail : List Nat) :
    getDisjointMutL (x :: tail) [0, 0] = none := by
  unfold getDisjointMutL
  change getDisjointMutAux (x :: tail) ((0 : Int) :: (0 : Int) :: []) = none
  unfold getDisjointMutAux
  rw [intIndexGet_zero_cons]
  have hdec : decide ((0 : Int) ∈ [(0 : Int)]) = true := by decide
  simp [hdec]

theorem getDisjointMutAux_duplicate_in_tail (items : List Nat) (i : Int)
    (is : List Int) (hmem : i ∈ is) :
    getDisjointMutAux items (i :: is) = none := by
  unfold getDisjointMutAux
  cases hget : intIndexGet items i with
  | none => simp [hget]
  | some v =>
      have hdec : decide (i ∈ is) = true := decide_eq_true hmem
      simp [hget, hdec]

theorem getDisjointMutL_duplicate_example :
    getDisjointMutL [10, 20] [0, 0] = none ∧
    getDisjointMutL [10, 20] [1, 0, 1] = none := by
  decide

/-- Output length equals number of indices when all are in bounds. -/
theorem getDisjointMutAux_length (items : List Nat) (indices : List Int)
    (out : List (List Nat))
    (h : getDisjointMutAux items indices = some out) :
    out.length = indices.length := by
  induction indices generalizing out with
  | nil =>
    simp [getDisjointMutAux] at h
    subst h
    rfl
  | cons i is ih =>
    unfold getDisjointMutAux at h
    cases hg : intIndexGet items i with
    | none => simp [hg] at h
    | some v =>
      by_cases hdup : i ∈ is
      · have hdec : decide (i ∈ is) = true := decide_eq_true hdup
        simp [hg, hdec] at h
      · have hdec : decide (i ∈ is) = false := decide_eq_false hdup
        cases hrest : getDisjointMutAux items is with
        | none => simp [hg, hdec, hrest] at h
        | some rest =>
          simp [hg, hdec, hrest] at h
          subst out
          simp [ih rest hrest]

/-- `slicex_array_transpose` unzips a list of pairs. -/
def arrayTransposeL : List (Nat × Nat) → List Nat × List Nat
  | [] => ([], [])
  | (a, b) :: rest =>
      let res := arrayTransposeL rest
      (a :: res.1, b :: res.2)

theorem arrayTransposeL_nil : arrayTransposeL [] = ([], []) := rfl

theorem arrayTransposeL_lengths (items : List (Nat × Nat)) :
    (arrayTransposeL items).1.length = items.length ∧
    (arrayTransposeL items).2.length = items.length := by
  induction items with
  | nil => simp [arrayTransposeL]
  | cons p rest ih =>
    rcases p with ⟨a, b⟩
    simp [arrayTransposeL, ih]

theorem arrayTransposeL_fst_mem (items : List (Nat × Nat)) (a : Nat) :
    a ∈ (arrayTransposeL items).1 ↔ ∃ b, (a, b) ∈ items := by
  induction items with
  | nil => simp [arrayTransposeL]
  | cons p rest ih =>
    rcases p with ⟨x, y⟩
    simp [arrayTransposeL, ih, List.mem_cons]
    constructor
    · rintro (h | ⟨b, hb⟩)
      · exact ⟨y, Or.inl ⟨h, rfl⟩⟩
      · exact ⟨b, Or.inr hb⟩
    · rintro ⟨b, ⟨hax, hby⟩ | h⟩
      · exact Or.inl hax
      · exact Or.inr ⟨b, h⟩

theorem arrayTransposeL_snd_mem (items : List (Nat × Nat)) (b : Nat) :
    b ∈ (arrayTransposeL items).2 ↔ ∃ a, (a, b) ∈ items := by
  induction items with
  | nil => simp [arrayTransposeL]
  | cons p rest ih =>
    rcases p with ⟨x, y⟩
    simp [arrayTransposeL, ih, List.mem_cons]
    constructor
    · rintro (h | ⟨a, ha⟩)
      · exact ⟨x, Or.inl ⟨rfl, h⟩⟩
      · exact ⟨a, Or.inr ha⟩
    · rintro ⟨a, ⟨hax, hby⟩ | h⟩
      · exact Or.inl hby
      · exact Or.inr ⟨a, h⟩

theorem arrayTransposeL_example :
    arrayTransposeL [(1, 3), (2, 4)] = ([1, 2], [3, 4]) := by
  decide

/-- `slicex_array_from_fn`. -/
def arrayFromFnL (count : Int) (make : Nat → Nat) : List Nat :=
  (List.range count.toNat).map make

theorem arrayFromFnL_nonpositive (count : Int) (make : Nat → Nat)
    (h : count ≤ 0) :
    arrayFromFnL count make = [] := by
  unfold arrayFromFnL
  have hto : count.toNat = 0 := by omega
  simp [hto]

theorem arrayFromFnL_length (count : Int) (make : Nat → Nat) :
    (arrayFromFnL count make).length = count.toNat := by
  simp [arrayFromFnL]

theorem arrayFromFnL_mem_iff (count : Int) (make : Nat → Nat) (x : Nat) :
    x ∈ arrayFromFnL count make ↔
      ∃ i, i < count.toNat ∧ make i = x := by
  simp [arrayFromFnL, List.mem_map, List.mem_range]

theorem arrayFromFnL_example :
    arrayFromFnL 3 (fun i => i * 2) = [0, 2, 4] := by
  decide

end SliceX

/-! ## Rust `str2x` pattern/iterator helpers (`compat-rust/str2x.x`) -/

namespace Str2X

/-- `str2x_string_try_reserve` capacity overflow check. -/
inductive ReserveRes
  | ok
  | overflow
  deriving DecidableEq

def tryReserveL (textLen additional : Int) : ReserveRes :=
  if additional < 0 ∨ additional > 9223372036854775807 - textLen then
    .overflow
  else .ok

theorem tryReserveL_negative (textLen additional : Int) (h : additional < 0) :
    tryReserveL textLen additional = .overflow := by
  unfold tryReserveL
  have hor : additional < 0 ∨ additional > 9223372036854775807 - textLen := Or.inl h
  simp [hor]

theorem tryReserveL_tooBig (textLen additional : Int)
    (h : additional > 9223372036854775807 - textLen) :
    tryReserveL textLen additional = .overflow := by
  unfold tryReserveL
  have hor : additional < 0 ∨ additional > 9223372036854775807 - textLen := Or.inr h
  simp [hor]

theorem tryReserveL_ok_iff (textLen additional : Int) :
    tryReserveL textLen additional = .ok ↔
      0 ≤ additional ∧ additional ≤ 9223372036854775807 - textLen := by
  unfold tryReserveL
  by_cases h : additional < 0 ∨ additional > 9223372036854775807 - textLen
  · have hnot : ¬ (0 ≤ additional ∧ additional ≤ 9223372036854775807 - textLen) := by
      rcases h with h | h <;> omega
    simp [h, hnot]
  · have hok : 0 ≤ additional ∧ additional ≤ 9223372036854775807 - textLen := by
      have h1 : ¬ additional < 0 := fun hh => h (Or.inl hh)
      have h2 : ¬ additional > 9223372036854775807 - textLen := fun hh => h (Or.inr hh)
      omega
    simp [h, hok]

theorem tryReserveL_exact_max_zero :
    tryReserveL 0 9223372036854775807 = .ok := by decide

theorem tryReserveL_over_max_zero :
    tryReserveL 0 9223372036854775808 = .overflow := by decide

theorem tryReserveL_exact_eq (textLen additional : Int) :
    tryReserveL textLen additional =
      (if additional < 0 ∨ additional > 9223372036854775807 - textLen then
        .overflow else .ok) := rfl

/-- 16-bit byte swap used by `str2x_string_from_utf16be`. -/
def swap16Unit (u : Nat) : Nat :=
  (u % 256) * 256 + (u / 256) % 256

theorem swap16Unit_range (u : Nat) (h : u < 65536) :
    swap16Unit u < 65536 := by
  unfold swap16Unit
  have hlo : u % 256 < 256 := Nat.mod_lt u (by decide)
  have hhi : (u / 256) % 256 < 256 := Nat.mod_lt _ (by decide)
  omega

theorem swap16Unit_example_A :
    swap16Unit 4660 = 13330 := by decide

theorem swap16Unit_example_FF :
    swap16Unit 255 = 65280 := by decide

theorem swap16Unit_example_FFFF :
    swap16Unit 65535 = 65535 := by decide

def fromUtf16BEL (units : List Nat) : List Nat :=
  units.map swap16Unit

theorem fromUtf16BEL_length (units : List Nat) :
    (fromUtf16BEL units).length = units.length := by
  simp [fromUtf16BEL]

theorem fromUtf16BEL_nil : fromUtf16BEL [] = [] := rfl

theorem fromUtf16BEL_example :
    fromUtf16BEL [4660, 255] = [13330, 65280] := by decide

/-- `str2x_string_drain_as_str` on valid non-negative bounds. -/
def splitAtL (l : List Nat) (n : Int) : List Nat × List Nat :=
  (l.take n.toNat, l.drop n.toNat)

def stringDrainAsStrL (text : List Nat) (start stop : Int) : List Nat :=
  let rest := (splitAtL text start).2
  (splitAtL rest (stop - start)).1

def stringDrainAsStrNat (text : List Nat) (start stop : Nat) : List Nat :=
  (text.drop start).take (stop - start)

theorem stringDrainAsStrL_eq_nat (text : List Nat) (start stop : Int)
    (hstart : 0 ≤ start) (hstop : start ≤ stop) :
    stringDrainAsStrL text start stop =
      stringDrainAsStrNat text start.toNat stop.toNat := by
  unfold stringDrainAsStrL splitAtL stringDrainAsStrNat
  have htoDiff : (stop - start).toNat = stop.toNat - start.toNat := by omega
  rw [htoDiff]

theorem stringDrainAsStrNat_empty (text : List Nat) (start : Nat) :
    stringDrainAsStrNat text start start = [] := by
  simp [stringDrainAsStrNat]

theorem stringDrainAsStrNat_length (text : List Nat) (start stop : Nat)
    (hle : stop ≤ text.length) (horder : start ≤ stop) :
    (stringDrainAsStrNat text start stop).length = stop - start := by
  unfold stringDrainAsStrNat
  rw [List.length_take, List.length_drop]
  have hle' : stop - start ≤ text.length - start := by omega
  rw [Nat.min_eq_left hle']

theorem stringDrainAsStrNat_full (text : List Nat) :
    stringDrainAsStrNat text 0 text.length = text := by
  simp [stringDrainAsStrNat]

theorem stringDrainAsStrNat_mem (text : List Nat) (start stop : Nat) (x : Nat)
    (h : x ∈ stringDrainAsStrNat text start stop) : x ∈ text := by
  unfold stringDrainAsStrNat at h
  exact List.mem_of_mem_drop (List.mem_of_mem_take h)

theorem stringDrainAsStrL_full (text : List Nat) :
    stringDrainAsStrL text 0 (text.length : Int) = text := by
  have h := stringDrainAsStrL_eq_nat text 0 (text.length : Int) (by omega) (by omega)
  rw [h]
  have hto0 : (0 : Int).toNat = 0 := rfl
  have htoLen : ((text.length : Int)).toNat = text.length :=
    Int.toNat_natCast text.length
  rw [hto0, htoLen]
  exact stringDrainAsStrNat_full text

structure StringIntoChars where
  text : List Nat
  deriving DecidableEq

def intoCharsL (text : List Nat) : StringIntoChars := ⟨text⟩

theorem intoChars_as_str (c : StringIntoChars) : c.text = c.text := rfl

theorem intoChars_as_str_eq (text : List Nat) :
    (intoCharsL text).text = text := rfl

structure FromUtf8ErrorL where
  data : List Nat
  validUpTo : Int
  deriving DecidableEq

structure Utf8ErrorL where
  validUpTo : Int
  errorLen : Int
  deriving DecidableEq

def fromUtf8ErrorNew (data : List Nat) (validUpTo : Int) : FromUtf8ErrorL :=
  { data := data, validUpTo := validUpTo }

def fromUtf8ErrorUtf8 (e : FromUtf8ErrorL) : Utf8ErrorL :=
  { validUpTo := e.validUpTo, errorLen := 0 }

theorem fromUtf8ErrorUtf8_errorLen_zero (e : FromUtf8ErrorL) :
    (fromUtf8ErrorUtf8 e).errorLen = 0 := rfl

theorem fromUtf8ErrorNew_data (data : List Nat) (validUpTo : Int) :
    (fromUtf8ErrorNew data validUpTo).data = data ∧
    (fromUtf8ErrorNew data validUpTo).validUpTo = validUpTo := by
  simp [fromUtf8ErrorNew]

def remainderL {α : Type} (v : α) : α := v

theorem remainderL_id {α : Type} (v : α) : remainderL v = v := rfl

/-- `str2x_string_from_raw_parts`: prefix of the given byte list. -/
def stringFromRawPartsL (data : List Nat) (length : Int) : List Nat :=
  data.take length.toNat

theorem stringFromRawPartsL_nonpositive (data : List Nat) (length : Int)
    (h : length ≤ 0) :
    stringFromRawPartsL data length = [] := by
  unfold stringFromRawPartsL
  have hto : length.toNat = 0 := by omega
  simp [hto]

theorem stringFromRawPartsL_length (data : List Nat) (length : Int)
    (h0 : 0 ≤ length) (hle : length.toNat ≤ data.length) :
    (stringFromRawPartsL data length).length = length.toNat := by
  unfold stringFromRawPartsL
  rw [List.length_take, Nat.min_eq_left hle]

theorem stringFromRawPartsL_mem (data : List Nat) (length : Int) (x : Nat)
    (h : x ∈ stringFromRawPartsL data length) : x ∈ data := by
  unfold stringFromRawPartsL at h
  exact List.mem_of_mem_take h

theorem stringFromRawPartsL_full (data : List Nat) :
    stringFromRawPartsL data (data.length : Int) = data := by
  unfold stringFromRawPartsL
  have hto : ((data.length : Int)).toNat = data.length := Int.toNat_natCast data.length
  rw [hto]
  exact List.take_length

/-- Pattern prefix/suffix delegation helpers. -/
def patternIsPrefixOfL (pattern text : List Nat) : Bool :=
  startsWithL pattern text

def patternIsSuffixOfL (pattern text : List Nat) : Bool :=
  endsWithL text pattern

def patternStripPrefixOfL (pattern text : List Nat) : List Nat :=
  if startsWithL pattern text then text.drop pattern.length else text

def patternStripSuffixOfL (pattern text : List Nat) : List Nat :=
  if endsWithL text pattern then text.take (text.length - pattern.length) else text

theorem patternIsPrefixOfL_iff (pattern text : List Nat) :
    patternIsPrefixOfL pattern text = true ↔
      ∃ rest, text = pattern ++ rest :=
  startsWithL_iff pattern text

theorem patternIsSuffixOfL_iff (pattern text : List Nat) :
    patternIsSuffixOfL pattern text = true ↔
      ∃ pre, text = pre ++ pattern :=
  endsWithL_iff text pattern

theorem patternStripPrefixOfL_prefix (pattern rest : List Nat) :
    patternStripPrefixOfL pattern (pattern ++ rest) = rest := by
  unfold patternStripPrefixOfL
  simp [startsWithL_append, List.drop_left]

theorem patternStripPrefixOfL_nonprefix (pattern text : List Nat)
    (h : startsWithL pattern text = false) :
    patternStripPrefixOfL pattern text = text := by
  simp [patternStripPrefixOfL, h]

theorem patternStripSuffixOfL_suffix (pre pattern : List Nat) :
    patternStripSuffixOfL pattern (pre ++ pattern) = pre := by
  unfold patternStripSuffixOfL
  have he : endsWithL (pre ++ pattern) pattern = true := endsWithL_append pre pattern
  have hlen : (pre ++ pattern).length - pattern.length = pre.length := by
    simp [List.length_append]
  simp [he, hlen]

theorem patternStripSuffixOfL_nonsuffix (pattern text : List Nat)
    (h : endsWithL text pattern = false) :
    patternStripSuffixOfL pattern text = text := by
  simp [patternStripSuffixOfL, h]

/-- Simple substring search model matching `strings.find_from` from position 0
of the supplied suffix (equivalent for reachable searcher positions). -/
def findFromSimple (needle : List Nat) : List Nat → Option Nat
  | [] => if needle = [] then some 0 else none
  | c :: cs =>
      if startsWithL needle (c :: cs) then some 0
      else
        match findFromSimple needle cs with
        | some k => some (k + 1)
        | none => none

theorem findFromSimple_emptyNeedle (haystack : List Nat) :
    findFromSimple [] haystack = some 0 := by
  induction haystack with
  | nil => simp [findFromSimple]
  | cons c cs ih =>
    simp [findFromSimple, startsWithL_nil]

structure StrSearcher where
  haystack : List Nat
  pattern : List Nat
  position : Nat
  matched : Bool
  deriving DecidableEq

def searcherNextL (s : StrSearcher) : Option Nat × StrSearcher :=
  if s.matched then (none, s)
  else
    match findFromSimple s.pattern (s.haystack.drop s.position) with
    | some k =>
        let found := s.position + k
        (some found,
         { s with position := found + 1,
                  matched := decide (s.pattern = []) })
    | none => (none, { s with matched := true })

theorem searcherNextL_matched (s : StrSearcher) (h : s.matched = true) :
    searcherNextL s = (none, s) := by
  simp [searcherNextL, h]

theorem searcherNextL_found (s : StrSearcher) (k : Nat)
    (hm : s.matched = false)
    (hf : findFromSimple s.pattern (s.haystack.drop s.position) = some k) :
    (searcherNextL s).1 = some (s.position + k) ∧
    (searcherNextL s).2.position = s.position + k + 1 ∧
    (searcherNextL s).2.matched = decide (s.pattern = []) := by
  unfold searcherNextL
  simp [hm, hf]

theorem searcherNextL_none (s : StrSearcher)
    (hm : s.matched = false)
    (hf : findFromSimple s.pattern (s.haystack.drop s.position) = none) :
    (searcherNextL s).1 = none ∧
    (searcherNextL s).2.matched = true ∧
    (searcherNextL s).2.position = s.position := by
  unfold searcherNextL
  simp [hm, hf]

theorem searcherNextL_emptyPattern (s : StrSearcher) (hm : s.matched = false) :
    (searcherNextL { s with pattern := [] }).1 = some s.position ∧
    (searcherNextL { s with pattern := [] }).2.matched = true := by
  unfold searcherNextL
  simp [hm, findFromSimple_emptyNeedle]

theorem searcherNextL_after_empty (s : StrSearcher) (hm : s.matched = false) :
    (searcherNextL (searcherNextL { s with pattern := [] }).2).1 = none := by
  have h := searcherNextL_emptyPattern s hm
  have hstate : (searcherNextL { s with pattern := [] }).2.matched = true := h.2
  have hnext := searcherNextL_matched (searcherNextL { s with pattern := [] }).2 hstate
  rw [hnext]

theorem searcherNextL_overlap_example :
    let s0 : StrSearcher :=
      { haystack := [97, 97, 97], pattern := [97], position := 0, matched := false }
    let r1 := searcherNextL s0
    let r2 := searcherNextL r1.2
    r1.1 = some 0 ∧ r1.2.position = 1 ∧
    r2.1 = some 1 ∧ r2.2.position = 2 := by
  decide

def reverseSearcherNextBackL (_ : StrSearcher) : Option Nat := none

theorem reverseSearcherNextBackL_none (s : StrSearcher) :
    reverseSearcherNextBackL s = none := rfl

end Str2X

/-! ## Go `constant` helpers (`compat-go/goconstant.x`) -/

namespace GoConstant

def unknownKind : Nat := 0
def boolKind : Nat := 1
def stringKind : Nat := 2
def intKind : Nat := 3
def floatKind : Nat := 4
def complexKind : Nat := 5

/-- Small decimal formatter used to model `bigint.to_string` on Int values. -/
def natDigitsFuel : Nat → Nat → List Nat
  | 0, n => [48 + n % 10]
  | k + 1, n =>
      if n < 10 then [48 + n]
      else natDigitsFuel k (n / 10) ++ [48 + n % 10]

def natToStrL (n : Nat) : List Nat := natDigitsFuel n n

def intToStrL (z : Int) : List Nat :=
  if z < 0 then 45 :: natToStrL (-z).toNat else natToStrL z.toNat

theorem intToStrL_zero : intToStrL 0 = [48] := by decide
theorem intToStrL_42 : intToStrL 42 = [52, 50] := by decide
theorem intToStrL_neg7 : intToStrL (-7) = [45, 55] := by decide

theorem natDigitsFuel_nonempty (fuel n : Nat) : natDigitsFuel fuel n ≠ [] := by
  cases fuel with
  | zero => simp [natDigitsFuel]
  | succ k =>
    unfold natDigitsFuel
    by_cases h : n < 10
    · simp [h]
    · simp only [h, if_false]
      intro hnil
      have hlen := congrArg List.length hnil
      simp at hlen

theorem intToStrL_nonempty (z : Int) : intToStrL z ≠ [] := by
  unfold intToStrL
  by_cases h : z < 0
  · simp [h]
  · simp only [h, if_false]
    exact natDigitsFuel_nonempty _ _

def pow10Aux : Nat → Int
  | 0 => 1
  | k + 1 => pow10Aux k * 10

def pow10L (exponent : Int) : Int :=
  if exponent ≤ 0 then 1 else pow10Aux exponent.toNat

theorem pow10Aux_pos (n : Nat) : 0 < pow10Aux n := by
  induction n with
  | zero => simp [pow10Aux]
  | succ k ih => simp [pow10Aux, ih]; omega

theorem pow10L_nonpositive (e : Int) (h : e ≤ 0) : pow10L e = 1 := by
  simp [pow10L, h]

theorem pow10L_pos (e : Int) : 0 < pow10L e := by
  unfold pow10L
  split
  · omega
  · exact pow10Aux_pos _

theorem pow10L_examples :
    pow10L 0 = 1 ∧ pow10L 1 = 10 ∧ pow10L 3 = 1000 ∧
    pow10L (-2) = 1 := by
  decide

structure GoConst where
  kind : Nat
  num : Int
  den : Int
  reNum : Int
  reDen : Int
  imNum : Int
  imDen : Int
  text : List Nat
  bval : Bool
  deriving DecidableEq, Repr

def unknownConst : GoConst :=
  { kind := 0, num := 0, den := 1, reNum := 0, reDen := 1,
    imNum := 0, imDen := 1, text := GoBuild.asciiL "unknown", bval := false }

@[simp] theorem unknownConst_kind : unknownConst.kind = 0 := rfl
@[simp] theorem unknownConst_num : unknownConst.num = 0 := rfl
@[simp] theorem unknownConst_den : unknownConst.den = 1 := rfl
@[simp] theorem unknownConst_reNum : unknownConst.reNum = 0 := rfl
@[simp] theorem unknownConst_reDen : unknownConst.reDen = 1 := rfl
@[simp] theorem unknownConst_imNum : unknownConst.imNum = 0 := rfl
@[simp] theorem unknownConst_imDen : unknownConst.imDen = 1 := rfl
@[simp] theorem unknownConst_text : unknownConst.text = GoBuild.asciiL "unknown" := rfl
@[simp] theorem unknownConst_bval : unknownConst.bval = false := rfl

def makeBoolL (b : Bool) : GoConst :=
  { unknownConst with
    kind := 1,
    bval := b,
    text := if b then GoBuild.asciiL "true" else GoBuild.asciiL "false" }

def makeStringL (text : List Nat) : GoConst :=
  { unknownConst with kind := 2, text := text }

def makeInt64L (v : Int) : GoConst :=
  { unknownConst with kind := 3, num := v, text := intToStrL v }

def makeUint64L (v : Int) : GoConst :=
  let mag := if v < 0 then v + 18446744073709551616 else v
  { unknownConst with kind := 3, num := mag, text := intToStrL mag }

theorem makeBoolL_kind (b : Bool) : (makeBoolL b).kind = 1 := rfl
theorem makeBoolL_bval (b : Bool) : (makeBoolL b).bval = b := rfl
theorem makeBoolL_true_text : (makeBoolL true).text = GoBuild.asciiL "true" := rfl
theorem makeBoolL_false_text : (makeBoolL false).text = GoBuild.asciiL "false" := rfl

theorem makeStringL_fields (t : List Nat) :
    (makeStringL t).kind = 2 ∧ (makeStringL t).text = t := by
  simp [makeStringL]

theorem makeInt64L_fields (v : Int) :
    (makeInt64L v).kind = 3 ∧ (makeInt64L v).num = v ∧
    (makeInt64L v).den = 1 ∧ (makeInt64L v).text = intToStrL v := by
  simp [makeInt64L]

theorem makeUint64L_nonneg (v : Int) (h : 0 ≤ v) :
    (makeUint64L v).kind = 3 ∧ (makeUint64L v).num = v ∧
    (makeUint64L v).text = intToStrL v := by
  unfold makeUint64L
  have hnot : ¬ v < 0 := by omega
  simp [hnot]

theorem makeUint64L_neg (v : Int) (h : v < 0) :
    (makeUint64L v).num = v + 18446744073709551616 ∧
    (makeUint64L v).text = intToStrL (v + 18446744073709551616) := by
  unfold makeUint64L
  simp [h]

theorem makeUint64L_minus_one :
    (makeUint64L (-1)).num = 18446744073709551615 := by decide

def ratStringL (num den : Int) : List Nat :=
  if den = 1 ∨ den = 0 then intToStrL num
  else intToStrL num ++ [47] ++ intToStrL den

theorem ratStringL_den_one (num : Int) : ratStringL num 1 = intToStrL num := by
  simp [ratStringL]

theorem ratStringL_den_zero (num : Int) : ratStringL num 0 = intToStrL num := by
  simp [ratStringL]

theorem ratStringL_example :
    ratStringL 1 2 = GoBuild.asciiL "1/2" := by decide

def kindStringL (k : Nat) : List Nat :=
  if k = 0 then GoBuild.asciiL "Unknown"
  else if k = 1 then GoBuild.asciiL "Bool"
  else if k = 2 then GoBuild.asciiL "String"
  else if k = 3 then GoBuild.asciiL "Int"
  else if k = 4 then GoBuild.asciiL "Float"
  else if k = 5 then GoBuild.asciiL "Complex"
  else GoBuild.asciiL "Unknown"

theorem kindStringL_values :
    kindStringL 0 = GoBuild.asciiL "Unknown" ∧
    kindStringL 1 = GoBuild.asciiL "Bool" ∧
    kindStringL 2 = GoBuild.asciiL "String" ∧
    kindStringL 3 = GoBuild.asciiL "Int" ∧
    kindStringL 4 = GoBuild.asciiL "Float" ∧
    kindStringL 5 = GoBuild.asciiL "Complex" := by
  decide

theorem kindStringL_default (k : Nat)
    (h : k ≠ 0 ∧ k ≠ 1 ∧ k ≠ 2 ∧ k ≠ 3 ∧ k ≠ 4 ∧ k ≠ 5) :
    kindStringL k = GoBuild.asciiL "Unknown" := by
  unfold kindStringL
  rcases h with ⟨h0, h1, h2, h3, h4, h5⟩
  simp [h0, h1, h2, h3, h4, h5]

theorem kindStringL_example_99 : kindStringL 99 = GoBuild.asciiL "Unknown" := by decide

def exactStringL (c : GoConst) : List Nat :=
  if c.kind = 0 then GoBuild.asciiL "unknown"
  else if c.kind = 1 then
    if c.bval then GoBuild.asciiL "true" else GoBuild.asciiL "false"
  else if c.kind = 2 then c.text
  else if c.kind = 3 then intToStrL c.num
  else if c.kind = 4 then ratStringL c.num c.den
  else
    [40] ++ ratStringL c.reNum c.reDen ++ [32, 43, 32] ++
      ratStringL c.imNum c.imDen ++ [105, 41]

theorem exactStringL_unknown : exactStringL unknownConst = GoBuild.asciiL "unknown" := by decide
theorem exactStringL_bool_true : exactStringL (makeBoolL true) = GoBuild.asciiL "true" := by decide
theorem exactStringL_bool_false : exactStringL (makeBoolL false) = GoBuild.asciiL "false" := by decide
theorem exactStringL_string (t : List Nat) : exactStringL (makeStringL t) = t := by
  simp [exactStringL, makeStringL]
theorem exactStringL_int (v : Int) :
    exactStringL (makeInt64L v) = intToStrL v := by
  simp [exactStringL, makeInt64L]
theorem exactStringL_complex_example :
    let c := { unknownConst with kind := 5, reNum := 1, reDen := 2, imNum := 3, imDen := 1 }
    exactStringL c = GoBuild.asciiL "(1/2 + 3i)" := by decide

def valueStringL (c : GoConst) : List Nat :=
  if c.kind = 2 then [34] ++ c.text ++ [34] else exactStringL c

theorem valueStringL_string (t : List Nat) :
    valueStringL (makeStringL t) = [34] ++ t ++ [34] := by
  simp [valueStringL, makeStringL]

theorem valueStringL_int (v : Int) :
    valueStringL (makeInt64L v) = exactStringL (makeInt64L v) := by
  simp [valueStringL, makeInt64L, exactStringL]

def toIntL (c : GoConst) : GoConst :=
  if c.kind = 3 then c
  else if c.kind = 4 then
    let q := Int.tdiv c.num c.den
    { unknownConst with kind := 3, num := q, text := intToStrL q }
  else c

theorem toIntL_int (c : GoConst) (h : c.kind = 3) : toIntL c = c := by
  simp [toIntL, h]

theorem toIntL_float (c : GoConst) (h : c.kind = 4) :
    (toIntL c).kind = 3 ∧ (toIntL c).num = Int.tdiv c.num c.den := by
  unfold toIntL
  have hnot3 : c.kind ≠ 3 := by omega
  simp [hnot3, h]

theorem toIntL_other (c : GoConst) (h3 : c.kind ≠ 3) (h4 : c.kind ≠ 4) :
    toIntL c = c := by
  simp [toIntL, h3, h4]

theorem toIntL_example_pos :
    (toIntL { unknownConst with kind := 4, num := 7, den := 2 }).num = 3 := by decide

theorem toIntL_example_neg :
    (toIntL { unknownConst with kind := 4, num := -7, den := 2 }).num = -3 := by decide

def toFloatL (c : GoConst) : GoConst :=
  if c.kind = 4 then c
  else if c.kind = 3 then
    { unknownConst with kind := 4, num := c.num, den := 1, text := ratStringL c.num 1 }
  else c

theorem toFloatL_float (c : GoConst) (h : c.kind = 4) : toFloatL c = c := by
  simp [toFloatL, h]

theorem toFloatL_int (c : GoConst) (h : c.kind = 3) :
    (toFloatL c).kind = 4 ∧ (toFloatL c).num = c.num ∧
    (toFloatL c).den = 1 ∧ (toFloatL c).text = intToStrL c.num := by
  unfold toFloatL
  have hnot4 : c.kind ≠ 4 := by omega
  simp [hnot4, h, ratStringL]

theorem toFloatL_other (c : GoConst) (h3 : c.kind ≠ 3) (h4 : c.kind ≠ 4) :
    toFloatL c = c := by
  simp [toFloatL, h3, h4]

def toComplexL (c : GoConst) : GoConst :=
  if c.kind = 5 then c
  else if c.kind = 3 ∨ c.kind = 4 then
    { unknownConst with kind := 5, reNum := c.num, reDen := if c.kind = 3 then 1 else c.den }
  else c

theorem toComplexL_complex (c : GoConst) (h : c.kind = 5) : toComplexL c = c := by
  simp [toComplexL, h]

theorem toComplexL_int (c : GoConst) (h : c.kind = 3) :
    (toComplexL c).kind = 5 ∧ (toComplexL c).reNum = c.num ∧
    (toComplexL c).reDen = 1 := by
  unfold toComplexL
  have hnot5 : c.kind ≠ 5 := by omega
  simp [hnot5, h]

theorem toComplexL_float (c : GoConst) (h : c.kind = 4) :
    (toComplexL c).kind = 5 ∧ (toComplexL c).reNum = c.num ∧
    (toComplexL c).reDen = c.den := by
  unfold toComplexL
  have hnot5 : c.kind ≠ 5 := by omega
  have hnot3 : c.kind ≠ 3 := by omega
  simp [hnot5, hnot3, h]

theorem toComplexL_other (c : GoConst) (h : c.kind ≠ 3 ∧ c.kind ≠ 4 ∧ c.kind ≠ 5) :
    toComplexL c = c := by
  unfold toComplexL
  rcases h with ⟨h3, h4, h5⟩
  simp [h3, h4, h5]

def signInt (v : Int) : Int :=
  if v < 0 then -1 else if v = 0 then 0 else 1

def signL (c : GoConst) : Int :=
  if c.kind = 3 then signInt c.num
  else if c.kind = 4 then
    let n := signInt c.num
    if n = 0 then 0 else if c.den < 0 then -n else n
  else 0

theorem signInt_bounds (v : Int) : -1 ≤ signInt v ∧ signInt v ≤ 1 := by
  unfold signInt
  by_cases h : v < 0
  · simp [h]
  · by_cases hz : v = 0
    · simp [h, hz]
    · simp [h, hz]

theorem signInt_zero (v : Int) (h : v = 0) : signInt v = 0 := by
  simp [signInt, h]

theorem signInt_pos (v : Int) (h : 0 < v) : signInt v = 1 := by
  unfold signInt
  have h1 : ¬ v < 0 := by omega
  have h2 : ¬ v = 0 := by omega
  simp [h1, h2]

theorem signInt_neg (v : Int) (h : v < 0) : signInt v = -1 := by
  simp [signInt, h]

theorem signL_nonNumeric (c : GoConst) (h3 : c.kind ≠ 3) (h4 : c.kind ≠ 4) :
    signL c = 0 := by
  simp [signL, h3, h4]

theorem signL_int (c : GoConst) (h : c.kind = 3) : signL c = signInt c.num := by
  simp [signL, h]

theorem signL_float_zeroNum (c : GoConst) (h : c.kind = 4) (hz : c.num = 0) :
    signL c = 0 := by
  simp [signL, h, hz, signInt_zero]

theorem signL_float_negDen (c : GoConst) (h : c.kind = 4)
    (hn : c.num > 0) (hd : c.den < 0) :
    signL c = -1 := by
  have hs : signInt c.num = 1 := signInt_pos c.num hn
  unfold signL
  have hnot3 : c.kind ≠ 3 := by omega
  simp [hnot3, h, hs, hd]

theorem signL_bounds (c : GoConst) : -1 ≤ signL c ∧ signL c ≤ 1 := by
  by_cases h3 : c.kind = 3
  · unfold signL
    simp only [if_pos h3]
    exact signInt_bounds c.num
  · by_cases h4 : c.kind = 4
    · unfold signL
      simp only [if_neg h3, if_pos h4]
      have hb := signInt_bounds c.num
      by_cases hn : signInt c.num = 0
      · simp [hn]
      · by_cases hd : c.den < 0
        · simp [hn, hd]; omega
        · simp [hn, hd]; exact hb
    · unfold signL
      simp [h3, h4]

def compareL (a b : GoConst) : Option Int :=
  if a.kind = 3 ∧ b.kind = 3 then
    some (CmpX.compareInt a.num b.num)
  else if (a.kind = 3 ∨ a.kind = 4) ∧ (b.kind = 3 ∨ b.kind = 4) then
    let ad := if a.kind = 3 then 1 else a.den
    let bd := if b.kind = 3 then 1 else b.den
    some (CmpX.compareInt (a.num * bd) (b.num * ad))
  else if a.kind = 2 ∧ b.kind = 2 then
    some (GoSlices.compareList a.text b.text)
  else if a.kind = 1 ∧ b.kind = 1 then
    if a.bval = b.bval then some 0 else if !a.bval then some (-1) else some 1
  else none

theorem compareL_incompatible (a b : GoConst)
    (h1 : ¬ (a.kind = 3 ∧ b.kind = 3))
    (h2 : ¬ ((a.kind = 3 ∨ a.kind = 4) ∧ (b.kind = 3 ∨ b.kind = 4)))
    (h3 : ¬ (a.kind = 2 ∧ b.kind = 2))
    (h4 : ¬ (a.kind = 1 ∧ b.kind = 1)) :
    compareL a b = none := by
  unfold compareL
  simp [h1, h2, h3, h4]

theorem compareL_string_self (a : GoConst) (h : a.kind = 2) :
    compareL a a = some 0 := by
  unfold compareL
  have hnotInt : ¬ (a.kind = 3 ∧ a.kind = 3) := by omega
  have hnotNum : ¬ ((a.kind = 3 ∨ a.kind = 4) ∧ (a.kind = 3 ∨ a.kind = 4)) := by omega
  simp [hnotInt, hnotNum, h, GoSlices.compareList_self]

theorem compareL_int_self (a : GoConst) (h : a.kind = 3) :
    compareL a a = some 0 := by
  unfold compareL
  have hcond : a.kind = 3 ∧ a.kind = 3 := ⟨h, h⟩
  simp only [hcond, if_true]
  unfold CmpX.compareInt
  by_cases hlt : a.num < a.num
  · omega
  · by_cases hgt : a.num > a.num
    · omega
    · simp [hlt, hgt]

theorem compareL_bool_true_false :
    compareL (makeBoolL true) (makeBoolL false) = some 1 := by decide

theorem compareL_bool_false_true :
    compareL (makeBoolL false) (makeBoolL true) = some (-1) := by decide

theorem compareL_bool_self (b : Bool) :
    compareL (makeBoolL b) (makeBoolL b) = some 0 := by
  cases b <;> decide

theorem compareL_ratio_cross :
    let a := { unknownConst with kind := 4, num := 1, den := 2 }
    let b := { unknownConst with kind := 3, num := 1 }
    compareL a b = some (-1) := by decide

def unaryOpL (op : List Nat) (c : GoConst) : GoConst :=
  if op = GoBuild.asciiL "+" then c
  else if op = GoBuild.asciiL "-" then
    if c.kind = 3 then
      { unknownConst with kind := 3, num := -c.num, text := intToStrL (-c.num) }
    else if c.kind = 4 then
      { unknownConst with kind := 4, num := -c.num, den := c.den }
    else if c.kind = 5 then
      { unknownConst with kind := 5, reNum := -c.reNum, reDen := c.reDen, imNum := -c.imNum, imDen := c.imDen }
    else unknownConst
  else if op = GoBuild.asciiL "!" then
    if c.kind = 1 then makeBoolL (!c.bval) else unknownConst
  else unknownConst

theorem unaryOpL_plus (c : GoConst) :
    unaryOpL (GoBuild.asciiL "+") c = c := by
  simp [unaryOpL]

theorem unaryOpL_neg_int (c : GoConst) (h : c.kind = 3) :
    (unaryOpL (GoBuild.asciiL "-") c).kind = 3 ∧
    (unaryOpL (GoBuild.asciiL "-") c).num = -c.num := by
  unfold unaryOpL
  have h1 : ¬ (GoBuild.asciiL "-" = GoBuild.asciiL "+") := by decide
  simp [h1, h]

theorem unaryOpL_not_bool (c : GoConst) (h : c.kind = 1) :
    unaryOpL (GoBuild.asciiL "!") c = makeBoolL (!c.bval) := by
  unfold unaryOpL
  have h1 : ¬ (GoBuild.asciiL "!" = GoBuild.asciiL "+") := by decide
  have h2 : ¬ (GoBuild.asciiL "!" = GoBuild.asciiL "-") := by decide
  simp [h1, h2, h]

theorem unaryOpL_not_nonbool (c : GoConst) (h : c.kind ≠ 1) :
    unaryOpL (GoBuild.asciiL "!") c = unknownConst := by
  unfold unaryOpL
  have h1 : ¬ (GoBuild.asciiL "!" = GoBuild.asciiL "+") := by decide
  have h2 : ¬ (GoBuild.asciiL "!" = GoBuild.asciiL "-") := by decide
  simp [h1, h2, h]

theorem unaryOpL_unknown_op (op : List Nat) (c : GoConst)
    (hp : op ≠ GoBuild.asciiL "+") (hm : op ≠ GoBuild.asciiL "-")
    (hn : op ≠ GoBuild.asciiL "!") :
    unaryOpL op c = unknownConst := by
  unfold unaryOpL
  simp [hp, hm, hn]

def binaryStringOpL (op : List Nat) (x y : GoConst) : GoConst :=
  if x.kind = 2 ∧ y.kind = 2 ∧ op = GoBuild.asciiL "+" then
    makeStringL (x.text ++ y.text)
  else unknownConst

theorem binaryStringOpL_concat (x y : GoConst) (hx : x.kind = 2) (hy : y.kind = 2) :
    (binaryStringOpL (GoBuild.asciiL "+") x y).kind = 2 ∧
    (binaryStringOpL (GoBuild.asciiL "+") x y).text = x.text ++ y.text := by
  unfold binaryStringOpL
  simp [hx, hy, makeStringL]

def binaryBoolOpL (op : List Nat) (x y : GoConst) : GoConst :=
  if x.kind = 1 ∧ y.kind = 1 then
    if op = GoBuild.asciiL "&&" then makeBoolL (x.bval && y.bval)
    else if op = GoBuild.asciiL "||" then makeBoolL (x.bval || y.bval)
    else unknownConst
  else unknownConst

theorem binaryBoolOpL_and (x y : GoConst) (hx : x.kind = 1) (hy : y.kind = 1) :
    binaryBoolOpL (GoBuild.asciiL "&&") x y = makeBoolL (x.bval && y.bval) := by
  unfold binaryBoolOpL
  simp [hx, hy]

theorem binaryBoolOpL_or (x y : GoConst) (hx : x.kind = 1) (hy : y.kind = 1) :
    binaryBoolOpL (GoBuild.asciiL "||") x y = makeBoolL (x.bval || y.bval) := by
  unfold binaryBoolOpL
  have hand : ¬ (GoBuild.asciiL "||" = GoBuild.asciiL "&&") := by decide
  simp [hx, hy, hand]

def numL (c : GoConst) : GoConst :=
  if c.kind = 3 ∨ c.kind = 4 then c
  else if c.kind = 5 then
    { unknownConst with kind := 4, num := c.reNum, den := c.reDen }
  else unknownConst

theorem numL_int_float (c : GoConst) (h : c.kind = 3 ∨ c.kind = 4) :
    numL c = c := by
  simp [numL, h]

theorem numL_complex (c : GoConst) (h : c.kind = 5) :
    (numL c).kind = 4 ∧ (numL c).num = c.reNum ∧ (numL c).den = c.reDen := by
  unfold numL
  have hnot : ¬ (c.kind = 3 ∨ c.kind = 4) := by omega
  simp [hnot, h]

theorem numL_other (c : GoConst) (h3 : c.kind ≠ 3) (h4 : c.kind ≠ 4)
    (h5 : c.kind ≠ 5) :
    numL c = unknownConst := by
  unfold numL
  have hnot : ¬ (c.kind = 3 ∨ c.kind = 4) := by omega
  simp [hnot, h5]

def denomL (c : GoConst) : GoConst :=
  { unknownConst with kind := 3, num := if c.kind = 4 then c.den else 1 }

theorem denomL_kind (c : GoConst) : (denomL c).kind = 3 := rfl

theorem denomL_float (c : GoConst) (h : c.kind = 4) :
    (denomL c).num = c.den := by
  simp [denomL, h]

theorem denomL_nonfloat (c : GoConst) (h : c.kind ≠ 4) :
    (denomL c).num = 1 := by
  simp [denomL, h]

def imagL (c : GoConst) : GoConst :=
  if c.kind = 5 then
    { unknownConst with kind := 4, num := c.imNum, den := c.imDen }
  else makeInt64L 0

theorem imagL_complex (c : GoConst) (h : c.kind = 5) :
    (imagL c).kind = 4 ∧ (imagL c).num = c.imNum ∧ (imagL c).den = c.imDen := by
  simp [imagL, h]

theorem imagL_noncomplex (c : GoConst) (h : c.kind ≠ 5) :
    imagL c = makeInt64L 0 := by
  simp [imagL, h]

def boolValL (c : GoConst) : Option Bool :=
  if c.kind = 1 then some c.bval else none

theorem boolValL_iff (c : GoConst) :
    boolValL c = some c.bval ↔ c.kind = 1 := by
  unfold boolValL
  by_cases h : c.kind = 1 <;> simp [h]

def stringValL (c : GoConst) : Option (List Nat) :=
  if c.kind = 2 then some c.text else none

theorem stringValL_iff (c : GoConst) :
    stringValL c = some c.text ↔ c.kind = 2 := by
  unfold stringValL
  by_cases h : c.kind = 2 <;> simp [h]

def stringLenL (c : GoConst) : Option Nat :=
  if c.kind = 2 then some c.text.length else none

theorem stringLenL_iff (c : GoConst) :
    stringLenL c = some c.text.length ↔ c.kind = 2 := by
  unfold stringLenL
  by_cases h : c.kind = 2 <;> simp [h]

def fitsInt64 (v : Int) : Bool :=
  decide (-(9223372036854775808 : Int) ≤ v ∧ v ≤ 9223372036854775807)

def fitsUint64 (v : Int) : Bool :=
  decide (0 ≤ v ∧ v ≤ 18446744073709551615)

def int64ValL (c : GoConst) : Option Int :=
  if c.kind = 3 then
    if fitsInt64 c.num then some c.num else none
  else if c.kind = 4 ∧ c.den = 1 then
    if fitsInt64 c.num then some c.num else none
  else none

theorem int64ValL_int_inrange (v : Int) (h : fitsInt64 v = true) :
    int64ValL (makeInt64L v) = some v := by
  unfold int64ValL makeInt64L
  simp [h]

theorem int64ValL_int_out (v : Int) (h : fitsInt64 v = false) :
    int64ValL (makeInt64L v) = none := by
  unfold int64ValL makeInt64L
  simp [h]

theorem int64ValL_nonNumeric (c : GoConst) (h3 : c.kind ≠ 3) (h4 : c.kind ≠ 4) :
    int64ValL c = none := by
  unfold int64ValL
  simp [h3, h4]

theorem int64ValL_float_denNotOne (c : GoConst) (h : c.kind = 4 ∧ c.den ≠ 1) :
    int64ValL c = none := by
  unfold int64ValL
  rcases h with ⟨hk, hd⟩
  have hnot3 : c.kind ≠ 3 := by omega
  simp [hnot3, hk, hd]

theorem fitsInt64_examples :
    fitsInt64 0 = true ∧ fitsInt64 (-(9223372036854775808)) = true ∧
    fitsInt64 9223372036854775807 = true ∧
    fitsInt64 9223372036854775808 = false := by
  decide

def uint64ValL (c : GoConst) : Option Int :=
  if c.kind = 3 ∧ 0 ≤ c.num then
    if fitsUint64 c.num then some c.num else none
  else none

theorem uint64ValL_ok (c : GoConst) (hk : c.kind = 3) (h0 : 0 ≤ c.num)
    (hf : fitsUint64 c.num = true) :
    uint64ValL c = some c.num := by
  unfold uint64ValL
  simp [hk, h0, hf]

theorem uint64ValL_negative (c : GoConst) (h : c.num < 0) :
    uint64ValL c = none := by
  unfold uint64ValL
  by_cases hk : c.kind = 3
  · have hnot : ¬ (0 ≤ c.num) := by omega
    simp [hk, hnot]
  · simp [hk]

theorem uint64ValL_float (c : GoConst) (h : c.kind = 4) :
    uint64ValL c = none := by
  unfold uint64ValL
  have hk : c.kind ≠ 3 := by omega
  simp [hk]

def unquoteGo : List Nat → List Nat
  | [] => []
  | 92 :: esc :: rest =>
      (match esc with
        | 110 => 10
        | 116 => 9
        | 114 => 13
        | 92 => 92
        | 34 => 34
        | 39 => 39
        | e => e) :: unquoteGo rest
  | c :: rest => c :: unquoteGo rest

def unquoteL (text : List Nat) : List Nat :=
  if text.length < 2 then text
  else unquoteGo ((text.drop 1).take (text.length - 2))

theorem unquoteL_short (text : List Nat) (h : text.length < 2) :
    unquoteL text = text := by
  simp [unquoteL, h]

theorem unquoteL_nil : unquoteL [] = [] := by simp [unquoteL]
theorem unquoteL_one : unquoteL [97] = [97] := by decide
theorem unquoteL_normal_example :
    unquoteL (GoBuild.asciiL "\"abc\"") = GoBuild.asciiL "abc" := by decide
theorem unquoteL_strips_arbitrary_example :
    unquoteL (GoBuild.asciiL "abc") = GoBuild.asciiL "b" := by decide
theorem unquoteL_newline_example :
    unquoteL (GoBuild.asciiL "\"a\\nb\"") = [97, 10, 98] := by decide
theorem unquoteL_unknown_escape_example :
    unquoteL (GoBuild.asciiL "\"\\q\"") = [113] := by decide
theorem unquoteL_trailing_backslash_example :
    unquoteL (GoBuild.asciiL "\"a\\\"") = [97, 92] := by decide

end GoConstant

/-! ## Rust `bstr` helpers (`compat-rust/bstr.x`) -/

namespace BStr

def hexDigitsFuel : Nat → Nat → List Nat
  | 0, n => [hexDigitNat (n % 16) false]
  | k + 1, n =>
      if n < 16 then [hexDigitNat n false]
      else hexDigitsFuel k (n / 16) ++ [hexDigitNat (n % 16) false]

def hexStrL (n : Nat) : List Nat := hexDigitsFuel n n

def escapeAsciiByteL (value : Nat) : List Nat :=
  if value = 9 then [92, 116]
  else if value = 13 then [92, 114]
  else if value = 10 then [92, 110]
  else if value = 92 then [92, 92]
  else if value = 39 then [92, 39]
  else if value = 34 then [92, 34]
  else if 32 ≤ value ∧ value ≤ 126 then [value]
  else [92, 120, hexDigitNat (value / 16) false,
        hexDigitNat (value % 16) false]

theorem escapeAsciiByteL_tab : escapeAsciiByteL 9 = [92, 116] := by decide
theorem escapeAsciiByteL_cr : escapeAsciiByteL 13 = [92, 114] := by decide
theorem escapeAsciiByteL_lf : escapeAsciiByteL 10 = [92, 110] := by decide
theorem escapeAsciiByteL_backslash : escapeAsciiByteL 92 = [92, 92] := by decide
theorem escapeAsciiByteL_squote : escapeAsciiByteL 39 = [92, 39] := by decide
theorem escapeAsciiByteL_dquote : escapeAsciiByteL 34 = [92, 34] := by decide

theorem escapeAsciiByteL_printable (v : Nat) (hlo : 32 ≤ v) (hhi : v ≤ 126)
    (h9 : v ≠ 9) (h13 : v ≠ 13) (h10 : v ≠ 10) (h92 : v ≠ 92)
    (h39 : v ≠ 39) (h34 : v ≠ 34) :
    escapeAsciiByteL v = [v] := by
  unfold escapeAsciiByteL
  simp [h9, h13, h10, h92, h39, h34, hlo, hhi]

theorem escapeAsciiByteL_hex_examples :
    escapeAsciiByteL 0 = [92, 120, 48, 48] ∧
    escapeAsciiByteL 7 = [92, 120, 48, 55] ∧
    escapeAsciiByteL 127 = [92, 120, 55, 102] ∧
    escapeAsciiByteL 255 = [92, 120, 102, 102] := by
  decide

def escapeUnicodeCharL (code : Nat) : List Nat :=
  [92, 117, 123] ++ hexStrL code ++ [125]

theorem escapeUnicodeCharL_examples :
    escapeUnicodeCharL 65 = GoBuild.asciiL "\\u{41}" ∧
    escapeUnicodeCharL 0 = GoBuild.asciiL "\\u{0}" ∧
    escapeUnicodeCharL 255 = GoBuild.asciiL "\\u{ff}" := by
  decide

/-- Character-indexed slices used by `bstr_slice_chars`. -/
def sliceCharsL (text : List Nat) (start stop : Int) : List Nat :=
  (text.drop start.toNat).take (stop - start).toNat

theorem sliceCharsL_empty (text : List Nat) (start : Int) :
    sliceCharsL text start start = [] := by
  unfold sliceCharsL
  have hsub : start - start = 0 := by omega
  rw [hsub]
  simp

theorem sliceCharsL_length (text : List Nat) (start stop : Int)
    (h0 : 0 ≤ start) (horder : start ≤ stop) (hle : stop ≤ (text.length : Int)) :
    (sliceCharsL text start stop).length = (stop - start).toNat := by
  unfold sliceCharsL
  rw [List.length_take, List.length_drop]
  have hle' : (stop - start).toNat ≤ text.length - start.toNat := by omega
  rw [Nat.min_eq_left hle']

theorem sliceCharsL_full (text : List Nat) :
    sliceCharsL text 0 (text.length : Int) = text := by
  unfold sliceCharsL
  have hto0 : (0 : Int).toNat = 0 := rfl
  have htoLen : ((text.length : Int)).toNat = text.length :=
    Int.toNat_natCast text.length
  have hdiff : ((text.length : Int) - 0).toNat = text.length := by
    have hcast : ((text.length : Int) - 0) = (text.length : Int) := by omega
    rw [hcast, htoLen]
  simp [hto0, hdiff]

def charRangeGetL (text : List Nat) (start stop : Int) : Option (List Nat) :=
  if start < 0 ∨ stop < start ∨ stop > (text.length : Int) then none
  else some (sliceCharsL text start stop)

theorem charRangeGetL_negative (text : List Nat) (start stop : Int)
    (h : start < 0) :
    charRangeGetL text start stop = none := by
  simp [charRangeGetL, h]

theorem charRangeGetL_reversed (text : List Nat) (start stop : Int)
    (h : stop < start) :
    charRangeGetL text start stop = none := by
  simp [charRangeGetL, h]

theorem charRangeGetL_tooLong (text : List Nat) (start stop : Int)
    (h : stop > (text.length : Int)) :
    charRangeGetL text start stop = none := by
  simp [charRangeGetL, h]

theorem charRangeGetL_valid (text : List Nat) (start stop : Int)
    (h0 : 0 ≤ start) (horder : start ≤ stop)
    (hle : stop ≤ (text.length : Int)) :
    charRangeGetL text start stop = some (sliceCharsL text start stop) := by
  unfold charRangeGetL
  have h1 : ¬ start < 0 := by omega
  have h2 : ¬ stop < start := by omega
  have h3 : ¬ stop > (text.length : Int) := by omega
  simp [h1, h2, h3]

theorem charRangeGetL_full (text : List Nat) :
    charRangeGetL text 0 (text.length : Int) = some text := by
  rw [charRangeGetL_valid text 0 (text.length : Int) (by omega) (by omega) (by omega)]
  exact congrArg some (sliceCharsL_full text)

theorem charRangeGetL_empty_range (text : List Nat) (start : Int)
    (h0 : 0 ≤ start) (hle : start ≤ (text.length : Int)) :
    charRangeGetL text start start = some [] := by
  unfold charRangeGetL
  have h1 : ¬ start < 0 := by omega
  have h2 : ¬ start < start := by omega
  have h3 : ¬ start > (text.length : Int) := by omega
  simp [h1, h2, h3, sliceCharsL_empty]

theorem charRangeGetL_example :
    charRangeGetL [97, 98, 99, 100] 1 3 = some [98, 99] := by decide

def sliceNatList (l : List Nat) (start stop : Nat) : List Nat :=
  (l.drop start).take (stop - start)

def stripCircumfixTextL (text pre suf : List Nat) : Option (List Nat) :=
  if startsWithL pre text = false then none
  else if endsWithL text suf = false then none
  else if pre.length + suf.length > text.length then none
  else some (sliceNatList text pre.length (text.length - suf.length))

theorem stripCircumfixTextL_noPre (text pre suf : List Nat)
    (h : startsWithL pre text = false) :
    stripCircumfixTextL text pre suf = none := by
  unfold stripCircumfixTextL
  simp [h]

theorem stripCircumfixTextL_noSuf (text pre suf : List Nat)
    (hpre : startsWithL pre text = true)
    (h : endsWithL text suf = false) :
    stripCircumfixTextL text pre suf = none := by
  unfold stripCircumfixTextL
  simp [hpre, h]

theorem stripCircumfixTextL_some (pre middle suf : List Nat) :
    stripCircumfixTextL (pre ++ middle ++ suf) pre suf = some middle := by
  unfold stripCircumfixTextL
  have hpre : startsWithL pre (pre ++ middle ++ suf) = true := by
    have hassoc : pre ++ middle ++ suf = pre ++ (middle ++ suf) :=
      List.append_assoc pre middle suf
    rw [hassoc]
    exact startsWithL_append pre (middle ++ suf)
  have hsuf : endsWithL (pre ++ middle ++ suf) suf = true := by
    exact endsWithL_append (pre ++ middle) suf
  have hlen : ¬ pre.length + suf.length > (pre ++ middle ++ suf).length := by
    simp [List.length_append]
  have hslice : sliceNatList (pre ++ middle ++ suf) pre.length
      ((pre ++ middle ++ suf).length - suf.length) = middle := by
    unfold sliceNatList
    have hdrop : (pre ++ middle ++ suf).drop pre.length = middle ++ suf := by
      rw [List.append_assoc]
      exact List.drop_left
    have hlen2 : (pre ++ middle ++ suf).length - suf.length - pre.length =
        middle.length := by
      simp [List.length_append]
      omega
    rw [hdrop, hlen2]
    exact List.take_left
  have h1 : ¬ (startsWithL pre (pre ++ middle ++ suf) = false) := by
    rw [hpre]; decide
  rw [if_neg h1]
  have h2 : ¬ (endsWithL (pre ++ middle ++ suf) suf = false) := by
    rw [hsuf]; decide
  rw [if_neg h2]
  rw [if_neg hlen]
  rw [hslice]

theorem stripCircumfixTextL_overlap_example :
    stripCircumfixTextL (GoBuild.asciiL "abc") (GoBuild.asciiL "ab")
      (GoBuild.asciiL "bc") = none := by decide

def intListGet? (l : List Nat) (i : Int) : Option Nat :=
  if i < 0 then none else l[i.toNat]?

def asciiCharAtL (data : List Nat) (index : Int) : Option Nat :=
  match intListGet? data index with
  | none => none
  | some v => if v ≤ 127 then some v else none

theorem asciiCharAtL_negative (data : List Nat) (index : Int) (h : index < 0) :
    asciiCharAtL data index = none := by
  simp [asciiCharAtL, intListGet?, h]

theorem asciiCharAtL_examples :
    asciiCharAtL [65, 200] 0 = some 65 ∧
    asciiCharAtL [65, 200] 1 = none ∧
    asciiCharAtL [65, 200] 2 = none := by
  decide

def isAsciiBytesL (data : List Nat) : Bool :=
  data.all (fun b => decide (b ≤ 127))

theorem isAsciiBytesL_iff (data : List Nat) :
    isAsciiBytesL data = true ↔ ∀ b ∈ data, b ≤ 127 := by
  unfold isAsciiBytesL
  rw [List.all_eq_true]
  simp

theorem isAsciiBytesL_nil : isAsciiBytesL [] = true := by decide
theorem isAsciiBytesL_examples :
    isAsciiBytesL [65, 0, 127] = true ∧ isAsciiBytesL [65, 128] = false := by
  decide

def asAsciiL (data : List Nat) : Option (List Nat) :=
  if isAsciiBytesL data then some data else none

theorem asAsciiL_some (data : List Nat) (h : isAsciiBytesL data = true) :
    asAsciiL data = some data := by
  simp [asAsciiL, h]

theorem asAsciiL_none (data : List Nat) (h : isAsciiBytesL data = false) :
    asAsciiL data = none := by
  simp [asAsciiL, h]

theorem asAsciiL_iff (data : List Nat) :
    asAsciiL data = some data ↔ ∀ b ∈ data, b ≤ 127 := by
  by_cases h : isAsciiBytesL data = true
  · have hp : ∀ b ∈ data, b ≤ 127 := (isAsciiBytesL_iff data).mp h
    unfold asAsciiL
    rw [if_pos h]
    exact ⟨fun _ => hp, fun _ => rfl⟩
  · have hf : isAsciiBytesL data = false := by
      cases hb : isAsciiBytesL data with
      | false => rfl
      | true => exact absurd hb h
    have hnp : ¬ (∀ b ∈ data, b ≤ 127) :=
      fun hp => h ((isAsciiBytesL_iff data).mpr hp)
    unfold asAsciiL
    rw [if_neg h]
    simp [hnp]

def stringInsertL (text : List Nat) (index : Int) (ch : Nat) : Option (List Nat) :=
  if index < 0 ∨ index > (text.length : Int) then none
  else some (text.take index.toNat ++ ch :: text.drop index.toNat)

theorem stringInsertL_negative (text : List Nat) (index : Int) (ch : Nat)
    (h : index < 0) :
    stringInsertL text index ch = none := by
  simp [stringInsertL, h]

theorem stringInsertL_tooLarge (text : List Nat) (index : Int) (ch : Nat)
    (h : index > (text.length : Int)) :
    stringInsertL text index ch = none := by
  simp [stringInsertL, h]

theorem stringInsertL_zero (text : List Nat) (ch : Nat) :
    stringInsertL text 0 ch = some (ch :: text) := by
  unfold stringInsertL
  have hnot : ¬ ((0 : Int) < 0 ∨ (0 : Int) > (text.length : Int)) := by omega
  rw [if_neg hnot]
  simp [List.take_zero, List.drop_zero]

theorem stringInsertL_end (text : List Nat) (ch : Nat) :
    stringInsertL text (text.length : Int) ch = some (text ++ [ch]) := by
  unfold stringInsertL
  have hnot : ¬ ((text.length : Int) < 0 ∨
      (text.length : Int) > (text.length : Int)) := by omega
  rw [if_neg hnot]
  have hto : ((text.length : Int)).toNat = text.length :=
    Int.toNat_natCast text.length
  simp [hto, List.take_length, List.drop_length]

theorem stringInsertL_length (text : List Nat) (index : Int) (ch : Nat)
    (h0 : 0 ≤ index) (hle : index ≤ (text.length : Int)) :
    ∃ out, stringInsertL text index ch = some out ∧ out.length = text.length + 1 := by
  unfold stringInsertL
  have hnot : ¬ (index < 0 ∨ index > (text.length : Int)) := by omega
  rw [if_neg hnot]
  refine ⟨text.take index.toNat ++ ch :: text.drop index.toNat, rfl, ?_⟩
  simp [List.length_append, List.length_take, List.length_drop]
  have hleNat : index.toNat ≤ text.length := by omega
  omega

def stringInsertStrL (text insert : List Nat) (index : Int) : Option (List Nat) :=
  if index < 0 ∨ index > (text.length : Int) then none
  else some (text.take index.toNat ++ insert ++ text.drop index.toNat)

theorem stringInsertStrL_zero (text insert : List Nat) :
    stringInsertStrL text insert 0 = some (insert ++ text) := by
  unfold stringInsertStrL
  have hnot : ¬ ((0 : Int) < 0 ∨ (0 : Int) > (text.length : Int)) := by omega
  rw [if_neg hnot]
  simp [List.take_zero, List.drop_zero]

theorem stringInsertStrL_end (text insert : List Nat) :
    stringInsertStrL text insert (text.length : Int) = some (text ++ insert) := by
  unfold stringInsertStrL
  have hnot : ¬ ((text.length : Int) < 0 ∨
      (text.length : Int) > (text.length : Int)) := by omega
  rw [if_neg hnot]
  have hto : ((text.length : Int)).toNat = text.length :=
    Int.toNat_natCast text.length
  simp [hto, List.take_length, List.drop_length]

theorem stringInsertStrL_length (text insert : List Nat) (index : Int)
    (h0 : 0 ≤ index) (hle : index ≤ (text.length : Int)) :
    ∃ out, stringInsertStrL text insert index = some out ∧
      out.length = text.length + insert.length := by
  unfold stringInsertStrL
  have hnot : ¬ (index < 0 ∨ index > (text.length : Int)) := by omega
  rw [if_neg hnot]
  refine ⟨text.take index.toNat ++ insert ++ text.drop index.toNat, rfl, ?_⟩
  simp [List.length_append, List.length_take, List.length_drop]
  have hleNat : index.toNat ≤ text.length := by omega
  omega

def stringPopL (text : List Nat) : List Nat × Option Nat :=
  match text.getLast? with
  | none => (text, none)
  | some last => (text.dropLast, some last)

theorem stringPopL_nil : stringPopL [] = ([], none) := by simp [stringPopL]

theorem stringPopL_append (pre : List Nat) (last : Nat) :
    stringPopL (pre ++ [last]) = (pre, some last) := by
  unfold stringPopL
  simp [List.getLast?_append, List.dropLast_concat]

theorem stringPopL_example :
    stringPopL [97, 98, 99] = ([97, 98], some 99) := by decide

def stringRemoveNat (text : List Nat) (index : Nat) :
    Option (List Nat × Nat) :=
  match text[index]? with
  | some ch => some (text.take index ++ text.drop (index + 1), ch)
  | none => none

def stringRemoveL (text : List Nat) (index : Int) : Option (List Nat × Nat) :=
  if index < 0 then none else stringRemoveNat text index.toNat

theorem stringRemoveL_negative (text : List Nat) (index : Int) (h : index < 0) :
    stringRemoveL text index = none := by
  simp [stringRemoveL, h]

theorem stringRemoveL_example :
    stringRemoveL [97, 98, 99] 1 = some ([97, 99], 98) := by decide

theorem stringRemoveL_outOfBounds (text : List Nat) (index : Int)
    (h0 : 0 ≤ index) (h : (text.length : Int) ≤ index) :
    stringRemoveL text index = none := by
  unfold stringRemoveL
  have hnot : ¬ index < 0 := by omega
  rw [if_neg hnot]
  unfold stringRemoveNat
  have hle : text.length ≤ index.toNat := by omega
  have hn : text[index.toNat]? = none := List.getElem?_eq_none (by omega)
  simp [hn]

def stringDrainL (text : List Nat) (start stop : Int) :
    Option (List Nat × List Nat) :=
  if start < 0 ∨ stop < start ∨ stop > (text.length : Int) then none
  else
    let s := start.toNat
    let e := stop.toNat
    some (text.take s ++ text.drop e, (text.drop s).take (e - s))

theorem stringDrainL_negative (text : List Nat) (start stop : Int)
    (h : start < 0) :
    stringDrainL text start stop = none := by
  simp [stringDrainL, h]

theorem stringDrainL_reversed (text : List Nat) (start stop : Int)
    (h : stop < start) :
    stringDrainL text start stop = none := by
  simp [stringDrainL, h]

theorem stringDrainL_tooLong (text : List Nat) (start stop : Int)
    (h : stop > (text.length : Int)) :
    stringDrainL text start stop = none := by
  simp [stringDrainL, h]

theorem stringDrainL_full (text : List Nat) :
    stringDrainL text 0 (text.length : Int) = some ([], text) := by
  unfold stringDrainL
  have hnot : ¬ ((0 : Int) < 0 ∨ (text.length : Int) < 0 ∨
      (text.length : Int) > (text.length : Int)) := by omega
  rw [if_neg hnot]
  have hto0 : (0 : Int).toNat = 0 := rfl
  have htoLen : ((text.length : Int)).toNat = text.length :=
    Int.toNat_natCast text.length
  simp [hto0, htoLen]

theorem stringDrainL_empty_range (text : List Nat) (start : Int)
    (h0 : 0 ≤ start) (hle : start ≤ (text.length : Int)) :
    ∃ rest, stringDrainL text start start = some (rest, []) ∧ rest = text := by
  unfold stringDrainL
  have hnot : ¬ (start < 0 ∨ start < start ∨ start > (text.length : Int)) := by omega
  rw [if_neg hnot]
  have hsub : start.toNat - start.toNat = 0 := by omega
  have htake : (text.drop start.toNat).take (start.toNat - start.toNat) = [] := by
    rw [hsub]; simp
  refine ⟨text.take start.toNat ++ text.drop start.toNat, ?_, ?_⟩
  · simp [htake]
  · exact List.take_append_drop start.toNat text

theorem stringDrainL_example :
    stringDrainL [97, 98, 99, 100] 1 3 = some ([97, 100], [98, 99]) := by decide

def stringSplitOffL (text : List Nat) (index : Int) :
    Option (List Nat × List Nat) :=
  if index < 0 ∨ index > (text.length : Int) then none
  else some (text.take index.toNat, text.drop index.toNat)

theorem stringSplitOffL_zero (text : List Nat) :
    stringSplitOffL text 0 = some ([], text) := by
  unfold stringSplitOffL
  have hnot : ¬ ((0 : Int) < 0 ∨ (0 : Int) > (text.length : Int)) := by omega
  rw [if_neg hnot]
  simp [List.take_zero, List.drop_zero]

theorem stringSplitOffL_end (text : List Nat) :
    stringSplitOffL text (text.length : Int) = some (text, []) := by
  unfold stringSplitOffL
  have hnot : ¬ ((text.length : Int) < 0 ∨
      (text.length : Int) > (text.length : Int)) := by omega
  rw [if_neg hnot]
  have hto : ((text.length : Int)).toNat = text.length :=
    Int.toNat_natCast text.length
  simp [hto, List.take_length, List.drop_length]

theorem stringSplitOffL_valid (text : List Nat) (index : Int)
    (h0 : 0 ≤ index) (hle : index ≤ (text.length : Int)) :
    ∃ a b, stringSplitOffL text index = some (a, b) ∧ a ++ b = text := by
  unfold stringSplitOffL
  have hnot : ¬ (index < 0 ∨ index > (text.length : Int)) := by omega
  rw [if_neg hnot]
  exact ⟨text.take index.toNat, text.drop index.toNat, rfl,
    List.take_append_drop index.toNat text⟩

def partitionDedupAux (kept removed : List Nat) : List Nat → List Nat × List Nat
  | [] => (kept, removed)
  | x :: xs =>
      if kept.getLast? = some x then
        partitionDedupAux kept (removed ++ [x]) xs
      else
        partitionDedupAux (kept ++ [x]) removed xs

def partitionDedupL (items : List Nat) : List Nat × List Nat :=
  partitionDedupAux [] [] items

theorem partitionDedupL_nil : partitionDedupL [] = ([], []) := rfl

theorem partitionDedupAux_length (kept removed items : List Nat) :
    let res := partitionDedupAux kept removed items
    res.1.length + res.2.length = kept.length + removed.length + items.length := by
  induction items generalizing kept removed with
  | nil => simp [partitionDedupAux]
  | cons x xs ih =>
    unfold partitionDedupAux
    by_cases h : kept.getLast? = some x
    · simp only [h, if_true]
      have hih := ih kept (removed ++ [x])
      simp only [List.length_append, List.length_cons, List.length_nil] at hih ⊢
      omega
    · simp only [h, if_false]
      have hih := ih (kept ++ [x]) removed
      simp only [List.length_append, List.length_cons, List.length_nil] at hih ⊢
      omega

theorem partitionDedupL_length_sum (items : List Nat) :
    let res := partitionDedupL items
    res.1.length + res.2.length = items.length := by
  unfold partitionDedupL
  have h := partitionDedupAux_length [] [] items
  simpa using h

theorem partitionDedupL_examples :
    partitionDedupL [1, 1, 2, 2, 2, 3, 1] = ([1, 2, 3, 1], [1, 2, 2]) ∧
    partitionDedupL [5, 5] = ([5], [5]) ∧
    partitionDedupL [] = ([], []) := by
  decide

def shiftLeftL (items : List Nat) (mid : Int) : Option (List Nat) :=
  if mid < 0 ∨ mid > (items.length : Int) then none
  else
    let m := mid.toNat
    some (items.drop m ++ items.drop (items.length - m))

theorem shiftLeftL_negative (items : List Nat) (mid : Int) (h : mid < 0) :
    shiftLeftL items mid = none := by
  simp [shiftLeftL, h]

theorem shiftLeftL_example :
    shiftLeftL [1, 2, 3, 4] 1 = some [2, 3, 4, 4] := by decide

def shiftRightL (items : List Nat) (mid : Int) : Option (List Nat) :=
  if mid < 0 ∨ mid > (items.length : Int) then none
  else
    let m := mid.toNat
    some (items.take m ++ items.take (items.length - m))

theorem shiftRightL_example :
    shiftRightL [1, 2, 3, 4] 1 = some [1, 1, 2, 3] := by decide

theorem shiftLeftL_zero (items : List Nat) :
    shiftLeftL items 0 = some items := by
  unfold shiftLeftL
  have hnot : ¬ ((0 : Int) < 0 ∨ (0 : Int) > (items.length : Int)) := by omega
  rw [if_neg hnot]
  simp [List.drop_zero, List.drop_length]

theorem shiftLeftL_length (items : List Nat) (mid : Int)
    (h0 : 0 ≤ mid) (hle : mid ≤ (items.length : Int)) :
    ∃ out, shiftLeftL items mid = some out ∧ out.length = items.length := by
  unfold shiftLeftL
  have hnot : ¬ (mid < 0 ∨ mid > (items.length : Int)) := by omega
  rw [if_neg hnot]
  refine ⟨items.drop mid.toNat ++ items.drop (items.length - mid.toNat), rfl, ?_⟩
  simp [List.length_append, List.length_drop]

theorem shiftRightL_zero (items : List Nat) :
    shiftRightL items 0 = some items := by
  unfold shiftRightL
  have hnot : ¬ ((0 : Int) < 0 ∨ (0 : Int) > (items.length : Int)) := by omega
  rw [if_neg hnot]
  simp [List.take_zero, List.take_length]

theorem shiftRightL_length (items : List Nat) (mid : Int)
    (h0 : 0 ≤ mid) (hle : mid ≤ (items.length : Int)) :
    ∃ out, shiftRightL items mid = some out ∧ out.length = items.length := by
  unfold shiftRightL
  have hnot : ¬ (mid < 0 ∨ mid > (items.length : Int)) := by omega
  rw [if_neg hnot]
  refine ⟨items.take mid.toNat ++ items.take (items.length - mid.toNat), rfl, ?_⟩
  simp [List.length_append, List.length_take]
  have hleNat : mid.toNat ≤ items.length := by omega
  rw [Nat.min_eq_left hleNat]
  omega

end BStr

/-! ## Rust fixed-width integer helpers (`compat-rust/intops.x`) -/

namespace IntOps

theorem pow2Int_pos (n : Nat) : 0 < (2 : Int) ^ n := by
  induction n with
  | zero => simp
  | succ k ih =>
    rw [Int.pow_succ]
    exact Int.mul_pos ih (by decide)

/-- `intops_bits_mask` (64-bit bit-pattern abstraction for width ≥ 64). -/
def bitsMaskL (width : Int) : Int :=
  if width ≤ 0 then 0
  else if width ≥ 64 then -1
  else (2 : Int) ^ width.toNat - 1

theorem bitsMaskL_nonpositive (width : Int) (h : width ≤ 0) :
    bitsMaskL width = 0 := by
  simp [bitsMaskL, h]

theorem bitsMaskL_64 (width : Int) (h : width ≥ 64) :
    bitsMaskL width = -1 := by
  unfold bitsMaskL
  have hnot : ¬ width ≤ 0 := by omega
  simp [hnot, h]

theorem bitsMaskL_examples :
    bitsMaskL 8 = 255 ∧ bitsMaskL 16 = 65535 ∧
    bitsMaskL 32 = 4294967295 ∧ bitsMaskL 0 = 0 ∧
    bitsMaskL (-1) = 0 := by
  decide

def minValueL (width : Int) (signed : Bool) : Int :=
  if signed = false ∨ width ≤ 0 then 0
  else if width ≥ 64 then -(9223372036854775808 : Int)
  else -((2 : Int) ^ (width.toNat - 1))

def maxValueL (width : Int) (signed : Bool) : Int :=
  if signed = false then
    if width ≥ 64 then -1
    else if width ≤ 0 then 0
    else bitsMaskL width
  else
    if width ≥ 64 then 9223372036854775807
    else if width ≤ 0 then 0
    else (2 : Int) ^ (width.toNat - 1) - 1

theorem minValueL_unsigned (width : Int) : minValueL width false = 0 := by
  simp [minValueL]

theorem minValueL_nonpositive (width : Int) (signed : Bool) (h : width ≤ 0) :
    minValueL width signed = 0 := by
  simp [minValueL, h]

theorem minValueL_8_signed : minValueL 8 true = -128 := by decide
theorem minValueL_64_signed : minValueL 64 true = -(9223372036854775808 : Int) := by decide
theorem maxValueL_8_unsigned : maxValueL 8 false = 255 := by decide
theorem maxValueL_8_signed : maxValueL 8 true = 127 := by decide
theorem maxValueL_64_unsigned : maxValueL 64 false = -1 := by decide
theorem maxValueL_64_signed : maxValueL 64 true = 9223372036854775807 := by decide

def fitsL (value : Int) (width : Int) (signed : Bool) : Bool :=
  if width ≥ 64 then
    if signed = true then true else decide (0 ≤ value)
  else
    decide (minValueL width signed ≤ value ∧ value ≤ maxValueL width signed)

theorem fitsL_64_signed (value : Int) : fitsL value 64 true = true := by
  simp [fitsL]

theorem fitsL_64_unsigned (value : Int) :
    fitsL value 64 false = decide (0 ≤ value) := by
  simp [fitsL]

theorem fitsL_8_signed_iff (value : Int) :
    fitsL value 8 true = true ↔ -128 ≤ value ∧ value ≤ 127 := by
  unfold fitsL
  have h64 : ¬ (8 : Int) ≥ 64 := by decide
  have hmin : minValueL 8 true = -128 := by decide
  have hmax : maxValueL 8 true = 127 := by decide
  simp [h64, hmin, hmax]

theorem fitsL_8_unsigned_iff (value : Int) :
    fitsL value 8 false = true ↔ 0 ≤ value ∧ value ≤ 255 := by
  unfold fitsL
  have h64 : ¬ (8 : Int) ≥ 64 := by decide
  have hmin : minValueL 8 false = 0 := by decide
  have hmax : maxValueL 8 false = 255 := by decide
  simp [h64, hmin, hmax]

theorem fitsL_8_examples :
    fitsL 127 8 true = true ∧ fitsL 128 8 true = false ∧
    fitsL (-128) 8 true = true ∧ fitsL (-129) 8 true = false ∧
    fitsL 255 8 false = true ∧ fitsL 256 8 false = false ∧
    fitsL (-1) 8 false = false := by
  decide

def normalizeSmall (value : Int) (width : Nat) (signed : Bool) : Int :=
  if signed = true ∧ 0 < width ∧
      Int.emod value ((2 : Int) ^ width) ≥ (2 : Int) ^ (width - 1) then
    Int.emod value ((2 : Int) ^ width) - (2 : Int) ^ width
  else Int.emod value ((2 : Int) ^ width)

theorem normalizeSmall_unsigned_bounds (v : Int) (w : Nat) :
    0 ≤ normalizeSmall v w false ∧ normalizeSmall v w false < (2 : Int) ^ w := by
  unfold normalizeSmall
  have hmpos : 0 < (2 : Int) ^ w := pow2Int_pos w
  have hu0 : 0 ≤ Int.emod v ((2 : Int) ^ w) :=
    Int.emod_nonneg v (by omega)
  have hum : Int.emod v ((2 : Int) ^ w) < (2 : Int) ^ w :=
    Int.emod_lt_of_pos v hmpos
  simp only [Bool.false_eq_true, false_and, if_false]
  exact ⟨hu0, hum⟩

theorem normalizeSmall_signed_bounds (v : Int) (w : Nat) (hw : 0 < w) :
    -((2 : Int) ^ (w - 1)) ≤ normalizeSmall v w true ∧
      normalizeSmall v w true < (2 : Int) ^ (w - 1) := by
  unfold normalizeSmall
  have hmpos : 0 < (2 : Int) ^ w := pow2Int_pos w
  have hu0 : 0 ≤ Int.emod v ((2 : Int) ^ w) :=
    Int.emod_nonneg v (by omega)
  have hum : Int.emod v ((2 : Int) ^ w) < (2 : Int) ^ w :=
    Int.emod_lt_of_pos v hmpos
  have hhalfpos : 0 < (2 : Int) ^ (w - 1) := pow2Int_pos (w - 1)
  have hpow : (2 : Int) ^ w = 2 * (2 : Int) ^ (w - 1) := by
    have hw' : w = w - 1 + 1 := (Nat.sub_add_cancel (Nat.succ_le_of_lt hw)).symm
    calc
      (2 : Int) ^ w = (2 : Int) ^ (w - 1 + 1) := by
        exact congrArg (fun n : Nat => (2 : Int) ^ n) hw'
      _ = (2 : Int) ^ (w - 1) * 2 := Int.pow_succ 2 (w - 1)
      _ = 2 * (2 : Int) ^ (w - 1) := Int.mul_comm _ _
  by_cases hcond : true = true ∧ 0 < w ∧
      Int.emod v ((2 : Int) ^ w) ≥ (2 : Int) ^ (w - 1)
  · have hge : Int.emod v ((2 : Int) ^ w) ≥ (2 : Int) ^ (w - 1) := hcond.2.2
    rw [if_pos hcond]
    omega
  · have hnotge : ¬ (Int.emod v ((2 : Int) ^ w) ≥ (2 : Int) ^ (w - 1)) := by
      intro hg
      exact hcond ⟨rfl, hw, hg⟩
    rw [if_neg hcond]
    omega

def normalizeL (value : Int) (width : Int) (signed : Bool) : Int :=
  if width ≤ 0 then 0
  else if width ≥ 64 then value
  else normalizeSmall value width.toNat signed

theorem normalizeL_nonpositive (v : Int) (width : Int) (signed : Bool)
    (h : width ≤ 0) :
    normalizeL v width signed = 0 := by
  simp [normalizeL, h]

theorem normalizeL_64 (v : Int) (signed : Bool) :
    normalizeL v 64 signed = v := by
  unfold normalizeL
  have hnot : ¬ (64 : Int) ≤ 0 := by decide
  simp [hnot]

theorem normalizeL_zero (width : Int) (signed : Bool) :
    normalizeL 0 width signed = 0 := by
  unfold normalizeL
  by_cases h0 : width ≤ 0
  · simp [h0]
  · by_cases h64 : width ≥ 64
    · simp [h0, h64]
    · simp only [h0, h64, if_false]
      unfold normalizeSmall
      have hpos : 0 < (2 : Int) ^ width.toNat := pow2Int_pos width.toNat
      have hmod : Int.emod 0 ((2 : Int) ^ width.toNat) = 0 := by
        exact Int.emod_eq_of_lt (by omega) hpos
      have hhalf : 0 < (2 : Int) ^ (width.toNat - 1) :=
        pow2Int_pos (width.toNat - 1)
      by_cases hc : signed = true ∧ 0 < width.toNat ∧
          Int.emod 0 ((2 : Int) ^ width.toNat) ≥ (2 : Int) ^ (width.toNat - 1)
      · rw [hmod] at hc
        exfalso
        omega
      · rw [if_neg hc, hmod]

theorem normalizeL_unsigned_bounds (v : Int) (width : Int)
    (hw0 : 0 < width) (hw64 : width < 64) :
    0 ≤ normalizeL v width false ∧
      normalizeL v width false < (2 : Int) ^ width.toNat := by
  unfold normalizeL
  have hnot0 : ¬ width ≤ 0 := by omega
  have hnot64 : ¬ width ≥ 64 := by omega
  simp only [hnot0, hnot64, if_false]
  exact normalizeSmall_unsigned_bounds v width.toNat

theorem normalizeL_signed_bounds (v : Int) (width : Int)
    (hw0 : 0 < width) (hw64 : width < 64) :
    -((2 : Int) ^ (width.toNat - 1)) ≤ normalizeL v width true ∧
      normalizeL v width true < (2 : Int) ^ (width.toNat - 1) := by
  unfold normalizeL
  have hnot0 : ¬ width ≤ 0 := by omega
  have hnot64 : ¬ width ≥ 64 := by omega
  have hwpos : 0 < width.toNat := by omega
  simp only [hnot0, hnot64, if_false]
  exact normalizeSmall_signed_bounds v width.toNat hwpos

theorem normalizeL_idempotent_unsigned (v : Int) (width : Int)
    (hw0 : 0 ≤ width) (hw64 : width < 64) :
    normalizeL (normalizeL v width false) width false =
      normalizeL v width false := by
  unfold normalizeL
  by_cases h0 : width ≤ 0
  · have hwzero : width = 0 := by omega
    simp [h0, hwzero]
  · have hnot64 : ¬ width ≥ 64 := by omega
    simp only [h0, hnot64, if_false]
    have hbounds := normalizeSmall_unsigned_bounds v width.toNat
    have hmod : Int.emod (normalizeSmall v width.toNat false)
        ((2 : Int) ^ width.toNat) = normalizeSmall v width.toNat false :=
      Int.emod_eq_of_lt hbounds.1 hbounds.2
    simpa [normalizeSmall] using hmod

theorem normalizeL_examples :
    normalizeL (-1) 8 false = 255 ∧ normalizeL 256 8 false = 0 ∧
    normalizeL 128 8 true = -128 ∧ normalizeL 255 8 true = -1 ∧
    normalizeL (-129) 8 true = 127 := by
  decide

def checkedAddL (a b width : Int) (signed : Bool) : Option Int :=
  let s := normalizeL a width signed + normalizeL b width signed
  if fitsL s width signed then some s else none

def checkedSubL (a b width : Int) (signed : Bool) : Option Int :=
  let d := normalizeL a width signed - normalizeL b width signed
  if fitsL d width signed then some d else none

def checkedMulL (a b width : Int) (signed : Bool) : Option Int :=
  let p := normalizeL a width signed * normalizeL b width signed
  if fitsL p width signed then some p else none

def checkedNegL (a width : Int) (signed : Bool) : Option Int :=
  let x := normalizeL a width signed
  if signed = true then
    if x = minValueL width true then none
    else some (normalizeL (-x) width signed)
  else some (normalizeL (-x) width signed)

def checkedAbsL (a width : Int) (signed : Bool) : Option Int :=
  let x := normalizeL a width signed
  if signed = false then some x
  else if x = minValueL width true then none
  else if x < 0 then some (-x)
  else some x

theorem checkedAddL_eq_some (a b width : Int) (signed : Bool) (r : Int) :
    checkedAddL a b width signed = some r ↔
      fitsL (normalizeL a width signed + normalizeL b width signed) width signed = true ∧
      r = normalizeL a width signed + normalizeL b width signed := by
  unfold checkedAddL
  by_cases hf : fitsL (normalizeL a width signed + normalizeL b width signed)
      width signed = true
  · simp only [hf, if_true, Option.some.injEq]
    constructor
    · intro h; exact ⟨trivial, h.symm⟩
    · intro h; exact h.2.symm
  · simp [hf]

theorem checkedSubL_eq_some (a b width : Int) (signed : Bool) (r : Int) :
    checkedSubL a b width signed = some r ↔
      fitsL (normalizeL a width signed - normalizeL b width signed) width signed = true ∧
      r = normalizeL a width signed - normalizeL b width signed := by
  unfold checkedSubL
  by_cases hf : fitsL (normalizeL a width signed - normalizeL b width signed)
      width signed = true
  · simp only [hf, if_true, Option.some.injEq]
    constructor
    · intro h; exact ⟨trivial, h.symm⟩
    · intro h; exact h.2.symm
  · simp [hf]

theorem checkedMulL_eq_some (a b width : Int) (signed : Bool) (r : Int) :
    checkedMulL a b width signed = some r ↔
      fitsL (normalizeL a width signed * normalizeL b width signed) width signed = true ∧
      r = normalizeL a width signed * normalizeL b width signed := by
  unfold checkedMulL
  by_cases hf : fitsL (normalizeL a width signed * normalizeL b width signed)
      width signed = true
  · simp only [hf, if_true, Option.some.injEq]
    constructor
    · intro h; exact ⟨trivial, h.symm⟩
    · intro h; exact h.2.symm
  · simp [hf]

theorem checkedAddL_examples :
    checkedAddL 100 20 8 true = some 120 ∧
    checkedAddL 100 30 8 true = none ∧
    checkedAddL 200 100 8 false = none ∧
    checkedAddL 10 20 8 false = some 30 := by
  decide

theorem checkedSubL_examples :
    checkedSubL 5 3 8 false = some 2 ∧
    checkedSubL 3 5 8 false = none ∧
    checkedSubL (-100) 100 8 true = none := by
  decide

theorem checkedMulL_examples :
    checkedMulL 10 12 8 false = some 120 ∧
    checkedMulL 20 20 8 false = none ∧
    checkedMulL (-10) 12 8 true = some (-120) ∧
    checkedMulL (-10) (-12) 8 true = some 120 := by
  decide

theorem checkedNegL_examples :
    checkedNegL 1 8 true = some (-1) ∧
    checkedNegL (-128) 8 true = none ∧
    checkedNegL 1 8 false = some 255 ∧
    checkedNegL 0 8 false = some 0 := by
  decide

theorem checkedAbsL_examples :
    checkedAbsL (-5) 8 true = some 5 ∧
    checkedAbsL (-128) 8 true = none ∧
    checkedAbsL 5 8 false = some 5 ∧
    checkedAbsL 255 8 false = some 255 := by
  decide

def checkedDivL (a b width : Int) (signed : Bool) : Option Int :=
  let x := normalizeL a width signed
  let y := normalizeL b width signed
  if y = 0 then none
  else if signed = true ∧ x = minValueL width true ∧ y = -1 then none
  else some (normalizeL (Int.tdiv x y) width signed)

def checkedRemL (a b width : Int) (signed : Bool) : Option Int :=
  let x := normalizeL a width signed
  let y := normalizeL b width signed
  if y = 0 then none
  else if signed = true ∧ x = minValueL width true ∧ y = -1 then none
  else some (normalizeL (Int.tmod x y) width signed)

theorem checkedDivL_by_zero (a width : Int) (signed : Bool) :
    checkedDivL a 0 width signed = none := by
  unfold checkedDivL
  have hz : normalizeL 0 width signed = 0 := normalizeL_zero width signed
  simp [hz]

theorem checkedRemL_by_zero (a width : Int) (signed : Bool) :
    checkedRemL a 0 width signed = none := by
  unfold checkedRemL
  have hz : normalizeL 0 width signed = 0 := normalizeL_zero width signed
  simp [hz]

theorem checkedDivL_examples :
    checkedDivL 7 2 8 false = some 3 ∧
    checkedDivL (-7) 2 8 true = some (-3) ∧
    checkedDivL (-128) (-1) 8 true = none ∧
    checkedDivL 7 0 8 false = none := by
  decide

theorem checkedRemL_examples :
    checkedRemL 7 2 8 false = some 1 ∧
    checkedRemL (-7) 2 8 true = some (-1) ∧
    checkedRemL (-128) (-1) 8 true = none := by
  decide

def checkedShlL (a shift width : Int) (signed : Bool) : Option Int :=
  if shift < 0 ∨ shift ≥ width then none
  else
    let x := normalizeL a width signed
    some (normalizeL (x * (2 : Int) ^ shift.toNat) width signed)

theorem checkedShlL_outOfRange (a shift width : Int) (signed : Bool)
    (h : shift < 0 ∨ shift ≥ width) :
    checkedShlL a shift width signed = none := by
  simp [checkedShlL, h]

theorem checkedShlL_examples :
    checkedShlL 1 7 8 true = some (-128) ∧
    checkedShlL 1 8 8 true = none ∧
    checkedShlL 1 (-1) 8 true = none ∧
    checkedShlL 3 2 8 false = some 12 := by
  decide

def checkedShrL (a shift width : Int) (signed : Bool) : Option Int :=
  if shift < 0 ∨ shift ≥ width then none
  else
    let x := normalizeL a width signed
    if signed = true then
      some (normalizeL (Int.fdiv x ((2 : Int) ^ shift.toNat)) width signed)
    else
      some (normalizeL (Int.ediv x ((2 : Int) ^ shift.toNat)) width signed)

theorem checkedShrL_outOfRange (a shift width : Int) (signed : Bool)
    (h : shift < 0 ∨ shift ≥ width) :
    checkedShrL a shift width signed = none := by
  simp [checkedShrL, h]

theorem checkedShrL_examples :
    checkedShrL 8 1 8 false = some 4 ∧
    checkedShrL 255 4 8 false = some 15 ∧
    checkedShrL (-8) 1 8 true = some (-4) ∧
    checkedShrL 8 8 8 false = none := by
  decide

def absL (a width : Int) (signed : Bool) : Int :=
  let x := normalizeL a width signed
  if signed = false then x
  else if x < 0 then normalizeL (-x) width signed
  else x

def unsignedAbsL (a width : Int) (signed : Bool) : Int :=
  if signed = false then normalizeL a width false
  else
    let x := normalizeL a width true
    if x ≥ 0 then x
    else if width ≥ 64 then -x
    else normalizeL (-x) width false

theorem absL_unsigned_eq (a width : Int) :
    absL a width false = normalizeL a width false := by
  simp [absL]

theorem absL_examples :
    absL (-5) 8 true = 5 ∧ absL 5 8 true = 5 ∧
    absL (-128) 8 true = -128 ∧ absL (-1) 8 false = 255 := by
  decide

theorem unsignedAbsL_examples :
    unsignedAbsL (-1) 8 true = 1 ∧
    unsignedAbsL (-128) 8 true = 128 ∧
    unsignedAbsL 5 8 true = 5 ∧
    unsignedAbsL (-1) 8 false = 255 := by
  decide

def signumL (a width : Int) (signed : Bool) : Int :=
  if normalizeL a width signed > 0 then 1
  else if normalizeL a width signed < 0 then -1 else 0

theorem signumL_bounds (a width : Int) (signed : Bool) :
    -1 ≤ signumL a width signed ∧ signumL a width signed ≤ 1 := by
  unfold signumL
  by_cases hp : normalizeL a width signed > 0
  · simp [hp]
  · by_cases hn : normalizeL a width signed < 0
    · simp [hp, hn]
    · simp [hp, hn]

theorem signumL_examples :
    signumL 5 8 true = 1 ∧ signumL (-5) 8 true = -1 ∧
    signumL 0 8 true = 0 ∧ signumL 255 8 true = -1 ∧
    signumL 255 8 false = 1 := by
  decide

def isPositiveL (a width : Int) (signed : Bool) : Bool :=
  decide (normalizeL a width signed > 0)

def isNegativeL (a width : Int) (signed : Bool) : Bool :=
  decide (normalizeL a width signed < 0)

theorem isPositiveL_signum (a width : Int) (signed : Bool) :
    isPositiveL a width signed = true ↔ signumL a width signed = 1 := by
  unfold isPositiveL signumL
  by_cases hp : normalizeL a width signed > 0
  · simp [hp]
  · by_cases hn : normalizeL a width signed < 0
    · simp [hp, hn]
    · simp [hp, hn]

theorem isNegativeL_signum (a width : Int) (signed : Bool) :
    isNegativeL a width signed = true ↔ signumL a width signed = -1 := by
  unfold isNegativeL signumL
  by_cases hp : normalizeL a width signed > 0
  · have hnot : ¬ normalizeL a width signed < 0 := by omega
    simp [hp, hnot]
  · by_cases hn : normalizeL a width signed < 0
    · simp [hp, hn]
    · simp [hp, hn]

def midpointL (a b width : Int) (signed : Bool) : Int :=
  let x := normalizeL a width signed
  let y := normalizeL b width signed
  normalizeL (Int.fdiv (x + y) 2) width signed

theorem midpointL_examples :
    midpointL 1 4 8 false = 2 ∧
    midpointL 2 4 8 false = 3 ∧
    midpointL (-3) (-2) 8 true = -3 ∧
    midpointL (-128) 127 8 true = -1 := by
  decide

def clampMagnitudeL (a magnitude width : Int) (signed : Bool) : Int :=
  if signed = false then
    if normalizeL a width signed > magnitude then magnitude
    else normalizeL a width signed
  else
    if normalizeL a width signed > magnitude then magnitude
    else if normalizeL a width signed < -magnitude then -magnitude
    else normalizeL a width signed

theorem clampMagnitudeL_inRange_examples :
    clampMagnitudeL 5 10 8 true = 5 ∧
    clampMagnitudeL 20 10 8 true = 10 ∧
    clampMagnitudeL (-20) 10 8 true = -10 ∧
    clampMagnitudeL 200 10 8 false = 10 := by
  decide

theorem clampMagnitudeL_signed_bounds (a magnitude width : Int)
    (hmag : 0 ≤ magnitude) :
    -magnitude ≤ clampMagnitudeL a magnitude width true ∧
      clampMagnitudeL a magnitude width true ≤ magnitude := by
  unfold clampMagnitudeL
  have hne : ¬ (true = false) := by decide
  rw [if_neg hne]
  by_cases h1 : normalizeL a width true > magnitude
  · simp [h1]; omega
  · by_cases h2 : normalizeL a width true < -magnitude
    · simp [h1, h2]; omega
    · simp [h1, h2]; omega

theorem clampMagnitudeL_unsigned_bounds (a magnitude width : Int)
    (hmag : 0 ≤ magnitude) (hw64 : width < 64) :
    0 ≤ clampMagnitudeL a magnitude width false ∧
      clampMagnitudeL a magnitude width false ≤ magnitude := by
  unfold clampMagnitudeL
  rw [if_pos rfl]
  by_cases h1 : normalizeL a width false > magnitude
  · simp [h1]; omega
  · simp [h1]
    have hnonneg : 0 ≤ normalizeL a width false := by
      unfold normalizeL
      by_cases h0 : width ≤ 0
      · simp [h0]
      · have hnot64 : ¬ width ≥ 64 := by omega
        simp only [h0, hnot64, if_false]
        exact (normalizeSmall_unsigned_bounds a width.toNat).1
    omega

/-! ### Wrapping, saturating and overflowing wrappers -/

def wrappingAddL (a b width : Int) (signed : Bool) : Int :=
  normalizeL (normalizeL a width signed + normalizeL b width signed) width signed

def wrappingSubL (a b width : Int) (signed : Bool) : Int :=
  normalizeL (normalizeL a width signed - normalizeL b width signed) width signed

def wrappingMulL (a b width : Int) (signed : Bool) : Int :=
  normalizeL (normalizeL a width signed * normalizeL b width signed) width signed

def wrappingNegL (a width : Int) (signed : Bool) : Int :=
  wrappingSubL 0 a width signed

def saturatingAddL (a b width : Int) (signed : Bool) : Int :=
  match checkedAddL a b width signed with
  | some v => v
  | none =>
      if normalizeL b width signed ≥ 0 then maxValueL width signed
      else minValueL width signed

def saturatingSubL (a b width : Int) (signed : Bool) : Int :=
  match checkedSubL a b width signed with
  | some v => v
  | none =>
      if normalizeL b width signed ≥ 0 then minValueL width signed
      else maxValueL width signed

def saturatingNegL (a width : Int) (signed : Bool) : Int :=
  if signed = false then 0
  else
    match checkedNegL a width signed with
    | some v => v
    | none => maxValueL width true

def saturatingAbsL (a width : Int) (signed : Bool) : Int :=
  if signed = false then normalizeL a width false
  else
    match checkedAbsL a width signed with
    | some v => v
    | none => maxValueL width true

def overflowingAddL (a b width : Int) (signed : Bool) : Int × Bool :=
  match checkedAddL a b width signed with
  | some v => (v, false)
  | none => (wrappingAddL a b width signed, true)

def overflowingSubL (a b width : Int) (signed : Bool) : Int × Bool :=
  match checkedSubL a b width signed with
  | some v => (v, false)
  | none => (wrappingSubL a b width signed, true)

def overflowingMulL (a b width : Int) (signed : Bool) : Int × Bool :=
  match checkedMulL a b width signed with
  | some v => (v, false)
  | none => (wrappingMulL a b width signed, true)

def overflowingNegL (a width : Int) (signed : Bool) : Int × Bool :=
  match checkedNegL a width signed with
  | some v => (v, false)
  | none => (wrappingNegL a width signed, true)

def overflowingAbsL (a width : Int) (signed : Bool) : Int × Bool :=
  match checkedAbsL a width signed with
  | some v => (v, false)
  | none => (wrappingNegL a width signed, true)

theorem wrappingAddL_comm (a b width : Int) (signed : Bool) :
    wrappingAddL a b width signed = wrappingAddL b a width signed := by
  unfold wrappingAddL
  rw [Int.add_comm (normalizeL a width signed) (normalizeL b width signed)]

theorem wrappingMulL_comm (a b width : Int) (signed : Bool) :
    wrappingMulL a b width signed = wrappingMulL b a width signed := by
  unfold wrappingMulL
  rw [Int.mul_comm (normalizeL a width signed) (normalizeL b width signed)]

theorem wrappingSubL_self (a width : Int) (signed : Bool) :
    wrappingSubL a a width signed = 0 := by
  unfold wrappingSubL
  have hsub : normalizeL a width signed - normalizeL a width signed = 0 := by omega
  rw [hsub, normalizeL_zero]

theorem wrappingNegL_zero (width : Int) (signed : Bool) :
    wrappingNegL 0 width signed = 0 := by
  unfold wrappingNegL wrappingSubL
  simp [normalizeL_zero]

theorem wrappingAddL_examples :
    wrappingAddL 127 1 8 true = -128 ∧
    wrappingAddL 255 1 8 false = 0 ∧
    wrappingAddL (-128) (-1) 8 true = 127 ∧
    wrappingAddL 300 (-1) 8 false = 43 ∧
    wrappingAddL 127 0 8 true = 127 := by decide

theorem wrappingSubL_examples :
    wrappingSubL 0 1 8 false = 255 ∧
    wrappingSubL (-128) 1 8 true = 127 ∧
    wrappingSubL 0 1 8 true = -1 ∧
    wrappingSubL 5 3 8 false = 2 := by decide

theorem wrappingMulL_examples :
    wrappingMulL 16 16 8 false = 0 ∧
    wrappingMulL 100 3 8 false = 44 ∧
    wrappingMulL 100 2 8 true = -56 ∧
    wrappingMulL (-1) (-1) 8 true = 1 := by decide

theorem wrappingNegL_examples :
    wrappingNegL 1 8 false = 255 ∧
    wrappingNegL 127 8 true = -127 ∧
    wrappingNegL (-128) 8 true = -128 ∧
    wrappingNegL 0 8 false = 0 := by decide

theorem saturatingAddL_examples :
    saturatingAddL 100 100 8 false = 200 ∧
    saturatingAddL 200 100 8 false = 255 ∧
    saturatingAddL 100 100 8 true = 127 ∧
    saturatingAddL (-100) (-100) 8 true = -128 ∧
    saturatingAddL (-1) 2 8 true = 1 := by decide

theorem saturatingSubL_examples :
    saturatingSubL 0 1 8 false = 0 ∧
    saturatingSubL 5 10 8 false = 0 ∧
    saturatingSubL (-128) 1 8 true = -128 ∧
    saturatingSubL 127 (-1) 8 true = 127 ∧
    saturatingSubL 10 3 8 true = 7 := by decide

theorem saturatingNegL_examples :
    saturatingNegL 1 8 false = 0 ∧
    saturatingNegL 5 8 true = -5 ∧
    saturatingNegL (-128) 8 true = 127 ∧
    saturatingNegL 0 8 true = 0 := by decide

theorem saturatingAbsL_examples :
    saturatingAbsL (-5) 8 true = 5 ∧
    saturatingAbsL (-128) 8 true = 127 ∧
    saturatingAbsL 5 8 true = 5 ∧
    saturatingAbsL 200 8 false = 200 := by decide

theorem overflowingAddL_examples :
    overflowingAddL 60 60 8 true = (120, false) ∧
    overflowingAddL 127 1 8 true = (-128, true) ∧
    overflowingAddL 255 1 8 false = (0, true) ∧
    overflowingAddL 10 20 8 false = (30, false) := by decide

theorem overflowingSubL_examples :
    overflowingSubL 10 3 8 true = (7, false) ∧
    overflowingSubL (-128) 1 8 true = (127, true) ∧
    overflowingSubL 0 1 8 false = (255, true) := by decide

theorem overflowingMulL_examples :
    overflowingMulL 10 10 8 false = (100, false) ∧
    overflowingMulL 16 16 8 false = (0, true) ∧
    overflowingMulL 100 2 8 true = (-56, true) := by decide

theorem overflowingNegL_examples :
    overflowingNegL 5 8 true = (-5, false) ∧
    overflowingNegL (-128) 8 true = (-128, true) ∧
    overflowingNegL 5 8 false = (251, false) := by decide

theorem overflowingAbsL_examples :
    overflowingAbsL (-5) 8 true = (5, false) ∧
    overflowingAbsL (-128) 8 true = (-128, true) ∧
    overflowingAbsL 200 8 false = (200, false) := by decide

theorem overflowingAddL_snd_iff (a b width : Int) (signed : Bool) :
    (overflowingAddL a b width signed).2 = true ↔
      checkedAddL a b width signed = none := by
  unfold overflowingAddL
  cases checkedAddL a b width signed with
  | none => simp
  | some v => simp

theorem overflowingSubL_snd_iff (a b width : Int) (signed : Bool) :
    (overflowingSubL a b width signed).2 = true ↔
      checkedSubL a b width signed = none := by
  unfold overflowingSubL
  cases checkedSubL a b width signed with
  | none => simp
  | some v => simp

theorem overflowingMulL_snd_iff (a b width : Int) (signed : Bool) :
    (overflowingMulL a b width signed).2 = true ↔
      checkedMulL a b width signed = none := by
  unfold overflowingMulL
  cases checkedMulL a b width signed with
  | none => simp
  | some v => simp

theorem overflowingNegL_snd_iff (a width : Int) (signed : Bool) :
    (overflowingNegL a width signed).2 = true ↔
      checkedNegL a width signed = none := by
  unfold overflowingNegL
  cases checkedNegL a width signed with
  | none => simp
  | some v => simp

theorem overflowingAbsL_snd_iff (a width : Int) (signed : Bool) :
    (overflowingAbsL a width signed).2 = true ↔
      checkedAbsL a width signed = none := by
  unfold overflowingAbsL
  cases checkedAbsL a width signed with
  | none => simp
  | some v => simp

theorem overflowingAddL_fst_none (a b width : Int) (signed : Bool)
    (h : checkedAddL a b width signed = none) :
    (overflowingAddL a b width signed).1 = wrappingAddL a b width signed := by
  unfold overflowingAddL
  simp [h]

theorem overflowingNegL_fst_none (a width : Int) (signed : Bool)
    (h : checkedNegL a width signed = none) :
    (overflowingNegL a width signed).1 = wrappingNegL a width signed := by
  unfold overflowingNegL
  simp [h]

theorem saturatingAddL_of_checked (a b width : Int) (signed : Bool) (v : Int)
    (h : checkedAddL a b width signed = some v) :
    saturatingAddL a b width signed = v := by
  unfold saturatingAddL
  simp [h]

theorem saturatingAddL_of_checked_none_ge (a b width : Int) (signed : Bool)
    (h : checkedAddL a b width signed = none)
    (hy : 0 ≤ normalizeL b width signed) :
    saturatingAddL a b width signed = maxValueL width signed := by
  unfold saturatingAddL
  simp [h, hy]

theorem saturatingAddL_of_checked_none_lt (a b width : Int) (signed : Bool)
    (h : checkedAddL a b width signed = none)
    (hy : normalizeL b width signed < 0) :
    saturatingAddL a b width signed = minValueL width signed := by
  unfold saturatingAddL
  have hnot : ¬ 0 ≤ normalizeL b width signed := by omega
  simp [h, hnot]

theorem saturatingSubL_of_checked (a b width : Int) (signed : Bool) (v : Int)
    (h : checkedSubL a b width signed = some v) :
    saturatingSubL a b width signed = v := by
  unfold saturatingSubL
  simp [h]

theorem saturatingSubL_of_checked_none_ge (a b width : Int) (signed : Bool)
    (h : checkedSubL a b width signed = none)
    (hy : 0 ≤ normalizeL b width signed) :
    saturatingSubL a b width signed = minValueL width signed := by
  unfold saturatingSubL
  simp [h, hy]

theorem saturatingNegL_unsigned (a width : Int) :
    saturatingNegL a width false = 0 := by
  simp [saturatingNegL]

theorem saturatingAbsL_unsigned (a width : Int) :
    saturatingAbsL a width false = normalizeL a width false := by
  simp [saturatingAbsL]

end IntOps

end XDesign.Stdlib.CompatPure
