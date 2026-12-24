/-
  XDesign.Stdlib.CompatZigMoreL
  -----------------------------
  Complementary Lean 4 contract models for previously unmodeled pure
  function families in stdlib/ext/compat-zig and stdlib/ext/debug modules:

    * `zigmathapi.x` — power-of-two predicate, floor/ceil log2, max/min
                       signed bounds, bool masks and limb length
    * `zigmemapi.x`  — generic list insert/pop/remove/swap-remove,
                       resize/shrink, range replace, sort and remove-many
    * `zigbuild.x`   — configuration storage/loading, hex cache names,
                       optional-byte hash helpers, ABI slice helpers,
                       package option sorting and target-option wrappers
    * `zigllvm.x`    — metadata and string-wrapper dispatch tables with
                       wrapper effect contracts
    * `zigdebug2.x`  — stack-machine reset/run and DWARF expression
                       entry points, PDB inlinee/annotation helpers
    * `zigtarget.x`  — semver comparison/range wrappers, CPU-model parse
                       result and address-space support characterization
    * `zigiomore.x`  — memory-map file create/set-length callback contracts
                       and residual buffered-reader/writer aliases
    * `zigio3.x`     — IPv6 resolution filtering/error handling

  Conventions
  * Code-unit payloads are `List Nat` (`Str := List Nat`, `Bytes := List Nat`);
    `S "..."` maps a Lean literal to code units.
  * Source `integer` values are Lean `Int`; nonnegative counts, lengths,
    masks, positions and indexes are `Nat` unless noted.  Mutable records and
    loops are modelled functionally.
  * This file is standalone (imports only core `Init`) and does not modify or
    import earlier formal files.  Prior ledgers (MoreA..MoreK, ZigDecl1..3,
    DebugFormats, ExtMop, IO2) were checked first; the gaps and residual
    overlap are stated in `formal/ProofLedgerCompatZigMoreL.md`.
  * No proof placeholders, additional logical assumptions, native decision procedure, list
    update helper, or split-if tactic are used.  Concrete finite examples use
    kernel `decide`; symbolic branches use `by_cases` with
    `ite_eq_left`/`ite_eq_right` and `omega`.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreL

abbrev Str := List Nat
abbrev Bytes := List Nat

def S (s : String) : Str := s.toList.map Char.toNat

def decNat (n : Nat) : Str := (toString n).toList.map Char.toNat

/-- Abstract result carrying error kind and message code units. -/
inductive LRes (α : Type) : Type where
  | ok (value : α)
  | err (kind : Str) (message : Str)
  deriving DecidableEq

/-- Split on a single code unit; empty input yields one empty part and
    separators preserve empty parts, matching `strings.split`. -/
def splitOnChar (sep : Nat) : Str → List Str
  | [] => [[]]
  | c :: cs =>
      if c = sep then
        [] :: splitOnChar sep cs
      else
        match splitOnChar sep cs with
        | [] => [[c]]
        | p :: ps => (c :: p) :: ps


/-! ## zigmathapi.x — power-of-two/log2, max/min bounds, bool masks, limb length -/

def mathIsPowerOfTwo (v : Nat) : Bool :=
  if v = 0 then false else decide (v &&& (v - 1) = 0)

theorem mathIsPowerOfTwo_laws :
    (∀ v : Nat, mathIsPowerOfTwo v = true ↔ v ≠ 0 ∧ (v &&& (v - 1)) = 0) ∧
    mathIsPowerOfTwo 0 = false ∧
    mathIsPowerOfTwo 1 = true ∧
    mathIsPowerOfTwo 2 = true ∧
    mathIsPowerOfTwo 3 = false ∧
    mathIsPowerOfTwo 4 = true ∧
    mathIsPowerOfTwo 8 = true ∧
    mathIsPowerOfTwo 12 = false := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  intro v
  unfold mathIsPowerOfTwo
  by_cases h : v = 0
  · rw [ite_eq_left h]
    constructor
    · intro hf
      exact absurd hf (by decide)
    · intro hh
      exact absurd h hh.1
  · rw [ite_eq_right h]
    constructor
    · intro hd
      exact ⟨h, of_decide_eq_true hd⟩
    · intro hh
      exact decide_eq_true hh.2

def mathLog2Int (v : Nat) : Nat := Nat.log2 v

def mathLog2IntCeil (v : Nat) : Nat :=
  if (2 : Nat) ^ Nat.log2 v < v then Nat.log2 v + 1 else Nat.log2 v

theorem mathLog2Int_laws :
    (∀ (_ : Nat), mathLog2Int 0 = 0 ∧ mathLog2Int 1 = 0 ∧
      mathLog2Int 2 = 1 ∧ mathLog2Int 7 = 2 ∧ mathLog2Int 8 = 3) ∧
    (∀ k : Nat, mathLog2Int (2 ^ k) = k) ∧
    (∀ v : Nat, v ≠ 0 → 2 ^ mathLog2Int v ≤ v ∧
      v < 2 ^ (mathLog2Int v + 1)) ∧
    (∀ v : Nat, mathLog2Int v ≤ v) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro v
    refine ⟨by decide, by decide, by decide, by decide, by decide⟩
  · intro k
    simp [mathLog2Int, Nat.log2_two_pow]
  · intro v hv
    exact ⟨Nat.log2_self_le hv, Nat.lt_log2_self⟩
  · intro v
    exact Nat.log2_le_self v

theorem mathLog2IntCeil_laws :
    (∀ v : Nat, v ≤ 2 ^ mathLog2IntCeil v) ∧
    (∀ v : Nat, 1 < v → 2 ^ (mathLog2IntCeil v - 1) < v) ∧
    (∀ k : Nat, mathLog2IntCeil (2 ^ k) = k) ∧
    mathLog2IntCeil 0 = 0 ∧ mathLog2IntCeil 1 = 0 ∧
    mathLog2IntCeil 2 = 1 ∧ mathLog2IntCeil 3 = 2 ∧
    mathLog2IntCeil 4 = 2 ∧ mathLog2IntCeil 5 = 3 := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  · intro v
    unfold mathLog2IntCeil
    by_cases h : (2 : Nat) ^ Nat.log2 v < v
    · rw [ite_eq_left h]
      exact Nat.le_of_lt Nat.lt_log2_self
    · rw [ite_eq_right h]
      exact Nat.le_of_not_gt h
  · intro v hv
    unfold mathLog2IntCeil
    by_cases h : (2 : Nat) ^ Nat.log2 v < v
    · rw [ite_eq_left h]
      simp only [Nat.add_sub_cancel]
      exact h
    · rw [ite_eq_right h]
      have hv0 : v ≠ 0 := by omega
      have hle := Nat.log2_self_le hv0
      have heq : (2 : Nat) ^ Nat.log2 v = v :=
        Nat.le_antisymm hle (Nat.le_of_not_gt h)
      have hb : 0 < Nat.log2 v := by
        have h2v : 2 ≤ v := by omega
        have h := (Nat.le_log2 (n := v) (k := 1) hv0).mpr (by simpa using h2v)
        omega
      have hpow : (2 : Nat) ^ (Nat.log2 v - 1) < (2 : Nat) ^ Nat.log2 v :=
        (Nat.pow_lt_pow_iff_right (a := 2) (by decide : 1 < 2)).mpr (by omega)
      rw [heq] at hpow
      exact hpow
  · intro k
    unfold mathLog2IntCeil
    rw [Nat.log2_two_pow]
    have h : ¬ (2 : Nat) ^ k < 2 ^ k := Nat.lt_irrefl _
    rw [ite_eq_right h]

def mathI64Max : Int := 9223372036854775807
def mathI64Min : Int := -9223372036854775807 - 1

def mathMaxIntNat (bits : Nat) : Nat :=
  if bits = 0 then 0
  else if 63 ≤ bits then 9223372036854775807
  else 2 ^ bits - 1

def mathMaxInt (bits : Int) : Int :=
  if bits ≤ 0 then 0 else Int.ofNat (mathMaxIntNat bits.toNat)

theorem mathMaxInt_laws :
    (∀ bits : Int, bits ≤ 0 → mathMaxInt bits = 0) ∧
    (∀ bits : Int, 63 ≤ bits → mathMaxInt bits = mathI64Max) ∧
    (∀ bits : Int, 0 < bits → bits < 63 →
      mathMaxInt bits = Int.ofNat (2 ^ bits.toNat - 1) ∧
      0 ≤ mathMaxInt bits ∧ mathMaxInt bits ≤ mathI64Max) ∧
    (∀ bits : Int, 0 ≤ mathMaxInt bits ∧ mathMaxInt bits ≤ mathI64Max) ∧
    mathMaxInt 0 = 0 ∧ mathMaxInt 1 = 1 ∧ mathMaxInt 8 = 255 ∧
    mathMaxInt 63 = mathI64Max ∧ mathMaxInt 64 = mathI64Max := by
  have hnat : ∀ n : Nat, n < 63 → 2 ^ n - 1 ≤ 9223372036854775807 := by
    intro n hn
    have hle : 2 ^ n ≤ 2 ^ 62 :=
      Nat.pow_le_pow_right (by decide : 0 < 2) (by omega)
    have h62 : (2 : Nat) ^ 62 = 4611686018427387904 := by decide
    rw [h62] at hle
    omega
  have hnat2 : ∀ n : Nat, 63 ≤ n → mathMaxIntNat n = 9223372036854775807 := by
    intro n hn
    unfold mathMaxIntNat
    by_cases h0 : n = 0
    · omega
    · rw [ite_eq_right h0, ite_eq_left hn]
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide, by decide⟩
  · intro bits hb
    unfold mathMaxInt
    rw [ite_eq_left hb]
  · intro bits hb
    unfold mathMaxInt
    have hnot : ¬ bits ≤ 0 := by omega
    rw [ite_eq_right hnot]
    have hge : 63 ≤ bits.toNat := by omega
    rw [hnat2 bits.toNat hge]
    decide
  · intro bits h1 h2
    unfold mathMaxInt
    have hnot : ¬ bits ≤ 0 := by omega
    rw [ite_eq_right hnot]
    have hb0 : bits.toNat ≠ 0 := by omega
    have hlt : ¬ 63 ≤ bits.toNat := by omega
    have hval : mathMaxIntNat bits.toNat = 2 ^ bits.toNat - 1 := by
      unfold mathMaxIntNat
      rw [ite_eq_right hb0, ite_eq_right hlt]
    rw [hval]
    refine ⟨rfl, ?_, ?_⟩
    · exact Int.natCast_nonneg _
    · exact Int.ofNat_le.mpr (hnat bits.toNat (by omega))
  · intro bits
    unfold mathMaxInt
    by_cases h : bits ≤ 0
    · rw [ite_eq_left h]
      exact ⟨by decide, by decide⟩
    · rw [ite_eq_right h]
      refine ⟨Int.natCast_nonneg _, ?_⟩
      by_cases hge : 63 ≤ bits.toNat
      · rw [hnat2 bits.toNat hge]
        decide
      · have hval : mathMaxIntNat bits.toNat = 2 ^ bits.toNat - 1 := by
          unfold mathMaxIntNat
          by_cases hb0 : bits.toNat = 0
          · rw [ite_eq_left hb0]; omega
          · rw [ite_eq_right hb0, ite_eq_right hge]
        rw [hval]
        exact Int.ofNat_le.mpr (hnat bits.toNat (by omega))

def mathMinIntNat (bits : Nat) : Int :=
  if bits = 0 then 0
  else if 64 ≤ bits then mathI64Min
  else -(Int.ofNat (2 ^ (bits - 1)))

def mathMinInt (bits : Int) : Int :=
  if bits ≤ 0 then 0 else mathMinIntNat bits.toNat

theorem mathMinInt_laws :
    (∀ bits : Int, bits ≤ 0 → mathMinInt bits = 0) ∧
    (∀ bits : Int, 64 ≤ bits → mathMinInt bits = mathI64Min) ∧
    (∀ bits : Int, 0 < bits → bits < 64 →
      mathMinInt bits = -(Int.ofNat (2 ^ (bits.toNat - 1))) ∧
      mathI64Min ≤ mathMinInt bits ∧ mathMinInt bits < 0) ∧
    (∀ bits : Int, mathI64Min ≤ mathMinInt bits ∧ mathMinInt bits ≤ 0) ∧
    mathMinInt 0 = 0 ∧ mathMinInt 1 = -1 ∧ mathMinInt 8 = -128 ∧
    mathMinInt 63 = -4611686018427387904 ∧ mathMinInt 64 = mathI64Min ∧
    mathMinInt 100 = mathI64Min := by
  have hnat : ∀ n : Nat, 1 ≤ n → n < 64 → 2 ^ (n - 1) ≤ 2 ^ 62 := by
    intro n h1 h2
    exact Nat.pow_le_pow_right (by decide : 0 < 2) (by omega)
  have h62 : (2 : Nat) ^ 62 = 4611686018427387904 := by decide
  have hminNat : ∀ n : Nat, 64 ≤ n → mathMinIntNat n = mathI64Min := by
    intro n hn
    unfold mathMinIntNat
    by_cases h0 : n = 0
    · omega
    · rw [ite_eq_right h0, ite_eq_left hn]
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  · intro bits hb
    unfold mathMinInt
    rw [ite_eq_left hb]
  · intro bits hb
    unfold mathMinInt
    have hnot : ¬ bits ≤ 0 := by omega
    rw [ite_eq_right hnot]
    exact hminNat bits.toNat (by omega)
  · intro bits h1 h2
    unfold mathMinInt
    have hnot : ¬ bits ≤ 0 := by omega
    rw [ite_eq_right hnot]
    have hb0 : bits.toNat ≠ 0 := by omega
    have hlt : ¬ 64 ≤ bits.toNat := by omega
    have hval : mathMinIntNat bits.toNat =
        -(Int.ofNat (2 ^ (bits.toNat - 1))) := by
      unfold mathMinIntNat
      rw [ite_eq_right hb0, ite_eq_right hlt]
    rw [hval]
    refine ⟨rfl, ?_, ?_⟩
    · have hle := hnat bits.toNat (by omega) (by omega)
      rw [h62] at hle
      have hineq : (Int.ofNat (2 ^ (bits.toNat - 1))) ≤ 4611686018427387904 :=
        Int.ofNat_le.mpr hle
      have hm : mathI64Min ≤ -4611686018427387904 := by decide
      omega
    · have hpos : 0 < Int.ofNat (2 ^ (bits.toNat - 1)) :=
        Int.natCast_pos.mpr (Nat.pow_pos (by decide))
      omega
  · intro bits
    unfold mathMinInt
    by_cases h : bits ≤ 0
    · rw [ite_eq_left h]
      exact ⟨by decide, by decide⟩
    · rw [ite_eq_right h]
      by_cases hge : 64 ≤ bits.toNat
      · rw [hminNat bits.toNat hge]
        decide
      · have hval : mathMinIntNat bits.toNat =
            -(Int.ofNat (2 ^ (bits.toNat - 1))) := by
          unfold mathMinIntNat
          by_cases hb0 : bits.toNat = 0
          · rw [ite_eq_left hb0]; omega
          · rw [ite_eq_right hb0, ite_eq_right hge]
        rw [hval]
        constructor
        · have hle := hnat bits.toNat (by omega) (by omega)
          rw [h62] at hle
          have hineq : (Int.ofNat (2 ^ (bits.toNat - 1))) ≤ 4611686018427387904 :=
            Int.ofNat_le.mpr hle
          have hm : mathI64Min ≤ -4611686018427387904 := by decide
          omega
        · have hpos : 0 ≤ Int.ofNat (2 ^ (bits.toNat - 1)) :=
            Int.natCast_nonneg _
          omega

def mathBoolMask (flag : Bool) : Int :=
  if flag then -1 else 0

theorem mathBoolMask_laws :
    mathBoolMask true = -1 ∧ mathBoolMask false = 0 ∧
    (∀ b : Bool, (mathBoolMask b = -1 ↔ b = true) ∧
      (mathBoolMask b = 0 ↔ b = false) ∧
      (decide (mathBoolMask b = -1) = b)) := by
  refine ⟨by decide, by decide, ?_⟩
  intro b
  cases b <;> decide

def mathCalcLimbLen (bits : Int) : Int :=
  if bits ≤ 0 then 1 else (bits + 63) / 64

theorem mathCalcLimbLen_laws :
    (∀ bits : Int, bits ≤ 0 → mathCalcLimbLen bits = 1) ∧
    (∀ bits : Int, 0 < bits → mathCalcLimbLen bits = (bits + 63) / 64) ∧
    mathCalcLimbLen (-5) = 1 ∧ mathCalcLimbLen 0 = 1 ∧
    mathCalcLimbLen 1 = 1 ∧ mathCalcLimbLen 64 = 1 ∧
    mathCalcLimbLen 65 = 2 ∧ mathCalcLimbLen 128 = 2 ∧
    mathCalcLimbLen 129 = 3 ∧ mathCalcLimbLen 1024 = 16 := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro bits hb
    unfold mathCalcLimbLen
    rw [ite_eq_left hb]
  · intro bits hb
    unfold mathCalcLimbLen
    have hnot : ¬ bits ≤ 0 := by omega
    rw [ite_eq_right hnot]


/-! ## zigmemapi.x — generic list insertion, removal, resize, replace, sort -/

def memInsertAt {α : Type} (idx : Nat) (value : α) (items : List α) : List α :=
  items.take idx ++ value :: items.drop idx

def memInsertSliceAt {α : Type} (idx : Nat) (other : List α)
    (items : List α) : List α :=
  items.take idx ++ other ++ items.drop idx

def memPop {α : Type} (items : List α) : Option α × List α :=
  match items.reverse with
  | [] => (none, [])
  | x :: xs => (some x, xs.reverse)

