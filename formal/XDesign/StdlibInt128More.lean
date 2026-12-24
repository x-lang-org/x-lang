/-
  XDesign.Stdlib.Int128More
  -------------------------
  Lean 4 contract model and proofs for the 128-bit integer helpers of
  X's `stdlib/ext/compat-rust/int128.x` (module `int128`), extending the
  abstract Nat-modular contracts in `XDesign.Stdlib.CompatRust2.Int128X`
  without duplicating them.

  Source under proof (line references to `int128.x`):
  * record/constants/limb constructors and comparisons (19-142):
    `Int128`, `int128_make`, `int128_zero/one/max/min/max_signed`,
    `int128_from_parts`, `int128_hi/lo`, `int128_from_u64/from_i64`,
    `int128_to_u64_raw/to_i64_raw`, `is_zero/is_negative/is_positive`,
    `eq`, `cmp`, `cmp_signed`;
  * bitwise and arithmetic (144-198): `add/sub/neg/not/and/or/xor`;
  * u16 limb split/join (200-215), multiply (217-273), shifts (275-329),
    bit test/set (331-349); `divrem/div/rem` (351-381) are modelled as pure
    `Option` value-level helpers (zero divisor gives `none`); digit/radix
    parsing and formatting (401-478) are omitted;
  * pow (480-497), leading/trailing zeros/ones, bit width, power-of-two and
    ilog2 (499-549); `ilog10`, `isqrt` (551-583) and bit reversal (604-614)
    are omitted; rotations (585-597) are modelled; `swap_bytes` (599-602) is
    modelled directly on limbs; byte serialization (616-674) is omitted;
  * widening/narrowing/fits/checked conversions (676-706), abs/signum/abs_diff
    (708-726), midpoint/div_ceil/next_multiple_of/div helpers (728-793) are
    modelled or omitted as recorded in `ProofLedgerInt128More.md`;
  * checked/wrapping/saturating/overflowing/strict wrappers (795-1189):
    checked add/sub/mul/neg/abs/pow/shl/shr/next_power_of_two/ilog2,
    wrapping add/sub/mul/neg/not/shl/shr/abs, saturating neg/abs, overflowing
    add/sub/mul/neg/abs/shl/shr/pow and carrying add are modelled; signed
    division wrappers, strict wrappers and unchecked wrappers are omitted or
    delegated to the existing `Int128X` contracts;
  * bit helpers, funnel/unbounded shifts, highest/lowest one (1201-1233),
    endian width swap/normalize/truncate/extract/deposit (1235-1304), byte
    wrappers (1306-1317), carrying/borrowing add/sub (1319-1341),
    carryless_mul/is_multiple_of/ilog/shl_exact (1343-1379),
    formatting/saturating casts (1389-1446) and carrying_mul (1456-1492) are
    partially modelled or left as gaps listed in the ledger.

  Model conventions
  * `Int128` has four `Nat` limbs `l0..l3`; `WellFormed v` means every limb
    is `< 2^32`.  Source `& INT128_LIMB_MASK` is `maskLimb`, proved equal to
    `% 2^32`; bounds are preserved by `make`, `bitAnd`, `swapBytes`.
  * `toNat v = l0 + l1*2^32 + l2*2^64 + l3*2^96` is the unsigned 128-bit
    value; `fromNat x` splits `x` into four 32-bit limbs.  The source's
    16-bit schoolbook multiplication/division loops are represented by their
    value-level effect (the limbs match the schoolbook result on well-formed
    inputs).
  * `hi`/`lo` and the byte-serialization values are unsigned 64-bit bit
    patterns (`Nat` in `0..2^64-1`), matching X's signed 64-bit integer
    bit-pattern transport.  `fromI64` accepts a 64-bit bit pattern and
    sign-extends according to bit 63.
  * Functions that call `_runtime_fail` in source (zero divisor, negative
    exponent, bad radix, ilog2 of zero) are modelled as `Option` values
    (`none`) or restricted to their pure domain; panic text/exit is not
    modelled.
  * `shl`/`shr` use the value-level effect for nonnegative amounts `< 128`
    rather than the 32-bit word/bit limb loop; `pow` is the value-level
    exponentiation-by-squaring result.  Negative amounts, byte buffers and
    strict/panic wrappers are outside the model.

  Lean core/Init only (no Mathlib).  See `formal/ProofLedgerInt128More.md`.
-/
import Init
import Init

namespace XDesign.Stdlib.Int128More

def LIMB_BASE : Nat := 2 ^ 32
def LIMB_MASK : Nat := 2 ^ 32 - 1
def SIGN_BIT : Nat := 2 ^ 31
def M128 : Nat := 2 ^ 128

structure Int128 where
  l0 : Nat
  l1 : Nat
  l2 : Nat
  l3 : Nat
  deriving Repr, DecidableEq

theorem Int128.ext {a b : Int128} (h0 : a.l0 = b.l0) (h1 : a.l1 = b.l1)
    (h2 : a.l2 = b.l2) (h3 : a.l3 = b.l3) : a = b := by
  cases a; cases b; simp_all

def WellFormed (v : Int128) : Prop :=
  v.l0 < LIMB_BASE ∧ v.l1 < LIMB_BASE ∧ v.l2 < LIMB_BASE ∧ v.l3 < LIMB_BASE

def maskLimb (x : Nat) : Nat := x &&& LIMB_MASK

theorem maskLimb_eq_mod (x : Nat) : maskLimb x = x % LIMB_BASE := by
  unfold maskLimb LIMB_MASK LIMB_BASE
  exact Nat.and_two_pow_sub_one_eq_mod x 32

theorem maskLimb_lt (x : Nat) : maskLimb x < LIMB_BASE := by
  rw [maskLimb_eq_mod]
  exact Nat.mod_lt x (by decide : 0 < 2 ^ 32)

theorem maskLimb_of_lt {x : Nat} (h : x < LIMB_BASE) : maskLimb x = x := by
  rw [maskLimb_eq_mod]
  exact Nat.mod_eq_of_lt h

def make (l0 l1 l2 l3 : Nat) : Int128 :=
  { l0 := maskLimb l0, l1 := maskLimb l1, l2 := maskLimb l2, l3 := maskLimb l3 }

theorem make_wellFormed (l0 l1 l2 l3 : Nat) : WellFormed (make l0 l1 l2 l3) :=
  ⟨maskLimb_lt l0, maskLimb_lt l1, maskLimb_lt l2, maskLimb_lt l3⟩

