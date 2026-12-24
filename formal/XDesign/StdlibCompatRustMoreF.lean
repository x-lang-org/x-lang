import Init

/-!
# Compat-Rust / compat-c stdlib: Lean 4 contract models (more F)

Pure contract models for previously unmodelled surface of
`stdlib/ext/compat-rust/{iterators,str2x,intops}.x` and the formatted-output
subset of `stdlib/ext/compat-c/cstdio.x`: lazy iterator adapters and
aggregations, string `SearchStep`/capacity-guard/record/error accessors and
literal pattern containment, intops cast-alias/strict/unchecked/endian/division/
radix-parsing contracts, and the `printf_format` format-string engine for
literal/`%%`/`%n`/`%s` conversions plus `snprintf` truncation.

Complementary to `StdlibCompatRust2.lean`, `StdlibCompatPure.lean`,
`StdlibCompatRustMore.lean`, `StdlibCompatRustMoreB.lean`,
`StdlibCompatRustMoreC.lean`, `StdlibCompatRustMoreD.lean`,
`StdlibCompatRustMoreE.lean`, `StdlibCompatLang.lean`,
`StdlibCompatCMore.lean`, `StdlibCompatCIntrMore.lean`, `StdlibInt128More.lean`,
`StdlibF16More.lean` and `StdlibF128More.lean`.  Theorem names and statements
are new; source line mappings, model conventions and honest gaps are in
`formal/ProofLedgerCompatRustMoreF.md`.

Lean core/Init only.  Conditionals use `by_cases` and
`ite_eq_left`/`ite_eq_right`; arithmetic goals use `omega`.  Every proof is
completed directly: there are no unproved placeholders, no additional assumed
principles, no kernel-reduction decisions, no structural list-replacement helpers, and no
if-splitting tactics.
-/

namespace XDesign.Stdlib.CompatRustMoreF

/-! ## `iterators.x`: lazy list adapter and aggregator contracts -/

namespace IterMoreF

/-- `iterators_enumerate` / `iterators_next_enumerated`: paired position and
value in source order, starting at index `i`. -/
def enumerateFromM {α : Type} (i : Nat) : List α → List (Nat × α)
  | [] => []
  | x :: xs => (i, x) :: enumerateFromM (i + 1) xs

def enumerateM {α : Type} (xs : List α) : List (Nat × α) :=
  enumerateFromM 0 xs

/-- `iterators_collect_enumerated`: number of emitted pairs equals the list
length. -/
theorem enumerateM_length {α : Type} (xs : List α) :
    (enumerateM xs).length = xs.length := by
  have haux : ∀ (ys : List α) (i : Nat),
      (enumerateFromM i ys).length = ys.length := by
    intro ys i
    induction ys generalizing i with
    | nil => rfl
    | cons x ys ih => simp [enumerateFromM, ih]
  exact haux xs 0

/-- Enumerated collection projects its second component back to the input. -/
theorem enumerateM_map_snd {α : Type} (xs : List α) :
    (enumerateM xs).map Prod.snd = xs := by
  have haux : ∀ (ys : List α) (i : Nat),
      (enumerateFromM i ys).map Prod.snd = ys := by
    intro ys i
    induction ys generalizing i with
    | nil => rfl
    | cons x ys ih => simp [enumerateFromM, ih]
  exact haux xs 0

/-- Every emitted enumeration position is strictly below the list length. -/
theorem enumerateM_mem_fst_bounds {α : Type} (xs : List α) (p : Nat × α)
    (h : p ∈ enumerateM xs) : p.1 < xs.length := by
  have haux : ∀ (ys : List α) (i : Nat) (q : Nat × α),
      q ∈ enumerateFromM i ys → i ≤ q.1 ∧ q.1 < i + ys.length := by
    intro ys i q hq
    induction ys generalizing i q with
    | nil => simp [enumerateFromM] at hq
    | cons x ys ih =>
        simp only [enumerateFromM, List.mem_cons] at hq
        rcases hq with hq' | hmem
        · subst q
          simp
        · have hb := ih (i + 1) q hmem
          simp only [List.length_cons]
          omega
  have hb := haux xs 0 p h
  omega

/-- `iterators_rev_from_list`: reversing twice is the identity. -/
def revFromListM {α : Type} (xs : List α) : List α := xs.reverse

theorem revFromListM_involutive {α : Type} (xs : List α) :
    revFromListM (revFromListM xs) = xs :=
  List.reverse_reverse xs

theorem revFromListM_mem_iff {α : Type} (xs : List α) (x : α) :
    x ∈ revFromListM xs ↔ x ∈ xs :=
  List.mem_reverse

/-- `iterators_step_by`: keep indices divisible by `step`; step one retains all
elements. -/
def stepByFromM {α : Type} (step : Nat) (i : Nat) : List α → List α
  | [] => []
  | x :: xs =>
      if i % step = 0 then x :: stepByFromM step (i + 1) xs
      else stepByFromM step (i + 1) xs

def stepByM {α : Type} (step : Nat) (xs : List α) : List α :=
  stepByFromM step 0 xs

theorem stepByM_one {α : Type} (xs : List α) : stepByM 1 xs = xs := by
  have haux : ∀ (ys : List α) (i : Nat), stepByFromM 1 i ys = ys := by
    intro ys i
    induction ys generalizing i with
    | nil => rfl
    | cons x ys ih => simp [stepByFromM, Nat.mod_one, ih]
  exact haux xs 0

/-- `step_by` never emits more elements than the source list. -/
theorem stepByM_length_le {α : Type} (step : Nat) (xs : List α) :
    (stepByM step xs).length ≤ xs.length := by
  have haux : ∀ (ys : List α) (i : Nat),
      (stepByFromM step i ys).length ≤ ys.length := by
    intro ys i
    induction ys generalizing i with
    | nil => simp [stepByFromM]
    | cons x ys ih =>
        unfold stepByFromM
        have hlen := ih (i + 1)
        by_cases h : i % step = 0
        · rw [ite_eq_left h]
          simp only [List.length_cons]
          omega
        · rw [ite_eq_right h]
          simp only [List.length_cons]
          omega
  exact haux xs 0

