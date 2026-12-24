/-
  XDesign.StdlibArchMoreB
  ------------------------
  Lean models and machine-checked contract laws for additional pure helper
  families in X's `stdlib/ext/arch/` modules not covered by the earlier
  `StdlibExtMop.lean` sections (see `formal/ProofLedgerArchMoreB.md`):

  * `riscv32.x` / `riscv64.x` : clz/clrs lane scans, pkbt16/pktb16 packing,
    sunpkd byte unpacks, pbsad absolute-difference sums, orc_b broadcast.
  * `hexagonv.x`              : predicate-byte ops, popcount, lane-list bitwise
    vector ops, pair flatten/split, predicate-list ops, range masks.
  * `archmisc.x`              : byte-memory load/store/pack roundtrips,
    atomic wait64 dispatch and notify wake-bound contracts.
  * `loongarch32.x`           : remaining wrapper delegation/argument-order laws.
  * `mips.x` / `mips64.x`     : trap-code irrelevance for the break contracts.

  Conventions
  * Bit patterns are `Nat` low-bit patterns; `uxW v w = v % 2^w` models
    `arch.ux`, `maskW w = 2^w - 1` models `bits.mask`.
  * Reasoning uses Lean core only (`import Init`), no Mathlib; branching is
    explicit `by_cases` with `ite_eq_left`/`ite_eq_right`, and arithmetic
    closes with `omega`.
-/
import Init

namespace XDesign.Stdlib.ArchMoreB

def maskW (w : Nat) : Nat := 2 ^ w - 1
def uxW (v w : Nat) : Nat := v % 2 ^ w

-- ===== riscv32.x / riscv64.x: clz / clrs lane scans =====
def clzAux (x : Nat) : Nat → Nat
  | 0 => 0
  | w + 1 => if x ≥ 2 ^ w then 0 else 1 + clzAux x w

def clzW (v w : Nat) : Nat := clzAux (uxW v w) w

theorem clzW_le (v w : Nat) : clzW v w ≤ w := by
  unfold clzW
  have hle : ∀ (x n : Nat), clzAux x n ≤ n := by
    intro x n
    induction n generalizing x with
    | zero => simp [clzAux]
    | succ n ih =>
        unfold clzAux
        by_cases h : x ≥ 2 ^ n
        · rw [ite_eq_left h]
          omega
        · rw [ite_eq_right h]
          have := ih x
          omega
  exact hle (uxW v w) w

theorem clzW_zero (w : Nat) : clzW 0 w = w := by
  unfold clzW uxW
  rw [Nat.zero_mod]
  have hz : ∀ n, clzAux 0 n = n := by
    intro n
    induction n with
    | zero => rfl
    | succ n ih =>
        unfold clzAux
        have h : ¬ (0 ≥ 2 ^ n) := by
          have := Nat.two_pow_pos n
          omega
        rw [ite_eq_right h]
        rw [ih]
        omega
  exact hz w

theorem clzW_mask (w : Nat) : clzW (maskW w) w = 0 := by
  unfold clzW uxW
  have hmlt : maskW w < 2 ^ w := by
    unfold maskW
    have := Nat.two_pow_pos w
    omega
  rw [Nat.mod_eq_of_lt hmlt]
  have hmask : ∀ n, clzAux (maskW n) n = 0 := by
    intro n
    induction n with
    | zero => rfl
    | succ n ih =>
        unfold clzAux
        have h : maskW (n + 1) ≥ 2 ^ n := by
          unfold maskW
          have hp : 2 ^ (n + 1) = 2 * 2 ^ n := by
            rw [Nat.pow_succ, Nat.mul_comm]
          have := Nat.two_pow_pos n
          omega
        rw [ite_eq_left h]
  exact hmask w

theorem clzW_examples :
    clzW 0xFF 8 = 0 ∧ clzW 1 8 = 7 ∧ clzW 0 8 = 8 ∧
      clzW 0x00F00000 32 = 8 ∧ clzW 0 64 = 64 := by decide

def clrsW (v w : Nat) : Nat :=
  if w = 0 then 0
  else
    let x := uxW v w
    let y := x ^^^ uxW (2 * x) w
    if y = 0 then w - 1 else clzW y w

theorem clrsW_bounds (v w : Nat) (hw : 1 ≤ w) : clrsW v w ≤ w - 1 := by
  unfold clrsW
  have hw0 : w ≠ 0 := by omega
  rw [ite_eq_right hw0]
  dsimp only
  have hclzlt : ∀ (x n : Nat), x ≠ 0 → x < 2 ^ n → clzAux x n < n := by
    intro x n hx hlt
    induction n generalizing x with
    | zero =>
        have : x < 1 := hlt
        omega
    | succ n ih =>
        unfold clzAux
        by_cases h : x ≥ 2 ^ n
        · rw [ite_eq_left h]
          omega
        · rw [ite_eq_right h]
          have hxw : x < 2 ^ n := by omega
          have := ih x hx hxw
          omega
  by_cases hy : (uxW v w ^^^ uxW (2 * uxW v w) w) = 0
  · rw [ite_eq_left hy]
    omega
  · rw [ite_eq_right hy]
    have hlt : uxW v w ^^^ uxW (2 * uxW v w) w < 2 ^ w :=
      Nat.xor_lt_two_pow (Nat.mod_lt _ (Nat.two_pow_pos w))
        (Nat.mod_lt _ (Nat.two_pow_pos w))
    have h := hclzlt _ w hy hlt
    unfold clzW
    change clzAux ((uxW v w ^^^ uxW (2 * uxW v w) w) % 2 ^ w) w ≤ w - 1
    rw [Nat.mod_eq_of_lt hlt]
    omega

theorem clrsW_zero (w : Nat) (hw : 1 ≤ w) : clrsW 0 w = w - 1 := by
  unfold clrsW
  have hw0 : w ≠ 0 := by omega
  rw [ite_eq_right hw0]
  dsimp only
  have hux : uxW 0 w = 0 := by unfold uxW; rw [Nat.zero_mod]
  rw [hux]
  have h2 : uxW (2 * 0) w = 0 := by unfold uxW; rw [Nat.mul_zero, Nat.zero_mod]
  rw [h2]
  have hxor : (0 : Nat) ^^^ 0 = 0 := by rw [Nat.xor_self]
  rw [hxor]
  rw [ite_eq_left rfl]

