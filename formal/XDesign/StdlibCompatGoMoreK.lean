/-
  XDesign.Stdlib.CompatGoMoreK
  ----------------------------
  Additional Lean 4 contract models for small Go compatibility modules under
  `stdlib/ext/compat-go/`:

  * `goquick.x` — `quick.Equal` value equality on typed values, max-count
    configuration resolution, supported kind table (`GoQuickMoreK`);
  * `goembed.x` — last-slash base/parent name extraction, implied-directory
    prefix scan, entry-name lookup, checked slice read (`GoEmbedMoreK`).

  Earlier ledgers inspected: `StdlibCompatGoMore` through `CompatGoMoreJ`
  (`ProofLedgerCompatGoMoreJ.md`) and `StdlibCompatGo2`/`StdlibCompatPure`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatGoMoreK

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace GoQuickMoreK

inductive GQVal where
  | int (n : Nat)
  | str (s : List Nat)
  | boolean (b : Bool)
  | float (n : Nat)
  | char (n : Nat)
  | other (s : List Nat)
  deriving DecidableEq

def gQEqual (a b : GQVal) : Bool :=
  match a, b with
  | .int x, .int y => x == y
  | .str x, .str y => x == y
  | .boolean x, .boolean y => x == y
  | .float x, .float y => x == y
  | .char x, .char y => x == y
  | .int _, _ => false
  | _, .int _ => false
  | .str _, _ => false
  | _, .str _ => false
  | .boolean _, _ => false
  | _, .boolean _ => false
  | .float _, _ => false
  | _, .float _ => false
  | .char _, _ => false
  | _, .char _ => false
  | .other x, .other y => x == y

theorem goquick_equal_reflexive (a : GQVal) : gQEqual a a = true := by
  cases a <;> simp [gQEqual]

theorem goquick_equal_examples :
    gQEqual (.int 3) (.int 3) = true ∧
    gQEqual (.int 3) (.int 4) = false ∧
    gQEqual (.int 3) (.boolean true) = false ∧
    gQEqual (.boolean true) (.int 1) = false ∧
    gQEqual (.str (strC "a")) (.str (strC "a")) = true ∧
    gQEqual (.str (strC "a")) (.str (strC "b")) = false ∧
    gQEqual (.str (strC "a")) (.boolean false) = false ∧
    gQEqual (.boolean true) (.boolean true) = true ∧
    gQEqual (.float 5) (.float 5) = true ∧
    gQEqual (.char 65) (.char 65) = true ∧
    gQEqual (.other [1, 2]) (.other [1, 2]) = true ∧
    gQEqual (.other [1, 2]) (.other [1, 3]) = false ∧
    gQEqual (.other [1]) (.int 1) = false := by decide

def gQGetMaxCount (maxCount : Nat) (scalePos : Bool) (scaled : Nat) : Nat :=
  if maxCount > 0 then maxCount
  else if !scalePos then 100
  else if scaled < 1 then 1 else scaled

theorem goquick_max_count_positive (maxCount : Nat) (scalePos : Bool) (scaled : Nat)
    (h : 0 < maxCount) : gQGetMaxCount maxCount scalePos scaled = maxCount := by
  unfold gQGetMaxCount
  simp [h]

theorem goquick_max_count_default (scaled : Nat) :
    gQGetMaxCount 0 false scaled = 100 := by
  unfold gQGetMaxCount
  simp

theorem goquick_max_count_scaled_pos (scaled : Nat) (h : 1 ≤ scaled) :
    gQGetMaxCount 0 true scaled = scaled := by
  unfold gQGetMaxCount
  have hnot : ¬ scaled < 1 := by omega
  simp [hnot]

theorem goquick_max_count_scaled_zero :
    gQGetMaxCount 0 true 0 = 1 := by
  unfold gQGetMaxCount
  simp

theorem goquick_max_count_examples :
    gQGetMaxCount 50 true 500 = 50 ∧
    gQGetMaxCount 0 false 0 = 100 ∧
    gQGetMaxCount 0 false 500 = 100 ∧
    gQGetMaxCount 0 true 0 = 1 ∧
    gQGetMaxCount 0 true 500 = 500 ∧
    gQGetMaxCount 0 true 1 = 1 := by decide

def gQSupportedKinds : List (List Nat) :=
  [strC "int", strC "int64", strC "uint", strC "uint64", strC "int32",
   strC "uint32", strC "rune", strC "uint8", strC "byte", strC "int8",
   strC "uint16", strC "int16", strC "bool", strC "float64", strC "float32",
   strC "string", strC "character"]

