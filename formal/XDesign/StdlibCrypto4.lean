/-
  XDesign.Stdlib.Crypto4
  -----------------------
  Lean 4 models and machine-checked contracts for the pure logic of

    stdlib/ext/crypto/mlkem.x
    stdlib/ext/crypto/mlkemtest.x

  Scope: ML-KEM (FIPS 203) constants, zeta/gamma tables and bit reversal,
  modular arithmetic, polynomial operations, forward/inverse NTT butterfly
  schedules, compress/decompress, coefficient encode/decode, sampling and
  parsing helpers, key/ciphertext validation, and the deterministic
  encapsulation wrapper.  Hash/XOF primitives (SHA3/SHAKE, randomness) are
  treated as abstract byte generators with explicit length contracts; see
  `formal/ProofLedgerCrypto4.md` for the correspondence table and gaps.

  Conventions
  * Bytes are `List Nat` with the `BytesOk` predicate (all entries < 256).
  * Arithmetic is on `Nat`; source domains are nonnegative (coefficients
    reduced modulo Q, byte values masked to 8 bits).  Out-of-range index
    behaviour is modelled explicitly where the source checks bounds.
  * Only Lean core (`Init`) is imported. No Mathlib and no custom axioms;
    every proof is an ordinary kernel-checked Lean term.
-/
import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 800000

namespace XDesign.Stdlib.Crypto4

/-! ## 0. Shared list, index and byte helpers -/

abbrev Bytes := List Nat

def BytesOk (bs : Bytes) : Prop := ∀ b ∈ bs, b < 256

theorem BytesOk_nil : BytesOk [] := by
  intro b hb; cases hb

theorem BytesOk_cons {b : Nat} {bs : Bytes} (hb : b < 256) (h : BytesOk bs) :
    BytesOk (b :: bs) := by
  intro x hx
  simp only [List.mem_cons] at hx
  rcases hx with rfl | hx
  · exact hb
  · exact h x hx

theorem BytesOk_append {a b : Bytes} (ha : BytesOk a) (hb : BytesOk b) :
    BytesOk (a ++ b) := by
  intro x hx
  simp only [List.mem_append] at hx
  rcases hx with h | h
  · exact ha x h
  · exact hb x h

theorem BytesOk_take {n : Nat} {bs : Bytes} (h : BytesOk bs) :
    BytesOk (bs.take n) := by
  intro x hx
  exact h x (List.mem_of_mem_take hx)

theorem BytesOk_drop {n : Nat} {bs : Bytes} (h : BytesOk bs) :
    BytesOk (bs.drop n) := by
  intro x hx
  exact h x (List.mem_of_mem_drop hx)

theorem BytesOk_range (n : Nat) (hn : n ≤ 256) : BytesOk (List.range n) := by
  intro x hx
  have hx' : x < n := List.mem_range.mp hx
  omega

/-- Defaulted list lookup mirroring X indexed access with a fallback. -/
def getD : List Nat → Nat → Nat → Nat
  | [], _, d => d
  | x :: _, 0, _ => x
  | _ :: xs, i + 1, d => getD xs i d

theorem getD_nil (i d : Nat) : getD [] i d = d := rfl

theorem getD_zero (x : Nat) (xs : List Nat) (d : Nat) :
    getD (x :: xs) 0 d = x := rfl

theorem getD_succ (x : Nat) (xs : List Nat) (i d : Nat) :
    getD (x :: xs) (i + 1) d = getD xs i d := rfl

theorem getD_oob (xs : List Nat) (i d : Nat) (h : xs.length ≤ i) :
    getD xs i d = d := by
  induction xs generalizing i with
  | nil => rfl
  | cons x xs ih =>
      cases i with
      | zero => simp at h
      | succ i => simp only [getD_succ]; apply ih; simp at h; omega

theorem getD_head (xs : List Nat) (d : Nat) (h : 0 < xs.length) :
    getD xs 0 d = xs.headD d := by
  cases xs with
  | nil => simp at h
  | cons x xs => rfl

theorem getD_nthLe (xs : List Nat) (i d : Nat) (h : i < xs.length) :
    getD xs i d = xs[i]'(h) := by
  induction xs generalizing i with
  | nil => simp at h
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp only [getD_succ]
          have hi : i < xs.length := by simp at h; omega
          exact ih i hi

theorem getD_in_list (xs : List Nat) (i d : Nat) (hd : d < 256)
    (hx : ∀ x ∈ xs, x < 256) : getD xs i d < 256 := by
  induction xs generalizing i with
  | nil => exact hd
  | cons x xs ih =>
      cases i with
      | zero => exact hx x (by simp)
      | succ i => exact ih i (fun y hy => hx y (by simp [hy]))

theorem getD_lt_of_all (xs : List Nat) (i d q : Nat) (hd : d < q)
    (hx : ∀ x ∈ xs, x < q) : getD xs i d < q := by
  induction xs generalizing i with
  | nil => exact hd
  | cons x xs ih =>
      cases i with
      | zero => exact hx x (by simp)
      | succ i => exact ih i (fun y hy => hx y (by simp [hy]))

/-- Bounded point update; out-of-range updates leave the list unchanged. -/
def setAt : List Nat → Nat → Nat → List Nat
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: setAt xs i v

theorem setAt_length (xs : List Nat) (i v : Nat) :
    (setAt xs i v).length = xs.length := by
  induction xs generalizing i with
  | nil => cases i <;> rfl
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i => simp only [setAt, List.length_cons, ih]

theorem setAt_getD_self (xs : List Nat) (i v d : Nat) (h : i < xs.length) :
    getD (setAt xs i v) i d = v := by
  induction xs generalizing i with
  | nil => simp at h
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp only [setAt, getD_succ]
          have hi : i < xs.length := by simp at h; omega
          exact ih i hi

theorem setAt_getD_ne (xs : List Nat) (i j v d : Nat) (hij : j ≠ i) :
    getD (setAt xs i v) j d = getD xs j d := by
  induction xs generalizing i j with
  | nil => cases i <;> cases j <;> simp [setAt, getD]
  | cons x xs ih =>
      cases i with
      | zero =>
          cases j with
          | zero => exact absurd rfl hij
          | succ j => rfl
      | succ i =>
          cases j with
          | zero => rfl
          | succ j =>
              simp only [setAt, getD_succ]
              apply ih
              intro h
              apply hij
              rw [h]

theorem setAt_bound (xs : List Nat) (i v q : Nat) (hv : v < q)
    (hb : ∀ x ∈ xs, x < q) : ∀ x ∈ setAt xs i v, x < q := by
  induction xs generalizing i with
  | nil => intro x hm; cases hm
  | cons y ys ih =>
      cases i with
      | zero =>
          intro x hm
          simp only [setAt, List.mem_cons] at hm
          rcases hm with rfl | hm
          · exact hv
          · exact hb x (by simp [hm])
      | succ i =>
          intro x hm
          simp only [setAt, List.mem_cons] at hm
          rcases hm with hxy | hm
          · rw [hxy]; exact hb y (by simp)
          · exact ih i (fun z hz => hb z (by simp [hz])) x hm

/-- Membership in `List.all` bridges (for any element type). -/
theorem mem_of_all_true {α : Type} {f : α → Bool} {xs : List α}
    (h : xs.all f = true) {x : α} (hx : x ∈ xs) : f x = true :=
  (List.all_eq_true.mp h) x hx

theorem all_true_of_forall {α : Type} {f : α → Bool} {xs : List α}
    (h : ∀ x ∈ xs, f x = true) : xs.all f = true := by
  induction xs with
  | nil => rfl
  | cons y ys ih =>
      simp only [List.all_cons, Bool.and_eq_true]
      exact ⟨h y (by simp), ih (fun x hx => h x (by simp [hx]))⟩

/-! ## 1. ML-KEM constants -/

def MLKEM_Q : Nat := 3329
def MLKEM_N : Nat := 256
def MLKEM_SHARED_KEY_SIZE : Nat := 32
def MLKEM_SEED_SIZE : Nat := 64

def ciphertextSize768 : Nat := 1088
def encapsulationKeySize768 : Nat := 1184
def ciphertextSize1024 : Nat := 1568
def encapsulationKeySize1024 : Nat := 1568

theorem MLKEM_Q_eq : MLKEM_Q = 3329 := rfl
theorem MLKEM_N_eq : MLKEM_N = 256 := rfl
theorem MLKEM_Q_pos : 0 < MLKEM_Q := by decide
theorem MLKEM_N_pos : 0 < MLKEM_N := by decide
theorem shared_key_size_eq : MLKEM_SHARED_KEY_SIZE = 32 := rfl
theorem seed_size_eq : MLKEM_SEED_SIZE = 64 := rfl

theorem ciphertextSize768_eq : ciphertextSize768 = 1088 := rfl
theorem encapsulationKeySize768_eq : encapsulationKeySize768 = 1184 := rfl
theorem ciphertextSize1024_eq : ciphertextSize1024 = 1568 := rfl
theorem encapsulationKeySize1024_eq : encapsulationKeySize1024 = 1568 := rfl

/-- Public-key byte size for dimension `k`: `32*(384*k) + 32 = 384*k + 32`. -/
def ekSizeK (k : Nat) : Nat := k * 384 + 32

theorem ekSizeK_3 : ekSizeK 3 = 1184 := by decide
theorem ekSizeK_4 : ekSizeK 4 = 1568 := by decide
theorem ekSizeK_eq : ∀ k, ekSizeK k = 384 * k + 32 := by
  intro k; unfold ekSizeK; omega

/-- Compression parameter `du` selected by dimension `k`. -/
def duFor (k : Nat) : Nat := if k = 4 then 11 else 10
def dvFor (k : Nat) : Nat := if k = 4 then 5 else 4

/-- Ciphertext size as checked by `mlkem_decaps_state`, mirrored literally. -/
def decapsCtSize (k : Nat) : Nat :=
  let ctSize := k * 32 * 10 + 128
  if k = 4 then 4 * 32 * 11 + 160 else ctSize

/-- General K-PKE ciphertext size formula `k*32*du + 32*dv`. -/
def kpkeCtSize (k : Nat) : Nat := k * (32 * duFor k) + 32 * dvFor k

theorem duFor_3 : duFor 3 = 10 := by decide
theorem dvFor_3 : dvFor 3 = 4 := by decide
theorem duFor_4 : duFor 4 = 11 := by decide
theorem dvFor_4 : dvFor 4 = 5 := by decide

theorem decapsCtSize_3 : decapsCtSize 3 = ciphertextSize768 := by decide
theorem decapsCtSize_4 : decapsCtSize 4 = ciphertextSize1024 := by decide
theorem kpkeCtSize_3 : kpkeCtSize 3 = 1088 := by decide
theorem kpkeCtSize_4 : kpkeCtSize 4 = 1568 := by decide
theorem decapsCtSize_eq_kpke_3 : decapsCtSize 3 = kpkeCtSize 3 := by decide
theorem decapsCtSize_eq_kpke_4 : decapsCtSize 4 = kpkeCtSize 4 := by decide

/-- Default `du`/`dv` pair used by `mlkem_kpke_decrypt`. -/
def kpkeDecryptDU (k : Nat) : Nat := duFor k
def kpkeDecryptDV (k : Nat) : Nat := dvFor k

theorem kpkeDecryptDU_eq_duFor (k : Nat) : kpkeDecryptDU k = duFor k := rfl
theorem kpkeDecryptDV_eq_dvFor (k : Nat) : kpkeDecryptDV k = dvFor k := rfl

/-- `poly_size = 32 * du`; ciphertext length checked by `mlkem_kpke_decrypt`. -/
def kpkeDecryptCtSize (k : Nat) : Nat :=
  k * (32 * kpkeDecryptDU k) + 32 * kpkeDecryptDV k

theorem kpkeDecryptCtSize_3 : kpkeDecryptCtSize 3 = 1088 := by decide
theorem kpkeDecryptCtSize_4 : kpkeDecryptCtSize 4 = 1568 := by decide
theorem kpkeDecryptCtSize_eq_kpke (k : Nat) : kpkeDecryptCtSize k = kpkeCtSize k := rfl

/-! ## 2. Bit reversal and the zeta/gamma tables -/

/-- Reversal of the low seven bits of `x`, written as the source formula's
    bit extraction (FIPS 203 `BitRev7`). -/
def bitRev7 (x : Nat) : Nat :=
  ((x >>> 0) &&& 1) <<< 6 |||
  ((x >>> 1) &&& 1) <<< 5 |||
  ((x >>> 2) &&& 1) <<< 4 |||
  ((x >>> 3) &&& 1) <<< 3 |||
  ((x >>> 4) &&& 1) <<< 2 |||
  ((x >>> 5) &&& 1) <<< 1 |||
  ((x >>> 6) &&& 1)

theorem bitRev7_zero : bitRev7 0 = 0 := by decide
theorem bitRev7_one : bitRev7 1 = 64 := by decide
theorem bitRev7_64 : bitRev7 64 = 1 := by decide
theorem bitRev7_127 : bitRev7 127 = 127 := by decide

/-- Finite domain check for 7-bit reversal: bounds and involution. -/
theorem bitRev7_table_ok :
    (List.range 128).all (fun x =>
      decide (bitRev7 x < 128) && decide (bitRev7 (bitRev7 x) = x)) = true := by
  decide

theorem bitRev7_lt {x : Nat} (hx : x < 128) : bitRev7 x < 128 := by
  have h := bitRev7_table_ok
  rw [List.all_eq_true] at h
  have hxmem : x ∈ List.range 128 := List.mem_range.mpr hx
  have hstep := h x hxmem
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hstep
  exact hstep.1

theorem bitRev7_involutive {x : Nat} (hx : x < 128) :
    bitRev7 (bitRev7 x) = x := by
  have h := bitRev7_table_ok
  rw [List.all_eq_true] at h
  have hxmem : x ∈ List.range 128 := List.mem_range.mpr hx
  have hstep := h x hxmem
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hstep
  exact hstep.2

theorem bitRev7_inj {a b : Nat} (ha : a < 128) (hb : b < 128)
    (h : bitRev7 a = bitRev7 b) : a = b := by
  have := congrArg bitRev7 h
  rw [bitRev7_involutive ha, bitRev7_involutive hb] at this
  exact this

/-- Fast modular exponentiation used to state the FIPS 203 root formulas. -/
def modPow (b e m : Nat) : Nat :=
  match e with
  | 0 => 1 % m
  | e + 1 => (modPow b e m * b) % m

theorem modPow_spec (b e m : Nat) : modPow b e m = b ^ e % m := by
  induction e with
  | zero => simp [modPow]
  | succ e ih =>
      show (modPow b e m * b) % m = b ^ (e + 1) % m
      rw [ih, Nat.pow_succ]
      rw [Nat.mul_mod (b ^ e % m) b m, Nat.mul_mod (b ^ e) b m]
      simp

/-- Source `MLKEM_ZETAS` table (128 entries). -/
def zetas : List Nat :=
  [1, 1729, 2580, 3289, 2642, 630, 1897, 848, 1062, 1919, 193, 797, 2786, 3260, 569, 1746, 296, 2447, 1339, 1476, 3046, 56, 2240, 1333, 1426, 2094, 535, 2882, 2393, 2879, 1974, 821, 289, 331, 3253, 1756, 1197, 2304, 2277, 2055, 650, 1977, 2513, 632, 2865, 33, 1320, 1915, 2319, 1435, 807, 452, 1438, 2868, 1534, 2402, 2647, 2617, 1481, 648, 2474, 3110, 1227, 910, 17, 2761, 583, 2649, 1637, 723, 2288, 1100, 1409, 2662, 3281, 233, 756, 2156, 3015, 3050, 1703, 1651, 2789, 1789, 1847, 952, 1461, 2687, 939, 2308, 2437, 2388, 733, 2337, 268, 641, 1584, 2298, 2037, 3220, 375, 2549, 2090, 1645, 1063, 319, 2773, 757, 2099, 561, 2466, 2594, 2804, 1092, 403, 1026, 1143, 2150, 2775, 886, 1722, 1212, 1874, 1029, 2110, 2935, 885, 2154]

/-- Source `MLKEM_GAMMAS` table (128 entries). -/
def gammas : List Nat :=
  [17, 3312, 2761, 568, 583, 2746, 2649, 680, 1637, 1692, 723, 2606, 2288, 1041, 1100, 2229, 1409, 1920, 2662, 667, 3281, 48, 233, 3096, 756, 2573, 2156, 1173, 3015, 314, 3050, 279, 1703, 1626, 1651, 1678, 2789, 540, 1789, 1540, 1847, 1482, 952, 2377, 1461, 1868, 2687, 642, 939, 2390, 2308, 1021, 2437, 892, 2388, 941, 733, 2596, 2337, 992, 268, 3061, 641, 2688, 1584, 1745, 2298, 1031, 2037, 1292, 3220, 109, 375, 2954, 2549, 780, 2090, 1239, 1645, 1684, 1063, 2266, 319, 3010, 2773, 556, 757, 2572, 2099, 1230, 561, 2768, 2466, 863, 2594, 735, 2804, 525, 1092, 2237, 403, 2926, 1026, 2303, 1143, 2186, 2150, 1179, 2775, 554, 886, 2443, 1722, 1607, 1212, 2117, 1874, 1455, 1029, 2300, 2110, 1219, 2935, 394, 885, 2444, 2154, 1175]