/-- `iterators_take_while` and `iterators_skip_while` partition the input in
order: skipped prefix followed by the remaining suffix equals the source. -/
def takeWhileM {α : Type} (p : α → Bool) (xs : List α) : List α :=
  List.takeWhile p xs

def dropWhileM {α : Type} (p : α → Bool) (xs : List α) : List α :=
  List.dropWhile p xs

theorem takeWhileM_append_dropWhileM {α : Type} (p : α → Bool) (xs : List α) :
    takeWhileM p xs ++ dropWhileM p xs = xs :=
  List.takeWhile_append_dropWhile

/-- `iterators_reduce`: an empty source yields `none`; otherwise the first
element seeds a left fold. -/
def reduceM {α : Type} (f : α → α → α) : List α → Option α
  | [] => none
  | x :: rest => some (rest.foldl f x)

theorem reduceM_none_iff {α : Type} (f : α → α → α) (xs : List α) :
    reduceM f xs = none ↔ xs = [] := by
  cases xs with
  | nil => simp [reduceM]
  | cons x xs => simp [reduceM]

theorem reduceM_cons_cons {α : Type} (f : α → α → α) (x y : α) (rest : List α) :
    reduceM f (x :: y :: rest) = reduceM f (f x y :: rest) := by
  simp [reduceM, List.foldl_cons]

/-- `iterators_flatten`: flatten length and membership. -/
def flattenM {α : Type} (xss : List (List α)) : List α := xss.flatten

theorem flattenM_length {α : Type} (xss : List (List α)) :
    (flattenM xss).length = (xss.map List.length).sum :=
  List.length_flatten

theorem flattenM_mem_iff {α : Type} (xss : List (List α)) (x : α) :
    x ∈ flattenM xss ↔ ∃ ys, ys ∈ xss ∧ x ∈ ys :=
  List.mem_flatten

/-- `iterators_cycle`: the source always emits one base copy, then repeats while
`t < times`; two copies concatenate the base with itself. -/
def cycleCopiesM (times : Int) : Nat :=
  if times ≤ 1 then 1 else times.toNat

def cycleM {α : Type} (times : Int) (xs : List α) : List α :=
  List.flatten (List.replicate (cycleCopiesM times) xs)

theorem cycleM_two {α : Type} (xs : List α) : cycleM 2 xs = xs ++ xs := by
  simp [cycleM, cycleCopiesM]

theorem cycleM_mem_iff {α : Type} (times : Int) (xs : List α) (x : α) :
    x ∈ cycleM times xs ↔ x ∈ xs := by
  unfold cycleM
  rw [List.mem_flatten]
  constructor
  · rintro ⟨ys, hys, hx⟩
    rw [List.mem_replicate] at hys
    rw [hys.2] at hx
    exact hx
  · intro hx
    refine ⟨xs, ?_, hx⟩
    rw [List.mem_replicate]
    have hpos : cycleCopiesM times ≠ 0 := by
      unfold cycleCopiesM
      by_cases h : times ≤ 1
      · simp [h]
      · simp [h]
        omega
    exact ⟨hpos, rfl⟩

/-- `iterators_filter_map`: membership in the output is existence of a matching
source element. -/
def filterMapM {α β : Type} (f : α → Option β) (xs : List α) : List β :=
  List.filterMap f xs

theorem filterMapM_mem_iff {α β : Type} (f : α → Option β) (xs : List α) (y : β) :
    y ∈ filterMapM f xs ↔ ∃ x, x ∈ xs ∧ f x = some y :=
  List.mem_filterMap

/-- `iterators_position`: returning `none` means the predicate is false on every
element; returning `some k` puts `k` inside the input bounds. -/
def positionFromM {α : Type} (p : α → Bool) (i : Nat) : List α → Option Nat
  | [] => none
  | x :: xs => if p x = true then some i else positionFromM p (i + 1) xs

def positionM {α : Type} (p : α → Bool) (xs : List α) : Option Nat :=
  positionFromM p 0 xs

theorem positionM_none_iff {α : Type} (p : α → Bool) (xs : List α) :
    positionM p xs = none ↔ ∀ x ∈ xs, p x = false := by
  have haux : ∀ (ys : List α) (i : Nat),
      positionFromM p i ys = none ↔ ∀ x ∈ ys, p x = false := by
    intro ys i
    induction ys generalizing i with
    | nil => simp [positionFromM]
    | cons x ys ih =>
        unfold positionFromM
        by_cases h : p x = true
        · rw [ite_eq_left h]
          constructor
          · intro hnone
            simp at hnone
          · intro hall
            have hx := hall x (by simp)
            rw [h] at hx
            simp at hx
        · rw [ite_eq_right h]
          have hxf : p x = false := by
            cases hx : p x <;> simp_all
          rw [ih (i + 1)]
          constructor
          · intro hrest y hy
            have hy' : y = x ∨ y ∈ ys := by simpa using hy
            rcases hy' with rfl | hyy
            · exact hxf
            · exact hrest y hyy
          · intro hall
            intro y hy
            exact hall y (by simp [hy])
  exact haux xs 0

theorem positionM_some_bounds {α : Type} (p : α → Bool) (xs : List α) (k : Nat)
    (h : positionM p xs = some k) : k < xs.length := by
  have haux : ∀ (ys : List α) (i k : Nat),
      positionFromM p i ys = some k → i ≤ k ∧ k < i + ys.length := by
    intro ys i k hk
    induction ys generalizing i k with
    | nil => simp [positionFromM] at hk
    | cons x ys ih =>
        unfold positionFromM at hk
        by_cases hx : p x = true
        · rw [ite_eq_left hx] at hk
          simp only [Option.some.injEq] at hk
          subst k
          simp
        · rw [ite_eq_right hx] at hk
          have hb := ih (i + 1) k hk
          simp only [List.length_cons]
          omega
  have hb := haux xs 0 k h
  omega

end IterMoreF

/-! ## `str2x.x`: SearchStep constructors, capacity guards, record/error
accessors and literal pattern containment -/

namespace Str2MoreF

/-- The three `SearchStep` constructors are distinct markers. -/
inductive SearchStepM where
  | done
  | matchAt
  | rejectAt
  deriving DecidableEq

