/-
  XDesign.Stdlib.CString
  ----------------------
  Lean model and proofs for the pure-X C `<string.h>` compatibility module
  `stdlib/ext/compat-c/cstring.x`.

  Model conventions
  * Strings are modelled as `List Nat` of scalar code points; `Bytes` are
    modelled as `List Nat` of byte values.  The byte length of a string is
    represented by its scalar-list length (exact for ASCII/byte strings; see
    the ledger gap for non-ASCII UTF-8 encoding).
  * Integer counts and sizes are `Int` in the X signatures; the models
    convert non-positive counts via `Int.toNat` (which is `0`), matching the
    explicit `<= 0` guards in the source.
  * `Result` and `ErrorKind` are reused from `XDesign.Stdlib.Errors`; error
    message strings and the mutable `Bytes` writes are not part of the
    result-only contract.
  * `memccpy` is modelled on immutable source/destination byte lists: the
    destination prefix is copied up to and including the stop byte and the
    returned count is `some k` (stop found at index `k-1`) or `none`.
-/

import XDesign.StdlibErrors

namespace XDesign.Stdlib.CString

open XDesign.Stdlib.Errors

/-! ## Shared list helpers -/

/-- `xs.getD i 0` agrees with list indexing inside bounds. -/
theorem getD_eq_getElem (xs : List Nat) (i : Nat) (h : i < xs.length) :
    xs.getD i 0 = xs[i] := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
  rfl

/-- Every in-bounds `getD` value is a member of the list. -/
theorem getD_mem (xs : List Nat) (i : Nat) (h : i < xs.length) :
    xs.getD i 0 ∈ xs := by
  rw [getD_eq_getElem xs i h]
  exact List.getElem_mem h

/-- `getD` over a `take` agrees with `getD` over the original list inside the
    taken prefix. -/
theorem getD_take_of_lt (xs : List Nat) (n i : Nat)
    (hi : i < (xs.take n).length) :
    (xs.take n).getD i 0 = xs.getD i 0 := by
  have hiSrc : i < xs.length := by
    have h := hi
    rw [List.length_take] at h
    omega
  rw [getD_eq_getElem _ i hi, getD_eq_getElem xs i hiSrc]
  exact List.getElem_take

/-- Index of the first element satisfying `p`, as an `Option`. -/
def firstIndex (p : Nat → Bool) : List Nat → Option Nat
  | [] => none
  | a :: rest => if p a = true then some 0 else (firstIndex p rest).map (· + 1)

theorem firstIndex_none_iff (p : Nat → Bool) (xs : List Nat) :
    firstIndex p xs = none ↔ ∀ a ∈ xs, p a = false := by
  induction xs with
  | nil => simp [firstIndex]
  | cons a rest ih =>
      unfold firstIndex
      by_cases hp : p a = true
      · rw [ite_eq_left hp]
        simp [hp]
      · have hpf : p a = false := by cases hpa : p a <;> simp_all
        rw [ite_eq_right hp]
        cases hfi : firstIndex p rest with
        | none =>
            have hrest : ∀ b ∈ rest, p b = false := ih.mp hfi
            simp only [Option.map_none]
            constructor
            · intro _ b hb
              rw [List.mem_cons] at hb
              rcases hb with rfl | hb
              · exact hpf
              · exact hrest b hb
            · intro _; trivial
        | some m =>
            have hnotnone : ¬ ∀ b ∈ rest, p b = false := by
              intro hrest
              have hz := ih.mpr hrest
              rw [hfi] at hz
              exact absurd hz (Option.some_ne_none m)
            simp only [Option.map_some]
            constructor
            · intro h
              exact absurd h (Option.some_ne_none (m + 1))
            · intro hall
              exfalso
              apply hnotnone
              intro b hb
              exact hall b (by simp [hb])

/-- Exact specification of `firstIndex`: `k` is the first index with `p = true`,
    all earlier positions satisfy `p = false`, and `k` is in bounds. -/
theorem firstIndex_spec (p : Nat → Bool) (xs : List Nat) (k : Nat) :
    firstIndex p xs = some k ↔
      k < xs.length ∧ p (xs.getD k 0) = true ∧
        ∀ j, j < k → p (xs.getD j 0) = false := by
  induction xs generalizing k with
  | nil => simp [firstIndex]
  | cons a rest ih =>
      unfold firstIndex
      by_cases hp : p a = true
      · rw [ite_eq_left hp]
        constructor
        · intro hk
          have hk0 : k = 0 := by
            have h0 : (0 : Nat) = k := Option.some.inj hk
            omega
          subst hk0
          refine ⟨by simp, by simpa using hp, ?_⟩
          intro j hj
          omega
        · intro hspec
          rcases Nat.eq_zero_or_pos k with hk0 | hpos
          · subst hk0
            rfl
          · exfalso
            have hf := hspec.2.2 0 hpos
            simp only [List.getD_cons_zero] at hf
            exact Bool.noConfusion (hp.symm.trans hf)
      · have hpf : p a = false := by cases hpa : p a <;> simp_all
        rw [ite_eq_right hp]
        cases hfi : firstIndex p rest with
        | none =>
            simp only [Option.map_none]
            constructor
            · intro hk
              exact absurd hk.symm (Option.some_ne_none k)
            · intro hspec
              rcases Nat.eq_zero_or_pos k with hk0 | hkpos
              · subst hk0
                have ht := hspec.2.1
                simp only [List.getD_cons_zero] at ht
                exact Bool.noConfusion (ht.symm.trans hpf)
              · obtain ⟨m, hm⟩ : ∃ m, k = m + 1 := ⟨k - 1, by omega⟩
                subst hm
                have hspecRest :
                    m < rest.length ∧ p (rest.getD m 0) = true ∧
                      ∀ j, j < m → p (rest.getD j 0) = false := by
                  refine ⟨?_, ?_, ?_⟩
                  · simpa using hspec.1
                  · simpa using hspec.2.1
                  · intro j hj
                    simpa using hspec.2.2 (j + 1) (by omega)
                have hsome : firstIndex p rest = some m := (ih m).mpr hspecRest
                rw [hfi] at hsome
                exact absurd hsome.symm (Option.some_ne_none m)
        | some m =>
            rw [Option.map_some]
            simp only [Option.some.injEq]
            constructor
            · intro hk
              rw [← hk]
              have hrest := (ih m).mp hfi
              refine ⟨?_, ?_, ?_⟩
              · show m + 1 < (a :: rest).length
                simp only [List.length_cons]
                omega
              · simpa using hrest.2.1
              · intro j hj
                by_cases hj0 : j = 0
                · subst hj0
                  simp only [List.getD_cons_zero]
                  exact hpf
                · obtain ⟨t, ht⟩ : ∃ t, j = t + 1 := ⟨j - 1, by omega⟩
                  subst ht
                  have htlt : t < m := by omega
                  have hf := hrest.2.2 t htlt
                  simpa using hf
            · intro hspec
              rcases Nat.eq_zero_or_pos k with hk0 | hkpos
              · subst hk0
                exfalso
                have ht := hspec.2.1
                simp only [List.getD_cons_zero] at ht
                exact Bool.noConfusion (ht.symm.trans hpf)
              · obtain ⟨t, ht⟩ : ∃ t, k = t + 1 := ⟨k - 1, by omega⟩
                subst ht
                have hspecRest :
                    t < rest.length ∧ p (rest.getD t 0) = true ∧
                      ∀ j, j < t → p (rest.getD j 0) = false := by
                  refine ⟨?_, ?_, ?_⟩
                  · simpa using hspec.1
                  · simpa using hspec.2.1
                  · intro j hj
                    simpa using hspec.2.2 (j + 1) (by omega)
                have hsome : firstIndex p rest = some t := (ih t).mpr hspecRest
                rw [hfi] at hsome
                have hmt : m = t := Option.some.inj hsome
                omega

theorem firstIndex_some_lt (p : Nat → Bool) (xs : List Nat) (k : Nat)
    (h : firstIndex p xs = some k) : k < xs.length :=
  (firstIndex_spec p xs k).mp h |>.1

/-! ## `cstring_memccpy` -/

/-- Number of bytes examined by `cstring_memccpy`: `min |source| |destination|`. -/
def memccpyLimit (src dst : List Nat) : Nat :=
  min src.length dst.length

/-- Index of the first `stop` byte in the bounding prefix of `source`. -/
def memccpyStopIndex (src dst : List Nat) (stop : Nat) : Option Nat :=
  firstIndex (fun b => decide (b = stop)) (src.take (memccpyLimit src dst))

/-- Returned count: `some (stop index + 1)` when `stop` is copied, else `none`. -/
def memccpyResult (src dst : List Nat) (stop : Nat) : Option Nat :=
  match memccpyStopIndex src dst stop with
  | some i => some (i + 1)
  | none => none

/-- Number of bytes copied into the destination. -/
def memccpyCopiedLen (src dst : List Nat) (stop : Nat) : Nat :=
  match memccpyStopIndex src dst stop with
  | some i => i + 1
  | none => (src.take (memccpyLimit src dst)).length

/-- The copied source prefix (up to and including `stop`, otherwise all bounded bytes). -/
def memccpyCopied (src dst : List Nat) (stop : Nat) : List Nat :=
  let taken := src.take (memccpyLimit src dst)
  match memccpyStopIndex src dst stop with
  | some i => taken.take (i + 1)
  | none => taken

/-- In-place destination update and result count of `cstring_memccpy`. -/
def memccpy (src dst : List Nat) (stop : Nat) : List Nat × Option Nat :=
  let copied := memccpyCopied src dst stop
  (copied ++ dst.drop copied.length, memccpyResult src dst stop)

theorem memccpyResult_eq_none_iff (src dst : List Nat) (stop : Nat) :
    memccpyResult src dst stop = none ↔
      stop ∉ src.take (memccpyLimit src dst) := by
  unfold memccpyResult memccpyStopIndex
  cases hfi : firstIndex (fun b => decide (b = stop))
      (src.take (memccpyLimit src dst)) with
  | none =>
      dsimp only
      constructor
      · intro _ hm
        have hnone := (firstIndex_none_iff _ _).mp hfi
        have hf := hnone stop hm
        simp at hf
      · intro _; rfl
  | some i =>
      dsimp only
      constructor
      · intro hk
        exact absurd hk (Option.some_ne_none (i + 1))
      · intro hnot
        have hs := (firstIndex_spec _ _ i).mp hfi
        have hstop : (src.take (memccpyLimit src dst)).getD i 0 = stop :=
          of_decide_eq_true hs.2.1
        have hmem := getD_mem (src.take (memccpyLimit src dst)) i hs.1
        rw [hstop] at hmem
        exfalso
        exact hnot hmem

