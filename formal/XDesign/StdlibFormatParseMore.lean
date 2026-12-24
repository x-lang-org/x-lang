/-
  XDesign.Stdlib.FormatParseMore
  -----------------------------
  Deeper Lean models and machine-checked laws for the stage0-closure
  modules `stdlib/core/text/format.x` (64 lines) and
  `stdlib/core/lang/parse.x` (118 lines), complementing the earlier
  coverage in `XDesign.StdlibFormats` (`ProofLedgerFormats.md`).

  Addressed here (not modelled before):
  * `format_integer`: base-range guard (`2 <= base <= 36`) and its
    exact error message, output-character alphabet and digit range,
    length equation, sign/head laws, no-leading-zero and magnitude
    sign symmetry;
  * `format_padded_integer`: padding prefix decomposition, single
    character padding, idempotence, signed-width / empty-pad /
    bad-base guards, concrete outputs (including the source's
    `"00-42"` zero-pad-before-sign quirk);
  * `format_fixed` / `format_scientific`: digit-count guard
    (`0 <= digits <= 1000`) and exact runtime-failure messages;
  * `parse_integer`: a result/error-kind refinement that keeps the
    source's `invalid_input` vs `out_of_range` distinction (and exact
    messages) instead of the Option model; digit-step error order,
    leading `+`/`-` and empty/sign-only cases, all tied back to
    `parseIntegerCore`;
  * `parse_integer` / `parse_float` `allow_whitespace` trimming via the
    `StdlibStrings.isSpace` set (`strings_trim`);
  * `parse_boolean` / `parse_character` / `parse_float` as
    `Result<_, Error>` with exact error kinds/messages, plus a
    cross-check of `StdlibFormats.floatSyntax` against the pure-X
    `floattext_parse` grammar (`StdlibFloattext.floatLiteralOk`).

  Model conventions
  * X strings are `List Char` as in `StdlibFormats`; the whitespace
    trim model maps to `StdlibStrings.isSpace` on scalar codes and
    back with `Char.ofNat` (using `Char.ofNat_toNat`).
  * `_runtime_fail` paths are represented either by `FormatOutcome`
    `runtimeFail` / `IntParseResult.runtimeFail` constructors or by
    guard predicates; process abort itself is not modelled.
  * `parse_float` takes the `floattext_parse` status/value as an
    abstract scanner (`List Char -> (Int, Float)`); value rounding and
    overflow detection stay in `StdlibFloattext` (not re-proved).
-/
import XDesign.StdlibFormats
import XDesign.StdlibErrors
import XDesign.StdlibFloattext
import XDesign.StdlibStrings

namespace XDesign.Stdlib.FormatParseMore

open XDesign.Stdlib.Formats
open XDesign.Stdlib.Errors

/-! ## `format.x`: `format_integer` output laws and base guard -/

/-- Validity predicate for `format_integer`'s base argument
    (`format.x:9-11`): compile-time range `2 <= base <= 36`. -/
def formatBaseOk (base : Int) : Bool := decide (2 ≤ base ∧ base ≤ 36)

theorem formatBaseOk_iff (base : Int) :
    formatBaseOk base = true ↔ 2 ≤ base ∧ base ≤ 36 := by
  unfold formatBaseOk
  exact ⟨of_decide_eq_true, decide_eq_true⟩

/-- `natDigits` is nonempty for positive naturals (`formatInteger`
    nonzero branch). -/
theorem natDigits_ne_nil_of_pos (b : Nat) (hb : 2 ≤ b) (n : Nat) (hn : 0 < n) :
    natDigits b hb n ≠ [] := by
  intro h
  have hv := natDigits_val b hb n
  rw [h] at hv
  simp [valDigitsNat] at hv
  omega

/-- The most-significant digit produced by `natDigits` is nonzero. -/
theorem natDigits_head_ne_zero (b : Nat) (hb : 2 ≤ b) (n : Nat) (hn : n ≠ 0) :
    ∀ d rest, natDigits b hb n = d :: rest → d ≠ 0 := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro d rest h
    by_cases hlt : n < b
    · rw [natDigits_low b hb n hlt] at h
      rw [ite_eq_right hn] at h
      injection h with hd _
      omega
    · rw [natDigits_high b hb n hlt] at h
      have hnpos : 0 < n := Nat.pos_of_ne_zero hn
      have hge : b ≤ n := by omega
      have hdivpos : 0 < n / b := Nat.div_pos hge (by omega)
      have hdivne : n / b ≠ 0 := by omega
      have hneleft : natDigits b hb (n / b) ≠ [] :=
        natDigits_ne_nil_of_pos b hb (n / b) hdivpos
      cases hleft : natDigits b hb (n / b) with
      | nil => exact absurd hleft hneleft
      | cons x xs =>
        rw [hleft] at h
        simp only [List.cons_append] at h
        injection h with hdx _
        have hx : x ≠ 0 :=
          ih (n / b) (Nat.div_lt_self hnpos (by omega)) hdivne x xs hleft
        intro hd0
        apply hx
        rw [hdx, hd0]

/-- Explicit nonzero branch of `formatInteger` (`format.x:28-37`), via
    the already-proved loop equivalence `fmtLoop_eq_fuel`. -/
theorem formatInteger_eq_of_ne_zero (v : Int) (b : Nat) (hb : 2 ≤ b) (hv : v ≠ 0) :
    formatInteger v b hb =
      (if v < 0 then ['-'] else []) ++ (natDigits b hb v.natAbs).map alphaChar := by
  unfold formatInteger
  rw [ite_eq_right hv]
  dsimp only
  rw [fmtLoop_eq_fuel b hb v.natAbs v (Nat.le_refl _)]
  simp only [List.reverse_reverse]

/-- Exact output length of `formatInteger`. -/
theorem formatInteger_length_eq (v : Int) (b : Nat) (hb : 2 ≤ b) :
    (formatInteger v b hb).length =
      if v = 0 then 1
      else (natDigits b hb v.natAbs).length + (if v < 0 then 1 else 0) := by
  by_cases hv : v = 0
  · subst hv
    rw [formatInteger_zero]
    simp
  · rw [formatInteger_eq_of_ne_zero v b hb hv]
    rw [ite_eq_right hv]
    by_cases hneg : v < 0
    · rw [ite_eq_left hneg]
      simp [hneg, Nat.add_comm]
    · rw [ite_eq_right hneg]
      simp [hneg]

/-- Every character emitted by `formatInteger` is `'-'` or from the
    lowercase digit alphabet (`format.x:14`). -/
theorem formatInteger_chars_mem_alphabet (v : Int) (b : Nat) (hb : 2 ≤ b)
    (c : Char) (hc : c ∈ formatInteger v b hb) :
    c = '-' ∨ c ∈ alphabet := by
  have hmem : ∀ d, alphaChar d ∈ alphabet := by
    intro d
    by_cases hd : d < 36
    · rw [alphaChar_eq d hd]
      exact List.getElem_mem hd
    · have h0 : alphaChar d = '0' := by unfold alphaChar; simp [hd]
      rw [h0]
      decide
  by_cases hv : v = 0
  · subst hv
    rw [formatInteger_zero] at hc
    simp only [List.mem_singleton] at hc
    subst hc
    right
    decide
  · rw [formatInteger_eq_of_ne_zero v b hb hv] at hc
    rcases List.mem_append.mp hc with hsign | hdigits
    · left
      by_cases hneg : v < 0
      · rw [ite_eq_left hneg] at hsign
        simp only [List.mem_singleton] at hsign
        exact hsign
      · rw [ite_eq_right hneg] at hsign
        simp at hsign
    · right
      rcases List.mem_map.mp hdigits with ⟨d, _, rfl⟩
      exact hmem d

/-- For valid bases `2..36`, every non-sign output character decodes
    to a digit in `[0, b)` (`format.x:14-26`). -/