def memRemoveAt {α : Type} : Nat → List α → Option α × List α
  | _, [] => (none, [])
  | 0, x :: xs => (some x, xs)
  | k + 1, x :: xs =>
      let r := memRemoveAt k xs
      (r.1, x :: r.2)

def memSwapRemove {α : Type} (idx : Nat) (items : List α) : Option α × List α :=
  match items[idx]? with
  | none => (none, items)
  | some x =>
      match items.reverse with
      | [] => (none, items)
      | last :: _ =>
          (some x,
            (items.take idx ++ [last] ++ items.drop (idx + 1)).dropLast)

def memResize {α : Type} (newLen : Nat) (value : α) (items : List α) : List α :=
  if newLen ≤ items.length then items.take newLen
  else items ++ List.replicate (newLen - items.length) value

def memShrink {α : Type} (newLen : Nat) (items : List α) : List α :=
  items.take newLen

def memClear {α : Type} (_items : List α) : List α := []

def memClone {α : Type} (items : List α) : List α := items

def memReplaceRange {α : Type} (start end_ : Nat) (replacement : List α)
    (items : List α) : List α :=
  let s := Nat.min start items.length
  let e := Nat.min end_ items.length
  let dropAt := if e < s then s else e
  items.take s ++ replacement ++ items.drop dropAt

def memInsertDesc (x : Nat) : List Nat → List Nat
  | [] => [x]
  | y :: ys => if y < x then x :: y :: ys else y :: memInsertDesc x ys

def memSortDesc : List Nat → List Nat
  | [] => []
  | x :: xs => memInsertDesc x (memSortDesc xs)

def memSortedDesc : List Nat → Prop
  | [] => True
  | [_] => True
  | x :: y :: rest => y ≤ x ∧ memSortedDesc (y :: rest)

def memRemoveManyOrdered {α : Type} (indexes : List Nat)
    (items : List α) : List α :=
  (memSortDesc indexes).foldl (fun acc i => (memRemoveAt i acc).2) items

theorem memListInsert_laws {α : Type} (items other : List α) (v w : α)
    (idx : Nat) (h : idx ≤ items.length) :
    (memInsertAt idx v items).length = items.length + 1 ∧
    memInsertAt idx v items = items.take idx ++ v :: items.drop idx ∧
    (w ∈ memInsertAt idx v items ↔ w = v ∨ w ∈ items) ∧
    memInsertSliceAt idx other items =
      items.take idx ++ other ++ items.drop idx ∧
    (memInsertSliceAt idx other items).length =
      items.length + other.length ∧
    (w ∈ memInsertSliceAt idx other items ↔ w ∈ other ∨ w ∈ items) ∧
    memInsertAt 1 9 ([1, 2, 3] : List Nat) = [1, 9, 2, 3] ∧
    memInsertAt 0 9 ([1, 2, 3] : List Nat) = [9, 1, 2, 3] ∧
    memInsertAt 3 9 ([1, 2, 3] : List Nat) = [1, 2, 3, 9] ∧
    memInsertSliceAt 1 [8, 9] ([1, 2, 3] : List Nat) = [1, 8, 9, 2, 3] := by
  have hsplit : ∀ (x : α) (xs : List α), x ∈ xs ↔
      x ∈ xs.take idx ∨ x ∈ xs.drop idx := by
    intro x xs
    rw [← List.mem_append, List.take_append_drop]
  refine ⟨?_, rfl, ?_, rfl, ?_, ?_, by decide, by decide, by decide,
    by decide⟩
  · unfold memInsertAt
    rw [List.length_append, List.length_cons]
    simp only [List.length_take, List.length_drop]
    rw [Nat.min_eq_left h]
    omega
  · unfold memInsertAt
    constructor
    · intro hw
      rcases List.mem_append.mp hw with htake | hrest
      · exact Or.inr ((hsplit w items).mpr (Or.inl htake))
      · rcases List.mem_cons.mp hrest with rfl | hdrop
        · exact Or.inl rfl
        · exact Or.inr ((hsplit w items).mpr (Or.inr hdrop))
    · intro hw
      rcases hw with rfl | hw
      · exact List.mem_append.mpr (Or.inr (List.mem_cons.mpr (Or.inl rfl)))
      · rcases (hsplit w items).mp hw with htake | hdrop
        · exact List.mem_append.mpr (Or.inl htake)
        · exact List.mem_append.mpr (Or.inr (List.mem_cons.mpr (Or.inr hdrop)))
  · unfold memInsertSliceAt
    rw [List.length_append, List.length_append]
    simp only [List.length_take, List.length_drop]
    rw [Nat.min_eq_left h]
    omega
  · unfold memInsertSliceAt
    constructor
    · intro hw
      rcases List.mem_append.mp hw with h1 | h2
      · rcases List.mem_append.mp h1 with htake | hother
        · exact Or.inr ((hsplit w items).mpr (Or.inl htake))
        · exact Or.inl hother
      · exact Or.inr ((hsplit w items).mpr (Or.inr h2))
    · intro hw
      rcases hw with hother | hw
      · exact List.mem_append.mpr (Or.inl (List.mem_append.mpr (Or.inr hother)))
      · rcases (hsplit w items).mp hw with htake | hdrop
        · exact List.mem_append.mpr (Or.inl (List.mem_append.mpr (Or.inl htake)))
        · exact List.mem_append.mpr (Or.inr hdrop)