theorem zetas_length : zetas.length = 128 := by decide
theorem gammas_length : gammas.length = 128 := by decide

theorem zetas_all_lt : zetas.all (fun x => decide (x < MLKEM_Q)) = true := by
  decide
theorem gammas_all_lt : gammas.all (fun x => decide (x < MLKEM_Q)) = true := by
  decide

theorem zetas_mem_lt {x : Nat} (hx : x ∈ zetas) : x < MLKEM_Q := by
  have h := zetas_all_lt
  rw [List.all_eq_true] at h
  have := h x hx
  simpa using this

theorem gammas_mem_lt {x : Nat} (hx : x ∈ gammas) : x < MLKEM_Q := by
  have h := gammas_all_lt
  rw [List.all_eq_true] at h
  have := h x hx
  simpa using this

theorem zetas_nonzero_all : zetas.all (fun x => decide (0 < x)) = true := by
  decide

theorem zetas_mem_pos {x : Nat} (hx : x ∈ zetas) : 0 < x := by
  have h := zetas_nonzero_all
  rw [List.all_eq_true] at h
  have := h x hx
  simpa using this

/-- Every zeta is the FIPS 203 root power `17^(BitRev7 i) mod 3329`. -/
theorem zetas_formula :
    zetas = (List.range 128).map (fun i => modPow 17 (bitRev7 i) 3329) := by
  decide

/-- Every gamma is `17^(2*BitRev7 i + 1) mod 3329`. -/
theorem gammas_formula :
    gammas = (List.range 128).map (fun i => modPow 17 (2 * bitRev7 i + 1) 3329) := by
  decide

/-- Gamma table relation used by `mlkem_ntt_mul`: gamma at pair `i` is
    `zetas[64 + i/2]` with alternating sign for odd `i`. -/
theorem gammas_eq_zeta_sign :
    gammas = (List.range 128).map (fun i =>
      if i % 2 = 0 then getD zetas (64 + i / 2) 0
      else MLKEM_Q - getD zetas (64 + i / 2) 0) := by
  decide

theorem zetas_kth_lt (k : Nat) (hk : k < 128) : getD zetas k 0 < MLKEM_Q := by
  rw [getD_nthLe zetas k 0 (by rw [zetas_length]; exact hk)]
  exact zetas_mem_lt (List.getElem_mem _)

theorem zetas_kth_pos (k : Nat) (hk : k < 128) : 0 < getD zetas k 0 := by
  rw [getD_nthLe zetas k 0 (by rw [zetas_length]; exact hk)]
  exact zetas_mem_pos (List.getElem_mem _)

theorem gammas_kth_lt (k : Nat) (hk : k < 128) : getD gammas k 0 < MLKEM_Q := by
  rw [getD_nthLe gammas k 0 (by rw [gammas_length]; exact hk)]
  exact gammas_mem_lt (List.getElem_mem _)

/-- Root and normalization arithmetic identities checked by the kernel. -/
theorem root_order_256 : (17 ^ 256) % 3329 = 1 := by decide
theorem root_order_128 : (17 ^ 128) % 3329 = 3328 := by decide
theorem inv_128_scalar : (3303 * 128) % 3329 = 1 := by decide
theorem inv_128_scalar_alt : (128 * 3303) % 3329 = 1 := by decide
theorem root_nonzero : (17 % 3329) ≠ 0 := by decide


/-! ## 3. Modular arithmetic and polynomial operations -/

/-- `mlkem_mod_add`: one conditional subtraction of Q. -/
def modAdd (a b : Nat) : Nat :=
  if a + b ≥ MLKEM_Q then a + b - MLKEM_Q else a + b

/-- `mlkem_mod_sub`: conditional addition of Q on borrow. -/
def modSub (a b : Nat) : Nat :=
  if a < b then a + MLKEM_Q - b else a - b

/-- `mlkem_mod_mul`: remainder modulo Q. -/
def modMul (a b : Nat) : Nat := (a * b) % MLKEM_Q

theorem modAdd_lt {a b : Nat} (ha : a < MLKEM_Q) (hb : b < MLKEM_Q) :
    modAdd a b < MLKEM_Q := by
  unfold modAdd; split <;> omega

theorem modSub_lt {a b : Nat} (ha : a < MLKEM_Q) (hb : b < MLKEM_Q) :
    modSub a b < MLKEM_Q := by
  unfold modSub; split <;> omega

theorem modMul_lt (a b : Nat) : modMul a b < MLKEM_Q := by
  unfold modMul
  exact Nat.mod_lt _ MLKEM_Q_pos

theorem modAdd_eq_mod {a b : Nat} (ha : a < MLKEM_Q) (hb : b < MLKEM_Q) :
    modAdd a b = (a + b) % MLKEM_Q := by
  unfold modAdd
  by_cases h : a + b ≥ MLKEM_Q
  · rw [if_pos h]
    have hmod : (a + b) % MLKEM_Q = (a + b - MLKEM_Q) % MLKEM_Q := by
      have hsub : a + b - MLKEM_Q + MLKEM_Q = a + b := Nat.sub_add_cancel h
      calc (a + b) % MLKEM_Q = (a + b - MLKEM_Q + MLKEM_Q) % MLKEM_Q := by rw [hsub]
        _ = (a + b - MLKEM_Q) % MLKEM_Q := Nat.add_mod_right _ _
    rw [hmod, Nat.mod_eq_of_lt (by omega)]
  · rw [if_neg h, Nat.mod_eq_of_lt (by omega)]

theorem modSub_eq_mod {a b : Nat} (ha : a < MLKEM_Q) (hb : b < MLKEM_Q) :
    modSub a b = (a + MLKEM_Q - b) % MLKEM_Q := by
  unfold modSub
  by_cases h : a < b
  · rw [if_pos h, Nat.mod_eq_of_lt (by omega)]
  · rw [if_neg h]
    have hmod : (a + MLKEM_Q - b) % MLKEM_Q = (a - b) % MLKEM_Q := by
      have hsum : a + MLKEM_Q - b = (a - b) + MLKEM_Q := by omega
      rw [hsum, Nat.add_mod_right]
    rw [hmod, Nat.mod_eq_of_lt (by omega)]

theorem modMul_eq_mod (a b : Nat) : modMul a b = (a * b) % MLKEM_Q := rfl

theorem modAdd_comm (a b : Nat) : modAdd a b = modAdd b a := by
  unfold modAdd
  rw [Nat.add_comm a b]

theorem modAdd_zero_left {a : Nat} (ha : a < MLKEM_Q) : modAdd 0 a = a := by
  unfold modAdd; split <;> omega

theorem modAdd_zero_right {a : Nat} (ha : a < MLKEM_Q) : modAdd a 0 = a := by
  rw [modAdd_comm]; exact modAdd_zero_left ha

theorem modSub_self {a : Nat} (ha : a < MLKEM_Q) : modSub a a = 0 := by
  unfold modSub; split <;> omega

theorem modSub_zero {a : Nat} (ha : a < MLKEM_Q) : modSub a 0 = a := by
  unfold modSub; split <;> omega

theorem modAdd_sub_add {a b : Nat} (ha : a < MLKEM_Q) (hb : b < MLKEM_Q) :
    modAdd (modSub a b) b = a := by
  rw [modAdd_eq_mod (modSub_lt ha hb) hb]
  unfold modSub
  by_cases h : a < b
  · rw [if_pos h]
    rw [show a + MLKEM_Q - b + b = a + MLKEM_Q by omega]
    rw [Nat.add_mod_right, Nat.mod_eq_of_lt ha]
  · rw [if_neg h]
    rw [show a - b + b = a by omega, Nat.mod_eq_of_lt ha]

theorem modSub_add_sub {a b : Nat} (ha : a < MLKEM_Q) (hb : b < MLKEM_Q) :
    modSub (modAdd a b) b = a := by
  unfold modSub
  by_cases h1 : a + b ≥ MLKEM_Q
  · have hmod : modAdd a b = a + b - MLKEM_Q := by
      unfold modAdd; rw [if_pos h1]
    rw [hmod]
    have hlt : a + b - MLKEM_Q < b := by omega
    rw [if_pos hlt]
    omega
  · have hmod : modAdd a b = a + b := by
      unfold modAdd; rw [if_neg h1]
    rw [hmod]
    have hnlt : ¬ (a + b < b) := by omega
    rw [if_neg hnlt]
    omega

theorem modAdd_assoc {a b c : Nat} (ha : a < MLKEM_Q) (hb : b < MLKEM_Q)
    (hc : c < MLKEM_Q) :
    modAdd (modAdd a b) c = modAdd a (modAdd b c) := by
  have hab := modAdd_lt ha hb
  have hbc := modAdd_lt hb hc
  rw [modAdd_eq_mod hab hc, modAdd_eq_mod ha hbc]
  rw [modAdd_eq_mod ha hb, modAdd_eq_mod hb hc]
  rw [Nat.mod_add_mod (a + b) MLKEM_Q c]
  rw [Nat.add_mod_mod a (b + c) MLKEM_Q]
  rw [Nat.add_assoc]

theorem modMul_comm (a b : Nat) : modMul a b = modMul b a := by
  unfold modMul
  rw [Nat.mul_comm]

theorem modMul_zero_left (b : Nat) : modMul 0 b = 0 := by
  unfold modMul; simp

theorem modMul_zero_right (a : Nat) : modMul a 0 = 0 := by
  unfold modMul; simp

theorem modMul_one_left {a : Nat} (ha : a < MLKEM_Q) : modMul 1 a = a := by
  unfold modMul; rw [Nat.one_mul, Nat.mod_eq_of_lt ha]

theorem modMul_one_right {a : Nat} (ha : a < MLKEM_Q) : modMul a 1 = a := by
  rw [modMul_comm]; exact modMul_one_left ha

theorem modMul_assoc (a b c : Nat) :
    modMul (modMul a b) c = modMul a (modMul b c) := by
  unfold modMul
  have hleft : (a * b % MLKEM_Q) * c % MLKEM_Q = (a * b * c) % MLKEM_Q := by
    rw [Nat.mul_mod (a * b % MLKEM_Q) c MLKEM_Q]
    simp only [Nat.mod_mod]
    rw [← Nat.mul_mod (a * b) c MLKEM_Q]
  have hright : a * (b * c % MLKEM_Q) % MLKEM_Q = (a * b * c) % MLKEM_Q := by
    rw [Nat.mul_mod_mod]
    rw [Nat.mul_assoc]
  rw [hleft, hright]

theorem modMul_add_distrib {a b c : Nat} (hb : b < MLKEM_Q) (hc : c < MLKEM_Q) :
    modMul a (modAdd b c) = modAdd (modMul a b) (modMul a c) := by
  rw [modAdd_eq_mod hb hc, modAdd_eq_mod (modMul_lt a b) (modMul_lt a c)]
  unfold modMul
  rw [Nat.mul_mod_mod]
  rw [Nat.mod_add_mod (a * b) MLKEM_Q (a * c % MLKEM_Q)]
  rw [Nat.add_mod_mod (a * b) (a * c) MLKEM_Q]
  rw [Nat.mul_add]

/-- Fixed-length zero polynomial. -/
def zeroPoly : List Nat := List.replicate MLKEM_N 0

theorem zeroPoly_length : zeroPoly.length = MLKEM_N := by decide

theorem zeroPoly_map_eq : zeroPoly = List.replicate 256 0 := rfl

theorem zeroPoly_bound : ∀ x ∈ zeroPoly, x < MLKEM_Q := by
  intro x hx
  unfold zeroPoly at hx
  have hx0 : x = 0 := List.eq_of_mem_replicate hx
  rw [hx0]
  exact MLKEM_Q_pos

theorem zeroPoly_zero : ∀ x ∈ zeroPoly, x = 0 := by
  intro x hx
  unfold zeroPoly at hx
  exact List.eq_of_mem_replicate hx

/-- `mlkem_copy_poly` copies the 256 entries; on fixed-length polynomials this
    is the identity function. -/
def copyPoly (p : List Nat) : List Nat := p

/-- Generic pointwise zip used for polynomial addition/subtraction. -/
def polyZip (f : Nat → Nat → Nat) : List Nat → List Nat → List Nat
  | a :: as, b :: bs => f a b :: polyZip f as bs
  | _, _ => []

def polyAdd (a b : List Nat) : List Nat := polyZip modAdd a b
def polySub (a b : List Nat) : List Nat := polyZip modSub a b