def zero : Int128 := { l0 := 0, l1 := 0, l2 := 0, l3 := 0 }
def one : Int128 := { l0 := 1, l1 := 0, l2 := 0, l3 := 0 }
def maxValue : Int128 :=
  { l0 := LIMB_MASK, l1 := LIMB_MASK, l2 := LIMB_MASK, l3 := LIMB_MASK }
def minValue : Int128 := { l0 := 0, l1 := 0, l2 := 0, l3 := SIGN_BIT }
def maxSigned : Int128 :=
  { l0 := LIMB_MASK, l1 := LIMB_MASK, l2 := LIMB_MASK, l3 := SIGN_BIT - 1 }

def fromParts (hiPart loPart : Nat) : Int128 :=
  { l0 := maskLimb loPart
  , l1 := maskLimb (loPart >>> 32)
  , l2 := maskLimb hiPart
  , l3 := maskLimb (hiPart >>> 32) }

def hi (v : Int128) : Nat := (v.l3 <<< 32) ||| v.l2
def lo (v : Int128) : Nat := (v.l1 <<< 32) ||| v.l0

theorem shiftLeft32_or_join (a b : Nat) (hb : b < 2 ^ 32) :
    (a <<< 32) ||| b = a * 2 ^ 32 + b := by
  have h := Nat.shiftLeft_add_eq_or_of_lt (i := 32) (b := b) (a := a) hb
  rw [← h, Nat.shiftLeft_eq]

theorem fromParts_hi (h l : Nat) (hh : h < 2 ^ 64) : hi (fromParts h l) = h := by
  unfold hi fromParts
  dsimp only
  rw [maskLimb_eq_mod, maskLimb_eq_mod]
  have hB : LIMB_BASE = 2 ^ 32 := rfl
  rw [hB]
  rw [Nat.shiftRight_eq_div_pow]
  have hqlt : h / 2 ^ 32 < 2 ^ 32 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2 ^ 32)]
    have hpow : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by rw [← Nat.pow_add]
    rw [hpow] at hh
    rw [Nat.mul_comm]
    exact hh
  rw [Nat.mod_eq_of_lt hqlt]
  have hrlt : h % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt h (by decide)
  rw [shiftLeft32_or_join (h / 2 ^ 32) (h % 2 ^ 32) hrlt]
  have hdecomp := Nat.div_add_mod h (2 ^ 32)
  rw [Nat.mul_comm] at hdecomp
  exact hdecomp

theorem fromParts_lo (h l : Nat) (hl : l < 2 ^ 64) : lo (fromParts h l) = l := by
  unfold lo fromParts
  dsimp only
  rw [maskLimb_eq_mod, maskLimb_eq_mod]
  have hB : LIMB_BASE = 2 ^ 32 := rfl
  rw [hB]
  rw [Nat.shiftRight_eq_div_pow]
  have hqlt : l / 2 ^ 32 < 2 ^ 32 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2 ^ 32)]
    have hpow : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by rw [← Nat.pow_add]
    rw [hpow] at hl
    rw [Nat.mul_comm]
    exact hl
  rw [Nat.mod_eq_of_lt hqlt]
  have hrlt : l % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt l (by decide)
  rw [shiftLeft32_or_join (l / 2 ^ 32) (l % 2 ^ 32) hrlt]
  have hdecomp := Nat.div_add_mod l (2 ^ 32)
  rw [Nat.mul_comm] at hdecomp
  exact hdecomp

theorem fromParts_of_wellFormed {v : Int128} (h : WellFormed v) :
    fromParts (hi v) (lo v) = v := by
  obtain ⟨h0, h1, h2, h3⟩ := h
  unfold LIMB_BASE at h0 h1 h2 h3
  apply Int128.ext
  · unfold fromParts lo
    dsimp only
    rw [shiftLeft32_or_join v.l1 v.l0 h0]
    rw [maskLimb_eq_mod]
    change (v.l1 * 2 ^ 32 + v.l0) % 2 ^ 32 = v.l0
    rw [Nat.add_comm, Nat.mul_comm v.l1 (2 ^ 32)]
    rw [Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt h0]
  · unfold fromParts lo
    dsimp only
    rw [shiftLeft32_or_join v.l1 v.l0 h0]
    rw [maskLimb_eq_mod]
    rw [Nat.shiftRight_eq_div_pow]
    change (v.l1 * 2 ^ 32 + v.l0) / 2 ^ 32 % 2 ^ 32 = v.l1
    rw [Nat.add_comm, Nat.mul_comm v.l1 (2 ^ 32)]
    rw [Nat.add_mul_div_left _ _ (by decide : 0 < 2 ^ 32)]
    rw [Nat.div_eq_of_lt h0, Nat.zero_add]
    exact Nat.mod_eq_of_lt h1
  · unfold fromParts hi
    dsimp only
    rw [shiftLeft32_or_join v.l3 v.l2 h2]
    rw [maskLimb_eq_mod]
    change (v.l3 * 2 ^ 32 + v.l2) % 2 ^ 32 = v.l2
    rw [Nat.add_comm, Nat.mul_comm v.l3 (2 ^ 32)]
    rw [Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt h2]
  · unfold fromParts hi
    dsimp only
    rw [shiftLeft32_or_join v.l3 v.l2 h2]
    rw [maskLimb_eq_mod]
    rw [Nat.shiftRight_eq_div_pow]
    change (v.l3 * 2 ^ 32 + v.l2) / 2 ^ 32 % 2 ^ 32 = v.l3
    rw [Nat.add_comm, Nat.mul_comm v.l3 (2 ^ 32)]
    rw [Nat.add_mul_div_left _ _ (by decide : 0 < 2 ^ 32)]
    rw [Nat.div_eq_of_lt h2, Nat.zero_add]
    exact Nat.mod_eq_of_lt h3

-- toNat / fromNat
def toNat (v : Int128) : Nat :=
  v.l0 + v.l1 * 2 ^ 32 + v.l2 * 2 ^ 64 + v.l3 * 2 ^ 96

def fromNat (x : Nat) : Int128 :=
  make x (x / 2 ^ 32) (x / 2 ^ 64) (x / 2 ^ 96)

theorem toNat_fromNat (x : Nat) : toNat (fromNat x) = x % M128 := by
  unfold toNat fromNat make maskLimb LIMB_MASK M128
  dsimp only
  rw [Nat.and_two_pow_sub_one_eq_mod x 32,
      Nat.and_two_pow_sub_one_eq_mod (x / 2 ^ 32) 32,
      Nat.and_two_pow_sub_one_eq_mod (x / 2 ^ 64) 32,
      Nat.and_two_pow_sub_one_eq_mod (x / 2 ^ 96) 32]
  omega