theorem formatInteger_digitOf_range (v : Int) (b : Nat) (hb : 2 ≤ b) (hb36 : b ≤ 36)
    (c : Char) (hc : c ∈ formatInteger v b hb) (hne : c ≠ '-') :
    0 ≤ digitOf c ∧ digitOf c < (b : Int) := by
  by_cases hv : v = 0
  · subst hv
    rw [formatInteger_zero] at hc
    simp only [List.mem_singleton] at hc
    subst hc
    have hzero : digitOf '0' = 0 := by decide
    rw [hzero]
    constructor
    · decide
    · have hbI : (2 : Int) ≤ (b : Int) := Int.ofNat_le.mpr hb
      omega
  · rw [formatInteger_eq_of_ne_zero v b hb hv] at hc
    rcases List.mem_append.mp hc with hsign | hdigits
    · by_cases hneg : v < 0
      · rw [ite_eq_left hneg] at hsign
        simp only [List.mem_singleton] at hsign
        exact absurd hsign hne
      · rw [ite_eq_right hneg] at hsign
        simp at hsign
    · rcases List.mem_map.mp hdigits with ⟨d, hdmem, hcd⟩
      have hdlt : d < b := natDigits_digit_lt b hb v.natAbs d hdmem
      have hdlt36 : d < 36 := by omega
      have hdigit := digitOf_alphaChar d hdlt36
      have hval : digitOf c = (d : Int) := by rw [← hcd]; exact hdigit
      rw [hval]
      constructor
      · exact Int.ofNat_le.mpr (Nat.zero_le d)
      · exact Int.ofNat_lt.mpr hdlt

/-- A formatted value starts with `'-'` exactly when it is negative. -/
theorem formatInteger_head_minus_iff (v : Int) (b : Nat) (hb : 2 ≤ b) :
    (formatInteger v b hb).head? = some '-' ↔ v < 0 := by
  by_cases hv : v = 0
  · subst hv
    rw [formatInteger_zero]
    simp
  · by_cases hneg : v < 0
    · constructor
      · intro _; exact hneg
      · intro _
        rw [formatInteger_eq_of_ne_zero v b hb hv]
        rw [ite_eq_left hneg]
        simp
    · constructor
      · intro hhead
        rw [formatInteger_eq_of_ne_zero v b hb hv] at hhead
        rw [ite_eq_right hneg] at hhead
        simp only [List.nil_append] at hhead
        have hne : natDigits b hb v.natAbs ≠ [] :=
          natDigits_ne_nil_of_pos b hb v.natAbs (Int.natAbs_pos.mpr hv)
        cases hnd : natDigits b hb v.natAbs with
        | nil => exact absurd hnd hne
        | cons d ds =>
          rw [hnd] at hhead
          simp only [List.map_cons, List.head?_cons] at hhead
          injection hhead with hc
          exfalso
          exact (alphaChar_ne d).2 hc
      · intro h; omega

/-- A nonzero formatted value never begins with the digit `'0'`
    (no leading zeros). -/
theorem formatInteger_head_ne_zero (v : Int) (b : Nat) (hb : 2 ≤ b) (hb36 : b ≤ 36)
    (hv : v ≠ 0) : (formatInteger v b hb).head? ≠ some '0' := by
  by_cases hneg : v < 0
  · rw [(formatInteger_head_minus_iff v b hb).mpr hneg]
    decide
  · rw [formatInteger_eq_of_ne_zero v b hb hv]
    rw [ite_eq_right hneg]
    simp only [List.nil_append]
    have hne : natDigits b hb v.natAbs ≠ [] :=
      natDigits_ne_nil_of_pos b hb v.natAbs (Int.natAbs_pos.mpr hv)
    cases hnd : natDigits b hb v.natAbs with
    | nil => exact absurd hnd hne
    | cons d ds =>
      simp only [List.map_cons, List.head?_cons]
      intro hhead
      have heq : alphaChar d = '0' := by injection hhead
      have hdlt : d < b := natDigits_digit_lt b hb v.natAbs d (by rw [hnd]; simp)
      have hdlt36 : d < 36 := by omega
      have hdigit := digitOf_alphaChar d hdlt36
      have hzero : digitOf '0' = 0 := by decide
      have hdigit' : digitOf '0' = (d : Int) := by rw [← heq]; exact hdigit
      rw [hzero] at hdigit'
      have hd0 : d = 0 := by
        have hInt : (d : Int) = 0 := hdigit'.symm
        omega
      have hvabs : v.natAbs ≠ 0 := by
        have hpos : 0 < v.natAbs := (Int.natAbs_pos (a := v)).mpr hv
        omega
      have hdne : d ≠ 0 := natDigits_head_ne_zero b hb v.natAbs hvabs d ds hnd
      exact hdne hd0

/-- Formatting a negative value is `'-'` followed by formatting its
    absolute value. -/
theorem formatInteger_neg_eq (v : Int) (b : Nat) (hb : 2 ≤ b) (hv : v < 0) :
    formatInteger v b hb = '-' :: formatInteger (-v) b hb := by
  have hv0 : v ≠ 0 := by omega
  have hnv0 : -v ≠ 0 := by omega
  have hnotneg : ¬ -v < 0 := by omega
  rw [formatInteger_eq_of_ne_zero v b hb hv0]
  rw [formatInteger_eq_of_ne_zero (-v) b hb hnv0]
  rw [ite_eq_left hv, ite_eq_right hnotneg]
  simp [Int.natAbs_neg]

/-- Result of the source-level base guard of `formatInteger`
    (`format.x:7-11`), with the exact `_runtime_fail` message. -/
inductive FormatOutcome (α : Type) where
  | ok (value : α)
  | runtimeFail (message : String)
  deriving DecidableEq

/-- `format_integer` with the source's base validation guard. -/
def formatIntegerChecked (v : Int) (base : Int) : FormatOutcome (List Char) :=
  if h : 2 ≤ base ∧ base ≤ 36 then
    .ok (formatInteger v base.toNat (by
      have h0 : (0 : Int) ≤ base := by omega
      have hcast : ((base.toNat : Nat) : Int) = base := Int.toNat_of_nonneg h0
      have h2I : (2 : Int) ≤ ((base.toNat : Nat) : Int) := by
        rw [hcast]; exact h.1
      exact Int.ofNat_le.mp h2I))
  else
    .runtimeFail "format.integer: base must be between 2 and 36"

theorem formatIntegerChecked_runtimeFail_iff (v : Int) (base : Int) (m : String) :
    formatIntegerChecked v base = .runtimeFail m ↔
      ¬ (2 ≤ base ∧ base ≤ 36) ∧
        m = "format.integer: base must be between 2 and 36" := by
  unfold formatIntegerChecked
  by_cases h : 2 ≤ base ∧ base ≤ 36
  · rw [dite_eq_left h]
    constructor
    · intro heq; cases heq
    · intro hcon; exact absurd h hcon.1
  · rw [dite_eq_right h]
    constructor
    · intro heq
      injection heq with hm
      exact ⟨h, hm.symm⟩
    · rintro ⟨_, hm⟩
      rw [hm]

theorem formatIntegerChecked_valid (v : Int) (base : Int)
    (h : 2 ≤ base ∧ base ≤ 36) :
    ∃ hb : 2 ≤ base.toNat,
      formatIntegerChecked v base = .ok (formatInteger v base.toNat hb) := by
  have h0 : (0 : Int) ≤ base := by omega
  have hcast : ((base.toNat : Nat) : Int) = base := Int.toNat_of_nonneg h0
  have h2I : (2 : Int) ≤ ((base.toNat : Nat) : Int) := by
    rw [hcast]; exact h.1
  refine ⟨Int.ofNat_le.mp h2I, ?_⟩
  unfold formatIntegerChecked
  rw [dite_eq_left h]

/-! ## `format.x`: padding, `format_padded_integer`, fixed/scientific guard -/

/-- Padding is a no-op when the width already fits (`format.x:54-55`
    through `strings_pad_left`, `strings.x:169-195`). -/
theorem padLeft_eq_of_le (text : List Char) (width : Nat) (pad : List Char)
    (h : width ≤ text.length) : padLeft text width pad = text := by
  unfold padLeft
  rw [ite_eq_left h]

/-- `padLeft` only prepends a prefix and keeps `text` as a suffix; for a
    nonempty pad the prefix length is `width - text.length`. -/
