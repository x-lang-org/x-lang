/-
  XDesign.StdlibStringsUnicodeMore
  ---------------------------------
  Deepening models and proofs for still-unmodelled pure helpers in the
  stage0-closure modules `stdlib/core/text/strings.x` and
  `stdlib/core/text/unicode.x`.

  Covered here (not already present in `StdlibStrings.lean`,
  `StdlibText2.lean` or `StdlibUnicodeData16.lean`):

    * `strings.x:1067-1096`  ASCII-whitespace trimming and its agreement with
      Unicode `strings_trim*` on ASCII text.
    * `strings.x:973-1065`  ASCII case-insensitive compare / prefix / suffix /
      find helpers.
    * `strings.x:1312-1336` `strings_replace_last` via the last occurrence.
    * `strings.x:799-925`   predicate indexing (`strings_index_func`), predicate
      membership, `strings_map` and `strings_is_ascii`.
    * `strings.x:1338-1346` `strings_split_ascii_whitespace` and agreement of
      predicate-based `fields` on ASCII text.
    * `unicode.x:51-87`     `unicode_category` choice enum mapping,
      `unicode_is_alphanumeric`, and upper/lower/titlecase predicates.

  Modeling conventions
  * Strings are `List Nat` of Unicode scalar values.  Runtime failures on
    negative counts or empty separators are outside the `Nat` model.
  * ASCII case-insensitive helpers are modelled by applying the verified
    pointwise `asciiLowerMap` to the existing search/compare/prefix primitives.
    Since `asciiLowerMap` preserves length and maps elementwise, this has exactly
    the per-scalar `unicode.ascii_to_lower` comparison behavior of the source
    loops.
  * `unicode_category` is modelled by a 29-entry `UnicodeCategory` table plus
    the source `unassigned` fallback.  The generated Unicode 16.0.0 data lookup
    itself is already modelled in `StdlibUnicodeData16.lean`.
  * Lean 4.37.1 core only (no Mathlib).  All proofs are checked terms built
    from core tactics and the standard core foundation; no placeholders or
    kernel bypasses are used.
-/
import XDesign.StdlibStrings
import XDesign.StdlibText2

namespace XDesign.Stdlib.StringsUnicodeMore

open XDesign.Stdlib.Strings
open XDesign.Stdlib.Text2

/-! ## ASCII-whitespace trimming (`strings.x:1067`–`1096`) -/

/-- `strings_trim_ascii_start` (`strings.x:1068`). -/
def trimAsciiStart (text : List Nat) : List Nat :=
  trimStart uniIsAsciiWhitespace text

/-- `strings_trim_ascii_end` (`strings.x:1081`). -/
def trimAsciiEnd (text : List Nat) : List Nat :=
  trimEnd uniIsAsciiWhitespace text

/-- `strings_trim_ascii` (`strings.x:1093`). -/
def trimAscii (text : List Nat) : List Nat :=
  trim uniIsAsciiWhitespace text

/-- On ASCII scalars, the Unicode whitespace table of `strings_is_space`
    (`strings.x:28`) is exactly the ASCII whitespace set of
    `unicode_is_ascii_whitespace` (`unicode.x:260`). -/
theorem isSpace_eq_uniIsAsciiWhitespace_of_lt_128 (c : Nat) (hc : c < 128) :
    isSpace c = uniIsAsciiWhitespace c := by
  apply bool_eq_of_iff
  rw [isSpace_true_iff]
  unfold uniIsAsciiWhitespace
  simp only [decide_eq_true_eq]
  constructor
  · intro h
    rcases h with h | ⟨h1, h2⟩ | h | h | h | h | h | h | h | h | h
    · exact Or.inl h
    · exact Or.inr ⟨h1, h2⟩
    all_goals omega
  · rintro (h | ⟨h1, h2⟩)
    · exact Or.inl h
    · exact Or.inr (Or.inl ⟨h1, h2⟩)

/-- Pointwise agreement transfers to `dropWhileP` on any list whose elements
    satisfy the agreement hypothesis. -/
theorem dropWhileP_eq_of_agree (p q : Nat → Bool) (xs : List Nat)
    (h : ∀ c ∈ xs, p c = q c) :
    dropWhileP p xs = dropWhileP q xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      have hx : p x = q x := h x (by simp)
      have hrest : ∀ c ∈ xs, p c = q c := fun c hc => h c (by simp [hc])
      by_cases hp : p x = true
      · have hq : q x = true := by rw [← hx]; exact hp
        rw [dropWhileP_cons_true p x xs hp, dropWhileP_cons_true q x xs hq]
        exact ih hrest
      · have hpf : p x = false := by
          cases hv : p x with
          | false => rfl
          | true => exact absurd hv hp
        have hqf : q x = false := by rw [← hx]; exact hpf
        rw [dropWhileP_cons_false p x xs hpf, dropWhileP_cons_false q x xs hqf]