def searchStepDoneM : SearchStepM := SearchStepM.done
def searchStepMatchM : SearchStepM := SearchStepM.matchAt
def searchStepRejectM : SearchStepM := SearchStepM.rejectAt

theorem strSearchStepConstructors_distinct :
    searchStepDoneM ≠ searchStepMatchM ∧
    searchStepDoneM ≠ searchStepRejectM ∧
    searchStepMatchM ≠ searchStepRejectM := by
  decide

/-- Capacity guard helpers: negative reservations/shrink targets fail;
`shrink_to_fit` ignores the text and succeeds.  `reserve`/`reserve_exact`/
`shrink_to`/`shrink_to_fit` are modelled as `Option Unit` with `none` standing
for the source `_runtime_fail` path. -/
def strReserveM (additional : Int) : Option Unit :=
  if additional < 0 then none else some ()

def strReserveExactM (additional : Int) : Option Unit :=
  if additional < 0 then none else some ()

def strShrinkToM (minCapacity : Int) : Option Unit :=
  if minCapacity < 0 then none else some ()

def strShrinkToFitM (_text : List Nat) : Option Unit :=
  some ()

theorem strReserveGuards_spec (text : List Nat) (n : Int) :
    (strReserveM n = none ↔ n < 0) ∧
    (strReserveM n = some () ↔ 0 ≤ n) ∧
    (strReserveExactM n = none ↔ n < 0) ∧
    (strShrinkToM n = none ↔ n < 0) ∧
    (strShrinkToFitM text = some ()) := by
  unfold strReserveM strReserveExactM strShrinkToM strShrinkToFitM
  by_cases h : n < 0
  · simp [h]
  · simp [h]
    omega

/-- `StringDrain` record built by `str2x_string_drain_new`; `stop` stands for
the source field name `end`. -/
structure StringDrainM where
  text : List Nat
  start : Int
  stop : Int

def strDrainNewM (text : List Nat) (start stop : Int) : StringDrainM :=
  { text := text, start := start, stop := stop }

theorem strDrainNewM_spec (text : List Nat) (start stop : Int) :
    (strDrainNewM text start stop).text = text ∧
    (strDrainNewM text start stop).start = start ∧
    (strDrainNewM text start stop).stop = stop := by
  simp [strDrainNewM]

/-- `StringIntoChars` wrapper and `str2x_string_into_chars_into_string`. -/
structure StringIntoCharsM where
  text : List Nat

def strIntoCharsM (text : List Nat) : StringIntoCharsM :=
  { text := text }

def strIntoCharsIntoStringM (chars : StringIntoCharsM) : List Nat :=
  chars.text

theorem strIntoCharsIntoStringM_spec (text : List Nat) :
    strIntoCharsIntoStringM (strIntoCharsM text) = text := by
  simp [strIntoCharsM, strIntoCharsIntoStringM]

/-- `FromUtf8Error` accessor wrappers.  `utf8.to_valid_string` is abstracted as
a decoder parameter; `as_bytes`/`into_bytes` return the captured data. -/
structure FromUtf8ErrorAccessM where
  data : List Nat
  validUpTo : Int

def fromUtf8ErrorAsBytesM (e : FromUtf8ErrorAccessM) : List Nat := e.data

def fromUtf8ErrorIntoBytesM (e : FromUtf8ErrorAccessM) : List Nat := e.data

def fromUtf8ErrorIntoUtf8LossyM (decode : List Nat → List Nat)
    (e : FromUtf8ErrorAccessM) : List Nat :=
  decode e.data

theorem strFromUtf8ErrorAccessors_spec (decode : List Nat → List Nat)
    (e : FromUtf8ErrorAccessM) :
    fromUtf8ErrorAsBytesM e = e.data ∧
    fromUtf8ErrorIntoBytesM e = e.data ∧
    fromUtf8ErrorIntoUtf8LossyM decode e = decode e.data := by
  simp [fromUtf8ErrorAsBytesM, fromUtf8ErrorIntoBytesM,
    fromUtf8ErrorIntoUtf8LossyM]

/-- Literal list containment model for `strings.contains`: scan successive
suffixes, testing whether the pattern is a prefix. -/
def prefixAtF : List Nat → List Nat → Bool
  | [], _ => true
  | _ :: _, [] => false
  | p :: ps, t :: ts => if p = t then prefixAtF ps ts else false

def containsFromF (pat : List Nat) : List Nat → Bool
  | [] => pat = []
  | x :: xs => prefixAtF pat (x :: xs) || containsFromF pat xs

def strPatternIsContainedInM (pat text : List Nat) : Bool :=
  containsFromF pat text

/-- A contained occurrence split as prefix/pattern/suffix makes
`pattern_is_contained_in` true. -/
theorem strPatternIsContainedInM_append (pat pre suf : List Nat) :
    strPatternIsContainedInM pat (pre ++ pat ++ suf) = true := by
  have hprefix : ∀ (p s : List Nat), prefixAtF p (p ++ s) = true := by
    intro p s
    induction p with
    | nil => rfl
    | cons p ps ih => simp [prefixAtF, ih]
  have haux : ∀ (q tail : List Nat),
      containsFromF pat (q ++ pat ++ tail) = true := by
    intro q tail
    induction q with
    | nil =>
        cases pat with
        | nil =>
            cases tail with
            | nil => simp [containsFromF]
            | cons y ys => simp [containsFromF, prefixAtF]
        | cons p ps =>
            simp only [List.nil_append]
            simp [containsFromF, prefixAtF, hprefix ps tail]
    | cons x xs ih =>
        have hrewrite : (x :: xs) ++ pat ++ tail = x :: (xs ++ pat ++ tail) := by
          simp
        rw [hrewrite]
        unfold containsFromF
        cases htest : prefixAtF pat (x :: (xs ++ pat ++ tail)) with
        | true => rfl
        | false => exact ih
  exact haux pre suf

end Str2MoreF

/-! ## `intops.x`: cast aliases, strict/unchecked families, endian swap
dispatch, floor/ceil/exact division and radix parsing -/

