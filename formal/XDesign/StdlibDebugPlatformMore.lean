/-
  XDesign.Stdlib.DebugPlatformMore
  --------------------------------
  Complementary pure-slice contract models for extended debug and platform
  modules:

  * `stdlib/ext/debug/rpprof.x`   (label sort/merge/upsert, interning,
                                   protobuf field framing, profile count and
                                   goroutine-label do/restore state)
  * `stdlib/ext/debug/rtrace.x`   (state start/stop, flight-recorder
                                   lifecycle/defaults, push trimming suffix,
                                   trace line layout, guards, task/region
                                   end-once laws, write-to branching)
  * `stdlib/platform/sync/threadx.x`, `sync3x.x`, `sync.x` (runtime status
                                   wrappers, OnceLock get-or-try-init/take,
                                   poison clear, MPSC iterator, boolean
                                   atomics, result wrappers)
  * `stdlib/platform/os/command_line.x`, `flagmore.x`, `logging.x`,
    `winffi.x` (provided-option views, integer fallback, long-option value
                step, flag name/short validation, logger aliases)

  Conventions
  * Text/bytes are `List Nat` of character/byte codes.  `lit` lowers an ASCII
    `String` literal; finite facts/examples use kernel `decide` only.
  * Runtime, OS, FFI, clocks, locks and callbacks are abstract boundaries.
    Only deterministic pure branching, list/record processing and state
    transitions around them are proved.
  * Existing models in `StdlibDebugFormats.lean`, `StdlibExtMop.lean`,
    `StdlibSysDebugMore.lean`, `StdlibPlatformSyncMore.lean`,
    `StdlibPlatformSmallMore.lean`, `StdlibPlatformFS.lean` and
    `StdlibNetPath.lean` are not repeated; see
    `formal/ProofLedgerDebugPlatformMore.md`.
  * Uses only `import Init`; all proofs are complete kernel proofs, with no
    extra assumptions or host-side evaluation.
-/
import Init

namespace XDesign.Stdlib.DebugPlatformMore

abbrev Str := List Nat
abbrev Bytes := List Nat

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

inductive Res (α : Type) where
  | ok (value : α) : Res α
  | err (kind : Nat) (msg : Str) : Res α
deriving DecidableEq, Repr

/-- Mirrors `errors_from_runtime`: status 0 is handled by callers, otherwise
    `errors_kind_from_code (status - 1)`, with out-of-range mapped to other=11. -/
def runtimeErrKind (status : Int) : Nat :=
  if status > 0 then
    if status ≤ 11 then (status - 1).toNat else 11
  else 11

-- ===========================================================================
-- 1. stdlib/ext/debug/rpprof.x
-- ===========================================================================

namespace Rpprof

/-- Keys are abstract ordered identifiers (`Nat`) so the sort/merge/upsert
    laws are independent of the concrete string codec, which is covered by
    `StdlibExtMop.lean`; values stay byte/character list `Str`. -/
abbrev Key := Nat

structure PProfLabel where
  key : Key
  value : Str
deriving DecidableEq, Repr

def SortedKeys : List PProfLabel → Prop
  | [] => True
  | _ :: [] => True
  | a :: b :: rest => a.key ≤ b.key ∧ SortedKeys (b :: rest)

def labelInsert (p : PProfLabel) : List PProfLabel → List PProfLabel
  | [] => [p]
  | q :: qs => if p.key < q.key then p :: q :: qs else q :: labelInsert p qs

def labelSort : List PProfLabel → List PProfLabel
  | [] => []
  | p :: ps => labelInsert p (labelSort ps)

theorem labelSort_laws (l : List PProfLabel) :
    (labelSort l).length = l.length ∧
    SortedKeys (labelSort l) ∧
    (∀ x : PProfLabel, x ∈ labelSort l ↔ x ∈ l) := by
  have hlen : ∀ (p : PProfLabel) (l : List PProfLabel),
      (labelInsert p l).length = l.length + 1 := by
    intro p l
    induction l with
    | nil => rfl
    | cons q qs ih =>
        unfold labelInsert
        by_cases h : p.key < q.key
        · rw [ite_eq_left h]; simp
        · rw [ite_eq_right h]; simp [ih]
  have hmem : ∀ (p : PProfLabel) (l : List PProfLabel) (x : PProfLabel),
      x ∈ labelInsert p l ↔ x = p ∨ x ∈ l := by
    intro p l
    induction l with
    | nil => intro x; simp [labelInsert]
    | cons q qs ih =>
        intro x
        unfold labelInsert
        by_cases h : p.key < q.key
        · rw [ite_eq_left h]
          simp only [List.mem_cons]
        · rw [ite_eq_right h]
          constructor
          · intro hx
            rcases List.mem_cons.mp hx with hxq | hxrest
            · exact Or.inr (List.mem_cons.mpr (Or.inl hxq))
            · rcases (ih x).mp hxrest with hxp | hxqs
              · exact Or.inl hxp
              · exact Or.inr (List.mem_cons.mpr (Or.inr hxqs))
          · intro hx
            rcases hx with hxp | hxmem
            · exact List.mem_cons.mpr (Or.inr ((ih x).mpr (Or.inl hxp)))
            · rcases List.mem_cons.mp hxmem with hxq | hxqs
              · exact List.mem_cons.mpr (Or.inl hxq)
              · exact List.mem_cons.mpr (Or.inr ((ih x).mpr (Or.inr hxqs)))
  have htail : ∀ (a : PProfLabel) (l : List PProfLabel),
      SortedKeys (a :: l) → SortedKeys l := by
    intro a l h
    cases l with
    | nil => trivial
    | cons b bs => exact h.2
  have hheadle : ∀ (a : PProfLabel) (l : List PProfLabel),
      SortedKeys (a :: l) → ∀ x ∈ l, a.key ≤ x.key := by
    intro a l
    induction l generalizing a with
    | nil => intro h x hx; simp at hx
    | cons b bs ih =>
        intro h x hx
        have hab : a.key ≤ b.key := h.1
        rcases List.mem_cons.mp hx with rfl | hxb
        · exact hab
        · have hbx : b.key ≤ x.key := ih b h.2 x hxb
          exact Nat.le_trans hab hbx
  have hall_ge : ∀ (p : PProfLabel) (l : List PProfLabel) (q : PProfLabel),
      q.key ≤ p.key → (∀ x ∈ l, q.key ≤ x.key) →
      ∀ x ∈ labelInsert p l, q.key ≤ x.key := by
    intro p l
    induction l with
    | nil =>
        intro q hq hl x hx
        simp only [labelInsert, List.mem_singleton] at hx
        subst hx
        exact hq
    | cons q0 qs0 ih =>
        intro q hq hl x hx
        unfold labelInsert at hx
        by_cases h : p.key < q0.key
        · rw [ite_eq_left h] at hx
          rcases List.mem_cons.mp hx with hxp | hx'
          · rw [hxp]; exact hq
          · rcases List.mem_cons.mp hx' with hxq | hx''
            · rw [hxq]; exact hl q0 (by simp)
            · exact hl x (by simp [hx''])
        · rw [ite_eq_right h] at hx
          rcases List.mem_cons.mp hx with hxq | hx'
          · rw [hxq]; exact hl q0 (by simp)
          · exact ih q hq (fun y hy => hl y (by simp [hy])) x hx'
  have hsort : ∀ (p : PProfLabel) (l : List PProfLabel),
      SortedKeys l → SortedKeys (labelInsert p l) := by
    intro p l
    induction l with
    | nil => intro hs; trivial
    | cons q qs ih =>
        intro hs
        unfold labelInsert
        by_cases h : p.key < q.key
        · rw [ite_eq_left h]
          change p.key ≤ q.key ∧ SortedKeys (q :: qs)
          exact ⟨Nat.le_of_lt h, hs⟩
        · rw [ite_eq_right h]
          have hqle : q.key ≤ p.key := Nat.le_of_not_lt h
          have ihs : SortedKeys (labelInsert p qs) := ih (htail q qs hs)
          have hhead : ∀ x ∈ qs, q.key ≤ x.key := hheadle q qs hs
          cases hins : labelInsert p qs with
          | nil =>
              have hlen' := hlen p qs
              rw [hins] at hlen'
              simp at hlen'
          | cons r rs =>
              have hmemr : r ∈ labelInsert p qs := by rw [hins]; simp
              have hle : q.key ≤ r.key := hall_ge p qs q hqle hhead r hmemr
              have hrest : SortedKeys (r :: rs) := by rw [← hins]; exact ihs
              change q.key ≤ r.key ∧ SortedKeys (r :: rs)
              exact ⟨hle, hrest⟩
  refine ⟨?_, ?_, ?_⟩
  · induction l with
    | nil => rfl
    | cons p ps ih =>
        unfold labelSort
        rw [hlen p (labelSort ps), ih]
        simp
  · induction l with
    | nil => trivial
    | cons p ps ih =>
        unfold labelSort
        exact hsort p (labelSort ps) ih
  · intro x
    induction l with
    | nil => simp [labelSort]
    | cons p ps ih =>
        unfold labelSort
        rw [hmem p (labelSort ps) x, ih]
        rw [List.mem_cons]

def labelUpsert : List PProfLabel → PProfLabel → List PProfLabel
  | [], p => [p]
  | q :: qs, p => if q.key = p.key then p :: qs else q :: labelUpsert qs p

def keyMem (k : Key) : List PProfLabel → Bool
  | [] => false
  | p :: ps => decide (p.key = k) || keyMem k ps

def labelLookup (k : Key) : List PProfLabel → Option Str
  | [] => none
  | p :: ps => if p.key = k then some p.value else labelLookup k ps