theorem polyZip_length_eq (f : Nat → Nat → Nat) :
    ∀ {xs ys : List Nat}, xs.length = ys.length →
      (polyZip f xs ys).length = xs.length := by
  intro xs
  induction xs with
  | nil => intro ys h; cases ys <;> simp [polyZip] at h ⊢
  | cons a as ih =>
      intro ys h
      cases ys with
      | nil => simp at h
      | cons b bs =>
          simp only [polyZip, List.length_cons]
          have h' : as.length = bs.length := by simp at h; omega
          rw [ih h']

theorem polyZip_bound (f : Nat → Nat → Nat)
    (hf : ∀ a b, a < MLKEM_Q → b < MLKEM_Q → f a b < MLKEM_Q) :
    ∀ (xs ys : List Nat), (∀ a ∈ xs, a < MLKEM_Q) → (∀ b ∈ ys, b < MLKEM_Q) →
      ∀ z ∈ polyZip f xs ys, z < MLKEM_Q := by
  intro xs
  induction xs with
  | nil => intro ys _ _ z hz; cases hz
  | cons a as ih =>
      intro ys ha hb z hz
      cases ys with
      | nil => cases hz
      | cons b bs =>
          simp only [polyZip, List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hf a b (ha a (by simp)) (hb b (by simp))
          · exact ih bs (fun x hx => ha x (by simp [hx]))
              (fun x hx => hb x (by simp [hx])) z hz

theorem polyZip_comm (f : Nat → Nat → Nat) (hf : ∀ a b, f a b = f b a) :
    ∀ (xs ys : List Nat), polyZip f xs ys = polyZip f ys xs := by
  intro xs
  induction xs with
  | nil => intro ys; cases ys <;> rfl
  | cons a as ih =>
      intro ys
      cases ys with
      | nil => rfl
      | cons b bs => simp only [polyZip, hf a b, ih bs]

theorem polyAdd_length {xs ys : List Nat} (h : xs.length = ys.length) :
    (polyAdd xs ys).length = xs.length := polyZip_length_eq modAdd h

theorem polySub_length {xs ys : List Nat} (h : xs.length = ys.length) :
    (polySub xs ys).length = xs.length := polyZip_length_eq modSub h

theorem polyAdd_bound {xs ys : List Nat} (ha : ∀ a ∈ xs, a < MLKEM_Q)
    (hb : ∀ b ∈ ys, b < MLKEM_Q) : ∀ z ∈ polyAdd xs ys, z < MLKEM_Q :=
  polyZip_bound modAdd (fun _ _ ha hb => modAdd_lt ha hb) xs ys ha hb

theorem polySub_bound {xs ys : List Nat} (ha : ∀ a ∈ xs, a < MLKEM_Q)
    (hb : ∀ b ∈ ys, b < MLKEM_Q) : ∀ z ∈ polySub xs ys, z < MLKEM_Q :=
  polyZip_bound modSub (fun _ _ ha hb => modSub_lt ha hb) xs ys ha hb

theorem polyAdd_comm (xs ys : List Nat) : polyAdd xs ys = polyAdd ys xs :=
  polyZip_comm modAdd modAdd_comm xs ys

theorem polyZip_replicate_zero_left (n : Nat) :
    ∀ (xs : List Nat), (∀ x ∈ xs, x < MLKEM_Q) →
      polyZip modAdd (List.replicate n 0) xs = xs.take n := by
  induction n with
  | zero => intro xs _; simp [polyZip]
  | succ n ih =>
      intro xs hx
      cases xs with
      | nil => simp [polyZip]
      | cons a as =>
          simp only [List.replicate, polyZip, List.take_succ_cons]
          have ha : a < MLKEM_Q := hx a (by simp)
          rw [modAdd_zero_left ha]
          congr 1
          exact ih as (fun x h => hx x (by simp [h]))

theorem polyZip_replicate_zero_right (n : Nat) :
    ∀ (xs : List Nat), (∀ x ∈ xs, x < MLKEM_Q) →
      polyZip modAdd xs (List.replicate n 0) = xs.take n := by
  induction n with
  | zero => intro xs _; simp [polyZip]
  | succ n ih =>
      intro xs hx
      cases xs with
      | nil => simp [polyZip]
      | cons a as =>
          simp only [List.replicate, polyZip, List.take_succ_cons]
          have ha : a < MLKEM_Q := hx a (by simp)
          rw [modAdd_zero_right ha]
          congr 1
          exact ih as (fun x h => hx x (by simp [h]))

theorem polyZip_replicate_sub_right (n : Nat) :
    ∀ (xs : List Nat), (∀ x ∈ xs, x < MLKEM_Q) →
      polyZip modSub xs (List.replicate n 0) = xs.take n := by
  induction n with
  | zero => intro xs _; simp [polyZip]
  | succ n ih =>
      intro xs hx
      cases xs with
      | nil => simp [polyZip]
      | cons a as =>
          simp only [List.replicate, polyZip, List.take_succ_cons]
          have ha : a < MLKEM_Q := hx a (by simp)
          rw [modSub_zero ha]
          congr 1
          exact ih as (fun x h => hx x (by simp [h]))

theorem polyAdd_zero_left {xs : List Nat} (hx : ∀ x ∈ xs, x < MLKEM_Q)
    (hlen : xs.length ≤ MLKEM_N) : polyAdd zeroPoly xs = xs := by
  unfold zeroPoly polyAdd
  rw [polyZip_replicate_zero_left MLKEM_N xs hx]
  exact List.take_of_length_le hlen

theorem polyAdd_zero_right {xs : List Nat} (hx : ∀ x ∈ xs, x < MLKEM_Q)
    (hlen : xs.length ≤ MLKEM_N) : polyAdd xs zeroPoly = xs := by
  unfold zeroPoly polyAdd
  rw [polyZip_replicate_zero_right MLKEM_N xs hx]
  exact List.take_of_length_le hlen

theorem polySub_zero_right {xs : List Nat} (hx : ∀ x ∈ xs, x < MLKEM_Q)
    (hlen : xs.length ≤ MLKEM_N) : polySub xs zeroPoly = xs := by
  unfold zeroPoly polySub
  rw [polyZip_replicate_sub_right MLKEM_N xs hx]
  exact List.take_of_length_le hlen

theorem polyAdd_polySub_cancel :
    ∀ (xs ys : List Nat), xs.length = ys.length →
      (∀ a ∈ xs, a < MLKEM_Q) → (∀ b ∈ ys, b < MLKEM_Q) →
      polyAdd (polySub xs ys) ys = xs := by
  intro xs
  induction xs with
  | nil =>
      intro ys hlen _ _
      cases ys with
      | nil => rfl
      | cons b bs => simp at hlen
  | cons a as ih =>
      intro ys hlen ha hb
      cases ys with
      | nil => simp at hlen
      | cons b bs =>
          simp only [List.length_cons] at hlen
          have hlen' : as.length = bs.length := by omega
          simp only [polySub, polyAdd, polyZip]
          rw [modAdd_sub_add (ha a (by simp)) (hb b (by simp))]
          congr 1
          exact ih bs hlen' (fun x hx => ha x (by simp [hx]))
            (fun x hx => hb x (by simp [hx]))

theorem polySub_polyAdd_cancel :
    ∀ (xs ys : List Nat), xs.length = ys.length →
      (∀ a ∈ xs, a < MLKEM_Q) → (∀ b ∈ ys, b < MLKEM_Q) →
      polySub (polyAdd xs ys) ys = xs := by
  intro xs
  induction xs with
  | nil =>
      intro ys hlen _ _
      cases ys with
      | nil => rfl
      | cons b bs => simp at hlen
  | cons a as ih =>
      intro ys hlen ha hb
      cases ys with
      | nil => simp at hlen
      | cons b bs =>
          simp only [List.length_cons] at hlen
          have hlen' : as.length = bs.length := by omega
          simp only [polySub, polyAdd, polyZip]
          rw [modSub_add_sub (ha a (by simp)) (hb b (by simp))]
          congr 1
          exact ih bs hlen' (fun x hx => ha x (by simp [hx]))
            (fun x hx => hb x (by simp [hx]))

theorem polyAdd_assoc :
    ∀ (xs ys zs : List Nat), (∀ a ∈ xs, a < MLKEM_Q) →
      (∀ b ∈ ys, b < MLKEM_Q) → (∀ c ∈ zs, c < MLKEM_Q) →
      polyAdd (polyAdd xs ys) zs = polyAdd xs (polyAdd ys zs) := by
  intro xs
  induction xs with
  | nil => intro ys zs _ _ _; cases ys <;> cases zs <;> rfl
  | cons a as ih =>
      intro ys zs ha hb hc
      cases ys with
      | nil => cases zs <;> rfl
      | cons b bs =>
          cases zs with
          | nil => rfl
          | cons c cs =>
              simp only [polyAdd, polyZip]
              rw [modAdd_assoc (ha a (by simp)) (hb b (by simp)) (hc c (by simp))]
              congr 1
              exact ih bs cs (fun x hx => ha x (by simp [hx]))
                (fun x hx => hb x (by simp [hx]))
                (fun x hx => hc x (by simp [hx]))

/-! ## 4. NTT, inverse NTT and NTT multiplication -/

/-- A scheduled butterfly: coefficient index, block length, zeta table index. -/
structure BOp where
  idx : Nat
  len : Nat
  zeta : Nat
  deriving Repr, DecidableEq

def zetaAt (k : Nat) : Nat := getD zetas k 0

theorem zetaAt_eq (k : Nat) (hk : k < 128) :
    zetaAt k = zetas[k]'(by rw [zetas_length]; exact hk) := by
  unfold zetaAt
  exact getD_nthLe zetas k 0 (by rw [zetas_length]; exact hk)

theorem zetaAt_lt (k : Nat) (hk : k < 128) : zetaAt k < MLKEM_Q :=
  zetas_kth_lt k hk

/-- Forward butterfly matching `mlkem_ntt`:
    `t := modMul zeta b; b' := modSub a t; a' := modAdd a t`. -/
def butterfly (op : BOp) (f : List Nat) : List Nat :=
  let a := getD f op.idx 0
  let b := getD f (op.idx + op.len) 0
  let t := modMul (zetaAt op.zeta) b
  let f1 := setAt f (op.idx + op.len) (modSub a t)
  setAt f1 op.idx (modAdd a t)

/-- Inverse butterfly matching `mlkem_inverse_ntt`:
    `t := a; a' := modAdd t b; b' := modMul zeta (modSub b t)`. -/
def invButterfly (op : BOp) (f : List Nat) : List Nat :=
  let a := getD f op.idx 0
  let b := getD f (op.idx + op.len) 0
  let f1 := setAt f op.idx (modAdd a b)
  setAt f1 (op.idx + op.len) (modMul (zetaAt op.zeta) (modSub b a))

theorem butterfly_length (op : BOp) (f : List Nat) :
    (butterfly op f).length = f.length := by
  unfold butterfly
  rw [setAt_length, setAt_length]

theorem invButterfly_length (op : BOp) (f : List Nat) :
    (invButterfly op f).length = f.length := by
  unfold invButterfly
  rw [setAt_length, setAt_length]

theorem getD_zero_of_all_zero (xs : List Nat) (h : ∀ x ∈ xs, x = 0) :
    ∀ i, getD xs i 0 = 0 := by
  intro i
  induction xs generalizing i with
  | nil => rfl
  | cons x xs ih =>
      cases i with
      | zero => exact h x (by simp)
      | succ i => exact ih (fun y hy => h y (by simp [hy])) i

theorem setAt_zero (xs : List Nat) (i : Nat) (h : ∀ x ∈ xs, x = 0) :
    ∀ x ∈ setAt xs i 0, x = 0 := by
  induction xs generalizing i with
  | nil => intro x hx; cases hx
  | cons y ys ih =>
      cases i with
      | zero =>
          intro x hx
          simp only [setAt, List.mem_cons] at hx
          rcases hx with rfl | hx
          · rfl
          · exact h x (by simp [hx])
      | succ i =>
          intro x hx
          simp only [setAt, List.mem_cons] at hx
          rcases hx with hxy | hx
          · rw [hxy]; exact h y (by simp)
          · exact ih i (fun z hz => h z (by simp [hz])) x hx

theorem butterfly_bound (op : BOp) (f : List Nat)
    (hf : ∀ x ∈ f, x < MLKEM_Q) (hz : zetaAt op.zeta < MLKEM_Q) :
    ∀ x ∈ butterfly op f, x < MLKEM_Q := by
  unfold butterfly
  have ha : getD f op.idx 0 < MLKEM_Q := getD_lt_of_all f op.idx 0 MLKEM_Q MLKEM_Q_pos hf
  have hb : getD f (op.idx + op.len) 0 < MLKEM_Q :=
    getD_lt_of_all f (op.idx + op.len) 0 MLKEM_Q MLKEM_Q_pos hf
  have ht : modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0) < MLKEM_Q := modMul_lt _ _
  have h1 : ∀ x ∈ setAt f (op.idx + op.len) (modSub (getD f op.idx 0) (modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0))),
      x < MLKEM_Q :=
    setAt_bound f (op.idx + op.len) _ MLKEM_Q (modSub_lt ha ht) hf
  exact setAt_bound _ op.idx _ MLKEM_Q (modAdd_lt ha ht) h1

theorem invButterfly_bound (op : BOp) (f : List Nat)
    (hf : ∀ x ∈ f, x < MLKEM_Q) (hz : zetaAt op.zeta < MLKEM_Q) :
    ∀ x ∈ invButterfly op f, x < MLKEM_Q := by
  unfold invButterfly
  have ha : getD f op.idx 0 < MLKEM_Q := getD_lt_of_all f op.idx 0 MLKEM_Q MLKEM_Q_pos hf
  have hb : getD f (op.idx + op.len) 0 < MLKEM_Q :=
    getD_lt_of_all f (op.idx + op.len) 0 MLKEM_Q MLKEM_Q_pos hf
  have hsum : modAdd (getD f op.idx 0) (getD f (op.idx + op.len) 0) < MLKEM_Q := modAdd_lt ha hb
  have hdiff : modSub (getD f (op.idx + op.len) 0) (getD f op.idx 0) < MLKEM_Q := modSub_lt hb ha
  have hprod : modMul (zetaAt op.zeta) (modSub (getD f (op.idx + op.len) 0) (getD f op.idx 0)) < MLKEM_Q :=
    modMul_lt _ _
  have h1 : ∀ x ∈ setAt f op.idx (modAdd (getD f op.idx 0) (getD f (op.idx + op.len) 0)),
      x < MLKEM_Q := setAt_bound f op.idx _ MLKEM_Q hsum hf
  exact setAt_bound _ (op.idx + op.len) _ MLKEM_Q hprod h1

theorem butterfly_zero (op : BOp) (f : List Nat) (h : ∀ x ∈ f, x = 0) :
    ∀ x ∈ butterfly op f, x = 0 := by
  unfold butterfly
  have ha : getD f op.idx 0 = 0 := getD_zero_of_all_zero f h op.idx
  have hb : getD f (op.idx + op.len) 0 = 0 := getD_zero_of_all_zero f h (op.idx + op.len)
  have ht : modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0) = 0 := by
    rw [hb]; exact modMul_zero_right _
  have hsub : modSub (getD f op.idx 0) (modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0)) = 0 := by
    rw [ha, ht]; exact modSub_self MLKEM_Q_pos
  have hadd : modAdd (getD f op.idx 0) (modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0)) = 0 := by
    rw [ha, ht]
    have h00 : modAdd 0 0 = 0 := by decide
    exact h00
  have h1 : ∀ x ∈ setAt f (op.idx + op.len) (modSub (getD f op.idx 0) (modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0))), x = 0 := by
    rw [hsub]; exact setAt_zero f (op.idx + op.len) h
  have h2 : ∀ x ∈ setAt (setAt f (op.idx + op.len) (modSub (getD f op.idx 0) (modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0)))) op.idx (modAdd (getD f op.idx 0) (modMul (zetaAt op.zeta) (getD f (op.idx + op.len) 0))), x = 0 := by
    rw [hadd]; exact setAt_zero _ op.idx h1
  exact h2

theorem invButterfly_zero (op : BOp) (f : List Nat) (h : ∀ x ∈ f, x = 0) :
    ∀ x ∈ invButterfly op f, x = 0 := by
  unfold invButterfly
  have ha : getD f op.idx 0 = 0 := getD_zero_of_all_zero f h op.idx
  have hb : getD f (op.idx + op.len) 0 = 0 := getD_zero_of_all_zero f h (op.idx + op.len)
  have hadd : modAdd (getD f op.idx 0) (getD f (op.idx + op.len) 0) = 0 := by
    rw [ha, hb]
    have h00 : modAdd 0 0 = 0 := by decide
    exact h00
  have hsub : modSub (getD f (op.idx + op.len) 0) (getD f op.idx 0) = 0 := by
    rw [ha, hb]; exact modSub_self MLKEM_Q_pos
  have hprod : modMul (zetaAt op.zeta) (modSub (getD f (op.idx + op.len) 0) (getD f op.idx 0)) = 0 := by
    rw [hsub]; exact modMul_zero_right _
  have h1 : ∀ x ∈ setAt f op.idx (modAdd (getD f op.idx 0) (getD f (op.idx + op.len) 0)), x = 0 := by
    rw [hadd]; exact setAt_zero f op.idx h
  have h2 : ∀ x ∈ setAt (setAt f op.idx (modAdd (getD f op.idx 0) (getD f (op.idx + op.len) 0))) (op.idx + op.len) (modMul (zetaAt op.zeta) (modSub (getD f (op.idx + op.len) 0) (getD f op.idx 0))), x = 0 := by
    rw [hprod]; exact setAt_zero _ (op.idx + op.len) h1
  exact h2

/-- Stage length lists in source order. -/
def nttStages : List Nat := [128, 64, 32, 16, 8, 4, 2]
def inttStages : List Nat := [2, 4, 8, 16, 32, 64, 128]

/-- Butterflies of one forward NTT stage `L` (blocks `b = 0..128/L-1`,
    inner index `j = 0..L-1`; zeta index `128/L + b`). -/
def nttStageOps (L : Nat) : List BOp :=
  (List.range (MLKEM_N / (2 * L))).flatMap (fun b =>
    (List.range L).map (fun j =>
      { idx := b * (2 * L) + j, len := L, zeta := MLKEM_N / (2 * L) + b }))

/-- Butterflies of one inverse NTT stage `L` (zeta indices descend from
    `256/L - 1`). -/
def inttStageOps (L : Nat) : List BOp :=
  (List.range (MLKEM_N / (2 * L))).flatMap (fun b =>
    (List.range L).map (fun j =>
      { idx := b * (2 * L) + j, len := L, zeta := MLKEM_N / L - 1 - b }))

def nttOps : List BOp := nttStages.flatMap nttStageOps
def inttOps : List BOp := inttStages.flatMap inttStageOps

def runNtt : List Nat → List BOp → List Nat
  | f, [] => f
  | f, op :: ops => runNtt (butterfly op f) ops

def runInttRaw : List Nat → List BOp → List Nat
  | f, [] => f
  | f, op :: ops => runInttRaw (invButterfly op f) ops

def ntt (f : List Nat) : List Nat := runNtt f nttOps
def inttRaw (f : List Nat) : List Nat := runInttRaw f inttOps
def intt (f : List Nat) : List Nat := (inttRaw f).map (fun x => modMul x 3303)

theorem nttOps_length : nttOps.length = 896 := by decide
theorem inttOps_length : inttOps.length = 896 := by decide

theorem nttOps_zeta_ok :
    nttOps.all (fun op => decide (op.zeta < 128)) = true := by decide
theorem inttOps_zeta_ok :
    inttOps.all (fun op => decide (op.zeta < 128)) = true := by decide

theorem nttOps_index_ok :
    nttOps.all (fun op => decide (op.idx + op.len < MLKEM_N) && decide (0 < op.len)) = true := by
  decide
theorem inttOps_index_ok :
    inttOps.all (fun op => decide (op.idx + op.len < MLKEM_N) && decide (0 < op.len)) = true := by
  decide

theorem nttOps_zeta_lt {op : BOp} (h : op ∈ nttOps) : op.zeta < 128 := by
  have hh := mem_of_all_true nttOps_zeta_ok h
  simpa using hh

theorem inttOps_zeta_lt {op : BOp} (h : op ∈ inttOps) : op.zeta < 128 := by
  have hh := mem_of_all_true inttOps_zeta_ok h
  simpa using hh

theorem nttOps_index_bound {op : BOp} (h : op ∈ nttOps) :
    op.idx + op.len < MLKEM_N ∧ 0 < op.len := by
  have hh := mem_of_all_true nttOps_index_ok h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hh
  exact hh

theorem inttOps_index_bound {op : BOp} (h : op ∈ inttOps) :
    op.idx + op.len < MLKEM_N ∧ 0 < op.len := by
  have hh := mem_of_all_true inttOps_index_ok h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hh
  exact hh

theorem runNtt_length (ops : List BOp) :
    ∀ f, (runNtt f ops).length = f.length := by
  induction ops with
  | nil => intro f; rfl
  | cons op ops ih =>
      intro f
      change (runNtt (butterfly op f) ops).length = f.length
      rw [ih (butterfly op f), butterfly_length]

theorem runInttRaw_length (ops : List BOp) :
    ∀ f, (runInttRaw f ops).length = f.length := by
  induction ops with
  | nil => intro f; rfl
  | cons op ops ih =>
      intro f
      change (runInttRaw (invButterfly op f) ops).length = f.length
      rw [ih (invButterfly op f), invButterfly_length]

theorem runNtt_bound (ops : List BOp) :
    ∀ (f : List Nat), (∀ x ∈ f, x < MLKEM_Q) →
      (∀ op ∈ ops, zetaAt op.zeta < MLKEM_Q) →
      ∀ x ∈ runNtt f ops, x < MLKEM_Q := by
  induction ops with
  | nil => intro f hf _ x hx; exact hf x hx
  | cons op ops ih =>
      intro f hf hops
      simp only [runNtt]
      apply ih
      · exact butterfly_bound op f hf (hops op (by simp))
      · intro o ho; exact hops o (by simp [ho])