theorem padLeft_prefix (text : List Char) (width : Nat) (pad : List Char) :
    ∃ pre, padLeft text width pad = pre ++ text ∧
      (pad ≠ [] → pre.length = width - text.length) := by
  unfold padLeft
  by_cases h : width ≤ text.length
  · rw [ite_eq_left h]
    exact ⟨[], rfl, fun _ => (Nat.sub_eq_zero_of_le h).symm⟩
  · rw [ite_eq_right h]
    dsimp only
    refine ⟨(List.replicate ((width - text.length) / pad.length) pad).flatten ++
      pad.take ((width - text.length) % pad.length), rfl, ?_⟩
    intro hpad
    rw [List.length_append, flatten_replicate_length, List.length_take]
    have hplen : 0 < pad.length := by
      cases pad with
      | nil => exact absurd rfl hpad
      | cons _ _ => simp
    have hrestlt : (width - text.length) % pad.length < pad.length :=
      Nat.mod_lt _ hplen
    rw [Nat.min_eq_left (Nat.le_of_lt hrestlt)]
    rw [Nat.mul_comm]
    exact Nat.div_add_mod (width - text.length) pad.length

/-- With a single-character pad, `padLeft` is plain `List.replicate`. -/
theorem padLeft_single_char (text : List Char) (width : Nat) (c : Char)
    (h : text.length < width) :
    padLeft text width [c] = List.replicate (width - text.length) c ++ text := by
  unfold padLeft
  have hnot : ¬ width ≤ text.length := by omega
  rw [ite_eq_right hnot]
  dsimp only
  have hlen : ([c] : List Char).length = 1 := rfl
  rw [hlen]
  have hfull : (width - text.length) / 1 = width - text.length := by omega
  have hrest : (width - text.length) % 1 = 0 := by omega
  rw [hfull, hrest]
  have hflat : ∀ k : Nat, (List.replicate k [c]).flatten = List.replicate k c := by
    intro k
    induction k with
    | zero => rfl
    | succ k ih =>
      rw [List.replicate_succ, List.flatten_cons, ih, List.replicate_succ]
      rfl
  rw [hflat]
  simp

/-- Padding to a fixed width is idempotent for a nonempty pad. -/
theorem padLeft_idem (text : List Char) (width : Nat) (pad : List Char)
    (hpad : 0 < pad.length) :
    padLeft (padLeft text width pad) width pad = padLeft text width pad := by
  apply padLeft_eq_of_le
  rw [padLeft_length text width pad hpad]
  exact Nat.le_max_left width text.length

/-- `format_padded_integer` is unchanged when the width already fits. -/
theorem formatPaddedInteger_eq_of_le (v : Int) (width : Nat) (pad : List Char)
    (b : Nat) (hb : 2 ≤ b) (hpad : 0 < pad.length)
    (h : width ≤ (formatInteger v b hb).length) :
    formatPaddedInteger v width pad b hb hpad = formatInteger v b hb := by
  unfold formatPaddedInteger
  exact padLeft_eq_of_le _ _ _ h

/-- `format_padded_integer` output is a padding prefix followed by the
    `formatInteger` text, with prefix length `width - len`. -/
theorem formatPaddedInteger_prefix (v : Int) (width : Nat) (pad : List Char)
    (b : Nat) (hb : 2 ≤ b) (hpad : 0 < pad.length) :
    ∃ pre, formatPaddedInteger v width pad b hb hpad = pre ++ formatInteger v b hb ∧
      pre.length = width - (formatInteger v b hb).length := by
  unfold formatPaddedInteger
  rcases padLeft_prefix (formatInteger v b hb) width pad with ⟨pre, heq, hlen⟩
  have hpadne : pad ≠ [] := by
    intro hp; rw [hp] at hpad; simp at hpad
  exact ⟨pre, heq, hlen hpadne⟩

/-- Concrete `format_padded_integer` outputs, including the source's
    left-padding-before-sign behaviour (`-42` width 5 pad `"0"` gives
    `"00-42"`). -/
theorem formatPaddedInteger_examples :
    formatPaddedInteger 42 5 ['0'] 10 (by decide) (by decide) = "00042".toList ∧
    formatPaddedInteger (-42) 5 ['0'] 10 (by decide) (by decide) = "00-42".toList ∧
    formatPaddedInteger 42 2 ['0'] 10 (by decide) (by decide) = "42".toList ∧
    formatPaddedInteger 0 3 ['0'] 10 (by decide) (by decide) = "000".toList ∧
    formatPaddedInteger 255 5 ['0'] 16 (by decide) (by decide) = "000ff".toList := by
  decide

/-- `format_padded_integer` with a signed width and the source's
    `format_integer` / `strings_pad_left` guards. -/
def formatPaddedChecked (v : Int) (width : Int) (pad : List Char) (base : Int) :
    FormatOutcome (List Char) :=
  match formatIntegerChecked v base with
  | .runtimeFail m => .runtimeFail m
  | .ok text =>
      if width < 0 then
        .runtimeFail "strings.pad_left: width must not be negative"
      else if pad = [] then
        .runtimeFail "strings.pad_left: pad must not be empty"
      else
        .ok (padLeft text width.toNat pad)

