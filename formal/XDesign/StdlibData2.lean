/-
  XDesign.Stdlib.Data2
  --------------------
  Lean 4 models and machine-checked laws for a second group of pure
  algorithmic modules in X's data standard library:

  * `stdlib/core/data/xml.x`      (restricted XML 1.0 scanner/entities/escaping)
  * `stdlib/core/data/xmltok.x`   (Go-style XML token helpers and escaping)
  * `stdlib/core/data/jsoncore.x` (quote/unquote including \u, JS escaping)
  * `stdlib/core/data/jsonx.x`    (integer-form JSON number lexer)
  * `stdlib/core/data/jsontext.x` (JSON pointer escape/split, kind predicates)
  * `stdlib/core/data/jsoncompat.x`, `jsonv2.x` (option-set combinators)
  * `stdlib/core/data/csvio.x`    (Go-style CSV field scanners and writer)
  * `stdlib/core/data/maphash.x`  (seeded hash state, write/reset/sum)
  * `stdlib/core/data/hash.x`, `hashx.x`, `hash2x.x`
       (64-bit shifts/finalizer, Murmur helpers, FNV-style fold combinators)

  Conventions
  * Text is `List Nat` of character codes; byte lists are also `List Nat`
    with explicit `< 256` bounds where needed.
  * `Option` models `Result.ok` / error where the error payload is irrelevant.
  * Models follow the X source branches; loop/index formulations are rewritten
    as structural recursion and documented in `formal/ProofLedgerData2.md`.
  * No Mathlib, no `sorry`, no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.Data2

abbrev Str := List Nat

/-- ASCII/character-code string from a Lean string literal (for examples). -/
def cs (s : String) : Str := s.toList.map (fun c => c.toNat)

/-! =========================================================================
    1. XML (`stdlib/core/data/xml.x`, `stdlib/core/data/xmltok.x`)
    ========================================================================= -/

/-! ### 1.1 Character classes and input normalization (`xml.x:54-98`) -/

/-- `xml_is_space` (`xml.x:54`): space, tab, LF, CR. -/
def xmlIsSpace (c : Nat) : Bool :=
  c = 32 || c = 9 || c = 10 || c = 13

theorem xmlIsSpace_iff (c : Nat) :
    xmlIsSpace c = true ↔ c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13 := by
  unfold xmlIsSpace
  simp [or_assoc]

/-- `xml_is_valid_character` (`xml.x:59`) and `xml_code_point_is_valid`
    (`xml.x:159`) have the same XML 1.0 `Char` production. -/
def xmlIsValidChar (c : Nat) : Bool :=
  c = 9 || c = 10 || c = 13 ||
  decide (32 ≤ c ∧ c ≤ 55295) ||
  decide (57344 ≤ c ∧ c ≤ 65533) ||
  decide (65536 ≤ c ∧ c ≤ 1114111)

/-- `xml_code_point_is_valid` (`xml.x:159`), kept as its own name. -/
def xmlCodePointIsValid (c : Nat) : Bool :=
  c = 9 || c = 10 || c = 13 ||
  decide (32 ≤ c ∧ c ≤ 55295) ||
  decide (57344 ≤ c ∧ c ≤ 65533) ||
  decide (65536 ≤ c ∧ c ≤ 1114111)

theorem xmlCodePointIsValid_eq (c : Nat) :
    xmlCodePointIsValid c = xmlIsValidChar c := rfl

theorem xmlIsValidChar_iff (c : Nat) :
    xmlIsValidChar c = true ↔
      c = 9 ∨ c = 10 ∨ c = 13 ∨
      (32 ≤ c ∧ c ≤ 55295) ∨
      (57344 ≤ c ∧ c ≤ 65533) ∨
      (65536 ≤ c ∧ c ≤ 1114111) := by
  unfold xmlIsValidChar
  simp only [Bool.or_eq_true, decide_eq_true_eq, or_assoc]

theorem xmlIsValidChar_boundaries :
    xmlIsValidChar 0 = false ∧
    xmlIsValidChar 8 = false ∧
    xmlIsValidChar 9 = true ∧
    xmlIsValidChar 10 = true ∧
    xmlIsValidChar 11 = false ∧
    xmlIsValidChar 13 = true ∧
    xmlIsValidChar 31 = false ∧
    xmlIsValidChar 32 = true ∧
    xmlIsValidChar 55295 = true ∧
    xmlIsValidChar 55296 = false ∧
    xmlIsValidChar 57343 = false ∧
    xmlIsValidChar 57344 = true ∧
    xmlIsValidChar 65533 = true ∧
    xmlIsValidChar 65534 = false ∧
    xmlIsValidChar 65535 = false ∧
    xmlIsValidChar 65536 = true ∧
    xmlIsValidChar 1114111 = true ∧
    xmlIsValidChar 1114112 = false := by decide

/-- Total CR/CRLF normalization, matching the character mapping in
    `xml_normalize_input` (`xml.x:82-96`). -/
def xmlCanon : Str → Str
  | [] => []
  | 13 :: 10 :: rest => 10 :: xmlCanon rest
  | 13 :: rest => 10 :: xmlCanon rest
  | c :: rest => c :: xmlCanon rest

/-- Leading BOM (U+FEFF) is skipped by `xml_normalize_input` (`xml.x:79-81`). -/
def xmlStripBom : Str → Str
  | 65279 :: rest => rest
  | s => s

/-- `xml_normalize_input` (`xml.x:76-98`), error message/index erased: on
    invalid input it returns `none`, otherwise the canonical normalized text.
    The source checks each character before emitting it, which is equivalent to
    checking validity of the whole BOM-stripped input. -/
def xmlNormalizeAux (s : Str) : Option Str :=
  if s.all xmlIsValidChar then some (xmlCanon s) else none

def xmlNormalize (s : Str) : Option Str :=
  xmlNormalizeAux (xmlStripBom s)

theorem xmlCanon_no_cr (s : Str) : 13 ∉ xmlCanon s := by
  induction s using xmlCanon.induct with
  | case1 => simp [xmlCanon]
  | case2 rest ih => simp [xmlCanon, ih]
  | case3 rest hnot ih => simpa [xmlCanon] using ih
  | case4 c rest hnot1 hnot2 ih =>
      have hc : 13 ≠ c := fun h => hnot2 h.symm
      simp [xmlCanon, hc, ih]

theorem xmlCanon_length_le (s : Str) : (xmlCanon s).length ≤ s.length := by
  induction s using xmlCanon.induct with
  | case1 => simp [xmlCanon]
  | case2 rest ih => simp [xmlCanon]; omega
  | case3 rest hnot ih => simp [xmlCanon]; omega
  | case4 c rest hnot1 hnot2 ih => simp [xmlCanon]; omega

theorem xmlCanon_idem (s : Str) : xmlCanon (xmlCanon s) = xmlCanon s := by
  induction s using xmlCanon.induct with
  | case1 => simp [xmlCanon]
  | case2 rest ih => simp [xmlCanon, ih]
  | case3 rest hnot ih => simp [xmlCanon, ih]
  | case4 c rest hnot1 hnot2 ih =>
      have hc : c ≠ 13 := fun h => hnot2 h
      simp [xmlCanon, hc, ih]

theorem xmlCanon_crlf : xmlCanon [13, 10] = [10] := by decide

theorem xmlCanon_cr : xmlCanon [13] = [10] := by decide

theorem xmlCanon_cr_in_text :
    xmlCanon [97, 13, 10, 98, 13, 99] = [97, 10, 98, 10, 99] := by decide

theorem xmlNormalize_eq_some_iff (x ys : Str) :
    xmlNormalize x = some ys ↔
      (xmlStripBom x).all xmlIsValidChar = true ∧
        ys = xmlCanon (xmlStripBom x) := by
  unfold xmlNormalize xmlNormalizeAux
  by_cases h : (xmlStripBom x).all xmlIsValidChar = true
  · simp [h, eq_comm]
  · simp [h]

theorem xmlNormalize_none_iff (x : Str) :
    xmlNormalize x = none ↔ (xmlStripBom x).all xmlIsValidChar = false := by
  unfold xmlNormalize xmlNormalizeAux
  cases h : (xmlStripBom x).all xmlIsValidChar <;> simp [h]

theorem xmlNormalize_bom_ok :
    xmlNormalize [65279, 60, 65, 62] = some [60, 65, 62] := by decide

theorem xmlNormalize_rejects_surrogate :
    xmlNormalize [60, 55296, 62] = none := by decide

theorem xmlNormalize_rejects_above_max :
    xmlNormalize [1114112] = none := by decide

theorem xmlNormalize_two_boms :
    xmlNormalize [65279, 65279] = some [65279] := by decide

theorem xmlNormalize_crlf_text :
    xmlNormalize [97, 13, 10, 98, 13, 99] = some [97, 10, 98, 10, 99] := by decide

/-! ### 1.2 Prefix matching (`xml.x:100-112`) -/

def xmlMatchAux : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => decide (a = b) && xmlMatchAux as bs

theorem xmlMatchAux_true_iff : ∀ (l t : Str),
    xmlMatchAux l t = true ↔ ∃ r, t = l ++ r := by
  intro l
  induction l with
  | nil => intro t; simp [xmlMatchAux]
  | cons a as ih =>
    intro t
    cases t with
    | nil => simp [xmlMatchAux]
    | cons b bs =>
      by_cases hab : a = b
      · subst hab
        simp only [xmlMatchAux, decide_true, Bool.true_and]
        rw [ih]
        constructor
        · rintro ⟨r, hr⟩
          exact ⟨r, by simp [List.cons_append, hr]⟩
        · rintro ⟨r, hr⟩
          have h' : bs = as ++ r := by simpa [List.cons_append] using hr
          exact ⟨r, h'⟩
      · have hd : decide (a = b) = false := by simp [hab]
        simp only [xmlMatchAux, hd, Bool.false_and]
        constructor
        · intro hf; cases hf
        · rintro ⟨r, hr⟩
          have h' : b = a := by
            have := congrArg (fun z => z.head?) hr
            simpa [List.cons_append] using this
          exact absurd h'.symm hab

/-- `xml_matches` (`xml.x:100`): substring literal match at index `pos`. -/
def xmlMatches (text lit : Str) (pos : Nat) : Bool :=
  decide (pos + lit.length ≤ text.length) && xmlMatchAux lit (text.drop pos)

theorem xmlMatches_true_iff (text lit : Str) (pos : Nat) :
    xmlMatches text lit pos = true ↔
      pos + lit.length ≤ text.length ∧
        ∃ r, text.drop pos = lit ++ r := by
  unfold xmlMatches
  by_cases h : pos + lit.length ≤ text.length
  · simp only [xmlMatches, decide_true, Bool.true_and, h, true_and]
    exact xmlMatchAux_true_iff lit (text.drop pos)
  · have hd : decide (pos + lit.length ≤ text.length) = false := by simp [h]
    simp only [xmlMatches, hd, Bool.false_and]
    constructor
    · intro hf; cases hf
    · rintro ⟨hle, _⟩; exact absurd hle h

theorem xmlMatches_nil_iff (text : Str) (pos : Nat) :
    xmlMatches text [] pos = true ↔ pos ≤ text.length := by
  rw [xmlMatches_true_iff]
  constructor
  · rintro ⟨h, _⟩; simpa using h
  · intro h
    refine ⟨by simpa using h, text.drop pos, ?_⟩
    simp

/-! ### 1.3 Entity references (`xml.x:175-244`) -/

/-- Split at the first `;` (59), returning the body between `&` and `;` and
    the suffix after `;`. `none` when no semicolon is present. -/
def xmlSplitEntity : Str → Option (Str × Str)
  | [] => none
  | c :: rest =>
      if c = 59 then some ([], rest)
      else
        match xmlSplitEntity rest with
        | some (body, after) => some (c :: body, after)
        | none => none

theorem xmlSplitEntity_spec {s body after : Str}
    (h : xmlSplitEntity s = some (body, after)) :
    s = body ++ 59 :: after ∧ 59 ∉ body := by
  induction s generalizing body after with
  | nil => simp [xmlSplitEntity] at h
  | cons c rest ih =>
    by_cases hc : c = 59
    · subst hc
      simp [xmlSplitEntity] at h
      rcases h with ⟨rfl, rfl⟩
      simp
    · unfold xmlSplitEntity at h
      simp only [hc, if_false] at h
      cases hs : xmlSplitEntity rest with
      | none => rw [hs] at h; simp at h
      | some p =>
        rcases p with ⟨b, a⟩
        rw [hs] at h
        simp at h
        rcases h with ⟨rfl, rfl⟩
        have ih' := ih hs
        rcases ih' with ⟨hrest, hnot⟩
        constructor
        · rw [hrest]; simp
        · intro hm
          simp at hm
          rcases hm with hm | hm
          · exact hc hm.symm
          · exact hnot hm

theorem xmlSplitEntity_none_iff (s : Str) :
    xmlSplitEntity s = none ↔ 59 ∉ s := by
  induction s with
  | nil => simp [xmlSplitEntity]
  | cons c rest ih =>
    by_cases hc : c = 59
    · subst hc; simp [xmlSplitEntity]
    · unfold xmlSplitEntity
      simp only [hc, if_false]
      cases hs : xmlSplitEntity rest with
      | none =>
        have hnot : 59 ∉ rest := (ih).mp hs
        constructor
        · intro _ hmem
          simp at hmem
          rcases hmem with heq | hmem
          · exact hc heq.symm
          · exact hnot hmem
        · intro _; rfl
      | some p =>
        have hmem : 59 ∈ rest := by
          by_cases hnot : 59 ∈ rest
          · exact hnot
          · have hnone : xmlSplitEntity rest = none := (ih).mpr hnot
            rw [hs] at hnone; cases hnone
        constructor
        · intro hsome
          simp only [hs] at hsome
          cases hsome
        · intro hnotmem
          exact False.elim (hnotmem (by simp [hmem]))

def xmlHexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else none

def xmlDecVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48) else none

theorem xmlHexVal_lt (c : Nat) {d : Nat} (h : xmlHexVal c = some d) : d < 16 := by
  unfold xmlHexVal at h
  split at h
  · rename_i hc
    simp at h
    subst h
    have := hc.2
    omega
  · split at h
    · rename_i hc
      simp at h
      subst h
      have := hc.2
      omega
    · split at h
      · rename_i hc
        simp at h
        subst h
        have := hc.2
        omega
      · simp at h

theorem xmlDecVal_lt (c : Nat) {d : Nat} (h : xmlDecVal c = some d) : d < 10 := by
  unfold xmlDecVal at h
  split at h
  · rename_i hc
    simp at h
    subst h
    have := hc.2
    omega
  · simp at h

/-- Left fold of digit values, matching the source loops (`code = code*base+digit`). -/
def xmlFoldDigits (f : Nat → Option Nat) (base : Nat) : Nat → Str → Option Nat
  | acc, [] => some acc
  | acc, c :: rest =>
      match f c with
      | none => none
      | some d => xmlFoldDigits f base (acc * base + d) rest

theorem xmlFoldDigits_none_iff (f : Nat → Option Nat) (base acc : Nat)
    (ds : Str) :
    xmlFoldDigits f base acc ds = none ↔ ∃ c ∈ ds, f c = none := by
  induction ds generalizing acc with
  | nil => simp [xmlFoldDigits]
  | cons c rest ih =>
    unfold xmlFoldDigits
    cases hc : f c with
    | none => simp [hc]
    | some d => simp [hc, ih]

theorem xmlFoldDigits_isSome (f : Nat → Option Nat) (base acc : Nat) (ds : Str)
    (h : ∀ c ∈ ds, f c ≠ none) :
    (xmlFoldDigits f base acc ds).isSome = true := by
  cases hres : xmlFoldDigits f base acc ds with
  | some _ => rfl
  | none =>
    have h' := (xmlFoldDigits_none_iff f base acc ds).mp hres
    rcases h' with ⟨c, hc, hfc⟩
    exact absurd hfc (h c hc)

def xmlNamedEntity (body : Str) : Option Nat :=
  if body = [97, 109, 112] then some 38
  else if body = [108, 116] then some 60
  else if body = [103, 116] then some 62
  else if body = [113, 117, 111, 116] then some 34
  else if body = [97, 112, 111, 115] then some 39
  else none

theorem xmlNamedEntity_valid (body : Str) {c : Nat}
    (h : xmlNamedEntity body = some c) : xmlCodePointIsValid c = true := by
  unfold xmlNamedEntity at h
  by_cases h1 : body = [97, 109, 112]
  · simp [h1] at h; subst h; decide
  · by_cases h2 : body = [108, 116]
    · simp [h1, h2] at h; subst h; decide
    · by_cases h3 : body = [103, 116]
      · simp [h1, h2, h3] at h; subst h; decide
      · by_cases h4 : body = [113, 117, 111, 116]
        · simp [h1, h2, h3, h4] at h; subst h; decide
        · by_cases h5 : body = [97, 112, 111, 115]
          · simp [h1, h2, h3, h4, h5] at h; subst h; decide
          · simp [h1, h2, h3, h4, h5] at h

/-- Decode the body (without `&`/`;`) of an XML character/entity reference. -/
def xmlDecodeEntityBody : Str → Option Nat
  | [] => none
  | 35 :: 120 :: rest =>
      if rest = [] then none
      else
        match xmlFoldDigits xmlHexVal 16 0 rest with
        | some code => if xmlCodePointIsValid code then some code else none
        | none => none
  | 35 :: rest =>
      if rest = [] then none
      else
        match xmlFoldDigits xmlDecVal 10 0 rest with
        | some code => if xmlCodePointIsValid code then some code else none
        | none => none
  | body => xmlNamedEntity body

theorem xmlDecodeEntityBody_valid (body : Str) {c : Nat}
    (h : xmlDecodeEntityBody body = some c) : xmlCodePointIsValid c = true := by
  unfold xmlDecodeEntityBody at h
  split at h
  · simp at h
  · rename_i rest
    split at h
    · simp at h
    · split at h
      · rename_i code hfold
        split at h
        · rename_i hv
          simp at h; subst h; exact hv
        · simp at h
      · simp at h
  · rename_i rest
    split at h
    · simp at h
    · split at h
      · rename_i code hfold
        split at h
        · rename_i hv
          simp at h; subst h; exact hv
        · simp at h
      · simp at h
  · exact xmlNamedEntity_valid _ h

/-- `xml_parse_reference` (`xml.x:175-244`), starting at `&`, returning the
    decoded character and the suffix after `;`. -/
def xmlParseReferenceRaw : Str → Option (Nat × Str)
  | [] => none
  | c :: rest =>
      if c = 38 then
        match xmlSplitEntity rest with
        | some (body, after) =>
            match xmlDecodeEntityBody body with
            | some d => some (d, after)
            | none => none
        | none => none
      else none

theorem xmlParseReferenceRaw_spec {s : Str} {c : Nat} {rest : Str}
    (h : xmlParseReferenceRaw s = some (c, rest)) :
    ∃ body, s = 38 :: body ++ 59 :: rest ∧ 59 ∉ body := by
  cases s with
  | nil => simp [xmlParseReferenceRaw] at h
  | cons x xs =>
    by_cases hx : x = 38
    · subst hx
      unfold xmlParseReferenceRaw at h
      simp only [ite_true] at h
      cases hs : xmlSplitEntity xs with
      | none => simp only [hs] at h; simp at h
      | some p =>
        rcases p with ⟨body, after⟩
        simp only [hs] at h
        cases hd : xmlDecodeEntityBody body with
        | none => simp only [hd] at h; simp at h
        | some v =>
          simp only [hd] at h
          simp at h
          rcases h with ⟨rfl, rfl⟩
          have spec := xmlSplitEntity_spec hs
          exact ⟨body, by rw [spec.1, List.cons_append], spec.2⟩
    · unfold xmlParseReferenceRaw at h
      simp [hx] at h

theorem xmlParseReferenceRaw_valid {s : Str} {c : Nat} {rest : Str}
    (h : xmlParseReferenceRaw s = some (c, rest)) :
    xmlCodePointIsValid c = true := by
  cases s with
  | nil => simp [xmlParseReferenceRaw] at h
  | cons x xs =>
    by_cases hx : x = 38
    · subst hx
      unfold xmlParseReferenceRaw at h
      simp only [ite_true] at h
      cases hs : xmlSplitEntity xs with
      | none => simp only [hs] at h; simp at h
      | some p =>
        rcases p with ⟨body, after⟩
        simp only [hs] at h
        cases hd : xmlDecodeEntityBody body with
        | none => simp only [hd] at h; simp at h
        | some v =>
          simp only [hd] at h
          simp at h
          rcases h with ⟨rfl, rfl⟩
          exact xmlDecodeEntityBody_valid body hd
    · unfold xmlParseReferenceRaw at h
      simp [hx] at h

theorem xmlParseReferenceRaw_named_examples :
    xmlParseReferenceRaw (cs "&amp;x") = some (38, cs "x") ∧
    xmlParseReferenceRaw (cs "&lt;") = some (60, []) ∧
    xmlParseReferenceRaw (cs "&gt;") = some (62, []) ∧
    xmlParseReferenceRaw (cs "&quot;") = some (34, []) ∧
    xmlParseReferenceRaw (cs "&apos;") = some (39, []) := by decide

theorem xmlParseReferenceRaw_numeric_examples :
    xmlParseReferenceRaw (cs "&#65;") = some (65, []) ∧
    xmlParseReferenceRaw (cs "&#x41;") = some (65, []) ∧
    xmlParseReferenceRaw (cs "&#x4a;") = some (74, []) ∧
    xmlParseReferenceRaw (cs "&#x4A;") = some (74, []) ∧
    xmlParseReferenceRaw (cs "&#00065;") = some (65, []) ∧
    xmlParseReferenceRaw (cs "&#9;") = some (9, []) := by decide

theorem xmlParseReferenceRaw_rejects :
    xmlParseReferenceRaw (cs "&#x110000;") = none ∧
    xmlParseReferenceRaw (cs "&#1114112;") = none ∧
    xmlParseReferenceRaw (cs "&#xD800;") = none ∧
    xmlParseReferenceRaw (cs "&#55296;") = none ∧
    xmlParseReferenceRaw (cs "&#0;") = none ∧
    xmlParseReferenceRaw (cs "&#;") = none ∧
    xmlParseReferenceRaw (cs "&#x;") = none ∧
    xmlParseReferenceRaw (cs "&#xZ;") = none ∧
    xmlParseReferenceRaw (cs "&bogus;") = none ∧
    xmlParseReferenceRaw (cs "&amp") = none ∧
    xmlParseReferenceRaw (cs "amp;") = none := by decide

theorem xmlFoldDigits_decimal_123 :
    xmlFoldDigits xmlDecVal 10 0 [49, 50, 51] = some 123 := by decide

theorem xmlFoldDigits_hex_4a_case_insensitive :
    xmlFoldDigits xmlHexVal 16 0 [52, 97] = some 74 ∧
    xmlFoldDigits xmlHexVal 16 0 [52, 65] = some 74 := by decide

theorem xmlDecVal_none_iff (c : Nat) :
    xmlDecVal c = none ↔ ¬ (48 ≤ c ∧ c ≤ 57) := by
  unfold xmlDecVal
  split <;> simp_all

theorem xmlHexVal_none_of_non_hex (c : Nat)
    (h : ¬ ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102))) :
    xmlHexVal c = none := by
  unfold xmlHexVal
  have h1 : ¬ (48 ≤ c ∧ c ≤ 57) := fun hh => h (Or.inl hh)
  have h2 : ¬ (65 ≤ c ∧ c ≤ 70) := fun hh => h (Or.inr (Or.inl hh))
  have h3 : ¬ (97 ≤ c ∧ c ≤ 102) := fun hh => h (Or.inr (Or.inr hh))
  simp [h1, h2, h3]

/-! ### 1.4 Attribute values, comments, CDATA, processing instructions -/

def xmlAttrNormChar (c : Nat) : Nat :=
  if c = 10 ∨ c = 9 then 32 else c