theorem trimAsciiStart_length_le (text : List Nat) :
    (trimAsciiStart text).length ≤ text.length :=
  trimStart_length_le uniIsAsciiWhitespace text

theorem trimAsciiEnd_length_le (text : List Nat) :
    (trimAsciiEnd text).length ≤ text.length :=
  trimEnd_length_le uniIsAsciiWhitespace text

theorem trimAscii_length_le (text : List Nat) :
    (trimAscii text).length ≤ text.length :=
  trim_length_le uniIsAsciiWhitespace text

theorem trimAscii_idem (text : List Nat) :
    trimAscii (trimAscii text) = trimAscii text :=
  trim_idem uniIsAsciiWhitespace text

theorem trimAscii_all (text : List Nat)
    (h : ∀ c ∈ text, uniIsAsciiWhitespace c = true) :
    trimAscii text = [] :=
  trim_all uniIsAsciiWhitespace text h

/-- On ASCII text, `strings_trim_start` (Unicode whitespace) and
    `strings_trim_ascii_start` behave identically. -/
theorem trimAsciiStart_eq_trimStart_space_of_ascii (text : List Nat)
    (h : ∀ c ∈ text, c < 128) :
    trimStart isSpace text = trimAsciiStart text := by
  unfold trimAsciiStart trimStart
  apply dropWhileP_eq_of_agree
  intro c hc
  exact isSpace_eq_uniIsAsciiWhitespace_of_lt_128 c (h c hc)

/-- On ASCII text, `strings_trim_end` and `strings_trim_ascii_end` agree. -/
theorem trimAsciiEnd_eq_trimEnd_space_of_ascii (text : List Nat)
    (h : ∀ c ∈ text, c < 128) :
    trimEnd isSpace text = trimAsciiEnd text := by
  unfold trimAsciiEnd trimEnd
  have hrev : ∀ c ∈ text.reverse, c < 128 :=
    fun c hc => h c (List.mem_reverse.mp hc)
  have hdrop : dropWhileP isSpace text.reverse =
      dropWhileP uniIsAsciiWhitespace text.reverse := by
    apply dropWhileP_eq_of_agree
    intro c hc
    exact isSpace_eq_uniIsAsciiWhitespace_of_lt_128 c (hrev c hc)
  rw [hdrop]

/-- On ASCII text, `strings_trim` and `strings_trim_ascii` agree. -/
theorem trimAscii_eq_trim_space_of_ascii (text : List Nat)
    (h : ∀ c ∈ text, c < 128) :
    trim isSpace text = trimAscii text := by
  have hstart :
      trimStart isSpace text = trimStart uniIsAsciiWhitespace text :=
    trimAsciiStart_eq_trimStart_space_of_ascii text h
  have hmem : ∀ c ∈ trimStart uniIsAsciiWhitespace text, c < 128 := by
    rcases trimStart_split uniIsAsciiWhitespace text with ⟨r, hr, _⟩
    intro c hc
    have hcs : c ∈ text := by
      rw [hr]
      exact List.mem_append.mpr (Or.inr hc)
    exact h c hcs
  unfold trimAscii trim
  rw [hstart]
  exact trimAsciiEnd_eq_trimEnd_space_of_ascii
    (trimStart uniIsAsciiWhitespace text) hmem

theorem trimAscii_examples :
    trimAsciiStart [32, 9, 97, 32, 98, 10] = [97, 32, 98, 10] ∧
    trimAsciiEnd [32, 9, 97, 32, 98, 10] = [32, 9, 97, 32, 98] ∧
    trimAscii [32, 9, 97, 32, 98, 10] = [97, 32, 98] := by
  decide

/-! ## ASCII case-insensitive helpers (`strings.x:973`–`1065`) -/

/-- `strings_compare_ignore_ascii_case` (`strings.x:975`): compare after
    ASCII-lowercasing both operands. -/
def compareIgnoreAsciiCase (a b : List Nat) : Int :=
  compareList (asciiLowerMap a) (asciiLowerMap b)

/-- `strings_starts_with_ignore_ascii_case` (`strings.x:1004`). -/
def startsWithIgnoreAsciiCase (text pre : List Nat) : Bool :=
  startsWith (asciiLowerMap text) (asciiLowerMap pre)