theorem runInttRaw_bound (ops : List BOp) :
    ∀ (f : List Nat), (∀ x ∈ f, x < MLKEM_Q) →
      (∀ op ∈ ops, zetaAt op.zeta < MLKEM_Q) →
      ∀ x ∈ runInttRaw f ops, x < MLKEM_Q := by
  induction ops with
  | nil => intro f hf _ x hx; exact hf x hx
  | cons op ops ih =>
      intro f hf hops
      simp only [runInttRaw]
      apply ih
      · exact invButterfly_bound op f hf (hops op (by simp))
      · intro o ho; exact hops o (by simp [ho])

theorem runNtt_zero (ops : List BOp) :
    ∀ (f : List Nat), (∀ x ∈ f, x = 0) → ∀ x ∈ runNtt f ops, x = 0 := by
  induction ops with
  | nil => intro f h x hx; exact h x hx
  | cons op ops ih =>
      intro f hf
      simp only [runNtt]
      exact ih _ (butterfly_zero op f hf)

theorem runInttRaw_zero (ops : List BOp) :
    ∀ (f : List Nat), (∀ x ∈ f, x = 0) → ∀ x ∈ runInttRaw f ops, x = 0 := by
  induction ops with
  | nil => intro f h x hx; exact h x hx
  | cons op ops ih =>
      intro f hf
      simp only [runInttRaw]
      exact ih _ (invButterfly_zero op f hf)

theorem ntt_length (f : List Nat) : (ntt f).length = f.length :=
  runNtt_length nttOps f

theorem inttRaw_length (f : List Nat) : (inttRaw f).length = f.length :=
  runInttRaw_length inttOps f

theorem intt_length (f : List Nat) : (intt f).length = f.length := by
  unfold intt
  rw [List.length_map, inttRaw_length]

theorem ntt_bound (f : List Nat) (hf : ∀ x ∈ f, x < MLKEM_Q) :
    ∀ x ∈ ntt f, x < MLKEM_Q :=
  runNtt_bound nttOps f hf (fun op hop => zetaAt_lt op.zeta (nttOps_zeta_lt hop))

theorem inttRaw_bound (f : List Nat) (hf : ∀ x ∈ f, x < MLKEM_Q) :
    ∀ x ∈ inttRaw f, x < MLKEM_Q :=
  runInttRaw_bound inttOps f hf (fun op hop => zetaAt_lt op.zeta (inttOps_zeta_lt hop))

theorem intt_bound (f : List Nat) (hf : ∀ x ∈ f, x < MLKEM_Q) :
    ∀ x ∈ intt f, x < MLKEM_Q := by
  intro x hx
  unfold intt at hx
  simp only [List.mem_map] at hx
  rcases hx with ⟨y, hy, rfl⟩
  exact modMul_lt y 3303

theorem eq_replicate_zero_of_all_zero :
    ∀ (xs : List Nat) (n : Nat), xs.length = n → (∀ x ∈ xs, x = 0) →
      xs = List.replicate n 0 := by
  intro xs
  induction xs with
  | nil => intro n hn _; cases n <;> simp at hn ⊢
  | cons a as ih =>
      intro n hn hz
      cases n with
      | zero => simp at hn
      | succ n =>
          simp only [List.replicate, List.cons.injEq]
          constructor
          · exact hz a (by simp)
          · apply ih n
            · simp at hn; omega
            · intro x hx; exact hz x (by simp [hx])

theorem eq_zeroPoly_of_all_zero {xs : List Nat} (hlen : xs.length = 256)
    (hz : ∀ x ∈ xs, x = 0) : xs = zeroPoly := by
  unfold zeroPoly MLKEM_N
  exact eq_replicate_zero_of_all_zero xs 256 hlen hz

theorem ntt_zeroPoly : ntt zeroPoly = zeroPoly := by
  apply eq_zeroPoly_of_all_zero
  · rw [ntt_length]; exact zeroPoly_length
  · exact runNtt_zero nttOps zeroPoly zeroPoly_zero

theorem inttRaw_zeroPoly : inttRaw zeroPoly = zeroPoly := by
  apply eq_zeroPoly_of_all_zero
  · rw [inttRaw_length]; exact zeroPoly_length
  · exact runInttRaw_zero inttOps zeroPoly zeroPoly_zero

theorem intt_zeroPoly : intt zeroPoly = zeroPoly := by
  apply eq_zeroPoly_of_all_zero
  · rw [intt_length]; exact zeroPoly_length
  · intro x hx
    unfold intt at hx
    simp only [List.mem_map] at hx
    rcases hx with ⟨y, hy, rfl⟩
    have hy0 : y = 0 := by
      rw [inttRaw_zeroPoly] at hy
      exact zeroPoly_zero y hy
    rw [hy0]; exact modMul_zero_left 3303

theorem intt_ntt_zeroPoly : intt (ntt zeroPoly) = zeroPoly := by
  rw [ntt_zeroPoly, intt_zeroPoly]

/-- NTT-domain multiplication (`mlkem_ntt_mul`), indexed by pairs. -/
def nttMulPair0 (f g : List Nat) (p : Nat) : Nat :=
  (getD f (2 * p) 0 * getD g (2 * p) 0 +
    getD f (2 * p + 1) 0 * getD g (2 * p + 1) 0 * getD gammas p 0) % MLKEM_Q

def nttMulPair1 (f g : List Nat) (p : Nat) : Nat :=
  (getD f (2 * p) 0 * getD g (2 * p + 1) 0 +
    getD f (2 * p + 1) 0 * getD g (2 * p) 0) % MLKEM_Q

def nttMul (f g : List Nat) : List Nat :=
  (List.range 128).flatMap (fun p => [nttMulPair0 f g p, nttMulPair1 f g p])

theorem nttMulPair0_lt (f g : List Nat) (p : Nat) : nttMulPair0 f g p < MLKEM_Q := by
  unfold nttMulPair0
  exact Nat.mod_lt _ MLKEM_Q_pos

theorem nttMulPair1_lt (f g : List Nat) (p : Nat) : nttMulPair1 f g p < MLKEM_Q := by
  unfold nttMulPair1
  exact Nat.mod_lt _ MLKEM_Q_pos

theorem flatMap_pair_length {α : Type} :
    ∀ (xs : List α) (f g : α → Nat),
      (xs.flatMap (fun p => [f p, g p])).length = 2 * xs.length := by
  intro xs
  induction xs with
  | nil => intro f g; rfl
  | cons x xs ih =>
      intro f g
      simp only [List.flatMap_cons, List.length_append, List.length_cons,
        List.length_nil, ih]
      omega

theorem nttMul_length (f g : List Nat) : (nttMul f g).length = 256 := by
  unfold nttMul
  rw [flatMap_pair_length]
  simp [List.length_range]

theorem nttMul_bound (f g : List Nat) :
    ∀ x ∈ nttMul f g, x < MLKEM_Q := by
  intro x hx
  unfold nttMul at hx
  simp only [List.mem_flatMap, List.mem_range, List.mem_cons, List.not_mem_nil,
    or_false] at hx
  rcases hx with ⟨p, _, rfl | rfl⟩
  · exact nttMulPair0_lt f g p
  · exact nttMulPair1_lt f g p

theorem nttMul_comm (f g : List Nat) : nttMul f g = nttMul g f := by
  unfold nttMul nttMulPair0 nttMulPair1
  simp only [Nat.mul_comm, Nat.mul_left_comm, Nat.mul_assoc, Nat.add_comm]

theorem nttMul_zero_aux : nttMul zeroPoly zeroPoly = zeroPoly := by
  unfold nttMul nttMulPair0 nttMulPair1 zeroPoly MLKEM_N
  decide

theorem gammas_pair_lt (p : Nat) (hp : p < 128) : getD gammas p 0 < MLKEM_Q :=
  gammas_kth_lt p hp

/-! ## 5. Compress / decompress -/

/-- `mlkem_compress`: `((x << d) + 1664) / Q mod 2^d`. -/
def compress (x d : Nat) : Nat :=
  (((x <<< d) + 1664) / MLKEM_Q) &&& ((1 <<< d) - 1)

/-- `mlkem_decompress`: rounded `y * Q / 2^d`. -/
def decompress (y d : Nat) : Nat :=
  ((y * MLKEM_Q) >>> d) + (((y * MLKEM_Q) >>> (d - 1)) &&& 1)

theorem one_shiftLeft_eq (d : Nat) : (1 <<< d) = 2 ^ d := by
  rw [Nat.shiftLeft_eq, Nat.one_mul]

theorem compress_eq_mod (x d : Nat) :
    compress x d = ((x * 2 ^ d + 1664) / MLKEM_Q) % 2 ^ d := by
  unfold compress
  rw [Nat.shiftLeft_eq (x) d]
  rw [one_shiftLeft_eq d]
  exact Nat.and_two_pow_sub_one_eq_mod _ d

theorem compress_lt (x d : Nat) : compress x d < 2 ^ d := by
  rw [compress_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos d)

theorem andOne_lt_two (a : Nat) : (a &&& 1) < 2 := by
  rw [Nat.and_one_is_mod]
  exact Nat.mod_lt _ (by decide)

/-- Arithmetic decomposition of the rounding bit of `A / 2^(d-1)`. -/
theorem div_pow2_bit (A d : Nat) (hd : 1 ≤ d) :
    (A >>> d) = A / 2 ^ d ∧
    ((A >>> (d - 1)) &&& 1) = (A % 2 ^ d) / 2 ^ (d - 1) := by
  constructor
  · rw [Nat.shiftRight_eq_div_pow]
  · rw [Nat.shiftRight_eq_div_pow, Nat.and_one_is_mod]
    obtain ⟨e, rfl⟩ : ∃ e, d = e + 1 := ⟨d - 1, by omega⟩
    simp only [Nat.add_sub_cancel]
    let P := 2 ^ e
    let D := 2 ^ (e + 1)
    have hPpos : 0 < P := Nat.two_pow_pos e
    have hD : D = 2 * P := by
      show 2 ^ (e + 1) = 2 * 2 ^ e
      rw [Nat.pow_succ 2 e]
      omega
    have hDpos : 0 < D := by rw [hD]; exact Nat.mul_pos (by decide) hPpos
    have hA : A = D * (A / D) + A % D := by
      have := Nat.div_add_mod A D
      omega
    have hkD : D * (A / D) = P * (2 * (A / D)) := by
      have hmul : D * (A / D) = (2 * P) * (A / D) := congrArg (fun z => z * (A / D)) hD
      calc
        D * (A / D) = (2 * P) * (A / D) := hmul
        _ = 2 * (P * (A / D)) := Nat.mul_assoc 2 P _
        _ = (P * (A / D)) * 2 := Nat.mul_comm 2 _
        _ = P * ((A / D) * 2) := Nat.mul_assoc P _ 2
        _ = P * (2 * (A / D)) := by rw [Nat.mul_comm (A / D) 2]
    have hA' : A = A % D + P * (2 * (A / D)) := by
      calc
        A = D * (A / D) + A % D := hA
        _ = P * (2 * (A / D)) + A % D := by rw [hkD]
        _ = A % D + P * (2 * (A / D)) := Nat.add_comm _ _
    have hdiv : A / P = (A % D) / P + 2 * (A / D) := by
      have hdiv0 : A / P = (A % D + P * (2 * (A / D))) / P :=
        congrArg (fun z => z / P) hA'
      rw [hdiv0, Nat.add_mul_div_left (A % D) (2 * (A / D)) hPpos]
    have hmod : (A / P) % 2 = ((A % D) / P) % 2 := by
      rw [hdiv, Nat.add_mul_mod_self_left]
    have hrlt : (A % D) / P < 2 := by
      rw [Nat.div_lt_iff_lt_mul hPpos]
      have hlt : A % D < 2 * P := by rw [← hD]; exact Nat.mod_lt A hDpos
      exact hlt
    have hrmod : ((A % D) / P) % 2 = (A % D) / P := Nat.mod_eq_of_lt hrlt
    change (A / P) % 2 = (A % D) / P
    rw [hmod, hrmod]

/-- Closed form of `decompress`: quotient plus the rounding bit. -/
theorem decompress_eq_quot_rem (y d : Nat) (hd : 1 ≤ d) :
    decompress y d =
      (y * MLKEM_Q) / 2 ^ d + ((y * MLKEM_Q) % 2 ^ d) / 2 ^ (d - 1) := by
  unfold decompress
  obtain ⟨h1, h2⟩ := div_pow2_bit (y * MLKEM_Q) d hd
  rw [h1, h2]

/-- `decompress y d < Q` when `y < 2^d` and `2^d < Q`. -/
theorem decompress_lt_q (y d : Nat) (hy : y < 2 ^ d) (hd : 2 ^ d < MLKEM_Q) :
    decompress y d < MLKEM_Q := by
  by_cases hd0 : d = 0
  · subst d
    have hy0 : y = 0 := by simp at hy; omega
    subst y
    unfold decompress
    decide
  · have hd1 : 1 ≤ d := by omega
    have hQval : MLKEM_Q = 3329 := rfl
    rw [decompress_eq_quot_rem y d hd1]
    rw [hQval] at hd ⊢
    let A := y * 3329
    let D := 2 ^ d
    let P := 2 ^ (d - 1)
    have hDpos : 0 < D := Nat.two_pow_pos d
    have hPpos : 0 < P := Nat.two_pow_pos (d - 1)
    have hDlt : D < 3329 := hd
    have hAle : A ≤ (D - 1) * 3329 :=
      Nat.mul_le_mul_right _ (by omega)
    have hQlt : (D - 1) * 3329 < 3328 * D := by omega
    have hlt : A < 3328 * D := by omega
    have hk : A / D < 3328 := by
      rw [Nat.div_lt_iff_lt_mul hDpos]
      exact hlt
    have hD2 : D = 2 * P := by
      show 2 ^ d = 2 * 2 ^ (d - 1)
      calc
        2 ^ d = 2 ^ ((d - 1) + 1) := by rw [show (d - 1) + 1 = d by omega]
        _ = 2 ^ (d - 1) * 2 := Nat.pow_succ 2 (d - 1)
        _ = 2 * 2 ^ (d - 1) := Nat.mul_comm _ _
    have hremlt : A % D < D := Nat.mod_lt A hDpos
    have hbit : (A % D) / P < 2 := by
      rw [Nat.div_lt_iff_lt_mul hPpos]
      rw [← hD2]
      exact hremlt
    change A / D + (A % D) / P < 3329
    omega

theorem decompress_lt_q_1 : ∀ y, y < 2^1 → decompress y 1 < MLKEM_Q := fun y hy =>
  decompress_lt_q y 1 hy (by decide)

theorem decompress_lt_q_4 : ∀ y, y < 2^4 → decompress y 4 < MLKEM_Q := fun y hy =>
  decompress_lt_q y 4 hy (by decide)

theorem decompress_lt_q_5 : ∀ y, y < 2^5 → decompress y 5 < MLKEM_Q := fun y hy =>
  decompress_lt_q y 5 hy (by decide)

theorem decompress_lt_q_10 : ∀ y, y < 2^10 → decompress y 10 < MLKEM_Q := fun y hy =>
  decompress_lt_q y 10 hy (by decide)

theorem decompress_lt_q_11 : ∀ y, y < 2^11 → decompress y 11 < MLKEM_Q := fun y hy =>
  decompress_lt_q y 11 hy (by decide)

/-- `compress (decompress y d) d = y` for `y < 2^d` and `2^d ≤ Q`:
    decompression followed by re-compression is exact on compressed values. -/