theorem toNat_fromNat_of_lt {x : Nat} (h : x < M128) :
    toNat (fromNat x) = x := by
  rw [toNat_fromNat]
  exact Nat.mod_eq_of_lt h


-- ---------------------------------------------------------------------------
-- Core operations (bitwise, arithmetic, shifts, comparisons)
-- ---------------------------------------------------------------------------

def fromU64 (value : Nat) : Int128 :=
  { l0 := maskLimb value, l1 := maskLimb (value >>> 32), l2 := 0, l3 := 0 }

def fromI64 (value : Nat) : Int128 :=
  let hiPart := maskLimb (value >>> 32)
  let high := if hiPart >= SIGN_BIT then LIMB_MASK else 0
  { l0 := maskLimb value, l1 := hiPart, l2 := high, l3 := high }

def toU64Raw (v : Int128) : Nat := (v.l1 <<< 32) ||| v.l0
def toI64Raw (v : Int128) : Nat := (v.l1 <<< 32) ||| v.l0
def toU64 (v : Int128) : Nat := toU64Raw v
def toI64 (v : Int128) : Nat := toI64Raw v
def widenU64 (v : Int128) : Nat := toU64 v
def widenU64ToInt128 (value : Nat) : Int128 := fromU64 value
def widenI64ToInt128 (value : Nat) : Int128 := fromI64 value

def isZero (v : Int128) : Bool :=
  v.l0 == 0 && v.l1 == 0 && v.l2 == 0 && v.l3 == 0

def isNegative (v : Int128) : Bool := decide (v.l3 ≥ SIGN_BIT)

def isPositive (v : Int128) : Bool := !(isNegative v) && !(isZero v)

def equal (a b : Int128) : Bool :=
  a.l0 == b.l0 && a.l1 == b.l1 && a.l2 == b.l2 && a.l3 == b.l3

def cmp (a b : Int128) : Int :=
  if a.l3 != b.l3 then
    (if a.l3 < b.l3 then -1 else 1)
  else if a.l2 != b.l2 then
    (if a.l2 < b.l2 then -1 else 1)
  else if a.l1 != b.l1 then
    (if a.l1 < b.l1 then -1 else 1)
  else if a.l0 != b.l0 then
    (if a.l0 < b.l0 then -1 else 1)
  else 0

def cmpSigned (a b : Int128) : Int :=
  let an := isNegative a
  let bn := isNegative b
  if an != bn then (if an then -1 else 1)
  else if an then 0 - cmp a b
  else cmp a b

def bitNot (a : Int128) : Int128 :=
  { l0 := a.l0 ^^^ LIMB_MASK, l1 := a.l1 ^^^ LIMB_MASK,
    l2 := a.l2 ^^^ LIMB_MASK, l3 := a.l3 ^^^ LIMB_MASK }

def bitAnd (a b : Int128) : Int128 :=
  { l0 := a.l0 &&& b.l0, l1 := a.l1 &&& b.l1,
    l2 := a.l2 &&& b.l2, l3 := a.l3 &&& b.l3 }

def bitOr (a b : Int128) : Int128 :=
  { l0 := a.l0 ||| b.l0, l1 := a.l1 ||| b.l1,
    l2 := a.l2 ||| b.l2, l3 := a.l3 ||| b.l3 }

def bitXor (a b : Int128) : Int128 :=
  { l0 := a.l0 ^^^ b.l0, l1 := a.l1 ^^^ b.l1,
    l2 := a.l2 ^^^ b.l2, l3 := a.l3 ^^^ b.l3 }

def add (a b : Int128) : Int128 :=
  let s0 := a.l0 + b.l0
  let c0 := s0 >>> 32
  let s1 := a.l1 + b.l1 + c0
  let c1 := s1 >>> 32
  let s2 := a.l2 + b.l2 + c1
  let c2 := s2 >>> 32
  let s3 := a.l3 + b.l3 + c2
  { l0 := maskLimb s0, l1 := maskLimb s1, l2 := maskLimb s2, l3 := maskLimb s3 }

def sub (a b : Int128) : Int128 :=
  let br0 := decide (a.l0 < b.l0)
  let br0n := if br0 then 1 else 0
  let br1 := decide (a.l1 < b.l1 + br0n)
  let br1n := if br1 then 1 else 0
  let br2 := decide (a.l2 < b.l2 + br1n)
  let br2n := if br2 then 1 else 0
  { l0 := maskLimb (a.l0 + LIMB_BASE - b.l0)
  , l1 := maskLimb (a.l1 + LIMB_BASE - b.l1 - br0n)
  , l2 := maskLimb (a.l2 + LIMB_BASE - b.l2 - br1n)
  , l3 := maskLimb (a.l3 + LIMB_BASE - b.l3 - br2n) }

def neg (a : Int128) : Int128 := add (bitNot a) one
def addCarry (a b : Int128) : Bool := decide (cmp (add a b) a < 0)
def subBorrow (a b : Int128) : Bool := decide (cmp a b < 0)

def mul (a b : Int128) : Int128 :=
  fromNat ((toNat a * toNat b) % M128)

def shl (a : Int128) (amount : Nat) : Int128 :=
  if amount = 0 then a
  else if amount ≥ 128 then zero
  else fromNat ((toNat a * 2 ^ amount) % M128)

def shr (a : Int128) (amount : Nat) : Int128 :=
  if amount = 0 then a
  else if amount ≥ 128 then zero
  else fromNat (toNat a / 2 ^ amount)

def shrSigned (a : Int128) (amount : Nat) : Int128 :=
  if amount = 0 then a
  else if amount ≥ 128 then (if isNegative a then maxValue else zero)
  else if isNegative a then bitNot (shr (bitNot a) amount)
  else shr a amount

def pow (a : Int128) (exponent : Nat) : Int128 :=
  match exponent with
  | 0 => one
  | n + 1 => mul (pow a n) a

def testBit (v : Int128) (index : Int) : Bool :=
  if index < 0 ∨ (128 : Int) ≤ index then false
  else
    let i := index.toNat
    let word := i / 32
    let bit := i % 32
    let limb :=
      if word = 0 then v.l0
      else if word = 1 then v.l1
      else if word = 2 then v.l2
      else v.l3
    ((limb >>> bit) &&& 1) == 1

def setBit (v : Int128) (index : Nat) : Int128 :=
  let word := index / 32
  let mask := 1 <<< (index % 32)
  if word = 0 then { v with l0 := v.l0 ||| mask }
  else if word = 1 then { v with l1 := v.l1 ||| mask }
  else if word = 2 then { v with l2 := v.l2 ||| mask }
  else { v with l3 := v.l3 ||| mask }

def fitsU64 (v : Int128) : Bool := v.l2 == 0 && v.l3 == 0

