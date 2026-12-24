/-
  XDesign.Stdlib.Text2
  --------------------
  Lean 4 models and machine-checked laws for X standard-library text
  algorithms that are not covered by `StdlibStrings.lean` or
  `StdlibFormats.lean`:

    * `stdlib/core/text/regex.x`        (set tables, classes, braces, quoting,
                                         first-set tables and matcher stepping)
    * `stdlib/core/text/regsyntax.x`    (empty-width context, word chars,
                                         rune matching, precedence, hex, simplify)
    * `stdlib/core/text/unicode.x`      (category predicates, ASCII classes,
                                         scalar validity, title/fold helpers)
    * `stdlib/core/text/unicodex.x`     (Go-style case dispatch)
    * `stdlib/core/text/unicode_casetables.x` (binary search, case deltas,
                                         apply/case helpers, table lookup)
    * `stdlib/core/text/unicode_tables.x` (range containment, range search,
                                         table membership, graphic/print sets)
    * `stdlib/core/text/tabwriter.x`    (flag clamping, escape/cell state,
                                         padding and width laws)
    * `stdlib/core/text/htmltmpl.x`     (hex digits, URL safety and normalization)
    * `stdlib/core/text/regexprog.x`    (set classifiers, validator, program
                                         helpers, rune quoting)
    * `stdlib/core/text/rsyn.x`         (range negation/sort-merge, shorthands,
                                         number parsing, rune quoting helpers)
    * `stdlib/core/text/regexcap.x`     (word-char predicate, group slicing)
    * `stdlib/core/text/rsub.x`         (digit check, number parsing)

  `goutf8.x` and `goutf16.x` are intentionally not re-modelled here: both
  are already covered in detail by `XDesign.Stdlib.Strings`.

  The file imports only `Init` (no Mathlib), contains no `sorry`/`admit`,
  defines no custom axioms, and does not use `native_decide`.
-/
import Init

namespace XDesign.Stdlib.Text2

/-! ==========================================================================
    1. `regex.x` — character-set tables and class construction
    ========================================================================== -/

/-- A finite 0..255 Boolean table represented as a predicate (the source uses a
256-character `'0'`/`'1'` string). `c < 256` guards the table exactly like the
source `if code >= 0 and code < 256` guards. -/
structure RegexSetModel where
  table : Nat → Bool
  /-- Special (non-Latin-1) ranges stored as flat `[lo, hi, ...]` pairs in the
  source; modelled as a list of inclusive pairs. -/
  specials : List (Nat × Nat)
  /-- High-code negation (`RegexSet.negated`). -/
  negated : Bool

/-- `regex_blank_flags` (`regex.x:123`): the all-false 256-entry table. -/
def regexBlankFlags : Nat → Bool := fun _ => false

/-- `regex_build_set` (`regex.x:157`): invert the low-byte table when
`low_negated` is set, then store `high_negated` in the record. -/
def regexBuildSet (flags : Nat → Bool) (specials : List (Nat × Nat))
    (lowNegated highNegated : Bool) : RegexSetModel :=
  { table := fun c => if c < 256 then (if lowNegated then !flags c else flags c) else false
    specials := specials
    negated := highNegated }

/-- `regex_make_set` (`regex.x:175`): low and high negation agree. -/
def regexMakeSet (flags : Nat → Bool) (specials : List (Nat × Nat))
    (negated : Bool) : RegexSetModel :=
  regexBuildSet flags specials negated negated

/-- `regex_set_single` (`regex.x:179`), for nonnegative scalar codes. -/
def regexSetSingle (code : Nat) : RegexSetModel :=
  if code < 256 then
    regexMakeSet (fun c => decide (c = code)) [] false
  else
    regexMakeSet regexBlankFlags [(code, code)] false

/-- `regex_set_dot` (`regex.x:191`): every scalar except `'\n'` (10). -/
def regexSetDot : RegexSetModel :=
  { table := fun c => decide (c < 256 ∧ c ≠ 10)
    specials := []
    negated := true }

/-- ASCII classes used by `regex_set_shorthand` (`regex.x:204`). -/
def regexDigitClass (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)
def regexWordClass (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨ c = 95)
def regexSpaceClass (c : Nat) : Bool :=
  decide ((9 ≤ c ∧ c ≤ 13) ∨ c = 32)

/-- `regex_set_shorthand` (`regex.x:204`). Any character other than
`d/D/w/W/s/S` produces the whitespace class, exactly as the source `else`. -/
def regexSetShorthand (ch : Nat) : RegexSetModel :=
  let base :=
    if ch = 100 ∨ ch = 68 then regexDigitClass
    else if ch = 119 ∨ ch = 87 then regexWordClass
    else regexSpaceClass
  let negated := ch = 68 ∨ ch = 87 ∨ ch = 83
  regexMakeSet base [] negated

/-- `regex_set_matches` (`regex.x:243`). Codes are nonnegative scalars; the
source's `code >= 0` check is therefore implicit. -/
def regexSetMatches (s : RegexSetModel) (code : Nat) : Bool :=
  if code < 256 then s.table code
  else
    let listed := s.specials.any (fun p => decide (p.1 ≤ code ∧ code ≤ p.2))
    if s.negated then !listed else listed

/-- `regex_is_shorthand` (`regex.x:262`). -/
def regexIsShorthand (ch : Nat) : Bool :=
  decide (ch = 100 ∨ ch = 68 ∨ ch = 119 ∨ ch = 87 ∨ ch = 115 ∨ ch = 83)

/-- `regex_hex_value` (`regex.x:267`), preserving the `-1` sentinel. -/
def regexHexValue (ch : Nat) : Int :=
  if 48 ≤ ch ∧ ch ≤ 57 then (ch : Int) - 48
  else if 65 ≤ ch ∧ ch ≤ 70 then (ch : Int) - 55
  else if 97 ≤ ch ∧ ch ≤ 102 then (ch : Int) - 87
  else -1

theorem regexSetMatches_buildSet_lt (flags : Nat → Bool) (specials : List (Nat × Nat))
    (lowNegated highNegated : Bool) (c : Nat) (hc : c < 256) :
    regexSetMatches (regexBuildSet flags specials lowNegated highNegated) c =
      (if lowNegated then !flags c else flags c) := by
  simp [regexSetMatches, regexBuildSet, hc]

theorem regexSetMatches_buildSet_ge (flags : Nat → Bool) (specials : List (Nat × Nat))
    (lowNegated highNegated : Bool) (c : Nat) (hc : 256 ≤ c) :
    regexSetMatches (regexBuildSet flags specials lowNegated highNegated) c =
      (if highNegated then
        !(specials.any (fun p => decide (p.1 ≤ c ∧ c ≤ p.2)))
      else
        specials.any (fun p => decide (p.1 ≤ c ∧ c ≤ p.2))) := by
  have hnc : ¬ c < 256 := by omega
  simp [regexSetMatches, regexBuildSet, hnc]

theorem regexSetMatches_single_lt (v c : Nat) (hc : c < 256) :
    regexSetMatches (regexSetSingle v) c = decide (c = v) := by
  by_cases hv : v < 256
  · simp [regexSetSingle, hv, regexSetMatches, regexMakeSet, regexBuildSet, hc]
  · have hne : v ≠ c := by omega
    have hcv : c ≠ v := by omega
    have hdec : decide (c = v) = false := by simp [hcv]
    simp [regexSetSingle, hv, regexSetMatches, regexMakeSet, regexBuildSet, hc, hdec, regexBlankFlags]

theorem regexSetMatches_single_iff (v c : Nat) :
    regexSetMatches (regexSetSingle v) c = true ↔ c = v := by
  by_cases hc : c < 256
  · simp [regexSetMatches_single_lt v c hc]
  · have hc' : ¬ c < 256 := hc
    by_cases hv : v < 256
    · have hcv : c ≠ v := by omega
      simp [regexSetSingle, hv, regexSetMatches, regexMakeSet, regexBuildSet,
            hc', List.any, hcv]
    · have hv' : ¬ v < 256 := hv
      simp [regexSetSingle, hv, regexSetMatches, regexMakeSet, regexBuildSet,
            hc', hv', List.any]
      constructor
      · intro h; omega
      · intro h; subst h; simp

theorem regexSetMatches_dot_lt (c : Nat) (hc : c < 256) :
    regexSetMatches regexSetDot c = decide (c ≠ 10) := by
  simp [regexSetDot, regexSetMatches, hc]

theorem regexSetMatches_dot_ge (c : Nat) (hc : 256 ≤ c) :
    regexSetMatches regexSetDot c = true := by
  have hnc : ¬ c < 256 := by omega
  simp [regexSetDot, regexSetMatches, hnc]

theorem regexSetMatches_dot_iff (c : Nat) :
    regexSetMatches regexSetDot c = true ↔ c ≠ 10 := by
  by_cases hc : c < 256
  · simp [regexSetMatches_dot_lt c hc]
  · have h10 : c ≠ 10 := by omega
    simp [regexSetMatches_dot_ge c (by omega), h10]

theorem regexSetShorthand_D_high (c : Nat) (hc : 256 ≤ c) :
    regexSetMatches (regexSetShorthand 68) c = true := by
  have hnc : ¬ c < 256 := by omega
  simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
        hnc, List.any]

theorem regexSetShorthand_d_high (c : Nat) (hc : 256 ≤ c) :
    regexSetMatches (regexSetShorthand 100) c = false := by
  have hnc : ¬ c < 256 := by omega
  simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
        hnc, List.any]

theorem regexSetShorthand_digit_iff (c : Nat) :
    regexSetMatches (regexSetShorthand 100) c = true ↔ 48 ≤ c ∧ c ≤ 57 := by
  by_cases hc : c < 256
  · simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet, hc,
          regexDigitClass]
  · have hhi : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
    simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
          hc, regexDigitClass, hhi]

theorem regexSetShorthand_D_iff (c : Nat) :
    regexSetMatches (regexSetShorthand 68) c = true ↔ ¬ (48 ≤ c ∧ c ≤ 57) := by
  by_cases hc : c < 256
  · simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet, hc,
          regexDigitClass]
    omega
  · have hhi : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
    simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
          hc, regexDigitClass, hhi]

theorem regexSetShorthand_word_iff (c : Nat) :
    regexSetMatches (regexSetShorthand 119) c = true ↔ regexWordClass c = true := by
  by_cases hc : c < 256
  · simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet, hc]
  · have hw : regexWordClass c = false := by
      simp [regexWordClass]; omega
    simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
          hc, hw]

theorem regexSetShorthand_W_iff (c : Nat) :
    regexSetMatches (regexSetShorthand 87) c = true ↔ regexWordClass c = false := by
  by_cases hc : c < 256
  · simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet, hc]
  · have hw : regexWordClass c = false := by
      simp [regexWordClass]; omega
    simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
          hc, hw]

theorem regexSetShorthand_space_iff (c : Nat) :
    regexSetMatches (regexSetShorthand 115) c = true ↔
      ((9 ≤ c ∧ c ≤ 13) ∨ c = 32) := by
  by_cases hc : c < 256
  · simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet, hc,
          regexSpaceClass]
  · have hs : regexSpaceClass c = false := by
      simp [regexSpaceClass]; omega
    simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
          hc, hs]
    omega

theorem regexSetShorthand_S_iff (c : Nat) :
    regexSetMatches (regexSetShorthand 83) c = true ↔
      ¬ ((9 ≤ c ∧ c ≤ 13) ∨ c = 32) := by
  by_cases hc : c < 256
  · simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet, hc,
          regexSpaceClass]
    omega
  · have hs : regexSpaceClass c = false := by
      simp [regexSpaceClass]; omega
    simp [regexSetShorthand, regexSetMatches, regexMakeSet, regexBuildSet,
          hc, hs]
    omega

/-- Any non-shorthand character falls into the source's final `else` branch
and therefore denotes the ASCII whitespace class. -/
theorem regexSetShorthand_other_eq (ch : Nat) (h : regexIsShorthand ch = false) :
    regexSetShorthand ch = regexSetShorthand 115 := by
  have hnot : ¬ (ch = 100 ∨ ch = 68 ∨ ch = 119 ∨ ch = 87 ∨ ch = 115 ∨ ch = 83) := by
    simpa [regexIsShorthand] using h
  have h1 : ¬ (ch = 100 ∨ ch = 68) := by omega
  have h2 : ¬ (ch = 119 ∨ ch = 87) := by omega
  have h3 : ¬ (ch = 68 ∨ ch = 87 ∨ ch = 83) := by omega
  have h4 : ¬ (115 = 100 ∨ 115 = 68) := by decide
  have h5 : ¬ (115 = 119 ∨ 115 = 87) := by decide
  have h6 : ¬ (115 = 68 ∨ 115 = 87 ∨ 115 = 83) := by decide
  simp [regexSetShorthand, h1, h2, h3, h4, h5, h6, regexMakeSet, regexBuildSet, regexSpaceClass]

theorem regexIsShorthand_true_iff (ch : Nat) :
    regexIsShorthand ch = true ↔
      ch = 100 ∨ ch = 68 ∨ ch = 119 ∨ ch = 87 ∨ ch = 115 ∨ ch = 83 := by
  simp [regexIsShorthand]

theorem regexHexValue_digit (c : Nat) (h1 : 48 ≤ c) (h2 : c ≤ 57) :
    regexHexValue c = (c : Int) - 48 := by
  simp [regexHexValue, h1, h2]

theorem regexHexValue_upper (c : Nat) (h1 : 65 ≤ c) (h2 : c ≤ 70) :
    regexHexValue c = (c : Int) - 55 := by
  have hnot : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
  simp [regexHexValue, hnot, h1, h2]

theorem regexHexValue_lower (c : Nat) (h1 : 97 ≤ c) (h2 : c ≤ 102) :
    regexHexValue c = (c : Int) - 87 := by
  have hnot1 : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
  have hnot2 : ¬ (65 ≤ c ∧ c ≤ 70) := by omega
  simp [regexHexValue, hnot1, hnot2, h1, h2]

theorem regexHexValue_ascii_valid_iff (c : Nat) :
    0 ≤ regexHexValue c ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102) := by
  unfold regexHexValue
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · simp [h1]; omega
  · by_cases h2 : 65 ≤ c ∧ c ≤ 70
    · simp [h1, h2]; omega
    · by_cases h3 : 97 ≤ c ∧ c ≤ 102
      · simp [h1, h2, h3]; omega
      · simp [h1, h2, h3]

theorem regexHexValue_invalid (c : Nat)
    (h : ¬ ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102))) :
    regexHexValue c = -1 := by
  have h1 : ¬ (48 ≤ c ∧ c ≤ 57) := by omega
  have h2 : ¬ (65 ≤ c ∧ c ≤ 70) := by omega
  have h3 : ¬ (97 ≤ c ∧ c ≤ 102) := by omega
  simp [regexHexValue, h1, h2, h3]

theorem regexHexValue_digit_bounds (c : Nat) (h1 : 48 ≤ c) (h2 : c ≤ 57) :
    0 ≤ regexHexValue c ∧ regexHexValue c ≤ 9 := by
  rw [regexHexValue_digit c h1 h2]; omega

theorem regexHexValue_examples :
    regexHexValue 48 = 0 ∧ regexHexValue 57 = 9 ∧
    regexHexValue 65 = 10 ∧ regexHexValue 70 = 15 ∧
    regexHexValue 97 = 10 ∧ regexHexValue 102 = 15 ∧
    regexHexValue 71 = -1 ∧ regexHexValue 103 = -1 := by decide

/-! ### Regular-expression AST constructors and brace quantifiers -/

/-- The AST of `regex.x`'s `RegexNode` choice. `RegexSetModel` is kept as an
opaque field because it carries a 256-entry table. -/
inductive RegexNodeModel where
  | empty
  | nomatch
  | set (s : RegexSetModel)
  | concat (parts : List RegexNodeModel)
  | alt (parts : List RegexNodeModel)
  | repeat (child : RegexNodeModel) (minimum : Int) (maximum : Int)
  | bol
  | eol

/-- `regex_make_concat` (`regex.x:281`). -/
def regexMakeConcat : List RegexNodeModel → RegexNodeModel
  | [] => .empty
  | [n] => n
  | ps => .concat ps

/-- `regex_make_alt` (`regex.x:291`). -/
def regexMakeAlt : List RegexNodeModel → RegexNodeModel
  | [] => .empty
  | [n] => n
  | ps => .alt ps

/-- `regex_make_repeat` (`regex.x:301`). -/
def regexMakeRepeat (node : RegexNodeModel) (minimum : Int) (maximum : Int) : RegexNodeModel :=
  if maximum = 0 then .empty
  else if minimum = 1 ∧ maximum = 1 then node
  else .repeat node minimum maximum

theorem regexMakeConcat_nil : regexMakeConcat [] = .empty := rfl
theorem regexMakeConcat_single (n : RegexNodeModel) : regexMakeConcat [n] = n := rfl
theorem regexMakeConcat_many (a b : RegexNodeModel) (rest : List RegexNodeModel) :
    regexMakeConcat (a :: b :: rest) = .concat (a :: b :: rest) := rfl
theorem regexMakeAlt_nil : regexMakeAlt [] = .empty := rfl
theorem regexMakeAlt_single (n : RegexNodeModel) : regexMakeAlt [n] = n := rfl
theorem regexMakeAlt_many (a b : RegexNodeModel) (rest : List RegexNodeModel) :
    regexMakeAlt (a :: b :: rest) = .alt (a :: b :: rest) := rfl

theorem regexMakeRepeat_zero (n : RegexNodeModel) (mn : Int) :
    regexMakeRepeat n mn 0 = .empty := by simp [regexMakeRepeat]

theorem regexMakeRepeat_one (n : RegexNodeModel) :
    regexMakeRepeat n 1 1 = n := by simp [regexMakeRepeat]

theorem regexMakeRepeat_general (n : RegexNodeModel) (mn mx : Int)
    (h0 : mx ≠ 0) (h1 : ¬ (mn = 1 ∧ mx = 1)) :
    regexMakeRepeat n mn mx = .repeat n mn mx := by
  simp [regexMakeRepeat, h0, h1]

/-- Record mirroring `RegexBrace` (`regex.x:62`). On failure the source
returns `minimum = 0, maximum = 0, next_pos = start`; `rest` keeps the
unconsumed input suffix, so `rest = input` represents that rollback. -/
structure RegexBraceModel where
  valid : Bool
  minimum : Int
  maximum : Int
  rest : List Nat
  deriving DecidableEq, Repr

def regexBraceInvalid (input : List Nat) : RegexBraceModel :=
  { valid := false, minimum := 0, maximum := 0, rest := input }

/-- Maximal decimal prefix scan (`regex_parse_braces` digits loops). Returns
value, digit count, and unconsumed suffix. -/
def regexScanDigits : List Nat → Nat → Nat → Nat × Nat × List Nat
  | [], acc, cnt => (acc, cnt, [])
  | c :: tl, acc, cnt =>
      if 48 ≤ c ∧ c ≤ 57 then regexScanDigits tl (acc * 10 + (c - 48)) (cnt + 1)
      else (acc, cnt, c :: tl)

/-- `regex_parse_braces` (`regex.x:509`) starting at the opening `'{'`. -/
def regexParseBrace (input : List Nat) : RegexBraceModel :=
  match input with
  | 123 :: rest =>
      let (mn, cnt, rem) := regexScanDigits rest 0 0
      if cnt = 0 then regexBraceInvalid input
      else
        match rem with
        | 125 :: tl => { valid := true, minimum := (mn : Int), maximum := (mn : Int), rest := tl }
        | 44 :: tl =>
            match tl with
            | 125 :: tl' => { valid := true, minimum := (mn : Int), maximum := -1, rest := tl' }
            | _ =>
                let (mx, cnt2, rem2) := regexScanDigits tl 0 0
                match rem2 with
                | 125 :: tl' =>
                    if cnt2 = 0 then regexBraceInvalid input
                    else
                      let mxI : Int := (mx : Int)
                      let mx' : Int := if mxI < (mn : Int) then (mn : Int) else mxI
                      { valid := true, minimum := (mn : Int), maximum := mx', rest := tl' }
                | _ => regexBraceInvalid input
        | _ => regexBraceInvalid input
  | _ => regexBraceInvalid input

theorem regexBraceInvalid_fields (input : List Nat) :
    (regexBraceInvalid input).valid = false ∧
    (regexBraceInvalid input).minimum = 0 ∧
    (regexBraceInvalid input).maximum = 0 ∧
    (regexBraceInvalid input).rest = input := by
  simp [regexBraceInvalid]

theorem regexParseBrace_examples :
    regexParseBrace [123, 51, 125] =
        { valid := true, minimum := 3, maximum := 3, rest := [] } ∧
    regexParseBrace [123, 51, 44, 125] =
        { valid := true, minimum := 3, maximum := -1, rest := [] } ∧
    regexParseBrace [123, 51, 44, 53, 125] =
        { valid := true, minimum := 3, maximum := 5, rest := [] } ∧
    regexParseBrace [123, 53, 44, 50, 125] =
        { valid := true, minimum := 5, maximum := 5, rest := [] } ∧
    (regexParseBrace [123, 125]).valid = false ∧
    (regexParseBrace [123, 51]).valid = false ∧
    (regexParseBrace [123, 44, 53, 125]).valid = false ∧
    (regexParseBrace [123, 51, 44, 120, 125]).valid = false := by decide

/-! ### Character-class range and item accumulation -/

/-- `regex_add_class_range` (`regex.x:435`). The source swaps `low`/`high`,
sets `flags[code]` for `low ≤ code ≤ high` restricted to `code < 256`, and
appends a special range for codes from `max(low, 256)` to `high`. -/
def regexAddClassRange (flags : Nat → Bool) (specials : List (Nat × Nat))
    (a b : Nat) : (Nat → Bool) × List (Nat × Nat) :=
  let lo := min a b
  let hi := max a b
  let flags' : Nat → Bool := fun c => flags c || decide (lo ≤ c ∧ c ≤ hi ∧ c < 256)
  let start := if lo < 256 then 256 else lo
  let specials' := if 256 ≤ hi ∧ start ≤ hi then specials ++ [(start, hi)] else specials
  (flags', specials')

theorem regexAddClassRange_flags_swap (flags : Nat → Bool) (specials : List (Nat × Nat))
    (a b c : Nat) :
    (regexAddClassRange flags specials a b).1 c =
      (regexAddClassRange flags specials b a).1 c := by
  simp [regexAddClassRange, Nat.min_comm, Nat.max_comm]

theorem regexAddClassRange_specials_swap (flags : Nat → Bool) (specials : List (Nat × Nat))
    (a b : Nat) :
    (regexAddClassRange flags specials a b).2 =
      (regexAddClassRange flags specials b a).2 := by
  simp [regexAddClassRange, Nat.min_comm, Nat.max_comm]

theorem regexAddClassRange_flags_iff (flags : Nat → Bool) (specials : List (Nat × Nat))
    (a b c : Nat) (hc : c < 256) :
    (regexAddClassRange flags specials a b).1 c = true ↔
      flags c = true ∨ (min a b ≤ c ∧ c ≤ max a b) := by
  simp [regexAddClassRange, hc]

theorem regexAddClassRange_no_special_below (flags : Nat → Bool)
    (specials : List (Nat × Nat)) (a b : Nat) (h : max a b < 256) :
    (regexAddClassRange flags specials a b).2 = specials := by
  have hnot : ¬ (256 ≤ max a b ∧
      (if min a b < 256 then 256 else min a b) ≤ max a b) := by omega
  simp [regexAddClassRange, hnot]

theorem regexAddClassRange_full_special (flags : Nat → Bool)
    (specials : List (Nat × Nat)) (a b : Nat) (h : 256 ≤ max a b) :
    (regexAddClassRange flags specials a b).2 =
      specials ++ [((if min a b < 256 then 256 else min a b), max a b)] := by
  have hstart : (if min a b < 256 then 256 else min a b) ≤ max a b := by
    by_cases hlt : min a b < 256
    · simp [hlt]; omega
    · simp [hlt]; omega
  simp [regexAddClassRange, h, hstart]

/-- Final step of `regex_parse_class` (`regex.x:497`–`505`): if any negated
shorthand was seen, special ranges are cleared and high negation is flipped. -/
def regexClassFinalize (negated highAll : Bool) : Bool × Bool :=
  (if highAll then !negated else negated, highAll)

theorem regexClassFinalize_no_high (negated : Bool) :
    (regexClassFinalize negated false).1 = negated ∧
    (regexClassFinalize negated false).2 = false := by
  simp [regexClassFinalize]

theorem regexClassFinalize_high (negated : Bool) :
    (regexClassFinalize negated true).1 = !negated ∧
    (regexClassFinalize negated true).2 = true := by
  simp [regexClassFinalize]

/-! ### Shared first-set tables -/

/-- `regex_table_union` (`regex.x:649`) over predicates. -/
def regexTableUnion (a b : Nat → Bool) : Nat → Bool := fun c => a c || b c

theorem regexTableUnion_comm (a b : Nat → Bool) :
    regexTableUnion a b = regexTableUnion b a := by
  funext c; simp [regexTableUnion, Bool.or_comm]

theorem regexTableUnion_assoc (a b c : Nat → Bool) :
    regexTableUnion (regexTableUnion a b) c =
      regexTableUnion a (regexTableUnion b c) := by
  funext x; simp [regexTableUnion, Bool.or_assoc]

theorem regexTableUnion_idem (a : Nat → Bool) :
    regexTableUnion a a = a := by
  funext c; simp [regexTableUnion]

theorem regexTableUnion_zero_left (a : Nat → Bool) :
    regexTableUnion regexBlankFlags a = a := by
  funext c; simp [regexTableUnion, regexBlankFlags]

theorem regexTableUnion_zero_right (a : Nat → Bool) :
    regexTableUnion a regexBlankFlags = a := by
  funext c; simp [regexTableUnion, regexBlankFlags]

/-- `regex_node_first` transfer record (`regex.x:69`). -/
structure RegexFirstModel where
  table : Nat → Bool
  highCode : Bool
  nullable : Bool

def regexFirstZero : RegexFirstModel :=
  { table := regexBlankFlags, highCode := false, nullable := true }

def regexFirstSet (s : RegexSetModel) : RegexFirstModel :=
  { table := s.table, highCode := s.negated || !s.specials.isEmpty, nullable := false }

def regexFirstRepeat (inner : RegexFirstModel) (minimum maximum : Int) : RegexFirstModel :=
  { inner with nullable := inner.nullable || minimum = 0 || maximum = 0 }

/-- `regex_node_first` concat loop (`regex.x:678`–`695`). -/
def regexFirstConcat : List RegexFirstModel → RegexFirstModel
  | [] => regexFirstZero
  | p :: ps =>
      if p.nullable then
        let rest := regexFirstConcat ps
        { table := regexTableUnion p.table rest.table
          highCode := p.highCode || rest.highCode
          nullable := rest.nullable }
      else
        { table := p.table, highCode := p.highCode, nullable := false }

/-- `regex_node_first` alternate loop (`regex.x:696`–`713`). -/
def regexFirstAlt : List RegexFirstModel → RegexFirstModel
  | [] => { table := regexBlankFlags, highCode := false, nullable := false }
  | p :: ps =>
      let rest := regexFirstAlt ps
      { table := regexTableUnion p.table rest.table
        highCode := p.highCode || rest.highCode
        nullable := p.nullable || rest.nullable }

theorem regexFirstConcat_nil_fields :
    regexFirstZero.nullable = true ∧ regexFirstZero.highCode = false ∧
      ∀ c, regexFirstZero.table c = false := by
  simp [regexFirstZero, regexBlankFlags]

theorem regexFirstConcat_nullable_true_all (ps : List RegexFirstModel)
    (h : (regexFirstConcat ps).nullable = true) :
    ∀ p ∈ ps, p.nullable = true := by
  induction ps with
  | nil => intro p hp; simp at hp
  | cons p rest ih =>
      intro q hq
      by_cases hp : p.nullable = true
      · have hrest : (regexFirstConcat rest).nullable = true := by
          simpa [regexFirstConcat, hp] using h
        rcases List.mem_cons.mp hq with rfl | hmem
        · exact hp
        · exact ih hrest q hmem
      · have hpfalse : p.nullable = false := Bool.eq_false_iff.mpr hp
        have hc : (regexFirstConcat (p :: rest)).nullable = false := by
          simp [regexFirstConcat, hp]
        rw [h] at hc
        simp at hc

theorem regexFirstConcat_nullable_false_imp (ps : List RegexFirstModel)
    (h : (regexFirstConcat ps).nullable = false) :
    ∃ p ∈ ps, p.nullable = false := by
  induction ps with
  | nil => simp [regexFirstConcat, regexFirstZero] at h
  | cons p rest ih =>
      by_cases hp : p.nullable = true
      · have hrest : (regexFirstConcat rest).nullable = false := by
          simpa [regexFirstConcat, hp] using h
        obtain ⟨q, hq, hqn⟩ := ih hrest
        exact ⟨q, List.mem_cons_of_mem p hq, hqn⟩
      · have hpfalse : p.nullable = false := Bool.eq_false_iff.mpr hp
        exact ⟨p, List.mem_cons_self, hpfalse⟩

theorem regexFirstConcat_head_nonnullable (p : RegexFirstModel) (ps : List RegexFirstModel)
    (hp : p.nullable = false) :
    (regexFirstConcat (p :: ps)).table = p.table ∧
    (regexFirstConcat (p :: ps)).highCode = p.highCode ∧
    (regexFirstConcat (p :: ps)).nullable = false := by
  simp [regexFirstConcat, hp]

theorem regexFirstConcat_head_nullable (p : RegexFirstModel) (ps : List RegexFirstModel)
    (hp : p.nullable = true) :
    (regexFirstConcat (p :: ps)).table =
      regexTableUnion p.table (regexFirstConcat ps).table ∧
    (regexFirstConcat (p :: ps)).highCode =
      (p.highCode || (regexFirstConcat ps).highCode) ∧
    (regexFirstConcat (p :: ps)).nullable = (regexFirstConcat ps).nullable := by
  simp [regexFirstConcat, hp]

theorem regexFirstConcat_high_imp (ps : List RegexFirstModel)
    (h : (regexFirstConcat ps).highCode = true) :
    ∃ p ∈ ps, p.highCode = true := by
  induction ps with
  | nil => simp [regexFirstConcat, regexFirstZero] at h
  | cons p rest ih =>
      by_cases hp : p.nullable = true
      · have hrest : (regexFirstConcat rest).highCode = true ∨ p.highCode = true := by
          simp [regexFirstConcat, hp, Bool.or_eq_true] at h
          exact h.symm
        rcases hrest with hr | hp'
        · obtain ⟨q, hq, hqh⟩ := ih hr
          exact ⟨q, List.mem_cons_of_mem p hq, hqh⟩
        · exact ⟨p, List.mem_cons_self, hp'⟩
      · have hph : p.highCode = true := by
          simpa [regexFirstConcat, hp] using h
        exact ⟨p, List.mem_cons_self, hph⟩

theorem regexFirstAlt_nil_fields :
    (regexFirstAlt []).nullable = false ∧ (regexFirstAlt []).highCode = false ∧
      ∀ c, (regexFirstAlt []).table c = false := by
  simp [regexFirstAlt, regexBlankFlags]

theorem regexFirstAlt_nullable_iff (ps : List RegexFirstModel) :
    (regexFirstAlt ps).nullable = true ↔ ∃ p ∈ ps, p.nullable = true := by
  induction ps with
  | nil => simp [regexFirstAlt]
  | cons p rest ih =>
      simp [regexFirstAlt, Bool.or_eq_true, ih]

theorem regexFirstAlt_high_iff (ps : List RegexFirstModel) :
    (regexFirstAlt ps).highCode = true ↔ ∃ p ∈ ps, p.highCode = true := by
  induction ps with
  | nil => simp [regexFirstAlt]
  | cons p rest ih =>
      simp [regexFirstAlt, Bool.or_eq_true, ih]

theorem regexFirstAlt_union (p : RegexFirstModel) (ps : List RegexFirstModel) (c : Nat) :
    (regexFirstAlt (p :: ps)).table c =
      (p.table c || (regexFirstAlt ps).table c) := by
  simp [regexFirstAlt, regexTableUnion]

theorem regexFirstSet_props (s : RegexSetModel) :
    (regexFirstSet s).nullable = false ∧ (regexFirstSet s).highCode = (s.negated || !s.specials.isEmpty) ∧
      (regexFirstSet s).table = s.table := by
  simp [regexFirstSet]

theorem regexFirstRepeat_nullable_iff (inner : RegexFirstModel) (mn mx : Int) :
    (regexFirstRepeat inner mn mx).nullable = true ↔
      inner.nullable = true ∨ mn = 0 ∨ mx = 0 := by
  simp [regexFirstRepeat, Bool.or_eq_true]
  constructor
  · intro h
    rcases h with (h1 | h2) | h3
    · exact Or.inl h1
    · exact Or.inr (Or.inl h2)
    · exact Or.inr (Or.inr h3)
  · intro h
    rcases h with h1 | h2 | h3
    · exact Or.inl (Or.inl h1)
    · exact Or.inl (Or.inr h2)
    · exact Or.inr h3

theorem regexFirstRepeat_star_nullable (inner : RegexFirstModel) (mx : Int) :
    (regexFirstRepeat inner 0 mx).nullable = true := by
  simp [regexFirstRepeat]

theorem regexFirstRepeat_plus_nullable (inner : RegexFirstModel) :
    (regexFirstRepeat inner 1 (-1)).nullable = inner.nullable := by
  simp [regexFirstRepeat]

theorem regexFirstRepeat_preserves_table (inner : RegexFirstModel) (mn mx : Int) (c : Nat) :
    (regexFirstRepeat inner mn mx).table c = inner.table c := by
  simp [regexFirstRepeat]

theorem regexFirstRepeat_preserves_high (inner : RegexFirstModel) (mn mx : Int) :
    (regexFirstRepeat inner mn mx).highCode = inner.highCode := by
  simp [regexFirstRepeat]

/-- Character lookup helper kept opaque to `simp` so hypotheses about it
apply directly. -/
def regexCodeAt (text : List Nat) (pos : Nat) : Nat := text.getD pos 0

/-- `regex_should_try` (`regex.x:1021`) first-character prefilter. -/
def regexShouldTryModel (nullable firstAny : Bool) (table : Nat → Bool)
    (text : List Nat) (textLength pos : Nat) : Bool :=
  if nullable then true
  else if textLength ≤ pos then false
  else
    let code := regexCodeAt text pos
    if code < 256 then table code else firstAny

theorem regexShouldTry_nullable (firstAny : Bool) (table : Nat → Bool)
    (text : List Nat) (len pos : Nat) :
    regexShouldTryModel true firstAny table text len pos = true := by
  simp [regexShouldTryModel]

theorem regexShouldTry_past_end (table : Nat → Bool)
    (text : List Nat) (len pos : Nat) (h : len ≤ pos) :
    regexShouldTryModel false true table text len pos = false := by
  simp [regexShouldTryModel, h]

theorem regexShouldTry_ascii (table : Nat → Bool) (firstAny : Bool)
    (text : List Nat) (len pos : Nat)
    (hpos : pos < len) (hcode : regexCodeAt text pos < 256) :
    regexShouldTryModel false firstAny table text len pos = table (regexCodeAt text pos) := by
  simp [regexShouldTryModel, Nat.not_le.mpr hpos, hcode]

theorem regexShouldTry_high (table : Nat → Bool) (firstAny : Bool)
    (text : List Nat) (len pos : Nat)
    (hpos : pos < len) (hcode : 256 ≤ regexCodeAt text pos) :
    regexShouldTryModel false firstAny table text len pos = firstAny := by
  have hnot : ¬ regexCodeAt text pos < 256 := by omega
  simp [regexShouldTryModel, Nat.not_le.mpr hpos, hnot]

theorem regexShouldTry_iff (nullable firstAny : Bool) (table : Nat → Bool)
    (text : List Nat) (len pos : Nat) :
    regexShouldTryModel nullable firstAny table text len pos = true ↔
      nullable = true ∨ (pos < len ∧
        (if regexCodeAt text pos < 256 then table (regexCodeAt text pos) = true else firstAny = true)) := by
  unfold regexShouldTryModel
  by_cases hn : nullable = true
  · simp [hn]
  · by_cases hp : len ≤ pos
    · have hnp : ¬ pos < len := by omega
      simp [hn, hp, hnp]
    · have hlt : pos < len := by omega
      simp [hn, hp, hlt]

/-- Position advance after a match, shared by `regex_count`, `regex_replace`,
`regex_find_all` and `regex_split` (`regex.x:1075`, `1100`, `1128`, `1162`). -/
def regexAdvance (start finish : Nat) : Nat :=
  if finish > start then finish else start + 1

theorem regexAdvance_zero_length (start : Nat) :
    regexAdvance start start = start + 1 := by
  simp [regexAdvance]

theorem regexAdvance_positive_length (start finish : Nat) (h : start < finish) :
    regexAdvance start finish = finish := by
  simp [regexAdvance, h]

theorem regexAdvance_gt (pos start finish : Nat) (h : pos ≤ start) :
    pos < regexAdvance start finish := by
  unfold regexAdvance
  split <;> omega

theorem regexAdvance_iff (start finish x : Nat) :
    regexAdvance start finish = x ↔
      (start < finish ∧ x = finish) ∨ (¬ start < finish ∧ x = start + 1) := by
  unfold regexAdvance
  by_cases hlt : start < finish
  · have hgt : finish > start := hlt
    rw [if_pos hgt]
    constructor
    · intro hx; exact Or.inl ⟨hlt, hx.symm⟩
    · intro h
      rcases h with ⟨_, hx⟩ | ⟨hge, _⟩
      · exact hx.symm
      · omega
  · have hgt : ¬ finish > start := by omega
    rw [if_neg hgt]
    constructor
    · intro hx; exact Or.inr ⟨hlt, hx.symm⟩
    · intro h
      rcases h with ⟨hlt', _⟩ | ⟨_, hx⟩
      · omega
      · exact hx.symm