theorem labelUpsert_laws (l : List PProfLabel) (p : PProfLabel) :
    (∀ k : Key, keyMem k (labelUpsert l p) =
      (decide (k = p.key) || keyMem k l)) ∧
    (∀ x : PProfLabel, x ∈ labelUpsert l p → x = p ∨ x ∈ l) ∧
    (labelLookup p.key (labelUpsert l p) = some p.value) ∧
    (∀ k : Key, k ≠ p.key →
      labelLookup k (labelUpsert l p) = labelLookup k l) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro k
    induction l with
    | nil => simp [labelUpsert, keyMem, eq_comm]
    | cons q qs ih =>
        unfold labelUpsert
        by_cases h : q.key = p.key
        · rw [ite_eq_left h]
          simp only [keyMem]
          by_cases hk : k = p.key
          · subst k
            simp [h]
          · have hpk : p.key ≠ k := fun h' => hk h'.symm
            simp [hk, hpk, h]
        · rw [ite_eq_right h]
          simp only [keyMem]
          rw [ih]
          by_cases hk : k = p.key
          · subst k
            simp [h]
          · simp [hk]
  · intro x
    induction l with
    | nil =>
        intro hx
        simp only [labelUpsert, List.mem_singleton] at hx
        exact Or.inl hx
    | cons q qs ih =>
        intro hx
        unfold labelUpsert at hx
        by_cases h : q.key = p.key
        · rw [ite_eq_left h] at hx
          rcases List.mem_cons.mp hx with rfl | hx'
          · exact Or.inl rfl
          · exact Or.inr (List.mem_cons.mpr (Or.inr hx'))
        · rw [ite_eq_right h] at hx
          rcases List.mem_cons.mp hx with rfl | hx'
          · exact Or.inr (List.mem_cons.mpr (Or.inl rfl))
          · rcases ih hx' with hxp | hxq
            · exact Or.inl hxp
            · exact Or.inr (List.mem_cons.mpr (Or.inr hxq))
  · induction l with
    | nil => simp [labelUpsert, labelLookup]
    | cons q qs ih =>
        unfold labelUpsert
        by_cases h : q.key = p.key
        · rw [ite_eq_left h]
          simp [labelLookup]
        · rw [ite_eq_right h]
          simp [labelLookup, h, ih]
  · intro k hk
    have hpk : p.key ≠ k := fun h' => hk h'.symm
    induction l with
    | nil => simp [labelUpsert, labelLookup, hpk]
    | cons q qs ih =>
        unfold labelUpsert
        by_cases h : q.key = p.key
        · rw [ite_eq_left h]
          have hqk : q.key ≠ k := by intro hqk; exact hpk (by rw [← h]; exact hqk)
          simp [labelLookup, hpk, hqk]
        · rw [ite_eq_right h]
          simp only [labelLookup]
          by_cases hqk : q.key = k
          · simp [hqk]
          · simp [hqk, ih]

def upsertPairs (acc : List PProfLabel) : List (Key × Str) → List PProfLabel
  | [] => acc
  | (k, v) :: rest => upsertPairs (labelUpsert acc ⟨k, v⟩) rest

def keysNodup : List PProfLabel → Prop
  | [] => True
  | p :: ps => (∀ q ∈ ps, p.key ≠ q.key) ∧ keysNodup ps

theorem upsertPairs_laws (acc : List PProfLabel) (pairs q : List (Key × Str))
    (k : Key) (v : Str) :
    upsertPairs acc (pairs ++ q) = upsertPairs (upsertPairs acc pairs) q ∧
    labelLookup k (upsertPairs acc (pairs ++ [(k, v)])) = some v ∧
    (keysNodup acc → keysNodup (upsertPairs acc pairs)) := by
  have happend : ∀ (acc : List PProfLabel) (p q : List (Key × Str)),
      upsertPairs acc (p ++ q) = upsertPairs (upsertPairs acc p) q := by
    intro acc p q
    induction p generalizing acc with
    | nil => rfl
    | cons kv p' ih =>
        rcases kv with ⟨kk, vv⟩
        simp [upsertPairs, ih (labelUpsert acc ⟨kk, vv⟩)]
  have hnodup_upsert : ∀ (l : List PProfLabel) (p : PProfLabel),
      keysNodup l → keysNodup (labelUpsert l p) := by
    intro l
    induction l with
    | nil => intro p h; simp [labelUpsert, keysNodup]
    | cons q0 qs ih =>
        intro p h
        have hq : ∀ r ∈ qs, q0.key ≠ r.key := h.1
        have hqs : keysNodup qs := h.2
        unfold labelUpsert
        by_cases heq : q0.key = p.key
        · rw [ite_eq_left heq]
          constructor
          · intro r hr
            have hqr : q0.key ≠ r.key := hq r hr
            intro hpr
            exact hqr (by rw [heq, hpr])
          · exact hqs
        · rw [ite_eq_right heq]
          constructor
          · intro r hr
            rcases (labelUpsert_laws qs p).2.1 r hr with rfl | hreq
            · intro hqr; exact heq hqr
            · exact hq r hreq
          · exact ih p hqs
  have hnodup : keysNodup acc → keysNodup (upsertPairs acc pairs) := by
    intro hacc
    induction pairs generalizing acc with
    | nil => exact hacc
    | cons kv ps ih =>
        rcases kv with ⟨kk, vv⟩
        apply ih
        exact hnodup_upsert acc ⟨kk, vv⟩ hacc
  have hlast : labelLookup k (upsertPairs acc (pairs ++ [(k, v)])) = some v := by
    rw [happend]
    simp [upsertPairs]
    exact (labelUpsert_laws (upsertPairs acc pairs) ⟨k, v⟩).2.2.1
  exact ⟨happend acc pairs q, hlast, hnodup⟩

def dropOverridden (right : List PProfLabel) : List PProfLabel → List PProfLabel
  | [] => []
  | p :: ps =>
      if right.any (fun q => decide (q.key = p.key)) then
        dropOverridden right ps
      else p :: dropOverridden right ps

def labelPreMerge (left right : List PProfLabel) : List PProfLabel :=
  dropOverridden right left ++ right

def labelMerge (left right : List PProfLabel) : List PProfLabel :=
  labelSort (labelPreMerge left right)

theorem labelMerge_laws (left right : List PProfLabel) :
    SortedKeys (labelMerge left right) ∧
    (∀ k : Key, keyMem k (labelMerge left right) =
      (keyMem k left || keyMem k right)) ∧
    (∀ p : PProfLabel, p ∈ right → p ∈ labelMerge left right) := by
  have hkey_true : ∀ (k : Key) (l : List PProfLabel),
      keyMem k l = true ↔ ∃ p ∈ l, p.key = k := by
    intro k l
    induction l with
    | nil => simp [keyMem]
    | cons p ps ih =>
        simp only [keyMem, Bool.or_eq_true, decide_eq_true_eq, List.mem_cons]
        constructor
        · intro h
          rcases h with h | h
          · exact ⟨p, Or.inl rfl, h⟩
          · rcases ih.mp h with ⟨q, hq, hk⟩
            exact ⟨q, Or.inr hq, hk⟩
        · intro h
          rcases h with ⟨q, hq, hk⟩
          rcases hq with rfl | hq
          · exact Or.inl hk
          · exact Or.inr (ih.mpr ⟨q, hq, hk⟩)
  have hkey_append : ∀ (k : Key) (a b : List PProfLabel),
      keyMem k (a ++ b) = (keyMem k a || keyMem k b) := by
    intro k a b
    induction a with
    | nil => simp [keyMem]
    | cons p ps ih =>
        simp only [List.cons_append, keyMem]
        rw [ih]
        simp [Bool.or_assoc]
  have hkey_any : ∀ (k : Key) (l : List PProfLabel),
      keyMem k l = l.any (fun q0 => decide (q0.key = k)) := by
    intro k l
    induction l with
    | nil => simp [keyMem]
    | cons p ps ih =>
        simp [keyMem, ih]
  have hkey_drop : ∀ (right left : List PProfLabel) (k : Key),
      keyMem k (dropOverridden right left) =
        (keyMem k left && !(keyMem k right)) := by
    intro right left k
    induction left with
    | nil => simp [dropOverridden, keyMem]
    | cons p ps ih =>
        unfold dropOverridden
        by_cases hcond : (right.any (fun q0 => decide (q0.key = p.key))) = true
        · rw [ite_eq_left hcond]
          rw [ih]
          simp only [keyMem]
          by_cases hpk : p.key = k
          · have hkright : keyMem k right = true := by
              rw [← hpk, hkey_any p.key right]
              exact hcond
            have hpdec : decide (p.key = k) = true := by simp [hpk]
            rw [hpdec]
            simp [hkright]
          · have hpdec : decide (p.key = k) = false := by simp [hpk]
            rw [hpdec]
            simp
        · rw [ite_eq_right hcond]
          have hcondf : (right.any (fun q0 => decide (q0.key = p.key))) = false := by
            cases hv : (right.any (fun q0 => decide (q0.key = p.key))) <;> simp_all
          simp only [keyMem]
          rw [ih]
          by_cases hpk : p.key = k
          · have hkright : keyMem k right = false := by
              rw [← hpk, hkey_any p.key right]
              exact hcondf
            have hpdec : decide (p.key = k) = true := by simp [hpk]
            rw [hpdec]
            simp [hkright]
          · have hpdec : decide (p.key = k) = false := by simp [hpk]
            rw [hpdec]
            simp
  have hkey_sort : ∀ (l : List PProfLabel) (k : Key),
      keyMem k (labelSort l) = keyMem k l := by
    intro l k
    apply Bool.eq_iff_iff.mpr
    rw [hkey_true k (labelSort l), hkey_true k l]
    constructor
    · intro h
      rcases h with ⟨p, hp, hk⟩
      exact ⟨p, (labelSort_laws l).2.2 p |>.mp hp, hk⟩
    · intro h
      rcases h with ⟨p, hp, hk⟩
      exact ⟨p, (labelSort_laws l).2.2 p |>.mpr hp, hk⟩
  refine ⟨?_, ?_, ?_⟩
  · unfold labelMerge
    exact (labelSort_laws (labelPreMerge left right)).2.1
  · intro k
    unfold labelMerge
    rw [hkey_sort]
    unfold labelPreMerge
    rw [hkey_append, hkey_drop]
    cases keyMem k left <;> cases keyMem k right <;> rfl
  · intro p hp
    unfold labelMerge
    rw [(labelSort_laws (labelPreMerge left right)).2.2 p]
    unfold labelPreMerge
    exact List.mem_append.mpr (Or.inr hp)

-- ---- string-table interning (rpprof_intern) ----

def intern : List Str → Str → Nat × List Str
  | [], text => (0, [text])
  | x :: xs, text =>
      if x = text then (0, x :: xs)
      else
        let r := intern xs text
        (r.1 + 1, x :: r.2)

theorem intern_laws (table : List Str) (text : Str) :
    ((text ∉ table) →
      (intern table text).1 = table.length ∧
      (intern table text).2 = table ++ [text]) ∧
    intern (intern table text).2 text = intern table text ∧
    text ∈ (intern table text).2 ∧
    (intern table text).1 < (intern table text).2.length := by
  have hmissing : (text ∉ table) →
      (intern table text).1 = table.length ∧
      (intern table text).2 = table ++ [text] := by
    intro h
    induction table with
    | nil => simp [intern]
    | cons x xs ih =>
        have hx : x ≠ text := fun hx => h (by simp [hx])
        have hxs : text ∉ xs := fun hxs => h (by simp [hxs])
        have hrec := ih hxs
        simp [intern, hx, hrec]
  have hidem : intern (intern table text).2 text = intern table text := by
    clear hmissing
    induction table with
    | nil => simp [intern]
    | cons x xs ih =>
        unfold intern
        by_cases hx : x = text
        · rw [ite_eq_left hx]
          simp [intern, hx]
        · rw [ite_eq_right hx]
          simp [intern, hx, ih]
  have hmem : text ∈ (intern table text).2 := by
    clear hmissing hidem
    induction table with
    | nil => simp [intern]
    | cons x xs ih =>
        unfold intern
        by_cases hx : x = text
        · rw [ite_eq_left hx]
          simp [hx]
        · rw [ite_eq_right hx]
          have hx' : text ≠ x := fun h' => hx h'.symm
          simp [hx', ih]
  have hlt : (intern table text).1 < (intern table text).2.length := by
    clear hmissing hidem hmem
    induction table with
    | nil => simp [intern]
    | cons x xs ih =>
        unfold intern
        by_cases hx : x = text
        · rw [ite_eq_left hx]
          simp
        · rw [ite_eq_right hx]
          simp only [List.length_cons]
          exact Nat.succ_lt_succ ih
  exact ⟨hmissing, hidem, hmem, hlt⟩

-- ---- protobuf wire framing (rpprof_pb_*) ----

def pbVarintAux : Nat → Nat → Bytes
  | 0, v => [v % 128]
  | fuel + 1, v =>
      if v < 128 then [v]
      else (v % 128 + 128) :: pbVarintAux fuel (v / 128)

def pbVarint (v : Nat) : Bytes := pbVarintAux (Nat.succ v) v

theorem pbVarint_small (v : Nat) (h : v < 128) : pbVarint v = [v] := by
  unfold pbVarint pbVarintAux
  simp [h]

def pbUint (out : Bytes) (field value : Nat) : Bytes :=
  out ++ pbVarint (field * 8) ++ pbVarint value

theorem pb_uint_small (out : Bytes) (field value : Nat)
    (hf : field * 8 < 128) (hv : value < 128) :
    pbUint out field value = out ++ [field * 8, value] := by
  unfold pbUint
  rw [pbVarint_small (field * 8) hf, pbVarint_small value hv]
  rw [List.append_assoc]
  rfl

def pbBytes (out : Bytes) (field : Nat) (data : Bytes) : Bytes :=
  out ++ pbVarint (field * 8 + 2) ++ pbVarint data.length ++ data

theorem pb_bytes_small (out : Bytes) (field : Nat) (data : Bytes)
    (hf : field * 8 + 2 < 128) (hl : data.length < 128) :
    pbBytes out field data = out ++ [field * 8 + 2, data.length] ++ data ∧
      (pbBytes out field data).length = out.length + 2 + data.length := by
  unfold pbBytes
  rw [pbVarint_small (field * 8 + 2) hf, pbVarint_small data.length hl]
  have hEq : out ++ [field * 8 + 2] ++ [data.length] ++ data =
      out ++ [field * 8 + 2, data.length] ++ data := by
    simp [List.append_assoc]
  constructor
  · exact hEq
  · rw [hEq]
    simp
    omega

def pbPackedPayload : List Nat → Bytes
  | [] => []
  | v :: vs => pbVarint v ++ pbPackedPayload vs

def pbPacked (out : Bytes) (field : Nat) (values : List Nat) : Bytes :=
  out ++ pbVarint (field * 8 + 2) ++
    pbVarint (pbPackedPayload values).length ++ pbPackedPayload values

theorem pb_packed_laws (values : List Nat) (out : Bytes) (field : Nat)
    (hf : field * 8 + 2 < 128)
    (hp : (pbPackedPayload values).length < 128) :
    (pbPackedPayload values).length =
        (values.map (fun v => (pbVarint v).length)).sum ∧
      (pbPacked out field values).length =
        out.length + 2 + (pbPackedPayload values).length := by
  have hpayload : ∀ (vs : List Nat), (pbPackedPayload vs).length =
      (vs.map (fun v => (pbVarint v).length)).sum := by
    intro vs
    induction vs with
    | nil => rfl
    | cons v vs ih =>
        simp [pbPackedPayload, ih]
  refine ⟨hpayload values, ?_⟩
  unfold pbPacked
  rw [pbVarint_small (field * 8 + 2) hf,
    pbVarint_small (pbPackedPayload values).length hp]
  simp [List.append_assoc]
  omega

def pbValueType (typeIndex unitIndex : Nat) : Bytes :=
  let out0 := if typeIndex = 0 then [] else pbUint [] 1 typeIndex
  if unitIndex = 0 then out0 else pbUint out0 2 unitIndex

theorem pb_value_type_laws :
    (pbValueType 0 0 = []) ∧
    (∀ typeIndex : Nat, pbValueType typeIndex 0 =
      if typeIndex = 0 then [] else pbUint [] 1 typeIndex) ∧
    (∀ unitIndex : Nat, pbValueType 0 unitIndex =
      if unitIndex = 0 then [] else pbUint [] 2 unitIndex) ∧
    (pbValueType 2 3 = [8, 2, 16, 3]) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [pbValueType]
  · intro ti; simp [pbValueType]
  · intro ui; simp [pbValueType]
  · decide

def pbSample (values : List Nat) : Bytes :=
  pbPacked (pbPacked [] 1 [1]) 2 values

theorem pb_sample_prefix (values : List Nat) :
    pbSample values = [10, 1, 1] ++ pbPacked [] 2 values := by
  unfold pbSample
  have hfirst : pbPacked [] 1 [1] = [10, 1, 1] := by decide
  rw [hfirst]
  unfold pbPacked
  simp [List.append_assoc]

-- ---- profile count / label lookup / goroutine label restore ----

def sProfsAllocs : Str := lit "allocs"
def sProfsBlock : Str := lit "block"
def sProfsGoroutine : Str := lit "goroutine"
def sProfsHeap : Str := lit "heap"
def sProfsMutex : Str := lit "mutex"
def sProfsThreadcreate : Str := lit "threadcreate"

def profileCount (snap : Nat → Nat) (entriesLen : Nat) (builtin : Str) : Nat :=
  if builtin = sProfsHeap ∨ builtin = sProfsAllocs then snap 6
  else if builtin = sProfsGoroutine ∨ builtin = sProfsThreadcreate then snap 9
  else if builtin = sProfsBlock ∨ builtin = sProfsMutex then 0
  else entriesLen

theorem profile_count_branches (snap : Nat → Nat) (entriesLen : Nat)
    (custom : Str)
    (hcustom : custom ≠ sProfsHeap ∧ custom ≠ sProfsAllocs ∧
      custom ≠ sProfsGoroutine ∧ custom ≠ sProfsThreadcreate ∧
      custom ≠ sProfsBlock ∧ custom ≠ sProfsMutex) :
    profileCount snap entriesLen sProfsHeap = snap 6 ∧
    profileCount snap entriesLen sProfsAllocs = snap 6 ∧
    profileCount snap entriesLen sProfsGoroutine = snap 9 ∧
    profileCount snap entriesLen sProfsThreadcreate = snap 9 ∧
    profileCount snap entriesLen sProfsBlock = 0 ∧
    profileCount snap entriesLen sProfsMutex = 0 ∧
    profileCount snap entriesLen custom = entriesLen := by
  have hHA : sProfsHeap ≠ sProfsAllocs := by decide
  have hAH : sProfsAllocs ≠ sProfsHeap := fun h => hHA h.symm
  have hGH : sProfsGoroutine ≠ sProfsHeap := by decide
  have hGA : sProfsGoroutine ≠ sProfsAllocs := by decide
  have hTH : sProfsThreadcreate ≠ sProfsHeap := by decide
  have hTA : sProfsThreadcreate ≠ sProfsAllocs := by decide
  have hBH : sProfsBlock ≠ sProfsHeap := by decide
  have hBA : sProfsBlock ≠ sProfsAllocs := by decide
  have hBG : sProfsBlock ≠ sProfsGoroutine := by decide
  have hBT : sProfsBlock ≠ sProfsThreadcreate := by decide
  have hMH : sProfsMutex ≠ sProfsHeap := by decide
  have hMA : sProfsMutex ≠ sProfsAllocs := by decide
  have hMG : sProfsMutex ≠ sProfsGoroutine := by decide
  have hMT : sProfsMutex ≠ sProfsThreadcreate := by decide
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [profileCount]
  · simp [profileCount, hAH]
  · simp [profileCount, hGH, hGA]
  · simp [profileCount, hTH, hTA]
  · simp [profileCount, hBH, hBA, hBG, hBT]
  · simp [profileCount, hMH, hMA, hMG, hMT]
  · have hc1 : custom ≠ sProfsHeap := hcustom.1
    have hc2 : custom ≠ sProfsAllocs := hcustom.2.1
    have hc3 : custom ≠ sProfsGoroutine := hcustom.2.2.1
    have hc4 : custom ≠ sProfsThreadcreate := hcustom.2.2.2.1
    have hc5 : custom ≠ sProfsBlock := hcustom.2.2.2.2.1
    have hc6 : custom ≠ sProfsMutex := hcustom.2.2.2.2.2
    simp [profileCount, hc1, hc2, hc3, hc4, hc5, hc6]

def labelSearch (k : Key) : List PProfLabel → Option Str
  | [] => none
  | p :: ps => if p.key = k then some p.value else labelSearch k ps

theorem labelSearch_laws (k : Key) (l : List PProfLabel) :
    (labelSearch k l = none ↔ ∀ p ∈ l, p.key ≠ k) ∧
    (∀ v : Str, labelSearch k l = some v →
      ∃ p ∈ l, p.key = k ∧ p.value = v) := by
  have hnone_all : ∀ (l : List PProfLabel),
      labelSearch k l = none ↔ ∀ p ∈ l, p.key ≠ k := by
    intro l
    induction l with
    | nil => simp [labelSearch]
    | cons q qs ih =>
        unfold labelSearch
        by_cases hq : q.key = k
        · rw [ite_eq_left hq]
          constructor
          · intro h; cases h
          · intro h; exact absurd hq (h q (by simp))
        · rw [ite_eq_right hq]
          constructor
          · intro h p hp
            rcases List.mem_cons.mp hp with rfl | hpq
            · exact hq
            · exact ih.mp h p hpq
          · intro h
            apply ih.mpr
            intro p hp
            exact h p (by simp [hp])
  have hsome_all : ∀ (v : Str) (l : List PProfLabel),
      labelSearch k l = some v →
        ∃ p ∈ l, p.key = k ∧ p.value = v := by
    intro v l
    induction l with
    | nil => intro h; simp [labelSearch] at h
    | cons q qs ih =>
        intro h
        unfold labelSearch at h
        by_cases hq : q.key = k
        · rw [ite_eq_left hq] at h
          simp only [Option.some.injEq] at h
          exact ⟨q, by simp, hq, h⟩
        · rw [ite_eq_right hq] at h
          rcases ih h with ⟨p, hp, hpk, hpv⟩
          exact ⟨p, by simp [hp], hpk, hpv⟩
  exact ⟨hnone_all l, fun v => hsome_all v l⟩

def rpprofLabel (labels : List PProfLabel) (key : Key) : Str × Bool :=
  match labelSearch key labels with
  | some v => (v, true)
  | none => ([], false)

theorem rpprof_label_contract (labels : List PProfLabel) (key : Key) :
    (rpprofLabel labels key).2 = true ↔
      ∃ p ∈ labels, p.key = key ∧ p.value = (rpprofLabel labels key).1 := by
  unfold rpprofLabel
  cases hs : labelSearch key labels with
  | none =>
      have hnone : ∀ p ∈ labels, p.key ≠ key :=
        (labelSearch_laws key labels).1.mp hs
      simp only [Bool.false_eq_true, false_iff]
      intro h
      rcases h with ⟨p, hp, hpk, _⟩
      exact hnone p hp hpk
  | some v =>
      have hsome := (labelSearch_laws key labels).2 v hs
      simp [hsome]

def labelForEach (f : Key → Str → Bool) : List PProfLabel → List PProfLabel
  | [] => []
  | p :: ps => if f p.key p.value then p :: labelForEach f ps else [p]

theorem rpprof_for_labels_laws (f : Key → Str → Bool)
    (labels : List PProfLabel) :
    (∃ rest, labels = labelForEach f labels ++ rest) ∧
    ((∀ p ∈ labels, f p.key p.value = true) → labelForEach f labels = labels) := by
  have hprefix : ∀ (l : List PProfLabel),
      ∃ rest, l = labelForEach f l ++ rest := by
    intro l
    induction l with
    | nil => exact ⟨[], rfl⟩
    | cons p ps ih =>
        unfold labelForEach
        by_cases h : f p.key p.value = true
        · rw [ite_eq_left h]
          rcases ih with ⟨rest, hrest⟩
          exact ⟨rest, congrArg (List.cons p) hrest⟩
        · rw [ite_eq_right h]
          exact ⟨ps, rfl⟩
  have hall : ∀ (l : List PProfLabel),
      (∀ p ∈ l, f p.key p.value = true) → labelForEach f l = l := by
    intro l
    induction l with
    | nil => intro h; rfl
    | cons p ps ih =>
        intro h
        have hp : f p.key p.value = true := h p (by simp)
        have hps : ∀ q ∈ ps, f q.key q.value = true :=
          fun q hq => h q (by simp [hq])
        unfold labelForEach
        rw [ite_eq_left hp]
        rw [ih hps]
  exact ⟨hprefix labels, hall labels⟩

def goroutineSet (g : Nat → Option Str) (tid : Nat) (v : Option Str) :
    Nat → Option Str :=
  fun t => if t = tid then v else g t

def rpprofDoWith (α : Type) (g : Nat → Option Str) (tid : Nat)
    (newEncoded : Str) (outcome : α) : (Nat → Option Str) × α :=
  let during := goroutineSet g tid (some newEncoded)
  let restored :=
    match g tid with
    | some old => goroutineSet during tid (some old)
    | none => goroutineSet during tid none
  (restored, outcome)

theorem rpprof_do_laws (α : Type) (g : Nat → Option Str) (tid : Nat)
    (newEncoded : Str) (outcome : α) :
    goroutineSet g tid (some newEncoded) tid = some newEncoded ∧
    (∀ t, (rpprofDoWith α g tid newEncoded outcome).1 t = g t) ∧
    (rpprofDoWith α g tid newEncoded outcome).2 = outcome := by
  refine ⟨?_, ?_, ?_⟩
  · simp [goroutineSet]
  · intro t
    unfold rpprofDoWith
    cases hg : g tid with
    | some old =>
        unfold goroutineSet
        by_cases ht : t = tid <;> simp [ht, hg]
    | none =>
        unfold goroutineSet
        by_cases ht : t = tid <;> simp [ht, hg]
  · rfl

end Rpprof


-- ===========================================================================
-- 2. stdlib/ext/debug/rtrace.x
-- ===========================================================================

namespace Rtrace

structure RTraceEvent where
  offsetNs : Int
  kind : Str
  category : Str
  message : Str
  taskId : Nat
deriving DecidableEq, Repr

structure RTraceRecorder where
  id : Nat
  maxBytes : Int
  minAgeNs : Int
  enabled : Bool
  startNs : Int
  startWallNs : Int
  events : List RTraceEvent
deriving DecidableEq, Repr

structure RTraceState where
  enabled : Bool
  handle : Int
  startNs : Int
  startWallNs : Int
  events : List RTraceEvent
  nextId : Nat
  recorders : List RTraceRecorder
deriving DecidableEq, Repr

def stateStart (s : RTraceState) (handle start wall : Int) : RTraceState :=
  { s with enabled := true, handle := handle, startNs := start,
           startWallNs := wall, events := [] }

def stateStop (s : RTraceState) : RTraceState :=
  { s with enabled := false, handle := 0, startNs := 0,
           startWallNs := 0, events := [] }

theorem rtrace_state_lifecycle (s : RTraceState) (handle start wall : Int) :
    (stateStart s handle start wall).enabled = true ∧
    (stateStart s handle start wall).handle = handle ∧
    (stateStart s handle start wall).startNs = start ∧
    (stateStart s handle start wall).startWallNs = wall ∧
    (stateStart s handle start wall).events = [] ∧
    (stateStop s).enabled = false ∧
    (stateStop s).handle = 0 ∧
    (stateStop s).startNs = 0 ∧
    (stateStop s).startWallNs = 0 ∧
    (stateStop s).events = [] := by
  simp [stateStart, stateStop]

def isEnabled (s : RTraceState) : Bool :=
  s.enabled || decide (0 < s.recorders.length)

theorem rtrace_is_enabled_iff (s : RTraceState) :
    isEnabled s = true ↔ s.enabled = true ∨ 0 < s.recorders.length := by
  simp [isEnabled]

def defaultMaxBytes (v : Int) : Int :=
  if v ≤ 0 then 10485760 else v

def defaultMinAgeNs (v : Int) : Int :=
  if v ≤ 0 then 10000000000 else v

def newRecorder (id : Nat) (maxB minAge : Int) : RTraceRecorder :=
  { id := id, maxBytes := defaultMaxBytes maxB, minAgeNs := defaultMinAgeNs minAge,
    enabled := false, startNs := 0, startWallNs := 0, events := [] }

theorem rtrace_new_recorder_defaults (id : Nat) (maxB minAge : Int) :
    (maxB ≤ 0 → (newRecorder id maxB minAge).maxBytes = 10485760) ∧
    (maxB > 0 → (newRecorder id maxB minAge).maxBytes = maxB) ∧
    (minAge ≤ 0 → (newRecorder id maxB minAge).minAgeNs = 10000000000) ∧
    (minAge > 0 → (newRecorder id maxB minAge).minAgeNs = minAge) ∧
    (newRecorder id maxB minAge).id = id ∧
    (newRecorder id maxB minAge).enabled = false ∧
    (newRecorder id maxB minAge).startNs = 0 ∧
    (newRecorder id maxB minAge).startWallNs = 0 ∧
    (newRecorder id maxB minAge).events = [] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h; simp [newRecorder, defaultMaxBytes, h]
  · intro h; have hnle : ¬ maxB ≤ 0 := by omega
    simp [newRecorder, defaultMaxBytes, hnle]
  · intro h; simp [newRecorder, defaultMinAgeNs, h]
  · intro h; have hnle : ¬ minAge ≤ 0 := by omega
    simp [newRecorder, defaultMinAgeNs, hnle]
  · rfl
  · rfl
  · rfl
  · rfl
  · rfl

def startedRecorder (r : RTraceRecorder) (start wall : Int) : RTraceRecorder :=
  { r with enabled := true, startNs := start, startWallNs := wall, events := [] }

def addRecorder (s : RTraceState) (r : RTraceRecorder) : RTraceState :=
  { s with recorders := s.recorders ++ [r] }

def recorderStart (s : RTraceState) (r : RTraceRecorder) (start wall : Int) :
    Res (RTraceState × RTraceRecorder) :=
  if r.enabled then
    Res.err 2 (lit "cannot enable a enabled flight recorder")
  else
    let r' := startedRecorder r start wall
    Res.ok (addRecorder s r', r')

theorem rtrace_recorder_start_laws (s : RTraceState) (r : RTraceRecorder)
    (start wall : Int) :
    (r.enabled = true →
      recorderStart s r start wall =
        Res.err 2 (lit "cannot enable a enabled flight recorder")) ∧
    (r.enabled = false →
      recorderStart s r start wall =
        Res.ok (addRecorder s (startedRecorder r start wall),
          startedRecorder r start wall)) ∧
    (startedRecorder r start wall).enabled = true ∧
    (startedRecorder r start wall).startNs = start ∧
    (startedRecorder r start wall).startWallNs = wall ∧
    (startedRecorder r start wall).events = [] ∧
    (addRecorder s (startedRecorder r start wall)).recorders =
      s.recorders ++ [startedRecorder r start wall] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h; simp [recorderStart, h]
  · intro h; simp [recorderStart, h]
  · rfl
  · rfl
  · rfl
  · rfl
  · rfl

def removeRecorderById (id : Nat) : List RTraceRecorder → List RTraceRecorder
  | [] => []
  | r :: rs => if r.id = id then rs else r :: removeRecorderById id rs

def stopRecorder (s : RTraceState) (r : RTraceRecorder) :
    RTraceState × RTraceRecorder :=
  if r.enabled then
    ({ s with recorders := removeRecorderById r.id s.recorders },
     { r with enabled := false, events := [] })
  else (s, r)

theorem rtrace_recorder_stop_laws (s : RTraceState) (r : RTraceRecorder) :
    (r.enabled = true →
      (stopRecorder s r).1.recorders = removeRecorderById r.id s.recorders ∧
      (stopRecorder s r).2.enabled = false ∧
      (stopRecorder s r).2.events = [] ∧
      (stopRecorder s r).2.id = r.id ∧
      (stopRecorder s r).1.enabled = s.enabled) ∧
    (r.enabled = false → stopRecorder s r = (s, r)) ∧
    (∀ (id : Nat) (l : List RTraceRecorder),
      (removeRecorderById id l).length ≤ l.length) := by
  have hrem : ∀ (id : Nat) (l : List RTraceRecorder),
      (removeRecorderById id l).length ≤ l.length := by
    intro id l
    induction l with
    | nil => simp [removeRecorderById]
    | cons r0 rs ih =>
        unfold removeRecorderById
        by_cases h : r0.id = id
        · rw [ite_eq_left h]; simp
        · rw [ite_eq_right h]
          simp only [List.length_cons]
          exact Nat.succ_le_succ ih
  refine ⟨?_, ?_, hrem⟩
  · intro h
    simp [stopRecorder, h]
  · intro h
    simp [stopRecorder, h]

def eventBytes (e : RTraceEvent) : Nat :=
  64 + e.kind.length + e.category.length + e.message.length

def totalBytes (l : List RTraceEvent) : Nat :=
  (l.map eventBytes).sum

def dropAge (newest minAge : Int) : List RTraceEvent → List RTraceEvent
  | [] => []
  | e :: es =>
      if e.offsetNs < newest - minAge then dropAge newest minAge es
      else e :: es

def trimBytes (maxBytes : Int) : List RTraceEvent → List RTraceEvent
  | [] => []
  | e :: es =>
      if (totalBytes (e :: es) : Int) > maxBytes then trimBytes maxBytes es
      else e :: es

def recorderPush (r : RTraceRecorder) (e : RTraceEvent) : RTraceRecorder :=
  let aged := dropAge e.offsetNs r.minAgeNs (r.events ++ [e])
  { r with events := trimBytes r.maxBytes aged }

theorem rtrace_recorder_push_laws (r : RTraceRecorder) (e : RTraceEvent) :
    (∃ k : Nat, (recorderPush r e).events = (r.events ++ [e]).drop k) ∧
    (recorderPush r e).events.length ≤ r.events.length + 1 ∧
    ((recorderPush r e).events = [] ∨
      (totalBytes (recorderPush r e).events : Int) ≤ r.maxBytes) ∧
    (recorderPush r e).id = r.id ∧
    (recorderPush r e).minAgeNs = r.minAgeNs ∧
    (recorderPush r e).maxBytes = r.maxBytes := by
  have hdrop : ∀ (newest minAge : Int) (l : List RTraceEvent),
      ∃ k : Nat, dropAge newest minAge l = l.drop k := by
    intro newest minAge l
    induction l with
    | nil => exact ⟨0, rfl⟩
    | cons e0 es ih =>
        unfold dropAge
        by_cases h : e0.offsetNs < newest - minAge
        · rw [ite_eq_left h]
          rcases ih with ⟨k, hk⟩
          refine ⟨k + 1, ?_⟩
          rw [hk]
          simp
        · rw [ite_eq_right h]
          exact ⟨0, rfl⟩
  have htrim : ∀ (maxBytes : Int) (l : List RTraceEvent),
      ∃ k : Nat, trimBytes maxBytes l = l.drop k := by
    intro maxBytes l
    induction l with
    | nil => exact ⟨0, rfl⟩
    | cons e0 es ih =>
        unfold trimBytes
        by_cases h : (totalBytes (e0 :: es) : Int) > maxBytes
        · rw [ite_eq_left h]
          rcases ih with ⟨k, hk⟩
          refine ⟨k + 1, ?_⟩
          rw [hk]
          simp
        · rw [ite_eq_right h]
          exact ⟨0, rfl⟩
  have hbound : ∀ (maxBytes : Int) (l : List RTraceEvent),
      trimBytes maxBytes l = [] ∨
        (totalBytes (trimBytes maxBytes l) : Int) ≤ maxBytes := by
    intro maxBytes l
    induction l with
    | nil => left; rfl
    | cons e0 es ih =>
        unfold trimBytes
        by_cases h : (totalBytes (e0 :: es) : Int) > maxBytes
        · rw [ite_eq_left h]
          exact ih
        · rw [ite_eq_right h]
          right
          omega
  have hsuffix : ∃ k : Nat,
      (recorderPush r e).events = (r.events ++ [e]).drop k := by
    rcases hdrop e.offsetNs r.minAgeNs (r.events ++ [e]) with ⟨k1, hk1⟩
    rcases htrim r.maxBytes (dropAge e.offsetNs r.minAgeNs (r.events ++ [e])) with ⟨k2, hk2⟩
    refine ⟨k1 + k2, ?_⟩
    unfold recorderPush
    simp only []
    rw [hk2, hk1]
    rw [List.drop_drop]
  refine ⟨hsuffix, ?_, ?_, rfl, rfl, rfl⟩
  · rcases hsuffix with ⟨k, hk⟩
    rw [hk]
    simp only [List.length_drop, List.length_append, List.length_singleton]
    omega
  · unfold recorderPush
    simp only []
    exact hbound r.maxBytes (dropAge e.offsetNs r.minAgeNs (r.events ++ [e]))

def emitState (s : RTraceState) (now : Int) (kind category message : Str)
    (taskId : Nat) : RTraceState :=
  let main :=
    if s.enabled then
      { s with events := s.events ++
          [{ offsetNs := now - s.startNs, kind := kind, category := category,
             message := message, taskId := taskId }] }
    else s
  let recs := main.recorders.map (fun r =>
    if r.enabled then
      recorderPush r { offsetNs := now - r.startNs, kind := kind,
                       category := category, message := message, taskId := taskId }
    else r)
  { main with recorders := recs }

theorem rtrace_emit_laws (s : RTraceState) (now : Int) (kind category message : Str)
    (taskId : Nat) :
    (isEnabled s = false → emitState s now kind category message taskId = s) ∧
    (s.enabled = true →
      (emitState s now kind category message taskId).events =
        s.events ++
          [{ offsetNs := now - s.startNs, kind := kind, category := category,
             message := message, taskId := taskId }]) := by
  refine ⟨?_, ?_⟩
  · intro h
    cases s with
    | mk enabled handle startNs startWallNs events nextId recorders =>
        simp only [isEnabled, Bool.or_eq_false_iff, decide_eq_false_iff_not] at h
        have hen : enabled = false := by
          cases enabled <;> simp_all
        have hnot : ¬ 0 < recorders.length := h.2
        have hnil : recorders = [] := by
          cases recorders with
          | nil => rfl
          | cons r rs => simp at hnot
        simp [emitState, hen, hnil]
  · intro hen
    unfold emitState
    simp [hen]

def natToStrAux : Nat → Nat → Str
  | 0, n => [48 + (n % 10)]
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else natToStrAux fuel (n / 10) ++ [48 + (n % 10)]

def natToStr (n : Nat) : Str := natToStrAux (n + 1) n

def intToStr (n : Int) : Str :=
  if n < 0 then 45 :: natToStr (-n).toNat else natToStr n.toNat

def durMsg (now startNs : Int) : Str :=
  lit "duration_ns=" ++ natToStr (max 0 (now - startNs)).toNat

structure RTraceTask where
  id : Nat
  taskType : Str
  startNs : Int
  ended : Bool
deriving DecidableEq, Repr

def taskEnd (stateStart : Int) (task : RTraceTask) (now : Int) :
    RTraceTask × Option RTraceEvent :=
  if task.ended then (task, none)
  else
    ({ task with ended := true },
     some { offsetNs := now - stateStart, kind := lit "task_end",
            category := task.taskType, message := durMsg now task.startNs,
            taskId := task.id })

theorem rtrace_task_end_laws (stateStart : Int) (task : RTraceTask) (now : Int) :
    (task.ended = true → taskEnd stateStart task now = (task, none)) ∧
    (task.ended = false →
      (taskEnd stateStart task now).1 = { task with ended := true } ∧
      (taskEnd stateStart task now).2 =
        some { offsetNs := now - stateStart, kind := lit "task_end",
               category := task.taskType, message := durMsg now task.startNs,
               taskId := task.id } ∧
      taskEnd stateStart (taskEnd stateStart task now).1 now =
        ((taskEnd stateStart task now).1, none)) := by
  refine ⟨?_, ?_⟩
  · intro h; simp [taskEnd, h]
  · intro h
    simp [taskEnd, h]

structure RTraceRegion where
  id : Nat
  regionType : Str
  startNs : Int
  ended : Bool
  taskId : Nat
deriving DecidableEq, Repr

def regionStart (enabled : Bool) (taskId nextId : Nat) (regionType : Str)
    (start : Int) : RTraceRegion × Nat :=
  if enabled then
    ({ id := nextId, regionType := regionType, startNs := start,
       ended := false, taskId := taskId }, nextId + 1)
  else
    ({ id := 0, regionType := regionType, startNs := 0,
       ended := true, taskId := taskId }, nextId)

theorem rtrace_region_start_laws (enabled : Bool) (taskId nextId : Nat)
    (regionType : Str) (start : Int) :
    (enabled = false →
      regionStart enabled taskId nextId regionType start =
        ({ id := 0, regionType := regionType, startNs := 0,
           ended := true, taskId := taskId }, nextId)) ∧
    (enabled = true →
      regionStart enabled taskId nextId regionType start =
        ({ id := nextId, regionType := regionType, startNs := start,
           ended := false, taskId := taskId }, nextId + 1)) := by
  constructor
  · intro h; simp [regionStart, h]
  · intro h; simp [regionStart, h]

def regionEnd (stateStart : Int) (region : RTraceRegion) (now : Int) :
    RTraceRegion × Option RTraceEvent :=
  if region.ended || decide (region.id = 0) then (region, none)
  else
    ({ region with ended := true },
     some { offsetNs := now - stateStart, kind := lit "region_end",
            category := region.regionType, message := durMsg now region.startNs,
            taskId := region.taskId })

theorem rtrace_region_end_laws (stateStart : Int) (region : RTraceRegion) (now : Int) :
    (region.ended = true → regionEnd stateStart region now = (region, none)) ∧
    (region.id = 0 → regionEnd stateStart region now = (region, none)) ∧
    (region.ended = false → region.id ≠ 0 →
      (regionEnd stateStart region now).1 = { region with ended := true } ∧
      (regionEnd stateStart region now).2 =
        some { offsetNs := now - stateStart, kind := lit "region_end",
               category := region.regionType, message := durMsg now region.startNs,
               taskId := region.taskId } ∧
      regionEnd stateStart (regionEnd stateStart region now).1 now =
        ((regionEnd stateStart region now).1, none)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; simp [regionEnd, h]
  · intro h; simp [regionEnd, h]
  · intro he h0
    have hdec : decide (region.id = 0) = false := by simp [h0]
    simp [regionEnd, he, hdec]

def withRegionModel (enabled : Bool) (taskId nextId : Nat) (regionType : Str)
    (start now stateStart : Int) (body : Res Unit) :
    RTraceRegion × Nat × Res Unit × Nat :=
  let rg := regionStart enabled taskId nextId regionType start
  let ended := regionEnd stateStart rg.1 now
  (ended.1, rg.2, body, if ended.2 = none then 0 else 1)

theorem rtrace_with_region_laws (enabled : Bool) (taskId nextId : Nat)
    (regionType : Str) (start now stateStart : Int)
    (hnext : nextId ≠ 0) (body : Res Unit) :
    (withRegionModel enabled taskId nextId regionType start now stateStart body).1.ended = true ∧
    (withRegionModel enabled taskId nextId regionType start now stateStart body).2.2.1 = body ∧
    (withRegionModel enabled taskId nextId regionType start now stateStart body).2.2.2 =
      (if enabled then 1 else 0) := by
  cases enabled with
  | false =>
      simp [withRegionModel, regionStart, regionEnd]
  | true =>
      have hdec : decide (nextId = 0) = false := by simp [hnext]
      simp [withRegionModel, regionStart, regionEnd, hdec]

def escapeMessage : Str → Str
  | [] => []
  | c :: cs =>
      if c = 10 then 92 :: 110 :: escapeMessage cs
      else if c = 13 then 92 :: 114 :: escapeMessage cs
      else if c = 9 then 92 :: 116 :: escapeMessage cs
      else if c = 92 then 92 :: 92 :: escapeMessage cs
      else c :: escapeMessage cs

def traceEventLine (e : RTraceEvent) : Str :=
  intToStr e.offsetNs ++ [9] ++ e.kind ++ [9] ++ e.category ++ [9] ++
    natToStr e.taskId ++ [9] ++ escapeMessage e.message

def traceLines (startWall duration : Int) (events : List RTraceEvent) : List Str :=
  [lit "x-trace v1",
   lit "start_wall_ns: " ++ intToStr startWall,
   lit "duration_ns: " ++ intToStr duration,
   lit "events: " ++ natToStr events.length] ++
    events.map traceEventLine

theorem rtrace_trace_lines_laws (startWall duration : Int)
    (events : List RTraceEvent) :
    (traceLines startWall duration events).take 4 =
        [lit "x-trace v1",
         lit "start_wall_ns: " ++ intToStr startWall,
         lit "duration_ns: " ++ intToStr duration,
         lit "events: " ++ natToStr events.length] ∧
    (traceLines startWall duration events).length = 4 + events.length ∧
    traceLines startWall duration events =
        [lit "x-trace v1",
         lit "start_wall_ns: " ++ intToStr startWall,
         lit "duration_ns: " ++ intToStr duration,
         lit "events: " ++ natToStr events.length] ++
          events.map traceEventLine := by
  refine ⟨?_, ?_, ?_⟩
  · simp [traceLines]
  · simp [traceLines]
    omega
  · simp [traceLines]

def flightWriteToModel (enabled : Bool) (data : Bytes)
    (write : Bytes → Res Unit) : Res Nat :=
  if !enabled then
    Res.err 10 (lit "cannot snapshot a disabled flight recorder")
  else
    match write data with
    | Res.ok _ => Res.ok data.length
    | Res.err k m => Res.err k m

theorem rtrace_flight_write_laws (data : Bytes)
    (write : Bytes → Res Unit) :
    flightWriteToModel false data write =
        Res.err 10 (lit "cannot snapshot a disabled flight recorder") ∧
    (write data = Res.ok () →
      flightWriteToModel true data write = Res.ok data.length) ∧
    (∀ (k : Nat) (m : Str), write data = Res.err k m →
      flightWriteToModel true data write = Res.err k m) := by
  refine ⟨?_, ?_, ?_⟩
  · simp [flightWriteToModel]
  · intro hw; simp [flightWriteToModel, hw]
  · intro k m hw; simp [flightWriteToModel, hw]

end Rtrace

-- ===========================================================================
-- 3. stdlib/platform/sync/{threadx,sync3x,sync}.x
-- ===========================================================================

namespace SyncMore

-- ---- context.x: root/alias constructors and err delegation (complementary) ----

/-- Immutable context record with the parent chain abstracted to an opaque
    parent handle id; chain lookup/deadline/cancel laws live in existing
    `StdlibPlatformNetSync`/`StdlibPlatformSmallMore` coverage. -/
structure CtxRecordM where
  name : Str
  parentId : Option Nat
  cancelled : Bool
  cause : Option Nat
  deadline : Option Int
  values : List Nat
  detached : Bool
  callbacks : List Nat
deriving DecidableEq, Repr

def ctxRootMFields : CtxRecordM :=
  { name := [], parentId := none, cancelled := false, cause := none,
    deadline := none, values := [], detached := false, callbacks := [] }

def ctxRootM : CtxRecordM := ctxRootMFields

def ctxBackgroundM : CtxRecordM := ctxRootM

def ctxTodoM : CtxRecordM := ctxRootM

def ctxChildM (parentId : Nat) : CtxRecordM :=
  { name := [], parentId := some parentId, cancelled := false, cause := none,
    deadline := none, values := [], detached := false, callbacks := [] }

def ctxWithCancelM (parentId : Nat) : CtxRecordM := ctxChildM parentId

def ctxWithCancelCauseM (parentId : Nat) : CtxRecordM := ctxChildM parentId

def ctxDeadlineChildM (parentId : Nat) (deadline : Int) : CtxRecordM :=
  { ctxChildM parentId with deadline := some deadline }

def ctxWithDeadlineCauseM (parentId : Nat) (deadline : Int) : CtxRecordM :=
  ctxDeadlineChildM parentId deadline

def ctxWithTimeoutCauseM (parentId : Nat) (deadline : Int) : CtxRecordM :=
  ctxWithDeadlineCauseM parentId deadline

def ctxErrM (cause : Option Nat) : Option Nat := cause

theorem context_root_alias_laws (parentId : Nat) (deadline : Int)
    (cause : Option Nat) :
    ctxRootM = ctxRootMFields ∧
    ctxRootMFields.name = [] ∧
    ctxRootMFields.parentId = none ∧
    ctxRootMFields.cancelled = false ∧
    ctxRootMFields.cause = none ∧
    ctxRootMFields.deadline = none ∧
    ctxRootMFields.values = [] ∧
    ctxRootMFields.detached = false ∧
    ctxRootMFields.callbacks = [] ∧
    ctxBackgroundM = ctxRootM ∧
    ctxTodoM = ctxRootM ∧
    ctxWithCancelM parentId = ctxChildM parentId ∧
    ctxWithCancelCauseM parentId = ctxChildM parentId ∧
    ctxWithDeadlineCauseM parentId deadline =
      ctxDeadlineChildM parentId deadline ∧
    ctxWithTimeoutCauseM parentId deadline =
      ctxWithDeadlineCauseM parentId deadline ∧
    ctxErrM cause = cause := by
  simp [ctxRootM, ctxRootMFields, ctxBackgroundM, ctxTodoM, ctxWithCancelM,
    ctxWithCancelCauseM, ctxDeadlineChildM, ctxWithDeadlineCauseM,
    ctxWithTimeoutCauseM, ctxErrM]

def runtimeValueRes (α : Type) (status : Int) (payload : α) (msg : Str) : Res α :=
  if status = 0 then Res.ok payload else Res.err (runtimeErrKind status) msg

def runtimeUnitRes (status : Int) (msg : Str) : Res Unit :=
  if status = 0 then Res.ok () else Res.err (runtimeErrKind status) msg

-- ---- threadx.x: runtime status wrappers ----

def threadJoinModel (status : Int) (payload : Nat) (msg : Str) : Res Nat :=
  runtimeValueRes Nat status payload msg

def threadJoinUnitModel (status : Int) (msg : Str) : Res Unit :=
  runtimeUnitRes status msg

def threadDetachModel (status : Int) (msg : Str) : Res Unit :=
  runtimeUnitRes status msg

def threadCondvarWaitModel (status : Int) (msg : Str) : Res Unit :=
  runtimeUnitRes status msg

def threadCondvarTimeoutModel (status : Int) (payload : Bool) (msg : Str) : Res Bool :=
  runtimeValueRes Bool status payload msg

def threadFenceModel (status : Int) (msg : Str) : Res Unit :=
  runtimeUnitRes status msg

def threadAtomicOpModel (status : Int) (payload : Int) (msg : Str) : Res Int :=
  runtimeValueRes Int status payload msg

theorem threadx_status_wrappers_laws (status : Int) (natPayload : Nat)
    (boolPayload : Bool) (intPayload : Int) (msg : Str) :
    (status = 0 →
      threadJoinModel status natPayload msg = Res.ok natPayload ∧
      threadJoinUnitModel status msg = Res.ok () ∧
      threadDetachModel status msg = Res.ok () ∧
      threadCondvarWaitModel status msg = Res.ok () ∧
      threadCondvarTimeoutModel status boolPayload msg = Res.ok boolPayload ∧
      threadFenceModel status msg = Res.ok () ∧
      threadAtomicOpModel status intPayload msg = Res.ok intPayload) ∧
    (status ≠ 0 →
      threadJoinModel status natPayload msg = Res.err (runtimeErrKind status) msg ∧
      threadJoinUnitModel status msg = Res.err (runtimeErrKind status) msg ∧
      threadDetachModel status msg = Res.err (runtimeErrKind status) msg ∧
      threadCondvarWaitModel status msg = Res.err (runtimeErrKind status) msg ∧
      threadCondvarTimeoutModel status boolPayload msg = Res.err (runtimeErrKind status) msg ∧
      threadFenceModel status msg = Res.err (runtimeErrKind status) msg ∧
      threadAtomicOpModel status intPayload msg = Res.err (runtimeErrKind status) msg) := by
  constructor
  · intro h
    simp [threadJoinModel, threadJoinUnitModel, threadDetachModel,
      threadCondvarWaitModel, threadCondvarTimeoutModel, threadFenceModel,
      threadAtomicOpModel, runtimeValueRes, runtimeUnitRes, h]
  · intro h
    simp [threadJoinModel, threadJoinUnitModel, threadDetachModel,
      threadCondvarWaitModel, threadCondvarTimeoutModel, threadFenceModel,
      threadAtomicOpModel, runtimeValueRes, runtimeUnitRes, h]

-- ---- threadx.x: OnceLock get_or_try_init / take / get_mut ----

def onceGetOrTryInit (cell : Option Nat) (init : Unit → Res Nat) :
    Option Nat × Res Nat :=
  match cell with
  | some v => (some v, Res.ok v)
  | none =>
      match init () with
      | Res.ok v => (some v, Res.ok v)
      | Res.err k m => (none, Res.err k m)

theorem threadx_once_try_init_laws (st : Option Nat) (init : Unit → Res Nat) :
    (∀ v : Nat, st = some v →
      onceGetOrTryInit st init = (some v, Res.ok v)) ∧
    (∀ v : Nat, st = none → init () = Res.ok v →
      onceGetOrTryInit st init = (some v, Res.ok v)) ∧
    (∀ (k : Nat) (m : Str), st = none → init () = Res.err k m →
      onceGetOrTryInit st init = (none, Res.err k m)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro v hv
    subst hv
    rfl
  · intro v hv hi
    subst hv
    simp [onceGetOrTryInit, hi]
  · intro k m hv hi
    subst hv
    simp [onceGetOrTryInit, hi]

def onceTakeModel (cell : Option Nat) : Option Nat × Option Nat :=
  (cell, none)

def onceGetMutModel (cell : Option Nat) : Option Nat := cell

theorem threadx_once_take_laws (cell : Option Nat) :
    (onceTakeModel cell).1 = cell ∧
    (onceTakeModel cell).2 = none ∧
    (onceTakeModel (onceTakeModel cell).2).1 = none ∧
    onceGetMutModel cell = cell ∧
    (onceTakeModel cell).2 = onceGetMutModel (onceTakeModel cell).2 := by
  simp [onceTakeModel, onceGetMutModel]

-- ---- sync3x.x: poison clear / OnceLock variants / MPSC iterator ----

structure PoisonCell where
  cells : List Nat
  poisoned : Bool
deriving DecidableEq, Repr

def poisonIsPoisoned (p : PoisonCell) : Bool := p.poisoned

def poisonClear (p : PoisonCell) : PoisonCell :=
  { p with poisoned := false }

theorem sync3x_poison_clear_laws (p : PoisonCell) :
    poisonClear p = { p with poisoned := false } ∧
    (poisonClear p).poisoned = false ∧
    (poisonClear p).cells = p.cells ∧
    poisonClear (poisonClear p) = poisonClear p ∧
    poisonIsPoisoned (poisonClear p) = false := by
  simp [poisonClear, poisonIsPoisoned]

def onceNewInitModel (v : Nat) : Option Nat := some v

def onceGetMutOrInit (cell : Option Nat) (init : Unit → Nat) : Nat :=
  match cell with
  | some v => v
  | none => init ()

def onceGetMutOrTryInit (cell : Option Nat) (init : Unit → Res Nat) : Res Nat :=
  match cell with
  | some v => Res.ok v
  | none => init ()

def onceWaitModel (cell : Option Nat) : Option Nat := cell

theorem sync3x_oncelock_variant_laws (v : Nat)
    (initN : Unit → Nat) (initR : Unit → Res Nat) :
    onceNewInitModel v = some v ∧
    onceGetMutOrInit (some v) initN = v ∧
    onceGetMutOrInit none initN = initN () ∧
    onceGetMutOrTryInit (some v) initR = Res.ok v ∧
    onceGetMutOrTryInit none initR = initR () ∧
    onceWaitModel (some v) = some v := by
  simp [onceNewInitModel, onceGetMutOrInit, onceGetMutOrTryInit, onceWaitModel]

structure MpscIterM where
  queue : List Nat
  openFlag : Bool
deriving DecidableEq, Repr

def mpscIterOf (q : List Nat) (o : Bool) : MpscIterM :=
  { queue := q, openFlag := o }

def mpscTryIterOf (q : List Nat) (o : Bool) : MpscIterM :=
  { queue := q, openFlag := o }

def mpscIntoIterOf (q : List Nat) (o : Bool) : MpscIterM :=
  { queue := q, openFlag := o }

def mpscIterNextIter (it : MpscIterM) : Option Nat :=
  match it.queue with
  | [] => none
  | v :: _ => some v

theorem sync3x_mpsc_iter_laws (q : List Nat) (openFlag : Bool) :
    (mpscIterOf q openFlag).queue = q ∧
    (mpscIterOf q openFlag).openFlag = openFlag ∧
    (mpscTryIterOf q openFlag).queue = q ∧
    (mpscTryIterOf q openFlag).openFlag = openFlag ∧
    (mpscIntoIterOf q openFlag).queue = q ∧
    (mpscIntoIterOf q openFlag).openFlag = openFlag ∧
    mpscIterNextIter (mpscIterOf q openFlag) =
      (match q with | [] => none | v :: _ => some v) := by
  cases q with
  | nil => simp [mpscIterOf, mpscTryIterOf, mpscIntoIterOf, mpscIterNextIter]
  | cons v vs =>
      simp [mpscIterOf, mpscTryIterOf, mpscIntoIterOf, mpscIterNextIter]

-- ---- sync.x: boolean atomics and result wrappers ----

structure BoolCASResult where
  swapped : Bool
  actual : Bool
deriving DecidableEq, Repr

def boolAtomicLoad (s : Bool) : Bool := s

def boolAtomicStore (_s v : Bool) : Bool := v

def boolAtomicSwap (s v : Bool) : Bool × Bool := (s, v)

def boolAtomicCAS (s expected desired : Bool) : BoolCASResult × Bool :=
  if s = expected then ({ swapped := true, actual := s }, desired)
  else ({ swapped := false, actual := s }, s)

theorem sync_atomic_bool_value_laws (s v expected desired : Bool) :
    boolAtomicLoad s = s ∧
    boolAtomicStore s v = v ∧
    (boolAtomicSwap s v).1 = s ∧
    (boolAtomicSwap s v).2 = v ∧
    (boolAtomicCAS s s desired).1 = { swapped := true, actual := s } ∧
    (boolAtomicCAS s s desired).2 = desired ∧
    (s ≠ expected →
      (boolAtomicCAS s expected desired).1 = { swapped := false, actual := s } ∧
      (boolAtomicCAS s expected desired).2 = s) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · rfl
  · rfl
  · rfl
  · rfl
  · simp [boolAtomicCAS]
  · simp [boolAtomicCAS]
  · intro h
    have hne : ¬ s = expected := h
    simp [boolAtomicCAS, hne]

theorem sync_result_wrapper_laws (status : Int) (payload : Bool) (msg : Str) :
    (status = 0 →
      runtimeValueRes Bool status payload msg = Res.ok payload ∧
      runtimeUnitRes status msg = Res.ok ()) ∧
    (status ≠ 0 →
      runtimeValueRes Bool status payload msg = Res.err (runtimeErrKind status) msg ∧
      runtimeUnitRes status msg = Res.err (runtimeErrKind status) msg) := by
  constructor
  · intro h; simp [runtimeValueRes, runtimeUnitRes, h]
  · intro h; simp [runtimeValueRes, runtimeUnitRes, h]

end SyncMore

-- ===========================================================================
-- 4. stdlib/platform/os/{command_line,flagmore,logging,winffi}.x
-- ===========================================================================

namespace OsMore

structure CLOption where
  name : Str
  value : Str
  provided : Bool
deriving DecidableEq, Repr

def clHas : List CLOption → Str → Bool
  | [], _ => false
  | o :: os, name =>
      if o.name = name ∧ o.provided = true then true else clHas os name

def clCount : List CLOption → Str → Nat
  | [], _ => 0
  | o :: os, name =>
      (if o.name = name ∧ o.provided = true then 1 else 0) + clCount os name

def clValues : List CLOption → Str → List Str
  | [], _ => []
  | o :: os, name =>
      if o.name = name ∧ o.provided = true then
        o.value :: clValues os name
      else clValues os name

theorem command_line_provided_views_laws (opts : List CLOption) (name : Str) :
    (clHas opts name = true ↔ 0 < clCount opts name) ∧
    (clValues opts name).length = clCount opts name ∧
    (clHas opts name = false ↔ clCount opts name = 0) := by
  induction opts with
  | nil => simp [clHas, clCount, clValues]
  | cons o os ih =>
      by_cases h : o.name = name ∧ o.provided = true
      · obtain ⟨hname, hprov⟩ := h
        have hhas : clHas (o :: os) name = true := by
          simp [clHas, hname, hprov]
        have hcount : clCount (o :: os) name = 1 + clCount os name := by
          simp [clCount, hname, hprov]
        have hvals : clValues (o :: os) name = o.value :: clValues os name := by
          simp [clValues, hname, hprov]
        rw [hhas, hcount, hvals, List.length_cons]
        have hlen := ih.2.1
        refine ⟨?_, ?_, ?_⟩
        · simp only [true_iff]
          rw [Nat.add_comm 1 (clCount os name)]
          exact Nat.succ_pos (clCount os name)
        · rw [hlen, Nat.add_comm 1 (clCount os name)]
        · simp
      · simp only [clHas, clCount, clValues]
        rw [ite_eq_right h, ite_eq_right h, ite_eq_right h]
        simpa using ih

def clValueLastAux (name : Str) : List CLOption → Option Str → Option Str
  | [], acc => acc
  | o :: os, acc =>
      clValueLastAux name os (if o.name = name then some o.value else acc)

def clValueLast (opts : List CLOption) (name : Str) : Option Str :=
  clValueLastAux name opts none

def clIntegerModel (opts : List CLOption) (name : Str) (fallback : Nat)
    (parse : Str → Res Nat) : Nat :=
  match clValueLast opts name with
  | none => fallback
  | some text =>
      match parse text with
      | Res.ok n => n
      | Res.err _ _ => fallback

theorem command_line_integer_fallback_laws (opts : List CLOption) (name : Str)
    (fallback : Nat) (parse : Str → Res Nat) :
    ((∀ o ∈ opts, o.name ≠ name) →
      clIntegerModel opts name fallback parse = fallback) ∧
    (∀ (o : CLOption) (n : Nat), parse o.value = Res.ok n →
      clIntegerModel (opts ++ [o]) name fallback parse =
        (if o.name = name then n else clIntegerModel opts name fallback parse)) ∧
    (∀ (o : CLOption) (k : Nat) (m : Str), parse o.value = Res.err k m →
      clIntegerModel (opts ++ [o]) name fallback parse =
        (if o.name = name then fallback else clIntegerModel opts name fallback parse)) := by
  have hlast : ∀ (os : List CLOption) (o : CLOption),
      clValueLast (os ++ [o]) name =
        (if o.name = name then some o.value else clValueLast os name) := by
    intro os o
    have aux : ∀ (xs : List CLOption) (acc : Option Str),
        clValueLastAux name (xs ++ [o]) acc =
          (if o.name = name then some o.value else clValueLastAux name xs acc) := by
      intro xs
      induction xs with
      | nil => intro acc; simp [clValueLastAux]
      | cons x xs ih =>
          intro acc
          simp only [List.cons_append, clValueLastAux]
          rw [ih]
    unfold clValueLast
    exact aux os none
  have hnone_aux : ∀ (os : List CLOption) (acc : Option Str),
      (∀ o ∈ os, o.name ≠ name) →
      clValueLastAux name os acc = acc := by
    intro os
    induction os with
    | nil => intro acc h; rfl
    | cons x xs ih =>
        intro acc h
        have hx : x.name ≠ name := h x (by simp)
        have hxs : ∀ o ∈ xs, o.name ≠ name := fun o ho => h o (by simp [ho])
        simp [clValueLastAux, hx, ih acc hxs]
  refine ⟨?_, ?_, ?_⟩
  · intro hno
    have hnone : clValueLast opts name = none := by
      unfold clValueLast
      exact hnone_aux opts none hno
    simp [clIntegerModel, hnone]
  · intro o n hparse
    by_cases ho : o.name = name
    · simp [clIntegerModel, hlast opts o, ho, hparse]
    · simp [clIntegerModel, hlast opts o, ho]
  · intro o k m hparse
    by_cases ho : o.name = name
    · simp [clIntegerModel, hlast opts o, ho, hparse]
    · simp [clIntegerModel, hlast opts o, ho]

def listGet? {α : Type} : List α → Nat → Option α
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: xs, n + 1 => listGet? xs n

def longValueStep (takesValue hasInline : Bool) (inline : Str)
    (args : List Str) (cursor : Nat) : Res (Str × Nat) :=
  if takesValue then
    if hasInline then Res.ok (inline, cursor)
    else
      match listGet? args (cursor + 1) with
      | some v => Res.ok (v, cursor + 1)
      | none => Res.err 3 (lit "command_line.parse: option requires a value")
  else
    if hasInline then
      Res.err 3 (lit "command_line.parse: option does not take a value")
    else Res.ok (lit "true", cursor)

theorem command_line_long_value_step_laws (inline : Str) (args : List Str)
    (cursor : Nat) :
    (∀ v : Str, listGet? args (cursor + 1) = some v →
      longValueStep true false inline args cursor = Res.ok (v, cursor + 1)) ∧
    (listGet? args (cursor + 1) = none →
      longValueStep true false inline args cursor =
        Res.err 3 (lit "command_line.parse: option requires a value")) ∧
    (longValueStep true true inline args cursor = Res.ok (inline, cursor)) ∧
    (longValueStep false true inline args cursor =
      Res.err 3 (lit "command_line.parse: option does not take a value")) ∧
    (longValueStep false false inline args cursor = Res.ok (lit "true", cursor)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro v hv; simp [longValueStep, hv]
  · intro hnone; simp [longValueStep, hnone]
  · simp [longValueStep]
  · simp [longValueStep]
  · simp [longValueStep]

structure CLSpec where
  name : Str
  shortName : Str
  takesValue : Bool
  repeatable : Bool
  defaultText : Str
deriving DecidableEq, Repr

def clSpecNames (specs : List CLSpec) : List Str :=
  specs.map (fun s => s.name)

def clAllProvided (opts : List CLOption) : List CLOption :=
  opts.filter (fun o => o.provided)

def clOptionPairs (opts : List CLOption) : List (Str × Str) :=
  opts.map (fun o => (o.name, o.value))

theorem command_line_view_functions_laws (specs : List CLSpec)
    (opts : List CLOption) :
    (clSpecNames specs).length = specs.length ∧
    (∀ s ∈ specs, s.name ∈ clSpecNames specs) ∧
    (clAllProvided opts).length ≤ opts.length ∧
    (∀ o ∈ clAllProvided opts, o.provided = true) ∧
    (∀ o ∈ opts, o.provided = true → o ∈ clAllProvided opts) ∧
    (clOptionPairs opts).length = opts.length ∧
    (∀ p ∈ clOptionPairs opts, ∃ o ∈ opts, p = (o.name, o.value)) := by
  have hmem_filter : ∀ (l : List CLOption) (o : CLOption),
      o ∈ l.filter (fun x => x.provided) ↔ o ∈ l ∧ o.provided = true := by
    intro l o
    induction l with
    | nil => simp
    | cons x xs ih =>
        by_cases hx : x.provided = true
        · simp only [List.filter, hx, List.mem_cons, ih]
          constructor
          · intro h
            rcases h with h | h
            · subst h
              exact ⟨Or.inl rfl, hx⟩
            · exact ⟨Or.inr h.1, h.2⟩
          · intro h
            rcases h with ⟨hmem, hprop⟩
            rcases hmem with hox | hxs
            · exact Or.inl hox
            · exact Or.inr ⟨hxs, hprop⟩
        · simp only [List.filter, hx, List.mem_cons, ih]
          constructor
          · intro h; exact ⟨Or.inr h.1, h.2⟩
          · intro h
            rcases h with ⟨hmem, hprop⟩
            rcases hmem with hox | hxs
            · subst hox; exact absurd hprop hx
            · exact ⟨hxs, hprop⟩
  have hfilt_len : ∀ (l : List CLOption),
      (l.filter (fun x => x.provided)).length ≤ l.length := by
    intro l
    induction l with
    | nil => simp
    | cons x xs ih =>
        by_cases hx : x.provided = true
        · simp only [List.filter, hx, List.length_cons]
          omega
        · simp only [List.filter, hx, List.length_cons]
          omega
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [clSpecNames]
  · intro s hs
    exact List.mem_map.mpr ⟨s, hs, rfl⟩
  · exact hfilt_len opts
  · intro o ho
    exact ((hmem_filter opts o).mp ho).2
  · intro o ho hp
    exact (hmem_filter opts o).mpr ⟨ho, hp⟩
  · simp [clOptionPairs]
  · intro p hp
    rcases List.mem_map.mp hp with ⟨o, ho, rfl⟩
    exact ⟨o, ho, rfl⟩

def flagNameValid : Str → Bool
  | [] => false
  | c :: _ => decide (c ≠ 45) && decide (c ≠ 61)

def flagShortValid : Str → Bool
  | [] => true
  | [c] => decide (c ≠ 45) && decide (c ≠ 61) && decide (c ≠ 32)
  | _ => false

theorem flagmore_flag_name_laws (c c2 : Nat) (cs rest : Str) :
    flagNameValid [] = false ∧
    (flagNameValid (c :: cs) = true ↔ c ≠ 45 ∧ c ≠ 61) ∧
    flagShortValid [] = true ∧
    (flagShortValid [c] = true ↔ c ≠ 45 ∧ c ≠ 61 ∧ c ≠ 32) ∧
    flagShortValid (c :: c2 :: rest) = false := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rfl
  · simp [flagNameValid]
  · rfl
  · constructor
    · intro h
      simp only [flagShortValid, Bool.and_eq_true, decide_eq_true_eq] at h
      exact ⟨h.1.1, h.1.2, h.2⟩
    · intro h
      simp only [flagShortValid, Bool.and_eq_true, decide_eq_true_eq]
      exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩
  · cases rest <;> rfl

structure LoggerM where
  writer : Nat
  level : Nat
  pfx : Str
  timestamps : Bool
deriving DecidableEq, Repr

def loggingStderrLogger (stderrHandle level : Nat) (pfx : Str)
    (timestamps : Bool) : LoggerM :=
  { writer := stderrHandle, level := level, pfx := pfx,
    timestamps := timestamps }

def loggingWithWriterM (l : LoggerM) (writer : Nat) : LoggerM :=
  { l with writer := writer }

theorem logging_stderr_logger_laws (stderrHandle level : Nat) (pfx : Str)
    (timestamps : Bool) (newWriter : Nat) :
    (loggingStderrLogger stderrHandle level pfx timestamps).writer = stderrHandle ∧
    (loggingStderrLogger stderrHandle level pfx timestamps).level = level ∧
    (loggingStderrLogger stderrHandle level pfx timestamps).pfx = pfx ∧
    (loggingStderrLogger stderrHandle level pfx timestamps).timestamps = timestamps ∧
    (loggingWithWriterM (loggingStderrLogger stderrHandle level pfx timestamps)
      newWriter).writer = newWriter ∧
    (loggingWithWriterM (loggingStderrLogger stderrHandle level pfx timestamps)
      newWriter).level = level ∧
    (loggingWithWriterM (loggingStderrLogger stderrHandle level pfx timestamps)
      newWriter).pfx = pfx ∧
    (loggingWithWriterM (loggingStderrLogger stderrHandle level pfx timestamps)
      newWriter).timestamps = timestamps := by
  simp [loggingStderrLogger, loggingWithWriterM]

def winffiMemCopyModel (length : Int) (read : Unit → Bytes)
    (write : Bytes → Int) : Int :=
  if length ≤ 0 then 0 else write (read ())

def winffiMemSetModel (length : Int) (value : Nat)
    (write : Bytes → Int) : Int :=
  if length ≤ 0 then 0 else write (List.replicate length.toNat (value % 256))

def winffiMemAllocZeroedModel (size : Int) (alloc : Int)
    (setZero : Int → Int → Int) : Int :=
  let p := alloc
  if p ≠ 0 ∧ size > 0 then
    let _ := setZero p size
    p
  else p

theorem winffi_mem_nonpositive_laws (length size alloc : Int)
    (value : Nat) (read : Unit → Bytes) (write : Bytes → Int)
    (setZero : Int → Int → Int) (h : length ≤ 0) :
    winffiMemCopyModel length read write = 0 ∧
    winffiMemSetModel length value write = 0 ∧
    (size ≤ 0 → winffiMemAllocZeroedModel size alloc setZero = alloc) ∧
    (alloc = 0 → winffiMemAllocZeroedModel size alloc setZero = alloc) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [winffiMemCopyModel, h]
  · simp [winffiMemSetModel, h]
  · intro hs
    have hcond : ¬ (alloc ≠ 0 ∧ size > 0) := fun hc => by omega
    simp [winffiMemAllocZeroedModel, hcond]
  · intro ha
    have hcond : ¬ (alloc ≠ 0 ∧ size > 0) := by
      intro hc
      exact hc.1 ha
    simp [winffiMemAllocZeroedModel, hcond]

end OsMore

end XDesign.Stdlib.DebugPlatformMore