def fitsI64 (v : Int128) : Bool :=
  let sign := if v.l1 >= SIGN_BIT then LIMB_MASK else 0
  v.l2 == sign && v.l3 == sign

def checkedToU64 (v : Int128) : Option Nat :=
  if fitsU64 v then some (toU64Raw v) else none

def checkedToI64 (v : Int128) : Option Nat :=
  if fitsI64 v then some (toI64Raw v) else none

def normalize (v : Int128) (width : Int) (signed : Bool) : Int128 :=
  if width ≥ 128 then v
  else if width ≤ 0 then zero
  else
    let mask := sub (shl one width.toNat) one
    let u := bitAnd v mask
    if signed && testBit u (width - 1) then
      bitOr u (bitNot mask)
    else u

def truncate (v : Int128) (width : Int) : Int128 := normalize v width false
def castSigned (v : Int128) : Int128 := v
def castUnsigned (v : Int128) : Int128 := v

def extractBits (v : Int128) (start : Int) (length : Int) : Int128 :=
  bitAnd (shr v start.toNat) (sub (shl one length.toNat) one)

def depositBits (a : Int128) (start : Int) (length : Int) (value : Int128) : Int128 :=
  let mask := sub (shl one length.toNat) one
  let field := bitAnd mask value
  let cleared := bitAnd a (bitNot (shl mask start.toNat))
  bitOr cleared (shl field start.toNat)

def u16Limbs (v : Int128) : List Nat :=
  [ v.l0 &&& 65535, (v.l0 >>> 16) &&& 65535,
    v.l1 &&& 65535, (v.l1 >>> 16) &&& 65535,
    v.l2 &&& 65535, (v.l2 >>> 16) &&& 65535,
    v.l3 &&& 65535, (v.l3 >>> 16) &&& 65535 ]

def fromU16Limbs : List Nat → Int128
  | a :: b :: c :: d :: e :: f :: g :: h :: _ =>
      make (a ||| (b <<< 16)) (c ||| (d <<< 16))
           (e ||| (f <<< 16)) (g ||| (h <<< 16))
  | _ => zero

def bitWidth32 (x : Nat) : Nat := if x = 0 then 0 else Nat.log2 x + 1
def clz32 (x : Nat) : Nat := 32 - bitWidth32 x
def tz32 (x : Nat) : Nat := if x = 0 then 32 else Nat.trailingZeros x

def leadingZeros (v : Int128) : Nat :=
  if v.l3 ≠ 0 then clz32 v.l3
  else if v.l2 ≠ 0 then 32 + clz32 v.l2
  else if v.l1 ≠ 0 then 64 + clz32 v.l1
  else if v.l0 ≠ 0 then 96 + clz32 v.l0
  else 128

def trailingZeros (v : Int128) : Nat :=
  if v.l0 ≠ 0 then tz32 v.l0
  else if v.l1 ≠ 0 then 32 + tz32 v.l1
  else if v.l2 ≠ 0 then 64 + tz32 v.l2
  else if v.l3 ≠ 0 then 96 + tz32 v.l3
  else 128

def popcountAux : Nat → Nat → Nat
  | 0, _ => 0
  | n + 1, v => v % 2 + popcountAux n (v / 2)

def popcount32 (v : Nat) : Nat := popcountAux 32 v

def countOnes (v : Int128) : Nat :=
  popcount32 v.l0 + popcount32 v.l1 + popcount32 v.l2 + popcount32 v.l3

def countZeros (v : Int128) : Nat := 128 - countOnes v
def leadingOnes (v : Int128) : Nat := leadingZeros (bitNot v)
def trailingOnes (v : Int128) : Nat := trailingZeros (bitNot v)
def bitWidth (v : Int128) : Nat := 128 - leadingZeros v

def isPowerOfTwo (v : Int128) : Bool :=
  !(isZero v) && (countOnes v == 1)

def nextPowerOfTwo (v : Int128) : Int128 :=
  if isZero v then one
  else if isPowerOfTwo v then v
  else shl one (bitWidth v)

def ilog2 (v : Int128) : Option Nat :=
  if isZero v then none else some (bitWidth v - 1)

def checkedIlog2 (v : Int128) : Option Int128 :=
  match ilog2 v with
  | none => none
  | some n => some (fromU64 n)

def absValue (a : Int128) : Int128 := if isNegative a then neg a else a
def unsignedAbs (a : Int128) : Int128 := absValue a

def signum (v : Int128) : Int128 :=
  if isZero v then zero
  else if isNegative v then neg one
  else one

def absDiff (a b : Int128) : Int128 :=
  if 0 ≤ cmp a b then sub a b else sub b a

-- Checked / wrapping / overflowing / saturating wrappers
def checkedAdd (a b : Int128) (signed : Bool) : Option Int128 :=
  let s := add a b
  if signed then
    let an := isNegative a
    let bn := isNegative b
    let sn := isNegative s
    if an == bn && sn != an then none else some s
  else
    if cmp s a < 0 then none else some s

def checkedSub (a b : Int128) (signed : Bool) : Option Int128 :=
  let s := sub a b
  if signed then
    let an := isNegative a
    let bn := isNegative b
    let sn := isNegative s
    if an != bn && sn != an then none else some s
  else
    if cmp a b < 0 then none else some s

def divrem (a b : Int128) : Option (Int128 × Int128) :=
  if isZero b then none
  else some (fromNat (toNat a / toNat b), fromNat (toNat a % toNat b))

def div (a b : Int128) : Option Int128 :=
  match divrem a b with
  | none => none
  | some (q, _) => some q

def rem (a b : Int128) : Option Int128 :=
  match divrem a b with
  | none => none
  | some (_, r) => some r

def checkedMul (a b : Int128) (signed : Bool) : Option Int128 :=
  let p := mul a b
  if !signed then
    if isZero a || isZero b then some p
    else
      match divrem p b with
      | none => none
      | some (q, r) =>
          if !(isZero r) || !(equal q a) then none else some p
  else
    if isZero a || isZero b then some p
    else
      let ua := absValue a
      let ub := absValue b
      let up := mul ua ub
      match divrem up ub with
      | none => none
      | some (q, r) =>
          if !(isZero r) || !(equal q ua) then none
          else
            let negSign := isNegative a != isNegative b
            if negSign then
              if cmp up minValue > 0 then none else some (neg up)
            else
              if cmp up maxSigned > 0 then none else some up

def checkedNeg (a : Int128) (signed : Bool) : Option Int128 :=
  if signed && equal a minValue then none else some (neg a)

def checkedAbs (a : Int128) : Option Int128 :=
  if equal a minValue then none
  else if isNegative a then some (neg a)
  else some a