/-- `regex_quote` (`regex.x:1176`) special-character set. -/
def regexQuoteSpecial (c : Nat) : Bool :=
  decide (c = 92 ∨ c = 46 ∨ c = 94 ∨ c = 36 ∨ c = 124 ∨ c = 63 ∨
          c = 42 ∨ c = 43 ∨ c = 40 ∨ c = 41 ∨ c = 91 ∨ c = 93 ∨
          c = 123 ∨ c = 125)

def regexQuoteChar (c : Nat) : List Nat :=
  if regexQuoteSpecial c then [92, c] else [c]

def regexQuote (s : List Nat) : List Nat := s.flatMap regexQuoteChar

theorem regexQuoteChar_length (c : Nat) :
    (regexQuoteChar c).length = if regexQuoteSpecial c then 2 else 1 := by
  unfold regexQuoteChar
  split <;> simp

theorem regexQuoteChar_mem_iff (c x : Nat) :
    x ∈ regexQuoteChar c ↔ x = c ∨ (x = 92 ∧ regexQuoteSpecial c = true) := by
  unfold regexQuoteChar
  by_cases h : regexQuoteSpecial c = true
  · rw [if_pos h]
    simp only [List.mem_cons, List.not_mem_nil, or_false]
    constructor
    · intro hx
      rcases hx with hx | hx
      · exact Or.inr ⟨hx, h⟩
      · exact Or.inl hx
    · intro hx
      rcases hx with hx | ⟨hx, _⟩
      · exact Or.inr hx
      · exact Or.inl hx
  · have h' : regexQuoteSpecial c = false := Bool.eq_false_iff.mpr h
    simp [h']

theorem regexQuoteChar_nonspecial (c : Nat) (h : regexQuoteSpecial c = false) :
    regexQuoteChar c = [c] := by
  simp [regexQuoteChar, h]

theorem regexQuoteChar_special_head (c : Nat) (h : regexQuoteSpecial c = true) :
    regexQuoteChar c = [92, c] := by
  simp [regexQuoteChar, h]

theorem regexQuote_length (s : List Nat) :
    (regexQuote s).length =
      s.length + (s.filter (fun c => regexQuoteSpecial c)).length := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      have hrec : regexQuote (c :: cs) = regexQuoteChar c ++ regexQuote cs := by
        simp [regexQuote, List.flatMap_cons]
      rw [hrec, List.length_append, ih]
      simp only [List.length_cons, List.filter_cons]
      unfold regexQuoteChar
      by_cases h : regexQuoteSpecial c = true
      · simp [h]; omega
      · have h' : regexQuoteSpecial c = false := Bool.eq_false_iff.mpr h
        simp [h']; omega

theorem regexQuote_special_contains (c : Nat) (h : regexQuoteSpecial c = true) :
    92 ∈ regexQuote [c] ∧ c ∈ regexQuote [c] := by
  simp [regexQuote, regexQuoteChar, h]

theorem regexQuote_nonspecial_contains (c : Nat) (h : regexQuoteSpecial c = false) :
    regexQuote [c] = [c] := by
  simp [regexQuote, regexQuoteChar, h]

theorem regexQuote_examples :
    regexQuote [46, 97, 42] = [92, 46, 97, 92, 42] ∧
    regexQuote [] = [] := by decide


/-! ==========================================================================
    2. `regsyntax.x` — syntax helpers, empty-width context, rune matching
    ========================================================================== -/

/-- `regsyntax_is_word_char` (`regsyntax.x:136`). -/
def regsyntaxIsWordChar (r : Nat) : Bool :=
  decide ((r ≥ 97 ∧ r ≤ 122) ∨ (r ≥ 65 ∧ r ≤ 90) ∨ (r ≥ 48 ∧ r ≤ 57) ∨ r = 95)

/-- Integer version used by the empty-width context (`r < 0` is the sentinel
for beginning/end of text). -/
def regsyntaxIsWordInt (r : Int) : Bool :=
  decide ((r ≥ 97 ∧ r ≤ 122) ∨ (r ≥ 65 ∧ r ≤ 90) ∨ (r ≥ 48 ∧ r ≤ 57) ∨ r = 95)

theorem regsyntaxIsWordChar_iff (r : Nat) :
    regsyntaxIsWordChar r = true ↔
      (97 ≤ r ∧ r ≤ 122) ∨ (65 ≤ r ∧ r ≤ 90) ∨ (48 ≤ r ∧ r ≤ 57) ∨ r = 95 := by
  simp [regsyntaxIsWordChar]

theorem regsyntaxIsWordChar_examples :
    regsyntaxIsWordChar 97 = true ∧ regsyntaxIsWordChar 122 = true ∧
    regsyntaxIsWordChar 65 = true ∧ regsyntaxIsWordChar 90 = true ∧
    regsyntaxIsWordChar 48 = true ∧ regsyntaxIsWordChar 57 = true ∧
    regsyntaxIsWordChar 95 = true ∧ regsyntaxIsWordChar 96 = false ∧
    regsyntaxIsWordChar 45 = false := by decide

/-- `regsyntax_empty_op_context` (`regsyntax.x:113`) over bit masks
`BEGIN_LINE = 1`, `END_LINE = 2`, `BEGIN_TEXT = 4`, `END_TEXT = 8`,
`WORD_BOUNDARY = 16`, `NO_WORD_BOUNDARY = 32`. -/
def regsyntaxEmptyOpContext (r1 r2 : Int) : Nat :=
  let b1 := if regsyntaxIsWordInt r1 then 1 else 0
  let op1 :=
    if regsyntaxIsWordInt r1 then 32
    else if r1 = 10 then 32 ||| 1
    else if r1 < 0 then 32 ||| 5
    else 32
  let b2 := if regsyntaxIsWordInt r2 then b1 ^^^ 1 else b1
  let op2 :=
    if regsyntaxIsWordInt r2 then op1
    else if r2 = 10 then op1 ||| 2
    else if r2 < 0 then op1 ||| 10
    else op1
  if b2 ≠ 0 then op2 ^^^ 48 else op2

theorem regsyntaxEmptyOpContext_word_word (r1 r2 : Int)
    (h1 : regsyntaxIsWordInt r1 = true) (h2 : regsyntaxIsWordInt r2 = true) :
    regsyntaxEmptyOpContext r1 r2 = 32 := by
  simp [regsyntaxEmptyOpContext, h1, h2]

theorem regsyntaxEmptyOpContext_word_newline (r1 : Int)
    (h1 : regsyntaxIsWordInt r1 = true) :
    regsyntaxEmptyOpContext r1 10 = 18 := by
  have hw : regsyntaxIsWordInt 10 = false := by decide
  simp [regsyntaxEmptyOpContext, h1, hw]

theorem regsyntaxEmptyOpContext_word_neg (r1 r2 : Int)
    (h1 : regsyntaxIsWordInt r1 = true) (h2 : r2 < 0)
    (hw : regsyntaxIsWordInt r2 = false) :
    regsyntaxEmptyOpContext r1 r2 = 26 := by
  have h10 : r2 ≠ 10 := by omega
  simp [regsyntaxEmptyOpContext, h1, hw, h2, h10]

theorem regsyntaxEmptyOpContext_word_other (r1 r2 : Int)
    (h1 : regsyntaxIsWordInt r1 = true) (h2 : regsyntaxIsWordInt r2 = false)
    (h3 : r2 ≠ 10) (h4 : ¬ r2 < 0) :
    regsyntaxEmptyOpContext r1 r2 = 16 := by
  simp [regsyntaxEmptyOpContext, h1, h2, h3, h4]

theorem regsyntaxEmptyOpContext_newline_word (r2 : Int)
    (h2 : regsyntaxIsWordInt r2 = true) :
    regsyntaxEmptyOpContext 10 r2 = 17 := by
  have hw : regsyntaxIsWordInt 10 = false := by decide
  simp [regsyntaxEmptyOpContext, hw, h2]

theorem regsyntaxEmptyOpContext_neg_word (r2 : Int)
    (h2 : regsyntaxIsWordInt r2 = true) :
    regsyntaxEmptyOpContext (-1) r2 = 21 := by
  have hw : regsyntaxIsWordInt (-1) = false := by decide
  simp [regsyntaxEmptyOpContext, hw, h2]

theorem regsyntaxEmptyOpContext_plain (r1 r2 : Int)
    (h1 : regsyntaxIsWordInt r1 = false) (h2 : regsyntaxIsWordInt r2 = false)
    (h3 : r1 ≠ 10) (h4 : ¬ r1 < 0) (h5 : r2 ≠ 10) (h6 : ¬ r2 < 0) :
    regsyntaxEmptyOpContext r1 r2 = 32 := by
  simp [regsyntaxEmptyOpContext, h1, h2, h3, h4, h5, h6]

theorem regsyntaxEmptyOpContext_newline_newline :
    regsyntaxEmptyOpContext 10 10 = 35 := by decide

theorem regsyntaxEmptyOpContext_neg_neg (r1 r2 : Int)
    (h1 : r1 < 0) (h2 : r2 < 0)
    (hw1 : regsyntaxIsWordInt r1 = false) (hw2 : regsyntaxIsWordInt r2 = false) :
    regsyntaxEmptyOpContext r1 r2 = 47 := by
  have h10a : r1 ≠ 10 := by omega
  have h10b : r2 ≠ 10 := by omega
  simp [regsyntaxEmptyOpContext, hw1, hw2, h1, h2, h10a, h10b]

theorem regsyntaxEmptyOpContext_mixed_word_plain (r1 r2 : Int)
    (h1 : regsyntaxIsWordInt r1 = false) (h2 : regsyntaxIsWordInt r2 = true)
    (h3 : r1 ≠ 10) (h4 : ¬ r1 < 0) :
    regsyntaxEmptyOpContext r1 r2 = 16 := by
  simp [regsyntaxEmptyOpContext, h1, h2, h3, h4]

/-- `regsyntax_precedence` (`regsyntax.x:274`). -/
def regsyntaxPrecedence (op : Nat) : Nat :=
  if op = 19 then 1
  else if op = 18 then 2
  else if op = 14 ∨ op = 15 ∨ op = 16 ∨ op = 17 then 3
  else 4

theorem regsyntaxPrecedence_alternate : regsyntaxPrecedence 19 = 1 := by decide
theorem regsyntaxPrecedence_concat : regsyntaxPrecedence 18 = 2 := by decide
theorem regsyntaxPrecedence_star : regsyntaxPrecedence 14 = 3 := by decide
theorem regsyntaxPrecedence_plus : regsyntaxPrecedence 15 = 3 := by decide
theorem regsyntaxPrecedence_quest : regsyntaxPrecedence 16 = 3 := by decide
theorem regsyntaxPrecedence_repeat : regsyntaxPrecedence 17 = 3 := by decide

theorem regsyntaxPrecedence_literal (op : Nat) (h : ¬ (op = 14 ∨ op = 15 ∨ op = 16 ∨ op = 17))
    (h18 : op ≠ 18) (h19 : op ≠ 19) :
    regsyntaxPrecedence op = 4 := by
  simp [regsyntaxPrecedence, h, h18, h19]

theorem regsyntaxPrecedence_bounds (op : Nat) :
    1 ≤ regsyntaxPrecedence op ∧ regsyntaxPrecedence op ≤ 4 := by
  unfold regsyntaxPrecedence
  split <;> (try split) <;> (try split) <;> omega

/-- `regsyntax_inst_match_empty_width` (`regsyntax.x:371`). -/
def regsyntaxInstMatchEmptyWidth (arg : Nat) (before after : Int) : Bool :=
  if arg = 1 then before = 10 ∨ before = -1
  else if arg = 2 then after = 10 ∨ after = -1
  else if arg = 4 then before = -1
  else if arg = 8 then after = -1
  else if arg = 16 then regsyntaxIsWordInt before != regsyntaxIsWordInt after
  else if arg = 32 then regsyntaxIsWordInt before = regsyntaxIsWordInt after
  else false

theorem regsyntaxInstMatchEmptyWidth_beginLine (before after : Int) :
    regsyntaxInstMatchEmptyWidth 1 before after = true ↔
      before = 10 ∨ before = -1 := by
  simp [regsyntaxInstMatchEmptyWidth]

theorem regsyntaxInstMatchEmptyWidth_endLine (before after : Int) :
    regsyntaxInstMatchEmptyWidth 2 before after = true ↔
      after = 10 ∨ after = -1 := by
  simp [regsyntaxInstMatchEmptyWidth]

theorem regsyntaxInstMatchEmptyWidth_beginText (before after : Int) :
    regsyntaxInstMatchEmptyWidth 4 before after = true ↔ before = -1 := by
  simp [regsyntaxInstMatchEmptyWidth]

theorem regsyntaxInstMatchEmptyWidth_endText (before after : Int) :
    regsyntaxInstMatchEmptyWidth 8 before after = true ↔ after = -1 := by
  simp [regsyntaxInstMatchEmptyWidth]

theorem regsyntaxInstMatchEmptyWidth_wordBoundary (before after : Int) :
    regsyntaxInstMatchEmptyWidth 16 before after = true ↔
      regsyntaxIsWordInt before ≠ regsyntaxIsWordInt after := by
  simp [regsyntaxInstMatchEmptyWidth]

theorem regsyntaxInstMatchEmptyWidth_noWordBoundary (before after : Int) :
    regsyntaxInstMatchEmptyWidth 32 before after = true ↔
      regsyntaxIsWordInt before = regsyntaxIsWordInt after := by
  simp [regsyntaxInstMatchEmptyWidth]

theorem regsyntaxInstMatchEmptyWidth_unknown (arg : Nat) (before after : Int)
    (h1 : arg ≠ 1) (h2 : arg ≠ 2) (h4 : arg ≠ 4) (h8 : arg ≠ 8)
    (h16 : arg ≠ 16) (h32 : arg ≠ 32) :
    regsyntaxInstMatchEmptyWidth arg before after = false := by
  simp [regsyntaxInstMatchEmptyWidth, h1, h2, h4, h8, h16, h32]

theorem regsyntaxInstMatchEmptyWidth_word_complement (before after : Int) :
    regsyntaxInstMatchEmptyWidth 16 before after =
      !(regsyntaxInstMatchEmptyWidth 32 before after) := by
  unfold regsyntaxInstMatchEmptyWidth
  by_cases h : regsyntaxIsWordInt before = regsyntaxIsWordInt after
  · simp [h]
  · have hb : (regsyntaxIsWordInt before != regsyntaxIsWordInt after) = true := by
      simpa using h
    simp [h, hb]

/-- `regsyntax_hex` (`regsyntax.x:258`) for nonnegative integers. The core
uses explicit fuel; `regsyntaxHex v` passes `v + 1`, which is at least the
number of base-16 digits for every `v > 0`. -/
def regsyntaxHexDigit (v : Nat) : Nat :=
  if v % 16 < 10 then 48 + (v % 16) else 87 + (v % 16)

def regsyntaxHexFuel : Nat → Nat → List Nat
  | 0, _ => []
  | fuel + 1, v =>
      if v = 0 then []
      else regsyntaxHexFuel fuel (v / 16) ++ [regsyntaxHexDigit v]

def regsyntaxHex (v : Nat) : List Nat :=
  if v = 0 then [48] else regsyntaxHexFuel (v + 1) v

theorem regsyntaxHex_zero : regsyntaxHex 0 = [48] := by simp [regsyntaxHex]

theorem regsyntaxHexDigit_valid (v : Nat) :
    (48 ≤ regsyntaxHexDigit v ∧ regsyntaxHexDigit v ≤ 57) ∨
      (97 ≤ regsyntaxHexDigit v ∧ regsyntaxHexDigit v ≤ 102) := by
  unfold regsyntaxHexDigit
  have hmod : v % 16 < 16 := Nat.mod_lt v (by decide)
  split <;> omega

theorem regsyntaxHexFuel_chars_valid (fuel v : Nat) :
    ∀ c ∈ regsyntaxHexFuel fuel v,
      (48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) := by
  induction fuel generalizing v with
  | zero => intro c hc; simp [regsyntaxHexFuel] at hc
  | succ f ih =>
      intro c hc
      unfold regsyntaxHexFuel at hc
      split at hc
      · simp at hc
      · simp only [List.mem_append, List.mem_singleton] at hc
        rcases hc with hmem | rfl
        · exact ih (v / 16) c hmem
        · exact regsyntaxHexDigit_valid v

theorem regsyntaxHex_chars_valid (v : Nat) :
    ∀ c ∈ regsyntaxHex v,
      (48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) := by
  intro c hc
  by_cases hv : v = 0
  · subst hv
    simp [regsyntaxHex] at hc
    subst hc
    omega
  · simp [regsyntaxHex, hv] at hc
    exact regsyntaxHexFuel_chars_valid (v + 1) v c hc

theorem regsyntaxHexFuel_nonzero_nonempty (fuel v : Nat) (hv : v ≠ 0) :
    (regsyntaxHexFuel (fuel + 1) v).length > 0 := by
  simp [regsyntaxHexFuel, hv]

theorem regsyntaxHex_nonzero_nonempty (v : Nat) (hv : v ≠ 0) :
    (regsyntaxHex v).length > 0 := by
  simp [regsyntaxHex, hv]
  exact regsyntaxHexFuel_nonzero_nonempty v v hv

theorem regsyntaxHex_examples :
    regsyntaxHex 0 = [48] ∧ regsyntaxHex 10 = [97] ∧
    regsyntaxHex 16 = [49, 48] ∧ regsyntaxHex 255 = [102, 102] ∧
    regsyntaxHex 4096 = [49, 48, 48, 48] := by decide

/-! ### Rune-instruction matching and the fold-case loop -/

/-- `regsyntax_inst_match_rune_pos` (`regsyntax.x:393`). `runes` is the flat
`[lo, hi, ...]` list; `fold` is the simple case-folding map; `fuel` bounds the
source's `while folded != r0` loop. -/
def regsyntaxPairRunes : List Nat → List (Nat × Nat)
  | a :: b :: rest => (a, b) :: regsyntaxPairRunes rest
  | _ => []

/-- Direct range scan returning the flat index (`0, 2, 4, ...`) of the first
containing pair, or `-1`. -/
def regsyntaxRangePosPairs (ps : List (Nat × Nat)) (r : Nat) : Int :=
  match ps with
  | [] => -1
  | (lo, hi) :: rest =>
      if lo ≤ r ∧ r ≤ hi then 0
      else
        let p := regsyntaxRangePosPairs rest r
        if p < 0 then -1 else p + 2

theorem regsyntaxRangePosPairs_nil (r : Nat) :
    regsyntaxRangePosPairs [] r = -1 := rfl

theorem regsyntaxRangePosPairs_single_none (lo hi r : Nat) (h : ¬ (lo ≤ r ∧ r ≤ hi)) :
    regsyntaxRangePosPairs [(lo, hi)] r = -1 := by
  simp [regsyntaxRangePosPairs, h]

theorem regsyntaxRangePosPairs_single_hit (lo hi r : Nat) (h : lo ≤ r ∧ r ≤ hi) :
    regsyntaxRangePosPairs [(lo, hi)] r = 0 := by
  simp [regsyntaxRangePosPairs, h]

theorem regsyntaxRangePosPairs_second_hit (lo1 hi1 lo2 hi2 r : Nat)
    (h1 : ¬ (lo1 ≤ r ∧ r ≤ hi1)) (h2 : lo2 ≤ r ∧ r ≤ hi2) :
    regsyntaxRangePosPairs [(lo1, hi1), (lo2, hi2)] r = 2 := by
  simp [regsyntaxRangePosPairs, h1, h2]

theorem regsyntaxRangePosPairs_iff (ps : List (Nat × Nat)) (r : Nat) :
    0 ≤ regsyntaxRangePosPairs ps r ↔ ∃ p ∈ ps, p.1 ≤ r ∧ r ≤ p.2 := by
  induction ps with
  | nil => simp [regsyntaxRangePosPairs]
  | cons p rest ih =>
      obtain ⟨lo, hi⟩ := p
      by_cases h : lo ≤ r ∧ r ≤ hi
      · simp [regsyntaxRangePosPairs, h]
      · simp only [regsyntaxRangePosPairs, h, if_false]
        constructor
        · intro hpos
          split at hpos
          · omega
          · rename_i hneg; have hp : 0 ≤ regsyntaxRangePosPairs rest r := by omega
            obtain ⟨q, hq, hqr⟩ := ih.mp hp
            exact ⟨q, List.mem_cons_of_mem _ hq, hqr⟩
        · intro hex
          rcases hex with ⟨p, hp, hpr⟩
          rcases List.mem_cons.mp hp with hpeq | hmem
          · subst hpeq
            exact absurd hpr h
          · have hp0 : 0 ≤ regsyntaxRangePosPairs rest r :=
              ih.mpr ⟨p, hmem, hpr⟩
            split
            · omega
            · omega

/-- Bounded model of the fixed source fold loop (`regsyntax.x:399`–`409`):
starting from `cur`, test `cur` against the target, stop when `fold cur = cur`
(a fixed point), and allow at most `fuel` steps (the source uses the bound 64). -/
def regsyntaxFoldHit (fold : Nat → Nat) (origin target cur : Nat) : Nat → Bool
  | 0 => false
  | fuel + 1 =>
      if cur = origin then false
      else if cur = target then true
      else if fold cur = cur then false
      else regsyntaxFoldHit fold origin target (fold cur) fuel

/-- A fixed point of the folding map terminates the loop immediately. -/
theorem regsyntaxFoldHit_fixed_point (fold : Nat → Nat) (origin target cur fuel : Nat)
    (hne : cur ≠ origin) (hcur : cur ≠ target) (hfix : fold cur = cur) :
    regsyntaxFoldHit fold origin target cur (fuel + 1) = false := by
  simp [regsyntaxFoldHit, hne, hcur, hfix]

def regsyntaxInstMatchRunePosModel (fold : Nat → Nat) (fuel : Nat)
    (arg : Nat) (runes : List Nat) (r : Nat) : Int :=
  match runes with
  | [] => -1
  | [r0] =>
      if r = r0 then 0
      else if (arg % 2) = 1 then
        if regsyntaxFoldHit fold r0 r (fold r0) fuel then 0 else -1
      else -1
  | _ :: _ :: _ =>
      let ps := regsyntaxPairRunes runes
      let direct := regsyntaxRangePosPairs ps r
      if 0 ≤ direct then direct
      else if (arg % 2) = 1 then regsyntaxRangePosPairs ps (fold r) else -1

theorem regsyntaxInstMatchRunePos_empty (fold fuel arg r) :
    regsyntaxInstMatchRunePosModel fold fuel arg [] r = -1 := rfl

theorem regsyntaxInstMatchRunePos_single_exact (fold fuel arg r0 r) (h : r = r0) :
    regsyntaxInstMatchRunePosModel fold fuel arg [r0] r = 0 := by
  subst h; simp [regsyntaxInstMatchRunePosModel]

theorem regsyntaxInstMatchRunePos_single_miss_noFold (fold fuel arg r0 r)
    (hne : r ≠ r0) (hflag : (arg % 2) ≠ 1) :
    regsyntaxInstMatchRunePosModel fold fuel arg [r0] r = -1 := by
  simp [regsyntaxInstMatchRunePosModel, hne, hflag]

theorem regsyntaxInstMatchRunePos_single_fixed (fold fuel arg r0 r)
    (hne : r ≠ r0) (hfix : fold r0 = r0) (hflag : (arg % 2) = 1) :
    regsyntaxInstMatchRunePosModel fold fuel arg [r0] r = -1 := by
  cases fuel with
  | zero => simp [regsyntaxInstMatchRunePosModel, hne, hflag, regsyntaxFoldHit]
  | succ f =>
      simp [regsyntaxInstMatchRunePosModel, hne, hflag, regsyntaxFoldHit, hfix]

theorem regsyntaxInstMatchRunePos_single_fold_first (fold fuel arg r0 r)
    (hne : r ≠ r0) (hflag : (arg % 2) = 1) (hcur : fold r0 ≠ r0)
    (htarget : r = fold r0) (hfuel : 0 < fuel) :
    regsyntaxInstMatchRunePosModel fold fuel arg [r0] r = 0 := by
  cases fuel with
  | zero => omega
  | succ f =>
      simp [regsyntaxInstMatchRunePosModel, hne, hflag, regsyntaxFoldHit, hcur, htarget]

/-- ASCII case-fold used by `unicode_simple_fold` (`unicode.x:301`) on ASCII
inputs: `A-Z` map to lowercase, everything else is fixed. -/
def regsyntaxAsciiFold (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

theorem regsyntaxAsciiFold_upper (c : Nat) (h1 : 65 ≤ c) (h2 : c ≤ 90) :
    regsyntaxAsciiFold c = c + 32 := by
  simp [regsyntaxAsciiFold, h1, h2]

theorem regsyntaxAsciiFold_other (c : Nat) (h : ¬ (65 ≤ c ∧ c ≤ 90)) :
    regsyntaxAsciiFold c = c := by
  simp [regsyntaxAsciiFold, h]

/-- `ASCII` simple-fold is idempotent (lowercase and non-letters are fixed
points), which is why the fixed loop terminates instead of cycling. -/
theorem regsyntaxAsciiFold_idem (c : Nat) :
    regsyntaxAsciiFold (regsyntaxAsciiFold c) = regsyntaxAsciiFold c := by
  unfold regsyntaxAsciiFold
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have hnot : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
    simp [h, hnot]
    omega
  · simp [h]

/-- For origin `'A'` (65), the fold hits `'a'` (97) and then stops at the
fixed point 97 when the target is `'b'` (98). -/
theorem regsyntaxFoldHit_ascii_A_a (fuel : Nat) (hf : 0 < fuel) :
    regsyntaxFoldHit regsyntaxAsciiFold 65 97 97 fuel = true := by
  cases fuel with
  | zero => omega
  | succ f => simp [regsyntaxFoldHit]

theorem regsyntaxFoldHit_ascii_A_b (fuel : Nat) :
    regsyntaxFoldHit regsyntaxAsciiFold 65 98 97 fuel = false := by
  cases fuel with
  | zero => rfl
  | succ f =>
      have h1 : (97 : Nat) ≠ 65 := by decide
      have h2 : (97 : Nat) ≠ 98 := by decide
      have h3 : regsyntaxAsciiFold 97 = 97 := by decide
      simp [regsyntaxFoldHit, h1, h2, h3]

theorem regsyntaxInstMatchRunePos_ascii_A_a (fuel : Nat) (hf : 0 < fuel) :
    regsyntaxInstMatchRunePosModel regsyntaxAsciiFold fuel 1 [65] 97 = 0 := by
  have h1 : (97 : Nat) ≠ 65 := by decide
  have h2 : regsyntaxAsciiFold 65 = 97 := by decide
  simp [regsyntaxInstMatchRunePosModel, h1, regsyntaxFoldHit_ascii_A_a fuel hf, h2]

theorem regsyntaxInstMatchRunePos_ascii_A_b (fuel : Nat) :
    regsyntaxInstMatchRunePosModel regsyntaxAsciiFold fuel 1 [65] 98 = -1 := by
  have h1 : (98 : Nat) ≠ 65 := by decide
  have h2 : regsyntaxAsciiFold 65 = 97 := by decide
  have hloop : regsyntaxFoldHit regsyntaxAsciiFold 65 98 (regsyntaxAsciiFold 65) fuel = false := by
    simp [h2, regsyntaxFoldHit_ascii_A_b fuel]
  simp [regsyntaxInstMatchRunePosModel, h1, hloop]

theorem regsyntaxInstMatchRunePos_multi_direct (fold fuel arg lo hi r)
    (hflag : (arg % 2) ≠ 1) (hmem : lo ≤ r ∧ r ≤ hi) :
    regsyntaxInstMatchRunePosModel fold fuel arg [lo, hi] r = 0 := by
  simp [regsyntaxInstMatchRunePosModel, regsyntaxPairRunes, regsyntaxRangePosPairs, hmem]

theorem regsyntaxInstMatchRunePos_multi_miss_noFold (fold fuel arg lo hi r)
    (hflag : (arg % 2) ≠ 1) (hmem : ¬ (lo ≤ r ∧ r ≤ hi)) :
    regsyntaxInstMatchRunePosModel fold fuel arg [lo, hi] r = -1 := by
  simp [regsyntaxInstMatchRunePosModel, regsyntaxPairRunes, regsyntaxRangePosPairs,
        hflag, hmem]

theorem regsyntaxInstMatchRunePos_multi_fold_fallback (fold fuel arg lo hi r)
    (hflag : (arg % 2) = 1) (hmiss : ¬ (lo ≤ r ∧ r ≤ hi))
    (hfold : lo ≤ fold r ∧ fold r ≤ hi) :
    regsyntaxInstMatchRunePosModel fold fuel arg [lo, hi] r = 0 := by
  simp [regsyntaxInstMatchRunePosModel, regsyntaxPairRunes, regsyntaxRangePosPairs,
        hflag, hmiss, hfold]

/-! ### Simplification branch laws (`regsyntax_simplify`) -/

/-- Node shape for `RegSyntaxRegexp` used by the simplifier laws. -/
structure SynRe where
  op : Nat
  flags : Nat
  sub : List SynRe
  rune : List Nat
  mn : Int
  mx : Int
  cap : Nat
  name : List Nat
  deriving Repr

def synOpNoMatch : Nat := 1
def synOpEmpty : Nat := 2
def synOpLiteral : Nat := 3
def synOpCharClass : Nat := 4
def synOpAnyNotNl : Nat := 5
def synOpAny : Nat := 6
def synOpBeginLine : Nat := 7
def synOpEndLine : Nat := 8
def synOpBeginText : Nat := 9
def synOpEndText : Nat := 10
def synOpWordBoundary : Nat := 11
def synOpNoWordBoundary : Nat := 12
def synOpCapture : Nat := 13
def synOpStar : Nat := 14
def synOpPlus : Nat := 15
def synOpQuest : Nat := 16
def synOpRepeat : Nat := 17
def synOpConcat : Nat := 18
def synOpAlternate : Nat := 19

/-- Unary branch of `regsyntax_simplify` (`regsyntax.x:441`–`468`) given the
already-simplified child `inner`. -/
def regsyntaxSimplifyUnary (re : SynRe) (inner : SynRe) : SynRe :=
  let out := { re with sub := [inner] }
  if re.op = synOpRepeat then
    if re.mn = 0 ∧ re.mx = 0 then
      { re with op := synOpEmpty, sub := [] }
    else if re.mn = 1 ∧ re.mx = 1 then inner
    else if re.mx = -1 ∧ re.mn = 0 then
      { out with op := synOpStar }
    else if re.mx = -1 ∧ re.mn = 1 then
      { out with op := synOpPlus }
    else out
  else out

/-- Concat branch of `regsyntax_simplify` (`regsyntax.x:470`–`497`), taking
the list of already-simplified children. -/
def regsyntaxSimplifyConcat (re : SynRe) (children : List SynRe) : SynRe :=
  let kept := children.filter (fun s => decide (s.op ≠ synOpEmpty))
  match kept with
  | [] => { re with op := synOpEmpty, sub := [] }
  | [s] => s
  | _ => { re with sub := kept }

/-- Alternate branch of `regsyntax_simplify` (`regsyntax.x:498`–`513`). -/
def regsyntaxSimplifyAlt (re : SynRe) (children : List SynRe) : SynRe :=
  let kept := children.filter (fun s => decide (s.op ≠ synOpNoMatch))
  match kept with
  | [] => { re with op := synOpNoMatch, sub := [] }
  | [s] => s
  | _ => { re with sub := kept }

theorem regsyntaxSimplifyUnary_repeat_zero_repeat (re : SynRe) (inner : SynRe)
    (hop : re.op = synOpRepeat) (h0 : re.mn = 0 ∧ re.mx = 0) :
    (regsyntaxSimplifyUnary re inner).op = synOpEmpty ∧
      (regsyntaxSimplifyUnary re inner).sub = [] := by
  simp [regsyntaxSimplifyUnary, hop, h0]

theorem regsyntaxSimplifyUnary_repeat_one (re inner : SynRe)
    (hop : re.op = synOpRepeat) (h1 : re.mn = 1 ∧ re.mx = 1) :
    regsyntaxSimplifyUnary re inner = inner := by
  have h0 : ¬ (re.mn = 0 ∧ re.mx = 0) := by omega
  simp [regsyntaxSimplifyUnary, hop, h0, h1]

theorem regsyntaxSimplifyUnary_repeat_star_keeps_simplified_child (re inner : SynRe)
    (hop : re.op = synOpRepeat) (hmin : re.mn = 0) (hmax : re.mx = -1)
    (hne : ¬ (re.mn = 0 ∧ re.mx = 0)) :
    (regsyntaxSimplifyUnary re inner).op = synOpStar ∧
      (regsyntaxSimplifyUnary re inner).sub = [inner] := by
  have h1 : ¬ (re.mn = 1 ∧ re.mx = 1) := by omega
  have hnot0 : ¬ (re.mn = 0 ∧ re.mx = 0) := by omega
  simp [regsyntaxSimplifyUnary, hop, hnot0, h1, hmax, hmin]

theorem regsyntaxSimplifyUnary_repeat_plus_keeps_simplified_child (re inner : SynRe)
    (hop : re.op = synOpRepeat) (hmin : re.mn = 1) (hmax : re.mx = -1) :
    (regsyntaxSimplifyUnary re inner).op = synOpPlus ∧
      (regsyntaxSimplifyUnary re inner).sub = [inner] := by
  have hnot0 : ¬ (re.mn = 0 ∧ re.mx = 0) := by omega
  have hnot1 : ¬ (re.mn = 1 ∧ re.mx = 1) := by omega
  have hmin0 : ¬ (re.mn = 0) := by omega
  simp [regsyntaxSimplifyUnary, hop, hnot0, hnot1, hmax, hmin, hmin0]

theorem regsyntaxSimplifyUnary_repeat_general (re inner : SynRe)
    (hop : re.op = synOpRepeat) (hnot0 : ¬ (re.mn = 0 ∧ re.mx = 0))
    (hnot1 : ¬ (re.mn = 1 ∧ re.mx = 1))
    (hstar : ¬ (re.mx = -1 ∧ re.mn = 0))
    (hplus : ¬ (re.mx = -1 ∧ re.mn = 1)) :
    regsyntaxSimplifyUnary re inner = { re with sub := [inner] } := by
  simp [regsyntaxSimplifyUnary, hop, hnot0, hnot1, hstar, hplus]

theorem regsyntaxSimplifyUnary_capture (re inner : SynRe) (hop : re.op = synOpCapture) :
    regsyntaxSimplifyUnary re inner = { re with sub := [inner] } := by
  have hrep : re.op ≠ synOpRepeat := by rw [hop]; decide
  simp [regsyntaxSimplifyUnary, hrep]

theorem regsyntaxSimplifyUnary_star (re inner : SynRe) (hop : re.op = synOpStar) :
    regsyntaxSimplifyUnary re inner = { re with sub := [inner] } := by
  have hrep : re.op ≠ synOpRepeat := by rw [hop]; decide
  simp [regsyntaxSimplifyUnary, hrep]

theorem regsyntaxSimplifyConcat_empty (re : SynRe) :
    (regsyntaxSimplifyConcat re []).op = synOpEmpty ∧
      (regsyntaxSimplifyConcat re []).sub = [] := by
  simp [regsyntaxSimplifyConcat]

theorem regsyntaxSimplifyConcat_drop_empty (re x : SynRe) (hx : x.op ≠ synOpEmpty) :
    regsyntaxSimplifyConcat re [ { re with op := synOpEmpty }, x ] = x := by
  simp [regsyntaxSimplifyConcat, hx]

theorem regsyntaxSimplifyConcat_all_empty (re a b : SynRe) (ha : a.op = synOpEmpty)
    (hb : b.op = synOpEmpty) :
    (regsyntaxSimplifyConcat re [a, b]).op = synOpEmpty ∧
      (regsyntaxSimplifyConcat re [a, b]).sub = [] := by
  simp [regsyntaxSimplifyConcat, ha, hb]

theorem regsyntaxSimplifyConcat_keeps_two (re x y : SynRe)
    (hx : x.op ≠ synOpEmpty) (hy : y.op ≠ synOpEmpty) :
    (regsyntaxSimplifyConcat re [x, y]).sub = [x, y] ∧
      (regsyntaxSimplifyConcat re [x, y]).op = re.op := by
  simp [regsyntaxSimplifyConcat, hx, hy]

theorem regsyntaxSimplifyConcat_drops_middle (re x y : SynRe)
    (hx : x.op ≠ synOpEmpty) (hy : y.op ≠ synOpEmpty) :
    (regsyntaxSimplifyConcat re [x, { re with op := synOpEmpty }, y]).sub = [x, y] := by
  simp [regsyntaxSimplifyConcat, hx, hy]

theorem regsyntaxSimplifyAlt_empty (re : SynRe) :
    (regsyntaxSimplifyAlt re []).op = synOpNoMatch ∧
      (regsyntaxSimplifyAlt re []).sub = [] := by
  simp [regsyntaxSimplifyAlt]

theorem regsyntaxSimplifyAlt_drop_nomatch (re x : SynRe) (hx : x.op ≠ synOpNoMatch) :
    regsyntaxSimplifyAlt re [ { re with op := synOpNoMatch }, x ] = x := by
  simp [regsyntaxSimplifyAlt, hx]

theorem regsyntaxSimplifyAlt_all_nomatch (re a b : SynRe) (ha : a.op = synOpNoMatch)
    (hb : b.op = synOpNoMatch) :
    (regsyntaxSimplifyAlt re [a, b]).op = synOpNoMatch ∧
      (regsyntaxSimplifyAlt re [a, b]).sub = [] := by
  simp [regsyntaxSimplifyAlt, ha, hb]

theorem regsyntaxSimplifyAlt_keeps_two (re x y : SynRe)
    (hx : x.op ≠ synOpNoMatch) (hy : y.op ≠ synOpNoMatch) :
    (regsyntaxSimplifyAlt re [x, y]).sub = [x, y] ∧
      (regsyntaxSimplifyAlt re [x, y]).op = re.op := by
  simp [regsyntaxSimplifyAlt, hx, hy]

/-! ==========================================================================
    3. `unicode.x` and `unicodex.x` — classification, scalars, case mapping
    ========================================================================== -/

/-- Category predicates over the runtime category code (`unicode.x:122`–`174`).
The source's `code >= 0` lower bound is automatic for `Nat`. -/
def uniIsLetterCode (cat : Nat) : Bool := decide (cat ≤ 4)
def uniIsMarkCode (cat : Nat) : Bool := decide (5 ≤ cat ∧ cat ≤ 7)
def uniIsNumberCode (cat : Nat) : Bool := decide (8 ≤ cat ∧ cat ≤ 10)
def uniIsDecimalCode (cat : Nat) : Bool := decide (cat = 8)
def uniIsPunctuationCode (cat : Nat) : Bool := decide (11 ≤ cat ∧ cat ≤ 17)
def uniIsSymbolCode (cat : Nat) : Bool := decide (18 ≤ cat ∧ cat ≤ 21)
def uniIsSeparatorCode (cat : Nat) : Bool := decide (22 ≤ cat ∧ cat ≤ 24)
def uniIsControlCode (cat : Nat) : Bool := decide (cat = 25)
def uniIsPrintableCode (cat : Nat) : Bool := decide (cat ≤ 24)
def uniIsGraphicCode (cat : Nat) : Bool := decide (cat ≤ 21 ∨ cat = 23 ∨ cat = 24)

theorem uniIsLetterCode_iff (cat : Nat) : uniIsLetterCode cat = true ↔ cat ≤ 4 := by
  simp [uniIsLetterCode]
theorem uniIsMarkCode_iff (cat : Nat) : uniIsMarkCode cat = true ↔ 5 ≤ cat ∧ cat ≤ 7 := by
  simp [uniIsMarkCode]
theorem uniIsNumberCode_iff (cat : Nat) : uniIsNumberCode cat = true ↔ 8 ≤ cat ∧ cat ≤ 10 := by
  simp [uniIsNumberCode]
theorem uniIsPunctuationCode_iff (cat : Nat) :
    uniIsPunctuationCode cat = true ↔ 11 ≤ cat ∧ cat ≤ 17 := by
  simp [uniIsPunctuationCode]
theorem uniIsSymbolCode_iff (cat : Nat) :
    uniIsSymbolCode cat = true ↔ 18 ≤ cat ∧ cat ≤ 21 := by
  simp [uniIsSymbolCode]
theorem uniIsSeparatorCode_iff (cat : Nat) :
    uniIsSeparatorCode cat = true ↔ 22 ≤ cat ∧ cat ≤ 24 := by
  simp [uniIsSeparatorCode]
theorem uniIsControlCode_iff (cat : Nat) : uniIsControlCode cat = true ↔ cat = 25 := by
  simp [uniIsControlCode]

theorem uniIsLetter_disjoint_mark (cat : Nat) :
    uniIsLetterCode cat = true → uniIsMarkCode cat = false := by
  simp [uniIsLetterCode, uniIsMarkCode]; omega

theorem uniIsLetter_disjoint_number (cat : Nat) :
    uniIsLetterCode cat = true → uniIsNumberCode cat = false := by
  simp [uniIsLetterCode, uniIsNumberCode]; omega

theorem uniIsPunctuation_disjoint_symbol (cat : Nat) :
    uniIsPunctuationCode cat = true → uniIsSymbolCode cat = false := by
  simp [uniIsPunctuationCode, uniIsSymbolCode]; omega

theorem uniIsSymbol_disjoint_separator (cat : Nat) :
    uniIsSymbolCode cat = true → uniIsSeparatorCode cat = false := by
  simp [uniIsSymbolCode, uniIsSeparatorCode]; omega

theorem uniIsPrintable_iff (cat : Nat) : uniIsPrintableCode cat = true ↔ cat ≤ 24 := by
  simp [uniIsPrintableCode]

theorem uniIsGraphic_iff (cat : Nat) :
    uniIsGraphicCode cat = true ↔ cat ≤ 21 ∨ cat = 23 ∨ cat = 24 := by
  simp [uniIsGraphicCode]

theorem uniGraphic_imp_printable (cat : Nat) :
    uniIsGraphicCode cat = true → uniIsPrintableCode cat = true := by
  unfold uniIsGraphicCode uniIsPrintableCode
  intro h
  have h' : cat ≤ 21 ∨ cat = 23 ∨ cat = 24 := by simpa using h
  simp
  omega

theorem uniPrintable_not_graphic_iff_space (cat : Nat) :
    uniIsPrintableCode cat = true ∧ uniIsGraphicCode cat = false ↔ cat = 22 := by
  unfold uniIsPrintableCode uniIsGraphicCode
  constructor
  · intro h
    have h1 : cat ≤ 24 := by simpa using h.1
    have h2 : ¬ (cat ≤ 21 ∨ cat = 23 ∨ cat = 24) := by simpa using h.2
    omega
  · intro h; subst h; simp

/-- Category names (`unicode_category_name`, `unicode.x:88`–`120`). -/
def unicodeCategoryNames : List String :=
  ["Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me", "Nd", "Nl", "No",
   "Pc", "Pd", "Ps", "Pe", "Pi", "Pf", "Po", "Sm", "Sc", "Sk", "So",
   "Zs", "Zl", "Zp", "Cc", "Cf", "Cs", "Co"]

def unicodeCategoryNameOf (code : Nat) : String :=
  unicodeCategoryNames.getD code "Cn"

theorem unicodeCategoryNames_length : unicodeCategoryNames.length = 29 := by decide

theorem unicodeCategoryNameOf_examples :
    unicodeCategoryNameOf 0 = "Lu" ∧ unicodeCategoryNameOf 8 = "Nd" ∧
    unicodeCategoryNameOf 22 = "Zs" ∧ unicodeCategoryNameOf 28 = "Co" ∧
    unicodeCategoryNameOf 29 = "Cn" ∧ unicodeCategoryNameOf 1000 = "Cn" := by decide

/-- ASCII predicates (`unicode.x:213`–`405`). -/
def uniIsAscii (c : Nat) : Bool := decide (c ≤ 127)
def uniIsAsciiUpper (c : Nat) : Bool := decide (65 ≤ c ∧ c ≤ 90)
def uniIsAsciiLower (c : Nat) : Bool := decide (97 ≤ c ∧ c ≤ 122)
def uniIsAsciiLetter (c : Nat) : Bool := decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122))
def uniIsAsciiDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)
def uniIsAsciiHexDigit (c : Nat) : Bool :=
  if 48 ≤ c ∧ c ≤ 57 then true
  else if 65 ≤ c ∧ c ≤ 70 then true
  else if 97 ≤ c ∧ c ≤ 102 then true
  else false
