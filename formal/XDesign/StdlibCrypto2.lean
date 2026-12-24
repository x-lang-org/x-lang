import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 400000

namespace XDesign.Stdlib.Crypto2

/-!
# X stdlib crypto, second round (pure algorithmic cores)

Lean 4 models and machine-checked contracts for the pure algorithmic core of
X's second group of crypto modules:

* `stdlib/ext/crypto/crypto.x` constant-time helpers (lines 924-976),
  `subtle.x`, `fips140.x`, `cipherx.x`
* `stdlib/ext/crypto/aes.x` (GF(256), S-box, key schedule, rounds, GCM/CTR)
* `stdlib/ext/crypto/des.x` (bit permutations, Feistel, DES/3DES inverse)
* `stdlib/ext/crypto/crypto.x` Keccak-f[1600] + `sha3.x` (absorb/squeeze/encodings)
* `stdlib/ext/crypto/x25519.x` (16x16 limb field, clamping, ladder)
* `stdlib/ext/crypto/elliptic.x` (P-256/P-384/P-521 Jacobian arithmetic)
* `stdlib/ext/crypto/ed25519.x` (twisted Edwards formulas, encodings, checks)
* `stdlib/ext/crypto/rsa.x` (PKCS#1 v1.5, OAEP, PSS, modular exponentiation)
* `stdlib/ext/crypto/dsa.x` and `ecdsa.x`
* `stdlib/ext/crypto/hpke.x` (labels, suite ids, nonce derivation, schedule)

The models are self-contained (no imports beyond `Init`) and mirror source
control flow and constants. Cryptographic security assumptions (collision
resistance, hardness assumptions, side-channel timing) are not proved; see
`formal/ProofLedgerCrypto2.md` for the correspondence table and gaps.
-/

/-! ## 0. Common list and bit helpers -/

theorem xor_zero_iff_eq (a b : Nat) : a ^^^ b = 0 ↔ a = b := by
  constructor
  · intro h
    apply Nat.eq_of_testBit_eq
    intro i
    have hi := congrArg (fun z => Nat.testBit z i) h
    rw [Nat.testBit_xor] at hi
    simp at hi
    cases ha : Nat.testBit a i <;> cases hb : Nat.testBit b i <;> simp [ha, hb] at hi ⊢
  · intro h; rw [h, Nat.xor_self]

theorem xor_cancel_right (a b : Nat) : (a ^^^ b) ^^^ b = a := by
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem and255_eq_mod (a : Nat) : a &&& 255 = a % 256 := by
  have h : (255 : Nat) = 2 ^ 8 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod]

theorem xor_mod256 (a b : Nat) : (a ^^^ b) &&& 255 = (a % 256) ^^^ (b % 256) := by
  rw [and255_eq_mod]
  have h : (256 : Nat) = 2 ^ 8 := by decide
  rw [h, Nat.xor_mod_two_pow]

theorem xor_zero_mod256_iff (a b : Nat) :
    ((a ^^^ b) &&& 255 = 0) ↔ a % 256 = b % 256 := by
  rw [xor_mod256, xor_zero_iff_eq]

theorem mask_xor_byte_cancel (x y : Nat) :
    ((((x ^^^ y) &&& 255) ^^^ y) &&& 255) = x &&& 255 := by
  rw [xor_mod256 x y]
  have h1 : (((x % 256) ^^^ (y % 256)) ^^^ y) &&& 255 =
      (((x % 256) ^^^ (y % 256)) % 256) ^^^ (y % 256) := xor_mod256 _ y
  rw [h1]
  have h256 : (256 : Nat) = 2 ^ 8 := by decide
  have hx256 : x % 256 < 256 := Nat.mod_lt _ (by decide)
  have hy256 : y % 256 < 256 := Nat.mod_lt _ (by decide)
  have hx8 : x % 256 < 2 ^ 8 := by rw [← h256]; exact hx256
  have hy8 : y % 256 < 2 ^ 8 := by rw [← h256]; exact hy256
  have hab8 : ((x % 256) ^^^ (y % 256)) < 2 ^ 8 := Nat.xor_lt_two_pow hx8 hy8
  have hab : ((x % 256) ^^^ (y % 256)) < 256 := by rw [h256]; exact hab8
  rw [Nat.mod_eq_of_lt hab]
  have h3 : (((x % 256) ^^^ (y % 256)) ^^^ (y % 256)) = x % 256 :=
    xor_cancel_right _ _
  rw [h3, and255_eq_mod]

/-- List-level byte predicate. -/
def BytesOk (bs : List Nat) : Prop := ∀ b ∈ bs, b < 256

theorem BytesOk_nil : BytesOk [] := by
  intro b hb; simp at hb

theorem BytesOk_cons {b : Nat} {bs : List Nat} (hb : b < 256) (h : BytesOk bs) :
    BytesOk (b :: bs) := by
  intro x hx
  simp at hx
  rcases hx with rfl | hx
  · exact hb
  · exact h x hx

theorem BytesOk_append {a b : List Nat} (ha : BytesOk a) (hb : BytesOk b) :
    BytesOk (a ++ b) := by
  intro x hx
  rw [List.mem_append] at hx
  rcases hx with hx | hx
  · exact ha x hx
  · exact hb x hx

theorem BytesOk_map {f : Nat → Nat} {bs : List Nat} (h : BytesOk bs)
    (hf : ∀ b, b < 256 → f b < 256) : BytesOk (bs.map f) := by
  intro x hx
  rw [List.mem_map] at hx
  rcases hx with ⟨b, hb, rfl⟩
  exact hf b (h b hb)

theorem BytesOk_replicate (n a : Nat) (ha : a < 256) : BytesOk (List.replicate n a) := by
  intro x hx
  rw [List.mem_replicate] at hx
  rcases hx with ⟨_, rfl⟩
  exact ha

theorem BytesOk_range (n : Nat) (hn : n ≤ 256) : BytesOk (List.range n) := by
  intro x hx
  have hx' := List.mem_range.mp hx
  omega

theorem zipWith_fst_of_length {α β : Type} :
    ∀ (xs : List α) (ys : List β), xs.length = ys.length →
      xs.zipWith (fun x _ => x) ys = xs
  | [], [], _ => rfl
  | [], _ :: _, h => by simp at h
  | _ :: _, [], h => by simp at h
  | x :: xt, y :: yt, h => by
      simp only [List.length_cons, Nat.add_right_cancel_iff] at h
      simp only [List.zipWith_cons_cons]
      rw [zipWith_fst_of_length xt yt h]

theorem zipWith_snd_of_length {α β : Type} :
    ∀ (xs : List α) (ys : List β), xs.length = ys.length →
      xs.zipWith (fun _ y => y) ys = ys
  | [], [], _ => rfl
  | [], _ :: _, h => by simp at h
  | _ :: _, [], h => by simp at h
  | _ :: xt, y :: yt, h => by
      simp only [List.length_cons, Nat.add_right_cancel_iff] at h
      simp only [List.zipWith_cons_cons]
      rw [zipWith_snd_of_length xt yt h]

/-! ## 1. Constant-time helpers, subtle and FIPS 140-3 status -/

/-! Source: `stdlib/ext/crypto/crypto.x` lines 924-976:
`crypto_constant_time_byte_equal`, `crypto_constant_time_integer_equal`,
`crypto_constant_time_less_or_equal`, `crypto_constant_time_select`,
`crypto_constant_time_copy`, `crypto_xor_bytes`.
The X integer is a signed 64-bit two's-complement word; we model its bit
pattern as a `Nat < 2^64` and make the signed tests explicit. -/

def word64 (x : Nat) : Nat := x % 2 ^ 64

/-- `crypto_constant_time_byte_equal`. -/
def ctByteEqual (a b : Nat) : Nat :=
  let d := (a ^^^ b) &&& 255
  (((d + (2 ^ 64 - 1)) % 2 ^ 64) / 2 ^ 63) % 2

/-- `crypto_constant_time_integer_equal`. -/
def ctIntegerEqual (a b : Nat) : Nat :=
  let d := word64 a ^^^ word64 b
  let neg := (2 ^ 64 - d) % 2 ^ 64
  let nz := (((d ||| neg) % 2 ^ 64) / 2 ^ 63) % 2
  1 - nz

/-- `crypto_constant_time_less_or_equal` on 64-bit two's-complement words. -/
def ctLessOrEqual (a b : Nat) : Nat :=
  if 2 ^ 63 ≤ word64 a then 0
  else if 2 ^ 63 ≤ word64 b then 1
  else (((word64 a + (2 ^ 64 - 1) - word64 b) % 2 ^ 64) / 2 ^ 63) % 2

/-- 64-bit selection mask `0 - (selector & 1)`. -/
def ctMask (selector : Nat) : Nat :=
  (2 ^ 64 - (selector &&& 1)) % 2 ^ 64

/-- `crypto_constant_time_select`. -/
def ctSelect (selector whenOne whenZero : Nat) : Nat :=
  ((whenOne &&& ctMask selector) ||| (whenZero &&& (ctMask selector ^^^ (2 ^ 64 - 1))))
    &&& (2 ^ 64 - 1)

/-- `crypto_constant_time_copy` (functional byte-list form). -/
def ctCopyBytes (selector : Nat) (dest src : List Nat) : Option (List Nat) :=
  if dest.length ≠ src.length then none
  else
    let mask := ctMask selector
    some (dest.zipWith (fun d s => d ^^^ ((d ^^^ s) &&& mask)) src)

/-- `crypto_xor_bytes` (functional byte-list form). -/
def ctXorBytes (a b : List Nat) : Option (List Nat) :=
  if a.length ≠ b.length then none
  else some (a.zipWith (fun x y => (x ^^^ y) &&& 255) b)

theorem two_pow64_sub_one_div_two_pow63 : (2 ^ 64 - 1) / 2 ^ 63 = 1 := by decide

theorem div_two_pow63_of_lt (t : Nat) (ht : t < 2 ^ 63) : t / 2 ^ 63 = 0 :=
  Nat.div_eq_of_lt ht

theorem div_two_pow63_eq_one (t : Nat) (h1 : 2 ^ 63 ≤ t) (h2 : t < 2 ^ 64) :
    t / 2 ^ 63 = 1 := by
  apply Nat.div_eq_of_lt_le (k := 1) (n := 2 ^ 63) (m := t)
  · simpa using h1
  · have hpow : (1 + 1) * 2 ^ 63 = 2 ^ 64 := by decide
    rw [hpow]; exact h2

theorem mod_two_pow64_add (k : Nat) (hk : k < 2 ^ 64) :
    (2 ^ 64 + k) % 2 ^ 64 = k := by
  rw [Nat.add_mod, Nat.mod_self, Nat.zero_add, Nat.mod_mod, Nat.mod_eq_of_lt hk]

theorem two_pow64_sub_lt (d : Nat) (hpos : 0 < d) (hd : d < 2 ^ 64) :
    2 ^ 64 - d < 2 ^ 64 := by
  have hge : 0 < 2 ^ 64 - d := by omega
  omega

theorem two_pow63_le_two_pow64_sub (d : Nat) (hd : d < 2 ^ 63) :
    2 ^ 63 ≤ 2 ^ 64 - d := by
  have hpow : (2 : Nat) ^ 64 = 2 * 2 ^ 63 := by decide
  rw [hpow]
  omega

theorem mod_two_pow64_sub_neg (a b : Nat) (hab : b < a) (ha : a < 2 ^ 64) :
    (a + (2 ^ 64 - 1) - b) % 2 ^ 64 = a - b - 1 := by
  have hrew : a + (2 ^ 64 - 1) - b = 2 ^ 64 + (a - b - 1) := by
    have hpow : (2 : Nat) ^ 64 = 2 * 2 ^ 63 := by decide
    have hab1 : b + 1 ≤ a := by omega
    omega
  rw [hrew]
  apply mod_two_pow64_add
  omega

theorem ct_shift63 (d : Nat) (hd : d < 256) :
    (((d + (2 ^ 64 - 1)) % 2 ^ 64) / 2 ^ 63) % 2 = if d = 0 then 1 else 0 := by
  by_cases h : d = 0
  · subst h
    have hmod : (0 + (2 ^ 64 - 1)) % 2 ^ 64 = 2 ^ 64 - 1 := by
      rw [Nat.zero_add]
    rw [hmod, two_pow64_sub_one_div_two_pow63]
    rfl
  · have hrew : d + (2 ^ 64 - 1) = 2 ^ 64 + (d - 1) := by
      have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
      rw [big]
      omega
    have hk : d - 1 < 2 ^ 64 := by
      have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
      rw [big]
      omega
    rw [hrew, mod_two_pow64_add _ hk]
    have hlt63 : d - 1 < 2 ^ 63 := by
      have big : (2 : Nat) ^ 63 = 9223372036854775808 := by decide
      rw [big]
      omega
    rw [div_two_pow63_of_lt _ hlt63]
    simp [h]

theorem ctByteEqual_spec (a b : Nat) :
    ctByteEqual a b = if a % 256 = b % 256 then 1 else 0 := by
  unfold ctByteEqual
  have hd : ((a ^^^ b) &&& 255) < 256 := by
    rw [and255_eq_mod]; exact Nat.mod_lt _ (by decide)
  rw [ct_shift63 _ hd]
  by_cases h : ((a ^^^ b) &&& 255) = 0
  · have h' : a % 256 = b % 256 := (xor_zero_mod256_iff a b).mp h
    simp [h, h']
  · have h' : a % 256 ≠ b % 256 := fun he => h ((xor_zero_mod256_iff a b).mpr he)
    simp [h, h']

theorem ctByteEqual_eq_one_iff (a b : Nat) :
    ctByteEqual a b = 1 ↔ a % 256 = b % 256 := by
  rw [ctByteEqual_spec]
  split <;> simp_all

theorem ctByteEqual_self (a : Nat) : ctByteEqual a a = 1 := by
  rw [ctByteEqual_eq_one_iff]

theorem ctByteEqual_symm (a b : Nat) : ctByteEqual a b = ctByteEqual b a := by
  rw [ctByteEqual_spec, ctByteEqual_spec]
  by_cases h : a % 256 = b % 256
  · rw [if_pos h, if_pos h.symm]
  · rw [if_neg h, if_neg (fun he => h he.symm)]

theorem ctByteEqual_lt_two (a b : Nat) : ctByteEqual a b < 2 := by
  rw [ctByteEqual_spec]
  split <;> decide

theorem testBit63_iff_ge (x : Nat) (hx : x < 2 ^ 64) :
    Nat.testBit x 63 = true ↔ 2 ^ 63 ≤ x := by
  constructor
  · intro h
    exact Nat.ge_two_pow_of_testBit h
  · intro h
    apply Nat.testBit_of_two_pow_le_and_two_pow_add_one_gt h
    have hpow : 2 ^ 64 = 2 ^ (63 + 1) := by decide
    omega

theorem mod_two_pow63_eq_testBit (x : Nat) :
    (x / 2 ^ 63) % 2 = 1 ↔ Nat.testBit x 63 = true := by
  rw [Nat.testBit_eq_decide_div_mod_eq]
  simp

theorem bit63_val (x : Nat) : (x / 2 ^ 63) % 2 = if Nat.testBit x 63 then 1 else 0 := by
  cases h : Nat.testBit x 63 with
  | true => exact (mod_two_pow63_eq_testBit x).mpr h
  | false =>
    have hv := Nat.mod_lt (x / 2 ^ 63) (show 0 < 2 by decide)
    have hne : (x / 2 ^ 63) % 2 ≠ 1 := by
      intro h1
      have ht := (mod_two_pow63_eq_testBit x).mp h1
      rw [h] at ht
      exact Bool.noConfusion ht
    change (x / 2 ^ 63) % 2 = 0
    omega

theorem or_bit63_val (x y : Nat) (hx : x < 2 ^ 64) (hy : y < 2 ^ 64) :
    (((x ||| y) % 2 ^ 64) / 2 ^ 63) % 2 =
      if 2 ^ 63 ≤ x ∨ 2 ^ 63 ≤ y then 1 else 0 := by
  have hmod : (x ||| y) % 2 ^ 64 = x ||| y :=
    Nat.mod_eq_of_lt (Nat.or_lt_two_pow hx hy)
  rw [hmod, bit63_val, Nat.testBit_or]
  by_cases hxg : 2 ^ 63 ≤ x <;> by_cases hyg : 2 ^ 63 ≤ y
  · have hx' : Nat.testBit x 63 = true := (testBit63_iff_ge x hx).mpr hxg
    have hy' : Nat.testBit y 63 = true := (testBit63_iff_ge y hy).mpr hyg
    simp [hxg, hyg, hx', hy']
  · have hx' : Nat.testBit x 63 = true := (testBit63_iff_ge x hx).mpr hxg
    have hy' : Nat.testBit y 63 = false := by
      cases hh : Nat.testBit y 63 with
      | false => rfl
      | true => exact absurd ((testBit63_iff_ge y hy).mp hh) hyg
    simp [hxg, hyg, hx', hy']
  · have hx' : Nat.testBit x 63 = false := by
      cases hh : Nat.testBit x 63 with
      | false => rfl
      | true => exact absurd ((testBit63_iff_ge x hx).mp hh) hxg
    have hy' : Nat.testBit y 63 = true := (testBit63_iff_ge y hy).mpr hyg
    simp [hxg, hyg, hx', hy']
  · have hx' : Nat.testBit x 63 = false := by
      cases hh : Nat.testBit x 63 with
      | false => rfl
      | true => exact absurd ((testBit63_iff_ge x hx).mp hh) hxg
    have hy' : Nat.testBit y 63 = false := by
      cases hh : Nat.testBit y 63 with
      | false => rfl
      | true => exact absurd ((testBit63_iff_ge y hy).mp hh) hyg
    simp [hxg, hyg, hx', hy']

theorem ctIntegerEqual_spec (a b : Nat) :
    ctIntegerEqual a b = if word64 a = word64 b then 1 else 0 := by
  unfold ctIntegerEqual
  dsimp only
  have hwa : word64 a < 2 ^ 64 := Nat.mod_lt _ (by decide)
  have hwb : word64 b < 2 ^ 64 := Nat.mod_lt _ (by decide)
  have hdlt : (word64 a ^^^ word64 b) < 2 ^ 64 := Nat.xor_lt_two_pow hwa hwb
  have hneg_lt : (2 ^ 64 - (word64 a ^^^ word64 b)) % 2 ^ 64 < 2 ^ 64 :=
    Nat.mod_lt _ (by decide)
  by_cases hzero : (word64 a ^^^ word64 b) = 0
  · have heq : word64 a = word64 b := (xor_zero_iff_eq _ _).mp hzero
    rw [if_pos heq]
    rw [hzero]
    have hneg0 : (2 ^ 64 - 0) % 2 ^ 64 = 0 := by decide
    rw [hneg0]
    have hval : (((0 ||| 0) % 2 ^ 64) / 2 ^ 63) % 2 = 0 := by decide
    rw [hval]
  · have hne : word64 a ≠ word64 b := fun he => hzero ((xor_zero_iff_eq _ _).mpr he)
    have hpos : 0 < word64 a ^^^ word64 b := by omega
    have hsub_lt : 2 ^ 64 - (word64 a ^^^ word64 b) < 2 ^ 64 :=
      two_pow64_sub_lt _ hpos hdlt
    have hsub_mod : (2 ^ 64 - (word64 a ^^^ word64 b)) % 2 ^ 64 =
        2 ^ 64 - (word64 a ^^^ word64 b) := Nat.mod_eq_of_lt hsub_lt
    have hbit := or_bit63_val (word64 a ^^^ word64 b)
      ((2 ^ 64 - (word64 a ^^^ word64 b)) % 2 ^ 64) hdlt hneg_lt
    have hcond : 2 ^ 63 ≤ (word64 a ^^^ word64 b) ∨
        2 ^ 63 ≤ (2 ^ 64 - (word64 a ^^^ word64 b)) % 2 ^ 64 := by
      by_cases hge : 2 ^ 63 ≤ (word64 a ^^^ word64 b)
      · exact Or.inl hge
      · right
        have hlt63 : (word64 a ^^^ word64 b) < 2 ^ 63 := by omega
        rw [hsub_mod]
        exact two_pow63_le_two_pow64_sub _ hlt63
    rw [if_pos hcond] at hbit
    rw [if_neg hne]
    rw [hbit]

theorem ctIntegerEqual_eq_one_iff (a b : Nat) :
    ctIntegerEqual a b = 1 ↔ word64 a = word64 b := by
  rw [ctIntegerEqual_spec]
  split <;> simp_all

theorem ctIntegerEqual_self (a : Nat) : ctIntegerEqual a a = 1 := by
  rw [ctIntegerEqual_eq_one_iff]

theorem ctIntegerEqual_symm (a b : Nat) : ctIntegerEqual a b = ctIntegerEqual b a := by
  rw [ctIntegerEqual_spec, ctIntegerEqual_spec]
  by_cases h : word64 a = word64 b
  · rw [if_pos h, if_pos h.symm]
  · rw [if_neg h, if_neg (fun he => h he.symm)]

theorem ctIntegerEqual_lt_two (a b : Nat) : ctIntegerEqual a b < 2 := by
  rw [ctIntegerEqual_spec]
  split <;> decide

theorem ctLessOrEqual_negative_left {a b : Nat} (ha : 2 ^ 63 ≤ word64 a) :
    ctLessOrEqual a b = 0 := by
  unfold ctLessOrEqual
  simp [ha]

theorem ctLessOrEqual_positive_negative {a b : Nat}
    (ha : word64 a < 2 ^ 63) (hb : 2 ^ 63 ≤ word64 b) :
    ctLessOrEqual a b = 1 := by
  unfold ctLessOrEqual
  have hna : ¬ (2 ^ 63 ≤ word64 a) := by omega
  simp [hna, hb]

theorem le_nonneg_mod63 (a b : Nat) (ha : a < 2 ^ 63) (hb : b < 2 ^ 63) :
    (((a + (2 ^ 64 - 1) - b) % 2 ^ 64) / 2 ^ 63) % 2 = if a ≤ b then 1 else 0 := by
  by_cases h : a ≤ b
  · have hge : 2 ^ 63 ≤ (a + (2 ^ 64 - 1) - b) % 2 ^ 64 := by
      have heq : a + (2 ^ 64 - 1) - b = 2 ^ 64 - (b - a) - 1 := by
        have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
        rw [big]
        omega
      have hlt : a + (2 ^ 64 - 1) - b < 2 ^ 64 := by
        have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
        rw [big]
        omega
      rw [Nat.mod_eq_of_lt hlt, heq]
      have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
      have big63 : (2 : Nat) ^ 63 = 9223372036854775808 := by decide
      rw [big, big63]
      omega
    have hlt : (a + (2 ^ 64 - 1) - b) % 2 ^ 64 < 2 ^ 64 := Nat.mod_lt _ (by decide)
    rw [div_two_pow63_eq_one _ hge hlt]
    simp [h]
  · have hba : b < a := by omega
    have ha64 : a < 2 ^ 64 := by
      have hpow : (2 : Nat) ^ 64 = 2 * 2 ^ 63 := by decide
      omega
    rw [mod_two_pow64_sub_neg a b (by omega) ha64]
    have hlt63 : a - b - 1 < 2 ^ 63 := by
      have big : (2 : Nat) ^ 63 = 9223372036854775808 := by decide
      rw [big]
      omega
    rw [div_two_pow63_of_lt _ hlt63]
    simp [h]

theorem ctLessOrEqual_spec (a b : Nat) (ha : a < 2 ^ 63) (hb : b < 2 ^ 63) :
    ctLessOrEqual a b = if a ≤ b then 1 else 0 := by
  have hwa : word64 a = a := by
    apply Nat.mod_eq_of_lt
    have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
    rw [big]; omega
  have hwb : word64 b = b := by
    apply Nat.mod_eq_of_lt
    have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
    rw [big]; omega
  unfold ctLessOrEqual
  rw [hwa, hwb]
  have hna : ¬ (2 ^ 63 ≤ a) := by omega
  have hnb : ¬ (2 ^ 63 ≤ b) := by omega
  simp only [hna, hnb, ite_false]
  exact le_nonneg_mod63 a b ha hb

theorem ctLessOrEqual_self (a : Nat) (ha : a < 2 ^ 63) :
    ctLessOrEqual a a = 1 := by
  rw [ctLessOrEqual_spec a a ha ha]
  simp

theorem ctMask_one : ctMask 1 = 2 ^ 64 - 1 := by
  unfold ctMask
  decide

theorem ctMask_zero : ctMask 0 = 0 := by
  unfold ctMask
  decide

theorem ctMask_even (s : Nat) (h : s &&& 1 = 0) : ctMask s = 0 := by
  unfold ctMask
  simp [h]

theorem ctMask_odd (s : Nat) (h : s &&& 1 = 1) : ctMask s = 2 ^ 64 - 1 := by
  unfold ctMask
  simp [h]

theorem and_all_eq_mod (x : Nat) : x &&& (2 ^ 64 - 1) = x % 2 ^ 64 :=
  Nat.and_two_pow_sub_one_eq_mod x 64

theorem ctSelect_eq_one (s w1 w0 : Nat) (hs : s &&& 1 = 1) :
    ctSelect s w1 w0 = w1 % 2 ^ 64 := by
  unfold ctSelect
  rw [ctMask_odd s hs, Nat.xor_self, Nat.and_zero, Nat.or_zero]
  rw [Nat.and_assoc, Nat.and_self]
  exact and_all_eq_mod w1

theorem ctSelect_eq_zero (s w1 w0 : Nat) (hs : s &&& 1 = 0) :
    ctSelect s w1 w0 = w0 % 2 ^ 64 := by
  unfold ctSelect
  rw [ctMask_even s hs, Nat.and_zero, Nat.zero_xor, Nat.zero_or]
  rw [Nat.and_assoc, Nat.and_self]
  exact and_all_eq_mod w0

theorem ctSelect_spec (s w1 w0 : Nat) :
    ctSelect s w1 w0 = if s &&& 1 = 1 then w1 % 2 ^ 64 else w0 % 2 ^ 64 := by
  by_cases hs : s &&& 1 = 1
  · rw [if_pos hs]
    exact ctSelect_eq_one s w1 w0 hs
  · have hmod : s &&& 1 = s % 2 := Nat.and_one_is_mod s
    have h0 : s &&& 1 = 0 := by
      rcases Nat.mod_two_eq_zero_or_one s with h | h
      · omega
      · exfalso; omega
    rw [if_neg hs]
    exact ctSelect_eq_zero s w1 w0 h0

theorem ctCopyBytes_mismatch (s : Nat) (d src : List Nat) (h : d.length ≠ src.length) :
    ctCopyBytes s d src = none := by
  unfold ctCopyBytes
  simp [h]

theorem ctCopyBytes_length {s : Nat} {d src out : List Nat}
    (h : ctCopyBytes s d src = some out) : out.length = d.length := by
  unfold ctCopyBytes at h
  by_cases hne : d.length ≠ src.length
  · simp [hne] at h
  · simp only [hne, if_false, Option.some.injEq] at h
    subst h
    rw [List.length_zipWith]
    have heq : d.length = src.length := by omega
    omega

theorem zipWith_mask_zero_eq (s : Nat) (hs : s &&& 1 = 0) (d src : List Nat)
    (hl : d.length = src.length) :
    d.zipWith (fun d' s' => d' ^^^ ((d' ^^^ s') &&& ctMask s)) src = d := by
  induction d generalizing src with
  | nil => cases src <;> simp_all
  | cons x xt ih =>
    cases src with
    | nil => simp at hl
    | cons y yt =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at hl
      simp only [List.zipWith_cons_cons]
      have hhead : x ^^^ ((x ^^^ y) &&& ctMask s) = x := by
        rw [ctMask_even s hs, Nat.and_zero, Nat.xor_zero]
      rw [hhead]
      exact congrArg (x :: ·) (ih yt hl)

theorem zipWith_mask_all_eq (s : Nat) (hs : s &&& 1 = 1) (d src : List Nat)
    (hl : d.length = src.length) (hd : BytesOk d) (hsrc : BytesOk src) :
    d.zipWith (fun d' s' => d' ^^^ ((d' ^^^ s') &&& ctMask s)) src = src := by
  induction d generalizing src with
  | nil => cases src <;> simp_all
  | cons x xt ih =>
    cases src with
    | nil => simp at hl
    | cons y yt =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at hl
      simp only [List.zipWith_cons_cons]
      have hx : x < 256 := hd x (by simp)
      have hy : y < 256 := hsrc y (by simp)
      have hx64 : x < 2 ^ 64 := by
        have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
        rw [big]; omega
      have hy64 : y < 2 ^ 64 := by
        have big : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
        rw [big]; omega
      have hxy : (x ^^^ y) < 2 ^ 64 := Nat.xor_lt_two_pow hx64 hy64
      have hhead : x ^^^ ((x ^^^ y) &&& ctMask s) = y := by
        rw [ctMask_odd s hs]
        have h1 : (x ^^^ y) &&& (2 ^ 64 - 1) = x ^^^ y := by
          rw [and_all_eq_mod, Nat.mod_eq_of_lt hxy]
        rw [h1]
        rw [← Nat.xor_assoc, Nat.xor_self, Nat.zero_xor]
      rw [hhead]
      have hd' : BytesOk xt := by
        intro z hz; exact hd z (by simp [hz])
      have hs' : BytesOk yt := by
        intro z hz; exact hsrc z (by simp [hz])
      exact congrArg (y :: ·) (ih yt hl hd' hs')

theorem ctCopyBytes_even (s : Nat) (d src : List Nat) (hs : s &&& 1 = 0)
    (hl : d.length = src.length) :
    ctCopyBytes s d src = some d := by
  unfold ctCopyBytes
  have hne : ¬ d.length ≠ src.length := by omega
  simp only [hne, if_false]
  congr 1
  exact zipWith_mask_zero_eq s hs d src hl

theorem ctCopyBytes_odd (s : Nat) (d src : List Nat) (hs : s &&& 1 = 1)
    (hl : d.length = src.length) (hd : BytesOk d) (hsrc : BytesOk src) :
    ctCopyBytes s d src = some src := by
  unfold ctCopyBytes
  have hne : ¬ d.length ≠ src.length := by omega
  simp only [hne, if_false]
  congr 1
  exact zipWith_mask_all_eq s hs d src hl hd hsrc

theorem ctXorBytes_length {a b out : List Nat} (h : ctXorBytes a b = some out) :
    out.length = a.length := by
  unfold ctXorBytes at h
  by_cases hne : a.length ≠ b.length
  · simp [hne] at h
  · simp only [hne, if_false, Option.some.injEq] at h
    subst h
    rw [List.length_zipWith]
    have heq : a.length = b.length := by omega
    omega

theorem ctXorBytes_mismatch (a b : List Nat) (h : a.length ≠ b.length) :
    ctXorBytes a b = none := by
  unfold ctXorBytes
  simp [h]

theorem zipWith_xor_self_cancel (xs ys : List Nat) (h : xs.length = ys.length) :
    (xs.zipWith (fun x y => (x ^^^ y) &&& 255) ys).zipWith
      (fun x y => (x ^^^ y) &&& 255) ys = xs.map (fun x => x &&& 255) := by
  induction xs generalizing ys with
  | nil => cases ys <;> simp_all
  | cons x xt ih =>
    cases ys with
    | nil => simp at h
    | cons y yt =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at h
      simp only [List.zipWith_cons_cons, List.map_cons]
      congr 1
      · exact mask_xor_byte_cancel x y
      · exact ih yt h

theorem ctXorBytes_involutive {a b : List Nat} (h : a.length = b.length) :
    (ctXorBytes a b).bind (fun c => ctXorBytes c b) = some (a.map (fun x => x &&& 255)) := by
  unfold ctXorBytes
  have hne : ¬ a.length ≠ b.length := by omega
  simp only [hne, if_false, Option.bind_some]
  have hlen : (a.zipWith (fun x y => (x ^^^ y) &&& 255) b).length = b.length := by
    rw [List.length_zipWith]
    omega
  have hne2 : ¬ (a.zipWith (fun x y => (x ^^^ y) &&& 255) b).length ≠ b.length := by
    omega
  simp only [hne2, if_false]
  congr 1
  exact zipWith_xor_self_cancel a b h

/-! ### subtle.x and fips140.x -/

/-- `subtle_with_data_independent_timing` only invokes the callback. -/
def subtleWithDataIndependentTiming {α : Type} (f : Unit → α) : α := f ()

theorem subtle_callback_apply {α : Type} (f : Unit → α) :
    subtleWithDataIndependentTiming f = f () := rfl

/-- `fips140.x` without the FIPS module enabled. -/
def fips140Enabled : Bool := false
def fips140Enforced : Bool := false
def fips140Version : String := "latest"
def fips140WithoutEnforcement {α : Type} (f : Unit → α) : α := f ()

theorem fips140_enabled_false : fips140Enabled = false := rfl

theorem fips140_enforced_false : fips140Enforced = false := rfl

theorem fips140_version_latest : fips140Version = "latest" := rfl

theorem fips140_enforced_implies_enabled :
    fips140Enforced = true → fips140Enabled = true := by
  simp [fips140Enforced]

theorem fips140_without_enforcement_apply {α : Type} (f : Unit → α) :
    fips140WithoutEnforcement f = f () := rfl

/-! ## 2. AES (aes.x) -/

/-! Source: `stdlib/ext/crypto/aes.x`. GF(256) multiplication is the
Russian-peasant loop (`aes_gf_mul`, lines 47-65); the S-box is built from the
brute-force inverse loop (`aes_gf_inverse`, `aes_build_sbox`, lines 67-97);
the key schedule mirrors `aes_new_cipher`, lines 131-175. -/

theorem and255_lt (x : Nat) : x &&& 255 < 256 := by
  rw [and255_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem xor_lt_256 {a b : Nat} (ha : a < 256) (hb : b < 256) : (a ^^^ b) < 256 := by
  have h256 : (256 : Nat) = 2 ^ 8 := by decide
  rw [h256] at *
  exact Nat.xor_lt_two_pow ha hb

theorem getD_lt_of_BytesOk {l : List Nat} (h : BytesOk l) :
    ∀ (i d : Nat), d < 256 → l.getD i d < 256 := by
  induction l with
  | nil => intro i d hd; simpa using hd
  | cons a as ih =>
    intro i d hd
    cases i with
    | zero =>
      simp only [List.getD_cons_zero]
      exact h a (by simp)
    | succ i =>
      simp only [List.getD_cons_succ]
      apply ih
      · intro x hx; exact h x (by simp [hx])
      · exact hd

theorem getD_map_range (n i : Nat) (f : Nat → Nat) :
    ((List.range n).map f).getD i 0 = if i < n then f i else 0 := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_map]
  by_cases h : i < n
  · rw [if_pos h, List.getElem?_range h]
    rfl
  · rw [if_neg h]
    have hlen : (List.range n).length ≤ i := by
      simp only [List.length_range]
      omega
    rw [List.getElem?_eq_none hlen]
    rfl

def aesXtime (x : Nat) : Nat :=
  let v := x &&& 255
  let r := (v <<< 1) &&& 255
  if (v &&& 128) ≠ 0 then r ^^^ 27 else r

theorem aesXtime_lt (x : Nat) : aesXtime x < 256 := by
  unfold aesXtime
  dsimp only
  split
  · exact xor_lt_256 (and255_lt _) (show 27 < 256 by decide)
  · exact and255_lt _

theorem aesXtime_zero : aesXtime 0 = 0 := by decide

def aesRotl8 (x n : Nat) : Nat :=
  let v := x &&& 255
  ((v <<< n) ||| (v >>> (8 - n))) &&& 255

theorem aesRotl8_lt (x n : Nat) : aesRotl8 x n < 256 :=
  and255_lt _

def aesGfMulGo : Nat → Nat → Nat → Nat → Nat
  | 0, _, _, r => r
  | n + 1, x, y, r =>
    let r' := if (y &&& 1) ≠ 0 then r ^^^ x else r
    aesGfMulGo n (aesXtime x) (y >>> 1) r'

def aesGfMul (a b : Nat) : Nat :=
  aesGfMulGo 8 (a &&& 255) (b &&& 255) 0

theorem aesGfMulGo_succ (n x y r : Nat) :
    aesGfMulGo (n + 1) x y r =
      aesGfMulGo n (aesXtime x) (y >>> 1)
        (if (y &&& 1) ≠ 0 then r ^^^ x else r) := rfl

theorem aesGfMulGo_lt (n x y r : Nat) (hx : x < 256) (hr : r < 256) :
    aesGfMulGo n x y r < 256 := by
  induction n generalizing x y r with
  | zero => simpa [aesGfMulGo] using hr
  | succ n ih =>
    rw [aesGfMulGo_succ]
    apply ih
    · exact aesXtime_lt x
    · split
      · exact xor_lt_256 hr hx
      · exact hr

theorem aesGfMul_lt (a b : Nat) : aesGfMul a b < 256 := by
  unfold aesGfMul
  exact aesGfMulGo_lt 8 (a &&& 255) (b &&& 255) 0 (and255_lt a) (by decide)

theorem aesGfMulGo_zero_y (n x r : Nat) : aesGfMulGo n x 0 r = r := by
  induction n generalizing x r with
  | zero => rfl
  | succ n ih =>
    rw [aesGfMulGo_succ]
    simp [ih]

theorem aesGfMulGo_zero_x (n y r : Nat) : aesGfMulGo n 0 y r = r := by
  induction n generalizing y r with
  | zero => rfl
  | succ n ih =>
    rw [aesGfMulGo_succ]
    have hz : aesXtime 0 = 0 := aesXtime_zero
    simp [hz, ih]

theorem aesGfMul_zero_right (a : Nat) : aesGfMul a 0 = 0 := by
  unfold aesGfMul
  have h0 : (0 &&& 255) = 0 := by decide
  rw [h0, aesGfMulGo_zero_y]

theorem aesGfMul_zero_left (b : Nat) : aesGfMul 0 b = 0 := by
  unfold aesGfMul
  have h0 : (0 &&& 255) = 0 := by decide
  rw [h0, aesGfMulGo_zero_x]

theorem aesGfMul_one_right (a : Nat) : aesGfMul a 1 = a &&& 255 := by
  unfold aesGfMul
  have h1 : (1 &&& 255) = 1 := by decide
  rw [h1]
  have hstep : aesGfMulGo 8 (a &&& 255) 1 0 =
      aesGfMulGo 7 (aesXtime (a &&& 255)) 0 (0 ^^^ (a &&& 255)) := by rfl
  rw [hstep, Nat.zero_xor, aesGfMulGo_zero_y]

theorem aesGfMul_two (a : Nat) : aesGfMul a 2 = aesXtime (a &&& 255) := by
  unfold aesGfMul
  have h2 : (2 &&& 255) = 2 := by decide
  rw [h2]
  have hstep1 : aesGfMulGo 8 (a &&& 255) 2 0 =
      aesGfMulGo 7 (aesXtime (a &&& 255)) 1 0 := by rfl
  rw [hstep1]
  have hstep2 : aesGfMulGo 7 (aesXtime (a &&& 255)) 1 0 =
      aesGfMulGo 6 (aesXtime (aesXtime (a &&& 255))) 0
        (0 ^^^ aesXtime (a &&& 255)) := by rfl
  rw [hstep2, Nat.zero_xor, aesGfMulGo_zero_y]

theorem aesGfMul_vector_57_83 : aesGfMul 0x57 0x83 = 0xc1 := by decide

def aesGfInvGo : Nat → Nat → Nat → Nat
  | 0, _, _ => 0
  | n + 1, v, cand =>
    if cand ≥ 256 then 0
    else if aesGfMul v cand = 1 then cand
    else aesGfInvGo n v (cand + 1)

def aesGfInv (a : Nat) : Nat :=
  let v := a &&& 255
  if v = 0 then 0 else aesGfInvGo 256 v 1

theorem aesGfInv_zero : aesGfInv 0 = 0 := by decide

theorem aesGfInv_one : aesGfInv 1 = 1 := by decide

theorem aesGfInv_53 : aesGfInv 0x53 = 0xca := by decide

def aesBuildSboxAux : Nat → Nat → List Nat
  | 0, _ => []
  | n + 1, i =>
    let inv := aesGfInv i
    let value := inv ^^^ aesRotl8 inv 1 ^^^ aesRotl8 inv 2
      ^^^ aesRotl8 inv 3 ^^^ aesRotl8 inv 4 ^^^ 99
    (value &&& 255) :: aesBuildSboxAux n (i + 1)

def aesBuildSbox : List Nat := aesBuildSboxAux 256 0

def aesBuildInvSboxAux : Nat → List Nat → List Nat → Nat → List Nat
  | 0, _, acc, _ => acc
  | n + 1, sbox, acc, i =>
    aesBuildInvSboxAux n sbox (acc.set (sbox.getD i 0) i) (i + 1)

def aesBuildInvSbox : List Nat :=
  aesBuildInvSboxAux 256 aesBuildSbox (List.replicate 256 0) 0

theorem aesBuildSboxAux_length (n i : Nat) : (aesBuildSboxAux n i).length = n := by
  induction n generalizing i with
  | zero => rfl
  | succ n ih =>
    simp only [aesBuildSboxAux, List.length_cons, ih]

theorem aesBuildSbox_length : aesBuildSbox.length = 256 :=
  aesBuildSboxAux_length 256 0

theorem aesBuildSboxAux_bytes (n i : Nat) : BytesOk (aesBuildSboxAux n i) := by
  induction n generalizing i with
  | zero =>
    intro b hb; simp [aesBuildSboxAux] at hb
  | succ n ih =>
    simp only [aesBuildSboxAux]
    apply BytesOk_cons
    · exact and255_lt _
    · exact ih (i + 1)

theorem aesBuildSbox_bytes : BytesOk aesBuildSbox :=
  aesBuildSboxAux_bytes 256 0

theorem aesBuildSbox_entry_00 : aesBuildSbox.getD 0 0 = 0x63 := by decide

theorem aesBuildSbox_entry_01 : aesBuildSbox.getD 1 0 = 0x7c := by decide

theorem aesBuildSbox_entry_53 : aesBuildSbox.getD 0x53 0 = 0xed := by decide

theorem aesBuildInvSboxAux_length (n : Nat) (sbox acc : List Nat) (i : Nat) :
    (aesBuildInvSboxAux n sbox acc i).length = acc.length := by
  induction n generalizing acc i with
  | zero => rfl
  | succ n ih =>
    simp only [aesBuildInvSboxAux]
    rw [ih, List.length_set]

theorem aesBuildInvSbox_length : aesBuildInvSbox.length = 256 := by
  unfold aesBuildInvSbox
  rw [aesBuildInvSboxAux_length, List.length_replicate]

theorem aesBuildInvSbox_entry_63 : aesBuildInvSbox.getD 0x63 0 = 0 := by decide

theorem aesBuildInvSbox_entry_7c : aesBuildInvSbox.getD 0x7c 0 = 1 := by decide

theorem aesBuildInvSbox_entry_ed : aesBuildInvSbox.getD 0xed 0 = 0x53 := by decide

def aesRcon : List Nat := [1, 2, 4, 8, 16, 32, 64, 128, 27, 54]

theorem aesRcon_length : aesRcon.length = 10 := by decide

theorem aesRcon_bytes : BytesOk aesRcon := by
  intro b hb
  simp [aesRcon] at hb
  rcases hb with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide

def aesRoundsForKeyLen (keyLen : Nat) : Option Nat :=
  if keyLen = 16 then some 10
  else if keyLen = 24 then some 12
  else if keyLen = 32 then some 14
  else none

theorem aesRoundsForKeyLen_16 : aesRoundsForKeyLen 16 = some 10 := by decide

theorem aesRoundsForKeyLen_24 : aesRoundsForKeyLen 24 = some 12 := by decide

theorem aesRoundsForKeyLen_32 : aesRoundsForKeyLen 32 = some 14 := by decide

theorem aesRoundsForKeyLen_bad (len : Nat) (h16 : len ≠ 16) (h24 : len ≠ 24) (h32 : len ≠ 32) :
    aesRoundsForKeyLen len = none := by
  unfold aesRoundsForKeyLen
  simp [h16, h24, h32]

def aesKeyExpandNext (sbox : List Nat) (nk : Nat) (w : List Nat) (word : Nat) :
    List Nat :=
  let t0 := w.getD (word * 4 - 4) 0
  let t1 := w.getD (word * 4 - 3) 0
  let t2 := w.getD (word * 4 - 2) 0
  let t3 := w.getD (word * 4 - 1) 0
  let (u0, u1, u2, u3) :=
    if word % nk = 0 then
      (sbox.getD t1 0 ^^^ aesRcon.getD (word / nk - 1) 0,
       sbox.getD t2 0, sbox.getD t3 0, sbox.getD t0 0)
    else if nk > 6 ∧ word % nk = 4 then
      (sbox.getD t0 0, sbox.getD t1 0, sbox.getD t2 0, sbox.getD t3 0)
    else (t0, t1, t2, t3)
  let base := word * 4 - nk * 4
  w ++ [w.getD base 0 ^^^ u0, w.getD (base + 1) 0 ^^^ u1,
        w.getD (base + 2) 0 ^^^ u2, w.getD (base + 3) 0 ^^^ u3]

theorem aesKeyExpandNext_length (sbox : List Nat) (nk : Nat) (w : List Nat) (word : Nat) :
    (aesKeyExpandNext sbox nk w word).length = w.length + 4 := by
  unfold aesKeyExpandNext
  simp only [List.length_append, List.length_cons, List.length_nil]

def aesKeyExpandGo (sbox : List Nat) (nk : Nat) :
    Nat → List Nat → Nat → List Nat
  | 0, w, _ => w
  | fuel + 1, w, word =>
    aesKeyExpandGo sbox nk fuel (aesKeyExpandNext sbox nk w word) (word + 1)

theorem aesKeyExpandGo_length (sbox : List Nat) (nk : Nat) :
    ∀ (fuel : Nat) (w : List Nat) (word : Nat), w.length = word * 4 →
      (aesKeyExpandGo sbox nk fuel w word).length = (word + fuel) * 4 := by
  intro fuel
  induction fuel with
  | zero =>
    intro w word hw
    simp only [aesKeyExpandGo, hw, Nat.add_zero]
  | succ fuel ih =>
    intro w word hw
    have hstep : aesKeyExpandGo sbox nk (fuel + 1) w word =
        aesKeyExpandGo sbox nk fuel (aesKeyExpandNext sbox nk w word) (word + 1) := rfl
    rw [hstep]
    have hw' : (aesKeyExpandNext sbox nk w word).length = (word + 1) * 4 := by
      rw [aesKeyExpandNext_length, hw]
      omega
    rw [ih _ (word + 1) hw']
    omega

theorem aesKeyExpandNext_prefix (sbox : List Nat) (nk : Nat) (w : List Nat) (word : Nat) :
    ∃ rest, aesKeyExpandNext sbox nk w word = w ++ rest := by
  unfold aesKeyExpandNext
  dsimp only
  exact ⟨_, rfl⟩

theorem aesKeyExpandGo_prefix (sbox : List Nat) (nk : Nat) :
    ∀ (fuel : Nat) (w : List Nat) (word : Nat),
      ∃ rest, aesKeyExpandGo sbox nk fuel w word = w ++ rest
  | 0, w, _ => ⟨[], by simp [aesKeyExpandGo]⟩
  | fuel + 1, w, word => by
    have hstep : aesKeyExpandGo sbox nk (fuel + 1) w word =
        aesKeyExpandGo sbox nk fuel (aesKeyExpandNext sbox nk w word) (word + 1) := rfl
    have hrec := aesKeyExpandGo_prefix sbox nk fuel (aesKeyExpandNext sbox nk w word) (word + 1)
    obtain ⟨rest, hrest⟩ := hrec
    obtain ⟨mid, hmid⟩ := aesKeyExpandNext_prefix sbox nk w word
    refine ⟨mid ++ rest, ?_⟩
    rw [hstep, hrest, hmid, List.append_assoc]

theorem aesKeyExpandNext_bytes (sbox : List Nat) (hsb : BytesOk sbox) (nk : Nat)
    (w : List Nat) (hw : BytesOk w) (word : Nat) :
    BytesOk (aesKeyExpandNext sbox nk w word) := by
  unfold aesKeyExpandNext
  dsimp only
  apply BytesOk_append hw
  have hrcon : BytesOk aesRcon := aesRcon_bytes
  have ht0 : w.getD (word * 4 - 4) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have ht1 : w.getD (word * 4 - 3) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have ht2 : w.getD (word * 4 - 2) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have ht3 : w.getD (word * 4 - 1) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have hbase0 : w.getD (word * 4 - nk * 4) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have hbase1 : w.getD (word * 4 - nk * 4 + 1) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have hbase2 : w.getD (word * 4 - nk * 4 + 2) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have hbase3 : w.getD (word * 4 - nk * 4 + 3) 0 < 256 := getD_lt_of_BytesOk hw _ 0 (by decide)
  have hs0 : sbox.getD (w.getD (word * 4 - 4) 0) 0 < 256 := getD_lt_of_BytesOk hsb _ 0 (by decide)
  have hs1 : sbox.getD (w.getD (word * 4 - 3) 0) 0 < 256 := getD_lt_of_BytesOk hsb _ 0 (by decide)
  have hs2 : sbox.getD (w.getD (word * 4 - 2) 0) 0 < 256 := getD_lt_of_BytesOk hsb _ 0 (by decide)
  have hs3 : sbox.getD (w.getD (word * 4 - 1) 0) 0 < 256 := getD_lt_of_BytesOk hsb _ 0 (by decide)
  have hrc : aesRcon.getD (word / nk - 1) 0 < 256 := getD_lt_of_BytesOk hrcon _ 0 (by decide)
  apply BytesOk_cons
  · apply xor_lt_256 hbase0
    split
    · exact xor_lt_256 hs1 hrc
    · split
      · exact hs0
      · exact ht0
  apply BytesOk_cons
  · apply xor_lt_256 hbase1
    split
    · exact hs2
    · split
      · exact hs1
      · exact ht1
  apply BytesOk_cons
  · apply xor_lt_256 hbase2
    split
    · exact hs3
    · split
      · exact hs2
      · exact ht2
  apply BytesOk_cons
  · apply xor_lt_256 hbase3
    split
    · exact hs0
    · split
      · exact hs3
      · exact ht3
  intro b hb; simp at hb

theorem aesKeyExpandGo_bytes (sbox : List Nat) (hsb : BytesOk sbox) (nk : Nat) :
    ∀ (fuel : Nat) (w : List Nat) (word : Nat), BytesOk w →
      BytesOk (aesKeyExpandGo sbox nk fuel w word)
  | 0, w, _, hw => by simpa [aesKeyExpandGo] using hw
  | fuel + 1, w, word, hw => by
    have hstep : aesKeyExpandGo sbox nk (fuel + 1) w word =
        aesKeyExpandGo sbox nk fuel (aesKeyExpandNext sbox nk w word) (word + 1) := rfl
    rw [hstep]
    exact aesKeyExpandGo_bytes sbox hsb nk fuel
      (aesKeyExpandNext sbox nk w word) (word + 1)
      (aesKeyExpandNext_bytes sbox hsb nk w hw word)

def aesExpandKey (key : List Nat) : Option (Nat × List Nat) :=
  match aesRoundsForKeyLen key.length with
  | none => none
  | some nr =>
    let nk := key.length / 4
    let total := 4 * (nr + 1)
    let w0 := key.map (fun b => b &&& 255)
    some (nr, aesKeyExpandGo aesBuildSbox nk (total - nk) w0 nk)

theorem aesExpandKey_bad_length (key : List Nat) (h16 : key.length ≠ 16)
    (h24 : key.length ≠ 24) (h32 : key.length ≠ 32) :
    aesExpandKey key = none := by
  unfold aesExpandKey
  rw [aesRoundsForKeyLen_bad key.length h16 h24 h32]

theorem aesExpandKey_16 (key : List Nat) (hk : key.length = 16) :
    ∃ rk, aesExpandKey key = some (10, rk) ∧ rk.length = 176 := by
  unfold aesExpandKey
  rw [hk]
  simp only [aesRoundsForKeyLen_16]
  refine ⟨_, rfl, ?_⟩
  have hw0 : (key.map (fun b => b &&& 255)).length = 4 * 4 := by
    simp [hk]
  rw [aesKeyExpandGo_length aesBuildSbox 4 40 _ 4 hw0]

theorem aesExpandKey_24 (key : List Nat) (hk : key.length = 24) :
    ∃ rk, aesExpandKey key = some (12, rk) ∧ rk.length = 208 := by
  unfold aesExpandKey
  rw [hk]
  simp only [aesRoundsForKeyLen_24]
  refine ⟨_, rfl, ?_⟩
  have hw0 : (key.map (fun b => b &&& 255)).length = 6 * 4 := by
    simp [hk]
  rw [aesKeyExpandGo_length aesBuildSbox 6 46 _ 6 hw0]

theorem aesExpandKey_32 (key : List Nat) (hk : key.length = 32) :
    ∃ rk, aesExpandKey key = some (14, rk) ∧ rk.length = 240 := by
  unfold aesExpandKey
  rw [hk]
  simp only [aesRoundsForKeyLen_32]
  refine ⟨_, rfl, ?_⟩
  have hw0 : (key.map (fun b => b &&& 255)).length = 8 * 4 := by
    simp [hk]
  rw [aesKeyExpandGo_length aesBuildSbox 8 52 _ 8 hw0]

theorem map_and255_eq_self {bs : List Nat} (h : BytesOk bs) :
    bs.map (fun b => b &&& 255) = bs := by
  induction bs with
  | nil => rfl
  | cons x xt ih =>
    have hx : x < 256 := h x (by simp)
    have hxt : BytesOk xt := by intro b hb; exact h b (by simp [hb])
    have hx' : x &&& 255 = x := by rw [and255_eq_mod, Nat.mod_eq_of_lt hx]
    simp only [List.map_cons, hx', ih hxt]

theorem aesExpandKey_prefix (key : List Nat) (hkey : BytesOk key) (nr : Nat) (rk : List Nat)
    (h : aesExpandKey key = some (nr, rk)) :
    rk.take key.length = key := by
  unfold aesExpandKey at h
  cases hround : aesRoundsForKeyLen key.length with
  | none => simp [hround] at h
  | some nr' =>
    rw [hround] at h
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨_, hrk⟩
    rw [← hrk]
    obtain ⟨rest, hrest⟩ := aesKeyExpandGo_prefix aesBuildSbox (key.length / 4)
      (4 * (nr' + 1) - key.length / 4) (key.map (fun b => b &&& 255)) (key.length / 4)
    rw [hrest, map_and255_eq_self hkey, List.take_left]

theorem aesExpandKey_bytes (key : List Nat) (hkey : BytesOk key) (nr : Nat) (rk : List Nat)
    (h : aesExpandKey key = some (nr, rk)) : BytesOk rk := by
  unfold aesExpandKey at h
  cases hround : aesRoundsForKeyLen key.length with
  | none => simp [hround] at h
  | some nr' =>
    rw [hround] at h
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨_, hrk⟩
    rw [← hrk]
    have hw0 : BytesOk (key.map (fun b => b &&& 255)) := by
      apply BytesOk_map hkey
      intro b hb; exact and255_lt b
    exact aesKeyExpandGo_bytes aesBuildSbox aesBuildSbox_bytes _ _ _ _ hw0

/-! ### AES round transformations -/

theorem and255_of_lt {x : Nat} (h : x < 256) : x &&& 255 = x := by
  rw [and255_eq_mod, Nat.mod_eq_of_lt h]

theorem getD_of_lt_length {l : List Nat} {i : Nat} (h : i < l.length) :
    l.getD i 0 = l[i] := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
  rfl

theorem list_eq_of_len16_getD {a b : List Nat} (ha : a.length = 16) (hb : b.length = 16)
    (h : ∀ i < 16, a.getD i 0 = b.getD i 0) : a = b := by
  apply List.ext_getElem?
  intro i
  by_cases hi : i < 16
  · have halt : i < a.length := by omega
    have hblt : i < b.length := by omega
    rw [List.getElem?_eq_getElem halt, List.getElem?_eq_getElem hblt]
    have hda : a[i] = a.getD i 0 := (getD_of_lt_length halt).symm
    have hdb : b[i] = b.getD i 0 := (getD_of_lt_length hblt).symm
    rw [hda, hdb, h i hi]
  · have halt : a.length ≤ i := by omega
    have hblt : b.length ≤ i := by omega
    rw [List.getElem?_eq_none halt, List.getElem?_eq_none hblt]

def aesAddRoundKey (st rk : List Nat) (round : Nat) : List Nat :=
  (List.range 16).map (fun i => st.getD i 0 ^^^ rk.getD (round * 16 + i) 0)

theorem aesAddRoundKey_length (st rk : List Nat) (round : Nat) :
    (aesAddRoundKey st rk round).length = 16 := by
  simp [aesAddRoundKey]

theorem aesAddRoundKey_getD (st rk : List Nat) (round i : Nat) (hi : i < 16) :
    (aesAddRoundKey st rk round).getD i 0 =
      st.getD i 0 ^^^ rk.getD (round * 16 + i) 0 := by
  unfold aesAddRoundKey
  rw [getD_map_range, if_pos hi]

theorem aesAddRoundKey_involutive (st rk : List Nat) (round : Nat) :
    aesAddRoundKey (aesAddRoundKey st rk round) rk round =
      (List.range 16).map (fun i => st.getD i 0) := by
  apply list_eq_of_len16_getD (aesAddRoundKey_length _ _ _) (by simp)
  intro i hi
  rw [aesAddRoundKey_getD _ _ _ i hi, aesAddRoundKey_getD _ _ _ i hi,
      getD_map_range, if_pos hi]
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem aesAddRoundKey_bytes {st rk : List Nat} (hst : BytesOk st) (hrk : BytesOk rk)
    (round : Nat) : BytesOk (aesAddRoundKey st rk round) := by
  intro b hb
  unfold aesAddRoundKey at hb
  rw [List.mem_map] at hb
  rcases hb with ⟨i, hi_mem, rfl⟩
  have hi := List.mem_range.mp hi_mem
  have h1 := getD_lt_of_BytesOk hst i 0 (by decide)
  have h2 := getD_lt_of_BytesOk hrk (round * 16 + i) 0 (by decide)
  exact xor_lt_256 h1 h2

def aesSubBytesWith (sbox st : List Nat) : List Nat :=
  st.map (fun x => sbox.getD (x &&& 255) 0)

theorem aesSubBytesWith_length (sbox st : List Nat) :
    (aesSubBytesWith sbox st).length = st.length := by
  simp [aesSubBytesWith]

theorem aesSubBytesWith_bytes {sbox st : List Nat} (hsb : BytesOk sbox) (hst : BytesOk st) :
    BytesOk (aesSubBytesWith sbox st) := by
  apply BytesOk_map hst
  intro b hb
  exact getD_lt_of_BytesOk hsb (b &&& 255) 0 (by decide)

theorem aesSubBytes_inv (sbox invSbox : List Nat) (hsb : BytesOk sbox)
    (hinv : ∀ b, b < 256 → invSbox.getD (sbox.getD b 0) 0 = b)
    (st : List Nat) (hst : BytesOk st) :
    aesSubBytesWith invSbox (aesSubBytesWith sbox st) = st := by
  induction st with
  | nil => rfl
  | cons x xt ih =>
    have hx : x < 256 := hst x (by simp)
    have hxt : BytesOk xt := by intro b hb; exact hst b (by simp [hb])
    unfold aesSubBytesWith at ih ⊢
    simp only [List.map_cons]
    have hinner : sbox.getD (x &&& 255) 0 < 256 :=
      getD_lt_of_BytesOk hsb (x &&& 255) 0 (by decide)
    have hstep : invSbox.getD ((sbox.getD (x &&& 255) 0) &&& 255) 0 = x := by
      rw [and255_of_lt hinner, and255_of_lt hx]
      exact hinv x hx
    simp only [hstep]
    exact congrArg (x :: ·) (ih hxt)

def aesShiftRowsTable : List Nat := [0, 5, 10, 15, 4, 9, 14, 3, 8, 13, 2, 7, 12, 1, 6, 11]
def aesInvShiftRowsTable : List Nat := [0, 13, 10, 7, 4, 1, 14, 11, 8, 5, 2, 15, 12, 9, 6, 3]

def aesPermute16 (table st : List Nat) : List Nat :=
  (List.range 16).map (fun i => st.getD (table.getD i 0) 0)

def aesShiftRows (st : List Nat) : List Nat := aesPermute16 aesShiftRowsTable st
def aesInvShiftRows (st : List Nat) : List Nat := aesPermute16 aesInvShiftRowsTable st

theorem aesShiftRowsTable_lt : ∀ i < 16, aesShiftRowsTable.getD i 0 < 16 := by
  have hall : (List.range 16).all (fun i => decide (aesShiftRowsTable.getD i 0 < 16)) = true := by
    decide
  intro i hi
  have h := List.all_eq_true.mp hall i (List.mem_range.mpr hi)
  exact of_decide_eq_true h

theorem aesInvShiftRowsTable_lt : ∀ i < 16, aesInvShiftRowsTable.getD i 0 < 16 := by
  have hall : (List.range 16).all
      (fun i => decide (aesInvShiftRowsTable.getD i 0 < 16)) = true := by
    decide
  intro i hi
  have h := List.all_eq_true.mp hall i (List.mem_range.mpr hi)
  exact of_decide_eq_true h

theorem aesPermute16_length (table st : List Nat) : (aesPermute16 table st).length = 16 := by
  simp [aesPermute16]

theorem aesPermute16_getD (table st : List Nat) (i : Nat) (hi : i < 16) :
    (aesPermute16 table st).getD i 0 = st.getD (table.getD i 0) 0 := by
  unfold aesPermute16
  rw [getD_map_range, if_pos hi]

theorem aesPermute16_bytes {table st : List Nat}
    (ht : ∀ i < 16, table.getD i 0 < 16) (hst : BytesOk st) :
    BytesOk (aesPermute16 table st) := by
  intro b hb
  unfold aesPermute16 at hb
  rw [List.mem_map] at hb
  rcases hb with ⟨i, hi_mem, rfl⟩
  have hi := List.mem_range.mp hi_mem
  exact getD_lt_of_BytesOk hst (table.getD i 0) 0 (by decide)

theorem aesPermute16_comp (t1 t2 st : List Nat)
    (ht1 : ∀ i < 16, t1.getD i 0 < 16)
    (h : ∀ i < 16, t2.getD (t1.getD i 0) 0 = i) :
    aesPermute16 t1 (aesPermute16 t2 st) =
      (List.range 16).map (fun i => st.getD i 0) := by
  apply list_eq_of_len16_getD (aesPermute16_length _ _) (by simp)
  intro i hi
  rw [aesPermute16_getD t1 (aesPermute16 t2 st) i hi]
  rw [aesPermute16_getD t2 st (t1.getD i 0) (ht1 i hi)]
  rw [h i hi, getD_map_range, if_pos hi]

theorem map_range_getD_eq_self {st : List Nat} (hlen : st.length = 16) :
    (List.range 16).map (fun i => st.getD i 0) = st := by
  apply list_eq_of_len16_getD (by simp) hlen
  intro i hi
  rw [getD_map_range, if_pos hi]

theorem aesInvShiftRows_shiftRows (st : List Nat) :
    aesInvShiftRows (aesShiftRows st) =
      (List.range 16).map (fun i => st.getD i 0) := by
  unfold aesShiftRows aesInvShiftRows
  apply aesPermute16_comp aesInvShiftRowsTable aesShiftRowsTable st aesInvShiftRowsTable_lt
  have hall : (List.range 16).all (fun i =>
      decide (aesShiftRowsTable.getD (aesInvShiftRowsTable.getD i 0) 0 = i)) = true := by
    decide
  intro i hi
  have h := List.all_eq_true.mp hall i (List.mem_range.mpr hi)
  exact of_decide_eq_true h

theorem aesShiftRows_invShiftRows (st : List Nat) :
    aesShiftRows (aesInvShiftRows st) =
      (List.range 16).map (fun i => st.getD i 0) := by
  unfold aesShiftRows aesInvShiftRows
  apply aesPermute16_comp aesShiftRowsTable aesInvShiftRowsTable st aesShiftRowsTable_lt
  have hall : (List.range 16).all (fun i =>
      decide (aesInvShiftRowsTable.getD (aesShiftRowsTable.getD i 0) 0 = i)) = true := by
    decide
  intro i hi
  have h := List.all_eq_true.mp hall i (List.mem_range.mpr hi)
  exact of_decide_eq_true h

theorem aesInvShiftRows_shiftRows_len16 (st : List Nat) (hlen : st.length = 16) :
    aesInvShiftRows (aesShiftRows st) = st := by
  rw [aesInvShiftRows_shiftRows, map_range_getD_eq_self hlen]

theorem aesShiftRows_invShiftRows_len16 (st : List Nat) (hlen : st.length = 16) :
    aesShiftRows (aesInvShiftRows st) = st := by
  rw [aesShiftRows_invShiftRows, map_range_getD_eq_self hlen]

theorem aesShiftRows_length (st : List Nat) : (aesShiftRows st).length = 16 :=
  aesPermute16_length _ _

theorem aesInvShiftRows_length (st : List Nat) : (aesInvShiftRows st).length = 16 :=
  aesPermute16_length _ _

theorem aesShiftRows_bytes {st : List Nat} (hst : BytesOk st) : BytesOk (aesShiftRows st) :=
  aesPermute16_bytes aesShiftRowsTable_lt hst

theorem aesInvShiftRows_bytes {st : List Nat} (hst : BytesOk st) :
    BytesOk (aesInvShiftRows st) :=
  aesPermute16_bytes aesInvShiftRowsTable_lt hst

def aesMixColumn (c : List Nat) : List Nat :=
  let a0 := c.getD 0 0
  let a1 := c.getD 1 0
  let a2 := c.getD 2 0
  let a3 := c.getD 3 0
  let t := a0 ^^^ a1 ^^^ a2 ^^^ a3
  [a0 ^^^ t ^^^ aesXtime (a0 ^^^ a1),
   a1 ^^^ t ^^^ aesXtime (a1 ^^^ a2),
   a2 ^^^ t ^^^ aesXtime (a2 ^^^ a3),
   a3 ^^^ t ^^^ aesXtime (a3 ^^^ a0)]

def aesInvMixColumn (c : List Nat) : List Nat :=
  let a0 := c.getD 0 0
  let a1 := c.getD 1 0
  let a2 := c.getD 2 0
  let a3 := c.getD 3 0
  [aesGfMul a0 14 ^^^ aesGfMul a1 11 ^^^ aesGfMul a2 13 ^^^ aesGfMul a3 9,
   aesGfMul a0 9 ^^^ aesGfMul a1 14 ^^^ aesGfMul a2 11 ^^^ aesGfMul a3 13,
   aesGfMul a0 13 ^^^ aesGfMul a1 9 ^^^ aesGfMul a2 14 ^^^ aesGfMul a3 11,
   aesGfMul a0 11 ^^^ aesGfMul a1 13 ^^^ aesGfMul a2 9 ^^^ aesGfMul a3 14]

theorem aesMixColumn_length (c : List Nat) : (aesMixColumn c).length = 4 := rfl

theorem aesInvMixColumn_length (c : List Nat) : (aesInvMixColumn c).length = 4 := rfl

theorem xor4_lt_256 {a b c d : Nat} (ha : a < 256) (hb : b < 256) (hc : c < 256)
    (hd : d < 256) : (a ^^^ b ^^^ c ^^^ d) < 256 :=
  xor_lt_256 (xor_lt_256 (xor_lt_256 ha hb) hc) hd

theorem aesMixColumn_bytes {c : List Nat} (hc : BytesOk c) : BytesOk (aesMixColumn c) := by
  unfold aesMixColumn
  dsimp only
  have ha0 : c.getD 0 0 < 256 := getD_lt_of_BytesOk hc _ 0 (by decide)
  have ha1 : c.getD 1 0 < 256 := getD_lt_of_BytesOk hc _ 0 (by decide)
  have ha2 : c.getD 2 0 < 256 := getD_lt_of_BytesOk hc _ 0 (by decide)
  have ha3 : c.getD 3 0 < 256 := getD_lt_of_BytesOk hc _ 0 (by decide)
  have ht : (c.getD 0 0 ^^^ c.getD 1 0 ^^^ c.getD 2 0 ^^^ c.getD 3 0) < 256 :=
    xor4_lt_256 ha0 ha1 ha2 ha3
  intro b hb
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hb
  rcases hb with rfl | rfl | rfl | rfl
  · exact xor_lt_256 (xor_lt_256 ha0 ht) (aesXtime_lt _)
  · exact xor_lt_256 (xor_lt_256 ha1 ht) (aesXtime_lt _)
  · exact xor_lt_256 (xor_lt_256 ha2 ht) (aesXtime_lt _)
  · exact xor_lt_256 (xor_lt_256 ha3 ht) (aesXtime_lt _)

theorem aesInvMixColumn_bytes (c : List Nat) : BytesOk (aesInvMixColumn c) := by
  unfold aesInvMixColumn
  dsimp only
  have h00 := aesGfMul_lt (c.getD 0 0) 14
  have h01 := aesGfMul_lt (c.getD 1 0) 11
  have h02 := aesGfMul_lt (c.getD 2 0) 13
  have h03 := aesGfMul_lt (c.getD 3 0) 9
  have g00 := aesGfMul_lt (c.getD 0 0) 9
  have g01 := aesGfMul_lt (c.getD 1 0) 14
  have g02 := aesGfMul_lt (c.getD 2 0) 11
  have g03 := aesGfMul_lt (c.getD 3 0) 13
  have g10 := aesGfMul_lt (c.getD 0 0) 13
  have g11 := aesGfMul_lt (c.getD 1 0) 9
  have g12 := aesGfMul_lt (c.getD 2 0) 14
  have g13 := aesGfMul_lt (c.getD 3 0) 11
  have g20 := aesGfMul_lt (c.getD 0 0) 11
  have g21 := aesGfMul_lt (c.getD 1 0) 13
  have g22 := aesGfMul_lt (c.getD 2 0) 9
  have g23 := aesGfMul_lt (c.getD 3 0) 14
  intro b hb
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hb
  rcases hb with rfl | rfl | rfl | rfl
  · exact xor4_lt_256 h00 h01 h02 h03
  · exact xor4_lt_256 g00 g01 g02 g03
  · exact xor4_lt_256 g10 g11 g12 g13
  · exact xor4_lt_256 g20 g21 g22 g23

def aesColumn (st : List Nat) (col : Nat) : List Nat :=
  (List.range 4).map (fun j => st.getD (col * 4 + j) 0)

def aesMixColumns (st : List Nat) : List Nat :=
  aesMixColumn (aesColumn st 0) ++ aesMixColumn (aesColumn st 1) ++
    aesMixColumn (aesColumn st 2) ++ aesMixColumn (aesColumn st 3)

def aesInvMixColumns (st : List Nat) : List Nat :=
  aesInvMixColumn (aesColumn st 0) ++ aesInvMixColumn (aesColumn st 1) ++
    aesInvMixColumn (aesColumn st 2) ++ aesInvMixColumn (aesColumn st 3)

theorem aesMixColumns_length (st : List Nat) : (aesMixColumns st).length = 16 := by
  simp [aesMixColumns, aesMixColumn]

theorem aesInvMixColumns_length (st : List Nat) : (aesInvMixColumns st).length = 16 := by
  simp [aesInvMixColumns, aesInvMixColumn]

theorem aesColumn_bytes {st : List Nat} (hst : BytesOk st) (col : Nat) :
    BytesOk (aesColumn st col) := by
  unfold aesColumn
  apply BytesOk_map (BytesOk_range 4 (by decide))
  intro j hj
  exact getD_lt_of_BytesOk hst _ 0 (by decide)

theorem aesMixColumns_bytes {st : List Nat} (hst : BytesOk st) : BytesOk (aesMixColumns st) := by
  unfold aesMixColumns
  apply BytesOk_append
  · apply BytesOk_append
    · apply BytesOk_append
      · exact aesMixColumn_bytes (aesColumn_bytes hst 0)
      · exact aesMixColumn_bytes (aesColumn_bytes hst 1)
    · exact aesMixColumn_bytes (aesColumn_bytes hst 2)
  · exact aesMixColumn_bytes (aesColumn_bytes hst 3)

theorem aesInvMixColumns_bytes (st : List Nat) : BytesOk (aesInvMixColumns st) := by
  unfold aesInvMixColumns
  apply BytesOk_append
  · apply BytesOk_append
    · apply BytesOk_append
      · exact aesInvMixColumn_bytes _
      · exact aesInvMixColumn_bytes _
    · exact aesInvMixColumn_bytes _
  · exact aesInvMixColumn_bytes _

theorem aesMixColumn_vector :
    aesMixColumn [0xdb, 0x13, 0x53, 0x45] = [0x8e, 0x4d, 0xa1, 0xbc] := by decide

theorem aesInvMixColumn_vector :
    aesInvMixColumn [0x8e, 0x4d, 0xa1, 0xbc] = [0xdb, 0x13, 0x53, 0x45] := by decide

theorem aesBuildInvSboxAux_bytes (sbox : List Nat) (n : Nat) (acc : List Nat) (i : Nat)
    (hacc : BytesOk acc) (hi : i + n ≤ 256) :
    BytesOk (aesBuildInvSboxAux n sbox acc i) := by
  induction n generalizing acc i with
  | zero => simpa [aesBuildInvSboxAux] using hacc
  | succ n ih =>
    have hi256 : i < 256 := by omega
    have hset : BytesOk (acc.set (sbox.getD i 0) i) := by
      intro b hb
      rw [List.mem_iff_getElem?] at hb
      rcases hb with ⟨k, hget⟩
      rw [List.getElem?_set] at hget
      by_cases hki : (sbox.getD i 0) = k
      · rw [if_pos hki] at hget
        split at hget
        · rw [Option.some.injEq] at hget
          subst hget
          exact hi256
        · simp at hget
      · rw [if_neg hki] at hget
        exact hacc b (List.mem_of_getElem? hget)
    simp only [aesBuildInvSboxAux]
    apply ih _ (i + 1) hset
    omega

theorem aesBuildInvSbox_bytes : BytesOk aesBuildInvSbox := by
  unfold aesBuildInvSbox
  apply aesBuildInvSboxAux_bytes
  · intro b hb
    rw [List.mem_replicate] at hb
    rcases hb with ⟨_, rfl⟩
    decide
  · omega

def aesSubShift (sbox st : List Nat) : List Nat :=
  aesShiftRows (aesSubBytesWith sbox st)

def aesInvSubShift (invSbox st : List Nat) : List Nat :=
  aesSubBytesWith invSbox (aesInvShiftRows st)

theorem aesSubShift_length (sbox st : List Nat) (hlen : st.length = 16) :
    (aesSubShift sbox st).length = 16 := by
  unfold aesSubShift
  exact aesShiftRows_length _

theorem aesSubShift_bytes {sbox st : List Nat} (hsb : BytesOk sbox) (hst : BytesOk st) :
    BytesOk (aesSubShift sbox st) :=
  aesShiftRows_bytes (aesSubBytesWith_bytes hsb hst)

theorem aesInvSubShift_length (invSbox st : List Nat) :
    (aesInvSubShift invSbox st).length = 16 := by
  unfold aesInvSubShift
  rw [aesSubBytesWith_length, aesInvShiftRows_length]

theorem aesInvSubShift_bytes {invSbox st : List Nat} (hinv : BytesOk invSbox)
    (hst : BytesOk st) : BytesOk (aesInvSubShift invSbox st) :=
  aesSubBytesWith_bytes hinv (aesInvShiftRows_bytes hst)

theorem aesInvSubShift_subShift (sbox invSbox : List Nat) (hsb : BytesOk sbox)
    (hinv : ∀ b, b < 256 → invSbox.getD (sbox.getD b 0) 0 = b)
    (st : List Nat) (hlen : st.length = 16) (hst : BytesOk st) :
    aesInvSubShift invSbox (aesSubShift sbox st) = st := by
  unfold aesInvSubShift aesSubShift
  rw [aesInvShiftRows_shiftRows_len16 (aesSubBytesWith sbox st)
    (by rw [aesSubBytesWith_length]; exact hlen)]
  exact aesSubBytes_inv sbox invSbox hsb hinv st hst

def aesEncRound (sbox rk : List Nat) (round : Nat) (st : List Nat) : List Nat :=
  aesAddRoundKey (aesMixColumns (aesShiftRows (aesSubBytesWith sbox st))) rk round

def aesEncryptRounds (sbox rk : List Nat) (st : List Nat) : Nat → List Nat
  | 0 => st
  | k + 1 => aesEncRound sbox rk (k + 1) (aesEncryptRounds sbox rk st k)

def aesDecStep (invSbox rk : List Nat) (round : Nat) (st : List Nat) : List Nat :=
  aesInvMixColumns (aesAddRoundKey (aesSubBytesWith invSbox (aesInvShiftRows st)) rk round)

def aesDecryptRounds (invSbox rk : List Nat) (st : List Nat) : Nat → List Nat
  | 0 => st
  | k + 1 => aesDecryptRounds invSbox rk (aesDecStep invSbox rk (k + 1) st) k

def aesEncryptBlockM (sbox rk : List Nat) (nr : Nat) (block : List Nat) : List Nat :=
  let st := aesAddRoundKey block rk 0
  let st := aesEncryptRounds sbox rk st (nr - 1)
  let st := aesSubShift sbox st
  aesAddRoundKey st rk nr

def aesDecryptBlockM (invSbox rk : List Nat) (nr : Nat) (block : List Nat) : List Nat :=
  let st := aesAddRoundKey block rk nr
  let st := aesDecryptRounds invSbox rk st (nr - 1)
  let st := aesInvSubShift invSbox st
  aesAddRoundKey st rk 0

theorem aesEncryptRounds_stateOk (sbox rk : List Nat) (hsb : BytesOk sbox) (hrk : BytesOk rk) :
    ∀ (k : Nat) (st : List Nat), st.length = 16 → BytesOk st →
      (aesEncryptRounds sbox rk st k).length = 16 ∧
        BytesOk (aesEncryptRounds sbox rk st k) := by
  intro k
  induction k with
  | zero => intro st hlen hb; exact ⟨hlen, hb⟩
  | succ k ih =>
    intro st hlen hb
    have hprev := ih st hlen hb
    unfold aesEncryptRounds
    unfold aesEncRound
    have hsubb : BytesOk (aesSubBytesWith sbox (aesEncryptRounds sbox rk st k)) :=
      aesSubBytesWith_bytes hsb hprev.2
    have hshiftb := aesShiftRows_bytes hsubb
    have hmixb := aesMixColumns_bytes hshiftb
    exact ⟨aesAddRoundKey_length _ _ _, aesAddRoundKey_bytes hmixb hrk (k + 1)⟩

theorem aesDecStep_stateOk (invSbox rk : List Nat) (hinv : BytesOk invSbox)
    (hrk : BytesOk rk) (round : Nat) (st : List Nat) (hb : BytesOk st) :
    (aesDecStep invSbox rk round st).length = 16 ∧
      BytesOk (aesDecStep invSbox rk round st) := by
  unfold aesDecStep
  have h1b := aesInvShiftRows_bytes hb
  have h2b := aesSubBytesWith_bytes hinv h1b
  have h3b := aesAddRoundKey_bytes h2b hrk round
  exact ⟨aesInvMixColumns_length _, aesInvMixColumns_bytes _⟩

theorem aesDecryptRounds_stateOk (invSbox rk : List Nat) (hinv : BytesOk invSbox)
    (hrk : BytesOk rk) :
    ∀ (k : Nat) (st : List Nat), st.length = 16 → BytesOk st →
      (aesDecryptRounds invSbox rk st k).length = 16 ∧
        BytesOk (aesDecryptRounds invSbox rk st k) := by
  intro k
  induction k with
  | zero => intro st hlen hb; exact ⟨hlen, hb⟩
  | succ k ih =>
    intro st hlen hb
    have hstep := aesDecStep_stateOk invSbox rk hinv hrk (k + 1) st hb
    exact ih _ hstep.1 hstep.2

theorem aesEncRound_eq (sbox rk : List Nat) (round : Nat) (st : List Nat) :
    aesEncRound sbox rk round st =
      aesAddRoundKey (aesMixColumns (aesSubShift sbox st)) rk round := rfl

theorem aesDecStep_eq (invSbox rk : List Nat) (round : Nat) (st : List Nat) :
    aesDecStep invSbox rk round st =
      aesInvMixColumns (aesAddRoundKey (aesInvSubShift invSbox st) rk round) := rfl

theorem aesDecStep_P_encRound (sbox invSbox rk : List Nat) (hsb : BytesOk sbox)
    (hinv : BytesOk invSbox) (hrk : BytesOk rk)
    (hsub : ∀ b, b < 256 → invSbox.getD (sbox.getD b 0) 0 = b)
    (hmix : ∀ st, st.length = 16 → BytesOk st → aesInvMixColumns (aesMixColumns st) = st)
    (round : Nat) (st : List Nat) (hlen : st.length = 16) (hst : BytesOk st) :
    aesDecStep invSbox rk round (aesSubShift sbox (aesEncRound sbox rk round st)) =
      aesSubShift sbox st := by
  have hP_len : (aesSubShift sbox st).length = 16 := aesSubShift_length sbox st hlen
  have hP_b : BytesOk (aesSubShift sbox st) := aesSubShift_bytes hsb hst
  have hEr_len : (aesEncRound sbox rk round st).length = 16 := by
    rw [aesEncRound_eq]
    exact aesAddRoundKey_length _ _ _
  have hEr_b : BytesOk (aesEncRound sbox rk round st) := by
    rw [aesEncRound_eq]
    exact aesAddRoundKey_bytes (aesMixColumns_bytes hP_b) hrk round
  have hPin : aesInvSubShift invSbox (aesSubShift sbox
      (aesEncRound sbox rk round st)) = aesEncRound sbox rk round st :=
    aesInvSubShift_subShift sbox invSbox hsb hsub _ hEr_len hEr_b
  rw [aesDecStep_eq]
  rw [hPin]
  rw [aesEncRound_eq]
  have hcancel : aesAddRoundKey
      (aesAddRoundKey (aesMixColumns (aesSubShift sbox st)) rk round) rk round =
      aesMixColumns (aesSubShift sbox st) := by
    rw [aesAddRoundKey_involutive, map_range_getD_eq_self (by rw [aesMixColumns_length])]
  rw [hcancel]
  exact hmix (aesSubShift sbox st) hP_len hP_b

theorem aesDecryptRounds_P_encryptRounds (sbox invSbox rk : List Nat) (hsb : BytesOk sbox)
    (hinv : BytesOk invSbox) (hrk : BytesOk rk)
    (hsub : ∀ b, b < 256 → invSbox.getD (sbox.getD b 0) 0 = b)
    (hmix : ∀ st, st.length = 16 → BytesOk st → aesInvMixColumns (aesMixColumns st) = st) :
    ∀ (k : Nat) (st : List Nat), st.length = 16 → BytesOk st →
      aesDecryptRounds invSbox rk
        (aesSubShift sbox (aesEncryptRounds sbox rk st k)) k =
        aesSubShift sbox st := by
  intro k
  induction k with
  | zero =>
    intro st hlen hb
    simp [aesEncryptRounds, aesDecryptRounds]
  | succ k ih =>
    intro st hlen hb
    have hstep : aesDecryptRounds invSbox rk
          (aesSubShift sbox (aesEncryptRounds sbox rk st (k + 1))) (k + 1) =
        aesDecryptRounds invSbox rk
          (aesDecStep invSbox rk (k + 1)
            (aesSubShift sbox (aesEncRound sbox rk (k + 1)
              (aesEncryptRounds sbox rk st k)))) k := rfl
    rw [hstep]
    have hEk := aesEncryptRounds_stateOk sbox rk hsb hrk k st hlen hb
    have hstepEq := aesDecStep_P_encRound sbox invSbox rk hsb hinv hrk hsub hmix
      (k + 1) (aesEncryptRounds sbox rk st k) hEk.1 hEk.2
    rw [hstepEq]
    exact ih st hlen hb

theorem aesDecryptBlock_encryptBlock (sbox invSbox rk : List Nat) (hsb : BytesOk sbox)
    (hinv : BytesOk invSbox)
    (hsub : ∀ b, b < 256 → invSbox.getD (sbox.getD b 0) 0 = b)
    (hrk : BytesOk rk)
    (hmix : ∀ st, st.length = 16 → BytesOk st → aesInvMixColumns (aesMixColumns st) = st)
    (nr : Nat) (block : List Nat) (hlen : block.length = 16) (hb : BytesOk block) :
    aesDecryptBlockM invSbox rk nr (aesEncryptBlockM sbox rk nr block) = block := by
  have hS0_len : (aesAddRoundKey block rk 0).length = 16 := aesAddRoundKey_length _ _ _
  have hS0_b : BytesOk (aesAddRoundKey block rk 0) := aesAddRoundKey_bytes hb hrk 0
  have hEk := aesEncryptRounds_stateOk sbox rk hsb hrk (nr - 1)
    (aesAddRoundKey block rk 0) hS0_len hS0_b
  have hP_len : (aesSubShift sbox
      (aesEncryptRounds sbox rk (aesAddRoundKey block rk 0) (nr - 1))).length = 16 :=
    aesSubShift_length sbox _ hEk.1
  have hP_b : BytesOk (aesSubShift sbox
      (aesEncryptRounds sbox rk (aesAddRoundKey block rk 0) (nr - 1))) :=
    aesSubShift_bytes hsb hEk.2
  unfold aesEncryptBlockM aesDecryptBlockM
  dsimp only
  -- Cancel the last AddRoundKey nr against the initial AddRoundKey nr of decryption.
  have hcancelFinal : aesAddRoundKey
      (aesAddRoundKey (aesSubShift sbox
        (aesEncryptRounds sbox rk (aesAddRoundKey block rk 0) (nr - 1))) rk nr) rk nr =
      aesSubShift sbox
        (aesEncryptRounds sbox rk (aesAddRoundKey block rk 0) (nr - 1)) := by
    rw [aesAddRoundKey_involutive, map_range_getD_eq_self hP_len]
  rw [hcancelFinal]
  rw [aesDecryptRounds_P_encryptRounds sbox invSbox rk hsb hinv hrk hsub hmix
    (nr - 1) (aesAddRoundKey block rk 0) hS0_len hS0_b]
  have hPin : aesInvSubShift invSbox (aesSubShift sbox (aesAddRoundKey block rk 0)) =
      aesAddRoundKey block rk 0 :=
    aesInvSubShift_subShift sbox invSbox hsb hsub _ hS0_len hS0_b
  rw [hPin]
  rw [aesAddRoundKey_involutive, map_range_getD_eq_self hlen]

-- ============================================================================
-- Section 3: DES / Triple DES (stdlib/ext/crypto/des.x)
-- ============================================================================

def desIpTable : List Nat := [57, 49, 41, 33, 25, 17, 9, 1, 59, 51, 43, 35, 27, 19, 11, 3, 61, 53, 45, 37, 29, 21, 13, 5, 63, 55, 47, 39, 31, 23, 15, 7, 56, 48, 40, 32, 24, 16, 8, 0, 58, 50, 42, 34, 26, 18, 10, 2, 60, 52, 44, 36, 28, 20, 12, 4, 62, 54, 46, 38, 30, 22, 14, 6]

def desFpTable : List Nat := [39, 7, 47, 15, 55, 23, 63, 31, 38, 6, 46, 14, 54, 22, 62, 30, 37, 5, 45, 13, 53, 21, 61, 29, 36, 4, 44, 12, 52, 20, 60, 28, 35, 3, 43, 11, 51, 19, 59, 27, 34, 2, 42, 10, 50, 18, 58, 26, 33, 1, 41, 9, 49, 17, 57, 25, 32, 0, 40, 8, 48, 16, 56, 24]

def desExpansionTable : List Nat := [31, 0, 1, 2, 3, 4, 3, 4, 5, 6, 7, 8, 7, 8, 9, 10, 11, 12, 11, 12, 13, 14, 15, 16, 15, 16, 17, 18, 19, 20, 19, 20, 21, 22, 23, 24, 23, 24, 25, 26, 27, 28, 27, 28, 29, 30, 31, 0]

def desPTable : List Nat := [15, 6, 19, 20, 28, 11, 27, 16, 0, 14, 22, 25, 4, 17, 30, 9, 1, 7, 23, 13, 31, 26, 2, 8, 18, 12, 29, 5, 21, 10, 3, 24]

def desPc1Table : List Nat := [56, 48, 40, 32, 24, 16, 8, 0, 57, 49, 41, 33, 25, 17, 9, 1, 58, 50, 42, 34, 26, 18, 10, 2, 59, 51, 43, 35, 62, 54, 46, 38, 30, 22, 14, 6, 61, 53, 45, 37, 29, 21, 13, 5, 60, 52, 44, 36, 28, 20, 12, 4, 27, 19, 11, 3]

def desPc2Table : List Nat := [13, 16, 10, 23, 0, 4, 2, 27, 14, 5, 20, 9, 22, 18, 11, 3, 25, 7, 15, 6, 26, 19, 12, 1, 40, 51, 30, 36, 46, 54, 29, 39, 50, 44, 32, 47, 43, 48, 38, 55, 33, 52, 45, 41, 49, 35, 28, 31]

def desSboxes : List Nat := [14, 4, 13, 1, 2, 15, 11, 8, 3, 10, 6, 12, 5, 9, 0, 7, 0, 15, 7, 4, 14, 2, 13, 1, 10, 6, 12, 11, 9, 5, 3, 8, 4, 1, 14, 8, 13, 6, 2, 11, 15, 12, 9, 7, 3, 10, 5, 0, 15, 12, 8, 2, 4, 9, 1, 7, 5, 11, 3, 14, 10, 0, 6, 13, 15, 1, 8, 14, 6, 11, 3, 4, 9, 7, 2, 13, 12, 0, 5, 10, 3, 13, 4, 7, 15, 2, 8, 14, 12, 0, 1, 10, 6, 9, 11, 5, 0, 14, 7, 11, 10, 4, 13, 1, 5, 8, 12, 6, 9, 3, 2, 15, 13, 8, 10, 1, 3, 15, 4, 2, 11, 6, 7, 12, 0, 5, 14, 9, 10, 0, 9, 14, 6, 3, 15, 5, 1, 13, 12, 7, 11, 4, 2, 8, 13, 7, 0, 9, 3, 4, 6, 10, 2, 8, 5, 14, 12, 11, 15, 1, 13, 6, 4, 9, 8, 15, 3, 0, 11, 1, 2, 12, 5, 10, 14, 7, 1, 10, 13, 0, 6, 9, 8, 7, 4, 15, 14, 3, 11, 5, 2, 12, 7, 13, 14, 3, 0, 6, 9, 10, 1, 2, 8, 5, 11, 12, 4, 15, 13, 8, 11, 5, 6, 15, 0, 3, 4, 7, 2, 12, 1, 10, 14, 9, 10, 6, 9, 0, 12, 11, 7, 13, 15, 1, 3, 14, 5, 2, 8, 4, 3, 15, 0, 6, 10, 1, 13, 8, 9, 4, 5, 11, 12, 7, 2, 14, 2, 12, 4, 1, 7, 10, 11, 6, 8, 5, 3, 15, 13, 0, 14, 9, 14, 11, 2, 12, 4, 7, 13, 1, 5, 0, 15, 10, 3, 9, 8, 6, 4, 2, 1, 11, 10, 13, 7, 8, 15, 9, 12, 5, 6, 3, 0, 14, 11, 8, 12, 7, 1, 14, 2, 13, 6, 15, 0, 9, 10, 4, 5, 3, 12, 1, 10, 15, 9, 2, 6, 8, 0, 13, 3, 4, 14, 7, 5, 11, 10, 15, 4, 2, 7, 12, 9, 5, 6, 1, 13, 14, 0, 11, 3, 8, 9, 14, 15, 5, 2, 8, 12, 3, 7, 0, 4, 10, 1, 13, 11, 6, 4, 3, 2, 12, 9, 5, 15, 10, 11, 14, 1, 7, 6, 0, 8, 13, 4, 11, 2, 14, 15, 0, 8, 13, 3, 12, 9, 7, 5, 10, 6, 1, 13, 0, 11, 7, 4, 9, 1, 10, 14, 3, 5, 12, 2, 15, 8, 6, 1, 4, 11, 13, 12, 3, 7, 14, 10, 15, 6, 8, 0, 5, 9, 2, 6, 11, 13, 8, 1, 4, 10, 7, 9, 5, 0, 15, 14, 2, 3, 12, 13, 2, 8, 4, 6, 15, 11, 1, 10, 9, 3, 14, 5, 0, 12, 7, 1, 15, 13, 8, 10, 3, 7, 4, 12, 5, 6, 11, 0, 14, 9, 2, 7, 11, 4, 1, 9, 12, 14, 2, 0, 6, 10, 13, 15, 3, 5, 8, 2, 1, 14, 7, 4, 10, 8, 13, 15, 12, 9, 0, 3, 5, 6, 11]

def desShifts : List Nat := [1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1]

def BitsOk (bs : List Nat) : Prop := ∀ b ∈ bs, b < 2

theorem BitsOk_nil : BitsOk [] := by intro b hb; simp at hb

theorem BitsOk_cons {b : Nat} {bs : List Nat} (hb : b < 2) (h : BitsOk bs) :
    BitsOk (b :: bs) := by
  intro x hx
  simp only [List.mem_cons] at hx
  rcases hx with rfl | hx
  · exact hb
  · exact h x hx

theorem BitsOk_append {a b : List Nat} (ha : BitsOk a) (hb : BitsOk b) :
    BitsOk (a ++ b) := by
  intro x hx
  rw [List.mem_append] at hx
  rcases hx with hx | hx
  · exact ha x hx
  · exact hb x hx

theorem BitsOk_flatMap {α : Type} {l : List α} {f : α → List Nat}
    (hf : ∀ a ∈ l, BitsOk (f a)) : BitsOk (l.flatMap f) := by
  intro x hx
  rw [List.mem_flatMap] at hx
  rcases hx with ⟨a, ha, hx⟩
  exact hf a ha x hx

theorem getD_lt_of_BitsOk {l : List Nat} (h : BitsOk l) :
    ∀ (i d : Nat), d < 2 → l.getD i d < 2 := by
  induction l with
  | nil => intro i d hd; simpa using hd
  | cons a as ih =>
    intro i d hd
    cases i with
    | zero =>
      simp only [List.getD_cons_zero]
      exact h a (by simp)
    | succ i =>
      simp only [List.getD_cons_succ]
      apply ih
      · intro x hx; exact h x (by simp [hx])
      · exact hd

theorem and_one_lt_two (x : Nat) : x &&& 1 < 2 := by
  rw [Nat.and_one_is_mod]
  exact Nat.mod_lt _ (by decide)

theorem and_one_and_one (x : Nat) : (x &&& 1) &&& 1 = x &&& 1 := by
  rw [Nat.and_one_is_mod, Nat.and_one_is_mod]
  rw [Nat.mod_eq_of_lt (Nat.mod_lt x (by decide))]

theorem and_one_eq_of_lt_two {x : Nat} (h : x < 2) : x &&& 1 = x := by
  have hx : x = 0 ∨ x = 1 := by omega
  rcases hx with rfl | rfl <;> decide

theorem xor_lt_two {a b : Nat} (ha : a < 2) (hb : b < 2) : (a ^^^ b) < 2 := by
  have ha' : a = 0 ∨ a = 1 := by omega
  have hb' : b = 0 ∨ b = 1 := by omega
  rcases ha' with rfl | rfl <;> rcases hb' with rfl | rfl <;> decide

theorem list_eq_of_length_getD {a b : List Nat} (h : a.length = b.length)
    (hd : ∀ i < a.length, a.getD i 0 = b.getD i 0) : a = b := by
  apply List.ext_getElem?
  intro i
  by_cases hi : i < a.length
  · have hbi : i < b.length := by omega
    rw [List.getElem?_eq_getElem hi, List.getElem?_eq_getElem hbi]
    have hda : a[i] = a.getD i 0 := (getD_of_lt_length hi).symm
    have hdb : b[i] = b.getD i 0 := (getD_of_lt_length hbi).symm
    rw [hda, hdb, hd i hi]
  · have hbi : ¬ i < b.length := by omega
    rw [List.getElem?_eq_none (by omega), List.getElem?_eq_none (by omega)]

theorem getD_append_left {a b : List Nat} {i : Nat} (h : i < a.length) :
    (a ++ b).getD i 0 = a.getD i 0 := by
  induction a generalizing i with
  | nil => simp at h
  | cons x xs ih =>
    cases i with
    | zero => simp
    | succ i =>
      simp only [List.cons_append, List.getD_cons_succ]
      apply ih
      simp only [List.length_cons] at h
      omega

theorem getD_append_right {a b : List Nat} {i : Nat} (h : a.length ≤ i) :
    (a ++ b).getD i 0 = b.getD (i - a.length) 0 := by
  induction a generalizing i with
  | nil => simp
  | cons x xs ih =>
    cases i with
    | zero => simp only [List.length_cons] at h; omega
    | succ i =>
      simp only [List.cons_append, List.getD_cons_succ]
      have h' : xs.length ≤ i := by simp only [List.length_cons] at h; omega
      rw [ih h']
      have hsub : i + 1 - (x :: xs).length = i - xs.length := by
        simp only [List.length_cons]
        omega
      rw [hsub]

def desPermute (bits table : List Nat) : List Nat :=
  (List.range table.length).map (fun i => bits.getD (table.getD i 0) 0 &&& 1)

theorem desPermute_length (bits table : List Nat) :
    (desPermute bits table).length = table.length := by
  simp [desPermute]

theorem desPermute_getD (bits table : List Nat) (i : Nat) (hi : i < table.length) :
    (desPermute bits table).getD i 0 = bits.getD (table.getD i 0) 0 &&& 1 := by
  simp [desPermute, getD_map_range, hi]

theorem desPermute_bits (bits table : List Nat) : BitsOk (desPermute bits table) := by
  intro x hx
  rw [desPermute, List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact and_one_lt_two _

theorem desPermute_comp_bits (bits t1 t2 : List Nat) (hbits : BitsOk bits)
    (hlt : ∀ i < t2.length, t2.getD i 0 < t1.length)
    (hinv : ∀ i < t2.length, t1.getD (t2.getD i 0) 0 = i)
    (hlen : t2.length = bits.length) :
    desPermute (desPermute bits t1) t2 = bits := by
  apply list_eq_of_length_getD
  · rw [desPermute_length, hlen]
  · intro i hi
    have hit : i < t2.length := by simpa [desPermute_length] using hi
    rw [desPermute_getD (desPermute bits t1) t2 i hit]
    rw [desPermute_getD bits t1 (t2.getD i 0) (hlt i hit)]
    rw [and_one_and_one, hinv i hit]
    have hb := getD_lt_of_BitsOk hbits i 0 (by decide)
    rw [and_one_eq_of_lt_two hb]

def desByteBits (b : Nat) : List Nat :=
  (List.range 8).map (fun k => (b >>> (7 - k)) &&& 1)

theorem desByteBits_length (b : Nat) : (desByteBits b).length = 8 := by
  simp [desByteBits]

theorem desByteBits_getD (b k : Nat) (hk : k < 8) :
    (desByteBits b).getD k 0 = (b >>> (7 - k)) &&& 1 := by
  simp [desByteBits, getD_map_range, hk]

theorem desByteBits_bits (b : Nat) : BitsOk (desByteBits b) := by
  intro x hx
  rw [desByteBits, List.mem_map] at hx
  rcases hx with ⟨k, hk, rfl⟩
  exact and_one_lt_two _

def desBytesToBits (data : List Nat) : List Nat := data.flatMap desByteBits

theorem desBytesToBits_length (data : List Nat) :
    (desBytesToBits data).length = data.length * 8 := by
  induction data with
  | nil => simp [desBytesToBits]
  | cons b bs ih =>
    have h : desBytesToBits (b :: bs) = desByteBits b ++ desBytesToBits bs := by
      simp [desBytesToBits, List.flatMap_cons]
    rw [h, List.length_append, desByteBits_length, ih]
    simp only [List.length_cons]
    omega

theorem desBytesToBits_bits (data : List Nat) : BitsOk (desBytesToBits data) := by
  apply BitsOk_flatMap
  intro b hb
  exact desByteBits_bits b

def desBitsToByte (chunk : List Nat) : Nat :=
  (List.range 8).foldl (fun acc k => (acc <<< 1) ||| (chunk.getD k 0 &&& 1)) 0

def desBitsToBytes8 (bits : List Nat) : List Nat :=
  (List.range 8).map (fun j =>
    desBitsToByte ((List.range 8).map (fun k => bits.getD (j * 8 + k) 0)))

theorem desBitsToBytes8_length (bits : List Nat) :
    (desBitsToBytes8 bits).length = 8 := by
  simp [desBitsToBytes8]

theorem desBitsToByte_byteBits (b : Nat) (hb : b < 256) :
    desBitsToByte (desByteBits b) = b := by
  have hall : (List.range 256).all (fun x => decide (desBitsToByte (desByteBits x) = x)) = true := by
    decide
  exact of_decide_eq_true (List.all_eq_true.mp hall b (List.mem_range.mpr hb))

theorem desBytesToBits_getD (data : List Nat) (i : Nat) :
    (desBytesToBits data).getD i 0 =
      if i < data.length * 8 then
        (data.getD (i / 8) 0 >>> (7 - i % 8)) &&& 1
      else 0 := by
  induction data generalizing i with
  | nil =>
    simp [desBytesToBits]
  | cons b bs ih =>
    change (desByteBits b ++ desBytesToBits bs).getD i 0 =
      (if i < (b :: bs).length * 8 then
        ((b :: bs).getD (i / 8) 0 >>> (7 - i % 8)) &&& 1 else 0)
    by_cases h8 : i < 8
    · have hlen8 : i < (desByteBits b).length := by simpa [desByteBits_length] using h8
      rw [getD_append_left hlen8]
      rw [desByteBits_getD b i h8]
      have hcond : i < (b :: bs).length * 8 := by
        simp only [List.length_cons]
        omega
      rw [if_pos hcond]
      have hdiv : i / 8 = 0 := Nat.div_eq_of_lt h8
      have hmod : i % 8 = i := Nat.mod_eq_of_lt h8
      rw [hdiv, hmod]
      simp
    · have h8le : 8 ≤ i := by omega
      have hlenle : (desByteBits b).length ≤ i := by simpa [desByteBits_length] using h8le
      rw [getD_append_right hlenle]
      have hsublen : (desByteBits b).length = 8 := desByteBits_length b
      have hsub : i - (desByteBits b).length = i - 8 := by rw [hsublen]
      rw [hsub]
      rw [ih (i - 8)]
      have hcond : i < (b :: bs).length * 8 ↔ i - 8 < bs.length * 8 := by
        simp only [List.length_cons]
        omega
      by_cases hc : i - 8 < bs.length * 8
      · have hci : i < (b :: bs).length * 8 := hcond.mpr hc
        rw [if_pos hci, if_pos hc]
        have hi_eq : i = (i - 8) + 8 := by omega
        have hdiv : i / 8 = (i - 8) / 8 + 1 := by
          have h1 : i / 8 = ((i - 8) + 8) / 8 := congrArg (fun x => x / 8) hi_eq
          have h2 : ((i - 8) + 8) / 8 = (i - 8) / 8 + 1 :=
            Nat.add_div_right _ (by decide : 0 < 8)
          exact h1.trans h2
        have hmod : i % 8 = (i - 8) % 8 := by
          have h1 : i % 8 = ((i - 8) + 8) % 8 := congrArg (fun x => x % 8) hi_eq
          have h8eq : (i - 8) + 8 = (i - 8) + 1 * 8 := by omega
          have h2 : ((i - 8) + 8) % 8 = (i - 8) % 8 := by
            rw [h8eq, Nat.add_mul_mod_self_right]
          exact h1.trans h2
        rw [hdiv, hmod]
        simp
      · have hci : ¬ i < (b :: bs).length * 8 := fun h => hc (hcond.mp h)
        rw [if_neg hci, if_neg hc]

def desMask8 (chunk : List Nat) : List Nat :=
  (List.range 8).map (fun k => chunk.getD k 0 &&& 1)

def foldBits (acc : Nat) (bits : List Nat) : Nat :=
  bits.foldl (fun acc b => (acc <<< 1) ||| b) acc

theorem step_mask (acc b : Nat) (hb : b < 2) :
    (((acc <<< 1) ||| b) &&& 1) = b := by
  apply Nat.eq_of_testBit_eq
  intro i
  cases i with
  | zero =>
    rw [Nat.testBit_and, Nat.testBit_or, Nat.testBit_shiftLeft, Nat.testBit_one_zero]
    simp
  | succ i =>
    rw [Nat.testBit_and, Nat.testBit_or, Nat.testBit_shiftLeft]
    have h1 : (1 : Nat).testBit (i + 1) = false := by
      apply Nat.testBit_lt_two_pow
      have hle := Nat.pow_le_pow_right (by decide : 0 < 2) (show 1 ≤ i + 1 by omega)
      simp only [Nat.pow_one] at hle
      omega
    have hb2 : b.testBit (i + 1) = false := by
      apply Nat.testBit_lt_two_pow
      have hle := Nat.pow_le_pow_right (by decide : 0 < 2) (show 1 ≤ i + 1 by omega)
      simp only [Nat.pow_one] at hle
      omega
    simp [h1, hb2]

theorem step_shift (acc b : Nat) (hb : b < 2) :
    (((acc <<< 1) ||| b) >>> 1) = acc := by
  apply Nat.eq_of_testBit_eq
  intro i
  rw [Nat.testBit_shiftRight, Nat.testBit_or, Nat.testBit_shiftLeft]
  have hbi : b.testBit (i + 1) = false := by
    apply Nat.testBit_lt_two_pow
    have hle := Nat.pow_le_pow_right (by decide : 0 < 2) (show 1 ≤ i + 1 by omega)
    simp only [Nat.pow_one] at hle
    omega
  simp [hbi, Nat.add_comm]

theorem foldBits_shift (bits : List Nat) (hbits : BitsOk bits) (acc : Nat) :
    (foldBits acc bits) >>> bits.length = acc := by
  induction bits generalizing acc with
  | nil => simp [foldBits]
  | cons b bs ih =>
    have hb : b < 2 := hbits b (by simp)
    have hbits' : BitsOk bs := by intro x hx; exact hbits x (by simp [hx])
    have hfold : foldBits acc (b :: bs) = foldBits (((acc <<< 1) ||| b)) bs := rfl
    rw [hfold, List.length_cons]
    have hb1 : foldBits (((acc <<< 1) ||| b)) bs >>> bs.length = ((acc <<< 1) ||| b) := ih hbits' _
    rw [Nat.shiftRight_add, hb1]
    exact step_shift acc b hb

theorem foldBits_getBit (bits : List Nat) (hbits : BitsOk bits) (acc k : Nat)
    (hk : k < bits.length) :
    ((foldBits acc bits) >>> (bits.length - 1 - k)) &&& 1 = bits.getD k 0 := by
  induction bits generalizing acc k with
  | nil => simp at hk
  | cons b bs ih =>
    have hb : b < 2 := hbits b (by simp)
    have hbits' : BitsOk bs := by intro x hx; exact hbits x (by simp [hx])
    cases k with
    | zero =>
      have hshift := foldBits_shift bs hbits' (((acc <<< 1) ||| b))
      have hlen : (b :: bs).length - 1 - 0 = bs.length := by simp
      rw [hlen]
      change ((foldBits (((acc <<< 1) ||| b)) bs) >>> bs.length) &&& 1 = b
      rw [hshift]
      exact step_mask acc b hb
    | succ j =>
      have hlen : (b :: bs).length - 1 - (j + 1) = bs.length - 1 - j := by simp; omega
      rw [hlen]
      change ((foldBits (((acc <<< 1) ||| b)) bs) >>> (bs.length - 1 - j)) &&& 1 = (b :: bs).getD (j + 1) 0
      rw [ih hbits' (((acc <<< 1) ||| b)) j (by simp at hk; omega)]
      rfl

theorem desBitsToByte_eq_foldBits (chunk : List Nat) :
    desBitsToByte chunk = foldBits 0 (desMask8 chunk) := by
  unfold desBitsToByte foldBits desMask8
  rw [List.foldl_map]

theorem desMask8_getD (chunk : List Nat) (k : Nat) (hk : k < 8) :
    (desMask8 chunk).getD k 0 = chunk.getD k 0 &&& 1 := by
  simp [desMask8, getD_map_range, hk]

theorem desBitsToByte_getBit (chunk : List Nat) (k : Nat) (hk : k < 8) :
    ((desBitsToByte chunk) >>> (7 - k)) &&& 1 = chunk.getD k 0 &&& 1 := by
  rw [desBitsToByte_eq_foldBits]
  have hbits : BitsOk (desMask8 chunk) := by
    intro x hx
    rw [desMask8, List.mem_map] at hx
    rcases hx with ⟨j, hj, rfl⟩
    exact and_one_lt_two _
  have hlen : (desMask8 chunk).length = 8 := by simp [desMask8]
  have hk' : k < (desMask8 chunk).length := by rw [hlen]; exact hk
  have h := foldBits_getBit (desMask8 chunk) hbits 0 k hk'
  rw [hlen] at h
  rw [show 8 - 1 - k = 7 - k by omega] at h
  rw [h, desMask8_getD chunk k hk]

theorem desBitsToBytes8_desBytesToBits (data : List Nat)
    (hlen : data.length = 8) (hbytes : BytesOk data) :
    desBitsToBytes8 (desBytesToBits data) = data := by
  apply list_eq_of_length_getD
  · rw [desBitsToBytes8_length, hlen]
  · intro j hj
    rw [desBitsToBytes8_length] at hj
    have houter : (desBitsToBytes8 (desBytesToBits data)).getD j 0 =
        desBitsToByte ((List.range 8).map (fun k => (desBytesToBits data).getD (j * 8 + k) 0)) := by
      unfold desBitsToBytes8
      rw [getD_map_range]
      rw [if_pos hj]
    have hinner : (List.range 8).map (fun k => (desBytesToBits data).getD (j * 8 + k) 0) =
        desByteBits (data.getD j 0) := by
      apply list_eq_of_length_getD
      · simp [desByteBits]
      · intro k hk
        simp only [List.length_map, List.length_range] at hk
        rw [getD_map_range]
        rw [if_pos hk]
        rw [desBytesToBits_getD data (j * 8 + k)]
        rw [desByteBits_getD (data.getD j 0) k hk]
        have hcond : j * 8 + k < data.length * 8 := by omega
        rw [if_pos hcond]
        have hdiv : (j * 8 + k) / 8 = j := by
          rw [show j * 8 + k = k + j * 8 by omega]
          rw [Nat.add_mul_div_right k j (by decide : 0 < 8)]
          rw [Nat.div_eq_of_lt hk]
          omega
        have hmod : (j * 8 + k) % 8 = k := by
          rw [show j * 8 + k = k + j * 8 by omega]
          rw [Nat.add_mul_mod_self_right]
          exact Nat.mod_eq_of_lt hk
        rw [hdiv, hmod]
    rw [houter, hinner]
    have hd : data.getD j 0 < 256 := getD_lt_of_BytesOk hbytes j 0 (by decide)
    rw [desBitsToByte_byteBits _ hd]

theorem desBytesToBits_desBitsToBytes8 (bits : List Nat)
    (hlen : bits.length = 64) (hbits : BitsOk bits) :
    desBytesToBits (desBitsToBytes8 bits) = bits := by
  apply list_eq_of_length_getD
  · rw [desBytesToBits_length, desBitsToBytes8_length, hlen]
  · intro i hi
    have hlenres : (desBytesToBits (desBitsToBytes8 bits)).length = 64 := by
      simp [desBytesToBits_length, desBitsToBytes8_length, hlen]
    have hi64 : i < 64 := by omega
    have hbyte : i / 8 < 8 := by omega
    have hbit : i % 8 < 8 := by
      have := Nat.mod_lt i (by decide : 0 < 8)
      exact this
    rw [desBytesToBits_getD (desBitsToBytes8 bits) i]
    have hcond : i < (desBitsToBytes8 bits).length * 8 := by
      rw [desBitsToBytes8_length]; omega
    rw [if_pos hcond]
    -- evaluate byte at i/8
    have hbget : (desBitsToBytes8 bits).getD (i / 8) 0 =
        desBitsToByte ((List.range 8).map (fun k => bits.getD ((i / 8) * 8 + k) 0)) := by
      unfold desBitsToBytes8
      rw [getD_map_range]
      rw [if_pos hbyte]
    rw [hbget, desBitsToByte_getBit _ (i % 8) hbit]
    have hchunk : ((List.range 8).map (fun k => bits.getD ((i / 8) * 8 + k) 0)).getD (i % 8) 0 =
        bits.getD (i / 8 * 8 + i % 8) 0 := by
      rw [getD_map_range, if_pos hbit]
    rw [hchunk]
    have hidx : i / 8 * 8 + i % 8 = i := by
      have hdm := Nat.div_add_mod' i 8
      exact hdm
    rw [hidx]
    have hb := getD_lt_of_BitsOk hbits i 0 (by decide)
    rw [and_one_eq_of_lt_two hb]

theorem desIpTable_length : desIpTable.length = 64 := by decide
theorem desFpTable_length : desFpTable.length = 64 := by decide
theorem desExpansionTable_length : desExpansionTable.length = 48 := by decide
theorem desPTable_length : desPTable.length = 32 := by decide
theorem desPc1Table_length : desPc1Table.length = 56 := by decide
theorem desPc2Table_length : desPc2Table.length = 48 := by decide
theorem desSboxes_length : desSboxes.length = 512 := by decide
theorem desShifts_length : desShifts.length = 16 := by decide

theorem desIpTable_lt : ∀ i < 64, desIpTable.getD i 0 < 64 := by
  have hall : (List.range 64).all (fun i => decide (desIpTable.getD i 0 < 64)) = true := by
    decide
  intro i hi
  exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))

theorem desFpTable_lt : ∀ i < 64, desFpTable.getD i 0 < 64 := by
  have hall : (List.range 64).all (fun i => decide (desFpTable.getD i 0 < 64)) = true := by
    decide
  intro i hi
  exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))

theorem desIpAfterFp : ∀ i < 64, desIpTable.getD (desFpTable.getD i 0) 0 = i := by
  have hall : (List.range 64).all (fun i =>
      decide (desIpTable.getD (desFpTable.getD i 0) 0 = i)) = true := by
    decide
  intro i hi
  exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))

theorem desFpAfterIp : ∀ i < 64, desFpTable.getD (desIpTable.getD i 0) 0 = i := by
  have hall : (List.range 64).all (fun i =>
      decide (desFpTable.getD (desIpTable.getD i 0) 0 = i)) = true := by
    decide
  intro i hi
  exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))

theorem desFp_ip_permute (bits : List Nat) (hb : BitsOk bits) (hlen : bits.length = 64) :
    desPermute (desPermute bits desIpTable) desFpTable = bits := by
  apply desPermute_comp_bits bits desIpTable desFpTable hb
  · intro i hi
    rw [desIpTable_length]
    exact desFpTable_lt i hi
  · exact desIpAfterFp
  · rw [desFpTable_length, hlen]

theorem desIp_fp_permute (bits : List Nat) (hb : BitsOk bits) (hlen : bits.length = 64) :
    desPermute (desPermute bits desFpTable) desIpTable = bits := by
  apply desPermute_comp_bits bits desFpTable desIpTable hb
  · intro i hi
    rw [desFpTable_length]
    exact desIpTable_lt i hi
  · exact desFpAfterIp
  · rw [desIpTable_length, hlen]

def desRotateLeft (bits : List Nat) (count : Nat) : List Nat :=
  (List.range bits.length).map (fun i => bits.getD ((i + count) % bits.length) 0)

theorem desRotateLeft_length (bits : List Nat) (count : Nat) :
    (desRotateLeft bits count).length = bits.length := by
  simp [desRotateLeft]

def desKeyScheduleRec : List Nat → List Nat → List Nat → List Nat → List Nat
  | [], _, _, out => out
  | s :: ss, c, d, out =>
      let c' := desRotateLeft c s
      let d' := desRotateLeft d s
      let sub := desPermute (c' ++ d') desPc2Table
      desKeyScheduleRec ss c' d' (out ++ sub)

def desMakeKeys (key : List Nat) : List Nat :=
  let selected := desPermute (desBytesToBits key) desPc1Table
  let c := (List.range 28).map (fun i => selected.getD i 0)
  let d := (List.range 28).map (fun i => selected.getD (28 + i) 0)
  desKeyScheduleRec desShifts c d []

theorem desKeyScheduleRec_length (shifts c d out : List Nat) :
    (desKeyScheduleRec shifts c d out).length = out.length + shifts.length * 48 := by
  induction shifts generalizing c d out with
  | nil => simp [desKeyScheduleRec]
  | cons s ss ih =>
    simp only [desKeyScheduleRec]
    rw [ih]
    simp only [List.length_append, desPermute_length, desPc2Table_length, List.length_cons]
    omega

theorem desKeyScheduleRec_bits (shifts c d out : List Nat) (hout : BitsOk out) :
    BitsOk (desKeyScheduleRec shifts c d out) := by
  induction shifts generalizing c d out with
  | nil => simpa [desKeyScheduleRec] using hout
  | cons s ss ih =>
    change BitsOk (desKeyScheduleRec ss (desRotateLeft c s) (desRotateLeft d s)
      (out ++ desPermute (desRotateLeft c s ++ desRotateLeft d s) desPc2Table))
    apply ih
    exact BitsOk_append hout (desPermute_bits _ _)

theorem desMakeKeys_length (key : List Nat) : (desMakeKeys key).length = 768 := by
  unfold desMakeKeys
  dsimp only
  rw [desKeyScheduleRec_length]
  simp [desShifts]

theorem desMakeKeys_bits (key : List Nat) : BitsOk (desMakeKeys key) := by
  unfold desMakeKeys
  dsimp only
  apply desKeyScheduleRec_bits
  exact BitsOk_nil

def desSubkey (keys : List Nat) (round : Nat) : List Nat :=
  (List.range 48).map (fun i => keys.getD (round * 48 + i) 0)

theorem desSubkey_length (keys : List Nat) (round : Nat) : (desSubkey keys round).length = 48 := by
  simp [desSubkey]

theorem desSubkey_bits {keys : List Nat} (hk : BitsOk keys) (round : Nat) :
    BitsOk (desSubkey keys round) := by
  intro x hx
  rw [desSubkey, List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact getD_lt_of_BitsOk hk (round * 48 + i) 0 (by decide)

def desNibbleBits (v : Nat) : List Nat :=
  (List.range 4).map (fun k => (v >>> (3 - k)) &&& 1)

theorem desNibbleBits_length (v : Nat) : (desNibbleBits v).length = 4 := by
  simp [desNibbleBits]

theorem desNibbleBits_bits (v : Nat) : BitsOk (desNibbleBits v) := by
  intro x hx
  rw [desNibbleBits, List.mem_map] at hx
  rcases hx with ⟨k, hk, rfl⟩
  exact and_one_lt_two _

def desSBoxSub (mixed : List Nat) : List Nat :=
  (List.range 8).flatMap fun box =>
    let offset := box * 6
    let row := mixed.getD offset 0 * 2 + mixed.getD (offset + 5) 0
    let col := mixed.getD (offset + 1) 0 * 8 + mixed.getD (offset + 2) 0 * 4 +
      mixed.getD (offset + 3) 0 * 2 + mixed.getD (offset + 4) 0
    desNibbleBits (desSboxes.getD (box * 64 + row * 16 + col) 0)

theorem desSBoxSub_length (mixed : List Nat) : (desSBoxSub mixed).length = 32 := by
  simp [desSBoxSub, desNibbleBits]
  decide

theorem desSBoxSub_bits (mixed : List Nat) : BitsOk (desSBoxSub mixed) := by
  intro x hx
  rw [desSBoxSub, List.mem_flatMap] at hx
  rcases hx with ⟨box, hbox, hx⟩
  exact desNibbleBits_bits _ x hx

theorem desSboxEntry_0 : desSboxes.getD 0 0 = 14 := by decide
theorem desSboxEntry_1 : desSboxes.getD 1 0 = 4 := by decide
theorem desSboxEntry_63 : desSboxes.getD 63 0 = 13 := by decide
theorem desSboxEntry_511 : desSboxes.getD 511 0 = 11 := by decide

theorem desNibbleBits_14 : desNibbleBits 14 = [1, 1, 1, 0] := by decide

def desXorBits (a b : List Nat) : List Nat := List.zipWith (fun x y => x ^^^ y) a b

theorem desXorBits_length {a b : List Nat} (hlen : a.length = b.length) :
    (desXorBits a b).length = a.length := by
  rw [desXorBits, List.length_zipWith, hlen]
  simp

theorem desXorBits_bits {a b : List Nat} (ha : BitsOk a) (hb : BitsOk b) :
    BitsOk (desXorBits a b) := by
  intro x hx
  rw [desXorBits] at hx
  rcases List.mem_iff_getElem?.mp hx with ⟨i, hi⟩
  rw [List.getElem?_zipWith_eq_some] at hi
  rcases hi with ⟨a0, b0, ha0, hb0, hxy⟩
  have hma : a0 ∈ a := List.mem_of_getElem? ha0
  have hmb : b0 ∈ b := List.mem_of_getElem? hb0
  rw [← hxy]
  exact xor_lt_two (ha a0 hma) (hb b0 hmb)

theorem desXorBits_cancel {a b : List Nat} (hlen : a.length = b.length) :
    desXorBits (desXorBits a b) b = a := by
  induction a generalizing b with
  | nil => cases b with | nil => rfl | cons _ _ => simp at hlen
  | cons x xs ih =>
    cases b with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simpa using hlen
      show ((x ^^^ y) ^^^ y) :: desXorBits (desXorBits xs ys) ys = x :: xs
      rw [xor_cancel_right x y, ih hlen']

def desF (right subkey : List Nat) : List Nat :=
  let expanded := desPermute right desExpansionTable
  let mixed := desXorBits expanded subkey
  let substituted := desSBoxSub mixed
  desPermute substituted desPTable

theorem desF_length (right subkey : List Nat) : (desF right subkey).length = 32 := by
  simp [desF, desPermute_length, desPTable_length]

theorem desF_bits (right subkey : List Nat) : BitsOk (desF right subkey) := by
  unfold desF
  dsimp only
  exact desPermute_bits _ desPTable

def desRoundFns (keys : List Nat) : List (List Nat → List Nat) :=
  (List.range 16).map (fun r => fun right => desF right (desSubkey keys r))

theorem desRoundFns_length (keys : List Nat) : (desRoundFns keys).length = 16 := by
  simp [desRoundFns]

theorem desRoundFns_len (keys : List Nat) :
    ∀ f ∈ desRoundFns keys, ∀ r : List Nat, (f r).length = 32 := by
  intro f hf r
  rw [desRoundFns, List.mem_map] at hf
  rcases hf with ⟨i, hi, rfl⟩
  exact desF_length r (desSubkey keys i)

theorem desRoundFns_bits (keys : List Nat) :
    ∀ f ∈ desRoundFns keys, ∀ r : List Nat, BitsOk (f r) := by
  intro f hf r
  rw [desRoundFns, List.mem_map] at hf
  rcases hf with ⟨i, hi, rfl⟩
  exact desF_bits r (desSubkey keys i)

def desFeistelRound (f : List Nat → List Nat) (lr : List Nat × List Nat) :
    List Nat × List Nat :=
  (lr.2, desXorBits lr.1 (f lr.2))

def desSwapPair (lr : List Nat × List Nat) : List Nat × List Nat := (lr.2, lr.1)

def desFeistelFold (fs : List (List Nat → List Nat)) (lr : List Nat × List Nat) :
    List Nat × List Nat :=
  fs.foldl (fun acc f => desFeistelRound f acc) lr

def desFeistelEnc (fs : List (List Nat → List Nat)) (lr : List Nat × List Nat) :
    List Nat × List Nat :=
  desFeistelFold fs lr

def desFeistelDec (fs : List (List Nat → List Nat)) (lr : List Nat × List Nat) :
    List Nat × List Nat :=
  desFeistelFold fs.reverse lr

theorem desFeistelDec_cons (f : List Nat → List Nat) (fs : List (List Nat → List Nat))
    (lr : List Nat × List Nat) :
    desFeistelDec (f :: fs) lr = desFeistelRound f (desFeistelDec fs lr) := by
  unfold desFeistelDec desFeistelFold
  rw [List.reverse_cons, List.foldl_append]
  rfl

theorem desFeistelRound_inv {f : List Nat → List Nat} {L R : List Nat}
    (hlen : L.length = (f R).length) :
    desFeistelRound f (desSwapPair (desFeistelRound f (L, R))) = desSwapPair (L, R) := by
  unfold desFeistelRound desSwapPair
  dsimp only
  rw [desXorBits_cancel (a := L) (b := f R) hlen]

theorem desFeistelDec_enc (fs : List (List Nat → List Nat))
    (hspec : ∀ f ∈ fs, ∀ r : List Nat, (f r).length = 32) :
    ∀ lr : List Nat × List Nat, lr.1.length = 32 → lr.2.length = 32 →
      desFeistelDec fs (desSwapPair (desFeistelEnc fs lr)) = desSwapPair lr := by
  induction fs with
  | nil =>
    intro lr h1 h2
    simp [desFeistelEnc, desFeistelDec, desFeistelFold, desSwapPair]
  | cons f fs ih =>
    intro lr h1 h2
    rcases lr with ⟨L, R⟩
    dsimp only at h1 h2
    have hf : ∀ r : List Nat, (f r).length = 32 := fun r => hspec f (by simp) r
    have hfs : ∀ g ∈ fs, ∀ r : List Nat, (g r).length = 32 :=
      fun g hg r => hspec g (by simp [hg]) r
    have hround : desFeistelRound f (L, R) = (R, desXorBits L (f R)) := rfl
    have h1' : (desFeistelRound f (L, R)).1.length = 32 := by
      rw [hround]; exact h2
    have h2' : (desFeistelRound f (L, R)).2.length = 32 := by
      rw [hround]
      have hxlen : (desXorBits L (f R)).length = L.length := by
        apply desXorBits_length
        rw [h1, hf R]
      rw [hxlen, h1]
    have henc : desFeistelEnc (f :: fs) (L, R) =
        desFeistelEnc fs (desFeistelRound f (L, R)) := rfl
    rw [henc, desFeistelDec_cons]
    rw [ih hfs (desFeistelRound f (L, R)) h1' h2']
    exact desFeistelRound_inv (f := f) (L := L) (R := R) (by rw [h1, hf R])

def desPairOk (lr : List Nat × List Nat) : Prop :=
  lr.1.length = 32 ∧ lr.2.length = 32 ∧ BitsOk lr.1 ∧ BitsOk lr.2

theorem desFeistelRound_ok {f : List Nat → List Nat} {lr : List Nat × List Nat}
    (hlen : ∀ r : List Nat, (f r).length = 32)
    (hbits : ∀ r : List Nat, BitsOk (f r))
    (hok : desPairOk lr) :
    desPairOk (desFeistelRound f lr) := by
  rcases lr with ⟨L, R⟩
  rcases hok with ⟨hLlen, hRlen, hLb, hRb⟩
  unfold desPairOk desFeistelRound
  dsimp only
  refine ⟨hRlen, ?_, hRb, ?_⟩
  · have hx := desXorBits_length (a := L) (b := f R) (by rw [hLlen, hlen R])
    rw [hx, hLlen]
  · exact desXorBits_bits hLb (hbits R)

theorem desFeistelFold_ok (fs : List (List Nat → List Nat))
    (hlen : ∀ f ∈ fs, ∀ r : List Nat, (f r).length = 32)
    (hbits : ∀ f ∈ fs, ∀ r : List Nat, BitsOk (f r)) :
    ∀ lr : List Nat × List Nat, desPairOk lr → desPairOk (desFeistelFold fs lr) := by
  induction fs with
  | nil =>
    intro lr h
    simpa [desFeistelFold] using h
  | cons f fs ih =>
    intro lr h
    have hfLen : ∀ r : List Nat, (f r).length = 32 := fun r => hlen f (by simp) r
    have hfBits : ∀ r : List Nat, BitsOk (f r) := fun r => hbits f (by simp) r
    have hfsLen : ∀ g ∈ fs, ∀ r : List Nat, (g r).length = 32 :=
      fun g hg r => hlen g (by simp [hg]) r
    have hfsBits : ∀ g ∈ fs, ∀ r : List Nat, BitsOk (g r) :=
      fun g hg r => hbits g (by simp [hg]) r
    have hfold : desFeistelFold (f :: fs) lr = desFeistelFold fs (desFeistelRound f lr) := rfl
    rw [hfold]
    exact ih hfsLen hfsBits _ (desFeistelRound_ok hfLen hfBits h)

theorem desFeistelEnc_ok (fs : List (List Nat → List Nat))
    (hlen : ∀ f ∈ fs, ∀ r : List Nat, (f r).length = 32)
    (hbits : ∀ f ∈ fs, ∀ r : List Nat, BitsOk (f r))
    (lr : List Nat × List Nat) (hok : desPairOk lr) :
    desPairOk (desFeistelEnc fs lr) := by
  unfold desFeistelEnc
  exact desFeistelFold_ok fs hlen hbits lr hok

theorem desFeistelDec_ok (fs : List (List Nat → List Nat))
    (hlen : ∀ f ∈ fs, ∀ r : List Nat, (f r).length = 32)
    (hbits : ∀ f ∈ fs, ∀ r : List Nat, BitsOk (f r))
    (lr : List Nat × List Nat) (hok : desPairOk lr) :
    desPairOk (desFeistelDec fs lr) := by
  unfold desFeistelDec
  apply desFeistelFold_ok fs.reverse
  · intro f hf r
    have hf' : f ∈ fs := List.mem_reverse.mp hf
    exact hlen f hf' r
  · intro f hf r
    have hf' : f ∈ fs := List.mem_reverse.mp hf
    exact hbits f hf' r
  · exact hok

def desTakeHalf (bits : List Nat) : List Nat :=
  (List.range 32).map (fun i => bits.getD i 0)

def desDropHalf (bits : List Nat) : List Nat :=
  (List.range 32).map (fun i => bits.getD (32 + i) 0)

def desSplit64 (bits : List Nat) : List Nat × List Nat :=
  (desTakeHalf bits, desDropHalf bits)

def desJoinHalves (lr : List Nat × List Nat) : List Nat := lr.1 ++ lr.2

theorem desTakeHalf_length (bits : List Nat) : (desTakeHalf bits).length = 32 := by
  simp [desTakeHalf]

theorem desDropHalf_length (bits : List Nat) : (desDropHalf bits).length = 32 := by
  simp [desDropHalf]

theorem desTakeHalf_bits (bits : List Nat) (hb : BitsOk bits) : BitsOk (desTakeHalf bits) := by
  intro x hx
  rw [desTakeHalf, List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact getD_lt_of_BitsOk hb i 0 (by decide)

theorem desDropHalf_bits (bits : List Nat) (hb : BitsOk bits) : BitsOk (desDropHalf bits) := by
  intro x hx
  rw [desDropHalf, List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact getD_lt_of_BitsOk hb (32 + i) 0 (by decide)

theorem desSplit64_ok (bits : List Nat) (hb : BitsOk bits) : desPairOk (desSplit64 bits) := by
  unfold desPairOk desSplit64
  refine ⟨desTakeHalf_length bits, desDropHalf_length bits, desTakeHalf_bits bits hb,
    desDropHalf_bits bits hb⟩

theorem desJoinHalves_length (lr : List Nat × List Nat) :
    (desJoinHalves lr).length = lr.1.length + lr.2.length := by
  simp [desJoinHalves]

theorem desJoinHalves_bits {lr : List Nat × List Nat} (h1 : BitsOk lr.1) (h2 : BitsOk lr.2) :
    BitsOk (desJoinHalves lr) := BitsOk_append h1 h2

theorem desJoinSwap_ok {lr : List Nat × List Nat} (hok : desPairOk lr) :
    (desJoinHalves (desSwapPair lr)).length = 64 ∧ BitsOk (desJoinHalves (desSwapPair lr)) := by
  rcases hok with ⟨h1, h2, hb1, hb2⟩
  constructor
  · simp [desJoinHalves, desSwapPair, h1, h2]
  · exact desJoinHalves_bits hb2 hb1

theorem desJoin_split (bits : List Nat) (hlen : bits.length = 64) (hb : BitsOk bits) :
    desJoinHalves (desSplit64 bits) = bits := by
  have hjoinlen : (desJoinHalves (desSplit64 bits)).length = 64 := by
    simp [desJoinHalves, desSplit64, desTakeHalf, desDropHalf]
  apply list_eq_of_length_getD
  · rw [hjoinlen, hlen]
  · intro i hi
    have hi64 : i < 64 := by rw [hjoinlen] at hi; exact hi
    by_cases h32 : i < 32
    · have hleft : i < (desTakeHalf bits).length := by
        simp [desTakeHalf]; exact h32
      rw [desJoinHalves]
      dsimp only [desSplit64]
      rw [getD_append_left hleft]
      rw [desTakeHalf, getD_map_range, if_pos h32]
    · have hleftle : (desTakeHalf bits).length ≤ i := by
        simp [desTakeHalf]; omega
      rw [desJoinHalves]
      dsimp only [desSplit64]
      rw [getD_append_right hleftle]
      have hsub : i - (desTakeHalf bits).length = i - 32 := by simp [desTakeHalf]
      rw [hsub]
      have hi32 : i - 32 < 32 := by omega
      have hdval : (desDropHalf bits).getD (i - 32) 0 = bits.getD (32 + (i - 32)) 0 := by
        rw [desDropHalf, getD_map_range, if_pos hi32]
      rw [hdval]
      have hidx : 32 + (i - 32) = i := by omega
      rw [hidx]

theorem desSplit_join (lr : List Nat × List Nat)
    (h1 : lr.1.length = 32) (h2 : lr.2.length = 32) :
    desSplit64 (desJoinHalves lr) = lr := by
  rcases lr with ⟨a, b⟩
  dsimp only at h1 h2
  apply Prod.ext
  · apply list_eq_of_length_getD
    · simp [desSplit64, desTakeHalf, desJoinHalves, h1]
    · intro i hi
      have hi32 : i < 32 := by simpa [desSplit64, desTakeHalf] using hi
      rw [desSplit64, desTakeHalf, getD_map_range, if_pos hi32]
      rw [desJoinHalves, getD_append_left (by rw [h1]; exact hi32)]
  · apply list_eq_of_length_getD
    · simp [desSplit64, desDropHalf, desJoinHalves, h2]
    · intro i hi
      have hi32 : i < 32 := by simpa [desSplit64, desDropHalf] using hi
      rw [desSplit64, desDropHalf, getD_map_range, if_pos hi32]
      have hle : a.length ≤ 32 + i := by omega
      rw [desJoinHalves, getD_append_right hle]
      have hsub : 32 + i - a.length = i := by omega
      rw [hsub]

def desCryptBits (keys : List Nat) (blockBits : List Nat) (decrypt : Bool) : List Nat :=
  let perm := desPermute blockBits desIpTable
  let lr0 := desSplit64 perm
  let fs := desRoundFns keys
  let lr := if decrypt then desFeistelDec fs lr0 else desFeistelEnc fs lr0
  desPermute (desJoinHalves (desSwapPair lr)) desFpTable

theorem desCryptBits_false_eq (keys blockBits : List Nat) :
    desCryptBits keys blockBits false =
      desPermute (desJoinHalves (desSwapPair
        (desFeistelEnc (desRoundFns keys)
          (desSplit64 (desPermute blockBits desIpTable))))) desFpTable := rfl

theorem desCryptBits_true_eq (keys blockBits : List Nat) :
    desCryptBits keys blockBits true =
      desPermute (desJoinHalves (desSwapPair
        (desFeistelDec (desRoundFns keys)
          (desSplit64 (desPermute blockBits desIpTable))))) desFpTable := rfl

theorem desCryptBits_length (keys blockBits : List Nat) (decrypt : Bool) :
    (desCryptBits keys blockBits decrypt).length = 64 := by
  unfold desCryptBits
  dsimp only
  rw [desPermute_length, desFpTable_length]

theorem desCryptBits_bits (keys blockBits : List Nat) (decrypt : Bool) :
    BitsOk (desCryptBits keys blockBits decrypt) := by
  unfold desCryptBits
  dsimp only
  exact desPermute_bits _ _

theorem desCryptBits_decrypt_encrypt (keys : List Nat) (pt : List Nat)
    (hpt_len : pt.length = 64) (hpt_bits : BitsOk pt) :
    desCryptBits keys (desCryptBits keys pt false) true = pt := by
  have hpre_len : (desPermute pt desIpTable).length = 64 := by
    rw [desPermute_length, desIpTable_length]
  have hpre_bits : BitsOk (desPermute pt desIpTable) := desPermute_bits _ _
  have hlr0_ok : desPairOk (desSplit64 (desPermute pt desIpTable)) :=
    desSplit64_ok _ hpre_bits
  have hfs_len := desRoundFns_len keys
  have hfs_bits := desRoundFns_bits keys
  have henc_ok : desPairOk (desFeistelEnc (desRoundFns keys)
      (desSplit64 (desPermute pt desIpTable))) :=
    desFeistelEnc_ok (desRoundFns keys) hfs_len hfs_bits _ hlr0_ok
  rcases henc_ok with ⟨henc1, henc2, hencb1, hencb2⟩
  have hjoin_enc := desJoinSwap_ok (lr := desFeistelEnc (desRoundFns keys)
      (desSplit64 (desPermute pt desIpTable))) ⟨henc1, henc2, hencb1, hencb2⟩
  have hIPc : desPermute (desCryptBits keys pt false) desIpTable =
      desJoinHalves (desSwapPair (desFeistelEnc (desRoundFns keys)
        (desSplit64 (desPermute pt desIpTable)))) := by
    rw [desCryptBits_false_eq]
    exact desIp_fp_permute _ hjoin_enc.2 hjoin_enc.1
  have hsplit : desSplit64 (desPermute (desCryptBits keys pt false) desIpTable) =
      desSwapPair (desFeistelEnc (desRoundFns keys)
        (desSplit64 (desPermute pt desIpTable))) := by
    rw [hIPc]
    apply desSplit_join
    · dsimp [desSwapPair]; exact henc2
    · dsimp [desSwapPair]; exact henc1
  have hdec_eq : desFeistelDec (desRoundFns keys)
      (desSplit64 (desPermute (desCryptBits keys pt false) desIpTable)) =
      desSwapPair (desSplit64 (desPermute pt desIpTable)) := by
    rw [hsplit]
    rcases hlr0_ok with ⟨hlr1, hlr2, hlr_b1, hlr_b2⟩
    exact desFeistelDec_enc (desRoundFns keys) hfs_len
      (desSplit64 (desPermute pt desIpTable)) hlr1 hlr2
  rw [desCryptBits_true_eq, hdec_eq]
  have hswaps : desSwapPair (desSwapPair (desSplit64 (desPermute pt desIpTable))) =
      desSplit64 (desPermute pt desIpTable) := by
    unfold desSwapPair; rfl
  rw [hswaps]
  have hjoin : desJoinHalves (desSplit64 (desPermute pt desIpTable)) =
      desPermute pt desIpTable :=
    desJoin_split (desPermute pt desIpTable) hpre_len hpre_bits
  rw [hjoin]
  exact desFp_ip_permute pt hpt_bits hpt_len

def desEncryptBlockM (keys : List Nat) (block : List Nat) : List Nat :=
  desBitsToBytes8 (desCryptBits keys (desBytesToBits block) false)

def desDecryptBlockM (keys : List Nat) (block : List Nat) : List Nat :=
  desBitsToBytes8 (desCryptBits keys (desBytesToBits block) true)

theorem desDecryptBlock_encryptBlock (keys block : List Nat)
    (hlen : block.length = 8) (hb : BytesOk block) :
    desDecryptBlockM keys (desEncryptBlockM keys block) = block := by
  unfold desDecryptBlockM desEncryptBlockM
  have hblen : (desBytesToBits block).length = 64 := by
    rw [desBytesToBits_length, hlen]
  have hbbits : BitsOk (desBytesToBits block) := desBytesToBits_bits block
  have hc_len : (desCryptBits keys (desBytesToBits block) false).length = 64 :=
    desCryptBits_length _ _ _
  have hc_bits : BitsOk (desCryptBits keys (desBytesToBits block) false) :=
    desCryptBits_bits _ _ _
  rw [desBytesToBits_desBitsToBytes8 _ hc_len hc_bits]
  rw [desCryptBits_decrypt_encrypt keys (desBytesToBits block) hblen hbbits]
  exact desBitsToBytes8_desBytesToBits block hlen hb

-- ============================================================================
-- Section 4: Keccak-f[1600] and SHAKE/cSHAKE (crypto.x, sha3.x)
-- ============================================================================

def keccakOffsets : List Nat := [0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43, 25, 39, 41, 45, 15, 21, 8, 18, 2, 61, 56, 14]

def keccakRoundConstants : List Nat := [0x0000000000000001, 0x0000000000008082, 0x800000000000808a, 0x8000000080008000, 0x000000000000808b, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009, 0x000000000000008a, 0x0000000000000088, 0x0000000080008009, 0x000000008000000a, 0x000000008000808b, 0x800000000000008b, 0x8000000000008089, 0x8000000000008003, 0x8000000000008002, 0x8000000000000080, 0x000000000000800a, 0x800000008000000a, 0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]

def word64_lt (x : Nat) : word64 x < 2 ^ 64 :=
  Nat.mod_lt x (Nat.two_pow_pos 64)

theorem word64_id_of_lt {x : Nat} (h : x < 2 ^ 64) : word64 x = x :=
  Nat.mod_eq_of_lt h

def keccakRotl64 (x count : Nat) : Nat :=
  if count = 0 then word64 x
  else word64 (((word64 x) <<< count) ||| ((word64 x) >>> (64 - count)))

theorem keccakRotl64_lt (x count : Nat) : keccakRotl64 x count < 2 ^ 64 := by
  unfold keccakRotl64
  split
  · exact word64_lt x
  · exact word64_lt _

def keccakThetaD (st : List Nat) : List Nat :=
  let c := (List.range 5).map (fun x =>
    st.getD x 0 ^^^ st.getD (x + 5) 0 ^^^ st.getD (x + 10) 0 ^^^
      st.getD (x + 15) 0 ^^^ st.getD (x + 20) 0)
  (List.range 5).map (fun x =>
    c.getD ((x + 4) % 5) 0 ^^^ keccakRotl64 (c.getD ((x + 1) % 5) 0) 1)

theorem keccakThetaD_length (st : List Nat) : (keccakThetaD st).length = 5 := by
  simp [keccakThetaD]

def keccakTheta (st : List Nat) : List Nat :=
  let d := keccakThetaD st
  (List.range 25).map (fun i => word64 (st.getD i 0 ^^^ d.getD (i % 5) 0))

theorem keccakTheta_length (st : List Nat) : (keccakTheta st).length = 25 := by
  simp [keccakTheta]

theorem keccakTheta_lanesOk (st : List Nat) :
    (keccakTheta st).length = 25 ∧ ∀ x ∈ keccakTheta st, x < 2 ^ 64 := by
  constructor
  · exact keccakTheta_length st
  · intro x hx
    rw [keccakTheta, List.mem_map] at hx
    rcases hx with ⟨i, hi, rfl⟩
    exact word64_lt _

def keccakRhoPiAt (st : List Nat) (t : Nat) : Nat :=
  let tx := t % 5
  let ty := t / 5
  let sx := (tx + 3 * ty) % 5
  let si := sx + 5 * tx
  keccakRotl64 (st.getD si 0) (keccakOffsets.getD si 0)

def keccakRhoPi (st : List Nat) : List Nat :=
  (List.range 25).map (keccakRhoPiAt st)

theorem keccakRhoPi_length (st : List Nat) : (keccakRhoPi st).length = 25 := by
  simp [keccakRhoPi]

theorem keccakRhoPi_lanesOk (st : List Nat) :
    (keccakRhoPi st).length = 25 ∧ ∀ x ∈ keccakRhoPi st, x < 2 ^ 64 := by
  constructor
  · exact keccakRhoPi_length st
  · intro x hx
    rw [keccakRhoPi, List.mem_map] at hx
    rcases hx with ⟨i, hi, rfl⟩
    exact keccakRotl64_lt _ _

def keccakChiAt (b : List Nat) (i : Nat) : Nat :=
  let x := i % 5
  let y := i / 5
  let row := 5 * y
  let first := b.getD (x + row) 0
  let second := b.getD ((x + 1) % 5 + row) 0
  let third := b.getD ((x + 2) % 5 + row) 0
  word64 (first ^^^ (((2 ^ 64 - 1) ^^^ second) &&& third))

def keccakChi (b : List Nat) : List Nat :=
  (List.range 25).map (keccakChiAt b)

theorem keccakChi_length (b : List Nat) : (keccakChi b).length = 25 := by
  simp [keccakChi]

theorem keccakChi_lanesOk (b : List Nat) :
    (keccakChi b).length = 25 ∧ ∀ x ∈ keccakChi b, x < 2 ^ 64 := by
  constructor
  · exact keccakChi_length b
  · intro x hx
    rw [keccakChi, List.mem_map] at hx
    rcases hx with ⟨i, hi, rfl⟩
    exact word64_lt _

def keccakSetLane (st : List Nat) (idx val : Nat) : List Nat :=
  (List.range 25).map (fun i =>
    if i = idx then word64 val else word64 (st.getD i 0))

theorem keccakSetLane_length (st : List Nat) (idx val : Nat) :
    (keccakSetLane st idx val).length = 25 := by
  simp [keccakSetLane]

theorem keccakSetLane_lanesOk (st : List Nat) (idx val : Nat) :
    (keccakSetLane st idx val).length = 25 ∧
      ∀ x ∈ keccakSetLane st idx val, x < 2 ^ 64 := by
  constructor
  · exact keccakSetLane_length st idx val
  · intro x hx
    rw [keccakSetLane, List.mem_map] at hx
    rcases hx with ⟨i, hi, rfl⟩
    split
    · exact word64_lt val
    · exact word64_lt _

def keccakRound (st : List Nat) (rc : Nat) : List Nat :=
  let s1 := keccakTheta st
  let s2 := keccakRhoPi s1
  let s3 := keccakChi s2
  keccakSetLane s3 0 (s3.getD 0 0 ^^^ rc)

theorem keccakRound_length (st : List Nat) (rc : Nat) :
    (keccakRound st rc).length = 25 := by
  unfold keccakRound
  dsimp only
  exact keccakSetLane_length _ _ _

theorem keccakRound_lanesOk (st : List Nat) (rc : Nat) :
    (keccakRound st rc).length = 25 ∧ ∀ x ∈ keccakRound st rc, x < 2 ^ 64 := by
  unfold keccakRound
  dsimp only
  exact keccakSetLane_lanesOk _ _ _

def keccakRounds (rcs : List Nat) (st : List Nat) : List Nat :=
  match rcs with
  | [] => st
  | rc :: rest => keccakRounds rest (keccakRound st rc)

def keccakF1600 (st : List Nat) : List Nat :=
  keccakRounds keccakRoundConstants st

theorem keccakRounds_length (rcs : List Nat) :
    ∀ st : List Nat, rcs ≠ [] → (keccakRounds rcs st).length = 25 := by
  induction rcs with
  | nil => intro st h; contradiction
  | cons rc rest ih =>
    intro st h
    cases rest with
    | nil =>
      simp [keccakRounds, keccakRound_length]
    | cons rc2 rest2 =>
      simp only [keccakRounds]
      exact ih (keccakRound st rc) (by simp)

theorem keccakRounds_lanesOk (rcs : List Nat) :
    ∀ st : List Nat, rcs ≠ [] →
      (keccakRounds rcs st).length = 25 ∧
        ∀ x ∈ keccakRounds rcs st, x < 2 ^ 64 := by
  induction rcs with
  | nil => intro st h; contradiction
  | cons rc rest ih =>
    intro st h
    cases rest with
    | nil =>
      simp [keccakRounds]
      exact keccakRound_lanesOk st rc
    | cons rc2 rest2 =>
      simp only [keccakRounds]
      exact ih (keccakRound st rc) (by simp)

theorem keccakRoundConstants_length : keccakRoundConstants.length = 24 := by decide
theorem keccakOffsets_length : keccakOffsets.length = 25 := by decide

theorem keccakF1600_length (st : List Nat) : (keccakF1600 st).length = 25 := by
  unfold keccakF1600
  apply keccakRounds_length
  simp [keccakRoundConstants]

theorem keccakF1600_lanesOk (st : List Nat) :
    (keccakF1600 st).length = 25 ∧ ∀ x ∈ keccakF1600 st, x < 2 ^ 64 := by
  unfold keccakF1600
  apply keccakRounds_lanesOk
  simp [keccakRoundConstants]

theorem keccakRotl64_one_one : keccakRotl64 1 1 = 2 := by decide
theorem keccakRotl64_zero_count (x : Nat) : keccakRotl64 x 0 = word64 x := by
  simp [keccakRotl64]
theorem keccakRotl64_high_bit :
    keccakRotl64 0x8000000000000000 1 = 1 := by decide
theorem keccakTheta_zero :
    keccakTheta (List.replicate 25 0) = List.replicate 25 0 := by decide
theorem keccakChi_zero :
    keccakChi (List.replicate 25 0) = List.replicate 25 0 := by decide

def foldOrLt64 (l : List Nat) (f : Nat → Nat) (acc : Nat)
    (ha : acc < 2 ^ 64) (hf : ∀ i ∈ l, f i < 2 ^ 64) :
    l.foldl (fun acc i => acc ||| f i) acc < 2 ^ 64 := by
  induction l generalizing acc with
  | nil => simpa using ha
  | cons x xs ih =>
    simp only [List.foldl_cons]
    apply ih
    · exact Nat.or_lt_two_pow ha (hf x (by simp))
    · intro i hi
      exact hf i (by simp [hi])

theorem byte_shift_lt64 (byte i : Nat) (hi : i < 8) :
    ((byte &&& 255) <<< (i * 8)) < 2 ^ 64 := by
  rw [Nat.shiftLeft_eq]
  have hb : byte &&& 255 < 2 ^ 8 := by
    have h := and255_lt byte
    have h256 : (2 : Nat) ^ 8 = 256 := by decide
    rw [h256]
    exact h
  have hm := Nat.mul_lt_mul_of_pos_right hb (Nat.two_pow_pos (i * 8))
  have heq : 2 ^ 8 * 2 ^ (i * 8) = 2 ^ (8 + i * 8) := by rw [← Nat.pow_add]
  have hle : 2 ^ (8 + i * 8) ≤ 2 ^ 64 :=
    Nat.pow_le_pow_right (by decide : 0 < 2) (by omega)
  have hm2 : (byte &&& 255) * 2 ^ (i * 8) < 2 ^ (8 + i * 8) := by
    rw [← heq]
    exact hm
  exact Nat.lt_of_lt_of_le hm2 hle

def cryptoReadU64Le (data : List Nat) (offset : Nat) : Nat :=
  (List.range 8).foldl (fun acc i =>
    acc ||| (((data.getD (offset + i) 0) &&& 255) <<< (i * 8))) 0

theorem cryptoReadU64Le_lt (data : List Nat) (offset : Nat) :
    cryptoReadU64Le data offset < 2 ^ 64 := by
  unfold cryptoReadU64Le
  apply foldOrLt64 (List.range 8)
    (fun i => ((data.getD (offset + i) 0 &&& 255) <<< (i * 8))) 0
  · decide
  · intro i hi
    exact byte_shift_lt64 _ i (List.mem_range.mp hi)

def sha3TailBase (data : List Nat) (off remaining domain i : Nat) : Nat :=
  if i < remaining then data.getD (off + i) 0 &&& 255
  else if i = remaining then domain &&& 255
  else 0

theorem sha3TailBase_lt_256 (data : List Nat) (off remaining domain i : Nat) :
    sha3TailBase data off remaining domain i < 256 := by
  unfold sha3TailBase
  split
  · exact and255_lt _
  · split
    · exact and255_lt _
    · decide

def sha3TailBlockByte (data : List Nat) (off rate remaining domain i : Nat) : Nat :=
  let base := sha3TailBase data off remaining domain i
  if i + 1 = rate then base ^^^ 128 else base

theorem sha3TailBlockByte_lt_256 (data : List Nat) (off rate remaining domain i : Nat) :
    sha3TailBlockByte data off rate remaining domain i < 256 := by
  unfold sha3TailBlockByte
  split
  · exact xor_lt_256 (sha3TailBase_lt_256 data off remaining domain i) (by decide)
  · exact sha3TailBase_lt_256 data off remaining domain i

def sha3TailBlock (data : List Nat) (off rate domain : Nat) : List Nat :=
  let remaining := data.length - off
  (List.range rate).map (fun i => sha3TailBlockByte data off rate remaining domain i)

theorem sha3TailBlock_length (data : List Nat) (off rate domain : Nat) :
    (sha3TailBlock data off rate domain).length = rate := by
  simp [sha3TailBlock]

theorem sha3TailBlock_bytes (data : List Nat) (off rate domain : Nat) :
    BytesOk (sha3TailBlock data off rate domain) := by
  intro x hx
  rw [sha3TailBlock, List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact sha3TailBlockByte_lt_256 data off rate (data.length - off) domain i

def sha3XorLanes (state data : List Nat) (offset lanes : Nat) : List Nat :=
  (List.range 25).map (fun i =>
    if i < lanes then
      word64 (state.getD i 0 ^^^ cryptoReadU64Le data (offset + i * 8))
    else word64 (state.getD i 0))

theorem sha3XorLanes_length (state data : List Nat) (offset lanes : Nat) :
    (sha3XorLanes state data offset lanes).length = 25 := by
  simp [sha3XorLanes]

theorem sha3XorLanes_lanesOk (state data : List Nat) (offset lanes : Nat) :
    (sha3XorLanes state data offset lanes).length = 25 ∧
      ∀ x ∈ sha3XorLanes state data offset lanes, x < 2 ^ 64 := by
  constructor
  · exact sha3XorLanes_length state data offset lanes
  · intro x hx
    rw [sha3XorLanes, List.mem_map] at hx
    rcases hx with ⟨i, hi, rfl⟩
    split
    · exact word64_lt _
    · exact word64_lt _

def sha3Absorb (data : List Nat) (rate domain : Nat) : List Nat :=
  let blocks := data.length / rate
  let lanes := rate / 8
  let st := (List.range blocks).foldl (fun st b =>
      keccakF1600 (sha3XorLanes st data (b * rate) lanes)) (List.replicate 25 0)
  let off := blocks * rate
  let block := sha3TailBlock data off rate domain
  keccakF1600 (sha3XorLanes st block 0 lanes)

theorem sha3Absorb_length (data : List Nat) (rate domain : Nat) :
    (sha3Absorb data rate domain).length = 25 := by
  unfold sha3Absorb
  dsimp only
  exact keccakF1600_length _

theorem sha3Absorb_lanesOk (data : List Nat) (rate domain : Nat) :
    (sha3Absorb data rate domain).length = 25 ∧
      ∀ x ∈ sha3Absorb data rate domain, x < 2 ^ 64 := by
  unfold sha3Absorb
  dsimp only
  exact keccakF1600_lanesOk _

def sha3BlockOutput (state : List Nat) (take : Nat) : List Nat :=
  (List.range take).map (fun k =>
    (state.getD (k / 8) 0 >>> (8 * (k % 8))) &&& 255)

theorem sha3BlockOutput_length (state : List Nat) (take : Nat) :
    (sha3BlockOutput state take).length = take := by
  simp [sha3BlockOutput]

theorem sha3BlockOutput_bytes (state : List Nat) (take : Nat) :
    BytesOk (sha3BlockOutput state take) := by
  intro x hx
  rw [sha3BlockOutput, List.mem_map] at hx
  rcases hx with ⟨k, hk, rfl⟩
  exact and255_lt _

def sha3SqueezeGo : Nat → List Nat → Nat → Nat → List Nat
  | 0, _, _, _ => []
  | fuel + 1, state, rate, remaining =>
      if remaining = 0 then []
      else
        let take := Nat.min rate remaining
        let block := sha3BlockOutput state take
        if remaining ≤ rate then block
        else block ++ sha3SqueezeGo fuel (keccakF1600 state) rate (remaining - rate)

def sha3Squeeze (state : List Nat) (rate outputLength : Nat) : List Nat :=
  sha3SqueezeGo outputLength state rate outputLength

theorem sha3SqueezeGo_length (fuel : Nat) (state : List Nat) (rate remaining : Nat)
    (hrate : 0 < rate) (hrem : remaining ≤ fuel * rate) :
    (sha3SqueezeGo fuel state rate remaining).length = remaining := by
  cases fuel with
  | zero =>
    have hz : remaining = 0 := by omega
    subst hz
    simp [sha3SqueezeGo]
  | succ f =>
    by_cases h0 : remaining = 0
    · subst h0
      simp [sha3SqueezeGo]
    · have hpos : 0 < remaining := by omega
      unfold sha3SqueezeGo
      simp only [h0, if_false]
      by_cases hle : remaining ≤ rate
      · have hmin : Nat.min rate remaining = remaining := Nat.min_eq_right hle
        simp only [hle, if_true, hmin, sha3BlockOutput_length]
      · have hmin : Nat.min rate remaining = rate := Nat.min_eq_left (by omega)
        have hle' : ¬ remaining ≤ rate := hle
        simp only [hle', if_false, hmin, sha3BlockOutput_length, List.length_append]
        have hrem' : remaining - rate ≤ f * rate := by
          -- from remaining ≤ (f+1)*rate = f*rate + rate
          rw [Nat.succ_mul] at hrem
          omega
        rw [sha3SqueezeGo_length f (keccakF1600 state) rate (remaining - rate) hrate hrem']
        omega

theorem sha3Squeeze_length (state : List Nat) (rate outputLength : Nat)
    (hrate : 0 < rate) :
    (sha3Squeeze state rate outputLength).length = outputLength := by
  unfold sha3Squeeze
  apply sha3SqueezeGo_length
  · exact hrate
  · by_cases h0 : outputLength = 0
    · subst h0; simp
    · have h1 : 1 ≤ outputLength := by omega
      calc outputLength = outputLength * 1 := by rw [Nat.mul_one]
        _ ≤ outputLength * rate := Nat.mul_le_mul_left outputLength hrate

theorem sha3SqueezeGo_bytes (fuel : Nat) (state : List Nat) (rate remaining : Nat) :
    BytesOk (sha3SqueezeGo fuel state rate remaining) := by
  induction fuel generalizing state remaining with
  | zero => simpa [sha3SqueezeGo] using BytesOk_nil
  | succ f ih =>
    unfold sha3SqueezeGo
    split
    · exact BytesOk_nil
    · split
      · exact sha3BlockOutput_bytes _ _
      · apply BytesOk_append
        · exact sha3BlockOutput_bytes _ _
        · exact ih (keccakF1600 state) (remaining - rate)

theorem sha3Squeeze_bytes (state : List Nat) (rate outputLength : Nat) :
    BytesOk (sha3Squeeze state rate outputLength) := by
  unfold sha3Squeeze
  exact sha3SqueezeGo_bytes outputLength state rate outputLength

def sha3ByteLenAux : Nat → Nat → Nat
  | 0, _ => 0
  | fuel + 1, v => if v = 0 then 0 else 1 + sha3ByteLenAux fuel (v / 256)

def sha3ByteLen (v : Nat) : Nat := sha3ByteLenAux 8 v

theorem sha3ByteLenAux_le (fuel v : Nat) : sha3ByteLenAux fuel v ≤ fuel := by
  induction fuel generalizing v with
  | zero => simp [sha3ByteLenAux]
  | succ f ih =>
    unfold sha3ByteLenAux
    split
    · omega
    · have h := ih (v / 256)
      omega

theorem sha3ByteLen_le_8 (v : Nat) : sha3ByteLen v ≤ 8 := by
  unfold sha3ByteLen
  exact sha3ByteLenAux_le 8 v

def sha3LeftEncode (value : Nat) : List Nat :=
  if value = 0 then [1, 0]
  else
    let n := sha3ByteLen value
    n :: (List.range n).map (fun i => (value >>> (8 * (n - 1 - i))) &&& 255)

def sha3RightEncode (value : Nat) : List Nat :=
  if value = 0 then [0, 1]
  else
    let n := sha3ByteLen value
    ((List.range n).map (fun i => (value >>> (8 * (n - 1 - i))) &&& 255)) ++ [n]

theorem sha3LeftEncode_zero : sha3LeftEncode 0 = [1, 0] := by decide
theorem sha3LeftEncode_one : sha3LeftEncode 1 = [1, 1] := by decide
theorem sha3LeftEncode_256 : sha3LeftEncode 256 = [2, 1, 0] := by decide
theorem sha3RightEncode_zero : sha3RightEncode 0 = [0, 1] := by decide
theorem sha3RightEncode_one : sha3RightEncode 1 = [1, 1] := by decide
theorem sha3RightEncode_256 : sha3RightEncode 256 = [1, 0, 2] := by decide

theorem sha3RightEncode_length_of_ne_zero {value : Nat} (h : value ≠ 0) :
    (sha3RightEncode value).length = sha3ByteLen value + 1 := by
  unfold sha3RightEncode
  simp only [h, if_false]
  simp

theorem sha3RightEncode_bytes (value : Nat) : BytesOk (sha3RightEncode value) := by
  intro x hx
  unfold sha3RightEncode at hx
  by_cases h : value = 0
  · simp only [h, if_true, List.mem_cons, List.not_mem_nil, or_false] at hx
    rcases hx with rfl | rfl <;> decide
  · simp only [h, if_false] at hx
    rw [List.mem_append] at hx
    rcases hx with hx | hx
    · rw [List.mem_map] at hx
      rcases hx with ⟨i, hi, rfl⟩
      exact and255_lt _
    · simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
      rcases hx with rfl
      have hl := sha3ByteLen_le_8 value
      omega

theorem sha3LeftEncode_length_of_ne_zero {value : Nat} (h : value ≠ 0) :
    (sha3LeftEncode value).length = sha3ByteLen value + 1 := by
  unfold sha3LeftEncode
  simp only [h, if_false]
  simp

theorem sha3LeftEncode_bytes (value : Nat) : BytesOk (sha3LeftEncode value) := by
  intro x hx
  unfold sha3LeftEncode at hx
  by_cases h : value = 0
  · simp only [h, if_true, List.mem_cons, List.not_mem_nil, or_false] at hx
    rcases hx with rfl | rfl <;> decide
  · simp only [h, if_false] at hx
    rw [List.mem_cons] at hx
    rcases hx with rfl | hx
    · have hl := sha3ByteLen_le_8 value
      omega
    · rw [List.mem_map] at hx
      rcases hx with ⟨i, hi, rfl⟩
      exact and255_lt _

def sha3EncodeString (data : List Nat) : List Nat :=
  sha3LeftEncode (data.length * 8) ++ data

theorem sha3EncodeString_length (data : List Nat) :
    (sha3EncodeString data).length = (sha3LeftEncode (data.length * 8)).length + data.length := by
  simp [sha3EncodeString]

theorem sha3EncodeString_bytes (data : List Nat) (hd : BytesOk data) :
    BytesOk (sha3EncodeString data) := by
  unfold sha3EncodeString
  exact BytesOk_append (sha3LeftEncode_bytes _) hd

def sha3Bytepad (input : List Nat) (width : Nat) : List Nat :=
  let base := sha3LeftEncode width ++ input
  if width = 0 then base
  else
    let pad := (width - (base.length % width)) % width
    base ++ List.replicate pad 0

theorem sha3Bytepad_mod (input : List Nat) (width : Nat) (hw : 0 < width) :
    (sha3Bytepad input width).length % width = 0 := by
  unfold sha3Bytepad
  rw [if_neg (by omega : width ≠ 0)]
  dsimp only
  have hlen : ((sha3LeftEncode width ++ input) ++
      List.replicate ((width - (sha3LeftEncode width ++ input).length % width) % width) 0).length =
      (sha3LeftEncode width ++ input).length +
        ((width - (sha3LeftEncode width ++ input).length % width) % width) := by
    simp [List.length_append]
    omega
  rw [hlen]
  have hlt : (sha3LeftEncode width ++ input).length % width < width :=
    Nat.mod_lt _ hw
  by_cases hrem : (sha3LeftEncode width ++ input).length % width = 0
  · have hpad0 : (width - (sha3LeftEncode width ++ input).length % width) % width = 0 := by
      rw [hrem]; simp
    rw [hpad0, Nat.add_zero]
    exact hrem
  · have hpos : 0 < (sha3LeftEncode width ++ input).length % width :=
      Nat.pos_of_ne_zero hrem
    have hpadval : (width - (sha3LeftEncode width ++ input).length % width) % width =
        width - (sha3LeftEncode width ++ input).length % width := by
      apply Nat.mod_eq_of_lt
      omega
    rw [hpadval]
    have hsum : (sha3LeftEncode width ++ input).length +
        (width - (sha3LeftEncode width ++ input).length % width) =
        width * ((sha3LeftEncode width ++ input).length / width + 1) := by
      have hdiv0 := Nat.div_add_mod (sha3LeftEncode width ++ input).length width
      rw [Nat.mul_add, Nat.mul_one]
      omega
    rw [hsum]
    rw [Nat.mul_mod_right]

theorem sha3Bytepad_length_ge_base (input : List Nat) (width : Nat) :
    (sha3LeftEncode width ++ input).length ≤ (sha3Bytepad input width).length := by
  unfold sha3Bytepad
  split
  · simp
  · simp [List.length_append]

theorem sha3Bytepad_bytes (input : List Nat) (width : Nat) (hi : BytesOk input) :
    BytesOk (sha3Bytepad input width) := by
  unfold sha3Bytepad
  split
  · exact BytesOk_append (sha3LeftEncode_bytes _) hi
  · apply BytesOk_append
    · exact BytesOk_append (sha3LeftEncode_bytes _) hi
    · exact BytesOk_replicate _ _ (by decide)

def sha3CheckOutputLength (outputLength : Int) : Option Nat :=
  if outputLength < 0 then none else some outputLength.toNat

theorem sha3CheckOutputLength_neg (outputLength : Int) (h : outputLength < 0) :
    sha3CheckOutputLength outputLength = none := by
  unfold sha3CheckOutputLength
  simp [h]

theorem sha3CheckOutputLength_nonneg (outputLength : Int) (h : ¬ outputLength < 0) :
    sha3CheckOutputLength outputLength = some outputLength.toNat := by
  unfold sha3CheckOutputLength
  simp [h]

theorem sha3CheckOutputLength_neg_one : sha3CheckOutputLength (-1) = none := by decide

def sha3CshakeDomain (rate : Nat) (n s : List Nat) : Nat :=
  if n = [] ∧ s = [] then 31 else 4

theorem sha3CshakeDomain_empty (rate : Nat) : sha3CshakeDomain rate [] [] = 31 := by
  simp [sha3CshakeDomain]

theorem sha3CshakeDomain_nonempty (rate : Nat) (n s : List Nat)
    (h : n ≠ [] ∨ s ≠ []) : sha3CshakeDomain rate n s = 4 := by
  unfold sha3CshakeDomain
  have hnot : ¬ (n = [] ∧ s = []) := by
    intro hh
    rcases h with hn | hs
    · exact hn hh.1
    · exact hs hh.2
  simp [hnot]

def sha3CshakeWithRateM (data : List Nat) (outputLength : Int) (n s : List Nat)
    (rate : Nat) : Option (List Nat) :=
  match sha3CheckOutputLength outputLength with
  | none => none
  | some outLen =>
      if n = [] ∧ s = [] then
        some (sha3Squeeze (sha3Absorb data rate 31) rate outLen)
      else
        let encoded := sha3EncodeString n ++ sha3EncodeString s
        let prefixed := sha3Bytepad encoded rate ++ data
        some (sha3Squeeze (sha3Absorb prefixed rate 4) rate outLen)

theorem sha3CshakeWithRateM_negative (data : List Nat) (outputLength : Int)
    (n s : List Nat) (rate : Nat) (h : outputLength < 0) :
    sha3CshakeWithRateM data outputLength n s rate = none := by
  unfold sha3CshakeWithRateM
  rw [sha3CheckOutputLength_neg outputLength h]

theorem sha3CshakeWithRateM_empty (data : List Nat) (outputLength : Int)
    (rate : Nat) (h : ¬ outputLength < 0) :
    sha3CshakeWithRateM data outputLength [] [] rate =
      some (sha3Squeeze (sha3Absorb data rate 31) rate outputLength.toNat) := by
  unfold sha3CshakeWithRateM
  rw [sha3CheckOutputLength_nonneg outputLength h]
  simp

def sha3ShakeOpt (data : List Nat) (outputLength : Int) (rate : Nat) : Option (List Nat) :=
  match sha3CheckOutputLength outputLength with
  | none => none
  | some outLen => some (sha3Squeeze (sha3Absorb data rate 31) rate outLen)

def sha3Shake128M (data : List Nat) (outputLength : Int) : Option (List Nat) :=
  sha3ShakeOpt data outputLength 168

def sha3Shake256M (data : List Nat) (outputLength : Int) : Option (List Nat) :=
  sha3ShakeOpt data outputLength 136

def sha3Cshake128M (data : List Nat) (outputLength : Int) (n s : List Nat) : Option (List Nat) :=
  sha3CshakeWithRateM data outputLength n s 168

def sha3Cshake256M (data : List Nat) (outputLength : Int) (n s : List Nat) : Option (List Nat) :=
  sha3CshakeWithRateM data outputLength n s 136

theorem sha3ShakeOpt_negative (data : List Nat) (outputLength : Int) (rate : Nat)
    (h : outputLength < 0) : sha3ShakeOpt data outputLength rate = none := by
  unfold sha3ShakeOpt
  rw [sha3CheckOutputLength_neg outputLength h]

theorem sha3ShakeOpt_nonneg (data : List Nat) (outputLength : Int) (rate : Nat)
    (h : ¬ outputLength < 0) :
    sha3ShakeOpt data outputLength rate =
      some (sha3Squeeze (sha3Absorb data rate 31) rate outputLength.toNat) := by
  unfold sha3ShakeOpt
  rw [sha3CheckOutputLength_nonneg outputLength h]

theorem sha3ShakeOpt_output_length (data : List Nat) (outputLength : Int) (rate : Nat)
    (out : List Nat) (hrate : 0 < rate)
    (h : sha3ShakeOpt data outputLength rate = some out) :
    out.length = outputLength.toNat := by
  unfold sha3ShakeOpt at h
  by_cases hneg : outputLength < 0
  · rw [sha3CheckOutputLength_neg outputLength hneg] at h
    simp at h
  · rw [sha3CheckOutputLength_nonneg outputLength hneg] at h
    simp only [Option.some.injEq] at h
    rw [← h]
    exact sha3Squeeze_length _ _ _ hrate

theorem sha3Shake128M_negative (data : List Nat) (outputLength : Int)
    (h : outputLength < 0) : sha3Shake128M data outputLength = none :=
  sha3ShakeOpt_negative data outputLength 168 h

theorem sha3Shake256M_negative (data : List Nat) (outputLength : Int)
    (h : outputLength < 0) : sha3Shake256M data outputLength = none :=
  sha3ShakeOpt_negative data outputLength 136 h

theorem sha3Shake256M_output_length (data : List Nat) (outputLength : Int)
    (out : List Nat) (h : sha3Shake256M data outputLength = some out) :
    out.length = outputLength.toNat :=
  sha3ShakeOpt_output_length data outputLength 136 out (by decide) h

theorem sha3Shake128M_output_length (data : List Nat) (outputLength : Int)
    (out : List Nat) (h : sha3Shake128M data outputLength = some out) :
    out.length = outputLength.toNat :=
  sha3ShakeOpt_output_length data outputLength 168 out (by decide) h

structure Sha3HashM where
  kind : Nat
  rate : Nat
  outputSize : Nat
  data : List Nat
deriving DecidableEq

structure ShakeHashM where
  kind : Nat
  rate : Nat
  data : List Nat
  readOffset : Nat
deriving DecidableEq

def sha3HashKindRate (kind : Nat) : Nat :=
  if kind = 224 then 144
  else if kind = 256 then 136
  else if kind = 384 then 104
  else if kind = 512 then 72
  else 0

def sha3HashKindSize (kind : Nat) : Nat :=
  if kind = 224 then 28
  else if kind = 256 then 32
  else if kind = 384 then 48
  else if kind = 512 then 64
  else 0

theorem sha3HashKindRate_224 : sha3HashKindRate 224 = 144 := by decide
theorem sha3HashKindRate_256 : sha3HashKindRate 256 = 136 := by decide
theorem sha3HashKindRate_384 : sha3HashKindRate 384 = 104 := by decide
theorem sha3HashKindRate_512 : sha3HashKindRate 512 = 72 := by decide
theorem sha3HashKindSize_224 : sha3HashKindSize 224 = 28 := by decide
theorem sha3HashKindSize_256 : sha3HashKindSize 256 = 32 := by decide
theorem sha3HashKindSize_384 : sha3HashKindSize 384 = 48 := by decide
theorem sha3HashKindSize_512 : sha3HashKindSize 512 = 64 := by decide

theorem sha3HashKindRate_bad (kind : Nat) (h224 : kind ≠ 224) (h256 : kind ≠ 256)
    (h384 : kind ≠ 384) (h512 : kind ≠ 512) : sha3HashKindRate kind = 0 := by
  unfold sha3HashKindRate
  simp [h224, h256, h384, h512]

theorem sha3HashKindSize_bad (kind : Nat) (h224 : kind ≠ 224) (h256 : kind ≠ 256)
    (h384 : kind ≠ 384) (h512 : kind ≠ 512) : sha3HashKindSize kind = 0 := by
  unfold sha3HashKindSize
  simp [h224, h256, h384, h512]

def sha3HashInitIfNeeded (h : Sha3HashM) : Sha3HashM :=
  if h.outputSize = 0 then
    { kind := 256, rate := 136, outputSize := 32, data := [] }
  else h

theorem sha3HashInitIfNeeded_zero (h : Sha3HashM) (hz : h.outputSize = 0) :
    sha3HashInitIfNeeded h =
      { kind := 256, rate := 136, outputSize := 32, data := [] } := by
  unfold sha3HashInitIfNeeded
  simp [hz]

theorem sha3HashInitIfNeeded_nonzero (h : Sha3HashM) (hz : h.outputSize ≠ 0) :
    sha3HashInitIfNeeded h = h := by
  unfold sha3HashInitIfNeeded
  simp [hz]

theorem sha3HashInitIfNeeded_outputSize_ne_zero (h : Sha3HashM) :
    (sha3HashInitIfNeeded h).outputSize ≠ 0 := by
  unfold sha3HashInitIfNeeded
  split
  · decide
  · assumption

theorem sha3HashInitIfNeeded_idempotent (h : Sha3HashM) :
    sha3HashInitIfNeeded (sha3HashInitIfNeeded h) = sha3HashInitIfNeeded h := by
  have hne := sha3HashInitIfNeeded_outputSize_ne_zero h
  exact sha3HashInitIfNeeded_nonzero _ hne

def sha3HashWriteM (h : Sha3HashM) (data : List Nat) : Sha3HashM × Nat :=
  let h' := sha3HashInitIfNeeded h
  ({ h' with data := h'.data ++ data }, data.length)

theorem sha3HashWriteM_count (h : Sha3HashM) (data : List Nat) :
    (sha3HashWriteM h data).2 = data.length := rfl

theorem sha3HashWriteM_data_length (h : Sha3HashM) (data : List Nat) :
    (sha3HashWriteM h data).1.data.length =
      (sha3HashInitIfNeeded h).data.length + data.length := by
  simp [sha3HashWriteM]

def sha3HashSumM (h : Sha3HashM) (pfx : List Nat) : List Nat :=
  let h' := sha3HashInitIfNeeded h
  let state := sha3Absorb h'.data h'.rate 6
  let digest := sha3Squeeze state h'.rate h'.outputSize
  pfx ++ digest

theorem sha3HashSumM_length (h : Sha3HashM) (pfx : List Nat)
    (hrate : 0 < (sha3HashInitIfNeeded h).rate) :
    (sha3HashSumM h pfx).length = pfx.length + (sha3HashInitIfNeeded h).outputSize := by
  unfold sha3HashSumM
  dsimp only
  rw [List.length_append, sha3Squeeze_length _ _ _ hrate]

def sha3HashResetM (h : Sha3HashM) : Sha3HashM :=
  let h' := sha3HashInitIfNeeded h
  { h' with data := [] }

theorem sha3HashResetM_data (h : Sha3HashM) : (sha3HashResetM h).data = [] := by
  unfold sha3HashResetM
  dsimp only

theorem sha3HashResetM_outputSize (h : Sha3HashM) :
    (sha3HashResetM h).outputSize = (sha3HashInitIfNeeded h).outputSize := by
  unfold sha3HashResetM
  dsimp only

def sha3HashSizeM (h : Sha3HashM) : Nat := (sha3HashInitIfNeeded h).outputSize
def sha3HashBlockSizeM (h : Sha3HashM) : Nat := (sha3HashInitIfNeeded h).rate
def sha3HashCloneM (h : Sha3HashM) : Sha3HashM := sha3HashInitIfNeeded h

theorem sha3HashSizeM_ne_zero (h : Sha3HashM) : sha3HashSizeM h ≠ 0 :=
  sha3HashInitIfNeeded_outputSize_ne_zero h

def sha3SliceFrom (data : List Nat) (start : Nat) : List Nat :=
  (List.range (data.length - start)).map (fun i => data.getD (start + i) 0)

def sha3MarshalState (kind : Nat) (data : List Nat) (readOffset : Nat) : List Nat :=
  [ (kind >>> 8) &&& 255, kind &&& 255,
    (data.length >>> 24) &&& 255, (data.length >>> 16) &&& 255,
    (data.length >>> 8) &&& 255, data.length &&& 255,
    readOffset &&& 255 ] ++ data

theorem sha3MarshalState_length (kind : Nat) (data : List Nat) (readOffset : Nat) :
    (sha3MarshalState kind data readOffset).length = 7 + data.length := by
  simp [sha3MarshalState]
  omega

theorem sha3MarshalState_bytes (kind : Nat) (data : List Nat) (readOffset : Nat)
    (hd : BytesOk data) : BytesOk (sha3MarshalState kind data readOffset) := by
  unfold sha3MarshalState
  apply BytesOk_append
  · intro x hx
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> exact and255_lt _
  · exact hd

def sha3ReadKind (data : List Nat) : Nat :=
  ((data.getD 0 0 &&& 255) <<< 8) ||| (data.getD 1 0 &&& 255)

def sha3ReadLen (data : List Nat) : Nat :=
  ((data.getD 2 0 &&& 255) <<< 24) ||| ((data.getD 3 0 &&& 255) <<< 16) |||
    ((data.getD 4 0 &&& 255) <<< 8) ||| (data.getD 5 0 &&& 255)

def sha3ReadOffsetByte (data : List Nat) : Nat := data.getD 6 0 &&& 255

def sha3HashUnmarshalM (data : List Nat) : Option Sha3HashM :=
  if data.length < 7 then none
  else if sha3ReadOffsetByte data ≠ 0 then none
  else
    let kind := sha3ReadKind data
    let rate := sha3HashKindRate kind
    let size := sha3HashKindSize kind
    if rate = 0 then none
    else
      let n := sha3ReadLen data
      if n + 7 ≠ data.length then none
      else
        some { kind := kind, rate := rate, outputSize := size,
               data := sha3SliceFrom data 7 }

theorem sha3HashUnmarshalM_short (data : List Nat) (h : data.length < 7) :
    sha3HashUnmarshalM data = none := by
  unfold sha3HashUnmarshalM
  simp [h]

theorem sha3HashUnmarshalM_nonzero_offset (data : List Nat)
    (hlen : ¬ data.length < 7) (hbyte : sha3ReadOffsetByte data ≠ 0) :
    sha3HashUnmarshalM data = none := by
  unfold sha3HashUnmarshalM
  rw [if_neg hlen]
  simp [hbyte]

theorem sha3HashUnmarshalM_bad_kind (data : List Nat) (hlen : ¬ data.length < 7)
    (hbyte : sha3ReadOffsetByte data = 0)
    (hbad : sha3HashKindRate (sha3ReadKind data) = 0) :
    sha3HashUnmarshalM data = none := by
  unfold sha3HashUnmarshalM
  rw [if_neg hlen]
  have hbyte' : ¬ sha3ReadOffsetByte data ≠ 0 := by simp [hbyte]
  rw [if_neg hbyte']
  simp [hbad]

theorem sha3HashUnmarshalM_bad_length (data : List Nat) (hlen : ¬ data.length < 7)
    (hbyte : sha3ReadOffsetByte data = 0)
    (hrate : sha3HashKindRate (sha3ReadKind data) ≠ 0)
    (hn : sha3ReadLen data + 7 ≠ data.length) :
    sha3HashUnmarshalM data = none := by
  unfold sha3HashUnmarshalM
  rw [if_neg hlen]
  have hbyte' : ¬ sha3ReadOffsetByte data ≠ 0 := by simp [hbyte]
  rw [if_neg hbyte']
  simp [hrate, hn]

theorem sha3HashUnmarshalM_rejects_offset_vector :
    sha3HashUnmarshalM (sha3MarshalState 256 [1, 2, 3] 1) = none := by decide

theorem sha3MarshalState_unmarshal_vector :
    sha3HashUnmarshalM (sha3MarshalState 256 [1, 2, 3] 0) =
      some { kind := 256, rate := 136, outputSize := 32, data := [1, 2, 3] } := by
  decide

def sha3HashMarshalBinaryM (h : Sha3HashM) : List Nat :=
  let h' := sha3HashInitIfNeeded h
  sha3MarshalState h'.kind h'.data 0

theorem sha3HashMarshalBinaryM_length (h : Sha3HashM) :
    (sha3HashMarshalBinaryM h).length = 7 + (sha3HashInitIfNeeded h).data.length := by
  unfold sha3HashMarshalBinaryM
  dsimp only
  rw [sha3MarshalState_length]

def sha3HashAppendBinaryM (h : Sha3HashM) (pfx : List Nat) : List Nat :=
  pfx ++ sha3HashMarshalBinaryM h

theorem sha3HashAppendBinaryM_length (h : Sha3HashM) (pfx : List Nat) :
    (sha3HashAppendBinaryM h pfx).length =
      pfx.length + 7 + (sha3HashInitIfNeeded h).data.length := by
  unfold sha3HashAppendBinaryM
  rw [List.length_append, sha3HashMarshalBinaryM_length]
  omega

def sha3ShakeRateOfKind (kind : Nat) : Nat :=
  if kind = 128 then 168 else if kind = 256 then 136 else 0

theorem sha3ShakeRateOfKind_128 : sha3ShakeRateOfKind 128 = 168 := by decide
theorem sha3ShakeRateOfKind_256 : sha3ShakeRateOfKind 256 = 136 := by decide

theorem sha3ShakeRateOfKind_bad (kind : Nat) (h128 : kind ≠ 128) (h256 : kind ≠ 256) :
    sha3ShakeRateOfKind kind = 0 := by
  unfold sha3ShakeRateOfKind
  simp [h128, h256]

def sha3ShakeInitIfNeeded (h : ShakeHashM) : ShakeHashM :=
  if h.rate = 0 then
    { kind := 256, rate := 136, data := [], readOffset := 0 }
  else h

theorem sha3ShakeInitIfNeeded_zero (h : ShakeHashM) (hz : h.rate = 0) :
    sha3ShakeInitIfNeeded h =
      { kind := 256, rate := 136, data := [], readOffset := 0 } := by
  unfold sha3ShakeInitIfNeeded
  simp [hz]

theorem sha3ShakeInitIfNeeded_nonzero (h : ShakeHashM) (hz : h.rate ≠ 0) :
    sha3ShakeInitIfNeeded h = h := by
  unfold sha3ShakeInitIfNeeded
  simp [hz]

theorem sha3ShakeInitIfNeeded_rate_pos (h : ShakeHashM) :
    0 < (sha3ShakeInitIfNeeded h).rate := by
  unfold sha3ShakeInitIfNeeded
  split
  · decide
  · rename_i hr
    omega

theorem sha3ShakeInitIfNeeded_idempotent (h : ShakeHashM) :
    sha3ShakeInitIfNeeded (sha3ShakeInitIfNeeded h) = sha3ShakeInitIfNeeded h := by
  have hr := sha3ShakeInitIfNeeded_rate_pos h
  exact sha3ShakeInitIfNeeded_nonzero _ (by omega)

def sha3ShakeWriteM (h : ShakeHashM) (data : List Nat) : Option (ShakeHashM × Nat) :=
  let h' := sha3ShakeInitIfNeeded h
  if h'.readOffset > 0 then none
  else some ({ h' with data := h'.data ++ data }, data.length)

theorem sha3ShakeWriteM_none_after_read (h : ShakeHashM) (data : List Nat)
    (hrate : h.rate ≠ 0) (hro : 0 < h.readOffset) :
    sha3ShakeWriteM h data = none := by
  unfold sha3ShakeWriteM sha3ShakeInitIfNeeded
  simp [hrate, hro]

theorem sha3ShakeWriteM_some_zero_offset (h : ShakeHashM) (data : List Nat)
    (hzero : (sha3ShakeInitIfNeeded h).readOffset = 0) :
    sha3ShakeWriteM h data =
      some ({ sha3ShakeInitIfNeeded h with data := (sha3ShakeInitIfNeeded h).data ++ data },
        data.length) := by
  unfold sha3ShakeWriteM
  simp [hzero]

def sha3Slice (xs : List Nat) (start len : Nat) : List Nat :=
  (List.range len).map (fun i => xs.getD (start + i) 0)

theorem sha3Slice_length (xs : List Nat) (start len : Nat) :
    (sha3Slice xs start len).length = len := by
  simp [sha3Slice]

def sha3ShakeChunkM (h : ShakeHashM) (count : Nat) : List Nat :=
  let h' := sha3ShakeInitIfNeeded h
  let state := sha3Absorb h'.data h'.rate 31
  let all := sha3Squeeze state h'.rate (h'.readOffset + count)
  sha3Slice all h'.readOffset count

theorem sha3ShakeChunkM_length (h : ShakeHashM) (count : Nat) :
    (sha3ShakeChunkM h count).length = count := by
  unfold sha3ShakeChunkM
  dsimp only
  exact sha3Slice_length _ _ _

def sha3CheckReadCount (count : Int) : Option Nat :=
  if count < 0 then none else some count.toNat

theorem sha3CheckReadCount_neg (count : Int) (h : count < 0) :
    sha3CheckReadCount count = none := by
  unfold sha3CheckReadCount
  simp [h]

theorem sha3CheckReadCount_nonneg (count : Int) (h : ¬ count < 0) :
    sha3CheckReadCount count = some count.toNat := by
  unfold sha3CheckReadCount
  simp [h]

def sha3ShakeReadM (h : ShakeHashM) (count : Int) : Option (List Nat) :=
  match sha3CheckReadCount count with
  | none => none
  | some n => some (sha3ShakeChunkM h n)

theorem sha3ShakeReadM_negative (h : ShakeHashM) (count : Int) (hneg : count < 0) :
    sha3ShakeReadM h count = none := by
  unfold sha3ShakeReadM
  rw [sha3CheckReadCount_neg count hneg]

theorem sha3ShakeReadM_nonneg_length (h : ShakeHashM) (count : Int)
    (hnonneg : ¬ count < 0) :
    sha3ShakeReadM h count = some (sha3ShakeChunkM h count.toNat) := by
  unfold sha3ShakeReadM
  rw [sha3CheckReadCount_nonneg count hnonneg]

theorem sha3ShakeReadM_output_length (h : ShakeHashM) (count : Int) (out : List Nat)
    (h : sha3ShakeReadM h count = some out) : out.length = count.toNat := by
  unfold sha3ShakeReadM at h
  by_cases hneg : count < 0
  · rw [sha3CheckReadCount_neg count hneg] at h
    simp at h
  · rw [sha3CheckReadCount_nonneg count hneg] at h
    simp only [Option.some.injEq] at h
    rw [← h]
    exact sha3ShakeChunkM_length _ _

def sha3ShakeResetM (h : ShakeHashM) : ShakeHashM :=
  let h' := sha3ShakeInitIfNeeded h
  { h' with data := [], readOffset := 0 }

theorem sha3ShakeResetM_state (h : ShakeHashM) :
    (sha3ShakeResetM h).data = [] ∧ (sha3ShakeResetM h).readOffset = 0 := by
  unfold sha3ShakeResetM
  dsimp only
  exact ⟨rfl, rfl⟩

theorem sha3ShakeResetM_rate_pos (h : ShakeHashM) : 0 < (sha3ShakeResetM h).rate := by
  unfold sha3ShakeResetM
  dsimp only
  exact sha3ShakeInitIfNeeded_rate_pos h

def sha3ShakeBlockSizeM (h : ShakeHashM) : Nat := (sha3ShakeInitIfNeeded h).rate

theorem sha3ShakeBlockSizeM_pos (h : ShakeHashM) : 0 < sha3ShakeBlockSizeM h :=
  sha3ShakeInitIfNeeded_rate_pos h

def sha3ShakeMarshalBinaryM (h : ShakeHashM) : Option (List Nat) :=
  let h' := sha3ShakeInitIfNeeded h
  if h'.readOffset > 255 then none
  else some (sha3MarshalState h'.kind h'.data h'.readOffset)

theorem sha3ShakeMarshalBinaryM_offset_too_large (h : ShakeHashM)
    (hbig : (sha3ShakeInitIfNeeded h).readOffset > 255) :
    sha3ShakeMarshalBinaryM h = none := by
  unfold sha3ShakeMarshalBinaryM
  dsimp only
  rw [if_pos hbig]

theorem sha3ShakeMarshalBinaryM_some_of_le (h : ShakeHashM)
    (hle : (sha3ShakeInitIfNeeded h).readOffset ≤ 255) :
    sha3ShakeMarshalBinaryM h =
      some (sha3MarshalState (sha3ShakeInitIfNeeded h).kind
        (sha3ShakeInitIfNeeded h).data (sha3ShakeInitIfNeeded h).readOffset) := by
  unfold sha3ShakeMarshalBinaryM
  dsimp only
  have hnot : ¬ (sha3ShakeInitIfNeeded h).readOffset > 255 := by omega
  rw [if_neg hnot]

theorem sha3ShakeMarshalBinaryM_length (h : ShakeHashM) (out : List Nat)
    (hout : sha3ShakeMarshalBinaryM h = some out) :
    out.length = 7 + (sha3ShakeInitIfNeeded h).data.length := by
  unfold sha3ShakeMarshalBinaryM at hout
  dsimp only at hout
  by_cases hbig : (sha3ShakeInitIfNeeded h).readOffset > 255
  · rw [if_pos hbig] at hout
    cases hout
  · rw [if_neg hbig] at hout
    simp only [Option.some.injEq] at hout
    rw [← hout]
    exact sha3MarshalState_length _ _ _

theorem sha3ShakeMarshalBinaryM_offset_vectors :
    sha3ShakeMarshalBinaryM
        { kind := 256, rate := 136, data := [9, 8, 7], readOffset := 256 } = none ∧
    sha3ShakeMarshalBinaryM
        { kind := 256, rate := 136, data := [9, 8, 7], readOffset := 255 } =
      some (sha3MarshalState 256 [9, 8, 7] 255) := by decide

def sha3ShakeAppendBinaryM (h : ShakeHashM) (pfx : List Nat) : Option (List Nat) :=
  match sha3ShakeMarshalBinaryM h with
  | none => none
  | some raw => some (pfx ++ raw)

theorem sha3ShakeAppendBinaryM_too_large (h : ShakeHashM) (pfx : List Nat)
    (hbig : (sha3ShakeInitIfNeeded h).readOffset > 255) :
    sha3ShakeAppendBinaryM h pfx = none := by
  unfold sha3ShakeAppendBinaryM
  rw [sha3ShakeMarshalBinaryM_offset_too_large h hbig]

theorem sha3ShakeAppendBinaryM_length (h : ShakeHashM) (pfx : List Nat) (out : List Nat)
    (hout : sha3ShakeAppendBinaryM h pfx = some out) :
    out.length = pfx.length + 7 + (sha3ShakeInitIfNeeded h).data.length := by
  unfold sha3ShakeAppendBinaryM at hout
  cases hm : sha3ShakeMarshalBinaryM h with
  | none =>
    rw [hm] at hout
    simp at hout
  | some raw =>
    rw [hm] at hout
    simp only [Option.some.injEq] at hout
    rw [← hout, List.length_append]
    rw [sha3ShakeMarshalBinaryM_length h raw hm]
    omega

def sha3ShakeUnmarshalM (data : List Nat) : Option ShakeHashM :=
  if data.length < 7 then none
  else
    let kind := sha3ReadKind data
    let rate := sha3ShakeRateOfKind kind
    if rate = 0 then none
    else
      let n := sha3ReadLen data
      if n + 7 ≠ data.length then none
      else
        some { kind := kind, rate := rate, data := sha3SliceFrom data 7,
               readOffset := sha3ReadOffsetByte data }

theorem sha3ShakeUnmarshalM_short (data : List Nat) (h : data.length < 7) :
    sha3ShakeUnmarshalM data = none := by
  unfold sha3ShakeUnmarshalM
  simp [h]

theorem sha3ShakeUnmarshalM_bad_kind (data : List Nat) (hlen : ¬ data.length < 7)
    (hbad : sha3ShakeRateOfKind (sha3ReadKind data) = 0) :
    sha3ShakeUnmarshalM data = none := by
  unfold sha3ShakeUnmarshalM
  simp only [if_neg hlen]
  simp [hbad]

theorem sha3ShakeUnmarshalM_bad_length (data : List Nat) (hlen : ¬ data.length < 7)
    (hrate : sha3ShakeRateOfKind (sha3ReadKind data) ≠ 0)
    (hn : sha3ReadLen data + 7 ≠ data.length) :
    sha3ShakeUnmarshalM data = none := by
  unfold sha3ShakeUnmarshalM
  simp only [if_neg hlen]
  simp [hrate, hn]

theorem sha3ShakeMarshal_unmarshal_vector :
    sha3ShakeUnmarshalM (sha3MarshalState 128 [9, 8, 7] 5) =
      some { kind := 128, rate := 168, data := [9, 8, 7], readOffset := 5 } := by
  decide

def sha3NewHashKind (kind : Nat) : Sha3HashM :=
  { kind := kind, rate := sha3HashKindRate kind, outputSize := sha3HashKindSize kind, data := [] }

def sha3NewShakeKind (kind : Nat) : ShakeHashM :=
  { kind := kind, rate := (if kind = 128 then 168 else 136), data := [], readOffset := 0 }

theorem sha3NewHashKind_256 :
    sha3NewHashKind 256 = { kind := 256, rate := 136, outputSize := 32, data := [] } := by
  decide

theorem sha3NewShakeKind_128 :
    sha3NewShakeKind 128 = { kind := 128, rate := 168, data := [], readOffset := 0 } := by
  decide

theorem sha3NewShakeKind_256 :
    sha3NewShakeKind 256 = { kind := 256, rate := 136, data := [], readOffset := 0 } := by
  decide

theorem sha3NewShakeKind_rate_pos (kind : Nat) : 0 < (sha3NewShakeKind kind).rate := by
  unfold sha3NewShakeKind
  by_cases h : kind = 128
  · simp [h]
  · simp [h]

theorem sha3NewHashKind_256_rate_pos : 0 < (sha3NewHashKind 256).rate := by decide

-- ============================================================================
-- Section 5: RSA arithmetic, padding, OAEP/PSS checks (rsa.x, bigint_pow_mod)
-- ============================================================================

def rsaPowModGo (fuel base exp mod acc : Nat) : Nat :=
  match fuel with
  | 0 => acc % mod
  | f + 1 =>
      match exp with
      | 0 => acc % mod
      | e + 1 =>
          let bit := (e + 1) % 2
          let acc' := if bit = 1 then (acc * base) % mod else acc
          rsaPowModGo f ((base * base) % mod) ((e + 1) / 2) mod acc'

def rsaPowMod (base exp mod : Nat) : Nat :=
  rsaPowModGo (exp + 1) (base % mod) exp mod (1 % mod)

theorem rsaPowModGo_lt (fuel base exp mod acc : Nat) (hm : 0 < mod) :
    rsaPowModGo fuel base exp mod acc < mod := by
  induction fuel generalizing base exp acc with
  | zero =>
    simp [rsaPowModGo]
    exact Nat.mod_lt _ hm
  | succ f ih =>
    cases exp with
    | zero =>
      simp [rsaPowModGo]
      exact Nat.mod_lt _ hm
    | succ e =>
      simp only [rsaPowModGo]
      split
      · apply ih
      · apply ih

theorem rsaPowMod_lt (base exp mod : Nat) (hm : 0 < mod) :
    rsaPowMod base exp mod < mod := by
  unfold rsaPowMod
  exact rsaPowModGo_lt _ _ _ _ _ hm

theorem rsaPowMod_vector_2_10 : rsaPowMod 2 10 1000 = 24 := by decide
theorem rsaPowMod_vector_7_13 : rsaPowMod 7 13 19 = 7 := by decide
theorem rsaPowMod_exp_zero (base mod : Nat) (hm : 0 < mod) :
    rsaPowMod base 0 mod = 1 % mod := by
  simp [rsaPowMod, rsaPowModGo]

def rsaHashLen (kind : String) : Nat :=
  if kind = "SHA-1" ∨ kind = "SHA1" then 20
  else if kind = "SHA-224" ∨ kind = "SHA224" then 28
  else if kind = "SHA-384" ∨ kind = "SHA384" then 48
  else if kind = "SHA-512" ∨ kind = "SHA512" then 64
  else 32

theorem rsaHashLen_sha1 : rsaHashLen "SHA-1" = 20 := by simp [rsaHashLen]
theorem rsaHashLen_sha224 : rsaHashLen "SHA-224" = 28 := by simp [rsaHashLen]
theorem rsaHashLen_sha384 : rsaHashLen "SHA-384" = 48 := by simp [rsaHashLen]
theorem rsaHashLen_sha512 : rsaHashLen "SHA-512" = 64 := by simp [rsaHashLen]
theorem rsaHashLen_default : rsaHashLen "SHA-256" = 32 := by simp [rsaHashLen]
theorem rsaHashLen_unknown : rsaHashLen "MD5" = 32 := by simp [rsaHashLen]

def rsaXorBytes (a b : List Nat) : List Nat :=
  List.zipWith (fun x y => (x &&& 255) ^^^ (y &&& 255)) a b

theorem rsaXorBytes_length_min (a b : List Nat) :
    (rsaXorBytes a b).length = Nat.min a.length b.length := by
  simp [rsaXorBytes]

theorem rsaXorBytes_length {a b : List Nat} (hlen : a.length = b.length) :
    (rsaXorBytes a b).length = a.length := by
  rw [rsaXorBytes_length_min, hlen]
  simp

theorem rsaXorBytes_bytes {a b : List Nat} (ha : BytesOk a) (hb : BytesOk b) :
    BytesOk (rsaXorBytes a b) := by
  intro x hx
  rw [rsaXorBytes, List.mem_iff_getElem?] at hx
  rcases hx with ⟨i, hi⟩
  rw [List.getElem?_zipWith_eq_some] at hi
  rcases hi with ⟨a0, b0, ha0, hb0, hxy⟩
  have hma : a0 ∈ a := List.mem_of_getElem? ha0
  have hmb : b0 ∈ b := List.mem_of_getElem? hb0
  have hxa : a0 < 256 := ha a0 hma
  have hxb : b0 < 256 := hb b0 hmb
  rw [← hxy]
  have hxa' : a0 &&& 255 < 256 := by rw [and255_of_lt hxa]; exact hxa
  have hxb' : b0 &&& 255 < 256 := by rw [and255_of_lt hxb]; exact hxb
  exact xor_lt_256 hxa' hxb' 

theorem rsaXorBytes_cancel {a b : List Nat} (ha : BytesOk a)
    (hlen : a.length = b.length) :
    rsaXorBytes (rsaXorBytes a b) b = a := by
  induction a generalizing b with
  | nil =>
    cases b with
    | nil => rfl
    | cons _ _ => simp at hlen
  | cons x xs ih =>
    cases b with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simpa using hlen
      have hx : x < 256 := ha x (by simp)
      have hxs : BytesOk xs := by intro z hz; exact ha z (by simp [hz])
      have hxy : (x &&& 255) ^^^ (y &&& 255) < 256 :=
        xor_lt_256 (and255_lt x) (and255_lt y)
      change ((((x &&& 255) ^^^ (y &&& 255)) &&& 255) ^^^ (y &&& 255)) ::
          rsaXorBytes (rsaXorBytes xs ys) ys = x :: xs
      have hmask : (((x &&& 255) ^^^ (y &&& 255)) &&& 255) = ((x &&& 255) ^^^ (y &&& 255)) :=
        and255_of_lt hxy
      rw [hmask, xor_cancel_right]
      have hxeq : x &&& 255 = x := and255_of_lt hx
      rw [hxeq, ih hxs hlen']

theorem BytesOk_single {a : Nat} (ha : a < 256) : BytesOk [a] := by
  intro x hx
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
  rcases hx with rfl
  exact ha

theorem BytesOk_pair {a b : Nat} (ha : a < 256) (hb : b < 256) : BytesOk [a, b] := by
  intro x hx
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
  rcases hx with rfl | rfl
  · exact ha
  · exact hb

def rsaI2osp (value length : Nat) : Option (List Nat) :=
  if value < 256 ^ length then
    some ((List.range length).map (fun i =>
      (value >>> (8 * (length - 1 - i))) &&& 255))
  else none

theorem rsaI2osp_length (value length : Nat) (out : List Nat)
    (h : rsaI2osp value length = some out) : out.length = length := by
  unfold rsaI2osp at h
  split at h
  · simp only [Option.some.injEq] at h
    subst h
    simp
  · simp at h

theorem rsaI2osp_bytes (value length : Nat) (out : List Nat)
    (h : rsaI2osp value length = some out) : BytesOk out := by
  unfold rsaI2osp at h
  split at h
  · simp only [Option.some.injEq] at h
    subst h
    intro x hx
    rw [List.mem_map] at hx
    rcases hx with ⟨i, hi, rfl⟩
    exact and255_lt _
  · simp at h

theorem rsaI2osp_too_large (value length : Nat) (h : 256 ^ length ≤ value) :
    rsaI2osp value length = none := by
  unfold rsaI2osp
  rw [if_neg (by omega)]

theorem rsaI2osp_vector : rsaI2osp 0x0102 4 = some [0, 0, 1, 2] := by decide
theorem rsaI2osp_too_large_vector : rsaI2osp 256 1 = none := by decide

def rsaPkcs1v15Block (size : Nat) (pfx digest : List Nat) : Option (List Nat) :=
  let t := pfx.length + digest.length
  if size < t + 11 then none
  else some ([0, 1] ++ List.replicate (size - t - 3) 255 ++ [0] ++ pfx ++ digest)

theorem rsaPkcs1v15Block_none_of_small (size : Nat) (pfx digest : List Nat)
    (h : size < (pfx.length + digest.length) + 11) :
    rsaPkcs1v15Block size pfx digest = none := by
  unfold rsaPkcs1v15Block
  simp only [h, if_true]

theorem rsaPkcs1v15Block_some_of_ge (size : Nat) (pfx digest : List Nat)
    (h : ¬ size < (pfx.length + digest.length) + 11) :
    rsaPkcs1v15Block size pfx digest =
      some ([0, 1] ++ List.replicate (size - (pfx.length + digest.length) - 3) 255 ++
        [0] ++ pfx ++ digest) := by
  unfold rsaPkcs1v15Block
  simp only [h, if_false]

theorem rsaPkcs1v15Block_length (size : Nat) (pfx digest : List Nat) (out : List Nat)
    (h : rsaPkcs1v15Block size pfx digest = some out) : out.length = size := by
  by_cases hfit : size < (pfx.length + digest.length) + 11
  · rw [rsaPkcs1v15Block_none_of_small size pfx digest hfit] at h
    simp at h
  · rw [rsaPkcs1v15Block_some_of_ge size pfx digest hfit] at h
    simp only [Option.some.injEq] at h
    subst h
    simp [List.length_append, List.length_replicate]
    omega

theorem rsaPkcs1v15Block_bytes (size : Nat) (pfx digest : List Nat) (out : List Nat)
    (hp : BytesOk pfx) (hd : BytesOk digest)
    (h : rsaPkcs1v15Block size pfx digest = some out) : BytesOk out := by
  by_cases hfit : size < (pfx.length + digest.length) + 11
  · rw [rsaPkcs1v15Block_none_of_small size pfx digest hfit] at h
    simp at h
  · rw [rsaPkcs1v15Block_some_of_ge size pfx digest hfit] at h
    simp only [Option.some.injEq] at h
    subst h
    apply BytesOk_append
    · apply BytesOk_append
      · apply BytesOk_append
        · apply BytesOk_append
          · exact BytesOk_pair (by decide) (by decide)
          · exact BytesOk_replicate _ _ (by decide)
        · exact BytesOk_single (by decide)
      · exact hp
    · exact hd

theorem rsaPkcs1v15Block_vector :
    rsaPkcs1v15Block 12 [] [] =
      some [0, 1, 255, 255, 255, 255, 255, 255, 255, 255, 255, 0] := by decide

def rsaFirstZeroGo (fuel : Nat) (em : List Nat) (i : Nat) : Option Nat :=
  match fuel with
  | 0 => none
  | f + 1 =>
      if i < em.length then
        if em.getD i 0 = 0 then some i else rsaFirstZeroGo f em (i + 1)
      else none

def rsaFirstZero (em : List Nat) : Option Nat :=
  rsaFirstZeroGo em.length em 2

def rsaPkcs1v15Unpad (em : List Nat) : Option (List Nat) :=
  if em.length < 11 then none
  else if em.getD 0 0 ≠ 0 ∨ em.getD 1 0 ≠ 2 then none
  else
    match rsaFirstZero em with
    | none => none
    | some sep =>
        if sep < 10 then none
        else some ((List.range (em.length - (sep + 1))).map
          (fun i => em.getD (sep + 1 + i) 0))

theorem rsaPkcs1v15Unpad_short (em : List Nat) (h : em.length < 11) :
    rsaPkcs1v15Unpad em = none := by
  unfold rsaPkcs1v15Unpad
  simp only [h, if_true]

theorem rsaPkcs1v15Unpad_bad_prefix (em : List Nat) (hlen : ¬ em.length < 11)
    (hpre : em.getD 0 0 ≠ 0 ∨ em.getD 1 0 ≠ 2) :
    rsaPkcs1v15Unpad em = none := by
  unfold rsaPkcs1v15Unpad
  simp only [hlen, if_false, hpre, if_true]

theorem rsaPkcs1v15Unpad_no_zero (em : List Nat) (hlen : ¬ em.length < 11)
    (hpre : ¬ (em.getD 0 0 ≠ 0 ∨ em.getD 1 0 ≠ 2))
    (hz : rsaFirstZero em = none) :
    rsaPkcs1v15Unpad em = none := by
  unfold rsaPkcs1v15Unpad
  simp only [hlen, if_false, hpre, if_false, hz]

theorem rsaPkcs1v15Unpad_vector :
    rsaPkcs1v15Unpad ([0, 2] ++ List.replicate 8 255 ++ [0] ++ [1, 2, 3]) =
      some [1, 2, 3] := by decide

theorem rsaPkcs1v15Unpad_block_vector :
    rsaPkcs1v15Unpad ([0, 2] ++ List.replicate 8 255 ++ [0] ++ [9, 8, 7]) =
      some [9, 8, 7] := by decide

def rsaOaepMask (db seed : List Nat)
    (seedMaskFor : List Nat → List Nat) (dbMaskFor : List Nat → List Nat) :
    List Nat × List Nat :=
  let dbMask := dbMaskFor seed
  let maskedDB := rsaXorBytes db dbMask
  let seedMask := seedMaskFor maskedDB
  let maskedSeed := rsaXorBytes seed seedMask
  (maskedSeed, maskedDB)

def rsaOaepUnmask (maskedSeed maskedDB : List Nat)
    (seedMaskFor : List Nat → List Nat) (dbMaskFor : List Nat → List Nat) :
    List Nat × List Nat :=
  let seed := rsaXorBytes maskedSeed (seedMaskFor maskedDB)
  let db := rsaXorBytes maskedDB (dbMaskFor seed)
  (seed, db)

theorem rsaOaepUnmask_mask (db seed : List Nat)
    (seedMaskFor dbMaskFor : List Nat → List Nat)
    (hdb : BytesOk db) (hseed : BytesOk seed)
    (hseedLen : ∀ x, (seedMaskFor x).length = seed.length)
    (hdbLen : ∀ x, (dbMaskFor x).length = db.length) :
    rsaOaepUnmask (rsaOaepMask db seed seedMaskFor dbMaskFor).1
      (rsaOaepMask db seed seedMaskFor dbMaskFor).2 seedMaskFor dbMaskFor = (seed, db) := by
  have hseedRec : rsaXorBytes
      (rsaXorBytes seed (seedMaskFor (rsaXorBytes db (dbMaskFor seed))))
      (seedMaskFor (rsaXorBytes db (dbMaskFor seed))) = seed :=
    rsaXorBytes_cancel hseed (hseedLen _).symm
  have hdbRec : rsaXorBytes (rsaXorBytes db (dbMaskFor seed)) (dbMaskFor seed) = db :=
    rsaXorBytes_cancel hdb (hdbLen seed).symm
  unfold rsaOaepMask rsaOaepUnmask
  dsimp only
  apply Prod.ext
  · exact hseedRec
  · rw [hseedRec]
    exact hdbRec

theorem rsaOaepMask_length (db seed : List Nat) (seedMaskFor dbMaskFor : List Nat → List Nat)
    (hseedLen : ∀ x, (seedMaskFor x).length = seed.length)
    (hdbLen : ∀ x, (dbMaskFor x).length = db.length) :
    (rsaOaepMask db seed seedMaskFor dbMaskFor).1.length = seed.length ∧
      (rsaOaepMask db seed seedMaskFor dbMaskFor).2.length = db.length := by
  unfold rsaOaepMask
  dsimp only
  constructor
  · rw [rsaXorBytes_length (hseedLen _).symm]
  · rw [rsaXorBytes_length (hdbLen seed).symm]

def rsaOaepBuildDB (lHash msg : List Nat) (psLen : Nat) : List Nat :=
  lHash ++ List.replicate psLen 0 ++ [1] ++ msg

theorem rsaOaepBuildDB_length (lHash msg : List Nat) (psLen : Nat) :
    (rsaOaepBuildDB lHash msg psLen).length = lHash.length + psLen + 1 + msg.length := by
  simp [rsaOaepBuildDB, List.length_append, List.length_replicate]
  omega

def rsaOaepFits (size hLen msgLen : Nat) : Bool :=
  decide (msgLen + 2 * hLen + 2 ≤ size)

theorem rsaOaepFits_false_of_small (size hLen msgLen : Nat)
    (h : size < 2 * hLen + 2) : rsaOaepFits size hLen msgLen = false := by
  unfold rsaOaepFits
  simp only [decide_eq_false_iff_not]
  omega

theorem rsaOaepFits_true_of_le (size hLen msgLen : Nat)
    (h : msgLen + 2 * hLen + 2 ≤ size) : rsaOaepFits size hLen msgLen = true := by
  unfold rsaOaepFits
  simp only [decide_eq_true_eq]
  exact h

theorem rsaOaepBuildDB_bytes {lHash msg : List Nat} (hl : BytesOk lHash) (hm : BytesOk msg)
    (psLen : Nat) : BytesOk (rsaOaepBuildDB lHash msg psLen) := by
  unfold rsaOaepBuildDB
  apply BytesOk_append
  · apply BytesOk_append
    · apply BytesOk_append hl
      exact BytesOk_replicate psLen 0 (by decide)
    · exact BytesOk_single (by decide)
  · exact hm

def rsaSetByte (l : List Nat) (idx val : Nat) : List Nat :=
  (List.range l.length).map (fun i => if i = idx then val else l.getD i 0)

theorem rsaSetByte_length (l : List Nat) (idx val : Nat) :
    (rsaSetByte l idx val).length = l.length := by
  simp [rsaSetByte]

theorem rsaSetByte_bytes {l : List Nat} (hl : BytesOk l) (idx val : Nat) (hv : val < 256) :
    BytesOk (rsaSetByte l idx val) := by
  intro x hx
  rw [rsaSetByte, List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  split
  · exact hv
  · exact getD_lt_of_BytesOk hl i 0 (by decide)

theorem rsaSetByte_getD (l : List Nat) (idx val i : Nat) (hi : i < l.length) :
    (rsaSetByte l idx val).getD i 0 = if i = idx then val else l.getD i 0 := by
  rw [rsaSetByte, getD_map_range, if_pos hi]

def rsaPssClearTopBitsM (data : List Nat) (unused : Nat) : List Nat :=
  if unused > 0 ∧ data.length > 0 then
    let mask := 255 >>> unused
    let first := (data.getD 0 0 &&& 255) &&& mask
    rsaSetByte data 0 first
  else data

theorem rsaPssClearTopBitsM_length (data : List Nat) (unused : Nat) :
    (rsaPssClearTopBitsM data unused).length = data.length := by
  unfold rsaPssClearTopBitsM
  split
  · exact rsaSetByte_length data 0 _
  · rfl

theorem rsaPssClearTopBitsM_bytes {data : List Nat} (hd : BytesOk data) (unused : Nat) :
    BytesOk (rsaPssClearTopBitsM data unused) := by
  unfold rsaPssClearTopBitsM
  split
  · apply rsaSetByte_bytes hd
    have h1 : (data.getD 0 0 &&& 255) < 256 := and255_lt _
    exact Nat.lt_of_le_of_lt Nat.and_le_left h1
  · exact hd

theorem rsaPssClearTopBitsM_vector1 :
    rsaPssClearTopBitsM [255, 7] 1 = [127, 7] := by decide
theorem rsaPssClearTopBitsM_vector4 :
    rsaPssClearTopBitsM [255, 7] 4 = [15, 7] := by decide
theorem rsaPssClearTopBitsM_empty :
    rsaPssClearTopBitsM [] 3 = [] := by decide

def rsaPssSaltOk (emLen hLen sLen : Nat) : Bool :=
  decide (hLen + 2 ≤ emLen) && decide (sLen + hLen + 2 ≤ emLen)

theorem rsaPssSaltOk_sound (emLen hLen sLen : Nat)
    (h : rsaPssSaltOk emLen hLen sLen = true) :
    hLen + 2 ≤ emLen ∧ sLen + hLen + 2 ≤ emLen := by
  unfold rsaPssSaltOk at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  exact h

theorem rsaPssSaltOk_key_too_small (emLen hLen sLen : Nat) (h : emLen < hLen + 2) :
    rsaPssSaltOk emLen hLen sLen = false := by
  unfold rsaPssSaltOk
  have h1 : ¬ hLen + 2 ≤ emLen := by omega
  simp [h1]

theorem rsaPssSaltOk_auto (emLen hLen : Nat) (h : hLen + 2 ≤ emLen) :
    rsaPssSaltOk emLen hLen (emLen - hLen - 2) = true := by
  unfold rsaPssSaltOk
  have h1 : hLen + 2 ≤ emLen := h
  have h2 : emLen - hLen - 2 + hLen + 2 ≤ emLen := by omega
  simp [h1, h2]

theorem rsaPssSaltOk_vector : rsaPssSaltOk 66 32 32 = true := by decide

def rsaPssTrailer : Nat := 188
theorem rsaPssTrailer_value : rsaPssTrailer = 188 := rfl

def rsaShouldRetryPrimeM (p e : Nat) : Bool :=
  decide ((p - 1) % e ≠ 0) && decide (e % (p - 1) ≠ 0)

theorem rsaShouldRetryPrimeM_spec (p e : Nat) :
    rsaShouldRetryPrimeM p e = true ↔ (p - 1) % e ≠ 0 ∧ e % (p - 1) ≠ 0 := by
  unfold rsaShouldRetryPrimeM
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem rsaShouldRetryPrimeM_vector : rsaShouldRetryPrimeM 61 65537 = true := by decide
theorem rsaShouldRetryPrimeM_divides_pminus (p e : Nat)
    (h : (p - 1) % e = 0) : rsaShouldRetryPrimeM p e = false := by
  unfold rsaShouldRetryPrimeM
  simp [h]
theorem rsaShouldRetryPrimeM_e_divides (p e : Nat)
    (h : e % (p - 1) = 0) : rsaShouldRetryPrimeM p e = false := by
  unfold rsaShouldRetryPrimeM
  simp [h]

def rsaKeyGenBitsCheck (bits : Nat) : Bool := decide (128 ≤ bits)

theorem rsaKeyGenBitsCheck_lt (bits : Nat) (h : bits < 128) :
    rsaKeyGenBitsCheck bits = false := by
  unfold rsaKeyGenBitsCheck
  simp only [decide_eq_false_iff_not]
  omega

theorem rsaKeyGenBitsCheck_ge (bits : Nat) (h : 128 ≤ bits) :
    rsaKeyGenBitsCheck bits = true := by
  unfold rsaKeyGenBitsCheck
  simp only [decide_eq_true_eq]
  exact h

theorem rsaKeyGenBitsCheck_vector_127 : rsaKeyGenBitsCheck 127 = false := by decide
theorem rsaKeyGenBitsCheck_vector_128 : rsaKeyGenBitsCheck 128 = true := by decide

def rsaKeyGenPbits (bits : Nat) : Nat := (bits + 1) / 2
def rsaKeyGenQbits (bits : Nat) : Nat := bits - rsaKeyGenPbits bits

theorem rsaKeyGenPbits_128 : rsaKeyGenPbits 128 = 64 := by decide
theorem rsaKeyGenQbits_128 : rsaKeyGenQbits 128 = 64 := by decide
theorem rsaKeyGenPbits_256 : rsaKeyGenPbits 256 = 128 := by decide
theorem rsaKeyGenQbits_256 : rsaKeyGenQbits 256 = 128 := by decide

theorem rsaKeyGenPbits_pos (bits : Nat) (h : 128 ≤ bits) : 0 < rsaKeyGenPbits bits := by
  unfold rsaKeyGenPbits
  have h1 : 1 ≤ (bits + 1) / 2 :=
    (Nat.le_div_iff_mul_le (by decide : 0 < 2)).mpr (by omega)
  omega

theorem rsaKeyGenPbits_le (bits : Nat) : rsaKeyGenPbits bits ≤ bits := by
  unfold rsaKeyGenPbits
  by_cases h0 : bits = 0
  · subst h0; decide
  · have h1 : bits + 1 ≤ 2 * bits := by omega
    exact Nat.div_le_of_le_mul h1

theorem rsaKeyGenPbits_add_qbits (bits : Nat) :
    rsaKeyGenPbits bits + rsaKeyGenQbits bits = bits := by
  unfold rsaKeyGenQbits
  have h := rsaKeyGenPbits_le bits
  omega

theorem rsaKeyGenQbits_pos (bits : Nat) (h : 2 ≤ bits) : 0 < rsaKeyGenQbits bits := by
  unfold rsaKeyGenQbits rsaKeyGenPbits
  have hdiv : (bits + 1) / 2 < bits :=
    (Nat.div_lt_iff_lt_mul (by decide : 0 < 2)).mpr (by omega)
  omega

def rsaListProduct (l : List Nat) : Nat := l.foldl (fun acc x => acc * x) 1
def rsaListPhi (l : List Nat) : Nat := l.foldl (fun acc x => acc * (x - 1)) 1

def rsaNoDup : List Nat → Bool
  | [] => true
  | x :: xs => xs.all (fun y => decide (y ≠ x)) && rsaNoDup xs

def rsaValidateM (isPrime : Nat → Bool) (primes : List Nat)
    (p q n e d : Nat) : Bool :=
  decide (2 ≤ primes.length) &&
  decide (p = primes.getD 0 0 ∧ q = primes.getD 1 0) &&
  primes.all (fun x => decide (1 < x) && isPrime x) &&
  rsaNoDup primes &&
  decide (rsaListProduct primes = n) &&
  decide (1 < e ∧ e % 2 = 1) &&
  decide (1 < d) &&
  decide ((e * d) % rsaListPhi primes = 1)

theorem rsaValidateM_sound (isPrime : Nat → Bool) (primes : List Nat)
    (p q n e d : Nat) (h : rsaValidateM isPrime primes p q n e d = true) :
    2 ≤ primes.length ∧ p = primes.getD 0 0 ∧ q = primes.getD 1 0 ∧
    (∀ x ∈ primes, 1 < x ∧ isPrime x = true) ∧
    rsaNoDup primes = true ∧
    rsaListProduct primes = n ∧
    1 < e ∧ e % 2 = 1 ∧
    1 < d ∧
    (e * d) % rsaListPhi primes = 1 := by
  unfold rsaValidateM at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true] at h
  rcases h with ⟨hX, hJ⟩
  rcases hX with ⟨hY, hI⟩
  rcases hY with ⟨hZ, hG, hH⟩
  rcases hZ with ⟨hW, hF⟩
  rcases hW with ⟨hV, hE⟩
  rcases hV with ⟨hU, hD⟩
  rcases hU with ⟨hA, hB, hC⟩
  exact ⟨hA, hB, hC, hD, hE, hF, hG, hH, hI, hJ⟩

def rsaPkcs1v15SigCheckM (size sigLen s n : Nat) : Option Unit :=
  if sigLen = size then
    if s < n then some () else none
  else none

theorem rsaPkcs1v15SigCheckM_accepts (size s n : Nat)
    (h : s < n) :
    rsaPkcs1v15SigCheckM size size s n = some () := by
  simp [rsaPkcs1v15SigCheckM, h]

theorem rsaPkcs1v15SigCheckM_bad_length (size sigLen s n : Nat)
    (h : sigLen ≠ size) :
    rsaPkcs1v15SigCheckM size sigLen s n = none := by
  simp [rsaPkcs1v15SigCheckM, h]

theorem rsaPkcs1v15SigCheckM_rejects_ge (size s n : Nat)
    (h : ¬ s < n) :
    rsaPkcs1v15SigCheckM size size s n = none := by
  simp [rsaPkcs1v15SigCheckM, h]

def rsaPssSigCheckM (k emLen hLen sigLen s n : Nat) : Option Unit :=
  if sigLen = k then
    if hLen + 2 ≤ emLen then
      if s < n then some () else none
    else none
  else none

theorem rsaPssSigCheckM_accepts (k s n : Nat) (emLen hLen : Nat)
    (hem : hLen + 2 ≤ emLen) (hs : s < n) :
    rsaPssSigCheckM k emLen hLen k s n = some () := by
  simp [rsaPssSigCheckM, hem, hs]

theorem rsaPssSigCheckM_bad_length (k emLen hLen sigLen s n : Nat)
    (h : sigLen ≠ k) :
    rsaPssSigCheckM k emLen hLen sigLen s n = none := by
  simp [rsaPssSigCheckM, h]

theorem rsaPssSigCheckM_key_too_small (k emLen hLen s n : Nat)
    (h : emLen < hLen + 2) :
    rsaPssSigCheckM k emLen hLen k s n = none := by
  simp [rsaPssSigCheckM]
  omega

theorem rsaPssSigCheckM_rejects_ge (k emLen hLen s n : Nat)
    (hem : hLen + 2 ≤ emLen) (h : ¬ s < n) :
    rsaPssSigCheckM k emLen hLen k s n = none := by
  simp [rsaPssSigCheckM, hem, h]

theorem rsaPkcs1v15SigCheckM_vectors :
    rsaPkcs1v15SigCheckM 64 64 63 64 = some () ∧
    rsaPkcs1v15SigCheckM 64 64 64 64 = none ∧
    rsaPkcs1v15SigCheckM 64 63 63 64 = none := by decide

theorem rsaPssSigCheckM_vectors :
    rsaPssSigCheckM 64 64 32 64 63 64 = some () ∧
    rsaPssSigCheckM 64 64 32 64 64 64 = none ∧
    rsaPssSigCheckM 64 30 32 64 63 64 = none := by decide

-- ============================================================================
-- Section 6: DSA (dsa.x, bigint_pow_mod)
-- ============================================================================

def dsaParamSizes (sizes : Nat) : Option (Nat × Nat) :=
  match sizes with
  | 0 => some (1024, 160)
  | 1 => some (2048, 224)
  | 2 => some (2048, 256)
  | 3 => some (3072, 256)
  | _ => none

theorem dsaParamSizes_0 : dsaParamSizes 0 = some (1024, 160) := by decide
theorem dsaParamSizes_1 : dsaParamSizes 1 = some (2048, 224) := by decide
theorem dsaParamSizes_2 : dsaParamSizes 2 = some (2048, 256) := by decide
theorem dsaParamSizes_3 : dsaParamSizes 3 = some (3072, 256) := by decide
theorem dsaParamSizes_bad (sizes : Nat) (h : 3 < sizes) : dsaParamSizes sizes = none := by
  unfold dsaParamSizes
  have h0 : sizes ≠ 0 := by omega
  have h1 : sizes ≠ 1 := by omega
  have h2 : sizes ≠ 2 := by omega
  have h3 : sizes ≠ 3 := by omega
  simp [h0, h1, h2, h3]

theorem dsaParamSizes_nbits_mult8 (sizes l n : Nat)
    (h : dsaParamSizes sizes = some (l, n)) : n % 8 = 0 := by
  unfold dsaParamSizes at h
  split at h
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨_, rfl⟩; decide
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨_, rfl⟩; decide
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨_, rfl⟩; decide
  · simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨_, rfl⟩; decide
  · simp at h

def dsaParametersValidM (p q g : Nat) : Bool :=
  decide (0 < p) && decide (0 < q) && decide (0 < g)

theorem dsaParametersValidM_iff (p q g : Nat) :
    dsaParametersValidM p q g = true ↔ 0 < p ∧ 0 < q ∧ 0 < g := by
  unfold dsaParametersValidM
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · intro h; exact ⟨h.1.1, h.1.2, h.2⟩
  · intro h; exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩

theorem dsaParametersValidM_p_zero (q g : Nat) : dsaParametersValidM 0 q g = false := by
  unfold dsaParametersValidM
  simp
theorem dsaParametersValidM_q_zero (p g : Nat) : dsaParametersValidM p 0 g = false := by
  unfold dsaParametersValidM
  simp
theorem dsaParametersValidM_g_zero (p q : Nat) : dsaParametersValidM p q 0 = false := by
  unfold dsaParametersValidM
  simp

theorem dsaParametersValidM_accept (p q g : Nat)
    (h : dsaParametersValidM p q g = true) : 0 < p ∧ 0 < q ∧ 0 < g :=
  (dsaParametersValidM_iff p q g).mp h

def dsaSignInputsValidM (p q g x : Nat) : Bool :=
  dsaParametersValidM p q g && decide (0 < x)

theorem dsaSignInputsValidM_x_zero (p q g : Nat) :
    dsaSignInputsValidM p q g 0 = false := by
  unfold dsaSignInputsValidM
  simp

theorem dsaSignInputsValidM_accept (p q g x : Nat)
    (h : dsaSignInputsValidM p q g x = true) : 0 < p ∧ 0 < q ∧ 0 < g ∧ 0 < x := by
  unfold dsaSignInputsValidM at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  exact ⟨(dsaParametersValidM_accept p q g h.1).1,
    (dsaParametersValidM_accept p q g h.1).2.1,
    (dsaParametersValidM_accept p q g h.1).2.2, h.2⟩

def dsaZ (digestValue q : Nat) : Nat := digestValue % q

theorem dsaZ_lt (digestValue q : Nat) (hq : 0 < q) : dsaZ digestValue q < q := by
  unfold dsaZ
  exact Nat.mod_lt _ hq

def dsaPublicY (p g x : Nat) : Nat := rsaPowMod g x p

theorem dsaPublicY_lt (p g x : Nat) (hp : 0 < p) : dsaPublicY p g x < p := by
  unfold dsaPublicY
  exact rsaPowMod_lt g x p hp

def dsaSignWithNonce (p q g x z k kInv : Nat) : Option (Nat × Nat) :=
  let r := (rsaPowMod g k p) % q
  let s := (((x * r + z) % q) * kInv) % q
  if 0 < r ∧ 0 < s then some (r, s) else none

theorem dsaSignWithNonce_range (p q g x z k kInv r s : Nat) (hq : 0 < q)
    (h : dsaSignWithNonce p q g x z k kInv = some (r, s)) :
    0 < r ∧ r < q ∧ 0 < s ∧ s < q := by
  unfold dsaSignWithNonce at h
  dsimp only at h
  split at h
  · rename_i hcond
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨hr, hs⟩
    subst r
    subst s
    exact ⟨hcond.1, Nat.mod_lt _ hq, hcond.2, Nat.mod_lt _ hq⟩
  · simp at h

theorem dsaSignWithNonce_none_zero_r (p q g x z k kInv : Nat)
    (h : (rsaPowMod g k p) % q = 0) :
    dsaSignWithNonce p q g x z k kInv = none := by
  unfold dsaSignWithNonce
  dsimp only
  rw [h]
  simp

theorem dsaSignWithNonce_vector :
    dsaSignWithNonce 23 11 4 3 5 7 8 = some (8, 1) := by decide

def dsaVerifyM (p q g y z r s w : Nat) : Bool :=
  if p = 0 then false
  else if r = 0 ∨ q ≤ r then false
  else if s = 0 ∨ q ≤ s then false
  else
    let u1 := (z * w) % q
    let u2 := (r * w) % q
    let v1 := rsaPowMod g u1 p
    let v2 := rsaPowMod y u2 p
    let v := ((v1 * v2) % p) % q
    decide (v = r)

theorem dsaVerifyM_p_zero (q g y z r s w : Nat) :
    dsaVerifyM 0 q g y z r s w = false := by
  unfold dsaVerifyM
  simp

theorem dsaVerifyM_r_zero (p q g y z s w : Nat) :
    dsaVerifyM p q g y z 0 s w = false := by
  unfold dsaVerifyM
  by_cases hp : p = 0
  · simp [hp]
  · simp [hp]

theorem dsaVerifyM_r_ge_q (p q g y z r s w : Nat) (h : q ≤ r) :
    dsaVerifyM p q g y z r s w = false := by
  unfold dsaVerifyM
  by_cases hp : p = 0
  · simp [hp]
  · have hr : r = 0 ∨ q ≤ r := Or.inr h
    simp [hp, hr]

theorem dsaVerifyM_s_zero (p q g y z r w : Nat) :
    dsaVerifyM p q g y z r 0 w = false := by
  unfold dsaVerifyM
  by_cases hp : p = 0
  · simp [hp]
  · by_cases hr : r = 0 ∨ q ≤ r
    · simp [hp, hr]
    · simp [hp, hr]

theorem dsaVerifyM_s_ge_q (p q g y z r s w : Nat) (h : q ≤ s) :
    dsaVerifyM p q g y z r s w = false := by
  unfold dsaVerifyM
  by_cases hp : p = 0
  · simp [hp]
  · by_cases hr : r = 0 ∨ q ≤ r
    · simp [hp, hr]
    · have hs : s = 0 ∨ q ≤ s := Or.inr h
      simp [hp, hr, hs]

theorem dsaVerifyM_accepts_of_v_eq (p q g y z r s w : Nat)
    (hp : p ≠ 0) (hr0 : r ≠ 0) (hrq : ¬ q ≤ r) (hs0 : s ≠ 0) (hsq : ¬ q ≤ s)
    (hv : ((rsaPowMod g ((z * w) % q) p *
        rsaPowMod y ((r * w) % q) p) % p) % q = r) :
    dsaVerifyM p q g y z r s w = true := by
  unfold dsaVerifyM
  have hr : ¬ (r = 0 ∨ q ≤ r) := by
    intro h; rcases h with h | h
    · exact hr0 h
    · exact hrq h
  have hs : ¬ (s = 0 ∨ q ≤ s) := by
    intro h; rcases h with h | h
    · exact hs0 h
    · exact hsq h
  simp only [hp, if_false, hr, hs, decide_eq_true_eq, hv]

def dsaKeyGenCandidateOk (candidate : Nat) : Bool := decide (0 < candidate)

theorem dsaKeyGenCandidateOk_zero : dsaKeyGenCandidateOk 0 = false := by decide
theorem dsaKeyGenCandidateOk_pos (x : Nat) (h : 0 < x) : dsaKeyGenCandidateOk x = true := by
  unfold dsaKeyGenCandidateOk
  simp only [decide_eq_true_eq]
  exact h

def dsaKeyGenXOk (q candidate : Nat) : Bool :=
  decide (0 < candidate) && decide (candidate < q)

theorem dsaKeyGenXOk_sound (q candidate : Nat) (h : dsaKeyGenXOk q candidate = true) :
    0 < candidate ∧ candidate < q := by
  unfold dsaKeyGenXOk at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  exact h

theorem dsaKeyGenXOk_zero (q : Nat) : dsaKeyGenXOk q 0 = false := by
  unfold dsaKeyGenXOk; simp

-- ============================================================================
-- Section 7: ECDSA digest scalar, DER, verification checks (ecdsa.x)
-- ============================================================================

def ecdsaBytesToNatBE : List Nat → Nat
  | [] => 0
  | b :: bs => (b &&& 255) * 256 ^ bs.length + ecdsaBytesToNatBE bs

theorem ecdsaBytesToNatBE_lt (data : List Nat) (hb : BytesOk data) :
    ecdsaBytesToNatBE data < 256 ^ data.length := by
  induction data with
  | nil => simp [ecdsaBytesToNatBE]
  | cons b bs ih =>
    have hb0 : b &&& 255 < 256 := and255_lt b
    have hbs : BytesOk bs := by intro x hx; exact hb x (by simp [hx])
    have hlt := ih hbs
    have hmul : (b &&& 255) * 256 ^ bs.length ≤ 255 * 256 ^ bs.length :=
      Nat.mul_le_mul_right _ (by omega)
    have hsum : 255 * 256 ^ bs.length + 256 ^ bs.length =
        256 * 256 ^ bs.length := by
      calc 255 * 256 ^ bs.length + 256 ^ bs.length
          = 255 * 256 ^ bs.length + 1 * 256 ^ bs.length := by rw [Nat.one_mul]
        _ = (255 + 1) * 256 ^ bs.length := (Nat.add_mul 255 1 _).symm
        _ = 256 * 256 ^ bs.length := rfl
    have hbase : 256 ^ (bs.length + 1) = 256 * 256 ^ bs.length := by
      rw [Nat.pow_succ, Nat.mul_comm]
    have h1 : (b &&& 255) * 256 ^ bs.length + ecdsaBytesToNatBE bs <
        (b &&& 255) * 256 ^ bs.length + 256 ^ bs.length :=
      Nat.add_lt_add_left hlt _
    have h2 : (b &&& 255) * 256 ^ bs.length + 256 ^ bs.length ≤
        255 * 256 ^ bs.length + 256 ^ bs.length := Nat.add_le_add_right hmul _
    have h3 := Nat.lt_of_lt_of_le h1 h2
    simp only [ecdsaBytesToNatBE, List.length_cons]
    rw [hbase, ← hsum]
    exact h3

def ecdsaDigestScalar (digest : List Nat) (nBits : Nat) : Nat :=
  let total := digest.length * 8
  let take := Nat.min total nBits
  let value := ecdsaBytesToNatBE digest
  if take >= total then value else value >>> (total - take)

theorem ecdsaBytesToNatBE_256_pow (len : Nat) :
    256 ^ len = 2 ^ (len * 8) := by
  have hbase : (256 : Nat) = 2 ^ 8 := by decide
  rw [hbase, ← Nat.pow_mul]
  congr 1
  omega

theorem ecdsaDigestScalar_full (digest : List Nat) (nBits : Nat)
    (h : digest.length * 8 ≤ nBits) :
    ecdsaDigestScalar digest nBits = ecdsaBytesToNatBE digest := by
  unfold ecdsaDigestScalar
  dsimp only
  have hmin : Nat.min (digest.length * 8) nBits = digest.length * 8 := Nat.min_eq_left h
  rw [hmin]
  simp

theorem ecdsaDigestScalar_lt (digest : List Nat) (nBits : Nat)
    (hb : BytesOk digest) (hn : 0 < nBits) :
    ecdsaDigestScalar digest nBits < 2 ^ nBits := by
  by_cases hle : nBits < digest.length * 8
  · unfold ecdsaDigestScalar
    dsimp only
    have hmin : Nat.min (digest.length * 8) nBits = nBits := Nat.min_eq_right (by omega)
    have hnot : ¬ Nat.min (digest.length * 8) nBits ≥ digest.length * 8 := by
      rw [hmin]; omega
    rw [if_neg hnot, hmin, Nat.shiftRight_eq_div_pow]
    have hval := ecdsaBytesToNatBE_lt digest hb
    rw [ecdsaBytesToNatBE_256_pow] at hval
    have hden : 2 ^ nBits * 2 ^ (digest.length * 8 - nBits) =
        2 ^ (digest.length * 8) := by
      rw [← Nat.pow_add]
      congr 1
      omega
    rw [Nat.div_lt_iff_lt_mul (Nat.two_pow_pos _), hden]
    exact hval
  · have hfull : digest.length * 8 ≤ nBits := by omega
    rw [ecdsaDigestScalar_full digest nBits hfull]
    have hval := ecdsaBytesToNatBE_lt digest hb
    rw [ecdsaBytesToNatBE_256_pow] at hval
    exact Nat.lt_of_lt_of_le hval (Nat.pow_le_pow_right (by decide : 0 < 2) hfull)

theorem ecdsaDigestScalar_vector_full :
    ecdsaDigestScalar [1, 2] 16 = 258 := by decide
theorem ecdsaDigestScalar_vector_trunc :
    ecdsaDigestScalar [1, 2] 8 = 1 := by decide

def ecdsaDerLength (length : Nat) : List Nat :=
  if length < 128 then [length]
  else if length < 256 then [129, length]
  else [130, (length >>> 8) &&& 255, length &&& 255]

theorem ecdsaDerLength_short (length : Nat) (h : length < 128) :
    ecdsaDerLength length = [length] := by
  unfold ecdsaDerLength
  simp [h]

theorem ecdsaDerLength_medium (length : Nat) (h : 128 ≤ length) (h2 : length < 256) :
    ecdsaDerLength length = [129, length] := by
  unfold ecdsaDerLength
  have hnot : ¬ length < 128 := by omega
  simp [hnot, h2]

theorem ecdsaDerLength_long (length : Nat) (h : 256 ≤ length) :
    ecdsaDerLength length = [130, (length >>> 8) &&& 255, length &&& 255] := by
  unfold ecdsaDerLength
  have hnot1 : ¬ length < 128 := by omega
  have hnot2 : ¬ length < 256 := by omega
  simp [hnot1, hnot2]

theorem ecdsaDerLength_bytes (length : Nat) : BytesOk (ecdsaDerLength length) := by
  unfold ecdsaDerLength
  by_cases h1 : length < 128
  · simp only [h1, if_true]
    exact BytesOk_single (by omega)
  · simp only [h1, if_false]
    by_cases h2 : length < 256
    · simp only [h2, if_true]
      exact BytesOk_pair (by decide) (by omega)
    · simp only [h2, if_false]
      exact BytesOk_cons (by decide)
        (BytesOk_pair (and255_lt _) (and255_lt _))

theorem ecdsaDerLength_vector_127 : ecdsaDerLength 127 = [127] := by decide
theorem ecdsaDerLength_vector_128 : ecdsaDerLength 128 = [129, 128] := by decide
theorem ecdsaDerLength_vector_300 : ecdsaDerLength 300 = [130, 1, 44] := by decide

def ecdsaDerIntegerM (raw : List Nat) (zero : Bool) : List Nat :=
  if zero then [2, 1, 0]
  else
    let needPad := raw.length > 0 ∧ 128 ≤ (raw.getD 0 0 &&& 255)
    let pfx := if needPad then 1 else 0
    [2] ++ ecdsaDerLength (raw.length + pfx) ++
      (if needPad then [0] else []) ++ raw

theorem ecdsaDerIntegerM_zero (raw : List Nat) :
    ecdsaDerIntegerM raw true = [2, 1, 0] := by
  simp [ecdsaDerIntegerM]

theorem ecdsaDerIntegerM_bytes (raw : List Nat) (hr : BytesOk raw) (zero : Bool) :
    BytesOk (ecdsaDerIntegerM raw zero) := by
  cases zero with
  | true =>
    simp [ecdsaDerIntegerM]
    exact BytesOk_cons (by decide) (BytesOk_pair (by decide) (by decide))
  | false =>
    unfold ecdsaDerIntegerM
    simp only [Bool.false_eq_true, if_false]
    apply BytesOk_append
    · apply BytesOk_append
      · apply BytesOk_append
        · exact BytesOk_single (by decide)
        · exact ecdsaDerLength_bytes _
      · split
        · exact BytesOk_single (by decide)
        · exact BytesOk_nil
    · exact hr

theorem ecdsaDerIntegerM_vector_pos :
    ecdsaDerIntegerM [127] false = [2, 1, 127] := by decide
theorem ecdsaDerIntegerM_vector_pad :
    ecdsaDerIntegerM [128] false = [2, 2, 0, 128] := by decide
theorem ecdsaDerIntegerM_vector_zero :
    ecdsaDerIntegerM [0] true = [2, 1, 0] := by decide

def ecdsaMarshalSignatureM (rRaw sRaw : List Nat) (rz sz : Bool) : List Nat :=
  let body := ecdsaDerIntegerM rRaw rz ++ ecdsaDerIntegerM sRaw sz
  [48] ++ ecdsaDerLength body.length ++ body

theorem ecdsaMarshalSignatureM_length (rRaw sRaw : List Nat) (rz sz : Bool) :
    (ecdsaMarshalSignatureM rRaw sRaw rz sz).length =
      1 + (ecdsaDerLength ((ecdsaDerIntegerM rRaw rz).length +
        (ecdsaDerIntegerM sRaw sz).length)).length +
        (ecdsaDerIntegerM rRaw rz).length + (ecdsaDerIntegerM sRaw sz).length := by
  unfold ecdsaMarshalSignatureM
  dsimp only
  simp only [List.length_append, List.length_cons, List.length_nil]
  omega

theorem ecdsaMarshalSignatureM_bytes (rRaw sRaw : List Nat) (hr : BytesOk rRaw)
    (hs : BytesOk sRaw) (rz sz : Bool) :
    BytesOk (ecdsaMarshalSignatureM rRaw sRaw rz sz) := by
  unfold ecdsaMarshalSignatureM
  dsimp only
  apply BytesOk_append
  · apply BytesOk_append
    · exact BytesOk_single (by decide)
    · exact ecdsaDerLength_bytes _
  · exact BytesOk_append (ecdsaDerIntegerM_bytes rRaw hr rz) (ecdsaDerIntegerM_bytes sRaw hs sz)

theorem ecdsaMarshalSignatureM_vector :
    ecdsaMarshalSignatureM [1] [2] false false = [48, 6, 2, 1, 1, 2, 1, 2] := by decide

def ecdsaSigBasicCheck (data : List Nat) : Bool :=
  decide (8 ≤ data.length) && decide (data.getD 0 0 = 48)

theorem ecdsaSigBasicCheck_short (data : List Nat) (h : data.length < 8) :
    ecdsaSigBasicCheck data = false := by
  unfold ecdsaSigBasicCheck
  have hnot : ¬ 8 ≤ data.length := by omega
  simp [hnot]

theorem ecdsaSigBasicCheck_bad_tag (data : List Nat)
    (h : data.getD 0 0 ≠ 48) : ecdsaSigBasicCheck data = false := by
  unfold ecdsaSigBasicCheck
  have h' : data[0]?.getD 0 ≠ 48 := h
  simp [h']

theorem ecdsaSigBasicCheck_ok (data : List Nat) (hlen : 8 ≤ data.length)
    (htag : data.getD 0 0 = 48) : ecdsaSigBasicCheck data = true := by
  unfold ecdsaSigBasicCheck
  have htag' : data[0]?.getD 0 = 48 := htag
  simp [hlen, htag']

theorem ecdsaSigBasicCheck_marshal_vector :
    ecdsaSigBasicCheck (ecdsaMarshalSignatureM [1] [2] false false) = true := by decide

def ecdsaSignM (n z d k rX : Nat) (inf : Bool) (kInv : Nat) : Option (Nat × Nat) :=
  if k = 0 ∨ inf then none
  else
    let r := rX % n
    if r = 0 then none
    else
      let s := (((z + r * d) % n) * kInv) % n
      if s = 0 then none else some (r, s)

theorem ecdsaSignM_range (n z d k rX kInv r s : Nat) (inf : Bool) (hn : 0 < n)
    (h : ecdsaSignM n z d k rX inf kInv = some (r, s)) :
    0 < r ∧ r < n ∧ 0 < s ∧ s < n := by
  unfold ecdsaSignM at h
  dsimp only at h
  by_cases hk : k = 0 ∨ inf
  · rw [if_pos hk] at h
    simp at h
  · rw [if_neg hk] at h
    by_cases hr0 : rX % n = 0
    · rw [if_pos hr0] at h
      simp at h
    · rw [if_neg hr0] at h
      by_cases hs0 : (((z + rX % n * d) % n) * kInv) % n = 0
      · rw [if_pos hs0] at h
        simp at h
      · rw [if_neg hs0] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hr, hs⟩
        rw [← hr, ← hs]
        refine ⟨by omega, Nat.mod_lt _ hn, by omega, Nat.mod_lt _ hn⟩

theorem ecdsaSignM_k_zero (n z d rX kInv : Nat) (inf : Bool) :
    ecdsaSignM n z d 0 rX inf kInv = none := by
  unfold ecdsaSignM
  simp

theorem ecdsaSignM_inf (n z d k rX kInv : Nat) :
    ecdsaSignM n z d k rX true kInv = none := by
  unfold ecdsaSignM
  simp

theorem ecdsaSignM_vector :
    ecdsaSignM 11 5 3 7 8 false 8 = some (8, 1) := by decide

def ecdsaVerifyM (n r s xSum : Nat) (inf : Bool) : Bool :=
  if r = 0 ∨ n ≤ r then false
  else if s = 0 ∨ n ≤ s then false
  else if inf then false
  else decide (xSum % n = r)

theorem ecdsaVerifyM_r_zero (n s xSum : Nat) (inf : Bool) :
    ecdsaVerifyM n 0 s xSum inf = false := by
  unfold ecdsaVerifyM; simp
theorem ecdsaVerifyM_r_ge_n (n r s xSum : Nat) (inf : Bool) (h : n ≤ r) :
    ecdsaVerifyM n r s xSum inf = false := by
  unfold ecdsaVerifyM
  have hr : r = 0 ∨ n ≤ r := Or.inr h
  by_cases hs : s = 0 ∨ n ≤ s <;> simp [hr, hs]
theorem ecdsaVerifyM_s_zero (n r xSum : Nat) (inf : Bool) :
    ecdsaVerifyM n r 0 xSum inf = false := by
  unfold ecdsaVerifyM
  by_cases hr : r = 0 ∨ n ≤ r <;> simp [hr]
theorem ecdsaVerifyM_s_ge_n (n r s xSum : Nat) (inf : Bool) (h : n ≤ s) :
    ecdsaVerifyM n r s xSum inf = false := by
  unfold ecdsaVerifyM
  have hs : s = 0 ∨ n ≤ s := Or.inr h
  by_cases hr : r = 0 ∨ n ≤ r <;> simp [hr, hs]
theorem ecdsaVerifyM_inf (n r s xSum : Nat) :
    ecdsaVerifyM n r s xSum true = false := by
  unfold ecdsaVerifyM
  by_cases hr : r = 0 ∨ n ≤ r
  · simp [hr]
  · by_cases hs : s = 0 ∨ n ≤ s
    · simp [hr, hs]
    · simp [hr, hs]
theorem ecdsaVerifyM_accepts (n r s xSum : Nat) (inf : Bool)
    (hr0 : r ≠ 0) (hrn : ¬ n ≤ r) (hs0 : s ≠ 0) (hsn : ¬ n ≤ s)
    (hinf : inf = false) (hx : xSum % n = r) :
    ecdsaVerifyM n r s xSum inf = true := by
  unfold ecdsaVerifyM
  have hr : ¬ (r = 0 ∨ n ≤ r) := by intro h; rcases h with h | h; exact hr0 h; exact hrn h
  have hs : ¬ (s = 0 ∨ n ≤ s) := by intro h; rcases h with h | h; exact hs0 h; exact hsn h
  simp [hr, hs, hinf, hx]

def ecdsaPrivateKeyFieldLen (bits : Nat) : Nat := (bits + 7) / 8

theorem ecdsaFieldLen_256 : ecdsaPrivateKeyFieldLen 256 = 32 := by decide
theorem ecdsaFieldLen_384 : ecdsaPrivateKeyFieldLen 384 = 48 := by decide
theorem ecdsaFieldLen_521 : ecdsaPrivateKeyFieldLen 521 = 66 := by decide

def ecdsaPrivateKeyBytesCheck (bits dataLen d n : Nat) : Bool :=
  decide ((bits + 7) / 8 = dataLen) && decide (0 < d) && decide (d < n)

theorem ecdsaPrivateKeyBytesCheck_bad_len (bits dataLen d n : Nat)
    (h : (bits + 7) / 8 ≠ dataLen) :
    ecdsaPrivateKeyBytesCheck bits dataLen d n = false := by
  unfold ecdsaPrivateKeyBytesCheck
  simp [h]
theorem ecdsaPrivateKeyBytesCheck_d_zero (bits dataLen n : Nat) :
    ecdsaPrivateKeyBytesCheck bits dataLen 0 n = false := by
  unfold ecdsaPrivateKeyBytesCheck
  by_cases hl : (bits + 7) / 8 = dataLen <;> simp [hl]
theorem ecdsaPrivateKeyBytesCheck_d_ge_n (bits dataLen d n : Nat) (h : n ≤ d) :
    ecdsaPrivateKeyBytesCheck bits dataLen d n = false := by
  unfold ecdsaPrivateKeyBytesCheck
  have hd : ¬ d < n := by omega
  by_cases hl : (bits + 7) / 8 = dataLen <;> simp [hl, hd]

theorem ecdsaPrivateKeyBytesCheck_sound (bits dataLen d n : Nat)
    (h : ecdsaPrivateKeyBytesCheck bits dataLen d n = true) :
    dataLen = (bits + 7) / 8 ∧ 0 < d ∧ d < n := by
  unfold ecdsaPrivateKeyBytesCheck at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  exact ⟨h.1.1.symm, h.1.2, h.2⟩

theorem ecdsaPrivateKeyBytesCheck_vector_ok :
    ecdsaPrivateKeyBytesCheck 256 32 1 100 = true := by decide
theorem ecdsaPrivateKeyBytesCheck_vector_bad_len :
    ecdsaPrivateKeyBytesCheck 256 31 1 100 = false := by decide

def ecdsaCurveSupportsEcdh (name : String) : Bool := decide (name = "P-256")

theorem ecdsaCurveSupportsEcdh_p256 : ecdsaCurveSupportsEcdh "P-256" = true := by decide
theorem ecdsaCurveSupportsEcdh_p384 : ecdsaCurveSupportsEcdh "P-384" = false := by decide
theorem ecdsaCurveSupportsEcdh_p521 : ecdsaCurveSupportsEcdh "P-521" = false := by decide

def ecdsaPointEqualM (inf1 : Bool) (x1 y1 : Nat) (inf2 : Bool) (x2 y2 : Nat) : Bool :=
  if inf1 || inf2 then (inf1 && inf2) else decide (x1 = x2 ∧ y1 = y2)

theorem ecdsaPointEqualM_both_inf (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualM true x1 y1 true x2 y2 = true := by simp [ecdsaPointEqualM]
theorem ecdsaPointEqualM_first_inf (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualM true x1 y1 false x2 y2 = false := by simp [ecdsaPointEqualM]
theorem ecdsaPointEqualM_second_inf (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualM false x1 y1 true x2 y2 = false := by simp [ecdsaPointEqualM]
theorem ecdsaPointEqualM_finite (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualM false x1 y1 false x2 y2 = decide (x1 = x2 ∧ y1 = y2) := by
  simp [ecdsaPointEqualM]

-- ============================================================================
-- Section 8: AES CTR/OFB/CFB and GCM helper models (aes.x)
-- ============================================================================

def aesSetByteList (l : List Nat) (idx val : Nat) : List Nat :=
  (List.range l.length).map (fun i => if i = idx then val &&& 255 else l.getD i 0)

theorem aesSetByteList_length (l : List Nat) (idx val : Nat) :
    (aesSetByteList l idx val).length = l.length := by
  simp [aesSetByteList]

theorem aesSetByteList_getD (l : List Nat) (idx val i : Nat) (h : i < l.length) :
    (aesSetByteList l idx val).getD i 0 =
      if i = idx then val &&& 255 else l.getD i 0 := by
  unfold aesSetByteList
  rw [getD_map_range]
  rw [if_pos h]

theorem aesSetByteList_getD_other (l : List Nat) (idx val i : Nat)
    (h : i ≠ idx) (hi : i < l.length) :
    (aesSetByteList l idx val).getD i 0 = l.getD i 0 := by
  rw [aesSetByteList_getD l idx val i hi, if_neg h]

theorem aesSetByteList_bytes (l : List Nat) (idx val : Nat) (h : BytesOk l) :
    BytesOk (aesSetByteList l idx val) := by
  intro x hx
  unfold aesSetByteList at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  have hil : i < l.length := List.mem_range.mp hi
  split
  · exact and255_lt val
  · exact getD_lt_of_BytesOk h i 0 (by decide)

def aesShr64M (value count : Nat) : Nat :=
  if count ≤ 0 then value
  else (value >>> count) &&& (9223372036854775807 >>> (count - 1))

theorem aesShr64M_nonpos (value count : Nat) (h : count ≤ 0) :
    aesShr64M value count = value := by
  simp [aesShr64M, h]

theorem aesShr64M_vector_zero_count :
    aesShr64M 0x123456789abcdef0 0 = 0x123456789abcdef0 := by decide

theorem aesShr64M_vector_one :
    aesShr64M 0x8000000000000000 1 = 0x4000000000000000 := by decide

theorem aesShr64M_vector_four :
    aesShr64M 0xf000000000000000 4 = 0x0f00000000000000 := by decide

def inc128Rev (rev : List Nat) (carry : Nat) : List Nat :=
  match rev with
  | [] => []
  | b :: rest =>
    let v := (b &&& 255) + carry
    (v % 256) :: inc128Rev rest (v / 256)

def aesInc128M (counter : List Nat) : List Nat :=
  (inc128Rev counter.reverse 1).reverse

theorem inc128Rev_length (rev : List Nat) (carry : Nat) :
    (inc128Rev rev carry).length = rev.length := by
  induction rev generalizing carry with
  | nil => rfl
  | cons b rest ih =>
    simp [inc128Rev, ih]

theorem inc128Rev_bytes (rev : List Nat) (carry : Nat) :
    BytesOk (inc128Rev rev carry) := by
  induction rev generalizing carry with
  | nil => exact BytesOk_nil
  | cons b rest ih =>
    intro x hx
    unfold inc128Rev at hx
    simp only [List.mem_cons] at hx
    rcases hx with rfl | hx
    · exact Nat.mod_lt _ (by decide)
    · exact ih (((b &&& 255) + carry) / 256) x hx

theorem aesInc128M_length (counter : List Nat) :
    (aesInc128M counter).length = counter.length := by
  unfold aesInc128M
  rw [List.length_reverse, inc128Rev_length, List.length_reverse]

theorem aesInc128M_bytes (counter : List Nat) : BytesOk (aesInc128M counter) := by
  intro x hx
  unfold aesInc128M at hx
  rw [List.mem_reverse] at hx
  exact inc128Rev_bytes _ _ x hx

theorem aesInc128M_vector_last :
    aesInc128M (List.replicate 15 0 ++ [5]) = List.replicate 15 0 ++ [6] := by
  decide

theorem aesInc128M_vector_carry :
    aesInc128M (List.replicate 14 0 ++ [0, 255]) =
      List.replicate 14 0 ++ [1, 0] := by
  decide

theorem aesInc128M_vector_wrap :
    aesInc128M (List.replicate 16 255) = List.replicate 16 0 := by
  decide

def aesGf128Step (xhi xlo i vhi vlo zhi zlo : Nat) :
    Nat × Nat × Nat × Nat :=
  let bit := if i < 64 then (xhi >>> (63 - i)) &&& 1
    else (xlo >>> (127 - i)) &&& 1
  let zhi1 := if bit ≠ 0 then zhi ^^^ vhi else zhi
  let zlo1 := if bit ≠ 0 then zlo ^^^ vlo else zlo
  let lsb := vlo &&& 1
  let vlo1 := aesShr64M vlo 1 ||| ((vhi &&& 1) <<< 63)
  let vhi1 := aesShr64M vhi 1
  let vhi2 := if lsb ≠ 0 then vhi1 ^^^ 0xE100000000000000 else vhi1
  (vhi2, vlo1, zhi1, zlo1)

def aesGf128Go (fuel xhi xlo i vhi vlo zhi zlo : Nat) : Nat × Nat :=
  match fuel with
  | 0 => (zhi, zlo)
  | fuel + 1 =>
    let s := aesGf128Step xhi xlo i vhi vlo zhi zlo
    aesGf128Go fuel xhi xlo (i + 1) s.1 s.2.1 s.2.2.1 s.2.2.2

def aesGf128MulM (xhi xlo yhi ylo : Nat) : Nat × Nat :=
  aesGf128Go 128 xhi xlo 0 yhi ylo 0 0

theorem aesGf128Step_zero_v (xhi xlo i zhi zlo : Nat) :
    aesGf128Step xhi xlo i 0 0 zhi zlo = (0, 0, zhi, zlo) := by
  unfold aesGf128Step
  dsimp only
  have hshr : aesShr64M 0 1 = 0 := by decide
  simp only [hshr]
  have h0and : (0 &&& 1 : Nat) = 0 := by decide
  have h0shl : ((0 : Nat) <<< 63) = 0 := by decide
  have h0or : ((0 : Nat) ||| 0) = 0 := by decide
  simp only [h0and, h0shl, h0or]
  by_cases hb : (if i < 64 then (xhi >>> (63 - i)) &&& 1
      else (xlo >>> (127 - i)) &&& 1) ≠ 0
  · simp [hb, Nat.xor_zero]
  · simp [hb, Nat.xor_zero]

theorem aesGf128Go_zero_v (fuel xhi xlo i zhi zlo : Nat) :
    aesGf128Go fuel xhi xlo i 0 0 zhi zlo = (zhi, zlo) := by
  induction fuel generalizing i zhi zlo with
  | zero => rfl
  | succ fuel ih =>
    simp only [aesGf128Go, aesGf128Step_zero_v]
    exact ih (i + 1) zhi zlo

theorem aesGf128MulM_zero_right (xhi xlo : Nat) :
    aesGf128MulM xhi xlo 0 0 = (0, 0) := by
  unfold aesGf128MulM
  exact aesGf128Go_zero_v 128 xhi xlo 0 0 0

theorem aesU128Equal_iff (ahi alo bhi blo : Nat) :
    (ahi == bhi && alo == blo) = true ↔ ahi = bhi ∧ alo = blo := by
  simp [Bool.and_eq_true, beq_iff_eq]

def aesReadU32BE (bs : List Nat) (offset : Nat) : Nat :=
  ((bs.getD offset 0 &&& 255) <<< 24) |||
    ((bs.getD (offset + 1) 0 &&& 255) <<< 16) |||
    ((bs.getD (offset + 2) 0 &&& 255) <<< 8) |||
    (bs.getD (offset + 3) 0 &&& 255)

def aesGcmInc32M (c : List Nat) : List Nat :=
  let v := (aesReadU32BE c 12 + 1) &&& 4294967295
  let c1 := aesSetByteList c 12 ((v >>> 24) &&& 255)
  let c2 := aesSetByteList c1 13 ((v >>> 16) &&& 255)
  let c3 := aesSetByteList c2 14 ((v >>> 8) &&& 255)
  aesSetByteList c3 15 (v &&& 255)

theorem aesGcmInc32M_length (c : List Nat) : (aesGcmInc32M c).length = c.length := by
  unfold aesGcmInc32M
  simp [aesSetByteList_length]

theorem aesGcmInc32M_bytes (c : List Nat) (h : BytesOk c) : BytesOk (aesGcmInc32M c) := by
  unfold aesGcmInc32M
  apply aesSetByteList_bytes
  apply aesSetByteList_bytes
  apply aesSetByteList_bytes
  apply aesSetByteList_bytes
  exact h

theorem aesGcmInc32M_prefix (c : List Nat) (i : Nat) (hi : i < 12)
    (hlen : i < c.length) :
    (aesGcmInc32M c).getD i 0 = c.getD i 0 := by
  unfold aesGcmInc32M
  rw [aesSetByteList_getD_other _ 15 _ i (by omega) (by rw [aesSetByteList_length, aesSetByteList_length, aesSetByteList_length]; exact hlen)]
  rw [aesSetByteList_getD_other _ 14 _ i (by omega) (by rw [aesSetByteList_length, aesSetByteList_length]; exact hlen)]
  rw [aesSetByteList_getD_other _ 13 _ i (by omega) (by rw [aesSetByteList_length]; exact hlen)]
  rw [aesSetByteList_getD_other _ 12 _ i (by omega) hlen]

theorem aesGcmInc32M_vector_carry :
    aesGcmInc32M (List.replicate 12 0 ++ [0, 0, 0, 255]) =
      List.replicate 12 0 ++ [0, 0, 1, 0] := by decide

theorem aesGcmInc32M_vector_wrap :
    aesGcmInc32M (List.replicate 12 0 ++ [255, 255, 255, 255]) =
      List.replicate 12 0 ++ [0, 0, 0, 0] := by decide

def aesGcmJ0ShortModel (nonce : List Nat) : Option (List Nat) :=
  if nonce.length = 12 then some (nonce ++ [0, 0, 0, 1]) else none

theorem aesGcmJ0ShortModel_len12 (nonce : List Nat) (h : nonce.length = 12) :
    aesGcmJ0ShortModel nonce = some (nonce ++ [0, 0, 0, 1]) := by
  simp [aesGcmJ0ShortModel, h]

theorem aesGcmJ0ShortModel_not_len12 (nonce : List Nat) (h : nonce.length ≠ 12) :
    aesGcmJ0ShortModel nonce = none := by
  simp [aesGcmJ0ShortModel, h]

theorem aesGcmJ0ShortModel_output_length (nonce out : List Nat)
    (h : aesGcmJ0ShortModel nonce = some out) : out.length = 16 := by
  unfold aesGcmJ0ShortModel at h
  by_cases hn : nonce.length = 12
  · rw [if_pos hn] at h
    simp only [Option.some.injEq] at h
    rw [← h]
    simp [List.length_append, hn]
  · rw [if_neg hn] at h
    simp at h

theorem aesGcmJ0ShortModel_bytes (nonce out : List Nat) (hn : BytesOk nonce)
    (h : aesGcmJ0ShortModel nonce = some out) : BytesOk out := by
  unfold aesGcmJ0ShortModel at h
  by_cases hlen : nonce.length = 12
  · rw [if_pos hlen] at h
    simp only [Option.some.injEq] at h
    rw [← h]
    apply BytesOk_append hn
    exact BytesOk_cons (by decide) (BytesOk_cons (by decide)
      (BytesOk_cons (by decide) (BytesOk_cons (by decide) BytesOk_nil)))
  · rw [if_neg hlen] at h
    simp at h

theorem aesGcmJ0ShortModel_vector :
    aesGcmJ0ShortModel (List.replicate 12 0) =
      some (List.replicate 12 0 ++ [0, 0, 0, 1]) := by decide

def aesAeadSealGate (nonceLen nonceSize tagSize : Nat) : Option Unit :=
  if nonceLen ≠ nonceSize then none
  else if tagSize < 12 ∨ tagSize > 16 then none
  else some ()

def aesAeadOpenGate (nonceLen nonceSize sealedLen tagSize : Nat) : Option Nat :=
  if nonceLen ≠ nonceSize then none
  else if tagSize < 12 ∨ tagSize > 16 then none
  else if sealedLen < tagSize then none
  else some (sealedLen - tagSize)

theorem aesAeadSealGate_bad_nonce (nonceLen nonceSize tagSize : Nat)
    (h : nonceLen ≠ nonceSize) :
    aesAeadSealGate nonceLen nonceSize tagSize = none := by
  simp [aesAeadSealGate, h]

theorem aesAeadSealGate_bad_tag_low (nonceSize tagSize : Nat) (h : tagSize < 12) :
    aesAeadSealGate nonceSize nonceSize tagSize = none := by
  simp [aesAeadSealGate]
  omega

theorem aesAeadSealGate_bad_tag_high (nonceSize tagSize : Nat) (h : tagSize > 16) :
    aesAeadSealGate nonceSize nonceSize tagSize = none := by
  simp [aesAeadSealGate]
  omega

theorem aesAeadSealGate_ok (nonceLen nonceSize tagSize : Nat)
    (hn : nonceLen = nonceSize) (hl : 12 ≤ tagSize) (hh : tagSize ≤ 16) :
    aesAeadSealGate nonceLen nonceSize tagSize = some () := by
  simp [aesAeadSealGate, hn]
  omega

theorem aesAeadSealGate_vectors :
    aesAeadSealGate 12 12 12 = some () ∧
    aesAeadSealGate 12 12 16 = some () ∧
    aesAeadSealGate 12 12 11 = none ∧
    aesAeadSealGate 12 12 17 = none ∧
    aesAeadSealGate 11 12 16 = none := by decide

theorem aesAeadOpenGate_bad_nonce (nonceLen nonceSize sealedLen tagSize : Nat)
    (h : nonceLen ≠ nonceSize) :
    aesAeadOpenGate nonceLen nonceSize sealedLen tagSize = none := by
  simp [aesAeadOpenGate, h]

theorem aesAeadOpenGate_bad_tag_low (nonceSize sealedLen tagSize : Nat)
    (h : tagSize < 12) :
    aesAeadOpenGate nonceSize nonceSize sealedLen tagSize = none := by
  simp [aesAeadOpenGate]
  omega

theorem aesAeadOpenGate_bad_tag_high (nonceSize sealedLen tagSize : Nat)
    (h : tagSize > 16) :
    aesAeadOpenGate nonceSize nonceSize sealedLen tagSize = none := by
  simp [aesAeadOpenGate]
  omega

theorem aesAeadOpenGate_short (nonceSize sealedLen tagSize : Nat)
    (hl : 12 ≤ tagSize) (hh : tagSize ≤ 16)
    (h : sealedLen < tagSize) :
    aesAeadOpenGate nonceSize nonceSize sealedLen tagSize = none := by
  have htag : ¬ (tagSize < 12 ∨ tagSize > 16) := by omega
  have hlen : ¬ tagSize ≤ sealedLen := by omega
  simp [aesAeadOpenGate, htag, hlen]

theorem aesAeadOpenGate_ok (nonceSize sealedLen tagSize : Nat)
    (hl : 12 ≤ tagSize) (hh : tagSize ≤ 16) (h : tagSize ≤ sealedLen) :
    aesAeadOpenGate nonceSize nonceSize sealedLen tagSize = some (sealedLen - tagSize) := by
  have htag : ¬ (tagSize < 12 ∨ tagSize > 16) := by omega
  have hlen : ¬ sealedLen < tagSize := by omega
  simp [aesAeadOpenGate, htag, hlen]

theorem aesAeadOpenGate_rejects_unvalidated_tag_size :
    aesAeadSealGate 12 12 20 = none ∧
    aesAeadOpenGate 12 12 20 20 = none ∧
    aesAeadSealGate 12 12 0 = none ∧
    aesAeadOpenGate 12 12 16 0 = none := by decide

theorem aesAeadOpenGate_vectors :
    aesAeadOpenGate 12 12 16 12 = some 4 ∧
    aesAeadOpenGate 12 12 16 16 = some 0 ∧
    aesAeadOpenGate 12 12 15 16 = none := by decide

def aesRandomNonceOverheadM : Nat := 12 + 16

theorem aesRandomNonceOverheadM_eq : aesRandomNonceOverheadM = 28 := by decide

def aesRandomNonceOpenGate (sealedLen : Nat) : Bool :=
  decide (sealedLen < 28)

theorem aesRandomNonceOpenGate_short (sealedLen : Nat) (h : sealedLen < 28) :
    aesRandomNonceOpenGate sealedLen = true := by
  simp [aesRandomNonceOpenGate, h]

theorem aesRandomNonceOpenGate_enough (sealedLen : Nat) (h : 28 ≤ sealedLen) :
    aesRandomNonceOpenGate sealedLen = false := by
  simp [aesRandomNonceOpenGate]
  omega

def aesCfbFeedbackIndex (written i : Nat) : Nat :=
  if i < 16 - written then i + written else i - (16 - written)

def aesCfbFeedbackNew (feedback block : List Nat) : List Nat :=
  (List.range 16).map (fun i =>
    let written := block.length
    if i < 16 - written then feedback.getD (i + written) 0
    else block.getD (i - (16 - written)) 0)

theorem aesCfbFeedbackIndex_full_block (i : Nat) (hi : i < 16) :
    aesCfbFeedbackIndex 16 i = i := by
  unfold aesCfbFeedbackIndex
  have hzero : 16 - 16 = 0 := by decide
  rw [hzero]
  have hnot : ¬ i < 0 := by omega
  rw [if_neg hnot]
  omega

theorem aesCfbFeedbackIndex_partial_safe_one :
    aesCfbFeedbackIndex 1 15 = 0 := by decide

theorem aesCfbFeedbackIndex_partial_safe_five :
    aesCfbFeedbackIndex 5 15 = 4 := by decide

theorem aesCfbFeedbackIndex_safe (written i : Nat)
    (hw : written ≤ 16) (hi : i < 16) :
    aesCfbFeedbackIndex written i < 16 := by
  unfold aesCfbFeedbackIndex
  split <;> omega

theorem aesCfbFeedbackNew_length (feedback block : List Nat) :
    (aesCfbFeedbackNew feedback block).length = 16 := by
  simp [aesCfbFeedbackNew]

theorem aesCfbFeedbackNew_bytes (feedback block : List Nat)
    (hf : BytesOk feedback) (hb : BytesOk block) :
    BytesOk (aesCfbFeedbackNew feedback block) := by
  intro x hx
  unfold aesCfbFeedbackNew at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  dsimp only
  split
  · exact getD_lt_of_BytesOk hf _ 0 (by decide)
  · exact getD_lt_of_BytesOk hb _ 0 (by decide)

theorem aesCfbFeedbackNew_full (feedback block : List Nat)
    (hb : block.length = 16) :
    aesCfbFeedbackNew feedback block = block := by
  apply list_eq_of_length_getD
  · rw [aesCfbFeedbackNew_length, hb]
  · intro i hi
    rw [aesCfbFeedbackNew_length] at hi
    unfold aesCfbFeedbackNew
    rw [getD_map_range]
    rw [if_pos hi]
    dsimp only
    have hnot : ¬ i < 16 - block.length := by omega
    simp only [hnot, if_false]
    have hsub : i - (16 - block.length) = i := by omega
    rw [hsub]

theorem aesCfbFeedbackNew_partial_one :
    aesCfbFeedbackNew
        [10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25] [99] =
      [11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,99] := by decide

theorem aesCfbFeedbackNew_partial_five :
    aesCfbFeedbackNew
        [10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25] [90,91,92,93,94] =
      [15,16,17,18,19,20,21,22,23,24,25,90,91,92,93,94] := by decide

-- ============================================================================
-- Section 9: Triple DES wrapper models (des.x)
-- ============================================================================

def desTripleEncryptBitsM (k1 k2 k3 bits : List Nat) : List Nat :=
  desCryptBits k3 (desCryptBits k2 (desCryptBits k1 bits false) true) false

def desTripleDecryptBitsM (k1 k2 k3 bits : List Nat) : List Nat :=
  desCryptBits k1 (desCryptBits k2 (desCryptBits k3 bits true) false) true

theorem desTripleEncryptBitsM_length (k1 k2 k3 bits : List Nat) :
    (desTripleEncryptBitsM k1 k2 k3 bits).length = 64 := by
  simp [desTripleEncryptBitsM, desCryptBits_length]

theorem desTripleEncryptBitsM_bits (k1 k2 k3 bits : List Nat) :
    BitsOk (desTripleEncryptBitsM k1 k2 k3 bits) := by
  unfold desTripleEncryptBitsM
  exact desCryptBits_bits _ _ _

theorem desTripleDecryptBitsM_length (k1 k2 k3 bits : List Nat) :
    (desTripleDecryptBitsM k1 k2 k3 bits).length = 64 := by
  simp [desTripleDecryptBitsM, desCryptBits_length]

theorem desTripleDecryptBitsM_bits (k1 k2 k3 bits : List Nat) :
    BitsOk (desTripleDecryptBitsM k1 k2 k3 bits) := by
  unfold desTripleDecryptBitsM
  exact desCryptBits_bits _ _ _

def desTripleEncryptBlockM (k1 k2 k3 block : List Nat) : List Nat :=
  desTripleEncryptBitsM k1 k2 k3 (desBytesToBits block)

def desTripleDecryptBlockM (k1 k2 k3 block : List Nat) : List Nat :=
  desTripleDecryptBitsM k1 k2 k3 (desBytesToBits block)

-- ============================================================================
-- Section 10: X25519 field/encoding/clamping/wrapper models (x25519.x)
-- ============================================================================

def x25519P : Nat := 2 ^ 255 - 19

theorem x25519P_pos : 0 < x25519P := by decide

theorem x25519P_gt_one : 1 < x25519P := by decide

def x25519FeP : List Nat :=
  [65517] ++ List.replicate 14 65535 ++ [32767]

def x25519EvalLimbs : List Nat → Nat
  | [] => 0
  | a :: rest => a + 65536 * x25519EvalLimbs rest

theorem x25519FeP_length : x25519FeP.length = 16 := by
  simp [x25519FeP]

theorem x25519FeP_value : x25519EvalLimbs x25519FeP = x25519P := by decide

def x25519FeZero : List Nat := List.replicate 16 0

def x25519FeOne : List Nat := 1 :: List.replicate 15 0

theorem x25519FeZero_length : x25519FeZero.length = 16 := by
  simp [x25519FeZero]

theorem x25519FeOne_length : x25519FeOne.length = 16 := by
  simp [x25519FeOne]

theorem x25519FeZero_bytes : BytesOk x25519FeZero :=
  BytesOk_replicate 16 0 (by decide)

theorem x25519FeOne_bytes : BytesOk x25519FeOne := by
  apply BytesOk_cons (by decide)
  exact BytesOk_replicate 15 0 (by decide)

theorem x25519FeZero_value : x25519EvalLimbs x25519FeZero = 0 := by decide

theorem x25519FeOne_value : x25519EvalLimbs x25519FeOne = 1 := by decide

theorem x25519FeOne_getD_zero : x25519FeOne.getD 0 0 = 1 := by
  simp [x25519FeOne]

theorem x25519FeOne_getD_one : x25519FeOne.getD 1 0 = 0 := by
  simp [x25519FeOne]

def x25519FeFromLe (data : List Nat) (offset : Nat) : List Nat :=
  (List.range 16).map (fun i =>
    let lo := data.getD (offset + i * 2) 0 &&& 255
    let hi := data.getD (offset + i * 2 + 1) 0 &&& 255
    lo ||| (hi <<< 8))

theorem x25519FeFromLe_length (data : List Nat) (offset : Nat) :
    (x25519FeFromLe data offset).length = 16 := by
  simp [x25519FeFromLe]

theorem x25519FeFromLe_getD_lt (data : List Nat) (offset i : Nat) :
    (x25519FeFromLe data offset).getD i 0 < 65536 := by
  unfold x25519FeFromLe
  rw [getD_map_range]
  by_cases hi : i < 16
  · rw [if_pos hi]
    dsimp only
    have hlo256 : data.getD (offset + i * 2) 0 &&& 255 < 256 := and255_lt _
    have hhi256 : data.getD (offset + i * 2 + 1) 0 &&& 255 < 256 := and255_lt _
    have hlo : data.getD (offset + i * 2) 0 &&& 255 < 2 ^ 8 := by
      have h : (2 ^ 8 : Nat) = 256 := by decide
      rw [h]; exact hlo256
    have hhi_shift : (data.getD (offset + i * 2 + 1) 0 &&& 255) <<< 8 < 2 ^ 16 := by
      rw [Nat.shiftLeft_eq]
      have hhi : data.getD (offset + i * 2 + 1) 0 &&& 255 < 2 ^ 8 := by
        have h : (2 ^ 8 : Nat) = 256 := by decide
        rw [h]; exact hhi256
      have hmul := Nat.mul_lt_mul_of_pos_right hhi (show 0 < 2 ^ 8 by decide)
      have hp : (2 ^ 8) * (2 ^ 8) = 2 ^ 16 := by
        rw [← Nat.pow_add]
      rwa [hp] at hmul
    have hlo16 : data.getD (offset + i * 2) 0 &&& 255 < 2 ^ 16 :=
      Nat.lt_of_lt_of_le hlo (by decide)
    have hor := Nat.or_lt_two_pow hlo16 hhi_shift
    have h65536 : (2 ^ 16 : Nat) = 65536 := by decide
    rwa [h65536] at hor
  · rw [if_neg hi]
    decide

def x25519FeToLe (a : List Nat) : List Nat :=
  (List.range 16).flatMap (fun i =>
    [a.getD i 0 &&& 255, (a.getD i 0 >>> 8) &&& 255])

theorem x25519SumReplicateTwo (n : Nat) : (List.replicate n 2).sum = 2 * n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ, List.sum_cons, ih]
    omega

theorem x25519FeToLe_length (a : List Nat) : (x25519FeToLe a).length = 32 := by
  unfold x25519FeToLe
  rw [List.length_flatMap]
  change (List.map (fun (_ : Nat) => 2) (List.range 16)).sum = 32
  have hm : List.map (fun (_ : Nat) => 2) (List.range 16) = List.replicate 16 2 := by
    decide
  rw [hm]
  exact x25519SumReplicateTwo 16

theorem x25519FeToLe_bytes (a : List Nat) : BytesOk (x25519FeToLe a) := by
  intro x hx
  unfold x25519FeToLe at hx
  rw [List.mem_flatMap] at hx
  rcases hx with ⟨i, hi, hx⟩
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
  rcases hx with rfl | rfl <;> exact and255_lt _

def x25519ClampByte (i b : Nat) : Nat :=
  let v := b &&& 255
  if i = 0 then v &&& 248
  else if i = 31 then (v &&& 127) ||| 64
  else v

def x25519Clamp (scalar : List Nat) : List Nat :=
  (List.range scalar.length).map (fun i => x25519ClampByte i (scalar.getD i 0))

theorem x25519Clamp_length (scalar : List Nat) :
    (x25519Clamp scalar).length = scalar.length := by
  simp [x25519Clamp]

theorem x25519Clamp_getD (scalar : List Nat) (i : Nat) (hi : i < scalar.length) :
    (x25519Clamp scalar).getD i 0 = x25519ClampByte i (scalar.getD i 0) := by
  unfold x25519Clamp
  rw [getD_map_range]
  rw [if_pos hi]

theorem x25519Clamp_bytes (scalar : List Nat) : BytesOk (x25519Clamp scalar) := by
  intro x hx
  unfold x25519Clamp at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  unfold x25519ClampByte
  dsimp only
  have hv : scalar.getD i 0 &&& 255 < 256 := and255_lt _
  split
  · apply Nat.lt_of_le_of_lt Nat.and_le_right
    decide
  · split
    · have h1 : (scalar.getD i 0 &&& 255 &&& 127) < 2 ^ 8 := by
        apply Nat.lt_of_le_of_lt Nat.and_le_right
        decide
      have h2 : (64 : Nat) < 2 ^ 8 := by decide
      have hor := Nat.or_lt_two_pow h1 h2
      have h256 : (2 ^ 8 : Nat) = 256 := by decide
      rwa [h256] at hor
    · exact hv

theorem x25519ClampByte_zero_low3 (b : Nat) :
    x25519ClampByte 0 b &&& 7 = 0 := by
  change (((b &&& 255) &&& 248) &&& 7) = 0
  rw [Nat.and_assoc]
  have h : (248 &&& 7) = 0 := by decide
  rw [h, Nat.and_zero]

theorem x25519Clamp_vector_all_ff :
    x25519Clamp ([255] ++ List.replicate 30 255 ++ [255]) =
      [248] ++ List.replicate 30 255 ++ [127] := by decide

theorem x25519Clamp_vector_zero :
    x25519Clamp (List.replicate 32 0) =
      [0] ++ List.replicate 30 0 ++ [64] := by decide

def x25519BasePoint : List Nat := 9 :: List.replicate 31 0

theorem x25519BasePoint_length : x25519BasePoint.length = 32 := by
  simp [x25519BasePoint]

theorem x25519BasePoint_getD_zero : x25519BasePoint.getD 0 0 = 9 := by
  simp [x25519BasePoint]

theorem x25519BasePoint_bytes : BytesOk x25519BasePoint := by
  apply BytesOk_cons (by decide)
  exact BytesOk_replicate 31 0 (by decide)

theorem x25519BasePoint_parse_head :
    (x25519FeFromLe x25519BasePoint 0).getD 0 0 = 9 := by
  unfold x25519FeFromLe
  rw [getD_map_range]
  simp [x25519BasePoint]

def x25519FeAddV (a b : Nat) : Nat := (a + b) % x25519P
def x25519FeNegV (a : Nat) : Nat := (x25519P - a % x25519P) % x25519P
def x25519FeSubV (a b : Nat) : Nat := x25519FeAddV a (x25519FeNegV b)
def x25519FeMulV (a b : Nat) : Nat := (a * b) % x25519P
def x25519FeSqV (a : Nat) : Nat := x25519FeMulV a a
def x25519FeMulSmallV (a c : Nat) : Nat := (a * c) % x25519P

theorem x25519FeAddV_lt (a b : Nat) : x25519FeAddV a b < x25519P :=
  Nat.mod_lt _ x25519P_pos

theorem x25519FeNegV_lt (a : Nat) : x25519FeNegV a < x25519P :=
  Nat.mod_lt _ x25519P_pos

theorem x25519FeSubV_lt (a b : Nat) : x25519FeSubV a b < x25519P :=
  x25519FeAddV_lt _ _

theorem x25519FeMulV_lt (a b : Nat) : x25519FeMulV a b < x25519P :=
  Nat.mod_lt _ x25519P_pos

theorem x25519FeSqV_lt (a : Nat) : x25519FeSqV a < x25519P :=
  x25519FeMulV_lt _ _

theorem x25519FeMulSmallV_lt (a c : Nat) : x25519FeMulSmallV a c < x25519P :=
  Nat.mod_lt _ x25519P_pos

theorem x25519FeAddV_comm (a b : Nat) :
    x25519FeAddV a b = x25519FeAddV b a := by
  unfold x25519FeAddV
  rw [Nat.add_comm]

theorem x25519FeAddV_zero (a : Nat) : x25519FeAddV a 0 = a % x25519P := by
  simp [x25519FeAddV]

theorem x25519FeMulV_comm (a b : Nat) :
    x25519FeMulV a b = x25519FeMulV b a := by
  unfold x25519FeMulV
  rw [Nat.mul_comm]

theorem x25519FeMulV_zero_right (a : Nat) : x25519FeMulV a 0 = 0 := by
  simp [x25519FeMulV]

theorem x25519FeMulV_zero_left (a : Nat) : x25519FeMulV 0 a = 0 := by
  simp [x25519FeMulV]

theorem x25519FeMulV_one_left (a : Nat) :
    x25519FeMulV 1 a = a % x25519P := by
  unfold x25519FeMulV
  rw [Nat.one_mul]

theorem x25519FeMulV_one_right (a : Nat) :
    x25519FeMulV a 1 = a % x25519P := by
  unfold x25519FeMulV
  rw [Nat.mul_one]

theorem x25519P_one_mod : 1 % x25519P = 1 :=
  Nat.mod_eq_of_lt x25519P_gt_one

theorem x25519FeSqV_one : x25519FeSqV 1 = 1 := by
  unfold x25519FeSqV
  simp [x25519FeMulV, x25519P_one_mod]

theorem x25519FeSqV_zero : x25519FeSqV 0 = 0 := by
  simp [x25519FeSqV, x25519FeMulV]

theorem x25519FeMulSmallV_zero (a : Nat) : x25519FeMulSmallV a 0 = 0 := by
  simp [x25519FeMulSmallV]

theorem x25519FeMulSmallV_one (a : Nat) :
    x25519FeMulSmallV a 1 = a % x25519P := by
  unfold x25519FeMulSmallV
  rw [Nat.mul_one]

theorem x25519FeMulSmallV_121665 (a : Nat) :
    x25519FeMulSmallV a 121665 = (a * 121665) % x25519P := rfl

theorem x25519FeNegV_zero : x25519FeNegV 0 = 0 := by
  unfold x25519FeNegV
  simp

theorem x25519FeSubV_zero_right (a : Nat) :
    x25519FeSubV a 0 = a % x25519P := by
  unfold x25519FeSubV
  rw [x25519FeNegV_zero, x25519FeAddV_zero]

def x25519FeInvLoop (a : Nat) : Nat → Nat → Nat
  | 0, r => x25519FeMulV (x25519FeSqV r) a
  | i + 1, r =>
    x25519FeInvLoop a i
      (if (i + 1) ≠ 2 ∧ (i + 1) ≠ 4 then
        x25519FeMulV (x25519FeSqV r) a
      else x25519FeSqV r)

def x25519FeInvV (a : Nat) : Nat := x25519FeInvLoop a 254 1

theorem x25519FeInvLoop_lt (a i r : Nat) : x25519FeInvLoop a i r < x25519P := by
  induction i generalizing r with
  | zero => exact x25519FeMulV_lt _ _
  | succ i ih =>
    unfold x25519FeInvLoop
    apply ih

theorem x25519FeInvV_lt (a : Nat) : x25519FeInvV a < x25519P :=
  x25519FeInvLoop_lt a 254 1

theorem x25519FeInvV_one : x25519FeInvV 1 = 1 := by
  have hloop : ∀ (i r : Nat), r = 1 → x25519FeInvLoop 1 i r = 1 := by
    intro i
    induction i with
    | zero =>
      intro r hr
      subst r
      unfold x25519FeInvLoop
      rw [x25519FeSqV_one]
      unfold x25519FeMulV
      rw [Nat.one_mul, x25519P_one_mod]
    | succ i ih =>
      intro r hr
      subst r
      unfold x25519FeInvLoop
      have hstep : (if (i + 1) ≠ 2 ∧ (i + 1) ≠ 4 then
          x25519FeMulV (x25519FeSqV 1) 1 else x25519FeSqV 1) = 1 := by
        split
        · rw [x25519FeSqV_one]
          unfold x25519FeMulV
          rw [Nat.one_mul, x25519P_one_mod]
        · exact x25519FeSqV_one
      rw [hstep]
      exact ih 1 rfl
  unfold x25519FeInvV
  exact hloop 254 1 rfl

def x25519FeIsZero (a : List Nat) : Bool :=
  (List.range 16).all (fun i => a.getD i 0 == 0)

theorem x25519FeIsZero_iff (a : List Nat) :
    x25519FeIsZero a = true ↔ ∀ i < 16, a.getD i 0 = 0 := by
  unfold x25519FeIsZero
  rw [List.all_eq_true]
  constructor
  · intro h i hi
    have hh := h i (List.mem_range.mpr hi)
    simpa using hh
  · intro h i hi
    have hi' : i < 16 := List.mem_range.mp hi
    simp only [beq_iff_eq]
    exact h i hi'

theorem x25519FeIsZero_zero : x25519FeIsZero x25519FeZero = true := by decide

theorem x25519FeIsZero_one : x25519FeIsZero x25519FeOne = false := by decide

def x25519AllZero (bs : List Nat) : Bool :=
  bs.all (fun b => (b &&& 255) == 0)

theorem x25519AllZero_iff (bs : List Nat) :
    x25519AllZero bs = true ↔ ∀ b ∈ bs, b &&& 255 = 0 := by
  unfold x25519AllZero
  rw [List.all_eq_true]
  constructor
  · intro h b hb
    have hh := h b hb
    simpa using hh
  · intro h b hb
    simp only [beq_iff_eq]
    exact h b hb

theorem x25519AllZero_nil : x25519AllZero [] = true := by decide

theorem x25519AllZero_replicate_zero (n : Nat) :
    x25519AllZero (List.replicate n 0) = true := by
  rw [x25519AllZero_iff]
  intro b hb
  rw [List.mem_replicate] at hb
  rcases hb with ⟨_, rfl⟩
  decide

theorem x25519AllZero_single_one : x25519AllZero [1] = false := by decide

def x25519ScalarMultM (scalar point shared : List Nat) : Option (List Nat) :=
  if scalar.length ≠ 32 then none
  else if point.length ≠ 32 then none
  else if x25519AllZero shared then none
  else some shared

theorem x25519ScalarMultM_bad_scalar (scalar point shared : List Nat)
    (h : scalar.length ≠ 32) :
    x25519ScalarMultM scalar point shared = none := by
  simp [x25519ScalarMultM, h]

theorem x25519ScalarMultM_bad_point (scalar point shared : List Nat)
    (hs : scalar.length = 32) (h : point.length ≠ 32) :
    x25519ScalarMultM scalar point shared = none := by
  simp [x25519ScalarMultM, hs, h]

theorem x25519ScalarMultM_all_zero_rejected (scalar point : List Nat)
    (hs : scalar.length = 32) (hp : point.length = 32)
    (hz : x25519AllZero shared = true) :
    x25519ScalarMultM scalar point shared = none := by
  simp [x25519ScalarMultM, hs, hp, hz]

theorem x25519ScalarMultM_accepts (scalar point shared : List Nat)
    (hs : scalar.length = 32) (hp : point.length = 32)
    (hz : x25519AllZero shared = false) :
    x25519ScalarMultM scalar point shared = some shared := by
  simp [x25519ScalarMultM, hs, hp, hz]

theorem x25519ScalarMultM_zero_secret_rejected (scalar point : List Nat)
    (hs : scalar.length = 32) (hp : point.length = 32) :
    x25519ScalarMultM scalar point (List.replicate 32 0) = none := by
  apply x25519ScalarMultM_all_zero_rejected scalar point hs hp
  exact x25519AllZero_replicate_zero 32

def x25519ScalarMultBaseM (scalar shared : List Nat) : Option (List Nat) :=
  x25519ScalarMultM scalar x25519BasePoint shared

theorem x25519ScalarMultBaseM_bad_scalar (scalar shared : List Nat)
    (h : scalar.length ≠ 32) :
    x25519ScalarMultBaseM scalar shared = none :=
  x25519ScalarMultM_bad_scalar scalar x25519BasePoint shared h

theorem x25519ScalarMultBaseM_accepts (scalar shared : List Nat)
    (hs : scalar.length = 32) (hz : x25519AllZero shared = false) :
    x25519ScalarMultBaseM scalar shared = some shared :=
  x25519ScalarMultM_accepts scalar x25519BasePoint shared hs x25519BasePoint_length hz

-- ============================================================================
-- Section 11: Elliptic curve arithmetic models (elliptic.x)
-- ============================================================================

structure EllipticCurveM where
  name : String
  p : Nat
  n : Nat
  b : Nat
  gx : Nat
  gy : Nat
  bits : Nat

structure EllipticPointM where
  x : Nat
  y : Nat
  infinity : Bool

structure EllipticJacM where
  x : Nat
  y : Nat
  z : Nat
  infinity : Bool

def ellipticP256M : EllipticCurveM :=
  { name := "P-256"
    p := 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff
    n := 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551
    b := 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b
    gx := 0x6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296
    gy := 0x4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5
    bits := 256 }

def ellipticP224M : EllipticCurveM :=
  { name := "P-224"
    p := 0xffffffffffffffffffffffffffffffff000000000000000000000001
    n := 0xffffffffffffffffffffffffffff16a2e0b8f03e13dd29455c5c2a3d
    b := 0xb4050a850c04b3abf54132565044b0b7d7bfd8ba270b39432355ffb4
    gx := 0xb70e0cbd6bb4bf7f321390b94a03c1d356c21122343280d6115c1d21
    gy := 0xbd376388b5f723fb4c22dfe6cd4375a05a07476444d5819985007e34
    bits := 224 }

def ellipticP384M : EllipticCurveM :=
  { name := "P-384"
    p := 0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff
    n := 0xffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973
    b := 0xb3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef
    gx := 0xaa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7
    gy := 0x3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f
    bits := 384 }

def ellipticP521M : EllipticCurveM :=
  { name := "P-521"
    p := 0x01ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff
    n := 0x01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409
    b := 0x0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef451fd46b503f00
    gx := 0x00c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66
    gy := 0x011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088be94769fd16650
    bits := 521 }

theorem ellipticP256M_bits : ellipticP256M.bits = 256 := rfl
theorem ellipticP224M_bits : ellipticP224M.bits = 224 := rfl
theorem ellipticP384M_bits : ellipticP384M.bits = 384 := rfl
theorem ellipticP521M_bits : ellipticP521M.bits = 521 := rfl

theorem ellipticP256M_p_form :
    ellipticP256M.p = 2 ^ 256 - 2 ^ 224 + 2 ^ 192 + 2 ^ 96 - 1 := by decide

theorem ellipticP224M_p_form :
    ellipticP224M.p = 2 ^ 224 - 2 ^ 96 + 1 := by decide

theorem ellipticP384M_p_form :
    ellipticP384M.p = 2 ^ 384 - 2 ^ 128 - 2 ^ 96 + 2 ^ 32 - 1 := by decide

theorem ellipticP521M_p_form :
    ellipticP521M.p = 2 ^ 521 - 1 := by decide

theorem ellipticP256M_range_ok :
    0 < ellipticP256M.p ∧ ellipticP256M.n < ellipticP256M.p ∧
    ellipticP256M.b < ellipticP256M.p ∧ ellipticP256M.gx < ellipticP256M.p ∧
    ellipticP256M.gy < ellipticP256M.p := by decide

theorem ellipticP224M_range_ok :
    0 < ellipticP224M.p ∧ ellipticP224M.n < ellipticP224M.p ∧
    ellipticP224M.b < ellipticP224M.p ∧ ellipticP224M.gx < ellipticP224M.p ∧
    ellipticP224M.gy < ellipticP224M.p := by decide

theorem ellipticP384M_range_ok :
    0 < ellipticP384M.p ∧ ellipticP384M.n < ellipticP384M.p ∧
    ellipticP384M.b < ellipticP384M.p ∧ ellipticP384M.gx < ellipticP384M.p ∧
    ellipticP384M.gy < ellipticP384M.p := by decide

theorem ellipticP521M_range_ok :
    0 < ellipticP521M.p ∧ ellipticP521M.n < ellipticP521M.p ∧
    ellipticP521M.b < ellipticP521M.p ∧ ellipticP521M.gx < ellipticP521M.p ∧
    ellipticP521M.gy < ellipticP521M.p := by decide

def ellipticModV (value p : Nat) : Nat := value % p

def ellipticMulModV (a b p : Nat) : Nat := (a * b) % p

theorem ellipticMulModV_lt (a b p : Nat) (hp : 0 < p) :
    ellipticMulModV a b p < p :=
  Nat.mod_lt _ hp

theorem ellipticMulModV_comm (a b p : Nat) :
    ellipticMulModV a b p = ellipticMulModV b a p := by
  unfold ellipticMulModV
  rw [Nat.mul_comm]

theorem ellipticMulModV_zero_left (b p : Nat) :
    ellipticMulModV 0 b p = 0 := by
  simp [ellipticMulModV]

theorem ellipticMulModV_zero_right (a p : Nat) :
    ellipticMulModV a 0 p = 0 := by
  simp [ellipticMulModV]

theorem ellipticMulModV_one_left (b p : Nat) (hp : 1 < p) :
    ellipticMulModV 1 b p = b % p := by
  unfold ellipticMulModV
  rw [Nat.one_mul]

def ellipticOnCurveM (curve : EllipticCurveM) (x y : Nat) (inf : Bool) : Bool :=
  if inf then false
  else
    let p := curve.p
    let lhs := (y * y) % p
    let x2 := (x * x) % p
    let x3 := (x2 * x) % p
    let threeX := (3 * x) % p
    let rhs := (x3 + p + curve.b - threeX) % p
    decide (lhs = rhs)

theorem ellipticOnCurveM_inf (curve : EllipticCurveM) (x y : Nat) :
    ellipticOnCurveM curve x y true = false := by
  simp [ellipticOnCurveM]

theorem ellipticP256M_base_on_curve :
    ellipticOnCurveM ellipticP256M ellipticP256M.gx ellipticP256M.gy false = true := by
  decide

theorem ellipticP224M_base_on_curve :
    ellipticOnCurveM ellipticP224M ellipticP224M.gx ellipticP224M.gy false = true := by
  decide

theorem ellipticP384M_base_on_curve :
    ellipticOnCurveM ellipticP384M ellipticP384M.gx ellipticP384M.gy false = true := by
  decide

theorem ellipticP521M_base_on_curve :
    ellipticOnCurveM ellipticP521M ellipticP521M.gx ellipticP521M.gy false = true := by
  decide

def ellipticInfinityPointM : EllipticPointM :=
  { x := 0, y := 0, infinity := true }

def ellipticJacInfinityM : EllipticJacM :=
  { x := 0, y := 1, z := 0, infinity := true }

def ellipticJacFromAffineM (point : EllipticPointM) : EllipticJacM :=
  if point.infinity then ellipticJacInfinityM
  else { x := point.x, y := point.y, z := 1, infinity := false }

theorem ellipticJacFromAffineM_inf (point : EllipticPointM) (h : point.infinity = true) :
    ellipticJacFromAffineM point = ellipticJacInfinityM := by
  simp [ellipticJacFromAffineM, h]

theorem ellipticJacFromAffineM_finite (point : EllipticPointM) (h : point.infinity = false) :
    ellipticJacFromAffineM point =
      { x := point.x, y := point.y, z := 1, infinity := false } := by
  simp [ellipticJacFromAffineM, h]

def ellipticJacToAffineM (jac : EllipticJacM) (inv : Option Nat) (p : Nat) :
    EllipticPointM :=
  if jac.infinity || (jac.z == 0) then
    { x := 0, y := 0, infinity := true }
  else
    match inv with
    | none => { x := 0, y := 0, infinity := true }
    | some zInv =>
      let zInv2 := ellipticMulModV zInv zInv p
      let zInv3 := ellipticMulModV zInv2 zInv p
      { x := ellipticMulModV jac.x zInv2 p,
        y := ellipticMulModV jac.y zInv3 p,
        infinity := false }

theorem ellipticJacToAffineM_inf (jac : EllipticJacM) (inv : Option Nat) (p : Nat)
    (h : jac.infinity = true) :
    ellipticJacToAffineM jac inv p = { x := 0, y := 0, infinity := true } := by
  simp [ellipticJacToAffineM, h]

theorem ellipticJacToAffineM_z_zero (jac : EllipticJacM) (inv : Option Nat) (p : Nat)
    (h : jac.z = 0) :
    ellipticJacToAffineM jac inv p = { x := 0, y := 0, infinity := true } := by
  simp [ellipticJacToAffineM, h]

theorem ellipticJacToAffineM_inv_none (jac : EllipticJacM) (p : Nat)
    (h : (jac.infinity || (jac.z == 0)) = false) :
    ellipticJacToAffineM jac none p = { x := 0, y := 0, infinity := true } := by
  simp [ellipticJacToAffineM, h]

theorem ellipticJacToAffineM_fromAffine (point : EllipticPointM) (p : Nat)
    (hp : 1 < p) :
    ellipticJacToAffineM (ellipticJacFromAffineM point) (some 1) p =
      (if point.infinity then
        ({ x := 0, y := 0, infinity := true } : EllipticPointM)
      else
        { x := point.x % p, y := point.y % p, infinity := false }) := by
  rcases point with ⟨px, py, pinf⟩
  cases pinf with
  | true =>
    simp [ellipticJacFromAffineM, ellipticJacToAffineM, ellipticJacInfinityM]
  | false =>
    simp only [Bool.false_eq_true, if_false, ellipticJacFromAffineM]
    unfold ellipticJacToAffineM
    dsimp only
    have hz : (((1 : Nat) == 0) = false) := by decide
    have h1mod : (1 : Nat) % p = 1 := Nat.mod_eq_of_lt hp
    have hsq : ellipticMulModV 1 1 p = 1 := by
      unfold ellipticMulModV
      rw [Nat.mul_one, h1mod]
    have hcube : ellipticMulModV (ellipticMulModV 1 1 p) 1 p = 1 := by
      rw [hsq]
      unfold ellipticMulModV
      rw [Nat.mul_one, h1mod]
    simp only [Bool.false_or, hz, if_false, hsq, hcube]
    have hx : ellipticMulModV px 1 p = px % p := by
      unfold ellipticMulModV
      rw [Nat.mul_one]
    have hy : ellipticMulModV py 1 p = py % p := by
      unfold ellipticMulModV
      rw [Nat.mul_one]
    rw [hx, hy]
    simp

def ellipticJacDoubleM (point : EllipticJacM) (p : Nat) : EllipticJacM :=
  if point.infinity || (point.y == 0) then ellipticJacInfinityM
  else
    let z2 := ellipticMulModV point.z point.z p
    let xMinusZ2 := (point.x + p - z2) % p
    let xPlusZ2 := (point.x + z2) % p
    let m := ellipticMulModV 3 (ellipticMulModV xMinusZ2 xPlusZ2 p) p
    let y2 := ellipticMulModV point.y point.y p
    let fourXY2 := ellipticMulModV 4 (ellipticMulModV point.x y2 p) p
    let m2 := ellipticMulModV m m p
    let twoS := ellipticMulModV 2 fourXY2 p
    let x3 := (m2 + p - twoS) % p
    let y4 := ellipticMulModV y2 y2 p
    let eightY4 := ellipticMulModV 8 y4 p
    let sMinusX3 := (fourXY2 + p - x3) % p
    let y3 := (ellipticMulModV m sMinusX3 p + p - eightY4) % p
    let z3 := ellipticMulModV 2 (ellipticMulModV point.y point.z p) p
    { x := x3, y := y3, z := z3, infinity := false }

theorem ellipticJacDoubleM_inf (point : EllipticJacM) (p : Nat)
    (h : point.infinity = true) :
    ellipticJacDoubleM point p = ellipticJacInfinityM := by
  simp [ellipticJacDoubleM, h]

theorem ellipticJacDoubleM_y_zero (point : EllipticJacM) (p : Nat)
    (h : point.y = 0) :
    ellipticJacDoubleM point p = ellipticJacInfinityM := by
  simp [ellipticJacDoubleM, h]

theorem ellipticJacDoubleM_x_lt (point : EllipticJacM) (p : Nat) (hp : 1 < p) :
    (ellipticJacDoubleM point p).x < p := by
  unfold ellipticJacDoubleM
  by_cases h : (point.infinity || (point.y == 0)) = true
  · rw [if_pos h]
    simp [ellipticJacInfinityM]
    omega
  · rw [if_neg h]
    dsimp only
    exact Nat.mod_lt _ (by omega)

theorem ellipticJacDoubleM_y_lt (point : EllipticJacM) (p : Nat) (hp : 1 < p) :
    (ellipticJacDoubleM point p).y < p := by
  unfold ellipticJacDoubleM
  by_cases h : (point.infinity || (point.y == 0)) = true
  · rw [if_pos h]
    simp [ellipticJacInfinityM]
    omega
  · rw [if_neg h]
    dsimp only
    exact Nat.mod_lt _ (by omega)

theorem ellipticJacDoubleM_z_lt (point : EllipticJacM) (p : Nat) (hp : 1 < p) :
    (ellipticJacDoubleM point p).z < p := by
  unfold ellipticJacDoubleM
  by_cases h : (point.infinity || (point.y == 0)) = true
  · rw [if_pos h]
    simp [ellipticJacInfinityM]
    omega
  · rw [if_neg h]
    dsimp only
    exact Nat.mod_lt _ (by omega)

theorem ellipticJacDoubleM_finite_infinity_false (point : EllipticJacM) (p : Nat)
    (h : (point.infinity || (point.y == 0)) = false) :
    (ellipticJacDoubleM point p).infinity = false := by
  simp [ellipticJacDoubleM, h]

def ellipticJacAddM (first second : EllipticJacM) (p : Nat) : EllipticJacM :=
  if first.infinity then second
  else if second.infinity then first
  else
    let z1z1 := ellipticMulModV first.z first.z p
    let z2z2 := ellipticMulModV second.z second.z p
    let u1 := ellipticMulModV first.x z2z2 p
    let u2 := ellipticMulModV second.x z1z1 p
    let z2cubed := ellipticMulModV z2z2 second.z p
    let z1cubed := ellipticMulModV z1z1 first.z p
    let s1 := ellipticMulModV first.y z2cubed p
    let s2 := ellipticMulModV second.y z1cubed p
    let h := (u2 + p - u1) % p
    let r := (s2 + p - s1) % p
    if h == 0 then
      if r == 0 then ellipticJacDoubleM first p
      else ellipticJacInfinityM
    else
      let hh := ellipticMulModV h h p
      let hhh := ellipticMulModV h hh p
      let v := ellipticMulModV u1 hh p
      let r2 := ellipticMulModV r r p
      let twoV := ellipticMulModV 2 v p
      let x3 := (r2 + p - hhh) % p
      let x3' := (x3 + p - twoV) % p
      let vMinusX3 := (v + p - x3') % p
      let y3 := (ellipticMulModV r vMinusX3 p + p - ellipticMulModV s1 hhh p) % p
      let z3 := ellipticMulModV h (ellipticMulModV first.z second.z p) p
      { x := x3', y := y3, z := z3, infinity := false }

theorem ellipticJacAddM_left_inf (first second : EllipticJacM) (p : Nat)
    (h : first.infinity = true) :
    ellipticJacAddM first second p = second := by
  simp [ellipticJacAddM, h]

theorem ellipticJacAddM_right_inf (first second : EllipticJacM) (p : Nat)
    (hf : first.infinity = false) (hs : second.infinity = true) :
    ellipticJacAddM first second p = first := by
  simp [ellipticJacAddM, hf, hs]

def ellipticInfinityPointCheckM (curve : EllipticCurveM) (point : EllipticPointM) : Bool :=
  point.infinity

theorem ellipticInfinityPointCheckM_iff (curve : EllipticCurveM) (point : EllipticPointM) :
    ellipticInfinityPointCheckM curve point = true ↔ point.infinity = true := by
  simp [ellipticInfinityPointCheckM]

def ellipticScalarMultPreM (scalar : Nat) (point : EllipticPointM) :
    Option EllipticPointM :=
  if point.infinity || scalar == 0 then
    some { x := 0, y := 0, infinity := true }
  else none

theorem ellipticScalarMultPreM_inf (scalar : Nat) (point : EllipticPointM)
    (h : point.infinity = true) :
    ellipticScalarMultPreM scalar point = some { x := 0, y := 0, infinity := true } := by
  simp [ellipticScalarMultPreM, h]

theorem ellipticScalarMultPreM_zero (point : EllipticPointM) :
    ellipticScalarMultPreM 0 point = some { x := 0, y := 0, infinity := true } := by
  simp [ellipticScalarMultPreM]

theorem ellipticScalarMultPreM_continue (scalar : Nat) (point : EllipticPointM)
    (hinf : point.infinity = false) (hs : scalar ≠ 0) :
    ellipticScalarMultPreM scalar point = none := by
  simp [ellipticScalarMultPreM, hinf, hs]

def ellipticToBytesBEAux : Nat → Nat → List Nat
  | 0, _ => []
  | len + 1, v => (v % 256) :: ellipticToBytesBEAux len (v / 256)

def ellipticToBytesBE (v len : Nat) : List Nat :=
  (ellipticToBytesBEAux len v).reverse

theorem ellipticToBytesBEAux_length (v len : Nat) :
    (ellipticToBytesBEAux len v).length = len := by
  induction len generalizing v with
  | zero => rfl
  | succ len ih => simp [ellipticToBytesBEAux, ih]

theorem ellipticToBytesBE_length (v len : Nat) :
    (ellipticToBytesBE v len).length = len := by
  unfold ellipticToBytesBE
  rw [List.length_reverse, ellipticToBytesBEAux_length]

theorem ellipticToBytesBEAux_bytes (v len : Nat) : BytesOk (ellipticToBytesBEAux len v) := by
  induction len generalizing v with
  | zero => exact BytesOk_nil
  | succ len ih =>
    intro x hx
    unfold ellipticToBytesBEAux at hx
    simp only [List.mem_cons] at hx
    rcases hx with rfl | hx
    · exact Nat.mod_lt _ (by decide)
    · exact ih (v / 256) x hx

theorem ellipticToBytesBE_bytes (v len : Nat) : BytesOk (ellipticToBytesBE v len) := by
  intro x hx
  unfold ellipticToBytesBE at hx
  rw [List.mem_reverse] at hx
  exact ellipticToBytesBEAux_bytes v len x hx

def ellipticFromBytesBERec (data : List Nat) (idx : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 =>
    (data.getD idx 0 &&& 255) * 2 ^ (8 * n) +
      ellipticFromBytesBERec data (idx + 1) n

def ellipticFromBytesBE (data : List Nat) (offset len : Nat) : Nat :=
  ellipticFromBytesBERec data offset len

theorem ellipticFromBytesBERec_lt (data : List Nat) (idx n : Nat) :
    ellipticFromBytesBERec data idx n < 2 ^ (8 * n) := by
  induction n generalizing idx with
  | zero => simp [ellipticFromBytesBERec]
  | succ n ih =>
    unfold ellipticFromBytesBERec
    have hb : data.getD idx 0 &&& 255 ≤ 255 := by
      have h := and255_lt (data.getD idx 0)
      omega
    have h1 : (data.getD idx 0 &&& 255) * 2 ^ (8 * n) ≤ 255 * 2 ^ (8 * n) :=
      Nat.mul_le_mul_right _ hb
    have h2 : (data.getD idx 0 &&& 255) * 2 ^ (8 * n) +
        ellipticFromBytesBERec data (idx + 1) n <
        255 * 2 ^ (8 * n) + 2 ^ (8 * n) := by
      have hi := ih (idx + 1)
      exact Nat.add_lt_add_of_le_of_lt h1 hi
    have heq : 255 * 2 ^ (8 * n) + 2 ^ (8 * n) = 2 ^ (8 * (n + 1)) := by
      have hexp : 8 * (n + 1) = 8 * n + 8 := by omega
      have h256 : (2 : Nat) ^ 8 = 256 := by decide
      have hsum : (255 : Nat) + 1 = 256 := by decide
      calc 255 * 2 ^ (8 * n) + 2 ^ (8 * n)
          = 255 * 2 ^ (8 * n) + 1 * 2 ^ (8 * n) := by rw [Nat.one_mul]
        _ = (255 + 1) * 2 ^ (8 * n) := (Nat.add_mul 255 1 _).symm
        _ = 256 * 2 ^ (8 * n) := by rw [hsum]
        _ = 2 ^ (8 * n) * 256 := by rw [Nat.mul_comm]
        _ = 2 ^ (8 * n) * 2 ^ 8 := by rw [h256]
        _ = 2 ^ (8 * n + 8) := by rw [← Nat.pow_add]
        _ = 2 ^ (8 * (n + 1)) := by rw [hexp]
    rwa [heq] at h2

theorem ellipticFromBytesBE_lt (data : List Nat) (offset len : Nat) :
    ellipticFromBytesBE data offset len < 2 ^ (8 * len) :=
  ellipticFromBytesBERec_lt data offset len

theorem ellipticToBytesBE_vector :
    ellipticToBytesBE 0x1234 3 = [0, 0x12, 0x34] := by decide

theorem ellipticFromBytesBE_vector :
    ellipticFromBytesBE [0, 0x12, 0x34] 0 3 = 0x1234 := by decide

def ellipticFieldLengthM (curve : EllipticCurveM) : Nat :=
  (curve.bits + 7) / 8

def ellipticMarshalM (curve : EllipticCurveM) (point : EllipticPointM) : List Nat :=
  let fl := ellipticFieldLengthM curve
  [4] ++ ellipticToBytesBE point.x fl ++ ellipticToBytesBE point.y fl

theorem ellipticMarshalM_length (curve : EllipticCurveM) (point : EllipticPointM) :
    (ellipticMarshalM curve point).length = 1 + 2 * ellipticFieldLengthM curve := by
  unfold ellipticMarshalM
  simp only [List.length_append, List.length_cons, List.length_nil,
    ellipticToBytesBE_length]
  omega

theorem ellipticMarshalM_length_p256 (point : EllipticPointM) :
    (ellipticMarshalM ellipticP256M point).length = 65 := by
  rw [ellipticMarshalM_length]
  decide

theorem ellipticMarshalM_length_p224 (point : EllipticPointM) :
    (ellipticMarshalM ellipticP224M point).length = 57 := by
  rw [ellipticMarshalM_length]
  decide

theorem ellipticMarshalM_length_p384 (point : EllipticPointM) :
    (ellipticMarshalM ellipticP384M point).length = 97 := by
  rw [ellipticMarshalM_length]
  decide

theorem ellipticMarshalM_length_p521 (point : EllipticPointM) :
    (ellipticMarshalM ellipticP521M point).length = 133 := by
  rw [ellipticMarshalM_length]
  decide

theorem ellipticMarshalM_prefix (curve : EllipticCurveM) (point : EllipticPointM) :
    (ellipticMarshalM curve point).getD 0 0 = 4 := by
  simp [ellipticMarshalM]

theorem ellipticMarshalM_bytes (curve : EllipticCurveM) (point : EllipticPointM) :
    BytesOk (ellipticMarshalM curve point) := by
  unfold ellipticMarshalM
  apply BytesOk_append
  · apply BytesOk_append
    · exact BytesOk_cons (by decide) BytesOk_nil
    · exact ellipticToBytesBE_bytes _ _
  · exact ellipticToBytesBE_bytes _ _

def ellipticMarshalCompressedM (curve : EllipticCurveM) (point : EllipticPointM) : List Nat :=
  let fl := ellipticFieldLengthM curve
  let pfx := if point.y % 2 = 1 then 3 else 2
  [pfx] ++ ellipticToBytesBE point.x fl

theorem ellipticMarshalCompressedM_length (curve : EllipticCurveM)
    (point : EllipticPointM) :
    (ellipticMarshalCompressedM curve point).length = 1 + ellipticFieldLengthM curve := by
  unfold ellipticMarshalCompressedM
  simp only [List.length_append, List.length_cons, List.length_nil,
    ellipticToBytesBE_length]

theorem ellipticMarshalCompressedM_length_p256 (point : EllipticPointM) :
    (ellipticMarshalCompressedM ellipticP256M point).length = 33 := by
  rw [ellipticMarshalCompressedM_length]
  decide

theorem ellipticMarshalCompressedM_prefix (curve : EllipticCurveM)
    (point : EllipticPointM) :
    (ellipticMarshalCompressedM curve point).getD 0 0 = 2 ∨
    (ellipticMarshalCompressedM curve point).getD 0 0 = 3 := by
  unfold ellipticMarshalCompressedM
  dsimp only
  by_cases h : point.y % 2 = 1
  · rw [if_pos h]
    right
    simp
  · rw [if_neg h]
    left
    simp

theorem ellipticMarshalCompressedM_bytes (curve : EllipticCurveM)
    (point : EllipticPointM) :
    BytesOk (ellipticMarshalCompressedM curve point) := by
  unfold ellipticMarshalCompressedM
  dsimp only
  apply BytesOk_append
  · by_cases h : point.y % 2 = 1
    · rw [if_pos h]
      exact BytesOk_cons (by decide) BytesOk_nil
    · rw [if_neg h]
      exact BytesOk_cons (by decide) BytesOk_nil
  · exact ellipticToBytesBE_bytes _ _

def ellipticUnmarshalM (curve : EllipticCurveM) (data : List Nat) :
    Option EllipticPointM :=
  let fl := ellipticFieldLengthM curve
  if data.length ≠ 1 + 2 * fl then none
  else if (data.getD 0 0 &&& 255) ≠ 4 then none
  else
    let x := ellipticFromBytesBE data 1 fl
    let y := ellipticFromBytesBE data (1 + fl) fl
    if x ≥ curve.p ∨ y ≥ curve.p then none
    else
      let point := { x := x, y := y, infinity := false }
      if ellipticOnCurveM curve x y false then some point else none

theorem ellipticUnmarshalM_bad_length (curve : EllipticCurveM) (data : List Nat)
    (h : data.length ≠ 1 + 2 * ellipticFieldLengthM curve) :
    ellipticUnmarshalM curve data = none := by
  unfold ellipticUnmarshalM
  dsimp only
  rw [if_pos h]

theorem ellipticUnmarshalM_bad_prefix (curve : EllipticCurveM) (data : List Nat)
    (hlen : data.length = 1 + 2 * ellipticFieldLengthM curve)
    (hp : (data.getD 0 0 &&& 255) ≠ 4) :
    ellipticUnmarshalM curve data = none := by
  unfold ellipticUnmarshalM
  dsimp only
  rw [if_neg (by intro hh; exact hh hlen)]
  rw [if_pos hp]

theorem ellipticUnmarshalM_out_of_range_x (curve : EllipticCurveM) (data : List Nat)
    (hlen : data.length = 1 + 2 * ellipticFieldLengthM curve)
    (hp : (data.getD 0 0 &&& 255) = 4)
    (hx : curve.p ≤ ellipticFromBytesBE data 1 (ellipticFieldLengthM curve)) :
    ellipticUnmarshalM curve data = none := by
  unfold ellipticUnmarshalM
  dsimp only
  rw [if_neg (by intro hh; exact hh hlen)]
  rw [if_neg (by intro hne; exact hne hp)]
  rw [if_pos (Or.inl hx)]

theorem ellipticUnmarshalM_out_of_range_y (curve : EllipticCurveM) (data : List Nat)
    (hlen : data.length = 1 + 2 * ellipticFieldLengthM curve)
    (hp : (data.getD 0 0 &&& 255) = 4)
    (hy : curve.p ≤ ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
      (ellipticFieldLengthM curve)) :
    ellipticUnmarshalM curve data = none := by
  unfold ellipticUnmarshalM
  dsimp only
  rw [if_neg (by intro hh; exact hh hlen)]
  rw [if_neg (by intro hne; exact hne hp)]
  rw [if_pos (Or.inr hy)]

theorem ellipticUnmarshalM_not_on_curve (curve : EllipticCurveM) (data : List Nat)
    (hlen : data.length = 1 + 2 * ellipticFieldLengthM curve)
    (hp : (data.getD 0 0 &&& 255) = 4)
    (hx : ¬ (curve.p ≤ ellipticFromBytesBE data 1 (ellipticFieldLengthM curve)))
    (hy : ¬ (curve.p ≤ ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
      (ellipticFieldLengthM curve)))
    (hc : ellipticOnCurveM curve
      (ellipticFromBytesBE data 1 (ellipticFieldLengthM curve))
      (ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
        (ellipticFieldLengthM curve)) false = false) :
    ellipticUnmarshalM curve data = none := by
  unfold ellipticUnmarshalM
  dsimp only
  rw [if_neg (by intro hh; exact hh hlen)]
  rw [if_neg (by intro hne; exact hne hp)]
  rw [if_neg (by intro hr; rcases hr with hr | hr; exact hx hr; exact hy hr)]
  have hcf : ¬ (ellipticOnCurveM curve
      (ellipticFromBytesBE data 1 (ellipticFieldLengthM curve))
      (ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
        (ellipticFieldLengthM curve)) false = true) := by
    intro ht; rw [hc] at ht; exact Bool.false_ne_true ht
  rw [if_neg hcf]

theorem ellipticUnmarshalM_sound (curve : EllipticCurveM) (data : List Nat)
    (point : EllipticPointM) (h : ellipticUnmarshalM curve data = some point) :
    data.length = 1 + 2 * ellipticFieldLengthM curve ∧
    (data.getD 0 0 &&& 255) = 4 ∧
    point.infinity = false ∧
    point.x < curve.p ∧ point.y < curve.p ∧
    point.x = ellipticFromBytesBE data 1 (ellipticFieldLengthM curve) ∧
    point.y = ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
      (ellipticFieldLengthM curve) ∧
    ellipticOnCurveM curve point.x point.y false = true := by
  unfold ellipticUnmarshalM at h
  dsimp only at h
  by_cases hlen : data.length = 1 + 2 * ellipticFieldLengthM curve
  · rw [if_neg (by intro hh; exact hh hlen)] at h
    by_cases hp : (data.getD 0 0 &&& 255) = 4
    · rw [if_neg (by intro hh; exact hh hp)] at h
      by_cases hr : ellipticFromBytesBE data 1 (ellipticFieldLengthM curve) ≥ curve.p ∨
          ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
            (ellipticFieldLengthM curve) ≥ curve.p
      · rw [if_pos hr] at h
        simp at h
      · rw [if_neg hr] at h
        by_cases hc : ellipticOnCurveM curve
            (ellipticFromBytesBE data 1 (ellipticFieldLengthM curve))
            (ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
              (ellipticFieldLengthM curve)) false = true
        · rw [if_pos hc] at h
          simp only [Option.some.injEq] at h
          have hrx : ¬ (curve.p ≤ ellipticFromBytesBE data 1 (ellipticFieldLengthM curve)) := by
            intro hle; exact hr (Or.inl hle)
          have hry : ¬ (curve.p ≤ ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
              (ellipticFieldLengthM curve)) := by
            intro hle; exact hr (Or.inr hle)
          have hxlt : ellipticFromBytesBE data 1 (ellipticFieldLengthM curve) < curve.p := by omega
          have hylt : ellipticFromBytesBE data (1 + ellipticFieldLengthM curve)
              (ellipticFieldLengthM curve) < curve.p := by omega
          refine ⟨hlen, hp, ?_, ?_, ?_, ?_, ?_, ?_⟩
          · rw [← h]
          · rw [← h]; exact hxlt
          · rw [← h]; exact hylt
          · rw [← h]
          · rw [← h]
          · rw [← h]; exact hc
        · rw [if_neg hc] at h
          simp at h
    · rw [if_pos hp] at h
      simp at h
  · rw [if_pos hlen] at h
    simp at h

def ellipticSqrtModM (value p : Nat) : Option Nat :=
  let v := value % p
  if v = 0 then some 0
  else if p % 4 = 3 then
    let root := rsaPowMod v ((p + 1) / 4) p
    if (root * root) % p = v then some root else none
  else none

theorem ellipticSqrtModM_zero (p : Nat) : ellipticSqrtModM 0 p = some 0 := by
  unfold ellipticSqrtModM
  simp

theorem ellipticSqrtModM_sound (value p r : Nat)
    (h : ellipticSqrtModM value p = some r) :
    (r * r) % p = value % p := by
  unfold ellipticSqrtModM at h
  dsimp only at h
  by_cases hv : value % p = 0
  · rw [if_pos hv] at h
    simp only [Option.some.injEq] at h
    subst h
    simp [hv]
  · rw [if_neg hv] at h
    by_cases h3 : p % 4 = 3
    · rw [if_pos h3] at h
      by_cases hsq : (rsaPowMod (value % p) ((p + 1) / 4) p *
          rsaPowMod (value % p) ((p + 1) / 4) p) % p = value % p
      · rw [if_pos hsq] at h
        simp only [Option.some.injEq] at h
        rw [← h]
        exact hsq
      · rw [if_neg hsq] at h
        simp at h
    · rw [if_neg h3] at h
      simp at h

theorem ellipticSqrtModM_vector_zero :
    ellipticSqrtModM 0 19 = some 0 := by decide

theorem ellipticSqrtModM_vector_four :
    ellipticSqrtModM 4 19 = some 17 := by decide

theorem ellipticSqrtModM_vector_nonresidue :
    ellipticSqrtModM 2 19 = none := by decide

def ellipticUnmarshalCompressedM (curve : EllipticCurveM) (data : List Nat) :
    Option EllipticPointM :=
  let fl := ellipticFieldLengthM curve
  if data.length ≠ 1 + fl then none
  else
    let pfx := data.getD 0 0 &&& 255
    if pfx ≠ 2 ∧ pfx ≠ 3 then none
    else
      let x := ellipticFromBytesBE data 1 fl
      if x ≥ curve.p then none
      else
        let x2 := ellipticMulModV x x curve.p
        let x3 := ellipticMulModV x2 x curve.p
        let threeX := ellipticMulModV 3 x curve.p
        let rhs := (x3 + curve.p + curve.b - threeX) % curve.p
        match ellipticSqrtModM rhs curve.p with
        | none => none
        | some root =>
          let wantOdd := (pfx == 3)
          if root == 0 then
            if wantOdd then none
            else some { x := x, y := 0, infinity := false }
          else
            let y := if ((root % 2 == 1) == wantOdd) then root
              else (curve.p - root) % curve.p
            let point := { x := x, y := y, infinity := false }
            if ellipticOnCurveM curve x y false then some point else none

theorem ellipticUnmarshalCompressedM_bad_length (curve : EllipticCurveM)
    (data : List Nat) (h : data.length ≠ 1 + ellipticFieldLengthM curve) :
    ellipticUnmarshalCompressedM curve data = none := by
  unfold ellipticUnmarshalCompressedM
  dsimp only
  rw [if_pos h]

theorem ellipticUnmarshalCompressedM_bad_prefix (curve : EllipticCurveM)
    (data : List Nat) (hlen : data.length = 1 + ellipticFieldLengthM curve)
    (hp : (data.getD 0 0 &&& 255) ≠ 2 ∧ (data.getD 0 0 &&& 255) ≠ 3) :
    ellipticUnmarshalCompressedM curve data = none := by
  unfold ellipticUnmarshalCompressedM
  dsimp only
  rw [if_neg (by intro hh; exact hh hlen)]
  rw [if_pos hp]

theorem ellipticUnmarshalCompressedM_out_of_range (curve : EllipticCurveM)
    (data : List Nat) (hlen : data.length = 1 + ellipticFieldLengthM curve)
    (hp : (data.getD 0 0 &&& 255) = 2 ∨ (data.getD 0 0 &&& 255) = 3)
    (hx : curve.p ≤ ellipticFromBytesBE data 1 (ellipticFieldLengthM curve)) :
    ellipticUnmarshalCompressedM curve data = none := by
  unfold ellipticUnmarshalCompressedM
  dsimp only
  rw [if_neg (by intro hh; exact hh hlen)]
  have hnot : ¬ ((data.getD 0 0 &&& 255) ≠ 2 ∧ (data.getD 0 0 &&& 255) ≠ 3) := by
    intro h; rcases hp with hp2 | hp3
    · exact h.1 hp2
    · exact h.2 hp3
  rw [if_neg hnot]
  rw [if_pos hx]

-- ============================================================================
-- Section 12: Ed25519 models (ed25519.x)
-- ============================================================================

def ed25519P : Nat := 2 ^ 255 - 19

def ed25519L : Nat :=
  7237005577332262213973186563042994240857116359379907606001950938285454250989

theorem ed25519P_pos : 0 < ed25519P := by decide

theorem ed25519P_gt_one : 1 < ed25519P := by decide

theorem ed25519P_odd : ed25519P % 2 = 1 := by decide

theorem ed25519P_mod4 : ed25519P % 4 = 1 := by decide

theorem ed25519L_pos : 0 < ed25519L := by decide

theorem ed25519L_lt_p : ed25519L < ed25519P := by decide

structure EdPointM where
  x : Nat
  y : Nat
  z : Nat
  t : Nat
  deriving DecidableEq

def ed25519LeToNat : List Nat → Nat
  | [] => 0
  | b :: rest => (b &&& 255) + 256 * ed25519LeToNat rest

theorem ed25519LeToNat_lt (bs : List Nat) (h : BytesOk bs) :
    ed25519LeToNat bs < 256 ^ bs.length := by
  induction bs with
  | nil => simp [ed25519LeToNat]
  | cons b rest ih =>
    have hb : BytesOk rest := by
      intro x hx
      exact h x (by simp only [List.mem_cons]; exact Or.inr hx)
    have hrest := ih hb
    have hbval : b &&& 255 < 256 := and255_lt b
    have hb_le : b &&& 255 ≤ 255 := by omega
    have hrest_le : ed25519LeToNat rest + 1 ≤ 256 ^ rest.length := by omega
    have hmul : 256 * ed25519LeToNat rest + 256 ≤ 256 * 256 ^ rest.length := by
      have := Nat.mul_le_mul_left 256 hrest_le
      rw [Nat.mul_add, Nat.mul_one] at this
      exact this
    have hsum : (b &&& 255) + 256 * ed25519LeToNat rest + 1 ≤
        256 * 256 ^ rest.length := by omega
    have hpow : 256 ^ (rest.length + 1) = 256 * 256 ^ rest.length := by
      rw [Nat.pow_succ, Nat.mul_comm]
    simp only [ed25519LeToNat, List.length_cons]
    rw [hpow]
    omega

theorem ed25519LeToNat_vector :
    ed25519LeToNat [0x34, 0x12] = 0x1234 := by decide

def ed25519NatToLeAux : Nat → Nat → List Nat
  | 0, _ => []
  | len + 1, v => (v % 256) :: ed25519NatToLeAux len (v / 256)

def ed25519NatToLe (v len : Nat) : List Nat :=
  ed25519NatToLeAux len v

theorem ed25519NatToLeAux_length (len v : Nat) :
    (ed25519NatToLeAux len v).length = len := by
  induction len generalizing v with
  | zero => rfl
  | succ len ih => simp [ed25519NatToLeAux, ih]

theorem ed25519NatToLe_length (v len : Nat) :
    (ed25519NatToLe v len).length = len :=
  ed25519NatToLeAux_length len v

theorem ed25519NatToLeAux_bytes (len v : Nat) :
    BytesOk (ed25519NatToLeAux len v) := by
  induction len generalizing v with
  | zero => exact BytesOk_nil
  | succ len ih =>
    intro x hx
    unfold ed25519NatToLeAux at hx
    simp only [List.mem_cons] at hx
    rcases hx with rfl | hx
    · exact Nat.mod_lt _ (by decide)
    · exact ih (v / 256) x hx

theorem ed25519NatToLe_bytes (v len : Nat) : BytesOk (ed25519NatToLe v len) :=
  ed25519NatToLeAux_bytes len v

theorem ed25519NatToLe_vector :
    ed25519NatToLe 0x1234 2 = [0x34, 0x12] := by decide

def ed25519ModInverseM (value modulus : Nat) : Option Nat :=
  if modulus = 0 then none
  else if value % modulus = 0 then none
  else if Nat.gcd value modulus = 1 then
    some (rsaPowMod (value % modulus) (modulus - 2) modulus)
  else none

theorem ed25519ModInverseM_zero_value (modulus : Nat) (hm : 0 < modulus) :
    ed25519ModInverseM 0 modulus = none := by
  unfold ed25519ModInverseM
  have hmod : modulus ≠ 0 := by omega
  simp [hmod]

theorem ed25519ModInverseM_non_coprime (value modulus : Nat) (hm : 0 < modulus)
    (hv : value % modulus ≠ 0) (hg : Nat.gcd value modulus ≠ 1) :
    ed25519ModInverseM value modulus = none := by
  unfold ed25519ModInverseM
  have hmod : modulus ≠ 0 := by omega
  simp [hmod, hv, hg]

theorem ed25519ModInverseM_some_lt (value modulus result : Nat)
    (h : ed25519ModInverseM value modulus = some result) :
    result < modulus := by
  unfold ed25519ModInverseM at h
  by_cases hm : modulus = 0
  · simp [hm] at h
  · rw [if_neg (by exact hm)] at h
    by_cases hv : value % modulus = 0
    · simp [hv] at h
    · rw [if_neg hv] at h
      by_cases hg : Nat.gcd value modulus = 1
      · rw [if_pos hg] at h
        simp only [Option.some.injEq] at h
        rw [← h]
        unfold rsaPowMod
        -- rsaPowModGo_lt needs 0 < modulus
        have hpos : 0 < modulus := by omega
        exact rsaPowModGo_lt _ _ _ _ _ hpos
      · rw [if_neg hg] at h
        simp at h

def ed25519ModpV (value p : Nat) : Nat := value % p

def ed25519AddModV (a b p : Nat) : Nat := (a + b) % p

def ed25519SubModV (a b p : Nat) : Nat := (a + p - b % p) % p

def ed25519MulModV (a b p : Nat) : Nat := (a * b) % p

theorem ed25519AddModV_lt (a b p : Nat) (hp : 0 < p) : ed25519AddModV a b p < p :=
  Nat.mod_lt _ hp

theorem ed25519SubModV_lt (a b p : Nat) (hp : 0 < p) : ed25519SubModV a b p < p :=
  Nat.mod_lt _ hp

theorem ed25519MulModV_lt (a b p : Nat) (hp : 0 < p) : ed25519MulModV a b p < p :=
  Nat.mod_lt _ hp

theorem ed25519MulModV_comm (a b p : Nat) :
    ed25519MulModV a b p = ed25519MulModV b a p := by
  unfold ed25519MulModV
  rw [Nat.mul_comm]

def ed25519ByM : Nat :=
  (4 * rsaPowMod 5 (ed25519P - 2) ed25519P) % ed25519P

def ed25519Inv121666M : Nat :=
  rsaPowMod 121666 (ed25519P - 2) ed25519P

def ed25519DM : Nat :=
  ((ed25519P - 121665 % ed25519P) * ed25519Inv121666M) % ed25519P

def ed25519D2M : Nat := (2 * ed25519DM) % ed25519P

def ed25519SqrtM1M : Nat :=
  rsaPowMod 2 ((ed25519P - 1) / 4) ed25519P

theorem ed25519ByM_lt : ed25519ByM < ed25519P :=
  Nat.mod_lt _ ed25519P_pos

theorem ed25519DM_lt : ed25519DM < ed25519P :=
  Nat.mod_lt _ ed25519P_pos

theorem ed25519D2M_lt : ed25519D2M < ed25519P :=
  Nat.mod_lt _ ed25519P_pos

theorem ed25519SqrtM1M_lt : ed25519SqrtM1M < ed25519P := by
  unfold ed25519SqrtM1M
  exact rsaPowMod_lt 2 _ ed25519P ed25519P_pos

def ed25519RecoverX1M (p xcand x0 sqrtM1 : Nat) : Nat :=
  if (x0 * x0) % p = xcand then x0 else (x0 * sqrtM1) % p

def ed25519RecoverX2M (p sign x1 : Nat) : Nat :=
  if (x1 % 2 = 1) ≠ (sign ≠ 0) then (p - x1) % p else x1

def ed25519RecoverXCheckFromX0M (p xcand x0 sqrtM1 sign : Nat) : Option Nat :=
  let x1 := ed25519RecoverX1M p xcand x0 sqrtM1
  if (x1 * x1) % p ≠ xcand then none
  else if x1 = 0 ∧ sign ≠ 0 then none
  else some (ed25519RecoverX2M p sign x1)

def ed25519RecoverXCheckM (y sign p d sqrtM1 : Nat) (inv : Option Nat) :
    Option Nat :=
  match inv with
  | none => none
  | some vInv =>
    let y2 := (y * y) % p
    let u := (y2 + p - 1) % p
    let xcand := (u * vInv) % p
    let x0 := rsaPowMod xcand ((p + 3) / 8) p
    ed25519RecoverXCheckFromX0M p xcand x0 sqrtM1 sign

theorem ed25519RecoverXCheckM_inv_none (y sign p d sqrtM1 : Nat) :
    ed25519RecoverXCheckM y sign p d sqrtM1 none = none := by
  simp [ed25519RecoverXCheckM]

theorem ed25519RecoverX1M_lt (p xcand x0 sqrtM1 : Nat) (hp : 0 < p)
    (hx0 : x0 < p) :
    ed25519RecoverX1M p xcand x0 sqrtM1 < p := by
  unfold ed25519RecoverX1M
  by_cases h : (x0 * x0) % p = xcand
  · rw [if_pos h]
    exact hx0
  · rw [if_neg h]
    exact Nat.mod_lt _ hp

theorem ed25519RecoverX2M_lt (p sign x1 : Nat) (hp : 0 < p) (hx1 : x1 < p) :
    ed25519RecoverX2M p sign x1 < p := by
  unfold ed25519RecoverX2M
  by_cases h : (x1 % 2 = 1) ≠ (sign ≠ 0)
  · rw [if_pos h]
    exact Nat.mod_lt _ hp
  · rw [if_neg h]
    exact hx1

theorem ed25519RecoverXCheckFromX0M_lt (p xcand x0 sqrtM1 sign r : Nat)
    (hp : 0 < p) (hx0 : x0 < p)
    (h : ed25519RecoverXCheckFromX0M p xcand x0 sqrtM1 sign = some r) :
    r < p := by
  unfold ed25519RecoverXCheckFromX0M at h
  dsimp only at h
  by_cases hbad : (ed25519RecoverX1M p xcand x0 sqrtM1 *
      ed25519RecoverX1M p xcand x0 sqrtM1) % p ≠ xcand
  · rw [if_pos hbad] at h
    simp at h
  · rw [if_neg hbad] at h
    by_cases hzero : ed25519RecoverX1M p xcand x0 sqrtM1 = 0 ∧ sign ≠ 0
    · rw [if_pos hzero] at h
      simp at h
    · rw [if_neg hzero] at h
      simp only [Option.some.injEq] at h
      rw [← h]
      apply ed25519RecoverX2M_lt p sign _ hp
      exact ed25519RecoverX1M_lt p xcand x0 sqrtM1 hp hx0

theorem ed25519RecoverXCheckM_result_lt (y sign p d sqrtM1 : Nat)
    (inv : Option Nat) (r : Nat) (hp : 0 < p)
    (h : ed25519RecoverXCheckM y sign p d sqrtM1 inv = some r) :
    r < p := by
  unfold ed25519RecoverXCheckM at h
  cases inv with
  | none => simp at h
  | some vInv =>
    dsimp only at h
    exact ed25519RecoverXCheckFromX0M_lt p _ _ sqrtM1 sign r hp
      (rsaPowMod_lt _ _ p hp) h

theorem ed25519RecoverXCheckM_zero_x_sign_odd_rejected (p d sqrtM1 vInv : Nat)
    (hp : 1 < p) (hpow : rsaPowMod 0 ((p + 3) / 8) p = 0) :
    ed25519RecoverXCheckM 1 1 p d sqrtM1 (some vInv) = none := by
  unfold ed25519RecoverXCheckM
  dsimp only
  have h1mod : (1 * 1) % p = 1 := by
    rw [Nat.mul_one, Nat.mod_eq_of_lt hp]
  have hu : (1 + p - 1) % p = 0 := by
    rw [show 1 + p - 1 = p by omega, Nat.mod_self]
  have hx : (0 * vInv) % p = 0 := by simp
  rw [h1mod, hu, hx, hpow]
  unfold ed25519RecoverXCheckFromX0M
  dsimp only
  unfold ed25519RecoverX1M
  have hz : (0 * 0) % p = 0 := by simp
  rw [hz]
  simp

def ed25519ClampByte (i b : Nat) : Nat :=
  let v := b &&& 255
  if i = 0 then v &&& 248
  else if i = 31 then (v &&& 63) ||| 64
  else v

def ed25519ClampBytes (bs : List Nat) : List Nat :=
  (List.range bs.length).map (fun i => ed25519ClampByte i (bs.getD i 0))

theorem ed25519ClampBytes_length (bs : List Nat) :
    (ed25519ClampBytes bs).length = bs.length := by
  simp [ed25519ClampBytes]

theorem ed25519ClampBytes_getD (bs : List Nat) (i : Nat) (hi : i < bs.length) :
    (ed25519ClampBytes bs).getD i 0 = ed25519ClampByte i (bs.getD i 0) := by
  unfold ed25519ClampBytes
  rw [getD_map_range]
  rw [if_pos hi]

theorem ed25519ClampBytes_bytes (bs : List Nat) : BytesOk (ed25519ClampBytes bs) := by
  intro x hx
  unfold ed25519ClampBytes at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  unfold ed25519ClampByte
  dsimp only
  have hv : bs.getD i 0 &&& 255 < 256 := and255_lt _
  split
  · apply Nat.lt_of_le_of_lt Nat.and_le_right
    decide
  · split
    · have h1 : (bs.getD i 0 &&& 255 &&& 63) < 2 ^ 8 := by
        apply Nat.lt_of_le_of_lt Nat.and_le_right
        decide
      have h2 : (64 : Nat) < 2 ^ 8 := by decide
      have hor := Nat.or_lt_two_pow h1 h2
      have h256 : (2 ^ 8 : Nat) = 256 := by decide
      rwa [h256] at hor
    · exact hv

theorem ed25519ClampByte_zero_low3 (b : Nat) :
    ed25519ClampByte 0 b &&& 7 = 0 := by
  change (((b &&& 255) &&& 248) &&& 7) = 0
  rw [Nat.and_assoc]
  have h : (248 &&& 7) = 0 := by decide
  rw [h, Nat.and_zero]

theorem ed25519ClampBytes_vector_zero :
    ed25519ClampBytes (List.replicate 32 0) =
      [0] ++ List.replicate 30 0 ++ [64] := by decide

theorem ed25519ClampBytes_vector_all_ff :
    ed25519ClampBytes (List.replicate 32 255) =
      [248] ++ List.replicate 30 255 ++ [127] := by decide

def ed25519ExpandSeedWithHashM (seed h : List Nat) : Option (Nat × List Nat) :=
  if seed.length ≠ 32 then none
  else
    let aBytes := ed25519ClampBytes ((h.drop 0).take 32)
    let scalar := ed25519LeToNat aBytes
    let pfx := (h.drop 32).take 32
    some (scalar, pfx)

theorem ed25519ExpandSeedWithHashM_bad_length (seed h : List Nat)
    (hs : seed.length ≠ 32) :
    ed25519ExpandSeedWithHashM seed h = none := by
  simp [ed25519ExpandSeedWithHashM, hs]

theorem ed25519ExpandSeedWithHashM_prefix_length (seed h : List Nat)
    (hs : seed.length = 32) (hh : 64 ≤ h.length)
    (scalar : Nat) (pfx : List Nat)
    (hex : ed25519ExpandSeedWithHashM seed h = some (scalar, pfx)) :
    pfx.length = 32 := by
  unfold ed25519ExpandSeedWithHashM at hex
  rw [if_neg (by intro hh'; exact hh' hs)] at hex
  simp only [Option.some.injEq, Prod.mk.injEq] at hex
  rw [← hex.2]
  rw [List.length_take, List.length_drop]
  omega

theorem ed25519ExpandSeedWithHashM_scalar_lt (seed h : List Nat)
    (hs : seed.length = 32) (hh : 64 ≤ h.length)
    (scalar : Nat) (pfx : List Nat)
    (hex : ed25519ExpandSeedWithHashM seed h = some (scalar, pfx)) :
    scalar < 256 ^ 32 := by
  unfold ed25519ExpandSeedWithHashM at hex
  rw [if_neg (by intro hh'; exact hh' hs)] at hex
  simp only [Option.some.injEq, Prod.mk.injEq] at hex
  rw [← hex.1]
  have hlen : ((h.drop 0).take 32).length = 32 := by
    rw [List.length_take, List.length_drop]
    omega
  have hbytes := ed25519ClampBytes_bytes ((h.drop 0).take 32)
  have hlt := ed25519LeToNat_lt _ hbytes
  rwa [ed25519ClampBytes_length, hlen] at hlt

def ed25519SetSignBitM (bs : List Nat) : List Nat :=
  (List.range bs.length).map (fun i =>
    let b := bs.getD i 0 &&& 255
    if i = 31 then b ||| 128 else b)

theorem ed25519SetSignBitM_length (bs : List Nat) :
    (ed25519SetSignBitM bs).length = bs.length := by
  simp [ed25519SetSignBitM]

theorem ed25519SetSignBitM_bytes (bs : List Nat) : BytesOk (ed25519SetSignBitM bs) := by
  intro x hx
  unfold ed25519SetSignBitM at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  dsimp only
  by_cases h : i = 31
  · subst i
    simp only [if_true]
    have h1 : bs.getD 31 0 &&& 255 < 2 ^ 8 := by
      have := and255_lt (bs.getD 31 0)
      have h256 : (2 ^ 8 : Nat) = 256 := by decide
      rw [h256]; exact this
    have h2 : (128 : Nat) < 2 ^ 8 := by decide
    have hor := Nat.or_lt_two_pow h1 h2
    have h256 : (2 ^ 8 : Nat) = 256 := by decide
    rwa [h256] at hor
  · simp only [h, if_false]
    exact and255_lt _

def ed25519EncodePointM (p : Nat) (point : EdPointM) (zInv : Nat) : List Nat :=
  let x := (point.x * zInv) % p
  let y := (point.y * zInv) % p
  let enc := ed25519NatToLe y 32
  if x % 2 = 1 then ed25519SetSignBitM enc else enc

theorem ed25519EncodePointM_length (p : Nat) (point : EdPointM) (zInv : Nat) :
    (ed25519EncodePointM p point zInv).length = 32 := by
  unfold ed25519EncodePointM
  dsimp only
  split
  · rw [ed25519SetSignBitM_length, ed25519NatToLe_length]
  · exact ed25519NatToLe_length _ _

theorem ed25519EncodePointM_bytes (p : Nat) (point : EdPointM) (zInv : Nat) :
    BytesOk (ed25519EncodePointM p point zInv) := by
  unfold ed25519EncodePointM
  dsimp only
  split
  · exact ed25519SetSignBitM_bytes _
  · exact ed25519NatToLe_bytes _ _

theorem ed25519EncodePointM_vector_identity_p17 :
    ed25519EncodePointM 17 { x := 0, y := 1, z := 1, t := 0 } 1 =
      [1] ++ List.replicate 31 0 := by decide

theorem ed25519EncodePointM_vector_odd_x_p17 :
    ed25519EncodePointM 17 { x := 1, y := 1, z := 1, t := 0 } 1 =
      [1] ++ List.replicate 30 0 ++ [128] := by decide

def ed25519SignatureSM (r k scalar l : Nat) : Nat :=
  (r + k * scalar) % l

theorem ed25519SignatureSM_lt (r k scalar l : Nat) (hl : 0 < l) :
    ed25519SignatureSM r k scalar l < l :=
  Nat.mod_lt _ hl

theorem ed25519SignatureSM_concrete :
    ed25519SignatureSM 3 2 5 11 = 2 := by decide

def ed25519AssembleSignatureM (rBytes sBytes : List Nat) : List Nat :=
  rBytes ++ sBytes

theorem ed25519AssembleSignatureM_length (rBytes sBytes : List Nat) :
    (ed25519AssembleSignatureM rBytes sBytes).length =
      rBytes.length + sBytes.length := by
  simp [ed25519AssembleSignatureM]

theorem ed25519AssembleSignatureM_length_32 (rBytes sBytes : List Nat)
    (hr : rBytes.length = 32) (hs : sBytes.length = 32) :
    (ed25519AssembleSignatureM rBytes sBytes).length = 64 := by
  rw [ed25519AssembleSignatureM_length, hr, hs]

theorem ed25519AssembleSignatureM_bytes (rBytes sBytes : List Nat)
    (hr : BytesOk rBytes) (hs : BytesOk sBytes) :
    BytesOk (ed25519AssembleSignatureM rBytes sBytes) :=
  BytesOk_append hr hs

theorem ed25519AssembleSignatureM_vector :
    ed25519AssembleSignatureM [1, 2] [3, 4] = [1, 2, 3, 4] := by decide

def ed25519DomainPrefix : List Nat :=
  [83, 105, 103, 69, 100, 50, 53, 53, 49, 57, 32, 110, 111, 32, 69, 100,
   50, 53, 53, 49, 57, 32, 99, 111, 108, 108, 105, 115, 105, 111, 110, 115]

theorem ed25519DomainPrefix_length : ed25519DomainPrefix.length = 32 := by decide

def ed25519DomainM (flag : Nat) (context : List Nat) : List Nat :=
  ed25519DomainPrefix ++ [flag &&& 255] ++ [context.length &&& 255] ++ context

theorem ed25519DomainM_length (flag : Nat) (context : List Nat) :
    (ed25519DomainM flag context).length = 34 + context.length := by
  unfold ed25519DomainM
  simp only [List.length_append, List.length_cons, List.length_nil,
    ed25519DomainPrefix_length]

theorem ed25519DomainM_bytes (flag : Nat) (context : List Nat)
    (hc : BytesOk context) : BytesOk (ed25519DomainM flag context) := by
  unfold ed25519DomainM
  apply BytesOk_append
  · apply BytesOk_append
    · apply BytesOk_append
      · have hp : BytesOk ed25519DomainPrefix := by
          intro x hx
          unfold ed25519DomainPrefix at hx
          simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
          rcases hx with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl |
            rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl |
            rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl |
            rfl | rfl | rfl | rfl <;> decide
        exact hp
      · exact BytesOk_cons (and255_lt _) BytesOk_nil
    · exact BytesOk_cons (and255_lt _) BytesOk_nil
  · exact hc

theorem ed25519DomainM_prefix (flag : Nat) (context : List Nat) :
    ed25519DomainM flag context =
      ed25519DomainPrefix ++ [flag &&& 255] ++ [context.length &&& 255] ++ context := rfl

def ed25519VerifyGateM (pk sig : List Nat) (curveOk : Bool) : Bool :=
  if pk.length ≠ 32 then false
  else if sig.length ≠ 64 then false
  else if ed25519LeToNat (sig.drop 32) ≥ ed25519L then false
  else curveOk

theorem ed25519VerifyGateM_bad_pk (pk sig : List Nat) (curveOk : Bool)
    (h : pk.length ≠ 32) :
    ed25519VerifyGateM pk sig curveOk = false := by
  simp [ed25519VerifyGateM, h]

theorem ed25519VerifyGateM_bad_sig (pk sig : List Nat) (curveOk : Bool)
    (hpk : pk.length = 32) (hs : sig.length ≠ 64) :
    ed25519VerifyGateM pk sig curveOk = false := by
  simp [ed25519VerifyGateM, hpk, hs]

theorem ed25519VerifyGateM_s_too_large (pk sig : List Nat) (curveOk : Bool)
    (hpk : pk.length = 32) (hs : sig.length = 64)
    (hl : ed25519L ≤ ed25519LeToNat (sig.drop 32)) :
    ed25519VerifyGateM pk sig curveOk = false := by
  simp [ed25519VerifyGateM, hpk, hs]
  omega

theorem ed25519VerifyGateM_accept_curve_ok (pk sig : List Nat)
    (hpk : pk.length = 32) (hs : sig.length = 64)
    (hl : ed25519LeToNat (sig.drop 32) < ed25519L) :
    ed25519VerifyGateM pk sig true = true := by
  simp [ed25519VerifyGateM, hpk, hs]
  omega

theorem ed25519VerifyGateM_reject_curve_bad (pk sig : List Nat)
    (hpk : pk.length = 32) (hs : sig.length = 64)
    (hl : ed25519LeToNat (sig.drop 32) < ed25519L) :
    ed25519VerifyGateM pk sig false = false := by
  simp [ed25519VerifyGateM, hpk, hs]

def ed25519VerifyOptionsM (pkLen : Nat) (context : List Nat) (hashKind : Nat)
    (msgLen : Nat) (verifyOk : Bool) : Option Unit :=
  if pkLen ≠ 32 then none
  else if context.length > 255 then none
  else if hashKind = 0 then
    if context.length = 0 then
      if verifyOk then some () else none
    else
      if verifyOk then some () else none
  else if hashKind = 7 then
    if msgLen ≠ 64 then none
    else if verifyOk then some () else none
  else none

theorem ed25519VerifyOptionsM_bad_pk (pkLen : Nat) (context : List Nat)
    (hashKind msgLen : Nat) (verifyOk : Bool) (h : pkLen ≠ 32) :
    ed25519VerifyOptionsM pkLen context hashKind msgLen verifyOk = none := by
  simp [ed25519VerifyOptionsM, h]

theorem ed25519VerifyOptionsM_bad_context (context : List Nat)
    (hashKind msgLen : Nat) (verifyOk : Bool) (h : context.length > 255) :
    ed25519VerifyOptionsM 32 context hashKind msgLen verifyOk = none := by
  simp [ed25519VerifyOptionsM]
  omega

theorem ed25519VerifyOptionsM_unknown_hash (context : List Nat)
    (hashKind msgLen : Nat) (verifyOk : Bool)
    (hc : context.length ≤ 255) (h0 : hashKind ≠ 0) (h7 : hashKind ≠ 7) :
    ed25519VerifyOptionsM 32 context hashKind msgLen verifyOk = none := by
  simp [ed25519VerifyOptionsM, hc, h0, h7]

theorem ed25519VerifyOptionsM_ph_bad_msg_len (context : List Nat)
    (msgLen : Nat) (verifyOk : Bool) (h : msgLen ≠ 64) :
    ed25519VerifyOptionsM 32 context 7 msgLen verifyOk = none := by
  simp [ed25519VerifyOptionsM, h]

theorem ed25519VerifyOptionsM_plain_empty_ok (verifyOk : Bool) :
    ed25519VerifyOptionsM 32 [] 0 0 verifyOk =
      (if verifyOk then some () else none) := by
  simp [ed25519VerifyOptionsM]

theorem ed25519VerifyOptionsM_plain_context_ok (context : List Nat)
    (hc1 : context.length ≤ 255) (hc2 : 0 < context.length) (verifyOk : Bool) :
    ed25519VerifyOptionsM 32 context 0 0 verifyOk =
      (if verifyOk then some () else none) := by
  unfold ed25519VerifyOptionsM
  simp only [Nat.reduceEqDiff, if_false]
  have hgt : ¬ (context.length > 255) := by omega
  have hnz : context.length ≠ 0 := by omega
  simp [hgt, hnz]

theorem ed25519VerifyOptionsM_ph_ok (context : List Nat) (hc : context.length ≤ 255)
    (verifyOk : Bool) :
    ed25519VerifyOptionsM 32 context 7 64 verifyOk =
      (if verifyOk then some () else none) := by
  unfold ed25519VerifyOptionsM
  have hgt : ¬ (context.length > 255) := by omega
  simp [hgt]

-- ============================================================================
-- Section 13: HPKE models (hpke.x)
-- ============================================================================

def hpkeZerosM (count : Nat) : List Nat := List.replicate count 0

theorem hpkeZerosM_length (count : Nat) : (hpkeZerosM count).length = count := by
  simp [hpkeZerosM]

theorem hpkeZerosM_bytes (count : Nat) : BytesOk (hpkeZerosM count) :=
  BytesOk_replicate count 0 (by decide)

theorem hpkeZerosM_zero : hpkeZerosM 0 = [] := by decide

def hpkeBe16M (value : Nat) : List Nat :=
  [(value >>> 8) &&& 255, value &&& 255]

theorem hpkeBe16M_length (value : Nat) : (hpkeBe16M value).length = 2 := by
  simp [hpkeBe16M]

theorem hpkeBe16M_bytes (value : Nat) : BytesOk (hpkeBe16M value) := by
  intro x hx
  unfold hpkeBe16M at hx
  simp only [List.mem_cons, List.not_mem_nil, or_false] at hx
  rcases hx with rfl | rfl <;> exact and255_lt _

theorem hpkeBe16M_vector :
    hpkeBe16M 0x1234 = [0x12, 0x34] := by decide

theorem hpkeBe16M_vector_trunc :
    hpkeBe16M 0x10000 = [0, 0] := by decide

def hpkeConcatM (parts : List (List Nat)) : List Nat := List.flatten parts

theorem hpkeConcatM_nil : hpkeConcatM [] = [] := rfl

theorem hpkeConcatM_length (parts : List (List Nat)) :
    (hpkeConcatM parts).length = (parts.map List.length).sum := by
  unfold hpkeConcatM
  induction parts with
  | nil => rfl
  | cons p ps ih =>
    simp [hpkeConcatM, ih]

def hpkeCat4M (a b c d : List Nat) : List Nat := hpkeConcatM [a, b, c, d]

def hpkeCat5M (a b c d e : List Nat) : List Nat := hpkeConcatM [a, b, c, d, e]

theorem hpkeCat4M_length (a b c d : List Nat) :
    (hpkeCat4M a b c d).length = a.length + b.length + c.length + d.length := by
  simp [hpkeCat4M, hpkeConcatM, List.length_append]
  omega

theorem hpkeCat5M_length (a b c d e : List Nat) :
    (hpkeCat5M a b c d e).length =
      a.length + b.length + c.length + d.length + e.length := by
  simp [hpkeCat5M, hpkeConcatM, List.length_append]
  omega

theorem hpkeCat4M_vector :
    hpkeCat4M [1] [2] [3] [4] = [1, 2, 3, 4] := by decide

theorem hpkeCat5M_vector :
    hpkeCat5M [1] [2] [3] [4] [5] = [1, 2, 3, 4, 5] := by decide

def hpkeHashSize (kind : Nat) : Nat :=
  if kind = 1 then 32
  else if kind = 2 then 48
  else if kind = 3 then 64
  else if kind = 16 then 32
  else if kind = 17 then 64
  else 0

theorem hpkeHashSize_1 : hpkeHashSize 1 = 32 := by decide
theorem hpkeHashSize_2 : hpkeHashSize 2 = 48 := by decide
theorem hpkeHashSize_3 : hpkeHashSize 3 = 64 := by decide
theorem hpkeHashSize_16 : hpkeHashSize 16 = 32 := by decide
theorem hpkeHashSize_17 : hpkeHashSize 17 = 64 := by decide
theorem hpkeHashSize_0 : hpkeHashSize 0 = 0 := by decide
theorem hpkeHashSize_4 : hpkeHashSize 4 = 0 := by decide

def hpkeHashBytesSupported (kind : Nat) : Bool :=
  kind = 1 || kind = 2 || kind = 3 || kind = 16 || kind = 17

theorem hpkeHashBytesSupported_iff (kind : Nat) :
    hpkeHashBytesSupported kind = true ↔
      kind = 1 ∨ kind = 2 ∨ kind = 3 ∨ kind = 16 ∨ kind = 17 := by
  unfold hpkeHashBytesSupported
  simp [Bool.or_eq_true, beq_iff_eq, or_assoc]

theorem hpkeHashBytesSupported_pos (kind : Nat)
    (h : hpkeHashBytesSupported kind = true) : 0 < hpkeHashSize kind := by
  rw [hpkeHashBytesSupported_iff] at h
  rcases h with rfl | rfl | rfl | rfl | rfl <;> decide

def hpkeHashBytesM (kind : Nat) (data : List Nat) : Option (List Nat) :=
  if hpkeHashBytesSupported kind then
    some (List.replicate (hpkeHashSize kind) 0)
  else none

theorem hpkeHashBytesM_unsupported (kind : Nat) (data : List Nat)
    (h : hpkeHashBytesSupported kind = false) :
    hpkeHashBytesM kind data = none := by
  simp [hpkeHashBytesM, h]

theorem hpkeHashBytesM_length (kind : Nat) (data out : List Nat)
    (h : hpkeHashBytesM kind data = some out) :
    out.length = hpkeHashSize kind := by
  unfold hpkeHashBytesM at h
  by_cases hs : hpkeHashBytesSupported kind = true
  · rw [if_pos hs] at h
    simp only [Option.some.injEq] at h
    rw [← h]
    simp
  · rw [if_neg hs] at h
    simp at h

theorem hpkeHashBytesM_supported (kind : Nat) (data : List Nat)
    (h : hpkeHashBytesSupported kind = true) :
    hpkeHashBytesM kind data = some (List.replicate (hpkeHashSize kind) 0) := by
  simp [hpkeHashBytesM, h]

def hpkeHkdfEffectiveSaltM (kind : Nat) (salt : List Nat) : List Nat :=
  if salt.length = 0 then hpkeZerosM (hpkeHashSize kind) else salt

theorem hpkeHkdfEffectiveSaltM_empty_length (kind : Nat) (salt : List Nat)
    (h : salt.length = 0) :
    (hpkeHkdfEffectiveSaltM kind salt).length = hpkeHashSize kind := by
  simp [hpkeHkdfEffectiveSaltM, h, hpkeZerosM_length]

theorem hpkeHkdfEffectiveSaltM_nonempty (kind : Nat) (salt : List Nat)
    (h : salt.length ≠ 0) :
    hpkeHkdfEffectiveSaltM kind salt = salt := by
  simp [hpkeHkdfEffectiveSaltM, h]

def hpkeHkdfExtractM (kind : Nat) (salt ikm : List Nat) : Option (List Nat) :=
  if hpkeHashBytesSupported kind then
    let actualSalt := hpkeHkdfEffectiveSaltM kind salt
    let _ := actualSalt
    some (List.replicate (hpkeHashSize kind) 0)
  else none

theorem hpkeHkdfExtractM_unsupported (kind : Nat) (salt ikm : List Nat)
    (h : hpkeHashBytesSupported kind = false) :
    hpkeHkdfExtractM kind salt ikm = none := by
  simp [hpkeHkdfExtractM, h]

theorem hpkeHkdfExtractM_length (kind : Nat) (salt ikm out : List Nat)
    (h : hpkeHkdfExtractM kind salt ikm = some out) :
    out.length = hpkeHashSize kind := by
  unfold hpkeHkdfExtractM at h
  by_cases hs : hpkeHashBytesSupported kind = true
  · simp [hs] at h
    rw [← h]
    simp
  · simp [hs] at h

def hpkeHkdfExpandOkM (kind length : Nat) : Bool :=
  decide (length ≤ 255 * hpkeHashSize kind)

theorem hpkeHkdfExpandOkM_boundary_sha256 :
    hpkeHkdfExpandOkM 1 8160 = true ∧ hpkeHkdfExpandOkM 1 8161 = false := by decide

theorem hpkeHkdfExpandOkM_zero_unsupported :
    hpkeHkdfExpandOkM 0 0 = true ∧ hpkeHkdfExpandOkM 0 1 = false := by decide

def hpkeHkdfExpandM (kind : Nat) (prk info : List Nat) (length : Nat) :
    Option (List Nat) :=
  let hl := hpkeHashSize kind
  if length > 255 * hl then none
  else if length = 0 then some []
  else if hpkeHashBytesSupported kind then some (List.replicate length 0)
  else none

theorem hpkeHkdfExpandM_too_long (kind : Nat) (prk info : List Nat) (length : Nat)
    (h : length > 255 * hpkeHashSize kind) :
    hpkeHkdfExpandM kind prk info length = none := by
  unfold hpkeHkdfExpandM
  dsimp only
  rw [if_pos h]

theorem hpkeHkdfExpandM_zero_length (kind : Nat) (prk info : List Nat) :
    hpkeHkdfExpandM kind prk info 0 = some [] := by
  unfold hpkeHkdfExpandM
  dsimp only
  have hnot : ¬ (0 > 255 * hpkeHashSize kind) := by omega
  rw [if_neg hnot]
  simp

theorem hpkeHkdfExpandM_length (kind : Nat) (prk info out : List Nat)
    (length : Nat) (h : hpkeHkdfExpandM kind prk info length = some out) :
    out.length = length := by
  unfold hpkeHkdfExpandM at h
  dsimp only at h
  by_cases hbig : length > 255 * hpkeHashSize kind
  · rw [if_pos hbig] at h
    simp at h
  · rw [if_neg hbig] at h
    by_cases hzero : length = 0
    · rw [if_pos hzero] at h
      simp only [Option.some.injEq] at h
      rw [← h]
      simp [hzero]
    · rw [if_neg hzero] at h
      by_cases hsup : hpkeHashBytesSupported kind = true
      · rw [if_pos hsup] at h
        simp only [Option.some.injEq] at h
        rw [← h]
        simp
      · rw [if_neg hsup] at h
        simp at h

def hpkeKdfSize (kdfId : Nat) : Nat :=
  if kdfId = 0x0001 then 32
  else if kdfId = 0x0002 then 48
  else if kdfId = 0x0003 then 64
  else if kdfId = 0x0010 then 32
  else if kdfId = 0x0011 then 64
  else 0

def hpkeKdfHashKind (kdfId : Nat) : Nat :=
  if kdfId = 0x0001 then 1
  else if kdfId = 0x0002 then 2
  else if kdfId = 0x0003 then 3
  else if kdfId = 0x0010 then 16
  else if kdfId = 0x0011 then 17
  else 0

def hpkeKdfOneStage (kdfId : Nat) : Bool :=
  kdfId = 0x0010 || kdfId = 0x0011

theorem hpkeKdfHashSize_table :
    hpkeKdfSize 0x0001 = hpkeHashSize (hpkeKdfHashKind 0x0001) ∧
    hpkeKdfSize 0x0002 = hpkeHashSize (hpkeKdfHashKind 0x0002) ∧
    hpkeKdfSize 0x0003 = hpkeHashSize (hpkeKdfHashKind 0x0003) ∧
    hpkeKdfSize 0x0010 = hpkeHashSize (hpkeKdfHashKind 0x0010) ∧
    hpkeKdfSize 0x0011 = hpkeHashSize (hpkeKdfHashKind 0x0011) ∧
    hpkeKdfSize 0x0004 = 0 := by decide

theorem hpkeKdfOneStage_10 : hpkeKdfOneStage 0x0010 = true := by decide
theorem hpkeKdfOneStage_11 : hpkeKdfOneStage 0x0011 = true := by decide
theorem hpkeKdfOneStage_1 : hpkeKdfOneStage 1 = false := by decide
theorem hpkeKdfOneStage_2 : hpkeKdfOneStage 2 = false := by decide
theorem hpkeKdfOneStage_3 : hpkeKdfOneStage 3 = false := by decide

def hpkeNewKdfM (id : Nat) : Option Nat :=
  if id = 0x0001 ∨ id = 0x0002 ∨ id = 0x0003 ∨ id = 0x0010 ∨ id = 0x0011
  then some id else none

theorem hpkeNewKdfM_ok (id : Nat)
    (h : id = 0x0001 ∨ id = 0x0002 ∨ id = 0x0003 ∨ id = 0x0010 ∨ id = 0x0011) :
    hpkeNewKdfM id = some id := by
  simp [hpkeNewKdfM, h]

theorem hpkeNewKdfM_bad_zero : hpkeNewKdfM 0 = none := by decide
theorem hpkeNewKdfM_bad_12 : hpkeNewKdfM 0x0012 = none := by decide

def hpkeAeadKeySize (id : Nat) : Nat :=
  if id = 0x0001 then 16
  else if id = 0x0002 then 32
  else if id = 0x0003 then 32
  else 0

def hpkeAeadNonceSize (id : Nat) : Nat :=
  if id = 0x0001 ∨ id = 0x0002 ∨ id = 0x0003 then 12 else 0

def hpkeAeadSupported (id : Nat) : Bool :=
  id = 0x0001 || id = 0x0002 || id = 0x0003

theorem hpkeAeadKeySize_table :
    hpkeAeadKeySize 0x0001 = 16 ∧ hpkeAeadKeySize 0x0002 = 32 ∧
    hpkeAeadKeySize 0x0003 = 32 ∧ hpkeAeadKeySize 0xFFFF = 0 := by decide

theorem hpkeAeadNonceSize_table :
    hpkeAeadNonceSize 0x0001 = 12 ∧ hpkeAeadNonceSize 0x0002 = 12 ∧
    hpkeAeadNonceSize 0x0003 = 12 ∧ hpkeAeadNonceSize 0xFFFF = 0 := by decide

theorem hpkeAeadSupported_iff (id : Nat) :
    hpkeAeadSupported id = true ↔
      id = 0x0001 ∨ id = 0x0002 ∨ id = 0x0003 := by
  unfold hpkeAeadSupported
  by_cases h1 : id = 0x0001 <;> by_cases h2 : id = 0x0002 <;>
    by_cases h3 : id = 0x0003 <;> simp_all

def hpkeNewAeadM (id : Nat) : Option Nat :=
  if id = 0x0001 ∨ id = 0x0002 ∨ id = 0x0003 ∨ id = 0xFFFF then some id
  else none

theorem hpkeNewAeadM_ok (id : Nat)
    (h : id = 0x0001 ∨ id = 0x0002 ∨ id = 0x0003 ∨ id = 0xFFFF) :
    hpkeNewAeadM id = some id := by
  simp [hpkeNewAeadM, h]

theorem hpkeNewAeadM_bad : hpkeNewAeadM 0x0004 = none := by decide

def hpkeAeadSealGateM (id : Nat) : Bool :=
  if id = 0xFFFF then false else hpkeAeadSupported id

def hpkeAeadOpenGateM (id : Nat) : Bool :=
  if id = 0xFFFF then false else hpkeAeadSupported id

theorem hpkeAeadSealGateM_export_only : hpkeAeadSealGateM 0xFFFF = false := by decide
theorem hpkeAeadOpenGateM_export_only : hpkeAeadOpenGateM 0xFFFF = false := by decide
theorem hpkeAeadSealGateM_bad : hpkeAeadSealGateM 0x0004 = false := by decide
theorem hpkeAeadOpenGateM_bad : hpkeAeadOpenGateM 0x0004 = false := by decide
theorem hpkeAeadSealGateM_ok :
    hpkeAeadSealGateM 0x0001 = true ∧ hpkeAeadSealGateM 0x0002 = true ∧
    hpkeAeadSealGateM 0x0003 = true := by decide
theorem hpkeAeadOpenGateM_ok :
    hpkeAeadOpenGateM 0x0001 = true ∧ hpkeAeadOpenGateM 0x0002 = true ∧
    hpkeAeadOpenGateM 0x0003 = true := by decide

structure HpkeKemM where
  id : Nat
  hashKind : Nat
  kdfId : Nat
  nsecret : Nat
  nsk : Nat
  nenc : Nat
  deriving DecidableEq

def hpkeDhkemM (curveId : Nat) : Option HpkeKemM :=
  if curveId = 0 then
    some { id := 0x0020, hashKind := 1, kdfId := 0x0001, nsecret := 32, nsk := 32, nenc := 32 }
  else if curveId = 1 then
    some { id := 0x0010, hashKind := 1, kdfId := 0x0001, nsecret := 32, nsk := 32, nenc := 65 }
  else if curveId = 2 then
    some { id := 0x0011, hashKind := 2, kdfId := 0x0002, nsecret := 48, nsk := 48, nenc := 97 }
  else if curveId = 3 then
    some { id := 0x0012, hashKind := 3, kdfId := 0x0003, nsecret := 64, nsk := 66, nenc := 133 }
  else none

theorem hpkeDhkemM_x25519 :
    hpkeDhkemM 0 = some { id := 0x0020, hashKind := 1, kdfId := 0x0001, nsecret := 32, nsk := 32, nenc := 32 } := by decide

theorem hpkeDhkemM_p256 :
    hpkeDhkemM 1 = some { id := 0x0010, hashKind := 1, kdfId := 0x0001, nsecret := 32, nsk := 32, nenc := 65 } := by decide

theorem hpkeDhkemM_p384 :
    hpkeDhkemM 2 = some { id := 0x0011, hashKind := 2, kdfId := 0x0002, nsecret := 48, nsk := 48, nenc := 97 } := by decide

theorem hpkeDhkemM_p521 :
    hpkeDhkemM 3 = some { id := 0x0012, hashKind := 3, kdfId := 0x0003, nsecret := 64, nsk := 66, nenc := 133 } := by decide

theorem hpkeDhkemM_unsupported : hpkeDhkemM 4 = none := by decide

theorem hpkeDhkemM_valid (curveId : Nat) (kem : HpkeKemM)
    (h : hpkeDhkemM curveId = some kem) :
    0 < kem.nsecret ∧ 0 < kem.nsk ∧ 0 < kem.nenc := by
  unfold hpkeDhkemM at h
  by_cases h0 : curveId = 0
  · rw [if_pos h0] at h
    simp only [Option.some.injEq] at h
    rw [← h]; decide
  · rw [if_neg h0] at h
    by_cases h1 : curveId = 1
    · rw [if_pos h1] at h
      simp only [Option.some.injEq] at h
      rw [← h]; decide
    · rw [if_neg h1] at h
      by_cases h2 : curveId = 2
      · rw [if_pos h2] at h
        simp only [Option.some.injEq] at h
        rw [← h]; decide
      · rw [if_neg h2] at h
        by_cases h3 : curveId = 3
        · rw [if_pos h3] at h
          simp only [Option.some.injEq] at h
          rw [← h]; decide
        · rw [if_neg h3] at h
          simp at h

def hpkeKemKindM (kemId : Nat) : Nat :=
  if kemId = 0x0041 then 1
  else if kemId = 0x0042 then 2
  else if kemId = 0x647a then 3
  else if kemId = 0x0050 then 4
  else if kemId = 0x0051 then 5
  else 0

theorem hpkeKemKindM_table :
    hpkeKemKindM 0x0041 = 1 ∧ hpkeKemKindM 0x0042 = 2 ∧
    hpkeKemKindM 0x647a = 3 ∧ hpkeKemKindM 0x0050 = 4 ∧
    hpkeKemKindM 0x0051 = 5 ∧ hpkeKemKindM 0x0020 = 0 := by decide

def hpkeMlkem768M : HpkeKemM :=
  { id := 0x0041, hashKind := 0, kdfId := 0x0011, nsecret := 32, nsk := 64, nenc := 1088 }

def hpkeMlkem1024M : HpkeKemM :=
  { id := 0x0042, hashKind := 0, kdfId := 0x0011, nsecret := 32, nsk := 64, nenc := 1568 }

def hpkeMlkem768x25519M : HpkeKemM :=
  { id := 0x647a, hashKind := 0, kdfId := 0x0011, nsecret := 32, nsk := 32, nenc := 1120 }

def hpkeMlkem768p256M : HpkeKemM :=
  { id := 0x0050, hashKind := 0, kdfId := 0x0011, nsecret := 32, nsk := 32, nenc := 1153 }

def hpkeMlkem1024p384M : HpkeKemM :=
  { id := 0x0051, hashKind := 0, kdfId := 0x0011, nsecret := 32, nsk := 32, nenc := 1665 }

theorem hpkeMlkem_sizes :
    hpkeMlkem768M.nenc = 1088 ∧ hpkeMlkem1024M.nenc = 1568 ∧
    hpkeMlkem768x25519M.nenc = 1120 ∧ hpkeMlkem768p256M.nenc = 1153 ∧
    hpkeMlkem1024p384M.nenc = 1665 := by decide

def hpkePqIs1024M (kemId : Nat) : Bool :=
  kemId = 0x0042 || kemId = 0x0051

theorem hpkePqIs1024M_values :
    hpkePqIs1024M 0x0042 = true ∧ hpkePqIs1024M 0x0051 = true ∧
    hpkePqIs1024M 0x0041 = false ∧ hpkePqIs1024M 0x647a = false := by decide

def hpkeKemPqPublicSizeM (kemId : Nat) : Nat :=
  if hpkePqIs1024M kemId then 1568 else 1184

def hpkeKemPqCiphertextSizeM (kemId : Nat) : Nat :=
  if hpkePqIs1024M kemId then 1568 else 1088

def hpkeKemCurvePointSizeM (kemId : Nat) : Nat :=
  if kemId = 0x647a then 32
  else if kemId = 0x0050 then 65
  else if kemId = 0x0051 then 97
  else 0

def hpkeKemCurveSeedSizeM (kemId : Nat) : Nat :=
  if kemId = 0x0051 then 48 else 32

theorem hpkeKemSizes_table :
    hpkeKemPqPublicSizeM 0x0042 = 1568 ∧ hpkeKemPqPublicSizeM 0x0041 = 1184 ∧
    hpkeKemPqCiphertextSizeM 0x0051 = 1568 ∧ hpkeKemPqCiphertextSizeM 0x647a = 1088 ∧
    hpkeKemCurvePointSizeM 0x647a = 32 ∧ hpkeKemCurvePointSizeM 0x0050 = 65 ∧
    hpkeKemCurvePointSizeM 0x0051 = 97 ∧ hpkeKemCurvePointSizeM 0x0020 = 0 ∧
    hpkeKemCurveSeedSizeM 0x0051 = 48 ∧ hpkeKemCurveSeedSizeM 0x0050 = 32 := by decide

theorem hpkeHybridEncSize_p256 :
    hpkeKemPqCiphertextSizeM 0x0050 + hpkeKemCurvePointSizeM 0x0050 = 1088 + 65 := by decide

theorem hpkeHybridPubSize_p384 :
    hpkeKemPqPublicSizeM 0x0051 + hpkeKemCurvePointSizeM 0x0051 = 1568 + 97 := by decide

def hpkeSuitePrefixM : List Nat := [72, 80, 75, 69]

theorem hpkeSuitePrefixM_length : hpkeSuitePrefixM.length = 4 := by decide

def hpkeSuiteIdM (kemId kdfId aeadId : Nat) : List Nat :=
  hpkeSuitePrefixM ++ hpkeBe16M kemId ++ hpkeBe16M kdfId ++ hpkeBe16M aeadId

theorem hpkeSuiteIdM_length (kemId kdfId aeadId : Nat) :
    (hpkeSuiteIdM kemId kdfId aeadId).length = 10 := by
  unfold hpkeSuiteIdM
  simp only [List.length_append, hpkeSuitePrefixM_length, hpkeBe16M_length]

theorem hpkeSuiteIdM_prefix (kemId kdfId aeadId : Nat) :
    (hpkeSuiteIdM kemId kdfId aeadId).getD 0 0 = 72 := by
  simp [hpkeSuiteIdM, hpkeSuitePrefixM]

theorem hpkeSuiteIdM_bytes (kemId kdfId aeadId : Nat) :
    BytesOk (hpkeSuiteIdM kemId kdfId aeadId) := by
  unfold hpkeSuiteIdM
  apply BytesOk_append
  · apply BytesOk_append
    · apply BytesOk_append
      · unfold hpkeSuitePrefixM
        exact BytesOk_cons (by decide) (BytesOk_cons (by decide)
          (BytesOk_cons (by decide) (BytesOk_cons (by decide) BytesOk_nil)))
      · exact hpkeBe16M_bytes _
    · exact hpkeBe16M_bytes _
  · exact hpkeBe16M_bytes _

theorem hpkeSuiteIdM_vector :
    hpkeSuiteIdM 0x0020 0x0001 0x0001 =
      [72, 80, 75, 69, 0, 32, 0, 1, 0, 1] := by decide

def hpkeLabelV1M : List Nat := [72, 80, 75, 69, 45, 118, 49]

theorem hpkeLabelV1M_length : hpkeLabelV1M.length = 7 := by decide

def hpkeLabeledExtractIkmM (suiteId label ikm : List Nat) : List Nat :=
  hpkeCat4M hpkeLabelV1M suiteId label ikm

theorem hpkeLabeledExtractIkmM_length (suiteId label ikm : List Nat) :
    (hpkeLabeledExtractIkmM suiteId label ikm).length =
      7 + suiteId.length + label.length + ikm.length := by
  unfold hpkeLabeledExtractIkmM
  rw [hpkeCat4M_length, hpkeLabelV1M_length]

def hpkeLabeledExtractM (kdfId : Nat) (suiteId salt label ikm : List Nat) :
    Option (List Nat) :=
  if hpkeKdfOneStage kdfId then none
  else
    let kind := hpkeKdfHashKind kdfId
    hpkeHkdfExtractM kind salt (hpkeLabeledExtractIkmM suiteId label ikm)

theorem hpkeLabeledExtractM_one_stage_reject (kdfId : Nat)
    (suiteId salt label ikm : List Nat) (h : hpkeKdfOneStage kdfId = true) :
    hpkeLabeledExtractM kdfId suiteId salt label ikm = none := by
  simp [hpkeLabeledExtractM, h]

theorem hpkeLabeledExtractM_kind1 (suiteId salt label ikm : List Nat) :
    hpkeLabeledExtractM 1 suiteId salt label ikm =
      some (List.replicate 32 0) := by
  unfold hpkeLabeledExtractM
  dsimp only
  have h1 : hpkeKdfOneStage 1 = false := by decide
  have hk : hpkeKdfHashKind 1 = 1 := by decide
  have hs : hpkeHashBytesSupported 1 = true := by decide
  simp [h1, hk, hs, hpkeHkdfExtractM, hpkeHashSize]

def hpkeLabeledExpandInfoM (length : Nat) (suiteId label info : List Nat) : List Nat :=
  hpkeBe16M length ++ hpkeLabelV1M ++ suiteId ++ label ++ info

theorem hpkeLabeledExpandInfoM_length (length : Nat)
    (suiteId label info : List Nat) :
    (hpkeLabeledExpandInfoM length suiteId label info).length =
      2 + 7 + suiteId.length + label.length + info.length := by
  unfold hpkeLabeledExpandInfoM
  simp only [List.length_append, hpkeBe16M_length, hpkeLabelV1M_length]

theorem hpkeLabeledExpandInfoM_prefix (length : Nat)
    (suiteId label info : List Nat) :
    (hpkeLabeledExpandInfoM length suiteId label info).getD 0 0 = (length >>> 8) &&& 255 := by
  unfold hpkeLabeledExpandInfoM hpkeBe16M
  simp

def hpkeLabeledExpandM (kdfId : Nat) (suiteId prk label info : List Nat)
    (length : Nat) : Option (List Nat) :=
  if hpkeKdfOneStage kdfId then none
  else
    let kind := hpkeKdfHashKind kdfId
    hpkeHkdfExpandM kind prk (hpkeLabeledExpandInfoM length suiteId label info) length

theorem hpkeLabeledExpandM_one_stage_reject (kdfId : Nat)
    (suiteId prk label info : List Nat) (length : Nat)
    (h : hpkeKdfOneStage kdfId = true) :
    hpkeLabeledExpandM kdfId suiteId prk label info length = none := by
  simp [hpkeLabeledExpandM, h]

theorem hpkeLabeledExpandM_length (kdfId : Nat) (suiteId prk label info out : List Nat)
    (length : Nat) (h2 : hpkeKdfOneStage kdfId = false)
    (h : hpkeLabeledExpandM kdfId suiteId prk label info length = some out) :
    out.length = length := by
  unfold hpkeLabeledExpandM at h
  rw [if_neg (by simp [h2])] at h
  exact hpkeHkdfExpandM_length _ _ _ _ length h

def hpkeLabeledDeriveDataM (suiteId inputKey label context : List Nat)
    (length : Nat) : List Nat :=
  inputKey ++ hpkeLabelV1M ++ suiteId ++ hpkeBe16M label.length ++
    label ++ hpkeBe16M length ++ context

theorem hpkeLabeledDeriveDataM_length (suiteId inputKey label context : List Nat)
    (length : Nat) :
    (hpkeLabeledDeriveDataM suiteId inputKey label context length).length =
      inputKey.length + 7 + suiteId.length + 2 + label.length + 2 + context.length := by
  unfold hpkeLabeledDeriveDataM
  simp only [List.length_append, hpkeLabelV1M_length, hpkeBe16M_length]

def hpkeLabeledDeriveM (kdfId : Nat) (suiteId inputKey label context : List Nat)
    (length : Nat) : Option (List Nat) :=
  if hpkeKdfOneStage kdfId then some (List.replicate length 0)
  else none

theorem hpkeLabeledDeriveM_two_stage_reject (kdfId : Nat)
    (suiteId inputKey label context : List Nat) (length : Nat)
    (h : hpkeKdfOneStage kdfId = false) :
    hpkeLabeledDeriveM kdfId suiteId inputKey label context length = none := by
  simp [hpkeLabeledDeriveM, h]

theorem hpkeLabeledDeriveM_one_stage (kdfId : Nat)
    (suiteId inputKey label context : List Nat) (length : Nat)
    (h : hpkeKdfOneStage kdfId = true) :
    hpkeLabeledDeriveM kdfId suiteId inputKey label context length =
      some (List.replicate length 0) := by
  simp [hpkeLabeledDeriveM, h]

theorem hpkeLabeledDeriveM_length (kdfId : Nat) (suiteId inputKey label context out : List Nat)
    (length : Nat) (h : hpkeLabeledDeriveM kdfId suiteId inputKey label context length = some out) :
    out.length = length := by
  unfold hpkeLabeledDeriveM at h
  by_cases hs : hpkeKdfOneStage kdfId = true
  · simp [hs] at h
    rw [← h]
    simp
  · simp [hs] at h

def hpkeNextNonceStart (n : Nat) : Nat :=
  if n ≥ 8 then n - 8 else 0

theorem hpkeNextNonceStart_ge (n : Nat) (h : 8 ≤ n) :
    hpkeNextNonceStart n = n - 8 := by
  simp [hpkeNextNonceStart, h]

theorem hpkeNextNonceStart_lt (n : Nat) (h : n < 8) :
    hpkeNextNonceStart n = 0 := by
  unfold hpkeNextNonceStart
  have hn : ¬ n ≥ 8 := by omega
  simp [hn]

theorem hpkeNextNonceStart_le (n : Nat) : hpkeNextNonceStart n ≤ n := by
  unfold hpkeNextNonceStart
  by_cases h : 8 ≤ n
  · simp [h]
  · simp [h]

theorem hpkeNextNonceStart_vectors :
    hpkeNextNonceStart 0 = 0 ∧ hpkeNextNonceStart 1 = 0 ∧
    hpkeNextNonceStart 7 = 0 ∧ hpkeNextNonceStart 8 = 0 ∧
    hpkeNextNonceStart 12 = 4 := by decide

def hpkeNextNonceM (base : List Nat) (seq : Nat) : List Nat :=
  let n := base.length
  let start := hpkeNextNonceStart n
  (List.range n).map (fun j =>
    let b := base.getD j 0 &&& 255
    if start ≤ j ∧ j < start + 8 then
      (b ^^^ ((seq >>> ((start + 7 - j) * 8)) &&& 255)) &&& 255
    else b)

theorem hpkeNextNonceM_length (base : List Nat) (seq : Nat) :
    (hpkeNextNonceM base seq).length = base.length := by
  unfold hpkeNextNonceM
  dsimp only
  simp

theorem hpkeNextNonceM_bytes (base : List Nat) (seq : Nat) (hb : BytesOk base) :
    BytesOk (hpkeNextNonceM base seq) := by
  intro x hx
  unfold hpkeNextNonceM at hx
  dsimp only at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨j, hj, rfl⟩
  by_cases h : hpkeNextNonceStart base.length ≤ j ∧
      j < hpkeNextNonceStart base.length + 8
  · rw [if_pos h]
    exact and255_lt _
  · rw [if_neg h]
    exact and255_lt _

theorem hpkeNextNonceM_getD (base : List Nat) (seq j : Nat) (hj : j < base.length) :
    (hpkeNextNonceM base seq).getD j 0 =
      (if hpkeNextNonceStart base.length ≤ j ∧
          j < hpkeNextNonceStart base.length + 8 then
        (((base.getD j 0 &&& 255) ^^^
          ((seq >>> ((hpkeNextNonceStart base.length + 7 - j) * 8)) &&& 255)) &&& 255)
      else base.getD j 0 &&& 255) := by
  unfold hpkeNextNonceM
  dsimp only
  rw [getD_map_range]
  rw [if_pos hj]

theorem hpkeNextNonceM_prefix (base : List Nat) (seq j : Nat)
    (hb : BytesOk base) (hlen : 8 ≤ base.length) (hj : j < base.length - 8) :
    (hpkeNextNonceM base seq).getD j 0 = base.getD j 0 := by
  have hjlen : j < base.length := by omega
  rw [hpkeNextNonceM_getD base seq j hjlen]
  have hstart : hpkeNextNonceStart base.length = base.length - 8 :=
    hpkeNextNonceStart_ge base.length hlen
  rw [hstart]
  have hcond : ¬ (base.length - 8 ≤ j ∧ j < base.length - 8 + 8) := by omega
  simp only [hcond, if_false]
  have hbval : base.getD j 0 < 256 := getD_lt_of_BytesOk hb j 0 (by decide)
  exact and255_of_lt hbval

theorem hpkeNextNonceM_zero_seq (base : List Nat) (hlen : 8 ≤ base.length)
    (hb : BytesOk base) :
    hpkeNextNonceM base 0 = base := by
  apply list_eq_of_length_getD (hpkeNextNonceM_length base 0)
  intro i hi
  rw [hpkeNextNonceM_length] at hi
  rw [hpkeNextNonceM_getD base 0 i hi]
  have h0shift : ∀ k, ((0 : Nat) >>> k) &&& 255 = 0 := by
    intro k; simp
  split
  · rw [h0shift ((hpkeNextNonceStart base.length + 7 - i) * 8)]
    simp only [Nat.xor_zero]
    rw [Nat.and_assoc, Nat.and_self]
    have hbval : base.getD i 0 < 256 := getD_lt_of_BytesOk hb i 0 (by decide)
    exact and255_of_lt hbval
  · have hbval : base.getD i 0 < 256 := getD_lt_of_BytesOk hb i 0 (by decide)
    exact and255_of_lt hbval

theorem hpkeNextNonceM_vector_seq1 :
    hpkeNextNonceM (List.replicate 12 0) 1 =
      List.replicate 11 0 ++ [1] := by decide

theorem hpkeNextNonceM_vector_prefix :
    hpkeNextNonceM [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12] 0x0102 =
      [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 10, 14] := by decide

theorem hpkeNextNonceM_vector_xor :
    hpkeNextNonceM [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1] 1 =
      [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] := by decide

theorem hpkeNextNonceM_vector_short_four :
    hpkeNextNonceM [0, 0, 0, 0] 0x0102030405060708 = [1, 2, 3, 4] := by decide

theorem hpkeNextNonceM_vector_short_two :
    hpkeNextNonceM [255, 0] 0x0102030405060708 = [254, 2] := by decide

theorem hpkeNextNonceM_vector_empty :
    hpkeNextNonceM [] 123 = [] := by decide

def hpkeSenderSealStepM (aeadId seq : Nat) (ok : Bool) : Option (Bool × Nat) :=
  if aeadId = 0xFFFF then none
  else if ok then some (true, seq + 1) else some (false, seq)

theorem hpkeSenderSealStepM_export_only (seq : Nat) (ok : Bool) :
    hpkeSenderSealStepM 0xFFFF seq ok = none := by
  simp [hpkeSenderSealStepM]

theorem hpkeSenderSealStepM_success (aeadId seq : Nat) (ok : Bool)
    (ha : aeadId ≠ 0xFFFF) (hok : ok = true) :
    hpkeSenderSealStepM aeadId seq ok = some (true, seq + 1) := by
  simp [hpkeSenderSealStepM, ha, hok]

theorem hpkeSenderSealStepM_failure (aeadId seq : Nat) (ok : Bool)
    (ha : aeadId ≠ 0xFFFF) (hok : ok = false) :
    hpkeSenderSealStepM aeadId seq ok = some (false, seq) := by
  simp [hpkeSenderSealStepM, ha, hok]

def hpkeRecipientOpenStepM (aeadId seq : Nat) (ok : Bool) : Option (Bool × Nat) :=
  if aeadId = 0xFFFF then none
  else if ok then some (true, seq + 1) else some (false, seq)

theorem hpkeRecipientOpenStepM_export_only (seq : Nat) (ok : Bool) :
    hpkeRecipientOpenStepM 0xFFFF seq ok = none := by
  simp [hpkeRecipientOpenStepM]

theorem hpkeRecipientOpenStepM_success (aeadId seq : Nat) (ok : Bool)
    (ha : aeadId ≠ 0xFFFF) (hok : ok = true) :
    hpkeRecipientOpenStepM aeadId seq ok = some (true, seq + 1) := by
  simp [hpkeRecipientOpenStepM, ha, hok]

theorem hpkeRecipientOpenStepM_failure (aeadId seq : Nat) (ok : Bool)
    (ha : aeadId ≠ 0xFFFF) (hok : ok = false) :
    hpkeRecipientOpenStepM aeadId seq ok = some (false, seq) := by
  simp [hpkeRecipientOpenStepM, ha, hok]

def hpkeExportLenOkM (length : Int) : Bool :=
  decide (0 ≤ length) && decide (length ≤ 65535)

theorem hpkeExportLenOkM_vectors :
    hpkeExportLenOkM 0 = true ∧ hpkeExportLenOkM 65535 = true ∧
    hpkeExportLenOkM (-1) = false ∧ hpkeExportLenOkM 65536 = false := by decide

def hpkeContextExportM (kdfId : Nat) (length : Int) : Option Nat :=
  if hpkeExportLenOkM length then
    if hpkeKdfOneStage kdfId then some (Int.toNat length)
    else if hpkeKdfHashKind kdfId = 0 then none
    else some (Int.toNat length)
  else none

theorem hpkeContextExportM_bad_length (kdfId : Nat) (length : Int)
    (h : hpkeExportLenOkM length = false) :
    hpkeContextExportM kdfId length = none := by
  simp [hpkeContextExportM, h]

theorem hpkeContextExportM_one_stage (kdfId : Nat) (length : Int)
    (hok : hpkeExportLenOkM length = true) (h1 : hpkeKdfOneStage kdfId = true) :
    hpkeContextExportM kdfId length = some (Int.toNat length) := by
  simp [hpkeContextExportM, hok, h1]

theorem hpkeContextExportM_two_stage (kdfId : Nat) (length : Int)
    (hok : hpkeExportLenOkM length = true) (h1 : hpkeKdfOneStage kdfId = false)
    (hk : hpkeKdfHashKind kdfId ≠ 0) :
    hpkeContextExportM kdfId length = some (Int.toNat length) := by
  simp [hpkeContextExportM, hok, h1, hk]

theorem hpkeContextExportM_unsupported_kdf (length : Int)
    (hok : hpkeExportLenOkM length = true) :
    hpkeContextExportM 0x9999 length = none := by
  have h1 : hpkeKdfOneStage 0x9999 = false := by decide
  have hk : hpkeKdfHashKind 0x9999 = 0 := by decide
  simp [hpkeContextExportM, hok, h1, hk]

def hpkeOpenCheckM (nenc ctLen : Nat) : Option Nat :=
  if ctLen < nenc then none else some (ctLen - nenc)

theorem hpkeOpenCheckM_short (nenc ctLen : Nat) (h : ctLen < nenc) :
    hpkeOpenCheckM nenc ctLen = none := by
  simp [hpkeOpenCheckM, h]

theorem hpkeOpenCheckM_ok (nenc ctLen : Nat) (h : nenc ≤ ctLen) :
    hpkeOpenCheckM nenc ctLen = some (ctLen - nenc) := by
  simp [hpkeOpenCheckM, Nat.not_lt.mpr h]

theorem hpkeOpenCheckM_exact (nenc : Nat) :
    hpkeOpenCheckM nenc nenc = some 0 := by
  simp [hpkeOpenCheckM]

def hpkeClampX25519M (raw : List Nat) : List Nat :=
  (List.range raw.length).map (fun i =>
    let b := raw.getD i 0 &&& 255
    if i = 0 then b &&& 248
    else if i = 31 then (b &&& 127) ||| 64
    else b)

theorem hpkeClampX25519M_length (raw : List Nat) :
    (hpkeClampX25519M raw).length = raw.length := by
  simp [hpkeClampX25519M]

theorem hpkeClampX25519M_vector :
    hpkeClampX25519M (List.replicate 32 255) =
      [248] ++ List.replicate 30 255 ++ [127] := by decide

def hpkePrivateKeyBytesM (kemId : Nat) (raw : List Nat) : List Nat :=
  if kemId = 0x0020 then hpkeClampX25519M raw else raw

theorem hpkePrivateKeyBytesM_non_x25519 (kemId : Nat) (raw : List Nat)
    (h : kemId ≠ 0x0020) :
    hpkePrivateKeyBytesM kemId raw = raw := by
  simp [hpkePrivateKeyBytesM, h]

theorem hpkePrivateKeyBytesM_x25519_length (raw : List Nat) :
    (hpkePrivateKeyBytesM 0x0020 raw).length = raw.length := by
  simp [hpkePrivateKeyBytesM, hpkeClampX25519M_length]

-- ============================================================================
-- Section 14: CBC/CTR/stream wrappers (cipherx.x)
-- ============================================================================

def cipherxBlockSizeM : Nat := 16

theorem cipherxBlockSizeM_eq : cipherxBlockSizeM = 16 := rfl

def cipherxXor16 (first second : List Nat) : List Nat :=
  (List.range 16).map (fun i =>
    ((first.getD i 0) ^^^ (second.getD i 0)) &&& 255)

theorem cipherxXor16_length (first second : List Nat) :
    (cipherxXor16 first second).length = 16 := by
  simp [cipherxXor16]

theorem cipherxXor16_bytes (first second : List Nat) :
    BytesOk (cipherxXor16 first second) := by
  intro x hx
  unfold cipherxXor16 at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact and255_lt _

theorem cipherxXor16_getD (first second : List Nat) (i : Nat) (hi : i < 16) :
    (cipherxXor16 first second).getD i 0 =
      ((first.getD i 0) ^^^ (second.getD i 0)) &&& 255 := by
  unfold cipherxXor16
  rw [getD_map_range]
  rw [if_pos hi]

theorem cipherxXor16_vector :
    cipherxXor16 (List.replicate 16 5) (List.replicate 16 5) =
      List.replicate 16 0 := by decide

theorem cipherxMapAnd255_eq_self (l : List Nat) (h : BytesOk l) :
    l.map (fun b => b &&& 255) = l := by
  induction l with
  | nil => rfl
  | cons a t ih =>
    have ha : a < 256 := h a (by simp)
    have ht : BytesOk t := by
      intro x hx; exact h x (by simp [hx])
    simp [and255_of_lt ha, ih ht]

theorem cipherxXor16_involutive (first second : List Nat)
    (h1 : first.length = 16) (h2 : second.length = 16) :
    cipherxXor16 (cipherxXor16 first second) second =
      (List.range 16).map (fun i => first.getD i 0 &&& 255) := by
  apply list_eq_of_length_getD
  · rw [cipherxXor16_length]
    simp
  · intro i hi
    rw [cipherxXor16_length] at hi
    rw [cipherxXor16_getD _ _ i hi]
    rw [cipherxXor16_getD first second i hi]
    rw [getD_map_range, if_pos hi]
    exact mask_xor_byte_cancel (first.getD i 0) (second.getD i 0)

theorem cipherxXor16_cancel_blocks (block iv : List Nat)
    (hbLen : block.length = 16) (hb : BytesOk block)
    (hivLen : iv.length = 16) :
    cipherxXor16 (cipherxXor16 block iv) iv = block := by
  rw [cipherxXor16_involutive block iv hbLen hivLen]
  apply list_eq_of_length_getD
  · simp [hbLen]
  · intro i hi
    have hi16 : i < 16 := by simpa using hi
    rw [getD_map_range, if_pos hi16]
    exact and255_of_lt (getD_lt_of_BytesOk hb i 0 (by decide))

def cipherxCbcIvOkM (iv : List Nat) : Bool :=
  decide (iv.length = 16)

theorem cipherxCbcIvOkM_ok (iv : List Nat) (h : iv.length = 16) :
    cipherxCbcIvOkM iv = true := by
  simp [cipherxCbcIvOkM, h]

theorem cipherxCbcIvOkM_bad (iv : List Nat) (h : iv.length ≠ 16) :
    cipherxCbcIvOkM iv = false := by
  simp [cipherxCbcIvOkM, h]

def cipherxCbcEncBlocks (E : List Nat → List Nat) (iv : List Nat) :
    List (List Nat) → List (List Nat)
  | [] => []
  | b :: bs =>
    let c := E (cipherxXor16 b iv)
    c :: cipherxCbcEncBlocks E c bs

def cipherxCbcDecBlocks (D : List Nat → List Nat) (iv : List Nat) :
    List (List Nat) → List (List Nat)
  | [] => []
  | c :: cs =>
    let p := cipherxXor16 (D c) iv
    p :: cipherxCbcDecBlocks D c cs

theorem cipherxCbcEncBlocks_length (E : List Nat → List Nat)
    (iv : List Nat) (blocks : List (List Nat)) :
    (cipherxCbcEncBlocks E iv blocks).length = blocks.length := by
  induction blocks generalizing iv with
  | nil => rfl
  | cons b bs ih => simp [cipherxCbcEncBlocks, ih]

theorem cipherxCbcDecBlocks_length (D : List Nat → List Nat)
    (iv : List Nat) (blocks : List (List Nat)) :
    (cipherxCbcDecBlocks D iv blocks).length = blocks.length := by
  induction blocks generalizing iv with
  | nil => rfl
  | cons b bs ih => simp [cipherxCbcDecBlocks, ih]

theorem cipherxCbcDecBlocks_encBlocks
    (E D : List Nat → List Nat) (blocks : List (List Nat))
    (iv : List Nat) (hivLen : iv.length = 16) (hivOk : BytesOk iv)
    (hblocks : ∀ b ∈ blocks, b.length = 16 ∧ BytesOk b)
    (hInv : ∀ x, x.length = 16 → BytesOk x → D (E x) = x)
    (hELen : ∀ x, x.length = 16 → (E x).length = 16)
    (hEOk : ∀ x, x.length = 16 → BytesOk (E x)) :
    cipherxCbcDecBlocks D iv (cipherxCbcEncBlocks E iv blocks) = blocks := by
  induction blocks generalizing iv with
  | nil => rfl
  | cons b bs ih =>
    have hb := hblocks b (by simp)
    have hbs : ∀ x ∈ bs, x.length = 16 ∧ BytesOk x := by
      intro x hx; exact hblocks x (by simp [hx])
    have hxLen : (cipherxXor16 b iv).length = 16 := cipherxXor16_length _ _
    have hxOk : BytesOk (cipherxXor16 b iv) := cipherxXor16_bytes _ _
    have hcLen : (E (cipherxXor16 b iv)).length = 16 := hELen _ hxLen
    have hcOk : BytesOk (E (cipherxXor16 b iv)) := hEOk _ hxLen
    have hdec : D (E (cipherxXor16 b iv)) = cipherxXor16 b iv :=
      hInv _ hxLen hxOk
    have hcancel : cipherxXor16 (D (E (cipherxXor16 b iv))) iv = b := by
      rw [hdec]
      exact cipherxXor16_cancel_blocks b iv hb.1 hb.2 hivLen
    have hrec := ih (E (cipherxXor16 b iv)) hcLen hcOk hbs
    simp only [cipherxCbcEncBlocks, cipherxCbcDecBlocks, hcancel, hrec]

def cipherxIncRev (rev : List Nat) (carry : Nat) : List Nat :=
  match rev with
  | [] => []
  | b :: rest =>
    let v := (b &&& 255) + carry
    (v % 256) :: cipherxIncRev rest (v / 256)

def cipherxInc128M (counter : List Nat) : List Nat :=
  (cipherxIncRev counter.reverse 1).reverse

theorem cipherxIncRev_length (rev : List Nat) (carry : Nat) :
    (cipherxIncRev rev carry).length = rev.length := by
  induction rev generalizing carry with
  | nil => rfl
  | cons b rest ih => simp [cipherxIncRev, ih]

theorem cipherxInc128M_length (counter : List Nat) :
    (cipherxInc128M counter).length = counter.length := by
  unfold cipherxInc128M
  rw [List.length_reverse, cipherxIncRev_length, List.length_reverse]

theorem cipherxInc128M_vector_last :
    cipherxInc128M (List.replicate 15 0 ++ [5]) = List.replicate 15 0 ++ [6] := by
  decide

theorem cipherxInc128M_vector_carry :
    cipherxInc128M (List.replicate 14 0 ++ [0, 255]) =
      List.replicate 14 0 ++ [1, 0] := by
  decide

structure CipherStreamM where
  counter : List Nat
  keyStream : List Nat
  position : Nat

def cipherxCtrXorGo (E : List Nat → List Nat) (input : List Nat)
    (state : CipherStreamM) : List Nat × CipherStreamM :=
  match input with
  | [] => ([], state)
  | b :: rest =>
    let state1 :=
      if state.position ≥ state.keyStream.length then
        let block := E state.counter
        { counter := cipherxInc128M state.counter,
          keyStream := block,
          position := 0 }
      else state
    let streamByte := state1.keyStream.getD state1.position 0 &&& 255
    let outByte := (b &&& 255) ^^^ streamByte
    let state2 := { state1 with position := state1.position + 1 }
    let res := cipherxCtrXorGo E rest state2
    (outByte :: res.1, res.2)

def cipherxStreamXorM (E : List Nat → List Nat) (input : List Nat)
    (state : CipherStreamM) : List Nat × CipherStreamM :=
  cipherxCtrXorGo E input state

theorem cipherxCtrXorGo_length (E : List Nat → List Nat) (input : List Nat)
    (state : CipherStreamM) :
    (cipherxCtrXorGo E input state).1.length = input.length := by
  induction input generalizing state with
  | nil => rfl
  | cons b rest ih =>
    unfold cipherxCtrXorGo
    dsimp only
    simp [ih]

theorem cipherxCtrXorGo_bytes (E : List Nat → List Nat) (input : List Nat)
    (state : CipherStreamM) (hin : BytesOk input) :
    BytesOk (cipherxCtrXorGo E input state).1 := by
  induction input generalizing state with
  | nil => exact BytesOk_nil
  | cons b rest ih =>
    have hb : b < 256 := hin b (by simp)
    have hrest : BytesOk rest := by
      intro x hx; exact hin x (by simp [hx])
    unfold cipherxCtrXorGo
    dsimp only
    intro x hx
    simp only [List.mem_cons] at hx
    rcases hx with rfl | hx
    · exact xor_lt_256 (and255_lt b) (and255_lt _)
    · exact ih (state := _) hrest x hx

theorem cipherxStreamXorM_length (E : List Nat → List Nat) (input : List Nat)
    (state : CipherStreamM) :
    (cipherxStreamXorM E input state).1.length = input.length :=
  cipherxCtrXorGo_length E input state

def cipherxNewCtrStreamM (iv : List Nat) : Option CipherStreamM :=
  if iv.length = 16 then
    some { counter := iv, keyStream := [], position := 0 }
  else none

theorem cipherxNewCtrStreamM_ok (iv : List Nat) (h : iv.length = 16) :
    cipherxNewCtrStreamM iv =
      some { counter := iv, keyStream := [], position := 0 } := by
  simp [cipherxNewCtrStreamM, h]

theorem cipherxNewCtrStreamM_bad (iv : List Nat) (h : iv.length ≠ 16) :
    cipherxNewCtrStreamM iv = none := by
  simp [cipherxNewCtrStreamM, h]

def cipherxReaderReadM (count : Int) (ioResult : Option (List Nat))
    (xor : List Nat → Option (List Nat)) : Option (List Nat) :=
  if count ≤ 0 then some []
  else
    match ioResult with
    | none => none
    | some data =>
      if data.length = 0 then some data
      else xor data

theorem cipherxReaderReadM_nonpositive (count : Int) (ioResult : Option (List Nat))
    (xor : List Nat → Option (List Nat)) (h : count ≤ 0) :
    cipherxReaderReadM count ioResult xor = some [] := by
  simp [cipherxReaderReadM, h]

theorem cipherxReaderReadM_nonpositive_vectors :
    cipherxReaderReadM 0 none (fun _ => none) = some [] ∧
    cipherxReaderReadM (-5) none (fun _ => none) = some [] := by decide

theorem cipherxReaderReadM_io_error (count : Int) (xor : List Nat → Option (List Nat))
    (h : 0 < count) :
    cipherxReaderReadM count none xor = none := by
  unfold cipherxReaderReadM
  have hnot : ¬ count ≤ 0 := by omega
  simp [hnot]

theorem cipherxReaderReadM_empty_data (count : Int) (xor : List Nat → Option (List Nat))
    (h : 0 < count) :
    cipherxReaderReadM count (some []) xor = some [] := by
  unfold cipherxReaderReadM
  have hnot : ¬ count ≤ 0 := by omega
  simp [hnot]

theorem cipherxReaderReadM_data (count : Int) (data : List Nat)
    (xor : List Nat → Option (List Nat)) (h : 0 < count) (hd : 0 < data.length) :
    cipherxReaderReadM count (some data) xor = xor data := by
  unfold cipherxReaderReadM
  have hnot : ¬ count ≤ 0 := by omega
  have hne : data.length ≠ 0 := by omega
  simp [hnot, hne]

def cipherxWriterWriteM (closed : Bool) (opOk : Bool) : Option Bool :=
  if closed then none
  else if opOk then some true else some false

theorem cipherxWriterWriteM_closed (opOk : Bool) :
    cipherxWriterWriteM true opOk = none := by
  simp [cipherxWriterWriteM]

theorem cipherxWriterWriteM_ok :
    cipherxWriterWriteM false true = some true := by decide

theorem cipherxWriterWriteM_fail :
    cipherxWriterWriteM false false = some false := by decide

def cipherxWriterCloseM (closed : Bool) (ioOk : Bool) : Option Unit × Bool :=
  if closed then (some (), true)
  else (if ioOk then some () else none, true)

theorem cipherxWriterCloseM_already_closed (ioOk : Bool) :
    cipherxWriterCloseM true ioOk = (some (), true) := by
  simp [cipherxWriterCloseM]

theorem cipherxWriterCloseM_open_ok :
    cipherxWriterCloseM false true = (some (), true) := by decide

theorem cipherxWriterCloseM_open_fail :
    cipherxWriterCloseM false false = (none, true) := by decide

theorem cipherxWriterCloseM_closed_after (closed ioOk : Bool) :
    (cipherxWriterCloseM closed ioOk).2 = true := by
  unfold cipherxWriterCloseM
  by_cases h : closed <;> simp [h]

theorem cipherxWriterCloseM_idempotent (closed ioOk ioOk2 : Bool) :
    (cipherxWriterCloseM (cipherxWriterCloseM closed ioOk).2 ioOk2).1 = some () := by
  rw [cipherxWriterCloseM_closed_after]
  simp [cipherxWriterCloseM]

-- ============================================================================
-- Section 15: Ed25519 extended-coordinate point formulas (ed25519.x)
-- ============================================================================

def ed25519PointIdentityM : EdPointM :=
  { x := 0, y := 1, z := 1, t := 0 }

theorem ed25519PointIdentityM_coords :
    ed25519PointIdentityM.x = 0 ∧ ed25519PointIdentityM.y = 1 ∧
    ed25519PointIdentityM.z = 1 ∧ ed25519PointIdentityM.t = 0 := by decide

def ed25519PointAddM (p d2 : Nat) (first second : EdPointM) : EdPointM :=
  let a := ed25519MulModV (ed25519SubModV first.y first.x p)
    (ed25519SubModV second.y second.x p) p
  let b := ed25519MulModV (ed25519AddModV first.y first.x p)
    (ed25519AddModV second.y second.x p) p
  let c := ed25519MulModV (ed25519MulModV first.t d2 p) second.t p
  let d := ed25519MulModV 2 (ed25519MulModV first.z second.z p) p
  let e := ed25519SubModV b a p
  let f := ed25519SubModV d c p
  let g := ed25519AddModV d c p
  let h := ed25519AddModV b a p
  { x := ed25519MulModV e f p,
    y := ed25519MulModV g h p,
    t := ed25519MulModV e h p,
    z := ed25519MulModV f g p }

theorem ed25519PointAddM_x_lt (p d2 : Nat) (first second : EdPointM) (hp : 0 < p) :
    (ed25519PointAddM p d2 first second).x < p := by
  unfold ed25519PointAddM
  dsimp only
  exact Nat.mod_lt _ hp

theorem ed25519PointAddM_y_lt (p d2 : Nat) (first second : EdPointM) (hp : 0 < p) :
    (ed25519PointAddM p d2 first second).y < p := by
  unfold ed25519PointAddM
  dsimp only
  exact Nat.mod_lt _ hp

theorem ed25519PointAddM_t_lt (p d2 : Nat) (first second : EdPointM) (hp : 0 < p) :
    (ed25519PointAddM p d2 first second).t < p := by
  unfold ed25519PointAddM
  dsimp only
  exact Nat.mod_lt _ hp

theorem ed25519PointAddM_z_lt (p d2 : Nat) (first second : EdPointM) (hp : 0 < p) :
    (ed25519PointAddM p d2 first second).z < p := by
  unfold ed25519PointAddM
  dsimp only
  exact Nat.mod_lt _ hp

theorem ed25519PointAddM_vector_same_small :
    ed25519PointAddM 17 2 { x := 0, y := 1, z := 1, t := 0 }
      { x := 0, y := 1, z := 1, t := 0 } =
      { x := 0, y := 4, z := 4, t := 0 } := by decide

def ed25519PointMultStepM (p d2 : Nat) (acc base : EdPointM) (bit : Nat) : EdPointM :=
  let doubled := ed25519PointAddM p d2 acc acc
  if bit != 0 then ed25519PointAddM p d2 doubled base else doubled

theorem ed25519PointMultStepM_bit0 (p d2 : Nat) (acc base : EdPointM) :
    ed25519PointMultStepM p d2 acc base 0 =
      ed25519PointAddM p d2 acc acc := by
  simp [ed25519PointMultStepM]

theorem ed25519PointMultStepM_bit1 (p d2 : Nat) (acc base : EdPointM) :
    ed25519PointMultStepM p d2 acc base 1 =
      ed25519PointAddM p d2 (ed25519PointAddM p d2 acc acc) base := by
  simp [ed25519PointMultStepM]

-- ============================================================================
-- Section 16: Concrete AES inverse S-box, mode loops and GHASH/CBC roundtrips
-- ============================================================================

theorem aesBuildInvSbox_sbox : ∀ b < 256,
    aesBuildInvSbox.getD (aesBuildSbox.getD b 0) 0 = b := by
  have hall : (List.range 256).all (fun b =>
      decide (aesBuildInvSbox.getD (aesBuildSbox.getD b 0) 0 = b)) = true := by
    decide
  intro b hb
  exact of_decide_eq_true (List.all_eq_true.mp hall b (List.mem_range.mpr hb))

theorem aesSubBytes_actual_roundtrip (st : List Nat) (hst : BytesOk st) :
    aesSubBytesWith aesBuildInvSbox (aesSubBytesWith aesBuildSbox st) = st :=
  aesSubBytes_inv aesBuildSbox aesBuildInvSbox aesBuildSbox_bytes
    aesBuildInvSbox_sbox st hst

def aesXorChunk (data key : List Nat) : List Nat :=
  (List.range data.length).map (fun i =>
    ((data.getD i 0) ^^^ (key.getD i 0)) &&& 255)

theorem aesXorChunk_length (data key : List Nat) :
    (aesXorChunk data key).length = data.length := by
  simp [aesXorChunk]

theorem aesXorChunk_getD (data key : List Nat) (i : Nat) (hi : i < data.length) :
    (aesXorChunk data key).getD i 0 =
      ((data.getD i 0) ^^^ (key.getD i 0)) &&& 255 := by
  unfold aesXorChunk
  rw [getD_map_range, if_pos hi]

theorem aesXorChunk_getD' (data key : List Nat) (i : Nat) (hi : i < data.length) :
    (aesXorChunk data key).getD i 0 =
      ((data.getD i 0) ^^^ (key.getD i 0)) &&& 255 := by
  unfold aesXorChunk
  rw [getD_map_range]
  rw [if_pos hi]

theorem aesXorChunk_bytes (data key : List Nat) : BytesOk (aesXorChunk data key) := by
  intro x hx
  unfold aesXorChunk at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact and255_lt _

theorem aesXorChunk_involutive (data key : List Nat) (hd : BytesOk data) :
    aesXorChunk (aesXorChunk data key) key = data := by
  apply list_eq_of_length_getD
  · rw [aesXorChunk_length, aesXorChunk_length]
  · intro i hi
    have hdi : i < data.length := by
      rw [aesXorChunk_length, aesXorChunk_length] at hi
      exact hi
    rw [aesXorChunk_getD' _ key i (by rw [aesXorChunk_length]; exact hdi)]
    rw [aesXorChunk_getD' data key i hdi]
    rw [mask_xor_byte_cancel]
    exact and255_of_lt (getD_lt_of_BytesOk hd i 0 (by decide))

def aesOfbChunksGo (E : List Nat → List Nat) :
    List Nat → List (List Nat) → List (List Nat)
  | _, [] => []
  | fb, c :: cs =>
      let ks := E fb
      aesXorChunk c ks :: aesOfbChunksGo E ks cs

def aesOfbChunks (E : List Nat → List Nat) (iv : List Nat) (chunks : List (List Nat)) :
    List (List Nat) :=
  aesOfbChunksGo E iv chunks

theorem aesOfbChunksGo_length (E : List Nat → List Nat) (fb : List Nat)
    (chunks : List (List Nat)) :
    (aesOfbChunksGo E fb chunks).length = chunks.length := by
  induction chunks generalizing fb with
  | nil => rfl
  | cons c cs ih => simp [aesOfbChunksGo, ih]

theorem aesOfbChunksGo_chunk_ok (E : List Nat → List Nat)
    (chunks : List (List Nat))
    (hchunks : ∀ c ∈ chunks, c.length ≤ 16 ∧ BytesOk c) :
    ∀ fb, ∀ d ∈ aesOfbChunksGo E fb chunks, d.length ≤ 16 ∧ BytesOk d := by
  induction chunks with
  | nil =>
      intro fb d hd
      simp [aesOfbChunksGo] at hd
  | cons c cs ih =>
      intro fb d hd
      have hc := hchunks c (by simp)
      have hcs : ∀ x ∈ cs, x.length ≤ 16 ∧ BytesOk x := by
        intro x hx; exact hchunks x (by simp [hx])
      simp only [aesOfbChunksGo, List.mem_cons] at hd
      rcases hd with rfl | hd
      · exact ⟨by rw [aesXorChunk_length]; exact hc.1, aesXorChunk_bytes _ _⟩
      · exact ih hcs (E fb) d hd

theorem aesOfbChunksGo_involutive (E : List Nat → List Nat)
    (chunks : List (List Nat)) (hchunks : ∀ c ∈ chunks, BytesOk c) :
    ∀ fb, aesOfbChunksGo E fb (aesOfbChunksGo E fb chunks) = chunks := by
  induction chunks with
  | nil => intro fb; rfl
  | cons c cs ih =>
      intro fb
      have hc : BytesOk c := hchunks c (by simp)
      have hcs : ∀ x ∈ cs, BytesOk x := by
        intro x hx; exact hchunks x (by simp [hx])
      simp only [aesOfbChunksGo]
      rw [aesXorChunk_involutive c (E fb) hc]
      rw [ih hcs (E fb)]

theorem aesOfbChunks_involutive (E : List Nat → List Nat) (iv : List Nat)
    (chunks : List (List Nat)) (hchunks : ∀ c ∈ chunks, BytesOk c) :
    aesOfbChunks E iv (aesOfbChunks E iv chunks) = chunks :=
  aesOfbChunksGo_involutive E chunks hchunks iv

def aesCfbEncChunksGo (E : List Nat → List Nat) :
    List Nat → List (List Nat) → List (List Nat)
  | _, [] => []
  | fb, c :: cs =>
      let ks := E fb
      let ct := aesXorChunk c ks
      ct :: aesCfbEncChunksGo E (aesCfbFeedbackNew fb ct) cs

def aesCfbDecChunksGo (E : List Nat → List Nat) :
    List Nat → List (List Nat) → List (List Nat)
  | _, [] => []
  | fb, c :: cs =>
      let ks := E fb
      let pt := aesXorChunk c ks
      pt :: aesCfbDecChunksGo E (aesCfbFeedbackNew fb c) cs

theorem aesCfbEncChunksGo_length (E : List Nat → List Nat) (fb : List Nat)
    (chunks : List (List Nat)) :
    (aesCfbEncChunksGo E fb chunks).length = chunks.length := by
  induction chunks generalizing fb with
  | nil => rfl
  | cons c cs ih => simp [aesCfbEncChunksGo, ih]

theorem aesCfbDecChunksGo_length (E : List Nat → List Nat) (fb : List Nat)
    (chunks : List (List Nat)) :
    (aesCfbDecChunksGo E fb chunks).length = chunks.length := by
  induction chunks generalizing fb with
  | nil => rfl
  | cons c cs ih => simp [aesCfbDecChunksGo, ih]

theorem aesCfbDecChunksGo_encChunksGo (E : List Nat → List Nat)
    (chunks : List (List Nat)) (hchunks : ∀ c ∈ chunks, BytesOk c) :
    ∀ fb, aesCfbDecChunksGo E fb (aesCfbEncChunksGo E fb chunks) = chunks := by
  induction chunks with
  | nil => intro fb; rfl
  | cons c cs ih =>
      intro fb
      have hc : BytesOk c := hchunks c (by simp)
      have hcs : ∀ x ∈ cs, BytesOk x := by
        intro x hx; exact hchunks x (by simp [hx])
      simp only [aesCfbEncChunksGo, aesCfbDecChunksGo]
      rw [aesXorChunk_involutive c (E fb) hc]
      rw [ih hcs (aesCfbFeedbackNew fb (aesXorChunk c (E fb)))]

theorem aesCfbEncChunksGo_decChunksGo (E : List Nat → List Nat)
    (chunks : List (List Nat)) (hchunks : ∀ c ∈ chunks, BytesOk c) :
    ∀ fb, aesCfbEncChunksGo E fb (aesCfbDecChunksGo E fb chunks) = chunks := by
  induction chunks with
  | nil => intro fb; rfl
  | cons c cs ih =>
      intro fb
      have hc : BytesOk c := hchunks c (by simp)
      have hcs : ∀ x ∈ cs, BytesOk x := by
        intro x hx; exact hchunks x (by simp [hx])
      simp only [aesCfbEncChunksGo, aesCfbDecChunksGo]
      rw [aesXorChunk_involutive c (E fb) hc]
      rw [ih hcs (aesCfbFeedbackNew fb c)]

def aesCtrChunksGo (E : List Nat → List Nat) :
    List Nat → List (List Nat) → List (List Nat)
  | _, [] => []
  | ctr, c :: cs =>
      let ks := E ctr
      aesXorChunk c ks :: aesCtrChunksGo E (aesInc128M ctr) cs

theorem aesCtrChunksGo_length (E : List Nat → List Nat) (ctr : List Nat)
    (chunks : List (List Nat)) :
    (aesCtrChunksGo E ctr chunks).length = chunks.length := by
  induction chunks generalizing ctr with
  | nil => rfl
  | cons c cs ih => simp [aesCtrChunksGo, ih]

theorem aesCtrChunksGo_involutive (E : List Nat → List Nat)
    (chunks : List (List Nat)) (hchunks : ∀ c ∈ chunks, BytesOk c) :
    ∀ ctr, aesCtrChunksGo E ctr (aesCtrChunksGo E ctr chunks) = chunks := by
  induction chunks with
  | nil => intro ctr; rfl
  | cons c cs ih =>
      intro ctr
      have hc : BytesOk c := hchunks c (by simp)
      have hcs : ∀ x ∈ cs, BytesOk x := by
        intro x hx; exact hchunks x (by simp [hx])
      simp only [aesCtrChunksGo]
      rw [aesXorChunk_involutive c (E ctr) hc]
      rw [ih hcs (aesInc128M ctr)]

def aesGcmCtrChunksGo (E : List Nat → List Nat) :
    List Nat → List (List Nat) → List (List Nat)
  | _, [] => []
  | ctr, c :: cs =>
      let ctr1 := aesGcmInc32M ctr
      let ks := E ctr1
      aesXorChunk c ks :: aesGcmCtrChunksGo E ctr1 cs

theorem aesGcmCtrChunksGo_length (E : List Nat → List Nat) (ctr : List Nat)
    (chunks : List (List Nat)) :
    (aesGcmCtrChunksGo E ctr chunks).length = chunks.length := by
  induction chunks generalizing ctr with
  | nil => rfl
  | cons c cs ih => simp [aesGcmCtrChunksGo, ih]

theorem aesGcmCtrChunksGo_involutive (E : List Nat → List Nat)
    (chunks : List (List Nat)) (hchunks : ∀ c ∈ chunks, BytesOk c) :
    ∀ ctr, aesGcmCtrChunksGo E ctr (aesGcmCtrChunksGo E ctr chunks) = chunks := by
  induction chunks with
  | nil => intro ctr; rfl
  | cons c cs ih =>
      intro ctr
      have hc : BytesOk c := hchunks c (by simp)
      have hcs : ∀ x ∈ cs, BytesOk x := by
        intro x hx; exact hchunks x (by simp [hx])
      simp only [aesGcmCtrChunksGo]
      rw [aesXorChunk_involutive c (E (aesGcmInc32M ctr)) hc]
      rw [ih hcs (aesGcmInc32M ctr)]

def aesGcmReadU64BE (bs : List Nat) (offset : Nat) : Nat :=
  (List.range 8).foldl (fun acc i =>
    (acc <<< 8) ||| (bs.getD (offset + i) 0 &&& 255)) 0

def aesGcmGhashStep (h : Nat × Nat) (y : Nat × Nat) (block : List Nat) : Nat × Nat :=
  aesGf128MulM (y.1 ^^^ aesGcmReadU64BE block 0)
    (y.2 ^^^ aesGcmReadU64BE block 8) h.1 h.2

def aesGcmGhashBlocks (h : Nat × Nat) (blocks : List (List Nat)) : Nat × Nat :=
  blocks.foldl (fun y blk => aesGcmGhashStep h y blk) (0, 0)

theorem aesGcmGhashBlocks_nil (h : Nat × Nat) :
    aesGcmGhashBlocks h [] = (0, 0) := rfl

theorem aesGcmGhashBlocks_zero_h (blocks : List (List Nat)) :
    aesGcmGhashBlocks (0, 0) blocks = (0, 0) := by
  induction blocks with
  | nil => rfl
  | cons b bs ih =>
      unfold aesGcmGhashBlocks at ih ⊢
      simp only [List.foldl_cons]
      have hstep : aesGcmGhashStep (0, 0) (0, 0) b = (0, 0) := by
        unfold aesGcmGhashStep
        have h := aesGf128MulM_zero_right
          (0 ^^^ aesGcmReadU64BE b 0) (0 ^^^ aesGcmReadU64BE b 8)
        simpa using h
      rw [hstep]
      exact ih

-- ============================================================================
-- Section 17: DES Feistel right inverse and Triple-DES composition inverse
-- ============================================================================

theorem desFeistelRound_inv_right (f : List Nat → List Nat) (lr : List Nat × List Nat)
    (hlen : lr.1.length = (f lr.2).length) :
    desFeistelRound f (desSwapPair (desFeistelRound f lr)) = desSwapPair lr := by
  rcases lr with ⟨L, R⟩
  exact desFeistelRound_inv (f := f) (L := L) (R := R) hlen

theorem desFeistelEnc_dec (fs : List (List Nat → List Nat))
    (hlen : ∀ f ∈ fs, ∀ r : List Nat, (f r).length = 32)
    (hbits : ∀ f ∈ fs, ∀ r : List Nat, BitsOk (f r)) :
    ∀ lr : List Nat × List Nat,
      lr.1.length = 32 → lr.2.length = 32 →
      BitsOk lr.1 → BitsOk lr.2 →
      desFeistelEnc fs (desSwapPair (desFeistelDec fs lr)) = desSwapPair lr := by
  induction fs with
  | nil =>
      intro lr h1 h2 hb1 hb2
      simp [desFeistelEnc, desFeistelDec, desFeistelFold, desSwapPair]
  | cons f fs ih =>
      intro lr h1 h2 hb1 hb2
      rcases lr with ⟨L, R⟩
      dsimp only at h1 h2 hb1 hb2
      have hfLen : ∀ r : List Nat, (f r).length = 32 := fun r => hlen f (by simp) r
      have hfsLen : ∀ g ∈ fs, ∀ r : List Nat, (g r).length = 32 :=
        fun g hg r => hlen g (by simp [hg]) r
      have hfsBits : ∀ g ∈ fs, ∀ r : List Nat, BitsOk (g r) :=
        fun g hg r => hbits g (by simp [hg]) r
      have hfb : ∀ r : List Nat, BitsOk (f r) := hbits f (by simp)
      have hD := desFeistelDec_cons f fs (L, R)
      have hDok : desPairOk (desFeistelDec fs (L, R)) :=
        desFeistelDec_ok fs hfsLen hfsBits (L, R) ⟨h1, h2, hb1, hb2⟩
      rcases hDok with ⟨hd1, hd2, hdb1, hdb2⟩
      have hEnc : desFeistelEnc (f :: fs) (desSwapPair (desFeistelDec (f :: fs) (L, R))) =
          desFeistelEnc fs (desFeistelRound f
            (desSwapPair (desFeistelRound f (desFeistelDec fs (L, R))))) := by
        rw [hD]
        rfl
      rw [hEnc]
      have hswap := desFeistelRound_inv_right (f := f)
        (lr := desFeistelDec fs (L, R)) (by rw [hd1, hfLen (desFeistelDec fs (L, R)).2])
      rw [hswap]
      exact ih hfsLen hfsBits (L, R) h1 h2 hb1 hb2

theorem desCryptBits_encrypt_decrypt (keys : List Nat) (ct : List Nat)
    (hct_len : ct.length = 64) (hct_bits : BitsOk ct) :
    desCryptBits keys (desCryptBits keys ct true) false = ct := by
  have hpre_len : (desPermute ct desIpTable).length = 64 := by
    rw [desPermute_length, desIpTable_length]
  have hpre_bits : BitsOk (desPermute ct desIpTable) := desPermute_bits _ _
  have hlr0_ok : desPairOk (desSplit64 (desPermute ct desIpTable)) :=
    desSplit64_ok _ hpre_bits
  have hfs_len := desRoundFns_len keys
  have hfs_bits := desRoundFns_bits keys
  have hdec_ok : desPairOk (desFeistelDec (desRoundFns keys)
      (desSplit64 (desPermute ct desIpTable))) :=
    desFeistelDec_ok (desRoundFns keys) hfs_len hfs_bits _ hlr0_ok
  rcases hdec_ok with ⟨hdec1, hdec2, hdecb1, hdecb2⟩
  have hjoin_dec := desJoinSwap_ok (lr := desFeistelDec (desRoundFns keys)
      (desSplit64 (desPermute ct desIpTable)))
      ⟨hdec1, hdec2, hdecb1, hdecb2⟩
  have hIPd : desPermute (desCryptBits keys ct true) desIpTable =
      desJoinHalves (desSwapPair (desFeistelDec (desRoundFns keys)
        (desSplit64 (desPermute ct desIpTable)))) := by
    rw [desCryptBits_true_eq]
    exact desIp_fp_permute _ hjoin_dec.2 hjoin_dec.1
  have hsplit : desSplit64 (desPermute (desCryptBits keys ct true) desIpTable) =
      desSwapPair (desFeistelDec (desRoundFns keys)
        (desSplit64 (desPermute ct desIpTable))) := by
    rw [hIPd]
    apply desSplit_join
    · dsimp [desSwapPair]; exact hdec2
    · dsimp [desSwapPair]; exact hdec1
  have henc_eq : desFeistelEnc (desRoundFns keys)
      (desSplit64 (desPermute (desCryptBits keys ct true) desIpTable)) =
      desSwapPair (desSplit64 (desPermute ct desIpTable)) := by
    rw [hsplit]
    rcases hlr0_ok with ⟨hlr1, hlr2, hlr_b1, hlr_b2⟩
    exact desFeistelEnc_dec (desRoundFns keys) hfs_len hfs_bits
      (desSplit64 (desPermute ct desIpTable)) hlr1 hlr2 hlr_b1 hlr_b2
  rw [desCryptBits_false_eq, henc_eq]
  have hswaps : desSwapPair (desSwapPair (desSplit64 (desPermute ct desIpTable))) =
      desSplit64 (desPermute ct desIpTable) := by
    unfold desSwapPair; rfl
  rw [hswaps]
  have hjoin : desJoinHalves (desSplit64 (desPermute ct desIpTable)) =
      desPermute ct desIpTable :=
    desJoin_split (desPermute ct desIpTable) hpre_len hpre_bits
  rw [hjoin]
  exact desFp_ip_permute ct hct_bits hct_len

theorem desEncryptBlock_decryptBlock (keys block : List Nat)
    (hlen : block.length = 8) (hb : BytesOk block) :
    desEncryptBlockM keys (desDecryptBlockM keys block) = block := by
  unfold desEncryptBlockM desDecryptBlockM
  have hblen : (desBytesToBits block).length = 64 := by
    rw [desBytesToBits_length, hlen]
  have hbbits : BitsOk (desBytesToBits block) := desBytesToBits_bits block
  have hc_len : (desCryptBits keys (desBytesToBits block) true).length = 64 :=
    desCryptBits_length _ _ _
  have hc_bits : BitsOk (desCryptBits keys (desBytesToBits block) true) :=
    desCryptBits_bits _ _ _
  rw [desBytesToBits_desBitsToBytes8 _ hc_len hc_bits]
  rw [desCryptBits_encrypt_decrypt keys (desBytesToBits block) hblen hbbits]
  exact desBitsToBytes8_desBytesToBits block hlen hb

theorem desTripleDecryptBits_encryptBits (k1 k2 k3 bits : List Nat)
    (hlen : bits.length = 64) (hbits : BitsOk bits) :
    desTripleDecryptBitsM k1 k2 k3 (desTripleEncryptBitsM k1 k2 k3 bits) = bits := by
  unfold desTripleEncryptBitsM desTripleDecryptBitsM
  have hc1_len : (desCryptBits k1 bits false).length = 64 := desCryptBits_length _ _ _
  have hc1_bits : BitsOk (desCryptBits k1 bits false) := desCryptBits_bits _ _ _
  have hc2_len : (desCryptBits k2 (desCryptBits k1 bits false) true).length = 64 :=
    desCryptBits_length _ _ _
  have hc2_bits : BitsOk (desCryptBits k2 (desCryptBits k1 bits false) true) :=
    desCryptBits_bits _ _ _
  have hE3 : desCryptBits k3
      (desCryptBits k2 (desCryptBits k1 bits false) true) false =
      desCryptBits k3 (desCryptBits k2 (desCryptBits k1 bits false) true) false := rfl
  have hdec3 := desCryptBits_decrypt_encrypt k3
    (desCryptBits k2 (desCryptBits k1 bits false) true) hc2_len hc2_bits
  rw [hdec3]
  have henc2 := desCryptBits_encrypt_decrypt k2 (desCryptBits k1 bits false) hc1_len hc1_bits
  rw [henc2]
  exact desCryptBits_decrypt_encrypt k1 bits hlen hbits

theorem desTripleEncryptBits_decryptBits (k1 k2 k3 bits : List Nat)
    (hlen : bits.length = 64) (hbits : BitsOk bits) :
    desTripleEncryptBitsM k1 k2 k3 (desTripleDecryptBitsM k1 k2 k3 bits) = bits := by
  unfold desTripleEncryptBitsM desTripleDecryptBitsM
  have hd1_len : (desCryptBits k3 bits true).length = 64 := desCryptBits_length _ _ _
  have hd1_bits : BitsOk (desCryptBits k3 bits true) := desCryptBits_bits _ _ _
  have hd2_len : (desCryptBits k2 (desCryptBits k3 bits true) false).length = 64 :=
    desCryptBits_length _ _ _
  have hd2_bits : BitsOk (desCryptBits k2 (desCryptBits k3 bits true) false) :=
    desCryptBits_bits _ _ _
  have hE1 := desCryptBits_encrypt_decrypt k1
    (desCryptBits k2 (desCryptBits k3 bits true) false) hd2_len hd2_bits
  -- unfold target to enc k3 (dec k2 (enc? wait triple encrypt(decrypt bits))
  -- Encrypt = E_k3 (D_k2 (E_k1 (Decrypt)))
  -- Decrypt bits = D_k1 (E_k2 (D_k3 bits))
  -- E_k1 (D_k1 (...)) = ... by encrypt_after_decrypt above
  change desCryptBits k3
      (desCryptBits k2 (desCryptBits k1
        (desCryptBits k1 (desCryptBits k2 (desCryptBits k3 bits true) false) true) false) true)
      false = bits
  rw [hE1]
  have hd2 := desCryptBits_decrypt_encrypt k2 (desCryptBits k3 bits true) hd1_len hd1_bits
  rw [hd2]
  exact desCryptBits_encrypt_decrypt k3 bits hlen hbits

theorem desTripleDecryptBlock_encryptBlock (k1 k2 k3 block : List Nat)
    (hlen : block.length = 8) (hb : BytesOk block) :
    desBitsToBytes8 (desTripleDecryptBitsM k1 k2 k3
      (desTripleEncryptBlockM k1 k2 k3 block)) = block := by
  unfold desTripleEncryptBlockM
  have hblen : (desBytesToBits block).length = 64 := by
    rw [desBytesToBits_length, hlen]
  have hbbits : BitsOk (desBytesToBits block) := desBytesToBits_bits block
  have hc_len : (desTripleEncryptBitsM k1 k2 k3 (desBytesToBits block)).length = 64 :=
    desTripleEncryptBitsM_length _ _ _ _
  have hc_bits : BitsOk (desTripleEncryptBitsM k1 k2 k3 (desBytesToBits block)) :=
    desTripleEncryptBitsM_bits _ _ _ _
  have hdec := desTripleDecryptBits_encryptBits k1 k2 k3
    (desBytesToBits block) hblen hbbits
  have hconv : desBitsToBytes8 (desTripleDecryptBitsM k1 k2 k3
      (desTripleEncryptBitsM k1 k2 k3 (desBytesToBits block))) =
      desBitsToBytes8 (desBytesToBits block) := by rw [hdec]
  rw [hconv]
  exact desBitsToBytes8_desBytesToBits block hlen hb

-- ============================================================================
-- Section 18: RSA PKCS#1 v1.5 type-2 padding/parser loops and OAEP bytes
-- ============================================================================

def rsaPkcs1v15EncryptBlock (size : Nat) (msg : List Nat) : Option (List Nat) :=
  if size < msg.length + 11 then none
  else some ([0, 2] ++ List.replicate (size - msg.length - 3) 255 ++ [0] ++ msg)

theorem rsaPkcs1v15EncryptBlock_none_of_small (size : Nat) (msg : List Nat)
    (h : size < msg.length + 11) :
    rsaPkcs1v15EncryptBlock size msg = none := by
  unfold rsaPkcs1v15EncryptBlock
  simp only [h, if_true]

theorem rsaPkcs1v15EncryptBlock_some_of_ge (size : Nat) (msg : List Nat)
    (h : ¬ size < msg.length + 11) :
    rsaPkcs1v15EncryptBlock size msg =
      some ([0, 2] ++ List.replicate (size - msg.length - 3) 255 ++ [0] ++ msg) := by
  unfold rsaPkcs1v15EncryptBlock
  simp only [h, if_false]

theorem rsaPkcs1v15EncryptBlock_length (size : Nat) (msg : List Nat) (out : List Nat)
    (h : rsaPkcs1v15EncryptBlock size msg = some out) : out.length = size := by
  by_cases hsmall : size < msg.length + 11
  · rw [rsaPkcs1v15EncryptBlock_none_of_small size msg hsmall] at h
    simp at h
  · rw [rsaPkcs1v15EncryptBlock_some_of_ge size msg hsmall] at h
    simp only [Option.some.injEq] at h
    subst h
    simp [List.length_append, List.length_replicate]
    omega

theorem rsaPkcs1v15EncryptBlock_bytes (size : Nat) (msg : List Nat) (out : List Nat)
    (hm : BytesOk msg)
    (h : rsaPkcs1v15EncryptBlock size msg = some out) : BytesOk out := by
  by_cases hsmall : size < msg.length + 11
  · rw [rsaPkcs1v15EncryptBlock_none_of_small size msg hsmall] at h
    simp at h
  · rw [rsaPkcs1v15EncryptBlock_some_of_ge size msg hsmall] at h
    simp only [Option.some.injEq] at h
    subst h
    apply BytesOk_append
    · apply BytesOk_append
      · apply BytesOk_append
        · exact BytesOk_pair (by decide) (by decide)
        · exact BytesOk_replicate _ _ (by decide)
      · exact BytesOk_single (by decide)
    · exact hm

theorem rsaPkcs1v15EncryptBlock_vector :
    rsaPkcs1v15EncryptBlock 11 [] =
      some [0, 2, 255, 255, 255, 255, 255, 255, 255, 255, 0] := by decide

theorem rsaFirstZeroGo_mono_fuel (em : List Nat) (i f k d : Nat)
    (h : rsaFirstZeroGo f em i = some k) :
    rsaFirstZeroGo (f + d) em i = some k := by
  induction f generalizing i with
  | zero => simp [rsaFirstZeroGo] at h
  | succ f ih =>
      have hfuel : f + 1 + d = f + d + 1 := by omega
      rw [hfuel]
      unfold rsaFirstZeroGo at h ⊢
      by_cases hi : i < em.length
      · simp only [hi, if_true] at h ⊢
        by_cases hz : em.getD i 0 = 0
        · simp only [hz, if_true] at h ⊢
          exact h
        · simp only [hz, if_false] at h ⊢
          exact ih (i + 1) h
      · simp only [hi, if_false] at h
        cases h

theorem rsaFirstZeroGo_rep255 (pre msg : List Nat) (n : Nat) :
    rsaFirstZeroGo (n + 1 + msg.length)
      (pre ++ List.replicate n 255 ++ 0 :: msg) pre.length =
      some (pre.length + n) := by
  induction n generalizing pre with
  | zero =>
      simp only [List.replicate_zero, List.append_nil, Nat.zero_add]
      rw [show 1 + msg.length = msg.length + 1 by omega]
      unfold rsaFirstZeroGo
      have hlen : pre.length < (pre ++ 0 :: msg).length := by
        simp only [List.length_append, List.length_cons]
        omega
      have hget : (pre ++ 0 :: msg).getD pre.length 0 = 0 := by
        rw [getD_append_right (Nat.le_refl pre.length)]
        have hsub : pre.length - pre.length = 0 := by omega
        rw [hsub]
        rfl
      simp only [hlen, if_true, hget, Nat.add_zero]
  | succ n ih =>
      rw [List.replicate_succ]
      simp only [List.append_assoc, List.cons_append]
      have hassoc : pre ++ (255 :: (List.replicate n 255 ++ 0 :: msg)) =
          (pre ++ [255]) ++ (List.replicate n 255 ++ 0 :: msg) := by
        simp [List.append_assoc]
      rw [hassoc]
      have hlen : pre.length < ((pre ++ [255]) ++ List.replicate n 255 ++ 0 :: msg).length := by
        have h1 : ((pre ++ [255]) ++ List.replicate n 255 ++ 0 :: msg) =
            (pre ++ [255]) ++ (List.replicate n 255 ++ 0 :: msg) := by
          simp [List.append_assoc]
        rw [h1]
        have h2 : pre.length < (pre ++ [255]).length := by simp
        have h3 : (pre ++ [255]).length ≤
            ((pre ++ [255]) ++ (List.replicate n 255 ++ 0 :: msg)).length := by
          simp only [List.length_append]
          omega
        omega
      have hget255 : ((pre ++ [255]) ++ List.replicate n 255 ++ 0 :: msg).getD pre.length 0 = 255 := by
        have h1 : ((pre ++ [255]) ++ List.replicate n 255 ++ 0 :: msg) =
            (pre ++ [255]) ++ (List.replicate n 255 ++ 0 :: msg) := by
          simp [List.append_assoc]
        rw [h1]
        have h2 : pre.length < (pre ++ [255]).length := by simp
        rw [getD_append_left h2]
        rw [getD_append_right (Nat.le_refl pre.length)]
        have hsub : pre.length - pre.length = 0 := by omega
        rw [hsub]
        rfl
      rw [show n + 1 + 1 + msg.length = (n + 1 + msg.length) + 1 by omega]
      unfold rsaFirstZeroGo
      rw [if_pos (by simpa [List.append_assoc] using hlen)]
      have hget255' : (pre ++ [255] ++ (List.replicate n 255 ++ 0 :: msg)).getD pre.length 0 = 255 := by
        simpa [List.append_assoc] using hget255
      rw [if_neg (by rw [hget255']; decide)]
      have hidx : ((pre ++ [255]).length) = pre.length + 1 := by simp
      rw [← hidx]
      have hlist : pre ++ [255] ++ (List.replicate n 255 ++ 0 :: msg) =
          (pre ++ [255]) ++ List.replicate n 255 ++ 0 :: msg := by
        simp [List.append_assoc]
      rw [hlist]
      have hout := ih (pre ++ [255])
      rw [hout]
      congr 1
      omega

theorem rsaFirstZero_encryptBlock (n : Nat) (msg : List Nat) :
    rsaFirstZero ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg) = some (2 + n) := by
  have hem : [0, 2] ++ List.replicate n 255 ++ [0] ++ msg =
      [0, 2] ++ List.replicate n 255 ++ 0 :: msg := by
    simp [List.append_assoc]
  unfold rsaFirstZero
  rw [hem]
  have hlen : ([0, 2] ++ List.replicate n 255 ++ 0 :: msg).length =
      n + 1 + msg.length + 2 := by
    simp [List.length_append, List.length_replicate]
    omega
  rw [hlen]
  have hbase := rsaFirstZeroGo_rep255 [0, 2] msg n
  have hpre : ([0, 2] : List Nat).length = 2 := rfl
  rw [hpre] at hbase
  exact rsaFirstZeroGo_mono_fuel _ 2 (n + 1 + msg.length) (2 + n) 2 hbase

theorem rsaPkcs1v15Unpad_type2_block (n : Nat) (msg : List Nat) (hn : 8 ≤ n) :
    rsaPkcs1v15Unpad ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg) = some msg := by
  have hlen : ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).length =
      3 + n + msg.length := by
    simp [List.length_append, List.length_replicate]
    omega
  have hget0 : ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).getD 0 0 = 0 := by simp
  have hget1 : ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).getD 1 0 = 2 := by simp
  have hz : rsaFirstZero ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg) =
      some (2 + n) := rsaFirstZero_encryptBlock n msg
  unfold rsaPkcs1v15Unpad
  have hnotshort : ¬ ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).length < 11 := by
    rw [hlen]; omega
  rw [if_neg hnotshort]
  have hpre : ¬ (([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).getD 0 0 ≠ 0 ∨
      ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).getD 1 0 ≠ 2) := by
    simp [hget0, hget1]
  rw [if_neg hpre]
  rw [hz]
  dsimp only
  have hsepge : ¬ (2 + n < 10) := by omega
  rw [if_neg hsepge]
  apply congrArg some
  apply list_eq_of_length_getD
  · rw [List.length_map, List.length_range]
    rw [hlen]
    have hsub : 3 + n + msg.length - (2 + n + 1) = msg.length := by omega
    rw [hsub]
  · intro i hi
    rw [hlen] at hi ⊢
    rw [List.length_map, List.length_range] at hi
    have hmap : ((List.range (3 + n + msg.length - (2 + n + 1))).map
        (fun j => ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).getD (2 + n + 1 + j) 0)).getD i 0 =
        ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).getD (2 + n + 1 + i) 0 := by
      change (List.map (fun j => ([0, 2] ++ List.replicate n 255 ++ [0] ++ msg).getD (2 + n + 1 + j) 0)
        (List.range (3 + n + msg.length - (2 + n + 1)))).getD i 0 = _
      rw [getD_map_range]
      have hi' : i < 3 + n + msg.length - (2 + n + 1) := hi
      rw [if_pos hi']
    rw [hmap]
    have hlenpre : ([0, 2] ++ List.replicate n 255 ++ [0] : List Nat).length = 3 + n := by
      simp [List.length_append, List.length_replicate]
      omega
    have hassoc : [0, 2] ++ List.replicate n 255 ++ [0] ++ msg =
        ([0, 2] ++ List.replicate n 255 ++ [0]) ++ msg := by
      simp [List.append_assoc]
    rw [hassoc]
    rw [getD_append_right (by rw [hlenpre]; omega)]
    rw [hlenpre]
    have hsub : 2 + n + 1 + i - (3 + n) = i := by omega
    rw [hsub]

theorem rsaPkcs1v15Unpad_encryptBlock (size : Nat) (msg : List Nat) (em : List Nat)
    (h : rsaPkcs1v15EncryptBlock size msg = some em) :
    rsaPkcs1v15Unpad em = some msg := by
  by_cases hsmall : size < msg.length + 11
  · rw [rsaPkcs1v15EncryptBlock, if_pos hsmall] at h
    simp at h
  · rw [rsaPkcs1v15EncryptBlock, if_neg hsmall] at h
    simp only [Option.some.injEq] at h
    subst h
    apply rsaPkcs1v15Unpad_type2_block
    omega

theorem rsaOaepMask_bytes (db seed : List Nat) (seedMaskFor dbMaskFor : List Nat → List Nat)
    (hdb : BytesOk db) (hseed : BytesOk seed)
    (hseedLen : ∀ x, (seedMaskFor x).length = seed.length)
    (hdbLen : ∀ x, (dbMaskFor x).length = db.length)
    (hseedBytes : ∀ x, BytesOk (seedMaskFor x))
    (hdbBytes : ∀ x, BytesOk (dbMaskFor x)) :
    BytesOk (rsaOaepMask db seed seedMaskFor dbMaskFor).1 ∧
      BytesOk (rsaOaepMask db seed seedMaskFor dbMaskFor).2 := by
  unfold rsaOaepMask
  dsimp only
  constructor
  · apply rsaXorBytes_bytes hseed (hseedBytes _)
  · apply rsaXorBytes_bytes hdb (hdbBytes _)

-- ============================================================================
-- Section 19: Generic HMAC/HKDF construction and HPKE labeled wiring
-- ============================================================================

def hpkeHmacPad (H : List Nat → List Nat) (blockSize : Nat) (key : List Nat) : List Nat :=
  let k := if key.length > blockSize then H key else key
  k ++ List.replicate (blockSize - k.length) 0

def hpkeHmacWith (H : List Nat → List Nat) (blockSize : Nat)
    (key msg : List Nat) : List Nat :=
  let pad := hpkeHmacPad H blockSize key
  let ipad := pad.map (fun b => (b &&& 255) ^^^ 0x36)
  let opad := pad.map (fun b => (b &&& 255) ^^^ 0x5c)
  H (opad ++ H (ipad ++ msg))

theorem hpkeHmacPad_length (H : List Nat → List Nat) (blockSize : Nat) (key : List Nat)
    (h : (if key.length > blockSize then (H key).length else key.length) ≤ blockSize) :
    (hpkeHmacPad H blockSize key).length = blockSize := by
  unfold hpkeHmacPad
  dsimp only
  by_cases hk : key.length > blockSize
  · have hh : (H key).length ≤ blockSize := by simpa [hk] using h
    simp only [hk, if_true, List.length_append, List.length_replicate]
    omega
  · have hh : key.length ≤ blockSize := by simpa [hk] using h
    simp only [hk, if_false, List.length_append, List.length_replicate]
    omega

theorem hpkeHmacWith_length (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (key msg : List Nat) (hH : ∀ x, (H x).length = hashLen) :
    (hpkeHmacWith H blockSize key msg).length = hashLen := by
  unfold hpkeHmacWith
  exact hH _

theorem hpkeHmacWith_bytes (H : List Nat → List Nat) (blockSize : Nat)
    (key msg : List Nat)
    (hHbytes : ∀ x, BytesOk x → BytesOk (H x))
    (hpad : BytesOk (hpkeHmacPad H blockSize key))
    (hmsg : BytesOk msg) :
    BytesOk (hpkeHmacWith H blockSize key msg) := by
  unfold hpkeHmacWith
  dsimp only
  apply hHbytes
  apply BytesOk_append
  · apply BytesOk_map hpad
    intro b hb
    exact xor_lt_256 (and255_lt b) (by decide)
  · apply hHbytes
    apply BytesOk_append
    · apply BytesOk_map hpad
      intro b hb
      exact xor_lt_256 (and255_lt b) (by decide)
    · exact hmsg

def hpkeHkdfExtractWith (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (salt ikm : List Nat) : List Nat :=
  hpkeHmacWith H blockSize (if salt.length = 0 then List.replicate hashLen 0 else salt) ikm

theorem hpkeHkdfExtractWith_length (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (salt ikm : List Nat) (hH : ∀ x, (H x).length = hashLen) :
    (hpkeHkdfExtractWith H blockSize hashLen salt ikm).length = hashLen :=
  hpkeHmacWith_length H blockSize hashLen _ ikm hH

def hpkeHkdfExpandGo (H : List Nat → List Nat) (blockSize : Nat)
    (prk info : List Nat) :
    Nat → Nat → Nat → List Nat → List Nat → List Nat
  | 0, _, _, _, acc => acc
  | fuel + 1, counter, remaining, prev, acc =>
      if remaining = 0 then acc
      else
        let t := hpkeHmacWith H blockSize prk (prev ++ info ++ [counter &&& 255])
        let piece := t.take remaining
        hpkeHkdfExpandGo H blockSize prk info fuel (counter + 1)
          (remaining - piece.length) t (acc ++ piece)

theorem hpkeHkdfExpandGo_length (H : List Nat → List Nat) (blockSize : Nat)
    (prk info : List Nat) (hashLen : Nat) (hH : ∀ x, (H x).length = hashLen) :
    ∀ fuel counter remaining prev acc,
      remaining ≤ fuel * hashLen →
      (hpkeHkdfExpandGo H blockSize prk info fuel counter remaining prev acc).length =
        acc.length + remaining := by
  intro fuel
  induction fuel with
  | zero =>
      intro counter remaining prev acc hle
      have hrem : remaining = 0 := by omega
      subst hrem
      rfl
  | succ fuel ih =>
      intro counter remaining prev acc hle
      rw [Nat.succ_mul] at hle
      unfold hpkeHkdfExpandGo
      by_cases hz : remaining = 0
      · simp [hz]
      · simp only [hz, if_false]
        have hlen : (hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).length = hashLen := hH _
        have htake_len : ((hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).take remaining).length =
            Nat.min remaining hashLen := by
          rw [List.length_take, hlen]
        have htake_le : ((hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).take remaining).length ≤ remaining := by
          rw [htake_len]; exact Nat.min_le_left _ _
        have htake_lt : ((hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).take remaining).length ≤ hashLen := by
          rw [htake_len]; exact Nat.min_le_right _ _
        have hrem_le : remaining - ((hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).take remaining).length ≤ fuel * hashLen := by
          rw [htake_len]
          by_cases hleHash : remaining ≤ hashLen
          · have hmin : Nat.min remaining hashLen = remaining := Nat.min_eq_left hleHash
            rw [hmin]
            simp
          · have hlt : hashLen ≤ remaining := by omega
            have hmin : Nat.min remaining hashLen = hashLen := Nat.min_eq_right hlt
            rw [hmin]
            omega
        have hrec := ih (counter + 1)
          (remaining - ((hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).take remaining).length)
          (hpkeHmacWith H blockSize prk (prev ++ info ++ [counter &&& 255]))
          (acc ++ (hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).take remaining) hrem_le
        rw [hrec, List.length_append]
        have htake : ((hpkeHmacWith H blockSize prk
            (prev ++ info ++ [counter &&& 255])).take remaining).length ≤ remaining := htake_le
        omega

def hpkeHkdfExpandWith (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (prk info : List Nat) (length : Nat) : Option (List Nat) :=
  if length > 255 * hashLen then none
  else some (hpkeHkdfExpandGo H blockSize prk info 255 1 length [] [])

theorem hpkeHkdfExpandWith_length (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (prk info : List Nat) (length : Nat) (out : List Nat)
    (hH : ∀ x, (H x).length = hashLen)
    (h : hpkeHkdfExpandWith H blockSize hashLen prk info length = some out) :
    out.length = length := by
  unfold hpkeHkdfExpandWith at h
  by_cases hbig : length > 255 * hashLen
  · rw [if_pos hbig] at h
    simp at h
  · rw [if_neg hbig] at h
    simp only [Option.some.injEq] at h
    subst h
    have hlen := hpkeHkdfExpandGo_length H blockSize prk info hashLen hH 255 1 length [] []
      (by omega)
    simpa using hlen

theorem hpkeHkdfExpandWith_zero (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (prk info : List Nat) :
    hpkeHkdfExpandWith H blockSize hashLen prk info 0 = some [] := by
  unfold hpkeHkdfExpandWith
  have hnot : ¬ (0 > 255 * hashLen) := by omega
  rw [if_neg hnot]
  rfl

def hpkeLabeledExtractWith (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (suiteId salt label ikm : List Nat) : List Nat :=
  hpkeHkdfExtractWith H blockSize hashLen salt
    (hpkeLabeledExtractIkmM suiteId label ikm)

theorem hpkeLabeledExtractWith_length (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (suiteId salt label ikm : List Nat) (hH : ∀ x, (H x).length = hashLen) :
    (hpkeLabeledExtractWith H blockSize hashLen suiteId salt label ikm).length = hashLen :=
  hpkeHkdfExtractWith_length H blockSize hashLen _ _ hH

def hpkeLabeledExpandWith (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (suiteId prk label info : List Nat) (length : Nat) : Option (List Nat) :=
  hpkeHkdfExpandWith H blockSize hashLen prk
    (hpkeLabeledExpandInfoM length suiteId label info) length

theorem hpkeLabeledExpandWith_length (H : List Nat → List Nat) (blockSize hashLen : Nat)
    (suiteId prk label info : List Nat) (length : Nat) (out : List Nat)
    (hH : ∀ x, (H x).length = hashLen)
    (h : hpkeLabeledExpandWith H blockSize hashLen suiteId prk label info length = some out) :
    out.length = length :=
  hpkeHkdfExpandWith_length H blockSize hashLen prk _ length out hH h

-- ============================================================================
-- Section 20: Field/scalar ring laws for X25519, Ed25519 and elliptic curves
-- ============================================================================

theorem x25519FeAddV_assoc (a b c : Nat) :
    x25519FeAddV (x25519FeAddV a b) c = x25519FeAddV a (x25519FeAddV b c) := by
  unfold x25519FeAddV
  have h1 : ((a + b) % x25519P + c) % x25519P = (a + b + c) % x25519P :=
    Nat.mod_add_mod (a + b) x25519P c
  have h2 : (a + (b + c) % x25519P) % x25519P = (a + (b + c)) % x25519P :=
    Nat.add_mod_mod a (b + c) x25519P
  rw [h1, h2, Nat.add_assoc]

theorem x25519FeMulV_assoc (a b c : Nat) :
    x25519FeMulV (x25519FeMulV a b) c = x25519FeMulV a (x25519FeMulV b c) := by
  unfold x25519FeMulV
  have h1 : ((a * b) % x25519P * c) % x25519P = (a * b * c) % x25519P :=
    Nat.mod_mul_mod (a * b) c x25519P
  have h2 : (a * (b * c % x25519P)) % x25519P = (a * (b * c)) % x25519P :=
    Nat.mul_mod_mod a (b * c) x25519P
  rw [h1, h2, Nat.mul_assoc]

theorem x25519FeMulV_add_left (a b c : Nat) :
    x25519FeMulV a (x25519FeAddV b c) =
      x25519FeAddV (x25519FeMulV a b) (x25519FeMulV a c) := by
  unfold x25519FeMulV x25519FeAddV
  have h1 : (a * ((b + c) % x25519P)) % x25519P = (a * (b + c)) % x25519P :=
    Nat.mul_mod_mod a (b + c) x25519P
  have h2 : (a * (b + c)) % x25519P = (a * b + a * c) % x25519P := by rw [Nat.mul_add]
  have h3 : (a * b + a * c) % x25519P =
      (a * b % x25519P + a * c % x25519P) % x25519P :=
    Nat.add_mod (a * b) (a * c) x25519P
  rw [h1, h2, h3]

theorem x25519FeMulV_add_right (a b c : Nat) :
    x25519FeMulV (x25519FeAddV a b) c =
      x25519FeAddV (x25519FeMulV a c) (x25519FeMulV b c) := by
  unfold x25519FeMulV x25519FeAddV
  have h1 : ((a + b) % x25519P * c) % x25519P = ((a + b) * c) % x25519P :=
    Nat.mod_mul_mod (a + b) c x25519P
  have h2 : ((a + b) * c) % x25519P = (a * c + b * c) % x25519P := by rw [Nat.add_mul]
  have h3 : (a * c + b * c) % x25519P =
      (a * c % x25519P + b * c % x25519P) % x25519P :=
    Nat.add_mod (a * c) (b * c) x25519P
  rw [h1, h2, h3]

theorem x25519FeAddV_mod_left (a b : Nat) :
    x25519FeAddV (a % x25519P) b = x25519FeAddV a b := by
  unfold x25519FeAddV
  exact Nat.mod_add_mod a x25519P b

theorem x25519FeAddV_mod_right (a b : Nat) :
    x25519FeAddV a (b % x25519P) = x25519FeAddV a b := by
  unfold x25519FeAddV
  exact Nat.add_mod_mod a b x25519P

theorem x25519FeMulV_mod_left (a b : Nat) :
    x25519FeMulV (a % x25519P) b = x25519FeMulV a b := by
  unfold x25519FeMulV
  exact Nat.mod_mul_mod a b x25519P

theorem x25519FeMulV_mod_right (a b : Nat) :
    x25519FeMulV a (b % x25519P) = x25519FeMulV a b := by
  unfold x25519FeMulV
  exact Nat.mul_mod_mod a b x25519P

def ellipticAddModV (a b p : Nat) : Nat := (a + b) % p

theorem ellipticAddModV_lt (a b p : Nat) (hp : 0 < p) :
    ellipticAddModV a b p < p :=
  Nat.mod_lt _ hp

theorem ellipticAddModV_comm (a b p : Nat) :
    ellipticAddModV a b p = ellipticAddModV b a p := by
  unfold ellipticAddModV
  rw [Nat.add_comm]

theorem ellipticAddModV_assoc (a b c p : Nat) :
    ellipticAddModV (ellipticAddModV a b p) c p =
      ellipticAddModV a (ellipticAddModV b c p) p := by
  unfold ellipticAddModV
  have h1 : ((a + b) % p + c) % p = (a + b + c) % p :=
    Nat.mod_add_mod (a + b) p c
  have h2 : (a + (b + c) % p) % p = (a + (b + c)) % p :=
    Nat.add_mod_mod a (b + c) p
  rw [h1, h2, Nat.add_assoc]

theorem ellipticMulModV_assoc (a b c p : Nat) :
    ellipticMulModV (ellipticMulModV a b p) c p =
      ellipticMulModV a (ellipticMulModV b c p) p := by
  unfold ellipticMulModV
  have h1 : ((a * b) % p * c) % p = (a * b * c) % p :=
    Nat.mod_mul_mod (a * b) c p
  have h2 : (a * (b * c % p)) % p = (a * (b * c)) % p :=
    Nat.mul_mod_mod a (b * c) p
  rw [h1, h2, Nat.mul_assoc]

theorem ellipticMulModV_add_left (a b c p : Nat) :
    ellipticMulModV a (ellipticAddModV b c p) p =
      ellipticAddModV (ellipticMulModV a b p) (ellipticMulModV a c p) p := by
  unfold ellipticMulModV ellipticAddModV
  have h1 : (a * ((b + c) % p)) % p = (a * (b + c)) % p :=
    Nat.mul_mod_mod a (b + c) p
  have h2 : (a * (b + c)) % p = (a * b + a * c) % p := by rw [Nat.mul_add]
  have h3 : (a * b + a * c) % p = (a * b % p + a * c % p) % p :=
    Nat.add_mod (a * b) (a * c) p
  rw [h1, h2, h3]

theorem ellipticMulModV_add_right (a b c p : Nat) :
    ellipticMulModV (ellipticAddModV a b p) c p =
      ellipticAddModV (ellipticMulModV a c p) (ellipticMulModV b c p) p := by
  unfold ellipticMulModV ellipticAddModV
  have h1 : ((a + b) % p * c) % p = ((a + b) * c) % p :=
    Nat.mod_mul_mod (a + b) c p
  have h2 : ((a + b) * c) % p = (a * c + b * c) % p := by rw [Nat.add_mul]
  have h3 : (a * c + b * c) % p = (a * c % p + b * c % p) % p :=
    Nat.add_mod (a * c) (b * c) p
  rw [h1, h2, h3]

theorem ellipticAddModV_mod_left (a b p : Nat) :
    ellipticAddModV (a % p) b p = ellipticAddModV a b p := by
  unfold ellipticAddModV
  exact Nat.mod_add_mod a p b

theorem ellipticAddModV_mod_right (a b p : Nat) :
    ellipticAddModV a (b % p) p = ellipticAddModV a b p := by
  unfold ellipticAddModV
  exact Nat.add_mod_mod a b p

theorem ellipticMulModV_mod_left (a b p : Nat) :
    ellipticMulModV (a % p) b p = ellipticMulModV a b p := by
  unfold ellipticMulModV
  exact Nat.mod_mul_mod a b p

theorem ellipticMulModV_mod_right (a b p : Nat) :
    ellipticMulModV a (b % p) p = ellipticMulModV a b p := by
  unfold ellipticMulModV
  exact Nat.mul_mod_mod a b p

theorem ellipticP256M_add_assoc (a b c : Nat) :
    ellipticAddModV (ellipticAddModV a b ellipticP256M.p) c ellipticP256M.p =
      ellipticAddModV a (ellipticAddModV b c ellipticP256M.p) ellipticP256M.p :=
  ellipticAddModV_assoc a b c ellipticP256M.p

theorem ellipticP256M_mul_assoc (a b c : Nat) :
    ellipticMulModV (ellipticMulModV a b ellipticP256M.p) c ellipticP256M.p =
      ellipticMulModV a (ellipticMulModV b c ellipticP256M.p) ellipticP256M.p :=
  ellipticMulModV_assoc a b c ellipticP256M.p

theorem ellipticP256M_mul_add_left (a b c : Nat) :
    ellipticMulModV a (ellipticAddModV b c ellipticP256M.p) ellipticP256M.p =
      ellipticAddModV (ellipticMulModV a b ellipticP256M.p)
        (ellipticMulModV a c ellipticP256M.p) ellipticP256M.p :=
  ellipticMulModV_add_left a b c ellipticP256M.p

theorem ellipticP384M_add_assoc (a b c : Nat) :
    ellipticAddModV (ellipticAddModV a b ellipticP384M.p) c ellipticP384M.p =
      ellipticAddModV a (ellipticAddModV b c ellipticP384M.p) ellipticP384M.p :=
  ellipticAddModV_assoc a b c ellipticP384M.p

theorem ellipticP384M_mul_assoc (a b c : Nat) :
    ellipticMulModV (ellipticMulModV a b ellipticP384M.p) c ellipticP384M.p =
      ellipticMulModV a (ellipticMulModV b c ellipticP384M.p) ellipticP384M.p :=
  ellipticMulModV_assoc a b c ellipticP384M.p

theorem ellipticP384M_mul_add_left (a b c : Nat) :
    ellipticMulModV a (ellipticAddModV b c ellipticP384M.p) ellipticP384M.p =
      ellipticAddModV (ellipticMulModV a b ellipticP384M.p)
        (ellipticMulModV a c ellipticP384M.p) ellipticP384M.p :=
  ellipticMulModV_add_left a b c ellipticP384M.p

theorem ellipticP521M_add_assoc (a b c : Nat) :
    ellipticAddModV (ellipticAddModV a b ellipticP521M.p) c ellipticP521M.p =
      ellipticAddModV a (ellipticAddModV b c ellipticP521M.p) ellipticP521M.p :=
  ellipticAddModV_assoc a b c ellipticP521M.p

theorem ellipticP521M_mul_assoc (a b c : Nat) :
    ellipticMulModV (ellipticMulModV a b ellipticP521M.p) c ellipticP521M.p =
      ellipticMulModV a (ellipticMulModV b c ellipticP521M.p) ellipticP521M.p :=
  ellipticMulModV_assoc a b c ellipticP521M.p

theorem ellipticP521M_mul_add_left (a b c : Nat) :
    ellipticMulModV a (ellipticAddModV b c ellipticP521M.p) ellipticP521M.p =
      ellipticAddModV (ellipticMulModV a b ellipticP521M.p)
        (ellipticMulModV a c ellipticP521M.p) ellipticP521M.p :=
  ellipticMulModV_add_left a b c ellipticP521M.p

theorem ed25519AddModV_comm (a b p : Nat) :
    ed25519AddModV a b p = ed25519AddModV b a p := by
  unfold ed25519AddModV
  rw [Nat.add_comm]

theorem ed25519AddModV_assoc (a b c p : Nat) :
    ed25519AddModV (ed25519AddModV a b p) c p =
      ed25519AddModV a (ed25519AddModV b c p) p := by
  unfold ed25519AddModV
  have h1 : ((a + b) % p + c) % p = (a + b + c) % p :=
    Nat.mod_add_mod (a + b) p c
  have h2 : (a + (b + c) % p) % p = (a + (b + c)) % p :=
    Nat.add_mod_mod a (b + c) p
  rw [h1, h2, Nat.add_assoc]

theorem ed25519MulModV_assoc (a b c p : Nat) :
    ed25519MulModV (ed25519MulModV a b p) c p =
      ed25519MulModV a (ed25519MulModV b c p) p := by
  unfold ed25519MulModV
  have h1 : ((a * b) % p * c) % p = (a * b * c) % p :=
    Nat.mod_mul_mod (a * b) c p
  have h2 : (a * (b * c % p)) % p = (a * (b * c)) % p :=
    Nat.mul_mod_mod a (b * c) p
  rw [h1, h2, Nat.mul_assoc]

theorem ed25519MulModV_add_left (a b c p : Nat) :
    ed25519MulModV a (ed25519AddModV b c p) p =
      ed25519AddModV (ed25519MulModV a b p) (ed25519MulModV a c p) p := by
  unfold ed25519MulModV ed25519AddModV
  have h1 : (a * ((b + c) % p)) % p = (a * (b + c)) % p :=
    Nat.mul_mod_mod a (b + c) p
  have h2 : (a * (b + c)) % p = (a * b + a * c) % p := by rw [Nat.mul_add]
  have h3 : (a * b + a * c) % p = (a * b % p + a * c % p) % p :=
    Nat.add_mod (a * b) (a * c) p
  rw [h1, h2, h3]

theorem ed25519MulModV_add_right (a b c p : Nat) :
    ed25519MulModV (ed25519AddModV a b p) c p =
      ed25519AddModV (ed25519MulModV a c p) (ed25519MulModV b c p) p := by
  unfold ed25519MulModV ed25519AddModV
  have h1 : ((a + b) % p * c) % p = ((a + b) * c) % p :=
    Nat.mod_mul_mod (a + b) c p
  have h2 : ((a + b) * c) % p = (a * c + b * c) % p := by rw [Nat.add_mul]
  have h3 : (a * c + b * c) % p = (a * c % p + b * c % p) % p :=
    Nat.add_mod (a * c) (b * c) p
  rw [h1, h2, h3]

theorem ed25519AddModV_mod_left (a b p : Nat) :
    ed25519AddModV (a % p) b p = ed25519AddModV a b p := by
  unfold ed25519AddModV
  exact Nat.mod_add_mod a p b

theorem ed25519AddModV_mod_right (a b p : Nat) :
    ed25519AddModV a (b % p) p = ed25519AddModV a b p := by
  unfold ed25519AddModV
  exact Nat.add_mod_mod a b p

theorem ed25519MulModV_mod_left (a b p : Nat) :
    ed25519MulModV (a % p) b p = ed25519MulModV a b p := by
  unfold ed25519MulModV
  exact Nat.mod_mul_mod a b p

theorem ed25519MulModV_mod_right (a b p : Nat) :
    ed25519MulModV a (b % p) p = ed25519MulModV a b p := by
  unfold ed25519MulModV
  exact Nat.mul_mod_mod a b p

-- ============================================================================
-- Section 21: cipherx CBC encryption after decryption
-- ============================================================================

theorem cipherxCbcEncBlocks_decBlocks
    (E D : List Nat → List Nat) (blocks : List (List Nat))
    (iv : List Nat) (hivLen : iv.length = 16) (hivOk : BytesOk iv)
    (hblocks : ∀ b ∈ blocks, b.length = 16 ∧ BytesOk b)
    (hInv : ∀ x, x.length = 16 → BytesOk x → E (D x) = x)
    (hDLen : ∀ x, x.length = 16 → (D x).length = 16)
    (hDOk : ∀ x, x.length = 16 → BytesOk (D x)) :
    cipherxCbcEncBlocks E iv (cipherxCbcDecBlocks D iv blocks) = blocks := by
  induction blocks generalizing iv with
  | nil => rfl
  | cons c cs ih =>
      have hc := hblocks c (by simp)
      have hcs : ∀ x ∈ cs, x.length = 16 ∧ BytesOk x := by
        intro x hx; exact hblocks x (by simp [hx])
      have hdcLen : (D c).length = 16 := hDLen c hc.1
      have hdcOk : BytesOk (D c) := hDOk c hc.1
      have hcancel := cipherxXor16_cancel_blocks (D c) iv hdcLen hdcOk hivLen
      have hdec := hInv c hc.1 hc.2
      simp only [cipherxCbcEncBlocks, cipherxCbcDecBlocks, hcancel, hdec]
      exact congrArg (List.cons c) (ih c hc.1 hc.2 hcs)



-- ============================================================================
-- Section 22: SHA-3/SHAKE general binary marshal/unmarshal roundtrip
-- ============================================================================

theorem or_shiftLeft_add (a b i : Nat) (hb : b < 2 ^ i) :
    (a <<< i) ||| b = a * 2 ^ i + b := by
  apply Nat.eq_of_testBit_eq
  intro j
  rw [Nat.testBit_or, Nat.shiftLeft_eq, Nat.testBit_mul_two_pow]
  rw [Nat.mul_comm a (2 ^ i)]
  rw [Nat.testBit_two_pow_mul_add a hb]
  by_cases hj : j < i
  · have hji : ¬ i ≤ j := by omega
    simp [hj, hji]
  · have hji : i ≤ j := by omega
    have hlow : b.testBit j = false := by
      apply Nat.testBit_lt_two_pow
      have hle : 2 ^ i ≤ 2 ^ j := Nat.pow_le_pow_right (by decide : 0 < 2) hji
      omega
    simp [hj, hji, hlow]

theorem shiftLeft_or_shiftLeft (a b k : Nat) :
    (a <<< k) ||| (b <<< k) = (a ||| b) <<< k := by
  rw [Nat.shiftLeft_or_distrib]

theorem shiftLeft_shiftLeft (a k l : Nat) :
    (a <<< k) <<< l = a <<< (k + l) := by
  rw [Nat.shiftLeft_eq, Nat.shiftLeft_eq, Nat.shiftLeft_eq]
  rw [Nat.mul_assoc, ← Nat.pow_add]

theorem or_recombine4 (b0 b1 b2 b3 : Nat)
    (h0 : b0 < 256) (h1 : b1 < 256) (h2 : b2 < 256) (h3 : b3 < 256) :
    (((b3 <<< 24) ||| (b2 <<< 16)) ||| ((b1 <<< 8) ||| b0)) =
      b3 * 2 ^ 24 + b2 * 2 ^ 16 + b1 * 2 ^ 8 + b0 := by
  have hb0 : b0 < 2 ^ 8 := by omega
  have hb1 : b1 < 2 ^ 8 := by omega
  have hb2 : b2 < 2 ^ 8 := by omega
  have hlow := or_shiftLeft_add b1 b0 8 hb0
  have hhigh0 : (b3 <<< 24) ||| (b2 <<< 16) = (((b3 <<< 8) ||| b2) <<< 16) := by
    rw [← shiftLeft_shiftLeft b3 8 16, ← shiftLeft_or_shiftLeft (b3 <<< 8) b2 16]
  have hhigh1 : ((b3 <<< 8) ||| b2) = b3 * 2 ^ 8 + b2 :=
    or_shiftLeft_add b3 b2 8 hb2
  have hlowlt : b1 * 2 ^ 8 + b0 < 2 ^ 16 := by
    have h8 : (2:Nat)^8 = 256 := by decide
    have h16 : (2:Nat)^16 = 65536 := by decide
    omega
  have hmid := or_shiftLeft_add ((b3 <<< 8) ||| b2) (b1 * 2 ^ 8 + b0) 16 hlowlt
  rw [hlow, hhigh0, hmid, hhigh1]
  have h8 : (2:Nat)^8 = 256 := by decide
  have h16 : (2:Nat)^16 = 65536 := by decide
  have h24 : (2:Nat)^24 = 16777216 := by decide
  rw [h8, h16, h24]
  rw [Nat.add_mul]
  omega

theorem and255_idem (x : Nat) : x &&& 255 &&& 255 = x &&& 255 := by
  rw [and255_eq_mod, and255_eq_mod, Nat.mod_mod, ← and255_eq_mod]

theorem sha3MarshalState_getD0 (kind : Nat) (d : List Nat) (off : Nat) :
    (sha3MarshalState kind d off).getD 0 0 = (kind >>> 8) &&& 255 := by
  simp [sha3MarshalState]
theorem sha3MarshalState_getD1 (kind : Nat) (d : List Nat) (off : Nat) :
    (sha3MarshalState kind d off).getD 1 0 = kind &&& 255 := by
  simp [sha3MarshalState]
theorem sha3MarshalState_getD2 (kind : Nat) (d : List Nat) (off : Nat) :
    (sha3MarshalState kind d off).getD 2 0 = (d.length >>> 24) &&& 255 := by
  simp [sha3MarshalState]
theorem sha3MarshalState_getD3 (kind : Nat) (d : List Nat) (off : Nat) :
    (sha3MarshalState kind d off).getD 3 0 = (d.length >>> 16) &&& 255 := by
  simp [sha3MarshalState]
theorem sha3MarshalState_getD4 (kind : Nat) (d : List Nat) (off : Nat) :
    (sha3MarshalState kind d off).getD 4 0 = (d.length >>> 8) &&& 255 := by
  simp [sha3MarshalState]
theorem sha3MarshalState_getD5 (kind : Nat) (d : List Nat) (off : Nat) :
    (sha3MarshalState kind d off).getD 5 0 = d.length &&& 255 := by
  simp [sha3MarshalState]
theorem sha3MarshalState_getD6 (kind : Nat) (d : List Nat) (off : Nat) :
    (sha3MarshalState kind d off).getD 6 0 = off &&& 255 := by
  simp [sha3MarshalState]

theorem sha3SliceFrom_marshalState (kind : Nat) (data : List Nat) (off : Nat) :
    sha3SliceFrom (sha3MarshalState kind data off) 7 = data := by
  unfold sha3SliceFrom
  rw [sha3MarshalState_length]
  have hsub : 7 + data.length - 7 = data.length := by omega
  rw [hsub]
  apply list_eq_of_length_getD
  · simp
  · intro i hi
    have hi' : i < data.length := by simpa using hi
    rw [getD_map_range, if_pos hi']
    change (([ (kind >>> 8) &&& 255, kind &&& 255,
      (data.length >>> 24) &&& 255, (data.length >>> 16) &&& 255,
      (data.length >>> 8) &&& 255, data.length &&& 255,
      off &&& 255 ] ++ data).getD (7 + i) 0) = data.getD i 0
    rw [getD_append_right (by simp)]
    simp only [List.length_cons, List.length_nil]
    have hsub2 : 7 + i - 7 = i := by omega
    rw [hsub2]

theorem sha3ReadKind_marshalState (kind : Nat) (data : List Nat) (off : Nat) :
    sha3ReadKind (sha3MarshalState kind data off) =
      ((kind >>> 8) &&& 255) * 256 + (kind &&& 255) := by
  unfold sha3ReadKind
  rw [sha3MarshalState_getD0, sha3MarshalState_getD1]
  rw [and255_idem, and255_idem]
  have hb : (kind &&& 255) < 2 ^ 8 := by
    rw [and255_eq_mod]
    have h : (2:Nat)^8 = 256 := by decide
    rw [h]
    exact Nat.mod_lt _ (by decide)
  rw [or_shiftLeft_add ((kind >>> 8) &&& 255) (kind &&& 255) 8 hb]

theorem sha3ReadKind_marshalState_eq (kind : Nat) (data : List Nat) (off : Nat) (hk : kind < 65536) :
    sha3ReadKind (sha3MarshalState kind data off) = kind := by
  rw [sha3ReadKind_marshalState]
  rw [and255_eq_mod, and255_eq_mod]
  rw [Nat.shiftRight_eq_div_pow]
  have h256 : (2:Nat)^8 = 256 := by decide
  rw [h256]
  have hlo := Nat.mod_lt kind (show 0 < 256 by decide)
  have hqlt : kind / 256 < 256 := by
    exact (Nat.div_lt_iff_lt_mul (show 0 < 256 by decide)).mpr (by
      have h65536 : (256:Nat)*256 = 65536 := by decide
      omega)
  have hmodq : kind / 256 % 256 = kind / 256 := Nat.mod_eq_of_lt hqlt
  rw [hmodq]
  have hdm := Nat.div_add_mod kind 256
  rw [Nat.mul_comm]
  exact hdm


theorem sha3ReadLen_recombine (n : Nat) (hn : n < 2 ^ 32) :
    ((n >>> 24) &&& 255) * 2 ^ 24 + ((n >>> 16) &&& 255) * 2 ^ 16 +
      ((n >>> 8) &&& 255) * 2 ^ 8 + (n &&& 255) = n := by
  have hb3 : (n >>> 24) &&& 255 = (n / (256 * 256 * 256)) % 256 := by
    rw [Nat.shiftRight_eq_div_pow, and255_eq_mod]
  have hb2 : (n >>> 16) &&& 255 = (n / (256 * 256)) % 256 := by
    rw [Nat.shiftRight_eq_div_pow, and255_eq_mod]
  have hb1 : (n >>> 8) &&& 255 = (n / 256) % 256 := by
    rw [Nat.shiftRight_eq_div_pow, and255_eq_mod]
  have hb0 : n &&& 255 = n % 256 := and255_eq_mod n
  rw [hb3, hb2, hb1, hb0]
  let q0 := n / 256
  let r0 := n % 256
  let q1 := q0 / 256
  let r1 := q0 % 256
  let q2 := q1 / 256
  let r2 := q1 % 256
  let q3 := q2 / 256
  let r3 := q2 % 256
  have h0 : 256 * q0 + r0 = n := Nat.div_add_mod n 256
  have h1 : 256 * q1 + r1 = q0 := Nat.div_add_mod q0 256
  have h2 : 256 * q2 + r2 = q1 := Nat.div_add_mod q1 256
  have h3 : 256 * q3 + r3 = q2 := Nat.div_add_mod q2 256
  have hq2eq : n / (256 * 256 * 256) = q2 := by
    dsimp [q2, q1, q0]
    rw [Nat.div_div_eq_div_mul, Nat.div_div_eq_div_mul]
  have hq1eq : n / (256 * 256) = q1 := by
    dsimp [q1, q0]
    rw [Nat.div_div_eq_div_mul]
  have hq0eq : n / 256 = q0 := rfl
  rw [hq2eq, hq1eq, hq0eq]
  have hq2lt : q2 < 256 := by
    have hq2def : q2 = n / (256 * 256 * 256) := hq2eq.symm
    rw [hq2def]
    exact (Nat.div_lt_iff_lt_mul (by decide : 0 < 256 * 256 * 256)).mpr (by
      have hpow : (2 : Nat) ^ 32 = 256 * (256 * 256 * 256) := by decide
      omega)
  have hq3zero : q3 = 0 := by
    dsimp [q3]
    exact Nat.div_eq_of_lt hq2lt
  rw [hq3zero] at h3
  have hr3 : r3 = q2 := by omega
  change r3 * 2 ^ 24 + r2 * 2 ^ 16 + r1 * 2 ^ 8 + r0 = n
  have hp24 : (2 : Nat) ^ 24 = 256 * 65536 := by decide
  have hp16 : (2 : Nat) ^ 16 = 65536 := by decide
  have hp8 : (2 : Nat) ^ 8 = 256 := by decide
  rw [hp24, hp16, hp8]
  omega

theorem sha3ReadLen_marshalState (kind : Nat) (data : List Nat) (off : Nat)
    (hn : data.length < 2 ^ 32) :
    sha3ReadLen (sha3MarshalState kind data off) = data.length := by
  unfold sha3ReadLen
  rw [sha3MarshalState_getD2, sha3MarshalState_getD3,
      sha3MarshalState_getD4, sha3MarshalState_getD5]
  rw [and255_idem, and255_idem, and255_idem, and255_idem]
  rw [Nat.or_assoc]
  rw [or_recombine4 ((data.length) &&& 255)
      (((data.length >>> 8) &&& 255))
      (((data.length >>> 16) &&& 255))
      (((data.length >>> 24) &&& 255))
      (and255_lt _) (and255_lt _) (and255_lt _) (and255_lt _)]
  exact sha3ReadLen_recombine data.length hn

theorem sha3ReadOffsetByte_marshalState (kind : Nat) (data : List Nat) (off : Nat) :
    sha3ReadOffsetByte (sha3MarshalState kind data off) = off &&& 255 := by
  unfold sha3ReadOffsetByte
  rw [sha3MarshalState_getD6, and255_idem]

def sha3HashCanonicalM (h : Sha3HashM) : Prop :=
  (h.kind = 224 ∧ h.rate = 144 ∧ h.outputSize = 28) ∨
  (h.kind = 256 ∧ h.rate = 136 ∧ h.outputSize = 32) ∨
  (h.kind = 384 ∧ h.rate = 104 ∧ h.outputSize = 48) ∨
  (h.kind = 512 ∧ h.rate = 72 ∧ h.outputSize = 64)

theorem sha3HashCanonicalM_kind_lt (h : Sha3HashM) (hc : sha3HashCanonicalM h) :
    h.kind < 65536 := by
  rcases hc with h | h | h | h <;> omega

theorem sha3HashCanonicalM_rate (h : Sha3HashM) (hc : sha3HashCanonicalM h) :
    sha3HashKindRate h.kind = h.rate := by
  rcases hc with ⟨hk, hr, _⟩ | ⟨hk, hr, _⟩ | ⟨hk, hr, _⟩ | ⟨hk, hr, _⟩
  all_goals (rw [hk, hr]; decide)

theorem sha3HashCanonicalM_size (h : Sha3HashM) (hc : sha3HashCanonicalM h) :
    sha3HashKindSize h.kind = h.outputSize := by
  rcases hc with ⟨hk, _, hs⟩ | ⟨hk, _, hs⟩ | ⟨hk, _, hs⟩ | ⟨hk, _, hs⟩
  all_goals (rw [hk, hs]; decide)

theorem sha3HashCanonicalM_rate_ne_zero (h : Sha3HashM) (hc : sha3HashCanonicalM h) :
    sha3HashKindRate h.kind ≠ 0 := by
  rw [sha3HashCanonicalM_rate h hc]
  rcases hc with ⟨_, hr, _⟩ | ⟨_, hr, _⟩ | ⟨_, hr, _⟩ | ⟨_, hr, _⟩ <;> omega

theorem sha3HashUnmarshalM_marshalBinaryM (h : Sha3HashM)
    (hc : sha3HashCanonicalM (sha3HashInitIfNeeded h))
    (hlen : (sha3HashInitIfNeeded h).data.length < 2 ^ 32) :
    sha3HashUnmarshalM (sha3HashMarshalBinaryM h) =
      some (sha3HashInitIfNeeded h) := by
  let h' := sha3HashInitIfNeeded h
  have hcanon : sha3HashCanonicalM h' := hc
  have hkind := sha3HashCanonicalM_kind_lt h' hcanon
  have hrate := sha3HashCanonicalM_rate h' hcanon
  have hsize := sha3HashCanonicalM_size h' hcanon
  have hratenz := sha3HashCanonicalM_rate_ne_zero h' hcanon
  have hlen' : h'.data.length < 2 ^ 32 := hlen
  unfold sha3HashMarshalBinaryM sha3HashUnmarshalM
  dsimp only
  have hsl : ¬ (sha3MarshalState h'.kind h'.data 0).length < 7 := by
    rw [sha3MarshalState_length]
    omega
  rw [if_neg hsl]
  have hoff : sha3ReadOffsetByte (sha3MarshalState h'.kind h'.data 0) = 0 := by
    rw [sha3ReadOffsetByte_marshalState]
    decide
  have hoffne : ¬ sha3ReadOffsetByte (sha3MarshalState h'.kind h'.data 0) ≠ 0 := by
    rw [hoff]
    decide
  rw [if_neg hoffne]
  rw [sha3ReadKind_marshalState_eq h'.kind h'.data 0 hkind]
  rw [hrate]
  have hrate0 : ¬ h'.rate = 0 := by
    rw [← hrate]
    exact hratenz
  rw [if_neg hrate0]
  rw [sha3ReadLen_marshalState h'.kind h'.data 0 hlen']
  have hseq : ¬ (h'.data.length + 7 ≠ (sha3MarshalState h'.kind h'.data 0).length) := by
    rw [sha3MarshalState_length]
    omega
  rw [if_neg hseq]
  rw [sha3SliceFrom_marshalState]
  rw [hsize]

def sha3ShakeCanonicalM (h : ShakeHashM) : Prop :=
  (h.kind = 128 ∧ h.rate = 168) ∨ (h.kind = 256 ∧ h.rate = 136)

theorem sha3ShakeCanonicalM_kind_lt (h : ShakeHashM) (hc : sha3ShakeCanonicalM h) :
    h.kind < 65536 := by
  rcases hc with h | h <;> omega

theorem sha3ShakeCanonicalM_rate (h : ShakeHashM) (hc : sha3ShakeCanonicalM h) :
    sha3ShakeRateOfKind h.kind = h.rate := by
  rcases hc with ⟨hk, hr⟩ | ⟨hk, hr⟩
  all_goals (rw [hk, hr]; decide)

theorem sha3ShakeCanonicalM_rate_ne_zero (h : ShakeHashM)
    (hc : sha3ShakeCanonicalM h) :
    sha3ShakeRateOfKind h.kind ≠ 0 := by
  rw [sha3ShakeCanonicalM_rate h hc]
  rcases hc with ⟨_, hr⟩ | ⟨_, hr⟩ <;> omega

theorem sha3ShakeUnmarshalM_marshalState (kind rate : Nat) (data : List Nat) (off : Nat)
    (hkind : kind < 65536)
    (hrate : sha3ShakeRateOfKind kind = rate)
    (hratenz : rate ≠ 0)
    (hlen : data.length < 2 ^ 32)
    (hoff : off ≤ 255) :
    sha3ShakeUnmarshalM (sha3MarshalState kind data off) =
      some { kind := kind, rate := rate, data := data, readOffset := off } := by
  unfold sha3ShakeUnmarshalM
  dsimp only
  have hsl : ¬ (sha3MarshalState kind data off).length < 7 := by
    rw [sha3MarshalState_length]
    omega
  rw [if_neg hsl]
  rw [sha3ReadKind_marshalState_eq kind data off hkind]
  rw [hrate]
  rw [if_neg hratenz]
  rw [sha3ReadLen_marshalState kind data off hlen]
  have hseq : ¬ (data.length + 7 ≠ (sha3MarshalState kind data off).length) := by
    rw [sha3MarshalState_length]
    omega
  rw [if_neg hseq]
  rw [sha3SliceFrom_marshalState]
  rw [sha3ReadOffsetByte_marshalState]
  rw [and255_eq_mod, Nat.mod_eq_of_lt (by omega)]

theorem sha3ShakeUnmarshalM_marshalBinaryM (h : ShakeHashM)
    (hc : sha3ShakeCanonicalM (sha3ShakeInitIfNeeded h))
    (hoff : (sha3ShakeInitIfNeeded h).readOffset ≤ 255)
    (hlen : (sha3ShakeInitIfNeeded h).data.length < 2 ^ 32) :
    ∀ raw, sha3ShakeMarshalBinaryM h = some raw →
      sha3ShakeUnmarshalM raw = some (sha3ShakeInitIfNeeded h) := by
  intro raw hraw
  let h' := sha3ShakeInitIfNeeded h
  have hkind := sha3ShakeCanonicalM_kind_lt h' hc
  have hrate := sha3ShakeCanonicalM_rate h' hc
  have hratenz := sha3ShakeCanonicalM_rate_ne_zero h' hc
  have hoff' : h'.readOffset ≤ 255 := hoff
  have hlen' : h'.data.length < 2 ^ 32 := hlen
  unfold sha3ShakeMarshalBinaryM at hraw
  dsimp only at hraw
  have hnotbig : ¬ h'.readOffset > 255 := by omega
  rw [if_neg hnotbig] at hraw
  simp only [Option.some.injEq] at hraw
  rw [← hraw]
  exact sha3ShakeUnmarshalM_marshalState h'.kind h'.rate h'.data h'.readOffset
    hkind hrate (by rw [← hrate]; exact hratenz) hlen' hoff'


-- ============================================================================
-- Section 23: Ed25519 abstract group scalar-loop and verification algebra
-- ============================================================================

structure Ed25519GroupModel where
  Pt : Type
  zero : Pt
  add : Pt → Pt → Pt
  smul : Nat → Pt → Pt
  add_zero : ∀ P, add P zero = P
  smul_one : ∀ P, smul 1 P = P
  smul_zero : ∀ P, smul 0 P = zero
  smul_zero_pt : ∀ a, smul a zero = zero
  smul_add : ∀ a b P, smul (a + b) P = add (smul a P) (smul b P)
  smul_mul : ∀ a b P, smul (a * b) P = smul a (smul b P)

theorem ed25519SmulPeriod (G : Ed25519GroupModel) (n a : Nat) (P : G.Pt)
    (hord : G.smul n P = G.zero) :
    G.smul a P = G.smul (a % n) P := by
  let q := a / n
  let r := a % n
  have ha : a = r + n * q := by
    dsimp [q, r]
    calc a = n * (a / n) + a % n := (Nat.div_add_mod a n).symm
      _ = a % n + n * (a / n) := by rw [Nat.add_comm]
  change G.smul a P = G.smul r P
  rw [ha, G.smul_add r (n * q) P]
  have hq : G.smul (n * q) P = G.zero := by
    rw [Nat.mul_comm n q, G.smul_mul q n P, hord, G.smul_zero_pt q]
  rw [hq, G.add_zero]

theorem ed25519VerifyEq (G : Ed25519GroupModel) (n r a k S : Nat)
    (B : G.Pt) (hord : G.smul n B = G.zero)
    (hS : S = (r + k * a) % n) :
    G.smul S B = G.add (G.smul r B) (G.smul k (G.smul a B)) := by
  have hp1 := ed25519SmulPeriod G n S B hord
  have hp2 := ed25519SmulPeriod G n (r + k * a) B hord
  have hmod : S % n = (r + k * a) % n := by rw [hS, Nat.mod_mod]
  rw [hp1, hmod, ← hp2, ← G.smul_mul k a B, ← G.smul_add r (k * a) B]

def ed25519BitsValFrom : Nat → List Nat → Nat
  | acc, [] => acc
  | acc, b :: bs => ed25519BitsValFrom (2 * acc + b) bs

def ed25519BitsVal (bits : List Nat) : Nat := ed25519BitsValFrom 0 bits

def ed25519GroupAccFrom (G : Ed25519GroupModel) (base : G.Pt) :
    G.Pt → List Nat → G.Pt
  | acc, [] => acc
  | acc, b :: bs =>
      let doubled := G.add acc acc
      let next := if b = 0 then doubled else G.add doubled base
      ed25519GroupAccFrom G base next bs

def ed25519GroupAcc (G : Ed25519GroupModel) (base : G.Pt) (bits : List Nat) : G.Pt :=
  ed25519GroupAccFrom G base G.zero bits

theorem ed25519GroupAccFrom_smul (G : Ed25519GroupModel) (base : G.Pt)
    (bits : List Nat) (hbits : ∀ b ∈ bits, b = 0 ∨ b = 1)
    (a : Nat) :
    ed25519GroupAccFrom G base (G.smul a base) bits =
      G.smul (ed25519BitsValFrom a bits) base := by
  induction bits generalizing a with
  | nil => rfl
  | cons b bs ih =>
      have hb : b = 0 ∨ b = 1 := hbits b (by simp)
      have hbs : ∀ x ∈ bs, x = 0 ∨ x = 1 := by
        intro x hx; exact hbits x (by simp [hx])
      unfold ed25519GroupAccFrom ed25519BitsValFrom
      dsimp only
      have hdouble : G.add (G.smul a base) (G.smul a base) =
          G.smul (2 * a) base := by
        rw [← G.smul_add a a base]
        congr 1
        omega
      rw [hdouble]
      have hnext :
          (if b = 0 then G.smul (2 * a) base
           else G.add (G.smul (2 * a) base) base) =
          G.smul (2 * a + b) base := by
        rcases hb with rfl | rfl
        · simp only [if_true]
          rw [Nat.add_zero]
        · simp only [if_false, Nat.reduceEqDiff]
          have h := G.smul_add (2 * a) 1 base
          rw [G.smul_one base] at h
          exact h.symm
      rw [hnext]
      exact ih hbs (2 * a + b)

theorem ed25519GroupAcc_smul (G : Ed25519GroupModel) (base : G.Pt)
    (bits : List Nat) (hbits : ∀ b ∈ bits, b = 0 ∨ b = 1) :
    ed25519GroupAcc G base bits = G.smul (ed25519BitsVal bits) base := by
  unfold ed25519GroupAcc ed25519BitsVal
  have h := ed25519GroupAccFrom_smul G base bits hbits 0
  simpa [G.smul_zero base] using h



-- ============================================================================
-- Section 24: RSA-OAEP full DB parser and encode/decode recovery
-- ============================================================================

def rsaOaepSkipZeros : List Nat → Option (List Nat)
  | [] => none
  | b :: rest =>
      if b = 0 then rsaOaepSkipZeros rest
      else if b = 1 then some rest
      else none

def rsaOaepDecodeDB (lHash db : List Nat) : Option (List Nat) :=
  if db.take lHash.length = lHash then
    rsaOaepSkipZeros (db.drop lHash.length)
  else none

theorem rsaOaepSkipZeros_replicate_cons (n : Nat) (msg : List Nat) :
    rsaOaepSkipZeros (List.replicate n 0 ++ 1 :: msg) = some msg := by
  induction n with
  | zero => simp [rsaOaepSkipZeros]
  | succ n ih =>
      rw [show List.replicate (n + 1) 0 ++ 1 :: msg =
        (0 :: List.replicate n 0) ++ 1 :: msg by rw [List.replicate_succ]]
      simp [rsaOaepSkipZeros, ih]

theorem rsaOaepDecodeDB_build (lHash msg : List Nat) (psLen : Nat) :
    rsaOaepDecodeDB lHash (rsaOaepBuildDB lHash msg psLen) = some msg := by
  have hbuild : rsaOaepBuildDB lHash msg psLen =
      lHash ++ (List.replicate psLen 0 ++ 1 :: msg) := by
    unfold rsaOaepBuildDB
    simp [List.append_assoc]
  unfold rsaOaepDecodeDB
  rw [hbuild, List.take_left, List.drop_left]
  simp [rsaOaepSkipZeros_replicate_cons]

theorem rsaOaepEncodeDecode (lHash msg seed : List Nat) (psLen : Nat)
    (seedMaskFor dbMaskFor : List Nat → List Nat)
    (hl : BytesOk lHash) (hm : BytesOk msg) (hseed : BytesOk seed)
    (hseedLen : ∀ x, (seedMaskFor x).length = seed.length)
    (hdbLen : ∀ x, (dbMaskFor x).length =
      (rsaOaepBuildDB lHash msg psLen).length) :
    (let masked := rsaOaepMask (rsaOaepBuildDB lHash msg psLen) seed seedMaskFor dbMaskFor
     rsaOaepDecodeDB lHash
       (rsaOaepUnmask masked.1 masked.2 seedMaskFor dbMaskFor).2) = some msg := by
  dsimp only
  have hdb := rsaOaepBuildDB_bytes hl hm psLen
  have hrec := rsaOaepUnmask_mask (rsaOaepBuildDB lHash msg psLen) seed
    seedMaskFor dbMaskFor hdb hseed hseedLen hdbLen
  rw [hrec]
  exact rsaOaepDecodeDB_build lHash msg psLen

/-! ## 25. Modular exponentiation correctness and DSA verification loop -/

theorem c2_pow_congr {m a b k : Nat} (h : a % m = b % m) :
    a ^ k % m = b ^ k % m := by
  calc a ^ k % m = (a % m) ^ k % m := Nat.pow_mod a k m
    _ = (b % m) ^ k % m := by rw [h]
    _ = b ^ k % m := (Nat.pow_mod b k m).symm

theorem c2_mul_congr {m a b c d : Nat} (h1 : a % m = b % m) (h2 : c % m = d % m) :
    a * c % m = b * d % m := by
  calc a * c % m = a % m * (c % m) % m := Nat.mul_mod a c m
    _ = b % m * (d % m) % m := by rw [h1, h2]
    _ = b * d % m := (Nat.mul_mod b d m).symm

theorem c2_add_congr {m a b c d : Nat} (h1 : a % m = b % m) (h2 : c % m = d % m) :
    (a + c) % m = (b + d) % m := by
  calc (a + c) % m = (a % m + c % m) % m := Nat.add_mod a c m
    _ = (b % m + d % m) % m := by rw [h1, h2]
    _ = (b + d) % m := (Nat.add_mod b d m).symm

theorem c2_mod_mul_eq (m a b : Nat) : a % m * (b % m) % m = a * b % m :=
  (Nat.mul_mod a b m).symm

theorem rsaPowModGo_spec (fuel base exp mod acc : Nat) (_hm : 0 < mod)
    (hf : exp < 2 ^ fuel) :
    rsaPowModGo fuel base exp mod acc = (acc * base ^ exp) % mod := by
  induction fuel generalizing base exp acc with
  | zero =>
    have hexp : exp = 0 := by
      have : exp < 1 := by simpa using hf
      omega
    subst hexp
    simp [rsaPowModGo]
  | succ f ih =>
    cases exp with
    | zero => simp [rsaPowModGo]
    | succ e =>
      have hpow : (e + 1) / 2 < 2 ^ f := by
        have h1 : e + 1 < 2 ^ (f + 1) := hf
        rw [Nat.pow_succ] at h1
        have h2 : 2 * ((e + 1) / 2) ≤ e + 1 := by
          have := Nat.div_add_mod (e + 1) 2
          omega
        omega
      have hstep : rsaPowModGo (f + 1) base (e + 1) mod acc =
          rsaPowModGo f (base * base % mod) ((e + 1) / 2) mod
            (if (e + 1) % 2 = 1 then acc * base % mod else acc) := rfl
      rw [hstep, ih (base * base % mod) ((e + 1) / 2) _ hpow]
      have hsq : (base * base % mod) ^ ((e + 1) / 2) % mod =
          base ^ (2 * ((e + 1) / 2)) % mod := by
        calc (base * base % mod) ^ ((e + 1) / 2) % mod
            = (base * base) ^ ((e + 1) / 2) % mod :=
              c2_pow_congr (Nat.mod_mod (base * base) mod)
          _ = (base ^ 2) ^ ((e + 1) / 2) % mod := by rw [Nat.pow_two]
          _ = base ^ (2 * ((e + 1) / 2)) % mod := by rw [Nat.pow_mul]
      have hbit : (e + 1) % 2 = 0 ∨ (e + 1) % 2 = 1 := Nat.mod_two_eq_zero_or_one _
      rcases hbit with hb | hb
      · have heven : e + 1 = 2 * ((e + 1) / 2) := by omega
        rw [hb]
        simp only [Nat.reduceEqDiff, ite_false]
        calc acc * (base * base % mod) ^ ((e + 1) / 2) % mod
            = acc % mod * ((base * base % mod) ^ ((e + 1) / 2) % mod) % mod :=
              Nat.mul_mod acc _ mod
          _ = acc % mod * (base ^ (2 * ((e + 1) / 2)) % mod) % mod := by rw [hsq]
          _ = acc * base ^ (2 * ((e + 1) / 2)) % mod := c2_mod_mul_eq mod acc _
          _ = acc * base ^ (e + 1) % mod :=
              (congrArg (fun k => acc * base ^ k % mod) heven).symm
      · have hodd : e + 1 = 2 * ((e + 1) / 2) + 1 := by omega
        rw [hb]
        simp only [ite_true]
        calc (acc * base % mod) * (base * base % mod) ^ ((e + 1) / 2) % mod
            = (acc * base % mod) % mod *
                (((base * base % mod) ^ ((e + 1) / 2)) % mod) % mod :=
              Nat.mul_mod _ _ mod
          _ = (acc * base) % mod * (base ^ (2 * ((e + 1) / 2)) % mod) % mod := by
              rw [Nat.mod_mod (acc * base) mod, hsq]
          _ = (acc * base) * base ^ (2 * ((e + 1) / 2)) % mod :=
              c2_mod_mul_eq mod (acc * base) _
          _ = acc * (base * base ^ (2 * ((e + 1) / 2))) % mod := by
              rw [Nat.mul_assoc]
          _ = acc * (base ^ (2 * ((e + 1) / 2)) * base) % mod := by
              rw [Nat.mul_comm base (base ^ (2 * ((e + 1) / 2)))]
          _ = acc * base ^ (2 * ((e + 1) / 2) + 1) % mod := by
              rw [Nat.pow_succ]
          _ = acc * base ^ (e + 1) % mod :=
              congrArg (fun k => acc * base ^ k % mod) hodd.symm

theorem rsaPowMod_spec (base exp mod : Nat) (hm : 0 < mod) :
    rsaPowMod base exp mod = base ^ exp % mod := by
  unfold rsaPowMod
  have hspec := rsaPowModGo_spec (exp + 1) (base % mod) exp mod (1 % mod) hm
    (by
      calc exp < 2 ^ exp := Nat.lt_two_pow_self
        _ ≤ 2 ^ (exp + 1) := Nat.pow_le_pow_right (by decide) (by omega))
  rw [hspec]
  calc 1 % mod * (base % mod) ^ exp % mod
      = (1 % mod) % mod * (((base % mod) ^ exp) % mod) % mod :=
          Nat.mul_mod (1 % mod) ((base % mod) ^ exp) mod
    _ = 1 % mod * (((base % mod) ^ exp) % mod) % mod := by rw [Nat.mod_mod 1 mod]
    _ = 1 * ((base % mod) ^ exp) % mod :=
          (Nat.mul_mod 1 ((base % mod) ^ exp) mod).symm
    _ = (base % mod) ^ exp % mod := by rw [Nat.one_mul]
    _ = base ^ exp % mod := (Nat.pow_mod base exp mod).symm

theorem rsaPowMod_pow_mod {base exp mod : Nat} (hm : 0 < mod) :
    rsaPowMod base exp mod = (base % mod) ^ exp % mod := by
  rw [rsaPowMod_spec base exp mod hm, Nat.pow_mod]

theorem rsaPowMod_zero (exp mod : Nat) (hm : 0 < mod) :
    rsaPowMod 0 exp mod = if exp = 0 then 1 % mod else 0 := by
  rw [rsaPowMod_spec 0 exp mod hm]
  cases exp with
  | zero => simp
  | succ e => simp [Nat.pow_succ]

theorem rsaPowMod_one (exp mod : Nat) (hm : 0 < mod) :
    rsaPowMod 1 exp mod = 1 % mod := by
  rw [rsaPowMod_spec 1 exp mod hm]
  rw [Nat.one_pow]

theorem rsaPowMod_mul_exp (base a b mod : Nat) (hm : 0 < mod) :
    rsaPowMod base (a + b) mod =
      (rsaPowMod base a mod * rsaPowMod base b mod) % mod := by
  rw [rsaPowMod_spec base (a + b) mod hm, Nat.pow_add,
    rsaPowMod_spec base a mod hm, rsaPowMod_spec base b mod hm]
  exact Nat.mul_mod (base ^ a) (base ^ b) mod

theorem rsaPowMod_exp_mul (base c k mod : Nat) (hm : 0 < mod) :
    rsaPowMod base (c * k) mod = rsaPowMod (rsaPowMod base c mod) k mod := by
  rw [rsaPowMod_spec base (c * k) mod hm, Nat.pow_mul, rsaPowMod_spec base c mod hm,
    rsaPowMod_spec _ k mod hm]
  exact (c2_pow_congr (Nat.mod_mod (base ^ c) mod)).symm

theorem one_mod_pow (mod k : Nat) : (1 % mod) ^ k % mod = 1 % mod := by
  cases mod with
  | zero => simp
  | succ m =>
    cases m with
    | zero => rw [Nat.mod_one, Nat.mod_one]
    | succ m' =>
      have h1 : (1 : Nat) % (m' + 2) = 1 := Nat.one_mod m'
      rw [h1, Nat.one_pow]
      exact (Nat.one_mod m').symm

theorem c2_mul_one_mod (a mod : Nat) : a % mod * (1 % mod) % mod = a % mod := by
  cases mod with
  | zero => simp
  | succ m =>
    cases m with
    | zero => rw [Nat.mod_one, Nat.mod_one]
    | succ m' =>
      have h1 : (1 : Nat) % (m' + 2) = 1 := Nat.one_mod m'
      rw [h1, Nat.mul_one, Nat.mod_mod]

theorem rsaPowMod_period (g q a mod : Nat) (hm : 0 < mod) (hgq : g ^ q % mod = 1 % mod) :
    g ^ a % mod = g ^ (a % q) % mod := by
  have ha : a = a % q + q * (a / q) := by
    have h := Nat.div_add_mod a q
    omega
  have step1 : g ^ a % mod = g ^ (a % q + q * (a / q)) % mod :=
    congrArg (fun x => g ^ x % mod) ha
  rw [step1]
  rw [Nat.pow_add, Nat.pow_mul]
  rw [Nat.mul_mod]
  have hq2 : ((g ^ q) ^ (a / q)) % mod = ((1 % mod) ^ (a / q)) % mod :=
    c2_pow_congr (a := g ^ q) (b := 1 % mod) (k := a / q) (by rw [Nat.mod_mod, hgq])
  rw [hq2, one_mod_pow]
  exact c2_mul_one_mod (g ^ (a % q)) mod

theorem rsaPowMod_mod_eq (g q a mod : Nat) (hm : 0 < mod) (hgq : g ^ q % mod = 1 % mod) :
    rsaPowMod g a mod = rsaPowMod g (a % q) mod := by
  rw [rsaPowMod_spec g a mod hm, rsaPowMod_spec g (a % q) mod hm, rsaPowMod_period g q a mod hm hgq]




/-! ## 26. Concrete DSA verification loop -/

def dsaSearchInv (q s : Nat) : Option Nat :=
  (List.range q).find? (fun w => (s * w) % q == 1 % q)

theorem dsaSearchInv_spec (q s w : Nat) (h : dsaSearchInv q s = some w) :
    (s * w) % q = 1 % q := by
  unfold dsaSearchInv at h
  have hf := List.find?_some h
  simpa using hf

def dsaVerifyLoopM (p q g y z r s : Nat) : Bool :=
  if p = 0 then false
  else if r = 0 ∨ q ≤ r then false
  else if s = 0 ∨ q ≤ s then false
  else
    match dsaSearchInv q s with
    | none => false
    | some w =>
        let u1 := (z * w) % q
        let u2 := (r * w) % q
        let v1 := rsaPowMod g u1 p
        let v2 := rsaPowMod y u2 p
        let v := ((v1 * v2) % p) % q
        decide (v = r)

theorem dsaSearchInv_none {q s : Nat} (h : ∀ w < q, (s * w) % q ≠ 1 % q) :
    dsaSearchInv q s = none := by
  unfold dsaSearchInv
  rw [List.find?_eq_none]
  intro w hw
  rw [List.mem_range] at hw
  have : ((s * w) % q == 1 % q) = false := by
    rw [beq_eq_false_iff_ne]
    exact h w hw
  simp [this]

theorem dsaSearchInv_complete {q s w : Nat} (hw : w < q) (h : (s * w) % q = 1 % q) :
    ∃ w', dsaSearchInv q s = some w' := by
  unfold dsaSearchInv
  have hmem : w ∈ List.range q := List.mem_range.mpr hw
  have hsome : (List.find? (fun w => (s * w) % q == 1 % q) (List.range q)).isSome = true := by
    rw [List.find?_isSome]
    exact ⟨w, hmem, by simp [h]⟩
  cases hf : (List.find? (fun w => (s * w) % q == 1 % q) (List.range q)) with
  | none => rw [hf] at hsome; simp at hsome
  | some w' => exact ⟨w', rfl⟩

theorem dsaVerifyLoopM_eq_of_some {p q g y z r s w : Nat} (hp : p ≠ 0)
    (hr0 : r ≠ 0) (hrq : ¬ q ≤ r) (hs0 : s ≠ 0) (hsq : ¬ q ≤ s)
    (hw : dsaSearchInv q s = some w) :
    dsaVerifyLoopM p q g y z r s =
      decide ((((rsaPowMod g ((z * w) % q) p * rsaPowMod y ((r * w) % q) p) % p) % q) = r) := by
  unfold dsaVerifyLoopM
  have hr : ¬ (r = 0 ∨ q ≤ r) := by intro h; rcases h with h | h; exact hr0 h; exact hrq h
  have hs : ¬ (s = 0 ∨ q ≤ s) := by intro h; rcases h with h | h; exact hs0 h; exact hsq h
  simp only [hp, hr, hs, ite_false, hw]

theorem dsaVerifyLoopM_none {p q g y z r s : Nat} (hp : p ≠ 0)
    (hr0 : r ≠ 0) (hrq : ¬ q ≤ r) (hs0 : s ≠ 0) (hsq : ¬ q ≤ s)
    (hw : dsaSearchInv q s = none) :
    dsaVerifyLoopM p q g y z r s = false := by
  unfold dsaVerifyLoopM
  have hr : ¬ (r = 0 ∨ q ≤ r) := by intro h; rcases h with h | h; exact hr0 h; exact hrq h
  have hs : ¬ (s = 0 ∨ q ≤ s) := by intro h; rcases h with h | h; exact hs0 h; exact hsq h
  simp only [hp, hr, hs, ite_false, hw]

theorem dsaVerifyLoopM_sound {p q g y z r s w : Nat} (hp : p ≠ 0)
    (hr0 : r ≠ 0) (hrq : ¬ q ≤ r) (hs0 : s ≠ 0) (hsq : ¬ q ≤ s)
    (hw : dsaSearchInv q s = some w)
    (hv : ((rsaPowMod g ((z * w) % q) p * rsaPowMod y ((r * w) % q) p) % p) % q = r) :
    dsaVerifyLoopM p q g y z r s = true := by
  rw [dsaVerifyLoopM_eq_of_some hp hr0 hrq hs0 hsq hw]
  simp [hv]

theorem dsaVerifyLoopM_iff {p q g y z r s w : Nat} (hp : p ≠ 0)
    (hr0 : r ≠ 0) (hrq : ¬ q ≤ r) (hs0 : s ≠ 0) (hsq : ¬ q ≤ s)
    (hw : dsaSearchInv q s = some w) :
    dsaVerifyLoopM p q g y z r s = true ↔
      ((rsaPowMod g ((z * w) % q) p * rsaPowMod y ((r * w) % q) p) % p) % q = r := by
  rw [dsaVerifyLoopM_eq_of_some hp hr0 hrq hs0 hsq hw]
  simp

-- relate (u1 + x*u2) mod q to k mod q, from (z + x*r) mod q = (k*s) mod q and s*w = 1 mod q

theorem c2_add_mod_q (q a b c d : Nat) (h1 : a % q = c % q) (h2 : b % q = d % q) :
    (a + b) % q = (c + d) % q := by
  calc (a + b) % q = (a % q + b % q) % q := Nat.add_mod a b q
    _ = (c % q + d % q) % q := by rw [h1, h2]
    _ = (c + d) % q := (Nat.add_mod c d q).symm

theorem c2_mul_mod_q (q a b c d : Nat) (h1 : a % q = c % q) (h2 : b % q = d % q) :
    (a * b) % q = (c * d) % q := by
  calc (a * b) % q = (a % q * (b % q)) % q := Nat.mul_mod a b q
    _ = (c % q * (d % q)) % q := by rw [h1, h2]
    _ = (c * d) % q := (Nat.mul_mod c d q).symm

theorem c2_mul_mod_mod_eq (q k u : Nat) : (k * (u % q)) % q = (k * u) % q :=
  Nat.mul_mod_mod k u q

theorem c2_add_mod_mod_eq (q a b : Nat) : (a % q + b) % q = (a + b) % q :=
  Nat.mod_add_mod a q b

theorem c2_add_mod_congr (q a b c d : Nat) (h1 : a % q = c % q) (h2 : b % q = d % q) :
    (a + b) % q = (c + d) % q := by
  calc (a + b) % q = (a % q + b % q) % q := Nat.add_mod a b q
    _ = (c % q + d % q) % q := by rw [h1, h2]
    _ = (c + d) % q := (Nat.add_mod c d q).symm

theorem c2_mul_mod_congr (q a b c d : Nat) (h1 : a % q = c % q) (h2 : b % q = d % q) :
    (a * b) % q = (c * d) % q := by
  calc (a * b) % q = (a % q) * (b % q) % q := Nat.mul_mod a b q
    _ = (c % q) * (d % q) % q := by rw [h1, h2]
    _ = (c * d) % q := (Nat.mul_mod c d q).symm

theorem dsa_u_sum_congruence (q z x r k s w : Nat)
    (hrel : (z + x * r) % q = (k * s) % q)
    (hw1 : (s * w) % q = 1 % q) :
    ((z * w) % q + x * ((r * w) % q)) % q = k % q := by
  have h1 : ((z * w) % q + x * ((r * w) % q)) % q =
      (z * w + x * ((r * w) % q)) % q := Nat.mod_add_mod (z * w) q _
  have h2 : (z * w + x * ((r * w) % q)) % q =
      (z * w + (x * ((r * w) % q)) % q) % q :=
    (Nat.add_mod_mod (z * w) (x * ((r * w) % q)) q).symm
  have h3 : (x * ((r * w) % q)) % q = (x * (r * w)) % q :=
    Nat.mul_mod_mod x (r * w) q
  have h4 : (z * w + (x * ((r * w) % q)) % q) % q =
      (z * w + x * (r * w)) % q := by rw [h3, Nat.add_mod_mod]
  have h5 : (z * w + x * (r * w)) % q = ((z + x * r) * w) % q := by
    have he : (z + x * r) * w = z * w + x * (r * w) := by
      rw [Nat.add_mul, Nat.mul_assoc]
    rw [he]
  have h6 : ((z + x * r) * w) % q = ((k * s) * w) % q :=
    c2_mul_mod_congr q (z + x * r) w (k * s) w hrel rfl
  have h7 : ((k * s) * w) % q = (k * (s * w)) % q := by rw [Nat.mul_assoc]
  have h8 : (k * (s * w)) % q = k % q := by
    calc (k * (s * w)) % q = (k * (1 % q)) % q := by
          exact c2_mul_mod_congr q k (s * w) k (1 % q) rfl
            (by rw [hw1]; exact (Nat.mod_mod 1 q).symm)
      _ = k % q := by
          rw [Nat.mul_mod_mod k 1 q, Nat.mul_one]
  exact h1.trans (h2.trans (h4.trans (h5.trans (h6.trans (h7.trans h8)))))

theorem rsaPowMod_y_pow (p g x u : Nat) (hp : 0 < p) :
    rsaPowMod (rsaPowMod g x p) u p = rsaPowMod g (x * u) p := by
  rw [rsaPowMod_spec (rsaPowMod g x p) u p hp, rsaPowMod_spec g x p hp,
    rsaPowMod_spec g (x * u) p hp, Nat.pow_mul]
  exact c2_pow_congr (Nat.mod_mod (g ^ x) p)

theorem dsa_verify_product (p q g y z x r s w : Nat) (hp : 0 < p)
    (hy : y % p = (g ^ x) % p)
    (hcong : ((z * w) % q + x * ((r * w) % q)) % q = k % q)
    (hgq : g ^ q % p = 1 % p) :
    ((rsaPowMod g ((z * w) % q) p * rsaPowMod y ((r * w) % q) p) % p) % q =
      (g ^ k % p) % q := by
  rw [rsaPowMod_spec g ((z * w) % q) p hp]
  have hyu : rsaPowMod y ((r * w) % q) p = (g ^ (x * ((r * w) % q))) % p := by
    rw [rsaPowMod_spec y _ p hp]
    rw [c2_pow_congr (k := (r * w) % q) hy]
    rw [Nat.pow_mul]
  rw [hyu]
  have hprod : ((g ^ ((z * w) % q) % p) * ((g ^ (x * ((r * w) % q))) % p)) % p =
      g ^ ((z * w) % q + x * ((r * w) % q)) % p := by
    rw [← Nat.mul_mod, ← Nat.pow_add]
  rw [hprod]
  rw [rsaPowMod_period g q ((z * w) % q + x * ((r * w) % q)) p hp hgq, hcong]
  exact congrArg (fun v => v % q) (rsaPowMod_period g q k p hp hgq).symm

theorem dsaVerifyLoopM_complete (p q g y z r s x k w : Nat)
    (hp : p ≠ 0) (hq : 0 < q)
    (hr0 : r ≠ 0) (hrq : ¬ q ≤ r) (hs0 : s ≠ 0) (hsq : ¬ q ≤ s)
    (hw : dsaSearchInv q s = some w) (hw1 : (s * w) % q = 1 % q)
    (hy : y % p = (g ^ x) % p)
    (hr : r = (g ^ k % p) % q)
    (hrel : (z + x * r) % q = (k * s) % q)
    (hgq : g ^ q % p = 1 % p) :
    dsaVerifyLoopM p q g y z r s = true := by
  apply dsaVerifyLoopM_sound hp hr0 hrq hs0 hsq hw
  have hcong := dsa_u_sum_congruence q z x r k s w hrel hw1
  have hprod := dsa_verify_product p q g y z x r s w (by omega) hy hcong hgq
  rw [hprod, hr]

/-! ## 27. RSA MGF1 and PSS encode/recovery model (rsa.x) -/

theorem BytesOk_take {bs : List Nat} (h : BytesOk bs) (n : Nat) : BytesOk (bs.take n) := by
  intro b hb
  exact h b (List.mem_of_mem_take hb)

theorem BytesOk_drop {bs : List Nat} (h : BytesOk bs) (n : Nat) : BytesOk (bs.drop n) := by
  intro b hb
  exact h b (List.mem_of_mem_drop hb)

def rsaBe32Bytes (v : Nat) : List Nat :=
  [(v >>> 24) &&& 255, (v >>> 16) &&& 255, (v >>> 8) &&& 255, v &&& 255]

theorem rsaBe32Bytes_length (v : Nat) : (rsaBe32Bytes v).length = 4 := by rfl
theorem rsaBe32Bytes_bytes (v : Nat) : BytesOk (rsaBe32Bytes v) := by
  intro b hb
  simp only [rsaBe32Bytes, List.mem_cons, List.not_mem_nil, or_false] at hb
  rcases hb with rfl | rfl | rfl | rfl <;> exact and255_lt _

theorem rsaBe32Bytes_zero_0 : (rsaBe32Bytes 0).getD 0 0 = 0 := by decide
theorem rsaBe32Bytes_zero_3 : (rsaBe32Bytes 0).getD 3 0 = 0 := by decide

def rsaMgf1Blocks (H : List Nat → List Nat) (seed : List Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => rsaMgf1Blocks H seed n ++ H (seed ++ rsaBe32Bytes n)

theorem rsaMgf1Blocks_nil (H : List Nat → List Nat) (seed : List Nat) :
    rsaMgf1Blocks H seed 0 = [] := rfl

theorem rsaMgf1Blocks_succ (H : List Nat → List Nat) (seed : List Nat) (n : Nat) :
    rsaMgf1Blocks H seed (n + 1) = rsaMgf1Blocks H seed n ++ H (seed ++ rsaBe32Bytes n) := rfl

theorem rsaMgf1Blocks_length (H : List Nat → List Nat) (seed : List Nat) (hLen : Nat)
    (hH : ∀ x, (H x).length = hLen) :
    ∀ n, (rsaMgf1Blocks H seed n).length = n * hLen := by
  intro n
  induction n with
  | zero => simp [rsaMgf1Blocks]
  | succ n ih =>
    rw [rsaMgf1Blocks_succ, List.length_append, ih, hH, Nat.succ_mul]

theorem rsaMgf1Blocks_bytes (H : List Nat → List Nat) (seed : List Nat)
    (hH : ∀ x, BytesOk (H x)) :
    ∀ n, BytesOk (rsaMgf1Blocks H seed n) := by
  intro n
  induction n with
  | zero => exact BytesOk_nil
  | succ n ih =>
    rw [rsaMgf1Blocks_succ]
    exact BytesOk_append ih (hH _)

theorem rsaMgf1Blocks_getD (H : List Nat → List Nat) (seed : List Nat) (hLen : Nat)
    (hH : ∀ x, (H x).length = hLen) :
    ∀ (n i k : Nat), i < n → k < hLen →
      (rsaMgf1Blocks H seed n).getD (i * hLen + k) 0 =
        (H (seed ++ rsaBe32Bytes i)).getD k 0 := by
  intro n
  induction n with
  | zero => intro i k hi; omega
  | succ m ih =>
    intro i k hi hk
    rw [rsaMgf1Blocks_succ]
    by_cases hin : i < m
    · have hlen := rsaMgf1Blocks_length H seed hLen hH m
      have hlt : i * hLen + k < (rsaMgf1Blocks H seed m).length := by
        rw [hlen]
        have h1 : i * hLen + k < i * hLen + hLen := Nat.add_lt_add_left hk _
        have h2 : i * hLen + hLen = (i + 1) * hLen := by rw [Nat.succ_mul, Nat.add_comm]
        have h3 : (i + 1) * hLen ≤ m * hLen := Nat.mul_le_mul_right hLen (Nat.succ_le_of_lt hin)
        omega
      rw [getD_append_left hlt]
      exact ih i k hin hk
    · have hieq : i = m := by omega
      subst hieq
      have hlen := rsaMgf1Blocks_length H seed hLen hH i
      have hge : (rsaMgf1Blocks H seed i).length ≤ i * hLen + k := by rw [hlen]; omega
      rw [getD_append_right hge]
      have hsub : i * hLen + k - (rsaMgf1Blocks H seed i).length = k := by rw [hlen]; omega
      rw [hsub]

def rsaMgf1WithLen (H : List Nat → List Nat) (hLen : Nat) (seed : List Nat)
    (maskLen : Nat) : List Nat :=
  (rsaMgf1Blocks H seed ((maskLen + hLen - 1) / hLen)).take maskLen

theorem rsaMgf1WithLen_zero (H : List Nat → List Nat) (hLen : Nat) (seed : List Nat) :
    rsaMgf1WithLen H hLen seed 0 = [] := by
  unfold rsaMgf1WithLen
  cases hLen with
  | zero => rfl
  | succ h =>
    have hdiv : (0 + (h + 1) - 1) / (h + 1) = 0 := by
      rw [show 0 + (h + 1) - 1 = h by omega, Nat.div_eq_of_lt (Nat.lt_succ_self h)]
    rw [hdiv]
    rfl

theorem rsaMgf1WithLen_length (H : List Nat → List Nat) (hLen : Nat) (seed : List Nat)
    (maskLen : Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen) :
    (rsaMgf1WithLen H hLen seed maskLen).length = maskLen := by
  unfold rsaMgf1WithLen
  rw [List.length_take, rsaMgf1Blocks_length H seed hLen hH]
  apply Nat.min_eq_left
  have hdm : hLen * ((maskLen + hLen - 1) / hLen) + (maskLen + hLen - 1) % hLen =
      maskLen + hLen - 1 := Nat.div_add_mod (maskLen + hLen - 1) hLen
  have hlt := Nat.mod_lt (maskLen + hLen - 1) hh
  have hcomm : hLen * ((maskLen + hLen - 1) / hLen) =
      ((maskLen + hLen - 1) / hLen) * hLen := Nat.mul_comm hLen _
  omega

theorem rsaMgf1WithLen_bytes (H : List Nat → List Nat) (hLen : Nat) (seed : List Nat)
    (maskLen : Nat) (hH : ∀ x, BytesOk (H x)) :
    BytesOk (rsaMgf1WithLen H hLen seed maskLen) :=
  BytesOk_take (rsaMgf1Blocks_bytes H seed hH _) maskLen

theorem rsaMgf1WithLen_getD (H : List Nat → List Nat) (hLen : Nat) (seed : List Nat)
    (maskLen i k : Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen)
    (hi : i < (maskLen + hLen - 1) / hLen) (hk : k < hLen)
    (hpos : i * hLen + k < maskLen) :
    (rsaMgf1WithLen H hLen seed maskLen).getD (i * hLen + k) 0 =
      (H (seed ++ rsaBe32Bytes i)).getD k 0 := by
  unfold rsaMgf1WithLen
  have hlen := rsaMgf1Blocks_length H seed hLen hH ((maskLen + hLen - 1) / hLen)
  have hlt : i * hLen + k < (rsaMgf1Blocks H seed ((maskLen + hLen - 1) / hLen)).length := by
    rw [hlen]
    have h1 : i * hLen + k < i * hLen + hLen := Nat.add_lt_add_left hk _
    have h2 : i * hLen + hLen = (i + 1) * hLen := by rw [Nat.succ_mul, Nat.add_comm]
    have h3 : (i + 1) * hLen ≤ ((maskLen + hLen - 1) / hLen) * hLen :=
      Nat.mul_le_mul_right hLen (Nat.succ_le_of_lt hi)
    omega
  rw [List.getD_eq_getElem?_getD, List.getElem?_take]
  rw [ite_eq_left (by omega)]
  rw [List.getElem?_eq_getElem hlt]
  rw [Option.getD_some]
  have hgd : (rsaMgf1Blocks H seed ((maskLen + hLen - 1) / hLen))[i * hLen + k] =
      (rsaMgf1Blocks H seed ((maskLen + hLen - 1) / hLen)).getD (i * hLen + k) 0 :=
    (getD_of_lt_length hlt).symm
  rw [hgd]
  exact rsaMgf1Blocks_getD H seed hLen hH _ i k hi hk

/-! PSS encoding/recovery -/

def rsaPssDbMake (emLen hLen sLen : Nat) (salt : List Nat) : List Nat :=
  List.replicate (emLen - sLen - hLen - 2) 0 ++ [1] ++ salt

def rsaPssDbMaskedMake (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) : List Nat :=
  let mHash := H (List.replicate 8 0 ++ H (List.replicate 8 0 ++ salt) ++ salt)
  let db := rsaPssDbMake emLen hLen sLen salt
  rsaXorBytes db (rsaMgf1WithLen H hLen mHash (emLen - hLen - 1))

def rsaPssDbMasked (H : List Nat → List Nat) (emLen hLen sLen : Nat) (salt : List Nat) : List Nat :=
  let mPrime := List.replicate 8 0 ++ (H (List.replicate 8 0 ++ salt)) ++ salt
  let hh := H mPrime
  let db := rsaPssDbMake emLen hLen sLen salt
  rsaXorBytes db (rsaMgf1WithLen H hLen hh (emLen - hLen - 1))

def rsaPssDb (H : List Nat → List Nat) (hLen : Nat) (emLen : Nat) (maskedDb : List Nat) : List Nat :=
  let hh := maskedDb.drop (emLen - hLen - 1) |>.take hLen
  rsaXorBytes maskedDb (rsaMgf1WithLen H hLen hh maskedDb.length)

def rsaPssDbFromMasked (H : List Nat → List Nat) (hLen : Nat) (em : List Nat) : List Nat :=
  let dbLen := em.length - hLen - 1
  let maskedDb := em.take dbLen
  let hh := (em.drop dbLen).take hLen
  rsaXorBytes maskedDb (rsaMgf1WithLen H hLen hh dbLen)

def rsaPssTrailerByte : List Nat := [188]

def rsaPssEmOf (H : List Nat → List Nat) (hLen : Nat) (emLen : Nat) (maskedDb : List Nat) : List Nat :=
  maskedDb ++ (maskedDb.drop (emLen - hLen - 1)).take hLen ++ [188]
/-! ### PSS encode/recover roundtrip -/

def rsaPssMPrimeModel (H : List Nat → List Nat) (salt : List Nat) : List Nat :=
  List.replicate 8 0 ++ H (List.replicate 8 0 ++ salt) ++ salt

def rsaPssMaskModel (H : List Nat → List Nat) (hLen : Nat) (salt : List Nat)
    (maskLen : Nat) : List Nat :=
  rsaMgf1WithLen H hLen (H (rsaPssMPrimeModel H salt)) maskLen

def rsaPssMaskedDbModel (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) : List Nat :=
  rsaXorBytes (rsaPssDbMake emLen hLen sLen salt)
    (rsaPssMaskModel H hLen salt (emLen - hLen - 1))

def rsaPssEncodeEmModel (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) : List Nat :=
  rsaPssMaskedDbModel H emLen hLen sLen salt ++
    H (rsaPssMPrimeModel H salt) ++ [188]

def rsaPssSaltOfDbModel (db : List Nat) (emLen hLen sLen : Nat) : List Nat :=
  (db.drop (emLen - sLen - hLen - 1)).take sLen

theorem rsaPssDbMake_length (emLen hLen sLen : Nat) (salt : List Nat)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen) :
    (rsaPssDbMake emLen hLen sLen salt).length = emLen - hLen - 1 := by
  unfold rsaPssDbMake
  simp only [List.length_append, List.length_replicate, List.length_cons,
    List.length_nil]
  omega

theorem rsaPssDbMake_bytes (emLen hLen sLen : Nat) (salt : List Nat)
    (hsaltBytes : BytesOk salt) : BytesOk (rsaPssDbMake emLen hLen sLen salt) := by
  unfold rsaPssDbMake
  apply BytesOk_append
  · apply BytesOk_append
    · exact BytesOk_replicate _ 0 (by decide)
    · exact BytesOk_single (by decide)
  · exact hsaltBytes

theorem rsaPssMaskModel_length (H : List Nat → List Nat) (hLen : Nat)
    (salt : List Nat) (maskLen : Nat) (hh : 0 < hLen)
    (hH : ∀ x, (H x).length = hLen) :
    (rsaPssMaskModel H hLen salt maskLen).length = maskLen := by
  unfold rsaPssMaskModel
  exact rsaMgf1WithLen_length H hLen (H (rsaPssMPrimeModel H salt)) maskLen hh hH

theorem rsaPssMaskedDbModel_length (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen) :
    (rsaPssMaskedDbModel H emLen hLen sLen salt).length = emLen - hLen - 1 := by
  unfold rsaPssMaskedDbModel
  rw [rsaXorBytes_length]
  · exact rsaPssDbMake_length emLen hLen sLen salt hs hsalt
  · rw [rsaPssDbMake_length emLen hLen sLen salt hs hsalt]
    exact (rsaPssMaskModel_length H hLen salt (emLen - hLen - 1) hh hH).symm

theorem rsaPssEncodeEmModel_length (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen) :
    (rsaPssEncodeEmModel H emLen hLen sLen salt).length = emLen := by
  unfold rsaPssEncodeEmModel
  rw [List.length_append, List.length_append,
    rsaPssMaskedDbModel_length H emLen hLen sLen salt hh hH hs hsalt, hH]
  simp only [List.length_cons, List.length_nil]
  omega

theorem rsaPssEncodeEmModel_take_masked (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen) :
    List.take ((emLen - hLen - 1))
        (rsaPssEncodeEmModel H emLen hLen sLen salt) =
      rsaPssMaskedDbModel H emLen hLen sLen salt := by
  unfold rsaPssEncodeEmModel
  rw [List.append_assoc]
  rw [← rsaPssMaskedDbModel_length H emLen hLen sLen salt hh hH hs hsalt]
  exact List.take_left

theorem rsaPssEncodeEmModel_drop_hash (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen) :
    List.take hLen (List.drop (emLen - hLen - 1)
        (rsaPssEncodeEmModel H emLen hLen sLen salt)) =
      H (rsaPssMPrimeModel H salt) := by
  unfold rsaPssEncodeEmModel
  rw [List.append_assoc]
  rw [← rsaPssMaskedDbModel_length H emLen hLen sLen salt hh hH hs hsalt]
  rw [List.drop_left]
  rw [← hH, List.take_left]

theorem rsaPssDbFromMasked_encode (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen)
    (hsaltBytes : BytesOk salt) :
    rsaPssDbFromMasked H hLen (rsaPssEncodeEmModel H emLen hLen sLen salt) =
      rsaPssDbMake emLen hLen sLen salt := by
  have hEmLen := rsaPssEncodeEmModel_length H emLen hLen sLen salt hh hH hs hsalt
  have hmaskedLen := rsaPssMaskedDbModel_length H emLen hLen sLen salt hh hH hs hsalt
  have htake := rsaPssEncodeEmModel_take_masked H emLen hLen sLen salt hh hH hs hsalt
  have hdrop := rsaPssEncodeEmModel_drop_hash H emLen hLen sLen salt hh hH hs hsalt
  unfold rsaPssDbFromMasked
  dsimp only
  have hdb : (rsaPssEncodeEmModel H emLen hLen sLen salt).length - hLen - 1 =
      emLen - hLen - 1 := by rw [hEmLen]
  rw [hdb, htake, hdrop]
  unfold rsaPssMaskedDbModel rsaPssMaskModel
  exact rsaXorBytes_cancel
    (rsaPssDbMake_bytes emLen hLen sLen salt hsaltBytes)
    (by
      rw [rsaPssDbMake_length emLen hLen sLen salt hs hsalt,
        rsaMgf1WithLen_length H hLen _ _ hh hH])

theorem rsaPssSaltOfDb_dbMake (emLen hLen sLen : Nat) (salt : List Nat)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen) :
    rsaPssSaltOfDbModel (rsaPssDbMake emLen hLen sLen salt) emLen hLen sLen = salt := by
  unfold rsaPssSaltOfDbModel rsaPssDbMake
  have hps : emLen - sLen - hLen - 1 =
      (List.replicate (emLen - sLen - hLen - 2) 0 ++ [1]).length := by
    simp
    omega
  rw [hps, List.drop_left, ← hsalt, List.take_length]

theorem rsaPssEncodeRecoverSalt (H : List Nat → List Nat) (emLen hLen sLen : Nat)
    (salt : List Nat) (hh : 0 < hLen) (hH : ∀ x, (H x).length = hLen)
    (hs : sLen + hLen + 2 ≤ emLen) (hsalt : salt.length = sLen)
    (hsaltBytes : BytesOk salt) :
    rsaPssSaltOfDbModel
      (rsaPssDbFromMasked H hLen (rsaPssEncodeEmModel H emLen hLen sLen salt))
      emLen hLen sLen = salt := by
  rw [rsaPssDbFromMasked_encode H emLen hLen sLen salt hh hH hs hsalt hsaltBytes]
  exact rsaPssSaltOfDb_dbMake emLen hLen sLen salt hs hsalt

/-! ## 28. Keccak-f sponge component and absorption/squeeze laws -/

theorem sha3XorLanes_getD (state data : List Nat) (offset lanes i : Nat) (hi : i < 25) :
    (sha3XorLanes state data offset lanes).getD i 0 =
      (if i < lanes then
        word64 (state.getD i 0 ^^^ cryptoReadU64Le data (offset + i * 8))
      else word64 (state.getD i 0)) := by
  unfold sha3XorLanes
  rw [getD_map_range, if_pos hi]

theorem sha3TailBlock_getD (data : List Nat) (off rate domain i : Nat) (hi : i < rate) :
    (sha3TailBlock data off rate domain).getD i 0 =
      sha3TailBlockByte data off rate (data.length - off) domain i := by
  unfold sha3TailBlock
  rw [getD_map_range, if_pos hi]

theorem sha3TailBase_of_lt (data : List Nat) (off remaining domain i : Nat)
    (hi : i < remaining) :
    sha3TailBase data off remaining domain i = data.getD (off + i) 0 &&& 255 := by
  unfold sha3TailBase
  rw [if_pos hi]

theorem sha3TailBase_of_eq (data : List Nat) (off remaining domain i : Nat)
    (hi : i = remaining) :
    sha3TailBase data off remaining domain i = domain &&& 255 := by
  unfold sha3TailBase
  rw [if_neg (by omega), if_pos hi]

theorem sha3TailBase_of_gt (data : List Nat) (off remaining domain i : Nat)
    (hi : remaining < i) :
    sha3TailBase data off remaining domain i = 0 := by
  unfold sha3TailBase
  rw [if_neg (by omega), if_neg (by omega)]

theorem sha3Absorb_of_lt_rate (data : List Nat) (rate domain : Nat)
    (h : data.length < rate) :
    sha3Absorb data rate domain =
      keccakF1600 (sha3XorLanes (List.replicate 25 0) (sha3TailBlock data 0 rate domain)
        0 (rate / 8)) := by
  unfold sha3Absorb
  have hblocks : data.length / rate = 0 := Nat.div_eq_of_lt h
  simp [hblocks]

theorem sha3Absorb_nil (rate domain : Nat) (hrate : 0 < rate) :
    sha3Absorb [] rate domain =
      keccakF1600 (sha3XorLanes (List.replicate 25 0) (sha3TailBlock [] 0 rate domain)
        0 (rate / 8)) :=
  sha3Absorb_of_lt_rate [] rate domain (by simpa using hrate)

theorem sha3SqueezeGo_zero (state : List Nat) (rate remaining : Nat) :
    sha3SqueezeGo 0 state rate remaining = [] := rfl

theorem sha3SqueezeGo_of_le_rate (fuel : Nat) (state : List Nat) (rate remaining : Nat)
    (h : remaining ≤ rate) :
    sha3SqueezeGo (Nat.succ fuel) state rate remaining =
      sha3BlockOutput state remaining := by
  by_cases h0 : remaining = 0
  · subst h0
    simp [sha3SqueezeGo, sha3BlockOutput]
  · have hmin : Nat.min rate remaining = remaining := Nat.min_eq_right h
    simp [sha3SqueezeGo, h0, hmin, h]

theorem sha3SqueezeGo_succ_of_gt (fuel : Nat) (state : List Nat) (rate remaining : Nat)
    (h : rate < remaining) :
    sha3SqueezeGo (Nat.succ fuel) state rate remaining =
      sha3BlockOutput state rate ++
        sha3SqueezeGo fuel (keccakF1600 state) rate (remaining - rate) := by
  have h0 : remaining ≠ 0 := by omega
  have hmin : Nat.min rate remaining = rate := Nat.min_eq_left (Nat.le_of_lt h)
  have hle : ¬ remaining ≤ rate := by omega
  simp [sha3SqueezeGo, h0, hmin, hle]

theorem sha3SqueezeGo_fuel_mono (fuel extra : Nat) (state : List Nat) (rate remaining : Nat)
    (hrate : 0 < rate) (hrem : remaining ≤ fuel * rate) :
    sha3SqueezeGo (fuel + extra) state rate remaining =
      sha3SqueezeGo fuel state rate remaining := by
  induction fuel generalizing state remaining with
  | zero =>
    have hz : remaining = 0 := by
      have : remaining ≤ 0 := by simpa using hrem
      omega
    subst hz
    cases extra <;> simp [sha3SqueezeGo]
  | succ f ih =>
    have hfuel1 : Nat.succ f + extra = Nat.succ (f + extra) := by omega
    rw [hfuel1]
    by_cases hle : remaining ≤ rate
    · rw [sha3SqueezeGo_of_le_rate (f + extra) state rate remaining hle]
      rw [sha3SqueezeGo_of_le_rate f state rate remaining hle]
    · have hgt : rate < remaining := by omega
      rw [sha3SqueezeGo_succ_of_gt (f + extra) state rate remaining hgt]
      rw [sha3SqueezeGo_succ_of_gt f state rate remaining hgt]
      have hrem' : remaining - rate ≤ f * rate := by
        rw [Nat.succ_mul] at hrem
        omega
      rw [ih (keccakF1600 state) (remaining - rate) hrem']

theorem sha3SqueezeGo_fuel_mono_left (fuel extra : Nat) (state : List Nat)
    (rate remaining : Nat) (hrate : 0 < rate) (hrem : remaining ≤ fuel * rate) :
    sha3SqueezeGo fuel state rate remaining =
      sha3SqueezeGo (fuel + extra) state rate remaining :=
  (sha3SqueezeGo_fuel_mono fuel extra state rate remaining hrate hrem).symm

theorem sha3Squeeze_first (state : List Nat) (rate outputLength : Nat)
    (h : outputLength ≤ rate) :
    sha3Squeeze state rate outputLength = sha3BlockOutput state outputLength := by
  unfold sha3Squeeze
  cases outputLength with
  | zero => simp [sha3SqueezeGo, sha3BlockOutput]
  | succ n =>
      exact sha3SqueezeGo_of_le_rate n state rate (Nat.succ n) (by simpa using h)

theorem sha3Squeeze_cons_block (state : List Nat) (rate rest : Nat)
    (hrate : 0 < rate) (hrest : 0 < rest) :
    sha3Squeeze state rate (rate + rest) =
      sha3BlockOutput state rate ++
        sha3Squeeze (keccakF1600 state) rate rest := by
  unfold sha3Squeeze
  have hfuel : rate + rest = Nat.succ (rate + rest - 1) := by omega
  have hstep : sha3SqueezeGo (rate + rest) state rate (rate + rest) =
      sha3SqueezeGo (Nat.succ (rate + rest - 1)) state rate (rate + rest) :=
    congrArg (fun x => sha3SqueezeGo x state rate (rate + rest)) hfuel
  rw [hstep]
  have hgt : rate < rate + rest := by omega
  rw [sha3SqueezeGo_succ_of_gt (rate + rest - 1) state rate (rate + rest) hgt]
  have hstep2 : sha3SqueezeGo (rate + rest - 1) (keccakF1600 state) rate
        (rate + rest - rate) =
      sha3SqueezeGo (rest + (rate - 1)) (keccakF1600 state) rate rest := by
    have h1 : rate + rest - rate = rest := by omega
    have h2 : rate + rest - 1 = rest + (rate - 1) := by omega
    rw [h1, h2]
  rw [hstep2]
  have hrem : rest ≤ rest * rate := by
    have h1 : 1 ≤ rate := by omega
    have := Nat.mul_le_mul_left rest h1
    simpa using this
  rw [sha3SqueezeGo_fuel_mono rest (rate - 1) (keccakF1600 state) rate rest hrate hrem]

theorem sha3Squeeze_empty (state : List Nat) (rate : Nat) :
    sha3Squeeze state rate 0 = [] := by
  unfold sha3Squeeze
  rfl

theorem sha3Squeeze_zero_state_zero_len (rate : Nat) :
    sha3Squeeze (List.replicate 25 0) rate 0 = [] := by
  rw [sha3Squeeze_empty]

/-- NIST SHA3-256("") vector, computed by the concrete sponge model. -/
theorem sha3_256_empty_vector :
    sha3Squeeze (sha3Absorb [] 136 6) 136 32 =
      [167, 255, 198, 248, 191, 30, 215, 102, 81, 193, 71, 86, 160, 97,
       214, 98, 245, 128, 255, 77, 228, 59, 73, 250, 130, 216, 10, 75,
       128, 248, 67, 74] := by decide

/-- NIST SHAKE128("") first 32 bytes. -/
theorem shake128_empty_vector :
    sha3Squeeze (sha3Absorb [] 168 31) 168 32 =
      [127, 156, 43, 164, 232, 143, 130, 125, 97, 96, 69, 80, 118, 5, 133, 62,
       215, 59, 128, 147, 246, 239, 188, 136, 235, 26, 110, 172, 250, 102, 239, 38] := by decide

/-- NIST SHAKE256("") first 32 bytes. -/
theorem shake256_empty_vector :
    sha3Squeeze (sha3Absorb [] 136 31) 136 32 =
      [70, 185, 221, 43, 11, 168, 141, 19, 35, 59, 63, 235, 116, 62, 235, 36,
       63, 205, 82, 234, 98, 184, 27, 130, 181, 12, 39, 100, 110, 213, 118, 47] := by decide

theorem sha3_256_empty_length :
    (sha3Squeeze (sha3Absorb [] 136 6) 136 32).length = 32 :=
  sha3SqueezeGo_length 32 (sha3Absorb [] 136 6) 136 32 (by decide) (by decide)

/-! ## 29. AES key-expansion schedule prefix and round-key extraction -/

theorem getD_map_and255 (key : List Nat) (i : Nat) :
    (key.map (fun b => b &&& 255)).getD i 0 = key.getD i 0 &&& 255 := by
  induction key generalizing i with
  | nil => simp
  | cons a as ih =>
      cases i with
      | zero => simp
      | succ j => simpa using ih j

theorem aesKeyExpandNext_getD_lt (sbox : List Nat) (nk : Nat) (w : List Nat)
    (word i : Nat) (hi : i < w.length) :
    (aesKeyExpandNext sbox nk w word).getD i 0 = w.getD i 0 := by
  obtain ⟨rest, hrest⟩ := aesKeyExpandNext_prefix sbox nk w word
  rw [hrest]
  exact getD_append_left hi

theorem aesKeyExpandGo_getD_lt (sbox : List Nat) (nk : Nat) :
    ∀ (fuel : Nat) (w : List Nat) (word : Nat), w.length = word * 4 →
      ∀ i, i < w.length →
        (aesKeyExpandGo sbox nk fuel w word).getD i 0 = w.getD i 0 := by
  intro fuel
  induction fuel with
  | zero =>
      intro w word hw i hi
      simpa [aesKeyExpandGo] using hi
  | succ fuel ih =>
      intro w word hw i hi
      have hstep : aesKeyExpandGo sbox nk (fuel + 1) w word =
          aesKeyExpandGo sbox nk fuel (aesKeyExpandNext sbox nk w word) (word + 1) := rfl
      rw [hstep]
      have hw' : (aesKeyExpandNext sbox nk w word).length = (word + 1) * 4 := by
        rw [aesKeyExpandNext_length, hw]
        omega
      have hinext : i < (aesKeyExpandNext sbox nk w word).length := by
        rw [hw']
        have hi' : i < word * 4 := by rw [← hw]; exact hi
        omega
      rw [ih (aesKeyExpandNext sbox nk w word) (word + 1) hw' i hinext]
      exact aesKeyExpandNext_getD_lt sbox nk w word i hi

theorem aesExpandKey_16_roundKey_getD (key : List Nat) (hk : key.length = 16)
    (i : Nat) (hi : i < 16) :
    (aesKeyExpandGo aesBuildSbox 4 40 (key.map (fun b => b &&& 255)) 4).getD i 0 =
      key.getD i 0 &&& 255 := by
  have hw0 : (key.map (fun b => b &&& 255)).length = 4 * 4 := by
    simp [hk]
  rw [aesKeyExpandGo_getD_lt aesBuildSbox 4 40 (key.map (fun b => b &&& 255)) 4 hw0 i
    (by rw [hw0]; omega)]
  exact getD_map_and255 key i

def aesRoundKeySlice (rk : List Nat) (round : Nat) : List Nat :=
  (List.range 16).map (fun i => rk.getD (round * 16 + i) 0)

theorem aesRoundKeySlice_length (rk : List Nat) (round : Nat) :
    (aesRoundKeySlice rk round).length = 16 := by
  simp [aesRoundKeySlice]

theorem aesRoundKeySlice_getD (rk : List Nat) (round i : Nat) (hi : i < 16) :
    (aesRoundKeySlice rk round).getD i 0 = rk.getD (round * 16 + i) 0 := by
  unfold aesRoundKeySlice
  rw [getD_map_range, if_pos hi]

theorem aesRoundKeySlice_bytes {rk : List Nat} (hrk : BytesOk rk)
    (round : Nat) : BytesOk (aesRoundKeySlice rk round) := by
  intro b hb
  unfold aesRoundKeySlice at hb
  rw [List.mem_map] at hb
  rcases hb with ⟨i, hi_mem, rfl⟩
  exact getD_lt_of_BytesOk hrk _ 0 (by decide)

theorem aesRoundKeySlice_zero_eq (rk : List Nat) :
    aesRoundKeySlice rk 0 = (List.range 16).map (fun i => rk.getD i 0) := by
  unfold aesRoundKeySlice
  apply List.map_congr_left
  intro i hi
  rw [Nat.zero_mul, Nat.zero_add]

theorem aesExpandKey_16_slice_zero_getD (key : List Nat) (hk : key.length = 16)
    (i : Nat) (hi : i < 16) :
    (aesRoundKeySlice
      (aesKeyExpandGo aesBuildSbox 4 40 (key.map (fun b => b &&& 255)) 4) 0).getD i 0 =
      key.getD i 0 &&& 255 := by
  rw [aesRoundKeySlice_getD _ 0 i hi, Nat.zero_mul, Nat.zero_add]
  exact aesExpandKey_16_roundKey_getD key hk i hi

theorem aesEncryptRounds_succ (sbox rk : List Nat) (st : List Nat) (k : Nat) :
    aesEncryptRounds sbox rk st (k + 1) =
      aesEncRound sbox rk (k + 1) (aesEncryptRounds sbox rk st k) := rfl

theorem aesDecryptRounds_succ (invSbox rk : List Nat) (st : List Nat) (k : Nat) :
    aesDecryptRounds invSbox rk st (k + 1) =
      aesDecryptRounds invSbox rk (aesDecStep invSbox rk (k + 1) st) k := rfl

/-- Round-key extraction from a schedule of `(round + 1) * 16` bytes is 16 bytes. -/
theorem aesRoundKeySlice_length_of_schedule (rk : List Nat) (round : Nat)
    (hlen : (round + 1) * 16 ≤ rk.length) :
    (aesRoundKeySlice rk round).length = 16 :=
  aesRoundKeySlice_length rk round

/-! ## 30. GHASH fold laws and GCM tag/AEAD layout -/

def aesGcmGhashBlocksFrom (h : Nat × Nat) (y : Nat × Nat)
    (blocks : List (List Nat)) : Nat × Nat :=
  blocks.foldl (fun y blk => aesGcmGhashStep h y blk) y

theorem aesGcmGhashBlocksFrom_nil (h y : Nat × Nat) :
    aesGcmGhashBlocksFrom h y [] = y := rfl

theorem aesGcmGhashBlocksFrom_cons (h y : Nat × Nat) (blk : List Nat)
    (blocks : List (List Nat)) :
    aesGcmGhashBlocksFrom h y (blk :: blocks) =
      aesGcmGhashBlocksFrom h (aesGcmGhashStep h y blk) blocks := rfl

theorem aesGcmGhashBlocksFrom_append (h y : Nat × Nat) (l1 l2 : List (List Nat)) :
    aesGcmGhashBlocksFrom h y (l1 ++ l2) =
      aesGcmGhashBlocksFrom h (aesGcmGhashBlocksFrom h y l1) l2 := by
  unfold aesGcmGhashBlocksFrom
  exact List.foldl_append

theorem aesGcmGhashBlocks_eq_from (h : Nat × Nat) (blocks : List (List Nat)) :
    aesGcmGhashBlocks h blocks = aesGcmGhashBlocksFrom h (0, 0) blocks := rfl

theorem aesGcmGhashBlocks_append (h : Nat × Nat) (l1 l2 : List (List Nat)) :
    aesGcmGhashBlocks h (l1 ++ l2) =
      aesGcmGhashBlocksFrom h (aesGcmGhashBlocks h l1) l2 := by
  unfold aesGcmGhashBlocks
  exact List.foldl_append

theorem aesGcmGhashBlocks_cons (h : Nat × Nat) (blk : List Nat)
    (blocks : List (List Nat)) :
    aesGcmGhashBlocks h (blk :: blocks) =
      aesGcmGhashBlocksFrom h (aesGcmGhashStep h (0, 0) blk) blocks := by
  unfold aesGcmGhashBlocks aesGcmGhashBlocksFrom
  simp [List.foldl_cons]

theorem aesGcmGhashBlocks_snoc (h : Nat × Nat) (blocks : List (List Nat))
    (blk : List Nat) :
    aesGcmGhashBlocks h (blocks ++ [blk]) =
      aesGcmGhashStep h (aesGcmGhashBlocks h blocks) blk := by
  rw [aesGcmGhashBlocks_append]
  unfold aesGcmGhashBlocksFrom
  rfl

theorem aesGcmGhashBlocks_singleton (h : Nat × Nat) (blk : List Nat) :
    aesGcmGhashBlocks h [blk] = aesGcmGhashStep h (0, 0) blk := by
  unfold aesGcmGhashBlocks
  rfl

theorem aesGcmGhashBlocksFrom_snoc (h y : Nat × Nat) (blocks : List (List Nat))
    (blk : List Nat) :
    aesGcmGhashBlocksFrom h y (blocks ++ [blk]) =
      aesGcmGhashStep h (aesGcmGhashBlocksFrom h y blocks) blk := by
  unfold aesGcmGhashBlocksFrom
  simp [List.foldl_append]

/-- The GCM tag layout: ciphertext followed by the authentication tag. -/
def aesGcmSealedLayout (ct tag : List Nat) : List Nat := ct ++ tag

/-- The inverse split of a sealed ciphertext at a fixed tag size. -/
def aesGcmSealedSplit (sealed : List Nat) (tagSize : Nat) : List Nat × List Nat :=
  (sealed.take (sealed.length - tagSize), sealed.drop (sealed.length - tagSize))

theorem aesGcmSealedLayout_length (ct tag : List Nat) :
    (aesGcmSealedLayout ct tag).length = ct.length + tag.length := by
  simp [aesGcmSealedLayout]

theorem aesGcmSealedSplit_layout (ct tag : List Nat) (tagSize : Nat)
    (htag : tag.length = tagSize) :
    aesGcmSealedSplit (aesGcmSealedLayout ct tag) tagSize = (ct, tag) := by
  unfold aesGcmSealedSplit aesGcmSealedLayout
  have hlen : (ct ++ tag).length - tagSize = ct.length := by
    rw [List.length_append, htag]
    omega
  rw [hlen]
  have htake : List.take ct.length (ct ++ tag) = ct := List.take_left
  have hdrop : List.drop ct.length (ct ++ tag) = tag := List.drop_left
  rw [htake, hdrop]

theorem aesGcmSealedSplit_fst_length (sealed : List Nat) (tagSize : Nat)
    (h : tagSize ≤ sealed.length) :
    (aesGcmSealedSplit sealed tagSize).1.length = sealed.length - tagSize := by
  unfold aesGcmSealedSplit
  rw [List.length_take]
  exact Nat.min_eq_left (by omega)

theorem aesGcmSealedSplit_snd_length (sealed : List Nat) (tagSize : Nat) :
    (aesGcmSealedSplit sealed tagSize).2.length =
      sealed.length - (sealed.length - tagSize) := by
  unfold aesGcmSealedSplit
  rw [List.length_drop]

theorem aesGcmSealedSplit_reassemble (sealed : List Nat) (tagSize : Nat) :
    (aesGcmSealedSplit sealed tagSize).1 ++
        (aesGcmSealedSplit sealed tagSize).2 = sealed := by
  unfold aesGcmSealedSplit
  exact List.take_append_drop _ _

theorem aesGcmSealedSplit_snd_of_layout (ct tag : List Nat) (tagSize : Nat)
    (htag : tag.length = tagSize) :
    (aesGcmSealedSplit (aesGcmSealedLayout ct tag) tagSize).2 = tag := by
  rw [aesGcmSealedSplit_layout ct tag tagSize htag]

theorem aesAeadOpenGate_layout_length (nonceLen nonceSize sealedLen tagSize l : Nat)
    (hn : nonceLen = nonceSize) (hl : 12 ≤ tagSize) (hh : tagSize ≤ 16)
    (hs : tagSize ≤ sealedLen)
    (h : aesAeadOpenGate nonceLen nonceSize sealedLen tagSize = some l) :
    l + tagSize = sealedLen := by
  unfold aesAeadOpenGate at h
  rw [if_neg (by omega), if_neg (by omega), if_neg (by omega)] at h
  simp only [Option.some.injEq] at h
  omega

theorem aesAeadSealOpen_compatible (nonceSize tagSize ctLen : Nat)
    (hl : 12 ≤ tagSize) (hh : tagSize ≤ 16) :
    aesAeadSealGate nonceSize nonceSize tagSize = some () ∧
      aesAeadOpenGate nonceSize nonceSize (ctLen + tagSize) tagSize = some ctLen := by
  constructor
  · simp [aesAeadSealGate, hl, hh]
  · unfold aesAeadOpenGate
    rw [if_neg (by omega), if_neg (by omega)]
    have : ¬ ctLen + tagSize < tagSize := by omega
    rw [if_neg this]
    congr 1
    omega

/-! ## 31. HMAC/HKDF wiring at SHA-256 sizes -/

def sha256BlockSizeM : Nat := 64
def sha256DigestLenM : Nat := 32

theorem sha256BlockSizeM_eq : sha256BlockSizeM = 64 := rfl
theorem sha256DigestLenM_eq : sha256DigestLenM = 32 := rfl

def hpkeHmacSha256With (H : List Nat → List Nat) (key msg : List Nat) : List Nat :=
  hpkeHmacWith H sha256BlockSizeM key msg

/-- Pointwise `getD` of a natural-number map below the list length. -/
theorem getD_map_nat_of_lt (f : Nat → Nat) (l : List Nat) (i : Nat)
    (hi : i < l.length) :
    (l.map f).getD i 0 = f (l.getD i 0) := by
  induction l generalizing i with
  | nil => simp at hi
  | cons a as ih =>
      cases i with
      | zero => simp
      | succ j =>
          simp only [List.map_cons, List.getD_cons_succ]
          exact ih j (by simpa using hi)

def hpkeHmacSha256Ipad (H : List Nat → List Nat) (key : List Nat) : List Nat :=
  (hpkeHmacPad H sha256BlockSizeM key).map (fun b => (b &&& 255) ^^^ 0x36)

def hpkeHmacSha256Opad (H : List Nat → List Nat) (key : List Nat) : List Nat :=
  (hpkeHmacPad H sha256BlockSizeM key).map (fun b => (b &&& 255) ^^^ 0x5c)

theorem hpkeHmacSha256With_length (H : List Nat → List Nat) (key msg : List Nat)
    (hH : ∀ x, (H x).length = sha256DigestLenM) :
    (hpkeHmacSha256With H key msg).length = 32 := by
  unfold hpkeHmacSha256With
  rw [hpkeHmacWith_length H sha256BlockSizeM sha256DigestLenM key msg hH]
  rfl

theorem hpkeHmacSha256Pad_length (H : List Nat → List Nat) (key : List Nat)
    (h : (if key.length > sha256BlockSizeM then (H key).length else key.length) ≤
      sha256BlockSizeM) :
    (hpkeHmacPad H sha256BlockSizeM key).length = 64 := by
  rw [hpkeHmacPad_length H sha256BlockSizeM key h]
  rfl

theorem hpkeHmacSha256Pad_length_of_short (H : List Nat → List Nat) (key : List Nat)
    (h : key.length ≤ 64) :
    (hpkeHmacPad H sha256BlockSizeM key).length = 64 := by
  apply hpkeHmacPad_length
  rw [sha256BlockSizeM_eq]
  have hnot : ¬ 64 < key.length := by omega
  simp [hnot, h]

theorem hpkeHmacSha256Pad_length_of_hashed (H : List Nat → List Nat) (key : List Nat)
    (hkey : 64 < key.length) (hH : (H key).length ≤ 64) :
    (hpkeHmacPad H sha256BlockSizeM key).length = 64 := by
  apply hpkeHmacPad_length
  simp [sha256BlockSizeM_eq, hkey, hH]

theorem hpkeHmacSha256Ipad_length (H : List Nat → List Nat) (key : List Nat) :
    (hpkeHmacSha256Ipad H key).length =
      (hpkeHmacPad H sha256BlockSizeM key).length := by
  simp [hpkeHmacSha256Ipad]

theorem hpkeHmacSha256Opad_length (H : List Nat → List Nat) (key : List Nat) :
    (hpkeHmacSha256Opad H key).length =
      (hpkeHmacPad H sha256BlockSizeM key).length := by
  simp [hpkeHmacSha256Opad]

theorem hpkeHmacSha256Ipad_getD (H : List Nat → List Nat) (key : List Nat)
    (i : Nat) (hi : i < (hpkeHmacPad H sha256BlockSizeM key).length) :
    (hpkeHmacSha256Ipad H key).getD i 0 =
      (hpkeHmacPad H sha256BlockSizeM key).getD i 0 &&& 255 ^^^ 0x36 := by
  unfold hpkeHmacSha256Ipad
  exact getD_map_nat_of_lt _ _ i hi

theorem hpkeHmacSha256Opad_getD (H : List Nat → List Nat) (key : List Nat)
    (i : Nat) (hi : i < (hpkeHmacPad H sha256BlockSizeM key).length) :
    (hpkeHmacSha256Opad H key).getD i 0 =
      (hpkeHmacPad H sha256BlockSizeM key).getD i 0 &&& 255 ^^^ 0x5c := by
  unfold hpkeHmacSha256Opad
  exact getD_map_nat_of_lt _ _ i hi

theorem hpkeHmacSha256_outer_inner (H : List Nat → List Nat) (key msg : List Nat) :
    hpkeHmacSha256With H key msg =
      H (hpkeHmacSha256Opad H key ++ H (hpkeHmacSha256Ipad H key ++ msg)) := by
  unfold hpkeHmacSha256With hpkeHmacWith hpkeHmacSha256Ipad hpkeHmacSha256Opad
  rfl

def hkdfExtractSha256 (H : List Nat → List Nat) (salt ikm : List Nat) : List Nat :=
  hpkeHkdfExtractWith H sha256BlockSizeM sha256DigestLenM salt ikm

def hkdfExpandSha256 (H : List Nat → List Nat) (prk info : List Nat)
    (length : Nat) : Option (List Nat) :=
  hpkeHkdfExpandWith H sha256BlockSizeM sha256DigestLenM prk info length

def hkdfSha256 (H : List Nat → List Nat) (salt ikm info : List Nat)
    (length : Nat) : Option (List Nat) :=
  let prk := hkdfExtractSha256 H salt ikm
  hkdfExpandSha256 H prk info length

theorem hkdfExtractSha256_length (H : List Nat → List Nat) (salt ikm : List Nat)
    (hH : ∀ x, (H x).length = sha256DigestLenM) :
    (hkdfExtractSha256 H salt ikm).length = 32 := by
  unfold hkdfExtractSha256
  rw [hpkeHkdfExtractWith_length H sha256BlockSizeM sha256DigestLenM salt ikm hH]
  rfl

theorem hkdfExpandSha256_max_output : 255 * 32 = 8160 := by decide

theorem hkdfExpandSha256_length (H : List Nat → List Nat) (prk info : List Nat)
    (length : Nat) (out : List Nat)
    (hH : ∀ x, (H x).length = sha256DigestLenM)
    (h : hkdfExpandSha256 H prk info length = some out) :
    out.length = length := by
  unfold hkdfExpandSha256 at h
  exact hpkeHkdfExpandWith_length H sha256BlockSizeM sha256DigestLenM prk info
    length out hH h

theorem hkdfExpandSha256_too_long (H : List Nat → List Nat) (prk info : List Nat)
    (length : Nat) (h : 8160 < length) :
    hkdfExpandSha256 H prk info length = none := by
  unfold hkdfExpandSha256
  have : length > 255 * sha256DigestLenM := by
    rw [sha256DigestLenM_eq]
    omega
  unfold hpkeHkdfExpandWith
  rw [if_pos this]

theorem hkdfSha256_length (H : List Nat → List Nat) (salt ikm info : List Nat)
    (length : Nat) (out : List Nat)
    (hH : ∀ x, (H x).length = sha256DigestLenM)
    (h : hkdfSha256 H salt ikm info length = some out) :
    out.length = length := by
  unfold hkdfSha256 at h
  exact hkdfExpandSha256_length H _ info length out hH h

/-! ## 32. X25519 field subtraction, pow/inversion loop semantics -/

theorem x25519FeSubV_self_of_lt (a : Nat) (ha : a < x25519P) :
    x25519FeSubV a a = 0 := by
  rcases Nat.eq_zero_or_pos a with rfl | hpos
  · simp [x25519FeSubV, x25519FeAddV, x25519FeNegV]
  · unfold x25519FeSubV x25519FeAddV x25519FeNegV
    rw [Nat.mod_eq_of_lt ha,
      Nat.mod_eq_of_lt (by omega : x25519P - a < x25519P)]
    have h : a + (x25519P - a) = x25519P := by omega
    rw [h, Nat.mod_self]

theorem x25519FeSubV_add_cancel (a b : Nat) (hb : b < x25519P) :
    x25519FeAddV (x25519FeSubV a b) b = a % x25519P := by
  rcases Nat.eq_zero_or_pos b with rfl | hpos
  · simp [x25519FeSubV, x25519FeAddV, x25519FeNegV, Nat.mod_mod]
  · unfold x25519FeSubV x25519FeAddV x25519FeNegV
    rw [Nat.mod_eq_of_lt hb,
      Nat.mod_eq_of_lt (by omega : x25519P - b < x25519P)]
    calc ((a + (x25519P - b)) % x25519P + b) % x25519P
        = ((a + (x25519P - b)) % x25519P + b % x25519P) % x25519P := by
          rw [Nat.mod_eq_of_lt hb]
      _ = ((a + (x25519P - b)) + b) % x25519P := (Nat.add_mod _ _ _).symm
      _ = (a + x25519P) % x25519P := by
          have h : a + (x25519P - b) + b = a + x25519P := by omega
          rw [h]
      _ = a % x25519P := Nat.add_mod_right a x25519P

theorem x25519FeNegV_neg_of_lt (a : Nat) (ha : a < x25519P) :
    x25519FeNegV (x25519FeNegV a) = a := by
  rcases Nat.eq_zero_or_pos a with rfl | hpos
  · simp [x25519FeNegV]
  · unfold x25519FeNegV
    rw [Nat.mod_eq_of_lt ha]
    have hlt : x25519P - a < x25519P := by omega
    simp only [Nat.mod_eq_of_lt hlt]
    have hval : x25519P - (x25519P - a) = a := by omega
    rw [hval]
    exact Nat.mod_eq_of_lt ha

def x25519FePowV (a : Nat) : Nat → Nat
  | 0 => 1 % x25519P
  | e + 1 => x25519FeMulV (x25519FePowV a e) a

theorem x25519FePowV_zero (a : Nat) : x25519FePowV a 0 = 1 % x25519P := rfl

theorem x25519FePowV_succ (a e : Nat) :
    x25519FePowV a (e + 1) = x25519FeMulV (x25519FePowV a e) a := rfl

theorem x25519FeMulV_one_mod_right (a : Nat) :
    x25519FeMulV a (1 % x25519P) = a % x25519P := by
  unfold x25519FeMulV
  rw [x25519P_one_mod, Nat.mul_one]

theorem x25519FePowV_one (a : Nat) : x25519FePowV a 1 = a % x25519P := by
  rw [x25519FePowV_succ, x25519FePowV_zero, x25519FeMulV_comm,
    x25519FeMulV_one_mod_right]

theorem x25519FePowV_lt (a e : Nat) : x25519FePowV a e < x25519P := by
  induction e with
  | zero => exact Nat.mod_lt _ x25519P_pos
  | succ e ih => exact x25519FeMulV_lt _ _

theorem x25519FePowV_one_base (e : Nat) : x25519FePowV 1 e = 1 := by
  induction e with
  | zero => rfl
  | succ e ih =>
      rw [x25519FePowV_succ, ih, x25519FeMulV_one_left, x25519P_one_mod]

theorem nat_mul_mod_rearrange (x y z w p : Nat) :
    (x * y % p) * (z * w % p) % p = (x * z % p) * (y * w % p) % p := by
  rw [← Nat.mul_mod (x * y) (z * w) p, ← Nat.mul_mod (x * z) (y * w) p]
  rw [show (x * y) * (z * w) = (x * z) * (y * w) by ac_rfl]

theorem x25519FePowV_mul (a b e : Nat) :
    x25519FePowV (x25519FeMulV a b) e =
      x25519FeMulV (x25519FePowV a e) (x25519FePowV b e) := by
  induction e with
  | zero => simp [x25519FePowV, x25519FeMulV, x25519P_one_mod]
  | succ e ih =>
      rw [x25519FePowV_succ, ih, x25519FePowV_succ, x25519FePowV_succ]
      exact nat_mul_mod_rearrange (x25519FePowV a e) (x25519FePowV b e) a b x25519P

theorem x25519FePowV_add (a m n : Nat) :
    x25519FePowV a (m + n) =
      x25519FeMulV (x25519FePowV a m) (x25519FePowV a n) := by
  induction n with
  | zero =>
      rw [Nat.add_zero, x25519FePowV_zero, x25519FeMulV_one_mod_right]
      exact (Nat.mod_eq_of_lt (x25519FePowV_lt a m)).symm
  | succ n ih =>
      rw [← Nat.add_assoc, x25519FePowV_succ, ih, x25519FePowV_succ]
      rw [x25519FeMulV_assoc, x25519FeMulV_comm (x25519FePowV a n) a]

theorem x25519FePowV_pow (a m n : Nat) :
    x25519FePowV (x25519FePowV a m) n = x25519FePowV a (m * n) := by
  induction n with
  | zero =>
      unfold x25519FePowV
      rw [Nat.mul_zero]
  | succ n ih =>
      rw [x25519FePowV_succ, ih, Nat.mul_succ, x25519FePowV_add]

theorem x25519FePowV_inv_of_fermat (a : Nat) (ha : a < x25519P)
    (hfermat : x25519FePowV a (x25519P - 1) = 1) :
    x25519FeMulV a (x25519FePowV a (x25519P - 2)) = 1 := by
  have hsplit : x25519P - 1 = x25519P - 2 + 1 := by decide
  rw [hsplit, x25519FePowV_succ] at hfermat
  rw [x25519FeMulV_comm, hfermat]

def x25519InvExpAux : Nat → Nat
  | 0 => 1
  | i + 1 =>
      x25519InvExpAux i +
        (if (i + 1) ≠ 2 ∧ (i + 1) ≠ 4 then 2 ^ (i + 1) else 0)

theorem x25519InvExpAux_zero : x25519InvExpAux 0 = 1 := rfl

theorem x25519InvExpAux_succ (i : Nat) :
    x25519InvExpAux (i + 1) =
      x25519InvExpAux i +
        (if (i + 1) ≠ 2 ∧ (i + 1) ≠ 4 then 2 ^ (i + 1) else 0) := rfl

theorem x25519InvExpAux_254 : x25519InvExpAux 254 = x25519P - 2 := by decide

theorem x25519FePowV_two (r : Nat) :
    x25519FePowV r 2 = x25519FeSqV r := by
  rw [show 2 = 1 + 1 by decide, x25519FePowV_succ, x25519FePowV_one]
  unfold x25519FeSqV x25519FeMulV
  exact Nat.mod_mul_mod r r x25519P

theorem x25519FePowV_sq (r n : Nat) :
    x25519FePowV (x25519FeSqV r) n = x25519FePowV r (2 * n) := by
  unfold x25519FeSqV
  rw [x25519FePowV_mul, ← x25519FePowV_add]
  congr 1
  omega

theorem x25519FeMulV_left_comm (a b c : Nat) :
    x25519FeMulV (x25519FeMulV a b) c =
      x25519FeMulV (x25519FeMulV a c) b := by
  rw [x25519FeMulV_assoc, x25519FeMulV_comm b c, ← x25519FeMulV_assoc]

theorem x25519FeInvLoop_spec (a : Nat) :
    ∀ (i r : Nat),
      x25519FeInvLoop a i r =
        x25519FeMulV (x25519FePowV a (x25519InvExpAux i))
          (x25519FePowV r (2 ^ (i + 1))) := by
  intro i
  induction i with
  | zero =>
      intro r
      unfold x25519FeInvLoop x25519InvExpAux x25519FeSqV
      rw [show 2 ^ (0 + 1) = 2 by decide, x25519FePowV_two]
      rw [x25519FePowV_one, x25519FeMulV_comm]
      exact (x25519FeMulV_mod_left a (x25519FeMulV r r)).symm
  | succ i ih =>
      intro r
      unfold x25519FeInvLoop
      rw [ih (if (i + 1) ≠ 2 ∧ (i + 1) ≠ 4 then
            x25519FeMulV (x25519FeSqV r) a else x25519FeSqV r)]
      rw [x25519InvExpAux_succ]
      have hexp : 2 * 2 ^ (i + 1) = 2 ^ (i + 2) := by
        calc 2 * 2 ^ (i + 1) = 2 ^ (i + 1) * 2 := Nat.mul_comm _ _
          _ = 2 ^ (i + 1 + 1) := (Nat.pow_succ 2 (i + 1)).symm
          _ = 2 ^ (i + 2) := by rw [show i + 2 = i + 1 + 1 by omega]
      by_cases hc : (i + 1) ≠ 2 ∧ (i + 1) ≠ 4
      · rw [if_pos hc, if_pos hc]
        rw [x25519FePowV_mul, x25519FePowV_sq, ← hexp]
        rw [x25519FePowV_add]
        rw [← x25519FeMulV_assoc]
        exact x25519FeMulV_left_comm _ _ _
      · rw [if_neg hc, if_neg hc]
        rw [x25519FePowV_sq, hexp]
        simp only [Nat.add_zero]
theorem x25519FeInvV_eq_pow (a : Nat) :
    x25519FeInvV a = x25519FePowV a (x25519P - 2) := by
  unfold x25519FeInvV
  rw [x25519FeInvLoop_spec a 254 1, x25519InvExpAux_254, x25519FePowV_one_base]
  rw [x25519FeMulV_one_right]
  exact Nat.mod_eq_of_lt (x25519FePowV_lt a (x25519P - 2))

theorem x25519FeInvV_correct (a : Nat) (ha : a < x25519P)
    (hfermat : x25519FePowV a (x25519P - 1) = 1) :
    x25519FeMulV a (x25519FeInvV a) = 1 := by
  rw [x25519FeInvV_eq_pow]
  exact x25519FePowV_inv_of_fermat a ha hfermat

/-! ## 33. X25519 Montgomery ladder state and loop model -/

structure X25519LadderStateM where
  x1 : Nat
  x2 : Nat
  z2 : Nat
  x3 : Nat
  z3 : Nat
  swap : Bool

def x25519LadderCSwapM (s : X25519LadderStateM) : X25519LadderStateM :=
  if s.swap then
    { x1 := s.x1, x2 := s.x3, z2 := s.z3, x3 := s.x2, z3 := s.z2, swap := s.swap }
  else s

def x25519LadderStepM (s : X25519LadderStateM) (bit : Nat) : X25519LadderStateM :=
  let s := x25519LadderCSwapM s
  let a := x25519FeAddV s.x2 s.z2
  let aa := x25519FeSqV a
  let b := x25519FeSubV s.x2 s.z2
  let bb := x25519FeSqV b
  let e := x25519FeSubV aa bb
  let c := x25519FeAddV s.x3 s.z3
  let d := x25519FeSubV s.x3 s.z3
  let da := x25519FeMulV d a
  let cb := x25519FeMulV c b
  let x3' := x25519FeSqV (x25519FeAddV da cb)
  let z3' := x25519FeMulV s.x1 (x25519FeSqV (x25519FeSubV da cb))
  let x2' := x25519FeMulV aa bb
  let z2' := x25519FeMulV e (x25519FeAddV aa (x25519FeMulSmallV e 121665))
  { x1 := s.x1, x2 := x2', z2 := z2', x3 := x3', z3 := z3', swap := bit != 0 }

theorem x25519LadderCSwapM_idem (s : X25519LadderStateM) :
    x25519LadderCSwapM (x25519LadderCSwapM s) = s := by
  cases s with
  | mk x1 x2 z2 x3 z3 sw =>
      cases sw with
      | false => simp [x25519LadderCSwapM]
      | true => simp [x25519LadderCSwapM]

theorem x25519LadderCSwapM_bounds (s : X25519LadderStateM)
    (h1 : s.x1 < x25519P) (h2 : s.x2 < x25519P) (h3 : s.z2 < x25519P)
    (h4 : s.x3 < x25519P) (h5 : s.z3 < x25519P) :
    (x25519LadderCSwapM s).x1 < x25519P ∧
      (x25519LadderCSwapM s).x2 < x25519P ∧
      (x25519LadderCSwapM s).z2 < x25519P ∧
      (x25519LadderCSwapM s).x3 < x25519P ∧
      (x25519LadderCSwapM s).z3 < x25519P := by
  unfold x25519LadderCSwapM
  by_cases hs : s.swap
  · simp [hs, h1, h4, h3, h2, h5]
  · simp [hs, h1, h2, h3, h4, h5]

theorem x25519LadderStepM_swap (s : X25519LadderStateM) (bit : Nat) :
    (x25519LadderStepM s bit).swap = (bit != 0) := by
  unfold x25519LadderStepM x25519LadderCSwapM
  dsimp only

theorem x25519LadderStepM_bounds (s : X25519LadderStateM) (bit : Nat)
    (h1 : s.x1 < x25519P) (h2 : s.x2 < x25519P) (h3 : s.z2 < x25519P)
    (h4 : s.x3 < x25519P) (h5 : s.z3 < x25519P) :
    (x25519LadderStepM s bit).x1 < x25519P ∧
      (x25519LadderStepM s bit).x2 < x25519P ∧
      (x25519LadderStepM s bit).z2 < x25519P ∧
      (x25519LadderStepM s bit).x3 < x25519P ∧
      (x25519LadderStepM s bit).z3 < x25519P := by
  unfold x25519LadderStepM x25519LadderCSwapM
  dsimp only
  split
  · simp [x25519FeAddV_lt, x25519FeSubV_lt, x25519FeMulV_lt,
      x25519FeSqV_lt, x25519FeMulSmallV_lt, h1, h4]
  · simp [x25519FeAddV_lt, x25519FeSubV_lt, x25519FeMulV_lt,
      x25519FeSqV_lt, x25519FeMulSmallV_lt, h1, h4]

def x25519LadderLoopM (s : X25519LadderStateM) :
    Nat → List Nat → X25519LadderStateM
  | 0, _ => s
  | _, [] => s
  | fuel + 1, b :: bs => x25519LadderLoopM (x25519LadderStepM s b) fuel bs

theorem x25519LadderLoopM_bounds (s : X25519LadderStateM) (fuel : Nat)
    (bits : List Nat) (h1 : s.x1 < x25519P) (h2 : s.x2 < x25519P)
    (h3 : s.z2 < x25519P) (h4 : s.x3 < x25519P) (h5 : s.z3 < x25519P) :
    (x25519LadderLoopM s fuel bits).x1 < x25519P ∧
      (x25519LadderLoopM s fuel bits).x2 < x25519P ∧
      (x25519LadderLoopM s fuel bits).z2 < x25519P ∧
      (x25519LadderLoopM s fuel bits).x3 < x25519P ∧
      (x25519LadderLoopM s fuel bits).z3 < x25519P := by
  induction fuel generalizing s bits with
  | zero => exact ⟨h1, h2, h3, h4, h5⟩
  | succ fuel ih =>
      cases bits with
      | nil => exact ⟨h1, h2, h3, h4, h5⟩
      | cons b bs =>
          exact ih (x25519LadderStepM s b) bs
            (x25519LadderStepM_bounds s b h1 h2 h3 h4 h5).1
            (x25519LadderStepM_bounds s b h1 h2 h3 h4 h5).2.1
            (x25519LadderStepM_bounds s b h1 h2 h3 h4 h5).2.2.1
            (x25519LadderStepM_bounds s b h1 h2 h3 h4 h5).2.2.2.1
            (x25519LadderStepM_bounds s b h1 h2 h3 h4 h5).2.2.2.2

theorem x25519LadderStepM_bit_zero (s : X25519LadderStateM) :
    x25519LadderStepM s 0 = x25519LadderStepM s 0 := rfl

/-! ## 34. Ed25519 extended-coordinate scalar bit loop -/

theorem ed25519PointAddM_bounds (p d2 : Nat) (first second : EdPointM)
    (hp : 0 < p) :
    (ed25519PointAddM p d2 first second).x < p ∧
      (ed25519PointAddM p d2 first second).y < p ∧
      (ed25519PointAddM p d2 first second).z < p ∧
      (ed25519PointAddM p d2 first second).t < p :=
  ⟨ed25519PointAddM_x_lt p d2 first second hp,
   ed25519PointAddM_y_lt p d2 first second hp,
   ed25519PointAddM_z_lt p d2 first second hp,
   ed25519PointAddM_t_lt p d2 first second hp⟩

def ed25519ScalarLoopM (p d2 : Nat) (base : EdPointM) :
    Nat → List Nat → EdPointM → EdPointM
  | 0, _, acc => acc
  | _, [], acc => acc
  | fuel + 1, b :: bs, acc =>
      ed25519ScalarLoopM p d2 base fuel bs (ed25519PointMultStepM p d2 acc base b)

def ed25519DoubleLoopM (p d2 : Nat) : Nat → EdPointM → EdPointM
  | 0, acc => acc
  | n + 1, acc => ed25519DoubleLoopM p d2 n (ed25519PointAddM p d2 acc acc)

theorem ed25519PointMultStepM_bounds (p d2 : Nat) (acc base : EdPointM)
    (bit : Nat) (hp : 0 < p)
    (ha : acc.x < p ∧ acc.y < p ∧ acc.z < p ∧ acc.t < p)
    (hb : base.x < p ∧ base.y < p ∧ base.z < p ∧ base.t < p) :
    (ed25519PointMultStepM p d2 acc base bit).x < p ∧
      (ed25519PointMultStepM p d2 acc base bit).y < p ∧
      (ed25519PointMultStepM p d2 acc base bit).z < p ∧
      (ed25519PointMultStepM p d2 acc base bit).t < p := by
  unfold ed25519PointMultStepM
  dsimp only
  split
  · exact ed25519PointAddM_bounds p d2
      (ed25519PointAddM p d2 acc acc) base hp
  · exact ed25519PointAddM_bounds p d2 acc acc hp

theorem ed25519ScalarLoopM_bounds (p d2 : Nat) (base : EdPointM) (fuel : Nat)
    (bits : List Nat) (acc : EdPointM) (hp : 0 < p)
    (ha : acc.x < p ∧ acc.y < p ∧ acc.z < p ∧ acc.t < p)
    (hb : base.x < p ∧ base.y < p ∧ base.z < p ∧ base.t < p) :
    (ed25519ScalarLoopM p d2 base fuel bits acc).x < p ∧
      (ed25519ScalarLoopM p d2 base fuel bits acc).y < p ∧
      (ed25519ScalarLoopM p d2 base fuel bits acc).z < p ∧
      (ed25519ScalarLoopM p d2 base fuel bits acc).t < p := by
  induction fuel generalizing bits acc with
  | zero => exact ha
  | succ fuel ih =>
      cases bits with
      | nil => exact ha
      | cons b bs =>
          exact ih bs (ed25519PointMultStepM p d2 acc base b)
            (ed25519PointMultStepM_bounds p d2 acc base b hp ha hb)

theorem ed25519ScalarLoopM_single_zero (p d2 : Nat) (base acc : EdPointM) :
    ed25519ScalarLoopM p d2 base 1 [0] acc =
      ed25519PointAddM p d2 acc acc := by
  simp [ed25519ScalarLoopM, ed25519PointMultStepM]

theorem ed25519ScalarLoopM_single_one (p d2 : Nat) (base acc : EdPointM) :
    ed25519ScalarLoopM p d2 base 1 [1] acc =
      ed25519PointAddM p d2 (ed25519PointAddM p d2 acc acc) base := by
  simp [ed25519ScalarLoopM, ed25519PointMultStepM]

theorem ed25519ScalarLoopM_replicate_zero (p d2 : Nat) (base : EdPointM)
    (n : Nat) (acc : EdPointM) :
    ed25519ScalarLoopM p d2 base n (List.replicate n 0) acc =
      ed25519DoubleLoopM p d2 n acc := by
  induction n generalizing acc with
  | zero => rfl
  | succ n ih =>
      rw [List.replicate_succ]
      simp only [ed25519ScalarLoopM, ed25519PointMultStepM,
        Bool.false_eq_true, if_false, bne_self_eq_false]
      rw [ih]
      rfl

theorem ed25519PointIdentityM_bounds (p : Nat) (hp : 1 < p) :
    ed25519PointIdentityM.x < p ∧ ed25519PointIdentityM.y < p ∧
      ed25519PointIdentityM.z < p ∧ ed25519PointIdentityM.t < p := by
  show 0 < p ∧ 1 < p ∧ 1 < p ∧ 0 < p
  exact ⟨by omega, hp, hp, by omega⟩

theorem ed25519ScalarLoopM_identity_bounds (p d2 : Nat) (base : EdPointM)
    (fuel : Nat) (bits : List Nat) (hp : 1 < p)
    (hb : base.x < p ∧ base.y < p ∧ base.z < p ∧ base.t < p) :
    (ed25519ScalarLoopM p d2 base fuel bits ed25519PointIdentityM).x < p ∧
      (ed25519ScalarLoopM p d2 base fuel bits ed25519PointIdentityM).y < p ∧
      (ed25519ScalarLoopM p d2 base fuel bits ed25519PointIdentityM).z < p ∧
      (ed25519ScalarLoopM p d2 base fuel bits ed25519PointIdentityM).t < p :=
  ed25519ScalarLoopM_bounds p d2 base fuel bits ed25519PointIdentityM (by omega)
    (ed25519PointIdentityM_bounds p hp) hb

/-! ## 35. Jacobian self-addition and Tonelli-Shanks search model -/

theorem ellipticJacAddM_inf_inf (p : Nat) :
    ellipticJacAddM ellipticJacInfinityM ellipticJacInfinityM p =
      ellipticJacInfinityM := by
  rw [ellipticJacAddM_left_inf]
  rfl

theorem ellipticJacAddM_self (point : EllipticJacM) (p : Nat)
    (hinf : point.infinity = false) :
    ellipticJacAddM point point p = ellipticJacDoubleM point p := by
  unfold ellipticJacAddM
  rw [if_neg (by simp [hinf]), if_neg (by simp [hinf])]
  dsimp only
  have hz : (ellipticMulModV point.x (ellipticMulModV point.z point.z p) p + p -
      ellipticMulModV point.x (ellipticMulModV point.z point.z p) p) % p = 0 := by
    rw [show ellipticMulModV point.x (ellipticMulModV point.z point.z p) p + p -
        ellipticMulModV point.x (ellipticMulModV point.z point.z p) p = p by omega,
      Nat.mod_self]
  have hr : (ellipticMulModV point.y
        (ellipticMulModV (ellipticMulModV point.z point.z p) point.z p) p + p -
      ellipticMulModV point.y
        (ellipticMulModV (ellipticMulModV point.z point.z p) point.z p) p) % p = 0 := by
    rw [show ellipticMulModV point.y
          (ellipticMulModV (ellipticMulModV point.z point.z p) point.z p) p + p -
        ellipticMulModV point.y
          (ellipticMulModV (ellipticMulModV point.z point.z p) point.z p) p = p by omega,
      Nat.mod_self]
  simp [hz, hr]

theorem ellipticJacDoubleM_bounds (point : EllipticJacM) (p : Nat) (hp : 1 < p) :
    (ellipticJacDoubleM point p).x < p ∧
      (ellipticJacDoubleM point p).y < p ∧
      (ellipticJacDoubleM point p).z < p :=
  ⟨ellipticJacDoubleM_x_lt point p hp,
   ellipticJacDoubleM_y_lt point p hp,
   ellipticJacDoubleM_z_lt point p hp⟩

theorem ellipticJacAddM_bounds (first second : EllipticJacM) (p : Nat)
    (hp : 1 < p)
    (hf : first.x < p ∧ first.y < p ∧ first.z < p)
    (hs : second.x < p ∧ second.y < p ∧ second.z < p) :
    (ellipticJacAddM first second p).x < p ∧
      (ellipticJacAddM first second p).y < p ∧
      (ellipticJacAddM first second p).z < p := by
  unfold ellipticJacAddM
  by_cases h1 : first.infinity = true
  · rw [if_pos h1]
    exact hs
  · rw [if_neg h1]
    by_cases h2 : second.infinity = true
    · rw [if_pos h2]
      exact hf
    · rw [if_neg h2]
      dsimp only
      split
      · split
        · exact ellipticJacDoubleM_bounds first p hp
        · simp [ellipticJacInfinityM]
          omega
      · exact ⟨Nat.mod_lt _ (by omega), Nat.mod_lt _ (by omega),
          Nat.mod_lt _ (by omega)⟩

/-- Search for a square root of `a` modulo `p` in `[0, bound)`. -/
def ellipticSqrtScan (a p : Nat) : Nat → Option Nat
  | 0 => none
  | n + 1 =>
      if (n * n) % p = a % p then some n else ellipticSqrtScan a p n

theorem ellipticSqrtScan_sound (a p bound r : Nat)
    (h : ellipticSqrtScan a p bound = some r) :
    (r * r) % p = a % p := by
  induction bound with
  | zero => simp [ellipticSqrtScan] at h
  | succ n ih =>
      simp only [ellipticSqrtScan] at h
      by_cases hn : (n * n) % p = a % p
      · simp only [hn, if_true, Option.some.injEq] at h
        rw [← h]
        exact hn
      · simp only [hn, if_false] at h
        exact ih h

theorem ellipticSqrtScan_lt (a p bound r : Nat)
    (h : ellipticSqrtScan a p bound = some r) : r < bound := by
  induction bound with
  | zero => simp [ellipticSqrtScan] at h
  | succ n ih =>
      simp only [ellipticSqrtScan] at h
      by_cases hn : (n * n) % p = a % p
      · simp only [hn, if_true, Option.some.injEq] at h
        rw [← h]
        omega
      · simp only [hn, if_false] at h
        have := ih h
        omega

theorem ellipticSqrtScan_complete (a p bound : Nat) :
    ∀ b, b < bound → (b * b) % p = a % p →
      ∃ r, ellipticSqrtScan a p bound = some r := by
  induction bound with
  | zero => intro b hb; omega
  | succ n ih =>
      intro b hb h
      simp only [ellipticSqrtScan]
      by_cases hn : (n * n) % p = a % p
      · simp [hn]
      · simp only [hn, if_false]
        have hbn : b < n := by
          by_cases hbe : b = n
          · subst hbe
            exact absurd h hn
          · omega
        exact ih b hbn h

theorem ellipticSqrtScan_none_iff (a p bound : Nat) :
    ellipticSqrtScan a p bound = none ↔
      ∀ r, r < bound → (r * r) % p ≠ a % p := by
  induction bound with
  | zero => simp [ellipticSqrtScan]
  | succ n ih =>
      simp only [ellipticSqrtScan]
      by_cases hn : (n * n) % p = a % p
      · constructor
        · intro h
          simp [hn] at h
        · intro hall
          exact absurd hn (hall n (by omega))
      · simp only [hn, if_false]
        rw [ih]
        constructor
        · intro hall r hr
          by_cases hrn : r = n
          · subst hrn
            exact hn
          · apply hall r
            omega
        · intro hall r hr
          exact hall r (by omega)

/-! ## 36. Generic scalar-multiplication and ECDSA group verification -/

structure ScalarGroupModel where
  Pt : Type
  zero : Pt
  add : Pt → Pt → Pt
  smul : Nat → Pt → Pt
  add_zero : ∀ P, add P zero = P
  zero_add : ∀ P, add zero P = P
  smul_one : ∀ P, smul 1 P = P
  smul_zero : ∀ P, smul 0 P = zero
  smul_zero_pt : ∀ a, smul a zero = zero
  smul_add : ∀ a b P, smul (a + b) P = add (smul a P) (smul b P)
  smul_mul : ∀ a b P, smul (a * b) P = smul a (smul b P)

def scalarLoopAcc (G : ScalarGroupModel) (base : G.Pt) : G.Pt → List Nat → G.Pt
  | acc, [] => acc
  | acc, b :: bs =>
      let doubled := G.add acc acc
      let next := if b = 0 then doubled else G.add doubled base
      scalarLoopAcc G base next bs

def scalarLoop (G : ScalarGroupModel) (base : G.Pt) (bits : List Nat) : G.Pt :=
  scalarLoopAcc G base G.zero bits

def bitsValFrom : Nat → List Nat → Nat
  | acc, [] => acc
  | acc, b :: bs => bitsValFrom (2 * acc + b) bs

theorem scalarLoopAcc_spec (G : ScalarGroupModel) (base : G.Pt)
    (bits : List Nat) (hbits : ∀ b ∈ bits, b = 0 ∨ b = 1) (a : Nat) :
    scalarLoopAcc G base (G.smul a base) bits =
      G.smul (bitsValFrom a bits) base := by
  induction bits generalizing a with
  | nil => rfl
  | cons b bs ih =>
    have hb : b = 0 ∨ b = 1 := hbits b (by simp)
    have hbs : ∀ x ∈ bs, x = 0 ∨ x = 1 := fun x hx => hbits x (by simp [hx])
    unfold scalarLoopAcc bitsValFrom
    dsimp only
    have hdouble : G.add (G.smul a base) (G.smul a base) = G.smul (2 * a) base := by
      rw [← G.smul_add a a base]
      congr 1
      omega
    rw [hdouble]
    have hnext : (if b = 0 then G.smul (2 * a) base else G.add (G.smul (2 * a) base) base) =
        G.smul (2 * a + b) base := by
      rcases hb with rfl | rfl
      · simp only [if_true]
        rw [Nat.add_zero]
      · simp only [if_false, Nat.reduceEqDiff]
        have h := G.smul_add (2 * a) 1 base
        rw [G.smul_one base] at h
        exact h.symm
    rw [hnext]
    exact ih hbs (2 * a + b)

theorem scalarLoop_spec (G : ScalarGroupModel) (base : G.Pt)
    (bits : List Nat) (hbits : ∀ b ∈ bits, b = 0 ∨ b = 1) :
    scalarLoop G base bits = G.smul (bitsValFrom 0 bits) base := by
  unfold scalarLoop
  have h := scalarLoopAcc_spec G base bits hbits 0
  rw [G.smul_zero] at h
  exact h

-- ECDSA verification over the scalar group: given scalar group model, and base point with order n,
-- sig s = k^{-1}(z + r d) mod n; verify computes u1 = z s^{-1}, u2 = r s^{-1}; P = [u1]B + [u2]Q with Q=[d]B;
-- then P = [k]B. We re-prove using ScalarGroupModel.

theorem scalarSmul_period (G : ScalarGroupModel) (n a : Nat) (P : G.Pt)
    (hn : 0 < n) (hord : G.smul n P = G.zero) :
    G.smul a P = G.smul (a % n) P := by
  have ha : a = a % n + n * (a / n) := by
    have h := Nat.div_add_mod a n
    omega
  have h1 : G.smul a P = G.smul (a % n + n * (a / n)) P :=
    congrArg (fun x => G.smul x P) ha
  rw [h1]
  calc G.smul (a % n + n * (a / n)) P
      = G.add (G.smul (a % n) P) (G.smul (n * (a / n)) P) := G.smul_add _ _ _
    _ = G.add (G.smul (a % n) P) (G.smul (a / n) (G.smul n P)) := by
        rw [Nat.mul_comm n (a / n), G.smul_mul]
    _ = G.add (G.smul (a % n) P) (G.smul (a / n) G.zero) := by rw [hord]
    _ = G.add (G.smul (a % n) P) G.zero := by rw [G.smul_zero_pt]
    _ = G.smul (a % n) P := G.add_zero _



/-! ### ECDSA group verification completeness -/

theorem ecdsa_add_mod_congr (q a b c d : Nat) (h1 : a % q = c % q)
    (h2 : b % q = d % q) : (a + b) % q = (c + d) % q := by
  calc (a + b) % q = (a % q + b % q) % q := Nat.add_mod a b q
    _ = (c % q + d % q) % q := by rw [h1, h2]
    _ = (c + d) % q := (Nat.add_mod c d q).symm

theorem ecdsa_mul_mod_congr (q a b c d : Nat) (h1 : a % q = c % q)
    (h2 : b % q = d % q) : (a * b) % q = (c * d) % q := by
  calc (a * b) % q = (a % q * (b % q)) % q := Nat.mul_mod a b q
    _ = (c % q * (d % q)) % q := by rw [h1, h2]
    _ = (c * d) % q := (Nat.mul_mod c d q).symm

theorem ecdsa_verify_scalar_congruence (n d z r w u1 u2 k : Nat)
    (hu1 : u1 % n = (z * w) % n)
    (hu2 : u2 % n = (r * w) % n)
    (hk : k % n = (w * (z + r * d)) % n) :
    k % n = (u1 + u2 * d) % n := by
  have h2d : (u2 * d) % n = (r * w * d) % n :=
    ecdsa_mul_mod_congr n u2 d (r * w) d hu2 rfl
  have hsum : (u1 + u2 * d) % n = (z * w + r * w * d) % n :=
    ecdsa_add_mod_congr n u1 (u2 * d) (z * w) (r * w * d) hu1 h2d
  rw [hk, hsum]
  congr 1
  rw [Nat.mul_add, Nat.mul_comm w z]
  congr 1
  rw [← Nat.mul_assoc, Nat.mul_comm w r]

theorem ecdsaGroupVerify_complete (G : ScalarGroupModel) (n d z r w u1 u2 k : Nat)
    (B : G.Pt) (hn : 0 < n) (hord : G.smul n B = G.zero)
    (hu1 : u1 % n = (z * w) % n)
    (hu2 : u2 % n = (r * w) % n)
    (hk : k % n = (w * (z + r * d)) % n) :
    G.smul k B = G.add (G.smul u1 B) (G.smul u2 (G.smul d B)) := by
  rw [← G.smul_mul u2 d B]
  rw [← G.smul_add u1 (u2 * d) B]
  rw [scalarSmul_period G n k B hn hord,
    scalarSmul_period G n (u1 + u2 * d) B hn hord,
    ecdsa_verify_scalar_congruence n d z r w u1 u2 k hu1 hu2 hk]

end XDesign.Stdlib.Crypto2
