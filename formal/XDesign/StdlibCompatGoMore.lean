/-
  XDesign.Stdlib.CompatGoMore
  ---------------------------
  Lean 4 models and machine-checked pure contracts for six smaller Go
  compatibility modules under `stdlib/ext/compat-go/`:

  * `gofmtsrc.x`  - source formatting pipeline result mapping,
  * `gostructs.x` - `structs.HostLayout` marker record,
  * `goweak.x`    - `weak.Pointer` handle (strong-retention model),
  * `gounique.x`  - scalar canonicalization keys and interning registry,
  * `goextra.x`   - buffer/builder/process-handle helpers,
  * `goiter.x`    - sequence records and pull iterator state machine.

  Strings/bytes are modelled as `List Nat` code units/bytes.  Runtime-only
  primitives (bytes decoding, Go parser/printer, `String.Builder` capacity,
  `random.from_seed`, garbage collection) are abstracted and recorded as gaps
  in `formal/ProofLedgerCompatGoMore.md`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.CompatGoMore

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-! ## `gofmtsrc.x` — formatting pipeline result mapping -/

namespace GoFmtSrc

inductive FmtErrKind
  | invalidInput
  | passthrough

structure FmtError where
  kind : FmtErrKind
  message : List Nat

/-- Outcome of one pipeline stage (decode or parse). -/
inductive Stage (α : Type)
  | fail (e : FmtError)
  | ok (v : α)

inductive FmtOut
  | ok (data : List Nat)
  | error (e : FmtError)

/-- Literal prefix `"format: "` prepended to parser error messages. -/
def fmtErrPrefix : List Nat := strC "format: "

/--
Model of `gofmtsrc_source` (`gofmtsrc.x:14-30`).

`decode` models `bytes.to_string(src)`; `parse` models `goparser.parse_file`;
`print` models `GoAstNode.node_file` + `goprinter.print` + `bytes.from_string`.
Decode failures pass through with their original error unchanged; parse
failures are converted to `invalid_input` with message `"format: " + e.message`.
-/
def fmtSourceModel (decode : List Nat → Stage (List Nat))
    (parse : List Nat → Stage (List Nat))
    (print : List Nat → List Nat)
    (src : List Nat) : FmtOut :=
  match decode src with
  | .fail e => .error e
  | .ok text =>
    match parse text with
    | .fail e =>
      .error { kind := FmtErrKind.invalidInput, message := fmtErrPrefix ++ e.message }
    | .ok ast => .ok (print ast)

theorem fmtSource_decode_error (decode : List Nat → Stage (List Nat))
    (parse : List Nat → Stage (List Nat))
    (print : List Nat → List Nat) (src : List Nat) (e : FmtError)
    (hd : decode src = .fail e) :
    fmtSourceModel decode parse print src = .error e := by
  unfold fmtSourceModel
  rw [hd]

theorem fmtSource_parse_error (decode : List Nat → Stage (List Nat))
    (parse : List Nat → Stage (List Nat))
    (print : List Nat → List Nat) (src text : List Nat) (pe : FmtError)
    (hd : decode src = .ok text) (hp : parse text = .fail pe) :
    fmtSourceModel decode parse print src =
      .error { kind := FmtErrKind.invalidInput, message := fmtErrPrefix ++ pe.message } := by
  unfold fmtSourceModel
  rw [hd]
  simp only [hp]

theorem fmtSource_parse_error_prefix (decode : List Nat → Stage (List Nat))
    (parse : List Nat → Stage (List Nat))
    (print : List Nat → List Nat) (src text : List Nat) (pe : FmtError)
    (hd : decode src = .ok text) (hp : parse text = .fail pe) :
    ∃ rest, fmtSourceModel decode parse print src =
      .error { kind := FmtErrKind.invalidInput, message := fmtErrPrefix ++ rest } :=
  ⟨pe.message, fmtSource_parse_error decode parse print src text pe hd hp⟩

theorem fmtSource_ok (decode : List Nat → Stage (List Nat))
    (parse : List Nat → Stage (List Nat))
    (print : List Nat → List Nat) (src text ast : List Nat)
    (hd : decode src = .ok text) (hp : parse text = .ok ast) :
    fmtSourceModel decode parse print src = .ok (print ast) := by
  unfold fmtSourceModel
  rw [hd]
  simp only [hp]

theorem fmtSource_ok_iff (decode : List Nat → Stage (List Nat))
    (parse : List Nat → Stage (List Nat))
    (print : List Nat → List Nat) (src out : List Nat) :
    fmtSourceModel decode parse print src = .ok out ↔
      ∃ text ast, decode src = .ok text ∧ parse text = .ok ast ∧ print ast = out := by
  unfold fmtSourceModel
  cases hd : decode src with
  | fail e => simp
  | ok text =>
    cases hp : parse text with
    | fail e => simp [hp]
    | ok ast => simp [hp]