/-- Failure cases of `format_padded_integer` (base guard first, then
    `strings_pad_left`'s width and pad guards), each with the source's
    exact message. -/
theorem formatPaddedChecked_failures (v : Int) (width : Int) (pad : List Char) (base : Int) :
    (¬ (2 ≤ base ∧ base ≤ 36) →
      formatPaddedChecked v width pad base =
        .runtimeFail "format.integer: base must be between 2 and 36") ∧
    (2 ≤ base ∧ base ≤ 36 → width < 0 →
      formatPaddedChecked v width pad base =
        .runtimeFail "strings.pad_left: width must not be negative") ∧
    (2 ≤ base ∧ base ≤ 36 → 0 ≤ width → pad = [] →
      formatPaddedChecked v width pad base =
        .runtimeFail "strings.pad_left: pad must not be empty") := by
  have hvalid : ∀ (h : 2 ≤ base ∧ base ≤ 36),
      formatIntegerChecked v base =
        .ok (formatInteger v base.toNat (by
          have h0 : (0 : Int) ≤ base := by omega
          have hcast : ((base.toNat : Nat) : Int) = base := Int.toNat_of_nonneg h0
          have h2I : (2 : Int) ≤ ((base.toNat : Nat) : Int) := by
            rw [hcast]; exact h.1
          exact Int.ofNat_le.mp h2I)) := by
    intro h
    unfold formatIntegerChecked
    rw [dite_eq_left h]
  constructor
  · intro hbad
    have heq := (formatIntegerChecked_runtimeFail_iff v base
      "format.integer: base must be between 2 and 36").mpr ⟨hbad, rfl⟩
    unfold formatPaddedChecked
    rw [heq]
  · constructor
    · intro hbase hw
      unfold formatPaddedChecked
      rw [hvalid hbase]
      dsimp only
      rw [ite_eq_left hw]
    · intro hbase hw hpad
      unfold formatPaddedChecked
      rw [hvalid hbase]
      dsimp only
      have hwlt : ¬ width < 0 := by omega
      rw [ite_eq_right hwlt, ite_eq_left hpad]

/-- Successful checked padding: valid base, nonnegative width and
    nonempty pad yield `padLeft` of the formatted integer. -/
theorem formatPaddedChecked_valid (v : Int) (width : Int) (pad : List Char) (base : Int)
    (hbase : 2 ≤ base ∧ base ≤ 36) (hw : 0 ≤ width) (hpad : pad ≠ []) :
    ∃ hb : 2 ≤ base.toNat,
      formatPaddedChecked v width pad base =
        .ok (padLeft (formatInteger v base.toNat hb) width.toNat pad) := by
  rcases formatIntegerChecked_valid v base hbase with ⟨hb, heq⟩
  refine ⟨hb, ?_⟩
  unfold formatPaddedChecked
  rw [heq]
  dsimp only
  have hwlt : ¬ width < 0 := by omega
  rw [ite_eq_right hwlt, ite_eq_right hpad]

/-- Argument guard for `format_fixed` / `format_scientific`
    (`format.x:40-52`): `0 <= digits <= 1000`. -/
def formatDigitsOk (digits : Int) : Bool := decide (0 ≤ digits ∧ digits ≤ 1000)

theorem formatDigitsOk_iff (digits : Int) :
    formatDigitsOk digits = true ↔ 0 ≤ digits ∧ digits ≤ 1000 := by
  unfold formatDigitsOk
  exact ⟨of_decide_eq_true, decide_eq_true⟩

/-- Shared digit-count guard dispatch for `format_fixed` and
    `format_scientific`, carrying the exact `_runtime_fail` message. -/
def formatDigitsChecked (message : String) (render : Int → List Char) (digits : Int) :
    FormatOutcome (List Char) :=
  if digits < 0 ∨ digits > 1000 then .runtimeFail message
  else .ok (render digits)

theorem formatDigitsChecked_iff (message : String) (render : Int → List Char) (digits : Int) :
    (formatDigitsChecked message render digits = .ok (render digits) ↔
        0 ≤ digits ∧ digits ≤ 1000) ∧
    (formatDigitsChecked message render digits = .runtimeFail message ↔
        digits < 0 ∨ digits > 1000) := by
  unfold formatDigitsChecked
  by_cases h : digits < 0 ∨ digits > 1000
  · rw [ite_eq_left h]
    constructor
    · constructor
      · intro heq; cases heq
      · intro hok; omega
    · constructor
      · intro _; exact h
      · intro _; rfl
  · have hok : 0 ≤ digits ∧ digits ≤ 1000 := by omega
    rw [ite_eq_right h]
    constructor
    · constructor
      · intro _; exact hok
      · intro _; rfl
    · constructor
      · intro heq; cases heq
      · intro hbad; exact absurd hbad h

def formatFixedModel (render : Int → List Char) (digits : Int) : FormatOutcome (List Char) :=
  formatDigitsChecked "format.fixed: digit count must be between 0 and 1000" render digits

def formatScientificModel (render : Int → List Char) (digits : Int) : FormatOutcome (List Char) :=
  formatDigitsChecked "format.scientific: digit count must be between 0 and 1000" render digits

theorem formatFixedScientific_examples :
    formatFixedModel (fun _ => ['x']) (-1) =
      .runtimeFail "format.fixed: digit count must be between 0 and 1000" ∧
    formatFixedModel (fun _ => ['x']) 0 = .ok ['x'] ∧
    formatFixedModel (fun _ => ['x']) 1000 = .ok ['x'] ∧
    formatFixedModel (fun _ => ['x']) 1001 =
      .runtimeFail "format.fixed: digit count must be between 0 and 1000" ∧
    formatScientificModel (fun _ => ['y']) (-1) =
      .runtimeFail "format.scientific: digit count must be between 0 and 1000" ∧
    formatScientificModel (fun _ => ['y']) 0 = .ok ['y'] ∧
    formatScientificModel (fun _ => ['y']) 1000 = .ok ['y'] ∧
    formatScientificModel (fun _ => ['y']) 1001 =
      .runtimeFail "format.scientific: digit count must be between 0 and 1000" := by
  decide

/-! ## `parse.x`: result/error-kind refinement of `parse_integer` -/

/-- Error causes of `parse_integer` after the base precondition
    (`parse.x:10-86`), in source order. -/
inductive IntParseErr where
  | emptyInput
  | noDigits
  | invalidDigit
  | outOfRange
  deriving DecidableEq

/-- `ErrorKind` routing of each `parse_integer` error branch. -/
def IntParseErr.kind : IntParseErr → ErrorKind
  | .emptyInput | .noDigits | .invalidDigit => .invalid_input
  | .outOfRange => .out_of_range

/-- Exact `errors.new` message of each `parse_integer` error branch. -/
def IntParseErr.message : IntParseErr → String
  | .emptyInput => "parse.integer: empty input"
  | .noDigits => "parse.integer: no digits"
  | .invalidDigit => "parse.integer: invalid digit"
  | .outOfRange => "parse.integer: integer out of range"

def IntParseErr.toError (e : IntParseErr) : Error := errors_new e.kind e.message

/-- Precision of one digit-loop step (`parse.x:55-73`): which error
    comes first is the source's check order (digit validity before the
    overflow guard). -/
inductive DigitsParseResult where
  | ok (value : Int)
  | error (problem : IntParseErr)
  deriving DecidableEq

def digitStepRes (radix : Int) (acc : Int) (c : Char) : DigitsParseResult :=
  if digitOf c < 0 ∨ digitOf c ≥ radix then .error .invalidDigit
  else if acc < (IMIN + digitOf c).tdiv radix then .error .outOfRange
  else .ok (acc * radix - digitOf c)

def parseDigitsRes (radix : Int) : Int → List Char → DigitsParseResult
  | acc, [] => .ok acc
  | acc, c :: cs =>
      match digitStepRes radix acc c with
      | .ok acc' => parseDigitsRes radix acc' cs
      | .error e => .error e

/-- Full `parse_integer` outcome: `ok`, a source `Result.error` payload,
    or the `_runtime_fail` abort (invalid base). -/
inductive IntParseResult where
  | ok (value : Int)
  | error (problem : Error)
  | runtimeFail (message : String)
  deriving DecidableEq

/-- `parse_integer` (`parse.x:10-86`) on an already-trimmed input.
    The source's `digits == 0` check is omitted: `parsePrefix`
    guarantees a nonempty digit list whenever it succeeds. -/
def parseIntegerRes (base : Int) (text : List Char) : IntParseResult :=
  if base ≠ 0 ∧ (base < 2 ∨ base > 36) then
    .runtimeFail "parse.integer: base must be 0 or between 2 and 36"
  else if text = [] then
    .error (IntParseErr.toError .emptyInput)
  else
    match parsePrefix base text with
    | none => .error (IntParseErr.toError .noDigits)
    | some (radix, neg, digits) =>
        match parseDigitsRes (radix : Int) 0 digits with
        | .error e => .error e.toError
        | .ok acc =>
            if neg then .ok acc
            else if acc = IMIN then .error (IntParseErr.toError .outOfRange)
            else .ok (-acc)

/-- Each refined digit step agrees with `parseStep` (`parse.x:55-73`):
    success values coincide and an error corresponds to `none`. -/
theorem parseDigitsRes_ok_iff (radix : Int) (acc : Int) (cs : List Char) (v : Int) :
    parseDigitsRes radix acc cs = .ok v ↔ parseDigits radix acc cs = some v := by
  induction cs generalizing acc with
  | nil => simp [parseDigitsRes, parseDigits]
  | cons c cs ih =>
    by_cases hbad : digitOf c < 0 ∨ digitOf c ≥ radix
    · have hstep : parseStep radix acc c = none := by
        unfold parseStep
        rw [ite_eq_left hbad]
      have hres : digitStepRes radix acc c = .error .invalidDigit := by
        unfold digitStepRes
        rw [ite_eq_left hbad]
      rw [parseDigitsRes, parseDigits, hres, hstep]
      simp
    · by_cases hov : acc < (IMIN + digitOf c).tdiv radix
      · have hstep : parseStep radix acc c = none := by
          unfold parseStep
          rw [ite_eq_right hbad, ite_eq_left hov]
        have hres : digitStepRes radix acc c = .error .outOfRange := by
          unfold digitStepRes
          rw [ite_eq_right hbad, ite_eq_left hov]
        rw [parseDigitsRes, parseDigits, hres, hstep]
        simp
      · have hstep : parseStep radix acc c = some (acc * radix - digitOf c) := by
          unfold parseStep
          rw [ite_eq_right hbad, ite_eq_right hov]
        have hres : digitStepRes radix acc c = .ok (acc * radix - digitOf c) := by
          unfold digitStepRes
          rw [ite_eq_right hbad, ite_eq_right hov]
        rw [parseDigitsRes, parseDigits, hres, hstep]
        simp only
        exact ih (acc * radix - digitOf c)

/-- Error presence of the refined digit loop equals `none` of
    `parseDigits`. -/
theorem parseDigitsRes_error_iff (radix : Int) (acc : Int) (cs : List Char) :
    (∃ e, parseDigitsRes radix acc cs = .error e) ↔ parseDigits radix acc cs = none := by
  constructor
  · rintro ⟨e, he⟩
    cases h : parseDigits radix acc cs with
    | none => rfl
    | some v =>
      have hok : parseDigitsRes radix acc cs = .ok v :=
        (parseDigitsRes_ok_iff radix acc cs v).mpr h
      rw [he] at hok
      cases hok
  · intro h
    cases hr : parseDigitsRes radix acc cs with
    | ok v =>
      have hs : parseDigits radix acc cs = some v :=
        (parseDigitsRes_ok_iff radix acc cs v).mp hr
      rw [h] at hs
      cases hs
    | error e => exact ⟨e, rfl⟩

/-- Successful digit parsing only consumes valid digits below the
    radix. -/