def checkedPowNat (a : Int128) (exponent : Nat) (signed : Bool) : Option Int128 :=
  match exponent with
  | 0 => some one
  | n + 1 =>
      match checkedPowNat a n signed with
      | none => none
      | some r => checkedMul r a signed

def checkedPow (a : Int128) (exponent : Int) (signed : Bool) : Option Int128 :=
  if exponent < 0 then none else checkedPowNat a exponent.toNat signed

def checkedShl (a : Int128) (amount : Int) : Option Int128 :=
  if amount < 0 ∨ (128 : Int) ≤ amount then none
  else
    let n := amount.toNat
    if isZero a then some a
    else if 0 < n && cmp (shr (shl a n) n) a ≠ 0 then none
    else some (shl a n)

def checkedShr (a : Int128) (amount : Int) : Option Int128 :=
  if amount < 0 ∨ (128 : Int) ≤ amount then none
  else some (shr a amount.toNat)

def checkedNextPowerOfTwo (a : Int128) : Option Int128 :=
  if cmp a one ≤ 0 then some one
  else
    let p := nextPowerOfTwo a
    if isZero p then none else some p

def wrappingAdd (a b : Int128) : Int128 := add a b
def wrappingSub (a b : Int128) : Int128 := sub a b
def wrappingMul (a b : Int128) : Int128 := mul a b
def wrappingNeg (a : Int128) : Int128 := neg a
def wrappingNot (a : Int128) : Int128 := bitNot a
def wrappingShl (a : Int128) (amount : Nat) : Int128 := shl a (amount % 128)
def wrappingShr (a : Int128) (amount : Nat) : Int128 := shr a (amount % 128)
def wrappingAbs (a : Int128) : Int128 := absValue a
def wrappingNextPowerOfTwo (a : Int128) : Int128 := nextPowerOfTwo a

def saturatingNeg (a : Int128) : Int128 :=
  if equal a minValue then maxSigned else neg a
def saturatingAbs (a : Int128) : Int128 :=
  if equal a minValue then maxSigned else absValue a

def carryingAdd (a b : Int128) (signed : Bool) : Int128 × Bool :=
  let s := add a b
  let carry := decide (cmp s a < 0)
  if signed then
    let an := isNegative a
    let bn := isNegative b
    let sn := isNegative s
    (s, an == bn && sn != an)
  else (s, carry)

def borrowingSub (a b : Int128) (signed : Bool) : Int128 × Bool :=
  let s := sub a b
  let borrow := decide (cmp a b < 0)
  if signed then
    let an := isNegative a
    let bn := isNegative b
    let sn := isNegative s
    (s, an != bn && sn != an)
  else (s, borrow)

def overflowingAdd (a b : Int128) (signed : Bool) : Int128 × Bool :=
  let s := add a b
  match checkedAdd a b signed with
  | some _ => (s, false)
  | none => (s, true)

def overflowingSub (a b : Int128) (signed : Bool) : Int128 × Bool :=
  let s := sub a b
  match checkedSub a b signed with
  | some _ => (s, false)
  | none => (s, true)

def overflowingMul (a b : Int128) (signed : Bool) : Int128 × Bool :=
  let s := mul a b
  match checkedMul a b signed with
  | some _ => (s, false)
  | none => (s, true)

def overflowingNeg (a : Int128) : Int128 × Bool :=
  (neg a, equal a minValue)

def overflowingAbs (a : Int128) : Int128 × Bool :=
  (absValue a, equal a minValue)

def overflowingShl (a : Int128) (amount : Int) : Int128 × Bool :=
  if amount < 0 ∨ (128 : Int) ≤ amount then (zero, true)
  else (shl a amount.toNat, false)

def overflowingShr (a : Int128) (amount : Int) : Int128 × Bool :=
  if amount < 0 ∨ (128 : Int) ≤ amount then (zero, true)
  else (shr a amount.toNat, false)

def overflowingPow (a : Int128) (exponent : Int) (signed : Bool) : Int128 × Bool :=
  if exponent < 0 then (zero, true)
  else
    let p := pow a exponent.toNat
    match checkedPow a exponent signed with
    | some _ => (p, false)
    | none => (p, true)

-- Rotations, byte swap, bit reversal
def rotateLeft (v : Int128) (amount : Nat) : Int128 :=
  let n := amount % 128
  if n = 0 then v
  else bitOr (shl v n) (shr v (128 - n))

def rotateRight (v : Int128) (amount : Nat) : Int128 :=
  let n := amount % 128
  if n = 0 then v
  else bitOr (shr v n) (shl v (128 - n))

def funnelShl (a b : Int128) (amount : Nat) : Int128 :=
  let n := amount % 128
  if n = 0 then a else bitOr (shl a n) (shr b (128 - n))

def funnelShr (a b : Int128) (amount : Nat) : Int128 :=
  let n := amount % 128
  if n = 0 then b else bitOr (shr b n) (shl a (128 - n))

def swapBytes32 (x : Nat) : Nat :=
  ((x &&& 255) <<< 24) ||| (((x >>> 8) &&& 255) <<< 16) |||
  (((x >>> 16) &&& 255) <<< 8) ||| ((x >>> 24) &&& 255)

def swapBytes (v : Int128) : Int128 :=
  { l0 := swapBytes32 v.l3, l1 := swapBytes32 v.l2,
    l2 := swapBytes32 v.l1, l3 := swapBytes32 v.l0 }

def swapBytes16 (x : Nat) : Nat :=
  let b := x &&& 65535
  ((b &&& 255) <<< 8) ||| ((b >>> 8) &&& 255)

def swapBytes64 (x : Nat) : Nat :=
  ((x &&& 255) <<< 56) ||| (((x >>> 8) &&& 255) <<< 48) |||
  (((x >>> 16) &&& 255) <<< 40) ||| (((x >>> 24) &&& 255) <<< 32) |||
  (((x >>> 32) &&& 255) <<< 24) ||| (((x >>> 40) &&& 255) <<< 16) |||
  (((x >>> 48) &&& 255) <<< 8) ||| ((x >>> 56) &&& 255)

def swapBytesWidth (a : Int128) (width : Int) : Int128 :=
  if width = 16 then fromU64 (swapBytes16 a.l0)
  else if width = 32 then fromU64 (swapBytes32 a.l0)
  else if width = 64 then fromU64 (swapBytes64 (lo a))
  else swapBytes a


-- ---------------------------------------------------------------------------
-- Conversions, widening/narrowing, u16 limbs
-- ---------------------------------------------------------------------------

