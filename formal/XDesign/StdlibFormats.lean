/-
  XDesign.Stdlib.Formats
  ----------------------
  Lean models and proofs for X's text parsing, numeric formatting, fmtx
  formatting framework, decimal floating point, and pseudo-random generator
  modules:

  * `stdlib/core/lang/parse.x` (`parse_integer`, `parse_float`,
    `parse_boolean`, `parse_character`),
  * `stdlib/core/text/format.x` (`format_integer`, `format_padded_integer`,
    `format_boolean`),
  * `stdlib/core/text/fmtx.x` / `fmt2x.x` (`fmtx_pad_string`,
    `fmtx_pad_integral`, `fmtx_debug_text`, debug builders, `fmtx_repeat_char`),
  * `stdlib/core/math/cdecimal.x` (`cdecimal_round_unsigned` rounding modes,
    coefficient rounding, `quantize`, special words),
  * `stdlib/core/math/random.x` (xorshift32 step via explicit algebraic
    inverse, seeding, `next_below`, `next_u63` range),
  * `stdlib/core/math/math.x` (`checked_add/sub`, saturating, `clamp`),
  * `stdlib/core/math/complex.x` (exact algebraic model).

  Model conventions
  * X strings are sequences of Unicode scalar values; the string models below
    operate on `List Char` (`String.toList`), consistent with `StdlibUtf8`.
    Lean string literals are written with X `{{` / `}}` escapes resolved
    (X `"\\u{{"` is Lean `"\\u{"`).
  * X `integer` is signed 64-bit.  The source's checked overflow guards are
    modelled directly in `Int` (`MIN/MAX` bounds); `Int.tdiv` / `Int.tmod`
    reproduce X's native truncating `/` and remainder (C semantics).
  * Bitwise code (`random.x`) is modelled on `BitVec 32` where X masks to
    32-bit words.
-/

namespace XDesign.Stdlib.Formats

/-! ## Shared helpers and Int arithmetic lemmas -/

/-- X `limits.INTEGER_MAX`. -/
def IMAX : Int := 9223372036854775807
/-- X `limits.INTEGER_MIN`. -/
def IMIN : Int := -9223372036854775807 - 1
/-- `-INTEGER_MIN = 2^63`. -/
def M63 : Nat := 9223372036854775808

theorem IMIN_eq : IMIN = -(9223372036854775808 : Int) := by decide
theorem IMAX_eq : IMAX = (9223372036854775808 : Int) - 1 := by decide

theorem sign_eq_one_of_pos {b : Int} (hb : 0 < b) : b.sign = 1 := by
  cases b with
  | ofNat n => cases n with
    | zero => simp at hb
    | succ _ => rfl
  | negSucc _ => simp at hb

/-- Truncating division of a non-positive value by a positive one is
    non-positive. -/
theorem tdiv_nonpos_of_nonpos {a b : Int} (hb : 0 < b) (ha : a ≤ 0) :
    a.tdiv b ≤ 0 := by
  by_cases hz : a = 0
  · simp [hz]
  · have hlt : a < 0 := by omega
    have hu := (Int.ediv_emod_unique (a := a) (b := b)
      (r := a % b) (q := a / b) hb).mp ⟨rfl, rfl⟩
    have hle : a / b < 0 := by
      by_cases hq : a / b < 0
      · exact hq
      · have hq0 : 0 ≤ a / b := by omega
        have hm : 0 ≤ b * (a / b) := Int.mul_nonneg (by omega) hq0
        omega
    rw [Int.tdiv_eq_ediv]
    by_cases hd : 0 ≤ a ∨ b ∣ a
    · rw [if_pos hd]; omega
    · rw [if_neg hd, sign_eq_one_of_pos hb]; omega

/-- `(-m).tdiv r = -(m / r)` for natural `m` and positive `r` (truncating). -/
theorem tdiv_neg_pos (m r : Nat) (hr : 0 < r) :
    (-(m : Int)).tdiv (r : Int) = -((m / r : Nat) : Int) := by
  have hrI : (0 : Int) < (r : Int) := by exact_mod_cast hr
  have hnp := tdiv_nonpos_of_nonpos hrI (by omega : (-(m : Int)) ≤ 0)
  have h1 : (-(m : Int)).tdiv (r : Int) =
      -(((-(m : Int)).tdiv (r : Int)).natAbs : Int) := by
    rcases Int.natAbs_eq ((-(m : Int)).tdiv (r : Int)) with h' | h' <;> omega
  rw [h1, Int.natAbs_tdiv]
  rw [show ((-(m : Int)).natAbs) = m by simp, show ((r : Int).natAbs) = r by simp]
  rfl

/-- `(-m).tmod r = -(m % r)` for natural `m` and positive `r`. -/
theorem tmod_neg_pos (m r : Nat) (hr : 0 < r) :
    (-(m : Int)).tmod (r : Int) = -(((m % r : Nat)) : Int) := by
  have hrI : (0 : Int) < (r : Int) := by exact_mod_cast hr
  have h := Int.tdiv_mul_add_tmod (-(m : Int)) (r : Int)
  rw [tdiv_neg_pos m r hr] at h
  have hdm0 : m % r + r * (m / r) = m := by
    rw [Nat.add_comm]; exact Nat.div_add_mod m r
  have hdm : ((m % r : Nat) : Int) + (r : Int) * ((m / r : Nat) : Int) = (m : Int) := by
    exact_mod_cast hdm0
  have hmul : -((m / r : Nat) : Int) * (r : Int) =
      -((r : Int) * ((m / r : Nat) : Int)) := by
    rw [Int.neg_mul, Int.mul_comm ((m / r : Nat) : Int) (r : Int)]
  omega

/-! ## `stdlib/core/lang/parse.x`

`parse_integer` accumulates the negated magnitude in `acc`; the overflow guard
`acc < (INTEGER_MIN + digit) / radix` is shown to be exactly "the new magnitude
stays ≤ 2^63" (i.e. the new negative value stays ≥ `INTEGER_MIN`).  At the end,
the positive branch rejects `INTEGER_MIN` (`acc == INTEGER_MIN`) so that the
final negation `-acc` does not overflow. -/

/-- Digit decoding of `parse_integer` (`parse.x:55-64`); returns `-1` for any
    character outside `[0-9a-zA-Z]`. -/
def digitOf (c : Char) : Int :=
  if 48 ≤ c.toNat ∧ c.toNat ≤ 57 then Int.ofNat c.toNat - 48
  else if 97 ≤ c.toNat ∧ c.toNat ≤ 122 then Int.ofNat c.toNat - 97 + 10
  else if 65 ≤ c.toNat ∧ c.toNat ≤ 90 then Int.ofNat c.toNat - 65 + 10
  else -1

/-- One digit step of `parse_integer` (`parse.x:56-73`). -/
def parseStep (radix acc : Int) (c : Char) : Option Int :=
  if digitOf c < 0 ∨ digitOf c ≥ radix then none
  else if acc < (IMIN + digitOf c).tdiv radix then none
  else some (acc * radix - digitOf c)

/-- Digit loop of `parse_integer`. -/
def parseDigits (radix : Int) : Int → List Char → Option Int
  | acc, [] => some acc
  | acc, c :: cs =>
      match parseStep radix acc c with
      | none => none
      | some acc' => parseDigits radix acc' cs

/-- Final sign/overflow handling of `parse_integer` (`parse.x:75-84`). -/
def parseIntResult (negative : Bool) (acc : Int) : Option Int :=
  if negative then some acc
  else if acc = IMIN then none
  else some (-acc)

/-- The exact overflow guard equivalence: for `0 ≤ d < r`, `2 ≤ r ≤ 36`, and
    `acc = -m`, `parseStep` succeeds iff `m*r + d ≤ 2^63`, and then yields the
    negated new magnitude. -/
theorem parseStep_neg (m d r : Nat) (hr : 2 ≤ r) (hr36 : r ≤ 36) (hd : d < r)
    (c : Char) (hc : digitOf c = (d : Int)) :
    parseStep (r : Int) (-(m : Int)) c =
      if m * r + d ≤ M63 then some (-(((m * r + d : Nat)) : Int)) else none := by
  have hdM : d ≤ M63 := by show d ≤ 9223372036854775808; omega
  unfold parseStep
  rw [hc]
  have hd0 : ¬ ((d : Int) < 0 ∨ (d : Int) ≥ (r : Int)) := by
    have h1 : (0 : Int) ≤ (d : Int) := by exact_mod_cast (Nat.zero_le d)
    have h2 : (d : Int) < (r : Int) := by exact_mod_cast hd
    omega
  rw [if_neg hd0]
  have hsub : ((M63 - d : Nat) : Int) = (M63 : Int) - (d : Int) := Int.ofNat_sub hdM
  have hIM : IMIN + (d : Int) = -((M63 - d : Nat) : Int) := by
    rw [hsub, IMIN_eq]
    have hM63 : (M63 : Int) = 9223372036854775808 := rfl
    rw [hM63]; omega
  rw [hIM, tdiv_neg_pos (M63 - d) r (by omega)]
  by_cases hb : m * r + d ≤ M63
  · have hq : m ≤ ((M63 - d : Nat) / r : Nat) := by
      rw [Nat.le_div_iff_mul_le (by omega : 0 < r)]
      omega
    have hqi : (m : Int) ≤ (((M63 - d : Nat) / r : Nat) : Int) := by exact_mod_cast hq
    have hnot : ¬ (-(m : Int) < -(((M63 - d : Nat) / r : Nat) : Int)) := by omega
    rw [if_neg hnot, if_pos hb]
    congr 1
    have cast : ((m * r + d : Nat) : Int) = (m : Int) * (r : Int) + (d : Int) := by
      push_cast; rfl
    have hneg : (-(m : Int)) * (r : Int) = -((m : Int) * (r : Int)) := Int.neg_mul ..
    rw [cast, hneg, Int.neg_add]; omega
  · have hlt2nat : ((M63 - d : Nat) / r : Nat) < m := by
      rw [Nat.div_lt_iff_lt_mul (by omega : 0 < r)]
      omega
    have hlt2 : (((M63 - d : Nat) / r : Nat) : Int) < (m : Int) := by
      exact_mod_cast hlt2nat
    have hyes : (-(m : Int) < -(((M63 - d : Nat) / r : Nat) : Int)) := by omega
    rw [if_pos hyes, if_neg hb]

/-- Natural value of a character list as base-`r` digits (only meaningful when
    every character has a valid digit; invalid digits make it `none`). -/
def digitsValue (r : Nat) : List Char → Option Nat
  | [] => some 0
  | c :: cs =>
      match digitsValue r cs with
      | none => none
      | some v =>
          if 0 ≤ digitOf c ∧ digitOf c < (r : Int) then
            some ((digitOf c).toNat * r ^ cs.length + v)
          else none

theorem horner_step (m d r k v : Nat) :
    (m * r + d) * r ^ k + v = m * r ^ (k + 1) + (d * r ^ k + v) := by
  rw [Nat.add_mul, Nat.mul_assoc]
  rw [Nat.pow_succ]
  rw [Nat.mul_comm r (r ^ k)]
  omega

/-- Exact semantics of the digit loop: starting from `-(m)` with `m ≤ 2^63`, the
    loop accepts exactly the valid digit lists whose combined magnitude stays
    `≤ 2^63`, and returns the negated combined magnitude. -/