def gQContains : List (List Nat) → List Nat → Bool
  | [], _ => false
  | x :: xs, v => (x == v) || gQContains xs v

theorem goquick_contains_iff (items : List (List Nat)) (value : List Nat) :
    gQContains items value = true ↔ value ∈ items := by
  induction items with
  | nil => simp [gQContains]
  | cons x xs ih =>
      simp [gQContains, ih]
      constructor
      · intro h
        rcases h with h | h
        · exact Or.inl h.symm
        · exact Or.inr h
      · intro h
        rcases h with h | h
        · exact Or.inl h.symm
        · exact Or.inr h

theorem goquick_value_supported_contract (kind : List Nat) :
    gQContains gQSupportedKinds kind = true ↔ kind ∈ gQSupportedKinds := by
  exact goquick_contains_iff gQSupportedKinds kind

theorem goquick_value_supported_examples :
    gQContains gQSupportedKinds (strC "int") = true ∧
    gQContains gQSupportedKinds (strC "bool") = true ∧
    gQContains gQSupportedKinds (strC "float64") = true ∧
    gQContains gQSupportedKinds (strC "character") = true ∧
    gQContains gQSupportedKinds (strC "complex128") = false ∧
    gQContains gQSupportedKinds (strC "") = false ∧
    gQContains gQSupportedKinds (strC "Int") = false := by decide

end GoQuickMoreK

namespace GoEmbedMoreK

def gELastSlash : List Nat → Option Nat
  | [] => none
  | c :: cs =>
      match gELastSlash cs with
      | some i => some (i + 1)
      | none => if c = 47 then some 0 else none

def gEBaseName (name : List Nat) : List Nat :=
  match gELastSlash name with
  | some i => name.drop (i + 1)
  | none => name

def gEParentName (name : List Nat) : List Nat :=
  match gELastSlash name with
  | some i => name.take i
  | none => []

def gEPrefix (p s : List Nat) : Bool :=
  match p, s with
  | [], _ => true
  | _ :: _, [] => false
  | a :: ps, b :: bs => (a == b) && gEPrefix ps bs

def gEAnyPrefix (pref : List Nat) : List (List Nat) → Bool
  | [] => false
  | n :: ns => gEPrefix pref n || gEAnyPrefix pref ns

def gEIsImpliedDir (names : List (List Nat)) (name : List Nat) : Bool :=
  gEAnyPrefix (name ++ [47]) names

def gEFindName (names : List (List Nat)) (name : List Nat) : Option (List Nat) :=
  match names with
  | [] => none
  | n :: ns => if n = name then some n else gEFindName ns name

def gEFileRead (data : List Nat) (offset maxBytes : Nat) : List Nat × Nat :=
  if offset ≥ data.length ∨ maxBytes = 0 then ([], offset)
  else
    let part := (data.drop offset).take maxBytes
    (part, offset + part.length)

def gEFileReadChecked (isDir : Bool) (data : List Nat) (offset maxBytes : Nat) :
    Option (List Nat × Nat) :=
  if isDir then none else some (gEFileRead data offset maxBytes)