theorem fitsU64_fromU64 (x : Nat) : fitsU64 (fromU64 x) = true := by
  unfold fitsU64 fromU64
  dsimp only
  rfl

theorem fromI64_fitsI64 (x : Nat) : fitsI64 (fromI64 x) = true := by
  unfold fitsI64 fromI64
  dsimp only
  by_cases h : maskLimb (x >>> 32) ≥ SIGN_BIT
  · rw [ite_eq_left h]
    simp
  · rw [ite_eq_right h]
    simp

theorem fromI64_neg_one : fromI64 (2 ^ 64 - 1) = maxValue := by decide

theorem checkedToU64_fromU64 (x : Nat) (hx : x < 2 ^ 64) :
    checkedToU64 (fromU64 x) = some x := by
  have hraw : toU64Raw (fromU64 x) = x := by
    unfold fromU64 toU64Raw
    dsimp only
    rw [maskLimb_eq_mod, maskLimb_eq_mod]
    have hB : LIMB_BASE = 2 ^ 32 := rfl
    rw [hB, Nat.shiftRight_eq_div_pow]
    have hqlt : x / 2 ^ 32 < 2 ^ 32 := by
      rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2 ^ 32)]
      have hpow : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by rw [← Nat.pow_add]
      rw [hpow] at hx
      rw [Nat.mul_comm]
      exact hx
    rw [Nat.mod_eq_of_lt hqlt]
    have hrlt : x % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt x (by decide)
    rw [shiftLeft32_or_join (x / 2 ^ 32) (x % 2 ^ 32) hrlt]
    have hdecomp := Nat.div_add_mod x (2 ^ 32)
    rw [Nat.mul_comm] at hdecomp
    exact hdecomp
  unfold checkedToU64
  rw [fitsU64_fromU64 x]
  rw [hraw]
  rw [ite_eq_left rfl]

theorem checkedToI64_fromI64 (x : Nat) (hx : x < 2 ^ 64) :
    checkedToI64 (fromI64 x) = some x := by
  have hlow : toI64Raw (fromI64 x) = x := by
    have hraw : toU64Raw (fromU64 x) = x := by
      unfold fromU64 toU64Raw
      dsimp only
      rw [maskLimb_eq_mod, maskLimb_eq_mod]
      have hB : LIMB_BASE = 2 ^ 32 := rfl
      rw [hB, Nat.shiftRight_eq_div_pow]
      have hqlt : x / 2 ^ 32 < 2 ^ 32 := by
        rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2 ^ 32)]
        have hpow : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by rw [← Nat.pow_add]
        rw [hpow] at hx
        rw [Nat.mul_comm]
        exact hx
      rw [Nat.mod_eq_of_lt hqlt]
      have hrlt : x % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt x (by decide)
      rw [shiftLeft32_or_join (x / 2 ^ 32) (x % 2 ^ 32) hrlt]
      have hdecomp := Nat.div_add_mod x (2 ^ 32)
      rw [Nat.mul_comm] at hdecomp
      exact hdecomp
    have h1 : toI64Raw (fromI64 x) = toU64Raw (fromU64 x) := by
      unfold toI64Raw toU64Raw fromI64 fromU64
      dsimp only
    rw [h1, hraw]
  unfold checkedToI64
  rw [fromI64_fitsI64 x]
  rw [hlow]
  rw [ite_eq_left rfl]

theorem normalize_ge128 (v : Int128) (width : Int) (signed : Bool)
    (h : width ≥ 128) : normalize v width signed = v := by
  unfold normalize
  rw [ite_eq_left h]

theorem normalize_nonpos (v : Int128) (width : Int) (signed : Bool)
    (h : width ≤ 0) : normalize v width signed = zero := by
  unfold normalize
  have hnot : ¬ width ≥ 128 := by omega
  rw [ite_eq_right hnot, ite_eq_left h]

theorem u16Join (x : Nat) (hx : x < 2 ^ 32) :
    (x &&& 65535) ||| (((x >>> 16) &&& 65535) <<< 16) = x := by
  have h65535 : (65535 : Nat) = 2 ^ 16 - 1 := by decide
  rw [h65535, Nat.and_two_pow_sub_one_eq_mod]
  have hshift : x >>> 16 = x / 2 ^ 16 := Nat.shiftRight_eq_div_pow x 16
  rw [hshift]
  have hlt16 : x / 2 ^ 16 < 2 ^ 16 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2 ^ 16)]
    have hpow : (2 : Nat) ^ 32 = 2 ^ 16 * 2 ^ 16 := by rw [← Nat.pow_add]
    rw [hpow] at hx
    rw [Nat.mul_comm]
    exact hx
  rw [Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt hlt16]
  rw [Nat.or_comm]
  have hrlt : x % 2 ^ 16 < 2 ^ 16 := Nat.mod_lt x (by decide)
  have hj := Nat.shiftLeft_add_eq_or_of_lt (i := 16) (b := x % 2 ^ 16)
    (a := x / 2 ^ 16) hrlt
  rw [← hj, Nat.shiftLeft_eq]
  have hdecomp := Nat.div_add_mod x (2 ^ 16)
  rw [Nat.mul_comm] at hdecomp
  exact hdecomp

theorem fromU16Limbs_u16Limbs {v : Int128} (h : WellFormed v) :
    fromU16Limbs (u16Limbs v) = v := by
  obtain ⟨h0, h1, h2, h3⟩ := h
  unfold fromU16Limbs u16Limbs
  dsimp only
  apply Int128.ext
  · simp only [make]
    rw [u16Join v.l0 h0, maskLimb_of_lt h0]
  · simp only [make]
    rw [u16Join v.l1 h1, maskLimb_of_lt h1]
  · simp only [make]
    rw [u16Join v.l2 h2, maskLimb_of_lt h2]
  · simp only [make]
    rw [u16Join v.l3 h3, maskLimb_of_lt h3]


-- ---------------------------------------------------------------------------
-- Numeric value, shifts, signed shifts
-- ---------------------------------------------------------------------------

theorem toNat_lt_M128 {v : Int128} (h : WellFormed v) : toNat v < M128 := by
  obtain ⟨h0, h1, h2, h3⟩ := h
  unfold LIMB_BASE at h0 h1 h2 h3
  unfold toNat M128
  omega

theorem fromNat_toNat {v : Int128} (h : WellFormed v) :
    fromNat (toNat v) = v := by
  obtain ⟨h0, h1, h2, h3⟩ := h
  unfold fromNat make maskLimb LIMB_MASK
  rw [Nat.and_two_pow_sub_one_eq_mod (toNat v) 32,
      Nat.and_two_pow_sub_one_eq_mod (toNat v / 2 ^ 32) 32,
      Nat.and_two_pow_sub_one_eq_mod (toNat v / 2 ^ 64) 32,
      Nat.and_two_pow_sub_one_eq_mod (toNat v / 2 ^ 96) 32]
  unfold toNat
  unfold LIMB_BASE at h0 h1 h2 h3
  apply Int128.ext <;> dsimp only <;> omega