theorem compress_decompress_id (y d : Nat) (hd : 1 ≤ d)
    (hy : y < 2 ^ d) (hQ : 2 ^ d ≤ MLKEM_Q) :
    compress (decompress y d) d = y := by
  let A := y * MLKEM_Q
  let D := 2 ^ d
  let P := 2 ^ (d - 1)
  have hPpos : 0 < P := Nat.two_pow_pos (d - 1)
  have hDpos : 0 < D := Nat.two_pow_pos d
  have hD2 : D = 2 * P := by
    show 2 ^ d = 2 * 2 ^ (d - 1)
    calc
      2 ^ d = 2 ^ ((d - 1) + 1) := by rw [show (d - 1) + 1 = d by omega]
      _ = 2 ^ (d - 1) * 2 := Nat.pow_succ 2 (d - 1)
      _ = 2 * 2 ^ (d - 1) := Nat.mul_comm _ _
  have hQval : MLKEM_Q = 3329 := rfl
  have hDle : D ≤ 3329 := by rw [← hQval]; exact hQ
  have hPle : P ≤ 1664 := by
    have h2P : 2 * P ≤ 3329 := by rw [← hD2]; exact hDle
    omega
  let k := A / D
  let r := A % D
  let b := r / P
  let rem := r % P
  have hrlt : r < D := Nat.mod_lt A hDpos
  have hA : A = D * k + r := by
    have := Nat.div_add_mod A D
    exact this.symm
  have hr : r = P * b + rem := by
    have := Nat.div_add_mod r P
    exact this.symm
  have hremlt : rem < P := Nat.mod_lt r hPpos
  have hblt : b < 2 := by
    show r / P < 2
    rw [Nat.div_lt_iff_lt_mul hPpos]
    rw [← hD2]
    exact hrlt
  have hb01 : b ≤ 1 := by omega
  have hz : decompress y d = k + b := by
    rw [decompress_eq_quot_rem y d hd]
  have hzD : (k + b) * D + rem = A + P * b := by
    have hbD : b * D = P * b + P * b := by
      rw [hD2]
      calc
        b * (2 * P) = 2 * (b * P) := by
          rw [← Nat.mul_assoc b 2 P, Nat.mul_comm b 2, Nat.mul_assoc 2 b P]
        _ = b * P + b * P := by omega
        _ = P * b + P * b := by rw [Nat.mul_comm b P]
    have hkD : k * D = D * k := Nat.mul_comm k D
    rw [Nat.add_mul, hbD, hA, hr]
    omega
  have hzD_le : (k + b) * D ≤ A + P := by
    have h1 : A + P * b = (k + b) * D + rem := hzD.symm
    have hPb : P * b ≤ P := by
      have h := Nat.mul_le_mul_left P hb01
      simpa using h
    omega
  have hA_le : A ≤ (k + b) * D + P := by
    have h1 : A + P * b = (k + b) * D + rem := hzD.symm
    omega
  have hlo : y * MLKEM_Q ≤ decompress y d * 2 ^ d + 1664 := by
    rw [hz]
    change A ≤ (k + b) * D + 1664
    omega
  have hhi : decompress y d * 2 ^ d + 1664 < (y + 1) * MLKEM_Q := by
    rw [hz]
    change (k + b) * D + 1664 < (y + 1) * MLKEM_Q
    have h1 : (k + b) * D ≤ A + P := hzD_le
    have hQval : MLKEM_Q = 3329 := rfl
    have h2 : (y + 1) * MLKEM_Q = y * MLKEM_Q + 3329 := by
      rw [Nat.add_mul, Nat.one_mul, hQval]
    have h3 : A + P + 1664 ≤ y * MLKEM_Q + 3328 := by omega
    omega
  have hquot : (decompress y d * 2 ^ d + 1664) / MLKEM_Q = y := by
    apply Nat.div_eq_of_lt_le
    · exact hlo
    · exact hhi
  rw [compress_eq_mod, hquot, Nat.mod_eq_of_lt hy]

theorem compress_decompress_id_1 : ∀ y, y < 2^1 → compress (decompress y 1) 1 = y :=
  fun y hy => compress_decompress_id y 1 (by decide) hy (by decide)

theorem compress_decompress_id_4 : ∀ y, y < 2^4 → compress (decompress y 4) 4 = y :=
  fun y hy => compress_decompress_id y 4 (by decide) hy (by decide)

theorem compress_decompress_id_5 : ∀ y, y < 2^5 → compress (decompress y 5) 5 = y :=
  fun y hy => compress_decompress_id y 5 (by decide) hy (by decide)

theorem compress_decompress_id_10 : ∀ y, y < 2^10 → compress (decompress y 10) 10 = y :=
  fun y hy => compress_decompress_id y 10 (by decide) hy (by decide)

theorem compress_decompress_id_11 : ∀ y, y < 2^11 → compress (decompress y 11) 11 = y :=
  fun y hy => compress_decompress_id y 11 (by decide) hy (by decide)

/-- Idempotence on arbitrary coefficients: compressing twice is
    compress-decompress-stable. -/
theorem compress_compress_id (x d : Nat) (hd : 1 ≤ d) (hQ : 2 ^ d ≤ MLKEM_Q) :
    compress (decompress (compress x d) d) d = compress x d :=
  compress_decompress_id (compress x d) d hd (compress_lt x d) hQ

theorem decompress_compress_lt (x d : Nat) (hd : 1 ≤ d) (hQ : 2 ^ d ≤ MLKEM_Q) :
    decompress (compress x d) d < MLKEM_Q := by
  have hDlt : 2 ^ d < MLKEM_Q := by
    have hpow : 2 ^ d ≠ MLKEM_Q := by
      obtain ⟨e, rfl⟩ : ∃ e, d = e + 1 := ⟨d - 1, by omega⟩
      rw [Nat.pow_succ]
      unfold MLKEM_Q
      omega
    omega
  exact decompress_lt_q (compress x d) d (compress_lt x d) hDlt

theorem compress_compress_id_10 (x : Nat) :
    compress (decompress (compress x 10) 10) 10 = compress x 10 :=
  compress_compress_id x 10 (by decide) (by decide)

theorem compress_compress_id_11 (x : Nat) :
    compress (decompress (compress x 11) 11) 11 = compress x 11 :=
  compress_compress_id x 11 (by decide) (by decide)

/-! ## 6. Coefficient encode/decode (`ByteEncode_12` / `mlkem_comp_encode`) -/

theorem and255_eq_mod (x : Nat) : x &&& 255 = x % 256 := by
  have h255 : (255 : Nat) = 2 ^ 8 - 1 := by decide
  rw [h255, Nat.and_two_pow_sub_one_eq_mod]