theorem memListPopRemove_laws {α : Type} (items : List α) (xs : List α)
    (x w : α) (idx : Nat) :
    memPop ([] : List α) = (none, []) ∧
    memPop (xs ++ [x]) = (some x, xs) ∧
    (memRemoveAt idx items).1 = items[idx]? ∧
    (memRemoveAt idx items).2.length ≤ items.length ∧
    (items.length ≤ idx → memRemoveAt idx items = (none, items)) ∧
    (idx < items.length →
      (memRemoveAt idx items).2.length = items.length - 1) ∧
    (w ∈ (memRemoveAt idx items).2 → w ∈ items) ∧
    (memRemoveAt 1 ([10, 20, 30] : List Nat)).1 = some 20 ∧
    (memRemoveAt 1 ([10, 20, 30] : List Nat)).2 = [10, 30] ∧
    memRemoveAt 3 ([10, 20, 30] : List Nat) = (none, [10, 20, 30]) := by
  have hfst : ∀ (n : Nat) (l : List α), (memRemoveAt n l).1 = l[n]? := by
    intro n l
    induction l generalizing n with
    | nil =>
        cases n <;> simp [memRemoveAt]
    | cons y ys ih =>
        cases n with
        | zero => rfl
        | succ k =>
            simp only [memRemoveAt]
            exact ih k
  have hlen : ∀ (n : Nat) (l : List α),
      (memRemoveAt n l).2.length ≤ l.length := by
    intro n l
    induction l generalizing n with
    | nil =>
        cases n <;> simp [memRemoveAt]
    | cons y ys ih =>
        cases n with
        | zero => simp [memRemoveAt]
        | succ k =>
            simp only [memRemoveAt]
            have := ih k
            simp only [List.length_cons]
            omega
  have hoob : ∀ (n : Nat) (l : List α), l.length ≤ n →
      memRemoveAt n l = (none, l) := by
    intro n l
    induction l generalizing n with
    | nil =>
        intro _; cases n <;> rfl
    | cons y ys ih =>
        intro hle
        cases n with
        | zero => simp at hle
        | succ k =>
            have hk : ys.length ≤ k := by simpa using hle
            have ih' := ih k hk
            simp only [memRemoveAt]
            rw [ih']
  have hin : ∀ (n : Nat) (l : List α), n < l.length →
      (memRemoveAt n l).2.length = l.length - 1 := by
    intro n l
    induction l generalizing n with
    | nil => intro h; simp at h
    | cons y ys ih =>
        intro h
        cases n with
        | zero => simp [memRemoveAt]
        | succ k =>
            have hk : k < ys.length := by simpa using h
            have ih' := ih k hk
            simp only [memRemoveAt, List.length_cons]
            omega
  have hsub : ∀ (n : Nat) (l : List α) (z : α),
      z ∈ (memRemoveAt n l).2 → z ∈ l := by
    intro n l z
    induction l generalizing n with
    | nil =>
        cases n <;> simp [memRemoveAt]
    | cons y ys ih =>
        cases n with
        | zero =>
            intro hz
            simp only [memRemoveAt] at hz
            exact List.mem_cons.mpr (Or.inr hz)
        | succ k =>
            intro hz
            simp only [memRemoveAt] at hz
            rcases List.mem_cons.mp hz with rfl | hz'
            · exact List.mem_cons.mpr (Or.inl rfl)
            · exact List.mem_cons.mpr (Or.inr (ih k hz'))
  refine ⟨by simp [memPop], ?_, hfst idx items, hlen idx items,
    hoob idx items, hin idx items, hsub idx items w, by decide, by decide,
    by decide⟩
  simp [memPop, List.reverse_append, List.reverse_reverse]

theorem memListSwapRemove_laws {α : Type} (items : List α) (w : α)
    (idx : Nat) :
    (memSwapRemove idx items = (none, items) ↔ items.length ≤ idx) ∧
    (memSwapRemove idx items).2.length ≤ items.length ∧
    (idx < items.length →
      (memSwapRemove idx items).1 = items[idx]? ∧
      (memSwapRemove idx items).2.length = items.length - 1) ∧
    (w ∈ (memSwapRemove idx items).2 → w ∈ items) ∧
    memSwapRemove 1 ([1, 2, 3, 4] : List Nat) = (some 2, [1, 4, 3]) ∧
    memSwapRemove 0 ([1, 2, 3, 4] : List Nat) = (some 1, [4, 2, 3]) ∧
    memSwapRemove 3 ([1, 2, 3, 4] : List Nat) = (some 4, [1, 2, 3]) ∧
    memSwapRemove 4 ([1, 2, 3, 4] : List Nat) = (none, [1, 2, 3, 4]) := by
  have dropSub : ∀ (xs : List α) (z : α), z ∈ xs.dropLast → z ∈ xs := by
    intro xs z
    induction xs with
    | nil => simp
    | cons y ys ih =>
        cases ys with
        | nil => simp [List.dropLast]
        | cons y2 ys2 =>
            intro hz
            simp only [List.dropLast] at hz
            rcases List.mem_cons.mp hz with rfl | hz'
            · exact List.mem_cons.mpr (Or.inl rfl)
            · exact List.mem_cons.mpr (Or.inr (ih hz'))
  have hrev : ∀ (l : List α), l ≠ [] → ∃ last rest, l.reverse = last :: rest := by
    intro l hl
    cases h : l.reverse with
    | nil =>
        have : l = [] := by
          have := congrArg List.reverse h
          simpa using this
        exact absurd this hl
    | cons last rest => exact ⟨last, rest, rfl⟩
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · constructor
    · intro heq
      by_cases h : items.length ≤ idx
      · exact h
      · have hlt : idx < items.length := by omega
        have hsome := List.getElem?_eq_getElem (l := items) (i := idx) hlt
        unfold memSwapRemove at heq
        rw [hsome] at heq
        have hne : items ≠ [] := by
          intro hnil; subst hnil; simp at hlt
        rcases hrev items hne with ⟨last, rest, hrv⟩
        rw [hrv] at heq
        exact absurd heq (by simp)
    · intro hle
      unfold memSwapRemove
      rw [List.getElem?_eq_none hle]
  · by_cases hle : items.length ≤ idx
    · simp [memSwapRemove, List.getElem?_eq_none hle]
    · have hlt : idx < items.length := by omega
      have hsome := List.getElem?_eq_getElem (l := items) (i := idx) hlt
      unfold memSwapRemove
      rw [hsome]
      have hne : items ≠ [] := by
        intro hnil; subst hnil; simp at hlt
      rcases hrev items hne with ⟨last, rest, hrv⟩
      rw [hrv]
      simp only
      rw [List.length_dropLast, List.length_append, List.length_append,
        List.length_singleton]
      simp only [List.length_take, List.length_drop]
      rw [Nat.min_eq_left (by omega : idx ≤ items.length)]
      omega
  · intro hlt
    have hsome := List.getElem?_eq_getElem (l := items) (i := idx) hlt
    unfold memSwapRemove
    rw [hsome]
    have hne : items ≠ [] := by
      intro hnil; subst hnil; simp at hlt
    rcases hrev items hne with ⟨last, rest, hrv⟩
    rw [hrv]
    refine ⟨rfl, ?_⟩
    simp only
    rw [List.length_dropLast, List.length_append, List.length_append,
      List.length_singleton]
    simp only [List.length_take, List.length_drop]
    rw [Nat.min_eq_left (by omega : idx ≤ items.length)]
    omega
  · intro hw
    by_cases hle : items.length ≤ idx
    · unfold memSwapRemove at hw
      rw [List.getElem?_eq_none hle] at hw
      exact hw
    · have hlt : idx < items.length := by omega
      have hsome := List.getElem?_eq_getElem (l := items) (i := idx) hlt
      unfold memSwapRemove at hw
      rw [hsome] at hw
      have hne : items ≠ [] := by
        intro hnil; subst hnil; simp at hlt
      rcases hrev items hne with ⟨last, rest, hrv⟩
      rw [hrv] at hw
      simp only at hw
      have hx : w ∈ items.take idx ++ [last] ++ items.drop (idx + 1) :=
        dropSub _ w hw
      rcases List.mem_append.mp hx with h1 | h2
      · rcases List.mem_append.mp h1 with h1a | h1b
        · have h : w ∈ items.take idx ++ items.drop idx :=
            List.mem_append.mpr (Or.inl h1a)
          rw [List.take_append_drop] at h
          exact h
        · rcases List.mem_singleton.mp h1b with hwl
          have hlast : last ∈ items.reverse := by
            rw [hrv]; exact List.mem_cons_self
          rw [hwl]
          exact List.mem_reverse.mp hlast
      · have h : w ∈ items.take (idx + 1) ++ items.drop (idx + 1) :=
          List.mem_append.mpr (Or.inr h2)
        rw [List.take_append_drop] at h
        exact h

theorem memListResizeShrink_laws {α : Type} (items : List α) (v w : α)
    (newLen : Nat) :
    (newLen ≤ items.length →
      memResize newLen v items = items.take newLen ∧
      (memResize newLen v items).length = newLen) ∧
    (items.length < newLen →
      memResize newLen v items =
        items ++ List.replicate (newLen - items.length) v ∧
      (memResize newLen v items).length = newLen ∧
      (w ∈ memResize newLen v items ↔ w ∈ items ∨ w = v)) ∧
    (∀ z : α, z ∈ items.take newLen → z ∈ memResize newLen v items) ∧
    memShrink newLen items = items.take newLen ∧
    (memShrink newLen items).length ≤ newLen ∧
    (memShrink newLen items).length ≤ items.length ∧
    (items.length ≤ newLen → memShrink newLen items = items) ∧
    (∀ z : α, z ∈ memShrink newLen items → z ∈ items) ∧
    memClear items = [] ∧ memClone items = items ∧
    memResize 2 0 ([1] : List Nat) = [1, 0] ∧
    memResize 1 0 ([1, 2, 3] : List Nat) = [1] ∧
    memShrink 2 ([1, 2, 3] : List Nat) = [1, 2] ∧
    memShrink 5 ([1, 2, 3] : List Nat) = [1, 2, 3] := by
  have memTake : ∀ (z : α) (xs : List α) (n : Nat),
      z ∈ xs.take n → z ∈ xs := by
    intro z xs n hz
    have h : z ∈ xs.take n ++ xs.drop n :=
      List.mem_append.mpr (Or.inl hz)
    rw [List.take_append_drop] at h
    exact h
  refine ⟨?_, ?_, ?_, rfl, ?_, ?_, ?_, ?_, rfl, rfl, by decide, by decide,
    by decide, by decide⟩
  · intro h
    have hres : memResize newLen v items = items.take newLen := by
      unfold memResize
      rw [ite_eq_left h]
    refine ⟨hres, ?_⟩
    rw [hres, List.length_take]
    exact Nat.min_eq_left h
  · intro h
    have hnot : ¬ newLen ≤ items.length := by omega
    have hres : memResize newLen v items =
        items ++ List.replicate (newLen - items.length) v := by
      unfold memResize
      rw [ite_eq_right hnot]
    refine ⟨hres, ?_, ?_⟩
    · rw [hres, List.length_append, List.length_replicate]
      omega
    · rw [hres, List.mem_append, List.mem_replicate]
      have hne : newLen - items.length ≠ 0 := by omega
      constructor
      · rintro (h1 | ⟨_, rfl⟩)
        · exact Or.inl h1
        · exact Or.inr rfl
      · rintro (h1 | rfl)
        · exact Or.inl h1
        · exact Or.inr ⟨hne, rfl⟩
  · intro z hz
    by_cases h : newLen ≤ items.length
    · unfold memResize
      rw [ite_eq_left h]
      exact hz
    · unfold memResize
      have hnot : ¬ newLen ≤ items.length := h
      rw [ite_eq_right hnot]
      exact List.mem_append.mpr (Or.inl (memTake z items newLen hz))
  · unfold memShrink
    rw [List.length_take]
    exact Nat.min_le_left _ _
  · unfold memShrink
    rw [List.length_take]
    exact Nat.min_le_right _ _
  · intro h
    unfold memShrink
    exact List.take_of_length_le h
  · intro z hz
    exact memTake z items newLen hz

theorem memListReplaceClear_laws {α : Type} (items repl : List α) (w : α)
    (start end_ : Nat) (hs : start ≤ end_) (he : end_ ≤ items.length) :
    memReplaceRange start end_ repl items =
      items.take start ++ repl ++ items.drop end_ ∧
    (memReplaceRange start end_ repl items).length =
      start + repl.length + (items.length - end_) ∧
    (w ∈ memReplaceRange start end_ repl items ↔
      w ∈ items.take start ∨ w ∈ repl ∨ w ∈ items.drop end_) ∧
    memReplaceRange 1 2 [9] ([1, 2, 3] : List Nat) = [1, 9, 3] ∧
    memReplaceRange 1 1 [9] ([1, 2, 3] : List Nat) = [1, 9, 2, 3] ∧
    memReplaceRange 0 3 [] ([1, 2, 3] : List Nat) = [] ∧
    memReplaceRange 2 1 [9] ([1, 2, 3] : List Nat) = [1, 2, 9, 3] ∧
    memReplaceRange 0 0 [9] ([1, 2, 3] : List Nat) = [9, 1, 2, 3] := by
  have hmin1 : start.min items.length = start :=
    Nat.min_eq_left (by omega)
  have hmin2 : end_.min items.length = end_ :=
    Nat.min_eq_left he
  have hres : memReplaceRange start end_ repl items =
      items.take start ++ repl ++ items.drop end_ := by
    unfold memReplaceRange
    dsimp only
    rw [hmin1, hmin2]
    rw [ite_eq_right (by omega : ¬ end_ < start)]
  refine ⟨hres, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide⟩
  · rw [hres, List.length_append, List.length_append]
    simp only [List.length_take, List.length_drop]
    rw [Nat.min_eq_left (by omega : start ≤ items.length)]
  · rw [hres, List.mem_append, List.mem_append]
    constructor
    · rintro ((h1 | h2) | h3)
      · exact Or.inl h1
      · exact Or.inr (Or.inl h2)
      · exact Or.inr (Or.inr h3)
    · rintro (h1 | h2 | h3)
      · exact Or.inl (Or.inl h1)
      · exact Or.inl (Or.inr h2)
      · exact Or.inr h3

theorem memListSortRemoveMany_laws {α : Type} (indexes : List Nat)
    (items : List α) (z : Nat) (w : α) :
    (memSortDesc indexes).length = indexes.length ∧
    (z ∈ memSortDesc indexes ↔ z ∈ indexes) ∧
    memSortedDesc (memSortDesc indexes) ∧
    memSortDesc [1, 3, 2, 3] = [3, 3, 2, 1] ∧
    memSortDesc [] = [] ∧
    (memRemoveManyOrdered indexes items).length ≤ items.length ∧
    (w ∈ memRemoveManyOrdered indexes items → w ∈ items) ∧
    memRemoveManyOrdered [1, 3] ([10, 20, 30, 40] : List Nat) =
      [10, 30] ∧
    memRemoveManyOrdered [0, 2] ([1, 2, 3] : List Nat) = [2] ∧
    memRemoveManyOrdered [5] ([1, 2, 3] : List Nat) = [1, 2, 3] := by
  have insLen : ∀ (x : Nat) (xs : List Nat),
      (memInsertDesc x xs).length = xs.length + 1 := by
    intro x xs
    induction xs with
    | nil => simp [memInsertDesc]
    | cons y ys ih =>
        unfold memInsertDesc
        by_cases h : y < x
        · rw [ite_eq_left h]; simp
        · rw [ite_eq_right h]; simp; omega
  have insMem : ∀ (x : Nat) (xs : List Nat) (z : Nat),
      z ∈ memInsertDesc x xs ↔ z = x ∨ z ∈ xs := by
    intro x xs z
    induction xs generalizing z with
    | nil => simp [memInsertDesc]
    | cons y ys ih =>
        unfold memInsertDesc
        by_cases h : y < x
        · rw [ite_eq_left h]
          simp [List.mem_cons]
        · rw [ite_eq_right h]
          simp only [List.mem_cons]
          rw [ih z]
          constructor
          · rintro (hzy | hzx | hzys)
            · rw [hzy]; exact Or.inr (Or.inl rfl)
            · exact Or.inl hzx
            · exact Or.inr (Or.inr hzys)
          · rintro (hzx | hzy | hzys)
            · exact Or.inr (Or.inl hzx)
            · rw [hzy]; exact Or.inl rfl
            · exact Or.inr (Or.inr hzys)
  have sortedHeadGe : ∀ (a : Nat) (xs : List Nat),
      memSortedDesc (a :: xs) → ∀ z ∈ xs, z ≤ a := by
    intro a xs hs z hz
    induction xs generalizing a with
    | nil => simp at hz
    | cons b bs ih =>
        have hb : b ≤ a := by
          change b ≤ a ∧ memSortedDesc (b :: bs) at hs
          exact hs.1
        have hbs : memSortedDesc (b :: bs) := by
          change b ≤ a ∧ memSortedDesc (b :: bs) at hs
          exact hs.2
        rcases List.mem_cons.mp hz with rfl | hz'
        · exact hb
        · exact Nat.le_trans (ih b hbs hz') hb
  have sortedCons : ∀ (a : Nat) (xs : List Nat),
      memSortedDesc xs → (∀ z ∈ xs, z ≤ a) →
      memSortedDesc (a :: xs) := by
    intro a xs hxs hall
    cases xs with
    | nil => change True; trivial
    | cons b bs =>
        change b ≤ a ∧ memSortedDesc (b :: bs)
        exact ⟨hall b (by simp), hxs⟩
  have insAllLe : ∀ (v bound : Nat) (ys : List Nat),
      (∀ z ∈ ys, z ≤ bound) → v ≤ bound →
      ∀ z ∈ memInsertDesc v ys, z ≤ bound := by
    intro v bound ys
    induction ys with
    | nil =>
        intro hall hv z hz
        have hz' : z = v := by simpa [memInsertDesc] using hz
        omega
    | cons y ys ih =>
        intro hall hv z hz
        unfold memInsertDesc at hz
        by_cases h : y < v
        · rw [ite_eq_left h] at hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz'
          · exact hv
          · exact hall z (by simp [hz'])
        · rw [ite_eq_right h] at hz
          simp only [List.mem_cons] at hz
          rcases hz with hzy | hz'
          · rw [hzy]; exact hall y (by simp)
          · exact ih (fun z' hz'' => hall z' (by simp [hz''])) hv z hz'
  have insSorted : ∀ (x : Nat) (xs : List Nat),
      memSortedDesc xs → memSortedDesc (memInsertDesc x xs) := by
    intro x xs
    induction xs generalizing x with
    | nil => intro _; change True; trivial
    | cons y ys ih =>
        intro hs
        cases ys with
        | nil =>
            unfold memInsertDesc
            by_cases h : y < x
            · rw [ite_eq_left h]
              change y ≤ x ∧ True
              exact ⟨Nat.le_of_lt h, trivial⟩
            · rw [ite_eq_right h]
              change x ≤ y ∧ True
              exact ⟨by omega, trivial⟩
        | cons z rest =>
            have hyz : z ≤ y := by
              change z ≤ y ∧ memSortedDesc (z :: rest) at hs
              exact hs.1
            have hsrest : memSortedDesc (z :: rest) := by
              change z ≤ y ∧ memSortedDesc (z :: rest) at hs
              exact hs.2
            unfold memInsertDesc
            by_cases h : y < x
            · rw [ite_eq_left h]
              change y ≤ x ∧ memSortedDesc (y :: z :: rest)
              exact ⟨Nat.le_of_lt h, by change z ≤ y ∧ memSortedDesc (z :: rest); exact ⟨hyz, hsrest⟩⟩
            · rw [ite_eq_right h]
              apply sortedCons y
              · exact ih x hsrest
              · intro z' hz'
                have hall : ∀ q ∈ z :: rest, q ≤ y :=
                  sortedHeadGe y (z :: rest)
                    (by change z ≤ y ∧ memSortedDesc (z :: rest); exact ⟨hyz, hsrest⟩)
                exact insAllLe x y (z :: rest) hall (by omega) z' hz'
  have sortLen : ∀ (xs : List Nat), (memSortDesc xs).length = xs.length := by
    intro xs
    induction xs with
    | nil => simp [memSortDesc]
    | cons x xs ih =>
        simp only [memSortDesc, insLen, List.length_cons, ih]
  have sortMem : ∀ (xs : List Nat) (z : Nat),
      z ∈ memSortDesc xs ↔ z ∈ xs := by
    intro xs z
    induction xs with
    | nil => simp [memSortDesc]
    | cons x xs ih =>
        simp only [memSortDesc, insMem]
        rw [ih]
        simp only [List.mem_cons]
  have sortSorted : ∀ (xs : List Nat), memSortedDesc (memSortDesc xs) := by
    intro xs
    induction xs with
    | nil => change True; trivial
    | cons x xs ih =>
        simp only [memSortDesc]
        exact insSorted x (memSortDesc xs) ih
  have remLen : ∀ (n : Nat) (xs : List α),
      (memRemoveAt n xs).2.length ≤ xs.length := by
    intro n xs
    induction xs generalizing n with
    | nil => cases n <;> simp [memRemoveAt]
    | cons y ys ih =>
        cases n with
        | zero => simp [memRemoveAt]
        | succ k =>
            simp only [memRemoveAt, List.length_cons]
            have := ih k
            omega
  have remSub : ∀ (n : Nat) (xs : List α) (z : α),
      z ∈ (memRemoveAt n xs).2 → z ∈ xs := by
    intro n xs z
    induction xs generalizing n with
    | nil => cases n <;> simp [memRemoveAt]
    | cons y ys ih =>
        cases n with
        | zero =>
            intro hz
            simp only [memRemoveAt] at hz
            exact List.mem_cons.mpr (Or.inr hz)
        | succ k =>
            intro hz
            simp only [memRemoveAt] at hz
            rcases List.mem_cons.mp hz with rfl | hz'
            · exact List.mem_cons.mpr (Or.inl rfl)
            · exact List.mem_cons.mpr (Or.inr (ih k hz'))
  have foldLen : ∀ (is : List Nat) (acc : List α),
      (is.foldl (fun a i => (memRemoveAt i a).2) acc).length ≤ acc.length := by
    intro is acc
    induction is generalizing acc with
    | nil => simp
    | cons i rest ih =>
        simp only [List.foldl]
        have h1 := remLen i acc
        have h2 := ih (memRemoveAt i acc).2
        omega
  have foldSub : ∀ (is : List Nat) (acc : List α) (z : α),
      z ∈ is.foldl (fun a i => (memRemoveAt i a).2) acc → z ∈ acc := by
    intro is acc z
    induction is generalizing acc with
    | nil => intro h; exact h
    | cons i rest ih =>
        intro hz
        simp only [List.foldl] at hz
        exact remSub i acc z (ih (memRemoveAt i acc).2 hz)
  refine ⟨sortLen indexes, sortMem indexes z, sortSorted indexes, by decide,
    by decide, ?_, ?_, by decide, by decide, by decide⟩
  · unfold memRemoveManyOrdered
    exact foldLen (memSortDesc indexes) items
  · intro hw
    unfold memRemoveManyOrdered at hw
    exact foldSub (memSortDesc indexes) items w hw


/-! ## zigllvm.x — metadata and string wrapper dispatch families -/

structure LlvmWrapState where
  metadata : List Str
  strings : List Str
  deriving DecidableEq, Repr

def joinComma : List Str → Str
  | [] => []
  | [x] => x
  | x :: y :: rest => x ++ [44, 32] ++ joinComma (y :: rest)

def llvmLookup (key : String) : List (String × String) → Option String
  | [] => none
  | (k, v) :: rest => if k = key then some v else llvmLookup key rest

def llvmMetaWrappers : List (String × String) := [
  ("zigllvm_DebugLocation_Location", "Location"),
  ("zigllvm_DebugLocation_toMetadata", "toMetadata"),
  ("zigllvm_Metadata_BasicType", "BasicType"),
  ("zigllvm_Metadata_BasicType_bitSize", "bitSize"),
  ("zigllvm_Metadata_CompileUnit", "CompileUnit"),
  ("zigllvm_Metadata_CompileUnit_Options", "Options"),
  ("zigllvm_Metadata_CompositeType", "CompositeType"),
  ("zigllvm_Metadata_CompositeType_bitAlign", "bitAlign"),
  ("zigllvm_Metadata_CompositeType_bitSize", "bitSize"),
  ("zigllvm_Metadata_DIFlags", "DIFlags"),
  ("zigllvm_Metadata_DIFlags_format", "format"),
  ("zigllvm_Metadata_DerivedType", "DerivedType"),
  ("zigllvm_Metadata_DerivedType_bitAlign", "bitAlign"),
  ("zigllvm_Metadata_DerivedType_bitOffset", "bitOffset"),
  ("zigllvm_Metadata_DerivedType_bitSize", "bitSize"),
  ("zigllvm_Metadata_Enumerator", "Enumerator"),
  ("zigllvm_Metadata_Expression", "Expression"),
  ("zigllvm_Metadata_File", "File"),
  ("zigllvm_Metadata_GlobalVar", "GlobalVar"),
  ("zigllvm_Metadata_GlobalVar_Options", "Options"),
  ("zigllvm_Metadata_GlobalVarExpression", "GlobalVarExpression"),
  ("zigllvm_Metadata_Item", "Item"),
  ("zigllvm_Metadata_Kind", "Kind"),
  ("zigllvm_Metadata_LexicalBlock", "LexicalBlock"),
  ("zigllvm_Metadata_LocalVar", "LocalVar"),
  ("zigllvm_Metadata_Location", "Location"),
  ("zigllvm_Metadata_Optional", "Optional"),
  ("zigllvm_Metadata_Optional_empty_tuple", "empty_tuple"),
  ("zigllvm_Metadata_Optional_none", "none"),
  ("zigllvm_Metadata_Optional_toString", "toString"),
  ("zigllvm_Metadata_Optional_toValue", "toValue"),
  ("zigllvm_Metadata_Optional_unwrap", "unwrap"),
  ("zigllvm_Metadata_Optional_wrap", "wrap"),
  ("zigllvm_Metadata_Parameter", "Parameter"),
  ("zigllvm_Metadata_String", "String"),
  ("zigllvm_Metadata_String_Optional", "Optional"),
  ("zigllvm_Metadata_String_Optional_toMetadata", "toMetadata"),
  ("zigllvm_Metadata_String_Optional_unwrap", "unwrap"),
  ("zigllvm_Metadata_String_Optional_wrap", "wrap"),
  ("zigllvm_Metadata_String_eql", "eql"),
  ("zigllvm_Metadata_String_hash", "hash"),
  ("zigllvm_Metadata_String_slice", "slice"),
  ("zigllvm_Metadata_String_toMetadata", "toMetadata"),
  ("zigllvm_Metadata_String_toOptional", "toOptional"),
  ("zigllvm_Metadata_Subprogram", "Subprogram"),
  ("zigllvm_Metadata_Subprogram_DISPFlags", "DISPFlags"),
  ("zigllvm_Metadata_Subprogram_DISPFlags_format", "format"),
  ("zigllvm_Metadata_Subprogram_Options", "Options"),
  ("zigllvm_Metadata_Subrange", "Subrange"),
  ("zigllvm_Metadata_SubroutineType", "SubroutineType"),
  ("zigllvm_Metadata_Tag", "Tag"),
  ("zigllvm_Metadata_Tag_isInline", "isInline"),
  ("zigllvm_Metadata_Tuple", "Tuple"),
  ("zigllvm_Metadata_empty_tuple", "empty_tuple"),
  ("zigllvm_Metadata_getSubprogram", "getSubprogram"),
  ("zigllvm_Metadata_isInline", "isInline"),
  ("zigllvm_Metadata_item", "item"),
  ("zigllvm_Metadata_tag", "tag"),
  ("zigllvm_Metadata_toOptional", "toOptional"),
  ("zigllvm_Metadata_toString", "toString"),
  ("zigllvm_Metadata_toValue", "toValue"),
  ("zigllvm_Metadata_unwrap", "unwrap")]

def llvmMetaTableOk : Bool :=
  llvmMetaWrappers.all (fun p => decide (llvmLookup p.1 llvmMetaWrappers = some p.2))

def llvmMetaOp (b : LlvmWrapState) (kind : Str) (ops : List Str) :
    LlvmWrapState × Str :=
  let id := b.metadata.length
  let text := [33] ++ decNat id ++ S " = !" ++ kind ++ [40] ++
    joinComma ops ++ [41]
  ({ b with metadata := b.metadata ++ [text] }, [33] ++ decNat id)

def llvmMetaDispatch (name : String) (b : LlvmWrapState) (ops : List Str) :
    Option (LlvmWrapState × Str) :=
  match llvmLookup name llvmMetaWrappers with
  | some kind => some (llvmMetaOp b (S kind) ops)
  | none => none

def llvmIndexOf (text : Str) : List Str → Nat → Option Nat
  | [], _ => none
  | x :: xs, start =>
      if x = text then some start else llvmIndexOf text xs (start + 1)

def llvmStrName (i : Nat) : Str := [64, 46, 115, 116, 114, 46] ++ decNat i

def llvmStringIntern (b : LlvmWrapState) (text : Str) : LlvmWrapState × Str :=
  match llvmIndexOf text b.strings 0 with
  | some i => (b, llvmStrName i)
  | none => ({ b with strings := b.strings ++ [text] },
      llvmStrName b.strings.length)

def llvmFirst (ops : List Str) (defaultValue : Str) : Str :=
  match ops with
  | [] => defaultValue
  | x :: _ => x

def llvmStringWrappers : List String := [
  "zigllvm_String_eql", "zigllvm_String_fmt", "zigllvm_String_fmtQ",
  "zigllvm_String_fmtRaw", "zigllvm_String_hash", "zigllvm_String_isAnon",
  "zigllvm_String_slice", "zigllvm_StrtabString_eql",
  "zigllvm_StrtabString_fmt", "zigllvm_StrtabString_hash",
  "zigllvm_StrtabString_isAnon", "zigllvm_StrtabString_slice"]

def llvmStringDispatch (name : String) (b : LlvmWrapState) (ops : List Str) :
    Option (LlvmWrapState × Str) :=
  if name ∈ llvmStringWrappers then
    some (llvmStringIntern b (llvmFirst ops []))
  else none

theorem llvmMetaWrappers_laws :
    llvmMetaWrappers.length = 62 ∧
    (llvmMetaWrappers.map Prod.fst).Nodup ∧
    llvmMetaTableOk = true ∧
    (∀ p ∈ llvmMetaWrappers,
      llvmLookup p.1 llvmMetaWrappers = some p.2) ∧
    (∀ p ∈ llvmMetaWrappers, ∀ b ops,
      llvmMetaDispatch p.1 b ops = some (llvmMetaOp b (S p.2) ops)) ∧
    ("zigllvm_Metadata_BasicType", "BasicType") ∈ llvmMetaWrappers ∧
    ("zigllvm_Metadata_DIFlags_format", "format") ∈ llvmMetaWrappers ∧
    ("zigllvm_Metadata_empty_tuple", "empty_tuple") ∈ llvmMetaWrappers ∧
    ("zigllvm_DebugLocation_Location", "Location") ∈ llvmMetaWrappers ∧
    ("zigllvm_Metadata_toString", "toString") ∈ llvmMetaWrappers := by
  have hOk : llvmMetaTableOk = true := by decide
  have hAll : ∀ p ∈ llvmMetaWrappers,
      decide (llvmLookup p.1 llvmMetaWrappers = some p.2) = true :=
    List.all_eq_true.mp hOk
  refine ⟨by decide, by decide, hOk, ?_, ?_, by decide, by decide, by decide,
    by decide, by decide⟩
  · intro p hp
    exact of_decide_eq_true (hAll p hp)
  · intro p hp b ops
    have hl := of_decide_eq_true (hAll p hp)
    unfold llvmMetaDispatch
    rw [hl]

theorem llvmMetaOp_laws (b : LlvmWrapState) (kind : Str) (ops : List Str) :
    (llvmMetaOp b kind ops).2 = [33] ++ decNat b.metadata.length ∧
    (llvmMetaOp b kind ops).1.metadata =
      b.metadata ++ [[33] ++ decNat b.metadata.length ++ S " = !" ++ kind ++
        [40] ++ joinComma ops ++ [41]] ∧
    (llvmMetaOp b kind ops).1.strings = b.strings ∧
    (llvmMetaOp b kind ops).1.metadata.length = b.metadata.length + 1 ∧
    (llvmMetaOp (llvmMetaOp b kind ops).1 (S "x") []).2 =
      [33] ++ decNat (b.metadata.length + 1) := by
  simp [llvmMetaOp]

theorem llvmMetaWrapper_examples :
    let b0 : LlvmWrapState := { metadata := [], strings := [] }
    llvmMetaDispatch "zigllvm_Metadata_BasicType" b0 [S "i32"] =
      some ({ metadata := [S "!0 = !BasicType(i32)"], strings := [] }, S "!0") ∧
    llvmMetaDispatch "zigllvm_Metadata_DIFlags_format" b0 [] =
      some ({ metadata := [S "!0 = !format()"], strings := [] }, S "!0") ∧
    llvmMetaDispatch "zigllvm_Metadata_empty_tuple" b0 [S "a", S "b"] =
      some ({ metadata := [S "!0 = !empty_tuple(a, b)"], strings := [] }, S "!0") ∧
    llvmMetaDispatch "zigllvm_DebugLocation_Location" b0 [S "7"] =
      some ({ metadata := [S "!0 = !Location(7)"], strings := [] }, S "!0") ∧
    let b1 : LlvmWrapState := { metadata := [S "m"], strings := [] }
    llvmMetaDispatch "zigllvm_Metadata_toString" b1 [S "x"] =
      some ({ metadata := [S "m", S "!1 = !toString(x)"], strings := [] }, S "!1") ∧
    llvmMetaDispatch "zigllvm_Metadata_notAWrapper" b0 [] = none := by
  decide

theorem llvmIndex_laws :
    (∀ (text : Str) (start : Nat), llvmIndexOf text [] start = none) ∧
    (∀ (text : Str) (xs : List Str) (start i : Nat),
      llvmIndexOf text xs start = some i →
      start ≤ i ∧ i < start + xs.length ∧ text ∈ xs) ∧
    (∀ (text : Str) (xs : List Str) (start : Nat),
      llvmIndexOf text xs start = none ↔ text ∉ xs) ∧
    (∀ (text : Str) (xs : List Str) (start i : Nat),
      llvmIndexOf text xs start = some i →
      llvmIndexOf text (xs ++ [text]) start = some i) ∧
    (∀ (text : Str) (xs : List Str) (start : Nat),
      llvmIndexOf text xs start = none →
      llvmIndexOf text (xs ++ [text]) start = some (start + xs.length)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro text start; rfl
  · intro text xs start i hi
    induction xs generalizing start with
    | nil => simp [llvmIndexOf] at hi
    | cons x xs ih =>
        unfold llvmIndexOf at hi
        by_cases h : x = text
        · rw [ite_eq_left h] at hi
          simp only [Option.some.injEq] at hi
          subst i
          refine ⟨Nat.le_refl _, by simp, ?_⟩
          simp [h]
        · rw [ite_eq_right h] at hi
          have hspec := ih (start + 1) hi
          refine ⟨by omega, ?_, ?_⟩
          · have hlt := hspec.2.1
            simp only [List.length_cons]
            omega
          · exact List.mem_cons.mpr (Or.inr hspec.2.2)
  · intro text xs start
    induction xs generalizing start with
    | nil => simp [llvmIndexOf]
    | cons x xs ih =>
        unfold llvmIndexOf
        by_cases h : x = text
        · rw [ite_eq_left h]
          simp [h]
        · rw [ite_eq_right h, ih (start + 1)]
          have htx : text ≠ x := fun h' => h h'.symm
          simp [List.mem_cons, htx]
  · intro text xs start i hi
    induction xs generalizing start with
    | nil => simp [llvmIndexOf] at hi
    | cons x xs ih =>
        unfold llvmIndexOf at hi
        by_cases h : x = text
        · rw [ite_eq_left h] at hi
          simp only [Option.some.injEq] at hi
          subst i
          change (if x = text then some start else
            llvmIndexOf text (xs ++ [text]) (start + 1)) = some start
          rw [ite_eq_left h]
        · rw [ite_eq_right h] at hi
          change (if x = text then some start else
            llvmIndexOf text (xs ++ [text]) (start + 1)) = some i
          rw [ite_eq_right h]
          exact ih (start + 1) hi
  · intro text xs start hnone
    induction xs generalizing start with
    | nil =>
        simp [llvmIndexOf]
    | cons x xs ih =>
        unfold llvmIndexOf at hnone
        by_cases h : x = text
        · rw [ite_eq_left h] at hnone
          simp at hnone
        · rw [ite_eq_right h] at hnone
          change (if x = text then some start else
            llvmIndexOf text (xs ++ [text]) (start + 1)) =
            some (start + (x :: xs).length)
          rw [ite_eq_right h]
          have ih' := ih (start + 1) hnone
          rw [ih']
          congr 1
          simp
          omega

theorem llvmStringIntern_laws (b : LlvmWrapState) (text : Str) :
    (∀ i : Nat, llvmIndexOf text b.strings 0 = some i →
      llvmStringIntern b text = (b, llvmStrName i) ∧
      i < b.strings.length ∧ text ∈ b.strings) ∧
    (llvmIndexOf text b.strings 0 = none →
      llvmStringIntern b text =
        ({ b with strings := b.strings ++ [text] },
          llvmStrName b.strings.length) ∧
      (llvmStringIntern b text).1.strings = b.strings ++ [text] ∧
      (llvmStringIntern b text).2 = llvmStrName b.strings.length) ∧
    (llvmStringIntern (llvmStringIntern b text).1 text).1 =
      (llvmStringIntern b text).1 ∧
    (llvmStringIntern (llvmStringIntern b text).1 text).2 =
      (llvmStringIntern b text).2 ∧
    ((llvmStringIntern b text).1.strings.length = b.strings.length ∨
      (llvmStringIntern b text).1.strings.length =
        b.strings.length + 1) := by
  have hSomeSpec : ∀ (text : Str) (xs : List Str) (start i : Nat),
      llvmIndexOf text xs start = some i →
      start ≤ i ∧ i < start + xs.length ∧ text ∈ xs :=
    (llvmIndex_laws).2.1
  have hMissAppend : ∀ (text : Str) (xs : List Str) (start : Nat),
      llvmIndexOf text xs start = none →
      llvmIndexOf text (xs ++ [text]) start = some (start + xs.length) :=
    (llvmIndex_laws).2.2.2.2
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro i hi
    have hspec := hSomeSpec text b.strings 0 i hi
    have hres : llvmStringIntern b text = (b, llvmStrName i) := by
      unfold llvmStringIntern
      rw [hi]
    refine ⟨hres, by omega, hspec.2.2⟩
  · intro hnone
    have hres : llvmStringIntern b text =
        ({ b with strings := b.strings ++ [text] },
          llvmStrName b.strings.length) := by
      unfold llvmStringIntern
      rw [hnone]
    exact ⟨hres, by rw [hres], by rw [hres]⟩
  · cases h : llvmIndexOf text b.strings 0 with
    | some i =>
        have hres : llvmStringIntern b text = (b, llvmStrName i) := by
          unfold llvmStringIntern
          rw [h]
        simp [llvmStringIntern, h]
    | none =>
        have hres : llvmStringIntern b text =
            ({ b with strings := b.strings ++ [text] },
              llvmStrName b.strings.length) := by
          unfold llvmStringIntern
          rw [h]
        have hnext := hMissAppend text b.strings 0 h
        have hnext' : llvmIndexOf text (b.strings ++ [text]) 0 =
            some b.strings.length := by simpa using hnext
        rw [hres]
        simp [llvmStringIntern, hnext']
  · cases h : llvmIndexOf text b.strings 0 with
    | some i =>
        have hres : llvmStringIntern b text = (b, llvmStrName i) := by
          unfold llvmStringIntern
          rw [h]
        simp [llvmStringIntern, h]
    | none =>
        have hres : llvmStringIntern b text =
            ({ b with strings := b.strings ++ [text] },
              llvmStrName b.strings.length) := by
          unfold llvmStringIntern
          rw [h]
        have hnext := hMissAppend text b.strings 0 h
        have hnext' : llvmIndexOf text (b.strings ++ [text]) 0 =
            some b.strings.length := by simpa using hnext
        rw [hres]
        simp [llvmStringIntern, hnext']
  · cases h : llvmIndexOf text b.strings 0 with
    | some i =>
        have hres : llvmStringIntern b text = (b, llvmStrName i) := by
          unfold llvmStringIntern
          rw [h]
        rw [hres]
        exact Or.inl rfl
    | none =>
        have hres : llvmStringIntern b text =
            ({ b with strings := b.strings ++ [text] },
              llvmStrName b.strings.length) := by
          unfold llvmStringIntern
          rw [h]
        rw [hres]
        exact Or.inr (by simp)

theorem llvmStringWrappers_laws :
    llvmStringWrappers.length = 12 ∧
    llvmStringWrappers.Nodup ∧
    (∀ name ∈ llvmStringWrappers, ∀ b ops,
      llvmStringDispatch name b ops =
        some (llvmStringIntern b (llvmFirst ops []))) ∧
    ("zigllvm_String_fmtQ" ∈ llvmStringWrappers) ∧
    ("zigllvm_StrtabString_slice" ∈ llvmStringWrappers) ∧
    (∀ (d : Str) (ops : List Str),
      llvmFirst [] d = d ∧ llvmFirst (S "x" :: ops) d = S "x") := by
  refine ⟨by decide, by decide, ?_, by decide, by decide, ?_⟩
  · intro name hname b ops
    unfold llvmStringDispatch
    rw [ite_eq_left hname]
  · intro d ops
    exact ⟨rfl, rfl⟩

theorem llvmStringWrapper_examples :
    let b0 : LlvmWrapState := { metadata := [], strings := [] }
    let b1 : LlvmWrapState := { metadata := [], strings := [S "a"] }
    llvmStringDispatch "zigllvm_String_fmt" b1 [S "b"] =
      some ({ metadata := [], strings := [S "a", S "b"] }, S "@.str.1") ∧
    llvmStringDispatch "zigllvm_String_eql" b0 [S "x"] =
      some ({ metadata := [], strings := [S "x"] }, S "@.str.0") ∧
    llvmStringDispatch "zigllvm_String_hash" b1 [S "a"] =
      some (b1, S "@.str.0") ∧
    llvmStringDispatch "zigllvm_StrtabString_fmt" b1 [] =
      some ({ metadata := [], strings := [S "a", S ""] }, S "@.str.1") ∧
    llvmStringDispatch "zigllvm_StrtabString_slice" b0 [S "y", S "z"] =
      some ({ metadata := [], strings := [S "y"] }, S "@.str.0") ∧
    llvmStringDispatch "zigllvm_String_missing" b0 [S "q"] = none ∧
    llvmStrName 0 = S "@.str.0" ∧
    llvmStrName 12 = S "@.str.12" := by
  decide


/-! ## zigdebug2.x — stack machine run/reset, DWARF expression, PDB inlinees -/

structure DbgStack where
  stack : List Int
  operands : List Int
  pos : Nat
  deriving DecidableEq, Repr

def dbgStackInit (operands : List Int) : DbgStack :=
  { stack := [], operands := operands, pos := 0 }

def dbgStackReset (m : DbgStack) : DbgStack :=
  { stack := [], operands := m.operands, pos := m.pos }

def dbgStackDeinit (_m : DbgStack) : DbgStack :=
  { stack := [], operands := [], pos := 0 }

def dbgUpdateLast (l : List Int) (f : Int → Int) : List Int :=
  match l.reverse with
  | [] => []
  | x :: xs => xs.reverse ++ [f x]

def dbgAddTopTwo : List Int → List Int
  | l =>
      match l.reverse with
      | [] => l
      | [_] => l
      | b :: a :: rest => rest.reverse ++ [a + b]

def dbgStep (m : DbgStack) (opcode : Int) (operand : Int) : DbgStack :=
  let s1 := if opcode = 3 then m.stack ++ [operand] else m.stack
  let s2 := if opcode = 0x30 ∨ opcode = 0x90 then s1 ++ [operand] else s1
  let s3 := if opcode = 0x17 then
      (if s2.length > 0 then dbgUpdateLast s2 (fun top => top + operand) else s2)
    else s2
  let s4 := if opcode = 0x1c then
      (if s3.length > 0 then dbgUpdateLast s3 (fun top => if top < 0 then 0 else top) else s3)
    else s3
  let s5 := if opcode = 0x13 then
      (if s4.length ≥ 2 then dbgAddTopTwo s4 else s4)
    else s4
  { stack := s5, operands := m.operands, pos := m.pos }

def dbgRunAux (st : DbgStack) : List Int → DbgStack
  | [] => st
  | op :: rest =>
      let operand := if st.pos < st.operands.length then st.operands.getD st.pos 0 else 0
      let st1 := if st.pos < st.operands.length then { st with pos := st.pos + 1 } else st
      dbgRunAux (dbgStep st1 op operand) rest

def dbgRun (machine : DbgStack) (opcodes operands : List Int) : DbgStack :=
  dbgRunAux (dbgStackReset { stack := machine.stack, operands := operands, pos := 0 })
    opcodes

def dbgDwarfExpression (ops operands : List Int) : DbgStack :=
  dbgRun { stack := [], operands := [], pos := 0 } ops operands

theorem dbgStackMachine_state_laws (operands : List Int) (m : DbgStack) :
    dbgStackInit operands =
      ({ stack := [], operands := operands, pos := 0 } : DbgStack) ∧
    dbgStackReset m =
      ({ stack := [], operands := m.operands, pos := m.pos } : DbgStack) ∧
    dbgStackDeinit m =
      ({ stack := [], operands := [], pos := 0 } : DbgStack) ∧
    dbgStackReset (dbgStackReset m) = dbgStackReset m ∧
    dbgStackReset (dbgStackInit operands) = dbgStackInit operands ∧
    dbgStackDeinit (dbgStackReset m) =
      ({ stack := [], operands := [], pos := 0 } : DbgStack) ∧
    (∀ (op : Int) (operand : Int),
      (dbgStep m op operand).operands = m.operands ∧
      (dbgStep m op operand).pos = m.pos) ∧
    dbgStackInit [7] = ({ stack := [], operands := [7], pos := 0 } : DbgStack) ∧
    dbgStackDeinit m = dbgStackDeinit (dbgStackInit operands) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, ?_, rfl, rfl⟩
  intro op operand
  simp [dbgStep]

theorem dbgStackMachine_run_laws (m : DbgStack) (opcodes operands : List Int) :
    (∀ (st : DbgStack) (ops : List Int),
      (dbgRunAux st ops).operands = st.operands) ∧
    (∀ (st : DbgStack) (ops : List Int),
      st.pos ≤ st.operands.length →
      (dbgRunAux st ops).pos =
        Nat.min (st.pos + ops.length) st.operands.length) ∧
    dbgRun m [] operands =
      ({ stack := [], operands := operands, pos := 0 } : DbgStack) ∧
    (dbgRun m opcodes operands).operands = operands ∧
    (dbgRun m opcodes operands).pos =
      Nat.min opcodes.length operands.length ∧
    (dbgRun (dbgStackReset m) opcodes operands).pos =
      (dbgRun m opcodes operands).pos ∧
    (dbgRunAux { stack := [], operands := operands, pos := 0 } []) =
      ({ stack := [], operands := operands, pos := 0 } : DbgStack) := by
  have stepOps : ∀ (st : DbgStack) (op : Int) (operand : Int),
      (dbgStep st op operand).operands = st.operands := by
    intro st op operand
    simp [dbgStep]
  have stepPos : ∀ (st : DbgStack) (op : Int) (operand : Int),
      (dbgStep st op operand).pos = st.pos := by
    intro st op operand
    simp [dbgStep]
  have hOps : ∀ (st : DbgStack) (ops : List Int),
      (dbgRunAux st ops).operands = st.operands := by
    intro st ops
    induction ops generalizing st with
    | nil => rfl
    | cons op rest ih =>
        unfold dbgRunAux
        dsimp only
        rw [ih (dbgStep (if st.pos < st.operands.length then
            { st with pos := st.pos + 1 } else st) op
          (if st.pos < st.operands.length then st.operands.getD st.pos 0 else 0))]
        rw [stepOps]
        by_cases h : st.pos < st.operands.length
        · simp [h]
        · simp [h]
  have hPos : ∀ (st : DbgStack) (ops : List Int),
      st.pos ≤ st.operands.length →
      (dbgRunAux st ops).pos =
        Nat.min (st.pos + ops.length) st.operands.length := by
    intro st ops
    induction ops generalizing st with
    | nil =>
        intro hle
        unfold dbgRunAux
        exact (Nat.min_eq_left hle).symm
    | cons op rest ih =>
        intro hle
        unfold dbgRunAux
        dsimp only
        by_cases hlt : st.pos < st.operands.length
        · rw [ite_eq_left hlt, ite_eq_left hlt]
          let st1 : DbgStack := { st with pos := st.pos + 1 }
          have hle1 : st1.pos ≤ st1.operands.length := by
            simp [st1]; omega
          have hstepLe : (dbgStep st1 op (st.operands.getD st.pos 0)).pos ≤
              (dbgStep st1 op (st.operands.getD st.pos 0)).operands.length := by
            rw [stepPos, stepOps]; exact hle1
          have ih' := ih (dbgStep st1 op (st.operands.getD st.pos 0)) hstepLe
          rw [ih']
          rw [stepPos, stepOps]
          simp only [st1, List.length_cons]
          congr 1
          omega
        · rw [ite_eq_right hlt, ite_eq_right hlt]
          have hstepLe : (dbgStep st op 0).pos ≤
              (dbgStep st op 0).operands.length := by
            rw [stepPos, stepOps]; exact hle
          have ih' := ih (dbgStep st op 0) hstepLe
          rw [ih']
          rw [stepPos, stepOps]
          simp only [List.length_cons]
          have hpos_eq : st.pos = st.operands.length := by omega
          rw [hpos_eq]
          have hmin1 : (st.operands.length + rest.length).min st.operands.length =
              st.operands.length := Nat.min_eq_right (Nat.le_add_right _ _)
          have hmin2 :
              (st.operands.length + (rest.length + 1)).min st.operands.length =
              st.operands.length := Nat.min_eq_right (Nat.le_add_right _ _)
          rw [hmin1, hmin2]
  refine ⟨hOps, hPos, ?_, ?_, ?_, ?_, ?_⟩
  · simp [dbgRun, dbgStackReset, dbgRunAux]
  · unfold dbgRun
    simp [hOps, dbgStackReset]
  · unfold dbgRun
    have h := hPos (dbgStackReset { stack := m.stack, operands := operands, pos := 0 })
      opcodes (by simp [dbgStackReset])
    rw [h]
    simp [dbgStackReset]
  · unfold dbgRun
    simp [dbgStackReset]
  · rfl

theorem dbgStackMachine_examples :
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [] [7, 8] =
      ({ stack := [], operands := [7, 8], pos := 0 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [3] [7] =
      ({ stack := [7], operands := [7], pos := 1 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [3, 0x17] [7, 5] =
      ({ stack := [12], operands := [7, 5], pos := 2 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [0x17] [5] =
      ({ stack := [], operands := [5], pos := 1 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [3, 0x1c] [-3] =
      ({ stack := [0], operands := [-3], pos := 1 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [0x13] [9] =
      ({ stack := [], operands := [9], pos := 1 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [3, 3] [1, 2] =
      ({ stack := [1, 2], operands := [1, 2], pos := 2 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [3, 3, 0x13] [2, 3] =
      ({ stack := [5], operands := [2, 3], pos := 2 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [0x90] [4] =
      ({ stack := [4], operands := [4], pos := 1 } : DbgStack) ∧
    dbgRun ({ stack := [], operands := [], pos := 0 } : DbgStack) [3, 0x17] [7] =
      ({ stack := [7], operands := [7], pos := 1 } : DbgStack) ∧
    dbgDwarfExpression [3, 0x17] [7, 5] =
      ({ stack := [12], operands := [7, 5], pos := 2 } : DbgStack) ∧
    dbgDwarfExpression [] [1, 2] =
      ({ stack := [], operands := [1, 2], pos := 0 } : DbgStack) := by
  decide

theorem dbgDwarfExpression_laws (ops operands : List Int) :
    dbgDwarfExpression ops operands =
      dbgRun { stack := [], operands := [], pos := 0 } ops operands ∧
    (dbgDwarfExpression ops operands).operands = operands ∧
    (dbgDwarfExpression ops operands).pos =
      Nat.min ops.length operands.length ∧
    dbgDwarfExpression [] operands =
      ({ stack := [], operands := operands, pos := 0 } : DbgStack) ∧
    dbgDwarfExpression [3] [] = ({ stack := [0], operands := [], pos := 0 } : DbgStack) := by
  have hrun := dbgStackMachine_run_laws
    ({ stack := [], operands := [], pos := 0 } : DbgStack) ops operands
  refine ⟨rfl, ?_, ?_, ?_, by decide⟩
  · unfold dbgDwarfExpression
    exact hrun.2.2.2.1
  · unfold dbgDwarfExpression
    exact hrun.2.2.2.2.1
  · unfold dbgDwarfExpression
    simp [dbgRun, dbgStackReset, dbgRunAux]

structure DbgInlineSite where
  name : Str
  file : Str
  line : Int
  deriving DecidableEq, Repr

structure DbgBinaryAnnotation where
  offset : Int
  kind : Int
  data : List Int
  deriving DecidableEq, Repr

def dbgGetInlinees (items : List DbgInlineSite) : List DbgInlineSite := items

def dbgGetInlineeSourceLines (items : List DbgInlineSite) : List Int :=
  items.map (fun site => site.line)

def dbgGetBinaryAnnotations (items : List DbgBinaryAnnotation) :
    List DbgBinaryAnnotation := items

theorem dbgPdbInlineeHelpers_laws (sites : List DbgInlineSite)
    (anns : List DbgBinaryAnnotation) (z : Int) :
    dbgGetInlinees sites = sites ∧
    dbgGetBinaryAnnotations anns = anns ∧
    (dbgGetInlineeSourceLines sites).length = sites.length ∧
    (z ∈ dbgGetInlineeSourceLines sites ↔
      ∃ site ∈ sites, site.line = z) ∧
    dbgGetInlineeSourceLines [] = [] ∧
    dbgGetInlineeSourceLines
        [{ name := S "f", file := S "a", line := 12 },
          { name := S "g", file := S "a", line := 15 }] = [12, 15] := by
  refine ⟨rfl, rfl, ?_, ?_, rfl, by decide⟩
  · simp [dbgGetInlineeSourceLines]
  · constructor
    · intro hz
      rcases List.mem_map.mp hz with ⟨site, hsite, hline⟩
      exact ⟨site, hsite, hline⟩
    · rintro ⟨site, hsite, hline⟩
      exact List.mem_map.mpr ⟨site, hsite, hline⟩


/-! ## zigtarget.x — semver range wrappers, CPU model parse, address spaces -/

structure ZtSemVer where
  major : Int
  minor : Int
  patch : Int
  deriving DecidableEq, Repr

def ztAllDigits : Str → Bool
  | [] => true
  | c :: cs => decide (48 ≤ c ∧ c ≤ 57) && ztAllDigits cs

def ztParseUintAux (acc : Nat) : Str → Option Nat
  | [] => some acc
  | c :: cs =>
      if c < 48 ∨ 57 < c then none
      else ztParseUintAux (acc * 10 + (c - 48)) cs

def ztParseUintStrict (s : Str) : Int :=
  if s = [] then -1
  else
    match ztParseUintAux 0 s with
    | some n => Int.ofNat n
    | none => -1

def ztParseSemver (text : Str) : ZtSemVer :=
  match splitOnChar 46 text with
  | p0 :: rest =>
      let major := ztParseUintStrict p0
      let minor := match rest with
        | p1 :: _ => ztParseUintStrict p1
        | [] => 0
      let patch := match rest with
        | _ :: p2 :: _ => ztParseUintStrict p2
        | _ => 0
      { major := major, minor := minor, patch := patch }
  | [] => { major := 0, minor := 0, patch := 0 }

def ztCmpInt (a b : Int) : Int :=
  if a < b then -1 else if b < a then 1 else 0

def ztSemverCompare (a b : ZtSemVer) : Int :=
  let c1 := ztCmpInt a.major b.major
  if c1 = 0 then
    let c2 := ztCmpInt a.minor b.minor
    if c2 = 0 then ztCmpInt a.patch b.patch else c2
  else c1

def ztVersionCompareLess (first second : Str) : Bool :=
  decide (ztSemverCompare (ztParseSemver first) (ztParseSemver second) < 0)

def ztRangeIncludesVersion (minimum maximum : Str) (hasMin hasMax : Bool)
    (version : Str) : Bool :=
  !(hasMin && ztVersionCompareLess version minimum) &&
    !(hasMax && ztVersionCompareLess maximum version)

def ztRangeIsAtLeast (minimum : Str) (hasMin : Bool) (version : Str) : Bool :=
  !hasMin || !ztVersionCompareLess version minimum

def ztOsIsAtLeast (_os : Str) (version minimum : Str) : Bool :=
  !ztVersionCompareLess version minimum

def ztLinuxVersionRangeIncludes (minimum maximum version : Str) : Bool :=
  ztRangeIncludesVersion minimum maximum (decide (minimum ≠ []))
    (decide (maximum ≠ [])) version

def ztLinuxVersionRangeIsAtLeast (minimum version : Str) : Bool :=
  !ztVersionCompareLess version minimum

def ztHurdVersionRangeIncludes (minimum maximum version : Str) : Bool :=
  ztRangeIncludesVersion minimum maximum (decide (minimum ≠ []))
    (decide (maximum ≠ [])) version

def ztHurdVersionRangeIsAtLeast (minimum version : Str) : Bool :=
  !ztVersionCompareLess version minimum

def ztOsTagGnuLibcVersion (version : Str) : ZtSemVer :=
  ztParseSemver version

structure ZtCpuModel where
  arch : Str
  name : Str
  features : List Str
  deriving DecidableEq, Repr

def ztArchParseCpuModel (arch name : Str) : ZtCpuModel :=
  { arch := arch, name := name, features := [] }

def ztX86SpaceArchs : List Str := [S "x86", S "x86_16", S "x86_64"]
def ztAvrFlashSpaces : List Str :=
  [S "flash", S "flash1", S "flash2", S "flash3", S "flash4", S "flash5"]
def ztPropellerSpaces : List Str := [S "cog", S "hub", S "lut"]

def ztGenericSpaces : List Str :=
  [S "generic", S "global", S "constant", S "local", S "shared"]
def ztSignalSpaces : List Str := [S "fs", S "gs", S "ss"]

def ztSpaceIn (space : Str) : List Str → Bool
  | [] => false
  | x :: xs => (space == x) || ztSpaceIn space xs

def ztSupportsAddressSpace (arch space : Str) : Bool :=
  if ztSpaceIn space ztGenericSpaces then true
  else if ztSpaceIn space ztSignalSpaces then
    ztSpaceIn arch ztX86SpaceArchs
  else if space == S "far" then arch == S "x86_16"
  else if ztSpaceIn space ztAvrFlashSpaces then arch == S "avr"
  else if ztSpaceIn space ztPropellerSpaces then arch == S "propeller"
  else false

theorem targetParseSemver_laws :
    (∀ (s : Str) (acc : Nat),
      ztParseUintAux acc s = none ↔ ztAllDigits s = false) ∧
    (∀ s : Str, s ≠ [] → ztAllDigits s = true → 0 ≤ ztParseUintStrict s) ∧
    (∀ s : Str, ztParseUintStrict s = -1 ↔
      s = [] ∨ ztAllDigits s = false) ∧
    ztParseUintStrict [] = -1 ∧
    ztParseUintStrict (S "123") = 123 ∧
    ztParseUintStrict (S "007") = 7 ∧
    ztParseUintStrict (S "0") = 0 ∧
    ztParseUintStrict (S "1a2b3") = -1 ∧
    ztParseUintStrict (S "-5") = -1 ∧
    ztParseUintStrict (S "+5") = -1 ∧
    ztParseSemver (S "1.2.3") = { major := 1, minor := 2, patch := 3 } ∧
    ztParseSemver (S "1.2") = { major := 1, minor := 2, patch := 0 } ∧
    ztParseSemver (S "1") = { major := 1, minor := 0, patch := 0 } ∧
    ztParseSemver [] = { major := -1, minor := 0, patch := 0 } ∧
    ztParseSemver (S "1a.02.x9") = { major := -1, minor := 2, patch := -1 } := by
  have auxNone : ∀ (s : Str) (acc : Nat),
      ztParseUintAux acc s = none ↔ ztAllDigits s = false := by
    intro s
    induction s with
    | nil => intro acc; simp [ztParseUintAux, ztAllDigits]
    | cons c cs ih =>
        intro acc
        unfold ztParseUintAux ztAllDigits
        by_cases h : c < 48 ∨ 57 < c
        · rw [ite_eq_left h]
          have hfalse : decide (48 ≤ c ∧ c ≤ 57) = false := by
            have : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
            exact decide_eq_false this
          simp [hfalse]
        · rw [ite_eq_right h]
          have htrue : decide (48 ≤ c ∧ c ≤ 57) = true := by
            have : 48 ≤ c ∧ c ≤ 57 := by omega
            exact decide_eq_true this
          rw [ih (acc * 10 + (c - 48))]
          simp [htrue]
  have strictNeg : ∀ s : Str, ztParseUintStrict s = -1 ↔
      s = [] ∨ ztAllDigits s = false := by
    intro s
    unfold ztParseUintStrict
    by_cases hs : s = []
    · rw [ite_eq_left hs]
      simp [hs]
    · rw [ite_eq_right hs]
      have haux := auxNone s 0
      cases h : ztParseUintAux 0 s with
      | some n =>
          have hdig : ztAllDigits s = true := by
            have : ¬ ztParseUintAux 0 s = none := by rw [h]; simp
            have hnot : ¬ ztAllDigits s = false := by
              intro hf; exact this ((auxNone s 0).mpr hf)
            cases hd : ztAllDigits s <;> simp_all
          have hnonneg : 0 ≤ Int.ofNat n := Int.natCast_nonneg n
          constructor
          · intro heq
            have hne : Int.ofNat n ≠ (-1 : Int) := by omega
            exact absurd heq hne
          · intro hrhs
            rcases hrhs with hnil | hfalse
            · exact absurd hnil hs
            · rw [hdig] at hfalse; simp at hfalse
      | none =>
          have hfalse : ztAllDigits s = false := (auxNone s 0).mp h
          constructor
          · intro _; exact Or.inr hfalse
          · intro _; rfl
  refine ⟨auxNone, ?_, strictNeg, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  intro s hs hdig
  unfold ztParseUintStrict
  rw [ite_eq_right hs]
  cases h : ztParseUintAux 0 s with
  | some n => exact Int.natCast_nonneg n
  | none =>
      have hfalse := (auxNone s 0).mp h
      rw [hdig] at hfalse
      simp at hfalse

theorem targetSemverCompare_laws :
    (∀ a : ZtSemVer, ztSemverCompare a a = 0) ∧
    (∀ a b : ZtSemVer, ztSemverCompare a b = - ztSemverCompare b a) ∧
    (∀ a b : ZtSemVer,
      -1 ≤ ztSemverCompare a b ∧ ztSemverCompare a b ≤ 1) ∧
    (∀ a b : ZtSemVer, ztSemverCompare a b = 0 ↔ a = b) ∧
    ztSemverCompare { major := 1, minor := 2, patch := 3 }
      { major := 1, minor := 2, patch := 4 } = -1 ∧
    ztSemverCompare { major := 2, minor := 0, patch := 0 }
      { major := 1, minor := 9, patch := 9 } = 1 ∧
    ztSemverCompare { major := 1, minor := 3, patch := 0 }
      { major := 1, minor := 2, patch := 9 } = 1 ∧
    ztSemverCompare { major := 1, minor := 2, patch := 3 }
      { major := 1, minor := 2, patch := 3 } = 0 := by
  have cmpZero : ∀ a b : Int, ztCmpInt a b = 0 ↔ a = b := by
    intro a b
    unfold ztCmpInt
    by_cases h1 : a < b
    · rw [ite_eq_left h1]
      constructor
      · intro h; omega
      · intro h; omega
    · rw [ite_eq_right h1]
      by_cases h2 : b < a
      · rw [ite_eq_left h2]
        constructor
        · intro h; omega
        · intro h; omega
      · rw [ite_eq_right h2]
        have heq : a = b := by omega
        simp [heq]
  have cmpSelf : ∀ a : Int, ztCmpInt a a = 0 := by
    intro a
    unfold ztCmpInt
    rw [ite_eq_right (by omega : ¬ a < a)]
    rw [ite_eq_right (by omega : ¬ a < a)]
  have cmpAnti : ∀ a b : Int, ztCmpInt a b = - ztCmpInt b a := by
    intro a b
    by_cases hab : a = b
    · subst hab
      simp [ztCmpInt]
    · by_cases hlt : a < b
      · have hgt : ¬ b < a := by omega
        simp [ztCmpInt, hlt, hgt]
      · have hgt : b < a := by omega
        simp [ztCmpInt, hlt, hgt]
  have cmpRange : ∀ a b : Int,
      -1 ≤ ztCmpInt a b ∧ ztCmpInt a b ≤ 1 := by
    intro a b
    unfold ztCmpInt
    by_cases h1 : a < b
    · rw [ite_eq_left h1]; simp
    · rw [ite_eq_right h1]
      by_cases h2 : b < a
      · rw [ite_eq_left h2]; simp
      · rw [ite_eq_right h2]; simp
  have semSelf : ∀ a : ZtSemVer, ztSemverCompare a a = 0 := by
    intro a
    unfold ztSemverCompare
    rw [cmpSelf, ite_eq_left rfl]
    rw [cmpSelf, ite_eq_left rfl]
    exact cmpSelf _
  refine ⟨semSelf, ?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro a b
    unfold ztSemverCompare
    have h1 := cmpAnti a.major b.major
    have h2 := cmpAnti a.minor b.minor
    have h3 := cmpAnti a.patch b.patch
    by_cases hm : ztCmpInt a.major b.major = 0
    · have hm' : ztCmpInt b.major a.major = 0 := by omega
      rw [ite_eq_left hm, ite_eq_left hm']
      by_cases hn : ztCmpInt a.minor b.minor = 0
      · have hn' : ztCmpInt b.minor a.minor = 0 := by omega
        rw [ite_eq_left hn, ite_eq_left hn']
        rw [h3]
      · have hn' : ¬ ztCmpInt b.minor a.minor = 0 := by
          intro hb0; apply hn; omega
        rw [ite_eq_right hn, ite_eq_right hn']
        rw [h2]
    · have hm' : ¬ ztCmpInt b.major a.major = 0 := by
        intro hb0; apply hm; omega
      rw [ite_eq_right hm, ite_eq_right hm']
      rw [h1]
  · intro a b
    unfold ztSemverCompare
    have r1 := cmpRange a.major b.major
    have r2 := cmpRange a.minor b.minor
    have r3 := cmpRange a.patch b.patch
    by_cases hm : ztCmpInt a.major b.major = 0
    · rw [ite_eq_left hm]
      by_cases hn : ztCmpInt a.minor b.minor = 0
      · rw [ite_eq_left hn]; exact r3
      · rw [ite_eq_right hn]; exact r2
    · rw [ite_eq_right hm]; exact r1
  · intro a b
    unfold ztSemverCompare
    constructor
    · intro hzero
      have hm : ztCmpInt a.major b.major = 0 := by
        by_cases hm : ztCmpInt a.major b.major = 0
        · exact hm
        · rw [ite_eq_right hm] at hzero
          have r1 := cmpRange a.major b.major
          omega
      rw [ite_eq_left hm] at hzero
      have hn : ztCmpInt a.minor b.minor = 0 := by
        by_cases hn : ztCmpInt a.minor b.minor = 0
        · exact hn
        · rw [ite_eq_right hn] at hzero
          have r2 := cmpRange a.minor b.minor
          omega
      rw [ite_eq_left hn] at hzero
      have hp : ztCmpInt a.patch b.patch = 0 := hzero
      have h1 := (cmpZero a.major b.major).mp hm
      have h2 := (cmpZero a.minor b.minor).mp hn
      have h3 := (cmpZero a.patch b.patch).mp hp
      cases a with
      | mk ma mi pa =>
          cases b with
          | mk mb mib pb =>
              dsimp only at h1 h2 h3
              rw [h1, h2, h3]
    · intro heq
      subst heq
      exact semSelf a

theorem targetVersionWrappers_laws :
    (∀ s : Str, ztVersionCompareLess s s = false) ∧
    (∀ (minV maxV v : Str) (hasMin hasMax : Bool),
      ztRangeIncludesVersion minV maxV hasMin hasMax v = true ↔
        (hasMin = false ∨ ztVersionCompareLess v minV = false) ∧
        (hasMax = false ∨ ztVersionCompareLess maxV v = false)) ∧
    (∀ (minV : Str) (hasMin : Bool) (v : Str),
      ztRangeIsAtLeast minV hasMin v = true ↔
        hasMin = false ∨ ztVersionCompareLess v minV = false) ∧
    (∀ (os v minV : Str),
      ztOsIsAtLeast os v minV = !ztVersionCompareLess v minV) ∧
    (∀ (minV maxV v : Str),
      ztLinuxVersionRangeIncludes minV maxV v =
        ztRangeIncludesVersion minV maxV (decide (minV ≠ []))
          (decide (maxV ≠ [])) v) ∧
    (∀ (minV maxV v : Str),
      ztHurdVersionRangeIncludes minV maxV v =
        ztRangeIncludesVersion minV maxV (decide (minV ≠ []))
          (decide (maxV ≠ [])) v) ∧
    (∀ (minV v : Str),
      ztLinuxVersionRangeIsAtLeast minV v =
        ztOsIsAtLeast (S "linux") v minV) ∧
    (∀ (minV v : Str),
      ztHurdVersionRangeIsAtLeast minV v =
        ztOsIsAtLeast (S "hurd") v minV) ∧
    (∀ v : Str, ztOsTagGnuLibcVersion v = ztParseSemver v) ∧
    ztVersionCompareLess (S "1.2.3") (S "1.2.4") = true ∧
    ztVersionCompareLess (S "2.0.0") (S "1.9.9") = false ∧
    ztVersionCompareLess (S "1.2.3") (S "1.2.3") = false ∧
    ztRangeIncludesVersion (S "1.0.0") (S "2.0.0") true true (S "1.5.0") = true ∧
    ztRangeIncludesVersion (S "1.0.0") (S "2.0.0") true true (S "0.9.0") = false ∧
    ztRangeIncludesVersion (S "1.0.0") (S "2.0.0") true true (S "2.1.0") = false ∧
    ztRangeIsAtLeast (S "2.0") true (S "1.9") = false ∧
    ztRangeIsAtLeast (S "2.0") false (S "0.1") = true ∧
    ztOsIsAtLeast (S "linux") (S "5.10") (S "5.4") = true ∧
    ztLinuxVersionRangeIncludes (S "1.0") [] (S "1.5") = true ∧
    ztHurdVersionRangeIncludes [] (S "2.0") (S "2.1") = false := by
  have lessIrrefl : ∀ s : Str, ztVersionCompareLess s s = false := by
    intro s
    unfold ztVersionCompareLess
    have hself := (targetSemverCompare_laws).1 (ztParseSemver s)
    rw [hself]
    decide
  refine ⟨lessIrrefl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro minV maxV v hasMin hasMax
    unfold ztRangeIncludesVersion
    cases hasMin <;> cases hasMax <;>
      cases h1 : ztVersionCompareLess v minV <;>
      cases h2 : ztVersionCompareLess maxV v <;>
      simp
  · intro minV hasMin v
    unfold ztRangeIsAtLeast
    cases hasMin <;> cases h : ztVersionCompareLess v minV <;> simp
  · intro os v minV; rfl
  · intro minV maxV v; rfl
  · intro minV maxV v; rfl
  · intro minV v; rfl
  · intro minV v; rfl
  · intro v; rfl

theorem targetArchParseCpuModel_laws (arch name : Str) :
    ztArchParseCpuModel arch name =
      ({ arch := arch, name := name, features := [] } : ZtCpuModel) ∧
    (ztArchParseCpuModel arch name).arch = arch ∧
    (ztArchParseCpuModel arch name).name = name ∧
    (ztArchParseCpuModel arch name).features = [] ∧
    ztArchParseCpuModel (S "x86_64") (S "znver4") =
      ({ arch := S "x86_64", name := S "znver4", features := [] } : ZtCpuModel) ∧
    ztArchParseCpuModel (S "unknown") (S "generic") =
      ({ arch := S "unknown", name := S "generic", features := [] } : ZtCpuModel) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem targetSupportsAddressSpace_laws :
    (∀ arch : Str,
      ztSupportsAddressSpace arch (S "generic") = true ∧
      ztSupportsAddressSpace arch (S "global") = true ∧
      ztSupportsAddressSpace arch (S "constant") = true ∧
      ztSupportsAddressSpace arch (S "local") = true ∧
      ztSupportsAddressSpace arch (S "shared") = true) ∧
    (∀ arch : Str,
      ztSupportsAddressSpace arch (S "fs") =
          ztSpaceIn arch ztX86SpaceArchs ∧
      ztSupportsAddressSpace arch (S "gs") =
          ztSpaceIn arch ztX86SpaceArchs ∧
      ztSupportsAddressSpace arch (S "ss") =
          ztSpaceIn arch ztX86SpaceArchs) ∧
    (∀ arch : Str,
      ztSupportsAddressSpace arch (S "far") = (arch == S "x86_16")) ∧
    (∀ arch : Str,
      ztSupportsAddressSpace arch (S "flash") = (arch == S "avr") ∧
      ztSupportsAddressSpace arch (S "flash1") = (arch == S "avr") ∧
      ztSupportsAddressSpace arch (S "flash2") = (arch == S "avr") ∧
      ztSupportsAddressSpace arch (S "flash3") = (arch == S "avr") ∧
      ztSupportsAddressSpace arch (S "flash4") = (arch == S "avr") ∧
      ztSupportsAddressSpace arch (S "flash5") = (arch == S "avr")) ∧
    (∀ arch : Str,
      ztSupportsAddressSpace arch (S "cog") = (arch == S "propeller") ∧
      ztSupportsAddressSpace arch (S "hub") = (arch == S "propeller") ∧
      ztSupportsAddressSpace arch (S "lut") = (arch == S "propeller")) ∧
    ztSupportsAddressSpace (S "x86_64") (S "fs") = true ∧
    ztSupportsAddressSpace (S "arm") (S "fs") = false ∧
    ztSupportsAddressSpace (S "avr") (S "flash4") = true ∧
    ztSupportsAddressSpace (S "propeller") (S "cog") = true ∧
    ztSupportsAddressSpace (S "x86_64") (S "far") = false ∧
    ztSupportsAddressSpace (S "x86_64") (S "bogus") = false := by
  have hgen_not_fs : ztSpaceIn (S "fs") ztGenericSpaces = false := by decide
  have hsig_fs : ztSpaceIn (S "fs") ztSignalSpaces = true := by decide
  have hgen_not_gs : ztSpaceIn (S "gs") ztGenericSpaces = false := by decide
  have hsig_gs : ztSpaceIn (S "gs") ztSignalSpaces = true := by decide
  have hgen_not_ss : ztSpaceIn (S "ss") ztGenericSpaces = false := by decide
  have hsig_ss : ztSpaceIn (S "ss") ztSignalSpaces = true := by decide
  have hgen_not_far : ztSpaceIn (S "far") ztGenericSpaces = false := by decide
  have hsig_not_far : ztSpaceIn (S "far") ztSignalSpaces = false := by decide
  have hgen_not_flash : ztSpaceIn (S "flash") ztGenericSpaces = false := by decide
  have hsig_not_flash : ztSpaceIn (S "flash") ztSignalSpaces = false := by decide
  have hfar_not_flash : S "flash" ≠ S "far" := by decide
  have havr_flash : ztSpaceIn (S "flash") ztAvrFlashSpaces = true := by decide
  have hgen_not_flash1 : ztSpaceIn (S "flash1") ztGenericSpaces = false := by decide
  have hsig_not_flash1 : ztSpaceIn (S "flash1") ztSignalSpaces = false := by decide
  have hfar_not_flash1 : S "flash1" ≠ S "far" := by decide
  have havr_flash1 : ztSpaceIn (S "flash1") ztAvrFlashSpaces = true := by decide
  have hgen_not_flash2 : ztSpaceIn (S "flash2") ztGenericSpaces = false := by decide
  have hsig_not_flash2 : ztSpaceIn (S "flash2") ztSignalSpaces = false := by decide
  have hfar_not_flash2 : S "flash2" ≠ S "far" := by decide
  have havr_flash2 : ztSpaceIn (S "flash2") ztAvrFlashSpaces = true := by decide
  have hgen_not_flash3 : ztSpaceIn (S "flash3") ztGenericSpaces = false := by decide
  have hsig_not_flash3 : ztSpaceIn (S "flash3") ztSignalSpaces = false := by decide
  have hfar_not_flash3 : S "flash3" ≠ S "far" := by decide
  have havr_flash3 : ztSpaceIn (S "flash3") ztAvrFlashSpaces = true := by decide
  have hgen_not_flash4 : ztSpaceIn (S "flash4") ztGenericSpaces = false := by decide
  have hsig_not_flash4 : ztSpaceIn (S "flash4") ztSignalSpaces = false := by decide
  have hfar_not_flash4 : S "flash4" ≠ S "far" := by decide
  have havr_flash4 : ztSpaceIn (S "flash4") ztAvrFlashSpaces = true := by decide
  have hgen_not_flash5 : ztSpaceIn (S "flash5") ztGenericSpaces = false := by decide
  have hsig_not_flash5 : ztSpaceIn (S "flash5") ztSignalSpaces = false := by decide
  have hfar_not_flash5 : S "flash5" ≠ S "far" := by decide
  have havr_flash5 : ztSpaceIn (S "flash5") ztAvrFlashSpaces = true := by decide
  have hgen_not_cog : ztSpaceIn (S "cog") ztGenericSpaces = false := by decide
  have hsig_not_cog : ztSpaceIn (S "cog") ztSignalSpaces = false := by decide
  have hfar_not_cog : S "cog" ≠ S "far" := by decide
  have havr_not_cog : ztSpaceIn (S "cog") ztAvrFlashSpaces = false := by decide
  have hprop_cog : ztSpaceIn (S "cog") ztPropellerSpaces = true := by decide
  have hgen_not_hub : ztSpaceIn (S "hub") ztGenericSpaces = false := by decide
  have hsig_not_hub : ztSpaceIn (S "hub") ztSignalSpaces = false := by decide
  have hfar_not_hub : S "hub" ≠ S "far" := by decide
  have havr_not_hub : ztSpaceIn (S "hub") ztAvrFlashSpaces = false := by decide
  have hprop_hub : ztSpaceIn (S "hub") ztPropellerSpaces = true := by decide
  have hgen_not_lut : ztSpaceIn (S "lut") ztGenericSpaces = false := by decide
  have hsig_not_lut : ztSpaceIn (S "lut") ztSignalSpaces = false := by decide
  have hfar_not_lut : S "lut" ≠ S "far" := by decide
  have havr_not_lut : ztSpaceIn (S "lut") ztAvrFlashSpaces = false := by decide
  have hprop_lut : ztSpaceIn (S "lut") ztPropellerSpaces = true := by decide
  have hgen_not_any : ∀ arch, ztSupportsAddressSpace arch (S "generic") = true := by
    intro arch; simp [ztSupportsAddressSpace, ztGenericSpaces, ztSpaceIn]
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  · intro arch
    refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> simp [ztSupportsAddressSpace, ztGenericSpaces, ztSpaceIn]
  · intro arch
    refine ⟨?_, ?_, ?_⟩
    · simp [ztSupportsAddressSpace, hgen_not_fs, hsig_fs]
    · simp [ztSupportsAddressSpace, hgen_not_gs, hsig_gs]
    · simp [ztSupportsAddressSpace, hgen_not_ss, hsig_ss]
  · intro arch
    simp [ztSupportsAddressSpace, hgen_not_far, hsig_not_far]
  · intro arch
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
    · simp [ztSupportsAddressSpace, hgen_not_flash, hsig_not_flash, hfar_not_flash, havr_flash]
    · simp [ztSupportsAddressSpace, hgen_not_flash1, hsig_not_flash1, hfar_not_flash1, havr_flash1]
    · simp [ztSupportsAddressSpace, hgen_not_flash2, hsig_not_flash2, hfar_not_flash2, havr_flash2]
    · simp [ztSupportsAddressSpace, hgen_not_flash3, hsig_not_flash3, hfar_not_flash3, havr_flash3]
    · simp [ztSupportsAddressSpace, hgen_not_flash4, hsig_not_flash4, hfar_not_flash4, havr_flash4]
    · simp [ztSupportsAddressSpace, hgen_not_flash5, hsig_not_flash5, hfar_not_flash5, havr_flash5]
  · intro arch
    refine ⟨?_, ?_, ?_⟩
    · simp [ztSupportsAddressSpace, hgen_not_cog, hsig_not_cog, hfar_not_cog, havr_not_cog, hprop_cog]
    · simp [ztSupportsAddressSpace, hgen_not_hub, hsig_not_hub, hfar_not_hub, havr_not_hub, hprop_hub]
    · simp [ztSupportsAddressSpace, hgen_not_lut, hsig_not_lut, hfar_not_lut, havr_not_lut, hprop_lut]


/-! ## zigbuild.x — configuration/cache/hash/ABI/package-sort/target options -/

structure BuildConfigM where
  name : Str
  rootPath : Str
  steps : List Str
  packages : List Str
  deriving DecidableEq, Repr

def buildConfigurationLoad (name rootPath : Str) : BuildConfigM :=
  { name := name, rootPath := rootPath, steps := [], packages := [] }

def buildConfigurationLoadFile (readText : Str → LRes Str) (path : Str) :
    LRes Str := readText path

def buildConfigurationStoreBits (value : Str) : Bytes := value

def buildConfigurationExtraData (value : Str) : Str := value

theorem buildConfiguration_laws (name root value path : Str) :
    buildConfigurationLoad name root =
      ({ name := name, rootPath := root, steps := [], packages := [] } : BuildConfigM) ∧
    (buildConfigurationLoad name root).name = name ∧
    (buildConfigurationLoad name root).rootPath = root ∧
    (buildConfigurationLoad name root).steps = [] ∧
    (buildConfigurationLoad name root).packages = [] ∧
    (∀ readText : Str → LRes Str,
      buildConfigurationLoadFile readText path = readText path) ∧
    buildConfigurationLoadFile (fun p => LRes.ok p) path = LRes.ok path ∧
    (∀ msg, buildConfigurationLoadFile
      (fun _ => LRes.err (S "io") msg) path = LRes.err (S "io") msg) ∧
    buildConfigurationStoreBits value = value ∧
    (buildConfigurationStoreBits value).length = value.length ∧
    buildConfigurationExtraData value = value ∧
    buildConfigurationStoreBits (S "abc") = [97, 98, 99] := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, rfl, ?_, rfl, rfl, rfl, by decide⟩
  · intro readText; rfl
  · intro msg; rfl

def hexDigitLower (n : Nat) : Nat :=
  if n < 10 then 48 + n else 97 + (n - 10)

def hexLower : Bytes → Str
  | [] => []
  | b :: bs => hexDigitLower (b / 16) :: hexDigitLower (b % 16) :: hexLower bs

theorem buildHexLower_laws (data : Bytes) (hbyte : ∀ b ∈ data, b < 256) :
    hexLower [] = [] ∧
    (hexLower data).length = 2 * data.length ∧
    (∀ d ∈ hexLower data, (48 ≤ d ∧ d ≤ 57) ∨ (97 ≤ d ∧ d ≤ 102)) ∧
    hexLower [0] = S "00" ∧
    hexLower [15] = S "0f" ∧
    hexLower [255] = S "ff" ∧
    hexLower [0, 15, 255] = S "000fff" := by
  have digitBound : ∀ n : Nat, n < 16 →
      (48 ≤ hexDigitLower n ∧ hexDigitLower n ≤ 57) ∨
      (97 ≤ hexDigitLower n ∧ hexDigitLower n ≤ 102) := by
    intro n hn
    unfold hexDigitLower
    by_cases h : n < 10
    · rw [ite_eq_left h]; left; omega
    · rw [ite_eq_right h]; right; omega
  have lenAux : ∀ (bs : Bytes), (hexLower bs).length = 2 * bs.length := by
    intro bs
    induction bs with
    | nil => rfl
    | cons b bs ih =>
        simp only [hexLower, List.length_cons, ih]
        omega
  have memAux : ∀ (bs : Bytes), (∀ b ∈ bs, b < 256) →
      ∀ d ∈ hexLower bs, (48 ≤ d ∧ d ≤ 57) ∨ (97 ≤ d ∧ d ≤ 102) := by
    intro bs
    induction bs with
    | nil =>
        intro _ d hd
        simp [hexLower] at hd
    | cons b bs ih =>
        intro hbs d hd
        have hb : b < 256 := hbs b (by simp)
        have hbs' : ∀ x ∈ bs, x < 256 := fun x hx => hbs x (by simp [hx])
        simp only [hexLower, List.mem_cons] at hd
        rcases hd with rfl | rfl | hd'
        · exact digitBound (b / 16) (Nat.div_lt_of_lt_mul (by omega))
        · exact digitBound (b % 16) (Nat.mod_lt b (by decide))
        · exact ih hbs' d hd'
  refine ⟨rfl, lenAux data, memAux data hbyte, by decide, by decide,
    by decide, by decide⟩

def buildCacheHasherInit : Int := 0

def buildCacheBinToHex (data : Bytes) : Str := hexLower data

def buildCacheJoinPrefix (pref name : Str) : Str :=
  if pref = [] then name
  else if name = [] then pref
  else if name.head? = some 47 then name
  else pref ++ [47] ++ name

def buildCacheAddPrefix (pref name : Str) : Str :=
  buildCacheJoinPrefix pref name

theorem buildCache_laws (pref name data : Bytes) (rest : Str) (c : Nat) :
    buildCacheHasherInit = 0 ∧
    buildCacheBinToHex data = hexLower data ∧
    buildCacheAddPrefix [] name = name ∧
    buildCacheAddPrefix pref [] = pref ∧
    buildCacheAddPrefix pref (47 :: rest) = 47 :: rest ∧
    (pref ≠ [] → c ≠ 47 →
      buildCacheAddPrefix pref (c :: rest) =
        pref ++ [47] ++ c :: rest) ∧
    buildCacheAddPrefix (S "zig-cache") (S "h") = S "zig-cache/h" ∧
    buildCacheAddPrefix (S "zig-cache") (S "/abs") = S "/abs" ∧
    buildCacheBinToHex [1, 2] = S "0102" := by
  refine ⟨rfl, rfl, ?_, ?_, ?_, ?_, by decide, by decide, by decide⟩
  · simp [buildCacheAddPrefix, buildCacheJoinPrefix]
  · unfold buildCacheAddPrefix buildCacheJoinPrefix
    by_cases hp : pref = []
    · rw [ite_eq_left hp, hp]
    · rw [ite_eq_right hp, ite_eq_left rfl]
  · unfold buildCacheAddPrefix buildCacheJoinPrefix
    by_cases hp : pref = []
    · rw [ite_eq_left hp]
    · rw [ite_eq_right hp]
      simp
  · intro hp hc
    unfold buildCacheAddPrefix buildCacheJoinPrefix
    rw [ite_eq_right hp]
    have hne : ¬ (c :: rest) = [] := by simp
    rw [ite_eq_right hne]
    have hhead : (c :: rest).head? ≠ some 47 := by
      simp [List.head?, hc]
    rw [ite_eq_right hhead]

def buildHexByteLen : List Bytes → Nat
  | [] => 0
  | d :: ds => 1 + 2 * d.length + buildHexByteLen ds

def buildHashAddBytes (cur : Str) (data : Bytes) : Str :=
  cur ++ [58] ++ hexLower data

def buildHashAddBytesList (cur : Str) : List Bytes → Str
  | [] => cur
  | d :: ds => buildHashAddBytesList (buildHashAddBytes cur d) ds

def buildHashPeek (cur : Str) : Str := cur

theorem buildHashHelperBytes_laws (cur : Str) (data : Bytes)
    (items : List Bytes) :
    (buildHashAddBytes cur data).length = cur.length + 1 + 2 * data.length ∧
    (buildHashAddBytes cur data).take cur.length = cur ∧
    buildHashAddBytes cur data = cur ++ [58] ++ hexLower data ∧
    (buildHashAddBytesList cur items).length =
      cur.length + buildHexByteLen items ∧
    (buildHashAddBytesList cur items).take cur.length = cur ∧
    buildHashAddBytesList cur [] = cur ∧
    buildHashAddBytesList cur (data :: items) =
      buildHashAddBytesList (buildHashAddBytes cur data) items ∧
    buildHashPeek cur = cur ∧
    buildHashAddBytes (S "h") [1, 2] = S "h:0102" ∧
    buildHashAddBytesList (S "h") [[1], [2, 3]] = S "h:01:0203" ∧
    buildHexByteLen [[1], [2, 3]] = 8 := by
  have hexLen : ∀ d : Bytes, (hexLower d).length = 2 * d.length := by
    intro d
    induction d with
    | nil => rfl
    | cons b bs ih =>
        simp only [hexLower, List.length_cons, ih]
        omega
  have addLen : ∀ (c : Str) (d : Bytes),
      (buildHashAddBytes c d).length = c.length + 1 + 2 * d.length := by
    intro c d
    unfold buildHashAddBytes
    rw [List.length_append, List.length_append, hexLen]
    simp [Nat.add_assoc]
  have addTake : ∀ (c : Str) (d : Bytes),
      (buildHashAddBytes c d).take c.length = c := by
    intro c d
    unfold buildHashAddBytes
    have hle : c.length ≤ (c ++ [58]).length := by simp
    rw [List.take_append_of_le_length hle, List.take_append_of_le_length (Nat.le_refl _),
      List.take_length]
  have listLen : ∀ (is : List Bytes) (c : Str),
      (buildHashAddBytesList c is).length = c.length + buildHexByteLen is := by
    intro is
    induction is with
    | nil => intro c; simp [buildHashAddBytesList, buildHexByteLen]
    | cons d ds ih =>
        intro c
        simp only [buildHashAddBytesList, buildHexByteLen]
        rw [ih (buildHashAddBytes c d), addLen]
        omega
  have listDecomp : ∀ (is : List Bytes) (c : Str),
      ∃ tail : Str, buildHashAddBytesList c is = c ++ tail := by
    intro is
    induction is with
    | nil => intro c; exact ⟨[], by simp [buildHashAddBytesList]⟩
    | cons d ds ih =>
        intro c
        rcases ih (buildHashAddBytes c d) with ⟨tail, htail⟩
        refine ⟨[58] ++ hexLower d ++ tail, ?_⟩
        rw [show buildHashAddBytesList c (d :: ds) =
            buildHashAddBytesList (buildHashAddBytes c d) ds from rfl, htail]
        simp [buildHashAddBytes, List.append_assoc]
  have listTake : ∀ (is : List Bytes) (c : Str),
      (buildHashAddBytesList c is).take c.length = c := by
    intro is c
    rcases listDecomp is c with ⟨tail, htail⟩
    rw [htail, List.take_left]
  refine ⟨addLen cur data, addTake cur data, rfl, listLen items cur,
    listTake items cur, rfl, rfl, rfl, by decide, by decide, by decide⟩

def abiSliceFrom (data : Bytes) : Bytes := data
def abiSliceTo (data : Bytes) : Bytes := data
def abiMutSliceFrom (data : Bytes) : Bytes := data
def abiMutSliceTo (data : Bytes) : Bytes := data
def abiWeightValue (w : Nat) : Nat := w
def abiWeightsFromSlice (data : Bytes) : List Nat := data
def abiWeightsToSlice (ws : List Nat) : Bytes := ws.map (fun w => w % 256)

theorem buildAbiSlice_laws (data : Bytes) (ws : List Nat) (w : Nat) :
    abiSliceFrom data = data ∧
    abiSliceTo data = data ∧
    abiMutSliceFrom data = data ∧
    abiMutSliceTo data = data ∧
    abiWeightValue w = w ∧
    abiWeightsFromSlice data = data ∧
    abiWeightsToSlice (abiWeightsFromSlice data) = data.map (fun x => x % 256) ∧
    (abiWeightsToSlice (abiWeightsFromSlice data)).length = data.length ∧
    ((∀ b ∈ data, b < 256) → abiWeightsToSlice (abiWeightsFromSlice data) = data) ∧
    (abiWeightsFromSlice (abiWeightsToSlice ws)).length = ws.length ∧
    (∀ b ∈ abiWeightsFromSlice (abiWeightsToSlice ws), b < 256) ∧
    abiWeightsToSlice [1, 255, 256] = [1, 255, 0] := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, by decide⟩
  · simp [abiWeightsToSlice, abiWeightsFromSlice]
  · intro hlt
    unfold abiWeightsToSlice abiWeightsFromSlice
    induction data with
    | nil => rfl
    | cons b bs ih =>
        have hb : b < 256 := hlt b (by simp)
        have hbs : ∀ x ∈ bs, x < 256 := fun x hx => hlt x (by simp [hx])
        simp [Nat.mod_eq_of_lt hb, ih hbs]
  · simp [abiWeightsToSlice, abiWeightsFromSlice]
  · intro b hb
    rcases List.mem_map.mp hb with ⟨x, hx, rfl⟩
    exact Nat.mod_lt x (by decide)

def lexLE : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => if a = b then lexLE as bs else decide (a < b)

def strInsert (x : Str) : List Str → List Str
  | [] => [x]
  | y :: ys => if lexLE y x then y :: strInsert x ys else x :: y :: ys

def strSort : List Str → List Str
  | [] => []
  | x :: xs => strInsert x (strSort xs)

theorem buildPackageSort_laws (xs : List Str) (z : Str) :
    (strSort xs).length = xs.length ∧
    (z ∈ strSort xs ↔ z ∈ xs) ∧
    strSort [] = [] ∧
    strSort [S "b", S "a", S "c"] = [S "a", S "b", S "c"] ∧
    strSort [S "b", S "aa", S "a"] = [S "a", S "aa", S "b"] ∧
    strSort [S "b", S "a", S "a"] = [S "a", S "a", S "b"] ∧
    strSort [S "a"] = [S "a"] := by
  have insLen : ∀ (x : Str) (ys : List Str),
      (strInsert x ys).length = ys.length + 1 := by
    intro x ys
    induction ys with
    | nil => simp [strInsert]
    | cons y ys ih =>
        unfold strInsert
        by_cases h : lexLE y x = true
        · rw [ite_eq_left h]; simp [ih]
        · rw [ite_eq_right h]; simp
  have insMem : ∀ (x : Str) (ys : List Str) (q : Str),
      q ∈ strInsert x ys ↔ q = x ∨ q ∈ ys := by
    intro x ys q
    induction ys with
    | nil => simp [strInsert]
    | cons y ys ih =>
        unfold strInsert
        by_cases h : lexLE y x = true
        · rw [ite_eq_left h]
          simp only [List.mem_cons]
          rw [ih]
          constructor
          · rintro (hqy | hqx | hqys)
            · exact Or.inr (Or.inl hqy)
            · exact Or.inl hqx
            · exact Or.inr (Or.inr hqys)
          · rintro (hqx | hqy | hqys)
            · exact Or.inr (Or.inl hqx)
            · exact Or.inl hqy
            · exact Or.inr (Or.inr hqys)
        · rw [ite_eq_right h]
          simp [List.mem_cons]
  have sortLen : ∀ (ys : List Str), (strSort ys).length = ys.length := by
    intro ys
    induction ys with
    | nil => rfl
    | cons x ys ih =>
        simp only [strSort, insLen, ih, List.length_cons]
  have sortMem : ∀ (ys : List Str) (q : Str),
      q ∈ strSort ys ↔ q ∈ ys := by
    intro ys q
    induction ys with
    | nil => simp [strSort]
    | cons x ys ih =>
        simp only [strSort, insMem, ih]
        simp only [List.mem_cons]
  refine ⟨sortLen xs, sortMem xs z, rfl, by decide, by decide, by decide,
    by decide⟩

structure BuildTargetQueryM where
  arch : Str
  os : Str
  abi : Str
  cpuModel : Str
  deriving DecidableEq, Repr

def buildResolveTargetQuery (arch os abi : Str) : BuildTargetQueryM :=
  { arch := arch, os := os, abi := abi, cpuModel := S "baseline" }

def buildParseTargetQuery (triple : Str) : BuildTargetQueryM :=
  match splitOnChar 45 triple with
  | p0 :: p1 :: p2 :: _ =>
      { arch := p0, os := p1, abi := p2, cpuModel := S "baseline" }
  | p0 :: p1 :: [] =>
      { arch := p0, os := p1, abi := S "none", cpuModel := S "baseline" }
  | p0 :: [] =>
      { arch := p0, os := S "native", abi := S "none", cpuModel := S "baseline" }
  | [] =>
      { arch := S "native", os := S "native", abi := S "none", cpuModel := S "baseline" }

def buildTargetTriple (q : BuildTargetQueryM) : Str :=
  q.arch ++ [45] ++ q.os ++ [45] ++ q.abi

def buildOption (triple : Str) : Str :=
  buildTargetTriple (buildParseTargetQuery triple)

def buildStandardTargetOptions (triple : Str) : BuildTargetQueryM :=
  buildParseTargetQuery triple

def buildStandardTargetOptionsQueryOnly (triple : Str) : BuildTargetQueryM :=
  buildParseTargetQuery triple

def buildSystemIntegrationOption (_name : Str) (enabled : Bool) : Bool :=
  enabled

def buildWantSharedLibSymlinks : Bool := true

theorem buildTargetOptions_laws :
    (∀ (a o b : Str), buildResolveTargetQuery a o b =
      ({ arch := a, os := o, abi := b, cpuModel := S "baseline" } :
        BuildTargetQueryM)) ∧
    (∀ (a o b : Str), buildTargetTriple (buildResolveTargetQuery a o b) =
      a ++ [45] ++ o ++ [45] ++ b) ∧
    buildTargetTriple
      (buildResolveTargetQuery (S "x86_64") (S "linux") (S "gnu")) =
        S "x86_64-linux-gnu" ∧
    (buildParseTargetQuery (S "x86_64-linux-gnu")).arch = S "x86_64" ∧
    (buildParseTargetQuery (S "x86_64-linux-gnu")).os = S "linux" ∧
    (buildParseTargetQuery (S "x86_64-linux-gnu")).abi = S "gnu" ∧
    (buildParseTargetQuery (S "x86_64-linux-gnu")).cpuModel = S "baseline" ∧
    buildParseTargetQuery (S "aarch64-macos") =
      ({ arch := S "aarch64", os := S "macos", abi := S "none", cpuModel := S "baseline" } : BuildTargetQueryM) ∧
    buildParseTargetQuery (S "native-native-none") =
      ({ arch := S "native", os := S "native", abi := S "none", cpuModel := S "baseline" } : BuildTargetQueryM) ∧
    buildOption (S "x86_64-linux-gnu") = S "x86_64-linux-gnu" ∧
    (∀ triple : Str,
      buildOption triple = buildTargetTriple (buildParseTargetQuery triple)) ∧
    (∀ triple : Str,
      buildStandardTargetOptions triple = buildParseTargetQuery triple) ∧
    (∀ triple : Str,
      buildStandardTargetOptionsQueryOnly triple = buildParseTargetQuery triple) ∧
    (∀ (name : Str) (enabled : Bool),
      buildSystemIntegrationOption name enabled = enabled) ∧
    buildWantSharedLibSymlinks = true := by
  refine ⟨by intro a o b; rfl,
    by intro a o b; rfl,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide,
    by intro triple; rfl,
    by intro triple; rfl,
    by intro triple; rfl,
    by intro name enabled; rfl,
    rfl⟩


/-! ## zigiomore.x — memory-map file helpers and residual buffer aliases -/

structure IoMemMap where
  data : Bytes
  deriving DecidableEq, Repr

def ioMemMapFileCreate (readB : Str → LRes Bytes) (path : Str) :
    LRes IoMemMap :=
  match readB path with
  | LRes.ok data => LRes.ok { data := data }
  | LRes.err k m => LRes.err k m

def ioMemMapFileSetLength (readB : Str → LRes Bytes)
    (writeB : Str → Bytes → LRes Bytes) (path : Str) (length : Nat) :
    LRes Bytes :=
  match readB path with
  | LRes.ok data =>
      let current := data.length
      if length ≤ current then
        writeB path (data.take length)
      else
        writeB path (data ++ List.replicate (length - current) 0)
  | LRes.err k m =>
      if length = 0 then writeB path []
      else LRes.err k m

theorem ioMemoryMapFile_laws
    (readB : Str → LRes Bytes) (writeB : Str → Bytes → LRes Bytes)
    (path : Str) (data : Bytes) (length : Nat) (k m : Str) :
    (readB path = LRes.ok data →
      ioMemMapFileCreate readB path = LRes.ok { data := data }) ∧
    (readB path = LRes.err k m →
      ioMemMapFileCreate readB path = LRes.err k m) ∧
    (readB path = LRes.ok data → length ≤ data.length →
      ioMemMapFileSetLength readB writeB path length =
        writeB path (data.take length)) ∧
    (readB path = LRes.ok data → data.length < length →
      ioMemMapFileSetLength readB writeB path length =
        writeB path (data ++ List.replicate (length - data.length) 0)) ∧
    (readB path = LRes.err k m → length = 0 →
      ioMemMapFileSetLength readB writeB path length = writeB path []) ∧
    (readB path = LRes.err k m → length ≠ 0 →
      ioMemMapFileSetLength readB writeB path length = LRes.err k m) ∧
    ioMemMapFileCreate (fun _ => LRes.ok [1, 2]) (S "p") =
      LRes.ok { data := [1, 2] } ∧
    ioMemMapFileCreate (fun _ => LRes.err (S "io") (S "m")) (S "p") =
      LRes.err (S "io") (S "m") ∧
    ioMemMapFileSetLength (fun _ => LRes.ok [1, 2, 3])
        (fun _ d => LRes.ok d) (S "p") 2 = LRes.ok [1, 2] ∧
    ioMemMapFileSetLength (fun _ => LRes.ok [1, 2, 3])
        (fun _ d => LRes.ok d) (S "p") 5 = LRes.ok [1, 2, 3, 0, 0] ∧
    ioMemMapFileSetLength (fun _ => LRes.ok [1, 2, 3])
        (fun _ d => LRes.ok d) (S "p") 0 = LRes.ok [] ∧
    ioMemMapFileSetLength (fun _ => LRes.err (S "io") (S "m"))
        (fun _ d => LRes.ok d) (S "p") 0 = LRes.ok [] ∧
    ioMemMapFileSetLength (fun _ => LRes.err (S "io") (S "m"))
        (fun _ d => LRes.ok d) (S "p") 1 = LRes.err (S "io") (S "m") := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  · intro h
    unfold ioMemMapFileCreate
    rw [h]
  · intro h
    unfold ioMemMapFileCreate
    rw [h]
  · intro h hle
    unfold ioMemMapFileSetLength
    rw [h]
    dsimp only
    rw [ite_eq_left hle]
  · intro h hlt
    unfold ioMemMapFileSetLength
    rw [h]
    dsimp only
    have hnot : ¬ length ≤ data.length := by omega
    rw [ite_eq_right hnot]
  · intro h hzero
    unfold ioMemMapFileSetLength
    rw [h]
    dsimp only
    rw [ite_eq_left hzero]
  · intro h hne
    unfold ioMemMapFileSetLength
    rw [h]
    dsimp only
    rw [ite_eq_right hne]

structure IoReaderM where
  data : Bytes
  pos : Nat
  deriving DecidableEq, Repr

def ioRemainingM (r : IoReaderM) : Nat := r.data.length - r.pos

def ioPeekArrayM (r : IoReaderM) (count : Nat) : Bytes :=
  (r.data.drop r.pos).take (Nat.min count (ioRemainingM r))

def ioTakeM (r : IoReaderM) (count : Nat) :
    Option (IoReaderM × Bytes) :=
  if count ≤ ioRemainingM r then
    some ({ r with pos := r.pos + count }, ioPeekArrayM r count)
  else none

def ioTakeEnumM (r : IoReaderM) (count : Nat) :
    Option (IoReaderM × Nat) :=
  if count = 0 ∨ ioRemainingM r < count then none
  else
    let chunk := ioPeekArrayM r count
    let value := chunk.foldl (fun acc b => acc * 256 + b) 0
    some ({ r with pos := r.pos + count }, value)

def ioTossM (r : IoReaderM) (count : Nat) : IoReaderM × Nat :=
  let n := Nat.min count (ioRemainingM r)
  ({ r with pos := r.pos + n }, n)

def ioRebaseM (r : IoReaderM) : IoReaderM :=
  { data := r.data.drop r.pos, pos := 0 }

def ioReadSliceEndianM (r : IoReaderM) (count : Nat) (bigEndian : Bool) :
    Option (IoReaderM × Bytes) :=
  match ioTakeM r count with
  | none => none
  | some (r', chunk) =>
      some (r', if bigEndian then chunk.reverse else chunk)

def ioBufferedLenM (r : IoReaderM) : Nat := ioRemainingM r

def ioPeekGreedyM (r : IoReaderM) (count : Nat) : Bytes :=
  ioPeekArrayM r count

def ioPeekM (r : IoReaderM) : Bytes :=
  ioPeekArrayM r (ioRemainingM r)

def ioPeekStructM (r : IoReaderM) (count : Nat) : Bytes :=
  ioPeekArrayM r count

def ioPeekStructPointerM (r : IoReaderM) (count : Nat) : Bytes :=
  ioPeekArrayM r count

def ioTakeStructM (r : IoReaderM) (count : Nat) :
    Option (IoReaderM × Bytes) := ioTakeM r count

def ioTakeStructPointerM (r : IoReaderM) (count : Nat) :
    Option (IoReaderM × Bytes) := ioTakeM r count

def ioTakeEnumNonexhaustiveM (r : IoReaderM) (count : Nat) :
    Option (IoReaderM × Nat) := ioTakeEnumM r count

def ioReadSliceEndianAllocM (r : IoReaderM) (count : Nat) (bigEndian : Bool) :
    Option (IoReaderM × Bytes) := ioReadSliceEndianM r count bigEndian

def ioDefaultDiscardM (r : IoReaderM) (count : Nat) : IoReaderM × Nat :=
  ioTossM r count

def ioDefaultReadVecM (r : IoReaderM) (count : Nat) :
    Option (IoReaderM × Bytes) := ioTakeM r count

def ioDefaultRebaseM (r : IoReaderM) : IoReaderM := ioRebaseM r

def ioAllocRemainingAlignedSentinelM (r : IoReaderM) (_alignment : Nat) :
    Option Bytes := some (ioPeekM r)

def ioWritableVectorM (_r : IoReaderM) (_count : Nat) : Bytes := []
def ioWritableVectorPosixM (_r : IoReaderM) (_count : Nat) : Bytes := []
def ioWritableVectorWsaM (_r : IoReaderM) (_count : Nat) : Bytes := []

theorem ioBufAliases_laws (r : IoReaderM) (count alignment : Nat)
    (bigEndian : Bool) :
    ioBufferedLenM r = ioRemainingM r ∧
    ioPeekGreedyM r count = ioPeekArrayM r count ∧
    ioPeekM r = ioPeekArrayM r (ioRemainingM r) ∧
    ioPeekStructM r count = ioPeekArrayM r count ∧
    ioPeekStructPointerM r count = ioPeekArrayM r count ∧
    ioTakeStructM r count = ioTakeM r count ∧
    ioTakeStructPointerM r count = ioTakeM r count ∧
    ioTakeEnumNonexhaustiveM r count = ioTakeEnumM r count ∧
    ioReadSliceEndianAllocM r count bigEndian =
      ioReadSliceEndianM r count bigEndian ∧
    ioDefaultDiscardM r count = ioTossM r count ∧
    ioDefaultReadVecM r count = ioTakeM r count ∧
    ioDefaultRebaseM r = ioRebaseM r ∧
    ioAllocRemainingAlignedSentinelM r alignment = some (ioPeekM r) ∧
    ioWritableVectorM r count = [] ∧
    ioWritableVectorPosixM r count = [] ∧
    ioWritableVectorWsaM r count = [] ∧
    ioPeekArrayM r count =
      (r.data.drop r.pos).take (Nat.min count (ioRemainingM r)) ∧
    (ioPeekArrayM r count).length ≤ count ∧
    (ioPeekArrayM r count).length ≤ ioRemainingM r ∧
    (ioTakeM r count = none ↔ ioRemainingM r < count) ∧
    (count ≤ ioRemainingM r →
      ∃ r', ioTakeM r count = some (r', ioPeekArrayM r count) ∧
        r'.data = r.data ∧ r'.pos = r.pos + count) ∧
    ioPeekM { data := [1, 2, 3], pos := 1 } = [2, 3] ∧
    ioPeekArrayM { data := [1, 2, 3], pos := 1 } 5 = [2, 3] ∧
    ioWritableVectorM { data := [1, 2, 3], pos := 1 } 10 = [] := by
  have hlen : ∀ (rr : IoReaderM) (c : Nat),
      (ioPeekArrayM rr c).length = Nat.min c (ioRemainingM rr) := by
    intro rr c
    unfold ioPeekArrayM ioRemainingM
    rw [List.length_take, List.length_drop, Nat.min_assoc, Nat.min_self]
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide⟩
  · rw [hlen r count]
    exact Nat.min_le_left _ _
  · rw [hlen r count]
    exact Nat.min_le_right _ _
  · unfold ioTakeM
    by_cases h : count ≤ ioRemainingM r
    · rw [ite_eq_left h]
      constructor
      · intro hs
        exact absurd hs (by simp)
      · intro hr
        omega
    · rw [ite_eq_right h]
      have hr : ioRemainingM r < count := by omega
      simp [hr]
  · intro h
    unfold ioTakeM
    rw [ite_eq_left h]
    exact ⟨{ r with pos := r.pos + count }, rfl, rfl, rfl⟩

structure IoWriterResM where
  data : Bytes
  pos : Nat
  deriving DecidableEq, Repr

def ioUnusedCapacitySliceM (_w : IoWriterResM) (_capacity : Nat) : Bytes := []

theorem ioUnusedCapacitySlice_laws (w : IoWriterResM) (capacity : Nat) :
    ioUnusedCapacitySliceM w capacity = [] ∧
    (ioUnusedCapacitySliceM w capacity).length = 0 ∧
    (∀ b : Nat, b ∉ ioUnusedCapacitySliceM w capacity) ∧
    ioUnusedCapacitySliceM { data := [1, 2, 3], pos := 1 } 10 = [] := by
  refine ⟨rfl, rfl, ?_, rfl⟩
  intro b hb
  simp [ioUnusedCapacitySliceM] at hb


/-! ## zigio3.x — IPv6 resolution filtering and unresolved-address parse delegation -/

structure Io3ResolvedAddr where
  ipv6 : Bool
  text : Str
  deriving DecidableEq, Repr

structure Io3Ip6 where
  text : Str
  port : Int
  deriving DecidableEq, Repr

def io3FilterParse6 (parse6 : Str → Int → LRes Io3Ip6) (port : Int) :
    List Io3ResolvedAddr → List Io3Ip6
  | [] => []
  | a :: rest =>
      if a.ipv6 then
        match parse6 a.text port with
        | LRes.ok p => p :: io3FilterParse6 parse6 port rest
        | LRes.err _ _ => io3FilterParse6 parse6 port rest
      else io3FilterParse6 parse6 port rest

def io3Ip6Resolve
    (resolve : Str → Int → LRes (List Io3ResolvedAddr))
    (parse6 : Str → Int → LRes Io3Ip6)
    (host : Str) (port : Int) : LRes (List Io3Ip6) :=
  match resolve host port with
  | LRes.err k m => LRes.err k m
  | LRes.ok addrs => LRes.ok (io3FilterParse6 parse6 port addrs)

def io3Ip6UnresolvedParse
    (splitPort : Str → Str × Int)
    (parse6 : Str → Int → LRes Io3Ip6) (text : Str) : LRes Io3Ip6 :=
  let hp := splitPort text
  parse6 hp.1 hp.2

theorem io3Ip6Resolve_laws
    (resolve : Str → Int → LRes (List Io3ResolvedAddr))
    (parse6 : Str → Int → LRes Io3Ip6) (host : Str) (port : Int)
    (k m : Str) :
    (resolve host port = LRes.err k m →
      io3Ip6Resolve resolve parse6 host port = LRes.err k m) ∧
    (∀ addrs, resolve host port = LRes.ok addrs →
      io3Ip6Resolve resolve parse6 host port =
        LRes.ok (io3FilterParse6 parse6 port addrs)) ∧
    (∀ addrs, (io3FilterParse6 parse6 port addrs).length ≤ addrs.length) ∧
    (∀ addrs p, p ∈ io3FilterParse6 parse6 port addrs →
      ∃ a ∈ addrs, a.ipv6 = true ∧ parse6 a.text port = LRes.ok p) ∧
    (∀ addrs, (∀ a ∈ addrs, a.ipv6 = false) →
      io3FilterParse6 parse6 port addrs = []) ∧
    (∀ addrs, (∀ a ∈ addrs, parse6 a.text port = LRes.err (S "bad") (S "x")) →
      io3FilterParse6 parse6 port addrs = []) ∧
    io3Ip6Resolve (fun _ _ => LRes.ok
        [{ ipv6 := true, text := S "::1" },
         { ipv6 := false, text := S "1.2.3.4" }])
        (fun t _ => if t = S "::1" then
          LRes.ok { text := S "::1", port := 80 }
          else LRes.err (S "bad") (S "x"))
        (S "host") 80 =
      LRes.ok [{ text := S "::1", port := 80 }] ∧
    io3Ip6UnresolvedParse (fun _ => (S "::1", 80))
        (fun t p => if t = S "::1" then LRes.ok { text := t, port := p }
          else LRes.err (S "bad") (S "x")) (S "::1:80") =
      LRes.ok { text := S "::1", port := 80 } ∧
    io3Ip6UnresolvedParse (fun _ => (S "nope", 80))
        (fun _ _ => LRes.err (S "bad") (S "x")) (S "nope") =
      LRes.err (S "bad") (S "x") := by
  have lenLe : ∀ addrs : List Io3ResolvedAddr,
      (io3FilterParse6 parse6 port addrs).length ≤ addrs.length := by
    intro addrs
    induction addrs with
    | nil => simp [io3FilterParse6]
    | cons a rest ih =>
        unfold io3FilterParse6
        by_cases h6 : a.ipv6 = true
        · rw [ite_eq_left h6]
          cases hp : parse6 a.text port with
          | ok p =>
              simp only [List.length_cons]
              omega
          | err kk mm =>
              simp only [List.length_cons]
              omega
        · rw [ite_eq_right h6]
          simp only [List.length_cons]
          omega
  have prov : ∀ addrs : List Io3ResolvedAddr, ∀ p ∈
      io3FilterParse6 parse6 port addrs,
      ∃ a ∈ addrs, a.ipv6 = true ∧ parse6 a.text port = LRes.ok p := by
    intro addrs
    induction addrs with
    | nil => intro p hp; simp [io3FilterParse6] at hp
    | cons a rest ih =>
        intro p hp
        unfold io3FilterParse6 at hp
        by_cases h6 : a.ipv6 = true
        · rw [ite_eq_left h6] at hp
          cases hp6 : parse6 a.text port with
          | ok q =>
              rw [hp6] at hp
              simp only [List.mem_cons] at hp
              rcases hp with rfl | hmem
              · exact ⟨a, by simp, h6, hp6⟩
              · rcases ih p hmem with ⟨b, hb, hb6, hbp⟩
                exact ⟨b, by simp [hb], hb6, hbp⟩
          | err kk mm =>
              rw [hp6] at hp
              rcases ih p hp with ⟨b, hb, hb6, hbp⟩
              exact ⟨b, by simp [hb], hb6, hbp⟩
        · rw [ite_eq_right h6] at hp
          rcases ih p hp with ⟨b, hb, hb6, hbp⟩
          exact ⟨b, by simp [hb], hb6, hbp⟩
  have emptyV4 : ∀ addrs : List Io3ResolvedAddr,
      (∀ a ∈ addrs, a.ipv6 = false) →
      io3FilterParse6 parse6 port addrs = [] := by
    intro addrs
    induction addrs with
    | nil => intro _; rfl
    | cons a rest ih =>
        intro hall
        have ha : a.ipv6 = false := hall a (by simp)
        have hrest : ∀ b ∈ rest, b.ipv6 = false :=
          fun b hb => hall b (by simp [hb])
        unfold io3FilterParse6
        have hnot : ¬ a.ipv6 = true := by rw [ha]; decide
        rw [ite_eq_right hnot]
        exact ih hrest
  have emptyErr : ∀ addrs : List Io3ResolvedAddr,
      (∀ a ∈ addrs, parse6 a.text port = LRes.err (S "bad") (S "x")) →
      io3FilterParse6 parse6 port addrs = [] := by
    intro addrs
    induction addrs with
    | nil => intro _; rfl
    | cons a rest ih =>
        intro hall
        have hrest : ∀ b ∈ rest,
            parse6 b.text port = LRes.err (S "bad") (S "x") :=
          fun b hb => hall b (by simp [hb])
        unfold io3FilterParse6
        by_cases h6 : a.ipv6 = true
        · rw [ite_eq_left h6]
          have hparse := hall a (by simp)
          rw [hparse]
          exact ih hrest
        · rw [ite_eq_right h6]
          exact ih hrest
  refine ⟨?_, ?_, lenLe, prov, emptyV4, emptyErr, by decide, by decide,
    by decide⟩
  · intro h
    unfold io3Ip6Resolve
    rw [h]
  · intro addrs h
    unfold io3Ip6Resolve
    rw [h]

end XDesign.Stdlib.CompatZigMoreL