end GoFmtSrc

/-! ## `gostructs.x` — `HostLayout` marker record -/

namespace GoStructs

structure HostLayout where
  reserved : Int

def hostLayoutDefault : HostLayout := { reserved := 0 }

def hostLayoutReserved (h : HostLayout) : Int := h.reserved

def hostLayoutIsDefault (h : HostLayout) : Bool := decide (h.reserved = 0)

theorem hostLayoutDefault_reserved : hostLayoutDefault.reserved = 0 := rfl

theorem hostLayout_eq_iff_reserved (h : HostLayout) :
    h = hostLayoutDefault ↔ h.reserved = 0 := by
  constructor
  · intro hh
    rw [hh]
    rfl
  · intro hr
    cases h with
    | mk r =>
      simp only [hostLayoutDefault]
      have hr' : r = 0 := hr
      rw [hr']

theorem hostLayoutIsDefault_iff (h : HostLayout) :
    hostLayoutIsDefault h = true ↔ h = hostLayoutDefault := by
  unfold hostLayoutIsDefault
  rw [decide_eq_true_iff]
  exact (hostLayout_eq_iff_reserved h).symm

end GoStructs

/-! ## `goweak.x` — weak-pointer handle model -/

namespace GoWeak

/-- A runtime value in the model.  `isAny` is always true for a value of
    type `any`, corresponding to the source's `value is any` check. -/
structure AnyVal where
  tag : Nat
  payload : List Nat

def isAny (_v : AnyVal) : Bool := true

structure WeakPtr where
  value : AnyVal
  present : Bool

def weakMake (v : AnyVal) : WeakPtr :=
  { value := v, present := isAny v }

def weakPointerValue (p : WeakPtr) : Option AnyVal :=
  if p.present = true ∧ isAny p.value = true then
    some p.value
  else
    none

def weakPointerClear (p : WeakPtr) : WeakPtr :=
  { p with present := false }

theorem weakMake_present (v : AnyVal) : (weakMake v).present = true := rfl

theorem weakPointerValue_make (v : AnyVal) :
    weakPointerValue (weakMake v) = some v := by
  unfold weakPointerValue
  have hcond : (weakMake v).present = true ∧ isAny (weakMake v).value = true := by
    constructor <;> rfl
  rw [ite_eq_left hcond]
  rfl

theorem weakPointerValue_clear (p : WeakPtr) :
    weakPointerValue (weakPointerClear p) = none := by
  unfold weakPointerValue
  have hcond : ¬ ((weakPointerClear p).present = true ∧
      isAny (weakPointerClear p).value = true) := by
    intro h
    have hfalse : (weakPointerClear p).present = false := rfl
    rw [hfalse] at h
    cases h.1
  rw [ite_eq_right hcond]

theorem weakPointerValue_some_iff (p : WeakPtr) (v : AnyVal) :
    weakPointerValue p = some v ↔ p.present = true ∧ p.value = v := by
  unfold weakPointerValue
  by_cases hc : p.present = true ∧ isAny p.value = true
  · rw [ite_eq_left hc]
    constructor
    · intro h
      injection h with hv
      exact ⟨hc.1, hv⟩
    · intro h
      rw [h.2]
  · rw [ite_eq_right hc]
    constructor
    · intro h
      cases h
    · intro h
      exact False.elim (hc ⟨h.1, rfl⟩)

theorem weakPointerValue_none_iff (p : WeakPtr) :
    weakPointerValue p = none ↔ p.present = false := by
  unfold weakPointerValue
  by_cases hc : p.present = true ∧ isAny p.value = true
  · rw [ite_eq_left hc]
    constructor
    · intro h
      cases h
    · intro hp
      rw [hp] at hc
      exact absurd hc.1 (by decide)
  · rw [ite_eq_right hc]
    constructor
    · intro _
      cases hp : p.present with
      | false => rfl
      | true =>
        exfalso
        exact hc ⟨hp, rfl⟩
    · intro _
      rfl

theorem weakPointerClear_idempotent (p : WeakPtr) :
    weakPointerClear (weakPointerClear p) = weakPointerClear p := rfl

theorem weakPointerClear_value (p : WeakPtr) :
    (weakPointerClear p).value = p.value := rfl

end GoWeak

/-! ## `gounique.x` — canonical keys and interning registry -/

namespace GoUnique

/-- Decimal digit bytes of a natural number (most significant first). -/
def natDigits (n : Nat) : List Nat :=
  (Nat.toDigits 10 n).map Char.toNat

/-- Left-fold interpreting byte digits 48..57 as a base-10 value. -/
def digitsValFold : Nat → List Nat → Nat
  | acc, [] => acc
  | acc, d :: ds => digitsValFold (acc * 10 + (d - 48)) ds

theorem digitsValFold_append (acc : Nat) (xs ys : List Nat) :
    digitsValFold acc (xs ++ ys) = digitsValFold (digitsValFold acc xs) ys := by
  induction xs generalizing acc with
  | nil => rfl
  | cons d ds ih => exact ih (acc * 10 + (d - 48))

theorem digitsValFold_natDigits (n : Nat) :
    ∀ acc : Nat,
      digitsValFold acc (natDigits n) = acc * 10 ^ (natDigits n).length + n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro acc
    by_cases hlt : n < 10
    · have hrep : natDigits n = [48 + n] := by
        show (Nat.toDigits 10 n).map Char.toNat = [48 + n]
        rw [Nat.toDigits_of_lt_base (b := 10) hlt]
        simp only [List.map_cons, List.map_nil]
        rw [Nat.toNat_digitChar_of_lt_ten hlt]
      rw [hrep]
      have hsub : 48 + n - 48 = n := by omega
      change acc * 10 + (48 + n - 48) = acc * 10 ^ [48 + n].length + n
      rw [hsub]
      change acc * 10 + n = acc * 10 ^ 1 + n
      rw [Nat.pow_one]
    · have hge : 10 ≤ n := by omega
      have hrep : natDigits n = natDigits (n / 10) ++ [48 + n % 10] := by
        show (Nat.toDigits 10 n).map Char.toNat =
          natDigits (n / 10) ++ [48 + n % 10]
        rw [Nat.toDigits_of_base_le (b := 10) (by decide) hge]
        simp only [List.map_append, List.map_cons, List.map_nil]
        have hm : n % 10 < 10 := Nat.mod_lt n (by decide : 0 < 10)
        rw [Nat.toNat_digitChar_of_lt_ten hm]
        rfl
      have hlen : (natDigits (n / 10) ++ [48 + n % 10]).length =
          (natDigits (n / 10)).length + 1 := by simp
      have hdivlt : n / 10 < n := Nat.div_lt_self (by omega) (by decide : 1 < 10)
      rw [hrep, hlen, digitsValFold_append, ih (n / 10) hdivlt acc]
      change (acc * 10 ^ (natDigits (n / 10)).length + n / 10) * 10 +
          (48 + n % 10 - 48) =
        acc * 10 ^ ((natDigits (n / 10)).length + 1) + n
      have hsub : 48 + n % 10 - 48 = n % 10 := by omega
      rw [hsub, Nat.pow_succ, Nat.add_mul, Nat.mul_assoc]
      have hmul : (n / 10) * 10 + n % 10 = n := by
        have hdm := Nat.div_add_mod n 10
        rw [Nat.mul_comm 10 (n / 10)] at hdm
        exact hdm
      rw [Nat.add_assoc, hmul]

theorem natDigits_injective (a b : Nat) (h : natDigits a = natDigits b) : a = b := by
  have ha := digitsValFold_natDigits a 0
  have hb := digitsValFold_natDigits b 0
  rw [h] at ha
  have heq := ha.symm.trans hb
  simpa using heq

theorem natDigits_head_ge_48 (n : Nat) :
    ∃ d, (natDigits n).head? = some d ∧ 48 ≤ d := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    by_cases hlt : n < 10
    · refine ⟨48 + n, ?_, by omega⟩
      have hrep : natDigits n = [48 + n] := by
        show (Nat.toDigits 10 n).map Char.toNat = [48 + n]
        rw [Nat.toDigits_of_lt_base (b := 10) hlt]
        simp only [List.map_cons, List.map_nil]
        rw [Nat.toNat_digitChar_of_lt_ten hlt]
      rw [hrep]
      rfl
    · have hge : 10 ≤ n := by omega
      have hdivlt : n / 10 < n := Nat.div_lt_self (by omega) (by decide : 1 < 10)
      obtain ⟨d, hd, h48⟩ := ih (n / 10) hdivlt
      refine ⟨d, ?_, h48⟩
      have hrep : natDigits n = natDigits (n / 10) ++ [48 + n % 10] := by
        show (Nat.toDigits 10 n).map Char.toNat =
          natDigits (n / 10) ++ [48 + n % 10]
        rw [Nat.toDigits_of_base_le (b := 10) (by decide) hge]
        simp only [List.map_append, List.map_cons, List.map_nil]
        have hm : n % 10 < 10 := Nat.mod_lt n (by decide : 0 < 10)
        rw [Nat.toNat_digitChar_of_lt_ten hm]
        rfl
      rw [hrep, List.head?_append, hd]
      rfl

/-- Decimal text for an integer with a leading `-` (45) when negative. -/
def intDigits (n : Int) : List Nat :=
  if n < 0 then 45 :: natDigits n.natAbs
  else natDigits n.toNat

theorem intDigits_injective (a b : Int) (h : intDigits a = intDigits b) : a = b := by
  unfold intDigits at h
  by_cases ha : a < 0
  · by_cases hb : b < 0
    · rw [ite_eq_left ha, ite_eq_left hb] at h
      have hd : natDigits a.natAbs = natDigits b.natAbs := (List.cons.inj h).2
      have habs := natDigits_injective _ _ hd
      have hax := Int.eq_neg_natAbs_of_nonpos (by omega : a ≤ 0)
      have hbx := Int.eq_neg_natAbs_of_nonpos (by omega : b ≤ 0)
      rw [hax, hbx, habs]
    · rw [ite_eq_left ha, ite_eq_right hb] at h
      have hhead := congrArg List.head? h
      rw [List.head?_cons] at hhead
      obtain ⟨d, hd, h48⟩ := natDigits_head_ge_48 b.toNat
      rw [hd] at hhead
      have h45 : (45 : Nat) = d := by
        simpa using hhead
      omega
  · by_cases hb : b < 0
    · rw [ite_eq_right ha, ite_eq_left hb] at h
      have hhead := congrArg List.head? h
      rw [List.head?_cons] at hhead
      obtain ⟨d, hd, h48⟩ := natDigits_head_ge_48 a.toNat
      rw [hd] at hhead
      have hd45 : d = 45 := by
        simpa using hhead
      omega
    · rw [ite_eq_right ha, ite_eq_right hb] at h
      have hd : a.toNat = b.toNat := natDigits_injective _ _ h
      have ha' : (a.toNat : Int) = a := Int.toNat_of_nonneg (by omega)
      have hb' : (b.toNat : Int) = b := Int.toNat_of_nonneg (by omega)
      rw [← ha', ← hb', hd]

/-- Scalar comparable value kinds encoded as `s:`, `i:`, `b:`, `c:`, `f:`
    prefixed strings; other runtime values have no canonical key. -/
inductive UniqueVal
  | str (s : List Nat)
  | intV (n : Int)
  | boolV (b : Bool)
  | charV (c : Nat)
  | floatV (f : Int)
  | other (tag : Nat)

def prefixedKey (tag : Nat) (payload : List Nat) : List Nat :=
  tag :: 58 :: payload

def boolTrueText : List Nat := [116, 114, 117, 101]
def boolFalseText : List Nat := [102, 97, 108, 115, 101]

def uniqueKey : UniqueVal → Option (List Nat)
  | .str s => some (prefixedKey 115 s)
  | .intV n => some (prefixedKey 105 (intDigits n))
  | .boolV b =>
    some (prefixedKey 98 (if b then boolTrueText else boolFalseText))
  | .charV c => some (prefixedKey 99 (natDigits c))
  | .floatV f => some (prefixedKey 102 (intDigits f))
  | .other _ => none

def uniqueKindTag : UniqueVal → Nat
  | .str _ => 115
  | .intV _ => 105
  | .boolV _ => 98
  | .charV _ => 99
  | .floatV _ => 102
  | .other _ => 0

theorem uniqueKey_none_iff (v : UniqueVal) :
    uniqueKey v = none ↔ ∃ t, v = .other t := by
  cases v <;> simp [uniqueKey]

/-- Scalar keys are injective within each scalar kind. -/
theorem uniqueKey_scalar_injective :
    (∀ a b : List Nat, uniqueKey (.str a) = uniqueKey (.str b) → a = b) ∧
    (∀ a b : Int, uniqueKey (.intV a) = uniqueKey (.intV b) → a = b) ∧
    (∀ a b : Bool, uniqueKey (.boolV a) = uniqueKey (.boolV b) → a = b) ∧
    (∀ a b : Nat, uniqueKey (.charV a) = uniqueKey (.charV b) → a = b) ∧
    (∀ a b : Int, uniqueKey (.floatV a) = uniqueKey (.floatV b) → a = b) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro a b h
    simp only [uniqueKey, Option.some.injEq] at h
    unfold prefixedKey at h
    exact (List.cons.inj (List.cons.inj h).2).2
  · intro a b h
    simp only [uniqueKey, Option.some.injEq] at h
    unfold prefixedKey at h
    exact intDigits_injective _ _ (List.cons.inj (List.cons.inj h).2).2
  · intro a b h
    cases a <;> cases b
    · rfl
    · simp [uniqueKey, prefixedKey, boolTrueText, boolFalseText] at h
    · simp [uniqueKey, prefixedKey, boolTrueText, boolFalseText] at h
    · rfl
  · intro a b h
    simp only [uniqueKey, Option.some.injEq] at h
    unfold prefixedKey at h
    exact natDigits_injective _ _ (List.cons.inj (List.cons.inj h).2).2
  · intro a b h
    simp only [uniqueKey, Option.some.injEq] at h
    unfold prefixedKey at h
    exact intDigits_injective _ _ (List.cons.inj (List.cons.inj h).2).2

theorem uniqueKey_cross_ne (v w : UniqueVal)
    (hv : uniqueKey v ≠ none) (hw : uniqueKey w ≠ none)
    (htag : uniqueKindTag v ≠ uniqueKindTag w) :
    uniqueKey v ≠ uniqueKey w := by
  intro h
  cases v <;> cases w <;>
    simp_all [uniqueKey, prefixedKey, uniqueKindTag, boolTrueText, boolFalseText]

/-- Functional handle with a fresh identity assigned on insertion. -/
structure UniqueHandle where
  id : Nat
  value : UniqueVal

structure UniqueStore where
  entries : List (List Nat × UniqueHandle)
  nextId : Nat

def regLookup : List (List Nat × UniqueHandle) → List Nat → Option UniqueHandle
  | [], _ => none
  | (k, h) :: rest, key =>
    if key = k then some h else regLookup rest key

def regPut (entries : List (List Nat × UniqueHandle)) (key : List Nat)
    (h : UniqueHandle) : List (List Nat × UniqueHandle) :=
  match entries with
  | [] => [(key, h)]
  | (k, v) :: rest =>
    if key = k then (k, h) :: rest else (k, v) :: regPut rest key h

theorem regLookup_put_same (entries : List (List Nat × UniqueHandle))
    (key : List Nat) (h : UniqueHandle) :
    regLookup (regPut entries key h) key = some h := by
  induction entries with
  | nil =>
    show regLookup [(key, h)] key = some h
    unfold regLookup
    rw [ite_eq_left (rfl : key = key)]
  | cons e rest ih =>
    cases e with
    | mk k v =>
      show regLookup (if key = k then (k, h) :: rest else
          (k, v) :: regPut rest key h) key = some h
      by_cases hk : key = k
      · rw [ite_eq_left hk]
        show (if key = k then some h else regLookup rest key) = some h
        rw [ite_eq_left hk]
      · rw [ite_eq_right hk]
        show (if key = k then some v else regLookup (regPut rest key h) key) = some h
        rw [ite_eq_right hk]
        exact ih

theorem regLookup_put_ne (entries : List (List Nat × UniqueHandle))
    (key key' : List Nat) (h : UniqueHandle) (hne : key' ≠ key) :
    regLookup (regPut entries key h) key' = regLookup entries key' := by
  induction entries with
  | nil =>
    show regLookup [(key, h)] key' = regLookup [] key'
    unfold regLookup
    rw [ite_eq_right hne]
    rfl
  | cons e rest ih =>
    cases e with
    | mk k v =>
      show regLookup (if key = k then (k, h) :: rest else
          (k, v) :: regPut rest key h) key' = regLookup ((k, v) :: rest) key'
      by_cases hk : key = k
      · rw [ite_eq_left hk]
        have hne' : key' ≠ k := fun hh => hne (hh.trans hk.symm)
        show (if key' = k then some h else regLookup rest key') =
          (if key' = k then some v else regLookup rest key')
        rw [ite_eq_right hne', ite_eq_right hne']
      · rw [ite_eq_right hk]
        show (if key' = k then some v else regLookup (regPut rest key h) key') =
          (if key' = k then some v else regLookup rest key')
        by_cases hk' : key' = k
        · rw [ite_eq_left hk', ite_eq_left hk']
        · rw [ite_eq_right hk', ite_eq_right hk']
          exact ih

def uniqueMake (st : UniqueStore) (v : UniqueVal) : UniqueHandle × UniqueStore :=
  match uniqueKey v with
  | none =>
    ({ id := st.nextId, value := v }, { st with nextId := st.nextId + 1 })
  | some k =>
    match regLookup st.entries k with
    | some h => (h, st)
    | none =>
      let h : UniqueHandle := { id := st.nextId, value := v }
      (h, { entries := regPut st.entries k h, nextId := st.nextId + 1 })

theorem uniqueMake_other (st : UniqueStore) (t : Nat) :
    (uniqueMake st (.other t)).1 = { id := st.nextId, value := .other t } ∧
    (uniqueMake st (.other t)).2.entries = st.entries ∧
    (uniqueMake st (.other t)).2.nextId = st.nextId + 1 := by
  simp [uniqueMake, uniqueKey]

theorem uniqueMake_hit (st : UniqueStore) (v : UniqueVal) (k : List Nat)
    (h : UniqueHandle)
    (hk : uniqueKey v = some k) (hl : regLookup st.entries k = some h) :
    uniqueMake st v = (h, st) := by
  simp [uniqueMake, hk, hl]

theorem uniqueMake_miss (st : UniqueStore) (v : UniqueVal) (k : List Nat)
    (hk : uniqueKey v = some k) (hl : regLookup st.entries k = none) :
    (uniqueMake st v).1 = { id := st.nextId, value := v } ∧
    (uniqueMake st v).2.entries =
      regPut st.entries k { id := st.nextId, value := v } ∧
    (uniqueMake st v).2.nextId = st.nextId + 1 := by
  simp [uniqueMake, hk, hl]

theorem uniqueMake_miss_preserves (st : UniqueStore) (v : UniqueVal)
    (k k' : List Nat)
    (hk : uniqueKey v = some k) (hl : regLookup st.entries k = none)
    (hne : k' ≠ k) :
    regLookup (uniqueMake st v).2.entries k' = regLookup st.entries k' := by
  have hmiss := (uniqueMake_miss st v k hk hl).2.1
  rw [hmiss]
  exact regLookup_put_ne st.entries k k' _ hne

theorem uniqueMake_twice_same (st : UniqueStore) (v : UniqueVal) (k : List Nat)
    (hk : uniqueKey v = some k) :
    uniqueMake (uniqueMake st v).2 v = uniqueMake st v := by
  cases hl : regLookup st.entries k with
  | some h =>
    have hfirst := uniqueMake_hit st v k h hk hl
    rw [hfirst]
    exact hfirst
  | none =>
    let h0 : UniqueHandle := { id := st.nextId, value := v }
    let st' : UniqueStore :=
      { entries := regPut st.entries k h0, nextId := st.nextId + 1 }
    have hfirst : uniqueMake st v = (h0, st') := by
      simp [uniqueMake, hk, hl, h0, st']
    have hlook : regLookup st'.entries k = some h0 := by
      show regLookup (regPut st.entries k h0) k = some h0
      exact regLookup_put_same st.entries k h0
    have hsecond := uniqueMake_hit st' v k h0 hk hlook
    rw [hfirst]
    exact hsecond

end GoUnique

/-! ## `goextra.x` — small buffer, builder, and handle helpers -/

namespace GoExtra

def bufferAvailableBuffer (_b : List Nat) : List Nat := []

theorem bufferAvailableBuffer_length_zero (b : List Nat) :
    (bufferAvailableBuffer b).length = 0 := rfl

structure Builder where
  len : Nat
  cap : Nat

def builderInv (b : Builder) : Prop := b.len ≤ b.cap

/-- Model of `goextra_builder_cap`: reads the runtime builder capacity. -/
def builderCap (b : Builder) : Nat := b.cap

theorem builderCap_ge_len (b : Builder) (h : builderInv b) :
    b.len ≤ builderCap b := h

/-- Model of `goextra_builder_grow`: negative counts fail; otherwise the
    runtime reserve guarantees capacity for `n` additional bytes. -/
def builderGrow (b : Builder) (n : Int) : Option Builder :=
  if n < 0 then none
  else some { len := b.len, cap := max b.cap (b.len + n.toNat) }

theorem builderGrow_negative_rejected (b : Builder) (n : Int) (h : n < 0) :
    builderGrow b n = none := by
  unfold builderGrow
  rw [ite_eq_left h]

theorem builderGrow_some_iff (b : Builder) (n : Int) (b' : Builder) :
    builderGrow b n = some b' ↔
      ¬ n < 0 ∧ b' = { len := b.len, cap := max b.cap (b.len + n.toNat) } := by
  unfold builderGrow
  by_cases hn : n < 0
  · rw [ite_eq_left hn]
    constructor
    · intro h
      cases h
    · intro h
      exact absurd hn h.1
  · rw [ite_eq_right hn]
    constructor
    · intro h
      injection h with hb'
      exact ⟨hn, hb'.symm⟩
    · intro h
      rw [h.2]

theorem builderGrow_cap_ge (b : Builder) (n : Int) (b' : Builder)
    (h : builderGrow b n = some b') :
    b.cap ≤ b'.cap ∧ b.len + n.toNat ≤ b'.cap := by
  have hs := (builderGrow_some_iff b n b').mp h
  rw [hs.2]
  exact ⟨Nat.le_max_left _ _, Nat.le_max_right _ _⟩

theorem builderGrow_preserves_inv (b : Builder) (n : Int) (b' : Builder)
    (hb : builderInv b) (h : builderGrow b n = some b') :
    builderInv b' := by
  have hs := (builderGrow_some_iff b n b').mp h
  rw [hs.2]
  unfold builderInv at hb ⊢
  exact Nat.le_trans hb (Nat.le_max_left _ _)

structure ExecCmd where
  started : Bool
  finished : Bool
  handle : Int

inductive HandleResult
  | ok (handle : Int)
  | invalidInput (message : List Nat)

def notStartedMsg : List Nat :=
  strC "goextra: process has not been started"

def finishedMsg : List Nat :=
  strC "goextra: process already finished"

/-- Model of `goextra_with_handle` (`goextra.x:35-47`). -/
def withHandle (cmd : ExecCmd) : HandleResult :=
  if cmd.started = false then
    .invalidInput notStartedMsg
  else if cmd.finished = true then
    .invalidInput finishedMsg
  else
    .ok cmd.handle

theorem withHandle_not_started (cmd : ExecCmd) (h : cmd.started = false) :
    withHandle cmd = .invalidInput notStartedMsg := by
  unfold withHandle
  rw [ite_eq_left h]

theorem withHandle_finished (cmd : ExecCmd)
    (h1 : cmd.started = true) (h2 : cmd.finished = true) :
    withHandle cmd = .invalidInput finishedMsg := by
  unfold withHandle
  have hns : ¬ cmd.started = false := by rw [h1]; decide
  rw [ite_eq_right hns, ite_eq_left h2]

theorem withHandle_ok_iff (cmd : ExecCmd) (h : Int) :
    withHandle cmd = .ok h ↔
      cmd.started = true ∧ cmd.finished = false ∧ cmd.handle = h := by
  unfold withHandle
  by_cases hs : cmd.started = false
  · rw [ite_eq_left hs]
    constructor
    · intro heq
      cases heq
    · intro H
      rw [H.1] at hs
      exact absurd hs (by decide)
  · rw [ite_eq_right hs]
    have hstarted : cmd.started = true := by
      cases h : cmd.started
      · exfalso
        exact hs h
      · rfl
    by_cases hf : cmd.finished = true
    · rw [ite_eq_left hf]
      constructor
      · intro heq
        cases heq
      · intro H
        rw [H.2.1] at hf
        exact absurd hf (by decide)
    · rw [ite_eq_right hf]
      have hfinished : cmd.finished = false := by
        cases h : cmd.finished
        · rfl
        · exfalso
          exact hf h
      constructor
      · intro heq
        cases heq
        exact ⟨hstarted, hfinished, rfl⟩
      · intro H
        rw [H.2.2]

end GoExtra

/-! ## `goiter.x` — sequence records and pull iterator state machine -/

namespace GoIter

structure PullState (α : Type) where
  items : List α
  index : Nat
  stopped : Bool

def pullInit {α : Type} (items : List α) : PullState α :=
  { items := items, index := 0, stopped := false }

/-- One `next` call of `goiter_pull` / `goiter_pull2`:
    when stopped or past the end returns `none`; otherwise yields the item
    at `index` and advances `index` by one. -/
def pullNext {α : Type} (st : PullState α) : Option α × PullState α :=
  if st.stopped = true then
    (none, st)
  else
    match st.items[st.index]? with
    | some x => (some x, { st with index := st.index + 1 })
    | none => (none, st)

/-- The `stop` closure: marks the cursor stopped without moving it. -/
def pullStop {α : Type} (st : PullState α) : PullState α :=
  { st with stopped := true }

theorem pullNext_stopped {α : Type} (st : PullState α)
    (h : st.stopped = true) :
    pullNext st = (none, st) := by
  unfold pullNext
  rw [ite_eq_left h]

theorem pullNext_oob_none {α : Type} (st : PullState α)
    (hstop : st.stopped = false) (hoob : st.items.length ≤ st.index) :
    pullNext st = (none, st) := by
  unfold pullNext
  have hstop' : ¬ st.stopped = true := by rw [hstop]; decide
  rw [ite_eq_right hstop']
  have hget : st.items[st.index]? = none := List.getElem?_eq_none hoob
  simp only [hget]

theorem pullNext_in_bounds {α : Type} (st : PullState α)
    (hstop : st.stopped = false) (hlt : st.index < st.items.length) :
    pullNext st =
      (some (st.items[st.index]'hlt),
        { st with index := st.index + 1 }) := by
  unfold pullNext
  have hstop' : ¬ st.stopped = true := by rw [hstop]; decide
  rw [ite_eq_right hstop']
  have hget : st.items[st.index]? = some (st.items[st.index]'hlt) :=
    List.getElem?_eq_getElem hlt
  simp only [hget]

theorem pullNext_some_mem {α : Type} (st : PullState α) (x : α)
    (st' : PullState α) (h : pullNext st = (some x, st')) :
    x ∈ st.items ∧ st'.items = st.items ∧
      st'.index = st.index + 1 ∧ st'.stopped = st.stopped := by
  by_cases hstop : st.stopped = true
  · rw [pullNext_stopped st hstop] at h
    cases h
  · have hstopf : st.stopped = false := by
      cases h : st.stopped
      · rfl
      · exfalso
        exact hstop h
    cases hget : st.items[st.index]? with
    | none =>
      have hoob : st.items.length ≤ st.index := List.getElem?_eq_none_iff.mp hget
      rw [pullNext_oob_none st hstopf hoob] at h
      cases h
    | some v =>
      have hnot : ¬ st.items.length ≤ st.index := by
        intro hle
        have hnone := List.getElem?_eq_none hle
        rw [hnone] at hget
        cases hget
      have hlt : st.index < st.items.length := by omega
      have hnext := pullNext_in_bounds st hstopf hlt
      rw [hnext] at h
      have hfirst : some (st.items[st.index]'hlt) = some x :=
        congrArg Prod.fst h
      have hsecond : { st with index := st.index + 1 } = st' :=
        congrArg Prod.snd h
      have hx : st.items[st.index]'hlt = x := by
        simpa using hfirst
      have hmem : st.items[st.index]'hlt ∈ st.items := List.getElem_mem hlt
      rw [hx] at hmem
      refine ⟨hmem, ?_, ?_, ?_⟩
      · rw [← hsecond]
      · rw [← hsecond]
      · rw [← hsecond]

theorem pullStop_next_none {α : Type} (st : PullState α) :
    (pullNext (pullStop st)).1 = none := by
  rw [pullNext_stopped (pullStop st) rfl]

theorem pullStop_idempotent {α : Type} (st : PullState α) :
    pullStop (pullStop st) = pullStop st := rfl

/-- Run `next` up to `n` times, accumulating yielded items. -/
def pullCollect {α : Type} : Nat → PullState α → List α × PullState α
  | 0, st => ([], st)
  | n + 1, st =>
    match pullNext st with
    | (none, st') => ([], st')
    | (some x, st') =>
      let rest := pullCollect n st'
      (x :: rest.1, rest.2)

theorem pullCollect_from_index {α : Type} (items : List α) :
    ∀ (k n : Nat), k + n = items.length →
      pullCollect n { items := items, index := k, stopped := false } =
        (items.drop k,
          { items := items, index := items.length, stopped := false }) := by
  intro k n
  induction n generalizing k with
  | zero =>
    intro hk
    have hklen : k = items.length := by omega
    subst hklen
    have hdrop : items.drop items.length = [] :=
      List.drop_eq_nil_of_le (Nat.le_refl _)
    rw [hdrop]
    rfl
  | succ n ih =>
    intro hk
    have hlt : k < items.length := by omega
    have hnext : pullNext { items := items, index := k, stopped := false } =
        (some (items[k]'hlt),
          { items := items, index := k + 1, stopped := false }) :=
      pullNext_in_bounds { items := items, index := k, stopped := false } rfl hlt
    simp only [pullCollect, hnext]
    have hih := ih (k + 1) (by omega)
    rw [hih]
    rw [List.getElem_cons_drop hlt]

theorem pullCollect_drain {α : Type} (items : List α) :
    pullCollect items.length (pullInit items) =
      (items, { items := items, index := items.length, stopped := false }) := by
  have h := pullCollect_from_index items 0 items.length (by omega)
  simpa [pullInit] using h

theorem pullNext_after_drain_none {α : Type} (items : List α) :
    (pullNext (pullCollect items.length (pullInit items)).2).1 = none := by
  rw [pullCollect_drain]
  have h := pullNext_oob_none
    { items := items, index := items.length, stopped := false }
    rfl (Nat.le_refl _)
  rw [h]

structure GoIterSeq (α : Type) where
  items : List α

structure GoIterSeq2 (K V : Type) where
  pairs : List (K × V)

def goiterSeq {α : Type} (items : List α) : GoIterSeq α :=
  { items := items }

def goiterSeq2 {K V : Type} (pairs : List (K × V)) : GoIterSeq2 K V :=
  { pairs := pairs }

def goiterItems {α : Type} (seq : GoIterSeq α) : List α := seq.items

def goiterPairs {K V : Type} (seq : GoIterSeq2 K V) : List (K × V) :=
  seq.pairs

def goiterEmpty (α : Type) : GoIterSeq α := { items := [] }

def goiterEmpty2 (K V : Type) : GoIterSeq2 K V := { pairs := [] }

def goiterPullState {α : Type} (seq : GoIterSeq α) : PullState α :=
  pullInit seq.items

def goiterPull2State {K V : Type} (seq : GoIterSeq2 K V) : PullState (K × V) :=
  pullInit seq.pairs

theorem goiter_wrappers :
    (∀ {α : Type} (items : List α), goiterItems (goiterSeq items) = items) ∧
    (∀ {K V : Type} (pairs : List (K × V)), goiterPairs (goiterSeq2 pairs) = pairs) ∧
    (∀ (α : Type), (goiterEmpty α).items = []) ∧
    (∀ (K V : Type), (goiterEmpty2 K V).pairs = []) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro α items
    rfl
  · intro K V pairs
    rfl
  · intro α
    rfl
  · intro K V
    rfl

end GoIter

end XDesign.Stdlib.CompatGoMore