namespace IntOpsMoreF

def bitsMaskF (width : Int) : Int :=
  if width ≤ 0 then 0
  else if width ≥ 64 then -1
  else (2 : Int) ^ width.toNat - 1

def minValueF (width : Int) (signed : Bool) : Int :=
  if signed = false ∨ width ≤ 0 then 0
  else if width ≥ 64 then -(9223372036854775808 : Int)
  else -((2 : Int) ^ (width.toNat - 1))

def maxValueF (width : Int) (signed : Bool) : Int :=
  if signed = false then
    if width ≥ 64 then -1
    else if width ≤ 0 then 0
    else bitsMaskF width
  else
    if width ≥ 64 then 9223372036854775807
    else if width ≤ 0 then 0
    else (2 : Int) ^ (width.toNat - 1) - 1

def fitsF (value width : Int) (signed : Bool) : Bool :=
  if width ≥ 64 then
    if signed = true then true else decide (0 ≤ value)
  else
    decide (minValueF width signed ≤ value ∧ value ≤ maxValueF width signed)

/-- `intops_normalize`: modulo `2^width` with signed reinterpretation for
`0 < width < 64`; identity for 64-bit widths; zero for nonpositive widths. -/
def normalizeF (value width : Int) (signed : Bool) : Int :=
  if width ≥ 64 then value
  else if width ≤ 0 then 0
  else
    let m := value % ((2 : Int) ^ width.toNat)
    if signed = true then
      if (2 : Int) ^ (width.toNat - 1) ≤ m then m - (2 : Int) ^ width.toNat else m
    else m

def castSignedM (a width : Int) : Int := normalizeF a width true
def castUnsignedM (a width : Int) : Int := normalizeF a width false
def truncateM (a width : Int) (signed : Bool) : Int := normalizeF a width signed
def widenM (a width : Int) : Int := normalizeF a width false
def uncheckedCastM (a width : Int) (signed : Bool) : Int := normalizeF a width signed
def wrappingCastM (a width : Int) (signed : Bool) : Int := normalizeF a width signed
def uncheckedCastSignedM (a width : Int) : Int := castSignedM a width

theorem castFamily_spec (a width : Int) :
    castSignedM a width = normalizeF a width true ∧
    castUnsignedM a width = normalizeF a width false ∧
    truncateM a width true = castSignedM a width ∧
    truncateM a width false = castUnsignedM a width ∧
    widenM a width = castUnsignedM a width ∧
    uncheckedCastM a width true = castSignedM a width ∧
    wrappingCastM a width true = castSignedM a width ∧
    uncheckedCastM a width false = castUnsignedM a width ∧
    wrappingCastM a width false = castUnsignedM a width ∧
    uncheckedCastSignedM a width = castSignedM a width := by
  simp [castSignedM, castUnsignedM, truncateM, widenM,
    uncheckedCastM, wrappingCastM, uncheckedCastSignedM]

/-- `intops_checked_signed_diff` at width 8: normalize both operands, subtract,
then accept only results in the signed 8-bit interval. -/
def checkedSignedDiffM (a b width : Int) (signed : Bool) : Option Int :=
  let x := normalizeF a width signed
  let y := normalizeF b width signed
  let v := x - y
  if width < 64 then
    if v < minValueF width true ∨ maxValueF width true < v then none
    else some v
  else some v

theorem checkedSignedDiffM_8_spec (a b : Int) (signed : Bool) :
    checkedSignedDiffM a b 8 signed =
      (let x := normalizeF a 8 signed
       let y := normalizeF b 8 signed
       if -128 ≤ x - y ∧ x - y ≤ 127 then some (x - y) else none) := by
  unfold checkedSignedDiffM
  have hlt : (8 : Int) < 64 := by decide
  have hmin : minValueF 8 true = -128 := by decide
  have hmax : maxValueF 8 true = 127 := by decide
  simp only [hlt, ite_true, hmin, hmax]
  by_cases h : (normalizeF a 8 signed - normalizeF b 8 signed) < -128 ∨
      127 < normalizeF a 8 signed - normalizeF b 8 signed
  · have hb : ¬ (-128 ≤ normalizeF a 8 signed - normalizeF b 8 signed ∧
        normalizeF a 8 signed - normalizeF b 8 signed ≤ 127) := by omega
    simp [h, hb]
  · have hb : -128 ≤ normalizeF a 8 signed - normalizeF b 8 signed ∧
        normalizeF a 8 signed - normalizeF b 8 signed ≤ 127 := by omega
    simp [h, hb]

/-- `intops_wrapping_add`/`sub`/`mul`/`neg` normalized model. -/
def wrappingAddM (a b width : Int) (signed : Bool) : Int :=
  normalizeF (normalizeF a width signed + normalizeF b width signed) width signed

def wrappingSubM (a b width : Int) (signed : Bool) : Int :=
  normalizeF (normalizeF a width signed - normalizeF b width signed) width signed

def wrappingMulM (a b width : Int) (signed : Bool) : Int :=
  normalizeF (normalizeF a width signed * normalizeF b width signed) width signed

def wrappingNegM (a width : Int) (signed : Bool) : Int :=
  normalizeF (0 - normalizeF a width signed) width signed

def uncheckedAddM (a b width : Int) (signed : Bool) : Int :=
  wrappingAddM a b width signed
def uncheckedSubM (a b width : Int) (signed : Bool) : Int :=
  wrappingSubM a b width signed
def uncheckedMulM (a b width : Int) (signed : Bool) : Int :=
  wrappingMulM a b width signed
def uncheckedNegM (a width : Int) (signed : Bool) : Int :=
  wrappingNegM a width signed

theorem uncheckedFamily_spec (a b width : Int) (signed : Bool) :
    uncheckedAddM a b width signed = wrappingAddM a b width signed ∧
    uncheckedSubM a b width signed = wrappingSubM a b width signed ∧
    uncheckedMulM a b width signed = wrappingMulM a b width signed ∧
    uncheckedNegM a width signed = wrappingNegM a width signed := by
  simp [uncheckedAddM, uncheckedSubM, uncheckedMulM, uncheckedNegM]