theorem parseDigitsRes_ok_digits_valid (radix : Int) (acc : Int) (cs : List Char) (v : Int)
    (h : parseDigitsRes radix acc cs = .ok v) :
    ∀ c ∈ cs, 0 ≤ digitOf c ∧ digitOf c < radix := by
  induction cs generalizing acc with
  | nil => intro c hc; simp at hc
  | cons c cs ih =>
    cases hd : digitStepRes radix acc c with
    | error e =>
      rw [parseDigitsRes, hd] at h
      cases h
    | ok acc' =>
      rw [parseDigitsRes, hd] at h
      have hcvalid : 0 ≤ digitOf c ∧ digitOf c < radix := by
        unfold digitStepRes at hd
        by_cases hbad : digitOf c < 0 ∨ digitOf c ≥ radix
        · rw [ite_eq_left hbad] at hd
          cases hd
        · rw [ite_eq_right hbad] at hd
          by_cases hov : acc < (IMIN + digitOf c).tdiv radix
          · rw [ite_eq_left hov] at hd
            cases hd
          · rw [ite_eq_right hov] at hd
            omega
      intro x hx
      rcases List.mem_cons.mp hx with rfl | hmem
      · exact hcvalid
      · exact ih acc' h x hmem

/-- Head-position error order of the source loop: an invalid digit is
    reported before any overflow; a valid digit failing the overflow
    guard is `out_of_range`. -/
theorem parseDigitsRes_head_errors (radix acc : Int) (c : Char) (cs : List Char) :
    ((digitOf c < 0 ∨ digitOf c ≥ radix) →
        parseDigitsRes radix acc (c :: cs) = .error .invalidDigit) ∧
    ((¬ (digitOf c < 0 ∨ digitOf c ≥ radix)) ∧
       acc < (IMIN + digitOf c).tdiv radix →
        parseDigitsRes radix acc (c :: cs) = .error .outOfRange) := by
  constructor
  · intro hbad
    have hres : digitStepRes radix acc c = .error .invalidDigit := by
      unfold digitStepRes
      rw [ite_eq_left hbad]
    rw [parseDigitsRes, hres]
  · rintro ⟨hbad, hov⟩
    have hres : digitStepRes radix acc c = .error .outOfRange := by
      unfold digitStepRes
      rw [ite_eq_right hbad, ite_eq_left hov]
    rw [parseDigitsRes, hres]

/-- For a base accepted by the source precondition, `parseIntegerRes`
    never takes the `_runtime_fail` branch. -/
theorem parseIntegerRes_not_runtimeFail_of_valid (base : Int) (text : List Char) (m : String)
    (h : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36))) :
    parseIntegerRes base text ≠ .runtimeFail m := by
  unfold parseIntegerRes
  rw [ite_eq_right h]
  by_cases ht : text = []
  · rw [ite_eq_left ht]
    intro heq; cases heq
  · rw [ite_eq_right ht]
    cases hp : parsePrefix base text with
    | none =>
      dsimp only
      intro heq; cases heq
    | some p =>
      obtain ⟨radix, neg, digits⟩ := p
      dsimp only
      cases hres : parseDigitsRes (radix : Int) 0 digits with
      | error e =>
        dsimp only
        intro heq; cases heq
      | ok acc =>
        dsimp only
        by_cases hneg : neg
        · rw [ite_eq_left hneg]
          intro heq; cases heq
        · rw [ite_eq_right hneg]
          by_cases hmin : acc = IMIN
          · rw [ite_eq_left hmin]
            intro heq; cases heq
          · rw [ite_eq_right hmin]
            intro heq; cases heq

/-- Refined `parse_integer` succeeds with exactly the values of the
    Option model `parseIntegerCore`. -/
theorem parseIntegerRes_ok_iff (base : Int) (text : List Char) (v : Int) :
    parseIntegerRes base text = .ok v ↔ parseIntegerCore base text = some v := by
  by_cases hbad : base ≠ 0 ∧ (base < 2 ∨ base > 36)
  · have hres : parseIntegerRes base text =
        .runtimeFail "parse.integer: base must be 0 or between 2 and 36" := by
      unfold parseIntegerRes
      rw [ite_eq_left hbad]
    have hcore : parseIntegerCore base text = none := by
      unfold parseIntegerCore
      rw [ite_eq_left hbad]
    rw [hres, hcore]
    constructor <;> intro h <;> cases h
  · have hcore : parseIntegerCore base text =
        match parsePrefix base text with
        | none => none
        | some (radix, neg, digits) =>
            match parseDigits (radix : Int) 0 digits with
            | none => none
            | some acc => parseIntResult neg acc := by
      unfold parseIntegerCore
      rw [ite_eq_right hbad]
      rfl
    rw [hcore]
    unfold parseIntegerRes
    rw [ite_eq_right hbad]
    by_cases ht : text = []
    · rw [ht]
      simp [parsePrefix]
    · rw [ite_eq_right ht]
      cases hp : parsePrefix base text with
      | none =>
        dsimp only
        simp
      | some p =>
        obtain ⟨radix, neg, digits⟩ := p
        dsimp only
        cases hres : parseDigitsRes (radix : Int) 0 digits with
        | error e =>
          dsimp only
          have hnone : parseDigits (radix : Int) 0 digits = none :=
            (parseDigitsRes_error_iff (radix : Int) 0 digits).mp ⟨e, hres⟩
          rw [hnone]
          dsimp only
          constructor <;> intro h <;> cases h
        | ok acc =>
          dsimp only
          have hsome : parseDigits (radix : Int) 0 digits = some acc :=
            (parseDigitsRes_ok_iff (radix : Int) 0 digits acc).mp hres
          rw [hsome]
          dsimp only
          cases neg with
          | true => simp [parseIntResult]
          | false =>
            by_cases hmin : acc = IMIN
            · simp [parseIntResult, hmin]
            · simp [parseIntResult, hmin]

/-- Exact `_runtime_fail` characterisation of `parse_integer`'s base
    precondition (`parse.x:11-13`). -/
theorem parseIntegerRes_runtimeFail_iff (base : Int) (text : List Char) (m : String) :
    parseIntegerRes base text = .runtimeFail m ↔
      (base ≠ 0 ∧ (base < 2 ∨ base > 36)) ∧
        m = "parse.integer: base must be 0 or between 2 and 36" := by
  by_cases hbad : base ≠ 0 ∧ (base < 2 ∨ base > 36)
  · have hres : parseIntegerRes base text =
        .runtimeFail "parse.integer: base must be 0 or between 2 and 36" := by
      unfold parseIntegerRes
      rw [ite_eq_left hbad]
    rw [hres]
    constructor
    · intro heq
      injection heq with hm
      exact ⟨hbad, hm.symm⟩
    · rintro ⟨_, hm⟩
      rw [hm]
  · have hnr := parseIntegerRes_not_runtimeFail_of_valid base text m hbad
    constructor
    · intro heq; exact absurd heq hnr
    · rintro ⟨hb, _⟩; exact absurd hb hbad

/-- For a valid base, an `error` result is equivalent to `none` in the
    Option model (and `ok`/`error` are exhaustive). -/
theorem parseIntegerRes_error_iff (base : Int) (text : List Char) :
    (∃ e, parseIntegerRes base text = .error e) ↔
      ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36)) ∧ parseIntegerCore base text = none := by
  constructor
  · rintro ⟨e, he⟩
    have hnotbad : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36)) := by
      intro hbad
      have hr : parseIntegerRes base text =
          .runtimeFail "parse.integer: base must be 0 or between 2 and 36" := by
        unfold parseIntegerRes
        rw [ite_eq_left hbad]
      rw [hr] at he
      cases he
    refine ⟨hnotbad, ?_⟩
    cases hc : parseIntegerCore base text with
    | none => rfl
    | some v =>
      have ho : parseIntegerRes base text = .ok v :=
        (parseIntegerRes_ok_iff base text v).mpr hc
      rw [ho] at he
      cases he
  · rintro ⟨hnotbad, hnone⟩
    cases hr : parseIntegerRes base text with
    | ok v =>
      have hc : parseIntegerCore base text = some v :=
        (parseIntegerRes_ok_iff base text v).mp hr
      rw [hnone] at hc
      cases hc
    | error e => exact ⟨e, rfl⟩
    | runtimeFail m =>
      exact absurd hr (parseIntegerRes_not_runtimeFail_of_valid base text m hnotbad)