/-- `strings_ends_with_ignore_ascii_case` (`strings.x:1020`). -/
def endsWithIgnoreAsciiCase (text suffix : List Nat) : Bool :=
  endsWith (asciiLowerMap text) (asciiLowerMap suffix)

/-- `strings_find_ignore_ascii_case` (`strings.x:1039`). -/
def findIgnoreAsciiCase (text needle : List Nat) : Option Nat :=
  find (asciiLowerMap text) (asciiLowerMap needle)

theorem compareIgnoreAsciiCase_eq_zero_iff (a b : List Nat) :
    compareIgnoreAsciiCase a b = 0 ↔ equalIgnoreAsciiCase a b = true := by
  unfold compareIgnoreAsciiCase
  rw [compareList_eq_zero_iff, equalIgnoreAsciiCase_iff]
  constructor
  · intro h
    have hlen : a.length = b.length := by
      have hl := congrArg List.length h
      rw [asciiLowerMap_length, asciiLowerMap_length] at hl
      exact hl
    exact ⟨hlen, h⟩
  · intro h
    exact h.2

theorem compareIgnoreAsciiCase_self (a : List Nat) :
    compareIgnoreAsciiCase a a = 0 := by
  unfold compareIgnoreAsciiCase
  exact compareList_self (asciiLowerMap a)

theorem compareIgnoreAsciiCase_neg (a b : List Nat) :
    compareIgnoreAsciiCase a b = - compareIgnoreAsciiCase b a := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => rfl
      | cons y ys => rfl
  | cons x xs ih =>
      cases b with
      | nil => rfl
      | cons y ys =>
          unfold compareIgnoreAsciiCase
          simp only [asciiLowerMap, List.map_cons, compareList]
          by_cases hlt : asciiLowerCode x < asciiLowerCode y
          · have h2 : ¬ (asciiLowerCode y < asciiLowerCode x) := by omega
            have h3 : asciiLowerCode y > asciiLowerCode x := by omega
            rw [ite_eq_left hlt, ite_eq_right h2, ite_eq_left h3]
          · by_cases hgt : asciiLowerCode x > asciiLowerCode y
            · have h2 : asciiLowerCode y < asciiLowerCode x := hgt
              have h3 : ¬ (asciiLowerCode y > asciiLowerCode x) := by omega
              rw [ite_eq_right hlt, ite_eq_left hgt, ite_eq_left h2]
              decide
            · have h2 : ¬ (asciiLowerCode y < asciiLowerCode x) := by omega
              have h3 : ¬ (asciiLowerCode y > asciiLowerCode x) := by omega
              rw [ite_eq_right hlt, ite_eq_right hgt, ite_eq_right h2,
                ite_eq_right h3]
              exact ih ys

theorem startsWithIgnoreAsciiCase_true_iff (text pre : List Nat) :
    startsWithIgnoreAsciiCase text pre = true ↔
      ∃ r, asciiLowerMap text = asciiLowerMap pre ++ r := by
  unfold startsWithIgnoreAsciiCase
  exact startsWith_true_iff (asciiLowerMap text) (asciiLowerMap pre)

theorem startsWithIgnoreAsciiCase_append (pre rest : List Nat) :
    startsWithIgnoreAsciiCase (pre ++ rest) pre = true := by
  unfold startsWithIgnoreAsciiCase
  exact (startsWith_true_iff _ _).2
    ⟨asciiLowerMap rest, by simp [asciiLowerMap, List.map_append]⟩

theorem startsWithIgnoreAsciiCase_of_startsWith (text pre : List Nat)
    (h : startsWith text pre = true) :
    startsWithIgnoreAsciiCase text pre = true := by
  rcases (startsWith_true_iff text pre).1 h with ⟨r, rfl⟩
  exact startsWithIgnoreAsciiCase_append pre r

theorem endsWithIgnoreAsciiCase_true_iff (text suffix : List Nat) :
    endsWithIgnoreAsciiCase text suffix = true ↔
      ∃ r, asciiLowerMap text = r ++ asciiLowerMap suffix := by
  unfold endsWithIgnoreAsciiCase
  exact endsWith_true_iff (asciiLowerMap text) (asciiLowerMap suffix)

theorem endsWithIgnoreAsciiCase_append (rest suffix : List Nat) :
    endsWithIgnoreAsciiCase (rest ++ suffix) suffix = true := by
  unfold endsWithIgnoreAsciiCase
  exact (endsWith_true_iff _ _).2
    ⟨asciiLowerMap rest, by simp [asciiLowerMap, List.map_append]⟩