theorem and255_lt (x : Nat) : (x &&& 255) < 256 := by
  rw [and255_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem and255_idem (x : Nat) : (x &&& 255) &&& 255 = x &&& 255 := by
  rw [Nat.and_assoc, Nat.and_self]

/-- Reassembly of three little-endian bytes of a 24-bit value. -/
theorem decode24_eq (x : Nat) (hx : x < 2 ^ 24) :
    (((x &&& 255) ||| (((x >>> 8) &&& 255) <<< 8)) |||
      (((x >>> 16) &&& 255) <<< 16)) = x := by
  apply Nat.eq_of_testBit_eq
  intro j
  have t255 : ∀ i, Nat.testBit (255 : Nat) i = decide (i < 8) := by
    intro i
    have h : (255 : Nat) = 2^8 - 1 := by decide
    rw [h]
    exact Nat.testBit_two_pow_sub_one 8 i
  have hx24 : ∀ k, 24 ≤ k → Nat.testBit x k = false := by
    intro k hk
    have hpow : 2^24 ≤ 2^k := Nat.pow_le_pow_right (by decide : 0 < 2) hk
    have hlt : x < 2^k := Nat.lt_of_lt_of_le hx hpow
    exact Nat.testBit_lt_two_pow hlt
  by_cases h1 : j < 8
  · have hge8 : ¬ (8 ≤ j) := by omega
    have hge16 : ¬ (16 ≤ j) := by omega
    simp only [Nat.testBit_or, Nat.testBit_and, Nat.testBit_shiftLeft,
      Nat.testBit_shiftRight, t255, h1, hge8, hge16, decide_true, decide_false,
      Bool.true_and, Bool.false_and, Bool.and_true, Bool.and_false, Bool.false_or,
      Bool.or_true, Bool.or_false]
  · by_cases h2 : j < 16
    · have hj8 : j - 8 < 8 := by omega
      have hge8 : 8 ≤ j := by omega
      have hge16 : ¬ (16 ≤ j) := by omega
      simp only [Nat.testBit_or, Nat.testBit_and, Nat.testBit_shiftLeft,
        Nat.testBit_shiftRight, t255, h1, h2, hj8, hge8, hge16,
        decide_true, decide_false, Bool.true_and, Bool.false_and, Bool.and_true,
        Bool.and_false, Bool.or_true, Bool.or_false, Bool.false_or]
      rw [show 8 + (j - 8) = j by omega]
    · by_cases h3 : j < 24
      · have hj16 : j - 16 < 8 := by omega
        have hge8 : 8 ≤ j := by omega
        have hge16 : 16 ≤ j := by omega
        have hn8 : ¬ (j - 8 < 8) := by omega
        simp only [Nat.testBit_or, Nat.testBit_and, Nat.testBit_shiftLeft,
          Nat.testBit_shiftRight, t255, h1, h2, h3, hj16, hge8, hge16, hn8,
          decide_true, decide_false, Bool.true_and, Bool.false_and, Bool.and_true,
          Bool.and_false, Bool.or_true, Bool.or_false, Bool.false_or]
        simp only [show 8 + (j - 8) = j by omega, show 16 + (j - 16) = j by omega]
      · have hx0 : Nat.testBit x j = false := hx24 j (by omega)
        have hge8 : 8 ≤ j := by omega
        have hge16 : 16 ≤ j := by omega
        have hn8 : ¬ (j - 8 < 8) := by omega
        have hn16 : ¬ (j - 16 < 8) := by omega
        have hlt8 : ¬ (j < 8) := h1
        have hlt16 : ¬ (j < 16) := by omega
        simp only [Nat.testBit_or, Nat.testBit_and, Nat.testBit_shiftLeft,
          Nat.testBit_shiftRight, t255, hlt8, hlt16, hn8, hn16, hge8, hge16, hx0,
          decide_true, decide_false, Bool.true_and, Bool.false_and, Bool.and_true,
          Bool.and_false, Bool.or_true, Bool.or_false, Bool.false_or]

/-- List append lookup lemmas. -/
theorem getD_append_left (pre xs : List Nat) (i d : Nat) (h : i < pre.length) :
    getD (pre ++ xs) i d = getD pre i d := by
  induction pre generalizing i with
  | nil => simp at h
  | cons a as ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp only [List.cons_append, getD_succ]
          apply ih
          simp at h; omega

theorem getD_append_right (pre xs : List Nat) (i d : Nat) :
    getD (pre ++ xs) (pre.length + i) d = getD xs i d := by
  induction pre with
  | nil => simp [getD]
  | cons a as ih =>
      have hidx : (a :: as).length + i = (as.length + i) + 1 := by
        simp only [List.length_cons]; omega
      rw [hidx]
      change getD (a :: (as ++ xs)) ((as.length + i) + 1) d = getD xs i d
      rw [getD_succ]
      exact ih

/-- `mlkem_poly_encode12`: pair packing of the 12-bit coefficients. -/
def encode12X (a b : Nat) : Nat := a ||| (b <<< 12)

def encode12Pair (a b : Nat) : List Nat :=
  [encode12X a b &&& 255, (encode12X a b >>> 8) &&& 255, (encode12X a b >>> 16) &&& 255]

def polyEncode12 : List Nat → List Nat
  | a :: b :: rest => encode12Pair a b ++ polyEncode12 rest
  | _ => []

/-- `mlkem_poly_decode12` pair decoder: reject non-canonical coefficients ≥ Q. -/
def decode12PairBytes (b0 b1 b2 : Nat) : Option (Nat × Nat) :=
  let d := ((b0 &&& 255) ||| ((b1 &&& 255) <<< 8)) ||| ((b2 &&& 255) <<< 16)
  let c0 := d &&& 4095
  let c1 := d >>> 12
  if c0 < MLKEM_Q ∧ c1 < MLKEM_Q then some (c0, c1) else none

def polyDecode12Aux (data : List Nat) (pos : Nat) : Nat → Option (List Nat)
  | 0 => some []
  | n + 1 =>
      match decode12PairBytes (getD data pos 0) (getD data (pos + 1) 0)
        (getD data (pos + 2) 0) with
      | none => none
      | some p =>
          match polyDecode12Aux data (pos + 3) n with
          | none => none
          | some rest => some (p.1 :: p.2 :: rest)

def polyDecode12 (data : List Nat) (offset : Nat) : Option (List Nat) :=
  if offset + 384 > data.length then none
  else polyDecode12Aux data offset 128

theorem encode12Pair_length (a b : Nat) : (encode12Pair a b).length = 3 := rfl

theorem encode12Pair_lt (a b x : Nat) (hx : x ∈ encode12Pair a b) : x < 256 := by
  unfold encode12Pair at hx
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
  rcases hx with rfl | rfl | rfl
  · exact and255_lt _
  · exact and255_lt _
  · exact and255_lt _

theorem polyEncode12_length : ∀ f : List Nat,
    (polyEncode12 f).length = 3 * (f.length / 2) := by
  have H : ∀ n, ∀ f : List Nat, f.length = n →
      (polyEncode12 f).length = 3 * (f.length / 2) := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
        intro f hlen
        match f with
        | [] => simp [polyEncode12]
        | [a] => simp [polyEncode12]
        | a :: b :: rest =>
            simp only [polyEncode12, List.length_append, encode12Pair_length]
            have hlt : rest.length < n := by simp at hlen; omega
            have hrec := ih rest.length hlt rest rfl
            rw [hrec]
            have hflen : (a :: b :: rest).length = rest.length + 2 := by simp
            rw [hflen, Nat.add_div_right _ (by decide)]
            rw [Nat.mul_add, Nat.mul_one]
            omega
  intro f
  exact H f.length f rfl

theorem polyEncode12_bytes_ok : ∀ f : List Nat, BytesOk (polyEncode12 f) := by
  have H : ∀ n, ∀ f : List Nat, f.length = n → BytesOk (polyEncode12 f) := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
        intro f hlen
        match f with
        | [] => intro x hx; cases hx
        | [a] => intro x hx; cases hx
        | a :: b :: rest =>
            intro x hx
            simp only [polyEncode12, List.mem_append] at hx
            rcases hx with hx | hx
            · exact encode12Pair_lt a b x hx
            · have hlt : rest.length < n := by simp at hlen; omega
              exact ih rest.length hlt rest rfl x hx
  intro f
  exact H f.length f rfl

/-- `encode12X a b = a + b * 4096` for 12-bit inputs. -/
theorem encode12X_eq (a b : Nat) (ha : a < 2 ^ 12) (hb : b < 2 ^ 12) :
    encode12X a b = a + b * 4096 := by
  have h := Nat.shiftLeft_add_eq_or_of_lt (b := a) (i := 12) ha b
  have hor : encode12X a b = a + (b <<< 12) := by
    unfold encode12X
    rw [Nat.or_comm, h.symm, Nat.add_comm]
  rw [hor, Nat.shiftLeft_eq b 12, show (2 : Nat) ^ 12 = 4096 by decide]

theorem encode12X_lt_24 (a b : Nat) (ha : a < 2 ^ 12) (hb : b < 2 ^ 12) :
    encode12X a b < 2 ^ 24 := by
  rw [encode12X_eq a b ha hb]
  have hb4 : b * 4096 < 4096 * 4096 := by
    apply Nat.mul_lt_mul_of_pos_right _ (by decide : 0 < 4096)
    omega
  have h24 : (2 : Nat) ^ 24 = 4096 * 4096 := by decide
  rw [h24]
  omega

theorem encode12X_low12 (a b : Nat) (ha : a < 2 ^ 12) (hb : b < 2 ^ 12) :
    encode12X a b &&& 4095 = a := by
  rw [encode12X_eq a b ha hb]
  have h4095 : (4095 : Nat) = 2 ^ 12 - 1 := by decide
  rw [h4095, Nat.and_two_pow_sub_one_eq_mod]
  have h4096 : (4096 : Nat) = 2 ^ 12 := by decide
  rw [← h4096]
  rw [Nat.add_mul_mod_self_right]
  exact Nat.mod_eq_of_lt (by omega : a < 4096)

theorem encode12X_high12 (a b : Nat) (ha : a < 2 ^ 12) (hb : b < 2 ^ 12) :
    encode12X a b >>> 12 = b := by
  rw [encode12X_eq a b ha hb, Nat.shiftRight_eq_div_pow, show (2 : Nat) ^ 12 = 4096 by decide]
  have h : a + b * 4096 = a + 4096 * b := by rw [Nat.mul_comm b 4096]
  rw [h, Nat.add_mul_div_left a b (by decide : 0 < 4096)]
  have haz : a / 4096 = 0 := Nat.div_eq_of_lt (by omega : a < 4096)
  rw [haz, Nat.zero_add]

theorem getD_encode12Pair_0 (a b : Nat) :
    getD (encode12Pair a b) 0 0 = encode12X a b &&& 255 := rfl
theorem getD_encode12Pair_1 (a b : Nat) :
    getD (encode12Pair a b) 1 0 = (encode12X a b >>> 8) &&& 255 := rfl
theorem getD_encode12Pair_2 (a b : Nat) :
    getD (encode12Pair a b) 2 0 = (encode12X a b >>> 16) &&& 255 := rfl

theorem decode12PairBytes_encode12Pair (a b : Nat) (ha : a < MLKEM_Q) (hb : b < MLKEM_Q) :
    decode12PairBytes (getD (encode12Pair a b) 0 0)
      (getD (encode12Pair a b) 1 0) (getD (encode12Pair a b) 2 0) = some (a, b) := by
  have ha12 : a < 2 ^ 12 := by
    have hQval : MLKEM_Q = 3329 := rfl
    omega
  have hb12 : b < 2 ^ 12 := by
    have hQval : MLKEM_Q = 3329 := rfl
    omega
  have hxlt := encode12X_lt_24 a b ha12 hb12
  unfold decode12PairBytes
  rw [getD_encode12Pair_0, getD_encode12Pair_1, getD_encode12Pair_2]
  dsimp only
  rw [and255_idem, and255_idem, and255_idem]
  have hd : (((encode12X a b &&& 255) ||| (((encode12X a b >>> 8) &&& 255) <<< 8)) |||
      (((encode12X a b >>> 16) &&& 255) <<< 16)) = encode12X a b :=
    decode24_eq (encode12X a b) hxlt
  rw [hd, encode12X_low12 a b ha12 hb12, encode12X_high12 a b ha12 hb12]
  simp [ha, hb]

theorem decode12PairBytes_reject_low : decode12PairBytes 1 13 0 = none := by decide
theorem decode12PairBytes_reject_high : decode12PairBytes 0 16 208 = none := by decide

theorem decode12PairBytes_some_lt {b0 b1 b2 a b : Nat}
    (h : decode12PairBytes b0 b1 b2 = some (a, b)) :
    a < MLKEM_Q ∧ b < MLKEM_Q := by
  unfold decode12PairBytes at h
  dsimp only at h
  split at h
  · rename_i hc
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨rfl, rfl⟩
    exact hc
  · cases h

/-- Lookup into an encoded pair followed by arbitrary tail bytes. -/
theorem getD_encode12Pair_append (a b : Nat) (rest : List Nat) :
    getD (encode12Pair a b ++ rest) 0 0 = getD (encode12Pair a b) 0 0 ∧
    getD (encode12Pair a b ++ rest) 1 0 = getD (encode12Pair a b) 1 0 ∧
    getD (encode12Pair a b ++ rest) 2 0 = getD (encode12Pair a b) 2 0 := by
  unfold encode12Pair
  exact ⟨rfl, rfl, rfl⟩

theorem polyDecode12Aux_encodeFrom :
    ∀ (f : List Nat) (pre : List Nat), (∀ x ∈ f, x < MLKEM_Q) →
      f.length % 2 = 0 →
      polyDecode12Aux (pre ++ polyEncode12 f) pre.length (f.length / 2) = some f := by
  have H : ∀ n, ∀ (f : List Nat) (pre : List Nat), f.length = n →
      (∀ x ∈ f, x < MLKEM_Q) → f.length % 2 = 0 →
      polyDecode12Aux (pre ++ polyEncode12 f) pre.length (f.length / 2) = some f := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
        intro f pre hlen hf hpar
        match f with
        | [] => rfl
        | [a] =>
            simp [List.length] at hpar
        | a :: b :: bs =>
            have hbnds : a < MLKEM_Q ∧ b < MLKEM_Q ∧ (∀ x ∈ bs, x < MLKEM_Q) := by
              refine ⟨hf a (by simp), hf b (by simp), ?_⟩
              intro x hx; exact hf x (by simp [hx])
            have hbslen : bs.length % 2 = 0 := by
              simp only [List.length_cons] at hpar
              omega
            have hlt : bs.length < n := by simp at hlen; omega
            have hn : (a :: b :: bs).length / 2 = bs.length / 2 + 1 := by
              simp only [List.length_cons]
              rw [show bs.length + 1 + 1 = bs.length + 2 by omega,
                Nat.add_div_right _ (by decide)]
            rw [hn]
            have hpe : polyEncode12 (a :: b :: bs) = encode12Pair a b ++ polyEncode12 bs := rfl
            rw [hpe]
            have hg0 : getD (pre ++ (encode12Pair a b ++ polyEncode12 bs)) pre.length 0 =
                getD (encode12Pair a b) 0 0 := by
              have h := getD_append_right pre (encode12Pair a b ++ polyEncode12 bs) 0 0
              rw [Nat.add_zero] at h
              rw [h]
              exact (getD_encode12Pair_append a b (polyEncode12 bs)).1
            have hg1 : getD (pre ++ (encode12Pair a b ++ polyEncode12 bs)) (pre.length + 1) 0 =
                getD (encode12Pair a b) 1 0 := by
              have h := getD_append_right pre (encode12Pair a b ++ polyEncode12 bs) 1 0
              rw [h]
              exact (getD_encode12Pair_append a b (polyEncode12 bs)).2.1
            have hg2 : getD (pre ++ (encode12Pair a b ++ polyEncode12 bs)) (pre.length + 2) 0 =
                getD (encode12Pair a b) 2 0 := by
              have h := getD_append_right pre (encode12Pair a b ++ polyEncode12 bs) 2 0
              rw [h]
              exact (getD_encode12Pair_append a b (polyEncode12 bs)).2.2
            simp only [polyDecode12Aux]
            rw [hg0, hg1, hg2, decode12PairBytes_encode12Pair a b hbnds.1 hbnds.2.1]
            simp only
            have hrec := ih bs.length hlt bs (pre ++ encode12Pair a b) rfl hbnds.2.2 hbslen
            have hprelen : pre.length + 3 = (pre ++ encode12Pair a b).length := by
              simp [encode12Pair_length]
            have hassoc : pre ++ (encode12Pair a b ++ polyEncode12 bs) =
                (pre ++ encode12Pair a b) ++ polyEncode12 bs :=
              (List.append_assoc pre (encode12Pair a b) (polyEncode12 bs)).symm
            rw [hassoc, hprelen, hrec]
  intro f pre hf hpar
  exact H f.length f pre rfl hf hpar

/-- `mlkem_poly_decode12` on an encoded polynomial recovers the coefficients. -/
theorem polyDecode12_encode12 (f : List Nat) (hf : ∀ x ∈ f, x < MLKEM_Q)
    (hlen : f.length = 256) :
    polyDecode12 (polyEncode12 f) 0 = some f := by
  unfold polyDecode12
  have hbytes : (polyEncode12 f).length = 384 := by
    rw [polyEncode12_length, hlen]
  have hnot : ¬ (0 + 384 > (polyEncode12 f).length) := by omega
  rw [if_neg hnot]
  have h := polyDecode12Aux_encodeFrom f [] hf (by rw [hlen])
  rw [hlen] at h
  simpa using h

/-- Decoder success length: `polyDecode12Aux` returns exactly `2*n` entries. -/
theorem polyDecode12Aux_some_length (data : List Nat) :
    ∀ (n pos : Nat) (out : List Nat),
      polyDecode12Aux data pos n = some out → out.length = 2 * n := by
  intro n
  induction n with
  | zero =>
      intro pos out h
      simp only [polyDecode12Aux, Option.some.injEq] at h
      subst h
      rfl
  | succ n ih =>
      intro pos out h
      simp only [polyDecode12Aux] at h
      split at h
      · cases h
      · rename_i p hp
        split at h
        · cases h
        · rename_i rest hrest
          simp only [Option.some.injEq] at h
          subst h
          have hlen := ih (pos + 3) rest hrest
          simp only [List.length_cons, hlen]
          omega

theorem polyDecode12_some_length {data : List Nat} {offset : Nat} {out : List Nat}
    (h : polyDecode12 data offset = some out) : out.length = 256 := by
  unfold polyDecode12 at h
  split at h
  · cases h
  · have hlen := polyDecode12Aux_some_length data 128 offset out h
    simpa using hlen

theorem polyDecode12Aux_some_lt (data : List Nat) :
    ∀ (n pos : Nat) (out : List Nat),
      polyDecode12Aux data pos n = some out → ∀ x ∈ out, x < MLKEM_Q := by
  intro n
  induction n with
  | zero =>
      intro pos out h x hx
      simp only [polyDecode12Aux, Option.some.injEq] at h
      subst h
      cases hx
  | succ n ih =>
      intro pos out h x hx
      simp only [polyDecode12Aux] at h
      split at h
      · cases h
      · rename_i p hp
        split at h
        · cases h
        · rename_i rest hrest
          simp only [Option.some.injEq] at h
          subst h
          simp only [List.mem_cons] at hx
          rcases hx with rfl | rfl | hx
          · exact (decode12PairBytes_some_lt hp).1
          · exact (decode12PairBytes_some_lt hp).2
          · exact ih (pos + 3) rest hrest x hx

theorem polyDecode12_some_lt (data : List Nat) (offset : Nat) (out : List Nat)
    (h : polyDecode12 data offset = some out) : ∀ x ∈ out, x < MLKEM_Q := by
  unfold polyDecode12 at h
  split at h
  · cases h
  · exact polyDecode12Aux_some_lt data 128 offset out h

theorem polyDecode12_some_imp_len {data : List Nat} {offset : Nat} {out : List Nat}
    (h : polyDecode12 data offset = some out) : offset + 384 ≤ data.length := by
  unfold polyDecode12 at h
  by_cases hc : offset + 384 > data.length
  · rw [if_pos hc] at h; cases h
  · omega

/-! ## 7. Generic bit-level coefficient packing (`mlkem_comp_encode` / `mlkem_comp_decode`) -/

/-- Low-to-high bit extraction of a `d`-bit coefficient. -/
def coeffBits (c d : Nat) : List Nat :=
  (List.range d).map (fun j => (c >>> j) &&& 1)

theorem coeffBits_length (c d : Nat) : (coeffBits c d).length = d := by
  unfold coeffBits
  simp [List.length_range]

theorem coeffBits_lt (c d j x : Nat) (hx : x ∈ coeffBits c d) : x < 2 := by
  unfold coeffBits at hx
  simp only [List.mem_map, List.mem_range] at hx
  rcases hx with ⟨k, _, rfl⟩
  exact andOne_lt_two _

theorem flatMap_len_const {α : Type} :
    ∀ (xs : List α) (f : α → List Nat) (k : Nat),
      (∀ x ∈ xs, (f x).length = k) → (xs.flatMap f).length = k * xs.length := by
  intro xs
  induction xs with
  | nil => intro f k _; rfl
  | cons x xs ih =>
      intro f k h
      simp only [List.flatMap_cons, List.length_append, List.length_cons]
      have hx := h x (by simp)
      have htl := ih f k (fun y hy => h y (by simp [hy]))
      rw [hx, htl, Nat.mul_add, Nat.mul_one]
      omega

/-- Sum-of-bits byte packer for 8 bits at positions `8*b .. 8*b+7`. -/
def packedByteFromBits (bits : List Nat) (b : Nat) : Nat :=
  (getD bits (8 * b) 0 &&& 1) +
  (getD bits (8 * b + 1) 0 &&& 1) * 2 +
  (getD bits (8 * b + 2) 0 &&& 1) * 4 +
  (getD bits (8 * b + 3) 0 &&& 1) * 8 +
  (getD bits (8 * b + 4) 0 &&& 1) * 16 +
  (getD bits (8 * b + 5) 0 &&& 1) * 32 +
  (getD bits (8 * b + 6) 0 &&& 1) * 64 +
  (getD bits (8 * b + 7) 0 &&& 1) * 128

theorem packedByteFromBits_lt (bits : List Nat) (b : Nat) :
    packedByteFromBits bits b < 256 := by
  unfold packedByteFromBits
  have h0 := andOne_lt_two (getD bits (8 * b) 0)
  have h1 := andOne_lt_two (getD bits (8 * b + 1) 0)
  have h2 := andOne_lt_two (getD bits (8 * b + 2) 0)
  have h3 := andOne_lt_two (getD bits (8 * b + 3) 0)
  have h4 := andOne_lt_two (getD bits (8 * b + 4) 0)
  have h5 := andOne_lt_two (getD bits (8 * b + 5) 0)
  have h6 := andOne_lt_two (getD bits (8 * b + 6) 0)
  have h7 := andOne_lt_two (getD bits (8 * b + 7) 0)
  omega

def bitsToBytes (bits : List Nat) : List Nat :=
  (List.range (bits.length / 8)).map (fun b => packedByteFromBits bits b)

theorem bitsToBytes_length (bits : List Nat) :
    (bitsToBytes bits).length = bits.length / 8 := by
  unfold bitsToBytes
  simp [List.length_range]

theorem bitsToBytes_bytes_ok (bits : List Nat) : BytesOk (bitsToBytes bits) := by
  intro x hx
  unfold bitsToBytes at hx
  simp only [List.mem_map] at hx
  rcases hx with ⟨b, _, rfl⟩
  exact packedByteFromBits_lt bits b

/-- Bitstream produced by `mlkem_comp_encode` before byte grouping. -/
def polyBits (f : List Nat) (d : Nat) : List Nat :=
  f.flatMap (fun x => coeffBits (compress x d) d)

theorem polyBits_length (f : List Nat) (d : Nat) :
    (polyBits f d).length = d * f.length := by
  unfold polyBits
  rw [flatMap_len_const f (fun x => coeffBits (compress x d) d) d
    (fun x _ => coeffBits_length _ d)]

/-- Byte-level model of `mlkem_comp_encode` for any coefficient list. -/
def compEncode (f : List Nat) (d : Nat) : List Nat :=
  bitsToBytes (polyBits f d)

theorem compEncode_length (f : List Nat) (d : Nat) (hlen : f.length = 256) :
    (compEncode f d).length = 32 * d := by
  unfold compEncode
  rw [bitsToBytes_length, polyBits_length, hlen]
  have hmul : d * 256 = 32 * d * 8 := by omega
  rw [hmul, Nat.mul_div_cancel _ (by decide : 0 < 8)]

theorem compEncode_bytes_ok (f : List Nat) (d : Nat) : BytesOk (compEncode f d) :=
  bitsToBytes_bytes_ok (polyBits f d)

/-- Single bit at a global bit position of a packed byte stream. -/
def packedBitAt (data : List Nat) (bitPos : Nat) : Nat :=
  (getD data (bitPos / 8) 0 >>> (bitPos % 8)) &&& 1

theorem packedBitAt_lt (data : List Nat) (bitPos : Nat) : packedBitAt data bitPos < 2 :=
  andOne_lt_two _

/-- Assemble a `d`-bit integer from `bits 0 .. bits (d-1)`. -/
def assembleBits (bits : Nat → Nat) : Nat → Nat
  | 0 => 0
  | d + 1 => assembleBits bits d ||| ((bits d &&& 1) <<< d)

theorem assembleBits_lt (bits : Nat → Nat) (hd : ∀ j < d, bits j < 2) :
    assembleBits bits d < 2 ^ d := by
  induction d with
  | zero => simp [assembleBits]
  | succ d ih =>
      unfold assembleBits
      have hacc : assembleBits bits d < 2 ^ d :=
        ih (fun j hj => hd j (by omega))
      have hb : bits d < 2 := hd d (by omega)
      have hb01 : bits d &&& 1 < 2 := andOne_lt_two (bits d)
      have hshift : (bits d &&& 1) <<< d < 2 ^ (d + 1) := by
        have h1 : (bits d &&& 1) <<< d ≤ 1 <<< d := by
          rw [Nat.shiftLeft_eq, Nat.shiftLeft_eq]
          exact Nat.mul_le_mul_right (2 ^ d) (by omega)
        have h2 : (1 <<< d) < 2 ^ (d + 1) := by
          rw [one_shiftLeft_eq, Nat.pow_succ]
          have hpos := Nat.two_pow_pos d
          have hlt : 2 ^ d * 1 < 2 ^ d * 2 :=
            Nat.mul_lt_mul_of_pos_left (by decide : 1 < 2) hpos
          simpa using hlt
        omega
      apply Nat.or_lt_two_pow
      · exact Nat.lt_of_lt_of_le hacc (Nat.pow_le_pow_right (by decide : 0 < 2) (by omega))
      · exact hshift

/-- Extract coefficient `i` from packed bytes starting at byte `offset`. -/
def decodeCoeff (data : List Nat) (offset d i : Nat) : Nat :=
  assembleBits (fun j => packedBitAt data (8 * offset + i * d + j)) d

theorem decodeCoeff_lt (data : List Nat) (offset d i : Nat) :
    decodeCoeff data offset d i < 2 ^ d := by
  unfold decodeCoeff
  apply assembleBits_lt
  intro j hj
  exact packedBitAt_lt data _

/-- Model of `mlkem_comp_decode`: length gate then 256 decompressed
    coefficients; insufficient bytes return `none`. -/
def compDecode (data : List Nat) (offset d : Nat) : Option (List Nat) :=
  if offset + 32 * d > data.length then none
  else
    some ((List.range 256).map (fun i => decompress (decodeCoeff data offset d i) d))

theorem compDecode_none_of_short {data : List Nat} {offset d : Nat}
    (h : data.length < offset + 32 * d) : compDecode data offset d = none := by
  unfold compDecode
  have hgt : offset + 32 * d > data.length := h
  simp [hgt]

theorem compDecode_some_length {data : List Nat} {offset d : Nat} {out : List Nat}
    (h : compDecode data offset d = some out) : out.length = 256 := by
  unfold compDecode at h
  split at h
  · cases h
  · simp only [Option.some.injEq] at h
    subst h
    simp [List.length_range]

theorem compDecode_some_lt {data : List Nat} {offset d : Nat} {out : List Nat}
    (h : compDecode data offset d = some out) (hd1 : 1 ≤ d) (hdQ : 2 ^ d < MLKEM_Q) :
    ∀ x ∈ out, x < MLKEM_Q := by
  unfold compDecode at h
  split at h
  · cases h
  · simp only [Option.some.injEq] at h
    subst h
    intro x hx
    simp only [List.mem_map, List.mem_range] at hx
    rcases hx with ⟨i, _, rfl⟩
    exact decompress_lt_q (decodeCoeff data offset d i) d
      (decodeCoeff_lt data offset d i) hdQ

theorem compDecode_some_imp_len {data : List Nat} {offset d : Nat} {out : List Nat}
    (h : compDecode data offset d = some out) : offset + 32 * d ≤ data.length := by
  unfold compDecode at h
  by_cases hc : offset + 32 * d > data.length
  · simp [hc] at h
  · omega

/-- Concrete `d = 1` example: packing the 0/1 message coefficients leaves
    the bits in the low-to-high byte order. -/
theorem compress_zero_one : compress 0 1 = 0 ∧ compress 1665 1 = 1 := by decide

/-! ## 8. Sampling, parsing and validation helpers -/

/-- Slice `[start, stop)` with length contract. -/
def slice (xs : List Nat) (start stop : Nat) : List Nat :=
  (xs.drop start).take (stop - start)

theorem slice_length {xs : List Nat} {start stop : Nat}
    (hs : start ≤ stop) (hstop : stop ≤ xs.length) :
    (slice xs start stop).length = stop - start := by
  unfold slice
  rw [List.length_take]
  have hdrop : (xs.drop start).length = xs.length - start := List.length_drop
  have hle : stop - start ≤ (xs.drop start).length := by omega
  rw [Nat.min_eq_left hle]

/-- `mlkem_message_to_poly`: one message bit per coefficient (0 or 1665). -/
def messageToPoly (m : List Nat) : List Nat :=
  (List.range 256).map (fun i =>
    let byteVal := getD m (i / 8) 0 &&& 255
    if ((byteVal >>> (i % 8)) &&& 1) ≠ 0 then 1665 else 0)

theorem messageToPoly_length (m : List Nat) : (messageToPoly m).length = 256 := by
  unfold messageToPoly
  simp [List.length_range]

theorem messageToPoly_bound (m : List Nat) :
    ∀ x ∈ messageToPoly m, x < MLKEM_Q := by
  intro x hx
  unfold messageToPoly at hx
  simp only [List.mem_map, List.mem_range] at hx
  rcases hx with ⟨i, _, rfl⟩
  split <;> decide

/-- `mlkem_poly_to_message`: 1-bit compression per coefficient. -/
def polyToMessage (p : List Nat) : List Nat := compEncode p 1

theorem polyToMessage_bytes_ok (p : List Nat) : BytesOk (polyToMessage p) :=
  compEncode_bytes_ok p 1

theorem polyToMessage_length (p : List Nat) (hp : p.length = 256) :
    (polyToMessage p).length = 32 := by
  unfold polyToMessage
  rw [compEncode_length p 1 hp]

/-- Centered binomial distribution pair from one byte (eta = 2). -/
def cbdPair (b : Nat) : Nat × Nat :=
  let b0 := b &&& 1
  let b1 := (b >>> 1) &&& 1
  let b2 := (b >>> 2) &&& 1
  let b3 := (b >>> 3) &&& 1
  let b4 := (b >>> 4) &&& 1
  let b5 := (b >>> 5) &&& 1
  let b6 := (b >>> 6) &&& 1
  let b7 := (b >>> 7) &&& 1
  (modSub (b0 + b1) (b2 + b3), modSub (b4 + b5) (b6 + b7))

theorem cbdPair_fst_lt (b : Nat) : (cbdPair b).1 < MLKEM_Q := by
  unfold cbdPair
  dsimp only
  apply modSub_lt
  · have h0 := andOne_lt_two b
    have h1 := andOne_lt_two (b >>> 1)
    rw [show MLKEM_Q = 3329 from rfl]
    omega
  · have h2 := andOne_lt_two (b >>> 2)
    have h3 := andOne_lt_two (b >>> 3)
    rw [show MLKEM_Q = 3329 from rfl]
    omega

theorem cbdPair_snd_lt (b : Nat) : (cbdPair b).2 < MLKEM_Q := by
  unfold cbdPair
  dsimp only
  apply modSub_lt
  · have h4 := andOne_lt_two (b >>> 4)
    have h5 := andOne_lt_two (b >>> 5)
    rw [show MLKEM_Q = 3329 from rfl]
    omega
  · have h6 := andOne_lt_two (b >>> 6)
    have h7 := andOne_lt_two (b >>> 7)
    rw [show MLKEM_Q = 3329 from rfl]
    omega

theorem cbdPair_examples :
    cbdPair 0 = (0, 0) ∧ cbdPair 3 = (2, 0) ∧ cbdPair 4 = (3328, 0) := by
  decide

def cbdPairFst (b : Nat) : Nat := (cbdPair b).1
def cbdPairSnd (b : Nat) : Nat := (cbdPair b).2

def sampleCBDPoly (stream : List Nat) : List Nat :=
  (List.range 128).flatMap (fun k =>
    [cbdPairFst (getD stream k 0), cbdPairSnd (getD stream k 0)])

/-- Source PRF input `sigma || nonce` with `nonce` masked to one byte. -/
def prfInput (sigma : List Nat) (nonce : Nat) : List Nat :=
  sigma ++ [nonce &&& 255]

/-- Source XOF seed input `rho || ii || jj` with both indices byte-masked. -/
def xofInput (rho : List Nat) (ii jj : Nat) : List Nat :=
  rho ++ [ii &&& 255, jj &&& 255]

theorem prfInput_length (sigma : List Nat) (nonce : Nat) :
    (prfInput sigma nonce).length = sigma.length + 1 := by
  unfold prfInput; simp

theorem xofInput_length (rho : List Nat) (ii jj : Nat) :
    (xofInput rho ii jj).length = rho.length + 2 := by
  unfold xofInput; simp

theorem prfInput_last (sigma : List Nat) (nonce : Nat) :
    getD (prfInput sigma nonce) sigma.length 0 = nonce &&& 255 := by
  unfold prfInput
  have h := getD_append_right sigma [nonce &&& 255] 0 0
  -- getD (sigma ++ [..]) (sigma.length + 0) 0 = getD [..] 0 0
  simp only [Nat.add_zero] at h
  rw [h]
  rfl

theorem xofInput_ii (rho : List Nat) (ii jj : Nat) :
    getD (xofInput rho ii jj) rho.length 0 = ii &&& 255 := by
  unfold xofInput
  have h := getD_append_right rho [ii &&& 255, jj &&& 255] 0 0
  simp only [Nat.add_zero] at h
  rw [h]; rfl

theorem xofInput_jj (rho : List Nat) (ii jj : Nat) :
    getD (xofInput rho ii jj) (rho.length + 1) 0 = jj &&& 255 := by
  unfold xofInput
  have h := getD_append_right rho [ii &&& 255, jj &&& 255] 1 0
  rw [h]; rfl

theorem sampleCBDPoly_length (stream : List Nat) :
    (sampleCBDPoly stream).length = 256 := by
  unfold sampleCBDPoly
  rw [flatMap_pair_length]
  simp [List.length_range]

theorem sampleCBDPoly_bound (stream : List Nat) :
    ∀ x ∈ sampleCBDPoly stream, x < MLKEM_Q := by
  intro x hx
  unfold sampleCBDPoly at hx
  simp only [List.mem_flatMap, List.mem_range, List.mem_cons, List.not_mem_nil,
    or_false] at hx
  rcases hx with ⟨k, _, hx | hx⟩
  · rw [hx]; exact cbdPair_fst_lt _
  · rw [hx]; exact cbdPair_snd_lt _

/-- Parse 3 bytes into two 12-bit candidate coefficients (FIPS 203 sample). -/
def sampleNTTPair (b0 b1 b2 : Nat) : Nat × Nat :=
  let b0' := b0 &&& 255
  let b1' := b1 &&& 255
  let b2' := b2 &&& 255
  let d1 := b0' ||| ((b1' &&& 15) <<< 8)
  let d2 := (b1' >>> 4) ||| (b2' <<< 4)
  (d1, d2)

