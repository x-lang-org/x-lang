/-
  XDesign.Stdlib.CompatGoMoreG
  ----------------------------
  Additional Lean 4 contract models for previously unmodelled pure helper
  families in Go compatibility and system runtime modules under
  `stdlib/ext/compat-go/` and `stdlib/ext/system/`.

  Earlier ledgers inspected for non-duplication: `StdlibCompatGo2`,
  `StdlibCompatPure`, `StdlibCompatGoMore` through `F`,
  `StdlibCompatGoReflectMore`, `StdlibCompatGoReflectMoreB`,
  `StdlibSysDebugMore` and `StdlibSystemMoreB`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `split_ifs` and no mutable
  list update helper.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatGoMoreG

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-- Option some check as a plain boolean. -/
def isSomeOpt {α : Type} : Option α → Bool
  | some _ => true
  | none => false

/-! ## `goslices.x` — compact, compare, concat, contains/index, equal,
    sortedness, repeat and reverse -/

namespace GoSlicesMoreG

/-- `goslices_min_integer` (`goslices.x:546-551`) for natural arguments. -/
def gsMinInt (a b : Nat) : Nat := if a < b then a else b

/-- Adjacent duplicate compaction (`goslices_compact`, `goslices.x:95-111`),
    written structurally from the right. -/
def gsCompact : List Nat → List Nat
  | [] => []
  | x :: xs =>
      match gsCompact xs with
      | [] => [x]
      | y :: ys => if x = y then y :: ys else x :: (y :: ys)

/-- No two adjacent elements are equal. -/
def GsNoAdj : List Nat → Prop
  | [] => True
  | [_] => True
  | a :: b :: rest => a ≠ b ∧ GsNoAdj (b :: rest)

/-- Lexicographic comparison (`goslices_compare`, `goslices.x:131-150`). -/
def gsCompare : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | x :: xs, y :: ys =>
      if x < y then -1 else if y < x then 1 else gsCompare xs ys

/-- Flatten a list of parts (`goslices_concat`, `goslices.x:174-187`). -/
def gsConcat : List (List Nat) → List Nat
  | [] => []
  | p :: ps => p ++ gsConcat ps

/-- Length sum helper. -/
def gsSum : List Nat → Nat
  | [] => 0
  | n :: ns => n + gsSum ns

/-- Element lookup helper. -/
def lnth? : List Nat → Nat → Option Nat
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: xs, n + 1 => lnth? xs n

/-- `goslices_contains` (`goslices.x:189-198`) as a boolean loop. -/
def gsContains : List Nat → Nat → Bool
  | [], _ => false
  | x :: xs, t => if x = t then true else gsContains xs t