theorem toNat_shl {a : Int128} (h : WellFormed a) {n : Nat} (hn : n < 128) :
    toNat (shl a n) = (toNat a * 2 ^ n) % M128 := by
  unfold shl
  by_cases h0 : n = 0
  · rw [ite_eq_left h0, h0, Nat.pow_zero, Nat.mul_one]
    exact (Nat.mod_eq_of_lt (toNat_lt_M128 h)).symm
  · have hge : ¬ n ≥ 128 := by omega
    rw [ite_eq_right h0, ite_eq_right hge, toNat_fromNat, Nat.mod_mod]

theorem toNat_shr {a : Int128} (h : WellFormed a) {n : Nat} (hn : n < 128) :
    toNat (shr a n) = toNat a / 2 ^ n := by
  unfold shr
  by_cases h0 : n = 0
  · rw [ite_eq_left h0, h0, Nat.pow_zero, Nat.div_one]
  · have hge : ¬ n ≥ 128 := by omega
    rw [ite_eq_right h0, ite_eq_right hge, toNat_fromNat]
    have hle : toNat a / 2 ^ n ≤ toNat a := Nat.div_le_self _ _
    have hlt : toNat a / 2 ^ n < M128 :=
      Nat.lt_of_le_of_lt hle (toNat_lt_M128 h)
    exact Nat.mod_eq_of_lt hlt

theorem shrSigned_ge128_neg {a : Int128} (amount : Nat)
    (hneg : isNegative a = true) (ha : 128 ≤ amount) :
    shrSigned a amount = maxValue := by
  unfold shrSigned
  have h0 : ¬ amount = 0 := by omega
  rw [ite_eq_right h0, ite_eq_left ha, ite_eq_left hneg]

theorem shrSigned_nonneg {a : Int128} (amount : Nat)
    (hnonneg : isNegative a = false) : shrSigned a amount = shr a amount := by
  unfold shrSigned shr
  by_cases h0 : amount = 0
  · simp [h0]
  · by_cases hge : 128 ≤ amount
    · simp [h0, hge, hnonneg]
    · simp [h0, hge, hnonneg]


-- ---------------------------------------------------------------------------
-- Bit operations, predicates, comparisons, bit tests
-- ---------------------------------------------------------------------------

theorem bitNot_not (a : Int128) : bitNot (bitNot a) = a := by
  apply Int128.ext <;> simp only [bitNot] <;>
    rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem bitAnd_comm (a b : Int128) : bitAnd a b = bitAnd b a := by
  apply Int128.ext <;> simp only [bitAnd] <;> exact Nat.and_comm _ _

theorem bitAnd_wellFormed {a b : Int128} (ha : WellFormed a) (hb : WellFormed b) :
    WellFormed (bitAnd a b) := by
  obtain ⟨ha0, ha1, ha2, ha3⟩ := ha
  obtain ⟨hb0, hb1, hb2, hb3⟩ := hb
  exact ⟨Nat.lt_of_le_of_lt Nat.and_le_left ha0,
         Nat.lt_of_le_of_lt Nat.and_le_left ha1,
         Nat.lt_of_le_of_lt Nat.and_le_left ha2,
         Nat.lt_of_le_of_lt Nat.and_le_left ha3⟩

theorem testBit_out_of_range (v : Int128) (i : Int)
    (h : i < 0 ∨ (128 : Int) ≤ i) : testBit v i = false := by
  unfold testBit
  rw [ite_eq_left h]

theorem isZero_eq_true_iff (v : Int128) :
    isZero v = true ↔ v.l0 = 0 ∧ v.l1 = 0 ∧ v.l2 = 0 ∧ v.l3 = 0 := by
  unfold isZero
  simp [Bool.and_eq_true, and_assoc]

theorem equal_true_iff (a b : Int128) :
    equal a b = true ↔
      a.l0 = b.l0 ∧ a.l1 = b.l1 ∧ a.l2 = b.l2 ∧ a.l3 = b.l3 := by
  unfold equal
  simp [Bool.and_eq_true, and_assoc]

theorem cmpSigned_negative_lt (a b : Int128)
    (ha : isNegative a = true) (hb : isNegative b = false) :
    cmpSigned a b = -1 := by
  unfold cmpSigned
  simp [ha, hb]


-- ---------------------------------------------------------------------------
-- Leading/trailing zeros, population counts, bit width, powers of two
-- ---------------------------------------------------------------------------

theorem leadingZeros_zero : leadingZeros zero = 128 := by
  simp [leadingZeros, zero]