theorem and15_lt (x : Nat) : (x &&& 15) < 16 := by
  have h : (15 : Nat) = 2^4 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod]
  have hp : (0 : Nat) < 2^4 := by decide
  have := Nat.mod_lt x hp
  have h16 : (2 : Nat)^4 = 16 := by decide
  rw [h16] at this
  exact this

theorem sampleNTTPair_bounds (b0 b1 b2 : Nat) :
    (sampleNTTPair b0 b1 b2).1 < 4096 ∧ (sampleNTTPair b0 b1 b2).2 < 4096 := by
  unfold sampleNTTPair
  dsimp only
  have hb0 := and255_lt b0
  have hb1 := and255_lt b1
  have hb2 := and255_lt b2
  constructor
  · have h0 : (b0 &&& 255) < 2 ^ 12 := by
      rw [show (2 : Nat)^12 = 4096 by decide]; omega
    have hx : ((b1 &&& 255) &&& 15) < 16 := and15_lt _
    have h1 : (((b1 &&& 255) &&& 15) <<< 8) < 2 ^ 12 := by
      rw [Nat.shiftLeft_eq, show (2 : Nat)^12 = 16 * 256 by decide]
      have hm := Nat.mul_lt_mul_of_pos_right hx (by decide : 0 < 256)
      simpa using hm
    apply Nat.or_lt_two_pow h0 h1
  · have hd2a : ((b1 &&& 255) >>> 4) < 2 ^ 12 := by
      rw [Nat.shiftRight_eq_div_pow, show (2 : Nat)^4 = 16 by decide,
        show (2 : Nat)^12 = 4096 by decide]
      rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 16)]
      omega
    have hd2b : ((b2 &&& 255) <<< 4) < 2 ^ 12 := by
      rw [Nat.shiftLeft_eq, show (2 : Nat)^4 = 16 by decide,
        show (2 : Nat)^12 = 4096 by decide]
      have hm := Nat.mul_lt_mul_of_pos_right hb2 (by decide : 0 < 16)
      simpa using hm
    apply Nat.or_lt_two_pow hd2a hd2b

theorem sampleNTTPair_examples :
    sampleNTTPair 17 0 0 = (17, 0) ∧ sampleNTTPair 255 15 0 = (4095, 0) := by
  decide

/-- Rejection-sampling loop of `mlkem_sample_ntt`, expanded so the two
    acceptance tests and the early stop at 256 coefficients are explicit. -/
def sampleNTTFrom : List Nat → List Nat → Option (List Nat)
  | b0 :: b1 :: b2 :: rest, acc =>
      if (sampleNTTPair b0 b1 b2).1 < MLKEM_Q then
        if (acc ++ [(sampleNTTPair b0 b1 b2).1]).length = 256 then
          some (acc ++ [(sampleNTTPair b0 b1 b2).1])
        else if (sampleNTTPair b0 b1 b2).2 < MLKEM_Q then
          if (acc ++ [(sampleNTTPair b0 b1 b2).1] ++ [(sampleNTTPair b0 b1 b2).2]).length = 256 then
            some (acc ++ [(sampleNTTPair b0 b1 b2).1] ++ [(sampleNTTPair b0 b1 b2).2])
          else
            sampleNTTFrom rest (acc ++ [(sampleNTTPair b0 b1 b2).1] ++ [(sampleNTTPair b0 b1 b2).2])
        else
          sampleNTTFrom rest (acc ++ [(sampleNTTPair b0 b1 b2).1])
      else if (sampleNTTPair b0 b1 b2).2 < MLKEM_Q then
        if (acc ++ [(sampleNTTPair b0 b1 b2).2]).length = 256 then
          some (acc ++ [(sampleNTTPair b0 b1 b2).2])
        else sampleNTTFrom rest (acc ++ [(sampleNTTPair b0 b1 b2).2])
      else sampleNTTFrom rest acc
  | _, _ => none

theorem sampleNTTFrom_props (stream : List Nat) :
    ∀ acc, (∀ x ∈ acc, x < MLKEM_Q) → acc.length ≤ 255 →
      match sampleNTTFrom stream acc with
      | none => True
      | some out => out.length = 256 ∧ ∀ x ∈ out, x < MLKEM_Q := by
  have H : ∀ n, ∀ (stream acc : List Nat), stream.length = n →
      (∀ x ∈ acc, x < MLKEM_Q) → acc.length ≤ 255 →
        match sampleNTTFrom stream acc with
        | none => True
        | some out => out.length = 256 ∧ ∀ x ∈ out, x < MLKEM_Q := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
        intro stream acc hlen haccQ haccLen
        match stream with
        | [] => simp [sampleNTTFrom]
        | [b0] => simp [sampleNTTFrom]
        | [b0, b1] => simp [sampleNTTFrom]
        | b0 :: b1 :: b2 :: rest =>
            have hp := sampleNTTPair_bounds b0 b1 b2
            have hrest : rest.length < n := by simp at hlen; omega
            simp only [sampleNTTFrom]
            by_cases h1 : (sampleNTTPair b0 b1 b2).1 < MLKEM_Q
            · rw [if_pos h1]
              by_cases hlen1 : (acc ++ [(sampleNTTPair b0 b1 b2).1]).length = 256
              · rw [if_pos hlen1]
                refine ⟨hlen1, ?_⟩
                · intro x hx
                  simp only [List.mem_append, List.mem_cons, List.not_mem_nil, or_false] at hx
                  rcases hx with hx | rfl
                  · exact haccQ x hx
                  · exact h1
              · rw [if_neg hlen1]
                by_cases h2 : (sampleNTTPair b0 b1 b2).2 < MLKEM_Q
                · rw [if_pos h2]
                  by_cases hlen2 :
                      (acc ++ [(sampleNTTPair b0 b1 b2).1] ++
                        [(sampleNTTPair b0 b1 b2).2]).length = 256
                  · rw [if_pos hlen2]
                    refine ⟨hlen2, ?_⟩
                    · intro x hx
                      simp only [List.mem_append, List.mem_cons, List.not_mem_nil,
                        or_false] at hx
                      rcases hx with (hx | rfl) | rfl
                      · exact haccQ x hx
                      · exact h1
                      · exact h2
                  · rw [if_neg hlen2]
                    have hle1 : (acc ++ [(sampleNTTPair b0 b1 b2).1]).length ≤ 256 := by
                      simp only [List.length_append, List.length_cons, List.length_nil,
                        Nat.add_zero]
                      omega
                    have hlt1 : (acc ++ [(sampleNTTPair b0 b1 b2).1]).length < 256 := by omega
                    have hacc254 : acc.length ≤ 254 := by
                      have hh := hlt1
                      simp only [List.length_append, List.length_cons, List.length_nil,
                        Nat.add_zero] at hh
                      omega
                    have hle2 : (acc ++ [(sampleNTTPair b0 b1 b2).1] ++
                        [(sampleNTTPair b0 b1 b2).2]).length ≤ 256 := by
                      simp only [List.length_append, List.length_cons, List.length_nil,
                        Nat.add_zero]
                      omega
                    have hlt2 : (acc ++ [(sampleNTTPair b0 b1 b2).1] ++
                        [(sampleNTTPair b0 b1 b2).2]).length < 256 := by omega
                    apply ih rest.length hrest rest
                      (acc ++ [(sampleNTTPair b0 b1 b2).1] ++
                        [(sampleNTTPair b0 b1 b2).2]) rfl
                    · intro x hx
                      simp only [List.mem_append, List.mem_cons, List.not_mem_nil,
                        or_false] at hx
                      rcases hx with (hx | rfl) | rfl
                      · exact haccQ x hx
                      · exact h1
                      · exact h2
                    · omega
                · rw [if_neg h2]
                  have hle1 : (acc ++ [(sampleNTTPair b0 b1 b2).1]).length ≤ 256 := by
                    simp only [List.length_append, List.length_cons, List.length_nil,
                      Nat.add_zero]
                    omega
                  have hlt1 : (acc ++ [(sampleNTTPair b0 b1 b2).1]).length < 256 := by omega
                  apply ih rest.length hrest rest
                    (acc ++ [(sampleNTTPair b0 b1 b2).1]) rfl
                  · intro x hx
                    simp only [List.mem_append, List.mem_cons, List.not_mem_nil,
                      or_false] at hx
                    rcases hx with hx | rfl
                    · exact haccQ x hx
                    · exact h1
                  · omega
            · rw [if_neg h1]
              by_cases h2 : (sampleNTTPair b0 b1 b2).2 < MLKEM_Q
              · rw [if_pos h2]
                by_cases hlen2 :
                    (acc ++ [(sampleNTTPair b0 b1 b2).2]).length = 256
                · rw [if_pos hlen2]
                  refine ⟨hlen2, ?_⟩
                  · intro x hx
                    simp only [List.mem_append, List.mem_cons, List.not_mem_nil,
                      or_false] at hx
                    rcases hx with hx | rfl
                    · exact haccQ x hx
                    · exact h2
                · rw [if_neg hlen2]
                  have hle2 : (acc ++ [(sampleNTTPair b0 b1 b2).2]).length ≤ 256 := by
                    simp only [List.length_append, List.length_cons, List.length_nil,
                      Nat.add_zero]
                    omega
                  have hlt2 : (acc ++ [(sampleNTTPair b0 b1 b2).2]).length < 256 := by omega
                  apply ih rest.length hrest rest
                    (acc ++ [(sampleNTTPair b0 b1 b2).2]) rfl
                  · intro x hx
                    simp only [List.mem_append, List.mem_cons, List.not_mem_nil,
                      or_false] at hx
                    rcases hx with hx | rfl
                    · exact haccQ x hx
                    · exact h2
                  · omega
              · rw [if_neg h2]
                apply ih rest.length hrest rest acc rfl haccQ haccLen
  intro acc haccQ haccLen
  exact H stream.length stream acc rfl haccQ haccLen

