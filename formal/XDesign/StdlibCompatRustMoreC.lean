import Init

/-!
# Compat-Rust stdlib: complementary Lean 4 contract models (more C)

Pure contract models for previously uncovered surface of the compat-rust
modules `net3x.x`, `taskx.x`, `str2x.x`, `iterators.x`, `vecx.x`,
`numbers.x`, `mirx.x`, `memaux.x`, `typeinfox.x`, `rangex.x`, `collx.x`,
`slicex.x` and `cmpx.x`.  This pass is complementary to
`StdlibCompatRust2.lean`, `StdlibCompatPure.lean`,
`StdlibCompatRustMore.lean`, `StdlibCompatRustMoreB.lean` and
`StdlibCollections.lean`; theorem names and statements are new.

See `formal/ProofLedgerCompatRustMoreC.md` for source locations, model
conventions, the theorem inventory and the list of unmodelled effects.
-/

namespace XDesign.Stdlib.CompatRustMoreC

/-! ## `iterators.x`: list-backed adapters and aggregations -/

namespace IterMore

def iterCollectM {α : Type} (xs : List α) : List α := xs
def iterCountM {α : Type} (xs : List α) : Nat := xs.length
def iterSumM (xs : List Int) : Int := xs.sum
def iterProductM (xs : List Int) : Int := xs.prod

theorem iterCollectCount_fromList {α : Type} (xs : List α) :
    iterCollectM xs = xs ∧ iterCountM xs = xs.length := by
  simp [iterCollectM, iterCountM]

theorem iterSum_fromList_append (xs ys : List Int) :
    iterSumM (xs ++ ys) = iterSumM xs + iterSumM ys := by
  simp [iterSumM, List.sum_append]

theorem iterProduct_fromList_append (xs ys : List Int) :
    iterProductM (xs ++ ys) = iterProductM xs * iterProductM ys := by
  simp [iterProductM, List.prod_append]

def iterSumOptionM : List Int → Option Int
  | [] => none
  | x :: xs => some (x + xs.sum)

theorem iterSumOption_fromList_spec (xs : List Int) :
    (iterSumOptionM xs = none ↔ xs = []) ∧
    (iterSumOptionM xs = some xs.sum ↔ xs ≠ []) := by
  cases xs with
  | nil => simp [iterSumOptionM]
  | cons x rest =>
      simp [iterSumOptionM, List.sum_cons]

def iterMinAcc (best : Int) : List Int → Int
  | [] => best
  | y :: ys =>
      if y < best then iterMinAcc y ys else iterMinAcc best ys

theorem iterMinAcc_spec (best : Int) (xs : List Int) :
    iterMinAcc best xs ≤ best ∧
    (∀ y, y ∈ xs → iterMinAcc best xs ≤ y) ∧
    (iterMinAcc best xs = best ∨ iterMinAcc best xs ∈ xs) := by
  induction xs generalizing best with
  | nil => simp [iterMinAcc]
  | cons y ys ih =>
      unfold iterMinAcc
      by_cases h : y < best
      · rw [ite_eq_left h]
        have hrec := ih y
        refine ⟨?_, ?_, ?_⟩
        · omega
        · intro z hz
          rcases List.mem_cons.mp hz with rfl | hz'
          · exact hrec.1
          · exact hrec.2.1 z hz'
        · rcases hrec.2.2 with heq | hmem
          · exact Or.inr (by rw [heq]; exact List.mem_cons.mpr (Or.inl rfl))
          · exact Or.inr (List.mem_cons_of_mem y hmem)
      · rw [ite_eq_right h]
        have hrec := ih best
        refine ⟨hrec.1, ?_, ?_⟩
        · intro z hz
          rcases List.mem_cons.mp hz with rfl | hz'
          · omega
          · exact hrec.2.1 z hz'
        · rcases hrec.2.2 with heq | hmem
          · exact Or.inl heq
          · exact Or.inr (List.mem_cons_of_mem y hmem)

def iterMinOptionM : List Int → Option Int
  | [] => none
  | x :: xs => some (iterMinAcc x xs)

theorem iterMinOption_fromList_spec (xs : List Int) :
    (iterMinOptionM xs = none ↔ xs = []) ∧
    (∀ x, iterMinOptionM xs = some x →
      x ∈ xs ∧ ∀ y, y ∈ xs → x ≤ y) := by
  constructor
  · cases xs <;> simp [iterMinOptionM]
  · intro x hx
    cases xs with
    | nil => simp [iterMinOptionM] at hx
    | cons a rest =>
        simp only [iterMinOptionM, Option.some.injEq] at hx
        subst hx
        have hspec := iterMinAcc_spec a rest
        constructor
        · rcases hspec.2.2 with heq | hmem
          · rw [heq]
            exact List.mem_cons.mpr (Or.inl rfl)
          · exact List.mem_cons.mpr (Or.inr hmem)
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · exact hspec.1
          · exact hspec.2.1 y hy'

def iterMaxAcc (best : Int) : List Int → Int
  | [] => best
  | y :: ys =>
      if best < y then iterMaxAcc y ys else iterMaxAcc best ys

theorem iterMaxAcc_spec (best : Int) (xs : List Int) :
    best ≤ iterMaxAcc best xs ∧
    (∀ y, y ∈ xs → y ≤ iterMaxAcc best xs) ∧
    (iterMaxAcc best xs = best ∨ iterMaxAcc best xs ∈ xs) := by
  induction xs generalizing best with
  | nil => simp [iterMaxAcc]
  | cons y ys ih =>
      unfold iterMaxAcc
      by_cases h : best < y
      · rw [ite_eq_left h]
        have hrec := ih y
        refine ⟨?_, ?_, ?_⟩
        · omega
        · intro z hz
          rcases List.mem_cons.mp hz with rfl | hz'
          · exact hrec.1
          · exact hrec.2.1 z hz'
        · rcases hrec.2.2 with heq | hmem
          · exact Or.inr (by rw [heq]; exact List.mem_cons.mpr (Or.inl rfl))
          · exact Or.inr (List.mem_cons_of_mem y hmem)
      · rw [ite_eq_right h]
        have hrec := ih best
        refine ⟨hrec.1, ?_, ?_⟩
        · intro z hz
          rcases List.mem_cons.mp hz with rfl | hz'
          · omega
          · exact hrec.2.1 z hz'
        · rcases hrec.2.2 with heq | hmem
          · exact Or.inl heq
          · exact Or.inr (List.mem_cons_of_mem y hmem)

def iterMaxOptionM : List Int → Option Int
  | [] => none
  | x :: xs => some (iterMaxAcc x xs)

theorem iterMaxOption_fromList_spec (xs : List Int) :
    (iterMaxOptionM xs = none ↔ xs = []) ∧
    (∀ x, iterMaxOptionM xs = some x →
      x ∈ xs ∧ ∀ y, y ∈ xs → y ≤ x) := by
  constructor
  · cases xs <;> simp [iterMaxOptionM]
  · intro x hx
    cases xs with
    | nil => simp [iterMaxOptionM] at hx
    | cons a rest =>
        simp only [iterMaxOptionM, Option.some.injEq] at hx
        subst hx
        have hspec := iterMaxAcc_spec a rest
        constructor
        · rcases hspec.2.2 with heq | hmem
          · rw [heq]
            exact List.mem_cons.mpr (Or.inl rfl)
          · exact List.mem_cons.mpr (Or.inr hmem)
        · intro y hy
          rcases List.mem_cons.mp hy with rfl | hy'
          · exact hspec.1
          · exact hspec.2.1 y hy'

