/-
  XDesign.Stdlib.Strings
  -----------------------
  Lean model and proofs for the TEXT/BYTES group of X's standard library:

    * `stdlib/core/text/strings.x`  (scalar-string search, split/join, trim, slice)
    * `stdlib/core/data/bytes.x`    (byte sequence basics, UTF-8 conversions)
    * `stdlib/core/text/utf8.x`     (UTF-16 codecs, replacement helpers, scalar count)
    * `stdlib/core/text/goutf8.x`   (Go unicode/utf8 compatibility)
    * `stdlib/core/text/goutf16.x`  (Go unicode/utf16 compatibility)
    * `stdlib/core/text/htmlescape.x` (escape/unescape roundtrip)
    * `stdlib/core/text/ascii_char.x`, `asctab.x` (ASCII helpers)

  Modeling conventions
  * An X `string` is an immutable sequence of Unicode scalar values, and lengths
    and indices in `strings.x` count scalars.  The model represents a string as
    `List Nat` of scalar values (not UTF-8 bytes).
  * An X `Bytes` value is a mutable byte sequence; the model represents it as
    `List Nat` with the side condition `ByteList` (every element < 256) where
    needed.  Mutation (`append`, `set`) is modeled functionally.
  * Scalar validity reuses `XDesign.Stdlib.Utf8.ValidScalar`, canonical UTF-8
    encoding reuses `Utf8.encodeScalar`, and byte decoding reuses
    `Utf8.decodeOne` / `Utf8.DecodesAll`.
  * Runtime failures (`_runtime_fail`) and out-of-range mutators are not
    modeled as exceptions: the model returns an arbitrary total value for those
    invalid calls and theorems state the corresponding preconditions.
  * Explicit simplifications (named-entity table, Windows-1252 table, signed
    `integer` negatives) are listed in `formal/ProofLedgerStrings.md`.
-/
import XDesign.StdlibUtf8

namespace XDesign.Stdlib.Strings

open XDesign.Stdlib.Utf8

/-! ## Generic list search helpers (shared by `strings.x` and `bytes.x`) -/

/-- Element-wise equality loop of `strings_matches_at` / `bytes_find`:
    compares `t` against `needle` from the head, returning `true` when every
    element of `needle` matched.  `List.drop start` is applied by the caller. -/
def matchesAux : List Nat → List Nat → Bool
  | _, [] => true
  | [], _ :: _ => false
  | x :: xs, y :: ys => (x == y) && matchesAux xs ys

theorem matchesAux_true_iff (t n : List Nat) :
    matchesAux t n = true ↔ ∃ r, t = n ++ r := by
  induction n generalizing t with
  | nil =>
    constructor
    · intro _; exact ⟨t, (List.nil_append t).symm⟩
    · intro _; cases t <;> rfl
  | cons y ys ih =>
    cases t with
    | nil => simp [matchesAux]
    | cons x xs =>
      show ((x == y) && matchesAux xs ys) = true ↔ ∃ r, x :: xs = (y :: ys) ++ r
      rw [Bool.and_eq_true, beq_iff_eq]
      constructor
      · rintro ⟨rfl, hrest⟩
        rcases (ih xs).1 hrest with ⟨r, hr⟩
        exact ⟨r, by simp [hr]⟩
      · rintro ⟨r, hr⟩
        cases r with
        | nil =>
          simp only [List.append_nil] at hr
          injection hr with hxy htail
          subst hxy; subst htail
          refine ⟨rfl, ?_⟩
          rw [ih xs]
          exact ⟨[], by simp⟩
        | cons z zs =>
          simp only [List.cons_append] at hr
          injection hr with hxy htail
          subst hxy
          refine ⟨rfl, ?_⟩
          rw [ih xs]
          exact ⟨z :: zs, htail⟩

theorem matchesAux_false_iff (t n : List Nat) :
    matchesAux t n = false ↔ ¬ ∃ r, t = n ++ r := by
  constructor
  · intro h ⟨r, hr⟩
    have h' := (matchesAux_true_iff t n).2 ⟨r, hr⟩
    rw [h] at h'
    exact Bool.false_ne_true h'
  · intro h
    cases hb : matchesAux t n with
    | false => rfl
    | true => exact absurd ((matchesAux_true_iff t n).1 hb) h

/-- `strings_matches_at` (`strings.x:44`): returns `true` when `needle` occurs
    at scalar/byte offset `start`. -/
def matchesAt (text needle : List Nat) (start : Nat) : Bool :=
  if start + needle.length > text.length then false
  else matchesAux (text.drop start) needle

theorem matchesAt_true_iff (text needle : List Nat) (start : Nat) :
    matchesAt text needle start = true ↔
      start + needle.length ≤ text.length ∧
        ∃ r, text.drop start = needle ++ r := by
  unfold matchesAt
  by_cases h : start + needle.length > text.length
  · simp only [h, ↓reduceIte]
    constructor
    · intro hf; cases hf
    · rintro ⟨hle, _⟩; omega
  · simp only [h, ↓reduceIte]
    rw [matchesAux_true_iff]
    constructor
    · rintro ⟨r, hr⟩; exact ⟨by omega, r, hr⟩
    · rintro ⟨_, r, hr⟩; exact ⟨r, hr⟩

theorem matchesAt_false_iff (text needle : List Nat) (start : Nat) :
    matchesAt text needle start = false ↔
      ¬ (start + needle.length ≤ text.length ∧
        ∃ r, text.drop start = needle ++ r) := by
  constructor
  · intro h ⟨hb, r, hr⟩
    have h' := (matchesAt_true_iff text needle start).2 ⟨hb, r, hr⟩
    rw [h] at h'; exact Bool.false_ne_true h'
  · intro h
    cases hb : matchesAt text needle start with
    | false => rfl
    | true => exact absurd ((matchesAt_true_iff text needle start).1 hb) h

theorem matchesAt_bounds (text needle : List Nat) (start : Nat)
    (h : matchesAt text needle start = true) :
    start + needle.length ≤ text.length :=
  ((matchesAt_true_iff text needle start).1 h).1

theorem matchesAt_false_of_gt (text needle : List Nat) (start : Nat)
    (h : start + needle.length > text.length) :
    matchesAt text needle start = false := by
  unfold matchesAt
  simp only [h, ↓reduceIte]

theorem matchesAt_append_self (a needle b : List Nat) :
    matchesAt (a ++ needle ++ b) needle a.length = true := by
  apply (matchesAt_true_iff _ _ _).2
  refine ⟨?_, b, ?_⟩
  · have h1 : (a ++ needle).length = a.length + needle.length := List.length_append
    have h2 : ((a ++ needle) ++ b).length = (a ++ needle).length + b.length :=
      List.length_append
    have h3 : a ++ needle ++ b = (a ++ needle) ++ b := rfl
    rw [h3, h2, h1]
    omega
  · rw [List.append_assoc, List.drop_left]

theorem matchesAt_nil (text : List Nat) (start : Nat) (h : start ≤ text.length) :
    matchesAt text [] start = true := by
  apply (matchesAt_true_iff _ _ _).2
  refine ⟨by omega, text.drop start, ?_⟩
  simp

/-- Substring occurrence: `needle` occurs in `text` starting at `k`. -/
theorem matchesAt_substr (text needle : List Nat) (k : Nat)
    (h : matchesAt text needle k = true) :
    ∃ p s, text = p ++ needle ++ s ∧ p.length = k := by
  rcases (matchesAt_true_iff text needle k).1 h with ⟨hb, r, hr⟩
  refine ⟨text.take k, r, ?_, ?_⟩
  · have htk := List.take_append_drop k text
    rw [hr] at htk
    rw [List.append_assoc]
    exact htk.symm
  · rw [List.length_take]; omega

/-! ### starts-with / ends-with (`strings.x:90`, `strings.x:97`) -/

/-- `strings_starts_with` (`strings.x:90`). -/
def startsWith (text pre : List Nat) : Bool :=
  if pre.length > text.length then false
  else matchesAt text pre 0

theorem startsWith_true_iff (text pre : List Nat) :
    startsWith text pre = true ↔ ∃ r, text = pre ++ r := by
  unfold startsWith
  by_cases h : pre.length > text.length
  · simp only [h, ↓reduceIte]
    constructor
    · intro hf; cases hf
    · rintro ⟨r, hr⟩
      have := List.length_append (as := pre) (bs := r)
      rw [← hr] at this
      omega
  · simp only [h, ↓reduceIte]
    rw [matchesAt_true_iff]
    simp only [List.drop_zero]
    constructor
    · rintro ⟨_, r, hr⟩; exact ⟨r, hr⟩
    · rintro ⟨r, hr⟩; exact ⟨by omega, r, hr⟩

theorem startsWith_false_iff (text pre : List Nat) :
    startsWith text pre = false ↔ ¬ ∃ r, text = pre ++ r := by
  constructor
  · intro h ⟨r, hr⟩
    have h' := (startsWith_true_iff text pre).2 ⟨r, hr⟩
    rw [h] at h'; exact Bool.false_ne_true h'
  · intro h
    cases hb : startsWith text pre with
    | false => rfl
    | true => exact absurd ((startsWith_true_iff text pre).1 hb) h

/-- `strings_ends_with` (`strings.x:97`). -/
def endsWith (text suf : List Nat) : Bool :=
  if suf.length > text.length then false
  else matchesAt text suf (text.length - suf.length)

theorem endsWith_true_iff (text suf : List Nat) :
    endsWith text suf = true ↔ ∃ r, text = r ++ suf := by
  unfold endsWith
  by_cases h : suf.length > text.length
  · simp only [h, ↓reduceIte]
    constructor
    · intro hf; cases hf
    · rintro ⟨r, hr⟩
      have := List.length_append (as := r) (bs := suf)
      rw [← hr] at this
      omega
  · simp only [h, ↓reduceIte]
    rw [matchesAt_true_iff]
    constructor
    · rintro ⟨_, q, hq⟩
      have hlen : (text.drop (text.length - suf.length)).length =
          text.length - (text.length - suf.length) := List.length_drop
      have hqlen : (suf ++ q).length = suf.length + q.length := List.length_append
      rw [hq, hqlen] at hlen
      have q0 : q.length = 0 := by omega
      have qnil : q = [] := List.eq_nil_of_length_eq_zero q0
      subst qnil
      rw [List.append_nil] at hq
      refine ⟨text.take (text.length - suf.length), ?_⟩
      calc
        text = text.take (text.length - suf.length) ++
                 text.drop (text.length - suf.length) :=
                 (List.take_append_drop _ _).symm
        _ = text.take (text.length - suf.length) ++ suf := by rw [hq]
    · rintro ⟨r, rfl⟩
      refine ⟨by omega, [], ?_⟩
      have hsub : (r ++ suf).length - suf.length = r.length := by
        rw [List.length_append]; omega
      rw [hsub, List.drop_left, List.append_nil]

theorem endsWith_false_iff (text suf : List Nat) :
    endsWith text suf = false ↔ ¬ ∃ r, text = r ++ suf := by
  constructor
  · intro h ⟨r, hr⟩
    have h' := (endsWith_true_iff text suf).2 ⟨r, hr⟩
    rw [h] at h'; exact Bool.false_ne_true h'
  · intro h
    cases hb : endsWith text suf with
    | false => rfl
    | true => exact absurd ((endsWith_true_iff text suf).1 hb) h

/-! ### first-occurrence search (`strings_find_from`, `strings_find`, `strings.x:58`) -/

/-- Countdown loop of `strings_find_from`: `findFromAux text needle start n`
    scans `start, start+1, ..., start+n-1`. -/
def findFromAux (text needle : List Nat) : Nat → Nat → Option Nat
  | _, 0 => none
  | start, n + 1 =>
      if matchesAt text needle start then some start
      else findFromAux text needle (start + 1) n

theorem findFromAux_some_iff (text needle : List Nat) (start n k : Nat) :
    findFromAux text needle start n = some k ↔
      start ≤ k ∧ k < start + n ∧ matchesAt text needle k = true ∧
      ∀ j, start ≤ j → j < k → matchesAt text needle j = false := by
  induction n generalizing start with
  | zero =>
    unfold findFromAux
    constructor
    · intro h; nomatch h
    · rintro ⟨_, hlt, _⟩; omega
  | succ n ih =>
    unfold findFromAux
    by_cases hm : matchesAt text needle start = true
    · simp only [hm, ↓reduceIte, Option.some.injEq]
      constructor
      · intro hk
        subst hk
        exact ⟨Nat.le_refl _, by omega, hm, fun j h1 h2 => by omega⟩
      · rintro ⟨h1, h2, h3, h4⟩
        have hne : ¬ start < k :=
          fun hlt => absurd hm (by rw [h4 start (Nat.le_refl _) hlt]; decide)
        omega
    · have hmfalse : matchesAt text needle start = false := by
        cases h : matchesAt text needle start with
        | false => rfl
        | true => exact absurd h hm
      simp only [hmfalse, Bool.false_eq_true, ↓reduceIte]
      rw [ih (start + 1)]
      constructor
      · rintro ⟨h1, h2, h3, h4⟩
        refine ⟨by omega, by omega, h3, ?_⟩
        intro j hj1 hj2
        by_cases hje : j = start
        · subst hje; exact hmfalse
        · exact h4 j (by omega) hj2
      · rintro ⟨h1, h2, h3, h4⟩
        have hkne : k ≠ start := by
          intro hk; subst hk; exact hm h3
        refine ⟨by omega, by omega, h3, ?_⟩
        intro j hj1 hj2
        exact h4 j (by omega) hj2

theorem findFromAux_none_iff (text needle : List Nat) (start n : Nat) :
    findFromAux text needle start n = none ↔
      ∀ j, start ≤ j → j < start + n → matchesAt text needle j = false := by
  induction n generalizing start with
  | zero =>
    unfold findFromAux
    constructor
    · intro _ j h1 h2; omega
    · intro _; rfl
  | succ n ih =>
    unfold findFromAux
    by_cases hm : matchesAt text needle start = true
    · simp only [hm, ↓reduceIte]
      constructor
      · intro h; nomatch h
      · intro hall
        have hstart := hall start (Nat.le_refl _) (by omega)
        rw [hm] at hstart
        exact (Bool.false_ne_true hstart.symm).elim
    · have hmfalse : matchesAt text needle start = false := by
        cases h : matchesAt text needle start with
        | false => rfl
        | true => exact absurd h hm
      simp only [hmfalse, Bool.false_eq_true, ↓reduceIte]
      rw [ih (start + 1)]
      constructor
      · intro h j hj1 hj2
        by_cases hje : j = start
        · subst hje; exact hmfalse
        · exact h j (by omega) (by omega)
      · intro hall j hj1 hj2
        by_cases hje : j = start
        · subst hje; exact hmfalse
        · exact hall j (by omega) (by omega)

/-- `strings_find_from` (`strings.x:58`) for valid `start ≤ text.length`. -/
def findFrom (text needle : List Nat) (start : Nat) : Option Nat :=
  if needle.length = 0 then some start
  else
    if needle.length > text.length then none
    else findFromAux text needle start (text.length - needle.length - start + 1)

/-- `strings_find` (`strings.x:78`). -/
def find (text needle : List Nat) : Option Nat := findFrom text needle 0