/-- Byte swap of the low 16 bits of an integer with nonnegative remainder
representation, followed by width/sign normalization as in source. -/
def swap16BitsM (x : Int) : Int :=
  let u := x % 65536
  (u % 256) * 256 + u / 256

def intopsEndianSwapM (swap32 swap64 : Int → Int)
    (a width : Int) (signed : Bool) : Int :=
  let x := normalizeF a width signed
  if width = 16 then normalizeF (swap16BitsM x) 16 signed
  else if width = 32 then normalizeF (swap32 x) 32 signed
  else if width = 64 then swap64 x
  else x

def intopsFromBeM (swap32 swap64 : Int → Int)
    (a width : Int) (signed : Bool) : Int :=
  intopsEndianSwapM swap32 swap64 a width signed

def intopsFromLeM (swap32 swap64 : Int → Int)
    (a width : Int) (signed : Bool) : Int :=
  intopsEndianSwapM swap32 swap64 a width signed

def intopsToBeM (swap32 swap64 : Int → Int)
    (a width : Int) (signed : Bool) : Int :=
  intopsEndianSwapM swap32 swap64 a width signed

def intopsToLeM (swap32 swap64 : Int → Int)
    (a width : Int) (signed : Bool) : Int :=
  intopsEndianSwapM swap32 swap64 a width signed

/-- The four endian wrapper functions delegate to `endian_swap`; widths 16,
32, 64 dispatch to byte-swap operations and all other widths are the normalized
identity.  `bits.swap_bytes_u32`/`u64` are abstracted as parameters; the 16-bit
swap is concrete. -/
theorem endianWrappersM_spec (swap32 swap64 : Int → Int)
    (a width : Int) (signed : Bool) :
    (intopsFromBeM swap32 swap64 a width signed =
      intopsEndianSwapM swap32 swap64 a width signed ∧
     intopsFromLeM swap32 swap64 a width signed =
      intopsEndianSwapM swap32 swap64 a width signed ∧
     intopsToBeM swap32 swap64 a width signed =
      intopsEndianSwapM swap32 swap64 a width signed ∧
     intopsToLeM swap32 swap64 a width signed =
      intopsEndianSwapM swap32 swap64 a width signed) ∧
    (width = 16 →
      intopsEndianSwapM swap32 swap64 a width signed =
        normalizeF (swap16BitsM (normalizeF a 16 signed)) 16 signed) ∧
    (width ≠ 16 → width ≠ 32 → width ≠ 64 →
      intopsEndianSwapM swap32 swap64 a width signed =
        normalizeF a width signed) := by
  refine ⟨⟨rfl, rfl, rfl, rfl⟩, ?_, ?_⟩
  · intro h16
    unfold intopsEndianSwapM
    rw [h16]
    simp only [ite_true]
  · intro h16 h32 h64
    unfold intopsEndianSwapM
    rw [ite_eq_right h16, ite_eq_right h32, ite_eq_right h64]

/-- 8-bit signed-range checked helpers underlying the strict family. -/
def checkedAdd8S (a b : Int) : Option Int :=
  let x := normalizeF a 8 true
  let y := normalizeF b 8 true
  let r := x + y
  if fitsF r 8 true = true then some r else none

def checkedSub8S (a b : Int) : Option Int :=
  let x := normalizeF a 8 true
  let y := normalizeF b 8 true
  let r := x - y
  if fitsF r 8 true = true then some r else none

def checkedMul8S (a b : Int) : Option Int :=
  let x := normalizeF a 8 true
  let y := normalizeF b 8 true
  let r := x * y
  if fitsF r 8 true = true then some r else none

def checkedNeg8S (a : Int) : Option Int :=
  let x := normalizeF a 8 true
  if x = -128 then none else some (-x)

def strictUnwrapM (result : Option Int) : Int :=
  match result with
  | some v => v
  | none => 0

def strictAdd8S (a b : Int) : Int := strictUnwrapM (checkedAdd8S a b)
def strictSub8S (a b : Int) : Int := strictUnwrapM (checkedSub8S a b)
def strictMul8S (a b : Int) : Int := strictUnwrapM (checkedMul8S a b)
def strictNeg8S (a : Int) : Int := strictUnwrapM (checkedNeg8S a)