/-- Empty and sign-only inputs (`parse.x:18-21, 50-52`): empty input
    reports `empty_input`; a lone `+`/`-` reports `no_digits`. -/
theorem parseIntegerRes_empty_sign (base : Int)
    (h : ¬ (base ≠ 0 ∧ (base < 2 ∨ base > 36))) :
    parseIntegerRes base [] = .error (IntParseErr.toError .emptyInput) ∧
    parseIntegerRes base ['+'] = .error (IntParseErr.toError .noDigits) ∧
    parseIntegerRes base ['-'] = .error (IntParseErr.toError .noDigits) := by
  have hpref : ∀ c : Char, (c = '+' ∨ c = '-') → parsePrefix base [c] = none := by
    intro c hc
    unfold parsePrefix
    dsimp only
    rw [ite_eq_left hc]
    by_cases hb0 : base = 0
    · rw [ite_eq_left hb0]
      rfl
    · rw [ite_eq_right hb0]
  constructor
  · unfold parseIntegerRes
    rw [ite_eq_right h]
    simp
  · constructor
    · unfold parseIntegerRes
      rw [ite_eq_right h]
      have hp : parsePrefix base ['+'] = none := hpref '+' (Or.inl rfl)
      simp [hp]
    · unfold parseIntegerRes
      rw [ite_eq_right h]
      have hp : parsePrefix base ['-'] = none := hpref '-' (Or.inr rfl)
      simp [hp]

/-- Concrete `parse_integer` outcome classification, including error
    kinds/messages, signs, base-0 prefixes, whitespace rejection and
    64-bit boundary values. -/
theorem parseIntegerRes_examples :
    parseIntegerRes 10 "42".toList = .ok 42 ∧
    parseIntegerRes 10 "-42".toList = .ok (-42) ∧
    parseIntegerRes 10 "+0".toList = .ok 0 ∧
    parseIntegerRes 10 "-0".toList = .ok 0 ∧
    parseIntegerRes 10 "".toList = .error (IntParseErr.toError .emptyInput) ∧
    parseIntegerRes 10 "+".toList = .error (IntParseErr.toError .noDigits) ∧
    parseIntegerRes 10 "-".toList = .error (IntParseErr.toError .noDigits) ∧
    parseIntegerRes 0 "0x".toList = .error (IntParseErr.toError .noDigits) ∧
    parseIntegerRes 10 "12a".toList = .error (IntParseErr.toError .invalidDigit) ∧
    parseIntegerRes 10 "1 2".toList = .error (IntParseErr.toError .invalidDigit) ∧
    parseIntegerRes 10 " 42".toList = .error (IntParseErr.toError .invalidDigit) ∧
    parseIntegerRes 10 "42 ".toList = .error (IntParseErr.toError .invalidDigit) ∧
    parseIntegerRes 10 "9223372036854775807".toList = .ok IMAX ∧
    parseIntegerRes 10 "-9223372036854775808".toList = .ok IMIN ∧
    parseIntegerRes 10 "9223372036854775808".toList =
      .error (IntParseErr.toError .outOfRange) ∧
    parseIntegerRes 10 "-9223372036854775809".toList =
      .error (IntParseErr.toError .outOfRange) ∧
    parseIntegerRes 1 "1".toList =
      .runtimeFail "parse.integer: base must be 0 or between 2 and 36" ∧
    parseIntegerRes 37 "1".toList =
      .runtimeFail "parse.integer: base must be 0 or between 2 and 36" ∧
    parseIntegerRes 0 "0x1f".toList = .ok 31 ∧
    parseIntegerRes 0 "-0X1f".toList = .ok (-31) ∧
    parseIntegerRes 16 "FF".toList = .ok 255 := by
  decide

/-- `ErrorKind` code routing of `parse_integer` errors (`errors.x:65`):
    `invalid_input = 3`, `out_of_range = 5`. -/
theorem intParseErr_kindCode :
    kindCode (IntParseErr.emptyInput).kind = 3 ∧
    kindCode (IntParseErr.noDigits).kind = 3 ∧
    kindCode (IntParseErr.invalidDigit).kind = 3 ∧
    kindCode (IntParseErr.outOfRange).kind = 5 := by
  decide

/-- Exact `errors.new` messages of all `parse_integer` error branches. -/
theorem intParseErr_message :
    (IntParseErr.emptyInput).message = "parse.integer: empty input" ∧
    (IntParseErr.noDigits).message = "parse.integer: no digits" ∧
    (IntParseErr.invalidDigit).message = "parse.integer: invalid digit" ∧
    (IntParseErr.outOfRange).message = "parse.integer: integer out of range" := by
  decide

/-! ## `parse.x`: `allow_whitespace` (`strings_trim`) model -/

/-- `strings_trim` on a character list, using the exact
    `StdlibStrings.isSpace` scalar set (`strings.x:27`, `:271`). -/
def trimChar (cs : List Char) : List Char :=
  (XDesign.Stdlib.Strings.trim XDesign.Stdlib.Strings.isSpace (cs.map Char.toNat)).map Char.ofNat

theorem trimChar_nil : trimChar ([] : List Char) = [] := by
  unfold trimChar
  rw [List.map_nil, XDesign.Stdlib.Strings.trim_nil]
  rfl

theorem trimChar_length_le (cs : List Char) :
    (trimChar cs).length ≤ cs.length := by
  unfold trimChar
  rw [List.length_map]
  have h := XDesign.Stdlib.Strings.trim_length_le XDesign.Stdlib.Strings.isSpace
    (cs.map Char.toNat)
  rw [List.length_map] at h
  exact h

/-- Trimming is idempotent (`strings_trim` law carried to `List Char`). -/
theorem trimChar_idem (cs : List Char) : trimChar (trimChar cs) = trimChar cs := by
  unfold trimChar
  have hsub : ∀ x : Nat,
      x ∈ XDesign.Stdlib.Strings.trim XDesign.Stdlib.Strings.isSpace (cs.map Char.toNat) →
        x ∈ cs.map Char.toNat := by
    intro x hx
    have hEndSub : ∀ ys : List Nat, ∀ y ∈
        XDesign.Stdlib.Strings.trimEnd XDesign.Stdlib.Strings.isSpace ys, y ∈ ys := by
      intro ys y hy
      rcases XDesign.Stdlib.Strings.trimEnd_suffix XDesign.Stdlib.Strings.isSpace ys with
        ⟨s, hys, _⟩
      rw [hys]
      exact List.mem_append.mpr (Or.inl hy)
    have hxStart : x ∈ XDesign.Stdlib.Strings.trimStart
        XDesign.Stdlib.Strings.isSpace (cs.map Char.toNat) := by
      apply hEndSub
      exact hx
    rcases XDesign.Stdlib.Strings.trimStart_split XDesign.Stdlib.Strings.isSpace
        (cs.map Char.toNat) with ⟨r, hxs, _⟩
    rw [hxs]
    exact List.mem_append.mpr (Or.inr hxStart)
  have hmap : ((XDesign.Stdlib.Strings.trim XDesign.Stdlib.Strings.isSpace
        (cs.map Char.toNat)).map Char.ofNat).map Char.toNat =
      XDesign.Stdlib.Strings.trim XDesign.Stdlib.Strings.isSpace (cs.map Char.toNat) := by
    rw [List.map_map]
    let l := XDesign.Stdlib.Strings.trim XDesign.Stdlib.Strings.isSpace (cs.map Char.toNat)
    have hpoint : ∀ x ∈ l, (Char.toNat ∘ Char.ofNat) x = x := by
      intro x hx
      rcases List.mem_map.mp (hsub x hx) with ⟨c, _, hc⟩
      rw [← hc]
      change (Char.ofNat c.toNat).toNat = c.toNat
      rw [Char.ofNat_toNat]
    calc
      List.map (Char.toNat ∘ Char.ofNat) l = List.map id l :=
        List.map_congr_left hpoint
      _ = l := List.map_id l
  rw [hmap]
  rw [XDesign.Stdlib.Strings.trim_idem]

/-- `parse_integer` with the `allow_whitespace` flag (`parse.x:10, 14-17`). -/
def parseIntegerModel (allowWs : Bool) (base : Int) (text : List Char) : IntParseResult :=
  parseIntegerRes base (if allowWs then trimChar text else text)