theorem endsWithIgnoreAsciiCase_of_endsWith (text suffix : List Nat)
    (h : endsWith text suffix = true) :
    endsWithIgnoreAsciiCase text suffix = true := by
  rcases (endsWith_true_iff text suffix).1 h with ⟨r, rfl⟩
  exact endsWithIgnoreAsciiCase_append r suffix

theorem findIgnoreAsciiCase_some_iff (text needle : List Nat) (k : Nat) :
    findIgnoreAsciiCase text needle = some k ↔
      k ≤ text.length ∧ k + needle.length ≤ text.length ∧
      matchesAt (asciiLowerMap text) (asciiLowerMap needle) k = true ∧
      ∀ j, j < k →
        matchesAt (asciiLowerMap text) (asciiLowerMap needle) j = false := by
  unfold findIgnoreAsciiCase
  simpa [asciiLowerMap_length] using
    find_some_iff (asciiLowerMap text) (asciiLowerMap needle) k

theorem findIgnoreAsciiCase_none_iff (text needle : List Nat) :
    findIgnoreAsciiCase text needle = none ↔
      ∀ j, j + needle.length ≤ text.length →
        matchesAt (asciiLowerMap text) (asciiLowerMap needle) j = false := by
  unfold findIgnoreAsciiCase
  simpa [asciiLowerMap_length] using
    find_none_iff (asciiLowerMap text) (asciiLowerMap needle)

theorem findIgnoreAsciiCase_empty (text : List Nat) :
    findIgnoreAsciiCase text [] = some 0 := by
  simp [findIgnoreAsciiCase, find, findFrom, asciiLowerMap]

theorem findIgnoreAsciiCase_self (text : List Nat) :
    findIgnoreAsciiCase text text = some 0 := by
  rw [findIgnoreAsciiCase_some_iff]
  refine ⟨Nat.zero_le _, by simp, ?_, ?_⟩
  · simpa using matchesAt_append_self [] (asciiLowerMap text) []
  · intro j hj; omega

theorem ignoreCase_examples :
    compareIgnoreAsciiCase (csx "aBc") (csx "AbC") = 0 ∧
    compareIgnoreAsciiCase (csx "abc") (csx "abd") = -1 ∧
    startsWithIgnoreAsciiCase (csx "HeLLo") (csx "he") = true ∧
    startsWithIgnoreAsciiCase (csx "HeLLo") (csx "hey") = false ∧
    endsWithIgnoreAsciiCase (csx "HeLLo") (csx "LO") = true ∧
    endsWithIgnoreAsciiCase (csx "HeLLo") (csx "XL") = false ∧
    findIgnoreAsciiCase (csx "xxABCyy") (csx "abc") = some 2 ∧
    findIgnoreAsciiCase (csx "xxABCyy") (csx "abd") = none := by
  decide

/-! ## Last-occurrence replacement (`strings_replace_last`, `strings.x:1312`–`1336`) -/

/-- `strings_replace_last` (`strings.x:1312`): replace the last occurrence of
    `old`, or return the text unchanged when `old` is absent.  The source
    requires `old ≠ []`; the model is total. -/
def replaceLast (text old repl : List Nat) : List Nat :=
  match lastIndex text old with
  | none => text
  | some idx => text.take idx ++ repl ++ text.drop (idx + old.length)

theorem replaceLast_not_found (text old repl : List Nat)
    (h : lastIndex text old = none) : replaceLast text old repl = text := by
  unfold replaceLast
  rw [h]

theorem replaceLast_cutLast (text old repl a b : List Nat)
    (h : cutLast text old = some (a, b)) :
    replaceLast text old repl = a ++ repl ++ b := by
  unfold cutLast at h
  cases hl : lastIndex text old with
  | none => simp [hl] at h
  | some idx =>
      simp [hl] at h
      rcases h with ⟨rfl, rfl⟩
      unfold replaceLast
      rw [hl]

theorem replaceLast_self (text old : List Nat) :
    replaceLast text old old = text := by
  unfold replaceLast
  cases hl : lastIndex text old with
  | none => rfl
  | some idx =>
      have hb := (lastIndex_some_iff text old idx).1 hl
      exact findFrom_decomp' text old idx hb.2.2.1

theorem replaceLast_append_old (t old repl : List Nat) :
    replaceLast (t ++ old) old repl = t ++ repl := by
  have hlast : lastIndex (t ++ old) old = some t.length := by
    rw [lastIndex_some_iff]
    refine ⟨by simp, by simp, ?_, ?_⟩
    · rw [matchesAt_true_iff]
      refine ⟨by simp, ?_⟩
      refine ⟨[], ?_⟩
      rw [List.drop_left]
      simp
    · intro j hj hle
      simp only [List.length_append] at hle
      omega
  unfold replaceLast
  simp only [hlast]
  have htake : List.take t.length (t ++ old) = t := List.take_left
  have hdrop : List.drop (t.length + old.length) (t ++ old) = [] := by
    rw [← List.length_append]
    exact List.drop_length
  rw [htake, hdrop]
  simp