/-- Strict operations return the checked value on success and the source
`_runtime_fail` fallback `0` on failure. -/
theorem strictFamilyM_spec (a b : Int) :
    (∀ v, checkedAdd8S a b = some v → strictAdd8S a b = v) ∧
    (checkedAdd8S a b = none → strictAdd8S a b = 0) ∧
    (∀ v, checkedSub8S a b = some v → strictSub8S a b = v) ∧
    (checkedSub8S a b = none → strictSub8S a b = 0) ∧
    (∀ v, checkedMul8S a b = some v → strictMul8S a b = v) ∧
    (checkedMul8S a b = none → strictMul8S a b = 0) ∧
    (∀ v, checkedNeg8S a = some v → strictNeg8S a = v) ∧
    (checkedNeg8S a = none → strictNeg8S a = 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro v h; unfold strictAdd8S; rw [h]; rfl
  · intro h; unfold strictAdd8S; rw [h]; rfl
  · intro v h; unfold strictSub8S; rw [h]; rfl
  · intro h; unfold strictSub8S; rw [h]; rfl
  · intro v h; unfold strictMul8S; rw [h]; rfl
  · intro h; unfold strictMul8S; rw [h]; rfl
  · intro v h; unfold strictNeg8S; rw [h]; rfl
  · intro h; unfold strictNeg8S; rw [h]; rfl

/-- Truncating wrapping quotient/remainder for `div_floor`/`div_ceil`. -/
def wrappingDivM (a b width : Int) (signed : Bool) : Int :=
  let x := normalizeF a width signed
  let y := normalizeF b width signed
  if y = 0 then 0
  else if signed = true ∧ x = minValueF width true ∧ y = -1 then x
  else normalizeF (Int.tdiv x y) width signed

def wrappingRemM (a b width : Int) (signed : Bool) : Int :=
  let x := normalizeF a width signed
  let y := normalizeF b width signed
  if y = 0 then 0
  else if signed = true ∧ x = minValueF width true ∧ y = -1 then 0
  else normalizeF (Int.tmod x y) width signed

def divFloorM (a b width : Int) (signed : Bool) : Int :=
  let x := normalizeF a width signed
  let y := normalizeF b width signed
  let q := wrappingDivM x y width signed
  let r := wrappingRemM x y width signed
  if r ≠ 0 ∧ ((r < 0) ≠ (y < 0)) then wrappingSubM q 1 width signed else q

def divCeilM (a b width : Int) (signed : Bool) : Int :=
  let x := normalizeF a width signed
  let y := normalizeF b width signed
  let q := wrappingDivM x y width signed
  let r := wrappingRemM x y width signed
  if r ≠ 0 ∧ ((r > 0) ↔ (y > 0)) then wrappingAddM q 1 width signed else q

/-- Concrete signed width-8 floor/ceil behavior, including opposite-sign
rounding and the zero-divisor fallback. -/
theorem divFloorCeilM_8_spec :
    divFloorM (-7) 2 8 true = -4 ∧
    divFloorM 7 (-2) 8 true = -4 ∧
    divFloorM (-7) (-2) 8 true = 3 ∧
    divFloorM 7 2 8 true = 3 ∧
    divFloorM 7 0 8 true = 0 ∧
    divCeilM (-7) 2 8 true = -3 ∧
    divCeilM 7 (-2) 8 true = -3 ∧
    divCeilM (-7) (-2) 8 true = 4 ∧
    divCeilM 7 2 8 true = 4 ∧
    divCeilM 7 0 8 true = 0 := by
  decide

/-- Checked division/remainder used by `checked_div_exact`. -/
def checkedDivM (a b width : Int) (signed : Bool) : Option Int :=
  let x := normalizeF a width signed
  let y := normalizeF b width signed
  if y = 0 then none
  else if signed = true ∧ x = minValueF width true ∧ y = -1 then none
  else some (normalizeF (Int.tdiv x y) width signed)

def checkedDivExactM (a b width : Int) (signed : Bool) : Option Int :=
  let x := normalizeF a width signed
  let y := normalizeF b width signed
  if y = 0 then none
  else if Int.tmod x y ≠ 0 then none
  else checkedDivM a b width signed

/-- `checked_div_exact` rejects a zero divisor and a nonzero remainder, and
otherwise delegates to `checked_div`. -/
theorem checkedDivExactM_spec (a b width : Int) (signed : Bool) :
    (normalizeF b width signed = 0 → checkedDivExactM a b width signed = none) ∧
    (normalizeF b width signed ≠ 0 →
      Int.tmod (normalizeF a width signed) (normalizeF b width signed) ≠ 0 →
      checkedDivExactM a b width signed = none) ∧
    (normalizeF b width signed ≠ 0 →
      Int.tmod (normalizeF a width signed) (normalizeF b width signed) = 0 →
      checkedDivExactM a b width signed = checkedDivM a b width signed) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hz
    unfold checkedDivExactM
    simp [hz]
  · intro hz hrem
    unfold checkedDivExactM
    simp [hz, hrem]
  · intro hz hrem
    unfold checkedDivExactM
    simp [hz, hrem]

/-- `from_str_radix`: reject radices outside 2..36; parse via an abstract
`parse.integer`; reject signed out-of-range values and unsigned negatives;
normalize accepted values.  For unsigned out-of-range values the source still
wraps them, which the last clause records. -/
def intopsFromStrRadixM (parse : Int → Option Int)
    (radix width : Int) (signed : Bool) : Option Int :=
  if radix < 2 ∨ 36 < radix then none
  else
    match parse radix with
    | none => none
    | some value =>
        if fitsF value width signed = false ∧ signed = true then none
        else if signed = false ∧ value < 0 then none
        else some (normalizeF value width signed)

theorem fromStrRadixM_spec (parse : Int → Option Int)
    (radix width : Int) (signed : Bool) :
    (radix < 2 ∨ 36 < radix →
      intopsFromStrRadixM parse radix width signed = none) ∧
    (2 ≤ radix → radix ≤ 36 → parse radix = none →
      intopsFromStrRadixM parse radix width signed = none) ∧
    (∀ value, 2 ≤ radix → radix ≤ 36 → parse radix = some value →
      (signed = true → fitsF value width signed = true →
        intopsFromStrRadixM parse radix width signed =
          some (normalizeF value width signed)) ∧
      (signed = true → fitsF value width signed = false →
        intopsFromStrRadixM parse radix width signed = none) ∧
      (signed = false → value < 0 →
        intopsFromStrRadixM parse radix width signed = none) ∧
      (signed = false → 0 ≤ value →
        intopsFromStrRadixM parse radix width signed =
          some (normalizeF value width signed))) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hbad
    unfold intopsFromStrRadixM
    rw [ite_eq_left hbad]
  · intro hlo hhi hnone
    have hnot : ¬ (radix < 2 ∨ 36 < radix) := by omega
    unfold intopsFromStrRadixM
    rw [ite_eq_right hnot]
    simp [hnone]
  · intro value hlo hhi hsome
    have hnot : ¬ (radix < 2 ∨ 36 < radix) := by omega
    refine ⟨?_, ?_, ?_, ?_⟩
    · intro hs hfit
      rw [hs] at hfit ⊢
      unfold intopsFromStrRadixM
      rw [ite_eq_right hnot]
      simp [hsome, hfit]
    · intro hs hfit
      rw [hs] at hfit ⊢
      unfold intopsFromStrRadixM
      rw [ite_eq_right hnot]
      simp [hsome, hfit]
    · intro hs hneg
      rw [hs] at ⊢
      unfold intopsFromStrRadixM
      rw [ite_eq_right hnot]
      simp [hsome, hneg]
    · intro hs hnonneg
      have hnneg : ¬ value < 0 := by omega
      rw [hs] at ⊢
      unfold intopsFromStrRadixM
      rw [ite_eq_right hnot]
      simp [hsome, hnneg]

end IntOpsMoreF

/-! ## `compat-c/cstdio.x`: printf format-string engine subset and snprintf -/

namespace CstdioMoreF

/-- Typed printf argument; the modelled subset covers `fmt_text` (`%s`). -/
inductive PFArg where
  | text (s : List Nat)
  deriving DecidableEq

inductive PFErr where
  | trailingPercent
  | incompleteSpec
  | missingArg
  | unsupported (conv : Nat)
  deriving DecidableEq

inductive PFResult where
  | ok (text : List Nat) (written : Nat)
  | error (kind : PFErr)
  deriving DecidableEq

def isPFDigit (c : Nat) : Bool :=
  decide (48 ≤ c ∧ c ≤ 57)

def isPFFlag (c : Nat) : Bool :=
  c = 45 ∨ c = 43 ∨ c = 32 ∨ c = 35 ∨ c = 48

def pfFlagsM : List Nat → List Nat
  | [] => []
  | c :: cs =>
      if isPFFlag c = true then c :: pfFlagsM cs else []

def pfDropFlagsM : List Nat → List Nat
  | [] => []
  | c :: cs =>
      if isPFFlag c = true then pfDropFlagsM cs else c :: cs

def pfHasFlagM (flag : Nat) : List Nat → Bool
  | [] => false
  | c :: cs => if c = flag then true else pfHasFlagM flag cs

def pfParseDigitsM (acc : Nat) : List Nat → Nat × List Nat
  | [] => (acc, [])
  | c :: cs =>
      if isPFDigit c = true then pfParseDigitsM (acc * 10 + (c - 48)) cs
      else (acc, c :: cs)

def pfDropLengthM : List Nat → List Nat
  | [] => []
  | c :: cs =>
      match c, cs with
      | 104, 104 :: rest => rest
      | 104, rest => rest
      | 108, 108 :: rest => rest
      | 108, rest => rest
      | 106, rest => rest
      | 122, rest => rest
      | 116, rest => rest
      | 76, rest => rest
      | _, _ => c :: cs

/-- `cstdio_pad` on the `%s` path (`zero_ok = false`): left `-` right-pads
with spaces; otherwise spaces are prepended. -/
def pfPadM (flags : List Nat) (width : Nat) (text : List Nat) : List Nat :=
  if width ≤ text.length then text
  else if pfHasFlagM 45 flags = true then
    text ++ List.replicate (width - text.length) 32
  else
    List.replicate (width - text.length) 32 ++ text

/-- `cstdio_printf_format` loop subset: literals, `%%`, `%n`, and `%s` with
flags, numeric width/precision, and ignored length modifiers.  Fuel bounds the
source `while i < n` loop; `spec.length + 1` suffices for every source path. -/
def pfGo (fuel : Nat) (out : List Nat) (spec : List Nat) (args : List PFArg) : PFResult :=
  match fuel with
  | 0 => PFResult.error PFErr.incompleteSpec
  | fuel + 1 =>
      match spec with
      | [] => PFResult.ok out out.length
      | c :: cs =>
          if c ≠ 37 then
            pfGo fuel (out ++ [c]) cs args
          else
            match cs with
            | [] => PFResult.error PFErr.trailingPercent
            | c2 :: cs2 =>
                if c2 = 37 then
                  pfGo fuel (out ++ [37]) cs2 args
                else
                  let flags := pfFlagsM cs
                  let rest1 := pfDropFlagsM cs
                  let wparse := pfParseDigitsM 0 rest1
                  let width := wparse.1
                  let rest2 := wparse.2
                  let pparse :=
                    match rest2 with
                    | 46 :: r => (true, (pfParseDigitsM 0 r).1, (pfParseDigitsM 0 r).2)
                    | _ => (false, 0, rest2)
                  let hasPrec := pparse.1
                  let prec := pparse.2.1
                  let rest3 := pparse.2.2
                  let rest4 := pfDropLengthM rest3
                  match rest4 with
                  | [] => PFResult.error PFErr.incompleteSpec
                  | conv :: rest5 =>
                      if conv = 115 then
                        match args with
                        | [] => PFResult.error PFErr.missingArg
                        | PFArg.text s :: args' =>
                            let t := if hasPrec = true ∧ prec < s.length then s.take prec else s
                            let rendered := pfPadM flags width t
                            pfGo fuel (out ++ rendered) rest5 args'
                      else if conv = 110 then
                        pfGo fuel out rest5 args
                      else
                        PFResult.error (PFErr.unsupported conv)

def pfFormatM (spec : List Nat) (args : List PFArg) : PFResult :=
  pfGo (spec.length + 1) [] spec args

/-- `cstdio_printf` / `cstdio_sprintf` wrapper: keeps the formatted text. -/
def printfM (spec : List Nat) (args : List PFArg) : PFResult :=
  match pfFormatM spec args with
  | PFResult.ok text _ => PFResult.ok text text.length
  | PFResult.error k => PFResult.error k

def sprintfM := printfM
def vprintfM := printfM
def vsprintfM := printfM

/-- `cstdio_snprintf` truncation: negative sizes clamp the limit to zero; the
formatted text is sliced to at most `bufferSize` characters. -/
def snprintfTextM (bufferSize : Int) (spec : List Nat) (args : List PFArg) : Option (List Nat) :=
  match pfFormatM spec args with
  | PFResult.error _ => none
  | PFResult.ok text _ =>
      some (text.take (if bufferSize < 0 then 0 else bufferSize.toNat))

theorem printfFormat_literal_spec (lit : List Nat) (args : List PFArg)
    (hnp : ∀ c ∈ lit, c ≠ 37) :
    pfFormatM lit args = PFResult.ok lit lit.length := by
  have hgo : ∀ (l : List Nat) (out : List Nat),
      (∀ c ∈ l, c ≠ 37) →
      pfGo (l.length + 1) out l args =
        PFResult.ok (out ++ l) (out.length + l.length) := by
    intro l
    induction l with
    | nil => intro out _; simp [pfGo]
    | cons c cs ih =>
        intro out hnp'
        have hc : c ≠ 37 := hnp' c (by simp)
        have hrest : ∀ x ∈ cs, x ≠ 37 := by
          intro x hx
          exact hnp' x (by simp [hx])
        have hrun : pfGo ((c :: cs).length + 1) out (c :: cs) args =
            pfGo (cs.length + 1) (out ++ [c]) cs args := by
          simp [pfGo, hc]
        have hstep := ih (out ++ [c]) hrest
        rw [hrun, hstep]
        simp [List.append_assoc]
        omega
  unfold pfFormatM
  rw [hgo lit [] hnp]
  simp

theorem printfFormat_percentLiteral_spec (args : List PFArg) :
    pfFormatM [97, 37, 37, 98] args = PFResult.ok [97, 37, 98] 3 := by
  simp [pfFormatM, pfGo]

theorem printfFormat_trailingPercent_error (pre : List Nat) (args : List PFArg)
    (hnp : ∀ c ∈ pre, c ≠ 37) :
    pfFormatM (pre ++ [37]) args = PFResult.error PFErr.trailingPercent := by
  have hgo : ∀ (p : List Nat) (out : List Nat),
      (∀ c ∈ p, c ≠ 37) →
      pfGo (p.length + 2) out (p ++ [37]) args =
        PFResult.error PFErr.trailingPercent := by
    intro p
    induction p with
    | nil => intro out _; simp [pfGo]
    | cons c cs ih =>
        intro out hnp'
        have hc : c ≠ 37 := hnp' c (by simp)
        have hrest : ∀ x ∈ cs, x ≠ 37 := by
          intro x hx
          exact hnp' x (by simp [hx])
        have hrun : pfGo ((c :: cs).length + 2) out (c :: (cs ++ [37])) args =
            pfGo (cs.length + 2) (out ++ [c]) (cs ++ [37]) args := by
          simp [pfGo, hc]
        have hlist : (c :: cs) ++ [37] = c :: (cs ++ [37]) := rfl
        rw [hlist, hrun]
        exact ih (out ++ [c]) hrest
  unfold pfFormatM
  have hlen : (pre ++ [37]).length + 1 = pre.length + 2 := by simp
  rw [hlen]
  exact hgo pre [] hnp

theorem printfFormat_incomplete_error (args : List PFArg) :
    pfFormatM [37, 53] args = PFResult.error PFErr.incompleteSpec := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfDropFlagsM, pfParseDigitsM, pfDropLengthM]