theorem goembed_last_slash_none_iff (name : List Nat) :
    gELastSlash name = none ↔ 47 ∉ name := by
  induction name with
  | nil => simp [gELastSlash]
  | cons c cs ih =>
      by_cases hc : c = 47
      · subst hc
        cases h : gELastSlash cs with
        | none => simp [gELastSlash, h]
        | some i => simp [gELastSlash, h]
      · have hc' : 47 ≠ c := fun hh => hc hh.symm
        simp only [gELastSlash]
        cases h : gELastSlash cs with
        | none => simp [h, ih.mp h, hc, hc', List.mem_cons]
        | some i =>
            have hmem : 47 ∈ cs := by
              by_cases hmem : 47 ∈ cs
              · exact hmem
              · have hnone := ih.mpr hmem
                rw [h] at hnone
                simp at hnone
            simp [h, hc', hmem, List.mem_cons]

theorem goembed_base_parent_no_slash (name : List Nat) (h : 47 ∉ name) :
    gEBaseName name = name ∧ gEParentName name = [] := by
  unfold gEBaseName gEParentName
  rw [(goembed_last_slash_none_iff name).mpr h]
  simp

theorem goembed_base_name_examples :
    gEBaseName (strC "a/b/c") = strC "c" ∧
    gEBaseName (strC "a/b") = strC "b" ∧
    gEBaseName (strC "abc") = strC "abc" ∧
    gEBaseName (strC "a/") = [] ∧
    gEBaseName (strC "/a") = strC "a" ∧
    gEBaseName [] = [] := by decide

theorem goembed_parent_name_examples :
    gEParentName (strC "a/b/c") = strC "a/b" ∧
    gEParentName (strC "a/b") = strC "a" ∧
    gEParentName (strC "abc") = [] ∧
    gEParentName (strC "/a") = [] ∧
    gEParentName (strC "a/") = strC "a" ∧
    gEParentName [] = [] := by decide

theorem goembed_prefix_spec (p s : List Nat) (h : gEPrefix p s = true) :
    ∃ t, s = p ++ t := by
  induction p generalizing s with
  | nil => exact ⟨s, by simp⟩
  | cons a ps ih =>
      cases s with
      | nil => simp [gEPrefix] at h
      | cons b bs =>
          simp [gEPrefix] at h
          obtain ⟨hbeq, hpre⟩ := h
          have hab : a = b := by simpa using hbeq
          subst hab
          obtain ⟨t, ht⟩ := ih bs hpre
          exact ⟨t, by simp [ht]⟩

theorem goembed_any_prefix_contract (pref : List Nat) (names : List (List Nat)) :
    gEAnyPrefix pref names = true ↔
      ∃ n ∈ names, gEPrefix pref n = true := by
  induction names with
  | nil => simp [gEAnyPrefix]
  | cons n ns ih =>
      simp [gEAnyPrefix, ih]

theorem goembed_is_implied_dir_iff (names : List (List Nat)) (name : List Nat) :
    gEIsImpliedDir names name = true ↔
      ∃ n ∈ names, gEPrefix (name ++ [47]) n = true := by
  unfold gEIsImpliedDir
  exact goembed_any_prefix_contract (name ++ [47]) names

theorem goembed_is_implied_dir_examples :
    gEIsImpliedDir [strC "a/b.txt", strC "c"] (strC "a") = true ∧
    gEIsImpliedDir [strC "a/b.txt", strC "c"] (strC "a/b.txt") = false ∧
    gEIsImpliedDir [strC "a/b.txt", strC "c"] (strC "c") = false ∧
    gEIsImpliedDir [strC "a/b.txt", strC "c"] (strC "x") = false ∧
    gEIsImpliedDir [] (strC "a") = false ∧
    gEIsImpliedDir [strC "a"] (strC "a/") = false := by decide

theorem goembed_find_iff (names : List (List Nat)) (name : List Nat) :
    (∃ r, gEFindName names name = some r) ↔ name ∈ names := by
  induction names with
  | nil => simp [gEFindName]
  | cons n ns ih =>
      by_cases h : n = name
      · subst h
        simp [gEFindName]
      · have h' : name ≠ n := fun hh => h hh.symm
        simp [gEFindName, h, h', ih, List.mem_cons]

theorem goembed_find_examples :
    gEFindName [strC "a", strC "b", strC "a"] (strC "a") = some (strC "a") ∧
    gEFindName [strC "a", strC "b"] (strC "b") = some (strC "b") ∧
    gEFindName [strC "a", strC "b"] (strC "c") = none ∧
    gEFindName [] (strC "a") = none := by decide

theorem goembed_file_read_zero_or_past (data : List Nat) (offset : Nat)
    (h : offset ≥ data.length ∨ 0 = 0) :
    gEFileRead data offset 0 = ([], offset) := by
  unfold gEFileRead
  have hcond : offset ≥ data.length ∨ 0 = 0 := by omega
  simp [hcond]

theorem goembed_file_read_dir (data : List Nat) (offset maxBytes : Nat) :
    gEFileReadChecked true data offset maxBytes = none := by
  simp [gEFileReadChecked]

theorem goembed_file_read_not_dir (data : List Nat) (offset maxBytes : Nat) :
    gEFileReadChecked false data offset maxBytes =
      some (gEFileRead data offset maxBytes) := by
  simp [gEFileReadChecked]

theorem goembed_file_read_examples :
    gEFileRead [1, 2, 3, 4, 5] 0 2 = ([1, 2], 2) ∧
    gEFileRead [1, 2, 3, 4, 5] 2 2 = ([3, 4], 4) ∧
    gEFileRead [1, 2, 3, 4, 5] 4 10 = ([5], 5) ∧
    gEFileRead [1, 2, 3] 3 2 = ([], 3) ∧
    gEFileRead [1, 2, 3] 1 0 = ([], 1) ∧
    gEFileRead [] 0 5 = ([], 0) := by decide

end GoEmbedMoreK

end XDesign.Stdlib.CompatGoMoreK
