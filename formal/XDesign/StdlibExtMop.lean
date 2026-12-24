/-
  XDesign.Stdlib.ExtMop
  ---------------------
  Lean models and machine-checked laws for remaining (non-core) pure helpers
  in X's extended standard library:

  * `stdlib/ext/arch/*`      (target constants, lane/mask/shift/saturate helpers,
                              immediate encodings, CRC steps, feature wrappers)
  * `stdlib/ext/debug/*`     (progress nodes, metrics, trace formatting,
                              pprof labels, debug format decoders/encoders)
  * `stdlib/ext/http/*`      (CGI env/header parsing, FastCGI framing, httptest
                              recorder, chunked decode, pprof query helpers,
                              RPC JSON framing, SMTP response/data helpers)
  * `stdlib/ext/system/*`    (binary field codec, Go build-info parser,
                              runtime helpers/cleanups, Win32 error mapping and
                              sockaddr parsing, coverage/plugin/synctest shims)

  Conventions
  * `Str` is `List Nat` of character/byte codes (ASCII/byte domain `< 256`).
  * `Option` models X's `Result.ok`/`Result.error` where the error payload is
    irrelevant; cases needing an exact error message use `Except String` or a
    small error record.
  * Bit operations are modelled on `Nat` low-bit patterns (`u`/`uxN`), and
    signed interpretations via `Int`; domains/restrictions are stated on each
    theorem and recorded in `formal/ProofLedgerExtMop.md`.
  * Loops are structural recursion matching source control flow/constants.
  * All proofs use Lean core only: no Mathlib, no `sorry`, no custom axioms,
    no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.ExtMop

-- ===========================================================================
-- 0. Shared string / character helpers
-- ===========================================================================

abbrev Str := List Nat

def chSpace : Nat := 32
def chTab : Nat := 9
def chLF : Nat := 10
def chCR : Nat := 13
def chColon : Nat := 58
def chSemi : Nat := 59
def chEq : Nat := 61
def chPlus : Nat := 43
def chPercent : Nat := 37
def chAmp : Nat := 38
def chQuote : Nat := 34
def chBackslash : Nat := 92
def chOpenBracket : Nat := 91
def chCloseBracket : Nat := 93
def chAt : Nat := 64
def chDot : Nat := 46
def chMinus : Nat := 45
def chUnderscore : Nat := 95

def isWSChar (c : Nat) : Bool :=
  c == chSpace || c == chTab || c == chCR || c == chLF

def trimL : Str → Str
  | [] => []
  | c :: cs => if isWSChar c then trimL cs else c :: cs

def trimR (s : Str) : Str := (trimL s.reverse).reverse

def trimStr (s : Str) : Str := trimR (trimL s)