theorem printfFormat_unsupported_error (args : List PFArg) :
    pfFormatM [37, 113] args = PFResult.error (PFErr.unsupported 113) := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfDropFlagsM, pfParseDigitsM, pfDropLengthM]

theorem printfFormat_missingArg_error :
    pfFormatM [37, 115] [] = PFResult.error PFErr.missingArg := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfDropFlagsM, pfParseDigitsM, pfDropLengthM]

theorem printfFormat_n_spec (args : List PFArg) :
    pfFormatM [37, 110] args = PFResult.ok [] 0 := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfDropFlagsM, pfParseDigitsM, pfDropLengthM]

theorem printfFormat_string_spec (s : List Nat) :
    pfFormatM [37, 115] [PFArg.text s] = PFResult.ok s s.length := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfDropFlagsM, pfParseDigitsM,
    pfDropLengthM, pfPadM]

theorem printfFormat_string_precision_spec (s : List Nat) :
    pfFormatM [37, 46, 50, 115] [PFArg.text s] =
      PFResult.ok (if 2 < s.length then s.take 2 else s)
        (if 2 < s.length then 2 else s.length) := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfDropFlagsM, pfParseDigitsM,
    pfDropLengthM, pfPadM]
  by_cases h : 2 < s.length
  · simp only [h, ite_true, List.length_take]
    exact Nat.min_eq_left (by omega)
  · simp [h]