def iterZipM {α β : Type} (left : List α) (right : List β) : List (α × β) :=
  left.zip right

theorem iterZip_fromList_length {α β : Type} (left : List α) (right : List β) :
    (iterZipM left right).length = min left.length right.length := by
  simp [iterZipM, List.length_zip]

def iterFilterM {α : Type} (p : α → Bool) (xs : List α) : List α := xs.filter p

theorem iterFilter_fromList_spec {α : Type} (p : α → Bool) (xs : List α) :
    (∀ x, x ∈ iterFilterM p xs ↔ x ∈ xs ∧ p x = true) ∧
    (iterFilterM p xs).length ≤ xs.length := by
  constructor
  · intro x
    simp [iterFilterM, List.mem_filter]
  · simp [iterFilterM, List.length_filter_le]

def iterMapM {α β : Type} (f : α → β) (xs : List α) : List β := xs.map f

theorem iterMap_fromList_spec {α β : Type} (f : α → β) (xs : List α) :
    (iterMapM f xs).length = xs.length ∧
    (∀ b, b ∈ iterMapM f xs ↔ ∃ a, a ∈ xs ∧ f a = b) := by
  constructor
  · simp [iterMapM]
  · intro b
    simp [iterMapM, List.mem_map]

def iterFoldM {α β : Type} (combine : β → α → β) (init : β) (xs : List α) : β :=
  xs.foldl combine init

theorem iterFold_fromList_append {α β : Type} (combine : β → α → β) (init : β)
    (xs ys : List α) :
    iterFoldM combine init (xs ++ ys) =
      iterFoldM combine (iterFoldM combine init xs) ys := by
  simp [iterFoldM, List.foldl_append]

def iterAnyM {α : Type} (p : α → Bool) (xs : List α) : Bool := xs.any p
def iterAllM {α : Type} (p : α → Bool) (xs : List α) : Bool := xs.all p

theorem iterAnyAll_fromList_iff {α : Type} (p : α → Bool) (xs : List α) :
    (iterAnyM p xs = true ↔ ∃ x, x ∈ xs ∧ p x = true) ∧
    (iterAllM p xs = true ↔ ∀ x, x ∈ xs → p x = true) := by
  constructor
  · simp [iterAnyM, List.any_eq_true]
  · simp [iterAllM, List.all_eq_true]

end IterMore

/-! ## `numbers.x`: endian swap model, int parse error mapping, wrapper identities -/

namespace NumbersMore

def endianSwapBytesM (big : Bool) (width : Int) (bytes : List Nat) : List Nat :=
  if big then bytes
  else if width = 16 then bytes.reverse
  else if width = 32 then bytes.reverse
  else bytes.reverse

theorem endianSwapBytesM_big_identity (width : Int) (bytes : List Nat) :
    endianSwapBytesM true width bytes = bytes := by
  simp [endianSwapBytesM]

theorem endianSwapBytesM_involutive (big : Bool) (width : Int) (bytes : List Nat) :
    endianSwapBytesM big width (endianSwapBytesM big width bytes) = bytes := by
  cases big with
  | true => simp [endianSwapBytesM]
  | false =>
      simp [endianSwapBytesM, List.reverse_reverse]

def toBeM (big : Bool) (width : Int) (bytes : List Nat) : List Nat :=
  endianSwapBytesM big width bytes
def toLeM (big : Bool) (width : Int) (bytes : List Nat) : List Nat :=
  endianSwapBytesM big width bytes
def fromBeM (big : Bool) (width : Int) (bytes : List Nat) : List Nat :=
  endianSwapBytesM big width bytes
def fromLeM (big : Bool) (width : Int) (bytes : List Nat) : List Nat :=
  endianSwapBytesM big width bytes

theorem endianConversionWrappers_eq (big : Bool) (width : Int) (bytes : List Nat) :
    toBeM big width bytes = endianSwapBytesM big width bytes ∧
    toLeM big width bytes = endianSwapBytesM big width bytes ∧
    fromBeM big width bytes = endianSwapBytesM big width bytes ∧
    fromLeM big width bytes = endianSwapBytesM big width bytes := by
  simp [toBeM, toLeM, fromBeM, fromLeM]

inductive IntParseOutcomeM where
  | ok (value : Int)
  | errOutOfRange
  | errInvalid

def intErrorKindM (textLen : Nat) (firstMinus : Bool) : IntParseOutcomeM → Int
  | .ok v => if textLen = 0 then 0 else if v = 0 then 4 else 0
  | .errOutOfRange => if textLen = 0 then 0 else if firstMinus then 3 else 2
  | .errInvalid => if textLen = 0 then 0 else 1

theorem intErrorKindM_empty (firstMinus : Bool) (outcome : IntParseOutcomeM) :
    intErrorKindM 0 firstMinus outcome = 0 := by
  cases outcome <;> simp [intErrorKindM]

theorem intErrorKindM_classify (n : Nat) (hn : n ≠ 0) (firstMinus : Bool)
    (v : Int) :
    intErrorKindM n firstMinus (.ok v) = (if v = 0 then 4 else 0) ∧
    intErrorKindM n firstMinus .errOutOfRange =
      (if firstMinus then 3 else 2) ∧
    intErrorKindM n firstMinus .errInvalid = 1 := by
  simp [intErrorKindM, hn]

def wrappingNewM (v : Int) : Int := v
def wrappingGetM (v : Int) : Int := v
def saturatingNewM (v : Int) : Int := v
def saturatingGetM (v : Int) : Int := v

theorem numberWrapperNewGet_identity (v : Int) :
    wrappingNewM v = v ∧ wrappingGetM (wrappingNewM v) = v ∧
    saturatingNewM v = v ∧ saturatingGetM (saturatingNewM v) = v := by
  simp [wrappingNewM, wrappingGetM, saturatingNewM, saturatingGetM]

end NumbersMore

/-! ## `vecx.x`: first/last views, swap_remove, slice views -/

namespace VecMore

structure VecCM (α : Type) where
  items : List α
  capacity : Nat

def vecFirstM {α : Type} (v : VecCM α) : Option α := v.items.head?
def vecLastM {α : Type} (v : VecCM α) : Option α := v.items.getLast?

theorem vecFirstM_spec {α : Type} (v : VecCM α) :
    (v.items = [] → vecFirstM v = none) ∧
    (∀ x rest, v.items = x :: rest → vecFirstM v = some x) := by
  constructor
  · intro h
    simp [vecFirstM, h]
  · intro x rest h
    simp [vecFirstM, h]

theorem vecLastM_spec {α : Type} (v : VecCM α) :
    (v.items = [] → vecLastM v = none) ∧
    (∀ x pre, v.items = pre ++ [x] → vecLastM v = some x) := by
  constructor
  · intro h
    simp [vecLastM, h]
  · intro x pre h
    simp [vecLastM, h]