theorem findFrom_some_iff (text needle : List Nat) (start k : Nat)
    (hs : start ≤ text.length) :
    findFrom text needle start = some k ↔
      start ≤ k ∧ k + needle.length ≤ text.length ∧
      matchesAt text needle k = true ∧
      ∀ j, start ≤ j → j < k → matchesAt text needle j = false := by
  unfold findFrom
  by_cases h0 : needle.length = 0
  · have hnil : needle = [] := List.eq_nil_of_length_eq_zero h0
    subst hnil
    simp only [List.length_nil, ↓reduceIte, Option.some.injEq]
    constructor
    · intro hk; subst hk
      refine ⟨Nat.le_refl _, by omega, matchesAt_nil text start hs, fun j h1 h2 => by omega⟩
    · rintro ⟨h1, _, _, h4⟩
      have hnot : ¬ start < k := by
        intro hlt
        have hf := h4 start (Nat.le_refl _) hlt
        rw [matchesAt_nil text start hs] at hf
        exact Bool.false_ne_true hf.symm
      omega
  · have h0' : (needle.length = 0) = False := by simp [h0]
    simp only [h0', ↓reduceIte]
    by_cases hgt : needle.length > text.length
    · simp only [hgt, ↓reduceIte]
      constructor
      · intro h; nomatch h
      · rintro ⟨_, hle, _⟩; omega
    · have hgt' : (needle.length > text.length) = False := by simp [hgt]
      simp only [hgt', ↓reduceIte]
      rw [findFromAux_some_iff]
      constructor
      · rintro ⟨h1, h2, h3, h4⟩
        exact ⟨h1, matchesAt_bounds text needle k h3, h3, h4⟩
      · rintro ⟨h1, h2, h3, h4⟩
        exact ⟨h1, by omega, h3, h4⟩

theorem findFrom_none_iff (text needle : List Nat) (start : Nat)
    (hs : start ≤ text.length) :
    findFrom text needle start = none ↔
      ∀ j, start ≤ j → j + needle.length ≤ text.length →
        matchesAt text needle j = false := by
  unfold findFrom
  by_cases h0 : needle.length = 0
  · have hnil : needle = [] := List.eq_nil_of_length_eq_zero h0
    subst hnil
    simp only [List.length_nil, ↓reduceIte]
    constructor
    · intro h; nomatch h
    · intro hall
      have hf := hall start (Nat.le_refl _) (by omega)
      rw [matchesAt_nil text start hs] at hf
      exact (Bool.false_ne_true hf.symm).elim
  · have h0' : (needle.length = 0) = False := by simp [h0]
    simp only [h0', ↓reduceIte]
    by_cases hgt : needle.length > text.length
    · simp only [hgt, ↓reduceIte]
      constructor
      · intro _ j h1 h2; omega
      · intro _; trivial
    · have hgt' : (needle.length > text.length) = False := by simp [hgt]
      simp only [hgt', ↓reduceIte]
      rw [findFromAux_none_iff]
      constructor
      · intro h j hj1 hj2
        have h3 : start + (text.length - needle.length - start + 1) =
            text.length - needle.length + 1 := by omega
        exact h j hj1 (by omega)
      · intro h j hj1 hj2
        by_cases hle : start + needle.length ≤ text.length
        · have h3 : start + (text.length - needle.length - start + 1) =
              text.length - needle.length + 1 := by omega
          exact h j hj1 (by omega)
        · have hzero : text.length - needle.length - start = 0 := by omega
          rw [hzero] at hj2
          have hj : j = start := by omega
          subst hj
          exact matchesAt_false_of_gt text needle j (by omega)

/-- `strings_find` returns `some k` exactly when the needle occurs at `k`,
    and `k` is the least such occurrence. -/
theorem find_some_iff (text needle : List Nat) (k : Nat) :
    find text needle = some k ↔
      k ≤ text.length ∧ k + needle.length ≤ text.length ∧
      matchesAt text needle k = true ∧
      ∀ j, j < k → matchesAt text needle j = false := by
  unfold find
  rw [findFrom_some_iff text needle 0 k (Nat.zero_le _)]
  constructor
  · rintro ⟨_, h2, h3, h4⟩
    exact ⟨by omega, h2, h3, fun j hj => h4 j (Nat.zero_le _) hj⟩
  · rintro ⟨h1, h2, h3, h4⟩
    exact ⟨Nat.zero_le _, h2, h3, fun j _ hj => h4 j hj⟩

theorem find_none_iff (text needle : List Nat) :
    find text needle = none ↔
      ∀ j, j + needle.length ≤ text.length → matchesAt text needle j = false := by
  unfold find
  rw [findFrom_none_iff text needle 0 (Nat.zero_le _)]
  constructor
  · intro h j hj; exact h j (Nat.zero_le _) hj
  · intro h j _ hj; exact h j hj

/-- `strings_contains` (`strings.x:82`). -/
def contains (text needle : List Nat) : Bool :=
  match find text needle with
  | some _ => true
  | none => false

theorem contains_true_iff (text needle : List Nat) :
    contains text needle = true ↔ ∃ k, find text needle = some k := by
  unfold contains
  cases h : find text needle with
  | none => simp
  | some k => simp

theorem contains_false_iff (text needle : List Nat) :
    contains text needle = false ↔ ∀ j, j + needle.length ≤ text.length →
      matchesAt text needle j = false := by
  have hc : contains text needle = false ↔ find text needle = none := by
    unfold contains
    cases h : find text needle with
    | none => simp
    | some k => simp
  rw [hc, find_none_iff]

/-! ### splitting, joining, and counting occurrences (`strings.x:106`, `strings.x:154`, `strings.x:365`) -/

/-- Fuel-recursive `strings_split` loop: find the next separator at or after
    position 0 of the remaining suffix, emit the prefix before it, and continue
    on the suffix after the separator.  A missing separator emits the remainder
    as the final piece. — ``strings_split` (`strings.x:106`) translated to
    suffix recursion (the original keeps `pos` into the original text; the two
    formulations agree because `find_from text sep pos` on the original text is
    `find_from (text.drop pos) sep 0` shifted by `pos`). -/
def splitAux (sep : List Nat) : Nat → List Nat → List (List Nat)
  | 0, _ => []
  | fuel + 1, text =>
      match findFrom text sep 0 with
      | some index =>
          text.take index :: splitAux sep fuel (text.drop (index + sep.length))
      | none => [text]

/-- `strings_split` (`strings.x:106`); X raises a runtime failure on an empty
    separator, modeled here as `[]`. -/
def split (text sep : List Nat) : List (List Nat) :=
  if sep = [] then [] else splitAux sep (text.length + 1) text

/-- `strings_join` (`strings.x:154`). -/
def join (sep : List Nat) : List (List Nat) → List Nat
  | [] => []
  | x :: [] => x
  | x :: y :: rest => x ++ sep ++ join sep (y :: rest)

theorem join_nil (sep : List Nat) : join sep [] = [] := rfl

theorem join_single (sep x : List Nat) : join sep [x] = x := rfl

theorem join_cons_cons (sep x y : List Nat) (rest : List (List Nat)) :
    join sep (x :: y :: rest) = x ++ sep ++ join sep (y :: rest) := rfl

theorem join_cons_of_ne_nil (sep x : List Nat) (xs : List (List Nat))
    (h : xs ≠ []) : join sep (x :: xs) = x ++ sep ++ join sep xs := by
  cases xs with
  | nil => exact absurd rfl h
  | cons y ys => rfl

theorem join_append_single (sep : List Nat) (xs : List (List Nat)) (x : List Nat) :
    join sep (xs ++ [x]) =
      match xs with
      | [] => x
      | _ => join sep xs ++ sep ++ x := by
  induction xs with
  | nil => simp [join]
  | cons a as ih =>
    cases as with
    | nil => rfl
    | cons b bs =>
      change a ++ sep ++ join sep ((b :: bs) ++ [x]) =
        (a ++ sep ++ join sep (b :: bs)) ++ sep ++ x
      rw [ih]
      simp only [List.append_assoc]

theorem splitAux_nonempty (sep : List Nat) (fuel : Nat) (text : List Nat)
    (hf : 0 < fuel) : splitAux sep fuel text ≠ [] := by
  cases fuel with
  | zero => omega
  | succ fuel' =>
    unfold splitAux
    cases findFrom text sep 0 with
    | none => simp
    | some index => simp

theorem split_nonempty (text sep : List Nat) (hsep : sep ≠ []) :
    split text sep ≠ [] := by
  unfold split
  simp only [hsep, ↓reduceIte]
  exact splitAux_nonempty sep (text.length + 1) text (by omega)

/-- The decomposition of `text` at a successful `findFrom`. -/
theorem findFrom_decomp (text needle : List Nat) (index : Nat)
    (h : findFrom text needle 0 = some index) :
    text.take index ++ needle ++ text.drop (index + needle.length) = text := by
  have hb := (findFrom_some_iff text needle 0 index (Nat.zero_le _)).1 h
  have hmat : matchesAt text needle index = true := hb.2.2.1
  rcases (matchesAt_true_iff text needle index).1 hmat with ⟨_, r, hr⟩
  have hdrop : text.drop (index + needle.length) = r := by
    have h1 : List.drop needle.length (text.drop index) =
        List.drop (index + needle.length) text := by
      rw [List.drop_drop]
    rw [← h1, hr, List.drop_left]
  calc
    text.take index ++ needle ++ text.drop (index + needle.length)
        = text.take index ++ (needle ++ text.drop (index + needle.length)) := by
          rw [List.append_assoc]
    _ = text.take index ++ text.drop index := by rw [hdrop, ← hr]
    _ = text := List.take_append_drop index text

/-- Split/join inverse law: for a nonempty separator, joining the pieces
    produced by `split` with the separator reconstructs the input. -/
theorem join_split (text sep : List Nat) (hsep : sep ≠ []) :
    join sep (split text sep) = text := by
  have hjoinAux : ∀ (fuel : Nat) (t : List Nat), t.length < fuel →
      join sep (splitAux sep fuel t) = t := by
    intro fuel
    induction fuel using Nat.strongRecOn with
    | ind fuel ih =>
      intro t hlt
      cases fuel with
      | zero => omega
      | succ fuel' =>
        unfold splitAux
        cases hfind : findFrom t sep 0 with
        | none => simp [join]
        | some index =>
          have hb := (findFrom_some_iff t sep 0 index (Nat.zero_le _)).1 hfind
          have hle : index + sep.length ≤ t.length := hb.2.1
          have hsepPos : 0 < sep.length := by
            cases sep with
            | nil => exact absurd rfl hsep
            | cons c cs => simp
          let rest := t.drop (index + sep.length)
          have hrestlt : rest.length < fuel' := by
            have hlen : rest.length = t.length - (index + sep.length) := List.length_drop
            omega
          have hrestne : splitAux sep fuel' rest ≠ [] :=
            splitAux_nonempty sep fuel' rest (by omega)
          have hIH := ih fuel' (by omega) rest hrestlt
          rw [join_cons_of_ne_nil sep (t.take index) _ hrestne, hIH]
          exact findFrom_decomp t sep index hfind
  have hlt : text.length < text.length + 1 := by omega
  unfold split
  simp only [hsep, ↓reduceIte]
  exact hjoinAux (text.length + 1) text hlt

theorem join_flatMap (sep : List Nat) (items : List (List Nat)) :
    join sep items =
      match items with
      | [] => []
      | x :: xs => x ++ List.flatMap (fun y => sep ++ y) xs := by
  induction items with
  | nil => rfl
  | cons x xs ih =>
    cases xs with
    | nil => simp [join]
    | cons y ys =>
      rw [join_cons_cons, ih]
      simp only [List.flatMap_cons, List.append_assoc]

/-- Number of non-overlapping occurrences, modeled by the same suffix scan as
    `splitAux` (mirrors `strings_count` at `strings.x:365`). -/
def countAux (sep : List Nat) : Nat → List Nat → Nat
  | 0, _ => 0
  | fuel + 1, text =>
      match findFrom text sep 0 with
      | some index => 1 + countAux sep fuel (text.drop (index + sep.length))
      | none => 0

/-- `strings_count` (`strings.x:365`).  The empty needle matches at every one of
    the `length + 1` gaps. -/
def count (text needle : List Nat) : Nat :=
  if needle.length = 0 then text.length + 1
  else countAux needle (text.length + 1) text

theorem countAux_add_one (sep : List Nat) (hsep : sep ≠ []) :
    ∀ (fuel : Nat) (text : List Nat), text.length < fuel →
      countAux sep fuel text + 1 = (splitAux sep fuel text).length := by
  intro fuel
  induction fuel using Nat.strongRecOn with
  | ind fuel ih =>
    intro text hlt
    cases fuel with
    | zero => omega
    | succ fuel' =>
      unfold countAux splitAux
      cases hfind : findFrom text sep 0 with
      | none => simp
      | some index =>
        have hb := (findFrom_some_iff text sep 0 index (Nat.zero_le _)).1 hfind
        have hle : index + sep.length ≤ text.length := hb.2.1
        have hsepPos : 0 < sep.length := by
          cases sep with
          | nil => exact absurd rfl hsep
          | cons c cs => simp
        have hrestlt : (text.drop (index + sep.length)).length < fuel' := by
          have hlen := List.length_drop (i := index + sep.length) (l := text)
          omega
        have hIH := ih fuel' (by omega) (text.drop (index + sep.length)) hrestlt
        simp only [List.length_cons]
        omega

/-- `strings_count` equals the number of pieces of `strings_split` minus one
    for every nonempty needle. -/
theorem count_eq_split_length_sub_one (text needle : List Nat) (hne : needle ≠ []) :
    count text needle + 1 = (split text needle).length := by
  unfold count split
  have hne' : (needle = []) = False := by simp [hne]
  have hlenne : (needle.length = 0) = False := by
    have hlen : needle.length ≠ 0 := by
      intro h; exact hne (List.eq_nil_of_length_eq_zero h)
    simp [hlen]
  simp only [hne', hlenne, ↓reduceIte]
  exact countAux_add_one needle hne (text.length + 1) text (by omega)

theorem count_empty_needle (text : List Nat) : count text [] = text.length + 1 := by
  unfold count
  simp

/-! ### repeat / reverse (`strings.x:306`, `strings.x:322`) -/

/-- `strings_repeat` (`strings.x:306`). -/
def repeatStr (text : List Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => text ++ repeatStr text n

theorem repeatStr_zero (text : List Nat) : repeatStr text 0 = [] := rfl

theorem repeatStr_succ (text : List Nat) (n : Nat) :
    repeatStr text (n + 1) = text ++ repeatStr text n := rfl

theorem repeatStr_length (text : List Nat) (n : Nat) :
    (repeatStr text n).length = n * text.length := by
  induction n with
  | zero => simp [repeatStr]
  | succ n ih =>
    rw [repeatStr_succ, List.length_append, ih, Nat.succ_mul]
    omega

theorem repeatStr_add (text : List Nat) (m n : Nat) :
    repeatStr text (m + n) = repeatStr text m ++ repeatStr text n := by
  induction m with
  | zero => simp [repeatStr]
  | succ m ih =>
    have h1 : m + 1 + n = (m + n) + 1 := by omega
    rw [h1, repeatStr_succ, ih, repeatStr_succ, List.append_assoc]

/-- `strings_reverse` (`strings.x:322`) reverses the scalar sequence. -/
def reverseStr (text : List Nat) : List Nat := text.reverse

theorem reverseStr_reverse (text : List Nat) : reverseStr (reverseStr text) = text :=
  List.reverse_reverse text

theorem reverseStr_length (text : List Nat) :
    (reverseStr text).length = text.length := List.length_reverse

theorem reverseStr_append (a b : List Nat) :
    reverseStr (a ++ b) = reverseStr b ++ reverseStr a := List.reverse_append

/-! ### whitespace and trimming (`strings.x:27`, `strings.x:241`–`273`, `strings.x:839`–`873`) -/

/-- `strings_is_space` (`strings.x:27`): the Unicode whitespace set used by
    `strings_trim*` and `strings_fields`. -/
def isSpace (c : Nat) : Bool :=
  decide (c = 32 ∨ (9 ≤ c ∧ c ≤ 13) ∨ c = 133 ∨ c = 160 ∨ c = 5760 ∨
    (8192 ≤ c ∧ c ≤ 8202) ∨ c = 8232 ∨ c = 8233 ∨ c = 8239 ∨ c = 8287 ∨
    c = 12288)

theorem isSpace_true_iff (c : Nat) :
    isSpace c = true ↔
      c = 32 ∨ (9 ≤ c ∧ c ≤ 13) ∨ c = 133 ∨ c = 160 ∨ c = 5760 ∨
        (8192 ≤ c ∧ c ≤ 8202) ∨ c = 8232 ∨ c = 8233 ∨ c = 8239 ∨
        c = 8287 ∨ c = 12288 := by
  simp [isSpace]

/-- Predicate-driven prefix stripping, shared by `trim_start`, `trim_start_set`,
    `trim_ascii_start` and `fields`. -/
def dropWhileP (p : Nat → Bool) : List Nat → List Nat
  | [] => []
  | x :: xs => if p x = true then dropWhileP p xs else x :: xs

theorem dropWhileP_nil (p : Nat → Bool) : dropWhileP p [] = [] := rfl

theorem dropWhileP_cons_true (p : Nat → Bool) (x : Nat) (xs : List Nat)
    (h : p x = true) : dropWhileP p (x :: xs) = dropWhileP p xs := by
  simp [dropWhileP, h]

theorem dropWhileP_cons_false (p : Nat → Bool) (x : Nat) (xs : List Nat)
    (h : p x = false) : dropWhileP p (x :: xs) = x :: xs := by
  simp [dropWhileP, h]

theorem dropWhileP_length_le (p : Nat → Bool) (xs : List Nat) :
    (dropWhileP p xs).length ≤ xs.length := by
  induction xs with
  | nil => simp [dropWhileP]
  | cons x xs ih =>
    by_cases h : p x = true
    · simp only [dropWhileP, h, ↓reduceIte, List.length_cons]
      omega
    · have hf : p x = false := by
        cases hv : p x with
        | false => rfl
        | true => exact absurd hv h
      simp only [dropWhileP, hf, Bool.false_eq_true, ↓reduceIte, List.length_cons]
      omega

theorem dropWhileP_prefix (p : Nat → Bool) (xs : List Nat) :
    ∃ r, xs = r ++ dropWhileP p xs ∧ ∀ x ∈ r, p x = true := by
  induction xs with
  | nil => exact ⟨[], rfl, by simp⟩
  | cons x xs ih =>
    by_cases hx : p x = true
    · rcases ih with ⟨r, hr, hall⟩
      refine ⟨x :: r, ?_, ?_⟩
      · simp only [dropWhileP, hx, ↓reduceIte]
        exact congrArg (fun z => x :: z) hr
      · intro y hy
        simp only [List.mem_cons] at hy
        rcases hy with rfl | hy
        · exact hx
        · exact hall y hy
    · have hf : p x = false := by
        cases hv : p x with
        | false => rfl
        | true => exact absurd hv hx
      refine ⟨[], ?_, by simp⟩
      simp only [dropWhileP, hf, Bool.false_eq_true, ↓reduceIte, List.nil_append]

theorem dropWhileP_append_all (p : Nat → Bool) (r t : List Nat)
    (hall : ∀ x ∈ r, p x = true) :
    dropWhileP p (r ++ t) = dropWhileP p t := by
  induction r with
  | nil => simp [dropWhileP]
  | cons x xs ih =>
    have hx : p x = true := hall x (by simp)
    have hih := ih (fun y hy => hall y (by simp [hy]))
    simp only [List.cons_append, dropWhileP, hx, ↓reduceIte]
    exact hih

theorem dropWhileP_idem (p : Nat → Bool) (xs : List Nat) :
    dropWhileP p (dropWhileP p xs) = dropWhileP p xs := by
  rcases dropWhileP_prefix p xs with ⟨r, hr, hall⟩
  have h : dropWhileP p (r ++ dropWhileP p xs) = dropWhileP p (dropWhileP p xs) :=
    dropWhileP_append_all p r (dropWhileP p xs) hall
  rw [← hr] at h
  exact h.symm

theorem dropWhileP_cons_self_iff (p : Nat → Bool) (x : Nat) (xs : List Nat) :
    dropWhileP p (x :: xs) = x :: xs ↔ p x = false := by
  by_cases h : p x = true
  · simp only [dropWhileP, h, ↓reduceIte]
    constructor
    · intro heq
      have hlen := dropWhileP_length_le p xs
      rw [heq, List.length_cons] at hlen
      omega
    · intro hc; exact absurd hc (by decide)
  · have hf : p x = false := by
      cases hv : p x with
      | false => rfl
      | true => exact absurd hv h
    simp [dropWhileP, hf]

/-- `strings_trim_start` (`strings.x:241`) as `dropWhileP isSpace`. -/
def trimStart (p : Nat → Bool) (text : List Nat) : List Nat := dropWhileP p text

/-- `strings_trim_end` (`strings.x:256`): strip a trailing run of `p`. -/
def trimEnd (p : Nat → Bool) (text : List Nat) : List Nat :=
  (dropWhileP p text.reverse).reverse

/-- `strings_trim` (`strings.x:271`). -/
def trim (p : Nat → Bool) (text : List Nat) : List Nat :=
  trimEnd p (trimStart p text)

theorem trimStart_nil (p : Nat → Bool) : trimStart p [] = [] := rfl

theorem trimStart_cons_true (p : Nat → Bool) (x : Nat) (xs : List Nat)
    (h : p x = true) : trimStart p (x :: xs) = trimStart p xs :=
  dropWhileP_cons_true p x xs h

theorem trimStart_cons_false (p : Nat → Bool) (x : Nat) (xs : List Nat)
    (h : p x = false) : trimStart p (x :: xs) = x :: xs :=
  dropWhileP_cons_false p x xs h

theorem trimStart_length_le (p : Nat → Bool) (xs : List Nat) :
    (trimStart p xs).length ≤ xs.length := dropWhileP_length_le p xs

theorem trimStart_idem (p : Nat → Bool) (xs : List Nat) :
    trimStart p (trimStart p xs) = trimStart p xs := dropWhileP_idem p xs

theorem trimStart_all (p : Nat → Bool) (xs : List Nat)
    (hall : ∀ x ∈ xs, p x = true) : trimStart p xs = [] := by
  have h := dropWhileP_append_all p xs [] hall
  simpa [trimStart, dropWhileP] using h

theorem trimStart_split (p : Nat → Bool) (xs : List Nat) :
    ∃ r, xs = r ++ trimStart p xs ∧ ∀ x ∈ r, p x = true :=
  dropWhileP_prefix p xs

theorem trimEnd_reverse (p : Nat → Bool) (xs : List Nat) :
    (trimEnd p xs).reverse = dropWhileP p xs.reverse := by
  unfold trimEnd
  rw [List.reverse_reverse]

theorem trimEnd_idem (p : Nat → Bool) (xs : List Nat) :
    trimEnd p (trimEnd p xs) = trimEnd p xs := by
  have h : (trimEnd p xs).reverse = dropWhileP p xs.reverse := trimEnd_reverse p xs
  rw [show trimEnd p (trimEnd p xs) = (dropWhileP p (trimEnd p xs).reverse).reverse from rfl]
  rw [h, dropWhileP_idem]
  rw [← trimEnd_reverse p xs, List.reverse_reverse]

theorem trimEnd_suffix (p : Nat → Bool) (xs : List Nat) :
    ∃ s, xs = trimEnd p xs ++ s ∧ ∀ x ∈ s, p x = true := by
  rcases dropWhileP_prefix p xs.reverse with ⟨r, hr, hall⟩
  refine ⟨r.reverse, ?_, ?_⟩
  · have h := congrArg List.reverse hr
    simpa [List.reverse_reverse, List.reverse_append, trimEnd] using h
  · intro x hx
    exact hall x ((List.mem_reverse).1 hx)

theorem trimEnd_length_le (p : Nat → Bool) (xs : List Nat) :
    (trimEnd p xs).length ≤ xs.length := by
  rcases trimEnd_suffix p xs with ⟨s, hxs, _⟩
  have h := congrArg List.length hxs
  rw [List.length_append] at h
  omega

theorem trimEnd_append_nonspace (p : Nat → Bool) (xs : List Nat) (x : Nat)
    (h : p x = false) : trimEnd p (xs ++ [x]) = xs ++ [x] := by
  unfold trimEnd
  have hrev : (xs ++ [x]).reverse = x :: xs.reverse := by
    simp [List.reverse_append]
  rw [hrev, dropWhileP_cons_false p x xs.reverse h]
  simp [List.reverse_cons, List.reverse_reverse]

theorem trimEnd_append_space (p : Nat → Bool) (xs : List Nat) (x : Nat)
    (h : p x = true) : trimEnd p (xs ++ [x]) = trimEnd p xs := by
  unfold trimEnd
  have hrev : (xs ++ [x]).reverse = x :: xs.reverse := by
    simp [List.reverse_append]
  rw [hrev, dropWhileP_cons_true p x xs.reverse h]

theorem trimStart_trimEnd_fixed (p : Nat → Bool) (xs : List Nat)
    (hfixed : trimStart p xs = xs) :
    trimStart p (trimEnd p xs) = trimEnd p xs := by
  rcases trimEnd_suffix p xs with ⟨s, hxs, _⟩
  by_cases hz : trimEnd p xs = []
  · rw [hz]
    rfl
  · cases hzt : trimEnd p xs with
    | nil => exact absurd hzt hz
    | cons y ys =>
      have hxy : xs = (y :: ys) ++ s := by rw [← hzt]; exact hxs
      have hhead : p y = false := by
        have hstart : trimStart p ((y :: ys) ++ s) = (y :: ys) ++ s := by
          rw [← hxy]; exact hfixed
        have hstart' : dropWhileP p (y :: (ys ++ s)) = y :: (ys ++ s) := hstart
        exact (dropWhileP_cons_self_iff p y (ys ++ s)).1 hstart'
      exact dropWhileP_cons_false p y ys hhead

theorem trim_idem (p : Nat → Bool) (xs : List Nat) :
    trim p (trim p xs) = trim p xs := by
  unfold trim
  have hfix : trimStart p (trimEnd p (trimStart p xs)) =
      trimEnd p (trimStart p xs) :=
    trimStart_trimEnd_fixed p (trimStart p xs) (trimStart_idem p xs)
  rw [hfix, trimEnd_idem]

theorem trim_nil (p : Nat → Bool) : trim p [] = [] := rfl

theorem trim_length_le (p : Nat → Bool) (xs : List Nat) :
    (trim p xs).length ≤ xs.length := by
  unfold trim
  have h1 := trimEnd_length_le p (trimStart p xs)
  have h2 := trimStart_length_le p xs
  omega

theorem trim_all (p : Nat → Bool) (xs : List Nat)
    (hall : ∀ x ∈ xs, p x = true) : trim p xs = [] := by
  unfold trim
  rw [trimStart_all p xs hall]
  rfl

/-! ### cutting and trimming prefixes / suffixes (`strings.x:513`–`581`) -/

/-- `strings_cut_prefix` (`strings.x:550`). -/
def cutPrefix (text pre : List Nat) : Option (List Nat) :=
  if startsWith text pre then some (text.drop pre.length) else none

/-- `strings_cut_suffix` (`strings.x:560`). -/
def cutSuffix (text suf : List Nat) : Option (List Nat) :=
  if endsWith text suf then some (text.take (text.length - suf.length)) else none

/-- `strings_trim_prefix` (`strings.x:568`). -/
def trimPrefix (text pre : List Nat) : List Nat :=
  match cutPrefix text pre with
  | some r => r
  | none => text

/-- `strings_trim_suffix` (`strings.x:576`). -/
def trimSuffix (text suf : List Nat) : List Nat :=
  match cutSuffix text suf with
  | some r => r
  | none => text

theorem cutPrefix_some_iff (text pre r : List Nat) :
    cutPrefix text pre = some r ↔ ∃ t, text = pre ++ t ∧ r = t := by
  unfold cutPrefix
  by_cases hs : startsWith text pre = true
  · simp only [hs, ↓reduceIte, Option.some.injEq]
    constructor
    · intro hr; subst hr
      rcases (startsWith_true_iff text pre).1 hs with ⟨t, ht⟩
      exact ⟨t, ht, by rw [ht, List.drop_left]⟩
    · rintro ⟨t, ht, rfl⟩
      rw [ht, List.drop_left]
  · have hsf : startsWith text pre = false := by
      cases h : startsWith text pre with
      | false => rfl
      | true => exact absurd h hs
    simp only [hsf, Bool.false_eq_true, ↓reduceIte]
    constructor
    · intro h; nomatch h
    · rintro ⟨t, ht, _⟩
      have := (startsWith_true_iff text pre).2 ⟨t, ht⟩
      rw [hsf] at this
      exact absurd this (by decide)

theorem cutPrefix_none_iff (text pre : List Nat) :
    cutPrefix text pre = none ↔ startsWith text pre = false := by
  unfold cutPrefix
  cases h : startsWith text pre with
  | false => simp
  | true => simp

theorem trimPrefix_eq_of_startsWith (text pre : List Nat)
    (h : startsWith text pre = true) : trimPrefix text pre = text.drop pre.length := by
  unfold trimPrefix cutPrefix
  simp [h]

theorem trimPrefix_eq_of_not (text pre : List Nat)
    (h : startsWith text pre = false) : trimPrefix text pre = text := by
  unfold trimPrefix cutPrefix
  simp [h]

theorem trimPrefix_append (pre t : List Nat) : trimPrefix (pre ++ t) pre = t := by
  have h : startsWith (pre ++ t) pre = true := (startsWith_true_iff _ _).2 ⟨t, rfl⟩
  rw [trimPrefix_eq_of_startsWith _ _ h, List.drop_left]

theorem cutPrefix_append (pre t : List Nat) : cutPrefix (pre ++ t) pre = some t := by
  have h : startsWith (pre ++ t) pre = true := (startsWith_true_iff _ _).2 ⟨t, rfl⟩
  unfold cutPrefix
  simp [h, List.drop_left]

theorem take_suffix_eq (t suf : List Nat) :
    (t ++ suf).take ((t ++ suf).length - suf.length) = t := by
  have hsub : (t ++ suf).length - suf.length = t.length := by
    rw [List.length_append]; omega
  rw [hsub, List.take_left]

theorem cutSuffix_some_iff (text suf r : List Nat) :
    cutSuffix text suf = some r ↔ ∃ t, text = t ++ suf ∧ r = t := by
  unfold cutSuffix
  by_cases hs : endsWith text suf = true
  · simp only [hs, ↓reduceIte, Option.some.injEq]
    constructor
    · intro hr; subst hr
      rcases (endsWith_true_iff text suf).1 hs with ⟨t, ht⟩
      exact ⟨t, ht, by rw [ht, take_suffix_eq]⟩
    · rintro ⟨t, ht, rfl⟩
      rw [ht, take_suffix_eq]
  · have hsf : endsWith text suf = false := by
      cases h : endsWith text suf with
      | false => rfl
      | true => exact absurd h hs
    simp only [hsf, Bool.false_eq_true, ↓reduceIte]
    constructor
    · intro h; nomatch h
    · rintro ⟨t, ht, _⟩
      have := (endsWith_true_iff text suf).2 ⟨t, ht⟩
      rw [hsf] at this
      exact absurd this (by decide)

theorem cutSuffix_none_iff (text suf : List Nat) :
    cutSuffix text suf = none ↔ endsWith text suf = false := by
  unfold cutSuffix
  cases h : endsWith text suf with
  | false => simp
  | true => simp

theorem trimSuffix_eq_of_endsWith (text suf : List Nat)
    (h : endsWith text suf = true) :
    trimSuffix text suf = text.take (text.length - suf.length) := by
  unfold trimSuffix cutSuffix
  simp [h]

theorem trimSuffix_eq_of_not (text suf : List Nat)
    (h : endsWith text suf = false) : trimSuffix text suf = text := by
  unfold trimSuffix cutSuffix
  simp [h]

theorem trimSuffix_append (t suf : List Nat) : trimSuffix (t ++ suf) suf = t := by
  have h : endsWith (t ++ suf) suf = true := (endsWith_true_iff _ _).2 ⟨t, rfl⟩
  rw [trimSuffix_eq_of_endsWith _ _ h, take_suffix_eq]

theorem cutSuffix_append (t suf : List Nat) : cutSuffix (t ++ suf) suf = some t := by
  have h : endsWith (t ++ suf) suf = true := (endsWith_true_iff _ _).2 ⟨t, rfl⟩
  unfold cutSuffix
  simp [h, take_suffix_eq]

theorem startsWith_append_prefix (p t : List Nat) : startsWith (p ++ t) p = true :=
  (startsWith_true_iff _ _).2 ⟨t, rfl⟩

theorem endsWith_append_suffix (t s : List Nat) : endsWith (t ++ s) s = true :=
  (endsWith_true_iff _ _).2 ⟨t, rfl⟩

/-! ### first / last occurrence slicing (`strings_cut`, `strings_cut_last`) -/

/-- Countdown search used by `strings_last_index` (`strings.x:490`). -/
def lastIndexAux (text needle : List Nat) : Nat → Option Nat
  | 0 => if matchesAt text needle 0 then some 0 else none
  | n + 1 =>
      if matchesAt text needle (n + 1) then some (n + 1)
      else lastIndexAux text needle n

theorem lastIndexAux_some_iff (text needle : List Nat) (n k : Nat) :
    lastIndexAux text needle n = some k ↔
      k ≤ n ∧ matchesAt text needle k = true ∧
        ∀ j, k < j → j ≤ n → matchesAt text needle j = false := by
  induction n generalizing k with
  | zero =>
    unfold lastIndexAux
    by_cases hm : matchesAt text needle 0 = true
    · simp only [hm, ↓reduceIte, Option.some.injEq]
      constructor
      · intro hk; subst hk
        exact ⟨Nat.le_refl _, hm, fun j h1 h2 => by omega⟩
      · rintro ⟨h1, h2, _⟩
        obtain rfl : k = 0 := by omega
        rfl
    · have hmfalse : matchesAt text needle 0 = false := by
        cases h : matchesAt text needle 0 with
        | false => rfl
        | true => exact absurd h hm
      simp only [hmfalse, Bool.false_eq_true, ↓reduceIte]
      constructor
      · intro h; nomatch h
      · rintro ⟨h1, h2, _⟩
        obtain rfl : k = 0 := by omega
        rw [hmfalse] at h2
        exact absurd h2 (by decide)
  | succ n ih =>
    unfold lastIndexAux
    by_cases hm : matchesAt text needle (n + 1) = true
    · simp only [hm, ↓reduceIte, Option.some.injEq]
      constructor
      · intro hk; subst hk
        refine ⟨Nat.le_refl _, hm, ?_⟩
        intro j h1 h2; omega
      · rintro ⟨h1, h2, h3⟩
        have hnot : ¬ k < n + 1 := fun hlt => by
          have hf := h3 (n + 1) (by omega) (by omega)
          rw [hf] at hm
          exact absurd hm (by decide)
        omega
    · have hmfalse : matchesAt text needle (n + 1) = false := by
        cases h : matchesAt text needle (n + 1) with
        | false => rfl
        | true => exact absurd h hm
      simp only [hmfalse, Bool.false_eq_true, ↓reduceIte]
      rw [ih]
      constructor
      · rintro ⟨h1, h2, h3⟩
        refine ⟨by omega, h2, ?_⟩
        intro j hj1 hj2
        by_cases hje : j = n + 1
        · subst hje; exact hmfalse
        · exact h3 j hj1 (by omega)
      · rintro ⟨h1, h2, h3⟩
        have hkne : k ≠ n + 1 := by
          intro hk; subst hk; exact hm h2
        refine ⟨by omega, h2, ?_⟩
        intro j hj1 hj2
        exact h3 j hj1 (by omega)

/-- `strings_last_index` (`strings.x:490`). -/
def lastIndex (text needle : List Nat) : Option Nat :=
  if needle.length = 0 then some text.length
  else if needle.length > text.length then none
  else lastIndexAux text needle (text.length - needle.length)

theorem lastIndex_some_iff (text needle : List Nat) (k : Nat) :
    lastIndex text needle = some k ↔
      k ≤ text.length ∧ k + needle.length ≤ text.length ∧
      matchesAt text needle k = true ∧
      ∀ j, k < j → j + needle.length ≤ text.length →
        matchesAt text needle j = false := by
  unfold lastIndex
  by_cases h0 : needle.length = 0
  · have hnil : needle = [] := List.eq_nil_of_length_eq_zero h0
    subst hnil
    simp only [List.length_nil, ↓reduceIte, Option.some.injEq]
    constructor
    · intro hk; subst hk
      refine ⟨Nat.le_refl _, by omega, matchesAt_nil text text.length (by omega), ?_⟩
      intro j h1 h2
      have hlt : text.length < j := by omega
      omega
    · rintro ⟨h1, h2, _, h4⟩
      have hnot : ¬ k < text.length := by
        intro hlt
        have hf := h4 (k + 1) (by omega) (by omega)
        have ht := matchesAt_nil text (k + 1) (by omega)
        rw [ht] at hf
        exact absurd hf (by decide)
      omega
  · have h0' : (needle.length = 0) = False := by simp [h0]
    simp only [h0', ↓reduceIte]
    by_cases hgt : needle.length > text.length
    · simp only [hgt, ↓reduceIte]
      constructor
      · intro h; nomatch h
      · rintro ⟨_, hle, _⟩; omega
    · have hgt' : (needle.length > text.length) = False := by simp [hgt]
      simp only [hgt', ↓reduceIte]
      rw [lastIndexAux_some_iff]
      have hsub : text.length - needle.length + needle.length = text.length := by omega
      constructor
      · rintro ⟨h1, h2, h3⟩
        refine ⟨by omega, by omega, h2, ?_⟩
        intro j hj1 hj2
        exact h3 j hj1 (by omega)
      · rintro ⟨h1, h2, h3, h4⟩
        have hkn : k ≤ text.length - needle.length := by omega
        refine ⟨hkn, h3, ?_⟩
        intro j hj1 hj2
        exact h4 j hj1 (by omega)

/-- `strings_cut` (`strings.x:513`). -/
def cutFirst (text sep : List Nat) : Option (List Nat × List Nat) :=
  match find text sep with
  | some idx => some (text.take idx, text.drop (idx + sep.length))
  | none => none

/-- `strings_cut_last` (`strings.x:532`). -/
def cutLast (text sep : List Nat) : Option (List Nat × List Nat) :=
  match lastIndex text sep with
  | some idx => some (text.take idx, text.drop (idx + sep.length))
  | none => none

theorem findFrom_decomp' (text needle : List Nat) (index : Nat)
    (h : matchesAt text needle index = true) :
    text.take index ++ needle ++ text.drop (index + needle.length) = text := by
  rcases (matchesAt_true_iff text needle index).1 h with ⟨_, r, hr⟩
  have hdrop : text.drop (index + needle.length) = r := by
    have h1 : List.drop needle.length (text.drop index) =
        List.drop (index + needle.length) text := by
      rw [List.drop_drop]
    rw [← h1, hr, List.drop_left]
  calc
    text.take index ++ needle ++ text.drop (index + needle.length)
        = text.take index ++ (needle ++ text.drop (index + needle.length)) := by
          rw [List.append_assoc]
    _ = text.take index ++ text.drop index := by rw [hdrop, ← hr]
    _ = text := List.take_append_drop index text

theorem cutFirst_join (text sep a b : List Nat)
    (h : cutFirst text sep = some (a, b)) : a ++ sep ++ b = text := by
  unfold cutFirst at h
  cases hf : find text sep with
  | none => simp [hf] at h
  | some idx =>
    simp [hf] at h
    rcases h with ⟨rfl, rfl⟩
    have hb := (find_some_iff text sep idx).1 hf
    exact findFrom_decomp' text sep idx hb.2.2.1

theorem cutFirst_none_iff (text sep : List Nat) :
    cutFirst text sep = none ↔ find text sep = none := by
  unfold cutFirst
  cases h : find text sep with
  | none => simp
  | some idx => simp

theorem cutLast_join (text sep a b : List Nat)
    (h : cutLast text sep = some (a, b)) : a ++ sep ++ b = text := by
  unfold cutLast at h
  cases hf : lastIndex text sep with
  | none => simp [hf] at h
  | some idx =>
    simp [hf] at h
    rcases h with ⟨rfl, rfl⟩
    have hb := (lastIndex_some_iff text sep idx).1 hf
    exact findFrom_decomp' text sep idx hb.2.2.1

theorem cutLast_none_iff (text sep : List Nat) :
    cutLast text sep = none ↔ lastIndex text sep = none := by
  unfold cutLast
  cases h : lastIndex text sep with
  | none => simp
  | some idx => simp

/-! ### split_at and truncate (`strings.x:771`, `strings.x:1348`) -/

/-- `strings_split_at` (`strings.x:1348`) for `index ≤ text.length`. -/
def splitAt (text : List Nat) (index : Nat) : List Nat × List Nat :=
  (text.take index, text.drop index)

/-- `strings_split_at_checked` (`strings.x:1356`). -/
def splitAtChecked (text : List Nat) (index : Nat) : Option (List Nat × List Nat) :=
  if index > text.length then none else some (splitAt text index)

theorem splitAt_join (text : List Nat) (index : Nat) :
    (splitAt text index).1 ++ (splitAt text index).2 = text :=
  List.take_append_drop index text

theorem splitAt_fst_length (text : List Nat) (index : Nat)
    (h : index ≤ text.length) : (splitAt text index).1.length = index := by
  simp only [splitAt, List.length_take]
  omega

theorem splitAt_snd_length (text : List Nat) (index : Nat) :
    (splitAt text index).2.length = text.length - index := by
  simp only [splitAt, List.length_drop]

theorem splitAtChecked_none_iff (text : List Nat) (index : Nat) :
    splitAtChecked text index = none ↔ text.length < index := by
  unfold splitAtChecked
  by_cases h : index > text.length
  · simp [h]
  · have h' : ¬ text.length < index := by omega
    simp [h, h']

theorem splitAtChecked_some_iff (text : List Nat) (index : Nat)
    (p : List Nat × List Nat) :
    splitAtChecked text index = some p ↔
      index ≤ text.length ∧ p = (text.take index, text.drop index) := by
  unfold splitAtChecked splitAt
  by_cases h : index > text.length
  · simp only [h, ↓reduceIte]
    constructor
    · intro hf; nomatch hf
    · rintro ⟨hle, _⟩; omega
  · have h' : ¬ index > text.length := h
    simp only [h', ↓reduceIte, Option.some.injEq]
    constructor
    · intro hp; subst hp; exact ⟨by omega, rfl⟩
    · rintro ⟨_, hp⟩; exact hp.symm

/-- `strings_truncate` (`strings.x:771`) for nonnegative lengths. -/
def truncate (text : List Nat) (len : Nat) : List Nat := text.take len

theorem truncate_prefix (text : List Nat) (len : Nat) :
    ∃ r, text = truncate text len ++ r :=
  ⟨text.drop len, (List.take_append_drop len text).symm⟩

theorem truncate_length (text : List Nat) (len : Nat) :
    (truncate text len).length = min len text.length := List.length_take

theorem truncate_ge (text : List Nat) (len : Nat) (h : text.length ≤ len) :
    truncate text len = text := List.take_of_length_le h

theorem truncate_idem (text : List Nat) (n m : Nat) :
    truncate (truncate text n) m = truncate text (min n m) := by
  simp only [truncate, List.take_take, Nat.min_comm]

/-! ### lexicographic comparison (`strings_compare`, `strings.x:343`) -/

/-- `strings_compare` (`strings.x:343`). -/
def compareList : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
      if a < b then -1
      else if a > b then 1
      else compareList as bs

theorem compareList_self (xs : List Nat) : compareList xs xs = 0 := by
  induction xs with
  | nil => rfl
  | cons a as ih =>
    simp [compareList, ih]

theorem compareList_eq_zero_iff (xs ys : List Nat) :
    compareList xs ys = 0 ↔ xs = ys := by
  induction xs generalizing ys with
  | nil => cases ys <;> simp [compareList]
  | cons a as ih =>
    cases ys with
    | nil => simp [compareList]
    | cons b bs =>
      unfold compareList
      by_cases hlt : a < b
      · rw [if_pos hlt]
        constructor
        · intro h; exact absurd h (by decide)
        · intro h; cases h; omega
      · by_cases hgt : a > b
        · rw [if_neg hlt, if_pos hgt]
          constructor
          · intro h; exact absurd h (by decide)
          · intro h; cases h; omega
        · rw [if_neg hlt, if_neg hgt]
          have hab : a = b := by omega
          rw [hab, ih bs]
          simp

/-! ### scalar indexing and sets (`strings.x:389`–`470`) -/

/-- First occurrence of the scalar `c`, mirroring `strings_index_char`. -/
def indexOf (c : Nat) : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      if x = c then some 0
      else match indexOf c xs with
        | none => none
        | some i => some (i + 1)

theorem indexOf_none_iff (c : Nat) (xs : List Nat) :
    indexOf c xs = none ↔ c ∉ xs := by
  induction xs with
  | nil => simp [indexOf]
  | cons x xs ih =>
    by_cases h : x = c
    · subst h
      simp [indexOf]
    · have h' : ¬ x = c := h
      simp only [indexOf, if_neg h']
      cases hrec : indexOf c xs with
      | none =>
        have hx : c ∉ xs := (ih).1 hrec
        have h'' : ¬ c = x := by intro hcx; exact h' hcx.symm
        simp [hx, h'']
      | some i =>
        have hx : c ∈ xs := by
          by_cases hc : c ∈ xs
          · exact hc
          · have hn := (ih).2 hc
            rw [hrec] at hn
            nomatch hn
        simp [h', hx]

theorem indexOf_some_iff (c : Nat) (xs : List Nat) (i : Nat) :
    indexOf c xs = some i ↔
      i < xs.length ∧ xs[i]? = some c ∧
        ∀ j, j < i → xs[j]? ≠ some c := by
  induction xs generalizing i with
  | nil => simp [indexOf]
  | cons x xs ih =>
    by_cases hx : x = c
    · subst hx
      have h0 : indexOf x (x :: xs) = some 0 := by simp [indexOf]
      rw [h0]
      simp only [Option.some.injEq]
      constructor
      · intro hi
        subst hi
        refine ⟨by simp, rfl, ?_⟩
        intro j hj
        omega
      · rintro ⟨hlen, hget, hmin⟩
        by_cases hi0 : i = 0
        · exact hi0.symm
        · exfalso
          have hpos : 0 < i := by omega
          exact hmin 0 hpos (by simp)
    · simp only [indexOf, if_neg hx]
      cases hrec : indexOf c xs with
      | none =>
        constructor
        · intro h; nomatch h
        · rintro ⟨hlen, hget, hmin⟩
          cases i with
          | zero =>
            simp at hget
            exact absurd hget hx
          | succ j =>
            simp at hlen
            have hget' : xs[j]? = some c := by simpa using hget
            have hmin' : ∀ k, k < j → xs[k]? ≠ some c := by
              intro k hk
              have hk1 := hmin (k + 1) (by omega)
              simpa using hk1
            have hs := (ih j).2 ⟨by omega, hget', hmin'⟩
            rw [hrec] at hs
            nomatch hs
      | some j =>
        dsimp only
        simp only [Option.some.injEq]
        constructor
        · intro hi
          rw [← hi]
          have hb := (ih j).1 hrec
          refine ⟨by simp [hb.1], ?_, ?_⟩
          · simp [hb.2.1]
          · intro k hk
            cases k with
            | zero =>
              simp [hx]
            | succ k' =>
              have hk' := hb.2.2 k' (by omega)
              simpa using hk'
        · rintro ⟨hlen, hget, hmin⟩
          cases i with
          | zero =>
            simp at hget
            exact absurd hget hx
          | succ j' =>
            simp at hlen
            have hget' : xs[j']? = some c := by simpa using hget
            have hmin' : ∀ k, k < j' → xs[k]? ≠ some c := by
              intro k hk
              have hk1 := hmin (k + 1) (by omega)
              simpa using hk1
            have hs := (ih j').2 ⟨by omega, hget', hmin'⟩
            rw [hrec] at hs
            have hjeq : j = j' := Option.some.inj hs
            omega

theorem indexOf_cons_zero (c x : Nat) (xs : List Nat) (h : x = c) :
    indexOf c (x :: xs) = some 0 := by
  subst h; simp [indexOf]

/-- `strings_contains_char` (`strings.x:402`). -/
def containsChar (text : List Nat) (c : Nat) : Bool := decide (c ∈ text)

/-- `strings_char_in_set` (`strings.x:389`). -/
def charInSet (chars : List Nat) (c : Nat) : Bool := decide (c ∈ chars)

/-- `strings_contains_any` (`strings.x:415`). -/
def containsAny (text chars : List Nat) : Bool :=
  text.any (fun c => charInSet chars c)

theorem containsChar_true_iff (text : List Nat) (c : Nat) :
    containsChar text c = true ↔ c ∈ text := by simp [containsChar]

theorem charInSet_true_iff (chars : List Nat) (c : Nat) :
    charInSet chars c = true ↔ c ∈ chars := by simp [charInSet]

theorem containsAny_true_iff (text chars : List Nat) :
    containsAny text chars = true ↔ ∃ c, c ∈ text ∧ c ∈ chars := by
  unfold containsAny
  rw [List.any_eq_true]
  constructor
  · rintro ⟨c, hmem, hset⟩
    exact ⟨c, hmem, (charInSet_true_iff chars c).1 hset⟩
  · rintro ⟨c, hmem, hset⟩
    exact ⟨c, hmem, (charInSet_true_iff chars c).2 hset⟩

/-! ### ASCII case helpers (`strings.x:927`–`1078`) -/

/-- `unicode_ascii_to_lower` scalar mapping. -/
def asciiLowerCode (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

/-- `unicode_ascii_to_upper` scalar mapping. -/
def asciiUpperCode (c : Nat) : Nat :=
  if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

theorem asciiLowerCode_idem (c : Nat) :
    asciiLowerCode (asciiLowerCode c) = asciiLowerCode c := by
  unfold asciiLowerCode
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have h2 : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
    rw [if_pos h, if_neg h2]
  · rw [if_neg h, if_neg h]

theorem asciiUpperCode_idem (c : Nat) :
    asciiUpperCode (asciiUpperCode c) = asciiUpperCode c := by
  unfold asciiUpperCode
  by_cases h : 97 ≤ c ∧ c ≤ 122
  · have h2 : ¬ (97 ≤ c - 32 ∧ c - 32 ≤ 122) := by omega
    rw [if_pos h, if_neg h2]
  · rw [if_neg h, if_neg h]

theorem asciiUpperCode_asciiLowerCode (c : Nat) :
    asciiUpperCode (asciiLowerCode c) = asciiUpperCode c := by
  unfold asciiUpperCode asciiLowerCode
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have h2 : 97 ≤ c + 32 ∧ c + 32 ≤ 122 := by omega
    have h3 : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
    rw [if_pos h, if_pos h2, if_neg h3]
    omega
  · rw [if_neg h]

theorem asciiLowerCode_asciiUpperCode (c : Nat) :
    asciiLowerCode (asciiUpperCode c) = asciiLowerCode c := by
  unfold asciiUpperCode asciiLowerCode
  by_cases h : 97 ≤ c ∧ c ≤ 122
  · have h2 : 65 ≤ c - 32 ∧ c - 32 ≤ 90 := by omega
    have h3 : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
    rw [if_pos h, if_pos h2, if_neg h3]
    omega
  · rw [if_neg h]

/-- `strings_to_ascii_lower` (`strings.x:927`). -/
def asciiLowerMap (xs : List Nat) : List Nat := xs.map asciiLowerCode

/-- `strings_to_ascii_upper` (`strings.x:942`). -/
def asciiUpperMap (xs : List Nat) : List Nat := xs.map asciiUpperCode

theorem asciiLowerMap_length (xs : List Nat) :
    (asciiLowerMap xs).length = xs.length := by simp [asciiLowerMap]

theorem asciiUpperMap_length (xs : List Nat) :
    (asciiUpperMap xs).length = xs.length := by simp [asciiUpperMap]

theorem asciiLowerMap_idem (xs : List Nat) :
    asciiLowerMap (asciiLowerMap xs) = asciiLowerMap xs := by
  simp [asciiLowerMap, List.map_map, Function.comp_def, asciiLowerCode_idem]

theorem asciiUpperMap_idem (xs : List Nat) :
    asciiUpperMap (asciiUpperMap xs) = asciiUpperMap xs := by
  simp [asciiUpperMap, List.map_map, Function.comp_def, asciiUpperCode_idem]

theorem asciiUpperMap_asciiLowerMap (xs : List Nat) :
    asciiUpperMap (asciiLowerMap xs) = asciiUpperMap xs := by
  simp [asciiUpperMap, asciiLowerMap, List.map_map, Function.comp_def,
    asciiUpperCode_asciiLowerCode]

theorem asciiLowerMap_asciiUpperMap (xs : List Nat) :
    asciiLowerMap (asciiUpperMap xs) = asciiLowerMap xs := by
  simp [asciiUpperMap, asciiLowerMap, List.map_map, Function.comp_def,
    asciiLowerCode_asciiUpperCode]

/-- ASCII-only case-folding comparison (`strings_equal_ignore_ascii_case`,
    `strings.x:957`). -/
def equalIgnoreAux : List Nat → List Nat → Bool
  | [], [] => true
  | x :: xs, y :: ys =>
      (asciiLowerCode x == asciiLowerCode y) && equalIgnoreAux xs ys
  | _, _ => false

def equalIgnoreAsciiCase (a b : List Nat) : Bool := equalIgnoreAux a b

theorem bool_eq_of_iff {a b : Bool} (h : (a = true ↔ b = true)) : a = b := by
  cases a <;> cases b <;> simp_all

theorem equalIgnoreAux_iff (a b : List Nat) :
    equalIgnoreAux a b = true ↔
      a.length = b.length ∧ asciiLowerMap a = asciiLowerMap b := by
  induction a generalizing b with
  | nil =>
    cases b with
    | nil => simp [equalIgnoreAux, asciiLowerMap]
    | cons y ys => simp [equalIgnoreAux]
  | cons x xs ih =>
    cases b with
    | nil => simp [equalIgnoreAux]
    | cons y ys =>
      simp only [equalIgnoreAux, Bool.and_eq_true, beq_iff_eq, ih ys,
        List.length_cons, List.map_cons, asciiLowerMap, List.cons.injEq]
      constructor
      · rintro ⟨hxy, hlen, hmap⟩
        exact ⟨by omega, hxy, hmap⟩
      · rintro ⟨hlen, hxy, hmap⟩
        exact ⟨hxy, by omega, hmap⟩

theorem equalIgnoreAsciiCase_iff (a b : List Nat) :
    equalIgnoreAsciiCase a b = true ↔
      a.length = b.length ∧ asciiLowerMap a = asciiLowerMap b :=
  equalIgnoreAux_iff a b

theorem equalIgnoreAsciiCase_refl (a : List Nat) :
    equalIgnoreAsciiCase a a = true :=
  (equalIgnoreAsciiCase_iff a a).2 ⟨rfl, rfl⟩

theorem equalIgnoreAsciiCase_comm (a b : List Nat) :
    equalIgnoreAsciiCase a b = equalIgnoreAsciiCase b a := by
  apply bool_eq_of_iff
  rw [equalIgnoreAsciiCase_iff, equalIgnoreAsciiCase_iff]
  constructor
  · rintro ⟨h1, h2⟩; exact ⟨h1.symm, h2.symm⟩
  · rintro ⟨h1, h2⟩; exact ⟨h1.symm, h2.symm⟩

theorem equalIgnoreAsciiCase_trans {a b c : List Nat}
    (hab : equalIgnoreAsciiCase a b = true)
    (hbc : equalIgnoreAsciiCase b c = true) :
    equalIgnoreAsciiCase a c = true := by
  rw [equalIgnoreAsciiCase_iff] at hab hbc ⊢
  exact ⟨hab.1.trans hbc.1, hab.2.trans hbc.2⟩


/-! ## UTF-16 conversion and UTF-8 helpers (`utf8.x`) -/

/-- `utf8_is_surrogate` (`utf8.x:292`) on nonnegative code units. -/
def utf16IsSurrogate (u : Nat) : Bool := decide (55296 ≤ u ∧ u ≤ 57343)

/-- `utf8_is_valid_scalar` (`utf8.x:296`) on nonnegative integers. -/
def isValidScalar (c : Nat) : Bool :=
  if c > 1114111 then false else !utf16IsSurrogate c

theorem utf16IsSurrogate_true_iff (u : Nat) :
    utf16IsSurrogate u = true ↔ 55296 ≤ u ∧ u ≤ 57343 := by
  simp [utf16IsSurrogate]

theorem isValidScalar_true_iff (c : Nat) :
    isValidScalar c = true ↔ ValidScalar c := by
  unfold isValidScalar ValidScalar utf16IsSurrogate
  by_cases h : c > 1114111
  · have hle : ¬ c ≤ 1114111 := by omega
    simp [h, hle]
  · have hle : c ≤ 1114111 := by omega
    simp [h, hle]
    constructor
    · rintro hlt hc
      rcases hlt with hlt | hgt
      · omega
      · omega
    · intro h
      by_cases hlt : c < 55296
      · exact Or.inl hlt
      · exact Or.inr (h (by omega))

/-- `utf8_utf16_is_high_surrogate` (`utf8.x:439`). -/
def utf16IsHigh (u : Nat) : Bool := decide (55296 ≤ u ∧ u ≤ 56319)

/-- `utf8_utf16_is_low_surrogate` (`utf8.x:444`). -/
def utf16IsLow (u : Nat) : Bool := decide (56320 ≤ u ∧ u ≤ 57343)

/-- `utf8_scalar_utf16_length` (`utf8.x:433`). -/
def scalarUtf16Length (c : Nat) : Nat := if c < 65536 then 1 else 2

/-- `utf8_encoded_length` (`utf8.x:281`); same as `Utf8.encodedLength`. -/
def utf8EncodedLength (c : Nat) : Nat :=
  if c < 128 then 1 else if c < 2048 then 2 else if c < 65536 then 3 else 4

theorem utf8EncodedLength_eq (c : Nat) :
    utf8EncodedLength c = Utf8.encodedLength c := rfl

/-- `utf8_utf16_encode_scalar` (`utf8.x:455`) for nonnegative scalars. -/
def utf16EncodeScalar (c : Nat) : List Nat :=
  if c < 65536 then [c]
  else [55296 + ((c - 65536) >>> 10), 56320 + ((c - 65536) &&& 1023)]

def utf16High (c : Nat) : Nat := 55296 + ((c - 65536) >>> 10)
def utf16Low (c : Nat) : Nat := 56320 + ((c - 65536) &&& 1023)

theorem shiftRight10_eq (n : Nat) : n >>> 10 = n / 1024 := by
  rw [Nat.shiftRight_eq_div_pow]

theorem shiftRight8_eq (n : Nat) : n >>> 8 = n / 256 := by
  rw [Nat.shiftRight_eq_div_pow]

theorem and1023_eq (n : Nat) : n &&& 1023 = n % 1024 := by
  have h := Nat.and_two_pow_sub_one_eq_mod n 10
  have hp : (2 : Nat) ^ 10 - 1 = 1023 := by decide
  rw [hp] at h
  exact h

theorem and255_eq (n : Nat) : n &&& 255 = n % 256 := by
  have h := Nat.and_two_pow_sub_one_eq_mod n 8
  have hp : (2 : Nat) ^ 8 - 1 = 255 := by decide
  rw [hp] at h
  exact h

theorem utf16EncodeScalar_bmp (c : Nat) (h : c < 65536) :
    utf16EncodeScalar c = [c] := by
  simp [utf16EncodeScalar, h]

theorem utf16EncodeScalar_supp (c : Nat) (h : ¬ c < 65536) :
    utf16EncodeScalar c = [utf16High c, utf16Low c] := by
  simp [utf16EncodeScalar, utf16High, utf16Low, h]

theorem utf16EncodeScalar_length (c : Nat) :
    (utf16EncodeScalar c).length = scalarUtf16Length c := by
  unfold scalarUtf16Length
  by_cases h : c < 65536
  · rw [utf16EncodeScalar_bmp c h]; simp [h]
  · rw [utf16EncodeScalar_supp c h]; simp [h]

theorem utf16High_range (c : Nat) (hgt : ¬ c < 65536) (hmax : c ≤ 1114111) :
    55296 ≤ utf16High c ∧ utf16High c ≤ 56319 := by
  have hd : c - 65536 ≤ 1048575 := by omega
  have hqle : (c - 65536) / 1024 ≤ 1048575 / 1024 :=
    Nat.div_le_div_right hd
  have hc : 1048575 / 1024 = 1023 := by decide
  unfold utf16High
  rw [shiftRight10_eq]
  constructor <;> omega

theorem utf16Low_range (c : Nat) (hgt : ¬ c < 65536) :
    56320 ≤ utf16Low c ∧ utf16Low c ≤ 57343 := by
  have hmod := Nat.mod_lt (c - 65536) (show 0 < 1024 by decide)
  unfold utf16Low
  rw [and1023_eq]
  constructor <;> omega

theorem utf16DecodePair_eq (c : Nat) (hgt : ¬ c < 65536) :
    65536 + ((utf16High c - 55296) <<< 10) + (utf16Low c - 56320) = c := by
  unfold utf16High utf16Low
  rw [shiftRight10_eq, and1023_eq]
  have h1 : 55296 + (c - 65536) / 1024 - 55296 = (c - 65536) / 1024 :=
    Nat.add_sub_cancel_left _ _
  have h2 : 56320 + (c - 65536) % 1024 - 56320 = (c - 65536) % 1024 :=
    Nat.add_sub_cancel_left _ _
  rw [h1, h2, Nat.shiftLeft_eq]
  have hp : (2 : Nat) ^ 10 = 1024 := by decide
  rw [hp]
  have hmul : (c - 65536) / 1024 * 1024 = 1024 * ((c - 65536) / 1024) :=
    Nat.mul_comm _ _
  rw [hmul]
  have hdiv := Nat.div_add_mod (c - 65536) 1024
  omega

/-- `utf8_to_utf16` (`utf8.x:372`): concatenation of scalar encodings. -/
def utf16EncodeList : List Nat → List Nat
  | [] => []
  | c :: cs => utf16EncodeScalar c ++ utf16EncodeList cs

/-- `utf8_from_utf16` (`utf8.x:389`): errors become `none`.  The negative
    unit check is omitted because the model domain is `Nat`; units above
    65535 are rejected as in the source. -/
def utf16DecodeList : List Nat → Option (List Nat)
  | [] => some []
  | u :: rest =>
      if u > 65535 then none
      else if 55296 ≤ u ∧ u ≤ 57343 then
        if 56320 ≤ u then none
        else
          match rest with
          | [] => none
          | next :: rest' =>
              if next < 56320 ∨ next > 57343 then none
              else
                match utf16DecodeList rest' with
                | none => none
                | some cs =>
                    some ((65536 + ((u - 55296) <<< 10) + (next - 56320)) :: cs)
      else
        match utf16DecodeList rest with
        | none => none
        | some cs => some (u :: cs)

/-- `utf8_utf16_length` (`utf8.x:359`). -/
def utf16Length : List Nat → Nat
  | [] => 0
  | c :: cs => scalarUtf16Length c + utf16Length cs

theorem utf16EncodeList_length (cs : List Nat) :
    (utf16EncodeList cs).length = utf16Length cs := by
  induction cs with
  | nil => rfl
  | cons c cs ih =>
    simp only [utf16EncodeList, utf16Length, List.length_append, List.length_cons,
      utf16EncodeScalar_length, ih]

theorem utf16DecodeList_encodeList (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    utf16DecodeList (utf16EncodeList cs) = some cs := by
  induction cs with
  | nil => rfl
  | cons c cs ih =>
    have hc : ValidScalar c := h c (by simp)
    have hcs : ∀ x ∈ cs, ValidScalar x := by
      intro x hx; exact h x (by simp [hx])
    have ih' := ih hcs
    have hmax : c ≤ 1114111 := hc.1
    have hns : ¬ (55296 ≤ c ∧ c ≤ 57343) := hc.2
    by_cases hbmp : c < 65536
    · rw [utf16EncodeList, utf16EncodeScalar_bmp c hbmp]
      simp only [List.singleton_append]
      have hnotgt : ¬ c > 65535 := by omega
      unfold utf16DecodeList
      simp only [hnotgt, hns, ↓reduceIte]
      rw [ih']
    · have hgt64 : 65535 < c := by omega
      have hH := utf16High_range c hbmp hmax
      have hL := utf16Low_range c hbmp
      have hcode := utf16DecodePair_eq c hbmp
      have h1 : ¬ utf16High c > 65535 := by omega
      have h2 : 55296 ≤ utf16High c ∧ utf16High c ≤ 57343 := by omega
      have h3 : ¬ 56320 ≤ utf16High c := by omega
      have h4 : ¬ (utf16Low c < 56320 ∨ utf16Low c > 57343) := by omega
      rw [utf16EncodeList, utf16EncodeScalar_supp c hbmp]
      simp only [List.cons_append, List.singleton_append, List.nil_append]
      unfold utf16DecodeList
      simp only [h1, h2, h3, h4, ↓reduceIte]
      simp [ih', hcode]

/-- Concrete surrogate validation checks for `utf8_from_utf16`. -/
theorem utf16DecodeList_rejects_lone_high :
    utf16DecodeList [55296] = none := by decide

theorem utf16DecodeList_rejects_lone_low :
    utf16DecodeList [56320] = none := by decide

theorem utf16DecodeList_rejects_unpaired_high_followed_by_ascii :
    utf16DecodeList [55296, 65] = none := by decide

theorem utf16DecodeList_rejects_high_then_high :
    utf16DecodeList [55296, 55296] = none := by decide

theorem utf16DecodeList_rejects_out_of_range :
    utf16DecodeList [65536] = none := by decide

theorem utf16DecodeList_accepts_pair :
    utf16DecodeList [55296, 56320] = some [65536] := by decide

/-- `utf8_utf16_decode_pair` (`utf8.x:449`) when it succeeds. -/
def utf16DecodePair (high low : Nat) : Option Nat :=
  if 55296 ≤ high ∧ high ≤ 56319 ∧ 56320 ≤ low ∧ low ≤ 57343 then
    some (65536 + ((high - 55296) <<< 10) + (low - 56320))
  else none

theorem utf16DecodePair_encodeScalar (c : Nat) (hgt : ¬ c < 65536)
    (hmax : c ≤ 1114111) :
    utf16DecodePair (utf16High c) (utf16Low c) = some c := by
  have hH := utf16High_range c hgt hmax
  have hL := utf16Low_range c hgt
  have hcode := utf16DecodePair_eq c hgt
  simp [utf16DecodePair, hH.1, hH.2, hL.1, hL.2, hcode]

/-- `utf8_utf16_le_encode` (`utf8.x:482`). -/
def lePairForUnit (u : Nat) : List Nat := [u &&& 255, (u >>> 8) &&& 255]

def utf16LEEncode (cs : List Nat) : List Nat :=
  (utf16EncodeList cs).flatMap lePairForUnit

def utf16LEUnits : List Nat → List Nat
  | [] => []
  | [_] => []
  | a :: b :: rest => (a ||| (b <<< 8)) :: utf16LEUnits rest

/-- `utf8_utf16_le_decode` (`utf8.x:497`). -/
def utf16LEDecode (bs : List Nat) : Option (List Nat) :=
  if bs.length % 2 ≠ 0 then none
  else utf16DecodeList (utf16LEUnits bs)

theorem lePair_recombine (u : Nat) (hu : u < 65536) :
    (u &&& 255) ||| (((u >>> 8) &&& 255) <<< 8) = u := by
  rw [and255_eq, shiftRight8_eq, and255_eq]
  have hdivlt : u / 256 < 256 := by
    have hle : u ≤ 65535 := by omega
    have h1 : u / 256 ≤ 65535 / 256 := Nat.div_le_div_right (c := 256) hle
    have hc : 65535 / 256 = 255 := by decide
    omega
  rw [Nat.mod_eq_of_lt hdivlt]
  have hpow : (2 : Nat) ^ 8 = 256 := by decide
  rw [Nat.shiftLeft_eq, hpow, Nat.mul_comm (u / 256) 256]
  rw [Nat.or_comm]
  have hlow : u % 256 < 2 ^ 8 := by
    rw [hpow]; exact Nat.mod_lt u (by decide)
  have h := Nat.two_pow_add_eq_or_of_lt hlow (u / 256)
  rw [hpow] at h
  rw [← h]
  exact Nat.div_add_mod u 256

theorem utf16LEUnits_pair (u : Nat) (hu : u < 65536) (rest : List Nat) :
    utf16LEUnits (lePairForUnit u ++ rest) = u :: utf16LEUnits rest := by
  unfold lePairForUnit
  change ((u &&& 255) ||| (((u >>> 8) &&& 255) <<< 8)) :: utf16LEUnits rest =
    u :: utf16LEUnits rest
  rw [lePair_recombine u hu]

theorem utf16LEUnits_flatMap_lePair (units : List Nat)
    (hu : ∀ u ∈ units, u < 65536) :
    utf16LEUnits (units.flatMap lePairForUnit) = units := by
  induction units with
  | nil => rfl
  | cons u rest ih =>
    have hu' : u < 65536 := hu u (by simp)
    have hrest : ∀ x ∈ rest, x < 65536 := by
      intro x hx; exact hu x (by simp [hx])
    change utf16LEUnits (lePairForUnit u ++ rest.flatMap lePairForUnit) =
      u :: rest
    rw [utf16LEUnits_pair u hu' (rest.flatMap lePairForUnit), ih hrest]

theorem utf16EncodeList_units_lt (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    ∀ u ∈ utf16EncodeList cs, u < 65536 := by
  induction cs with
  | nil => intro u hu; simp [utf16EncodeList] at hu
  | cons c cs ih =>
    have hc : ValidScalar c := h c (by simp)
    have hcs : ∀ x ∈ cs, ValidScalar x := by
      intro x hx; exact h x (by simp [hx])
    intro u hu
    rw [utf16EncodeList] at hu
    rcases List.mem_append.1 hu with hmem | hmem
    · rw [utf16EncodeScalar] at hmem
      split at hmem
      · simp at hmem; subst hmem; omega
      · simp at hmem
        rcases hmem with rfl | rfl
        · rcases utf16High_range c (by omega) hc.1 with ⟨hH1, hH2⟩
          change utf16High c < 65536
          omega
        · rcases utf16Low_range c (by omega) with ⟨hL1, hL2⟩
          change utf16Low c < 65536
          omega
    · exact ih hcs u hmem

theorem flatMap_lePairForUnit_length (units : List Nat) :
    (units.flatMap lePairForUnit).length = 2 * units.length := by
  induction units with
  | nil => rfl
  | cons u rest ih =>
    change (lePairForUnit u ++ rest.flatMap lePairForUnit).length =
      2 * (rest.length + 1)
    rw [List.length_append, ih]
    unfold lePairForUnit
    simp
    omega

theorem utf16LEDecode_encode (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    utf16LEDecode (utf16LEEncode cs) = some cs := by
  unfold utf16LEDecode utf16LEEncode
  have hlen := flatMap_lePairForUnit_length (utf16EncodeList cs)
  have hmod : ((utf16EncodeList cs).flatMap lePairForUnit).length % 2 = 0 := by
    rw [hlen]
    exact Nat.mul_mod_right 2 (utf16EncodeList cs).length
  have hnot : ¬ ((utf16EncodeList cs).flatMap lePairForUnit).length % 2 ≠ 0 := by
    intro hne; exact hne hmod
  simp only [hnot, ↓reduceIte]
  rw [utf16LEUnits_flatMap_lePair (utf16EncodeList cs)
    (utf16EncodeList_units_lt cs h)]
  exact utf16DecodeList_encodeList cs h

theorem utf16LEDecode_rejects_odd :
    utf16LEDecode [1, 2, 3] = none := by decide

/-- `utf8_byte_length` (`utf8.x:308`). -/
def utf8ByteLength : List Nat → Nat
  | [] => 0
  | c :: cs => utf8EncodedLength c + utf8ByteLength cs

theorem utf8ByteLength_encodeList (cs : List Nat) :
    (cs.flatMap Utf8.encodeScalar).length = utf8ByteLength cs := by
  induction cs with
  | nil => rfl
  | cons c cs ih =>
    change (Utf8.encodeScalar c ++ cs.flatMap Utf8.encodeScalar).length =
      utf8EncodedLength c + utf8ByteLength cs
    rw [List.length_append, ih, utf8EncodedLength_eq]
    exact congrArg (fun n => n + utf8ByteLength cs) (Utf8.encodedLength_encodeScalar c)

/-- `utf8_replacement_character` (`utf8.x:275`). -/
def utf8ReplacementCharacter : Nat := 65533

/-- `utf8_is_utf16_surrogate` (`utf8.x:535`) on nonnegative code units. -/
def utf8IsUtf16Surrogate (u : Nat) : Bool := decide (55296 ≤ u ∧ u ≤ 57343)

theorem utf8IsUtf16Surrogate_eq (u : Nat) :
    utf8IsUtf16Surrogate u = utf16IsSurrogate u := rfl


/-! ## Byte strings and conversions (`bytes.x`) -/

/-- Model of X's byte invariant: every element is in `0..255`. -/
def ByteList (bs : List Nat) : Prop := ∀ b ∈ bs, b < 256

/-- `bytes_from_string` (`bytes.x:15`): UTF-8 encoding of each scalar. -/
def bytesFromString (cs : List Nat) : List Nat :=
  cs.flatMap Utf8.encodeScalar

/-- Fuel-based strict decoder corresponding to `bytes_to_string`. -/
def decodeAllAux : Nat → List Nat → Option (List Nat)
  | 0, [] => some []
  | 0, _ :: _ => none
  | _ + 1, [] => some []
  | n + 1, bs =>
      match Utf8.decodeOne bs with
      | none => none
      | some (c, rest) =>
          match decodeAllAux n rest with
          | none => none
          | some cs => some (c :: cs)

def decodeAll (bs : List Nat) : Option (List Nat) :=
  decodeAllAux bs.length bs

/-- `bytes_to_string` (`bytes.x:19`): `none` for invalid UTF-8, otherwise
    the decoded scalar list. -/
def bytesToString (bs : List Nat) : Option (List Nat) :=
  if Utf8.validUTF8 bs then decodeAll bs else none

theorem bytesFromString_valid (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    Utf8.validUTF8 (bytesFromString cs) = true := by
  unfold bytesFromString
  exact Utf8.validUTF8_flatMap cs h

theorem decodesAll_fromString (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    Utf8.DecodesAll (bytesFromString cs) cs := by
  induction cs with
  | nil => exact Utf8.DecodesAll.nil
  | cons c cs ih =>
    have hc : ValidScalar c := h c (by simp)
    have hcs : ∀ x ∈ cs, ValidScalar x := by
      intro x hx; exact h x (by simp [hx])
    unfold bytesFromString
    rw [List.flatMap_cons]
    exact Utf8.DecodesAll.cons
      (Utf8.decodeOne_encodeScalar c hc (cs.flatMap Utf8.encodeScalar))
      (ih hcs)

theorem bytesFromString_length (cs : List Nat) :
    (bytesFromString cs).length = utf8ByteLength cs := by
  unfold bytesFromString
  exact utf8ByteLength_encodeList cs

theorem encodedLength_pos (c : Nat) : 1 ≤ Utf8.encodedLength c := by
  unfold Utf8.encodedLength
  by_cases h1 : c < 128
  · simp [h1]
  · by_cases h2 : c < 2048
    · simp [h1, h2]
    · by_cases h3 : c < 65536
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem decodeAllAux_flatMap (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    ∀ n, (cs.flatMap Utf8.encodeScalar).length ≤ n →
      decodeAllAux n (cs.flatMap Utf8.encodeScalar) = some cs := by
  induction cs with
  | nil =>
    intro n _
    cases n <;> rfl
  | cons c cs ih =>
    have hc : ValidScalar c := h c (by simp)
    have hcs : ∀ x ∈ cs, ValidScalar x := by
      intro x hx; exact h x (by simp [hx])
    intro n hn
    cases n with
    | zero =>
      have hpos : (Utf8.encodeScalar c).length ≥ 1 := by
        rw [Utf8.encodedLength_encodeScalar]
        exact encodedLength_pos c
      simp only [List.flatMap_cons, List.length_append] at hn
      omega
    | succ m =>
      have hdec := Utf8.decodeOne_encodeScalar c hc (cs.flatMap Utf8.encodeScalar)
      have hpos : (Utf8.encodeScalar c).length ≥ 1 := by
        rw [Utf8.encodedLength_encodeScalar]
        exact encodedLength_pos c
      have hle : (cs.flatMap Utf8.encodeScalar).length ≤ m := by
        simp only [List.flatMap_cons, List.length_append] at hn
        omega
      cases hsc : Utf8.encodeScalar c with
      | nil =>
        rw [hsc] at hpos
        simp at hpos
      | cons b0 tail =>
        have hgoal : List.flatMap Utf8.encodeScalar (c :: cs) =
            b0 :: (tail ++ cs.flatMap Utf8.encodeScalar) := by
          simp [List.flatMap_cons, hsc]
        rw [hgoal]
        have hdec' : Utf8.decodeOne
            (b0 :: (tail ++ cs.flatMap Utf8.encodeScalar)) =
            some (c, cs.flatMap Utf8.encodeScalar) := by
          rw [← hgoal]
          exact hdec
        unfold decodeAllAux
        simp only [hdec']
        rw [ih hcs m hle]

theorem decodeAll_flatMap (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    decodeAll (cs.flatMap Utf8.encodeScalar) = some cs := by
  unfold decodeAll
  exact decodeAllAux_flatMap cs h _ (Nat.le_refl _)

theorem bytesToString_fromString (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    bytesToString (bytesFromString cs) = some cs := by
  unfold bytesToString bytesFromString
  rw [Utf8.validUTF8_flatMap cs h]
  simp only [↓reduceIte]
  exact decodeAll_flatMap cs h

theorem bytesToString_invalid (bs : List Nat)
    (h : Utf8.validUTF8 bs = false) :
    bytesToString bs = none := by
  unfold bytesToString
  simp only [h, Bool.false_eq_true, ↓reduceIte]

/-! ### `bytes_append_char` (`bytes.x:810`) -/

def bytesAppendChar (data : List Nat) (c : Nat) : List Nat :=
  if c ≤ 127 then data ++ [c]
  else if c ≤ 2047 then
    data ++ [192 ||| (c >>> 6), 128 ||| (c &&& 63)]
  else if c ≤ 65535 then
    data ++ [224 ||| (c >>> 12), 128 ||| ((c >>> 6) &&& 63),
      128 ||| (c &&& 63)]
  else
    data ++ [240 ||| (c >>> 18), 128 ||| ((c >>> 12) &&& 63),
      128 ||| ((c >>> 6) &&& 63), 128 ||| (c &&& 63)]

theorem shiftRight6_eq (n : Nat) : n >>> 6 = n / 64 := by
  rw [Nat.shiftRight_eq_div_pow]

theorem shiftRight12_eq (n : Nat) : n >>> 12 = n / 4096 := by
  rw [Nat.shiftRight_eq_div_pow]

theorem shiftRight18_eq (n : Nat) : n >>> 18 = n / 262144 := by
  rw [Nat.shiftRight_eq_div_pow]

theorem and63_eq (n : Nat) : n &&& 63 = n % 64 := by
  have h := Nat.and_two_pow_sub_one_eq_mod n 6
  have hp : (2 : Nat) ^ 6 - 1 = 63 := by decide
  rw [hp] at h
  exact h

theorem or_eq_add_of_base (base b k a : Nat) (hbase : base = 2 ^ k * a)
    (hb : b < 2 ^ k) :
    base ||| b = base + b := by
  rw [hbase]
  exact (Nat.two_pow_add_eq_or_of_lt hb a).symm

theorem or192_shift6 (c : Nat) (hc : c < 2048) :
    192 ||| (c >>> 6) = 192 + c / 64 := by
  rw [shiftRight6_eq]
  have hle : c / 64 ≤ 2047 / 64 := Nat.div_le_div_right (c := 64) (show c ≤ 2047 by omega)
  have hc' : 2047 / 64 = 31 := by decide
  have hq : c / 64 < 64 := by omega
  have hb : c / 64 < 2 ^ 6 := by
    have hp : (2 : Nat) ^ 6 = 64 := by decide
    rw [hp]; exact hq
  exact or_eq_add_of_base 192 (c / 64) 6 3 (by decide) hb

theorem or128_and63 (c : Nat) :
    128 ||| (c &&& 63) = 128 + c % 64 := by
  rw [and63_eq]
  have hb : c % 64 < 2 ^ 6 := by
    have hp : (2 : Nat) ^ 6 = 64 := by decide
    rw [hp]; exact Nat.mod_lt c (by decide)
  exact or_eq_add_of_base 128 (c % 64) 6 2 (by decide) hb

theorem or128_shift6_and63 (c : Nat) :
    128 ||| ((c >>> 6) &&& 63) = 128 + (c / 64) % 64 := by
  rw [shiftRight6_eq, and63_eq]
  have hb : (c / 64) % 64 < 2 ^ 6 := by
    have hp : (2 : Nat) ^ 6 = 64 := by decide
    rw [hp]; exact Nat.mod_lt (c / 64) (by decide)
  exact or_eq_add_of_base 128 ((c / 64) % 64) 6 2 (by decide) hb

theorem or224_shift12 (c : Nat) (hc : c < 65536) :
    224 ||| (c >>> 12) = 224 + c / 4096 := by
  rw [shiftRight12_eq]
  have hle : c / 4096 ≤ 65535 / 4096 := Nat.div_le_div_right (c := 4096) (show c ≤ 65535 by omega)
  have hc' : 65535 / 4096 = 15 := by decide
  have hq : c / 4096 < 32 := by omega
  have hb : c / 4096 < 2 ^ 5 := by
    have hp : (2 : Nat) ^ 5 = 32 := by decide
    rw [hp]; exact hq
  exact or_eq_add_of_base 224 (c / 4096) 5 7 (by decide) hb

theorem or128_shift12_and63 (c : Nat) :
    128 ||| ((c >>> 12) &&& 63) = 128 + (c / 4096) % 64 := by
  rw [shiftRight12_eq, and63_eq]
  have hb : (c / 4096) % 64 < 2 ^ 6 := by
    have hp : (2 : Nat) ^ 6 = 64 := by decide
    rw [hp]; exact Nat.mod_lt (c / 4096) (by decide)
  exact or_eq_add_of_base 128 ((c / 4096) % 64) 6 2 (by decide) hb

theorem or240_shift18 (c : Nat) (hc : c ≤ 1114111) :
    240 ||| (c >>> 18) = 240 + c / 262144 := by
  rw [shiftRight18_eq]
  have hle : c / 262144 ≤ 1114111 / 262144 :=
    Nat.div_le_div_right (c := 262144) hc
  have hc' : 1114111 / 262144 = 4 := by decide
  have hq : c / 262144 < 16 := by omega
  have hb : c / 262144 < 2 ^ 4 := by
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp]; exact hq
  exact or_eq_add_of_base 240 (c / 262144) 4 15 (by decide) hb

/-- Bitwise `bytes_append_char` agrees with the canonical UTF-8 encoder on
    every Unicode scalar value. -/
theorem bytesAppendChar_eq_encodeScalar (data : List Nat) (c : Nat)
    (hc : ValidScalar c) :
    bytesAppendChar data c = data ++ Utf8.encodeScalar c := by
  unfold bytesAppendChar
  have hmax : c ≤ 1114111 := hc.1
  by_cases h1 : c ≤ 127
  · rw [if_pos h1]
    have hlt : c < 128 := by omega
    rw [Utf8.encodeScalar_one c hlt]
  · rw [if_neg h1]
    have h1' : ¬ c < 128 := by omega
    by_cases h2 : c ≤ 2047
    · rw [if_pos h2]
      have hlt : c < 2048 := by omega
      rw [Utf8.encodeScalar_two c h1' hlt, or192_shift6 c hlt, or128_and63]
    · rw [if_neg h2]
      have h2' : ¬ c < 2048 := by omega
      by_cases h3 : c ≤ 65535
      · rw [if_pos h3]
        have hlt : c < 65536 := by omega
        rw [Utf8.encodeScalar_three c h1' h2' hlt, or224_shift12 c hlt,
          or128_shift6_and63, or128_and63]
      · rw [if_neg h3]
        have h3' : ¬ c < 65536 := by omega
        rw [Utf8.encodeScalar_four c h1' h2' h3', or240_shift18 c hmax,
          or128_shift12_and63, or128_shift6_and63, or128_and63]

theorem encodeScalar_bytes_lt (c : Nat) (hc : ValidScalar c) :
    ∀ b ∈ Utf8.encodeScalar c, b < 256 := by
  intro b hb
  have hmax : c ≤ 1114111 := hc.1
  by_cases h1 : c < 128
  · rw [Utf8.encodeScalar_one c h1] at hb
    simp at hb; subst hb; omega
  · by_cases h2 : c < 2048
    · rw [Utf8.encodeScalar_two c h1 h2] at hb
      have hq : c / 64 < 32 := by
        have := Nat.div_le_div_right (c := 64) (show c ≤ 2047 by omega)
        have hc' : 2047 / 64 = 31 := by decide
        omega
      have hm := Nat.mod_lt c (show 0 < 64 by decide)
      simp at hb
      rcases hb with rfl | rfl <;> omega
    · by_cases h3 : c < 65536
      · rw [Utf8.encodeScalar_three c h1 h2 h3] at hb
        have hq : c / 4096 < 16 := by
          have := Nat.div_le_div_right (c := 4096) (show c ≤ 65535 by omega)
          have hc' : 65535 / 4096 = 15 := by decide
          omega
        have hm1 := Nat.mod_lt (c / 64) (show 0 < 64 by decide)
        have hm2 := Nat.mod_lt c (show 0 < 64 by decide)
        simp at hb
        rcases hb with rfl | rfl | rfl <;> omega
      · rw [Utf8.encodeScalar_four c h1 h2 h3] at hb
        have hq : c / 262144 < 16 := by
          have := Nat.div_le_div_right (c := 262144) hmax
          have hc' : 1114111 / 262144 = 4 := by decide
          omega
        have hm1 := Nat.mod_lt (c / 4096) (show 0 < 64 by decide)
        have hm2 := Nat.mod_lt (c / 64) (show 0 < 64 by decide)
        have hm3 := Nat.mod_lt c (show 0 < 64 by decide)
        simp at hb
        rcases hb with rfl | rfl | rfl | rfl <;> omega

theorem bytesAppendChar_bytes (data : List Nat) (c : Nat)
    (hd : ByteList data) (hc : ValidScalar c) :
    ByteList (bytesAppendChar data c) := by
  rw [bytesAppendChar_eq_encodeScalar data c hc]
  intro b hb
  rcases List.mem_append.1 hb with h | h
  · exact hd b h
  · exact encodeScalar_bytes_lt c hc b h

/-! ### Basic byte list predicates and operations -/

/-- `bytes_get` (`bytes.x:41`) for nonnegative indices. -/
def bytesGet (bs : List Nat) (index : Nat) : Option Nat := bs[index]?

theorem bytesGet_some_iff (bs : List Nat) (index b : Nat) :
    bytesGet bs index = some b ↔
      index < bs.length ∧ bs[index]? = some b := by
  unfold bytesGet
  constructor
  · intro h
    have hg := (List.getElem?_eq_some_iff).1 h
    exact ⟨hg.1, h⟩
  · rintro ⟨_, h⟩
    exact h

/-- `bytes_starts_with` (`bytes.x:164`). -/
def bytesStartsWith (data pre : List Nat) : Bool := startsWith data pre

theorem bytesStartsWith_true_iff (data pre : List Nat) :
    bytesStartsWith data pre = true ↔ ∃ r, data = pre ++ r :=
  startsWith_true_iff data pre

/-- `bytes_ends_with` (`bytes.x:175`). -/
def bytesEndsWith (data suf : List Nat) : Bool := endsWith data suf

theorem bytesEndsWith_true_iff (data suf : List Nat) :
    bytesEndsWith data suf = true ↔ ∃ r, data = r ++ suf :=
  endsWith_true_iff data suf

/-- `bytes_find` (`bytes.x:73`). -/
def bytesFind (data needle : List Nat) : Option Nat := find data needle

theorem bytesFind_eq_stringsFind (data needle : List Nat) :
    bytesFind data needle = find data needle := rfl

/-- `bytes_equal` (`bytes.x:102`). -/
def bytesEqual (a b : List Nat) : Bool := decide (a = b)

theorem bytesEqual_true_iff (a b : List Nat) :
    bytesEqual a b = true ↔ a = b := by
  simp [bytesEqual]

/-- `bytes_compare` (`bytes.x:118`). -/
def bytesCompare (a b : List Nat) : Int := compareList a b

theorem bytesCompare_eq_zero_iff (a b : List Nat) :
    bytesCompare a b = 0 ↔ a = b :=
  compareList_eq_zero_iff a b

/-- `bytes_count` (`bytes.x:388`). -/
def bytesCount (data needle : List Nat) : Nat := count data needle

/-- `bytes_internal_space` (`bytes.x:508`). -/
def bytesSpace (b : Nat) : Bool :=
  decide (b = 32 ∨ b = 9 ∨ b = 10 ∨ b = 11 ∨ b = 12 ∨ b = 13)

theorem bytesSpace_true_iff (b : Nat) :
    bytesSpace b = true ↔
      b = 32 ∨ b = 9 ∨ b = 10 ∨ b = 11 ∨ b = 12 ∨ b = 13 := by
  simp [bytesSpace]

/-- `bytes_trim_space` (`bytes.x:512`). -/
def bytesTrimSpace (bs : List Nat) : List Nat := trim bytesSpace bs

theorem bytesTrimSpace_idem (bs : List Nat) :
    bytesTrimSpace (bytesTrimSpace bs) = bytesTrimSpace bs :=
  trim_idem bytesSpace bs

theorem bytesTrimSpace_length_le (bs : List Nat) :
    (bytesTrimSpace bs).length ≤ bs.length :=
  trim_length_le bytesSpace bs

theorem bytesTrimSpace_all (bs : List Nat)
    (h : ∀ b ∈ bs, bytesSpace b = true) :
    bytesTrimSpace bs = [] :=
  trim_all bytesSpace bs h

/-- `bytes_slice` (`bytes.x:65`) for nonnegative bounds (`end` is named
    `stop` because `end` is a Lean keyword). -/
def bytesSlice (data : List Nat) (start stop : Nat) : List Nat :=
  (data.drop start).take (stop - start)

theorem bytesSlice_length (data : List Nat) (start stop : Nat)
    (hs : start ≤ stop) (he : stop ≤ data.length) :
    (bytesSlice data start stop).length = stop - start := by
  unfold bytesSlice
  rw [List.length_take]
  have hlen : (data.drop start).length = data.length - start := List.length_drop
  rw [hlen]
  omega


/-! ## Go `unicode/utf16` compatibility (`goutf16.x`) -/

/-- `goutf16_is_surrogate` (`goutf16.x:19`) on nonnegative runes. -/
def goUtf16IsSurrogate (r : Nat) : Bool := decide (55296 ≤ r ∧ r < 57344)

/-- `goutf16_rune_len` (`goutf16.x:23`).  The source's `r < 0` branch is
    omitted because the model domain is `Nat`; all nonnegative branches match. -/
def goUtf16RuneLen (r : Nat) : Int :=
  if r < 55296 then 1
  else if r < 57344 then -1
  else if r < 65536 then 1
  else if r ≤ 1114111 then 2
  else -1

/-- Valid Go UTF-16 rune (positive `goutf16_rune_len`). -/
def GoValidRune (r : Nat) : Prop :=
  r < 55296 ∨ (57344 ≤ r ∧ r < 65536) ∨ (65536 ≤ r ∧ r ≤ 1114111)

theorem goUtf16RuneLen_bmp (r : Nat) (h : r < 55296) :
    goUtf16RuneLen r = 1 := by
  simp [goUtf16RuneLen, h]

theorem goUtf16RuneLen_surrogate (r : Nat) (h1 : 55296 ≤ r) (h2 : r < 57344) :
    goUtf16RuneLen r = -1 := by
  have h1' : ¬ r < 55296 := by omega
  have h2' : r < 57344 := h2
  simp [goUtf16RuneLen, h1', h2']

theorem goUtf16RuneLen_upper_bmp (r : Nat) (h1 : 57344 ≤ r) (h2 : r < 65536) :
    goUtf16RuneLen r = 1 := by
  have h1' : ¬ r < 55296 := by omega
  have h2' : ¬ r < 57344 := by omega
  simp [goUtf16RuneLen, h1', h2', h2]

theorem goUtf16RuneLen_supplementary (r : Nat) (h1 : 65536 ≤ r) (h2 : r ≤ 1114111) :
    goUtf16RuneLen r = 2 := by
  have h1' : ¬ r < 55296 := by omega
  have h2' : ¬ r < 57344 := by omega
  have h3' : ¬ r < 65536 := by omega
  simp [goUtf16RuneLen, h1', h2', h3', h2]

theorem goUtf16RuneLen_above_max (r : Nat) (h : r > 1114111) :
    goUtf16RuneLen r = -1 := by
  have h1' : ¬ r < 55296 := by omega
  have h2' : ¬ r < 57344 := by omega
  have h3' : ¬ r < 65536 := by omega
  have h4' : ¬ r ≤ 1114111 := by omega
  simp [goUtf16RuneLen, h1', h2', h3', h4']

/-- `goutf16_decode_rune` (`goutf16.x:34`). -/
def goUtf16DecodeRune (r1 r2 : Nat) : Nat :=
  if 55296 ≤ r1 ∧ r1 < 56320 ∧ 56320 ≤ r2 ∧ r2 < 57344 then
    (r1 - 55296) * 1024 + (r2 - 56320) + 65536
  else 65533

/-- `goutf16_encode_rune` (`goutf16.x:42`).  As in the source, only
    supplementary runes in `0x10000..0x10FFFF` produce a surrogate pair;
    all other inputs (including BMP runes) return `(0xFFFD, 0xFFFD)`. -/
def goUtf16EncodeRune (r : Nat) : Nat × Nat :=
  if r < 65536 ∨ r > 1114111 then (65533, 65533)
  else
    let value := r - 65536
    (55296 + (value >>> 10), 56320 + (value &&& 1023))

theorem goUtf16EncodeRune_supplementary (r : Nat) (h1 : 65536 ≤ r)
    (h2 : r ≤ 1114111) :
    goUtf16EncodeRune r = (utf16High r, utf16Low r) := by
  have hnot : ¬ (r < 65536 ∨ r > 1114111) := by omega
  simp [goUtf16EncodeRune, utf16High, utf16Low, hnot]

theorem goUtf16DecodeRune_encodeRune (r : Nat) (h1 : 65536 ≤ r)
    (h2 : r ≤ 1114111) :
    goUtf16DecodeRune (goUtf16EncodeRune r).1 (goUtf16EncodeRune r).2 = r := by
  rw [goUtf16EncodeRune_supplementary r h1 h2]
  unfold goUtf16DecodeRune
  have hH := utf16High_range r (by omega) h2
  have hL := utf16Low_range r (by omega)
  have hcond : 55296 ≤ utf16High r ∧ utf16High r < 56320 ∧
      56320 ≤ utf16Low r ∧ utf16Low r < 57344 := by omega
  rw [if_pos hcond]
  unfold utf16High utf16Low
  rw [shiftRight10_eq, and1023_eq]
  have hs1 : 55296 + (r - 65536) / 1024 - 55296 =
      (r - 65536) / 1024 := Nat.add_sub_cancel_left _ _
  have hs2 : 56320 + (r - 65536) % 1024 - 56320 =
      (r - 65536) % 1024 := Nat.add_sub_cancel_left _ _
  rw [hs1, hs2]
  have hdiv := Nat.div_add_mod (r - 65536) 1024
  have hmul : (r - 65536) / 1024 * 1024 = 1024 * ((r - 65536) / 1024) :=
    Nat.mul_comm _ _
  rw [hmul]
  omega

/-- `goutf16_append_rune` (`goutf16.x:51`) as a pure list append. -/
def goUtf16AppendRune (r : Nat) : List Nat :=
  if r < 55296 then [r]
  else if 57344 ≤ r ∧ r < 65536 then [r]
  else if 65536 ≤ r ∧ r ≤ 1114111 then
    let p := goUtf16EncodeRune r
    [p.1, p.2]
  else [65533]

/-- `goutf16_encode` (`goutf16.x:68`). -/
def goUtf16Encode (s : List Nat) : List Nat :=
  s.flatMap goUtf16AppendRune

/-- `goutf16_decode` (`goutf16.x:79`).  The pattern split on one/two leading
    units makes the structural recursion explicit; it is definitionally the
    source loop. -/
def goUtf16Decode : List Nat → List Nat
  | [] => []
  | r :: [] =>
      if r < 55296 ∨ r ≥ 57344 then [r]
      else [65533]
  | r :: next :: rest =>
      if r < 55296 ∨ r ≥ 57344 then
        r :: goUtf16Decode (next :: rest)
      else if r < 56320 then
        if 56320 ≤ next ∧ next < 57344 then
          goUtf16DecodeRune r next :: goUtf16Decode rest
        else
          65533 :: goUtf16Decode (next :: rest)
      else
        65533 :: goUtf16Decode (next :: rest)

theorem goUtf16Decode_appendRune (r : Nat) (hr : GoValidRune r)
    (rest : List Nat) :
    goUtf16Decode (goUtf16AppendRune r ++ rest) = r :: goUtf16Decode rest := by
  rcases hr with hlt | ⟨hlo, hhi⟩ | ⟨hlo, hhi⟩
  · -- BMP below surrogates
    rw [show goUtf16AppendRune r = [r] by simp [goUtf16AppendRune, hlt]]
    simp only [List.singleton_append]
    cases rest with
    | nil =>
      rw [goUtf16Decode.eq_2, goUtf16Decode.eq_1]
      simp [hlt]
    | cons next rest' =>
      rw [goUtf16Decode.eq_3]
      simp [hlt]
  · -- BMP above surrogates
    have h1 : ¬ r < 55296 := by omega
    have hcond2 : 57344 ≤ r ∧ r < 65536 := ⟨hlo, hhi⟩
    rw [show goUtf16AppendRune r = [r] by
      simp [goUtf16AppendRune, h1, hcond2]]
    simp only [List.singleton_append]
    cases rest with
    | nil =>
      rw [goUtf16Decode.eq_2, goUtf16Decode.eq_1]
      have hor : r < 55296 ∨ r ≥ 57344 := by omega
      simp [hor]
    | cons next rest' =>
      rw [goUtf16Decode.eq_3]
      have hor : r < 55296 ∨ r ≥ 57344 := by omega
      simp [hor]
  · -- supplementary surrogate pair
    have h1 : ¬ r < 55296 := by omega
    have h2 : ¬ (57344 ≤ r ∧ r < 65536) := by omega
    have hcond3 : 65536 ≤ r ∧ r ≤ 1114111 := ⟨hlo, hhi⟩
    have hap : goUtf16AppendRune r = [utf16High r, utf16Low r] := by
      unfold goUtf16AppendRune
      rw [if_neg h1, if_neg h2, if_pos hcond3]
      simp [goUtf16EncodeRune_supplementary r hlo hhi]
    rw [hap]
    simp only [List.cons_append, List.singleton_append, List.nil_append]
    rw [goUtf16Decode.eq_3]
    have hH := utf16High_range r (by omega) hhi
    have hL := utf16Low_range r (by omega)
    have hfirst : ¬ (utf16High r < 55296 ∨ utf16High r ≥ 57344) := by omega
    have hhighlt : utf16High r < 56320 := by omega
    have hlowcond : 56320 ≤ utf16Low r ∧ utf16Low r < 57344 := by omega
    have hcode : goUtf16DecodeRune (utf16High r) (utf16Low r) = r := by
      have hc := goUtf16DecodeRune_encodeRune r hlo hhi
      rw [goUtf16EncodeRune_supplementary r hlo hhi] at hc
      exact hc
    rw [if_neg hfirst, if_pos hhighlt, if_pos hlowcond, hcode]

theorem goUtf16Encode_valid (cs : List Nat)
    (h : ∀ r ∈ cs, GoValidRune r) :
    goUtf16Decode (goUtf16Encode cs) = cs := by
  induction cs with
  | nil => rw [show goUtf16Encode [] = [] by rfl, goUtf16Decode.eq_1]
  | cons r rest ih =>
    have hr : GoValidRune r := h r (by simp)
    have hrest : ∀ x ∈ rest, GoValidRune x := by
      intro x hx; exact h x (by simp [hx])
    unfold goUtf16Encode at ih ⊢
    rw [List.flatMap_cons]
    rw [goUtf16Decode_appendRune r hr (rest.flatMap goUtf16AppendRune)]
    rw [ih hrest]

/-- Concrete surrogate / invalid rune behavior. -/
theorem goUtf16Encode_replaces_surrogate :
    goUtf16Encode [55296] = [65533] := by decide

theorem goUtf16Encode_replaces_above_max :
    goUtf16Encode [1114112] = [65533] := by decide

theorem goUtf16Decode_replaces_lone_high :
    goUtf16Decode [55296] = [65533] := by decide

theorem goUtf16Decode_replaces_lone_low :
    goUtf16Decode [56320] = [65533] := by decide

theorem goUtf16Decode_decodes_pair :
    goUtf16Decode [55296, 56320] = [65536] := by decide

theorem goUtf16Decode_high_then_ascii :
    goUtf16Decode [55296, 65] = [65533, 65] := by decide


/-! ## Go `unicode/utf8` compatibility (`goutf8.x`) -/

/-- `goutf8_rune_width` (`goutf8.x:33`).  The source's `r < 0` case is
    omitted because the model domain is `Nat`. -/
def goRuneWidth (r : Nat) : Nat :=
  if r > 1114111 then 0
  else if 55296 ≤ r ∧ r ≤ 57343 then 0
  else if r < 128 then 1
  else if r < 2048 then 2
  else if r < 65536 then 3
  else 4

theorem goRuneWidth_eq_zero_gt (r : Nat) (h : r > 1114111) :
    goRuneWidth r = 0 := by
  simp [goRuneWidth, h]

theorem goRuneWidth_eq_zero_surrogate (r : Nat)
    (h : 55296 ≤ r ∧ r ≤ 57343) : goRuneWidth r = 0 := by
  have hgt : ¬ r > 1114111 := by omega
  simp [goRuneWidth, hgt, h]

theorem goRuneWidth_of_valid (r : Nat) (h : ValidScalar r) :
    1 ≤ goRuneWidth r := by
  have hmax : r ≤ 1114111 := h.1
  have hns : ¬ (55296 ≤ r ∧ r ≤ 57343) := h.2
  have hgt : ¬ r > 1114111 := by omega
  unfold goRuneWidth
  rw [if_neg hgt, if_neg hns]
  by_cases h1 : r < 128
  · rw [if_pos h1]; omega
  · rw [if_neg h1]
    by_cases h2 : r < 2048
    · rw [if_pos h2]; omega
    · rw [if_neg h2]
      by_cases h3 : r < 65536
      · rw [if_pos h3]; omega
      · rw [if_neg h3]; omega

/-- `goutf8_valid_rune` (`goutf8.x:49`). -/
def goValidRune (r : Nat) : Bool := decide (goRuneWidth r > 0)

theorem goValidRune_true_iff (r : Nat) :
    goValidRune r = true ↔ ValidScalar r := by
  unfold goValidRune
  constructor
  · intro h
    have hpos : goRuneWidth r > 0 := of_decide_eq_true h
    have hle : r ≤ 1114111 := by
      by_cases hgt : r ≤ 1114111
      · exact hgt
      · have hz : goRuneWidth r = 0 := goRuneWidth_eq_zero_gt r (by omega)
        rw [hz] at hpos; omega
    have hns : ¬ (55296 ≤ r ∧ r ≤ 57343) := by
      intro hs
      have hz : goRuneWidth r = 0 := goRuneWidth_eq_zero_surrogate r hs
      rw [hz] at hpos; omega
    exact ⟨hle, hns⟩
  · intro hv
    have hpos : goRuneWidth r > 0 := by
      have := goRuneWidth_of_valid r hv
      omega
    exact decide_eq_true hpos

/-- `goutf8_rune_len` (`goutf8.x:53`): `-1` for invalid runes. -/
def goRuneLen (r : Nat) : Int :=
  if goRuneWidth r = 0 then -1 else (goRuneWidth r : Int)

theorem goRuneLen_valid (r : Nat) (h : goRuneWidth r ≠ 0) :
    goRuneLen r = (goRuneWidth r : Int) := by
  simp [goRuneLen, h]

/-- `goutf8_rune_start` (`goutf8.x:58`). -/
def goRuneStart (b : Nat) : Bool := decide (b &&& 192 ≠ 128)

set_option maxRecDepth 10000 in
/-- For byte inputs, `goutf8_rune_start` is the complement of continuation
    byte classification. -/
theorem goRuneStart_eq_not_cont (b : Nat) (hb : b < 256) :
    goRuneStart b = !(Utf8.isCont b) := by
  have hall : (List.range 256).all
      (fun x => (goRuneStart x == !(Utf8.isCont x))) = true := by decide
  have hmem : b ∈ List.range 256 := List.mem_range.mpr hb
  have hb' := (List.all_eq_true).1 hall b hmem
  simpa using hb'

/-- `goutf8_is_cont_byte` (`goutf8.x:75`). -/
def goIsContByte (b : Nat) : Bool := decide (128 ≤ b ∧ b ≤ 191)

theorem goIsContByte_eq (b : Nat) :
    goIsContByte b = Utf8.isCont b := rfl

/-- `goutf8_decode_at` on a suffix (`offset = 0`), expressed through the
    already-verified strict single-scalar decoder.  For a nonempty input,
    failure yields `(U+FFFD, 1)`; the empty input yields `(U+FFFD, 0)`.
    These are exactly the outcomes of the byte-branching in the source. -/
def goDecodeAtSuffix : List Nat → Nat × Nat
  | [] => (65533, 0)
  | bs@(_ :: _) =>
      match Utf8.decodeOne bs with
      | some (c, rest) => (c, bs.length - rest.length)
      | none => (65533, 1)

theorem goDecodeAtSuffix_of_decodeOne (bs : List Nat) (c : Nat)
    (rest : List Nat) (h : Utf8.decodeOne bs = some (c, rest)) :
    goDecodeAtSuffix bs = (c, bs.length - rest.length) := by
  cases bs with
  | nil => simp [Utf8.decodeOne] at h
  | cons b0 tail =>
    unfold goDecodeAtSuffix
    dsimp only
    rw [h]

theorem goDecodeAtSuffix_encodeScalar (c : Nat) (hc : ValidScalar c)
    (bs : List Nat) :
    goDecodeAtSuffix (Utf8.encodeScalar c ++ bs) =
      (c, Utf8.encodedLength c) := by
  have hlenpos : (Utf8.encodeScalar c).length ≥ 1 := by
    rw [Utf8.encodedLength_encodeScalar]
    exact encodedLength_pos c
  cases hsc : Utf8.encodeScalar c with
  | nil =>
    rw [hsc] at hlenpos; simp at hlenpos
  | cons b0 tail =>
    change goDecodeAtSuffix (b0 :: (tail ++ bs)) = (c, Utf8.encodedLength c)
    have hbs : Utf8.encodeScalar c ++ bs = b0 :: (tail ++ bs) := by
      simp [hsc]
    have hdec : Utf8.decodeOne (b0 :: (tail ++ bs)) = some (c, bs) := by
      rw [← hbs]
      exact Utf8.decodeOne_encodeScalar c hc bs
    unfold goDecodeAtSuffix
    dsimp only
    rw [hdec]
    dsimp only
    have hlen : (b0 :: (tail ++ bs)).length = (Utf8.encodeScalar c).length + bs.length := by
      rw [← hbs, List.length_append]
    rw [hlen, Utf8.encodedLength_encodeScalar]
    have hsub : Utf8.encodedLength c + bs.length - bs.length = Utf8.encodedLength c := by
      omega
    rw [hsub]

/-- `goutf8_decode_at` (`goutf8.x:80`) for nonnegative offsets. -/
def goDecodeAt (p : List Nat) (offset : Nat) : Nat × Nat :=
  if offset ≥ p.length then (65533, 0)
  else goDecodeAtSuffix (p.drop offset)

theorem goDecodeAt_zero (p : List Nat) :
    goDecodeAt p 0 = goDecodeAtSuffix p := by
  cases p with
  | nil => rfl
  | cons b rest =>
    unfold goDecodeAt
    have h : ¬ (0 ≥ (b :: rest).length) := by simp
    rw [if_neg h]
    simp

/-- `goutf8_decode_rune` (`goutf8.x:140`). -/
def goDecodeRune (p : List Nat) : Nat × Nat :=
  if p.length = 0 then (65533, 0) else goDecodeAt p 0

theorem goDecodeRune_eq_suffix (p : List Nat) :
    goDecodeRune p = goDecodeAtSuffix p := by
  cases p with
  | nil => rfl
  | cons b rest =>
    unfold goDecodeRune
    have h : (b :: rest).length ≠ 0 := by simp
    rw [if_neg h, goDecodeAt_zero]

theorem goDecodeRune_encodeScalar (c : Nat) (hc : ValidScalar c) :
    goDecodeRune (Utf8.encodeScalar c) = (c, Utf8.encodedLength c) := by
  rw [goDecodeRune_eq_suffix]
  have := goDecodeAtSuffix_encodeScalar c hc []
  simpa using this

/-- `goutf8_encode_text` (`goutf8.x:62`) returns a scalar string. -/
def goEncodeText (r : Nat) : List Nat :=
  [if goRuneWidth r = 0 then 65533 else r]

theorem goRuneWidth_runeError : goRuneWidth 65533 = 3 := by decide

theorem validScalar_runeError : ValidScalar 65533 := by
  unfold ValidScalar; decide

theorem goEncodeText_valid (r : Nat) (h : ValidScalar r) :
    goEncodeText r = [r] := by
  have hpos : goRuneWidth r ≠ 0 := by
    have := goRuneWidth_of_valid r h
    omega
  simp [goEncodeText, hpos]

theorem goEncodeText_invalid (r : Nat) (h : goRuneWidth r = 0) :
    goEncodeText r = [65533] := by
  simp [goEncodeText, h]

/-- `goutf8_encode_rune` (`goutf8.x:69`): result bytes and returned size. -/
def goEncodeRune (p : List Nat) (r : Nat) : List Nat × Nat :=
  let code := if goRuneWidth r = 0 then 65533 else r
  (p ++ Utf8.encodeScalar code, goRuneWidth code)

theorem goEncodeRune_valid (p : List Nat) (r : Nat) (h : ValidScalar r) :
    goEncodeRune p r = (p ++ Utf8.encodeScalar r, goRuneWidth r) := by
  unfold goEncodeRune
  have hpos : goRuneWidth r ≠ 0 := by
    have := goRuneWidth_of_valid r h
    omega
  simp [hpos]

theorem goEncodeRune_invalid (p : List Nat) (r : Nat)
    (h : goRuneWidth r = 0) :
    goEncodeRune p r = (p ++ Utf8.encodeScalar 65533, 3) := by
  unfold goEncodeRune
  simp [h, goRuneWidth_runeError]

/-- `goutf8_decode_rune_in_string` (`goutf8.x:172`): note the source returns
    `rune_width(code)` as the "size" field. -/
def goDecodeRuneInString (s : List Nat) : Nat × Nat :=
  match s with
  | [] => (65533, 0)
  | c :: _ =>
      if goRuneWidth c = 0 then (65533, 1) else (c, goRuneWidth c)

theorem goDecodeRuneInString_valid (c : Nat) (rest : List Nat)
    (h : ValidScalar c) :
    goDecodeRuneInString (c :: rest) = (c, goRuneWidth c) := by
  unfold goDecodeRuneInString
  have hpos : goRuneWidth c ≠ 0 := by
    have := goRuneWidth_of_valid c h
    omega
  simp [hpos]

theorem goDecodeRuneInString_invalid (c : Nat) (rest : List Nat)
    (h : goRuneWidth c = 0) :
    goDecodeRuneInString (c :: rest) = (65533, 1) := by
  unfold goDecodeRuneInString
  simp [h]

/-- `goutf8_full_rune` (`goutf8.x:196`). -/
def goFullRune (p : List Nat) : Bool :=
  match p with
  | [] => false
  | b0 :: _ =>
      if b0 < 128 then true
      else if 194 ≤ b0 ∧ b0 ≤ 223 then p.length ≥ 2
      else if 224 ≤ b0 ∧ b0 ≤ 239 then p.length ≥ 3
      else if 240 ≤ b0 ∧ b0 ≤ 244 then p.length ≥ 4
      else true

theorem goFullRune_encodeScalar (c : Nat) (hc : ValidScalar c)
    (rest : List Nat) :
    goFullRune (Utf8.encodeScalar c ++ rest) = true := by
  have hmax : c ≤ 1114111 := hc.1
  by_cases h1 : c < 128
  · rw [Utf8.encodeScalar_one c h1]
    simp only [List.singleton_append]
    unfold goFullRune
    dsimp only
    rw [if_pos h1]
  · by_cases h2 : c < 2048
    · rw [Utf8.encodeScalar_two c h1 h2]
      simp only [List.cons_append, List.nil_append]
      unfold goFullRune
      dsimp only
      have hb : 194 ≤ 192 + c / 64 ∧ 192 + c / 64 ≤ 223 := by
        have hq : 2 ≤ c / 64 := by
          have hle := Nat.div_le_div_right (c := 64) (show 128 ≤ c by omega)
          have hc' : 128 / 64 = 2 := by decide
          omega
        have hqle : c / 64 ≤ 2047 / 64 :=
          Nat.div_le_div_right (c := 64) (show c ≤ 2047 by omega)
        have hc' : 2047 / 64 = 31 := by decide
        omega
      have hnot1 : ¬ (192 + c / 64) < 128 := by omega
      rw [if_neg hnot1, if_pos hb]
      simp only [List.length_cons, decide_eq_true_eq]
      omega
    · by_cases h3 : c < 65536
      · rw [Utf8.encodeScalar_three c h1 h2 h3]
        simp only [List.cons_append, List.nil_append]
        unfold goFullRune
        dsimp only
        have hb : 224 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 239 := by
          have hle := Nat.div_le_div_right (c := 4096) (show c ≤ 65535 by omega)
          have hc' : 65535 / 4096 = 15 := by decide
          omega
        have hnot1 : ¬ (224 + c / 4096) < 128 := by omega
        have hnot2 : ¬ (194 ≤ 224 + c / 4096 ∧ 224 + c / 4096 ≤ 223) := by omega
        rw [if_neg hnot1, if_neg hnot2, if_pos hb]
        simp only [List.length_cons, decide_eq_true_eq]
        omega
      · rw [Utf8.encodeScalar_four c h1 h2 h3]
        simp only [List.cons_append, List.nil_append]
        unfold goFullRune
        dsimp only
        have hb : 240 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 244 := by
          have hle := Nat.div_le_div_right (c := 262144) hmax
          have hc' : 1114111 / 262144 = 4 := by decide
          omega
        have hnot1 : ¬ (240 + c / 262144) < 128 := by omega
        have hnot2 : ¬ (194 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 223) := by omega
        have hnot3 : ¬ (224 ≤ 240 + c / 262144 ∧ 240 + c / 262144 ≤ 239) := by omega
        rw [if_neg hnot1, if_neg hnot2, if_neg hnot3, if_pos hb]
        simp only [List.length_cons, decide_eq_true_eq]
        omega

/-- `goutf8_rune_count` (`goutf8.x:216`) with explicit fuel; the fuel is
    always at least the number of remaining scalars. -/
def goRuneCountAux : Nat → List Nat → Nat
  | 0, _ => 0
  | _ + 1, [] => 0
  | fuel + 1, bs =>
      let d := goDecodeAtSuffix bs
      let step := if d.2 = 0 then 1 else d.2
      1 + goRuneCountAux fuel (bs.drop step)

def goRuneCount (p : List Nat) : Nat := goRuneCountAux p.length p

/-- `goutf8_rune_count` on a canonical encoded scalar list. -/
theorem goRuneCount_encodeList (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    goRuneCount (cs.flatMap Utf8.encodeScalar) = cs.length := by
  unfold goRuneCount
  have aux : ∀ (fuel : Nat) (cs : List Nat),
      (∀ c ∈ cs, ValidScalar c) →
      (cs.flatMap Utf8.encodeScalar).length ≤ fuel →
      goRuneCountAux fuel (cs.flatMap Utf8.encodeScalar) = cs.length := by
    intro fuel
    induction fuel with
    | zero =>
      intro cs hc hlen
      cases cs with
      | nil => rfl
      | cons c rest =>
        have hcpos : (Utf8.encodeScalar c).length ≥ 1 := by
          rw [Utf8.encodedLength_encodeScalar]
          exact encodedLength_pos c
        simp only [List.flatMap_cons, List.length_append] at hlen
        omega
    | succ f ihf =>
      intro cs hc hlen
      cases cs with
      | nil => rfl
      | cons c rest =>
        have hc' : ValidScalar c := hc c (by simp)
        have hrest : ∀ x ∈ rest, ValidScalar x := by
          intro x hx; exact hc x (by simp [hx])
        have hgoal : List.flatMap Utf8.encodeScalar (c :: rest) =
            Utf8.encodeScalar c ++ rest.flatMap Utf8.encodeScalar := by
          simp
        have hpos : (Utf8.encodeScalar c).length ≥ 1 := by
          rw [Utf8.encodedLength_encodeScalar]
          exact encodedLength_pos c
        have hrestlen : (rest.flatMap Utf8.encodeScalar).length ≤ f := by
          simp only [List.flatMap_cons, List.length_append] at hlen
          omega
        rw [hgoal]
        -- Expose the first byte of the canonical encoding.
        cases hsc : Utf8.encodeScalar c with
        | nil =>
          rw [hsc] at hpos; simp at hpos
        | cons b0 tail =>
          change goRuneCountAux (f + 1)
            (b0 :: (tail ++ rest.flatMap Utf8.encodeScalar)) = (c :: rest).length
          have hbs : Utf8.encodeScalar c ++ rest.flatMap Utf8.encodeScalar =
              b0 :: (tail ++ rest.flatMap Utf8.encodeScalar) := by
            simp [hsc]
          have hdec : goDecodeAtSuffix
              (b0 :: (tail ++ rest.flatMap Utf8.encodeScalar)) =
              (c, Utf8.encodedLength c) := by
            rw [← hbs]
            exact goDecodeAtSuffix_encodeScalar c hc' _
          rw [show goRuneCountAux (f + 1)
              (b0 :: (tail ++ rest.flatMap Utf8.encodeScalar)) =
              (let d := goDecodeAtSuffix
                  (b0 :: (tail ++ rest.flatMap Utf8.encodeScalar))
               let step := if d.2 = 0 then 1 else d.2
               1 + goRuneCountAux f
                  ((b0 :: (tail ++ rest.flatMap Utf8.encodeScalar)).drop step))
              from rfl]
          rw [hdec]
          have hpos' : (Utf8.encodeScalar c).length = Utf8.encodedLength c :=
            Utf8.encodedLength_encodeScalar c
          have hne : Utf8.encodedLength c ≠ 0 := by omega
          simp only [hne, ↓reduceIte]
          have hdrop : (b0 :: (tail ++ rest.flatMap Utf8.encodeScalar)).drop
              (Utf8.encodedLength c) = rest.flatMap Utf8.encodeScalar := by
            rw [← hbs, ← Utf8.encodedLength_encodeScalar c]
            exact List.drop_left
          rw [hdrop]
          rw [ihf rest hrest hrestlen]
          simp [List.length_cons]
          omega
  exact aux (cs.flatMap Utf8.encodeScalar).length cs h (Nat.le_refl _)

/-- `goutf8_valid` (`goutf8.x:226`) is `utf8.is_valid`. -/
def goValid (p : List Nat) : Bool := Utf8.validUTF8 p

/-- `goutf8_valid_string` (`goutf8.x:230`). -/
def goValidString (s : List Nat) : Bool :=
  s.all (fun c => goValidRune c)

theorem goValidString_true_iff (s : List Nat) :
    goValidString s = true ↔ ∀ c ∈ s, ValidScalar c := by
  unfold goValidString
  rw [List.all_eq_true]
  constructor
  · intro h c hc
    exact (goValidRune_true_iff c).1 (h c hc)
  · intro h c hc
    exact (goValidRune_true_iff c).2 (h c hc)

theorem goRuneCount_encodeList' (cs : List Nat)
    (h : ∀ c ∈ cs, ValidScalar c) :
    goRuneCount (cs.flatMap Utf8.encodeScalar) = cs.length :=
  goRuneCount_encodeList cs h


/-! ## HTML escaping and unescaping (`htmlescape.x`) -/

/-- `htmlescape_escape_string` (`htmlescape.x:11`) per scalar. -/
def htmlEscapeScalar (c : Nat) : List Nat :=
  if c = 38 then [38, 97, 109, 112, 59]      -- &amp;
  else if c = 39 then [38, 35, 51, 57, 59]   -- &#39;
  else if c = 60 then [38, 108, 116, 59]     -- &lt;
  else if c = 62 then [38, 103, 116, 59]     -- &gt;
  else if c = 34 then [38, 35, 51, 52, 59]   -- &#34;
  else [c]

/-- `htmlescape_escape_string` (`htmlescape.x:11`). -/
def htmlEscape (text : List Nat) : List Nat :=
  text.flatMap htmlEscapeScalar

/-- `htmlescape_should_escape` (`htmlescape.x:288`). -/
def htmlShouldEscape (c : Nat) : Bool :=
  decide (c = 38 ∨ c = 39 ∨ c = 60 ∨ c = 62 ∨ c = 34)

theorem htmlShouldEscape_true_iff (c : Nat) :
    htmlShouldEscape c = true ↔
      c = 38 ∨ c = 39 ∨ c = 60 ∨ c = 62 ∨ c = 34 := by
  simp [htmlShouldEscape]

/-- `htmlescape_is_ascii_alnum` (`htmlescape.x:104`). -/
def htmlIsAsciiAlnum (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57) || decide (65 ≤ c ∧ c ≤ 90) ||
    decide (97 ≤ c ∧ c ≤ 122)

/-- The full named entity table from `htmlescape_named_entity`. -/
def htmlNamedEntities : List (List Nat × Nat) := [
  ([97, 109, 112], 38),
  ([65, 77, 80], 38),
  ([108, 116], 60),
  ([76, 84], 60),
  ([103, 116], 62),
  ([71, 84], 62),
  ([113, 117, 111, 116], 34),
  ([81, 85, 79, 84], 34),
  ([97, 112, 111, 115], 39),
  ([110, 98, 115, 112], 160),
  ([99, 111, 112, 121], 169),
  ([67, 79, 80, 89], 169),
  ([114, 101, 103], 174),
  ([82, 69, 71], 174),
  ([116, 114, 97, 100, 101], 8482),
  ([109, 100, 97, 115, 104], 8212),
  ([110, 100, 97, 115, 104], 8211),
  ([104, 101, 108, 108, 105, 112], 8230),
  ([108, 97, 113, 117, 111], 171),
  ([114, 97, 113, 117, 111], 187),
  ([108, 115, 113, 117, 111], 8216),
  ([114, 115, 113, 117, 111], 8217),
  ([108, 100, 113, 117, 111], 8220),
  ([114, 100, 113, 117, 111], 8221),
  ([101, 117, 114, 111], 8364),
  ([112, 111, 117, 110, 100], 163),
  ([121, 101, 110], 165),
  ([99, 101, 110, 116], 162),
  ([115, 101, 99, 116], 167),
  ([112, 97, 114, 97], 182),
  ([109, 105, 100, 100, 111, 116], 183),
  ([98, 117, 108, 108], 8226),
  ([116, 105, 109, 101, 115], 215),
  ([100, 105, 118, 105, 100, 101], 247),
  ([112, 108, 117, 115, 109, 110], 177),
  ([100, 101, 103], 176),
  ([102, 114, 97, 99, 49, 50], 189),
  ([102, 114, 97, 99, 49, 52], 188),
  ([102, 114, 97, 99, 51, 52], 190),
  ([115, 117, 112, 50], 178),
  ([115, 117, 112, 51], 179),
  ([109, 105, 99, 114, 111], 181),
  ([97, 108, 112, 104, 97], 945),
  ([98, 101, 116, 97], 946),
  ([103, 97, 109, 109, 97], 947),
  ([100, 101, 108, 116, 97], 948),
  ([112, 105], 960),
  ([115, 105, 103, 109, 97], 963),
  ([111, 109, 101, 103, 97], 969),
  ([108, 97, 114, 114], 8592),
  ([114, 97, 114, 114], 8594),
  ([117, 97, 114, 114], 8593),
  ([100, 97, 114, 114], 8595),
  ([104, 97, 114, 114], 8596),
  ([108, 101], 8804),
  ([103, 101], 8805),
  ([110, 101], 8800),
  ([105, 110, 102, 105, 110], 8734),
  ([114, 97, 100, 105, 99], 8730),
  ([115, 117, 109], 8721),
  ([112, 114, 111, 100], 8719),
  ([105, 110, 116], 8747),
  ([97, 115, 121, 109, 112], 8776),
  ([101, 113, 117, 105, 118], 8801),
  ([115, 117, 98], 8834),
  ([115, 117, 112], 8835),
  ([115, 117, 98, 101], 8838),
  ([115, 117, 112, 101], 8839),
  ([101, 109, 112, 116, 121], 8709),
  ([105, 115, 105, 110], 8712),
  ([110, 111, 116, 105, 110], 8713),
  ([97, 110, 100], 8743),
  ([111, 114], 8744),
  ([101, 120, 105, 115, 116], 8707),
  ([102, 111, 114, 97, 108, 108], 8704),
  ([101, 109, 112, 116, 121], 8709),
  ([108, 99, 101, 105, 108], 8968),
  ([114, 99, 101, 105, 108], 8969),
  ([108, 102, 108, 111, 111, 114], 8970),
  ([114, 102, 108, 111, 111, 114], 8971),
  ([108, 111, 122], 9674),
  ([115, 112, 97, 100, 101, 115], 9824),
  ([99, 108, 117, 98, 115], 9827),
  ([104, 101, 97, 114, 116, 115], 9829),
  ([100, 105, 97, 109, 115], 9830)
]

/-- `htmlescape_replacement_code` (`htmlescape.x:112`), including the
    Windows-1252 `0x80..0x9F` table. -/
def htmlReplacementCode (code : Nat) : Nat :=
  if code = 128 then 8364
  else if code = 130 then 8218
  else if code = 131 then 402
  else if code = 132 then 8222
  else if code = 133 then 8230
  else if code = 134 then 8224
  else if code = 135 then 8225
  else if code = 136 then 710
  else if code = 137 then 8240
  else if code = 138 then 352
  else if code = 139 then 8249
  else if code = 140 then 338
  else if code = 142 then 381
  else if code = 145 then 8216
  else if code = 146 then 8217
  else if code = 147 then 8220
  else if code = 148 then 8221
  else if code = 149 then 8226
  else if code = 150 then 8211
  else if code = 151 then 8212
  else if code = 152 then 732
  else if code = 153 then 8482
  else if code = 154 then 353
  else if code = 155 then 8250
  else if code = 156 then 339
  else if code = 158 then 382
  else if code = 159 then 376
  else code

def htmlLookupNamed : List (List Nat × Nat) → List Nat → Option Nat
  | [], _ => none
  | (n, v) :: rest, name =>
      if name = n then some v else htmlLookupNamed rest name

/-- `htmlescape_named_entity` (`htmlescape.x:35`). -/
def htmlNamedEntity (name : List Nat) : Option Nat :=
  htmlLookupNamed htmlNamedEntities name

/-- `htmlescape_parse_number` (`htmlescape.x:154`) returning the remaining
    suffix after the consumed digits (source returns the end position). -/
def htmlDigitVal (hex : Bool) (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if hex ∧ 97 ≤ c ∧ c ≤ 102 then some (c - 97 + 10)
  else if hex ∧ 65 ≤ c ∧ c ≤ 70 then some (c - 65 + 10)
  else none

def htmlParseNumber (hex : Bool) : List Nat → Nat → Nat → Nat × Nat × List Nat
  | [], value, digits => (value, digits, [])
  | c :: rest, value, digits =>
      match htmlDigitVal hex c with
      | none => (value, digits, c :: rest)
      | some d =>
          let raw := value * (if hex then 16 else 10) + d
          let value' := if raw > 1114111 then 1114111 else raw
          htmlParseNumber hex rest value' (digits + 1)

/-- Scan at most 33 ASCII-alphanumeric characters (matching the source's
    `semi - i <= 33` bound). -/
def htmlTakeAlnum : Nat → List Nat → List Nat × List Nat
  | 0, rest => ([], rest)
  | _ + 1, [] => ([], [])
  | n + 1, c :: rest =>
      if htmlIsAsciiAlnum c then
        let r := htmlTakeAlnum n rest
        (c :: r.1, r.2)
      else ([], c :: rest)

/-- Legacy-entity length selection (`htmlescape.x:260`–`275`).  The `gt`
    branch reproduces the source's three-character slice compared with the
    two-character string `"gt"`, which can never match. -/
def htmlLegacyLen (rest : List Nat) : Nat :=
  if rest.length ≥ 3 ∧ rest.take 2 = [108, 116] then 2
  else if rest.length ≥ 4 ∧ rest.take 3 = [97, 109, 112] then 3
  else if rest.length ≥ 4 ∧ rest.take 3 = [103, 116] then 2
  else if rest.length ≥ 5 ∧ rest.take 4 = [113, 117, 111, 116] then 4
  else if rest.length ≥ 5 ∧ rest.take 4 = [110, 98, 115, 112] then 4
  else 0

def htmlAmpLegacy (rest : List Nat) : List Nat × Nat :=
  let len := htmlLegacyLen rest
  if len > 0 then
    let name := rest.take len
    match rest[len]? with
    | some next =>
        if (!htmlIsAsciiAlnum next) && decide (next ≠ 61) then
          match htmlNamedEntity name with
          | some v => ([v], len)
          | none => ([38], 0)
        else ([38], 0)
    | none => ([38], 0)
  else ([38], 0)

def htmlAmpFallback (rest : List Nat) : List Nat × Nat :=
  let scan := htmlTakeAlnum 33 rest
  let name := scan.1
  let after := scan.2
  match after with
  | 59 :: afterSemi =>
      if name ≠ [] then
        match htmlNamedEntity name with
        | some v => ([v], rest.length - afterSemi.length)
        | none => htmlAmpLegacy rest
      else htmlAmpLegacy rest
  | _ => htmlAmpLegacy rest

/-- Raw action after reading `&`: emitted scalars and how many scalars of
    `rest` are consumed by the source algorithm. -/
def htmlAmpActionRaw (rest : List Nat) : List Nat × Nat :=
  match rest with
  | [] => ([38], 0)
  | c :: rest' =>
      if c = 35 then
        let hex : Bool :=
          match rest' with
          | x :: _ => decide (x = 120 ∨ x = 88)
          | [] => false
        let p : List Nat :=
          if hex then
            match rest' with
            | _ :: r => r
            | [] => []
          else rest'
        let parsed := htmlParseNumber hex p 0 0
        let value := parsed.1
        let digits := parsed.2.1
        let afterDigits := parsed.2.2
        if digits > 0 then
          let code := htmlReplacementCode value
          let after :=
            match afterDigits with
            | 59 :: r => r
            | _ => afterDigits
          let k := rest.length - after.length
          let emitted : List Nat :=
            if code = 0 then [65533]
            else if 128 ≤ code ∧ code ≤ 159 ∧ htmlReplacementCode code ≠ code then
              [htmlReplacementCode code]
            else if code ≤ 1114111 ∧ ¬ (55296 ≤ code ∧ code ≤ 57343) then
              [code]
            else []
          (emitted, k)
        else htmlAmpFallback rest
      else htmlAmpFallback rest



theorem htmlLegacyLen_le (rest : List Nat) : htmlLegacyLen rest ≤ rest.length := by
  unfold htmlLegacyLen
  split
  · rename_i h; have h1 := h.1; omega
  · split
    · rename_i h; have h1 := h.1; omega
    · split
      · rename_i h; have h1 := h.1; omega
      · split
        · rename_i h; have h1 := h.1; omega
        · split
          · rename_i h; have h1 := h.1; omega
          · simp

theorem htmlAmpLegacy_snd_le (rest : List Nat) :
    (htmlAmpLegacy rest).2 ≤ rest.length := by
  unfold htmlAmpLegacy
  dsimp only
  split
  · split
    · split
      · split
        · dsimp only
          exact htmlLegacyLen_le rest
        · dsimp only
          omega
      · dsimp only
        omega
    · dsimp only
      omega
  · dsimp only
    omega

theorem htmlAmpFallback_snd_le (rest : List Nat) :
    (htmlAmpFallback rest).2 ≤ rest.length := by
  unfold htmlAmpFallback
  dsimp only
  split
  · split
    · split
      · exact Nat.sub_le _ _
      · exact htmlAmpLegacy_snd_le rest
    · exact htmlAmpLegacy_snd_le rest
  · exact htmlAmpLegacy_snd_le rest

/-- The action after reading `&`.  Consumption is capped at the suffix length;
    every source branch already consumes at most `rest.length`, so this is
    the same function, and the cap makes the well-founded decrease immediate. -/
def htmlAmpAction (rest : List Nat) : List Nat × Nat :=
  let r := htmlAmpActionRaw rest
  (r.1, min r.2 rest.length)

theorem htmlAmpAction_snd_le (rest : List Nat) :
    (htmlAmpAction rest).2 ≤ rest.length := by
  unfold htmlAmpAction
  change min (htmlAmpActionRaw rest).2 rest.length ≤ rest.length
  exact Nat.min_le_right _ _

/-- `htmlescape_unescape_string` (`htmlescape.x:190`). -/
def htmlUnescape (text : List Nat) : List Nat :=
  match text with
  | [] => []
  | c :: rest =>
      if c = 38 then
        let act := htmlAmpAction rest
        act.1 ++ htmlUnescape (rest.drop act.2)
      else c :: htmlUnescape rest
termination_by text.length
decreasing_by
  · simp_wf
    have hle : (htmlAmpAction rest).2 ≤ rest.length := htmlAmpAction_snd_le rest
    omega
  · simp_wf


theorem htmlAmpActionRaw_amp (rest : List Nat) :
    htmlAmpActionRaw (97 :: 109 :: 112 :: 59 :: rest) = ([38], 4) := by
  unfold htmlAmpActionRaw
  dsimp only
  rw [if_neg (by decide : ¬ (97 : Nat) = 35)]
  unfold htmlAmpFallback
  dsimp only
  simp [htmlTakeAlnum, htmlIsAsciiAlnum, htmlNamedEntity, htmlLookupNamed,
    htmlNamedEntities]
  omega


theorem htmlAmpActionRaw_lt (rest : List Nat) :
    htmlAmpActionRaw (108 :: 116 :: 59 :: rest) = ([60], 3) := by
  unfold htmlAmpActionRaw
  dsimp only
  rw [if_neg (by decide : ¬ (108 : Nat) = 35)]
  unfold htmlAmpFallback
  dsimp only
  simp [htmlTakeAlnum, htmlIsAsciiAlnum, htmlNamedEntity, htmlLookupNamed,
    htmlNamedEntities]
  omega

theorem htmlAmpActionRaw_gt (rest : List Nat) :
    htmlAmpActionRaw (103 :: 116 :: 59 :: rest) = ([62], 3) := by
  unfold htmlAmpActionRaw
  dsimp only
  rw [if_neg (by decide : ¬ (103 : Nat) = 35)]
  unfold htmlAmpFallback
  dsimp only
  simp [htmlTakeAlnum, htmlIsAsciiAlnum, htmlNamedEntity, htmlLookupNamed,
    htmlNamedEntities]
  omega

theorem htmlAmpActionRaw_num34 (rest : List Nat) :
    htmlAmpActionRaw (35 :: 51 :: 52 :: 59 :: rest) = ([34], 4) := by
  unfold htmlAmpActionRaw
  dsimp only
  rw [if_pos (by decide : (35 : Nat) = 35)]
  simp [htmlDigitVal, htmlParseNumber, htmlReplacementCode]
  omega

theorem htmlAmpActionRaw_num39 (rest : List Nat) :
    htmlAmpActionRaw (35 :: 51 :: 57 :: 59 :: rest) = ([39], 4) := by
  unfold htmlAmpActionRaw
  dsimp only
  rw [if_pos (by decide : (35 : Nat) = 35)]
  simp [htmlDigitVal, htmlParseNumber, htmlReplacementCode]
  omega

theorem htmlAmpAction_of_raw (rest : List Nat) (emitted : List Nat)
    (k : Nat) (hraw : htmlAmpActionRaw rest = (emitted, k))
    (hk : k ≤ rest.length) :
    htmlAmpAction rest = (emitted, k) := by
  unfold htmlAmpAction
  rw [hraw]
  simp [Nat.min_eq_left hk]

theorem htmlAmpAction_amp (rest : List Nat) :
    htmlAmpAction (97 :: 109 :: 112 :: 59 :: rest) = ([38], 4) := by
  apply htmlAmpAction_of_raw
  · exact htmlAmpActionRaw_amp rest
  · simp only [List.length_cons]; omega

theorem htmlAmpAction_lt (rest : List Nat) :
    htmlAmpAction (108 :: 116 :: 59 :: rest) = ([60], 3) := by
  apply htmlAmpAction_of_raw
  · exact htmlAmpActionRaw_lt rest
  · simp only [List.length_cons]; omega

theorem htmlAmpAction_gt (rest : List Nat) :
    htmlAmpAction (103 :: 116 :: 59 :: rest) = ([62], 3) := by
  apply htmlAmpAction_of_raw
  · exact htmlAmpActionRaw_gt rest
  · simp only [List.length_cons]; omega

theorem htmlAmpAction_num34 (rest : List Nat) :
    htmlAmpAction (35 :: 51 :: 52 :: 59 :: rest) = ([34], 4) := by
  apply htmlAmpAction_of_raw
  · exact htmlAmpActionRaw_num34 rest
  · simp only [List.length_cons]; omega

theorem htmlAmpAction_num39 (rest : List Nat) :
    htmlAmpAction (35 :: 51 :: 57 :: 59 :: rest) = ([39], 4) := by
  apply htmlAmpAction_of_raw
  · exact htmlAmpActionRaw_num39 rest
  · simp only [List.length_cons]; omega


theorem htmlUnescape_non_amp (c : Nat) (rest : List Nat) (h : c ≠ 38) :
    htmlUnescape (c :: rest) = c :: htmlUnescape rest := by
  rw [htmlUnescape.eq_def]
  simp [h]

theorem htmlUnescape_amp (rest : List Nat) :
    htmlUnescape (38 :: 97 :: 109 :: 112 :: 59 :: rest) =
      38 :: htmlUnescape rest := by
  rw [htmlUnescape.eq_def]
  dsimp only
  rw [htmlAmpAction_amp rest]
  simp

theorem htmlUnescape_lt (rest : List Nat) :
    htmlUnescape (38 :: 108 :: 116 :: 59 :: rest) =
      60 :: htmlUnescape rest := by
  rw [htmlUnescape.eq_def]
  dsimp only
  rw [htmlAmpAction_lt rest]
  simp

theorem htmlUnescape_gt (rest : List Nat) :
    htmlUnescape (38 :: 103 :: 116 :: 59 :: rest) =
      62 :: htmlUnescape rest := by
  rw [htmlUnescape.eq_def]
  dsimp only
  rw [htmlAmpAction_gt rest]
  simp

theorem htmlUnescape_num34 (rest : List Nat) :
    htmlUnescape (38 :: 35 :: 51 :: 52 :: 59 :: rest) =
      34 :: htmlUnescape rest := by
  rw [htmlUnescape.eq_def]
  dsimp only
  rw [htmlAmpAction_num34 rest]
  simp

theorem htmlUnescape_num39 (rest : List Nat) :
    htmlUnescape (38 :: 35 :: 51 :: 57 :: 59 :: rest) =
      39 :: htmlUnescape rest := by
  rw [htmlUnescape.eq_def]
  dsimp only
  rw [htmlAmpAction_num39 rest]
  simp

/-- Escaping and unescaping are mutual inverses on all scalar lists. -/
theorem htmlUnescape_escape (xs : List Nat) :
    htmlUnescape (htmlEscape xs) = xs := by
  induction xs with
  | nil =>
    rw [htmlUnescape.eq_def]
    rfl
  | cons c cs ih =>
    have hflat : htmlEscape (c :: cs) =
        htmlEscapeScalar c ++ htmlEscape cs := by
      simp [htmlEscape]
    rw [hflat]
    by_cases h38 : c = 38
    · subst h38
      have hs : htmlEscapeScalar 38 ++ htmlEscape cs =
          38 :: 97 :: 109 :: 112 :: 59 :: htmlEscape cs := by
        simp [htmlEscapeScalar]
      rw [hs, htmlUnescape_amp, ih]
    · by_cases h39 : c = 39
      · subst h39
        have hs : htmlEscapeScalar 39 ++ htmlEscape cs =
            38 :: 35 :: 51 :: 57 :: 59 :: htmlEscape cs := by
          simp [htmlEscapeScalar]
        rw [hs, htmlUnescape_num39, ih]
      · by_cases h60 : c = 60
        · subst h60
          have hs : htmlEscapeScalar 60 ++ htmlEscape cs =
              38 :: 108 :: 116 :: 59 :: htmlEscape cs := by
            simp [htmlEscapeScalar]
          rw [hs, htmlUnescape_lt, ih]
        · by_cases h62 : c = 62
          · subst h62
            have hs : htmlEscapeScalar 62 ++ htmlEscape cs =
                38 :: 103 :: 116 :: 59 :: htmlEscape cs := by
              simp [htmlEscapeScalar]
            rw [hs, htmlUnescape_gt, ih]
          · by_cases h34 : c = 34
            · subst h34
              have hs : htmlEscapeScalar 34 ++ htmlEscape cs =
                  38 :: 35 :: 51 :: 52 :: 59 :: htmlEscape cs := by
                simp [htmlEscapeScalar]
              rw [hs, htmlUnescape_num34, ih]
            · have hsc : htmlEscapeScalar c = [c] := by
                simp [htmlEscapeScalar, h38, h39, h60, h62, h34]
              rw [hsc]
              simp only [List.singleton_append]
              rw [htmlUnescape_non_amp c (htmlEscape cs) h38, ih]

theorem htmlEscape_injective {a b : List Nat}
    (h : htmlEscape a = htmlEscape b) : a = b := by
  rw [← htmlUnescape_escape a, ← htmlUnescape_escape b, h]


/-! ## ASCII character helpers (`ascii_char.x`) -/

/-- `ascii_char_from_u8` (`ascii_char.x:206`) for nonnegative inputs. -/
def asciiFromU8 (value : Nat) : Option Nat :=
  if value ≤ 127 then some value else none

theorem asciiFromU8_some_iff (value result : Nat) :
    asciiFromU8 value = some result ↔ result = value ∧ value ≤ 127 := by
  unfold asciiFromU8
  by_cases h : value ≤ 127
  · simp only [h, ↓reduceIte, Option.some.injEq]
    constructor
    · intro heq; exact ⟨heq.symm, trivial⟩
    · intro heq; exact heq.1.symm
  · simp [h]

theorem asciiFromU8_none_iff (value : Nat) :
    asciiFromU8 value = none ↔ value > 127 := by
  unfold asciiFromU8
  by_cases h : value ≤ 127
  · have hnot : ¬ value > 127 := by omega
    simp [h, hnot]
  · have hgt : value > 127 := by omega
    simp [h, hgt]

/-- `ascii_char_from_u8_unchecked` (`ascii_char.x:214`). -/
def asciiFromU8Unchecked (value : Nat) : Nat := value

/-- `ascii_char_to_u8` (`ascii_char.x:218`). -/
def asciiToU8 (value : Nat) : Nat := value

theorem asciiFromU8_toU8 (value : Nat) (h : value ≤ 127) :
    asciiFromU8 (asciiToU8 value) = some value := by
  simp [asciiFromU8, asciiToU8, h]

/-- `ascii_char_to_lower` (`ascii_char.x:229`) matches `asciiLowerCode`. -/
def asciiToLower (value : Nat) : Nat := asciiLowerCode value

/-- `ascii_char_to_upper` (`ascii_char.x:237`) matches `asciiUpperCode`. -/
def asciiToUpper (value : Nat) : Nat := asciiUpperCode value

theorem asciiToLower_idem (v : Nat) :
    asciiToLower (asciiToLower v) = asciiToLower v :=
  asciiLowerCode_idem v

theorem asciiToUpper_idem (v : Nat) :
    asciiToUpper (asciiToUpper v) = asciiToUpper v :=
  asciiUpperCode_idem v

theorem asciiToUpper_toLower (v : Nat) :
    asciiToUpper (asciiToLower v) = asciiToUpper v :=
  asciiUpperCode_asciiLowerCode v

theorem asciiToLower_toUpper (v : Nat) :
    asciiToLower (asciiToUpper v) = asciiToLower v :=
  asciiLowerCode_asciiUpperCode v

/-- `ascii_char_eq_ignore_case` (`ascii_char.x:245`). -/
def asciiEqIgnoreCase (left right : Nat) : Bool :=
  decide (asciiToLower left = asciiToLower right)

theorem asciiEqIgnoreCase_iff (left right : Nat) :
    asciiEqIgnoreCase left right = true ↔
      asciiToLower left = asciiToLower right := by
  simp [asciiEqIgnoreCase]

theorem asciiEqIgnoreCase_refl (v : Nat) :
    asciiEqIgnoreCase v v = true := by
  simp [asciiEqIgnoreCase]

theorem asciiEqIgnoreCase_comm (a b : Nat) :
    asciiEqIgnoreCase a b = asciiEqIgnoreCase b a := by
  apply bool_eq_of_iff
  rw [asciiEqIgnoreCase_iff, asciiEqIgnoreCase_iff]
  constructor <;> intro h <;> exact h.symm

theorem asciiEqIgnoreCase_trans {a b c : Nat}
    (hab : asciiEqIgnoreCase a b = true)
    (hbc : asciiEqIgnoreCase b c = true) :
    asciiEqIgnoreCase a c = true := by
  rw [asciiEqIgnoreCase_iff] at hab hbc ⊢
  exact hab.trans hbc

/-- `ascii_char_is_digit` (`ascii_char.x:249`). -/
def asciiIsDigit (value : Nat) : Bool := decide (48 ≤ value ∧ value ≤ 57)

/-- `ascii_char_is_ascii` (`ascii_char.x:253`). -/
def asciiIsAscii (value : Nat) : Bool := decide (value ≤ 127)

/-- `ascii_char_is_control` (`ascii_char.x:257`). -/
def asciiIsControl (value : Nat) : Bool :=
  decide (value < 32 ∨ value = 127)

/-- `ascii_char_is_whitespace` (`ascii_char.x:261`); note that, as in the
    source, U+000B is not included. -/
def asciiIsWhitespace (value : Nat) : Bool :=
  decide (value = 32 ∨ value = 9 ∨ value = 10 ∨ value = 12 ∨ value = 13)

theorem asciiIsDigit_true_iff (v : Nat) :
    asciiIsDigit v = true ↔ 48 ≤ v ∧ v ≤ 57 := by
  simp [asciiIsDigit]

theorem asciiIsAscii_true_iff (v : Nat) :
    asciiIsAscii v = true ↔ v ≤ 127 := by
  simp [asciiIsAscii]

theorem asciiIsControl_true_iff (v : Nat) :
    asciiIsControl v = true ↔ v < 32 ∨ v = 127 := by
  simp [asciiIsControl]

theorem asciiIsWhitespace_true_iff (v : Nat) :
    asciiIsWhitespace v = true ↔
      v = 32 ∨ v = 9 ∨ v = 10 ∨ v = 12 ∨ v = 13 := by
  simp [asciiIsWhitespace]

/-- `ascii_char_digit_value` (`ascii_char.x:266`), returning `-1` for
    non-digits. -/
def asciiDigitValue (value : Nat) : Int :=
  if 48 ≤ value ∧ value ≤ 57 then (value - 48 : Int) + 0
  else if 97 ≤ value ∧ value ≤ 102 then (value - 97 : Int) + 10
  else if 65 ≤ value ∧ value ≤ 70 then (value - 65 : Int) + 10
  else -1

theorem asciiDigitValue_digit (v : Nat) (h1 : 48 ≤ v) (h2 : v ≤ 57) :
    asciiDigitValue v = (v - 48 : Int) := by
  unfold asciiDigitValue
  rw [if_pos ⟨h1, h2⟩]
  simp

theorem asciiDigitValue_lower_hex (v : Nat) (h1 : 97 ≤ v) (h2 : v ≤ 102) :
    asciiDigitValue v = (v - 97 : Int) + 10 := by
  unfold asciiDigitValue
  have hnd : ¬ (48 ≤ v ∧ v ≤ 57) := by omega
  rw [if_neg hnd, if_pos ⟨h1, h2⟩]

theorem asciiDigitValue_upper_hex (v : Nat) (h1 : 65 ≤ v) (h2 : v ≤ 70) :
    asciiDigitValue v = (v - 65 : Int) + 10 := by
  unfold asciiDigitValue
  have hnd : ¬ (48 ≤ v ∧ v ≤ 57) := by omega
  have hnl : ¬ (97 ≤ v ∧ v ≤ 102) := by omega
  rw [if_neg hnd, if_neg hnl, if_pos ⟨h1, h2⟩]

theorem asciiDigitValue_other (v : Nat)
    (hd : ¬ (48 ≤ v ∧ v ≤ 57)) (hl : ¬ (97 ≤ v ∧ v ≤ 102))
    (hu : ¬ (65 ≤ v ∧ v ≤ 70)) :
    asciiDigitValue v = -1 := by
  unfold asciiDigitValue
  rw [if_neg hd, if_neg hl, if_neg hu]

/-- `ascii_char_digit` (`ascii_char.x:285`). -/
def asciiDigit (value : Nat) : Option Nat :=
  if 48 ≤ value ∧ value ≤ 57 then some (value - 48)
  else if 97 ≤ value ∧ value ≤ 102 then some (value - 97 + 10)
  else if 65 ≤ value ∧ value ≤ 70 then some (value - 65 + 10)
  else none

theorem asciiDigit_digit (v : Nat) (h1 : 48 ≤ v) (h2 : v ≤ 57) :
    asciiDigit v = some (v - 48) := by
  simp [asciiDigit, h1, h2]

theorem asciiDigit_lower_hex (v : Nat) (h1 : 97 ≤ v) (h2 : v ≤ 102) :
    asciiDigit v = some (v - 97 + 10) := by
  have hd : ¬ (48 ≤ v ∧ v ≤ 57) := by omega
  simp [asciiDigit, hd, h1, h2]

theorem asciiDigit_upper_hex (v : Nat) (h1 : 65 ≤ v) (h2 : v ≤ 70) :
    asciiDigit v = some (v - 65 + 10) := by
  have hd : ¬ (48 ≤ v ∧ v ≤ 57) := by omega
  have hl : ¬ (97 ≤ v ∧ v ≤ 102) := by omega
  simp [asciiDigit, hd, hl, h1, h2]

theorem asciiDigit_none (v : Nat)
    (hd : ¬ (48 ≤ v ∧ v ≤ 57)) (hl : ¬ (97 ≤ v ∧ v ≤ 102))
    (hu : ¬ (65 ≤ v ∧ v ≤ 70)) :
    asciiDigit v = none := by
  simp [asciiDigit, hd, hl, hu]

theorem asciiDigit_sound {v d : Nat} (h : asciiDigit v = some d) :
    d < 16 := by
  unfold asciiDigit at h
  split at h
  · simp at h; subst h; omega
  · split at h
    · simp at h; subst h; omega
    · split at h
      · simp at h; subst h; omega
      · nomatch h

/-- `ascii_char_hex_digit` (`ascii_char.x:297`) for valid nibbles. -/
def asciiHexDigit (v : Nat) : Nat :=
  if v < 10 then 48 + v else 87 + v

theorem asciiHexDigit_lower (v : Nat) (h : v < 10) :
    asciiHexDigit v = 48 + v := by
  simp [asciiHexDigit, h]

theorem asciiHexDigit_alpha (v : Nat) (h1 : 10 ≤ v) (h2 : v < 16) :
    asciiHexDigit v = 87 + v := by
  have hn : ¬ v < 10 := by omega
  simp [asciiHexDigit, hn]

/-- `ascii_char_escape_ascii` (`ascii_char.x:302`).  The source's
    out-of-range runtime failure for values outside `0..127` is not
    modeled; the function below is total. -/
def asciiEscapeAscii (value : Nat) : List Nat :=
  if value = 9 then [92, 116]
  else if value = 13 then [92, 114]
  else if value = 10 then [92, 110]
  else if value = 92 then [92, 92]
  else if value = 39 then [92, 39]
  else if value = 34 then [92, 34]
  else if 32 ≤ value ∧ value ≤ 126 then [value]
  else [92, 120, asciiHexDigit (value / 16), asciiHexDigit (value % 16)]

/-- `ascii_char_escape_default` (`ascii_char.x:325`). -/
def asciiEscapeDefault (value : Nat) : List Nat := asciiEscapeAscii value

theorem asciiEscapeAscii_tab : asciiEscapeAscii 9 = [92, 116] := by decide
theorem asciiEscapeAscii_cr : asciiEscapeAscii 13 = [92, 114] := by decide
theorem asciiEscapeAscii_lf : asciiEscapeAscii 10 = [92, 110] := by decide
theorem asciiEscapeAscii_backslash : asciiEscapeAscii 92 = [92, 92] := by decide
theorem asciiEscapeAscii_apostrophe : asciiEscapeAscii 39 = [92, 39] := by decide
theorem asciiEscapeAscii_quote : asciiEscapeAscii 34 = [92, 34] := by decide

theorem asciiEscapeAscii_printable (v : Nat) (h1 : 32 ≤ v) (h2 : v ≤ 126)
    (h92 : v ≠ 92) (h39 : v ≠ 39) (h34 : v ≠ 34) :
    asciiEscapeAscii v = [v] := by
  unfold asciiEscapeAscii
  have h9 : v ≠ 9 := by omega
  have h13 : v ≠ 13 := by omega
  have h10 : v ≠ 10 := by omega
  rw [if_neg h9, if_neg h13, if_neg h10, if_neg h92, if_neg h39, if_neg h34,
    if_pos ⟨h1, h2⟩]

theorem asciiEscapeAscii_control (v : Nat) (h : v < 32)
    (h9 : v ≠ 9) (h10 : v ≠ 10) (h13 : v ≠ 13) :
    asciiEscapeAscii v = [92, 120, asciiHexDigit (v / 16), asciiHexDigit (v % 16)] := by
  unfold asciiEscapeAscii
  have h32 : ¬ (32 ≤ v ∧ v ≤ 126) := by omega
  have h92 : v ≠ 92 := by omega
  have h39 : v ≠ 39 := by omega
  have h34 : v ≠ 34 := by omega
  rw [if_neg h9, if_neg h13, if_neg h10, if_neg h92, if_neg h39, if_neg h34,
    if_neg h32]

theorem asciiEscapeAscii_length_le (v : Nat) (h : v ≤ 127) :
    (asciiEscapeAscii v).length ≤ 4 := by
  unfold asciiEscapeAscii
  by_cases h9 : v = 9
  · simp [h9]
  · rw [if_neg h9]
    by_cases h13 : v = 13
    · simp [h13]
    · rw [if_neg h13]
      by_cases h10 : v = 10
      · simp [h10]
      · rw [if_neg h10]
        by_cases h92 : v = 92
        · simp [h92]
        · rw [if_neg h92]
          by_cases h39 : v = 39
          · simp [h39]
          · rw [if_neg h39]
            by_cases h34 : v = 34
            · simp [h34]
            · rw [if_neg h34]
              by_cases hp : 32 ≤ v ∧ v ≤ 126
              · simp [hp]
              · simp only [if_neg hp, List.length_cons, List.length_nil]
                omega

theorem asciiEscapeDefault_eq (v : Nat) :
    asciiEscapeDefault v = asciiEscapeAscii v := rfl

/-! ## ASCII tables and hex escaping (`asctab.x`) -/

def asctabLetters : List Nat := [97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90]

def asctabLowercase : List Nat := [97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122]

def asctabUppercase : List Nat := [65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90]

def asctabWhitespace : List Nat := [32, 9, 10, 13, 11, 12]

/-- Uppercase hex digit mapping for `asctab_hex_escape`'s local table. -/
def asciiHexDigitUpper (v : Nat) : Nat :=
  if v < 10 then 48 + v else 55 + v

theorem asciiHexDigitUpper_lower (v : Nat) (h : v < 10) :
    asciiHexDigitUpper v = 48 + v := by
  simp [asciiHexDigitUpper, h]

theorem asciiHexDigitUpper_alpha (v : Nat) (h1 : 10 ≤ v) (h2 : v < 16) :
    asciiHexDigitUpper v = 55 + v := by
  have hn : ¬ v < 10 := by omega
  simp [asciiHexDigitUpper, hn]

theorem asciibHexDigit_range (v : Nat) (h : v < 16) :
    48 ≤ asciiHexDigit v ∧ asciiHexDigit v ≤ 102 := by
  unfold asciiHexDigit
  split <;> omega

theorem asciiHexDigitUpper_range (v : Nat) (h : v < 16) :
    48 ≤ asciiHexDigitUpper v ∧ asciiHexDigitUpper v ≤ 70 := by
  unfold asciiHexDigitUpper
  split <;> omega

/-- `asctab_hex_escape` (`asctab.x:12`): clamp above 255, then emit
    `\\x` followed by two hex digits.  The source's negative-byte clamp is
    omitted because the model domain is `Nat`. -/
def asctabClamp (byte : Nat) : Nat :=
  if byte > 255 then 255 else byte

def asctabHexEscape (byte : Nat) (uppercase : Bool := false) : List Nat :=
  let value := asctabClamp byte
  let hi := value / 16
  let lo := value % 16
  if uppercase then
    [92, 120, asciiHexDigitUpper hi, asciiHexDigitUpper lo]
  else
    [92, 120, asciiHexDigit hi, asciiHexDigit lo]

theorem asctabClamp_le (byte : Nat) : asctabClamp byte ≤ 255 := by
  unfold asctabClamp
  split <;> omega

theorem asctabClamp_eq (byte : Nat) (h : byte ≤ 255) :
    asctabClamp byte = byte := by
  unfold asctabClamp
  have hn : ¬ byte > 255 := by omega
  simp [hn]

theorem asctabClamp_above (byte : Nat) (h : byte > 255) :
    asctabClamp byte = 255 := by
  unfold asctabClamp
  simp [h]

theorem asctabHexEscape_length (byte : Nat) (uppercase : Bool) :
    (asctabHexEscape byte uppercase).length = 4 := by
  unfold asctabHexEscape
  cases uppercase <;> simp

theorem asctabHexEscape_prefix (byte : Nat) (uppercase : Bool) :
    (asctabHexEscape byte uppercase).take 2 = [92, 120] := by
  unfold asctabHexEscape
  cases uppercase <;> simp

theorem asctabHexEscape_lower_digits (byte : Nat) (h : byte ≤ 255) :
    asctabHexEscape byte false =
      [92, 120, asciiHexDigit (byte / 16), asciiHexDigit (byte % 16)] := by
  unfold asctabHexEscape
  rw [asctabClamp_eq byte h]
  simp

theorem asctabHexEscape_upper_digits (byte : Nat) (h : byte ≤ 255) :
    asctabHexEscape byte true =
      [92, 120, asciiHexDigitUpper (byte / 16), asciiHexDigitUpper (byte % 16)] := by
  unfold asctabHexEscape
  rw [asctabClamp_eq byte h]
  simp

theorem asctabHexEscape_clamps (byte : Nat) (h : byte > 255) :
    asctabHexEscape byte false = asctabHexEscape 255 false := by
  unfold asctabHexEscape
  rw [asctabClamp_above byte h]
  simp [asctabClamp]

theorem asctabHexEscape_clamps_upper (byte : Nat) (h : byte > 255) :
    asctabHexEscape byte true = asctabHexEscape 255 true := by
  unfold asctabHexEscape
  rw [asctabClamp_above byte h]
  simp [asctabClamp]

theorem asctabHexEscape_digits_valid (byte : Nat) (uppercase : Bool)
    (h : byte ≤ 255) :
    ∀ d ∈ (asctabHexEscape byte uppercase).drop 2, 48 ≤ d ∧ d ≤ 102 := by
  intro d hd
  cases uppercase with
  | false =>
    rw [asctabHexEscape_lower_digits byte h] at hd
    have hhi : byte / 16 < 16 := by
      have := Nat.div_le_div_right (c := 16) h
      have hc : 255 / 16 = 15 := by decide
      omega
    have hlo : byte % 16 < 16 := Nat.mod_lt byte (show 0 < 16 by decide)
    simp at hd
    rcases hd with rfl | rfl
    · have := asciibHexDigit_range (byte / 16) hhi; omega
    · have := asciibHexDigit_range (byte % 16) hlo; omega
  | true =>
    rw [asctabHexEscape_upper_digits byte h] at hd
    have hhi : byte / 16 < 16 := by
      have := Nat.div_le_div_right (c := 16) h
      have hc : 255 / 16 = 15 := by decide
      omega
    have hlo : byte % 16 < 16 := Nat.mod_lt byte (show 0 < 16 by decide)
    simp at hd
    rcases hd with rfl | rfl
    · have := asciiHexDigitUpper_range (byte / 16) hhi; omega
    · have := asciiHexDigitUpper_range (byte % 16) hlo; omega

/-! ## Padding (`strings_pad_left`, `strings_pad_right`, `strings_center`)

`strings.x:168-239`.  The padding prefix of length `n` repeats `pad` as many
whole times as fit and then takes the remaining `n % pad.length` scalars. -/

def padPrefix (pad : List Nat) (n : Nat) : List Nat :=
  repeatStr pad (n / pad.length) ++ pad.take (n % pad.length)

def padLeft (pad : List Nat) (width : Nat) (text : List Nat) : List Nat :=
  if pad = [] then []
  else if width ≤ text.length then text
  else padPrefix pad (width - text.length) ++ text

def padRight (pad : List Nat) (width : Nat) (text : List Nat) : List Nat :=
  if pad = [] then []
  else if width ≤ text.length then text
  else text ++ padPrefix pad (width - text.length)

def padCenter (pad : List Nat) (width : Nat) (text : List Nat) : List Nat :=
  if pad = [] then []
  else if width ≤ text.length then text
  else
    let gap := width - text.length
    let left := gap / 2
    padRight pad width (padLeft pad (text.length + left) text)

theorem padPrefix_length (pad : List Nat) (hpad : pad ≠ []) (n : Nat) :
    (padPrefix pad n).length = n := by
  unfold padPrefix
  rw [List.length_append, repeatStr_length, List.length_take]
  have hpos : 0 < pad.length := by
    cases pad with
    | nil => exact absurd rfl hpad
    | cons c cs => simp
  have hle : n % pad.length ≤ pad.length := Nat.le_of_lt (Nat.mod_lt n hpos)
  rw [Nat.min_eq_left hle]
  exact Nat.div_add_mod' n pad.length

theorem padLeft_eq_of_le (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) (hle : width ≤ text.length) :
    padLeft pad width text = text := by
  unfold padLeft
  simp [hpad, hle]

theorem padRight_eq_of_le (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) (hle : width ≤ text.length) :
    padRight pad width text = text := by
  unfold padRight
  simp [hpad, hle]

theorem padCenter_eq_of_le (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) (hle : width ≤ text.length) :
    padCenter pad width text = text := by
  unfold padCenter
  simp [hpad, hle]

theorem padLeft_length_of_gt (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) (hgt : text.length < width) :
    (padLeft pad width text).length = width := by
  unfold padLeft
  have hnot : ¬ width ≤ text.length := by omega
  simp only [hpad, ↓reduceIte, hnot]
  rw [List.length_append, padPrefix_length pad hpad]
  omega

theorem padRight_length_of_ge (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) (hle : text.length ≤ width) :
    (padRight pad width text).length = width := by
  unfold padRight
  by_cases h : width ≤ text.length
  · simp only [hpad, ↓reduceIte, h]
    omega
  · simp only [hpad, ↓reduceIte, h]
    rw [List.length_append, padPrefix_length pad hpad]
    omega

theorem padLeft_length_ge (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) :
    width ≤ (padLeft pad width text).length ∧
      text.length ≤ (padLeft pad width text).length := by
  by_cases hle : width ≤ text.length
  · rw [padLeft_eq_of_le pad hpad width text hle]
    omega
  · have hgt : text.length < width := by omega
    have hlen := padLeft_length_of_gt pad hpad width text hgt
    omega

theorem padRight_length_ge (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) :
    width ≤ (padRight pad width text).length ∧
      text.length ≤ (padRight pad width text).length := by
  by_cases hle : width ≤ text.length
  · rw [padRight_eq_of_le pad hpad width text hle]
    omega
  · have hge : text.length ≤ width := by omega
    have hlen := padRight_length_of_ge pad hpad width text hge
    omega

theorem padLeft_idem (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) :
    padLeft pad width (padLeft pad width text) = padLeft pad width text :=
  padLeft_eq_of_le pad hpad width (padLeft pad width text)
    (padLeft_length_ge pad hpad width text).1

theorem padRight_idem (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) :
    padRight pad width (padRight pad width text) = padRight pad width text :=
  padRight_eq_of_le pad hpad width (padRight pad width text)
    (padRight_length_ge pad hpad width text).1

theorem padCenter_length_of_gt (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) (hgt : text.length < width) :
    (padCenter pad width text).length = width := by
  unfold padCenter
  have hnot : ¬ width ≤ text.length := by omega
  simp only [hpad, ↓reduceIte, hnot]
  have hinner : ∀ k : Nat,
      (padLeft pad (text.length + k) text).length = text.length + k := by
    intro k
    by_cases hk : k = 0
    · subst hk
      rw [padLeft_eq_of_le pad hpad (text.length + 0) text (by omega)]
      simp
    · have hgtk : text.length < text.length + k := by omega
      rw [padLeft_length_of_gt pad hpad (text.length + k) text hgtk]
  have hle2 : (padLeft pad (text.length + (width - text.length) / 2) text).length ≤ width := by
    rw [hinner ((width - text.length) / 2)]
    omega
  exact padRight_length_of_ge pad hpad width
    (padLeft pad (text.length + (width - text.length) / 2) text) hle2

theorem padCenter_length_ge (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) :
    width ≤ (padCenter pad width text).length ∧
      text.length ≤ (padCenter pad width text).length := by
  by_cases hle : width ≤ text.length
  · rw [padCenter_eq_of_le pad hpad width text hle]
    omega
  · have hgt : text.length < width := by omega
    have hlen := padCenter_length_of_gt pad hpad width text hgt
    omega

theorem padCenter_idem (pad : List Nat) (hpad : pad ≠ [])
    (width : Nat) (text : List Nat) :
    padCenter pad width (padCenter pad width text) = padCenter pad width text :=
  padCenter_eq_of_le pad hpad width (padCenter pad width text)
    (padCenter_length_ge pad hpad width text).1

/-! ## Replacement as split/join (`strings_replace`, `strings.x:275`)

The source's left-to-right non-overlapping replacement loop is modelled as
rejoining the separator-split pieces with the replacement text. -/

def replace (text old replacement : List Nat) : List Nat :=
  join replacement (split text old)

theorem replace_eq_join (text old replacement : List Nat) :
    replace text old replacement = join replacement (split text old) := rfl

theorem replace_self (text old : List Nat) (hold : old ≠ []) :
    replace text old old = text := by
  unfold replace
  exact join_split text old hold

private theorem splitAux_of_find_none (sep : List Nat) (fuel : Nat)
    (text : List Nat) (hf : 0 < fuel) (h : findFrom text sep 0 = none) :
    splitAux sep fuel text = [text] := by
  cases fuel with
  | zero => omega
  | succ f =>
      unfold splitAux
      rw [h]

theorem replace_of_not_found (text old replacement : List Nat)
    (hold : old ≠ []) (h : find text old = none) :
    replace text old replacement = text := by
  unfold replace split
  have hnf : findFrom text old 0 = none := by simpa [find] using h
  simp only [hold, ↓reduceIte]
  rw [splitAux_of_find_none old (text.length + 1) text (by omega) hnf]
  rfl

/-! ## Limited splitting (`strings_split_n`, `strings_split_after_n`,
    `strings.x:587-655`) -/

/-- Positive-count `strings_split_n`: at most `k` pieces, with the final piece
    holding the unsplit remainder. -/
def splitNPos (text sep : List Nat) : Nat → List (List Nat)
  | 0 => []
  | 1 => [text]
  | k + 2 =>
      match find text sep with
      | some index =>
          text.take index :: splitNPos (text.drop (index + sep.length)) sep (k + 1)
      | none => [text]

/-- Positive-count `strings_split_after_n`: like `splitNPos`, but each
    non-final piece ends with the separator. -/
def splitAfterPos (text sep : List Nat) : Nat → List (List Nat)
  | 0 => []
  | 1 => [text]
  | k + 2 =>
      match find text sep with
      | some index =>
          let stop := index + sep.length
          text.take stop :: splitAfterPos (text.drop stop) sep (k + 1)
      | none => [text]

private theorem splitNPos_succ_succ (text sep : List Nat) (k : Nat) :
    splitNPos text sep (k + 2) =
      match find text sep with
      | some index =>
          text.take index :: splitNPos (text.drop (index + sep.length)) sep (k + 1)
      | none => [text] := rfl

private theorem splitAfterPos_succ_succ (text sep : List Nat) (k : Nat) :
    splitAfterPos text sep (k + 2) =
      match find text sep with
      | some index =>
          text.take (index + sep.length) ::
            splitAfterPos (text.drop (index + sep.length)) sep (k + 1)
      | none => [text] := rfl

theorem splitNPos_nonempty (text sep : List Nat) (k : Nat) (hk : 1 ≤ k) :
    splitNPos text sep k ≠ [] := by
  cases k with
  | zero => omega
  | succ j =>
    cases j with
    | zero => simp [splitNPos]
    | succ m =>
      rw [splitNPos_succ_succ]
      cases find text sep with
      | none => simp
      | some index => simp

theorem splitAfterPos_nonempty (text sep : List Nat) (k : Nat) (hk : 1 ≤ k) :
    splitAfterPos text sep k ≠ [] := by
  cases k with
  | zero => omega
  | succ j =>
    cases j with
    | zero => simp [splitAfterPos]
    | succ m =>
      rw [splitAfterPos_succ_succ]
      cases find text sep with
      | none => simp
      | some index => simp

theorem join_splitNPos (text sep : List Nat) (hsep : sep ≠ [])
    (k : Nat) (hk : 1 ≤ k) :
    join sep (splitNPos text sep k) = text := by
  revert text
  induction k with
  | zero => intro text; omega
  | succ k ih =>
    intro text
    cases k with
    | zero => simp [splitNPos, join]
    | succ m =>
      change join sep (splitNPos text sep (m + 2)) = text
      rw [splitNPos_succ_succ]
      cases hfind : find text sep with
      | none => simp [join]
      | some index =>
        have hrestne : splitNPos (text.drop (index + sep.length)) sep (m + 1) ≠ [] :=
          splitNPos_nonempty _ _ _ (by omega)
        rw [join_cons_of_ne_nil sep (text.take index) _ hrestne]
        have hih := ih (by omega) (text.drop (index + sep.length))
        rw [hih]
        have hdecomp := findFrom_decomp text sep index (by simpa [find] using hfind)
        exact hdecomp

theorem join_splitAfterPos (text sep : List Nat) (k : Nat) (hk : 1 ≤ k) :
    join [] (splitAfterPos text sep k) = text := by
  revert text
  induction k with
  | zero => intro text; omega
  | succ k ih =>
    intro text
    cases k with
    | zero => simp [splitAfterPos, join]
    | succ m =>
      change join [] (splitAfterPos text sep (m + 2)) = text
      rw [splitAfterPos_succ_succ]
      cases hfind : find text sep with
      | none => simp [join]
      | some index =>
        have hrestne : splitAfterPos
            (text.drop (index + sep.length)) sep (m + 1) ≠ [] :=
          splitAfterPos_nonempty _ _ _ (by omega)
        rw [join_cons_of_ne_nil [] (text.take (index + sep.length)) _ hrestne]
        simp only [List.append_nil]
        rw [ih (by omega) (text.drop (index + sep.length))]
        exact List.take_append_drop (index + sep.length) text

theorem splitNPos_length_le (text sep : List Nat) (k : Nat) (hk : 1 ≤ k) :
    (splitNPos text sep k).length ≤ k := by
  revert text
  induction k with
  | zero => intro text; omega
  | succ k ih =>
    intro text
    cases k with
    | zero => simp [splitNPos]
    | succ m =>
      change (splitNPos text sep (m + 2)).length ≤ m + 2
      rw [splitNPos_succ_succ]
      cases find text sep with
      | none => simp
      | some index =>
        simp only [List.length_cons]
        have h := ih (by omega) (text.drop (index + sep.length))
        omega

theorem splitAfterPos_length_le (text sep : List Nat) (k : Nat) (hk : 1 ≤ k) :
    (splitAfterPos text sep k).length ≤ k := by
  revert text
  induction k with
  | zero => intro text; omega
  | succ k ih =>
    intro text
    cases k with
    | zero => simp [splitAfterPos]
    | succ m =>
      change (splitAfterPos text sep (m + 2)).length ≤ m + 2
      rw [splitAfterPos_succ_succ]
      cases find text sep with
      | none => simp
      | some index =>
        simp only [List.length_cons]
        have h := ih (by omega) (text.drop (index + sep.length))
        omega

/-- Signed-count `strings_split_n` (`strings.x:587`): `0 ↦ []`, negative ↦ all
    pieces, positive ↦ limited pieces. -/
def splitN (text sep : List Nat) (count : Int) : List (List Nat) :=
  if count = 0 then []
  else if count < 0 then split text sep
  else splitNPos text sep count.toNat

/-- Signed-count `strings_split_after_n` (`strings.x:625`). -/
def splitAfterN (text sep : List Nat) (count : Int) : List (List Nat) :=
  if count = 0 then []
  else if count < 0 then splitAfterPos text sep (text.length + 1)
  else splitAfterPos text sep count.toNat

private theorem int_pos_toNat_pos {count : Int} (h0 : count ≠ 0) (hpos : ¬ count < 0) :
    1 ≤ count.toNat := by
  cases count with
  | ofNat n =>
    cases n with
    | zero => exact absurd rfl h0
    | succ m => simp
  | negSucc n =>
    exact absurd (Int.negSucc_lt_zero n) hpos

theorem join_splitN (text sep : List Nat) (hsep : sep ≠ [])
    (count : Int) (hcount : count ≠ 0) :
    join sep (splitN text sep count) = text := by
  unfold splitN
  by_cases h0 : count = 0
  · exact absurd h0 hcount
  · by_cases hneg : count < 0
    · simp only [h0, ↓reduceIte, hneg]
      exact join_split text sep hsep
    · simp only [h0, ↓reduceIte, hneg]
      exact join_splitNPos text sep hsep count.toNat (int_pos_toNat_pos hcount hneg)

theorem join_splitAfterN (text sep : List Nat) (count : Int) (hcount : count ≠ 0) :
    join [] (splitAfterN text sep count) = text := by
  unfold splitAfterN
  by_cases h0 : count = 0
  · exact absurd h0 hcount
  · by_cases hneg : count < 0
    · simp only [h0, ↓reduceIte, hneg]
      exact join_splitAfterPos text sep (text.length + 1) (by omega)
    · simp only [h0, ↓reduceIte, hneg]
      exact join_splitAfterPos text sep count.toNat
        (int_pos_toNat_pos hcount hneg)

end XDesign.Stdlib.Strings

namespace XDesign.Stdlib.Strings

/-- Strip one trailing `\r` (13) from a line (`strings_lines` body). -/
def stripCR (line : List Nat) : List Nat :=
  match line.reverse with
  | 13 :: rest => rest.reverse
  | _ => line

theorem stripCR_len_le (line : List Nat) : (stripCR line).length ≤ line.length := by
  unfold stripCR
  split
  · rename_i rest h
    have hlen := congrArg List.length h
    simp only [List.length_cons, List.length_reverse] at hlen
    simp only [List.length_reverse]
    omega
  · exact Nat.le_refl _

theorem stripCR_empty : stripCR [] = [] := rfl

theorem stripCR_single_cr : stripCR [13] = [] := rfl

theorem stripCR_no_cr (line : List Nat) (h : ∀ c ∈ line, c ≠ 13) : stripCR line = line := by
  unfold stripCR
  split
  · rename_i rest hr
    exfalso
    have h13 : (13 : Nat) ∈ line.reverse := by rw [hr]; simp
    exact h 13 (List.mem_reverse.mp h13) rfl
  · rfl

end XDesign.Stdlib.Strings

namespace XDesign.Stdlib.Strings

/-- Newline-separated line model: scan characters; a newline ends the current
    line; no final empty line for a trailing newline (`strings_lines`,
    `strings.x:130`). -/
def linesGo (cur : List Nat) : List Nat → List (List Nat)
  | [] => if cur = [] then [] else [stripCR cur.reverse]
  | c :: cs =>
      if c = 10 then stripCR cur.reverse :: linesGo [] cs
      else linesGo (c :: cur) cs

def linesModel (text : List Nat) : List (List Nat) := linesGo [] text

theorem linesModel_nil : linesModel [] = [] := rfl

theorem linesModel_examples :
    linesModel [] = [] ∧
    linesModel [97, 98] = [[97, 98]] ∧
    linesModel [97, 10, 98] = [[97], [98]] ∧
    linesModel [97, 10, 98, 10] = [[97], [98]] ∧
    linesModel [97, 13, 10, 98] = [[97], [98]] ∧
    linesModel [10] = [[]] := by decide

theorem linesModel_append_nl (text : List Nat) (h : ∀ c ∈ text, c ≠ 10) :
    linesModel (text ++ [10]) = [stripCR text] := by
  have hgen : ∀ (t : List Nat) (cur : List Nat), (∀ c ∈ t, c ≠ 10) →
      linesGo cur (t ++ [10]) = [stripCR (cur.reverse ++ t)] := by
    intro t
    induction t with
    | nil =>
        intro cur _
        show (if (10 : Nat) = 10 then stripCR cur.reverse :: linesGo [] [] else _) = _
        simp only [↓reduceIte, linesGo]
        rw [List.append_nil]
    | cons x xs ih =>
        intro cur ht
        have hx : x ≠ 10 := ht x (by simp)
        have hxs : ∀ c ∈ xs, c ≠ 10 := fun c hc => ht c (by simp [hc])
        rw [List.cons_append]
        show (if x = 10 then _ else linesGo (x :: cur) (xs ++ [10])) = _
        have ih' := ih (x :: cur) hxs
        rw [ite_eq_right hx, ih']
        simp [List.reverse_cons, List.append_assoc]
  exact hgen text [] h

theorem linesModel_append_nl_cons (a b : List Nat) (ha : ∀ c ∈ a, c ≠ 10) :
    linesModel (a ++ 10 :: b) = stripCR a :: linesModel b := by
  have hgen : ∀ (t : List Nat) (cur : List Nat), (∀ c ∈ t, c ≠ 10) →
      linesGo cur (t ++ 10 :: b) = stripCR (cur.reverse ++ t) :: linesGo [] b := by
    intro t
    induction t with
    | nil =>
        intro cur _
        show (if (10 : Nat) = 10 then stripCR cur.reverse :: linesGo [] b else _) =
          stripCR (cur.reverse ++ []) :: linesGo [] b
        simp only [↓reduceIte, List.append_nil]
    | cons x xs ih =>
        intro cur ht
        have hx : x ≠ 10 := ht x (by simp)
        have hxs : ∀ c ∈ xs, c ≠ 10 := fun c hc => ht c (by simp [hc])
        rw [List.cons_append]
        show (if x = 10 then _ else linesGo (x :: cur) (xs ++ 10 :: b)) =
          stripCR (cur.reverse ++ x :: xs) :: linesGo [] b
        rw [ite_eq_right hx, ih (x :: cur) hxs]
        simp [List.reverse_cons, List.append_assoc]
  exact hgen a [] ha

/-- A newline-free nonempty string is one stripped line. -/
theorem linesModel_no_nl (text : List Nat) (h : ∀ c ∈ text, c ≠ 10) (hne : text ≠ []) :
    linesModel text = [stripCR text] := by
  have hgen : ∀ (t : List Nat) (cur : List Nat), (∀ c ∈ t, c ≠ 10) →
      linesGo cur t = if cur.reverse ++ t = [] then [] else [stripCR (cur.reverse ++ t)] := by
    intro t
    induction t with
    | nil =>
        intro cur _
        by_cases hc : cur = []
        · simp [hc, linesGo]
        · simp [hc, linesGo]
    | cons y ys ih =>
        intro cur ht
        have hy : y ≠ 10 := ht y (by simp)
        have hys : ∀ c ∈ ys, c ≠ 10 := fun c hc => ht c (by simp [hc])
        show (if y = 10 then _ else linesGo (y :: cur) ys) =
          if cur.reverse ++ y :: ys = [] then [] else [stripCR (cur.reverse ++ y :: ys)]
        rw [ite_eq_right hy, ih (y :: cur) hys]
        simp [List.reverse_cons, List.append_assoc]
  have h := hgen text [] h
  unfold linesModel
  rw [h]
  have hne' : text ≠ [] := hne
  simp [hne', List.append_nil]

end XDesign.Stdlib.Strings

namespace XDesign.Stdlib.Strings

/-! ### Set-based trimming (`strings_trim_start_set`, `strings_trim_end_set`) -/

/-- `strings_trim_start_set` (`strings.x:1219`): drop leading scalars in
    `cutset`. -/
def trimStartSet (cutset : List Nat) (text : List Nat) : List Nat :=
  dropWhileP (fun c => charInSet cutset c) text

/-- `strings_trim_end_set` (`strings.x:1235`): drop trailing scalars in
    `cutset`. -/
def trimEndSet (cutset : List Nat) (text : List Nat) : List Nat :=
  (dropWhileP (fun c => charInSet cutset c) text.reverse).reverse

/-- `strings_trim_set` (`strings.x:1252`). -/
def trimSet (cutset : List Nat) (text : List Nat) : List Nat :=
  trimEndSet cutset (trimStartSet cutset text)

theorem trimStartSet_eq (cutset text : List Nat) :
    trimStartSet cutset text = trimStart (fun c => charInSet cutset c) text := rfl

theorem trimEndSet_eq (cutset text : List Nat) :
    trimEndSet cutset text = trimEnd (fun c => charInSet cutset c) text := rfl

theorem trimSet_eq (cutset text : List Nat) :
    trimSet cutset text = trim (fun c => charInSet cutset c) text := rfl

theorem trimStartSet_idem (cutset text : List Nat) :
    trimStartSet cutset (trimStartSet cutset text) = trimStartSet cutset text :=
  trimStart_idem (fun c => charInSet cutset c) text

theorem trimEndSet_idem (cutset text : List Nat) :
    trimEndSet cutset (trimEndSet cutset text) = trimEndSet cutset text :=
  trimEnd_idem (fun c => charInSet cutset c) text

theorem trimSet_idem (cutset text : List Nat) :
    trimSet cutset (trimSet cutset text) = trimSet cutset text :=
  trim_idem (fun c => charInSet cutset c) text

theorem trimStartSet_length_le (cutset text : List Nat) :
    (trimStartSet cutset text).length ≤ text.length :=
  trimStart_length_le (fun c => charInSet cutset c) text

theorem trimEndSet_length_le (cutset text : List Nat) :
    (trimEndSet cutset text).length ≤ text.length :=
  trimEnd_length_le (fun c => charInSet cutset c) text

theorem trimSet_length_le (cutset text : List Nat) :
    (trimSet cutset text).length ≤ text.length :=
  trim_length_le (fun c => charInSet cutset c) text

theorem trimStartSet_empty_cutset (text : List Nat) :
    trimStartSet [] text = text := by
  unfold trimStartSet
  have h : (fun c => charInSet [] c) = (fun _ => false) := by
    funext c; simp [charInSet]
  rw [h]
  induction text with
  | nil => rfl
  | cons _ _ ih =>
      -- dropWhileP with always-false returns list
      simp only [dropWhileP]
      simp [ih]

theorem trimEndSet_empty_cutset (text : List Nat) :
    trimEndSet [] text = text := by
  have h : trimEndSet [] text = trimEnd (fun _ : Nat => false) text := rfl
  rw [h]
  -- trimEnd (always false) x = x
  have hrev : ∀ (t : List Nat), dropWhileP (fun _ : Nat => false) t = t := by
    intro t
    induction t with
    | nil => rfl
    | cons c cs ih => simp [dropWhileP, ih]
  unfold trimEnd
  rw [hrev]
  simp

/-- Trimming the same scalar set from both ends is idempotent on trimmed text. -/
theorem trimSet_empty_cutset (text : List Nat) : trimSet [] text = text := by
  unfold trimSet
  rw [trimStartSet_empty_cutset, trimEndSet_empty_cutset]

theorem trimStartSet_all (cutset text : List Nat)
    (h : ∀ c ∈ text, c ∈ cutset) : trimStartSet cutset text = [] := by
  apply trimStart_all
  intro c hc
  simp [charInSet_true_iff, h c hc]

theorem trimEndSet_all (cutset text : List Nat)
    (h : ∀ c ∈ text, c ∈ cutset) : trimEndSet cutset text = [] := by
  unfold trimEndSet
  have hr : ∀ c ∈ text.reverse, charInSet cutset c = true := by
    intro c hc
    exact (charInSet_true_iff cutset c).mpr (h c (List.mem_reverse.mp hc))
  have := trimStart_all (fun c => charInSet cutset c) text.reverse hr
  simpa [trimStart] using congrArg List.reverse this

theorem trimSet_all (cutset text : List Nat)
    (h : ∀ c ∈ text, c ∈ cutset) : trimSet cutset text = [] := by
  apply trim_all
  intro c hc
  simp [charInSet_true_iff, h c hc]

theorem trimStartSet_examples :
    trimStartSet [97, 98] [97, 97, 98, 99, 97] = [99, 97] ∧
    trimStartSet [] [97, 98] = [97, 98] ∧
    trimStartSet [97] [97, 97] = [] := by decide

theorem trimEndSet_examples :
    trimEndSet [97, 98] [97, 97, 98, 99, 97] = [97, 97, 98, 99] ∧
    trimEndSet [] [97, 98] = [97, 98] ∧
    trimEndSet [97] [97, 97] = [] := by decide

theorem trimSet_examples :
    trimSet [97, 98] [97, 97, 98, 99, 97] = [99] ∧
    trimSet [] [97, 98] = [97, 98] ∧
    trimSet [97] [97, 97] = [] := by decide

end XDesign.Stdlib.Strings

namespace XDesign.Stdlib.Strings

/-! ### Count-limited replacement (`strings_replace_n`, `strings.x:731`) -/

/-- `strings_replace_n` on positive counts: replace at most `k` non-overlapping
    leftmost occurrences of `old`.  Mirrors the source loop via `splitNPos`
    plus `join`; when `old = []` the source fails on precondition. -/
def replaceNPos (text old repl : List Nat) : Nat → List Nat
  | 0 => text
  | 1 =>
      match cutFirst text old with
      | some (a, b) => a ++ repl ++ b
      | none => text
  | k + 2 =>
      match cutFirst text old with
      | some (a, b) => a ++ repl ++ replaceNPos b old repl (k + 1)
      | none => text

theorem replaceNPos_zero (text old repl : List Nat) :
    replaceNPos text old repl 0 = text := rfl

theorem replaceNPos_one_of_cut (text old repl a b : List Nat)
    (h : cutFirst text old = some (a, b)) :
    replaceNPos text old repl 1 = a ++ repl ++ b := by
  unfold replaceNPos
  rw [h]

theorem replaceNPos_none (text old repl : List Nat) (k : Nat)
    (h : cutFirst text old = none) :
    replaceNPos text old repl (k + 1) = text := by
  unfold replaceNPos
  rw [h]
  cases k <;> rfl

/-- `strings_replace_n` (`strings.x:731`): negative count replaces all,
    zero returns text unchanged, positive replaces at most count occurrences. -/
def replaceNM (text old repl : List Nat) (count : Int) : List Nat :=
  if count = 0 then text
  else if count < 0 then replace text old repl
  else replaceNPos text old repl count.toNat

theorem replaceNM_zero (text old repl : List Nat) :
    replaceNM text old repl 0 = text := by
  unfold replaceNM; rfl

theorem replaceNM_neg (text old repl : List Nat) (c : Int) (h : c < 0) :
    replaceNM text old repl c = replace text old repl := by
  unfold replaceNM
  have h0 : c ≠ 0 := by omega
  rw [ite_eq_right h0, ite_eq_left h]

theorem replaceNM_self_neg (text old : List Nat) (hold : old ≠ []) (c : Int) (h : c < 0) :
    replaceNM text old old c = text := by
  rw [replaceNM_neg text old old c h]
  exact replace_self text old hold

theorem replaceNM_self_zero (text old : List Nat) (c : Int) (h : c = 0) :
    replaceNM text old old c = text := by
  rw [h]; unfold replaceNM; rfl

/-- Positive `n` replaces only the first occurrence when it exists. -/
theorem replaceNM_one (text old repl : List Nat) :
    replaceNM text old repl 1 = replaceNPos text old repl 1 := by
  unfold replaceNM
  simp

theorem replaceNM_not_found (text old repl : List Nat) (hold : old ≠ []) (count : Int)
    (h : find text old = none) :
    replaceNM text old repl count = text := by
  unfold replaceNM
  by_cases hc0 : count = 0
  · simp [hc0]
  rw [ite_eq_right hc0]
  by_cases hneg : count < 0
  · rw [ite_eq_left hneg]
    exact replace_of_not_found text old repl hold h
  · rw [ite_eq_right hneg]
    have hcut : cutFirst text old = none := (cutFirst_none_iff text old).mpr h
    -- show replaceNPos with positive count equals text: it starts with match cutFirst
    -- induction on count.toNat
    have hk : 1 ≤ count.toNat := by
      have hpos : 0 ≤ count := by omega
      have hcast : ((count.toNat : Nat) : Int) = count := Int.toNat_of_nonneg hpos
      omega
    obtain ⟨k, hk_eq⟩ : ∃ k, count.toNat = k + 1 := ⟨count.toNat - 1, by omega⟩
    rw [hk_eq]
    exact replaceNPos_none text old repl k hcut

/-- Replacing with the same text leaves it unchanged. -/
theorem replaceNM_none_effect (text old repl : List Nat) (hold : old ≠ [])
    (count : Int) (h : find text old = none) :
    replaceNM text old repl count = text :=
  replaceNM_not_found text old repl hold count h

theorem replaceNM_examples :
    replaceNM [97, 98, 97, 98, 97] [97, 98] [120] 1 = [120, 97, 98, 97] ∧
    replaceNM [97, 98, 97, 98, 97] [97, 98] [120] 2 = [120, 120, 97] ∧
    replaceNM [97, 98, 97, 98, 97] [97, 98] [120] (-1) = [120, 120, 97] ∧
    replaceNM [97, 98] [97] [120] 0 = [97, 98] := by decide

end XDesign.Stdlib.Strings

namespace XDesign.Stdlib.Strings

/-! ### `bytes.x` extra trim / equal-fold / upper-lower maps -/

/-- `bytes_trim_left_set` (`bytes.x:480`): drop leading bytes contained in cutset. -/
def bytesTrimLeftSet (data cutset : List Nat) : List Nat :=
  dropWhileP (fun b => charInSet cutset b) data

/-- `bytes_trim_right_set` (`bytes.x:492`). -/
def bytesTrimRightSet (data cutset : List Nat) : List Nat :=
  (dropWhileP (fun b => charInSet cutset b) data.reverse).reverse

/-- `bytes_trim_set` (`bytes.x:504`). -/
def bytesTrimSet (data cutset : List Nat) : List Nat :=
  bytesTrimRightSet (bytesTrimLeftSet data cutset) cutset

theorem bytesTrimSet_idem (data cutset : List Nat) :
    bytesTrimSet (bytesTrimSet data cutset) cutset = bytesTrimSet data cutset := by
  have h : bytesTrimSet data cutset = trim (fun b => charInSet cutset b) data := by
    unfold bytesTrimSet bytesTrimLeftSet bytesTrimRightSet trim trimStart trimEnd; rfl
  rw [h]
  exact trim_idem (fun b => charInSet cutset b) data

theorem bytesTrimSet_length_le (data cutset : List Nat) :
    (bytesTrimSet data cutset).length ≤ data.length :=
  trim_length_le (fun b => charInSet cutset b) data

theorem bytesTrimSet_empty_cutset (data : List Nat) :
    bytesTrimSet data [] = data := by
  unfold bytesTrimSet bytesTrimLeftSet bytesTrimRightSet
  have h : (fun b => charInSet [] b) = (fun _ => false) := by funext b; simp [charInSet]
  rw [h]
  have hrev : ∀ (t : List Nat), dropWhileP (fun _ : Nat => false) t = t := by
    intro t
    induction t with
    | nil => rfl
    | cons c cs ih => simp [dropWhileP, ih]
  rw [hrev, hrev]
  simp

theorem bytesTrimSet_examples :
    bytesTrimSet [97, 98, 99, 98, 97] [97] = [98, 99, 98] ∧
    bytesTrimSet [32, 65, 32] [32] = [65] ∧
    bytesTrimSet [97, 98] [] = [97, 98] := by decide

/-- `bytes_to_lower` / `bytes_to_upper` ASCII maps (`bytes.x:764`, `:777`) via
    the existing scalar-map helpers. -/
theorem bytesLowerUpper_cancel (xs : List Nat) :
    asciiUpperMap (asciiLowerMap xs) = asciiUpperMap xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      simp only [asciiLowerMap, asciiUpperMap, List.map_cons] at ih ⊢
      rw [ih]
      congr 1
      -- per-byte: upper(lower(x)) = upper(x) for ASCII letters
      unfold asciiLowerCode asciiUpperCode
      by_cases h1 : 65 ≤ x ∧ x ≤ 90
      · have h2 : ¬ (97 ≤ x ∧ x ≤ 122) := by omega
        simp [h1, h2]
      · by_cases h2 : 97 ≤ x ∧ x ≤ 122
        · simp [h1, h2]
        · simp [h1, h2]

/-- `bytes_equal_fold` agrees with comparing ASCII-lowercased maps. -/
theorem bytesEqualFold_eq_lower (a b : List Nat) :
    equalIgnoreAsciiCase a b = decide (asciiLowerMap a = asciiLowerMap b) := by
  cases hb : equalIgnoreAsciiCase a b with
  | true =>
      rw [equalIgnoreAsciiCase_iff] at hb
      simp [hb.2]
  | false =>
      have hne : asciiLowerMap a ≠ asciiLowerMap b := by
        intro h
        have hlen : a.length = b.length := by
          have := congrArg List.length h
          simp only [asciiLowerMap_length] at this
          exact this
        have htrue : equalIgnoreAsciiCase a b = true :=
          (equalIgnoreAsciiCase_iff a b).2 ⟨hlen, h⟩
        rw [hb] at htrue; exact Bool.false_ne_true htrue
      simp [hne]

/-- Take a maximal separator-free run from the head (`strings_fields` scan). -/
def takeRun (p : Nat → Bool) : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
      if p c = true then ([], c :: cs)
      else (c :: (takeRun p cs).1, (takeRun p cs).2)

theorem takeRun_cons_sep (p : Nat → Bool) (c : Nat) (cs : List Nat) (h : p c = true) :
    takeRun p (c :: cs) = ([], c :: cs) := by
  rw [show takeRun p (c :: cs) = if p c = true then ([], c :: cs) else
        (c :: (takeRun p cs).1, (takeRun p cs).2) from rfl]
  rw [ite_eq_left h]

theorem takeRun_cons_nonsep (p : Nat → Bool) (c : Nat) (cs : List Nat) (h : p c = false) :
    takeRun p (c :: cs) = (c :: (takeRun p cs).1, (takeRun p cs).2) := by
  have hn : ¬ (p c = true) := by simp [h]
  rw [show takeRun p (c :: cs) = if p c = true then ([], c :: cs) else
        (c :: (takeRun p cs).1, (takeRun p cs).2) from rfl]
  rw [ite_eq_right hn]

theorem takeRun_correct (p : Nat → Bool) (s : List Nat) :
    (∀ c ∈ (takeRun p s).1, p c = false) ∧
    (takeRun p s).1 ++ (takeRun p s).2 = s ∧
    ((takeRun p s).2 = [] ∨ ∃ c cs, (takeRun p s).2 = c :: cs ∧ p c = true) := by
  induction s with
  | nil => simp [takeRun]
  | cons c cs ih =>
      by_cases hc : p c = true
      · rw [takeRun_cons_sep p c cs hc]
        exact ⟨by intro x hx; simp at hx, by simp, Or.inr ⟨c, cs, rfl, hc⟩⟩
      · have hcf : p c = false := by cases h : p c with
          | false => rfl
          | true => exact absurd h hc
        rw [takeRun_cons_nonsep p c cs hcf]
        obtain ⟨hs, hcat, hnext⟩ := ih
        refine ⟨?_, ?_, hnext⟩
        · intro x hx
          rw [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hcf
          · exact hs x hx
        · simp only [List.cons_append]; rw [hcat]

theorem takeRun_rest_lt (p : Nat → Bool) (c : Nat) (cs : List Nat) (h : p c = false) :
    (takeRun p (c :: cs)).2.length < (c :: cs).length := by
  rw [takeRun_cons_nonsep p c cs h]
  have hcat := (takeRun_correct p cs).2.1
  have hlen : (takeRun p cs).1.length + (takeRun p cs).2.length = cs.length := by
    have := congrArg List.length hcat
    rw [List.length_append] at this
    exact this
  simp only [List.length_cons]
  omega

/-- First-field step: skip separators, then read the next field. -/
def fieldStep (p : Nat → Bool) : List Nat → Option (List Nat × List Nat)
  | [] => none
  | c :: cs => if p c = true then fieldStep p cs else some (takeRun p (c :: cs))

theorem fieldStep_skip_sep (p : Nat → Bool) (c : Nat) (cs : List Nat) (h : p c = true) :
    fieldStep p (c :: cs) = fieldStep p cs := by
  rw [show fieldStep p (c :: cs) = if p c = true then fieldStep p cs else some (takeRun p (c :: cs)) from rfl]
  rw [ite_eq_left h]

theorem fieldStep_nonsep (p : Nat → Bool) (c : Nat) (cs : List Nat) (h : p c = false) :
    fieldStep p (c :: cs) = some (takeRun p (c :: cs)) := by
  have hn : ¬ (p c = true) := by simp [h]
  rw [show fieldStep p (c :: cs) = if p c = true then fieldStep p cs else some (takeRun p (c :: cs)) from rfl]
  rw [ite_eq_right hn]

theorem fieldStep_none_iff (p : Nat → Bool) (s : List Nat) :
    fieldStep p s = none ↔ ∀ c ∈ s, p c = true := by
  induction s with
  | nil => simp [fieldStep]
  | cons c cs ih =>
      by_cases hc : p c = true
      · rw [fieldStep_skip_sep p c cs hc, ih]
        constructor
        · intro h x hx
          rw [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hc
          · exact h x hx
        · intro h x hx
          exact h x (by simp [hx])
      · have hcf : p c = false := by cases h : p c with
          | false => rfl
          | true => exact absurd h hc
        rw [fieldStep_nonsep p c cs hcf]
        constructor
        · intro h; cases h
        · intro h
          have := h c (by simp)
          rw [hcf] at this; exact absurd this (by decide)

theorem fieldStep_some_fields (p : Nat → Bool) (s piece rest : List Nat)
    (h : fieldStep p s = some (piece, rest)) :
    piece ≠ [] ∧ (∀ c ∈ piece, p c = false) ∧
    ∃ pre, (∀ c ∈ pre, p c = true) ∧ pre ++ piece ++ rest = s ∧
      (rest = [] ∨ ∃ c cs, rest = c :: cs ∧ p c = true) := by
  induction s with
  | nil => simp [fieldStep] at h
  | cons c cs ih =>
      rw [show fieldStep p (c :: cs) =
          if p c = true then fieldStep p cs else some (takeRun p (c :: cs)) from rfl] at h
      by_cases hc : p c = true
      · rw [ite_eq_left hc] at h
        obtain ⟨h1, h2, pre, hpre, hcat, hnext⟩ := ih h
        refine ⟨h1, h2, c :: pre, ?_, ?_, hnext⟩
        · intro x hx
          rw [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hc
          · exact hpre x hx
        · simp only [List.cons_append]
          rw [hcat]
      · rw [ite_eq_right hc] at h
        have hcf : p c = false := by cases hp : p c with
          | false => rfl
          | true => exact absurd hp hc
        have h2 : takeRun p (c :: cs) = (piece, rest) := Option.some.injEq _ _ |>.mp h
        have hp : piece = (takeRun p (c :: cs)).1 := by rw [h2]
        have hr : rest = (takeRun p (c :: cs)).2 := by rw [h2]
        obtain ⟨hs, hcat, hnext⟩ := takeRun_correct p (c :: cs)
        subst hp; subst hr
        have hne : (takeRun p (c :: cs)).1 ≠ [] := by
          intro h0
          have hmem : c ∈ (takeRun p (c :: cs)).1 := by
            rw [takeRun_cons_nonsep p c cs hcf]; simp
          rw [h0] at hmem; simp at hmem
        exact ⟨hne, hs, [], by simp, by simp only [List.nil_append, hcat], hnext⟩

/-- `strings_fields` / `strings_fields_func` (`strings.x:669`, `:877`),
    fuel-indexed scan. -/
def fieldsAux (p : Nat → Bool) : Nat → List Nat → List (List Nat)
  | 0, _ => []
  | fuel + 1, s =>
      match fieldStep p s with
      | none => []
      | some (piece, rest) => piece :: fieldsAux p fuel rest

/-- `strings_fields` (`strings.x:669`) split around runs of `p`. -/
def fieldsFunc (p : Nat → Bool) (s : List Nat) : List (List Nat) :=
  fieldsAux p (s.length + 1) s

/-- `strings_fields` (`strings.x:669`). -/
def fieldsSpace (s : List Nat) : List (List Nat) := fieldsFunc isSpace s

theorem fieldsFunc_all_sep (p : Nat → Bool) (s : List Nat)
    (h : ∀ c ∈ s, p c = true) :
    ∀ fuel, fieldsAux p fuel s = [] := by
  intro fuel
  cases fuel with
  | zero => rfl
  | succ f =>
      unfold fieldsAux
      have hn : fieldStep p s = none := (fieldStep_none_iff p s).mpr h
      rw [hn]

theorem fieldsFunc_nil (p : Nat → Bool) : fieldsFunc p [] = [] := rfl

theorem fieldsAux_spec (p : Nat → Bool) (fuel : Nat) (s : List Nat) :
    (∀ f ∈ fieldsAux p fuel s, f ≠ [] ∧ ∀ c ∈ f, p c = false) ∧
    (fieldsAux p fuel s = [] ∨
      ∃ piece rest, fieldStep p s = some (piece, rest)) := by
  induction fuel generalizing s with
  | zero => simp [fieldsAux]
  | succ f ih =>
      unfold fieldsAux
      cases hstep : fieldStep p s with
      | none => simp
      | some pr =>
          rcases pr with ⟨piece, rest⟩
          obtain ⟨hne, hfree, _, _, _⟩ := fieldStep_some_fields p s piece rest hstep
          refine ⟨?_, Or.inr ⟨piece, rest, rfl⟩⟩
          intro g hg
          rw [List.mem_cons] at hg
          rcases hg with rfl | hg
          · exact ⟨hne, hfree⟩
          · exact ih rest |>.1 g hg

theorem fieldsFunc_spec (p : Nat → Bool) (s : List Nat) :
    ∀ f ∈ fieldsFunc p s, f ≠ [] ∧ ∀ c ∈ f, p c = false :=
  (fieldsAux_spec p (s.length + 1) s).1

theorem fieldsFunc_nonempty (p : Nat → Bool) (s : List Nat) :
    ∀ f ∈ fieldsFunc p s, f ≠ [] := fun f hf => (fieldsFunc_spec p s f hf).1

theorem fieldsFunc_free (p : Nat → Bool) (s : List Nat) :
    ∀ f ∈ fieldsFunc p s, ∀ c ∈ f, p c = false := fun f hf => (fieldsFunc_spec p s f hf).2

theorem fieldsFunc_all_sep_nil (p : Nat → Bool) (s : List Nat)
    (h : ∀ c ∈ s, p c = true) : fieldsFunc p s = [] :=
  fieldsFunc_all_sep p s h (s.length + 1)

theorem fieldsFunc_no_sep (p : Nat → Bool) (s : List Nat)
    (h : ∀ c ∈ s, p c = false) : fieldsFunc p s = if s = [] then [] else [s] := by
  cases s with
  | nil => rfl
  | cons c cs =>
      have hc : p c = false := h c (by simp)
      have hgen : ∀ (t : List Nat), (∀ x ∈ t, p x = false) → takeRun p t = (t, []) := by
        intro t
        induction t with
        | nil => intro _; rfl
        | cons x xs ih =>
            intro ht
            have hx : p x = false := ht x (by simp)
            rw [takeRun_cons_nonsep p x xs hx, ih (fun y hy => ht y (by simp [hy]))]
      have hrun : takeRun p (c :: cs) = (c :: cs, []) := hgen (c :: cs) h
      have hstep : fieldStep p (c :: cs) = some (takeRun p (c :: cs)) :=
        fieldStep_nonsep p c cs hc
      show fieldsAux p ((c :: cs).length + 1) (c :: cs) = [c :: cs]
      have hfuel : (c :: cs).length + 1 = cs.length + 2 := by simp
      rw [hfuel]
      show fieldsAux p (cs.length + 2) (c :: cs) = [c :: cs]
      unfold fieldsAux
      rw [hstep, hrun]
      rfl

end XDesign.Stdlib.Strings