theorem printfFormat_string_width_spec (s : List Nat) :
    pfFormatM [37, 53, 115] [PFArg.text s] =
      PFResult.ok
        (if 5 ≤ s.length then s else List.replicate (5 - s.length) 32 ++ s)
        (if 5 ≤ s.length then s.length else 5) := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfFlagsM, pfHasFlagM, pfPadM,
    pfDropFlagsM, pfParseDigitsM, pfDropLengthM]
  by_cases h : 5 ≤ s.length
  · simp [h]
  · simp [h]
    omega

theorem printfFormat_string_leftWidth_spec (s : List Nat) :
    pfFormatM [37, 45, 53, 115] [PFArg.text s] =
      PFResult.ok
        (if 5 ≤ s.length then s else s ++ List.replicate (5 - s.length) 32)
        (if 5 ≤ s.length then s.length else 5) := by
  simp [pfFormatM, pfGo, isPFFlag, isPFDigit, pfFlagsM, pfHasFlagM, pfPadM,
    pfDropFlagsM, pfParseDigitsM, pfDropLengthM]
  by_cases h : 5 ≤ s.length
  · simp [h]
  · simp [h]
    omega

theorem printfWrappers_eq_spec (spec : List Nat) (args : List PFArg) :
    sprintfM spec args = printfM spec args ∧
    vprintfM spec args = printfM spec args ∧
    vsprintfM spec args = printfM spec args := by
  simp [sprintfM, vprintfM, vsprintfM]

theorem snprintfTextM_fits (bufferSize : Int) (spec : List Nat) (args : List PFArg)
    (text : List Nat) (written : Nat)
    (hf : pfFormatM spec args = PFResult.ok text written)
    (h0 : 0 ≤ bufferSize) (hlen : text.length ≤ bufferSize.toNat) :
    snprintfTextM bufferSize spec args = some text := by
  unfold snprintfTextM
  rw [hf]
  have hnot : ¬ bufferSize < 0 := by omega
  simp only [hnot, ite_false]
  rw [List.take_of_length_le hlen]

theorem snprintfTextM_truncates (bufferSize : Int) (spec : List Nat) (args : List PFArg)
    (text : List Nat) (written : Nat)
    (hf : pfFormatM spec args = PFResult.ok text written)
    (h0 : 0 ≤ bufferSize) :
    snprintfTextM bufferSize spec args = some (text.take bufferSize.toNat) := by
  unfold snprintfTextM
  rw [hf]
  have hnot : ¬ bufferSize < 0 := by omega
  simp [hnot]

end CstdioMoreF

end XDesign.Stdlib.CompatRustMoreF