/-- `last` paired with `init`, computed through the reversed list. -/
def lastAndInitM {α : Type} (xs : List α) : Option (α × List α) :=
  match xs.reverse with
  | [] => none
  | last :: restRev => some (last, restRev.reverse)

theorem lastAndInitM_none_iff {α : Type} (xs : List α) :
    lastAndInitM xs = none ↔ xs = [] := by
  unfold lastAndInitM
  cases hr : xs.reverse with
  | nil =>
      have hxs : xs = [] := by
        have h := congrArg List.reverse hr
        simpa using h
      simp [hxs]
  | cons a as =>
      have hxs : xs ≠ [] := by
        intro h
        subst h
        simp at hr
      simp [hxs]

theorem lastAndInitM_some_spec {α : Type} (xs : List α) (last : α)
    (init : List α) (h : lastAndInitM xs = some (last, init)) :
    xs = init ++ [last] ∧ init.length + 1 = xs.length := by
  unfold lastAndInitM at h
  cases hr : xs.reverse with
  | nil => rw [hr] at h; simp at h
  | cons a as =>
      rw [hr] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      have hrev : xs = as.reverse ++ [a] := by
        have h' := congrArg List.reverse hr
        simpa using h'
      constructor
      · exact hrev
      · rw [hrev]
        simp

/-- `vecx_swap_remove` over a pure list: remove at `i`, moving the last
element into position `i` (or simply dropping the last element when `i` is
the last index). -/
def swapRemoveListM {α : Type} : List α → Nat → Option (α × List α)
  | [], _ => none
  | x :: xs, 0 =>
      match lastAndInitM xs with
      | none => some (x, [])
      | some (last, init) => some (x, last :: init)
  | x :: xs, i + 1 =>
      match swapRemoveListM xs i with
      | none => none
      | some (removed, rest) => some (removed, x :: rest)

theorem swapRemoveListM_out_of_range {α : Type} (xs : List α) (i : Nat)
    (h : xs.length ≤ i) : swapRemoveListM xs i = none := by
  induction xs generalizing i with
  | nil => simp [swapRemoveListM]
  | cons x rest ih =>
      cases i with
      | zero =>
          simp at h
      | succ j =>
          have hle : rest.length ≤ j := by
            simp at h
            omega
          simp only [swapRemoveListM]
          rw [ih j hle]