theorem parseDigits_eq (r : Nat) (hr : 2 ≤ r) (hr36 : r ≤ 36) (cs : List Char) :
    ∀ (m : Nat), m ≤ M63 →
      parseDigits (r : Int) (-(m : Int)) cs =
        match digitsValue r cs with
        | none => none
        | some v =>
            if m * r ^ cs.length + v ≤ M63 then
              some (-(((m * r ^ cs.length + v : Nat)) : Int))
            else none := by
  induction cs with
  | nil =>
    intro m hm
    simp only [parseDigits, digitsValue, List.length_nil, Nat.pow_zero, Nat.mul_one,
      Nat.add_zero]
    by_cases h : m ≤ M63
    · rw [if_pos h]
    · exact absurd hm h
  | cons c cs ih =>
    intro m hm
    by_cases hd : 0 ≤ digitOf c ∧ digitOf c < (r : Int)
    · have hdNat : (digitOf c).toNat < r := by
        have h0 : (0 : Int) ≤ digitOf c := hd.1
        have hlt : digitOf c < (r : Int) := hd.2
        omega
      have hc : digitOf c = ((digitOf c).toNat : Int) := by omega
      have hstep := parseStep_neg m (digitOf c).toNat r hr hr36 hdNat c hc
      have hdv : digitsValue r (c :: cs) =
          match digitsValue r cs with
          | none => none
          | some v => some ((digitOf c).toNat * r ^ cs.length + v) := by
        simp only [digitsValue, hd]
        split <;> rfl
      rw [parseDigits, hstep]
      by_cases hstepok : m * r + (digitOf c).toNat ≤ M63
      · rw [if_pos hstepok]
        dsimp only
        have hm' : m * r + (digitOf c).toNat ≤ M63 := hstepok
        rw [ih (m * r + (digitOf c).toNat) hm']
        rw [hdv]
        cases hv : digitsValue r cs with
        | none => simp only [hv]
        | some v =>
          simp only [hv]
          have hEq := horner_step m (digitOf c).toNat r cs.length v
          simp only [List.length_cons]
          rw [← hEq]
      · rw [if_neg hstepok]
        dsimp only
        rw [hdv]
        cases hv : digitsValue r cs with
        | none => simp only [hv]
        | some v =>
          simp only [hv]
          have hEq := horner_step m (digitOf c).toNat r cs.length v
          simp only [List.length_cons]
          rw [← hEq]
          have hfin : ¬ ((m * r + (digitOf c).toNat) * r ^ cs.length + v ≤ M63) := by
            intro hle
            have hpow : 1 ≤ r ^ cs.length := Nat.one_le_pow cs.length r (by omega)
            have hle2 : (m * r + (digitOf c).toNat) * 1 ≤
                (m * r + (digitOf c).toNat) * r ^ cs.length :=
              Nat.mul_le_mul_left _ hpow
            omega
          rw [if_neg hfin]
    · have hdv : digitsValue r (c :: cs) = none := by
        simp only [digitsValue, hd]; split <;> simp
      rw [parseDigits, hdv]
      have hstepNone : parseStep (r : Int) (-(m : Int)) c = none := by
        unfold parseStep
        have hcond : digitOf c < 0 ∨ digitOf c ≥ (r : Int) := by omega
        rw [if_pos hcond]
      rw [hstepNone]

/-- Marker character to auto-detected radix for `base = 0` (`parse.x:34-45`). -/
def markerRadix (c : Char) : Option Nat :=
  if c = 'x' ∨ c = 'X' then some 16
  else if c = 'o' ∨ c = 'O' then some 8
  else if c = 'b' ∨ c = 'B' then some 2
  else none

theorem markerRadix_range (c : Char) (r : Nat) (h : markerRadix c = some r) :
    2 ≤ r ∧ r ≤ 36 := by
  unfold markerRadix at h
  split at h
  · simp at h; subst h; omega
  · split at h
    · simp at h; subst h; omega
    · split at h
      · simp at h; subst h; omega
      · simp at h

/-- `base = 0` pre handling after sign removal (`parse.x:32-48`). -/
def parseAuto (neg : Bool) : List Char → Option (Nat × Bool × List Char)
  | [] => none
  | '0' :: c1 :: r =>
      match markerRadix c1 with
      | some rad => if r.isEmpty then none else some (rad, neg, r)
      | none => some (10, neg, '0' :: c1 :: r)
  | l => some (10, neg, l)

theorem parseAuto_range (neg : Bool) (l : List Char) (radix : Nat) (neg' : Bool)
    (ds : List Char) (h : parseAuto neg l = some (radix, neg', ds)) :
    2 ≤ radix ∧ radix ≤ 36 := by
  unfold parseAuto at h
  split at h
  · simp at h
  · rename_i c1 r
    split at h
    · rename_i rad hr
      split at h
      · simp at h
      · simp at h
        have hpair := markerRadix_range c1 rad hr
        omega
    · simp at h; cases h; omega
  · simp at h; cases h; omega

/-- `parsePrefix`: sign and (for `base = 0`) radix pre handling
    (`parse.x:21-51`).  Returns `none` when no digit characters remain. -/
def parsePrefix (base : Int) (cs : List Char) :
    Option (Nat × Bool × List Char) :=
  match cs with
  | [] => none
  | c0 :: rest =>
      let neg : Bool := c0 = '-'
      let afterSign : List Char :=
        if c0 = '+' ∨ c0 = '-' then rest else cs
      if base = 0 then parseAuto neg afterSign
      else
        match afterSign with
        | [] => none
        | _ => some (base.toNat, neg, afterSign)

theorem toNat_range {b : Int} (h1 : 2 ≤ b) (h2 : b ≤ 36) :
    2 ≤ b.toNat ∧ b.toNat ≤ 36 := by
  have h0 : 0 ≤ b := by omega
  have htn : (b.toNat : Int) = b := Int.toNat_of_nonneg h0
  omega

theorem parsePrefix_range (base : Int) (cs : List Char) (radix : Nat) (neg : Bool)
    (ds : List Char) (hb : base = 0 ∨ 2 ≤ base ∧ base ≤ 36)
    (hp : parsePrefix base cs = some (radix, neg, ds)) :
    2 ≤ radix ∧ radix ≤ 36 := by
  unfold parsePrefix at hp
  split at hp
  · simp at hp
  · rename_i c0 rest
    by_cases hb0 : base = 0
    · simp only [hb0, if_true] at hp
      exact parseAuto_range (c0 = '-') _ radix neg ds hp
    · simp only [hb0, if_false] at hp
      split at hp
      · simp at hp
      · cases hp
        have : 2 ≤ base ∧ base ≤ 36 := by omega
        exact toNat_range this.1 this.2

/-- `parse_integer` core on trimmed input (`parse.x:9-85`), error kind erased. -/
def parseIntegerCore (base : Int) (text : List Char) : Option Int :=
  if base ≠ 0 ∧ (base < 2 ∨ base > 36) then none
  else
    match parsePrefix base text with
    | none => none
    | some (radix, neg, digits) =>
        match parseDigits (radix : Int) 0 digits with
        | none => none
        | some acc => parseIntResult neg acc

/-- Soundness of `parse_integer`: every successful result lies in the signed
    64-bit range. -/
theorem parseIntegerCore_range (base : Int) (text : List Char) (v : Int)
    (h : parseIntegerCore base text = some v) : IMIN ≤ v ∧ v ≤ IMAX := by
  unfold parseIntegerCore at h
  split at h
  · simp at h
  · rename_i hbraw
    have hb : base = 0 ∨ 2 ≤ base ∧ base ≤ 36 := by omega
    split at h
    · simp at h
    · rename_i radix neg digits hp
      split at h
      · simp at h
      · rename_i acc hpd
        have hrad := parsePrefix_range base text radix neg digits hb hp
        have hspec := parseDigits_eq radix hrad.1 hrad.2 digits 0 (by
          show (0 : Nat) ≤ 9223372036854775808; omega)
        rw [show (-(↑(0 : Nat)) : Int) = 0 by decide] at hspec
        rw [hpd] at hspec
        cases hv : digitsValue radix digits with
        | none =>
          simp [hv] at hspec
        | some w =>
          simp only [hv, Nat.zero_mul, Nat.zero_add] at hspec
          by_cases hok : w ≤ M63
          · rw [if_pos hok] at hspec
            have hokL : w ≤ 9223372036854775808 := hok
            have hacc : acc = -(w : Int) := by injection hspec
            have hw : (w : Int) ≤ 9223372036854775808 := Int.ofNat_le.mpr hokL
            have hw0 : (0 : Int) ≤ (w : Int) := Int.ofNat_le.mpr (Nat.zero_le w)
            cases neg with
            | true =>
              simp only [parseIntResult, if_true] at h
              injection h with hv'
              have hvval : v = -(w : Int) := by rw [← hv']; exact hacc
              rw [hvval, IMIN_eq, IMAX_eq]
              omega
            | false =>
              simp only [parseIntResult, if_false] at h
              by_cases hmin : acc = IMIN
              · rw [if_pos hmin] at h; simp at h
              · rw [if_neg hmin] at h
                injection h with hv'
                have hvval : v = (w : Int) := by
                  rw [← hv']
                  rw [show -acc = (w : Int) by rw [hacc]; simp]
                have hwne : (w : Int) ≠ 9223372036854775808 := by
                  intro hM
                  apply hmin
                  rw [hacc, hM]
                  exact IMIN_eq.symm
                rw [hvval, IMIN_eq, IMAX_eq]
                omega
          · rw [if_neg hok] at hspec
            cases hspec

/-- Concrete acceptance/rejection checks for `parse_integer` (signed 64-bit
    bounds, bases, prefixes, invalid digits). -/
theorem parseInteger_examples :
    parseIntegerCore 10 "42".toList = some 42 ∧
    parseIntegerCore 10 "-42".toList = some (-42) ∧
    parseIntegerCore 10 "+0".toList = some 0 ∧
    parseIntegerCore 10 "-9223372036854775808".toList = some IMIN ∧
    parseIntegerCore 10 "9223372036854775807".toList = some IMAX ∧
    parseIntegerCore 10 "9223372036854775808".toList = none ∧
    parseIntegerCore 10 "-9223372036854775809".toList = none ∧
    parseIntegerCore 16 "ff".toList = some 255 ∧
    parseIntegerCore 36 "z".toList = some 35 ∧
    parseIntegerCore 0 "0x1f".toList = some 31 ∧
    parseIntegerCore 0 "-0o17".toList = some (-15) ∧
    parseIntegerCore 0 "0b101".toList = some 5 ∧
    parseIntegerCore 0 "0x".toList = none ∧
    parseIntegerCore 10 "".toList = none ∧
    parseIntegerCore 10 "+".toList = none ∧
    parseIntegerCore 10 "12a".toList = none ∧
    parseIntegerCore 10 "1 2".toList = none ∧
    parseIntegerCore 1 "1".toList = none ∧
    parseIntegerCore 37 "1".toList = none ∧
    parseIntegerCore 16 "0x10".toList = none ∧
    parseIntegerCore 10 "00042".toList = some 42 := by
  decide


/-! ## `stdlib/core/text/format.x` -/

/-- Digit alphabet of `format_integer` (`format.x:14`). -/
def alphabet : List Char := "0123456789abcdefghijklmnopqrstuvwxyz".toList

def alphaChar (d : Nat) : Char := if h : d < 36 then alphabet[d] else '0'

theorem alphaChar_eq (d : Nat) (hd : d < 36) : alphaChar d = alphabet[d]'hd := by
  unfold alphaChar; simp [hd]

theorem digitOf_alphaChar (d : Nat) (hd : d < 36) : digitOf (alphaChar d) = (d : Int) := by
  rw [alphaChar_eq d hd]
  have h : ∀ i : Fin 36, digitOf (alphabet[i.val]'i.isLt) = (i.val : Int) := by decide
  exact h ⟨d, hd⟩

theorem alphaChar_ne (d : Nat) : alphaChar d ≠ '+' ∧ alphaChar d ≠ '-' := by
  by_cases hd : d < 36
  · rw [alphaChar_eq d hd]
    have h : ∀ i : Fin 36, alphabet[i.val]'i.isLt ≠ '+' ∧ alphabet[i.val]'i.isLt ≠ '-' := by decide
    exact h ⟨d, hd⟩
  · have h0 : alphaChar d = '0' := by unfold alphaChar; simp [hd]
    rw [h0]; decide

/-- Most-significant-first base-`b` digits of a natural number. -/
def natDigits (b : Nat) (hb : 2 ≤ b) (n : Nat) : List Nat :=
  if h : n < b then (if n = 0 then [] else [n])
  else natDigits b hb (n / b) ++ [n % b]
termination_by n
decreasing_by
  exact Nat.div_lt_self (by omega) (by omega)

theorem natDigits_low (b : Nat) (hb : 2 ≤ b) (n : Nat) (h : n < b) :
    natDigits b hb n = if n = 0 then [] else [n] := by
  rw [natDigits]
  simp [h]

theorem natDigits_high (b : Nat) (hb : 2 ≤ b) (n : Nat) (h : ¬ n < b) :
    natDigits b hb n = natDigits b hb (n / b) ++ [n % b] := by
  rw [natDigits]
  simp [h]

theorem natDigits_zero (b : Nat) (hb : 2 ≤ b) : natDigits b hb 0 = [] := by
  rw [natDigits]
  have h : (0 : Nat) < b := by omega
  simp [h]

theorem natDigits_digit_lt (b : Nat) (hb : 2 ≤ b) (n : Nat) :
    ∀ d ∈ natDigits b hb n, d < b := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    by_cases h : n < b
    · rw [natDigits_low b hb n h]
      split
      · simp
      · intro d hd; simp at hd; omega
    · rw [natDigits_high b hb n h]
      intro d hd
      simp only [List.mem_append, List.mem_singleton] at hd
      rcases hd with hd | rfl
      · exact ih (n / b) (Nat.div_lt_self (by omega) (by omega)) d hd
      · exact Nat.mod_lt n (by omega)

/-- Value of a most-significant-first digit list in base `b`. -/
def valDigitsNat (b : Nat) : List Nat → Nat
  | [] => 0
  | d :: ds => d * b ^ ds.length + valDigitsNat b ds

theorem valDigitsNat_append_single (b : Nat) (xs : List Nat) (d : Nat) :
    valDigitsNat b (xs ++ [d]) = valDigitsNat b xs * b + d := by
  induction xs with
  | nil => simp [valDigitsNat]
  | cons x xs ih =>
    simp only [List.cons_append, valDigitsNat, List.length_append, List.length_cons,
      List.length_nil] at ih ⊢
    rw [ih, Nat.pow_succ, ← Nat.mul_assoc x (b ^ xs.length) b, Nat.add_mul]
    omega

theorem natDigits_val (b : Nat) (hb : 2 ≤ b) (n : Nat) :
    valDigitsNat b (natDigits b hb n) = n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
    by_cases h : n < b
    · rw [natDigits_low b hb n h]
      split
      · rename_i hn0; subst hn0; simp [valDigitsNat]
      · simp [valDigitsNat]
    · rw [natDigits_high b hb n h, valDigitsNat_append_single]
      rw [ih (n / b) (Nat.div_lt_self (by omega) (by omega))]
      rw [Nat.mul_comm (n / b) b]
      exact Nat.div_add_mod n b

/-- Digit-collection loop of `format_integer` (`format.x:18-26`),
    least-significant digit first, with truncating `/` and `%`. -/
def fmtLoop (b : Int) : Nat → Int → List Nat
  | 0, _ => []
  | k + 1, v =>
      if v = 0 then []
      else
        let rem := Int.tmod v b
        let digit := if rem < 0 then -rem else rem
        digit.toNat :: fmtLoop b k (Int.tdiv v b)

theorem fmtLoop_eq_fuel (b : Nat) (hb : 2 ≤ b) :
    ∀ (fuel : Nat) (v : Int), v.natAbs ≤ fuel →
      fmtLoop (b : Int) fuel v = (natDigits b hb v.natAbs).reverse := by
  intro fuel
  induction fuel with
  | zero =>
    intro v hv
    have hv0 : v = 0 := by
      rcases Int.natAbs_eq v with h' | h'
      · omega
      · omega
    subst hv0
    simp [fmtLoop, natDigits_zero]
  | succ k ih =>
    intro v hv
    by_cases hv0 : v = 0
    · subst hv0
      simp [fmtLoop, natDigits_zero]
    · have hpos : 0 < v.natAbs := Int.natAbs_pos.mpr hv0
      simp only [fmtLoop]
      rw [if_neg hv0]
      have htdiv : (Int.tdiv v (b : Int)).natAbs = v.natAbs / b := by
        rw [Int.natAbs_tdiv]
        rfl
      have htmod : (Int.tmod v (b : Int)).natAbs = v.natAbs % b := by
        rw [Int.natAbs_tmod]
        rfl
      have hdigit : (if Int.tmod v (b : Int) < 0 then -Int.tmod v (b : Int)
          else Int.tmod v (b : Int)).toNat = v.natAbs % b := by
        by_cases hr : Int.tmod v (b : Int) < 0
        · rw [if_pos hr]
          have h : (-Int.tmod v (b : Int)).natAbs = v.natAbs % b := by
            rw [Int.natAbs_neg]; exact htmod
          have hnonneg : (0 : Int) ≤ -Int.tmod v (b : Int) := by omega
          -- toNat of nonnegative equals natAbs
          have htn := Int.toNat_of_nonneg hnonneg
          omega
        · rw [if_neg hr]
          have hnonneg : (0 : Int) ≤ Int.tmod v (b : Int) := by omega
          have htn := Int.toNat_of_nonneg hnonneg
          have h2 : ((-Int.tmod v (b : Int))) = -(Int.tmod v (b:Int)) := rfl
          rw [show ((Int.tmod v (b : Int)).toNat : Nat) = (Int.tmod v (b : Int)).natAbs from by
            omega]
          exact htmod
      rw [hdigit]
      have hlt : (Int.tdiv v (b : Int)).natAbs ≤ k := by
        rw [htdiv]
        have : v.natAbs / b < v.natAbs := Nat.div_lt_self hpos (by omega)
        omega
      rw [ih (Int.tdiv v (b : Int)) hlt]
      rw [htdiv]
      by_cases hnb : v.natAbs < b
      · have hdiv0 : v.natAbs / b = 0 := Nat.div_eq_of_lt hnb
        have hmod : v.natAbs % b = v.natAbs := Nat.mod_eq_of_lt hnb
        rw [natDigits_low b hb v.natAbs hnb]
        have hne : v.natAbs ≠ 0 := by omega
        simp only [if_neg hne, List.reverse_cons, List.reverse_nil, List.nil_append]
        rw [hdiv0, hmod, natDigits_zero]
        simp
      · have hrev : (natDigits b hb v.natAbs).reverse =
            v.natAbs % b :: (natDigits b hb (v.natAbs / b)).reverse := by
          rw [natDigits_high b hb v.natAbs hnb, List.reverse_append]
          simp
        rw [hrev]

/-- `format_integer` model (`format.x:7-37`), on `List Char`. -/
def formatInteger (v : Int) (b : Nat) (hb : 2 ≤ b) : List Char :=
  if v = 0 then ['0']
  else
    let digits := fmtLoop (b : Int) v.natAbs v
    let sign := if v < 0 then ['-'] else []
    sign ++ (digits.reverse.map alphaChar)

theorem formatInteger_zero (b : Nat) (hb : 2 ≤ b) :
    formatInteger 0 b hb = ['0'] := by simp [formatInteger]

theorem formatInteger_neg (v : Int) (b : Nat) (hb : 2 ≤ b) (hv : v < 0) :
    (formatInteger v b hb).head? = some '-' := by
  unfold formatInteger
  have hne : v ≠ 0 := by omega
  simp [hne, hv]

/-- `digitsValue` of a mapped valid digit list equals its natural value. -/
theorem digitsValue_map_alpha (b : Nat) (hb : 2 ≤ b) (hb36 : b ≤ 36) (ds : List Nat)
    (hds : ∀ d ∈ ds, d < b) :
    digitsValue b (ds.map alphaChar) = some (valDigitsNat b ds) := by
  induction ds with
  | nil => simp [digitsValue, valDigitsNat]
  | cons d ds ih =>
    have hdlt : d < 36 := by
      have := hds d (by simp); omega
    have hd : digitOf (alphaChar d) = (d : Int) := digitOf_alphaChar d hdlt
    have hdcond : 0 ≤ digitOf (alphaChar d) ∧ digitOf (alphaChar d) < (b : Int) := by
      rw [hd]
      have h1 : (0 : Int) ≤ (d : Int) := Int.ofNat_le.mpr (Nat.zero_le d)
      have h2 : (d : Int) < (b : Int) := Int.ofNat_le.mpr (hds d (by simp))
      exact ⟨h1, h2⟩
    have ih' := ih (fun x hx => hds x (by simp [hx]))
    have htoNat : (digitOf (alphaChar d)).toNat = d := by rw [hd]; simp
    simp only [List.map_cons, digitsValue, hdcond, ↓reduceIte, ih', List.length_map]
    rw [htoNat]
    rfl

theorem parsePrefix_neg_digits (b : Nat) (hb : 2 ≤ b) (ds : List Char) (hne : ds ≠ []) :
    parsePrefix (b : Int) ('-' :: ds) = some (b, true, ds) := by
  unfold parsePrefix
  have hbne : (b : Int) ≠ 0 := by omega
  have hbto : (b : Int).toNat = b := by
    have h0 : (0 : Int) ≤ (b : Int) := by omega
    have htn : (((b : Int).toNat : Nat) : Int) = (b : Int) := Int.toNat_of_nonneg h0
    exact_mod_cast htn
  simp only [parsePrefix]
  rw [if_neg hbne]
  simp [hbto, hne]

theorem parsePrefix_pos_digits (b : Nat) (hb : 2 ≤ b) (c : Char) (ds : List Char)
    (hc1 : c ≠ '+') (hc2 : c ≠ '-') :
    parsePrefix (b : Int) (c :: ds) = some (b, false, c :: ds) := by
  unfold parsePrefix
  have hbne : (b : Int) ≠ 0 := by omega
  have hbto : (b : Int).toNat = b := by
    have h0 : (0 : Int) ≤ (b : Int) := by omega
    have htn : (((b : Int).toNat : Nat) : Int) = (b : Int) := Int.toNat_of_nonneg h0
    exact_mod_cast htn
  simp only [parsePrefix]
  rw [if_neg hbne]
  simp [hbto, hc1, hc2]

theorem natAbs_le_of_bounds {v : Int} (h1 : IMIN ≤ v) (h2 : v ≤ IMAX) :
    v.natAbs ≤ M63 := by
  have hM : ((M63 : Nat) : Int) = 9223372036854775808 := rfl
  rcases Int.natAbs_eq v with h' | h'
  · rw [h'] at h2
    rw [IMAX_eq] at h2
    have : (v.natAbs : Int) ≤ 9223372036854775808 := by omega
    rw [← hM] at this
    exact Int.ofNat_le.mp this
  · rw [h'] at h1
    rw [IMIN_eq] at h1
    have : (v.natAbs : Int) ≤ 9223372036854775808 := by omega
    rw [← hM] at this
    exact Int.ofNat_le.mp this

theorem neg_eq_natAbs {v : Int} (hv : v < 0) : v = -(v.natAbs : Int) := by
  rcases Int.natAbs_eq v with h' | h'
  · have hz : v.natAbs = 0 := by
      have : (0 : Int) ≤ v := by rw [h']; exact Int.ofNat_le.mpr (Nat.zero_le _)
      omega
    rw [h', hz]; rfl
  · exact h'

theorem pos_eq_natAbs {v : Int} (hv : 0 ≤ v) : v = (v.natAbs : Int) := by
  rcases Int.natAbs_eq v with h' | h'
  · exact h'
  · have hz : v.natAbs = 0 := by
      have : v ≤ 0 := by rw [h']; omega
      omega
    rw [h', hz]; rfl

/-- Round-trip contract: `parse_integer` recovers every formatted signed
    64-bit integer for every base 2..36. -/
theorem parse_format_roundtrip (v : Int) (hv1 : IMIN ≤ v) (hv2 : v ≤ IMAX)
    (b : Nat) (hb : 2 ≤ b) (hb36 : b ≤ 36) :
    parseIntegerCore (b : Int) (formatInteger v b hb) = some v := by
  have hnotbad : ¬ ((b : Int) ≠ 0 ∧ ((b : Int) < 2 ∨ (b : Int) > 36)) := by omega
  have hbne : (b : Int) ≠ 0 := by omega
  have hbto : (b : Int).toNat = b := by
    have h0 : (0 : Int) ≤ (b : Int) := by omega
    have htn : (((b : Int).toNat : Nat) : Int) = (b : Int) := Int.toNat_of_nonneg h0
    exact_mod_cast htn
  have hzeroInt : (-(↑(0 : Nat)) : Int) = 0 := by decide
  -- `digitsValue` for the formatted digits
  have hdvAll : ∀ (n : Nat), 0 < n → n ≤ M63 →
      digitsValue b ((natDigits b hb n).map alphaChar) = some n := by
    intro n hn hle
    rw [digitsValue_map_alpha b hb hb36 _ (natDigits_digit_lt b hb n), natDigits_val]
  by_cases hv0 : v = 0
  · subst hv0
    rw [formatInteger_zero]
    unfold parseIntegerCore
    rw [if_neg hnotbad]
    have hne : (['0'] : List Char) ≠ [] := by simp
    have hnp : parsePrefix (b : Int) ['0'] = some (b, false, ['0']) := by
      have := parsePrefix_pos_digits b hb '0' [] (by decide) (by decide)
      simpa using this
    rw [hnp]
    dsimp only
    have hspec := parseDigits_eq b hb hb36 ['0'] 0 (by
      show (0 : Nat) ≤ 9223372036854775808; omega)
    have hdv : digitsValue b ['0'] = some 0 := by
      have h0 : digitOf '0' = 0 := by decide
      have hb0 : 0 < b := by omega
      simp [digitsValue, h0, hb0]
    rw [hzeroInt] at hspec
    rw [hdv] at hspec
    dsimp only at hspec
    rw [hspec]
    simp [parseIntResult, IMIN]
  · unfold formatInteger
    rw [if_neg hv0]
    have hpos : 0 < v.natAbs := Int.natAbs_pos.mpr hv0
    have hnd : ∀ d ∈ natDigits b hb v.natAbs, d < b := natDigits_digit_lt b hb v.natAbs
    have hdv : digitsValue b ((natDigits b hb v.natAbs).map alphaChar) =
        some v.natAbs := hdvAll v.natAbs hpos (natAbs_le_of_bounds hv1 hv2)
    have hchars : (if v < 0 then ['-'] else []) ++
          (fmtLoop (b : Int) v.natAbs v).reverse.map alphaChar =
        (if v < 0 then ['-'] else []) ++ (natDigits b hb v.natAbs).map alphaChar := by
      rw [fmtLoop_eq_fuel b hb v.natAbs v (Nat.le_refl _)]
      simp
    have hmap_ne : (natDigits b hb v.natAbs).map alphaChar ≠ [] := by
      have : natDigits b hb v.natAbs ≠ [] := by
        intro hem
        have hv := natDigits_val b hb v.natAbs
        rw [hem] at hv
        simp [valDigitsNat] at hv
        omega
      simpa using this
    rw [hchars]
    unfold parseIntegerCore
    rw [if_neg hnotbad]
    by_cases hvneg : v < 0
    · have hnp := parsePrefix_neg_digits b hb
        ((natDigits b hb v.natAbs).map alphaChar) hmap_ne
      have hnp' : parsePrefix (b : Int)
          ((if v < 0 then ['-'] else []) ++ (natDigits b hb v.natAbs).map alphaChar) =
          some (b, true, (natDigits b hb v.natAbs).map alphaChar) := by
        rw [if_pos hvneg]; exact hnp
      rw [hnp']
      dsimp only
      have hspec := parseDigits_eq b hb hb36
        ((natDigits b hb v.natAbs).map alphaChar) 0 (by
          show (0 : Nat) ≤ 9223372036854775808; omega)
      rw [hzeroInt] at hspec
      simp only [Nat.zero_mul, Nat.zero_add] at hspec
      rw [hdv] at hspec
      dsimp only at hspec
      have hle : v.natAbs ≤ M63 := natAbs_le_of_bounds hv1 hv2
      rw [if_pos hle] at hspec
      rw [hspec]
      dsimp only
      have hvval : v = -(v.natAbs : Int) := neg_eq_natAbs hvneg
      simp only [parseIntResult, if_true]
      rw [← hvval]
    · cases hlist : (natDigits b hb v.natAbs).map alphaChar with
      | nil => exact absurd hlist hmap_ne
      | cons c rest =>
        have hc1 : c ≠ '+' := by
          have hmem : c ∈ (natDigits b hb v.natAbs).map alphaChar := by
            rw [hlist]; simp
          rw [List.mem_map] at hmem
          obtain ⟨d, _, rfl⟩ := hmem
          exact (alphaChar_ne d).1
        have hc2 : c ≠ '-' := by
          have hmem : c ∈ (natDigits b hb v.natAbs).map alphaChar := by
            rw [hlist]; simp
          rw [List.mem_map] at hmem
          obtain ⟨d, _, rfl⟩ := hmem
          exact (alphaChar_ne d).2
        have hnp := parsePrefix_pos_digits b hb c rest hc1 hc2
        rw [if_neg hvneg]
        simp only [List.nil_append]
        rw [hnp]
        dsimp only
        have hspec := parseDigits_eq b hb hb36 (c :: rest) 0 (by
          show (0 : Nat) ≤ 9223372036854775808; omega)
        rw [hzeroInt] at hspec
        simp only [Nat.zero_mul, Nat.zero_add] at hspec
        have hdv' : digitsValue b (c :: rest) = some v.natAbs := by
          have h := hdv
          rw [hlist] at h
          exact h
        rw [hdv'] at hspec
        dsimp only at hspec
        have hle : v.natAbs ≤ M63 := natAbs_le_of_bounds hv1 hv2
        rw [if_pos hle] at hspec
        rw [hspec]
        dsimp only
        simp only [parseIntResult, if_false]
        have hvval : v = (v.natAbs : Int) := pos_eq_natAbs (by omega)
        have hneIMIN : (-(v.natAbs : Int)) ≠ IMIN := by
          intro he
          rw [IMIN_eq] at he
          have hn : (v.natAbs : Int) = 9223372036854775808 := by omega
          have hvle : v ≤ 9223372036854775807 := by
            rw [IMAX_eq] at hv2; omega
          omega
        rw [if_neg hneIMIN]
        simp only [Int.neg_neg]
        exact congrArg some hvval.symm

/-- `format_boolean` (`format.x:58-63`). -/
def formatBoolean (v : Bool) : List Char := if v then "true".toList else "false".toList

theorem formatBoolean_true : formatBoolean true = "true".toList := rfl
theorem formatBoolean_false : formatBoolean false = "false".toList := rfl

/-- `strings_pad_left` model (`strings.x:168-190`). -/
def padLeft (text : List Char) (width : Nat) (pad : List Char) : List Char :=
  if width ≤ text.length then text
  else
    let missing := width - text.length
    let padLen := pad.length
    let full := missing / padLen
    let rest := missing % padLen
    (List.replicate full pad).flatten ++ pad.take rest ++ text

theorem flatten_replicate_length (k : Nat) (pad : List Char) :
    ((List.replicate k pad).flatten).length = k * pad.length := by
  induction k with
  | zero => simp
  | succ k ih =>
    rw [List.replicate_succ, List.flatten_cons, List.length_append, ih, Nat.succ_mul]
    omega

theorem padLeft_length (text : List Char) (width : Nat) (pad : List Char)
    (hpad : 0 < pad.length) :
    (padLeft text width pad).length = max width text.length := by
  unfold padLeft
  by_cases h : width ≤ text.length
  · rw [if_pos h]
    exact (Nat.max_eq_right h).symm
  · rw [if_neg h]
    dsimp only
    have hlt : text.length < width := by omega
    have hlen1 := flatten_replicate_length ((width - text.length) / pad.length) pad
    have hrestlen : (pad.take ((width - text.length) % pad.length)).length =
        (width - text.length) % pad.length := by
      rw [List.length_take]
      have hlt2 : (width - text.length) % pad.length < pad.length := Nat.mod_lt _ hpad
      rw [Nat.min_eq_left (Nat.le_of_lt hlt2)]
    simp only [List.length_append, hlen1, hrestlen]
    have hdm : pad.length * ((width - text.length) / pad.length) +
        (width - text.length) % pad.length = width - text.length :=
      Nat.div_add_mod _ _
    have hcomm : ((width - text.length) / pad.length) * pad.length =
        pad.length * ((width - text.length) / pad.length) := Nat.mul_comm _ _
    have hmax : max width text.length = width := Nat.max_eq_left (by omega)
    rw [hmax]
    omega

/-- `format_padded_integer` (`format.x:53-55`): length never shrinks and reaches
    `width` when padding is needed. -/
def formatPaddedInteger (v : Int) (width : Nat) (pad : List Char) (b : Nat) (hb : 2 ≤ b)
    (hpad : 0 < pad.length) : List Char :=
  padLeft (formatInteger v b hb) width pad

theorem formatPaddedInteger_length (v : Int) (width : Nat) (pad : List Char)
    (b : Nat) (hb : 2 ≤ b) (hpad : 0 < pad.length) :
    (formatPaddedInteger v width pad b hb hpad).length =
      max width (formatInteger v b hb).length :=
  padLeft_length _ _ _ hpad


/-! ## parse.x: boolean, character, and float grammar -/

def parseBooleanModel (text : List Char) : Option Bool :=
  if text = "true".toList then some true
  else if text = "false".toList then some false
  else none

theorem parseBooleanModel_eq_true (text : List Char) :
    parseBooleanModel text = some true ↔ text = "true".toList := by
  unfold parseBooleanModel
  by_cases h1 : text = "true".toList
  · rw [if_pos h1, h1]
    simp
  · by_cases h2 : text = "false".toList
    · rw [if_neg h1, if_pos h2, h2]
      simp
    · rw [if_neg h1, if_neg h2]
      simp
      exact h1

theorem parseBooleanModel_eq_false (text : List Char) :
    parseBooleanModel text = some false ↔ text = "false".toList := by
  unfold parseBooleanModel
  by_cases h1 : text = "true".toList
  · rw [if_pos h1, h1]
    simp
  · by_cases h2 : text = "false".toList
    · rw [if_neg h1, if_pos h2, h2]
      simp
    · rw [if_neg h1, if_neg h2]
      simp
      exact h2

theorem parseBooleanModel_none_iff (text : List Char) :
    parseBooleanModel text = none ↔
      text ≠ "true".toList ∧ text ≠ "false".toList := by
  unfold parseBooleanModel
  by_cases h1 : text = "true".toList
  · rw [if_pos h1, h1]
    simp
  · by_cases h2 : text = "false".toList
    · rw [if_neg h1, if_pos h2, h2]
      simp
    · rw [if_neg h1, if_neg h2]
      simp
      exact ⟨h1, h2⟩

theorem parseBooleanModel_cases :
    parseBooleanModel "TRUE".toList = none ∧
    parseBooleanModel "True".toList = none ∧
    parseBooleanModel " true".toList = none ∧
    parseBooleanModel "true ".toList = none ∧
    parseBooleanModel "1".toList = none := by decide

def parseCharacterModel (text : List Char) : Option Char :=
  match text with
  | [c] => some c
  | _ => none

theorem parseCharacterModel_spec (text : List Char) (c : Char) :
    parseCharacterModel text = some c ↔ text = [c] := by
  cases text with
  | nil => simp [parseCharacterModel]
  | cons a rest =>
    cases rest with
    | nil => simp [parseCharacterModel]
    | cons b rest2 => simp [parseCharacterModel]

theorem parseCharacterModel_length (text : List Char) (c : Char)
    (h : parseCharacterModel text = some c) : text.length = 1 := by
  have hspec := (parseCharacterModel_spec text c).mp h
  rw [hspec]
  rfl

theorem parseCharacterModel_examples :
    parseCharacterModel "x".toList = some 'x' ∧
    parseCharacterModel "".toList = none ∧
    parseCharacterModel "xy".toList = none ∧
    parseCharacterModel "\n".toList = some '\n' := by decide

def isDecDigit (c : Char) : Bool :=
  48 ≤ c.toNat && c.toNat ≤ 57

def dropDigits : List Char → List Char
  | [] => []
  | c :: rest => if isDecDigit c then dropDigits rest else c :: rest

theorem dropDigits_eq_nil_of_allDigits (cs : List Char)
    (h : ∀ c ∈ cs, isDecDigit c = true) : dropDigits cs = [] := by
  induction cs with
  | nil => rfl
  | cons c rest ih =>
    have hc : isDecDigit c = true := h c (by simp)
    have hr : ∀ d ∈ rest, isDecDigit d = true := by
      intro d hd
      exact h d (by simp [hd])
    simp [dropDigits, hc, ih hr]

def allDigits : List Char → Bool
  | [] => true
  | c :: rest => isDecDigit c && allDigits rest

def expTailOk : List Char → Bool
  | [] => true
  | c :: rest =>
      if c = 'e' ∨ c = 'E' then
        match rest with
        | '+' :: r => r ≠ [] && allDigits r
        | '-' :: r => r ≠ [] && allDigits r
        | r => r ≠ [] && allDigits r
      else false

def mantExpOk (cs : List Char) : Bool :=
  let rest := dropDigits cs
  if rest = cs then
    match cs with
    | '.' :: r =>
        let r2 := dropDigits r
        r2 ≠ r && expTailOk r2
    | _ => false
  else
    match rest with
    | [] => true
    | '.' :: r => expTailOk (dropDigits r)
    | _ => expTailOk rest

def floatSyntax : List Char → Bool
  | '-' :: rest => mantExpOk rest
  | '+' :: rest => mantExpOk rest
  | cs => mantExpOk cs

theorem floatSyntax_sign_minus (cs : List Char) :
    floatSyntax ('-' :: cs) = mantExpOk cs := rfl

theorem floatSyntax_sign_plus (cs : List Char) :
    floatSyntax ('+' :: cs) = mantExpOk cs := rfl

theorem floatSyntax_rejects_leading_space (cs : List Char) :
    floatSyntax (' ' :: cs) = false := by
  simp [floatSyntax, mantExpOk, dropDigits, isDecDigit, expTailOk]

theorem floatSyntax_rejects_double_sign (cs : List Char) :
    floatSyntax ('-' :: '+' :: cs) = false ∧
    floatSyntax ('+' :: '-' :: cs) = false ∧
    floatSyntax ('-' :: '-' :: cs) = false := by
  simp [floatSyntax, mantExpOk, dropDigits, isDecDigit, expTailOk]

theorem floatSyntax_accepts :
    floatSyntax "1".toList = true ∧
    floatSyntax "1234567890".toList = true ∧
    floatSyntax "-1.5".toList = true ∧
    floatSyntax "+.5".toList = true ∧
    floatSyntax "1.".toList = true ∧
    floatSyntax "-0".toList = true ∧
    floatSyntax "1e10".toList = true ∧
    floatSyntax "1E-3".toList = true ∧
    floatSyntax "-.5e+2".toList = true ∧
    floatSyntax "0.0".toList = true ∧
    floatSyntax "1.e2".toList = true ∧
    floatSyntax "12.34e0".toList = true := by decide

theorem floatSyntax_rejects :
    floatSyntax "".toList = false ∧
    floatSyntax ".".toList = false ∧
    floatSyntax "-".toList = false ∧
    floatSyntax "+".toList = false ∧
    floatSyntax "1e".toList = false ∧
    floatSyntax "1e+".toList = false ∧
    floatSyntax "e1".toList = false ∧
    floatSyntax "0x1p2".toList = false ∧
    floatSyntax "1_0".toList = false ∧
    floatSyntax " 1".toList = false ∧
    floatSyntax "1 ".toList = false ∧
    floatSyntax "nan".toList = false ∧
    floatSyntax "inf".toList = false ∧
    floatSyntax "1.2.3".toList = false ∧
    floatSyntax "1e2.5".toList = false ∧
    floatSyntax "--1".toList = false ∧
    floatSyntax "+-1".toList = false ∧
    floatSyntax ".e1".toList = false := by decide

inductive FloatOutcome where
  | ok (value : Float)
  | outOfRange
  | invalid
  deriving DecidableEq

def parseFloatDispatch (status : Int) (value : Float) : FloatOutcome :=
  if status == 0 then .ok value
  else if status == 2 then .outOfRange
  else .invalid

theorem parseFloatDispatch_zero (value : Float) :
    parseFloatDispatch 0 value = .ok value := by
  unfold parseFloatDispatch
  rfl

theorem parseFloatDispatch_two (value : Float) :
    parseFloatDispatch 2 value = .outOfRange := by
  unfold parseFloatDispatch
  rfl

theorem parseFloatDispatch_other (status : Int) (value : Float)
    (h0 : status ≠ 0) (h2 : status ≠ 2) :
    parseFloatDispatch status value = .invalid := by
  unfold parseFloatDispatch
  rw [if_neg (by simpa using h0), if_neg (by simpa using h2)]

/-! ## fmtx.x / fmt2x.x: padding, debug escaping, debug builders -/

inductive Aln where
  | left
  | right
  | center
  | unknown
  deriving DecidableEq

def fmtxRepeatChar (fill : Char) (count : Int) : List Char :=
  if count ≤ 0 then [] else List.replicate count.toNat fill

theorem fmtxRepeatChar_length (fill : Char) (count : Int) (h : 0 < count) :
    (fmtxRepeatChar fill count).length = count.toNat := by
  unfold fmtxRepeatChar
  rw [if_neg (by omega)]
  simp

theorem fmtxRepeatChar_nonpos (fill : Char) (count : Int) (h : count ≤ 0) :
    fmtxRepeatChar fill count = [] := by
  unfold fmtxRepeatChar
  rw [if_pos h]

def padString (text : List Char) (width : Nat) (align : Aln) (fill : Char) : List Char :=
  if width ≤ text.length then text
  else
    let padCount := width - text.length
    let pad := List.replicate padCount fill
    match align with
    | .left => text ++ pad
    | .unknown => text ++ pad
    | .right => pad ++ text
    | .center =>
        let left := padCount / 2
        List.replicate left fill ++ text ++ List.replicate (padCount - left) fill

theorem padString_noop {text : List Char} {width : Nat} {align : Aln} {fill : Char}
    (h : width ≤ text.length) :
    padString text width align fill = text := by
  unfold padString
  rw [if_pos h]

theorem padString_length (text : List Char) (width : Nat) (align : Aln) (fill : Char) :
    (padString text width align fill).length = max width text.length := by
  unfold padString
  by_cases h : width ≤ text.length
  · rw [if_pos h, Nat.max_eq_right h]
  · rw [if_neg h]
    have hlt : text.length < width := Nat.lt_of_not_ge h
    have hle : width - text.length ≤ width := Nat.sub_le width text.length
    cases align with
    | left =>
        simp only [List.length_append, List.length_replicate]
        have hsum : text.length + (width - text.length) = width := by omega
        rw [hsum, Nat.max_eq_left (Nat.le_of_lt hlt)]
    | unknown =>
        simp only [List.length_append, List.length_replicate]
        have hsum : text.length + (width - text.length) = width := by omega
        rw [hsum, Nat.max_eq_left (Nat.le_of_lt hlt)]
    | right =>
        simp only [List.length_append, List.length_replicate]
        have hsum : (width - text.length) + text.length = width := by omega
        rw [hsum, Nat.max_eq_left (Nat.le_of_lt hlt)]
    | center =>
        simp only [List.length_append, List.length_replicate]
        have hdiv : (width - text.length) / 2 ≤ width - text.length :=
          Nat.div_le_self _ _
        have hsum : (width - text.length) / 2 + text.length +
            (width - text.length - (width - text.length) / 2) = width := by omega
        rw [hsum, Nat.max_eq_left (Nat.le_of_lt hlt)]

theorem padString_left_eq {text : List Char} {width : Nat} {fill : Char}
    (h : text.length < width) :
    padString text width .left fill =
      text ++ List.replicate (width - text.length) fill := by
  unfold padString
  rw [if_neg (by omega)]

theorem padString_right_eq {text : List Char} {width : Nat} {fill : Char}
    (h : text.length < width) :
    padString text width .right fill =
      List.replicate (width - text.length) fill ++ text := by
  unfold padString
  rw [if_neg (by omega)]

theorem padString_examples :
    padString "ab".toList 4 .right '0' = "00ab".toList ∧
    padString "ab".toList 4 .left '0' = "ab00".toList ∧
    padString "ab".toList 5 .center '.' = ".ab..".toList ∧
    padString "abcd".toList 3 .center '.' = "abcd".toList ∧
    padString "".toList 3 .left '.' = "...".toList := by decide

def padIntegral (negative : Bool) (signPlus : Bool) (pre digits : List Char)
    (fill : Char) (zeroPad : Bool) (width : Nat) (align : Aln) : List Char :=
  let sign : List Char := if negative then ['-'] else if signPlus then ['+'] else []
  let body := sign ++ pre ++ digits
  if zeroPad then
    sign ++ pre ++ List.replicate (width - body.length) '0' ++ digits
  else if width ≤ body.length then
    body
  else
    let padCount := width - body.length
    match align with
    | .left => body ++ List.replicate padCount fill
    | .unknown => body ++ List.replicate padCount fill
    | .right => List.replicate padCount fill ++ body
    | .center =>
        let left := padCount / 2
        if fill = '0' then
          sign ++ pre ++ List.replicate left fill ++ digits ++
            List.replicate (padCount - left) fill
        else
          List.replicate left fill ++ body ++ List.replicate (padCount - left) fill

theorem add_sub_add_max (a c w : Nat) :
    a + (w - (a + c)) + c = max w (a + c) := by
  by_cases h : w ≤ a + c
  · have hmax : max w (a + c) = a + c := Nat.max_eq_right h
    rw [hmax, Nat.sub_eq_zero_of_le h]
    omega
  · have hlt : a + c < w := Nat.lt_of_not_ge h
    have hmax : max w (a + c) = w := Nat.max_eq_left (Nat.le_of_lt hlt)
    rw [hmax]
    have hsub : w - (a + c) + (a + c) = w := Nat.sub_add_cancel (Nat.le_of_lt hlt)
    omega

theorem one_pad_length (p d w : Nat) :
    p + (w - (p + d + 1) + d) + 1 = max w (p + d + 1) := by
  by_cases h : w ≤ p + d + 1
  · rw [Nat.max_eq_right h, Nat.sub_eq_zero_of_le h]
    omega
  · have hlt : p + d + 1 < w := Nat.lt_of_not_ge h
    rw [Nat.max_eq_left (Nat.le_of_lt hlt)]
    have hsub := Nat.sub_add_cancel (Nat.le_of_lt hlt)
    omega

theorem padIntegral_zero_pad_length (negative : Bool) (signPlus : Bool)
    (pre digits : List Char) (fill : Char) (width : Nat) (align : Aln) :
    (padIntegral negative signPlus pre digits fill true width align).length =
      max width (pre.length + digits.length +
        (if negative then 1 else if signPlus then 1 else 0)) := by
  unfold padIntegral
  by_cases hneg : negative
  · by_cases hplus : signPlus
    · simp [hneg, hplus]
      exact one_pad_length pre.length digits.length width
    · simp [hneg, hplus]
      exact one_pad_length pre.length digits.length width
  · by_cases hplus : signPlus
    · simp [hneg, hplus]
      exact one_pad_length pre.length digits.length width
    · simp [hneg, hplus]
      rw [← Nat.add_assoc]
      exact add_sub_add_max pre.length digits.length width

theorem padIntegral_sign_precedence (signPlus : Bool) (pre digits : List Char)
    (fill : Char) (zeroPad : Bool) (width : Nat) (align : Aln) :
    padIntegral true signPlus pre digits fill zeroPad width align =
      padIntegral true false pre digits fill zeroPad width align := by
  unfold padIntegral
  simp

theorem padIntegral_zero_pad_examples :
    padIntegral false true [] "42".toList ' ' true 8 .right = "+0000042".toList ∧
    padIntegral true true [] "42".toList ' ' true 8 .right = "-0000042".toList ∧
    padIntegral true false [] "42".toList ' ' true 2 .left = "-42".toList ∧
    padIntegral false false [] "42".toList '.' true 5 .right = "00042".toList ∧
    padIntegral false true "0x".toList "ff".toList '0' false 10 .center = "+0x00ff000".toList ∧
    padIntegral false true [] "42".toList '.' false 8 .center = "..+42...".toList := by decide

/-! ### debug text escaping -/

def hexDig (d : Nat) : Char :=
  if h : d < alphabet.length then alphabet[d] else '?'

theorem alphabet_printable_all :
    alphabet.all (fun c => 32 ≤ c.toNat) = true := by decide

theorem alphabet_getElem_printable (d : Nat) (h : d < alphabet.length) :
    32 ≤ (alphabet[d]).toNat := by
  have hmem : alphabet[d] ∈ alphabet := List.getElem_mem h
  exact of_decide_eq_true (List.all_eq_true.mp alphabet_printable_all _ hmem)

theorem hexDig_printable (d : Nat) : 32 ≤ (hexDig d).toNat := by
  unfold hexDig
  by_cases h : d < alphabet.length
  · rw [dif_pos h]
    exact alphabet_getElem_printable d h
  · rw [dif_neg h]
    decide

def escapeChar (c : Char) : List Char :=
  if c = '"' then ['\\', '"']
  else if c = '\\' then ['\\', '\\']
  else if c = '\n' then ['\\', 'n']
  else if c = '\r' then ['\\', 'r']
  else if c = '\t' then ['\\', 't']
  else if c.toNat < 32 then
    if c.toNat < 16 then
      ['\\', 'u', '{', hexDig c.toNat, '}']
    else
      ['\\', 'u', '{', hexDig (c.toNat / 16), hexDig (c.toNat % 16), '}']
  else [c]

theorem escapeChar_printable (c : Char) :
    ∀ d ∈ escapeChar c, 32 ≤ d.toNat := by
  intro d hd
  by_cases h1 : c = '"'
  · simp [escapeChar, h1] at hd
    rcases hd with rfl | rfl <;> decide
  · by_cases h2 : c = '\\'
    · simp [escapeChar, h1, h2] at hd
      rcases hd with rfl | rfl <;> decide
    · by_cases h3 : c = '\n'
      · simp [escapeChar, h1, h2, h3] at hd
        rcases hd with rfl | rfl <;> decide
      · by_cases h4 : c = '\r'
        · simp [escapeChar, h1, h2, h3, h4] at hd
          rcases hd with rfl | rfl <;> decide
        · by_cases h5 : c = '\t'
          · simp [escapeChar, h1, h2, h3, h4, h5] at hd
            rcases hd with rfl | rfl <;> decide
          · by_cases h6 : c.toNat < 32
            · by_cases h7 : c.toNat < 16
              · simp [escapeChar, h1, h2, h3, h4, h5, h6, h7] at hd
                rcases hd with rfl | rfl | rfl | rfl | rfl <;>
                  first | decide | exact hexDig_printable _
              · simp [escapeChar, h1, h2, h3, h4, h5, h6, h7] at hd
                rcases hd with rfl | rfl | rfl | rfl | rfl | rfl <;>
                  first | decide | exact hexDig_printable _
            · simp [escapeChar, h1, h2, h3, h4, h5, h6] at hd
              rw [hd]
              omega

def debugText (cs : List Char) : List Char :=
  '"' :: ((cs.flatMap escapeChar) ++ ['"'])

theorem debugText_length (cs : List Char) :
    (debugText cs).length = (cs.flatMap escapeChar).length + 2 := by
  simp [debugText]

theorem debugText_head (cs : List Char) : (debugText cs).head? = some '"' := by
  simp [debugText]

theorem debugText_last (cs : List Char) : (debugText cs).getLast? = some '"' := by
  refine List.getLast?_eq_some_iff.mpr ⟨'"' :: cs.flatMap escapeChar, ?_⟩
  simp [debugText]

theorem debugText_printable (cs : List Char) (d : Char) (hd : d ∈ debugText cs) :
    32 ≤ d.toNat := by
  unfold debugText at hd
  simp only [List.mem_cons, List.mem_append, List.mem_flatMap,
    List.mem_nil_iff, or_false] at hd
  rcases hd with rfl | ⟨c, _, hc⟩ | rfl
  · decide
  · exact escapeChar_printable c d hc
  · decide

theorem debugText_examples :
    debugText "a".toList = "\"a\"".toList ∧
    debugText "a\"b".toList = "\"a\\\"b\"".toList ∧
    debugText "a\\b".toList = "\"a\\\\b\"".toList ∧
    debugText "line\nbreak".toList = "\"line\\nbreak\"".toList ∧
    debugText "tab\there".toList = "\"tab\\there\"".toList ∧
    debugText [Char.ofNat 1] = "\"\\u{1}\"".toList ∧
    debugText [Char.ofNat 31] = "\"\\u{1f}\"".toList := by decide

/-! ### debug builders and join -/

def joinComma : List (List Char) → List Char
  | [] => []
  | [x] => x
  | x :: xs => x ++ ", ".toList ++ joinComma xs

def debugList (items : List (List Char)) : List Char :=
  "[".toList ++ joinComma items ++ "]".toList

def debugListNE (items : List (List Char)) : List Char :=
  if items = [] then "[..]".toList
  else "[".toList ++ joinComma items ++ ", ..]".toList

def debugSet (items : List (List Char)) : List Char :=
  "{".toList ++ joinComma items ++ "}".toList

def debugSetNE (items : List (List Char)) : List Char :=
  if items = [] then "{..}".toList
  else "{".toList ++ joinComma items ++ ", ..}".toList

def debugTuple (fields : List (List Char)) : List Char :=
  match fields with
  | [x] => "(".toList ++ x ++ ",)".toList
  | _ => "(".toList ++ joinComma fields ++ ")".toList

def debugTupleNE (fields : List (List Char)) : List Char :=
  if fields = [] then "(..)".toList
  else "(".toList ++ joinComma fields ++ ", ..)".toList

def debugStruct (name : List Char) (fields : List (List Char)) : List Char :=
  name ++ " { ".toList ++ joinComma fields ++ " }".toList

def debugStructNE (name : List Char) (fields : List (List Char)) : List Char :=
  if fields = [] then name ++ " { .. }".toList
  else name ++ " { ".toList ++ joinComma fields ++ ", .. }".toList

def debugMapPairs : List (List Char) → List (List Char) → List (List Char)
  | k :: ks, v :: vs => (k ++ ": ".toList ++ v) :: debugMapPairs ks vs
  | _, _ => []

def debugMap (keys values : List (List Char)) : List Char :=
  "{".toList ++ joinComma (debugMapPairs keys values) ++ "}".toList

theorem debugList_empty : debugList [] = "[]".toList := by decide

theorem debugList_nonempty (x : List Char) (xs : List (List Char)) :
    debugList (x :: xs) =
      "[".toList ++ x ++ (if xs = [] then [] else ", ".toList ++ joinComma xs) ++ "]".toList := by
  cases xs <;> simp [debugList, joinComma]

theorem debugListNE_empty : debugListNE [] = "[..]".toList := by decide

theorem debugListNE_nonempty (items : List (List Char)) (h : items ≠ []) :
    debugListNE items = "[".toList ++ joinComma items ++ ", ..]".toList := by
  unfold debugListNE
  rw [if_neg h]

theorem debugSetNE_empty : debugSetNE [] = "{..}".toList := by decide

theorem debugSetNE_nonempty (items : List (List Char)) (h : items ≠ []) :
    debugSetNE items = "{".toList ++ joinComma items ++ ", ..}".toList := by
  unfold debugSetNE
  rw [if_neg h]

theorem debugTuple_single (x : List Char) :
    debugTuple [x] = "(".toList ++ x ++ ",)".toList := by
  simp [debugTuple]

theorem debugTuple_pair (x y : List Char) :
    debugTuple [x, y] = "(".toList ++ x ++ ", ".toList ++ y ++ ")".toList := by
  simp [debugTuple, joinComma]

theorem debugStructNE_empty (name : List Char) :
    debugStructNE name [] = name ++ " { .. }".toList := by
  simp [debugStructNE]

theorem debugStructNE_nonempty (name : List Char) (fields : List (List Char))
    (h : fields ≠ []) :
    debugStructNE name fields =
      name ++ " { ".toList ++ joinComma fields ++ ", .. }".toList := by
  unfold debugStructNE
  rw [if_neg h]

theorem debugMap_examples :
    debugMap ["a".toList] ["1".toList] = "{a: 1}".toList ∧
    debugMap ["a".toList, "b".toList] ["1".toList, "2".toList] = "{a: 1, b: 2}".toList ∧
    debugMap ["a".toList] [] = "{}".toList ∧
    debugMap [] [] = "{}".toList := by decide

theorem debugBuilder_examples :
    debugList ["1".toList, "2".toList] = "[1, 2]".toList ∧
    debugList [] = "[]".toList ∧
    debugListNE [] = "[..]".toList ∧
    debugListNE ["1".toList, "2".toList] = "[1, 2, ..]".toList ∧
    debugSet ["a".toList] = "{a}".toList ∧
    debugSetNE [] = "{..}".toList ∧
    debugSetNE ["a".toList, "b".toList] = "{a, b, ..}".toList ∧
    debugTuple ["1".toList] = "(1,)".toList ∧
    debugTuple ["1".toList, "2".toList] = "(1, 2)".toList ∧
    debugTupleNE [] = "(..)".toList ∧
    debugTupleNE ["1".toList] = "(1, ..)".toList ∧
    debugStruct "Point".toList ["x: 1".toList, "y: 2".toList] =
      "Point { x: 1, y: 2 }".toList ∧
    debugStructNE "Point".toList [] = "Point { .. }".toList ∧
    debugStructNE "Point".toList ["x: 1".toList] = "Point { x: 1, .. }".toList := by decide

/-! ### fmt2x.x helpers -/

structure FmtOptions where
  width : Int
  precision : Int
  align : Aln
  fill : Char
  alternate : Bool
  signPlus : Bool
  signMinus : Bool
  zeroPad : Bool

def fmtxOptionsNew : FmtOptions :=
  { width := 0, precision := -1, align := .left, fill := ' ',
    alternate := false, signPlus := false, signMinus := false, zeroPad := false }

theorem fmtxOptions_width (o : FmtOptions) (v : Int) :
    ({ o with width := v } : FmtOptions).width = v := rfl

theorem fmtxOptions_get_width_new : fmtxOptionsNew.width = 0 := rfl

def fmtxOptionsSignString (o : FmtOptions) : List Char :=
  if o.signPlus then "+".toList
  else if o.signMinus then "-".toList
  else "".toList

theorem fmtxOptionsSignString_new : fmtxOptionsSignString fmtxOptionsNew = [] := by
  decide

theorem fmtxOptionsSignString_plus (o : FmtOptions) (h : o.signPlus = true) :
    fmtxOptionsSignString o = "+".toList := by
  unfold fmtxOptionsSignString
  rw [if_pos h]

inductive Sign where
  | minus
  | plus

def fmt2xSignMinus : Sign := .minus
def fmt2xSignPlus : Sign := .plus

theorem fmt2xSignMinus_eq : fmt2xSignMinus = Sign.minus := rfl
theorem fmt2xSignPlus_eq : fmt2xSignPlus = Sign.plus := rfl

structure NumBuffer where
  digits : List Char

def fmt2xNumBufferNew : NumBuffer := { digits := [] }

theorem fmt2xNumBufferNew_digits : fmt2xNumBufferNew.digits = [] := rfl

theorem fmt2xNumBuffer_as_str (b : NumBuffer) :
    b.digits = b.digits := rfl

def fmt2xFromFn (action : Int → List Char) : Int → List Char := action

theorem fmt2xFromFn_apply (f : Int → List Char) (state : Int) :
    fmt2xFromFn f state = f state := rfl


/-! ## cdecimal.x: rounding modes, coefficient rounding, quantize model -/

inductive RoundMode where
  | halfEven
  | halfUp
  | down
  | up
  | ceiling
  | floor
  deriving DecidableEq

def roundIncr (mode : RoundMode) (negative sticky : Bool) (q r div : Nat) : Bool :=
  let nz : Bool := decide (r ≠ 0) || sticky
  let twice : Nat := 2 * r
  match mode with
  | .down => false
  | .up => nz
  | .ceiling => nz && !negative
  | .floor => nz && negative
  | .halfUp => decide (div < twice) || (decide (twice = div) && nz)
  | .halfEven =>
      decide (div < twice) ||
        (decide (twice = div) && (sticky || decide (q % 2 = 1)))

theorem roundIncr_down_false (negative sticky : Bool) (q r div : Nat) :
    roundIncr .down negative sticky q r div = false := rfl

theorem roundIncr_up_iff (negative sticky : Bool) (q r div : Nat) :
    roundIncr .up negative sticky q r div = true ↔ r ≠ 0 ∨ sticky = true := by
  simp [roundIncr]

theorem roundIncr_ceiling_iff (negative sticky : Bool) (q r div : Nat) :
    roundIncr .ceiling negative sticky q r div = true ↔
      (r ≠ 0 ∨ sticky = true) ∧ negative = false := by
  simp [roundIncr]

theorem roundIncr_floor_iff (negative sticky : Bool) (q r div : Nat) :
    roundIncr .floor negative sticky q r div = true ↔
      (r ≠ 0 ∨ sticky = true) ∧ negative = true := by
  simp [roundIncr]

theorem roundIncr_exact_false (mode : RoundMode) (negative sticky : Bool)
    (q r div : Nat) (hdiv : 0 < div) (hr : r = 0) (hs : sticky = false) :
    roundIncr mode negative sticky q r div = false := by
  have hne : (0 : Nat) ≠ div := by omega
  cases mode <;> simp [roundIncr, hr, hs, hne]

theorem roundIncr_halfEven_imp_halfUp (negative sticky : Bool)
    (q r div : Nat) (hdiv : 0 < div)
    (h : roundIncr .halfEven negative sticky q r div = true) :
    roundIncr .halfUp negative sticky q r div = true := by
  unfold roundIncr at h ⊢
  simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq] at h ⊢
  rcases h with hlt | ⟨heq, hrest⟩
  · left; exact hlt
  · right; constructor
    · exact heq
    · rcases hrest with hs | hodd
      · exact Or.inr hs
      · left
        omega

theorem roundIncr_halfEven_mono (negative : Bool) {q r1 r2 div : Nat}
    (hr : r1 ≤ r2)
    (hinc : roundIncr .halfEven negative false q r1 div = true) :
    roundIncr .halfEven negative false q r2 div = true := by
  unfold roundIncr at hinc ⊢
  simp only [Bool.or_eq_true, Bool.and_eq_true, decide_eq_true_eq,
    Bool.false_eq_true, or_false] at hinc ⊢
  rcases hinc with hlt | ⟨heq, hodd⟩
  · left; omega
  · by_cases hlt : div < 2 * r2
    · left; exact hlt
    · right; constructor <;> omega

theorem roundIncr_ceiling_floor_exclusive (negative sticky : Bool)
    (q r div : Nat) :
    ¬ (roundIncr .ceiling negative sticky q r div = true ∧
       roundIncr .floor negative sticky q r div = true) := by
  unfold roundIncr
  cases negative <;> simp

def roundCoeff (mode : RoundMode) (negative sticky : Bool)
    (coef div : Nat) : Nat :=
  let q := coef / div
  let r := coef % div
  if roundIncr mode negative sticky q r div then q + 1 else q

theorem roundCoeff_down (negative sticky : Bool) (coef div : Nat) :
    roundCoeff .down negative sticky coef div = coef / div := by
  unfold roundCoeff
  simp [roundIncr]

theorem roundCoeff_ge_div (mode : RoundMode) (negative sticky : Bool)
    (coef div : Nat) :
    coef / div ≤ roundCoeff mode negative sticky coef div := by
  unfold roundCoeff
  dsimp only
  split <;> omega

theorem roundCoeff_le_div_succ (mode : RoundMode) (negative sticky : Bool)
    (coef div : Nat) :
    roundCoeff mode negative sticky coef div ≤ coef / div + 1 := by
  unfold roundCoeff
  dsimp only
  split <;> omega

theorem roundCoeff_exact (mode : RoundMode) (negative sticky : Bool)
    (coef div : Nat) (hdiv : 0 < div) (hr : coef % div = 0)
    (hs : sticky = false) :
    roundCoeff mode negative sticky coef div = coef / div := by
  unfold roundCoeff
  have hfalse : roundIncr mode negative sticky (coef / div) (coef % div) div = false := by
    rw [hr, hs]
    exact roundIncr_exact_false mode negative false (coef / div) 0 div hdiv rfl rfl
  simp [hfalse]

theorem mod_le_mod_of_div_eq {a b d : Nat} (h : a ≤ b)
    (hq : a / d = b / d) : a % d ≤ b % d := by
  have ha := Nat.div_add_mod a d
  have hb := Nat.div_add_mod b d
  rw [hq] at ha
  omega

theorem roundCoeff_halfEven_mono (negative : Bool) {a b div : Nat}
    (hdiv : 0 < div) (h : a ≤ b) :
    roundCoeff .halfEven negative false a div ≤
      roundCoeff .halfEven negative false b div := by
  unfold roundCoeff
  dsimp only
  by_cases hq : a / div = b / div
  · have hr : a % div ≤ b % div := mod_le_mod_of_div_eq h hq
    by_cases hinc : roundIncr .halfEven negative false (a / div) (a % div) div = true
    · have hincb : roundIncr .halfEven negative false (b / div) (b % div) div = true := by
        rw [← hq]
        exact roundIncr_halfEven_mono negative hr hinc
      rw [if_pos hinc, if_pos hincb]
      omega
    · rw [if_neg hinc]
      by_cases hincb : roundIncr .halfEven negative false (b / div) (b % div) div = true
      · rw [if_pos hincb]
        omega
      · rw [if_neg hincb]
        omega
  · have hdivle : a / div ≤ b / div := Nat.div_le_div_right h
    have hlt : a / div + 1 ≤ b / div := by omega
    by_cases hinc : roundIncr .halfEven negative false (a / div) (a % div) div = true
    · rw [if_pos hinc]
      split <;> omega
    · rw [if_neg hinc]
      split <;> omega

theorem roundCoeff_examples :
    roundCoeff .halfEven false false 25 10 = 2 ∧
    roundCoeff .halfEven false false 35 10 = 4 ∧
    roundCoeff .halfUp false false 25 10 = 3 ∧
    roundCoeff .down false false 29 10 = 2 ∧
    roundCoeff .up false false 21 10 = 3 ∧
    roundCoeff .ceiling true false 21 10 = 2 ∧
    roundCoeff .floor true false 21 10 = 3 ∧
    roundCoeff .halfEven false false 249 10 = 25 ∧
    roundCoeff .halfEven false false 250 10 = 25 ∧
    roundCoeff .halfEven false false 251 10 = 25 := by decide

def decDigits (n : Nat) : Nat :=
  if n = 0 then 1 else (natDigits 10 (by decide) n).length

def cdecEtiny (precision : Nat) (emin : Int) : Int :=
  emin - ((precision : Int) - 1)

inductive QuantResult where
  | ok (coefficient : Nat) (exponent : Int)
  | error
  deriving DecidableEq

def quantizeModel (precision : Nat) (emax emin : Int) (coef : Nat)
    (valExp target : Int) : QuantResult :=
  if target > emax ∨ target < cdecEtiny precision emin then .error
  else if target > valExp then
    let shift := (target - valExp).toNat
    let rounded := roundCoeff .halfEven false false coef (10 ^ shift)
    if decDigits rounded ≤ precision then .ok rounded target else .error
  else
    let scaled := coef * 10 ^ (valExp - target).toNat
    if decDigits scaled ≤ precision then .ok scaled target else .error

theorem quantizeModel_error_of_range (precision : Nat) (emax emin : Int)
    (coef : Nat) (valExp target : Int)
    (h : target > emax ∨ target < cdecEtiny precision emin) :
    quantizeModel precision emax emin coef valExp target = .error := by
  unfold quantizeModel
  rw [if_pos h]

theorem quantizeModel_ok_exponent (precision : Nat) (emax emin : Int)
    (coef : Nat) (valExp target : Int) (c : Nat) (e : Int)
    (h : quantizeModel precision emax emin coef valExp target = .ok c e) :
    e = target := by
  unfold quantizeModel at h
  by_cases hr : target > emax ∨ target < cdecEtiny precision emin
  · simp [hr] at h
  · simp only [hr, if_false] at h
    by_cases hs : target > valExp
    · simp only [hs, if_true] at h
      split at h <;> simp_all
    · simp only [hs, if_false] at h
      split at h <;> simp_all

theorem quantizeModel_shift_nonpos_ok (precision : Nat) (emax emin : Int)
    (coef : Nat) (valExp target : Int)
    (hle : target ≤ valExp)
    (hfit : decDigits (coef * 10 ^ (valExp - target).toNat) ≤ precision)
    (hrange : ¬ (target > emax ∨ target < cdecEtiny precision emin)) :
    quantizeModel precision emax emin coef valExp target =
      QuantResult.ok (coef * 10 ^ (valExp - target).toNat) target := by
  unfold quantizeModel
  rw [if_neg hrange]
  have hgt : ¬ target > valExp := by omega
  simp [hgt, hfit]

theorem quantize_scale_value_preserved (coef exp target : Nat) (h : target ≤ exp) :
    (coef * 10 ^ (exp - target)) * 10 ^ target = coef * 10 ^ exp := by
  rw [Nat.mul_assoc, ← Nat.pow_add, Nat.sub_add_cancel h]

theorem quantizeModel_shift_pos_error (precision : Nat) (emax emin : Int)
    (coef : Nat) (valExp target : Int)
    (hgt : valExp < target)
    (hrange : ¬ (target > emax ∨ target < cdecEtiny precision emin))
    (hfit : ¬ decDigits
      (roundCoeff .halfEven false false coef (10 ^ (target - valExp).toNat)) ≤ precision) :
    quantizeModel precision emax emin coef valExp target = .error := by
  unfold quantizeModel
  rw [if_neg hrange]
  have hgt' : target > valExp := hgt
  simp [hgt', hfit]

def cdecimalSpecialWord (word : List Char) : Option Nat :=
  if word = "nan".toList then some 2
  else if word = "snan".toList then some 3
  else if word = "inf".toList then some 1
  else if word = "infinity".toList then some 1
  else none

theorem cdecimalSpecialWord_examples :
    cdecimalSpecialWord "nan".toList = some 2 ∧
    cdecimalSpecialWord "snan".toList = some 3 ∧
    cdecimalSpecialWord "inf".toList = some 1 ∧
    cdecimalSpecialWord "infinity".toList = some 1 ∧
    cdecimalSpecialWord "nanx".toList = none ∧
    cdecimalSpecialWord "infi".toList = none ∧
    cdecimalSpecialWord "".toList = none := by decide

/-! ## random.x: xorshift32 state, range reduction, u63 range -/

def golden : BitVec 32 := BitVec.ofNat 32 2654435769

theorem golden_ne_zero : golden ≠ 0 := by decide

def xsA (x : BitVec 32) : BitVec 32 := x ^^^ (x <<< 13)
def xsAinv (y : BitVec 32) : BitVec 32 := y ^^^ (y <<< 13) ^^^ (y <<< 26)
def xsB (y : BitVec 32) : BitVec 32 := y ^^^ (y >>> 17)
def xsC (z : BitVec 32) : BitVec 32 := z ^^^ (z <<< 5)
def xsCinv (w : BitVec 32) : BitVec 32 :=
  w ^^^ (w <<< 5) ^^^ (w <<< 10) ^^^ (w <<< 15) ^^^ (w <<< 20) ^^^
    (w <<< 25) ^^^ (w <<< 30)

theorem xsAinv_A (x : BitVec 32) : xsAinv (xsA x) = x := by
  unfold xsA xsAinv
  rw [BitVec.shiftLeft_xor_distrib, BitVec.shiftLeft_xor_distrib]
  rw [← BitVec.shiftLeft_add, ← BitVec.shiftLeft_add]
  simp [BitVec.shiftLeft_eq_zero, BitVec.xor_assoc]

theorem xsB_B (x : BitVec 32) : xsB (xsB x) = x := by
  unfold xsB
  rw [BitVec.ushiftRight_xor_distrib]
  rw [← BitVec.shiftRight_add]
  have h0 : (x >>> (17 + 17)) = (0#32 : BitVec 32) := by
    apply BitVec.ushiftRight_eq_zero
    omega
  rw [h0]
  simp [BitVec.xor_assoc]

theorem xsCinv_C (x : BitVec 32) : xsCinv (xsC x) = x := by
  unfold xsC xsCinv
  rw [BitVec.shiftLeft_xor_distrib, BitVec.shiftLeft_xor_distrib,
      BitVec.shiftLeft_xor_distrib, BitVec.shiftLeft_xor_distrib,
      BitVec.shiftLeft_xor_distrib, BitVec.shiftLeft_xor_distrib]
  simp only [← BitVec.shiftLeft_add]
  simp [BitVec.shiftLeft_eq_zero, BitVec.xor_assoc]

def xsStep (x : BitVec 32) : BitVec 32 :=
  xsC (xsB (xsA x))

def xsInv (y : BitVec 32) : BitVec 32 :=
  xsAinv (xsB (xsCinv y))

theorem xsInv_xsStep (x : BitVec 32) : xsInv (xsStep x) = x := by
  unfold xsInv xsStep
  rw [xsCinv_C, xsB_B, xsAinv_A]

theorem xsStep_zero : xsStep 0 = 0 := by
  unfold xsStep xsA xsB xsC
  simp

theorem xsStep_inj : ∀ x y : BitVec 32, xsStep x = xsStep y → x = y := by
  intro x y h
  calc x = xsInv (xsStep x) := (xsInv_xsStep x).symm
    _ = xsInv (xsStep y) := by rw [h]
    _ = y := xsInv_xsStep y

theorem xsStep_zero_iff (x : BitVec 32) : xsStep x = 0 ↔ x = 0 := by
  constructor
  · intro h
    apply xsStep_inj x 0
    rw [h, xsStep_zero]
  · intro h
    rw [h]
    exact xsStep_zero

theorem xsStep_nonzero {x : BitVec 32} (h : x ≠ 0) : xsStep x ≠ 0 := by
  intro hz
  exact h ((xsStep_zero_iff x).mp hz)

def xsPow : Nat → BitVec 32 → BitVec 32
  | 0, x => x
  | n + 1, x => xsStep (xsPow n x)

theorem xsPow_nonzero (s : BitVec 32) (hs : s ≠ 0) (n : Nat) :
    xsPow n s ≠ 0 := by
  induction n with
  | zero => exact hs
  | succ n ih =>
    show xsStep (xsPow n s) ≠ 0
    exact xsStep_nonzero ih

def randomFromSeed (raw : BitVec 32) : BitVec 32 :=
  if raw = 0 then golden else raw

theorem randomFromSeed_zero : randomFromSeed 0 = golden := by
  simp [randomFromSeed]

theorem randomFromSeed_nonzero (raw : BitVec 32) (h : raw ≠ 0) :
    randomFromSeed raw = raw := by
  unfold randomFromSeed
  rw [if_neg h]

theorem randomFromSeed_ne_zero (raw : BitVec 32) : randomFromSeed raw ≠ 0 := by
  unfold randomFromSeed
  by_cases h : raw = 0
  · rw [if_pos h]
    exact golden_ne_zero
  · rw [if_neg h]
    exact h

def nextState (s : BitVec 32) : BitVec 32 :=
  let x := xsStep s
  if x = 0 then golden else x

theorem nextState_eq_xsStep (s : BitVec 32) (hs : s ≠ 0) :
    nextState s = xsStep s := by
  unfold nextState
  have hx : xsStep s ≠ 0 := xsStep_nonzero hs
  rw [if_neg hx]

theorem nextState_ne_zero (s : BitVec 32) (hs : s ≠ 0) :
    nextState s ≠ 0 := by
  rw [nextState_eq_xsStep s hs]
  exact xsStep_nonzero hs

theorem nextState_toNat_bounds (s : BitVec 32) (hs : s ≠ 0) :
    1 ≤ (nextState s).toNat ∧ (nextState s).toNat ≤ 4294967295 := by
  have hne : nextState s ≠ 0 := nextState_ne_zero s hs
  have hlt : (nextState s).toNat < 4294967296 := (nextState s).isLt
  constructor
  · by_cases h0 : (nextState s).toNat = 0
    · exfalso
      apply hne
      apply BitVec.eq_of_toNat_eq
      rw [h0]
      rfl
    · omega
  · omega

def randomLimit (bound : Nat) : Nat :=
  4294967296 - 4294967296 % bound

theorem randomLimit_pos (bound : Nat) (h1 : 1 ≤ bound)
    (h2 : bound ≤ 4294967296) :
    0 < randomLimit bound := by
  unfold randomLimit
  have hlt : 4294967296 % bound < bound := Nat.mod_lt _ (by omega)
  omega

theorem randomLimit_le (bound : Nat) : randomLimit bound ≤ 4294967296 := by
  unfold randomLimit
  exact Nat.sub_le _ _

theorem randomLimit_mod (bound : Nat) (h : 0 < bound) :
    randomLimit bound % bound = 0 := by
  unfold randomLimit
  have hdm := Nat.div_add_mod 4294967296 bound
  have hsub : 4294967296 - 4294967296 % bound =
      bound * (4294967296 / bound) := by omega
  rw [hsub, Nat.mul_comm bound (4294967296 / bound), Nat.mul_mod_left]

theorem nextBelow_accepts_first (bound x : Nat) (hbound : 0 < bound)
    (hdiv : 4294967296 % bound = 0) (hx : x < 4294967296) :
    x < randomLimit bound := by
  unfold randomLimit
  rw [hdiv]
  omega

theorem nextBelow_result_lt (bound x : Nat) (hbound : 0 < bound) :
    x % bound < bound := Nat.mod_lt x hbound

def nextBelowStep (bound x : Nat) : Option Nat :=
  if x < randomLimit bound then some (x % bound) else none

theorem nextBelowStep_ok_lt (bound x y : Nat) (hbound : 0 < bound)
    (h : nextBelowStep bound x = some y) : y < bound := by
  unfold nextBelowStep at h
  by_cases hlt : x < randomLimit bound
  · rw [if_pos hlt] at h
    have hy : y = x % bound := by simpa using h.symm
    rw [hy]
    exact Nat.mod_lt x hbound
  · rw [if_neg hlt] at h
    simp at h

theorem nextBelowStep_accepts_of_divides (bound x : Nat) (hbound : 0 < bound)
    (hdiv : 4294967296 % bound = 0) (hx : x < 4294967296) :
    nextBelowStep bound x = some (x % bound) := by
  unfold nextBelowStep
  rw [if_pos (nextBelow_accepts_first bound x hbound hdiv hx)]

def randomU63Model (high low : Nat) : Nat :=
  (high % 2147483648) * 4294967296 + low

theorem randomU63Model_range (high low : Nat) (hh : high < 4294967296)
    (hl : low < 4294967296) :
    randomU63Model high low ≤ 9223372036854775807 := by
  unfold randomU63Model
  have hmod : high % 2147483648 ≤ 2147483647 := by
    have hlt := Nat.mod_lt high (by decide : 0 < 2147483648)
    omega
  omega

/-! ## math.x: checked and saturating 64-bit arithmetic -/

def mathCheckedAdd (a b : Int) : Option Int :=
  if b > 0 ∧ a > 9223372036854775807 - b then none
  else if b < 0 ∧ a < -9223372036854775808 - b then none
  else some (a + b)

def mathCheckedSub (a b : Int) : Option Int :=
  if b > 0 ∧ a < -9223372036854775808 + b then none
  else if b < 0 ∧ a > 9223372036854775807 + b then none
  else some (a - b)

def mathCheckedNegate (a : Int) : Option Int :=
  if a = -9223372036854775808 then none else some (-a)

theorem mathCheckedAdd_bounds_of_conditions (a b : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807)
    (h1 : ¬ (b > 0 ∧ a > 9223372036854775807 - b))
    (h2 : ¬ (b < 0 ∧ a < -9223372036854775808 - b)) :
    -9223372036854775808 ≤ a + b ∧ a + b ≤ 9223372036854775807 := by
  constructor
  · by_cases hb : b < 0
    · have hnot : ¬ a < -9223372036854775808 - b := by
        intro h
        exact h2 ⟨hb, h⟩
      omega
    · omega
  · by_cases hb : b > 0
    · have hnot : ¬ a > 9223372036854775807 - b := by
        intro h
        exact h1 ⟨hb, h⟩
      omega
    · omega

theorem mathCheckedAdd_spec (a b v : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    mathCheckedAdd a b = some v ↔
      v = a + b ∧ -9223372036854775808 ≤ a + b ∧ a + b ≤ 9223372036854775807 := by
  unfold mathCheckedAdd
  by_cases h1 : b > 0 ∧ a > 9223372036854775807 - b
  · rw [if_pos h1]
    simp
    rcases h1 with ⟨hb, ha⟩
    omega
  · by_cases h2 : b < 0 ∧ a < -9223372036854775808 - b
    · rw [if_neg h1, if_pos h2]
      simp
      rcases h2 with ⟨hb, ha⟩
      omega
    · rw [if_neg h1, if_neg h2]
      simp only [Option.some.injEq]
      have hb := mathCheckedAdd_bounds_of_conditions a b ha1 ha2 hb1 hb2 h1 h2
      constructor
      · intro h
        exact ⟨h.symm, hb.1, hb.2⟩
      · intro h
        exact h.1.symm

theorem mathCheckedAdd_none_iff (a b : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    mathCheckedAdd a b = none ↔
      a + b < -9223372036854775808 ∨ 9223372036854775807 < a + b := by
  unfold mathCheckedAdd
  by_cases h1 : b > 0 ∧ a > 9223372036854775807 - b
  · rw [if_pos h1]
    simp
    rcases h1 with ⟨hb, ha⟩
    omega
  · by_cases h2 : b < 0 ∧ a < -9223372036854775808 - b
    · rw [if_neg h1, if_pos h2]
      simp
      rcases h2 with ⟨hb, ha⟩
      omega
    · rw [if_neg h1, if_neg h2]
      simp
      have hb := mathCheckedAdd_bounds_of_conditions a b ha1 ha2 hb1 hb2 h1 h2
      omega

theorem mathCheckedSub_spec (a b v : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    mathCheckedSub a b = some v ↔
      v = a - b ∧ -9223372036854775808 ≤ a - b ∧ a - b ≤ 9223372036854775807 := by
  unfold mathCheckedSub
  by_cases h1 : b > 0 ∧ a < -9223372036854775808 + b
  · rw [if_pos h1]
    simp
    rcases h1 with ⟨hb, ha⟩
    omega
  · by_cases h2 : b < 0 ∧ a > 9223372036854775807 + b
    · rw [if_neg h1, if_pos h2]
      simp
      rcases h2 with ⟨hb, ha⟩
      omega
    · rw [if_neg h1, if_neg h2]
      simp only [Option.some.injEq]
      have hle : a - b ≤ 9223372036854775807 := by
        by_cases hb : b < 0
        · have hnot : ¬ a > 9223372036854775807 + b := by
            intro h
            exact h2 ⟨hb, h⟩
          omega
        · omega
      have hge : -9223372036854775808 ≤ a - b := by
        by_cases hb : b > 0
        · have hnot : ¬ a < -9223372036854775808 + b := by
            intro h
            exact h1 ⟨hb, h⟩
          omega
        · omega
      constructor
      · intro h
        exact ⟨h.symm, hge, hle⟩
      · intro h
        exact h.1.symm

theorem mathCheckedSub_none_iff (a b : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    mathCheckedSub a b = none ↔
      a - b < -9223372036854775808 ∨ 9223372036854775807 < a - b := by
  unfold mathCheckedSub
  by_cases h1 : b > 0 ∧ a < -9223372036854775808 + b
  · rw [if_pos h1]
    simp
    rcases h1 with ⟨hb, ha⟩
    omega
  · by_cases h2 : b < 0 ∧ a > 9223372036854775807 + b
    · rw [if_neg h1, if_pos h2]
      simp
      rcases h2 with ⟨hb, ha⟩
      omega
    · rw [if_neg h1, if_neg h2]
      simp
      have hle : a - b ≤ 9223372036854775807 := by
        by_cases hb : b < 0
        · have hnot : ¬ a > 9223372036854775807 + b := by
            intro h
            exact h2 ⟨hb, h⟩
          omega
        · omega
      have hge : -9223372036854775808 ≤ a - b := by
        by_cases hb : b > 0
        · have hnot : ¬ a < -9223372036854775808 + b := by
            intro h
            exact h1 ⟨hb, h⟩
          omega
        · omega
      omega

theorem mathCheckedNegate_spec (a v : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807) :
    mathCheckedNegate a = some v ↔
      v = -a ∧ -9223372036854775808 ≤ -a ∧ -a ≤ 9223372036854775807 := by
  unfold mathCheckedNegate
  by_cases h : a = -9223372036854775808
  · rw [if_pos h]
    simp
    subst h
    omega
  · rw [if_neg h]
    simp only [Option.some.injEq]
    constructor
    · intro hv
      subst hv
      constructor
      · omega
      · constructor <;> omega
    · intro hv
      exact hv.1.symm

def mathSaturatingAdd (a b : Int) : Int :=
  match mathCheckedAdd a b with
  | some v => v
  | none => if b > 0 then 9223372036854775807 else -9223372036854775808

def mathSaturatingSub (a b : Int) : Int :=
  match mathCheckedSub a b with
  | some v => v
  | none => if b > 0 then -9223372036854775808 else 9223372036854775807

theorem mathSaturatingAdd_spec (a b : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    mathSaturatingAdd a b =
      if a + b > 9223372036854775807 then 9223372036854775807
      else if a + b < -9223372036854775808 then -9223372036854775808
      else a + b := by
  unfold mathSaturatingAdd
  by_cases hle : a + b ≤ 9223372036854775807
  · by_cases hge : -9223372036854775808 ≤ a + b
    · have hs : mathCheckedAdd a b = some (a + b) :=
        (mathCheckedAdd_spec a b (a + b) ha1 ha2 hb1 hb2).mpr ⟨rfl, hge, hle⟩
      rw [hs]
      have h1 : ¬ (a + b > 9223372036854775807) := by omega
      have h2 : ¬ (a + b < -9223372036854775808) := by omega
      simp [h1, h2]
    · have hlt : a + b < -9223372036854775808 := by omega
      have hnone : mathCheckedAdd a b = none :=
        (mathCheckedAdd_none_iff a b ha1 ha2 hb1 hb2).mpr (Or.inl hlt)
      rw [hnone]
      have hbneg : ¬ b > 0 := by omega
      have hgt : ¬ (a + b > 9223372036854775807) := by omega
      simp [hbneg, hlt, hgt]
  · have hgt : a + b > 9223372036854775807 := by omega
    have hnone : mathCheckedAdd a b = none :=
      (mathCheckedAdd_none_iff a b ha1 ha2 hb1 hb2).mpr (Or.inr hgt)
    rw [hnone]
    have hbpos : b > 0 := by omega
    simp [hbpos, hgt]

theorem mathSaturatingAdd_bounds (a b : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    -9223372036854775808 ≤ mathSaturatingAdd a b ∧
      mathSaturatingAdd a b ≤ 9223372036854775807 := by
  rw [mathSaturatingAdd_spec a b ha1 ha2 hb1 hb2]
  by_cases h1 : a + b > 9223372036854775807
  · simp [h1]
  · by_cases h2 : a + b < -9223372036854775808
    · simp [h1, h2]
    · simp [h1, h2]
      omega

theorem mathSaturatingSub_spec (a b : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    mathSaturatingSub a b =
      if a - b > 9223372036854775807 then 9223372036854775807
      else if a - b < -9223372036854775808 then -9223372036854775808
      else a - b := by
  unfold mathSaturatingSub
  by_cases hle : a - b ≤ 9223372036854775807
  · by_cases hge : -9223372036854775808 ≤ a - b
    · have hs : mathCheckedSub a b = some (a - b) :=
        (mathCheckedSub_spec a b (a - b) ha1 ha2 hb1 hb2).mpr ⟨rfl, hge, hle⟩
      rw [hs]
      have h1 : ¬ (a - b > 9223372036854775807) := by omega
      have h2 : ¬ (a - b < -9223372036854775808) := by omega
      simp [h1, h2]
    · have hlt : a - b < -9223372036854775808 := by omega
      have hnone : mathCheckedSub a b = none :=
        (mathCheckedSub_none_iff a b ha1 ha2 hb1 hb2).mpr (Or.inl hlt)
      rw [hnone]
      have hbpos : b > 0 := by omega
      have hgt : ¬ (a - b > 9223372036854775807) := by omega
      simp [hbpos, hlt, hgt]
  · have hgt : a - b > 9223372036854775807 := by omega
    have hnone : mathCheckedSub a b = none :=
      (mathCheckedSub_none_iff a b ha1 ha2 hb1 hb2).mpr (Or.inr hgt)
    rw [hnone]
    have hbneg : ¬ b > 0 := by omega
    simp [hbneg, hgt]

theorem mathSaturatingSub_bounds (a b : Int)
    (ha1 : -9223372036854775808 ≤ a) (ha2 : a ≤ 9223372036854775807)
    (hb1 : -9223372036854775808 ≤ b) (hb2 : b ≤ 9223372036854775807) :
    -9223372036854775808 ≤ mathSaturatingSub a b ∧
      mathSaturatingSub a b ≤ 9223372036854775807 := by
  rw [mathSaturatingSub_spec a b ha1 ha2 hb1 hb2]
  by_cases h1 : a - b > 9223372036854775807
  · simp [h1]
  · by_cases h2 : a - b < -9223372036854775808
    · simp [h1, h2]
    · simp [h1, h2]
      omega

def mathClampModel (value low high : Int) : Int :=
  if value < low then low else if value > high then high else value

theorem mathClampModel_bounds (v lo hi : Int) (h : lo ≤ hi) :
    lo ≤ mathClampModel v lo hi ∧ mathClampModel v lo hi ≤ hi := by
  unfold mathClampModel
  by_cases h1 : v < lo
  · simp [h1]
    exact h
  · by_cases h2 : v > hi
    · simp [h1, h2]
      exact h
    · simp [h1, h2]
      omega

theorem mathClampModel_id (v lo hi : Int) (h1 : lo ≤ v) (h2 : v ≤ hi) :
    mathClampModel v lo hi = v := by
  unfold mathClampModel
  rw [if_neg (by omega), if_neg (by omega)]

theorem mathClampModel_low (v lo hi : Int) (h : v < lo) :
    mathClampModel v lo hi = lo := by
  unfold mathClampModel
  rw [if_pos h]

theorem mathClampModel_high (v lo hi : Int) (hlo : lo ≤ hi) (h : hi < v) :
    mathClampModel v lo hi = hi := by
  unfold mathClampModel
  rw [if_neg (by omega), if_pos h]

def mathSignumModel (x : Int) : Int :=
  if x > 0 then 1 else if x < 0 then -1 else 0

theorem mathSignumModel_spec (x : Int)
    (hpos : x > 0) : mathSignumModel x = 1 := by
  unfold mathSignumModel
  rw [if_pos hpos]

theorem mathSignumModel_neg (x : Int) (hneg : x < 0) :
    mathSignumModel x = -1 := by
  unfold mathSignumModel
  rw [if_neg (by omega), if_pos hneg]

theorem mathSignumModel_zero : mathSignumModel 0 = 0 := by decide

theorem mathSignumModel_range (x : Int) :
    -1 ≤ mathSignumModel x ∧ mathSignumModel x ≤ 1 := by
  unfold mathSignumModel
  by_cases h1 : x > 0
  · simp [h1]
  · by_cases h2 : x < 0
    · simp [h1, h2]
    · simp [h1, h2]

/-! ## complex.x: Gaussian-integer algebraic model -/

structure CInt where
  re : Int
  im : Int
  deriving DecidableEq

def cZero : CInt := ⟨0, 0⟩
def cOne : CInt := ⟨1, 0⟩

def cAdd (a b : CInt) : CInt := ⟨a.re + b.re, a.im + b.im⟩
def cSub (a b : CInt) : CInt := ⟨a.re - b.re, a.im - b.im⟩
def cMul (a b : CInt) : CInt :=
  ⟨a.re * b.re - a.im * b.im, a.re * b.im + a.im * b.re⟩
def cScale (a : CInt) (k : Int) : CInt := ⟨a.re * k, a.im * k⟩
def cNeg (a : CInt) : CInt := ⟨-a.re, -a.im⟩
def cConj (a : CInt) : CInt := ⟨a.re, -a.im⟩

theorem cAdd_comm (a b : CInt) : cAdd a b = cAdd b a := by
  simp [cAdd, Int.add_comm]

theorem cAdd_assoc (a b c : CInt) :
    cAdd (cAdd a b) c = cAdd a (cAdd b c) := by
  simp [cAdd, Int.add_assoc]

theorem cAdd_zero (a : CInt) : cAdd a cZero = a := by
  simp [cAdd, cZero]

theorem cSub_eq_add_neg (a b : CInt) : cSub a b = cAdd a (cNeg b) := by
  simp [cSub, cAdd, cNeg, Int.sub_eq_add_neg]

theorem cNeg_neg (a : CInt) : cNeg (cNeg a) = a := by
  simp [cNeg]

theorem cConj_conj (a : CInt) : cConj (cConj a) = a := by
  simp [cConj]

theorem cConj_add (a b : CInt) :
    cConj (cAdd a b) = cAdd (cConj a) (cConj b) := by
  simp [cConj, cAdd, Int.neg_add]

theorem cConj_neg (a : CInt) : cConj (cNeg a) = cNeg (cConj a) := by
  simp [cConj, cNeg]

theorem cScale_one (a : CInt) : cScale a 1 = a := by
  simp [cScale]

theorem cMul_zero (a : CInt) : cMul a cZero = cZero := by
  simp [cMul, cZero]

theorem cMul_one (a : CInt) : cMul a cOne = a := by
  simp [cMul, cOne]

theorem cMul_comm (a b : CInt) : cMul a b = cMul b a := by
  simp [cMul, Int.mul_comm, Int.add_comm]

theorem cMul_conj_re (a : CInt) :
    (cMul a (cConj a)).re = a.re * a.re + a.im * a.im := by
  simp [cMul, cConj, Int.sub_eq_add_neg, Int.mul_neg]

theorem cMul_conj_im (a : CInt) : (cMul a (cConj a)).im = 0 := by
  simp only [cMul, cConj]
  rw [Int.mul_neg, Int.mul_comm a.im a.re]
  omega

theorem cMul_add (a b c : CInt) :
    cMul a (cAdd b c) = cAdd (cMul a b) (cMul a c) := by
  simp [cMul, cAdd, Int.mul_add, Int.sub_eq_add_neg]
  constructor <;> omega

/-! ### Additional complex algebra laws -/

theorem cMul_assoc (a b c : CInt) :
    cMul (cMul a b) c = cMul a (cMul b c) := by
  simp [cMul, Int.mul_add, Int.mul_sub, Int.sub_mul, Int.add_mul,
    Int.neg_mul, Int.mul_neg, Int.mul_assoc, Int.mul_comm, Int.mul_left_comm]
  constructor <;> omega

theorem cAdd_mul (a b c : CInt) :
    cMul (cAdd b c) a = cAdd (cMul b a) (cMul c a) := by
  calc
    cMul (cAdd b c) a = cMul a (cAdd b c) := cMul_comm _ _
    _ = cAdd (cMul a b) (cMul a c) := cMul_add a b c
    _ = cAdd (cMul b a) (cMul c a) := by rw [cMul_comm a b, cMul_comm a c]

theorem cConj_mul (a b : CInt) :
    cConj (cMul a b) = cMul (cConj a) (cConj b) := by
  simp [cMul, cConj, Int.neg_mul, Int.mul_neg, Int.neg_add, Int.sub_eq_add_neg]

theorem cMul_neg_left (a b : CInt) :
    cMul (cNeg a) b = cNeg (cMul a b) := by
  simp [cMul, cNeg, Int.neg_mul, Int.neg_add, Int.sub_eq_add_neg]

theorem cMul_neg_right (a b : CInt) :
    cMul a (cNeg b) = cNeg (cMul a b) := by
  rw [cMul_comm, cMul_neg_left, cMul_comm]

theorem cMul_sub (a b c : CInt) :
    cMul a (cSub b c) = cSub (cMul a b) (cMul a c) := by
  rw [cSub_eq_add_neg b c, cSub_eq_add_neg (cMul a b) (cMul a c),
    cMul_add, cMul_neg_right]

theorem cScale_add (a : CInt) (k l : Int) :
    cScale a (k + l) = cAdd (cScale a k) (cScale a l) := by
  simp [cScale, cAdd, Int.mul_add]

theorem cScale_mul (a : CInt) (k l : Int) :
    cScale (cScale a k) l = cScale a (k * l) := by
  simp [cScale, Int.mul_assoc]

theorem cScale_zero (a : CInt) : cScale a 0 = cZero := by
  simp [cScale, cZero]

/-! ### `cdecimal.x`: total quantize branch laws -/

theorem quantizeModel_shift_pos_ok (precision : Nat) (emax emin : Int)
    (coef : Nat) (valExp target : Int)
    (hgt : valExp < target)
    (hrange : ¬ (target > emax ∨ target < cdecEtiny precision emin))
    (hfit : decDigits
      (roundCoeff .halfEven false false coef (10 ^ (target - valExp).toNat)) ≤ precision) :
    quantizeModel precision emax emin coef valExp target =
      QuantResult.ok
        (roundCoeff .halfEven false false coef (10 ^ (target - valExp).toNat))
        target := by
  unfold quantizeModel
  rw [if_neg hrange]
  have hgt' : target > valExp := hgt
  simp [hgt', hfit]

theorem quantizeModel_shift_nonpos_error (precision : Nat) (emax emin : Int)
    (coef : Nat) (valExp target : Int)
    (hle : target ≤ valExp)
    (hrange : ¬ (target > emax ∨ target < cdecEtiny precision emin))
    (hfit : ¬ decDigits
      (coef * 10 ^ (valExp - target).toNat) ≤ precision) :
    quantizeModel precision emax emin coef valExp target = .error := by
  unfold quantizeModel
  rw [if_neg hrange]
  have hgt : ¬ target > valExp := by omega
  simp [hgt, hfit]


namespace XDesign.Stdlib.Formats

/-- CDecimal special classification constants (`cdecimal.x:29-33`). -/
def cdecFinite : Nat := 0
def cdecInfinite : Nat := 1
def cdecQNaN : Nat := 2
def cdecSNaN : Nat := 3

def isNaNSp (sp : Nat) : Bool := decide (sp = 2 ∨ sp = 3)
def isInfSp (sp : Nat) : Bool := decide (sp = 1)
def isFiniteSp (sp : Nat) : Bool := decide (sp = 0)
def isZeroVal (sp coef : Nat) : Bool := sp = 0 && coef = 0

theorem isFiniteSp_iff (sp : Nat) : isFiniteSp sp = true ↔ sp = 0 := by
  simp [isFiniteSp]

theorem isNaNSp_iff (sp : Nat) : isNaNSp sp = true ↔ sp = 2 ∨ sp = 3 := by
  simp [isNaNSp]

theorem cdecimalSpecialWord_nan : cdecimalSpecialWord "nan".toList = some 2 := by decide
theorem cdecimalSpecialWord_snan : cdecimalSpecialWord "snan".toList = some 3 := by decide
theorem cdecimalSpecialWord_inf :
    cdecimalSpecialWord "inf".toList = some 1 ∧
    cdecimalSpecialWord "infinity".toList = some 1 := by decide

theorem cdecimalSpecialWord_unknown (word : List Char)
    (h1 : word ≠ ['n', 'a', 'n']) (h2 : word ≠ ['s', 'n', 'a', 'n'])
    (h3 : word ≠ ['i', 'n', 'f']) (h4 : word ≠ ['i', 'n', 'f', 'i', 'n', 'i', 't', 'y']) :
    cdecimalSpecialWord word = none := by
  have e1 : ("nan".toList : List Char) = ['n', 'a', 'n'] := rfl
  have e2 : ("snan".toList : List Char) = ['s', 'n', 'a', 'n'] := rfl
  have e3 : ("inf".toList : List Char) = ['i', 'n', 'f'] := rfl
  have e4 : ("infinity".toList : List Char) = ['i', 'n', 'f', 'i', 'n', 'i', 't', 'y'] := rfl
  unfold cdecimalSpecialWord
  rw [e1, e2, e3, e4]
  rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3, ite_eq_right h4]

inductive AddSpec where
  | qnan
  | inf (neg : Bool)
  | finite
  deriving DecidableEq

/-- Special-value propagation of `cdecimal_add` (`cdecimal.x:546-566`). -/
def cdecimalAddSpecial (spA : Nat) (negA : Bool) (spB : Nat) (negB : Bool) : AddSpec :=
  if isNaNSp spA || isNaNSp spB then .qnan
  else if isInfSp spA || isInfSp spB then
    if isInfSp spA && isInfSp spB && negA != negB then .qnan
    else if isInfSp spA then .inf negA
    else .inf negB
  else .finite

theorem cdecAddSpecial_nan_left (spB : Nat) (negA negB : Bool) :
    cdecimalAddSpecial 2 negA spB negB = .qnan := by
  unfold cdecimalAddSpecial isNaNSp
  simp

theorem cdecAddSpecial_nan_right (spA : Nat) (negA negB : Bool) :
    cdecimalAddSpecial spA negA 3 negB = .qnan := by
  unfold cdecimalAddSpecial isNaNSp
  rw [ite_eq_left (by simp)]

theorem cdecAddSpecial_inf_same (neg : Bool) :
    cdecimalAddSpecial 1 neg 1 neg = .inf neg := by
  cases neg <;> decide

theorem cdecAddSpecial_inf_opp (neg : Bool) :
    cdecimalAddSpecial 1 neg 1 (!neg) = .qnan := by
  cases neg <;> decide

theorem cdecAddSpecial_inf_left (negA : Bool) (spB : Nat) (negB : Bool)
    (h : isInfSp spB = false) (hn : ¬ (spB = 2 ∨ spB = 3)) :
    cdecimalAddSpecial 1 negA spB negB = .inf negA := by
  unfold cdecimalAddSpecial isNaNSp isInfSp at *
  have hs : (decide (1 = 2 ∨ 1 = 3) || decide (spB = 2 ∨ spB = 3)) = false := by
    simp [hn]
  have hi : (decide (1 = 1) || decide (spB = 1)) = true := by simp
  have hb : (decide (1 = 1) && decide (spB = 1) && negA != negB) = false := by
    simp [h]
  rw [hs, hi, hb]
  simp

/-- Multiplication special dispatch (`cdecimal.x:572-593`): NaN -> NaN,
    inf -> signed inf (inf * zero handled in finite coefficient branch). -/
def cdecimalMulSpecial (spA : Nat) (negA : Bool) (spB : Nat) (negB : Bool) : AddSpec :=
  if isNaNSp spA || isNaNSp spB then .qnan
  else if isInfSp spA || isInfSp spB then .inf (negA != negB)
  else .finite

theorem cdecMulSpecial_nan_left (spB : Nat) (negA negB : Bool) :
    cdecimalMulSpecial 2 negA spB negB = .qnan := by
  unfold cdecimalMulSpecial isNaNSp; simp

theorem cdecMulSpecial_inf_inf (negA negB : Bool) :
    cdecimalMulSpecial 1 negA 1 negB = .inf (negA != negB) := by
  cases negA <;> cases negB <;> decide

/-- Division special dispatch (`cdecimal.x:594-654`). -/
inductive DivSpec where
  | qnan
  | inf (neg : Bool)
  | zero (neg : Bool)
  | finite
  deriving DecidableEq

def cdecimalDivSpecial (spA : Nat) (negA : Bool) (spB : Nat) (negB : Bool) : DivSpec :=
  if isNaNSp spA || isNaNSp spB then .qnan
  else if isInfSp spA then
    if isInfSp spB then .qnan else .inf (negA != negB)
  else if isInfSp spB then .zero (negA != negB)
  else .finite

theorem cdecDivSpecial_nan_left (spB : Nat) (negA negB : Bool) :
    cdecimalDivSpecial 3 negA spB negB = .qnan := by
  unfold cdecimalDivSpecial isNaNSp; simp

theorem cdecDivSpecial_inf_over_inf : cdecimalDivSpecial 1 false 1 true = .qnan := by decide
theorem cdecDivSpecial_inf_over_fin : cdecimalDivSpecial 1 true 0 false = .inf true := by decide
theorem cdecDivSpecial_fin_over_inf : cdecimalDivSpecial 0 false 1 true = .zero true := by decide
theorem cdecDivSpecial_fin_fin : cdecimalDivSpecial 0 false 0 true = .finite := by decide

/-- Negation of a special value: NaN keeps its sign; others flip. -/
def negateSp (sp : Nat) (neg : Bool) : Bool × Nat :=
  ((if sp = 2 || sp = 3 then neg else !neg), sp)

theorem negateSp_inf (neg : Bool) : negateSp 1 neg = (!neg, 1) := by unfold negateSp; rfl
theorem negateSp_qnan (neg : Bool) : negateSp 2 neg = (neg, 2) := by unfold negateSp; simp
theorem negateSp_snan (neg : Bool) : negateSp 3 neg = (neg, 3) := by unfold negateSp; simp

theorem negateSp_invol (sp : Nat) (neg : Bool) :
    negateSp (negateSp sp neg).2 (negateSp sp neg).1 = (neg, sp) := by
  unfold negateSp
  by_cases h : sp = 2 ∨ sp = 3
  · rcases h with rfl | rfl <;> simp
  · have hb : (sp = 2 || sp = 3) = false := by
      have h2 : sp ≠ 2 := fun hx => h (Or.inl hx)
      have h3 : sp ≠ 3 := fun hx => h (Or.inr hx)
      have e2 : decide (sp = 2) = false := decide_eq_false h2
      have e3 : decide (sp = 3) = false := decide_eq_false h3
      simp [e2, e3]
    simp only [hb, Bool.false_eq_true, ↓reduceIte, Bool.not_not]

/-- Compare dispatch (`cdecimal.x:778`): NaN -> 2; infinities order by sign. -/
def cdecimalCompareSpecial (spA : Nat) (negA : Bool) (spB : Nat) (negB : Bool) : Int :=
  if isNaNSp spA || isNaNSp spB then 2
  else if isInfSp spA || isInfSp spB then
    if isInfSp spA && isInfSp spB then
      if negA = negB then 0 else if negA then -1 else 1
    else if isInfSp spA then (if negA then -1 else 1)
    else (if negB then 1 else -1)
  else 0

theorem cmpSpecial_nan : cdecimalCompareSpecial 2 false 0 false = 2 := by decide
theorem cmpSpecial_nan_right : cdecimalCompareSpecial 0 false 3 false = 2 := by decide
theorem cmpSpecial_inf_inf : cdecimalCompareSpecial 1 false 1 true = 1 := by decide
theorem cmpSpecial_inf_same : cdecimalCompareSpecial 1 true 1 true = 0 := by decide
theorem cmpSpecial_inf_fin : cdecimalCompareSpecial 1 false 0 false = 1 := by decide
theorem cmpSpecial_fin_inf : cdecimalCompareSpecial 0 false 1 true = 1 := by decide
theorem cmpSpecial_fin_fin : cdecimalCompareSpecial 0 false 0 true = 0 := by decide

theorem cmpSpecial_antisym (spA spB : Nat) (negA negB : Bool)
    (hA : ¬ (spA = 2 ∨ spA = 3)) (hB : ¬ (spB = 2 ∨ spB = 3)) :
    cdecimalCompareSpecial spA negA spB negB =
      -cdecimalCompareSpecial spB negB spA negA := by
  have hA' : isNaNSp spA = false := by simp [isNaNSp, hA]
  have hB' : isNaNSp spB = false := by simp [isNaNSp, hB]
  unfold cdecimalCompareSpecial
  simp only [hA', hB', Bool.false_or, Bool.false_eq_true, ↓reduceIte]
  by_cases hIA : spA = 1 <;> by_cases hIB : spB = 1
  · subst hIA; subst hIB
    simp only [isInfSp, decide_true, Bool.and_self, Bool.or_true, ↓reduceIte]
    cases negA <;> cases negB <;> decide
  · subst hIA
    have hb : decide (spB = 1) = false := by simp [hIB]
    simp only [isInfSp, hb, decide_true, Bool.and_false, Bool.false_eq_true,
      Bool.or_true, ↓reduceIte, Bool.or_false]
    cases negA <;> cases negB <;> decide
  · subst hIB
    have ha : decide (spA = 1) = false := by simp [hIA]
    simp only [isInfSp, ha, decide_true, Bool.or_true, Bool.and_false,
      Bool.false_eq_true, ↓reduceIte, Bool.or_false]
    cases negA <;> cases negB <;> decide
  · have ha : decide (spA = 1) = false := by simp [hIA]
    have hb : decide (spB = 1) = false := by simp [hIB]
    simp only [isInfSp, ha, hb, Bool.false_or, Bool.false_eq_true, ↓reduceIte]
    decide

end XDesign.Stdlib.Formats
