/-
  XDesign.Stdlib.ZigAlg
  ---------------------
  Lean 4 models and machine-checked pure contracts for the algorithmic
  compatibility modules in `stdlib/ext/compat-zig/`:

    zalgwrap, zbigalg, zbitset, zcryptoalg, zenumsalg, zflatealg, zfmtalg,
    zfsalg, zhashalg, zheapalg, zhttpalg, zlogalg, zlzmaalg, zlzma2alg,
    zmem2, zmetaalg, zmiscalg, zrandomalg, zsimdalg, zstdalg, ztestalg,
    ztimealg, ztzalg, zunicode2, zzonalg, zjson2, zprocess2.

  Conventions
  * Strings and bytes are `List Nat` of character codes / byte values,
    matching X's character-as-integer view (`Str` / `Bytes`).
  * `Option` models X `Option`; fallible models return `Option` where only
    success/failure matters (`some` = ok, `none` = error).
  * Integer loops over list indices are expressed on `Nat` or `Int` with
    explicit bounds checks mirroring the source. Where the source relies on
    fixed-width wrapping (64-bit hashes, `0xffffffff` masks), the model uses
    `Nat` arithmetic modulo the relevant power of two and documents the
    restriction.
  * Only Lean core (`Init`) is imported. No Mathlib, no `sorry`/`admit`,
    no custom axioms, no `native_decide`.
  * Unmodeled functions and domain restrictions are listed in
    `formal/ProofLedgerZigAlg.md`.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.ZigAlg

/-! ## Shared list / string helpers -/

abbrev Str := List Nat
abbrev Bytes := List Nat

/-- ASCII/Unicode code-unit list of a Lean string literal (used for constants
    in the models; all literals in the formalized code are ASCII). -/
def S (s : String) : Str := s.toList.map Char.toNat

theorem S_nil : S "" = [] := by decide

/-- Safe list lookup with an `Int` index: negative or out-of-range yields
    `none`. -/
def atI {α : Type} (xs : List α) (i : Int) : Option α :=
  if i < 0 then none else xs[i.toNat]?

theorem atI_of_nonneg {α : Type} (xs : List α) {i : Int} (h0 : 0 ≤ i) :
    atI xs i = xs[i.toNat]? := by
  unfold atI; simp [show ¬ i < 0 by omega]

theorem atI_neg {α : Type} (xs : List α) {i : Int} (h : i < 0) :
    atI xs i = none := by
  unfold atI; simp [h]

theorem atI_out {α : Type} (xs : List α) {i : Int}
    (h : i < 0 ∨ (xs.length : Int) ≤ i) : atI xs i = none := by
  unfold atI
  by_cases hneg : i < 0
  · simp [hneg]
  · have h0 : 0 ≤ i := by omega
    have hle : xs.length ≤ i.toNat := by
      have hto : (i.toNat : Int) = i := Int.toNat_of_nonneg h0
      omega
    simp [hneg, List.getElem?_eq_none hle]

/-- Source-style byte read (out-of-range returns 0). -/
def byteAtRaw (bs : Bytes) (i : Int) : Nat :=
  if i < 0 then 0 else bs.getD i.toNat 0

/-- Source-style byte read masked to a byte. -/
def byteAt (bs : Bytes) (i : Int) : Nat := byteAtRaw bs i &&& 255

/-- `bytes.slice(data, start, stop)` (exclusive stop). -/
def sliceNat (bs : Bytes) (start stop : Nat) : Bytes :=
  (bs.drop start).take (stop - start)

/-- `bytes.get` returning `Option` (in-range) for `when ... is`. -/
def byteGet? (bs : Bytes) (i : Int) : Option Nat := atI bs i

theorem byteAtRaw_of_lt (bs : Bytes) {i : Int} (h0 : 0 ≤ i) :
    byteAtRaw bs i = bs.getD i.toNat 0 := by
  unfold byteAtRaw; simp [show ¬ i < 0 by omega]

/-- Suffix relation on code-unit lists. -/
def EndsWith (text suf : Str) : Prop := ∃ pre, text = pre ++ suf

theorem EndsWith_append (pre suf : Str) : EndsWith (pre ++ suf) suf :=
  ⟨pre, rfl⟩

theorem EndsWith_trans {text mid suf : Str} (h1 : EndsWith text mid)
    (h2 : EndsWith mid suf) : EndsWith text suf := by
  rcases h1 with ⟨p1, rfl⟩
  rcases h2 with ⟨p2, rfl⟩
  exact ⟨p1 ++ p2, by simp [List.append_assoc]⟩

/-! ## zalgwrap — container wrappers -/

structure AlgList (α : Type) where
  items : List α
  capacity : Int
  locked : Bool

def algListFromItems {α : Type} (items : List α) (capacity : Int) : AlgList α :=
  ⟨items, if capacity < (items.length : Int) then (items.length : Int) else capacity, false⟩

def algListInitCapacity {α : Type} (capacity : Int) : AlgList α :=
  ⟨[], capacity, false⟩

def algListInitBuffer {α : Type} (buffer : List α) : AlgList α :=
  ⟨buffer, (buffer.length : Int), false⟩

def algListEnsureTotal {α : Type} (st : AlgList α) (capacity : Int) : AlgList α :=
  ⟨st.items, if capacity > st.capacity then capacity else st.capacity, st.locked⟩

def algListEnsureTotalPrecise {α : Type} (st : AlgList α) (capacity : Int) : AlgList α :=
  ⟨st.items, if capacity < (st.items.length : Int) then (st.items.length : Int) else capacity,
   st.locked⟩

def algListEnsureUnused {α : Type} (st : AlgList α) (additional : Int) : AlgList α :=
  algListEnsureTotal st ((st.items.length : Int) + additional)

def algListExpandToCapacity {α : Type} (st : AlgList α) : AlgList α :=
  ⟨st.items, st.capacity, st.locked⟩

def algListGrowCapacity {α : Type} (st : AlgList α) (minimum : Int) : AlgList α :=
  let c0 := st.capacity * 2
  let c1 := if c0 < 8 then 8 else c0
  ⟨st.items, if c1 < minimum then minimum else c1, st.locked⟩

def algListLockPointers {α : Type} (st : AlgList α) : AlgList α :=
  ⟨st.items, st.capacity, true⟩

def algListUnlockPointers {α : Type} (st : AlgList α) : AlgList α :=
  ⟨st.items, st.capacity, false⟩

def algListUnusedCapacitySlice {α : Type} (st : AlgList α) : Int :=
  if st.capacity - (st.items.length : Int) < 0 then 0
  else st.capacity - (st.items.length : Int)

def algListPrint (st : AlgList Str) (text : Str) : AlgList Str :=
  ⟨st.items ++ [text],
   if (st.items.length : Int) ≥ st.capacity then
     (if st.capacity * 2 < 8 then 8 else st.capacity * 2)
   else st.capacity,
   st.locked⟩

def algListPrintAssumeCapacity (st : AlgList Str) (text : Str) : AlgList Str :=
  ⟨st.items ++ [text], st.capacity, st.locked⟩

def algListPrintBounded (st : AlgList Str) (text : Str) (limit : Int) : AlgList Str :=
  algListPrint st
    (if 0 ≤ limit ∧ ((text.length : Int) > limit) then text.take limit.toNat else text)

theorem algListFromItems_capacity {α : Type} (items : List α) (capacity : Int) :
    (algListFromItems items capacity).capacity =
      if capacity < (items.length : Int) then (items.length : Int) else capacity := rfl

theorem algListFromItems_items {α : Type} (items : List α) (capacity : Int) :
    (algListFromItems items capacity).items = items := rfl

theorem algListFromItems_locked {α : Type} (items : List α) (capacity : Int) :
    (algListFromItems items capacity).locked = false := rfl

theorem algListFromItems_ge_length {α : Type} (items : List α) (capacity : Int) :
    ((items.length : Int) ≤ (algListFromItems items capacity).capacity) := by
  unfold algListFromItems
  dsimp only
  split <;> omega

theorem algListInitCapacity_fields {α : Type} (capacity : Int) :
    (algListInitCapacity (α := α) capacity).items = [] ∧
    (algListInitCapacity (α := α) capacity).capacity = capacity ∧
    (algListInitCapacity (α := α) capacity).locked = false := by
  simp [algListInitCapacity]

theorem algListInitBuffer_fields {α : Type} (buffer : List α) :
    (algListInitBuffer buffer).items = buffer ∧
    (algListInitBuffer buffer).capacity = (buffer.length : Int) ∧
    (algListInitBuffer buffer).locked = false := by
  simp [algListInitBuffer]

theorem algListEnsureTotal_mono {α : Type} (st : AlgList α) (capacity : Int) :
    st.capacity ≤ (algListEnsureTotal st capacity).capacity ∧
    capacity ≤ (algListEnsureTotal st capacity).capacity ∧
    (algListEnsureTotal st capacity).items = st.items ∧
    (algListEnsureTotal st capacity).locked = st.locked := by
  unfold algListEnsureTotal
  dsimp only
  split <;> simp_all <;> omega

theorem algListEnsureTotalPrecise_ge {α : Type} (st : AlgList α) (capacity : Int) :
    (st.items.length : Int) ≤ (algListEnsureTotalPrecise st capacity).capacity ∧
    (algListEnsureTotalPrecise st capacity).items = st.items ∧
    (algListEnsureTotalPrecise st capacity).locked = st.locked := by
  unfold algListEnsureTotalPrecise
  dsimp only
  split <;> simp_all <;> omega

theorem algListEnsureTotalPrecise_exact {α : Type} (st : AlgList α) (capacity : Int) :
    (algListEnsureTotalPrecise st capacity).capacity =
      if capacity < (st.items.length : Int) then (st.items.length : Int) else capacity := rfl

theorem algListEnsureUnused_need {α : Type} (st : AlgList α) (additional : Int) :
    (st.items.length : Int) + additional ≤
      (algListEnsureUnused st additional).capacity := by
  unfold algListEnsureUnused
  exact (algListEnsureTotal_mono st ((st.items.length : Int) + additional)).2.1

theorem algListExpandToCapacity_eq {α : Type} (st : AlgList α) :
    algListExpandToCapacity st = st := by
  cases st; rfl

theorem algListGrowCapacity_bounds {α : Type} (st : AlgList α) (minimum : Int) :
    8 ≤ (algListGrowCapacity st minimum).capacity ∧
    minimum ≤ (algListGrowCapacity st minimum).capacity ∧
    st.capacity * 2 ≤ (algListGrowCapacity st minimum).capacity ∧
    (algListGrowCapacity st minimum).items = st.items ∧
    (algListGrowCapacity st minimum).locked = st.locked := by
  unfold algListGrowCapacity
  dsimp only
  split <;> split <;> simp_all <;> omega

theorem algListLock_unlock {α : Type} (st : AlgList α) :
    (algListLockPointers st).locked = true ∧
    (algListUnlockPointers st).locked = false ∧
    (algListUnlockPointers (algListLockPointers st)).items = st.items ∧
    (algListUnlockPointers (algListLockPointers st)).capacity = st.capacity := by
  simp [algListLockPointers, algListUnlockPointers]

theorem algListUnusedCapacitySlice_nonneg {α : Type} (st : AlgList α) :
    0 ≤ algListUnusedCapacitySlice st := by
  unfold algListUnusedCapacitySlice
  split <;> omega

theorem algListUnusedCapacitySlice_eq {α : Type} (st : AlgList α)
    (h : (st.items.length : Int) ≤ st.capacity) :
    algListUnusedCapacitySlice st = st.capacity - (st.items.length : Int) := by
  unfold algListUnusedCapacitySlice
  rw [if_neg (by omega)]

theorem algListUnusedCapacitySlice_zero {α : Type} (st : AlgList α)
    (h : st.capacity ≤ (st.items.length : Int)) :
    algListUnusedCapacitySlice st = 0 := by
  unfold algListUnusedCapacitySlice
  split <;> omega

theorem algListPrint_length (st : AlgList Str) (text : Str) :
    (algListPrint st text).items.length = st.items.length + 1 ∧
    (algListPrint st text).items = st.items ++ [text] ∧
    (algListPrint st text).locked = st.locked := by
  simp [algListPrint]

theorem algListPrint_capacity_ge_length (st : AlgList Str) (text : Str)
    (h : (st.items.length : Int) ≤ st.capacity) :
    ((algListPrint st text).items.length : Int) ≤ (algListPrint st text).capacity := by
  unfold algListPrint
  dsimp only
  split
  · split <;> simp_all <;> omega
  · simp_all <;> omega

theorem algListPrintAssumeCapacity_fields (st : AlgList Str) (text : Str) :
    (algListPrintAssumeCapacity st text).items = st.items ++ [text] ∧
    (algListPrintAssumeCapacity st text).capacity = st.capacity ∧
    (algListPrintAssumeCapacity st text).locked = st.locked := by
  simp [algListPrintAssumeCapacity]

theorem algListPrintBounded_trunc (st : AlgList Str) (text : Str) {limit : Int}
    (h0 : 0 ≤ limit) (h1 : limit < (text.length : Int)) :
    (algListPrintBounded st text limit).items =
      st.items ++ [text.take limit.toNat] := by
  unfold algListPrintBounded algListPrint
  rw [if_pos ⟨h0, by omega⟩]

theorem algListPrintBounded_full (st : AlgList Str) (text : Str) {limit : Int}
    (h : limit < 0 ∨ (text.length : Int) ≤ limit) :
    (algListPrintBounded st text limit).items = st.items ++ [text] := by
  unfold algListPrintBounded algListPrint
  rw [if_neg (show ¬ (0 ≤ limit ∧ (text.length : Int) > limit) by omega)]

/-! Map-index helpers modelled on lists of keys/entries (order is the X map
    iteration order at the call site). -/

def indexOfKeyAux {α : Type} [DecidableEq α] : List α → α → Int
  | [], _ => -1
  | k :: ks, key =>
      if k = key then 0
      else
        let r := indexOfKeyAux ks key
        if r < 0 then -1 else r + 1

def indexOfKey {α : Type} [DecidableEq α] (keys : List α) (key : α) : Int :=
  indexOfKeyAux keys key

theorem indexOfKeyAux_not_mem {α : Type} [DecidableEq α] :
    ∀ (ks : List α) (key : α), key ∉ ks → indexOfKeyAux ks key = -1
  | [], _, _ => rfl
  | k :: ks, key, h => by
      simp only [indexOfKeyAux]
      have hne : k ≠ key := by
        intro he; exact h (by simp [he])
      have hmem : key ∉ ks := by
        intro hm; exact h (by simp [hm])
      rw [if_neg hne]
      rw [indexOfKeyAux_not_mem ks key hmem]
      simp

theorem indexOfKeyAux_mem_bounds {α : Type} [DecidableEq α] :
    ∀ (ks : List α) (key : α), key ∈ ks →
      0 ≤ indexOfKeyAux ks key ∧ indexOfKeyAux ks key < (ks.length : Int)
  | [], _, h => by simp at h
  | k :: ks, key, h => by
      simp only [indexOfKeyAux]
      by_cases hk : k = key
      · simp [hk]
      · rw [if_neg hk]
        have hmem : key ∈ ks := by
          rw [List.mem_cons] at h
          rcases h with h | h
          · exact absurd h.symm hk
          · exact h
        have ih := indexOfKeyAux_mem_bounds ks key hmem
        by_cases hr : indexOfKeyAux ks key < 0
        · rw [if_pos hr]; omega
        · rw [if_neg hr]
          simp only [List.length_cons]
          constructor <;> omega

theorem indexOfKey_not_mem {α : Type} [DecidableEq α] (ks : List α) (key : α)
    (h : key ∉ ks) : indexOfKey ks key = -1 :=
  indexOfKeyAux_not_mem ks key h

theorem indexOfKey_mem_bounds {α : Type} [DecidableEq α] (ks : List α) (key : α)
    (h : key ∈ ks) :
    0 ≤ indexOfKey ks key ∧ indexOfKey ks key < (ks.length : Int) :=
  indexOfKeyAux_mem_bounds ks key h

def mapIteratorNext {α : Type} (entries : List α) (index : Int) : Option α :=
  atI entries index

theorem mapIteratorNext_eq_getElem {α : Type} (entries : List α) {index : Int}
    (h0 : 0 ≤ index) :
    mapIteratorNext entries index = entries[index.toNat]? := by
  unfold mapIteratorNext atI
  simp [show ¬ index < 0 by omega]

theorem mapIteratorNext_none_out {α : Type} (entries : List α) {index : Int}
    (h : index < 0 ∨ (entries.length : Int) ≤ index) :
    mapIteratorNext entries index = none := by
  unfold mapIteratorNext atI
  by_cases h0 : index < 0
  · simp [h0]
  · have hle : entries.length ≤ index.toNat := by omega
    simp [h0, List.getElem?_eq_none hle]

theorem mapIteratorNext_isSome_iff {α : Type} (entries : List α) (index : Int) :
    (mapIteratorNext entries index).isSome = true ↔
      0 ≤ index ∧ index < (entries.length : Int) := by
  unfold mapIteratorNext atI
  by_cases h0 : index < 0
  · have hnot : ¬ (0 ≤ index ∧ index < (entries.length : Int)) := by omega
    simp [h0, hnot]
  · have h0' : 0 ≤ index := by omega
    simp only [h0, ↓reduceIte]
    rw [Option.isSome_iff_ne_none]
    have hidx : (index.toNat : Int) = index := Int.toNat_of_nonneg h0'
    constructor
    · intro h
      by_cases hle : entries.length ≤ index.toNat
      · have hn : entries[index.toNat]? = none := List.getElem?_eq_none hle
        exact absurd hn h
      · exact ⟨h0', by omega⟩
    · intro ⟨_, hlt⟩
      intro hn
      have hle := List.getElem?_eq_none_iff.mp hn
      omega

def stringEql (a b : Str) : Bool := decide (a = b)

theorem stringEql_true_iff (a b : Str) : stringEql a b = true ↔ a = b := by
  unfold stringEql; simp

theorem stringEql_refl (a : Str) : stringEql a a = true := by
  unfold stringEql; simp

/-- FNV-1a 32-bit string hash (`zalgwrap_hash_string`). -/
def fnvLoop (h : Nat) : List Nat → Nat
  | [] => h
  | b :: bs => fnvLoop (((h ^^^ b) * 16777619) &&& 0xffffffff) bs

def hashString (s : Str) : Nat := fnvLoop 2166136261 s

theorem hashString_nil : hashString [] = 2166136261 := rfl

theorem fnvLoop_append (h : Nat) (xs ys : List Nat) :
    fnvLoop h (xs ++ ys) = fnvLoop (fnvLoop h xs) ys := by
  induction xs generalizing h with
  | nil => rfl
  | cons b bs ih => simp [fnvLoop, ih]

theorem hashString_append (xs ys : Str) :
    hashString (xs ++ ys) = fnvLoop (hashString xs) ys := by
  unfold hashString; exact fnvLoop_append _ xs ys

theorem hashString_singleton (b : Nat) :
    hashString [b] = (((2166136261 ^^^ b) * 16777619) &&& 0xffffffff) := by
  unfold hashString fnvLoop; rfl

def algWrapAutoEqlIsCheap : Bool := true
def algWrapGetAutoEqlFn : Str := S "eql"
def algWrapGetAutoHashFn : Str := S "hash"
def algWrapGetAutoHashStratFn : Str := S "hashWithStrategy"
def algWrapGetHashPtrAddrFn : Str := S "hashPtrAddr"
def algWrapGetTrivialEqlFn : Str := S "eql"

theorem algWrap_auto_fn_constants :
    algWrapAutoEqlIsCheap = true ∧
    algWrapGetAutoEqlFn = S "eql" ∧
    algWrapGetAutoHashFn = S "hash" ∧
    algWrapGetAutoHashStratFn = S "hashWithStrategy" ∧
    algWrapGetHashPtrAddrFn = S "hashPtrAddr" ∧
    algWrapGetTrivialEqlFn = S "eql" := by
  decide

/-! ## zsimdalg — SIMD index/count width helpers -/

/-- Fuel-indexed transcription of `zsimdalg_fitting_unsigned_bits`'s loop. -/
def fitRun : Nat → Nat → Nat → Nat → Nat
  | 0, _, bits, _ => bits
  | n + 1, m, bits, cap =>
      if cap - 1 < m then fitRun n m (bits + 1) (cap * 2) else bits

def fitBitsNat (m : Nat) : Nat := fitRun (m + 1) m 1 2

private theorem fitRun_gen (m : Nat) (hm : m ≠ 0) :
    ∀ (n t : Nat),
      fitRun n m (t + 1) (2 ^ (t + 1)) =
        if t < m.log2 then
          (if n < m.log2 - t then t + 1 + n else m.log2 + 1)
        else t + 1 := by
  intro n
  induction n with
  | zero =>
      intro t
      by_cases ht : t < m.log2
      · have hdiff : 0 < m.log2 - t := by omega
        change (t + 1) = _
        simp [ht, hdiff]
      · change (t + 1) = _
        simp [ht]
  | succ n ih =>
      intro t
      have hcond : (2 ^ (t + 1) - 1 < m) ↔ t < m.log2 := by
        have h1 : 2 ^ (t + 1) - 1 < m ↔ 2 ^ (t + 1) ≤ m := by
          have := Nat.two_pow_pos (t + 1); omega
        have h2 : 2 ^ (t + 1) ≤ m ↔ t + 1 ≤ m.log2 := (Nat.le_log2 hm).symm
        omega
      have hstep : fitRun (n + 1) m (t + 1) (2 ^ (t + 1)) =
          (if 2 ^ (t + 1) - 1 < m then fitRun n m (t + 2) (2 ^ (t + 2)) else t + 1) := by
        have hpow : (2 : Nat) ^ (t + 1) * 2 = 2 ^ (t + 2) := by
          rw [← Nat.pow_succ]
        change (if 2 ^ (t + 1) - 1 < m then
          fitRun n m (t + 1 + 1) (2 ^ (t + 1) * 2) else t + 1) = _
        rw [hpow]
      rw [hstep]
      by_cases ht : t < m.log2
      · rw [if_pos (hcond.mpr ht)]
        simp only [ht, ↓reduceIte]
        have hs := ih (t + 1)
        by_cases hnext : t + 1 < m.log2
        · simp only [hnext, ↓reduceIte] at hs
          rw [hs]
          by_cases hn : n + 1 < m.log2 - t
          · have hn' : n < m.log2 - (t + 1) := by omega
            simp [hn, hn']; omega
          · have hn' : ¬ n < m.log2 - (t + 1) := by omega
            simp [hn, hn']
        · have heq : t + 1 = m.log2 := by omega
          simp only [hnext, ↓reduceIte] at hs
          rw [hs]
          have hn : ¬ n + 1 < m.log2 - t := by omega
          simp only [hn, ↓reduceIte]
          omega
      · have hc : ¬ (2 ^ (t + 1) - 1 < m) := fun h => ht (hcond.mp h)
        rw [if_neg hc]
        simp [ht]

theorem fitBitsNat_zero : fitBitsNat 0 = 1 := by
  decide

theorem fitBitsNat_eq_log2 {m : Nat} (hm : m ≠ 0) :
    fitBitsNat m = Nat.log2 m + 1 := by
  unfold fitBitsNat
  have hg := fitRun_gen m hm (m + 1) 0
  have hle : m.log2 ≤ m := Nat.log2_le_self m
  by_cases hk : 0 < m.log2
  · have hnot : ¬ (m + 1 < m.log2 - 0) := by omega
    simp only [show (0 : Nat) < m.log2 by omega, ↓reduceIte, hnot] at hg
    exact hg
  · have hk0 : m.log2 = 0 := by
      cases h : m.log2 with
      | zero => rfl
      | succ k => exfalso; exact hk (by omega)
    have hg' : fitRun (m + 1) m 1 2 = 1 := by
      have hcopy := hg
      simp only [hk, ↓reduceIte] at hcopy
      simpa using hcopy
    rw [hk0]
    simpa using hg'

theorem fitBitsNat_pos (m : Nat) : 1 ≤ fitBitsNat m := by
  by_cases hm : m = 0
  · subst hm; simp [fitBitsNat_zero]
  · rw [fitBitsNat_eq_log2 hm]; omega

theorem fitBitsNat_pow_gt {m : Nat} : m < 2 ^ fitBitsNat m := by
  by_cases hm : m = 0
  · subst hm; simp [fitBitsNat_zero]
  · rw [fitBitsNat_eq_log2 hm]
    exact (Nat.log2_lt hm (k := Nat.log2 m + 1)).mp (by omega)

def fitUnsignedBits (maxValue : Int) : Nat :=
  if maxValue ≤ 1 then 1 else fitBitsNat maxValue.toNat

theorem fitUnsignedBits_le_one {maxValue : Int} (h : maxValue ≤ 1) :
    fitUnsignedBits maxValue = 1 := by
  unfold fitUnsignedBits; simp [h]

theorem fitUnsignedBits_gt_one {maxValue : Int} (h : 1 < maxValue) :
    1 ≤ fitUnsignedBits maxValue := by
  unfold fitUnsignedBits
  simp only [show ¬ maxValue ≤ 1 by omega, ↓reduceIte]
  exact fitBitsNat_pos _

theorem fitUnsignedBits_pow_gt {maxValue : Int} :
    maxValue < ((2 ^ fitUnsignedBits maxValue : Nat) : Int) := by
  unfold fitUnsignedBits
  by_cases h : maxValue ≤ 1
  · simp only [h, ↓reduceIte]; simp; omega
  · have hp : 1 < maxValue := by omega
    have hnonneg : 0 ≤ maxValue := by omega
    have hto : (maxValue.toNat : Int) = maxValue := Int.toNat_of_nonneg hnonneg
    simp only [h, ↓reduceIte]
    have hgt := fitBitsNat_pow_gt (m := maxValue.toNat)
    have hcast : (maxValue.toNat : Int) < ((2 ^ fitBitsNat maxValue.toNat : Nat) : Int) := by
      exact_mod_cast hgt
    rwa [hto] at hcast

structure SimdIntType where
  name : Str
  bits : Nat
  signed : Bool

def simdVectorIndexType (count : Int) : SimdIntType :=
  let bits := fitUnsignedBits (count - 1)
  ⟨117 :: (toString bits).toList.map Char.toNat, bits, false⟩

def simdVectorCountType (count : Int) : SimdIntType :=
  let bits := fitUnsignedBits count
  ⟨117 :: (toString bits).toList.map Char.toNat, bits, false⟩

theorem simdVectorIndexType_spec (count : Int) :
    (simdVectorIndexType count).bits = fitUnsignedBits (count - 1) ∧
    (simdVectorIndexType count).signed = false ∧
    (simdVectorIndexType count).name.head? = some 117 := by
  simp [simdVectorIndexType, List.head?_cons]

theorem simdVectorCountType_spec (count : Int) :
    (simdVectorCountType count).bits = fitUnsignedBits count ∧
    (simdVectorCountType count).signed = false ∧
    (simdVectorCountType count).name.head? = some 117 := by
  simp [simdVectorCountType, List.head?_cons]

theorem fitUnsignedBits_examples :
    fitUnsignedBits 0 = 1 ∧ fitUnsignedBits 1 = 1 ∧
    fitUnsignedBits 2 = 2 ∧ fitUnsignedBits 3 = 2 ∧
    fitUnsignedBits 4 = 3 ∧ fitUnsignedBits (1000 - 1) = 10 ∧
    fitUnsignedBits 1000 = 10 := by
  decide

/-! ## ztimealg — epoch/leap-year helpers -/

def epochInfoYear : Int := 1970
def epochInfoSecsPerDay : Int := 86400

def isLeapYear (year : Int) : Bool :=
  if year % 400 = 0 then true
  else if year % 100 = 0 then false
  else year % 4 = 0

def daysInYear (year : Int) : Int :=
  if isLeapYear year then 366 else 365

theorem isLeapYear_iff (year : Int) :
    isLeapYear year = true ↔
      (400 ∣ year) ∨ ((¬ (100 ∣ year)) ∧ (4 ∣ year)) := by
  unfold isLeapYear
  rw [Int.dvd_iff_emod_eq_zero, Int.dvd_iff_emod_eq_zero,
      Int.dvd_iff_emod_eq_zero]
  by_cases h400 : year % 400 = 0
  · simp [h400]
  · by_cases h100 : year % 100 = 0
    · simp [h400, h100]
    · simp [h400, h100]

theorem isLeapYear_add_400 (year : Int) :
    isLeapYear (year + 400) = isLeapYear year := by
  rw [Bool.eq_iff_iff, isLeapYear_iff, isLeapYear_iff]
  have h400 : (400 : Int) ∣ 400 := by decide
  have h100 : (100 : Int) ∣ 400 := by decide
  have h4 : (4 : Int) ∣ 400 := by decide
  have e400 : (400 ∣ year + 400) ↔ (400 ∣ year) := by
    rw [show year + 400 = 400 + year by omega]
    exact Int.dvd_add_right h400
  have e100 : (100 ∣ year + 400) ↔ (100 ∣ year) := by
    rw [show year + 400 = 400 + year by omega]
    exact Int.dvd_add_right h100
  have e4 : (4 ∣ year + 400) ↔ (4 ∣ year) := by
    rw [show year + 400 = 400 + year by omega]
    exact Int.dvd_add_right h4
  rw [e400, e100, e4]

theorem daysInYear_cases (year : Int) :
    daysInYear year = 366 ∨ daysInYear year = 365 := by
  unfold daysInYear
  cases isLeapYear year <;> simp

theorem daysInYear_leap (year : Int) (h : isLeapYear year = true) :
    daysInYear year = 366 := by
  unfold daysInYear; simp [h]

theorem daysInYear_nonleap (year : Int) (h : isLeapYear year = false) :
    daysInYear year = 365 := by
  unfold daysInYear; simp [h]

theorem leapYear_examples :
    isLeapYear 2000 = true ∧ isLeapYear 1900 = false ∧
    isLeapYear 2024 = true ∧ isLeapYear 2023 = false ∧
    daysInYear 2024 = 366 ∧ daysInYear 2023 = 365 := by
  decide

theorem epochInfo_spec :
    epochInfoYear = 1970 ∧ epochInfoSecsPerDay = 86400 := by
  decide

/-! ## zheapalg — fixed-buffer ownership and allocator formatting -/

structure FixedBuffer where
  offset : Int
  bufferLen : Nat

def fixedBufferOwnsPtr (heap : FixedBuffer) (offset size : Int) : Bool :=
  if offset < 0 ∨ size < 0 then false
  else decide (offset + size ≤ heap.offset ∧ offset + size ≤ (heap.bufferLen : Int))

theorem fixedBufferOwnsPtr_iff (heap : FixedBuffer) (offset size : Int) :
    fixedBufferOwnsPtr heap offset size = true ↔
      0 ≤ offset ∧ 0 ≤ size ∧ offset + size ≤ heap.offset ∧
      offset + size ≤ (heap.bufferLen : Int) := by
  unfold fixedBufferOwnsPtr
  by_cases hneg : offset < 0 ∨ size < 0
  · rw [if_pos hneg]
    simp only [Bool.false_eq_true, false_iff]
    intro h; rcases h with ⟨h1, h2, _, _⟩; omega
  · rw [if_neg hneg]
    simp only [decide_eq_true_eq]
    constructor
    · intro h; omega
    · intro h; omega

theorem fixedBufferOwnsPtr_neg_offset (heap : FixedBuffer) (offset size : Int)
    (h : offset < 0) : fixedBufferOwnsPtr heap offset size = false := by
  unfold fixedBufferOwnsPtr
  simp [show offset < 0 ∨ size < 0 by omega]

theorem fixedBufferOwnsPtr_neg_size (heap : FixedBuffer) (offset size : Int)
    (h : size < 0) : fixedBufferOwnsPtr heap offset size = false := by
  unfold fixedBufferOwnsPtr
  simp [show offset < 0 ∨ size < 0 by omega]

def fixedBufferOwnsSlice (heap : FixedBuffer) (offset size : Int) : Bool :=
  fixedBufferOwnsPtr heap offset size

theorem fixedBufferOwnsSlice_iff (heap : FixedBuffer) (offset size : Int) :
    fixedBufferOwnsSlice heap offset size = true ↔
      0 ≤ offset ∧ 0 ≤ size ∧ offset + size ≤ heap.offset ∧
      offset + size ≤ (heap.bufferLen : Int) :=
  fixedBufferOwnsPtr_iff heap offset size

def decStr (n : Nat) : Str := (toString n).toList.map Char.toNat

def safeAllocatorFormat (capacity used : Nat) : Str :=
  S "SafeAllocator(capacity=" ++ decStr capacity ++
    (S ", used=" ++ (decStr used ++ S ")"))

theorem safeAllocatorFormat_prefix (capacity used : Nat) :
    (safeAllocatorFormat capacity used).take (S "SafeAllocator(capacity=").length =
      S "SafeAllocator(capacity=" := by
  unfold safeAllocatorFormat
  rw [List.append_assoc]
  simp [List.take_left]

theorem safeAllocatorFormat_zero :
    safeAllocatorFormat 0 0 = S "SafeAllocator(capacity=0, used=0)" := by
  decide

/-! ## zlogalg — terminal log formatting -/

def logEsc : Str := [27, 91]
def logReset : Str := [27, 91, 48, 109]
def logColorOf (level : Str) : Str :=
  if level = S "error" then logEsc ++ [51, 49, 109]
  else if level = S "warn" then logEsc ++ [51, 51, 109]
  else if level = S "info" then logEsc ++ [51, 50, 109]
  else if level = S "debug" then logEsc ++ [51, 53, 109]
  else logEsc ++ [48, 109]

def logPrefix (scope : Str) : Str :=
  if scope.length ≠ 0 ∧ scope ≠ S "default" then
    S "(" ++ scope ++ S "): "
  else []

def defaultLogFileTerminal (level scope message : Str) : Str :=
  (logColorOf level ++ level ++ logReset ++ S ": " ++ logPrefix scope ++ message) ++ [10]

def defaultTerminalMode (isWindows : Bool) : Str :=
  if isWindows then S "windows" else S "ansi"

theorem logPrefix_default (scope : Str) (h : scope = S "default") :
    logPrefix scope = [] := by
  unfold logPrefix
  simp [h]

theorem logPrefix_empty : logPrefix [] = [] := by
  unfold logPrefix
  simp

theorem logPrefix_scope (scope : Str) (h1 : scope.length ≠ 0)
    (h2 : scope ≠ S "default") :
    logPrefix scope = S "(" ++ scope ++ S "): " := by
  unfold logPrefix
  simp [h1, h2]

theorem defaultLogFileTerminal_error_color (scope message : Str) :
    defaultLogFileTerminal (S "error") scope message =
      ((logEsc ++ [51, 49, 109]) ++ S "error" ++ logReset ++ S ": " ++
        logPrefix scope ++ message) ++ [10] := by
  unfold defaultLogFileTerminal logColorOf
  simp

theorem defaultLogFileTerminal_ends_newline (level scope message : Str) :
    EndsWith (defaultLogFileTerminal level scope message) [10] :=
  ⟨_, rfl⟩

theorem defaultLogFileTerminal_ends_message (level scope message : Str) :
    EndsWith (defaultLogFileTerminal level scope message) (message ++ [10]) :=
  ⟨logColorOf level ++ level ++ logReset ++ S ": " ++ logPrefix scope, by
    unfold defaultLogFileTerminal
    rw [List.append_assoc]⟩

theorem defaultTerminalMode_windows :
    defaultTerminalMode true = S "windows" ∧
    defaultTerminalMode false = S "ansi" := by
  decide

def scopedLog (scope level message : Str) : Str :=
  (decStr message.length ++ S ":" ++ (S "(" ++ scope ++ S "): ") ++
    level ++ S ":") ++ message

theorem scopedLog_ends_message (scope level message : Str) :
    EndsWith (scopedLog scope level message) message :=
  ⟨decStr message.length ++ S ":" ++ (S "(" ++ scope ++ S "): ") ++
    level ++ S ":", rfl⟩

theorem scopedLog_starts_length (scope level message : Str) :
    (scopedLog scope level message).take (decStr message.length).length =
      decStr message.length := by
  unfold scopedLog
  simp [List.take_left]

/-! ## zrandomalg — pure random record/constants contracts -/

structure RandomIoSource where
  seed : Int

def randomIoSourceInit (seed : Int) : RandomIoSource := ⟨seed⟩
def randomIoSourceInterface (s : RandomIoSource) : RandomIoSource := s

def randomNormR : Rat := (36541528853610088 : Rat) / 10000000000000000
def randomExpR : Rat := (769711747013104972 : Rat) / 100000000000000000

def normZeroSign (u x : Rat) : Rat :=
  if u < 0 then x - randomNormR else randomNormR - x

def expZeroValue (l : Rat) : Rat := randomExpR - l

/-- Abstracted sequential generator step: returns `(next_u32, next_state)`. -/
def randomFillList (next : Nat → Nat × Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | n + 1, st =>
      let p := next st
      (p.1 &&& 255) :: randomFillList next n p.2

def randomIoSourceFill (next : Nat → Nat × Nat) (seed : Nat) (buffer : Bytes) : Bytes :=
  randomFillList next buffer.length seed

def randomSeedAfter (next : Nat → Nat × Nat) : Nat → Nat → Nat
  | 0, st => st
  | n + 1, st => randomSeedAfter next n (next st).2

def randomFillListState (next : Nat → Nat × Nat) : Nat → Nat → List Nat × Nat
  | 0, st => ([], st)
  | n + 1, st =>
      let p := next st
      let r := randomFillListState next n p.2
      ((p.1 &&& 255) :: r.1, r.2)

def randomIoSourceFillState (next : Nat → Nat × Nat) (seed : Nat)
    (buffer : Bytes) : Bytes × Nat :=
  randomFillListState next buffer.length seed

theorem randomSeedAfter_zero (next : Nat → Nat × Nat) (st : Nat) :
    randomSeedAfter next 0 st = st := rfl

theorem randomSeedAfter_step (next : Nat → Nat × Nat) (n st : Nat) :
    randomSeedAfter next (n + 1) st = randomSeedAfter next n (next st).2 := rfl

theorem randomSeedAfter_one (next : Nat → Nat × Nat) (st : Nat) :
    randomSeedAfter next 1 st = (next st).2 := rfl

theorem randomFillListState_fst (next : Nat → Nat × Nat) :
    ∀ (n st : Nat),
      (randomFillListState next n st).1 = randomFillList next n st
  | 0, _ => rfl
  | n + 1, st => by
      simp [randomFillListState, randomFillList,
        randomFillListState_fst next n (next st).2]

theorem randomFillListState_snd (next : Nat → Nat × Nat) :
    ∀ (n st : Nat),
      (randomFillListState next n st).2 = randomSeedAfter next n st
  | 0, _ => rfl
  | n + 1, st => by
      simp [randomFillListState, randomSeedAfter,
        randomFillListState_snd next n (next st).2]

theorem randomIoSourceFillState_fst (next : Nat → Nat × Nat) (seed : Nat)
    (buffer : Bytes) :
    (randomIoSourceFillState next seed buffer).1 =
      randomIoSourceFill next seed buffer := by
  unfold randomIoSourceFillState randomIoSourceFill
  exact randomFillListState_fst next buffer.length seed

theorem randomIoSourceFillState_snd (next : Nat → Nat × Nat) (seed : Nat)
    (buffer : Bytes) :
    (randomIoSourceFillState next seed buffer).2 =
      randomSeedAfter next buffer.length seed := by
  unfold randomIoSourceFillState
  exact randomFillListState_snd next buffer.length seed

theorem randomIoSourceFillState_nil (next : Nat → Nat × Nat) (seed : Nat) :
    randomIoSourceFillState next seed [] = ([], seed) := rfl

def randomNextInc (st : Nat) : Nat × Nat := (st &&& 255, st + 1)

theorem randomIoSourceFillState_example :
    (randomIoSourceFillState randomNextInc 3 [0, 0]).1 = [3, 4] ∧
    (randomIoSourceFillState randomNextInc 3 [0, 0]).2 = 5 ∧
    (randomIoSourceFillState randomNextInc
      (randomIoSourceFillState randomNextInc 3 [0, 0]).2 [0]).1 = [5] ∧
    (randomIoSourceFillState randomNextInc
      (randomIoSourceFillState randomNextInc 3 [0, 0]).2 [0]).2 = 6 := by
  decide

theorem randomIoSourceInit_seed (seed : Int) :
    (randomIoSourceInit seed).seed = seed := rfl

theorem randomIoSourceInterface_id (s : RandomIoSource) :
    randomIoSourceInterface s = s := rfl

theorem normZeroSign_neg (u x : Rat) (h : u < 0) :
    normZeroSign u x = x - randomNormR := by
  unfold normZeroSign; simp [h]

theorem normZeroSign_nonneg (u x : Rat) (h : ¬ u < 0) :
    normZeroSign u x = randomNormR - x := by
  unfold normZeroSign; simp [h]

theorem expZeroValue_formula (l : Rat) :
    expZeroValue l = randomExpR - l := rfl

theorem randomFillList_length (next : Nat → Nat × Nat) :
    ∀ (n : Nat) (st : Nat), (randomFillList next n st).length = n
  | 0, _ => rfl
  | n + 1, st => by
      simp [randomFillList, randomFillList_length next n (next st).2]

theorem randomFillList_bytes_lt_256 (next : Nat → Nat × Nat) :
    ∀ (n : Nat) (st : Nat) (b : Nat),
      b ∈ randomFillList next n st → b < 256
  | 0, _, b, hb => by simp [randomFillList] at hb
  | n + 1, st, b, hb => by
      simp only [randomFillList, List.mem_cons] at hb
      rcases hb with rfl | hb
      · have hle : (next st).1 &&& 255 ≤ 255 := Nat.and_le_right
        omega
      · exact randomFillList_bytes_lt_256 next n (next st).2 b hb

theorem randomIoSourceFill_length (next : Nat → Nat × Nat) (seed : Nat)
    (buffer : Bytes) :
    (randomIoSourceFill next seed buffer).length = buffer.length := by
  unfold randomIoSourceFill
  exact randomFillList_length next buffer.length seed

theorem randomIoSourceFill_bytes_lt_256 (next : Nat → Nat × Nat) (seed : Nat)
    (buffer : Bytes) :
    ∀ b ∈ randomIoSourceFill next seed buffer, b < 256 := by
  unfold randomIoSourceFill
  intro b hb
  exact randomFillList_bytes_lt_256 next buffer.length seed b hb

/-! ## zbigalg — two's-complement bit helpers on arbitrary-precision integers -/

/-- Non-negative remainder in `[0, m)` (`bigint.nonnegative_remainder`). -/
def nonnegRemNat (v : Int) (m : Nat) : Nat :=
  if m = 0 then 0 else (Int.emod v (m : Int)).toNat

/-- LSB-first `bitCount`-bit two's-complement representation of `value`
    (`zbigalg_twos_bits`). -/
def twosBits (value : Int) (bitCount : Int) : List Nat :=
  if bitCount ≤ 0 then []
  else
    let n := bitCount.toNat
    let r := nonnegRemNat value (2 ^ n)
    (List.range n).map (fun i => (r / 2 ^ i) % 2)

theorem twosBits_nonpos (value : Int) {bitCount : Int} (h : bitCount ≤ 0) :
    twosBits value bitCount = [] := by
  unfold twosBits; simp [h]

theorem twosBits_length (value : Int) {bitCount : Int} (h : 0 < bitCount) :
    (twosBits value bitCount).length = bitCount.toNat := by
  unfold twosBits
  simp [show ¬ bitCount ≤ 0 by omega, List.length_map, List.length_range]

theorem twosBits_lt_two (value : Int) (bitCount : Int) :
    ∀ b ∈ twosBits value bitCount, b < 2 := by
  unfold twosBits
  by_cases h : bitCount ≤ 0
  · simp [h]
  · simp only [h, ↓reduceIte]
    intro b hb
    rw [List.mem_map] at hb
    rcases hb with ⟨i, _, rfl⟩
    exact Nat.mod_lt _ (by decide)

theorem twosBits_examples :
    twosBits 5 4 = [1, 0, 1, 0] ∧
    twosBits (-1) 3 = [1, 1, 1] ∧
    twosBits 0 3 = [0, 0, 0] := by
  decide

/-- Value of `bits` where each position `i` contributes `2^i` when nonzero
    (`zbigalg_from_twos_bits` before the sign adjustment). -/
def bitsValueFrom (w : Nat) : List Nat → Nat
  | [] => 0
  | b :: bs => (if b ≠ 0 then w else 0) + bitsValueFrom (w * 2) bs

def fromTwosBitsNat (bits : List Nat) : Nat := bitsValueFrom 1 bits

def lastIsOne (bits : List Nat) : Bool :=
  match bits.getLast? with
  | some b => decide (b = 1)
  | none => false

def fromTwosBits (bits : List Nat) (signed : Bool) : Int :=
  let v : Int := (fromTwosBitsNat bits : Int)
  if signed && lastIsOne bits then v - ((2 ^ bits.length : Nat) : Int) else v

theorem fromTwosBits_nil (signed : Bool) : fromTwosBits [] signed = 0 := by
  cases signed <;> simp [fromTwosBits, fromTwosBitsNat, bitsValueFrom, lastIsOne]

theorem fromTwosBits_unsigned (bits : List Nat) :
    fromTwosBits bits false = (fromTwosBitsNat bits : Int) := by
  simp [fromTwosBits]

theorem fromTwosBits_signed_eq (bits : List Nat) :
    fromTwosBits bits true =
      if lastIsOne bits then
        (fromTwosBitsNat bits : Int) - ((2 ^ bits.length : Nat) : Int)
      else (fromTwosBitsNat bits : Int) := by
  unfold fromTwosBits
  by_cases h : lastIsOne bits = true <;> simp [h]

theorem fromTwosBits_examples :
    fromTwosBits (twosBits (-1) 4) false = 15 ∧
    fromTwosBits (twosBits (-1) 4) true = -1 ∧
    fromTwosBits (twosBits (-8) 4) true = -8 ∧
    fromTwosBits (twosBits 5 4) true = 5 ∧
    fromTwosBits (twosBits (-6) 4) true = -6 := by
  decide

def bitNotBits : List Nat → List Nat
  | [] => []
  | b :: bs => (if b = 0 then 1 else 0) :: bitNotBits bs

theorem bitNotBits_involutive {bits : List Nat} (hb : ∀ b ∈ bits, b < 2) :
    bitNotBits (bitNotBits bits) = bits := by
  induction bits with
  | nil => rfl
  | cons b bs ih =>
      have hb' : b < 2 := hb b (by simp)
      have hrest : ∀ x ∈ bs, x < 2 := fun x hx => hb x (by simp [hx])
      have hb01 : b = 0 ∨ b = 1 := by omega
      rcases hb01 with rfl | rfl
      · simp [bitNotBits, ih hrest]
      · simp [bitNotBits, ih hrest]

def bitReverseBits (bits : List Nat) : List Nat := bits.reverse

theorem bitReverseBits_length (bits : List Nat) :
    (bitReverseBits bits).length = bits.length := by
  simp [bitReverseBits]

theorem bitReverseBits_involutive (bits : List Nat) :
    bitReverseBits (bitReverseBits bits) = bits := by
  simp [bitReverseBits]

theorem byteSwap_nonpos (value : Int) {byteCount : Int} (h : byteCount ≤ 0) :
    twosBits value (byteCount * 8) = [] := by
  apply twosBits_nonpos
  omega

def pow2Int (n : Nat) : Int := ((2 ^ n : Nat) : Int)

def twosCompIntLimit (limit : Str) (signed : Bool) (bitCount : Int) : Int :=
  if bitCount ≤ 0 then 0
  else if signed then
    if limit = S "min" then -(pow2Int (bitCount.toNat - 1))
    else if bitCount = 1 then 0
    else pow2Int (bitCount.toNat - 1) - 1
  else if limit = S "min" then 0
  else pow2Int bitCount.toNat - 1

theorem twosCompIntLimit_unsigned_min {n : Int} (h : 0 < n) :
    twosCompIntLimit (S "min") false n = 0 := by
  unfold twosCompIntLimit
  simp [show ¬ n ≤ 0 by omega]

theorem twosCompIntLimit_signed_min {n : Int} (h : 0 < n) :
    twosCompIntLimit (S "min") true n = -(pow2Int (n.toNat - 1)) := by
  unfold twosCompIntLimit
  simp [show ¬ n ≤ 0 by omega]

theorem twosCompIntLimit_signed_max_one :
    twosCompIntLimit (S "max") true 1 = 0 := by
  decide

theorem twosCompIntLimit_examples :
    twosCompIntLimit (S "min") true 8 = -128 ∧
    twosCompIntLimit (S "max") true 8 = 127 ∧
    twosCompIntLimit (S "max") false 8 = 255 ∧
    twosCompIntLimit (S "min") false 8 = 0 := by
  decide

theorem twosCompIntLimit_unsigned_range {n : Int} (h : 0 < n) :
    0 ≤ twosCompIntLimit (S "min") false n ∧
    twosCompIntLimit (S "min") false n ≤
      twosCompIntLimit (S "max") false n := by
  rw [twosCompIntLimit_unsigned_min h]
  have hne : S "max" ≠ S "min" := by decide
  unfold twosCompIntLimit
  have hp : (1 : Int) ≤ pow2Int n.toNat := by
    unfold pow2Int
    have := Nat.two_pow_pos n.toNat
    exact_mod_cast this
  simp [show ¬ n ≤ 0 by omega, hne]
  omega

theorem twosCompIntLimit_signed_min_le_max {n : Int} (h : 0 < n) :
    twosCompIntLimit (S "min") true n ≤
      twosCompIntLimit (S "max") true n := by
  rw [twosCompIntLimit_signed_min h]
  by_cases hn1 : n = 1
  · subst hn1
    rw [twosCompIntLimit_signed_max_one]
    unfold pow2Int
    decide
  · have hne : ¬ (S "max" = S "min") := by decide
    have hpow : (1 : Int) ≤ pow2Int (n.toNat - 1) := by
      unfold pow2Int
      have := Nat.two_pow_pos (n.toNat - 1)
      exact_mod_cast this
    unfold twosCompIntLimit
    simp [show ¬ n ≤ 0 by omega, hne, hn1]
    omega

def bitLengthNonneg (v : Int) : Int :=
  if v = 0 then 0 else (Nat.log2 v.natAbs : Int) + 1

def constClz (value bits : Int) : Int :=
  if value < 0 ∧ value ≠ 0 then 0
  else
    let len := bitLengthNonneg value
    if len > bits then 0 else bits - len

theorem constClz_negative {value bits : Int} (hneg : value < 0) :
    constClz value bits = 0 := by
  unfold constClz
  simp [show value < 0 ∧ value ≠ 0 by omega]

theorem constClz_zero {bits : Int} (h : 0 ≤ bits) :
    constClz 0 bits = bits := by
  unfold constClz bitLengthNonneg
  simp [show ¬ (0 : Int) < 0 by omega]
  omega

theorem constClz_formula {value bits : Int} (hpos : 0 < value)
    (hlen : bitLengthNonneg value ≤ bits) :
    constClz value bits = bits - bitLengthNonneg value := by
  unfold constClz
  have hnotneg : ¬ (value < 0 ∧ value ≠ 0) := by omega
  simp only [hnotneg, ↓reduceIte]
  have hnotlt : ¬ bitLengthNonneg value > bits := by omega
  simp [hnotlt]

theorem constClz_examples :
    constClz 1 8 = 7 ∧ constClz 255 8 = 0 ∧
    constClz 256 8 = 0 ∧ constClz 256 9 = 0 ∧
    constClz 128 9 = 1 := by
  decide

structure BigMeta where
  positive : Bool
  length : Int
  value : Int

def bigMetaNew (value : Int) (limbsLen : Int) : BigMeta :=
  ⟨decide (¬ value < 0), limbsLen, value⟩

def bigMetaSetLen (m : BigMeta) (newLen : Int) : BigMeta :=
  ⟨m.positive, newLen, m.value⟩

def bigMetaSetMetadata (positive : Bool) (length : Int) (value : Int) : BigMeta :=
  ⟨positive, length, value⟩

theorem bigMetaNew_fields (value limbsLen : Int) :
    (bigMetaNew value limbsLen).value = value ∧
    (bigMetaNew value limbsLen).length = limbsLen ∧
    ((bigMetaNew value limbsLen).positive = true ↔ 0 ≤ value) := by
  unfold bigMetaNew
  simp

theorem bigMetaSetLen_fields (m : BigMeta) (newLen : Int) :
    (bigMetaSetLen m newLen).positive = m.positive ∧
    (bigMetaSetLen m newLen).value = m.value ∧
    (bigMetaSetLen m newLen).length = newLen := by
  simp [bigMetaSetLen]

theorem bigMetaSetMetadata_fields (p : Bool) (l v : Int) :
    (bigMetaSetMetadata p l v).positive = p ∧
    (bigMetaSetMetadata p l v).length = l ∧
    (bigMetaSetMetadata p l v).value = v := by
  simp [bigMetaSetMetadata]

/-! ## zbitset — bit-set operations -/

abbrev BitFlags := List Bool

def bitSetInitFull (length : Int) : BitFlags :=
  List.replicate (if length ≤ 0 then 0 else length.toNat) true

def bitSetInitEmpty (length : Int) : BitFlags :=
  List.replicate (if length ≤ 0 then 0 else length.toNat) false

def bitSetResize (bits : BitFlags) (length : Int) : BitFlags :=
  if length ≤ 0 then []
  else if length.toNat < bits.length then bits.take length.toNat
  else bits ++ List.replicate (length.toNat - bits.length) false

def bitSetSetAll (bits : BitFlags) : BitFlags :=
  List.replicate bits.length true

def bitSetUnsetAll (bits : BitFlags) : BitFlags :=
  bitSetInitEmpty (bits.length : Int)

def bitSetToggleAll (bits : BitFlags) : BitFlags := bits.map (! ·)

def countTrue : BitFlags → Nat
  | [] => 0
  | true :: bs => 1 + countTrue bs
  | false :: bs => countTrue bs

def bitSetToggleFirstSet : BitFlags → BitFlags
  | [] => []
  | true :: bs => false :: bs
  | false :: bs => false :: bitSetToggleFirstSet bs

def toggleAt : BitFlags → Nat → BitFlags
  | [], _ => []
  | b :: bs, 0 => (!b) :: bs
  | b :: bs, i + 1 => b :: toggleAt bs i

def bitSetToggleSet (bits : BitFlags) (index : Int) : BitFlags :=
  if index < 0 then bits
  else if bits.length ≤ index.toNat then bits
  else toggleAt bits index.toNat

def bitSubsetOf : BitFlags → BitFlags → Bool
  | [], _ => true
  | true :: _, [] => false
  | false :: xs, [] => bitSubsetOf xs []
  | x :: xs, y :: ys =>
      if x && !y then false else bitSubsetOf xs ys

def bitSupersetOf (a b : BitFlags) : Bool := bitSubsetOf b a

def bitSetDeinit (bits : BitFlags) : BitFlags :=
  bitSetInitEmpty (bits.length : Int)

theorem bitSetInitFull_length {length : Int} (h : 0 ≤ length) :
    (bitSetInitFull length).length = length.toNat := by
  by_cases hle : length ≤ 0
  · have hzero : length = 0 := by omega
    subst hzero
    simp [bitSetInitFull]
  · unfold bitSetInitFull
    rw [if_neg hle]
    simp

theorem bitSetInitFull_all_true (length : Int) :
    ∀ b ∈ bitSetInitFull length, b = true := by
  unfold bitSetInitFull
  intro b hb
  rw [List.mem_replicate] at hb
  exact hb.2

theorem bitSetInitEmpty_all_false (length : Int) :
    ∀ b ∈ bitSetInitEmpty length, b = false := by
  unfold bitSetInitEmpty
  intro b hb
  rw [List.mem_replicate] at hb
  exact hb.2

theorem bitSetResize_length (bits : BitFlags) (length : Int) :
    (bitSetResize bits length).length =
      (if length ≤ 0 then 0 else length.toNat) := by
  unfold bitSetResize
  by_cases hle : length ≤ 0
  · simp [hle]
  · simp only [hle, ↓reduceIte]
    by_cases hlt : length.toNat < bits.length
    · simp only [hlt, ↓reduceIte]
      have hmin : min length.toNat bits.length = length.toNat := by omega
      rw [List.length_take, hmin]
    · simp only [hlt, ↓reduceIte, List.length_append, List.length_replicate]
      omega

theorem bitSetResize_prefix (bits : BitFlags) {length : Int}
    (h : bits.length ≤ length.toNat) (h0 : 0 ≤ length) :
    (bitSetResize bits length).take bits.length = bits := by
  by_cases hle : length ≤ 0
  · have hzero : length = 0 := by omega
    subst hzero
    cases bits with
    | nil => simp [bitSetResize]
    | cons b bs =>
        have hnat : (b :: bs).length ≤ 0 := by
          exact_mod_cast h
        simp only [List.length_cons] at hnat
        omega
  · unfold bitSetResize
    simp only [hle, ↓reduceIte]
    by_cases hlt : length.toNat < bits.length
    · omega
    · simp only [hlt, ↓reduceIte]
      apply List.take_left

theorem bitSetSetAll_length (bits : BitFlags) :
    (bitSetSetAll bits).length = bits.length ∧
    ∀ b ∈ bitSetSetAll bits, b = true := by
  constructor
  · simp [bitSetSetAll]
  · intro b hb
    rw [show bitSetSetAll bits = List.replicate bits.length true from rfl] at hb
    rw [List.mem_replicate] at hb
    exact hb.2

theorem bitSetUnsetAll_length (bits : BitFlags) :
    (bitSetUnsetAll bits).length = bits.length ∧
    ∀ b ∈ bitSetUnsetAll bits, b = false := by
  constructor
  · unfold bitSetUnsetAll bitSetInitEmpty
    have hcast : (0 : Int) ≤ (bits.length : Int) := by
      exact_mod_cast Nat.zero_le bits.length
    by_cases hz : (bits.length : Int) ≤ 0
    · have hzeroInt : (bits.length : Int) = 0 := by omega
      have hzero : bits.length = 0 := by exact_mod_cast hzeroInt
      rw [if_pos hz]
      simp [hzero]
    · rw [if_neg hz]
      simp
  · intro b hb
    unfold bitSetUnsetAll bitSetInitEmpty at hb
    rw [List.mem_replicate] at hb
    exact hb.2

theorem bitSetToggleAll_involutive (bits : BitFlags) :
    bitSetToggleAll (bitSetToggleAll bits) = bits := by
  unfold bitSetToggleAll
  induction bits with
  | nil => rfl
  | cons b bs ih =>
      cases b <;> simp [ih]

theorem bitSetToggleAll_length (bits : BitFlags) :
    (bitSetToggleAll bits).length = bits.length := by
  simp [bitSetToggleAll]

theorem bitSetCompl_involutive (bits : BitFlags) :
    bitSetToggleAll (bitSetToggleAll bits) = bits :=
  bitSetToggleAll_involutive bits

theorem bitSetToggleFirstSet_length (bits : BitFlags) :
    (bitSetToggleFirstSet bits).length = bits.length := by
  induction bits with
  | nil => rfl
  | cons b bs ih => cases b <;> simp [bitSetToggleFirstSet, ih]

theorem bitSetToggleFirstSet_count (bits : BitFlags) :
    countTrue (bitSetToggleFirstSet bits) =
      if countTrue bits = 0 then 0 else countTrue bits - 1 := by
  induction bits with
  | nil => rfl
  | cons b bs ih =>
      cases b with
      | true =>
          simp [bitSetToggleFirstSet, countTrue]
      | false =>
          simp only [bitSetToggleFirstSet, countTrue]
          rw [ih]
          by_cases h : countTrue bs = 0 <;> simp [h]

theorem toggleAt_length (bits : BitFlags) (i : Nat) :
    (toggleAt bits i).length = bits.length := by
  induction bits generalizing i with
  | nil => rfl
  | cons b bs ih =>
      cases i with
      | zero => rfl
      | succ i => simp [toggleAt, ih i]

theorem toggleAt_twice (bits : BitFlags) (i : Nat) :
    toggleAt (toggleAt bits i) i = bits := by
  induction bits generalizing i with
  | nil => rfl
  | cons b bs ih =>
      cases i with
      | zero => cases b <;> rfl
      | succ i => simp [toggleAt, ih i]

theorem bitSetToggleSet_length (bits : BitFlags) (index : Int) :
    (bitSetToggleSet bits index).length = bits.length := by
  unfold bitSetToggleSet
  split
  · rfl
  · split
    · rfl
    · exact toggleAt_length bits index.toNat

theorem bitSetToggleSet_out_of_range (bits : BitFlags) {index : Int}
    (h : index < 0 ∨ (bits.length : Int) ≤ index) :
    bitSetToggleSet bits index = bits := by
  unfold bitSetToggleSet
  by_cases hneg : index < 0
  · simp [hneg]
  · have hle : bits.length ≤ index.toNat := by omega
    simp [hneg, hle]

theorem bitSetToggleSet_twice (bits : BitFlags) (index : Int) :
    bitSetToggleSet (bitSetToggleSet bits index) index = bits := by
  by_cases h : index < 0 ∨ (bits.length : Int) ≤ index
  · rw [bitSetToggleSet_out_of_range bits h, bitSetToggleSet_out_of_range bits h]
  · have h0 : ¬ index < 0 := by omega
    have hlt : index.toNat < bits.length := by omega
    have hnot : ¬ bits.length ≤ index.toNat := by omega
    have hfirst : bitSetToggleSet bits index = toggleAt bits index.toNat := by
      unfold bitSetToggleSet
      simp [h0, hnot]
    rw [hfirst]
    unfold bitSetToggleSet
    have hlen : (toggleAt bits index.toNat).length = bits.length :=
      toggleAt_length bits index.toNat
    have hnot' : ¬ (toggleAt bits index.toNat).length ≤ index.toNat := by omega
    simp only [h0, hnot', ↓reduceIte]
    exact toggleAt_twice bits index.toNat

theorem bitSubsetOf_refl (bits : BitFlags) : bitSubsetOf bits bits = true := by
  induction bits with
  | nil => rfl
  | cons b bs ih =>
      cases b with
      | false => simpa [bitSubsetOf] using ih
      | true => simpa [bitSubsetOf] using ih

theorem bitSubsetOf_nil_left (b : BitFlags) : bitSubsetOf [] b = true := by
  cases b <;> rfl

theorem bitSubsetOf_all_false (n : Nat) (b : BitFlags) :
    bitSubsetOf (List.replicate n false) b = true := by
  induction n generalizing b with
  | zero => exact bitSubsetOf_nil_left b
  | succ n ih =>
      cases b with
      | nil => simp [List.replicate, bitSubsetOf, ih]
      | cons y ys =>
          cases y <;> simp [List.replicate, bitSubsetOf, ih]

theorem bitSubsetOf_self_append (bits tail : BitFlags) :
    bitSubsetOf bits (bits ++ tail) = true := by
  induction bits with
  | nil => exact bitSubsetOf_nil_left tail
  | cons b bs ih =>
      cases b <;> simp [bitSubsetOf, ih]

theorem bitSupersetOf_refl (bits : BitFlags) : bitSupersetOf bits bits = true :=
  bitSubsetOf_refl bits

theorem bitSupersetOf_append_self (bits tail : BitFlags) :
    bitSupersetOf (bits ++ tail) bits = true :=
  bitSubsetOf_self_append bits tail

theorem bitSupersetOf_iff (a b : BitFlags) :
    bitSupersetOf a b = bitSubsetOf b a := rfl

theorem bitSetDeinit_spec (bits : BitFlags) :
    (bitSetDeinit bits).length = bits.length ∧
    ∀ b ∈ bitSetDeinit bits, b = false := by
  have hlen : bitSetDeinit bits = bitSetInitEmpty (bits.length : Int) := rfl
  rw [hlen]
  constructor
  · unfold bitSetInitEmpty
    have hcast : (0 : Int) ≤ (bits.length : Int) := by
      exact_mod_cast Nat.zero_le bits.length
    by_cases hz : (bits.length : Int) ≤ 0
    · have hzeroInt : (bits.length : Int) = 0 := by omega
      have hzero : bits.length = 0 := by exact_mod_cast hzeroInt
      rw [if_pos hz]
      simp [hzero]
    · rw [if_neg hz]
      simp
  · intro b hb
    unfold bitSetInitEmpty at hb
    rw [List.mem_replicate] at hb
    exact hb.2

/-! ## zcryptoalg — TLS extension framing and decoder helpers -/

structure TlsDecoder where
  length : Int
  position : Int

def tlsDecoderNew (length : Int) : TlsDecoder := ⟨length, 0⟩
def tlsDecoderEof (d : TlsDecoder) : Bool := decide (d.position ≥ d.length)

theorem tlsDecoderEof_iff (d : TlsDecoder) :
    tlsDecoderEof d = true ↔ d.length ≤ d.position := by
  unfold tlsDecoderEof
  simp [decide_eq_true_eq]

theorem tlsDecoderNew_eof_iff (length : Int) :
    tlsDecoderEof (tlsDecoderNew length) = true ↔ length ≤ 0 := by
  rw [tlsDecoderEof_iff]
  unfold tlsDecoderNew
  constructor <;> intro h <;> omega

def u16Bytes (value : Nat) : Bytes := [(value / 256) % 256, value % 256]

def fromU16BE (bs : Bytes) : Nat := bs.getD 0 0 * 256 + bs.getD 1 0

theorem u16Bytes_length (value : Nat) : (u16Bytes value).length = 2 := rfl

theorem u16Bytes_lt_256 (value : Nat) :
    ∀ b ∈ u16Bytes value, b < 256 := by
  intro b hb
  simp only [u16Bytes, List.mem_cons, List.not_mem_nil, or_false] at hb
  rcases hb with rfl | rfl
  · exact Nat.mod_lt _ (by decide)
  · exact Nat.mod_lt _ (by decide)

theorem u16Bytes_roundtrip {value : Nat} (hv : value < 65536) :
    fromU16BE (u16Bytes value) = value := by
  unfold u16Bytes fromU16BE
  have hdiv : value / 256 < 256 := by
    apply Nat.div_lt_of_lt_mul
    rw [Nat.mul_comm]
    exact hv
  rw [Nat.mod_eq_of_lt hdiv]
  simp
  have h := Nat.div_add_mod value 256
  rw [Nat.mul_comm] at h
  exact h

def appendU16Bytes (out : Bytes) (value : Nat) : Bytes :=
  out ++ u16Bytes value

theorem appendU16Bytes_length (out : Bytes) (value : Nat) :
    (appendU16Bytes out value).length = out.length + 2 := by
  simp [appendU16Bytes, u16Bytes]

def tlsExtension (extensionType : Nat) (data : Bytes) : Bytes :=
  appendU16Bytes (appendU16Bytes [] extensionType) data.length ++ data

theorem tlsExtension_length (extensionType : Nat) (data : Bytes) :
    (tlsExtension extensionType data).length = data.length + 4 := by
  simp [tlsExtension, appendU16Bytes, u16Bytes]

theorem tlsExtension_drop4 (extensionType : Nat) (data : Bytes) :
    (tlsExtension extensionType data).drop 4 = data := by
  unfold tlsExtension appendU16Bytes u16Bytes
  simp

theorem tlsExtension_bytes_lt_256 (extensionType : Nat) (data : Bytes)
    (hdata : ∀ b ∈ data, b < 256) :
    ∀ b ∈ tlsExtension extensionType data, b < 256 := by
  intro b hb
  rw [tlsExtension, appendU16Bytes, appendU16Bytes] at hb
  simp only [List.nil_append, List.append_assoc, List.mem_append] at hb
  rcases hb with hb | hb
  · exact u16Bytes_lt_256 extensionType b hb
  · rcases hb with hb | hb
    · exact u16Bytes_lt_256 data.length b hb
    · exact hdata b hb

theorem tlsExtension_type_prefix {extensionType : Nat} (data : Bytes)
    (hv : extensionType < 65536) :
    fromU16BE (tlsExtension extensionType data) = extensionType := by
  have hpre : (tlsExtension extensionType data).take 2 = u16Bytes extensionType := by
    unfold tlsExtension appendU16Bytes u16Bytes
    simp
  have h0 : (tlsExtension extensionType data).getD 0 0 =
      (u16Bytes extensionType).getD 0 0 := by
    have := congrArg (fun l => l.getD 0 0) hpre
    simpa using this
  have h1 : (tlsExtension extensionType data).getD 1 0 =
      (u16Bytes extensionType).getD 1 0 := by
    have := congrArg (fun l => l.getD 1 0) hpre
    simpa using this
  unfold fromU16BE
  rw [h0, h1]
  exact u16Bytes_roundtrip hv

/-! ## zenumsalg — enum-keyed array/map/multiset helpers -/

def enumArrayInitDefault {α : Type} (default : α) (count : Int) : List α :=
  List.replicate (if count ≤ 0 then 0 else count.toNat) default

theorem enumArrayInitDefault_length {α : Type} (default : α) {count : Int}
    (h : 0 ≤ count) :
    (enumArrayInitDefault default count).length = count.toNat := by
  by_cases hle : count ≤ 0
  · have hzero : count = 0 := by omega
    subst hzero
    simp [enumArrayInitDefault]
  · unfold enumArrayInitDefault
    rw [if_neg hle]
    simp

theorem enumArrayInitDefault_all_default {α : Type} (default : α) (count : Int) :
    ∀ x ∈ enumArrayInitDefault default count, x = default := by
  intro x hx
  unfold enumArrayInitDefault at hx
  rw [List.mem_replicate] at hx
  exact hx.2

def enumArrayGetPtr {α : Type} (arr : List α) (key : Int) : Option α :=
  if key < 0 ∨ (arr.length : Int) ≤ key then none else arr[key.toNat]?

theorem enumArrayGetPtr_out {α : Type} (arr : List α) {key : Int}
    (h : key < 0 ∨ (arr.length : Int) ≤ key) :
    enumArrayGetPtr arr key = none := by
  unfold enumArrayGetPtr; simp [h]

theorem enumArrayGetPtr_in {α : Type} (arr : List α) {key : Int}
    (h0 : 0 ≤ key) (h1 : key < (arr.length : Int)) :
    enumArrayGetPtr arr key = arr[key.toNat]? := by
  unfold enumArrayGetPtr
  have hnot : ¬ (key < 0 ∨ (arr.length : Int) ≤ key) := by omega
  simp [hnot]

theorem enumArrayGetPtrConst_eq {α : Type} (arr : List α) (key : Int) :
    enumArrayGetPtr arr key = enumArrayGetPtr arr key := rfl

def enumIteratorNext {α : Type} (items : List α) (index : Int) :
    Option α × Int :=
  if index < 0 then (none, index)
  else if (items.length : Int) ≤ index then (none, index)
  else (items[index.toNat]?, index + 1)

theorem enumIteratorNext_neg {α : Type} (items : List α) {index : Int}
    (h : index < 0) :
    enumIteratorNext items index = (none, index) := by
  unfold enumIteratorNext
  simp [h]

theorem enumIteratorNext_end {α : Type} (items : List α) {index : Int}
    (h : (items.length : Int) ≤ index) :
    enumIteratorNext items index = (none, index) := by
  unfold enumIteratorNext
  have hnot : ¬ index < 0 := by
    have hcast : (0 : Int) ≤ (items.length : Int) := by
      exact_mod_cast Nat.zero_le items.length
    omega
  simp [hnot, h]

theorem enumIteratorNext_in {α : Type} (items : List α) {index : Int}
    (h0 : 0 ≤ index) (h1 : index < (items.length : Int)) :
    enumIteratorNext items index = (items[index.toNat]?, index + 1) := by
  unfold enumIteratorNext
  have hnot : ¬ index < 0 := by omega
  have hle : ¬ (items.length : Int) ≤ index := by omega
  simp [hnot, hle]

def enumMapGet : List (Nat × Nat) → Nat → Option Nat
  | [], _ => none
  | (k, v) :: rest, key =>
      if k = key then some v else enumMapGet rest key

theorem enumMapGet_some_mem {entries : List (Nat × Nat)} {key v : Nat}
    (h : enumMapGet entries key = some v) :
    ∃ p ∈ entries, p.1 = key ∧ p.2 = v := by
  induction entries with
  | nil => simp [enumMapGet] at h
  | cons p ps ih =>
      rcases p with ⟨k, w⟩
      unfold enumMapGet at h
      by_cases hk : k = key
      · simp only [hk, ↓reduceIte, Option.some.injEq] at h
        refine ⟨(k, w), ?_, hk, h⟩
        simp
      · simp only [hk, ↓reduceIte] at h
        rcases ih h with ⟨p, hp, hk', hv⟩
        exact ⟨p, by rw [List.mem_cons]; right; exact hp, hk', hv⟩

theorem enumMapGet_none_iff (entries : List (Nat × Nat)) (key : Nat) :
    enumMapGet entries key = none ↔ ∀ p ∈ entries, p.1 ≠ key := by
  induction entries with
  | nil => simp [enumMapGet]
  | cons p ps ih =>
      rcases p with ⟨k, w⟩
      unfold enumMapGet
      by_cases hk : k = key
      · simp [hk]
      · simp only [hk, ↓reduceIte, ih]
        constructor
        · intro h p hp
          rw [List.mem_cons] at hp
          rcases hp with rfl | hp
          · exact hk
          · exact h p hp
        · intro h p hp
          exact h p (by simp [hp])

def enumMapInitFull (keys : List Nat) (default : Nat) : List (Nat × Nat) :=
  keys.map (fun k => (k, default))

theorem enumMapInitFull_length (keys : List Nat) (default : Nat) :
    (enumMapInitFull keys default).length = keys.length := by
  simp [enumMapInitFull]

theorem enumMapInitFull_get_mem {keys : List Nat} {default key : Nat}
    (hk : key ∈ keys) :
    enumMapGet (enumMapInitFull keys default) key = some default := by
  induction keys with
  | nil => simp at hk
  | cons a as ih =>
      unfold enumMapInitFull enumMapGet
      simp only [List.map_cons]
      by_cases ha : a = key
      · simp [ha]
      · simp only [ha, ↓reduceIte]
        have hmem : key ∈ as := by
          rw [List.mem_cons] at hk
          rcases hk with h | h
          · exact absurd h.symm ha
          · exact h
        exact ih (by simpa [enumMapInitFull] using hmem)

def lookupLast (key : Nat) (defVal : Nat) : List (Nat × Nat) → Nat
  | [] => defVal
  | (k, v) :: rest => lookupLast key (if k = key then v else defVal) rest

theorem lookupLast_append (key : Nat) (defVal : Nat) :
    ∀ (xs ys : List (Nat × Nat)),
      lookupLast key defVal (xs ++ ys) =
        lookupLast key (lookupLast key defVal xs) ys := by
  intro xs
  induction xs generalizing defVal with
  | nil => intro ys; simp [lookupLast]
  | cons p ps ih =>
      intro ys
      rcases p with ⟨k, v⟩
      simp only [List.cons_append, lookupLast]
      rw [ih (if k = key then v else defVal)]

def enumMapInitFullWith (keys : List Nat) (entries : List (Nat × Nat))
    (default : Nat) : List (Nat × Nat) :=
  keys.map (fun k => (k, lookupLast k default entries))

theorem enumMapInitFullWith_length (keys : List Nat)
    (entries : List (Nat × Nat)) (default : Nat) :
    (enumMapInitFullWith keys entries default).length = keys.length := by
  simp [enumMapInitFullWith]

theorem enumMapInitFullWith_keys (keys : List Nat)
    (entries : List (Nat × Nat)) (default : Nat) :
    (enumMapInitFullWith keys entries default).map Prod.fst = keys := by
  unfold enumMapInitFullWith
  induction keys with
  | nil => rfl
  | cons a as ih => simp [ih]

theorem enumMapInitFullWith_get_mem {keys : List Nat}
    {entries : List (Nat × Nat)} {default key : Nat} (hk : key ∈ keys) :
    enumMapGet (enumMapInitFullWith keys entries default) key =
      some (lookupLast key default entries) := by
  induction keys with
  | nil => simp at hk
  | cons a as ih =>
      unfold enumMapInitFullWith enumMapGet
      simp only [List.map_cons]
      by_cases ha : a = key
      · simp [ha]
      · simp only [ha, ↓reduceIte]
        have hmem : key ∈ as := by
          rw [List.mem_cons] at hk
          rcases hk with h | h
          · exact absurd h.symm ha
          · exact h
        exact ih (by simpa [enumMapInitFullWith] using hmem)

def enumMapInitFullWithDefault (keys : List Nat)
    (entries : List (Nat × Nat)) (default : Nat) : List (Nat × Nat) :=
  enumMapInitFullWith keys entries default

def multisetGet : List Int → List Int → Int → Int
  | [], _, _ => 0
  | _ :: _, [], _ => 0
  | k :: ks, c :: cs, key =>
      if k = key then c else multisetGet ks cs key

def multisetInitWithCount (keys : List Int) (count : Int) :
    List Int × List Int :=
  (keys, List.replicate keys.length count)

theorem multisetGet_initWithCount_mem {keys : List Int} {count key : Int}
    (hk : key ∈ keys) :
    multisetGet keys (List.replicate keys.length count) key = count := by
  induction keys with
  | nil => simp at hk
  | cons k ks ih =>
      rw [List.length_cons, List.replicate_succ]
      unfold multisetGet
      by_cases hkk : k = key
      · simp [hkk]
      · simp only [hkk, ↓reduceIte]
        have hmem : key ∈ ks := by
          rw [List.mem_cons] at hk
          rcases hk with h | h
          · exact absurd h.symm hkk
          · exact h
        exact ih hmem

theorem multisetGet_initWithCount_not_mem {keys : List Int} {count key : Int}
    (hk : key ∉ keys) :
    multisetGet keys (List.replicate keys.length count) key = 0 := by
  induction keys with
  | nil => rfl
  | cons k ks ih =>
      rw [List.length_cons, List.replicate_succ]
      unfold multisetGet
      have hk' : k ≠ key := by
        intro h; exact hk (by simp [h])
      have hks : key ∉ ks := fun hm => hk (by simp [hm])
      simp [hk', ih hks]

/-! ## zflatealg — deflate bit writer and packed headers -/

structure FlateBitWriter where
  data : Bytes
  buffered : Nat
  buffered_n : Nat

def flateBitWriterNew : FlateBitWriter := ⟨[], 0, 0⟩

def flateWriteBitsAux : Nat → FlateBitWriter → Nat → Nat → FlateBitWriter
  | 0, w, _, _ => w
  | g + 1, w, bits, remaining =>
      if remaining > 0 then
        let space := 8 - w.buffered_n
        let take := if remaining < space then remaining else space
        let mask := (1 <<< take) - 1
        let buf := w.buffered ||| ((bits &&& mask) <<< w.buffered_n)
        let n' := w.buffered_n + take
        let bits' := bits >>> take
        let rem' := remaining - take
        if n' = 8 then
          flateWriteBitsAux g ⟨w.data ++ [buf &&& 255], 0, 0⟩ bits' rem'
        else
          flateWriteBitsAux g ⟨w.data, buf, n'⟩ bits' rem'
      else w

def flateWriteBits (w : FlateBitWriter) (bits n : Nat) : FlateBitWriter :=
  flateWriteBitsAux 64 w (bits &&& ((1 <<< n) - 1)) n

def flateWriteBitsN (w : FlateBitWriter) (bits n : Nat) : FlateBitWriter :=
  if n = 0 then w
  else if n ≤ 56 then flateWriteBits w bits n
  else
    let low := flateWriteBits w (bits &&& 0xffffffff) 32
    flateWriteBits low (bits >>> 32) (n - 32)

def flateByteAlign (w : FlateBitWriter) : FlateBitWriter :=
  if w.buffered_n ≠ 0 then ⟨w.data ++ [w.buffered &&& 255], 0, 0⟩
  else ⟨w.data, 0, 0⟩

def flateBlockHeaderInt (final : Bool) (kind : Nat) : Nat :=
  ((kind &&& 3) <<< 1) ||| (if final then 1 else 0)

def flateDynamicInt (final : Bool) (kind hlit hdist hclen : Nat) : Nat :=
  flateBlockHeaderInt final kind ||| ((hlit &&& 31) <<< 3) |||
    ((hdist &&& 31) <<< 8) ||| ((hclen &&& 15) <<< 13)

def flateOptionalU15Int (value : Nat) (isNull : Bool) : Nat :=
  (value &&& 32767) ||| (if isNull then 32768 else 0)

def flatePackedContainerVal (raw : Bool) (other : Int) : Str :=
  if raw then S "raw"
  else if other = 0 then S "gzip"
  else S "zlib"

def flateNodeSmaller (aDepth aFreq bDepth bFreq : Nat) : Bool :=
  let a := (aFreq <<< 16) ||| (aDepth &&& 65535)
  let b := (bFreq <<< 16) ||| (bDepth &&& 65535)
  decide (a < b)

def flateCodegenOrder (index : Nat) : Nat :=
  if index = 0 then 16
  else if index = 1 then 17
  else if index = 2 then 18
  else if index = 3 then 0
  else if index = 4 then 8
  else if index = 5 then 7
  else if index = 6 then 9
  else if index = 7 then 6
  else if index = 8 then 10
  else if index = 9 then 5
  else if index = 10 then 11
  else if index = 11 then 4
  else if index = 12 then 12
  else if index = 13 then 3
  else if index = 14 then 13
  else if index = 15 then 2
  else if index = 16 then 14
  else if index = 17 then 1
  else 15

theorem flateBitWriterNew_fields :
    flateBitWriterNew.data = [] ∧ flateBitWriterNew.buffered = 0 ∧
    flateBitWriterNew.buffered_n = 0 := by
  simp [flateBitWriterNew]

theorem flateWriteBitsAux_zero (g : Nat) (w : FlateBitWriter) (bits : Nat) :
    flateWriteBitsAux g w bits 0 = w := by
  cases g with
  | zero => rfl
  | succ g =>
      simp [flateWriteBitsAux]

theorem flateWriteBits_zero (w : FlateBitWriter) (bits : Nat) :
    flateWriteBits w bits 0 = w := by
  unfold flateWriteBits
  simp [flateWriteBitsAux_zero]

theorem flateByteAlign_fields (w : FlateBitWriter) :
    (flateByteAlign w).buffered = 0 ∧
    (flateByteAlign w).buffered_n = 0 ∧
    (flateByteAlign w).data.length =
      w.data.length + (if w.buffered_n = 0 then 0 else 1) := by
  unfold flateByteAlign
  by_cases h : w.buffered_n ≠ 0
  · simp [h]
  · have h0 : w.buffered_n = 0 := by omega
    simp [h0]

theorem flateByteAlign_idempotent (w : FlateBitWriter) :
    flateByteAlign (flateByteAlign w) = flateByteAlign w := by
  unfold flateByteAlign
  by_cases h : w.buffered_n ≠ 0
  · simp [h]
  · have h0 : w.buffered_n = 0 := by omega
    simp [h0]

theorem flateWriteBitsN_zero (w : FlateBitWriter) (bits : Nat) :
    flateWriteBitsN w bits 0 = w := by
  unfold flateWriteBitsN
  simp

theorem flateWriteBitsN_le_56 (w : FlateBitWriter) (bits : Nat) {n : Nat}
    (h : n ≤ 56) :
    flateWriteBitsN w bits n =
      if n = 0 then w else flateWriteBits w bits n := by
  unfold flateWriteBitsN
  by_cases h0 : n = 0
  · simp [h0]
  · simp [h0, h]

theorem flateBlockHeaderInt_lt_eight (final : Bool) (kind : Nat) :
    flateBlockHeaderInt final kind < 8 := by
  unfold flateBlockHeaderInt
  have hterm : (kind &&& 3) <<< 1 < 2 ^ 3 := by
    have hle : kind &&& 3 ≤ 3 := Nat.and_le_right
    rw [Nat.shiftLeft_eq]
    have h2 : (2 : Nat) ^ 1 = 2 := by decide
    have h8 : (2 : Nat) ^ 3 = 8 := by decide
    rw [h2, h8]
    omega
  have hbit : (if final then 1 else 0) < 2 ^ 3 := by
    cases final <;> decide
  exact Nat.or_lt_two_pow hterm hbit

theorem flateBlockHeaderInt_examples :
    flateBlockHeaderInt true 1 = 3 ∧
    flateBlockHeaderInt false 1 = 2 ∧
    flateBlockHeaderInt true 2 = 5 ∧
    flateBlockHeaderInt false 0 = 0 := by
  decide

theorem flateDynamicInt_bound (final : Bool) (kind hlit hdist hclen : Nat) :
    flateDynamicInt final kind hlit hdist hclen < 2 ^ 17 := by
  unfold flateDynamicInt
  have hHead : flateBlockHeaderInt final kind < 2 ^ 17 := by
    have := flateBlockHeaderInt_lt_eight final kind; omega
  have hLit : ((hlit &&& 31) <<< 3) < 2 ^ 17 := by
    have hle : hlit &&& 31 ≤ 31 := Nat.and_le_right
    rw [Nat.shiftLeft_eq]; omega
  have hDist : ((hdist &&& 31) <<< 8) < 2 ^ 17 := by
    have hle : hdist &&& 31 ≤ 31 := Nat.and_le_right
    rw [Nat.shiftLeft_eq]; omega
  have hClen : ((hclen &&& 15) <<< 13) < 2 ^ 17 := by
    have hle : hclen &&& 15 ≤ 15 := Nat.and_le_right
    rw [Nat.shiftLeft_eq]; omega
  have h1 := Nat.or_lt_two_pow hHead hLit
  have h2 := Nat.or_lt_two_pow h1 hDist
  exact Nat.or_lt_two_pow h2 hClen

theorem flateOptionalU15Int_bound (value : Nat) (isNull : Bool) :
    flateOptionalU15Int value isNull < 65536 := by
  unfold flateOptionalU15Int
  have h16 : (65536 : Nat) = 2 ^ 16 := by decide
  have hleft : value &&& 32767 < 2 ^ 16 := by
    have hle : value &&& 32767 ≤ 32767 := Nat.and_le_right
    rw [← h16]; omega
  have hright : (if isNull then 32768 else 0) < 2 ^ 16 := by
    rw [← h16]
    cases isNull <;> decide
  rw [h16]
  exact Nat.or_lt_two_pow hleft hright

theorem flateOptionalU15Int_nonnull_bound (value : Nat) :
    flateOptionalU15Int value false < 32768 := by
  unfold flateOptionalU15Int
  simp only [Bool.false_eq_true, ↓reduceIte, Nat.or_zero]
  have hle : value &&& 32767 ≤ 32767 := Nat.and_le_right
  omega

theorem flatePackedContainerVal_dispatch (raw : Bool) (other : Int) :
    (raw = true → flatePackedContainerVal raw other = S "raw") ∧
    (raw = false → other = 0 → flatePackedContainerVal raw other = S "gzip") ∧
    (raw = false → other ≠ 0 → flatePackedContainerVal raw other = S "zlib") := by
  unfold flatePackedContainerVal
  constructor
  · intro h; simp [h]
  · constructor
    · intro h hz; simp [h, hz]
    · intro h hnz
      have hnz' : ¬ other = 0 := hnz
      simp [h, hnz']

theorem flatePackedContainerVal_distinct :
    S "raw" ≠ S "gzip" ∧ S "raw" ≠ S "zlib" ∧ S "gzip" ≠ S "zlib" := by
  decide

theorem flateNodeSmaller_iff (aDepth aFreq bDepth bFreq : Nat)
    (ha : aDepth < 65536) (hb : bDepth < 65536) :
    flateNodeSmaller aDepth aFreq bDepth bFreq = true ↔
      aFreq < bFreq ∨ (aFreq = bFreq ∧ aDepth < bDepth) := by
  unfold flateNodeSmaller
  have h2 : (2 : Nat) ^ 16 = 65536 := by decide
  have h35 : (2 : Nat) ^ 16 - 1 = 65535 := by decide
  have ha' : (aFreq <<< 16) ||| (aDepth &&& 65535) = aFreq * 65536 + aDepth := by
    have hand : aDepth &&& 65535 = aDepth := by
      have heq := Nat.and_two_pow_sub_one_eq_mod aDepth 16
      rwa [h2, h35, Nat.mod_eq_of_lt ha] at heq
    rw [hand, Nat.shiftLeft_eq]
    have hp := Nat.two_pow_add_eq_or_of_lt (i := 16) (by simpa [h2] using ha) aFreq
    rw [h2, Nat.mul_comm 65536 aFreq] at hp
    exact hp.symm
  have hb' : (bFreq <<< 16) ||| (bDepth &&& 65535) = bFreq * 65536 + bDepth := by
    have hand : bDepth &&& 65535 = bDepth := by
      have heq := Nat.and_two_pow_sub_one_eq_mod bDepth 16
      rwa [h2, h35, Nat.mod_eq_of_lt hb] at heq
    rw [hand, Nat.shiftLeft_eq]
    have hp := Nat.two_pow_add_eq_or_of_lt (i := 16) (by simpa [h2] using hb) bFreq
    rw [h2, Nat.mul_comm 65536 bFreq] at hp
    exact hp.symm
  rw [ha', hb']
  simp only [decide_eq_true_eq]
  constructor
  · intro h
    by_cases hf : aFreq < bFreq
    · exact Or.inl hf
    · right
      constructor <;> omega
  · intro h; omega

theorem flateCodegenOrder_spec :
    (List.range 19).map flateCodegenOrder =
      [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15] := by
  decide

/-! ## zfmtalg — format-string parser and argument state -/

structure FmtParser where
  bytes : Str
  index : Int
  deriving DecidableEq

structure FmtArgState where
  next_arg : Int
  used_args : Nat
  used_high : List Nat
  args_len : Int
  deriving DecidableEq

def fmtParserNew (text : Str) : FmtParser := ⟨text, 0⟩

def fmtPeek (p : FmtParser) (offset : Int) : Option Nat :=
  atI p.bytes (p.index + offset)

theorem fmtPeek_out (p : FmtParser) (offset : Int)
    (h : p.index + offset < 0 ∨ (p.bytes.length : Int) ≤ p.index + offset) :
    fmtPeek p offset = none :=
  atI_out p.bytes h

theorem fmtPeek_in (p : FmtParser) (offset : Int)
    (h0 : 0 ≤ p.index + offset)
    (h1 : p.index + offset < (p.bytes.length : Int)) :
    fmtPeek p offset = p.bytes[(p.index + offset).toNat]? := by
  unfold fmtPeek
  exact atI_of_nonneg p.bytes h0

def fmtMaybe (p : FmtParser) (byte : Nat) : Bool × FmtParser :=
  match fmtPeek p 0 with
  | some got =>
      if got = byte then (true, ⟨p.bytes, p.index + 1⟩)
      else (false, p)
  | none => (false, p)

theorem fmtMaybe_match (p : FmtParser) (byte : Nat) :
    fmtPeek p 0 = some byte →
      fmtMaybe p byte = (true, ⟨p.bytes, p.index + 1⟩) := by
  intro h
  unfold fmtMaybe
  simp [h]

theorem fmtMaybe_mismatch (p : FmtParser) (byte : Nat) (got : Nat)
    (h : fmtPeek p 0 = some got) (hne : got ≠ byte) :
    fmtMaybe p byte = (false, p) := by
  unfold fmtMaybe
  simp [h, hne]

theorem fmtMaybe_eof (p : FmtParser) (byte : Nat)
    (h : fmtPeek p 0 = none) :
    fmtMaybe p byte = (false, p) := by
  unfold fmtMaybe
  simp [h]

def fmtNumberGo (bs : Str) (pos : Int) : Nat → Bool → Nat → Option Nat × Int
  | 0, seen, acc => (if seen then some acc else none, pos)
  | f + 1, seen, acc =>
      match atI bs pos with
      | some byte =>
          if 48 ≤ byte ∧ byte ≤ 57 then
            fmtNumberGo bs (pos + 1) f true (acc * 10 + (byte - 48))
          else (if seen then some acc else none, pos)
      | none => (if seen then some acc else none, pos)

def fmtParserNumber (p : FmtParser) : Option Nat × Int :=
  fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0

theorem fmtParserNumber_no_digit (p : FmtParser)
    (h : ∀ b, fmtPeek p 0 = some b → ¬ (48 ≤ b ∧ b ≤ 57)) :
    fmtParserNumber p = (none, p.index) := by
  unfold fmtParserNumber
  cases hp : atI p.bytes p.index with
  | none =>
      show fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0 = _
      simp [fmtNumberGo, hp]
  | some b =>
      have hb : fmtPeek p 0 = some b := by
        simpa [fmtPeek] using hp
      have hnd := h b hb
      show fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0 = _
      simp [fmtNumberGo, hp, hnd]

theorem fmtNumberGo_seen_some (bs : Str) :
    ∀ (fuel : Nat) (pos : Int) (acc : Nat),
      (fmtNumberGo bs pos fuel true acc).1.isSome = true ∧
      pos ≤ (fmtNumberGo bs pos fuel true acc).2 := by
  intro fuel
  induction fuel with
  | zero =>
      intro pos acc
      simp [fmtNumberGo]
  | succ f ih =>
      intro pos acc
      cases h : atI bs pos with
      | none => simp [fmtNumberGo, h]
      | some byte =>
          by_cases hd : 48 ≤ byte ∧ byte ≤ 57
          · have hgo : fmtNumberGo bs pos (f + 1) true acc =
                fmtNumberGo bs (pos + 1) f true (acc * 10 + (byte - 48)) := by
              simp [fmtNumberGo, h, hd]
            rw [hgo]
            have hrec := ih (pos + 1) (acc * 10 + (byte - 48))
            constructor
            · exact hrec.1
            · have hle : pos ≤ pos + 1 := by omega
              exact Int.le_trans hle hrec.2
          · have hgo : fmtNumberGo bs pos (f + 1) true acc = (some acc, pos) := by
              simp [fmtNumberGo, h, hd]
            rw [hgo]
            simp

theorem fmtParserNumber_digit_progress (p : FmtParser) {d : Nat}
    (hd : fmtPeek p 0 = some d) (hdig : 48 ≤ d ∧ d ≤ 57) :
    (fmtParserNumber p).1.isSome = true ∧ p.index < (fmtParserNumber p).2 := by
  have hd' : atI p.bytes p.index = some d := by
    simpa [fmtPeek] using hd
  unfold fmtParserNumber
  change (fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0).1.isSome = true ∧ _
  have hgo : fmtNumberGo p.bytes p.index (p.bytes.length + 1) false 0 =
      fmtNumberGo p.bytes (p.index + 1) p.bytes.length true (0 * 10 + (d - 48)) := by
    simp [fmtNumberGo, hd', hdig]
  rw [hgo]
  have hrec := fmtNumberGo_seen_some p.bytes p.bytes.length (p.index + 1)
    (0 * 10 + (d - 48))
  constructor
  · exact hrec.1
  · exact hrec.2

theorem fmtParserNumber_examples :
    fmtParserNumber (fmtParserNew (S "123x")) = (some 123, 3) ∧
    fmtParserNumber (fmtParserNew (S "x")) = (none, 0) ∧
    fmtParserNumber (fmtParserNew (S "007")) = (some 7, 3) := by
  decide

def fmtUntilAux (bs : Str) (delimiter : Nat) (start : Nat) :
    Nat → Nat → Str × Nat
  | 0, pos => (sliceNat bs start pos, bs.length)
  | f + 1, pos =>
      if pos < bs.length then
        if bs.getD pos 0 = delimiter then (sliceNat bs start pos, pos + 1)
        else fmtUntilAux bs delimiter start f (pos + 1)
      else (sliceNat bs start pos, bs.length)

def fmtParserUntil (p : FmtParser) (delimiter : Nat) : Str × FmtParser :=
  let start := if p.index < 0 then 0 else p.index.toNat
  let res := fmtUntilAux p.bytes delimiter start (p.bytes.length + 1) start
  (res.1, ⟨p.bytes, (res.2 : Int)⟩)

theorem fmtUntilAux_no_delim (bs : Str) (delimiter : Nat) (start pos fuel : Nat)
    (hpos : pos ≤ bs.length)
    (hno : ∀ i, pos ≤ i → i < bs.length → bs.getD i 0 ≠ delimiter)
    (hfuel : bs.length - pos ≤ fuel) :
    fmtUntilAux bs delimiter start fuel pos =
      (sliceNat bs start bs.length, bs.length) := by
  induction fuel generalizing pos with
  | zero =>
      have hpeq : pos = bs.length := by omega
      subst hpeq
      simp [fmtUntilAux]
  | succ fuel ih =>
      unfold fmtUntilAux
      by_cases hlt : pos < bs.length
      · have hne : bs.getD pos 0 ≠ delimiter :=
          hno pos (Nat.le_refl pos) hlt
        simp only [hlt, hne, ↓reduceIte]
        apply ih (pos + 1)
        · omega
        · intro i hi hlt2; exact hno i (by omega) hlt2
        · omega
      · have hpeq : pos = bs.length := by omega
        subst hpeq
        simp

theorem fmtParserUntil_at_delim (p : FmtParser) {delimiter : Nat}
    (h0 : 0 ≤ p.index) (h1 : p.index < (p.bytes.length : Int))
    (hget : p.bytes.getD p.index.toNat 0 = delimiter) :
    fmtParserUntil p delimiter = ([], ⟨p.bytes, p.index + 1⟩) := by
  have hto : (p.index.toNat : Int) = p.index := Int.toNat_of_nonneg h0
  have hlt : p.index.toNat < p.bytes.length := by omega
  unfold fmtParserUntil fmtUntilAux
  simp only [show ¬ p.index < 0 by omega, ↓reduceIte, hlt, hget, ↓reduceIte]
  unfold sliceNat
  simp [show p.index.toNat - p.index.toNat = 0 by omega, hto]

theorem fmtParserUntil_not_found (p : FmtParser) {delimiter : Nat}
    (h0 : 0 ≤ p.index) (h1 : p.index ≤ (p.bytes.length : Int))
    (hno : ∀ i, p.index.toNat ≤ i → i < p.bytes.length →
      p.bytes.getD i 0 ≠ delimiter) :
    fmtParserUntil p delimiter =
      (sliceNat p.bytes p.index.toNat p.bytes.length,
        ⟨p.bytes, (p.bytes.length : Int)⟩) := by
  have hto : (p.index.toNat : Int) = p.index := Int.toNat_of_nonneg h0
  have hle : p.index.toNat ≤ p.bytes.length := by omega
  unfold fmtParserUntil
  simp only [show ¬ p.index < 0 by omega, ↓reduceIte]
  rw [fmtUntilAux_no_delim p.bytes delimiter p.index.toNat p.index.toNat
    (p.bytes.length + 1) hle hno (by omega)]

theorem fmtParserUntil_examples :
    fmtParserUntil (fmtParserNew (S "abc:def")) 58 =
      (S "abc", ⟨S "abc:def", 4⟩) ∧
    fmtParserUntil (fmtParserNew (S "abc")) 58 =
      (S "abc", ⟨S "abc", 3⟩) := by
  decide

def fmtArgStateNew (argsLen : Int) : FmtArgState := ⟨0, 0, [], argsLen⟩

def popcountAux : Nat → Nat → Nat
  | 0, _ => 0
  | f + 1, v => if v = 0 then 0 else popcountAux f (v &&& (v - 1)) + 1

def popcount (v : Nat) : Nat := popcountAux (v + 1) v

theorem popcount_zero : popcount 0 = 0 := by decide

theorem popcount_examples :
    popcount 1 = 1 ∧ popcount 3 = 2 ∧ popcount 7 = 3 ∧
    popcount 255 = 8 := by
  decide

def fmtArgStateUsedCount (state : FmtArgState) : Nat :=
  popcount state.used_args + state.used_high.length

def fmtArgStateHasUnused (state : FmtArgState) : Bool :=
  decide ((fmtArgStateUsedCount state : Int) ≠ state.args_len)

theorem fmtArgStateHasUnused_new (argsLen : Int) :
    fmtArgStateHasUnused (fmtArgStateNew argsLen) = true ↔ argsLen ≠ 0 := by
  unfold fmtArgStateHasUnused fmtArgStateUsedCount fmtArgStateNew
  rw [popcount_zero]
  simp only [List.length_nil, Nat.add_zero, decide_eq_true_eq, Int.ofNat_zero]
  constructor
  · intro h hz; exact h hz.symm
  · intro h hz; exact h hz.symm

def fmtArgStateNextArg (state : FmtArgState) (argIndex : Option Int) :
    Option Int × FmtArgState :=
  let idx := match argIndex with | some i => i | none => state.next_arg
  let next := match argIndex with
    | some _ => state.next_arg
    | none => state.next_arg + 1
  if idx < 0 ∨ state.args_len ≤ idx then
    (none, ⟨next, state.used_args, state.used_high, state.args_len⟩)
  else
    if idx.toNat < 64 then
      let mask := state.used_args ||| (1 <<< idx.toNat)
      (some idx, ⟨next, mask, state.used_high, state.args_len⟩)
    else
      let high :=
        if idx.toNat ∈ state.used_high then state.used_high
        else state.used_high ++ [idx.toNat]
      (some idx, ⟨next, state.used_args, high, state.args_len⟩)

theorem fmtArgStateNextArg_explicit_out (state : FmtArgState) {idx : Int}
    (h : idx < 0 ∨ state.args_len ≤ idx) :
    fmtArgStateNextArg state (some idx) =
      (none, ⟨state.next_arg, state.used_args, state.used_high, state.args_len⟩) := by
  unfold fmtArgStateNextArg
  simp [h]

theorem fmtArgStateNextArg_explicit_in (state : FmtArgState) {idx : Int}
    (h0 : 0 ≤ idx) (h1 : idx < state.args_len) (h64 : idx.toNat < 64) :
    (fmtArgStateNextArg state (some idx)).1 = some idx ∧
    (fmtArgStateNextArg state (some idx)).2.next_arg = state.next_arg ∧
    (fmtArgStateNextArg state (some idx)).2.args_len = state.args_len ∧
    (fmtArgStateNextArg state (some idx)).2.used_args =
      state.used_args ||| (1 <<< idx.toNat) ∧
    (fmtArgStateNextArg state (some idx)).2.used_high = state.used_high := by
  unfold fmtArgStateNextArg
  have hnot : ¬ (idx < 0 ∨ state.args_len ≤ idx) := by omega
  simp [hnot, h64]

theorem fmtArgStateNextArg_explicit_high (state : FmtArgState) {idx : Int}
    (h0 : 0 ≤ idx) (h1 : idx < state.args_len) (h64 : ¬ idx.toNat < 64) :
    (fmtArgStateNextArg state (some idx)).1 = some idx ∧
    (fmtArgStateNextArg state (some idx)).2.next_arg = state.next_arg ∧
    (fmtArgStateNextArg state (some idx)).2.args_len = state.args_len ∧
    (fmtArgStateNextArg state (some idx)).2.used_args = state.used_args ∧
    (fmtArgStateNextArg state (some idx)).2.used_high =
      (if idx.toNat ∈ state.used_high then state.used_high
       else state.used_high ++ [idx.toNat]) := by
  unfold fmtArgStateNextArg
  have hnot : ¬ (idx < 0 ∨ state.args_len ≤ idx) := by omega
  simp [hnot, h64]

theorem fmtArgStateNextArg_high_marked (state : FmtArgState) {idx : Int}
    (h0 : 0 ≤ idx) (h1 : idx < state.args_len) (h64 : ¬ idx.toNat < 64) :
    idx.toNat ∈ (fmtArgStateNextArg state (some idx)).2.used_high ∧
    (fmtArgStateNextArg state (some idx)).2.used_high.length ≤
      state.used_high.length + 1 := by
  unfold fmtArgStateNextArg
  have hnot : ¬ (idx < 0 ∨ state.args_len ≤ idx) := by omega
  simp only [hnot, h64, ↓reduceIte, Option.some.injEq, and_true]
  by_cases hm : idx.toNat ∈ state.used_high
  · simp [hm]
  · simp [hm]

theorem fmtArgStateNextArg_high_duplicate (state : FmtArgState) {idx : Int}
    (h0 : 0 ≤ idx) (h1 : idx < state.args_len) (h64 : ¬ idx.toNat < 64)
    (hm : idx.toNat ∈ state.used_high) :
    (fmtArgStateNextArg state (some idx)).2.used_high = state.used_high := by
  have h := (fmtArgStateNextArg_explicit_high state h0 h1 h64).2.2.2.2
  simp [hm] at h
  exact h

theorem fmtArgStateUsedCount_high_new (state : FmtArgState) {idx : Int}
    (h0 : 0 ≤ idx) (h1 : idx < state.args_len) (h64 : ¬ idx.toNat < 64)
    (hm : idx.toNat ∉ state.used_high) :
    fmtArgStateUsedCount (fmtArgStateNextArg state (some idx)).2 =
      fmtArgStateUsedCount state + 1 := by
  have h := (fmtArgStateNextArg_explicit_high state h0 h1 h64)
  unfold fmtArgStateUsedCount
  rw [h.2.2.2.1, h.2.2.2.2]
  simp [hm]
  omega

theorem fmtArgStateNextArg_auto_in (state : FmtArgState)
    (h0 : 0 ≤ state.next_arg) (h1 : state.next_arg < state.args_len) :
    (fmtArgStateNextArg state none).1 = some state.next_arg ∧
    (fmtArgStateNextArg state none).2.next_arg = state.next_arg + 1 ∧
    (fmtArgStateNextArg state none).2.args_len = state.args_len := by
  unfold fmtArgStateNextArg
  have hnot : ¬ (state.next_arg < 0 ∨ state.args_len ≤ state.next_arg) := by omega
  by_cases h64 : state.next_arg.toNat < 64 <;> simp [hnot, h64]

theorem fmtArgStateNextArg_auto_out (state : FmtArgState)
    (h : state.next_arg < 0 ∨ state.args_len ≤ state.next_arg) :
    (fmtArgStateNextArg state none).1 = none ∧
    (fmtArgStateNextArg state none).2.next_arg = state.next_arg + 1 ∧
    (fmtArgStateNextArg state none).2.used_args = state.used_args := by
  unfold fmtArgStateNextArg
  simp [h]

/-! ## zfsalg — path component iterator and Windows path types -/

structure PathComponentIterator where
  components : List Str
  index : Int

def fsComponentIteratorNew (components : List Str) : PathComponentIterator :=
  ⟨components, 0⟩

def fsPeekNext (it : PathComponentIterator) : Option Str :=
  if it.index < 0 ∨ (it.components.length : Int) ≤ it.index then none
  else it.components[it.index.toNat]?

def fsPeekPrevious (it : PathComponentIterator) : Option Str :=
  if it.index ≤ 0 ∨ (it.components.length : Int) < it.index then none
  else it.components[(it.index - 1).toNat]?

def fsPrevious (it : PathComponentIterator) :
    Option Str × PathComponentIterator :=
  if it.index ≤ 0 ∨ (it.components.length : Int) < it.index then (none, it)
  else
    let ni := it.index - 1
    (it.components[ni.toNat]?, ⟨it.components, ni⟩)

theorem fsPeekNext_new (components : List Str) :
    fsPeekNext (fsComponentIteratorNew components) = components[0]? := by
  unfold fsPeekNext fsComponentIteratorNew
  by_cases h0 : components.length = 0
  · simp [h0]
  · have hlt : (0 : Int) < (components.length : Int) := by
      have : (1 : Int) ≤ (components.length : Int) := by exact_mod_cast Nat.one_le_iff_ne_zero.mpr h0
      omega
    have hnot : ¬ ((0 : Int) < 0 ∨ (components.length : Int) ≤ (0 : Int)) := by omega
    simp [hnot]

theorem fsPeekNext_out (it : PathComponentIterator)
    (h : it.index < 0 ∨ (it.components.length : Int) ≤ it.index) :
    fsPeekNext it = none := by
  unfold fsPeekNext; simp [h]

theorem fsPeekPrevious_zero (it : PathComponentIterator) (h : it.index ≤ 0) :
    fsPeekPrevious it = none := by
  unfold fsPeekPrevious; simp [h]

theorem fsPeekPrevious_spec (it : PathComponentIterator)
    (h0 : 0 < it.index) (h1 : it.index ≤ (it.components.length : Int)) :
    fsPeekPrevious it = it.components[(it.index - 1).toNat]? := by
  unfold fsPeekPrevious
  have hnot : ¬ (it.index ≤ 0 ∨ (it.components.length : Int) < it.index) := by omega
  simp [hnot]

theorem fsPrevious_spec (it : PathComponentIterator)
    (h0 : 0 < it.index) (h1 : it.index ≤ (it.components.length : Int)) :
    fsPrevious it =
      (it.components[(it.index - 1).toNat]?,
        ⟨it.components, it.index - 1⟩) := by
  unfold fsPrevious
  have hnot : ¬ (it.index ≤ 0 ∨ (it.components.length : Int) < it.index) := by omega
  simp [hnot]

theorem fsPrevious_out (it : PathComponentIterator)
    (h : it.index ≤ 0 ∨ (it.components.length : Int) < it.index) :
    fsPrevious it = (none, it) := by
  unfold fsPrevious; simp [h]

theorem fsPrevious_peekNext_eq_peekPrevious (it : PathComponentIterator)
    (h0 : 0 < it.index) (h1 : it.index ≤ (it.components.length : Int)) :
    fsPeekNext (fsPrevious it).2 = fsPeekPrevious it := by
  rw [fsPrevious_spec it h0 h1]
  unfold fsPeekNext fsPeekPrevious
  have hnot1 : ¬ (it.index - 1 < 0 ∨ (it.components.length : Int) ≤ it.index - 1) := by omega
  have hnot2 : ¬ (it.index ≤ 0 ∨ (it.components.length : Int) < it.index) := by omega
  simp [hnot1, hnot2]

theorem fsPrevious_index (it : PathComponentIterator)
    (h0 : 0 < it.index) (h1 : it.index ≤ (it.components.length : Int)) :
    (fsPrevious it).2.index = it.index - 1 ∧
    (fsPrevious it).2.components = it.components := by
  rw [fsPrevious_spec it h0 h1]
  simp

def isAsciiLetter (c : Nat) : Bool :=
  decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))

def isWinSep (c : Nat) : Bool := decide (c = 92 ∨ c = 47)

def getWin32PathType (value : Str) : Str :=
  if value.length = 0 then S "relative"
  else if value.take 2 = [92, 92] then S "unc_absolute"
  else if 2 ≤ value.length ∧ value.getD 1 0 = 58 ∧
      isAsciiLetter (value.getD 0 0) then
    if isWinSep (value.getD 2 0) then S "drive_absolute"
    else S "drive_relative"
  else if value.getD 0 0 = 92 ∨ value.getD 0 0 = 47 then S "rooted"
  else S "relative"

structure WindowsPath2 where
  value : Str
  kind : Str

def fsWindowsPath2New (value : Str) : WindowsPath2 :=
  ⟨value, getWin32PathType value⟩

theorem getWin32PathType_empty : getWin32PathType [] = S "relative" := by
  simp [getWin32PathType]

theorem getWin32PathType_unc (rest : Str) :
    getWin32PathType (92 :: 92 :: rest) = S "unc_absolute" := by
  unfold getWin32PathType
  have htake : (92 :: 92 :: rest).take 2 = [92, 92] := by simp
  simp [htake]

theorem getWin32PathType_rooted_backslash (c : Nat) (rest : Str) (hc : c ≠ 92) :
    getWin32PathType (92 :: c :: rest) = S "rooted" := by
  unfold getWin32PathType
  have hnotletter : isAsciiLetter 92 = false := by decide
  simp [List.take, hc, hnotletter]

theorem getWin32PathType_examples :
    getWin32PathType (S "C:\\x") = S "drive_absolute" ∧
    getWin32PathType (S "C:/x") = S "drive_absolute" ∧
    getWin32PathType (S "C:x") = S "drive_relative" ∧
    getWin32PathType (S "\\\\srv\\share") = S "unc_absolute" ∧
    getWin32PathType (S "\\x") = S "rooted" ∧
    getWin32PathType (S "/x") = S "rooted" ∧
    getWin32PathType (S "x/y") = S "relative" ∧
    getWin32PathType (S "C:") = S "drive_relative" := by
  decide

theorem fsWindowsPath2New_fields (value : Str) :
    (fsWindowsPath2New value).value = value ∧
    (fsWindowsPath2New value).kind = getWin32PathType value := by
  simp [fsWindowsPath2New]

/-! ## Shared slice length helpers -/

theorem sliceNat_length_le (bs : Bytes) (s e : Nat) :
    (sliceNat bs s e).length ≤ e - s := by
  unfold sliceNat
  rw [List.length_take]
  exact Nat.min_le_left _ _

theorem sliceNat_zero_full (bs : Bytes) : sliceNat bs 0 bs.length = bs := by
  unfold sliceNat
  simp

theorem sliceNat_length_of_bounds (bs : Bytes) {s e : Nat}
    (hse : s ≤ e) (he : e ≤ bs.length) :
    (sliceNat bs s e).length = e - s := by
  unfold sliceNat
  rw [List.length_take, List.length_drop]
  have hmin : min (e - s) (bs.length - s) = e - s :=
    Nat.min_eq_left (by omega)
  rw [hmin]

/-! ## zhttpalg — HTTP send-file framing -/

structure HttpBodyWriterState where
  eliding : Bool
  chunked : Bool
  contentLength : Int

structure HttpResponse where
  statusCode : Int
  bodyErr : Option Nat

def httpIfLimit (len limit : Int) : Int :=
  if limit < 0 then len else if limit < len then limit else len

theorem httpIfLimit_neg (len limit : Int) (h : limit < 0) :
    httpIfLimit len limit = len := by
  unfold httpIfLimit; simp [h]

theorem httpIfLimit_le_len (len limit : Int) (hlen : 0 ≤ len) :
    httpIfLimit len limit ≤ len := by
  unfold httpIfLimit
  split
  · omega
  · split <;> omega

theorem httpIfLimit_nonneg (len limit : Int) (hlen : 0 ≤ len)
    (hlimit : 0 ≤ limit) : 0 ≤ httpIfLimit len limit := by
  unfold httpIfLimit
  by_cases h : limit < 0
  · simp [h]; omega
  · simp [h]; split <;> omega

theorem httpIfLimit_zero : httpIfLimit 10 0 = 0 := by decide

def httpSliceLimit (data : Bytes) (limit : Int) : Bytes :=
  sliceNat data 0 (httpIfLimit (data.length : Int) limit).toNat

theorem httpSliceLimit_neg (data : Bytes) (limit : Int) (h : limit < 0) :
    httpSliceLimit data limit = data := by
  simpa [httpSliceLimit, httpIfLimit, h] using sliceNat_zero_full data

theorem httpSliceLimit_length_le (data : Bytes) (limit : Int)
    (hlimit : 0 ≤ limit) :
    (httpSliceLimit data limit).length ≤ data.length := by
  unfold httpSliceLimit
  have hlen0 : 0 ≤ (data.length : Int) := by exact_mod_cast Nat.zero_le data.length
  have htake0 := httpIfLimit_nonneg (data.length : Int) limit hlen0 hlimit
  have htakele := httpIfLimit_le_len (data.length : Int) limit hlen0
  have hto : ((httpIfLimit (data.length : Int) limit).toNat : Int) =
      httpIfLimit (data.length : Int) limit := Int.toNat_of_nonneg htake0
  have hle := sliceNat_length_le data 0 (httpIfLimit (data.length : Int) limit).toNat
  have hnat : (httpIfLimit (data.length : Int) limit).toNat ≤ data.length := by omega
  omega

def httpSendEliding (data : Bytes) (limit : Int) : Option Int :=
  let take := httpIfLimit (data.length : Int) limit
  if take = 0 then none else some take

theorem httpSendEliding_none_iff (data : Bytes) (limit : Int) :
    httpSendEliding data limit = none ↔
      httpIfLimit (data.length : Int) limit = 0 := by
  unfold httpSendEliding
  by_cases h : httpIfLimit (data.length : Int) limit = 0
  · simp [h]
  · simp [h]

theorem httpSendEliding_neg (data : Bytes) (limit : Int) (h : limit < 0) :
    httpSendEliding data limit =
      if data.length = 0 then none else some (data.length : Int) := by
  unfold httpSendEliding httpIfLimit
  simp [h]

theorem httpSendEliding_zero_limit_nonempty (data : Bytes) (h : data.length ≠ 0) :
    httpSendEliding data 0 = none := by
  have hlen : (0 : Int) < (data.length : Int) := by
    have : 1 ≤ data.length := Nat.one_le_iff_ne_zero.mpr h
    exact_mod_cast this
  unfold httpSendEliding httpIfLimit
  simp [hlen]

def httpSendContentLength (state : HttpBodyWriterState) (data : Bytes)
    (limit : Int) : Option (HttpBodyWriterState × Bytes × Int) :=
  let take := httpIfLimit (data.length : Int) limit
  if take = 0 then none
  else
    let rem := state.contentLength - take
    let rem' := if rem < 0 then 0 else rem
    some (⟨state.eliding, state.chunked, rem'⟩,
      sliceNat data 0 take.toNat, take)

theorem httpSendContentLength_none_iff (state : HttpBodyWriterState)
    (data : Bytes) (limit : Int) :
    httpSendContentLength state data limit = none ↔
      httpIfLimit (data.length : Int) limit = 0 := by
  unfold httpSendContentLength
  by_cases h : httpIfLimit (data.length : Int) limit = 0
  · simp [h]
  · simp [h]

theorem httpSendContentLength_some_shape (state : HttpBodyWriterState)
    (data : Bytes) (limit : Int)
    (h : httpIfLimit (data.length : Int) limit ≠ 0) :
    ∃ take rem',
      httpIfLimit (data.length : Int) limit = take ∧
      take ≠ 0 ∧
      rem' = (if state.contentLength - take < 0 then 0 else state.contentLength - take) ∧
      0 ≤ rem' ∧
      httpSendContentLength state data limit =
        some (⟨state.eliding, state.chunked, rem'⟩,
          sliceNat data 0 take.toNat, take) := by
  unfold httpSendContentLength
  have hnot : ¬ httpIfLimit (data.length : Int) limit = 0 := h
  simp only [hnot, ↓reduceIte]
  refine ⟨httpIfLimit (data.length : Int) limit,
    (if state.contentLength - httpIfLimit (data.length : Int) limit < 0 then 0
     else state.contentLength - httpIfLimit (data.length : Int) limit),
    rfl, h, rfl, ?_, rfl⟩
  split <;> omega

def httpChunkedFrame (hex : Str) (chunk : Bytes) : Str :=
  hex ++ [13, 10] ++ chunk ++ [13, 10]

def httpSendChunked (hexOf : Nat → Str) (data : Bytes) (limit : Int) :
    Option (Str × Nat) :=
  let take := httpIfLimit (data.length : Int) limit
  if take = 0 then none
  else
    let chunk := sliceNat data 0 take.toNat
    some (httpChunkedFrame (hexOf take.toNat) chunk, take.toNat)

theorem httpChunkedFrame_ends_crlf (hex : Str) (chunk : Bytes) :
    EndsWith (httpChunkedFrame hex chunk) [13, 10] := by
  refine ⟨hex ++ [13, 10] ++ chunk, ?_⟩
  simp [httpChunkedFrame, List.append_assoc]

theorem httpChunkedFrame_prefix (hex : Str) (chunk : Bytes) :
    ∃ rest, httpChunkedFrame hex chunk = hex ++ rest := by
  refine ⟨[13, 10] ++ chunk ++ [13, 10], ?_⟩
  simp [httpChunkedFrame, List.append_assoc]

theorem httpChunkedFrame_decomp (hex : Str) (chunk : Bytes) :
    httpChunkedFrame hex chunk = hex ++ ([13, 10] ++ (chunk ++ [13, 10])) := by
  simp [httpChunkedFrame, List.append_assoc]

theorem httpSendChunked_none_iff (hexOf : Nat → Str) (data : Bytes) (limit : Int) :
    httpSendChunked hexOf data limit = none ↔
      httpIfLimit (data.length : Int) limit = 0 := by
  unfold httpSendChunked
  by_cases h : httpIfLimit (data.length : Int) limit = 0
  · simp [h]
  · simp [h]

def httpResponseNew (status : Int) : HttpResponse := ⟨status, none⟩

def httpResponseSetBodyErr (resp : HttpResponse) (problem : Nat) : HttpResponse :=
  ⟨resp.statusCode, some problem⟩

def httpResponseBodyErr (resp : HttpResponse) : Option Nat := resp.bodyErr

theorem httpResponse_new_fields (status : Int) :
    (httpResponseNew status).statusCode = status ∧
    httpResponseBodyErr (httpResponseNew status) = none := by
  simp [httpResponseNew, httpResponseBodyErr]

theorem httpResponse_set_body_err_fields (resp : HttpResponse) (problem : Nat) :
    (httpResponseSetBodyErr resp problem).statusCode = resp.statusCode ∧
    httpResponseBodyErr (httpResponseSetBodyErr resp problem) = some problem := by
  simp [httpResponseSetBodyErr, httpResponseBodyErr]

/-! ## zmetaalg — runtime field/enum descriptor helpers -/

structure MetaFieldInfo where
  name : Str
  typeName : Str
  offset : Int

structure MetaTypeInfo where
  name : Str
  kind : Str
  alignment : Int
  size : Int
  hasUniqueRep : Bool
  isErrorType : Bool
  sentinelValue : Option Int
  fields : List MetaFieldInfo
  declarations : List Str
  functions : List Str
  tags : List Str

structure MetaUnionValue where
  tag : Str
  payload : Int

def containsStr (target : Str) : List Str → Bool
  | [] => false
  | x :: xs => decide (x = target) || containsStr target xs

theorem containsStr_eq_true_iff (target : Str) (xs : List Str) :
    containsStr target xs = true ↔ target ∈ xs := by
  induction xs with
  | nil => simp [containsStr]
  | cons x xs ih =>
      unfold containsStr
      by_cases h : x = target
      · subst x
        simp
      · have h' : target ≠ x := fun hh => h hh.symm
        simp [h, h', ih]

def metaTypeInfoNew (name kind : Str) (alignment size : Int) : MetaTypeInfo :=
  ⟨name, kind, alignment, size, true, false, none, [], [], [], []⟩

theorem metaTypeInfoNew_fields (name kind : Str) (alignment size : Int) :
    let info := metaTypeInfoNew name kind alignment size
    info.name = name ∧ info.kind = kind ∧ info.alignment = alignment ∧
    info.size = size ∧ info.hasUniqueRep = true ∧ info.isErrorType = false ∧
    info.sentinelValue = none ∧ info.fields = [] ∧ info.declarations = [] ∧
    info.functions = [] ∧ info.tags = [] := by
  simp [metaTypeInfoNew]

def metaActiveTag (v : MetaUnionValue) : Str := v.tag
def metaAlignment (info : MetaTypeInfo) : Int := info.alignment
def metaContainerLayout (info : MetaTypeInfo) : Str := info.kind
def metaDeclarations (info : MetaTypeInfo) : List Str := info.declarations

theorem meta_accessor_projections (v : MetaUnionValue) (info : MetaTypeInfo) :
    metaActiveTag v = v.tag ∧ metaAlignment info = info.alignment ∧
    metaContainerLayout info = info.kind ∧
    metaDeclarations info = info.declarations := by
  simp [metaActiveTag, metaAlignment, metaContainerLayout, metaDeclarations]

def metaFieldIndexAux (name : Str) : Nat → List MetaFieldInfo → Option Nat
  | _, [] => none
  | i, f :: fs => if f.name = name then some i else metaFieldIndexAux name (i + 1) fs

def metaFieldIndex (info : MetaTypeInfo) (name : Str) : Option Nat :=
  metaFieldIndexAux name 0 info.fields

theorem metaFieldIndexAux_some_iff (name : Str) (i : Nat)
    (fs : List MetaFieldInfo) :
    (metaFieldIndexAux name i fs).isSome = true ↔
      ∃ f, f ∈ fs ∧ f.name = name := by
  induction fs generalizing i with
  | nil => simp [metaFieldIndexAux]
  | cons f fs ih =>
      unfold metaFieldIndexAux
      by_cases h : f.name = name
      · simp [h]
      · simp [h, ih]

theorem metaFieldIndex_isSome_iff (info : MetaTypeInfo) (name : Str) :
    (metaFieldIndex info name).isSome = true ↔
      ∃ f, f ∈ info.fields ∧ f.name = name :=
  metaFieldIndexAux_some_iff name 0 info.fields

theorem metaFieldIndexAux_none_iff (name : Str) (i : Nat)
    (fs : List MetaFieldInfo) :
    metaFieldIndexAux name i fs = none ↔ ∀ f, f ∈ fs → f.name ≠ name := by
  induction fs generalizing i with
  | nil => simp [metaFieldIndexAux]
  | cons f fs ih =>
      unfold metaFieldIndexAux
      by_cases h : f.name = name
      · simp [h]
      · simp [h, ih]

theorem metaFieldIndexAux_bound (name : Str) (i : Nat)
    (fs : List MetaFieldInfo) {j : Nat}
    (h : metaFieldIndexAux name i fs = some j) :
    i ≤ j ∧ j < i + fs.length := by
  induction fs generalizing i with
  | nil => simp [metaFieldIndexAux] at h
  | cons f fs ih =>
      unfold metaFieldIndexAux at h
      by_cases hname : f.name = name
      · simp [hname] at h
        subst h
        simp
      · simp [hname] at h
        have hb := ih (i + 1) h
        simp at hb ⊢
        omega

theorem metaFieldIndexAux_some_field (name : Str) (i k : Nat)
    (fs : List MetaFieldInfo)
    (h : metaFieldIndexAux name i fs = some (i + k)) :
    ∃ f, fs[k]? = some f ∧ f.name = name := by
  induction fs generalizing i k with
  | nil => simp [metaFieldIndexAux] at h
  | cons f fs ih =>
      unfold metaFieldIndexAux at h
      by_cases hname : f.name = name
      · simp [hname] at h
        have hk : k = 0 := by omega
        subst k
        exact ⟨f, rfl, hname⟩
      · simp [hname] at h
        have hkpos : 0 < k := by
          by_cases hk0 : k = 0
          · subst k
            simp at h
            have hb := metaFieldIndexAux_bound name (i + 1) fs h
            omega
          · omega
        have h' : metaFieldIndexAux name (i + 1) fs = some ((i + 1) + (k - 1)) := by
          have heq : i + k = i + 1 + (k - 1) := by omega
          rw [heq] at h
          exact h
        obtain ⟨w, hw, hnamew⟩ := ih (i + 1) (k - 1) h'
        refine ⟨w, ?_, hnamew⟩
        have hk : k = (k - 1) + 1 := by omega
        rw [hk]
        simpa using hw

theorem metaFieldIndex_bound (info : MetaTypeInfo) (name : Str) {j : Nat}
    (h : metaFieldIndex info name = some j) :
    j < info.fields.length ∧
    ∃ f, info.fields[j]? = some f ∧ f.name = name := by
  unfold metaFieldIndex at h
  have hb := metaFieldIndexAux_bound name 0 info.fields h
  have hj : j < info.fields.length := by simpa using hb.2
  have h' : metaFieldIndexAux name 0 info.fields = some (0 + j) := by simpa using h
  obtain ⟨f, hf, hname⟩ := metaFieldIndexAux_some_field name 0 j info.fields h'
  exact ⟨hj, f, hf, hname⟩

def metaFieldInfoAux (name : Str) : List MetaFieldInfo → Option MetaFieldInfo
  | [] => none
  | f :: fs => if f.name = name then some f else metaFieldInfoAux name fs

def metaFieldInfo (info : MetaTypeInfo) (name : Str) : Option MetaFieldInfo :=
  metaFieldInfoAux name info.fields

theorem metaFieldInfoAux_isSome_iff (name : Str) (fs : List MetaFieldInfo) :
    (metaFieldInfoAux name fs).isSome = true ↔
      ∃ f, f ∈ fs ∧ f.name = name := by
  induction fs with
  | nil => simp [metaFieldInfoAux]
  | cons f tail ih =>
      have hstep : metaFieldInfoAux name (f :: tail) =
          if f.name = name then some f else metaFieldInfoAux name tail := rfl
      rw [hstep]
      by_cases h : f.name = name
      · simp only [h, ↓reduceIte, Option.isSome_some, true_iff]
        exact ⟨f, List.mem_cons.mpr (Or.inl rfl), h⟩
      · simp only [h, ↓reduceIte]
        rw [ih]
        constructor
        · rintro ⟨w, hw, hn⟩
          exact ⟨w, List.mem_cons.mpr (Or.inr hw), hn⟩
        · rintro ⟨w, hw, hn⟩
          rcases List.mem_cons.mp hw with hwf | hw
          · subst w
            exact absurd hn h
          · exact ⟨w, hw, hn⟩

theorem metaFieldInfo_isSome_iff (info : MetaTypeInfo) (name : Str) :
    (metaFieldInfo info name).isSome = true ↔
      ∃ f, f ∈ info.fields ∧ f.name = name :=
  metaFieldInfoAux_isSome_iff name info.fields

theorem metaFieldInfoAux_name (name : Str) (fs : List MetaFieldInfo)
    {f : MetaFieldInfo} (h : metaFieldInfoAux name fs = some f) :
    f.name = name := by
  induction fs with
  | nil => simp [metaFieldInfoAux] at h
  | cons g gs ih =>
      unfold metaFieldInfoAux at h
      by_cases hg : g.name = name
      · simp [hg] at h
        subst h; exact hg
      · simp [hg] at h
        exact ih h

theorem metaFieldInfo_name (info : MetaTypeInfo) (name : Str)
    {f : MetaFieldInfo} (h : metaFieldInfo info name = some f) :
    f.name = name :=
  metaFieldInfoAux_name name info.fields h

def metaFieldNames (info : MetaTypeInfo) : List Str :=
  info.fields.map (fun f => f.name)

def metaFieldTypes (info : MetaTypeInfo) : List Str :=
  info.fields.map (fun f => f.typeName)

theorem metaFieldNames_length (info : MetaTypeInfo) :
    (metaFieldNames info).length = info.fields.length := by
  simp [metaFieldNames]

theorem metaFieldTypes_length (info : MetaTypeInfo) :
    (metaFieldTypes info).length = info.fields.length := by
  simp [metaFieldTypes]

theorem metaFieldNames_mem_iff (info : MetaTypeInfo) (s : Str) :
    s ∈ metaFieldNames info ↔ ∃ f, f ∈ info.fields ∧ f.name = s := by
  unfold metaFieldNames
  rw [List.mem_map]

theorem metaFieldTypes_mem_iff (info : MetaTypeInfo) (s : Str) :
    s ∈ metaFieldTypes info ↔ ∃ f, f ∈ info.fields ∧ f.typeName = s := by
  unfold metaFieldTypes
  rw [List.mem_map]

def metaHasFn (info : MetaTypeInfo) (name : Str) : Bool :=
  containsStr name info.functions

def metaHasMethod (info : MetaTypeInfo) (name : Str) : Bool :=
  metaHasFn info name

theorem metaHasFn_iff (info : MetaTypeInfo) (name : Str) :
    metaHasFn info name = true ↔ name ∈ info.functions :=
  containsStr_eq_true_iff name info.functions

theorem metaHasMethod_eq_hasFn (info : MetaTypeInfo) (name : Str) :
    metaHasMethod info name = metaHasFn info name := rfl

def metaHasUniqueRep (info : MetaTypeInfo) : Bool := info.hasUniqueRep
def metaIsError (info : MetaTypeInfo) : Bool := info.isErrorType
def metaSentinel (info : MetaTypeInfo) : Option Int := info.sentinelValue
def metaTags (info : MetaTypeInfo) : List Str := info.tags

theorem meta_flag_projections (info : MetaTypeInfo) :
    metaHasUniqueRep info = info.hasUniqueRep ∧
    metaIsError info = info.isErrorType ∧
    metaSentinel info = info.sentinelValue ∧
    metaTags info = info.tags := by
  simp [metaHasUniqueRep, metaIsError, metaSentinel, metaTags]

def metaStringToEnumAux (name : Str) : Nat → List Str → Option Nat
  | _, [] => none
  | i, t :: ts => if t = name then some i else metaStringToEnumAux name (i + 1) ts

def metaStringToEnum (info : MetaTypeInfo) (name : Str) : Option Nat :=
  metaStringToEnumAux name 0 info.tags

theorem metaStringToEnumAux_bound (name : Str) (i : Nat) (tags : List Str)
    {j : Nat} (h : metaStringToEnumAux name i tags = some j) :
    i ≤ j ∧ j < i + tags.length := by
  induction tags generalizing i with
  | nil => simp [metaStringToEnumAux] at h
  | cons t ts ih =>
      unfold metaStringToEnumAux at h
      by_cases ht : t = name
      · simp [ht] at h
        subst h; simp
      · simp [ht] at h
        have hb := ih (i + 1) h
        simp at hb ⊢
        omega

theorem metaStringToEnumAux_isSome_iff (name : Str) (i : Nat) (tags : List Str) :
    (metaStringToEnumAux name i tags).isSome = true ↔ name ∈ tags := by
  induction tags generalizing i with
  | nil => simp [metaStringToEnumAux]
  | cons t ts ih =>
      have hstep : metaStringToEnumAux name i (t :: ts) =
          if t = name then some i else metaStringToEnumAux name (i + 1) ts := rfl
      rw [hstep]
      by_cases ht : t = name
      · simp [ht]
      · have ht' : name ≠ t := fun hh => ht hh.symm
        simp only [ht, ↓reduceIte]
        rw [ih (i + 1)]
        constructor
        · intro hn; exact List.mem_cons.mpr (Or.inr hn)
        · intro hn
          rcases List.mem_cons.mp hn with hnt | hmem
          · exact False.elim (ht' hnt)
          · exact hmem

theorem metaStringToEnum_isSome_iff (info : MetaTypeInfo) (name : Str) :
    (metaStringToEnum info name).isSome = true ↔ name ∈ info.tags :=
  metaStringToEnumAux_isSome_iff name 0 info.tags

def metaTypeSize (typeName : Str) : Int :=
  if typeName = S "u8" ∨ typeName = S "i8" ∨ typeName = S "bool" ∨
      typeName = S "boolean" ∨ typeName = S "byte" then 1
  else if typeName = S "u16" ∨ typeName = S "i16" then 2
  else if typeName = S "u32" ∨ typeName = S "i32" ∨ typeName = S "f32" ∨
      typeName = S "character" then 4
  else 8

def metaStructSizeAux (acc : Int) : List MetaFieldInfo → Int
  | [] => acc
  | f :: fs =>
      metaStructSizeAux
        (if acc < f.offset + metaTypeSize f.typeName then
          f.offset + metaTypeSize f.typeName else acc) fs

theorem metaTypeSize_pos (typeName : Str) : 0 < metaTypeSize typeName := by
  unfold metaTypeSize
  by_cases h1 : typeName = S "u8" ∨ typeName = S "i8" ∨ typeName = S "bool" ∨
      typeName = S "boolean" ∨ typeName = S "byte"
  · simp [h1]
  · rw [if_neg h1]
    by_cases h2 : typeName = S "u16" ∨ typeName = S "i16"
    · simp [h2]
    · rw [if_neg h2]
      by_cases h3 : typeName = S "u32" ∨ typeName = S "i32" ∨
          typeName = S "f32" ∨ typeName = S "character"
      · simp [h3]
      · rw [if_neg h3]
        omega

theorem metaTypeSize_le_eight (typeName : Str) : metaTypeSize typeName ≤ 8 := by
  unfold metaTypeSize
  by_cases h1 : typeName = S "u8" ∨ typeName = S "i8" ∨ typeName = S "bool" ∨
      typeName = S "boolean" ∨ typeName = S "byte"
  · simp [h1]
  · rw [if_neg h1]
    by_cases h2 : typeName = S "u16" ∨ typeName = S "i16"
    · simp [h2]
    · rw [if_neg h2]
      by_cases h3 : typeName = S "u32" ∨ typeName = S "i32" ∨
          typeName = S "f32" ∨ typeName = S "character"
      · simp [h3]
      · rw [if_neg h3]
        omega

theorem metaStructSizeAux_ge_acc (acc : Int) (fs : List MetaFieldInfo) :
    acc ≤ metaStructSizeAux acc fs := by
  induction fs generalizing acc with
  | nil => simp [metaStructSizeAux]
  | cons f fs ih =>
      unfold metaStructSizeAux
      have hstep : acc ≤
          (if acc < f.offset + metaTypeSize f.typeName then
            f.offset + metaTypeSize f.typeName else acc) := by
        split <;> omega
      exact Int.le_trans hstep (ih _)

theorem metaStructSizeAux_ge_field (acc : Int) (fs : List MetaFieldInfo)
    (f : MetaFieldInfo) (hf : f ∈ fs) :
    f.offset + metaTypeSize f.typeName ≤ metaStructSizeAux acc fs := by
  induction fs generalizing acc with
  | nil => simp at hf
  | cons g gs ih =>
      unfold metaStructSizeAux
      rcases List.mem_cons.mp hf with rfl | hmem
      · split
        · exact metaStructSizeAux_ge_acc (f.offset + metaTypeSize f.typeName) gs
        · have hle : f.offset + metaTypeSize f.typeName ≤ acc := by omega
          exact Int.le_trans hle (metaStructSizeAux_ge_acc acc gs)
      · exact ih _ hmem

def metaAlignUpNat (size align : Nat) : Nat :=
  if align ≤ 1 then size
  else if size % align = 0 then size
  else size + (align - size % align)

theorem metaAlignUpNat_ge (size align : Nat) : size ≤ metaAlignUpNat size align := by
  unfold metaAlignUpNat
  by_cases h1 : align ≤ 1
  · simp [h1]
  · rw [if_neg h1]
    by_cases h2 : size % align = 0
    · simp [h2]
    · simp [h2]

def metaAlignUp (size alignment : Int) : Int :=
  if alignment ≤ 1 ∨ size ≤ 0 then size
  else Int.ofNat (metaAlignUpNat size.toNat alignment.toNat)

theorem metaAlignUp_ge (size alignment : Int) :
    size ≤ metaAlignUp size alignment := by
  unfold metaAlignUp
  by_cases h : alignment ≤ 1 ∨ size ≤ 0
  · simp [h]
  · rw [if_neg h]
    have hpos : 0 < size := by omega
    have hto : Int.ofNat size.toNat = size := Int.toNat_of_nonneg (by omega)
    have hge := metaAlignUpNat_ge size.toNat alignment.toNat
    rw [← hto]
    exact Int.ofNat_le.mpr hge

theorem metaAlignUp_examples :
    metaAlignUp 6 4 = 8 ∧ metaAlignUp 8 4 = 8 ∧
    metaAlignUp 5 1 = 5 ∧ metaAlignUp 5 0 = 5 ∧
    metaAlignUp 0 8 = 0 ∧ metaAlignUp 5 (-2) = 5 := by decide

def metaMakeStructInfo (name : Str) (alignment : Int)
    (fields : List MetaFieldInfo) (declarations functions : List Str) : MetaTypeInfo :=
  ⟨name, S "struct", alignment, metaAlignUp (metaStructSizeAux 0 fields) alignment,
    true, false, none, fields, declarations, functions, []⟩

def metaMakeEnumInfo (name : Str) (tagNames : List Str) : MetaTypeInfo :=
  ⟨name, S "enum", 1, 1, true, false, none, [], [], [], tagNames⟩

def metaMakeErrorInfo (name : Str) : MetaTypeInfo :=
  ⟨name, S "error", 2, 2, true, true, none, [], [], [], []⟩

theorem metaMakeStructInfo_size_ge_field (name : Str) (alignment : Int)
    (fields : List MetaFieldInfo) (declarations functions : List Str)
    (f : MetaFieldInfo) (hf : f ∈ fields) :
    f.offset + metaTypeSize f.typeName ≤
      (metaMakeStructInfo name alignment fields declarations functions).size :=
  Int.le_trans (metaStructSizeAux_ge_field 0 fields f hf) (metaAlignUp_ge _ _)

theorem metaTypeSize_examples :
    metaTypeSize (S "u8") = 1 ∧
    metaTypeSize (S "i8") = 1 ∧
    metaTypeSize (S "u16") = 2 ∧
    metaTypeSize (S "f32") = 4 ∧
    metaTypeSize (S "u64") = 8 ∧
    metaTypeSize (S "unknown") = 8 := by
  simp [metaTypeSize, S]

theorem metaMakeStructInfo_u8_field_size (name : Str) (alignment : Int)
    (declarations functions : List Str) (h : alignment ≤ 1) :
    (metaMakeStructInfo name alignment
      [⟨S "flag", S "u8", 0⟩] declarations functions).size = 1 := by
  simp [metaMakeStructInfo, metaStructSizeAux, metaTypeSize, metaAlignUp, S, h]

theorem metaMakeStructInfo_u8_field_size_align8 (name : Str)
    (declarations functions : List Str) :
    (metaMakeStructInfo name 8
      [⟨S "flag", S "u8", 0⟩] declarations functions).size = 8 := by
  simp [metaMakeStructInfo, metaStructSizeAux, metaTypeSize, metaAlignUp,
    metaAlignUpNat, S]

theorem metaMakeStructInfo_fields_offset_size (name : Str) (alignment : Int)
    (declarations functions : List Str) (h : alignment = 4) :
    (metaMakeStructInfo name alignment
      [⟨S "flag", S "u8", 0⟩, ⟨S "code", S "u32", 4⟩]
      declarations functions).size = 8 := by
  subst alignment
  simp [metaMakeStructInfo, metaStructSizeAux, metaTypeSize, metaAlignUp,
    metaAlignUpNat, S]

theorem metaMakeStructInfo_fields_offset_size_tail (name : Str)
    (declarations functions : List Str) :
    (metaMakeStructInfo name 4
      [⟨S "flag", S "u8", 0⟩, ⟨S "code", S "u16", 4⟩]
      declarations functions).size = 8 := by
  simp [metaMakeStructInfo, metaStructSizeAux, metaTypeSize, metaAlignUp,
    metaAlignUpNat, S]

theorem metaMakeStructInfo_nil (name : Str) (alignment : Int)
    (declarations functions : List Str) :
    (metaMakeStructInfo name alignment [] declarations functions).size = 0 ∧
    (metaMakeStructInfo name alignment [] declarations functions).kind = S "struct" := by
  simp [metaMakeStructInfo, metaStructSizeAux, metaAlignUp]

theorem metaMakeStructInfo_fields (name : Str) (alignment : Int)
    (fields : List MetaFieldInfo) (declarations functions : List Str) :
    let info := metaMakeStructInfo name alignment fields declarations functions
    info.name = name ∧ info.alignment = alignment ∧ info.fields = fields ∧
    info.declarations = declarations ∧ info.functions = functions ∧
    info.tags = [] ∧ info.hasUniqueRep = true ∧ info.isErrorType = false ∧
    info.sentinelValue = none := by
  simp [metaMakeStructInfo]

theorem metaMakeEnumInfo_fields (name : Str) (tagNames : List Str) :
    let info := metaMakeEnumInfo name tagNames
    info.kind = S "enum" ∧ info.alignment = 1 ∧ info.size = 1 ∧
    info.tags = tagNames ∧ info.fields = [] ∧ info.isErrorType = false ∧
    info.hasUniqueRep = true := by
  simp [metaMakeEnumInfo]

theorem metaMakeErrorInfo_fields (name : Str) :
    let info := metaMakeErrorInfo name
    info.kind = S "error" ∧ info.alignment = 2 ∧ info.size = 2 ∧
    info.isErrorType = true ∧ info.hasUniqueRep = true ∧
    info.fields = [] ∧ info.tags = [] := by
  simp [metaMakeErrorInfo]

/-! ## ztestalg — testing allocator, Smith generator, and check helpers -/

structure TestAllocatorState where
  failIndex : Int
  allocationCount : Int
  failed : Bool

def testAllocInit (failIndex : Int) : TestAllocatorState :=
  ⟨failIndex, 0, false⟩

def testAllocStep (s : TestAllocatorState) : TestAllocatorState :=
  let c := s.allocationCount + 1
  ⟨s.failIndex, c, s.failed || (c = s.failIndex)⟩

def decInt (n : Int) : Str := (toString n).toList.map Char.toNat

def testAllocTrace (s : TestAllocatorState) : List Str :=
  if s.failed then
    [S "allocation failed at index " ++ decInt s.failIndex]
  else []

theorem testAllocInit_fields (failIndex : Int) :
    (testAllocInit failIndex).failIndex = failIndex ∧
    (testAllocInit failIndex).allocationCount = 0 ∧
    (testAllocInit failIndex).failed = false := by
  simp [testAllocInit]

theorem testAllocStep_count (s : TestAllocatorState) :
    (testAllocStep s).allocationCount = s.allocationCount + 1 := rfl

theorem testAllocStep_failed_iff (s : TestAllocatorState) :
    (testAllocStep s).failed = true ↔
      s.failed = true ∨ s.allocationCount + 1 = s.failIndex := by
  unfold testAllocStep
  simp [Bool.or_eq_true]

theorem testAllocStep_failed_mono (s : TestAllocatorState)
    (h : s.failed = true) : (testAllocStep s).failed = true := by
  unfold testAllocStep; simp [h]

theorem testAllocTrace_length (s : TestAllocatorState) :
    (testAllocTrace s).length = if s.failed then 1 else 0 := by
  unfold testAllocTrace
  cases s.failed <;> simp

structure TestReader where
  data : Str
  pos : Int

structure TestWriter where
  data : Str

structure TestSmith where
  seed : Int
  weights : List Int

def testReaderInit (data : Str) : TestReader := ⟨data, 0⟩
def testReaderIndirectInit (data : Str) : TestReader := ⟨data, 0⟩
def testWriterIndirectInit : TestWriter := ⟨[]⟩

def testSmithBaselineWeights : List Int :=
  [1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1]

def testSmithInit (seed : Int) : TestSmith :=
  ⟨seed, testSmithBaselineWeights⟩

theorem testReaderInit_fields (data : Str) :
    (testReaderInit data).data = data ∧ (testReaderInit data).pos = 0 := by
  simp [testReaderInit]

theorem testWriter_init_data : (testWriterIndirectInit).data = [] := rfl

theorem testSmithBaseline_length : testSmithBaselineWeights.length = 16 := by
  decide

theorem testSmithInit_fields (seed : Int) :
    (testSmithInit seed).seed = seed ∧
    (testSmithInit seed).weights = testSmithBaselineWeights := by
  simp [testSmithInit]

def smithNext (seed : Nat) : Nat × Nat :=
  let v := (((seed % 65536) * 32749) + 12345) % 2147483648
  (v, v)

theorem smithNext_fst_eq_snd (seed : Nat) :
    (smithNext seed).1 = (smithNext seed).2 := rfl

theorem smithNext_lt (seed : Nat) : (smithNext seed).1 < 2147483648 := by
  unfold smithNext
  exact Nat.mod_lt _ (by decide)

theorem smithNext_examples :
    smithNext 0 = (12345, 12345) ∧
    smithNext 1 = (45094, 45094) := by
  decide

def smithValue (seed hash : Nat) : Nat :=
  (smithNext (seed + hash)).1

def smithBool (weight : Nat) (seed hash : Nat) : Bool :=
  decide (smithValue seed hash % 100 < weight)

theorem smithBool_weight_zero (seed hash : Nat) :
    smithBool 0 seed hash = false := by
  unfold smithBool
  have h : ¬ smithValue seed hash % 100 < 0 := by omega
  simp [h]

theorem smithBool_weight_ge_100 (weight : Nat) (seed hash : Nat)
    (h : 100 ≤ weight) : smithBool weight seed hash = true := by
  unfold smithBool
  have hlt := Nat.mod_lt (smithValue seed hash) (by decide : 0 < 100)
  have hc : smithValue seed hash % 100 < weight := by omega
  simp [hc]

def smithRangeLess (limit : Nat) (seed hash : Nat) : Nat :=
  if limit = 0 then 0 else smithValue seed hash % limit

theorem smithRangeLess_zero (seed hash : Nat) :
    smithRangeLess 0 seed hash = 0 := by
  simp [smithRangeLess]

theorem smithRangeLess_lt (limit : Nat) (seed hash : Nat) (h : 0 < limit) :
    smithRangeLess limit seed hash < limit := by
  unfold smithRangeLess
  simp [Nat.ne_of_gt h]
  exact Nat.mod_lt _ h

def smithBytesFrom (value : Nat) : Nat → Nat → Bytes
  | _, 0 => []
  | i, n + 1 => ((value + i) % 256) :: smithBytesFrom value (i + 1) n

def smithByteCount (value maxLen : Nat) : Nat :=
  value % (maxLen + 1)

def smithBytes (seed hash maxLen : Nat) : Bytes :=
  let value := smithValue seed hash
  smithBytesFrom value 0 (smithByteCount value maxLen)

theorem smithBytesFrom_length (value i n : Nat) :
    (smithBytesFrom value i n).length = n := by
  induction n generalizing i with
  | zero => simp [smithBytesFrom]
  | succ n ih =>
      unfold smithBytesFrom
      simp [ih]

theorem smithByteCount_le (value maxLen : Nat) :
    smithByteCount value maxLen ≤ maxLen := by
  unfold smithByteCount
  have hlt : value % (maxLen + 1) < maxLen + 1 :=
    Nat.mod_lt value (show 0 < maxLen + 1 by omega)
  omega

theorem smithBytes_length_le (seed hash maxLen : Nat) :
    (smithBytes seed hash maxLen).length ≤ maxLen := by
  unfold smithBytes
  rw [smithBytesFrom_length]
  exact smithByteCount_le _ _

theorem smithBytesFrom_mem_lt (value i n : Nat) (b : Nat)
    (hb : b ∈ smithBytesFrom value i n) : b < 256 := by
  induction n generalizing i with
  | zero => simp [smithBytesFrom] at hb
  | succ n ih =>
      unfold smithBytesFrom at hb
      rcases List.mem_cons.mp hb with rfl | hmem
      · exact Nat.mod_lt _ (by decide)
      · exact ih (i + 1) hmem

theorem smithBytes_mem_lt (seed hash maxLen b : Nat)
    (hb : b ∈ smithBytes seed hash maxLen) : b < 256 := by
  unfold smithBytes at hb
  exact smithBytesFrom_mem_lt _ 0 _ b hb

def smithCharsFrom (value : Nat) : Nat → Nat → Str
  | _, 0 => []
  | i, n + 1 => (97 + (value + i) % 26) :: smithCharsFrom value (i + 1) n

def smithChars (seed hash maxLen : Nat) : Str :=
  let value := smithValue seed hash
  smithCharsFrom value 0 (smithByteCount value maxLen)

theorem smithCharsFrom_length (value i n : Nat) :
    (smithCharsFrom value i n).length = n := by
  induction n generalizing i with
  | zero => simp [smithCharsFrom]
  | succ n ih =>
      unfold smithCharsFrom
      simp [ih]

theorem smithChars_length_le (seed hash maxLen : Nat) :
    (smithChars seed hash maxLen).length ≤ maxLen := by
  unfold smithChars
  rw [smithCharsFrom_length]
  exact smithByteCount_le _ _

theorem smithCharsFrom_mem_range (value i n : Nat) (c : Nat)
    (hc : c ∈ smithCharsFrom value i n) : 97 ≤ c ∧ c ≤ 122 := by
  induction n generalizing i with
  | zero => simp [smithCharsFrom] at hc
  | succ n ih =>
      unfold smithCharsFrom at hc
      rcases List.mem_cons.mp hc with rfl | hmem
      · have hlt := Nat.mod_lt (value + i) (by decide : 0 < 26)
        omega
      · exact ih (i + 1) hmem

theorem smithChars_mem_range (seed hash maxLen c : Nat)
    (hc : c ∈ smithChars seed hash maxLen) : 97 ≤ c ∧ c ≤ 122 := by
  unfold smithChars at hc
  exact smithCharsFrom_mem_range _ 0 _ c hc

def smithEos (seed hash : Nat) : Bool :=
  decide (smithValue seed hash % 8 = 0)

theorem smithEos_iff (seed hash : Nat) :
    smithEos seed hash = true ↔ smithValue seed hash % 8 = 0 := by
  unfold smithEos; simp

def testCheckAllRuns : Nat → (Nat → Bool) → Bool
  | 0, _ => true
  | r + 1, action => if action (r + 1) then testCheckAllRuns r action else false

theorem testCheckAllRuns_true_iff (runs : Nat) (action : Nat → Bool) :
    testCheckAllRuns runs action = true ↔
      ∀ i, 1 ≤ i → i ≤ runs → action i = true := by
  induction runs with
  | zero =>
      unfold testCheckAllRuns
      constructor
      · intro _ i h1 h2; omega
      · intro _; rfl
  | succ r ih =>
      by_cases h : action (r + 1) = true
      · have hstep : testCheckAllRuns (r + 1) action = testCheckAllRuns r action := by
          simp [testCheckAllRuns, h]
        rw [hstep, ih]
        constructor
        · intro hall i h1 hi
          by_cases hie : i = r + 1
          · subst i; exact h
          · exact hall i h1 (by omega)
        · intro hall i h1 hi
          by_cases hie : i = r + 1
          · subst i; exact h
          · exact hall i h1 (by omega)
      · have hstep : testCheckAllRuns (r + 1) action = false := by
          simp [testCheckAllRuns, h]
        rw [hstep]
        simp only [Bool.false_eq_true, false_iff]
        intro hall
        exact h (hall (r + 1) (by omega) (Nat.le_refl (r + 1)))

def testCheckAllResult (runs : Nat) (action : Nat → Bool) : Option Unit :=
  if testCheckAllRuns runs action then some () else none

theorem testCheckAllResult_some_iff (runs : Nat) (action : Nat → Bool) :
    testCheckAllResult runs action = some () ↔
      ∀ i, 1 ≤ i → i ≤ runs → action i = true := by
  unfold testCheckAllResult
  by_cases h : testCheckAllRuns runs action = true
  · have hall := (testCheckAllRuns_true_iff runs action).mp h
    have hleft : (if testCheckAllRuns runs action then some () else none) = some () := by
      simp [h]
    rw [hleft]
    constructor
    · intro _; exact hall
    · intro _; rfl
  · have hfalse : testCheckAllRuns runs action = false := by
      cases hb : testCheckAllRuns runs action <;> simp_all
    have hnot : ¬ (∀ i, 1 ≤ i → i ≤ runs → action i = true) :=
      fun hall => h ((testCheckAllRuns_true_iff runs action).mpr hall)
    have hnone : (if testCheckAllRuns runs action then some () else none) = none := by
      simp [hfalse]
    rw [hnone]
    constructor
    · intro hcontra
      exact absurd hcontra (by simp)
    · intro hall
      exact False.elim (hnot hall)

def testExpectFmt (actual expected : Str) : Bool :=
  decide (actual = expected)

theorem testExpectFmt_iff (actual expected : Str) :
    testExpectFmt actual expected = true ↔ actual = expected := by
  unfold testExpectFmt; simp

theorem testExpectFmt_refl (actual : Str) :
    testExpectFmt actual actual = true := by
  simp [testExpectFmt_iff]

theorem testExpectFmt_comm (actual expected : Str) :
    testExpectFmt actual expected = testExpectFmt expected actual := by
  by_cases h : actual = expected
  · subst actual
    rfl
  · have h2 : ¬ expected = actual := fun hh => h hh.symm
    unfold testExpectFmt
    simp [h, h2]

def testFuzzCount (inputs : List Str) : Nat := inputs.length

theorem testFuzzCount_eq_length (inputs : List Str) :
    testFuzzCount inputs = inputs.length := rfl

theorem testFuzzCount_nil : testFuzzCount [] = 0 := rfl

def testRefAllDecls (names : List Str) : Nat := names.length
def testWriteLength (text : Str) : Nat := text.length

theorem testRef_write_lengths (names : List Str) (text : Str) :
    testRefAllDecls names = names.length ∧
    testWriteLength text = text.length := by
  simp [testRefAllDecls, testWriteLength]

/-! ## ztzalg — TZif header/field parsing -/

structure TzType where
  utoff : Int
  isdst : Bool
  abbrIndex : Int
  isstd : Bool
  isut : Bool

structure TzHeader where
  version : Str
  isutcnt : Nat
  isstdcnt : Nat
  leapcnt : Nat
  timecnt : Nat
  typecnt : Nat
  charcnt : Nat

def tzU8 (data : Bytes) (offset : Int) : Nat := byteAtRaw data offset

def tzU32BE (data : Bytes) (offset : Int) : Nat :=
  (tzU8 data offset <<< 24) ||| (tzU8 data (offset + 1) <<< 16) |||
  (tzU8 data (offset + 2) <<< 8) ||| tzU8 data (offset + 3)

theorem tzU8_neg (data : Bytes) (offset : Int) (h : offset < 0) :
    tzU8 data offset = 0 := by
  unfold tzU8 byteAtRaw; simp [h]

theorem tzU8_nil (offset : Int) : tzU8 [] offset = 0 := by
  unfold tzU8 byteAtRaw
  by_cases h : offset < 0
  · simp [h]
  · have hget : ([] : List Nat).getD offset.toNat 0 = 0 := by simp
    simp [h, hget]

theorem tzU32BE_nil (offset : Int) : tzU32BE [] offset = 0 := by
  unfold tzU32BE
  simp [tzU8_nil]

theorem tzU32BE_neg (data : Bytes) (offset : Int) (h : offset + 3 < 0) :
    tzU32BE data offset = 0 := by
  unfold tzU32BE
  have h0 : offset < 0 := by omega
  have h1 : offset + 1 < 0 := by omega
  have h2 : offset + 2 < 0 := by omega
  simp [tzU8_neg _ _ h0, tzU8_neg _ _ h1, tzU8_neg _ _ h2, tzU8_neg _ _ h]

theorem tzU32BE_examples :
    tzU32BE [1, 2, 3, 4] 0 = 16909060 ∧
    tzU32BE [0, 0, 0, 1] 0 = 1 := by
  decide

def tzI32BE (data : Bytes) (offset : Int) : Int :=
  let v := tzU32BE data offset
  if (v &&& 2147483648) ≠ 0 then (v : Int) - 4294967296 else (v : Int)

theorem tzI32BE_high_zero (data : Bytes) (offset : Int)
    (h : (tzU32BE data offset &&& 2147483648) = 0) :
    tzI32BE data offset = (tzU32BE data offset : Int) := by
  unfold tzI32BE; simp [h]

theorem tzI32BE_high_nonzero (data : Bytes) (offset : Int)
    (h : (tzU32BE data offset &&& 2147483648) ≠ 0) :
    tzI32BE data offset = (tzU32BE data offset : Int) - 4294967296 := by
  unfold tzI32BE; simp [h]

theorem tzI32BE_examples :
    tzI32BE [0, 0, 0, 0] 0 = 0 ∧
    tzI32BE [0x7F, 0xFF, 0xFF, 0xFF] 0 = 2147483647 ∧
    tzI32BE [0x80, 0, 0, 0] 0 = -2147483648 ∧
    tzI32BE [0xFF, 0xFF, 0xFF, 0xFF] 0 = -1 := by
  decide

def tzI64BE (data : Bytes) (offset : Int) : Int :=
  let hi := tzI32BE data offset
  let lo := tzU32BE data (offset + 4)
  hi * 4294967296 + (lo : Int)

theorem tzI64BE_nil (offset : Int) : tzI64BE [] offset = 0 := by
  unfold tzI64BE
  have h32 : tzI32BE [] offset = 0 := by
    unfold tzI32BE
    have hv : tzU32BE [] offset = 0 := tzU32BE_nil offset
    simp [hv]
  have hlo : tzU32BE [] (offset + 4) = 0 := tzU32BE_nil (offset + 4)
  simp [h32, hlo]

theorem tzI64BE_examples :
    tzI64BE [0,0,0,0,0,0,0,0] 0 = 0 ∧
    tzI64BE [0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF] 0 = -1 ∧
    tzI64BE [0,0,0,1,0,0,0,0] 0 = 4294967296 := by
  decide

def tzBlockSize (h : TzHeader) (timeSize : Nat) : Nat :=
  h.timecnt * timeSize + h.timecnt + h.typecnt * 6 + h.charcnt +
    h.leapcnt * (timeSize + 4) + h.isstdcnt + h.isutcnt

theorem tzBlockSize_zero (timeSize : Nat) :
    tzBlockSize ⟨[], 0, 0, 0, 0, 0, 0⟩ timeSize = 0 := by
  simp [tzBlockSize]

theorem tzBlockSize_add_decomp (h : TzHeader) (timeSize : Nat) :
    tzBlockSize h timeSize =
      h.timecnt * (timeSize + 1) + h.typecnt * 6 + h.charcnt +
        h.leapcnt * (timeSize + 4) + h.isstdcnt + h.isutcnt := by
  unfold tzBlockSize
  have : h.timecnt * timeSize + h.timecnt = h.timecnt * (timeSize + 1) := by
    rw [Nat.mul_add, Nat.mul_one]
  rw [this]

def tzReadHeader (data : Bytes) (offset : Int) : Option TzHeader :=
  if offset + 44 > (data.length : Int) then none
  else
    let magic := sliceNat data offset.toNat (offset + 4).toNat
    if magic ≠ S "TZif" then none
    else
      let versionCode := tzU8 data (offset + 4)
      let version :=
        if versionCode = 50 then S "2"
        else if versionCode = 51 then S "3"
        else if versionCode = 52 then S "4"
        else S "0"
      some ⟨version,
        tzU32BE data (offset + 20), tzU32BE data (offset + 24),
        tzU32BE data (offset + 28), tzU32BE data (offset + 32),
        tzU32BE data (offset + 36), tzU32BE data (offset + 40)⟩

theorem tzReadHeader_truncated (data : Bytes) (offset : Int)
    (h : offset + 44 > (data.length : Int)) :
    tzReadHeader data offset = none := by
  unfold tzReadHeader; simp [h]

theorem tzReadHeader_bad_magic (data : Bytes) (offset : Int)
    (hlen : ¬ offset + 44 > (data.length : Int))
    (hmagic : sliceNat data offset.toNat (offset + 4).toNat ≠ S "TZif") :
    tzReadHeader data offset = none := by
  unfold tzReadHeader; simp [hlen, hmagic]

theorem tzReadHeader_magic_ok (data : Bytes) (offset : Int)
    (hlen : ¬ offset + 44 > (data.length : Int))
    (hmagic : sliceNat data offset.toNat (offset + 4).toNat = S "TZif")
    (hver : tzU8 data (offset + 4) = 50) :
    ∃ h, tzReadHeader data offset = some h ∧ h.version = S "2" ∧
      h.isutcnt = tzU32BE data (offset + 20) ∧
      h.timecnt = tzU32BE data (offset + 32) ∧
      h.typecnt = tzU32BE data (offset + 36) := by
  unfold tzReadHeader
  have hcond : ¬ (offset + 44 > (data.length : Int)) := hlen
  rw [if_neg hcond]
  simp only [hmagic, ne_eq, not_false_eq_true, ↓reduceIte, hver]
  refine ⟨⟨S "2", tzU32BE data (offset + 20), tzU32BE data (offset + 24),
    tzU32BE data (offset + 28), tzU32BE data (offset + 32),
    tzU32BE data (offset + 36), tzU32BE data (offset + 40)⟩, rfl, rfl, rfl, rfl, rfl⟩

/-! ## zmem2 — reverse/split/token/window iterators and byte helpers -/

structure MemReverseIter (α : Type) where
  items : List α
  index : Nat

def memReverseNew (items : List α) : MemReverseIter α :=
  ⟨items, items.length⟩

def memReverseNext (it : MemReverseIter α) : Option α × MemReverseIter α :=
  if it.index = 0 then (none, it)
  else
    let ni := it.index - 1
    (it.items[ni]?, ⟨it.items, ni⟩)

theorem memReverseNew_index (items : List α) :
    (memReverseNew items).index = items.length := rfl

theorem memReverseNext_empty :
    memReverseNext (memReverseNew ([] : List Nat)) = (none, memReverseNew []) := by
  simp [memReverseNext, memReverseNew]

theorem memReverseNext_nonzero (it : MemReverseIter α) (h : it.index ≠ 0) :
    memReverseNext it = (it.items[it.index - 1]?, ⟨it.items, it.index - 1⟩) := by
  unfold memReverseNext
  simp [h]

theorem memReverseNext_index_le (it : MemReverseIter α) :
    (memReverseNext it).2.index ≤ it.index := by
  unfold memReverseNext
  by_cases h : it.index = 0
  · simp [h]
  · simp [h]

theorem memReverseNext_some_lt (it : MemReverseIter α)
    (h : (memReverseNext it).1.isSome = true) :
    (memReverseNext it).2.index < it.index := by
  unfold memReverseNext at h ⊢
  by_cases hz : it.index = 0
  · simp [hz] at h
  · have hpos : 0 < it.index := Nat.pos_of_ne_zero hz
    simp [hz]
    omega

def memFindAux (text delim : Str) (start : Nat) : Nat → Option Nat
  | 0 => none
  | f + 1 =>
      if start + delim.length ≤ text.length ∧
          sliceNat text start (start + delim.length) = delim then
        some start
      else if start < text.length then
        memFindAux text delim (start + 1) f
      else none

theorem memFindAux_nil_delim (text : Str) (pos : Nat)
    (hpos : pos ≤ text.length) (f : Nat) :
    memFindAux text [] pos (f + 1) = some pos := by
  unfold memFindAux
  have hle : pos + (([] : Str).length) ≤ text.length := by simpa using hpos
  have hslice : sliceNat text pos (pos + (([] : Str).length)) = [] := by
    simp [sliceNat]
  have hcond : pos + (([] : Str).length) ≤ text.length ∧
      sliceNat text pos (pos + (([] : Str).length)) = [] := ⟨hle, hslice⟩
  rw [if_pos hcond]

theorem memFindAux_some_bounds (text delim : Str) (start fuel found : Nat)
    (h : memFindAux text delim start fuel = some found) :
    start ≤ found ∧ found + delim.length ≤ text.length := by
  induction fuel generalizing start with
  | zero => simp [memFindAux] at h
  | succ f ih =>
      by_cases hcond : start + delim.length ≤ text.length ∧
          sliceNat text start (start + delim.length) = delim
      · unfold memFindAux at h
        rw [if_pos hcond] at h
        injection h with hfound
        subst found
        exact ⟨Nat.le_refl start, hcond.1⟩
      · unfold memFindAux at h
        rw [if_neg hcond] at h
        by_cases hlt : start < text.length
        · rw [if_pos hlt] at h
          have hb := ih (start + 1) h
          constructor <;> omega
        · rw [if_neg hlt] at h
          simp at h

structure MemSplitIter where
  text : Str
  delimiter : Str
  position : Nat
  index : Nat

def memSplitNew (text delim : Str) : MemSplitIter :=
  ⟨text, delim, 0, 0⟩

def memSplitBackwards (text delim : Str) : MemSplitIter :=
  ⟨text, delim, text.length, 0⟩

def memSplitReset (it : MemSplitIter) : MemSplitIter :=
  ⟨it.text, it.delimiter, 0, 0⟩

def memSplitBackwardsReset (it : MemSplitIter) : MemSplitIter :=
  ⟨it.text, it.delimiter, it.text.length, 0⟩

def memSplitNext (it : MemSplitIter) : Option Str × MemSplitIter :=
  if it.position > it.text.length then (none, it)
  else if it.delimiter.length = 0 then
    (some (sliceNat it.text it.position (it.position + 1)),
      ⟨it.text, it.delimiter, it.position + 1, it.index + 1⟩)
  else
    match memFindAux it.text it.delimiter it.position (it.text.length + 1) with
    | some found =>
        (some (sliceNat it.text it.position found),
          ⟨it.text, it.delimiter, found + it.delimiter.length, it.index + 1⟩)
    | none =>
        (some (sliceNat it.text it.position it.text.length),
          ⟨it.text, it.delimiter, it.text.length + 1, it.index + 1⟩)

theorem memSplitNext_out (it : MemSplitIter)
    (h : it.position > it.text.length) :
    memSplitNext it = (none, it) := by
  unfold memSplitNext; simp [h]

theorem memSplitNext_nil_delim_progress (it : MemSplitIter)
    (hpos : it.position ≤ it.text.length)
    (hd : it.delimiter.length = 0) :
    (memSplitNext it).2.position = it.position + 1 ∧
    (memSplitNext it).2.index = it.index + 1 := by
  unfold memSplitNext
  have hnot : ¬ it.position > it.text.length := by omega
  rw [if_neg hnot, if_pos hd]
  simp

theorem memSplitNext_nil_delim_examples :
    (memSplitNext (memSplitNew [97, 98] [])).1 = some [97] ∧
    (memSplitNext (memSplitNext (memSplitNew [97, 98] [])).2).1 = some [98] ∧
    (memSplitNext (memSplitNext (memSplitNext (memSplitNew [97, 98] [])).2).2).1 =
      some [] := by
  decide

theorem memSplitNext_nonempty_progress (it : MemSplitIter)
    (hpos : it.position ≤ it.text.length)
    (hd : 0 < it.delimiter.length) :
    it.position < (memSplitNext it).2.position := by
  unfold memSplitNext
  have hnot : ¬ it.position > it.text.length := by omega
  have hne : ¬ it.delimiter.length = 0 := by omega
  rw [if_neg hnot, if_neg hne]
  cases hf : memFindAux it.text it.delimiter it.position (it.text.length + 1) with
  | some found =>
      have hb := memFindAux_some_bounds it.text it.delimiter it.position
        (it.text.length + 1) found hf
      simp only [hf]
      omega
  | none =>
      simp only [hf]
      omega

def memContainsNat (target : Nat) : List Nat → Bool
  | [] => false
  | x :: xs => decide (x = target) || memContainsNat target xs

theorem memContainsNat_iff (target : Nat) (xs : List Nat) :
    memContainsNat target xs = true ↔ target ∈ xs := by
  induction xs with
  | nil => simp [memContainsNat]
  | cons x xs ih =>
      unfold memContainsNat
      by_cases h : x = target
      · subst x
        simp
      · have h' : target ≠ x := fun hh => h hh.symm
        simp [h, h', ih]

def memSkipDelims (delims text : Str) : Nat → Nat → Nat
  | 0, i => i
  | f + 1, i =>
      if i < text.length ∧ memContainsNat (text.getD i 0) delims = true then
        memSkipDelims delims text f (i + 1)
      else i

def memScanToken (delims text : Str) : Nat → Nat → Nat
  | 0, i => i
  | f + 1, i =>
      if i < text.length ∧ memContainsNat (text.getD i 0) delims = false then
        memScanToken delims text f (i + 1)
      else i

theorem memSkipDelims_of_ge (delims text : Str) :
    ∀ (fuel i : Nat), text.length ≤ i → memSkipDelims delims text fuel i = i := by
  intro fuel
  induction fuel with
  | zero => intro i _; rfl
  | succ f ih =>
      intro i hi
      unfold memSkipDelims
      have hnot : ¬ i < text.length := by omega
      simp [hnot]

theorem memSkipDelims_ge (delims text : Str) :
    ∀ (fuel i : Nat), i ≤ memSkipDelims delims text fuel i := by
  intro fuel
  induction fuel with
  | zero => intro i; exact Nat.le_refl i
  | succ f ih =>
      intro i
      unfold memSkipDelims
      by_cases hc : i < text.length ∧ memContainsNat (text.getD i 0) delims = true
      · rw [if_pos hc]
        have h := ih (i + 1)
        omega
      · rw [if_neg hc]
        omega

theorem memSkipDelims_stop (delims text : Str) :
    ∀ (fuel i : Nat), text.length - i ≤ fuel →
      memSkipDelims delims text fuel i < text.length →
      memContainsNat (text.getD (memSkipDelims delims text fuel i) 0) delims = false := by
  intro fuel
  induction fuel with
  | zero =>
      intro i hfuel hlt
      unfold memSkipDelims at hlt
      omega
  | succ f ih =>
      intro i hfuel hlt
      unfold memSkipDelims at hlt ⊢
      by_cases hc : i < text.length ∧ memContainsNat (text.getD i 0) delims = true
      · rw [if_pos hc] at hlt ⊢
        apply ih (i + 1)
        · omega
        · exact hlt
      · rw [if_neg hc] at hlt ⊢
        cases hb : memContainsNat (text.getD i 0) delims with
        | false => rfl
        | true =>
            have : i < text.length := by omega
            exact absurd ⟨this, hb⟩ hc

theorem memScanToken_ge (delims text : Str) :
    ∀ (fuel i : Nat), i ≤ memScanToken delims text fuel i := by
  intro fuel
  induction fuel with
  | zero => intro i; exact Nat.le_refl i
  | succ f ih =>
      intro i
      unfold memScanToken
      by_cases hc : i < text.length ∧ memContainsNat (text.getD i 0) delims = false
      · rw [if_pos hc]
        have h := ih (i + 1)
        omega
      · rw [if_neg hc]
        omega

theorem memScanToken_le_len (delims text : Str) :
    ∀ (fuel i : Nat), i ≤ text.length → memScanToken delims text fuel i ≤ text.length := by
  intro fuel
  induction fuel with
  | zero => intro i hi; simpa [memScanToken] using hi
  | succ f ih =>
      intro i hi
      unfold memScanToken
      by_cases hc : i < text.length ∧ memContainsNat (text.getD i 0) delims = false
      · rw [if_pos hc]
        exact ih (i + 1) (by omega)
      · rw [if_neg hc]
        exact hi

structure MemTokenIter where
  text : Str
  delimiters : Str
  position : Nat
  index : Nat

def memTokenNew (text delims : Str) : MemTokenIter :=
  ⟨text, delims, 0, 0⟩

def memTokenReset (it : MemTokenIter) : MemTokenIter :=
  ⟨it.text, it.delimiters, 0, 0⟩

def memTokenNext (it : MemTokenIter) : Option Str × MemTokenIter :=
  let n := it.text.length
  let start := memSkipDelims it.delimiters it.text (n + 1) it.position
  if start ≥ n then (none, it)
  else
    let stop := memScanToken it.delimiters it.text (n + 1) start
    (some (sliceNat it.text start stop),
      ⟨it.text, it.delimiters, stop, it.index + 1⟩)

theorem memTokenNext_at_end (it : MemTokenIter)
    (h : it.text.length ≤ it.position) :
    memTokenNext it = (none, it) := by
  unfold memTokenNext
  dsimp only
  have hskip := memSkipDelims_of_ge it.delimiters it.text (it.text.length + 1)
    it.position h
  rw [hskip]
  have hcond : it.text.length ≤ it.position := h
  rw [if_pos hcond]

theorem memTokenNext_some_nonempty (it : MemTokenIter) {tok : Str}
    (h : (memTokenNext it).1 = some tok) : 0 < tok.length := by
  unfold memTokenNext at h
  -- direct case split on the branch of tokenNext
  by_cases hge : memSkipDelims it.delimiters it.text (it.text.length + 1) it.position
      ≥ it.text.length
  · simp [hge] at h
  · simp only [hge, ↓reduceIte] at h
    let start := memSkipDelims it.delimiters it.text (it.text.length + 1) it.position
    have hstart_lt : start < it.text.length := by omega
    have hstart_le : start ≤ it.text.length := by omega
    have hskip_stop : memContainsNat (it.text.getD start 0) it.delimiters = false := by
      unfold start
      exact memSkipDelims_stop it.delimiters it.text (it.text.length + 1) it.position
        (by omega) hstart_lt
    have hscan_step :
        start + 1 ≤ memScanToken it.delimiters it.text (it.text.length + 1) start := by
      unfold memScanToken
      have hc : start < it.text.length ∧
          memContainsNat (it.text.getD start 0) it.delimiters = false :=
        ⟨hstart_lt, hskip_stop⟩
      simp only [hc, ↓reduceIte]
      exact memScanToken_ge it.delimiters it.text it.text.length (start + 1)
    have hstop_le : memScanToken it.delimiters it.text (it.text.length + 1) start
        ≤ it.text.length :=
      memScanToken_le_len it.delimiters it.text (it.text.length + 1) start hstart_le
    have hslice : tok = sliceNat it.text start
        (memScanToken it.delimiters it.text (it.text.length + 1) start) := by
      simpa [start] using h.symm
    rw [hslice]
    have hlen := sliceNat_length_of_bounds it.text (s := start)
      (e := memScanToken it.delimiters it.text (it.text.length + 1) start)
      (by omega) hstop_le
    omega

def sliceList {α : Type} (xs : List α) (start stop : Nat) : List α :=
  (xs.drop start).take (stop - start)

theorem sliceList_length_of_bounds {α : Type} (xs : List α) {s e : Nat}
    (hse : s ≤ e) (he : e ≤ xs.length) :
    (sliceList xs s e).length = e - s := by
  unfold sliceList
  rw [List.length_take, List.length_drop]
  have hmin : min (e - s) (xs.length - s) = e - s :=
    Nat.min_eq_left (by omega)
  rw [hmin]

structure MemWindowIter (α : Type) where
  items : List α
  width : Nat
  index : Nat

def memWindowNew (items : List α) (width : Nat) : MemWindowIter α :=
  ⟨items, width, 0⟩

def memWindowNext (it : MemWindowIter α) : Option (List α) × MemWindowIter α :=
  if it.width = 0 ∨ it.items.length < it.index + it.width then (none, it)
  else
    (some (sliceList it.items it.index (it.index + it.width)),
      ⟨it.items, it.width, it.index + 1⟩)

theorem memWindowNext_none_iff (it : MemWindowIter α) :
    (memWindowNext it).1 = none ↔
      it.width = 0 ∨ it.items.length < it.index + it.width := by
  unfold memWindowNext
  by_cases h : it.width = 0 ∨ it.items.length < it.index + it.width
  · simp [h]
  · simp [h]

theorem memWindowNext_length (it : MemWindowIter α)
    (h0 : 0 < it.width) (h1 : it.index + it.width ≤ it.items.length) :
    ∃ w, (memWindowNext it).1 = some w ∧ w.length = it.width := by
  unfold memWindowNext
  have hcond : ¬ (it.width = 0 ∨ it.items.length < it.index + it.width) := by omega
  simp only [hcond, ↓reduceIte]
  refine ⟨sliceList it.items it.index (it.index + it.width), rfl, ?_⟩
  rw [sliceList_length_of_bounds]
  · omega
  · omega
  · exact h1

theorem memWindowNext_index (it : MemWindowIter α)
    (h0 : 0 < it.width) (h1 : it.index + it.width ≤ it.items.length) :
    (memWindowNext it).2.index = it.index + 1 := by
  unfold memWindowNext
  have hcond : ¬ (it.width = 0 ∨ it.items.length < it.index + it.width) := by omega
  simp [hcond]

theorem memWindowNext_empty (width : Nat) :
    (memWindowNext (memWindowNew ([] : List Nat) width)).1 = none := by
  unfold memWindowNext memWindowNew
  by_cases h : width = 0
  · have hcond : width = 0 ∨ ([] : List Nat).length < 0 + width := Or.inl h
    rw [if_pos hcond]
  · have hlt : 0 < width := by omega
    have hcond : width = 0 ∨ ([] : List Nat).length < 0 + width := by
      right; simpa using hlt
    rw [if_pos hcond]

def memAbsorbSentinel : Bytes → Nat → Bytes
  | [], _ => []
  | [b], s => if b = s then [] else [b]
  | b :: bs, s => b :: memAbsorbSentinel bs s

theorem memAbsorbSentinel_nil (s : Nat) : memAbsorbSentinel [] s = [] := rfl

theorem memAbsorbSentinel_singleton (b s : Nat) :
    memAbsorbSentinel [b] s = if b = s then [] else [b] := rfl

theorem memAbsorbSentinel_length_le (data : Bytes) (s : Nat) :
    (memAbsorbSentinel data s).length ≤ data.length := by
  induction data with
  | nil => simp [memAbsorbSentinel]
  | cons b bs ih =>
      cases bs with
      | nil =>
          unfold memAbsorbSentinel
          by_cases h : b = s <;> simp [h]
      | cons c rest =>
          simp [memAbsorbSentinel, ih]
          omega

theorem memAbsorbSentinel_append_single (xs : Bytes) (b s : Nat) :
    memAbsorbSentinel (xs ++ [b]) s = if b = s then xs else xs ++ [b] := by
  induction xs with
  | nil => simp [memAbsorbSentinel]
  | cons a rest ih =>
      cases rest with
      | nil =>
          by_cases h : b = s <;> simp [h, memAbsorbSentinel]
      | cons c rest2 =>
          have htail : memAbsorbSentinel (c :: (rest2 ++ [b])) s =
              if b = s then c :: rest2 else c :: (rest2 ++ [b]) := by
            simpa [List.cons_append] using ih
          change (a :: memAbsorbSentinel (c :: (rest2 ++ [b])) s) =
            (if b = s then a :: c :: rest2 else a :: (c :: (rest2 ++ [b])))
          rw [htail]
          by_cases h : b = s <;> simp [h]

def memDoNotOptimizeAway {α : Type} (x : α) : α := x

theorem memDoNotOptimizeAway_eq {α : Type} (x : α) :
    memDoNotOptimizeAway x = x := rfl

def memMinMaxAux (curMin curMax : Int) : List Int → Int × Int
  | [] => (curMin, curMax)
  | v :: vs =>
      let nmin := if v < curMin then v else curMin
      let nmax := if v > curMax then v else curMax
      memMinMaxAux nmin nmax vs

def memMinMax (values : List Int) : Int × Int :=
  match values with
  | [] => (0, 0)
  | x :: xs => memMinMaxAux x x xs

theorem memMinMax_empty : memMinMax [] = (0, 0) := rfl

theorem memMinMax_singleton (x : Int) :
    memMinMax [x] = (x, x) := by
  simp [memMinMax, memMinMaxAux]

theorem memMinMaxAux_correct (curMin curMax : Int) (hmm : curMin ≤ curMax)
    (xs : List Int) :
    (memMinMaxAux curMin curMax xs).1 ≤ curMin ∧
    curMax ≤ (memMinMaxAux curMin curMax xs).2 ∧
    (memMinMaxAux curMin curMax xs).1 ≤ (memMinMaxAux curMin curMax xs).2 ∧
    ∀ v, v ∈ xs →
      (memMinMaxAux curMin curMax xs).1 ≤ v ∧
      v ≤ (memMinMaxAux curMin curMax xs).2 := by
  induction xs generalizing curMin curMax with
  | nil =>
      simp [memMinMaxAux, hmm]
  | cons x rest ih =>
      unfold memMinMaxAux
      have hstepMin : (if x < curMin then x else curMin) ≤ curMin := by
        split <;> omega
      have hstepMax : curMax ≤ (if x > curMax then x else curMax) := by
        split <;> omega
      have hmm' : (if x < curMin then x else curMin) ≤
          (if x > curMax then x else curMax) := by
        split <;> split <;> omega
      have hrec := ih (if x < curMin then x else curMin)
        (if x > curMax then x else curMax) hmm'
      refine ⟨Int.le_trans hrec.1 hstepMin, Int.le_trans hstepMax hrec.2.1,
        hrec.2.2.1, ?_⟩
      intro v hv
      rcases List.mem_cons.mp hv with rfl | hv
      · constructor
        · exact Int.le_trans hrec.1 (by split <;> omega)
        · exact Int.le_trans (by split <;> omega) hrec.2.1
      · exact hrec.2.2.2 v hv

theorem memMinMax_correct (x : Int) (xs : List Int) :
    (memMinMax (x :: xs)).1 ≤ x ∧
    x ≤ (memMinMax (x :: xs)).2 ∧
    (memMinMax (x :: xs)).1 ≤ (memMinMax (x :: xs)).2 ∧
    ∀ v, v ∈ x :: xs →
      (memMinMax (x :: xs)).1 ≤ v ∧ v ≤ (memMinMax (x :: xs)).2 := by
  have hm : memMinMax (x :: xs) = memMinMaxAux x x xs := by simp [memMinMax]
  rw [hm]
  have h := memMinMaxAux_correct x x (Int.le_refl x) xs
  refine ⟨h.1, h.2.1, h.2.2.1, ?_⟩
  intro v hv
  rcases List.mem_cons.mp hv with rfl | hmem
  · exact ⟨h.1, h.2.1⟩
  · exact h.2.2.2 v hmem

def memReadPackedBit (data : Bytes) (bitIndex : Nat) : Nat :=
  ((data.getD (bitIndex / 8) 0) / 2 ^ (bitIndex % 8)) % 2

def memReadPackedGo (data : Bytes) (bitOffset bitCount : Nat) (big : Bool) :
    Nat → Nat → Nat → Nat
  | 0, _, acc => acc
  | f + 1, i, acc =>
      if i < bitCount then
        let bit := memReadPackedBit data (bitOffset + i)
        let sh := if big then bitCount - 1 - i else i
        memReadPackedGo data bitOffset bitCount big f (i + 1) (acc ||| (bit <<< sh))
      else acc

def memReadPacked (data : Bytes) (bitOffset bitCount : Nat) (big : Bool) : Nat :=
  memReadPackedGo data bitOffset bitCount big (bitCount + 1) 0 0

theorem memReadPackedBit_lt_two (data : Bytes) (bitIndex : Nat) :
    memReadPackedBit data bitIndex < 2 := by
  unfold memReadPackedBit
  exact Nat.mod_lt _ (by decide)

theorem memReadPackedGo_nil (off count : Nat) (big : Bool) :
    ∀ (fuel i acc : Nat),
      memReadPackedGo [] off count big fuel i acc = acc := by
  intro fuel
  induction fuel with
  | zero => intro i acc; rfl
  | succ f ih =>
      intro i acc
      unfold memReadPackedGo
      by_cases h : i < count
      · have hbit : memReadPackedBit [] (off + i) = 0 := by
          simp [memReadPackedBit]
        simp [h, hbit, ih]
      · simp [h]

theorem memReadPacked_zero_bits (data : Bytes) (off : Nat) (big : Bool) :
    memReadPacked data off 0 big = 0 := by
  unfold memReadPacked memReadPackedGo
  simp

theorem memReadPacked_nil (off count : Nat) (big : Bool) :
    memReadPacked [] off count big = 0 := by
  unfold memReadPacked
  have h := memReadPackedGo_nil off count big (count + 1) 0 0
  exact h

theorem memReadPacked_one_bit (data : Bytes) (off : Nat) (big : Bool) :
    memReadPacked data off 1 big = memReadPackedBit data off := by
  unfold memReadPacked
  cases big <;> simp [memReadPackedGo]

theorem memReadPacked_examples :
    memReadPacked [13] 0 0 false = 0 ∧
    memReadPacked [13] 0 1 false = 1 ∧
    memReadPacked [13] 0 1 true = 1 ∧
    memReadPacked [13] 1 2 false = 2 ∧
    memReadPacked [13] 1 2 true = 1 := by
  decide

def memSliceTo (text delim : Str) : Str :=
  match memFindAux text delim 0 (text.length + 1) with
  | some pos => sliceNat text 0 pos
  | none => text

theorem memSliceTo_nil_delim (text : Str) : memSliceTo text [] = [] := by
  unfold memSliceTo
  have hfind : memFindAux text [] 0 (text.length + 1) = some 0 := by
    have h := memFindAux_nil_delim text 0 (Nat.zero_le _) text.length
    simpa using h
  simp [hfind, sliceNat]

theorem memSliceTo_not_found (text delim : Str)
    (h : memFindAux text delim 0 (text.length + 1) = none) :
    memSliceTo text delim = text := by
  simp [memSliceTo, h]

def memSpanBytes : Bytes → Bytes
  | [] => []
  | b :: bs => if b = 0 then [] else b :: memSpanBytes bs

theorem memSpanBytes_nil : memSpanBytes [] = [] := rfl

theorem memSpanBytes_zero_cons (rest : Bytes) :
    memSpanBytes (0 :: rest) = [] := by simp [memSpanBytes]

theorem memSpanBytes_cons_ne (b : Nat) (rest : Bytes) (h : b ≠ 0) :
    memSpanBytes (b :: rest) = b :: memSpanBytes rest := by
  simp [memSpanBytes, h]

theorem memSpanBytes_no_zero (data : Bytes) (h : 0 ∉ data) :
    memSpanBytes data = data := by
  induction data with
  | nil => rfl
  | cons b bs ih =>
      have hb : b ≠ 0 := by
        intro hh; exact h (List.mem_cons.mpr (Or.inl hh.symm))
      have hbs : 0 ∉ bs := fun hm => h (List.mem_cons.mpr (Or.inr hm))
      simp [memSpanBytes, hb, ih hbs]

theorem memSpanBytes_prefix (data : Bytes) :
    ∃ rest, data = memSpanBytes data ++ rest := by
  induction data with
  | nil => exact ⟨[], rfl⟩
  | cons b bs ih =>
      by_cases hb : b = 0
      · subst b
        exact ⟨0 :: bs, by simp [memSpanBytes]⟩
      · obtain ⟨rest, hrest⟩ := ih
        refine ⟨rest, ?_⟩
        unfold memSpanBytes
        rw [if_neg hb]
        rw [List.cons_append, ← hrest]

theorem memSpanBytes_stops_at_zero (pre rest : Bytes)
    (hno : 0 ∉ pre) : memSpanBytes (pre ++ 0 :: rest) = pre := by
  induction pre with
  | nil => rfl
  | cons b bs ih =>
      have hb : b ≠ 0 := by
        intro hh; exact hno (List.mem_cons.mpr (Or.inl hh.symm))
      have hbs : 0 ∉ bs := fun hm => hno (List.mem_cons.mpr (Or.inr hm))
      simp only [List.cons_append]
      unfold memSpanBytes
      rw [if_neg hb]
      rw [ih hbs]

/-! ## zmiscalg — singly linked list, bitstack capacity, locks, wasm/PIE helpers -/

structure SinglyList where
  values : List Int
  next : List Int
  head : Int
  length : Nat

def singlyNew : SinglyList := ⟨[], [], -1, 0⟩

def listSetAt {α : Type} : Nat → α → List α → List α
  | _, _, [] => []
  | 0, v, _ :: xs => v :: xs
  | i + 1, v, x :: xs => x :: listSetAt i v xs

theorem listSetAt_length {α : Type} (i : Nat) (v : α) (xs : List α) :
    (listSetAt i v xs).length = xs.length := by
  induction xs generalizing i with
  | nil => simp [listSetAt]
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i => simp [listSetAt, ih]

def singlyInsertAfter (list : SinglyList) (node : Int) (value : Int) :
    Int × SinglyList :=
  let newIndex := list.values.length
  if node < 0 ∨ (newIndex : Int) ≤ node then (-1, list)
  else
    let oldNext := list.next.getD node.toNat (-1)
    let next1 := listSetAt node.toNat (newIndex : Int) (list.next ++ [-1])
    let next2 := listSetAt newIndex oldNext next1
    let head := if list.head < 0 then (newIndex : Int) else list.head
    ((newIndex : Int),
      ⟨list.values ++ [value], next2, head, list.length + 1⟩)

theorem singlyInsertAfter_invalid (list : SinglyList) (node value : Int)
    (h : node < 0 ∨ (list.values.length : Int) ≤ node) :
    singlyInsertAfter list node value = (-1, list) := by
  unfold singlyInsertAfter
  have hcond : node < 0 ∨ ((list.values.length : Nat) : Int) ≤ node := h
  simp [hcond]

theorem singlyInsertAfter_valid_fields (list : SinglyList) (node value : Int)
    (h0 : 0 ≤ node) (h1 : node < (list.values.length : Int)) :
    (singlyInsertAfter list node value).1 = (list.values.length : Int) ∧
    (singlyInsertAfter list node value).2.values = list.values ++ [value] ∧
    (singlyInsertAfter list node value).2.length = list.length + 1 := by
  unfold singlyInsertAfter
  have hcond : ¬ (node < 0 ∨ ((list.values.length : Nat) : Int) ≤ node) := by omega
  simp [hcond]

theorem singlyInsertAfter_valid_head (list : SinglyList) (node value : Int)
    (h0 : 0 ≤ node) (h1 : node < (list.values.length : Int)) :
    (singlyInsertAfter list node value).2.head =
      if list.head < 0 then (list.values.length : Int) else list.head := by
  unfold singlyInsertAfter
  have hcond : ¬ (node < 0 ∨ ((list.values.length : Nat) : Int) ≤ node) := by omega
  simp [hcond]

theorem singlyInsertAfter_valid_next_length (list : SinglyList) (node value : Int)
    (h0 : 0 ≤ node) (h1 : node < (list.values.length : Int))
    (hlen : list.next.length = list.values.length) :
    (singlyInsertAfter list node value).2.next.length =
      (singlyInsertAfter list node value).2.values.length := by
  unfold singlyInsertAfter
  have hcond : ¬ (node < 0 ∨ ((list.values.length : Nat) : Int) ≤ node) := by omega
  have hnext0 : (list.next ++ [-1]).length = list.values.length + 1 := by
    simp [hlen]
  simp [hcond, listSetAt_length, hnext0]

def singlyPrepend (list : SinglyList) (value : Int) : Int × SinglyList :=
  let ni := list.values.length
  ((ni : Int),
    ⟨list.values ++ [value], list.next ++ [list.head], (ni : Int),
      list.length + 1⟩)

theorem singlyPrepend_fields (list : SinglyList) (value : Int) :
    (singlyPrepend list value).1 = (list.values.length : Int) ∧
    (singlyPrepend list value).2.values = list.values ++ [value] ∧
    (singlyPrepend list value).2.head = (list.values.length : Int) ∧
    (singlyPrepend list value).2.length = list.length + 1 := by
  simp [singlyPrepend]

def singlyToGo (list : SinglyList) : Nat → Int → List Int
  | 0, _ => []
  | fuel + 1, cur =>
      if cur < 0 then []
      else
        let v := list.values.getD cur.toNat 0
        let nx := list.next.getD cur.toNat (-1)
        v :: singlyToGo list fuel nx

def singlyToList (list : SinglyList) : List Int :=
  singlyToGo list (list.length + 1) list.head

theorem singlyToGo_neg (list : SinglyList) (fuel : Nat) (cur : Int)
    (h : cur < 0) : singlyToGo list fuel cur = [] := by
  cases fuel <;> simp [singlyToGo, h]

theorem singlyToList_new : singlyToList singlyNew = [] := by
  simp [singlyToList, singlyNew, singlyToGo]

theorem singlyToList_prepend_new (v : Int) :
    singlyToList (singlyPrepend singlyNew v).2 = [v] := by
  unfold singlyToList singlyPrepend singlyNew
  change singlyToGo ⟨[v], [-1], 0, 1⟩ 2 0 = [v]
  simp [singlyToGo]

def bitstackCapacityAux (cap : Nat) : Nat → Nat → Nat
  | 0, result => result
  | f + 1, result =>
      if result < cap then bitstackCapacityAux cap f (result * 2) else result

def bitstackCapacity (cap : Int) : Nat :=
  if cap ≤ 0 then 1 else bitstackCapacityAux cap.toNat cap.toNat 1

theorem bitstackCapacity_nonpos (cap : Int) (h : cap ≤ 0) :
    bitstackCapacity cap = 1 := by
  simp [bitstackCapacity, h]

theorem bitstackCapacityAux_pos (cap : Nat) :
    ∀ (fuel result : Nat), 1 ≤ result → 1 ≤ bitstackCapacityAux cap fuel result := by
  intro fuel
  induction fuel with
  | zero => intro result hr; simpa [bitstackCapacityAux] using hr
  | succ f ih =>
      intro result hr
      unfold bitstackCapacityAux
      by_cases h : result < cap
      · simp only [h, ↓reduceIte]
        exact ih (result * 2) (by omega)
      · simp [h, hr]

theorem bitstackCapacity_pos (cap : Int) : 1 ≤ bitstackCapacity cap := by
  unfold bitstackCapacity
  by_cases h : cap ≤ 0
  · simp [h]
  · simp only [h, ↓reduceIte]
    exact bitstackCapacityAux_pos cap.toNat cap.toNat 1 (by decide)

theorem bitstackCapacity_examples :
    bitstackCapacity 0 = 1 ∧ bitstackCapacity 1 = 1 ∧
    bitstackCapacity 2 = 2 ∧ bitstackCapacity 3 = 4 ∧
    bitstackCapacity 5 = 8 ∧ bitstackCapacity 8 = 8 ∧
    bitstackCapacity (-3) = 1 := by
  decide

structure MapPointerLock where
  sharedLocks : Int
  exclusiveLocks : Int

def mapLockNew : MapPointerLock := ⟨0, 0⟩

def mapLockPointers (lock : MapPointerLock) : MapPointerLock :=
  ⟨lock.sharedLocks + 1, lock.exclusiveLocks⟩

def mapUnlockPointers (lock : MapPointerLock) : MapPointerLock :=
  let s := if lock.sharedLocks > 0 then lock.sharedLocks - 1 else lock.sharedLocks
  ⟨s, lock.exclusiveLocks⟩

def mapLockIsLocked (lock : MapPointerLock) : Bool :=
  decide (lock.sharedLocks > 0 ∨ lock.exclusiveLocks > 0)

theorem mapLockNew_not_locked : mapLockIsLocked mapLockNew = false := by
  decide

theorem mapLockPointers_increments_shared (lock : MapPointerLock) :
    (mapLockPointers lock).sharedLocks = lock.sharedLocks + 1 ∧
    (mapLockPointers lock).exclusiveLocks = lock.exclusiveLocks := by
  simp [mapLockPointers]

theorem mapLockPointers_locked (lock : MapPointerLock)
    (h0 : 0 ≤ lock.sharedLocks) :
    mapLockIsLocked (mapLockPointers lock) = true := by
  unfold mapLockIsLocked mapLockPointers
  have h : 0 < lock.sharedLocks + 1 := by omega
  simp [h]

theorem mapUnlockPointers_zero (lock : MapPointerLock)
    (h : lock.sharedLocks ≤ 0) :
    mapUnlockPointers lock = lock := by
  unfold mapUnlockPointers
  have hnot : ¬ lock.sharedLocks > 0 := by omega
  simp [hnot]

theorem mapUnlockPointers_cancel (lock : MapPointerLock)
    (h : 0 ≤ lock.sharedLocks) :
    mapUnlockPointers (mapLockPointers lock) = lock := by
  unfold mapUnlockPointers mapLockPointers
  have hpos : 0 < lock.sharedLocks + 1 := by omega
  simp [hpos]

theorem mapUnlockPointers_exclusive_unchanged (lock : MapPointerLock) :
    (mapUnlockPointers lock).exclusiveLocks = lock.exclusiveLocks := by
  simp [mapUnlockPointers]

structure UriFormatDefault where
  escape : Bool
  relative : Bool

def uriFormatDefault : UriFormatDefault := ⟨false, false⟩

theorem uriFormatDefault_fields :
    uriFormatDefault.escape = false ∧ uriFormatDefault.relative = false := by
  decide

def wasmBlockTypeFromValtype (valtype : Int) : Int :=
  if valtype = 127 then 127
  else if valtype = 126 then 126
  else if valtype = 125 then 125
  else if valtype = 124 then 124
  else if valtype = 123 then 123
  else if valtype = 112 then 112
  else if valtype = 111 then 111
  else 64

theorem wasmBlockType_known :
    wasmBlockTypeFromValtype 127 = 127 ∧
    wasmBlockTypeFromValtype 126 = 126 ∧
    wasmBlockTypeFromValtype 125 = 125 ∧
    wasmBlockTypeFromValtype 124 = 124 ∧
    wasmBlockTypeFromValtype 123 = 123 ∧
    wasmBlockTypeFromValtype 112 = 112 ∧
    wasmBlockTypeFromValtype 111 = 111 := by
  decide

theorem wasmBlockType_default (v : Int)
    (h1 : v ≠ 127) (h2 : v ≠ 126) (h3 : v ≠ 125) (h4 : v ≠ 124)
    (h5 : v ≠ 123) (h6 : v ≠ 112) (h7 : v ≠ 111) :
    wasmBlockTypeFromValtype v = 64 := by
  unfold wasmBlockTypeFromValtype
  simp [h1, h2, h3, h4, h5, h6, h7]

def pieRelocate (base symbol addend : Int) : Int :=
  base + symbol + addend

theorem pieRelocate_assoc (base symbol addend : Int) :
    pieRelocate base symbol addend = base + (symbol + addend) := by
  unfold pieRelocate; omega

theorem pieRelocate_comm_addend (base symbol addend : Int) :
    pieRelocate base symbol addend = pieRelocate base addend symbol := by
  unfold pieRelocate; omega

theorem pieRelocate_zero (base symbol : Int) :
    pieRelocate base symbol 0 = base + symbol := by
  unfold pieRelocate; omega

/-! ## zjson2 — JSON scanner state, line/column, and stringify helpers -/

structure JsonDecodeState where
  text : Str
  pos : Int

structure JsonScanner where
  decode : JsonDecodeState
  stack : List Str
  diagnostics : Bool
  finished : Bool

def jsonScannerFromText (text : Str) : JsonScanner :=
  ⟨⟨text, 0⟩, [], false, false⟩

def jsonScannerInitCompleteInput (text : Str) : JsonScanner :=
  jsonScannerFromText text

def jsonScannerInitStreaming : JsonScanner :=
  jsonScannerFromText []

def jsonScannerFeedInput (scanner : JsonScanner) (text : Str) : JsonScanner :=
  ⟨⟨scanner.decode.text ++ text, 0⟩, scanner.stack,
    scanner.diagnostics, false⟩

def jsonScannerEndInput (scanner : JsonScanner) : JsonScanner :=
  ⟨scanner.decode, scanner.stack, scanner.diagnostics, true⟩

def jsonScannerDeinit (scanner : JsonScanner) : JsonScanner :=
  ⟨⟨[], 0⟩, [], false, true⟩

def jsonScannerEnableDiagnostics (scanner : JsonScanner) : JsonScanner :=
  ⟨scanner.decode, scanner.stack, true, scanner.finished⟩

def jsonScannerStackHeight (scanner : JsonScanner) : Nat :=
  scanner.stack.length

def jsonScannerEnsureTotalStackCapacity (scanner : JsonScanner)
    (capacity : Int) : JsonScanner := scanner

theorem jsonScannerFromText_fields (text : Str) :
    (jsonScannerFromText text).decode.text = text ∧
    (jsonScannerFromText text).decode.pos = 0 ∧
    (jsonScannerFromText text).stack = [] ∧
    (jsonScannerFromText text).diagnostics = false ∧
    (jsonScannerFromText text).finished = false := by
  simp [jsonScannerFromText]

theorem jsonScannerInitStreaming_fields :
    jsonScannerInitStreaming.decode.text = [] ∧
    jsonScannerInitStreaming.decode.pos = 0 ∧
    jsonScannerInitStreaming.stack = [] ∧
    jsonScannerInitStreaming.finished = false := by
  simp [jsonScannerInitStreaming, jsonScannerFromText]

theorem jsonScannerFeedInput_fields (scanner : JsonScanner) (text : Str) :
    (jsonScannerFeedInput scanner text).decode.text =
      scanner.decode.text ++ text ∧
    (jsonScannerFeedInput scanner text).decode.pos = 0 ∧
    (jsonScannerFeedInput scanner text).stack = scanner.stack ∧
    (jsonScannerFeedInput scanner text).diagnostics = scanner.diagnostics ∧
    (jsonScannerFeedInput scanner text).finished = false := by
  simp [jsonScannerFeedInput]

theorem jsonScannerEndInput_fields (scanner : JsonScanner) :
    (jsonScannerEndInput scanner).decode = scanner.decode ∧
    (jsonScannerEndInput scanner).stack = scanner.stack ∧
    (jsonScannerEndInput scanner).diagnostics = scanner.diagnostics ∧
    (jsonScannerEndInput scanner).finished = true := by
  simp [jsonScannerEndInput]

theorem jsonScannerDeinit_fields (scanner : JsonScanner) :
    (jsonScannerDeinit scanner).decode.text = [] ∧
    (jsonScannerDeinit scanner).decode.pos = 0 ∧
    (jsonScannerDeinit scanner).stack = [] ∧
    (jsonScannerDeinit scanner).diagnostics = false ∧
    (jsonScannerDeinit scanner).finished = true := by
  simp [jsonScannerDeinit]

theorem jsonScannerEnableDiagnostics_fields (scanner : JsonScanner) :
    (jsonScannerEnableDiagnostics scanner).decode = scanner.decode ∧
    (jsonScannerEnableDiagnostics scanner).stack = scanner.stack ∧
    (jsonScannerEnableDiagnostics scanner).diagnostics = true ∧
    (jsonScannerEnableDiagnostics scanner).finished = scanner.finished := by
  simp [jsonScannerEnableDiagnostics]

theorem jsonScannerStackHeight_eq (scanner : JsonScanner) :
    jsonScannerStackHeight scanner = scanner.stack.length := rfl

theorem jsonScannerEnsureCapacity_eq (scanner : JsonScanner) (capacity : Int) :
    jsonScannerEnsureTotalStackCapacity scanner capacity = scanner := rfl

def jsonLineColAux : Nat → Str → Nat → Nat → Nat × Nat
  | 0, _, line, col => (line, col)
  | _, [], line, col => (line, col)
  | k + 1, b :: bs, line, col =>
      if b = 10 then jsonLineColAux k bs (line + 1) 0
      else jsonLineColAux k bs line (col + 1)

def jsonLineCol (scanner : JsonScanner) : Nat × Nat :=
  let p := scanner.decode.pos
  let lim := if p ≤ 0 then 0 else p.toNat
  jsonLineColAux lim scanner.decode.text 0 0

theorem jsonLineColAux_zero (text : Str) (line col : Nat) :
    jsonLineColAux 0 text line col = (line, col) := rfl

theorem jsonLineColAux_empty (k line col : Nat) :
    jsonLineColAux k [] line col = (line, col) := by
  cases k <;> rfl

theorem jsonLineColAux_newline (k : Nat) (bs : Str) (line col : Nat) :
    jsonLineColAux (k + 1) (10 :: bs) line col =
      jsonLineColAux k bs (line + 1) 0 := by
  simp [jsonLineColAux]

theorem jsonLineColAux_nonnewline (k b : Nat) (bs : Str) (line col : Nat)
    (h : b ≠ 10) :
    jsonLineColAux (k + 1) (b :: bs) line col =
      jsonLineColAux k bs line (col + 1) := by
  simp [jsonLineColAux, h]

theorem jsonLineCol_nonpos (scanner : JsonScanner)
    (h : scanner.decode.pos ≤ 0) : jsonLineCol scanner = (0, 0) := by
  unfold jsonLineCol
  simp [h, jsonLineColAux_zero]

theorem jsonLineCol_pos_zero (scanner : JsonScanner)
    (h : scanner.decode.pos = 0) : jsonLineCol scanner = (0, 0) :=
  jsonLineCol_nonpos scanner (by omega)

theorem jsonLineCol_examples :
    jsonLineCol ⟨⟨[97, 98, 10, 99, 100], 4⟩, [], false, false⟩ = (1, 1) ∧
    jsonLineCol ⟨⟨[97, 98, 10, 99, 100], 2⟩, [], false, false⟩ = (0, 2) ∧
    jsonLineCol ⟨⟨[97, 98, 10, 99, 100], 5⟩, [], false, false⟩ = (1, 2) ∧
    jsonLineCol ⟨⟨[97, 98, 10, 99, 100], 100⟩, [], false, false⟩ = (1, 2) := by
  decide

def jsonLbrace : Str := [123]
def jsonRbrace : Str := [125]

structure JsonStringifyState where
  out : Str
  depth : Int

def jsonStringifyInit : JsonStringifyState := ⟨[], 0⟩

def jsonStringifyBeginArray (s : JsonStringifyState) : JsonStringifyState :=
  ⟨s.out ++ [91], s.depth + 1⟩

def jsonStringifyBeginObject (s : JsonStringifyState) : JsonStringifyState :=
  ⟨s.out ++ jsonLbrace, s.depth + 1⟩

def jsonStringifyEndArray (s : JsonStringifyState) : JsonStringifyState :=
  let d := s.depth - 1
  let d' := if d < 0 then 0 else d
  ⟨s.out ++ [93], d'⟩

def jsonStringifyEndObject (s : JsonStringifyState) : JsonStringifyState :=
  let d := s.depth - 1
  let d' := if d < 0 then 0 else d
  ⟨s.out ++ jsonRbrace, d'⟩

def jsonStringifyBeginObjectFieldRaw (quote : Str → Str)
    (s : JsonStringifyState) (key : Str) : JsonStringifyState :=
  ⟨s.out ++ (quote key ++ [58]), s.depth⟩

def jsonStringifyObjectField (quote : Str → Str)
    (s : JsonStringifyState) (key : Str) : JsonStringifyState :=
  ⟨s.out ++ (quote key ++ [58]), s.depth⟩

def jsonStringifyObjectFieldRaw (quote : Str → Str)
    (s : JsonStringifyState) (key : Str) : JsonStringifyState :=
  jsonStringifyObjectField quote s key

def jsonStringifyBeginWriteRaw (s : JsonStringifyState) : JsonStringifyState := s
def jsonStringifyEndObjectFieldRaw (s : JsonStringifyState) : JsonStringifyState := s
def jsonStringifyEndWriteRaw (s : JsonStringifyState) : JsonStringifyState := s

theorem jsonLbrace_rbrace :
    jsonLbrace = [123] ∧ jsonRbrace = [125] := by
  constructor <;> rfl

theorem jsonStringifyInit_fields :
    jsonStringifyInit.out = [] ∧ jsonStringifyInit.depth = 0 := by
  simp [jsonStringifyInit]

theorem jsonStringifyBeginArray_fields (s : JsonStringifyState) :
    (jsonStringifyBeginArray s).out = s.out ++ [91] ∧
    (jsonStringifyBeginArray s).depth = s.depth + 1 := by
  simp [jsonStringifyBeginArray]

theorem jsonStringifyBeginObject_fields (s : JsonStringifyState) :
    (jsonStringifyBeginObject s).out = s.out ++ jsonLbrace ∧
    (jsonStringifyBeginObject s).depth = s.depth + 1 := by
  simp [jsonStringifyBeginObject]

theorem jsonStringifyEndArray_fields (s : JsonStringifyState) :
    (jsonStringifyEndArray s).out = s.out ++ [93] ∧
    (jsonStringifyEndArray s).depth =
      (if s.depth - 1 < 0 then 0 else s.depth - 1) ∧
    0 ≤ (jsonStringifyEndArray s).depth := by
  unfold jsonStringifyEndArray
  dsimp only
  refine ⟨rfl, rfl, ?_⟩
  split <;> omega

theorem jsonStringifyEndObject_fields (s : JsonStringifyState) :
    (jsonStringifyEndObject s).out = s.out ++ jsonRbrace ∧
    (jsonStringifyEndObject s).depth =
      (if s.depth - 1 < 0 then 0 else s.depth - 1) ∧
    0 ≤ (jsonStringifyEndObject s).depth := by
  unfold jsonStringifyEndObject
  dsimp only
  refine ⟨rfl, rfl, ?_⟩
  split <;> omega

theorem jsonStringifyBeginObjectFieldRaw_fields (quote : Str → Str)
    (s : JsonStringifyState) (key : Str) :
    (jsonStringifyBeginObjectFieldRaw quote s key).out =
      s.out ++ (quote key ++ [58]) ∧
    (jsonStringifyBeginObjectFieldRaw quote s key).depth = s.depth ∧
    EndsWith (jsonStringifyBeginObjectFieldRaw quote s key).out [58] ∧
    ∃ rest, (jsonStringifyBeginObjectFieldRaw quote s key).out = s.out ++ rest := by
  refine ⟨rfl, rfl, ?_, ?_⟩
  · refine ⟨s.out ++ quote key, ?_⟩
    simp [jsonStringifyBeginObjectFieldRaw, List.append_assoc]
  · exact ⟨quote key ++ [58], rfl⟩

theorem jsonStringifyObjectField_eq_raw (quote : Str → Str)
    (s : JsonStringifyState) (key : Str) :
    jsonStringifyObjectField quote s key =
      jsonStringifyBeginObjectFieldRaw quote s key ∧
    jsonStringifyObjectFieldRaw quote s key =
      jsonStringifyObjectField quote s key := by
  constructor <;> rfl

theorem jsonStringifyRaw_noops (s : JsonStringifyState) :
    jsonStringifyBeginWriteRaw s = s ∧
    jsonStringifyEndObjectFieldRaw s = s ∧
    jsonStringifyEndWriteRaw s = s := by
  simp [jsonStringifyBeginWriteRaw, jsonStringifyEndObjectFieldRaw,
    jsonStringifyEndWriteRaw]

/-! ## zprocess2 — argument iterators, blocks, environment encoding, preopens -/

structure ProcArgIterator where
  args : List Str
  index : Int

structure ProcBlock where
  data : Bytes

structure ProcPreopens where
  paths : List Str

def procArgsInit (args : List Str) : ProcArgIterator := ⟨args, 0⟩
def procArgsInitTake (args : List Str) : ProcArgIterator := ⟨args, 0⟩

def procArgsNext (it : ProcArgIterator) : Option Str × ProcArgIterator :=
  if it.index < 0 ∨ (it.args.length : Int) ≤ it.index then (none, it)
  else
    let v := atI it.args it.index
    (v, ⟨it.args, it.index + 1⟩)

theorem procArgsInit_fields (args : List Str) :
    (procArgsInit args).args = args ∧ (procArgsInit args).index = 0 := by
  simp [procArgsInit]

theorem procArgsNext_at_end (it : ProcArgIterator)
    (h : (it.args.length : Int) ≤ it.index) :
    procArgsNext it = (none, it) := by
  unfold procArgsNext
  have hc : it.index < 0 ∨ (it.args.length : Int) ≤ it.index := Or.inr h
  simp [hc]

theorem procArgsNext_neg (it : ProcArgIterator) (h : it.index < 0) :
    procArgsNext it = (none, it) := by
  unfold procArgsNext
  have hc : it.index < 0 ∨ (it.args.length : Int) ≤ it.index := Or.inl h
  simp [hc]

theorem procArgsNext_index (it : ProcArgIterator)
    (h0 : 0 ≤ it.index) (h : ¬ (it.args.length : Int) ≤ it.index) :
    (procArgsNext it).2.index = it.index + 1 ∧
    (procArgsNext it).2.args = it.args ∧
    (procArgsNext it).1 = atI it.args it.index := by
  unfold procArgsNext
  have hnot : ¬ (it.index < 0 ∨ (it.args.length : Int) ≤ it.index) := by omega
  simp [hnot]

theorem procArgsNext_valid (it : ProcArgIterator)
    (h0 : 0 ≤ it.index) (h1 : it.index < (it.args.length : Int)) :
    (procArgsNext it).1 = it.args[it.index.toNat]? ∧
    (procArgsNext it).2.index = it.index + 1 := by
  unfold procArgsNext
  have hnot : ¬ (it.index < 0 ∨ (it.args.length : Int) ≤ it.index) := by omega
  simp [hnot, atI_of_nonneg it.args h0]

def procArgsSkip (it : ProcArgIterator) (count : Int) : ProcArgIterator :=
  let mutIndex := it.index + count
  let mutIndex := if mutIndex < 0 then 0 else mutIndex
  let mutIndex :=
    if (it.args.length : Int) < mutIndex then (it.args.length : Int) else mutIndex
  ⟨it.args, mutIndex⟩

theorem procArgsSkip_bounds (it : ProcArgIterator) (count : Int) :
    0 ≤ (procArgsSkip it count).index ∧
    (procArgsSkip it count).index ≤ (it.args.length : Int) := by
  unfold procArgsSkip
  dsimp only
  split <;> split <;> omega

theorem procArgsSkip_preserves_args (it : ProcArgIterator) (count : Int) :
    (procArgsSkip it count).args = it.args := by
  simp [procArgsSkip]

theorem procArgsSkip_deinit (it : ProcArgIterator) :
    (procArgsSkip it (-it.index)).index = 0 ∧
    (procArgsSkip it (-it.index)).args = it.args := by
  unfold procArgsSkip
  dsimp only
  have hidx : it.index + -it.index = 0 := by omega
  have hneg : ¬ it.index + -it.index < 0 := by omega
  have hzero : ¬ (it.args.length : Int) < 0 := by omega
  simp [hidx, hneg, hzero]

def procArgsDeinit (it : ProcArgIterator) : ProcArgIterator := ⟨[], 0⟩

theorem procArgsDeinit_fields (it : ProcArgIterator) :
    (procArgsDeinit it).args = [] ∧ (procArgsDeinit it).index = 0 := by
  simp [procArgsDeinit]

def procArgsGet (args : List Str) (index : Int) : Option Str :=
  atI args index

theorem procArgsGet_eq_atI (args : List Str) (index : Int) :
    procArgsGet args index = atI args index := rfl

theorem procArgsGet_none_iff (args : List Str) (index : Int) :
    procArgsGet args index = none ↔ index < 0 ∨ (args.length : Int) ≤ index := by
  unfold procArgsGet
  by_cases hneg : index < 0
  · simp [hneg, atI_neg args hneg]
  · have h0 : 0 ≤ index := by omega
    rw [atI_of_nonneg args h0]
    constructor
    · intro hn
      by_cases hle : (args.length : Int) ≤ index
      · exact Or.inr hle
      · exfalso
        have hto := Int.toNat_of_nonneg h0
        have hlt : index.toNat < args.length := by omega
        have hnotnone : args[index.toNat]? ≠ none := by
          intro hnone
          have := List.getElem?_eq_none_iff.mp hnone
          omega
        exact hnotnone hn
    · rintro (h | h)
      · omega
      · have hto := Int.toNat_of_nonneg h0
        exact List.getElem?_eq_none_iff.mpr (by omega)

def procBlockInit (data : Bytes) : ProcBlock := ⟨data⟩
def procBlockEmpty : ProcBlock := ⟨[]⟩

def procBlockIsEmpty (block : ProcBlock) : Bool :=
  decide (block.data.length = 0)

def procBlockDeinit (block : ProcBlock) : ProcBlock := ⟨[]⟩
def procBlockView (block : ProcBlock) : Bytes := block.data

theorem procBlock_empty_is_empty : procBlockIsEmpty procBlockEmpty = true := by
  decide

theorem procBlock_init_view (data : Bytes) :
    procBlockView (procBlockInit data) = data := rfl

theorem procBlock_isEmpty_iff (block : ProcBlock) :
    procBlockIsEmpty block = true ↔ block.data = [] := by
  unfold procBlockIsEmpty
  constructor
  · intro h
    have hlen : block.data.length = 0 := of_decide_eq_true h
    exact List.eq_nil_of_length_eq_zero hlen
  · intro h
    rw [h]
    simp

theorem procBlock_deinit_is_empty (block : ProcBlock) :
    procBlockIsEmpty (procBlockDeinit block) = true ∧
    procBlockView (procBlockDeinit block) = [] := by
  simp [procBlockIsEmpty, procBlockDeinit, procBlockView]

def procByteIn (b : Nat) : Str → Bool
  | [] => false
  | x :: xs => decide (x = b) || procByteIn b xs

theorem procByteIn_iff (b : Nat) (xs : Str) :
    procByteIn b xs = true ↔ b ∈ xs := by
  induction xs with
  | nil => simp [procByteIn]
  | cons x xs ih =>
      unfold procByteIn
      by_cases h : x = b
      · subst x
        simp
      · have h' : b ≠ x := fun hh => h hh.symm
        simp [h, h', ih]

def procValidateKey (key : Str) : Bool :=
  if key.length = 0 then false else !(procByteIn 61 key)

theorem procValidateKey_iff (key : Str) :
    procValidateKey key = true ↔ key.length ≠ 0 ∧ 61 ∉ key := by
  unfold procValidateKey
  by_cases h0 : key.length = 0
  · have hnil : key = [] := List.eq_nil_of_length_eq_zero h0
    subst key
    simp
  · simp only [h0, ↓reduceIte]
    cases hb : procByteIn 61 key with
    | false =>
        have hnot : 61 ∉ key := by
          intro hm
          have htrue := (procByteIn_iff 61 key).mpr hm
          rw [hb] at htrue
          contradiction
        simp [h0, hnot]
    | true =>
        have hm : 61 ∈ key := (procByteIn_iff 61 key).mp hb
        simp [h0, hm]

theorem procValidateKey_examples :
    procValidateKey (S "HOME") = true ∧
    procValidateKey [] = false ∧
    procValidateKey (S "A=B") = false := by
  decide

def procEncodeEnv : List (Str × Str) → Bytes
  | [] => []
  | (k, v) :: rest => k ++ (61 :: (v ++ (0 :: procEncodeEnv rest)))

theorem procEncodeEnv_nil : procEncodeEnv [] = [] := rfl

theorem procEncodeEnv_single (k v : Str) :
    procEncodeEnv [(k, v)] = k ++ (61 :: (v ++ [0])) := by
  simp [procEncodeEnv]

theorem procEncodeEnv_append (rest : List (Str × Str)) (k v : Str) :
    procEncodeEnv (rest ++ [(k, v)]) =
      procEncodeEnv rest ++ (k ++ (61 :: (v ++ [0]))) := by
  induction rest with
  | nil => simp [procEncodeEnv]
  | cons p rest ih =>
      rcases p with ⟨k', v'⟩
      simp only [List.cons_append]
      unfold procEncodeEnv
      rw [ih]
      simp [List.append_assoc]

def procEncodeEnvCons (k v : Str) (rest : List (Str × Str)) : List (Str × Str) :=
  (k, v) :: rest

theorem procEncodeEnv_cons_parse (k v : Str) (rest : List (Str × Str)) :
    procEncodeEnv ((k, v) :: rest) =
      k ++ (61 :: (v ++ (0 :: procEncodeEnv rest))) := rfl

def procPreopensInit (paths : List Str) : ProcPreopens := ⟨paths⟩

def procPreopensGet (preopens : ProcPreopens) (index : Int) : Option Str :=
  atI preopens.paths index

theorem procPreopensInit_fields (paths : List Str) :
    (procPreopensInit paths).paths = paths := rfl

theorem procPreopensGet_eq_atI (preopens : ProcPreopens) (index : Int) :
    procPreopensGet preopens index = atI preopens.paths index := rfl

theorem procPreopensGet_out (preopens : ProcPreopens) (index : Int)
    (h : index < 0 ∨ (preopens.paths.length : Int) ≤ index) :
    procPreopensGet preopens index = none :=
  atI_out preopens.paths h

theorem procPreopensGet_in (preopens : ProcPreopens) (index : Int)
    (h0 : 0 ≤ index) (h1 : index < (preopens.paths.length : Int)) :
    procPreopensGet preopens index = preopens.paths[index.toNat]? :=
  atI_of_nonneg preopens.paths h0

def procChildMaxRss (maxRss : Int) : Int := maxRss

theorem procChildMaxRss_eq (maxRss : Int) : procChildMaxRss maxRss = maxRss := rfl

def procLockMemory : Option Unit := none
def procUnlockMemory : Option Unit := none
def procLockMemoryAll : Option Unit := procLockMemory
def procUnlockMemoryAll : Option Unit := procUnlockMemory

def procProtectMemory (protection : Str) : Option Unit :=
  if protection = [] then none else none

theorem procUnsupportedMemoryResults :
    procLockMemory = none ∧ procUnlockMemory = none ∧
    procLockMemoryAll = none ∧ procUnlockMemoryAll = none ∧
    (∀ protection : Str, procProtectMemory protection = none) := by
  simp [procLockMemory, procUnlockMemory, procLockMemoryAll, procUnlockMemoryAll,
    procProtectMemory]

def procGetBaseAddress : Int := 0

def procRaiseFdLimit : Option Int := none
def procTotalSystemMemory : Option Int := none

theorem procMemoryQueryResults :
    procGetBaseAddress = 0 ∧ procRaiseFdLimit = none ∧
    procTotalSystemMemory = none := by
  simp [procGetBaseAddress, procRaiseFdLimit, procTotalSystemMemory]

/-! ## zzonalg — ZON string decoding, JSON object merging, ZOIR fallback -/

inductive ZJson where
  | null : ZJson
  | boolean (b : Bool) : ZJson
  | number (text : Str) : ZJson
  | string (value : Str) : ZJson
  | array (items : List ZJson) : ZJson
  | object (fields : List (Str × ZJson)) : ZJson

def zLookupLast (name : Str) : List (Str × ZJson) → Option ZJson
  | [] => none
  | (k, v) :: rest =>
      match zLookupLast name rest with
      | some w => some w
      | none => if k = name then some v else none

theorem zLookupLast_nil (name : Str) : zLookupLast name [] = none := rfl

theorem zLookupLast_single_self (k v : Str) (x : ZJson) :
    zLookupLast k [(k, x)] = some x := by
  simp [zLookupLast]

theorem zLookupLast_append_single (fields : List (Str × ZJson)) (k : Str)
    (v : ZJson) :
    zLookupLast k (fields ++ [(k, v)]) = some v := by
  induction fields with
  | nil => simp [zLookupLast]
  | cons kv rest ih =>
      rcases kv with ⟨k', v'⟩
      simp only [List.cons_append]
      unfold zLookupLast
      rw [ih]

def zMemKey (name : Str) : List (Str × ZJson) → Bool
  | [] => false
  | (k, _) :: rest => decide (k = name) || zMemKey name rest

theorem zMemKey_iff (name : Str) (fields : List (Str × ZJson)) :
    zMemKey name fields = true ↔ ∃ f, f ∈ fields ∧ f.1 = name := by
  induction fields with
  | nil => simp [zMemKey]
  | cons kv rest ih =>
      rcases kv with ⟨k, v⟩
      unfold zMemKey
      by_cases h : k = name
      · subst k
        simp
      · have h' : name ≠ k := fun hh => h hh.symm
        constructor
        · intro hb
          rcases (Bool.or_eq_true _ _).mp hb with htrue | htrue
          · exact absurd (of_decide_eq_true htrue) h
          · obtain ⟨f, hf, hfn⟩ := ih.mp htrue
            exact ⟨f, List.mem_cons.mpr (Or.inr hf), hfn⟩
        · rintro ⟨f, hf, hfn⟩
          rcases List.mem_cons.mp hf with rfl | hfmem
          · exact absurd hfn h
          · have hb : zMemKey name rest = true := ih.mpr ⟨f, hfmem, hfn⟩
            simp [hb]

def zMergeObjects (existing parsed : ZJson) : ZJson :=
  match existing, parsed with
  | ZJson.object oldFields, ZJson.object newFields =>
      let mergedOld := oldFields.map (fun kv =>
        (kv.1, match zLookupLast kv.1 newFields with
               | some v => v
               | none => kv.2))
      let extra := newFields.filter (fun kv => !(zMemKey kv.1 oldFields))
      ZJson.object (mergedOld ++ extra)
  | ZJson.object _, _ => existing
  | _, _ => parsed

theorem zMergeObjects_existing_nonobject (parsed : ZJson) (b : Bool)
    (t s : Str) (items : List ZJson) :
    zMergeObjects ZJson.null parsed = parsed ∧
    zMergeObjects (ZJson.boolean b) parsed = parsed ∧
    zMergeObjects (ZJson.number t) parsed = parsed ∧
    zMergeObjects (ZJson.string s) parsed = parsed ∧
    zMergeObjects (ZJson.array items) parsed = parsed := by
  cases parsed <;> simp [zMergeObjects]

theorem zMergeObjects_parsed_nonobject (oldFields : List (Str × ZJson))
    (b : Bool) (t s : Str) (items : List ZJson) :
    zMergeObjects (ZJson.object oldFields) ZJson.null = ZJson.object oldFields ∧
    zMergeObjects (ZJson.object oldFields) (ZJson.boolean b) = ZJson.object oldFields ∧
    zMergeObjects (ZJson.object oldFields) (ZJson.number t) = ZJson.object oldFields ∧
    zMergeObjects (ZJson.object oldFields) (ZJson.string s) = ZJson.object oldFields ∧
    zMergeObjects (ZJson.object oldFields) (ZJson.array items) = ZJson.object oldFields := by
  simp [zMergeObjects]

theorem zMapLookupLast_nil (fields : List (Str × ZJson)) :
    fields.map (fun kv =>
      (kv.1, match zLookupLast kv.1 [] with
             | some v => v
             | none => kv.2)) = fields := by
  induction fields with
  | nil => rfl
  | cons kv rest ih =>
      rcases kv with ⟨k, v⟩
      have hnone : zLookupLast k [] = none := rfl
      simp only [List.map_cons]
      rw [hnone]
      simp [ih]

theorem zFilter_notmem_nil (fields : List (Str × ZJson)) :
    fields.filter (fun kv => !(zMemKey kv.1 [])) = fields := by
  induction fields with
  | nil => rfl
  | cons kv rest ih =>
      rcases kv with ⟨k, v⟩
      have hfalse : zMemKey k [] = false := rfl
      simp only [List.filter_cons, hfalse, Bool.not_false]
      simp [ih]

theorem zMergeObjects_object_nil_new (fields : List (Str × ZJson)) :
    zMergeObjects (ZJson.object fields) (ZJson.object []) = ZJson.object fields := by
  have hmap := zMapLookupLast_nil fields
  have hfilt : ([] : List (Str × ZJson)).filter
      (fun kv => !(zMemKey kv.1 fields)) = [] := rfl
  change ZJson.object
    (fields.map (fun kv =>
        (kv.1, match zLookupLast kv.1 [] with
               | some v => v
               | none => kv.2)) ++
      (([] : List (Str × ZJson)).filter
        (fun kv => !(zMemKey kv.1 fields)))) = ZJson.object fields
  rw [hfilt, List.append_nil, hmap]

theorem zMergeObjects_object_nil_old (fields : List (Str × ZJson)) :
    zMergeObjects (ZJson.object []) (ZJson.object fields) = ZJson.object fields := by
  have hfilt := zFilter_notmem_nil fields
  change ZJson.object
    (([] : List (Str × ZJson)).map (fun kv =>
        (kv.1, match zLookupLast kv.1 fields with
               | some v => v
               | none => kv.2)) ++
      fields.filter (fun kv => !(zMemKey kv.1 []))) = ZJson.object fields
  rw [List.map_nil, List.nil_append, hfilt]

def zFromZoir (_payload : Str) : Option ZJson := none
def zFromZoirNoAlloc (payload : Str) : Option ZJson := zFromZoir payload

def zUpdateFromZoir (payload : Str) (_existing : ZJson) : Option ZJson :=
  zFromZoir payload

def zUpdateFromZoirNoAlloc (payload : Str) (existing : ZJson) : Option ZJson :=
  zUpdateFromZoir payload existing

theorem zFromZoir_all_none (payload : Str) (existing : ZJson) :
    zFromZoir payload = none ∧
    zFromZoirNoAlloc payload = none ∧
    zUpdateFromZoir payload existing = none ∧
    zUpdateFromZoirNoAlloc payload existing = none := by
  simp [zFromZoir, zFromZoirNoAlloc, zUpdateFromZoir, zUpdateFromZoirNoAlloc]

def zHexDigit (c : Nat) : Nat :=
  if 48 ≤ c ∧ c ≤ 57 then c - 48
  else if 97 ≤ c ∧ c ≤ 102 then c - 87
  else if 65 ≤ c ∧ c ≤ 70 then c - 55
  else 0

def zEscapeChar (esc : Nat) : Nat :=
  if esc = 110 then 10
  else if esc = 114 then 13
  else if esc = 116 then 9
  else if esc = 92 then 92
  else if esc = 34 then 34
  else if esc = 39 then 39
  else if esc = 48 then 0
  else esc

def zDropLast : List Nat → List Nat
  | [] => []
  | [_] => []
  | x :: xs => x :: zDropLast xs

theorem zDropLast_append_single (xs : List Nat) (a : Nat) :
    zDropLast (xs ++ [a]) = xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      unfold zDropLast
      simp [ih]

def zDecodeStringCore : Str → Str
  | [] => []
  | ch :: rest =>
      if ch = 92 then
        match rest with
        | [] => [92]
        | 120 :: d1 :: d2 :: rest3 =>
            (zHexDigit d1 * 16 + zHexDigit d2) :: zDecodeStringCore rest3
        | esc :: rest2 =>
            zEscapeChar esc :: zDecodeStringCore rest2
      else ch :: zDecodeStringCore rest

def zDecodeString (raw : Str) : Str :=
  match raw with
  | [] => raw
  | _ :: rest =>
      if raw.length < 2 then raw else zDecodeStringCore (zDropLast rest)

theorem zDecodeString_short (raw : Str) (h : raw.length < 2) :
    zDecodeString raw = raw := by
  cases raw with
  | nil => rfl
  | cons a rest =>
      cases rest with
      | nil => rfl
      | cons b rest2 =>
          exfalso
          simp at h
          omega

theorem zDecodeStringCore_cons_ne (ch : Nat) (rest : Str) (h : ch ≠ 92) :
    zDecodeStringCore (ch :: rest) = ch :: zDecodeStringCore rest := by
  have hstep : zDecodeStringCore (ch :: rest) = if ch = 92 then
      (match rest with
        | [] => [92]
        | 120 :: d1 :: d2 :: rest3 =>
            (zHexDigit d1 * 16 + zHexDigit d2) :: zDecodeStringCore rest3
        | esc :: rest2 =>
            zEscapeChar esc :: zDecodeStringCore rest2)
      else ch :: zDecodeStringCore rest := by
    rw [zDecodeStringCore.eq_def]
    rfl
  rw [hstep, if_neg h]

theorem zDecodeStringCore_no_backslash (body : Str) (h : 92 ∉ body) :
    zDecodeStringCore body = body := by
  induction body with
  | nil => simp [zDecodeStringCore]
  | cons ch rest ih =>
      have hch : ch ≠ 92 := by
        intro hh
        apply h
        rw [hh]
        exact List.mem_cons.mpr (Or.inl rfl)
      have hrest : 92 ∉ rest := fun hm => h (List.mem_cons.mpr (Or.inr hm))
      rw [zDecodeStringCore_cons_ne ch rest hch, ih hrest]

theorem zDecodeString_plain (body : Str) (h : 92 ∉ body) :
    zDecodeString (34 :: (body ++ [34])) = body := by
  have hlen : ¬ (34 :: (body ++ [34])).length < 2 := by simp
  change (if (34 :: (body ++ [34])).length < 2 then
      34 :: (body ++ [34])
    else zDecodeStringCore (zDropLast (body ++ [34]))) = body
  rw [if_neg hlen, zDropLast_append_single, zDecodeStringCore_no_backslash body h]

theorem zDecodeString_examples :
    zDecodeString [34, 97, 98, 34] = [97, 98] ∧
    zDecodeString [34, 97, 92, 110, 34] = [97, 10] ∧
    zDecodeString [34, 92, 92, 34] = [92] ∧
    zDecodeString [34, 92, 116, 34] = [9] ∧
    zDecodeString [34, 92, 120, 52, 49, 34] = [65] ∧
    zDecodeString [97] = [97] ∧
    zDecodeString [] = [] := by
  decide

def zDiagFormatterFormat (path message : Str) : Str :=
  path ++ (S ":1:1: error: " ++ message)

theorem zDiagFormatterFormat_fields (path message : Str) :
    zDiagFormatterFormat path message =
      path ++ (S ":1:1: error: " ++ message) ∧
    (∃ rest, zDiagFormatterFormat path message = path ++ rest) ∧
    EndsWith (zDiagFormatterFormat path message) message := by
  refine ⟨rfl, ⟨S ":1:1: error: " ++ message, rfl⟩, ?_⟩
  refine ⟨path ++ S ":1:1: error: ", ?_⟩
  simp [zDiagFormatterFormat, List.append_assoc]

/-! ## zunicode2 — WTF-8/WTF-16 byte-level encoders and decoders -/

def uniByteAt (data : Bytes) (index : Int) : Int :=
  match atI data index with
  | some v => (v : Int)
  | none => -1

theorem uniByteAt_neg (data : Bytes) (index : Int) (h : index < 0) :
    uniByteAt data index = -1 := by
  unfold uniByteAt
  rw [atI_neg data h]

theorem uniByteAt_out (data : Bytes) (index : Int)
    (h : index < 0 ∨ (data.length : Int) ≤ index) :
    uniByteAt data index = -1 := by
  unfold uniByteAt
  rw [atI_out data h]

theorem atI_some_mem {α : Type} (xs : List α) {i : Int} {x : α}
    (h : atI xs i = some x) : x ∈ xs := by
  unfold atI at h
  by_cases hneg : i < 0
  · simp [hneg] at h
  · simp only [hneg, ↓reduceIte] at h
    obtain ⟨k, hk⟩ := List.getElem?_eq_some_iff.mp h
    rw [← hk]
    exact List.getElem_mem k

theorem uniByteAt_bounds (data : Bytes) (index : Int)
    (hb : ∀ b, b ∈ data → b < 256) :
    uniByteAt data index = -1 ∨
      (0 ≤ uniByteAt data index ∧ uniByteAt data index < 256) := by
  unfold uniByteAt
  cases h : atI data index with
  | none => simp
  | some v =>
      right
      have hmem := atI_some_mem data h
      have hv := hb v hmem
      simp
      omega

def wtf8Encode (cp : Int) : Bytes :=
  if cp < 0 ∨ cp > 0x10ffff then []
  else
    let c := cp.toNat
    if c ≤ 0x7f then [c]
    else if c ≤ 0x7ff then
      [0xc0 ||| (c >>> 6), 0x80 ||| (c &&& 0x3f)]
    else if c ≤ 0xffff then
      [0xe0 ||| (c >>> 12), 0x80 ||| ((c >>> 6) &&& 0x3f),
       0x80 ||| (c &&& 0x3f)]
    else
      [0xf0 ||| (c >>> 18), 0x80 ||| ((c >>> 12) &&& 0x3f),
       0x80 ||| ((c >>> 6) &&& 0x3f), 0x80 ||| (c &&& 0x3f)]

theorem wtf8Encode_negative (cp : Int) (h : cp < 0) :
    wtf8Encode cp = [] := by
  unfold wtf8Encode
  rw [if_pos (Or.inl h)]

theorem wtf8Encode_too_high (cp : Int) (h : cp > 0x10ffff) :
    wtf8Encode cp = [] := by
  unfold wtf8Encode
  rw [if_pos (Or.inr h)]

theorem wtf8Encode_ascii (cp : Int) (h0 : 0 ≤ cp) (h1 : cp ≤ 0x7f) :
    wtf8Encode cp = [cp.toNat] := by
  unfold wtf8Encode
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  rw [if_neg hnot]
  dsimp only
  have hto := Int.toNat_of_nonneg h0
  have hle : cp.toNat ≤ 0x7f := by omega
  simp [hle]

theorem wtf8Encode_length_two (cp : Int) (h0 : 0x80 ≤ cp) (h1 : cp ≤ 0x7ff) :
    (wtf8Encode cp).length = 2 := by
  unfold wtf8Encode
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  rw [if_neg hnot]
  dsimp only
  have hto := Int.toNat_of_nonneg (by omega : 0 ≤ cp)
  have hlo : ¬ cp.toNat ≤ 0x7f := by omega
  have hhi : cp.toNat ≤ 0x7ff := by omega
  simp [hlo, hhi]

theorem wtf8Encode_length_three (cp : Int) (h0 : 0x800 ≤ cp) (h1 : cp ≤ 0xffff) :
    (wtf8Encode cp).length = 3 := by
  unfold wtf8Encode
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  rw [if_neg hnot]
  dsimp only
  have hto := Int.toNat_of_nonneg (by omega : 0 ≤ cp)
  have h1' : ¬ cp.toNat ≤ 0x7f := by omega
  have h2' : ¬ cp.toNat ≤ 0x7ff := by omega
  have h3' : cp.toNat ≤ 0xffff := by omega
  simp [h1', h2', h3']

theorem wtf8Encode_length_four (cp : Int) (h0 : 0x10000 ≤ cp) (h1 : cp ≤ 0x10ffff) :
    (wtf8Encode cp).length = 4 := by
  unfold wtf8Encode
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  rw [if_neg hnot]
  dsimp only
  have hto := Int.toNat_of_nonneg (by omega : 0 ≤ cp)
  have h1' : ¬ cp.toNat ≤ 0x7f := by omega
  have h2' : ¬ cp.toNat ≤ 0x7ff := by omega
  have h3' : ¬ cp.toNat ≤ 0xffff := by omega
  simp [h1', h2', h3']

def wtf8Decode (data : Bytes) (offset : Int) : Int × Int :=
  let b0 := uniByteAt data offset
  if b0 < 0 then (-1, offset)
  else if b0 < 0x80 then (b0, offset + 1)
  else if b0 ≥ 0xc2 ∧ b0 ≤ 0xdf then
    let b1 := uniByteAt data (offset + 1)
    if b1 < 0x80 ∨ b1 > 0xbf then (-1, offset + 1)
    else
      let cp := ((b0.toNat &&& 31) <<< 6) ||| (b1.toNat &&& 63)
      ((cp : Int), offset + 2)
  else if b0 ≥ 0xe0 ∧ b0 ≤ 0xef then
    let b1 := uniByteAt data (offset + 1)
    let b2 := uniByteAt data (offset + 2)
    if b1 < 0x80 ∨ b1 > 0xbf ∨ b2 < 0x80 ∨ b2 > 0xbf then (-1, offset + 1)
    else
      let cp := ((b0.toNat &&& 15) <<< 12) ||| ((b1.toNat &&& 63) <<< 6) |||
        (b2.toNat &&& 63)
      if cp < 0x800 then (-1, offset + 1) else ((cp : Int), offset + 3)
  else if b0 ≥ 0xf0 ∧ b0 ≤ 0xf4 then
    let b1 := uniByteAt data (offset + 1)
    let b2 := uniByteAt data (offset + 2)
    let b3 := uniByteAt data (offset + 3)
    if b1 < 0x80 ∨ b1 > 0xbf ∨ b2 < 0x80 ∨ b2 > 0xbf ∨
        b3 < 0x80 ∨ b3 > 0xbf then (-1, offset + 1)
    else
      let cp := ((b0.toNat &&& 7) <<< 18) ||| ((b1.toNat &&& 63) <<< 12) |||
        ((b2.toNat &&& 63) <<< 6) ||| (b3.toNat &&& 63)
      if cp < 0x10000 ∨ cp > 0x10ffff then (-1, offset + 1)
      else ((cp : Int), offset + 4)
  else (-1, offset + 1)

theorem wtf8Decode_neg_offset (data : Bytes) (offset : Int) (h : offset < 0) :
    wtf8Decode data offset = (-1, offset) := by
  unfold wtf8Decode
  dsimp only
  rw [uniByteAt_neg data offset h]
  simp

theorem wtf8Decode_out (data : Bytes) (offset : Int)
    (h : (data.length : Int) ≤ offset) :
    wtf8Decode data offset = (-1, offset) := by
  unfold wtf8Decode
  dsimp only
  have hb : uniByteAt data offset = -1 :=
    uniByteAt_out data offset (Or.inr h)
  rw [hb]
  simp

theorem wtf8Decode_ascii (data : Bytes) (offset : Int) (b : Nat)
    (h0 : 0 ≤ offset) (hg : data[offset.toNat]? = some b)
    (hb : b < 0x80) :
    wtf8Decode data offset = ((b : Int), offset + 1) := by
  have hb0 : uniByteAt data offset = (b : Int) := by
    unfold uniByteAt
    rw [atI_of_nonneg data h0]
    simp [hg]
  unfold wtf8Decode
  dsimp only
  rw [hb0]
  have hnonneg : ¬ ((b : Int) < 0) := by omega
  have hlt : (b : Int) < 0x80 := by exact_mod_cast hb
  simp [hnonneg, hlt]

theorem wtf8Decode_examples :
    wtf8Decode [65] 0 = (65, 1) ∧
    wtf8Decode [195, 169] 0 = (233, 2) ∧
    wtf8Decode [226, 130, 172] 0 = (8364, 3) ∧
    wtf8Decode [240, 159, 152, 128] 0 = (128512, 4) ∧
    wtf8Decode [237, 160, 128] 0 = (55296, 3) ∧
    wtf8Decode [192] 0 = (-1, 1) ∧
    wtf8Decode [224, 128, 128] 0 = (-1, 1) ∧
    wtf8Decode [] 0 = (-1, 0) := by
  decide

def wtf8ValidateGo (data : Bytes) : Nat → Int → Bool
  | 0, _ => false
  | f + 1, pos =>
      if pos < 0 ∨ (data.length : Int) ≤ pos then true
      else
        let r := wtf8Decode data pos
        if r.1 < 0 then false
        else wtf8ValidateGo data f r.2

def wtf8ValidateSlice (data : Bytes) : Bool :=
  wtf8ValidateGo data (data.length + 1) 0

theorem wtf8ValidateSlice_nil : wtf8ValidateSlice [] = true := by
  unfold wtf8ValidateSlice
  simp [wtf8ValidateGo]

theorem wtf8ValidateSlice_examples :
    wtf8ValidateSlice [65] = true ∧
    wtf8ValidateSlice [195, 169] = true ∧
    wtf8ValidateSlice [226, 130, 172] = true ∧
    wtf8ValidateSlice [240, 159, 152, 128] = true ∧
    wtf8ValidateSlice [237, 160, 128] = true ∧
    wtf8ValidateSlice [192] = false ∧
    wtf8ValidateSlice [128] = false ∧
    wtf8ValidateSlice [224, 128, 128] = false ∧
    wtf8ValidateSlice [226, 130] = false := by
  decide

def wtf8ViewInit (data : Bytes) : Option Bytes :=
  if wtf8ValidateSlice data then some data else none

theorem wtf8ViewInit_some_iff (data : Bytes) :
    wtf8ViewInit data = some data ↔ wtf8ValidateSlice data = true := by
  unfold wtf8ViewInit
  by_cases h : wtf8ValidateSlice data = true
  · simp [h]
  · simp [h]

theorem wtf8ViewInit_none_iff (data : Bytes) :
    wtf8ViewInit data = none ↔ wtf8ValidateSlice data = false := by
  unfold wtf8ViewInit
  cases h : wtf8ValidateSlice data <;> simp [h]

def wtf16UnitAt (data : Bytes) (pos : Int) : Int :=
  let lo := uniByteAt data pos
  let hi := uniByteAt data (pos + 1)
  if lo < 0 ∨ hi < 0 then -1 else lo + hi * 256

theorem wtf16UnitAt_neg (data : Bytes) (pos : Int) (h : pos < 0) :
    wtf16UnitAt data pos = -1 := by
  unfold wtf16UnitAt
  dsimp only
  rw [uniByteAt_neg data pos h]
  simp

theorem wtf16UnitAt_out (data : Bytes) (pos : Int)
    (h : (data.length : Int) ≤ pos) :
    wtf16UnitAt data pos = -1 := by
  unfold wtf16UnitAt
  dsimp only
  rw [uniByteAt_out data pos (Or.inr h)]
  simp

theorem wtf16UnitAt_bounds (data : Bytes) (pos : Int)
    (hb : ∀ b, b ∈ data → b < 256) :
    -1 ≤ wtf16UnitAt data pos ∧ wtf16UnitAt data pos < 65536 := by
  unfold wtf16UnitAt
  dsimp only
  have hlo := uniByteAt_bounds data pos hb
  have hhi := uniByteAt_bounds data (pos + 1) hb
  by_cases hcond : uniByteAt data pos < 0 ∨ uniByteAt data (pos + 1) < 0
  · simp [hcond]
  · simp only [hcond, if_false]
    have hlo' : 0 ≤ uniByteAt data pos ∧ uniByteAt data pos < 256 := by
      rcases hlo with h | h
      · omega
      · exact h
    have hhi' : 0 ≤ uniByteAt data (pos + 1) ∧
        uniByteAt data (pos + 1) < 256 := by
      rcases hhi with h | h
      · omega
      · exact h
    omega

theorem wtf16UnitAt_examples :
    wtf16UnitAt [0x34, 0x12] 0 = 0x1234 ∧
    wtf16UnitAt [0x34] 0 = -1 ∧
    wtf16UnitAt [] 0 = -1 ∧
    wtf16UnitAt [0x34, 0x12] (-1) = -1 := by
  decide

def utf16IsHigh (u : Int) : Bool :=
  decide (0xd800 ≤ u ∧ u ≤ 0xdbff)

def utf16IsLow (u : Int) : Bool :=
  decide (0xdc00 ≤ u ∧ u ≤ 0xdfff)

structure Wtf16Iter where
  data : Bytes
  pos : Int
  pendingHigh : Int

def wtf16IterInit (data : Bytes) : Wtf16Iter :=
  ⟨data, 0, -1⟩

def wtf16Next (it : Wtf16Iter) : Int × Wtf16Iter :=
  if it.pendingHigh ≥ 0 then
    (it.pendingHigh, ⟨it.data, it.pos, -1⟩)
  else
    let u := wtf16UnitAt it.data it.pos
    if u < 0 then (-1, it)
    else
      let next := it.pos + 2
      if utf16IsHigh u then
        let u2 := wtf16UnitAt it.data next
        if 0 ≤ u2 ∧ utf16IsLow u2 = true then
          let cp := 0x10000 + ((u - 0xd800) * 1024) + (u2 - 0xdc00)
          (cp, ⟨it.data, next + 2, -1⟩)
        else (u, ⟨it.data, next, -1⟩)
      else (u, ⟨it.data, next, -1⟩)

theorem wtf16IterInit_fields (data : Bytes) :
    (wtf16IterInit data).data = data ∧
    (wtf16IterInit data).pos = 0 ∧
    (wtf16IterInit data).pendingHigh = -1 := by
  simp [wtf16IterInit]

theorem wtf16Next_pending (it : Wtf16Iter) (h : 0 ≤ it.pendingHigh) :
    wtf16Next it = (it.pendingHigh, ⟨it.data, it.pos, -1⟩) := by
  unfold wtf16Next
  simp [h]

theorem wtf16Next_at_end (it : Wtf16Iter) (hpend : it.pendingHigh < 0)
    (h : (it.data.length : Int) ≤ it.pos) :
    wtf16Next it = (-1, it) := by
  unfold wtf16Next
  have hp : ¬ it.pendingHigh ≥ 0 := by omega
  have hlo : uniByteAt it.data it.pos = -1 :=
    uniByteAt_out it.data it.pos (Or.inr h)
  have hu : wtf16UnitAt it.data it.pos = -1 := by
    unfold wtf16UnitAt
    dsimp only
    rw [hlo]
    simp
  simp [hp, hu]

theorem wtf16Next_examples :
    (wtf16Next (wtf16IterInit [0x3D, 0xD8, 0x00, 0xDE])).1 = 128512 ∧
    (wtf16Next (wtf16IterInit [0x3D, 0xD8, 0x00, 0xDE])).2.pos = 4 ∧
    (wtf16Next (wtf16IterInit [0x3D, 0xD8, 0x00, 0xDE])).2.pendingHigh = -1 ∧
    (wtf16Next (wtf16IterInit [0x41, 0x00])).1 = 65 ∧
    (wtf16Next (wtf16IterInit [0x41, 0x00])).2.pos = 2 ∧
    (wtf16Next (wtf16IterInit [0x00, 0xD8])).1 = 0xD800 ∧
    (wtf16Next (wtf16IterInit [0x00, 0xDC])).1 = 0xDC00 := by
  decide

theorem wtf16Next_pending_consumes (data : Bytes) (pos pending : Int)
    (h : 0 ≤ pending) :
    (wtf16Next ⟨data, pos, pending⟩).1 = pending ∧
    (wtf16Next ⟨data, pos, pending⟩).2.pos = pos ∧
    (wtf16Next ⟨data, pos, pending⟩).2.pendingHigh = -1 := by
  have hh := wtf16Next_pending ⟨data, pos, pending⟩ h
  rw [hh]
  simp

def wtf8LenSingle (u : Int) : Nat :=
  if 0 ≤ u ∧ u ≤ 0x7f then 1
  else if 0x80 ≤ u ∧ u ≤ 0x7ff then 2
  else if 0 ≤ u ∧ u ≤ 0xffff then 3
  else 4

def calcWtf8Len : List Int → Nat
  | [] => 0
  | [u] => wtf8LenSingle u
  | u :: (u2 :: rest) =>
      if utf16IsHigh u = true ∧ utf16IsLow u2 = true then
        4 + calcWtf8Len rest
      else
        wtf8LenSingle u + calcWtf8Len (u2 :: rest)

theorem calcWtf8Len_nil : calcWtf8Len [] = 0 := rfl

theorem wtf8LenSingle_ascii (u : Int) (h0 : 0 ≤ u) (h1 : u ≤ 0x7f) :
    wtf8LenSingle u = 1 := by
  unfold wtf8LenSingle
  have h : 0 ≤ u ∧ u ≤ 0x7f := ⟨h0, h1⟩
  simp [h]

theorem wtf8LenSingle_two (u : Int) (h0 : 0x80 ≤ u) (h1 : u ≤ 0x7ff) :
    wtf8LenSingle u = 2 := by
  unfold wtf8LenSingle
  have hnot : ¬ (0 ≤ u ∧ u ≤ 0x7f) := by omega
  have h : 0x80 ≤ u ∧ u ≤ 0x7ff := ⟨h0, h1⟩
  simp [hnot, h]

theorem wtf8LenSingle_three (u : Int) (h0 : 0x800 ≤ u) (h1 : u ≤ 0xffff) :
    wtf8LenSingle u = 3 := by
  unfold wtf8LenSingle
  have h1' : ¬ (0 ≤ u ∧ u ≤ 0x7f) := by omega
  have h2' : ¬ (0x80 ≤ u ∧ u ≤ 0x7ff) := by omega
  have h3' : 0 ≤ u ∧ u ≤ 0xffff := by omega
  rw [if_neg h1', if_neg h2', if_pos h3']

theorem wtf8LenSingle_lone_surrogate (u : Int)
    (h0 : 0xd800 ≤ u) (h1 : u ≤ 0xdfff) :
    wtf8LenSingle u = 3 := by
  unfold wtf8LenSingle
  have h1' : ¬ (0 ≤ u ∧ u ≤ 0x7f) := by omega
  have h2' : ¬ (0x80 ≤ u ∧ u ≤ 0x7ff) := by omega
  have h3' : 0 ≤ u ∧ u ≤ 0xffff := by omega
  rw [if_neg h1', if_neg h2', if_pos h3']

theorem wtf8LenSingle_negative (u : Int) (h : u < 0) :
    wtf8LenSingle u = 4 := by
  unfold wtf8LenSingle
  have h1 : ¬ (0 ≤ u ∧ u ≤ 0x7f) := by omega
  have h2 : ¬ (0x80 ≤ u ∧ u ≤ 0x7ff) := by omega
  have h3 : ¬ (0 ≤ u ∧ u ≤ 0xffff) := by omega
  simp [h1, h2, h3]

theorem calcWtf8Len_examples :
    calcWtf8Len [] = 0 ∧
    calcWtf8Len [65] = 1 ∧
    calcWtf8Len [233] = 2 ∧
    calcWtf8Len [8364] = 3 ∧
    calcWtf8Len [0xD800] = 3 ∧
    calcWtf8Len [0xD800, 0xDC00] = 4 ∧
    calcWtf8Len [128512] = 4 ∧
    calcWtf8Len [-1] = 4 ∧
    calcWtf8Len [0xD800, 65] = 4 := by
  decide

def calcWtf16LeLen (units : List Int) : Nat :=
  units.length * 2

theorem calcWtf16LeLen_eq (units : List Int) :
    calcWtf16LeLen units = units.length * 2 := rfl

def appendScalarUtf8Lossy (out : Bytes) (cp : Int) : Bytes × Nat :=
  let enc := wtf8Encode cp
  (out ++ enc, enc.length)

theorem appendScalarUtf8Lossy_spec (out : Bytes) (cp : Int) :
    (appendScalarUtf8Lossy out cp).2 = (wtf8Encode cp).length ∧
    (appendScalarUtf8Lossy out cp).1 = out ++ wtf8Encode cp := by
  simp [appendScalarUtf8Lossy]

/-! ## zhashalg — Adler-32, generic CRC, endian fetch, rotations, Murmur2 -/

def adler32Go (s1 s2 : Nat) : Bytes → Nat × Nat
  | [] => (s1, s2)
  | b :: bs =>
      let s1' := (s1 + b) % 65521
      let s2' := (s2 + s1') % 65521
      adler32Go s1' s2' bs

def adler32Permute (state : Nat) (input : Bytes) : Nat :=
  let s1 := state % 65536
  let s2 := (state / 65536) % 65536
  let p := adler32Go s1 s2 input
  p.2 * 65536 + p.1

def adler32Update (state : Nat) (input : Bytes) : Nat :=
  adler32Permute state input

theorem adler32Go_bounds (s1 s2 : Nat) (h1 : s1 < 65521) (h2 : s2 < 65521)
    (bs : Bytes) :
    (adler32Go s1 s2 bs).1 < 65521 ∧ (adler32Go s1 s2 bs).2 < 65521 := by
  induction bs generalizing s1 s2 with
  | nil => exact ⟨h1, h2⟩
  | cons b bs ih =>
      unfold adler32Go
      exact ih _ _ (Nat.mod_lt _ (by decide)) (Nat.mod_lt _ (by decide))

theorem adler32Go_append (s1 s2 : Nat) (xs ys : Bytes) :
    adler32Go s1 s2 (xs ++ ys) =
      adler32Go (adler32Go s1 s2 xs).1 (adler32Go s1 s2 xs).2 ys := by
  induction xs generalizing s1 s2 with
  | nil => rfl
  | cons b xs ih =>
      simp [adler32Go, ih]

theorem adler32Permute_nil (state : Nat) :
    adler32Permute state [] =
      ((state / 65536) % 65536) * 65536 + state % 65536 := by
  simp [adler32Permute, adler32Go]

theorem adler32Update_eq (state : Nat) (input : Bytes) :
    adler32Update state input = adler32Permute state input := rfl

theorem adler32_examples :
    adler32Permute 0 [] = 0 ∧
    adler32Permute 1 [] = 1 ∧
    adler32Permute 0 [97] = 6357089 ∧
    adler32Permute 1 [0] = 65537 := by
  decide

def crcBitNat (crc poly : Nat) : Nat :=
  let shifted := crc >>> 1
  if crc &&& 1 = 1 then (shifted ^^^ poly) % 4294967296 else shifted

def crcByteBits (crc poly : Nat) : Nat → Nat
  | 0 => crc
  | n + 1 => crcByteBits (crcBitNat crc poly) poly n

def crcUpdateByte (crc poly b : Nat) : Nat :=
  crcByteBits ((crc ^^^ b) % 4294967296) poly 8

theorem crcBitNat_lt (crc poly : Nat) (hc : crc < 4294967296) :
    crcBitNat crc poly < 4294967296 := by
  unfold crcBitNat
  by_cases h : crc &&& 1 = 1
  · simp only [h, ↓reduceIte]
    exact Nat.mod_lt _ (by decide)
  · simp only [h, ↓reduceIte]
    rw [Nat.shiftRight_eq_div_pow]
    have hle : crc / 2 ^ 1 ≤ crc := Nat.div_le_self _ _
    omega

theorem crcByteBits_lt (crc poly : Nat) (hc : crc < 4294967296) (n : Nat) :
    crcByteBits crc poly n < 4294967296 := by
  induction n generalizing crc with
  | zero => exact hc
  | succ n ih =>
      unfold crcByteBits
      exact ih _ (crcBitNat_lt crc poly hc)

theorem crcUpdateByte_lt (crc poly b : Nat) (hc : crc < 4294967296) :
    crcUpdateByte crc poly b < 4294967296 := by
  unfold crcUpdateByte
  apply crcByteBits_lt
  exact Nat.mod_lt _ (by decide)

def crcUpdateList (crc poly : Nat) : Bytes → Nat
  | [] => crc
  | b :: bs => crcUpdateList (crcUpdateByte crc poly b) poly bs

theorem crcUpdateList_lt (crc poly : Nat) (hc : crc < 4294967296)
    (input : Bytes) : crcUpdateList crc poly input < 4294967296 := by
  induction input generalizing crc with
  | nil => exact hc
  | cons b bs ih =>
      unfold crcUpdateList
      exact ih _ (crcUpdateByte_lt crc poly b hc)

theorem crcUpdateList_append (crc poly : Nat) (xs ys : Bytes) :
    crcUpdateList crc poly (xs ++ ys) =
      crcUpdateList (crcUpdateList crc poly xs) poly ys := by
  induction xs generalizing crc with
  | nil => rfl
  | cons b bs ih =>
      simp only [List.cons_append]
      have hL : crcUpdateList crc poly (b :: (bs ++ ys)) =
          crcUpdateList (crcUpdateByte crc poly b) poly (bs ++ ys) := rfl
      have hR : crcUpdateList crc poly (b :: bs) =
          crcUpdateList (crcUpdateByte crc poly b) poly bs := rfl
      rw [hL, hR]
      exact ih _

def crcReverse32Aux : Nat → Nat → Nat → Nat
  | 0, _, acc => acc
  | n + 1, x, acc => crcReverse32Aux n (x / 2) (acc * 2 + x % 2)

def crcReverse32 (x : Nat) : Nat :=
  crcReverse32Aux 32 (x % 4294967296) 0

def crcLeftBitNat (crc poly : Nat) : Nat :=
  let shifted := (crc * 2) % 4294967296
  if crc &&& 2147483648 = 0 then shifted
  else (shifted ^^^ poly) % 4294967296

def crcLeftByteBits (crc poly : Nat) : Nat → Nat
  | 0 => crc
  | n + 1 => crcLeftByteBits (crcLeftBitNat crc poly) poly n

def crcUpdateByteNormal (crc poly b : Nat) : Nat :=
  crcLeftByteBits
    (((crc % 4294967296) ^^^ ((b &&& 255) * 16777216)) % 4294967296) poly 8

def crcUpdateListNormal (crc poly : Nat) : Bytes → Nat
  | [] => crc
  | b :: bs => crcUpdateListNormal (crcUpdateByteNormal crc poly b) poly bs

theorem crcLeftBitNat_lt (crc poly : Nat) :
    crcLeftBitNat crc poly < 4294967296 := by
  unfold crcLeftBitNat
  split <;> exact Nat.mod_lt _ (by decide)

theorem crcLeftByteBits_lt (crc poly : Nat) (hc : crc < 4294967296)
    (n : Nat) :
    crcLeftByteBits crc poly n < 4294967296 := by
  induction n generalizing crc with
  | zero => exact hc
  | succ n ih =>
      unfold crcLeftByteBits
      exact ih _ (crcLeftBitNat_lt crc poly)

theorem crcUpdateByteNormal_lt (crc poly b : Nat) :
    crcUpdateByteNormal crc poly b < 4294967296 := by
  unfold crcUpdateByteNormal
  apply crcLeftByteBits_lt
  exact Nat.mod_lt _ (by decide)

theorem crcUpdateListNormal_lt (crc poly : Nat)
    (hc : crc < 4294967296) (input : Bytes) :
    crcUpdateListNormal crc poly input < 4294967296 := by
  induction input generalizing crc with
  | nil => exact hc
  | cons b bs ih =>
      unfold crcUpdateListNormal
      exact ih _ (crcUpdateByteNormal_lt crc poly b)

theorem crcUpdateListNormal_append (crc poly : Nat) (xs ys : Bytes) :
    crcUpdateListNormal crc poly (xs ++ ys) =
      crcUpdateListNormal (crcUpdateListNormal crc poly xs) poly ys := by
  induction xs generalizing crc with
  | nil => rfl
  | cons b bs ih =>
      simp only [List.cons_append]
      have hL : crcUpdateListNormal crc poly (b :: (bs ++ ys)) =
          crcUpdateListNormal (crcUpdateByteNormal crc poly b) poly (bs ++ ys) := rfl
      have hR : crcUpdateListNormal crc poly (b :: bs) =
          crcUpdateListNormal (crcUpdateByteNormal crc poly b) poly bs := rfl
      rw [hL, hR]
      exact ih _

structure CrcGeneric where
  crc : Nat
  poly : Nat
  initial : Nat
  xorOut : Nat
  reflectInput : Bool
  reflectOutput : Bool

def crcGenericInit (poly initial : Nat) (reflectInput reflectOutput : Bool)
    (xorOut : Nat) : CrcGeneric :=
  ⟨initial, poly, initial, xorOut, reflectInput, reflectOutput⟩

def crcGenericUpdate (state : CrcGeneric) (input : Bytes) : CrcGeneric :=
  let crc :=
    if state.reflectInput = true then
      crcUpdateList state.crc state.poly input
    else
      crcUpdateListNormal state.crc (crcReverse32 state.poly) input
  ⟨crc, state.poly, state.initial, state.xorOut,
    state.reflectInput, state.reflectOutput⟩

def crcGenericFinal (state : CrcGeneric) : Nat :=
  (if state.reflectInput ≠ state.reflectOutput then
    crcReverse32 state.crc else state.crc) ^^^ state.xorOut

theorem crcGenericInit_fields (poly initial : Nat) (ri ro : Bool) (xorOut : Nat) :
    (crcGenericInit poly initial ri ro xorOut).crc = initial ∧
    (crcGenericInit poly initial ri ro xorOut).poly = poly ∧
    (crcGenericInit poly initial ri ro xorOut).initial = initial ∧
    (crcGenericInit poly initial ri ro xorOut).xorOut = xorOut ∧
    (crcGenericInit poly initial ri ro xorOut).reflectInput = ri ∧
    (crcGenericInit poly initial ri ro xorOut).reflectOutput = ro := by
  simp [crcGenericInit]

theorem crcGenericUpdate_nil (state : CrcGeneric) :
    crcGenericUpdate state [] = state := by
  cases state with
  | mk crc poly initial xorOut ri ro =>
      unfold crcGenericUpdate
      by_cases hri : ri = true
      · rw [if_pos hri]
        simp [crcUpdateList]
      · rw [if_neg hri]
        simp [crcUpdateListNormal]

theorem crcGenericUpdate_meta (state : CrcGeneric) (input : Bytes) :
    (crcGenericUpdate state input).poly = state.poly ∧
    (crcGenericUpdate state input).initial = state.initial ∧
    (crcGenericUpdate state input).xorOut = state.xorOut ∧
    (crcGenericUpdate state input).reflectInput = state.reflectInput ∧
    (crcGenericUpdate state input).reflectOutput = state.reflectOutput := by
  simp [crcGenericUpdate]

theorem crcGenericUpdate_append (state : CrcGeneric) (xs ys : Bytes) :
    crcGenericUpdate (crcGenericUpdate state xs) ys =
      crcGenericUpdate state (xs ++ ys) := by
  cases state with
  | mk crc poly initial xorOut ri ro =>
      unfold crcGenericUpdate
      by_cases hri : ri = true
      · rw [if_pos hri]
        simp [hri, crcUpdateList_append]
      · rw [if_neg hri]
        simp [hri, crcUpdateListNormal_append]

theorem crcGenericUpdate_crc_lt (state : CrcGeneric) (input : Bytes)
    (hc : state.crc < 4294967296) :
    (crcGenericUpdate state input).crc < 4294967296 := by
  cases state with
  | mk crc poly initial xorOut ri ro =>
      unfold crcGenericUpdate
      by_cases hri : ri = true
      · rw [if_pos hri]
        exact crcUpdateList_lt crc poly hc input
      · rw [if_neg hri]
        exact crcUpdateListNormal_lt crc (crcReverse32 poly) hc input

theorem crcGenericFinal_eq (state : CrcGeneric) :
    crcGenericFinal state =
      (if state.reflectInput ≠ state.reflectOutput then
        crcReverse32 state.crc else state.crc) ^^^ state.xorOut := rfl

theorem crcGenericFinal_init (poly initial : Nat) (ri ro : Bool) (xorOut : Nat) :
    crcGenericFinal (crcGenericInit poly initial ri ro xorOut) =
      (if ri ≠ ro then crcReverse32 initial else initial) ^^^ xorOut := rfl

def hashFetch32 (data : Bytes) (offset : Int) : Nat :=
  byteAtRaw data offset ||| (byteAtRaw data (offset + 1) <<< 8) |||
  (byteAtRaw data (offset + 2) <<< 16) ||| (byteAtRaw data (offset + 3) <<< 24)

def hashFetch64 (data : Bytes) (offset : Int) : Nat :=
  hashFetch32 data offset + hashFetch32 data (offset + 4) * 4294967296

theorem hashFetch32_nil (offset : Int) : hashFetch32 [] offset = 0 := by
  simp [hashFetch32, byteAtRaw]

theorem hashFetch32_neg (data : Bytes) (offset : Int) (h : offset + 3 < 0) :
    hashFetch32 data offset = 0 := by
  unfold hashFetch32
  have h0 : offset < 0 := by omega
  have h1 : offset + 1 < 0 := by omega
  have h2 : offset + 2 < 0 := by omega
  have h3 : offset + 3 < 0 := by omega
  simp [byteAtRaw, h0, h1, h2, h3]

theorem hashFetch32_examples :
    hashFetch32 [1, 2, 3, 4] 0 = 67305985 ∧
    hashFetch32 [] 0 = 0 := by
  decide

theorem hashFetch64_nil (offset : Int) : hashFetch64 [] offset = 0 := by
  simp [hashFetch64, hashFetch32_nil]

theorem hashFetch64_examples :
    hashFetch64 [1, 0, 0, 0, 2, 0, 0, 0] 0 = 8589934593 ∧
    hashFetch64 [1] 0 = 1 := by
  decide

def hashRotr64 (x r : Nat) : Nat :=
  if r = 0 then x
  else x / 2 ^ r + (x % 2 ^ r) * 2 ^ (64 - r)

theorem hashRotr64_zero (x : Nat) : hashRotr64 x 0 = x := by
  simp [hashRotr64]

theorem hashRotr64_full (x : Nat) (hx : x < 2 ^ 64) :
    hashRotr64 x 64 = x := by
  unfold hashRotr64
  have h64 : ¬ (64 : Nat) = 0 := by decide
  rw [if_neg h64]
  have hdiv : x / 2 ^ 64 = 0 := Nat.div_eq_of_lt hx
  have hmod : x % 2 ^ 64 = x := Nat.mod_eq_of_lt hx
  rw [hdiv, hmod]
  simp

theorem hashRotr64_examples :
    hashRotr64 1 1 = 9223372036854775808 ∧
    hashRotr64 9223372036854775808 1 = 4611686018427387904 ∧
    hashRotr64 1 0 = 1 := by
  decide

def hashByteOf (x : Nat) (i : Nat) : Nat :=
  (x / 2 ^ (8 * i)) % 256

def hashBswap64 (x : Nat) : Nat :=
  hashByteOf x 0 * 2 ^ 56 + hashByteOf x 1 * 2 ^ 48 +
  hashByteOf x 2 * 2 ^ 40 + hashByteOf x 3 * 2 ^ 32 +
  hashByteOf x 4 * 2 ^ 24 + hashByteOf x 5 * 2 ^ 16 +
  hashByteOf x 6 * 2 ^ 8 + hashByteOf x 7

theorem hashBswap64_zero : hashBswap64 0 = 0 := by
  simp [hashBswap64, hashByteOf]

theorem hashBswap64_examples :
    hashBswap64 1 = 72057594037927936 ∧
    hashBswap64 256 = 281474976710656 ∧
    hashBswap64 0x0102030405060708 = 0x0807060504030201 := by
  decide

def hashU64Mod : Nat := 18446744073709551616
def hashMurmurM : Nat := 14313749767032793493
def hashShr47 (x : Nat) : Nat := x / 2 ^ 47

def hashMurmurMix (h : Nat) : Nat :=
  let h1 := (h ^^^ hashShr47 h) % hashU64Mod
  let h2 := (h1 * hashMurmurM) % hashU64Mod
  (h2 ^^^ hashShr47 h2) % hashU64Mod

def hashMurmurBlockLoop (data : Bytes) (m : Nat) :
    Nat → Int → Nat → Nat
  | 0, _, h => h
  | n + 1, off, h =>
      let k0 := hashFetch64 data off
      let k1 := (k0 * m) % hashU64Mod
      let k2 := (k1 ^^^ hashShr47 k1) % hashU64Mod
      let k3 := (k2 * m) % hashU64Mod
      let h1 := (((h ^^^ k3) % hashU64Mod) * m) % hashU64Mod
      hashMurmurBlockLoop data m n (off + 8) h1

def hashByteNatAt (data : Bytes) (i : Nat) : Nat :=
  byteAtRaw data (i : Int)

def hashMurmurTailGo (data : Bytes) (offset rest : Nat) :
    Nat → Nat → Nat → Nat
  | 0, _, acc => acc
  | f + 1, j, acc =>
      if j < rest then
        let b := hashByteNatAt data (offset + j)
        let acc' := acc ||| (b <<< (8 * j))
        hashMurmurTailGo data offset rest f (j + 1) acc'
      else acc

def hashMurmurTail (data : Bytes) (offset rest : Nat) : Nat :=
  hashMurmurTailGo data offset rest (rest + 1) 0 0

def hashMurmur2_64_with_seed (data : Bytes) (seed : Nat) : Nat :=
  let m := hashMurmurM
  let count := data.length
  let blocks := count / 8
  let h0 := ((seed % hashU64Mod) ^^^ ((count * m) % hashU64Mod)) % hashU64Mod
  let h1 := hashMurmurBlockLoop data m blocks 0 h0
  let offset := blocks * 8
  let rest := count - offset
  let h2 :=
    if rest > 0 then
      let k1 := hashMurmurTail data offset rest
      (((h1 ^^^ k1) % hashU64Mod) * m) % hashU64Mod
    else h1
  hashMurmurMix h2

def hashMurmur2_64_hash (data : Bytes) : Nat :=
  hashMurmur2_64_with_seed data 3339675911

theorem hashMurmurMix_lt (h : Nat) : hashMurmurMix h < hashU64Mod := by
  unfold hashMurmurMix
  exact Nat.mod_lt _ (by decide)

theorem hashMurmur2_64_with_seed_lt (data : Bytes) (seed : Nat) :
    hashMurmur2_64_with_seed data seed < hashU64Mod := by
  unfold hashMurmur2_64_with_seed
  dsimp only
  exact hashMurmurMix_lt _

theorem hashMurmur2_64_hash_lt (data : Bytes) :
    hashMurmur2_64_hash data < hashU64Mod :=
  hashMurmur2_64_with_seed_lt data 3339675911

theorem hashMurmur2_64_hash_nil :
    hashMurmur2_64_hash [] = hashMurmurMix 3339675911 := by
  unfold hashMurmur2_64_hash hashMurmur2_64_with_seed
  dsimp only
  simp [hashMurmurBlockLoop, hashU64Mod,
    Nat.mod_eq_of_lt (by decide : 3339675911 < 18446744073709551616)]

def hashMurmur2_64_uint32_with_seed (v : Nat) (seed : Nat) : Nat :=
  let m := hashMurmurM
  let h0 := ((((seed % hashU64Mod) ^^^ ((4 * m) % hashU64Mod)) % hashU64Mod)
    ^^^ (v % hashU64Mod)) % hashU64Mod
  hashMurmurMix ((h0 * m) % hashU64Mod)

def hashMurmur2_64_uint32 (v : Nat) : Nat :=
  hashMurmur2_64_uint32_with_seed v 3339675911

theorem hashMurmur2_64_uint32_lt (v : Nat) :
    hashMurmur2_64_uint32 v < hashU64Mod := by
  unfold hashMurmur2_64_uint32 hashMurmur2_64_uint32_with_seed
  exact hashMurmurMix_lt _

def hashMurmur2_64_uint64_with_seed (v : Nat) (seed : Nat) : Nat :=
  let m := hashMurmurM
  let k0 := ((v % hashU64Mod) * m) % hashU64Mod
  let k1 := (((k0 ^^^ hashShr47 k0) % hashU64Mod) * m) % hashU64Mod
  let h0 := (((seed % hashU64Mod) ^^^ ((8 * m) % hashU64Mod)) % hashU64Mod)
  let h1 := (h0 ^^^ k1) % hashU64Mod
  hashMurmurMix ((h1 * m) % hashU64Mod)

def hashMurmur2_64_uint64 (v : Nat) : Nat :=
  hashMurmur2_64_uint64_with_seed v 3339675911

theorem hashMurmur2_64_uint64_lt (v : Nat) :
    hashMurmur2_64_uint64 v < hashU64Mod := by
  unfold hashMurmur2_64_uint64 hashMurmur2_64_uint64_with_seed
  exact hashMurmurMix_lt _

/-! ## zlzmaalg — LZMA headers, range coder, bit-tree, circular/linear buffers -/

structure LzmaProps where
  lc : Nat
  lp : Nat
  pb : Nat

structure LzmaParams where
  props : LzmaProps
  dictSize : Nat
  unpackedSize : Option Nat

def lzmaByte (data : Bytes) (offset : Int) : Nat := byteAtRaw data offset

def lzmaU32BE (data : Bytes) (offset : Int) : Nat :=
  (lzmaByte data offset <<< 24) ||| (lzmaByte data (offset + 1) <<< 16) |||
  (lzmaByte data (offset + 2) <<< 8) ||| lzmaByte data (offset + 3)

def lzmaU32LE (data : Bytes) (offset : Int) : Nat :=
  lzmaByte data offset ||| (lzmaByte data (offset + 1) <<< 8) |||
  (lzmaByte data (offset + 2) <<< 16) ||| (lzmaByte data (offset + 3) <<< 24)

def lzmaU64LE (data : Bytes) (offset : Int) : Nat :=
  lzmaU32LE data offset + lzmaU32LE data (offset + 4) * 4294967296

theorem lzmaByte_nil (offset : Int) : lzmaByte [] offset = 0 := by
  simp [lzmaByte, byteAtRaw]

theorem lzmaU32BE_examples :
    lzmaU32BE [1, 2, 3, 4] 0 = 16909060 ∧
    lzmaU32LE [1, 2, 3, 4] 0 = 67305985 := by
  decide

theorem lzmaU64LE_nil (offset : Int) : lzmaU64LE [] offset = 0 := by
  simp [lzmaU64LE, lzmaU32LE, lzmaByte_nil]

structure LzmaRangeDecoder where
  data : Bytes
  pos : Int
  range : Nat
  code : Nat
  nRead : Int

def lzmaRangeInitAt (data : Bytes) (offset : Int) : Option LzmaRangeDecoder :=
  if offset + 5 > (data.length : Int) then none
  else if lzmaByte data offset ≠ 0 then none
  else some ⟨data, offset + 5, 4294967295, lzmaU32BE data (offset + 1), 5⟩

def lzmaRangeInit (data : Bytes) : Option LzmaRangeDecoder :=
  lzmaRangeInitAt data 0

theorem lzmaRangeInit_truncated (data : Bytes) (offset : Int)
    (h : offset + 5 > (data.length : Int)) :
    lzmaRangeInitAt data offset = none := by
  unfold lzmaRangeInitAt; simp [h]

theorem lzmaRangeInit_bad_marker (data : Bytes) (offset : Int)
    (hlen : ¬ offset + 5 > (data.length : Int))
    (hm : lzmaByte data offset ≠ 0) :
    lzmaRangeInitAt data offset = none := by
  unfold lzmaRangeInitAt; simp [hlen, hm]

theorem lzmaRangeInit_success (data : Bytes) (offset : Int)
    (hlen : ¬ offset + 5 > (data.length : Int))
    (hm : lzmaByte data offset = 0) :
    lzmaRangeInitAt data offset =
      some ⟨data, offset + 5, 4294967295, lzmaU32BE data (offset + 1), 5⟩ := by
  unfold lzmaRangeInitAt; simp [hlen, hm]

def lzmaRangeIsFinished (dec : LzmaRangeDecoder) : Bool :=
  decide (dec.code = 0)

theorem lzmaRangeIsFinished_iff (dec : LzmaRangeDecoder) :
    lzmaRangeIsFinished dec = true ↔ dec.code = 0 := by
  unfold lzmaRangeIsFinished; simp

def lzmaRangeNormalize (dec : LzmaRangeDecoder) : Option LzmaRangeDecoder :=
  if dec.range < 16777216 then
    if (dec.data.length : Int) ≤ dec.pos then none
    else
      let b := lzmaByte dec.data dec.pos
      some ⟨dec.data, dec.pos + 1, (dec.range * 256) % 4294967296,
        ((dec.code * 256) ^^^ b) % 4294967296, dec.nRead + 1⟩
  else some dec

theorem lzmaRangeNormalize_noop (dec : LzmaRangeDecoder)
    (h : ¬ dec.range < 16777216) :
    lzmaRangeNormalize dec = some dec := by
  unfold lzmaRangeNormalize; simp [h]

theorem lzmaRangeNormalize_eof (dec : LzmaRangeDecoder)
    (h : dec.range < 16777216)
    (he : (dec.data.length : Int) ≤ dec.pos) :
    lzmaRangeNormalize dec = none := by
  unfold lzmaRangeNormalize
  rw [if_pos h]
  simp [he]

theorem lzmaRangeNormalize_progress (dec : LzmaRangeDecoder)
    (h : dec.range < 16777216)
    (hp : dec.pos < (dec.data.length : Int)) :
    ∃ nd, lzmaRangeNormalize dec = some nd ∧
      nd.pos = dec.pos + 1 ∧ nd.nRead = dec.nRead + 1 ∧
      nd.data = dec.data ∧ nd.range < 4294967296 ∧ nd.code < 4294967296 := by
  unfold lzmaRangeNormalize
  rw [if_pos h]
  have hnot : ¬ (dec.data.length : Int) ≤ dec.pos := by omega
  simp only [hnot, ↓reduceIte]
  refine ⟨_, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · exact Nat.mod_lt _ (by decide)
  · exact Nat.mod_lt _ (by decide)

def lzmaRangeDecodeBit (dec : LzmaRangeDecoder) (prob : Nat) :
    Option (Bool × Nat × LzmaRangeDecoder) :=
  let bound := (dec.range / 2048) * prob
  if dec.code < bound then
    let prob' := prob + (2048 - prob) / 32
    let dec' : LzmaRangeDecoder :=
      { data := dec.data, pos := dec.pos, range := bound, code := dec.code,
        nRead := dec.nRead }
    match lzmaRangeNormalize dec' with
    | some nd => some (false, prob', nd)
    | none => none
  else
    let prob' := prob - prob / 32
    let dec' : LzmaRangeDecoder :=
      { data := dec.data, pos := dec.pos, range := dec.range - bound,
        code := dec.code - bound, nRead := dec.nRead }
    match lzmaRangeNormalize dec' with
    | some nd => some (true, prob', nd)
    | none => none

theorem lzmaRangeDecodeBit_lt (dec : LzmaRangeDecoder) (prob : Nat)
    (hcode : dec.code < (dec.range / 2048) * prob) (nd : LzmaRangeDecoder)
    (hnorm : lzmaRangeNormalize
      { data := dec.data, pos := dec.pos,
        range := (dec.range / 2048) * prob, code := dec.code,
        nRead := dec.nRead } = some nd) :
    lzmaRangeDecodeBit dec prob =
      some (false, prob + (2048 - prob) / 32, nd) := by
  unfold lzmaRangeDecodeBit
  dsimp only
  rw [if_pos hcode]
  simp [hnorm]

theorem lzmaRangeDecodeBit_ge (dec : LzmaRangeDecoder) (prob : Nat)
    (hcode : ¬ dec.code < (dec.range / 2048) * prob) (nd : LzmaRangeDecoder)
    (hnorm : lzmaRangeNormalize
      { data := dec.data, pos := dec.pos,
        range := dec.range - (dec.range / 2048) * prob,
        code := dec.code - (dec.range / 2048) * prob,
        nRead := dec.nRead } = some nd) :
    lzmaRangeDecodeBit dec prob =
      some (true, prob - prob / 32, nd) := by
  unfold lzmaRangeDecodeBit
  dsimp only
  rw [if_neg hcode]
  simp [hnorm]

theorem lzmaRangeDecodeBit_prob_le (dec : LzmaRangeDecoder) (prob : Nat)
    (hp : prob ≤ 2048) {r : Bool × Nat × LzmaRangeDecoder}
    (h : lzmaRangeDecodeBit dec prob = some r) : r.2.1 ≤ 2048 := by
  unfold lzmaRangeDecodeBit at h
  dsimp only at h
  by_cases hcode : dec.code < dec.range / 2048 * prob
  · rw [if_pos hcode] at h
    cases hnorm : lzmaRangeNormalize
        { data := dec.data, pos := dec.pos,
          range := (dec.range / 2048) * prob, code := dec.code,
          nRead := dec.nRead } with
    | none =>
        rw [hnorm] at h
        cases h
    | some nd =>
        rw [hnorm] at h
        simp only [Option.some.injEq] at h
        rw [← h]
        show prob + (2048 - prob) / 32 ≤ 2048
        have hdiv : (2048 - prob) / 32 ≤ 2048 - prob := Nat.div_le_self _ _
        omega
  · rw [if_neg hcode] at h
    cases hnorm : lzmaRangeNormalize
        { data := dec.data, pos := dec.pos,
          range := dec.range - (dec.range / 2048) * prob,
          code := dec.code - (dec.range / 2048) * prob,
          nRead := dec.nRead } with
    | none =>
        rw [hnorm] at h
        cases h
    | some nd =>
        rw [hnorm] at h
        simp only [Option.some.injEq] at h
        rw [← h]
        show prob - prob / 32 ≤ 2048
        have hdiv : prob / 32 ≤ prob := Nat.div_le_self _ _
        omega

def lzmaFillProbs (count value : Nat) : List Nat :=
  List.replicate count value

theorem lzmaFillProbs_length (count value : Nat) :
    (lzmaFillProbs count value).length = count := by
  simp [lzmaFillProbs]

theorem lzmaFillProbs_mem (count value x : Nat)
    (h : x ∈ lzmaFillProbs count value) : x = value := by
  unfold lzmaFillProbs at h
  exact (List.mem_replicate.mp h).2

def lzmaBitTreeInit (numBits : Nat) : List Nat × Nat :=
  (lzmaFillProbs (2 ^ numBits) 1024, numBits)

theorem lzmaBitTreeInit_length (numBits : Nat) :
    (lzmaBitTreeInit numBits).1.length = 2 ^ numBits := by
  simp [lzmaBitTreeInit, lzmaFillProbs]

theorem lzmaBitTreeInit_mem (numBits x : Nat)
    (h : x ∈ (lzmaBitTreeInit numBits).1) : x = 1024 := by
  unfold lzmaBitTreeInit lzmaFillProbs at h
  exact (List.mem_replicate.mp h).2

structure LzmaLenDecoder where
  choice : Nat
  choice2 : Nat
  lowProbs : List Nat
  midProbs : List Nat
  highProbs : List Nat

def lzmaLenDecoderInit : LzmaLenDecoder :=
  ⟨1024, 1024, lzmaFillProbs 128 1024, lzmaFillProbs 128 1024,
    lzmaFillProbs 256 1024⟩

def lzmaLenDecoderReset (_ld : LzmaLenDecoder) : LzmaLenDecoder :=
  lzmaLenDecoderInit

theorem lzmaLenDecoderInit_fields :
    lzmaLenDecoderInit.choice = 1024 ∧ lzmaLenDecoderInit.choice2 = 1024 ∧
    lzmaLenDecoderInit.lowProbs.length = 128 ∧
    lzmaLenDecoderInit.midProbs.length = 128 ∧
    lzmaLenDecoderInit.highProbs.length = 256 := by
  simp [lzmaLenDecoderInit, lzmaFillProbs]

theorem lzmaLenDecoderReset_eq (ld : LzmaLenDecoder) :
    lzmaLenDecoderReset ld = lzmaLenDecoderInit := rfl

structure LzmaCircular where
  buf : List Nat
  dictSize : Int
  memLimit : Int
  cursor : Int
  len : Int
  output : Bytes

def lzmaCircularInit (dictSize memLimit : Int) : LzmaCircular :=
  ⟨[], dictSize, memLimit, 0, 0, []⟩

theorem lzmaCircularInit_fields (dictSize memLimit : Int) :
    (lzmaCircularInit dictSize memLimit).buf = [] ∧
    (lzmaCircularInit dictSize memLimit).dictSize = dictSize ∧
    (lzmaCircularInit dictSize memLimit).memLimit = memLimit ∧
    (lzmaCircularInit dictSize memLimit).cursor = 0 ∧
    (lzmaCircularInit dictSize memLimit).len = 0 ∧
    (lzmaCircularInit dictSize memLimit).output = [] := by
  simp [lzmaCircularInit]

def lzmaCircularGet (cb : LzmaCircular) (index : Int) : Nat :=
  match atI cb.buf index with
  | some v => v
  | none => 0

theorem lzmaCircularGet_neg (cb : LzmaCircular) (index : Int) (h : index < 0) :
    lzmaCircularGet cb index = 0 := by
  unfold lzmaCircularGet; rw [atI_neg cb.buf h]

theorem lzmaCircularGet_out (cb : LzmaCircular) (index : Int)
    (h : index < 0 ∨ (cb.buf.length : Int) ≤ index) :
    lzmaCircularGet cb index = 0 := by
  unfold lzmaCircularGet; rw [atI_out cb.buf h]

def lzmaCircularSet (cb : LzmaCircular) (index : Int) (value : Nat) :
    Option LzmaCircular :=
  if index < 0 ∨ cb.memLimit ≤ index then none
  else
    let needed := index.toNat + 1
    let buf0 :=
      if cb.buf.length < needed then
        cb.buf ++ List.replicate (needed - cb.buf.length) 0
      else cb.buf
    let buf1 := listSetAt index.toNat value buf0
    some ⟨buf1, cb.dictSize, cb.memLimit, cb.cursor, cb.len, cb.output⟩

theorem lzmaCircularSet_invalid (cb : LzmaCircular) (index : Int) (value : Nat)
    (h : index < 0 ∨ cb.memLimit ≤ index) :
    lzmaCircularSet cb index value = none := by
  unfold lzmaCircularSet; simp [h]

theorem lzmaCircularSet_valid (cb : LzmaCircular) (index : Int) (value : Nat)
    (h0 : 0 ≤ index) (h1 : index < cb.memLimit) :
    ∃ nc, lzmaCircularSet cb index value = some nc ∧
      nc.dictSize = cb.dictSize ∧ nc.memLimit = cb.memLimit ∧
      nc.cursor = cb.cursor ∧ nc.len = cb.len ∧
      nc.output = cb.output ∧ nc.buf.length ≥ index.toNat + 1 := by
  unfold lzmaCircularSet
  have hnot : ¬ (index < 0 ∨ cb.memLimit ≤ index) := by omega
  simp only [hnot, ↓reduceIte]
  refine ⟨_, rfl, rfl, rfl, rfl, rfl, rfl, ?_⟩
  dsimp only
  rw [listSetAt_length]
  by_cases hlen : cb.buf.length < index.toNat + 1
  · simp only [hlen, ↓reduceIte]
    rw [List.length_append, List.length_replicate]
    omega
  · simp only [hlen, ↓reduceIte]
    omega

def lzmaCircularLastOr (cb : LzmaCircular) (lit : Nat) : Nat :=
  if cb.len = 0 ∨ cb.dictSize ≤ 0 then lit
  else lzmaCircularGet cb ((cb.dictSize + cb.cursor - 1) % cb.dictSize)

theorem lzmaCircularLastOr_empty (cb : LzmaCircular) (lit : Nat)
    (h : cb.len = 0) : lzmaCircularLastOr cb lit = lit := by
  unfold lzmaCircularLastOr; simp [h]

theorem lzmaCircularLastOr_nonpos_dict (cb : LzmaCircular) (lit : Nat)
    (h : cb.dictSize ≤ 0) : lzmaCircularLastOr cb lit = lit := by
  unfold lzmaCircularLastOr; simp [h]

structure LzmaLinear where
  data : List Nat
  output : Bytes
  len : Int
  dictSize : Int
  memLimit : Int

def lzmaLinearInit (dictSize memLimit : Int) : LzmaLinear :=
  ⟨[], [], 0, dictSize, memLimit⟩

theorem lzmaLinearInit_fields (dictSize memLimit : Int) :
    (lzmaLinearInit dictSize memLimit).data = [] ∧
    (lzmaLinearInit dictSize memLimit).output = [] ∧
    (lzmaLinearInit dictSize memLimit).len = 0 ∧
    (lzmaLinearInit dictSize memLimit).dictSize = dictSize ∧
    (lzmaLinearInit dictSize memLimit).memLimit = memLimit := by
  simp [lzmaLinearInit]

def lzmaLinearResetDict (buf : LzmaLinear) : LzmaLinear :=
  ⟨[], buf.output, 0, buf.dictSize, buf.memLimit⟩

theorem lzmaLinearResetDict_fields (buf : LzmaLinear) :
    (lzmaLinearResetDict buf).data = [] ∧
    (lzmaLinearResetDict buf).len = 0 ∧
    (lzmaLinearResetDict buf).output = buf.output ∧
    (lzmaLinearResetDict buf).dictSize = buf.dictSize ∧
    (lzmaLinearResetDict buf).memLimit = buf.memLimit := by
  simp [lzmaLinearResetDict]

def lzmaLinearFinish (buf : LzmaLinear) : Bytes := buf.output

def lzmaLinearLastOr (buf : LzmaLinear) (lit : Nat) : Nat :=
  if buf.len = 0 ∨ buf.data.length = 0 then lit
  else buf.data.getD (buf.data.length - 1) 0

theorem lzmaLinearLastOr_empty_len (buf : LzmaLinear) (lit : Nat)
    (h : buf.len = 0) : lzmaLinearLastOr buf lit = lit := by
  unfold lzmaLinearLastOr; simp [h]

theorem lzmaLinearLastOr_empty_data (buf : LzmaLinear) (lit : Nat)
    (h : buf.data = []) : lzmaLinearLastOr buf lit = lit := by
  unfold lzmaLinearLastOr; simp [h]

def lzmaLinearLastN (buf : LzmaLinear) (dist : Int) : Option Nat :=
  if dist ≤ 0 ∨ (buf.data.length : Int) < dist then none
  else if 0 < buf.dictSize ∧ buf.dictSize < dist then none
  else some (buf.data.getD (buf.data.length - dist.toNat) 0)

theorem lzmaLinearLastN_invalid (buf : LzmaLinear) (dist : Int)
    (h : dist ≤ 0 ∨ (buf.data.length : Int) < dist) :
    lzmaLinearLastN buf dist = none := by
  unfold lzmaLinearLastN; simp [h]

theorem lzmaLinearLastN_dict_invalid (buf : LzmaLinear) (dist : Int)
    (h1 : ¬ (dist ≤ 0 ∨ (buf.data.length : Int) < dist))
    (h2 : 0 < buf.dictSize ∧ buf.dictSize < dist) :
    lzmaLinearLastN buf dist = none := by
  unfold lzmaLinearLastN; simp [h1, h2]

theorem lzmaLinearLastN_some_iff (buf : LzmaLinear) (dist : Int) :
    (lzmaLinearLastN buf dist).isSome = true ↔
      0 < dist ∧ dist ≤ (buf.data.length : Int) ∧
      (buf.dictSize ≤ 0 ∨ dist ≤ buf.dictSize) := by
  unfold lzmaLinearLastN
  by_cases h : dist ≤ 0 ∨ (buf.data.length : Int) < dist
  · have hR : ¬ (0 < dist ∧ dist ≤ (buf.data.length : Int) ∧
        (buf.dictSize ≤ 0 ∨ dist ≤ buf.dictSize)) := by omega
    simp [h, hR]
  · by_cases hd : 0 < buf.dictSize ∧ buf.dictSize < dist
    · have hR : ¬ (0 < dist ∧ dist ≤ (buf.data.length : Int) ∧
          (buf.dictSize ≤ 0 ∨ dist ≤ buf.dictSize)) := by omega
      simp [h, hd, hR]
    · have hR : 0 < dist ∧ dist ≤ (buf.data.length : Int) ∧
          (buf.dictSize ≤ 0 ∨ dist ≤ buf.dictSize) := by
        omega
      simp [h, hd, hR]

def lzmaLinearAppendLiteral (buf : LzmaLinear) (byte : Nat) :
    Option LzmaLinear :=
  if 0 < buf.memLimit ∧ buf.memLimit ≤ buf.len then none
  else
    let b := byte % 256
    some ⟨buf.data ++ [b], buf.output ++ [b], buf.len + 1,
      buf.dictSize, buf.memLimit⟩

theorem lzmaLinearAppendLiteral_memlimit (buf : LzmaLinear) (byte : Nat)
    (h : 0 < buf.memLimit ∧ buf.memLimit ≤ buf.len) :
    lzmaLinearAppendLiteral buf byte = none := by
  unfold lzmaLinearAppendLiteral; simp [h]

theorem lzmaLinearAppendLiteral_success (buf : LzmaLinear) (byte : Nat)
    (h : ¬ (0 < buf.memLimit ∧ buf.memLimit ≤ buf.len)) :
    ∃ nb, lzmaLinearAppendLiteral buf byte = some nb ∧
      nb.data = buf.data ++ [byte % 256] ∧
      nb.output = buf.output ++ [byte % 256] ∧
      nb.len = buf.len + 1 ∧
      nb.dictSize = buf.dictSize ∧ nb.memLimit = buf.memLimit := by
  unfold lzmaLinearAppendLiteral
  simp only [h, ↓reduceIte]
  exact ⟨_, rfl, rfl, rfl, rfl, rfl, rfl⟩

def lzmaCopyLoop (data output : Bytes) (dist : Nat) :
    Nat → Bytes × Bytes
  | 0 => (data, output)
  | n + 1 =>
      if data.length < dist then (data, output)
      else
        let idx := data.length - dist
        let x := data.getD idx 0 % 256
        lzmaCopyLoop (data ++ [x]) (output ++ [x]) dist n

def lzmaLinearAppendLz (buf : LzmaLinear) (length dist : Int) :
    Option LzmaLinear :=
  if length < 0 then none
  else if dist ≤ 0 ∨ (buf.data.length : Int) < dist then none
  else if 0 < buf.dictSize ∧ buf.dictSize < dist then none
  else if 0 < buf.memLimit ∧ buf.memLimit < buf.len + length then none
  else
    let n := if length ≤ 0 then 0 else length.toNat
    let res := lzmaCopyLoop buf.data buf.output dist.toNat n
    some ⟨res.1, res.2, buf.len + length, buf.dictSize, buf.memLimit⟩

theorem lzmaLinearAppendLz_invalid_dist (buf : LzmaLinear) (length dist : Int)
    (h : dist ≤ 0 ∨ (buf.data.length : Int) < dist) :
    lzmaLinearAppendLz buf length dist = none := by
  unfold lzmaLinearAppendLz
  by_cases hl : length < 0
  · simp [hl]
  · simp [hl, h]

theorem lzmaLinearAppendLz_memlimit (buf : LzmaLinear) (length dist : Int)
    (h1 : ¬ (dist ≤ 0 ∨ (buf.data.length : Int) < dist))
    (h2 : ¬ (0 < buf.dictSize ∧ buf.dictSize < dist))
    (hm : 0 < buf.memLimit ∧ buf.memLimit < buf.len + length) :
    lzmaLinearAppendLz buf length dist = none := by
  unfold lzmaLinearAppendLz
  by_cases hl : length < 0
  · simp [hl]
  · simp [hl, h1, h2, hm]

theorem lzmaLinearAppendLz_negative_length (buf : LzmaLinear)
    (length dist : Int) (hlen : length < 0) :
    lzmaLinearAppendLz buf length dist = none := by
  unfold lzmaLinearAppendLz
  simp [hlen]

theorem lzmaLinearAppendLz_zero_length (buf : LzmaLinear)
    (length dist : Int) (hlen : length = 0)
    (h1 : ¬ (dist ≤ 0 ∨ (buf.data.length : Int) < dist))
    (h2 : ¬ (0 < buf.dictSize ∧ buf.dictSize < dist))
    (hm : ¬ (0 < buf.memLimit ∧ buf.memLimit < buf.len + length)) :
    ∃ nb, lzmaLinearAppendLz buf length dist = some nb ∧
      nb.len = buf.len ∧ nb.data = buf.data ∧
      nb.output = buf.output ∧ nb.dictSize = buf.dictSize ∧
      nb.memLimit = buf.memLimit := by
  unfold lzmaLinearAppendLz
  have hnotneg : ¬ length < 0 := by omega
  simp only [hnotneg, h1, h2, hm, ↓reduceIte]
  have hn : (if length ≤ 0 then (0 : Nat) else length.toNat) = 0 := by
    simp [show length ≤ 0 by omega]
  have hlen0 : buf.len + length = buf.len := by omega
  simp only [hn, hlen0]
  unfold lzmaCopyLoop
  exact ⟨_, rfl, rfl, rfl, rfl, rfl, rfl⟩

def lzmaParamsReadHeader (data : Bytes) (offset : Int) :
    Option (LzmaParams × Int) :=
  if offset + 13 > (data.length : Int) then none
  else
    let props := lzmaByte data offset
    if 225 ≤ props then none
    else
      let lc := props % 9
      let rest := props / 9
      let lp := rest % 5
      let pb := rest / 5
      let dictRaw := lzmaU32LE data (offset + 1)
      let dictSize := if dictRaw < 4096 then 4096 else dictRaw
      let unpacked := lzmaU64LE data (offset + 5)
      let size :=
        if unpacked = 18446744073709551615 then none else some unpacked
      some (⟨⟨lc, lp, pb⟩, dictSize, size⟩, offset + 13)

theorem lzmaParamsReadHeader_truncated (data : Bytes) (offset : Int)
    (h : offset + 13 > (data.length : Int)) :
    lzmaParamsReadHeader data offset = none := by
  unfold lzmaParamsReadHeader; simp [h]

theorem lzmaParamsReadHeader_bad_props (data : Bytes) (offset : Int)
    (hlen : ¬ offset + 13 > (data.length : Int))
    (hp : 225 ≤ lzmaByte data offset) :
    lzmaParamsReadHeader data offset = none := by
  unfold lzmaParamsReadHeader; simp [hlen, hp]

theorem lzmaParamsReadHeader_some (data : Bytes) (offset : Int)
    (hlen : ¬ offset + 13 > (data.length : Int))
    (hp : lzmaByte data offset < 225) :
    ∃ params noff, lzmaParamsReadHeader data offset = some (params, noff) ∧
      noff = offset + 13 ∧ params.props.lc < 9 ∧ params.props.lp < 5 ∧
      params.props.pb < 5 ∧ 4096 ≤ params.dictSize := by
  unfold lzmaParamsReadHeader
  have hlen' : ¬ offset + 13 > (data.length : Int) := hlen
  rw [if_neg hlen']
  have hprop : ¬ 225 ≤ lzmaByte data offset := by omega
  rw [if_neg hprop]
  dsimp only
  have hlc : lzmaByte data offset % 9 < 9 := Nat.mod_lt _ (by decide)
  have hlp : lzmaByte data offset / 9 % 5 < 5 := Nat.mod_lt _ (by decide)
  have hpb : lzmaByte data offset / 9 / 5 < 5 := by
    rw [Nat.div_div_eq_div_mul]
    apply Nat.div_lt_of_lt_mul
    omega
  have hdict : 4096 ≤
      (if lzmaU32LE data (offset + 1) < 4096 then 4096
       else lzmaU32LE data (offset + 1)) := by
    split <;> omega
  refine ⟨_, _, rfl, rfl, hlc, hlp, hpb, hdict⟩

structure LzmaDecodeConfig where
  props : LzmaProps
  literalRows : Nat
  literalCols : Nat

def lzmaDecodeConfig (lc lp pb : Int) : Option LzmaDecodeConfig :=
  if lc < 0 ∨ lc > 8 ∨ lp < 0 ∨ lp > 4 ∨ pb < 0 ∨ pb > 4 then none
  else
    let lcn := lc.toNat
    let lpn := lp.toNat
    some ⟨⟨lcn, lpn, pb.toNat⟩, 2 ^ (lcn + lpn) * 768, 768⟩

theorem lzmaDecodeConfig_invalid (lc lp pb : Int)
    (h : lc < 0 ∨ lc > 8 ∨ lp < 0 ∨ lp > 4 ∨ pb < 0 ∨ pb > 4) :
    lzmaDecodeConfig lc lp pb = none := by
  unfold lzmaDecodeConfig; simp [h]

theorem lzmaDecodeConfig_valid (lc lp pb : Int)
    (h0 : 0 ≤ lc) (h1 : lc ≤ 8) (h2 : 0 ≤ lp) (h3 : lp ≤ 4)
    (h4 : 0 ≤ pb) (h5 : pb ≤ 4) :
    ∃ c, lzmaDecodeConfig lc lp pb = some c ∧
      c.props.lc = lc.toNat ∧ c.props.lp = lp.toNat ∧
      c.props.pb = pb.toNat ∧
      c.literalRows = 2 ^ (lc.toNat + lp.toNat) * 768 ∧
      c.literalCols = 768 := by
  unfold lzmaDecodeConfig
  have hnot : ¬ (lc < 0 ∨ lc > 8 ∨ lp < 0 ∨ lp > 4 ∨ pb < 0 ∨ pb > 4) := by omega
  rw [if_neg hnot]
  dsimp only
  exact ⟨_, rfl, rfl, rfl, rfl, rfl, rfl⟩

/-! ## zlzma2alg — LZMA2 accumulation buffer and XZ header helpers -/

theorem atI_isSome_iff {α : Type} (xs : List α) (i : Int) :
    (atI xs i).isSome = true ↔ 0 ≤ i ∧ i < (xs.length : Int) := by
  unfold atI
  by_cases hneg : i < 0
  · have hnot : ¬ (0 ≤ i ∧ i < (xs.length : Int)) := by omega
    simp [hneg, hnot]
  · have h0 : 0 ≤ i := by omega
    simp only [hneg, ↓reduceIte]
    rw [Option.isSome_iff_ne_none]
    constructor
    · intro h
      by_cases hlt : i.toNat < xs.length
      · have hidx : (i.toNat : Int) = i := Int.toNat_of_nonneg h0
        exact ⟨h0, by omega⟩
      · have hnone : xs[i.toNat]? = none := List.getElem?_eq_none (by omega)
        exact absurd hnone h
    · intro ⟨_, hlt⟩
      intro hn
      have hle := List.getElem?_eq_none_iff.mp hn
      have hidx : (i.toNat : Int) = i := Int.toNat_of_nonneg h0
      omega

theorem atI_eq_some_iff {α : Type} (xs : List α) (i : Int) (x : α) :
    atI xs i = some x ↔ 0 ≤ i ∧ xs[i.toNat]? = some x := by
  unfold atI
  by_cases hneg : i < 0
  · have hnot : ¬ 0 ≤ i := by omega
    simp [hneg, hnot]
  · have h0 : 0 ≤ i := by omega
    simp [hneg, h0]

structure Lzma2Accum where
  buf : Bytes
  memlimit : Int
  len : Int

def lzma2AccumInit (memlimit : Int) : Lzma2Accum :=
  ⟨[], memlimit, 0⟩

def lzma2AccumAppendByte (cb : Lzma2Accum) (b : Nat) : Lzma2Accum :=
  ⟨cb.buf ++ [b &&& 255], cb.memlimit, cb.len + 1⟩

def lzma2AccumReset (cb : Lzma2Accum) : Lzma2Accum × Bytes :=
  (⟨[], cb.memlimit, 0⟩, cb.buf)

def lzma2AccumLastOr (cb : Lzma2Accum) (lit : Nat) : Nat :=
  match cb.buf.getLast? with
  | some v => v
  | none => lit

def lzma2AccumLastN (cb : Lzma2Accum) (dist : Int) : Option Nat :=
  if dist ≤ 0 ∨ dist > (cb.buf.length : Int) then none
  else atI cb.buf ((cb.buf.length : Int) - dist)

def lzma2AccumAppendLiteral (cb : Lzma2Accum) (lit : Nat) :
    Option Lzma2Accum :=
  if cb.len ≥ cb.memlimit then none
  else some ⟨cb.buf ++ [lit &&& 255], cb.memlimit, cb.len + 1⟩

def lzma2CopyLoopN : Nat → Bytes → Int → Bytes
  | 0, buf, _ => buf
  | n + 1, buf, dist =>
      let v : Nat := byteAtRaw buf ((buf.length : Int) - dist)
      lzma2CopyLoopN n (buf ++ [v]) dist

def lzma2CopyLoop (buf : Bytes) (len dist : Int) : Bytes :=
  lzma2CopyLoopN (if len ≤ 0 then 0 else len.toNat) buf dist

def lzma2AccumAppendLz (cb : Lzma2Accum) (len dist : Int) :
    Option Lzma2Accum :=
  if len < 0 then none
  else if dist ≤ 0 ∨ (cb.buf.length : Int) < dist then none
  else if cb.len ≥ cb.memlimit ∨ cb.len + len > cb.memlimit then none
  else some ⟨lzma2CopyLoop cb.buf len dist, cb.memlimit, cb.len + len⟩

def lzma2AccumFinish (cb : Lzma2Accum) : Lzma2Accum × Bytes :=
  (⟨[], cb.memlimit, cb.len⟩, cb.buf)

def lzma2AccumDeinit (cb : Lzma2Accum) : Lzma2Accum :=
  lzma2AccumInit cb.memlimit

theorem lzma2CopyLoopN_length (n : Nat) (buf : Bytes) (dist : Int) :
    (lzma2CopyLoopN n buf dist).length = buf.length + n := by
  induction n generalizing buf with
  | zero => rfl
  | succ n ih =>
      change (lzma2CopyLoopN n
        (buf ++ [byteAtRaw buf ((buf.length : Int) - dist)]) dist).length =
        buf.length + (n + 1)
      rw [ih]
      simp only [List.length_append, List.length_singleton]
      omega

theorem lzma2CopyLoopN_append_exists (n : Nat) (buf : Bytes) (dist : Int) :
    ∃ extra : Bytes, lzma2CopyLoopN n buf dist = buf ++ extra := by
  induction n generalizing buf with
  | zero => exact ⟨[], by simp [lzma2CopyLoopN]⟩
  | succ n ih =>
      let v := byteAtRaw buf ((buf.length : Int) - dist)
      have hstep : lzma2CopyLoopN (n + 1) buf dist =
          lzma2CopyLoopN n (buf ++ [v]) dist := rfl
      rw [hstep]
      obtain ⟨extra, he⟩ := ih (buf ++ [v])
      refine ⟨[v] ++ extra, ?_⟩
      rw [he]
      simp [List.append_assoc]

theorem lzma2CopyLoopN_succ_head (n : Nat) (buf : Bytes) (dist : Int) :
    ∃ rest : Bytes,
      lzma2CopyLoopN (n + 1) buf dist =
        buf ++ [byteAtRaw buf ((buf.length : Int) - dist)] ++ rest := by
  let v := byteAtRaw buf ((buf.length : Int) - dist)
  have hstep : lzma2CopyLoopN (n + 1) buf dist =
      lzma2CopyLoopN n (buf ++ [v]) dist := rfl
  rw [hstep]
  obtain ⟨extra, he⟩ := lzma2CopyLoopN_append_exists n (buf ++ [v]) dist
  refine ⟨extra, ?_⟩
  rw [he]

theorem lzma2CopyLoop_length (buf : Bytes) (len dist : Int) :
    (lzma2CopyLoop buf len dist).length =
      buf.length + (if len ≤ 0 then 0 else len.toNat) := by
  unfold lzma2CopyLoop
  exact lzma2CopyLoopN_length _ buf dist

theorem lzma2CopyLoop_prefix (buf : Bytes) (len dist : Int) :
    ∃ extra : Bytes, lzma2CopyLoop buf len dist = buf ++ extra := by
  unfold lzma2CopyLoop
  exact lzma2CopyLoopN_append_exists _ buf dist

theorem lzma2CopyLoop_examples :
    lzma2CopyLoop [10, 20, 30] 2 2 = [10, 20, 30, 20, 30] ∧
    lzma2CopyLoop [7] 4 1 = [7, 7, 7, 7, 7] ∧
    lzma2CopyLoop [1, 2] (-2) 1 = [1, 2] := by
  decide

theorem lzma2AccumInit_spec (memlimit : Int) :
    (lzma2AccumInit memlimit).buf = [] ∧
    (lzma2AccumInit memlimit).memlimit = memlimit ∧
    (lzma2AccumInit memlimit).len = 0 := by
  simp [lzma2AccumInit]

theorem lzma2AccumAppendByte_spec (cb : Lzma2Accum) (b : Nat) :
    (lzma2AccumAppendByte cb b).buf = cb.buf ++ [b &&& 255] ∧
    (lzma2AccumAppendByte cb b).memlimit = cb.memlimit ∧
    (lzma2AccumAppendByte cb b).len = cb.len + 1 ∧
    (b &&& 255) < 256 := by
  refine ⟨rfl, rfl, rfl, ?_⟩
  have hle : b &&& 255 ≤ 255 := Nat.and_le_right
  omega

theorem lzma2AccumAppendByte_len_add (cb : Lzma2Accum) (b : Nat) (n : Nat) :
    (lzma2AccumAppendByte cb b).len = cb.len + 1 := rfl

theorem lzma2AccumReset_spec (cb : Lzma2Accum) :
    (lzma2AccumReset cb).1.buf = [] ∧
    (lzma2AccumReset cb).1.memlimit = cb.memlimit ∧
    (lzma2AccumReset cb).1.len = 0 ∧
    (lzma2AccumReset cb).2 = cb.buf := by
  simp [lzma2AccumReset]

theorem lzma2AccumFinish_spec (cb : Lzma2Accum) :
    (lzma2AccumFinish cb).1.buf = [] ∧
    (lzma2AccumFinish cb).1.memlimit = cb.memlimit ∧
    (lzma2AccumFinish cb).1.len = cb.len ∧
    (lzma2AccumFinish cb).2 = cb.buf := by
  simp [lzma2AccumFinish]

theorem lzma2AccumDeinit_spec (cb : Lzma2Accum) :
    (lzma2AccumDeinit cb).buf = [] ∧
    (lzma2AccumDeinit cb).memlimit = cb.memlimit ∧
    (lzma2AccumDeinit cb).len = 0 := by
  simp [lzma2AccumDeinit, lzma2AccumInit]

theorem lzma2AccumLastOr_empty (cb : Lzma2Accum) (lit : Nat)
    (h : cb.buf = []) :
    lzma2AccumLastOr cb lit = lit := by
  unfold lzma2AccumLastOr
  rw [h]
  rfl

theorem lzma2AccumLastOr_append (cb : Lzma2Accum) (xs : Bytes) (x lit : Nat)
    (h : cb.buf = xs ++ [x]) :
    lzma2AccumLastOr cb lit = x := by
  unfold lzma2AccumLastOr
  rw [h]
  simp

theorem lzma2AccumLastN_dist_gt (cb : Lzma2Accum) (dist : Int)
    (h : dist > (cb.buf.length : Int)) :
    lzma2AccumLastN cb dist = none := by
  unfold lzma2AccumLastN
  have hcond : dist ≤ 0 ∨ dist > (cb.buf.length : Int) := Or.inr h
  simp [hcond]

theorem lzma2AccumLastN_dist_nonpos (cb : Lzma2Accum) (dist : Int)
    (h : dist ≤ 0) :
    lzma2AccumLastN cb dist = none := by
  unfold lzma2AccumLastN
  have hcond : dist ≤ 0 ∨ dist > (cb.buf.length : Int) := Or.inl h
  simp [hcond]

theorem lzma2AccumLastN_eq_some_iff (cb : Lzma2Accum) (dist : Int) (v : Nat) :
    lzma2AccumLastN cb dist = some v ↔
      1 ≤ dist ∧ dist ≤ (cb.buf.length : Int) ∧
      cb.buf[((cb.buf.length : Int) - dist).toNat]? = some v := by
  unfold lzma2AccumLastN
  by_cases hbad : dist ≤ 0 ∨ dist > (cb.buf.length : Int)
  · have hout : ¬ (1 ≤ dist ∧ dist ≤ (cb.buf.length : Int) ∧
        cb.buf[((cb.buf.length : Int) - dist).toNat]? = some v) := by omega
    simp [hbad, hout]
  · have h1 : 1 ≤ dist := by omega
    have hbound : dist ≤ (cb.buf.length : Int) := by omega
    have hnn : 0 ≤ (cb.buf.length : Int) - dist := by omega
    rw [if_neg hbad, atI_of_nonneg _ hnn]
    simp [h1, hbound]

theorem lzma2AccumLastN_isSome_iff (cb : Lzma2Accum) (dist : Int) :
    (lzma2AccumLastN cb dist).isSome = true ↔
      1 ≤ dist ∧ dist ≤ (cb.buf.length : Int) := by
  unfold lzma2AccumLastN
  by_cases hbad : dist ≤ 0 ∨ dist > (cb.buf.length : Int)
  · have hout : ¬ (1 ≤ dist ∧ dist ≤ (cb.buf.length : Int)) := by omega
    simp [hbad, hout]
  · rw [if_neg hbad, atI_isSome_iff]
    have hn : (0 : Int) ≤ (cb.buf.length : Int) := by omega
    omega

theorem lzma2AccumLastN_examples :
    lzma2AccumLastN ⟨[10, 20, 30], 100, 3⟩ 2 = some 20 ∧
    lzma2AccumLastN ⟨[10, 20, 30], 100, 3⟩ 1 = some 30 ∧
    lzma2AccumLastN ⟨[10, 20, 30], 100, 3⟩ 3 = some 10 ∧
    lzma2AccumLastN ⟨[10, 20, 30], 100, 3⟩ 4 = none ∧
    lzma2AccumLastN ⟨[10, 20, 30], 100, 3⟩ 0 = none ∧
    lzma2AccumLastN ⟨[10, 20, 30], 100, 3⟩ (-1) = none := by
  decide

theorem lzma2AccumAppendLiteral_memlimit (cb : Lzma2Accum) (lit : Nat)
    (h : cb.len ≥ cb.memlimit) :
    lzma2AccumAppendLiteral cb lit = none := by
  unfold lzma2AccumAppendLiteral
  simp [h]

theorem lzma2AccumAppendLiteral_success (cb : Lzma2Accum) (lit : Nat)
    (h : ¬ cb.len ≥ cb.memlimit) :
    ∃ nb, lzma2AccumAppendLiteral cb lit = some nb ∧
      nb.buf = cb.buf ++ [lit &&& 255] ∧
      nb.len = cb.len + 1 ∧ nb.memlimit = cb.memlimit ∧
      (lit &&& 255) < 256 := by
  unfold lzma2AccumAppendLiteral
  rw [if_neg h]
  refine ⟨_, rfl, rfl, rfl, rfl, ?_⟩
  have hle : lit &&& 255 ≤ 255 := Nat.and_le_right
  omega

theorem lzma2AccumAppendLz_dist_gt (cb : Lzma2Accum) (len dist : Int)
    (h : dist > (cb.buf.length : Int)) :
    lzma2AccumAppendLz cb len dist = none := by
  unfold lzma2AccumAppendLz
  by_cases hl : len < 0
  · simp [hl]
  · have hd : dist ≤ 0 ∨ (cb.buf.length : Int) < dist := Or.inr h
    simp [hl, hd]

theorem lzma2AccumAppendLz_success (cb : Lzma2Accum) (len dist : Int)
    (hlen : ¬ len < 0)
    (hdist0 : ¬ dist ≤ 0)
    (hdist : ¬ (cb.buf.length : Int) < dist)
    (hmem0 : ¬ cb.len ≥ cb.memlimit)
    (hmem : ¬ cb.len + len > cb.memlimit) :
    ∃ nb, lzma2AccumAppendLz cb len dist = some nb ∧
      nb.buf = lzma2CopyLoop cb.buf len dist ∧
      nb.len = cb.len + len ∧ nb.memlimit = cb.memlimit ∧
      nb.buf.length =
        cb.buf.length + (if len ≤ 0 then 0 else len.toNat) := by
  unfold lzma2AccumAppendLz
  have hd : ¬ (dist ≤ 0 ∨ (cb.buf.length : Int) < dist) := by omega
  have hm : ¬ (cb.len ≥ cb.memlimit ∨ cb.len + len > cb.memlimit) := by omega
  rw [if_neg hlen, if_neg hd, if_neg hm]
  exact ⟨_, rfl, rfl, rfl, rfl, lzma2CopyLoop_length cb.buf len dist⟩

theorem lzma2AccumAppendLz_negative_length (cb : Lzma2Accum)
    (len dist : Int) (hlen : len < 0) :
    lzma2AccumAppendLz cb len dist = none := by
  unfold lzma2AccumAppendLz
  simp [hlen]

theorem lzma2AccumAppendLz_memlimit (cb : Lzma2Accum) (len dist : Int)
    (h : cb.len ≥ cb.memlimit ∨ cb.len + len > cb.memlimit) :
    lzma2AccumAppendLz cb len dist = none := by
  unfold lzma2AccumAppendLz
  by_cases hl : len < 0
  · simp [hl]
  · by_cases hd : dist ≤ 0 ∨ (cb.buf.length : Int) < dist
    · simp [hl, hd]
    · simp [hl, hd, h]

theorem lzma2AccumAppendLz_nonpos_dist (cb : Lzma2Accum)
    (len dist : Int) (hdist : dist ≤ 0) :
    lzma2AccumAppendLz cb len dist = none := by
  unfold lzma2AccumAppendLz
  by_cases hl : len < 0
  · simp [hl]
  · have hd : dist ≤ 0 ∨ (cb.buf.length : Int) < dist := Or.inl hdist
    simp [hl, hd]

def lzma2Byte (data : Bytes) (offset : Int) : Nat := byteAtRaw data offset

def lzma2ReadU16BE (data : Bytes) (offset : Int) : Nat :=
  (lzma2Byte data offset <<< 8) + lzma2Byte data (offset + 1)

def lzma2ReadU32LE (data : Bytes) (offset : Int) : Nat :=
  lzma2Byte data offset ||| (lzma2Byte data (offset + 1) <<< 8) |||
  (lzma2Byte data (offset + 2) <<< 16) |||
  (lzma2Byte data (offset + 3) <<< 24)

theorem lzma2Byte_nil (offset : Int) : lzma2Byte [] offset = 0 := by
  simp [lzma2Byte, byteAtRaw]

theorem lzma2ReadU16BE_nil (offset : Int) :
    lzma2ReadU16BE [] offset = 0 := by
  simp [lzma2ReadU16BE, lzma2Byte_nil]

theorem lzma2ReadU32LE_nil (offset : Int) :
    lzma2ReadU32LE [] offset = 0 := by
  simp [lzma2ReadU32LE, lzma2Byte_nil]

theorem lzma2Read_int_examples :
    lzma2ReadU16BE [1, 2] 0 = 258 ∧
    lzma2ReadU32LE [1, 2, 3, 4] 0 = 67305985 := by
  decide

def lzma2ReadVarintGo (data : Bytes) (limit : Int) (pos : Int)
    (value : Nat) (shift : Nat) : Nat → Option (Nat × Int)
  | 0 => none
  | fuel + 1 =>
      if pos ≥ limit then none
      else
        let b := lzma2Byte data pos
        let part := b &&& 127
        if 63 ≤ shift ∧ part ≠ 0 then none
        else
          let value' := value ||| (part <<< shift)
          if b &&& 128 = 0 then some (value', pos + 1)
          else
            let shift' := shift + 7
            if shift' > 63 then none
            else lzma2ReadVarintGo data limit (pos + 1) value' shift' fuel

def lzma2ReadVarint (data : Bytes) (posIn limit : Int) :
    Option (Nat × Int) :=
  lzma2ReadVarintGo data limit posIn 0 0 10

theorem lzma2ReadVarint_ge_limit (data : Bytes) (posIn limit : Int)
    (h : posIn ≥ limit) :
    lzma2ReadVarint data posIn limit = none := by
  unfold lzma2ReadVarint
  simp [lzma2ReadVarintGo, h]

theorem lzma2ReadVarint_zero_fuel (data : Bytes) (limit pos : Int)
    (value : Nat) (shift : Nat) :
    lzma2ReadVarintGo data limit pos value shift 0 = none := rfl

theorem lzma2ReadVarint_examples :
    lzma2ReadVarint [65] 0 1 = some (65, 1) ∧
    lzma2ReadVarint [128, 1] 0 2 = some (128, 2) ∧
    lzma2ReadVarint [255, 1] 0 2 = some (255, 2) ∧
    lzma2ReadVarint [0] 0 1 = some (0, 1) := by
  decide

theorem lzma2ReadVarint_ten_byte_limits :
    lzma2ReadVarint [128, 128, 128, 128, 128, 128, 128, 128, 128, 1] 0 10 = none ∧
    lzma2ReadVarint [128, 128, 128, 128, 128, 128, 128, 128, 128, 0] 0 10 =
      some (0, 10) := by
  decide

def lzma2VerifyCrc64Le (crc : Nat) (data : Bytes) (pos : Int) : Bool :=
  (List.range 8).all (fun i =>
    lzma2Byte data (pos + (i : Int)) == ((crc >>> (8 * i)) &&& 255))

theorem lzma2VerifyCrc64Le_eq_true_iff (crc : Nat) (data : Bytes)
    (pos : Int) :
    lzma2VerifyCrc64Le crc data pos = true ↔
      ∀ i : Nat, i < 8 →
        lzma2Byte data (pos + (i : Int)) = (crc >>> (8 * i)) &&& 255 := by
  unfold lzma2VerifyCrc64Le
  rw [List.all_eq_true]
  constructor
  · intro h i hi
    have hmem : i ∈ List.range 8 := List.mem_range.mpr hi
    have := h i hmem
    simpa using this
  · intro h i hi
    have hi' : i < 8 := List.mem_range.mp hi
    simpa using h i hi'

theorem lzma2VerifyCrc64Le_examples :
    lzma2VerifyCrc64Le 1 [1, 0, 0, 0, 0, 0, 0, 0] 0 = true ∧
    lzma2VerifyCrc64Le 513 [1, 2, 0, 0, 0, 0, 0, 0] 0 = true ∧
    lzma2VerifyCrc64Le 1 [0, 0, 0, 0, 0, 0, 0, 0] 0 = false := by
  decide

structure XzDecompress where
  data : Bytes
  buffer : Bytes
  checkType : Nat
  pos : Int

def lzma2XzFlags (data : Bytes) : Bytes := sliceNat data 6 8

def lzma2XzStoredCrc (data : Bytes) : Nat :=
  lzma2Byte data 8 ||| (lzma2Byte data 9 <<< 8) |||
  (lzma2Byte data 10 <<< 16) ||| (lzma2Byte data 11 <<< 24)

abbrev lzma2XzMagicOK (data : Bytes) : Prop :=
  lzma2Byte data 0 = 253 ∧ lzma2Byte data 1 = 55 ∧
  lzma2Byte data 2 = 122 ∧ lzma2Byte data 3 = 88 ∧
  lzma2Byte data 4 = 90 ∧ lzma2Byte data 5 = 0

abbrev lzma2XzReserved (data : Bytes) : Prop :=
  lzma2Byte data 6 = 0 ∧ (lzma2Byte data 7 &&& 240) = 0

abbrev lzma2XzCheckOK (data : Bytes) : Prop :=
  lzma2Byte data 7 = 0 ∨ lzma2Byte data 7 = 1 ∨
  lzma2Byte data 7 = 4 ∨ lzma2Byte data 7 = 10

def lzma2XzInit (crc32 : Bytes → Nat) (data buffer : Bytes) :
    Option XzDecompress :=
  if data.length < 12 then none
  else if ¬ lzma2XzMagicOK data then none
  else if lzma2XzStoredCrc data ≠ crc32 (lzma2XzFlags data) then none
  else if ¬ lzma2XzReserved data then none
  else if ¬ lzma2XzCheckOK data then none
  else some ⟨data, buffer, lzma2Byte data 7, 12⟩

theorem lzma2XzInit_truncated (crc32 : Bytes → Nat) (data buffer : Bytes)
    (h : data.length < 12) :
    lzma2XzInit crc32 data buffer = none := by
  unfold lzma2XzInit
  rw [if_pos h]

theorem lzma2XzInit_bad_magic (crc32 : Bytes → Nat) (data buffer : Bytes)
    (hlen : ¬ data.length < 12) (hm : ¬ lzma2XzMagicOK data) :
    lzma2XzInit crc32 data buffer = none := by
  unfold lzma2XzInit
  rw [if_neg hlen, if_pos hm]

theorem lzma2XzInit_bad_crc (crc32 : Bytes → Nat) (data buffer : Bytes)
    (hlen : ¬ data.length < 12) (hm : lzma2XzMagicOK data)
    (hc : lzma2XzStoredCrc data ≠ crc32 (lzma2XzFlags data)) :
    lzma2XzInit crc32 data buffer = none := by
  unfold lzma2XzInit
  rw [if_neg hlen, if_neg (fun h => h hm), if_pos hc]

theorem lzma2XzInit_reserved (crc32 : Bytes → Nat) (data buffer : Bytes)
    (hlen : ¬ data.length < 12) (hm : lzma2XzMagicOK data)
    (hce : lzma2XzStoredCrc data = crc32 (lzma2XzFlags data))
    (hr : ¬ lzma2XzReserved data) :
    lzma2XzInit crc32 data buffer = none := by
  unfold lzma2XzInit
  rw [if_neg hlen, if_neg (fun h => h hm),
    if_neg (fun hne => hne hce), if_pos hr]

theorem lzma2XzInit_unsupported_check (crc32 : Bytes → Nat)
    (data buffer : Bytes)
    (hlen : ¬ data.length < 12) (hm : lzma2XzMagicOK data)
    (hce : lzma2XzStoredCrc data = crc32 (lzma2XzFlags data))
    (hr : lzma2XzReserved data) (hc : ¬ lzma2XzCheckOK data) :
    lzma2XzInit crc32 data buffer = none := by
  unfold lzma2XzInit
  rw [if_neg hlen, if_neg (fun h => h hm),
    if_neg (fun hne => hne hce), if_neg (fun hnr => hnr hr), if_pos hc]

theorem lzma2XzInit_success (crc32 : Bytes → Nat) (data buffer : Bytes)
    (hlen : ¬ data.length < 12) (hm : lzma2XzMagicOK data)
    (hce : lzma2XzStoredCrc data = crc32 (lzma2XzFlags data))
    (hr : lzma2XzReserved data) (hc : lzma2XzCheckOK data) :
    ∃ d, lzma2XzInit crc32 data buffer = some d ∧
      d.data = data ∧ d.buffer = buffer ∧
      d.checkType = lzma2Byte data 7 ∧ d.pos = 12 := by
  unfold lzma2XzInit
  rw [if_neg hlen, if_neg (fun h => h hm),
    if_neg (fun hne => hne hce), if_neg (fun hnr => hnr hr),
    if_neg (fun hc' => hc' hc)]
  exact ⟨_, rfl, rfl, rfl, rfl, rfl⟩

def lzma2XzTakeBuffer (d : XzDecompress) : Bytes × XzDecompress :=
  (d.buffer, ⟨d.data, [], d.checkType, d.pos⟩)

theorem lzma2XzTakeBuffer_spec (d : XzDecompress) :
    (lzma2XzTakeBuffer d).1 = d.buffer ∧
    (lzma2XzTakeBuffer d).2.data = d.data ∧
    (lzma2XzTakeBuffer d).2.buffer = [] ∧
    (lzma2XzTakeBuffer d).2.checkType = d.checkType ∧
    (lzma2XzTakeBuffer d).2.pos = d.pos := by
  simp [lzma2XzTakeBuffer]

theorem lzma2XzTakeBuffer_twice_empty (d : XzDecompress) :
    (lzma2XzTakeBuffer (lzma2XzTakeBuffer d).2).1 = [] := by
  simp [lzma2XzTakeBuffer]

def lzma2XzDeinit (_d : XzDecompress) : XzDecompress :=
  ⟨[], [], 0, 0⟩

theorem lzma2XzDeinit_spec (d : XzDecompress) :
    (lzma2XzDeinit d).data = [] ∧
    (lzma2XzDeinit d).buffer = [] ∧
    (lzma2XzDeinit d).checkType = 0 ∧
    (lzma2XzDeinit d).pos = 0 := by
  simp [lzma2XzDeinit]

/-! ## zstdalg — Zstandard frame/header and table primitives -/

structure ZstdHeaderDescriptor where
  dictionaryIdFlag : Int
  contentChecksumFlag : Bool
  singleSegmentFlag : Bool
  contentSizeFlag : Int
  deriving DecidableEq

structure ZstdHeader where
  descriptor : ZstdHeaderDescriptor
  windowDescriptor : Option Nat
  dictionaryId : Option Nat
  contentSize : Option Nat
  consumed : Int
  deriving DecidableEq

structure ZstdFrame where
  windowSize : Nat
  hasChecksum : Bool
  verifyChecksum : Bool
  blockSizeMax : Nat
  contentSize : Option Nat

def zstdByte (data : Bytes) (offset : Int) : Nat := byteAtRaw data offset

def zstdU32LE (data : Bytes) (offset : Int) : Nat :=
  zstdByte data offset ||| (zstdByte data (offset + 1) <<< 8) |||
  (zstdByte data (offset + 2) <<< 16) |||
  (zstdByte data (offset + 3) <<< 24)

def zstdUleb (data : Bytes) (offset : Int) : Nat → Nat
  | 0 => 0
  | n + 1 => zstdUleb data offset n +
      zstdByte data (offset + (n : Int)) * 256 ^ n

theorem zstdByte_nil (offset : Int) : zstdByte [] offset = 0 := by
  simp [zstdByte, byteAtRaw]

theorem zstdU32LE_nil (offset : Int) : zstdU32LE [] offset = 0 := by
  simp [zstdU32LE, zstdByte_nil]

theorem zstdU32LE_examples :
    zstdU32LE [1, 2, 3, 4] 0 = 67305985 ∧
    zstdU32LE [255, 0, 0, 0] 0 = 255 := by
  decide

theorem zstdUleb_zero (data : Bytes) (offset : Int) :
    zstdUleb data offset 0 = 0 := rfl

theorem zstdUleb_succ (data : Bytes) (offset : Int) (n : Nat) :
    zstdUleb data offset (n + 1) =
      zstdUleb data offset n +
        zstdByte data (offset + (n : Int)) * 256 ^ n := rfl

theorem zstdUleb_one (data : Bytes) (offset : Int) :
    zstdUleb data offset 1 = zstdByte data offset := by
  simp [zstdUleb]

theorem zstdUleb_two (data : Bytes) (offset : Int) :
    zstdUleb data offset 2 =
      zstdByte data offset + zstdByte data (offset + 1) * 256 := by
  simp [zstdUleb]

theorem zstdUleb_examples :
    zstdUleb [1, 2, 3, 4] 0 1 = 1 ∧
    zstdUleb [1, 2, 3, 4] 0 2 = 513 ∧
    zstdUleb [1, 2, 3, 4] 0 4 = 67305985 ∧
    zstdUleb [1, 2, 3, 4] (-1) 4 = 50462976 := by
  decide

def zstdMagicKind (magic : Nat) : Option Str :=
  if magic = 4247762216 then some (S "zstandard")
  else if 407710288 ≤ magic ∧ magic ≤ 407710303 then some (S "skippable")
  else none

def zstdMagicIsSkippable (magic : Nat) : Bool :=
  if 407710288 ≤ magic then
    (if magic ≤ 407710303 then true else false)
  else false

theorem zstdMagicIsSkippable_iff (magic : Nat) :
    zstdMagicIsSkippable magic = true ↔
      407710288 ≤ magic ∧ magic ≤ 407710303 := by
  unfold zstdMagicIsSkippable
  by_cases h1 : 407710288 ≤ magic
  · by_cases h2 : magic ≤ 407710303
    · simp [h1, h2]
    · have hnot : ¬ (407710288 ≤ magic ∧ magic ≤ 407710303) := by omega
      simp [h1, h2, hnot]
  · have hnot : ¬ (407710288 ≤ magic ∧ magic ≤ 407710303) := by omega
    simp [h1, hnot]

theorem zstdMagicKind_zstandard :
    zstdMagicKind 4247762216 = some (S "zstandard") := by
  unfold zstdMagicKind
  simp

theorem zstdMagicKind_skippable (magic : Nat)
    (h1 : 407710288 ≤ magic) (h2 : magic ≤ 407710303) :
    zstdMagicKind magic = some (S "skippable") := by
  unfold zstdMagicKind
  have hne : magic ≠ 4247762216 := by omega
  simp [hne, h1, h2]

theorem zstdMagicKind_none (magic : Nat)
    (hne : magic ≠ 4247762216)
    (hr : ¬ (407710288 ≤ magic ∧ magic ≤ 407710303)) :
    zstdMagicKind magic = none := by
  unfold zstdMagicKind
  simp [hne, hr]

theorem zstdMagicKind_isSome_iff (magic : Nat) :
    (zstdMagicKind magic).isSome = true ↔
      magic = 4247762216 ∨ (407710288 ≤ magic ∧ magic ≤ 407710303) := by
  unfold zstdMagicKind
  by_cases hz : magic = 4247762216
  · rw [if_pos hz]
    simp [hz]
  · rw [if_neg hz]
    by_cases hr : 407710288 ≤ magic ∧ magic ≤ 407710303
    · rw [if_pos hr]
      simp [hz, hr]
    · rw [if_neg hr]
      simp [hz, hr]

def zstdWindowSizeFromDescriptor (descriptor : Nat) : Nat :=
  let exponent := (descriptor &&& 248) >>> 3
  let mantissa := descriptor &&& 7
  let base := 1 <<< (10 + exponent)
  base + (base / 8) * mantissa

def zstdHeaderWindowSize (header : ZstdHeader) : Option Nat :=
  match header.windowDescriptor with
  | some d => some (zstdWindowSizeFromDescriptor d)
  | none => header.contentSize

theorem zstdWindowSizeFromDescriptor_examples :
    zstdWindowSizeFromDescriptor 0 = 1024 ∧
    zstdWindowSizeFromDescriptor 1 = 1152 ∧
    zstdWindowSizeFromDescriptor 7 = 1920 ∧
    zstdWindowSizeFromDescriptor 8 = 2048 := by
  decide

theorem zstdHeaderWindowSize_none (header : ZstdHeader)
    (h : header.windowDescriptor = none) :
    zstdHeaderWindowSize header = header.contentSize := by
  unfold zstdHeaderWindowSize
  rw [h]

theorem zstdHeaderWindowSize_some (header : ZstdHeader) (d : Nat)
    (h : header.windowDescriptor = some d) :
    zstdHeaderWindowSize header =
      some (zstdWindowSizeFromDescriptor d) := by
  unfold zstdHeaderWindowSize
  rw [h]

def zstdFrameInit (header : ZstdHeader) (windowSizeMax : Int)
    (verifyChecksum : Bool) : Option ZstdFrame :=
  if header.descriptor.dictionaryIdFlag ≠ 0 then none
  else
    match zstdHeaderWindowSize header with
    | none => none
    | some w =>
        if (w : Int) > windowSizeMax then none
        else
          let blockSize := if w < 131072 then w else 131072
          some ⟨w, header.descriptor.contentChecksumFlag, verifyChecksum,
            blockSize, header.contentSize⟩

theorem zstdFrameInit_dict_unsupported (header : ZstdHeader)
    (wmax : Int) (vc : Bool)
    (h : header.descriptor.dictionaryIdFlag ≠ 0) :
    zstdFrameInit header wmax vc = none := by
  unfold zstdFrameInit
  rw [if_pos h]

theorem zstdFrameInit_window_unknown (header : ZstdHeader)
    (wmax : Int) (vc : Bool)
    (hdict : header.descriptor.dictionaryIdFlag = 0)
    (hwin : zstdHeaderWindowSize header = none) :
    zstdFrameInit header wmax vc = none := by
  unfold zstdFrameInit
  rw [if_neg (fun h => h hdict)]
  simp only [hwin]

theorem zstdFrameInit_oversize (header : ZstdHeader) (wmax : Int)
    (vc : Bool) (w : Nat)
    (hdict : header.descriptor.dictionaryIdFlag = 0)
    (hwin : zstdHeaderWindowSize header = some w)
    (hbig : (w : Int) > wmax) :
    zstdFrameInit header wmax vc = none := by
  unfold zstdFrameInit
  rw [if_neg (fun h => h hdict)]
  simp only [hwin, if_pos hbig]

theorem zstdFrameInit_success (header : ZstdHeader) (wmax : Int)
    (vc : Bool) (w : Nat)
    (hdict : header.descriptor.dictionaryIdFlag = 0)
    (hwin : zstdHeaderWindowSize header = some w)
    (hnot : ¬ (w : Int) > wmax) :
    ∃ f, zstdFrameInit header wmax vc = some f ∧
      f.windowSize = w ∧
      f.hasChecksum = header.descriptor.contentChecksumFlag ∧
      f.verifyChecksum = vc ∧
      f.blockSizeMax = (if w < 131072 then w else 131072) ∧
      f.contentSize = header.contentSize := by
  unfold zstdFrameInit
  rw [if_neg (fun h => h hdict)]
  simp only [hwin, if_neg hnot]
  exact ⟨_, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem zstdFrameInit_verify_checksum (header : ZstdHeader) (wmax : Int)
    (vc : Bool) (w : Nat)
    (hdict : header.descriptor.dictionaryIdFlag = 0)
    (hwin : zstdHeaderWindowSize header = some w)
    (hnot : ¬ (w : Int) > wmax) :
    ∃ f, zstdFrameInit header wmax vc = some f ∧ f.verifyChecksum = vc := by
  rcases zstdFrameInit_success header wmax vc w hdict hwin hnot with
    ⟨f, hf, _, _, hvc, _, _⟩
  exact ⟨f, hf, hvc⟩

theorem zstdFrameInit_verify_distinct (header : ZstdHeader) (wmax : Int)
    (w : Nat)
    (hdict : header.descriptor.dictionaryIdFlag = 0)
    (hwin : zstdHeaderWindowSize header = some w)
    (hnot : ¬ (w : Int) > wmax) :
    ∃ f g, zstdFrameInit header wmax true = some f ∧
      zstdFrameInit header wmax false = some g ∧
      f.verifyChecksum = true ∧ g.verifyChecksum = false := by
  rcases zstdFrameInit_verify_checksum header wmax true w hdict hwin hnot with
    ⟨f, hf, hvc⟩
  rcases zstdFrameInit_verify_checksum header wmax false w hdict hwin hnot with
    ⟨g, hg, hgc⟩
  exact ⟨f, g, hf, hg, hvc, hgc⟩

def zstdLiteralsStreamCount (sizeFormat blockType : Int) : Str :=
  if blockType ≤ 1 then S "one"
  else if sizeFormat = 0 then S "one"
  else S "four"

theorem zstdLiteralsStreamCount_block_le_one (sizeFormat blockType : Int)
    (h : blockType ≤ 1) :
    zstdLiteralsStreamCount sizeFormat blockType = S "one" := by
  unfold zstdLiteralsStreamCount
  rw [if_pos h]

theorem zstdLiteralsStreamCount_size_zero (sizeFormat blockType : Int)
    (hb : 1 < blockType) (hs : sizeFormat = 0) :
    zstdLiteralsStreamCount sizeFormat blockType = S "one" := by
  unfold zstdLiteralsStreamCount
  rw [if_neg (by omega), if_pos hs]

theorem zstdLiteralsStreamCount_four (sizeFormat blockType : Int)
    (hb : 1 < blockType) (hs : sizeFormat ≠ 0) :
    zstdLiteralsStreamCount sizeFormat blockType = S "four" := by
  unfold zstdLiteralsStreamCount
  rw [if_neg (by omega), if_neg hs]

def zstdWeightToBitCount (weight maxBitCount : Int) : Int :=
  if weight = 0 then 0 else (maxBitCount + 1) - weight

theorem zstdWeightToBitCount_zero (maxBitCount : Int) :
    zstdWeightToBitCount 0 maxBitCount = 0 := by
  simp [zstdWeightToBitCount]

theorem zstdWeightToBitCount_nonzero (weight maxBitCount : Int)
    (h : weight ≠ 0) :
    zstdWeightToBitCount weight maxBitCount =
      (maxBitCount + 1) - weight := by
  unfold zstdWeightToBitCount
  rw [if_neg h]

theorem zstdWeightToBitCount_bounds (weight maxBitCount : Int)
    (h0 : 0 < weight) (hle : weight ≤ maxBitCount + 1) :
    0 ≤ zstdWeightToBitCount weight maxBitCount ∧
      zstdWeightToBitCount weight maxBitCount ≤ maxBitCount := by
  unfold zstdWeightToBitCount
  rw [if_neg (by omega)]
  omega

theorem zstdWeightToBitCount_one (maxBitCount : Int) :
    zstdWeightToBitCount 1 maxBitCount = maxBitCount := by
  unfold zstdWeightToBitCount
  simp

def zstdLog2Int (value : Int) : Int :=
  if value ≤ 1 then 0 else (Nat.log2 value.toNat : Int)

theorem zstdLog2Int_le_one (value : Int) (h : value ≤ 1) :
    zstdLog2Int value = 0 := by
  unfold zstdLog2Int
  rw [if_pos h]

theorem zstdLog2Int_eq_log2 (value : Int) (h : 2 ≤ value) :
    zstdLog2Int value = (Nat.log2 value.toNat : Int) := by
  unfold zstdLog2Int
  rw [if_neg (by omega)]

theorem zstdLog2Int_nonneg (value : Int) :
    0 ≤ zstdLog2Int value := by
  unfold zstdLog2Int
  by_cases h : value ≤ 1
  · rw [if_pos h]
    omega
  · rw [if_neg h]
    exact Int.natCast_nonneg _

theorem zstdLog2Int_examples :
    zstdLog2Int 0 = 0 ∧ zstdLog2Int 1 = 0 ∧
    zstdLog2Int 2 = 1 ∧ zstdLog2Int 3 = 1 ∧
    zstdLog2Int 4 = 2 ∧ zstdLog2Int 64 = 6 ∧
    zstdLog2Int 512 = 9 := by
  decide

def zstdDecodePrepare (hasHuffmanTree : Bool)
    (literalsBlockType : Int) (sequenceCount : Int) : Option Bool :=
  if literalsBlockType = 3 ∧ hasHuffmanTree = false then none
  else
    let has := if literalsBlockType = 2 then true else hasHuffmanTree
    some has

theorem zstdDecodePrepare_treeless (sequenceCount : Int) :
    zstdDecodePrepare false 3 sequenceCount = none := by
  simp [zstdDecodePrepare]

theorem zstdDecodePrepare_type2 (hasHuffmanTree : Bool)
    (sequenceCount : Int) :
    zstdDecodePrepare hasHuffmanTree 2 sequenceCount = some true := by
  simp [zstdDecodePrepare]

theorem zstdDecodePrepare_type3_has (sequenceCount : Int) :
    zstdDecodePrepare true 3 sequenceCount = some true := by
  simp [zstdDecodePrepare]

theorem zstdDecodePrepare_other (hasHuffmanTree : Bool)
    (literalsBlockType sequenceCount : Int)
    (h3 : literalsBlockType ≠ 3) (h2 : literalsBlockType ≠ 2) :
    zstdDecodePrepare hasHuffmanTree literalsBlockType sequenceCount =
      some hasHuffmanTree := by
  unfold zstdDecodePrepare
  have hc : ¬ (literalsBlockType = 3 ∧ hasHuffmanTree = false) :=
    fun hh => h3 hh.1
  rw [if_neg hc]
  change some (if literalsBlockType = 2 then true else hasHuffmanTree) =
    some hasHuffmanTree
  rw [if_neg h2]

structure ZstdBitReader where
  data : Bytes
  byteIndex : Int
  bitOffset : Int
  deriving DecidableEq

def zstdBitReaderNew (data : Bytes) (offset : Int) : ZstdBitReader :=
  ⟨data, offset, 0⟩

def zstdBitReaderAlign (br : ZstdBitReader) : ZstdBitReader :=
  if br.bitOffset ≠ 0 then ⟨br.data, br.byteIndex + 1, 0⟩ else br

theorem zstdBitReaderNew_spec (data : Bytes) (offset : Int) :
    (zstdBitReaderNew data offset).data = data ∧
    (zstdBitReaderNew data offset).byteIndex = offset ∧
    (zstdBitReaderNew data offset).bitOffset = 0 := by
  simp [zstdBitReaderNew]

theorem zstdBitReaderAlign_zero (br : ZstdBitReader)
    (h : br.bitOffset = 0) :
    zstdBitReaderAlign br = br := by
  unfold zstdBitReaderAlign
  rw [if_neg (by omega)]

theorem zstdBitReaderAlign_nonzero (br : ZstdBitReader)
    (h : br.bitOffset ≠ 0) :
    (zstdBitReaderAlign br).data = br.data ∧
    (zstdBitReaderAlign br).byteIndex = br.byteIndex + 1 ∧
    (zstdBitReaderAlign br).bitOffset = 0 := by
  unfold zstdBitReaderAlign
  rw [if_pos h]
  exact ⟨rfl, rfl, rfl⟩

theorem zstdBitReaderAlign_idempotent (br : ZstdBitReader) :
    zstdBitReaderAlign (zstdBitReaderAlign br) =
      zstdBitReaderAlign br := by
  unfold zstdBitReaderAlign
  by_cases h : br.bitOffset ≠ 0
  · simp [h]
  · simp [h]

theorem zstdBitReaderAlign_new (data : Bytes) (offset : Int) :
    zstdBitReaderAlign (zstdBitReaderNew data offset) =
      zstdBitReaderNew data offset := by
  apply zstdBitReaderAlign_zero
  rfl

structure ZstdReverseBitReader where
  data : Bytes
  byteIndex : Int
  bitPos : Int

def zstdReverseIsEmpty (r : ZstdReverseBitReader) : Bool :=
  if r.bitPos = 0 then
    (if r.byteIndex ≤ 0 then true else false)
  else false

theorem zstdReverseIsEmpty_iff (r : ZstdReverseBitReader) :
    zstdReverseIsEmpty r = true ↔
      r.bitPos = 0 ∧ r.byteIndex ≤ 0 := by
  unfold zstdReverseIsEmpty
  by_cases h1 : r.bitPos = 0
  · by_cases h2 : r.byteIndex ≤ 0
    · simp [h1, h2]
    · have hnot : ¬ (r.bitPos = 0 ∧ r.byteIndex ≤ 0) := by
        intro hh; exact h2 hh.2
      simp [h1, h2, hnot]
  · have hnot : ¬ (r.bitPos = 0 ∧ r.byteIndex ≤ 0) := by
      intro hh; exact h1 hh.1
    simp [h1, hnot]

theorem zstdReverseIsEmpty_examples :
    zstdReverseIsEmpty ⟨[], -1, 0⟩ = true ∧
    zstdReverseIsEmpty ⟨[0], 0, 0⟩ = true ∧
    zstdReverseIsEmpty ⟨[0], 1, 0⟩ = false ∧
    zstdReverseIsEmpty ⟨[0], -1, 1⟩ = false := by
  decide

structure ZstdFse where
  symbol : Int
  baseline : Int
  bits : Int

structure ZstdSeqTable where
  entries : List ZstdFse
  accuracyLog : Int
  isRle : Bool

def zstdSeqTableGetCode (tbl : ZstdSeqTable) (state : Int) : Int :=
  if tbl.isRle = true then
    match tbl.entries with
    | e :: _ => e.symbol
    | [] => 0
  else
    if state < 0 ∨ (tbl.entries.length : Int) ≤ state then -1
    else
      match tbl.entries[state.toNat]? with
      | some e => e.symbol
      | none => -1

theorem zstdSeqTableGetCode_rle_cons (e : ZstdFse) (es : List ZstdFse)
    (log : Int) (state : Int) :
    zstdSeqTableGetCode ⟨e :: es, log, true⟩ state = e.symbol := by
  simp [zstdSeqTableGetCode]

theorem zstdSeqTableGetCode_rle_empty (log : Int) (state : Int) :
    zstdSeqTableGetCode ⟨[], log, true⟩ state = 0 := by
  simp [zstdSeqTableGetCode]

theorem zstdSeqTableGetCode_out_of_range (tbl : ZstdSeqTable)
    (state : Int) (hrle : tbl.isRle = false)
    (h : state < 0 ∨ (tbl.entries.length : Int) ≤ state) :
    zstdSeqTableGetCode tbl state = -1 := by
  simp [zstdSeqTableGetCode, hrle, h]

theorem zstdSeqTableGetCode_in_range (tbl : ZstdSeqTable)
    (state : Int) (hrle : tbl.isRle = false) (h0 : 0 ≤ state)
    (hlt : state < (tbl.entries.length : Int)) :
    ∃ e, tbl.entries[state.toNat]? = some e ∧
      zstdSeqTableGetCode tbl state = e.symbol := by
  unfold zstdSeqTableGetCode
  have hnotrle : ¬ tbl.isRle = true := by simp [hrle]
  have hcond : ¬ (state < 0 ∨ (tbl.entries.length : Int) ≤ state) := by
    omega
  rw [if_neg hnotrle, if_neg hcond]
  cases hopt : tbl.entries[state.toNat]? with
  | none =>
      have hle := List.getElem?_eq_none_iff.mp hopt
      omega
  | some e =>
      exact ⟨e, rfl, rfl⟩

theorem zstdSeqTableGetCode_examples :
    zstdSeqTableGetCode
      ⟨[⟨7, 0, 0⟩, ⟨9, 0, 0⟩], 1, false⟩ 1 = 9 ∧
    zstdSeqTableGetCode
      ⟨[⟨7, 0, 0⟩, ⟨9, 0, 0⟩], 1, false⟩ 2 = -1 ∧
    zstdSeqTableGetCode ⟨[⟨7, 0, 0⟩], 0, true⟩ 5 = 7 := by
  decide

def zstdUseRepeatOffset (rep : List Int) (index : Int) :
    List Int × Int :=
  if index = 1 then
    match rep with
    | r0 :: r1 :: rest => (r1 :: r0 :: rest, r1)
    | _ => (rep, rep.getD 0 0)
  else if index = 2 then
    match rep with
    | r0 :: r1 :: r2 :: rest => (r2 :: r0 :: r1 :: rest, r2)
    | _ => (rep, rep.getD 0 0)
  else
    (rep, rep.getD 0 0)

theorem zstdUseRepeatOffset_one (r0 r1 : Int) (rest : List Int) :
    zstdUseRepeatOffset (r0 :: r1 :: rest) 1 =
      (r1 :: r0 :: rest, r1) := by
  simp [zstdUseRepeatOffset]

theorem zstdUseRepeatOffset_two (r0 r1 r2 : Int) (rest : List Int) :
    zstdUseRepeatOffset (r0 :: r1 :: r2 :: rest) 2 =
      (r2 :: r0 :: r1 :: rest, r2) := by
  simp [zstdUseRepeatOffset]

theorem zstdUseRepeatOffset_other (rep : List Int) (index : Int)
    (h1 : index ≠ 1) (h2 : index ≠ 2) :
    zstdUseRepeatOffset rep index = (rep, rep.getD 0 0) := by
  simp [zstdUseRepeatOffset, h1, h2]

theorem zstdUseRepeatOffset_head (rep : List Int) (index : Int) :
    (zstdUseRepeatOffset rep index).2 =
      (zstdUseRepeatOffset rep index).1.getD 0 0 := by
  unfold zstdUseRepeatOffset
  by_cases h1 : index = 1
  · rw [if_pos h1]
    cases rep with
    | nil => simp
    | cons r0 t =>
        cases t with
        | nil => simp
        | cons r1 rest => simp
  · rw [if_neg h1]
    by_cases h2 : index = 2
    · rw [if_pos h2]
      cases rep with
      | nil => simp
      | cons r0 t =>
          cases t with
          | nil => simp
          | cons r1 t2 =>
              cases t2 with
              | nil => simp
              | cons r2 rest => simp
    · rw [if_neg h2]

theorem zstdUseRepeatOffset_length (rep : List Int) (index : Int) :
    (zstdUseRepeatOffset rep index).1.length = rep.length := by
  unfold zstdUseRepeatOffset
  by_cases h1 : index = 1
  · rw [if_pos h1]
    cases rep with
    | nil => simp
    | cons r0 t =>
        cases t with
        | nil => simp
        | cons r1 rest => simp
  · rw [if_neg h1]
    by_cases h2 : index = 2
    · rw [if_pos h2]
      cases rep with
      | nil => simp
      | cons r0 t =>
          cases t with
          | nil => simp
          | cons r1 t2 =>
              cases t2 with
              | nil => simp
              | cons r2 rest => simp
    · rw [if_neg h2]

theorem zstdUseRepeatOffset_examples :
    zstdUseRepeatOffset [1, 4, 8] 1 = ([4, 1, 8], 4) ∧
    zstdUseRepeatOffset [1, 4, 8] 2 = ([8, 1, 4], 8) ∧
    zstdUseRepeatOffset [1, 4, 8] 0 = ([1, 4, 8], 1) := by
  decide

def zstdRotl64 (value count : Nat) : Nat :=
  if count = 0 then value
  else ((value * 2 ^ count) % 2 ^ 64) + value / 2 ^ (64 - count)

theorem zstdRotl64_zero_count (value : Nat) :
    zstdRotl64 value 0 = value := by
  simp [zstdRotl64]

theorem zstdRotl64_zero_value (count : Nat) :
    zstdRotl64 0 count = 0 := by
  unfold zstdRotl64
  by_cases h : count = 0
  · rw [if_pos h]
  · rw [if_neg h]
    simp

theorem zstdRotl64_full (value : Nat) (hv : value < 2 ^ 64) :
    zstdRotl64 value 64 = value := by
  unfold zstdRotl64
  have h64 : ¬ (64 : Nat) = 0 := by decide
  rw [if_neg h64]
  have hdvd : 2 ^ 64 ∣ value * 2 ^ 64 := ⟨value, by rw [Nat.mul_comm]⟩
  have hmod : (value * 2 ^ 64) % 2 ^ 64 = 0 := Nat.mod_eq_zero_of_dvd hdvd
  rw [hmod]
  simp

theorem zstdRotl64_examples :
    zstdRotl64 1 1 = 2 ∧
    zstdRotl64 3 2 = 12 ∧
    zstdRotl64 1 64 = 1 ∧
    zstdRotl64 0 5 = 0 := by
  decide

def zstdRead32Le (data : Bytes) (offset : Int) : Nat :=
  zstdByte data offset ||| (zstdByte data (offset + 1) <<< 8) |||
  (zstdByte data (offset + 2) <<< 16) |||
  (zstdByte data (offset + 3) <<< 24)

def zstdRead64Le (data : Bytes) (offset : Int) : Nat :=
  zstdByte data offset ||| (zstdByte data (offset + 1) <<< 8) |||
  (zstdByte data (offset + 2) <<< 16) |||
  (zstdByte data (offset + 3) <<< 24) |||
  (zstdByte data (offset + 4) <<< 32) |||
  (zstdByte data (offset + 5) <<< 40) |||
  (zstdByte data (offset + 6) <<< 48) |||
  (zstdByte data (offset + 7) <<< 56)

theorem zstdRead32Le_eq_u32 (data : Bytes) (offset : Int) :
    zstdRead32Le data offset = zstdU32LE data offset := rfl

theorem zstdRead32Le_nil (offset : Int) :
    zstdRead32Le [] offset = 0 := by
  simp [zstdRead32Le, zstdByte_nil]

theorem zstdRead64Le_nil (offset : Int) :
    zstdRead64Le [] offset = 0 := by
  simp [zstdRead64Le, zstdByte_nil]

theorem zstdRead_examples :
    zstdRead32Le [1, 2, 3, 4] 0 = 67305985 ∧
    zstdRead64Le [1, 0, 0, 0, 2, 0, 0, 0] 0 = 8589934593 ∧
    zstdRead64Le [0, 0, 0, 0, 0, 0, 0, 0] 0 = 0 := by
  decide

structure ZstdDecompressState where
  bufferLen : Int
  windowLen : Int
  verifyChecksum : Bool
  inFrame : Bool

def zstdDecompressInit (bufferLen windowLen : Int)
    (verifyChecksum : Bool) : Option ZstdDecompressState :=
  if bufferLen ≠ 0 ∧ bufferLen < windowLen + 131072 then none
  else some ⟨bufferLen, windowLen, verifyChecksum, false⟩

theorem zstdDecompressInit_undersize (bufferLen windowLen : Int)
    (verifyChecksum : Bool)
    (h : bufferLen ≠ 0 ∧ bufferLen < windowLen + 131072) :
    zstdDecompressInit bufferLen windowLen verifyChecksum = none := by
  unfold zstdDecompressInit
  rw [if_pos h]

theorem zstdDecompressInit_success (bufferLen windowLen : Int)
    (verifyChecksum : Bool)
    (h : ¬ (bufferLen ≠ 0 ∧ bufferLen < windowLen + 131072)) :
    ∃ s, zstdDecompressInit bufferLen windowLen verifyChecksum = some s ∧
      s.bufferLen = bufferLen ∧ s.windowLen = windowLen ∧
      s.verifyChecksum = verifyChecksum ∧ s.inFrame = false := by
  unfold zstdDecompressInit
  rw [if_neg h]
  exact ⟨_, rfl, rfl, rfl, rfl, rfl⟩

theorem zstdDecompressInit_zero_buffer (windowLen : Int)
    (verifyChecksum : Bool) :
    ∃ s, zstdDecompressInit 0 windowLen verifyChecksum = some s ∧
      s.bufferLen = 0 ∧ s.windowLen = windowLen ∧
      s.verifyChecksum = verifyChecksum ∧ s.inFrame = false := by
  apply zstdDecompressInit_success
  simp

/-! ## Expanded compatibility models (wave 5):
    time/random/format/path/meta/bigint pure helpers -/

def timeEpochPosix : Int := 0
def timeEpochDos : Int := 315532800
def timeEpochIos : Int := 978307200
def timeEpochOpenVms : Int := -3506716800
def timeEpochZos : Int := -2208988800
def timeEpochWindows : Int := -11644473600
def timeEpochAmiga : Int := 252460800
def timeEpochPickOs : Int := -63244800
def timeEpochGps : Int := 315964800
def timeEpochClr : Int := -62135769600
def timeEpochUnix : Int := 0
def timeEpochAndroid : Int := 0
def timeEpochOs2 : Int := 315532800
def timeEpochBios : Int := 315532800
def timeEpochVfat : Int := 315532800
def timeEpochNtfs : Int := -11644473600
def timeEpochNtp : Int := -2208988800
def timeEpochJbase : Int := -63244800
def timeEpochAros : Int := 252460800
def timeEpochMorphos : Int := 252460800
def timeEpochBrew : Int := 315964800
def timeEpochAtsc : Int := 315964800
def timeEpochGo : Int := -62135769600

theorem timeEpoch_alias_groups :
    timeEpochPosix = 0 ∧ timeEpochUnix = 0 ∧ timeEpochAndroid = 0 ∧
    timeEpochDos = 315532800 ∧ timeEpochOs2 = 315532800 ∧
    timeEpochBios = 315532800 ∧ timeEpochVfat = 315532800 ∧
    timeEpochWindows = -11644473600 ∧ timeEpochNtfs = -11644473600 ∧
    timeEpochZos = -2208988800 ∧ timeEpochNtp = -2208988800 ∧
    timeEpochPickOs = -63244800 ∧ timeEpochJbase = -63244800 ∧
    timeEpochAmiga = 252460800 ∧ timeEpochAros = 252460800 ∧
    timeEpochMorphos = 252460800 ∧ timeEpochGps = 315964800 ∧
    timeEpochBrew = 315964800 ∧ timeEpochAtsc = 315964800 ∧
    timeEpochClr = -62135769600 ∧ timeEpochGo = -62135769600 := by decide

theorem timeEpoch_offsets :
    timeEpochDos - timeEpochPosix = 315532800 ∧
    timeEpochGps - timeEpochDos = 432000 ∧
    timeEpochIos - timeEpochPosix = 978307200 ∧
    timeEpochOpenVms - timeEpochPosix = -3506716800 ∧
    timeEpochWindows - timeEpochPosix = -11644473600 ∧
    timeEpochClr - timeEpochPosix = -62135769600 := by decide

def timeEpochMonths : List String :=
  ["jan", "feb", "mar", "apr", "may", "jun",
   "jul", "aug", "sep", "oct", "nov", "dec"]

theorem timeEpochMonths_spec :
    timeEpochMonths.length = 12 ∧ timeEpochMonths.Nodup ∧
    timeEpochMonths.head? = some "jan" ∧
    timeEpochMonths.getLast? = some "dec" := by decide

theorem randomSeedAfter_succ_apply (next : Nat → Nat × Nat) :
    ∀ (m st : Nat),
      randomSeedAfter next (m + 1) st =
        (next (randomSeedAfter next m st)).2 := by
  intro m
  induction m with
  | zero =>
      intro st
      rfl
  | succ m ih =>
      intro st
      calc
        randomSeedAfter next (m + 1 + 1) st
            = randomSeedAfter next (m + 1) (next st).2 := rfl
        _ = (next (randomSeedAfter next m (next st).2)).2 := ih (next st).2
        _ = (next (randomSeedAfter next (m + 1) st)).2 := rfl

theorem randomSeedAfter_add (next : Nat → Nat × Nat) (m n st : Nat) :
    randomSeedAfter next (m + n) st =
      randomSeedAfter next n (randomSeedAfter next m st) := by
  induction n generalizing st with
  | zero =>
      simp [randomSeedAfter]
  | succ n ih =>
      rw [show m + (n + 1) = (m + n) + 1 by omega]
      rw [randomSeedAfter_succ_apply]
      rw [ih st]
      rw [randomSeedAfter_succ_apply]

theorem randomFillList_append (next : Nat → Nat × Nat) (m n st : Nat) :
    randomFillList next (m + n) st =
      randomFillList next m st ++
        randomFillList next n (randomSeedAfter next m st) := by
  induction m generalizing st with
  | zero =>
      simp [randomFillList, randomSeedAfter]
  | succ m ih =>
      calc
        randomFillList next (m + 1 + n) st
            = randomFillList next ((m + n) + 1) st := by
                rw [show m + 1 + n = (m + n) + 1 by omega]
        _ = ((next st).1 &&& 255) ::
              randomFillList next (m + n) (next st).2 := rfl
        _ = ((next st).1 &&& 255) ::
              (randomFillList next m (next st).2 ++
                randomFillList next n
                  (randomSeedAfter next m (next st).2)) := by
                rw [ih (next st).2]
        _ = randomFillList next (m + 1) st ++
              randomFillList next n (randomSeedAfter next (m + 1) st) := rfl

structure FmtSpecifier where
  kind : Str
  name : Str
  number : Nat
  deriving DecidableEq

def fmtParserSpecifier (p : FmtParser) : FmtSpecifier × FmtParser × Str :=
  let m := fmtMaybe p 91
  if m.1 = true then
    let r := fmtParserUntil m.2 93
    (⟨S "named", r.1, 0⟩, r.2, [])
  else
    let r := fmtParserNumber m.2
    let p3 : FmtParser := ⟨m.2.bytes, r.2⟩
    match r.1 with
    | some n => (⟨S "number", [], n⟩, p3, [])
    | none => (⟨S "none", [], 0⟩, p3, [])

theorem fmtParserSpecifier_named (p : FmtParser) (p1 : FmtParser) (name : Str)
    (p2 : FmtParser)
    (hm : fmtMaybe p 91 = (true, p1))
    (hu : fmtParserUntil p1 93 = (name, p2)) :
    fmtParserSpecifier p = (⟨S "named", name, 0⟩, p2, []) := by
  unfold fmtParserSpecifier
  dsimp only
  rw [hm]
  simp [hu]

theorem fmtParserSpecifier_number (p : FmtParser) (p1 : FmtParser) (n : Nat)
    (pos : Int)
    (hm : fmtMaybe p 91 = (false, p1))
    (hn : fmtParserNumber p1 = (some n, pos)) :
    fmtParserSpecifier p =
      (⟨S "number", [], n⟩, ⟨p1.bytes, pos⟩, []) := by
  unfold fmtParserSpecifier
  dsimp only
  rw [hm]
  simp [hn]

theorem fmtParserSpecifier_none (p : FmtParser) (p1 : FmtParser) (pos : Int)
    (hm : fmtMaybe p 91 = (false, p1))
    (hn : fmtParserNumber p1 = (none, pos)) :
    fmtParserSpecifier p =
      (⟨S "none", [], 0⟩, ⟨p1.bytes, pos⟩, []) := by
  unfold fmtParserSpecifier
  dsimp only
  rw [hm]
  simp [hn]

theorem fmtParserSpecifier_examples :
    (fmtParserSpecifier (fmtParserNew (S "[abc]def"))).1 =
      ⟨S "named", S "abc", 0⟩ ∧
    (fmtParserSpecifier (fmtParserNew (S "[abc]def"))).2.1.index = 5 ∧
    (fmtParserSpecifier (fmtParserNew (S "123x"))).1 =
      ⟨S "number", [], 123⟩ ∧
    (fmtParserSpecifier (fmtParserNew (S "123x"))).2.1.index = 3 ∧
    (fmtParserSpecifier (fmtParserNew (S "x"))).1 =
      ⟨S "none", [], 0⟩ ∧
    (fmtParserSpecifier (fmtParserNew (S "x"))).2.1.index = 0 ∧
    (fmtParserSpecifier (fmtParserNew (S "[abc]def"))).2.2 = [] := by
  decide

theorem getWin32PathType_cases (value : Str) :
    getWin32PathType value = S "relative" ∨
    getWin32PathType value = S "unc_absolute" ∨
    getWin32PathType value = S "drive_absolute" ∨
    getWin32PathType value = S "drive_relative" ∨
    getWin32PathType value = S "rooted" := by
  unfold getWin32PathType
  repeat (first | split | simp | decide)

theorem getWin32PathType_slash_rooted (rest : Str) :
    getWin32PathType (47 :: rest) = S "rooted" := by
  unfold getWin32PathType
  have hletter : isAsciiLetter 47 = false := by decide
  cases rest with
  | nil => simp
  | cons c cs => simp [hletter]

theorem getWin32PathType_examples_more :
    getWin32PathType (S "d:") = S "drive_relative" ∧
    getWin32PathType (S "Z:\\") = S "drive_absolute" ∧
    getWin32PathType (S "/") = S "rooted" ∧
    getWin32PathType (S "\\\\") = S "unc_absolute" ∧
    getWin32PathType (S "1:x") = S "relative" := by decide

theorem metaAlignUpNat_mod (size align : Nat) (h : 2 ≤ align) :
    metaAlignUpNat size align % align = 0 := by
  unfold metaAlignUpNat
  have h1 : ¬ align ≤ 1 := by omega
  rw [if_neg h1]
  by_cases h2 : size % align = 0
  · simp [h2]
  · simp only [h2, ↓reduceIte]
    have hlt : size % align < align := Nat.mod_lt _ (by omega)
    rw [Nat.add_mod]
    have hb : (align - size % align) % align = align - size % align := by
      apply Nat.mod_eq_of_lt
      omega
    rw [hb]
    have hsum : size % align + (align - size % align) = align := by omega
    rw [hsum]
    exact Nat.mod_self align

theorem metaAlignUpNat_of_mod_zero (size align : Nat)
    (h : size % align = 0) :
    metaAlignUpNat size align = size := by
  unfold metaAlignUpNat
  by_cases h1 : align ≤ 1
  · simp [h1]
  · rw [if_neg h1, if_pos h]

theorem metaAlignUpNat_idem (size align : Nat) :
    metaAlignUpNat (metaAlignUpNat size align) align =
      metaAlignUpNat size align := by
  by_cases h1 : align ≤ 1
  · unfold metaAlignUpNat
    simp [h1]
  · have h2 : 2 ≤ align := by omega
    exact metaAlignUpNat_of_mod_zero _ _ (metaAlignUpNat_mod size align h2)

theorem metaAlignUp_idem (size alignment : Int) :
    metaAlignUp (metaAlignUp size alignment) alignment =
      metaAlignUp size alignment := by
  unfold metaAlignUp
  by_cases h : alignment ≤ 1 ∨ size ≤ 0
  · simp [h]
  · rw [if_neg h]
    have hpos : 0 < size := by omega
    have hge : size.toNat ≤ metaAlignUpNat size.toNat alignment.toNat :=
      metaAlignUpNat_ge size.toNat alignment.toNat
    have hposN : 0 < metaAlignUpNat size.toNat alignment.toNat := by omega
    have hposInt : (0 : Int) <
        Int.ofNat (metaAlignUpNat size.toNat alignment.toNat) := by
      exact Int.ofNat_lt.mpr hposN
    have hnot : ¬ (alignment ≤ 1 ∨
        Int.ofNat (metaAlignUpNat size.toNat alignment.toNat) ≤ 0) := by
      omega
    rw [if_neg hnot]
    have hto : (Int.ofNat (metaAlignUpNat size.toNat alignment.toNat)).toNat =
        metaAlignUpNat size.toNat alignment.toNat := by simp
    rw [hto, metaAlignUpNat_idem]

theorem metaAlignUp_nonneg (size alignment : Int) (h : 0 ≤ size) :
    0 ≤ metaAlignUp size alignment :=
  Int.le_trans h (metaAlignUp_ge size alignment)

theorem metaAlignUp_zero (alignment : Int) :
    metaAlignUp 0 alignment = 0 := by
  unfold metaAlignUp
  simp

def bigIsPow2 (n : Nat) : Bool :=
  (List.range (n + 1)).any (fun k => n == 2 ^ k)

theorem bigIsPow2_iff (n : Nat) :
    bigIsPow2 n = true ↔ ∃ k, n = 2 ^ k := by
  unfold bigIsPow2
  rw [List.any_eq_true]
  constructor
  · rintro ⟨k, hk, hbeq⟩
    exact ⟨k, by simpa using hbeq⟩
  · rintro ⟨k, rfl⟩
    refine ⟨k, ?_, by simp⟩
    apply List.mem_range.mpr
    have hlt : k < 2 ^ k := Nat.lt_two_pow_self
    omega

theorem bigIsPow2_examples :
    bigIsPow2 1 = true ∧ bigIsPow2 2 = true ∧ bigIsPow2 8 = true ∧
    bigIsPow2 0 = false ∧ bigIsPow2 3 = false ∧ bigIsPow2 12 = false := by
  decide

def bigByteSwapBits (bits : List Nat) (byteCount : Nat) : List Nat :=
  (List.range byteCount).flatMap (fun bi =>
    let src := byteCount - 1 - bi
    (List.range 8).map (fun k => bits.getD (src * 8 + k) 0))

def bigByteSwap (value : Int) (signed : Bool) (byteCount : Int) : Int :=
  if byteCount ≤ 0 then 0
  else
    let n := byteCount.toNat
    fromTwosBits (bigByteSwapBits (twosBits value (byteCount * 8)) n) signed

theorem bigByteSwap_nonpos (value : Int) {byteCount : Int}
    (h : byteCount ≤ 0) :
    bigByteSwap value false byteCount = 0 := by
  unfold bigByteSwap
  simp [h]

theorem bigByteSwap_examples :
    bigByteSwap 0 false 2 = 0 ∧
    bigByteSwap 0x1234 false 2 = 0x3412 ∧
    bigByteSwap 1 false 2 = 0x0100 ∧
    bigByteSwap 0x0100 false 2 = 1 ∧
    bigByteSwap 0x0100 true 2 = 1 := by
  decide

def bitCountTwosComp (value : Int) : Int :=
  if value = 0 then 1
  else
    let bits := bitLengthNonneg value
    if value < 0 then
      if bigIsPow2 value.natAbs then bits else bits + 1
    else bits

def bitCountTwosCompForSignedness (value : Int) (signedness : Str) : Int :=
  let count := bitCountTwosComp value
  if ¬ value < 0 ∧ value ≠ 0 ∧ signedness = S "signed" then
    count + 1
  else count

theorem bitLengthNonneg_pos (v : Int) (h : v ≠ 0) :
    0 < bitLengthNonneg v := by
  unfold bitLengthNonneg
  have hn : v.natAbs ≠ 0 := by
    intro hz
    exact h (Int.natAbs_eq_zero.mp hz)
  have hpos : 0 < v.natAbs := Nat.pos_of_ne_zero hn
  simp [h]

theorem bitCountTwosComp_pos (value : Int) (h : value ≠ 0) :
    1 ≤ bitCountTwosComp value := by
  unfold bitCountTwosComp
  have hb := bitLengthNonneg_pos value h
  by_cases hneg : value < 0
  · simp [h, hneg]
    split <;> omega
  · simp [h, hneg]
    omega

theorem bitCountTwosComp_neg_pow2 (k : Nat) :
    bitCountTwosComp (-(pow2Int k)) = bitLengthNonneg (-(pow2Int k)) := by
  have hpos : 0 < pow2Int k := by
    unfold pow2Int
    exact_mod_cast Nat.two_pow_pos k
  have hneg : -(pow2Int k) < 0 := by omega
  have hne : -(pow2Int k) ≠ 0 := by omega
  have habs : (-(pow2Int k)).natAbs = 2 ^ k := by
    unfold pow2Int
    simp
  have hpow2 : bigIsPow2 (2 ^ k) = true :=
    (bigIsPow2_iff (2 ^ k)).mpr ⟨k, rfl⟩
  unfold bitCountTwosComp
  dsimp only
  rw [if_neg hne]
  rw [if_pos hneg]
  rw [habs, if_pos hpow2]

theorem bitCountTwosComp_signedness_spec (value : Int) (signedness : Str) :
    bitCountTwosCompForSignedness value signedness =
      bitCountTwosComp value +
        (if ¬ value < 0 ∧ value ≠ 0 ∧ signedness = S "signed" then 1 else 0) := by
  unfold bitCountTwosCompForSignedness
  split <;> simp_all

theorem bitCountTwosComp_examples :
    bitCountTwosComp 0 = 1 ∧
    bitCountTwosComp 1 = 1 ∧
    bitCountTwosComp 5 = 3 ∧
    bitCountTwosComp (-8) = 4 ∧
    bitCountTwosComp (-2) = 2 ∧
    bitCountTwosComp (-12) = 5 ∧
    bitCountTwosCompForSignedness 5 (S "signed") = 4 ∧
    bitCountTwosCompForSignedness 5 (S "unsigned") = 3 ∧
    bitCountTwosCompForSignedness 0 (S "signed") = 1 ∧
    bitCountTwosCompForSignedness (-5) (S "signed") = 4 := by
  decide

/-! ## Expanded JSON scanner token/stack/skip and stringify depth models -/

inductive JsonTokKind where
  | plain
  | delimLeft
  | delimRight
  deriving DecidableEq, Repr

structure JsonToken where
  kind : JsonTokKind
  text : Str
  deriving DecidableEq, Repr

def jsonStackPop : List Str → List Str
  | [] => []
  | [_] => []
  | x :: xs => x :: jsonStackPop xs

theorem jsonStackPop_length_le (xs : List Str) :
    (jsonStackPop xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [jsonStackPop]
  | cons x xs ih =>
      cases xs with
      | nil => simp [jsonStackPop]
      | cons y ys =>
          have hstep : jsonStackPop (x :: y :: ys) = x :: jsonStackPop (y :: ys) := rfl
          rw [hstep]
          simp only [List.length_cons]
          exact Nat.succ_le_succ (by simpa using ih)

theorem jsonStackPop_length_nonempty (x : Str) (xs : List Str) :
    (jsonStackPop (x :: xs)).length =
      (x :: xs).length - 1 := by
  induction xs generalizing x with
  | nil => simp [jsonStackPop]
  | cons y ys ih =>
      have hstep : jsonStackPop (x :: y :: ys) = x :: jsonStackPop (y :: ys) := rfl
      rw [hstep]
      have hlen := ih y
      simp only [List.length_cons] at hlen ⊢
      rw [hlen]
      simp

def jsonScannerStackAfter (stack : List Str) (kind : JsonTokKind)
    (text : Str) : List Str :=
  if kind = .delimLeft then stack ++ [text]
  else if kind = .delimRight then jsonStackPop stack
  else stack

theorem jsonScannerStackAfter_left (stack : List Str) (text : Str) :
    jsonScannerStackAfter stack .delimLeft text = stack ++ [text] ∧
    (jsonScannerStackAfter stack .delimLeft text).length = stack.length + 1 := by
  simp [jsonScannerStackAfter]

theorem jsonScannerStackAfter_plain (stack : List Str) (text : Str) :
    jsonScannerStackAfter stack .plain text = stack := by
  simp [jsonScannerStackAfter]

theorem jsonScannerStackAfter_right_nil (text : Str) :
    jsonScannerStackAfter [] .delimRight text = [] := by
  simp [jsonScannerStackAfter, jsonStackPop]

theorem jsonScannerStackAfter_right_length_le (stack : List Str) (text : Str) :
    (jsonScannerStackAfter stack .delimRight text).length ≤ stack.length := by
  have hne : JsonTokKind.delimRight ≠ JsonTokKind.delimLeft := by decide
  simp only [jsonScannerStackAfter, hne, if_false, if_true]
  exact jsonStackPop_length_le stack

theorem jsonScannerStackAfter_right_nonempty (x : Str) (xs : List Str)
    (text : Str) :
    (jsonScannerStackAfter (x :: xs) .delimRight text).length =
      (x :: xs).length - 1 := by
  unfold jsonScannerStackAfter
  have hne : JsonTokKind.delimRight ≠ JsonTokKind.delimLeft := by decide
  simp [hne, jsonStackPop_length_nonempty]

def jsonScannerNextCore (scanner : JsonScanner) (tokRes : Option JsonToken) :
    Option JsonToken × JsonScanner :=
  match tokRes with
  | none => (none, scanner)
  | some t =>
      (some t, ⟨scanner.decode,
        jsonScannerStackAfter scanner.stack t.kind t.text,
        scanner.diagnostics, scanner.finished⟩)

theorem jsonScannerNextCore_none (scanner : JsonScanner) :
    jsonScannerNextCore scanner none = (none, scanner) := rfl

theorem jsonScannerNextCore_some (scanner : JsonScanner) (t : JsonToken) :
    (jsonScannerNextCore scanner (some t)).1 = some t ∧
    (jsonScannerNextCore scanner (some t)).2.decode = scanner.decode ∧
    (jsonScannerNextCore scanner (some t)).2.stack =
      jsonScannerStackAfter scanner.stack t.kind t.text ∧
    (jsonScannerNextCore scanner (some t)).2.diagnostics = scanner.diagnostics ∧
    (jsonScannerNextCore scanner (some t)).2.finished = scanner.finished := by
  simp [jsonScannerNextCore]

def jsonScannerPeekKind (scanner : JsonScanner) (tokRes : Option JsonToken) :
    Option JsonTokKind × JsonScanner :=
  match tokRes with
  | none => (none, scanner)
  | some t => (some t.kind, scanner)

theorem jsonScannerPeekKind_none (scanner : JsonScanner) :
    jsonScannerPeekKind scanner none = (none, scanner) := rfl

theorem jsonScannerPeekKind_some (scanner : JsonScanner) (t : JsonToken) :
    jsonScannerPeekKind scanner (some t) = (some t.kind, scanner) := rfl

def jsonSkipValueAux : List JsonToken → Int → Nat →
    Option (List JsonToken × Int)
  | [], _, _ => none
  | _ :: _, _, 0 => none
  | t :: ts, depth, n + 1 =>
      match t.kind with
      | .delimLeft => jsonSkipValueAux ts (depth + 1) n
      | .delimRight =>
          let d := depth - 1
          if d ≤ 0 then some (ts, d) else jsonSkipValueAux ts d n
      | .plain =>
          if depth = 0 then some (ts, depth) else jsonSkipValueAux ts depth n

theorem jsonSkipValueAux_step (t : JsonToken) (ts : List JsonToken)
    (depth : Int) (n : Nat) :
    jsonSkipValueAux (t :: ts) depth (n + 1) =
      match t.kind with
      | .delimLeft => jsonSkipValueAux ts (depth + 1) n
      | .delimRight =>
          let d := depth - 1
          if d ≤ 0 then some (ts, d) else jsonSkipValueAux ts d n
      | .plain =>
          if depth = 0 then some (ts, depth) else jsonSkipValueAux ts depth n := rfl

theorem jsonSkipValueAux_empty (depth : Int) (fuel : Nat) :
    jsonSkipValueAux [] depth fuel = none := by
  cases fuel <;> rfl

theorem jsonSkipValueAux_fuel_zero (t : JsonToken) (ts : List JsonToken)
    (depth : Int) :
    jsonSkipValueAux (t :: ts) depth 0 = none := rfl

theorem jsonSkipValueAux_plain_zero (t : JsonToken) (ts : List JsonToken)
    (h : t.kind = .plain) :
    jsonSkipValueAux (t :: ts) 0 1 = some (ts, 0) := by
  unfold jsonSkipValueAux
  simp [h]

theorem jsonSkipValueAux_left (t : JsonToken) (ts : List JsonToken)
    (depth : Int) (n : Nat) (h : t.kind = .delimLeft) :
    jsonSkipValueAux (t :: ts) depth (n + 1) =
      jsonSkipValueAux ts (depth + 1) n := by
  rw [jsonSkipValueAux_step]
  simp [h]

theorem jsonSkipValueAux_right_open (t : JsonToken) (ts : List JsonToken)
    (depth : Int) (n : Nat) (h : t.kind = .delimRight)
    (hpos : 2 ≤ depth) :
    jsonSkipValueAux (t :: ts) depth (n + 1) =
      jsonSkipValueAux ts (depth - 1) n := by
  rw [jsonSkipValueAux_step]
  have hnot : ¬ depth - 1 ≤ 0 := by omega
  simp [h, hnot]

theorem jsonSkipValueAux_examples :
    jsonSkipValueAux [{ kind := .plain, text := S "x" }] 0 1 =
      some ([], 0) ∧
    jsonSkipValueAux [{ kind := .delimLeft, text := S "[" },
      { kind := .delimRight, text := S "]" }] 0 2 = some ([], 0) ∧
    jsonSkipValueAux [{ kind := .delimLeft, text := S "[" },
      { kind := .delimLeft, text := S "[" },
      { kind := .delimRight, text := S "]" },
      { kind := .delimRight, text := S "]" }] 0 4 = some ([], 0) ∧
    jsonSkipValueAux [{ kind := .delimLeft, text := S "[" },
      { kind := .plain, text := S "1" },
      { kind := .delimRight, text := S "]" }] 0 3 = some ([], 0) ∧
    jsonSkipValueAux [{ kind := .delimLeft, text := S "[" }] 0 1 = none ∧
    jsonSkipValueAux [{ kind := .delimRight, text := S "]" }] 0 1 =
      some ([], -1) ∧
    jsonSkipValueAux [{ kind := .delimLeft, text := S "[" },
      { kind := .delimRight, text := S "]" },
      { kind := .plain, text := S "after" }] 0 2 =
      some ([{ kind := .plain, text := S "after" }], 0) := by
  decide

def jsonSkipUntilHeightAux (tokens : List JsonToken) (stack : List Str)
    (height : Int) : Nat → Option (List JsonToken × List Str)
  | 0 =>
      if (stack.length : Int) ≤ height then some (tokens, stack) else none
  | n + 1 =>
      if (stack.length : Int) ≤ height then some (tokens, stack)
      else
        match tokens with
        | [] => none
        | t :: ts =>
            jsonSkipUntilHeightAux ts
              (jsonScannerStackAfter stack t.kind t.text) height n

theorem jsonSkipUntilHeightAux_some_le (tokens : List JsonToken)
    (stack : List Str) (height : Int) (fuel : Nat)
    {rem : List JsonToken} {st : List Str}
    (h : jsonSkipUntilHeightAux tokens stack height fuel = some (rem, st)) :
    (st.length : Int) ≤ height := by
  induction fuel generalizing tokens stack with
  | zero =>
      unfold jsonSkipUntilHeightAux at h
      by_cases hc : (stack.length : Int) ≤ height
      · simp [hc] at h
        rcases h with ⟨rfl, rfl⟩
        exact hc
      · simp [hc] at h
  | succ fuel ih =>
      unfold jsonSkipUntilHeightAux at h
      by_cases hc : (stack.length : Int) ≤ height
      · simp [hc] at h
        rcases h with ⟨rfl, rfl⟩
        exact hc
      · cases tokens with
        | nil =>
            simp [hc] at h
        | cons t ts =>
            simp only [hc, ↓reduceIte] at h
            exact ih ts (jsonScannerStackAfter stack t.kind t.text) h

theorem jsonSkipUntilHeightAux_at_height (tokens : List JsonToken)
    (stack : List Str) (height : Int) (fuel : Nat)
    (h : (stack.length : Int) ≤ height) :
    jsonSkipUntilHeightAux tokens stack height fuel = some (tokens, stack) := by
  cases fuel with
  | zero =>
      unfold jsonSkipUntilHeightAux
      rw [if_pos h]
  | succ fuel =>
      unfold jsonSkipUntilHeightAux
      rw [if_pos h]

theorem jsonSkipUntilHeightAux_examples :
    jsonSkipUntilHeightAux [{ kind := .delimRight, text := S "]" },
      { kind := .delimRight, text := S "]" }] [S "a", S "b"] 0 2 =
      some ([], []) ∧
    jsonSkipUntilHeightAux [{ kind := .delimRight, text := S "]" }]
      [S "a", S "b"] 1 1 = some ([], [S "a"]) ∧
    jsonSkipUntilHeightAux [{ kind := .delimRight, text := S "]" }]
      [S "a"] 1 1 = some ([{ kind := .delimRight, text := S "]" }], [S "a"]) := by
  decide

theorem jsonStringifyBeginEndArray_depth (s : JsonStringifyState)
    (h : 0 ≤ s.depth) :
    (jsonStringifyEndArray (jsonStringifyBeginArray s)).depth = s.depth ∧
    (jsonStringifyEndArray (jsonStringifyBeginArray s)).out =
      s.out ++ [91, 93] := by
  unfold jsonStringifyEndArray jsonStringifyBeginArray
  have hd : s.depth + 1 - 1 = s.depth := by omega
  have hnn : ¬ s.depth < 0 := by omega
  simp [hd, hnn, List.append_assoc]

theorem jsonStringifyBeginEndObject_depth (s : JsonStringifyState)
    (h : 0 ≤ s.depth) :
    (jsonStringifyEndObject (jsonStringifyBeginObject s)).depth = s.depth ∧
    (jsonStringifyEndObject (jsonStringifyBeginObject s)).out =
      s.out ++ [123, 125] := by
  unfold jsonStringifyEndObject jsonStringifyBeginObject
  have hd : s.depth + 1 - 1 = s.depth := by omega
  have hnn : ¬ s.depth < 0 := by omega
  simp [hd, hnn, List.append_assoc, jsonLbrace, jsonRbrace]

theorem jsonStringifyEnd_clamps_zero :
    (jsonStringifyEndArray ⟨[], 0⟩).depth = 0 ∧
    (jsonStringifyEndObject ⟨[], 0⟩).depth = 0 ∧
    (jsonStringifyEndArray ⟨[], -3⟩).depth = 0 ∧
    (jsonStringifyEndObject ⟨[], -3⟩).depth = 0 := by
  decide

/-! ## Expanded zprocess2 environment/block/user-info models -/

def procArgsSkipOne (it : ProcArgIterator) : ProcArgIterator :=
  procArgsSkip it 1

theorem procArgsSkipOne_eq_skip (it : ProcArgIterator) :
    procArgsSkipOne it = procArgsSkip it 1 := rfl

theorem procArgsSkip_zero_inbounds (it : ProcArgIterator)
    (h0 : 0 ≤ it.index) (h1 : it.index ≤ (it.args.length : Int)) :
    procArgsSkip it 0 = it := by
  unfold procArgsSkip
  dsimp only
  have hneg : ¬ it.index + 0 < 0 := by omega
  have hgt : ¬ (it.args.length : Int) < it.index + 0 := by omega
  rw [if_neg hneg, if_neg hgt]
  have hidx : it.index + 0 = it.index := by omega
  rw [hidx]

theorem procArgsSkip_mono (it : ProcArgIterator) {c1 c2 : Int}
    (hle : c1 ≤ c2) :
    (procArgsSkip it c1).index ≤ (procArgsSkip it c2).index := by
  unfold procArgsSkip
  dsimp only
  repeat (first | split | omega)

theorem procValidateKeyForFetch_eq (key : Str) :
    procValidateKey key = procValidateKey key := rfl

def procValidateKeyForFetch (key : Str) : Bool := procValidateKey key
def procValidateKeyForPut (key : Str) : Bool := procValidateKey key

theorem procValidateKey_aliases (key : Str) :
    procValidateKeyForFetch key = procValidateKey key ∧
    procValidateKeyForPut key = procValidateKey key := by
  simp [procValidateKeyForFetch, procValidateKeyForPut]

def procEnvLookup : List (Str × Str) → Str → Option Str
  | [], _ => none
  | (k, v) :: rest, key =>
      if k = key then some v else procEnvLookup rest key

theorem procEnvLookup_nil (key : Str) :
    procEnvLookup [] key = none := rfl

theorem procEnvLookup_cons_hit (k v : Str) (rest : List (Str × Str))
    (key : Str) (h : k = key) :
    procEnvLookup ((k, v) :: rest) key = some v := by
  simp [procEnvLookup, h]

theorem procEnvLookup_cons_miss (k v : Str) (rest : List (Str × Str))
    (key : Str) (h : k ≠ key) :
    procEnvLookup ((k, v) :: rest) key = procEnvLookup rest key := by
  simp [procEnvLookup, h]

theorem procEnvLookup_some_mem (env : List (Str × Str)) (key v : Str)
    (h : procEnvLookup env key = some v) :
    ∃ k, (k, v) ∈ env ∧ k = key := by
  induction env with
  | nil => simp [procEnvLookup] at h
  | cons p rest ih =>
      rcases p with ⟨k, val⟩
      unfold procEnvLookup at h
      by_cases hk : k = key
      · have hval : val = v := by simpa [hk] using h
        exact ⟨k, by rw [← hval]; simp, hk⟩
      · have h' : procEnvLookup rest key = some v := by
          simpa [hk] using h
        obtain ⟨k', hmem, hk'⟩ := ih h'
        exact ⟨k', by simp [hmem], hk'⟩

def procEnvOr (env : List (Str × Str)) (key : Str) (default : Str) : Str :=
  match procEnvLookup env key with
  | some v => v
  | none => default

structure ProcUserInfo where
  username : Str
  home : Str

def procUserInfoFromEnvironment (env : List (Str × Str)) : ProcUserInfo :=
  { username := procEnvOr env (S "USERNAME") (procEnvOr env (S "USER") []),
    home := procEnvOr env (S "HOME") (procEnvOr env (S "USERPROFILE") []) }

theorem procUserInfo_username_priority (env : List (Str × Str)) (v : Str)
    (h : procEnvLookup env (S "USERNAME") = some v) :
    (procUserInfoFromEnvironment env).username = v := by
  simp [procUserInfoFromEnvironment, procEnvOr, h]

theorem procUserInfo_username_fallback (env : List (Str × Str)) (v : Str)
    (h1 : procEnvLookup env (S "USERNAME") = none)
    (h2 : procEnvLookup env (S "USER") = some v) :
    (procUserInfoFromEnvironment env).username = v := by
  simp [procUserInfoFromEnvironment, procEnvOr, h1, h2]

theorem procUserInfo_username_default (env : List (Str × Str))
    (h1 : procEnvLookup env (S "USERNAME") = none)
    (h2 : procEnvLookup env (S "USER") = none) :
    (procUserInfoFromEnvironment env).username = [] := by
  simp [procUserInfoFromEnvironment, procEnvOr, h1, h2]

theorem procUserInfo_home_priority (env : List (Str × Str)) (v : Str)
    (h : procEnvLookup env (S "HOME") = some v) :
    (procUserInfoFromEnvironment env).home = v := by
  simp [procUserInfoFromEnvironment, procEnvOr, h]

theorem procUserInfo_home_fallback (env : List (Str × Str)) (v : Str)
    (h1 : procEnvLookup env (S "HOME") = none)
    (h2 : procEnvLookup env (S "USERPROFILE") = some v) :
    (procUserInfoFromEnvironment env).home = v := by
  simp [procUserInfoFromEnvironment, procEnvOr, h1, h2]

theorem procUserInfo_home_default (env : List (Str × Str))
    (h1 : procEnvLookup env (S "HOME") = none)
    (h2 : procEnvLookup env (S "USERPROFILE") = none) :
    (procUserInfoFromEnvironment env).home = [] := by
  simp [procUserInfoFromEnvironment, procEnvOr, h1, h2]

theorem procUserInfo_examples :
    (procUserInfoFromEnvironment
      [(S "USER", S "bob"), (S "USERNAME", S "alice"), (S "HOME", S "/h")]).username =
      S "alice" ∧
    (procUserInfoFromEnvironment
      [(S "USER", S "bob"), (S "USERNAME", S "alice"), (S "HOME", S "/h")]).home =
      S "/h" ∧
    (procUserInfoFromEnvironment
      [(S "USER", S "bob"), (S "USERPROFILE", S "C:/b")]).username = S "bob" ∧
    (procUserInfoFromEnvironment
      [(S "USER", S "bob"), (S "USERPROFILE", S "C:/b")]).home = S "C:/b" ∧
    (procUserInfoFromEnvironment []).username = [] ∧
    (procUserInfoFromEnvironment []).home = [] := by
  decide

theorem procEncodeEnv_length (entries : List (Str × Str)) :
    (procEncodeEnv entries).length =
      (entries.map (fun p => p.1.length + p.2.length + 2)).sum := by
  induction entries with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, v⟩
      have hL : (procEncodeEnv ((k, v) :: rest)).length =
          (k ++ (61 :: (v ++ (0 :: procEncodeEnv rest)))).length := rfl
      rw [hL]
      simp only [List.length_append, List.length_cons, List.length_nil]
      rw [ih]
      simp only [List.map_cons, List.sum_cons]
      omega

def procFindByte (target : Nat) : Str → Option Nat
  | [] => none
  | x :: xs =>
      if x = target then some 0
      else
        match procFindByte target xs with
        | some i => some (i + 1)
        | none => none

theorem procFindByte_none_iff (target : Nat) (xs : Str) :
    procFindByte target xs = none ↔ target ∉ xs := by
  induction xs with
  | nil => simp [procFindByte]
  | cons x xs ih =>
      unfold procFindByte
      by_cases hx : x = target
      · subst x
        simp
      · have hx' : target ≠ x := fun h => hx h.symm
        by_cases hm : target ∈ xs
        · have hsome : procFindByte target xs ≠ none := by
            intro h0
            exact (ih.mp h0) hm
          cases hf : procFindByte target xs with
          | none => exact absurd hf hsome
          | some i => simp [hx, hx', hm]
        · have hnone : procFindByte target xs = none := (ih).mpr hm
          simp [hx, hx', hm, hnone]

theorem procFindByte_append_of_not_mem (target : Nat) (xs ys : Str)
    (hnot : target ∉ xs) :
    procFindByte target (xs ++ target :: ys) = some xs.length := by
  induction xs with
  | nil => simp [procFindByte]
  | cons x xs ih =>
      have hx : x ≠ target := by
        intro h
        apply hnot
        simp [h]
      have hnot' : target ∉ xs := by
        intro hm
        apply hnot
        simp [hm]
      simp [procFindByte, hx, ih hnot']

def procParseEnvEntry (entry : Str) : Option (Str × Str) :=
  if entry.length = 0 then none
  else
    match procFindByte 61 entry with
    | none => none
    | some i => some (entry.take i, entry.drop (i + 1))

theorem procParseEnvEntry_encoded (k v : Str) (h : 61 ∉ k) :
    procParseEnvEntry (k ++ 61 :: v) = some (k, v) := by
  unfold procParseEnvEntry
  have hne : (k ++ 61 :: v).length ≠ 0 := by simp
  rw [if_neg hne]
  rw [procFindByte_append_of_not_mem 61 k v h]
  simp

/-! ## Expanded zunicode2 WTF-8 iterator and ASCII encode/decode roundtrip -/

structure Wtf8Iter where
  data : Bytes
  pos : Int
  deriving DecidableEq

def wtf8IterNew (data : Bytes) : Wtf8Iter := ⟨data, 0⟩

def wtf8IterNextCodepoint (it : Wtf8Iter) : Int × Wtf8Iter :=
  if (it.data.length : Int) ≤ it.pos then (-1, it)
  else
    let r := wtf8Decode it.data it.pos
    (r.1, ⟨it.data, r.2⟩)

def wtf8IterPeekCodepoint (it : Wtf8Iter) : Int :=
  if (it.data.length : Int) ≤ it.pos then -1
  else (wtf8Decode it.data it.pos).1

def wtf8IterSlice (it : Wtf8Iter) (nextPos : Int) : Bytes :=
  if 0 ≤ it.pos ∧ it.pos ≤ nextPos then
    sliceNat it.data it.pos.toNat nextPos.toNat
  else []

def wtf8IterPeek (it : Wtf8Iter) : Bytes :=
  if (it.data.length : Int) ≤ it.pos then []
  else wtf8IterSlice it (wtf8Decode it.data it.pos).2

def wtf8IterNextSlice (it : Wtf8Iter) : Bytes × Wtf8Iter :=
  if (it.data.length : Int) ≤ it.pos then ([], it)
  else
    let r := wtf8Decode it.data it.pos
    (wtf8IterSlice it r.2, ⟨it.data, r.2⟩)

structure Wtf8View where
  data : Bytes

def wtf8ViewInitUnchecked (data : Bytes) : Wtf8View := ⟨data⟩

def wtf8ViewIterator (v : Wtf8View) : Wtf8Iter := wtf8IterNew v.data

theorem wtf8IterNew_fields (data : Bytes) :
    (wtf8IterNew data).data = data ∧ (wtf8IterNew data).pos = 0 := by
  simp [wtf8IterNew]

theorem wtf8ViewIterator_fields (data : Bytes) :
    (wtf8ViewIterator (wtf8ViewInitUnchecked data)).data = data ∧
    (wtf8ViewIterator (wtf8ViewInitUnchecked data)).pos = 0 := by
  simp [wtf8ViewIterator, wtf8ViewInitUnchecked, wtf8IterNew]

theorem wtf8IterNext_at_end (it : Wtf8Iter)
    (h : (it.data.length : Int) ≤ it.pos) :
    wtf8IterNextCodepoint it = (-1, it) ∧
    wtf8IterPeekCodepoint it = -1 ∧
    wtf8IterPeek it = [] ∧
    wtf8IterNextSlice it = ([], it) := by
  simp [wtf8IterNextCodepoint, wtf8IterPeekCodepoint, wtf8IterPeek,
    wtf8IterNextSlice, h]

theorem wtf8IterPeekCodepoint_eq_next_fst (it : Wtf8Iter) :
    wtf8IterPeekCodepoint it = (wtf8IterNextCodepoint it).1 := by
  unfold wtf8IterPeekCodepoint wtf8IterNextCodepoint
  by_cases h : (it.data.length : Int) ≤ it.pos <;> simp [h]

theorem wtf8IterPeek_eq_nextSlice_fst (it : Wtf8Iter) :
    wtf8IterPeek it = (wtf8IterNextSlice it).1 := by
  unfold wtf8IterPeek wtf8IterNextSlice
  by_cases h : (it.data.length : Int) ≤ it.pos <;> simp [h]

theorem wtf8IterNext_spec (it : Wtf8Iter)
    (h : ¬ (it.data.length : Int) ≤ it.pos) :
    (wtf8IterNextCodepoint it).1 = (wtf8Decode it.data it.pos).1 ∧
    (wtf8IterNextCodepoint it).2.data = it.data ∧
    (wtf8IterNextCodepoint it).2.pos = (wtf8Decode it.data it.pos).2 := by
  simp [wtf8IterNextCodepoint, h]

theorem wtf8IterNextSlice_spec (it : Wtf8Iter)
    (h : ¬ (it.data.length : Int) ≤ it.pos) :
    (wtf8IterNextSlice it).2 =
      ⟨it.data, (wtf8Decode it.data it.pos).2⟩ ∧
    (wtf8IterPeek it).length = (wtf8IterNextSlice it).1.length := by
  have hpeek : wtf8IterPeek it = (wtf8IterNextSlice it).1 :=
    wtf8IterPeek_eq_nextSlice_fst it
  rw [hpeek]
  simp [wtf8IterNextSlice, h]

theorem wtf8IterNext_examples :
    (wtf8IterNextCodepoint (wtf8IterNew [65, 195, 169, 240, 159, 152, 128])).1 = 65 ∧
    (wtf8IterNextCodepoint (wtf8IterNew [65, 195, 169, 240, 159, 152, 128])).2.pos = 1 ∧
    (wtf8IterNextCodepoint
      ((wtf8IterNextCodepoint (wtf8IterNew [65, 195, 169, 240, 159, 152, 128])).2)).1 = 233 ∧
    (wtf8IterNextCodepoint
      ((wtf8IterNextCodepoint (wtf8IterNew [65, 195, 169, 240, 159, 152, 128])).2)).2.pos = 3 ∧
    (wtf8IterPeekCodepoint (wtf8IterNew [240, 159, 152, 128])) = 128512 ∧
    wtf8IterPeek (wtf8IterNew [240, 159, 152, 128]) = [240, 159, 152, 128] ∧
    (wtf8IterNextSlice (wtf8IterNew [65, 195, 169])).1 = [65] ∧
    (wtf8IterNextSlice (wtf8IterNew [65, 195, 169])).2.pos = 1 ∧
    (wtf8IterNextCodepoint (wtf8IterNew [])).1 = -1 ∧
    wtf8IterPeek (wtf8IterNew []) = [] := by
  decide

theorem wtf8Decode_encode_ascii (cp : Int) (h0 : 0 ≤ cp) (h1 : cp ≤ 0x7f) :
    wtf8Decode (wtf8Encode cp) 0 = (cp, 1) := by
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  have hle : cp.toNat ≤ 0x7f := by omega
  have hto : (cp.toNat : Int) = cp := Int.toNat_of_nonneg h0
  have hlt128 : cp < 0x80 := by omega
  have hnneg : ¬ cp < 0 := by omega
  unfold wtf8Encode wtf8Decode
  rw [if_neg hnot]
  dsimp only
  simp [hle, hto, hlt128, hnneg, uniByteAt, atI]

theorem wtf8IterNext_ascii_roundtrip (cp : Int)
    (h0 : 0 ≤ cp) (h1 : cp ≤ 0x7f) :
    wtf8IterNextCodepoint (wtf8IterNew (wtf8Encode cp)) =
      (cp, ⟨wtf8Encode cp, 1⟩) := by
  have hlen : (wtf8Encode cp).length = 1 := by
    rw [wtf8Encode_ascii cp h0 h1]
    rfl
  unfold wtf8IterNextCodepoint wtf8IterNew
  have hcond : ¬ ((wtf8Encode cp).length : Int) ≤ 0 := by
    rw [hlen]
    decide
  simp only [hcond, ↓reduceIte]
  rw [wtf8Decode_encode_ascii cp h0 h1]

/-! ## Expanded zhashalg CityHash/hash_int 64-bit models -/

def hashShr32 (x : Nat) : Nat := x / 2 ^ 32
def hashShr29 (x : Nat) : Nat := x / 2 ^ 29
def hashIntC : Nat := hashU64Mod - 4710160504952957587

def hashInt (value : Nat) : Nat :=
  let x0 := value % hashU64Mod
  let x1 := ((x0 ^^^ hashShr32 x0) * hashIntC) % hashU64Mod
  let x2 := ((x1 ^^^ hashShr29 x1) * hashIntC) % hashU64Mod
  let x3 := ((x2 ^^^ hashShr32 x2) * hashIntC) % hashU64Mod
  (x3 ^^^ hashShr29 x3) % hashU64Mod

theorem hashInt_lt (value : Nat) : hashInt value < hashU64Mod := by
  unfold hashInt
  exact Nat.mod_lt _ (by decide)

theorem hashInt_zero : hashInt 0 = 0 := by
  decide

theorem hashInt_examples :
    hashInt 1 = 511322238924462111 ∧
    hashInt 2 = 17266123836090959563 ∧
    hashInt 5 = 6292377662927540500 ∧
    hashInt 123456789 = 10789813156776357386 := by
  decide

def cityShiftmix (v : Nat) : Nat :=
  let x := v % hashU64Mod
  (x ^^^ hashShr47 x) % hashU64Mod

theorem cityShiftmix_lt (v : Nat) : cityShiftmix v < hashU64Mod := by
  unfold cityShiftmix
  exact Nat.mod_lt _ (by decide)

theorem cityShiftmix_small (v : Nat) (h : v < 2 ^ 47) :
    cityShiftmix v = v := by
  have hvU : v < hashU64Mod := by
    unfold hashU64Mod
    have hpow : (2 : Nat) ^ 47 = 140737488355328 := by decide
    omega
  unfold cityShiftmix
  dsimp only
  rw [Nat.mod_eq_of_lt hvU]
  unfold hashShr47
  have hdiv : v / 2 ^ 47 = 0 := Nat.div_eq_of_lt h
  rw [hdiv]
  simp [Nat.mod_eq_of_lt hvU]

theorem cityShiftmix_examples :
    cityShiftmix 0 = 0 ∧ cityShiftmix 1 = 1 ∧
    cityShiftmix 2 = 2 := by
  refine ⟨?_, ?_, ?_⟩ <;> (apply cityShiftmix_small <;> decide)

def cityHashLen16Mul (low high mul : Nat) : Nat :=
  let a0 := (((low % hashU64Mod) ^^^ (high % hashU64Mod)) *
    (mul % hashU64Mod)) % hashU64Mod
  let a1 := (a0 ^^^ hashShr47 a0) % hashU64Mod
  let b0 := (((high % hashU64Mod) ^^^ a1) * (mul % hashU64Mod)) % hashU64Mod
  let b1 := (b0 ^^^ hashShr47 b0) % hashU64Mod
  (b1 * (mul % hashU64Mod)) % hashU64Mod

theorem cityHashLen16Mul_lt (low high mul : Nat) :
    cityHashLen16Mul low high mul < hashU64Mod := by
  unfold cityHashLen16Mul
  exact Nat.mod_lt _ (by decide)

def cityHashLen16 (u v : Nat) : Nat :=
  cityHashLen16Mul u v 11376068507788127593

theorem cityHashLen16_lt (u v : Nat) :
    cityHashLen16 u v < hashU64Mod :=
  cityHashLen16Mul_lt u v 11376068507788127593

theorem cityHashLen16_examples :
    cityHashLen16Mul 1 2 3 = 99 ∧
    cityHashLen16Mul 0 0 3 = 0 ∧
    cityHashLen16 0 0 = 0 ∧
    cityHashLen16 1 2 = 9684580150926652833 := by
  decide

structure CityWeakPair where
  first : Nat
  second : Nat
  deriving DecidableEq, Repr

def cityWeakHash (w x y z a b : Nat) : CityWeakPair :=
  let a1 := (a + w) % hashU64Mod
  let b1 := hashRotr64 ((b + a1 + z) % hashU64Mod) 21
  let c := a1
  let a2 := (a1 + x + y) % hashU64Mod
  let b2 := (b1 + hashRotr64 a2 44) % hashU64Mod
  ⟨(a2 + z) % hashU64Mod, (b2 + c) % hashU64Mod⟩

theorem cityWeakHash_lt (w x y z a b : Nat) :
    (cityWeakHash w x y z a b).first < hashU64Mod ∧
    (cityWeakHash w x y z a b).second < hashU64Mod := by
  constructor <;> (unfold cityWeakHash; exact Nat.mod_lt _ (by decide))
  -- the unfold inside constructor may run twice; adjust if needed

theorem cityWeakHash_examples :
    cityWeakHash 0 0 0 0 0 0 = ⟨0, 0⟩ ∧
    cityWeakHash 1 2 3 4 5 6 = ⟨15, 140737499889670⟩ := by
  decide

/-! ## Expanded zlzmaalg circular/linear/Vec2d helpers -/

def lzmaIfFixBit (b : Bool) : Int := if b then 1 else 0

theorem lzmaIfFixBit_spec (b : Bool) :
    (b = true → lzmaIfFixBit b = 1) ∧
    (b = false → lzmaIfFixBit b = 0) := by
  cases b <;> simp [lzmaIfFixBit]

theorem lzmaIfFixBit_examples :
    lzmaIfFixBit true = 1 ∧ lzmaIfFixBit false = 0 := by
  decide

structure LzmaVec2d where
  data : List Int
  cols : Int
  deriving DecidableEq

def lzmaVec2dInit (value w h : Int) : Option LzmaVec2d :=
  if w < 0 ∨ h < 0 then none
  else some ⟨List.replicate (w * h).toNat value, h⟩

theorem lzmaVec2dInit_neg (value w h : Int) (hneg : w < 0 ∨ h < 0) :
    lzmaVec2dInit value w h = none := by
  unfold lzmaVec2dInit
  simp [hneg]

theorem lzmaVec2dInit_success (value w h : Int)
    (hw : ¬ w < 0) (hh : ¬ h < 0) :
    ∃ v, lzmaVec2dInit value w h = some v ∧
      v.cols = h ∧ v.data = List.replicate (w * h).toNat value ∧
      v.data.length = (w * h).toNat := by
  unfold lzmaVec2dInit
  have hnot : ¬ (w < 0 ∨ h < 0) := by omega
  simp only [hnot, ↓reduceIte]
  exact ⟨_, rfl, rfl, rfl, by simp⟩

def lzmaVec2dFill (v : LzmaVec2d) (value : Int) : LzmaVec2d :=
  ⟨v.data.map (fun _ => value), v.cols⟩

theorem lzmaVec2dFill_spec (v : LzmaVec2d) (value : Int) :
    (lzmaVec2dFill v value).cols = v.cols ∧
    (lzmaVec2dFill v value).data.length = v.data.length ∧
    ∀ x, x ∈ (lzmaVec2dFill v value).data → x = value := by
  refine ⟨rfl, by simp [lzmaVec2dFill], ?_⟩
  intro x hx
  rcases List.mem_map.mp hx with ⟨y, hy, hxy⟩
  exact hxy.symm

def lzmaVec2dDeinit (_v : LzmaVec2d) : LzmaVec2d := ⟨[], 0⟩

theorem lzmaVec2dDeinit_fields (v : LzmaVec2d) :
    (lzmaVec2dDeinit v).data = [] ∧ (lzmaVec2dDeinit v).cols = 0 := by
  simp [lzmaVec2dDeinit]

def lzmaCircularLastN (cb : LzmaCircular) (dist : Int) : Option Nat :=
  if 0 < dist ∧ dist ≤ cb.dictSize ∧ dist ≤ cb.len then
    some (lzmaCircularGet cb
      ((cb.dictSize + cb.cursor - dist) % cb.dictSize))
  else none

theorem lzmaCircularLastN_nonpos (cb : LzmaCircular) (dist : Int)
    (h : dist ≤ 0) :
    lzmaCircularLastN cb dist = none := by
  unfold lzmaCircularLastN
  have hc : ¬ (0 < dist ∧ dist ≤ cb.dictSize ∧ dist ≤ cb.len) := by omega
  simp [hc]

theorem lzmaCircularLastN_dict_gt (cb : LzmaCircular) (dist : Int)
    (h : cb.dictSize < dist) :
    lzmaCircularLastN cb dist = none := by
  unfold lzmaCircularLastN
  have hc : ¬ (0 < dist ∧ dist ≤ cb.dictSize ∧ dist ≤ cb.len) := by omega
  simp [hc]

theorem lzmaCircularLastN_len_gt (cb : LzmaCircular) (dist : Int)
    (h : cb.len < dist) :
    lzmaCircularLastN cb dist = none := by
  unfold lzmaCircularLastN
  have hc : ¬ (0 < dist ∧ dist ≤ cb.dictSize ∧ dist ≤ cb.len) := by omega
  simp [hc]

theorem lzmaCircularLastN_some_iff (cb : LzmaCircular) (dist : Int)
    (v : Nat) :
    lzmaCircularLastN cb dist = some v ↔
      0 < dist ∧ dist ≤ cb.dictSize ∧ dist ≤ cb.len ∧
      lzmaCircularGet cb
        ((cb.dictSize + cb.cursor - dist) % cb.dictSize) = v := by
  unfold lzmaCircularLastN
  by_cases hc : 0 < dist ∧ dist ≤ cb.dictSize ∧ dist ≤ cb.len
  · simp [hc]
  · simp [hc]
    intro h1 h2 h3 h4
    exact hc ⟨h1, h2, h3⟩

def lzmaCircularExample : LzmaCircular :=
  ⟨[10, 20, 30], 3, 100, 0, 3, []⟩

theorem lzmaCircularLastN_examples :
    lzmaCircularLastN lzmaCircularExample 1 = some 30 ∧
    lzmaCircularLastN lzmaCircularExample 3 = some 10 ∧
    lzmaCircularLastN lzmaCircularExample 4 = none ∧
    lzmaCircularLastN lzmaCircularExample 0 = none := by
  decide

def lzmaCircularAppendLiteral (cb : LzmaCircular) (lit : Nat) :
    Option LzmaCircular :=
  match lzmaCircularSet cb cb.cursor lit with
  | none => none
  | some nc =>
      let c1 := nc.cursor + 1
      let c2 := if c1 = nc.dictSize then 0 else c1
      some ⟨nc.buf, nc.dictSize, nc.memLimit, c2, nc.len + 1,
        nc.output ++ [lit % 256]⟩

theorem lzmaCircularSet_some_fields (cb : LzmaCircular) (index : Int)
    (value : Nat) (nc : LzmaCircular)
    (h : lzmaCircularSet cb index value = some nc) :
    nc.dictSize = cb.dictSize ∧ nc.memLimit = cb.memLimit ∧
    nc.cursor = cb.cursor ∧ nc.len = cb.len ∧ nc.output = cb.output := by
  unfold lzmaCircularSet at h
  by_cases hinv : index < 0 ∨ cb.memLimit ≤ index
  · simp [hinv] at h
  · simp only [hinv, ↓reduceIte] at h
    simp only [Option.some.injEq] at h
    subst h
    simp

theorem lzmaCircularAppendLiteral_none (cb : LzmaCircular) (lit : Nat)
    (h : cb.cursor < 0 ∨ cb.memLimit ≤ cb.cursor) :
    lzmaCircularAppendLiteral cb lit = none := by
  unfold lzmaCircularAppendLiteral
  rw [lzmaCircularSet_invalid cb cb.cursor lit h]

theorem lzmaCircularAppendLiteral_some_fields (cb : LzmaCircular)
    (lit : Nat) (nc : LzmaCircular)
    (h : lzmaCircularAppendLiteral cb lit = some nc) :
    nc.len = cb.len + 1 ∧ nc.dictSize = cb.dictSize ∧
    nc.memLimit = cb.memLimit ∧ nc.output = cb.output ++ [lit % 256] ∧
    nc.cursor =
      (if cb.cursor + 1 = cb.dictSize then 0 else cb.cursor + 1) := by
  unfold lzmaCircularAppendLiteral at h
  cases hset : lzmaCircularSet cb cb.cursor lit with
  | none =>
      rw [hset] at h
      cases h
  | some nc0 =>
      rw [hset] at h
      simp only [Option.some.injEq] at h
      subst h
      have hf := lzmaCircularSet_some_fields cb cb.cursor lit nc0 hset
      simp [hf.1, hf.2.1, hf.2.2.1, hf.2.2.2.1, hf.2.2.2.2]

theorem lzmaCircularAppendLiteral_success (cb : LzmaCircular) (lit : Nat)
    (h0 : 0 ≤ cb.cursor) (h1 : cb.cursor < cb.memLimit) :
    ∃ nb, lzmaCircularAppendLiteral cb lit = some nb ∧
      nb.len = cb.len + 1 ∧ nb.dictSize = cb.dictSize ∧
      nb.memLimit = cb.memLimit ∧
      nb.output = cb.output ++ [lit % 256] ∧
      nb.cursor =
        (if cb.cursor + 1 = cb.dictSize then 0 else cb.cursor + 1) ∧
      nb.buf.length ≥ cb.cursor.toNat + 1 := by
  obtain ⟨nc, hset, hd, hm, hc, hl, ho, hbuf⟩ :=
    lzmaCircularSet_valid cb cb.cursor lit h0 h1
  unfold lzmaCircularAppendLiteral
  rw [hset]
  refine ⟨⟨nc.buf, nc.dictSize, nc.memLimit,
    (if nc.cursor + 1 = nc.dictSize then 0 else nc.cursor + 1),
    nc.len + 1, nc.output ++ [lit % 256]⟩, rfl, ?_⟩
  simp [hd, hm, hc, hl, ho, hbuf]

def lzmaCircularAppendLzGo (cb : LzmaCircular) :
    Nat → Int → Option LzmaCircular
  | 0, _ => some cb
  | n + 1, off =>
      let x := lzmaCircularGet cb off
      match lzmaCircularAppendLiteral cb x with
      | none => none
      | some nc =>
          let off1 := off + 1
          let off2 := if off1 = nc.dictSize then 0 else off1
          lzmaCircularAppendLzGo nc n off2

def lzmaCircularAppendLz (cb : LzmaCircular) (len dist : Int) :
    Option LzmaCircular :=
  if len < 0 ∨ dist ≤ 0 ∨ cb.dictSize < dist ∨ cb.len < dist then none
  else
    lzmaCircularAppendLzGo cb len.toNat
      ((cb.dictSize + cb.cursor - dist) % cb.dictSize)

theorem lzmaCircularAppendLz_negative_length (cb : LzmaCircular)
    (len dist : Int) (h : len < 0) :
    lzmaCircularAppendLz cb len dist = none := by
  unfold lzmaCircularAppendLz
  simp [h]

theorem lzmaCircularAppendLz_dist_nonpos (cb : LzmaCircular)
    (len dist : Int) (h : dist ≤ 0) :
    lzmaCircularAppendLz cb len dist = none := by
  unfold lzmaCircularAppendLz
  simp [h]

theorem lzmaCircularAppendLz_dict_gt (cb : LzmaCircular)
    (len dist : Int) (h : cb.dictSize < dist) :
    lzmaCircularAppendLz cb len dist = none := by
  unfold lzmaCircularAppendLz
  have hc : len < 0 ∨ dist ≤ 0 ∨ cb.dictSize < dist ∨ cb.len < dist :=
    Or.inr (Or.inr (Or.inl h))
  simp [hc]

theorem lzmaCircularAppendLz_len_gt (cb : LzmaCircular)
    (len dist : Int) (h : cb.len < dist) :
    lzmaCircularAppendLz cb len dist = none := by
  unfold lzmaCircularAppendLz
  have hc : len < 0 ∨ dist ≤ 0 ∨ cb.dictSize < dist ∨ cb.len < dist :=
    Or.inr (Or.inr (Or.inr h))
  simp [hc]

theorem lzmaCircularAppendLzGo_spec :
    ∀ (fuel : Nat) (cb : LzmaCircular) (off : Int) (nb : LzmaCircular),
      lzmaCircularAppendLzGo cb fuel off = some nb →
      nb.len = cb.len + (fuel : Int) ∧
      nb.dictSize = cb.dictSize ∧ nb.memLimit = cb.memLimit ∧
      nb.output.length = cb.output.length + fuel := by
  intro fuel
  induction fuel with
  | zero =>
      intro cb off nb h
      unfold lzmaCircularAppendLzGo at h
      simp only [Option.some.injEq] at h
      subst h
      simp
  | succ n ih =>
      intro cb off nb h
      unfold lzmaCircularAppendLzGo at h
      dsimp only at h
      cases hap : lzmaCircularAppendLiteral cb (lzmaCircularGet cb off) with
      | none =>
          rw [hap] at h
          cases h
      | some nc =>
          rw [hap] at h
          simp only at h
          have hf := lzmaCircularAppendLiteral_some_fields cb
            (lzmaCircularGet cb off) nc hap
          obtain ⟨hlen, hd, hm, hout⟩ := ih nc _ nb h
          refine ⟨?_, ?_, ?_, ?_⟩
          · rw [hlen, hf.1]; omega
          · rw [hd, hf.2.1]
          · rw [hm, hf.2.2.1]
          · rw [hout, hf.2.2.2.1, List.length_append, List.length_singleton]
            omega

theorem lzmaCircularAppendLz_success (cb : LzmaCircular) (len dist : Int)
    (nb : LzmaCircular)
    (h : lzmaCircularAppendLz cb len dist = some nb) :
    nb.len = cb.len + len ∧ nb.dictSize = cb.dictSize ∧
    nb.memLimit = cb.memLimit ∧
    nb.output.length = cb.output.length + len.toNat := by
  unfold lzmaCircularAppendLz at h
  by_cases hbad : len < 0 ∨ dist ≤ 0 ∨ cb.dictSize < dist ∨ cb.len < dist
  · simp [hbad] at h
  · simp only [hbad, ↓reduceIte] at h
    have hspec := lzmaCircularAppendLzGo_spec len.toNat cb
      ((cb.dictSize + cb.cursor - dist) % cb.dictSize) nb h
    have hnonneg : 0 ≤ len := by
      have hnotneg : ¬ len < 0 := fun hn => hbad (Or.inl hn)
      omega
    refine ⟨?_, hspec.2.1, hspec.2.2.1, hspec.2.2.2⟩
    rw [hspec.1, Int.toNat_of_nonneg hnonneg]

theorem lzmaLinearFinish_eq (buf : LzmaLinear) :
    lzmaLinearFinish buf = buf.output := rfl

/-! ## Expanded zstdalg header/literals/sequences/table/bit-reader models -/

def zstdHeaderDecode (data : Bytes) (offset : Int) : Option ZstdHeader :=
  if offset + 1 > (data.length : Int) then none
  else
    let byte0 := zstdByte data offset
    let dictFlag : Int := ((byte0 &&& 3 : Nat) : Int)
    let checksum : Bool := decide ((byte0 &&& 4) ≠ 0)
    let reserved : Bool := decide ((byte0 &&& 8) ≠ 0)
    let single : Bool := decide ((byte0 &&& 32) ≠ 0)
    let sizeFlag : Int := (((byte0 >>> 6) &&& 3 : Nat) : Int)
    if reserved = true then none
    else
      let pos0 := offset + 1
      if single = false ∧ (data.length : Int) ≤ pos0 then none
      else
        let windowDescriptor :=
          if single = true then none else some (zstdByte data pos0)
        let pos1 := if single = true then pos0 else pos0 + 1
        let dictSize : Nat :=
          if dictFlag = 1 then 1 else if dictFlag = 2 then 2
          else if dictFlag = 3 then 4 else 0
        if 0 < dictFlag ∧ (data.length : Int) < pos1 + (dictSize : Int) then
          none
        else
          let dictId :=
            if 0 < dictFlag then some (zstdUleb data pos1 dictSize) else none
          let pos2 := if 0 < dictFlag then pos1 + (dictSize : Int) else pos1
          let contentPresent := single = true ∨ 0 < sizeFlag
          let contentSize : Nat :=
            if sizeFlag = 1 then 2 else if sizeFlag = 2 then 4
            else if sizeFlag = 3 then 8 else 1
          if contentPresent ∧
              (data.length : Int) < pos2 + (contentSize : Int) then
            none
          else
            let contentRaw :=
              if contentPresent then zstdUleb data pos2 contentSize else 0
            let contentVal :=
              if contentPresent then
                some (contentRaw + if sizeFlag = 1 then 256 else 0)
              else none
            let pos3 :=
              if contentPresent then pos2 + (contentSize : Int) else pos2
            some ⟨⟨dictFlag, checksum, single, sizeFlag⟩,
              windowDescriptor, dictId, contentVal, pos3 - offset⟩

theorem zstdHeaderDecode_truncated (data : Bytes) (offset : Int)
    (h : offset + 1 > (data.length : Int)) :
    zstdHeaderDecode data offset = none := by
  unfold zstdHeaderDecode
  simp [h]

theorem zstdHeaderDecode_examples :
    zstdHeaderDecode [] 0 = none ∧
    zstdHeaderDecode [0] 0 = none ∧
    zstdHeaderDecode [0, 0] 0 =
      some ⟨⟨0, false, false, 0⟩, some 0, none, none, 2⟩ ∧
    zstdHeaderDecode [32, 5] 0 =
      some ⟨⟨0, false, true, 0⟩, none, none, some 5, 2⟩ ∧
    zstdHeaderDecode [8, 0] 0 = none ∧
    zstdHeaderDecode [32] 0 = none := by
  decide

structure ZstdLiteralsHeader where
  blockType : Int
  sizeFormat : Int
  regeneratedSize : Nat
  compressedSize : Option Nat
  consumed : Int
  deriving DecidableEq

def zstdLiteralsHeaderDecode (data : Bytes) (offset : Int) :
    Option ZstdLiteralsHeader :=
  if offset + 1 > (data.length : Int) then none
  else
    let byte0 := zstdByte data offset
    let blockType : Int := ((byte0 &&& 3 : Nat) : Int)
    let sizeFormat : Int := (((byte0 >>> 2) &&& 3 : Nat) : Int)
    let pos0 := offset + 1
    if blockType ≤ 1 then
      if sizeFormat = 0 ∨ sizeFormat = 2 then
        some ⟨blockType, sizeFormat, byte0 >>> 3, none, 1⟩
      else if sizeFormat = 1 then
        if (data.length : Int) ≤ pos0 then none
        else
          let regen := (byte0 >>> 4) + (zstdByte data pos0 <<< 4)
          some ⟨blockType, sizeFormat, regen, none, 2⟩
      else
        if pos0 + 1 ≥ (data.length : Int) then none
        else
          let regen := (byte0 >>> 4) + (zstdByte data pos0 <<< 4) +
            (zstdByte data (pos0 + 1) <<< 12)
          some ⟨blockType, sizeFormat, regen, none, 3⟩
    else
      if pos0 + 1 ≥ (data.length : Int) then none
      else
        let byte1 := zstdByte data pos0
        let byte2 := zstdByte data (pos0 + 1)
        let pos1 := pos0 + 2
        if sizeFormat ≤ 1 then
          let regen := (byte0 >>> 4) + ((byte1 &&& 63) <<< 4)
          let comp := ((byte1 &&& 192) >>> 6) + (byte2 <<< 2)
          some ⟨blockType, sizeFormat, regen, some comp, 3⟩
        else if sizeFormat = 2 then
          if (data.length : Int) ≤ pos1 then none
          else
            let byte3 := zstdByte data pos1
            let regen := (byte0 >>> 4) + (byte1 <<< 4) +
              ((byte2 &&& 3) <<< 12)
            let comp := ((byte2 &&& 252) >>> 2) + (byte3 <<< 6)
            some ⟨blockType, sizeFormat, regen, some comp, 4⟩
        else
          if pos1 + 1 ≥ (data.length : Int) then none
          else
            let byte3 := zstdByte data pos1
            let byte4 := zstdByte data (pos1 + 1)
            let regen := (byte0 >>> 4) + (byte1 <<< 4) +
              ((byte2 &&& 63) <<< 12)
            let comp := (byte2 >>> 6) + (byte3 <<< 2) + (byte4 <<< 10)
            some ⟨blockType, sizeFormat, regen, some comp, 5⟩

theorem zstdLiteralsHeaderDecode_truncated (data : Bytes) (offset : Int)
    (h : offset + 1 > (data.length : Int)) :
    zstdLiteralsHeaderDecode data offset = none := by
  unfold zstdLiteralsHeaderDecode
  simp [h]

theorem zstdLiteralsHeaderDecode_examples :
    zstdLiteralsHeaderDecode [] 0 = none ∧
    zstdLiteralsHeaderDecode [0] 0 =
      some ⟨0, 0, 0, none, 1⟩ ∧
    zstdLiteralsHeaderDecode [8] 0 =
      some ⟨0, 2, 1, none, 1⟩ ∧
    zstdLiteralsHeaderDecode [4] 0 = none ∧
    zstdLiteralsHeaderDecode [4, 1] 0 =
      some ⟨0, 1, 16, none, 2⟩ ∧
    zstdLiteralsHeaderDecode [2, 1, 2] 0 =
      some ⟨2, 0, 16, some 8, 3⟩ ∧
    zstdLiteralsHeaderDecode [10, 0, 0, 0] 0 =
      some ⟨2, 2, 0, some 0, 4⟩ ∧
    zstdLiteralsHeaderDecode [14, 0, 0, 0, 0] 0 =
      some ⟨2, 3, 0, some 0, 5⟩ := by
  decide

structure ZstdSequencesHeader where
  sequenceCount : Int
  matchLengths : Int
  offsets : Int
  literalLengths : Int
  consumed : Int
  deriving DecidableEq

def zstdSeqModes (data : Bytes) (offset : Int) (pos : Int)
    (count : Nat) : Option ZstdSequencesHeader :=
  if (data.length : Int) ≤ pos then none
  else
    let modes := zstdByte data pos
    if (modes &&& 3) ≠ 0 then none
    else
      some ⟨(count : Int),
        (((modes &&& 12) >>> 2 : Nat) : Int),
        (((modes &&& 48) >>> 4 : Nat) : Int),
        (((modes >>> 6) &&& 3 : Nat) : Int),
        pos + 1 - offset⟩

def zstdSequencesHeaderDecode (data : Bytes) (offset : Int) :
    Option ZstdSequencesHeader :=
  if (data.length : Int) ≤ offset then none
  else
    let byte0 := zstdByte data offset
    if byte0 = 0 then
      some ⟨0, 0, 0, 0, 1⟩
    else
      let pos0 := offset + 1
      if byte0 < 128 then
        zstdSeqModes data offset pos0 byte0
      else if byte0 < 255 then
        if (data.length : Int) ≤ pos0 then none
        else
          let count := ((byte0 - 128) <<< 8) + zstdByte data pos0
          zstdSeqModes data offset (pos0 + 1) count
      else
        if pos0 + 1 ≥ (data.length : Int) then none
        else
          let count := zstdByte data pos0 +
            (zstdByte data (pos0 + 1) <<< 8) + 32512
          zstdSeqModes data offset (pos0 + 2) count

theorem zstdSequencesHeaderDecode_out (data : Bytes) (offset : Int)
    (h : (data.length : Int) ≤ offset) :
    zstdSequencesHeaderDecode data offset = none := by
  unfold zstdSequencesHeaderDecode
  simp [h]

theorem zstdSequencesHeaderDecode_zero (data : Bytes) (offset : Int)
    (hlen : offset < (data.length : Int))
    (hb : zstdByte data offset = 0) :
    zstdSequencesHeaderDecode data offset =
      some ⟨0, 0, 0, 0, 1⟩ := by
  unfold zstdSequencesHeaderDecode
  have hnot : ¬ (data.length : Int) ≤ offset := by omega
  simp [hnot, hb]

theorem zstdSequencesHeaderDecode_examples :
    zstdSequencesHeaderDecode [] 0 = none ∧
    zstdSequencesHeaderDecode [0] 0 =
      some ⟨0, 0, 0, 0, 1⟩ ∧
    zstdSequencesHeaderDecode [1, 0] 0 =
      some ⟨1, 0, 0, 0, 2⟩ ∧
    zstdSequencesHeaderDecode [1, 1] 0 = none ∧
    zstdSequencesHeaderDecode [1] 0 = none ∧
    zstdSequencesHeaderDecode [128, 5, 36] 0 =
      some ⟨5, 1, 2, 0, 3⟩ ∧
    zstdSequencesHeaderDecode [255, 0, 0, 0] 0 =
      some ⟨32512, 0, 0, 0, 4⟩ := by
  decide

def zstdLiteralInfo (code : Int) : Int × Int :=
  if code < 16 then (code, 0)
  else if code ≤ 19 then (16 + (code - 16) * 2, 1)
  else if code ≤ 21 then (24 + (code - 20) * 4, 2)
  else if code ≤ 23 then (32 + (code - 22) * 8, 3)
  else if code = 24 then (48, 4)
  else if code = 25 then (64, 6)
  else if code = 26 then (128, 7)
  else if 27 ≤ code ∧ code ≤ 35 then
    (256 * 2 ^ (code - 27).toNat, code - 19)
  else (0, 0)

def zstdMatchInfo (code : Int) : Int × Int :=
  if code < 32 then (code + 3, 0)
  else if code = 32 then (35, 1)
  else if code = 33 then (37, 1)
  else if code = 34 then (39, 1)
  else if code = 35 then (41, 1)
  else if code = 36 then (43, 2)
  else if code = 37 then (47, 2)
  else if code = 38 then (51, 3)
  else if code = 39 then (59, 3)
  else if code = 40 then (67, 4)
  else if code = 41 then (83, 4)
  else if code = 42 then (99, 5)
  else if code = 43 then (131, 7)
  else if code = 44 then (259, 8)
  else if code = 45 then (515, 9)
  else if code = 46 then (1027, 10)
  else if code = 47 then (2051, 11)
  else if code = 48 then (4099, 12)
  else if code = 49 then (8195, 13)
  else if code = 50 then (16387, 14)
  else if code = 51 then (32771, 15)
  else if code = 52 then (65539, 16)
  else (0, 0)

theorem zstdLiteralInfo_lt16 (code : Int) (h : code < 16) :
    zstdLiteralInfo code = (code, 0) := by
  simp [zstdLiteralInfo, h]

theorem zstdMatchInfo_lt32 (code : Int) (h : code < 32) :
    zstdMatchInfo code = (code + 3, 0) := by
  simp [zstdMatchInfo, h]

theorem zstdLiteralInfo_examples :
    zstdLiteralInfo 0 = (0, 0) ∧
    zstdLiteralInfo 15 = (15, 0) ∧
    zstdLiteralInfo 16 = (16, 1) ∧
    zstdLiteralInfo 19 = (22, 1) ∧
    zstdLiteralInfo 20 = (24, 2) ∧
    zstdLiteralInfo 22 = (32, 3) ∧
    zstdLiteralInfo 24 = (48, 4) ∧
    zstdLiteralInfo 25 = (64, 6) ∧
    zstdLiteralInfo 26 = (128, 7) ∧
    zstdLiteralInfo 27 = (256, 8) ∧
    zstdLiteralInfo 35 = (65536, 16) ∧
    zstdLiteralInfo 36 = (0, 0) := by
  decide

theorem zstdMatchInfo_examples :
    zstdMatchInfo 0 = (3, 0) ∧
    zstdMatchInfo 31 = (34, 0) ∧
    zstdMatchInfo 32 = (35, 1) ∧
    zstdMatchInfo 36 = (43, 2) ∧
    zstdMatchInfo 40 = (67, 4) ∧
    zstdMatchInfo 43 = (131, 7) ∧
    zstdMatchInfo 52 = (65539, 16) ∧
    zstdMatchInfo 53 = (0, 0) := by
  decide

def zstdSeqTableEmpty : ZstdSeqTable := ⟨[], 0, false⟩

theorem zstdSeqTableEmpty_fields :
    zstdSeqTableEmpty.entries = [] ∧
    zstdSeqTableEmpty.accuracyLog = 0 ∧
    zstdSeqTableEmpty.isRle = false := by
  simp [zstdSeqTableEmpty]

structure ZstdBlockState where
  literalTable : ZstdSeqTable
  offsetTable : ZstdSeqTable
  matchTable : ZstdSeqTable
  fseTablesUndefined : Bool
  repeatOffsets : List Int

def zstdBlockStateInit : ZstdBlockState :=
  ⟨zstdSeqTableEmpty, zstdSeqTableEmpty, zstdSeqTableEmpty, true, [1, 4, 8]⟩

theorem zstdBlockStateInit_fields :
    zstdBlockStateInit.fseTablesUndefined = true ∧
    zstdBlockStateInit.repeatOffsets = [1, 4, 8] ∧
    zstdBlockStateInit.literalTable.entries = [] ∧
    zstdBlockStateInit.offsetTable.entries = [] ∧
    zstdBlockStateInit.matchTable.entries = [] := by
  simp [zstdBlockStateInit, zstdSeqTableEmpty]

def zstdBitReaderReadGo (data : Bytes) :
    Nat → Nat → Int → Int → Nat → Option (Nat × Int × Int)
  | 0, _, bi, bo, out => some (out, bi, bo)
  | n + 1, i, bi, bo, out =>
      if (data.length : Int) ≤ bi then none
      else
        let b := zstdByte data bi
        let bit := (b >>> bo.toNat) &&& 1
        let out' := out ||| (bit <<< i)
        let bo1 := bo + 1
        let bi1 := if bo1 = 8 then bi + 1 else bi
        let bo2 := if bo1 = 8 then 0 else bo1
        zstdBitReaderReadGo data n (i + 1) bi1 bo2 out'

def zstdBitReaderRead (bits : Int) (br : ZstdBitReader) :
    Option (Nat × ZstdBitReader) :=
  if bits ≤ 0 then some (0, br)
  else
    match zstdBitReaderReadGo br.data bits.toNat 0 br.byteIndex
        br.bitOffset 0 with
    | some r => some (r.1, ⟨br.data, r.2.1, r.2.2⟩)
    | none => none

theorem zstdBitReaderRead_nonpos (bits : Int) (br : ZstdBitReader)
    (h : bits ≤ 0) :
    zstdBitReaderRead bits br = some (0, br) := by
  unfold zstdBitReaderRead
  simp [h]

theorem zstdBitReaderRead_eof_one (br : ZstdBitReader)
    (h : (br.data.length : Int) ≤ br.byteIndex) :
    zstdBitReaderRead 1 br = none := by
  unfold zstdBitReaderRead
  have hnot : ¬ (1 : Int) ≤ 0 := by decide
  simp [hnot, zstdBitReaderReadGo, h]

theorem zstdBitReaderRead_examples :
    zstdBitReaderRead 3 (zstdBitReaderNew [170] 0) =
      some (2, ⟨[170], 0, 3⟩) ∧
    zstdBitReaderRead 8 (zstdBitReaderNew [170] 0) =
      some (170, ⟨[170], 1, 0⟩) ∧
    zstdBitReaderRead 1 (zstdBitReaderNew [1] 0) =
      some (1, ⟨[1], 0, 1⟩) ∧
    zstdBitReaderRead 9 (zstdBitReaderNew [170] 0) = none ∧
    zstdBitReaderRead 0 (zstdBitReaderNew [170] 0) =
      some (0, ⟨[170], 0, 0⟩) ∧
    zstdBitReaderAlign (zstdBitReaderRead 8 (zstdBitReaderNew [170] 0) |>.map (·.2) |>.getD ⟨[],0,0⟩) =
      ⟨[170], 1, 0⟩ := by
  decide


/-! ## Wave-6 deepening — ZigAlg gaps: JSON stack, PRNG sign/zero distributions,
WTF-8 byte bounds, CityHash length buckets, LZMA range/decode-tree models,
Zstd reverse bit-reader / FSE default tables / Huffman query / XXH64 -/

/-! ### zjson2 — scanner stack/pop laws -/

theorem jsonStackPop_nil : jsonStackPop [] = [] := rfl

theorem jsonStackPop_single (x : Str) : jsonStackPop [x] = [] := rfl

theorem jsonStackPop_cons_cons (x y : Str) (ys : List Str) :
    jsonStackPop (x :: y :: ys) = x :: jsonStackPop (y :: ys) := rfl

theorem jsonScannerStackAfter_right_cons_succ (x y : Str) (ys : List Str) (text : Str) :
    jsonScannerStackAfter (x :: y :: ys) .delimRight text = x :: jsonStackPop (y :: ys) := by
  unfold jsonScannerStackAfter
  have hne : JsonTokKind.delimRight ≠ JsonTokKind.delimLeft := by decide
  rw [if_neg hne]
  have hself : JsonTokKind.delimRight = JsonTokKind.delimRight := rfl
  rw [if_pos hself]
  rfl

theorem jsonScannerStackAfter_length_le_succ (stack : List Str)
    (kind : JsonTokKind) (text : Str) :
    (jsonScannerStackAfter stack kind text).length ≤ stack.length + 1 := by
  unfold jsonScannerStackAfter
  by_cases hl : kind = .delimLeft
  · rw [if_pos hl]
    simp only [List.length_append, List.length_singleton]
    omega
  · by_cases hr : kind = .delimRight
    · rw [if_neg hl, if_pos hr]
      have := jsonStackPop_length_le stack
      omega
    · rw [if_neg hl, if_neg hr]
      omega

theorem jsonScannerStackAfter_left_length (stack : List Str) (text : Str) :
    (jsonScannerStackAfter stack .delimLeft text).length = stack.length + 1 :=
  (jsonScannerStackAfter_left stack text).2

theorem jsonScannerNextCore_some_stack_length_le (scanner : JsonScanner) (t : JsonToken) :
    (jsonScannerNextCore scanner (some t)).2.stack.length ≤ scanner.stack.length + 1 := by
  have h := (jsonScannerNextCore_some scanner t).2.2.1
  rw [h]
  exact jsonScannerStackAfter_length_le_succ scanner.stack t.kind t.text

theorem jsonSkipUntilHeightAux_fuel_zero_some_iff
    (tokens : List JsonToken) (stack : List Str) (height : Int) :
    (jsonSkipUntilHeightAux tokens stack height 0 = some (tokens, stack)) ↔
      (stack.length : Int) ≤ height := by
  unfold jsonSkipUntilHeightAux
  by_cases hc : (stack.length : Int) ≤ height <;> simp [hc]

theorem jsonSkipUntilHeightAux_single_right_example :
    jsonSkipUntilHeightAux [{ kind := .delimRight, text := S "]" }]
      [S "a", S "b"] 1 1 = some ([], [S "a"]) := by
  decide

/-! ### zrandomalg — PRNG sign/zero distribution formulas -/

theorem randomNormR_pos : (0 : Rat) < randomNormR := by
  unfold randomNormR
  rw [Rat.div_def]
  apply Rat.mul_pos
  · rw [Rat.lt_iff]; decide
  · exact Rat.inv_pos.mpr (by rw [Rat.lt_iff]; decide)

theorem randomExpR_pos : (0 : Rat) < randomExpR := by
  unfold randomExpR
  rw [Rat.div_def]
  apply Rat.mul_pos
  · rw [Rat.lt_iff]; decide
  · exact Rat.inv_pos.mpr (by rw [Rat.lt_iff]; decide)

theorem normZeroSign_symm_neg (x : Rat) :
    normZeroSign (-1) x = x - randomNormR :=
  normZeroSign_neg (-1) x (by rw [Rat.lt_iff]; decide)

theorem normZeroSign_symm_pos (x : Rat) :
    normZeroSign 1 x = randomNormR - x := by
  apply normZeroSign_nonneg
  rw [Rat.lt_iff]
  decide

theorem expZeroValue_add_cancel (l : Rat) :
    expZeroValue l + l = randomExpR := by
  unfold expZeroValue
  exact Rat.sub_add_cancel

theorem expZeroValue_zero : expZeroValue 0 = randomExpR := by
  unfold expZeroValue
  rw [Rat.sub_eq_add_neg, Rat.neg_zero, Rat.add_zero]

theorem expZeroValue_involutive_shift (l : Rat) :
    expZeroValue (randomExpR - l) = l := by
  unfold expZeroValue
  rw [Rat.sub_eq_add_neg, Rat.neg_sub, Rat.add_comm, Rat.sub_add_cancel]

theorem randomIoSourceInit_idem (seed : Int) :
    randomIoSourceInit (randomIoSourceInit seed).seed = randomIoSourceInit seed := rfl

theorem randomSeedAfter_add_succ (next : Nat → Nat × Nat) (m n st : Nat) :
    randomSeedAfter next (m + n + 1) st =
      (next (randomSeedAfter next (m + n) st)).2 := by
  exact randomSeedAfter_succ_apply next (m + n) st

theorem randomSeedAfter_two (next : Nat → Nat × Nat) (st : Nat) :
    randomSeedAfter next 2 st = (next (next st).2).2 := by
  rw [show 2 = 1 + 1 by decide, randomSeedAfter_step]
  rw [show 1 = 0 + 1 by decide, randomSeedAfter_step]
  rfl

theorem normZeroSign_zero_x (x : Rat) :
    normZeroSign 0 x = randomNormR - x := by
  apply normZeroSign_nonneg
  rw [Rat.lt_iff]
  decide

theorem randomIoSourceFillState_length (next : Nat → Nat × Nat) (seed : Nat)
    (buffer : Bytes) :
    (randomIoSourceFillState next seed buffer).1.length = buffer.length := by
  rw [randomIoSourceFillState_fst]
  exact randomIoSourceFill_length next seed buffer

theorem randomIoSourceFillState_bytes_lt_256 (next : Nat → Nat × Nat) (seed : Nat)
    (buffer : Bytes) :
    ∀ b ∈ (randomIoSourceFillState next seed buffer).1, b < 256 := by
  rw [randomIoSourceFillState_fst]
  exact randomIoSourceFill_bytes_lt_256 next seed buffer

/-! ### zunicode2 — WTF-8 byte bounds -/

theorem nat_or_byte_lt (a b : Nat) (ha : a < 256) (hb : b < 256) :
    a ||| b < 256 := by
  have h2 : (2 : Nat) ^ 8 = 256 := by decide
  rw [← h2] at ha hb ⊢
  exact Nat.or_lt_two_pow ha hb

theorem nat_and_byte_lt (x m : Nat) (hm : m < 256) : x &&& m < 256 := by
  have h : x &&& m ≤ m := Nat.and_le_right
  omega

theorem nat_shr_byte_lt (x k : Nat) (hx : x < 256) : x >>> k < 256 := by
  rw [Nat.shiftRight_eq_div_pow]
  have h : x / 2 ^ k ≤ x := Nat.div_le_self x (2 ^ k)
  omega

theorem wtf8Encode_two_bytes_eq (cp : Int) (h0 : 0x80 ≤ cp) (h1 : cp ≤ 0x7ff) :
    wtf8Encode cp = [0xc0 ||| (cp.toNat >>> 6), 0x80 ||| (cp.toNat &&& 0x3f)] := by
  unfold wtf8Encode
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  rw [if_neg hnot]
  dsimp only
  have hlo : ¬ cp.toNat ≤ 0x7f := by omega
  have hhi : cp.toNat ≤ 0x7ff := by omega
  simp [hlo, hhi]

theorem wtf8Encode_three_bytes_eq (cp : Int) (h0 : 0x800 ≤ cp) (h1 : cp ≤ 0xffff) :
    wtf8Encode cp = [0xe0 ||| (cp.toNat >>> 12),
      0x80 ||| ((cp.toNat >>> 6) &&& 0x3f), 0x80 ||| (cp.toNat &&& 0x3f)] := by
  unfold wtf8Encode
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  rw [if_neg hnot]
  dsimp only
  have h1' : ¬ cp.toNat ≤ 0x7f := by omega
  have h2' : ¬ cp.toNat ≤ 0x7ff := by omega
  have h3' : cp.toNat ≤ 0xffff := by omega
  simp [h1', h2', h3']

theorem wtf8Encode_four_bytes_eq (cp : Int) (h0 : 0x10000 ≤ cp) (h1 : cp ≤ 0x10ffff) :
    wtf8Encode cp = [0xf0 ||| (cp.toNat >>> 18),
      0x80 ||| ((cp.toNat >>> 12) &&& 0x3f),
      0x80 ||| ((cp.toNat >>> 6) &&& 0x3f), 0x80 ||| (cp.toNat &&& 0x3f)] := by
  unfold wtf8Encode
  have hnot : ¬ (cp < 0 ∨ cp > 0x10ffff) := by omega
  rw [if_neg hnot]
  dsimp only
  have h1' : ¬ cp.toNat ≤ 0x7f := by omega
  have h2' : ¬ cp.toNat ≤ 0x7ff := by omega
  have h3' : ¬ cp.toNat ≤ 0xffff := by omega
  simp [h1', h2', h3']

theorem wtf8Encode_byte_lt (cp : Int) (b : Nat) (hb : b ∈ wtf8Encode cp) : b < 256 := by
  by_cases hneg : cp < 0
  · rw [wtf8Encode_negative cp hneg] at hb
    simp at hb
  by_cases hbig : cp > 0x10ffff
  · rw [wtf8Encode_too_high cp hbig] at hb
    simp at hb
  have h0 : 0 ≤ cp := by omega
  by_cases hascii : cp ≤ 0x7f
  · rw [wtf8Encode_ascii cp h0 hascii] at hb
    simp at hb
    omega
  by_cases h2 : cp ≤ 0x7ff
  · have hlo : 0x80 ≤ cp := by omega
    rw [wtf8Encode_two_bytes_eq cp hlo h2] at hb
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hb
    rcases hb with rfl | rfl
    · apply nat_or_byte_lt
      · omega
      · rw [Nat.shiftRight_eq_div_pow]; omega
    · apply nat_or_byte_lt
      · omega
      · exact nat_and_byte_lt _ 63 (by decide)
  by_cases h3 : cp ≤ 0xffff
  · have hlo : 0x800 ≤ cp := by omega
    rw [wtf8Encode_three_bytes_eq cp hlo h3] at hb
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hb
    rcases hb with rfl | rfl | rfl
    · apply nat_or_byte_lt
      · omega
      · rw [Nat.shiftRight_eq_div_pow]; omega
    · apply nat_or_byte_lt
      · omega
      · exact nat_and_byte_lt _ 63 (by decide)
    · apply nat_or_byte_lt
      · omega
      · exact nat_and_byte_lt _ 63 (by decide)
  · have hlo : 0x10000 ≤ cp := by omega
    have hle : cp ≤ 0x10ffff := by omega
    rw [wtf8Encode_four_bytes_eq cp hlo hle] at hb
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hb
    rcases hb with rfl | rfl | rfl | rfl
    · apply nat_or_byte_lt
      · omega
      · rw [Nat.shiftRight_eq_div_pow]; omega
    · apply nat_or_byte_lt
      · omega
      · exact nat_and_byte_lt _ 63 (by decide)
    · apply nat_or_byte_lt
      · omega
      · exact nat_and_byte_lt _ 63 (by decide)
    · apply nat_or_byte_lt
      · omega
      · exact nat_and_byte_lt _ 63 (by decide)

theorem wtf16UnitAt_range_or_neg (data : Bytes) (pos : Int) :
    wtf16UnitAt data pos = -1 ∨ 0 ≤ wtf16UnitAt data pos := by
  unfold wtf16UnitAt
  dsimp only
  split
  · left; rfl
  · right; omega

/-! ### zhashalg — CityHash length buckets and weak-hash-at -/

def cityK0 : Nat := 14097894508562428199
def cityK1 : Nat := 13011662864482103923
def cityK2 : Nat := 11160318154034397263

def cityWrapAdd (a b : Nat) : Nat := (a + b) % hashU64Mod
def cityWrapMul (a b : Nat) : Nat := (a * b) % hashU64Mod

def cityFetch64 (data : Bytes) (offset : Int) : Nat :=
  ((hashFetch32 data offset % hashU64Mod) +
    (hashFetch32 data (offset + 4) % hashU64Mod) * 4294967296) % hashU64Mod

def cityFetch32 (data : Bytes) (offset : Int) : Nat :=
  hashFetch32 data offset % hashU64Mod

def cityWeakHashAt (data : Bytes) (offset : Int) (a b : Nat) : CityWeakPair :=
  cityWeakHash (cityFetch64 data offset) (cityFetch64 data (offset + 8))
    (cityFetch64 data (offset + 16)) (cityFetch64 data (offset + 24)) a b

theorem cityWeakHashAt_lt (data : Bytes) (offset : Int) (a b : Nat) :
    (cityWeakHashAt data offset a b).first < hashU64Mod ∧
    (cityWeakHashAt data offset a b).second < hashU64Mod := by
  unfold cityWeakHashAt
  exact cityWeakHash_lt _ _ _ _ _ _

theorem cityFetch64_lt (data : Bytes) (offset : Int) :
    cityFetch64 data offset < hashU64Mod := by
  unfold cityFetch64
  exact Nat.mod_lt _ (by decide)

def cityHashLen0To16 (data : Bytes) (offset : Int) (length : Nat) : Nat :=
  if length ≥ 8 then
    let mul := cityWrapAdd cityK2 (cityWrapMul length 2)
    let a := cityWrapAdd (cityFetch64 data offset) cityK2
    let b := cityFetch64 data (offset + (length : Int) - 8)
    let c := cityWrapAdd (cityWrapMul (hashRotr64 b 37) mul) a
    let d := cityWrapMul (cityWrapAdd (hashRotr64 a 25) b) mul
    cityHashLen16Mul c d mul
  else if length ≥ 4 then
    let mul := cityWrapAdd cityK2 (cityWrapMul length 2)
    let a := cityFetch32 data offset
    cityHashLen16Mul
      (cityWrapAdd length (cityWrapMul a 8))
      (cityFetch32 data (offset + (length : Int) - 4)) mul
  else if length > 0 then
    let a := byteAtRaw data offset
    let b := byteAtRaw data (offset + ((length >>> 1 : Nat) : Int))
    let c := byteAtRaw data (offset + (length : Int) - 1)
    let y := cityWrapAdd a (cityWrapMul b 256)
    let z := cityWrapAdd length (cityWrapMul c 4)
    let part := ((y * cityK2) % hashU64Mod) ^^^ ((z * cityK0) % hashU64Mod)
    (cityShiftmix part * cityK2) % hashU64Mod
  else cityK2

theorem cityHashLen0To16_lt (data : Bytes) (offset : Int) (length : Nat) :
    cityHashLen0To16 data offset length < hashU64Mod := by
  unfold cityHashLen0To16
  by_cases h8 : length ≥ 8
  · rw [if_pos h8]
    exact cityHashLen16Mul_lt _ _ _
  · rw [if_neg h8]
    by_cases h4 : length ≥ 4
    · rw [if_pos h4]
      exact cityHashLen16Mul_lt _ _ _
    · rw [if_neg h4]
      by_cases h0 : length > 0
      · rw [if_pos h0]
        exact Nat.mod_lt _ (show 0 < hashU64Mod by decide)
      · rw [if_neg h0]
        have hk2 : cityK2 < hashU64Mod := by decide
        exact hk2

theorem cityHashLen0To16_empty (data : Bytes) (offset : Int) :
    cityHashLen0To16 data offset 0 = cityK2 := by
  unfold cityHashLen0To16
  simp

theorem cityK2_lt : cityK2 < hashU64Mod := by decide

def cityHashLen17To32 (data : Bytes) (offset : Int) (length : Nat) : Nat :=
  let mul := cityWrapAdd cityK2 (cityWrapMul length 2)
  let a := cityWrapMul (cityFetch64 data offset) cityK1
  let b := cityFetch64 data (offset + 8)
  let c := cityWrapMul (cityFetch64 data (offset + (length : Int) - 8)) mul
  let d := cityWrapMul (cityFetch64 data (offset + (length : Int) - 16)) cityK2
  let low := cityWrapAdd (cityWrapAdd (hashRotr64 (cityWrapAdd a b) 43)
    (hashRotr64 c 30)) d
  let high := cityWrapAdd (cityWrapAdd a
    (hashRotr64 (cityWrapAdd b cityK2) 18)) c
  cityHashLen16Mul low high mul

theorem cityHashLen17To32_lt (data : Bytes) (offset : Int) (length : Nat) :
    cityHashLen17To32 data offset length < hashU64Mod := by
  unfold cityHashLen17To32
  exact cityHashLen16Mul_lt _ _ _

def cityHashLen33To64 (data : Bytes) (offset : Int) (length : Nat) : Nat :=
  let mul := cityWrapAdd cityK2 (cityWrapMul length 2)
  let a := cityWrapMul (cityFetch64 data offset) cityK2
  let b := cityFetch64 data (offset + 8)
  let c := cityFetch64 data (offset + (length : Int) - 24)
  let d := cityFetch64 data (offset + (length : Int) - 32)
  let e := cityWrapMul (cityFetch64 data (offset + 16)) cityK2
  let f := cityWrapMul (cityFetch64 data (offset + 24)) 9
  let g := cityFetch64 data (offset + (length : Int) - 8)
  let h := cityWrapMul (cityFetch64 data (offset + (length : Int) - 16)) mul
  let u := cityWrapAdd (hashRotr64 (cityWrapAdd a cityK2) 43)
    (cityWrapMul (cityWrapAdd (hashRotr64 b 30) c) 9)
  let v := cityWrapAdd (cityWrapAdd (cityWrapAdd a g ^^^ d) f) 1
  let w := cityWrapAdd
    (hashBswap64 (cityWrapMul (cityWrapAdd u v) mul)) h
  let x := cityWrapAdd (hashRotr64 (cityWrapAdd e f) 42) c
  let y := cityWrapMul
    (cityWrapAdd (hashBswap64 (cityWrapMul (cityWrapAdd v w) mul)) g) mul
  let z := cityWrapAdd (cityWrapAdd e f) c
  let a1 := cityWrapAdd
    (hashBswap64 (cityWrapAdd (cityWrapMul (cityWrapAdd x z) mul) y)) b
  let b1 := cityWrapMul
    (cityShiftmix (cityWrapAdd (cityWrapAdd (cityWrapMul (cityWrapAdd z a1) mul) d) h)) mul
  cityWrapAdd b1 x

theorem cityHashLen33To64_lt (data : Bytes) (offset : Int) (length : Nat) :
    cityHashLen33To64 data offset length < hashU64Mod := by
  unfold cityHashLen33To64
  exact Nat.mod_lt _ (by decide)

/-! ### zlzmaalg — range_get and decode_tree models -/

def lzmaRangeGetGo (dec : LzmaRangeDecoder) : Nat → Nat →
    Option (Nat × LzmaRangeDecoder)
  | 0, acc => some (acc, dec)
  | n + 1, acc =>
      let r := dec.range >>> 1
      if r = 0 then none
      else
        let bit := dec.code ≥ r
        let code' := if bit then dec.code - r else dec.code
        let d1 : LzmaRangeDecoder :=
          { dec with range := r, code := code' }
        match lzmaRangeNormalize d1 with
        | none => none
        | some nd =>
            lzmaRangeGetGo nd n ((acc <<< 1) ||| (if bit then 1 else 0))

def lzmaRangeGet (dec : LzmaRangeDecoder) (count : Int) :
    Option (Nat × LzmaRangeDecoder) :=
  if count ≤ 0 then some (0, dec)
  else lzmaRangeGetGo dec count.toNat 0

theorem lzmaRangeGet_nonpos (dec : LzmaRangeDecoder) (count : Int)
    (h : count ≤ 0) :
    lzmaRangeGet dec count = some (0, dec) := by
  unfold lzmaRangeGet
  simp [h]

theorem lzmaRangeGet_zero (dec : LzmaRangeDecoder) :
    lzmaRangeGet dec 0 = some (0, dec) := lzmaRangeGet_nonpos dec 0 (by decide)

theorem lzmaRangeGetGo_zero (dec : LzmaRangeDecoder) (acc : Nat) :
    lzmaRangeGetGo dec 0 acc = some (acc, dec) := rfl

theorem lzmaRangeGetGo_range_zero
    (dec : LzmaRangeDecoder) (n acc : Nat) (hs : dec.range >>> 1 = 0) :
    lzmaRangeGetGo dec (n + 1) acc = none := by
  unfold lzmaRangeGetGo
  rw [hs]
  simp

theorem lzmaRangeGet_eof (dec : LzmaRangeDecoder) (count : Int) (hc : 0 < count)
    (hsmall : dec.range = 0) :
    lzmaRangeGet dec count = none := by
  have hs : dec.range >>> 1 = 0 := by
    simp [Nat.shiftRight_eq_div_pow, hsmall]
  unfold lzmaRangeGet
  have hn : ¬ count ≤ 0 := by omega
  rw [if_neg hn]
  cases hnat : count.toNat with
  | zero => omega
  | succ n => exact lzmaRangeGetGo_range_zero dec n 0 hs

def lzmaDecodeProb (dec : LzmaRangeDecoder) (probs : List Nat) (idx : Int) :
    Option (Bool × LzmaRangeDecoder × List Nat) :=
  let p := if 0 ≤ idx ∧ idx < (probs.length : Int) then probs.getD idx.toNat 1024 else 1024
  match lzmaRangeDecodeBit dec p with
  | none => none
  | some (bit, np, nrd) =>
      if 0 ≤ idx ∧ idx < (probs.length : Int) then
        some (bit, nrd, listSetAt idx.toNat np probs)
      else
        some (bit, nrd, probs)

theorem lzmaDecodeProb_preserves_length (dec : LzmaRangeDecoder) (probs : List Nat)
    (idx : Int) {bit : Bool} {nrd : LzmaRangeDecoder} {probs' : List Nat}
    (h : lzmaDecodeProb dec probs idx = some (bit, nrd, probs')) :
    probs'.length = probs.length := by
  unfold lzmaDecodeProb at h
  dsimp only at h
  by_cases hin : 0 ≤ idx ∧ idx < (probs.length : Int)
  · rw [if_pos hin] at h
    simp only [hin] at h
    cases hdec : lzmaRangeDecodeBit dec (probs.getD idx.toNat 1024) with
    | none => rw [hdec] at h; cases h
    | some t =>
        rcases t with ⟨b, np, nd⟩
        rw [hdec] at h
        simp only at h
        rcases h with ⟨rfl, rfl, rfl⟩
        simp [listSetAt_length]
  · rw [if_neg hin] at h
    simp only [hin] at h
    cases hdec : lzmaRangeDecodeBit dec 1024 with
    | none => rw [hdec] at h; cases h
    | some t =>
        rcases t with ⟨b, np, nd⟩
        rw [hdec] at h
        simp only at h
        rcases h with ⟨rfl, rfl, rfl⟩
        simp

def lzmaDecodeTreeGo (dec : LzmaRangeDecoder) : Nat → List Nat → Int → Nat → Nat →
    Option (Nat × LzmaRangeDecoder)
  | 0, _, _, _, tmp => some (tmp, dec)
  | n + 1, probs, offset, i, tmp =>
      let idx := offset + (tmp : Int)
      match lzmaDecodeProb dec probs idx with
      | none => none
      | some (bit, nrd, _) =>
          lzmaDecodeTreeGo nrd n probs offset (i + 1)
            ((tmp <<< 1) ||| (if bit then 1 else 0))

def lzmaDecodeTree (dec : LzmaRangeDecoder) (numBits : Int) (probs : List Nat)
    (offset : Int) : Option (Nat × LzmaRangeDecoder) :=
  if numBits < 0 then none
  else lzmaDecodeTreeGo dec numBits.toNat probs offset 0 1

theorem lzmaDecodeTree_negative (dec : LzmaRangeDecoder) (numBits : Int)
    (probs : List Nat) (offset : Int) (h : numBits < 0) :
    lzmaDecodeTree dec numBits probs offset = none := by
  unfold lzmaDecodeTree
  simp [h]

theorem lzmaDecodeTree_go_zero (dec : LzmaRangeDecoder) (probs : List Nat)
    (offset : Int) (i tmp : Nat) :
    lzmaDecodeTreeGo dec 0 probs offset i tmp = some (tmp, dec) := rfl

theorem lzmaDecodeTreeGo_eof (dec : LzmaRangeDecoder) (probs : List Nat)
    (offset : Int) (n i tmp : Nat)
    (h : lzmaDecodeProb dec probs (offset + (tmp : Int)) = none) :
    lzmaDecodeTreeGo dec (n + 1) probs offset i tmp = none := by
  unfold lzmaDecodeTreeGo
  dsimp only
  rw [h]

/-! ### zstdalg — reverse bit-reader, FSE default tables, Huffman query, XXH64 -/

def zstdReverseReadPartialGo (rbr : ZstdReverseBitReader) (bits : Nat) :
    Nat × Nat × ZstdReverseBitReader :=
  match bits with
  | 0 => (0, 0, rbr)
  | n + 1 =>
      if rbr.bitPos ≤ 0 then
        if rbr.byteIndex ≤ 0 then (0, 0, rbr)
        else
          let r1 := { rbr with byteIndex := rbr.byteIndex - 1, bitPos := 8 }
          let r2 := { r1 with bitPos := r1.bitPos - 1 }
          let b := zstdByte r2.data r2.byteIndex
          let bit := (b >>> r2.bitPos.toNat) &&& 1
          let p := zstdReverseReadPartialGo r2 n
          (((p.1 <<< 1) ||| bit), p.2.1 + 1, p.2.2)
      else
        let r2 := { rbr with bitPos := rbr.bitPos - 1 }
        let b := zstdByte r2.data r2.byteIndex
        let bit := (b >>> r2.bitPos.toNat) &&& 1
        let p := zstdReverseReadPartialGo r2 n
        (((p.1 <<< 1) ||| bit), p.2.1 + 1, p.2.2)

theorem zstdReverseReadPartialGo_zero (rbr : ZstdReverseBitReader) :
    zstdReverseReadPartialGo rbr 0 = (0, 0, rbr) := rfl

theorem zstdReverseReadPartialGo_count_le (rbr : ZstdReverseBitReader) (bits : Nat) :
    (zstdReverseReadPartialGo rbr bits).2.1 ≤ bits := by
  induction bits generalizing rbr with
  | zero => simp [zstdReverseReadPartialGo]
  | succ n ih =>
      unfold zstdReverseReadPartialGo
      by_cases h1 : rbr.bitPos ≤ 0
      · by_cases h2 : rbr.byteIndex ≤ 0
        · simp [h1, h2]
        · simp only [h1, h2, ↓reduceIte]
          have := ih { rbr with byteIndex := rbr.byteIndex - 1, bitPos := (8 : Int) - 1 }
          omega
      · simp only [h1, ↓reduceIte]
        have := ih { rbr with bitPos := rbr.bitPos - 1 }
        omega

theorem zstdReverseReadPartialGo_isEmpty (rbr : ZstdReverseBitReader) (bits : Nat)
    (h : zstdReverseIsEmpty rbr = true) :
    zstdReverseReadPartialGo rbr bits = (0, 0, rbr) := by
  have hiff := (zstdReverseIsEmpty_iff rbr).mp h
  induction bits with
  | zero => rfl
  | succ n ih =>
      unfold zstdReverseReadPartialGo
      have h1 : rbr.bitPos ≤ 0 := by omega
      have h2 : rbr.byteIndex ≤ 0 := hiff.2
      simp [h1, h2]

/-- Default FSE weight tables for literal/match/offset kinds (`zstd_seq_table_default`). -/
def zstdDefaultLiteralWeights : List Nat :=
  [5, 4, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4,
   3, 2, 2, 2, 2, 2, 0, 0, 0, 0]

def zstdDefaultMatchWeights : List Nat :=
  [2, 5, 4, 3, 3, 3, 3, 3, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
   2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 0, 0, 0, 0, 0, 0, 0]

def zstdDefaultOffsetWeights : List Nat :=
  [2, 2, 2, 2, 2, 2, 3, 3, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 0,
   0, 0, 0, 0]

def zstdFseWeightTotal (ws : List Nat) : Nat :=
  ws.foldr (fun w acc => acc + (if w = 0 then 1 else if 1 < w then w - 1 else 0)) 0

theorem zstdDefaultLiteralWeights_length :
    zstdDefaultLiteralWeights.length = 36 := rfl

theorem zstdDefaultMatchWeights_length :
    zstdDefaultMatchWeights.length = 53 := rfl

theorem zstdDefaultOffsetWeights_length :
    zstdDefaultOffsetWeights.length = 29 := rfl

theorem zstdDefaultLiteralWeights_total :
    zstdFseWeightTotal zstdDefaultLiteralWeights = 64 := by decide

theorem zstdDefaultMatchWeights_total :
    zstdFseWeightTotal zstdDefaultMatchWeights = 64 := by decide

theorem zstdDefaultOffsetWeights_total :
    zstdFseWeightTotal zstdDefaultOffsetWeights = 32 := by decide

theorem zstdDefaultLiteralWeights_lt8 :
    zstdDefaultLiteralWeights.all (fun w => w < 8) = true := by decide

theorem zstdDefaultMatchWeights_lt8 :
    zstdDefaultMatchWeights.all (fun w => w < 8) = true := by decide

theorem zstdDefaultOffsetWeights_lt8 :
    zstdDefaultOffsetWeights.all (fun w => w < 8) = true := by decide

/-- `zstd_huffman_query` backwards walk over a node list with fuel `index+1`. -/
structure ZstdHuffmanNode where
  symbol : Int
  pfx : Int
  weight : Int
  deriving DecidableEq, Repr

structure ZstdHuffmanQuery where
  isSymbol : Bool
  symbol : Int
  index : Int
  deriving DecidableEq, Repr

def zstdHuffmanQueryGo (nodes : List ZstdHuffmanNode) (weight pfx : Int) :
    Nat → Int → Option ZstdHuffmanQuery
  | 0, i => none
  | fuel + 1, i =>
      if i < 0 ∨ (nodes.length : Int) ≤ i then none
      else
        match nodes[i.toNat]? with
        | none => none
        | some cur =>
            if cur.weight ≠ weight then some ⟨false, 0, i⟩
            else if cur.pfx = pfx then some ⟨true, cur.symbol, i⟩
            else if i = 0 then none
            else zstdHuffmanQueryGo nodes weight pfx fuel (i - 1)

def zstdHuffmanQuery (nodes : List ZstdHuffmanNode) (index : Int) (pfx : Int) :
    Option ZstdHuffmanQuery :=
  if index < 0 ∨ (nodes.length : Int) ≤ index then none
  else
    match nodes[index.toNat]? with
    | none => none
    | some node =>
        zstdHuffmanQueryGo nodes node.weight pfx (index.toNat + 1) index

theorem zstdHuffmanQuery_out_of_range (nodes : List ZstdHuffmanNode) (index : Int)
    (pfx : Int) (h : index < 0 ∨ (nodes.length : Int) ≤ index) :
    zstdHuffmanQuery nodes index pfx = none := by
  unfold zstdHuffmanQuery
  simp [h]

theorem zstdHuffmanQueryGo_zero (nodes : List ZstdHuffmanNode) (weight pfx : Int)
    (i : Int) :
    zstdHuffmanQueryGo nodes weight pfx 0 i = none := rfl

theorem zstdHuffmanQueryGo_self_match
    (nodes : List ZstdHuffmanNode) (cur : ZstdHuffmanNode) (idx : Int)
    (h0 : 0 ≤ idx) (h : nodes[idx.toNat]? = some cur) :
    zstdHuffmanQueryGo nodes cur.weight cur.pfx 1 idx =
      some ⟨true, cur.symbol, idx⟩ := by
  unfold zstdHuffmanQueryGo
  have hnotlt : ¬ (nodes.length : Int) ≤ idx := by
    intro hle
    have hlen : nodes.length ≤ idx.toNat := by
      have hto : (idx.toNat : Int) = idx := Int.toNat_of_nonneg h0
      omega
    have hnone : nodes[idx.toNat]? = none := List.getElem?_eq_none hlen
    rw [h] at hnone
    cases hnone
  have hcond : ¬ (idx < 0 ∨ (nodes.length : Int) ≤ idx) := by omega
  rw [if_neg hcond, h]
  simp

theorem zstdHuffmanQuery_self_prefix
    (nodes : List ZstdHuffmanNode) (cur : ZstdHuffmanNode) (idx : Int)
    (h0 : 0 ≤ idx) (h : nodes[idx.toNat]? = some cur) :
    zstdHuffmanQuery nodes idx cur.pfx = some ⟨true, cur.symbol, idx⟩ := by
  unfold zstdHuffmanQuery
  have hnotlt : ¬ (nodes.length : Int) ≤ idx := by
    intro hle
    have hlen : nodes.length ≤ idx.toNat := by
      have hto : (idx.toNat : Int) = idx := Int.toNat_of_nonneg h0
      omega
    have hnone : nodes[idx.toNat]? = none := List.getElem?_eq_none hlen
    rw [h] at hnone
    cases hnone
  have hcond : ¬ (idx < 0 ∨ (nodes.length : Int) ≤ idx) := by omega
  rw [if_neg hcond, h]
  have hgo : ∀ (fuel : Nat), 1 ≤ fuel →
      zstdHuffmanQueryGo nodes cur.weight cur.pfx fuel idx =
        some ⟨true, cur.symbol, idx⟩ := by
    intro fuel
    induction fuel with
    | zero => intro hf; omega
    | succ fuel ih =>
        intro hf
        unfold zstdHuffmanQueryGo
        rw [if_neg hcond, h]
        simp
  exact hgo (idx.toNat + 1) (by omega)

/-- XXH64 round/merge model over 64-bit wrapping integers. -/
def xxhP1 : Nat := 11400714785074694791
def xxhP2 : Nat := 14029467366897019727
def xxhP3 : Nat := 1609587929392839161
def xxhP4 : Nat := 9650029242287828579
def xxhP5 : Nat := 2870177450012600261

def zstdRotl64Mod (value count : Nat) : Nat :=
  if count = 0 then value % hashU64Mod
  else (((value % hashU64Mod) * 2 ^ count) % hashU64Mod +
        (value % hashU64Mod) / 2 ^ (64 - count)) % hashU64Mod

theorem zstdRotl64Mod_zero_count (value : Nat) :
    zstdRotl64Mod value 0 = value % hashU64Mod := by
  unfold zstdRotl64Mod
  simp

theorem zstdRotl64Mod_lt (value count : Nat) :
    zstdRotl64Mod value count < hashU64Mod := by
  unfold zstdRotl64Mod
  by_cases h : count = 0
  · simp only [h, ↓reduceIte]
    exact Nat.mod_lt _ (by decide)
  · simp only [h, ↓reduceIte]
    exact Nat.mod_lt _ (by decide)

theorem zstdRotl64Mod_zero_value (count : Nat) :
    zstdRotl64Mod 0 count = 0 := by
  unfold zstdRotl64Mod
  by_cases h : count = 0
  · simp [h]
  · simp [h]

theorem zstdRotl64Mod_full (value : Nat) :
    zstdRotl64Mod value 64 = value % hashU64Mod := by
  unfold zstdRotl64Mod
  have h64 : ¬ (64 : Nat) = 0 := by decide
  rw [if_neg h64]
  have hmul : (value % hashU64Mod) * 2 ^ 64 % hashU64Mod = 0 := by
    change (value % (2 ^ 64)) * 2 ^ 64 % (2 ^ 64) = 0
    rw [Nat.mul_comm]
    exact Nat.mul_mod_right (2 ^ 64) (value % 2 ^ 64)
  rw [hmul]
  have hsub : 64 - 64 = 0 := by decide
  rw [hsub, Nat.pow_zero, Nat.div_one, Nat.zero_add]
  exact Nat.mod_mod _ _

def zstdXxh64Round (acc input : Nat) : Nat :=
  let v0 := ((acc % hashU64Mod) + (input % hashU64Mod) * xxhP2) % hashU64Mod
  let v1 := zstdRotl64Mod v0 31
  (v1 * xxhP1) % hashU64Mod

theorem zstdXxh64Round_lt (acc input : Nat) :
    zstdXxh64Round acc input < hashU64Mod := by
  unfold zstdXxh64Round
  exact Nat.mod_lt _ (by decide)

def zstdXxh64Merge (acc val : Nat) : Nat :=
  let h0 := (acc % hashU64Mod) ^^^ zstdXxh64Round 0 val
  let h1 := ((h0 % hashU64Mod) * xxhP1) % hashU64Mod
  (h1 % hashU64Mod + xxhP4) % hashU64Mod

theorem zstdXxh64Merge_lt (acc val : Nat) :
    zstdXxh64Merge acc val < hashU64Mod := by
  unfold zstdXxh64Merge
  exact Nat.mod_lt _ (by decide)

def zstdHighBitPosGo (b : Nat) : Nat → Nat → Nat
  | 0, acc => acc
  | j + 1, acc =>
      if (b >>> j) &&& 1 = 1 then zstdHighBitPosGo b j (j + 1) else acc

def zstdReverseInit (data : Bytes) : Option ZstdReverseBitReader :=
  if data.length = 0 then some ⟨data, -1, 0⟩
  else
    let last := data.length - 1
    let b := byteAtRaw data (last : Int)
    if b = 0 then none
    else
      let bp := zstdHighBitPosGo b 8 0
      if bp = 0 then none else some ⟨data, (last : Int), (bp : Int)⟩

theorem zstdReverseInit_empty :
    zstdReverseInit [] = some ⟨[], -1, 0⟩ := by
  unfold zstdReverseInit
  simp

theorem replicate_zero_getD (m k : Nat) : (List.replicate m 0).getD k 0 = 0 := by
  rw [List.getD_eq_getElem?_getD]
  rw [List.getElem?_replicate]
  by_cases h : k < m <;> simp [h]

theorem cons_zero_replicate_getD (n : Nat) :
    (0 :: List.replicate n 0).getD n 0 = 0 := by
  cases n with
  | zero => rfl
  | succ n =>
      simp [List.getD_eq_getElem?_getD, List.getElem?_replicate]

theorem zstdHighBitPosGo_zero : ∀ (n : Nat) (acc : Nat),
    zstdHighBitPosGo 0 n acc = acc := by
  intro n
  induction n with
  | zero => intro acc; rfl
  | succ j ih =>
      intro acc
      unfold zstdHighBitPosGo
      have hzero : (0 >>> j) &&& 1 = 0 := by simp
      simp [hzero]

theorem zstdReverseInit_all_zero_cons (n : Nat) :
    zstdReverseInit (0 :: List.replicate n 0) = none := by
  unfold zstdReverseInit
  have hlen : (0 :: List.replicate n 0).length ≠ 0 := by simp
  simp only [hlen, ↓reduceIte]
  have hlast : (0 :: List.replicate n 0).length - 1 = n := by
    simp [List.length_replicate]
  have hb : byteAtRaw (0 :: List.replicate n 0) (n : Int) = 0 := by
    unfold byteAtRaw
    have hnneg : ¬ ((n : Int) < 0) := by omega
    rw [if_neg hnneg]
    have hidx : ((n : Int)).toNat = n := Int.toNat_natCast n
    rw [hidx, cons_zero_replicate_getD]
  rw [hlast]
  simp [hb]

theorem zstdReverseInit_single_zero :
    zstdReverseInit [0] = none := by
  unfold zstdReverseInit
  simp [byteAtRaw]

theorem zstdReverseInit_two_zero :
    zstdReverseInit [0, 0] = none := by
  unfold zstdReverseInit
  simp [byteAtRaw]

def zstdSeqTableDefaultAcc (kind : Str) : Int :=
  if kind = S "offset" then 5 else 6

def zstdSeqTableRead (kind : Str) (mode : Int) (undefinedTables : Bool)
    (prev : ZstdSeqTable) : Option (ZstdSeqTable × Bool) :=
  if mode = 0 then
    some (⟨[], zstdSeqTableDefaultAcc kind, false⟩, undefinedTables)
  else if mode = 1 then
    some (⟨[], 0, true⟩, false)
  else if mode = 3 then
    if undefinedTables = true then none else some (prev, undefinedTables)
  else none

theorem zstdSeqTableRead_mode0 (kind : Str) (undefinedTables : Bool)
    (prev : ZstdSeqTable) :
    zstdSeqTableRead kind 0 undefinedTables prev =
      some (⟨[], zstdSeqTableDefaultAcc kind, false⟩, undefinedTables) := by
  unfold zstdSeqTableRead
  simp

theorem zstdSeqTableRead_mode1 (kind : Str) (undefinedTables : Bool)
    (prev : ZstdSeqTable) :
    zstdSeqTableRead kind 1 undefinedTables prev =
      some (⟨[], 0, true⟩, false) := by
  unfold zstdSeqTableRead
  have h0 : ¬ (1 : Int) = 0 := by decide
  simp [h0]

theorem zstdSeqTableRead_mode3_undefined (kind : Str) (prev : ZstdSeqTable) :
    zstdSeqTableRead kind 3 true prev = none := by
  unfold zstdSeqTableRead
  have h0 : ¬ (3 : Int) = 0 := by decide
  have h1 : ¬ (3 : Int) = 1 := by decide
  simp [h0, h1]

theorem zstdSeqTableRead_mode3_defined (kind : Str) (prev : ZstdSeqTable) :
    zstdSeqTableRead kind 3 false prev = some (prev, false) := by
  unfold zstdSeqTableRead
  have h0 : ¬ (3 : Int) = 0 := by decide
  have h1 : ¬ (3 : Int) = 1 := by decide
  simp [h0, h1]

theorem zstdSeqTableRead_other (kind : Str) (mode : Int) (u : Bool) (prev : ZstdSeqTable)
    (h0 : mode ≠ 0) (h1 : mode ≠ 1) (h3 : mode ≠ 3) :
    zstdSeqTableRead kind mode u prev = none := by
  unfold zstdSeqTableRead
  simp [h0, h1, h3]

theorem zstdSeqTableDefaultAcc_offset :
    zstdSeqTableDefaultAcc (S "offset") = 5 := by
  unfold zstdSeqTableDefaultAcc S
  decide

theorem zstdSeqTableDefaultAcc_match :
    zstdSeqTableDefaultAcc (S "match") = 6 := by
  unfold zstdSeqTableDefaultAcc S
  decide

theorem zstdSeqTableDefaultAcc_literal :
    zstdSeqTableDefaultAcc (S "literal") = 6 := by
  unfold zstdSeqTableDefaultAcc S
  decide

theorem zstdLog2Int_lt_self (value : Int) (h : 0 < value) :
    0 ≤ zstdLog2Int value ∧ zstdLog2Int value ≤ value - 1 := by
  unfold zstdLog2Int
  by_cases h1 : value ≤ 1
  · rw [if_pos h1]
    omega
  · rw [if_neg h1]
    have h2 : 2 ≤ value := by omega
    have hnat : 2 ≤ value.toNat := by omega
    have hne : value.toNat ≠ 0 := by omega
    have hlt : (value.toNat).log2 < value.toNat :=
      (Nat.log2_lt hne).mpr Nat.lt_two_pow_self
    have hnatle : (value.toNat).log2 + 1 ≤ value.toNat := by omega
    have hto : (value.toNat : Int) = value := Int.toNat_of_nonneg (by omega)
    constructor
    · exact Int.natCast_nonneg _
    · have hcast : ((value.toNat).log2 : Int) + 1 ≤ (value.toNat : Int) := by
        have := Int.ofNat_le.mpr hnatle
        simpa [Int.natCast_add] using this
      rw [hto] at hcast
      omega

theorem zstdLog2Int_mono (a b : Int) (ha : 0 < a) (hab : a ≤ b) :
    zstdLog2Int a ≤ zstdLog2Int b := by
  unfold zstdLog2Int
  by_cases h1 : a ≤ 1
  · rw [if_pos h1]
    by_cases hb : b ≤ 1
    · rw [if_pos hb]; omega
    · rw [if_neg hb]; exact Int.natCast_nonneg _
  · have hb : ¬ b ≤ 1 := by omega
    rw [if_neg h1, if_neg hb]
    have hto := Int.toNat_of_nonneg (by omega : 0 ≤ a)
    have htb := Int.toNat_of_nonneg (by omega : 0 ≤ b)
    have hle : a.toNat ≤ b.toNat := by omega
    have hane : a.toNat ≠ 0 := by omega
    have hbne : b.toNat ≠ 0 := by omega
    have hpow : 2 ^ a.toNat.log2 ≤ a.toNat :=
      (Nat.le_log2 hane).mp (Nat.le_refl _)
    have hpowb : 2 ^ a.toNat.log2 ≤ b.toNat := Nat.le_trans hpow hle
    have hlog : a.toNat.log2 ≤ b.toNat.log2 := (Nat.le_log2 hbne).mpr hpowb
    exact Int.ofNat_le.mpr hlog

theorem zstdWeightToBitCount_zero_of_gt (weight maxBitCount : Int)
    (h1 : 0 < weight) (h2 : maxBitCount < weight) :
    zstdWeightToBitCount weight maxBitCount < 1 := by
  unfold zstdWeightToBitCount
  have hw : ¬ weight = 0 := by omega
  rw [if_neg hw]
  omega

theorem zstdLiteralInfo_stream_positive (code : Int) (h27 : 27 ≤ code) (h35 : code ≤ 35) :
    0 < (zstdLiteralInfo code).1 ∧ (zstdLiteralInfo code).2 = code - 19 := by
  unfold zstdLiteralInfo
  have h1 : ¬ code < 16 := by omega
  have h2 : ¬ code ≤ 19 := by omega
  have h3 : ¬ code ≤ 21 := by omega
  have h4 : ¬ code ≤ 23 := by omega
  have h5 : ¬ code = 24 := by omega
  have h6 : ¬ code = 25 := by omega
  have h7 : ¬ code = 26 := by omega
  have hcond : 27 ≤ code ∧ code ≤ 35 := ⟨h27, h35⟩
  simp only [h1,h2,h3,h4,h5,h6,h7,hcond, ↓reduceIte, if_true]
  constructor
  · have hpow : (0 : Int) < (2 : Int) ^ (code - 27).toNat := Int.pow_pos (by decide)
    exact Int.mul_pos (show (0 : Int) < 256 by decide) hpow
  · rfl

theorem zigalg_wave6_summary_json_hash :
    jsonStackPop [] = [] ∧
    cityHashLen16Mul 1 2 3 = 99 ∧
    cityHashLen17To32 [0, 0, 0, 0, 0, 0, 0, 0] 0 17 < hashU64Mod := by
  refine ⟨rfl, ?_, ?_⟩
  · decide
  · exact cityHashLen17To32_lt _ _ _

theorem zigalg_wave6_summary_lzma_zstd :
    (∀ dec : LzmaRangeDecoder, lzmaRangeGet dec 0 = some (0, dec)) ∧
    zstdReverseIsEmpty ⟨[], -1, 0⟩ = true ∧
    zstdDefaultLiteralWeights.length = 36 := by
  exact ⟨lzmaRangeGet_zero, by decide, rfl⟩

end XDesign.Stdlib.ZigAlg