theorem swapRemoveListM_spec {α : Type} (xs : List α) (i : Nat) :
    ∀ (removed : α) (rest : List α),
      swapRemoveListM xs i = some (removed, rest) →
      removed ∈ xs ∧ rest.length + 1 = xs.length ∧
        ∀ z, z ∈ rest → z ∈ xs := by
  induction xs generalizing i with
  | nil =>
      intro removed rest h
      simp [swapRemoveListM] at h
  | cons x xs ih =>
      intro removed rest h
      cases i with
      | zero =>
          simp only [swapRemoveListM] at h
          cases hli : lastAndInitM xs with
          | none =>
              rw [hli] at h
              simp only [Option.some.injEq, Prod.mk.injEq] at h
              rcases h with ⟨rfl, rfl⟩
              have hxs : xs = [] := (lastAndInitM_none_iff xs).mp hli
              subst hxs
              simp
          | some p =>
              obtain ⟨last, init⟩ := p
              rw [hli] at h
              simp only [Option.some.injEq, Prod.mk.injEq] at h
              rcases h with ⟨rfl, hrest⟩
              have hspec := lastAndInitM_some_spec xs last init hli
              subst hrest
              constructor
              · exact List.mem_cons.mpr (Or.inl rfl)
              constructor
              · simp [hspec.2]
              · intro z hz
                rcases List.mem_cons.mp hz with rfl | hz'
                · exact List.mem_cons.mpr
                    (Or.inr (by rw [hspec.1]; simp))
                · exact List.mem_cons.mpr
                    (Or.inr (by
                      rw [hspec.1]
                      exact List.mem_append.mpr (Or.inl hz')))
      | succ j =>
          simp only [swapRemoveListM] at h
          cases hrec : swapRemoveListM xs j with
          | none =>
              rw [hrec] at h
              simp at h
          | some p =>
              obtain ⟨rem0, rest0⟩ := p
              rw [hrec] at h
              simp only [Option.some.injEq, Prod.mk.injEq] at h
              rcases h with ⟨rfl, rfl⟩
              have hs := ih j rem0 rest0 hrec
              constructor
              · exact List.mem_cons.mpr (Or.inr hs.1)
              constructor
              · simp [hs.2.1]
              · intro z hz
                rcases List.mem_cons.mp hz with rfl | hz'
                · exact List.mem_cons.mpr (Or.inl rfl)
                · exact List.mem_cons.mpr (Or.inr (hs.2.2 z hz'))

def vecAsSliceM {α : Type} (v : VecCM α) : List α := v.items
def vecAsMutSliceM {α : Type} (v : VecCM α) : List α := v.items
def vecIntoBoxedSliceM {α : Type} (v : VecCM α) : List α := v.items
def vecToVecM {α : Type} (v : VecCM α) : List α := v.items

theorem vecSliceHelpers_items {α : Type} (v : VecCM α) :
    vecAsSliceM v = v.items ∧ vecAsMutSliceM v = v.items ∧
    vecIntoBoxedSliceM v = v.items ∧ vecToVecM v = v.items := by
  simp [vecAsSliceM, vecAsMutSliceM, vecIntoBoxedSliceM, vecToVecM]

end VecMore

/-! ## `str2x.x`: UTF-16 lossy wrappers, searcher helpers, bytestring helpers -/

namespace Str2xMore

def swap16UnitM (u : Nat) : Nat := (u % 256) * 256 + u / 256
def fromUtf16BeUnitsM (units : List Nat) : List Nat := units.map swap16UnitM

def utf16BeLossyM (decode : List Nat → Option (List Nat))
    (units : List Nat) : List Nat :=
  match decode (fromUtf16BeUnitsM units) with
  | some s => s
  | none => []

def utf16LeLossyM (decode : List Nat → Option (List Nat))
    (units : List Nat) : List Nat :=
  match decode units with
  | some s => s
  | none => []

theorem utf16LossyM_spec (decode : List Nat → Option (List Nat))
    (units : List Nat) :
    (∀ s, decode (fromUtf16BeUnitsM units) = some s →
      utf16BeLossyM decode units = s) ∧
    (decode (fromUtf16BeUnitsM units) = none →
      utf16BeLossyM decode units = []) ∧
    (∀ s, decode units = some s → utf16LeLossyM decode units = s) ∧
    (decode units = none → utf16LeLossyM decode units = []) := by
  constructor
  · intro s hs
    simp [utf16BeLossyM, hs]
  · constructor
    · intro hn
      simp [utf16BeLossyM, hn]
    · constructor
      · intro s hs
        simp [utf16LeLossyM, hs]
      · intro hn
        simp [utf16LeLossyM, hn]

structure SearcherCM where
  haystack : List Nat
  pattern : List Nat
  position : Nat
  matched : Bool

def searcherHaystackM (s : SearcherCM) : List Nat := s.haystack
def searcherNextCoreM (core : SearcherCM → Option Nat × SearcherCM)
    (s : SearcherCM) : Option Nat × SearcherCM := core s
def searcherNextMatchM (core : SearcherCM → Option Nat × SearcherCM)
    (s : SearcherCM) : Option Nat × SearcherCM := searcherNextCoreM core s
def searcherNextRejectM (core : SearcherCM → Option Nat × SearcherCM)
    (s : SearcherCM) : Option Nat × SearcherCM := searcherNextCoreM core s
def reverseSearcherNextMatchBackM (_s : SearcherCM) : Option Nat := none
def reverseSearcherNextRejectBackM (_s : SearcherCM) : Option Nat := none

theorem searcherHelperM_spec (core : SearcherCM → Option Nat × SearcherCM)
    (s : SearcherCM) :
    searcherHaystackM s = s.haystack ∧
    searcherNextMatchM core s = core s ∧
    searcherNextRejectM core s = core s ∧
    reverseSearcherNextMatchBackM s = none ∧
    reverseSearcherNextRejectBackM s = none := by
  simp [searcherHaystackM, searcherNextMatchM, searcherNextRejectM,
    searcherNextCoreM, reverseSearcherNextMatchBackM,
    reverseSearcherNextRejectBackM]

def byteStringSpareM (_data : List Nat) : List Nat := []
def byteStringSplitSpareM (data : List Nat) : List Nat × List Nat := (data, [])
def byteStringPeekM (data : List Nat) : List Nat := data
def stringCapacityM (text : List Nat) : Nat := text.length

theorem byteStringHelpersM_spec (data : List Nat) :
    byteStringSpareM data = [] ∧
    byteStringSplitSpareM data = (data, []) ∧
    byteStringPeekM data = data ∧
    stringCapacityM data = data.length := by
  simp [byteStringSpareM, byteStringSplitSpareM, byteStringPeekM,
    stringCapacityM]

def charPatternM (ch : Nat) : Nat := ch
def stringPatternM (pattern : List Nat) : List Nat := pattern
def asUtf8PatternM (pattern : List Nat) : List Nat := pattern

theorem patternWrappersM_identity (ch : Nat) (pattern : List Nat) :
    charPatternM ch = ch ∧
    stringPatternM pattern = pattern ∧
    asUtf8PatternM pattern = pattern := by
  simp [charPatternM, stringPatternM, asUtf8PatternM]

def fromUtf16ErrorMessageM (msg : List Nat) : List Nat := msg
def parseErrorMessageM (msg : List Nat) : List Nat := msg

theorem errorMessageWrappersM_eq (msg : List Nat) :
    fromUtf16ErrorMessageM msg = msg ∧
    parseErrorMessageM msg = msg := by
  simp [fromUtf16ErrorMessageM, parseErrorMessageM]

end Str2xMore

/-! ## `slicex.x`: pointer ranges, align wrappers, zeroed slices, array IntoIter,
unchecked disjoint views -/

namespace SliceMore

structure PtrCM (α : Type) where
  items : List α
  pos : Nat

def asPtrM {α : Type} (items : List α) : PtrCM α :=
  { items := items, pos := 0 }

def asMutPtrM {α : Type} (items : List α) : PtrCM α := asPtrM items

def asPtrRangeM {α : Type} (items : List α) : PtrCM α × PtrCM α :=
  (asPtrM items, { items := items, pos := items.length })

def asMutPtrRangeM {α : Type} (items : List α) : PtrCM α × PtrCM α :=
  asPtrRangeM items

theorem asPtrRangeM_spec {α : Type} (items : List α) :
    asMutPtrM items = asPtrM items ∧
    asMutPtrRangeM items = asPtrRangeM items ∧
    (asPtrRangeM items).1.pos = 0 ∧
    (asPtrRangeM items).2.pos = items.length ∧
    (asPtrRangeM items).1.items = items ∧
    (asPtrRangeM items).2.items = items := by
  simp [asMutPtrM, asPtrM, asMutPtrRangeM, asPtrRangeM]

structure AlignM (α : Type) where
  left : List α
  middle : List α
  right : List α

def alignToM {α : Type} (items : List α) (alignment : Int) : AlignM α :=
  if alignment ≤ 0 then
    { left := [], middle := items, right := [] }
  else
    { left := [], middle := items, right := [] }

def alignToMutM {α : Type} (items : List α) (alignment : Int) : AlignM α :=
  alignToM items alignment

def alignToUninitM {α : Type} (items : List α) (alignment : Int) : AlignM α :=
  alignToM items alignment

theorem alignToWrappersM_eq {α : Type} (items : List α) (alignment : Int) :
    alignToMutM items alignment = alignToM items alignment ∧
    alignToUninitM items alignment = alignToM items alignment ∧
    (alignToM items alignment).left = [] ∧
    (alignToM items alignment).middle = items ∧
    (alignToM items alignment).right = [] := by
  unfold alignToMutM alignToUninitM alignToM
  by_cases h : alignment ≤ 0
  · rw [ite_eq_left h]
    simp
  · rw [ite_eq_right h]
    simp

def newUninitSliceM {α : Type} (length : Int) : List (Option α) :=
  List.replicate length.toNat none

def newZeroedSliceM {α : Type} (length : Int) : List (Option α) :=
  newUninitSliceM length

def tryNewUninitSliceM {α : Type} (length : Int) :
    Option (List (Option α)) :=
  if length < 0 then none else some (newUninitSliceM length)

def tryNewZeroedSliceM {α : Type} (length : Int) :
    Option (List (Option α)) :=
  tryNewUninitSliceM length

theorem zeroedSliceWrappersM_eq {α : Type} (length : Int) :
    newZeroedSliceM (α := α) length = newUninitSliceM (α := α) length ∧
    tryNewZeroedSliceM (α := α) length = tryNewUninitSliceM (α := α) length ∧
    (length < 0 → tryNewUninitSliceM (α := α) length = none) ∧
    (0 ≤ length → tryNewUninitSliceM (α := α) length =
      some (newUninitSliceM (α := α) length)) := by
  constructor
  · simp [newZeroedSliceM]
  · constructor
    · simp [tryNewZeroedSliceM]
    · constructor
      · intro h
        unfold tryNewUninitSliceM
        rw [ite_eq_left h]
      · intro h
        have hlt : ¬ length < 0 := by omega
        unfold tryNewUninitSliceM
        rw [ite_eq_right hlt]

structure ArrayIntoIterM (α : Type) where
  items : List α
  index : Nat

def arrayIntoIterM {α : Type} (items : List α) : ArrayIntoIterM α :=
  { items := items, index := 0 }
def arrayIntoIterNewM {α : Type} (items : List α) : ArrayIntoIterM α :=
  arrayIntoIterM items
def arrayIntoIterEmptyM {α : Type} : ArrayIntoIterM α :=
  { items := [], index := 0 }
def arrayIntoIterNewUncheckedM {α : Type} (items : List α) :
    ArrayIntoIterM α :=
  arrayIntoIterM items
def arrayIntoIterAsSliceM {α : Type} (it : ArrayIntoIterM α) : List α :=
  it.items.drop it.index
def arrayIntoIterAsMutSliceM {α : Type} (it : ArrayIntoIterM α) : List α :=
  arrayIntoIterAsSliceM it

theorem arrayIntoIterM_spec {α : Type} (items : List α)
    (it : ArrayIntoIterM α) :
    (arrayIntoIterM items).items = items ∧
    (arrayIntoIterM items).index = 0 ∧
    arrayIntoIterNewM items = arrayIntoIterM items ∧
    arrayIntoIterNewUncheckedM items = arrayIntoIterM items ∧
    (arrayIntoIterEmptyM (α := α)).items = [] ∧
    (arrayIntoIterEmptyM (α := α)).index = 0 ∧
    arrayIntoIterAsSliceM it = it.items.drop it.index ∧
    arrayIntoIterAsMutSliceM it = arrayIntoIterAsSliceM it ∧
    (arrayIntoIterAsSliceM it).length = it.items.length - it.index := by
  simp [arrayIntoIterM, arrayIntoIterNewM, arrayIntoIterNewUncheckedM,
    arrayIntoIterEmptyM, arrayIntoIterAsSliceM, arrayIntoIterAsMutSliceM,
    List.length_drop]

def singletonLookupM {α : Type} (items : List α) (i : Nat) : List α :=
  match items[i]? with
  | some x => [x]
  | none => []

def getDisjointUncheckedM {α : Type} (items : List α)
    (indices : List Nat) : List (List α) :=
  indices.map (singletonLookupM items)

theorem singletonLookupM_mem {α : Type} (items : List α) (i : Nat) (x : α) :
    x ∈ singletonLookupM items i ↔ items[i]? = some x := by
  unfold singletonLookupM
  cases h : items[i]? with
  | none => simp
  | some y =>
      simp only [List.mem_singleton, Option.some.injEq]
      exact Eq.comm

theorem getDisjointUncheckedM_spec {α : Type} (items : List α)
    (indices : List Nat) :
    (getDisjointUncheckedM items indices).length = indices.length ∧
    (∀ x : α, x ∈ (getDisjointUncheckedM items indices).flatten ↔
      ∃ i, i ∈ indices ∧ items[i]? = some x) := by
  constructor
  · simp [getDisjointUncheckedM]
  · intro x
    induction indices with
    | nil => simp [getDisjointUncheckedM]
    | cons i is ih =>
        change x ∈ (singletonLookupM items i ++
          (getDisjointUncheckedM items is).flatten) ↔
          ∃ j, j ∈ (i :: is) ∧ items[j]? = some x
        rw [List.mem_append, ih, singletonLookupM_mem]
        constructor
        · intro h
          rcases h with hi | htail
          · exact ⟨i, List.mem_cons.mpr (Or.inl rfl), hi⟩
          · rcases htail with ⟨j, hj, hget⟩
            exact ⟨j, List.mem_cons.mpr (Or.inr hj), hget⟩
        · intro h
          rcases h with ⟨j, hj, hget⟩
          rcases List.mem_cons.mp hj with rfl | hmem
          · exact Or.inl hget
          · exact Or.inr ⟨j, hmem, hget⟩

end SliceMore

/-! ## `net3x.x`: peer-address composition, try_clone and pass-through wrappers -/

namespace Net3xMore

inductive NetResM (α : Type) where
  | ok (value : α)
  | err (code : Int)

structure SocketAddrM where
  host : List Nat
  port : Int

def socketAddrM (host : List Nat) (port : Int) : SocketAddrM :=
  { host := host, port := port }

def tcpPeerAddrM (parseIp : List Nat → Option (List Nat))
    (peer : NetResM (List Nat × Int)) : NetResM SocketAddrM :=
  match peer with
  | .ok (host, port) =>
      match parseIp host with
      | some ip => .ok (socketAddrM ip port)
      | none => .err 1
  | .err e => .err e

theorem tcpPeerAddrM_spec (parseIp : List Nat → Option (List Nat))
    (peer : NetResM (List Nat × Int)) :
    (∀ host port ip, peer = .ok (host, port) → parseIp host = some ip →
      tcpPeerAddrM parseIp peer = .ok (socketAddrM ip port)) ∧
    (∀ host port, peer = .ok (host, port) → parseIp host = none →
      tcpPeerAddrM parseIp peer = .err 1) ∧
    (∀ e, peer = .err e → tcpPeerAddrM parseIp peer = .err e) := by
  constructor
  · intro host port ip hpeer hiparse
    subst hpeer
    simp [tcpPeerAddrM, hiparse]
  · constructor
    · intro host port hpeer hparse
      subst hpeer
      simp [tcpPeerAddrM, hparse]
    · intro e hpeer
      subst hpeer
      rfl

structure TcpStreamM where
  handle : Int

structure TcpListenerM where
  handle : Int

structure UdpSocketM where
  address : SocketAddrM

def tcpTryCloneM (dup : Int → Option Int) (s : TcpStreamM) :
    NetResM TcpStreamM :=
  match dup s.handle with
  | some fd => .ok { handle := fd }
  | none => .err 1

theorem tcpTryCloneM_spec (dup : Int → Option Int) (s : TcpStreamM) :
    (∀ fd, dup s.handle = some fd →
      tcpTryCloneM dup s = .ok { handle := fd }) ∧
    (dup s.handle = none → tcpTryCloneM dup s = .err 1) := by
  constructor
  · intro fd hfd
    simp [tcpTryCloneM, hfd]
  · intro hnone
    simp [tcpTryCloneM, hnone]

def udpPeerAddrM (s : UdpSocketM) : NetResM SocketAddrM := .ok s.address
def udpTryCloneM (s : UdpSocketM) : NetResM UdpSocketM := .ok s
def listenerTryCloneM (s : TcpListenerM) : NetResM TcpListenerM := .ok s

def tcpPeekM (streamRead : TcpStreamM → Int → NetResM (List Nat))
    (s : TcpStreamM) (maxBytes : Int) : NetResM (List Nat) :=
  streamRead s maxBytes

theorem passthroughWrappersM_spec
    (read : TcpStreamM → Int → NetResM (List Nat))
    (udp : UdpSocketM) (tcp : TcpStreamM) (listener : TcpListenerM)
    (maxBytes : Int) :
    udpPeerAddrM udp = .ok udp.address ∧
    udpTryCloneM udp = .ok udp ∧
    listenerTryCloneM listener = .ok listener ∧
    tcpPeekM read tcp maxBytes = read tcp maxBytes := by
  simp [udpPeerAddrM, udpTryCloneM, listenerTryCloneM, tcpPeekM]

end Net3xMore

/-! ## `taskx.x`: fn-pointer wakers, context builder and future wrappers -/

namespace TaskxMore

structure WakerM where
  data : Int
  id : Int

def wakerNewM (data : Int) : WakerM := { data := data, id := 1 }
def wakerNoopM : WakerM := { data := 0, id := 0 }
def wakerFromFnPtrM : WakerM := { data := 0, id := 1 }
def wakerFnM : WakerM := wakerNewM 0

def localWakerNewM (data : Int) : WakerM := { data := data, id := 1 }
def localWakerFromFnPtrM : WakerM := { data := 0, id := 1 }
def localWakerFromRawM (rawData vtable : Int) : WakerM :=
  { data := rawData, id := vtable }
def localWakerNoopM : WakerM := { data := 0, id := 0 }
def localWakerFnM : WakerM := localWakerNewM 0

theorem wakerFnWrappersM_spec :
    wakerFnM = wakerFromFnPtrM ∧
    localWakerFnM = localWakerFromFnPtrM ∧
    wakerFnM = wakerNewM 0 ∧
    localWakerFnM = localWakerNewM 0 ∧
    wakerFnM.data = 0 ∧ wakerFnM.id = 1 ∧
    localWakerFnM.data = 0 ∧ localWakerFnM.id = 1 ∧
    (∀ rawData vtable,
      (localWakerFromRawM rawData vtable).data = rawData ∧
      (localWakerFromRawM rawData vtable).id = vtable) := by
  simp [wakerFnM, wakerFromFnPtrM, localWakerFnM, localWakerFromFnPtrM,
    wakerNewM, localWakerNewM, localWakerFromRawM]

structure TaskContextM where
  mainWaker : WakerM
  localWaker : WakerM
  extValue : Int

structure TaskContextBuilderM where
  builderWaker : WakerM
  builderLocal : WakerM
  builderExt : Int

structure ReadyFutureM (α : Type) where
  value : α

inductive PollM (α : Type) where
  | ready (value : α)
  | pending

def contextNewM (w : WakerM) : TaskContextM :=
  { mainWaker := w, localWaker := localWakerNoopM, extValue := 0 }

def contextWakerM (c : TaskContextM) : WakerM := c.mainWaker
def contextLocalWakerM (c : TaskContextM) : WakerM := c.localWaker
def contextExtM (c : TaskContextM) : Int := c.extValue

def contextBuilderNewM : TaskContextBuilderM :=
  { builderWaker := wakerNoopM, builderLocal := localWakerNoopM,
    builderExt := 0 }

def contextBuilderWakerM (b : TaskContextBuilderM) (w : WakerM) :
    TaskContextBuilderM :=
  { b with builderWaker := w }

def contextBuilderFromWakerM (w : WakerM) : TaskContextBuilderM :=
  contextBuilderWakerM contextBuilderNewM w

def contextBuilderBuildM (b : TaskContextBuilderM) : TaskContextM :=
  { mainWaker := b.builderWaker, localWaker := b.builderLocal,
    extValue := b.builderExt }

def readyPollM {α : Type} (v : α) : PollM α := .ready v
def futurePendingM : Int := 0
def futurePollM {α : Type} (f : ReadyFutureM α) : PollM α :=
  .ready f.value
def futureIntoFutureM {α : Type} (v : α) : ReadyFutureM α :=
  { value := v }

theorem contextFutureWrappersM_spec :
    (∀ w : WakerM,
      (contextBuilderFromWakerM w).builderWaker = w ∧
      (contextBuilderFromWakerM w).builderLocal = localWakerNoopM ∧
      (contextBuilderFromWakerM w).builderExt = 0 ∧
      (contextBuilderBuildM (contextBuilderFromWakerM w)).mainWaker = w ∧
      (contextBuilderBuildM (contextBuilderFromWakerM w)).localWaker =
        localWakerNoopM ∧
      (contextBuilderBuildM (contextBuilderFromWakerM w)).extValue = 0) ∧
    (∀ c : TaskContextM,
      contextWakerM c = c.mainWaker ∧
      contextLocalWakerM c = c.localWaker ∧
      contextExtM c = c.extValue) ∧
    (∀ w : WakerM,
      (contextNewM w).mainWaker = w ∧
      (contextNewM w).localWaker = localWakerNoopM ∧
      (contextNewM w).extValue = 0) ∧
    (∀ {α : Type} (v : α),
      readyPollM v = PollM.ready v ∧
      futurePollM (futureIntoFutureM v) = PollM.ready v) ∧
    futurePendingM = 0 := by
  simp [contextBuilderFromWakerM, contextBuilderWakerM,
    contextBuilderBuildM, contextBuilderNewM, localWakerNoopM,
    contextWakerM, contextLocalWakerM, contextExtM, contextNewM,
    readyPollM, futurePollM, futureIntoFutureM, futurePendingM]

end TaskxMore

/-! ## `mirx.x`: remaining MIR builder constructors and failure paths -/

namespace MirxMore

structure MirOpM where
  opcode : String
  target : Int
  value : Int

def mirOpM (opcode : String) (target value : Int) : MirOpM :=
  { opcode := opcode, target := target, value := value }

def mirCastPtrToPtrM (target value : Int) : MirOpM :=
  mirOpM "cast_ptr_to_ptr" target value
def mirPtrMetadataM (target value : Int) : MirOpM :=
  mirOpM "ptr_metadata" target value
def mirReturnToM (target : Int) : MirOpM :=
  mirOpM "return_to" target 0
def mirReturnToArgM (target : Int) : MirOpM :=
  mirOpM "return_to_arg" target 0
def mirSetDiscriminantM (target value : Int) : MirOpM :=
  mirOpM "set_discriminant" target value
def mirStaticMutM (name : String) : MirOpM :=
  mirOpM "static_mut" 0 name.length
def mirStorageDeadM (loc : Int) : MirOpM :=
  mirOpM "storage_dead" loc 0
def mirUnwindActionArgM (target value : Int) : MirOpM :=
  mirOpM "unwind_action_arg" target value
def mirUnwindCleanupM (target : Int) : MirOpM :=
  mirOpM "unwind_cleanup" target 0
def mirUnwindContinueM (target : Int) : MirOpM :=
  mirOpM "unwind_continue" target 0
def mirUnwindResumeM (target : Int) : MirOpM :=
  mirOpM "unwind_resume" target 0
def mirUnwindTerminateM (target : Int) : MirOpM :=
  mirOpM "unwind_terminate" target 0

def mirUnreachableM : Option MirOpM := none
def mirUnwindUnreachableM : Option MirOpM := none

theorem mirExtraBuildersM_spec (op : String) (t v loc : Int)
    (name : String) :
    (mirOpM op t v).opcode = op ∧
    (mirOpM op t v).target = t ∧
    (mirOpM op t v).value = v ∧
    (mirCastPtrToPtrM t v).opcode = "cast_ptr_to_ptr" ∧
    (mirCastPtrToPtrM t v).target = t ∧
    (mirCastPtrToPtrM t v).value = v ∧
    (mirPtrMetadataM t v).opcode = "ptr_metadata" ∧
    (mirPtrMetadataM t v).target = t ∧
    (mirPtrMetadataM t v).value = v ∧
    (mirReturnToM t).opcode = "return_to" ∧
    (mirReturnToM t).target = t ∧
    (mirReturnToM t).value = 0 ∧
    (mirReturnToArgM t).opcode = "return_to_arg" ∧
    (mirReturnToArgM t).target = t ∧
    (mirReturnToArgM t).value = 0 ∧
    (mirSetDiscriminantM t v).opcode = "set_discriminant" ∧
    (mirSetDiscriminantM t v).target = t ∧
    (mirSetDiscriminantM t v).value = v ∧
    (mirStaticMutM name).opcode = "static_mut" ∧
    (mirStaticMutM name).target = 0 ∧
    (mirStaticMutM name).value = name.length ∧
    (mirStorageDeadM loc).opcode = "storage_dead" ∧
    (mirStorageDeadM loc).target = loc ∧
    (mirStorageDeadM loc).value = 0 ∧
    (mirUnwindActionArgM t v).opcode = "unwind_action_arg" ∧
    (mirUnwindActionArgM t v).target = t ∧
    (mirUnwindActionArgM t v).value = v ∧
    (mirUnwindCleanupM t).opcode = "unwind_cleanup" ∧
    (mirUnwindCleanupM t).target = t ∧
    (mirUnwindCleanupM t).value = 0 ∧
    (mirUnwindContinueM t).opcode = "unwind_continue" ∧
    (mirUnwindContinueM t).target = t ∧
    (mirUnwindContinueM t).value = 0 ∧
    (mirUnwindResumeM t).opcode = "unwind_resume" ∧
    (mirUnwindResumeM t).target = t ∧
    (mirUnwindResumeM t).value = 0 ∧
    (mirUnwindTerminateM t).opcode = "unwind_terminate" ∧
    (mirUnwindTerminateM t).target = t ∧
    (mirUnwindTerminateM t).value = 0 ∧
    mirUnreachableM = none ∧ mirUnwindUnreachableM = none := by
  simp [mirOpM, mirCastPtrToPtrM, mirPtrMetadataM, mirReturnToM,
    mirReturnToArgM, mirSetDiscriminantM, mirStaticMutM, mirStorageDeadM,
    mirUnwindActionArgM, mirUnwindCleanupM, mirUnwindContinueM,
    mirUnwindResumeM, mirUnwindTerminateM, mirUnreachableM,
    mirUnwindUnreachableM]

end MirxMore

/-! ## `memaux.x`: alignment accessors and MaybeUninit assume-init wrappers -/

namespace MemauxMore

def alignmentMinM : Int := 1
def alignmentAsUsizeM (a : Int) : Int := a
def alignmentAsNonzeroM (a : Int) : Option Int :=
  if a ≤ 0 then none else some a
def alignmentAsNonzeroUsizeM (a : Int) : Int := a
def alignmentOfM : Int := alignmentMinM
def alignmentOfValM : Int := alignmentMinM

def assumeInitM {α : Type} (slot : Option α) : Option α := slot
def assumeInitRefM {α : Type} (slot : Option α) : Option α :=
  assumeInitM slot
def assumeInitMutM {α : Type} (slot : Option α) : Option α :=
  assumeInitM slot
def assumeInitDropM {α : Type} (_slot : Option α) : Option α := none

theorem memauxAlignmentAssumeInitM_spec :
    alignmentOfM = alignmentMinM ∧
    alignmentOfValM = alignmentMinM ∧
    alignmentMinM = 1 ∧
    (∀ a : Int, alignmentAsUsizeM a = a ∧
      alignmentAsNonzeroUsizeM a = a) ∧
    (∀ a : Int, a ≤ 0 → alignmentAsNonzeroM a = none) ∧
    (∀ a : Int, 0 < a → alignmentAsNonzeroM a = some a) ∧
    (∀ a : Int, alignmentAsNonzeroM a = none ↔ a ≤ 0) ∧
    (∀ {α : Type} (s : Option α),
      assumeInitM s = s ∧
      assumeInitRefM s = assumeInitM s ∧
      assumeInitMutM s = assumeInitM s ∧
      assumeInitDropM s = none) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [alignmentOfM, alignmentMinM]
  · simp [alignmentOfValM, alignmentMinM]
  · simp [alignmentMinM]
  · intro a
    simp [alignmentAsUsizeM, alignmentAsNonzeroUsizeM]
  · intro a h
    unfold alignmentAsNonzeroM
    rw [ite_eq_left h]
  · intro a h
    unfold alignmentAsNonzeroM
    have hnot : ¬ a ≤ 0 := by omega
    rw [ite_eq_right hnot]
  · intro a
    unfold alignmentAsNonzeroM
    by_cases h : a ≤ 0
    · rw [ite_eq_left h]
      simp [h]
    · rw [ite_eq_right h]
      simp [h]
  · intro α s
    simp [assumeInitM, assumeInitRefM, assumeInitMutM,
      assumeInitDropM]

end MemauxMore

/-! ## `typeinfox.x`: all sixteen TypeKind constructor wrappers -/

namespace TypeinfoMore

inductive TypeKindCM where
  | array | bool_kind | char_kind | dyn_trait | enum_kind | float_kind
  | fn_ptr | int_kind | other | pointer | reference | slice | str_kind
  | struct_kind | tuple | union_kind
deriving DecidableEq

def typeKindArrayM : TypeKindCM := .array
def typeKindBoolM : TypeKindCM := .bool_kind
def typeKindCharM : TypeKindCM := .char_kind
def typeKindDynTraitM : TypeKindCM := .dyn_trait
def typeKindEnumM : TypeKindCM := .enum_kind
def typeKindFloatM : TypeKindCM := .float_kind
def typeKindFnPtrM : TypeKindCM := .fn_ptr
def typeKindIntM : TypeKindCM := .int_kind
def typeKindOtherM : TypeKindCM := .other
def typeKindPointerM : TypeKindCM := .pointer
def typeKindReferenceM : TypeKindCM := .reference
def typeKindSliceM : TypeKindCM := .slice
def typeKindStrM : TypeKindCM := .str_kind
def typeKindStructM : TypeKindCM := .struct_kind
def typeKindTupleM : TypeKindCM := .tuple
def typeKindUnionM : TypeKindCM := .union_kind

def allTypeKindsM : List TypeKindCM :=
  [typeKindArrayM, typeKindBoolM, typeKindCharM, typeKindDynTraitM,
    typeKindEnumM, typeKindFloatM, typeKindFnPtrM, typeKindIntM,
    typeKindOtherM, typeKindPointerM, typeKindReferenceM, typeKindSliceM,
    typeKindStrM, typeKindStructM, typeKindTupleM, typeKindUnionM]

theorem typeKindAllM_pairwise_distinct : allTypeKindsM.Nodup := by
  decide

end TypeinfoMore

/-! ## `rangex.x`: range constructors and inclusive-iterator stepping -/

namespace RangeMore

structure RangeCM where
  start : Int
  end_ : Int

structure RangeIterCM where
  current : Int
  end_ : Int
  inclusive : Bool
  done_ : Bool

structure RangeInclusiveCM where
  start : Int
  end_ : Int

structure RangeInclusiveIterCM where
  current : Int
  end_ : Int
  done_ : Bool

structure RangeFromCM where
  start : Int

structure RangeFromIterCM where
  current : Int

def rangeNewM (start end_ : Int) : RangeCM :=
  { start := start, end_ := end_ }

def rangeIterM (r : RangeCM) : RangeIterCM :=
  { current := r.start, end_ := r.end_, inclusive := false, done_ := false }

def rangeInclusiveNewM (start end_ : Int) : RangeInclusiveCM :=
  { start := start, end_ := end_ }

def rangeInclusiveStartM (r : RangeInclusiveCM) : Int := r.start
def rangeInclusiveEndM (r : RangeInclusiveCM) : Int := r.end_

def rangeInclusiveIterM (r : RangeInclusiveCM) : RangeInclusiveIterCM :=
  { current := r.start, end_ := r.end_, done_ := false }

def rangeFromM (start : Int) : RangeFromCM := { start := start }
def rangeFromIterM (r : RangeFromCM) : RangeFromIterCM :=
  { current := r.start }

def rangeInclusiveIterNextM (it : RangeInclusiveIterCM) :
    Option Int × RangeInclusiveIterCM :=
  if it.done_ then (none, it)
  else if it.current > it.end_ then
    (none, { it with done_ := true })
  else
    let value := it.current
    (some value,
      { it with current := value + 1, done_ := decide (value = it.end_) })

theorem rangeConstructorsIterM_spec (s e : Int) :
    ((rangeNewM s e).start = s ∧
      (rangeNewM s e).end_ = e ∧
      (rangeIterM (rangeNewM s e)).current = s ∧
      (rangeIterM (rangeNewM s e)).end_ = e ∧
      (rangeIterM (rangeNewM s e)).inclusive = false ∧
      (rangeIterM (rangeNewM s e)).done_ = false ∧
      rangeInclusiveStartM (rangeInclusiveNewM s e) = s ∧
      rangeInclusiveEndM (rangeInclusiveNewM s e) = e ∧
      (rangeInclusiveIterM (rangeInclusiveNewM s e)).current = s ∧
      (rangeInclusiveIterM (rangeInclusiveNewM s e)).end_ = e ∧
      (rangeInclusiveIterM (rangeInclusiveNewM s e)).done_ = false ∧
      (rangeFromIterM (rangeFromM s)).current = s) ∧
    (∀ it : RangeInclusiveIterCM, it.done_ = true →
      (rangeInclusiveIterNextM it).1 = none) ∧
    (s ≤ e →
      (rangeInclusiveIterNextM
        (rangeInclusiveIterM (rangeInclusiveNewM s e))).1 = some s ∧
      (rangeInclusiveIterNextM
        (rangeInclusiveIterM (rangeInclusiveNewM s e))).2.current = s + 1 ∧
      (rangeInclusiveIterNextM
        (rangeInclusiveIterM (rangeInclusiveNewM s e))).2.done_ =
        decide (s = e)) ∧
    (s > e →
      (rangeInclusiveIterNextM
        (rangeInclusiveIterM (rangeInclusiveNewM s e))).1 = none ∧
      (rangeInclusiveIterNextM
        (rangeInclusiveIterM (rangeInclusiveNewM s e))).2.done_ = true) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [rangeNewM, rangeIterM, rangeInclusiveNewM, rangeInclusiveStartM,
      rangeInclusiveEndM, rangeInclusiveIterM, rangeFromM, rangeFromIterM]
  · intro it hdone
    unfold rangeInclusiveIterNextM
    rw [ite_eq_left hdone]
  · intro hle
    have hnotgt : ¬ s > e := by omega
    simp [rangeInclusiveIterNextM, rangeInclusiveIterM,
      rangeInclusiveNewM, hnotgt]
    rfl
  · intro hgt
    simp [rangeInclusiveIterNextM, rangeInclusiveIterM,
      rangeInclusiveNewM, hgt]

end RangeMore

/-! ## `collx.x`: sorted-set bounds and empty collection constructors -/

namespace CollxMore

def setLowerBoundM : List Int → Int → Option Int
  | [], _ => none
  | x :: xs, v => if v ≤ x then some x else setLowerBoundM xs v

def setUpperBoundM : List Int → Int → Option Int
  | [], _ => none
  | x :: xs, v => if v < x then some x else setUpperBoundM xs v

theorem sortedSetBoundsM_spec (l : List Int) (v : Int) :
    ((∀ x, setLowerBoundM l v = some x → x ∈ l ∧ v ≤ x) ∧
      (setLowerBoundM l v = none → ∀ y ∈ l, y < v) ∧
      ((∃ y, y ∈ l ∧ v ≤ y) → ∃ x, setLowerBoundM l v = some x)) ∧
    ((∀ x, setUpperBoundM l v = some x → x ∈ l ∧ v < x) ∧
      (setUpperBoundM l v = none → ∀ y ∈ l, y ≤ v) ∧
      ((∃ y, y ∈ l ∧ v < y) → ∃ x, setUpperBoundM l v = some x)) := by
  constructor
  · induction l with
    | nil => simp [setLowerBoundM]
    | cons a as ih =>
        unfold setLowerBoundM
        by_cases h : v ≤ a
        · rw [ite_eq_left h]
          constructor
          · intro x hx
            simp only [Option.some.injEq] at hx
            subst hx
            exact ⟨List.mem_cons.mpr (Or.inl rfl), h⟩
          · constructor
            · intro hnone
              simp at hnone
            · intro hex
              exact ⟨a, rfl⟩
        · rw [ite_eq_right h]
          constructor
          · intro x hx
            rcases ih.1 x hx with ⟨hmem, hge⟩
            exact ⟨List.mem_cons.mpr (Or.inr hmem), hge⟩
          · constructor
            · intro hnone y hy
              rcases List.mem_cons.mp hy with rfl | hmem
              · omega
              · exact ih.2.1 hnone y hmem
            · intro hex
              rcases hex with ⟨y, hy, hge⟩
              rcases List.mem_cons.mp hy with rfl | hmem
              · omega
              · rcases ih.2.2 ⟨y, hmem, hge⟩ with ⟨x, hx⟩
                exact ⟨x, hx⟩
  · induction l with
    | nil => simp [setUpperBoundM]
    | cons a as ih =>
        unfold setUpperBoundM
        by_cases h : v < a
        · rw [ite_eq_left h]
          constructor
          · intro x hx
            simp only [Option.some.injEq] at hx
            subst hx
            exact ⟨List.mem_cons.mpr (Or.inl rfl), h⟩
          · constructor
            · intro hnone
              simp at hnone
            · intro hex
              exact ⟨a, rfl⟩
        · rw [ite_eq_right h]
          constructor
          · intro x hx
            rcases ih.1 x hx with ⟨hmem, hgt⟩
            exact ⟨List.mem_cons.mpr (Or.inr hmem), hgt⟩
          · constructor
            · intro hnone y hy
              rcases List.mem_cons.mp hy with rfl | hmem
              · omega
              · exact ih.2.1 hnone y hmem
            · intro hex
              rcases hex with ⟨y, hy, hgt⟩
              rcases List.mem_cons.mp hy with rfl | hmem
              · omega
              · rcases ih.2.2 ⟨y, hmem, hgt⟩ with ⟨x, hx⟩
                exact ⟨x, hx⟩

def emptyMapM : List (Int × Int) := []
def emptyListM {α : Type} : List α := []

theorem emptyCollectM_spec {α : Type} :
    emptyMapM = [] ∧ emptyMapM.length = 0 ∧
    emptyListM (α := α) = [] ∧ (emptyListM (α := α)).length = 0 := by
  simp [emptyMapM, emptyListM]

end CollxMore

/-! ## `cmpx.x`: smallest/largest factory wrappers -/

namespace CmpxMore

def smallestM {α : Type} (factory : Unit → α) : α := factory ()
def largestM {α : Type} (factory : Unit → α) : α := factory ()

theorem smallestLargestM_spec {α : Type} (f g : Unit → α) :
    smallestM f = f () ∧ largestM g = g () := by
  simp [smallestM, largestM]

end CmpxMore

end XDesign.Stdlib.CompatRustMoreC