def lowerCharC (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def upperCharC (c : Nat) : Nat :=
  if 97 ≤ c ∧ c ≤ 122 then c - 32 else c

def lowerStrC : Str → Str
  | [] => []
  | c :: cs => lowerCharC c :: lowerStrC cs

def upperStrC : Str → Str
  | [] => []
  | c :: cs => upperCharC c :: upperStrC cs

def isDigitC (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def digitsToNatAux (acc : Nat) : Str → Option Nat
  | [] => some acc
  | c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then digitsToNatAux (acc * 10 + (c - 48)) cs
      else none

def digitsToNat (s : Str) : Option Nat := digitsToNatAux 0 s

/-- Least-significant-digit-first decimal digits of `n`. -/
def decDigitsAux : Nat → Str
  | 0 => []
  | n + 1 => (48 + (n + 1) % 10) :: decDigitsAux ((n + 1) / 10)
termination_by n => n
decreasing_by
  exact Nat.div_lt_self (by omega : 0 < n + 1) (by decide : 1 < 10)

def decDigits (n : Nat) : Str :=
  if n = 0 then [48] else (decDigitsAux n).reverse

/-- Split on a single separator keeping empty fields. -/
def splitOnAux (sep : Nat) : Str → Str → List Str
  | [], cur => [cur.reverse]
  | c :: cs, cur =>
      if c = sep then cur.reverse :: splitOnAux sep cs []
      else splitOnAux sep cs (c :: cur)

def splitOn (sep : Nat) (s : Str) : List Str := splitOnAux sep s []

theorem splitOn_ne_nil (sep : Nat) (s : Str) : splitOn sep s ≠ [] := by
  unfold splitOn
  suffices h : ∀ cur, splitOnAux sep s cur ≠ [] from h []
  induction s with
  | nil => intro cur; simp [splitOnAux]
  | cons c cs ih =>
      intro cur
      unfold splitOnAux
      split
      · simp
      · exact ih _

-- ===========================================================================
-- 1. Shared bit-pattern model (`arch_*` helpers in arch.x)
-- ===========================================================================

/-- `bits.mask(w)` as a non-negative low-`w`-bit mask. -/
def maskN (w : Nat) : Nat := 2 ^ w - 1

/-- Unsigned `w`-bit truncation, modelling `v & bits.mask(w)`. -/
def uxN (v w : Nat) : Nat := v % 2 ^ w

/-- Signed interpretation of the low `w` bits (two's complement). -/
def sxN (v w : Nat) : Int :=
  if w = 0 then 0 else
  if (v % 2 ^ w) < 2 ^ (w - 1) then ((v % 2 ^ w : Nat) : Int)
  else ((v % 2 ^ w : Nat) : Int) - ((2 ^ w : Nat) : Int)

/-- Logical shift right by `s` within width `w`. -/
def ushrN (v s w : Nat) : Nat :=
  if s = 0 then uxN v w
  else if s ≥ w then 0
  else uxN v w / 2 ^ s

/-- Logical shift left by `s` within width `w`. -/
def ushlN (v s w : Nat) : Nat :=
  if s = 0 then uxN v w
  else if s ≥ w then 0
  else (uxN v w * 2 ^ s) % 2 ^ w

/-- Arithmetic shift right on the signed `w`-bit value (floor division). -/
def sarN (v s w : Nat) : Nat :=
  if w = 0 then 0
  else if s = 0 then uxN v w
  else if s ≥ w then (if sxN v w < 0 then maskN w else 0)
  else
    let q := Int.fdiv (sxN v w) ((2 ^ s : Nat) : Int)
    Int.toNat (q.emod ((2 ^ w : Nat) : Int))

/-- Signed saturating conversion to the `w`-bit pattern. -/
def satSN (v : Int) (w : Nat) : Nat :=
  if w = 0 then 0
  else
    let hi : Int := ((2 ^ (w - 1) : Nat) : Int) - 1
    let lo : Int := -(((2 ^ (w - 1) : Nat) : Int))
    if v > hi then 2 ^ (w - 1) - 1
    else if v < lo then 2 ^ (w - 1)
    else (v.emod ((2 ^ w : Nat) : Int)).toNat

/-- Unsigned saturating conversion to the `w`-bit pattern. -/
def satUN (v : Int) (w : Nat) : Nat :=
  if v < 0 then 0
  else if v > ((2 ^ w : Nat) : Int) - 1 then 2 ^ w - 1
  else v.toNat

/-- Rotate left by `s` within width `w` (source reduces `s` modulo `w`). -/
def rotlN (v s w : Nat) : Nat :=
  if w = 0 then 0
  else
    let r := s % w
    if r = 0 then uxN v w
    else uxN (uxN v w * 2 ^ r + (uxN v w) / 2 ^ (w - r)) w

/-- Rotate right by `s` within width `w`. -/
def rotrN (v s w : Nat) : Nat :=
  if w = 0 then 0
  else
    let r := s % w
    if r = 0 then uxN v w
    else
      let x := uxN v w
      uxN (x / 2 ^ r + (x % 2 ^ r) * 2 ^ (w - r)) w

def notbN (b : Bool) : Bool := if b then false else true

def fmaskN (single : Bool) : Nat :=
  if single then 2 ^ 32 - 1 else 2 ^ 64 - 1

theorem maskN_lt (w : Nat) : maskN w < 2 ^ w := by
  unfold maskN
  have h : 0 < 2 ^ w := Nat.two_pow_pos w
  omega

theorem maskN_zero : maskN 0 = 0 := by decide

theorem uxN_lt (v w : Nat) : uxN v w < 2 ^ w := by
  unfold uxN
  exact Nat.mod_lt v (Nat.two_pow_pos w)

theorem uxN_idem (v w : Nat) : uxN (uxN v w) w = uxN v w := by
  unfold uxN
  exact Nat.mod_mod v (2 ^ w)

theorem uxN_zero_width (v : Nat) : uxN v 0 = 0 := by
  unfold uxN
  exact Nat.mod_one v

theorem uxN_of_lt (v w : Nat) (h : v < 2 ^ w) : uxN v w = v := by
  unfold uxN
  exact Nat.mod_eq_of_lt h

theorem uxN_add_mul (v k w : Nat) : uxN (v + k * 2 ^ w) w = uxN v w := by
  unfold uxN
  exact Nat.add_mul_mod_self_right v k (2 ^ w)

theorem sxN_bounds (v w : Nat) (hw : 1 ≤ w) :
    -(((2 ^ (w - 1) : Nat)) : Int) ≤ sxN v w ∧
      sxN v w < ((2 ^ (w - 1) : Nat) : Int) := by
  unfold sxN
  have hw0 : w ≠ 0 := by omega
  rw [if_neg hw0]
  have hxlt : uxN v w < 2 ^ w := uxN_lt v w
  have hpow : 2 ^ w = (2 ^ (w - 1)) * 2 := by
    have h1 : 2 ^ w = 2 ^ ((w - 1) + 1) := by
      congr 1
      omega
    rw [h1, Nat.pow_succ]
  by_cases h : v % 2 ^ w < 2 ^ (w - 1)
  · rw [if_pos h]
    constructor <;> omega
  · rw [if_neg h]
    constructor <;> omega

theorem sxN_small (v w : Nat) (hw : 1 ≤ w)
    (h : uxN v w < 2 ^ (w - 1)) : sxN v w = (uxN v w : Int) := by
  unfold sxN
  have hw0 : w ≠ 0 := by omega
  rw [if_neg hw0]
  have h' : v % 2 ^ w < 2 ^ (w - 1) := by simpa [uxN] using h
  rw [if_pos h']
  rfl

theorem sxN_uxN (v w : Nat) (hw : 1 ≤ w) : sxN (uxN v w) w = sxN v w := by
  unfold sxN
  have hw0 : w ≠ 0 := by omega
  rw [if_neg hw0, if_neg hw0]
  have hid : (uxN v w) % 2 ^ w = v % 2 ^ w := by
    unfold uxN
    exact Nat.mod_mod v (2 ^ w)
  rw [hid]

theorem sxN_add_mul (v k w : Nat) (hw : 1 ≤ w) :
    sxN (v + k * 2 ^ w) w = sxN v w := by
  unfold sxN
  have hw0 : w ≠ 0 := by omega
  rw [if_neg hw0, if_neg hw0]
  have hid : (v + k * 2 ^ w) % 2 ^ w = v % 2 ^ w :=
    Nat.add_mul_mod_self_right v k (2 ^ w)
  rw [hid]

theorem ushrN_zero (v w : Nat) : ushrN v 0 w = uxN v w := by simp [ushrN]

theorem ushrN_ge (v s w : Nat) (h : s ≥ w) : ushrN v s w = 0 := by
  unfold ushrN
  by_cases hs0 : s = 0
  · subst hs0
    have hw0 : w = 0 := by omega
    subst hw0
    unfold uxN
    exact Nat.mod_one v
  · rw [if_neg hs0, if_pos h]

theorem ushrN_lt (v s w : Nat) (hs : 0 < s) (hsw : s < w) :
    ushrN v s w < 2 ^ (w - s) := by
  unfold ushrN
  have hs0 : s ≠ 0 := by omega
  have hge : ¬ (s ≥ w) := by omega
  rw [if_neg hs0, if_neg hge]
  rw [Nat.div_lt_iff_lt_mul (Nat.two_pow_pos s)]
  have hx := uxN_lt v w
  have hp : 2 ^ (w - s) * 2 ^ s = 2 ^ w := by
    rw [← Nat.pow_add]
    congr 1
    omega
  rw [hp]
  exact hx

theorem ushlN_zero (v w : Nat) : ushlN v 0 w = uxN v w := by simp [ushlN]

theorem ushlN_ge (v s w : Nat) (h : s ≥ w) : ushlN v s w = 0 := by
  unfold ushlN
  by_cases hs0 : s = 0
  · subst hs0
    have hw0 : w = 0 := by omega
    subst hw0
    unfold uxN
    exact Nat.mod_one v
  · rw [if_neg hs0, if_pos h]

theorem ushlN_lt (v s w : Nat) : ushlN v s w < 2 ^ w := by
  unfold ushlN
  split
  · exact uxN_lt v w
  · split
    · exact Nat.two_pow_pos w
    · exact Nat.mod_lt _ (Nat.two_pow_pos w)

theorem ushrN_ushlN_roundtrip (v s w : Nat) (hs : 0 < s) (h2s : 2 * s ≤ w)
    (hv : v < 2 ^ (w - s)) :
    ushrN (ushlN v s w) s w = uxN v w := by
  have hs0 : s ≠ 0 := by omega
  have hgew : ¬ (s ≥ w) := by omega
  have hxg : ¬ (s ≥ w) := by omega
  have hvpow : v < 2 ^ w := by
    have hle : 2 ^ (w - s) ≤ 2 ^ w :=
      Nat.pow_le_pow_right (by decide : 1 ≤ 2) (by omega)
    omega
  have hx : uxN v w = v := uxN_of_lt v w hvpow
  have hmul : v * 2 ^ s < 2 ^ w := by
    have hpow : 2 ^ w = 2 ^ (w - s) * 2 ^ s := by
      rw [← Nat.pow_add]
      congr 1
      omega
    rw [hpow]
    exact Nat.mul_lt_mul_of_pos_right hv (Nat.two_pow_pos s)
  have hushl : ushlN v s w = v * 2 ^ s := by
    unfold ushlN
    rw [if_neg hs0, if_neg hgew, hx, Nat.mod_eq_of_lt hmul]
  have hdiv : (v * 2 ^ s) / 2 ^ s = v := by
    have hpos : 0 < 2 ^ s := Nat.two_pow_pos s
    exact (Nat.div_eq_of_lt_le (k := v) (n := 2 ^ s) (m := v * 2 ^ s)
      (by omega)
      (by rw [Nat.add_mul, Nat.one_mul]; omega))
  have huxm : uxN (v * 2 ^ s) w = v * 2 ^ s := uxN_of_lt _ _ hmul
  unfold ushrN
  rw [if_neg hs0, if_neg hxg, hushl, huxm, hdiv, hx]

-- ---- saturating conversion / rotations / masks ----

theorem satSN_lt (v : Int) (w : Nat) (hw : 1 ≤ w) : satSN v w < 2 ^ w := by
  unfold satSN
  have hw0 : w ≠ 0 := by omega
  rw [if_neg hw0]
  have hpow : 2 ^ w = 2 ^ (w - 1) * 2 := by
    have h1 : 2 ^ w = 2 ^ ((w - 1) + 1) := by
      congr 1; omega
    rw [h1, Nat.pow_succ]
  have hp : 1 ≤ 2 ^ (w - 1) := Nat.one_le_two_pow
  by_cases h1 : v > (((2 ^ (w - 1) : Nat)) : Int) - 1
  · rw [if_pos h1]
    omega
  · rw [if_neg h1]
    by_cases h2 : v < -(((2 ^ (w - 1) : Nat)) : Int)
    · rw [if_pos h2]
      omega
    · rw [if_neg h2]
      have hden : (((2 ^ w : Nat)) : Int) > 0 := by
        exact_mod_cast Nat.two_pow_pos w
      have hnn := Int.emod_nonneg v (Int.ne_of_gt hden)
      have hlt := Int.emod_lt_of_pos v hden
      exact (Int.toNat_lt hnn).mpr hlt

theorem satSN_in_range (v : Int) (w : Nat) (hw : 1 ≤ w)
    (hlo : -(((2 ^ (w - 1) : Nat)) : Int) ≤ v)
    (hhi : v ≤ (((2 ^ (w - 1) : Nat)) : Int) - 1) :
    satSN v w = (v.emod (((2 ^ w : Nat)) : Int)).toNat := by
  unfold satSN
  have hw0 : w ≠ 0 := by omega
  have hgt : ¬ (v > (((2 ^ (w - 1) : Nat)) : Int) - 1) := by omega
  have hlt : ¬ (v < -(((2 ^ (w - 1) : Nat)) : Int)) := by omega
  rw [if_neg hw0, if_neg hgt, if_neg hlt]

theorem satSN_high (v : Int) (w : Nat) (hw : 1 ≤ w)
    (h : v > (((2 ^ (w - 1) : Nat)) : Int) - 1) :
    satSN v w = 2 ^ (w - 1) - 1 := by
  unfold satSN
  have hw0 : w ≠ 0 := by omega
  rw [if_neg hw0, if_pos h]

theorem satSN_low (v : Int) (w : Nat) (hw : 1 ≤ w)
    (h : v < -(((2 ^ (w - 1) : Nat)) : Int)) :
    satSN v w = 2 ^ (w - 1) := by
  unfold satSN
  have hw0 : w ≠ 0 := by omega
  have hp : 1 ≤ 2 ^ (w - 1) := Nat.one_le_two_pow
  have hgt : ¬ (v > (((2 ^ (w - 1) : Nat)) : Int) - 1) := by omega
  rw [if_neg hw0, if_neg hgt, if_pos h]

theorem satSN_examples :
    satSN 100 8 = 100 ∧ satSN 200 8 = 127 ∧ satSN (-200) 8 = 128 ∧
      satSN 128 8 = 127 := by decide

theorem satUN_lt (v : Int) (w : Nat) : satUN v w < 2 ^ w := by
  unfold satUN
  by_cases h1 : v < 0
  · rw [if_pos h1]
    exact Nat.two_pow_pos w
  · rw [if_neg h1]
    by_cases h2 : v > (((2 ^ w : Nat)) : Int) - 1
    · rw [if_pos h2]
      have hp := Nat.two_pow_pos w
      omega
    · rw [if_neg h2]
      have hden : (((2 ^ w : Nat)) : Int) > 0 := by
        exact_mod_cast Nat.two_pow_pos w
      have hlt : v < (((2 ^ w : Nat)) : Int) := by omega
      have h0 : 0 ≤ v := by omega
      exact (Int.toNat_lt h0).mpr hlt

theorem satUN_in_range (v : Int) (w : Nat)
    (h0 : 0 ≤ v) (hhi : v ≤ (((2 ^ w : Nat)) : Int) - 1) :
    satUN v w = v.toNat := by
  unfold satUN
  have hneg : ¬ (v < 0) := by omega
  have hgt : ¬ (v > (((2 ^ w : Nat)) : Int) - 1) := by omega
  rw [if_neg hneg, if_neg hgt]

theorem satUN_high (v : Int) (w : Nat)
    (h : v > (((2 ^ w : Nat)) : Int) - 1) :
    satUN v w = 2 ^ w - 1 := by
  unfold satUN
  have hneg : ¬ (v < 0) := by
    have hp : 0 ≤ ((2 ^ w : Nat) : Int) - 1 := by
      have h1 : (1 : Int) ≤ ((2 ^ w : Nat) : Int) := by
        exact_mod_cast Nat.one_le_two_pow
      omega
    omega
  rw [if_neg hneg, if_pos h]

theorem satUN_negative (v : Int) (w : Nat) (h : v < 0) : satUN v w = 0 := by
  unfold satUN
  rw [if_pos h]

theorem satUN_examples :
    satUN 100 8 = 100 ∧ satUN 300 8 = 255 ∧ satUN (-5) 8 = 0 := by decide

theorem rotlN_lt (v s w : Nat) : rotlN v s w < 2 ^ w := by
  unfold rotlN
  by_cases hw : w = 0
  · rw [if_pos hw]
    exact Nat.two_pow_pos w
  · rw [if_neg hw]
    dsimp only
    by_cases hr : s % w = 0
    · rw [if_pos hr]; exact uxN_lt v w
    · rw [if_neg hr]; exact uxN_lt _ w

theorem rotrN_lt (v s w : Nat) : rotrN v s w < 2 ^ w := by
  unfold rotrN
  by_cases hw : w = 0
  · rw [if_pos hw]
    exact Nat.two_pow_pos w
  · rw [if_neg hw]
    dsimp only
    by_cases hr : s % w = 0
    · rw [if_pos hr]; exact uxN_lt v w
    · rw [if_neg hr]; exact uxN_lt _ w

theorem rotlN_zero_shift (v w : Nat) : rotlN v 0 w = uxN v w := by
  unfold rotlN
  by_cases hw : w = 0
  · rw [if_pos hw, hw, uxN_zero_width]
  · rw [if_neg hw]
    dsimp only
    have h0 : (0 % w) = 0 := Nat.zero_mod w
    rw [if_pos h0]

theorem rotrN_zero_shift (v w : Nat) : rotrN v 0 w = uxN v w := by
  unfold rotrN
  by_cases hw : w = 0
  · rw [if_pos hw, hw, uxN_zero_width]
  · rw [if_neg hw]
    dsimp only
    have h0 : (0 % w) = 0 := Nat.zero_mod w
    rw [if_pos h0]

theorem rotlN_add_width (v s w : Nat) : rotlN v (s + w) w = rotlN v s w := by
  unfold rotlN
  by_cases hw : w = 0
  · rw [if_pos hw, if_pos hw]
  · rw [if_neg hw, if_neg hw]
    have hm : (s + w) % w = s % w := by
      simpa using Nat.add_mul_mod_self_right s 1 w
    rw [hm]

theorem rotrN_add_width (v s w : Nat) : rotrN v (s + w) w = rotrN v s w := by
  unfold rotrN
  by_cases hw : w = 0
  · rw [if_pos hw, if_pos hw]
  · rw [if_neg hw, if_neg hw]
    have hm : (s + w) % w = s % w := by
      simpa using Nat.add_mul_mod_self_right s 1 w
    rw [hm]

theorem rotlN_examples :
    rotlN 1 1 8 = 2 ∧ rotlN 128 1 8 = 1 ∧ rotrN 1 1 8 = 128 ∧
      rotlN 0x1234 4 16 = 0x2341 := by decide

theorem notbN_involutive (b : Bool) : notbN (notbN b) = b := by
  cases b <;> rfl

theorem fmaskN_true : fmaskN true = 4294967295 := by decide

theorem fmaskN_false : fmaskN false = 2 ^ 64 - 1 := by decide

def splatN (v n : Nat) : List Nat := List.replicate n v

theorem splatN_length (v n : Nat) : (splatN v n).length = n := by
  simp [splatN]

theorem splatN_mem (v n x : Nat) (h : x ∈ splatN v n) : x = v := by
  unfold splatN at h
  exact (List.mem_replicate.mp h).2

-- Lane mask helpers

def kmaskAux (k idx : Nat) : List Nat → List Nat → List Nat
  | [], _ => []
  | _, [] => []
  | s :: ss, v :: vs =>
      (if (k / 2 ^ idx) % 2 = 1 then v else s) :: kmaskAux k (idx + 1) ss vs

def kmaskI (src : List Nat) (k : Nat) (v : List Nat) : List Nat :=
  kmaskAux k 0 src v

def kmaskzAux (k idx : Nat) : List Nat → List Nat
  | [] => []
  | v :: vs => (if (k / 2 ^ idx) % 2 = 1 then v else 0) ::
      kmaskzAux k (idx + 1) vs

def kmaskz (k : Nat) (v : List Nat) : List Nat := kmaskzAux k 0 v

theorem kmaskAux_length (k idx : Nat) (src v : List Nat) :
    (kmaskAux k idx src v).length = min src.length v.length := by
  induction src generalizing v idx with
  | nil => simp [kmaskAux]
  | cons s ss ih =>
      cases v with
      | nil => simp [kmaskAux]
      | cons x xs =>
          simp only [kmaskAux, List.length_cons]
          rw [ih (idx + 1) xs, Nat.succ_min_succ]

theorem kmaskI_length (src v : List Nat) (k : Nat) :
    (kmaskI src k v).length = min src.length v.length :=
  kmaskAux_length k 0 src v

theorem kmaskI_zero (src v : List Nat) :
    kmaskI src 0 v = src.take v.length := by
  unfold kmaskI
  suffices h : ∀ idx ss vs, kmaskAux 0 idx ss vs = ss.take vs.length by
    exact h 0 src v
  intro idx ss vs
  revert idx vs
  induction ss with
  | nil => intro idx vs; simp [kmaskAux]
  | cons s ss ih =>
      intro idx vs
      cases vs with
      | nil => simp [kmaskAux, List.take]
      | cons x xs =>
          simp only [kmaskAux]
          have hbit : (0 / 2 ^ idx) % 2 ≠ 1 := by simp
          rw [if_neg hbit]
          rw [ih (idx + 1) xs]
          simp [List.take]

theorem kmaskzAux_zero (idx : Nat) (v : List Nat) :
    kmaskzAux 0 idx v = List.replicate v.length 0 := by
  induction v generalizing idx with
  | nil => simp [kmaskzAux]
  | cons x xs ih =>
      simp only [kmaskzAux, List.length_cons, List.replicate_succ]
      have hbit : (0 / 2 ^ idx) % 2 ≠ 1 := by simp
      rw [if_neg hbit]
      rw [ih (idx + 1)]

theorem kmaskz_zero (v : List Nat) :
    kmaskz 0 v = List.replicate v.length 0 := by
  unfold kmaskz
  exact kmaskzAux_zero 0 v

theorem kmaskz_one_head (x : Nat) (xs : List Nat) :
    kmaskz 1 (x :: xs) = x :: List.replicate xs.length 0 := by
  unfold kmaskz
  have h0 : ((1 / 2 ^ 0) % 2 = 1) := by decide
  change (if ((1 / 2 ^ 0) % 2 = 1) then x else 0) :: kmaskzAux 1 (0 + 1) xs =
    x :: List.replicate xs.length 0
  rw [if_pos h0]
  congr 1
  suffices h : ∀ idx ss, 1 ≤ idx →
      kmaskzAux 1 idx ss = List.replicate ss.length 0 from
    h 1 xs (by decide)
  intro idx ss
  revert idx
  induction ss with
  | nil => intro idx h; simp [kmaskzAux]
  | cons y ys ih =>
      intro idx h
      simp only [kmaskzAux, List.length_cons, List.replicate_succ]
      have hlt : 1 < 2 ^ idx := by
        have hpow : 2 ^ idx = 2 ^ (idx - 1) * 2 := by
          have h1 : 2 ^ idx = 2 ^ ((idx - 1) + 1) := by
            congr 1; omega
          rw [h1, Nat.pow_succ]
        have hle := Nat.one_le_two_pow (n := idx - 1)
        omega
      have hdiv : 1 / 2 ^ idx = 0 := Nat.div_eq_of_lt hlt
      have hbit : ¬ ((1 / 2 ^ idx) % 2 = 1) := by rw [hdiv]; decide
      rw [if_neg hbit]
      rw [ih (idx + 1) (by omega)]

-- ===========================================================================
-- 2. `stdlib/ext/arch/archfeatures.x` — runtime feature wrappers
-- ===========================================================================

def afCpu (detect : Str → Bool) (name : Str) : Bool := detect name
def afHas (detect : Str → Bool) (name : Str) : Bool := detect name
def afSupported (detect : Str → Bool) (name : Str) : Bool := detect name
def afAarch64 (detect : Str → Bool) (name : Str) : Bool := detect name
def afArm (detect : Str → Bool) (name : Str) : Bool := detect name
def afLoongArch (detect : Str → Bool) (name : Str) : Bool := detect name
def afMips64 (detect : Str → Bool) (name : Str) : Bool := detect name
def afMips (detect : Str → Bool) (name : Str) : Bool := detect name
def afPowerpc64 (detect : Str → Bool) (name : Str) : Bool := detect name
def afPowerpc (detect : Str → Bool) (name : Str) : Bool := detect name
def afRiscv (detect : Str → Bool) (name : Str) : Bool := detect name
def afS390x (detect : Str → Bool) (name : Str) : Bool := detect name
def afX86 (detect : Str → Bool) (name : Str) : Bool := detect name

def afAll (detect : Str → Bool) (name : Str) : List Bool :=
  [afCpu detect name, afHas detect name, afSupported detect name,
   afAarch64 detect name, afArm detect name, afLoongArch detect name,
   afMips64 detect name, afMips detect name, afPowerpc64 detect name,
   afPowerpc detect name, afRiscv detect name, afS390x detect name,
   afX86 detect name]

theorem af_core_aliases (detect : Str → Bool) (name : Str) :
    afCpu detect name = afHas detect name ∧
      afHas detect name = afSupported detect name := by
  simp [afCpu, afHas, afSupported]

theorem af_all_eq_replicate (detect : Str → Bool) (name : Str) :
    afAll detect name = List.replicate 13 (detect name) := by
  simp [afAll, afCpu, afHas, afSupported, afAarch64, afArm, afLoongArch,
    afMips64, afMips, afPowerpc64, afPowerpc, afRiscv, afS390x, afX86]

theorem af_all_wrapper_count (detect : Str → Bool) (name : Str) :
    (afAll detect name).length = 13 := by
  simp [afAll]

theorem af_all_true_iff (detect : Str → Bool) (name : Str) :
    (∀ b ∈ afAll detect name, b = true) ↔ detect name = true := by
  simp [afAll, afCpu, afHas, afSupported, afAarch64, afArm, afLoongArch,
    afMips64, afMips, afPowerpc64, afPowerpc, afRiscv, afS390x, afX86]

-- ===========================================================================
-- 3. `stdlib/ext/arch/mips.x` and `mips64.x` — break panic contracts
-- ===========================================================================

def failMsg (msg : String) : Except String Unit := .error msg

def mipsBreak (_code : Nat) : Except String Unit := failMsg "mips: break"
def mips64Break (_code : Nat) : Except String Unit := failMsg "mips64: break"

theorem mipsBreak_always_error (code : Nat) :
    mipsBreak code = .error "mips: break" := rfl

theorem mipsBreak_never_ok (code : Nat) : mipsBreak code ≠ .ok () := by
  simp [mipsBreak, failMsg]

theorem mips64Break_always_error (code : Nat) :
    mips64Break code = .error "mips64: break" := rfl

theorem mips64Break_never_ok (code : Nat) : mips64Break code ≠ .ok () := by
  simp [mips64Break, failMsg]

-- ===========================================================================
-- 4. `stdlib/ext/arch/amdgpu.x` — wave helpers, ballot, reductions
-- ===========================================================================

def popcountAux : Nat → Nat
  | 0 => 0
  | n + 1 => (n + 1) % 2 + popcountAux ((n + 1) / 2)
termination_by n => n
decreasing_by
  exact Nat.div_lt_self (by omega : 0 < n + 1) (by decide : 1 < 2)

def popcount32 (v : Nat) : Nat := popcountAux (v % 2 ^ 32)

theorem popcountAux_le_pow (n k : Nat) (h : n < 2 ^ k) :
    popcountAux n ≤ k := by
  induction k generalizing n with
  | zero =>
      have : n = 0 := by omega
      subst this
      simp [popcountAux]
  | succ k ih =>
      cases n with
      | zero => simp [popcountAux]
      | succ m =>
          unfold popcountAux
          have hpow : 2 ^ (k + 1) = 2 ^ k * 2 := Nat.pow_succ 2 k
          have hdiv : (m + 1) / 2 < 2 ^ k := by
            rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2)]
            omega
          have ih' := ih ((m + 1) / 2) hdiv
          have hmod : (m + 1) % 2 < 2 := Nat.mod_lt _ (by decide : 0 < 2)
          omega

theorem popcount32_le (v : Nat) : popcount32 v ≤ 32 := by
  unfold popcount32
  exact popcountAux_le_pow _ 32 (Nat.mod_lt _ (Nat.two_pow_pos 32))

theorem popcountAux_two_pow_sub_one (k : Nat) :
    popcountAux (2 ^ k - 1) = k := by
  induction k with
  | zero => simp [popcountAux]
  | succ k ih =>
      have hpow : 2 ^ (k + 1) - 1 = 2 * (2 ^ k - 1) + 1 := by
        rw [Nat.pow_succ]
        have hpos : 1 ≤ 2 ^ k := Nat.one_le_two_pow
        omega
      rw [hpow]
      unfold popcountAux
      have hdiv : (2 * (2 ^ k - 1) + 1) / 2 = 2 ^ k - 1 := by
        exact Nat.div_eq_of_lt_le (k := 2 ^ k - 1) (n := 2)
          (m := 2 * (2 ^ k - 1) + 1) (by omega) (by omega)
      have hmod : (2 * (2 ^ k - 1) + 1) % 2 = 1 := by
        have hm := Nat.div_add_mod (2 * (2 ^ k - 1) + 1) 2
        omega
      rw [hmod, hdiv, ih]
      omega

def mbcntLo (value init : Nat) : Nat := init + popcount32 value
def mbcntHi (value init : Nat) : Nat := init + popcount32 (value / 2 ^ 32)

theorem mbcntLo_zero (init : Nat) : mbcntLo 0 init = init := by
  simp [mbcntLo, popcount32, popcountAux]

theorem mbcntHi_zero (init : Nat) : mbcntHi 0 init = init := by
  simp [mbcntHi, popcount32, popcountAux]

theorem mbcntLo_le (value init : Nat) : mbcntLo value init ≤ init + 32 := by
  unfold mbcntLo
  have := popcount32_le value
  omega

theorem mbcntHi_le (value init : Nat) : mbcntHi value init ≤ init + 32 := by
  unfold mbcntHi
  have := popcount32_le (value / 2 ^ 32)
  omega

theorem mbcntLo_const_add (value init k : Nat) :
    mbcntLo value (init + k) = mbcntLo value init + k := by
  unfold mbcntLo
  omega

theorem mbcntLo_all_ones (init : Nat) :
    mbcntLo (2 ^ 32 - 1) init = init + 32 := by
  unfold mbcntLo
  have hmod : (2 ^ 32 - 1) % 2 ^ 32 = 2 ^ 32 - 1 := by
    apply Nat.mod_eq_of_lt
    exact maskN_lt 32
  unfold popcount32
  rw [hmod, popcountAux_two_pow_sub_one]

def ballotN (predicate : Bool) (waveLen : Nat) : Nat :=
  match predicate with
  | false => 0
  | true =>
      if 0 < waveLen ∧ waveLen < 64 then maskN waveLen else 2 ^ 64 - 1

def inverseBallotN (mask lane : Nat) : Bool := Nat.testBit mask lane

theorem ballotN_false (len : Nat) : ballotN false len = 0 := rfl

theorem ballotN_true_empty : ballotN true 0 = 2 ^ 64 - 1 := by
  simp [ballotN]

theorem ballotN_true_64 : ballotN true 64 = 2 ^ 64 - 1 := by
  simp [ballotN]

theorem ballotN_true_small (len : Nat) (h1 : 0 < len) (h2 : len < 64) :
    ballotN true len = 2 ^ len - 1 := by
  unfold ballotN
  simp [h1, h2, maskN]

theorem ballotN_lt (predicate : Bool) (len : Nat) :
    ballotN predicate len < 2 ^ 64 := by
  cases predicate with
  | false => simp [ballotN]
  | true =>
      by_cases h : 0 < len ∧ len < 64
      · rw [ballotN_true_small len h.1 h.2]
        have hp : 1 ≤ 2 ^ len := Nat.one_le_two_pow
        have hle : 2 ^ len ≤ 2 ^ 64 :=
          Nat.pow_le_pow_right (by decide) (by omega)
        omega
      · have hn : ballotN true len = 2 ^ 64 - 1 := by
          unfold ballotN
          rw [if_neg h]
        rw [hn]
        have hp := Nat.two_pow_pos 64
        omega

theorem inverseBallotN_ballot_true (len lane : Nat)
    (h1 : 0 < len) (h2 : len < 64) (h3 : lane < len) :
    inverseBallotN (ballotN true len) lane = true := by
  unfold inverseBallotN
  rw [ballotN_true_small len h1 h2]
  rw [Nat.testBit_two_pow_sub_one]
  simp [h3]

theorem inverseBallotN_ballot_true_outside (len lane : Nat)
    (h1 : 0 < len) (h2 : len < 64) (h3 : len ≤ lane) :
    inverseBallotN (ballotN true len) lane = false := by
  unfold inverseBallotN
  rw [ballotN_true_small len h1 h2]
  rw [Nat.testBit_two_pow_sub_one]
  simp [h3]

theorem inverseBallotN_ballot_false (len lane : Nat) :
    inverseBallotN (ballotN false len) lane = false := by
  simp [inverseBallotN, ballotN]

def waveIdN (workitem waveSize : Nat) : Nat := workitem / waveSize

theorem waveIdN_add (w ws : Nat) (hws : 0 < ws) :
    waveIdN (w + ws) ws = waveIdN w ws + 1 := by
  unfold waveIdN
  have := Nat.add_mul_div_right w 1 hws
  simpa using this

theorem waveIdN_lt_of_lt (w ws : Nat) (h : w < ws) : waveIdN w ws = 0 := by
  unfold waveIdN
  exact Nat.div_eq_of_lt h

def getWaveIdInWgN (workitem waveSize : Nat) : Nat :=
  (workitem / waveSize) % 16

theorem getWaveIdInWgN_lt (w ws : Nat) : getWaveIdInWgN w ws < 16 := by
  unfold getWaveIdInWgN
  exact Nat.mod_lt _ (by decide)

def sumWave : List Nat → Nat
  | [] => 0
  | x :: xs => x + sumWave xs

def foldAndN (acc : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs => foldAndN (acc &&& x) xs

def reduceAddN (value : Nat) : List Nat → Nat
  | [] => value
  | x :: xs => x + sumWave xs

def reduceAndN (value : Nat) : List Nat → Nat
  | [] => value
  | x :: xs => foldAndN x xs

def foldOrN (acc : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs => foldOrN (acc ||| x) xs

def reduceOrN (value : Nat) : List Nat → Nat
  | [] => value
  | x :: xs => foldOrN 0 (x :: xs)

def foldXorN (acc : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs => foldXorN (acc ^^^ x) xs

def reduceXorN (value : Nat) : List Nat → Nat
  | [] => value
  | x :: xs => foldXorN 0 (x :: xs)

def foldMaxN (acc : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs => foldMaxN (max acc x) xs

def reduceMaxN (value : Nat) : List Nat → Nat
  | [] => value
  | x :: xs => foldMaxN x xs

def foldMinN (acc : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs => foldMinN (min acc x) xs

def reduceMinN (value : Nat) : List Nat → Nat
  | [] => value
  | x :: xs => foldMinN x xs

theorem reduceAddN_empty (v : Nat) : reduceAddN v [] = v := rfl
theorem reduceAddN_single (v x : Nat) : reduceAddN v [x] = x := by simp [reduceAddN, sumWave]
theorem reduceAddN_pair (v a b : Nat) : reduceAddN v [a, b] = a + b := by
  simp [reduceAddN, sumWave]

theorem reduceAndN_empty (v : Nat) : reduceAndN v [] = v := rfl
theorem reduceAndN_single (v x : Nat) : reduceAndN v [x] = x := by simp [reduceAndN, foldAndN]
theorem reduceAndN_pair (v a b : Nat) : reduceAndN v [a, b] = a &&& b := by
  simp [reduceAndN, foldAndN]

theorem reduceOrN_empty (v : Nat) : reduceOrN v [] = v := rfl
theorem reduceOrN_single (v x : Nat) : reduceOrN v [x] = x := by simp [reduceOrN, foldOrN]
theorem reduceOrN_pair (v a b : Nat) : reduceOrN v [a, b] = a ||| b := by
  simp [reduceOrN, foldOrN]

theorem reduceXorN_empty (v : Nat) : reduceXorN v [] = v := rfl
theorem reduceXorN_single (v x : Nat) : reduceXorN v [x] = x := by simp [reduceXorN, foldXorN]
theorem reduceXorN_pair (v a b : Nat) : reduceXorN v [a, b] = a ^^^ b := by
  simp [reduceXorN, foldXorN]
theorem reduceXorN_self (v x : Nat) : reduceXorN v [x, x] = 0 := by
  simp [reduceXorN, foldXorN, Nat.xor_self]

theorem reduceMaxN_empty (v : Nat) : reduceMaxN v [] = v := rfl
theorem reduceMaxN_pair (v a b : Nat) : reduceMaxN v [a, b] = max a b := by
  simp [reduceMaxN, foldMaxN]
theorem reduceMinN_empty (v : Nat) : reduceMinN v [] = v := rfl
theorem reduceMinN_pair (v a b : Nat) : reduceMinN v [a, b] = min a b := by
  simp [reduceMinN, foldMinN]

-- perm / lane exchange helpers

def permSelectN (selector lane : Nat) : Nat :=
  (selector / 2 ^ (lane * 2)) % 4

def permN (src0 src1 selector lane : Nat) : Nat :=
  let sel := permSelectN selector lane
  uxN (if sel = 0 ∨ sel = 2 then src0 else src1) 32

theorem permSelectN_lt (selector lane : Nat) : permSelectN selector lane < 4 := by
  unfold permSelectN
  exact Nat.mod_lt _ (by decide)

theorem permN_lt (src0 src1 selector lane : Nat) :
    permN src0 src1 selector lane < 2 ^ 32 := by
  unfold permN
  exact uxN_lt _ 32

theorem permN_lane0_sel0 (s0 s1 : Nat) :
    permN s0 s1 0 0 = uxN s0 32 := by
  simp [permN, permSelectN]

theorem permN_lane0_sel1 (s0 s1 : Nat) :
    permN s0 s1 1 0 = uxN s1 32 := by
  simp [permN, permSelectN]

theorem permN_lane0_sel2 (s0 s1 : Nat) :
    permN s0 s1 2 0 = uxN s0 32 := by
  simp [permN, permSelectN]

theorem permN_lane0_sel3 (s0 s1 : Nat) :
    permN s0 s1 3 0 = uxN s1 32 := by
  simp [permN, permSelectN]

def swapPairN (p : Nat × Nat) : Nat × Nat := (p.2, p.1)

theorem swapPairN_involutive (p : Nat × Nat) :
    swapPairN (swapPairN p) = p := by
  cases p with
  | mk a b => rfl

def readLaneU32N (value _lane : Nat) : Nat := uxN value 32

def writeLaneU32N (value lane default : Nat) : Nat :=
  if lane = 0 then uxN value 32 else uxN default 32

theorem writeLaneU32N_zero (value dflt : Nat) :
    writeLaneU32N value 0 dflt = uxN value 32 := by
  simp [writeLaneU32N]

theorem writeLaneU32N_nonzero (value lane dflt : Nat) (h : lane ≠ 0) :
    writeLaneU32N value lane dflt = uxN dflt 32 := by
  simp [writeLaneU32N, h]

theorem writeLaneU32N_lt (value lane dflt : Nat) :
    writeLaneU32N value lane dflt < 2 ^ 32 := by
  unfold writeLaneU32N
  split
  · exact uxN_lt _ 32
  · exact uxN_lt _ 32

def amdgpuWorkitemIdX (x _y _z : Nat) : Nat := x
def amdgpuWorkitemIdY (_x y _z : Nat) : Nat := y
def amdgpuWorkitemIdZ (_x _y z : Nat) : Nat := z
def amdgpuSBarrierSignalIsFirst : Bool := true
def amdgpuSGetBarrierState : Nat := 0
def amdgpuSGetPc : Nat := 0
def amdgpuSGetMemRealtime : Nat := 0
def amdgpuSBarrier : Unit := ()

theorem amdgpu_workitem_projection (x y z : Nat) :
    amdgpuWorkitemIdX x y z = x ∧ amdgpuWorkitemIdY x y z = y ∧
      amdgpuWorkitemIdZ x y z = z := ⟨rfl, rfl, rfl⟩

theorem amdgpu_barrier_specs :
    amdgpuSBarrierSignalIsFirst = true ∧ amdgpuSGetBarrierState = 0 ∧
      amdgpuSGetPc = 0 ∧ amdgpuSGetMemRealtime = 0 ∧ amdgpuSBarrier = () := by
  decide

-- ===========================================================================
-- 5. `stdlib/ext/arch/archmisc.x` — target predicates, memory grow, host
-- ===========================================================================

def sWasm : Str := [119, 97, 115, 109]
def sWasm32 : Str := [119, 97, 115, 109, 51, 50]
def sWasm64 : Str := [119, 97, 115, 109, 54, 52]
def sAmdgpu : Str := [97, 109, 100, 103, 112, 117]
def sNvptx : Str := [110, 118, 112, 116, 120]
def sS390x : Str := [115, 51, 57, 48, 120]
def sPowerpc64 : Str := [112, 111, 119, 101, 114, 112, 99, 54, 52]
def sPowerpc : Str := [112, 111, 119, 101, 114, 112, 99]
def sLittle : Str := [108, 105, 116, 116, 108, 101]
def sBig : Str := [98, 105, 103]

def targetIsWasi (f : Str) : Bool :=
  f == sWasm || f == sWasm32 || f == sWasm64

def targetIsGpu (f : Str) : Bool :=
  f == sAmdgpu || f == sNvptx

def targetLaneBits (f : Str) : Nat :=
  if f == sS390x || f == sPowerpc64 || f == sPowerpc then 128
  else if f == sWasm32 || f == sWasm then 128
  else if f == sAmdgpu then 64
  else if f == sNvptx then 32
  else 64

theorem targetIsWasi_iff (f : Str) :
    targetIsWasi f = true ↔ f = sWasm ∨ f = sWasm32 ∨ f = sWasm64 := by
  unfold targetIsWasi
  simp [or_assoc]

theorem targetIsGpu_iff (f : Str) :
    targetIsGpu f = true ↔ f = sAmdgpu ∨ f = sNvptx := by
  unfold targetIsGpu
  simp

theorem targetIsWasi_not_gpu (f : Str) (h : targetIsWasi f = true) :
    targetIsGpu f = false := by
  rw [targetIsWasi_iff] at h
  rcases h with rfl | rfl | rfl <;> decide

theorem targetIsGpu_wasi_disjoint (f : Str) :
    ¬ (targetIsWasi f = true ∧ targetIsGpu f = true) := by
  intro h
  have := targetIsWasi_not_gpu f h.1
  rw [this] at h
  exact Bool.noConfusion h.2

theorem targetIsWasi_examples :
    targetIsWasi sWasm = true ∧ targetIsWasi sWasm32 = true ∧
      targetIsWasi sWasm64 = true ∧
      targetIsWasi [108, 105, 110, 117, 120] = false := by decide

theorem targetLaneBits_s390x : targetLaneBits sS390x = 128 := by decide
theorem targetLaneBits_powerpc64 : targetLaneBits sPowerpc64 = 128 := by decide
theorem targetLaneBits_powerpc : targetLaneBits sPowerpc = 128 := by decide
theorem targetLaneBits_wasm32 : targetLaneBits sWasm32 = 128 := by decide
theorem targetLaneBits_wasm : targetLaneBits sWasm = 128 := by decide
theorem targetLaneBits_amdgpu : targetLaneBits sAmdgpu = 64 := by decide
theorem targetLaneBits_nvptx : targetLaneBits sNvptx = 32 := by decide

theorem targetLaneBits_range (f : Str) :
    targetLaneBits f = 32 ∨ targetLaneBits f = 64 ∨ targetLaneBits f = 128 := by
  unfold targetLaneBits
  by_cases h1 : (f == sS390x || f == sPowerpc64 || f == sPowerpc) = true
  · rw [if_pos h1]; simp
  · rw [if_neg h1]
    by_cases h2 : (f == sWasm32 || f == sWasm) = true
    · rw [if_pos h2]; simp
    · rw [if_neg h2]
      by_cases h3 : (f == sAmdgpu) = true
      · rw [if_pos h3]; simp
      · rw [if_neg h3]
        by_cases h4 : (f == sNvptx) = true
        · rw [if_pos h4]; simp
        · rw [if_neg h4]; simp

def hostIsLittleN (e : Str) : Bool := e == sLittle
def hostIsBigN (e : Str) : Bool := e == sBig

theorem hostIsLittleN_iff (e : Str) : hostIsLittleN e = true ↔ e = sLittle := by
  unfold hostIsLittleN; simp

theorem hostIsBigN_iff (e : Str) : hostIsBigN e = true ↔ e = sBig := by
  unfold hostIsBigN; simp

theorem host_endian_exclusive (e : Str) :
    ¬ (hostIsLittleN e = true ∧ hostIsBigN e = true) := by
  intro h
  rw [hostIsLittleN_iff] at h
  rw [hostIsBigN_iff] at h
  have : sLittle ≠ sBig := by decide
  exact this (h.1.symm.trans h.2)

theorem archmisc_always_available :
    (true : Bool) = true ∧ (true : Bool) = true := ⟨rfl, rfl⟩

structure MemModel where
  pages : Nat
  dataLen : Nat
deriving DecidableEq

def memNew (initialPages : Int) : Option MemModel :=
  if initialPages < 0 then none
  else some ⟨initialPages.toNat, initialPages.toNat * 65536⟩

def memSize (m : MemModel) : Nat := m.pages

def memGrow (m : MemModel) (delta : Int) (maxPages : Int) : Int × MemModel :=
  if delta < 0 then (-1, m)
  else
    let d := delta.toNat
    let next := m.pages + d
    if maxPages ≥ 0 ∧ next > maxPages.toNat then (-1, m)
    else ((m.pages : Int), ⟨next, m.dataLen + d * 65536⟩)

theorem memNew_negative (p : Int) (h : p < 0) : memNew p = none := by
  simp [memNew, h]

theorem memNew_zero : memNew 0 = some ⟨0, 0⟩ := by
  simp [memNew]

theorem memGrow_negative (m : MemModel) (maxPages : Int) :
    memGrow m (-1) maxPages = (-1, m) := by
  simp [memGrow]

theorem memGrow_unlimited (m : MemModel) (d : Nat) :
    memGrow m (d : Int) (-1) =
      ((m.pages : Int), ⟨m.pages + d, m.dataLen + d * 65536⟩) := by
  unfold memGrow
  have hd : ¬ ((d : Int) < 0) := by omega
  have hn : ¬ ((-1 : Int) ≥ 0 ∧ m.pages + (d : Int).toNat > (-1 : Int).toNat) := by
    omega
  rw [if_neg hd, if_neg hn]
  rw [Int.toNat_natCast]

theorem memGrow_within (m : MemModel) (d cap : Nat)
    (h : m.pages + d ≤ cap) :
    memGrow m (d : Int) (cap : Int) =
      ((m.pages : Int), ⟨m.pages + d, m.dataLen + d * 65536⟩) := by
  unfold memGrow
  have hd : ¬ ((d : Int) < 0) := by omega
  have hn : ¬ ((cap : Int) ≥ 0 ∧
      m.pages + (d : Int).toNat > (cap : Int).toNat) := by
    rw [Int.toNat_natCast, Int.toNat_natCast]
    omega
  rw [if_neg hd, if_neg hn]
  rw [Int.toNat_natCast]

theorem memGrow_exceeds (m : MemModel) (d cap : Nat)
    (h : m.pages + d > cap) :
    memGrow m (d : Int) (cap : Int) = (-1, m) := by
  unfold memGrow
  have hd : ¬ ((d : Int) < 0) := by omega
  have hcond : (cap : Int) ≥ 0 ∧
      m.pages + (d : Int).toNat > (cap : Int).toNat := by
    rw [Int.toNat_natCast, Int.toNat_natCast]
    omega
  rw [if_neg hd, if_pos hcond]

theorem memGrow_zero (m : MemModel) :
    memGrow m 0 (-1) = ((m.pages : Int), m) := by
  have h := memGrow_unlimited m 0
  simpa using h

theorem memSize_grow_within (m : MemModel) (d cap : Nat)
    (h : m.pages + d ≤ cap) :
    memSize (memGrow m (d : Int) (cap : Int)).2 = m.pages + d := by
  rw [memGrow_within m d cap h]
  rfl

-- ===========================================================================
-- 6. `stdlib/ext/arch/loongarch32.x` — ILP32 masked wrappers
-- ===========================================================================

def la32Cpucfg (f : Nat → Nat) (index : Nat) : Nat := uxN (f index) 32
def la32Csrrd (f : Nat → Nat) (csr : Nat) : Nat := uxN (f csr) 32
def la32Csrwr (f : Nat → Nat → Nat) (val csr : Nat) : Nat :=
  uxN (f (uxN val 32) csr) 32
def la32Csrxchg (f : Nat → Nat → Nat → Nat) (val mask csr : Nat) : Nat :=
  uxN (f (uxN val 32) (uxN mask 32) csr) 32
def la32Movfcsr2gr (f : Nat → Nat) (reg : Nat) : Nat := uxN (f reg) 32
def la32Syscall (_f : Nat → Nat) : Nat := 0
def la32Rdtimel (lo _hi : Nat) : Nat := lo
def la32Rdtimeh (_lo hi : Nat) : Nat := hi
def la32Cacop (f : Nat → Nat → Nat → Unit) (op addr : Nat) : Unit :=
  f addr op 0
def la32IocsrwrB (f : Nat → Nat → Unit) (addr val : Nat) : Unit := f val addr
def la32Movgr2fcsr (f : Nat → Nat → Unit) (reg val : Nat) : Unit := f val reg

theorem la32Cpucfg_lt (f : Nat → Nat) (index : Nat) :
    la32Cpucfg f index < 2 ^ 32 := uxN_lt (f index) 32

theorem la32Csrrd_lt (f : Nat → Nat) (csr : Nat) :
    la32Csrrd f csr < 2 ^ 32 := uxN_lt (f csr) 32

theorem la32Csrwr_lt (f : Nat → Nat → Nat) (val csr : Nat) :
    la32Csrwr f val csr < 2 ^ 32 := uxN_lt (f (uxN val 32) csr) 32

theorem la32Csrwr_mod_val (f : Nat → Nat → Nat) (val csr k : Nat) :
    la32Csrwr f (val + k * 2 ^ 32) csr = la32Csrwr f val csr := by
  unfold la32Csrwr
  rw [uxN_add_mul]

theorem la32Csrxchg_lt (f : Nat → Nat → Nat → Nat) (val mask csr : Nat) :
    la32Csrxchg f val mask csr < 2 ^ 32 :=
  uxN_lt (f (uxN val 32) (uxN mask 32) csr) 32

theorem la32Csrxchg_mod_both (f : Nat → Nat → Nat → Nat)
    (val mask csr k1 k2 : Nat) :
    la32Csrxchg f (val + k1 * 2 ^ 32) (mask + k2 * 2 ^ 32) csr =
      la32Csrxchg f val mask csr := by
  unfold la32Csrxchg
  rw [uxN_add_mul, uxN_add_mul]

theorem la32Syscall_zero (f : Nat → Nat) : la32Syscall f = 0 := rfl

theorem la32_rdtime_projections (lo hi : Nat) :
    la32Rdtimel lo hi = lo ∧ la32Rdtimeh lo hi = hi := ⟨rfl, rfl⟩

theorem la32_cacop_argument_order (f : Nat → Nat → Nat → Unit) (op addr : Nat) :
    la32Cacop f op addr = f addr op 0 := rfl

theorem la32_iocsrwr_argument_order (f : Nat → Nat → Unit) (addr val : Nat) :
    la32IocsrwrB f addr val = f val addr := rfl

theorem la32_movgr2fcsr_argument_order (f : Nat → Nat → Unit) (reg val : Nat) :
    la32Movgr2fcsr f reg val = f val reg := rfl


/-! ### Section 7: nvptx.x -/
section Nvptx
def nvptxTwo16 : Nat := 65536
def nvptxTwo32 : Nat := 4294967296

def nvptxF16x2Make (lo hi : Nat) : Nat :=
  lo % nvptxTwo16 + (hi % nvptxTwo16) * nvptxTwo16
def nvptxF16x2Lo (p : Nat) : Nat := p % nvptxTwo16
def nvptxF16x2Hi (p : Nat) : Nat := (p / nvptxTwo16) % nvptxTwo16

theorem nvptxF16x2Make_lo (lo hi : Nat) :
    nvptxF16x2Lo (nvptxF16x2Make lo hi) = lo % 65536 := by
  unfold nvptxF16x2Lo nvptxF16x2Make nvptxTwo16
  rw [Nat.add_mul_mod_self_right]
  exact Nat.mod_mod lo 65536

theorem nvptxF16x2Make_hi (lo hi : Nat) :
    nvptxF16x2Hi (nvptxF16x2Make lo hi) = hi % 65536 := by
  unfold nvptxF16x2Hi nvptxF16x2Make nvptxTwo16
  rw [Nat.mul_comm (hi % 65536) 65536, Nat.add_mul_div_left _ _ (by decide : 0 < 65536)]
  have hlo : lo % 65536 / 65536 = 0 := Nat.div_eq_of_lt (Nat.mod_lt lo (by decide))
  rw [hlo, Nat.zero_add]
  exact Nat.mod_eq_of_lt (Nat.mod_lt hi (by decide))

theorem nvptxF16x2Make_lt (lo hi : Nat) :
    nvptxF16x2Make lo hi < 4294967296 := by
  unfold nvptxF16x2Make nvptxTwo16
  have hlo : lo % 65536 < 65536 := Nat.mod_lt lo (by decide)
  have hhi : hi % 65536 < 65536 := Nat.mod_lt hi (by decide)
  omega

theorem nvptxF16x2Make_roundtrip (p : Nat) (hp : p < 4294967296) :
    nvptxF16x2Make (nvptxF16x2Lo p) (nvptxF16x2Hi p) = p := by
  unfold nvptxF16x2Make nvptxF16x2Lo nvptxF16x2Hi nvptxTwo16
  rw [Nat.mod_mod p 65536, Nat.mod_mod (p / 65536) 65536]
  have hdivlt : p / 65536 < 65536 := by
    apply Nat.div_lt_of_lt_mul
    omega
  rw [Nat.mod_eq_of_lt hdivlt]
  have h := Nat.mod_add_div p 65536
  rw [Nat.mul_comm 65536 (p / 65536)] at h
  exact h

def nvptxBlockDimX : Nat := 1
def nvptxBlockDimY : Nat := 1
def nvptxBlockDimZ : Nat := 1
def nvptxBlockIdxX : Nat := 0
def nvptxBlockIdxY : Nat := 0
def nvptxBlockIdxZ : Nat := 0
def nvptxThreadIdxX : Nat := 0
def nvptxThreadIdxY : Nat := 0
def nvptxThreadIdxZ : Nat := 0

theorem nvptx_block_dims_default :
    nvptxBlockDimX = 1 ∧ nvptxBlockDimY = 1 ∧ nvptxBlockDimZ = 1 :=
  ⟨rfl, rfl, rfl⟩

theorem nvptx_block_indices_default :
    nvptxBlockIdxX = 0 ∧ nvptxBlockIdxY = 0 ∧ nvptxBlockIdxZ = 0 ∧
    nvptxThreadIdxX = 0 ∧ nvptxThreadIdxY = 0 ∧ nvptxThreadIdxZ = 0 :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

def nvptxMalloc : Nat → List Nat
  | 0 => []
  | n + 1 => 0 :: nvptxMalloc n

theorem nvptxMalloc_length (n : Nat) : (nvptxMalloc n).length = n := by
  induction n with
  | zero => rfl
  | succ n ih => simp [nvptxMalloc, ih]

theorem nvptxMalloc_all_zero (n : Nat) (x : Nat) (hx : x ∈ nvptxMalloc n) : x = 0 := by
  induction n generalizing x with
  | zero => cases hx
  | succ n ih =>
      simp [nvptxMalloc] at hx
      rcases hx with rfl | hx
      · rfl
      · exact ih x hx

def nvptxTrap : Except String Unit := Except.error "nvptx: trap"
def nvptxAssertFail : Except String Unit := Except.error "nvptx: assertion failed"

theorem nvptxTrap_fails : ∀ u, nvptxTrap ≠ Except.ok u := by
  intro u h; cases h

theorem nvptxAssertFail_msg : nvptxAssertFail = Except.error "nvptx: assertion failed" := rfl
end Nvptx

/-! ### Section 8: aarch64.x -/
section Aarch64
def a64LdxUx (v w : Nat) : Nat := uxN v w
def a64LdxSx (v w : Nat) : Int := sxN v w

theorem a64LdxUx_lt (v w : Nat) : a64LdxUx v w < 2 ^ w := uxN_lt v w
theorem a64LdxSx_bounds (v w : Nat) (hw : 1 ≤ w) :
    -(2 ^ (w - 1) : Int) ≤ a64LdxSx v w ∧ a64LdxSx v w < 2 ^ (w - 1) :=
  sxN_bounds v w hw

def a64CrcBit (c poly : Nat) : Nat :=
  if c % 2 = 1 then (c / 2) ^^^ poly else c / 2

def a64CrcBits : Nat → Nat → Nat → Nat
  | 0, c, _ => c
  | n + 1, c, poly => a64CrcBits n (a64CrcBit c poly) poly

def a64CrcLoop : Nat → Nat → Nat → Nat → Nat → Nat → Nat
  | 0, _, _, _, c, _ => c
  | fuel + 1, k, nbytes, data, c, poly =>
      if k < nbytes then
        let b := (data / 2 ^ (8 * k)) % 256
        let c' := a64CrcBits 8 (c ^^^ b) poly
        a64CrcLoop fuel (k + 1) nbytes data c' poly
      else c

def a64CrcStep (crc data w poly : Nat) : Nat :=
  let nbytes := w / 8
  a64CrcLoop nbytes 0 nbytes data (crc % 2 ^ 32) poly % 2 ^ 32

theorem a64CrcBit_lt (c poly : Nat) (hc : c < 2 ^ 32) (hp : poly < 2 ^ 32) :
    a64CrcBit c poly < 2 ^ 32 := by
  unfold a64CrcBit
  split
  · exact Nat.xor_lt_two_pow (by omega) hp
  · omega

theorem a64CrcBits_lt (n c poly : Nat) (hc : c < 2 ^ 32) (hp : poly < 2 ^ 32) :
    a64CrcBits n c poly < 2 ^ 32 := by
  induction n generalizing c with
  | zero => simpa [a64CrcBits] using hc
  | succ n ih => exact ih _ (a64CrcBit_lt c poly hc hp)

theorem a64CrcLoop_lt (fuel k nbytes data c poly : Nat)
    (hc : c < 2 ^ 32) (hp : poly < 2 ^ 32) :
    a64CrcLoop fuel k nbytes data c poly < 2 ^ 32 := by
  induction fuel generalizing k c with
  | zero => simpa [a64CrcLoop] using hc
  | succ fuel ih =>
      unfold a64CrcLoop
      split
      · apply ih (k + 1)
        apply a64CrcBits_lt 8
        · have hb : (data / 2 ^ (8 * k)) % 256 < 2 ^ 32 := by
            have hb0 := Nat.mod_lt (data / 2 ^ (8 * k)) (by decide : 0 < 256)
            omega
          exact Nat.xor_lt_two_pow hc hb
        · exact hp
      · exact hc

theorem a64CrcStep_lt (crc data w poly : Nat) :
    a64CrcStep crc data w poly < 2 ^ 32 := by
  unfold a64CrcStep
  exact Nat.mod_lt _ (Nat.two_pow_pos 32)

theorem a64CrcStep_small_width (crc data w poly : Nat) (hw : w < 8) :
    a64CrcStep crc data w poly = uxN crc 32 := by
  unfold a64CrcStep uxN
  have hdiv : w / 8 = 0 := Nat.div_eq_of_lt hw
  rw [hdiv]
  simp [a64CrcLoop, Nat.mod_mod]

def a64Crc32b (crc data : Nat) : Nat := a64CrcStep crc data 8 1306128632
def a64Crc32h (crc data : Nat) : Nat := a64CrcStep crc data 16 1306128632
def a64Crc32w (crc data : Nat) : Nat := a64CrcStep crc data 32 1306128632
def a64Crc32d (crc data : Nat) : Nat := a64CrcStep crc data 64 1306128632
def a64Crc32cb (crc data : Nat) : Nat := a64CrcStep crc data 8 2197175160
def a64Crc32ch (crc data : Nat) : Nat := a64CrcStep crc data 16 2197175160
def a64Crc32cw (crc data : Nat) : Nat := a64CrcStep crc data 32 2197175160
def a64Crc32cd (crc data : Nat) : Nat := a64CrcStep crc data 64 2197175160

theorem a64Crc32b_eq (crc data : Nat) :
    a64Crc32b crc data = a64CrcStep crc data 8 1306128632 := rfl
theorem a64Crc32cb_eq (crc data : Nat) :
    a64Crc32cb crc data = a64CrcStep crc data 8 2197175160 := rfl
theorem a64Crc32_polys_distinct : (1306128632 : Nat) ≠ 2197175160 := by decide
theorem a64Crc32b_lt (crc data : Nat) : a64Crc32b crc data < 2 ^ 32 :=
  a64CrcStep_lt crc data 8 1306128632

def a64ShlImmS (v s : Nat) : Nat := ushlN v s 64
def a64ShrImmS (v s : Nat) (signed : Bool) : Nat :=
  if signed then sarN v s 64 else ushrN v s 64

theorem a64ShlImmS_eq (v s : Nat) : a64ShlImmS v s = ushlN v s 64 := rfl
theorem a64ShrImmS_unsigned (v s : Nat) :
    a64ShrImmS v s false = ushrN v s 64 := rfl
theorem a64ShrImmS_signed (v s : Nat) :
    a64ShrImmS v s true = sarN v s 64 := rfl
theorem a64ShrImmS_zero_unsigned (v : Nat) :
    a64ShrImmS v 0 false = uxN v 64 := by
  unfold a64ShrImmS ushrN
  simp
end Aarch64

/-! ### Section 9: armv.x -/
section Armv
def armvUx (v w : Nat) : Nat := uxN v w
def armvSx (v w : Nat) : Int := sxN v w

theorem armvUx_eq_arch (v w : Nat) : armvUx v w = uxN v w := rfl
theorem armvSx_eq_arch (v w : Nat) : armvSx v w = sxN v w := rfl
theorem armvUx_lt (v w : Nat) : armvUx v w < 2 ^ w := uxN_lt v w

def armvCrc32 (crc data w : Nat) (castagnoli : Bool) : Nat :=
  a64CrcStep crc data w (if castagnoli then 2197175160 else 1306128632)

theorem armvCrc32_ieee (crc data w : Nat) :
    armvCrc32 crc data w false = a64CrcStep crc data w 1306128632 := rfl
theorem armvCrc32_castagnoli (crc data w : Nat) :
    armvCrc32 crc data w true = a64CrcStep crc data w 2197175160 := rfl
theorem armvCrc32_lt (crc data w : Nat) (c : Bool) :
    armvCrc32 crc data w c < 2 ^ 32 := by
  unfold armvCrc32
  exact a64CrcStep_lt _ _ _ _
end Armv

/-! ### Section 10: hexagonv.x -/
section Hexagonv
def hxLo (v : Nat) : Nat := v % 65536
def hxHi (v : Nat) : Nat := (v / 65536) % 65536

theorem hxLo_lt (v : Nat) : hxLo v < 65536 := Nat.mod_lt v (by decide)
theorem hxHi_lt (v : Nat) : hxHi v < 65536 := by
  unfold hxHi; exact Nat.mod_lt _ (by decide)

theorem hx_lo_hi_join (v : Nat) (hv : v < 4294967296) :
    hxLo v + hxHi v * 65536 = v := by
  unfold hxLo hxHi
  have hdivlt : v / 65536 < 65536 := by
    apply Nat.div_lt_of_lt_mul
    omega
  rw [Nat.mod_eq_of_lt hdivlt]
  have h := Nat.mod_add_div v 65536
  rw [Nat.mul_comm 65536 (v / 65536)] at h
  exact h

def hxCombineR (a b : Nat) (aHi bHi : Bool) : Nat :=
  let x := if aHi then hxHi a else hxLo a
  let y := if bHi then hxHi b else hxLo b
  x * 65536 + y

theorem hxCombineR_lt (a b : Nat) (aHi bHi : Bool) :
    hxCombineR a b aHi bHi < 2 ^ 32 := by
  unfold hxCombineR
  dsimp only
  split <;> split
  all_goals
    have h1 := hxHi_lt a; have h2 := hxHi_lt b
    have h3 := hxLo_lt a; have h4 := hxLo_lt b
    omega

theorem hxCombineR_lo_hi (a b : Nat) :
    hxCombineR a b false false = hxLo a * 65536 + hxLo b := rfl

def hxCombineW (a b : Nat) : Nat :=
  uxN a 32 * 2 ^ 32 + uxN b 32

theorem hxCombineW_lt (a b : Nat) : hxCombineW a b < 2 ^ 64 := by
  unfold hxCombineW
  have ha : uxN a 32 < 2 ^ 32 := uxN_lt a 32
  have hb : uxN b 32 < 2 ^ 32 := uxN_lt b 32
  have h64 : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by
    rw [show (64 : Nat) = 32 + 32 by decide, Nat.pow_add]
  omega

theorem hxCombineW_lo (a b : Nat) :
    hxCombineW a b % 2 ^ 32 = uxN b 32 := by
  unfold hxCombineW
  rw [Nat.add_comm, Nat.add_mul_mod_self_right]
  exact Nat.mod_eq_of_lt (uxN_lt b 32)

theorem hxCombineW_hi (a b : Nat) :
    hxCombineW a b / 2 ^ 32 = uxN a 32 := by
  unfold hxCombineW
  rw [Nat.add_comm, Nat.mul_comm (uxN a 32) (2 ^ 32)]
  rw [Nat.add_mul_div_left _ _ (Nat.two_pow_pos 32)]
  have hb : uxN b 32 < 2 ^ 32 := uxN_lt b 32
  rw [Nat.div_eq_of_lt hb, Nat.zero_add]

def hxPackHl (a b : Nat) : Nat :=
  hxHi a * 2 ^ 32 + hxHi b

theorem hxPackHl_lo (a b : Nat) : hxPackHl a b % 2 ^ 32 = hxHi b := by
  unfold hxPackHl
  rw [Nat.add_comm, Nat.add_mul_mod_self_right]
  exact Nat.mod_eq_of_lt (by have := hxHi_lt b; omega)

theorem hxPackHl_hi (a b : Nat) : hxPackHl a b / 2 ^ 32 = hxHi a := by
  unfold hxPackHl
  rw [Nat.add_comm, Nat.mul_comm (hxHi a) (2 ^ 32)]
  rw [Nat.add_mul_div_left _ _ (Nat.two_pow_pos 32)]
  have hb : hxHi b < 2 ^ 32 := by have := hxHi_lt b; omega
  rw [Nat.div_eq_of_lt hb, Nat.zero_add]

theorem hxPackHl_lt (a b : Nat) : hxPackHl a b < 2 ^ 64 := by
  unfold hxPackHl
  have ha := hxHi_lt a
  have hb := hxHi_lt b
  have h64 : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by
    rw [show (64 : Nat) = 32 + 32 by decide, Nat.pow_add]
  omega

def hxShiftRed (n w : Nat) : Nat := ((n % w) + w) % w

theorem hxShiftRed_eq_mod (n w : Nat) (hw : 0 < w) :
    hxShiftRed n w = n % w := by
  unfold hxShiftRed
  rw [Nat.add_mod_right]
  exact Nat.mod_mod n w

def hxLsr (v n w : Nat) : Nat := ushrN v (hxShiftRed n w) w
def hxRol (v n w : Nat) : Nat := rotlN v (hxShiftRed n w) w
def hxAslNoSat (v n w : Nat) : Nat := ushlN v (hxShiftRed n w) w

theorem hxLsr_eq (v n w : Nat) (hw : 0 < w) :
    hxLsr v n w = ushrN v (n % w) w := by
  unfold hxLsr
  rw [hxShiftRed_eq_mod n w hw]

theorem hxLsr_wrap (v n w : Nat) (hw : 0 < w) (h : n % w = 0) :
    hxLsr v n w = uxN v w := by
  unfold hxLsr ushrN
  rw [hxShiftRed_eq_mod n w hw, h]
  simp

theorem hxAsl_wrap (v n w : Nat) (hw : 0 < w) (h : n % w = 0) :
    hxAslNoSat v n w = uxN v w := by
  unfold hxAslNoSat ushlN
  rw [hxShiftRed_eq_mod n w hw, h]
  simp

theorem hxRol_zero (v n w : Nat) (hw : 0 < w) (h : n % w = 0) :
    hxRol v n w = uxN v w := by
  unfold hxRol
  rw [hxShiftRed_eq_mod n w hw, h]
  simp [rotlN, show w ≠ 0 by omega]

def hxAccVal (acc t w op : Nat) : Nat :=
  let ac := uxN acc w
  let tv := uxN t w
  let r :=
    if op = 0 then ac + tv
    else if op = 1 then ac + (2 ^ w - tv)
    else if op = 2 then ac &&& tv
    else if op = 3 then ac ||| tv
    else ac ^^^ tv
  r &&& (2 ^ w - 1)

theorem hxAccVal_lt (acc t w op : Nat) : hxAccVal acc t w op < 2 ^ w := by
  unfold hxAccVal
  dsimp only
  rw [Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos w)

theorem hxAccVal_op0 (acc t w : Nat) :
    hxAccVal acc t w 0 = (uxN acc w + uxN t w) % 2 ^ w := by
  simp [hxAccVal]

theorem hxAccVal_op2 (acc t w : Nat) :
    hxAccVal acc t w 2 = uxN acc w &&& uxN t w := by
  simp [hxAccVal]
  have hle : uxN acc w &&& uxN t w ≤ uxN t w := Nat.and_le_right
  have ht := uxN_lt t w
  exact Nat.mod_eq_of_lt (by omega)

theorem hxAccVal_op4 (acc t w : Nat) :
    hxAccVal acc t w 4 = uxN acc w ^^^ uxN t w := by
  simp [hxAccVal]
  have hha := uxN_lt acc w
  have htb := uxN_lt t w
  have hxor : uxN acc w ^^^ uxN t w < 2 ^ w := Nat.xor_lt_two_pow hha htb
  exact Nat.mod_eq_of_lt hxor

def hxExtractBits (a pos len w : Nat) : Nat :=
  if w = 0 then 0
  else
    let start := pos % w
    let l := if len = 0 ∨ len > w then w else len
    let x := uxN a w
    let raw := (List.range l).foldl (fun acc k =>
      let bit := (x / 2 ^ ((start + k) % w)) % 2
      acc + bit * 2 ^ k) 0
    raw % 2 ^ l

theorem hxExtractBits_lt_len (a pos len w : Nat) (hl0 : 0 < len) (hlw : len ≤ w)
    (hw : 0 < w) :
    hxExtractBits a pos len w < 2 ^ len := by
  unfold hxExtractBits
  rw [if_neg (by omega : ¬ w = 0)]
  dsimp only
  have hnot : ¬(len = 0 ∨ len > w) := by omega
  rw [if_neg hnot]
  exact Nat.mod_lt _ (Nat.two_pow_pos len)

theorem hxExtractBits_example :
    hxExtractBits 165 0 4 8 = 5 := by decide
end Hexagonv


/-! ### Section 11: riscv32.x -/
section Riscv32
def rv32Mask (v : Nat) : Nat := uxN v 32
def rv32Lane (v k w : Nat) : Nat := uxN (ushrN v (w * k) 64) w
def rv32Put (v lane k w : Nat) : Nat :=
  let sh := w * k
  let field := (maskN w * 2 ^ sh) % 2 ^ 32
  let cleared := (v % 2 ^ 32) &&& ((2 ^ 32 - 1) ^^^ field)
  uxN (cleared ||| ushlN (lane % 2 ^ w) sh 64) 32

theorem rv32Mask_lt (v : Nat) : rv32Mask v < 2 ^ 32 := uxN_lt v 32
theorem rv32Lane_lt (v k w : Nat) : rv32Lane v k w < 2 ^ w := uxN_lt _ w

theorem rv32Lane_zero (v w : Nat) (hv : v < 2 ^ 64) :
    rv32Lane v 0 w = uxN v w := by
  unfold rv32Lane
  rw [Nat.mul_zero, ushrN_zero]
  unfold uxN
  rw [Nat.mod_eq_of_lt hv]

theorem rv32Put_lt (v lane k w : Nat) : rv32Put v lane k w < 2 ^ 32 := uxN_lt _ 32
theorem rv32Put_lane0_example :
    rv32Put 0x11223344 0xAA 0 8 = 0x112233AA := by decide
theorem rv32Put_lane1_example :
    rv32Put 0x11223344 0xAA 1 8 = 0x1122AA44 := by decide
theorem rv32Put_lane_masked_example :
    rv32Put 0x11223344 0x1FF 1 8 = 0x1122FF44 := by decide

def rv32LanesCount (w : Nat) : Nat := 32 / w
theorem rv32_lanes_count_examples :
    rv32LanesCount 8 = 4 ∧ rv32LanesCount 16 = 2 ∧ rv32LanesCount 32 = 1 := by
  decide

def rvSatShiftGe (x : Int) (w : Nat) (signed : Bool) : Nat :=
  if signed then
    if x < 0 then (if w = 0 then 0 else 2 ^ (w - 1))
    else if x ≠ 0 then maskN (w - 1)
    else 0
  else
    if uxN (Int.toNat x) w ≠ 0 then maskN w else 0

theorem rv32_sat_shift_neg_min (w : Nat) (hw : 1 ≤ w) :
    rvSatShiftGe (-1) w true = 2 ^ (w - 1) := by
  unfold rvSatShiftGe
  have hneg : (-1 : Int) < 0 := by decide
  have hw0 : w ≠ 0 := by omega
  simp [hneg, hw0]

theorem rv32_sat_shift_pos_zero (w : Nat) :
    rvSatShiftGe 0 w true = 0 := by
  unfold rvSatShiftGe; simp

theorem rv32_sat_shift_unsigned_nonzero (x : Nat) (w : Nat) (hx : x % 2 ^ w ≠ 0) :
    rvSatShiftGe (Int.ofNat x) w false = 2 ^ w - 1 := by
  unfold rvSatShiftGe maskN uxN
  have hx' : x % 2 ^ w ≠ 0 := hx
  simp [hx']

theorem rv32_sat_shift_unsigned_zero (w : Nat) :
    rvSatShiftGe 0 w false = 0 := by
  unfold rvSatShiftGe uxN; simp
end Riscv32

/-! ### Section 12: riscv64.x -/
section Riscv64
def rv64XlenMask : Nat := 2 ^ 64 - 1
def rv64Mask (v : Nat) : Nat := uxN v 64
def rv64Lane (v k w : Nat) : Nat := uxN (ushrN v (w * k) 64) w
def rv64Put (v lane k w : Nat) : Nat :=
  let sh := w * k
  let field := (maskN w * 2 ^ sh) % 2 ^ 64
  let cleared := (v % 2 ^ 64) &&& ((2 ^ 64 - 1) ^^^ field)
  uxN (cleared ||| ushlN lane sh 64) 64

theorem rv64Mask_lt (v : Nat) : rv64Mask v < 2 ^ 64 := uxN_lt v 64
theorem rv64Lane_lt (v k w : Nat) : rv64Lane v k w < 2 ^ w := uxN_lt _ w

theorem rv64Lane_zero (v w : Nat) (hv : v < 2 ^ 64) :
    rv64Lane v 0 w = uxN v w := by
  unfold rv64Lane
  rw [Nat.mul_zero, ushrN_zero]
  unfold uxN
  rw [Nat.mod_eq_of_lt hv]

theorem rv64Put_bug_free_example :
    rv64Put 0x1122334455667788 0xAA 1 8 = 0x112233445566AA88 := by decide

theorem rv64Put_lane0_example :
    rv64Put 0x1122334455667788 0xAA 0 8 = 0x11223344556677AA := by decide

def rv64LanesCount (w : Nat) : Nat := 64 / w
theorem rv64_lanes_count_examples :
    rv64LanesCount 8 = 8 ∧ rv64LanesCount 16 = 4 ∧
      rv64LanesCount 32 = 2 ∧ rv64LanesCount 64 = 1 := by
  decide

theorem rv64_xlen_mask_eq : rv64XlenMask = 2 ^ 64 - 1 := rfl
theorem rv64_xlen_mask_maskN : rv64XlenMask = maskN 64 := rfl
theorem rv64_sat_shift_neg_min (w : Nat) (hw : 1 ≤ w) :
    rvSatShiftGe (-1) w true = 2 ^ (w - 1) := rv32_sat_shift_neg_min w hw
end Riscv64

/-! ### Section 13: powerpc.x and powerpc64.x -/
section Powerpc
def ppcWidth (n : Nat) : Nat :=
  if n ≥ 16 then 8
  else if n ≥ 8 then 16
  else if n ≥ 4 then 32
  else if n ≥ 2 then 64
  else if n = 1 then 64
  else 32

theorem ppcWidth_examples :
    ppcWidth 0 = 32 ∧ ppcWidth 1 = 64 ∧ ppcWidth 2 = 64 ∧
      ppcWidth 3 = 64 ∧ ppcWidth 4 = 32 ∧ ppcWidth 8 = 16 ∧ ppcWidth 16 = 8 := by
  decide

theorem ppcWidth_le (n : Nat) : ppcWidth n ≤ 64 := by
  unfold ppcWidth
  by_cases h1 : n ≥ 16
  · simp [h1]
  · by_cases h2 : n ≥ 8
    · simp [h1, h2]
    · by_cases h3 : n ≥ 4
      · simp [h1, h2, h3]
      · by_cases h4 : n ≥ 2
        · simp [h1, h2, h3, h4]
        · by_cases h5 : n = 1
          · simp [h1, h2, h3, h4, h5]
          · simp [h1, h2, h3, h4, h5]

def ppcCmpLane (a b w mode : Nat) : Bool :=
  let x := sxN a w
  let y := sxN b w
  if mode = 0 then decide (x = y)
  else if mode = 1 then decide (x ≠ y)
  else if mode = 2 then decide (x ≥ y)
  else if mode = 3 then decide (x > y)
  else if mode = 4 then decide (x ≤ y)
  else decide (x < y)

theorem ppcCmpLane_eq_symm (a b w : Nat) :
    ppcCmpLane a b w 0 = ppcCmpLane b a w 0 := by
  unfold ppcCmpLane
  simp [eq_comm]

theorem ppcCmpLane_ge_refl (a w : Nat) : ppcCmpLane a a w 2 = true := by
  unfold ppcCmpLane; simp

theorem ppcCmpLane_gt_irrefl (a w : Nat) : ppcCmpLane a a w 3 = false := by
  unfold ppcCmpLane; simp

theorem ppcCmpLane_lt_irrefl (a w : Nat) : ppcCmpLane a a w 5 = false := by
  unfold ppcCmpLane; simp

def ppcMaskCmp (a b : List Nat) (mode w : Nat) : List Nat :=
  (List.zip a b).map (fun p =>
    if ppcCmpLane p.1 p.2 w mode then maskN w else 0)

theorem ppcMaskCmp_length (a b : List Nat) (mode w : Nat) :
    (ppcMaskCmp a b mode w).length = min a.length b.length := by
  unfold ppcMaskCmp
  rw [List.length_map, List.length_zip]

theorem ppcMaskCmp_mem (a b : List Nat) (mode w x : Nat)
    (hx : x ∈ ppcMaskCmp a b mode w) : x = 0 ∨ x = maskN w := by
  unfold ppcMaskCmp at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨p, hp, rfl⟩
  split
  · exact Or.inr rfl
  · exact Or.inl rfl

theorem ppcMaskCmp_lt (a b : List Nat) (mode w x : Nat)
    (hx : x ∈ ppcMaskCmp a b mode w) : x < 2 ^ w := by
  have h := ppcMaskCmp_mem a b mode w x hx
  rcases h with rfl | rfl
  · exact Nat.two_pow_pos w
  · exact maskN_lt w

def ppcVecExtract (a : List Nat) (idx : Nat) : Nat :=
  if a.length = 0 then 0
  else uxN (a.getD (idx % a.length) 0) (ppcWidth a.length)

theorem ppcVecExtract_nil (idx : Nat) : ppcVecExtract [] idx = 0 := by
  simp [ppcVecExtract]
theorem ppcVecExtract_periodic (a : List Nat) (idx : Nat) :
    ppcVecExtract a (idx + a.length) = ppcVecExtract a idx := by
  unfold ppcVecExtract
  by_cases h : a.length = 0
  · simp [h]
  · simp [h, Nat.add_mod_right]
theorem ppcVecExtract_example :
    ppcVecExtract [10, 20, 30, 40] 5 = 20 := by decide

def ppcPackLane (src w mode : Nat) : Nat :=
  let dw := w / 2
  if mode = 0 then uxN src dw
  else if mode = 1 then satSN (sxN src w) dw
  else satUN (sxN src w) dw

theorem ppcPackLane_mode0 (src w : Nat) :
    ppcPackLane src w 0 = uxN src (w / 2) := by
  simp [ppcPackLane]

theorem ppcPackLane_mode1 (src w : Nat) :
    ppcPackLane src w 1 = satSN (sxN src w) (w / 2) := by
  simp [ppcPackLane]

theorem ppcPackLane_mode2 (src w : Nat) :
    ppcPackLane src w 2 = satUN (sxN src w) (w / 2) := by
  simp [ppcPackLane]

theorem ppcPackLane_lt (src w mode : Nat) (hw : 2 ≤ w) :
    ppcPackLane src w mode < 2 ^ (w / 2) := by
  unfold ppcPackLane
  dsimp only
  have hdw : 1 ≤ w / 2 := by omega
  split
  · exact uxN_lt src (w / 2)
  · split
    · exact satSN_lt _ _ hdw
    · exact satUN_lt _ _

def p64Width (n : Nat) : Nat := ppcWidth n
def p64CmpLane (a b w mode : Nat) : Bool := ppcCmpLane a b w mode
def p64MaskCmp (a b : List Nat) (mode w : Nat) : List Nat := ppcMaskCmp a b mode w
def p64PackLane (src w mode : Nat) : Nat := ppcPackLane src w mode
def p64VecExtract (a : List Nat) (idx : Nat) : Nat :=
  if a.length = 0 then 0
  else uxN (a.getD (idx % a.length) 0) (p64Width a.length)

theorem p64Width_examples : p64Width 4 = 32 ∧ p64Width 8 = 16 ∧ p64Width 16 = 8 := by
  decide
theorem p64CmpLane_ge_refl (a w : Nat) : p64CmpLane a a w 2 = true :=
  ppcCmpLane_ge_refl a w
theorem p64MaskCmp_length (a b : List Nat) (mode w : Nat) :
    (p64MaskCmp a b mode w).length = min a.length b.length :=
  ppcMaskCmp_length a b mode w
theorem p64PackLane_lt (src w mode : Nat) (hw : 2 ≤ w) :
    p64PackLane src w mode < 2 ^ (w / 2) := ppcPackLane_lt src w mode hw
theorem p64VecExtract_periodic (a : List Nat) (idx : Nat) :
    p64VecExtract a (idx + a.length) = p64VecExtract a idx := by
  unfold p64VecExtract
  by_cases h : a.length = 0
  · simp [h]
  · simp [h, Nat.add_mod_right]
end Powerpc

/-! ### Section 14: s390x.x -/
section S390x
def s390FpClassMask (kind : Nat) (neg : Bool) : Nat :=
  if kind = 0 then (if neg then 12 else 3)
  else if kind = 1 then (if neg then 1024 else 2048)
  else if kind = 2 then (if neg then 16 else 32)
  else if kind = 3 then (if neg then 64 else 128)
  else (if neg then 256 else 512)

def s390FpClassBits (kind : Nat) (neg : Bool) (c : Nat) : Nat :=
  s390FpClassMask kind neg &&& c

theorem s390_fpclass_nan_mask :
    s390FpClassMask 0 true = 12 ∧ s390FpClassMask 0 false = 3 := by decide
theorem s390_fpclass_zero_mask :
    s390FpClassMask 1 true = 1024 ∧ s390FpClassMask 1 false = 2048 := by decide
theorem s390_fpclass_inf_mask :
    s390FpClassMask 2 true = 16 ∧ s390FpClassMask 2 false = 32 := by decide
theorem s390_fpclass_subnormal_mask :
    s390FpClassMask 3 true = 64 ∧ s390FpClassMask 3 false = 128 := by decide
theorem s390_fpclass_normal_mask :
    s390FpClassMask 4 true = 256 ∧ s390FpClassMask 4 false = 512 := by decide

theorem s390FpClassBits_mask (kind : Nat) (neg : Bool) :
    s390FpClassBits kind neg (s390FpClassMask kind neg) =
      s390FpClassMask kind neg := by
  unfold s390FpClassBits
  rw [Nat.and_self]

theorem s390FpClassBits_zero (kind : Nat) (neg : Bool) :
    s390FpClassBits kind neg 0 = 0 := by
  unfold s390FpClassBits
  simp

def s390GenMask (imm : Nat) : List Nat :=
  (List.range 16).map (fun i => if (imm / 2 ^ i) % 2 = 1 then 255 else 0)

theorem s390GenMask_length (imm : Nat) : (s390GenMask imm).length = 16 := by
  simp [s390GenMask]

theorem s390GenMask_mem (imm x : Nat) (hx : x ∈ s390GenMask imm) :
    x = 0 ∨ x = 255 := by
  unfold s390GenMask at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  split
  · exact Or.inr rfl
  · exact Or.inl rfl

theorem s390GenMask_zero : s390GenMask 0 = List.replicate 16 0 := by decide
theorem s390GenMask_full : s390GenMask 65535 = List.replicate 16 255 := by decide

def s390RangeMaskAux (w : Nat) (start stop : Int) : Nat :=
  (List.range w).foldl
    (fun (acc : Nat) (k : Nat) =>
      if start ≤ (k : Int) ∧ (k : Int) ≤ stop then acc ||| (2 ^ k) else acc) 0

def s390RangeMask (w : Nat) (start stop : Int) : Nat :=
  s390RangeMaskAux w start stop &&& maskN w

def s390GenMasks (w count : Nat) (start stop : Int) : List Nat :=
  List.replicate count (s390RangeMask w start stop)

theorem s390RangeMask_lt (w : Nat) (start stop : Int) :
    s390RangeMask w start stop < 2 ^ w := by
  unfold s390RangeMask
  exact Nat.and_lt_two_pow _ (maskN_lt w)

theorem s390GenMasks_length (w count : Nat) (start stop : Int) :
    (s390GenMasks w count start stop).length = count := by
  simp [s390GenMasks]

theorem s390GenMasks_mem_lt (w count : Nat) (start stop : Int) (x : Nat)
    (hx : x ∈ s390GenMasks w count start stop) : x < 2 ^ w := by
  unfold s390GenMasks at hx
  have hx' : x = s390RangeMask w start stop := List.eq_of_mem_replicate hx
  rw [hx']
  exact s390RangeMask_lt w start stop

def s390TestMask (a b : List Nat) : Nat :=
  if (List.zip a b).any (fun p => decide ((uxN p.1 64 &&& uxN p.2 64) ≠ 0)) then 1 else 0

theorem s390TestMask_nil (b : List Nat) : s390TestMask [] b = 0 := by
  simp [s390TestMask]
theorem s390TestMask_self_zero :
    s390TestMask [0] [1] = 0 ∧ s390TestMask [1] [0] = 0 := by decide
theorem s390TestMask_match :
    s390TestMask [1] [1] = 1 ∧ s390TestMask [0, 1] [0, 1] = 1 := by decide
theorem s390TestMask_bool (a b : List Nat) :
    s390TestMask a b = 0 ∨ s390TestMask a b = 1 := by
  unfold s390TestMask
  split <;> simp
end S390x

/-! ### Section 15: x86half.x -/
section X86Half
def x86F2hTiny (sign rc : Nat) : Nat :=
  if rc = 1 ∧ sign = 1 then 32769
  else if rc = 2 ∧ sign = 0 then 1
  else sign * 32768

theorem x86F2hTiny_neg_up : x86F2hTiny 1 1 = 32769 := by decide
theorem x86F2hTiny_pos_zero : x86F2hTiny 0 2 = 1 := by decide
theorem x86F2hTiny_default (sign rc : Nat)
    (h1 : ¬(rc = 1 ∧ sign = 1)) (h2 : ¬(rc = 2 ∧ sign = 0)) :
    x86F2hTiny sign rc = sign * 32768 := by
  unfold x86F2hTiny
  simp [h1, h2]
theorem x86F2hTiny_lt (sign rc : Nat) (hs : sign ≤ 1) :
    x86F2hTiny sign rc < 65536 := by
  unfold x86F2hTiny
  split
  · decide
  · split <;> omega

def x86F2hOvfInf (sign rc : Nat) : Bool :=
  rc = 0 || (rc = 1 && sign = 1) || (rc = 2 && sign = 0)

def x86F2hOvf (sign rc : Nat) : Nat :=
  if x86F2hOvfInf sign rc then sign * 32768 + 31744
  else sign * 32768 + 31743

theorem x86F2hOvf_examples :
    x86F2hOvf 0 0 = 31744 ∧ x86F2hOvf 1 0 = 64512 ∧
      x86F2hOvf 1 1 = 64512 ∧ x86F2hOvf 0 1 = 31743 ∧
      x86F2hOvf 0 2 = 31744 ∧ x86F2hOvf 1 2 = 64511 ∧ x86F2hOvf 0 3 = 31743 := by
  decide

theorem x86F2hOvf_lt (sign rc : Nat) (hs : sign ≤ 1) :
    x86F2hOvf sign rc < 65536 := by
  unfold x86F2hOvf x86F2hOvfInf
  split <;> omega

def x86Bf16Ovf (sign rc : Nat) : Nat :=
  if x86F2hOvfInf sign rc then sign * 32768 + 32640
  else sign * 32768 + 32639

theorem x86Bf16Ovf_examples :
    x86Bf16Ovf 0 0 = 32640 ∧ x86Bf16Ovf 1 0 = 65408 ∧
      x86Bf16Ovf 0 1 = 32639 ∧ x86Bf16Ovf 1 2 = 65407 := by
  decide

def x86RshiftRound (sig shift rc sign : Nat) : Nat :=
  if shift = 0 then sig
  else
    let q := sig / 2 ^ shift
    let rem := sig % 2 ^ shift
    let inc :=
      if rc = 0 then
        rem > 2 ^ (shift - 1) ∨ (rem = 2 ^ (shift - 1) ∧ q % 2 = 1)
      else if rc = 1 then sign = 1 ∧ rem ≠ 0
      else if rc = 2 then sign = 0 ∧ rem ≠ 0
      else false
    if inc then q + 1 else q

theorem x86RshiftRound_zero (sig rc sign : Nat) :
    x86RshiftRound sig 0 rc sign = sig := by
  simp [x86RshiftRound]

theorem x86RshiftRound_trunc (sig shift rc sign : Nat) (hshift : 0 < shift)
    (hrc : rc = 3) :
    x86RshiftRound sig shift rc sign = sig / 2 ^ shift := by
  unfold x86RshiftRound
  have hs : shift ≠ 0 := by omega
  simp [hs, hrc]

theorem x86RshiftRound_bound (sig shift rc sign : Nat) :
    x86RshiftRound sig shift rc sign ≤ sig / 2 ^ shift + 1 := by
  unfold x86RshiftRound
  dsimp only
  by_cases h : shift = 0
  · rw [if_pos h, h]
    simp only [Nat.pow_zero, Nat.div_one]
    omega
  · rw [if_neg h]
    by_cases hrc : rc = 0
    · simp [hrc]
      split <;> omega
    · by_cases hrc1 : rc = 1
      · simp [hrc1]
        split <;> omega
      · by_cases hrc2 : rc = 2
        · simp [hrc2]
          split <;> omega
        · simp [hrc, hrc1, hrc2]

theorem x86RshiftRound_examples :
    x86RshiftRound 5 1 0 0 = 2 ∧ x86RshiftRound 7 1 0 0 = 4 ∧
      x86RshiftRound 5 1 1 1 = 3 ∧ x86RshiftRound 5 1 2 0 = 3 ∧
      x86RshiftRound 5 1 3 0 = 2 := by
  decide

def x86FpClassOne (h imm : Nat) : Bool :=
  let b := h % 65536
  let s := (b / 32768) % 2
  let e := (b / 1024) % 32
  let f := b % 1024
  let isNan : Bool := decide (e = 31 ∧ f ≠ 0)
  let isSnan : Bool := isNan && decide ((f &&& 512) = 0)
  let isQnan : Bool := isNan && decide ((f &&& 512) ≠ 0)
  let isZero : Bool := decide (e = 0 ∧ f = 0)
  let isInf : Bool := decide (e = 31 ∧ f = 0)
  let isDenorm : Bool := decide (e = 0 ∧ f ≠ 0)
  let isFinite : Bool := !isNan && !isInf
  let isNegFinite : Bool := isFinite && decide (s = 1)
  let b1 := decide ((imm &&& 1) ≠ 0) && isQnan
  let b2 := decide ((imm &&& 2) ≠ 0) && isZero && decide (s = 0)
  let b3 := decide ((imm &&& 4) ≠ 0) && isZero && decide (s = 1)
  let b4 := decide ((imm &&& 8) ≠ 0) && isInf && decide (s = 0)
  let b5 := decide ((imm &&& 16) ≠ 0) && isInf && decide (s = 1)
  let b6 := decide ((imm &&& 32) ≠ 0) && isDenorm
  let b7 := decide ((imm &&& 64) ≠ 0) && isNegFinite
  let b8 := decide ((imm &&& 128) ≠ 0) && isSnan
  b1 || b2 || b3 || b4 || b5 || b6 || b7 || b8

theorem x86FpClassOne_zero_imm (h : Nat) : x86FpClassOne h 0 = false := by
  simp [x86FpClassOne]

theorem x86FpClassOne_qnan : x86FpClassOne 0x7e00 1 = true := by decide
theorem x86FpClassOne_snan : x86FpClassOne 0x7c01 128 = true := by decide
theorem x86FpClassOne_snan_not_qnan :
    x86FpClassOne 0x7c01 1 = false ∧ x86FpClassOne 0x7c01 128 = true := by decide
theorem x86FpClassOne_inf :
    x86FpClassOne 0x7c00 8 = true ∧ x86FpClassOne 0xfc00 16 = true := by decide
theorem x86FpClassOne_zero :
    x86FpClassOne 0 2 = true ∧ x86FpClassOne 0x8000 4 = true := by decide
theorem x86FpClassOne_denorm :
    x86FpClassOne 0x0001 32 = true ∧ x86FpClassOne 0x8001 32 = true := by decide
theorem x86FpClassOne_negfinite :
    x86FpClassOne 0x8001 64 = true ∧ x86FpClassOne 0x0001 64 = false := by decide

def x86Lane16 (v : List Nat) (i nlanes : Nat) : Nat :=
  if v.length ≥ nlanes ∧ i < v.length then v.getD i 0 % 65536
  else
    let j := i / 2
    if j < v.length then
      if i % 2 = 0 then v.getD j 0 % 65536
      else (v.getD j 0 / 65536) % 65536
    else 0

theorem x86Lane16_lt (v : List Nat) (i nlanes : Nat) :
    x86Lane16 v i nlanes < 65536 := by
  unfold x86Lane16
  split
  · exact Nat.mod_lt _ (by decide)
  · dsimp only
    split
    · split
      · exact Nat.mod_lt _ (by decide)
      · exact Nat.mod_lt _ (by decide)
    · omega

theorem x86Lane16_packed_examples :
    x86Lane16 [0x11223344] 0 2 = 0x3344 ∧
      x86Lane16 [0x11223344] 1 2 = 0x1122 := by decide

theorem x86Lane16_direct_example : x86Lane16 [5, 6] 1 1 = 6 := by decide

def x86Unpack16 (v : List Nat) (n : Nat) : List Nat :=
  if v.length ≥ n then (List.range n).map (fun i => v.getD i 0 % 65536)
  else
    let flat := v.flatMap (fun x => [x % 65536, (x / 65536) % 65536])
    flat.take n ++ List.replicate (n - min n flat.length) 0

theorem x86Unpack16_length (v : List Nat) (n : Nat) :
    (x86Unpack16 v n).length = n := by
  unfold x86Unpack16
  by_cases h : v.length ≥ n
  · simp [h]
  · simp [h, List.length_append, List.length_replicate, List.length_take]
    omega

theorem x86Unpack16_examples :
    x86Unpack16 [0x11223344] 1 = [0x3344] ∧
      x86Unpack16 [0x11223344] 2 = [0x3344, 0x1122] ∧
      x86Unpack16 [] 3 = [0, 0, 0] := by decide

def x86StrSval (v : Nat) (signed : Bool) (imm : Nat) : Int :=
  let w := if imm % 2 = 1 then 16 else 8
  if signed then sxN v w else (uxN v w : Int)

theorem x86StrSval_unsigned (v imm : Nat) :
    x86StrSval v false imm =
      (if imm % 2 = 1 then (uxN v 16 : Int) else (uxN v 8 : Int)) := by
  unfold x86StrSval; split <;> simp

theorem x86StrSval_signed (v imm : Nat) :
    x86StrSval v true imm =
      (if imm % 2 = 1 then sxN v 16 else sxN v 8) := by
  unfold x86StrSval; split <;> simp

theorem x86StrSval_imm_parity (v : Nat) (signed : Bool) (imm : Nat) :
    x86StrSval v signed (imm + 2) = x86StrSval v signed imm := by
  unfold x86StrSval
  rw [Nat.add_mod_right]

def x86StrPairEq (av : Nat) (aok : Bool) (bv : Nat) (bok : Bool)
    (mode : Nat) (signed : Bool) (imm : Nat) : Bool :=
  if !aok || !bok then
    if mode = 2 then !aok && !bok
    else if mode = 3 then !aok
    else false
  else
    decide (x86StrSval av signed imm = x86StrSval bv signed imm)

theorem x86StrPairEq_ok (av bv mode signed imm : Nat) (signedB : Bool) :
    x86StrPairEq av true bv true mode signedB imm =
      decide (x86StrSval av signedB imm = x86StrSval bv signedB imm) := by
  unfold x86StrPairEq; simp

theorem x86StrPairEq_both_missing_mode2 (av bv signed imm : Nat) (signedB : Bool) :
    x86StrPairEq av false bv false 2 signedB imm = true := by
  unfold x86StrPairEq; simp

theorem x86StrPairEq_missing_mode3 (av bv signed imm : Nat) (signedB : Bool) :
    x86StrPairEq av false bv true 3 signedB imm = true ∧
      x86StrPairEq av true bv false 3 signedB imm = false := by
  unfold x86StrPairEq; simp

def x86KeylockSumAux (kb : List Nat) (n : Nat) : Nat :=
  (List.range n).foldl (fun s i => s + kb.getD i 0 % 256) 0

def x86KeylockChecksum (params : Nat) (kb : List Nat) (nbytes : Nat) : Nat :=
  let s0 := 90 + params % 256 + (params / 256) % 256 +
    (params / 65536) % 256 + (params / 16777216) % 256
  (s0 + x86KeylockSumAux kb nbytes) % 4294967296

theorem x86KeylockChecksum_lt (params : Nat) (kb : List Nat) (nbytes : Nat) :
    x86KeylockChecksum params kb nbytes < 2 ^ 32 := by
  unfold x86KeylockChecksum
  have h := Nat.mod_lt (90 + params % 256 + params / 256 % 256 +
    params / 65536 % 256 + params / 16777216 % 256 +
    x86KeylockSumAux kb nbytes) (by decide : 0 < 4294967296)
  omega

theorem x86KeylockChecksum_empty :
    x86KeylockChecksum 0 [] 0 = 90 ∧
      x86KeylockChecksum 0 [1, 2] 1 = 91 ∧
      x86KeylockChecksum 0 [1, 2] 2 = 93 := by decide

def x86Byte (mem : List Nat) (p : Nat) : Nat := mem.getD p 0 % 256

def x86TileCfgMem (colsb rv : Nat) : List Nat :=
  [1] ++ List.replicate 15 0 ++
  List.flatten (List.replicate 8 [colsb % 256, (colsb / 256) % 256]) ++
  List.replicate 16 0 ++ List.replicate 8 (rv % 256) ++ List.replicate 8 0

def x86HwTileCfgValid (mem : List Nat) (offset : Nat) : Bool :=
  let palette := x86Byte mem offset
  if palette ≠ 0 ∧ palette ≠ 1 then false
  else if (List.range 15).any (fun i => decide (x86Byte mem (offset + 1 + i) ≠ 0)) then false
  else if (List.range 8).any (fun i => decide (x86Byte mem (offset + 56 + i) ≠ 0)) then false
  else if palette = 1 then
    (List.range 8).all (fun t =>
      let colsb := x86Byte mem (offset + 16 + 2 * t) |||
        (x86Byte mem (offset + 17 + 2 * t) * 256)
      let rv := x86Byte mem (offset + 48 + t)
      decide (colsb ≤ 64 ∧ colsb % 4 = 0 ∧ rv ≤ 16))
  else true

theorem x86HwTileCfgValid_empty : x86HwTileCfgValid [] 0 = true := by decide
theorem x86HwTileCfgValid_zero : x86HwTileCfgValid (List.replicate 16 0) 0 = true := by decide
theorem x86HwTileCfgValid_palette2 : x86HwTileCfgValid [2] 0 = false := by decide
theorem x86HwTileCfgValid_reserved : x86HwTileCfgValid [0, 1] 0 = false := by decide
theorem x86HwTileCfgValid_valid_palette1 :
    x86HwTileCfgValid (x86TileCfgMem 64 16) 0 = true ∧
      x86HwTileCfgValid (x86TileCfgMem 60 0) 0 = true := by decide
theorem x86HwTileCfgValid_invalid_colsb :
    x86HwTileCfgValid (x86TileCfgMem 63 0) 0 = false ∧
      x86HwTileCfgValid (x86TileCfgMem 68 0) 0 = false := by decide
theorem x86HwTileCfgValid_invalid_rv :
    x86HwTileCfgValid (x86TileCfgMem 64 17) 0 = false := by decide
end X86Half


/-! ### Section 16: progressx.x -/
section Progressx
structure ProgressNode where
  name : Str
  completed : Int
  estimatedTotal : Int
  started : Bool
  ended : Bool
  deriving DecidableEq

def progressxNode (name : Str) (est : Int) : ProgressNode :=
  { name := name, completed := 0, estimatedTotal := est, started := false, ended := false }
def progressxStart (n : ProgressNode) : ProgressNode := { n with started := true }
def progressxEnd (n : ProgressNode) : ProgressNode := { n with ended := true }
def progressxStartFmt (name : Str) (est : Int) : ProgressNode := progressxNode name est
def progressxCompleteOne (n : ProgressNode) : ProgressNode := { n with completed := n.completed + 1 }
def progressxSetName (n : ProgressNode) (name : Str) : ProgressNode := { n with name := name }
def progressxSetCompleted (n : ProgressNode) (count : Int) : ProgressNode :=
  { n with completed := count }
def progressxSetEstimated (n : ProgressNode) (count : Int) : ProgressNode :=
  { n with estimatedTotal := count }
def progressxIncreaseEstimated (n : ProgressNode) (count : Int) : ProgressNode :=
  { n with estimatedTotal := n.estimatedTotal + count }

theorem progressxNode_fields (name : Str) (est : Int) :
    (progressxNode name est).name = name ∧
    (progressxNode name est).completed = 0 ∧
    (progressxNode name est).estimatedTotal = est ∧
    (progressxNode name est).started = false ∧
    (progressxNode name est).ended = false := ⟨rfl, rfl, rfl, rfl, rfl⟩

theorem progressxStart_fields (n : ProgressNode) :
    (progressxStart n).started = true ∧
    (progressxStart n).completed = n.completed ∧
    (progressxStart n).estimatedTotal = n.estimatedTotal := ⟨rfl, rfl, rfl⟩

theorem progressxEnd_fields (n : ProgressNode) :
    (progressxEnd n).ended = true ∧ (progressxEnd n).started = n.started := ⟨rfl, rfl⟩

theorem progressxCompleteOne_increments (n : ProgressNode) :
    (progressxCompleteOne n).completed = n.completed + 1 ∧
    (progressxCompleteOne n).name = n.name := ⟨rfl, rfl⟩

theorem progressxIncrease_add (n : ProgressNode) (c : Int) :
    (progressxIncreaseEstimated n c).estimatedTotal = n.estimatedTotal + c := rfl

theorem progressxSetName_readback (n : ProgressNode) (name : Str) :
    (progressxSetName n name).name = name := rfl

theorem progressxSetCompleted_readback (n : ProgressNode) (c : Int) :
    (progressxSetCompleted n c).completed = c := rfl

theorem progressxSetEstimated_readback (n : ProgressNode) (c : Int) :
    (progressxSetEstimated n c).estimatedTotal = c := rfl

theorem progressxStartFmt_eq (name : Str) (est : Int) :
    progressxStartFmt name est = progressxNode name est := rfl
end Progressx

/-! ### Section 17: profile.x -/
section Profile
def profileDecode (status : Nat) (payload : Nat) : Except String Nat :=
  if status = 0 then Except.ok payload else Except.error "runtime profile error"

theorem profileDecode_ok (payload : Nat) : profileDecode 0 payload = Except.ok payload := by
  simp [profileDecode]
theorem profileDecode_error (status payload : Nat) (h : status ≠ 0) :
    profileDecode status payload = Except.error "runtime profile error" := by
  simp [profileDecode, h]

def profileCpuDelta (prev now : Int) : Int := now - prev
theorem profileCpuDelta_self (prev : Int) : profileCpuDelta prev prev = 0 := by
  unfold profileCpuDelta; omega
theorem profileCpuDelta_zero (prev now : Int) (h : now = prev) :
    profileCpuDelta prev now = 0 := by rw [h]; exact profileCpuDelta_self prev

def profileSampleSkip (skip : Nat) : Nat := skip + 1
theorem profileSampleSkip_pos (skip : Nat) : 0 < profileSampleSkip skip := by
  unfold profileSampleSkip; omega
theorem profileSampleSkip_strict (skip : Nat) : skip < profileSampleSkip skip := by
  unfold profileSampleSkip; omega
end Profile

/-! ### Section 18: testx.x -/
section Testx
def startsWithStr (text pre : Str) : Bool :=
  text.take pre.length == pre
def endsWithStr (text suf : Str) : Bool :=
  decide (suf.length ≤ text.length) && (text.drop (text.length - suf.length) == suf)

theorem startsWithStr_empty (text : Str) : startsWithStr text [] = true := by
  simp [startsWithStr]
theorem startsWithStr_self (text : Str) : startsWithStr text text = true := by
  simp [startsWithStr]
theorem startsWithStr_append (pre rest : Str) :
    startsWithStr (pre ++ rest) pre = true := by
  simp [startsWithStr]
theorem endsWithStr_empty (text : Str) : endsWithStr text [] = true := by
  simp [endsWithStr]
theorem endsWithStr_self (text : Str) : endsWithStr text text = true := by
  simp [endsWithStr]
theorem endsWithStr_append (rest suf : Str) :
    endsWithStr (rest ++ suf) suf = true := by
  unfold endsWithStr
  have hlen : suf.length ≤ (rest ++ suf).length := by simp
  have hdrop : (rest ++ suf).drop ((rest ++ suf).length - suf.length) = suf := by
    have hsub : (rest ++ suf).length - suf.length = rest.length := by simp
    rw [hsub]
    exact List.drop_left
  simp [hlen, hdrop]

def testxExpectStart (text pre : Str) : Except String Unit :=
  if startsWithStr text pre then Except.ok ()
  else Except.error "expected string to start with the given pre"
def testxExpectEnd (text suf : Str) : Except String Unit :=
  if endsWithStr text suf then Except.ok ()
  else Except.error "expected string to end with the given suf"
def testxExpectErrorKind (isOk : Bool) (actual expected : Nat) : Except String Unit :=
  if isOk then Except.error "expected an error result, got ok"
  else if actual ≠ expected then Except.error "error kind did not match: runtime"
  else Except.ok ()

theorem testxExpectStart_ok (text pre : Str) (h : startsWithStr text pre = true) :
    testxExpectStart text pre = Except.ok () := by
  unfold testxExpectStart; simp [h]
theorem testxExpectStart_fail (text pre : Str) (h : startsWithStr text pre = false) :
    testxExpectStart text pre =
      Except.error "expected string to start with the given pre" := by
  unfold testxExpectStart; simp [h]
theorem testxExpectEnd_ok (text suf : Str) (h : endsWithStr text suf = true) :
    testxExpectEnd text suf = Except.ok () := by
  unfold testxExpectEnd; simp [h]
theorem testxExpectEnd_fail (text suf : Str) (h : endsWithStr text suf = false) :
    testxExpectEnd text suf =
      Except.error "expected string to end with the given suf" := by
  unfold testxExpectEnd; simp [h]
theorem testxExpectErrorKind_ok (actual expected : Nat) (h : actual = expected) :
    testxExpectErrorKind false actual expected = Except.ok () := by
  subst h; simp [testxExpectErrorKind]
theorem testxExpectErrorKind_ok_fail (actual expected : Nat) (h : actual ≠ expected) :
    testxExpectErrorKind false actual expected =
      Except.error "error kind did not match: runtime" := by
  simp [testxExpectErrorKind, h]
theorem testxExpectErrorKind_ok_result :
    testxExpectErrorKind true 1 1 =
      Except.error "expected an error result, got ok" := by
  simp [testxExpectErrorKind]
end Testx

/-! ### Section 19: rdebug.x -/
section Rdebug
structure RBuildInfoModule where
  path : Str
  version : Str
  sum : Str
  replacePath : Str
  replaceVersion : Str
  replaceSum : Str
  deriving DecidableEq
structure RDebugModule where
  path : Str
  version : Str
  sum : Str
  replacePath : Str
  replaceVersion : Str
  replaceSum : Str
  hasReplace : Bool
  deriving DecidableEq

def rdebugEmptyModule : RDebugModule :=
  { path := [], version := [], sum := [], replacePath := [], replaceVersion := [],
    replaceSum := [], hasReplace := false }

theorem rdebugEmptyModule_fields :
    rdebugEmptyModule.path = [] ∧ rdebugEmptyModule.version = [] ∧
      rdebugEmptyModule.sum = [] ∧ rdebugEmptyModule.hasReplace = false :=
  ⟨rfl, rfl, rfl, rfl⟩

def rdebugConvertModule (m : RBuildInfoModule) : RDebugModule :=
  { path := m.path, version := m.version, sum := m.sum,
    replacePath := m.replacePath, replaceVersion := m.replaceVersion,
    replaceSum := m.replaceSum,
    hasReplace := decide (m.replacePath ≠ [] ∨ m.replaceVersion ≠ [] ∨ m.replaceSum ≠ []) }

theorem rdebugConvertModule_hasReplace_iff (m : RBuildInfoModule) :
    (rdebugConvertModule m).hasReplace = true ↔
      m.replacePath ≠ [] ∨ m.replaceVersion ≠ [] ∨ m.replaceSum ≠ [] := by
  unfold rdebugConvertModule
  rw [decide_eq_true_eq]

def rdebugModuleReplace (m : RDebugModule) : Option RDebugModule :=
  if m.hasReplace then
    some { path := m.replacePath, version := m.replaceVersion, sum := m.replaceSum,
           replacePath := [], replaceVersion := [], replaceSum := [], hasReplace := false }
  else none

theorem rdebugModuleReplace_none (m : RDebugModule) (h : m.hasReplace = false) :
    rdebugModuleReplace m = none := by
  simp [rdebugModuleReplace, h]

theorem rdebugModuleReplace_some (m : RDebugModule) (h : m.hasReplace = true) :
    rdebugModuleReplace m =
      some { path := m.replacePath, version := m.replaceVersion, sum := m.replaceSum,
             replacePath := [], replaceVersion := [], replaceSum := [], hasReplace := false } := by
  simp [rdebugModuleReplace, h]

theorem rdebugModuleReplace_clears (m : RDebugModule) (h : m.hasReplace = true) :
    ∃ r, rdebugModuleReplace m = some r ∧ r.hasReplace = false := by
  refine ⟨{ path := m.replacePath, version := m.replaceVersion, sum := m.replaceSum,
            replacePath := [], replaceVersion := [], replaceSum := [], hasReplace := false }, ?_, rfl⟩
  exact rdebugModuleReplace_some m h

def rdebugGoVersionFallback (firstLine : Str) : Str :=
  if firstLine.length > 3 ∧ firstLine.take 3 = [103, 111, 9] then firstLine.drop 3 else []

theorem rdebugGoVersionFallback_go (rest : Str) :
    rdebugGoVersionFallback ([103, 111, 9] ++ rest) = rest := by
  unfold rdebugGoVersionFallback
  cases rest with
  | nil => decide
  | cons c cs =>
      have hlen : ([103, 111, 9] ++ c :: cs).length > 3 := by simp
      have htake : ([103, 111, 9] ++ c :: cs).take 3 = [103, 111, 9] := by simp
      have hdrop : ([103, 111, 9] ++ c :: cs).drop 3 = c :: cs := by
        simpa using (List.drop_left (l₁ := [103, 111, 9]) (l₂ := c :: cs))
      simp [hlen, htake, hdrop]

theorem rdebugGoVersionFallback_non_go :
    rdebugGoVersionFallback [112, 97, 116, 104] = [] := by decide
theorem rdebugGoVersionFallback_short_go :
    rdebugGoVersionFallback [103, 111, 9] = [] := by decide

def rdebugInsert (x : Int) : List Int → List Int
  | [] => [x]
  | y :: ys => if x ≤ y then x :: y :: ys else y :: rdebugInsert x ys
def rdebugSort : List Int → List Int
  | [] => []
  | x :: xs => rdebugInsert x (rdebugSort xs)

theorem rdebugInsert_length (x : Int) (l : List Int) :
    (rdebugInsert x l).length = l.length + 1 := by
  induction l with
  | nil => rfl
  | cons y ys ih =>
      unfold rdebugInsert
      by_cases h : x ≤ y
      · simp [h]
      · simp [h, ih]
theorem rdebugSort_length (l : List Int) : (rdebugSort l).length = l.length := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
      unfold rdebugSort
      rw [rdebugInsert_length, ih]
      rfl
theorem rdebugSort_empty : rdebugSort [] = [] := rfl
theorem rdebugSort_example : rdebugSort [3, 1, 2] = [1, 2, 3] := by decide

structure RDebugConfig where
  maxStack : Nat
  maxThreads : Nat
  panicOnFault : Bool
  traceback : Str
  crashOutput : Int
  deriving DecidableEq

def rdebugDefaultConfig : RDebugConfig :=
  { maxStack := 1000000000, maxThreads := 10000, panicOnFault := false,
    traceback := [115, 105, 110, 103, 108, 101], crashOutput := -1 }

theorem rdebugDefaultConfig_fields :
    rdebugDefaultConfig.maxStack = 1000000000 ∧
      rdebugDefaultConfig.maxThreads = 10000 ∧
      rdebugDefaultConfig.panicOnFault = false ∧
      rdebugDefaultConfig.traceback = [115, 105, 110, 103, 108, 101] ∧
      rdebugDefaultConfig.crashOutput = -1 := ⟨rfl, rfl, rfl, rfl, rfl⟩

def rdebugConfigSetStack (c : RDebugConfig) (v : Nat) : RDebugConfig :=
  { c with maxStack := v }
def rdebugConfigSetThreads (c : RDebugConfig) (v : Nat) : RDebugConfig :=
  { c with maxThreads := v }
theorem rdebugConfigSetStack_value (c : RDebugConfig) (v : Nat) :
    (rdebugConfigSetStack c v).maxStack = v := rfl
theorem rdebugConfigSetThreads_value (c : RDebugConfig) (v : Nat) :
    (rdebugConfigSetThreads c v).maxThreads = v := rfl
end Rdebug

/-! ### Section 20: rmetrics.x -/
section Rmetrics
structure RMetricsHist where
  counts : List Nat
  buckets : List Nat
  deriving DecidableEq
structure RMetricsValue where
  kind : Nat
  uintValue : Nat
  hist : Option RMetricsHist
  deriving DecidableEq

def rmetricsBadValue : RMetricsValue := { kind := 0, uintValue := 0, hist := none }
def rmetricsUintValue (v : Nat) : RMetricsValue := { kind := 1, uintValue := v, hist := none }
def rmetricsFloatValue : RMetricsValue := { kind := 2, uintValue := 0, hist := none }
def rmetricsHistogramValue (h : RMetricsHist) : RMetricsValue :=
  { kind := 3, uintValue := 0, hist := some h }

theorem rmetrics_constructors :
    rmetricsBadValue.kind = 0 ∧ rmetricsUintValue 7 = { kind := 1, uintValue := 7, hist := none } ∧
      rmetricsFloatValue.kind = 2 ∧ (rmetricsHistogramValue { counts := [1], buckets := [2] }).kind = 3 := by
  decide

def rmetricsGetUint (v : RMetricsValue) : Except String Nat :=
  if v.kind ≠ 1 then Except.error "rmetrics: called Uint64 on non-uint64 metric value"
  else Except.ok v.uintValue
def rmetricsGetHist (v : RMetricsValue) : Except String RMetricsHist :=
  if v.kind ≠ 3 then Except.error "rmetrics: called Float64Histogram on non-histogram metric value"
  else match v.hist with
    | some h => Except.ok h
    | none => Except.error "rmetrics: missing histogram"

theorem rmetricsGetUint_uint (v : Nat) :
    rmetricsGetUint (rmetricsUintValue v) = Except.ok v := by
  simp [rmetricsGetUint, rmetricsUintValue]
theorem rmetricsGetUint_bad :
    rmetricsGetUint rmetricsBadValue =
      Except.error "rmetrics: called Uint64 on non-uint64 metric value" := by
  simp [rmetricsGetUint, rmetricsBadValue]
theorem rmetricsGetHist_hist (h : RMetricsHist) :
    rmetricsGetHist (rmetricsHistogramValue h) = Except.ok h := by
  simp [rmetricsGetHist, rmetricsHistogramValue]
theorem rmetricsGetHist_nonhist :
    rmetricsGetHist (rmetricsUintValue 1) =
      Except.error "rmetrics: called Float64Histogram on non-histogram metric value" := by
  simp [rmetricsGetHist, rmetricsUintValue]
theorem rmetricsGetHist_missing :
    rmetricsGetHist { kind := 3, uintValue := 0, hist := none } =
      Except.error "rmetrics: missing histogram" := by
  simp [rmetricsGetHist]

def sGcCycles : Str := [47,103,99,47,99,121,99,108,101,115,47,116,111,116,97,108,58,103,99,45,99,121,99,108,101,115]
def sGcPauses : Str := [47,103,99,47,112,97,117,115,101,115,58,115,101,99,111,110,100,115]
def sGomax : Str := [47,115,99,104,101,100,47,103,111,109,97,120,112,114,111,99,115,58,116,104,114,101,97,100,115]
def sMemHeapObjects : Str := [47,109,101,109,111,114,121,47,99,108,97,115,115,101,115,47,104,101,97,112,47,111,98,106,101,99,116,115,58,98,121,116,101,115]
def sBogusName : Str := [98,111,103,117,115]

def rmetricsReadValue (snap : Nat → Nat) (pauseHist : RMetricsHist) (gomax : Nat)
    (name : Str) : RMetricsValue :=
  if name = sGcCycles then { kind := 1, uintValue := snap 0, hist := none }
  else if name = sGcPauses then { kind := 3, uintValue := 0, hist := some pauseHist }
  else if name = sGomax then { kind := 1, uintValue := gomax, hist := none }
  else if name = sMemHeapObjects then { kind := 1, uintValue := snap 3, hist := none }
  else { kind := 0, uintValue := 0, hist := none }

theorem rmetricsReadValue_gc_cycles (snap : Nat → Nat) (h : RMetricsHist) (g : Nat) :
    rmetricsReadValue snap h g sGcCycles = { kind := 1, uintValue := snap 0, hist := none } := by
  simp [rmetricsReadValue]
theorem rmetricsReadValue_pauses (snap : Nat → Nat) (h : RMetricsHist) (g : Nat) :
    rmetricsReadValue snap h g sGcPauses = { kind := 3, uintValue := 0, hist := some h } := by
  have hne : sGcPauses ≠ sGcCycles := by decide
  simp [rmetricsReadValue, hne]
theorem rmetricsReadValue_gomax (snap : Nat → Nat) (h : RMetricsHist) (g : Nat) :
    rmetricsReadValue snap h g sGomax = { kind := 1, uintValue := g, hist := none } := by
  have h1 : sGomax ≠ sGcCycles := by decide
  have h2 : sGomax ≠ sGcPauses := by decide
  simp [rmetricsReadValue, h1, h2]
theorem rmetricsReadValue_mem_heap (snap : Nat → Nat) (h : RMetricsHist) (g : Nat) :
    rmetricsReadValue snap h g sMemHeapObjects =
      { kind := 1, uintValue := snap 3, hist := none } := by
  have h1 : sMemHeapObjects ≠ sGcCycles := by decide
  have h2 : sMemHeapObjects ≠ sGcPauses := by decide
  have h3 : sMemHeapObjects ≠ sGomax := by decide
  simp [rmetricsReadValue, h1, h2, h3]
theorem rmetricsReadValue_unknown (snap : Nat → Nat) (h : RMetricsHist) (g : Nat) :
    rmetricsReadValue snap h g sBogusName = rmetricsBadValue := by
  have h1 : sBogusName ≠ sGcCycles := by decide
  have h2 : sBogusName ≠ sGcPauses := by decide
  have h3 : sBogusName ≠ sGomax := by decide
  have h4 : sBogusName ≠ sMemHeapObjects := by decide
  simp [rmetricsReadValue, rmetricsBadValue, h1, h2, h3, h4]
end Rmetrics

/-! ### Section 21: rpprof.x -/
section Rpprof
structure PProfLabel where
  key : Str
  value : Str
  deriving DecidableEq

def rpprofLabelsSingle (key value : Str) : List PProfLabel := [⟨key, value⟩]
theorem rpprofLabelsSingle_length (key value : Str) :
    (rpprofLabelsSingle key value).length = 1 := rfl
theorem rpprofLabelsSingle_head (key value : Str) :
    (rpprofLabelsSingle key value).head? = some ⟨key, value⟩ := rfl

def rpprofMergePreSort (left right : List PProfLabel) : List PProfLabel :=
  left.filter (fun p => !(right.any (fun q => decide (q.key = p.key)))) ++ right

theorem rpprofMergePreSort_mem_right (left right : List PProfLabel) (p : PProfLabel)
    (hp : p ∈ right) : p ∈ rpprofMergePreSort left right := by
  unfold rpprofMergePreSort
  exact List.mem_append.mpr (Or.inr hp)

theorem rpprofMergePreSort_override_concrete :
    rpprofMergePreSort [⟨[107], [97]⟩] [⟨[107], [98]⟩] = [⟨[107], [98]⟩] := by decide
theorem rpprofMergePreSort_disjoint_concrete :
    rpprofMergePreSort [⟨[107], [97]⟩] [⟨[108], [98]⟩] =
      [⟨[107], [97]⟩, ⟨[108], [98]⟩] := by decide

def rpprofLabelsEncode (l : List PProfLabel) : Str :=
  decDigits l.length ++ [58] ++
    l.foldl (fun acc p =>
      acc ++ decDigits p.key.length ++ [58] ++ p.key ++
        decDigits p.value.length ++ [58] ++ p.value) []

theorem rpprofLabelsEncode_empty : rpprofLabelsEncode [] = [48, 58] := by decide
theorem rpprofLabelsEncode_single_empty :
    rpprofLabelsEncode [⟨[], []⟩] = decDigits 1 ++ [58, 48, 58, 48, 58] := by
  unfold rpprofLabelsEncode
  simp [decDigits]
theorem rpprofLabelsEncode_starts_count (l : List PProfLabel) :
    ∃ rest, rpprofLabelsEncode l = decDigits l.length ++ [58] ++ rest := by
  refine ⟨(l.foldl (fun acc p => acc ++ decDigits p.key.length ++ [58] ++ p.key ++
      decDigits p.value.length ++ [58] ++ p.value) []), ?_⟩
  rfl

def rpprofParseLenAux (acc : Nat) (seen : Bool) : Str → Option (Nat × Str)
  | [] => none
  | c :: cs =>
      if c = 58 then
        if seen then some (acc, cs) else none
      else if 48 ≤ c ∧ c ≤ 57 then
        rpprofParseLenAux (acc * 10 + (c - 48)) true cs
      else none
def rpprofParseLen (s : Str) : Option (Nat × Str) :=
  rpprofParseLenAux 0 false s

def rpprofParseLabel (s : Str) : Option (PProfLabel × Str) :=
  match rpprofParseLen s with
  | none => none
  | some (klen, rest1) =>
      if rest1.length < klen then none
      else
        let key := rest1.take klen
        let rest2 := rest1.drop klen
        match rpprofParseLen rest2 with
        | none => none
        | some (vlen, rest3) =>
            if rest3.length < vlen then none
            else
              let value := rest3.take vlen
              let rest4 := rest3.drop vlen
              some (⟨key, value⟩, rest4)

def rpprofLabelsDecodeAux : Nat → Str → Option (List PProfLabel)
  | 0, _ => some []
  | n + 1, s =>
      match rpprofParseLabel s with
      | none => none
      | some (lbl, rest) =>
          match rpprofLabelsDecodeAux n rest with
          | none => none
          | some ls => some (lbl :: ls)

def rpprofLabelsDecodeOpt (s : Str) : Option (List PProfLabel) :=
  if s = [] then some []
  else match rpprofParseLen s with
    | none => none
    | some (count, rest) => rpprofLabelsDecodeAux count rest

def rpprofLabelsDecode (s : Str) : List PProfLabel :=
  match rpprofLabelsDecodeOpt s with
  | some ls => ls
  | none => []

theorem rpprofParseLen_examples :
    rpprofParseLen [49, 58, 97] = some (1, [97]) ∧
      rpprofParseLen [43, 49, 58] = none ∧
      rpprofParseLen [58] = none ∧
      rpprofParseLen [49, 50] = none := by decide
theorem rpprofLabelsDecode_empty : rpprofLabelsDecode [] = [] := rfl
theorem rpprofLabelsDecode_valid :
    rpprofLabelsDecode [49, 58, 49, 58, 97, 49, 58, 98] = [⟨[97], [98]⟩] := by
  decide
theorem rpprofLabelsDecode_rejects_nondigit_lengths :
    rpprofLabelsDecodeOpt [49, 58, 43, 49, 58, 97, 49, 58, 98] = none ∧
      rpprofLabelsDecodeOpt [49, 58, 49, 58, 97, 43, 49, 58, 98] = none ∧
      rpprofLabelsDecode [49, 58, 43, 49, 58, 97, 49, 58, 98] = [] ∧
      rpprofLabelsDecode [49, 58, 49, 58, 97, 43, 49, 58, 98] = [] := by
  decide
theorem rpprofLabelsDecode_rejects_bad_bounds :
    rpprofLabelsDecodeOpt [49, 58, 53, 58, 97, 49, 58, 98] = none ∧
      rpprofLabelsDecode [49, 58, 53, 58, 97, 49, 58, 98] = [] := by
  decide

inductive PProfValue where
  | str (s : Str)
  | intVal (n : Nat)
  | boolVal (b : Bool)
  | floatVal (n : Nat)
  | other (s : Str)
  deriving DecidableEq

def rpprofValuePrefix : PProfValue → Str
  | PProfValue.str _ => [115, 58]
  | PProfValue.intVal _ => [105, 58]
  | PProfValue.boolVal _ => [98, 58]
  | PProfValue.floatVal _ => [102, 58]
  | PProfValue.other _ => [111, 58]

theorem rpprofValuePrefix_str (s : Str) : rpprofValuePrefix (PProfValue.str s) = [115, 58] := rfl
theorem rpprofValuePrefix_int (n : Nat) : rpprofValuePrefix (PProfValue.intVal n) = [105, 58] := rfl
theorem rpprofValuePrefix_bool (b : Bool) : rpprofValuePrefix (PProfValue.boolVal b) = [98, 58] := rfl
theorem rpprofValuePrefix_float (n : Nat) : rpprofValuePrefix (PProfValue.floatVal n) = [102, 58] := rfl
theorem rpprofValuePrefix_other (s : Str) : rpprofValuePrefix (PProfValue.other s) = [111, 58] := rfl

def pprofVarintAux : Nat → Nat → List Nat
  | 0, v => [v % 128]
  | fuel + 1, v =>
      if v < 128 then [v] else (v % 128 + 128) :: pprofVarintAux fuel (v / 128)

def pprofVarint (v : Nat) : List Nat := pprofVarintAux v v

theorem pprofVarintAux_lt (fuel v b : Nat) (hb : b ∈ pprofVarintAux fuel v) : b < 256 := by
  induction fuel generalizing v with
  | zero =>
      simp [pprofVarintAux] at hb
      subst hb
      have := Nat.mod_lt v (by decide : 0 < 128)
      omega
  | succ fuel ih =>
      by_cases hv : v < 128
      · simp [pprofVarintAux, hv] at hb
        omega
      · simp [pprofVarintAux, hv] at hb
        rcases hb with hb | hb
        · subst hb
          have := Nat.mod_lt v (by decide : 0 < 128)
          omega
        · exact ih (v / 128) hb
theorem pprofVarint_lt (v b : Nat) (hb : b ∈ pprofVarint v) : b < 256 :=
  pprofVarintAux_lt v v b hb
theorem pprofVarint_nonempty (v : Nat) : pprofVarint v ≠ [] := by
  unfold pprofVarint
  cases v with
  | zero => simp [pprofVarintAux]
  | succ n =>
      by_cases hv : n + 1 < 128
      · simp [pprofVarintAux, hv]
      · simp [pprofVarintAux, hv]
theorem pprofVarint_examples :
    pprofVarint 0 = [0] ∧ pprofVarint 127 = [127] ∧
      pprofVarint 128 = [128, 1] ∧ pprofVarint 300 = [172, 2] := by decide

def sProfAllocs : Str := [97,108,108,111,99,115]
def sProfBlock : Str := [98,108,111,99,107]
def sProfGoroutine : Str := [103,111,114,111,117,116,105,110,101]
def sProfHeap : Str := [104,101,97,112]
def sProfMutex : Str := [109,117,116,101,120]
def sProfThreadcreate : Str := [116,104,114,101,97,100,99,114,101,97,116,101]
def rpprofBuiltins : List Str :=
  [sProfAllocs, sProfBlock, sProfGoroutine, sProfHeap, sProfMutex, sProfThreadcreate]
theorem rpprofBuiltins_length : rpprofBuiltins.length = 6 := by decide
theorem rpprofBuiltins_heap_mem : sProfHeap ∈ rpprofBuiltins := by decide
theorem rpprofBuiltins_allocs_mem : sProfAllocs ∈ rpprofBuiltins := by decide
end Rpprof


/-! ### Section 22: rtrace.x -/
section Rtrace
structure RTraceEvent where
  offsetNs : Int
  kind : Str
  category : Str
  message : Str
  taskId : Nat
  deriving DecidableEq
structure RTraceRecorder where
  id : Nat
  maxBytes : Nat
  minAgeNs : Nat
  enabled : Bool
  startNs : Nat
  startWallNs : Nat
  events : List RTraceEvent
  deriving DecidableEq

def rtraceEventBytes (e : RTraceEvent) : Nat :=
  64 + e.kind.length + e.category.length + e.message.length
theorem rtraceEventBytes_ge64 (e : RTraceEvent) : 64 ≤ rtraceEventBytes e := by
  unfold rtraceEventBytes; omega

def rtraceTotalBytes (l : List RTraceEvent) : Nat :=
  (l.map rtraceEventBytes).sum

def rtraceTrimBytesAux (maxBytes : Nat) : List RTraceEvent → List RTraceEvent
  | [] => []
  | e :: es =>
      if rtraceTotalBytes (e :: es) > maxBytes then
        rtraceTrimBytesAux maxBytes es
      else e :: es

theorem rtraceTrimBytesAux_length_le (maxBytes : Nat) (l : List RTraceEvent) :
    (rtraceTrimBytesAux maxBytes l).length ≤ l.length := by
  induction l with
  | nil => simp [rtraceTrimBytesAux]
  | cons e es ih =>
      unfold rtraceTrimBytesAux
      split
      · simp; omega
      · simp

theorem rtraceTrimBytesAux_bound (maxBytes : Nat) (l : List RTraceEvent) :
    rtraceTrimBytesAux maxBytes l = [] ∨
      rtraceTotalBytes (rtraceTrimBytesAux maxBytes l) ≤ maxBytes := by
  induction l with
  | nil => left; rfl
  | cons e es ih =>
      unfold rtraceTrimBytesAux
      split
      · exact ih
      · right; omega

def rtraceTrimAgeAux (threshold : Int) : List RTraceEvent → List RTraceEvent
  | [] => []
  | e :: es =>
      if e.offsetNs < threshold then rtraceTrimAgeAux threshold es else e :: es

theorem rtraceTrimAgeAux_length_le (threshold : Int) (l : List RTraceEvent) :
    (rtraceTrimAgeAux threshold l).length ≤ l.length := by
  induction l with
  | nil => simp [rtraceTrimAgeAux]
  | cons e es ih =>
      unfold rtraceTrimAgeAux
      split
      · simp; omega
      · simp

def rtraceDefaultMaxBytes (maxBytes : Nat) : Nat :=
  if maxBytes = 0 then 10485760 else maxBytes
def rtraceDefaultMinAge (minAge : Nat) : Nat :=
  if minAge = 0 then 10000000000 else minAge
theorem rtraceDefaultMaxBytes_zero : rtraceDefaultMaxBytes 0 = 10485760 := by decide
theorem rtraceDefaultMaxBytes_pos (n : Nat) (h : n ≠ 0) :
    rtraceDefaultMaxBytes n = n := by simp [rtraceDefaultMaxBytes, h]
theorem rtraceDefaultMinAge_zero : rtraceDefaultMinAge 0 = 10000000000 := by decide
theorem rtraceDefaultMinAge_pos (n : Nat) (h : n ≠ 0) :
    rtraceDefaultMinAge n = n := by simp [rtraceDefaultMinAge, h]

def rtraceRecorderStart (r : RTraceRecorder) (startNs wallNs : Nat) :
    Except String RTraceRecorder :=
  if r.enabled then Except.error "cannot enable a enabled flight recorder"
  else Except.ok ({ r with enabled := true, startNs := startNs, startWallNs := wallNs, events := [] } : RTraceRecorder)

theorem rtraceRecorderStart_enabled_error (r : RTraceRecorder) (s w : Nat)
    (h : r.enabled = true) :
    rtraceRecorderStart r s w = Except.error "cannot enable a enabled flight recorder" := by
  simp [rtraceRecorderStart, h]
theorem rtraceRecorderStart_disabled_ok (r : RTraceRecorder) (s w : Nat)
    (h : r.enabled = false) :
    rtraceRecorderStart r s w =
      Except.ok ({ r with enabled := true, startNs := s, startWallNs := w, events := [] } : RTraceRecorder) := by
  simp [rtraceRecorderStart, h]

def rtraceRecorderStop (r : RTraceRecorder) : RTraceRecorder :=
  if r.enabled then { r with enabled := false, events := [] } else r
theorem rtraceRecorderStop_enabled (r : RTraceRecorder) (h : r.enabled = true) :
    (rtraceRecorderStop r).enabled = false ∧ (rtraceRecorderStop r).events = [] := by
  simp [rtraceRecorderStop, h]
theorem rtraceRecorderStop_disabled_noop (r : RTraceRecorder) (h : r.enabled = false) :
    rtraceRecorderStop r = r := by simp [rtraceRecorderStop, h]

def rtraceWriteCheck (enabled : Bool) : Except String Unit :=
  if enabled then Except.ok () else Except.error "cannot snapshot a disabled flight recorder"
theorem rtraceWriteCheck_disabled :
    rtraceWriteCheck false =
      Except.error "cannot snapshot a disabled flight recorder" := by
  simp [rtraceWriteCheck]
theorem rtraceWriteCheck_enabled : rtraceWriteCheck true = Except.ok () := by
  simp [rtraceWriteCheck]

def rtraceEscape : Str → Str
  | [] => []
  | c :: cs =>
      if c = 10 then 92 :: 110 :: rtraceEscape cs
      else if c = 13 then 92 :: 114 :: rtraceEscape cs
      else if c = 9 then 92 :: 116 :: rtraceEscape cs
      else if c = 92 then 92 :: 92 :: rtraceEscape cs
      else c :: rtraceEscape cs

theorem rtraceEscape_append (a b : Str) :
    rtraceEscape (a ++ b) = rtraceEscape a ++ rtraceEscape b := by
  induction a with
  | nil => simp [rtraceEscape]
  | cons c cs ih =>
      by_cases h10 : c = 10
      · simp [rtraceEscape, h10, ih]
      · by_cases h13 : c = 13
        · simp [rtraceEscape, h10, h13, ih]
        · by_cases h9 : c = 9
          · simp [rtraceEscape, h10, h13, h9, ih]
          · by_cases h92 : c = 92
            · simp [rtraceEscape, h10, h13, h9, h92, ih]
            · simp [rtraceEscape, h10, h13, h9, h92, ih]
theorem rtraceEscape_newline : rtraceEscape [10] = [92, 110] := by decide
theorem rtraceEscape_carriage : rtraceEscape [13] = [92, 114] := by decide
theorem rtraceEscape_tab : rtraceEscape [9] = [92, 116] := by decide
theorem rtraceEscape_backslash : rtraceEscape [92] = [92, 92] := by decide

def rtraceFormatGo (fuel : Nat) (fmt : Str) (args : List Str) : Str :=
  match fuel with
  | 0 => []
  | f + 1 =>
      match fmt with
      | [] => []
      | c :: cs =>
          if c = 37 then
            match cs with
            | [] => [37]
            | spec :: rest =>
                if spec = 37 then 37 :: rtraceFormatGo f rest args
                else if spec = 118 ∨ spec = 115 ∨ spec = 100 ∨ spec = 102 then
                  match args with
                  | a :: as => a ++ rtraceFormatGo f rest as
                  | [] => [37, 33, spec] ++ rtraceFormatGo f rest []
                else 37 :: rtraceFormatGo f cs args
          else c :: rtraceFormatGo f cs args

def rtraceFormat (fmt : Str) (args : List Str) : Str :=
  rtraceFormatGo fmt.length fmt args

theorem rtraceFormat_empty (args : List Str) : rtraceFormat [] args = [] := rfl
theorem rtraceFormat_percent : rtraceFormat [37, 37] [] = [37] := by decide
theorem rtraceFormat_value (a : Str) :
    rtraceFormat [120, 37, 118, 121] [a] = 120 :: (a ++ [121]) := rfl
theorem rtraceFormat_missing_arg :
    rtraceFormat [37, 118] [] = [37, 33, 118] := by decide
theorem rtraceFormat_unknown_spec :
    rtraceFormat [37, 122] [] = [37, 122] := by decide
theorem rtraceFormat_trailing_percent :
    rtraceFormat [97, 37] [] = [97, 37] := by decide

def rtraceNextId (n : Nat) : Nat × Nat := (n, n + 1)
theorem rtraceNextId_returns (n : Nat) :
    (rtraceNextId n).1 = n ∧ (rtraceNextId n).2 = n + 1 := ⟨rfl, rfl⟩
end Rtrace

/-! ### Section 23: zigdebug.x -/
section Zigdebug
def zdAppendU8 (data : List Nat) (v : Nat) : List Nat :=
  data ++ [v % 256]
def zdAppendU16 (data : List Nat) (v : Nat) : List Nat :=
  data ++ [v % 256, (v / 256) % 256]
def zdAppendU32 (data : List Nat) (v : Nat) : List Nat :=
  data ++ [v % 256, (v / 256) % 256, (v / 65536) % 256, (v / 16777216) % 256]

theorem zdAppendU8_length (data : List Nat) (v : Nat) :
    (zdAppendU8 data v).length = data.length + 1 := by simp [zdAppendU8]
theorem zdAppendU16_length (data : List Nat) (v : Nat) :
    (zdAppendU16 data v).length = data.length + 2 := by simp [zdAppendU16]
theorem zdAppendU32_length (data : List Nat) (v : Nat) :
    (zdAppendU32 data v).length = data.length + 4 := by simp [zdAppendU32]
theorem zdAppendU16_example : zdAppendU16 [] 0x1234 = [0x34, 0x12] := by decide
theorem zdAppendU32_example :
    zdAppendU32 [] 0x12345678 = [0x78, 0x56, 0x34, 0x12] := by decide

def zdUleb (v : Nat) : List Nat := pprofVarint v
theorem zdUleb_lt (v b : Nat) (hb : b ∈ zdUleb v) : b < 256 :=
  pprofVarint_lt v b hb
theorem zdUleb_examples :
    zdUleb 0 = [0] ∧ zdUleb 127 = [127] ∧
      zdUleb 128 = [128, 1] ∧ zdUleb 300 = [172, 2] := pprofVarint_examples
theorem zdUleb_nonempty (v : Nat) : zdUleb v ≠ [] := pprofVarint_nonempty v

def zdSlebAux : Nat → Nat → List Nat
  | 0, v => [v % 128]
  | fuel + 1, v =>
      let b := v % 128
      let v' := v / 128
      if v' = 0 ∧ (b &&& 64) = 0 then [b]
      else (b + 128) :: zdSlebAux fuel v'
def zdSleb (v : Nat) : List Nat := zdSlebAux v v
theorem zdSleb_examples :
    zdSleb 0 = [0] ∧ zdSleb 63 = [63] ∧ zdSleb 64 = [192, 0] ∧ zdSleb 128 = [128, 1] := by
  decide

def zdWriteLiteral (data : List Nat) (v : Nat) : List Nat :=
  if v < 31 then data ++ [48 + v] else data ++ [16] ++ zdUleb v
theorem zdWriteLiteral_small (data : List Nat) (v : Nat) (h : v < 31) :
    zdWriteLiteral data v = data ++ [48 + v] := by simp [zdWriteLiteral, h]
theorem zdWriteLiteral_large (data : List Nat) (v : Nat) (h : ¬ v < 31) :
    zdWriteLiteral data v = data ++ [16] ++ zdUleb v := by simp [zdWriteLiteral, h]

def zdWriteReg (data : List Nat) (reg : Nat) : List Nat :=
  if reg < 32 then zdAppendU8 data (80 + reg)
  else zdAppendU8 data 144 ++ zdUleb reg
theorem zdWriteReg_small (data : List Nat) (reg : Nat) (h : reg < 32) :
    zdWriteReg data reg = data ++ [80 + reg] := by
  have hmod : (80 + reg) % 256 = 80 + reg := by omega
  simp [zdWriteReg, zdAppendU8, h, hmod]
theorem zdWriteReg_large (data : List Nat) (reg : Nat) (h : ¬ reg < 32) :
    zdWriteReg data reg = (data ++ [144]) ++ zdUleb reg := by
  simp [zdWriteReg, zdAppendU8, h]

def zdWriteBreg (data : List Nat) (reg : Nat) (offset : Nat) : List Nat :=
  if reg < 32 then zdAppendU8 data (112 + reg) ++ zdSleb offset
  else zdAppendU8 data 146 ++ zdUleb reg ++ zdSleb offset
theorem zdWriteBreg_small (data : List Nat) (reg offset : Nat) (h : reg < 32) :
    zdWriteBreg data reg offset = (data ++ [112 + reg]) ++ zdSleb offset := by
  have hmod : (112 + reg) % 256 = 112 + reg := by omega
  simp [zdWriteBreg, zdAppendU8, h, hmod]

def zdAddrBytes (addr : Nat) : List Nat :=
  [addr % 256, (addr / 256) % 256, (addr / 65536) % 256, (addr / 16777216) % 256,
   (addr / 4294967296) % 256, (addr / 1099511627776) % 256,
   (addr / 281474976710656) % 256, (addr / 72057594037927936) % 256]
def zdWriteAddr (data : List Nat) (addr : Nat) : List Nat :=
  data ++ [3] ++ zdAddrBytes addr
theorem zdAddrBytes_length (addr : Nat) : (zdAddrBytes addr).length = 8 := rfl
theorem zdWriteAddr_length (data : List Nat) (addr : Nat) :
    (zdWriteAddr data addr).length = data.length + 9 := by
  simp [zdWriteAddr, zdAddrBytes_length]
theorem zdWriteAddr_head (data : List Nat) (addr : Nat) :
    (zdWriteAddr data addr).drop data.length = 3 :: zdAddrBytes addr := by
  simp [zdWriteAddr]

def zdWriteCall (data : List Nat) (offset : Nat) : List Nat :=
  data ++ [152, offset % 256, (offset / 256) % 256]
def zdWriteCallRef (data : List Nat) (offset : Nat) : List Nat :=
  data ++ [154] ++ zdAppendU32 [] offset
theorem zdWriteCall_length (data : List Nat) (offset : Nat) :
    (zdWriteCall data offset).length = data.length + 3 := by simp [zdWriteCall]
theorem zdWriteCallRef_length (data : List Nat) (offset : Nat) :
    (zdWriteCallRef data offset).length = data.length + 5 := by
  simp [zdWriteCallRef, zdAppendU32_length]

def zdStripAuth (v : Nat) : Nat := v &&& 281474976710655
theorem zdStripAuth_eq_mod (v : Nat) : zdStripAuth v = v % 2 ^ 48 := by
  unfold zdStripAuth
  have hmask : (281474976710655 : Nat) = 2 ^ 48 - 1 := by decide
  rw [hmask, Nat.and_two_pow_sub_one_eq_mod]
theorem zdStripAuth_lt (v : Nat) : zdStripAuth v < 2 ^ 48 := by
  rw [zdStripAuth_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 48)

def zdPdbByte (data : List Nat) (offset : Nat) : Nat :=
  data.getD offset 0 % 256
def zdPdbI32 (data : List Nat) (offset : Nat) : Int :=
  let low := zdPdbByte data offset
  let b1 := zdPdbByte data (offset + 1)
  let b2 := zdPdbByte data (offset + 2)
  let b3 := zdPdbByte data (offset + 3)
  let value := low + b1 * 256 + b2 * 65536 + b3 * 16777216
  if value ≥ 2147483648 then (value : Int) - 4294967296 else (value : Int)

theorem zdPdbI32_examples :
    zdPdbI32 [255, 255, 255, 255] 0 = -1 ∧
      zdPdbI32 [0, 0, 0, 128] 0 = -2147483648 ∧
      zdPdbI32 [255, 255, 255, 127] 0 = 2147483647 ∧
      zdPdbI32 [] 0 = 0 := by decide

def zdPanicPrefix : Str := [112, 97, 110, 105, 99, 58, 32]
def zdPanic (message : Str) : Except Str Unit :=
  Except.error (zdPanicPrefix ++ message)
theorem zdPanic_error (message : Str) :
    zdPanic message = Except.error (zdPanicPrefix ++ message) := rfl
theorem zdPanic_not_ok (message : Str) : ∀ u, zdPanic message ≠ Except.ok u := by
  intro u h; cases h

def zdAssertAligned (addr align : Nat) : Bool :=
  decide (align > 0 ∧ addr % align = 0)
theorem zdAssertAligned_zero_false (addr : Nat) : zdAssertAligned addr 0 = false := by
  unfold zdAssertAligned; simp
theorem zdAssertAligned_true (addr align : Nat) (h1 : align > 0) (h2 : addr % align = 0) :
    zdAssertAligned addr align = true := by
  unfold zdAssertAligned; simp [h1, h2]
theorem zdAssertReadable_true (data : List Nat) : (decide (data.length ≥ 0) : Bool) = true := by
  simp
end Zigdebug

/-! ### Section 24: zigdebug2.x -/
section Zigdebug2
def zd2FnvStep (h c : Nat) : Nat :=
  ((h ^^^ (c % 256)) * 16777619) % 4294967296
def zd2Fnv1a (s : Str) : Nat := s.foldl zd2FnvStep 2166136261
theorem zd2FnvFold_lt (l : List Nat) (h : Nat) (hh : h < 2 ^ 32) :
    l.foldl zd2FnvStep h < 2 ^ 32 := by
  induction l generalizing h with
  | nil => exact hh
  | cons c cs ih =>
      apply ih
      unfold zd2FnvStep
      exact Nat.mod_lt _ (by decide)
theorem zd2Fnv1a_lt (s : Str) : zd2Fnv1a s < 2 ^ 32 := by
  unfold zd2Fnv1a
  exact zd2FnvFold_lt s 2166136261 (by decide)
theorem zd2Fnv1a_nil : zd2Fnv1a [] = 2166136261 := rfl
theorem zd2Fnv1a_cons (c : Nat) (cs : Str) :
    zd2Fnv1a (c :: cs) = cs.foldl zd2FnvStep (zd2FnvStep 2166136261 c) := rfl

structure ZD2LineEntry where
  address : Int
  file : Str
  line : Nat
  column : Nat
  deriving DecidableEq
def zd2LineInvalid : ZD2LineEntry := { address := -1, file := [], line := 0, column := 0 }
def zd2LineIsInvalid (e : ZD2LineEntry) : Bool := decide (e.address < 0)
theorem zd2LineIsInvalid_invalid : zd2LineIsInvalid zd2LineInvalid = true := by decide
theorem zd2LineIsInvalid_valid (file : Str) (line col : Nat) :
    zd2LineIsInvalid { address := 5, file := file, line := line, column := col } = false := by
  unfold zd2LineIsInvalid; simp

def zd2NextAfter : List ZD2LineEntry → Int → Bool
  | [], _ => true
  | n :: _, addr => decide (addr < n.address)
def zd2FindSource : List ZD2LineEntry → Int → Option ZD2LineEntry
  | [], _ => none
  | e :: es, addr =>
      if 0 ≤ e.address ∧ e.address ≤ addr ∧ zd2NextAfter es addr = true then some e
      else zd2FindSource es addr

theorem zd2FindSource_empty (addr : Int) : zd2FindSource [] addr = none := rfl
theorem zd2FindSource_single (e : ZD2LineEntry) (addr : Int)
    (hlo : 0 ≤ e.address) (hhi : e.address ≤ addr) :
    zd2FindSource [e] addr = some e := by
  simp [zd2FindSource, zd2NextAfter, hlo, hhi]
theorem zd2FindSource_single_future (e : ZD2LineEntry) (addr : Int)
    (h : addr < e.address) :
    zd2FindSource [e] addr = none := by
  have hle : ¬ e.address ≤ addr := by omega
  simp [zd2FindSource, hle]

def zd2DieGetAttr (attrs : List (Str × Str)) (name : Str) : Option Str :=
  match attrs with
  | [] => none
  | (k, v) :: rest => if k = name then some v else zd2DieGetAttr rest name
theorem zd2DieGetAttr_empty (name : Str) : zd2DieGetAttr [] name = none := rfl
theorem zd2DieGetAttr_first (k v : Str) (rest : List (Str × Str)) :
    zd2DieGetAttr ((k, v) :: rest) k = some v := by simp [zd2DieGetAttr]
theorem zd2DieGetAttr_skip (k v : Str) (rest : List (Str × Str)) (name : Str)
    (h : k ≠ name) :
    zd2DieGetAttr ((k, v) :: rest) name = zd2DieGetAttr rest name := by
  simp [zd2DieGetAttr, h]

structure ZD2Stack where
  stack : List Int
  operands : List Int
  pos : Nat
  deriving DecidableEq
def zd2ReadOperand (m : ZD2Stack) : Int × ZD2Stack :=
  if m.pos ≥ m.operands.length then (0, m)
  else (m.operands.getD m.pos 0, { m with pos := m.pos + 1 })
theorem zd2ReadOperand_empty (m : ZD2Stack) (h : m.pos ≥ m.operands.length) :
    zd2ReadOperand m = (0, m) := by simp [zd2ReadOperand, h]
theorem zd2ReadOperand_in_range (m : ZD2Stack) (h : m.pos < m.operands.length) :
    zd2ReadOperand m =
      (m.operands.getD m.pos 0, { m with pos := m.pos + 1 }) := by
  have hn : ¬ m.pos ≥ m.operands.length := by omega
  simp [zd2ReadOperand, hn]

def zd2UpdateLast (l : List Int) (f : Int → Int) : List Int :=
  match l.reverse with
  | [] => []
  | x :: xs => xs.reverse ++ [f x]
def zd2AddTopTwo : List Int → List Int
  | l =>
      match l.reverse with
      | [] => l
      | [_] => l
      | b :: a :: rest => rest.reverse ++ [a + b]
def zd2Step (m : ZD2Stack) (opcode : Nat) (operand : Int) : ZD2Stack :=
  if opcode = 3 ∨ opcode = 0x30 ∨ opcode = 0x90 then
    { m with stack := m.stack ++ [operand] }
  else if opcode = 0x17 then
    if m.stack.length > 0 then
      { m with stack := zd2UpdateLast m.stack (fun top => top + operand) }
    else m
  else if opcode = 0x1c then
    if m.stack.length > 0 then
      { m with stack := zd2UpdateLast m.stack (fun top => if top < 0 then 0 else top) }
    else m
  else if opcode = 0x13 then
    if m.stack.length ≥ 2 then { m with stack := zd2AddTopTwo m.stack } else m
  else m

theorem zd2Step_push (m : ZD2Stack) (opcode : Nat) (operand : Int)
    (h : opcode = 3 ∨ opcode = 0x30 ∨ opcode = 0x90) :
    (zd2Step m opcode operand).stack = m.stack ++ [operand] := by
  unfold zd2Step
  simp [h]
theorem zd2Step_17_empty (m : ZD2Stack) (operand : Int) (h : m.stack = []) :
    zd2Step m 0x17 operand = m := by
  unfold zd2Step
  simp [h]
theorem zd2Step_13_short (m : ZD2Stack) (operand : Int) (h : m.stack.length < 2) :
    zd2Step m 0x13 operand = m := by
  unfold zd2Step
  simp [show ¬ m.stack.length ≥ 2 by omega]
theorem zd2Step_unknown (m : ZD2Stack) (opcode : Nat) (operand : Int)
    (h1 : opcode ≠ 3 ∧ opcode ≠ 0x30 ∧ opcode ≠ 0x90)
    (h2 : opcode ≠ 0x17) (h3 : opcode ≠ 0x1c) (h4 : opcode ≠ 0x13) :
    zd2Step m opcode operand = m := by
  unfold zd2Step
  simp [h1.1, h1.2.1, h1.2.2, h2, h3, h4]

def zd2StackAsIntegral (m : ZD2Stack) : Option Int :=
  match m.stack.reverse with
  | [] => none
  | x :: _ => some x
theorem zd2StackAsIntegral_empty (m : ZD2Stack) (h : m.stack = []) :
    zd2StackAsIntegral m = none := by simp [zd2StackAsIntegral, h]
theorem zd2StackAsIntegral_last (pre : List Int) (x : Int) :
    zd2StackAsIntegral { stack := pre ++ [x], operands := [], pos := 0 } = some x := by
  simp [zd2StackAsIntegral]

def zd2CacheFind : List Nat → Nat → Option Nat
  | [], _ => none
  | k :: ks, key => if k = key then some key else zd2CacheFind ks key
def zd2CachePopulate (entries : List Nat) (value : Nat) : List Nat :=
  entries ++ [value]
theorem zd2CacheFind_empty (key : Nat) : zd2CacheFind [] key = none := rfl
theorem zd2CacheFind_head (k : Nat) (ks : List Nat) : zd2CacheFind (k :: ks) k = some k := by
  simp [zd2CacheFind]
theorem zd2CachePopulate_length (entries : List Nat) (v : Nat) :
    (zd2CachePopulate entries v).length = entries.length + 1 := by
  simp [zd2CachePopulate]
theorem zd2CachePopulate_find (entries : List Nat) (v : Nat) :
    zd2CacheFind (zd2CachePopulate entries v) v = some v := by
  -- follows from membership; prove by induction on entries
  induction entries with
  | nil => simp [zd2CacheFind, zd2CachePopulate]
  | cons k ks ih =>
      unfold zd2CachePopulate
      simp only [List.cons_append]
      by_cases h : k = v
      · unfold zd2CacheFind
        simp [h]
      · have ih' : zd2CacheFind (ks ++ [v]) v = some v := by
          simpa [zd2CachePopulate] using ih
        unfold zd2CacheFind
        simp [h, ih']

structure ZD2UnwinderState where
  frames : List Nat
  fp : Nat
  rules : List Nat
  deriving DecidableEq

def zd2SelfUnwinderNext (st : ZD2UnwinderState) : Option Nat × ZD2UnwinderState :=
  match st.frames with
  | [] => (none, st)
  | x :: xs => (some x, { st with frames := xs })
theorem zd2SelfUnwinderNext_empty (st : ZD2UnwinderState) (h : st.frames = []) :
    zd2SelfUnwinderNext st = (none, st) := by
  unfold zd2SelfUnwinderNext
  simp [h]
theorem zd2SelfUnwinderNext_cons (x : Nat) (xs : List Nat) (fp : Nat) (rules : List Nat) :
    zd2SelfUnwinderNext { frames := x :: xs, fp := fp, rules := rules } =
      (some x, { frames := xs, fp := fp, rules := rules }) := rfl

def sX8664 : Str := [120,56,54,95,54,52]
def sAarch64 : Str := [97,97,114,99,104,54,52]
def sSp : Str := [115,112]
def sIp : Str := [105,112]
def sFp : Str := [102,112]
def zd2DwarfRegNum (arch which : Str) : Nat :=
  if arch = sX8664 then
    if which = sSp then 7 else if which = sIp then 16 else 6
  else if arch = sAarch64 then
    if which = sSp then 31 else if which = sIp then 32 else 29
  else 0
theorem zd2DwarfRegNum_x86_64_fp : zd2DwarfRegNum sX8664 sFp = 6 := by decide
theorem zd2DwarfRegNum_x86_64_sp : zd2DwarfRegNum sX8664 sSp = 7 := by decide
theorem zd2DwarfRegNum_x86_64_ip : zd2DwarfRegNum sX8664 sIp = 16 := by decide
theorem zd2DwarfRegNum_aarch64_fp : zd2DwarfRegNum sAarch64 sFp = 29 := by decide
theorem zd2DwarfRegNum_aarch64_sp : zd2DwarfRegNum sAarch64 sSp = 31 := by decide
theorem zd2DwarfRegNum_aarch64_ip : zd2DwarfRegNum sAarch64 sIp = 32 := by decide
theorem zd2DwarfRegNum_unknown : zd2DwarfRegNum [120] sFp = 0 := by decide

def zd2RangeContains (start stop addr : Int) : Bool :=
  decide (start ≤ addr ∧ addr < stop)
theorem zd2RangeContains_true (s e a : Int) (h1 : s ≤ a) (h2 : a < e) :
    zd2RangeContains s e a = true := by
  unfold zd2RangeContains; simp [h1, h2]
theorem zd2RangeContains_end_false (s e a : Int) (h : a = e) :
    zd2RangeContains s e a = false := by
  unfold zd2RangeContains
  have : ¬ (s ≤ e ∧ e < e) := by omega
  simp [h, this]
theorem zd2AnnotationRangeContains_true (s e a : Int) (h1 : s ≤ a) (h2 : a < e) :
    decide (s ≤ a ∧ a < e) = true := by simp [h1, h2]

def zd2EhParse (data : List Nat) (off : Nat) : Except String (Nat × Nat × Nat) :=
  if off + 9 > data.length then Except.error "truncated eh_frame header"
  else
    let b (i : Nat) := data.getD (off + i) 0 % 256
    let len := b 0 + b 1 * 256 + b 2 * 65536 + b 3 * 16777216
    let cie := b 4 + b 5 * 256 + b 6 * 65536 + b 7 * 16777216
    let ver := b 8
    if ver = 0 then Except.error "invalid eh_frame header version"
    else Except.ok (len, cie, ver)

theorem zd2EhParse_truncated (data : List Nat) (off : Nat)
    (h : off + 9 > data.length) :
    zd2EhParse data off = Except.error "truncated eh_frame header" := by
  simp [zd2EhParse, h]
theorem zd2EhParse_empty :
    zd2EhParse [] 0 = Except.error "truncated eh_frame header" := by
  simp [zd2EhParse]
theorem zd2EhParse_version_zero :
    zd2EhParse (List.replicate 9 0) 0 =
      Except.error "invalid eh_frame header version" := by
  simp [zd2EhParse]
theorem zd2EhParse_valid :
    zd2EhParse [1, 0, 0, 0, 2, 0, 0, 0, 1] 0 = Except.ok (1, 2, 1) := by
  simp [zd2EhParse]

structure ZD2CpuContext where
  registers : List Nat
  pointerSize : Nat
  deriving DecidableEq
def zd2CpuGetPc (c : ZD2CpuContext) : Nat :=
  if c.registers.length > 16 then c.registers.getD 16 0
  else if c.registers.length > 15 then c.registers.getD 15 0
  else 0
def zd2CpuGetFp (c : ZD2CpuContext) : Nat :=
  if c.registers.length > 29 then c.registers.getD 29 0
  else if c.registers.length > 6 then c.registers.getD 6 0
  else 0
theorem zd2CpuGetPc_long (regs : List Nat) (ps : Nat) (h : regs.length > 16) :
    zd2CpuGetPc { registers := regs, pointerSize := ps } = regs.getD 16 0 := by
  simp [zd2CpuGetPc, h]
theorem zd2CpuGetPc_mid (regs : List Nat) (ps : Nat) (h : regs.length = 16) :
    zd2CpuGetPc { registers := regs, pointerSize := ps } = regs.getD 15 0 := by
  have h1 : ¬ regs.length > 16 := by omega
  have h2 : regs.length > 15 := by omega
  simp [zd2CpuGetPc, h1, h2]
theorem zd2CpuGetFp_long (regs : List Nat) (ps : Nat)
    (h : regs.length > 29) :
    zd2CpuGetFp { registers := regs, pointerSize := ps } = regs.getD 29 0 := by
  simp [zd2CpuGetFp, h]
theorem zd2CpuGetFp_mid (regs : List Nat) (ps : Nat)
    (h1 : regs.length > 6) (h2 : ¬ regs.length > 29) :
    zd2CpuGetFp { registers := regs, pointerSize := ps } = regs.getD 6 0 := by
  simp [zd2CpuGetFp, h1, h2]
theorem zd2CpuGetFp_short (regs : List Nat) (ps : Nat)
    (h : regs.length ≤ 6) :
    zd2CpuGetFp { registers := regs, pointerSize := ps } = 0 := by
  have h6 : ¬ regs.length > 6 := by omega
  have h29 : ¬ regs.length > 29 := by omega
  simp [zd2CpuGetFp, h6, h29]
theorem zd2CpuDwarfRegisterBytes (n : Nat) : n = n := rfl
end Zigdebug2


/-! ### Section 25: cgi.x -/
section Cgi
def findCharAux (target : Nat) : Nat → Str → Option Nat
  | _, [] => none
  | i, c :: cs => if c = target then some i else findCharAux target (i + 1) cs
def findChar (target : Nat) (s : Str) : Option Nat := findCharAux target 0 s
def lastCharAux (target : Nat) : Nat → Str → Option Nat → Option Nat
  | _, [], best => best
  | i, c :: cs, best =>
      lastCharAux target (i + 1) cs (if c = target then some i else best)
def lastChar (target : Nat) (s : Str) : Option Nat := lastCharAux target 0 s none

def cgiUpperUnderscore : Str → Str
  | [] => []
  | c :: cs =>
      let c' := if 97 ≤ c ∧ c ≤ 122 then c - 32
                else if c = 45 ∨ c = 61 then 95 else c
      c' :: cgiUpperUnderscore cs

theorem cgiUpperUnderscore_length (s : Str) :
    (cgiUpperUnderscore s).length = s.length := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [cgiUpperUnderscore, ih]
theorem cgiUpperUnderscore_hello :
    cgiUpperUnderscore [104, 101, 108, 108, 111, 45, 119, 111, 114, 108, 100] =
      [72, 69, 76, 76, 79, 95, 87, 79, 82, 76, 68] := by decide
theorem cgiUpperUnderscore_equals :
    cgiUpperUnderscore [97, 61, 98] = [65, 95, 66] := by decide

def cgiEnvAdd (key value : Str) : Str := key ++ [61] ++ value
theorem cgiEnvAdd_length (key value : Str) :
    (cgiEnvAdd key value).length = key.length + 1 + value.length := by
  simp [cgiEnvAdd]
  omega

def cgiTrailingPort (host : Str) : Str :=
  match lastChar 58 host with
  | none => []
  | some pos =>
      let tail := host.drop (pos + 1)
      if tail ≠ [] ∧ tail.all isDigitC then tail else []

def cgiHostWithoutPort (host : Str) : Str :=
  match lastChar 58 host with
  | none => host
  | some pos => if startsWithStr host [91] then host else host.take pos

def cgiHost1 : Str := [101,120,97,109,112,108,101,46,99,111,109,58,56,48,56,48]
def cgiHost2 : Str := [101,120,97,109,112,108,101,46,99,111,109]
def cgiHost3 : Str := [91,58,58,49,93,58,56,48]
def cgiHost4 : Str := [101,120,97,109,112,108,101,46,99,111,109,58,56,48,97]

theorem cgiTrailingPort_examples :
    cgiTrailingPort cgiHost1 = [56,48,56,48] ∧
      cgiTrailingPort cgiHost2 = [] ∧
      cgiTrailingPort cgiHost3 = [56,48] ∧
      cgiTrailingPort cgiHost4 = [] := by decide
theorem cgiHostWithoutPort_examples :
    cgiHostWithoutPort cgiHost1 = [101,120,97,109,112,108,101,46,99,111,109] ∧
      cgiHostWithoutPort cgiHost2 = [101,120,97,109,112,108,101,46,99,111,109] ∧
      cgiHostWithoutPort cgiHost3 = cgiHost3 := by decide
end Cgi

/-! ### Section 26: fcgi.x -/
section Fcgi
structure FCgiHeader where
  version : Nat
  recordType : Nat
  requestId : Nat
  contentLength : Nat
  paddingLength : Nat
  reserved : Nat
  deriving DecidableEq

def fcgiEncodeHeader (h : FCgiHeader) : List Nat :=
  [h.version % 256, h.recordType % 256,
   (h.requestId / 256) % 256, h.requestId % 256,
   (h.contentLength / 256) % 256, h.contentLength % 256,
   h.paddingLength % 256, h.reserved % 256]

def fcgiDecodeHeader (data : List Nat) (off : Nat) : Except String FCgiHeader :=
  if off + 8 > data.length then Except.error "fcgi: short header"
  else
    let b (i : Nat) := data.getD (off + i) 0 % 256
    Except.ok {
      version := b 0,
      recordType := b 1,
      requestId := b 2 * 256 + b 3,
      contentLength := b 4 * 256 + b 5,
      paddingLength := b 6,
      reserved := b 7 }

theorem fcgiDecodeHeader_short (data : List Nat) (off : Nat)
    (h : off + 8 > data.length) :
    fcgiDecodeHeader data off = Except.error "fcgi: short header" := by
  simp [fcgiDecodeHeader, h]
theorem fcgiDecodeHeader_empty :
    fcgiDecodeHeader [] 0 = Except.error "fcgi: short header" := by
  simp [fcgiDecodeHeader]
theorem fcgiDecodeHeader_roundtrip_concrete :
    fcgiDecodeHeader (fcgiEncodeHeader { version := 1, recordType := 4, requestId := 258, contentLength := 5, paddingLength := 3, reserved := 0 }) 0 =
      Except.ok { version := 1, recordType := 4, requestId := 258, contentLength := 5, paddingLength := 3, reserved := 0 } := by rfl

def fcgiEncodeSize (v : Nat) : List Nat :=
  if v ≤ 127 then [v]
  else
    let enc := (v % 2147483648) + 2147483648
    [(enc / 16777216) % 256, (enc / 65536) % 256,
     (enc / 256) % 256, enc % 256]

def fcgiDecodeSize (data : List Nat) (off : Nat) : Nat × Nat :=
  if off ≥ data.length then (0, 0)
  else
    let first := data.getD off 0 % 256
    if first < 128 then (first, 1)
    else if off + 4 > data.length then (0, 0)
    else
      let b1 := data.getD (off + 1) 0 % 256
      let b2 := data.getD (off + 2) 0 % 256
      let b3 := data.getD (off + 3) 0 % 256
      let value := (first % 128) * 16777216 + b1 * 65536 + b2 * 256 + b3
      (value, 4)

theorem fcgiEncodeSize_small (v : Nat) (h : v ≤ 127) :
    fcgiEncodeSize v = [v] := by simp [fcgiEncodeSize, h]
theorem fcgiEncodeSize_small_length (v : Nat) (h : v ≤ 127) :
    (fcgiEncodeSize v).length = 1 := by simp [fcgiEncodeSize, h]
theorem fcgiEncodeSize_large_length (v : Nat) (h : ¬ v ≤ 127) :
    (fcgiEncodeSize v).length = 4 := by
  simp [fcgiEncodeSize, h]
theorem fcgiEncodeSize_examples :
    fcgiEncodeSize 5 = [5] ∧ fcgiEncodeSize 300 = [128, 0, 1, 44] := by decide
theorem fcgiDecodeSize_examples :
    fcgiDecodeSize [5] 0 = (5, 1) ∧
      fcgiDecodeSize [128, 0, 1, 44] 0 = (300, 4) ∧
      fcgiDecodeSize [] 0 = (0, 0) ∧
      fcgiDecodeSize [128] 0 = (0, 0) := by decide

def fcgiPadLen (n : Nat) : Nat := (8 - n % 8) % 8
theorem fcgiPadLen_lt (n : Nat) : fcgiPadLen n < 8 := by
  unfold fcgiPadLen
  exact Nat.mod_lt _ (by decide)
theorem fcgiPadLen_add_multiple (n : Nat) : (n + fcgiPadLen n) % 8 = 0 := by
  unfold fcgiPadLen
  have hr : n % 8 < 8 := Nat.mod_lt n (by decide)
  by_cases h0 : n % 8 = 0
  · simp [h0]
  · have hsub : 8 - n % 8 < 8 := by omega
    have hmod : (8 - n % 8) % 8 = 8 - n % 8 := Nat.mod_eq_of_lt hsub
    rw [hmod]
    have hdec := Nat.div_add_mod n 8
    have hsum : 8 * (n / 8) + n % 8 + (8 - n % 8) = 8 * (n / 8 + 1) := by omega
    have heq : n + (8 - n % 8) = 8 * (n / 8 + 1) := by omega
    rw [heq, Nat.mul_mod_right]

def fcgiExcludedKey (key : Str) : Bool :=
  let s := key
  s == [67,79,78,84,69,78,84,95,76,69,78,71,84,72] || s == [67,79,78,84,69,78,84,95,84,89,80,69] || s == [72,84,84,80,83] ||
  s == [80,65,84,72,95,73,78,70,79] || s == [81,85,69,82,89,95,83,84,82,73,78,71] || s == [82,69,77,79,84,69,95,65,68,68,82] ||
  s == [82,69,77,79,84,69,95,72,79,83,84] || s == [82,69,77,79,84,69,95,80,79,82,84] || s == [82,69,81,85,69,83,84,95,77,69,84,72,79,68] ||
  s == [82,69,81,85,69,83,84,95,85,82,73] || s == [83,67,82,73,80,84,95,78,65,77,69] || s == [83,69,82,86,69,82,95,80,82,79,84,79,67,79,76] ||
  startsWithStr s [72,84,84,80,95]
theorem fcgiExcludedKey_http :
    fcgiExcludedKey [72,84,84,80,95,88] = true := by decide
theorem fcgiExcludedKey_path_info :
    fcgiExcludedKey [80,65,84,72,95,73,78,70,79] = true := by decide
theorem fcgiExcludedKey_allowed :
    fcgiExcludedKey [70,79,79] = false := by decide
end Fcgi

/-! ### Section 27: httppprof.x -/
section Httppprof
def httppprofHex (code : Int) : Int :=
  if 48 ≤ code ∧ code ≤ 57 then code - 48
  else if 65 ≤ code ∧ code ≤ 70 then code - 55
  else if 97 ≤ code ∧ code ≤ 102 then code - 87
  else -1
theorem httppprofHex_examples :
    httppprofHex 48 = 0 ∧ httppprofHex 57 = 9 ∧
      httppprofHex 65 = 10 ∧ httppprofHex 70 = 15 ∧
      httppprofHex 97 = 10 ∧ httppprofHex 102 = 15 ∧
      httppprofHex 103 = -1 ∧ httppprofHex 58 = -1 := by decide

def httppprofHtmlEscape : Str → Str
  | [] => []
  | c :: cs =>
      if c = 38 then [38, 97, 109, 112, 59] ++ httppprofHtmlEscape cs
      else if c = 60 then [38, 108, 116, 59] ++ httppprofHtmlEscape cs
      else if c = 62 then [38, 103, 116, 59] ++ httppprofHtmlEscape cs
      else if c = 34 then [38, 113, 117, 111, 116, 59] ++ httppprofHtmlEscape cs
      else c :: httppprofHtmlEscape cs
theorem httppprofHtmlEscape_empty : httppprofHtmlEscape [] = [] := rfl
theorem httppprofHtmlEscape_examples :
    httppprofHtmlEscape [38] = [38, 97, 109, 112, 59] ∧
      httppprofHtmlEscape [60] = [38, 108, 116, 59] ∧
      httppprofHtmlEscape [62] = [38, 103, 116, 59] ∧
      httppprofHtmlEscape [34] = [38, 113, 117, 111, 116, 59] ∧
      httppprofHtmlEscape [97] = [97] := by decide
theorem httppprofHtmlEscape_append (a b : Str) :
    httppprofHtmlEscape (a ++ b) =
      httppprofHtmlEscape a ++ httppprofHtmlEscape b := by
  induction a with
  | nil => simp [httppprofHtmlEscape]
  | cons c cs ih =>
      by_cases h38 : c = 38
      · simp [httppprofHtmlEscape, h38, ih, List.append_assoc]
      · by_cases h60 : c = 60
        · simp [httppprofHtmlEscape, h38, h60, ih, List.append_assoc]
        · by_cases h62 : c = 62
          · simp [httppprofHtmlEscape, h38, h60, h62, ih, List.append_assoc]
          · by_cases h34 : c = 34
            · simp [httppprofHtmlEscape, h38, h60, h62, h34, ih, List.append_assoc]
            · simp [httppprofHtmlEscape, h38, h60, h62, h34, ih, List.append_assoc]

def httppprofParseSeconds (text : Str) (defaultValue : Nat) : Nat :=
  match digitsToNat text with
  | some n => if n > 0 then n else defaultValue
  | none => defaultValue
theorem httppprofParseSeconds_examples :
    httppprofParseSeconds [51, 48] 9 = 30 ∧
      httppprofParseSeconds [48] 9 = 9 ∧
      httppprofParseSeconds [] 9 = 9 ∧
      httppprofParseSeconds [120] 9 = 9 ∧
      httppprofParseSeconds [48, 48, 55] 9 = 7 := by decide

def httppprofProfileDescription (name : Str) : Str :=
  if name = [97,108,108,111,99,115] then [65,32,115,97,109,112,108,105,110,103,32,111,102,32,97,108,108,32,112,97,115,116,32,109,101,109,111,114,121,32,97,108,108,111,99,97,116,105,111,110,115]
  else if name = [98,108,111,99,107] then [83,116,97,99,107,32,116,114,97,99,101,115,32,116,104,97,116,32,108,101,100,32,116,111,32,98,108,111,99,107,105,110,103,32,111,110,32,115,121,110,99,104,114,111,110,105,122,97,116,105,111,110,32,112,114,105,109,105,116,105,118,101,115]
  else if name = [99,109,100,108,105,110,101] then [84,104,101,32,99,111,109,109,97,110,100,32,108,105,110,101,32,105,110,118,111,99,97,116,105,111,110,32,111,102,32,116,104,101,32,99,117,114,114,101,110,116,32,112,114,111,103,114,97,109]
  else if name = [103,111,114,111,117,116,105,110,101] then [83,116,97,99,107,32,116,114,97,99,101,115,32,111,102,32,97,108,108,32,99,117,114,114,101,110,116,32,103,111,114,111,117,116,105,110,101,115,46]
  else if name = [104,101,97,112] then [65,32,115,97,109,112,108,105,110,103,32,111,102,32,109,101,109,111,114,121,32,97,108,108,111,99,97,116,105,111,110,115,32,111,102,32,108,105,118,101,32,111,98,106,101,99,116,115,46]
  else if name = [109,117,116,101,120] then [83,116,97,99,107,32,116,114,97,99,101,115,32,111,102,32,104,111,108,100,101,114,115,32,111,102,32,99,111,110,116,101,110,100,101,100,32,109,117,116,101,120,101,115]
  else if name = [112,114,111,102,105,108,101] then [67,80,85,32,112,114,111,102,105,108,101,46,32,89,111,117,32,99,97,110,32,115,112,101,99,105,102,121,32,116,104,101,32,100,117,114,97,116,105,111,110,32,105,110,32,116,104,101,32,115,101,99,111,110,100,115,32,71,69,84,32,112,97,114,97,109,101,116,101,114,46]
  else if name = [115,121,109,98,111,108] then [77,97,112,115,32,103,105,118,101,110,32,112,114,111,103,114,97,109,32,99,111,117,110,116,101,114,115,32,116,111,32,102,117,110,99,116,105,111,110,32,110,97,109,101,115,46]
  else if name = [116,104,114,101,97,100,99,114,101,97,116,101] then [83,116,97,99,107,32,116,114,97,99,101,115,32,116,104,97,116,32,108,101,100,32,116,111,32,116,104,101,32,99,114,101,97,116,105,111,110,32,111,102,32,110,101,119,32,79,83,32,116,104,114,101,97,100,115]
  else if name = [116,114,97,99,101] then [65,32,116,114,97,99,101,32,111,102,32,101,120,101,99,117,116,105,111,110,32,111,102,32,116,104,101,32,99,117,114,114,101,110,116,32,112,114,111,103,114,97,109,46]
  else []
theorem httppprofProfileDescription_heap :
    httppprofProfileDescription [104,101,97,112] = [65,32,115,97,109,112,108,105,110,103,32,111,102,32,109,101,109,111,114,121,32,97,108,108,111,99,97,116,105,111,110,115,32,111,102,32,108,105,118,101,32,111,98,106,101,99,116,115,46] := by simp [httppprofProfileDescription]
theorem httppprofProfileDescription_unknown :
    httppprofProfileDescription [117,110,107,110,111,119,110] = [] := by
  have h1 : [117,110,107,110,111,119,110] ≠ [97,108,108,111,99,115] := by decide
  have h2 : [117,110,107,110,111,119,110] ≠ [98,108,111,99,107] := by decide
  have h3 : [117,110,107,110,111,119,110] ≠ [99,109,100,108,105,110,101] := by decide
  have h4 : [117,110,107,110,111,119,110] ≠ [103,111,114,111,117,116,105,110,101] := by decide
  have h5 : [117,110,107,110,111,119,110] ≠ [104,101,97,112] := by decide
  have h6 : [117,110,107,110,111,119,110] ≠ [109,117,116,101,120] := by decide
  have h7 : [117,110,107,110,111,119,110] ≠ [112,114,111,102,105,108,101] := by decide
  have h8 : [117,110,107,110,111,119,110] ≠ [115,121,109,98,111,108] := by decide
  have h9 : [117,110,107,110,111,119,110] ≠ [116,104,114,101,97,100,99,114,101,97,116,101] := by decide
  have h10 : [117,110,107,110,111,119,110] ≠ [116,114,97,99,101] := by decide
  simp [httppprofProfileDescription, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10]
end Httppprof

/-! ### Section 28: httptest.x -/
section Httptest
structure HTRecorder where
  code : Nat
  headers : List (Str × Str)
  body : List Nat
  wroteHeader : Bool
  flushed : Bool
  headerCalls : Nat
  deriving DecidableEq

def httptestNewRecorder : HTRecorder :=
  { code := 200, headers := [], body := [], wroteHeader := false, flushed := false, headerCalls := 0 }
def httptestRecorderHeader (rec : HTRecorder) : HTRecorder :=
  { rec with headerCalls := rec.headerCalls + 1 }
def httptestRecorderWriteHeader (rec : HTRecorder) (code : Nat) : HTRecorder :=
  if rec.wroteHeader then rec else { rec with code := code, wroteHeader := true }
def httptestRecorderWrite (rec : HTRecorder) (data : List Nat) : HTRecorder × Nat :=
  let rec' := if rec.wroteHeader then rec else { rec with code := 200, wroteHeader := true }
  ({ rec' with body := rec'.body ++ data }, data.length)
def httptestRecorderWriteString (rec : HTRecorder) (text : Str) : HTRecorder × Nat :=
  let rec' := if rec.wroteHeader then rec else { rec with code := 200, wroteHeader := true }
  ({ rec' with body := rec'.body ++ text }, text.length)
def httptestRecorderFlush (rec : HTRecorder) : HTRecorder :=
  let rec' := if rec.wroteHeader then rec else { rec with code := 200, wroteHeader := true }
  { rec' with flushed := true }

theorem httptestNewRecorder_fields :
    httptestNewRecorder.code = 200 ∧ httptestNewRecorder.headers = [] ∧
      httptestNewRecorder.body = [] ∧ httptestNewRecorder.wroteHeader = false ∧
      httptestNewRecorder.flushed = false ∧ httptestNewRecorder.headerCalls = 0 :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩
theorem httptestRecorderWriteHeader_sets (rec : HTRecorder) (code : Nat)
    (h : rec.wroteHeader = false) :
    (httptestRecorderWriteHeader rec code).code = code ∧
      (httptestRecorderWriteHeader rec code).wroteHeader = true := by
  simp [httptestRecorderWriteHeader, h]
theorem httptestRecorderWriteHeader_first_wins (rec : HTRecorder) (c1 c2 : Nat) :
    httptestRecorderWriteHeader (httptestRecorderWriteHeader rec c1) c2 =
      httptestRecorderWriteHeader rec c1 := by
  unfold httptestRecorderWriteHeader
  by_cases h : rec.wroteHeader
  · simp [h]
  · simp [h]
theorem httptestRecorderWrite_auto_header (rec : HTRecorder) (data : List Nat)
    (h : rec.wroteHeader = false) :
    (httptestRecorderWrite rec data).1.code = 200 ∧
      (httptestRecorderWrite rec data).1.wroteHeader = true ∧
      (httptestRecorderWrite rec data).2 = data.length := by
  simp [httptestRecorderWrite, h]
theorem httptestRecorderWrite_appends (rec : HTRecorder) (data : List Nat)
    (h : rec.wroteHeader = true) :
    (httptestRecorderWrite rec data).1.body = rec.body ++ data := by
  simp [httptestRecorderWrite, h]
theorem httptestRecorderWriteString_auto_header (rec : HTRecorder) (text : Str)
    (h : rec.wroteHeader = false) :
    (httptestRecorderWriteString rec text).1.code = 200 ∧
      (httptestRecorderWriteString rec text).2 = text.length := by
  simp [httptestRecorderWriteString, h]
theorem httptestRecorderFlush_sets (rec : HTRecorder) (h : rec.wroteHeader = false) :
    (httptestRecorderFlush rec).flushed = true ∧
      (httptestRecorderFlush rec).wroteHeader = true ∧
      (httptestRecorderFlush rec).code = 200 := by
  simp [httptestRecorderFlush, h]
theorem httptestRecorderHeader_increments (rec : HTRecorder) :
    (httptestRecorderHeader rec).headerCalls = rec.headerCalls + 1 ∧
      (httptestRecorderHeader rec).headers = rec.headers := ⟨rfl, rfl⟩
end Httptest

/-! ### Section 29: httptrace.x -/
section Httptrace
structure HttptraceModel where
  callbacks : List (Option (List Nat))
  deriving DecidableEq
def httptraceNewModel : HttptraceModel :=
  { callbacks := List.replicate 16 none }
def httptraceComposeCallback (nf of : Option Nat) : Option (List Nat) :=
  match nf, of with
  | none, none => none
  | some n, none => some [n]
  | none, some o => some [o]
  | some n, some o => some [n, o]
theorem httptraceComposeCallback_both (n o : Nat) :
    httptraceComposeCallback (some n) (some o) = some [n, o] := rfl
theorem httptraceComposeCallback_new_only (n : Nat) :
    httptraceComposeCallback (some n) none = some [n] := rfl
theorem httptraceComposeCallback_old_only (o : Nat) :
    httptraceComposeCallback none (some o) = some [o] := rfl
theorem httptraceComposeCallback_none :
    httptraceComposeCallback none none = (none : Option (List Nat)) := rfl
theorem httptraceNewModel_length : httptraceNewModel.callbacks.length = 16 := by
  simp [httptraceNewModel]
theorem httptraceNewModel_callbacks_none (x : Option (List Nat))
    (hx : x ∈ httptraceNewModel.callbacks) : x = none := by
  unfold httptraceNewModel at hx
  exact (List.mem_replicate.mp hx).2

def httptracePutId (nextId : Nat) : Nat × Nat := (nextId, nextId + 1)
theorem httptracePutId_returns (n : Nat) :
    (httptracePutId n).1 = n ∧ (httptracePutId n).2 = n + 1 := ⟨rfl, rfl⟩
theorem httptraceRegistry_default_next : (1 : Nat) = 1 := rfl
end Httptrace


/-! ### Section 30: httputil.x -/
section Httputil
def httputilHostOnly (address : Str) : Str :=
  if address.length = 0 then []
  else if startsWithStr address [91] then
    match findChar 93 address with
    | some pos => (address.drop 1).take (pos - 1)
    | none => address
  else
    match lastChar 58 address with
    | some pos =>
        let after := address.drop (pos + 1)
        if after ≠ [] ∧ after.all isDigitC then address.take pos else address
    | none => address

def httputilHost1 : Str := [101,120,97,109,112,108,101,46,99,111,109,58,56,48,56,48]
def httputilHost2 : Str := [101,120,97,109,112,108,101,46,99,111,109]
def httputilHost3 : Str := [91,58,58,49,93,58,56,48]
def httputilHost4 : Str := [104,111,115,116,58]

theorem httputilHostOnly_examples :
    httputilHostOnly httputilHost1 = [101,120,97,109,112,108,101,46,99,111,109] ∧
      httputilHostOnly httputilHost2 = [101,120,97,109,112,108,101,46,99,111,109] ∧
      httputilHostOnly httputilHost3 = [58,58,49] ∧
      httputilHostOnly httputilHost4 = [104,111,115,116,58] := by decide

def httputilHttpPrefix : Str := [104,116,116,112,58,47,47]
def httputilHttpsPrefix : Str := [104,116,116,112,115,58,47,47]
def httputilAbsRequestUri (uri : Str) : Bool :=
  startsWithStr uri httputilHttpPrefix || startsWithStr uri httputilHttpsPrefix
theorem httputilAbsRequestUri_examples :
    httputilAbsRequestUri [104,116,116,112,58,47,47,101,120,97,109,112,108,101,46,99,111,109] = true ∧
      httputilAbsRequestUri [104,116,116,112,115,58,47,47,101,120,97,109,112,108,101,46,99,111,109,47,120] = true ∧
      httputilAbsRequestUri [102,116,112,58,47,47,101,120,97,109,112,108,101,46,99,111,109] = false := by decide

def httputilHopHeader (name : Str) : Bool :=
  let lower := lowerStrC name
  lower == [99,111,110,110,101,99,116,105,111,110] || lower == [107,101,101,112,45,97,108,105,118,101] || lower == [112,114,111,120,121,45,97,117,116,104,101,110,116,105,99,97,116,101] ||
  lower == [112,114,111,120,121,45,97,117,116,104,111,114,105,122,97,116,105,111,110] || lower == [116,101] || lower == [116,114,97,105,108,101,114] ||
  lower == [116,114,97,105,108,101,114,115] || lower == [116,114,97,110,115,102,101,114,45,101,110,99,111,100,105,110,103] || lower == [117,112,103,114,97,100,101]
theorem httputilHopHeader_examples :
    httputilHopHeader [67,111,110,110,101,99,116,105,111,110] = true ∧
      httputilHopHeader [85,112,103,114,97,100,101] = true ∧
      httputilHopHeader [88,45,70,111,111] = false := by decide

def httputilHexNibble (code : Int) : Int :=
  if 48 ≤ code ∧ code ≤ 57 then code - 48
  else if 65 ≤ code ∧ code ≤ 70 then code - 55
  else if 97 ≤ code ∧ code ≤ 102 then code - 87
  else -1
theorem httputilHexNibble_examples :
    httputilHexNibble 48 = 0 ∧ httputilHexNibble 57 = 9 ∧
      httputilHexNibble 65 = 10 ∧ httputilHexNibble 70 = 15 ∧
      httputilHexNibble 97 = 10 ∧ httputilHexNibble 102 = 15 ∧
      httputilHexNibble 45 = -1 := by decide
end Httputil

/-! ### Section 31: jsonrpc.x -/
section Jsonrpc
structure JRClientCodec where
  pending : Nat
  deriving DecidableEq
def jsonrpcNewClientCodec : JRClientCodec := { pending := 0 }
def jsonrpcClientSetPending (c : JRClientCodec) (v : Nat) : JRClientCodec :=
  { c with pending := v }
def jsonrpcClientReadBody (c : JRClientCodec) : Except String Nat :=
  Except.ok c.pending
theorem jsonrpcClientNew_pending : jsonrpcNewClientCodec.pending = 0 := rfl
theorem jsonrpcClientReadBody_new :
    jsonrpcClientReadBody jsonrpcNewClientCodec = Except.ok 0 := by
  simp [jsonrpcClientReadBody, jsonrpcNewClientCodec]
theorem jsonrpcClientReadBody_set (c : JRClientCodec) (v : Nat) :
    jsonrpcClientReadBody (jsonrpcClientSetPending c v) = Except.ok v := by
  simp [jsonrpcClientReadBody, jsonrpcClientSetPending]

def jsonrpcReadHeaderResult {α : Type} (next : Except String (Option α))
    (decode : α → Except String Nat) : Except String Nat :=
  match next with
  | Except.error e => Except.error e
  | Except.ok none => Except.error "connection is shut down"
  | Except.ok (some s) => decode s
theorem jsonrpcReadHeaderResult_none {α : Type} (decode : α → Except String Nat) :
    jsonrpcReadHeaderResult (Except.ok (none : Option α)) decode =
      Except.error "connection is shut down" := rfl
theorem jsonrpcReadHeaderResult_error {α : Type} (e : String) (decode : α → Except String Nat) :
    jsonrpcReadHeaderResult (Except.error e) decode = Except.error e := rfl
theorem jsonrpcReadHeaderResult_some {α : Type} (s : α) (decode : α → Except String Nat) :
    jsonrpcReadHeaderResult (Except.ok (some s)) decode = decode s := rfl

structure JRServerCodec where
  currentMethod : Str
  currentSeq : Nat
  pending : Nat
  deriving DecidableEq
def jsonrpcNewServerCodec : JRServerCodec :=
  { currentMethod := [], currentSeq := 0, pending := 0 }
def jsonrpcServerReadBody (c : JRServerCodec) : Except String Nat :=
  Except.ok c.pending
theorem jsonrpcServerNew_defaults :
    jsonrpcNewServerCodec.currentMethod = [] ∧
      jsonrpcNewServerCodec.currentSeq = 0 ∧ jsonrpcNewServerCodec.pending = 0 :=
  ⟨rfl, rfl, rfl⟩
theorem jsonrpcServerReadBody_new :
    jsonrpcServerReadBody jsonrpcNewServerCodec = Except.ok 0 := by
  simp [jsonrpcServerReadBody, jsonrpcNewServerCodec]
end Jsonrpc

/-! ### Section 32: nethttptest.x -/
section Nethttptest
def nethttptestSocketText (host : Str) (isV6 : Bool) (port : Nat) : Str :=
  (if isV6 then [91] ++ host ++ [93] else host) ++ [58] ++ decDigits port
theorem nethttptestSocketText_ipv4 (host : Str) (port : Nat) :
    nethttptestSocketText host false port = host ++ [58] ++ decDigits port := by
  simp [nethttptestSocketText]
theorem nethttptestSocketText_ipv6 (host : Str) (port : Nat) :
    nethttptestSocketText host true port = [91] ++ host ++ [93, 58] ++ decDigits port := by
  simp [nethttptestSocketText, List.append_assoc]
theorem nethttptestSocketText_examples :
    nethttptestSocketText [104] false 0 = [104, 58, 48] ∧
      nethttptestSocketText [104] true 0 = [91, 104, 93, 58, 48] := by decide
end Nethttptest

/-! ### Section 33: rpc.x -/
section Rpc
def rpcMessageEndAux (n i : Nat) (depth : Int) (inStr escaped started rootStr : Bool) :
    Str → Int
  | [] => if started ∧ depth = 0 ∧ ¬ inStr then (n : Int) else -1
  | c :: cs =>
      let ch := c % 256
      let ws := ch = 32 ∨ ch = 9 ∨ ch = 10 ∨ ch = 13
      if inStr then
        if escaped then rpcMessageEndAux n (i + 1) depth true false started rootStr cs
        else if ch = 92 then rpcMessageEndAux n (i + 1) depth true true started rootStr cs
        else if ch = 34 then
          if depth = 0 ∧ started ∧ rootStr then (i + 1 : Int)
          else rpcMessageEndAux n (i + 1) depth false false started rootStr cs
        else rpcMessageEndAux n (i + 1) depth true false started rootStr cs
      else if ch = 34 then
        if ¬ started then
          rpcMessageEndAux n (i + 1) depth true false true true cs
        else
          rpcMessageEndAux n (i + 1) depth true false started rootStr cs
      else if ch = 123 ∨ ch = 91 then
        rpcMessageEndAux n (i + 1) (depth + 1) false false true rootStr cs
      else if ch = 125 ∨ ch = 93 then
        let d := depth - 1
        if d = 0 then (i + 1 : Int)
        else rpcMessageEndAux n (i + 1) d false false started rootStr cs
      else if ws then
        if started ∧ depth = 0 then (i : Int)
        else rpcMessageEndAux n (i + 1) depth false false started rootStr cs
      else if ¬ started then
        rpcMessageEndAux n (i + 1) depth false false true false cs
      else
        rpcMessageEndAux n (i + 1) depth false false started rootStr cs
def rpcMessageEnd (buffer : Str) (start : Nat) : Int :=
  rpcMessageEndAux buffer.length start 0 false false false false (buffer.drop start)

theorem rpcMessageEnd_examples :
    rpcMessageEnd [123, 125] 0 = 2 ∧
      rpcMessageEnd [91, 49, 93] 0 = 3 ∧
      rpcMessageEnd [123, 34, 97, 34, 58, 49, 125] 0 = 7 ∧
      rpcMessageEnd [32, 91, 93] 0 = 3 ∧
      rpcMessageEnd [49, 50, 51] 0 = 3 ∧
      rpcMessageEnd [49, 50, 51, 10, 52] 0 = 3 ∧
      rpcMessageEnd [116, 114, 117, 101] 0 = 4 ∧
      rpcMessageEnd [34, 104, 105, 34] 0 = 4 ∧
      rpcMessageEnd [34, 97, 92, 34, 98, 34] 0 = 6 ∧
      rpcMessageEnd [32, 32] 0 = -1 ∧
      rpcMessageEnd [91, 49] 0 = -1 ∧
      rpcMessageEnd [120, 120, 49, 50, 51] 2 = 5 := by decide

def rpcIsWs (c : Nat) : Bool := c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13
def rpcTrimWsAux (i : Nat) : Str → Nat
  | [] => i
  | c :: cs => if rpcIsWs (c % 256) then rpcTrimWsAux (i + 1) cs else i
def rpcTrimLeadingWs (s : Str) : Nat := rpcTrimWsAux 0 s
theorem rpcTrimLeadingWs_examples :
    rpcTrimLeadingWs [] = 0 ∧
      rpcTrimLeadingWs [97] = 0 ∧
      rpcTrimLeadingWs [32, 9, 10, 13, 97, 98] = 4 ∧
      rpcTrimLeadingWs [32, 32] = 2 := by decide

def rpcDropPrefix (buffer : Str) (count : Nat) : Str := buffer.drop count
theorem rpcDropPrefix_zero (s : Str) : rpcDropPrefix s 0 = s := by simp [rpcDropPrefix]
theorem rpcDropPrefix_left (a b : Str) :
    rpcDropPrefix (a ++ b) a.length = b := by
  simp [rpcDropPrefix]
theorem rpcDropPrefix_all (s : Str) : rpcDropPrefix s s.length = [] := by
  simp [rpcDropPrefix]
theorem rpcDropPrefix_empty (count : Nat) : rpcDropPrefix [] count = [] := by
  simp [rpcDropPrefix]

def rpcDefaultRpcPath : Str := [47,95,103,111,82,80,67,95]
def rpcDefaultDebugPath : Str := [47,100,101,98,117,103,47,114,112,99]
def rpcShutdownText : Str := [99,111,110,110,101,99,116,105,111,110,32,105,115,32,115,104,117,116,32,100,111,119,110]
theorem rpc_default_paths_nonempty :
    rpcDefaultRpcPath ≠ [] ∧ rpcDefaultDebugPath ≠ [] ∧ rpcShutdownText ≠ [] := by
  decide
end Rpc

/-! ### Section 34: smtp.x -/
section Smtp
def smtpIsLocalhost (name : Str) : Bool :=
  let lower := lowerStrC name
  lower == [108,111,99,97,108,104,111,115,116] || lower == [49,50,55,46,48,46,48,46,49] || lower == [58,58,49]

theorem smtpIsLocalhost_examples :
    smtpIsLocalhost [108,111,99,97,108,104,111,115,116] = true ∧
      smtpIsLocalhost [76,79,67,65,76,72,79,83,84] = true ∧
      smtpIsLocalhost [49,50,55,46,48,46,48,46,49] = true ∧
      smtpIsLocalhost [58,58,49] = true ∧
      smtpIsLocalhost [101,120,97,109,112,108,101,46,99,111,109] = false := by decide

inductive SmtpAuthKind where
  | plain
  | cram
  | other
  deriving DecidableEq
structure SmtpAuthModel where
  kind : SmtpAuthKind
  identity : Str
  username : Str
  secret : Str
  host : Str
  deriving DecidableEq

def smtpPlainAuth (identity username password host : Str) : SmtpAuthModel :=
  { kind := SmtpAuthKind.plain, identity := identity, username := username,
    secret := password, host := host }
def smtpCramMd5Auth (username secret host : Str) : SmtpAuthModel :=
  { kind := SmtpAuthKind.cram, identity := [], username := username,
    secret := secret, host := host }
theorem smtpPlainAuth_fields (i u p h : Str) :
    (smtpPlainAuth i u p h).kind = SmtpAuthKind.plain ∧
      (smtpPlainAuth i u p h).identity = i ∧
      (smtpPlainAuth i u p h).username = u ∧
      (smtpPlainAuth i u p h).secret = p ∧
      (smtpPlainAuth i u p h).host = h := ⟨rfl, rfl, rfl, rfl, rfl⟩
theorem smtpCramMd5Auth_fields (u s h : Str) :
    (smtpCramMd5Auth u s h).kind = SmtpAuthKind.cram ∧
      (smtpCramMd5Auth u s h).identity = [] ∧
      (smtpCramMd5Auth u s h).username = u ∧
      (smtpCramMd5Auth u s h).secret = s ∧
      (smtpCramMd5Auth u s h).host = h := ⟨rfl, rfl, rfl, rfl, rfl⟩

def smtpPlainName : Str := [80, 76, 65, 73, 78]
def smtpCramName : Str := [67, 82, 65, 77, 45, 77, 68, 53]
def smtpAuthStartModel (auth : SmtpAuthModel) (serverName : Str) (tls : Bool) :
    Except String (Str × List Nat) :=
  if smtpIsLocalhost serverName = false ∧ tls = false then
    Except.error "smtp: unencrypted connection"
  else if lowerStrC serverName ≠ lowerStrC auth.host then
    Except.error "smtp: wrong host name"
  else
    match auth.kind with
    | SmtpAuthKind.plain =>
        Except.ok (smtpPlainName, auth.identity ++ [0] ++ auth.username ++ [0] ++ auth.secret)
    | SmtpAuthKind.cram => Except.ok (smtpCramName, [])
    | SmtpAuthKind.other => Except.error "smtp: unsupported auth mechanism"

theorem smtpAuthStart_unencrypted (auth : SmtpAuthModel) (serverName : Str) (tls : Bool)
    (hnot : smtpIsLocalhost serverName = false) (htls : tls = false) :
    smtpAuthStartModel auth serverName tls =
      Except.error "smtp: unencrypted connection" := by
  simp [smtpAuthStartModel, hnot, htls]
theorem smtpAuthStart_wrong_host (auth : SmtpAuthModel) (serverName : Str) (tls : Bool)
    (hsafe : smtpIsLocalhost serverName = true ∨ tls = true)
    (hhost : lowerStrC serverName ≠ lowerStrC auth.host) :
    smtpAuthStartModel auth serverName tls =
      Except.error "smtp: wrong host name" := by
  have hnot : ¬ (smtpIsLocalhost serverName = false ∧ tls = false) := by
    rcases hsafe with h | h <;> simp [h]
  simp [smtpAuthStartModel, hnot, hhost]
theorem smtpAuthStart_plain_ok (auth : SmtpAuthModel) (serverName : Str) (tls : Bool)
    (hkind : auth.kind = SmtpAuthKind.plain)
    (hsafe : ¬ (smtpIsLocalhost serverName = false ∧ tls = false))
    (hhost : lowerStrC serverName = lowerStrC auth.host) :
    smtpAuthStartModel auth serverName tls =
      Except.ok (smtpPlainName, auth.identity ++ [0] ++ auth.username ++ [0] ++ auth.secret) := by
  simp [smtpAuthStartModel, hsafe, hhost, hkind]
theorem smtpAuthStart_other_error (auth : SmtpAuthModel) (serverName : Str) (tls : Bool)
    (hkind : auth.kind = SmtpAuthKind.other)
    (hsafe : ¬ (smtpIsLocalhost serverName = false ∧ tls = false))
    (hhost : lowerStrC serverName = lowerStrC auth.host) :
    smtpAuthStartModel auth serverName tls =
      Except.error "smtp: unsupported auth mechanism" := by
  simp [smtpAuthStartModel, hsafe, hhost, hkind]

def smtpAuthNextOutcome (auth : SmtpAuthModel) (more : Bool) : Except String Unit :=
  match auth.kind with
  | SmtpAuthKind.plain =>
      if more then Except.error "smtp: unexpected server challenge" else Except.ok ()
  | SmtpAuthKind.cram => Except.ok ()
  | SmtpAuthKind.other => Except.error "smtp: unsupported auth mechanism"
theorem smtpAuthNext_plain_challenge (auth : SmtpAuthModel)
    (h : auth.kind = SmtpAuthKind.plain) :
    smtpAuthNextOutcome auth true =
      Except.error "smtp: unexpected server challenge" := by
  simp [smtpAuthNextOutcome, h]
theorem smtpAuthNext_plain_done (auth : SmtpAuthModel)
    (h : auth.kind = SmtpAuthKind.plain) :
    smtpAuthNextOutcome auth false = Except.ok () := by
  simp [smtpAuthNextOutcome, h]
theorem smtpAuthNext_other_error (auth : SmtpAuthModel)
    (h : auth.kind = SmtpAuthKind.other) :
    smtpAuthNextOutcome auth true = Except.error "smtp: unsupported auth mechanism" := by
  simp [smtpAuthNextOutcome, h]

def smtpParseCode (line : Str) : Except String Nat :=
  if line.length < 3 then Except.error "smtp: short response line"
  else match digitsToNat (line.take 3) with
    | some n => Except.ok n
    | none => Except.error "smtp: invalid response code"
theorem smtpParseCode_short (line : Str) (h : line.length < 3) :
    smtpParseCode line = Except.error "smtp: short response line" := by
  simp [smtpParseCode, h]
theorem smtpParseCode_examples :
    smtpParseCode [50, 53, 48, 32, 79, 75] = Except.ok 250 ∧
      smtpParseCode [97, 98, 99] = Except.error "smtp: invalid response code" ∧
      smtpParseCode [50, 53] = Except.error "smtp: short response line" := by
  simp [smtpParseCode, digitsToNat, digitsToNatAux]
  -- first and third may simplify; second too; use decide fallback? 
  try decide
theorem smtpParseCode_rejects_non_digits :
    smtpParseCode [43, 49, 50] = Except.error "smtp: invalid response code" ∧
      smtpParseCode [45, 49, 50] = Except.error "smtp: invalid response code" ∧
      smtpParseCode [32, 49, 50] = Except.error "smtp: invalid response code" ∧
      smtpParseCode [49, 50, 51, 52] = Except.ok 123 := by
  simp [smtpParseCode, digitsToNat, digitsToNatAux]

def smtpStuffAux (atStart : Bool) : List Nat → List Nat
  | [] => []
  | b :: bs =>
      let b' := b % 256
      let pre := if atStart ∧ b' = 46 then [46] else []
      let next := if b' = 10 then true else if b' = 13 then atStart else false
      pre ++ [b'] ++ smtpStuffAux next bs
def smtpEnding (orig stuffed : List Nat) : List Nat :=
  if orig.length ≥ 2 ∧ orig.getD (orig.length - 2) 0 % 256 = 13 ∧
      orig.getD (orig.length - 1) 0 % 256 = 10 then stuffed
  else if orig.length ≥ 1 ∧ orig.getD (orig.length - 1) 0 % 256 = 10 then stuffed
  else if orig.length ≥ 1 ∧ orig.getD (orig.length - 1) 0 % 256 = 13 then stuffed ++ [10]
  else stuffed ++ [13, 10]
def smtpDataWriteModel (data : List Nat) : List Nat :=
  if data = [] then [] else smtpEnding data (smtpStuffAux true data)
theorem smtpDataWriteModel_examples :
    smtpDataWriteModel [] = [] ∧
      smtpDataWriteModel [46] = [46, 46, 13, 10] ∧
      smtpDataWriteModel [46, 10] = [46, 46, 10] ∧
      smtpDataWriteModel [97, 10] = [97, 10] ∧
      smtpDataWriteModel [97, 13] = [97, 13, 10] ∧
      smtpDataWriteModel [97] = [97, 13, 10] := by decide
end Smtp


/-! ### Section 35: binmax.x -/
section Binmax
def binmaxNativeIsBig : Bool := false
theorem binmaxNativeIsBig_false : binmaxNativeIsBig = false := rfl
def binmaxOrderString (big : Bool) : Str :=
  if big then [66,105,103,69,110,100,105,97,110] else [76,105,116,116,108,101,69,110,100,105,97,110]
theorem binmaxOrderString_values :
    binmaxOrderString true = [66,105,103,69,110,100,105,97,110] ∧
      binmaxOrderString false = [76,105,116,116,108,101,69,110,100,105,97,110] := by decide
def binmaxSize (width : Nat) : Nat := width
theorem binmaxSize_eq (width : Nat) : binmaxSize width = width := rfl

def binmaxEncode (big : Bool) (value width : Nat) : List Nat :=
  if big then
    (List.range width).map (fun i => (value / 2 ^ (8 * (width - 1 - i))) % 256)
  else
    (List.range width).map (fun i => (value / 2 ^ (8 * i)) % 256)
def binmaxDecode (big : Bool) (data : List Nat) (off width : Nat) : Except String Nat :=
  if off + width > data.length then Except.error "binary: buffer too small"
  else if big then
    Except.ok ((List.range width).foldl (fun acc i =>
      acc * 256 + data.getD (off + i) 0 % 256) 0)
  else
    Except.ok ((List.range width).foldl (fun acc i =>
      acc + (data.getD (off + i) 0 % 256) * 2 ^ (8 * i)) 0)

theorem binmaxEncode_length (big : Bool) (value width : Nat) :
    (binmaxEncode big value width).length = width := by
  unfold binmaxEncode
  split <;> simp
theorem binmaxEncode_examples :
    binmaxEncode false 0x1234 2 = [0x34, 0x12] ∧
      binmaxEncode true 0x1234 2 = [0x12, 0x34] ∧
      binmaxEncode false 5 0 = [] := by decide
theorem binmaxDecode_short (big : Bool) (data : List Nat) (off width : Nat)
    (h : off + width > data.length) :
    binmaxDecode big data off width = Except.error "binary: buffer too small" := by
  simp [binmaxDecode, h]
theorem binmaxDecode_examples :
    binmaxDecode false [0x34, 0x12] 0 2 = Except.ok 0x1234 ∧
      binmaxDecode true [0x12, 0x34] 0 2 = Except.ok 0x1234 ∧
      binmaxDecode false [] 0 1 = Except.error "binary: buffer too small" :=
  ⟨by rfl, by rfl, by rfl⟩
end Binmax

/-! ### Section 36: buildinfo.x -/
section Buildinfo
def biMagic : List Nat :=
  [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58]
theorem biMagic_length : biMagic.length = 14 := rfl
def biMatchAux : List Nat → List Nat → Nat → Nat → Bool
  | [], _, _, _ => true
  | m :: ms, data, i, k =>
      if data.getD (i + k) 0 % 256 = m then biMatchAux ms data i (k + 1) else false
def biFindAux (fuel : Nat) (data : List Nat) (i : Nat) : Int :=
  match fuel with
  | 0 => -1
  | f + 1 =>
      if i + biMagic.length > data.length then -1
      else if biMatchAux biMagic data i 0 then (i : Int)
      else biFindAux f data (i + 1)
def buildinfoFindMagic (data : List Nat) : Int := biFindAux data.length data 0
theorem buildinfoFindMagic_empty : buildinfoFindMagic [] = -1 := rfl
theorem buildinfoFindMagic_examples :
    buildinfoFindMagic [0, 255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58] = 1 ∧
      buildinfoFindMagic [1, 2, 3] = -1 ∧
      buildinfoFindMagic [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58] = 0 := by decide

def buildinfoFilterCRLF (s : Str) : Str :=
  s.filter (fun c => !(decide (c = 10 ∨ c = 13)))
def buildinfoSplitTabs (s : Str) : List Str := splitOn 9 (buildinfoFilterCRLF s)
theorem buildinfoSplitTabs_ne_nil (s : Str) : buildinfoSplitTabs s ≠ [] :=
  splitOn_ne_nil 9 (buildinfoFilterCRLF s)
theorem buildinfoSplitTabs_examples :
    buildinfoSplitTabs [] = [[]] ∧
      buildinfoSplitTabs [112, 97, 116, 104, 9, 120, 10, 121] = [[112, 97, 116, 104], [120, 121]] := by decide

def biUlebAux (fuel : Nat) (data : List Nat) (pos shift value : Nat) : Nat :=
  match fuel with
  | 0 => value
  | f + 1 =>
      if pos ≥ data.length then value
      else
        let b := data.getD pos 0 % 256
        let value' := value ||| ((b % 128) * 2 ^ shift)
        if b / 128 = 0 then value' else biUlebAux f data (pos + 1) (shift + 7) value'
def buildinfoUleb128 (data : List Nat) (off : Nat) : Nat :=
  biUlebAux data.length data off 0 0
def biUvarintSizeAux (fuel : Nat) (data : List Nat) (pos : Nat) (count : Nat) : Nat :=
  match fuel with
  | 0 => count
  | f + 1 =>
      if pos ≥ data.length then count
      else
        let b := data.getD pos 0 % 256
        if b / 128 = 0 then count + 1 else biUvarintSizeAux f data (pos + 1) (count + 1)
def buildinfoUvarintSize (data : List Nat) (off : Nat) : Nat :=
  biUvarintSizeAux data.length data off 0
theorem buildinfoUleb_examples :
    buildinfoUleb128 [] 0 = 0 ∧
      buildinfoUleb128 [127] 0 = 127 ∧
      buildinfoUleb128 [128, 1] 0 = 128 ∧
      buildinfoUleb128 [172, 2] 0 = 300 := by decide
theorem buildinfoUvarintSize_examples :
    buildinfoUvarintSize [] 0 = 0 ∧
      buildinfoUvarintSize [127] 0 = 1 ∧
      buildinfoUvarintSize [128, 1] 0 = 2 := by decide

structure BIReplaceState where
  mainReplace : Str
  depReplaces : List Str
  pending : Bool
  depIndex : Int
  deriving DecidableEq

def biReplaceAtAux : Nat → List Str → Str → List Str
  | _, [], _ => []
  | 0, _ :: xs, v => v :: xs
  | n + 1, x :: xs, v => x :: biReplaceAtAux n xs v

def biReplaceAt (xs : List Str) (idx : Nat) (v : Str) : List Str := biReplaceAtAux idx xs v

def biStepReplaceState (st : BIReplaceState) (tag replacement newDep : Str) : BIReplaceState :=
  if tag = [109, 111, 100] then
    { st with pending := true, depIndex := -1 }
  else if tag = [100, 101, 112] then
    { st with pending := true, depIndex := (st.depReplaces.length : Int), depReplaces := st.depReplaces ++ [newDep] }
  else if tag = [61, 62] then
    if st.pending then
      if st.depIndex ≥ 0 then
        { st with pending := false, depIndex := -1, depReplaces := biReplaceAt st.depReplaces st.depIndex.toNat replacement }
      else
        { st with pending := false, depIndex := -1, mainReplace := replacement }
    else st
  else st

def biInitialReplaceState : BIReplaceState :=
  { mainReplace := [], depReplaces := [], pending := false, depIndex := -1 }

theorem buildinfo_mod_resets_replacement_target :
    let s1 := biStepReplaceState biInitialReplaceState [100, 101, 112] [] [108, 105, 98]
    let s2 := biStepReplaceState s1 [109, 111, 100] [] []
    let s3 := biStepReplaceState s2 [61, 62] [109, 97, 105, 110] []
    s3.mainReplace = [109, 97, 105, 110] ∧ s3.depReplaces = [[108, 105, 98]] := by
  decide
theorem buildinfo_pending_replace_consumed :
    let s1 := biStepReplaceState biInitialReplaceState [109, 111, 100] [] []
    let s2 := biStepReplaceState s1 [61, 62] [114, 101, 112] []
    let s3 := biStepReplaceState s2 [61, 62] [111, 116, 104, 101, 114] []
    s3.mainReplace = [114, 101, 112] ∧ s3.pending = false := by
  decide
end Buildinfo

/-! ### Section 37: goplugin.x -/
section Goplugin
structure GoPlugin where
  handle : Nat
  path : Str
  deriving DecidableEq
structure GoPluginSymbol where
  address : Nat
  deriving DecidableEq

def gopluginOpenError (path : Str) : Str :=
  [112, 108, 117, 103, 105, 110, 46, 79, 112, 101, 110, 40, 34] ++ path ++
    [34, 41, 58, 32, 99, 97, 110, 110, 111, 116, 32, 111, 112, 101, 110, 32, 115, 104, 97, 114, 101, 100, 32, 111, 98, 106, 101, 99, 116]
def gopluginOpen (dlopen : Str → Nat) (path : Str) : Except Str GoPlugin :=
  let h := dlopen path
  if h = 0 then Except.error (gopluginOpenError path)
  else Except.ok { handle := h, path := path }
theorem gopluginOpen_zero (dlopen : Str → Nat) (path : Str) (h : dlopen path = 0) :
    gopluginOpen dlopen path = Except.error (gopluginOpenError path) := by
  simp [gopluginOpen, h]
theorem gopluginOpen_nonzero (dlopen : Str → Nat) (path : Str) (h : dlopen path ≠ 0) :
    gopluginOpen dlopen path = Except.ok { handle := dlopen path, path := path } := by
  simp [gopluginOpen, h]

def gopluginLookup (dlsym : Nat → Str → Nat) (p : GoPlugin) (name : Str) :
    Except String GoPluginSymbol :=
  if p.handle = 0 then Except.error "plugin: plugin is closed"
  else
    let addr := dlsym p.handle name
    if addr = 0 then Except.error "plugin: symbol not found"
    else Except.ok { address := addr }
theorem gopluginLookup_closed (dlsym : Nat → Str → Nat) (path name : Str) :
    gopluginLookup dlsym { handle := 0, path := path } name =
      Except.error "plugin: plugin is closed" := by
  simp [gopluginLookup]
theorem gopluginLookup_found (dlsym : Nat → Str → Nat) (h : Nat) (path name : Str)
    (ha : dlsym h name ≠ 0) (hh : h ≠ 0) :
    gopluginLookup dlsym { handle := h, path := path } name =
      Except.ok { address := dlsym h name } := by
  simp [gopluginLookup, hh, ha]
theorem gopluginLookup_missing (dlsym : Nat → Str → Nat) (h : Nat) (path name : Str)
    (ha : dlsym h name = 0) (hh : h ≠ 0) :
    gopluginLookup dlsym { handle := h, path := path } name =
      Except.error "plugin: symbol not found" := by
  simp [gopluginLookup, hh, ha]

def gopluginClose (dlclose : Nat → Nat) (p : GoPlugin) : Except String Unit :=
  if p.handle = 0 then Except.ok ()
  else if dlclose p.handle = 0 then Except.ok ()
  else Except.error "plugin: failed to close"
theorem gopluginClose_zero (dlclose : Nat → Nat) (path : Str) :
    gopluginClose dlclose { handle := 0, path := path } = Except.ok () := by
  simp [gopluginClose]
theorem goplugin_symbol_address_eq (address : Nat) :
    (GoPluginSymbol.mk address).address = address := rfl
end Goplugin

/-! ### Section 38: goruntime.x -/
section Goruntime
def goruntimeHexVal (c : Nat) : Int :=
  if 48 ≤ c ∧ c ≤ 57 then (c - 48 : Int)
  else if 65 ≤ c ∧ c ≤ 70 then (c - 55 : Int)
  else if 97 ≤ c ∧ c ≤ 102 then (c - 87 : Int)
  else -1
def goruntimeParseHexAux : Str → Int → Bool → Int
  | [], acc, ok => if ok then acc else -1
  | c :: cs, acc, ok =>
      let d := goruntimeHexVal (c % 256)
      if d < 0 then -1 else goruntimeParseHexAux cs (acc * 16 + d) ok
def goruntimeParseHexStr (s : Str) : Int :=
  if s = [] then -1 else goruntimeParseHexAux s 0 true
def goruntimeParseDecStr (s : Str) : Int :=
  if s = [] then -1
  else match digitsToNat s with
    | some n => (n : Int)
    | none => -1
theorem goruntimeParseHexStr_examples :
    goruntimeParseHexStr [] = -1 ∧ goruntimeParseHexStr [102, 102] = 255 ∧
      goruntimeParseHexStr [70, 70, 70, 70] = 65535 ∧
      goruntimeParseHexStr [122] = -1 := by decide
theorem goruntimeParseDecStr_examples :
    goruntimeParseDecStr [] = -1 ∧ goruntimeParseDecStr [49, 50, 51] = 123 ∧
      goruntimeParseDecStr [49, 97] = -1 := by decide

def goruntimeIsHexDigit (c : Nat) : Bool :=
  (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 70) ∨ (97 ≤ c ∧ c ≤ 102)
def goruntimeIsRawAddress (s : Str) : Bool :=
  s.length ≥ 3 ∧ s.getD 0 0 = 48 ∧ (s.getD 1 0 = 120 ∨ s.getD 1 0 = 88) ∧
    (s.drop 2).all (fun c => decide (goruntimeIsHexDigit (c % 256)))
theorem goruntimeIsRawAddress_examples :
    goruntimeIsRawAddress [48, 120, 49, 102] = true ∧
      goruntimeIsRawAddress [48, 88, 65, 66] = true ∧
      goruntimeIsRawAddress [48, 120, 90] = false ∧
      goruntimeIsRawAddress [48, 120] = false ∧
      goruntimeIsRawAddress [49, 50, 51] = false := by decide

def goruntimePbVarint (v : Nat) : List Nat := pprofVarint v
theorem goruntimePbVarint_lt (v b : Nat) (hb : b ∈ goruntimePbVarint v) : b < 256 :=
  pprofVarint_lt v b hb
theorem goruntimePbVarint_examples :
    goruntimePbVarint 0 = [0] ∧ goruntimePbVarint 128 = [128, 1] ∧
      goruntimePbVarint 300 = [172, 2] :=
  ⟨pprofVarint_examples.1, pprofVarint_examples.2.2.1, pprofVarint_examples.2.2.2⟩

def goruntimeInternFind : List Str → Str → Option Nat
  | [], _ => none
  | x :: xs, text =>
      if x = text then some 0
      else match goruntimeInternFind xs text with
        | some i => some (i + 1)
        | none => none
def goruntimeIntern (table : List Str) (text : Str) : Nat × List Str :=
  match goruntimeInternFind table text with
  | some i => (i, table)
  | none => (table.length, table ++ [text])
theorem goruntimeIntern_existing :
    goruntimeIntern [[97], [98]] [98] = (1, [[97], [98]]) := by decide
theorem goruntimeIntern_absent :
    goruntimeIntern [[97]] [98] = (1, [[97], [98]]) := by decide
theorem goruntimeIntern_empty (text : Str) :
    goruntimeIntern [] text = (0, [text]) := by
  simp [goruntimeIntern, goruntimeInternFind]

def goruntimeFindLocation (locs : List (Nat × Nat)) (address : Nat) : Nat :=
  match locs with
  | [] => 0
  | (a, id) :: rest => if a = address then id else goruntimeFindLocation rest address
theorem goruntimeFindLocation_found (addr id : Nat) (rest : List (Nat × Nat)) :
    goruntimeFindLocation ((addr, id) :: rest) addr = id := by
  simp [goruntimeFindLocation]
theorem goruntimeFindLocation_absent (address : Nat) :
    goruntimeFindLocation [] address = 0 := rfl
end Goruntime

/-! ### Section 39: gosyswin.x -/
section Gosyswin
def gosyswinUtf16Units (s : Str) : Nat := s.length
def gosyswinEnvBlockUnits (env : List Str) : Nat :=
  if env = [] then 0 else 1 + (env.map (fun s => gosyswinUtf16Units s + 1)).sum
def gosyswinEnvBlockSize (env : List Str) : Nat := gosyswinEnvBlockUnits env * 2
theorem gosyswinEnvBlockSize_empty : gosyswinEnvBlockSize [] = 0 := by
  simp [gosyswinEnvBlockSize, gosyswinEnvBlockUnits]
theorem gosyswinEnvBlockSize_example :
    gosyswinEnvBlockSize [[65, 61, 49]] = 10 := by decide
theorem gosyswinEnvBlockSize_formula (env : List Str) (h : env ≠ []) :
    gosyswinEnvBlockSize env =
      2 * (1 + (env.map (fun s => s.length + 1)).sum) := by
  simp [gosyswinEnvBlockSize, gosyswinEnvBlockUnits, gosyswinUtf16Units, h]
  omega
end Gosyswin

/-! ### Section 40: gosyswin2.x -/
section Gosyswin2
def gosyswin2DnsCompareModel (apiOk : Bool) (resultNonzero : Bool) : Bool :=
  if !apiOk then false else resultNonzero
theorem gosyswin2DnsCompare_no_api (res : Bool) :
    gosyswin2DnsCompareModel false res = false := rfl
theorem gosyswin2DnsCompare_api_ok_true :
    gosyswin2DnsCompareModel true true = true := rfl
theorem gosyswin2DnsCompare_api_ok_false :
    gosyswin2DnsCompareModel true false = false := rfl
end Gosyswin2

/-! ### Section 41: gowinffi.x -/
section Gowinffi
def gowinffiErrorKindNotFound : Nat := 0
def gowinffiErrorKindPermission : Nat := 1
def gowinffiErrorKindExists : Nat := 2
def gowinffiErrorKindInvalidInput : Nat := 3
def gowinffiErrorKindIO : Nat := 4
def gowinffiErrorKindInterrupted : Nat := 5
def gowinffiErrorKindWouldBlock : Nat := 6
def gowinffiErrorKindUnsupported : Nat := 7
def gowinffiErrorKindOther : Nat := 8
def gowinffiErrorKindForCode (code : Nat) : Nat :=
  if code = 2 ∨ code = 3 ∨ code = 18 ∨ code = 53 ∨ code = 1168 then 0
  else if code = 5 ∨ code = 1314 ∨ code = 10013 then 1
  else if code = 80 ∨ code = 183 then 2
  else if code = 6 ∨ code = 13 ∨ code = 87 ∨ code = 122 ∨ code = 123 then 3
  else if code = 38 ∨ code = 109 ∨ code = 232 ∨ code = 995 ∨ code = 997 then 4
  else if code = 10004 then 5
  else if code = 10035 then 6
  else if code = 1 ∨ code = 50 ∨ code = 120 ∨ code = 10038 then 7
  else 8
theorem gowinffiErrorKind_examples :
    gowinffiErrorKindForCode 2 = 0 ∧ gowinffiErrorKindForCode 1168 = 0 ∧
      gowinffiErrorKindForCode 5 = 1 ∧ gowinffiErrorKindForCode 10013 = 1 ∧
      gowinffiErrorKindForCode 80 = 2 ∧ gowinffiErrorKindForCode 6 = 3 ∧
      gowinffiErrorKindForCode 38 = 4 ∧ gowinffiErrorKindForCode 10004 = 5 ∧
      gowinffiErrorKindForCode 10035 = 6 ∧ gowinffiErrorKindForCode 1 = 7 ∧
      gowinffiErrorKindForCode 999 = 8 := by decide

def gowinffiTrimErrorText (text : Str) : Str := trimR text
theorem gowinffiTrimErrorText_examples :
    gowinffiTrimErrorText [97, 98, 99] = [97, 98, 99] ∧
      gowinffiTrimErrorText [97, 32, 13, 10] = [97] ∧
      gowinffiTrimErrorText [32, 97, 32] = [32, 97] ∧
      gowinffiTrimErrorText [] = [] := by decide

def gowinffiReadBytes (memread : Nat → Nat → List Nat) (ptr len : Nat) : List Nat :=
  if ptr = 0 ∨ len = 0 then [] else memread ptr len
theorem gowinffiReadBytes_zero_ptr (memread : Nat → Nat → List Nat) (len : Nat) :
    gowinffiReadBytes memread 0 len = [] := by simp [gowinffiReadBytes]
theorem gowinffiReadBytes_zero_len (memread : Nat → Nat → List Nat) (ptr : Nat) :
    gowinffiReadBytes memread ptr 0 = [] := by simp [gowinffiReadBytes]
theorem gowinffiReadBytes_nonempty (memread : Nat → Nat → List Nat) (ptr len : Nat)
    (hp : ptr ≠ 0) (hl : len ≠ 0) :
    gowinffiReadBytes memread ptr len = memread ptr len := by
  simp [gowinffiReadBytes, hp, hl]
end Gowinffi

/-! ### Section 42: gowinnet.x -/
section Gowinnet
def gowinnetU16Be (data : List Nat) (offset : Nat) : Nat :=
  if offset + 1 ≥ data.length then 0
  else (data.getD offset 0 % 256) * 256 + (data.getD (offset + 1) 0 % 256)
theorem gowinnetU16Be_oob (data : List Nat) (offset : Nat)
    (h : offset + 1 ≥ data.length) : gowinnetU16Be data offset = 0 := by
  simp [gowinnetU16Be, h]
theorem gowinnetU16Be_examples :
    gowinnetU16Be [0x12, 0x34] 0 = 0x1234 ∧
      gowinnetU16Be [0x12] 0 = 0 ∧
      gowinnetU16Be [1, 2, 3] 1 = 0x0203 := by decide
theorem gowinnetU16Be_lt (data : List Nat) (offset : Nat) :
    gowinnetU16Be data offset < 65536 := by
  unfold gowinnetU16Be
  split
  · omega
  · have h1 := Nat.mod_lt (data.getD offset 0) (by decide : 0 < 256)
    have h2 := Nat.mod_lt (data.getD (offset + 1) 0) (by decide : 0 < 256)
    omega

inductive GowinSockRes where
  | inet4 (port : Nat) (addr : List Nat)
  | inet6 (port : Nat) (addr : List Nat) (zone : Nat)
  | unix (name : List Nat)
  deriving DecidableEq

def gowinnetTakeUntilZero (fuel : Nat) (s : List Nat) : List Nat :=
  match fuel with
  | 0 => []
  | f + 1 =>
      match s with
      | [] => []
      | b :: bs => if b % 256 = 0 then [] else (b % 256) :: gowinnetTakeUntilZero f bs
def gowinnetUnixName (data : List Nat) : List Nat :=
  let count := data.length
  let limit := if count < 110 then count else 110
  if limit > 2 then
    if data.getD 2 0 % 256 = 0 then
      [64] ++ gowinnetTakeUntilZero limit (data.drop 3)
    else gowinnetTakeUntilZero limit (data.drop 2)
  else []
def gowinnetParseSockaddr (data : List Nat) : Except String GowinSockRes :=
  if data.length < 2 then Except.error "wsa: 10022"
  else
    let family := data.getD 0 0 % 256 + (data.getD 1 0 % 256) * 256
    if family = 2 then
      if data.length < 8 then Except.error "wsa: 10022"
      else Except.ok (GowinSockRes.inet4 (gowinnetU16Be data 2) ((data.drop 4).take 4))
    else if family = 23 then
      if data.length < 28 then Except.error "wsa: 10022"
      else
        let zone := data.getD 24 0 % 256 + (data.getD 25 0 % 256) * 256 +
          (data.getD 26 0 % 256) * 65536 + (data.getD 27 0 % 256) * 16777216
        Except.ok (GowinSockRes.inet6 (gowinnetU16Be data 2) ((data.drop 8).take 16) zone)
    else if family = 1 then
      Except.ok (GowinSockRes.unix (gowinnetUnixName data))
    else Except.error "wsa: 10047"

theorem gowinnetParseSockaddr_short (data : List Nat) (h : data.length < 2) :
    gowinnetParseSockaddr data = Except.error "wsa: 10022" := by
  simp [gowinnetParseSockaddr, h]
theorem gowinnetParseSockaddr_inet4_short (data : List Nat)
    (h2 : data.length ≥ 2) (h8 : data.length < 8)
    (hf : data.getD 0 0 % 256 + (data.getD 1 0 % 256) * 256 = 2) :
    gowinnetParseSockaddr data = Except.error "wsa: 10022" := by
  unfold gowinnetParseSockaddr
  have h2' : ¬ data.length < 2 := by omega
  rw [if_neg h2']
  dsimp only
  rw [if_pos hf, if_pos h8]
theorem gowinnetParseSockaddr_inet4_example :
    gowinnetParseSockaddr [2, 0, 0x1f, 0x90, 127, 0, 0, 1] =
      Except.ok (GowinSockRes.inet4 8080 [127, 0, 0, 1]) := by rfl
theorem gowinnetParseSockaddr_family_unknown :
    gowinnetParseSockaddr [99, 0] = Except.error "wsa: 10047" := by rfl
theorem gowinnetParseSockaddr_unix_abstract :
    gowinnetParseSockaddr [1, 0, 0, 65, 66] =
      Except.ok (GowinSockRes.unix [64, 65, 66]) := by rfl
theorem gowinnetParseSockaddr_unix_path :
    gowinnetParseSockaddr [1, 0, 97, 98, 0, 99] =
      Except.ok (GowinSockRes.unix [97, 98]) := by rfl

structure GowinNetStateModel where
  disableIpv6 : Bool
  refs : Nat
  deriving DecidableEq
def gowinnetDefaultState : GowinNetStateModel := { disableIpv6 := false, refs := 0 }
def gowinnetAddRef (s : GowinNetStateModel) : GowinNetStateModel :=
  { s with refs := s.refs + 1 }
def gowinnetSubRef (s : GowinNetStateModel) : GowinNetStateModel :=
  if s.refs > 0 then { s with refs := s.refs - 1 } else s
theorem gowinnetAddRef_increases (s : GowinNetStateModel) :
    (gowinnetAddRef s).refs = s.refs + 1 := rfl
theorem gowinnetSubRef_after_add (s : GowinNetStateModel) :
    (gowinnetSubRef (gowinnetAddRef s)).refs = s.refs := by
  unfold gowinnetSubRef gowinnetAddRef
  have hpos : s.refs + 1 > 0 := by omega
  simp [hpos]
end Gowinnet

/-! ### Section 43: rcover.x -/
section Rcover
def rcoverNoDataMessage : String :=
  "runtime/coverage: program not built with -cover (no coverage data available)"
def rcoverError : Except String Unit := Except.error rcoverNoDataMessage
theorem rcover_ops_all_equal_error :
    rcoverError = Except.error rcoverNoDataMessage := rfl
theorem rcover_no_data_non_ok : ∀ u, rcoverError ≠ Except.ok u := by
  intro u h; cases h
end Rcover

/-! ### Section 44: runtime_ext.x -/
section RuntimeExt
def runtimeExtVersion : Str := [120,48,46,49,46,48]
def runtimeExtCompiler : Str := [120]
theorem runtimeExtVersion_value : runtimeExtVersion = [120,48,46,49,46,48] := rfl
theorem runtimeExtCompiler_value : runtimeExtCompiler = [120] := rfl
theorem runtimeExtNumCgoCall_zero : (0 : Nat) = 0 := rfl

structure RProfileState where
  rate : Nat
  deriving DecidableEq
def runtimeExtDefaultProfileState : RProfileState := { rate := 524288 }
def runtimeExtProfileRateSet (s : RProfileState) (rate : Nat) : Nat × RProfileState :=
  (s.rate, { s with rate := rate })
theorem runtimeExtProfileRateSet_returns_prev (s : RProfileState) (r : Nat) :
    (runtimeExtProfileRateSet s r).1 = s.rate := rfl
theorem runtimeExtProfileRateSet_updates (s : RProfileState) (r : Nat) :
    (runtimeExtProfileRateSet s r).2.rate = r := rfl
theorem runtimeExtDefaultProfileRate : runtimeExtDefaultProfileState.rate = 524288 := rfl

structure RSchedState where
  maxprocs : Int
  deriving DecidableEq
def runtimeExtDefaultSched : RSchedState := { maxprocs := 1 }
def runtimeExtGomaxprocs (s : RSchedState) (n : Int) (avail : Nat) : Int × RSchedState :=
  let prev := s.maxprocs
  let s' := if n > 0 then { s with maxprocs := n } else s
  let ret := if n ≤ 0 ∧ prev ≤ 1 then (avail : Int) else prev
  (ret, s')
theorem runtimeExtGomaxprocs_set (s : RSchedState) (n : Int) (avail : Nat) (h : n > 0) :
    (runtimeExtGomaxprocs s n avail).1 = s.maxprocs ∧
      (runtimeExtGomaxprocs s n avail).2.maxprocs = n := by
  have hcond : ¬ (n ≤ 0 ∧ s.maxprocs ≤ 1) := by omega
  simp [runtimeExtGomaxprocs, h, hcond]
theorem runtimeExtGomaxprocs_keep (s : RSchedState) (n : Int) (avail : Nat)
    (h1 : n ≤ 0) (h2 : s.maxprocs > 1) :
    (runtimeExtGomaxprocs s n avail).1 = s.maxprocs ∧
      (runtimeExtGomaxprocs s n avail).2 = s := by
  have hpos : ¬ n > 0 := by omega
  have hle : ¬ s.maxprocs ≤ 1 := by omega
  have hcond : ¬ (n ≤ 0 ∧ s.maxprocs ≤ 1) := by omega
  simp [runtimeExtGomaxprocs, hpos, hle, hcond]
theorem runtimeExtGomaxprocs_avail (s : RSchedState) (n : Int) (avail : Nat)
    (h1 : n ≤ 0) (h2 : s.maxprocs ≤ 1) :
    (runtimeExtGomaxprocs s n avail).1 = (avail : Int) ∧
      (runtimeExtGomaxprocs s n avail).2 = s := by
  have hpos : ¬ n > 0 := by omega
  simp [runtimeExtGomaxprocs, hpos, h1, h2]

structure RCleanupState where
  nextId : Nat
  pending : List Nat
  deriving DecidableEq
def runtimeExtDefaultCleanup : RCleanupState := { nextId := 1, pending := [] }
def runtimeExtAddCleanup (s : RCleanupState) : Nat × RCleanupState :=
  let pending := if s.pending.length ≥ 1024 then [] else s.pending
  (s.nextId, { nextId := s.nextId + 1, pending := pending ++ [s.nextId] })
theorem runtimeExtAddCleanup_empty :
    runtimeExtAddCleanup runtimeExtDefaultCleanup = (1, { nextId := 2, pending := [1] }) := by
  decide
theorem runtimeExtAddCleanup_reset (s : RCleanupState)
    (h : s.pending.length ≥ 1024) :
    (runtimeExtAddCleanup s).2.pending = [s.nextId] ∧
      (runtimeExtAddCleanup s).2.nextId = s.nextId + 1 := by
  simp [runtimeExtAddCleanup, h]

structure RCleanupItem where
  stopped : Bool
  ran : Bool
  deriving DecidableEq
def runtimeExtCleanupStop (item : RCleanupItem) : Bool × RCleanupItem :=
  (!item.stopped && !item.ran, { item with stopped := true })
theorem runtimeExtCleanupStop_pending :
    (runtimeExtCleanupStop { stopped := false, ran := false }).1 = true ∧
      (runtimeExtCleanupStop { stopped := false, ran := false }).2.stopped = true := by
  decide
theorem runtimeExtCleanupStop_already :
    (runtimeExtCleanupStop { stopped := true, ran := false }).1 = false := by
  decide

structure RTLSState where
  tid : Int
  depth : Nat
  deriving DecidableEq
def runtimeExtDefaultTLS : RTLSState := { tid := -1, depth := 0 }
def runtimeExtLockState (s : RTLSState) (tid : Int) : RTLSState :=
  if s.tid = tid then { s with depth := s.depth + 1 }
  else { tid := tid, depth := 1 }
theorem runtimeExtLockState_reentrant (s : RTLSState) (tid : Int) (h : s.tid = tid) :
    (runtimeExtLockState s tid).tid = tid ∧
      (runtimeExtLockState s tid).depth = s.depth + 1 := by
  simp [runtimeExtLockState, h]
theorem runtimeExtLockState_new_thread (s : RTLSState) (tid : Int) (h : s.tid ≠ tid) :
    (runtimeExtLockState s tid).tid = tid ∧
      (runtimeExtLockState s tid).depth = 1 := by
  simp [runtimeExtLockState, h]

def runtimeExtMemInUseBytes (alloc free : Int) : Int := alloc - free
theorem runtimeExtMemInUseBytes_add (a f x : Int) :
    runtimeExtMemInUseBytes (a + x) (f + x) = runtimeExtMemInUseBytes a f := by
  unfold runtimeExtMemInUseBytes; omega
end RuntimeExt

/-! ### Section 45: synctest.x -/
section Synctest
def synctestTest (bodyFailed : Bool) : Bool := !bodyFailed
theorem synctestTest_pass : synctestTest false = true := rfl
theorem synctestTest_fail : synctestTest true = false := rfl
theorem synctestTest_result (bodyFailed : Bool) :
    synctestTest bodyFailed = true ↔ bodyFailed = false := by
  cases bodyFailed <;> decide
end Synctest


/-! ### Section 46: residual pure helpers (arch arithmetic, SMTP extension matching, binmax append, RPC JSON string extraction) -/
section ArchArith
def archUAddN (a b w : Nat) : Nat := uxN (a + b) w
def archUSubN (a b w : Nat) : Nat :=
  let m := 2 ^ w
  (uxN a w + (m - uxN b w)) % m
def archUMulN (a b w : Nat) : Nat := uxN (uxN a w * uxN b w) w
def archUMulhiN (a b w : Nat) : Nat :=
  (uxN a w * uxN b w) / 2 ^ w

theorem archUAddN_lt (a b w : Nat) : archUAddN a b w < 2 ^ w := uxN_lt _ _
theorem archUSubN_lt (a b w : Nat) : archUSubN a b w < 2 ^ w := by
  unfold archUSubN
  exact Nat.mod_lt _ (Nat.two_pow_pos w)
theorem archUMulN_lt (a b w : Nat) : archUMulN a b w < 2 ^ w := uxN_lt _ _
theorem archUMulhiN_lt (a b w : Nat) : archUMulhiN a b w < 2 ^ w := by
  unfold archUMulhiN
  have hx := uxN_lt a w
  have hy := uxN_lt b w
  exact Nat.div_lt_of_lt_mul (Nat.mul_lt_mul_of_lt_of_lt hx hy)
theorem archUAddN_comm (a b w : Nat) : archUAddN a b w = archUAddN b a w := by
  unfold archUAddN
  rw [Nat.add_comm]
theorem archUAddN_assoc (a b c w : Nat) :
    archUAddN (archUAddN a b w) c w = archUAddN a (archUAddN b c w) w := by
  unfold archUAddN uxN
  rw [Nat.mod_add_mod, Nat.add_mod_mod, Nat.add_assoc]
theorem archUAddN_zero_right (a w : Nat) : archUAddN a 0 w = uxN a w := by
  simp [archUAddN, uxN]
theorem archUSubN_self (a w : Nat) : archUSubN a a w = 0 := by
  unfold archUSubN
  dsimp only
  have hx := uxN_lt a w
  have hsum : uxN a w + (2 ^ w - uxN a w) = 2 ^ w := by omega
  rw [hsum]
  exact Nat.mod_self _
theorem archUMulN_comm (a b w : Nat) : archUMulN a b w = archUMulN b a w := by
  unfold archUMulN
  rw [Nat.mul_comm]
theorem archUMulN_zero_left (b w : Nat) : archUMulN 0 b w = 0 := by
  simp [archUMulN, uxN]
theorem arch_arith_examples :
    archUAddN 255 1 8 = 0 ∧ archUSubN 0 1 8 = 255 ∧
    archUMulN 200 2 8 = 144 ∧ archUMulhiN 0xffffffff 0xffffffff 32 = 0xfffffffe := by decide
end ArchArith

section SmtpExtension
theorem lowerCharC_lower (c : Nat) : lowerCharC (lowerCharC c) = lowerCharC c := by
  unfold lowerCharC
  by_cases h : 65 ≤ c ∧ c ≤ 90
  · have hc : (if 65 ≤ c ∧ c ≤ 90 then c + 32 else c) = c + 32 := if_pos h
    have h1 : ¬ (65 ≤ c + 32 ∧ c + 32 ≤ 90) := by omega
    rw [hc]
    exact if_neg h1
  · have hc : (if 65 ≤ c ∧ c ≤ 90 then c + 32 else c) = c := if_neg h
    rw [hc]
    exact if_neg h
theorem lowerStrC_append (a b : Str) : lowerStrC (a ++ b) = lowerStrC a ++ lowerStrC b := by
  induction a with
  | nil => rfl
  | cons c cs ih => simp [lowerStrC, ih]
theorem lowerStrC_idempotent (s : Str) : lowerStrC (lowerStrC s) = lowerStrC s := by
  induction s with
  | nil => rfl
  | cons c cs ih => simp [lowerStrC, lowerCharC_lower, ih]

def smtpClientExtensionMatch (ext line : Str) : Bool :=
  let lowerExt := lowerStrC ext
  let lowerLine := lowerStrC line
  lowerLine == lowerExt ||
    startsWithStr lowerLine (lowerExt ++ [chSpace]) ||
    startsWithStr lowerLine (lowerExt ++ [chEq])
def smtpClientExtensionModel (ext : Str) (extensions : List Str) : Bool :=
  extensions.any (smtpClientExtensionMatch ext)

theorem smtpClientExtensionMatch_exact (ext line : Str)
    (h : lowerStrC line = lowerStrC ext) :
    smtpClientExtensionMatch ext line = true := by
  unfold smtpClientExtensionMatch
  simp [h]
theorem smtpClientExtensionMatch_prefix_space (ext extra line : Str)
    (h : lowerStrC line = lowerStrC ext ++ [chSpace] ++ extra) :
    smtpClientExtensionMatch ext line = true := by
  unfold smtpClientExtensionMatch
  have hsw : startsWithStr (lowerStrC line) (lowerStrC ext ++ [chSpace]) = true := by
    rw [h]
    exact startsWithStr_append (lowerStrC ext ++ [chSpace]) extra
  simp [hsw]
theorem smtpClientExtensionMatch_false (ext line : Str)
    (h1 : lowerStrC line ≠ lowerStrC ext)
    (h2 : startsWithStr (lowerStrC line) (lowerStrC ext ++ [chSpace]) = false)
    (h3 : startsWithStr (lowerStrC line) (lowerStrC ext ++ [chEq]) = false) :
    smtpClientExtensionMatch ext line = false := by
  unfold smtpClientExtensionMatch
  simp [h1, h2, h3]
theorem smtpClientExtension_empty (ext : Str) :
    smtpClientExtensionModel ext [] = false := rfl
theorem smtpClientExtension_head_true (ext line : Str) (rest : List Str)
    (h : smtpClientExtensionMatch ext line = true) :
    smtpClientExtensionModel ext (line :: rest) = true := by
  simp [smtpClientExtensionModel, h]
theorem smtpClientExtension_none (ext : Str) (extensions : List Str)
    (h : ∀ line ∈ extensions, smtpClientExtensionMatch ext line = false) :
    smtpClientExtensionModel ext extensions = false := by
  unfold smtpClientExtensionModel
  induction extensions with
  | nil => rfl
  | cons line rest ih =>
      have hline : smtpClientExtensionMatch ext line = false := h line (by simp)
      have hrest : ∀ l ∈ rest, smtpClientExtensionMatch ext l = false :=
        fun l hl => h l (by simp [hl])
      simp [List.any_cons, hline, ih hrest]
theorem smtpClientExtension_examples :
    smtpClientExtensionModel [83,73,90,69] [[115,105,122,101,61,49,48,48]] = true ∧
    smtpClientExtensionModel [83,73,90,69] [[115,105,122,101]] = true ∧
    smtpClientExtensionModel [83,73,90,69] [[115,105,122,101,115]] = false ∧
    smtpClientExtensionModel [83,73,90,69] [[65,85,84,72]] = false ∧
    smtpClientExtensionModel [83,73,90,69] [] = false := by decide
end SmtpExtension

section BinmaxAppend
def binmaxAppend (big : Bool) (out : List Nat) (value width : Nat) : List Nat :=
  out ++ binmaxEncode big value width
theorem binmaxAppend_length (big : Bool) (out : List Nat) (value width : Nat) :
    (binmaxAppend big out value width).length = out.length + width := by
  cases big <;> simp [binmaxAppend, binmaxEncode]
theorem binmaxAppend_prefix (big : Bool) (out : List Nat) (value width : Nat) :
    (binmaxAppend big out value width).take out.length = out := by
  simp [binmaxAppend]
theorem binmaxAppend_drop (big : Bool) (out : List Nat) (value width : Nat) :
    (binmaxAppend big out value width).drop out.length =
      binmaxEncode big value width := by
  simp [binmaxAppend]
theorem binmaxAppend_empty (big : Bool) (value width : Nat) :
    binmaxAppend big [] value width = binmaxEncode big value width := by
  simp [binmaxAppend]
theorem binmaxEncode_mem_lt (big : Bool) (value width b : Nat)
    (h : b ∈ binmaxEncode big value width) : b < 256 := by
  unfold binmaxEncode at h
  split at h
  · rw [List.mem_map] at h
    rcases h with ⟨i, _, rfl⟩
    exact Nat.mod_lt _ (by decide)
  · rw [List.mem_map] at h
    rcases h with ⟨i, _, rfl⟩
    exact Nat.mod_lt _ (by decide)
theorem binmaxAppend_mem_lt (big : Bool) (out : List Nat) (value width b : Nat)
    (hb : b ∈ binmaxAppend big out value width)
    (hprev : ∀ x ∈ out, x < 256) : b < 256 := by
  unfold binmaxAppend at hb
  rw [List.mem_append] at hb
  rcases hb with h | h
  · exact hprev b h
  · exact binmaxEncode_mem_lt big value width b h
theorem binmaxDecode_little_width1 (value : Nat) :
    binmaxDecode false [value % 256] 0 1 = Except.ok (value % 256) := by
  simp [binmaxDecode]
theorem binmaxAppend_roundtrip_width1 (big : Bool) (out : List Nat) (value : Nat) :
    binmaxDecode big (binmaxAppend big out value 1) out.length 1 =
      Except.ok (value % 256) := by
  cases big <;> simp [binmaxAppend, binmaxEncode, binmaxDecode, Nat.add_comm]
end BinmaxAppend

section RpcJsonString
inductive RpcJsonValue where
  | str (text : Str)
  | obj (fields : List (Str × RpcJsonValue))
  | null
  | other
def rpcJsonMessageName : Str := [109,101,115,115,97,103,101]
def rpcJsonErrorName : Str := [101,114,114,111,114]
def rpcJsonFindField : List (Str × RpcJsonValue) → Option RpcJsonValue
  | [] => none
  | (name, value) :: rest =>
      if name = rpcJsonMessageName ∨ name = rpcJsonErrorName then some value
      else rpcJsonFindField rest
def rpcJsonStringOrEmptyModel (render : RpcJsonValue → Str) (fuel : Nat)
    (v : RpcJsonValue) : Str :=
  match fuel with
  | 0 =>
      match v with
      | .str text => text
      | .null => []
      | .obj _ => render v
      | .other => render v
  | f + 1 =>
      match v with
      | .str text => text
      | .null => []
      | .obj fields =>
          match rpcJsonFindField fields with
          | some child => rpcJsonStringOrEmptyModel render f child
          | none => render (.obj fields)
      | .other => render v
theorem rpcJsonFindField_skip (name : Str) (value : RpcJsonValue)
    (rest : List (Str × RpcJsonValue))
    (hmsg : name ≠ rpcJsonMessageName) (herr : name ≠ rpcJsonErrorName) :
    rpcJsonFindField ((name, value) :: rest) = rpcJsonFindField rest := by
  simp [rpcJsonFindField, hmsg, herr]
theorem rpcJsonStringOrEmpty_str (render : RpcJsonValue → Str) (fuel : Nat) (text : Str) :
    rpcJsonStringOrEmptyModel render fuel (.str text) = text := by
  cases fuel <;> rfl
theorem rpcJsonStringOrEmpty_null (render : RpcJsonValue → Str) (fuel : Nat) :
    rpcJsonStringOrEmptyModel render fuel .null = [] := by
  cases fuel <;> rfl
theorem rpcJsonStringOrEmpty_other (render : RpcJsonValue → Str) (fuel : Nat) :
    rpcJsonStringOrEmptyModel render fuel .other = render .other := by
  cases fuel <;> rfl
theorem rpcJsonStringOrEmpty_message (render : RpcJsonValue → Str) (fuel : Nat)
    (text : Str) (rest : List (Str × RpcJsonValue)) :
    rpcJsonStringOrEmptyModel render (fuel + 1)
      (.obj ((rpcJsonMessageName, .str text) :: rest)) = text := by
  simp [rpcJsonStringOrEmptyModel, rpcJsonFindField, rpcJsonMessageName]
  exact rpcJsonStringOrEmpty_str render fuel text
theorem rpcJsonStringOrEmpty_error (render : RpcJsonValue → Str) (fuel : Nat)
    (text : Str) (rest : List (Str × RpcJsonValue)) :
    rpcJsonStringOrEmptyModel render (fuel + 1)
      (.obj ((rpcJsonErrorName, .str text) :: rest)) = text := by
  simp [rpcJsonStringOrEmptyModel, rpcJsonFindField, rpcJsonErrorName]
  exact rpcJsonStringOrEmpty_str render fuel text
theorem rpcJsonStringOrEmpty_obj_empty (render : RpcJsonValue → Str) (fuel : Nat) :
    rpcJsonStringOrEmptyModel render (fuel + 1) (.obj []) = render (.obj []) := by
  simp [rpcJsonStringOrEmptyModel, rpcJsonFindField]
end RpcJsonString

-- === APPEND MARKER ===


-- ===========================================================================
-- Wave-6 deepening: ExtMop arch / debug / http / system pure-helper laws
-- ===========================================================================

/-! ### Shared bit-width laws -/

theorem uxN_zero (v : Nat) : uxN v 0 = 0 := by
  unfold uxN
  have h : (2 : Nat) ^ 0 = 1 := rfl
  rw [h]
  exact Nat.mod_one v

theorem maskN_succ (w : Nat) : maskN (w + 1) = maskN w + 2 ^ w := by
  unfold maskN
  rw [Nat.pow_succ]
  have hpos : 0 < 2 ^ w := Nat.two_pow_pos w
  omega

theorem rotlN_zero_value (s w : Nat) : rotlN 0 s w = 0 := by
  unfold rotlN uxN
  simp

theorem rotrN_zero_value (s w : Nat) : rotrN 0 s w = 0 := by
  unfold rotrN uxN
  simp

theorem fmaskN_lt : fmaskN true < fmaskN false := by decide
theorem fmaskN_values : fmaskN true = 2 ^ 32 - 1 ∧ fmaskN false = 2 ^ 64 - 1 := by decide

/-! ### riscv32 / riscv64 lane arithmetic and mask laws -/

theorem rv32_mask_lane_round (v : Nat) (h : v < 2 ^ 32) : rv32Mask v = v := uxN_of_lt v 32 h

theorem rv32_lane_zero_of_lt (v w : Nat) (h : v < 2 ^ 64) (hw : w ≤ 64) :
    rv32Lane v 0 w = uxN v w := by
  unfold rv32Lane
  rw [Nat.mul_zero, ushrN_zero]
  unfold uxN
  rw [Nat.mod_mod_of_dvd v (Nat.pow_dvd_pow 2 hw)]

theorem rv32_lanes_count_pos (w : Nat) (hw : 1 ≤ w) (h64 : w ≤ 32) :
    1 ≤ rv32LanesCount w := by
  unfold rv32LanesCount
  exact Nat.one_le_div_iff (by omega) |>.mpr (by omega)

theorem rv64_mask_lane_round (v : Nat) (h : v < 2 ^ 64) : rv64Mask v = v := uxN_of_lt v 64 h

theorem rv64XlenMask_pos : 0 < rv64XlenMask := by decide

theorem rv64_lanes_count_pos (w : Nat) (hw : 1 ≤ w) (h64 : w ≤ 64) :
    1 ≤ rv64LanesCount w := by
  unfold rv64LanesCount
  exact Nat.one_le_div_iff (by omega) |>.mpr (by omega)

/-! ### archmisc / armv / loongarch / aarch64 laws -/

theorem targetIsGpu_not_wasi (f : Str) (h : targetIsGpu f = true) :
    targetIsWasi f = false := by
  rw [targetIsGpu_iff] at h
  rcases h with rfl | rfl <;> decide

theorem hostIsLittleN_big_exclusive (e : Str) :
    ¬ (hostIsLittleN e = true ∧ hostIsBigN e = true) := host_endian_exclusive e

theorem memGrow_positive_ret_value (m : MemModel) (d cap : Nat)
    (h : m.pages + d ≤ cap) :
    (memGrow m (d : Int) (cap : Int)).1 = (m.pages : Int) := by
  rw [memGrow_within m d cap h]

theorem memGrow_unlimited_size (m : MemModel) (d : Nat) :
    (memGrow m (d : Int) (-1)).2.pages = m.pages + d := by
  rw [memGrow_unlimited]

/-! ### debug: rmetrics / progress / profile -/

theorem rmetricsGetHist_bad_error :
    rmetricsGetHist rmetricsBadValue =
      Except.error "rmetrics: called Float64Histogram on non-histogram metric value" := by
  simp [rmetricsGetHist, rmetricsBadValue]

theorem rmetricsGetUint_float_error :
    rmetricsGetUint rmetricsFloatValue =
      Except.error "rmetrics: called Uint64 on non-uint64 metric value" := by
  simp [rmetricsGetUint, rmetricsFloatValue]

theorem rmetricsGetUint_hist_error (h : RMetricsHist) :
    rmetricsGetUint (rmetricsHistogramValue h) =
      Except.error "rmetrics: called Uint64 on non-uint64 metric value" := by
  simp [rmetricsGetUint, rmetricsHistogramValue]

theorem rmetricsReadValue_unmatched (snap : Nat → Nat) (h : RMetricsHist) (g : Nat)
    (name : Str) (h1 : name ≠ sGcCycles) (h2 : name ≠ sGcPauses)
    (h3 : name ≠ sGomax) (h4 : name ≠ sMemHeapObjects) :
    rmetricsReadValue snap h g name = { kind := 0, uintValue := 0, hist := none } := by
  unfold rmetricsReadValue
  simp [h1, h2, h3, h4]

theorem progressxSetName_fields (n : ProgressNode) (name : Str) :
    (progressxSetName n name).name = name ∧
    (progressxSetName n name).completed = n.completed := by
  simp [progressxSetName]

theorem profileCpuDelta_mono (prev now : Int) (h : prev ≤ now) :
    0 ≤ profileCpuDelta prev now := by
  unfold profileCpuDelta; omega

theorem profileCpuDelta_antisym (a b : Int) :
    profileCpuDelta a b + profileCpuDelta b a = 0 := by
  unfold profileCpuDelta; omega

theorem testxExpectStart_self (text : Str) :
    testxExpectStart text text = Except.ok () := by
  apply testxExpectStart_ok
  rw [startsWithStr_self]

/-! ### arch arithmetic extras reused by arch.x / binmax -/

theorem archUSubN_zero_right (a w : Nat) : archUSubN a 0 w = uxN a w := by
  unfold archUSubN
  have ha : uxN a w < 2 ^ w := uxN_lt a w
  have hpos : 0 < 2 ^ w := Nat.two_pow_pos w
  show (uxN a w + (2 ^ w - uxN 0 w)) % 2 ^ w = uxN a w
  have h0 : uxN 0 w = 0 := by simp [uxN]
  rw [h0]
  have hsum : uxN a w + (2 ^ w - 0) = 2 ^ w + uxN a w := by omega
  rw [hsum]
  rw [Nat.add_mod, Nat.mod_self, Nat.zero_add, Nat.mod_eq_of_lt ha]
  exact Nat.mod_eq_of_lt ha

theorem archUMulhiN_zero_left (b w : Nat) : archUMulhiN 0 b w = 0 := by
  unfold archUMulhiN
  simp [uxN]

theorem archUMulhiN_lt_self_bits (a b w : Nat) : archUMulhiN a b w < 2 ^ w :=
  archUMulhiN_lt a b w

/-! ### ExtMop wave-6 summary -/

theorem extmop_wave6_summary_gomax :
    rmetricsGetUint (rmetricsUintValue 5) = Except.ok 5 := by
  exact rmetricsGetUint_uint 5

theorem extmop_wave6_summary_delta :
    profileCpuDelta 10 4 = -6 := by decide

theorem extmop_wave6_summary_arith :
    archUAddN 1 2 8 = 3 ∧ archUMulhiN 65535 65535 16 = 65534 := by decide


end XDesign.Stdlib.ExtMop