def uniIsAsciiAlnum (c : Nat) : Bool := uniIsAsciiLetter c || uniIsAsciiDigit c
def uniIsAsciiWhitespace (c : Nat) : Bool :=
  decide (c = 32 ∨ (9 ≤ c ∧ c ≤ 13))
def uniIsAsciiControl (c : Nat) : Bool := decide (c ≤ 31 ∨ c = 127)
def uniIsAsciiGraphic (c : Nat) : Bool := decide (33 ≤ c ∧ c ≤ 126)
def uniIsAsciiPrintable (c : Nat) : Bool := decide (32 ≤ c ∧ c ≤ 126)
def uniIsAsciiPunctuation (c : Nat) : Bool :=
  uniIsAsciiGraphic c && !(uniIsAsciiAlnum c)
def uniIsAsciiOctalDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 55)

theorem uniIsAsciiLetter_iff (c : Nat) :
    uniIsAsciiLetter c = true ↔
      (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) := by
  simp [uniIsAsciiLetter]

theorem uniIsAsciiLetter_upper_or_lower (c : Nat) :
    uniIsAsciiLetter c = (uniIsAsciiUpper c || uniIsAsciiLower c) := by
  unfold uniIsAsciiLetter uniIsAsciiUpper uniIsAsciiLower
  by_cases h1 : 65 ≤ c ∧ c ≤ 90 <;> by_cases h2 : 97 ≤ c ∧ c ≤ 122 <;> simp [h1, h2]

theorem uniIsAsciiUpper_lower_disjoint (c : Nat) :
    uniIsAsciiUpper c = true → uniIsAsciiLower c = false := by
  simp [uniIsAsciiUpper, uniIsAsciiLower]; omega

theorem uniIsAsciiHexDigit_iff (c : Nat) :
    uniIsAsciiHexDigit c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102) := by
  unfold uniIsAsciiHexDigit
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · simp [h1]
  · by_cases h2 : 65 ≤ c ∧ c ≤ 70
    · simp [h1, h2]
    · by_cases h3 : 97 ≤ c ∧ c ≤ 102
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem uniIsAsciiDigit_imp_hex (c : Nat) :
    uniIsAsciiDigit c = true → uniIsAsciiHexDigit c = true := by
  intro h
  simp [uniIsAsciiDigit] at h
  simp [uniIsAsciiHexDigit, h]

theorem uniIsAsciiAlnum_iff (c : Nat) :
    uniIsAsciiAlnum c = true ↔
      uniIsAsciiLetter c = true ∨ uniIsAsciiDigit c = true := by
  simp [uniIsAsciiAlnum, Bool.or_eq_true]

theorem uniIsAsciiWhitespace_iff (c : Nat) :
    uniIsAsciiWhitespace c = true ↔ c = 32 ∨ (9 ≤ c ∧ c ≤ 13) := by
  simp [uniIsAsciiWhitespace]

theorem uniIsAsciiWhitespace_examples :
    uniIsAsciiWhitespace 32 = true ∧ uniIsAsciiWhitespace 9 = true ∧
    uniIsAsciiWhitespace 13 = true ∧ uniIsAsciiWhitespace 10 = true ∧
    uniIsAsciiWhitespace 14 = false ∧ uniIsAsciiWhitespace 160 = false := by decide

theorem uniIsAsciiPrintable_iff (c : Nat) :
    uniIsAsciiPrintable c = true ↔ 32 ≤ c ∧ c ≤ 126 := by
  simp [uniIsAsciiPrintable]

theorem uniIsAsciiGraphic_iff (c : Nat) :
    uniIsAsciiGraphic c = true ↔ 33 ≤ c ∧ c ≤ 126 := by
  simp [uniIsAsciiGraphic]

theorem uniIsAsciiPrintable_graphic_space (c : Nat) :
    uniIsAsciiPrintable c = true ↔ uniIsAsciiGraphic c = true ∨ c = 32 := by
  unfold uniIsAsciiPrintable uniIsAsciiGraphic
  by_cases h1 : 32 ≤ c ∧ c ≤ 126 <;> by_cases h2 : 33 ≤ c ∧ c ≤ 126
  · simp [h1, h2]
  · simp [h1, h2]; omega
  · simp [h1, h2]; omega
  · simp [h1, h2]; omega

theorem uniAsciiControl_printable_complement (c : Nat) (hc : uniIsAscii c = true) :
    uniIsAsciiPrintable c = !(uniIsAsciiControl c) := by
  have hle : c ≤ 127 := by simpa [uniIsAscii] using hc
  unfold uniIsAsciiPrintable uniIsAsciiControl
  by_cases h1 : 32 ≤ c ∧ c ≤ 126
  · have h2 : ¬ (c ≤ 31 ∨ c = 127) := by omega
    simp [h1, h2]
  · have h2 : c ≤ 31 ∨ c = 127 := by omega
    simp [h1, h2]

theorem uniIsAsciiPunctuation_iff (c : Nat) :
    uniIsAsciiPunctuation c = true ↔
      uniIsAsciiGraphic c = true ∧ uniIsAsciiAlnum c = false := by
  simp [uniIsAsciiPunctuation, Bool.and_eq_true, Bool.not_eq_true]

theorem uniIsAsciiPunctuation_examples :
    uniIsAsciiPunctuation 33 = true ∧ uniIsAsciiPunctuation 126 = true ∧
    uniIsAsciiPunctuation 48 = false ∧ uniIsAsciiPunctuation 65 = false ∧
    uniIsAsciiPunctuation 97 = false ∧ uniIsAsciiPunctuation 32 = false := by decide

theorem uniIsAsciiOctalDigit_iff (c : Nat) :
    uniIsAsciiOctalDigit c = true ↔ 48 ≤ c ∧ c ≤ 55 := by
  simp [uniIsAsciiOctalDigit]

theorem uniIsAsciiOctal_imp_digit (c : Nat) :
    uniIsAsciiOctalDigit c = true → uniIsAsciiDigit c = true := by
  simp [uniIsAsciiOctalDigit, uniIsAsciiDigit]; omega

def uniAsciiToLower (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def uniAsciiToUpper (c : Nat) : Nat :=
  if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

theorem uniAsciiToLower_upper (c : Nat) (h1 : 65 ≤ c) (h2 : c ≤ 90) :
    uniAsciiToLower c = c + 32 := by simp [uniAsciiToLower, h1, h2]

theorem uniAsciiToUpper_lower (c : Nat) (h1 : 97 ≤ c) (h2 : c ≤ 122) :
    uniAsciiToUpper c = c - 32 := by simp [uniAsciiToUpper, h1, h2]

theorem uniAsciiToLower_idem (c : Nat) :
    uniAsciiToLower (uniAsciiToLower c) = uniAsciiToLower c := by
  unfold uniAsciiToLower
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have h2 : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
    rw [if_pos h, if_neg h2]
  · simp [h]

theorem uniAsciiToUpper_idem (c : Nat) :
    uniAsciiToUpper (uniAsciiToUpper c) = uniAsciiToUpper c := by
  unfold uniAsciiToUpper
  by_cases h : 97 ≤ c ∧ c ≤ 122
  · have h2 : ¬ (97 ≤ c - 32 ∧ c - 32 ≤ 122) := by omega
    rw [if_pos h, if_neg h2]
  · simp [h]

theorem uniAsciiToLower_toUpper (c : Nat) :
    uniAsciiToLower (uniAsciiToUpper c) = uniAsciiToLower c := by
  unfold uniAsciiToLower uniAsciiToUpper
  by_cases h : 97 ≤ c ∧ c ≤ 122
  · have h1 : 65 ≤ c - 32 ∧ c - 32 ≤ 90 := by omega
    have hr : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
    rw [if_pos h, if_pos h1, if_neg hr]
    omega
  · rw [if_neg h]

theorem uniAsciiToUpper_toLower (c : Nat) :
    uniAsciiToUpper (uniAsciiToLower c) = uniAsciiToUpper c := by
  unfold uniAsciiToLower uniAsciiToUpper
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have h1 : 97 ≤ c + 32 ∧ c + 32 ≤ 122 := by omega
    have hr : ¬ (97 ≤ c ∧ c ≤ 122) := by omega
    rw [if_pos h, if_pos h1, if_neg hr]
    omega
  · rw [if_neg h]

theorem uniAsciiToLower_range (c : Nat) :
    uniAsciiToLower c = c ∨ (uniAsciiToLower c = c + 32 ∧ 65 ≤ c ∧ c ≤ 90) := by
  unfold uniAsciiToLower
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · rw [if_pos h]; exact Or.inr ⟨rfl, h⟩
  · rw [if_neg h]; exact Or.inl rfl

theorem uniAsciiToLower_fixes_nonupper (c : Nat) (h : ¬ (65 ≤ c ∧ c ≤ 90)) :
    uniAsciiToLower c = c := by simp [uniAsciiToLower, h]

/-- `unicode_is_valid_scalar` (`unicode.x:287`) and `unicode_from_code`. -/
def uniIsValidScalar (code : Int) : Bool :=
  if code < 0 ∨ code > 1114111 then false
  else if 55296 ≤ code ∧ code ≤ 57343 then false
  else true

theorem uniIsValidScalar_iff (code : Int) :
    uniIsValidScalar code = true ↔
      0 ≤ code ∧ code ≤ 1114111 ∧ ¬ (55296 ≤ code ∧ code ≤ 57343) := by
  unfold uniIsValidScalar
  by_cases h1 : code < 0 ∨ code > 1114111
  · simp [h1]; omega
  · by_cases h2 : 55296 ≤ code ∧ code ≤ 57343
    · simp [h1, h2]
    · simp [h1, h2]; omega

theorem uniIsValidScalar_boundaries :
    uniIsValidScalar 0 = true ∧ uniIsValidScalar 1114111 = true ∧
    uniIsValidScalar 55295 = true ∧ uniIsValidScalar 57344 = true ∧
    uniIsValidScalar (-1) = false ∧ uniIsValidScalar 55296 = false ∧
    uniIsValidScalar 57343 = false ∧ uniIsValidScalar 1114112 = false := by decide

def uniFromCode (code : Int) : Option Nat :=
  if uniIsValidScalar code = true then some code.toNat else none

theorem uniFromCode_some_iff (code : Int) (n : Nat) :
    uniFromCode code = some n ↔ uniIsValidScalar code = true ∧ code.toNat = n := by
  unfold uniFromCode
  by_cases h : uniIsValidScalar code = true
  · simp [h]
  · simp [h]

theorem uniFromCode_invalid_none (code : Int) (h : uniIsValidScalar code = false) :
    uniFromCode code = none := by
  simp [uniFromCode, h]

theorem uniFromCode_valid_bounds (code : Int) (h : uniIsValidScalar code = true) :
    0 ≤ code ∧ code ≤ 1114111 := by
  have := (uniIsValidScalar_iff code).mp h
  omega

theorem uniFromCode_roundtrip (code : Int) (h : uniIsValidScalar code = true) :
    uniFromCode code = some code.toNat := by
  simp [uniFromCode, h]

theorem uniFromCode_of_valid_nat (n : Nat) (h1 : n ≤ 1114111)
    (h2 : ¬ (55296 ≤ n ∧ n ≤ 57343)) :
    uniFromCode (n : Int) = some n := by
  have hv : uniIsValidScalar (n : Int) = true := by
    apply (uniIsValidScalar_iff (n : Int)).mpr
    omega
  simp [uniFromCode, hv]

/-- `unicode_to_title` (`unicode.x:341`) with the fallback `to_upper` left as a
parameter. -/
def uniTitleModel (toUpper : Nat → Nat) (code : Nat) : Nat :=
  if 0x1C4 ≤ code ∧ code ≤ 0x1C6 then 0x1C5
  else if 0x1C7 ≤ code ∧ code ≤ 0x1C9 then 0x1C8
  else if 0x1CA ≤ code ∧ code ≤ 0x1CC then 0x1CB
  else if 0x1F1 ≤ code ∧ code ≤ 0x1F3 then 0x1F2
  else if (0x10D0 ≤ code ∧ code ≤ 0x10FA) ∨ (0x10FD ≤ code ∧ code ≤ 0x10FF) then code
  else if 0x1F80 ≤ code ∧ code ≤ 0x1F87 then code + 8
  else if 0x1F90 ≤ code ∧ code ≤ 0x1F97 then code + 8
  else if 0x1FA0 ≤ code ∧ code ≤ 0x1FA7 then code + 8
  else if code = 0x1FB3 then 0x1FBC
  else if code = 0x1FC3 then 0x1FCC
  else if code = 0x1FF3 then 0x1FFC
  else toUpper code

theorem uniTitleModel_digraph1 (u : Nat → Nat) (code : Nat)
    (h1 : 0x1C4 ≤ code) (h2 : code ≤ 0x1C6) :
    uniTitleModel u code = 0x1C5 := by simp [uniTitleModel, h1, h2]

theorem uniTitleModel_digraph2 (u : Nat → Nat) (code : Nat)
    (h1 : 0x1C7 ≤ code) (h2 : code ≤ 0x1C9) :
    uniTitleModel u code = 0x1C8 := by
  have hnot : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6) := by omega
  simp [uniTitleModel, hnot, h1, h2]

theorem uniTitleModel_digraph3 (u : Nat → Nat) (code : Nat)
    (h1 : 0x1CA ≤ code) (h2 : code ≤ 0x1CC) :
    uniTitleModel u code = 0x1CB := by
  have hn1 : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6) := by omega
  have hn2 : ¬ (0x1C7 ≤ code ∧ code ≤ 0x1C9) := by omega
  simp [uniTitleModel, hn1, hn2, h1, h2]

theorem uniTitleModel_georgian (u : Nat → Nat) (code : Nat)
    (hge : 0x10D0 ≤ code) (hle : code ≤ 0x10FF)
    (hgap : ¬ (0x10FB ≤ code ∧ code ≤ 0x10FC)) :
    uniTitleModel u code = code := by
  have hn1 : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6) := by omega
  have hn2 : ¬ (0x1C7 ≤ code ∧ code ≤ 0x1C9) := by omega
  have hn3 : ¬ (0x1CA ≤ code ∧ code ≤ 0x1CC) := by omega
  have hn4 : ¬ (0x1F1 ≤ code ∧ code ≤ 0x1F3) := by omega
  have hg : (0x10D0 ≤ code ∧ code ≤ 0x10FA) ∨ (0x10FD ≤ code ∧ code ≤ 0x10FF) := by omega
  simp [uniTitleModel, hn1, hn2, hn3, hn4, hg]

theorem uniTitleModel_greek_1F80 (u : Nat → Nat) (code : Nat)
    (h1 : 0x1F80 ≤ code) (h2 : code ≤ 0x1F87) :
    uniTitleModel u code = code + 8 := by
  have hn1 : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6) := by omega
  have hn2 : ¬ (0x1C7 ≤ code ∧ code ≤ 0x1C9) := by omega
  have hn3 : ¬ (0x1CA ≤ code ∧ code ≤ 0x1CC) := by omega
  have hn4 : ¬ (0x1F1 ≤ code ∧ code ≤ 0x1F3) := by omega
  have hng : ¬ ((0x10D0 ≤ code ∧ code ≤ 0x10FA) ∨ (0x10FD ≤ code ∧ code ≤ 0x10FF)) := by omega
  simp [uniTitleModel, hn1, hn2, hn3, hn4, hng, h1, h2]

theorem uniTitleModel_greek_1F90 (u : Nat → Nat) (code : Nat)
    (h1 : 0x1F90 ≤ code) (h2 : code ≤ 0x1F97) :
    uniTitleModel u code = code + 8 := by
  have hn1 : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6) := by omega
  have hn2 : ¬ (0x1C7 ≤ code ∧ code ≤ 0x1C9) := by omega
  have hn3 : ¬ (0x1CA ≤ code ∧ code ≤ 0x1CC) := by omega
  have hn4 : ¬ (0x1F1 ≤ code ∧ code ≤ 0x1F3) := by omega
  have hng : ¬ ((0x10D0 ≤ code ∧ code ≤ 0x10FA) ∨ (0x10FD ≤ code ∧ code ≤ 0x10FF)) := by omega
  have hn5 : ¬ (0x1F80 ≤ code ∧ code ≤ 0x1F87) := by omega
  simp [uniTitleModel, hn1, hn2, hn3, hn4, hng, hn5, h1, h2]

theorem uniTitleModel_greek_1FA0 (u : Nat → Nat) (code : Nat)
    (h1 : 0x1FA0 ≤ code) (h2 : code ≤ 0x1FA7) :
    uniTitleModel u code = code + 8 := by
  have hn1 : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6) := by omega
  have hn2 : ¬ (0x1C7 ≤ code ∧ code ≤ 0x1C9) := by omega
  have hn3 : ¬ (0x1CA ≤ code ∧ code ≤ 0x1CC) := by omega
  have hn4 : ¬ (0x1F1 ≤ code ∧ code ≤ 0x1F3) := by omega
  have hng : ¬ ((0x10D0 ≤ code ∧ code ≤ 0x10FA) ∨ (0x10FD ≤ code ∧ code ≤ 0x10FF)) := by omega
  have hn5 : ¬ (0x1F80 ≤ code ∧ code ≤ 0x1F87) := by omega
  have hn6 : ¬ (0x1F90 ≤ code ∧ code ≤ 0x1F97) := by omega
  simp [uniTitleModel, hn1, hn2, hn3, hn4, hng, hn5, hn6, h1, h2]

theorem uniTitleModel_specials (u : Nat → Nat) :
    uniTitleModel u 0x1FB3 = 0x1FBC ∧
    uniTitleModel u 0x1FC3 = 0x1FCC ∧
    uniTitleModel u 0x1FF3 = 0x1FFC := by
  simp [uniTitleModel]

theorem uniTitleModel_default (u : Nat → Nat) (code : Nat)
    (h1 : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6))
    (h2 : ¬ (0x1C7 ≤ code ∧ code ≤ 0x1C9))
    (h3 : ¬ (0x1CA ≤ code ∧ code ≤ 0x1CC))
    (h4 : ¬ (0x1F1 ≤ code ∧ code ≤ 0x1F3))
    (hg : ¬ ((0x10D0 ≤ code ∧ code ≤ 0x10FA) ∨ (0x10FD ≤ code ∧ code ≤ 0x10FF)))
    (h5 : ¬ (0x1F80 ≤ code ∧ code ≤ 0x1F87))
    (h6 : ¬ (0x1F90 ≤ code ∧ code ≤ 0x1F97))
    (h7 : ¬ (0x1FA0 ≤ code ∧ code ≤ 0x1FA7))
    (h8 : code ≠ 0x1FB3) (h9 : code ≠ 0x1FC3) (h10 : code ≠ 0x1FF3) :
    uniTitleModel u code = u code := by
  simp [uniTitleModel, h1, h2, h3, h4, hg, h5, h6, h7, h8, h9, h10]

theorem uniTitleModel_ascii_fallback (u : Nat → Nat) (code : Nat) (h : code < 0x1C4) :
    uniTitleModel u code = u code := by
  have h1 : ¬ (0x1C4 ≤ code ∧ code ≤ 0x1C6) := by omega
  have h2 : ¬ (0x1C7 ≤ code ∧ code ≤ 0x1C9) := by omega
  have h3 : ¬ (0x1CA ≤ code ∧ code ≤ 0x1CC) := by omega
  have h4 : ¬ (0x1F1 ≤ code ∧ code ≤ 0x1F3) := by omega
  have hg : ¬ ((0x10D0 ≤ code ∧ code ≤ 0x10FA) ∨ (0x10FD ≤ code ∧ code ≤ 0x10FF)) := by omega
  have h5 : ¬ (0x1F80 ≤ code ∧ code ≤ 0x1F87) := by omega
  have h6 : ¬ (0x1F90 ≤ code ∧ code ≤ 0x1F97) := by omega
  have h7 : ¬ (0x1FA0 ≤ code ∧ code ≤ 0x1FA7) := by omega
  have h8 : code ≠ 0x1FB3 := by omega
  have h9 : code ≠ 0x1FC3 := by omega
  have h10 : code ≠ 0x1FF3 := by omega
  exact uniTitleModel_default u code h1 h2 h3 h4 hg h5 h6 h7 h8 h9 h10

/-- `unicode_to_title_text` (`unicode.x:361`) as a scalar-list map. -/
def uniTitleTextModel (u : Nat → Nat) : List Nat → List Nat :=
  List.map (uniTitleModel u)

theorem uniTitleTextModel_length (u : Nat → Nat) (s : List Nat) :
    (uniTitleTextModel u s).length = s.length := by
  simp [uniTitleTextModel]

theorem uniTitleTextModel_nil (u : Nat → Nat) : uniTitleTextModel u [] = [] := rfl

/-- `unicode_simple_fold` (`unicode.x:301`). The non-ASCII branch calls the
runtime case-fold + lowercase fallback; it is left abstract here as
`nonAsciiFold`. The ASCII branch is modelled exactly. -/
def uniSimpleFoldModel (nonAsciiFold : Nat → Nat) (code : Nat) : Nat :=
  if code < 128 then
    if 65 ≤ code ∧ code ≤ 90 then code + 32 else code
  else nonAsciiFold code

theorem uniSimpleFoldModel_upper (nonAsciiFold : Nat → Nat) (c : Nat)
    (h1 : 65 ≤ c) (h2 : c ≤ 90) :
    uniSimpleFoldModel nonAsciiFold c = c + 32 := by
  have hlt : c < 128 := by omega
  simp [uniSimpleFoldModel, hlt, h1, h2]

theorem uniSimpleFoldModel_lower (nonAsciiFold : Nat → Nat) (c : Nat)
    (h1 : 97 ≤ c) (h2 : c ≤ 122) :
    uniSimpleFoldModel nonAsciiFold c = c := by
  have hlt : c < 128 := by omega
  have hn : ¬ (65 ≤ c ∧ c ≤ 90) := by omega
  simp [uniSimpleFoldModel, hlt, hn]

theorem uniSimpleFoldModel_ascii_other (nonAsciiFold : Nat → Nat) (c : Nat)
    (hlt : c < 128) (hn : ¬ (65 ≤ c ∧ c ≤ 90)) :
    uniSimpleFoldModel nonAsciiFold c = c := by
  simp [uniSimpleFoldModel, hlt, hn]

theorem uniSimpleFoldModel_nonascii (nonAsciiFold : Nat → Nat) (c : Nat)
    (h : 128 ≤ c) :
    uniSimpleFoldModel nonAsciiFold c = nonAsciiFold c := by
  have hnot : ¬ c < 128 := by omega
  simp [uniSimpleFoldModel, hnot]

theorem uniSimpleFoldModel_idem_ascii (nonAsciiFold : Nat → Nat) (c : Nat) (hc : c < 128) :
    uniSimpleFoldModel nonAsciiFold (uniSimpleFoldModel nonAsciiFold c) =
      uniSimpleFoldModel nonAsciiFold c := by
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · rw [uniSimpleFoldModel_upper nonAsciiFold c h.1 h.2]
    exact uniSimpleFoldModel_ascii_other nonAsciiFold (c + 32) (by omega) (by omega)
  · rw [uniSimpleFoldModel_ascii_other nonAsciiFold c hc h]
    exact uniSimpleFoldModel_ascii_other nonAsciiFold c hc h

/-- `unicode_equal_fold` (`unicode.x:322`) on scalar lists. -/
def uniEqualFoldList (fold : Nat → Nat) : List Nat → List Nat → Bool
  | [], [] => true
  | x :: xs, y :: ys => decide (fold x = fold y) && uniEqualFoldList fold xs ys
  | [], _ :: _ => false
  | _ :: _, [] => false

theorem uniEqualFoldList_nil (fold : Nat → Nat) :
    uniEqualFoldList fold [] [] = true := rfl

theorem uniEqualFoldList_nil_left (fold : Nat → Nat) (y : Nat) (ys : List Nat) :
    uniEqualFoldList fold [] (y :: ys) = false := rfl

theorem uniEqualFoldList_nil_right (fold : Nat → Nat) (x : Nat) (xs : List Nat) :
    uniEqualFoldList fold (x :: xs) [] = false := rfl

theorem uniEqualFoldList_length_eq (fold : Nat → Nat) (a b : List Nat)
    (h : uniEqualFoldList fold a b = true) : a.length = b.length := by
  induction a generalizing b with
  | nil => cases b <;> simp [uniEqualFoldList] at h; rfl
  | cons x xs ih =>
      cases b with
      | nil => simp [uniEqualFoldList] at h
      | cons y ys =>
          simp [uniEqualFoldList, Bool.and_eq_true, decide_eq_true_eq] at h
          rw [List.length_cons, List.length_cons, ih ys h.2]

theorem uniEqualFoldList_refl (fold : Nat → Nat) (a : List Nat) :
    uniEqualFoldList fold a a = true := by
  induction a with
  | nil => rfl
  | cons x xs ih => simp [uniEqualFoldList, ih]

theorem uniEqualFoldList_symm (fold : Nat → Nat) (a b : List Nat)
    (h : uniEqualFoldList fold a b = true) :
    uniEqualFoldList fold b a = true := by
  induction a generalizing b with
  | nil => cases b <;> simp [uniEqualFoldList] at h ⊢
  | cons x xs ih =>
      cases b with
      | nil => simp [uniEqualFoldList] at h
      | cons y ys =>
          simp only [uniEqualFoldList, Bool.and_eq_true, decide_eq_true_eq] at h ⊢
          constructor
          · exact h.1.symm
          · exact ih ys h.2

theorem uniEqualFoldList_trans (fold : Nat → Nat) (a b c : List Nat)
    (hab : uniEqualFoldList fold a b = true)
    (hbc : uniEqualFoldList fold b c = true) :
    uniEqualFoldList fold a c = true := by
  induction a generalizing b c with
  | nil =>
      cases b <;> cases c <;> simp [uniEqualFoldList] at hab hbc ⊢
  | cons x xs ih =>
      cases b with
      | nil => simp [uniEqualFoldList] at hab
      | cons y ys =>
          cases c with
          | nil => simp [uniEqualFoldList] at hbc
          | cons z zs =>
              simp only [uniEqualFoldList, Bool.and_eq_true, decide_eq_true_eq] at hab hbc ⊢
              constructor
              · exact Eq.trans hab.1 hbc.1
              · exact ih ys zs hab.2 hbc.2

theorem uniEqualFoldList_examples :
    uniEqualFoldList (uniSimpleFoldModel (fun x => x)) [65, 66, 67] [97, 98, 99] = true ∧
    uniEqualFoldList (uniSimpleFoldModel (fun x => x)) [65] [97, 98] = false ∧
    uniEqualFoldList (uniSimpleFoldModel (fun x => x)) [65] [98] = false := by decide

/-- `unicode_is_blank` (`unicode.x:443`). -/
def uniIsBlankModel (cat code : Nat) : Bool :=
  if code = 9 ∨ code = 32 then true else decide (cat = 22)

theorem uniIsBlank_tab (cat : Nat) : uniIsBlankModel cat 9 = true := by simp [uniIsBlankModel]
theorem uniIsBlank_space (cat : Nat) : uniIsBlankModel cat 32 = true := by simp [uniIsBlankModel]
theorem uniIsBlank_category (cat code : Nat) (c9 : code ≠ 9) (c32 : code ≠ 32) :
    uniIsBlankModel cat code = decide (cat = 22) := by simp [uniIsBlankModel, c9, c32]

/-- `unicodex_to` (`unicodex.x:19`): case 1 = lowercase, case 2 = titlecase,
anything else = uppercase. -/
def unicodexTo {α : Type} (upper lower title : α) (caseVal : Nat) : α :=
  if caseVal = 1 then lower
  else if caseVal = 2 then title
  else upper

theorem unicodexTo_upper {α : Type} (u l t : α) : unicodexTo u l t 0 = u := by
  simp [unicodexTo]
theorem unicodexTo_lower {α : Type} (u l t : α) : unicodexTo u l t 1 = l := by
  simp [unicodexTo]
theorem unicodexTo_title {α : Type} (u l t : α) : unicodexTo u l t 2 = t := by
  simp [unicodexTo]
theorem unicodexTo_other {α : Type} (u l t : α) (n : Nat)
    (h1 : n ≠ 1) (h2 : n ≠ 2) : unicodexTo u l t n = u := by
  simp [unicodexTo, h1, h2]


/-! ==========================================================================
    4. `unicode_casetables.x` — case-range search, deltas, table lookup
    ========================================================================== -/

structure CaseRangeModel where
  lo : Int
  hi : Int
  upper : Int
  lower : Int
  title : Int
  deriving Repr

/-- `unicode_casetables_bisect` (`unicode_casetables.x:91`), fuel-indexed
version of the binary search over `hi`. -/
def caseBisectFuel (get : Nat → CaseRangeModel) (code : Int) :
    Nat → Nat → Nat → Nat
  | 0, low, _ => low
  | fuel + 1, low, high =>
      if low < high then
        let mid := low + (high - low) / 2
        if (get mid).hi < code then
          caseBisectFuel get code fuel (mid + 1) high
        else
          caseBisectFuel get code fuel low mid
      else low

def caseBisect (get : Nat → CaseRangeModel) (n : Nat) (code : Int) : Nat :=
  caseBisectFuel get code (n + 1) 0 n

theorem caseBisectFuel_spec (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi ≤ (get j).hi) :
    ∀ fuel low high, low ≤ high → high ≤ n → high - low ≤ fuel →
    (∀ i, i < low → i < n → (get i).hi < code) →
    (∀ i, high ≤ i → i < n → code ≤ (get i).hi) →
    let r := caseBisectFuel get code fuel low high
    (∀ i, i < r → i < n → (get i).hi < code) ∧
    (∀ i, r ≤ i → i < n → code ≤ (get i).hi) := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hlo hhi hfuel hbefore hafter
      have heq : low = high := by omega
      subst heq
      exact ⟨hbefore, hafter⟩
  | succ f ih =>
      intro low high hlo hhi hfuel hbefore hafter
      unfold caseBisectFuel
      by_cases hlt : low < high
      · simp only [hlt, if_true]
        have hdiffpos : 0 < high - low := by omega
        have hdiv : (high - low) / 2 < high - low :=
          Nat.div_lt_self hdiffpos (by decide)
        have hmid_lt : low + (high - low) / 2 < high := by omega
        have hmid_ge : low ≤ low + (high - low) / 2 := by omega
        by_cases hcase : (get (low + (high - low) / 2)).hi < code
        · simp only [hcase, if_true]
          apply ih (low + (high - low) / 2 + 1) high
          · omega
          · exact hhi
          · omega
          · intro i hiL hiN
            have hile : i ≤ low + (high - low) / 2 := by omega
            by_cases heq : i = low + (high - low) / 2
            · subst heq; exact hcase
            · have hltmid : i < low + (high - low) / 2 := by omega
              have h1 : (get i).hi ≤ (get (low + (high - low) / 2)).hi :=
                hsorted i _ hltmid (by omega)
              omega
          · exact hafter
        · have hge : ¬ (get (low + (high - low) / 2)).hi < code := hcase
          have hcodele : code ≤ (get (low + (high - low) / 2)).hi := by omega
          simp only [hcase, if_false]
          apply ih low (low + (high - low) / 2)
          · omega
          · omega
          · omega
          · exact hbefore
          · intro i hiM hiN
            by_cases hH : high ≤ i
            · exact hafter i hH hiN
            · have hleHigh : i < high := by omega
              by_cases heq : i = low + (high - low) / 2
              · subst heq; exact hcodele
              · have hgt : low + (high - low) / 2 < i := by omega
                have h1 : (get (low + (high - low) / 2)).hi ≤ (get i).hi :=
                  hsorted _ i hgt hiN
                omega
      · simp only [hlt, if_false]
        have heq : low = high := by omega
        have hb : ∀ i, i < low → i < n → (get i).hi < code := hbefore
        have ha : ∀ i, low ≤ i → i < n → code ≤ (get i).hi := by
          intro i hi _
          exact hafter i (by omega) ‹_›
        exact ⟨hb, ha⟩