-- ===== riscv32.x / riscv64.x: pkbt16 / pktb16 =====
def pkbtChunk (x y : Nat) : Nat :=
  (x % 65536) * 65536 + (y % 65536)

theorem pkbtChunk_low (x y : Nat) : pkbtChunk x y % 65536 = y % 65536 := by
  unfold pkbtChunk
  rw [Nat.add_comm]
  rw [Nat.add_mul_mod_self_right]
  exact Nat.mod_mod y 65536

theorem pkbtChunk_high (x y : Nat) : pkbtChunk x y / 65536 = x % 65536 := by
  unfold pkbtChunk
  rw [Nat.add_comm]
  rw [Nat.add_mul_div_right _ _ (by decide : 0 < 65536)]
  have hy := Nat.mod_lt y (by decide : 0 < 65536)
  rw [Nat.div_eq_of_lt hy, Nat.zero_add]

def rv32Pkbt16 (a b : Nat) : Nat := pkbtChunk (uxW a 32) (uxW b 32)
def rv32Pktb16 (a b : Nat) : Nat := pkbtChunk (uxW b 32) (uxW a 32)
def rv64Pkbt16 (a b : Nat) : Nat :=
  pkbtChunk (uxW a 32) (uxW b 32) +
    pkbtChunk (uxW (a / 2 ^ 32) 32) (uxW (b / 2 ^ 32) 32) * 2 ^ 32
def rv64Pktb16 (a b : Nat) : Nat :=
  pkbtChunk (uxW b 32) (uxW a 32) +
    pkbtChunk (uxW (b / 2 ^ 32) 32) (uxW (a / 2 ^ 32) 32) * 2 ^ 32

theorem rv32Pkbt16_high_ignored (a b k m : Nat) :
    rv32Pkbt16 (a + k * 2 ^ 32) (b + m * 2 ^ 32) = rv32Pkbt16 a b := by
  unfold rv32Pkbt16
  have h1 : uxW (a + k * 2 ^ 32) 32 = uxW a 32 := by
    unfold uxW
    exact Nat.add_mul_mod_self_right a k (2 ^ 32)
  have h2 : uxW (b + m * 2 ^ 32) 32 = uxW b 32 := by
    unfold uxW
    exact Nat.add_mul_mod_self_right b m (2 ^ 32)
  rw [h1, h2]

theorem pkbt_pktb_swap (a b : Nat) :
    rv32Pktb16 a b = rv32Pkbt16 b a ∧ rv64Pktb16 a b = rv64Pkbt16 b a := by
  constructor <;> rfl

-- ===== riscv32.x / riscv64.x: sunpkd byte unpack =====
def sxByte16 (b : Nat) : Nat :=
  if b % 256 < 128 then b % 256 else b % 256 + 65280

def sunpkdChunk (a srcByte : Nat) : Nat :=
  let b0 := a % 256
  let bs := (a / 2 ^ (8 * srcByte)) % 256
  sxByte16 b0 + sxByte16 bs * 65536

theorem sunpkdChunk_lt (a src : Nat) : sunpkdChunk a src < 2 ^ 32 := by
  unfold sunpkdChunk
  dsimp only
  have hsx : ∀ b, sxByte16 b < 65536 := by
    intro b
    unfold sxByte16
    have := Nat.mod_lt b (by decide : 0 < 256)
    by_cases h : b % 256 < 128
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  have h0 := hsx (a % 256)
  have h1 := hsx ((a / 2 ^ (8 * src)) % 256)
  omega

theorem sunpkdChunk_low (a src : Nat) : sunpkdChunk a src % 65536 = sxByte16 (a % 256) := by
  unfold sunpkdChunk
  dsimp only
  rw [Nat.add_mul_mod_self_right]
  have hsx : sxByte16 (a % 256) < 65536 := by
    unfold sxByte16
    have := Nat.mod_lt (a % 256) (by decide : 0 < 256)
    by_cases h : a % 256 % 256 < 128
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  rw [Nat.mod_eq_of_lt hsx]

theorem sunpkdChunk_high (a src : Nat) :
    sunpkdChunk a src / 65536 = sxByte16 ((a / 2 ^ (8 * src)) % 256) := by
  unfold sunpkdChunk
  dsimp only
  rw [Nat.add_mul_div_right _ _ (by decide : 0 < 65536)]
  have hsx : sxByte16 (a % 256) < 65536 := by
    unfold sxByte16
    have := Nat.mod_lt (a % 256) (by decide : 0 < 256)
    by_cases h : a % 256 % 256 < 128
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  rw [Nat.div_eq_of_lt hsx, Nat.zero_add]

def rv32Sunpkd (a : Nat) (src : Nat) : Nat :=
  sunpkdChunk (uxW a 32) src
def rv64Sunpkd (a : Nat) (src : Nat) : Nat :=
  sunpkdChunk (uxW a 32) src +
    sunpkdChunk (uxW (a / 2 ^ 32) 32) src * 2 ^ 32

-- ===== riscv32.x / riscv64.x: pbsad byte absolute-difference sum =====
def byteAt (v k : Nat) : Nat := (v / 2 ^ (8 * k)) % 256

def absDiff (x y : Nat) : Nat := if x ≥ y then x - y else y - x