theorem replaceLast_examples :
    replaceLast (csx "axbx") (csx "x") (csx "YY") = csx "axbYY" ∧
    replaceLast (csx "axbx") (csx "q") (csx "YY") = csx "axbx" ∧
    replaceLast (csx "aaaa") (csx "aa") (csx "b") = csx "aab" ∧
    replaceLast (csx "abc") (csx "abc") (csx "") = [] := by
  decide

/-! ## Predicate indexing, scalar map and ASCII test (`strings.x:799`–`925`) -/

/-- `strings_index_func` (`strings.x:801`): first scalar satisfying `p`. -/
def indexFunc (p : Nat → Bool) : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      if p x = true then some 0
      else
        match indexFunc p xs with
        | none => none
        | some i => some (i + 1)

/-- `strings_contains_func` (`strings.x:827`). -/
def containsFunc (p : Nat → Bool) (xs : List Nat) : Bool :=
  xs.any p

/-- `strings_map` (`strings.x:900`) as a total scalar map. -/
def mapStr (f : Nat → Nat) (xs : List Nat) : List Nat :=
  xs.map f

/-- `strings_is_ascii` (`strings.x:915`). -/
def isAsciiList (xs : List Nat) : Bool :=
  xs.all uniIsAscii

theorem indexFunc_some_iff (p : Nat → Bool) (xs : List Nat) (i : Nat) :
    indexFunc p xs = some i ↔
      i < xs.length ∧ p (xs.getD i 0) = true ∧
        ∀ j, j < i → p (xs.getD j 0) = false := by
  induction xs generalizing i with
  | nil => simp [indexFunc]
  | cons x xs ih =>
      by_cases hx : p x = true
      · have h0 : indexFunc p (x :: xs) = some 0 := by
          simp [indexFunc, hx]
        rw [h0]
        simp only [Option.some.injEq]
        constructor
        · intro hi
          subst hi
          refine ⟨by simp, ?_, ?_⟩
          · rw [List.getD_cons_zero]; exact hx
          · intro j hj; omega
        · rintro ⟨hlen, hp, hmin⟩
          by_cases hi0 : i = 0
          · exact hi0.symm
          · exfalso
            have hj := hmin 0 (by omega)
            rw [List.getD_cons_zero, hx] at hj
            exact absurd hj (by decide)
      · have hxf : p x = false := by
          cases hv : p x with
          | false => rfl
          | true => exact absurd hv hx
        have hstep : indexFunc p (x :: xs) =
            match indexFunc p xs with
            | none => none
            | some j => some (j + 1) := by
          simp [indexFunc, hx]
        rw [hstep]
        cases hrec : indexFunc p xs with
        | none =>
            dsimp only
            constructor
            · intro h; cases h
            · rintro ⟨hlen, hp, hmin⟩
              exfalso
              cases i with
              | zero =>
                  rw [List.getD_cons_zero, hxf] at hp
                  exact absurd hp (by decide)
              | succ i' =>
                  have hlen' : i' < xs.length := by simpa using hlen
                  have hp' : p (xs.getD i' 0) = true := by
                    rw [List.getD_cons_succ] at hp
                    exact hp
                  have hmin' : ∀ j, j < i' → p (xs.getD j 0) = false := by
                    intro j hj
                    have hcon := hmin (j + 1) (by omega)
                    rw [List.getD_cons_succ] at hcon
                    exact hcon
                  have hsome := (ih i').2 ⟨hlen', hp', hmin'⟩
                  rw [hrec] at hsome
                  cases hsome
        | some j =>
            dsimp only
            constructor
            · intro h
              have hij : j + 1 = i := Option.some.inj h
              have hi : i = j + 1 := hij.symm
              subst hi
              have hb := (ih j).1 hrec
              refine ⟨by simp [hb.1], ?_, ?_⟩
              · rw [List.getD_cons_succ]; exact hb.2.1
              · intro k hk
                cases k with
                | zero =>
                    rw [List.getD_cons_zero]
                    exact hxf
                | succ k' =>
                    rw [List.getD_cons_succ]
                    exact hb.2.2 k' (by omega)
            · rintro ⟨hlen, hp, hmin⟩
              cases i with
              | zero =>
                  rw [List.getD_cons_zero, hxf] at hp
                  exact absurd hp (by decide)
              | succ i' =>
                  have hp' : p (xs.getD i' 0) = true := by
                    rw [List.getD_cons_succ] at hp
                    exact hp
                  have hmin' : ∀ k, k < i' → p (xs.getD k 0) = false := by
                    intro k hk
                    have hcon := hmin (k + 1) (by omega)
                    rw [List.getD_cons_succ] at hcon
                    exact hcon
                  have hlen' : i' < xs.length := by simpa using hlen
                  have hsome := (ih i').2 ⟨hlen', hp', hmin'⟩
                  rw [hrec] at hsome
                  exact congrArg (fun k => some (k + 1)) (Option.some.inj hsome)

theorem indexFunc_none_iff (p : Nat → Bool) (xs : List Nat) :
    indexFunc p xs = none ↔ ∀ c ∈ xs, p c = false := by
  induction xs with
  | nil => simp [indexFunc]
  | cons x xs ih =>
      by_cases hx : p x = true
      · have h0 : indexFunc p (x :: xs) = some 0 := by
          simp [indexFunc, hx]
        rw [h0]
        constructor
        · intro h; cases h
        · intro hall
          have hxf := hall x (by simp)
          rw [hx] at hxf
          exact absurd hxf (by decide)
      · have hxf : p x = false := by
          cases hv : p x with
          | false => rfl
          | true => exact absurd hv hx
        have hstep : indexFunc p (x :: xs) =
            match indexFunc p xs with
            | none => none
            | some j => some (j + 1) := by
          simp [indexFunc, hx]
        rw [hstep]
        cases hrec : indexFunc p xs with
        | none =>
            dsimp only
            have hxs := ih.1 hrec
            constructor
            · intro _ c hc
              rcases List.mem_cons.mp hc with rfl | hc
              · exact hxf
              · exact hxs c hc
            · intro _; rfl
        | some j =>
            dsimp only
            constructor
            · intro h; cases h
            · intro hall
              have hxs : ∀ c ∈ xs, p c = false :=
                fun c hc => hall c (by simp [hc])
              have hn : indexFunc p xs = none := ih.2 hxs
              rw [hrec] at hn
              cases hn

theorem containsFunc_eq_indexFunc (p : Nat → Bool) (xs : List Nat) :
    containsFunc p xs = true ↔ ∃ i, indexFunc p xs = some i := by
  unfold containsFunc
  rw [List.any_eq_true]
  constructor
  · rintro ⟨c, hc, hpc⟩
    cases hi : indexFunc p xs with
    | none =>
        have hnone := (indexFunc_none_iff p xs).1 hi
        have hf := hnone c hc
        rw [hpc] at hf
        exact absurd hf (by decide)
    | some i => exact ⟨i, rfl⟩
  · rintro ⟨i, hi⟩
    have hb := (indexFunc_some_iff p xs i).1 hi
    have hlt := hb.1
    have hmem : xs.getD i 0 ∈ xs := by
      rw [List.getD_eq_getElem?_getD]
      rw [List.getElem?_eq_getElem hlt]
      exact List.getElem_mem hlt
    exact ⟨xs.getD i 0, hmem, hb.2.1⟩

theorem mapStr_length (f : Nat → Nat) (xs : List Nat) :
    (mapStr f xs).length = xs.length := by
  simp [mapStr]

theorem mapStr_comp (f g : Nat → Nat) (xs : List Nat) :
    mapStr f (mapStr g xs) = mapStr (fun x => f (g x)) xs := by
  simp [mapStr, List.map_map, Function.comp_def]

theorem mapStr_idem_of_idem (f : Nat → Nat) (xs : List Nat)
    (hf : ∀ c, f (f c) = f c) :
    mapStr f (mapStr f xs) = mapStr f xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      simp only [mapStr, List.map_cons] at ih ⊢
      rw [hf x, ih]

theorem isAsciiList_true_iff (xs : List Nat) :
    isAsciiList xs = true ↔ ∀ c ∈ xs, c ≤ 127 := by
  unfold isAsciiList
  rw [List.all_eq_true]
  constructor
  · intro h c hc
    have hc' := h c hc
    unfold uniIsAscii at hc'
    simpa using hc'
  · intro h c hc
    unfold uniIsAscii
    simp [h c hc]

theorem isAsciiList_examples :
    isAsciiList (csx "abc") = true ∧
    isAsciiList (csx "a中") = false ∧
    isAsciiList (csx "") = true := by
  decide

/-! ## ASCII-whitespace field splitting (`strings.x:1338`–`1346`) -/

/-- `strings_split_ascii_whitespace` (`strings.x:1344`). -/
def splitAsciiWhitespace (text : List Nat) : List (List Nat) :=
  fieldsFunc uniIsAsciiWhitespace text

theorem takeRun_eq_of_agree (p q : Nat → Bool) (xs : List Nat)
    (h : ∀ c ∈ xs, p c = q c) :
    takeRun p xs = takeRun q xs := by
  induction xs with
  | nil => rfl
  | cons c cs ih =>
      have hc : p c = q c := h c (by simp)
      have hrest : ∀ x ∈ cs, p x = q x := fun x hx => h x (by simp [hx])
      by_cases hp : p c = true
      · have hq : q c = true := by rw [← hc]; exact hp
        rw [takeRun_cons_sep p c cs hp, takeRun_cons_sep q c cs hq]
      · have hpf : p c = false := by
          cases hv : p c with
          | false => rfl
          | true => exact absurd hv hp
        have hqf : q c = false := by rw [← hc]; exact hpf
        rw [takeRun_cons_nonsep p c cs hpf, takeRun_cons_nonsep q c cs hqf]
        rw [ih hrest]

theorem fieldStep_eq_of_agree (p q : Nat → Bool) (s : List Nat)
    (h : ∀ c ∈ s, p c = q c) :
    fieldStep p s = fieldStep q s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hc : p c = q c := h c (by simp)
      have hrest : ∀ x ∈ cs, p x = q x := fun x hx => h x (by simp [hx])
      by_cases hp : p c = true
      · have hq : q c = true := by rw [← hc]; exact hp
        rw [fieldStep_skip_sep p c cs hp, fieldStep_skip_sep q c cs hq]
        exact ih hrest
      · have hpf : p c = false := by
          cases hv : p c with
          | false => rfl
          | true => exact absurd hv hp
        have hqf : q c = false := by rw [← hc]; exact hpf
        rw [fieldStep_nonsep p c cs hpf, fieldStep_nonsep q c cs hqf]
        rw [takeRun_eq_of_agree p q (c :: cs) h]

theorem fieldsFunc_eq_of_agree (p q : Nat → Bool) (s : List Nat)
    (h : ∀ c ∈ s, p c = q c) :
    fieldsFunc p s = fieldsFunc q s := by
  have haux : ∀ (fuel : Nat) (t : List Nat),
      (∀ c ∈ t, p c = q c) →
      fieldsAux p fuel t = fieldsAux q fuel t := by
    intro fuel
    induction fuel with
    | zero =>
        intro t _
        rfl
    | succ f ih =>
        intro t ht
        unfold fieldsAux
        have hstep := fieldStep_eq_of_agree p q t ht
        rw [hstep]
        cases hq : fieldStep q t with
        | none =>
            dsimp only
        | some pr =>
            rcases pr with ⟨piece, rest⟩
            dsimp only
            obtain ⟨_, _, pre, _, hcat, _⟩ :=
              fieldStep_some_fields q t piece rest hq
            have hrest : ∀ c ∈ rest, p c = q c := by
              intro c hc
              exact ht c (by
                rw [← hcat]
                simp [hc])
            rw [ih rest hrest]
  unfold fieldsFunc
  exact haux (s.length + 1) s h

theorem splitAsciiWhitespace_spec (text : List Nat) :
    ∀ f ∈ splitAsciiWhitespace text,
      f ≠ [] ∧ ∀ c ∈ f, uniIsAsciiWhitespace c = false :=
  fieldsFunc_spec uniIsAsciiWhitespace text

theorem splitAsciiWhitespace_eq_fieldsSpace_of_ascii (text : List Nat)
    (h : ∀ c ∈ text, c < 128) :
    splitAsciiWhitespace text = fieldsSpace text := by
  unfold splitAsciiWhitespace fieldsSpace
  exact (fieldsFunc_eq_of_agree isSpace uniIsAsciiWhitespace text
    (fun c hc => isSpace_eq_uniIsAsciiWhitespace_of_lt_128 c (h c hc))).symm

/-! ## Unicode category mapping, alphanumeric and case-category predicates
    (`unicode.x:18`–`87`, `:165`–`175`, `:280`–`284`) -/

/-- The 29 general categories of `choice UnicodeCategory` (`unicode.x:18`–`49`)
    plus the fallback `unassigned` value. -/
inductive UnicodeCategory where
  | uppercaseLetter | lowercaseLetter | titlecaseLetter | modifierLetter | otherLetter
  | nonspacingMark | spacingMark | enclosingMark
  | decimalNumber | letterNumber | otherNumber
  | connectorPunctuation | dashPunctuation | openPunctuation | closePunctuation
  | initialPunctuation | finalPunctuation | otherPunctuation
  | mathSymbol | currencySymbol | modifierSymbol | otherSymbol
  | spaceSeparator | lineSeparator | paragraphSeparator
  | control | format | surrogate | privateUse | unassigned
  deriving DecidableEq, Repr

/-- Category code table `0..28` of `unicode_category` (`unicode.x:55`–`87`). -/
def unicodeCategoryTable : List UnicodeCategory :=
  [.uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
   .nonspacingMark, .spacingMark, .enclosingMark,
   .decimalNumber, .letterNumber, .otherNumber,
   .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
   .initialPunctuation, .finalPunctuation, .otherPunctuation,
   .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol,
   .spaceSeparator, .lineSeparator, .paragraphSeparator,
   .control, .format, .surrogate, .privateUse]

/-- `unicode_category` (`unicode.x:55`) as table lookup with `unassigned` fallback. -/
def unicodeCategoryOf (code : Nat) : UnicodeCategory :=
  unicodeCategoryTable.getD code .unassigned

/-- `unicode_is_alphanumeric` (`unicode.x:282`): letter or number category. -/
def uniIsAlphanumericCode (cat : Nat) : Bool :=
  uniIsLetterCode cat || uniIsNumberCode cat

/-- `unicode_is_upper` (`unicode.x:165`): category `Lu`. -/
def uniIsUpperCode (cat : Nat) : Bool := decide (cat = 0)

/-- `unicode_is_lower` (`unicode.x:169`): category `Ll`. -/
def uniIsLowerCode (cat : Nat) : Bool := decide (cat = 1)

/-- `unicode_is_titlecase` (`unicode.x:173`): category `Lt`. -/
def uniIsTitlecaseCode (cat : Nat) : Bool := decide (cat = 2)

theorem unicodeCategoryOf_ge_29 (code : Nat) (h : 29 ≤ code) :
    unicodeCategoryOf code = .unassigned := by
  unfold unicodeCategoryOf
  rw [List.getD_eq_getElem?_getD]
  have hnone : unicodeCategoryTable[code]? = none :=
    List.getElem?_eq_none (by simp [unicodeCategoryTable]; omega)
  rw [hnone]
  rfl

theorem unicodeCategoryOf_examples :
    unicodeCategoryOf 0 = .uppercaseLetter ∧
    unicodeCategoryOf 1 = .lowercaseLetter ∧
    unicodeCategoryOf 8 = .decimalNumber ∧
    unicodeCategoryOf 22 = .spaceSeparator ∧
    unicodeCategoryOf 25 = .control ∧
    unicodeCategoryOf 27 = .surrogate ∧
    unicodeCategoryOf 28 = .privateUse ∧
    unicodeCategoryOf 29 = .unassigned ∧
    unicodeCategoryOf 100 = .unassigned := by
  decide

theorem uniIsAlphanumericCode_iff (cat : Nat) :
    uniIsAlphanumericCode cat = true ↔ cat ≤ 4 ∨ (8 ≤ cat ∧ cat ≤ 10) := by
  unfold uniIsAlphanumericCode
  rw [Bool.or_eq_true, uniIsLetterCode_iff, uniIsNumberCode_iff]

theorem uniIsAlphanumericCode_disjoint_punct (cat : Nat)
    (h : uniIsPunctuationCode cat = true) :
    uniIsAlphanumericCode cat = false := by
  have hp := (uniIsPunctuationCode_iff cat).1 h
  cases hv : uniIsAlphanumericCode cat with
  | false => rfl
  | true =>
      exfalso
      have ha := (uniIsAlphanumericCode_iff cat).1 hv
      omega

theorem uniUpperLowerTitle_iff (cat : Nat) :
    (uniIsUpperCode cat = true ↔ cat = 0) ∧
    (uniIsLowerCode cat = true ↔ cat = 1) ∧
    (uniIsTitlecaseCode cat = true ↔ cat = 2) := by
  simp [uniIsUpperCode, uniIsLowerCode, uniIsTitlecaseCode]

theorem uniUpperLowerTitle_imp_letter (cat : Nat)
    (h : uniIsUpperCode cat = true ∨ uniIsLowerCode cat = true ∨
      uniIsTitlecaseCode cat = true) :
    uniIsLetterCode cat = true := by
  unfold uniIsUpperCode uniIsLowerCode uniIsTitlecaseCode at h
  unfold uniIsLetterCode
  simp only [decide_eq_true_eq] at h ⊢
  omega

end XDesign.Stdlib.StringsUnicodeMore