theorem parseIntegerModel_idem (base : Int) (text : List Char) :
    parseIntegerModel true base (trimChar text) = parseIntegerModel true base text := by
  unfold parseIntegerModel
  simp [trimChar_idem]

theorem parseIntegerModel_examples :
    parseIntegerModel true 10 " 42 ".toList = .ok 42 ∧
    parseIntegerModel false 10 " 42 ".toList = .error (IntParseErr.toError .invalidDigit) ∧
    parseIntegerModel true 10 "\t-7\n".toList = .ok (-7) ∧
    parseIntegerModel true 10 "   ".toList = .error (IntParseErr.toError .emptyInput) ∧
    parseIntegerModel true 0 " 0x1f ".toList = .ok 31 ∧
    parseIntegerModel true 10 "1 2".toList = .error (IntParseErr.toError .invalidDigit) ∧
    parseIntegerModel false 10 "42".toList = .ok 42 := by
  decide

/-! ## `parse.x`: `parse_boolean` and `parse_character` as `Result<_, Error>` -/

/-- `parse_boolean` (`parse.x:103-111`) with the exact `Error` payload. -/
def parseBooleanResult (text : List Char) : Result Bool Error :=
  if text = ['t', 'r', 'u', 'e'] then .ok true
  else if text = ['f', 'a', 'l', 's', 'e'] then .ok false
  else .error (errors_new .invalid_input "parse.boolean: expected true or false")

/-- `parse_boolean` succeeds with `b` exactly on `format_boolean b`
    (format/parse round-trip in both directions). -/
theorem parseBooleanResult_ok_iff (text : List Char) (b : Bool) :
    parseBooleanResult text = .ok b ↔ text = formatBoolean b := by
  cases b with
  | true =>
    have hfmt : formatBoolean true = (['t', 'r', 'u', 'e'] : List Char) := by decide
    rw [hfmt]
    unfold parseBooleanResult
    by_cases h1 : text = ['t', 'r', 'u', 'e']
    · rw [ite_eq_left h1]
      rw [h1]
      decide
    · by_cases h2 : text = ['f', 'a', 'l', 's', 'e']
      · rw [ite_eq_right h1, ite_eq_left h2]
        rw [h2]
        decide
      · rw [ite_eq_right h1, ite_eq_right h2]
        constructor
        · intro heq; cases heq
        · intro heq; exact absurd heq h1
  | false =>
    have hfmt : formatBoolean false = (['f', 'a', 'l', 's', 'e'] : List Char) := by decide
    rw [hfmt]
    unfold parseBooleanResult
    by_cases h1 : text = ['t', 'r', 'u', 'e']
    · rw [ite_eq_left h1]
      rw [h1]
      decide
    · by_cases h2 : text = ['f', 'a', 'l', 's', 'e']
      · rw [ite_eq_right h1, ite_eq_left h2]
        rw [h2]
        decide
      · rw [ite_eq_right h1, ite_eq_right h2]
        constructor
        · intro heq; cases heq
        · intro heq; exact absurd heq h2

/-- `parse_boolean` rejects every other input with `invalid_input` and
    the source message. -/
theorem parseBooleanResult_error_iff (text : List Char) :
    parseBooleanResult text =
        .error (errors_new .invalid_input "parse.boolean: expected true or false") ↔
      text ≠ ['t', 'r', 'u', 'e'] ∧ text ≠ ['f', 'a', 'l', 's', 'e'] := by
  unfold parseBooleanResult
  by_cases h1 : text = ['t', 'r', 'u', 'e']
  · rw [ite_eq_left h1]
    rw [h1]
    decide
  · by_cases h2 : text = ['f', 'a', 'l', 's', 'e']
    · rw [ite_eq_right h1, ite_eq_left h2]
      rw [h2]
      decide
    · rw [ite_eq_right h1, ite_eq_right h2]
      constructor
      · intro _; exact ⟨h1, h2⟩
      · intro _; rfl

/-- `parse_boolean ∘ format_boolean = id` on `Result`. -/
theorem parseBooleanResult_roundtrip (b : Bool) :
    parseBooleanResult (formatBoolean b) = .ok b :=
  (parseBooleanResult_ok_iff (formatBoolean b) b).mpr rfl

/-- `parse_character` (`parse.x:113-118`): singleton inputs return the
    scalar; all other lengths report `invalid_input` with the source
    message.  Also cross-checked against `parseCharacterModel`. -/
def parseCharacterResult (text : List Char) : Result Char Error :=
  match text with
  | [c] => .ok c
  | _ => .error (errors_new .invalid_input
      "parse.character: expected exactly one character")

theorem parseCharacterResult_spec (text : List Char) :
    (∀ c : Char, parseCharacterResult text = .ok c ↔ text = [c]) ∧
    (parseCharacterResult text =
        .error (errors_new .invalid_input
          "parse.character: expected exactly one character") ↔
      text.length ≠ 1) ∧
    (result_ok (parseCharacterResult text) = parseCharacterModel text) := by
  cases text with
  | nil =>
    refine ⟨?_, ?_, ?_⟩
    · intro c; simp [parseCharacterResult]
    · simp [parseCharacterResult]
    · simp [parseCharacterResult, parseCharacterModel, result_ok]
  | cons a rest =>
    cases rest with
    | nil =>
      refine ⟨?_, ?_, ?_⟩
      · intro c
        simp [parseCharacterResult]
      · simp [parseCharacterResult]
      · simp [parseCharacterResult, parseCharacterModel, result_ok]
    | cons b rest2 =>
      refine ⟨?_, ?_, ?_⟩
      · intro c
        simp [parseCharacterResult]
      · simp [parseCharacterResult, List.length_cons]
      · simp [parseCharacterResult, parseCharacterModel, result_ok]

/-! ## `parse.x`: `parse_float` result model and floattext grammar bridge -/

/-- `parse_float`'s status dispatch (`parse.x:93-100`) as
    `Result<float, Error>`. -/
def parseFloatStatusRes (status : Int) (value : Float) : Result Float Error :=
  if status = 0 then .ok value
  else if status = 2 then
    .error (errors_new .out_of_range "parse.float: number out of range")
  else .error (errors_new .invalid_input "parse.float: invalid number")

/-- Optional `strings_trim` source selection (`parse.x:89-92`). -/
def floatSource (allowWs : Bool) (text : List Char) : List Char :=
  if allowWs then trimChar text else text

/-- `parse_float` (`parse.x:88-101`), parameterised by the abstract
    `floattext.parse` scanner `parseFn`. -/
def parseFloatModel (parseFn : List Char → Int × Float) (allowWs : Bool) (text : List Char) :
    Result Float Error :=
  match parseFn (floatSource allowWs text) with
  | (status, value) => parseFloatStatusRes status value

/-- Status dispatch contracts of `parse_float`: `0` succeeds with the
    scanner value, `2` reports `out_of_range`, every other status
    reports `invalid_input`. -/
theorem parseFloatStatus_contract (status : Int) (value : Float) :
    (status = 0 → parseFloatStatusRes status value = .ok value) ∧
    (status = 2 → parseFloatStatusRes status value =
      .error (errors_new .out_of_range "parse.float: number out of range")) ∧
    (status ≠ 0 → status ≠ 2 → parseFloatStatusRes status value =
      .error (errors_new .invalid_input "parse.float: invalid number")) := by
  constructor
  · intro h0
    unfold parseFloatStatusRes
    rw [ite_eq_left h0]
  · constructor
    · intro h2
      unfold parseFloatStatusRes
      have h0 : ¬ status = 0 := by omega
      rw [ite_eq_right h0, ite_eq_left h2]
    · intro h0 h2
      unfold parseFloatStatusRes
      rw [ite_eq_right h0, ite_eq_right h2]

/-- If the pure-X scanner rejects a source by grammar
    (`floatLiteralOk = false`, so it returns status 1), `parse_float`
    reports `invalid_input` with the source message. -/