def pbsadAux (a b : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => absDiff (byteAt a n) (byteAt b n) + pbsadAux a b n

def rvPbsad (a b : Nat) : Nat := pbsadAux a b 8

theorem rvPbsad_le (a b : Nat) : rvPbsad a b ≤ 2040 := by
  unfold rvPbsad
  have hbyte : ∀ v k, byteAt v k < 256 := by
    intro v k
    unfold byteAt
    exact Nat.mod_lt _ (by decide : 0 < 256)
  have habs : ∀ x y, x < 256 → y < 256 → absDiff x y ≤ 255 := by
    intro x y hx hy
    unfold absDiff
    by_cases h : x ≥ y
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  have hle : ∀ n, pbsadAux a b n ≤ 255 * n := by
    intro n
    induction n with
    | zero => simp [pbsadAux]
    | succ n ih =>
        unfold pbsadAux
        have h := habs (byteAt a n) (byteAt b n) (hbyte a n) (hbyte b n)
        omega
  have h := hle 8
  omega

theorem rvPbsad_comm (a b : Nat) : rvPbsad a b = rvPbsad b a := by
  unfold rvPbsad
  have hcomm : ∀ x y, absDiff x y = absDiff y x := by
    intro x y
    unfold absDiff
    by_cases h : x ≥ y
    · by_cases h2 : y ≥ x
      · rw [ite_eq_left h, ite_eq_left h2]; omega
      · rw [ite_eq_left h, ite_eq_right h2]
    · by_cases h2 : y ≥ x
      · rw [ite_eq_right h, ite_eq_left h2]
      · rw [ite_eq_right h, ite_eq_right h2]; omega
  have h : ∀ n, pbsadAux a b n = pbsadAux b a n := by
    intro n
    induction n with
    | zero => rfl
    | succ n ih =>
        unfold pbsadAux
        rw [hcomm, ih]
  exact h 8

theorem rvPbsad_eq_zero_iff (a b : Nat) :
    rvPbsad a b = 0 ↔ ∀ k, k < 8 → byteAt a k = byteAt b k := by
  unfold rvPbsad
  have hiff : ∀ n, pbsadAux a b n = 0 ↔ ∀ k, k < n → byteAt a k = byteAt b k := by
    intro n
    induction n with
    | zero =>
        constructor
        · intro _ k hk; omega
        · intro _; rfl
    | succ n ih =>
        unfold pbsadAux
        constructor
        · intro h
          have hsum := Nat.add_eq_zero_iff.mp h
          intro k hk
          by_cases hkn : k = n
          · have h1 := hsum.1
            unfold absDiff at h1
            by_cases hge : byteAt a n ≥ byteAt b n
            · rw [ite_eq_left hge] at h1
              rw [hkn]; omega
            · rw [ite_eq_right hge] at h1
              rw [hkn]; omega
          · exact (ih.mp hsum.2) k (by omega)
        · intro h
          have hprev := ih.mpr (fun k hk => h k (by omega))
          have hn := h n (by omega)
          have hzero : absDiff (byteAt a n) (byteAt b n) = 0 := by
            unfold absDiff
            by_cases hge : byteAt a n ≥ byteAt b n
            · rw [ite_eq_left hge]; omega
            · rw [ite_eq_right hge]; omega
          rw [hzero, hprev]
  exact hiff 8

-- ===== riscv32.x / riscv64.x: orc_b broadcast =====
def orcB (a : Nat) : Nat := (uxW a 8) * 0x0101010101010101

theorem orcB_lt (a : Nat) : orcB a < 2 ^ 64 := by
  unfold orcB
  have hb : uxW a 8 ≤ 255 := by
    have := Nat.mod_lt a (by decide : 0 < 256)
    unfold uxW
    omega
  have hC : 255 * 0x0101010101010101 = 2 ^ 64 - 1 := by decide
  have hle : uxW a 8 * 0x0101010101010101 ≤ 255 * 0x0101010101010101 :=
    Nat.mul_le_mul_right _ hb
  omega

theorem orcB_low_byte (a : Nat) : orcB a % 256 = a % 256 := by
  unfold orcB
  rw [Nat.mul_mod]
  have hc : 0x0101010101010101 % 256 = 1 := by decide
  rw [hc, Nat.mul_one]
  have h1 : uxW a 8 % 256 = uxW a 8 := by
    unfold uxW
    rw [Nat.mod_mod_of_dvd _ (by decide : 256 ∣ 2 ^ 8)]
  rw [h1]
  unfold uxW
  exact Nat.mod_mod_of_dvd a (by decide : 256 ∣ 2 ^ 8)

-- ===== Hexagonv predicate-byte helpers =====
def hxPnot (a : Nat) : Nat := maskW 8 ^^^ uxW a 8

def hxPand (a b : Nat) (invB : Bool) : Nat :=
  match invB with
  | true => a &&& (maskW 8 ^^^ uxW b 8)
  | false => a &&& uxW b 8

def hxPxor (a b : Nat) : Nat := uxW (a ^^^ b) 8

def hxPall8 (a : Nat) : Nat :=
  if uxW a 8 = 255 then 255 else 0

def hxPany8 (a : Nat) : Nat :=
  if uxW a 8 ≠ 0 then 255 else 0

theorem hxPnot_involutive (a : Nat) : hxPnot (hxPnot a) = uxW a 8 := by
  unfold hxPnot
  have hlt : maskW 8 ^^^ uxW a 8 < 2 ^ 8 := by
    apply Nat.xor_lt_two_pow
    · unfold maskW
      decide
    · exact Nat.mod_lt _ (Nat.two_pow_pos 8)
  unfold uxW at *
  rw [Nat.mod_eq_of_lt hlt]
  rw [← Nat.xor_assoc, Nat.xor_self, Nat.zero_xor]

theorem hxPand_self (a : Nat) : hxPand a a false = uxW a 8 := by
  unfold hxPand
  let x := uxW a 8
  have hx : a &&& maskW 8 = x := by
    unfold x uxW maskW
    rw [Nat.and_two_pow_sub_one_eq_mod]
  have hxm : x &&& maskW 8 = x := by
    unfold x uxW maskW
    rw [Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_mod a (2 ^ 8)
  have hxl : x < 2 ^ 8 := Nat.mod_lt _ (Nat.two_pow_pos 8)
  have hxmask : (a &&& x) = (a &&& maskW 8) &&& x := by
    calc a &&& x = a &&& (x &&& maskW 8) := by rw [hxm]
      _ = a &&& (maskW 8 &&& x) := by rw [Nat.and_comm x (maskW 8)]
      _ = (a &&& maskW 8) &&& x := by rw [← Nat.and_assoc]
  rw [hxmask, hx]
  exact Nat.and_self x

theorem hxPand_not_self (a : Nat) : hxPand a a true = 0 := by
  unfold hxPand
  let x := uxW a 8
  have hx : a &&& maskW 8 = x := by
    unfold x uxW maskW
    rw [Nat.and_two_pow_sub_one_eq_mod]
  have hxm : x &&& maskW 8 = x := by
    unfold x uxW maskW
    rw [Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_mod a (2 ^ 8)
  have hxl : x < 2 ^ 8 := Nat.mod_lt _ (Nat.two_pow_pos 8)
  have hm : maskW 8 < 2 ^ 8 := by unfold maskW; decide
  have hy : maskW 8 ^^^ x < 2 ^ 8 := Nat.xor_lt_two_pow hm hxl
  have hym : (maskW 8 ^^^ x) &&& maskW 8 = (maskW 8 ^^^ x) := by
    rw [show maskW 8 = 2 ^ 8 - 1 by rfl]
    rw [Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_eq_of_lt hy
  have hxmask : (a &&& (maskW 8 ^^^ x)) =
      (a &&& maskW 8) &&& (maskW 8 ^^^ x) := by
    calc a &&& (maskW 8 ^^^ x)
        = a &&& ((maskW 8 ^^^ x) &&& maskW 8) := by rw [hym]
      _ = a &&& (maskW 8 &&& (maskW 8 ^^^ x)) := by rw [Nat.and_comm (maskW 8 ^^^ x) (maskW 8)]
      _ = (a &&& maskW 8) &&& (maskW 8 ^^^ x) := by rw [← Nat.and_assoc]
  rw [hxmask, hx]
  rw [Nat.and_xor_distrib_left]
  have h1 : x &&& maskW 8 = x := hxm
  rw [h1, Nat.and_self, Nat.xor_self]

theorem hxPxor_self (a : Nat) : hxPxor a a = 0 := by
  unfold hxPxor uxW
  rw [Nat.xor_self]

theorem hxPall_any_iff (a : Nat) :
    (hxPall8 a = 255 ↔ uxW a 8 = 255) ∧
      (hxPany8 a = 255 ↔ uxW a 8 ≠ 0) := by
  constructor
  · unfold hxPall8
    by_cases h : uxW a 8 = 255
    · rw [ite_eq_left h]; constructor
      · intro _; exact h
      · intro _; rfl
    · rw [ite_eq_right h]; constructor
      · intro h2; exact absurd h2 (by decide)
      · intro h2; exact absurd h2 h
  · unfold hxPany8
    by_cases h : uxW a 8 ≠ 0
    · rw [ite_eq_left h]; constructor
      · intro _; exact h
      · intro _; rfl
    · rw [ite_eq_right h]; constructor
      · intro h2; exact absurd h2 (by decide)
      · intro h2; exact absurd h2 h

def hxPTstbit (v bit : Nat) (neg : Bool) : Nat :=
  let set : Prop := (uxW v 32 / 2 ^ (bit % 32)) % 2 = 1
  match neg with
  | true => if set then 0 else 1
  | false => if set then 1 else 0

theorem hxPTstbit_spec (v bit : Nat) :
    hxPTstbit v bit true + hxPTstbit v bit false = 1 ∧
      hxPTstbit v bit false ≤ 1 := by
  unfold hxPTstbit
  dsimp only
  by_cases h : (uxW v 32 / 2 ^ (bit % 32)) % 2 = 1
  · rw [ite_eq_left h, ite_eq_left h]
    constructor <;> omega
  · rw [ite_eq_right h, ite_eq_right h]
    constructor <;> omega

-- ===== Hexagonv popcount =====
def hxPopcountAux (x : Nat) : Nat → Nat
  | 0 => 0
  | w + 1 => x % 2 + hxPopcountAux (x / 2) w

def hxPopcount (v w : Nat) : Nat := hxPopcountAux (uxW v w) w

theorem hxPopcount_le (v w : Nat) : hxPopcount v w ≤ w := by
  unfold hxPopcount
  have hle : ∀ x n, hxPopcountAux x n ≤ n := by
    intro x n
    induction n generalizing x with
    | zero => simp [hxPopcountAux]
    | succ n ih =>
        unfold hxPopcountAux
        have hb : x % 2 ≤ 1 := by
          have := Nat.mod_lt x (by decide : 0 < 2)
          omega
        have := ih (x / 2)
        omega
  exact hle (uxW v w) w

theorem hxPopcount_zero (w : Nat) : hxPopcount 0 w = 0 := by
  unfold hxPopcount uxW
  rw [Nat.zero_mod]
  have hz : ∀ n, hxPopcountAux 0 n = 0 := by
    intro n
    induction n with
    | zero => simp [hxPopcountAux]
    | succ n ih =>
        unfold hxPopcountAux
        rw [Nat.zero_div, ih]
  exact hz w

theorem hxPopcount_mask (w : Nat) : hxPopcount (maskW w) w = w := by
  unfold hxPopcount
  have hlt : maskW w < 2 ^ w := by
    unfold maskW
    have := Nat.two_pow_pos w
    omega
  unfold uxW
  rw [Nat.mod_eq_of_lt hlt]
  have haux : ∀ n, hxPopcountAux (maskW n) n = n := by
    intro n
    induction n with
    | zero => simp [hxPopcountAux]
    | succ n ih =>
        unfold hxPopcountAux
        have hp : maskW (n + 1) = 1 + 2 * maskW n := by
          unfold maskW
          have hpw : 2 ^ (n + 1) = 2 * 2 ^ n := by
            rw [Nat.pow_succ, Nat.mul_comm]
          have := Nat.two_pow_pos n
          omega
        have hmod : maskW (n + 1) % 2 = 1 := by
          have hp' : maskW (n + 1) = 1 + maskW n * 2 := by
            rw [hp, Nat.mul_comm 2 (maskW n)]
          rw [hp']
          have h := Nat.add_mul_mod_self_right 1 (maskW n) 2
          have h1m : 1 % 2 = 1 := by decide
          rw [h, h1m]
        have hdiv : maskW (n + 1) / 2 = maskW n := by
          rw [hp]
          have h := Nat.add_mul_div_left 1 (maskW n) (by decide : 0 < 2)
          have h1d : 1 / 2 = 0 := by decide
          rw [h, h1d, Nat.zero_add]
        rw [hmod, hdiv, ih]
        omega
  exact haux w

-- ===== Hexagonv vector lane-list ops =====
def hxMaskFlag (x w : Nat) (inv : Bool) : Nat :=
  match inv with
  | true => maskW w ^^^ uxW x w
  | false => uxW x w

def hxVand : List Nat → List Nat → Nat → Bool → Bool → List Nat
  | x :: xs, y :: ys, w, invA, invB =>
      uxW (hxMaskFlag x w invA &&& hxMaskFlag y w invB) w ::
        hxVand xs ys w invA invB
  | _, _, _, _, _ => []

theorem hxVand_length (a b : List Nat) (w : Nat) (invA invB : Bool) :
    (hxVand a b w invA invB).length = Nat.min a.length b.length := by
  induction a generalizing b with
  | nil =>
      cases b <;> simp [hxVand]
  | cons x xs ih =>
      cases b with
      | nil => simp [hxVand]
      | cons y ys =>
          simp only [hxVand, List.length_cons]
          rw [ih ys]
          exact (Nat.succ_min_succ (x := xs.length) (y := ys.length)).symm

theorem hxVand_elem_lt (a b : List Nat) (w : Nat) (invA invB : Bool)
    (x : Nat) (hx : x ∈ hxVand a b w invA invB) : x < 2 ^ w := by
  induction a generalizing b with
  | nil =>
      cases b <;> simp [hxVand] at hx
  | cons x0 xs ih =>
      cases b with
      | nil => simp [hxVand] at hx
      | cons y0 ys =>
          simp only [hxVand, List.mem_cons] at hx
          rcases hx with rfl | htail
          · exact Nat.mod_lt _ (Nat.two_pow_pos w)
          · exact ih ys htail

def hxVsplat (v n w : Nat) : List Nat := List.replicate n (uxW v w)

theorem hxVsplat_spec (v n w : Nat) :
    (hxVsplat v n w).length = n ∧
      ∀ x, x ∈ hxVsplat v n w → x = uxW v w := by
  constructor
  · unfold hxVsplat
    exact List.length_replicate
  · intro x hx
    unfold hxVsplat at hx
    exact List.eq_of_mem_replicate hx

def hxVxor : List Nat → List Nat → Nat → List Nat
  | [], _, _ => []
  | _, [], _ => []
  | x :: xs, y :: ys, w => uxW (uxW x w ^^^ uxW y w) w :: hxVxor xs ys w

theorem hxVxor_self (a : List Nat) (w : Nat) :
    hxVxor a a w = List.replicate a.length 0 := by
  induction a with
  | nil => rfl
  | cons x xs ih =>
      unfold hxVxor
      rw [ih]
      rw [List.length_cons, List.replicate_succ]
      congr 1
      unfold uxW
      rw [Nat.xor_self]
      exact Nat.zero_mod _

-- ===== Hexagonv pair flatten/split =====
def hxPairFlat : List (List Nat) → List Nat
  | [] => []
  | x :: xs => x ++ hxPairFlat xs

def hxSplitPair (flat : List Nat) : List (List Nat) :=
  let h := flat.length / 2
  [flat.take h, flat.drop h]

theorem hxPairSplit_pairFlat (lo hi : List Nat) (hlen : lo.length = hi.length) :
    hxSplitPair (hxPairFlat [lo, hi]) = [lo, hi] := by
  have hflat : hxPairFlat [lo, hi] = lo ++ hi := by
    simp only [hxPairFlat, List.append_nil]
  rw [hflat]
  have hdiv : (lo ++ hi).length / 2 = lo.length := by
    rw [List.length_append, hlen]
    omega
  unfold hxSplitPair
  dsimp only
  rw [hdiv]
  rw [List.take_left, List.drop_left]

-- ===== Hexagonv predicate-list ops =====
def hxQNot : List Bool → List Bool
  | [] => []
  | b :: bs => (!b) :: hxQNot bs

def hxQBinOp (a b : Bool) (op : Nat) (invB : Bool) : Bool :=
  let y := match invB with | true => !b | false => b
  if op = 0 then a && y else if op = 1 then a || y else xor a y

def hxQBin : List Bool → List Bool → Nat → Bool → List Bool
  | a :: as, b :: bs, op, invB =>
      hxQBinOp a b op invB :: hxQBin as bs op invB
  | _, _, _, _ => []

theorem hxQ_laws (a b : List Bool) (op : Nat) (invB : Bool) :
    hxQNot (hxQNot a) = a ∧
      (hxQBin a b op invB).length = Nat.min a.length b.length := by
  constructor
  · induction a with
    | nil => rfl
    | cons x xs ih =>
        simp only [hxQNot]
        rw [ih]
        cases x <;> rfl
  · induction a generalizing b with
    | nil => cases b <;> simp [hxQBin]
    | cons x xs ih =>
        cases b with
        | nil => simp [hxQBin]
        | cons y ys =>
            simp only [hxQBin, List.length_cons]
            rw [ih ys]
            exact (Nat.succ_min_succ (x := xs.length) (y := ys.length)).symm

-- ===== Hexagonv mask_range =====
def hxMaskRange (pos : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => hxMaskRange pos n ||| 2 ^ ((pos + n) % 32)

theorem hxMaskRange_lt (pos n : Nat) : hxMaskRange pos n < 2 ^ 32 := by
  induction n with
  | zero => simp [hxMaskRange]
  | succ n ih =>
      unfold hxMaskRange
      have hr : (pos + n) % 32 < 32 := Nat.mod_lt _ (by decide)
      have hbit : 2 ^ ((pos + n) % 32) < 2 ^ 32 :=
        Nat.pow_lt_pow_right (by decide : 1 < 2) hr
      exact Nat.or_lt_two_pow ih hbit

theorem hxMaskRange_small (pos : Nat) :
    hxMaskRange pos 0 = 0 ∧ hxMaskRange pos 1 = 2 ^ (pos % 32) := by
  constructor
  · rfl
  · simp only [hxMaskRange, Nat.zero_or, Nat.add_zero]

-- ===== archmisc.x byte-memory model =====
def setAtNat : List Nat → Nat → Nat → List Nat
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, n + 1, v => x :: setAtNat xs n v

def memByteAt : List Nat → Nat → Nat
  | [], _ => 0
  | x :: _, 0 => x % 256
  | _ :: xs, n + 1 => memByteAt xs n

def getByte (data : List Nat) (i : Int) : Nat :=
  if i < 0 then 0 else memByteAt data i.toNat

def putByte (data : List Nat) (i : Int) (v : Nat) : List Nat :=
  if i < 0 then data else setAtNat data i.toNat v

theorem getByte_putByte (data : List Nat) (i j : Int) (v : Nat)
    (hi0 : 0 ≤ i) (hil : i.toNat < data.length) :
    getByte (putByte data i v) j =
      (if j = i then v % 256 else getByte data j) ∧
    (putByte data i v).length = data.length := by
  have hineg : ¬ (i < 0) := by omega
  have hputval : putByte data i v = setAtNat data i.toNat v := by
    unfold putByte
    rw [ite_eq_right hineg]
  have hself : ∀ (d : List Nat) (idx : Nat) (val : Nat),
      idx < d.length → memByteAt (setAtNat d idx val) idx = val % 256 := by
    intro d
    induction d with
    | nil =>
        intro idx val hidx
        simp at hidx
    | cons x xs ih =>
        intro idx val hidx
        cases idx with
        | zero =>
            change memByteAt (val :: xs) 0 = val % 256
            rfl
        | succ n =>
            change memByteAt (setAtNat xs n val) n = val % 256
            apply ih
            simp at hidx
            omega
  have hne : ∀ (d : List Nat) (idx jdx : Nat) (val : Nat), idx ≠ jdx →
      memByteAt (setAtNat d idx val) jdx = memByteAt d jdx := by
    intro d
    induction d with
    | nil => intro idx jdx val h; simp [setAtNat, memByteAt]
    | cons x xs ih =>
        intro idx jdx val h
        cases idx with
        | zero =>
            cases jdx with
            | zero => exact absurd rfl h
            | succ m =>
                change memByteAt (setAtNat (x :: xs) 0 val) (m + 1) = memByteAt (x :: xs) (m + 1)
                rw [show setAtNat (x :: xs) 0 val = val :: xs from rfl]
                rfl
        | succ n =>
            cases jdx with
            | zero =>
                change memByteAt (setAtNat (x :: xs) (n + 1) val) 0 = memByteAt (x :: xs) 0
                rw [show setAtNat (x :: xs) (n + 1) val = x :: setAtNat xs n val from rfl]
                rfl
            | succ m =>
                change memByteAt (setAtNat (x :: xs) (n + 1) val) (m + 1) =
                  memByteAt (x :: xs) (m + 1)
                rw [show setAtNat (x :: xs) (n + 1) val = x :: setAtNat xs n val from rfl]
                change memByteAt (setAtNat xs n val) m = memByteAt xs m
                apply ih
                omega
  have hlenSet : ∀ (d : List Nat) (idx : Nat) (val : Nat),
      (setAtNat d idx val).length = d.length := by
    intro d
    induction d with
    | nil => intro idx val; cases idx <;> rfl
    | cons x xs ih =>
        intro idx val
        cases idx with
        | zero => rfl
        | succ n =>
            change (x :: setAtNat xs n val).length = (x :: xs).length
            rw [List.length_cons, List.length_cons, ih]
  constructor
  · rw [hputval]
    by_cases hji : j = i
    · rw [hji]
      rw [ite_eq_left rfl]
      unfold getByte
      rw [ite_eq_right hineg]
      exact hself data i.toNat v hil
    · rw [ite_eq_right hji]
      unfold getByte
      by_cases hj0 : j < 0
      · rw [ite_eq_left hj0]
        rw [ite_eq_left hj0]
      · rw [ite_eq_right hj0]
        rw [ite_eq_right hj0]
        have hnat : i.toNat ≠ j.toNat := by
          intro hto
          apply hji
          have hjnon : 0 ≤ j := by omega
          have hinon : 0 ≤ i := hi0
          have h1 : (j.toNat : Int) = j := Int.toNat_of_nonneg hjnon
          have h2 : (i.toNat : Int) = i := Int.toNat_of_nonneg hinon
          calc j = (j.toNat : Int) := h1.symm
            _ = (i.toNat : Int) := by rw [hto.symm]
            _ = i := h2
        exact hne data i.toNat j.toNat v hnat
  · rw [hputval]
    exact hlenSet data i.toNat v

def memLoad32 (data : List Nat) (off : Int) : Nat :=
  getByte data off
    + getByte data (off + 1) * 2 ^ 8
    + getByte data (off + 2) * 2 ^ 16
    + getByte data (off + 3) * 2 ^ 24

theorem memLoad32_lt (data : List Nat) (off : Int) : memLoad32 data off < 2 ^ 32 := by
  unfold memLoad32
  have hmb : ∀ (d : List Nat) (n : Nat), memByteAt d n < 256 := by
    intro d
    induction d with
    | nil => intro n; simp [memByteAt]
    | cons x xs ih =>
        intro n
        cases n with
        | zero =>
            change x % 256 < 256
            exact Nat.mod_lt x (by decide : 0 < 256)
        | succ n =>
            change memByteAt xs n < 256
            exact ih n
  have hb : ∀ i, getByte data i < 256 := by
    intro i
    unfold getByte
    by_cases h : i < 0
    · rw [ite_eq_left h]; decide
    · rw [ite_eq_right h]; exact hmb data i.toNat
  have h0 := hb off
  have h1 := hb (off + 1)
  have h2 := hb (off + 2)
  have h3 := hb (off + 3)
  omega

def memLoad64 (data : List Nat) (off : Int) : Nat :=
  memLoad32 data off + memLoad32 data (off + 4) * 2 ^ 32

theorem memLoad64_lt (data : List Nat) (off : Int) : memLoad64 data off < 2 ^ 64 := by
  unfold memLoad64
  have h1 := memLoad32_lt data off
  have h2 := memLoad32_lt data (off + 4)
  have h64 : (2 : Nat) ^ 64 = 2 ^ 32 * 2 ^ 32 := by
    rw [show (64 : Nat) = 32 + 32 by decide, Nat.pow_add]
  rw [h64]
  omega

def memStoreBytes (data : List Nat) (off : Int) (val : Nat) : Nat → List Nat
  | 0 => data
  | n + 1 => putByte (memStoreBytes data off val n) (off + n)
      ((val / 2 ^ (8 * n)) % 256)

def memStore32 (data : List Nat) (off : Int) (val : Nat) : List Nat :=
  memStoreBytes data off val 4

theorem memStore32_length (data : List Nat) (off : Int) (val : Nat) :
    (memStore32 data off val).length = data.length := by
  have hset : ∀ (d : List Nat) (idx : Nat) (v : Nat),
      (setAtNat d idx v).length = d.length := by
    intro d
    induction d with
    | nil => intro idx v; cases idx <;> rfl
    | cons x xs ih =>
        intro idx v
        cases idx with
        | zero => rfl
        | succ n =>
            change (x :: setAtNat xs n v).length = (x :: xs).length
            rw [List.length_cons, List.length_cons, ih]
  have hput : ∀ (d : List Nat) (i : Int) (v : Nat),
      (putByte d i v).length = d.length := by
    intro d i v
    unfold putByte
    by_cases h : i < 0
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      exact hset d i.toNat v
  have hbytes : ∀ n, (memStoreBytes data off val n).length = data.length := by
    intro n
    induction n with
    | zero => rfl
    | succ n ih =>
        change (putByte (memStoreBytes data off val n) (off + (n : Int))
          ((val / 2 ^ (8 * n)) % 256)).length = data.length
        rw [hput, ih]
  exact hbytes 4

def bytesVal (v : Nat) : Nat → Nat
  | 0 => 0
  | k + 1 => v % 256 + 256 * bytesVal (v / 256) k

theorem memLoad32_store32 (data : List Nat) (off : Int) (val : Nat)
    (h0 : 0 ≤ off) (h4 : off.toNat + 4 ≤ data.length) :
    memLoad32 (memStore32 data off val) off = val % 2 ^ 32 := by
  have hset : ∀ (d : List Nat) (idx : Nat) (v : Nat),
      (setAtNat d idx v).length = d.length := by
    intro d
    induction d with
    | nil => intro idx v; cases idx <;> rfl
    | cons x xs ih =>
        intro idx v
        cases idx with
        | zero => rfl
        | succ n =>
            change (x :: setAtNat xs n v).length = (x :: xs).length
            rw [List.length_cons, List.length_cons, ih]
  have hput : ∀ (d : List Nat) (i : Int) (v : Nat),
      (putByte d i v).length = d.length := by
    intro d i v
    unfold putByte
    by_cases h : i < 0
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      exact hset d i.toNat v
  have hlen : ∀ n, (memStoreBytes data off val n).length = data.length := by
    intro n
    induction n with
    | zero => rfl
    | succ n ih =>
        change (putByte (memStoreBytes data off val n) (off + (n : Int))
          ((val / 2 ^ (8 * n)) % 256)).length = data.length
        rw [hput, ih]
  have hbytes : ∀ n j, j < n → off.toNat + n ≤ data.length →
      getByte (memStoreBytes data off val n) (off + (j : Int)) =
        (val / 2 ^ (8 * j)) % 256 := by
    intro n
    induction n with
    | zero => intro j hj; omega
    | succ n ih =>
        intro j hj hbound
        change getByte (putByte (memStoreBytes data off val n) (off + (n : Int))
          ((val / 2 ^ (8 * n)) % 256)) (off + (j : Int)) = _
        by_cases hjn : j = n
        · rw [hjn]
          have hge : 0 ≤ off + (n : Int) := by
            have : (0 : Int) ≤ (n : Int) := Int.natCast_nonneg n
            omega
          have hto : (off + (n : Int)).toNat = off.toNat + n := by omega
          have hlt : (off + (n : Int)).toNat < (memStoreBytes data off val n).length := by
            rw [hlen n, hto]; omega
          have hspec := (getByte_putByte (memStoreBytes data off val n) (off + (n : Int))
            (off + (n : Int)) ((val / 2 ^ (8 * n)) % 256) hge hlt).1
          rw [hspec]
          rw [ite_eq_left rfl]
          rw [Nat.mod_mod]
        · have hne : off + (j : Int) ≠ off + (n : Int) := by
            intro heq
            apply hjn
            have h1 : (j : Int) = (n : Int) := by omega
            exact Int.ofNat.inj h1
          have hge : 0 ≤ off + (n : Int) := by
            have : (0 : Int) ≤ (n : Int) := Int.natCast_nonneg n
            omega
          have hto : (off + (n : Int)).toNat = off.toNat + n := by omega
          have hlt : (off + (n : Int)).toNat < (memStoreBytes data off val n).length := by
            rw [hlen n, hto]; omega
          have hspec := (getByte_putByte (memStoreBytes data off val n) (off + (n : Int))
            (off + (j : Int)) ((val / 2 ^ (8 * n)) % 256) hge hlt).1
          rw [hspec]
          rw [ite_eq_right hne]
          apply ih j (by omega) (by omega)
  have hbytes4 := fun j (hj : j < 4) => hbytes 4 j hj (by omega)
  unfold memLoad32 memStore32
  have h0b : getByte (memStoreBytes data off val 4) off =
      (val / 2 ^ (8 * 0)) % 256 := by
    have := hbytes4 0 (by omega)
    have he0 : off + ((0 : Nat) : Int) = off := by omega
    rw [he0] at this
    exact this
  have h1b : getByte (memStoreBytes data off val 4) (off + 1) =
      (val / 2 ^ (8 * 1)) % 256 := by
    simpa using hbytes4 1 (by omega)
  have h2b : getByte (memStoreBytes data off val 4) (off + 2) =
      (val / 2 ^ (8 * 2)) % 256 := by
    simpa using hbytes4 2 (by omega)
  have h3b : getByte (memStoreBytes data off val 4) (off + 3) =
      (val / 2 ^ (8 * 3)) % 256 := by
    simpa using hbytes4 3 (by omega)
  rw [h0b, h1b, h2b, h3b]
  have hp0 : (2 : Nat) ^ (8 * 0) = 1 := by decide
  have hp1 : (2 : Nat) ^ (8 * 1) = 256 := by decide
  have hp2 : (2 : Nat) ^ (8 * 2) = 65536 := by decide
  have hp3 : (2 : Nat) ^ (8 * 3) = 16777216 := by decide
  rw [hp0, hp1, hp2, hp3]
  rw [Nat.div_one]
  have hbytesValEq : ∀ (v k : Nat), bytesVal v k = v % 256 ^ k := by
    intro v k
    induction k generalizing v with
    | zero => rw [bytesVal, Nat.mod_one]
    | succ k ih =>
        unfold bytesVal
        rw [ih (v / 256)]
        have hv : v = v % 256 + 256 * (v / 256) := (Nat.mod_add_div v 256).symm
        have hM : 0 < 256 ^ k := Nat.pow_pos (by decide : 0 < 256)
        have hlt : v % 256 + 256 * (v / 256 % 256 ^ k) < 256 * 256 ^ k := by
          have hmod := Nat.mod_lt (v / 256) hM
          omega
        have hlt2 : v % 256 < 256 * 256 ^ k := by
          have : 0 < 256 * 256 ^ k := Nat.mul_pos (by decide) hM
          omega
        have hEq : v % (256 * 256 ^ k) = v % 256 + 256 * (v / 256 % 256 ^ k) := by
          calc v % (256 * 256 ^ k)
              = (v % 256 + 256 * (v / 256)) % (256 * 256 ^ k) :=
                  congrArg (fun t => t % (256 * 256 ^ k)) hv
            _ = ((v % 256) % (256 * 256 ^ k) + (256 * (v / 256)) % (256 * 256 ^ k)) % (256 * 256 ^ k) :=
                  Nat.add_mod _ _ _
            _ = (v % 256 + 256 * ((v / 256) % 256 ^ k)) % (256 * 256 ^ k) := by
                  have hm := Nat.mul_mod_mul_left 256 (v / 256) (256 ^ k)
                  rw [hm, Nat.mod_eq_of_lt hlt2]
            _ = v % 256 + 256 * ((v / 256) % 256 ^ k) := Nat.mod_eq_of_lt hlt
        have hpow : (256 : Nat) ^ (k + 1) = 256 * 256 ^ k := by
          rw [Nat.pow_succ, Nat.mul_comm]
        rw [hpow]
        exact hEq.symm
  have hexpr : val % 256 + val / 256 % 256 * 256 + val / 65536 % 256 * 65536
      + val / 16777216 % 256 * 16777216 = bytesVal val 4 := by
    have h1 : val / 65536 = (val / 256) / 256 := by
      rw [Nat.div_div_eq_div_mul]
    have h2 : val / 16777216 = ((val / 256) / 256) / 256 := by
      rw [Nat.div_div_eq_div_mul, Nat.div_div_eq_div_mul]
    simp only [bytesVal]
    rw [h1, h2]
    omega
  rw [hexpr]
  rw [hbytesValEq val 4]

def wait64Model (m : List Nat) (off : Int) (expected timeout : Nat)
    (wait32 : List Nat → Int → Nat → Nat → Nat) : Nat :=
  if memLoad64 m off ≠ expected then 1
  else wait32 m off (memLoad32 m off) timeout

theorem wait64_spec (m : List Nat) (off : Int) (expected timeout : Nat)
    (wait32 : List Nat → Int → Nat → Nat → Nat) :
    (memLoad64 m off ≠ expected → wait64Model m off expected timeout wait32 = 1) ∧
      (memLoad64 m off = expected →
        wait64Model m off expected timeout wait32 =
          wait32 m off (memLoad32 m off) timeout) := by
  constructor
  · intro h
    unfold wait64Model
    rw [ite_eq_left h]
  · intro h
    unfold wait64Model
    have hne : ¬ (memLoad64 m off ≠ expected) := by intro hh; exact hh h
    rw [ite_eq_right hne]

def notifyModel (count : Int) (parked : Nat) : Nat :=
  if count ≤ 0 then 0
  else
    let c := count.toNat
    if parked ≤ c then parked else c

theorem notify_spec (count : Int) (parked : Nat) :
    (count ≤ 0 → notifyModel count parked = 0) ∧
      notifyModel count parked ≤ parked ∧
      (0 < count → notifyModel count parked ≤ count.toNat) ∧
      (parked = 0 → notifyModel count parked = 0) := by
  constructor
  · intro h
    unfold notifyModel
    rw [ite_eq_left h]
  constructor
  · unfold notifyModel
    by_cases h : count ≤ 0
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; dsimp only
      by_cases hp : parked ≤ count.toNat
      · rw [ite_eq_left hp]; omega
      · rw [ite_eq_right hp]; omega
  constructor
  · intro hpos
    unfold notifyModel
    have hnle : ¬ (count ≤ 0) := by omega
    rw [ite_eq_right hnle]; dsimp only
    by_cases hp : parked ≤ count.toNat
    · rw [ite_eq_left hp]; exact hp
    · rw [ite_eq_right hp]; omega
  · intro hp0
    unfold notifyModel
    by_cases h : count ≤ 0
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]; dsimp only
      rw [hp0]
      have hle : 0 ≤ count.toNat := Nat.zero_le _
      rw [ite_eq_left hle]

-- ===== loongarch32.x: remaining ILP32 wrapper delegation =====
def la32Brk (f : Nat → Unit) (code : Nat) : Unit := f code
def la32Dbar (f : Nat → Unit) (hint : Nat) : Unit := f hint
def la32Ibar (f : Nat → Unit) (hint : Nat) : Unit := f hint
def la32IocsrrdB (f : Nat → Nat) (addr : Nat) : Nat := f addr
def la32IocsrrdH (f : Nat → Nat) (addr : Nat) : Nat := f addr
def la32IocsrrdW (f : Nat → Nat) (addr : Nat) : Nat := f addr
def la32IocsrwrH (f : Nat → Nat → Unit) (addr val : Nat) : Unit := f val addr
def la32IocsrwrW (f : Nat → Nat → Unit) (addr val : Nat) : Unit := f val addr

theorem la32_brk_barrier_delegate (fb fd fi : Nat → Unit) (code h1 h2 : Nat) :
    la32Brk fb code = fb code ∧
      la32Dbar fd h1 = fd h1 ∧ la32Ibar fi h2 = fi h2 := ⟨rfl, rfl, rfl⟩

theorem la32_iocsrrd_delegate (f : Nat → Nat) (addr : Nat) :
    la32IocsrrdB f addr = f addr ∧
      la32IocsrrdH f addr = f addr ∧ la32IocsrrdW f addr = f addr :=
  ⟨rfl, rfl, rfl⟩

theorem la32_iocsrwr_hw_order (f : Nat → Nat → Unit) (addr val : Nat) :
    la32IocsrwrH f addr val = f val addr ∧
      la32IocsrwrW f addr val = f val addr := ⟨rfl, rfl⟩

-- ===== mips.x / mips64.x: optional break trap code is ignored =====
def mipsBreak (_code : Nat) : Except String Unit := .error "mips: break"
def mips64Break (_code : Nat) : Except String Unit := .error "mips64: break"

theorem mipsBreak_code_irrelevant (code : Nat) :
    mipsBreak code = mipsBreak 0 := rfl

theorem mips64Break_code_irrelevant (code : Nat) :
    mips64Break code = mips64Break 0 := rfl


end XDesign.Stdlib.ArchMoreB