theorem leadingZeros_le_add_bitWidth (v : Int128) :
    leadingZeros v ≤ 128 ∧ leadingZeros v + bitWidth v = 128 := by
  have hclz : ∀ x : Nat, clz32 x ≤ 32 := by
    intro x
    unfold clz32 bitWidth32
    by_cases h : x = 0
    · rw [ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      omega
  unfold bitWidth
  by_cases h3 : v.l3 ≠ 0
  · have hl : leadingZeros v = clz32 v.l3 := by
      unfold leadingZeros
      rw [ite_eq_left h3]
    rw [hl]
    have := hclz v.l3
    constructor <;> omega
  · have hl3 : leadingZeros v =
        (if v.l2 ≠ 0 then 32 + clz32 v.l2
         else if v.l1 ≠ 0 then 64 + clz32 v.l1
         else if v.l0 ≠ 0 then 96 + clz32 v.l0
         else 128) := by
      unfold leadingZeros
      rw [ite_eq_right h3]
    rw [hl3]
    by_cases h2 : v.l2 ≠ 0
    · rw [ite_eq_left h2]
      have := hclz v.l2
      constructor <;> omega
    · rw [ite_eq_right h2]
      by_cases h1 : v.l1 ≠ 0
      · rw [ite_eq_left h1]
        have := hclz v.l1
        constructor <;> omega
      · rw [ite_eq_right h1]
        by_cases h0 : v.l0 ≠ 0
        · rw [ite_eq_left h0]
          have := hclz v.l0
          constructor <;> omega
        · rw [ite_eq_right h0]
          constructor <;> omega

theorem trailingZeros_zero : trailingZeros zero = 128 := by
  simp [trailingZeros, zero]

theorem countZeros_add_countOnes (v : Int128) :
    countZeros v + countOnes v = 128 := by
  have hpc : ∀ (n : Nat) (x : Nat), popcountAux n x ≤ n := by
    intro n
    induction n with
    | zero =>
        intro x
        simp [popcountAux]
    | succ n ih =>
        intro x
        simp only [popcountAux]
        have h1 := ih (x / 2)
        have h2 := Nat.mod_lt x (by decide : 0 < 2)
        omega
  have hb : countOnes v ≤ 128 := by
    unfold countOnes popcount32
    have h0 := hpc 32 v.l0
    have h1 := hpc 32 v.l1
    have h2 := hpc 32 v.l2
    have h3 := hpc 32 v.l3
    omega
  unfold countZeros
  omega

theorem isPowerOfTwo_true_iff (v : Int128) :
    isPowerOfTwo v = true ↔ isZero v = false ∧ countOnes v = 1 := by
  unfold isPowerOfTwo
  simp [Bool.and_eq_true]

theorem nextPowerOfTwo_power {v : Int128} (h : isPowerOfTwo v = true) :
    nextPowerOfTwo v = v := by
  have hz : isZero v = false :=
    ((isPowerOfTwo_true_iff v).mp h).1
  unfold nextPowerOfTwo
  have hz' : ¬ isZero v = true := by simp [hz]
  rw [ite_eq_right hz']
  rw [ite_eq_left h]


-- ---------------------------------------------------------------------------
-- Rotations and byte swap
-- ---------------------------------------------------------------------------

theorem rotateLeft_zero (v : Int128) : rotateLeft v 0 = v := by
  unfold rotateLeft
  simp

theorem rotateLeft_one_one : rotateLeft one 1 = make 2 0 0 0 := by decide

theorem swapBytes_wellFormed (v : Int128) : WellFormed (swapBytes v) := by
  have hbyte : ∀ y : Nat, (y &&& 255) < 2 ^ 8 := by
    intro y
    have h255 : (255 : Nat) = 2 ^ 8 - 1 := by decide
    rw [h255, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt y (by decide : 0 < 2 ^ 8)
  have hshift : ∀ (t k : Nat), t < 2 ^ 8 → k ≤ 24 → (t <<< k) < 2 ^ 32 := by
    intro t k ht hk
    rw [Nat.shiftLeft_eq]
    have hm := Nat.mul_lt_mul_of_pos_right ht (Nat.two_pow_pos k)
    have hpow : 2 ^ 8 * 2 ^ k ≤ 2 ^ 32 := by
      rw [← Nat.pow_add]
      exact Nat.pow_le_pow_right (by decide : 2 > 0) (by omega)
    exact Nat.lt_of_lt_of_le hm hpow
  have h32 : ∀ x : Nat, swapBytes32 x < 2 ^ 32 := by
    intro x
    unfold swapBytes32
    have ht0 : ((x &&& 255) <<< 24) < 2 ^ 32 :=
      hshift _ 24 (hbyte x) (by omega)
    have ht1 : (((x >>> 8) &&& 255) <<< 16) < 2 ^ 32 :=
      hshift _ 16 (hbyte (x >>> 8)) (by omega)
    have ht2 : (((x >>> 16) &&& 255) <<< 8) < 2 ^ 32 :=
      hshift _ 8 (hbyte (x >>> 16)) (by omega)
    have ht3 : ((x >>> 24) &&& 255) < 2 ^ 32 :=
      Nat.lt_of_lt_of_le (hbyte (x >>> 24)) (by decide : 2 ^ 8 ≤ 2 ^ 32)
    have h01 := Nat.or_lt_two_pow ht0 ht1
    have h012 := Nat.or_lt_two_pow h01 ht2
    exact Nat.or_lt_two_pow h012 ht3
  unfold WellFormed swapBytes LIMB_BASE
  dsimp only
  exact ⟨h32 v.l3, h32 v.l2, h32 v.l1, h32 v.l0⟩

theorem swapBytes_concrete :
    swapBytes (make 0x01020304 0x05060708 0x090A0B0C 0x0D0E0F10) =
      make 0x100F0E0D 0x0C0B0A09 0x08070605 0x04030201 := by decide


-- ---------------------------------------------------------------------------
-- Multiplication, powers, and overflow/guard laws
-- ---------------------------------------------------------------------------

theorem toNat_mul (a b : Int128) :
    toNat (mul a b) = (toNat a * toNat b) % M128 := by
  unfold mul
  rw [toNat_fromNat, Nat.mod_mod]

theorem toNat_pow (a : Int128) (n : Nat) :
    toNat (pow a n) = (toNat a ^ n) % M128 := by
  induction n with
  | zero =>
      simp only [pow]
      have h1 : toNat one = 1 := by decide
      rw [h1]
      exact (Nat.mod_eq_of_lt (by decide : 1 < M128)).symm
  | succ n ih =>
      simp only [pow]
      rw [toNat_mul, ih, Nat.pow_succ]
      rw [Nat.mod_mul_mod (toNat a ^ n) (toNat a) M128]

theorem overflowingNeg_flag_iff (a : Int128) :
    (overflowingNeg a).2 = true ↔ a = minValue := by
  unfold overflowingNeg
  dsimp only
  rw [equal_true_iff]
  constructor
  · rintro ⟨h0, h1, h2, h3⟩
    exact Int128.ext h0 h1 h2 h3
  · intro h
    subst h
    exact ⟨rfl, rfl, rfl, rfl⟩

theorem shl_guard_laws (a : Int128) (amount : Int)
    (h : amount < 0 ∨ (128 : Int) ≤ amount) :
    checkedShl a amount = none ∧ overflowingShl a amount = (zero, true) := by
  unfold checkedShl overflowingShl
  rw [ite_eq_left h, ite_eq_left h]
  exact ⟨rfl, rfl⟩

theorem carryingAdd_eq_overflowingAdd (a b : Int128) (signed : Bool) :
    carryingAdd a b signed = overflowingAdd a b signed := by
  cases signed with
  | true =>
      unfold carryingAdd overflowingAdd checkedAdd
      dsimp only
      by_cases hc : (isNegative a == isNegative b &&
          isNegative (add a b) != isNegative a) = true
      · simp [hc]
      · simp [hc]
  | false =>
      unfold carryingAdd overflowingAdd checkedAdd
      dsimp only
      by_cases hc : cmp (add a b) a < 0
      · simp [hc]
      · simp [hc]

theorem checkedPow_neg_none (a : Int128) (exponent : Int) (signed : Bool)
    (h : exponent < 0) : checkedPow a exponent signed = none := by
  unfold checkedPow
  rw [ite_eq_left h]

end XDesign.Stdlib.Int128More