theorem memccpyResult_eq_some_iff (src dst : List Nat) (stop : Nat) (k : Nat) :
    memccpyResult src dst stop = some k ↔
      ∃ i, i < src.length ∧ i < memccpyLimit src dst ∧ k = i + 1 ∧
        src.getD i 0 = stop ∧ ∀ j, j < i → src.getD j 0 ≠ stop := by
  unfold memccpyResult memccpyStopIndex
  cases hfi : firstIndex (fun b => decide (b = stop))
      (src.take (memccpyLimit src dst)) with
  | none =>
      dsimp only
      constructor
      · intro hk
        exact absurd hk.symm (Option.some_ne_none k)
      · intro h
        obtain ⟨i, hiSrc, hiLim, _hk, hstop, _hno⟩ := h
        have htlen : (src.take (memccpyLimit src dst)).length =
            min (memccpyLimit src dst) src.length := List.length_take
        have hiTake : i < (src.take (memccpyLimit src dst)).length := by
          rw [htlen]; omega
        have hmemSrc := getD_mem src i hiSrc
        have hmemTake :
            (src.take (memccpyLimit src dst)).getD i 0 ∈
              src.take (memccpyLimit src dst) :=
          getD_mem _ i hiTake
        rw [getD_take_of_lt src (memccpyLimit src dst) i hiTake, hstop] at hmemTake
        have hnone := (firstIndex_none_iff _ _).mp hfi
        have hf := hnone stop hmemTake
        simp at hf
  | some i =>
      dsimp only
      have hspec := (firstIndex_spec _ _ i).mp hfi
      have htlen : (src.take (memccpyLimit src dst)).length =
          min (memccpyLimit src dst) src.length := List.length_take
      have hiTake : i < (src.take (memccpyLimit src dst)).length := hspec.1
      have hiLim : i < memccpyLimit src dst := by
        rw [htlen] at hiTake; omega
      have hiSrc : i < src.length := by
        rw [htlen] at hiTake; omega
      have hstopSrc : src.getD i 0 = stop := by
        have ht := getD_take_of_lt src (memccpyLimit src dst) i hspec.1
        rw [← ht]
        exact of_decide_eq_true hspec.2.1
      have hnoSrc : ∀ j, j < i → src.getD j 0 ≠ stop := by
        intro j hj
        have hjTake : j < (src.take (memccpyLimit src dst)).length := by
          rw [htlen]; omega
        have ht := getD_take_of_lt src (memccpyLimit src dst) j hjTake
        have hf := of_decide_eq_false (hspec.2.2 j hj)
        rw [ht] at hf
        exact hf
      constructor
      · intro hk
        have hval : i + 1 = k := Option.some.inj hk
        exact ⟨i, hiSrc, hiLim, hval.symm, hstopSrc, hnoSrc⟩
      · intro h
        obtain ⟨i', hiSrc', hiLim', hk', hstop', hno'⟩ := h
        have hiTake' : i' < (src.take (memccpyLimit src dst)).length := by
          rw [htlen]; omega
        have hstopTake' : (src.take (memccpyLimit src dst)).getD i' 0 = stop := by
          rw [getD_take_of_lt src (memccpyLimit src dst) i' hiTake']
          exact hstop'
        have hieq : i' = i := by
          rcases Nat.lt_trichotomy i' i with hlt | heq | hgt
          · exfalso
            have hf := of_decide_eq_false (hspec.2.2 i' hlt)
            exact hf hstopTake'
          · exact heq
          · exfalso
            exact hno' i hgt hstopSrc
        subst hieq
        rw [hk']

theorem memccpyResult_le_limit (src dst : List Nat) (stop : Nat) (k : Nat)
    (h : memccpyResult src dst stop = some k) :
    1 ≤ k ∧ k ≤ memccpyLimit src dst := by
  have hs := (memccpyResult_eq_some_iff src dst stop k).mp h
  obtain ⟨i, _hiSrc, hiLim, hk, _hstop, _hno⟩ := hs
  omega

theorem memccpyResult_none_of_no_stop (src dst : List Nat) (stop : Nat)
    (h : stop ∉ src.take (memccpyLimit src dst)) :
    memccpyResult src dst stop = none :=
  (memccpyResult_eq_none_iff src dst stop).mpr h

theorem memccpyCopied_length (src dst : List Nat) (stop : Nat) :
    (memccpyCopied src dst stop).length = memccpyCopiedLen src dst stop := by
  unfold memccpyCopied memccpyCopiedLen memccpyStopIndex
  cases hfi : firstIndex (fun b => decide (b = stop))
      (src.take (memccpyLimit src dst)) with
  | none => rfl
  | some i =>
      dsimp only
      have hspec := (firstIndex_spec _ _ i).mp hfi
      have htlen : (src.take (memccpyLimit src dst)).length =
          min (memccpyLimit src dst) src.length := List.length_take
      have hile : i + 1 ≤ (src.take (memccpyLimit src dst)).length := by
        have := hspec.1
        rw [htlen] at this ⊢
        omega
      rw [List.length_take]
      omega

theorem memccpyCopied_len_le_dst (src dst : List Nat) (stop : Nat) :
    (memccpyCopied src dst stop).length ≤ dst.length := by
  rw [memccpyCopied_length]
  unfold memccpyCopiedLen memccpyStopIndex
  cases hfi : firstIndex (fun b => decide (b = stop))
      (src.take (memccpyLimit src dst)) with
  | none =>
      dsimp only
      rw [List.length_take]
      unfold memccpyLimit
      omega
  | some i =>
      dsimp only
      have hspec := (firstIndex_spec _ _ i).mp hfi
      have htlen : (src.take (memccpyLimit src dst)).length =
          min (memccpyLimit src dst) src.length := List.length_take
      have hilt := hspec.1
      rw [htlen] at hilt
      unfold memccpyLimit at hilt
      omega

theorem memccpyCopied_take (src dst : List Nat) (stop : Nat) :
    memccpyCopied src dst stop =
      (src.take (memccpyLimit src dst)).take (memccpyCopiedLen src dst stop) := by
  unfold memccpyCopied memccpyCopiedLen memccpyStopIndex
  cases hfi : firstIndex (fun b => decide (b = stop))
      (src.take (memccpyLimit src dst)) with
  | none => rw [List.take_length]
  | some i => rfl

theorem memccpyResult_eq_copiedLen_of_stop (src dst : List Nat) (stop : Nat)
    (h : memccpyStopIndex src dst stop ≠ none) :
    memccpyResult src dst stop = some (memccpyCopiedLen src dst stop) := by
  unfold memccpyResult memccpyCopiedLen
  cases hfi : memccpyStopIndex src dst stop with
  | none => exact absurd hfi h
  | some i => rfl

theorem memccpyDest_length (src dst : List Nat) (stop : Nat) :
    (memccpy src dst stop).1.length = dst.length := by
  unfold memccpy
  rw [List.length_append, List.length_drop]
  have hle := memccpyCopied_len_le_dst src dst stop
  omega

theorem memccpyDest_prefix (src dst : List Nat) (stop : Nat) :
    ∃ rest, (memccpy src dst stop).1 = memccpyCopied src dst stop ++ rest :=
  ⟨dst.drop (memccpyCopied src dst stop).length, rfl⟩

theorem memccpyDest_take_copied (src dst : List Nat) (stop : Nat) :
    (memccpy src dst stop).1.take (memccpyCopied src dst stop).length =
      memccpyCopied src dst stop := by
  unfold memccpy
  exact List.take_left

theorem memccpyDest_no_stop (src dst : List Nat) (stop : Nat)
    (h : stop ∉ src.take (memccpyLimit src dst)) :
    (memccpy src dst stop).1 =
      src.take (memccpyLimit src dst) ++ dst.drop (memccpyLimit src dst) := by
  have hnone : firstIndex (fun b => decide (b = stop))
      (src.take (memccpyLimit src dst)) = none := by
    rw [firstIndex_none_iff]
    intro b hb
    have hb' : b ≠ stop := fun heq => h (by rw [heq] at hb; exact hb)
    simp [hb']
  have hsimpl : (src.take (memccpyLimit src dst)).length = memccpyLimit src dst := by
    rw [List.length_take]
    unfold memccpyLimit
    omega
  unfold memccpy memccpyCopied memccpyStopIndex
  simp [hnone, hsimpl]

theorem memccpyResult_stop_mem (src dst : List Nat) (stop : Nat) (k : Nat)
    (h : memccpyResult src dst stop = some k) :
    stop ∈ src.take (memccpyLimit src dst) := by
  have hs := (memccpyResult_eq_some_iff src dst stop k).mp h
  obtain ⟨i, hiSrc, hiLim, _hk, hstop, _hno⟩ := hs
  have htlen : (src.take (memccpyLimit src dst)).length =
      min (memccpyLimit src dst) src.length := List.length_take
  have hi' : i < (src.take (memccpyLimit src dst)).length := by
    rw [htlen]; omega
  have hmem := getD_mem (src.take (memccpyLimit src dst)) i hi'
  rw [getD_take_of_lt src (memccpyLimit src dst) i hi', hstop] at hmem
  exact hmem

theorem memccpy_examples :
    memccpyResult [1, 2, 3, 4] [0, 0, 0, 0] 3 = some 3 ∧
    memccpyResult [1, 2, 3] [0, 0] 3 = none ∧
    (memccpy [1, 2, 3, 4] [9, 9, 9, 9] 3).1 = [1, 2, 3, 9] ∧
    (memccpy [1, 2, 3, 4] [9, 9, 9, 9] 8).1 = [1, 2, 3, 4] ∧
    (memccpy [1, 2, 3] [9, 9] 8).1 = [1, 2] := by decide

/-! ## `cstring_strspn` -/

/-- `strspn` scan: count the leading characters belonging to `accept`. -/
def strspnAux (accept : List Nat) : List Nat → Nat
  | [] => 0
  | c :: rest => if c ∈ accept then 1 + strspnAux accept rest else 0

/-- `cstring_strspn(text, accept)`. -/
def strspn (text accept : List Nat) : Nat := strspnAux accept text

theorem strspnAux_le_length (accept : List Nat) (text : List Nat) :
    strspnAux accept text ≤ text.length := by
  induction text with
  | nil => simp [strspnAux]
  | cons c rest ih =>
      unfold strspnAux
      by_cases hc : c ∈ accept
      · rw [if_pos hc]
        simp only [List.length_cons]
        omega
      · rw [if_neg hc]
        omega

theorem strspn_le_length (text accept : List Nat) :
    strspn text accept ≤ text.length :=
  strspnAux_le_length accept text

theorem strspn_cons_mem (c : Nat) (rest accept : List Nat) (h : c ∈ accept) :
    strspn (c :: rest) accept = 1 + strspn rest accept := by
  unfold strspn
  simp [strspnAux, h]

theorem strspn_cons_not_mem (c : Nat) (rest accept : List Nat) (h : c ∉ accept) :
    strspn (c :: rest) accept = 0 := by
  unfold strspn
  simp [strspnAux, h]

theorem strspn_cons (c : Nat) (rest accept : List Nat) :
    strspn (c :: rest) accept =
      if c ∈ accept then 1 + strspn rest accept else 0 := by
  unfold strspn
  simp [strspnAux]

theorem strspnAux_eq_length_iff (accept : List Nat) (text : List Nat) :
    strspnAux accept text = text.length ↔ ∀ c ∈ text, c ∈ accept := by
  induction text with
  | nil => simp [strspnAux]
  | cons c rest ih =>
      unfold strspnAux
      by_cases hc : c ∈ accept
      · rw [if_pos hc]
        simp only [List.length_cons]
        constructor
        · intro h x hx
          rw [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hc
          · exact ih.mp (by omega) x hx
        · intro hall
          have hrest : ∀ x ∈ rest, x ∈ accept := by
            intro x hx
            exact hall x (by simp [hx])
          have := ih.mpr hrest
          omega
      · rw [if_neg hc]
        simp only [List.length_cons, Nat.zero_ne_add_one, false_iff]
        intro hall
        exact hc (hall c (by simp))

theorem strspn_eq_length_iff (text accept : List Nat) :
    strspn text accept = text.length ↔ ∀ c ∈ text, c ∈ accept :=
  strspnAux_eq_length_iff accept text

theorem strspn_all_mem (text accept : List Nat)
    (h : ∀ c ∈ text, c ∈ accept) : strspn text accept = text.length :=
  (strspn_eq_length_iff text accept).mpr h

theorem strspn_zero_iff (text accept : List Nat) :
    strspn text accept = 0 ↔
      text = [] ∨ ∃ c rest, text = c :: rest ∧ c ∉ accept := by
  cases text with
  | nil => simp [strspn, strspnAux]
  | cons c rest =>
      rw [strspn_cons]
      by_cases hc : c ∈ accept
      · rw [if_pos hc]
        have hrhs : ¬ (c :: rest = [] ∨ ∃ c' r', c :: rest = c' :: r' ∧ c' ∉ accept) := by
          intro h
          rcases h with h | ⟨c', r', heq, hna⟩
          · exact absurd h (by simp)
          · injection heq with hcc hr
            subst hcc
            exact hna hc
        simp only [hrhs, iff_false]
        omega
      · rw [if_neg hc]
        constructor
        · intro _; exact Or.inr ⟨c, rest, rfl, hc⟩
        · intro _; rfl

theorem strspnAux_prefix_mem (accept : List Nat) :
    ∀ (text : List Nat) i, i < strspnAux accept text →
      text.getD i 0 ∈ accept := by
  intro text
  induction text with
  | nil =>
      intro i hi
      simp [strspnAux] at hi
  | cons c rest ih =>
      intro i hi
      unfold strspnAux at hi
      by_cases hc : c ∈ accept
      · rw [if_pos hc] at hi
        by_cases hi0 : i = 0
        · subst hi0
          simpa using hc
        · obtain ⟨t, ht⟩ : ∃ t, i = t + 1 := ⟨i - 1, by omega⟩
          subst ht
          simp only [List.getD_cons_succ]
          exact ih t (by omega)
      · rw [if_neg hc] at hi
        omega

theorem strspn_prefix_mem (text accept : List Nat) (i : Nat)
    (hi : i < strspn text accept) : text.getD i 0 ∈ accept :=
  strspnAux_prefix_mem accept text i hi

theorem strspnAux_boundary_not_mem (accept : List Nat) :
    ∀ (text : List Nat),
      strspnAux accept text < text.length →
        text.getD (strspnAux accept text) 0 ∉ accept := by
  intro text
  induction text with
  | nil => intro h; simp [strspnAux] at h
  | cons c rest ih =>
      unfold strspnAux
      by_cases hc : c ∈ accept
      · rw [if_pos hc]
        intro hlt
        have hrest : strspnAux accept rest < rest.length := by
          simp only [List.length_cons] at hlt
          omega
        have hnot := ih hrest
        have hc' : (c :: rest).getD (1 + strspnAux accept rest) 0 =
            rest.getD (strspnAux accept rest) 0 := by
          simpa [Nat.add_comm] using (List.getD_cons_succ (x := c) (xs := rest)
            (n := strspnAux accept rest) (d := 0))
        rw [hc']
        exact hnot
      · rw [if_neg hc]
        intro _hlt
        simpa using hc

theorem strspn_boundary_not_mem (text accept : List Nat)
    (h : strspn text accept < text.length) :
    text.getD (strspn text accept) 0 ∉ accept :=
  strspnAux_boundary_not_mem accept text h

/-- Append law: the scan continues into `ys` iff every `xs` character is
    accepted; otherwise it stops at the first rejected character of `xs`. -/
theorem strspnAux_append (accept : List Nat) (xs ys : List Nat) :
    strspnAux accept (xs ++ ys) =
      if xs.all (fun c => decide (c ∈ accept)) then
        xs.length + strspnAux accept ys
      else strspnAux accept xs := by
  induction xs with
  | nil => simp [strspnAux]
  | cons c rest ih =>
      have hall : (c :: rest).all (fun x => decide (x ∈ accept)) =
          (decide (c ∈ accept) && rest.all (fun x => decide (x ∈ accept))) := by
        simp
      by_cases hc : c ∈ accept
      · have hdec : decide (c ∈ accept) = true := decide_eq_true hc
        have hleft : strspnAux accept ((c :: rest) ++ ys) =
            1 + strspnAux accept (rest ++ ys) := by
          simp [strspnAux, hc]
        have hxs : strspnAux accept (c :: rest) = 1 + strspnAux accept rest := by
          simp [strspnAux, hc]
        rw [hleft, ih]
        by_cases hrest : rest.all (fun x => decide (x ∈ accept)) = true
        · have hallT : (c :: rest).all (fun x => decide (x ∈ accept)) = true := by
            rw [hall, hdec, hrest]; rfl
          rw [if_pos hrest, if_pos hallT]
          simp only [List.length_cons]
          omega
        · have hallF : ¬ ((c :: rest).all (fun x => decide (x ∈ accept)) = true) := by
            rw [hall, hdec]
            simp [hrest]
          rw [if_neg hrest, if_neg hallF, hxs]
      · have hdec : decide (c ∈ accept) = false := decide_eq_false hc
        have hleft : strspnAux accept ((c :: rest) ++ ys) = 0 := by
          simp [strspnAux, hc]
        have hright : strspnAux accept (c :: rest) = 0 := by
          simp [strspnAux, hc]
        have hallF : ¬ ((c :: rest).all (fun x => decide (x ∈ accept)) = true) := by
          rw [hall, hdec]; simp
        rw [hleft, if_neg hallF, hright]

theorem strspn_append (xs ys accept : List Nat) :
    strspn (xs ++ ys) accept =
      if xs.all (fun c => decide (c ∈ accept)) then
        xs.length + strspn ys accept
      else strspn xs accept :=
  strspnAux_append accept xs ys

theorem strspn_examples :
    strspn [97, 98, 99, 100] [97, 98, 99] = 3 ∧
    strspn [97, 100, 98] [97, 98] = 1 ∧
    strspn [] [97] = 0 ∧
    strspn [97, 98] [] = 0 ∧
    strspn [97, 98] [97, 98] = 2 := by decide

/-! ## `cstring_strcspn` -/

/-- `index_any(text, reject)`: first index whose character is in `reject`. -/
def indexAny (reject : List Nat) (text : List Nat) : Option Nat :=
  firstIndex (fun c => decide (c ∈ reject)) text

/-- `cstring_strcspn(text, reject)`. -/
def strcspn (text reject : List Nat) : Nat :=
  match indexAny reject text with
  | some i => i
  | none => text.length

theorem indexAny_eq_none_iff (reject text : List Nat) :
    indexAny reject text = none ↔ ∀ c ∈ text, c ∉ reject := by
  unfold indexAny
  rw [firstIndex_none_iff]
  constructor
  · intro h c hc
    have hf := h c hc
    intro hmem
    simp [hmem] at hf
  · intro h c hc
    have hnc := h c hc
    simp [hnc]

theorem indexAny_spec (reject text : List Nat) (i : Nat)
    (h : indexAny reject text = some i) :
    i < text.length ∧ text.getD i 0 ∈ reject ∧
      ∀ j, j < i → text.getD j 0 ∉ reject := by
  unfold indexAny at h
  have hs := (firstIndex_spec _ _ i).mp h
  refine ⟨hs.1, ?_, ?_⟩
  · have ht := hs.2.1
    simpa using ht
  · intro j hj hm
    have hf := hs.2.2 j hj
    exact (of_decide_eq_false hf) hm

theorem strcspn_le_length (text reject : List Nat) :
    strcspn text reject ≤ text.length := by
  unfold strcspn
  cases h : indexAny reject text with
  | none => dsimp only; exact Nat.le_refl _
  | some i =>
      dsimp only
      have hs := indexAny_spec reject text i h
      omega

theorem strcspn_eq_length_iff (text reject : List Nat) :
    strcspn text reject = text.length ↔ ∀ c ∈ text, c ∉ reject := by
  unfold strcspn
  cases h : indexAny reject text with
  | none =>
      dsimp only
      constructor
      · intro _ c hc
        exact (indexAny_eq_none_iff reject text).mp h c hc
      · intro _; rfl
  | some i =>
      dsimp only
      have hs := indexAny_spec reject text i h
      constructor
      · intro heq c hc hmem
        omega
      · intro hall
        exfalso
        exact (hall (text.getD i 0) (getD_mem text i hs.1)) hs.2.1

theorem strcspn_prefix_clear (text reject : List Nat) (i : Nat)
    (hi : i < strcspn text reject) : text.getD i 0 ∉ reject := by
  unfold strcspn at hi
  cases h : indexAny reject text with
  | none =>
      rw [h] at hi
      dsimp only at hi
      have hall := (indexAny_eq_none_iff reject text).mp h
      exact hall (text.getD i 0) (getD_mem text i hi)
  | some k =>
      rw [h] at hi
      dsimp only at hi
      exact (indexAny_spec reject text k h).2.2 i hi

theorem strcspn_first_reject (text reject : List Nat)
    (h : strcspn text reject < text.length) :
    text.getD (strcspn text reject) 0 ∈ reject := by
  unfold strcspn at h ⊢
  cases hf : indexAny reject text with
  | none =>
      rw [hf] at h
      dsimp only at h
      omega
  | some k =>
      dsimp only
      exact (indexAny_spec reject text k hf).2.1

theorem strcspn_cons (c : Nat) (rest reject : List Nat) :
    strcspn (c :: rest) reject =
      if c ∈ reject then 0 else 1 + strcspn rest reject := by
  by_cases hc : c ∈ reject
  · rw [if_pos hc]
    have hd : decide (c ∈ reject) = true := decide_eq_true hc
    unfold strcspn indexAny
    simp [firstIndex, hd]
  · rw [if_neg hc]
    have hd : decide (c ∈ reject) = false := decide_eq_false hc
    have hstep : firstIndex (fun x => decide (x ∈ reject)) (c :: rest) =
        (firstIndex (fun x => decide (x ∈ reject)) rest).map (· + 1) := by
      simp [firstIndex, hd]
    unfold strcspn indexAny
    rw [hstep]
    cases hfi : firstIndex (fun x => decide (x ∈ reject)) rest with
    | none =>
        simp only [Option.map_none]
        simp only [List.length_cons]
        omega
    | some k =>
        simp only [Option.map_some]
        omega

theorem strcspn_zero_iff (text reject : List Nat) :
    strcspn text reject = 0 ↔ text = [] ∨ ∃ c rest, text = c :: rest ∧ c ∈ reject := by
  cases text with
  | nil => simp [strcspn, indexAny, firstIndex]
  | cons c rest =>
      rw [strcspn_cons]
      by_cases hc : c ∈ reject
      · rw [if_pos hc]
        constructor
        · intro _; exact Or.inr ⟨c, rest, rfl, hc⟩
        · intro _; rfl
      · rw [if_neg hc]
        have hrhs : ¬ (c :: rest = [] ∨ ∃ c' r', c :: rest = c' :: r' ∧ c' ∈ reject) := by
          intro h
          rcases h with h | ⟨c', r', heq, hmem⟩
          · exact absurd h (by simp)
          · injection heq with hcc hr
            subst hcc
            exact hc hmem
        simp only [hrhs, iff_false]
        omega

theorem strcspn_append (xs ys reject : List Nat) :
    strcspn (xs ++ ys) reject =
      if xs.any (fun c => decide (c ∈ reject)) then
        strcspn xs reject
      else xs.length + strcspn ys reject := by
  induction xs with
  | nil => simp [strcspn, indexAny, firstIndex]
  | cons c rest ih =>
      change strcspn (c :: (rest ++ ys)) reject =
        if (c :: rest).any (fun x => decide (x ∈ reject)) then
          strcspn (c :: rest) reject
        else (c :: rest).length + strcspn ys reject
      have hany : (c :: rest).any (fun x => decide (x ∈ reject)) =
          (decide (c ∈ reject) || rest.any (fun x => decide (x ∈ reject))) := by
        simp
      by_cases hc : c ∈ reject
      · have hd : decide (c ∈ reject) = true := decide_eq_true hc
        have hanyT : (c :: rest).any (fun x => decide (x ∈ reject)) = true := by
          rw [hany, hd]; rfl
        have hL : strcspn (c :: (rest ++ ys)) reject = 0 := by
          rw [strcspn_cons, if_pos hc]
        have hR : strcspn (c :: rest) reject = 0 := by
          rw [strcspn_cons, if_pos hc]
        rw [hL, if_pos hanyT, hR]
      · have hd : decide (c ∈ reject) = false := decide_eq_false hc
        have hL : strcspn (c :: (rest ++ ys)) reject =
            1 + strcspn (rest ++ ys) reject := by
          rw [strcspn_cons, if_neg hc]
        rw [hL, ih]
        by_cases hr : rest.any (fun x => decide (x ∈ reject)) = true
        · have hanyT : (c :: rest).any (fun x => decide (x ∈ reject)) = true := by
            rw [hany, hd, hr]; rfl
          have hR : strcspn (c :: rest) reject = 1 + strcspn rest reject := by
            rw [strcspn_cons, if_neg hc]
          rw [if_pos hr, if_pos hanyT, hR]
        · have hanyF : ¬ ((c :: rest).any (fun x => decide (x ∈ reject)) = true) := by
            rw [hany, hd]; simp [hr]
          rw [if_neg hr, if_neg hanyF]
          simp only [List.length_cons]
          omega

theorem strcspn_examples :
    strcspn [97, 98, 99, 100] [99, 100] = 2 ∧
    strcspn [97, 98, 99] [120] = 3 ∧
    strcspn [] [97] = 0 ∧
    strcspn [97, 98] [] = 2 ∧
    strcspn [97, 98, 99] [97] = 0 := by decide

/-! ## `cstring_strncpy`, `cstring_strndup`, `cstring_strnlen` -/

/-- `cstring_strncpy`: take `count` scalars and zero-pad short inputs. -/
def strncpy (text : List Nat) (count : Nat) : List Nat :=
  text.take count ++ List.replicate (count - text.length) 0

/-- Integer-count wrapper matching the X signature (`count <= 0 -> ""`). -/
def strncpyI (text : List Nat) (count : Int) : List Nat :=
  strncpy text count.toNat

theorem strncpy_zero (text : List Nat) : strncpy text 0 = [] := by
  simp [strncpy]

theorem strncpy_length (text : List Nat) (count : Nat) :
    (strncpy text count).length = count := by
  unfold strncpy
  rw [List.length_append, List.length_take, List.length_replicate]
  omega

theorem strncpy_eq_take_of_le (text : List Nat) (count : Nat)
    (h : count ≤ text.length) :
    strncpy text count = text.take count := by
  unfold strncpy
  rw [Nat.sub_eq_zero_of_le h]
  simp

theorem strncpy_pad_of_length_le (text : List Nat) (count : Nat)
    (h : text.length ≤ count) :
    strncpy text count = text ++ List.replicate (count - text.length) 0 := by
  unfold strncpy
  rw [List.take_of_length_le h]

theorem strncpy_drop_pad (text : List Nat) (count : Nat)
    (h : text.length ≤ count) :
    (strncpy text count).drop text.length =
      List.replicate (count - text.length) 0 := by
  rw [strncpy_pad_of_length_le text count h, List.drop_left]

theorem strncpy_pad_zeros (text : List Nat) (count : Nat)
    (h : text.length ≤ count) (b : Nat)
    (hb : b ∈ (strncpy text count).drop text.length) :
    b = 0 := by
  rw [strncpy_drop_pad text count h] at hb
  exact (List.mem_replicate.mp hb).2

theorem strncpy_idempotent (text : List Nat) (count : Nat) :
    strncpy (strncpy text count) count = strncpy text count := by
  have hlen : (strncpy text count).length = count := strncpy_length text count
  rw [strncpy_pad_of_length_le _ _ (by omega)]
  simp [hlen]

theorem strncpy_prefix (text : List Nat) (count : Nat) :
    ∃ rest, strncpy text count = text.take count ++ rest :=
  ⟨List.replicate (count - text.length) 0, rfl⟩

theorem strncpyI_nonpos (text : List Nat) (count : Int) (h : count ≤ 0) :
    strncpyI text count = [] := by
  unfold strncpyI
  rw [Int.toNat_of_nonpos h]
  exact strncpy_zero text

theorem strncpyI_length (text : List Nat) (count : Int) :
    (strncpyI text count).length = count.toNat := by
  unfold strncpyI
  exact strncpy_length text count.toNat

/-- `cstring_strndup`: `count` leading scalars. -/
def strndup (text : List Nat) (count : Nat) : List Nat :=
  text.take count

/-- Integer-count wrapper for `cstring_strndup`. -/
def strndupI (text : List Nat) (count : Int) : List Nat :=
  strndup text count.toNat

theorem strndup_length (text : List Nat) (count : Nat) :
    (strndup text count).length = min count text.length := by
  unfold strndup
  exact List.length_take

theorem strndup_idempotent (text : List Nat) (count : Nat) :
    strndup (strndup text count) count = strndup text count := by
  unfold strndup
  rw [List.take_take, Nat.min_self]

theorem strndup_eq_self_of_length_le (text : List Nat) (count : Nat)
    (h : text.length ≤ count) :
    strndup text count = text := by
  unfold strndup
  exact List.take_of_length_le h

theorem strndup_zero (text : List Nat) : strndup text 0 = [] := by
  simp [strndup]

theorem strndup_prefix (text : List Nat) (count : Nat) :
    ∃ rest, text = strndup text count ++ rest :=
  ⟨text.drop count, (List.take_append_drop count text).symm⟩

theorem strndupI_nonpos (text : List Nat) (count : Int) (h : count ≤ 0) :
    strndupI text count = [] := by
  unfold strndupI
  rw [Int.toNat_of_nonpos h]
  exact strndup_zero text

theorem strndupI_length (text : List Nat) (count : Int) :
    (strndupI text count).length = min count.toNat text.length := by
  unfold strndupI
  exact strndup_length text count.toNat

/-- `cstring_strnlen`: `text.length` bounded by `maxsize`. -/
def strnlen (text : List Nat) (maxsize : Nat) : Nat :=
  min text.length maxsize

/-- Integer-`maxsize` wrapper for `cstring_strnlen`. -/
def strnlenI (text : List Nat) (maxsize : Int) : Nat :=
  strnlen text maxsize.toNat

/-- `cstring_strnlen_s` delegates to `cstring_strnlen`. -/
def strnlenS (text : List Nat) (maxsize : Int) : Nat :=
  strnlenI text maxsize

theorem strnlen_le_length (text : List Nat) (maxsize : Nat) :
    strnlen text maxsize ≤ text.length := by
  unfold strnlen
  omega

theorem strnlen_le_maxsize (text : List Nat) (maxsize : Nat) :
    strnlen text maxsize ≤ maxsize := by
  unfold strnlen
  omega

theorem strnlen_eq_length_iff (text : List Nat) (maxsize : Nat) :
    strnlen text maxsize = text.length ↔ text.length ≤ maxsize := by
  unfold strnlen
  constructor
  · intro h
    by_cases hle : text.length ≤ maxsize
    · exact hle
    · omega
  · intro hle
    omega

theorem strnlen_eq_maxsize_iff (text : List Nat) (maxsize : Nat) :
    strnlen text maxsize = maxsize ↔ maxsize ≤ text.length := by
  unfold strnlen
  constructor
  · intro h
    by_cases hle : maxsize ≤ text.length
    · exact hle
    · omega
  · intro hle
    omega

theorem strnlenI_eq (text : List Nat) (maxsize : Int) :
    strnlenI text maxsize = min text.length maxsize.toNat := rfl

theorem strnlenI_nonpos (text : List Nat) (maxsize : Int) (h : maxsize ≤ 0) :
    strnlenI text maxsize = 0 := by
  unfold strnlenI strnlen
  rw [Int.toNat_of_nonpos h]
  simp

theorem strnlenS_eq_strnlenI (text : List Nat) (maxsize : Int) :
    strnlenS text maxsize = strnlenI text maxsize := rfl

/-! ## `cstring_strncat` -/

/-- `cstring_strncat`: append at most `count` scalars of `suffix`. -/
def strncat (text suffix : List Nat) (count : Nat) : List Nat :=
  text ++ strndup suffix count

/-- Integer-count wrapper for `cstring_strncat`. -/
def strncatI (text suffix : List Nat) (count : Int) : List Nat :=
  strncat text suffix count.toNat

theorem strncat_eq_append_take (text suffix : List Nat) (count : Nat) :
    strncat text suffix count = text ++ suffix.take count := rfl

theorem strncat_length (text suffix : List Nat) (count : Nat) :
    (strncat text suffix count).length = text.length + min count suffix.length := by
  unfold strncat strndup
  rw [List.length_append, List.length_take]

theorem strncat_zero (text suffix : List Nat) :
    strncat text suffix 0 = text := by
  simp [strncat, strndup]

theorem strncat_full_of_length_le (text suffix : List Nat) (count : Nat)
    (h : suffix.length ≤ count) :
    strncat text suffix count = text ++ suffix := by
  unfold strncat
  rw [strndup_eq_self_of_length_le suffix count h]

theorem strncat_prefix (text suffix : List Nat) (count : Nat) :
    ∃ rest, strncat text suffix count = text ++ rest :=
  ⟨strndup suffix count, rfl⟩

theorem strncatI_nonpos (text suffix : List Nat) (count : Int)
    (h : count ≤ 0) : strncatI text suffix count = text := by
  unfold strncatI
  rw [Int.toNat_of_nonpos h]
  exact strncat_zero text suffix

theorem strncatI_length (text suffix : List Nat) (count : Int) :
    (strncatI text suffix count).length =
      text.length + min count.toNat suffix.length := by
  unfold strncatI
  exact strncat_length text suffix count.toNat

/-! ## `cstring_strncmp` -/

/-- Lexicographic comparison of scalar lists returning `-1`, `0` or `1`. -/
def compareCodes : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
      if a < b then -1 else if b < a then 1 else compareCodes as bs

theorem compareCodes_range (xs ys : List Nat) :
    -1 ≤ compareCodes xs ys ∧ compareCodes xs ys ≤ 1 := by
  induction xs generalizing ys with
  | nil =>
      cases ys with
      | nil => simp [compareCodes]
      | cons b bs => simp [compareCodes]
  | cons a as ih =>
      cases ys with
      | nil => simp [compareCodes]
      | cons b bs =>
          by_cases hab : a < b
          · have hval : compareCodes (a :: as) (b :: bs) = -1 := by
              simp [compareCodes, hab]
            rw [hval]; omega
          · by_cases hba : b < a
            · have hval : compareCodes (a :: as) (b :: bs) = 1 := by
                simp [compareCodes, hab, hba]
              rw [hval]; omega
            · have hval : compareCodes (a :: as) (b :: bs) =
                  compareCodes as bs := by
                simp [compareCodes, hab, hba]
              rw [hval]
              exact ih bs

theorem compareCodes_self (xs : List Nat) : compareCodes xs xs = 0 := by
  induction xs with
  | nil => rfl
  | cons a as ih =>
      have hlt : ¬ a < a := by omega
      simp [compareCodes, hlt, ih]

theorem compareCodes_eq_zero_iff (xs ys : List Nat) :
    compareCodes xs ys = 0 ↔ xs = ys := by
  induction xs generalizing ys with
  | nil =>
      cases ys with
      | nil => simp [compareCodes]
      | cons b bs => simp [compareCodes]
  | cons a as ih =>
      cases ys with
      | nil => simp [compareCodes]
      | cons b bs =>
          by_cases heq : a = b
          · subst b
            have hlt : ¬ a < a := by omega
            have hred : compareCodes (a :: as) (a :: bs) = compareCodes as bs := by
              simp [compareCodes, hlt]
            rw [hred, ih bs]
            constructor
            · intro h; rw [h]
            · intro h
              have hrest : as = bs := by
                cases h
                rfl
              exact hrest
          · by_cases hab : a < b
            · have hval : compareCodes (a :: as) (b :: bs) = -1 := by
                simp [compareCodes, hab]
              rw [hval]
              constructor
              · intro h; omega
              · intro heq'; injection heq' with h; exact absurd h heq
            · have hba : b < a := by omega
              have hval : compareCodes (a :: as) (b :: bs) = 1 := by
                simp [compareCodes, hab, hba]
              rw [hval]
              constructor
              · intro h; omega
              · intro heq'; injection heq' with h; exact absurd h heq

theorem compareCodes_antisymm (xs ys : List Nat) :
    compareCodes xs ys = - compareCodes ys xs := by
  induction xs generalizing ys with
  | nil =>
      cases ys with
      | nil => simp [compareCodes]
      | cons b bs => simp [compareCodes]
  | cons a as ih =>
      cases ys with
      | nil => simp [compareCodes]
      | cons b bs =>
          by_cases heq : a = b
          · subst heq
            have hlt : ¬ a < a := by omega
            simp [compareCodes, hlt, ih bs]
          · by_cases hab : a < b
            · have h1 : compareCodes (a :: as) (b :: bs) = -1 := by
                simp [compareCodes, hab]
              have hba : ¬ b < a := by omega
              have h2 : compareCodes (b :: bs) (a :: as) = 1 := by
                simp [compareCodes, hba, hab]
              rw [h1, h2]
            · have hba : b < a := by omega
              have h1 : compareCodes (a :: as) (b :: bs) = 1 := by
                simp [compareCodes, hab, hba]
              have h2 : compareCodes (b :: bs) (a :: as) = -1 := by
                simp [compareCodes, hba]
              rw [h1, h2]
              decide

/-- `cstring_strncmp`: compare at most `count` leading scalars. -/
def strncmp (a b : List Nat) (count : Nat) : Int :=
  compareCodes (strndup a count) (strndup b count)

/-- Integer-count wrapper for `cstring_strncmp`. -/
def strncmpI (a b : List Nat) (count : Int) : Int :=
  strncmp a b count.toNat

theorem strncmp_range (a b : List Nat) (count : Nat) :
    -1 ≤ strncmp a b count ∧ strncmp a b count ≤ 1 :=
  compareCodes_range _ _

theorem strncmp_self (a : List Nat) (count : Nat) :
    strncmp a a count = 0 :=
  compareCodes_self _

theorem strncmp_antisymm (a b : List Nat) (count : Nat) :
    strncmp a b count = - strncmp b a count :=
  compareCodes_antisymm _ _

theorem strncmp_eq_zero_iff (a b : List Nat) (count : Nat) :
    strncmp a b count = 0 ↔ strndup a count = strndup b count :=
  compareCodes_eq_zero_iff _ _

theorem strncmp_zero_count (a b : List Nat) :
    strncmp a b 0 = 0 := by
  unfold strncmp
  simp [strndup]
  rfl

theorem strncmpI_nonpos (a b : List Nat) (count : Int) (h : count ≤ 0) :
    strncmpI a b count = 0 := by
  unfold strncmpI
  rw [Int.toNat_of_nonpos h]
  exact strncmp_zero_count a b

theorem strncmpI_range (a b : List Nat) (count : Int) :
    -1 ≤ strncmpI a b count ∧ strncmpI a b count ≤ 1 :=
  strncmp_range a b count.toNat

theorem strncmpI_self (a : List Nat) (count : Int) :
    strncmpI a a count = 0 :=
  strncmp_self a count.toNat

theorem strncmpI_antisymm (a b : List Nat) (count : Int) :
    strncmpI a b count = - strncmpI b a count :=
  strncmp_antisymm a b count.toNat

theorem strncmp_examples :
    strncmp [1, 2, 3] [1, 2, 3] 3 = 0 ∧
    strncmp [1, 2, 3] [1, 2, 4] 3 = -1 ∧
    strncmp [1, 2, 4] [1, 2, 3] 3 = 1 ∧
    strncmp [1, 2, 3] [1, 2, 4] 2 = 0 ∧
    strncmp [1, 2] [1, 2, 3] 3 = -1 ∧
    strncmp [1, 2, 3] [1, 2] 3 = 1 := by decide

/-! ## `cstring_strerror`, `cstring_strerror_s`, `cstring_strerrorlen_s` -/

/-- Literal ASCII text as scalar code points. -/
def strCodes (s : String) : List Nat :=
  s.toList.map (fun c => c.toNat)

/-- C errno message table used by `cstring_strerror`. -/
def errnoMessage (code : Int) : Option (List Nat) :=
  if code = 12 then some (strCodes "Cannot allocate memory")
  else if code = 13 then some (strCodes "Permission denied")
  else if code = 17 then some (strCodes "File exists")
  else if code = 18 then some (strCodes "Invalid cross-device link")
  else if code = 22 then some (strCodes "Invalid argument")
  else if code = 28 then some (strCodes "No space left on device")
  else if code = 32 then some (strCodes "Broken pipe")
  else if code = 33 then some (strCodes "Numerical argument out of domain")
  else if code = 34 then some (strCodes "Numerical result out of range")
  else if code = 75 then some (strCodes "Value too large for defined data type")
  else if code = 84 then some (strCodes "Invalid or incomplete multibyte or wide character")
  else none

/-- Fallback message for the twelve X `ErrorKind` codes `0..11`. -/
def kindMessage : ErrorKind → List Nat
  | .not_found => strCodes "not found"
  | .permission_denied => strCodes "permission denied"
  | .already_exists => strCodes "already exists"
  | .invalid_input => strCodes "invalid input"
  | .invalid_data => strCodes "invalid data"
  | .out_of_range => strCodes "out of range"
  | .unsupported => strCodes "unsupported operation"
  | .interrupted => strCodes "interrupted"
  | .would_block => strCodes "operation would block"
  | .io_failure => strCodes "I/O failure"
  | .invalid_state => strCodes "invalid state"
  | .other => strCodes "error"

/-- Decimal digit code points of a positive `Nat` (most significant first). -/
def decDigitsAux : Nat → List Nat
  | 0 => []
  | n + 1 => (48 + (n + 1) % 10) :: decDigitsAux ((n + 1) / 10)
termination_by n => n
decreasing_by
  exact Nat.div_lt_self (by omega : 0 < n + 1) (by decide : 1 < 10)

/-- Decimal digits of `n` (`0 -> "0"`). -/
def decDigits (n : Nat) : List Nat :=
  if n = 0 then [48] else (decDigitsAux n).reverse

theorem decDigitsAux_ne_nil (n : Nat) (h : n ≠ 0) : decDigitsAux n ≠ [] := by
  cases n with
  | zero => exact absurd rfl h
  | succ k =>
      have hu : decDigitsAux (k + 1) =
          (48 + (k + 1) % 10) :: decDigitsAux ((k + 1) / 10) := by
        simp [decDigitsAux]
      rw [hu]
      simp

theorem decDigits_ne_nil (n : Nat) : decDigits n ≠ [] := by
  unfold decDigits
  by_cases h : n = 0
  · rw [if_pos h]; simp
  · rw [if_neg h]
    have hne := decDigitsAux_ne_nil n h
    intro hem
    have hlen : (decDigitsAux n).length = 0 := by
      rw [← List.length_reverse, hem]; rfl
    have : decDigitsAux n = [] := List.eq_nil_of_length_eq_zero hlen
    exact hne this

theorem decDigits_zero : decDigits 0 = [48] := by
  simp [decDigits]

theorem decDigits_digits (n : Nat) : ∀ c ∈ decDigits n, 48 ≤ c ∧ c ≤ 57 := by
  have haux : ∀ m : Nat, ∀ c ∈ decDigitsAux m, 48 ≤ c ∧ c ≤ 57 := by
    intro m
    induction m using Nat.strongRecOn with
    | ind m ih =>
        cases m with
        | zero => simp [decDigitsAux]
        | succ k =>
            intro c hc
            have hunfold : decDigitsAux (k + 1) =
                (48 + (k + 1) % 10) :: decDigitsAux ((k + 1) / 10) := by
              simp [decDigitsAux]
            rw [hunfold] at hc
            simp only [List.mem_cons] at hc
            rcases hc with rfl | hmem
            · have hmod := Nat.mod_lt (k + 1) (by decide : 0 < 10)
              omega
            · exact ih ((k + 1) / 10)
                (Nat.div_lt_self (by omega : 0 < k + 1) (by decide : 1 < 10)) c hmem
  unfold decDigits
  intro c hc
  by_cases h : n = 0
  · rw [if_pos h] at hc
    simp only [List.mem_singleton] at hc
    subst hc
    decide
  · rw [if_neg h] at hc
    rw [List.mem_reverse] at hc
    exact haux n c hc

/-- `"Unknown error "` followed by the decimal spelling of `code`. -/
def unknownMessage (code : Int) : List Nat :=
  strCodes "Unknown error " ++ decDigits code.toNat

/-- `cstring_strerror`: errno table, then `"Unknown error <code>"`, then
    the X `ErrorKind` message table for codes `0..11`. -/
def strerror (code : Int) : List Nat :=
  match errnoMessage code with
  | some m => m
  | none =>
      if code > 11 then unknownMessage code
      else kindMessage (kindFromCode code)

theorem errnoMessage_12 :
    errnoMessage 12 = some (strCodes "Cannot allocate memory") := by
  simp [errnoMessage]

theorem errnoMessage_13 :
    errnoMessage 13 = some (strCodes "Permission denied") := by
  simp [errnoMessage]

theorem errnoMessage_17 :
    errnoMessage 17 = some (strCodes "File exists") := by
  simp [errnoMessage]

theorem errnoMessage_18 :
    errnoMessage 18 = some (strCodes "Invalid cross-device link") := by
  simp [errnoMessage]

theorem errnoMessage_22 :
    errnoMessage 22 = some (strCodes "Invalid argument") := by
  simp [errnoMessage]

theorem errnoMessage_28 :
    errnoMessage 28 = some (strCodes "No space left on device") := by
  simp [errnoMessage]

theorem errnoMessage_32 :
    errnoMessage 32 = some (strCodes "Broken pipe") := by
  simp [errnoMessage]

theorem errnoMessage_33 :
    errnoMessage 33 = some (strCodes "Numerical argument out of domain") := by
  simp [errnoMessage]

theorem errnoMessage_34 :
    errnoMessage 34 = some (strCodes "Numerical result out of range") := by
  simp [errnoMessage]

theorem errnoMessage_75 :
    errnoMessage 75 = some (strCodes "Value too large for defined data type") := by
  simp [errnoMessage]

theorem errnoMessage_84 :
    errnoMessage 84 =
      some (strCodes "Invalid or incomplete multibyte or wide character") := by
  simp [errnoMessage]

theorem errnoMessage_none_of_lt12 (code : Int) (h : code < 12) :
    errnoMessage code = none := by
  have h12 : code ≠ 12 := by omega
  have h13 : code ≠ 13 := by omega
  have h17 : code ≠ 17 := by omega
  have h18 : code ≠ 18 := by omega
  have h22 : code ≠ 22 := by omega
  have h28 : code ≠ 28 := by omega
  have h32 : code ≠ 32 := by omega
  have h33 : code ≠ 33 := by omega
  have h34 : code ≠ 34 := by omega
  have h75 : code ≠ 75 := by omega
  have h84 : code ≠ 84 := by omega
  simp [errnoMessage, h12, h13, h17, h18, h22, h28, h32, h33, h34, h75, h84]

theorem errnoMessage_none_of_not_table (code : Int)
    (h12 : code ≠ 12) (h13 : code ≠ 13) (h17 : code ≠ 17) (h18 : code ≠ 18)
    (h22 : code ≠ 22) (h28 : code ≠ 28) (h32 : code ≠ 32) (h33 : code ≠ 33)
    (h34 : code ≠ 34) (h75 : code ≠ 75) (h84 : code ≠ 84) :
    errnoMessage code = none := by
  simp [errnoMessage, h12, h13, h17, h18, h22, h28, h32, h33, h34, h75, h84]

theorem strerror_of_errno (code : Int) (m : List Nat)
    (h : errnoMessage code = some m) : strerror code = m := by
  unfold strerror
  rw [h]

theorem strerror_unknown_of_gt11 (code : Int) (h : 11 < code)
    (hnone : errnoMessage code = none) :
    strerror code = unknownMessage code := by
  unfold strerror
  rw [hnone]
  dsimp only
  have hgt : code > 11 := by omega
  rw [if_pos hgt]

theorem strerror_of_lt12 (code : Int) (h : code < 12) :
    strerror code = kindMessage (kindFromCode code) := by
  have hnone := errnoMessage_none_of_lt12 code h
  unfold strerror
  rw [hnone]
  dsimp only
  have hng : ¬ (code > 11) := by omega
  rw [if_neg hng]

theorem kindFromCode_of_negative (code : Int) (h : code < 0) :
    kindFromCode code = ErrorKind.other := by
  unfold kindFromCode
  have h0 : code ≠ 0 := by omega
  have h1 : code ≠ 1 := by omega
  have h2 : code ≠ 2 := by omega
  have h3 : code ≠ 3 := by omega
  have h4 : code ≠ 4 := by omega
  have h5 : code ≠ 5 := by omega
  have h6 : code ≠ 6 := by omega
  have h7 : code ≠ 7 := by omega
  have h8 : code ≠ 8 := by omega
  have h9 : code ≠ 9 := by omega
  have h10 : code ≠ 10 := by omega
  simp [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10]

theorem strerror_negative (code : Int) (h : code < 0) :
    strerror code = kindMessage ErrorKind.other := by
  rw [strerror_of_lt12 code (by omega), kindFromCode_of_negative code h]

theorem strerror_of_kindCode (k : ErrorKind) :
    strerror (kindCode k) = kindMessage k := by
  have hlt : kindCode k < 12 := by cases k <;> decide
  have h := strerror_of_lt12 (kindCode k) hlt
  rw [XDesign.Stdlib.Errors.kindFromCode_kindCode k] at h
  exact h

theorem strerror_errno_table :
    strerror 12 = strCodes "Cannot allocate memory" ∧
    strerror 13 = strCodes "Permission denied" ∧
    strerror 17 = strCodes "File exists" ∧
    strerror 18 = strCodes "Invalid cross-device link" ∧
    strerror 22 = strCodes "Invalid argument" ∧
    strerror 28 = strCodes "No space left on device" ∧
    strerror 32 = strCodes "Broken pipe" ∧
    strerror 33 = strCodes "Numerical argument out of domain" ∧
    strerror 34 = strCodes "Numerical result out of range" ∧
    strerror 75 = strCodes "Value too large for defined data type" ∧
    strerror 84 =
      strCodes "Invalid or incomplete multibyte or wide character" := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · exact strerror_of_errno 12 _ errnoMessage_12
  · exact strerror_of_errno 13 _ errnoMessage_13
  · exact strerror_of_errno 17 _ errnoMessage_17
  · exact strerror_of_errno 18 _ errnoMessage_18
  · exact strerror_of_errno 22 _ errnoMessage_22
  · exact strerror_of_errno 28 _ errnoMessage_28
  · exact strerror_of_errno 32 _ errnoMessage_32
  · exact strerror_of_errno 33 _ errnoMessage_33
  · exact strerror_of_errno 34 _ errnoMessage_34
  · exact strerror_of_errno 75 _ errnoMessage_75
  · exact strerror_of_errno 84 _ errnoMessage_84

theorem strerror_kind_table :
    strerror 0 = strCodes "not found" ∧
    strerror 1 = strCodes "permission denied" ∧
    strerror 2 = strCodes "already exists" ∧
    strerror 3 = strCodes "invalid input" ∧
    strerror 4 = strCodes "invalid data" ∧
    strerror 5 = strCodes "out of range" ∧
    strerror 6 = strCodes "unsupported operation" ∧
    strerror 7 = strCodes "interrupted" ∧
    strerror 8 = strCodes "operation would block" ∧
    strerror 9 = strCodes "I/O failure" ∧
    strerror 10 = strCodes "invalid state" ∧
    strerror 11 = strCodes "error" := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.not_found
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.permission_denied
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.already_exists
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.invalid_input
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.invalid_data
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.out_of_range
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.unsupported
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.interrupted
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.would_block
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.io_failure
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.invalid_state
  · simpa [kindCode, kindMessage] using strerror_of_kindCode ErrorKind.other

theorem strerror_14 :
    strerror 14 = unknownMessage 14 := by
  apply strerror_unknown_of_gt11 14 (by decide)
  apply errnoMessage_none_of_not_table <;> decide

/-- `cstring_strerror_s`: copy at most `buffer_size - 1` scalars (NUL slot). -/
def strerrorS (code : Int) (bufferSize : Nat) : List Nat :=
  (strerror code).take (bufferSize - 1)

/-- Integer-buffer wrapper for `cstring_strerror_s`. -/
def strerrorSI (code : Int) (bufferSize : Int) : List Nat :=
  strerrorS code bufferSize.toNat

/-- `cstring_strerrorlen_s`: full message length. -/
def strerrorlenS (code : Int) : Nat :=
  (strerror code).length

theorem strerrorS_eq_take (code : Int) (bufferSize : Nat) :
    strerrorS code bufferSize = (strerror code).take (bufferSize - 1) := rfl

theorem strerrorS_zero (code : Int) : strerrorS code 0 = [] := by
  simp [strerrorS]

theorem strerrorS_length_le (code : Int) (bufferSize : Nat) :
    (strerrorS code bufferSize).length ≤ bufferSize := by
  unfold strerrorS
  rw [List.length_take]
  omega

theorem strerrorS_length_le_pred (code : Int) (bufferSize : Nat) :
    (strerrorS code bufferSize).length ≤ bufferSize - 1 := by
  unfold strerrorS
  rw [List.length_take]
  omega

theorem strerrorS_prefix (code : Int) (bufferSize : Nat) :
    ∃ rest, strerror code = strerrorS code bufferSize ++ rest := by
  refine ⟨(strerror code).drop (bufferSize - 1), ?_⟩
  unfold strerrorS
  exact (List.take_append_drop (bufferSize - 1) (strerror code)).symm

theorem strerrorS_eq_message_of_lt (code : Int) (bufferSize : Nat)
    (h : (strerror code).length < bufferSize) :
    strerrorS code bufferSize = strerror code := by
  unfold strerrorS
  apply List.take_of_length_le
  omega

theorem strerrorS_truncates_length (code : Int) (bufferSize : Nat)
    (h : bufferSize ≤ (strerror code).length) :
    (strerrorS code bufferSize).length = bufferSize - 1 := by
  unfold strerrorS
  rw [List.length_take]
  omega

theorem strerrorSI_nonpos (code : Int) (bufferSize : Int) (h : bufferSize ≤ 0) :
    strerrorSI code bufferSize = [] := by
  unfold strerrorSI
  rw [Int.toNat_of_nonpos h]
  exact strerrorS_zero code

theorem strerrorSI_length_le (code : Int) (bufferSize : Int) :
    (strerrorSI code bufferSize).length ≤ bufferSize.toNat := by
  unfold strerrorSI
  exact strerrorS_length_le code bufferSize.toNat

theorem strerrorlenS_eq_length (code : Int) :
    strerrorlenS code = (strerror code).length := rfl

theorem strerrorlenS_strerrorS_succ (code : Int) :
    strerrorS code (strerrorlenS code + 1) = strerror code := by
  apply strerrorS_eq_message_of_lt
  unfold strerrorlenS
  omega

theorem strerrorlenS_length (code : Int) :
    (strerrorS code (strerrorlenS code + 1)).length = strerrorlenS code := by
  rw [strerrorlenS_strerrorS_succ]
  rfl

theorem strerrorlenS_truncates_length (code : Int) :
    (strerrorS code (strerrorlenS code)).length = strerrorlenS code - 1 := by
  apply strerrorS_truncates_length
  unfold strerrorlenS
  exact Nat.le_refl _

/-! ## Annex K result contracts: `cstring_strcpy_s`, `strncpy_s`, `strncat_s` -/

/-- Size conditions under which `strcpy_s` succeeds. -/
def strcpyFits (capacity : Nat) (dstSize : Int) (source : List Nat) : Prop :=
  0 < dstSize ∧ (source.length : Int) + 1 ≤ dstSize ∧ dstSize ≤ (capacity : Int)

/-- Result-kind model of `cstring_strcpy_s` (destination writes omitted). -/
def strcpyS (capacity : Nat) (dstSize : Int) (source : List Nat) :
    Result Nat ErrorKind :=
  if dstSize ≤ 0 then .error .out_of_range
  else if (source.length : Int) + 1 > dstSize then .error .out_of_range
  else if (capacity : Int) < dstSize then .error .out_of_range
  else .ok source.length

theorem strcpyS_rejects_nonpositive (capacity : Nat) (dstSize : Int)
    (source : List Nat) (h : dstSize ≤ 0) :
    strcpyS capacity dstSize source = .error .out_of_range := by
  simp [strcpyS, h]

theorem strcpyS_rejects_too_long (capacity : Nat) (dstSize : Int)
    (source : List Nat) (h : (source.length : Int) + 1 > dstSize) :
    strcpyS capacity dstSize source = .error .out_of_range := by
  by_cases h1 : dstSize ≤ 0
  · simp [strcpyS, h1]
  · simp [strcpyS, h1, h]

theorem strcpyS_rejects_small_capacity (capacity : Nat) (dstSize : Int)
    (source : List Nat) (h : (capacity : Int) < dstSize) :
    strcpyS capacity dstSize source = .error .out_of_range := by
  by_cases h1 : dstSize ≤ 0
  · simp [strcpyS, h1]
  · by_cases h2 : (source.length : Int) + 1 > dstSize
    · simp [strcpyS, h1, h2]
    · simp [strcpyS, h1, h2, h]

theorem strcpyS_ok_iff (capacity : Nat) (dstSize : Int) (source : List Nat)
    (v : Nat) :
    strcpyS capacity dstSize source = .ok v ↔
      strcpyFits capacity dstSize source ∧ v = source.length := by
  unfold strcpyFits
  by_cases h1 : dstSize ≤ 0
  · have hn : ¬ (0 < dstSize ∧ (source.length : Int) + 1 ≤ dstSize ∧
        dstSize ≤ (capacity : Int)) := by omega
    simp [strcpyS, h1, hn]
  · have hpos : 0 < dstSize := by omega
    by_cases h2 : (source.length : Int) + 1 > dstSize
    · have hfit : ¬ ((source.length : Int) + 1 ≤ dstSize) := by omega
      simp [strcpyS, h1, h2, hfit]
    · have hfit : (source.length : Int) + 1 ≤ dstSize := by omega
      by_cases h3 : (capacity : Int) < dstSize
      · have hcap : ¬ dstSize ≤ (capacity : Int) := by omega
        simp [strcpyS, h1, h2, h3, hcap]
      · have hcap : dstSize ≤ (capacity : Int) := by omega
        simp [strcpyS, h1, h2, h3, hpos, hfit, hcap, eq_comm]

theorem strcpyS_error_iff (capacity : Nat) (dstSize : Int) (source : List Nat) :
    strcpyS capacity dstSize source = .error .out_of_range ↔
      ¬ strcpyFits capacity dstSize source := by
  unfold strcpyFits
  by_cases h1 : dstSize ≤ 0
  · have hn : ¬ (0 < dstSize ∧ (source.length : Int) + 1 ≤ dstSize ∧
        dstSize ≤ (capacity : Int)) := by omega
    simp [strcpyS, h1, hn]
  · have hpos : 0 < dstSize := by omega
    by_cases h2 : (source.length : Int) + 1 > dstSize
    · have hfit : ¬ ((source.length : Int) + 1 ≤ dstSize) := by omega
      simp [strcpyS, h1, h2, hfit]
    · have hfit : (source.length : Int) + 1 ≤ dstSize := by omega
      by_cases h3 : (capacity : Int) < dstSize
      · have hcap : ¬ dstSize ≤ (capacity : Int) := by omega
        simp [strcpyS, h1, h2, h3, hcap]
      · have hcap : dstSize ≤ (capacity : Int) := by omega
        simp [strcpyS, h1, h2, h3, hpos, hfit, hcap]

theorem strcpyS_accepts (capacity : Nat) (dstSize : Int) (source : List Nat)
    (h : strcpyFits capacity dstSize source) :
    strcpyS capacity dstSize source = .ok source.length :=
  (strcpyS_ok_iff capacity dstSize source source.length).mpr ⟨h, rfl⟩

theorem strcpyS_success_value (capacity : Nat) (dstSize : Int) (source : List Nat)
    (v : Nat) (h : strcpyS capacity dstSize source = .ok v) :
    v = source.length :=
  ((strcpyS_ok_iff capacity dstSize source v).mp h).2

theorem strcpyS_success_fits (capacity : Nat) (dstSize : Int) (source : List Nat)
    (v : Nat) (h : strcpyS capacity dstSize source = .ok v) :
    strcpyFits capacity dstSize source :=
  ((strcpyS_ok_iff capacity dstSize source v).mp h).1

theorem strcpyS_length_lt_dstSize (capacity : Nat) (dstSize : Int)
    (source : List Nat) (h : strcpyFits capacity dstSize source) :
    (source.length : Int) < dstSize := by
  unfold strcpyFits at h
  omega

theorem strcpyS_examples :
    strcpyS 8 8 [1, 2, 3] = .ok 3 ∧
    strcpyS 2 8 [1, 2, 3] = .error .out_of_range ∧
    strcpyS 8 0 [1, 2, 3] = .error .out_of_range ∧
    strcpyS 8 3 [1, 2, 3] = .error .out_of_range ∧
    strcpyS 4 4 [] = .ok 0 := by decide

/-- `bounded` source chosen by `strncpy_s` (`-1` means full source). -/
def boundedSource (source : List Nat) (count : Int) : List Nat :=
  if count = -1 then source else source.take count.toNat

/-- Result-kind model of `cstring_strncpy_s`. -/
def strncpyS (capacity : Nat) (dstSize : Int) (source : List Nat) (count : Int) :
    Result Nat ErrorKind :=
  if count < -1 then .error .invalid_input
  else if 0 ≤ count ∧ count < (source.length : Int) then .error .out_of_range
  else strcpyS capacity dstSize (boundedSource source count)

theorem boundedSource_eq_self_of_minus_one (source : List Nat) :
    boundedSource source (-1) = source := by
  simp [boundedSource]

theorem boundedSource_eq_self_of_ge (source : List Nat) (count : Int)
    (h0 : 0 ≤ count) (hge : (source.length : Int) ≤ count) :
    boundedSource source count = source := by
  unfold boundedSource
  have hne : count ≠ -1 := by omega
  have hnat : source.length ≤ count.toNat := by
    have h := Int.toNat_le_toNat hge
    simpa using h
  simp [hne, List.take_of_length_le hnat]

theorem boundedSource_eq_self_after_checks (source : List Nat) (count : Int)
    (hnotlt : ¬ count < -1)
    (hnotrunc : ¬ (0 ≤ count ∧ count < (source.length : Int))) :
    boundedSource source count = source := by
  by_cases hm1 : count = -1
  · simp [boundedSource, hm1]
  · have h0 : 0 ≤ count := by omega
    have hge : (source.length : Int) ≤ count := by omega
    exact boundedSource_eq_self_of_ge source count h0 hge

theorem boundedSource_length_le (source : List Nat) (count : Int) :
    (boundedSource source count).length ≤ source.length := by
  unfold boundedSource
  by_cases h : count = -1
  · rw [if_pos h]; omega
  · rw [if_neg h, List.length_take]; omega

theorem strncpyS_invalid_count (capacity : Nat) (dstSize : Int)
    (source : List Nat) (count : Int) (h : count < -1) :
    strncpyS capacity dstSize source count = .error .invalid_input := by
  simp [strncpyS, h]

theorem strncpyS_rejects_truncation (capacity : Nat) (dstSize : Int)
    (source : List Nat) (count : Int)
    (h0 : 0 ≤ count) (hlt : count < (source.length : Int)) :
    strncpyS capacity dstSize source count = .error .out_of_range := by
  have h1 : ¬ count < -1 := by omega
  have h2 : 0 ≤ count ∧ count < (source.length : Int) := ⟨h0, hlt⟩
  simp [strncpyS, h1, h2]

theorem strncpyS_count_minus_one (capacity : Nat) (dstSize : Int)
    (source : List Nat) :
    strncpyS capacity dstSize source (-1) =
      strcpyS capacity dstSize source := by
  have h1 : ¬ ((-1 : Int) < -1) := by omega
  have h2 : ¬ (0 ≤ (-1 : Int) ∧ (-1 : Int) < (source.length : Int)) := by omega
  simp [strncpyS, h1, h2, boundedSource]

theorem strncpyS_count_ge_source (capacity : Nat) (dstSize : Int)
    (source : List Nat) (count : Int)
    (h0 : 0 ≤ count) (hge : (source.length : Int) ≤ count) :
    strncpyS capacity dstSize source count = strcpyS capacity dstSize source := by
  have h1 : ¬ count < -1 := by omega
  have h2 : ¬ (0 ≤ count ∧ count < (source.length : Int)) := by omega
  unfold strncpyS
  rw [if_neg h1, if_neg h2, boundedSource_eq_self_of_ge source count h0 hge]

theorem strncpyS_ok_iff (capacity : Nat) (dstSize : Int) (source : List Nat)
    (count : Int) (v : Nat) :
    strncpyS capacity dstSize source count = .ok v ↔
      -1 ≤ count ∧
      ¬ (0 ≤ count ∧ count < (source.length : Int)) ∧
      strcpyFits capacity dstSize source ∧ v = source.length := by
  unfold strncpyS
  by_cases h1 : count < -1
  · have hge : ¬ (-1 ≤ count) := by omega
    have hfalse : ¬ (-1 ≤ count ∧
        ¬ (0 ≤ count ∧ count < (source.length : Int)) ∧
        strcpyFits capacity dstSize source ∧ v = source.length) := by
      intro hh; exact hge hh.1
    simp [strncpyS, h1, hge, hfalse]
  · have hge : -1 ≤ count := by omega
    by_cases h2 : 0 ≤ count ∧ count < (source.length : Int)
    · have hfalse : ¬ (-1 ≤ count ∧
          ¬ (0 ≤ count ∧ count < (source.length : Int)) ∧
          strcpyFits capacity dstSize source ∧ v = source.length) := by
        intro hh; exact hh.2.1 h2
      simp [strncpyS, h1, h2, hge, hfalse]
    · have hbound : boundedSource source count = source :=
        boundedSource_eq_self_after_checks source count h1 h2
      rw [if_neg h1, if_neg h2, hbound, strcpyS_ok_iff]
      simp [hge, h2]

theorem strncpyS_ok_value (capacity : Nat) (dstSize : Int) (source : List Nat)
    (count : Int) (v : Nat)
    (h : strncpyS capacity dstSize source count = .ok v) :
    v = source.length :=
  ((strncpyS_ok_iff capacity dstSize source count v).mp h).2.2.2

theorem strncpyS_ok_count_conditions (capacity : Nat) (dstSize : Int)
    (source : List Nat) (count : Int) (v : Nat)
    (h : strncpyS capacity dstSize source count = .ok v) :
    -1 ≤ count ∧ ¬ (0 ≤ count ∧ count < (source.length : Int)) := by
  have hs := (strncpyS_ok_iff capacity dstSize source count v).mp h
  exact ⟨hs.1, hs.2.1⟩

theorem strncpyS_ok_dst_conditions (capacity : Nat) (dstSize : Int)
    (source : List Nat) (count : Int) (v : Nat)
    (h : strncpyS capacity dstSize source count = .ok v) :
    strcpyFits capacity dstSize source :=
  ((strncpyS_ok_iff capacity dstSize source count v).mp h).2.2.1

theorem strncpyS_rejects_dst (capacity : Nat) (dstSize : Int)
    (source : List Nat) (count : Int)
    (hge : -1 ≤ count)
    (hnoTrunc : ¬ (0 ≤ count ∧ count < (source.length : Int)))
    (hnotfit : ¬ strcpyFits capacity dstSize source) :
    strncpyS capacity dstSize source count = .error .out_of_range := by
  have h1 : ¬ count < -1 := by omega
  unfold strncpyS
  rw [if_neg h1, if_neg hnoTrunc,
    boundedSource_eq_self_after_checks source count h1 hnoTrunc]
  exact (strcpyS_error_iff capacity dstSize source).mpr hnotfit

theorem strncpyS_examples :
    strncpyS 8 8 [1, 2, 3] (-1) = .ok 3 ∧
    strncpyS 8 8 [1, 2, 3] 5 = .ok 3 ∧
    strncpyS 8 8 [1, 2, 3] 3 = .ok 3 ∧
    strncpyS 8 8 [1, 2, 3] 2 = .error .out_of_range ∧
    strncpyS 8 8 [1, 2, 3] (-2) = .error .invalid_input ∧
    strncpyS 2 8 [1, 2, 3] (-1) = .error .out_of_range := by decide

/-- Suffix tail chosen by `strncat_s` for a count. -/
def strncatTail (suffix : List Nat) (count : Int) : List Nat :=
  if 0 ≤ count ∧ (suffix.length : Int) > count then
    suffix.take count.toNat
  else suffix

/-- Result-kind model of `cstring_strncat_s` (base prefix passed explicitly). -/
def strncatS (capacity : Nat) (dstSize : Int) (base suffix : List Nat)
    (count : Int) : Result Nat ErrorKind :=
  if dstSize ≤ 0 then .error .out_of_range
  else if count ≥ dstSize then .error .out_of_range
  else
    let combined := base ++ strncatTail suffix count
    strcpyS capacity dstSize combined

theorem strncatTail_of_neg (suffix : List Nat) (count : Int) (h : count < 0) :
    strncatTail suffix count = suffix := by
  have hc : ¬ (0 ≤ count ∧ (suffix.length : Int) > count) := by omega
  simp [strncatTail, hc]

theorem strncatTail_of_truncate (suffix : List Nat) (count : Int)
    (h0 : 0 ≤ count) (hgt : (suffix.length : Int) > count) :
    strncatTail suffix count = suffix.take count.toNat := by
  have hc : 0 ≤ count ∧ (suffix.length : Int) > count := ⟨h0, hgt⟩
  simp [strncatTail, hc]

theorem strncatTail_of_not_truncate (suffix : List Nat) (count : Int)
    (h : ¬ (0 ≤ count ∧ (suffix.length : Int) > count)) :
    strncatTail suffix count = suffix := by
  simp [strncatTail, h]

theorem strncatTail_length_le (suffix : List Nat) (count : Int) :
    (strncatTail suffix count).length ≤ suffix.length := by
  unfold strncatTail
  by_cases h : 0 ≤ count ∧ (suffix.length : Int) > count
  · rw [if_pos h, List.length_take]
    omega
  · rw [if_neg h]
    omega

theorem strncatTail_zero (suffix : List Nat) : strncatTail suffix 0 = [] := by
  unfold strncatTail
  by_cases h : (suffix.length : Int) > 0
  · have hc : 0 ≤ (0 : Int) ∧ (suffix.length : Int) > 0 := ⟨by decide, h⟩
    rw [if_pos hc]
    simp
  · have hc : ¬ (0 ≤ (0 : Int) ∧ (suffix.length : Int) > 0) := by
      intro hh; exact h hh.2
    rw [if_neg hc]
    have hzero : suffix.length = 0 := by omega
    exact List.eq_nil_of_length_eq_zero hzero

theorem strncatS_rejects_zero_size (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int) (h : dstSize ≤ 0) :
    strncatS capacity dstSize base suffix count = .error .out_of_range := by
  simp [strncatS, h]

theorem strncatS_rejects_count_ge (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int) (h : count ≥ dstSize) :
    strncatS capacity dstSize base suffix count = .error .out_of_range := by
  by_cases h1 : dstSize ≤ 0
  · simp [strncatS, h1]
  · simp [strncatS, h1, h]

theorem strncatS_tail_neg (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int)
    (hpos : 0 < dstSize) (hneg : count < 0) :
    strncatS capacity dstSize base suffix count =
      strcpyS capacity dstSize (base ++ suffix) := by
  have h1 : ¬ dstSize ≤ 0 := by omega
  have h2 : ¬ count ≥ dstSize := by omega
  unfold strncatS
  rw [if_neg h1, if_neg h2]
  dsimp only
  rw [strncatTail_of_neg suffix count hneg]

theorem strncatS_ok_iff (capacity : Nat) (dstSize : Int) (base suffix : List Nat)
    (count : Int) (v : Nat) :
    strncatS capacity dstSize base suffix count = .ok v ↔
      0 < dstSize ∧ count < dstSize ∧
      strcpyFits capacity dstSize (base ++ strncatTail suffix count) ∧
      v = (base ++ strncatTail suffix count).length := by
  unfold strncatS
  by_cases h1 : dstSize ≤ 0
  · have hpos : ¬ 0 < dstSize := by omega
    simp [strncatS, h1, hpos]
  · have hpos : 0 < dstSize := by omega
    by_cases h2 : count ≥ dstSize
    · have hlt : ¬ count < dstSize := by omega
      simp [strncatS, h1, h2, hpos, hlt]
    · have hlt : count < dstSize := by omega
      rw [if_neg h1, if_neg h2]
      dsimp only
      rw [strcpyS_ok_iff capacity dstSize
        (base ++ strncatTail suffix count) v]
      simp [hpos, hlt]

theorem strncatS_ok_value (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int) (v : Nat)
    (h : strncatS capacity dstSize base suffix count = .ok v) :
    v = (base ++ strncatTail suffix count).length :=
  ((strncatS_ok_iff capacity dstSize base suffix count v).mp h).2.2.2

theorem strncatS_ok_count_lt (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int) (v : Nat)
    (h : strncatS capacity dstSize base suffix count = .ok v) :
    count < dstSize :=
  ((strncatS_ok_iff capacity dstSize base suffix count v).mp h).2.1

theorem strncatS_ok_fits (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int) (v : Nat)
    (h : strncatS capacity dstSize base suffix count = .ok v) :
    strcpyFits capacity dstSize (base ++ strncatTail suffix count) :=
  ((strncatS_ok_iff capacity dstSize base suffix count v).mp h).2.2.1

theorem strncatS_ok_dst_positive (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int) (v : Nat)
    (h : strncatS capacity dstSize base suffix count = .ok v) :
    0 < dstSize :=
  ((strncatS_ok_iff capacity dstSize base suffix count v).mp h).1

theorem strncatS_rejects_nonfit (capacity : Nat) (dstSize : Int)
    (base suffix : List Nat) (count : Int)
    (hpos : 0 < dstSize) (hlt : count < dstSize)
    (hnotfit : ¬ strcpyFits capacity dstSize (base ++ strncatTail suffix count)) :
    strncatS capacity dstSize base suffix count = .error .out_of_range := by
  have h1 : ¬ dstSize ≤ 0 := by omega
  have h2 : ¬ count ≥ dstSize := by omega
  unfold strncatS
  rw [if_neg h1, if_neg h2]
  dsimp only
  exact (strcpyS_error_iff capacity dstSize
    (base ++ strncatTail suffix count)).mpr hnotfit

theorem strncatS_examples :
    strncatS 8 8 [65, 66] [67, 68, 69] 2 = .ok 4 ∧
    strncatS 8 8 [65, 66] [67, 68, 69] (-1) = .ok 5 ∧
    strncatS 8 8 [65, 66] [67, 68, 69] 3 = .ok 5 ∧
    strncatS 8 8 [65, 66] [67, 68, 69] 0 = .ok 2 ∧
    strncatS 8 4 [65, 66] [67, 68, 69] 4 = .error .out_of_range ∧
    strncatS 8 0 [65, 66] [67, 68, 69] (-1) = .error .out_of_range := by decide

/-! ## `bytes_to_text_prefix` -/

/-- Prefix of a byte list before the first zero byte. -/
def bytesToTextPrefix : List Nat → List Nat
  | [] => []
  | b :: rest => if b = 0 then [] else b :: bytesToTextPrefix rest

theorem bytesToTextPrefix_nil : bytesToTextPrefix [] = [] := rfl

theorem bytesToTextPrefix_cons_zero (rest : List Nat) :
    bytesToTextPrefix (0 :: rest) = [] := by
  simp [bytesToTextPrefix]

theorem bytesToTextPrefix_cons_nonzero (b : Nat) (rest : List Nat)
    (h : b ≠ 0) :
    bytesToTextPrefix (b :: rest) = b :: bytesToTextPrefix rest := by
  simp [bytesToTextPrefix, h]

theorem bytesToTextPrefix_no_zero (data : List Nat) (b : Nat)
    (hb : b ∈ bytesToTextPrefix data) : b ≠ 0 := by
  induction data with
  | nil => simp [bytesToTextPrefix] at hb
  | cons a rest ih =>
      by_cases ha : a = 0
      · rw [ha, bytesToTextPrefix_cons_zero] at hb
        simp at hb
      · rw [bytesToTextPrefix_cons_nonzero a rest ha] at hb
        simp only [List.mem_cons] at hb
        rcases hb with rfl | hb
        · exact ha
        · exact ih hb

theorem bytesToTextPrefix_length_le (data : List Nat) :
    (bytesToTextPrefix data).length ≤ data.length := by
  induction data with
  | nil => simp [bytesToTextPrefix]
  | cons a rest ih =>
      by_cases ha : a = 0
      · rw [ha, bytesToTextPrefix_cons_zero]
        simp
      · rw [bytesToTextPrefix_cons_nonzero a rest ha]
        simp only [List.length_cons]
        omega

theorem bytesToTextPrefix_eq_self_of_no_zero (data : List Nat)
    (h : ∀ b ∈ data, b ≠ 0) : bytesToTextPrefix data = data := by
  induction data with
  | nil => rfl
  | cons a rest ih =>
      have ha : a ≠ 0 := h a (by simp)
      have hrest : ∀ b ∈ rest, b ≠ 0 := by
        intro b hb; exact h b (by simp [hb])
      rw [bytesToTextPrefix_cons_nonzero a rest ha, ih hrest]

theorem bytesToTextPrefix_decomp (data : List Nat) :
    ∃ rest, data = bytesToTextPrefix data ++ rest ∧
      (rest = [] ∨ ∃ r, rest = 0 :: r) := by
  induction data with
  | nil => exact ⟨[], by simp [bytesToTextPrefix], Or.inl rfl⟩
  | cons a rest ih =>
      by_cases ha : a = 0
      · rw [ha]
        refine ⟨0 :: rest, ?_, Or.inr ⟨rest, rfl⟩⟩
        rw [bytesToTextPrefix_cons_zero]
        simp
      · obtain ⟨tail, htail, hshape⟩ := ih
        refine ⟨tail, ?_, hshape⟩
        rw [bytesToTextPrefix_cons_nonzero a rest ha]
        simp only [List.cons_append]
        rw [← htail]

theorem bytesToTextPrefix_append_zero_of_no_zero (xs rest : List Nat)
    (h : ∀ b ∈ xs, b ≠ 0) :
    bytesToTextPrefix (xs ++ 0 :: rest) = xs := by
  induction xs with
  | nil => rfl
  | cons a as ih =>
      have ha : a ≠ 0 := h a (by simp)
      have hrest : ∀ b ∈ as, b ≠ 0 := by
        intro b hb; exact h b (by simp [hb])
      rw [List.cons_append, bytesToTextPrefix_cons_nonzero a (as ++ 0 :: rest) ha,
        ih hrest]

theorem bytesToTextPrefix_append_of_mem_zero (xs ys : List Nat)
    (h : 0 ∈ xs) :
    bytesToTextPrefix (xs ++ ys) = bytesToTextPrefix xs := by
  induction xs with
  | nil => simp at h
  | cons a as ih =>
      by_cases ha : a = 0
      · subst ha
        rw [List.cons_append, bytesToTextPrefix_cons_zero,
          bytesToTextPrefix_cons_zero]
      · have hmem : 0 ∈ as := by
          rw [List.mem_cons] at h
          rcases h with h | h
          · exact absurd h.symm ha
          · exact h
        rw [List.cons_append, bytesToTextPrefix_cons_nonzero a (as ++ ys) ha,
          bytesToTextPrefix_cons_nonzero a as ha, ih hmem]

theorem bytesToTextPrefix_append_of_not_mem_zero (xs ys : List Nat)
    (h : 0 ∉ xs) :
    bytesToTextPrefix (xs ++ ys) = xs ++ bytesToTextPrefix ys := by
  induction xs with
  | nil => simp [bytesToTextPrefix]
  | cons a as ih =>
      have ha : a ≠ 0 := by
        intro h0; subst h0; exact h (by simp)
      have hnot : 0 ∉ as := by
        intro hm; exact h (by simp [hm])
      rw [List.cons_append]
      rw [bytesToTextPrefix_cons_nonzero a (as ++ ys) ha]
      rw [ih hnot]
      rfl

theorem bytesToTextPrefix_eq_take_strcspn (data : List Nat) :
    bytesToTextPrefix data = data.take (strcspn data [0]) := by
  induction data with
  | nil => simp [bytesToTextPrefix, strcspn, indexAny, firstIndex]
  | cons a rest ih =>
      by_cases ha : a = 0
      · subst ha
        have hmem : (0 : Nat) ∈ ([0] : List Nat) := by simp
        rw [bytesToTextPrefix_cons_zero, strcspn_cons, if_pos hmem]
        simp
      · have hnot : a ∉ ([0] : List Nat) := by
          intro hm; apply ha; simpa using hm
        rw [bytesToTextPrefix_cons_nonzero a rest ha, strcspn_cons, if_neg hnot]
        have htake : (a :: rest).take (1 + strcspn rest [0]) =
            a :: rest.take (strcspn rest [0]) := by
          rw [show 1 + strcspn rest [0] = strcspn rest [0] + 1 by omega,
            List.take_succ_cons]
        rw [htake, ih]

theorem bytesToTextPrefix_length_eq_strcspn (data : List Nat) :
    (bytesToTextPrefix data).length = strcspn data [0] := by
  rw [bytesToTextPrefix_eq_take_strcspn, List.length_take]
  have hle := strcspn_le_length data [0]
  omega

theorem bytesToTextPrefix_examples :
    bytesToTextPrefix [] = [] ∧
    bytesToTextPrefix [65, 66, 0, 67] = [65, 66] ∧
    bytesToTextPrefix [0, 65] = [] ∧
    bytesToTextPrefix [65, 66] = [65, 66] ∧
    (bytesToTextPrefix [65, 0, 66]).length = 1 := by decide

end XDesign.Stdlib.CString