theorem caseBisectFuel_le_high (get : Nat → CaseRangeModel) (code : Int) :
    ∀ fuel low high, low ≤ high → caseBisectFuel get code fuel low high ≤ high := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hle
      simp [caseBisectFuel]
      exact hle
  | succ f ih =>
      intro low high hle
      unfold caseBisectFuel
      by_cases hlt : low < high
      · simp only [hlt, if_true]
        have hdiff : 0 < high - low := by omega
        have hdiv : (high - low) / 2 < high - low :=
          Nat.div_lt_self hdiff (by decide)
        have hmid : low + (high - low) / 2 < high := by omega
        by_cases hc : (get (low + (high - low) / 2)).hi < code
        · simp only [hc, if_true]
          exact ih (low + (high - low) / 2 + 1) high (by omega)
        · simp only [hc, if_false]
          have h1 := ih low (low + (high - low) / 2) (by omega)
          omega
      · simp only [hlt, if_false]
        omega

theorem caseBisect_spec (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi ≤ (get j).hi) :
    (∀ i, i < caseBisect get n code → i < n → (get i).hi < code) ∧
    (∀ i, caseBisect get n code ≤ i → i < n → code ≤ (get i).hi) ∧
    caseBisect get n code ≤ n := by
  have h := caseBisectFuel_spec get n code hsorted (n + 1) 0 n (by omega) (by omega)
    (by omega) (by intro i hi; omega) (by intro i hi; omega)
  refine ⟨h.1, h.2, ?_⟩
  unfold caseBisect
  exact caseBisectFuel_le_high get code (n + 1) 0 n (by omega)

theorem caseBisect_le_of_hi_ge (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi ≤ (get j).hi)
    (i : Nat) (hiN : i < n) (hcode : code ≤ (get i).hi) :
    caseBisect get n code ≤ i := by
  have h := caseBisect_spec get n code hsorted
  by_cases hle : caseBisect get n code ≤ i
  · exact hle
  · exfalso
    have hlt : i < caseBisect get n code := by omega
    have hlt2 := h.1 i hlt hiN
    omega

theorem caseBisect_eq_n_iff (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi ≤ (get j).hi) :
    caseBisect get n code = n ↔ ∀ i, i < n → (get i).hi < code := by
  constructor
  · intro hn i hi
    have h := caseBisect_spec get n code hsorted
    have := h.1 i (by omega) hi
    exact this
  · intro hall
    have hle := (caseBisect_spec get n code hsorted).2.2
    by_cases heq : caseBisect get n code = n
    · exact heq
    · exfalso
      have hlt : caseBisect get n code < n := by omega
      have h2 := (caseBisect_spec get n code hsorted).2.1 (caseBisect get n code) (Nat.le_refl _) hlt
      have h1 := hall (caseBisect get n code) hlt
      omega

theorem caseBisect_index_hi (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi ≤ (get j).hi)
    (hlt : caseBisect get n code < n) :
    code ≤ (get (caseBisect get n code)).hi := by
  exact (caseBisect_spec get n code hsorted).2.1 (caseBisect get n code) (Nat.le_refl _) hlt

/-- `unicode_casetables_case_delta` single-range body
(`unicode_casetables.x:110`–`134`). -/
def caseDeltaOfRange (r : CaseRangeModel) (code : Int) (which : Nat) : Int :=
  if r.lo > code then 0
  else if r.lo = r.hi then
    if code ≠ r.lo then 0
    else if which = 0 then r.upper
    else if which = 1 then r.lower
    else r.title
  else if which = 0 then
    if r.upper = 1114112 then
      if (code - r.lo) % 2 = 0 then 0 else r.lower
    else r.upper
  else if which = 1 then
    if r.lower = 1114112 then
      if (code - r.lo) % 2 = 0 then r.lower else 0
    else r.lower
  else r.title

/-- `unicode_casetables_case_delta` (`unicode_casetables.x:105`). -/
def caseDelta (get : Nat → CaseRangeModel) (n : Nat) (code : Int) (which : Nat) : Int :=
  let index := caseBisect get n code
  if index ≥ n then 0
  else
    let r := get index
    if r.lo > code then 0
    else caseDeltaOfRange r code which

theorem caseDeltaOfRange_before (r : CaseRangeModel) (code : Int) (which : Nat)
    (h : r.lo > code) :
    caseDeltaOfRange r code which = 0 := by
  simp [caseDeltaOfRange, h]

theorem caseDeltaOfRange_singleton_hit (r : CaseRangeModel) (which : Nat)
    (hs : r.lo = r.hi) :
    caseDeltaOfRange r r.lo which =
      (if which = 0 then r.upper else if which = 1 then r.lower else r.title) := by
  unfold caseDeltaOfRange
  have h1 : ¬ r.lo > r.lo := by omega
  have h2 : ¬ r.lo ≠ r.lo := by omega
  rw [if_neg h1, if_pos hs, if_neg h2]

theorem caseDeltaOfRange_singleton_miss (r : CaseRangeModel) (code : Int) (which : Nat)
    (hs : r.lo = r.hi) (hne : code ≠ r.lo) :
    caseDeltaOfRange r code which = 0 := by
  unfold caseDeltaOfRange
  by_cases hgt : r.lo > code
  · rw [if_pos hgt]
  · rw [if_neg hgt, if_pos hs, if_pos hne]

theorem caseDeltaOfRange_singleton_upper (r : CaseRangeModel)
    (hs : r.lo = r.hi) :
    caseDeltaOfRange r r.lo 0 = r.upper := by
  rw [caseDeltaOfRange_singleton_hit r 0 hs]; simp

theorem caseDeltaOfRange_singleton_lower (r : CaseRangeModel)
    (hs : r.lo = r.hi) :
    caseDeltaOfRange r r.lo 1 = r.lower := by
  rw [caseDeltaOfRange_singleton_hit r 1 hs]; simp

theorem caseDeltaOfRange_singleton_title (r : CaseRangeModel)
    (hs : r.lo = r.hi) :
    caseDeltaOfRange r r.lo 2 = r.title := by
  rw [caseDeltaOfRange_singleton_hit r 2 hs]; simp

theorem caseDeltaOfRange_upper_normal (r : CaseRangeModel) (code : Int)
    (hlt : r.lo < r.hi) (hlo : ¬ r.lo > code)
    (hnot : r.upper ≠ 1114112) :
    caseDeltaOfRange r code 0 = r.upper := by
  unfold caseDeltaOfRange
  have hne : ¬ r.lo = r.hi := by omega
  simp [hlo, hne, hnot]

theorem caseDeltaOfRange_lower_normal (r : CaseRangeModel) (code : Int)
    (hlt : r.lo < r.hi) (hlo : ¬ r.lo > code)
    (hnot : r.lower ≠ 1114112) :
    caseDeltaOfRange r code 1 = r.lower := by
  unfold caseDeltaOfRange
  have hne : ¬ r.lo = r.hi := by omega
  simp [hlo, hne, hnot]

theorem caseDeltaOfRange_title (r : CaseRangeModel) (code : Int) (which : Nat)
    (hlt : r.lo < r.hi) (hlo : ¬ r.lo > code) (hw : which ≠ 0) (hw1 : which ≠ 1) :
    caseDeltaOfRange r code which = r.title := by
  unfold caseDeltaOfRange
  have hne : ¬ r.lo = r.hi := by omega
  simp [hlo, hne, hw, hw1]

theorem caseDeltaOfRange_upper_parity_even (r : CaseRangeModel) (code : Int)
    (hlt : r.lo < r.hi) (hlo : ¬ r.lo > code)
    (hup : r.upper = 1114112) (heven : (code - r.lo) % 2 = 0) :
    caseDeltaOfRange r code 0 = 0 := by
  unfold caseDeltaOfRange
  have hne : ¬ r.lo = r.hi := by omega
  simp [hlo, hne, hup, heven]

theorem caseDeltaOfRange_upper_parity_odd (r : CaseRangeModel) (code : Int)
    (hlt : r.lo < r.hi) (hlo : ¬ r.lo > code)
    (hup : r.upper = 1114112) (hodd : (code - r.lo) % 2 ≠ 0) :
    caseDeltaOfRange r code 0 = r.lower := by
  unfold caseDeltaOfRange
  have hne : ¬ r.lo = r.hi := by omega
  simp [hlo, hne, hup, hodd]