/-- `goslices_index` (`goslices.x:279-288`) returning the first occurrence
    as `Option Nat` (`none` for the source's `-1`). -/
def gsIndex? : List Nat → Nat → Option Nat
  | [], _ => none
  | x :: xs, t =>
      if x = t then some 0
      else match gsIndex? xs t with
           | some i => some (i + 1)
           | none => none

/-- `goslices_equal` (`goslices.x:243-255`). -/
def gsEqual : List Nat → List Nat → Bool
  | [], [] => true
  | [], _ :: _ => false
  | _ :: _, [] => false
  | x :: xs, y :: ys => if x = y then gsEqual xs ys else false

/-- `goslices_is_sorted` (`goslices.x:332-341`). -/
def gsIsSorted : List Nat → Bool
  | [] => true
  | [_] => true
  | x :: y :: rest => if y < x then false else gsIsSorted (y :: rest)

/-- `goslices_repeat` (`goslices.x:415-430`) with natural repetition count. -/
def gsRepeat (items : List Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => items ++ gsRepeat items n

/-- List reversal (`goslices_reverse`, `goslices.x:463-473`). -/
def gsRev : List Nat → List Nat
  | [] => []
  | x :: xs => gsRev xs ++ [x]

private def gsCompact_mem (l : List Nat) : ∀ z, z ∈ gsCompact l ↔ z ∈ l := by
  induction l with
  | nil => intro z; simp [gsCompact]
  | cons a as ih =>
      intro z
      cases hcomp : gsCompact as with
      | nil =>
          have hnone : z ∉ as := by
            intro hz
            have h1 := (ih z).mpr hz
            rw [hcomp] at h1
            exact List.not_mem_nil h1
          simp [gsCompact, hcomp, hnone, List.mem_cons]
      | cons y ys =>
          have hmem : ∀ w, w ∈ y :: ys ↔ w ∈ as := by
            intro w
            rw [← hcomp]
            exact ih w
          simp only [gsCompact, hcomp]
          by_cases hxy : a = y
          · rw [ite_eq_left hxy]
            constructor
            · intro hz
              have hzas := (hmem z).mp hz
              exact List.mem_cons.mpr (Or.inr hzas)
            · intro hz
              rcases List.mem_cons.mp hz with hz | hz
              · exact List.mem_cons.mpr (Or.inl (hz.trans hxy))
              · exact (hmem z).mpr hz
          · rw [ite_eq_right hxy]
            constructor
            · intro hz
              rcases List.mem_cons.mp hz with hz | hz
              · exact List.mem_cons.mpr (Or.inl hz)
              · exact List.mem_cons.mpr (Or.inr ((hmem z).mp hz))
            · intro hz
              rcases List.mem_cons.mp hz with hz | hz
              · exact List.mem_cons.mpr (Or.inl hz)
              · exact List.mem_cons.mpr (Or.inr ((hmem z).mpr hz))

private def gsCompact_len_le (l : List Nat) :
    (gsCompact l).length ≤ l.length := by
  induction l with
  | nil => simp [gsCompact]
  | cons a as ih =>
      cases hcomp : gsCompact as with
      | nil =>
          simp [gsCompact, hcomp]
      | cons y ys =>
          have hlen : (y :: ys).length ≤ as.length := by
            rw [← hcomp]; exact ih
          simp only [gsCompact, hcomp]
          by_cases hxy : a = y
          · rw [ite_eq_left hxy]
            simp only [List.length_cons] at hlen ⊢
            omega
          · rw [ite_eq_right hxy]
            simp only [List.length_cons] at hlen ⊢
            omega

private def gsCompact_noAdj (l : List Nat) : GsNoAdj (gsCompact l) := by
  induction l with
  | nil => trivial
  | cons a as ih =>
      cases hcomp : gsCompact as with
      | nil =>
          simp [gsCompact, hcomp, GsNoAdj]
      | cons y ys =>
          have hno : GsNoAdj (y :: ys) := by
            rw [← hcomp]; exact ih
          simp only [gsCompact, hcomp]
          by_cases hxy : a = y
          · rw [ite_eq_left hxy]
            exact hno
          · rw [ite_eq_right hxy]
            exact ⟨hxy, hno⟩

private def gsCompare_eq_zero (a b : List Nat) :
    gsCompare a b = 0 ↔ a = b := by
  induction a generalizing b with
  | nil =>
      cases b <;> simp [gsCompare]
  | cons x xs ih =>
      cases b with
      | nil => simp [gsCompare]
      | cons y ys =>
          simp only [gsCompare]
          by_cases hxy : x < y
          · rw [ite_eq_left hxy]
            have hne : x ≠ y := by omega
            simp [hne]
          · by_cases hyx : y < x
            · rw [ite_eq_right hxy, ite_eq_left hyx]
              have hne : x ≠ y := by omega
              simp [hne]
            · rw [ite_eq_right hxy, ite_eq_right hyx]
              rw [ih]
              have hxe : x = y := by omega
              constructor
              · intro h
                rw [hxe, h]
              · intro h
                cases h
                rfl

private def gsConcat_mem (parts : List (List Nat)) (z : Nat) :
    z ∈ gsConcat parts ↔ ∃ p, p ∈ parts ∧ z ∈ p := by
  induction parts with
  | nil => simp [gsConcat]
  | cons p ps ih =>
      simp only [gsConcat, List.mem_append, ih]
      constructor
      · intro h
        rcases h with hz | ⟨q, hq, hzq⟩
        · exact ⟨p, List.mem_cons.mpr (Or.inl rfl), hz⟩
        · exact ⟨q, List.mem_cons.mpr (Or.inr hq), hzq⟩
      · intro h
        rcases h with ⟨q, hq, hzq⟩
        rcases List.mem_cons.mp hq with rfl | hq2
        · exact Or.inl hzq
        · exact Or.inr ⟨q, hq2, hzq⟩

private def gsConcat_len (parts : List (List Nat)) :
    (gsConcat parts).length = gsSum (parts.map List.length) := by
  induction parts with
  | nil => simp [gsConcat, gsSum]
  | cons p ps ih =>
      simp only [gsConcat, List.map_cons, gsSum, List.length_append, ih]

private def gsContains_true_iff (l : List Nat) (t : Nat) :
    gsContains l t = true ↔ t ∈ l := by
  induction l with
  | nil => simp [gsContains]
  | cons x xs ih =>
      simp only [gsContains]
      by_cases hx : x = t
      · rw [ite_eq_left hx]
        simp [hx, List.mem_cons]
      · rw [ite_eq_right hx]
        simp only [ih, List.mem_cons]
        constructor
        · intro h; exact Or.inr h
        · intro h
          rcases h with h | h
          · exact False.elim (hx h.symm)
          · exact h

private def gsIndex?_none_iff (l : List Nat) (t : Nat) :
    gsIndex? l t = none ↔ t ∉ l := by
  induction l with
  | nil => simp [gsIndex?]
  | cons x xs ih =>
      simp only [gsIndex?]
      by_cases hx : x = t
      · rw [ite_eq_left hx]
        simp [hx, List.mem_cons]
      · rw [ite_eq_right hx]
        cases h : gsIndex? xs t with
        | none =>
            simp only [h]
            constructor
            · intro _ hmem
              rcases List.mem_cons.mp hmem with htx | hxs
              · exact hx htx.symm
              · exact ((ih).mp h) hxs
            · intro _; trivial
        | some i =>
            have htmem : t ∈ xs := by
              by_cases hh : t ∈ xs
              · exact hh
              · have hn := (ih).mpr hh
                rw [h] at hn
                cases hn
            simp only [h]
            constructor
            · intro hc; cases hc
            · intro hnot
              exact False.elim (hnot (List.mem_cons.mpr (Or.inr htmem)))

private def gsIndex?_some_spec (l : List Nat) (t i : Nat)
    (h : gsIndex? l t = some i) :
    i < l.length ∧ lnth? l i = some t := by
  induction l generalizing i with
  | nil => simp [gsIndex?] at h
  | cons x xs ih =>
      simp only [gsIndex?] at h
      by_cases hx : x = t
      · rw [ite_eq_left hx] at h
        injection h with h'
        have hi : i = 0 := by omega
        rw [hi]
        exact ⟨Nat.zero_lt_succ xs.length, by simp [lnth?, hx]⟩
      · rw [ite_eq_right hx] at h
        cases hj : gsIndex? xs t with
        | none => rw [hj] at h; cases h
        | some j =>
            rw [hj] at h
            injection h with h'
            have hji : i = j + 1 := by omega
            have hs := ih j hj
            rw [hji]
            constructor
            · simp only [List.length_cons]
              omega
            · simp only [lnth?]
              exact hs.2

private def gsIndex?_some_iff_mem (l : List Nat) (t : Nat) :
    isSomeOpt (gsIndex? l t) = true ↔ t ∈ l := by
  induction l with
  | nil => simp [gsIndex?, isSomeOpt]
  | cons x xs ih =>
      simp only [gsIndex?]
      by_cases hx : x = t
      · rw [ite_eq_left hx]
        simp [isSomeOpt, hx, List.mem_cons]
      · rw [ite_eq_right hx]
        cases h : gsIndex? xs t with
        | none =>
            simp only [h, isSomeOpt]
            constructor
            · intro hc; exact Bool.noConfusion hc
            · intro ht
              rcases List.mem_cons.mp ht with htx | hxs
              · exact False.elim (hx htx.symm)
              · have hn := (ih).mpr hxs
                rw [h] at hn
                cases hn
        | some i =>
            have htmem : t ∈ xs := by
              have hsm : isSomeOpt (some i) = true := rfl
              have h' : isSomeOpt (gsIndex? xs t) = true := by rw [h]; exact hsm
              exact (ih).mp h'
            simp only [isSomeOpt]
            constructor
            · intro _
              exact List.mem_cons.mpr (Or.inr htmem)
            · intro _; trivial

private def gsEqual_true_iff (a b : List Nat) :
    gsEqual a b = true ↔ a = b := by
  induction a generalizing b with
  | nil => cases b <;> simp [gsEqual]
  | cons x xs ih =>
      cases b with
      | nil => simp [gsEqual]
      | cons y ys =>
          simp only [gsEqual]
          by_cases hxy : x = y
          · rw [ite_eq_left hxy]
            rw [ih]
            constructor
            · intro h; rw [hxy, h]
            · intro h; cases h; rfl
          · rw [ite_eq_right hxy]
            constructor
            · intro h; cases h
            · intro h
              injection h with hhead _
              exact False.elim (hxy hhead)

private def gsIsSorted_cons2 (x y : Nat) (rest : List Nat) :
    gsIsSorted (x :: y :: rest) = true ↔
      x ≤ y ∧ gsIsSorted (y :: rest) = true := by
  simp only [gsIsSorted]
  by_cases h : y < x
  · rw [ite_eq_left h]
    constructor
    · intro hc; exact Bool.noConfusion hc
    · intro hh; omega
  · rw [ite_eq_right h]
    constructor
    · intro hh; exact ⟨by omega, hh⟩
    · intro hh; exact hh.2

private def gsRepeat_mem (items : List Nat) (n : Nat) (z : Nat) :
    z ∈ gsRepeat items n ↔ n > 0 ∧ z ∈ items := by
  induction n with
  | zero => simp [gsRepeat]
  | succ n ih =>
      simp only [gsRepeat, List.mem_append, ih]
      constructor
      · intro h
        rcases h with hz | ⟨_, hz⟩
        · exact ⟨Nat.zero_lt_succ n, hz⟩
        · exact ⟨Nat.zero_lt_succ n, hz⟩
      · intro h
        rcases h with ⟨_, hz⟩
        exact Or.inl hz

private def gsRepeat_len (items : List Nat) (n : Nat) :
    (gsRepeat items n).length = n * items.length := by
  induction n with
  | zero => simp [gsRepeat]
  | succ n ih =>
      simp only [gsRepeat, List.length_append, ih]
      rw [Nat.succ_mul]
      omega

private def gsRev_append (a b : List Nat) :
    gsRev (a ++ b) = gsRev b ++ gsRev a := by
  induction a with
  | nil => simp [gsRev]
  | cons x xs ih =>
      simp only [List.cons_append, gsRev]
      rw [ih]
      simp only [List.append_assoc]

private def gsRev_len (l : List Nat) : (gsRev l).length = l.length := by
  induction l with
  | nil => simp [gsRev]
  | cons x xs ih =>
      simp only [gsRev, List.length_append, ih, List.length_cons, List.length_nil]

private def gsRev_mem (l : List Nat) (z : Nat) :
    z ∈ gsRev l ↔ z ∈ l := by
  induction l with
  | nil => simp [gsRev]
  | cons x xs ih =>
      simp only [gsRev, List.mem_append, List.mem_singleton, ih]
      constructor
      · intro h
        rcases h with h | h
        · exact List.mem_cons_of_mem x h
        · exact List.mem_cons.mpr (Or.inl h)
      · intro h
        rcases List.mem_cons.mp h with rfl | h
        · exact Or.inr rfl
        · exact Or.inl h

private def gsRev_rev (l : List Nat) : gsRev (gsRev l) = l := by
  induction l with
  | nil => simp [gsRev]
  | cons x xs ih =>
      simp only [gsRev]
      rw [gsRev_append]
      simp [gsRev, ih]

theorem goslices_compact_contract (l : List Nat) (z : Nat) :
    gsCompact [] = [] ∧
    gsCompact [z] = [z] ∧
    gsCompact [1, 1, 2, 2, 1] = [1, 2, 1] ∧
    gsCompact [1, 1, 1] = [1] ∧
    gsCompact [1, 2, 3] = [1, 2, 3] ∧
    (z ∈ gsCompact l ↔ z ∈ l) ∧
    (gsCompact l).length ≤ l.length ∧
    GsNoAdj (gsCompact l) ∧
    GsNoAdj [] ∧
    GsNoAdj [z] := by
  refine ⟨rfl, rfl, by decide, by decide, by decide, ?_, ?_, ?_, trivial, trivial⟩
  · exact gsCompact_mem l z
  · exact gsCompact_len_le l
  · exact gsCompact_noAdj l

theorem goslices_compare_contract (a b : List Nat) (x y : Nat) (xs ys : List Nat) :
    gsCompare [] [] = 0 ∧
    gsCompare [] (x :: xs) = -1 ∧
    gsCompare (x :: xs) [] = 1 ∧
    gsCompare (x :: xs) (y :: ys) =
      (if x < y then -1 else if y < x then 1 else gsCompare xs ys) ∧
    (gsCompare a b = 0 ↔ a = b) ∧
    gsCompare a a = 0 ∧
    gsCompare [1, 2] [1, 3] = -1 ∧
    gsCompare [1, 2] [1, 2] = 0 ∧
    gsCompare [1] [1, 2] = -1 ∧
    gsCompare [2] [1, 2] = 1 ∧
    gsCompare [1, 3] [1, 2, 9] = 1 ∧
    gsMinInt 3 5 = 3 ∧ gsMinInt 5 3 = 3 := by
  refine ⟨rfl, rfl, rfl, rfl, ?_, ?_, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide⟩
  · exact gsCompare_eq_zero a b
  · exact (gsCompare_eq_zero a a).mpr rfl

theorem goslices_concat_contract (parts : List (List Nat)) (p : List Nat)
    (ps : List (List Nat)) (z : Nat) :
    gsConcat [] = [] ∧
    gsConcat (p :: ps) = p ++ gsConcat ps ∧
    gsConcat [[1, 2], [3], [], [4, 5]] = [1, 2, 3, 4, 5] ∧
    (z ∈ gsConcat parts ↔ ∃ q, q ∈ parts ∧ z ∈ q) ∧
    (gsConcat parts).length = gsSum (parts.map List.length) := by
  refine ⟨rfl, rfl, by decide, ?_, ?_⟩
  · exact gsConcat_mem parts z
  · exact gsConcat_len parts

theorem goslices_contains_index_contract (l : List Nat) (t i : Nat) :
    (gsContains l t = true ↔ t ∈ l) ∧
    (gsIndex? l t = none ↔ t ∉ l) ∧
    (isSomeOpt (gsIndex? l t) = true ↔ t ∈ l) ∧
    (gsIndex? l t = some i → i < l.length ∧ lnth? l i = some t) ∧
    gsContains [] 1 = false ∧
    gsContains [1, 2, 3] 2 = true ∧
    gsContains [1, 2, 3] 9 = false ∧
    gsIndex? [1, 2, 3] 2 = some 1 ∧
    gsIndex? [1, 2, 1] 1 = some 0 ∧
    gsIndex? [1, 2, 3] 9 = none ∧
    lnth? [10, 20, 30] 1 = some 20 ∧
    lnth? [10, 20, 30] 3 = none := by
  refine ⟨gsContains_true_iff l t, gsIndex?_none_iff l t,
    gsIndex?_some_iff_mem l t, ?_, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide⟩
  intro h
  exact gsIndex?_some_spec l t i h

theorem goslices_equal_contract (a b : List Nat) :
    (gsEqual a b = true ↔ a = b) ∧
    gsEqual a a = true ∧
    (gsEqual a b = true ↔ gsEqual b a = true) ∧
    gsEqual [] [] = true ∧
    gsEqual [1, 2] [1, 2] = true ∧
    gsEqual [1, 2] [2, 1] = false := by
  refine ⟨gsEqual_true_iff a b, (gsEqual_true_iff a a).mpr rfl, ?_,
    rfl, by decide, by decide⟩
  constructor
  · intro h
    exact (gsEqual_true_iff b a).mpr ((gsEqual_true_iff a b).mp h).symm
  · intro h
    exact (gsEqual_true_iff a b).mpr ((gsEqual_true_iff b a).mp h).symm

theorem goslices_is_sorted_contract (x y : Nat) (rest : List Nat) :
    gsIsSorted [] = true ∧
    gsIsSorted [x] = true ∧
    (gsIsSorted (x :: y :: rest) = true ↔
      x ≤ y ∧ gsIsSorted (y :: rest) = true) ∧
    gsIsSorted [1, 2, 2, 3] = true ∧
    gsIsSorted [1, 3, 2] = false ∧
    gsIsSorted [3, 2, 1] = false ∧
    (gsIsSorted (x :: y :: rest) = true → x ≤ y) := by
  refine ⟨rfl, rfl, gsIsSorted_cons2 x y rest, by decide, by decide, by decide, ?_⟩
  intro h
  exact ((gsIsSorted_cons2 x y rest).mp h).1

theorem goslices_repeat_contract (items : List Nat) (n : Nat) (z : Nat) :
    gsRepeat items 0 = [] ∧
    gsRepeat items 1 = items ∧
    gsRepeat [1, 2] 2 = [1, 2, 1, 2] ∧
    (z ∈ gsRepeat items n ↔ n > 0 ∧ z ∈ items) ∧
    (gsRepeat items n).length = n * items.length ∧
    gsRepeat [] n = [] := by
  refine ⟨rfl, by simp [gsRepeat], by decide, ?_, ?_, ?_⟩
  · exact gsRepeat_mem items n z
  · exact gsRepeat_len items n
  · induction n with
    | zero => rfl
    | succ n ih => simp [gsRepeat, ih]

theorem goslices_reverse_contract (l : List Nat) (z : Nat) :
    gsRev [] = [] ∧
    gsRev [1, 2, 3] = [3, 2, 1] ∧
    (z ∈ gsRev l ↔ z ∈ l) ∧
    (gsRev l).length = l.length ∧
    gsRev (gsRev l) = l := by
  refine ⟨rfl, by decide, gsRev_mem l z, gsRev_len l, gsRev_rev l⟩

end GoSlicesMoreG

/-! ## `golog.x` — quote escaping, printf-style message formatting,
    Sprint and Sprintln spacing -/

namespace GoLogMoreG

/-- Per-character Go log quoting (`golog_quote`, `golog.x:78-101`). -/
def glQuoteChar (c : Nat) : List Nat :=
  if c = 34 then strC "\\\""
  else if c = 92 then strC "\\\\"
  else if c = 10 then strC "\\n"
  else if c = 13 then strC "\\r"
  else if c = 9 then strC "\\t"
  else [c]

/-- Quoted body concatenation. -/
def glQuoteBody : List Nat → List Nat
  | [] => []
  | c :: cs => glQuoteChar c ++ glQuoteBody cs

/-- `golog_quote`: surrounding double quotes plus per-character escapes. -/
def glQuote (text : List Nat) : List Nat :=
  34 :: (glQuoteBody text ++ [34])

/-- `golog_format_message` (`golog.x:103-139`); arguments are pre-rendered
    texts (the source's `any` stringification is abstracted). -/
def glFormatAux : List Nat → List (List Nat) → List Nat
  | [], _ => []
  | c :: rest, args =>
      if c = 37 then
        match rest with
        | [] => [37]
        | spec :: more =>
            if spec = 37 then 37 :: glFormatAux more args
            else if spec = 118 ∨ spec = 115 ∨ spec = 100 ∨ spec = 102 ∨ spec = 113 then
              match args with
              | [] => [37, 33, spec] ++ glFormatAux more []
              | a :: as =>
                  (if spec = 113 then glQuote a else a) ++ glFormatAux more as
            else 37 :: glFormatAux (spec :: more) args
      else c :: glFormatAux rest args

/-- Argument carrier for Sprint/Sprintln distinguishing string values. -/
structure GlVal where
  text : List Nat
  isStr : Bool

/-- Sprint spacing after the first operand. -/
def glSprintFrom (prevStr : Bool) : List GlVal → List Nat
  | [] => []
  | x :: xs =>
      (if (!prevStr) && (!x.isStr) then [32] else []) ++
        x.text ++ glSprintFrom x.isStr xs

/-- `golog_sprint` (`golog.x:141-156`): inserts a space only between two
    adjacent non-string operands. -/
def glSprint : List GlVal → List Nat
  | [] => []
  | x :: xs => x.text ++ glSprintFrom x.isStr xs

/-- Sprintln tail after the first operand. -/
def glSprintlnRest : List GlVal → List Nat
  | [] => []
  | x :: xs => 32 :: (x.text ++ glSprintlnRest xs)

/-- `golog_sprintln` (`golog.x:158-169`): spaces between all operands. -/
def glSprintln : List GlVal → List Nat
  | [] => []
  | x :: xs => x.text ++ glSprintlnRest xs

private def glQuote_len_char (c : Nat) :
    1 ≤ (glQuoteChar c).length ∧ (glQuoteChar c).length ≤ 2 := by
  by_cases h1 : c = 34
  · rw [h1]; decide
  · by_cases h2 : c = 92
    · rw [h2]; decide
    · by_cases h3 : c = 10
      · rw [h3]; decide
      · by_cases h4 : c = 13
        · rw [h4]; decide
        · by_cases h5 : c = 9
          · rw [h5]; decide
          · simp [glQuoteChar, h1, h2, h3, h4, h5]

private def glFormat_no_percent (fmt : List Nat) (args : List (List Nat))
    (h : 37 ∉ fmt) : glFormatAux fmt args = fmt := by
  induction fmt with
  | nil => rfl
  | cons c cs ih =>
      have hc : c ≠ 37 := by
        intro hh
        exact h (by rw [hh]; exact List.mem_cons.mpr (Or.inl rfl))
      have hrest : 37 ∉ cs := by
        intro hm
        exact h (List.mem_cons.mpr (Or.inr hm))
      rw [glFormatAux.eq_def]
      simp [hc, ih hrest]

theorem golog_quote_contract :
    glQuote [] = [34, 34] ∧
    glQuote [97, 98, 99] = [34, 97, 98, 99, 34] ∧
    glQuote [34] = [34, 92, 34, 34] ∧
    glQuote [92] = [34, 92, 92, 34] ∧
    glQuote [10] = [34, 92, 110, 34] ∧
    glQuote [13] = [34, 92, 114, 34] ∧
    glQuote [9] = [34, 92, 116, 34] ∧
    glQuote [65, 10, 66] = [34, 65, 92, 110, 66, 34] ∧
    (∀ c, 1 ≤ (glQuoteChar c).length ∧ (glQuoteChar c).length ≤ 2) := by
  refine ⟨rfl, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, glQuote_len_char⟩

theorem golog_format_message_contract (fmt : List Nat)
    (args : List (List Nat)) (a b s1 s2 : List Nat) :
    glFormatAux [] [] = [] ∧
    glFormatAux [112, 108, 97, 105, 110] [a] = [112, 108, 97, 105, 110] ∧
    glFormatAux [49, 48, 48, 37, 37] [] = [49, 48, 48, 37] ∧
    glFormatAux [37, 115, 33] [s1] = s1 ++ [33] ∧
    glFormatAux [37, 118, 45, 37, 100] [s1, s2] = s1 ++ [45] ++ s2 ∧
    glFormatAux [37, 113] [s1] = glQuote s1 ∧
    glFormatAux [37, 115] [] = [37, 33, 115] ∧
    glFormatAux [37, 122] [] = [37, 122] ∧
    glFormatAux [37] [] = [37] ∧
    glFormatAux [37, 115] [a, b] = a ∧
    glFormatAux [37, 102] [s1] = s1 ∧
    (37 ∉ fmt → glFormatAux fmt args = fmt) := by
  refine ⟨rfl, ?_, by decide, ?_, ?_, ?_, by decide, by decide, rfl,
    ?_, ?_, glFormat_no_percent fmt args⟩
  · simp [glFormatAux.eq_def]
  · simp [glFormatAux.eq_def]
  · simp [glFormatAux.eq_def]
  · simp [glFormatAux.eq_def]
  · simp [glFormatAux.eq_def]
  · simp [glFormatAux.eq_def]

theorem golog_sprint_sprintln_contract (x y : List Nat) :
    glSprint [] = [] ∧
    glSprint [{ text := x, isStr := false }] = x ∧
    glSprint [{ text := x, isStr := false }, { text := y, isStr := false }] =
      x ++ [32] ++ y ∧
    glSprint [{ text := x, isStr := true }, { text := y, isStr := false }] =
      x ++ y ∧
    glSprint [{ text := x, isStr := false }, { text := y, isStr := true }] =
      x ++ y ∧
    glSprint [{ text := x, isStr := true }, { text := y, isStr := true }] =
      x ++ y ∧
    glSprintln [] = [] ∧
    glSprintln [{ text := x, isStr := false }] = x ∧
    glSprintln [{ text := x, isStr := true }, { text := y, isStr := true }] =
      x ++ [32] ++ y ∧
    glSprintln [{ text := x, isStr := false }, { text := y, isStr := false }] =
      x ++ [32] ++ y := by
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, rfl, ?_, ?_, ?_⟩ <;>
    simp [glSprint, glSprintFrom, glSprintln, glSprintlnRest]

end GoLogMoreG

namespace GoTokenMoreG

/-! ## `gotoken.x` — token name table, categories, lookup, positions, line tables -/

def gtNameStrings : List String := [
  "ILLEGAL", "EOF", "COMMENT", "", "IDENT", "INT", "FLOAT", "IMAG",
  "CHAR", "STRING", "", "", "+", "-", "*", "/",
  "%", "&", "|", "^", "<<", ">>", "&^", "+=",
  "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=",
  ">>=", "&^=", "&&", "||", "<-", "++", "--", "==",
  "<", ">", "=", "!", "!=", "<=", ">=", ":=",
  "...", "(", "[", "{", ",", ".", ")", "]",
  "}", ";", ":", "", "", "break", "case", "chan",
  "const", "continue", "default", "defer", "else", "fallthrough", "for", "func",
  "go", "goto", "if", "import", "interface", "map", "package", "range",
  "return", "select", "struct", "switch", "type", "var", "", "",
  "~"
]

def gtName? (tok : Nat) : Option String :=
  match gtNameStrings[tok]? with
  | some "" => none
  | some s => some s
  | none => none

theorem gotoken_token_name_table_contract :
    gtNameStrings.length = 89 ∧
    gtName? 0 = some "ILLEGAL" ∧
    gtName? 1 = some "EOF" ∧
    gtName? 2 = some "COMMENT" ∧
    gtName? 4 = some "IDENT" ∧
    gtName? 5 = some "INT" ∧
    gtName? 6 = some "FLOAT" ∧
    gtName? 7 = some "IMAG" ∧
    gtName? 8 = some "CHAR" ∧
    gtName? 9 = some "STRING" ∧
    gtName? 12 = some "+" ∧
    gtName? 22 = some "&^" ∧
    gtName? 33 = some "&^=" ∧
    gtName? 47 = some ":=" ∧
    gtName? 48 = some "..." ∧
    gtName? 49 = some "(" ∧
    gtName? 50 = some "[" ∧
    gtName? 51 = some "{" ∧
    gtName? 52 = some "," ∧
    gtName? 56 = some "}" ∧
    gtName? 61 = some "break" ∧
    gtName? 69 = some "fallthrough" ∧
    gtName? 85 = some "var" ∧
    gtName? 88 = some "~" := by decide

theorem gotoken_token_name_unnamed_contract :
    gtName? 3 = none ∧ gtName? 10 = none ∧ gtName? 11 = none ∧
    gtName? 59 = none ∧ gtName? 60 = none ∧ gtName? 86 = none ∧
    gtName? 87 = none := by decide

theorem gotoken_token_name_out_of_range (tok : Nat) (h : 89 ≤ tok) :
    gtName? tok = none := by
  have hlen : gtNameStrings.length = 89 := by decide
  unfold gtName?
  rw [List.getElem?_eq_none (by omega)]

def gtIsLiteral (tok : Nat) : Bool := decide (3 < tok ∧ tok < 10)
def gtIsOperator (tok : Nat) : Bool := decide ((11 < tok ∧ tok < 59) ∨ tok = 88)
def gtIsKeyword (tok : Nat) : Bool := decide (60 < tok ∧ tok < 86)

theorem gotoken_token_is_literal_contract (tok : Nat) :
    gtIsLiteral tok = true ↔ 3 < tok ∧ tok < 10 := by
  simp [gtIsLiteral]

theorem gotoken_token_is_operator_contract (tok : Nat) :
    gtIsOperator tok = true ↔ (11 < tok ∧ tok < 59) ∨ tok = 88 := by
  simp [gtIsOperator]

theorem gotoken_token_is_keyword_contract (tok : Nat) :
    gtIsKeyword tok = true ↔ 60 < tok ∧ tok < 86 := by
  simp [gtIsKeyword]

theorem gotoken_token_categories_examples :
    gtIsLiteral 4 = true ∧ gtIsLiteral 9 = true ∧ gtIsLiteral 3 = false ∧
    gtIsLiteral 10 = false ∧ gtIsLiteral 12 = false ∧ gtIsLiteral 80 = false ∧
    gtIsOperator 12 = true ∧ gtIsOperator 22 = true ∧ gtIsOperator 88 = true ∧
    gtIsOperator 59 = false ∧ gtIsOperator 60 = false ∧ gtIsOperator 4 = false ∧
    gtIsKeyword 61 = true ∧ gtIsKeyword 85 = true ∧ gtIsKeyword 60 = false ∧
    gtIsKeyword 86 = false ∧ gtIsKeyword 12 = false := by decide

theorem gotoken_token_categories_disjoint (tok : Nat) :
    (gtIsLiteral tok = true → gtIsOperator tok = false) ∧
    (gtIsLiteral tok = true → gtIsKeyword tok = false) ∧
    (gtIsOperator tok = true → gtIsKeyword tok = false) := by
  unfold gtIsLiteral gtIsOperator gtIsKeyword
  refine ⟨?_, ?_, ?_⟩
  · intro hl
    rw [decide_eq_false_iff_not]
    intro ho
    have hl' := of_decide_eq_true hl
    rcases ho with ⟨h1, h2⟩ | h3 <;> omega
  · intro hl
    rw [decide_eq_false_iff_not]
    intro hk
    have hl' := of_decide_eq_true hl
    rcases hk with ⟨h1, h2⟩
    omega
  · intro ho
    rw [decide_eq_false_iff_not]
    intro hk
    have ho' := of_decide_eq_true ho
    rcases ho' with ⟨h1, h2⟩ | h3 <;>
      (rcases hk with ⟨h3, h4⟩; omega)

def gtPrecedence (tok : Nat) : Nat :=
  if tok = 35 then 1
  else if tok = 34 then 2
  else if tok = 39 ∨ tok = 44 ∨ tok = 40 ∨ tok = 45 ∨ tok = 41 ∨ tok = 46 then 3
  else if tok = 12 ∨ tok = 13 ∨ tok = 18 ∨ tok = 19 then 4
  else if tok = 14 ∨ tok = 15 ∨ tok = 16 ∨ tok = 20 ∨ tok = 21 ∨ tok = 17 ∨ tok = 22 then 5
  else 0

theorem gotoken_token_precedence_examples :
    gtPrecedence 35 = 1 ∧ gtPrecedence 34 = 2 ∧ gtPrecedence 39 = 3 ∧
    gtPrecedence 44 = 3 ∧ gtPrecedence 40 = 3 ∧ gtPrecedence 45 = 3 ∧
    gtPrecedence 41 = 3 ∧ gtPrecedence 46 = 3 ∧ gtPrecedence 12 = 4 ∧
    gtPrecedence 13 = 4 ∧ gtPrecedence 18 = 4 ∧ gtPrecedence 19 = 4 ∧
    gtPrecedence 14 = 5 ∧ gtPrecedence 15 = 5 ∧ gtPrecedence 16 = 5 ∧
    gtPrecedence 20 = 5 ∧ gtPrecedence 21 = 5 ∧ gtPrecedence 17 = 5 ∧
    gtPrecedence 22 = 5 ∧ gtPrecedence 0 = 0 ∧ gtPrecedence 43 = 0 ∧
    gtPrecedence 88 = 0 := by decide

theorem gotoken_token_precedence_bound (tok : Nat) : gtPrecedence tok ≤ 5 := by
  unfold gtPrecedence
  split
  · omega
  · split
    · omega
    · split
      · omega
      · split
        · omega
        · split
          · omega
          · omega

def gtKeywords : List (List Nat × Nat) :=
  [(strC "break", 61), (strC "case", 62), (strC "chan", 63), (strC "const", 64),
   (strC "continue", 65), (strC "default", 66), (strC "defer", 67), (strC "else", 68),
   (strC "fallthrough", 69), (strC "for", 70), (strC "func", 71), (strC "go", 72),
   (strC "goto", 73), (strC "if", 74), (strC "import", 75), (strC "interface", 76),
   (strC "map", 77), (strC "package", 78), (strC "range", 79), (strC "return", 80),
   (strC "select", 81), (strC "struct", 82), (strC "switch", 83), (strC "type", 84),
   (strC "var", 85)]

def gtLookup (ident : List Nat) : Nat :=
  match gtKeywords.find? (fun p => p.1 == ident) with
  | some p => p.2
  | none => 4

theorem gotoken_lookup_contract :
    gtLookup (strC "break") = 61 ∧ gtLookup (strC "case") = 62 ∧
    gtLookup (strC "chan") = 63 ∧ gtLookup (strC "const") = 64 ∧
    gtLookup (strC "continue") = 65 ∧ gtLookup (strC "default") = 66 ∧
    gtLookup (strC "defer") = 67 ∧ gtLookup (strC "else") = 68 ∧
    gtLookup (strC "fallthrough") = 69 ∧ gtLookup (strC "for") = 70 ∧
    gtLookup (strC "func") = 71 ∧ gtLookup (strC "go") = 72 ∧
    gtLookup (strC "goto") = 73 ∧ gtLookup (strC "if") = 74 ∧
    gtLookup (strC "import") = 75 ∧ gtLookup (strC "interface") = 76 ∧
    gtLookup (strC "map") = 77 ∧ gtLookup (strC "package") = 78 ∧
    gtLookup (strC "range") = 79 ∧ gtLookup (strC "return") = 80 ∧
    gtLookup (strC "select") = 81 ∧ gtLookup (strC "struct") = 82 ∧
    gtLookup (strC "switch") = 83 ∧ gtLookup (strC "type") = 84 ∧
    gtLookup (strC "var") = 85 := by decide

theorem gotoken_lookup_unknown :
    gtLookup (strC "foo") = 4 ∧ gtLookup (strC "") = 4 ∧
    gtLookup (strC "Break") = 4 ∧ gtLookup (strC "ifx") = 4 ∧
    gtLookup [105, 102] = 74 := by decide

def gtIsKeywordName (name : List Nat) : Bool := gtLookup name != 4

theorem gotoken_is_keyword_name_examples :
    gtIsKeywordName (strC "package") = true ∧
    gtIsKeywordName (strC "x") = false ∧
    gtIsKeywordName (strC "fallthrough") = true ∧
    gtIsKeywordName (strC "fall") = false := by decide

theorem gotoken_is_keyword_name_iff (name : List Nat) :
    gtIsKeywordName name = true ↔ gtLookup name ≠ 4 := by
  unfold gtIsKeywordName
  simp

def gtPosValid (p : Nat) : Bool := decide (p ≠ 0)
def gtPositionValid (line : Nat) : Bool := decide (0 < line)

theorem gotoken_pos_is_valid_contract (p : Nat) :
    gtPosValid p = true ↔ p ≠ 0 := by
  simp [gtPosValid]

theorem gotoken_pos_is_valid_examples :
    gtPosValid 0 = false ∧ gtPosValid 1 = true ∧ gtPosValid 70 = true := by decide

theorem gotoken_position_is_valid_contract (line : Nat) :
    gtPositionValid line = true ↔ 0 < line := by
  simp [gtPositionValid]

def gtClamp (size offset : Int) : Int :=
  if offset < 0 then 0
  else if offset > size then size
  else offset

theorem gotoken_file_fix_offset_bounds (size offset : Int) (hs : 0 ≤ size) :
    0 ≤ gtClamp size offset ∧ gtClamp size offset ≤ size := by
  unfold gtClamp
  by_cases h1 : offset < 0
  · simp [h1]; omega
  · by_cases h2 : offset > size
    · simp [h1, h2]; omega
    · simp [h1, h2]; omega

theorem gotoken_file_fix_offset_in_range (size offset : Int) (h1 : 0 ≤ offset)
    (h2 : offset ≤ size) : gtClamp size offset = offset := by
  unfold gtClamp
  have hn1 : ¬ offset < 0 := by omega
  have hn2 : ¬ offset > size := by omega
  simp [hn1, hn2]

theorem gotoken_file_fix_offset_negative (size offset : Int) (h : offset < 0) :
    gtClamp size offset = 0 := by
  simp [gtClamp, h]

theorem gotoken_file_fix_offset_above (size offset : Int) (hs : 0 ≤ size) (h : offset > size) :
    gtClamp size offset = size := by
  unfold gtClamp
  have hn : ¬ offset < 0 := by omega
  simp [hn, h]

theorem gotoken_file_fix_offset_idempotent (size offset : Int) (hs : 0 ≤ size) :
    gtClamp size (gtClamp size offset) = gtClamp size offset := by
  unfold gtClamp
  by_cases h1 : offset < 0
  · have hsz : ¬ size < 0 := by omega
    simp [h1, hsz]
  · by_cases h2 : offset > size
    · have hsz : ¬ size < 0 := by omega
      have hsz2 : ¬ size > size := by omega
      simp [h1, h2, hsz, hsz2]
    · simp [h1, h2]

theorem gotoken_file_fix_offset_examples :
    gtClamp 10 (-1) = 0 ∧ gtClamp 10 0 = 0 ∧ gtClamp 10 3 = 3 ∧
    gtClamp 10 10 = 10 ∧ gtClamp 10 20 = 10 := by decide

def gtFilePos (base size offset : Int) : Int := base + gtClamp size offset
def gtFileOffset (base size p : Int) : Int := gtClamp size (p - base)

theorem gotoken_file_pos_bounds (base size offset : Int) (hb : 0 ≤ base) (hs : 0 ≤ size) :
    base ≤ gtFilePos base size offset ∧ gtFilePos base size offset ≤ base + size := by
  unfold gtFilePos
  have h := gotoken_file_fix_offset_bounds size offset hs
  omega

theorem gotoken_file_pos_offset_roundtrip (base size offset : Int) (hs : 0 ≤ size) :
    gtFileOffset base size (gtFilePos base size offset) = gtClamp size offset := by
  unfold gtFileOffset gtFilePos
  have h : base + gtClamp size offset - base = gtClamp size offset := by omega
  rw [h, gotoken_file_fix_offset_idempotent size offset hs]

theorem gotoken_file_offset_pos_roundtrip (base size p : Int) (hb : 0 ≤ base) (hs : 0 ≤ size)
    (hp : base ≤ p ∧ p ≤ base + size) :
    gtFilePos base size (gtFileOffset base size p) = p := by
  unfold gtFilePos gtFileOffset
  have h0 : 0 ≤ p - base := by omega
  have h1 : p - base ≤ size := by omega
  rw [gotoken_file_fix_offset_idempotent size (p - base) hs]
  rw [gotoken_file_fix_offset_in_range size (p - base) h0 h1]
  omega

def gtValidLines (size : Nat) : List Nat → Bool
  | [] => true
  | a :: [] => decide (a < size)
  | a :: b :: rest => decide (a < size) && decide (a < b) && gtValidLines size (b :: rest)

theorem gotoken_file_set_lines_valid_contract (size a b : Nat) (rest : List Nat) :
    gtValidLines size [] = true ∧
    (gtValidLines size [a] = true ↔ a < size) ∧
    (gtValidLines size (a :: b :: rest) = true ↔
      a < size ∧ a < b ∧ gtValidLines size (b :: rest) = true) := by
  simp [gtValidLines, and_assoc]

def gtSetLines (size : Nat) (lines : List Nat) : Option (List Nat) :=
  if gtValidLines size lines = true then some lines else none

theorem gotoken_file_set_lines_contract (size : Nat) (lines : List Nat) :
    gtSetLines size lines = some lines ↔ gtValidLines size lines = true := by
  unfold gtSetLines
  by_cases h : gtValidLines size lines = true <;> simp [h]

theorem gotoken_file_set_lines_examples :
    gtSetLines 10 [] = some [] ∧ gtSetLines 10 [0, 3, 9] = some [0, 3, 9] ∧
    gtSetLines 10 [0, 5, 5] = none ∧ gtSetLines 10 [0, 10] = none ∧
    gtSetLines 10 [3, 2] = none ∧ gtSetLines 0 [1] = none := by decide

def gtLast? : List Nat → Option Nat
  | [] => none
  | a :: [] => some a
  | _ :: b :: rest => gtLast? (b :: rest)

def gtLastLt (lines : List Nat) (offset : Nat) : Bool :=
  match gtLast? lines with
  | none => true
  | some last => decide (last < offset)

def gtAddLine (size : Nat) (lines : List Nat) (offset : Nat) : List Nat :=
  if gtLastLt lines offset && decide (offset < size) then lines ++ [offset] else lines

theorem gotoken_file_add_line_contract (size : Nat) (lines : List Nat) (offset : Nat)
    (hl : gtLastLt lines offset = true) (hs : offset < size) :
    gtAddLine size lines offset = lines ++ [offset] := by
  unfold gtAddLine
  have hb : (gtLastLt lines offset && decide (offset < size)) = true := by
    simp [hl, hs]
  simp [hb]

theorem gotoken_file_add_line_noop (size : Nat) (lines : List Nat) (offset : Nat)
    (h : gtLastLt lines offset = false ∨ size ≤ offset) :
    gtAddLine size lines offset = lines := by
  unfold gtAddLine
  have hb : (gtLastLt lines offset && decide (offset < size)) = false := by
    rcases h with hf | hle
    · simp [hf]
    · have hns : ¬ offset < size := by omega
      simp [hns]
  simp [hb]

theorem gotoken_file_add_line_examples :
    gtAddLine 10 [] 3 = [3] ∧
    gtAddLine 10 [0, 4] 7 = [0, 4, 7] ∧
    gtAddLine 10 [0, 4] 4 = [0, 4] ∧
    gtAddLine 10 [0, 4] 3 = [0, 4] ∧
    gtAddLine 10 [0, 4] 10 = [0, 4] := by decide

theorem gotoken_file_add_line_length (size : Nat) (lines : List Nat) (offset : Nat)
    (hl : gtLastLt lines offset = true) (hs : offset < size) :
    (gtAddLine size lines offset).length = lines.length + 1 := by
  rw [gotoken_file_add_line_contract size lines offset hl hs]
  simp

def gtLineStartsAux : List Nat → Nat → Option Nat → List Nat
  | [], _, _ => []
  | b :: bs, offset, line =>
      (match line with
       | some l => [l]
       | none => []) ++
      gtLineStartsAux bs (offset + 1) (if b = 10 then some (offset + 1) else none)

def gtLineStarts (bytes : List Nat) : List Nat :=
  gtLineStartsAux bytes 0 (some 0)

theorem gotoken_line_starts_examples :
    gtLineStarts [] = [] ∧
    gtLineStarts [97, 98] = [0] ∧
    gtLineStarts [10] = [0] ∧
    gtLineStarts [97, 10, 98] = [0, 2] ∧
    gtLineStarts [10, 10] = [0, 1] ∧
    gtLineStarts [10, 10, 10] = [0, 1, 2] := by decide

theorem gotoken_line_starts_aux_no_newline_none (bytes : List Nat) (offset : Nat)
    (h : 10 ∉ bytes) : gtLineStartsAux bytes offset none = [] := by
  induction bytes generalizing offset with
  | nil => rfl
  | cons b bs ih =>
      have hb : b ≠ 10 := by
        intro hh
        exact h (by rw [hh]; exact List.mem_cons.mpr (Or.inl rfl))
      have hrest : 10 ∉ bs := by
        intro hh
        exact h (List.mem_cons.mpr (Or.inr hh))
      simp [gtLineStartsAux, hb, ih (offset + 1) hrest]

theorem gotoken_line_starts_aux_no_newline_cons (b : Nat) (bs : List Nat) (offset : Nat)
    (line : Option Nat) (hb : b ≠ 10) (h : 10 ∉ bs) :
    gtLineStartsAux (b :: bs) offset line =
      (match line with | some l => [l] | none => []) := by
  simp [gtLineStartsAux, hb, gotoken_line_starts_aux_no_newline_none bs (offset + 1) h]

theorem gotoken_line_starts_no_newline (b : Nat) (bs : List Nat) (hb : b ≠ 10)
    (h : 10 ∉ bs) : gtLineStarts (b :: bs) = [0] := by
  unfold gtLineStarts
  simpa using gotoken_line_starts_aux_no_newline_cons b bs 0 (some 0) hb h

theorem gotoken_line_starts_zero_mem (bytes : List Nat) (h : bytes ≠ []) :
    0 ∈ gtLineStarts bytes := by
  unfold gtLineStarts
  cases bytes with
  | nil => contradiction
  | cons b bs => simp [gtLineStartsAux]

def gtLineStart? (base : Nat) (lines : List Nat) (line : Nat) : Option Nat :=
  if 1 ≤ line then
    if line ≤ lines.length then
      match lines[line - 1]? with
      | some off => some (base + off)
      | none => none
    else none
  else none

theorem gotoken_file_line_start_contract (base : Nat) (lines : List Nat) (line : Nat)
    (h1 : 1 ≤ line) (h2 : line ≤ lines.length) :
    gtLineStart? base lines line =
      (match lines[line - 1]? with
       | some off => some (base + off)
       | none => none) := by
  unfold gtLineStart?
  simp [h1, h2]

theorem gotoken_file_line_start_invalid_low (base : Nat) (lines : List Nat) (line : Nat)
    (h : line < 1) : gtLineStart? base lines line = none := by
  unfold gtLineStart?
  have hn : ¬ 1 ≤ line := by omega
  simp [hn]

theorem gotoken_file_line_start_invalid_high (base : Nat) (lines : List Nat) (line : Nat)
    (h : lines.length < line) : gtLineStart? base lines line = none := by
  unfold gtLineStart?
  by_cases h1 : 1 ≤ line
  · have h2 : ¬ line ≤ lines.length := by omega
    simp [h1, h2]
  · simp [h1]

theorem gotoken_file_line_start_examples :
    gtLineStart? 100 [0, 4, 9] 1 = some 100 ∧
    gtLineStart? 100 [0, 4, 9] 2 = some 104 ∧
    gtLineStart? 100 [0, 4, 9] 3 = some 109 ∧
    gtLineStart? 100 [0, 4, 9] 0 = none ∧
    gtLineStart? 100 [0, 4, 9] 4 = none := by decide

end GoTokenMoreG

namespace GoStrconvMoreG

def gscFormatBool (b : Bool) : String := if b then "true" else "false"

theorem gostrconv_format_bool_contract :
    gscFormatBool true = "true" ∧ gscFormatBool false = "false" := by decide

def gscRangeCheck (v : Int) (bit : Nat) : Bool :=
  if bit = 0 then true
  else if bit < 8 ∨ bit > 64 then false
  else if bit = 64 then true
  else
    let lim : Int := ((2 ^ (bit - 1) : Nat) : Int)
    decide (-lim ≤ v ∧ v < lim)

theorem gostrconv_range_check_zero (v : Int) : gscRangeCheck v 0 = true := by
  simp [gscRangeCheck]

theorem gostrconv_range_check_64 (v : Int) : gscRangeCheck v 64 = true := by
  simp [gscRangeCheck]

theorem gostrconv_range_check_invalid_bits (v : Int) (bit : Nat)
    (h1 : 1 ≤ bit) (h2 : bit < 8 ∨ 64 < bit) : gscRangeCheck v bit = false := by
  unfold gscRangeCheck
  have h0 : ¬ bit = 0 := by omega
  have h64 : ¬ bit = 64 := by omega
  simp [h0, h2, h64]

theorem gostrconv_range_check_bounded_iff (v : Int) (bit : Nat)
    (h1 : 8 ≤ bit) (h2 : bit ≤ 63) :
    gscRangeCheck v bit = true ↔
      -( ((2 ^ (bit - 1) : Nat) : Int) ) ≤ v ∧ v < ((2 ^ (bit - 1) : Nat) : Int) := by
  unfold gscRangeCheck
  have h0 : ¬ bit = 0 := by omega
  have hlt : ¬ (bit < 8 ∨ bit > 64) := by omega
  have h64 : ¬ bit = 64 := by omega
  simp [h0, hlt, h64]

theorem gostrconv_range_check_examples :
    gscRangeCheck 127 8 = true ∧ gscRangeCheck (-128) 8 = true ∧
    gscRangeCheck 128 8 = false ∧ gscRangeCheck (-129) 8 = false ∧
    gscRangeCheck 32767 16 = true ∧ gscRangeCheck (-32768) 16 = true ∧
    gscRangeCheck 32768 16 = false ∧ gscRangeCheck 0 7 = false ∧
    gscRangeCheck 0 65 = false ∧ gscRangeCheck 1000000 64 = true := by decide

def gscParseBool (s : String) : Option Bool :=
  if s = "1" ∨ s = "t" ∨ s = "T" ∨ s = "true" ∨ s = "TRUE" ∨ s = "True" then some true
  else if s = "0" ∨ s = "f" ∨ s = "F" ∨ s = "false" ∨ s = "FALSE" ∨ s = "False" then some false
  else none

theorem gostrconv_parse_bool_true_contract :
    gscParseBool "1" = some true ∧ gscParseBool "t" = some true ∧
    gscParseBool "T" = some true ∧ gscParseBool "true" = some true ∧
    gscParseBool "TRUE" = some true ∧ gscParseBool "True" = some true := by decide

theorem gostrconv_parse_bool_false_contract :
    gscParseBool "0" = some false ∧ gscParseBool "f" = some false ∧
    gscParseBool "F" = some false ∧ gscParseBool "false" = some false ∧
    gscParseBool "FALSE" = some false ∧ gscParseBool "False" = some false := by decide

theorem gostrconv_parse_bool_invalid_contract :
    gscParseBool "" = none ∧ gscParseBool "yes" = none ∧
    gscParseBool "no" = none ∧ gscParseBool "True " = none ∧
    gscParseBool "tRuE" = none ∧ gscParseBool "2" = none := by decide

theorem gostrconv_parse_bool_none_iff (s : String) :
    gscParseBool s = none ↔
      ¬ (s = "1" ∨ s = "t" ∨ s = "T" ∨ s = "true" ∨ s = "TRUE" ∨ s = "True") ∧
      ¬ (s = "0" ∨ s = "f" ∨ s = "F" ∨ s = "false" ∨ s = "FALSE" ∨ s = "False") := by
  unfold gscParseBool
  by_cases h1 : s = "1" ∨ s = "t" ∨ s = "T" ∨ s = "true" ∨ s = "TRUE" ∨ s = "True"
  · simp [h1]
  · by_cases h2 : s = "0" ∨ s = "f" ∨ s = "F" ∨ s = "false" ∨ s = "FALSE" ∨ s = "False"
    · simp [h1, h2]
    · simp [h1, h2]

def gscHexDigit (value : Nat) (upper : Bool) : Nat :=
  let d := value % 16
  if d < 10 then 48 + d
  else if upper then 65 + (d - 10)
  else 97 + (d - 10)

theorem gostrconv_hex_digit_examples :
    gscHexDigit 0 false = 48 ∧ gscHexDigit 9 false = 57 ∧
    gscHexDigit 10 false = 97 ∧ gscHexDigit 15 false = 102 ∧
    gscHexDigit 16 false = 48 ∧ gscHexDigit 31 false = 102 ∧
    gscHexDigit 0 true = 48 ∧ gscHexDigit 10 true = 65 ∧
    gscHexDigit 15 true = 70 ∧ gscHexDigit 18 false = 50 ∧
    gscHexDigit 18 true = 50 := by decide

theorem gostrconv_hex_digit_bound (value : Nat) (upper : Bool) :
    gscHexDigit value upper < 103 := by
  unfold gscHexDigit
  have hmod : value % 16 < 16 := Nat.mod_lt _ (by decide)
  by_cases h1 : value % 16 < 10
  · simp [h1]; omega
  · by_cases h2 : upper
    · simp [h1, h2]; omega
    · simp [h1, h2]; omega

theorem gostrconv_hex_digit_range (value : Nat) (upper : Bool) :
    (48 ≤ gscHexDigit value upper ∧ gscHexDigit value upper ≤ 57) ∨
    (if upper then 65 ≤ gscHexDigit value upper ∧ gscHexDigit value upper ≤ 70
     else 97 ≤ gscHexDigit value upper ∧ gscHexDigit value upper ≤ 102) := by
  unfold gscHexDigit
  have hmod : value % 16 < 16 := Nat.mod_lt _ (by decide)
  by_cases h1 : value % 16 < 10
  · simp [h1]; omega
  · by_cases h2 : upper
    · simp [h1, h2]; omega
    · simp [h1, h2]; omega

theorem gostrconv_hex_digit_add16 (value : Nat) (upper : Bool) :
    gscHexDigit (value + 16) upper = gscHexDigit value upper := by
  unfold gscHexDigit
  simp [Nat.add_mod]

theorem gostrconv_hex_digit_roundtrip_examples :
    gscHexDigit 0 true = 48 ∧ gscHexDigit 1 true = 49 ∧
    gscHexDigit 2 true = 50 ∧ gscHexDigit 3 true = 51 ∧
    gscHexDigit 4 true = 52 ∧ gscHexDigit 5 true = 53 ∧
    gscHexDigit 6 true = 54 ∧ gscHexDigit 7 true = 55 ∧
    gscHexDigit 8 true = 56 ∧ gscHexDigit 9 true = 57 ∧
    gscHexDigit 10 true = 65 ∧ gscHexDigit 11 true = 66 ∧
    gscHexDigit 12 true = 67 ∧ gscHexDigit 13 true = 68 ∧
    gscHexDigit 14 true = 69 ∧ gscHexDigit 15 true = 70 ∧
    gscHexDigit 0 false = 48 ∧ gscHexDigit 10 false = 97 ∧
    gscHexDigit 15 false = 102 := by decide

def gscHexVal (c : Nat) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then (c : Int) - 48
  else if 97 ≤ c ∧ c ≤ 102 then (c : Int) - 87
  else if 65 ≤ c ∧ c ≤ 70 then (c : Int) - 55
  else -1

theorem gostrconv_hex_val_examples :
    gscHexVal 48 = 0 ∧ gscHexVal 57 = 9 ∧ gscHexVal 97 = 10 ∧
    gscHexVal 102 = 15 ∧ gscHexVal 65 = 10 ∧ gscHexVal 70 = 15 := by decide

theorem gostrconv_hex_val_invalid_examples :
    gscHexVal 47 = -1 ∧ gscHexVal 58 = -1 ∧ gscHexVal 96 = -1 ∧
    gscHexVal 103 = -1 ∧ gscHexVal 64 = -1 ∧ gscHexVal 71 = -1 ∧
    gscHexVal 0 = -1 := by decide

theorem gostrconv_hex_val_range (c : Nat) :
    0 ≤ gscHexVal c ∧ gscHexVal c < 16 ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) ∨ (65 ≤ c ∧ c ≤ 70) := by
  unfold gscHexVal
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · have h2 : ¬ (97 ≤ c ∧ c ≤ 102) := by omega
    have h3 : ¬ (65 ≤ c ∧ c ≤ 70) := by omega
    simp [h1, h2, h3]; omega
  · by_cases h2 : 97 ≤ c ∧ c ≤ 102
    · have h3 : ¬ (65 ≤ c ∧ c ≤ 70) := by omega
      simp [h1, h2, h3]; omega
    · by_cases h3 : 65 ≤ c ∧ c ≤ 70
      · simp [h1, h2, h3]; omega
      · simp [h1, h2, h3]

def gscBadBackquote (c : Nat) : Bool :=
  decide (c = 96 ∨ c = 13 ∨ c = 127 ∨ (c < 32 ∧ c ≠ 9) ∨ c = 65533)

def gscCanBackquote : List Nat → Bool
  | [] => true
  | c :: cs => (!gscBadBackquote c) && gscCanBackquote cs

theorem gostrconv_can_backquote_char_contract (c : Nat) :
    gscBadBackquote c = true ↔
      c = 96 ∨ c = 13 ∨ c = 127 ∨ (c < 32 ∧ c ≠ 9) ∨ c = 65533 := by
  simp [gscBadBackquote]

theorem gostrconv_can_backquote_contract (cs : List Nat) :
    gscCanBackquote cs = true ↔ ∀ c ∈ cs, gscBadBackquote c = false := by
  induction cs with
  | nil => simp [gscCanBackquote]
  | cons c cs ih =>
      by_cases hc : gscBadBackquote c = false
      · have h1 : gscCanBackquote (c :: cs) = gscCanBackquote cs := by
          simp [gscCanBackquote, hc]
        rw [h1, ih]
        constructor
        · intro h d hd
          rcases List.mem_cons.mp hd with rfl | hd
          · exact hc
          · exact h d hd
        · intro h
          exact fun d hd => h d (List.mem_cons.mpr (Or.inr hd))
      · have hc_true : gscBadBackquote c = true := by
          cases h : gscBadBackquote c <;> simp_all
        have h1 : gscCanBackquote (c :: cs) = false := by
          simp [gscCanBackquote, hc_true]
        rw [h1]
        constructor
        · intro h; exact absurd h (by simp)
        · intro h
          have := h c (List.mem_cons.mpr (Or.inl rfl))
          simp [hc_true] at this

theorem gostrconv_can_backquote_examples :
    gscCanBackquote [] = true ∧
    gscCanBackquote (strC "abc") = true ∧
    gscCanBackquote [97, 9, 98] = true ∧
    gscCanBackquote [97, 10, 98] = false ∧
    gscCanBackquote [97, 96, 98] = false ∧
    gscCanBackquote [97, 13, 98] = false ∧
    gscCanBackquote [97, 127, 98] = false ∧
    gscCanBackquote [65533] = false ∧
    gscCanBackquote [31] = false ∧
    gscCanBackquote [32] = true := by decide

def gscSimpleEscape (c : Nat) : Option Nat :=
  match c with
  | 97 => some 7
  | 98 => some 8
  | 102 => some 12
  | 110 => some 10
  | 114 => some 13
  | 116 => some 9
  | 118 => some 11
  | 92 => some 92
  | 34 => some 34
  | 39 => some 39
  | _ => none

theorem gostrconv_simple_escape_contract :
    gscSimpleEscape 97 = some 7 ∧ gscSimpleEscape 98 = some 8 ∧
    gscSimpleEscape 102 = some 12 ∧ gscSimpleEscape 110 = some 10 ∧
    gscSimpleEscape 114 = some 13 ∧ gscSimpleEscape 116 = some 9 ∧
    gscSimpleEscape 118 = some 11 ∧ gscSimpleEscape 92 = some 92 ∧
    gscSimpleEscape 34 = some 34 ∧ gscSimpleEscape 39 = some 39 ∧
    gscSimpleEscape 120 = none ∧ gscSimpleEscape 48 = none := by decide

end GoStrconvMoreG

namespace GoVersionMoreG

structure GvParts where
  major : List Nat
  minor : List Nat
  patch : List Nat
  kind : List Nat
  pre : List Nat
  valid : Bool
  deriving DecidableEq

def gvEmpty : GvParts := ⟨[], [], [], [], [], false⟩

def gvIsDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def gvTakeDigits : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
      if gvIsDigit c = true then
        let (ds, rest) := gvTakeDigits cs
        (c :: ds, rest)
      else ([], c :: cs)

def gvCutInt (text : List Nat) : Option (List Nat × List Nat) :=
  let (ds, rest) := gvTakeDigits text
  if ds = [] then none
  else
    match ds.head? with
    | some c =>
        if c = 48 ∧ ds.length ≠ 1 then none
        else some (ds, rest)
    | none => none

def gvListLt : List Nat → List Nat → Bool
  | [], [] => false
  | [], _ :: _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs =>
      if a < b then true
      else if b < a then false
      else gvListLt as bs

def gvDecimalCmp (a b : List Nat) : Int :=
  if a = b then 0
  else if a.length < b.length then -1
  else if a.length > b.length then 1
  else if gvListLt a b then -1
  else 1

def gvKindRank (kind : List Nat) : Nat :=
  if kind = [] then 4
  else if kind = strC "alpha" then 1
  else if kind = strC "beta" then 2
  else if kind = strC "rc" then 3
  else 0

def gvTakeKindAux : List Nat → List Nat → Option (List Nat × List Nat)
  | [], acc => if acc = [] then none else some (acc.reverse, [])
  | c :: cs, acc =>
      if 48 ≤ c ∧ c ≤ 57 then
        if acc = [] then none else some (acc.reverse, c :: cs)
      else if 97 ≤ c ∧ c ≤ 122 then gvTakeKindAux cs (c :: acc)
      else none

def gvTakeKind (cs : List Nat) : Option (List Nat × List Nat) := gvTakeKindAux cs []

def gvParseBody (text : List Nat) : GvParts :=
  match gvCutInt text with
  | none => gvEmpty
  | some (major, rest1) =>
      if rest1 = [] then ⟨major, strC "0", strC "0", [], [], true⟩
      else if rest1.head? ≠ some 46 then gvEmpty
      else
        match gvCutInt rest1.tail with
        | none => gvEmpty
        | some (minor, rest2) =>
            if rest2 = [] then
              if gvDecimalCmp minor (strC "21") < 0 then
                ⟨major, minor, strC "0", [], [], true⟩
              else
                ⟨major, minor, [], [], [], true⟩
            else if rest2.head? = some 46 then
              match gvCutInt rest2.tail with
              | none => gvEmpty
              | some (patch, rest3) =>
                  if rest3 = [] then ⟨major, minor, patch, [], [], true⟩ else gvEmpty
            else
              match gvTakeKind rest2 with
              | none => gvEmpty
              | some (kind, rest3) =>
                  if rest3 = [] then ⟨major, minor, [], kind, [], true⟩
                  else
                    match gvCutInt rest3 with
                    | none => gvEmpty
                    | some (pre, rest4) =>
                        if rest4 = [] then ⟨major, minor, [], kind, pre, true⟩ else gvEmpty

def gvSplitDash : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
      if c = 45 then ([], cs)
      else
        let (a, b) := gvSplitDash cs
        (c :: a, b)

def gvStrip (cs : List Nat) : List Nat :=
  match cs with
  | 103 :: 111 :: rest => (gvSplitDash rest).1
  | _ => []

def gvCompare (x y : List Nat) : Int :=
  let sx := gvStrip x
  let sy := gvStrip y
  if sx = [] ∧ sy = [] then 0
  else if sx = [] then -1
  else if sy = [] then 1
  else
    let vx := gvParseBody sx
    let vy := gvParseBody sy
    if vx.valid = false ∧ vy.valid = false then 0
    else if vx.valid = false then -1
    else if vy.valid = false then 1
    else
      let c1 := gvDecimalCmp vx.major vy.major
      if c1 ≠ 0 then c1
      else
        let c2 := gvDecimalCmp vx.minor vy.minor
        if c2 ≠ 0 then c2
        else
          let c3 := gvDecimalCmp vx.patch vy.patch
          if c3 ≠ 0 then c3
          else
            let kx := gvKindRank vx.kind
            let ky := gvKindRank vy.kind
            if kx < ky then -1
            else if kx > ky then 1
            else
              let c5 := gvDecimalCmp vx.pre vy.pre
              if c5 ≠ 0 then c5 else 0

def gvGoRest (x : List Nat) : Option (List Nat) :=
  match x with
  | c :: d :: rest => if c = 103 ∧ d = 111 then some rest else none
  | _ => none

def gvIsValid (x : List Nat) : Bool :=
  match gvGoRest x with
  | some _ => (gvParseBody (gvStrip x)).valid
  | none => false

def gvLang (x : List Nat) : List Nat :=
  match gvGoRest x with
  | some _ =>
      let v := gvParseBody (gvStrip x)
      if v.valid = false then []
      else if v.minor = [] then strC "go" ++ v.major
      else if v.major = strC "1" ∧ v.minor = strC "0" then strC "go1"
      else strC "go" ++ v.major ++ [46] ++ v.minor
  | none => []


theorem goversion_list_lt_irrefl (l : List Nat) : gvListLt l l = false := by
  induction l with
  | nil => rfl
  | cons a as ih =>
      simp [gvListLt, ih]

theorem goversion_cut_int_contract :
    gvCutInt [] = none ∧ gvCutInt (strC "abc") = none ∧
    gvCutInt (strC "0") = some (strC "0", []) ∧
    gvCutInt (strC "9x") = some (strC "9", strC "x") ∧
    gvCutInt (strC "12ab") = some (strC "12", strC "ab") ∧
    gvCutInt (strC "0.1") = some (strC "0", strC ".1") ∧
    gvCutInt (strC "00") = none ∧ gvCutInt (strC "01") = none ∧
    gvCutInt (strC "100") = some (strC "100", []) := by decide

theorem goversion_decimal_cmp_self (a : List Nat) : gvDecimalCmp a a = 0 := by
  simp [gvDecimalCmp]

theorem goversion_decimal_cmp_length_shorter (a b : List Nat)
    (hlen : a.length < b.length) : gvDecimalCmp a b = -1 := by
  have hab : a ≠ b := by intro h; subst h; omega
  unfold gvDecimalCmp
  simp [hab, hlen]

theorem goversion_decimal_cmp_length_longer (a b : List Nat)
    (hlen : b.length < a.length) : gvDecimalCmp a b = 1 := by
  have hab : a ≠ b := by intro h; subst h; omega
  have h1 : ¬ a.length < b.length := by omega
  unfold gvDecimalCmp
  simp [hab, h1, hlen]

theorem goversion_decimal_cmp_examples :
    gvDecimalCmp (strC "21") (strC "21") = 0 ∧
    gvDecimalCmp (strC "20") (strC "21") = -1 ∧
    gvDecimalCmp (strC "21") (strC "20") = 1 ∧
    gvDecimalCmp (strC "9") (strC "21") = -1 ∧
    gvDecimalCmp (strC "100") (strC "99") = 1 ∧
    gvDecimalCmp (strC "10") (strC "9") = 1 ∧
    gvDecimalCmp (strC "19") (strC "21") = -1 := by decide

theorem goversion_kind_rank_contract :
    gvKindRank [] = 4 ∧ gvKindRank (strC "alpha") = 1 ∧
    gvKindRank (strC "beta") = 2 ∧ gvKindRank (strC "rc") = 3 ∧
    gvKindRank (strC "x") = 0 ∧ gvKindRank (strC "RC") = 0 ∧
    gvKindRank (strC "alpha") < gvKindRank (strC "beta") ∧
    gvKindRank (strC "beta") < gvKindRank (strC "rc") ∧
    gvKindRank (strC "rc") < gvKindRank [] := by decide

theorem goversion_strip_contract :
    gvStrip (strC "go1.21.0") = strC "1.21.0" ∧
    gvStrip (strC "go1.22rc1") = strC "1.22rc1" ∧
    gvStrip (strC "go1.22.1-custom") = strC "1.22.1" ∧
    gvStrip (strC "go1-2-3") = strC "1" ∧
    gvStrip (strC "go") = [] ∧
    gvStrip (strC "go-custom") = [] ∧
    gvStrip (strC "") = [] ∧
    gvStrip (strC "g") = [] ∧
    gvStrip (strC "xgo1") = [] ∧
    gvStrip (strC "1.21") = [] := by decide

theorem goversion_parse_body_valid_contract :
    gvParseBody (strC "1") = ⟨strC "1", strC "0", strC "0", [], [], true⟩ ∧
    gvParseBody (strC "1.20") = ⟨strC "1", strC "20", strC "0", [], [], true⟩ ∧
    gvParseBody (strC "1.21") = ⟨strC "1", strC "21", [], [], [], true⟩ ∧
    gvParseBody (strC "1.99") = ⟨strC "1", strC "99", [], [], [], true⟩ ∧
    gvParseBody (strC "1.21.0") = ⟨strC "1", strC "21", strC "0", [], [], true⟩ ∧
    gvParseBody (strC "10.2.3") = ⟨strC "10", strC "2", strC "3", [], [], true⟩ ∧
    gvParseBody (strC "1.22rc2") = ⟨strC "1", strC "22", [], strC "rc", strC "2", true⟩ ∧
    gvParseBody (strC "1.22rc") = ⟨strC "1", strC "22", [], strC "rc", [], true⟩ ∧
    gvParseBody (strC "1.22beta1") = ⟨strC "1", strC "22", [], strC "beta", strC "1", true⟩ ∧
    gvParseBody (strC "1.22alpha") = ⟨strC "1", strC "22", [], strC "alpha", [], true⟩ ∧
    gvParseBody (strC "1.22x2") = ⟨strC "1", strC "22", [], strC "x", strC "2", true⟩ := by decide

theorem goversion_parse_body_invalid_contract :
    gvParseBody [] = gvEmpty ∧
    gvParseBody (strC "x") = gvEmpty ∧
    gvParseBody (strC "1.") = gvEmpty ∧
    gvParseBody (strC ".1") = gvEmpty ∧
    gvParseBody (strC "01") = gvEmpty ∧
    gvParseBody (strC "1.02") = gvEmpty ∧
    gvParseBody (strC "1.21.03") = gvEmpty ∧
    gvParseBody (strC "1.22.3.4") = gvEmpty ∧
    gvParseBody (strC "1.22RC2") = gvEmpty ∧
    gvParseBody (strC "1.22rc02") = gvEmpty ∧
    gvParseBody (strC "1.22rc2x") = gvEmpty ∧
    gvParseBody (strC "1.22.rc") = gvEmpty ∧
    gvParseBody (strC "1.21.x") = gvEmpty ∧
    gvParseBody (strC "1.22 beta") = gvEmpty ∧
    gvParseBody (strC "go1.21") = gvEmpty := by decide

theorem goversion_compare_examples :
    gvCompare (strC "go1.21") (strC "go1.21") = 0 ∧
    gvCompare (strC "go1.21") (strC "go1.22") = -1 ∧
    gvCompare (strC "go1.22") (strC "go1.21") = 1 ∧
    gvCompare (strC "go1.21.0") (strC "go1.21") = 1 ∧
    gvCompare (strC "go1.21") (strC "go1.21.0") = -1 ∧
    gvCompare (strC "go1.22alpha1") (strC "go1.22beta1") = -1 ∧
    gvCompare (strC "go1.22beta1") (strC "go1.22rc1") = -1 ∧
    gvCompare (strC "go1.22rc1") (strC "go1.22rc2") = -1 ∧
    gvCompare (strC "go1.22rc1") (strC "go1.22") = -1 ∧
    gvCompare (strC "go1.21rc2") (strC "go1.21beta1") = 1 ∧
    gvCompare (strC "go1.22.5") (strC "go1.22.10") = -1 ∧
    gvCompare (strC "go1.22.10") (strC "go1.22.2") = 1 ∧
    gvCompare (strC "go1.21.3-custom") (strC "go1.21.3") = 0 ∧
    gvCompare (strC "go1.21") (strC "go1.21x") = 1 ∧
    gvCompare (strC "foo") (strC "bar") = 0 ∧
    gvCompare (strC "go1.21") (strC "foo") = 1 ∧
    gvCompare (strC "foo") (strC "go1.21") = -1 ∧
    gvCompare (strC "go2") (strC "go1.99.99") = 1 ∧
    gvCompare (strC "go1.20") (strC "go1.21") = -1 := by decide

theorem goversion_is_valid_contract :
    gvIsValid (strC "go1.21.0") = true ∧
    gvIsValid (strC "go1") = true ∧
    gvIsValid (strC "go1.21") = true ∧
    gvIsValid (strC "go1.22rc1") = true ∧
    gvIsValid (strC "go1.22beta1-custom") = true ∧
    gvIsValid (strC "go1.20-custom") = true ∧
    gvIsValid (strC "") = false ∧
    gvIsValid (strC "go") = false ∧
    gvIsValid (strC "1.21") = false ∧
    gvIsValid (strC "g1.21") = false ∧
    gvIsValid (strC "go1.02") = false ∧
    gvIsValid (strC "go1.22RC1") = false ∧
    gvIsValid (strC "go1.22rc1x") = false ∧
    gvIsValid (strC "go1.22.1.2") = false ∧
    gvIsValid (strC "go1.22.0beta") = false := by decide

theorem goversion_lang_contract :
    gvLang (strC "go1.21.0") = strC "go1.21" ∧
    gvLang (strC "go1.21rc2") = strC "go1.21" ∧
    gvLang (strC "go1.20.5") = strC "go1.20" ∧
    gvLang (strC "go1") = strC "go1" ∧
    gvLang (strC "go1.0") = strC "go1" ∧
    gvLang (strC "go1.0.1") = strC "go1" ∧
    gvLang (strC "go2.0") = strC "go2.0" ∧
    gvLang (strC "go2") = strC "go2.0" ∧
    gvLang (strC "") = [] ∧
    gvLang (strC "go") = [] ∧
    gvLang (strC "foo") = [] ∧
    gvLang (strC "go1.021") = [] ∧
    gvLang (strC "go1.22RC1") = [] ∧
    gvLang (strC "go1.21.0-custom") = strC "go1.21" := by decide



theorem goversion_compare_self (x : List Nat) : gvCompare x x = 0 := by
  unfold gvCompare
  by_cases hs : gvStrip x = []
  · simp [hs]
  · by_cases hv : (gvParseBody (gvStrip x)).valid = false
    · simp [hs, hv]
    · have hv2 : ¬ (gvParseBody (gvStrip x)).valid = false := hv
      simp [hs, hv2, gvDecimalCmp]

theorem goversion_lang_of_valid (v : GvParts) (h : v.valid = true) :
    (if v.valid = false then []
      else if v.minor = [] then strC "go" ++ v.major
      else if v.major = strC "1" ∧ v.minor = strC "0" then strC "go1"
      else strC "go" ++ v.major ++ [46] ++ v.minor) ≠ [] := by
  rw [h]
  intro he
  by_cases hm : v.minor = []
  · simp [hm, strC] at he
  · by_cases h10 : v.major = strC "1" ∧ v.minor = strC "0"
    · simp [hm, h10, strC] at he
    · have h10' : ¬ (v.major = [49] ∧ v.minor = [48]) := by
        simpa [strC] using h10
      simp [hm, strC, h10'] at he

theorem goversion_lang_valid_nonempty (x : List Nat) (h : gvIsValid x = true) :
    gvLang x ≠ [] := by
  cases x with
  | nil => simp [gvIsValid, gvGoRest] at h
  | cons c xs =>
      cases xs with
      | nil => simp [gvIsValid, gvGoRest] at h
      | cons d rest =>
          by_cases hcd : c = 103 ∧ d = 111
          · rcases hcd with ⟨rfl, rfl⟩
            simp [gvIsValid, gvGoRest] at h
            unfold gvLang
            simp only [gvGoRest]
            exact goversion_lang_of_valid (gvParseBody (gvStrip (103 :: 111 :: rest))) h
          · have hnone : gvGoRest (c :: d :: rest) = none := by
              unfold gvGoRest
              simp [hcd]
            simp [gvIsValid, hnone] at h

end GoVersionMoreG

namespace GoStringsMoreG

def gReaderLen (total index : Nat) : Nat :=
  if total ≤ index then 0 else total - index

def gReaderSize (total : Nat) : Nat := total

theorem gostrings_reader_len_nonneg_le (total index : Nat) :
    gReaderLen total index ≤ total := by
  unfold gReaderLen
  by_cases h : total ≤ index
  · simp [h]
  · simp [h]

theorem gostrings_reader_len_exhausted (total index : Nat) (h : total ≤ index) :
    gReaderLen total index = 0 := by
  simp [gReaderLen, h]

theorem gostrings_reader_len_remaining (total index : Nat) (h : index < total) :
    gReaderLen total index = total - index := by
  unfold gReaderLen
  have hn : ¬ total ≤ index := by omega
  simp [hn]

theorem gostrings_reader_len_examples :
    gReaderLen 5 0 = 5 ∧ gReaderLen 5 2 = 3 ∧ gReaderLen 5 5 = 0 ∧
    gReaderLen 5 7 = 0 ∧ gReaderLen 0 0 = 0 := by decide

theorem gostrings_reader_size_contract (total index : Nat) :
    gReaderSize total = total ∧ gReaderLen total index + min index total = total := by
  constructor
  · rfl
  · unfold gReaderLen
    by_cases h : total ≤ index
    · simp [h]
    · simp [h]; omega

def gReaderBoundaryAt (data : List Nat) : Nat → Nat
  | 0 => 0
  | k + 1 =>
      if (match data[k + 1]? with
          | some b => (b &&& 192) == 128
          | none => false) = true then
        gReaderBoundaryAt data k
      else k + 1

def gReaderBoundary (data : List Nat) (offset : Nat) : Nat :=
  if offset = 0 then 0
  else if data.length ≤ offset then data.length
  else gReaderBoundaryAt data offset

theorem gostrings_reader_boundary_at_le (data : List Nat) (pos : Nat) :
    gReaderBoundaryAt data pos ≤ pos := by
  induction pos with
  | zero => simp [gReaderBoundaryAt]
  | succ k ih =>
      simp only [gReaderBoundaryAt]
      by_cases h : (match data[k + 1]? with
                    | some b => (b &&& 192) == 128
                    | none => false) = true
      · simp [h]
        omega
      · simp [h]

theorem gostrings_reader_boundary_zero (data : List Nat) :
    gReaderBoundary data 0 = 0 := by
  simp [gReaderBoundary]

theorem gostrings_reader_boundary_past_end (data : List Nat) (offset : Nat)
    (h : data.length ≤ offset) : gReaderBoundary data offset = data.length := by
  unfold gReaderBoundary
  by_cases h0 : offset = 0
  · subst h0
    have hl : data.length ≤ 0 := h
    have hlen0 : data.length = 0 := by omega
    simp [hlen0]
  · simp [h0, h]

theorem gostrings_reader_boundary_le (data : List Nat) (offset : Nat) :
    gReaderBoundary data offset ≤ offset := by
  unfold gReaderBoundary
  by_cases h0 : offset = 0
  · simp [h0]
  · by_cases hlen : data.length ≤ offset
    · simp [h0, hlen]
    · simp [h0, hlen]
      have h := gostrings_reader_boundary_at_le data offset
      omega

theorem gostrings_reader_boundary_at_stop (data : List Nat) (pos : Nat)
    (h : ∀ b, data[pos]? = some b → (b &&& 192) ≠ 128) :
    gReaderBoundaryAt data pos = pos := by
  cases pos with
  | zero => rfl
  | succ k =>
      simp only [gReaderBoundaryAt]
      by_cases hcond : (match data[k + 1]? with
                        | some b => (b &&& 192) == 128
                        | none => false) = true
      · cases hget : data[k + 1]? with
        | none => simp [hget] at hcond
        | some b =>
            simp [hget] at hcond
            exact absurd hcond (h b hget)
      · simp [hcond]

theorem gostrings_reader_boundary_start (data : List Nat) (offset : Nat)
    (hlen : offset < data.length)
    (hbyte : ∀ b, data[offset]? = some b → (b &&& 192) ≠ 128) :
    gReaderBoundary data offset = offset := by
  unfold gReaderBoundary
  by_cases h0 : offset = 0
  · simp [h0]
  · have hn : ¬ data.length ≤ offset := by omega
    simp [h0, hn]
    exact gostrings_reader_boundary_at_stop data offset hbyte

theorem gostrings_reader_boundary_examples :
    gReaderBoundary [97, 98, 99] 0 = 0 ∧
    gReaderBoundary [97, 98, 99] 1 = 1 ∧
    gReaderBoundary [97, 98, 99] 3 = 3 ∧
    gReaderBoundary [97, 98, 99] 5 = 3 ∧
    gReaderBoundary [195, 169] 1 = 0 ∧
    gReaderBoundary [195, 169] 2 = 2 ∧
    gReaderBoundary [226, 130, 172] 1 = 0 ∧
    gReaderBoundary [226, 130, 172] 2 = 0 ∧
    gReaderBoundary [226, 130, 172] 3 = 3 ∧
    gReaderBoundary [97, 195, 169, 98] 2 = 1 ∧
    gReaderBoundary [97, 195, 169, 98] 3 = 3 ∧
    gReaderBoundary [97, 195, 169, 98] 4 = 4 := by decide

def gDropPrefix : List Nat → List Nat → Option (List Nat)
  | [], rest => some rest
  | _ :: _, [] => none
  | a :: as, b :: bs => if a = b then gDropPrefix as bs else none

def gReplacerTry : List (List Nat) → List Nat → Option (List Nat × List Nat)
  | [], _ => none
  | old :: new :: rest, s =>
      if old = [] then gReplacerTry rest s
      else
        match gDropPrefix old s with
        | some rem => some (new, rem)
        | none => gReplacerTry rest s
  | [_], _ => none

def gReplacerReplaceFuel : Nat → List (List Nat) → List Nat → List Nat
  | 0, _, _ => []
  | _ + 1, _, [] => []
  | n + 1, pairs, c :: cs =>
      match gReplacerTry pairs (c :: cs) with
      | some (new, rem) => new ++ gReplacerReplaceFuel n pairs rem
      | none => c :: gReplacerReplaceFuel n pairs cs

def gReplacerReplace (pairs : List (List Nat)) (s : List Nat) : List Nat :=
  gReplacerReplaceFuel (s.length + 1) pairs s

theorem gostrings_replacer_no_pairs_aux (n : Nat) (s : List Nat) (h : s.length ≤ n) :
    gReplacerReplaceFuel n [] s = s := by
  induction n generalizing s with
  | zero =>
      have hs : s = [] := by cases s <;> simp at h ⊢
      subst hs
      simp [gReplacerReplaceFuel]
  | succ n ih =>
      cases s with
      | nil => simp [gReplacerReplaceFuel]
      | cons c cs =>
          have hcs : cs.length ≤ n := by simp at h; omega
          simp [gReplacerReplaceFuel, gReplacerTry]
          exact ih cs hcs

theorem gostrings_replacer_no_pairs (s : List Nat) :
    gReplacerReplace [] s = s := by
  unfold gReplacerReplace
  exact gostrings_replacer_no_pairs_aux (s.length + 1) s (by omega)

theorem gostrings_replacer_empty_string (pairs : List (List Nat)) :
    gReplacerReplace pairs [] = [] := by
  simp [gReplacerReplace, gReplacerReplaceFuel]

theorem gostrings_replacer_examples :
    gReplacerReplace [] (strC "abc") = strC "abc" ∧
    gReplacerReplace [strC "a", strC "X"] (strC "banana") = strC "bXnXnX" ∧
    gReplacerReplace [strC "an", strC "AN"] (strC "banana") = strC "bANANa" ∧
    gReplacerReplace [strC "aa", strC "c"] (strC "aaaaa") = strC "cca" ∧
    gReplacerReplace [strC "ab", strC "X", strC "a", strC "Y"] (strC "abab") = strC "XX" ∧
    gReplacerReplace [strC "", strC "!", strC "a", strC "b"] (strC "a") = strC "b" ∧
    gReplacerReplace [] [] = [] ∧
    gReplacerReplace [strC "x", strC "y"] [] = [] := by decide

def gMapCodes (f : Nat → Nat) : List Nat → List Nat
  | [] => []
  | c :: cs => f c :: gMapCodes f cs

def gMapSpecial (up low title : Nat → Nat) (which : Nat) (s : List Nat) : List Nat :=
  if which = 0 then gMapCodes up s
  else if which = 1 then gMapCodes low s
  else gMapCodes title s

theorem gostrings_map_special_dispatch (up low title : Nat → Nat) (s : List Nat) :
    gMapSpecial up low title 0 s = gMapCodes up s ∧
    gMapSpecial up low title 1 s = gMapCodes low s ∧
    (∀ w, w ≠ 0 → w ≠ 1 → gMapSpecial up low title w s = gMapCodes title s) := by
  unfold gMapSpecial
  refine ⟨?_, ?_, ?_⟩
  · simp
  · simp
  · intro w h0 h1
    have h0' : ¬ w = 0 := h0
    have h1' : ¬ w = 1 := h1
    simp [h0', h1']

theorem gostrings_map_codes_id (s : List Nat) :
    gMapCodes (fun x => x) s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [gMapCodes, ih]

theorem gostrings_map_codes_length (f : Nat → Nat) (s : List Nat) :
    (gMapCodes f s).length = s.length := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [gMapCodes, ih]

theorem gostrings_map_special_empty (up low title : Nat → Nat) (which : Nat) :
    gMapSpecial up low title which [] = [] := by
  unfold gMapSpecial gMapCodes
  by_cases h0 : which = 0
  · simp [h0]
  · by_cases h1 : which = 1
    · simp [h0, h1]
    · simp [h0, h1]

theorem gostrings_map_special_length (up low title : Nat → Nat) (which : Nat) (s : List Nat) :
    (gMapSpecial up low title which s).length = s.length := by
  unfold gMapSpecial
  by_cases h0 : which = 0
  · simp [h0, gostrings_map_codes_length]
  · by_cases h1 : which = 1
    · simp [h0, h1, gostrings_map_codes_length]
    · simp [h0, h1, gostrings_map_codes_length]

theorem gostrings_map_codes_congr (f g : Nat → Nat) (h : ∀ c, f c = g c)
    (s : List Nat) : gMapCodes f s = gMapCodes g s := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [gMapCodes, h c, ih]

theorem gostrings_map_special_id (up low title : Nat → Nat) (which : Nat) (s : List Nat)
    (hup : ∀ c, up c = c) (hlow : ∀ c, low c = c) (htitle : ∀ c, title c = c) :
    gMapSpecial up low title which s = s := by
  have hu : gMapCodes up s = s := by
    rw [gostrings_map_codes_congr up (fun x => x) hup s]
    exact gostrings_map_codes_id s
  have hl : gMapCodes low s = s := by
    rw [gostrings_map_codes_congr low (fun x => x) hlow s]
    exact gostrings_map_codes_id s
  have ht : gMapCodes title s = s := by
    rw [gostrings_map_codes_congr title (fun x => x) htitle s]
    exact gostrings_map_codes_id s
  unfold gMapSpecial
  by_cases h0 : which = 0
  · simp [h0, hu]
  · by_cases h1 : which = 1
    · simp [h0, h1, hl]
    · simp [h0, h1, ht]

theorem gostrings_map_special_examples :
    gMapSpecial (fun c => c + 1) (fun c => c + 2) (fun c => c + 3) 0 [1, 2] = [2, 3] ∧
    gMapSpecial (fun c => c + 1) (fun c => c + 2) (fun c => c + 3) 1 [1, 2] = [3, 4] ∧
    gMapSpecial (fun c => c + 1) (fun c => c + 2) (fun c => c + 3) 2 [1, 2] = [4, 5] ∧
    gMapSpecial (fun c => c + 1) (fun c => c + 2) (fun c => c + 3) 9 [1, 2] = [4, 5] := by decide

end GoStringsMoreG

end XDesign.Stdlib.CompatGoMoreG