theorem parseFloatModel_grammar_reject (parseFn : List Char → Int × Float)
    (allowWs : Bool) (text : List Char)
    (hbad : ∀ s, XDesign.Stdlib.Floattext.floatLiteralOk s = false →
      (parseFn s).1 = 1) :
    XDesign.Stdlib.Floattext.floatLiteralOk (floatSource allowWs text) = false →
    parseFloatModel parseFn allowWs text =
      .error (errors_new .invalid_input "parse.float: invalid number") := by
  intro hgram
  unfold parseFloatModel
  rcases hp : parseFn (floatSource allowWs text) with ⟨status, value⟩
  have hs : status = 1 := by
    have h1 := hbad (floatSource allowWs text) hgram
    rw [hp] at h1
    exact h1
  have h0 : ¬ status = 0 := by omega
  have h2 : ¬ status = 2 := by omega
  dsimp only
  unfold parseFloatStatusRes
  rw [ite_eq_right h0, ite_eq_right h2]

/-- If the scanner accepts a source by grammar (`floatLiteralOk = true`),
    its status is `0` or `2`, so `parse_float` never reports the
    `invalid number` error. -/
theorem parseFloatModel_grammar_valid (parseFn : List Char → Int × Float)
    (allowWs : Bool) (text : List Char)
    (hOK : ∀ s, XDesign.Stdlib.Floattext.floatLiteralOk s = true →
      (parseFn s).1 = 0 ∨ (parseFn s).1 = 2) :
    XDesign.Stdlib.Floattext.floatLiteralOk (floatSource allowWs text) = true →
    parseFloatModel parseFn allowWs text ≠
      .error (errors_new .invalid_input "parse.float: invalid number") := by
  intro hgram hEq
  unfold parseFloatModel at hEq
  rcases hp : parseFn (floatSource allowWs text) with ⟨status, value⟩
  have hs : status = 0 ∨ status = 2 := by
    have h1 := hOK (floatSource allowWs text) hgram
    rw [hp] at h1
    exact h1
  rw [hp] at hEq
  dsimp only at hEq
  unfold parseFloatStatusRes at hEq
  rcases hs with h0 | h2
  · rw [ite_eq_left h0] at hEq
    cases hEq
  · have hnot0 : ¬ status = 0 := by omega
    rw [ite_eq_right hnot0, ite_eq_left h2] at hEq
    injection hEq with he
    have hk := congrArg Error.kind he
    cases hk

/-- Concrete `parse_float` examples: `allow_whitespace` enables trimming
    of the abstract scanner source, and status 0/2/other dispatch. -/
theorem parseFloatModel_examples :
    parseFloatModel
        (fun s => if s = "1.5".toList then (0, 1.5) else (1, 0.0)) true " 1.5 ".toList =
      .ok 1.5 ∧
    parseFloatModel
        (fun s => if s = "1.5".toList then (0, 1.5) else (1, 0.0)) false " 1.5 ".toList =
      .error (errors_new .invalid_input "parse.float: invalid number") ∧
    parseFloatModel (fun _ => (2, 0.0)) false "1e999".toList =
      .error (errors_new .out_of_range "parse.float: number out of range") ∧
    parseFloatModel (fun _ => (1, 0.0)) true "abc".toList =
      .error (errors_new .invalid_input "parse.float: invalid number") := by
  decide

/-- The strict decimal grammar classifier of the former runtime path
    (`StdlibFormats.floatSyntax`) coincides extensionally with the
    pure-X `floattext_parse` grammar (`StdlibFloattext.floatLiteralOk`). -/
theorem floatSyntax_eq_floatLiteralOk (cs : List Char) :
    floatSyntax cs = XDesign.Stdlib.Floattext.floatLiteralOk cs := by
  have hdigit : ∀ c : Char,
      isDecDigit c = XDesign.Stdlib.Floattext.isDigitChar c := by
    intro c
    unfold isDecDigit XDesign.Stdlib.Floattext.isDigitChar
    by_cases h1 : 48 ≤ c.toNat <;> by_cases h2 : c.toNat ≤ 57 <;> simp [h1, h2]
  have hdrop : ∀ l : List Char,
      dropDigits l = XDesign.Stdlib.Floattext.takeDigits l := by
    intro l
    induction l with
    | nil => rfl
    | cons c rest ih =>
      unfold dropDigits XDesign.Stdlib.Floattext.takeDigits
      rw [hdigit c]
      by_cases hc : XDesign.Stdlib.Floattext.isDigitChar c = true
      · simp [hc, ih]
      · have hcf : XDesign.Stdlib.Floattext.isDigitChar c = false := by
          cases h : XDesign.Stdlib.Floattext.isDigitChar c <;> simp_all
        simp [hcf]
  have hall : ∀ l : List Char,
      allDigits l = true ↔ XDesign.Stdlib.Floattext.takeDigits l = [] := by
    intro l
    induction l with
    | nil => simp [allDigits, XDesign.Stdlib.Floattext.takeDigits]
    | cons c rest ih =>
      unfold allDigits XDesign.Stdlib.Floattext.takeDigits
      rw [hdigit c]
      by_cases hb : XDesign.Stdlib.Floattext.isDigitChar c = true
      · simp [hb, ih]
      · have hbf : XDesign.Stdlib.Floattext.isDigitChar c = false := by
          cases h : XDesign.Stdlib.Floattext.isDigitChar c <;> simp_all
        simp [hbf]
  have hallb : ∀ r : List Char,
      allDigits r = decide (XDesign.Stdlib.Floattext.takeDigits r = []) := by
    intro r
    have h := hall r
    by_cases hb : allDigits r = true
    · have ht : XDesign.Stdlib.Floattext.takeDigits r = [] := h.mp hb
      simp [hb, ht]
    · have hbf : allDigits r = false := by
        cases h' : allDigits r <;> simp_all
      have ht : XDesign.Stdlib.Floattext.takeDigits r ≠ [] := by
        intro ht; exact hb (h.mpr ht)
      simp [hbf, ht]
  have hexp : ∀ l : List Char,
      expTailOk l = XDesign.Stdlib.Floattext.expTailOkF l := by
    intro l
    cases l with
    | nil => rfl
    | cons c rest =>
      unfold expTailOk XDesign.Stdlib.Floattext.expTailOkF
      by_cases he : c = 'e' ∨ c = 'E'
      · cases rest with
        | nil => simp [he]
        | cons d r =>
          by_cases hp : d = '+'
          · subst d
            simp [he, hallb r]
          · by_cases hm : d = '-'
            · subst d
              simp [he, hallb r]
            · simp [he, hp, hm, hallb (d :: r)]
      · simp [he]
  have hmant : ∀ cs : List Char,
      mantExpOk cs = XDesign.Stdlib.Floattext.mantissaOk cs := by
    intro cs
    unfold mantExpOk XDesign.Stdlib.Floattext.mantissaOk
    by_cases hsame : dropDigits cs = cs
    · have htake : XDesign.Stdlib.Floattext.takeDigits cs = cs := by
        rw [← hdrop cs]; exact hsame
      rw [ite_eq_left hsame]
      simp only [htake]
      cases cs with
      | nil => simp
      | cons c r =>
        by_cases hdot : c = '.'
        · subst c
          simp only [ite_true, Bool.false_or]
          rw [hdrop r, hexp (XDesign.Stdlib.Floattext.takeDigits r)]
        · simp [hdot]
    · have htake : XDesign.Stdlib.Floattext.takeDigits cs ≠ cs := by
        intro h
        apply hsame
        rw [hdrop cs]
        exact h
      rw [ite_eq_right hsame]
      simp only [hdrop cs]
      rw [ite_eq_right htake]
      dsimp only
      cases h : XDesign.Stdlib.Floattext.takeDigits cs with
      | nil =>
        dsimp only
        rfl
      | cons d r =>
        by_cases hdot : d = '.'
        · subst d
          simp only [Bool.true_or, Bool.true_and]
          rw [hdrop r, hexp (XDesign.Stdlib.Floattext.takeDigits r)]
        · simpa [hdot] using hexp (d :: r)
  cases cs with
  | nil => exact hmant []
  | cons c rest =>
    by_cases h1 : c = '-'
    · subst c
      show mantExpOk rest = XDesign.Stdlib.Floattext.mantissaOk rest
      exact hmant rest
    · by_cases h2 : c = '+'
      · subst c
        show mantExpOk rest = XDesign.Stdlib.Floattext.mantissaOk rest
        exact hmant rest
      · simp [floatSyntax, XDesign.Stdlib.Floattext.floatLiteralOk, h1, h2, hmant]

end XDesign.Stdlib.FormatParseMore