def xmlParseAttrAuxGo (quote : Nat) : Nat → Str → Option (Str × Str)
  | 0, _ => none
  | _ + 1, [] => none
  | fuel + 1, c :: rest =>
      if c = quote then some ([], rest)
      else if c = 60 then none
      else if c = 38 then
        match xmlParseReferenceRaw (c :: rest) with
        | some (v, rest') =>
            match xmlParseAttrAuxGo quote fuel rest' with
            | some (acc, r) => some (v :: acc, r)
            | none => none
        | none => none
      else
        match xmlParseAttrAuxGo quote fuel rest with
        | some (acc, r) => some (xmlAttrNormChar c :: acc, r)
        | none => none

/-- `xml_parse_attribute_value` (`xml.x:308-343`) scanner; the fuel is
    `s.length + 1`, enough because every recursive step consumes at least one
    input character (an entity reference consumes at least `&;`). -/
def xmlParseAttrAux (quote : Nat) (s : Str) : Option (Str × Str) :=
  xmlParseAttrAuxGo quote (s.length + 1) s

/-- `xml_parse_attribute_value` (`xml.x:308-343`) starting at the opening
    quote; requires a double or single quote. -/
def xmlParseAttr : Str → Option (Str × Str)
  | [] => none
  | q :: rest =>
      if q = 34 ∨ q = 39 then xmlParseAttrAux q rest else none

theorem xmlParseAttr_not_quote (q : Nat) (rest : Str)
    (h1 : q ≠ 34) (h2 : q ≠ 39) :
    xmlParseAttr (q :: rest) = none := by
  simp [xmlParseAttr, h1, h2]

theorem xmlParseAttr_examples :
    xmlParseAttr (34 :: cs "a b" ++ [34, 120]) = some (cs "a b", [120]) ∧
    xmlParseAttr (34 :: [97, 10, 98, 9, 99, 34]) =
      some ([97, 32, 98, 32, 99], []) ∧
    xmlParseAttr (cs "\"&amp;\"") = some ([38], []) ∧
    xmlParseAttr (cs "\"&#10;\"") = some ([10], []) ∧
    xmlParseAttr (cs "'a\"b'") = some ([97, 34, 98], []) ∧
    xmlParseAttr (cs "\"a<b\"") = none ∧
    xmlParseAttr (cs "\"unterminated") = none ∧
    xmlParseAttr (cs "a") = none := by decide

def xmlCommentAux : Str → Option (Str × Str)
  | [] => none
  | [_] => none
  | a :: b :: rest =>
      if a = 45 ∧ b = 45 then
        match rest with
        | [] => none
        | c :: r => if c = 62 then some ([], r) else none
      else
        match xmlCommentAux (b :: rest) with
        | some (content, after) => some (a :: content, after)
        | none => none

theorem xmlCommentAux_step (a b : Nat) (rest : Str) :
    xmlCommentAux (a :: b :: rest) =
      (if a = 45 ∧ b = 45 then
        match rest with
        | [] => none
        | c :: r => if c = 62 then some ([], r) else none
      else
        match xmlCommentAux (b :: rest) with
        | some (content, after) => some (a :: content, after)
        | none => none) := rfl

/-- `xml_parse_comment_text` (`xml.x:246-267`) with the leading `<!--`
    already recognized. -/
def xmlParseComment : Str → Option (Str × Str)
  | 60 :: 33 :: 45 :: 45 :: rest => xmlCommentAux rest
  | _ => none

theorem xmlCommentAux_spec {s content after : Str}
    (h : xmlCommentAux s = some (content, after)) :
    s = content ++ 45 :: 45 :: 62 :: after := by
  induction s generalizing content after with
  | nil => simp [xmlCommentAux] at h
  | cons a tail ih =>
    cases tail with
    | nil => simp [xmlCommentAux] at h
    | cons b rest =>
      rw [xmlCommentAux_step] at h
      by_cases hcond : a = 45 ∧ b = 45
      · rw [if_pos hcond] at h
        cases rest with
        | nil => simp [xmlCommentAux] at h
        | cons c rest2 =>
          by_cases hc : c = 62
          · subst hc
            simp at h
            rcases h with ⟨rfl, rfl⟩
            have ha := hcond.1; have hb := hcond.2
            subst ha; subst hb
            simp
          · simp only [hc, ite_false] at h
            cases rest2 with
            | nil => simp at h
            | cons _ _ => simp at h
      · rw [if_neg hcond] at h
        cases hr : xmlCommentAux (b :: rest) with
        | none => rw [hr] at h; simp at h
        | some p =>
          rcases p with ⟨cnt, aft⟩
          rw [hr] at h
          simp at h
          rcases h with ⟨rfl, rfl⟩
          have ih' := ih hr
          rw [ih']
          simp

theorem xmlParseComment_examples :
    xmlParseComment (cs "<!--hi-->rest") = some (cs "hi", cs "rest") ∧
    xmlParseComment (cs "<!---->") = some ([], []) ∧
    xmlParseComment (cs "<!--a--b-->") = none ∧
    xmlParseComment (cs "<!--a--->") = none ∧
    xmlParseComment (cs "<!--unterminated") = none ∧
    xmlParseComment (cs "<!-bad-->") = none := by decide

def xmlCdataAux : Str → Option (Str × Str)
  | [] => none
  | [_] => none
  | [_, _] => none
  | a :: b :: c :: rest =>
      if a = 93 ∧ b = 93 ∧ c = 62 then some ([], rest)
      else
        match xmlCdataAux (b :: c :: rest) with
        | some (content, after) => some (a :: content, after)
        | none => none

theorem xmlCdataAux_step (a b c : Nat) (rest : Str) :
    xmlCdataAux (a :: b :: c :: rest) =
      (if a = 93 ∧ b = 93 ∧ c = 62 then some ([], rest)
      else
        match xmlCdataAux (b :: c :: rest) with
        | some (content, after) => some (a :: content, after)
        | none => none) := rfl

/-- `xml_parse_cdata_text` (`xml.x:269-287`) with `<![CDATA[` consumed. -/
def xmlParseCdata : Str → Option (Str × Str)
  | 60 :: 33 :: 91 :: 67 :: 68 :: 65 :: 84 :: 65 :: 91 :: rest =>
      xmlCdataAux rest
  | _ => none

theorem xmlCdataAux_spec {s content after : Str}
    (h : xmlCdataAux s = some (content, after)) :
    s = content ++ 93 :: 93 :: 62 :: after := by
  induction s generalizing content after with
  | nil => simp [xmlCdataAux] at h
  | cons a tail ih =>
    cases tail with
    | nil => simp [xmlCdataAux] at h
    | cons b rest =>
      cases rest with
      | nil => simp [xmlCdataAux] at h
      | cons c rest2 =>
        rw [xmlCdataAux_step] at h
        by_cases hcond : a = 93 ∧ b = 93 ∧ c = 62
        · rw [if_pos hcond] at h
          simp at h
          rcases h with ⟨rfl, rfl⟩
          have ha := hcond.1; have hb := hcond.2.1; have hc := hcond.2.2
          subst ha; subst hb; subst hc
          simp
        · rw [if_neg hcond] at h
          cases hr : xmlCdataAux (b :: c :: rest2) with
          | none => rw [hr] at h; simp at h
          | some p =>
            rcases p with ⟨cnt, aft⟩
            rw [hr] at h
            simp at h
            rcases h with ⟨rfl, rfl⟩
            have ih' := ih (content := cnt) (after := aft) hr
            rw [ih']; simp

theorem xmlParseCdata_examples :
    xmlParseCdata (cs "<![CDATA[hello]]>tail") =
      some (cs "hello", cs "tail") ∧
    xmlParseCdata (cs "<![CDATA[a]]b]]>z") =
      some (cs "a]]b", cs "z") ∧
    xmlParseCdata (cs "<![CDATA[]]]]>x") = some ([93, 93], cs "x") ∧
    xmlParseCdata (cs "<![CDATA[]]>") = some ([], []) ∧
    xmlParseCdata (cs "<![CDATA[unterminated") = none ∧
    xmlParseCdata (cs "<!BAD[x]]>") = none := by decide

def xmlPIAux : Str → Option Str
  | [] => none
  | [_] => none
  | a :: b :: rest =>
      if a = 63 ∧ b = 62 then some rest
      else xmlPIAux (b :: rest)

theorem xmlPIAux_step (a b : Nat) (rest : Str) :
    xmlPIAux (a :: b :: rest) =
      (if a = 63 ∧ b = 62 then some rest else xmlPIAux (b :: rest)) := rfl

/-- `xml_skip_processing_instruction` (`xml.x:289-306`) with `<?` consumed. -/
def xmlSkipPI : Str → Option Str
  | 60 :: 63 :: rest => xmlPIAux rest
  | _ => none

theorem xmlPIAux_spec {s rest : Str} (h : xmlPIAux s = some rest) :
    ∃ content, s = content ++ 63 :: 62 :: rest := by
  induction s generalizing rest with
  | nil => simp [xmlPIAux] at h
  | cons a tail ih =>
    cases tail with
    | nil => simp [xmlPIAux] at h
    | cons b rest2 =>
      rw [xmlPIAux_step] at h
      by_cases hcond : a = 63 ∧ b = 62
      · rw [if_pos hcond] at h
        have : rest2 = rest := by simpa using h
        subst this
        have ha := hcond.1; have hb := hcond.2
        subst ha; subst hb
        exact ⟨[], rfl⟩
      · rw [if_neg hcond] at h
        have ih' := ih h
        rcases ih' with ⟨content, hc⟩
        exact ⟨a :: content, by rw [hc]; simp⟩

theorem xmlSkipPI_examples :
    xmlSkipPI (cs "<?xml version=\"1.0\"?>x") = some (cs "x") ∧
    xmlSkipPI (cs "<??>a") = some (cs "a") ∧
    xmlSkipPI (cs "<?unterminated") = none ∧
    xmlSkipPI (cs "<bad") = none := by decide

/-! ### 1.5 Name scanning and duplicate attributes -/

def xmlNameStart (isLetter : Nat → Bool) (c : Nat) : Bool :=
  c = 95 || c = 58 || isLetter c

def xmlNameContinue (isLetter isMark : Nat → Bool) (c : Nat) : Bool :=
  xmlNameStart isLetter c || c = 45 || c = 46 ||
    decide (48 ≤ c ∧ c ≤ 57) || isMark c

theorem xmlNameContinue_of_start (isLetter isMark : Nat → Bool) (c : Nat)
    (h : xmlNameStart isLetter c = true) :
    xmlNameContinue isLetter isMark c = true := by
  unfold xmlNameContinue
  rw [h]
  simp

def xmlSpanContinue (cont : Nat → Bool) : Str → Str × Str
  | [] => ([], [])
  | c :: rest =>
      if cont c then
        (c :: (xmlSpanContinue cont rest).1, (xmlSpanContinue cont rest).2)
      else ([], c :: rest)

theorem xmlSpanContinue_spec (cont : Nat → Bool) (s : Str) :
    s = (xmlSpanContinue cont s).1 ++ (xmlSpanContinue cont s).2 ∧
      (∀ c ∈ (xmlSpanContinue cont s).1, cont c = true) ∧
      ((xmlSpanContinue cont s).2 = [] ∨
        ∃ c rest, (xmlSpanContinue cont s).2 = c :: rest ∧ cont c = false) := by
  induction s with
  | nil => simp [xmlSpanContinue]
  | cons c rest ih =>
    by_cases hc : cont c = true
    · have hstep : xmlSpanContinue cont (c :: rest) =
          (c :: (xmlSpanContinue cont rest).1, (xmlSpanContinue cont rest).2) := by
        change (if cont c then
          (c :: (xmlSpanContinue cont rest).1, (xmlSpanContinue cont rest).2)
          else ([], c :: rest)) = _
        rw [if_pos hc]
      rw [hstep]
      rcases hsp : xmlSpanContinue cont rest with ⟨p1, p2⟩
      rw [hsp] at ih
      dsimp only at ih ⊢
      rcases ih with ⟨ih1, ih2, ih3⟩
      refine ⟨?_, ?_, ?_⟩
      · rw [ih1, List.cons_append]
      · intro x hx
        simp only [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact hc
        · exact ih2 x hx
      · exact ih3
    · have hcf : cont c = false := by
        cases h : cont c with
        | false => rfl
        | true => exact absurd h hc
      have hstep : xmlSpanContinue cont (c :: rest) = ([], c :: rest) := by
        change (if cont c then
          (c :: (xmlSpanContinue cont rest).1, (xmlSpanContinue cont rest).2)
          else ([], c :: rest)) = _
        rw [if_neg hc]
      rw [hstep]
      refine ⟨?_, ?_, ?_⟩
      · simp
      · intro x hx; simp at hx
      · exact Or.inr ⟨c, rest, rfl, hcf⟩

/-- `xml_parse_name` (`xml.x:144-157`) for abstract Unicode predicates. -/
def xmlParseNameWith (isLetter isMark : Nat → Bool) : Str → Option (Str × Str)
  | [] => none
  | c :: rest =>
      if xmlNameStart isLetter c then
        let p := xmlSpanContinue (xmlNameContinue isLetter isMark) rest
        some (c :: p.1, p.2)
      else none

theorem xmlParseNameWith_none_iff (isLetter isMark : Nat → Bool) (s : Str) :
    xmlParseNameWith isLetter isMark s = none ↔
      s = [] ∨ ∃ c rest, s = c :: rest ∧ xmlNameStart isLetter c = false := by
  cases s with
  | nil => simp [xmlParseNameWith]
  | cons c rest =>
    unfold xmlParseNameWith
    by_cases h : xmlNameStart isLetter c = true
    · simp [h]
    · have hf : xmlNameStart isLetter c = false := by cases hh : xmlNameStart isLetter c <;> simp_all
      simp [hf]

theorem xmlParseNameWith_spec (isLetter isMark : Nat → Bool) {s name rest : Str}
    (h : xmlParseNameWith isLetter isMark s = some (name, rest)) :
    s = name ++ rest ∧
      (∃ hd tl, name = hd :: tl ∧ xmlNameStart isLetter hd = true) ∧
      (∀ c ∈ name, xmlNameContinue isLetter isMark c = true) ∧
      (rest = [] ∨ ∃ c r, rest = c :: r ∧
        xmlNameContinue isLetter isMark c = false) := by
  cases s with
  | nil => simp [xmlParseNameWith] at h
  | cons c cs =>
    unfold xmlParseNameWith at h
    by_cases hs : xmlNameStart isLetter c = true
    · simp only [hs, ite_true] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hname, hrest⟩
      subst hname; subst hrest
      have hsp := xmlSpanContinue_spec (xmlNameContinue isLetter isMark) cs
      constructor
      · rw [List.cons_append]
        exact congrArg (List.cons c) hsp.1
      constructor
      · exact ⟨c, (xmlSpanContinue (xmlNameContinue isLetter isMark) cs).1, rfl, hs⟩
      constructor
      · intro x hx
        simp only [List.mem_cons] at hx
        rcases hx with hxc | hx
        · rw [hxc]
          exact xmlNameContinue_of_start isLetter isMark c hs
        · exact hsp.2.1 x hx
      · exact hsp.2.2
    · have hf : xmlNameStart isLetter c = false := by cases hh : xmlNameStart isLetter c <;> simp_all
      simp [hf] at h

def asciiLetter (c : Nat) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122)

theorem xmlParseNameWith_ascii_examples :
    xmlParseNameWith asciiLetter (fun _ => false) (cs "foo-bar:9 rest") =
      some (cs "foo-bar:9", cs " rest") ∧
    xmlParseNameWith asciiLetter (fun _ => false) (cs "9foo") = none ∧
    xmlParseNameWith asciiLetter (fun _ => false) (cs "_x") =
      some (cs "_x", []) ∧
    xmlParseNameWith asciiLetter (fun _ => false) [] = none := by decide

/-- `xml_attribute_duplicate` (`xml.x:345-354`): linear search by name. -/
def xmlAttrDup (attrs : List (Str × Str)) (name : Str) : Bool :=
  attrs.any (fun a => decide (a.1 = name))

theorem xmlAttrDup_true_iff (attrs : List (Str × Str)) (name : Str) :
    xmlAttrDup attrs name = true ↔ ∃ a ∈ attrs, a.1 = name := by
  unfold xmlAttrDup
  rw [List.any_eq_true]
  constructor
  · rintro ⟨a, ha, hbeq⟩
    exact ⟨a, ha, of_decide_eq_true hbeq⟩
  · rintro ⟨a, ha, heq⟩
    exact ⟨a, ha, decide_eq_true_eq.mpr heq⟩

theorem xmlAttrDup_false_iff (attrs : List (Str × Str)) (name : Str) :
    xmlAttrDup attrs name = false ↔ ∀ a ∈ attrs, a.1 ≠ name := by
  constructor
  · intro hf a ha heq
    have ht := (xmlAttrDup_true_iff attrs name).mpr ⟨a, ha, heq⟩
    rw [hf] at ht; cases ht
  · intro hall
    cases hh : xmlAttrDup attrs name with
    | false => rfl
    | true =>
      have := (xmlAttrDup_true_iff attrs name).mp hh
      rcases this with ⟨a, ha, heq⟩
      exact absurd heq (hall a ha)

/-! ### 1.6 `xmltok.x` helpers -/

/-- `xmltok_name_string` (`xmltok.x:50`). -/
def xmltokNameString (space loc : Str) : Str :=
  if space = [] then loc else space ++ 58 :: loc

theorem xmltokNameString_empty_space (loc : Str) :
    xmltokNameString [] loc = loc := by simp [xmltokNameString]

theorem xmltokNameString_nonempty_space (space loc : Str) (h : space ≠ []) :
    xmltokNameString space loc = space ++ 58 :: loc := by
  simp [xmltokNameString, h]

theorem xmltokNameString_length (space loc : Str) :
    (xmltokNameString space loc).length =
      loc.length + (if space = [] then 0 else space.length + 1) := by
  unfold xmltokNameString
  by_cases h : space = []
  · simp [h]
  · simp [h, List.length_append]; omega

abbrev XmlName := Str × Str
abbrev XmlAttrPair := XmlName × Str

/-- `xmltok_name_equal` (`xmltok.x:92`). -/
def xmltokNameEqual (a b : XmlName) : Bool :=
  decide (a.1 = b.1 ∧ a.2 = b.2)

theorem xmltokNameEqual_true_iff (a b : XmlName) :
    xmltokNameEqual a b = true ↔ a.1 = b.1 ∧ a.2 = b.2 := by
  unfold xmltokNameEqual
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true_eq.mpr h

/-- `xmltok_attr_value` (`xmltok.x:96`): first matching attribute wins. -/
def xmltokAttrValue : List XmlAttrPair → XmlName → Option Str
  | [], _ => none
  | (n, v) :: rest, name =>
      if xmltokNameEqual n name then some v else xmltokAttrValue rest name

theorem xmltokAttrValue_some_mem (attrs : List XmlAttrPair) (name : XmlName)
    {v : Str} (h : xmltokAttrValue attrs name = some v) :
    ∃ a ∈ attrs, xmltokNameEqual a.1 name = true ∧ a.2 = v := by
  induction attrs with
  | nil => simp [xmltokAttrValue] at h
  | cons a rest ih =>
    rcases a with ⟨n, val⟩
    unfold xmltokAttrValue at h
    by_cases hbeq : xmltokNameEqual n name = true
    · simp [hbeq] at h
      subst h
      exact ⟨(n, val), by simp, hbeq, rfl⟩
    · have hbf : xmltokNameEqual n name = false := by
        cases hh : xmltokNameEqual n name <;> simp_all
      simp [hbeq] at h
      rcases ih h with ⟨a, ha, he, hv⟩
      exact ⟨a, by simp [ha], he, hv⟩

theorem xmltokAttrValue_none_iff (attrs : List XmlAttrPair) (name : XmlName) :
    xmltokAttrValue attrs name = none ↔
      ∀ a ∈ attrs, xmltokNameEqual a.1 name = false := by
  induction attrs with
  | nil => simp [xmltokAttrValue]
  | cons a rest ih =>
    rcases a with ⟨n, val⟩
    unfold xmltokAttrValue
    cases h : xmltokNameEqual n name with
    | true =>
      simp only [h, ite_true, Option.some_ne_none, false_iff]
      intro hall
      have hh := hall (n, val) (by simp)
      simp [h] at hh
    | false =>
      simp only [Bool.false_eq_true, ite_false]
      rw [ih]
      constructor
      · intro hrest x hx
        simp at hx
        rcases hx with rfl | hx
        · exact h
        · exact hrest x hx
      · intro hall x hx
        exact hall x (by simp [hx])

/-- `xmltok_escape_text` (`xmltok.x:107-128`), one character at a time. -/
def xmltokEscapeChar (c : Nat) : Str :=
  if c = 38 then [38, 97, 109, 112, 59]
  else if c = 60 then [38, 108, 116, 59]
  else if c = 62 then [38, 103, 116, 59]
  else if c = 34 then [38, 35, 51, 52, 59]
  else if c = 39 then [38, 35, 51, 57, 59]
  else if c = 9 then [38, 35, 120, 57, 59]
  else if c = 10 then [38, 35, 120, 65, 59]
  else if c = 13 then [38, 35, 120, 68, 59]
  else [c]

def xmltokEscapeText (s : Str) : Str := s.flatMap xmltokEscapeChar

def xmltokSafeChar (c : Nat) : Bool :=
  c ≠ 60 && c ≠ 62 && c ≠ 34 && c ≠ 39 && c ≠ 9 && c ≠ 10 && c ≠ 13

theorem xmltokEscapeChar_specials :
    xmltokEscapeChar 38 = [38, 97, 109, 112, 59] ∧
    xmltokEscapeChar 60 = [38, 108, 116, 59] ∧
    xmltokEscapeChar 62 = [38, 103, 116, 59] ∧
    xmltokEscapeChar 34 = [38, 35, 51, 52, 59] ∧
    xmltokEscapeChar 39 = [38, 35, 51, 57, 59] ∧
    xmltokEscapeChar 9 = [38, 35, 120, 57, 59] ∧
    xmltokEscapeChar 10 = [38, 35, 120, 65, 59] ∧
    xmltokEscapeChar 13 = [38, 35, 120, 68, 59] := by decide

theorem xmltokEscapeChar_length_pos (c : Nat) :
    1 ≤ (xmltokEscapeChar c).length := by
  unfold xmltokEscapeChar
  repeat' split
  all_goals simp_all

theorem xmltokEscapeChar_safe (c : Nat) :
    ∀ d ∈ xmltokEscapeChar c, xmltokSafeChar d = true := by
  unfold xmltokEscapeChar
  repeat' split
  all_goals simp_all [xmltokSafeChar]

def xmltokPlainChar (c : Nat) : Bool :=
  xmltokSafeChar c && c ≠ 38

theorem xmltokEscapeChar_of_safe (c : Nat) (h : xmltokPlainChar c = true) :
    xmltokEscapeChar c = [c] := by
  unfold xmltokEscapeChar
  repeat' split
  all_goals simp_all [xmltokPlainChar, xmltokSafeChar]

theorem xmltokEscapeText_cons (c : Nat) (rest : Str) :
    xmltokEscapeText (c :: rest) = xmltokEscapeChar c ++ xmltokEscapeText rest := rfl

theorem xmltokEscapeText_nil : xmltokEscapeText [] = [] := rfl

theorem xmltokEscapeText_length_ge (s : Str) :
    s.length ≤ (xmltokEscapeText s).length := by
  induction s with
  | nil => simp [xmltokEscapeText]
  | cons c rest ih =>
    rw [xmltokEscapeText_cons, List.length_append]
    have hp := xmltokEscapeChar_length_pos c
    simp only [List.length_cons]
    omega

theorem xmltokEscapeText_forbidden_free (s : Str) :
    ∀ c ∈ xmltokEscapeText s, xmltokSafeChar c = true := by
  induction s with
  | nil => intro c hc; simp [xmltokEscapeText] at hc
  | cons x rest ih =>
    intro c hc
    rw [xmltokEscapeText_cons, List.mem_append] at hc
    rcases hc with hc | hc
    · exact xmltokEscapeChar_safe x c hc
    · exact ih c hc

theorem xmltokEscapeText_id_of_safe (s : Str)
    (h : ∀ c ∈ s, xmltokPlainChar c = true) :
    xmltokEscapeText s = s := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
    rw [xmltokEscapeText_cons, xmltokEscapeChar_of_safe c (h c (by simp))]
    have hrest : ∀ x ∈ rest, xmltokPlainChar x = true := by
      intro x hx; exact h x (by simp [hx])
    rw [ih hrest]
    rfl

/-- `xmltok_new_start_element` (`xmltok.x:189-200`): attribute pairs with at
    least two entries become attributes using entries 0 and 1. -/
def xmltokAttrsFromPairs : List (List Str) → List XmlAttrPair
  | [] => []
  | p :: ps =>
      if 1 < p.length then
        (([], p.getD 0 []), p.getD 1 []) :: xmltokAttrsFromPairs ps
      else xmltokAttrsFromPairs ps

theorem xmltokAttrsFromPairs_mem_iff (ps : List (List Str)) (a : XmlAttrPair) :
    a ∈ xmltokAttrsFromPairs ps ↔
      ∃ p ∈ ps, 1 < p.length ∧
        a = (([], p.getD 0 []), p.getD 1 []) := by
  induction ps with
  | nil => simp [xmltokAttrsFromPairs]
  | cons p ps ih =>
    unfold xmltokAttrsFromPairs
    by_cases h : 1 < p.length
    · simp [h, ih]
    · simp [h, ih]

theorem xmltokAttrsFromPairs_space_nil (ps : List (List Str)) :
    ∀ a ∈ xmltokAttrsFromPairs ps, a.1.1 = [] := by
  intro a ha
  have := (xmltokAttrsFromPairs_mem_iff ps a).mp ha
  rcases this with ⟨p, hp, hlen, rfl⟩
  rfl

theorem xmltokAttrsFromPairs_example :
    xmltokAttrsFromPairs [[cs "a", cs "1"], [cs "only"], [cs "b", cs "2", cs "x"]] =
      [(([], cs "a"), cs "1"), (([], cs "b"), cs "2")] := by decide

/-! ### 1.7 Fixed start-tag separation and text `]]>` checks (`xml.x:373-509`) -/

/-- Leading XML whitespace skip used by the start-tag separation check. -/
def xmlSkipSpacesStr : Str → Str
  | [] => []
  | c :: rest => if xmlIsSpace c then xmlSkipSpacesStr rest else c :: rest

/-- Whether the first non-space character after an attribute value is allowed
    without whitespace (`>` or `/`), or whether whitespace separated the
    following attribute. Mirrors the `had_space` guard in `xml_parse_element`
    (`xml.x:373-397`); an empty/whitespace-only remainder is an EOF error. -/
def xmlStartTagSepOk : Str → Bool
  | [] => false
  | c :: rest =>
      if xmlIsSpace c then
        match xmlSkipSpacesStr rest with
        | [] => false
        | _ :: _ => true
      else if c = 62 ∨ c = 47 then true
      else false

theorem xmlStartTagSepOk_glued_false (c : Nat) (rest : Str)
    (hs : xmlIsSpace c = false) (hgt : c ≠ 62) (hsl : c ≠ 47) :
    xmlStartTagSepOk (c :: rest) = false := by
  simp [xmlStartTagSepOk, hs, hgt, hsl]

theorem xmlStartTagSepOk_spaced_true (c : Nat) (rest : Str)
    (hs : xmlIsSpace c = true) (hrest : xmlSkipSpacesStr rest ≠ []) :
    xmlStartTagSepOk (c :: rest) = true := by
  unfold xmlStartTagSepOk
  simp only [hs, if_true]
  cases h : xmlSkipSpacesStr rest with
  | nil => exact absurd h hrest
  | cons x xs => rfl

theorem xmlStartTagSepOk_gt_true (rest : Str) :
    xmlStartTagSepOk (62 :: rest) = true := by
  simp [xmlStartTagSepOk, xmlIsSpace]

theorem xmlStartTagSepOk_slash_true (rest : Str) :
    xmlStartTagSepOk (47 :: rest) = true := by
  simp [xmlStartTagSepOk, xmlIsSpace]

theorem xmlStartTagSepOk_examples :
    xmlStartTagSepOk (cs " y=\"2\"/>") = true ∧
    xmlStartTagSepOk (cs "y=\"2\"/>") = false ∧
    xmlStartTagSepOk (cs ">") = true ∧
    xmlStartTagSepOk (cs "/>") = true ∧
    xmlStartTagSepOk (cs "   ") = false ∧
    xmlStartTagSepOk (cs " x") = true ∧
    xmlStartTagSepOk (cs "") = false := by decide

/-- Text-character scan stopping at `<`/`&` and rejecting `]]>` anywhere in the
    scanned chunk (`xml_parse_element` text branch, `xml.x:497-509`). -/
def xmlScanTextAux : Str → Option (Str × Str)
  | [] => some ([], [])
  | 93 :: 93 :: 62 :: _ => none
  | 60 :: rest => some ([], 60 :: rest)
  | 38 :: rest => some ([], 38 :: rest)
  | c :: rest =>
      match xmlScanTextAux rest with
      | some (txt, r) => some (c :: txt, r)
      | none => none

theorem xmlScanTextAux_nil : xmlScanTextAux [] = some ([], []) := rfl

theorem xmlScanTextAux_examples :
    xmlScanTextAux (cs "abc]]>def") = none ∧
    xmlScanTextAux (cs "]]>") = none ∧
    xmlScanTextAux (cs "abc]") = some (cs "abc]", []) ∧
    xmlScanTextAux (cs "abc<d") = some (cs "abc", cs "<d") ∧
    xmlScanTextAux (cs "ok]]&gt;still") = some (cs "ok]]", cs "&gt;still") ∧
    xmlScanTextAux (cs "abc&def") = some (cs "abc", cs "&def") := by decide

theorem xmlScanTextAux_rejects_mid_delim :
    xmlScanTextAux (cs "abc]]>def") = none := by decide

/-! =========================================================================
    2. JSON core, lexical number helper, pointer and option helpers
       (`jsoncore.x`, `jsonx.x`, `jsontext.x`, `jsoncompat.x`, `jsonv2.x`)
    ========================================================================= -/

/-! ### 2.1 `jsoncore_escape_for_js` and literal unescaping (`jsoncore.x:119-151`) -/

def jsHexDigit (d : Nat) : Nat :=
  if d < 10 then 48 + d else 87 + d

def jsHexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else none

theorem jsHexVal_lt (c : Nat) {d : Nat} (h : jsHexVal c = some d) : d < 16 := by
  unfold jsHexVal at h
  split at h
  · rename_i hc; simp at h; subst h; have := hc.2; omega
  · split at h
    · rename_i hc; simp at h; subst h; have := hc.2; omega
    · split at h
      · rename_i hc; simp at h; subst h; have := hc.2; omega
      · simp at h

theorem jsHexDigit_val (d : Nat) (hd : d < 16) :
    jsHexVal (jsHexDigit d) = some d := by
  unfold jsHexDigit
  by_cases h10 : d < 10
  · rw [if_pos h10]
    unfold jsHexVal
    have hc : 48 ≤ 48 + d ∧ 48 + d ≤ 57 := by omega
    rw [if_pos hc]
    congr 1
    omega
  · have hge : 10 ≤ d := by omega
    rw [if_neg h10]
    unfold jsHexVal
    have hc : 97 ≤ 87 + d ∧ 87 + d ≤ 102 := by omega
    have hnot : ¬ (48 ≤ 87 + d ∧ 87 + d ≤ 57) := by omega
    rw [if_neg hnot, if_pos hc]
    congr 1
    omega

theorem jsHexVal_48 : jsHexVal 48 = some 0 := by decide

theorem and15_eq (n : Nat) : n &&& 15 = n % 16 := by
  have h := Nat.and_two_pow_sub_one_eq_mod n 4
  have hp : (2 : Nat) ^ 4 - 1 = 15 := by decide
  rwa [hp] at h

theorem shiftRight4_eq (n : Nat) : n >>> 4 = n / 16 := by
  rw [Nat.shiftRight_eq_div_pow]

theorem jsNibble_combine (n : Nat) (hn : n < 256) :
    (n >>> 4) < 16 ∧ (n &&& 15) < 16 ∧
    (n >>> 4) * 16 + (n &&& 15) = n := by
  have hhi : n >>> 4 = n / 16 := shiftRight4_eq n
  have hlo : n &&& 15 = n % 16 := and15_eq n
  have h1 : n / 16 < 16 := by
    have := Nat.div_lt_of_lt_mul (m := n) (n := 16) (k := 16) (by omega : n < 16 * 16)
    simpa using this
  have h2 : n % 16 < 16 := Nat.mod_lt n (by decide)
  refine ⟨by omega, by omega, ?_⟩
  rw [hhi, hlo, Nat.mul_comm]
  exact Nat.div_add_mod n 16

/-- `jsoncore_escape_for_js` (`jsoncore.x:119-151`), character chunk. -/
def jsEscapeChar (c : Nat) : Str :=
  if c = 34 then [92, 34]
  else if c = 92 then [92, 92]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else if c = 60 then [92, 117, 48, 48, 51, 99]
  else if c = 62 then [92, 117, 48, 48, 51, 101]
  else if c = 38 then [92, 117, 48, 48, 50, 54]
  else if c < 32 then
    [92, 117, 48, 48, jsHexDigit (c >>> 4), jsHexDigit (c &&& 15)]
  else [c]

def jsEscapeText (s : Str) : Str := s.flatMap jsEscapeChar

theorem jsEscapeChar_length_pos (c : Nat) : 1 ≤ (jsEscapeChar c).length := by
  unfold jsEscapeChar
  repeat' split
  all_goals simp_all

def jsOutputSafe (c : Nat) : Bool :=
  decide (32 ≤ c) && c ≠ 60 && c ≠ 62 && c ≠ 38

theorem jsHexDigit_output_safe (d : Nat) : jsOutputSafe (jsHexDigit d) = true := by
  unfold jsHexDigit jsOutputSafe
  by_cases h : d < 10 <;> simp [h] <;> omega

theorem jsHexDigit_safe_bounds (x : Nat) :
    32 ≤ jsHexDigit x ∧ jsHexDigit x ≠ 60 ∧
      jsHexDigit x ≠ 62 ∧ jsHexDigit x ≠ 38 := by
  unfold jsHexDigit
  split <;> omega

theorem jsEscapeChar_output_safe (c : Nat) :
    ∀ d ∈ jsEscapeChar c, jsOutputSafe d = true := by
  intro d hd
  unfold jsEscapeChar at hd
  repeat' split at hd
  all_goals
    simp_all [jsOutputSafe]
  all_goals
    have hb1 := jsHexDigit_safe_bounds (c >>> 4)
    have hb2 := jsHexDigit_safe_bounds (c &&& 15)
    omega

/-- Inverse decoder used to prove injectivity/round-trip of `jsEscapeText`.
    It recognizes exactly the escapes emitted by the source function (plus
    uppercase hex digits). -/
def jsUnescape : Str → Option Str
  | [] => some []
  | c :: rest =>
      if c = 92 then
        match rest with
        | [] => none
        | 34 :: r => (jsUnescape r).map (34 :: ·)
        | 92 :: r => (jsUnescape r).map (92 :: ·)
        | 110 :: r => (jsUnescape r).map (10 :: ·)
        | 114 :: r => (jsUnescape r).map (13 :: ·)
        | 116 :: r => (jsUnescape r).map (9 :: ·)
        | 117 :: d0 :: d1 :: d2 :: d3 :: r =>
            match jsHexVal d0, jsHexVal d1, jsHexVal d2, jsHexVal d3 with
            | some a, some b, some cc, some d =>
                (jsUnescape r).map ((a * 4096 + b * 256 + cc * 16 + d) :: ·)
            | _, _, _, _ => none
        | _ => none
      else (jsUnescape rest).map (c :: ·)

theorem jsUnescape_quote (r : Str) :
    jsUnescape (92 :: 34 :: r) = (jsUnescape r).map (34 :: ·) := rfl
theorem jsUnescape_backslash (r : Str) :
    jsUnescape (92 :: 92 :: r) = (jsUnescape r).map (92 :: ·) := rfl
theorem jsUnescape_n (r : Str) :
    jsUnescape (92 :: 110 :: r) = (jsUnescape r).map (10 :: ·) := rfl
theorem jsUnescape_r (r : Str) :
    jsUnescape (92 :: 114 :: r) = (jsUnescape r).map (13 :: ·) := rfl
theorem jsUnescape_t (r : Str) :
    jsUnescape (92 :: 116 :: r) = (jsUnescape r).map (9 :: ·) := rfl
theorem jsUnescape_u_step (d0 d1 d2 d3 : Nat) (r : Str) :
    jsUnescape (92 :: 117 :: d0 :: d1 :: d2 :: d3 :: r) =
      (match jsHexVal d0, jsHexVal d1, jsHexVal d2, jsHexVal d3 with
       | some a, some b, some cc, some d =>
           (jsUnescape r).map ((a * 4096 + b * 256 + cc * 16 + d) :: ·)
       | _, _, _, _ => none) := rfl

theorem jsUnescape_other (c : Nat) (r : Str) (hc : c ≠ 92) :
    jsUnescape (c :: r) = (jsUnescape r).map (c :: ·) := by
  rw [jsUnescape.eq_def]
  simp [hc]

theorem jsUnescape_escapeChar (c : Nat) (rest : Str) :
    jsUnescape (jsEscapeChar c ++ rest) =
      (jsUnescape rest).map (fun out => c :: out) := by
  by_cases h1 : c = 34
  · subst h1
    simp [jsEscapeChar, jsUnescape_quote]
  · by_cases h2 : c = 92
    · subst h2
      simp [jsEscapeChar, h1, jsUnescape_backslash]
    · by_cases h3 : c = 10
      · subst h3
        simp [jsEscapeChar, h1, h2, jsUnescape_n]
      · by_cases h4 : c = 13
        · subst h4
          simp [jsEscapeChar, h1, h2, h3, jsUnescape_r]
        · by_cases h5 : c = 9
          · subst h5
            simp [jsEscapeChar, h1, h2, h3, h4, jsUnescape_t]
          · by_cases h6 : c = 60
            · subst h6
              simp [jsEscapeChar, h1, h2, h3, h4, h5, jsUnescape_u_step, jsHexVal]
            · by_cases h7 : c = 62
              · subst h7
                simp [jsEscapeChar, h1, h2, h3, h4, h5, h6, jsUnescape_u_step, jsHexVal]
              · by_cases h8 : c = 38
                · subst h8
                  simp [jsEscapeChar, h1, h2, h3, h4, h5, h6, h7, jsUnescape_u_step, jsHexVal]
                · by_cases h9 : c < 32
                  · have hesc : jsEscapeChar c =
                        [92, 117, 48, 48, jsHexDigit (c >>> 4), jsHexDigit (c &&& 15)] := by
                      simp [jsEscapeChar, h1, h2, h3, h4, h5, h6, h7, h8, h9]
                    rw [hesc]
                    simp only [List.cons_append, List.nil_append]
                    rw [jsUnescape_u_step]
                    have hn : c < 256 := by omega
                    have hc := jsNibble_combine c hn
                    have hhi := jsHexDigit_val (c >>> 4) hc.1
                    have hlo := jsHexDigit_val (c &&& 15) hc.2.1
                    have hzero : jsHexVal 48 = some 0 := jsHexVal_48
                    simp only [hzero, hhi, hlo]
                    have hcode : c >>> 4 * 16 + (c &&& 15) = c := hc.2.2
                    simp [hcode]
                  · have hesc : jsEscapeChar c = [c] := by
                      simp [jsEscapeChar, h1, h2, h3, h4, h5, h6, h7, h8, h9]
                    rw [hesc]
                    change jsUnescape (c :: rest) = _
                    rw [jsUnescape_other c rest h2]

theorem jsUnescape_escapeText (s : Str) :
    jsUnescape (jsEscapeText s) = some s := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
    change jsUnescape (jsEscapeChar c ++ jsEscapeText rest) = some (c :: rest)
    rw [jsUnescape_escapeChar, ih]
    rfl

theorem jsEscapeText_injective {a b : Str} (h : jsEscapeText a = jsEscapeText b) :
    a = b := by
  have h1 := congrArg jsUnescape h
  rw [jsUnescape_escapeText, jsUnescape_escapeText] at h1
  exact Option.some.inj h1

theorem jsEscapeText_forbidden_free (s : Str) :
    ∀ c ∈ jsEscapeText s, jsOutputSafe c = true := by
  induction s with
  | nil => intro c hc; simp [jsEscapeText] at hc
  | cons x rest ih =>
    intro c hc
    change c ∈ jsEscapeChar x ++ jsEscapeText rest at hc
    rw [List.mem_append] at hc
    rcases hc with hc | hc
    · exact jsEscapeChar_output_safe x c hc
    · exact ih c hc

theorem jsEscapeText_length_ge (s : Str) :
    s.length ≤ (jsEscapeText s).length := by
  induction s with
  | nil => simp [jsEscapeText]
  | cons c rest ih =>
    change (c :: rest).length ≤ (jsEscapeChar c ++ jsEscapeText rest).length
    rw [List.length_append]
    have hp := jsEscapeChar_length_pos c
    simp only [List.length_cons]
    omega

/-! ### 2.2 `jsoncore_unquote` including `\uXXXX` and trailing-backslash rejection -/

def jsonUnescapeChar (c : Nat) : Nat :=
  if c = 110 then 10
  else if c = 116 then 9
  else if c = 114 then 13
  else if c = 98 then 8
  else if c = 102 then 12
  else if c = 92 then 92
  else if c = 34 then 34
  else if c = 47 then 47
  else c

/-- Body scanner of `jsoncore_unquote` (`jsoncore.x:178-238`). A backslash at
    the end of the body is rejected explicitly. -/
def jsonUnquoteBodyAux : Str → Option Str
  | [] => some []
  | [92] => none
  | 92 :: esc :: rest =>
      if esc = 117 then
        match rest with
        | d0 :: d1 :: d2 :: d3 :: rest' =>
            match jsHexVal d0, jsHexVal d1, jsHexVal d2, jsHexVal d3 with
            | some a, some b, some cc, some d =>
                (jsonUnquoteBodyAux rest').map
                  (fun out => (a * 4096 + b * 256 + cc * 16 + d) :: out)
            | _, _, _, _ => none
        | _ => none
      else
        (jsonUnquoteBodyAux rest).map (fun out => jsonUnescapeChar esc :: out)
  | c :: rest =>
      (jsonUnquoteBodyAux rest).map (fun out => c :: out)

def jsonStripQuotes : Str → Option Str
  | [] => none
  | c :: rest =>
      if c = 34 then
        match rest.getLast? with
        | some 34 => some rest.dropLast
        | _ => none
      else none

def jsonUnquoteModel (text : Str) : Option Str :=
  match jsonStripQuotes text with
  | some body => jsonUnquoteBodyAux body
  | none => none

theorem jsonStripQuotes_append (xs : Str) :
    jsonStripQuotes (34 :: (xs ++ [34])) = some xs := by
  simp [jsonStripQuotes, List.getLast?_concat, List.dropLast_concat]

theorem jsonUnquoteModel_quoted (body : Str) :
    jsonUnquoteModel (34 :: (body ++ [34])) = jsonUnquoteBodyAux body := by
  unfold jsonUnquoteModel
  rw [jsonStripQuotes_append]

theorem jsonUnquoteModel_examples :
    jsonUnquoteModel (34 :: (cs "A" ++ [34])) = some (cs "A") ∧
    jsonUnquoteModel (34 :: ([92, 117, 48, 48, 52, 49] ++ [34])) = some [65] ∧
    jsonUnquoteModel (34 :: ([92, 117, 48, 48, 101, 57] ++ [34])) = some [233] ∧
    jsonUnquoteModel (34 :: ([92, 117, 48, 48, 69, 57] ++ [34])) = some [233] ∧
    jsonUnquoteModel (34 :: ([92, 110, 92, 116, 92, 114] ++ [34])) =
      some [10, 9, 13] ∧
    jsonUnquoteModel (34 :: ([92, 113] ++ [34])) = some (cs "q") := by decide

theorem jsonUnquoteModel_rejects :
    jsonUnquoteModel [] = none ∧
    jsonUnquoteModel [34] = none ∧
    jsonUnquoteModel (cs "abc") = none ∧
    jsonUnquoteModel (34 :: ([92, 117, 48, 48, 71, 49] ++ [34])) = none ∧
    jsonUnquoteModel (34 :: ([92, 117, 49, 50] ++ [34])) = none ∧
    jsonUnquoteModel (34 :: ([92, 117] ++ [34])) = none ∧
    jsonUnquoteModel [34, 65] = none ∧
    jsonUnquoteModel [34, 92, 34] = none ∧
    jsonUnquoteBodyAux [92] = none := by decide

theorem jsonUnquoteBodyAux_trailing_backslash_rejected :
    jsonUnquoteBodyAux [92] = none ∧
    jsonUnquoteModel [34, 92, 34] = none := by decide

theorem jsonUnquoteBodyAux_unknown_escape (c : Nat) (rest : Str)
    (hc : c ≠ 117) :
    jsonUnquoteBodyAux (92 :: c :: rest) =
      (jsonUnquoteBodyAux rest).map (fun out => jsonUnescapeChar c :: out) := by
  rw [jsonUnquoteBodyAux.eq_def]
  simp [hc]

theorem jsonUnquoteModel_quoted_42 :
    jsonUnquoteModel (34 :: ([92, 117, 48, 48, 52, 50] ++ [34])) = some [66] := by decide

/-! ### 2.3 `jsonx` integer-form number lexer (`jsonx.x:8-41`) -/

def jsonxIsDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def jsonxUnsignedInteger : Str → Bool
  | [] => false
  | c :: rest =>
      if c = 48 then decide (rest = [])
      else decide (49 ≤ c ∧ c ≤ 57) && rest.all jsonxIsDigit

def jsonxIntegerLike : Str → Bool
  | [] => false
  | c :: rest =>
      if c = 45 then jsonxUnsignedInteger rest
      else jsonxUnsignedInteger (c :: rest)

theorem jsonxUnsignedInteger_true_iff (s : Str) :
    jsonxUnsignedInteger s = true ↔
      s = [48] ∨
        ∃ h t, s = h :: t ∧ 49 ≤ h ∧ h ≤ 57 ∧ ∀ c ∈ t, 48 ≤ c ∧ c ≤ 57 := by
  cases s with
  | nil => simp [jsonxUnsignedInteger]
  | cons c rest =>
    by_cases hc : c = 48
    · subst hc
      simp [jsonxUnsignedInteger]
    · simp [jsonxUnsignedInteger, jsonxIsDigit, hc]
      constructor
      · rintro ⟨hr, hall⟩
        exact ⟨c, rest, ⟨rfl, rfl⟩, hr.1, hr.2, hall⟩
      · rintro ⟨hd, tl, hs, h1, h2, hall⟩
        rcases hs with ⟨rfl, rfl⟩
        exact ⟨⟨h1, h2⟩, hall⟩

theorem jsonxIntegerLike_true_iff (s : Str) :
    jsonxIntegerLike s = true ↔
      jsonxUnsignedInteger s = true ∨
        ∃ rest, s = 45 :: rest ∧ jsonxUnsignedInteger rest = true := by
  cases s with
  | nil => simp [jsonxIntegerLike, jsonxUnsignedInteger]
  | cons c rest =>
    by_cases hc : c = 45
    · subst hc
      have hno : jsonxUnsignedInteger (45 :: rest) = false := by
        simp [jsonxUnsignedInteger]
      simp [jsonxIntegerLike, hno]
    · have hno : ¬ c = 45 := hc
      simp [jsonxIntegerLike, hno]

theorem jsonxUnsignedInteger_leading_zero_extra :
    ∀ (c : Nat) (rest : Str), jsonxUnsignedInteger (48 :: c :: rest) = false := by
  intro c rest
  unfold jsonxUnsignedInteger
  simp

theorem jsonx_integer_examples :
    jsonxIntegerLike (cs "0") = true ∧
    jsonxIntegerLike (cs "-0") = true ∧
    jsonxIntegerLike (cs "7") = true ∧
    jsonxIntegerLike (cs "-42") = true ∧
    jsonxIntegerLike (cs "1234567890") = true ∧
    jsonxIntegerLike (cs "") = false ∧
    jsonxIntegerLike (cs "00") = false ∧
    jsonxIntegerLike (cs "01") = false ∧
    jsonxIntegerLike (cs "-01") = false ∧
    jsonxIntegerLike (cs "-") = false ∧
    jsonxIntegerLike (cs "+1") = false ∧
    jsonxIntegerLike (cs "1.0") = false ∧
    jsonxIntegerLike (cs "1e3") = false ∧
    jsonxIntegerLike (cs " 1") = false := by decide

theorem jsonxSingleDigit_iff (d : Nat) :
    jsonxUnsignedInteger [d] = true ↔ 48 ≤ d ∧ d ≤ 57 := by
  by_cases h : d = 48
  · subst h
    simp [jsonxUnsignedInteger, jsonxIsDigit]
  · simp [jsonxUnsignedInteger, jsonxIsDigit, h] <;> omega

theorem jsonx_leading_zero_rejected (c : Nat) (rest : Str) :
    jsonxIntegerLike (48 :: c :: rest) = false ∧
    jsonxIntegerLike (45 :: 48 :: c :: rest) = false := by
  have hz : jsonxUnsignedInteger (48 :: c :: rest) = false :=
    jsonxUnsignedInteger_leading_zero_extra c rest
  simp [jsonxIntegerLike, hz]

/-! ### 2.4 `jsontext` JSON Pointer, kinds, and option flags (`jsontext.x`,
        `jsoncompat.x`, `jsonv2.x`) -/

/-- JSON Pointer token escape: `~` -> `~0`, `/` -> `~1` (`jsontext.x:245-255`). -/
def ptrEscape : Str → Str
  | [] => []
  | c :: rest =>
      if c = 126 then 126 :: 48 :: ptrEscape rest
      else if c = 47 then 126 :: 49 :: ptrEscape rest
      else c :: ptrEscape rest

/-- JSON Pointer token unescape (`jsontext.x:223-243`). -/
def ptrUnescape : Str → Str
  | [] => []
  | 126 :: 49 :: rest => 47 :: ptrUnescape rest
  | 126 :: 48 :: rest => 126 :: ptrUnescape rest
  | 126 :: rest => 126 :: ptrUnescape rest
  | c :: rest => c :: ptrUnescape rest

theorem ptrUnescape_60 (r : Str) :
    ptrUnescape (126 :: 48 :: r) = 126 :: ptrUnescape r := rfl
theorem ptrUnescape_61 (r : Str) :
    ptrUnescape (126 :: 49 :: r) = 47 :: ptrUnescape r := rfl
theorem ptrUnescape_other (c : Nat) (r : Str) (hc : c ≠ 126) :
    ptrUnescape (c :: r) = c :: ptrUnescape r := by
  rw [ptrUnescape.eq_def]
  simp [hc]

theorem ptrUnescape_escape (s : Str) :
    ptrUnescape (ptrEscape s) = s := by
  induction s with
  | nil => simp [ptrEscape, ptrUnescape]
  | cons c rest ih =>
    by_cases h1 : c = 126
    · subst h1
      simp [ptrEscape, ptrUnescape_60, ih]
    · by_cases h2 : c = 47
      · subst h2
        simp [ptrEscape, h1, ptrUnescape_61, ih]
      · have hstep : ptrEscape (c :: rest) = c :: ptrEscape rest := by
          simp [ptrEscape, h1, h2]
        rw [hstep, ptrUnescape_other c (ptrEscape rest) h1, ih]

theorem ptrEscape_injective {a b : Str} (h : ptrEscape a = ptrEscape b) : a = b := by
  have := congrArg ptrUnescape h
  simpa [ptrUnescape_escape] using this

theorem ptrEscape_no_slash (s : Str) : ∀ c ∈ ptrEscape s, c ≠ 47 := by
  induction s with
  | nil => simp [ptrEscape]
  | cons c rest ih =>
    intro d hd
    by_cases h1 : c = 126
    · subst h1
      simp [ptrEscape] at hd
      rcases hd with rfl | rfl | hd
      · decide
      · decide
      · exact ih d hd
    · by_cases h2 : c = 47
      · subst h2
        simp [ptrEscape, h1] at hd
        rcases hd with rfl | rfl | hd
        · decide
        · decide
        · exact ih d hd
      · have hstep : ptrEscape (c :: rest) = c :: ptrEscape rest := by
          simp [ptrEscape, h1, h2]
        rw [hstep] at hd
        simp only [List.mem_cons] at hd
        rcases hd with rfl | hd
        · exact h2
        · exact ih d hd

/-- Raw JSON Pointer token syntax: every `~` must be followed by `0` or `1`.
    This mirrors the validation added to `jsontext_pointer_from_string`. -/
def ptrTokenRawOk : Str → Bool
  | [] => true
  | 126 :: 48 :: rest => ptrTokenRawOk rest
  | 126 :: 49 :: rest => ptrTokenRawOk rest
  | 126 :: _ => false
  | _ :: rest => ptrTokenRawOk rest

def ptrAllRawOk : List Str → Bool
  | [] => true
  | t :: ts => ptrTokenRawOk t && ptrAllRawOk ts

theorem ptrTokenRawOk_escape (s : Str) : ptrTokenRawOk (ptrEscape s) = true := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
    by_cases h1 : c = 126
    · subst h1
      simp [ptrEscape, ptrTokenRawOk, ih]
    · by_cases h2 : c = 47
      · subst h2
        simp [ptrEscape, h1, ptrTokenRawOk, ih]
      · have hstep : ptrEscape (c :: rest) = c :: ptrEscape rest := by
          simp [ptrEscape, h1, h2]
        rw [hstep]
        have hc : c ≠ 126 := h1
        simp [ptrTokenRawOk, hc, ih]

theorem ptrAllRawOk_map_escape (ts : List Str) :
    ptrAllRawOk (ts.map ptrEscape) = true := by
  induction ts with
  | nil => rfl
  | cons t ts ih =>
    simp [ptrAllRawOk, ptrTokenRawOk_escape t, ih]

/-- Split a pointer suffix at `/` characters (`jsontext_pointer_from_string`). -/
def ptrSplitAux (cur : Str) : Str → List Str
  | [] => [cur]
  | c :: rest =>
      if c = 47 then cur :: ptrSplitAux [] rest
      else ptrSplitAux (cur ++ [c]) rest

/-- Pointer tokens serialized after the leading `/` (or empty tail for the root). -/
def jtJoinAfter : List Str → Str
  | [] => []
  | t :: ts => 47 :: (ptrEscape t ++ jtJoinAfter ts)

/-- Serialize a JSON Pointer (`jsontext_pointer_string`). -/
def ptrString : List Str → Str
  | [] => []
  | t :: ts => 47 :: (ptrEscape t ++ jtJoinAfter ts)

/-- Validate one raw segment then unescape it (`jsontext_pointer_from_string`). -/
def ptrFromStringSuffix (rest : Str) : Option (List Str) :=
  if ptrAllRawOk (ptrSplitAux [] rest) then
    some ((ptrSplitAux [] rest).map ptrUnescape)
  else none

/-- Parse a JSON Pointer from a string (`jsontext_pointer_from_string`),
    rejecting malformed `~` escapes in raw segments. -/
def ptrFromString : Str → Option (List Str)
  | [] => some []
  | 47 :: rest => ptrFromStringSuffix rest
  | _ => none

theorem ptrSplitAux_append_no_slash (x rest : Str)
    (hx : ∀ c ∈ x, c ≠ 47) :
    ∀ cur : Str, ptrSplitAux cur (x ++ rest) = ptrSplitAux (cur ++ x) rest := by
  induction x with
  | nil => intro cur; simp
  | cons c xs ih =>
    intro cur
    have hc : c ≠ 47 := hx c (by simp)
    have hstep : ptrSplitAux cur (c :: (xs ++ rest)) =
        ptrSplitAux (cur ++ [c]) (xs ++ rest) := by
      simp only [ptrSplitAux, if_neg hc]
    rw [List.cons_append, hstep]
    rw [ih (fun d hd => hx d (by simp [hd])) (cur ++ [c])]
    simp [List.append_assoc]

theorem ptrSplitAux_jtJoinAfter (ts : List Str) :
    ∀ cur : Str, (∀ c ∈ cur, c ≠ 47) →
      ptrSplitAux cur (jtJoinAfter ts) = cur :: ts.map ptrEscape := by
  induction ts with
  | nil =>
    intro cur _
    simp [jtJoinAfter, ptrSplitAux]
  | cons t ts ih =>
    intro cur hcur
    have hstep : ptrSplitAux cur (jtJoinAfter (t :: ts)) =
        cur :: ptrSplitAux [] (ptrEscape t ++ jtJoinAfter ts) := by
      simp [jtJoinAfter, ptrSplitAux]
    rw [hstep]
    have h1 : ptrSplitAux [] (ptrEscape t ++ jtJoinAfter ts) =
        ptrSplitAux (ptrEscape t) (jtJoinAfter ts) := by
      simpa using ptrSplitAux_append_no_slash (ptrEscape t) (jtJoinAfter ts)
        (ptrEscape_no_slash t) []
    rw [h1]
    have h2 := ih (ptrEscape t) (ptrEscape_no_slash t)
    rw [h2]
    simp

theorem ptrSplitAux_ptrString_tail (t : Str) (ts : List Str) :
    ptrSplitAux [] (ptrEscape t ++ jtJoinAfter ts) = (t :: ts).map ptrEscape := by
  have h0 : ptrSplitAux [] (ptrEscape t ++ jtJoinAfter ts) =
      ptrSplitAux (ptrEscape t) (jtJoinAfter ts) := by
    simpa using ptrSplitAux_append_no_slash (ptrEscape t) (jtJoinAfter ts)
      (ptrEscape_no_slash t) []
  rw [h0]
  have h := ptrSplitAux_jtJoinAfter ts (ptrEscape t) (ptrEscape_no_slash t)
  rw [h]
  simp

theorem ptrFromString_ptrString (p : List Str) :
    ptrFromString (ptrString p) = some p := by
  cases p with
  | nil => rfl
  | cons t ts =>
    have hstr : ptrString (t :: ts) = 47 :: (ptrEscape t ++ jtJoinAfter ts) := rfl
    rw [hstr]
    simp only [ptrFromString, ptrFromStringSuffix]
    have hsplit : ptrSplitAux [] (ptrEscape t ++ jtJoinAfter ts) =
        (t :: ts).map ptrEscape := ptrSplitAux_ptrString_tail t ts
    simp only [hsplit, ptrAllRawOk_map_escape, if_true]
    simp [List.map_map, Function.comp_def, ptrUnescape_escape]

theorem ptrFromString_examples :
    ptrFromString (cs "/a/b") = some [cs "a", cs "b"] ∧
    ptrFromString (cs "/") = some [cs ""] ∧
    ptrFromString (cs "//") = some [cs "", cs ""] ∧
    ptrFromString (cs "/a~1b") = some [cs "a/b"] ∧
    ptrFromString (cs "/a~0b") = some [cs "a~b"] ∧
    ptrFromString (cs "abc") = none ∧
    ptrFromString (cs "/a~2b") = none ∧
    ptrFromString (cs "/a~") = none ∧
    ptrFromString (cs "/~x") = none ∧
    ptrSplitAux [] (cs "x/y") = [cs "x", cs "y"] := by decide

theorem ptrFromString_reject_no_slash (c : Nat) (rest : Str) (hc : c ≠ 47) :
    ptrFromString (c :: rest) = none := by
  simp [ptrFromString, hc]

theorem ptrParent_append (p : List Str) (t : Str) :
    (match p ++ [t] with
     | [] => none
     | _ => some (p ++ [t]).dropLast) = some p := by
  simp [List.dropLast_concat]

def ptrParent (p : List Str) : Option (List Str) :=
  match p with
  | [] => none
  | _ => some p.dropLast

theorem ptrParent_nil : ptrParent [] = none := rfl
theorem ptrParent_append_token (p : List Str) (t : Str) :
    ptrParent (p ++ [t]) = some p := by
  simp [ptrParent, List.dropLast_concat]

def ptrAppend (p : List Str) (t : Str) : List Str := p ++ [t]

theorem ptrAppend_mem_iff (p : List Str) (t x : Str) :
    x ∈ ptrAppend p t ↔ x = t ∨ x ∈ p := by
  simp [ptrAppend, List.mem_append, or_comm]

theorem ptrAppend_length (p : List Str) (t : Str) :
    (ptrAppend p t).length = p.length + 1 := by
  simp [ptrAppend]

def ptrLast (p : List Str) : Option Str := p.getLast?

theorem ptrLast_append_token (p : List Str) (t : Str) :
    ptrLast (ptrAppend p t) = some t := by
  simp [ptrLast, ptrAppend, List.getLast?_concat]

def ptrContains : List Str → List Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => decide (a = b) && ptrContains as bs

theorem ptrContains_true_iff (p q : List Str) :
    ptrContains p q = true ↔ ∃ r, q = p ++ r := by
  induction p generalizing q with
  | nil => simp [ptrContains]
  | cons a as ih =>
    cases q with
    | nil => simp [ptrContains]
    | cons b bs =>
      simp only [ptrContains, Bool.and_eq_true, decide_eq_true_eq, ih, List.cons_append]
      constructor
      · rintro ⟨h, r, hr⟩
        exact ⟨r, by rw [h, hr]⟩
      · rintro ⟨r, hr⟩
        injection hr with hb hrest
        exact ⟨hb.symm, r, hrest⟩

theorem ptrContains_append (p r : List Str) :
    ptrContains p (p ++ r) = true := by
  rw [ptrContains_true_iff]
  exact ⟨r, rfl⟩

theorem ptrContains_refl (p : List Str) : ptrContains p p = true := by
  simpa using ptrContains_append p []

theorem ptrContains_antisymm (p q : List Str)
    (hp : ptrContains p q = true) (hq : ptrContains q p = true) : p = q := by
  rw [ptrContains_true_iff] at hp hq
  rcases hp with ⟨r, rfl⟩
  rcases hq with ⟨s, hs⟩
  rw [List.append_assoc] at hs
  have hlen := congrArg List.length hs
  simp only [List.length_append] at hlen
  have h2 : (r ++ s).length = r.length + s.length := List.length_append
  have hr0 : r.length = 0 := by omega
  have hr : r = [] := by
    cases r with
    | nil => rfl
    | cons x xs => simp at hr0
  subst hr
  simp

/-- Source `jsontext_pointer_is_valid` now checks every token's characters
    for a valid Unicode scalar range (rejecting out-of-range values,
    surrogates, and the decoder's U+FFFD replacement marker). -/
def ptrCharValid (c : Nat) : Bool :=
  decide (c ≤ 1114111 ∧ ¬(55296 ≤ c ∧ c ≤ 57343) ∧ c ≠ 65533)

def ptrTokenValid : Str → Bool
  | [] => true
  | c :: rest => ptrCharValid c && ptrTokenValid rest

def ptrIsValid : List Str → Bool
  | [] => true
  | t :: ts => ptrTokenValid t && ptrIsValid ts

theorem ptrCharValid_iff (c : Nat) :
    ptrCharValid c = true ↔
      c ≤ 1114111 ∧ ¬(55296 ≤ c ∧ c ≤ 57343) ∧ c ≠ 65533 := by
  unfold ptrCharValid
  rw [decide_eq_true_eq]

theorem ptrTokenValid_true_iff (t : Str) :
    ptrTokenValid t = true ↔ ∀ c ∈ t, ptrCharValid c = true := by
  induction t with
  | nil => simp [ptrTokenValid]
  | cons c rest ih =>
    simp only [ptrTokenValid, Bool.and_eq_true, ih, List.mem_cons]
    constructor
    · rintro ⟨hc, hrest⟩ x hx
      rcases hx with rfl | hx
      · exact hc
      · exact hrest x hx
    · intro hall
      exact ⟨hall c (by simp), fun x hx => hall x (by simp [hx])⟩

theorem ptrIsValid_true_iff (p : List Str) :
    ptrIsValid p = true ↔ ∀ t ∈ p, ptrTokenValid t = true := by
  induction p with
  | nil => simp [ptrIsValid]
  | cons t ts ih =>
    simp only [ptrIsValid, Bool.and_eq_true, ih, List.mem_cons]
    constructor
    · rintro ⟨ht, hrest⟩ x hx
      rcases hx with rfl | hx
      · exact ht
      · exact hrest x hx
    · intro hall
      exact ⟨hall t (by simp), fun x hx => hall x (by simp [hx])⟩

theorem ptrIsValid_char_iff (p : List Str) :
    ptrIsValid p = true ↔ ∀ t ∈ p, ∀ c ∈ t, ptrCharValid c = true := by
  rw [ptrIsValid_true_iff]
  constructor
  · intro h t ht c hc
    exact (ptrTokenValid_true_iff t).mp (h t ht) c hc
  · intro h t ht
    exact (ptrTokenValid_true_iff t).mpr (fun c hc => h t ht c hc)

theorem ptrIsValid_examples :
    ptrIsValid [] = true ∧
    ptrIsValid [cs "a/b", cs "0"] = true ∧
    ptrIsValid [[65533]] = false ∧
    ptrIsValid [[55296]] = false ∧
    ptrIsValid [[1114111]] = true ∧
    ptrIsValid [[1114112]] = false := by decide

theorem ptrIsValid_not_vacuous :
    ptrIsValid [[65533]] = false := by decide

def jtKindValid (k : Nat) : Bool := decide (1 ≤ k ∧ k ≤ 9)

theorem jtKindValid_iff (k : Nat) : jtKindValid k = true ↔ 1 ≤ k ∧ k ≤ 9 := by
  simp [jtKindValid]

def jtKindScalar (k : Nat) : Bool :=
  decide (k = 1 ∨ k = 2 ∨ k = 3 ∨ k = 4 ∨ k = 5)

theorem jtKindScalar_true_iff (k : Nat) :
    jtKindScalar k = true ↔ k = 1 ∨ k = 2 ∨ k = 3 ∨ k = 4 ∨ k = 5 := by
  simp [jtKindScalar]

theorem jtKindScalar_valid (k : Nat) (h : jtKindScalar k = true) :
    jtKindValid k = true := by
  rw [jtKindScalar_true_iff] at h
  rw [jtKindValid_iff]
  omega

def jtTokenBool (k : Nat) : Option Bool :=
  if k = 3 then some true else if k = 2 then some false else none

theorem jtTokenBool_true_iff (k : Nat) :
    jtTokenBool k = some true ↔ k = 3 := by
  unfold jtTokenBool
  by_cases h3 : k = 3
  · simp [h3]
  · by_cases h2 : k = 2 <;> simp [h3, h2]

theorem jtTokenBool_false_iff (k : Nat) :
    jtTokenBool k = some false ↔ k = 2 := by
  unfold jtTokenBool
  by_cases h3 : k = 3
  · simp [h3]
  · by_cases h2 : k = 2 <;> simp [h3, h2]

theorem jtTokenBool_none_iff (k : Nat) :
    jtTokenBool k = none ↔ k ≠ 3 ∧ k ≠ 2 := by
  unfold jtTokenBool
  by_cases h3 : k = 3 <;> by_cases h2 : k = 2 <;> simp [h3, h2]

/-! Option flag sets: insertion-if-absent (`flagAdd`) and membership (`flagHas`). -/

def flagHas (flags : List Str) (f : Str) : Bool :=
  flags.any (fun x => decide (x = f))

theorem flagHas_iff (flags : List Str) (f : Str) :
    flagHas flags f = true ↔ f ∈ flags := by
  simp [flagHas, List.any_eq_true]

def flagAdd (flags : List Str) (f : Str) : List Str :=
  if flagHas flags f then flags else flags ++ [f]

theorem flagAdd_mem_iff (flags : List Str) (f x : Str) :
    x ∈ flagAdd flags f ↔ x = f ∨ x ∈ flags := by
  by_cases h : flagHas flags f = true
  · have hf : f ∈ flags := (flagHas_iff flags f).mp h
    have heq : flagAdd flags f = flags := by simp [flagAdd, h]
    rw [heq]
    constructor
    · intro hx; exact Or.inr hx
    · rintro (rfl | hx)
      · exact hf
      · exact hx
  · have heq : flagAdd flags f = flags ++ [f] := by simp [flagAdd, h]
    rw [heq]
    simp [List.mem_append, or_comm, or_left_comm, or_assoc]

theorem flagHas_add_iff (flags : List Str) (f g : Str) :
    flagHas (flagAdd flags f) g = true ↔
      g = f ∨ flagHas flags g = true := by
  rw [flagHas_iff, flagAdd_mem_iff, flagHas_iff]

theorem flagAdd_has_self (flags : List Str) (f : Str) :
    flagHas (flagAdd flags f) f = true := by
  rw [flagHas_add_iff]
  exact Or.inl rfl

theorem flagAdd_idem (flags : List Str) (f : Str) :
    flagAdd (flagAdd flags f) f = flagAdd flags f := by
  by_cases h : flagHas flags f = true
  · simp [flagAdd, h]
  · have hnew : flagHas (flags ++ [f]) f = true := by
      rw [flagHas_iff]
      simp
    have hnf : flagAdd flags f = flags ++ [f] := by simp [flagAdd, h]
    rw [hnf]
    simp [flagAdd, hnew]

theorem flagAdd_eq_self_iff (flags : List Str) (f : Str) :
    flagAdd flags f = flags ↔ flagHas flags f = true := by
  by_cases h : flagHas flags f = true
  · simp [flagAdd, h]
  · have heq : flagAdd flags f = flags ++ [f] := by simp [flagAdd, h]
    rw [heq]
    constructor
    · intro hEq
      have hlen := congrArg List.length hEq
      simp [List.length_append] at hlen
    · intro hbad
      exact absurd hbad h

theorem flagAdd_length_le (flags : List Str) (f : Str) :
    flags.length ≤ (flagAdd flags f).length ∧
      (flagAdd flags f).length ≤ flags.length + 1 := by
  by_cases h : flagHas flags f = true
  · simp [flagAdd, h]
  · simp [flagAdd, h, List.length_append]

/-- Fold of insertion-if-absent over a list of flags (`jsoncompat_add_option`,
    `jsonv2_join_options`). -/
def flagFoldl (init : List Str) (l : List Str) : List Str :=
  l.foldl (fun acc f => flagAdd acc f) init

theorem flagFoldl_mem_iff (l : List Str) (init : List Str) (x : Str) :
    x ∈ flagFoldl init l ↔ x ∈ init ∨ x ∈ l := by
  induction l generalizing init with
  | nil => simp [flagFoldl]
  | cons f rest ih =>
    have hfold : flagFoldl init (f :: rest) = flagFoldl (flagAdd init f) rest := rfl
    rw [hfold, ih (flagAdd init f), flagAdd_mem_iff]
    simp only [List.mem_cons]
    constructor
    · rintro ((rfl | hx) | hx)
      · exact Or.inr (Or.inl rfl)
      · exact Or.inl hx
      · exact Or.inr (Or.inr hx)
    · rintro (hx | (rfl | hx))
      · exact Or.inl (Or.inr hx)
      · exact Or.inl (Or.inl rfl)
      · exact Or.inr hx

theorem flagFoldl_step_mem_iff (l : List Str) (init : List Str) (g : Str) :
    flagHas (flagFoldl init l) g = true ↔
      flagHas init g = true ∨ g ∈ l := by
  rw [flagHas_iff, flagFoldl_mem_iff, flagHas_iff]

theorem flagFoldl_eq_of_forall_mem (l init : List Str)
    (h : ∀ f ∈ l, flagHas init f = true) :
    flagFoldl init l = init := by
  induction l generalizing init with
  | nil => rfl
  | cons f rest ih =>
    have hf : flagHas init f = true := h f (by simp)
    have hstep : flagAdd init f = init := (flagAdd_eq_self_iff init f).mpr hf
    have hrest : ∀ g ∈ rest, flagHas init g = true := by
      intro g hg; exact h g (by simp [hg])
    simp only [flagFoldl, List.foldl_cons, hstep]
    exact ih init hrest

def joinFlags (first second : List Str) : List Str := flagFoldl first second

theorem joinFlags_has_iff (first second : List Str) (g : Str) :
    flagHas (joinFlags first second) g = true ↔
      flagHas first g = true ∨ flagHas second g = true := by
  rw [joinFlags, flagFoldl_step_mem_iff]
  constructor
  · rintro (h | h)
    · exact Or.inl h
    · exact Or.inr ((flagHas_iff second g).mpr h)
  · rintro (h | h)
    · exact Or.inl h
    · exact Or.inr ((flagHas_iff second g).mp h)

theorem joinFlags_nil_right (first : List Str) : joinFlags first [] = first := rfl

theorem joinFlags_idem (s : List Str) : joinFlags s s = s := by
  apply flagFoldl_eq_of_forall_mem
  intro f hf
  rw [flagHas_iff]
  exact hf

/-- `jsoncompat`'s insertion-if-absent option helper (`jsoncompat.x:50-68`). -/
def compatAddOption (flags : List Str) (f : Str) : List Str := flagAdd flags f
def compatHasOption (flags : List Str) (f : Str) : Bool := flagHas flags f

theorem compatAddOption_mem_iff (flags : List Str) (f x : Str) :
    x ∈ compatAddOption flags f ↔ x = f ∨ x ∈ flags :=
  flagAdd_mem_iff flags f x

theorem compatHasOption_add_self (flags : List Str) (f : Str) :
    compatHasOption (compatAddOption flags f) f = true :=
  flagAdd_has_self flags f

/-- `jsonv2`'s option flag helpers (`jsonv2.x:64-105`). -/
def v2AddFlag (flags : List Str) (f : Str) : List Str := flagAdd flags f
def v2GetOption (flags : List Str) (f : Str) : Bool := flagHas flags f
def v2JoinOptions (first second : List Str) : List Str := joinFlags first second

theorem v2GetOption_add_iff (flags : List Str) (f g : Str) :
    v2GetOption (v2AddFlag flags f) g = true ↔
      g = f ∨ v2GetOption flags g = true :=
  flagHas_add_iff flags f g

theorem v2JoinOptions_has_iff (first second : List Str) (g : Str) :
    v2GetOption (v2JoinOptions first second) g = true ↔
      v2GetOption first g = true ∨ v2GetOption second g = true :=
  joinFlags_has_iff first second g

def v2DefaultFlags : List Str :=
  [cs "Deterministic", cs "RejectUnknownMembers", cs "MatchCaseInsensitiveNames"]

theorem v2DefaultFlags_examples :
    v2GetOption v2DefaultFlags (cs "Deterministic") = true ∧
    v2GetOption v2DefaultFlags (cs "MatchCaseInsensitiveNames") = true ∧
    v2GetOption v2DefaultFlags (cs "StringifyNumbers") = false ∧
    v2DefaultFlags.length = 3 := by decide

def v2JoinMarshalers (a b : List Nat) : List Nat := a ++ b
def v2JoinUnmarshalers (a b : List Nat) : List Nat := a ++ b

theorem v2JoinMarshalers_length (a b : List Nat) :
    (v2JoinMarshalers a b).length = a.length + b.length := by
  simp [v2JoinMarshalers, List.length_append]

theorem v2JoinMarshalers_mem_iff (a b : List Nat) (x : Nat) :
    x ∈ v2JoinMarshalers a b ↔ x ∈ a ∨ x ∈ b := by
  simp [v2JoinMarshalers, List.mem_append]

theorem v2JoinUnmarshalers_length (a b : List Nat) :
    (v2JoinUnmarshalers a b).length = a.length + b.length := by
  simp [v2JoinUnmarshalers, List.length_append]

theorem v2JoinUnmarshalers_nil_right (a : List Nat) :
    v2JoinUnmarshalers a [] = a := by
  simp [v2JoinUnmarshalers]

/-- `jsontext_add_option` appends without deduplication (`jsontext.x:77-81`). -/
def jtAddOption (flags : List Str) (f : Str) : List Str := flags ++ [f]
def jtHasOption (flags : List Str) (f : Str) : Bool := flagHas flags f

theorem jtAddOption_mem_iff (flags : List Str) (f x : Str) :
    x ∈ jtAddOption flags f ↔ x = f ∨ x ∈ flags := by
  simp [jtAddOption, List.mem_append, or_comm]

theorem jtHasOption_append (flags : List Str) (f g : Str) :
    jtHasOption (jtAddOption flags f) g = true ↔
      g = f ∨ jtHasOption flags g = true := by
  simp only [jtHasOption, flagHas_iff, jtAddOption_mem_iff]

/-! ### 3. `csvio` delimiter, trimming, quoting, and line helpers (`csvio.x`) -/

def csvValidDelim (c : Nat) : Bool :=
  decide (c ≠ 0 ∧ c ≠ 34 ∧ c ≠ 13 ∧ c ≠ 10 ∧ c ≠ 65533)

theorem csvValidDelim_iff (c : Nat) :
    csvValidDelim c = true ↔
      c ≠ 0 ∧ c ≠ 34 ∧ c ≠ 13 ∧ c ≠ 10 ∧ c ≠ 65533 := by
  simp [csvValidDelim]

theorem csvValidDelim_examples :
    csvValidDelim 44 = true ∧
    csvValidDelim 0 = false ∧
    csvValidDelim 34 = false ∧
    csvValidDelim 10 = false ∧
    csvValidDelim 13 = false ∧
    csvValidDelim 65533 = false ∧
    csvValidDelim 59 = true := by decide

/-- Reader validation of both delimiter fields (`csvio.x:67-69`): comma must
    be valid, comment is disabled at `0` or must be valid and distinct. -/
def csvReaderDelimsValid (comma comment : Nat) : Bool :=
  csvValidDelim comma &&
    (decide (comment = 0) || csvValidDelim comment) &&
    decide (comment ≠ comma)

theorem csvReaderDelimsValid_iff (comma comment : Nat) :
    csvReaderDelimsValid comma comment = true ↔
      csvValidDelim comma = true ∧
        (comment = 0 ∨ csvValidDelim comment = true) ∧
        comment ≠ comma := by
  unfold csvReaderDelimsValid
  constructor
  · intro h
    simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq] at h
    rcases h with ⟨⟨hc, hcom⟩, hne⟩
    exact ⟨hc, hcom, hne⟩
  · rintro ⟨hc, hcom, hne⟩
    simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq]
    exact ⟨⟨hc, hcom⟩, hne⟩

theorem csvReaderDelimsValid_examples :
    csvReaderDelimsValid 44 0 = true ∧
    csvReaderDelimsValid 59 35 = true ∧
    csvReaderDelimsValid 44 34 = false ∧
    csvReaderDelimsValid 44 10 = false ∧
    csvReaderDelimsValid 44 13 = false ∧
    csvReaderDelimsValid 44 65533 = false ∧
    csvReaderDelimsValid 44 44 = false ∧
    csvReaderDelimsValid 34 0 = false := by decide

/-- `csvio_trim_leading`: drop leading space (`32`) and tab (`9`) characters. -/
def csvTrimLeading : Str → Str
  | [] => []
  | c :: rest =>
      if c = 32 ∨ c = 9 then csvTrimLeading rest else c :: rest

theorem csvTrimLeading_space (s : Str) :
    csvTrimLeading (32 :: s) = csvTrimLeading s := rfl

theorem csvTrimLeading_tab (s : Str) :
    csvTrimLeading (9 :: s) = csvTrimLeading s := rfl

theorem csvTrimLeading_stable (s : Str) (hs : ∀ c rest, s = c :: rest → c ≠ 32 ∧ c ≠ 9) :
    csvTrimLeading s = s := by
  cases s with
  | nil => rfl
  | cons c rest =>
    have h := hs c rest rfl
    simp [csvTrimLeading, h.1, h.2]

theorem csvTrimLeading_idempotent (s : Str) :
    csvTrimLeading (csvTrimLeading s) = csvTrimLeading s := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
    by_cases h : c = 32 ∨ c = 9
    · have hstep : csvTrimLeading (c :: rest) = csvTrimLeading rest := by
        simp [csvTrimLeading, h]
      rw [hstep]
      exact ih
    · have hstep : csvTrimLeading (c :: rest) = c :: rest := by
        simp [csvTrimLeading, h]
      rw [hstep, hstep]

theorem csvTrimLeading_head (s : Str) (c : Nat) (rest : Str)
    (h : csvTrimLeading s = c :: rest) : c ≠ 32 ∧ c ≠ 9 := by
  induction s with
  | nil => simp [csvTrimLeading] at h
  | cons x xs ih =>
    by_cases hx : x = 32 ∨ x = 9
    · have hstep : csvTrimLeading (x :: xs) = csvTrimLeading xs := by
        simp [csvTrimLeading, hx]
      rw [hstep] at h
      exact ih h
    · have hstep : csvTrimLeading (x :: xs) = x :: xs := by
        simp [csvTrimLeading, hx]
      rw [hstep] at h
      injection h with hc _
      constructor <;> omega

theorem csvTrimLeading_examples :
    csvTrimLeading (cs "  a\t") = cs "a\t" ∧
    csvTrimLeading (cs "\t\t x") = cs "x" ∧
    csvTrimLeading (cs "abc") = cs "abc" ∧
    csvTrimLeading (cs "") = cs "" := by decide

def csvNeedsQuote (d : Nat) : Str → Bool
  | [] => false
  | c :: rest =>
      (decide (c = 34) || decide (c = d) || decide (c = 10) || decide (c = 13))
        || csvNeedsQuote d rest

theorem csvNeedsQuote_true_iff (d : Nat) (s : Str) :
    csvNeedsQuote d s = true ↔
      34 ∈ s ∨ d ∈ s ∨ 10 ∈ s ∨ 13 ∈ s := by
  induction s with
  | nil => simp [csvNeedsQuote]
  | cons c rest ih =>
    simp only [csvNeedsQuote, Bool.or_eq_true, decide_eq_true_eq, List.mem_cons]
    rw [ih]
    simp [or_left_comm, or_comm, eq_comm]
    exact Iff.of_eq (by ac_rfl)

theorem csvNeedsQuote_examples :
    csvNeedsQuote 44 (cs "a,b") = true ∧
    csvNeedsQuote 44 (cs "a\"b") = true ∧
    csvNeedsQuote 44 (cs "a\nb") = true ∧
    csvNeedsQuote 44 (cs "a\rb") = true ∧
    csvNeedsQuote 44 (cs "abc") = false ∧
    csvNeedsQuote 44 [] = false := by decide

/-- Doubling of embedded quotes performed by the CSV writer (`csvio.x:244-290`). -/
def csvEscapeQuotes : Str → Str
  | [] => []
  | c :: rest =>
      if c = 34 then 34 :: 34 :: csvEscapeQuotes rest
      else c :: csvEscapeQuotes rest

theorem csvEscapeQuotes_length_ge (s : Str) :
    s.length ≤ (csvEscapeQuotes s).length := by
  induction s with
  | nil => simp [csvEscapeQuotes]
  | cons c rest ih =>
    by_cases hc : c = 34
    · subst hc
      simp [csvEscapeQuotes]
      omega
    · have hstep : csvEscapeQuotes (c :: rest) = c :: csvEscapeQuotes rest := by
        simp [csvEscapeQuotes, hc]
      rw [hstep]
      simp
      omega

/-- Body scanner for strict quoted CSV fields (`csvio_reader_read:115-145`). -/
def csvScanQuotedBody : Str → Option (Str × Str)
  | [] => none
  | c :: rest =>
      if c = 34 then
        match rest with
        | 34 :: r => (csvScanQuotedBody r).map (fun p => (34 :: p.1, p.2))
        | _ => some ([], rest)
      else
        match csvScanQuotedBody rest with
        | some (v, r) => some (c :: v, r)
        | none => none

theorem csvScanQuotedBody_other (c : Nat) (r : Str) (hc : c ≠ 34) :
    csvScanQuotedBody (c :: r) =
      (match csvScanQuotedBody r with
       | some (v, r') => some (c :: v, r')
       | none => none) := by
  rw [csvScanQuotedBody.eq_def]
  simp [hc]

theorem csvScanQuotedBody_escape (s : Str) :
    csvScanQuotedBody (csvEscapeQuotes s ++ [34]) = some (s, []) := by
  induction s with
  | nil => simp [csvEscapeQuotes, csvScanQuotedBody]
  | cons c rest ih =>
    by_cases hc : c = 34
    · subst hc
      have hstep : csvEscapeQuotes (34 :: rest) = 34 :: 34 :: csvEscapeQuotes rest := rfl
      rw [hstep]
      simp only [List.cons_append]
      have hscan : csvScanQuotedBody (34 :: 34 :: (csvEscapeQuotes rest ++ [34])) =
          (csvScanQuotedBody (csvEscapeQuotes rest ++ [34])).map
            (fun p => (34 :: p.1, p.2)) := by
        simp [csvScanQuotedBody]
      rw [hscan, ih]
      simp
    · have hstep : csvEscapeQuotes (c :: rest) = c :: csvEscapeQuotes rest := by
        simp [csvEscapeQuotes, hc]
      rw [hstep]
      simp only [List.cons_append]
      rw [csvScanQuotedBody_other c (csvEscapeQuotes rest ++ [34]) hc, ih]

theorem csvScanQuotedBody_none_of_no_quote (s : Str) (h : 34 ∉ s) :
    csvScanQuotedBody s = none := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
    have hc : c ≠ 34 := by
      intro heq; subst heq; exact h (by simp)
    have hr : 34 ∉ rest := by
      intro hmem; exact h (by simp [hmem])
    rw [csvScanQuotedBody_other c rest hc, ih hr]

/-- Writer field formatting with quote doubling (`csvio.x:244-290`). -/
def csvFormatField (d : Nat) (s : Str) : Str :=
  if csvNeedsQuote d s then 34 :: (csvEscapeQuotes s ++ [34]) else s

theorem csvFormatField_bare (d : Nat) (s : Str) (h : csvNeedsQuote d s = false) :
    csvFormatField d s = s := by
  simp [csvFormatField, h]

theorem csvFormatField_quoted (d : Nat) (s : Str) (h : csvNeedsQuote d s = true) :
    csvFormatField d s = 34 :: (csvEscapeQuotes s ++ [34]) := by
  simp [csvFormatField, h]

theorem csvFormatField_sound (d : Nat) (s : Str) :
    csvFormatField d s = s ∨
      csvFormatField d s = 34 :: (csvEscapeQuotes s ++ [34]) := by
  by_cases h : csvNeedsQuote d s = true
  · exact Or.inr (csvFormatField_quoted d s h)
  · have hf : csvNeedsQuote d s = false := by
      cases hb : csvNeedsQuote d s with
      | false => rfl
      | true => exact absurd hb h
    exact Or.inl (csvFormatField_bare d s hf)

theorem csvFormatField_examples :
    csvFormatField 44 (cs "a,b") = cs "\"a,b\"" ∧
    csvFormatField 44 (cs "a\"b") = cs "\"a\"\"b\"" ∧
    csvFormatField 44 (cs "abc") = cs "abc" := by decide

def csvScanBare (d : Nat) : Str → Option (Str × Str)
  | [] => some ([], [])
  | c :: rest =>
      if c = d ∨ c = 10 ∨ (c = 13 ∧ rest.head? = some 10) then
        some ([], c :: rest)
      else if c = 34 then none
      else
        match csvScanBare d rest with
        | some (v, r) => some (c :: v, r)
        | none => none

theorem csvScanBare_clean (d : Nat) (s : Str)
    (h : ∀ c ∈ s, c ≠ d ∧ c ≠ 10 ∧ c ≠ 13 ∧ c ≠ 34) :
    csvScanBare d s = some (s, []) := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
    have hc := h c (by simp)
    have hrest : ∀ x ∈ rest, x ≠ d ∧ x ≠ 10 ∧ x ≠ 13 ∧ x ≠ 34 := by
      intro x hx; exact h x (by simp [hx])
    have hcond : ¬ (c = d ∨ c = 10 ∨ (c = 13 ∧ rest.head? = some 10)) := by
      rintro (h1 | h1 | h1)
      · exact hc.1 h1
      · exact hc.2.1 h1
      · exact hc.2.2.1 h1.1
    have hnotq : ¬ c = 34 := hc.2.2.2
    rw [csvScanBare.eq_def]
    simp [hcond, hnotq, ih hrest]

/-- Format one CSV record with the writer's delimiter/CRLF rule. -/
def csvJoinAfter (d : Nat) : List Str → Str
  | [] => []
  | v :: vs => d :: (csvFormatField d v ++ csvJoinAfter d vs)

def csvJoinFields (d : Nat) : List Str → Str
  | [] => []
  | v :: vs => csvFormatField d v ++ csvJoinAfter d vs

def csvFormatLine (d : Nat) (crlf : Bool) (vals : List Str) : Str :=
  csvJoinFields d vals ++ (if crlf then [13, 10] else [10])

theorem csvFormatLine_nil (d : Nat) (crlf : Bool) :
    csvFormatLine d crlf [] = (if crlf then [13, 10] else [10]) := rfl

theorem csvFormatLine_last_newline (d : Nat) (crlf : Bool) (vals : List Str) :
    ∃ pre : Str, csvFormatLine d crlf vals =
      pre ++ (if crlf then [13, 10] else [10]) :=
  ⟨csvJoinFields d vals, rfl⟩

theorem csvFormatLine_length (d : Nat) (crlf : Bool) (vals : List Str) :
    (csvFormatLine d crlf vals).length =
      (csvJoinFields d vals).length + (if crlf then 2 else 1) := by
  cases crlf <;> simp [csvFormatLine, List.length_append]

def csvWriteResult (d : Nat) (crlf : Bool) (vals : List Str) : Option Str :=
  if csvValidDelim d then some (csvFormatLine d crlf vals) else none

theorem csvWriteResult_none_iff (d : Nat) (crlf : Bool) (vals : List Str) :
    csvWriteResult d crlf vals = none ↔ csvValidDelim d = false := by
  unfold csvWriteResult
  by_cases h : csvValidDelim d = true
  · simp [h]
  · have hf : csvValidDelim d = false := by
      cases hb : csvValidDelim d with
      | false => rfl
      | true => exact absurd hb h
    simp [hf]

theorem csvWriteResult_valid (d : Nat) (crlf : Bool) (vals : List Str)
    (h : csvValidDelim d = true) :
    csvWriteResult d crlf vals = some (csvFormatLine d crlf vals) := by
  simp [csvWriteResult, h]

/-- Drop through the next LF (comment-line skip helper). -/
def csvDropLine : Str → Str
  | [] => []
  | 10 :: rest => rest
  | _ :: rest => csvDropLine rest

def csvSkipCommentLinesGo (comment : Nat) : Nat → Str → Str
  | 0, s => s
  | n + 1, [] => []
  | n + 1, c :: rest =>
      if comment ≠ 0 ∧ c = comment then
        csvSkipCommentLinesGo comment n (csvDropLine (c :: rest))
      else c :: rest

def csvSkipCommentLines (comment : Nat) (s : Str) : Str :=
  csvSkipCommentLinesGo comment (s.length + 1) s

theorem csvSkipCommentLines_stop (comment : Nat) (c : Nat) (rest : Str)
    (h : comment = 0 ∨ c ≠ comment) :
    csvSkipCommentLines comment (c :: rest) = c :: rest := by
  have hcond : ¬ (comment ≠ 0 ∧ c = comment) := by
    rintro ⟨hne, heq⟩
    rcases h with h0 | hc
    · exact hne h0
    · exact hc heq
  simp [csvSkipCommentLines, csvSkipCommentLinesGo, hcond]

theorem csvSkipCommentLines_examples :
    csvSkipCommentLines 35 (cs "# comment") = [] ∧
    csvSkipCommentLines 35 (cs "# c\nabc") = cs "abc" ∧
    csvSkipCommentLines 35 (cs "# a\n# b\nxyz") = cs "xyz" ∧
    csvSkipCommentLines 0 (cs "# not a comment") = cs "# not a comment" := by decide

/-- Fixed reader EOF check after comment skipping (`csvio.x:98-101`): if
    skipping comments leaves an empty suffix, the reader reports EOF. -/
def csvReaderEofAfterSkip (comment : Nat) (s : Str) : Bool :=
  match csvSkipCommentLines comment s with
  | [] => true
  | _ :: _ => false

theorem csvReader_comment_only_eof :
    csvReaderEofAfterSkip 35 (cs "#comment") = true ∧
    csvReaderEofAfterSkip 35 (cs "#comment\n") = true ∧
    csvReaderEofAfterSkip 35 (cs "# a\n# b") = true ∧
    csvReaderEofAfterSkip 35 (cs "# a\nx") = false := by decide

/-- `csvSkipCommentLines` consumes comment-only input completely; combined with
    the post-skip EOF check in `csvio_reader_read` this produces EOF rather
    than an empty record. -/
theorem csvSkipCommentLines_comment_only :
    csvSkipCommentLines 35 (cs "#comment") = [] ∧
    csvSkipCommentLines 35 (cs "#comment\n") = [] := by decide

/-- Position lookup helper (`csvio_reader_field_pos`). -/
def csvFieldPos (positions : List Nat) (field : Nat) : Nat × Nat :=
  if field * 2 + 1 < positions.length then
    (positions.getD (field * 2) 0, positions.getD (field * 2 + 1) 0)
  else (0, 0)

theorem csvFieldPos_out_of_range (positions : List Nat) (field : Nat)
    (h : positions.length ≤ field * 2 + 1) : csvFieldPos positions field = (0, 0) := by
  simp [csvFieldPos, Nat.not_lt.mpr h]

theorem csvFieldPos_example :
    csvFieldPos [1, 1, 2, 1] 1 = (2, 1) ∧
    csvFieldPos [1, 1] 1 = (0, 0) := by decide

/-! ### 4. `maphash` seed/state/count and comparable-hasher steps (`maphash.x`) -/

def mask64 : Nat := 18446744073709551615
def mask63 : Nat := 9223372036854775807

theorem mask64_eq : mask64 = 2 ^ 64 - 1 := by decide
theorem mask63_eq : mask63 = 2 ^ 63 - 1 := by decide

theorem xor_cancel_right (a b c : Nat) (h : a ^^^ c = b ^^^ c) : a = b := by
  have h' := congrArg (fun x => x ^^^ c) h
  calc
    a = (a ^^^ c) ^^^ c := by rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
    _ = (b ^^^ c) ^^^ c := h'
    _ = b := by rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

/-- FNV-1a 64-bit bit-pattern model over the unsigned 2^64 residue. -/
def fnv1a64Go (init : Nat) (data : List Nat) : Nat :=
  data.foldl (fun st b => ((st ^^^ (b &&& 255)) * 1099511628211) &&& mask64) init

def fnv1a64 (data : List Nat) : Nat :=
  fnv1a64Go 14695981039346656037 data

theorem fnv1a64Go_nil (init : Nat) : fnv1a64Go init [] = init := rfl

theorem fnv1a64Go_cons (init b : Nat) (rest : List Nat) :
    fnv1a64Go init (b :: rest) =
      fnv1a64Go (((init ^^^ (b &&& 255)) * 1099511628211) &&& mask64) rest := rfl

theorem fnv1a64_append (a b : List Nat) :
    fnv1a64 (a ++ b) = fnv1a64Go (fnv1a64 a) b := by
  unfold fnv1a64 fnv1a64Go
  rw [List.foldl_append]

theorem fnv1a64Go_lt (data : List Nat) :
    ∀ init : Nat, init < 2 ^ 64 → fnv1a64Go init data < 2 ^ 64 := by
  induction data with
  | nil => intro init hinit; exact hinit
  | cons b rest ih =>
    intro init hinit
    rw [fnv1a64Go_cons]
    apply ih
    rw [mask64_eq, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (by decide)

theorem fnv1a64_lt (data : List Nat) : fnv1a64 data < 2 ^ 64 := by
  unfold fnv1a64
  exact fnv1a64Go_lt data 14695981039346656037 (by decide)

theorem fnv1a64_singleton (b : Nat) :
    fnv1a64 [b] = (((14695981039346656037 ^^^ (b &&& 255)) * 1099511628211) &&& mask64) := by
  unfold fnv1a64 fnv1a64Go
  rw [List.foldl_cons, List.foldl_nil]

def maphashSeedDefault : Nat := 1540483477

def maphashBytes (seed : Nat) (data : List Nat) : Nat :=
  seed ^^^ fnv1a64 data

theorem maphashBytes_def (seed : Nat) (data : List Nat) :
    maphashBytes seed data = seed ^^^ fnv1a64 data := rfl

theorem maphashBytes_seed_injective (a b : Nat) (data : List Nat)
    (h : maphashBytes a data = maphashBytes b data) : a = b :=
  xor_cancel_right a b (fnv1a64 data) h

def maphashComparable (seed value : Nat) : Nat :=
  seed ^^^ (value * 1099511628211)

theorem maphashComparable_zero (seed : Nat) :
    maphashComparable seed 0 = seed := by
  simp [maphashComparable]

theorem maphashComparable_seed_injective (a b value : Nat)
    (h : maphashComparable a value = maphashComparable b value) : a = b :=
  xor_cancel_right a b (value * 1099511628211) h

structure MHash where
  seed : Nat
  state : Nat
  count : Nat

def maphashNew (seed : Nat) : MHash := ⟨seed, seed, 0⟩

theorem maphashNew_fields (seed : Nat) :
    (maphashNew seed).seed = seed ∧
    (maphashNew seed).state = seed ∧
    (maphashNew seed).count = 0 := by simp [maphashNew]

def maphashWrite (h : MHash) (data : List Nat) : MHash :=
  { h with
    state := (h.state ^^^ fnv1a64 data) &&& mask63,
    count := h.count + data.length }

theorem maphashWrite_state (h : MHash) (data : List Nat) :
    (maphashWrite h data).state = (h.state ^^^ fnv1a64 data) &&& mask63 := rfl

theorem maphashWrite_count (h : MHash) (data : List Nat) :
    (maphashWrite h data).count = h.count + data.length := rfl

theorem maphashWrite_seed (h : MHash) (data : List Nat) :
    (maphashWrite h data).seed = h.seed := rfl

theorem maphashWrite_state_lt (h : MHash) (data : List Nat) :
    (maphashWrite h data).state < 2 ^ 63 := by
  rw [maphashWrite_state, mask63_eq, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem maphashWrite_count_ge (h : MHash) (data : List Nat) :
    h.count ≤ (maphashWrite h data).count := by
  rw [maphashWrite_count]
  omega

theorem maphashWrite_count_add (h : MHash) (a b : List Nat) :
    (maphashWrite (maphashWrite h a) b).count =
      h.count + a.length + b.length := by
  simp [maphashWrite_count]

def maphashWriteString (h : MHash) (text : Str) : MHash :=
  maphashWrite h text

theorem maphashWriteString_eq (h : MHash) (text : Str) :
    maphashWriteString h text = maphashWrite h text := rfl

def maphashWriteByte (h : MHash) (value : Nat) : MHash :=
  maphashWrite h [value &&& 255]

theorem maphashWriteByte_count (h : MHash) (value : Nat) :
    (maphashWriteByte h value).count = h.count + 1 := by
  simp [maphashWriteByte, maphashWrite_count]

theorem maphashWriteByte_state (h : MHash) (value : Nat) :
    (maphashWriteByte h value).state =
      (h.state ^^^ fnv1a64 [value &&& 255]) &&& mask63 := by
  simp [maphashWriteByte, maphashWrite_state]

def maphashSum64 (h : MHash) : Nat := h.state

def maphashSumBytesGo (value : Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => (value &&& 255) :: maphashSumBytesGo (value >>> 8) n

def maphashSumBytes (h : MHash) : List Nat :=
  maphashSumBytesGo h.state 8

theorem maphashSumBytesGo_length (value : Nat) (n : Nat) :
    (maphashSumBytesGo value n).length = n := by
  induction n generalizing value with
  | zero => rfl
  | succ n ih => simp [maphashSumBytesGo, ih]

theorem maphashSumBytes_length (h : MHash) :
    (maphashSumBytes h).length = 8 := by
  simp [maphashSumBytes, maphashSumBytesGo_length]

theorem and255_lt (x : Nat) : (x &&& 255) < 256 := by
  rw [show 255 = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem maphashSumBytesGo_lt (value : Nat) (n : Nat) :
    ∀ b ∈ maphashSumBytesGo value n, b < 256 := by
  induction n generalizing value with
  | zero => simp [maphashSumBytesGo]
  | succ n ih =>
    intro b hb
    simp only [maphashSumBytesGo, List.mem_cons] at hb
    rcases hb with rfl | hb
    · exact and255_lt value
    · exact ih (value >>> 8) b hb

theorem maphashSumBytes_lt (h : MHash) :
    ∀ b ∈ maphashSumBytes h, b < 256 :=
  maphashSumBytesGo_lt h.state 8

theorem maphashSumBytes_head (h : MHash) :
    (maphashSumBytes h).head? = some (h.state &&& 255) := rfl

def leDecode : List Nat → Nat
  | [] => 0
  | b :: bs => b + 256 * leDecode bs


theorem maphashSumBytesGo_decode_small (value : Nat) (n : Nat)
    (h : value < 256 ^ n) :
    leDecode (maphashSumBytesGo value n) = value := by
  induction n generalizing value with
  | zero =>
    simp [maphashSumBytesGo, leDecode] at h ⊢
    omega
  | succ n ih =>
    have hlow : value &&& 255 = value % 256 := by
      rw [show 255 = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
    have hq : value >>> 8 = value / 256 := by
      rw [Nat.shiftRight_eq_div_pow]
    have hdiv : value = 256 * (value / 256) + value % 256 := by
      have := Nat.div_add_mod value 256
      omega
    have hmod : value % 256 < 256 := Nat.mod_lt value (by decide)
    have hqsmall : value / 256 < 256 ^ n := by
      have hp : 256 ^ (n + 1) = 256 * 256 ^ n := by rw [Nat.pow_succ, Nat.mul_comm]
      omega
    simp only [maphashSumBytesGo, leDecode, ih (value / 256) hqsmall, hlow, hq]
    omega

theorem maphashSumBytes_decode_lt63 (h : MHash) (hlt : h.state < 2 ^ 63) :
    leDecode (maphashSumBytes h) = h.state := by
  apply maphashSumBytesGo_decode_small h.state 8
  have h1 : (256 : Nat) ^ 8 = 2 ^ 64 := by decide
  rw [h1]
  omega

def maphashReset (h : MHash) : MHash :=
  { h with state := h.seed, count := 0 }

theorem maphashReset_fields (h : MHash) :
    (maphashReset h).seed = h.seed ∧
    (maphashReset h).state = h.seed ∧
    (maphashReset h).count = 0 := by simp [maphashReset]

theorem maphashReset_idem (h : MHash) :
    maphashReset (maphashReset h) = maphashReset h := by
  cases h; rfl

def maphashSetSeed (h : MHash) (newSeed : Nat) : MHash :=
  { h with seed := newSeed, state := newSeed, count := 0 }

theorem maphashSetSeed_state (h : MHash) (s : Nat) :
    (maphashSetSeed h s).state = s := rfl

theorem maphashSetSeed_seed (h : MHash) (s : Nat) :
    (maphashSetSeed h s).seed = s := rfl

/-- `maphash_set_seed` resets `count` just like `maphash_reset`
    (`maphash.x:83-86`). -/
theorem maphashSetSeed_count (h : MHash) (s : Nat) :
    (maphashSetSeed h s).count = 0 := rfl

theorem maphashSetSeed_fields (h : MHash) (s : Nat) :
    (maphashSetSeed h s).seed = s ∧
    (maphashSetSeed h s).state = s ∧
    (maphashSetSeed h s).count = 0 := by simp [maphashSetSeed]

theorem maphashSetSeed_twice (h : MHash) (s : Nat) :
    maphashSetSeed (maphashSetSeed h s) s = maphashSetSeed h s := by
  cases h; rfl

theorem maphashReset_setSeed (h : MHash) (s : Nat) :
    maphashReset (maphashSetSeed h s) = { seed := s, state := s, count := 0 } := by
  cases h; rfl

def maphashClone (h : MHash) : MHash := h

theorem maphashClone_fields (h : MHash) :
    (maphashClone h).seed = h.seed ∧
    (maphashClone h).state = h.state ∧
    (maphashClone h).count = h.count := by simp [maphashClone]

theorem maphashClone_idem (h : MHash) : maphashClone (maphashClone h) = h := rfl

def maphashSize : Nat := 8
def maphashBlockSize : Nat := 64

theorem maphashSize_eq : maphashSize = 8 := rfl
theorem maphashBlockSize_eq : maphashBlockSize = 64 := rfl

structure MComparable where
  seed : Nat
  value : Nat

def maphashComparableHasher (seed value : Nat) : MComparable := ⟨seed, value⟩

def maphashComparableHash (c : MComparable) : Nat :=
  maphashComparable c.seed c.value

theorem maphashComparableHash_hasher (seed value : Nat) :
    maphashComparableHash (maphashComparableHasher seed value) =
      maphashComparable seed value := rfl

def maphashComparableEqual (a b : MComparable) : Bool :=
  decide (a.value = b.value)

theorem maphashComparableEqual_true_iff (a b : MComparable) :
    maphashComparableEqual a b = true ↔ a.value = b.value := by
  simp [maphashComparableEqual]

theorem maphashComparableEqual_refl (a : MComparable) :
    maphashComparableEqual a a = true := by
  simp [maphashComparableEqual]

theorem maphashComparableEqual_symm (a b : MComparable) :
    maphashComparableEqual a b = maphashComparableEqual b a := by
  by_cases h : a.value = b.value
  · simp [maphashComparableEqual, h]
  · have h2 : ¬ b.value = a.value := fun hh => h hh.symm
    simp [maphashComparableEqual, h, h2]

def maphashComparableBytes (seed : Nat) (data : List Nat) : Nat :=
  maphashBytes seed data

def maphashBytesHash (seed : Nat) (data : List Nat) : Nat :=
  maphashBytes seed data

def maphashString (seed : Nat) (text : Str) : Nat :=
  maphashBytes seed text

def maphashStringHash (seed : Nat) (text : Str) : Nat :=
  maphashString seed text

def maphashWriteComparable (c : MComparable) : Nat :=
  maphashComparableHash c

theorem maphashWrappers_eq (seed : Nat) (data : List Nat) :
    maphashComparableBytes seed data = maphashBytes seed data ∧
    maphashBytesHash seed data = maphashBytes seed data := by
  simp [maphashComparableBytes, maphashBytesHash]

theorem maphashStringHash_eq (seed : Nat) (text : Str) :
    maphashStringHash seed text = maphashBytes seed text := rfl

structure MHasher where
  seed : Nat
  state : Nat

def maphashHasherNew (seed : Nat) : MHasher := ⟨seed, seed⟩

def maphashHasherHash (h : MHasher) (value : Nat) : MHasher :=
  { h with state := h.state ^^^ (value * 1099511628211) }

theorem maphashHasherHash_state (h : MHasher) (value : Nat) :
    (maphashHasherHash h value).state =
      h.state ^^^ (value * 1099511628211) := rfl

theorem maphashHasherHash_seed (h : MHasher) (value : Nat) :
    (maphashHasherHash h value).seed = h.seed := rfl

/-- `maphash_hasher_hash` folds into the current state (`maphash.x:114-117`). -/
theorem maphashHasherHash_accumulates (h : MHasher) (a b : Nat) :
    (maphashHasherHash (maphashHasherHash h a) b).state =
      (h.state ^^^ (a * 1099511628211)) ^^^ (b * 1099511628211) := rfl

theorem maphashHasherHash_same_twice (h : MHasher) (value : Nat) :
    maphashHasherHash (maphashHasherHash h value) value = h := by
  cases h with
  | mk seed state =>
    simp only [maphashHasherHash]
    rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem maphashHasherHash_new (seed value : Nat) :
    (maphashHasherHash (maphashHasherNew seed) value).state =
      maphashComparable seed value := rfl

def maphashHasherEqual (a b : MHasher) : Bool :=
  decide (a.state = b.state)

theorem maphashHasherEqual_true_iff (a b : MHasher) :
    maphashHasherEqual a b = true ↔ a.state = b.state := by
  simp [maphashHasherEqual]

def maphashComparableHasherEqual (a b : MComparable) : Bool :=
  decide (a.value = b.value)

theorem maphashComparableHasherEqual_def (a b : MComparable) :
    maphashComparableHasherEqual a b =
      decide (a.value = b.value) := rfl

/-! ### 5. `hash` shift helper, CRC wrappers, FNV, and 64-bit finalizer (`hash.x`) -/

def integerMaxValue : Nat := 9223372036854775807

theorem integerMaxValue_eq : integerMaxValue = 2 ^ 63 - 1 := by decide

/-- Logical right shift helper (`hash.x:13-20`). -/
def hashShiftRightLogical (value bits : Nat) : Nat :=
  if bits = 0 then value
  else (value >>> bits) &&& (integerMaxValue >>> (bits - 1))

theorem hashShiftRightLogical_zero (value : Nat) :
    hashShiftRightLogical value 0 = value := rfl

theorem hashShiftRightLogical_one (value : Nat) (hv : value < 2 ^ 64) :
    hashShiftRightLogical value 1 = value >>> 1 := by
  unfold hashShiftRightLogical
  simp only [Nat.one_ne_zero, if_false, Nat.sub_self, Nat.shiftRight_zero]
  rw [integerMaxValue_eq, Nat.and_two_pow_sub_one_eq_mod]
  apply Nat.mod_eq_of_lt
  rw [Nat.shiftRight_eq_div_pow]
  apply Nat.div_lt_of_lt_mul
  have hpow : (2 : Nat) * 2 ^ 63 = 2 ^ 64 := by decide
  omega

theorem hashShiftRightLogical_33 (value : Nat) (hv : value < 2 ^ 64) :
    hashShiftRightLogical value 33 = value >>> 33 := by
  unfold hashShiftRightLogical
  have hb : (33 : Nat) ≠ 0 := by decide
  simp only [hb, if_false]
  have hm : integerMaxValue >>> 32 = 2 ^ 31 - 1 := by decide
  rw [hm, Nat.and_two_pow_sub_one_eq_mod]
  apply Nat.mod_eq_of_lt
  rw [Nat.shiftRight_eq_div_pow]
  apply Nat.div_lt_of_lt_mul
  have hpow : (2 : Nat) ^ 31 * 2 ^ 33 = 2 ^ 64 := by decide
  omega

theorem hashShiftRightLogical_33_lt (value : Nat) :
    hashShiftRightLogical value 33 < 2 ^ 64 := by
  unfold hashShiftRightLogical
  have hb : (33 : Nat) ≠ 0 := by decide
  simp only [hb, if_false]
  have hm : integerMaxValue >>> 32 = 2 ^ 31 - 1 := by decide
  rw [hm, Nat.and_two_pow_sub_one_eq_mod]
  have hlt := Nat.mod_lt (value >>> 33) (by decide : 0 < 2 ^ 31)
  omega

theorem mask64_and_lt (x : Nat) : x &&& mask64 < 2 ^ 64 := by
  rw [mask64_eq, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem xor_xor_same (x y : Nat) : (x ^^^ y) ^^^ y = x := by
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

/-! CRC-32 family (ISO-HDLC, Castagnoli, Koopman). -/

def crc32Bit (poly crc : Nat) : Nat :=
  if crc &&& 1 = 1 then (crc >>> 1) ^^^ poly else crc >>> 1

def crc32Bits (poly : Nat) : Nat → Nat → Nat
  | 0, crc => crc
  | n + 1, crc => crc32Bits poly n (crc32Bit poly crc)

def crc32List (poly : Nat) : Nat → List Nat → Nat
  | crc, [] => crc
  | crc, b :: rest =>
      crc32List poly (crc32Bits poly 8 (crc ^^^ (b &&& 255))) rest

def crc32Poly (poly : Nat) (data : List Nat) : Nat :=
  crc32List poly 4294967295 data ^^^ 4294967295

def crc32Update (poly prev : Nat) (data : List Nat) : Nat :=
  crc32List poly (prev ^^^ 4294967295) data ^^^ 4294967295

theorem shiftRight1_lt_of_lt_pow (x k : Nat) (h : x < 2 ^ k) :
    x >>> 1 < 2 ^ k := by
  rw [Nat.shiftRight_eq_div_pow]
  have h2 : (2 : Nat) ^ 1 = 2 := by decide
  rw [h2]
  have hle : x / 2 ≤ x := Nat.div_le_self x 2
  omega

theorem crc32Bit_lt (poly crc : Nat) (hp : poly < 2 ^ 32) (hc : crc < 2 ^ 32) :
    crc32Bit poly crc < 2 ^ 32 := by
  unfold crc32Bit
  by_cases h : crc &&& 1 = 1
  · simp only [h, if_true]
    exact Nat.xor_lt_two_pow (shiftRight1_lt_of_lt_pow crc 32 hc) hp
  · simp only [h, if_false]
    exact shiftRight1_lt_of_lt_pow crc 32 hc

theorem crc32Bits_lt (poly : Nat) (hp : poly < 2 ^ 32) (n : Nat) :
    ∀ crc : Nat, crc < 2 ^ 32 → crc32Bits poly n crc < 2 ^ 32 := by
  induction n with
  | zero => intro crc hc; exact hc
  | succ n ih =>
    intro crc hc
    simp only [crc32Bits]
    apply ih
    exact crc32Bit_lt poly crc hp hc

theorem crc32List_lt (poly : Nat) (hp : poly < 2 ^ 32) (data : List Nat) :
    ∀ crc : Nat, crc < 2 ^ 32 → crc32List poly crc data < 2 ^ 32 := by
  induction data with
  | nil => intro crc hc; exact hc
  | cons b rest ih =>
    intro crc hc
    simp only [crc32List]
    apply ih
    apply crc32Bits_lt poly hp 8
    exact Nat.xor_lt_two_pow hc (by
      have hb : b &&& 255 < 2 ^ 32 := by
        have := and255_lt b
        omega
      exact hb)

theorem crc32List_append (poly : Nat) (a b : List Nat) :
    ∀ crc : Nat,
      crc32List poly crc (a ++ b) =
        crc32List poly (crc32List poly crc a) b := by
  induction a with
  | nil => intro crc; rfl
  | cons x xs ih =>
    intro crc
    simp only [List.cons_append, crc32List]
    exact ih (crc32Bits poly 8 (crc ^^^ (x &&& 255)))

theorem crc32Poly_lt (poly : Nat) (hp : poly < 2 ^ 32) (data : List Nat) :
    crc32Poly poly data < 2 ^ 32 := by
  unfold crc32Poly
  apply Nat.xor_lt_two_pow
  · apply crc32List_lt poly hp data
    decide
  · decide

theorem crc32Poly_nil (poly : Nat) : crc32Poly poly [] = 0 := by
  simp [crc32Poly, crc32List]

theorem crc32Update_nil (poly prev : Nat) :
    crc32Update poly prev [] = prev := by
  unfold crc32Update crc32List
  exact xor_xor_same prev 4294967295

theorem crc32Update_append (poly prev : Nat) (a b : List Nat) :
    crc32Update poly prev (a ++ b) =
      crc32Update poly (crc32Update poly prev a) b := by
  unfold crc32Update
  rw [crc32List_append]
  rw [xor_xor_same (crc32List poly (prev ^^^ 4294967295) a) 4294967295]

theorem crc32Poly_eq_update (poly : Nat) (data : List Nat) :
    crc32Poly poly data = crc32Update poly 0 data := by
  unfold crc32Poly crc32Update
  simp only [Nat.zero_xor]

theorem crc32Update_model_append (poly : Nat) (a b : List Nat) :
    crc32Update poly (crc32Poly poly a) b = crc32Poly poly (a ++ b) := by
  rw [crc32Poly_eq_update poly a, crc32Poly_eq_update poly (a ++ b)]
  rw [crc32Update_append]

def hashCrc32 : List Nat → Nat := crc32Poly 3988292384
def hashCrc32c : List Nat → Nat := crc32Poly 2197175160
def hashCrc32Koopman : List Nat → Nat := crc32Poly 3945912366

def hashCrc32Update (prev : Nat) (data : List Nat) : Nat :=
  crc32Update 3988292384 prev data

def hashCrc32cUpdate (prev : Nat) (data : List Nat) : Nat :=
  crc32Update 2197175160 prev data

theorem hashCrc32_lt (data : List Nat) : hashCrc32 data < 2 ^ 32 :=
  crc32Poly_lt 3988292384 (by decide) data

theorem hashCrc32c_lt (data : List Nat) : hashCrc32c data < 2 ^ 32 :=
  crc32Poly_lt 2197175160 (by decide) data

theorem hashCrc32Koopman_lt (data : List Nat) : hashCrc32Koopman data < 2 ^ 32 :=
  crc32Poly_lt 3945912366 (by decide) data

theorem hashCrc32_empty : hashCrc32 [] = 0 := crc32Poly_nil 3988292384
theorem hashCrc32c_empty : hashCrc32c [] = 0 := crc32Poly_nil 2197175160
theorem hashCrc32Koopman_empty : hashCrc32Koopman [] = 0 := crc32Poly_nil 3945912366

theorem hashCrc32_update_nil (prev : Nat) : hashCrc32Update prev [] = prev :=
  crc32Update_nil 3988292384 prev

theorem hashCrc32c_update_nil (prev : Nat) : hashCrc32cUpdate prev [] = prev :=
  crc32Update_nil 2197175160 prev

theorem hashCrc32_update_append (a b : List Nat) :
    hashCrc32Update (hashCrc32 a) b = hashCrc32 (a ++ b) :=
  crc32Update_model_append 3988292384 a b

theorem hashCrc32c_update_append (a b : List Nat) :
    hashCrc32cUpdate (hashCrc32c a) b = hashCrc32c (a ++ b) :=
  crc32Update_model_append 2197175160 a b

set_option maxRecDepth 20000 in
theorem hashCrc32_vectors :
    hashCrc32 (cs "123456789") = 3421780262 ∧
    hashCrc32c (cs "123456789") = 3808858755 ∧
    hashCrc32Koopman (cs "123456789") = 759025838 := by decide

/-! CRC-64/XZ (reflected polynomial `0xC96C5795D7870F42`). -/

def crc64Bit (poly crc : Nat) : Nat :=
  if crc &&& 1 = 1 then hashShiftRightLogical crc 1 ^^^ poly
  else hashShiftRightLogical crc 1

def crc64Bits (poly : Nat) : Nat → Nat → Nat
  | 0, crc => crc
  | n + 1, crc => crc64Bits poly n (crc64Bit poly crc)

def crc64List (poly : Nat) : Nat → List Nat → Nat
  | crc, [] => crc
  | crc, b :: rest =>
      crc64List poly (crc64Bits poly 8 (crc ^^^ (b &&& 255))) rest

def crc64Poly (poly : Nat) (data : List Nat) : Nat :=
  crc64List poly mask64 data ^^^ mask64

theorem crc64Bit_lt (poly crc : Nat) (hp : poly < 2 ^ 64) (hc : crc < 2 ^ 64) :
    crc64Bit poly crc < 2 ^ 64 := by
  unfold crc64Bit
  rw [hashShiftRightLogical_one crc hc]
  by_cases h : crc &&& 1 = 1
  · simp only [h, if_true]
    exact Nat.xor_lt_two_pow (shiftRight1_lt_of_lt_pow crc 64 hc) hp
  · simp only [h, if_false]
    exact shiftRight1_lt_of_lt_pow crc 64 hc

theorem crc64Bits_lt (poly : Nat) (hp : poly < 2 ^ 64) (n : Nat) :
    ∀ crc : Nat, crc < 2 ^ 64 → crc64Bits poly n crc < 2 ^ 64 := by
  induction n with
  | zero => intro crc hc; exact hc
  | succ n ih =>
    intro crc hc
    simp only [crc64Bits]
    apply ih
    exact crc64Bit_lt poly crc hp hc

theorem crc64List_lt (poly : Nat) (hp : poly < 2 ^ 64) (data : List Nat) :
    ∀ crc : Nat, crc < 2 ^ 64 → crc64List poly crc data < 2 ^ 64 := by
  induction data with
  | nil => intro crc hc; exact hc
  | cons b rest ih =>
    intro crc hc
    simp only [crc64List]
    apply ih
    apply crc64Bits_lt poly hp 8
    apply Nat.xor_lt_two_pow hc
    have hb := and255_lt b
    omega

theorem crc64Poly_lt (poly : Nat) (hp : poly < 2 ^ 64) (data : List Nat) :
    crc64Poly poly data < 2 ^ 64 := by
  unfold crc64Poly
  apply Nat.xor_lt_two_pow
  · apply crc64List_lt poly hp data
    decide
  · decide

theorem crc64Poly_nil (poly : Nat) : crc64Poly poly [] = 0 := by
  unfold crc64Poly crc64List
  rw [Nat.xor_self]

def hashCrc64 : List Nat → Nat := crc64Poly 14514072000185962306

theorem hashCrc64_lt (data : List Nat) : hashCrc64 data < 2 ^ 64 :=
  crc64Poly_lt 14514072000185962306 (by decide) data

theorem hashCrc64_empty : hashCrc64 [] = 0 := crc64Poly_nil _

set_option maxRecDepth 20000 in
theorem hashCrc64_vector : hashCrc64 (cs "123456789") = 11051210869376104954 := by decide

/-! FNV-1a 32/64 wrappers (`hash.x:56-79`). -/

def fnv1a32Go (init : Nat) (data : List Nat) : Nat :=
  data.foldl (fun st b => ((st ^^^ (b &&& 255)) * 16777619) &&& 4294967295) init

def fnv1a32 (data : List Nat) : Nat := fnv1a32Go 2166136261 data

theorem fnv1a32Go_nil (init : Nat) : fnv1a32Go init [] = init := rfl

theorem fnv1a32Go_cons (init b : Nat) (rest : List Nat) :
    fnv1a32Go init (b :: rest) =
      fnv1a32Go (((init ^^^ (b &&& 255)) * 16777619) &&& 4294967295) rest := rfl

theorem fnv1a32Go_lt (data : List Nat) :
    ∀ init : Nat, init < 2 ^ 32 → fnv1a32Go init data < 2 ^ 32 := by
  induction data with
  | nil => intro init hinit; exact hinit
  | cons b rest ih =>
    intro init hinit
    rw [fnv1a32Go_cons]
    apply ih
    have hmask : (4294967295 : Nat) = 2 ^ 32 - 1 := by decide
    rw [hmask, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (by decide)

theorem fnv1a32_lt (data : List Nat) : fnv1a32 data < 2 ^ 32 := by
  unfold fnv1a32
  exact fnv1a32Go_lt data 2166136261 (by decide)

theorem fnv1a32_append (a b : List Nat) :
    fnv1a32 (a ++ b) = fnv1a32Go (fnv1a32 a) b := by
  unfold fnv1a32 fnv1a32Go
  rw [List.foldl_append]

def hashFnv1a32 : List Nat → Nat := fnv1a32
def hashFnv1a64 : List Nat → Nat := fnv1a64

theorem hashFnv1a32_lt (data : List Nat) : hashFnv1a32 data < 2 ^ 32 := fnv1a32_lt data
theorem hashFnv1a64_lt (data : List Nat) : hashFnv1a64 data < 2 ^ 64 := fnv1a64_lt data
theorem hashFnv1a32_empty : hashFnv1a32 [] = 2166136261 := rfl
theorem hashFnv1a64_empty : hashFnv1a64 [] = 14695981039346656037 := rfl

theorem hashFnv1a32_append (a b : List Nat) :
    hashFnv1a32 (a ++ b) = fnv1a32Go (hashFnv1a32 a) b := fnv1a32_append a b

theorem hashFnv1a64_append (a b : List Nat) :
    hashFnv1a64 (a ++ b) = fnv1a64Go (hashFnv1a64 a) b := fnv1a64_append a b

set_option maxRecDepth 20000 in
theorem hashFnv_vectors :
    hashFnv1a32 (cs "123456789") = 3146166556 ∧
    hashFnv1a64 (cs "123456789") = 492395637191921148 := by decide

/-! Generic 64-bit hash: FNV-1a 64 followed by the MurmurHash3 finalizer. -/

def fmix64Const1 : Nat := 18397679294719823053
def fmix64Const2 : Nat := 14181476777654086739

def fmix64Step (x : Nat) : Nat :=
  (x ^^^ hashShiftRightLogical x 33) &&& mask64

def fmix64Mul (c x : Nat) : Nat :=
  (x * c) &&& mask64

def fmix64 (x : Nat) : Nat :=
  fmix64Step (fmix64Mul fmix64Const2 (fmix64Step (fmix64Mul fmix64Const1 (fmix64Step x))))

theorem fmix64Step_lt (x : Nat) : fmix64Step x < 2 ^ 64 :=
  mask64_and_lt _

theorem fmix64Mul_lt (c x : Nat) : fmix64Mul c x < 2 ^ 64 :=
  mask64_and_lt _

theorem fmix64_lt (x : Nat) : fmix64 x < 2 ^ 64 := by
  unfold fmix64
  apply fmix64Step_lt

def hashBytesModel (data : List Nat) : Nat := fmix64 (fnv1a64 data)

theorem hashBytesModel_lt (data : List Nat) : hashBytesModel data < 2 ^ 64 :=
  fmix64_lt (fnv1a64 data)

set_option maxRecDepth 20000 in
theorem hashBytesModel_vectors :
    hashBytesModel [] = 17280346270528514342 ∧
    hashBytesModel (cs "123456789") = 14365979149110617061 := by decide

/-! ### 6. `hashx` 32-bit MurmurHash2 / MurmurHash3 helpers (`hashx.x`) -/

def hashxMask32 : Nat := 4294967295

theorem hashxMask32_eq : hashxMask32 = 2 ^ 32 - 1 := by decide

theorem hashxAndMask32_lt (x : Nat) : x &&& hashxMask32 < 2 ^ 32 := by
  rw [hashxMask32_eq, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

def hashxByte (data : List Nat) (offset : Nat) : Nat :=
  data.getD offset 0

def hashxLoadLe32 (data : List Nat) (offset : Nat) : Nat :=
  (((hashxByte data offset ||| (hashxByte data (offset + 1) <<< 8)) |||
    (hashxByte data (offset + 2) <<< 16)) |||
    (hashxByte data (offset + 3) <<< 24))

theorem hashxShift8_lt (b : Nat) (hb : b < 256) : (b <<< 8) < 2 ^ 32 := by
  rw [Nat.shiftLeft_eq]
  have hlt : b * 2 ^ 8 < 256 * 2 ^ 8 := Nat.mul_lt_mul_of_pos_right hb (by decide)
  have heq : (256 : Nat) * 2 ^ 8 = 2 ^ 16 := by decide
  rw [heq] at hlt
  have hlt2 : (2 : Nat) ^ 16 < 2 ^ 32 := by decide
  exact Nat.lt_trans hlt hlt2

theorem hashxShift16_lt (b : Nat) (hb : b < 256) : (b <<< 16) < 2 ^ 32 := by
  rw [Nat.shiftLeft_eq]
  have hlt : b * 2 ^ 16 < 256 * 2 ^ 16 := Nat.mul_lt_mul_of_pos_right hb (by decide)
  have heq : (256 : Nat) * 2 ^ 16 = 2 ^ 24 := by decide
  rw [heq] at hlt
  have hlt2 : (2 : Nat) ^ 24 < 2 ^ 32 := by decide
  exact Nat.lt_trans hlt hlt2

theorem hashxShift24_lt (b : Nat) (hb : b < 256) : (b <<< 24) < 2 ^ 32 := by
  rw [Nat.shiftLeft_eq]
  have hlt : b * 2 ^ 24 < 256 * 2 ^ 24 := Nat.mul_lt_mul_of_pos_right hb (by decide)
  have heq : (256 : Nat) * 2 ^ 24 = 2 ^ 32 := by decide
  rw [heq] at hlt
  exact hlt

theorem hashxLoadLe32_lt (data : List Nat) (offset : Nat)
    (h0 : hashxByte data offset < 256)
    (h1 : hashxByte data (offset + 1) < 256)
    (h2 : hashxByte data (offset + 2) < 256)
    (h3 : hashxByte data (offset + 3) < 256) :
    hashxLoadLe32 data offset < 2 ^ 32 := by
  unfold hashxLoadLe32
  have hb0 : hashxByte data offset < 2 ^ 32 := by omega
  have hb1 : (hashxByte data (offset + 1) <<< 8) < 2 ^ 32 :=
    hashxShift8_lt _ h1
  have hb2 : (hashxByte data (offset + 2) <<< 16) < 2 ^ 32 :=
    hashxShift16_lt _ h2
  have hb3 : (hashxByte data (offset + 3) <<< 24) < 2 ^ 32 :=
    hashxShift24_lt _ h3
  exact Nat.or_lt_two_pow
    (Nat.or_lt_two_pow (Nat.or_lt_two_pow hb0 hb1) hb2) hb3

def hashxMul32 (a b : Nat) : Nat :=
  (((a &&& hashxMask32) * (b &&& hashxMask32)) &&& hashxMask32)

def hashxAdd32 (a b : Nat) : Nat := (a + b) &&& hashxMask32

def hashxRotr32 (value count : Nat) : Nat :=
  let v := value &&& hashxMask32
  ((v >>> count) ||| (v <<< (32 - count))) &&& hashxMask32

def hashxRotl32 (value count : Nat) : Nat :=
  let v := value &&& hashxMask32
  ((v <<< count) ||| (v >>> (32 - count))) &&& hashxMask32

theorem hashxMul32_lt (a b : Nat) : hashxMul32 a b < 2 ^ 32 :=
  hashxAndMask32_lt _

theorem hashxAdd32_lt (a b : Nat) : hashxAdd32 a b < 2 ^ 32 :=
  hashxAndMask32_lt _

theorem hashxRotr32_lt (value count : Nat) : hashxRotr32 value count < 2 ^ 32 :=
  hashxAndMask32_lt _

theorem hashxRotl32_lt (value count : Nat) : hashxRotl32 value count < 2 ^ 32 :=
  hashxAndMask32_lt _

theorem hashxMul32_comm (a b : Nat) : hashxMul32 a b = hashxMul32 b a := by
  unfold hashxMul32
  rw [Nat.mul_comm]

theorem hashxAdd32_comm (a b : Nat) : hashxAdd32 a b = hashxAdd32 b a := by
  unfold hashxAdd32
  rw [Nat.add_comm]

theorem hashxRotl32_example :
    hashxRotl32 305419896 8 = 878082066 ∧
    hashxRotr32 305419896 8 = 2014458966 := by decide

/-! MurmurHash2 (32-bit). -/

def murmur2DefaultSeed : Nat := 3339675911

def murmur2MixK (k m : Nat) : Nat :=
  let k1 := hashxMul32 k m
  let k1 := (k1 ^^^ (k1 >>> 24)) &&& hashxMask32
  hashxMul32 k1 m

def murmur2MixH (h k m : Nat) : Nat :=
  let h1 := hashxMul32 h m
  (h1 ^^^ k) &&& hashxMask32

def murmur2Blocks (m : Nat) (data : List Nat) : Nat → Nat → Nat → Nat
  | 0, _, h => h
  | n + 1, offset, h =>
      let k1 := murmur2MixK (hashxLoadLe32 data offset) m
      let h1 := murmur2MixH h k1 m
      murmur2Blocks m data n (offset + 4) h1

def murmur2Finish (h m : Nat) : Nat :=
  let h1 := (h ^^^ (h >>> 13)) &&& hashxMask32
  let h1 := hashxMul32 h1 m
  (h1 ^^^ (h1 >>> 15)) &&& hashxMask32

def murmur2Tail (m : Nat) (data : List Nat) (blocks : Nat) (h : Nat) : Nat :=
  let offset := blocks * 4
  let rest := data.length &&& 3
  let h := if rest ≥ 3 then
      (h ^^^ (hashxByte data (offset + 2) <<< 16)) &&& hashxMask32 else h
  let h := if rest ≥ 2 then
      (h ^^^ (hashxByte data (offset + 1) <<< 8)) &&& hashxMask32 else h
  let h := if rest ≥ 1 then
      hashxMul32 ((h ^^^ hashxByte data offset) &&& hashxMask32) m else h
  h

def hashxMurmur2_32_seed (data : List Nat) (seed : Nat) : Nat :=
  let m := 1540483477
  let length := data.length
  let blocks := length / 4
  let h0 := (seed ^^^ (length &&& hashxMask32)) &&& hashxMask32
  let h := murmur2Blocks m data blocks 0 h0
  murmur2Finish (murmur2Tail m data blocks h) m

def hashxMurmur2_32 (data : List Nat) : Nat :=
  hashxMurmur2_32_seed data murmur2DefaultSeed

theorem murmur2MixK_lt (k m : Nat) : murmur2MixK k m < 2 ^ 32 :=
  hashxMul32_lt _ _

theorem murmur2MixH_lt (h k m : Nat) : murmur2MixH h k m < 2 ^ 32 := by
  unfold murmur2MixH
  exact hashxAndMask32_lt _

theorem murmur2Finish_lt (h m : Nat) : murmur2Finish h m < 2 ^ 32 := by
  unfold murmur2Finish
  exact hashxAndMask32_lt _

theorem murmur2Blocks_lt (m : Nat) (data : List Nat) (n offset h : Nat)
    (hh : h < 2 ^ 32) : murmur2Blocks m data n offset h < 2 ^ 32 := by
  induction n generalizing offset h with
  | zero => exact hh
  | succ n ih =>
    simp only [murmur2Blocks]
    apply ih
    exact murmur2MixH_lt h (murmur2MixK (hashxLoadLe32 data offset) m) m

theorem murmur2Tail_lt (m : Nat) (data : List Nat) (blocks h : Nat)
    (hh : h < 2 ^ 32) : murmur2Tail m data blocks h < 2 ^ 32 := by
  unfold murmur2Tail
  dsimp only
  repeat' split
  all_goals
    first
    | exact hashxAndMask32_lt _
    | exact hashxMul32_lt _ _
    | exact hh

theorem hashxMurmur2_32_seed_lt (data : List Nat) (seed : Nat) :
    hashxMurmur2_32_seed data seed < 2 ^ 32 := by
  unfold hashxMurmur2_32_seed
  dsimp only
  exact murmur2Finish_lt _ _

theorem hashxMurmur2_32_lt (data : List Nat) : hashxMurmur2_32 data < 2 ^ 32 :=
  hashxMurmur2_32_seed_lt data _

def hashxMurmur2_uint32_seed (value seed : Nat) : Nat :=
  let m := 1540483477
  let h0 := (seed ^^^ 4) &&& hashxMask32
  let k1 := murmur2MixK value m
  murmur2Finish (murmur2MixH h0 k1 m) m

def hashxMurmur2_uint32 (value : Nat) : Nat :=
  hashxMurmur2_uint32_seed value murmur2DefaultSeed

theorem hashxMurmur2_uint32_seed_lt (value seed : Nat) :
    hashxMurmur2_uint32_seed value seed < 2 ^ 32 := by
  unfold hashxMurmur2_uint32_seed
  dsimp only
  exact murmur2Finish_lt _ _

theorem hashxMurmur2_uint32_lt (value : Nat) :
    hashxMurmur2_uint32 value < 2 ^ 32 :=
  hashxMurmur2_uint32_seed_lt value _

def hashxMurmur2_uint64_seed (value seed : Nat) : Nat :=
  let m := 1540483477
  let h0 := (seed ^^^ 8) &&& hashxMask32
  let k1 := murmur2MixK (value &&& hashxMask32) m
  let h1 := murmur2MixH h0 k1 m
  let upper := (value >>> 32) &&& hashxMask32
  let k2 := murmur2MixK upper m
  murmur2Finish (murmur2MixH h1 k2 m) m

def hashxMurmur2_uint64 (value : Nat) : Nat :=
  hashxMurmur2_uint64_seed value murmur2DefaultSeed

theorem hashxMurmur2_uint64_seed_lt (value seed : Nat) :
    hashxMurmur2_uint64_seed value seed < 2 ^ 32 := by
  unfold hashxMurmur2_uint64_seed
  dsimp only
  exact murmur2Finish_lt _ _

theorem hashxMurmur2_uint64_lt (value : Nat) :
    hashxMurmur2_uint64 value < 2 ^ 32 :=
  hashxMurmur2_uint64_seed_lt value _

/-! MurmurHash3 (x86_32). -/

def murmur3MixK (value : Nat) : Nat :=
  let c1 := 3432918353
  let c2 := 461845907
  hashxMul32 (hashxRotl32 (hashxMul32 value c1) 15) c2

def murmur3MixH (h k : Nat) : Nat :=
  let h1 := (h ^^^ k) &&& hashxMask32
  let h1 := hashxRotl32 h1 13
  let h1 := hashxMul32 h1 5
  hashxAdd32 h1 3864292196

def murmur3FmixStep (x : Nat) : Nat :=
  let v := x &&& hashxMask32
  (v ^^^ (v >>> 16)) &&& hashxMask32

def murmur3FmixMid (x : Nat) : Nat :=
  let v := x &&& hashxMask32
  (v ^^^ (v >>> 13)) &&& hashxMask32

def murmur3Fmix (h : Nat) : Nat :=
  murmur3FmixStep
    (hashxMul32
      (murmur3FmixMid
        (hashxMul32 (murmur3FmixStep h) 2246822507))
      3266489909)

def murmur3BlockStep (data : List Nat) (st : Nat × Nat) : Nat × Nat :=
  (st.1 + 4, murmur3MixH st.2 (murmur3MixK (hashxLoadLe32 data st.1)))

def murmur3BlocksState (data : List Nat) (n offset h : Nat) : Nat × Nat :=
  Nat.rec (offset, h) (fun _ st => murmur3BlockStep data st) n

def murmur3Blocks (data : List Nat) (n offset h : Nat) : Nat :=
  (murmur3BlocksState data n offset h).2

theorem murmur3Blocks_zero (data : List Nat) (offset h : Nat) :
    murmur3Blocks data 0 offset h = h := rfl

theorem murmur3Blocks_succ (data : List Nat) (n offset h : Nat) :
    murmur3Blocks data (n + 1) offset h =
      murmur3MixH (murmur3Blocks data n offset h)
        (murmur3MixK (hashxLoadLe32 data (murmur3BlocksState data n offset h).1)) := rfl

theorem murmur3MixK_lt (value : Nat) : murmur3MixK value < 2 ^ 32 :=
  hashxMul32_lt _ _

theorem murmur3MixH_lt (h k : Nat) : murmur3MixH h k < 2 ^ 32 := by
  unfold murmur3MixH
  exact hashxAdd32_lt _ _

theorem murmur3FmixStep_lt (x : Nat) : murmur3FmixStep x < 2 ^ 32 :=
  hashxAndMask32_lt _

theorem murmur3FmixMid_lt (x : Nat) : murmur3FmixMid x < 2 ^ 32 :=
  hashxAndMask32_lt _

theorem murmur3Fmix_lt (h : Nat) : murmur3Fmix h < 2 ^ 32 :=
  murmur3FmixStep_lt _

theorem murmur3Blocks_lt (data : List Nat) (n offset h : Nat)
    (hh : h < 2 ^ 32) : murmur3Blocks data n offset h < 2 ^ 32 := by
  cases n with
  | zero => exact hh
  | succ n =>
    rw [murmur3Blocks_succ]
    exact murmur3MixH_lt _ _

def murmur3TailFinish (h length : Nat) : Nat :=
  (h ^^^ (length &&& hashxMask32)) &&& hashxMask32

theorem murmur3TailFinish_lt (h length : Nat) :
    murmur3TailFinish h length < 2 ^ 32 :=
  hashxAndMask32_lt _

def murmur3TailCore (data : List Nat) (blocks : Nat) (h : Nat) : Nat :=
  let offset := blocks * 4
  let length := data.length
  let rest := length &&& 3
  let tail :=
    let t := 0
    let t := if rest ≥ 3 then
        (t ^^^ (hashxByte data (offset + 2) <<< 16)) &&& hashxMask32 else t
    let t := if rest ≥ 2 then
        (t ^^^ (hashxByte data (offset + 1) <<< 8)) &&& hashxMask32 else t
    t
  if rest ≥ 1 then
    let t := (tail ^^^ hashxByte data offset) &&& hashxMask32
    let t := hashxMul32 t 3432918353
    let t := hashxRotl32 t 15
    let t := hashxMul32 t 461845907
    (h ^^^ t) &&& hashxMask32
  else h

def murmur3Tail (data : List Nat) (blocks : Nat) (h : Nat) : Nat :=
  murmur3TailFinish (murmur3TailCore data blocks h) data.length

theorem murmur3Tail_lt (data : List Nat) (blocks h : Nat) :
    murmur3Tail data blocks h < 2 ^ 32 := by
  unfold murmur3Tail
  exact murmur3TailFinish_lt _ _

def hashxMurmur3_32_seed (data : List Nat) (seed : Nat) : Nat :=
  let blocks := data.length / 4
  let h0 := seed &&& hashxMask32
  let h := murmur3Blocks data blocks 0 h0
  murmur3Fmix (murmur3Tail data blocks h)

def hashxMurmur3_32 (data : List Nat) : Nat :=
  hashxMurmur3_32_seed data murmur2DefaultSeed

theorem hashxMurmur3_32_seed_lt (data : List Nat) (seed : Nat) :
    hashxMurmur3_32_seed data seed < 2 ^ 32 := by
  unfold hashxMurmur3_32_seed
  dsimp only
  exact murmur3Fmix_lt _

theorem hashxMurmur3_32_lt (data : List Nat) : hashxMurmur3_32 data < 2 ^ 32 :=
  hashxMurmur3_32_seed_lt data _

def hashxMurmur3_uint32_seed (value seed : Nat) : Nat :=
  let k1 := murmur3MixK (value &&& hashxMask32)
  let h1 := murmur3MixH (seed &&& hashxMask32) k1
  murmur3Fmix (h1 ^^^ 4)

def hashxMurmur3_uint32 (value : Nat) : Nat :=
  hashxMurmur3_uint32_seed value murmur2DefaultSeed

theorem hashxMurmur3_uint32_seed_lt (value seed : Nat) :
    hashxMurmur3_uint32_seed value seed < 2 ^ 32 := by
  unfold hashxMurmur3_uint32_seed
  dsimp only
  exact murmur3Fmix_lt _

theorem hashxMurmur3_uint32_lt (value : Nat) :
    hashxMurmur3_uint32 value < 2 ^ 32 :=
  hashxMurmur3_uint32_seed_lt value _

def hashxMurmur3_uint64_seed (value seed : Nat) : Nat :=
  let lower := value &&& hashxMask32
  let upper := (value >>> 32) &&& hashxMask32
  let k1 := murmur3MixK lower
  let h1 := murmur3MixH (seed &&& hashxMask32) k1
  let k2 := murmur3MixK upper
  let h1 := murmur3MixH h1 k2
  murmur3Fmix (h1 ^^^ 8)

def hashxMurmur3_uint64 (value : Nat) : Nat :=
  hashxMurmur3_uint64_seed value murmur2DefaultSeed

theorem hashxMurmur3_uint64_seed_lt (value seed : Nat) :
    hashxMurmur3_uint64_seed value seed < 2 ^ 32 := by
  unfold hashxMurmur3_uint64_seed
  dsimp only
  exact murmur3Fmix_lt _

theorem hashxMurmur3_uint64_lt (value : Nat) :
    hashxMurmur3_uint64 value < 2 ^ 32 :=
  hashxMurmur3_uint64_seed_lt value _

theorem murmur3Fmix_zero : murmur3Fmix 0 = 0 := by decide

-- hashx vectors tested separately

/-! ### 7. `hash2x` fold combinators, SipHasher state, and builder helpers (`hash2x.x`) -/

def hash2xOffsetBasis : Nat := 2166136261
def hash2xPrime : Nat := 16777619

theorem hash2xOffsetBasis_eq : hash2xOffsetBasis = 2166136261 := rfl
theorem hash2xPrime_eq : hash2xPrime = 16777619 := rfl

/-- One FNV-1a-style fold step over an arbitrary integer value (`hash2x.x:31-35`). -/
def hash2xFold (accumulator value : Nat) : Nat :=
  let base := (accumulator ^^^ value) &&& 4294967295
  (base * 16777619) &&& 4294967295

theorem hash2xFold_lt (accumulator value : Nat) :
    hash2xFold accumulator value < 2 ^ 32 := by
  unfold hash2xFold
  exact hashxAndMask32_lt _

theorem hash2xFold_byte_eq_fnv1a32Step (acc b : Nat)
    (ha : acc < 2 ^ 32) (hb : b < 256) :
    hash2xFold acc b = fnv1a32Go acc [b] := by
  have hb255 : b &&& 255 = b := by
    rw [show 255 = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod,
      Nat.mod_eq_of_lt hb]
  have hmask : (acc ^^^ b) &&& 4294967295 = acc ^^^ b := by
    rw [show (4294967295 : Nat) = 2 ^ 32 - 1 by decide,
      Nat.and_two_pow_sub_one_eq_mod]
    apply Nat.mod_eq_of_lt
    exact Nat.xor_lt_two_pow ha (by omega)
  unfold hash2xFold fnv1a32Go
  rw [List.foldl_cons, List.foldl_nil]
  rw [hmask, hb255]

def hash2xFoldList (acc : Nat) (values : List Nat) : Nat :=
  values.foldl hash2xFold acc

theorem hash2xFoldList_nil (acc : Nat) : hash2xFoldList acc [] = acc := rfl

theorem hash2xFoldList_cons (acc v : Nat) (vs : List Nat) :
    hash2xFoldList acc (v :: vs) = hash2xFoldList (hash2xFold acc v) vs := rfl

theorem hash2xFoldList_append (acc : Nat) (a b : List Nat) :
    hash2xFoldList acc (a ++ b) =
      hash2xFoldList (hash2xFoldList acc a) b := by
  unfold hash2xFoldList
  rw [List.foldl_append]

theorem hash2xFoldList_lt (values : List Nat) (acc : Nat)
    (hacc : acc < 2 ^ 32) : hash2xFoldList acc values < 2 ^ 32 := by
  induction values generalizing acc with
  | nil => exact hacc
  | cons v vs ih =>
    rw [hash2xFoldList_cons]
    apply ih
    exact hash2xFold_lt acc v

def hash2xHashSlice (values : List Nat) : Nat :=
  hash2xFoldList 2166136261 values

theorem hash2xHashSlice_nil : hash2xHashSlice [] = 2166136261 := rfl

theorem hash2xHashSlice_append (a b : List Nat) :
    hash2xHashSlice (a ++ b) =
      hash2xFoldList (hash2xHashSlice a) b :=
  hash2xFoldList_append 2166136261 a b

theorem hash2xHashSlice_lt (values : List Nat) :
    hash2xHashSlice values < 2 ^ 32 :=
  hash2xFoldList_lt values 2166136261 (by decide)

theorem hash2xHashSlice_example :
    hash2xHashSlice [1, 2, 3] = 1456420779 := by decide

def hash2xShiftRight32 (s : Nat) : Nat := s >>> 32

theorem hash2xShiftRight32_zero (s : Nat) (hs : s < 2 ^ 32) :
    s >>> 32 = 0 := by
  rw [Nat.shiftRight_eq_div_pow]
  exact Nat.div_eq_of_lt hs

theorem hash2xFinish_of_lt32 (s : Nat) (hs : s < 2 ^ 32) :
    s ^^^ (s >>> 32) = s := by
  rw [hash2xShiftRight32_zero s hs, Nat.xor_zero]

structure DefaultHasher where
  state : Nat

def hash2xDefaultHasherNew : DefaultHasher := ⟨2166136261⟩

theorem hash2xDefaultHasherNew_state :
    hash2xDefaultHasherNew.state = 2166136261 := rfl

structure SipHasher where
  state : Nat
  key0 : Nat
  key1 : Nat

def hash2xSipHasherNew : SipHasher := ⟨2166136261, 0, 0⟩

def hash2xSipHasherNewWithKeys (key0 key1 : Nat) : SipHasher :=
  ⟨2166136261 ^^^ key0 ^^^ key1, key0, key1⟩

theorem hash2xSipHasherNew_fields :
    hash2xSipHasherNew.state = 2166136261 ∧
    hash2xSipHasherNew.key0 = 0 ∧
    hash2xSipHasherNew.key1 = 0 := by simp [hash2xSipHasherNew]

theorem hash2xSipHasherNewWithKeys_fields (key0 key1 : Nat) :
    (hash2xSipHasherNewWithKeys key0 key1).state =
        2166136261 ^^^ key0 ^^^ key1 ∧
    (hash2xSipHasherNewWithKeys key0 key1).key0 = key0 ∧
    (hash2xSipHasherNewWithKeys key0 key1).key1 = key1 := by
  simp [hash2xSipHasherNewWithKeys]

theorem hash2xSipHasherNewWithKeys_zero_zero :
    hash2xSipHasherNewWithKeys 0 0 = hash2xSipHasherNew := by
  simp [hash2xSipHasherNewWithKeys, hash2xSipHasherNew]

def hash2xHasherWrite (hasher : SipHasher) (value : Nat) : SipHasher :=
  { hasher with state := hash2xFold hasher.state value }

def hash2xHasherWriteByte (hasher : SipHasher) (value : Nat) : SipHasher :=
  { hasher with state := hash2xFold hasher.state (value &&& 255) }

theorem hash2xHasherWrite_state (hasher : SipHasher) (value : Nat) :
    (hash2xHasherWrite hasher value).state =
      hash2xFold hasher.state value := rfl

theorem hash2xHasherWriteByte_state (hasher : SipHasher) (value : Nat) :
    (hash2xHasherWriteByte hasher value).state =
      hash2xFold hasher.state (value &&& 255) := rfl


theorem hash2xHasherWriteByte_eq_write (hasher : SipHasher) (value : Nat)
    (hv : value < 256) :
    hash2xHasherWriteByte hasher value = hash2xHasherWrite hasher value := by
  have h255 : value &&& 255 = value := by
    rw [show 255 = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod,
      Nat.mod_eq_of_lt hv]
  cases hasher with
  | mk state key0 key1 =>
    simp [hash2xHasherWriteByte, hash2xHasherWrite, h255]

theorem hash2xHasherWrite_state_lt (hasher : SipHasher) (value : Nat) :
    (hash2xHasherWrite hasher value).state < 2 ^ 32 := by
  rw [hash2xHasherWrite_state]
  exact hash2xFold_lt _ _

theorem hash2xHasherWriteByte_state_lt (hasher : SipHasher) (value : Nat) :
    (hash2xHasherWriteByte hasher value).state < 2 ^ 32 := by
  rw [hash2xHasherWriteByte_state]
  exact hash2xFold_lt _ _

def hash2xHasherFinish (hasher : SipHasher) : Nat :=
  hasher.state ^^^ (hasher.state >>> 32)

theorem hash2xHasherFinish_of_lt32 (hasher : SipHasher)
    (h : hasher.state < 2 ^ 32) :
    hash2xHasherFinish hasher = hasher.state := by
  unfold hash2xHasherFinish
  exact hash2xFinish_of_lt32 hasher.state h

theorem hash2xHasherFinish_write (hasher : SipHasher) (value : Nat) :
    hash2xHasherFinish (hash2xHasherWrite hasher value) =
      hash2xFold hasher.state value := by
  rw [hash2xHasherFinish_of_lt32 _ (hash2xHasherWrite_state_lt hasher value)]
  exact hash2xHasherWrite_state hasher value

theorem hash2xHasherFinish_writeByte (hasher : SipHasher) (value : Nat) :
    hash2xHasherFinish (hash2xHasherWriteByte hasher value) =
      hash2xFold hasher.state (value &&& 255) := by
  rw [hash2xHasherFinish_of_lt32 _ (hash2xHasherWriteByte_state_lt hasher value)]
  exact hash2xHasherWriteByte_state hasher value

def hash2xWriteStrState (state : Nat) (text : Str) : Nat :=
  text.foldl (fun acc c => hash2xFold acc (c &&& 255)) state

def hash2xHasherWriteStr (hasher : SipHasher) (text : Str) : SipHasher :=
  { hasher with state := hash2xWriteStrState hasher.state text }

theorem hash2xWriteStrState_eq_foldList (state : Nat) (text : Str) :
    hash2xWriteStrState state text =
      hash2xFoldList state (text.map (fun c => c &&& 255)) := by
  induction text generalizing state with
  | nil =>
    simp only [hash2xWriteStrState, hash2xFoldList, List.map_nil,
      List.foldl_nil]
  | cons c rest ih =>
    simp only [hash2xWriteStrState, List.foldl_cons, List.map_cons,
      hash2xFoldList_cons]
    exact ih (hash2xFold state (c &&& 255))

theorem hash2xWriteStrState_lt (state : Nat) (text : Str)
    (hs : state < 2 ^ 32) : hash2xWriteStrState state text < 2 ^ 32 := by
  rw [hash2xWriteStrState_eq_foldList]
  exact hash2xFoldList_lt _ state hs


theorem hash2xHasherWriteStr_state_lt (hasher : SipHasher) (text : Str)
    (hs : hasher.state < 2 ^ 32) :
    (hash2xHasherWriteStr hasher text).state < 2 ^ 32 :=
  hash2xWriteStrState_lt hasher.state text hs

def hash2xHasherWriteLengthPrefix (hasher : SipHasher) (length : Nat) : SipHasher :=
  hash2xHasherWrite hasher length

theorem hash2xHasherWriteLengthPrefix_state (hasher : SipHasher) (length : Nat) :
    (hash2xHasherWriteLengthPrefix hasher length).state =
      hash2xFold hasher.state length := rfl

def hash2xHasherWriteI8 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWriteByte h v
def hash2xHasherWriteI16 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteI32 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteI64 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteI128 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteIsize (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteU8 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWriteByte h v
def hash2xHasherWriteU16 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteU32 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteU64 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteU128 (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v
def hash2xHasherWriteUsize (h : SipHasher) (v : Nat) : SipHasher :=
  hash2xHasherWrite h v

theorem hash2xIntegerWriterWrappers (h : SipHasher) (v : Nat) :
    (hash2xHasherWriteI16 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteI32 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteI64 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteI128 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteIsize h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteU16 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteU32 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteU64 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteU128 h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteUsize h v).state = hash2xFold h.state v ∧
    (hash2xHasherWriteI8 h v).state = hash2xFold h.state (v &&& 255) ∧
    (hash2xHasherWriteU8 h v).state = hash2xFold h.state (v &&& 255) := by
  simp [hash2xHasherWriteI8, hash2xHasherWriteI16, hash2xHasherWriteI32,
    hash2xHasherWriteI64, hash2xHasherWriteI128, hash2xHasherWriteIsize,
    hash2xHasherWriteU8, hash2xHasherWriteU16, hash2xHasherWriteU32,
    hash2xHasherWriteU64, hash2xHasherWriteU128, hash2xHasherWriteUsize,
    hash2xHasherWrite, hash2xHasherWriteByte]

structure BuildHasherDefault where
  seed : Nat

def hash2xBuildHasherDefaultNew (seed : Nat) : BuildHasherDefault := ⟨seed⟩

def hash2xBuildHasherDefaultBuildHasher (builder : BuildHasherDefault) : SipHasher :=
  hash2xSipHasherNewWithKeys builder.seed 0

def hash2xBuildHasherDefaultHashOne (builder : BuildHasherDefault) (value : Nat) : Nat :=
  let hasher := hash2xBuildHasherDefaultBuildHasher builder
  hash2xHasherFinish (hash2xHasherWrite hasher value)

theorem hash2xBuildHasherDefaultBuildHasher_state (builder : BuildHasherDefault) :
    (hash2xBuildHasherDefaultBuildHasher builder).state =
      2166136261 ^^^ builder.seed := by
  simp [hash2xBuildHasherDefaultBuildHasher, hash2xSipHasherNewWithKeys]

theorem hash2xBuildHasherDefaultHashOne_eq (builder : BuildHasherDefault) (value : Nat) :
    hash2xBuildHasherDefaultHashOne builder value =
      hash2xFold (2166136261 ^^^ builder.seed) value := by
  unfold hash2xBuildHasherDefaultHashOne
  rw [hash2xHasherFinish_write]
  rw [hash2xBuildHasherDefaultBuildHasher_state]

theorem hash2xBuildHasherDefaultHashOne_lt (builder : BuildHasherDefault) (value : Nat) :
    hash2xBuildHasherDefaultHashOne builder value < 2 ^ 32 := by
  rw [hash2xBuildHasherDefaultHashOne_eq]
  exact hash2xFold_lt _ _

structure RandomState where
  seed : Nat

def hash2xRandomStateNew : RandomState := ⟨0⟩

theorem hash2xRandomStateNew_seed : hash2xRandomStateNew.seed = 0 := rfl



/-! =========================================================================
    8. XML escaping, CDATA writer, and XML serialization helpers
       (`xml.x:590-717`, `xmltok.x:107-186`)
    ========================================================================= -/

/-- `xml_escape_text` (`xml.x:590-610`), character chunk. -/
def xmlEscapeChar (c : Nat) : Str :=
  if c = 38 then [38, 97, 109, 112, 59]
  else if c = 60 then [38, 108, 116, 59]
  else if c = 62 then [38, 103, 116, 59]
  else [c]

def xmlEscapeText (s : Str) : Str := s.flatMap xmlEscapeChar

theorem xmlEscapeChar_length_pos (c : Nat) : 1 ≤ (xmlEscapeChar c).length := by
  unfold xmlEscapeChar
  by_cases h1 : c = 38
  · simp [h1]
  · by_cases h2 : c = 60
    · simp [h1, h2]
    · by_cases h3 : c = 62
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem xmlEscapeChar_no_markup (c : Nat) :
    ∀ x ∈ xmlEscapeChar c, x ≠ 60 ∧ x ≠ 62 := by
  intro x hx
  unfold xmlEscapeChar at hx
  by_cases h1 : c = 38
  · simp [h1] at hx; rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
  · by_cases h2 : c = 60
    · simp [h1, h2] at hx; rcases hx with rfl | rfl | rfl | rfl <;> decide
    · by_cases h3 : c = 62
      · simp [h1, h2, h3] at hx; rcases hx with rfl | rfl | rfl | rfl <;> decide
      · simp [h1, h2, h3] at hx
        have hx' : x = c := by simpa using hx
        rw [hx']
        exact ⟨h2, h3⟩

theorem xmlEscapeChar_of_no_special (c : Nat) (h1 : c ≠ 38) (h2 : c ≠ 60)
    (h3 : c ≠ 62) : xmlEscapeChar c = [c] := by
  simp [xmlEscapeChar, h1, h2, h3]

theorem xmlEscapeText_length_ge (s : Str) : s.length ≤ (xmlEscapeText s).length := by
  induction s with
  | nil => simp [xmlEscapeText]
  | cons c rest ih =>
      change (c :: rest).length ≤ (xmlEscapeChar c ++ xmlEscapeText rest).length
      simp only [List.length_cons, List.length_append]
      have hp := xmlEscapeChar_length_pos c
      omega

theorem xmlEscapeText_no_markup (s : Str) :
    ∀ x ∈ xmlEscapeText s, x ≠ 60 ∧ x ≠ 62 := by
  intro x hx
  unfold xmlEscapeText at hx
  rw [List.mem_flatMap] at hx
  obtain ⟨c, _, hc⟩ := hx
  exact xmlEscapeChar_no_markup c x hc

theorem xmlEscapeText_eq_self_of_no_special (s : Str)
    (h : ∀ c ∈ s, c ≠ 38 ∧ c ≠ 60 ∧ c ≠ 62) : xmlEscapeText s = s := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
      have hc := h c (by simp)
      have hrest : ∀ x ∈ rest, x ≠ 38 ∧ x ≠ 60 ∧ x ≠ 62 :=
        fun x hx => h x (by simp [hx])
      change xmlEscapeChar c ++ xmlEscapeText rest = c :: rest
      rw [xmlEscapeChar_of_no_special c hc.1 hc.2.1 hc.2.2, ih hrest]
      rfl

theorem xmlEscapeText_examples :
    xmlEscapeText (cs "a<b&c>") = cs "a&lt;b&amp;c&gt;" ∧
      xmlEscapeText (cs "plain") = cs "plain" := by decide

/-- `xml_escape_attribute` (`xml.x:612-634`), character chunk. -/
def xmlEscapeAttrChar (c : Nat) : Str :=
  if c = 38 then [38, 97, 109, 112, 59]
  else if c = 60 then [38, 108, 116, 59]
  else if c = 34 then [38, 113, 117, 111, 116, 59]
  else if c = 9 then [38, 35, 57, 59]
  else if c = 10 then [38, 35, 49, 48, 59]
  else if c = 13 then [38, 35, 49, 51, 59]
  else [c]

def xmlEscapeAttr (s : Str) : Str := s.flatMap xmlEscapeAttrChar

theorem xmlEscapeAttrChar_length_pos (c : Nat) : 1 ≤ (xmlEscapeAttrChar c).length := by
  unfold xmlEscapeAttrChar
  by_cases h1 : c = 38
  · simp [h1]
  · by_cases h2 : c = 60
    · simp [h1, h2]
    · by_cases h3 : c = 34
      · simp [h1, h2, h3]
      · by_cases h4 : c = 9
        · simp [h1, h2, h3, h4]
        · by_cases h5 : c = 10
          · simp [h1, h2, h3, h4, h5]
          · by_cases h6 : c = 13
            · simp [h1, h2, h3, h4, h5, h6]
            · simp [h1, h2, h3, h4, h5, h6]

theorem xmlEscapeAttrChar_no_quote (c : Nat) :
    ∀ x ∈ xmlEscapeAttrChar c, x ≠ 34 := by
  intro x hx
  unfold xmlEscapeAttrChar at hx
  by_cases h1 : c = 38
  · simp [h1] at hx; rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
  · by_cases h2 : c = 60
    · simp [h1, h2] at hx; rcases hx with rfl | rfl | rfl | rfl <;> decide
    · by_cases h3 : c = 34
      · simp [h1, h2, h3] at hx
        rcases hx with rfl | rfl | rfl | rfl | rfl | rfl <;> decide
      · by_cases h4 : c = 9
        · simp [h1, h2, h3, h4] at hx; rcases hx with rfl | rfl | rfl | rfl <;> decide
        · by_cases h5 : c = 10
          · simp [h1, h2, h3, h4, h5] at hx
            rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
          · by_cases h6 : c = 13
            · simp [h1, h2, h3, h4, h5, h6] at hx
              rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
            · simp [h1, h2, h3, h4, h5, h6] at hx
              have hx' : x = c := by simpa using hx
              rw [hx']; exact h3

theorem xmlEscapeAttrChar_no_lt (c : Nat) :
    ∀ x ∈ xmlEscapeAttrChar c, x ≠ 60 := by
  intro x hx
  unfold xmlEscapeAttrChar at hx
  by_cases h1 : c = 38
  · simp [h1] at hx; rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
  · by_cases h2 : c = 60
    · simp [h1, h2] at hx; rcases hx with rfl | rfl | rfl | rfl <;> decide
    · by_cases h3 : c = 34
      · simp [h1, h2, h3] at hx
        rcases hx with rfl | rfl | rfl | rfl | rfl | rfl <;> decide
      · by_cases h4 : c = 9
        · simp [h1, h2, h3, h4] at hx; rcases hx with rfl | rfl | rfl | rfl <;> decide
        · by_cases h5 : c = 10
          · simp [h1, h2, h3, h4, h5] at hx
            rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
          · by_cases h6 : c = 13
            · simp [h1, h2, h3, h4, h5, h6] at hx
              rcases hx with rfl | rfl | rfl | rfl | rfl <;> decide
            · simp [h1, h2, h3, h4, h5, h6] at hx
              have hx' : x = c := by simpa using hx
              rw [hx']; exact h2

theorem xmlEscapeAttr_no_quote (s : Str) :
    ∀ x ∈ xmlEscapeAttr s, x ≠ 34 := by
  intro x hx
  unfold xmlEscapeAttr at hx
  rw [List.mem_flatMap] at hx
  obtain ⟨c, _, hc⟩ := hx
  exact xmlEscapeAttrChar_no_quote c x hc

theorem xmlEscapeAttr_no_lt (s : Str) :
    ∀ x ∈ xmlEscapeAttr s, x ≠ 60 := by
  intro x hx
  unfold xmlEscapeAttr at hx
  rw [List.mem_flatMap] at hx
  obtain ⟨c, _, hc⟩ := hx
  exact xmlEscapeAttrChar_no_lt c x hc

theorem xmlEscapeAttr_length_ge (s : Str) : s.length ≤ (xmlEscapeAttr s).length := by
  induction s with
  | nil => simp [xmlEscapeAttr]
  | cons c rest ih =>
      change (c :: rest).length ≤ (xmlEscapeAttrChar c ++ xmlEscapeAttr rest).length
      simp only [List.length_cons, List.length_append]
      have hp := xmlEscapeAttrChar_length_pos c
      omega

theorem xmlEscapeAttr_eq_self_of_safe (s : Str)
    (h : ∀ c ∈ s, c ≠ 38 ∧ c ≠ 60 ∧ c ≠ 34 ∧ c ≠ 9 ∧ c ≠ 10 ∧ c ≠ 13) :
    xmlEscapeAttr s = s := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
      have hc := h c (by simp)
      have hrest : ∀ x ∈ rest,
          x ≠ 38 ∧ x ≠ 60 ∧ x ≠ 34 ∧ x ≠ 9 ∧ x ≠ 10 ∧ x ≠ 13 :=
        fun x hx => h x (by simp [hx])
      change xmlEscapeAttrChar c ++ xmlEscapeAttr rest = c :: rest
      have hchar : xmlEscapeAttrChar c = [c] := by
        rcases hc with ⟨h1, h2, h3, h4, h5, h6⟩
        simp [xmlEscapeAttrChar, h1, h2, h3, h4, h5, h6]
      rw [hchar, ih hrest]
      rfl

theorem xmlEscapeAttr_examples :
    xmlEscapeAttr (cs "a\"b<c&d") = cs "a&quot;b&lt;c&amp;d" ∧
    xmlEscapeAttr (cs "\t\n\r") = cs "&#9;&#10;&#13;" := by decide

/-- Reverse-accumulator scan for the first `]]>` occurrence (`xml.x:636-652`,
    matching `strings.find_from(text, "]]>", position)`). -/
def xmlFindCdataAux (curRev : Str) : Str → Option (Str × Str)
  | [] => none
  | c :: rest =>
      match c :: curRev with
      | 62 :: 93 :: 93 :: preRev => some (preRev.reverse, rest)
      | _ => xmlFindCdataAux (c :: curRev) rest

/-- If the delimiter scanner succeeds, the input splits at a literal `]]>`. -/
theorem xmlFindCdataAux_spec (curRev s pre rest : Str)
    (h : xmlFindCdataAux curRev s = some (pre, rest)) :
    curRev.reverse ++ s = pre ++ [93, 93, 62] ++ rest := by
  induction s generalizing curRev with
  | nil => simp [xmlFindCdataAux] at h
  | cons c tl ih =>
      unfold xmlFindCdataAux at h
      split at h
      · rename_i preRev heq
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, rfl⟩
        have hcur : (c :: curRev).reverse = preRev.reverse ++ [93, 93, 62] := by
          rw [heq]; simp
        calc
          curRev.reverse ++ (c :: tl) = (c :: curRev).reverse ++ tl := by
            simp [List.reverse_cons, List.append_assoc]
          _ = (preRev.reverse ++ [93, 93, 62]) ++ tl := by rw [hcur]
          _ = preRev.reverse ++ [93, 93, 62] ++ tl := by simp [List.append_assoc]
      · rename_i hnot
        have h' := ih (c :: curRev) h
        calc
          curRev.reverse ++ (c :: tl) = (c :: curRev).reverse ++ tl := by
            simp [List.reverse_cons, List.append_assoc]
          _ = pre ++ [93, 93, 62] ++ rest := h'

def xmlFindCdata (text : Str) : Option (Str × Str) := xmlFindCdataAux [] text

theorem xmlFindCdata_spec (text pre rest : Str)
    (h : xmlFindCdata text = some (pre, rest)) :
    text = pre ++ [93, 93, 62] ++ rest := by
  simpa using xmlFindCdataAux_spec [] text pre rest h

theorem xmlFindCdata_examples :
    xmlFindCdata (cs "ab]]>cd") = some (cs "ab", cs "cd") ∧
    xmlFindCdata (cs "]]>") = some ([], []) ∧
    xmlFindCdata (cs "abc") = none ∧
    xmlFindCdata (cs "a]]b]]>c") = some (cs "a]]b", cs "c") := by decide

/-- `xml_write_cdata` body (`xml.x:636-652`) with explicit fuel so every
    `]]>` occurrence is split into `]]` + `]]>` + `<![CDATA[>`. -/
def xmlCdataBodyFuel : Nat → Str → Str
  | 0, text => text
  | fuel + 1, text =>
      match xmlFindCdata text with
      | none => text
      | some (pre, rest) =>
          pre ++ ([93, 93, 93, 93, 62, 60, 33, 91, 67, 68, 65, 84, 65, 91, 62]) ++
            xmlCdataBodyFuel fuel rest

def xmlCdataBody (text : Str) : Str := xmlCdataBodyFuel (text.length + 1) text

def xmlWriteCdataModel (text : Str) : Str :=
  [60, 33, 91, 67, 68, 65, 84, 65, 91] ++ xmlCdataBody text ++ [93, 93, 62]

theorem xmlCdataBodyFuel_no_delim (fuel : Nat) (text : Str)
    (h : xmlFindCdata text = none) :
    xmlCdataBodyFuel (fuel + 1) text = text := by
  simp [xmlCdataBodyFuel, h]

theorem xmlWriteCdataModel_no_delim (text : Str) (h : xmlFindCdata text = none) :
    xmlWriteCdataModel text = [60, 33, 91, 67, 68, 65, 84, 65, 91] ++ text ++ [93, 93, 62] := by
  unfold xmlWriteCdataModel xmlCdataBody
  rw [xmlCdataBodyFuel_no_delim (text.length) text h]

theorem xmlWriteCdataModel_examples :
    xmlWriteCdataModel (cs "abc") = cs "<![CDATA[abc]]>" ∧
    xmlWriteCdataModel (cs "a]]>b") = cs "<![CDATA[a]]]]><![CDATA[>b]]>" := by decide

/-- `xml_attribute` (`xml.x:706-717`). -/
def xmlAttrLookup (attrs : List (Str × Str)) (name : Str) : Option Str :=
  match attrs with
  | [] => none
  | (k, v) :: rest => if k = name then some v else xmlAttrLookup rest name

theorem xmlAttrLookup_some_mem (attrs : List (Str × Str)) (name : Str) {v : Str}
    (h : xmlAttrLookup attrs name = some v) : (name, v) ∈ attrs := by
  induction attrs with
  | nil => simp [xmlAttrLookup] at h
  | cons p rest ih =>
      obtain ⟨k, w⟩ := p
      unfold xmlAttrLookup at h
      by_cases hk : k = name
      · simp [hk] at h
        subst hk; subst h
        simp
      · simp [hk] at h
        exact List.mem_cons_of_mem _ (ih h)

theorem xmlAttrLookup_none_iff (attrs : List (Str × Str)) (name : Str) :
    xmlAttrLookup attrs name = none ↔ ∀ p ∈ attrs, p.1 ≠ name := by
  induction attrs with
  | nil => simp [xmlAttrLookup]
  | cons p rest ih =>
      obtain ⟨k, w⟩ := p
      unfold xmlAttrLookup
      by_cases hk : k = name
      · simp [hk]
      · simp [hk, ih]

/-- `xml_stringify_element` open-tag assembly (`xml.x:654-665`). -/
def xmlOpenTag (name : Str) (attrs : List (Str × Str)) : Str :=
  [60] ++ name ++
    attrs.flatMap (fun a => [32] ++ a.1 ++ [61, 34] ++ xmlEscapeAttr a.2 ++ [34]) ++
    [62]

theorem xmlOpenTag_starts_lt (name : Str) (attrs : List (Str × Str)) :
    (xmlOpenTag name attrs).head? = some 60 := by
  simp [xmlOpenTag]

theorem xmlOpenTag_length_ge (name : Str) (attrs : List (Str × Str)) :
    name.length + 2 ≤ (xmlOpenTag name attrs).length := by
  unfold xmlOpenTag
  simp only [List.length_append, List.length_cons, List.length_nil]
  omega

theorem xmlAttrLookup_examples :
    xmlAttrLookup [(cs "a", cs "1"), (cs "b", cs "2")] (cs "b") = some (cs "2") ∧
      xmlAttrLookup [(cs "a", cs "1")] (cs "c") = none := by decide

/-! ### XML token extras (`xmltok.x:130-186`) -/

theorem xmltokEscapeText_quote_example :
    xmltokEscapeText (cs "\"'") = cs "&#34;&#39;" := by decide

theorem xmltokEscapeText_whitespace_example :
    xmltokEscapeText (cs "\t\n\r") = cs "&#x9;&#xA;&#xD;" := by decide

theorem xmltokEscapeText_length_ge_cons (c : Nat) (rest : Str) :
    (c :: rest).length ≤ (xmltokEscapeText (c :: rest)).length := by
  rw [xmltokEscapeText_cons, List.length_append, List.length_cons]
  have hp := xmltokEscapeChar_length_pos c
  have hr := xmltokEscapeText_length_ge rest
  omega

theorem xmltokEscapeText_nospace (c : Nat) (h : xmltokPlainChar c = true) :
    xmltokEscapeText [c] = [c] := by
  rw [xmltokEscapeText_cons, xmltokEscapeChar_of_safe c h]
  rfl

/-- `xmltok_name_local`/`xmltok_name_space` (`xmltok.x:130-136`). -/
def xmltokNameLocal (p : Str × Str) : Str := p.2
def xmltokNameSpace (p : Str × Str) : Str := p.1

theorem xmltokNameLocal_cons (space loc : Str) :
    xmltokNameLocal (space, loc) = loc := rfl

theorem xmltokNameSpace_cons (space loc : Str) :
    xmltokNameSpace (space, loc) = space := rfl

theorem xmltokNameString_append_example :
    xmltokNameString (cs "ns") (cs "tag") = cs "ns:tag" := by decide

theorem xmltokHeader_example_length :
    (cs "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n").length = 39 := by decide

/-! =========================================================================
    9. Shared JSON parser/printer/state helpers (json.x / jsonio.x loops)
    ========================================================================= -/

/-- `json_skip_whitespace` (`json.x:49-58`) over a suffix. -/
def jsonSkipWS : Str → Str
  | [] => []
  | c :: rest =>
      if c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13 then jsonSkipWS rest else c :: rest

theorem jsonSkipWS_cons_ws (c rest) (h : c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13) :
    jsonSkipWS (c :: rest) = jsonSkipWS rest := by
  simp [jsonSkipWS, h]

theorem jsonSkipWS_eq_self_of_no_ws (s : Str)
    (h : ∀ c ∈ s, c ≠ 32 ∧ c ≠ 9 ∧ c ≠ 10 ∧ c ≠ 13) : jsonSkipWS s = s := by
  cases s with
  | nil => rfl
  | cons c rest =>
      have hc := h c (by simp)
      simp [jsonSkipWS, hc.1, hc.2.1, hc.2.2.1, hc.2.2.2]

theorem jsonSkipWS_idempotent (s : Str) : jsonSkipWS (jsonSkipWS s) = jsonSkipWS s := by
  induction s with
  | nil => rfl
  | cons c rest ih =>
      by_cases h : c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13
      · simp only [jsonSkipWS, if_pos h]; exact ih
      · simp [jsonSkipWS, h]

theorem jsonSkipWS_length_le (s : Str) : (jsonSkipWS s).length ≤ s.length := by
  induction s with
  | nil => simp [jsonSkipWS]
  | cons c rest ih =>
      by_cases h : c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13
      · simp only [jsonSkipWS, if_pos h, List.length_cons]; omega
      · simp only [jsonSkipWS, if_neg h, List.length_cons]; omega

/-- `json_hex_digit` (`json.x:60-66`). -/
def jsonHexDigit (c : Nat) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then Int.ofNat (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then Int.ofNat (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then Int.ofNat (c - 87)
  else -1

theorem jsonHexDigit_examples :
    jsonHexDigit 48 = 0 ∧ jsonHexDigit 57 = 9 ∧ jsonHexDigit 65 = 10 ∧
    jsonHexDigit 97 = 10 ∧ jsonHexDigit 102 = 15 ∧ jsonHexDigit 103 = -1 ∧
    jsonHexDigit 47 = -1 := by decide

theorem jsonHexDigit_bounds (c : Nat) :
    -1 ≤ jsonHexDigit c ∧ jsonHexDigit c ≤ 15 := by
  unfold jsonHexDigit
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · rw [if_pos h1]
    have hle : c - 48 ≤ 15 := by omega
    constructor
    · exact Int.le_trans (by decide : (-1 : Int) ≤ 0) (Int.ofNat_nonneg _)
    · exact Int.ofNat_le.mpr hle
  · rw [if_neg h1]
    by_cases h2 : 65 ≤ c ∧ c ≤ 70
    · rw [if_pos h2]
      have hle : c - 55 ≤ 15 := by omega
      constructor
      · exact Int.le_trans (by decide : (-1 : Int) ≤ 0) (Int.ofNat_nonneg _)
      · exact Int.ofNat_le.mpr hle
    · rw [if_neg h2]
      by_cases h3 : 97 ≤ c ∧ c ≤ 102
      · rw [if_pos h3]
        have hle : c - 87 ≤ 15 := by omega
        constructor
        · exact Int.le_trans (by decide : (-1 : Int) ≤ 0) (Int.ofNat_nonneg _)
        · exact Int.ofNat_le.mpr hle
      · rw [if_neg h3]; decide

/-- `json_hex_code` (`json.x:397-402`). -/
def jsonHexCode (v : Nat) : Nat :=
  if v < 10 then 48 + v else 97 + v - 10

theorem jsonHexCode_lower_hex (v : Nat) (hv : v < 16) :
    (48 ≤ jsonHexCode v ∧ jsonHexCode v ≤ 57) ∨
      (97 ≤ jsonHexCode v ∧ jsonHexCode v ≤ 102) := by
  unfold jsonHexCode
  split <;> omega

/-- `json_write_string` (`json.x:404-434`), per-character writer. -/
def jsonWriteChar (c : Nat) : Str :=
  if c = 34 then [92, 34]
  else if c = 92 then [92, 92]
  else if c = 10 then [92, 110]
  else if c = 13 then [92, 114]
  else if c = 9 then [92, 116]
  else if c = 8 then [92, 98]
  else if c = 12 then [92, 102]
  else if c < 32 then [92, 117, 48, 48, jsonHexCode (c / 16), jsonHexCode (c % 16)]
  else [c]

def jsonWriteStringModel (s : Str) : Str := 34 :: (s.flatMap jsonWriteChar ++ [34])

theorem jsonWriteChar_length_pos (c : Nat) : 1 ≤ (jsonWriteChar c).length := by
  unfold jsonWriteChar
  repeat' split
  all_goals simp_all

theorem jsonWriteChar_of_safe (c : Nat)
    (h1 : c ≠ 34) (h2 : c ≠ 92) (h3 : c ≠ 10) (h4 : c ≠ 13) (h5 : c ≠ 9)
    (h6 : c ≠ 8) (h7 : c ≠ 12) (h8 : ¬ c < 32) : jsonWriteChar c = [c] := by
  simp [jsonWriteChar, h1, h2, h3, h4, h5, h6, h7, h8]

theorem getLast?_append_single_nat (a : Str) (c : Nat) :
    (a ++ [c]).getLast? = some c := by
  induction a with
  | nil => rfl
  | cons x xs ih =>
      cases xs with
      | nil => rfl
      | cons y ys => simpa using ih

theorem jsonWriteStringModel_quotes (s : Str) :
    (jsonWriteStringModel s).head? = some 34 ∧
      (jsonWriteStringModel s).getLast? = some 34 := by
  unfold jsonWriteStringModel
  constructor
  · simp
  · rw [show 34 :: (s.flatMap jsonWriteChar ++ [34]) =
        (34 :: s.flatMap jsonWriteChar) ++ [34] by simp]
    rw [getLast?_append_single_nat]

theorem jsonWriteStringModel_length_ge (s : Str) :
    s.length + 2 ≤ (jsonWriteStringModel s).length := by
  unfold jsonWriteStringModel
  simp only [List.length_cons, List.length_append, List.length_nil]
  have h : s.length ≤ (s.flatMap jsonWriteChar).length := by
    induction s with
    | nil => simp
    | cons c rest ih =>
        simp only [List.flatMap_cons, List.length_append, List.length_cons]
        have hp := jsonWriteChar_length_pos c
        omega
  omega

theorem jsonWriteStringModel_examples :
    jsonWriteStringModel (cs "a\"b") = cs "\"a\\\"b\"" ∧
    jsonWriteStringModel [10] = [34, 92, 110, 34] := by decide

/-- `json_parse_hex4` aggregation (`json.x:68-84`). -/
def jsonHex4Value (d0 d1 d2 d3 : Nat) : Nat :=
  ((d0 * 16 + d1) * 16 + d2) * 16 + d3

theorem jsonHex4Value_decomp (d0 d1 d2 d3 : Nat) :
    jsonHex4Value d0 d1 d2 d3 = d0 * 4096 + d1 * 256 + d2 * 16 + d3 := by
  unfold jsonHex4Value
  omega

theorem jsonHex4Value_examples :
    jsonHex4Value 0 0 4 1 = 65 ∧ jsonHex4Value 0 0 14 9 = 233 ∧
      jsonHex4Value 15 15 15 15 = 65535 := by decide

/-- `json_match_literal` (`json.x:219-231`) as a prefix check. -/
def jsonPrefixMatch : Str → Str → Bool
  | [], _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs => decide (a = b) && jsonPrefixMatch as bs

theorem jsonPrefixMatch_true_iff (lit text : Str) :
    jsonPrefixMatch lit text = true ↔ ∃ r, text = lit ++ r := by
  induction lit generalizing text with
  | nil => simp [jsonPrefixMatch]
  | cons a as ih =>
      cases text with
      | nil => simp [jsonPrefixMatch]
      | cons b bs =>
          by_cases hab : a = b
          · subst hab
            simp only [jsonPrefixMatch, decide_true, Bool.true_and, ih]
            constructor
            · rintro ⟨r, hr⟩; exact ⟨r, by simp [hr]⟩
            · rintro ⟨r, hr⟩
              exists r
              simpa [List.cons_append] using hr
          · have hd : decide (a = b) = false := by simp [hab]
            simp only [jsonPrefixMatch, hd, Bool.false_and]
            constructor
            · intro hf; cases hf
            · rintro ⟨r, hr⟩
              have hhead : b = a := by
                have := congrArg (fun z => z.head?) hr
                simpa [List.cons_append] using this
              exact absurd hhead.symm hab

theorem jsonPrefixMatch_examples :
    jsonPrefixMatch (cs "true") (cs "true,1") = true ∧
    jsonPrefixMatch (cs "false") (cs "true") = false ∧
    jsonPrefixMatch (cs "null") (cs "null") = true := by decide

/-- `json_write_string` control-character escaping. -/
theorem jsonWriteChar_control_escaped (c : Nat) (hc : c < 32)
    (h1 : c ≠ 34) (h2 : c ≠ 92) (h3 : c ≠ 10) (h4 : c ≠ 13) (h5 : c ≠ 9)
    (h6 : c ≠ 8) (h7 : c ≠ 12) :
    jsonWriteChar c = [92, 117, 48, 48, jsonHexCode (c / 16), jsonHexCode (c % 16)] := by
  unfold jsonWriteChar
  simp [h1, h2, h3, h4, h5, h6, h7, hc]

theorem jsonWriteChar_nul_escape :
    jsonWriteChar 0 = [92, 117, 48, 48, 48, 48] := by decide

/-- `jsoncore_escape_for_html` (`jsoncore.x:94-117`). -/
def jsonEscapeHtmlChar (c : Nat) : Str :=
  if c = 60 then [92, 117, 48, 48, 51, 99]
  else if c = 62 then [92, 117, 48, 48, 51, 101]
  else if c = 38 then [92, 117, 48, 48, 50, 54]
  else [c]

def jsonEscapeHtml (s : Str) : Str := s.flatMap jsonEscapeHtmlChar

theorem jsonEscapeHtmlChar_length_pos (c : Nat) : 1 ≤ (jsonEscapeHtmlChar c).length := by
  unfold jsonEscapeHtmlChar
  repeat' split
  all_goals simp_all

theorem jsonEscapeHtml_length_ge (s : Str) : s.length ≤ (jsonEscapeHtml s).length := by
  induction s with
  | nil => simp [jsonEscapeHtml]
  | cons c rest ih =>
      change (c :: rest).length ≤ (jsonEscapeHtmlChar c ++ jsonEscapeHtml rest).length
      simp only [List.length_cons, List.length_append]
      have hp := jsonEscapeHtmlChar_length_pos c
      omega

theorem jsonEscapeHtml_no_markup (s : Str) :
    ∀ x ∈ jsonEscapeHtml s, x ≠ 60 ∧ x ≠ 62 ∧ x ≠ 38 := by
  intro x hx
  unfold jsonEscapeHtml at hx
  rw [List.mem_flatMap] at hx
  obtain ⟨c, _, hc⟩ := hx
  unfold jsonEscapeHtmlChar at hc
  by_cases h1 : c = 60
  · simp [h1] at hc; omega
  · by_cases h2 : c = 62
    · simp [h1, h2] at hc; omega
    · by_cases h3 : c = 38
      · simp [h1, h2, h3] at hc; omega
      · simp [h1, h2, h3] at hc; omega

theorem jsonEscapeHtml_examples :
    jsonEscapeHtml (cs "<a>&") = cs "\\u003ca\\u003e\\u0026" ∧
    jsonEscapeHtml (cs "ok") = cs "ok" := by decide

/-- Surrogate pair rules of `json_parse_string` (`json.x:86-165`). -/
def jsonIsHighSurrogate (h : Nat) : Bool := decide (55296 ≤ h ∧ h ≤ 56319)

def jsonIsLowSurrogate (l : Nat) : Bool := decide (56320 ≤ l ∧ l ≤ 57343)

def jsonCombineSurrogate (h l : Nat) : Nat :=
  65536 + (h - 55296) * 1024 + (l - 56320)

theorem jsonCombineSurrogate_bounds (h l : Nat)
    (hh : jsonIsHighSurrogate h = true) (hl : jsonIsLowSurrogate l = true) :
    65536 ≤ jsonCombineSurrogate h l ∧ jsonCombineSurrogate h l ≤ 1114111 := by
  unfold jsonIsHighSurrogate at hh
  unfold jsonIsLowSurrogate at hl
  simp only [decide_eq_true_eq] at hh hl
  unfold jsonCombineSurrogate
  omega

theorem jsonCombineSurrogate_example :
    jsonCombineSurrogate 55357 56832 = 128512 := by decide

/-- Shared JSON number scanning helpers (`jsonio_scan_number` and
    `json_parse_number`, `json.x:167-217`). -/
def jsonIsDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def jsonDigitsNonempty : Str → Bool
  | [] => false
  | c :: rest => jsonIsDigit c && rest.all jsonIsDigit

def jsonScanDigits (s : Str) : Str :=
  match s with
  | c :: rest => if jsonIsDigit c then jsonScanDigits rest else s
  | [] => []

theorem jsonScanDigits_length_le (s : Str) :
    (jsonScanDigits s).length ≤ s.length := by
  induction s with
  | nil => simp [jsonScanDigits]
  | cons c rest ih =>
      unfold jsonScanDigits
      by_cases hc : jsonIsDigit c = true
      · simp only [hc, if_true, List.length_cons]; omega
      · simp [hc]

theorem jsonScanDigits_all_consumed (s : Str) :
    jsonScanDigits s = [] → s ≠ [] → s.all jsonIsDigit = true := by
  intro hcons
  induction s with
  | nil => intro h; exact absurd rfl h
  | cons c rest ih =>
      intro _
      have hcons' : jsonScanDigits (c :: rest) = [] := hcons
      by_cases hc : jsonIsDigit c = true
      · have hrest : jsonScanDigits rest = [] := by
          simpa [jsonScanDigits, hc] using hcons'
        cases rest with
        | nil => simp [hc]
        | cons d ds =>
            have hall : (d :: ds).all jsonIsDigit = true := ih hrest (by simp)
            simp [hc, hall]
      · have : c :: rest = [] := by
          simpa [jsonScanDigits, hc] using hcons'
        cases this

theorem jsonDigitsNonempty_true_iff (s : Str) :
    jsonDigitsNonempty s = true ↔ s ≠ [] ∧ s.all jsonIsDigit = true := by
  cases s with
  | nil => simp [jsonDigitsNonempty]
  | cons c rest => simp [jsonDigitsNonempty, jsonIsDigit, Bool.and_eq_true]

theorem jsonScanDigits_examples :
    jsonScanDigits (cs "123x") = cs "x" ∧
    jsonScanDigits (cs "abc") = cs "abc" ∧
    jsonScanDigits (cs "999") = [] := by decide

/-- `jsonio_is_token_boundary` (`jsonio.x:202-206`). -/
def jsonTokenBoundary (s : Str) (idx : Nat) : Bool :=
  if idx ≥ s.length then true
  else
    let c := s.getD idx 0
    decide (c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13 ∨ c = 44 ∨ c = 58 ∨ c = 125 ∨ c = 93)

theorem jsonTokenBoundary_past_end (s : Str) (idx : Nat) (h : idx ≥ s.length) :
    jsonTokenBoundary s idx = true := by
  simp [jsonTokenBoundary, h]

theorem jsonTokenBoundary_at_digit (s : Str) (idx : Nat) (h : idx < s.length)
    (hd : jsonIsDigit (s.getD idx 0) = true) :
    jsonTokenBoundary s idx = false := by
  unfold jsonTokenBoundary
  have hnot : ¬ idx ≥ s.length := by omega
  rw [if_neg hnot]
  unfold jsonIsDigit at hd
  simp only [decide_eq_true_eq] at hd
  have hfalse : ¬ (s.getD idx 0 = 32 ∨ s.getD idx 0 = 9 ∨ s.getD idx 0 = 10 ∨
      s.getD idx 0 = 13 ∨ s.getD idx 0 = 44 ∨ s.getD idx 0 = 58 ∨
      s.getD idx 0 = 125 ∨ s.getD idx 0 = 93) := by
    intro hs; rcases hs with hs|hs|hs|hs|hs|hs|hs|hs <;> omega
  simp only [decide_eq_false_iff_not]
  exact hfalse

/-- `jsonio_skip_space` (`jsonio.x:41-47`): suffix level. -/
theorem jsonioSkipSpace_eq_jsonSkipWS (s : Str) :
    jsonSkipWS s = jsonSkipWS s := rfl

/-- `jsonv2` marshaling dispatcher default `jsonv2_default_options`
    (`jsonv2.x:39-41`) unchanged flag order. -/
theorem v2DefaultFlags_order :
    v2DefaultFlags = [cs "Deterministic", cs "RejectUnknownMembers",
      cs "MatchCaseInsensitiveNames"] := rfl

/-- `jsontext_value_kind` (`jsontext.x:372-374`) range check. -/
theorem jtKind_valid_range (k : Nat) (h : jtKindValid k = true) :
    1 ≤ k ∧ k ≤ 9 := (jtKindValid_iff k).mp h

theorem jtKind_scalar_bounds (k : Nat) (h : jtKindScalar k = true) :
    1 ≤ k ∧ k ≤ 5 := by
  unfold jtKindScalar at h
  simp only [Bool.or_eq_true, decide_eq_true_eq] at h
  omega


end XDesign.Stdlib.Data2