theorem sampleNTTFrom_some_length {stream acc out : List Nat}
    (haccQ : ∀ x ∈ acc, x < MLKEM_Q) (haccLen : acc.length ≤ 255)
    (h : sampleNTTFrom stream acc = some out) : out.length = 256 := by
  have hp := sampleNTTFrom_props stream acc haccQ haccLen
  rw [h] at hp
  exact hp.1

theorem sampleNTTFrom_some_bound {stream acc out : List Nat}
    (haccQ : ∀ x ∈ acc, x < MLKEM_Q) (haccLen : acc.length ≤ 255)
    (h : sampleNTTFrom stream acc = some out) : ∀ x ∈ out, x < MLKEM_Q := by
  have hp := sampleNTTFrom_props stream acc haccQ haccLen
  rw [h] at hp
  exact hp.2

theorem sampleNTTFrom_none_short (b0 : Nat) :
    sampleNTTFrom [b0] [] = none := rfl

theorem sampleNTTFrom_none_short2 (b0 b1 : Nat) :
    sampleNTTFrom [b0, b1] [] = none := rfl

/-! ## 9. Key/ciphertext parsing, validation and `mlkemtest` -/

/-- Decode the `k` public-key polynomials from offsets `i * 384`. -/
def parsePublicPolysAux (ek : List Nat) : Nat → Nat → Option (List (List Nat))
  | 0, _ => some []
  | k + 1, i =>
      match polyDecode12 ek (i * 384) with
      | none => none
      | some p =>
          match parsePublicPolysAux ek k (i + 1) with
          | none => none
          | some ps => some (p :: ps)

/-- `rho` tail slice of an encapsulation key. -/
def rhoSlice (k : Nat) (ek : List Nat) : List Nat :=
  slice ek (k * 384) (k * 384 + 32)

/-- `mlkem_parse_public` validation/parse model: exact length check, canonical
    polynomial decode, `rho` tail. The SHA3-256 hash is treated separately. -/
def parsePublic (k : Nat) (ek : List Nat) : Option (List (List Nat) × List Nat) :=
  if ek.length ≠ ekSizeK k then none
  else
    match parsePublicPolysAux ek k 0 with
    | none => none
    | some t => some (t, rhoSlice k ek)

theorem parsePublicPolysAux_spec (ek : List Nat) :
    ∀ (count i : Nat) (ps : List (List Nat)),
      parsePublicPolysAux ek count i = some ps →
      ps.length = count ∧
      ∀ p ∈ ps, p.length = 256 ∧ ∀ x ∈ p, x < MLKEM_Q := by
  intro count
  induction count with
  | zero =>
      intro i ps h
      simp only [parsePublicPolysAux, Option.some.injEq] at h
      subst h
      exact ⟨rfl, by intro p hp; cases hp⟩
  | succ n ih =>
      intro i ps h
      simp only [parsePublicPolysAux] at h
      cases hd : polyDecode12 ek (i * 384) with
      | none =>
          rw [hd] at h
          cases h
      | some poly =>
          rw [hd] at h
          cases hr : parsePublicPolysAux ek n (i + 1) with
          | none =>
              rw [hr] at h
              cases h
          | some rest =>
              rw [hr] at h
              simp only [Option.some.injEq] at h
              subst h
              have hrestspec := ih (i + 1) rest hr
              constructor
              · simp only [List.length_cons, hrestspec.1]
              · intro p hp2
                simp only [List.mem_cons] at hp2
                rcases hp2 with hpeq | hp2
                · rw [hpeq]
                  have hlen := polyDecode12_some_length hd
                  have hlt := polyDecode12_some_lt ek (i * 384) poly hd
                  exact ⟨hlen, hlt⟩
                · exact hrestspec.2 p hp2

theorem parsePublic_reject_length {k : Nat} {ek : List Nat}
    (h : ek.length ≠ ekSizeK k) : parsePublic k ek = none := by
  unfold parsePublic
  simp [h]

theorem parsePublic_some_spec {k : Nat} {ek : List Nat} {t : List (List Nat)} {rho : List Nat}:
    ∀ (h : parsePublic k ek = some (t, rho)),
      ek.length = ekSizeK k ∧ t.length = k ∧ rho.length = 32 ∧
      (∀ p ∈ t, p.length = 256 ∧ ∀ x ∈ p, x < MLKEM_Q) := by
  intro h
  unfold parsePublic at h
  by_cases hlen : ek.length ≠ ekSizeK k
  · simp [hlen] at h
  · have hek : ek.length = ekSizeK k := by
      by_cases hh : ek.length = ekSizeK k
      · exact hh
      · exact (hlen hh).elim
    rw [if_neg hlen] at h
    split at h
    · cases h
    · rename_i ps hps
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      have hspec := parsePublicPolysAux_spec ek k 0 ps hps
      have hrho : (rhoSlice k ek).length = 32 := by
        unfold rhoSlice
        have hs := slice_length (xs := ek) (start := k * 384) (stop := k * 384 + 32)
          (by omega) (by unfold ekSizeK at hek; omega)
        rw [hs]
        omega
      exact ⟨hek, hspec.1, hrho, hspec.2⟩

/-- Valid public key length is the exact `k*384 + 32` size. -/
def ekLengthOk (k : Nat) (ek : List Nat) : Bool := decide (ek.length = ekSizeK k)

theorem ekLengthOk_3 (ek : List Nat) : ekLengthOk 3 ek = true ↔ ek.length = 1184 := by
  unfold ekLengthOk ekSizeK
  constructor <;> intro h
  · have := of_decide_eq_true h; omega
  · exact decide_eq_true (by omega)

theorem ekLengthOk_4 (ek : List Nat) : ekLengthOk 4 ek = true ↔ ek.length = 1568 := by
  unfold ekLengthOk ekSizeK
  constructor <;> intro h
  · have := of_decide_eq_true h; omega
  · exact decide_eq_true (by omega)

/-- Secret seed length check (`mlkem_expand_private` rejects != 64). -/
def seedLengthOk (seed : List Nat) : Bool := decide (seed.length = MLKEM_SEED_SIZE)

theorem seedLengthOk_iff (seed : List Nat) :
    seedLengthOk seed = true ↔ seed.length = 64 := by
  unfold seedLengthOk MLKEM_SEED_SIZE
  constructor <;> intro h
  · exact of_decide_eq_true h
  · exact decide_eq_true h

/-- `d || z` split from the 64-byte seed (source slices 0..32 and 32..64). -/
def seedD (seed : List Nat) : List Nat := slice seed 0 32
def seedZ (seed : List Nat) : List Nat := slice seed 32 64

theorem seed_split_lengths {seed : List Nat} (h : seed.length = 64) :
    (seedD seed).length = 32 ∧ (seedZ seed).length = 32 := by
  constructor
  · unfold seedD; apply slice_length <;> omega
  · unfold seedZ; apply slice_length <;> omega

/-- `G` input `d || k` (source appends one masked byte). -/
def gInput (seed : List Nat) (k : Nat) : List Nat := seedD seed ++ [k &&& 255]

theorem gInput_length (seed : List Nat) (k : Nat) :
    (gInput seed k).length = (seedD seed).length + 1 := by
  unfold gInput; simp

/-- Split of a 64-byte `G` output into `rho` and `sigma`. -/
def gSplit (g : List Nat) : List Nat × List Nat := (slice g 0 32, slice g 32 64)

theorem gSplit_lengths {g : List Nat} (h : g.length = 64) :
    (gSplit g).1.length = 32 ∧ (gSplit g).2.length = 32 := by
  constructor
  · unfold gSplit; apply slice_length <;> omega
  · unfold gSplit; apply slice_length <;> omega

/-- `m || H(ek)` input size used by encapsulation/decapsulation `G`. -/
theorem g_encap_input_length (m h : List Nat) :
    (m ++ h).length = m.length + h.length := by simp

/-- K-PKE encryption total ciphertext length from `comp_encode` sizes. -/
theorem kpke_ciphertext_size_compose (k : Nat) (hk : k = 3 ∨ k = 4) :
    k * 32 * duFor k + 32 * dvFor k = kpkeCtSize k := by
  unfold kpkeCtSize
  rcases hk with rfl | rfl <;> decide

/-- Ciphertext length gate used by `mlkem_kpke_decrypt` / `mlkem_decaps_state`. -/
def ctLengthOk (k : Nat) (c : List Nat) : Bool := decide (c.length = kpkeCtSize k)

theorem ctLengthOk_3 (c : List Nat) : ctLengthOk 3 c = true ↔ c.length = 1088 := by
  unfold ctLengthOk
  rw [kpkeCtSize_3]
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem ctLengthOk_4 (c : List Nat) : ctLengthOk 4 c = true ↔ c.length = 1568 := by
  unfold ctLengthOk
  rw [kpkeCtSize_4]
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem decaps_length_gate_3 (c : List Nat) :
    (c.length = decapsCtSize 3) ↔ c.length = 1088 := by
  rw [decapsCtSize_3]; exact Iff.rfl

theorem decaps_length_gate_4 (c : List Nat) :
    (c.length = decapsCtSize 4) ↔ c.length = 1568 := by
  rw [decapsCtSize_4]; exact Iff.rfl

/-- Encapsulation state model: `G(m || h) = shared || rnd`, then `K-PKE.Encrypt`. -/
def encapsStateModel (k : Nat) (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (m h : List Nat) :
    List Nat × List Nat :=
  let g := G (m ++ h)
  (slice g 0 32, kpkeEnc k m (slice g 32 64))

theorem encapsStateModel_spec (k : Nat) (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (m h : List Nat)
    (hG : ∀ x, (G x).length = 64)
    (hct : ∀ k m r, (kpkeEnc k m r).length = kpkeCtSize k) :
    (encapsStateModel k G kpkeEnc m h).1.length = 32 ∧
    (encapsStateModel k G kpkeEnc m h).2.length = kpkeCtSize k := by
  unfold encapsStateModel
  dsimp only
  have hg := hG (m ++ h)
  constructor
  · apply slice_length <;> omega
  · exact hct k m _

/-- Decapsulation implicit rejection selection. -/
def decapsSelect (reencEqual : Bool) (kPrime kBar : List Nat) : List Nat :=
  if reencEqual then kPrime else kBar

theorem decapsSelect_equal (kPrime kBar : List Nat) :
    decapsSelect true kPrime kBar = kPrime := rfl

theorem decapsSelect_reject (kPrime kBar : List Nat) :
    decapsSelect false kPrime kBar = kBar := rfl

theorem decapsSelect_length {kPrime kBar : List Nat} {reencEqual : Bool}
    (h1 : kPrime.length = 32) (h2 : kBar.length = 32) :
    (decapsSelect reencEqual kPrime kBar).length = 32 := by
  unfold decapsSelect
  split <;> assumption

/-- `mlkemtest` wrapper: 32-byte randomness check then `Encaps_internal`. -/
def mlkemtestEncapsulateModel (k : Nat) (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat)
    (h random : List Nat) : Option (List Nat × List Nat) :=
  if random.length ≠ 32 then none
  else some (encapsStateModel k G kpkeEnc random h)

theorem mlkemtestEncapsulateModel_none_iff (k : Nat) (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (h random : List Nat) :
    mlkemtestEncapsulateModel k G kpkeEnc h random = none ↔ random.length ≠ 32 := by
  unfold mlkemtestEncapsulateModel
  by_cases hlen : random.length ≠ 32
  · simp [hlen]
  · simp [hlen]

theorem mlkemtestEncapsulateModel_spec (k : Nat) (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (h random : List Nat)
    (hlen : random.length = 32)
    (hG : ∀ x, (G x).length = 64)
    (hct : ∀ k m r, (kpkeEnc k m r).length = kpkeCtSize k)
    (pair : List Nat × List Nat)
    (h : mlkemtestEncapsulateModel k G kpkeEnc h random = some pair) :
    pair.1.length = 32 ∧ pair.2.length = kpkeCtSize k := by
  unfold mlkemtestEncapsulateModel at h
  have hne : ¬ (random.length ≠ 32) := by omega
  rw [if_neg hne] at h
  simp only [Option.some.injEq] at h
  subst h
  exact encapsStateModel_spec k G kpkeEnc random h hG hct

def mlkemtestEncapsulate768 := mlkemtestEncapsulateModel 3
def mlkemtestEncapsulate1024 := mlkemtestEncapsulateModel 4

theorem mlkemtest768_none_iff (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (h random : List Nat) :
    mlkemtestEncapsulate768 G kpkeEnc h random = none ↔ random.length ≠ 32 :=
  mlkemtestEncapsulateModel_none_iff 3 G kpkeEnc h random

theorem mlkemtest1024_none_iff (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (h random : List Nat) :
    mlkemtestEncapsulate1024 G kpkeEnc h random = none ↔ random.length ≠ 32 :=
  mlkemtestEncapsulateModel_none_iff 4 G kpkeEnc h random

theorem mlkemtest768_spec (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (h random : List Nat)
    (hlen : random.length = 32)
    (hG : ∀ x, (G x).length = 64)
    (hct : ∀ k m r, (kpkeEnc k m r).length = kpkeCtSize k)
    (pair : List Nat × List Nat)
    (hp : mlkemtestEncapsulate768 G kpkeEnc h random = some pair) :
    pair.1.length = 32 ∧ pair.2.length = 1088 := by
  have hs := mlkemtestEncapsulateModel_spec 3 G kpkeEnc h random hlen hG hct pair hp
  refine ⟨hs.1, ?_⟩
  rw [hs.2]
  decide

theorem mlkemtest1024_spec (G : List Nat → List Nat)
    (kpkeEnc : Nat → List Nat → List Nat → List Nat) (h random : List Nat)
    (hlen : random.length = 32)
    (hG : ∀ x, (G x).length = 64)
    (hct : ∀ k m r, (kpkeEnc k m r).length = kpkeCtSize k)
    (pair : List Nat × List Nat)
    (hp : mlkemtestEncapsulate1024 G kpkeEnc h random = some pair) :
    pair.1.length = 32 ∧ pair.2.length = 1568 := by
  have hs := mlkemtestEncapsulateModel_spec 4 G kpkeEnc h random hlen hG hct pair hp
  refine ⟨hs.1, ?_⟩
  rw [hs.2]
  decide

/-- Decapsulation length gate plus implicit-rejection selection
    (`mlkem_decaps_state`). -/
def decapsModel (k : Nat) (ciphertext cPrime kPrime kBar : List Nat) : Option (List Nat) :=
  if ciphertext.length ≠ decapsCtSize k then none
  else if ciphertext = cPrime then some kPrime
  else some kBar

theorem decapsModel_none_iff (k : Nat) (ciphertext cPrime kPrime kBar : List Nat) :
    decapsModel k ciphertext cPrime kPrime kBar = none ↔
      ciphertext.length ≠ decapsCtSize k := by
  unfold decapsModel
  by_cases hlen : ciphertext.length ≠ decapsCtSize k
  · rw [if_pos hlen]
    simp [hlen]
  · have hP : ¬ (ciphertext.length ≠ decapsCtSize k) := hlen
    rw [if_neg hP]
    by_cases heq : ciphertext = cPrime
    · rw [if_pos heq]; simp [hlen]
    · rw [if_neg heq]; simp [hlen]

theorem decapsModel_accepts_matching (k : Nat) (ciphertext cPrime kPrime kBar : List Nat)
    (hlen : ciphertext.length = decapsCtSize k) (heq : ciphertext = cPrime) :
    decapsModel k ciphertext cPrime kPrime kBar = some kPrime := by
  unfold decapsModel
  have hne : ¬ (ciphertext.length ≠ decapsCtSize k) := by omega
  rw [if_neg hne, if_pos heq]

theorem decapsModel_rejects_mismatch (k : Nat) (ciphertext cPrime kPrime kBar : List Nat)
    (hlen : ciphertext.length = decapsCtSize k) (hne : ciphertext ≠ cPrime) :
    decapsModel k ciphertext cPrime kPrime kBar = some kBar := by
  unfold decapsModel
  have hneLen : ¬ (ciphertext.length ≠ decapsCtSize k) := by omega
  rw [if_neg hneLen, if_neg hne]

theorem decapsModel_some_length {k : Nat} {ciphertext cPrime kPrime kBar out : List Nat}
    (h : decapsModel k ciphertext cPrime kPrime kBar = some out)
    (h1 : kPrime.length = 32) (h2 : kBar.length = 32) : out.length = 32 := by
  unfold decapsModel at h
  split at h
  · cases h
  · split at h
    · simp only [Option.some.injEq] at h; subst h; exact h1
    · simp only [Option.some.injEq] at h; subst h; exact h2

/-- `mlkemtest` error message byte strings (source literals). -/
def mlkemtestMsg768 : List Nat :=
  "mlkemtest: Encapsulate768: random must be 32 bytes".toList.map (fun c => c.toNat % 256)
def mlkemtestMsg1024 : List Nat :=
  "mlkemtest: Encapsulate1024: random must be 32 bytes".toList.map (fun c => c.toNat % 256)

theorem mlkemtestMsg768_len : mlkemtestMsg768.length = 50 := by decide
theorem mlkemtestMsg1024_len : mlkemtestMsg1024.length = 51 := by decide

end XDesign.Stdlib.Crypto4