theorem caseDeltaOfRange_lower_parity_even (r : CaseRangeModel) (code : Int)
    (hlt : r.lo < r.hi) (hlo : ¬ r.hi < code) (hlo' : ¬ r.lo > code)
    (hlow : r.lower = 1114112) (heven : (code - r.lo) % 2 = 0) :
    caseDeltaOfRange r code 1 = r.lower := by
  unfold caseDeltaOfRange
  have hne : ¬ r.lo = r.hi := by omega
  simp [hlo', hne, hlow, heven]

theorem caseDeltaOfRange_lower_parity_odd (r : CaseRangeModel) (code : Int)
    (hlt : r.lo < r.hi) (hlo' : ¬ r.lo > code)
    (hlow : r.lower = 1114112) (hodd : (code - r.lo) % 2 ≠ 0) :
    caseDeltaOfRange r code 1 = 0 := by
  unfold caseDeltaOfRange
  have hne : ¬ r.lo = r.hi := by omega
  simp [hlo', hne, hlow, hodd]

theorem caseDelta_of_index (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (which : Nat) (idx : Nat) (hidx : caseBisect get n code = idx)
    (hlt : idx < n) (hlo : ¬ (get idx).lo > code) :
    caseDelta get n code which = caseDeltaOfRange (get idx) code which := by
  unfold caseDelta
  rw [hidx]
  have hnot : ¬ idx ≥ n := by omega
  simp [hnot, hlo]

theorem caseDelta_zero_when_all_below (get : Nat → CaseRangeModel) (n : Nat)
    (code : Int) (which : Nat)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi ≤ (get j).hi)
    (hall : ∀ i, i < n → (get i).hi < code) :
    caseDelta get n code which = 0 := by
  unfold caseDelta
  have hn : caseBisect get n code = n :=
    (caseBisect_eq_n_iff get n code hsorted).mpr hall
  rw [hn]
  simp

/-- `unicode_casetables_apply_case` (`unicode_casetables.x:137`). -/
def caseApply (get : Nat → CaseRangeModel) (n : Nat) (code : Int) (which : Nat) : Int :=
  let delta := caseDelta get n code which
  let result := code + delta
  if result < 0 ∨ result > 1114111 then code else result

theorem caseApply_bounds (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (which : Nat) (h1 : 0 ≤ code) (h2 : code ≤ 1114111) :
    0 ≤ caseApply get n code which ∧ caseApply get n code which ≤ 1114111 := by
  constructor <;>
    (unfold caseApply; dsimp only; split <;> omega)

theorem caseApply_no_delta (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (which : Nat) (h : caseDelta get n code which = 0) :
    caseApply get n code which = code := by
  unfold caseApply
  rw [h]
  dsimp only
  split <;> omega

theorem caseApply_out_of_range (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (which : Nat)
    (h : code + caseDelta get n code which < 0 ∨
         1114111 < code + caseDelta get n code which) :
    caseApply get n code which = code := by
  unfold caseApply
  dsimp only
  exact if_pos h

theorem caseApply_in_range (get : Nat → CaseRangeModel) (n : Nat) (code : Int)
    (which : Nat)
    (h0 : ¬ (code + caseDelta get n code which < 0))
    (hmax : ¬ (code + caseDelta get n code which > 1114111)) :
    caseApply get n code which = code + caseDelta get n code which := by
  unfold caseApply
  dsimp only
  have hcond : ¬ (code + caseDelta get n code which < 0 ∨
      code + caseDelta get n code which > 1114111) := by omega
  exact if_neg hcond

/-- `unicode_casetables_special_to_upper/lower/title`
(`unicode_casetables.x:146`–`162`). -/
def caseSpecialTo (get : Nat → CaseRangeModel) (n : Nat)
    (fallback : Int → Int) (code : Int) (which : Nat) : Int :=
  let r := caseApply get n code which
  if r ≠ code then r else fallback code

theorem caseSpecialTo_changed (get : Nat → CaseRangeModel) (n : Nat)
    (fallback : Int → Int) (code : Int) (which : Nat)
    (h : caseApply get n code which ≠ code) :
    caseSpecialTo get n fallback code which = caseApply get n code which := by
  simp [caseSpecialTo, h]

theorem caseSpecialTo_unchanged (get : Nat → CaseRangeModel) (n : Nat)
    (fallback : Int → Int) (code : Int) (which : Nat)
    (h : caseApply get n code which = code) :
    caseSpecialTo get n fallback code which = fallback code := by
  simp [caseSpecialTo, h]

theorem caseSpecialTo_zero_delta (get : Nat → CaseRangeModel) (n : Nat)
    (fallback : Int → Int) (code : Int) (which : Nat)
    (h : caseDelta get n code which = 0) :
    caseSpecialTo get n fallback code which = fallback code := by
  apply caseSpecialTo_unchanged
  exact caseApply_no_delta get n code which h

/-- `unicode_casetables_lookup` (`unicode_casetables.x:259`) over key/value
pairs (the source stores two-element lists). -/
def tableLookup : List (String × String) → String → Option String
  | [], _ => none
  | (k, v) :: rest, key =>
      if k = key then some v else tableLookup rest key

theorem tableLookup_nil (key : String) : tableLookup [] key = none := rfl

theorem tableLookup_head_hit (k v : String) (rest : List (String × String)) (key : String)
    (h : k = key) :
    tableLookup ((k, v) :: rest) key = some v := by
  simp [tableLookup, h]

theorem tableLookup_head_miss (k v : String) (rest : List (String × String)) (key : String)
    (h : k ≠ key) :
    tableLookup ((k, v) :: rest) key = tableLookup rest key := by
  simp [tableLookup, h]

theorem tableLookup_some_mem (table : List (String × String)) (key v : String)
    (h : tableLookup table key = some v) :
    ∃ p ∈ table, p.1 = key ∧ p.2 = v := by
  induction table with
  | nil => simp [tableLookup] at h
  | cons p rest ih =>
      obtain ⟨k, w⟩ := p
      unfold tableLookup at h
      by_cases hk : k = key
      · simp [hk] at h
        exact ⟨(k, w), List.mem_cons_self, hk, h⟩
      · simp [hk] at h
        obtain ⟨q, hq, hqk, hqw⟩ := ih h
        exact ⟨q, List.mem_cons_of_mem _ hq, hqk, hqw⟩

theorem tableLookup_none_iff (table : List (String × String)) (key : String) :
    tableLookup table key = none ↔ ∀ p ∈ table, p.1 ≠ key := by
  induction table with
  | nil => simp [tableLookup]
  | cons p rest ih =>
      obtain ⟨k, w⟩ := p
      unfold tableLookup
      by_cases hk : k = key
      · simp [hk]
      · simp [hk, ih]

theorem tableLookup_some_iff_mem (table : List (String × String)) (key : String)
    (h : ∃ p ∈ table, p.1 = key) :
    ∃ v, tableLookup table key = some v := by
  by_cases hex : ∃ v, tableLookup table key = some v
  · exact hex
  · exfalso
    have hn : tableLookup table key = none := by
      cases hv : tableLookup table key with
      | none => rfl
      | some v => exact absurd ⟨v, hv⟩ hex
    have hall := (tableLookup_none_iff table key).mp hn
    rcases h with ⟨p, hp, hpk⟩
    exact hall p hp hpk

theorem tableLookup_examples :
    tableLookup [("LC", "Cased_Letter"), ("Cc", "Control")] "LC" = some "Cased_Letter" ∧
    tableLookup [("LC", "Cased_Letter"), ("Cc", "Control")] "Cc" = some "Control" ∧
    tableLookup [("LC", "Cased_Letter"), ("Cc", "Control")] "Xx" = none := by decide

/-- Fold tables (`unicode_casetables.x:271`–`277`). -/
def unicodeFoldCategoryTable : List (String × String) :=
  [("L", "foldL"), ("Ll", "foldLl"), ("Lt", "foldLt"), ("Lu", "foldLu"),
   ("M", "foldM"), ("Mn", "foldMn")]

def unicodeFoldScriptTable : List (String × String) :=
  [("Common", "foldCommon"), ("Greek", "foldGreek"), ("Inherited", "foldInherited")]

theorem unicodeFoldCategoryTable_lookup :
    tableLookup unicodeFoldCategoryTable "L" = some "foldL" ∧
    tableLookup unicodeFoldCategoryTable "Ll" = some "foldLl" ∧
    tableLookup unicodeFoldCategoryTable "Mn" = some "foldMn" ∧
    tableLookup unicodeFoldCategoryTable "Greek" = none := by decide

theorem unicodeFoldScriptTable_lookup :
    tableLookup unicodeFoldScriptTable "Common" = some "foldCommon" ∧
    tableLookup unicodeFoldScriptTable "Greek" = some "foldGreek" ∧
    tableLookup unicodeFoldScriptTable "Inherited" = some "foldInherited" := by decide


/-! ==========================================================================
    5. `unicode_tables.x` — range containment, searches, table membership
    ========================================================================== -/

structure URange where
  lo : Nat
  hi : Nat
  stride : Nat
  deriving Repr, DecidableEq

structure UTable where
  name : String
  latinOffset : Nat
  r16 : List URange
  r32 : List URange
  deriving Repr

/-- `unicode_tables_range_contains` (`unicode_tables.x:3663`). -/
def uRangeContains (r : URange) (code : Nat) : Bool :=
  if code < r.lo ∨ r.hi < code then false
  else if r.stride = 1 then true
  else (code - r.lo) % r.stride = 0

theorem uRangeContains_iff (r : URange) (code : Nat) :
    uRangeContains r code = true ↔
      r.lo ≤ code ∧ code ≤ r.hi ∧
        (r.stride = 1 ∨ (code - r.lo) % r.stride = 0) := by
  unfold uRangeContains
  by_cases hb : code < r.lo ∨ r.hi < code
  · have hR : ¬ (r.lo ≤ code ∧ code ≤ r.hi ∧
        (r.stride = 1 ∨ (code - r.lo) % r.stride = 0)) := by omega
    simp [hb, hR]
  · have hb' : r.lo ≤ code ∧ code ≤ r.hi := by omega
    rw [if_neg hb]
    by_cases hs : r.stride = 1
    · simp [hs, hb']
    · simp [hs, hb']

theorem uRangeContains_bounds (r : URange) (code : Nat)
    (h : uRangeContains r code = true) :
    r.lo ≤ code ∧ code ≤ r.hi := by
  have := (uRangeContains_iff r code).mp h
  exact ⟨this.1, this.2.1⟩

theorem uRangeContains_stride1 (r : URange) (code : Nat) (hs : r.stride = 1) :
    uRangeContains r code = true ↔ r.lo ≤ code ∧ code ≤ r.hi := by
  have := uRangeContains_iff r code
  simp [hs] at this
  exact this

theorem uRangeContains_out (r : URange) (code : Nat)
    (h : code < r.lo ∨ r.hi < code) :
    uRangeContains r code = false := by
  simp [uRangeContains, h]

theorem uRangeContains_in (r : URange) (code : Nat)
    (hlo : r.lo ≤ code) (hhi : code ≤ r.hi)
    (hstride : r.stride = 1 ∨ (code - r.lo) % r.stride = 0) :
    uRangeContains r code = true := by
  exact (uRangeContains_iff r code).mpr ⟨hlo, hhi, hstride⟩

theorem uRangeContains_stride_member (r : URange) (code : Nat)
    (hstride : r.stride ≠ 0) (h : uRangeContains r code = true) :
    ∃ k : Nat, code = r.lo + k * r.stride := by
  have hb := (uRangeContains_iff r code).mp h
  rcases hb.2.2 with hs | hmod
  · refine ⟨code - r.lo, ?_⟩
    rw [hs]
    simp
    omega
  · refine ⟨(code - r.lo) / r.stride, ?_⟩
    have hdm2 : ((code - r.lo) / r.stride) * r.stride = code - r.lo := by
      have hdm : r.stride * ((code - r.lo) / r.stride) + (code - r.lo) % r.stride =
          code - r.lo := Nat.div_add_mod _ _
      rw [hmod, Nat.add_zero, Nat.mul_comm] at hdm
      exact hdm
    rw [hdm2]
    omega

/-- Table access helper (source uses array indexing). -/
def uListRangeAt (ranges : List URange) (i : Nat) : URange :=
  ranges.getD i { lo := 0, hi := 0, stride := 1 }

theorem uListRangeAt_zero (a : URange) (l : List URange) :
    uListRangeAt (a :: l) 0 = a := rfl
theorem uListRangeAt_one (a b : URange) (l : List URange) :
    uListRangeAt (a :: b :: l) 1 = b := rfl
theorem uListRangeAt_two (a b c : URange) (l : List URange) :
    uListRangeAt (a :: b :: c :: l) 2 = c := rfl

/-- `unicode_tables_is16` / `unicode_tables_is32`
(`unicode_tables.x:3673`, `3690`): both use the same binary search. -/
def uSearchFuel (get : Nat → URange) (code : Nat) :
    Nat → Nat → Nat → Bool
  | 0, _, _ => false
  | fuel + 1, low, high =>
      if low < high then
        let mid := low + (high - low) / 2
        let r := get mid
        if code < r.lo then uSearchFuel get code fuel low mid
        else if code > r.hi then uSearchFuel get code fuel (mid + 1) high
        else uRangeContains r code
      else false

def uSearch (get : Nat → URange) (n : Nat) (code : Nat) : Bool :=
  uSearchFuel get code (n + 1) 0 n

def uIs16 (ranges : List URange) (code : Nat) : Bool :=
  uSearch (uListRangeAt ranges) ranges.length code

def uIs32 (ranges : List URange) (code : Nat) : Bool :=
  uSearch (uListRangeAt ranges) ranges.length code

theorem uIs16_eq_uIs32 (ranges : List URange) (code : Nat) :
    uIs16 ranges code = uIs32 ranges code := rfl

theorem uSearchFuel_sound (get : Nat → URange) (code : Nat) (n : Nat) :
    ∀ fuel low high, low ≤ high → high ≤ n →
      uSearchFuel get code fuel low high = true →
      ∃ i, i < n ∧ uRangeContains (get i) code = true := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high _ _ h
      simp [uSearchFuel] at h
  | succ f ih =>
      intro low high hle hhigh h
      unfold uSearchFuel at h
      by_cases hlt : low < high
      · simp only [hlt, if_true] at h
        have hdiff : 0 < high - low := by omega
        have hdiv : (high - low) / 2 < high - low :=
          Nat.div_lt_self hdiff (by decide)
        have hmidlt : low + (high - low) / 2 < high := by omega
        have hmidge : low ≤ low + (high - low) / 2 := by omega
        by_cases h1 : code < (get (low + (high - low) / 2)).lo
        · simp only [h1, if_true] at h
          obtain ⟨i, hin, hc⟩ := ih low (low + (high - low) / 2) (by omega) (by omega) h
          exact ⟨i, hin, hc⟩
        · simp only [h1, if_false] at h
          by_cases h2 : code > (get (low + (high - low) / 2)).hi
          · simp only [h2, if_true] at h
            obtain ⟨i, hin, hc⟩ := ih (low + (high - low) / 2 + 1) high (by omega) hhigh h
            exact ⟨i, hin, hc⟩
          · simp only [h2, if_false] at h
            exact ⟨low + (high - low) / 2, by omega, h⟩
      · simp [hlt] at h

theorem uSearchFuel_complete (get : Nat → URange) (n : Nat) (code : Nat)
    (hnonempty : ∀ i, i < n → (get i).lo ≤ (get i).hi)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi < (get j).lo) :
    ∀ fuel low high j, low ≤ high → high ≤ n → high - low ≤ fuel →
      low ≤ j → j < high → uRangeContains (get j) code = true →
      uSearchFuel get code fuel low high = true := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high j hle hhigh hfuel hlj hjH hcont
      omega
  | succ f ih =>
      intro low high j hle hhigh hfuel hlj hjH hcont
      have hlt : low < high := by omega
      unfold uSearchFuel
      simp only [hlt, if_true]
      have hdiff : 0 < high - low := by omega
      have hdiv : (high - low) / 2 < high - low :=
        Nat.div_lt_self hdiff (by decide)
      have hmidlt : low + (high - low) / 2 < high := by omega
      have hmidge : low ≤ low + (high - low) / 2 := by omega
      have hmidN : low + (high - low) / 2 < n := by omega
      have hnm := hnonempty (low + (high - low) / 2) hmidN
      have hjb := (uRangeContains_iff (get j) code).mp hcont
      by_cases h1 : code < (get (low + (high - low) / 2)).lo
      · simp only [h1, if_true]
        have hjlt : j < low + (high - low) / 2 := by
          by_cases h_lt : j < low + (high - low) / 2
          · exact h_lt
          · exfalso
            by_cases h_gt : low + (high - low) / 2 < j
            · have hs := hsorted _ _ h_gt (by omega)
              omega
            · have heq : j = low + (high - low) / 2 := by omega
              subst heq
              omega
        exact ih low (low + (high - low) / 2) j (by omega) (by omega) (by omega)
          hlj hjlt hcont
      · simp only [h1, if_false]
        by_cases h2 : code > (get (low + (high - low) / 2)).hi
        · simp only [h2, if_true]
          have hjgt : low + (high - low) / 2 < j := by
            by_cases h_gt : low + (high - low) / 2 < j
            · exact h_gt
            · exfalso
              by_cases h_lt : j < low + (high - low) / 2
              · have hs := hsorted j _ h_lt (by omega)
                omega
              · have heq : j = low + (high - low) / 2 := by omega
                subst heq
                omega
          exact ih (low + (high - low) / 2 + 1) high j
            (by omega) hhigh (by omega) (by omega) hjH hcont
        · simp only [h2, if_false]
          have hjm : j = low + (high - low) / 2 := by
            by_cases h_lt : j < low + (high - low) / 2
            · have hs := hsorted j _ h_lt (by omega)
              omega
            · by_cases h_gt : low + (high - low) / 2 < j
              · have hs := hsorted _ j h_gt (by omega)
                omega
              · omega
          subst hjm
          exact hcont

theorem uSearch_true_iff (get : Nat → URange) (n : Nat) (code : Nat)
    (hnonempty : ∀ i, i < n → (get i).lo ≤ (get i).hi)
    (hsorted : ∀ i j, i < j → j < n → (get i).hi < (get j).lo) :
    uSearch get n code = true ↔
      ∃ i, i < n ∧ uRangeContains (get i) code = true := by
  constructor
  · intro h
    exact uSearchFuel_sound get code n (n + 1) 0 n (by omega) (by omega) h
  · intro hex
    rcases hex with ⟨j, hjn, hcont⟩
    exact uSearchFuel_complete get n code hnonempty hsorted (n + 1) 0 n j
      (by omega) (by omega) (by omega) (by omega) hjn hcont

/-- `unicode_tables_table_contains` (`unicode_tables.x:3707`). -/
def uTableContains (t : UTable) (code : Int) : Bool :=
  if code < 0 ∨ code > 1114111 then false
  else if code ≤ 65535 then
    uIs16 t.r16 code.toNat || uIs32 t.r32 code.toNat
  else uIs32 t.r32 code.toNat

theorem uTableContains_negative (t : UTable) (code : Int) (h : code < 0) :
    uTableContains t code = false := by
  simp [uTableContains, h]

theorem uTableContains_large (t : UTable) (code : Int) (h : code > 1114111) :
    uTableContains t code = false := by
  simp [uTableContains, h]

theorem uTableContains_low (t : UTable) (code : Int)
    (h0 : 0 ≤ code) (hfac : code ≤ 65535) :
    uTableContains t code =
      (uIs16 t.r16 code.toNat || uIs32 t.r32 code.toNat) := by
  have hnot1 : ¬ (code < 0 ∨ code > 1114111) := by omega
  unfold uTableContains
  rw [if_neg hnot1, if_pos hfac]

theorem uTableContains_high (t : UTable) (code : Int)
    (hfac : 65535 < code) (hmax : code ≤ 1114111) :
    uTableContains t code = uIs32 t.r32 code.toNat := by
  have hnot1 : ¬ (code < 0 ∨ code > 1114111) := by omega
  have hnot2 : ¬ code ≤ 65535 := by omega
  unfold uTableContains
  rw [if_neg hnot1, if_neg hnot2]

theorem uTableContains_is (t : UTable) (code : Int) :
    uTableContains t code = uTableContains t code := rfl

theorem uTableContains_char_is (t : UTable) (ch : Nat) :
    uTableContains t (ch : Int) = uTableContains t (ch : Int) := rfl

/-- `unicode_tables_in` (`unicode_tables.x:3724`) and `is_one_of` (`3735`). -/
def uTablesIn (code : Int) : List UTable → Bool
  | [] => false
  | t :: ts => uTableContains t code || uTablesIn code ts

def uIsOneOf (code : Int) (tables : List UTable) : Bool :=
  uTablesIn code tables

theorem uTablesIn_nil (code : Int) : uTablesIn code [] = false := rfl
theorem uTablesIn_cons (t : UTable) (ts : List UTable) (code : Int) :
    uTablesIn code (t :: ts) = (uTableContains t code || uTablesIn code ts) := rfl
theorem uIsOneOf_eq (code : Int) (tables : List UTable) :
    uIsOneOf code tables = uTablesIn code tables := rfl

theorem uTablesIn_true_iff (code : Int) (tables : List UTable) :
    uTablesIn code tables = true ↔
      ∃ t ∈ tables, uTableContains t code = true := by
  induction tables with
  | nil => simp [uTablesIn]
  | cons t ts ih =>
      simp [uTablesIn, Bool.or_eq_true, ih]

/-- `unicode_tables_graphic_ranges` / `print_ranges`
(`unicode_tables.x:3744`–`3750`). -/
def uGraphicNames : List String := ["L", "M", "N", "P", "S", "Zs"]
def uPrintNames : List String := ["L", "M", "N", "P", "S"]

theorem uPrintNames_subset_graphic :
    ∀ x ∈ uPrintNames, x ∈ uGraphicNames := by decide

theorem uGraphicNames_space_extra :
    "Zs" ∈ uGraphicNames ∧ "Zs" ∉ uPrintNames := by decide

theorem uGraphicNames_lengths :
    uGraphicNames.length = 6 ∧ uPrintNames.length = 5 := by decide

def uIsGraphicTable (t : UTable) : Bool :=
  decide (t.name ∈ uGraphicNames)

def uIsPrintTable (t : UTable) : Bool :=
  decide (t.name ∈ uPrintNames)

theorem uPrintTable_imp_graphic (t : UTable) :
    uIsPrintTable t = true → uIsGraphicTable t = true := by
  intro h
  have hmem : t.name ∈ uPrintNames := by simpa [uIsPrintTable] using h
  have hg : t.name ∈ uGraphicNames := uPrintNames_subset_graphic t.name hmem
  simpa [uIsGraphicTable] using hg

/-- `unicode_tables_ascii_hex_digit` (`unicode_tables.x:33`–`40`). -/
def uAsciiHexDigitTable : UTable :=
  { name := "ASCII_Hex_Digit", latinOffset := 3,
    r16 := [ { lo := 48, hi := 57, stride := 1 },
             { lo := 65, hi := 70, stride := 1 },
             { lo := 97, hi := 102, stride := 1 } ],
    r32 := [] }

theorem uAsciiHexDigit_r16_bounds :
    ∀ i, i < 3 → (uListRangeAt uAsciiHexDigitTable.r16 i).lo ≤
      (uListRangeAt uAsciiHexDigitTable.r16 i).hi := by
  intro i hi
  have hi' : i = 0 ∨ i = 1 ∨ i = 2 := by omega
  rcases hi' with rfl | rfl | rfl <;>
    simp [uListRangeAt, uAsciiHexDigitTable]

theorem uAsciiHexDigit_r16_sorted :
    ∀ i j, i < j → j < 3 →
      (uListRangeAt uAsciiHexDigitTable.r16 i).hi <
        (uListRangeAt uAsciiHexDigitTable.r16 j).lo := by
  intro i j hij hj
  have hj' : j = 1 ∨ j = 2 := by omega
  rcases hj' with rfl | rfl
  · have hi' : i = 0 := by omega
    subst hi'
    have := uListRangeAt_zero (a := { lo := 48, hi := 57, stride := 1 })
      (l := [{ lo := 65, hi := 70, stride := 1 }, { lo := 97, hi := 102, stride := 1 }])
    simp [uListRangeAt, uAsciiHexDigitTable]
  · have hi' : i = 0 ∨ i = 1 := by omega
    rcases hi' with rfl | rfl <;>
      simp [uListRangeAt, uAsciiHexDigitTable]

theorem uIs32_cons_nil_false (code : Nat) :
    uIs32 [] code = false := by
  simp [uIs32, uSearch, uSearchFuel]

theorem uAsciiHexDigit_membership (code : Int) (h0 : 0 ≤ code) (hmax : code ≤ 127) :
    uTableContains uAsciiHexDigitTable code = true ↔
      (48 ≤ code ∧ code ≤ 57) ∨ (65 ≤ code ∧ code ≤ 70) ∨
        (97 ≤ code ∧ code ≤ 102) := by
  have hcast : (code.toNat : Int) = code := by omega
  have hlow : uTableContains uAsciiHexDigitTable code =
      (uIs16 uAsciiHexDigitTable.r16 code.toNat ||
        uIs32 uAsciiHexDigitTable.r32 code.toNat) := by
    exact uTableContains_low uAsciiHexDigitTable code h0 (by omega)
  have hr32 : uIs32 uAsciiHexDigitTable.r32 code.toNat = false := by
    simpa [uAsciiHexDigitTable] using uIs32_cons_nil_false code.toNat
  have his16 : uIs16 uAsciiHexDigitTable.r16 code.toNat = true ↔
      (48 ≤ code.toNat ∧ code.toNat ≤ 57) ∨
        (65 ≤ code.toNat ∧ code.toNat ≤ 70) ∨
          (97 ≤ code.toNat ∧ code.toNat ≤ 102) := by
    unfold uIs16
    rw [uSearch_true_iff]
    · constructor
      · rintro ⟨i, hi3, hc⟩
        have hi3' : i < 3 := by simpa [uAsciiHexDigitTable] using hi3
        have hi' : i = 0 ∨ i = 1 ∨ i = 2 := by omega
        rcases hi' with rfl | rfl | rfl
        · left
          have hb := (uRangeContains_iff
            (uListRangeAt uAsciiHexDigitTable.r16 0) code.toNat).mp
            (by simpa [uListRangeAt, uAsciiHexDigitTable] using hc)
          simp [uListRangeAt, uAsciiHexDigitTable] at hb ⊢
          exact hb
        · right; left
          have hb := (uRangeContains_iff
            (uListRangeAt uAsciiHexDigitTable.r16 1) code.toNat).mp
            (by simpa [uListRangeAt, uAsciiHexDigitTable] using hc)
          simp [uListRangeAt, uAsciiHexDigitTable] at hb ⊢
          exact hb
        · right; right
          have hb := (uRangeContains_iff
            (uListRangeAt uAsciiHexDigitTable.r16 2) code.toNat).mp
            (by simpa [uListRangeAt, uAsciiHexDigitTable] using hc)
          simp [uListRangeAt, uAsciiHexDigitTable] at hb ⊢
          exact hb
      · intro h
        rcases h with h | h | h
        · refine ⟨0, by simp [uAsciiHexDigitTable], ?_⟩
          apply (uRangeContains_iff _ _).mpr
          have hstr : (uListRangeAt uAsciiHexDigitTable.r16 0).stride = 1 := by
            simp [uListRangeAt, uAsciiHexDigitTable]
          refine ⟨?_, ?_, Or.inl hstr⟩
          · simpa [uListRangeAt, uAsciiHexDigitTable] using h.1
          · simpa [uListRangeAt, uAsciiHexDigitTable] using h.2
        · refine ⟨1, by simp [uAsciiHexDigitTable], ?_⟩
          apply (uRangeContains_iff _ _).mpr
          have hstr : (uListRangeAt uAsciiHexDigitTable.r16 1).stride = 1 := by
            simp [uListRangeAt, uAsciiHexDigitTable]
          refine ⟨?_, ?_, Or.inl hstr⟩
          · simpa [uListRangeAt, uAsciiHexDigitTable] using h.1
          · simpa [uListRangeAt, uAsciiHexDigitTable] using h.2
        · refine ⟨2, by simp [uAsciiHexDigitTable], ?_⟩
          apply (uRangeContains_iff _ _).mpr
          have hstr : (uListRangeAt uAsciiHexDigitTable.r16 2).stride = 1 := by
            simp [uListRangeAt, uAsciiHexDigitTable]
          refine ⟨?_, ?_, Or.inl hstr⟩
          · simpa [uListRangeAt, uAsciiHexDigitTable] using h.1
          · simpa [uListRangeAt, uAsciiHexDigitTable] using h.2
    · simpa [uAsciiHexDigitTable] using uAsciiHexDigit_r16_bounds
    · simpa [uAsciiHexDigitTable] using uAsciiHexDigit_r16_sorted
  rw [hlow, hr32, Bool.or_false]
  rw [his16]
  constructor
  · intro h
    rcases h with h | h | h
    · left; omega
    · right; left; omega
    · right; right; omega
  · intro h
    rcases h with h | h | h
    · left; omega
    · right; left; omega
    · right; right; omega


/-! ==========================================================================
    6. `tabwriter.x` — flag clamping, escape state, padding, column widths
    ========================================================================== -/

/-- `tabwriter_init` (`tabwriter.x:43`): when `padchar == '\t'` (9), clear
`ALIGN_RIGHT` (4) via `flags ^ (flags & 4)`. -/
def twInitFlags (flags : Nat) (padchar : Nat) : Nat :=
  if padchar = 9 then flags ^^^ (flags &&& 4) else flags

theorem twInitFlags_other (flags padchar : Nat) (h : padchar ≠ 9) :
    twInitFlags flags padchar = flags := by
  simp [twInitFlags, h]

theorem twInitFlags_pad_tab_align_cleared (flags : Nat) :
    (twInitFlags flags 9) &&& 4 = 0 := by
  unfold twInitFlags
  simp only [if_true]
  apply Nat.eq_of_testBit_eq
  intro i
  rw [Nat.testBit_and, Nat.testBit_xor, Nat.testBit_and]
  by_cases h : i = 2
  · subst h
    have h4 : (4 : Nat).testBit 2 = true := by
      have : (4 : Nat) = 2 ^ 2 := by decide
      rw [this, Nat.testBit_two_pow]
      decide
    simp [h4]
  · have h4 : (4 : Nat).testBit i = false := by
      have h2i : ¬ (2 = i) := by omega
      have : (4 : Nat) = 2 ^ 2 := by decide
      rw [this, Nat.testBit_two_pow]
      simp [h2i]
    simp [h4]

theorem twInitFlags_pad_tab_other_bits (flags i : Nat) (hi : i ≠ 2) :
    (twInitFlags flags 9).testBit i = flags.testBit i := by
  unfold twInitFlags
  simp only [if_true]
  rw [Nat.testBit_xor, Nat.testBit_and]
  have h4 : (4 : Nat).testBit i = false := by
    have h2i : ¬ (2 = i) := by omega
    have : (4 : Nat) = 2 ^ 2 := by decide
    rw [this, Nat.testBit_two_pow]
    simp [h2i]
  simp [h4]

structure TWCell where
  size : Nat
  width : Nat
  htab : Bool
  text : List Nat
  deriving Repr, DecidableEq

structure TWState where
  lines : List (List TWCell)
  buf : List Nat
  cellText : List Nat
  inEscape : Bool
  blockTabPos : Nat
  flags : Nat
  deriving Repr

/-- Append a cell to the last line, creating the first line if needed
(`tabwriter_terminate_cell`, `tabwriter.x:62`). -/
def twAppendLastCell : List (List TWCell) → TWCell → List (List TWCell)
  | [], c => [[c]]
  | [l], c => [l ++ [c]]
  | l :: ls, c => l :: twAppendLastCell ls c

theorem twAppendLastCell_nil (c : TWCell) :
    twAppendLastCell [] c = [[c]] := rfl

theorem twAppendLastCell_nonempty (ls : List (List TWCell)) (c : TWCell) :
    twAppendLastCell ls c ≠ [] := by
  induction ls with
  | nil => simp [twAppendLastCell]
  | cons l ls ih =>
      cases ls with
      | nil => simp [twAppendLastCell]
      | cons l2 ls2 => simp [twAppendLastCell]

def twCellCount : List (List TWCell) → Nat
  | [] => 0
  | l :: ls => l.length + twCellCount ls

theorem twAppendLastCell_count (ls : List (List TWCell)) (c : TWCell) :
    twCellCount (twAppendLastCell ls c) = twCellCount ls + 1 := by
  induction ls with
  | nil => rfl
  | cons l ls ih =>
      cases ls with
      | nil => simp [twAppendLastCell, twCellCount]
      | cons l2 ls2 =>
          have hstep : twAppendLastCell (l :: l2 :: ls2) c =
              l :: twAppendLastCell (l2 :: ls2) c := rfl
          rw [hstep]
          change l.length + twCellCount (twAppendLastCell (l2 :: ls2) c) =
            (l.length + twCellCount (l2 :: ls2)) + 1
          rw [ih, Nat.add_assoc]

theorem twAppendLastCell_length (ls : List (List TWCell)) (c : TWCell)
    (h : ls ≠ []) :
    (twAppendLastCell ls c).length = ls.length := by
  induction ls with
  | nil => exact absurd rfl h
  | cons l ls ih =>
      cases ls with
      | nil => simp [twAppendLastCell]
      | cons l2 ls2 =>
          have hstep : twAppendLastCell (l :: l2 :: ls2) c =
              l :: twAppendLastCell (l2 :: ls2) c := rfl
          rw [hstep]
          simp only [List.length_cons]
          rw [ih (by simp)]
          simp [List.length_cons]

/-- Construct a cell from text (`tabwriter_terminate_cell`): size and width
both use `length()` / `tabwriter_text_width`, which is `length()`. -/
def twMakeCell (htab : Bool) (text : List Nat) : TWCell :=
  { size := text.length, width := text.length, htab := htab, text := text }

theorem twMakeCell_fields (htab text) :
    (twMakeCell htab text).size = text.length ∧
    (twMakeCell htab text).width = text.length ∧
    (twMakeCell htab text).htab = htab ∧
    (twMakeCell htab text).text = text := by
  simp [twMakeCell]

/-- `tabwriter_terminate_cell` (`tabwriter.x:62`). -/
def twTerminateCell (w : TWState) (htab : Bool) : TWState :=
  let cell := twMakeCell htab w.cellText
  let lines := twAppendLastCell w.lines cell
  { w with lines := lines, buf := w.buf ++ w.cellText, cellText := [] }

theorem twTerminateCell_cellText_empty (w : TWState) (htab : Bool) :
    (twTerminateCell w htab).cellText = [] := rfl

theorem twTerminateCell_buf_length (w : TWState) (htab : Bool) :
    (twTerminateCell w htab).buf.length = w.buf.length + w.cellText.length := by
  simp [twTerminateCell]

theorem twTerminateCell_count (w : TWState) (htab : Bool) :
    twCellCount (twTerminateCell w htab).lines = twCellCount w.lines + 1 := by
  simp [twTerminateCell, twAppendLastCell_count]

theorem twTerminateCell_lines_nonempty (w : TWState) (htab : Bool) :
    (twTerminateCell w htab).lines ≠ [] := by
  simp [twTerminateCell, twAppendLastCell_nonempty]

/-- `tabwriter_write` per-character transition (`tabwriter.x:78`–`119`).
The escape branch now mirrors the fixed source: a closing 0xFF is emitted once
when `STRIP_ESCAPE` is clear and omitted when stripping, while non-closing
bytes inside an escape are appended normally. -/
def twStep (w : TWState) (ch : Nat) : TWState :=
  if w.inEscape then
    if ch = 255 then
      { w with inEscape := false,
               cellText := if (w.flags &&& 2) = 0 then w.cellText ++ [ch] else w.cellText }
    else
      { w with cellText := w.cellText ++ [ch] }
  else if ch = 255 then
    { w with inEscape := true,
             cellText := if (w.flags &&& 2) = 0 then w.cellText ++ [ch] else w.cellText }
  else if ch = 9 then
    let w' := twTerminateCell w true
    { w' with blockTabPos := w'.lines.length }
  else if ch = 11 then
    let w' := twTerminateCell w false
    { w' with blockTabPos := w'.lines.length }
  else if ch = 10 then
    let w' := twTerminateCell w false
    { w' with lines := w'.lines ++ [[]] }
  else if ch = 12 then
    let w' := twTerminateCell w false
    { w' with lines := w'.lines ++ [[], []] }
  else
    { w with cellText := w.cellText ++ [ch] }

theorem twStep_normal (w : TWState) (ch : Nat)
    (hEsc : w.inEscape = false) (h255 : ch ≠ 255) (h9 : ch ≠ 9)
    (h11 : ch ≠ 11) (h10 : ch ≠ 10) (h12 : ch ≠ 12) :
    twStep w ch = { w with cellText := w.cellText ++ [ch] } := by
  simp [twStep, hEsc, h255, h9, h11, h10, h12]

theorem twStep_open_escape_no_strip (w : TWState)
    (hEsc : w.inEscape = false) (hstrip : (w.flags &&& 2) = 0) :
    (twStep w 255).inEscape = true ∧
      (twStep w 255).cellText = w.cellText ++ [255] := by
  simp [twStep, hEsc, hstrip]

theorem twStep_open_escape_strip (w : TWState)
    (hEsc : w.inEscape = false) (hstrip : (w.flags &&& 2) ≠ 0) :
    (twStep w 255).inEscape = true ∧
      (twStep w 255).cellText = w.cellText := by
  simp [twStep, hEsc, hstrip]

/-- Closing an escape with `STRIP_ESCAPE` clear emits the closing `0xFF`
exactly once (`tabwriter.x:82`–`90`). -/
theorem twStep_close_escape_no_strip_once (w : TWState)
    (hEsc : w.inEscape = true) (hstrip : (w.flags &&& 2) = 0) :
    (twStep w 255).inEscape = false ∧
      (twStep w 255).cellText = w.cellText ++ [255] := by
  simp [twStep, hEsc, hstrip]

/-- With `STRIP_ESCAPE` set, the closing `0xFF` is stripped (not appended). -/
theorem twStep_close_escape_strip_drops (w : TWState)
    (hEsc : w.inEscape = true) (hstrip : (w.flags &&& 2) ≠ 0) :
    (twStep w 255).inEscape = false ∧
      (twStep w 255).cellText = w.cellText := by
  simp [twStep, hEsc, hstrip]

theorem twStep_escape_content (w : TWState) (ch : Nat)
    (hEsc : w.inEscape = true) (h255 : ch ≠ 255) :
    (twStep w ch).inEscape = true ∧
      (twStep w ch).cellText = w.cellText ++ [ch] := by
  simp [twStep, hEsc, h255]

theorem twStep_escape_delimiters_not_special (w : TWState)
    (hEsc : w.inEscape = true) :
    (twStep w 9).lines = w.lines ∧ (twStep w 9).cellText = w.cellText ++ [9] ∧
    (twStep w 10).lines = w.lines ∧ (twStep w 10).cellText = w.cellText ++ [10] := by
  simp [twStep, hEsc]

theorem twStep_tab (w : TWState) (hEsc : w.inEscape = false) :
    (twStep w 9).cellText = [] ∧
      (twStep w 9).blockTabPos = (twStep w 9).lines.length ∧
      twCellCount (twStep w 9).lines = twCellCount w.lines + 1 := by
  simp [twStep, hEsc, twTerminateCell, twAppendLastCell_count]

theorem twCellCount_append_empty_line (ls : List (List TWCell)) :
    twCellCount (ls ++ [[]]) = twCellCount ls := by
  induction ls with
  | nil => rfl
  | cons l ls ih => simp [twCellCount, ih]

theorem twStep_newline (w : TWState) (hEsc : w.inEscape = false) :
    (twStep w 10).cellText = [] ∧
      twCellCount (twStep w 10).lines = twCellCount w.lines + 1 := by
  have hstep : twStep w 10 =
      { (twTerminateCell w false) with
        lines := (twTerminateCell w false).lines ++ [[]] } := by
    simp [twStep, hEsc]
  rw [hstep]
  constructor
  · simp [twTerminateCell]
  · simp only [twCellCount_append_empty_line]
    exact twTerminateCell_count w false

/-- Formfeed terminates the current line and inserts an empty sentinel line
between it and the next line (`tabwriter.x:105`–`112`), so column-width scans
do not extend across the formfeed block boundary. -/
theorem twStep_formfeed_separator (w : TWState) (hEsc : w.inEscape = false) :
    (twStep w 12).cellText = [] ∧
      (twStep w 12).lines = (twTerminateCell w false).lines ++ [[], []] ∧
      (twStep w 12).lines.length = (twTerminateCell w false).lines.length + 2 := by
  simp [twStep, hEsc, twTerminateCell]

/-- Formfeed contributes one more structural empty line than newline. -/
theorem twStep_formfeed_vs_newline_lines (w : TWState) (hEsc : w.inEscape = false) :
    (twStep w 12).lines.length = (twStep w 10).lines.length + 1 := by
  simp [twStep, hEsc]

/-- `tabwriter_write` loop and its return value (`tabwriter.x:78`, `119`). -/
def twWriteAux (w : TWState) : List Nat → TWState
  | [] => w
  | ch :: cs => twWriteAux (twStep w ch) cs

def twWrite (w : TWState) (text : List Nat) : Nat × TWState :=
  (text.length, twWriteAux w text)

theorem twWrite_returns_length (w : TWState) (text : List Nat) :
    (twWrite w text).1 = text.length := rfl

theorem twWriteAux_nil (w : TWState) : twWriteAux w [] = w := rfl

/-- `tabwriter_pad_string` (`tabwriter.x:121`). -/
def twPadString (pad : Nat) (count : Nat) : List Nat :=
  List.replicate count pad

theorem twPadString_zero (pad : Nat) : twPadString pad 0 = [] := rfl
theorem twPadString_length (pad count : Nat) :
    (twPadString pad count).length = count := by simp [twPadString]
theorem twPadString_all (pad count x : Nat)
    (h : x ∈ twPadString pad count) : x = pad := by
  simp [twPadString] at h
  exact h.2

/-- `tabwriter_write_padding` (`tabwriter.x:134`). -/
def twCeilDiv (n d : Nat) : Nat := (n + d - 1) / d

theorem twCeilDiv_mul_ge (n d : Nat) (hd : 0 < d) :
    n ≤ twCeilDiv n d * d := by
  exact (Nat.le_mul_iff_le_left hd).mpr (Nat.le_refl (twCeilDiv n d))

theorem twCeilDiv_zero (d : Nat) (hd : 0 < d) : twCeilDiv 0 d = 0 := by
  unfold twCeilDiv
  have hlt : 0 + d - 1 < d := by omega
  exact Nat.div_eq_of_lt hlt

theorem twCeilDiv_pos (n d : Nat) (hn : 0 < n) (hd : 0 < d) :
    0 < twCeilDiv n d := by
  have hge := twCeilDiv_mul_ge n d hd
  by_cases h : twCeilDiv n d = 0
  · rw [h] at hge
    simp at hge
    omega
  · omega

/-- Tab-based padding branch of `tabwriter_write_padding`. Returns `none`
where the source calls `_runtime_fail("tabwriter: internal error")`. -/
def twWritePaddingTabs (out : List Nat) (textw cellw tw : Nat) :
    Option (List Nat) :=
  if tw = 0 then some out
  else
    let rounded := twCeilDiv cellw tw * tw
    if textw ≤ rounded then
      let n := rounded - textw
      let tabs := twCeilDiv n tw
      some (out ++ List.replicate tabs 9)
    else none

def twWritePadding (out : List Nat) (textw cellw : Nat)
    (useTabs : Bool) (padchar tw : Nat) : Option (List Nat) :=
  if padchar = 9 ∨ useTabs then
    twWritePaddingTabs out textw cellw tw
  else
    some (out ++ twPadString padchar (cellw - textw))

theorem twWritePadding_padchar (out : List Nat) (textw cellw padchar tw : Nat)
    (hpad : padchar ≠ 9) :
    twWritePadding out textw cellw false padchar tw =
      some (out ++ twPadString padchar (cellw - textw)) := by
  simp [twWritePadding, hpad]

theorem twWritePadding_useTabs (out : List Nat) (textw cellw padchar tw : Nat) :
    twWritePadding out textw cellw true padchar tw =
      twWritePaddingTabs out textw cellw tw := by
  simp [twWritePadding]

theorem twWritePaddingTabs_zero_width (out : List Nat) (textw cellw : Nat) :
    twWritePaddingTabs out textw cellw 0 = some out := by
  simp [twWritePaddingTabs]

theorem twWritePaddingTabs_ok (out : List Nat) (textw cellw tw : Nat) (htw : tw ≠ 0)
    (hfit : textw ≤ twCeilDiv cellw tw * tw) :
    twWritePaddingTabs out textw cellw tw =
      some (out ++ List.replicate
        (twCeilDiv (twCeilDiv cellw tw * tw - textw) tw) 9) := by
  unfold twWritePaddingTabs
  simp only [htw, if_false]
  rw [if_pos hfit]

theorem twWritePaddingTabs_fail (out : List Nat) (textw cellw tw : Nat) (htw : tw ≠ 0)
    (hbig : twCeilDiv cellw tw * tw < textw) :
    twWritePaddingTabs out textw cellw tw = none := by
  unfold twWritePaddingTabs
  have hnot : ¬ textw ≤ twCeilDiv cellw tw * tw := by omega
  simp only [htw, if_false, hnot, if_false]

theorem twWritePaddingTabs_succeeds (out : List Nat) (textw cellw tw : Nat)
    (htw : 0 < tw) (hle : textw ≤ cellw) :
    ∃ res, twWritePaddingTabs out textw cellw tw = some res := by
  have hround := twCeilDiv_mul_ge cellw tw htw
  have hfit : textw ≤ twCeilDiv cellw tw * tw := by omega
  refine ⟨out ++ List.replicate
    (twCeilDiv (twCeilDiv cellw tw * tw - textw) tw) 9, ?_⟩
  exact twWritePaddingTabs_ok out textw cellw tw (by omega) hfit

theorem twWritePaddingTabs_length (out : List Nat) (textw cellw tw : Nat) (htw : tw ≠ 0)
    (hfit : textw ≤ twCeilDiv cellw tw * tw) :
    (twWritePaddingTabs out textw cellw tw).map (fun r => r.length) =
      some (out.length + twCeilDiv (twCeilDiv cellw tw * tw - textw) tw) := by
  rw [twWritePaddingTabs_ok out textw cellw tw htw hfit]
  simp [List.length_append]

theorem twWritePadding_pad_length (out : List Nat) (textw cellw padchar tw : Nat)
    (hpad : padchar ≠ 9) :
    (twWritePadding out textw cellw false padchar tw).map (fun r => r.length) =
      some (out.length + (cellw - textw)) := by
  rw [twWritePadding_padchar out textw cellw padchar tw hpad]
  simp [List.length_append, twPadString_length]

/-! ### Column width computation (`tabwriter_width_for`) -/

def twWidthFold (padding : Nat) (acc : Nat) (cells : List TWCell) : Nat :=
  cells.foldl (fun w c => max w (c.width + padding)) acc

def twDiscardable (cells : List TWCell) : Bool :=
  cells.all (fun c => decide (c.width = 0 ∧ c.htab = false))

/-- Core of `tabwriter_width_for` (`tabwriter.x:156`): width is the maximum of
`minwidth` and `cell.width + padding` over the block's cells, unless all cells
are width zero and non-`htab` and `DISCARD_EMPTY_COLUMNS` (8) is set. -/
def twWidthForCells (minwidth padding flags : Nat) (cells : List TWCell) : Nat :=
  let width := twWidthFold padding minwidth cells
  if twDiscardable cells && decide ((flags &&& 8) ≠ 0) then 0 else width

theorem twWidthFold_ge_acc (padding : Nat) (cells : List TWCell) (acc : Nat) :
    acc ≤ twWidthFold padding acc cells := by
  induction cells generalizing acc with
  | nil => simp [twWidthFold]
  | cons c cs ih =>
      simp only [twWidthFold, List.foldl_cons]
      have hle : acc ≤ max acc (c.width + padding) := Nat.le_max_left _ _
      have h := ih (max acc (c.width + padding))
      have h' : max acc (c.width + padding) ≤
          List.foldl (fun w c => max w (c.width + padding))
            (max acc (c.width + padding)) cs := by
        simpa [twWidthFold] using h
      exact Nat.le_trans hle h'

theorem twWidthFold_ge_mem (padding : Nat) (cells : List TWCell) (acc : Nat)
    (c : TWCell) (hc : c ∈ cells) :
    c.width + padding ≤ twWidthFold padding acc cells := by
  induction cells generalizing acc with
  | nil => simp at hc
  | cons x xs ih =>
      simp only [twWidthFold, List.foldl_cons]
      rcases List.mem_cons.mp hc with rfl | hmem
      · have hle : c.width + padding ≤ max acc (c.width + padding) :=
          Nat.le_max_right _ _
        have h := twWidthFold_ge_acc padding xs (max acc (c.width + padding))
        have h' : max acc (c.width + padding) ≤
            List.foldl (fun w c => max w (c.width + padding))
              (max acc (c.width + padding)) xs := by
          simpa [twWidthFold] using h
        exact Nat.le_trans hle h'
      · exact ih (max acc (x.width + padding)) hmem

theorem twDiscardable_iff (cells : List TWCell) :
    twDiscardable cells = true ↔
      ∀ c ∈ cells, c.width = 0 ∧ c.htab = false := by
  unfold twDiscardable
  induction cells with
  | nil => simp
  | cons c cs ih =>
      simp [List.all_cons, Bool.and_eq_true, ih]

theorem twWidthForCells_ge_min (minwidth padding flags : Nat) (cells : List TWCell)
    (hnd : ¬ (twDiscardable cells = true ∧ (flags &&& 8) ≠ 0)) :
    minwidth ≤ twWidthForCells minwidth padding flags cells := by
  unfold twWidthForCells
  dsimp only
  by_cases hc : (twDiscardable cells && decide ((flags &&& 8) ≠ 0)) = true
  · exfalso
    have h1 : twDiscardable cells = true := by simpa using (Bool.and_eq_true_iff.mp hc).1
    have h2 : decide ((flags &&& 8) ≠ 0) = true := (Bool.and_eq_true_iff.mp hc).2
    exact hnd ⟨h1, of_decide_eq_true h2⟩
  · simp only [hc, if_false]
    exact twWidthFold_ge_acc padding cells minwidth

theorem twWidthForCells_ge_cell (minwidth padding flags : Nat)
    (cells : List TWCell) (c : TWCell) (hc : c ∈ cells)
    (hnd : ¬ (twDiscardable cells = true ∧ (flags &&& 8) ≠ 0)) :
    c.width + padding ≤ twWidthForCells minwidth padding flags cells := by
  unfold twWidthForCells
  dsimp only
  by_cases hc' : (twDiscardable cells && decide ((flags &&& 8) ≠ 0)) = true
  · exfalso
    have h1 : twDiscardable cells = true := (Bool.and_eq_true_iff.mp hc').1
    have h2 : decide ((flags &&& 8) ≠ 0) = true := (Bool.and_eq_true_iff.mp hc').2
    exact hnd ⟨h1, of_decide_eq_true h2⟩
  · simp only [hc', if_false]
    exact twWidthFold_ge_mem padding cells minwidth c hc

theorem twWidthForCells_discard (minwidth padding flags : Nat) (cells : List TWCell)
    (hall : ∀ c ∈ cells, c.width = 0 ∧ c.htab = false)
    (hflag : (flags &&& 8) ≠ 0) :
    twWidthForCells minwidth padding flags cells = 0 := by
  unfold twWidthForCells
  have hd : twDiscardable cells = true := (twDiscardable_iff cells).mpr hall
  simp [hd, hflag]

theorem twWidthForCells_not_discard (minwidth padding flags : Nat) (cells : List TWCell)
    (hcell : ∃ c ∈ cells, c.width > 0 ∨ c.htab = true) :
    twWidthForCells minwidth padding flags cells =
      twWidthFold padding minwidth cells := by
  unfold twWidthForCells
  have hd : twDiscardable cells = false := by
    cases h : twDiscardable cells with
    | false => rfl
    | true =>
        exfalso
        obtain ⟨c, hc, hpos⟩ := hcell
        have hall := (twDiscardable_iff cells).mp h
        rcases hpos with hw | ht
        · have := (hall c hc).1; omega
        · have := (hall c hc).2; simp [this] at ht
  simp [hd]

theorem twWidthForCells_empty_flag (minwidth padding flags : Nat) :
    twWidthForCells minwidth padding flags [] =
      if (flags &&& 8) ≠ 0 then 0 else minwidth := by
  unfold twWidthForCells
  simp [twDiscardable, twWidthFold]

/-- Top/bottom block scans of `tabwriter_width_for` (`tabwriter.x:156`–`164`),
modelled with a fuel bound for the bottom scan. -/
def twExtendTop (lines : List (List TWCell)) : Nat → Nat → Nat
  | 0, _ => 0
  | li + 1, col =>
      if col + 1 < (lines.getD li []).length then
        twExtendTop lines li col
      else li + 1

def twExtendBottomAux (lines : List (List TWCell)) (col : Nat) :
    Nat → Nat → Nat
  | 0, li => li
  | fuel + 1, li =>
      if li + 1 < lines.length ∧ col + 1 < (lines.getD (li + 1) []).length then
        twExtendBottomAux lines col fuel (li + 1)
      else li

def twExtendBottom (lines : List (List TWCell)) (li col : Nat) : Nat :=
  twExtendBottomAux lines col lines.length li

theorem twExtendTop_le (lines : List (List TWCell)) (li col : Nat) :
    twExtendTop lines li col ≤ li := by
  induction li with
  | zero => simp [twExtendTop]
  | succ k ih =>
      unfold twExtendTop
      split
      · exact Nat.le_trans ih (by omega)
      · exact Nat.le_refl (k + 1)

theorem twExtendTop_self (lines : List (List TWCell)) (li col : Nat)
    (h : li = 0 ∨ ¬ (col + 1 < (lines.getD (li - 1) []).length)) :
    twExtendTop lines li col = li := by
  cases li with
  | zero => rfl
  | succ k =>
      have h' : ¬ (col + 1 < (lines.getD k []).length) := by
        rcases h with h0 | hn
        · omega
        · simpa using hn
      change (if col + 1 < (lines.getD k []).length then
        twExtendTop lines k col else k + 1) = k + 1
      rw [if_neg h']

/-- An empty sentinel line stops the upward column-block scan. -/
theorem twExtendTop_after_empty_line (lines : List (List TWCell)) (li col : Nat)
    (hli : 0 < li) (hsep : lines.getD (li - 1) [] = []) :
    twExtendTop lines li col = li := by
  cases li with
  | zero => omega
  | succ k =>
      have hk : lines.getD k [] = [] := by simpa using hsep
      have hk' : lines[k]?.getD [] = [] := by
        rw [← List.getD_eq_getElem?_getD]
        exact hk
      have hlen : (lines[k]?.getD []).length = 0 := by simp [hk']
      simp [twExtendTop, hlen]

/-- An empty sentinel line stops the downward column-block scan. -/
theorem twExtendBottomAux_empty_next (lines : List (List TWCell)) (col li fuel : Nat)
    (hsep : lines.getD (li + 1) [] = []) :
    twExtendBottomAux lines col (fuel + 1) li = li := by
  have hsep' : lines[li + 1]?.getD [] = [] := by
    rw [← List.getD_eq_getElem?_getD]
    exact hsep
  have hlen : (lines[li + 1]?.getD []).length = 0 := by simp [hsep']
  simp [twExtendBottomAux, hlen]

theorem twExtendBottom_empty_next (lines : List (List TWCell)) (li col : Nat)
    (hsep : lines.getD (li + 1) [] = []) :
    twExtendBottom lines li col = li := by
  unfold twExtendBottom
  cases h : lines.length with
  | zero => simp [twExtendBottomAux]
  | succ n =>
      exact twExtendBottomAux_empty_next lines col li n hsep

theorem twExtendBottomAux_ge (lines : List (List TWCell)) (col : Nat) :
    ∀ fuel li, li ≤ twExtendBottomAux lines col fuel li := by
  intro fuel
  induction fuel with
  | zero => intro li; exact Nat.le_refl li
  | succ f ih =>
      intro li
      unfold twExtendBottomAux
      split
      · have := ih (li + 1); omega
      · exact Nat.le_refl li

theorem twExtendBottom_ge (lines : List (List TWCell)) (li col : Nat) :
    li ≤ twExtendBottom lines li col :=
  twExtendBottomAux_ge lines col lines.length li

theorem twExtendBottomAux_le (lines : List (List TWCell)) (col : Nat) :
    ∀ fuel li, twExtendBottomAux lines col fuel li ≤ li + fuel := by
  intro fuel
  induction fuel with
  | zero => intro li; exact Nat.le_refl li
  | succ f ih =>
      intro li
      unfold twExtendBottomAux
      split
      · have h1 := ih (li + 1)
        omega
      · omega

theorem twExtendBottomAux_lt_len (lines : List (List TWCell)) (col : Nat) :
    ∀ fuel li, li < lines.length →
      twExtendBottomAux lines col fuel li < lines.length := by
  intro fuel
  induction fuel with
  | zero => intro li hli; exact hli
  | succ f ih =>
      intro li hli
      unfold twExtendBottomAux
      split
      · rename_i hcond
        exact ih (li + 1) hcond.1
      · exact hli

theorem twExtendBottom_le_len (lines : List (List TWCell)) (li col : Nat)
    (hli : li < lines.length) :
    twExtendBottom lines li col < lines.length := by
  exact twExtendBottomAux_lt_len lines col lines.length li hli


/-! ==========================================================================
    7. `htmltmpl.x` — hex digits, URL safety and URL normalization
    ========================================================================== -/

/-- `htmltmpl_is_hex_char` (`htmltmpl.x:85`). -/
def htmlIsHexChar (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) ∨ (65 ≤ c ∧ c ≤ 70))

theorem htmlIsHexChar_iff (c : Nat) :
    htmlIsHexChar c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) ∨ (65 ≤ c ∧ c ≤ 70) := by
  simp [htmlIsHexChar]

theorem htmlIsHexChar_examples :
    htmlIsHexChar 48 = true ∧ htmlIsHexChar 57 = true ∧
    htmlIsHexChar 65 = true ∧ htmlIsHexChar 70 = true ∧
    htmlIsHexChar 97 = true ∧ htmlIsHexChar 102 = true ∧
    htmlIsHexChar 71 = false ∧ htmlIsHexChar 103 = false := by decide

/-- `htmltmpl_hex_digit` (`htmltmpl.x:104`): `"0123456789abcdef"[value & 15]`. -/
def htmlHexDigitOf (d : Nat) : Nat :=
  if d < 10 then 48 + d else 87 + d

def htmlHexDigit (value : Nat) : Nat :=
  htmlHexDigitOf (value &&& 15)

theorem htmlHexDigit_valid (value : Nat) :
    (48 ≤ htmlHexDigit value ∧ htmlHexDigit value ≤ 57) ∨
      (97 ≤ htmlHexDigit value ∧ htmlHexDigit value ≤ 102) := by
  unfold htmlHexDigit htmlHexDigitOf
  have hd : value &&& 15 ≤ 15 := Nat.and_le_right
  by_cases h : value &&& 15 < 10
  · simp [h]
    omega
  · simp [h]
    omega

theorem htmlHexDigit_mask_eq_mod (value : Nat) :
    htmlHexDigit value = htmlHexDigit (value % 16) := by
  have h := Nat.and_two_pow_sub_one_eq_mod value 4
  have h1 : (2 : Nat) ^ 4 - 1 = 15 := by decide
  have h2 : (2 : Nat) ^ 4 = 16 := by decide
  rw [h1, h2] at h
  have hq := Nat.and_two_pow_sub_one_eq_mod (value % 16) 4
  rw [h1, h2] at hq
  have hmod : (value % 16) % 16 = value % 16 :=
    Nat.mod_eq_of_lt (Nat.mod_lt value (by decide))
  rw [hmod] at hq
  unfold htmlHexDigit
  rw [h, hq]

theorem htmlHexDigit_examples :
    htmlHexDigit 0 = 48 ∧ htmlHexDigit 9 = 57 ∧
    htmlHexDigit 10 = 97 ∧ htmlHexDigit 15 = 102 ∧
    htmlHexDigit 16 = 48 ∧ htmlHexDigit 255 = 102 := by decide

/-- First-occurrence search used by `htmltmpl_is_safe_url` (`htmltmpl.x:89`). -/
def htmlFindFirst (target : Nat) : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      if x = target then some 0
      else
        match htmlFindFirst target xs with
        | none => none
        | some k => some (k + 1)

theorem htmlFindFirst_nil (target : Nat) : htmlFindFirst target [] = none := rfl

theorem htmlFindFirst_none_iff (target : Nat) (l : List Nat) :
    htmlFindFirst target l = none ↔ ∀ x ∈ l, x ≠ target := by
  induction l with
  | nil => simp [htmlFindFirst]
  | cons x xs ih =>
      by_cases hx : x = target
      · have hfn : htmlFindFirst target (x :: xs) = some 0 := by
          simp [htmlFindFirst, hx]
        rw [hfn]
        simp [hx]
      · have hfn : htmlFindFirst target (x :: xs) =
            (match htmlFindFirst target xs with
             | none => none
             | some k => some (k + 1)) := by
          simp [htmlFindFirst, hx]
        rw [hfn]
        cases h : htmlFindFirst target xs with
        | none =>
            have hxs := ih.mp h
            simp [h, hx]
            intro a ha
            exact hxs a ha
        | some k =>
            have hnot : ¬ (∀ y ∈ xs, y ≠ target) := by
              intro hall
              have hh := ih.mpr hall
              rw [h] at hh
              cases hh
            simp [h, hx, hnot]

theorem htmlFindFirst_some_lt (target : Nat) (l : List Nat) (i : Nat)
    (h : htmlFindFirst target l = some i) : i < l.length := by
  induction l generalizing i with
  | nil => simp [htmlFindFirst] at h
  | cons x xs ih =>
      by_cases hx : x = target
      · have hfn : htmlFindFirst target (x :: xs) = some 0 := by
          simp [htmlFindFirst, hx]
        rw [hfn] at h
        have hi : 0 = i := by injection h
        simp
        omega
      · have hfn : htmlFindFirst target (x :: xs) =
            (match htmlFindFirst target xs with
             | none => none
             | some k => some (k + 1)) := by
          simp [htmlFindFirst, hx]
        rw [hfn] at h
        cases hrec : htmlFindFirst target xs with
        | none => simp [hrec] at h
        | some k =>
            simp [hrec] at h
            have hk := ih k hrec
            simp
            omega

theorem htmlFindFirst_some_get (target : Nat) (l : List Nat) (i : Nat)
    (h : htmlFindFirst target l = some i) : l.getD i 0 = target := by
  induction l generalizing i with
  | nil => simp [htmlFindFirst] at h
  | cons x xs ih =>
      unfold htmlFindFirst at h
      by_cases hx : x = target
      · simp [hx] at h
        subst h
        simp [hx]
      · simp [hx] at h
        cases hrec : htmlFindFirst target xs with
        | none => simp [hrec] at h
        | some k =>
            simp [hrec] at h
            subst h
            have := ih k hrec
            simp at this ⊢
            exact this

/-- ASCII lowercase scheme check with Unicode lowering abstracted through
`uniAsciiToLower` (scheme names are ASCII). -/
def htmlSchemeOk (pre : List Nat) : Bool :=
  let low := pre.map uniAsciiToLower
  decide (low = [104, 116, 116, 112] ∨
          low = [104, 116, 116, 112, 115] ∨
          low = [109, 97, 105, 108, 116, 111])

/-- `htmltmpl_is_safe_url` (`htmltmpl.x:89`–`102`). -/
def htmlIsSafeUrl (s : List Nat) : Bool :=
  match htmlFindFirst 58 s with
  | none => true
  | some colon =>
      match htmlFindFirst 47 s with
      | some slash => if slash < colon then true else htmlSchemeOk (s.take colon)
      | none => htmlSchemeOk (s.take colon)

theorem htmlIsSafeUrl_no_colon (s : List Nat)
    (h : htmlFindFirst 58 s = none) : htmlIsSafeUrl s = true := by
  unfold htmlIsSafeUrl
  rw [h]

theorem htmlIsSafeUrl_slash_before_colon (s : List Nat) (colon slash : Nat)
    (hc : htmlFindFirst 58 s = some colon)
    (hs : htmlFindFirst 47 s = some slash) (hlt : slash < colon) :
    htmlIsSafeUrl s = true := by
  unfold htmlIsSafeUrl
  rw [hc]
  simp [hs, hlt]

theorem htmlIsSafeUrl_scheme_check (s : List Nat) (colon : Nat)
    (hc : htmlFindFirst 58 s = some colon)
    (hno : htmlFindFirst 47 s = none ∨
      ∃ slash, htmlFindFirst 47 s = some slash ∧ colon ≤ slash) :
    htmlIsSafeUrl s = htmlSchemeOk (s.take colon) := by
  unfold htmlIsSafeUrl
  rw [hc]
  rcases hno with hnone | ⟨slash, hsome, hge⟩
  · simp [hnone]
  · have hnot : ¬ slash < colon := by omega
    simp [hsome, hnot]

theorem htmlIsSafeUrl_scheme_ok (s : List Nat) (colon : Nat)
    (hc : htmlFindFirst 58 s = some colon)
    (hno : htmlFindFirst 47 s = none ∨
      ∃ slash, htmlFindFirst 47 s = some slash ∧ colon ≤ slash)
    (hok : htmlSchemeOk (s.take colon) = true) :
    htmlIsSafeUrl s = true := by
  rw [htmlIsSafeUrl_scheme_check s colon hc hno]
  exact hok

theorem htmlSchemeOk_lowercase (p : List Nat) :
    htmlSchemeOk p = true ↔
      p.map uniAsciiToLower = [104, 116, 116, 112] ∨
      p.map uniAsciiToLower = [104, 116, 116, 112, 115] ∨
      p.map uniAsciiToLower = [109, 97, 105, 108, 116, 111] := by
  unfold htmlSchemeOk
  simp

theorem htmlIsSafeUrl_examples :
    htmlIsSafeUrl [] = true ∧
    htmlIsSafeUrl (List.map (fun c => c) [104,116,116,112,58,47,47,120]) = true ∧
    htmlIsSafeUrl [72,84,84,80,83,58,47,47,120] = true ∧
    htmlIsSafeUrl [109,97,105,108,116,111,58,97] = true ∧
    htmlIsSafeUrl [47,102,111,111,58,98,97,114] = true ∧
    htmlIsSafeUrl [106,97,118,97,115,99,114,105,112,116,58,120] = false ∧
    htmlIsSafeUrl [102,116,112,58,47,47,120] = false ∧
    htmlIsSafeUrl [58,120] = false := by decide

/-! ### URL normalization (`htmltmpl_url_normalize`) -/

def htmlIsUnreservedByte (b : Nat) : Bool :=
  decide (b = 45 ∨ b = 46 ∨ b = 95 ∨ b = 126)

def htmlIsAlnumByte (b : Nat) : Bool :=
  decide ((97 ≤ b ∧ b ≤ 122) ∨ (65 ≤ b ∧ b ≤ 90) ∨ (48 ≤ b ∧ b ≤ 57))

def htmlIsAllowedPunctByte (b : Nat) : Bool :=
  decide (b = 33 ∨ b = 35 ∨ b = 36 ∨ b = 38 ∨ b = 42 ∨ b = 43 ∨ b = 44 ∨
          b = 47 ∨ b = 58 ∨ b = 59 ∨ b = 61 ∨ b = 63 ∨ b = 64 ∨ b = 91 ∨ b = 93)

/-- Keep predicate of `htmltmpl_url_normalize` (`htmltmpl.x:117`–`145`). -/
def htmlUrlKeep (s : List Nat) (i b : Nat) : Bool :=
  if htmlIsUnreservedByte b then true
  else if htmlIsAlnumByte b then true
  else if b = 37 ∧ i + 2 < s.length ∧
      htmlIsHexChar (s.getD (i + 1) 0) = true ∧
      htmlIsHexChar (s.getD (i + 2) 0) = true then true
  else htmlIsAllowedPunctByte b

theorem htmlUrlKeep_unreserved (s : List Nat) (i b : Nat)
    (h : htmlIsUnreservedByte b = true) :
    htmlUrlKeep s i b = true := by
  simp [htmlUrlKeep, h]

theorem htmlUrlKeep_alnum (s : List Nat) (i b : Nat)
    (h : htmlIsAlnumByte b = true) :
    htmlUrlKeep s i b = true := by
  have hu : htmlIsUnreservedByte b = false := by
    simp [htmlIsAlnumByte] at h
    unfold htmlIsUnreservedByte
    rcases h with h | h | h <;> (simp; omega)
  simp [htmlUrlKeep, hu, h]

theorem htmlUrlKeep_punct (s : List Nat) (i b : Nat)
    (h : htmlIsAllowedPunctByte b = true) :
    htmlUrlKeep s i b = true := by
  have hu : htmlIsUnreservedByte b = false := by
    simp [htmlIsAllowedPunctByte] at h
    unfold htmlIsUnreservedByte
    rcases h with h|h|h|h|h|h|h|h|h|h|h|h|h|h|h <;> (simp; omega)
  have ha : htmlIsAlnumByte b = false := by
    simp [htmlIsAllowedPunctByte] at h
    unfold htmlIsAlnumByte
    rcases h with h|h|h|h|h|h|h|h|h|h|h|h|h|h|h <;> (simp; omega)
  have h37 : b ≠ 37 := by
    simp [htmlIsAllowedPunctByte] at h
    rcases h with h|h|h|h|h|h|h|h|h|h|h|h|h|h|h <;> omega
  simp [htmlUrlKeep, hu, ha, h37, h]

theorem htmlUrlKeep_percent_iff (s : List Nat) (i : Nat) :
    htmlUrlKeep s i 37 = true ↔
      i + 2 < s.length ∧
        htmlIsHexChar (s.getD (i + 1) 0) = true ∧
        htmlIsHexChar (s.getD (i + 2) 0) = true := by
  have hu : htmlIsUnreservedByte 37 = false := by decide
  have ha : htmlIsAlnumByte 37 = false := by decide
  have hp : htmlIsAllowedPunctByte 37 = false := by decide
  simp [htmlUrlKeep, hu, ha, hp]

theorem htmlUrlKeep_true_iff (s : List Nat) (i b : Nat) :
    htmlUrlKeep s i b = true ↔
      htmlIsUnreservedByte b = true ∨ htmlIsAlnumByte b = true ∨
        (b = 37 ∧ i + 2 < s.length ∧
          htmlIsHexChar (s.getD (i + 1) 0) = true ∧
          htmlIsHexChar (s.getD (i + 2) 0) = true) ∨
        htmlIsAllowedPunctByte b = true := by
  unfold htmlUrlKeep
  by_cases h1 : htmlIsUnreservedByte b = true
  · simp [h1]
  · have h1' : htmlIsUnreservedByte b = false := Bool.eq_false_iff.mpr h1
    by_cases h2 : htmlIsAlnumByte b = true
    · simp [h1', h2]
    · have h2' : htmlIsAlnumByte b = false := Bool.eq_false_iff.mpr h2
      by_cases h3 : b = 37 ∧ i + 2 < s.length ∧
          htmlIsHexChar (s.getD (i + 1) 0) = true ∧
          htmlIsHexChar (s.getD (i + 2) 0) = true
      · simp [h1', h2', h3]
      · simp [h1', h2', h3]

/-- `htmltmpl_url_normalize` loop (`htmltmpl.x:117`–`147`); bytes are nonnegative
and expected `< 256`. -/
def htmlUrlNormalizeAux (s : List Nat) : Nat → List Nat → List Nat
  | _, [] => []
  | i, b :: rest =>
      if htmlUrlKeep s i b then
        b :: htmlUrlNormalizeAux s (i + 1) rest
      else
        37 :: htmlHexDigit (b >>> 4) :: htmlHexDigit (b &&& 15) ::
          htmlUrlNormalizeAux s (i + 1) rest

def htmlUrlNormalize (s : List Nat) : List Nat :=
  htmlUrlNormalizeAux s 0 s

theorem htmlUrlNormalize_nil : htmlUrlNormalize [] = [] := rfl

theorem htmlUrlNormalizeAux_length_le (s : List Nat) :
    ∀ i rest, (htmlUrlNormalizeAux s i rest).length ≤ 3 * rest.length := by
  intro i rest
  induction rest generalizing i with
  | nil => simp [htmlUrlNormalizeAux]
  | cons b rest ih =>
      unfold htmlUrlNormalizeAux
      by_cases hk : htmlUrlKeep s i b = true
      · simp [hk]
        have h := ih (i + 1)
        omega
      · have hk' : htmlUrlKeep s i b = false := Bool.eq_false_iff.mpr hk
        simp [hk']
        have h := ih (i + 1)
        omega

theorem htmlUrlNormalize_length_le (s : List Nat) :
    (htmlUrlNormalize s).length ≤ 3 * s.length :=
  htmlUrlNormalizeAux_length_le s 0 s

theorem htmlUrlNormalizeAux_cons (s : List Nat) (i b : Nat) (rest : List Nat) :
    htmlUrlNormalizeAux s i (b :: rest) =
      (if htmlUrlKeep s i b then b :: htmlUrlNormalizeAux s (i + 1) rest
       else 37 :: htmlHexDigit (b >>> 4) :: htmlHexDigit (b &&& 15) ::
         htmlUrlNormalizeAux s (i + 1) rest) := rfl

theorem htmlUrlNormalizeAux_nonkeep_encoded (s : List Nat) (i b : Nat) (rest : List Nat)
    (h : htmlUrlKeep s i b = false) :
    htmlUrlNormalizeAux s i (b :: rest) =
      37 :: htmlHexDigit (b >>> 4) :: htmlHexDigit (b &&& 15) ::
        htmlUrlNormalizeAux s (i + 1) rest := by
  rw [htmlUrlNormalizeAux_cons]
  simp [h]

theorem htmlUrlNormalizeAux_keep (s : List Nat) (i b : Nat) (rest : List Nat)
    (h : htmlUrlKeep s i b = true) :
    htmlUrlNormalizeAux s i (b :: rest) =
      b :: htmlUrlNormalizeAux s (i + 1) rest := by
  rw [htmlUrlNormalizeAux_cons]
  simp [h]

theorem htmlUrlNormalize_examples :
    htmlUrlNormalize [32] = [37, 50, 48] ∧
    htmlUrlNormalize [97, 37, 50, 70, 98] = [97, 37, 50, 70, 98] ∧
    htmlUrlNormalize [97, 37, 50, 71, 98] = [97, 37, 50, 53, 50, 71, 98] ∧
    htmlUrlNormalize [45, 46, 95, 126] = [45, 46, 95, 126] := by decide

/-- Srcset candidate URL/meta split (`htmltmpl.x:157`–`163`): accumulate the
prefix until the first space or tab. -/
def htmlUrlMetaSplitAux : List Nat → List Nat → List Nat × List Nat
  | acc, [] => (acc.reverse, [])
  | acc, c :: rest =>
      if c = 32 ∨ c = 9 then (acc.reverse, c :: rest)
      else htmlUrlMetaSplitAux (c :: acc) rest

def htmlUrlMetaSplit (l : List Nat) : List Nat × List Nat :=
  htmlUrlMetaSplitAux [] l

theorem htmlUrlMetaSplitAux_join (acc : List Nat) (l : List Nat) :
    (htmlUrlMetaSplitAux acc l).1 ++ (htmlUrlMetaSplitAux acc l).2 =
      acc.reverse ++ l := by
  induction l generalizing acc with
  | nil => simp [htmlUrlMetaSplitAux]
  | cons c rest ih =>
      unfold htmlUrlMetaSplitAux
      by_cases h : c = 32 ∨ c = 9
      · simp [h]
      · simp [h, ih, List.reverse_cons, List.append_assoc]

theorem htmlUrlMetaSplit_join (l : List Nat) :
    (htmlUrlMetaSplit l).1 ++ (htmlUrlMetaSplit l).2 = l := by
  simpa [htmlUrlMetaSplit] using htmlUrlMetaSplitAux_join [] l

theorem htmlUrlMetaSplitAux_meta_empty_or_delim (acc : List Nat) (l : List Nat) :
    (htmlUrlMetaSplitAux acc l).2 = [] ∨
      ∃ rest, (htmlUrlMetaSplitAux acc l).2 = (32 :: rest) ∨
        (htmlUrlMetaSplitAux acc l).2 = (9 :: rest) := by
  induction l generalizing acc with
  | nil => left; rfl
  | cons c rest ih =>
      unfold htmlUrlMetaSplitAux
      by_cases h : c = 32 ∨ c = 9
      · right
        rcases h with hc | hc
        · exact ⟨rest, Or.inl (by simp [hc])⟩
        · exact ⟨rest, Or.inr (by simp [hc])⟩
      · rw [if_neg h]
        exact ih (c :: acc)


/-! ==========================================================================
    8. `regexprog.x` — set classifiers, validator, bytecode helpers, quoting
    ========================================================================== -/

/-- A single `RegSyntaxInst` (`regsyntax.x:89`), used for program-level helpers. -/
structure ProgInst where
  op : Nat
  out : Nat
  arg : Nat
  rune : List Nat
  deriving DecidableEq, Repr

def progInstDefault : ProgInst :=
  { op := 0, out := 0, arg := 0, rune := [] }

/-- Opcode constants from `regsyntax.x:42`–`53`. -/
def rpInstAlt : Nat := 0
def rpInstAltMatch : Nat := 1
def rpInstCapture : Nat := 2
def rpInstEmptyWidth : Nat := 3
def rpInstMatch : Nat := 4
def rpInstFail : Nat := 5
def rpInstNop : Nat := 6
def rpInstRune : Nat := 7
def rpInstRune1 : Nat := 8
def rpInstRuneAny : Nat := 9
def rpInstRuneAnyNotNl : Nat := 10
def rpFlagFoldCase : Nat := 1

/-- Fuel scan for `regexprog_set_is_single_char` (`regexprog.x:306`–`321`).
Returns `(found, count)` where `found` is the last `code` with `table code`
true and `count` is the number of such codes in `[0,256)`. -/
def regexProgScanSingleAux (table : Nat → Bool) : Nat → Nat → Nat → Nat → Nat × Nat
  | 0, _, found, count => (found, count)
  | fuel + 1, code, found, count =>
      if 256 ≤ code then (found, count)
      else if table code then
        regexProgScanSingleAux table fuel (code + 1) code (count + 1)
      else regexProgScanSingleAux table fuel (code + 1) found count

theorem regexProgScanSingleAux_zero (table : Nat → Bool) (code found count : Nat) :
    regexProgScanSingleAux table 0 code found count = (found, count) := rfl

theorem regexProgScanSingleAux_succ (table : Nat → Bool) (fuel code found count : Nat) :
    regexProgScanSingleAux table (fuel + 1) code found count =
      (if 256 ≤ code then (found, count)
       else if table code then
         regexProgScanSingleAux table fuel (code + 1) code (count + 1)
       else regexProgScanSingleAux table fuel (code + 1) found count) := rfl

def regexProgScanSingle (table : Nat → Bool) : Nat × Nat :=
  regexProgScanSingleAux table 256 0 0 0

def regexProgSetIsSingleChar (set : RegexSetModel) : Int :=
  if set.negated then -1
  else if 0 < set.specials.length then -1
  else
    let r := regexProgScanSingle set.table
    if r.2 = 1 then (r.1 : Int) else -1

theorem regexProgScanSingleAux_none (table : Nat → Bool) :
    ∀ (fuel code found count : Nat),
      (∀ k, code ≤ k → k < code + fuel → table k = false) →
      regexProgScanSingleAux table fuel code found count = (found, count) := by
  intro fuel
  induction fuel with
  | zero =>
      intro code found count h
      exact regexProgScanSingleAux_zero table code found count
  | succ f ih =>
      intro code found count h
      rw [regexProgScanSingleAux_succ]
      by_cases hge : 256 ≤ code
      · simp [hge]
      · have ht : table code = false := h code (by omega) (by omega)
        simp [hge, ht]
        apply ih
        intro k hk1 hk2
        apply h k (by omega) (by omega)

theorem regexProgScanSingleAux_skip (table : Nat → Bool) :
    ∀ (d code fuel found count : Nat),
      code + d ≤ 256 → d ≤ fuel →
      (∀ k, code ≤ k → k < code + d → table k = false) →
      regexProgScanSingleAux table fuel code found count =
        regexProgScanSingleAux table (fuel - d) (code + d) found count := by
  intro d
  induction d with
  | zero =>
      intro code fuel found count hb hf hf'
      simp
  | succ d ih =>
      intro code fuel found count hb hf hf'
      cases fuel with
      | zero => omega
      | succ f =>
          rw [regexProgScanSingleAux_succ]
          have hlt : ¬ 256 ≤ code := by omega
          have ht : table code = false := hf' code (by omega) (by omega)
          simp [hlt, ht]
          have hstep := ih (code + 1) f found count (by omega) (by omega) (by
            intro k hk1 hk2
            apply hf' k (by omega) (by omega))
          rw [hstep]
          have h2 : code + 1 + d = code + (d + 1) := by omega
          rw [h2]

theorem regexProgScanSingleAux_one (table : Nat → Bool) (c : Nat) (hc : c < 256)
    (ht : ∀ k < 256, table k = true ↔ k = c) :
    regexProgScanSingleAux table 256 0 0 0 = (c, 1) := by
  have hskip := regexProgScanSingleAux_skip table c 0 256 0 0 (by omega) (by omega) (by
    intro k hk1 hk2
    have hkl : k < 256 := by omega
    by_cases hkt : table k = true
    · have := (ht k hkl).mp hkt
      omega
    · exact Bool.eq_false_iff.mpr hkt)
  have hskip' : regexProgScanSingleAux table 256 0 0 0 =
      regexProgScanSingleAux table (256 - c) c 0 0 := by
    simpa using hskip
  rw [hskip']
  have hpos : 256 - c = (255 - c) + 1 := by omega
  rw [hpos, regexProgScanSingleAux_succ]
  have hlt : ¬ 256 ≤ c := by omega
  have hct : table c = true := (ht c hc).mpr rfl
  simp [hlt, hct]
  have hpost := regexProgScanSingleAux_none table (255 - c) (c + 1) c 1 (by
    intro k hk1 hk2
    have hkl : k < 256 := by omega
    by_cases hkt : table k = true
    · have := (ht k hkl).mp hkt
      omega
    · exact Bool.eq_false_iff.mpr hkt)
  exact hpost

theorem regexProgScanSingle_eq_one (table : Nat → Bool) (c : Nat) (hc : c < 256)
    (ht : ∀ k < 256, table k = true ↔ k = c) :
    regexProgScanSingle table = (c, 1) := by
  unfold regexProgScanSingle
  exact regexProgScanSingleAux_one table c hc ht

theorem regexProgSetIsSingleChar_negated (set : RegexSetModel)
    (h : set.negated = true) : regexProgSetIsSingleChar set = -1 := by
  unfold regexProgSetIsSingleChar
  simp [h]

theorem regexProgSetIsSingleChar_specials (set : RegexSetModel)
    (h : 0 < set.specials.length) : regexProgSetIsSingleChar set = -1 := by
  unfold regexProgSetIsSingleChar
  by_cases hn : set.negated = true
  · simp [hn]
  · have hnf : set.negated = false := by
      cases hval : set.negated with
      | false => rfl
      | true => exact absurd hval hn
    simp [hnf, h]

theorem regexProgSetIsSingleChar_single (set : RegexSetModel)
    (hn : set.negated = false) (hs : set.specials = [])
    (c : Nat) (hc : c < 256)
    (ht : ∀ k < 256, set.table k = true ↔ k = c) :
    regexProgSetIsSingleChar set = (c : Int) := by
  unfold regexProgSetIsSingleChar
  have hspecLen : ¬ 0 < set.specials.length := by simp [hs]
  have hscan : regexProgScanSingle set.table = (c, 1) :=
    regexProgScanSingle_eq_one set.table c hc ht
  simp [hn, hspecLen, hscan]

theorem regexProgSetIsSingleChar_all_false (set : RegexSetModel)
    (hn : set.negated = false) (hs : set.specials = [])
    (hf : ∀ k < 256, set.table k = false) :
    regexProgSetIsSingleChar set = -1 := by
  unfold regexProgSetIsSingleChar
  have hspecLen : ¬ 0 < set.specials.length := by simp [hs]
  have hscan : regexProgScanSingle set.table = (0, 0) := by
    unfold regexProgScanSingle
    have hskip := regexProgScanSingleAux_skip set.table 256 0 256 0 0 (by omega) (by omega) (by
      intro k hk1 hk2
      exact hf k (by omega))
    have hskip' : regexProgScanSingleAux set.table 256 0 0 0 =
        regexProgScanSingleAux set.table 0 256 0 0 := by
      simpa using hskip
    rw [hskip']
    exact regexProgScanSingleAux_zero set.table 256 0 0
  simp [hn, hspecLen, hscan]

theorem regexProgSetIsSingleChar_singleSet (c : Nat) (hc : c < 256) :
    regexProgSetIsSingleChar (regexSetSingle c) = (c : Int) := by
  apply regexProgSetIsSingleChar_single
  · simp [regexSetSingle, hc, regexMakeSet, regexBuildSet]
  · simp [regexSetSingle, hc, regexMakeSet, regexBuildSet]
  · exact hc
  · intro k hk
    by_cases hkc : k = c
    · subst hkc
      simp [regexSetSingle, hc, regexMakeSet, regexBuildSet]
    · simp [regexSetSingle, hc, hk, hkc, regexMakeSet, regexBuildSet, regexBlankFlags]

/-- `regexprog_set_is_dot` (`regexprog.x:323`–`334`). -/
def regexProgDotCheckFuel (table : Nat → Bool) : Nat → Nat → Bool
  | 0, _ => true
  | fuel + 1, code =>
      if 256 ≤ code then true
      else if table code = decide (code ≠ 10) then
        regexProgDotCheckFuel table fuel (code + 1)
      else false

theorem regexProgDotCheckFuel_succ (table : Nat → Bool) (fuel code : Nat) :
    regexProgDotCheckFuel table (fuel + 1) code =
      (if 256 ≤ code then true
       else if table code = decide (code ≠ 10) then
         regexProgDotCheckFuel table fuel (code + 1)
       else false) := rfl

def regexProgSetIsDot (set : RegexSetModel) : Bool :=
  if set.negated = false then false
  else if 0 < set.specials.length then false
  else regexProgDotCheckFuel set.table 256 0

theorem regexProgDotCheckFuel_ok (table : Nat → Bool)
    (h : ∀ c < 256, table c = decide (c ≠ 10)) :
    ∀ fuel code, regexProgDotCheckFuel table fuel code = true := by
  intro fuel
  induction fuel with
  | zero => intro code; rfl
  | succ f ih =>
      intro code
      rw [regexProgDotCheckFuel_succ]
      by_cases hge : 256 ≤ code
      · simp [hge]
      · have hc : code < 256 := by omega
        simp [hge, h code hc]
        exact ih (code + 1)

theorem regexProgDotCheckFuel_true_spec (table : Nat → Bool) :
    ∀ (fuel code : Nat), regexProgDotCheckFuel table fuel code = true →
      ∀ k, code ≤ k → k < 256 → k < code + fuel →
        table k = decide (k ≠ 10) := by
  intro fuel
  induction fuel with
  | zero =>
      intro code h k hk1 hk2 hk3
      omega
  | succ f ih =>
      intro code h k hk1 hk2 hk3
      rw [regexProgDotCheckFuel_succ] at h
      by_cases hge : 256 ≤ code
      · omega
      · have hc : code < 256 := by omega
        by_cases ht : table code = decide (code ≠ 10)
        · rw [if_neg hge, if_pos ht] at h
          by_cases hkc : k = code
          · rw [hkc]; exact ht
          · exact ih (code + 1) h k (by omega) hk2 (by omega)
        · rw [if_neg hge, if_neg ht] at h
          cases h

theorem regexProgDotCheckFuel_iff (table : Nat → Bool) :
    regexProgDotCheckFuel table 256 0 = true ↔
      ∀ k < 256, table k = decide (k ≠ 10) := by
  constructor
  · intro h k hk
    exact regexProgDotCheckFuel_true_spec table 256 0 h k (by omega) hk (by omega)
  · intro h
    exact regexProgDotCheckFuel_ok table h 256 0

theorem regexProgSetIsDot_not_negated (set : RegexSetModel)
    (h : set.negated = false) : regexProgSetIsDot set = false := by
  unfold regexProgSetIsDot
  simp [h]

theorem regexProgSetIsDot_specials (set : RegexSetModel)
    (hn : set.negated = true) (hs : 0 < set.specials.length) :
    regexProgSetIsDot set = false := by
  unfold regexProgSetIsDot
  simp [hn, hs]

theorem regexProgSetIsDot_true_iff (set : RegexSetModel) :
    regexProgSetIsDot set = true ↔
      set.negated = true ∧ set.specials.length = 0 ∧
        ∀ k < 256, set.table k = decide (k ≠ 10) := by
  unfold regexProgSetIsDot
  constructor
  · intro h
    by_cases hneg : set.negated = false
    · simp [hneg] at h
    · have hnt : set.negated = true := by
        cases hval : set.negated with
        | true => rfl
        | false => exact absurd hval hneg
      by_cases hs : 0 < set.specials.length
      · simp [hneg, hs] at h
      · have hlen : set.specials.length = 0 := by omega
        simp only [if_neg hneg, if_neg hs] at h
        refine ⟨hnt, hlen, ?_⟩
        exact (regexProgDotCheckFuel_iff set.table).mp h
  · intro h
    rcases h with ⟨hnt, hlen, htab⟩
    have hnot : ¬ set.negated = false := by
      rw [hnt]
      decide
    have hspec : ¬ 0 < set.specials.length := by
      rw [hlen]
      decide
    simp only [if_neg hnot, if_neg hspec]
    exact (regexProgDotCheckFuel_iff set.table).mpr htab

theorem regexProgSetIsDot_dot : regexProgSetIsDot regexSetDot = true := by
  apply (regexProgSetIsDot_true_iff regexSetDot).mpr
  refine ⟨rfl, rfl, ?_⟩
  intro k hk
  simp [regexSetDot, hk]

/-- Flatten special ranges into the source's flat `[lo, hi, ...]` layout. -/
def regexProgSpecialsFlat : List (Nat × Nat) → List Nat
  | [] => []
  | (lo, hi) :: rest => lo :: hi :: regexProgSpecialsFlat rest

/-- Fuel scan for `regexprog_set_ranges` (`regexprog.x:336`–`363`). The
source walks codes `0..255` tracking the current run and pushes closed run
endpoints into `out`. -/
def regexProgRangesScanFuel (set : RegexSetModel) :
    Nat → Nat → Bool → Nat → List Nat → List Nat
  | 0, _, _, _, out => out
  | fuel + 1, code, inRun, runStart, out =>
      if 256 ≤ code then
        (if inRun then out ++ [runStart, 255] else out)
      else if regexSetMatches set code then
        if inRun then
          regexProgRangesScanFuel set fuel (code + 1) true runStart out
        else
          regexProgRangesScanFuel set fuel (code + 1) true code out
      else
        if inRun then
          regexProgRangesScanFuel set fuel (code + 1) false 0 (out ++ [runStart, code - 1])
        else
          regexProgRangesScanFuel set fuel (code + 1) false 0 out

theorem regexProgRangesScanFuel_succ (set : RegexSetModel) (fuel code : Nat)
    (inRun : Bool) (runStart : Nat) (out : List Nat) :
    regexProgRangesScanFuel set (fuel + 1) code inRun runStart out =
      (if 256 ≤ code then
        (if inRun then out ++ [runStart, 255] else out)
       else if regexSetMatches set code then
        if inRun then
          regexProgRangesScanFuel set fuel (code + 1) true runStart out
        else
          regexProgRangesScanFuel set fuel (code + 1) true code out
       else
        if inRun then
          regexProgRangesScanFuel set fuel (code + 1) false 0 (out ++ [runStart, code - 1])
        else
          regexProgRangesScanFuel set fuel (code + 1) false 0 out) := rfl

def regexProgRangesScan (set : RegexSetModel) : List Nat :=
  regexProgRangesScanFuel set 257 0 false 0 []

/-- `regexprog_set_ranges` (`regexprog.x:336`–`363`). -/
def regexProgSetRanges (set : RegexSetModel) : List Nat :=
  let base := regexProgRangesScan set
  if set.negated then base else base ++ regexProgSpecialsFlat set.specials

theorem regexProgSpecialsFlat_length_even (sp : List (Nat × Nat)) :
    ∃ j, (regexProgSpecialsFlat sp).length = 2 * j := by
  induction sp with
  | nil => exact ⟨0, rfl⟩
  | cons p rest ih =>
      rcases p with ⟨lo, hi⟩
      rcases ih with ⟨j, hj⟩
      refine ⟨j + 1, ?_⟩
      simp [regexProgSpecialsFlat, hj]
      omega

theorem regexProgSpecialsFlat_mem (sp : List (Nat × Nat)) (x : Nat) :
    x ∈ regexProgSpecialsFlat sp ↔
      ∃ p ∈ sp, x = p.1 ∨ x = p.2 := by
  induction sp with
  | nil => simp [regexProgSpecialsFlat]
  | cons p rest ih =>
      rcases p with ⟨lo, hi⟩
      simp [regexProgSpecialsFlat, ih, or_assoc, or_left_comm, or_comm]

theorem regexProgRangesScanFuel_length_even (set : RegexSetModel) :
    ∀ (fuel code runStart : Nat) (inRun : Bool) (out : List Nat),
      (∃ k, out.length = 2 * k) →
      ∃ k, (regexProgRangesScanFuel set fuel code inRun runStart out).length = 2 * k := by
  intro fuel
  induction fuel with
  | zero =>
      intro code runStart inRun out h
      exact h
  | succ f ih =>
      intro code runStart inRun out h
      rw [regexProgRangesScanFuel_succ]
      by_cases hge : 256 ≤ code
      · simp [hge]
        by_cases hr : inRun
        · simp [hr]
          rcases h with ⟨k, hk⟩
          refine ⟨k + 1, ?_⟩
          simp [hk]
          omega
        · simp [hr]
          exact h
      · simp [hge]
        by_cases hm : regexSetMatches set code = true
        · simp [hm]
          by_cases hr : inRun
          · simp [hr]
            exact ih (code + 1) runStart true out h
          · simp [hr]
            exact ih (code + 1) code true out h
        · have hmf : regexSetMatches set code = false := Bool.eq_false_iff.mpr hm
          simp [hmf]
          by_cases hr : inRun
          · simp [hr]
            rcases h with ⟨k, hk⟩
            have h' : ∃ k', (out ++ [runStart, code - 1]).length = 2 * k' := by
              refine ⟨k + 1, ?_⟩
              simp [hk]
              omega
            exact ih (code + 1) 0 false (out ++ [runStart, code - 1]) h'
          · simp [hr]
            exact ih (code + 1) 0 false out h

theorem regexProgSetRanges_length_even (set : RegexSetModel) :
    ∃ k, (regexProgSetRanges set).length = 2 * k := by
  unfold regexProgSetRanges regexProgRangesScan
  have hbase := regexProgRangesScanFuel_length_even set 257 0 0 false [] ⟨0, rfl⟩
  by_cases hn : set.negated = true
  · simp [hn]
    exact hbase
  · have hnf : set.negated = false := by
      cases hval : set.negated with
      | false => rfl
      | true => exact absurd hval hn
    simp [hnf]
    rcases hbase with ⟨k, hk⟩
    rcases regexProgSpecialsFlat_length_even set.specials with ⟨j, hj⟩
    refine ⟨k + j, ?_⟩
    rw [hk, hj]
    omega

theorem regexProgSetRanges_mem_nonneg_specials (set : RegexSetModel)
    (hn : set.negated = false) (x : Nat) :
    x ∈ regexProgSetRanges set ↔
      x ∈ regexProgRangesScan set ∨
        ∃ p ∈ set.specials, x = p.1 ∨ x = p.2 := by
  unfold regexProgSetRanges
  simp [hn, regexProgSpecialsFlat_mem]

/-- `regexprog_append_patches` (`regexprog.x:70`–`84`): copy both patch lists
in order, i.e. list concatenation. -/
def regexProgAppendPatches (a b : List Nat) : List Nat := a ++ b

theorem regexProgAppendPatches_length (a b : List Nat) :
    (regexProgAppendPatches a b).length = a.length + b.length := by
  simp [regexProgAppendPatches]

theorem regexProgAppendPatches_mem (a b : List Nat) (x : Nat) :
    x ∈ regexProgAppendPatches a b ↔ x ∈ a ∨ x ∈ b := by
  simp [regexProgAppendPatches]

theorem regexProgAppendPatches_nil_left (b : List Nat) :
    regexProgAppendPatches [] b = b := rfl

theorem regexProgAppendPatches_nil_right (a : List Nat) :
    regexProgAppendPatches a [] = a := by
  simp [regexProgAppendPatches]

/-- Validation error tags of `regexprog_validate` (`regexprog.x:483`–`510`). -/
inductive RegexProgError where
  | ok
  | unexpectedParen
  | trailingBackslash
  | missingBracket
  | missingParen
  deriving DecidableEq, Repr

/-- State machine of `regexprog_validate` (`regexprog.x:483`–`510`); state is
`(parens, in_class, escaped)` and the list is the unread suffix. -/
def regexProgValidateGo : List Nat → Nat → Bool → Bool → RegexProgError
  | [], parens, inClass, escaped =>
      if escaped then .trailingBackslash
      else if inClass then .missingBracket
      else if 0 < parens then .missingParen
      else .ok
  | ch :: rest, parens, inClass, escaped =>
      if escaped then regexProgValidateGo rest parens inClass false
      else if ch = 92 then regexProgValidateGo rest parens inClass true
      else if inClass then
        if ch = 93 then regexProgValidateGo rest parens false false
        else regexProgValidateGo rest parens true false
      else if ch = 91 then regexProgValidateGo rest parens true false
      else if ch = 40 then regexProgValidateGo rest (parens + 1) false false
      else if ch = 41 then
        if parens = 0 then .unexpectedParen
        else regexProgValidateGo rest (parens - 1) false false
      else regexProgValidateGo rest parens false false

def regexProgValidate (pattern : List Nat) : RegexProgError :=
  regexProgValidateGo pattern 0 false false

theorem regexProgValidate_nil : regexProgValidate [] = .ok := rfl

theorem regexProgValidate_single_backslash :
    regexProgValidate [92] = .trailingBackslash := by decide

theorem regexProgValidate_trailing_escape_priority :
    regexProgValidate [91, 92] = .trailingBackslash := by decide

theorem regexProgValidate_missing_bracket :
    regexProgValidate [91, 97] = .missingBracket := by decide

theorem regexProgValidate_missing_paren :
    regexProgValidate [40, 97] = .missingParen := by decide

theorem regexProgValidate_unexpected_paren :
    regexProgValidate [41] = .unexpectedParen := by decide

theorem regexProgValidate_balanced_parens :
    regexProgValidate [40, 40, 41, 41] = .ok := by decide

theorem regexProgValidate_extra_close :
    regexProgValidate [40, 41, 41] = .unexpectedParen := by decide

theorem regexProgValidate_escaped_paren_is_literal :
    regexProgValidate [92, 41] = .ok := by decide

theorem regexProgValidate_escaped_backslash_then_close :
    regexProgValidate [92, 92, 41] = .unexpectedParen := by decide

theorem regexProgValidate_paren_in_class_ignored :
    regexProgValidate [91, 41, 93] = .ok := by decide

theorem regexProgValidate_escaped_close_in_class :
    regexProgValidate [91, 92, 93, 93] = .ok := by decide

theorem regexProgValidate_escape_pair_always_ok (c : Nat) :
    regexProgValidate [92, c] = .ok := by
  have hgo : regexProgValidateGo [92, c] 0 false false = .ok := by
    simp [regexProgValidateGo]
  exact hgo

theorem regexProgValidate_digits_ok (l : List Nat)
    (h : ∀ c ∈ l, 48 ≤ c ∧ c ≤ 57) : regexProgValidate l = .ok := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
      have hc := h c (by simp)
      have hrest : ∀ x ∈ rest, 48 ≤ x ∧ x ≤ 57 := by
        intro x hx
        exact h x (by simp [hx])
      have hrec := ih hrest
      unfold regexProgValidate
      simp only [regexProgValidateGo]
      have h1 : c ≠ 92 := by omega
      have h2 : c ≠ 91 := by omega
      have h3 : c ≠ 40 := by omega
      have h4 : c ≠ 41 := by omega
      simp only [if_neg (by decide : ¬ (false = true)), h1, if_false, h2, h3, h4]
      exact hrec

/-- `regexprog_skip_nop` (`regexprog.x:533`–`547`) with the source guard
`insts.length + 5`; `-1` is represented by `none`. -/
def regexProgSkipNopFuel (insts : List ProgInst) : Nat → Nat → Option Nat
  | 0, pc => if pc < insts.length then some pc else none
  | fuel + 1, pc =>
      if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        if inst.op = rpInstNop ∨ inst.op = rpInstCapture then
          regexProgSkipNopFuel insts fuel inst.out
        else some pc
      else none

theorem regexProgSkipNopFuel_zero (insts : List ProgInst) (pc : Nat) :
    regexProgSkipNopFuel insts 0 pc =
      (if pc < insts.length then some pc else none) := rfl

theorem regexProgSkipNopFuel_succ (insts : List ProgInst) (fuel pc : Nat) :
    regexProgSkipNopFuel insts (fuel + 1) pc =
      (if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        if inst.op = rpInstNop ∨ inst.op = rpInstCapture then
          regexProgSkipNopFuel insts fuel inst.out
        else some pc
       else none) := rfl

def regexProgSkipNop (insts : List ProgInst) (start : Nat) : Option Nat :=
  regexProgSkipNopFuel insts (insts.length + 5) start

theorem regexProgSkipNopFuel_some_lt (insts : List ProgInst) :
    ∀ (fuel pc q : Nat), regexProgSkipNopFuel insts fuel pc = some q →
      q < insts.length := by
  intro fuel
  induction fuel with
  | zero =>
      intro pc q h
      rw [regexProgSkipNopFuel_zero] at h
      by_cases hp : pc < insts.length
      · rw [if_pos hp] at h
        simp only [Option.some.injEq] at h
        subst h
        exact hp
      · rw [if_neg hp] at h
        simp at h
  | succ f ih =>
      intro pc q h
      rw [regexProgSkipNopFuel_succ] at h
      by_cases hp : pc < insts.length
      · rw [if_pos hp] at h
        dsimp only at h
        by_cases hskip : (insts.getD pc progInstDefault).op = rpInstNop ∨
              (insts.getD pc progInstDefault).op = rpInstCapture
        · rw [if_pos hskip] at h
          exact ih _ q h
        · rw [if_neg hskip] at h
          simp only [Option.some.injEq] at h
          subst h
          exact hp
      · rw [if_neg hp] at h
        simp at h

theorem regexProgSkipNopFuel_stop (insts : List ProgInst)
    (fuel pc : Nat) (hp : pc < insts.length)
    (hstop : ¬ ((insts.getD pc progInstDefault).op = rpInstNop ∨
      (insts.getD pc progInstDefault).op = rpInstCapture))
    (hf : 0 < fuel) :
    regexProgSkipNopFuel insts fuel pc = some pc := by
  cases fuel with
  | zero => omega
  | succ f =>
      rw [regexProgSkipNopFuel_succ]
      rw [if_pos hp]
      dsimp only
      rw [if_neg hstop]

theorem regexProgSkipNopFuel_invalid (insts : List ProgInst)
    (fuel pc : Nat) (h : insts.length ≤ pc) :
    regexProgSkipNopFuel insts fuel pc = none := by
  have hp : ¬ pc < insts.length := by omega
  cases fuel with
  | zero => rw [regexProgSkipNopFuel_zero]; simp [hp]
  | succ f => rw [regexProgSkipNopFuel_succ]; simp [hp]

theorem regexProgSkipNop_empty (start : Nat) :
    regexProgSkipNop [] start = none := by
  unfold regexProgSkipNop
  exact regexProgSkipNopFuel_invalid [] (0 + 5) start (by simp)

theorem regexProgSkipNop_invalid (insts : List ProgInst) (start : Nat)
    (h : insts.length ≤ start) :
    regexProgSkipNop insts start = none := by
  unfold regexProgSkipNop
  exact regexProgSkipNopFuel_invalid insts (insts.length + 5) start h

def progExampleChain : List ProgInst :=
  [ { op := rpInstNop, out := 1, arg := 0, rune := [] },
    { op := rpInstCapture, out := 2, arg := 0, rune := [] },
    { op := rpInstRune, out := 3, arg := 0, rune := [97] } ]

theorem regexProgSkipNop_chain :
    regexProgSkipNop progExampleChain 0 = some 2 := by decide

theorem regexProgSkipNop_from_capture :
    regexProgSkipNop progExampleChain 1 = some 2 := by decide

theorem regexProgSkipNop_stops_at_rune :
    regexProgSkipNop progExampleChain 2 = some 2 := by decide

theorem regexProgSkipNop_bad_target :
    regexProgSkipNop
      [ { op := rpInstNop, out := 9, arg := 0, rune := [] } ] 0 = none := by decide

/-- `regexprog_inst_op_normalized` (`regexprog.x:549`–`554`). -/
def regexProgInstOpNormalized (op : Nat) : Nat :=
  if op = rpInstRune1 ∨ op = rpInstRuneAny ∨ op = rpInstRuneAnyNotNl then
    rpInstRune
  else op

theorem regexProgInstOpNormalized_rune1 :
    regexProgInstOpNormalized rpInstRune1 = rpInstRune := by decide

theorem regexProgInstOpNormalized_runeAny :
    regexProgInstOpNormalized rpInstRuneAny = rpInstRune := by decide

theorem regexProgInstOpNormalized_runeAnyNotNl :
    regexProgInstOpNormalized rpInstRuneAnyNotNl = rpInstRune := by decide

theorem regexProgInstOpNormalized_rune :
    regexProgInstOpNormalized rpInstRune = rpInstRune := by decide

theorem regexProgInstOpNormalized_alt :
    regexProgInstOpNormalized rpInstAlt = rpInstAlt := by decide

theorem regexProgInstOpNormalized_idempotent (op : Nat) :
    regexProgInstOpNormalized (regexProgInstOpNormalized op) =
      regexProgInstOpNormalized op := by
  unfold regexProgInstOpNormalized rpInstRune rpInstRune1 rpInstRuneAny rpInstRuneAnyNotNl
  by_cases h : op = 8 ∨ op = 9 ∨ op = 10
  · rw [if_pos h]
    have h7 : ¬ ((7 : Nat) = 8 ∨ (7 : Nat) = 9 ∨ (7 : Nat) = 10) := by decide
    rw [if_neg h7]
  · rw [if_neg h]
    rw [if_neg h]

theorem regexProgInstOpNormalized_eq_rune_iff (op : Nat) :
    regexProgInstOpNormalized op = rpInstRune ↔
      op = rpInstRune ∨ op = rpInstRune1 ∨ op = rpInstRuneAny ∨
        op = rpInstRuneAnyNotNl := by
  unfold regexProgInstOpNormalized rpInstRune rpInstRune1 rpInstRuneAny rpInstRuneAnyNotNl
  by_cases h : op = 8 ∨ op = 9 ∨ op = 10
  · rw [if_pos h]
    rcases h with h | h | h <;> simp [h]
  · have h8 : op ≠ 8 := by intro e; exact h (Or.inl e)
    have h9 : op ≠ 9 := by intro e; exact h (Or.inr (Or.inl e))
    have h10 : op ≠ 10 := by intro e; exact h (Or.inr (Or.inr e))
    rw [if_neg h]
    simp [h8, h9, h10]

/-- Body loop of `regexprog_prefix` (`regexprog.x:556`–`582`). Accumulates
runes in reverse; returns `(prefix, final_pc_option)`. -/
def regexProgPrefixLoop (insts : List ProgInst) :
    Nat → Nat → List Nat → List Nat × Option Nat
  | 0, pc, acc => (acc.reverse, if pc < insts.length then some pc else none)
  | fuel + 1, pc, acc =>
      if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        let op := regexProgInstOpNormalized inst.op
        if op = rpInstRune ∧ inst.rune.length = 1 ∧ (inst.arg &&& rpFlagFoldCase) = 0 then
          let rune0 := inst.rune.getD 0 0
          match regexProgSkipNopFuel insts (insts.length + 5) inst.out with
          | some q => regexProgPrefixLoop insts fuel q (rune0 :: acc)
          | none => (acc.reverse ++ [rune0], none)
        else (acc.reverse, some pc)
      else (acc.reverse, none)

/-- `regexprog_prefix` (`regexprog.x:556`–`582`): the returned string is a
list of scalar codes. -/
def regexProgPrefix (insts : List ProgInst) (start : Nat) : List Nat × Bool :=
  match regexProgSkipNopFuel insts (insts.length + 5) start with
  | none => ([], false)
  | some first =>
      let fi := insts.getD first progInstDefault
      if regexProgInstOpNormalized fi.op ≠ rpInstRune ∨ fi.rune.length ≠ 1 then
        ([], fi.op = rpInstMatch)
      else
        let r := regexProgPrefixLoop insts (insts.length + 5) first []
        let complete :=
          match r.2 with
          | some pc => (insts.getD pc progInstDefault).op = rpInstMatch
          | none => false
        (r.1, complete)

def progRune (code out : Nat) : ProgInst :=
  { op := rpInstRune, out := out, arg := 0, rune := [code] }

def progMatch (out : Nat) : ProgInst :=
  { op := rpInstMatch, out := out, arg := 0, rune := [] }

theorem regexProgPrefix_two_runes :
    regexProgPrefix [progRune 97 1, progRune 98 2, progMatch 0] 0 =
      ([97, 98], true) := by decide

theorem regexProgPrefix_one_rune :
    regexProgPrefix [progRune 97 1, progMatch 0] 0 = ([97], true) := by decide

theorem regexProgPrefix_rune_then_fail :
    regexProgPrefix [progRune 97 1,
      { op := rpInstFail, out := 0, arg := 0, rune := [] }] 0 =
      ([97], false) := by decide

theorem regexProgPrefix_rune_then_capture_match :
    regexProgPrefix [progRune 97 1,
      { op := rpInstCapture, out := 2, arg := 0, rune := [] },
      progMatch 0] 0 =
      ([97], true) := by decide

theorem regexProgPrefix_skips_nop :
    regexProgPrefix [{ op := rpInstNop, out := 1, arg := 0, rune := [] },
      progRune 97 2, progMatch 0] 0 = ([97], true) := by decide

theorem regexProgPrefix_fold_rune_stops :
    regexProgPrefix [{ op := rpInstRune, out := 1, arg := 1, rune := [97] },
      progMatch 0] 0 = ([], false) := by decide

theorem regexProgPrefix_match_first :
    regexProgPrefix [progMatch 0] 0 = ([], true) := by decide

theorem regexProgPrefix_rune1_ok :
    regexProgPrefix [{ op := rpInstRune1, out := 1, arg := 0, rune := [97] },
      progMatch 0] 0 = ([97], true) := by decide

theorem regexProgPrefix_multi_rune_class_stops :
    regexProgPrefix [{ op := rpInstRune, out := 1, arg := 0, rune := [97, 98] },
      progMatch 0] 0 = ([], false) := by decide

theorem regexProgPrefix_empty_prog (start : Nat) :
    regexProgPrefix [] start = ([], false) := by
  unfold regexProgPrefix
  have h := regexProgSkipNopFuel_invalid ([] : List ProgInst) ((([] : List ProgInst).length) + 5) start (by simp)
  rw [h]

/-- `regexprog_start_cond` (`regexprog.x:584`–`603`). -/
def regexProgStartCondAux (insts : List ProgInst) : Nat → Nat → Nat → Nat
  | 0, pc, flag => flag
  | fuel + 1, pc, flag =>
      if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        if inst.op = rpInstEmptyWidth then
          regexProgStartCondAux insts fuel inst.out (flag ||| inst.arg)
        else if inst.op = rpInstFail then 255
        else if inst.op = rpInstCapture ∨ inst.op = rpInstNop then
          regexProgStartCondAux insts fuel inst.out flag
        else flag
      else flag

theorem regexProgStartCondAux_succ (insts : List ProgInst) (fuel pc flag : Nat) :
    regexProgStartCondAux insts (fuel + 1) pc flag =
      (if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        if inst.op = rpInstEmptyWidth then
          regexProgStartCondAux insts fuel inst.out (flag ||| inst.arg)
        else if inst.op = rpInstFail then 255
        else if inst.op = rpInstCapture ∨ inst.op = rpInstNop then
          regexProgStartCondAux insts fuel inst.out flag
        else flag
       else flag) := rfl

def regexProgStartCond (insts : List ProgInst) (start : Nat) : Nat :=
  regexProgStartCondAux insts (insts.length + 5) start 0

theorem regexProgStartCondAux_invalid (insts : List ProgInst) :
    ∀ (fuel pc flag : Nat), ¬ pc < insts.length →
      regexProgStartCondAux insts fuel pc flag = flag := by
  intro fuel
  induction fuel with
  | zero => intro pc flag h; rfl
  | succ f ih =>
      intro pc flag h
      rw [regexProgStartCondAux_succ]
      simp [h]

theorem regexProgStartCond_invalid (insts : List ProgInst) (start : Nat)
    (h : insts.length ≤ start) :
    regexProgStartCond insts start = 0 := by
  unfold regexProgStartCond
  exact regexProgStartCondAux_invalid insts (insts.length + 5) start 0 (by omega)

theorem regexProgStartCond_empty (start : Nat) :
    regexProgStartCond [] start = 0 :=
  regexProgStartCond_invalid [] start (by simp)

theorem regexProgStartCond_fail :
    regexProgStartCond [{ op := rpInstFail, out := 0, arg := 0, rune := [] }] 0 =
      255 := by decide

theorem regexProgStartCond_empty_width_begin_line :
    regexProgStartCond [{ op := rpInstEmptyWidth, out := 1, arg := 1, rune := [] }] 0 =
      1 := by decide

theorem regexProgStartCond_or_two_widths :
    regexProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 1, rune := [] },
        { op := rpInstEmptyWidth, out := 2, arg := 2, rune := [] } ] 0 = 3 := by decide

theorem regexProgStartCond_nop_capture_skip :
    regexProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 4, rune := [] },
        { op := rpInstNop, out := 2, arg := 0, rune := [] },
        { op := rpInstCapture, out := 3, arg := 0, rune := [] },
        progMatch 0 ] 0 = 4 := by decide

theorem regexProgStartCond_fail_after_width :
    regexProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 4, rune := [] },
        { op := rpInstFail, out := 0, arg := 0, rune := [] } ] 0 = 255 := by decide

theorem regexProgStartCond_rune_stops :
    regexProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 2, rune := [] },
        progRune 97 2, progMatch 0 ] 0 = 2 := by decide

theorem regexProgStartCond_bad_nop_target :
    regexProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 8, rune := [] },
        { op := rpInstNop, out := 9, arg := 0, rune := [] } ] 0 = 8 := by decide

/-! ### Quoting runes and hex escape formatting (`regexprog_quote_runes`) -/

def regexProgQuoteRunesBody : List Nat → List Nat
  | [] => []
  | code :: rest =>
      let piece :=
        if code = 10 then [92, 110]
        else if code = 13 then [92, 114]
        else if code = 9 then [92, 116]
        else if code = 34 then [92, 34]
        else if code = 92 then [92, 92]
        else if 32 ≤ code ∧ code < 127 then [code]
        else if code < 32 then
          92 :: 120 ::
            (regsyntaxHex ((code >>> 4) &&& 15) ++ regsyntaxHex (code &&& 15))
        else [code]
      piece ++ regexProgQuoteRunesBody rest

/-- `regexprog_quote_runes` (`regexprog.x:605`–`625`) at list level. The
`code < 32` branch emits `\x` followed by two lowercase hex digits, matching
the fixed source `regsyntax_hex((code >> 4) & 15)` / `regsyntax_hex(code & 15)`. -/
def regexProgQuoteRunes (runes : List Nat) : List Nat :=
  34 :: (regexProgQuoteRunesBody runes ++ [34])

theorem regexProgQuoteRunes_empty : regexProgQuoteRunes [] = [34, 34] := by decide

theorem regexProgQuoteRunes_length_ge_two (runes : List Nat) :
    2 ≤ (regexProgQuoteRunes runes).length := by
  unfold regexProgQuoteRunes
  simp

theorem regexProgQuoteRunes_special_examples :
    regexProgQuoteRunes [10] = [34, 92, 110, 34] ∧
    regexProgQuoteRunes [13] = [34, 92, 114, 34] ∧
    regexProgQuoteRunes [9] = [34, 92, 116, 34] ∧
    regexProgQuoteRunes [34] = [34, 92, 34, 34] ∧
    regexProgQuoteRunes [92] = [34, 92, 92, 34] ∧
    regexProgQuoteRunes [97] = [34, 97, 34] ∧
    regexProgQuoteRunes [127] = [34, 127, 34] := by decide

/-- Control bytes are rendered as two lowercase hex digits. -/
theorem regexProgQuoteRunes_code11_hex :
    regexProgQuoteRunes [11] = [34, 92, 120, 48, 98, 34] := by decide

theorem regexProgQuoteRunes_code0_hex :
    regexProgQuoteRunes [0] = [34, 92, 120, 48, 48, 34] := by decide

theorem regexProgQuoteRunes_code31_hex :
    regexProgQuoteRunes [31] = [34, 92, 120, 49, 102, 34] := by decide


/-! ==========================================================================
    9. `rsyn.x` — range algebra, number parsing, quoting, AST accessors
    ========================================================================== -/

/-- `rsyn_is_digit` (`rsyn.x:52`–`55`). -/
def rsynIsDigit (ch : Nat) : Bool := decide (48 ≤ ch ∧ ch ≤ 57)

theorem rsynIsDigit_iff (ch : Nat) :
    rsynIsDigit ch = true ↔ 48 ≤ ch ∧ ch ≤ 57 := by
  simp [rsynIsDigit]

theorem rsynIsDigit_examples :
    rsynIsDigit 48 = true ∧ rsynIsDigit 57 = true ∧
    rsynIsDigit 47 = false ∧ rsynIsDigit 58 = false := by decide

/-- Stateful `rsyn_parse_number` (`rsyn.x:57`–`64`) as a pure function
returning `(value, newPos)`. `fuel` is `pattern.length - pos + 1`. -/
def rsynParseNumberAux (pattern : List Nat) : Nat → Nat → Nat → Nat × Nat
  | 0, pos, value => (value, pos)
  | fuel + 1, pos, value =>
      let ch := pattern.getD pos 0
      if pos < pattern.length ∧ 48 ≤ ch ∧ ch ≤ 57 then
        rsynParseNumberAux pattern fuel (pos + 1) (value * 10 + (ch - 48))
      else (value, pos)

theorem rsynParseNumberAux_zero (pattern : List Nat) (pos value : Nat) :
    rsynParseNumberAux pattern 0 pos value = (value, pos) := rfl

theorem rsynParseNumberAux_succ (pattern : List Nat) (fuel pos value : Nat) :
    rsynParseNumberAux pattern (fuel + 1) pos value =
      (let ch := pattern.getD pos 0
       if pos < pattern.length ∧ 48 ≤ ch ∧ ch ≤ 57 then
         rsynParseNumberAux pattern fuel (pos + 1) (value * 10 + (ch - 48))
       else (value, pos)) := rfl

def rsynParseNumber (pattern : List Nat) (pos : Nat) : Nat × Nat :=
  rsynParseNumberAux pattern (pattern.length - pos + 1) pos 0

theorem rsynParseNumber_examples :
    rsynParseNumber [49, 50, 51, 120] 0 = (123, 3) ∧
    rsynParseNumber [48, 48, 55] 0 = (7, 3) ∧
    rsynParseNumber [120] 0 = (0, 0) ∧
    rsynParseNumber [49, 50] 1 = (2, 2) ∧
    rsynParseNumber [] 0 = (0, 0) := by decide

theorem rsynParseNumberAux_pos_ge (pattern : List Nat) :
    ∀ (fuel pos value : Nat), pos ≤ (rsynParseNumberAux pattern fuel pos value).2 := by
  intro fuel
  induction fuel with
  | zero =>
      intro pos value
      simp [rsynParseNumberAux_zero]
  | succ f ih =>
      intro pos value
      rw [rsynParseNumberAux_succ]
      dsimp only
      by_cases h : pos < pattern.length ∧ 48 ≤ pattern.getD pos 0 ∧
          pattern.getD pos 0 ≤ 57
      · rw [if_pos h]
        exact Nat.le_trans (Nat.le_succ pos) (ih (pos + 1) _)
      · rw [if_neg h]
        exact Nat.le_refl pos

theorem rsynParseNumber_pos_ge (pattern : List Nat) (pos : Nat) :
    pos ≤ (rsynParseNumber pattern pos).2 :=
  rsynParseNumberAux_pos_ge pattern _ pos 0

theorem rsynParseNumberAux_pos_le (pattern : List Nat) :
    ∀ (fuel pos value : Nat), pos ≤ pattern.length →
      (rsynParseNumberAux pattern fuel pos value).2 ≤ pattern.length := by
  intro fuel
  induction fuel with
  | zero =>
      intro pos value h
      simp [rsynParseNumberAux_zero]
      exact h
  | succ f ih =>
      intro pos value h
      rw [rsynParseNumberAux_succ]
      dsimp only
      by_cases hc : pos < pattern.length ∧ 48 ≤ pattern.getD pos 0 ∧
          pattern.getD pos 0 ≤ 57
      · rw [if_pos hc]
        apply ih
        omega
      · rw [if_neg hc]
        exact h

theorem rsynParseNumber_pos_le (pattern : List Nat) (pos : Nat)
    (h : pos ≤ pattern.length) : (rsynParseNumber pattern pos).2 ≤ pattern.length :=
  rsynParseNumberAux_pos_le pattern _ pos 0 h

/-- `rsyn_negate_ranges` (`rsyn.x:66`–`85`) on the source's flat
`[lo, hi, ...]` representation. -/
def rsynNegateRangesAux : List Nat → Nat → List Nat → List Nat
  | [], cursor, out =>
      if cursor ≤ 1114111 then out ++ [cursor, 1114111] else out
  | [lo], cursor, out =>
      if cursor ≤ 1114111 then out ++ [cursor, 1114111] else out
  | lo :: hi :: rest, cursor, out =>
      let out' := if cursor < lo then out ++ [cursor, lo - 1] else out
      let cursor' := if hi + 1 > cursor then hi + 1 else cursor
      rsynNegateRangesAux rest cursor' out'

theorem rsynNegateRangesAux_nil (cursor : Nat) (out : List Nat) :
    rsynNegateRangesAux [] cursor out =
      (if cursor ≤ 1114111 then out ++ [cursor, 1114111] else out) := rfl

theorem rsynNegateRangesAux_single (lo cursor : Nat) (out : List Nat) :
    rsynNegateRangesAux [lo] cursor out =
      (if cursor ≤ 1114111 then out ++ [cursor, 1114111] else out) := rfl

theorem rsynNegateRangesAux_cons (lo hi : Nat) (rest : List Nat)
    (cursor : Nat) (out : List Nat) :
    rsynNegateRangesAux (lo :: hi :: rest) cursor out =
      (let out' := if cursor < lo then out ++ [cursor, lo - 1] else out
       let cursor' := if hi + 1 > cursor then hi + 1 else cursor
       rsynNegateRangesAux rest cursor' out') := rfl

def rsynNegateRanges (ranges : List Nat) : List Nat :=
  rsynNegateRangesAux ranges 0 []

theorem rsynNegateRanges_empty : rsynNegateRanges [] = [0, 1114111] := by decide

theorem rsynNegateRanges_full : rsynNegateRanges [0, 1114111] = [] := by decide

theorem rsynNegateRanges_examples :
    rsynNegateRanges [48, 57] = [0, 47, 58, 1114111] ∧
    rsynNegateRanges [0, 57] = [58, 1114111] ∧
    rsynNegateRanges [48, 1114111] = [0, 47] ∧
    rsynNegateRanges [10, 20, 30] = [0, 9, 21, 1114111] := by decide

/-- Range membership over the flat representation. -/
def rsynRangesContain : List Nat → Nat → Bool
  | [], _ => false
  | lo :: hi :: rest, c => decide (lo ≤ c ∧ c ≤ hi) || rsynRangesContain rest c
  | [_], _ => false

theorem rsynRangesContain_nil (c : Nat) : rsynRangesContain [] c = false := rfl

theorem rsynRangesContain_pair (lo hi c : Nat) :
    rsynRangesContain [lo, hi] c = true ↔ lo ≤ c ∧ c ≤ hi := by
  simp [rsynRangesContain]

theorem rsynRangesContain_cons (lo hi c : Nat) (rest : List Nat) :
    rsynRangesContain (lo :: hi :: rest) c = true ↔
      (lo ≤ c ∧ c ≤ hi) ∨ rsynRangesContain rest c = true := by
  simp [rsynRangesContain]

/-- Convert flat ranges to pairs (trailing odd element ignored, matching
`ranges.length() / 2` in `rsyn_sort_merge_ranges`). -/
def rsynPairsOf : List Nat → List (Nat × Nat)
  | [] => []
  | lo :: hi :: rest => (lo, hi) :: rsynPairsOf rest
  | [_] => []

def rsynFlattenPairs : List (Nat × Nat) → List Nat
  | [] => []
  | (lo, hi) :: rest => lo :: hi :: rsynFlattenPairs rest

theorem rsynPairsOf_flattenPairs (ps : List (Nat × Nat)) :
    rsynPairsOf (rsynFlattenPairs ps) = ps := by
  induction ps with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨lo, hi⟩
      simp [rsynFlattenPairs, rsynPairsOf, ih]

theorem rsynFlattenPairs_pairsOf_flatten (ps : List (Nat × Nat)) :
    rsynFlattenPairs (rsynPairsOf (rsynFlattenPairs ps)) = rsynFlattenPairs ps := by
  rw [rsynPairsOf_flattenPairs]

theorem rsynFlattenPairs_length (ps : List (Nat × Nat)) :
    (rsynFlattenPairs ps).length = 2 * ps.length := by
  induction ps with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨lo, hi⟩
      simp [rsynFlattenPairs, ih]
      omega

/-- Selection-sort pass helper for `rsyn_sort_merge_ranges` (`rsyn.x:87`–`127`). -/
def rsynFindMinIndex (pairs : List (Nat × Nat)) : Nat → Nat → Nat → Nat
  | 0, _, best => best
  | fuel + 1, j, best =>
      if j < pairs.length then
        let bestLo := (pairs.getD best (0, 0)).1
        let jLo := (pairs.getD j (0, 0)).1
        if jLo < bestLo then rsynFindMinIndex pairs fuel (j + 1) j
        else rsynFindMinIndex pairs fuel (j + 1) best
      else best

def rsynSetPairAt : List (Nat × Nat) → Nat → (Nat × Nat) → List (Nat × Nat)
  | [], _, _ => []
  | _ :: rest, 0, v => v :: rest
  | x :: rest, n + 1, v => x :: rsynSetPairAt rest n v

def rsynSwapPairAt (l : List (Nat × Nat)) (i j : Nat) : List (Nat × Nat) :=
  let pi := l.getD i (0, 0)
  let pj := l.getD j (0, 0)
  rsynSetPairAt (rsynSetPairAt l i pj) j pi

def rsynSelectionSortLoop (pairs : List (Nat × Nat)) : Nat → Nat → List (Nat × Nat)
  | 0, _ => pairs
  | fuel + 1, i =>
      if i < pairs.length then
        let m := rsynFindMinIndex pairs pairs.length (i + 1) i
        let next := if m ≠ i then rsynSwapPairAt pairs i m else pairs
        rsynSelectionSortLoop next fuel (i + 1)
      else pairs

def rsynSelectionSort (pairs : List (Nat × Nat)) : List (Nat × Nat) :=
  rsynSelectionSortLoop pairs pairs.length 0

def rsynMergePairsAux (out : List (Nat × Nat)) : List (Nat × Nat) → List (Nat × Nat)
  | [] => out
  | p :: rest =>
      match out.reverse with
      | [] => rsynMergePairsAux [p] rest
      | (lo0, hi0) :: revRest =>
          if p.1 ≤ hi0 + 1 then
            if p.2 > hi0 then
              rsynMergePairsAux ((lo0, p.2) :: revRest).reverse rest
            else rsynMergePairsAux out rest
          else rsynMergePairsAux (out ++ [p]) rest

def rsynMergePairs (pairs : List (Nat × Nat)) : List (Nat × Nat) :=
  rsynMergePairsAux [] pairs

/-- `rsyn_sort_merge_ranges` (`rsyn.x:87`–`127`): selection sort by `lo`,
then merge overlapping/adjacent runs and flatten. -/
def rsynSortMergeRanges (ranges : List Nat) : List Nat :=
  rsynFlattenPairs (rsynMergePairs (rsynSelectionSort (rsynPairsOf ranges)))

theorem rsynSortMergeRanges_empty : rsynSortMergeRanges [] = [] := by decide

theorem rsynSortMergeRanges_single :
    rsynSortMergeRanges [48, 57] = [48, 57] := by decide

theorem rsynSortMergeRanges_unsorted :
    rsynSortMergeRanges [65, 90, 48, 57] = [48, 57, 65, 90] := by decide

theorem rsynSortMergeRanges_adjacent :
    rsynSortMergeRanges [48, 57, 58, 65] = [48, 65] := by decide

theorem rsynSortMergeRanges_overlap :
    rsynSortMergeRanges [48, 57, 50, 60] = [48, 60] := by decide

theorem rsynSortMergeRanges_nested :
    rsynSortMergeRanges [65, 90, 70, 80] = [65, 90] := by decide

theorem rsynSortMergeRanges_three_merge :
    rsynSortMergeRanges [65, 90, 48, 57, 58, 65] = [48, 90] := by decide

theorem rsynSortMergeRanges_disjoint :
    rsynSortMergeRanges [9, 13, 32, 32] = [9, 13, 32, 32] := by decide

theorem rsynSortMergeRanges_word_shorthand :
    rsynSortMergeRanges [48, 57, 65, 90, 95, 95, 97, 122] =
      [48, 57, 65, 90, 95, 95, 97, 122] := by decide

theorem rsynSortMergeRanges_length_even (ranges : List Nat) :
    ∃ k, (rsynSortMergeRanges ranges).length = 2 * k := by
  unfold rsynSortMergeRanges
  refine ⟨(rsynMergePairs (rsynSelectionSort (rsynPairsOf ranges))).length, ?_⟩
  exact rsynFlattenPairs_length _

theorem rsynMergePairsAux_nil (out : List (Nat × Nat)) :
    rsynMergePairsAux out [] = out := rfl

theorem rsynMergePairsAux_cons_nil (p : Nat × Nat) (rest : List (Nat × Nat)) :
    rsynMergePairsAux [] (p :: rest) = rsynMergePairsAux [p] rest := rfl

theorem rsynMergePairsAux_cons_one (lo hi : Nat) (p : Nat × Nat)
    (rest : List (Nat × Nat)) :
    rsynMergePairsAux [(lo, hi)] (p :: rest) =
      (if p.1 ≤ hi + 1 then
        if p.2 > hi then rsynMergePairsAux [(lo, p.2)] rest
        else rsynMergePairsAux [(lo, hi)] rest
       else rsynMergePairsAux [(lo, hi), p] rest) := by
  simp [rsynMergePairsAux]

theorem rsynMergePairs_single (p : Nat × Nat) : rsynMergePairs [p] = [p] := rfl

theorem rsynMergePairs_two_adjacent (a b c d : Nat)
    (hlo : c ≤ b + 1) (hhi : d > b) :
    rsynMergePairs [(a, b), (c, d)] = [(a, d)] := by
  rw [rsynMergePairs, rsynMergePairsAux_cons_nil, rsynMergePairsAux_cons_one]
  rw [if_pos hlo, if_pos hhi, rsynMergePairsAux_nil]

theorem rsynMergePairs_two_nested (a b c d : Nat)
    (hlo : c ≤ b + 1) (hhi : d ≤ b) :
    rsynMergePairs [(a, b), (c, d)] = [(a, b)] := by
  rw [rsynMergePairs, rsynMergePairsAux_cons_nil, rsynMergePairsAux_cons_one]
  have hnot : ¬ d > b := by omega
  rw [if_pos hlo, if_neg hnot, rsynMergePairsAux_nil]

theorem rsynMergePairs_two_disjoint (a b c d : Nat)
    (hlo : ¬ c ≤ b + 1) :
    rsynMergePairs [(a, b), (c, d)] = [(a, b), (c, d)] := by
  rw [rsynMergePairs, rsynMergePairsAux_cons_nil, rsynMergePairsAux_cons_one]
  rw [if_neg hlo, rsynMergePairsAux_nil]

/-- `rsyn_shorthand_ranges` (`rsyn.x:129`–`157`). Any character other than
`d/D/w/W/s/S` takes the whitespace `else` branch, as in the source. -/
def rsynShorthandRanges (esc : Nat) : List Nat :=
  if esc = 100 ∨ esc = 68 then
    if esc = 68 then rsynNegateRanges [48, 57] else [48, 57]
  else if esc = 119 ∨ esc = 87 then
    let w := rsynSortMergeRanges [48, 57, 65, 90, 95, 95, 97, 122]
    if esc = 87 then rsynNegateRanges w else w
  else
    let s := rsynSortMergeRanges [9, 13, 32, 32]
    if esc = 83 then rsynNegateRanges s else s

theorem rsynShorthandRanges_d : rsynShorthandRanges 100 = [48, 57] := by decide

theorem rsynShorthandRanges_D :
    rsynShorthandRanges 68 = [0, 47, 58, 1114111] := by decide

theorem rsynShorthandRanges_w :
    rsynShorthandRanges 119 = [48, 57, 65, 90, 95, 95, 97, 122] := by decide

theorem rsynShorthandRanges_W :
    rsynShorthandRanges 87 = [0, 47, 58, 64, 91, 94, 96, 96, 123, 1114111] := by decide

theorem rsynShorthandRanges_s :
    rsynShorthandRanges 115 = [9, 13, 32, 32] := by decide

theorem rsynShorthandRanges_S :
    rsynShorthandRanges 83 = [0, 8, 14, 31, 33, 1114111] := by decide

theorem rsynShorthandRanges_other :
    rsynShorthandRanges 120 = [9, 13, 32, 32] := by decide

theorem rsynShorthandRanges_d_contain (c : Nat) :
    rsynRangesContain (rsynShorthandRanges 100) c = true ↔
      48 ≤ c ∧ c ≤ 57 := by
  rw [rsynShorthandRanges_d]
  exact (rsynRangesContain_pair 48 57 c)

theorem rsynShorthandRanges_D_contain (c : Nat) :
    rsynRangesContain (rsynShorthandRanges 68) c = true ↔
      c ≤ 1114111 ∧ ¬ (48 ≤ c ∧ c ≤ 57) := by
  rw [rsynShorthandRanges_D]
  simp [rsynRangesContain]
  omega

theorem rsynShorthandRanges_w_contain (c : Nat) :
    rsynRangesContain (rsynShorthandRanges 119) c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ c = 95 ∨ (97 ≤ c ∧ c ≤ 122) := by
  rw [rsynShorthandRanges_w]
  have hraw : rsynRangesContain [48, 57, 65, 90, 95, 95, 97, 122] c = true ↔
      (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (95 ≤ c ∧ c ≤ 95) ∨
        (97 ≤ c ∧ c ≤ 122) := by
    simp [rsynRangesContain]
  rw [hraw]
  constructor
  · intro h
    rcases h with h | h | h | h
    · exact Or.inl h
    · exact Or.inr (Or.inl h)
    · exact Or.inr (Or.inr (Or.inl (by omega)))
    · exact Or.inr (Or.inr (Or.inr h))
  · intro h
    rcases h with h | h | h | h
    · exact Or.inl h
    · exact Or.inr (Or.inl h)
    · exact Or.inr (Or.inr (Or.inl (by omega)))
    · exact Or.inr (Or.inr (Or.inr h))

/-- `rsyn_quote_runes` (`rsyn.x:829`–`846`) at list level. Non-printable
runes are rendered as `\u{...}` with lowercase hex digits from
`regsyntax_hex(code)`, as fixed in the source. -/
def rsynQuoteRunesBody : List Nat → List Nat
  | [] => []
  | code :: rest =>
      let piece :=
        if code = 34 then [92, 34]
        else if code = 92 then [92, 92]
        else if code = 10 then [92, 110]
        else if code = 13 then [92, 114]
        else if code = 9 then [92, 116]
        else if 32 ≤ code ∧ code < 127 then [code]
        else 92 :: 117 :: 123 :: (regsyntaxHex code ++ [125])
      piece ++ rsynQuoteRunesBody rest

def rsynQuoteRunes (runes : List Nat) : List Nat :=
  34 :: (rsynQuoteRunesBody runes ++ [34])

theorem rsynQuoteRunes_empty : rsynQuoteRunes [] = [34, 34] := by decide

theorem rsynQuoteRunes_length_ge_two (runes : List Nat) :
    2 ≤ (rsynQuoteRunes runes).length := by
  unfold rsynQuoteRunes
  simp

theorem rsynQuoteRunes_special_examples :
    rsynQuoteRunes [34] = [34, 92, 34, 34] ∧
    rsynQuoteRunes [92] = [34, 92, 92, 34] ∧
    rsynQuoteRunes [10] = [34, 92, 110, 34] ∧
    rsynQuoteRunes [13] = [34, 92, 114, 34] ∧
    rsynQuoteRunes [9] = [34, 92, 116, 34] ∧
    rsynQuoteRunes [97] = [34, 97, 34] := by decide

/-- Non-printable runes use lowercase hexadecimal inside `\u{...}`. -/
theorem rsynQuoteRunes_233_hex :
    rsynQuoteRunes [233] =
      [34, 92, 117, 123, 101, 57, 125, 34] := by decide

theorem rsynQuoteRunes_127_hex :
    rsynQuoteRunes [127] =
      [34, 92, 117, 123, 55, 102, 125, 34] := by decide

theorem rsynQuoteRunes_11_hex :
    rsynQuoteRunes [11] =
      [34, 92, 117, 123, 98, 125, 34] := by decide

/-- `rsyn_regexp_rune0` (`rsyn.x:967`–`974`): first one or two runes of a
literal or char class node. -/
def rsynRegexpRune0 (re : SynRe) : List Nat :=
  if re.op = synOpLiteral ∨ re.op = synOpCharClass then
    match re.rune with
    | [] => []
    | [x] => [x]
    | x :: y :: _ => [x, y]
  else []

theorem rsynRegexpRune0_other (re : SynRe)
    (h : ¬ (re.op = synOpLiteral ∨ re.op = synOpCharClass)) :
    rsynRegexpRune0 re = [] := by
  unfold rsynRegexpRune0
  rw [if_neg h]

theorem rsynRegexpRune0_empty (re : SynRe)
    (hop : re.op = synOpLiteral ∨ re.op = synOpCharClass) (hr : re.rune = []) :
    rsynRegexpRune0 re = [] := by
  unfold rsynRegexpRune0
  rw [if_pos hop, hr]

theorem rsynRegexpRune0_single (re : SynRe) (x : Nat)
    (hop : re.op = synOpLiteral ∨ re.op = synOpCharClass) (hr : re.rune = [x]) :
    rsynRegexpRune0 re = [x] := by
  unfold rsynRegexpRune0
  rw [if_pos hop, hr]

theorem rsynRegexpRune0_pair (re : SynRe) (x y : Nat) (tail : List Nat)
    (hop : re.op = synOpLiteral ∨ re.op = synOpCharClass)
    (hr : re.rune = x :: y :: tail) :
    rsynRegexpRune0 re = [x, y] := by
  unfold rsynRegexpRune0
  rw [if_pos hop, hr]

theorem rsynRegexpRune0_eq_take_two (re : SynRe) :
    rsynRegexpRune0 re =
      if re.op = synOpLiteral ∨ re.op = synOpCharClass then re.rune.take 2 else [] := by
  unfold rsynRegexpRune0
  by_cases hop : re.op = synOpLiteral ∨ re.op = synOpCharClass
  · simp only [if_pos hop]
    rcases re.rune with _ | ⟨x, _ | ⟨y, rest⟩⟩ <;> rfl
  · simp only [if_neg hop]

theorem rsynRegexpRune0_length_le_two (re : SynRe) :
    (rsynRegexpRune0 re).length ≤ 2 := by
  rw [rsynRegexpRune0_eq_take_two]
  by_cases hop : re.op = synOpLiteral ∨ re.op = synOpCharClass
  · simp [hop]
    exact Nat.min_le_left 2 _
  · simp [hop]

/-- `rsyn_regexp_sub0` (`rsyn.x:976`–`979`). -/
def rsynRegexpSub0 (re : SynRe) : Option SynRe :=
  match re.sub with
  | [] => none
  | x :: _ => some x

theorem rsynRegexpSub0_none_iff (re : SynRe) :
    rsynRegexpSub0 re = none ↔ re.sub = [] := by
  cases hs : re.sub with
  | nil => simp [rsynRegexpSub0, hs]
  | cons x xs => simp [rsynRegexpSub0, hs]

theorem rsynRegexpSub0_head (re : SynRe) (x : SynRe) (rest : List SynRe)
    (h : re.sub = x :: rest) : rsynRegexpSub0 re = some x := by
  simp [rsynRegexpSub0, h]

theorem rsynRegexpSub0_some_mem (re : SynRe) (x : SynRe)
    (h : rsynRegexpSub0 re = some x) : x ∈ re.sub := by
  cases hs : re.sub with
  | nil => simp [rsynRegexpSub0, hs] at h
  | cons y rest =>
      simp [rsynRegexpSub0, hs] at h
      subst h
      simp [hs]


/-- `rsyn_prog_start_cond` (`rsyn.x:869`–`891`) with the source guard 10000. -/
def rsynProgStartCondAux (insts : List ProgInst) : Nat → Nat → Nat → Nat
  | 0, pc, flag => flag
  | fuel + 1, pc, flag =>
      if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        if inst.op = rpInstEmptyWidth then
          rsynProgStartCondAux insts fuel inst.out (flag ||| inst.arg)
        else if inst.op = rpInstFail then 255
        else if inst.op = rpInstCapture ∨ inst.op = rpInstNop then
          rsynProgStartCondAux insts fuel inst.out flag
        else flag
      else flag

theorem rsynProgStartCondAux_succ (insts : List ProgInst) (fuel pc flag : Nat) :
    rsynProgStartCondAux insts (fuel + 1) pc flag =
      (if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        if inst.op = rpInstEmptyWidth then
          rsynProgStartCondAux insts fuel inst.out (flag ||| inst.arg)
        else if inst.op = rpInstFail then 255
        else if inst.op = rpInstCapture ∨ inst.op = rpInstNop then
          rsynProgStartCondAux insts fuel inst.out flag
        else flag
       else flag) := rfl

def rsynProgStartCond (insts : List ProgInst) (start : Nat) : Nat :=
  rsynProgStartCondAux insts 10000 start 0

theorem rsynProgStartCondAux_invalid (insts : List ProgInst) :
    ∀ (fuel pc flag : Nat), ¬ pc < insts.length →
      rsynProgStartCondAux insts fuel pc flag = flag := by
  intro fuel
  induction fuel with
  | zero =>
      intro pc flag h
      rfl
  | succ f ih =>
      intro pc flag h
      rw [rsynProgStartCondAux_succ]
      simp [h]

theorem rsynProgStartCond_invalid (insts : List ProgInst) (start : Nat)
    (h : insts.length ≤ start) :
    rsynProgStartCond insts start = 0 := by
  unfold rsynProgStartCond
  exact rsynProgStartCondAux_invalid insts 10000 start 0 (by omega)

theorem rsynProgStartCond_fail :
    rsynProgStartCond [{ op := rpInstFail, out := 0, arg := 0, rune := [] }] 0 =
      255 := by decide

theorem rsynProgStartCond_widths :
    rsynProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 1, rune := [] },
        { op := rpInstEmptyWidth, out := 2, arg := 4, rune := [] } ] 0 = 5 := by decide

theorem rsynProgStartCond_nop_capture_skip :
    rsynProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 8, rune := [] },
        { op := rpInstNop, out := 2, arg := 0, rune := [] },
        { op := rpInstCapture, out := 3, arg := 0, rune := [] },
        progMatch 0 ] 0 = 8 := by decide

theorem rsynProgStartCond_fail_after_width :
    rsynProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 2, rune := [] },
        { op := rpInstFail, out := 0, arg := 0, rune := [] } ] 0 = 255 := by decide

theorem rsynProgStartCond_rune_stops :
    rsynProgStartCond
      [ { op := rpInstEmptyWidth, out := 1, arg := 2, rune := [] },
        progRune 97 2, progMatch 0 ] 0 = 2 := by decide

/-- `rsyn_prog_prefix` loop (`rsyn.x:893`–`947`), with guard 10000. -/
def rsynProgPrefixLoop (insts : List ProgInst) : Nat → Nat → List Nat → List Nat × Bool
  | 0, pc, acc =>
      (acc.reverse,
        if pc < insts.length then
          (insts.getD pc progInstDefault).op = rpInstMatch else false)
  | fuel + 1, pc, acc =>
      if pc < insts.length then
        let inst := insts.getD pc progInstDefault
        if inst.op = rpInstRune ∨ inst.op = rpInstRune1 then
          if inst.rune.length = 1 ∧ (inst.arg &&& rpFlagFoldCase) = 0 then
            let rune0 := inst.rune.getD 0 0
            match regexProgSkipNopFuel insts 10000 inst.out with
            | some q => rsynProgPrefixLoop insts fuel q (rune0 :: acc)
            | none => (acc.reverse ++ [rune0], false)
          else (acc.reverse, false)
        else (acc.reverse, inst.op = rpInstMatch)
      else (acc.reverse, false)

/-- `rsyn_prog_prefix` (`rsyn.x:893`–`947`): returned string as scalar list. -/
def rsynProgPrefix (insts : List ProgInst) (start : Nat) : List Nat × Bool :=
  match regexProgSkipNopFuel insts 10000 start with
  | none => ([], false)
  | some pc =>
      let inst := insts.getD pc progInstDefault
      if inst.op ≠ rpInstRune ∧ inst.op ≠ rpInstRune1 then
        ([], inst.op = rpInstMatch)
      else if inst.rune.length ≠ 1 ∨ (inst.arg &&& rpFlagFoldCase) ≠ 0 then
        ([], false)
      else rsynProgPrefixLoop insts 10000 pc []

theorem rsynProgPrefix_empty (start : Nat) :
    rsynProgPrefix [] start = ([], false) := by
  unfold rsynProgPrefix
  have h : regexProgSkipNopFuel ([] : List ProgInst) 10000 start = none :=
    regexProgSkipNopFuel_invalid [] 10000 start (by simp)
  rw [h]

theorem rsynProgPrefix_invalid (insts : List ProgInst) (start : Nat)
    (h : insts.length ≤ start) :
    rsynProgPrefix insts start = ([], false) := by
  unfold rsynProgPrefix
  have hskip : regexProgSkipNopFuel insts 10000 start = none :=
    regexProgSkipNopFuel_invalid insts 10000 start h
  rw [hskip]

theorem rsynProgPrefix_one_rune :
    rsynProgPrefix [progRune 97 1, progMatch 0] 0 = ([97], true) := by decide

theorem rsynProgPrefix_two_runes :
    rsynProgPrefix [progRune 97 1, progRune 98 2, progMatch 0] 0 =
      ([97, 98], true) := by decide

theorem rsynProgPrefix_rune1_ok :
    rsynProgPrefix [{ op := rpInstRune1, out := 1, arg := 0, rune := [97] },
      progMatch 0] 0 = ([97], true) := by decide

theorem rsynProgPrefix_fold_first_stops :
    rsynProgPrefix [{ op := rpInstRune, out := 1, arg := 1, rune := [97] },
      progMatch 0] 0 = ([], false) := by decide

theorem rsynProgPrefix_match_first :
    rsynProgPrefix [progMatch 0] 0 = ([], true) := by decide

theorem rsynProgPrefix_skips_nop :
    rsynProgPrefix [{ op := rpInstNop, out := 1, arg := 0, rune := [] },
      progRune 97 2, progMatch 0] 0 = ([97], true) := by decide

theorem rsynProgPrefix_rune_then_fail :
    rsynProgPrefix [progRune 97 1,
      { op := rpInstFail, out := 0, arg := 0, rune := [] }] 0 =
      ([97], false) := by decide

theorem rsynProgPrefix_rune_then_capture_match :
    rsynProgPrefix [progRune 97 1,
      { op := rpInstCapture, out := 2, arg := 0, rune := [] },
      progMatch 0] 0 = ([97], true) := by decide

theorem rsynProgPrefix_multi_rune_class_stops :
    rsynProgPrefix [{ op := rpInstRune, out := 1, arg := 0, rune := [97, 98] },
      progMatch 0] 0 = ([], false) := by decide


/-! ==========================================================================
    10. `regexcap.x` and `rsub.x` — word chars, group slicing, number parsing
    ========================================================================== -/

/-- `regexcap_word_char` (`regexcap.x:95`–`100`). -/
def regexcapWordChar (code : Nat) : Bool :=
  if 48 ≤ code ∧ code ≤ 57 then true
  else if 65 ≤ code ∧ code ≤ 90 then true
  else if 97 ≤ code ∧ code ≤ 122 then true
  else decide (code = 95)

theorem regexcapWordChar_iff (code : Nat) :
    regexcapWordChar code = true ↔
      (48 ≤ code ∧ code ≤ 57) ∨ (65 ≤ code ∧ code ≤ 90) ∨
        (97 ≤ code ∧ code ≤ 122) ∨ code = 95 := by
  unfold regexcapWordChar
  by_cases h1 : 48 ≤ code ∧ code ≤ 57
  · simp [h1]
  · by_cases h2 : 65 ≤ code ∧ code ≤ 90
    · simp [h1, h2]
    · by_cases h3 : 97 ≤ code ∧ code ≤ 122
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem regexcapWordChar_iff_regexWordClass (code : Nat) :
    regexcapWordChar code = true ↔ regexWordClass code = true := by
  rw [regexcapWordChar_iff]
  unfold regexWordClass
  simp

theorem regexcapWordChar_examples :
    regexcapWordChar 48 = true ∧ regexcapWordChar 57 = true ∧
    regexcapWordChar 65 = true ∧ regexcapWordChar 90 = true ∧
    regexcapWordChar 97 = true ∧ regexcapWordChar 122 = true ∧
    regexcapWordChar 95 = true ∧ regexcapWordChar 64 = false ∧
    regexcapWordChar 91 = false := by decide

/-- `regexcap_group_string` (`regexcap.x:524`–`531`); offsets are signed
`Int`s with `-1` as the unset sentinel. -/
def regexcapGroupString (text : List Nat) (caps : List Int) (group : Nat) : List Nat :=
  let slot := group * 2
  if caps.length ≤ slot + 1 then []
  else
    let start := caps.getD slot (-1)
    let stop := caps.getD (slot + 1) (-1)
    if start < 0 ∨ stop < 0 ∨ stop < start ∨ stop > Int.ofNat text.length then []
    else
      let s := start.toNat
      let e := stop.toNat
      (text.drop s).take (e - s)

theorem regexcapGroupString_oob (text : List Nat) (caps : List Int) (group : Nat)
    (h : caps.length ≤ group * 2 + 1) :
    regexcapGroupString text caps group = [] := by
  unfold regexcapGroupString
  simp [h]

theorem regexcapGroupString_neg_start (text : List Nat) (caps : List Int) (group : Nat)
    (hslot : group * 2 + 1 < caps.length)
    (hs : caps.getD (group * 2) (-1) < 0) :
    regexcapGroupString text caps group = [] := by
  unfold regexcapGroupString
  have hnot : ¬ caps.length ≤ group * 2 + 1 := by omega
  have hsum : caps.getD (group * 2) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < caps.getD (group * 2) (-1) ∨
      caps.getD (group * 2 + 1) (-1) > Int.ofNat text.length := Or.inl hs
  dsimp only
  rw [if_neg hnot]
  rw [if_pos hsum]

theorem regexcapGroupString_neg_end (text : List Nat) (caps : List Int) (group : Nat)
    (hslot : group * 2 + 1 < caps.length)
    (he : caps.getD (group * 2 + 1) (-1) < 0) :
    regexcapGroupString text caps group = [] := by
  unfold regexcapGroupString
  have hnot : ¬ caps.length ≤ group * 2 + 1 := by omega
  have hsum : caps.getD (group * 2) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < caps.getD (group * 2) (-1) ∨
      caps.getD (group * 2 + 1) (-1) > Int.ofNat text.length := Or.inr (Or.inl he)
  dsimp only
  rw [if_neg hnot]
  rw [if_pos hsum]

theorem regexcapGroupString_backwards (text : List Nat) (caps : List Int) (group : Nat)
    (hslot : group * 2 + 1 < caps.length)
    (hb : caps.getD (group * 2 + 1) (-1) < caps.getD (group * 2) (-1)) :
    regexcapGroupString text caps group = [] := by
  unfold regexcapGroupString
  have hnot : ¬ caps.length ≤ group * 2 + 1 := by omega
  have hsum : caps.getD (group * 2) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < caps.getD (group * 2) (-1) ∨
      caps.getD (group * 2 + 1) (-1) > Int.ofNat text.length :=
    Or.inr (Or.inr (Or.inl hb))
  dsimp only
  rw [if_neg hnot]
  rw [if_pos hsum]

theorem regexcapGroupString_past_end (text : List Nat) (caps : List Int) (group : Nat)
    (hslot : group * 2 + 1 < caps.length)
    (hb : caps.getD (group * 2 + 1) (-1) > Int.ofNat text.length) :
    regexcapGroupString text caps group = [] := by
  unfold regexcapGroupString
  have hnot : ¬ caps.length ≤ group * 2 + 1 := by omega
  have hsum : caps.getD (group * 2) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < 0 ∨
      caps.getD (group * 2 + 1) (-1) < caps.getD (group * 2) (-1) ∨
      caps.getD (group * 2 + 1) (-1) > Int.ofNat text.length :=
    Or.inr (Or.inr (Or.inr hb))
  dsimp only
  rw [if_neg hnot]
  rw [if_pos hsum]

theorem regexcapGroupString_valid_eq (text : List Nat) (caps : List Int) (group : Nat)
    (s e : Nat) (hslot : group * 2 + 1 < caps.length)
    (hs : caps.getD (group * 2) (-1) = Int.ofNat s)
    (he : caps.getD (group * 2 + 1) (-1) = Int.ofNat e)
    (hse : s ≤ e) (hele : e ≤ text.length) :
    regexcapGroupString text caps group = (text.drop s).take (e - s) := by
  unfold regexcapGroupString
  have hnot : ¬ caps.length ≤ group * 2 + 1 := by omega
  dsimp only
  rw [if_neg hnot, hs, he]
  have hseI : Int.ofNat s ≤ Int.ofNat e := Int.ofNat_le.mpr hse
  have heleI : Int.ofNat e ≤ Int.ofNat text.length := Int.ofNat_le.mpr hele
  have hcond : ¬ (Int.ofNat s < 0 ∨ Int.ofNat e < 0 ∨
      Int.ofNat e < Int.ofNat s ∨ Int.ofNat e > Int.ofNat text.length) := by
    intro h
    rcases h with h | h | h | h
    · exact (Int.not_lt_of_ge (Int.ofNat_nonneg s)) h
    · exact (Int.not_lt_of_ge (Int.ofNat_nonneg e)) h
    · exact (Int.not_lt_of_ge hseI) h
    · exact (Int.not_lt_of_ge heleI) h
  rw [if_neg hcond]
  simp

theorem regexcapGroupString_valid_length (text : List Nat) (caps : List Int) (group : Nat)
    (s e : Nat) (hslot : group * 2 + 1 < caps.length)
    (hs : caps.getD (group * 2) (-1) = Int.ofNat s)
    (he : caps.getD (group * 2 + 1) (-1) = Int.ofNat e)
    (hse : s ≤ e) (hele : e ≤ text.length) :
    (regexcapGroupString text caps group).length = e - s := by
  rw [regexcapGroupString_valid_eq text caps group s e hslot hs he hse hele]
  rw [List.length_take, List.length_drop]
  rw [Nat.min_eq_left]
  omega

theorem regexcapGroupString_examples :
    regexcapGroupString [97, 98, 99, 100] [1, 3] 0 = [98, 99] ∧
    regexcapGroupString [97, 98, 99, 100] [1, 3] 1 = [] ∧
    regexcapGroupString [97, 98, 99, 100] [-1, 3] 0 = [] ∧
    regexcapGroupString [97, 98, 99, 100] [3, 1] 0 = [] ∧
    regexcapGroupString [97, 98, 99, 100] [0, 5] 0 = [] ∧
    regexcapGroupString [97, 98, 99, 100] [0, 4] 0 = [97, 98, 99, 100] ∧
    regexcapGroupString [97, 98, 99, 100] [2, 2] 0 = [] := by decide

/-- `regexcap_group_index` (`regexcap.x:533`–`537`). -/
def regexcapGroupIndex (caps : List Int) (group : Nat) : Int :=
  let slot := group * 2
  if caps.length ≤ slot + 1 then -1 else caps.getD slot (-1)

theorem regexcapGroupIndex_oob (caps : List Int) (group : Nat)
    (h : caps.length ≤ group * 2 + 1) :
    regexcapGroupIndex caps group = -1 := by
  unfold regexcapGroupIndex
  simp [h]

theorem regexcapGroupIndex_valid (caps : List Int) (group : Nat)
    (h : group * 2 + 1 < caps.length) :
    regexcapGroupIndex caps group = caps.getD (group * 2) (-1) := by
  unfold regexcapGroupIndex
  have hnot : ¬ caps.length ≤ group * 2 + 1 := by omega
  simp [hnot]

/-- `regexcap_group_index_end` (`regexcap.x:539`–`543`). -/
def regexcapGroupIndexEnd (caps : List Int) (group : Nat) : Int :=
  let slot := group * 2 + 1
  if caps.length ≤ slot then -1 else caps.getD slot (-1)

theorem regexcapGroupIndexEnd_oob (caps : List Int) (group : Nat)
    (h : caps.length ≤ group * 2 + 1) :
    regexcapGroupIndexEnd caps group = -1 := by
  unfold regexcapGroupIndexEnd
  simp [h]

theorem regexcapGroupIndexEnd_valid (caps : List Int) (group : Nat)
    (h : group * 2 + 1 < caps.length) :
    regexcapGroupIndexEnd caps group = caps.getD (group * 2 + 1) (-1) := by
  unfold regexcapGroupIndexEnd
  have hnot : ¬ caps.length ≤ group * 2 + 1 := by omega
  simp [hnot]

theorem regexcapGroupIndex_examples :
    regexcapGroupIndex [1, 3] 0 = 1 ∧
    regexcapGroupIndexEnd [1, 3] 0 = 3 ∧
    regexcapGroupIndex [1, 3] 1 = -1 ∧
    regexcapGroupIndexEnd [1, 3] 1 = -1 ∧
    regexcapGroupIndex [1, 3, 4, 6] 1 = 4 ∧
    regexcapGroupIndexEnd [1, 3, 4, 6] 1 = 6 := by decide

/-- Result assembly (`regexcap.x:545`–`563`). -/
def regexcapResultStrings (numGroups : Nat) (text : List Nat) (caps : List Int) :
    List (List Nat) :=
  (List.range numGroups).map (fun g => regexcapGroupString text caps g)

def regexcapResultIndices (numGroups : Nat) (caps : List Int) : List Int :=
  (List.range numGroups).flatMap (fun g =>
    [regexcapGroupIndex caps g, regexcapGroupIndexEnd caps g])

theorem regexcapResultStrings_length (numGroups : Nat) (text : List Nat) (caps : List Int) :
    (regexcapResultStrings numGroups text caps).length = numGroups := by
  simp [regexcapResultStrings]

theorem regexcapResultIndices_length (numGroups : Nat) (caps : List Int) :
    (regexcapResultIndices numGroups caps).length = 2 * numGroups := by
  unfold regexcapResultIndices
  induction numGroups with
  | zero => rfl
  | succ n ih =>
      rw [List.range_succ]
      simp [ih]
      omega

theorem regexcapResultIndices_example :
    regexcapResultIndices 2 [1, 3, 4, 6] = [1, 3, 4, 6] := by decide

/-- `rsub_is_digit` (`rsub.x:189`–`192`). -/
def rsubIsDigit (ch : Nat) : Bool := decide (48 ≤ ch ∧ ch ≤ 57)

theorem rsubIsDigit_iff (ch : Nat) :
    rsubIsDigit ch = true ↔ 48 ≤ ch ∧ ch ≤ 57 := by
  simp [rsubIsDigit]

theorem rsubIsDigit_eq_rsyn (ch : Nat) : rsubIsDigit ch = rsynIsDigit ch := rfl

theorem rsubIsDigit_examples :
    rsubIsDigit 48 = true ∧ rsubIsDigit 57 = true ∧
    rsubIsDigit 47 = false ∧ rsubIsDigit 58 = false := by decide

/-- `rsub_parse_number` (`rsub.x:194`–`202`). -/
def rsubParseNumberAux (pattern : List Nat) : Nat → Nat → Nat → Nat × Nat
  | 0, pos, value => (value, pos)
  | fuel + 1, pos, value =>
      let ch := pattern.getD pos 0
      if pos < pattern.length ∧ 48 ≤ ch ∧ ch ≤ 57 then
        rsubParseNumberAux pattern fuel (pos + 1) (value * 10 + (ch - 48))
      else (value, pos)

theorem rsubParseNumberAux_zero (pattern : List Nat) (pos value : Nat) :
    rsubParseNumberAux pattern 0 pos value = (value, pos) := rfl

theorem rsubParseNumberAux_succ (pattern : List Nat) (fuel pos value : Nat) :
    rsubParseNumberAux pattern (fuel + 1) pos value =
      (let ch := pattern.getD pos 0
       if pos < pattern.length ∧ 48 ≤ ch ∧ ch ≤ 57 then
         rsubParseNumberAux pattern fuel (pos + 1) (value * 10 + (ch - 48))
       else (value, pos)) := rfl

def rsubParseNumber (pattern : List Nat) (pos : Nat) : Nat × Nat :=
  rsubParseNumberAux pattern (pattern.length - pos + 1) pos 0

theorem rsubParseNumber_examples :
    rsubParseNumber [49, 50, 51, 120] 0 = (123, 3) ∧
    rsubParseNumber [48, 48, 55] 0 = (7, 3) ∧
    rsubParseNumber [120] 0 = (0, 0) ∧
    rsubParseNumber [49, 50] 1 = (2, 2) ∧
    rsubParseNumber [] 0 = (0, 0) := by decide

theorem rsubParseNumberAux_pos_ge (pattern : List Nat) :
    ∀ (fuel pos value : Nat), pos ≤ (rsubParseNumberAux pattern fuel pos value).2 := by
  intro fuel
  induction fuel with
  | zero =>
      intro pos value
      simp [rsubParseNumberAux_zero]
  | succ f ih =>
      intro pos value
      rw [rsubParseNumberAux_succ]
      dsimp only
      by_cases h : pos < pattern.length ∧ 48 ≤ pattern.getD pos 0 ∧
          pattern.getD pos 0 ≤ 57
      · rw [if_pos h]
        exact Nat.le_trans (Nat.le_succ pos) (ih (pos + 1) _)
      · rw [if_neg h]
        exact Nat.le_refl pos

theorem rsubParseNumber_pos_ge (pattern : List Nat) (pos : Nat) :
    pos ≤ (rsubParseNumber pattern pos).2 :=
  rsubParseNumberAux_pos_ge pattern _ pos 0

theorem rsubParseNumberAux_pos_le (pattern : List Nat) :
    ∀ (fuel pos value : Nat), pos ≤ pattern.length →
      (rsubParseNumberAux pattern fuel pos value).2 ≤ pattern.length := by
  intro fuel
  induction fuel with
  | zero =>
      intro pos value h
      simp [rsubParseNumberAux_zero]
      exact h
  | succ f ih =>
      intro pos value h
      rw [rsubParseNumberAux_succ]
      dsimp only
      by_cases hc : pos < pattern.length ∧ 48 ≤ pattern.getD pos 0 ∧
          pattern.getD pos 0 ≤ 57
      · rw [if_pos hc]
        apply ih
        omega
      · rw [if_neg hc]
        exact h

theorem rsubParseNumber_pos_le (pattern : List Nat) (pos : Nat)
    (h : pos ≤ pattern.length) : (rsubParseNumber pattern pos).2 ≤ pattern.length :=
  rsubParseNumberAux_pos_le pattern _ pos 0 h

/-! ==========================================================================
    11. Deepened regex syntax/engine helpers, tabwriter column math, and
        unicode folding/case-table contracts
    ========================================================================== -/

def csx (s : String) : List Nat := s.toList.map Char.toNat

/-- `regex_parse_escape_node` (`regex.x:311-345`) simple single-character
    escape branch: backslash followed by a metacharacter yields that literal;
    unknown escapes are rejected in this model. -/
def txt2RegexEscape : Nat → Option Nat
  | 110 => some 10
  | 116 => some 9
  | 114 => some 13
  | 92 => some 92
  | 46 => some 46
  | 42 => some 42
  | 43 => some 43
  | 63 => some 63
  | 40 => some 40
  | 41 => some 41
  | 91 => some 91
  | 125 => some 125
  | 123 => some 123
  | 124 => some 124
  | 94 => some 94
  | 36 => some 36
  | _ => none

def txt2ParseEscapeNode : List Nat → Option (Nat × List Nat)
  | 92 :: c :: rest =>
      match txt2RegexEscape c with
      | some d => some (d, rest)
      | none => none
  | _ => none

theorem txt2ParseEscapeNode_examples :
    txt2ParseEscapeNode [92, 110, 97] = some (10, [97]) ∧
      txt2ParseEscapeNode [92, 46, 42] = some (46, [42]) ∧
      txt2ParseEscapeNode [92, 121, 97] = none ∧
      txt2ParseEscapeNode [97, 98] = none ∧
      txt2ParseEscapeNode [92] = none := by decide

/-- Class-item scanner (`regex_parse_class_item` `regex.x:347-401`): the
    literal branch takes one character at a position not at `]`/`-`. -/
def txt2ClassItemChar (s : List Nat) : Option (Nat × List Nat) :=
  match s with
  | [] => none
  | c :: rest => if c = 93 ∨ c = 45 then none else some (c, rest)

theorem txt2ClassItemChar_examples :
    txt2ClassItemChar [97, 98] = some (97, [98]) ∧
      txt2ClassItemChar [93] = none ∧
      txt2ClassItemChar [45, 97] = none ∧
      txt2ClassItemChar [] = none := by decide

/-- Bytecode engine step (`regex_match_from` core): a CHAR instruction consumes
    a matching byte, JUMP/MATCH steps transfer control, CHAR mismatch fails. -/
inductive Txt2Inst
  | char (set : Nat)
  | jump (to : Nat)
  | match
  deriving DecidableEq, Repr

structure Txt2State where
  pc : Nat
  pos : Nat
  deriving DecidableEq, Repr

def txt2StepInst (prog : List Txt2Inst) (text : List Nat) : Txt2State → Option Txt2State
  | st =>
      match prog[st.pc]? with
      | some (Txt2Inst.char set) =>
          match text[st.pos]? with
          | some b => if b = set then some { pc := st.pc + 1, pos := st.pos + 1 } else none
          | none => none
      | some (Txt2Inst.jump to) => if to < prog.length then some { pc := to, pos := st.pos } else none
      | some Txt2Inst.match => some st
      | none => none

def txt2RunFuel (prog : List Txt2Inst) (text : List Nat) : Nat → Txt2State → Option Txt2State
  | 0, st => none
  | fuel + 1, st =>
      match prog[st.pc]? with
      | some Txt2Inst.match => some st
      | _ =>
          match txt2StepInst prog text st with
          | some st' => txt2RunFuel prog text fuel st'
          | none => none

def txt2Run (prog : List Txt2Inst) (text : List Nat) (fuel : Nat) (st : Txt2State) :
    Option Txt2State := txt2RunFuel prog text fuel st

theorem txt2Run_immediate_match (prog : List Txt2Inst) (text : List Nat) (fuel : Nat)
    (st : Txt2State) (hget : prog[st.pc]? = some Txt2Inst.match) :
    txt2Run prog text (fuel + 1) st = some st := by
  unfold txt2Run txt2RunFuel
  simp [hget]

theorem txt2Run_char_ok (prog : List Txt2Inst) (text : List Nat) (fuel : Nat)
    (st : Txt2State) (b : Nat) (set : Nat)
    (hinst : prog[st.pc]? = some (Txt2Inst.char set))
    (hget : text[st.pos]? = some b) (hb : b = set) :
    txt2Run prog text (fuel + 1) st =
      txt2Run prog text fuel { pc := st.pc + 1, pos := st.pos + 1 } := by
  unfold txt2Run
  have hstep : txt2StepInst prog text st =
      some { pc := st.pc + 1, pos := st.pos + 1 } := by
    simp [txt2StepInst, hinst, hget, hb]
  simp only [txt2RunFuel, hinst]
  rw [hstep]

theorem txt2Run_char_fail (prog : List Txt2Inst) (text : List Nat) (fuel : Nat)
    (st : Txt2State) (b : Nat) (set : Nat)
    (hinst : prog[st.pc]? = some (Txt2Inst.char set))
    (hget : text[st.pos]? = some b) (hb : b ≠ set) :
    txt2Run prog text (fuel + 1) st = none := by
  unfold txt2Run
  have hstep : txt2StepInst prog text st = none := by
    simp [txt2StepInst, hinst, hget, hb]
  simp only [txt2RunFuel, hinst]
  rw [hstep]

theorem txt2Run_char_eof (prog : List Txt2Inst) (text : List Nat) (fuel : Nat)
    (st : Txt2State) (set : Nat)
    (hinst : prog[st.pc]? = some (Txt2Inst.char set))
    (hget : text[st.pos]? = none) :
    txt2Run prog text (fuel + 1) st = none := by
  unfold txt2Run
  have hstep : txt2StepInst prog text st = none := by
    simp [txt2StepInst, hinst, hget]
  simp only [txt2RunFuel, hinst]
  rw [hstep]

theorem txt2Run_literal_word (text : List Nat) :
    txt2Run [Txt2Inst.char 97, Txt2Inst.char 98, Txt2Inst.match] text 10 ⟨0, 0⟩ =
      (match text with
       | 97 :: 98 :: rest => some ⟨2, 2⟩
       | _ => none) := by
  cases text with
  | nil => simp [txt2Run, txt2RunFuel, txt2StepInst]
  | cons c rest =>
      by_cases hc : c = 97
      · subst hc
        cases rest with
        | nil => simp [txt2Run, txt2RunFuel, txt2StepInst]
        | cons d ds =>
            by_cases hd : d = 98
            · subst hd; simp [txt2Run, txt2RunFuel, txt2StepInst]
            · have hd' : d ≠ 98 := hd
              simp [txt2Run, txt2RunFuel, txt2StepInst, hd']
      · have hc' : c ≠ 97 := hc
        simp [txt2Run, txt2RunFuel, txt2StepInst, hc']

/-- `regex_find_from` scan loop with explicit step fuel: try each start position
    with the fuel-bounded engine and report the first accepting end position. -/
def txt2FindFromFuel (prog : List Txt2Inst) (text : List Nat) (engFuel : Nat) :
    Nat → Nat → Option Nat
  | 0, _ => none
  | steps + 1, pos =>
      if pos ≤ text.length then
        match txt2Run prog text engFuel ⟨0, pos⟩ with
        | some st => some st.pos
        | none =>
            if pos = text.length then none
            else txt2FindFromFuel prog text engFuel steps (pos + 1)
      else none

def txt2FindFrom (prog : List Txt2Inst) (text : List Nat) (engFuel : Nat) (pos : Nat) :
    Option Nat := txt2FindFromFuel prog text engFuel (text.length + 1) pos

theorem txt2FindFrom_exact (prog : List Txt2Inst) (text : List Nat) (engFuel : Nat)
    (pos : Nat) (hpos : pos ≤ text.length)
    (h : txt2Run prog text engFuel ⟨0, pos⟩ = some ⟨cp, ep⟩) :
    txt2FindFrom prog text engFuel pos = some ep := by
  unfold txt2FindFrom txt2FindFromFuel
  rw [if_pos hpos]
  rw [h]

theorem txt2FindFrom_examples :
    txt2FindFrom [Txt2Inst.char 97, Txt2Inst.char 98, Txt2Inst.match] (csx "zab") 10 0 = some 3 ∧
      txt2FindFrom [Txt2Inst.char 97, Txt2Inst.match] (csx "zzz") 10 0 = none := by decide

/-- Tabwriter column widths (`tabwriter_format_line_widths`, `tabwriter.x:185`):
    widths of the first `line.length - 1` columns using the block width scan. -/
def twLineWidths (lines : List (List TWCell)) (li : Nat) (padding : Nat) : List Nat :=
  let line := lines.getD li []
  (List.range (line.length - 1)).map (fun _ =>
    twWidthForCells 0 padding 0 (lines.getD li []))

theorem twLineWidths_length (lines : List (List TWCell)) (li padding : Nat) :
    (twLineWidths lines li padding).length = (lines.getD li []).length - 1 := by
  simp [twLineWidths]

theorem twLineWidths_nil :
    twLineWidths [[]] 0 0 = [] := by decide

theorem twLineWidths_nil_pad (padding : Nat) :
    twLineWidths [[]] 0 padding = [] := rfl

/-- Alignment branch in `tabwriter_flush` (`tabwriter.x:240-260`). -/
def twAlignCell (alignRight : Bool) (text : List Nat) (pad : List Nat) : List Nat :=
  if alignRight then pad ++ text else text ++ pad

theorem twAlignCell_left (text pad : List Nat) :
    twAlignCell false text pad = text ++ pad := rfl

theorem twAlignCell_right (text pad : List Nat) :
    twAlignCell true text pad = pad ++ text := rfl

theorem twAlignCell_length (alignRight : Bool) (text pad : List Nat) :
    (twAlignCell alignRight text pad).length = text.length + pad.length := by
  cases alignRight <;> simp [twAlignCell, List.length_append, Nat.add_comm]

structure TWFlagsModel where
  padchar : Nat
  padding : Nat
  alignRight : Bool

def twLineCells (w : TWFlagsModel) (line : List TWCell) : List (List Nat) :=
  line.map (fun c => twPadString w.padchar (c.width + w.padding))

theorem twLineCells_length (w : TWFlagsModel) (line : List TWCell) :
    (twLineCells w line).length = line.length := by
  simp [twLineCells]

theorem twLineCells_nil (w : TWFlagsModel) : twLineCells w [] = [] := rfl

theorem twExtendBottom_self_le (lines : List (List TWCell)) (li col : Nat) :
    li ≤ twExtendBottom lines li col :=
  twExtendBottom_ge lines li col

/-- Width for a single-cell line is `max minwidth (width+padding)` when the
    `DISCARD_EMPTY_COLUMNS` flag is clear. -/
theorem twWidthForCells_single (minwidth padding flags : Nat) (c : TWCell)
    (hflag : (flags &&& 8) = 0) :
    twWidthForCells minwidth padding flags [c] =
      max minwidth (c.width + padding) := by
  unfold twWidthForCells
  have hd : (twDiscardable [c] && decide ((flags &&& 8) ≠ 0)) = false := by
    unfold twDiscardable
    simp [hflag]
  simp only [twWidthForCells]
  rw [hd]
  simp [twWidthFold]

/-- Unicode folding text map preserves length. -/
def uniFoldTextModel (fold : Nat → Nat) (s : List Nat) : List Nat :=
  List.map fold s

theorem uniFoldTextModel_length (fold : Nat → Nat) (s : List Nat) :
    (uniFoldTextModel fold s).length = s.length := by
  simp [uniFoldTextModel]

theorem uniSimpleFoldModel_text_upper (nonAsciiFold : Nat → Nat)
    (s : List Nat) (h : ∀ c ∈ s, 65 ≤ c ∧ c ≤ 90) :
    uniFoldTextModel (uniSimpleFoldModel nonAsciiFold) s =
      s.map (fun c => c + 32) := by
  unfold uniFoldTextModel
  induction s with
  | nil => rfl
  | cons c rest ih =>
      have hc := h c (by simp)
      have hrest : ∀ x ∈ rest, 65 ≤ x ∧ x ≤ 90 :=
        fun x hx => h x (by simp [hx])
      simp only [List.map_cons, List.cons.injEq]
      constructor
      · rw [uniSimpleFoldModel_upper nonAsciiFold c hc.1 hc.2]
      · exact ih hrest

theorem uniSimpleFoldModel_text_nonascii (nonAsciiFold : Nat → Nat)
    (s : List Nat) (h : ∀ c ∈ s, 128 ≤ c) :
    uniFoldTextModel (uniSimpleFoldModel nonAsciiFold) s = s.map nonAsciiFold := by
  unfold uniFoldTextModel
  induction s with
  | nil => rfl
  | cons c rest ih =>
      have hc : 128 ≤ c := h c (by simp)
      have hrest : ∀ x ∈ rest, 128 ≤ x := fun x hx => h x (by simp [hx])
      simp only [List.map_cons, List.cons.injEq]
      constructor
      · exact uniSimpleFoldModel_nonascii nonAsciiFold c hc
      · exact ih hrest

/-- `unicode_is_space` table (`unicode.x:160`) exact set model. -/
def txt2UniIsSpace (c : Nat) : Bool :=
  decide (c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 11 ∨ c = 12 ∨ c = 13 ∨ c = 133 ∨
    c = 160 ∨ c = 5760 ∨ (8192 ≤ c ∧ c ≤ 8202) ∨ c = 8232 ∨ c = 8233 ∨
    c = 8239 ∨ c = 8287 ∨ c = 12288)

theorem txt2UniIsSpace_examples :
    txt2UniIsSpace 32 = true ∧ txt2UniIsSpace 9 = true ∧
      txt2UniIsSpace 160 = true ∧ txt2UniIsSpace 8192 = true ∧
      txt2UniIsSpace 65 = false ∧ txt2UniIsSpace 0 = false := by decide

theorem txt2UniIsSpace_iff (c : Nat) :
    txt2UniIsSpace c = true ↔
      c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 11 ∨ c = 12 ∨ c = 13 ∨ c = 133 ∨
        c = 160 ∨ c = 5760 ∨ (8192 ≤ c ∧ c ≤ 8202) ∨ c = 8232 ∨ c = 8233 ∨
        c = 8239 ∨ c = 8287 ∨ c = 12288 := by
  simp [txt2UniIsSpace]

/-- `unicode_category_name` length is positive for every valid 0..28 category. -/
theorem uniCatNameLen_positive (code : Nat) (h : code ≤ 28) :
    0 < (unicodeCategoryNameOf code).length := by
  have hc : code = 0 ∨ code = 1 ∨ code = 2 ∨ code = 3 ∨ code = 4 ∨ code = 5 ∨
      code = 6 ∨ code = 7 ∨ code = 8 ∨ code = 9 ∨ code = 10 ∨ code = 11 ∨ code = 12 ∨
      code = 13 ∨ code = 14 ∨ code = 15 ∨ code = 16 ∨ code = 17 ∨ code = 18 ∨ code = 19 ∨
      code = 20 ∨ code = 21 ∨ code = 22 ∨ code = 23 ∨ code = 24 ∨ code = 25 ∨ code = 26 ∨
      code = 27 ∨ code = 28 := by omega
  rcases hc with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl |
    rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl |
    rfl | rfl | rfl <;> decide

theorem tableLookup_append_head (a b : List (String × String)) (k v : String) :
    tableLookup ((k, v) :: a) k = some v := by
  simp [tableLookup]

/-- `unicodex_to` dispatch is exhaustive for the three requested cases. -/
theorem unicodexTo_exhaustive {α : Type} (u l t : α) (caseVal : Nat) :
    unicodexTo u l t caseVal = u ∨ unicodexTo u l t caseVal = l ∨
      unicodexTo u l t caseVal = t := by
  unfold unicodexTo
  by_cases h1 : caseVal = 1
  · simp [h1]
  · by_cases h2 : caseVal = 2
    · simp [h1, h2]
    · simp [h1, h2]

theorem uniIsBlank_non_blank_code (cat code : Nat)
    (h1 : code ≠ 9) (h2 : code ≠ 32) (h3 : cat ≠ 22) :
    uniIsBlankModel cat code = false := by
  simp [uniIsBlankModel, h1, h2, h3]

end XDesign.Stdlib.Text2
