import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 400000

namespace XDesign.Stdlib.Crypto5

/-!
# X stdlib crypto, fifth group (pure algorithmic cores)

Lean 4 core-only models and machine-checked contracts for
`stdlib/ext/crypto/{mldsa,ecdsa,x25519,dsa,cipherx}.x`,
expanding the earlier coverage in `XDesign.Stdlib.Crypto2` with:

* ML-DSA (FIPS 204): parameter sets, `q`/zeta table arithmetic, modular
  add/sub/mul, centered representatives, `Decompose`/`UseHint`/`Power2Round`,
  bit packing, bounded/NTT sampling accept gates, hint encoding/decoding
  roundtrips and rejection gates, message hash framing, signature/public key
  size arithmetic and verification/signing gates.
* ECDSA: FIPS 186-4 digest scalar truncation, private-key range gates,
  DER length/integer/signature encoding and decoding (including the source
  DER strictness fix), and the P-256 72-byte signature bound.
* X25519: limb little-endian encode/decode roundtrip, field constants,
  clamping bit laws (idempotence and clamped low bits), and ladder swap laws.
* DSA: FIPS digest truncation fix (`leftmost min(N, outlen)` bits), parameter
  and verification range gates, signed-modulus public key rejection fix,
  and sign/verify nonce-result bounds.
* cipherx: CBC block gates and inverse roundtrip, CTR keystream/XOR
  involution, and reader/writer state gates.

Cryptographic hardness/constant-time assumptions are unmodeled; see
`formal/ProofLedgerCrypto5.md`.
-/

/-! ## 0. Shared list/byte helpers -/

def byteOk (b : Nat) : Bool := decide (b < 256)

def bytesOk (bs : List Nat) : Prop := ∀ b ∈ bs, b < 256

theorem bytesOk_nil : bytesOk [] := by
  intro b hb; simp at hb

theorem bytesOk_cons {b : Nat} {bs : List Nat} (hb : b < 256) (h : bytesOk bs) :
    bytesOk (b :: bs) := by
  intro x hx
  simp at hx
  rcases hx with rfl | hx
  · exact hb
  · exact h x hx

theorem bytesOk_append {a b : List Nat} (ha : bytesOk a) (hb : bytesOk b) :
    bytesOk (a ++ b) := by
  intro x hx
  rw [List.mem_append] at hx
  rcases hx with hx | hx
  · exact ha x hx
  · exact hb x hx

theorem bytesOk_map {f : Nat → Nat} {bs : List Nat} (h : bytesOk bs)
    (hf : ∀ b, b < 256 → f b < 256) : bytesOk (bs.map f) := by
  intro x hx
  rw [List.mem_map] at hx
  rcases hx with ⟨b, hb, rfl⟩
  exact hf b (h b hb)

theorem bytesOk_replicate (n a : Nat) (ha : a < 256) : bytesOk (List.replicate n a) := by
  intro x hx
  rw [List.mem_replicate] at hx
  rcases hx with ⟨_, rfl⟩
  exact ha

theorem bytesOk_range (n : Nat) (hn : n ≤ 256) : bytesOk (List.range n) := by
  intro x hx
  have hx' := List.mem_range.mp hx
  omega

theorem bytesOk_iff_all (bs : List Nat) :
    bytesOk bs ↔ bs.all (fun b => decide (b < 256)) = true := by
  rw [List.all_eq_true]
  constructor
  · intro h b hb
    exact decide_eq_true (h b hb)
  · intro h b hb
    exact of_decide_eq_true (h b hb)

def listAllLt (bs : List Nat) (bound : Nat) : Bool :=
  bs.all (fun b => decide (b < bound))

theorem listAllLt_iff (bs : List Nat) (bound : Nat) :
    listAllLt bs bound = true ↔ ∀ b ∈ bs, b < bound := by
  unfold listAllLt
  rw [List.all_eq_true]
  constructor
  · intro h b hb
    exact of_decide_eq_true (h b hb)
  · intro h b hb
    exact decide_eq_true (h b hb)

theorem listAllLt_of_forall {bs : List Nat} {bound : Nat}
    (h : ∀ b ∈ bs, b < bound) : listAllLt bs bound = true :=
  (listAllLt_iff bs bound).mpr h

theorem listAllLt_forall_of_eq {bs : List Nat} {bound : Nat}
    (h : listAllLt bs bound = true) : ∀ b ∈ bs, b < bound :=
  (listAllLt_iff bs bound).mp h

def listAnyGe (bs : List Nat) (bound : Nat) : Bool :=
  bs.any (fun b => decide (bound ≤ b))

theorem listAnyGe_iff (bs : List Nat) (bound : Nat) :
    listAnyGe bs bound = true ↔ ∃ b ∈ bs, bound ≤ b := by
  unfold listAnyGe
  rw [List.any_eq_true]
  constructor
  · intro h
    rcases h with ⟨b, hb, hle⟩
    exact ⟨b, hb, of_decide_eq_true hle⟩
  · intro h
    rcases h with ⟨b, hb, hle⟩
    exact ⟨b, hb, decide_eq_true hle⟩

/-! ## 1. ML-DSA constants and parameter sets -/

def mldsaQ : Nat := 8380417
def mldsaN : Nat := 256
def mldsaD : Nat := 13
def mldsaInv256 : Nat := 8347681

def mldsaHalf : Nat := 4190208

theorem mldsaQ_eq_formula : mldsaQ = 2 ^ 23 - 2 ^ 13 + 1 := by decide

theorem mldsaQ_pos : 0 < mldsaQ := by decide

theorem mldsaQ_gt_half : mldsaHalf < mldsaQ := by decide

theorem mldsaQ_half_eq : mldsaQ / 2 = mldsaHalf := by decide

theorem mldsaQ_mod_256 : mldsaQ % 256 = 1 := by decide

theorem mldsaQ_odd : mldsaQ % 2 = 1 := by decide

theorem mldsaInv256_mul : (mldsaInv256 * 256) % mldsaQ = 1 := by decide

theorem mldsaInv256_lt : mldsaInv256 < mldsaQ := by decide

def mldsaZetas : List Nat := [1, 4808194, 3765607, 3761513, 5178923, 5496691, 5234739, 5178987, 7778734, 3542485, 2682288, 2129892, 3764867, 7375178, 557458, 7159240, 5010068, 4317364, 2663378, 6705802, 4855975, 7946292, 676590, 7044481, 5152541, 1714295, 2453983, 1460718, 7737789, 4795319, 2815639, 2283733, 3602218, 3182878, 2740543, 4793971, 5269599, 2101410, 3704823, 1159875, 394148, 928749, 1095468, 4874037, 2071829, 4361428, 3241972, 2156050, 3415069, 1759347, 7562881, 4805951, 3756790, 6444618, 6663429, 4430364, 5483103, 3192354, 556856, 3870317, 2917338, 1853806, 3345963, 1858416, 3073009, 1277625, 5744944, 3852015, 4183372, 5157610, 5258977, 8106357, 2508980, 2028118, 1937570, 4564692, 2811291, 5396636, 7270901, 4158088, 1528066, 482649, 1148858, 5418153, 7814814, 169688, 2462444, 5046034, 4213992, 4892034, 1987814, 5183169, 1736313, 235407, 5130263, 3258457, 5801164, 1787943, 5989328, 6125690, 3482206, 4197502, 7080401, 6018354, 7062739, 2461387, 3035980, 621164, 3901472, 7153756, 2925816, 3374250, 1356448, 5604662, 2683270, 5601629, 4912752, 2312838, 7727142, 7921254, 348812, 8052569, 1011223, 6026202, 4561790, 6458164, 6143691, 1744507, 1753, 6444997, 5720892, 6924527, 2660408, 6600190, 8321269, 2772600, 1182243, 87208, 636927, 4415111, 4423672, 6084020, 5095502, 4663471, 8352605, 822541, 1009365, 5926272, 6400920, 1596822, 4423473, 4620952, 6695264, 4969849, 2678278, 4611469, 4829411, 635956, 8129971, 5925040, 4234153, 6607829, 2192938, 6653329, 2387513, 4768667, 8111961, 5199961, 3747250, 2296099, 1239911, 4541938, 3195676, 2642980, 1254190, 8368000, 2998219, 141835, 8291116, 2513018, 7025525, 613238, 7070156, 6161950, 7921677, 6458423, 4040196, 4908348, 2039144, 6500539, 7561656, 6201452, 6757063, 2105286, 6006015, 6346610, 586241, 7200804, 527981, 5637006, 6903432, 1994046, 2491325, 6987258, 507927, 7192532, 7655613, 6545891, 5346675, 8041997, 2647994, 3009748, 5767564, 4148469, 749577, 4357667, 3980599, 2569011, 6764887, 1723229, 1665318, 2028038, 1163598, 5011144, 3994671, 8368538, 7009900, 3020393, 3363542, 214880, 545376, 7609976, 3105558, 7277073, 508145, 7826699, 860144, 3430436, 140244, 6866265, 6195333, 3123762, 2358373, 6187330, 5365997, 6663603, 2926054, 7987710, 8077412, 3531229, 4405932, 4606686, 1900052, 7598542, 1054478, 7648983]

theorem mldsaZetas_length : mldsaZetas.length = 256 := by decide

theorem mldsaZetas_all_lt_q : ∀ z ∈ mldsaZetas, z < mldsaQ := by
  apply listAllLt_forall_of_eq
  decide

theorem mldsaZetas_nil_not_mem : mldsaZetas ≠ [] := by decide

theorem mldsaZetas_first : mldsaZetas.getD 1 0 = 4808194 := by decide
theorem mldsaZetas_last : mldsaZetas.getD 255 0 = 7648983 := by decide
theorem mldsaZetas_index0 : mldsaZetas.getD 0 0 = 1 := by decide

structure MldsaParams where
  name : String
  pkSize : Nat
  sigSize : Nat
  k : Nat
  l : Nat
  eta : Nat
  gamma1Bits : Nat
  gamma2Div : Nat
  tau : Nat
  omega : Nat
  lambda : Nat
deriving DecidableEq

def mldsaParams44 : MldsaParams :=
  { name := "ML-DSA-44", pkSize := 1312, sigSize := 2420, k := 4, l := 4, eta := 2,
    gamma1Bits := 17, gamma2Div := 88, tau := 39, omega := 80, lambda := 128 }

def mldsaParams65 : MldsaParams :=
  { name := "ML-DSA-65", pkSize := 1952, sigSize := 3309, k := 6, l := 5, eta := 4,
    gamma1Bits := 19, gamma2Div := 32, tau := 49, omega := 55, lambda := 192 }

def mldsaParams87 : MldsaParams :=
  { name := "ML-DSA-87", pkSize := 2592, sigSize := 4627, k := 8, l := 7, eta := 2,
    gamma1Bits := 19, gamma2Div := 32, tau := 60, omega := 75, lambda := 256 }

def mldsaMatch44 (p : MldsaParams) : Bool :=
  (p.name == "ML-DSA-44") && (p.pkSize == 1312) && (p.sigSize == 2420) &&
  (p.k == 4) && (p.l == 4) && (p.eta == 2) && (p.gamma1Bits == 17) &&
  (p.gamma2Div == 88) && (p.tau == 39) && (p.omega == 80) && (p.lambda == 128)

def mldsaMatch65 (p : MldsaParams) : Bool :=
  (p.name == "ML-DSA-65") && (p.pkSize == 1952) && (p.sigSize == 3309) &&
  (p.k == 6) && (p.l == 5) && (p.eta == 4) && (p.gamma1Bits == 19) &&
  (p.gamma2Div == 32) && (p.tau == 49) && (p.omega == 55) && (p.lambda == 192)

def mldsaMatch87 (p : MldsaParams) : Bool :=
  (p.name == "ML-DSA-87") && (p.pkSize == 2592) && (p.sigSize == 4627) &&
  (p.k == 8) && (p.l == 7) && (p.eta == 2) && (p.gamma1Bits == 19) &&
  (p.gamma2Div == 32) && (p.tau == 60) && (p.omega == 75) && (p.lambda == 256)

def mldsaParamsKind (p : MldsaParams) : Nat :=
  if mldsaMatch44 p = true then 44
  else if mldsaMatch65 p = true then 65
  else if mldsaMatch87 p = true then 87
  else 0

theorem mldsaMatch44_20 (p : MldsaParams) :
    mldsaMatch44 p = true ↔
      p.name = "ML-DSA-44" ∧ p.pkSize = 1312 ∧ p.sigSize = 2420 ∧ p.k = 4 ∧
      p.l = 4 ∧ p.eta = 2 ∧ p.gamma1Bits = 17 ∧ p.gamma2Div = 88 ∧
      p.tau = 39 ∧ p.omega = 80 ∧ p.lambda = 128 := by
  unfold mldsaMatch44
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

theorem mldsaMatch65_20 (p : MldsaParams) :
    mldsaMatch65 p = true ↔
      p.name = "ML-DSA-65" ∧ p.pkSize = 1952 ∧ p.sigSize = 3309 ∧ p.k = 6 ∧
      p.l = 5 ∧ p.eta = 4 ∧ p.gamma1Bits = 19 ∧ p.gamma2Div = 32 ∧
      p.tau = 49 ∧ p.omega = 55 ∧ p.lambda = 192 := by
  unfold mldsaMatch65
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

theorem mldsaMatch87_20 (p : MldsaParams) :
    mldsaMatch87 p = true ↔
      p.name = "ML-DSA-87" ∧ p.pkSize = 2592 ∧ p.sigSize = 4627 ∧ p.k = 8 ∧
      p.l = 7 ∧ p.eta = 2 ∧ p.gamma1Bits = 19 ∧ p.gamma2Div = 32 ∧
      p.tau = 60 ∧ p.omega = 75 ∧ p.lambda = 256 := by
  unfold mldsaMatch87
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

theorem mldsaParamsKind_44 : mldsaParamsKind mldsaParams44 = 44 := by decide
theorem mldsaParamsKind_65 : mldsaParamsKind mldsaParams65 = 65 := by decide
theorem mldsaParamsKind_87 : mldsaParamsKind mldsaParams87 = 87 := by decide

theorem mldsaParamsKind_44_sound (p : MldsaParams) (h : mldsaParamsKind p = 44) :
    p.name = "ML-DSA-44" ∧ p.pkSize = 1312 ∧ p.sigSize = 2420 ∧ p.k = 4 ∧
    p.l = 4 ∧ p.eta = 2 ∧ p.gamma1Bits = 17 ∧ p.gamma2Div = 88 ∧
    p.tau = 39 ∧ p.omega = 80 ∧ p.lambda = 128 := by
  unfold mldsaParamsKind at h
  by_cases hm : mldsaMatch44 p = true
  · exact (mldsaMatch44_20 p).mp hm
  · simp [hm] at h
    split at h
    · omega
    · split at h
      · omega
      · omega

-- theorem mldsaParamsKind_65_sound ...

theorem mldsaParamsKind_65_sound (p : MldsaParams) (h : mldsaParamsKind p = 65) :
    p.name = "ML-DSA-65" ∧ p.pkSize = 1952 ∧ p.sigSize = 3309 ∧ p.k = 6 ∧
    p.l = 5 ∧ p.eta = 4 ∧ p.gamma1Bits = 19 ∧ p.gamma2Div = 32 ∧
    p.tau = 49 ∧ p.omega = 55 ∧ p.lambda = 192 := by
  unfold mldsaParamsKind at h
  by_cases hm : mldsaMatch44 p = true
  · simp [hm] at h
  · simp [hm] at h
    by_cases hm2 : mldsaMatch65 p = true
    · exact (mldsaMatch65_20 p).mp hm2
    · simp [hm2] at h
      split at h
      · omega
      · omega

theorem mldsaParamsKind_87_sound (p : MldsaParams) (h : mldsaParamsKind p = 87) :
    p.name = "ML-DSA-87" ∧ p.pkSize = 2592 ∧ p.sigSize = 4627 ∧ p.k = 8 ∧
    p.l = 7 ∧ p.eta = 2 ∧ p.gamma1Bits = 19 ∧ p.gamma2Div = 32 ∧
    p.tau = 60 ∧ p.omega = 75 ∧ p.lambda = 256 := by
  unfold mldsaParamsKind at h
  by_cases hm : mldsaMatch44 p = true
  · simp [hm] at h
  · simp [hm] at h
    by_cases hm2 : mldsaMatch65 p = true
    · simp [hm2] at h
    · simp [hm2] at h
      by_cases hm3 : mldsaMatch87 p = true
      · exact (mldsaMatch87_20 p).mp hm3
      · simp [hm3] at h

theorem mldsaParamsKind_zero_iff (p : MldsaParams) :
    mldsaParamsKind p = 0 ↔
      mldsaMatch44 p ≠ true ∧ mldsaMatch65 p ≠ true ∧ mldsaMatch87 p ≠ true := by
  unfold mldsaParamsKind
  by_cases h1 : mldsaMatch44 p = true
  · simp [h1]
  · by_cases h2 : mldsaMatch65 p = true
    · simp [h1, h2]
    · by_cases h3 : mldsaMatch87 p = true
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

theorem mldsaParamsKind_pos_of_valid (p : MldsaParams) (h : mldsaParamsKind p ≠ 0) :
    mldsaParamsKind p = 44 ∨ mldsaParamsKind p = 65 ∨ mldsaParamsKind p = 87 := by
  unfold mldsaParamsKind at h ⊢
  by_cases h1 : mldsaMatch44 p = true
  · simp [h1]
  · by_cases h2 : mldsaMatch65 p = true
    · simp [h1, h2]
    · by_cases h3 : mldsaMatch87 p = true
      · simp [h1, h2, h3]
      · simp [h1, h2, h3] at h

def mldsaParamsEqual (a b : MldsaParams) : Bool :=
  (a.name == b.name) && (a.pkSize == b.pkSize) && (a.sigSize == b.sigSize) &&
  (a.k == b.k) && (a.l == b.l) && (a.eta == b.eta) &&
  (a.gamma1Bits == b.gamma1Bits) && (a.gamma2Div == b.gamma2Div) &&
  (a.tau == b.tau) && (a.omega == b.omega) && (a.lambda == b.lambda)

theorem mldsaParamsEqual_iff (a b : MldsaParams) :
    mldsaParamsEqual a b = true ↔ a = b := by
  cases a; cases b
  unfold mldsaParamsEqual
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc, MldsaParams.mk.injEq]

theorem mldsaParamsEqual_refl (a : MldsaParams) : mldsaParamsEqual a a = true :=
  (mldsaParamsEqual_iff a a).mpr rfl

def mldsaPkSize (p : MldsaParams) : Nat := p.pkSize
def mldsaSigSize (p : MldsaParams) : Nat := p.sigSize

theorem mldsaParams_pk_size_pos (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    0 < p.pkSize := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.1; omega
  · have := (mldsaParamsKind_65_sound p h).2.1; omega
  · have := (mldsaParamsKind_87_sound p h).2.1; omega

theorem mldsaParams_sig_size_pos (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    0 < p.sigSize := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.2.1; omega
  · have := (mldsaParamsKind_65_sound p h).2.2.1; omega
  · have := (mldsaParamsKind_87_sound p h).2.2.1; omega

theorem mldsaParams_k_pos (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    0 < p.k := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.2.2.1; omega
  · have := (mldsaParamsKind_65_sound p h).2.2.2.1; omega
  · have := (mldsaParamsKind_87_sound p h).2.2.2.1; omega

theorem mldsaParams_l_pos (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    0 < p.l := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.2.2.2.1; omega
  · have := (mldsaParamsKind_65_sound p h).2.2.2.2.1; omega
  · have := (mldsaParamsKind_87_sound p h).2.2.2.2.1; omega

theorem mldsaParams_eta_cases (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.eta = 2 ∨ p.eta = 4 := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.2.2.2.2.1; omega
  · have := (mldsaParamsKind_65_sound p h).2.2.2.2.2.1; omega
  · have := (mldsaParamsKind_87_sound p h).2.2.2.2.2.1; omega

theorem mldsaParams_gamma1Bits_pos (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    0 < p.gamma1Bits := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.2.2.2.2.2.1; omega
  · have := (mldsaParamsKind_65_sound p h).2.2.2.2.2.2.1; omega
  · have := (mldsaParamsKind_87_sound p h).2.2.2.2.2.2.1; omega

theorem mldsaParams_gamma2Div_cases (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.gamma2Div = 88 ∨ p.gamma2Div = 32 := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.2.2.2.2.2.2.1; omega
  · have := (mldsaParamsKind_65_sound p h).2.2.2.2.2.2.2.1; omega
  · have := (mldsaParamsKind_87_sound p h).2.2.2.2.2.2.2.1; omega

theorem mldsaParams_lambda_cases (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.lambda = 128 ∨ p.lambda = 192 ∨ p.lambda = 256 := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h).2.2.2.2.2.2.2.2.2.2; omega
  · have := (mldsaParamsKind_65_sound p h).2.2.2.2.2.2.2.2.2.2; omega
  · have := (mldsaParamsKind_87_sound p h).2.2.2.2.2.2.2.2.2.2; omega

theorem mldsaParams_pk_size_formula (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.pkSize = 32 + p.k * 320 := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · rcases mldsaParamsKind_44_sound p h with ⟨_, hpk, _, hk4, _⟩
    rw [hpk, hk4]
  · rcases mldsaParamsKind_65_sound p h with ⟨_, hpk, _, hk6, _⟩
    rw [hpk, hk6]
  · rcases mldsaParamsKind_87_sound p h with ⟨_, hpk, _, hk8, _⟩
    rw [hpk, hk8]

theorem mldsaParams_sig_size_formula (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.sigSize = p.lambda / 4 + p.l * (p.gamma1Bits + 1) * 32 + p.omega + p.k := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · rcases mldsaParamsKind_44_sound p h with
      ⟨_, _, hsig, hk4, hl4, _, hg1, _, _, homega, hlam⟩
    rw [hsig, hk4, hl4, hg1, homega, hlam]
  · rcases mldsaParamsKind_65_sound p h with
      ⟨_, _, hsig, hk6, hl5, _, hg1, _, _, homega, hlam⟩
    rw [hsig, hk6, hl5, hg1, homega, hlam]
  · rcases mldsaParamsKind_87_sound p h with
      ⟨_, _, hsig, hk8, hl7, _, hg1, _, _, homega, hlam⟩
    rw [hsig, hk8, hl7, hg1, homega, hlam]

theorem mldsaParams_pk_44 : mldsaParams44.pkSize = 1312 := by decide
theorem mldsaParams_pk_65 : mldsaParams65.pkSize = 1952 := by decide
theorem mldsaParams_pk_87 : mldsaParams87.pkSize = 2592 := by decide
theorem mldsaParams_sig_44 : mldsaParams44.sigSize = 2420 := by decide
theorem mldsaParams_sig_65 : mldsaParams65.sigSize = 3309 := by decide
theorem mldsaParams_sig_87 : mldsaParams87.sigSize = 4627 := by decide

theorem mldsaParams_tau_le_omega (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.tau ≤ p.omega := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · have := (mldsaParamsKind_44_sound p h); rcases this with ⟨_,_,_,_,_,_,_,_,htau,homega,_⟩; omega
  · have := (mldsaParamsKind_65_sound p h); rcases this with ⟨_,_,_,_,_,_,_,_,htau,homega,_⟩; omega
  · have := (mldsaParamsKind_87_sound p h); rcases this with ⟨_,_,_,_,_,_,_,_,htau,homega,_⟩; omega

theorem mldsaParams_beta_lt_gamma1 (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.tau * p.eta < 2 ^ p.gamma1Bits := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · rcases mldsaParamsKind_44_sound p h with ⟨_,_,_,_,_,heta,hg1,_,htau,_,_⟩
    rw [heta, hg1, htau]; decide
  · rcases mldsaParamsKind_65_sound p h with ⟨_,_,_,_,_,heta,hg1,_,htau,_,_⟩
    rw [heta, hg1, htau]; decide
  · rcases mldsaParamsKind_87_sound p h with ⟨_,_,_,_,_,heta,hg1,_,htau,_,_⟩
    rw [heta, hg1, htau]; decide

theorem mldsaParams_beta_lt_gamma2 (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.tau * p.eta < (mldsaQ - 1) / p.gamma2Div := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · rcases mldsaParamsKind_44_sound p h with ⟨_,_,_,_,_,heta,hg1,hg2,htau,_,_⟩
    rw [heta, hg2, htau]; decide
  · rcases mldsaParamsKind_65_sound p h with ⟨_,_,_,_,_,heta,hg1,hg2,htau,_,_⟩
    rw [heta, hg2, htau]; decide
  · rcases mldsaParamsKind_87_sound p h with ⟨_,_,_,_,_,heta,hg1,hg2,htau,_,_⟩
    rw [heta, hg2, htau]; decide

theorem mldsaParams_chLen_44 : mldsaParams44.lambda / 4 = 32 := by decide
theorem mldsaParams_chLen_65 : mldsaParams65.lambda / 4 = 48 := by decide
theorem mldsaParams_chLen_87 : mldsaParams87.lambda / 4 = 64 := by decide

theorem mldsaParams_zLen_44 : (mldsaParams44.gamma1Bits + 1) * 32 = 576 := by decide
theorem mldsaParams_zLen_65 : (mldsaParams65.gamma1Bits + 1) * 32 = 640 := by decide
theorem mldsaParams_zLen_87 : (mldsaParams87.gamma1Bits + 1) * 32 = 640 := by decide

/-! ## 2. ML-DSA modular arithmetic and centered representatives -/

def mldsaModAdd (a b : Nat) : Nat :=
  let s := a + b
  if mldsaQ ≤ s then s - mldsaQ else s

def mldsaModSub (a b : Nat) : Nat :=
  if a < b then a + mldsaQ - b else a - b

def mldsaModMul (a b : Nat) : Nat := (a * b) % mldsaQ

theorem mldsaModAdd_eq_mod {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModAdd a b = (a + b) % mldsaQ := by
  unfold mldsaModAdd
  by_cases h : mldsaQ ≤ a + b
  · simp [h]
    rw [Nat.mod_eq_sub_mod h, Nat.mod_eq_of_lt]
    omega
  · simp [h]
    exact (Nat.mod_eq_of_lt (by omega)).symm

theorem mldsaModAdd_lt {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModAdd a b < mldsaQ := by
  rw [mldsaModAdd_eq_mod ha hb]
  exact Nat.mod_lt _ (by decide)

theorem mldsaModSub_eq_mod {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModSub a b = (a + mldsaQ - b) % mldsaQ := by
  unfold mldsaModSub
  by_cases h : a < b
  · simp [h]
    exact (Nat.mod_eq_of_lt (by omega)).symm
  · simp [h]
    have hsum : a + mldsaQ - b = (a - b) + mldsaQ := by omega
    rw [hsum, Nat.add_mod_right]
    exact (Nat.mod_eq_of_lt (by omega)).symm

theorem mldsaModSub_lt {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModSub a b < mldsaQ := by
  rw [mldsaModSub_eq_mod ha hb]
  exact Nat.mod_lt _ (by decide)

theorem mldsaModMul_lt (a b : Nat) : mldsaModMul a b < mldsaQ := by
  unfold mldsaModMul
  exact Nat.mod_lt _ (by decide)

theorem mldsaModAdd_comm (a b : Nat) : mldsaModAdd a b = mldsaModAdd b a := by
  unfold mldsaModAdd
  rw [Nat.add_comm a b]

theorem mldsaModAdd_comm_lt {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModAdd a b = mldsaModAdd b a := mldsaModAdd_comm a b

theorem mldsaModAdd_zero_left (a : Nat) (ha : a < mldsaQ) :
    mldsaModAdd 0 a = a := by
  unfold mldsaModAdd
  simp
  intro h
  omega

theorem mldsaModAdd_zero_right (a : Nat) (ha : a < mldsaQ) :
    mldsaModAdd a 0 = a := by
  rw [mldsaModAdd_comm]
  exact mldsaModAdd_zero_left a ha

theorem mldsaModSub_self (a : Nat) (ha : a < mldsaQ) : mldsaModSub a a = 0 := by
  unfold mldsaModSub
  simp

theorem mldsaModSub_eq_zero_iff {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModSub a b = 0 ↔ a = b := by
  rw [mldsaModSub_eq_mod ha hb]
  constructor
  · intro h
    by_cases hab : a < b
    · have hsum : a + mldsaQ - b = mldsaQ - (b - a) := by omega
      have hpos : 0 < mldsaQ - (b - a) := by omega
      have hlt : mldsaQ - (b - a) < mldsaQ := by omega
      rw [hsum, Nat.mod_eq_of_lt hlt] at h
      omega
    · have hsum : a + mldsaQ - b = (a - b) + mldsaQ := by omega
      have hdiff : a - b < mldsaQ := by omega
      rw [hsum, Nat.add_mod_right, Nat.mod_eq_of_lt hdiff] at h
      omega
  · intro h
    subst h
    have hsum : a + mldsaQ - a = mldsaQ := by omega
    rw [hsum, Nat.mod_self]

theorem mldsaModSub_cancel {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModAdd (mldsaModSub a b) b = a := by
  have hs := mldsaModSub_lt ha hb
  rw [mldsaModAdd_eq_mod hs hb, mldsaModSub_eq_mod ha hb]
  rw [Nat.mod_add_mod]
  have hsum : a + mldsaQ - b + b = a + mldsaQ := by omega
  rw [hsum, Nat.add_mod_right, Nat.mod_eq_of_lt ha]

theorem mldsaModSub_add_cancel {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModAdd a (mldsaModSub b a) = b := by
  rw [mldsaModAdd_comm]
  exact mldsaModSub_cancel hb ha

theorem mldsaModMul_comm (a b : Nat) : mldsaModMul a b = mldsaModMul b a := by
  unfold mldsaModMul
  rw [Nat.mul_comm a b]

theorem mldsaModMul_zero_left (b : Nat) : mldsaModMul 0 b = 0 := by
  unfold mldsaModMul
  simp

theorem mldsaModMul_zero_right (a : Nat) : mldsaModMul a 0 = 0 := by
  rw [mldsaModMul_comm]; exact mldsaModMul_zero_left a

theorem mldsaModMul_one_left (a : Nat) (ha : a < mldsaQ) :
    mldsaModMul 1 a = a := by
  unfold mldsaModMul
  rw [Nat.one_mul, Nat.mod_eq_of_lt ha]

theorem mldsaModMul_one_right (a : Nat) (ha : a < mldsaQ) :
    mldsaModMul a 1 = a := by
  rw [mldsaModMul_comm]; exact mldsaModMul_one_left a ha

theorem mldsaModMul_eq_mod (a b : Nat) : mldsaModMul a b = (a * b) % mldsaQ := rfl

theorem mldsaModMul_mod_left (a b : Nat) :
    mldsaModMul (a % mldsaQ) b = mldsaModMul a b := by
  unfold mldsaModMul
  rw [Nat.mul_mod (a % mldsaQ) b mldsaQ, Nat.mod_mod]
  rw [← Nat.mul_mod a b mldsaQ]

theorem mldsaModMul_mod_right (a b : Nat) :
    mldsaModMul a (b % mldsaQ) = mldsaModMul a b := by
  rw [mldsaModMul_comm, mldsaModMul_mod_left, mldsaModMul_comm]

theorem mldsaModAdd_mod (a b : Nat) :
    mldsaModAdd (a % mldsaQ) (b % mldsaQ) = (a + b) % mldsaQ := by
  have hlt1 : a % mldsaQ < mldsaQ := Nat.mod_lt _ (by decide)
  have hlt2 : b % mldsaQ < mldsaQ := Nat.mod_lt _ (by decide)
  rw [mldsaModAdd_eq_mod hlt1 hlt2]
  rw [← Nat.add_mod a b mldsaQ]

/-! ### Centered representatives and bounded checks -/

def mldsaCenterInt (x : Nat) : Int :=
  if mldsaHalf < x then (x : Int) - (mldsaQ : Int) else (x : Int)

def mldsaAbsCentered (x : Nat) : Nat :=
  if mldsaHalf < x then mldsaQ - x else x

theorem mldsaQ_eq_two_half_add_one : mldsaQ = 2 * mldsaHalf + 1 := by decide

theorem mldsaCenterInt_bounds {x : Nat} (hx : x < mldsaQ) :
    -(mldsaHalf : Int) ≤ mldsaCenterInt x ∧ mldsaCenterInt x ≤ (mldsaHalf : Int) := by
  have hq : (mldsaQ : Int) = 2 * (mldsaHalf : Int) + 1 := by
    have := mldsaQ_eq_two_half_add_one
    exact_mod_cast this
  have hxI : (x : Int) < (mldsaQ : Int) := by exact_mod_cast hx
  unfold mldsaCenterInt
  by_cases h : mldsaHalf < x
  · have hI : (mldsaHalf : Int) < (x : Int) := by exact_mod_cast h
    rw [if_pos h]
    constructor
    · omega
    · omega
  · have hxH : x ≤ mldsaHalf := by omega
    have hxHI : (x : Int) ≤ (mldsaHalf : Int) := by exact_mod_cast hxH
    rw [if_neg h]
    constructor
    · omega
    · omega

theorem mldsaAbsCentered_le_half {x : Nat} (_hx : x < mldsaQ) :
    mldsaAbsCentered x ≤ mldsaHalf := by
  have hq := mldsaQ_eq_two_half_add_one
  unfold mldsaAbsCentered
  by_cases h : mldsaHalf < x
  · simp [h]; omega
  · simp [h]; omega

theorem mldsaAbsCentered_lt_q {x : Nat} (hx : x < mldsaQ) :
    mldsaAbsCentered x < mldsaQ := by
  have h1 := mldsaAbsCentered_le_half hx
  have h2 := mldsaQ_gt_half
  omega

theorem mldsaAbsCentered_eq_centerInt_natAbs {x : Nat} (hx : x < mldsaQ) :
    mldsaAbsCentered x = (mldsaCenterInt x).natAbs := by
  unfold mldsaAbsCentered mldsaCenterInt
  by_cases h : mldsaHalf < x
  · simp [h]
    have hneg : -((x : Int) - (mldsaQ : Int)) = (mldsaQ : Int) - x := by omega
    rw [← Int.natAbs_neg]
    rw [hneg]
    have hnn : 0 ≤ (mldsaQ : Int) - x := by omega
    have hc := Int.natAbs_of_nonneg hnn
    omega
  · simp [h]

theorem mldsaAbsCentered_zero_iff {x : Nat} (hx : x < mldsaQ) :
    mldsaAbsCentered x = 0 ↔ x = 0 := by
  unfold mldsaAbsCentered
  by_cases h : mldsaHalf < x
  · simp [h]
    omega
  · simp [h]

theorem mldsaAbsCentered_pos_iff {x : Nat} (hx : x < mldsaQ) :
    0 < mldsaAbsCentered x ↔ x ≠ 0 := by
  constructor
  · intro h hz; subst hz; simp [mldsaAbsCentered] at h
  · intro hz
    have h0 : ¬ mldsaAbsCentered x = 0 := fun h0 =>
      hz ((mldsaAbsCentered_zero_iff hx).mp h0)
    omega

theorem mldsaCenterInt_zero_iff {x : Nat} (hx : x < mldsaQ) :
    mldsaCenterInt x = 0 ↔ x = 0 := by
  unfold mldsaCenterInt
  by_cases h : mldsaHalf < x
  · simp [h]
    have hq := mldsaQ_gt_half
    omega
  · simp [h]

theorem mldsaCenterInt_wrap {x : Nat} (h : mldsaHalf < x) :
    mldsaCenterInt x = (x : Int) - (mldsaQ : Int) := by
  unfold mldsaCenterInt
  simp [h]

theorem mldsaCenterInt_no_wrap {x : Nat} (h : ¬ mldsaHalf < x) :
    mldsaCenterInt x = (x : Int) := by
  unfold mldsaCenterInt
  simp [h]

theorem mldsaAbsCentered_half : mldsaAbsCentered mldsaHalf = mldsaHalf := by decide
theorem mldsaAbsCentered_half_add_one : mldsaAbsCentered (mldsaHalf + 1) = mldsaHalf := by decide
theorem mldsaAbsCentered_q_minus_one : mldsaAbsCentered (mldsaQ - 1) = 1 := by decide
theorem mldsaAbsCentered_zero : mldsaAbsCentered 0 = 0 := by decide
theorem mldsaAbsCentered_q_minus_two : mldsaAbsCentered (mldsaQ - 2) = 2 := by decide

def mldsaPolyExceedsBound (p : List Nat) (bound : Nat) : Bool :=
  p.any (fun x => decide (bound ≤ mldsaAbsCentered x))

theorem mldsaPolyExceedsBound_iff (p : List Nat) (bound : Nat) :
    mldsaPolyExceedsBound p bound = true ↔ ∃ x ∈ p, bound ≤ mldsaAbsCentered x := by
  unfold mldsaPolyExceedsBound
  rw [List.any_eq_true]
  constructor
  · intro h
    rcases h with ⟨x, hx, hle⟩
    exact ⟨x, hx, of_decide_eq_true hle⟩
  · intro h
    rcases h with ⟨x, hx, hle⟩
    exact ⟨x, hx, decide_eq_true hle⟩

theorem mldsaPolyExceedsBound_false_iff (p : List Nat) (bound : Nat) :
    mldsaPolyExceedsBound p bound = false ↔ ∀ x ∈ p, mldsaAbsCentered x < bound := by
  constructor
  · intro h x hx
    have hnot : ¬ mldsaPolyExceedsBound p bound = true := by rw [h]; decide
    rw [mldsaPolyExceedsBound_iff] at hnot
    by_cases hge : bound ≤ mldsaAbsCentered x
    · exact absurd ⟨x, hx, hge⟩ hnot
    · omega
  · intro h
    cases hb : mldsaPolyExceedsBound p bound
    · rfl
    · rw [mldsaPolyExceedsBound_iff] at hb
      rcases hb with ⟨x, hx, hge⟩
      have := h x hx
      omega

theorem mldsaPolyExceedsBound_accepts {p : List Nat} {bound : Nat}
    (h : mldsaPolyExceedsBound p bound = true) :
    ∃ x ∈ p, bound ≤ mldsaAbsCentered x :=
  (mldsaPolyExceedsBound_iff p bound).mp h

theorem mldsaPolyExceedsBound_rejects {p : List Nat} {bound x : Nat}
    (h : mldsaPolyExceedsBound p bound = false) (hx : x ∈ p) :
    mldsaAbsCentered x < bound :=
  ((mldsaPolyExceedsBound_false_iff p bound).mp h) x hx

/-! ## 3. ML-DSA Decompose, UseHint and Power2Round -/

def mldsaGamma2 (div : Nat) : Nat := (mldsaQ - 1) / div

def mldsaDecomposeCore (r g2 : Nat) : Nat × Int :=
  let tg := 2 * g2
  let rem := r % tg
  let r0 : Int := if g2 < rem then (rem : Int) - (tg : Int) else (rem : Int)
  if (r : Int) - r0 = (mldsaQ : Int) - 1 then
    (0, r0 - 1)
  else
    (if g2 < rem then r / tg + 1 else r / tg, r0)

def mldsaDecompose (r div : Nat) : Nat × Int :=
  mldsaDecomposeCore r (mldsaGamma2 div)

def mldsaHighBits (r div : Nat) : Nat := (mldsaDecompose r div).1

def mldsaUseHint (r hint div : Nat) : Nat :=
  let p := mldsaDecompose r div
  let r1 := p.1
  let r0 := p.2
  if hint = 0 then r1
  else
    let m := div / 2
    if 0 < r0 then (r1 + 1) % m
    else (r1 + m - 1) % m

def mldsaLowBitsExceed (p : List Nat) (bound div : Nat) : Bool :=
  p.any (fun x =>
    let r0 := (mldsaDecompose x div).2
    decide (bound ≤ r0.natAbs))

theorem mldsaGamma2_88 : mldsaGamma2 88 = 95232 := by decide
theorem mldsaGamma2_32 : mldsaGamma2 32 = 261888 := by decide
theorem mldsaGamma2_88_pos : 0 < mldsaGamma2 88 := by decide
theorem mldsaGamma2_32_pos : 0 < mldsaGamma2 32 := by decide
theorem mldsaGamma2_88_lt_q : mldsaGamma2 88 < mldsaQ := by decide
theorem mldsaGamma2_32_lt_q : mldsaGamma2 32 < mldsaQ := by decide
theorem mldsaTwoGamma2_88 : 2 * mldsaGamma2 88 = 190464 := by decide
theorem mldsaTwoGamma2_32 : 2 * mldsaGamma2 32 = 523776 := by decide
theorem mldsaQm1_eq_44_twoGamma2 : mldsaQ - 1 = 44 * (2 * mldsaGamma2 88) := by decide
theorem mldsaQm1_eq_16_twoGamma2 : mldsaQ - 1 = 16 * (2 * mldsaGamma2 32) := by decide

-- Concrete decomposition samples matching the reference definition.
theorem mldsaDecompose_sample_88_0 :
    mldsaDecompose 0 88 = (0, 0) := by decide
theorem mldsaDecompose_sample_32_0 :
    mldsaDecompose 0 32 = (0, 0) := by decide
theorem mldsaDecompose_sample_88_qm1 :
    mldsaDecompose (mldsaQ - 1) 88 = (0, -1) := by decide
theorem mldsaDecompose_sample_32_qm1 :
    mldsaDecompose (mldsaQ - 1) 32 = (0, -1) := by decide
theorem mldsaDecompose_sample_88_g2 :
    mldsaDecompose 95232 88 = (0, 95232) := by decide
theorem mldsaDecompose_sample_88_g2_add_one :
    mldsaDecompose 95233 88 = (1, -95231) := by decide
theorem mldsaDecompose_sample_32_g2 :
    mldsaDecompose 261888 32 = (0, 261888) := by decide
theorem mldsaDecompose_sample_32_g2_add_one :
    mldsaDecompose 261889 32 = (1, -261887) := by decide

theorem mldsaDecomposeCore_bounds (r g2 M : Nat)
    (hg2 : 0 < g2) (hM : 0 < M) (hr : r < mldsaQ)
    (hQ : mldsaQ - 1 = M * (2 * g2)) :
    (mldsaDecomposeCore r g2).1 < M ∧
    -(g2 : Int) ≤ (mldsaDecomposeCore r g2).2 ∧
    (mldsaDecomposeCore r g2).2 ≤ (g2 : Int) := by
  let tg := 2 * g2
  have htg : tg = 2 * g2 := rfl
  have htgpos : 0 < tg := by
    change 0 < 2 * g2
    omega
  have hQtg : mldsaQ - 1 = M * tg := hQ
  have hdm : tg * (r / tg) + r % tg = r := Nat.div_add_mod r tg
  have hmodlt : r % tg < tg := Nat.mod_lt r htgpos
  have hq_le : r / tg ≤ M := by
    have hlt : r < (M + 1) * tg := by
      have h1 : (M + 1) * tg = M * tg + tg := by rw [Nat.add_mul, Nat.one_mul]
      omega
    have := (Nat.div_lt_iff_lt_mul htgpos).mpr hlt
    omega
  have hqM_rem : r / tg = M → r = M * tg ∧ r % tg = 0 := by
    intro hq
    have hdm' := hdm
    rw [hq] at hdm'
    have hmc : tg * M = M * tg := Nat.mul_comm tg M
    rw [hmc] at hdm'
    have hrle : r ≤ M * tg := by omega
    constructor <;> omega
  have hQcast : (mldsaQ : Int) - 1 = (M : Int) * (tg : Int) := by
    have hc : ((mldsaQ - 1 : Nat) : Int) = (M : Int) * (tg : Int) := by
      exact_mod_cast hQtg
    omega
  have hdmI : (r : Int) = (tg : Int) * ((r / tg : Nat) : Int) + ((r % tg : Nat) : Int) := by
    have hc : ((tg * (r / tg) + r % tg : Nat) : Int) =
        (tg : Int) * ((r / tg : Nat) : Int) + ((r % tg : Nat) : Int) := by
      push_cast; rfl
    omega
  unfold mldsaDecomposeCore
  dsimp only
  rw [← htg]
  have htgI : (tg : Int) = 2 * (g2 : Int) := by
    rw [htg]
    push_cast
    rfl
  have hmodltI : ((r % tg : Nat) : Int) < (tg : Int) := by exact_mod_cast hmodlt
  have hg2I : (1 : Int) ≤ (g2 : Int) := by exact_mod_cast hg2
  by_cases hrem : g2 < r % tg
  · have hsp_iff :
        ((r : Int) - (((r % tg : Nat) : Int) - (tg : Int)) = (mldsaQ : Int) - 1) ↔
        r / tg + 1 = M := by
      constructor
      · intro hs
        have hmulI : (tg : Int) * ((r / tg : Nat) : Int) + (tg : Int) =
            (M : Int) * (tg : Int) := by omega
        have hnatAdd : tg * (r / tg) + tg = M * tg := by
          have hcast : ((tg * (r / tg) + tg : Nat) : Int) = (M : Int) * (tg : Int) := by
            have h1 : ((tg * (r / tg) + tg : Nat) : Int) =
                (tg : Int) * ((r / tg : Nat) : Int) + (tg : Int) := by
              push_cast; rfl
            omega
          exact_mod_cast hcast
        have hmulNat : tg * (r / tg + 1) = M * tg := by
          rw [Nat.mul_add, Nat.mul_one]
          exact hnatAdd
        have h' : tg * (r / tg + 1) = tg * M := by
          rw [hmulNat, Nat.mul_comm M tg]
        exact Nat.eq_of_mul_eq_mul_left htgpos h'
      · intro hq1
        have hmulNat : tg * (r / tg + 1) = M * tg := by
          rw [hq1, Nat.mul_comm M tg]
        have hnatAdd : tg * (r / tg) + tg = M * tg := by
          have h := hmulNat
          rw [Nat.mul_add, Nat.mul_one] at h
          exact h
        have hmulI : (tg : Int) * ((r / tg : Nat) : Int) + (tg : Int) =
            (M : Int) * (tg : Int) := by
          have hcast : ((tg * (r / tg) + tg : Nat) : Int) = (M : Int) * (tg : Int) := by
            exact_mod_cast hnatAdd
          have h1 : ((tg * (r / tg) + tg : Nat) : Int) =
              (tg : Int) * ((r / tg : Nat) : Int) + (tg : Int) := by
            push_cast; rfl
          omega
        omega
    have hq_lt : r / tg < M := by
      have hqne : r / tg ≠ M := by
        intro hq
        have hrem0 := (hqM_rem hq).2
        omega
      omega
    by_cases hsp :
        ((r : Int) - (((r % tg : Nat) : Int) - (tg : Int)) = (mldsaQ : Int) - 1)
    · simp only [hrem, hsp, if_true, if_false]
      have hremI : (g2 : Int) < ((r % tg : Nat) : Int) := by exact_mod_cast hrem
      constructor
      · exact hM
      · constructor <;> omega
    · simp only [hrem, hsp, if_true, if_false]
      have hremI : (g2 : Int) < ((r % tg : Nat) : Int) := by exact_mod_cast hrem
      have hne : r / tg + 1 ≠ M := fun h => hsp (hsp_iff.mpr h)
      constructor
      · omega
      · constructor <;> omega
  · have hle : r % tg ≤ g2 := by omega
    have hleI : ((r % tg : Nat) : Int) ≤ (g2 : Int) := by exact_mod_cast hle
    have hsp_iff :
        ((r : Int) - ((r % tg : Nat) : Int) = (mldsaQ : Int) - 1) ↔ r / tg = M := by
      constructor
      · intro hs
        have hmulI : (tg : Int) * ((r / tg : Nat) : Int) =
            (M : Int) * (tg : Int) := by omega
        have hnat : tg * (r / tg) = M * tg := by
          have hcast : ((tg * (r / tg) : Nat) : Int) = (M : Int) * (tg : Int) := by
            have h1 : ((tg * (r / tg) : Nat) : Int) =
                (tg : Int) * ((r / tg : Nat) : Int) := by
              push_cast; rfl
            omega
          exact_mod_cast hcast
        have h' : tg * (r / tg) = tg * M := by
          rw [hnat, Nat.mul_comm M tg]
        exact Nat.eq_of_mul_eq_mul_left htgpos h'
      · intro hqM
        have hrM := (hqM_rem hqM).1
        have hrem0 := (hqM_rem hqM).2
        have hrI : (r : Int) = (M : Int) * (tg : Int) := by
          have hcast : ((M * tg : Nat) : Int) = (M : Int) * (tg : Int) := by
            push_cast; rfl
          omega
        have hrem0I : ((r % tg : Nat) : Int) = 0 := by exact_mod_cast hrem0
        omega
    by_cases hsp : ((r : Int) - ((r % tg : Nat) : Int) = (mldsaQ : Int) - 1)
    · simp only [hrem, hsp, if_true, if_false]
      have hrem0 := (hqM_rem (hsp_iff.mp hsp)).2
      have hrem0I : ((r % tg : Nat) : Int) = 0 := by exact_mod_cast hrem0
      constructor
      · exact hM
      · constructor <;> omega
    · simp only [hrem, hsp, if_true, if_false]
      have hne : r / tg ≠ M := fun h => hsp (hsp_iff.mpr h)
      have hq_lt : r / tg < M := by omega
      constructor
      · omega
      · constructor <;> omega

theorem mldsaDecomposeCore_r1_lt (r g2 M : Nat)
    (hg2 : 0 < g2) (hM : 0 < M) (hr : r < mldsaQ)
    (hQ : mldsaQ - 1 = M * (2 * g2)) :
    (mldsaDecomposeCore r g2).1 < M :=
  (mldsaDecomposeCore_bounds r g2 M hg2 hM hr hQ).1

theorem mldsaDecomposeCore_r0_bounds (r g2 M : Nat)
    (hg2 : 0 < g2) (hM : 0 < M) (hr : r < mldsaQ)
    (hQ : mldsaQ - 1 = M * (2 * g2)) :
    -(g2 : Int) ≤ (mldsaDecomposeCore r g2).2 ∧
    (mldsaDecomposeCore r g2).2 ≤ (g2 : Int) := by
  have h := mldsaDecomposeCore_bounds r g2 M hg2 hM hr hQ
  exact ⟨h.2.1, h.2.2⟩

theorem mldsaDecompose_r1_lt (r div : Nat) (hr : r < mldsaQ)
    (hd : div = 88 ∨ div = 32) :
    (mldsaDecompose r div).1 < div / 2 := by
  rcases hd with rfl | rfl
  · have h := mldsaDecomposeCore_r1_lt r (mldsaGamma2 88) 44
      mldsaGamma2_88_pos (by decide) hr mldsaQm1_eq_44_twoGamma2
    simpa [mldsaDecompose, mldsaGamma2_88] using h
  · have h := mldsaDecomposeCore_r1_lt r (mldsaGamma2 32) 16
      mldsaGamma2_32_pos (by decide) hr mldsaQm1_eq_16_twoGamma2
    simpa [mldsaDecompose, mldsaGamma2_32] using h

theorem mldsaDecompose_r0_bounds (r div : Nat) (hr : r < mldsaQ)
    (hd : div = 88 ∨ div = 32) :
    -(mldsaGamma2 div : Int) ≤ (mldsaDecompose r div).2 ∧
    (mldsaDecompose r div).2 ≤ (mldsaGamma2 div : Int) := by
  rcases hd with rfl | rfl
  · have h := mldsaDecomposeCore_r0_bounds r (mldsaGamma2 88) 44
      mldsaGamma2_88_pos (by decide) hr mldsaQm1_eq_44_twoGamma2
    simpa [mldsaDecompose, mldsaGamma2_88] using h
  · have h := mldsaDecomposeCore_r0_bounds r (mldsaGamma2 32) 16
      mldsaGamma2_32_pos (by decide) hr mldsaQm1_eq_16_twoGamma2
    simpa [mldsaDecompose, mldsaGamma2_32] using h

theorem mldsaUseHint_hint_zero (r div : Nat) :
    mldsaUseHint r 0 div = (mldsaDecompose r div).1 := by
  unfold mldsaUseHint
  simp

theorem mldsaUseHint_lt (r hint div : Nat) (hr : r < mldsaQ)
    (hd : div = 88 ∨ div = 32) :
    mldsaUseHint r hint div < div / 2 := by
  unfold mldsaUseHint
  have hr1 := mldsaDecompose_r1_lt r div hr hd
  have hm : 0 < div / 2 := by
    rcases hd with rfl | rfl <;> decide
  by_cases hh : hint = 0
  · simp only [hh, if_true, ite_true]
    exact hr1
  · simp only [hh, if_false, ite_false]
    split
    · exact Nat.mod_lt _ hm
    · exact Nat.mod_lt _ hm

theorem mldsaUseHint_hint_ne_zero_formula (r hint div : Nat) (hh : hint ≠ 0) :
    mldsaUseHint r hint div =
      if 0 < (mldsaDecompose r div).2 then
        ((mldsaDecompose r div).1 + 1) % (div / 2)
      else
        ((mldsaDecompose r div).1 + div / 2 - 1) % (div / 2) := by
  unfold mldsaUseHint
  simp [hh]

theorem mldsaUseHint_sample_0 : mldsaUseHint 0 0 88 = 0 := by decide
theorem mldsaUseHint_sample_1 : mldsaUseHint 95233 1 88 = 0 := by decide
theorem mldsaUseHint_sample_2 : mldsaUseHint 95232 1 88 = 1 := by decide

theorem mldsaLowBitsExceed_iff (p : List Nat) (bound div : Nat) :
    mldsaLowBitsExceed p bound div = true ↔
      ∃ x ∈ p, bound ≤ (mldsaDecompose x div).2.natAbs := by
  unfold mldsaLowBitsExceed
  rw [List.any_eq_true]
  constructor
  · intro h
    rcases h with ⟨x, hx, hle⟩
    exact ⟨x, hx, of_decide_eq_true hle⟩
  · intro h
    rcases h with ⟨x, hx, hle⟩
    exact ⟨x, hx, decide_eq_true hle⟩

theorem mldsaLowBitsExceed_false_iff (p : List Nat) (bound div : Nat) :
    mldsaLowBitsExceed p bound div = false ↔
      ∀ x ∈ p, (mldsaDecompose x div).2.natAbs < bound := by
  constructor
  · intro h x hx
    have hnot : ¬ mldsaLowBitsExceed p bound div = true := by rw [h]; decide
    rw [mldsaLowBitsExceed_iff] at hnot
    by_cases hge : bound ≤ (mldsaDecompose x div).2.natAbs
    · exact absurd ⟨x, hx, hge⟩ hnot
    · omega
  · intro h
    cases hb : mldsaLowBitsExceed p bound div
    · rfl
    · rw [mldsaLowBitsExceed_iff] at hb
      rcases hb with ⟨x, hx, hge⟩
      have := h x hx
      omega

theorem mldsaLowBitsExceed_accepts {p : List Nat} {bound div : Nat}
    (h : mldsaLowBitsExceed p bound div = true) :
    ∃ x ∈ p, bound ≤ (mldsaDecompose x div).2.natAbs :=
  (mldsaLowBitsExceed_iff p bound div).mp h

theorem mldsaLowBitsExceed_rejects {p : List Nat} {bound div x : Nat}
    (h : mldsaLowBitsExceed p bound div = false) (hx : x ∈ p) :
    (mldsaDecompose x div).2.natAbs < bound :=
  ((mldsaLowBitsExceed_false_iff p bound div).mp h) x hx

theorem mldsaLowBitsAbs_le_gamma2 {x div : Nat} (hx : x < mldsaQ)
    (hd : div = 88 ∨ div = 32) :
    (mldsaDecompose x div).2.natAbs ≤ mldsaGamma2 div := by
  have hb := mldsaDecompose_r0_bounds x div hx hd
  rcases Int.natAbs_eq (mldsaDecompose x div).2 with h1 | h1 <;> omega

theorem mldsaLowBitsExceed_bound_above_gamma2 {p : List Nat} {div bound : Nat}
    (hd : div = 88 ∨ div = 32)
    (hall : ∀ x ∈ p, x < mldsaQ)
    (hbound : mldsaGamma2 div < bound) :
    mldsaLowBitsExceed p bound div = false := by
  rw [mldsaLowBitsExceed_false_iff]
  intro x hx
  have hle := mldsaLowBitsAbs_le_gamma2 (hall x hx) hd
  omega

def mldsaPower2Round (r : Nat) : Nat × Int :=
  let rem := r % 8192
  let r0 : Int := if 4096 < rem then (rem : Int) - 8192 else (rem : Int)
  let r1 := if 4096 < rem then r / 8192 + 1 else r / 8192
  (r1, r0)

theorem mldsaPower2Round_sample_0 : mldsaPower2Round 0 = (0, 0) := by decide
theorem mldsaPower2Round_sample_4096 : mldsaPower2Round 4096 = (0, 4096) := by decide
theorem mldsaPower2Round_sample_4097 : mldsaPower2Round 4097 = (1, -4095) := by decide
theorem mldsaPower2Round_sample_8191 : mldsaPower2Round 8191 = (1, -1) := by decide
theorem mldsaPower2Round_sample_8192 : mldsaPower2Round 8192 = (1, 0) := by decide
theorem mldsaPower2Round_sample_qm1 :
    mldsaPower2Round (mldsaQ - 1) = (1023, 0) := by decide

theorem mldsaPower2Round_r0_bounds (r : Nat) :
    -4096 ≤ (mldsaPower2Round r).2 ∧ (mldsaPower2Round r).2 ≤ 4096 := by
  unfold mldsaPower2Round
  dsimp only
  have hmod := Nat.mod_lt r (show 0 < 8192 by decide)
  by_cases h : 4096 < r % 8192 <;> simp [h] <;> omega

theorem mldsaPower2Round_reconstruct (r : Nat) :
    ((mldsaPower2Round r).1 : Int) * 8192 + (mldsaPower2Round r).2 = (r : Int) := by
  unfold mldsaPower2Round
  dsimp only
  have hdm := Nat.div_add_mod r 8192
  have hmodlt := Nat.mod_lt r (show 0 < 8192 by decide)
  have hdmI : (8192 : Int) * ((r / 8192 : Nat) : Int) + ((r % 8192 : Nat) : Int) = (r : Int) := by
    have h : ((8192 * (r / 8192) + r % 8192 : Nat) : Int) =
        (8192 : Int) * ((r / 8192 : Nat) : Int) + ((r % 8192 : Nat) : Int) := by
      push_cast; rfl
    omega
  by_cases h : 4096 < r % 8192
  · simp only [h, if_true]
    omega
  · simp only [h, if_false]
    omega

theorem mldsaPower2Round_r1_lt_1024 (r : Nat) (hr : r < mldsaQ) :
    (mldsaPower2Round r).1 < 1024 := by
  unfold mldsaPower2Round
  dsimp only
  have hQ : mldsaQ - 1 = 1023 * 8192 := by decide
  have hdm := Nat.div_add_mod r 8192
  have hmodlt := Nat.mod_lt r (show 0 < 8192 by decide)
  have hq_le : r / 8192 ≤ 1023 := by
    have hrle : r ≤ 1023 * 8192 := by omega
    have hlt : r < 1024 * 8192 := by rw [Nat.mul_comm]; omega
    have := (Nat.div_lt_iff_lt_mul (show 0 < 8192 by decide)).mpr hlt
    omega
  by_cases h : 4096 < r % 8192
  · simp only [h, if_true]
    have hq_ne : r / 8192 ≠ 1023 := by
      intro hq
      have hdm' := hdm
      rw [hq] at hdm'
      omega
    omega
  · simp only [h, if_false]
    omega

/-! ## 4. ML-DSA polynomial helpers and bit packing -/

def mldsaZeroPoly : List Nat := List.replicate 256 0

theorem mldsaZeroPoly_length : mldsaZeroPoly.length = 256 := by decide
theorem mldsaZeroPoly_all_lt_q : listAllLt mldsaZeroPoly mldsaQ = true := by decide

def mldsaPolyAdd (a b : List Nat) : List Nat :=
  (List.range 256).map (fun i => mldsaModAdd (a.getD i 0) (b.getD i 0))

def mldsaPolySub (a b : List Nat) : List Nat :=
  (List.range 256).map (fun i => mldsaModSub (a.getD i 0) (b.getD i 0))

theorem mldsaPolyAdd_length (a b : List Nat) : (mldsaPolyAdd a b).length = 256 := by
  unfold mldsaPolyAdd
  rw [List.length_map, List.length_range]

theorem mldsaPolySub_length (a b : List Nat) : (mldsaPolySub a b).length = 256 := by
  unfold mldsaPolySub
  rw [List.length_map, List.length_range]

theorem mldsaPolyAdd_getD (a b : List Nat) (i : Nat) (hi : i < 256) :
    (mldsaPolyAdd a b).getD i 0 = mldsaModAdd (a.getD i 0) (b.getD i 0) := by
  unfold mldsaPolyAdd
  rw [List.getD_eq_getElem?_getD]
  have hlen : ((List.range 256).map (fun i => mldsaModAdd (a.getD i 0) (b.getD i 0))).length = 256 := by
    rw [List.length_map, List.length_range]
  rw [List.getElem?_eq_getElem (by omega)]
  simp

theorem mldsaPolySub_getD (a b : List Nat) (i : Nat) (hi : i < 256) :
    (mldsaPolySub a b).getD i 0 = mldsaModSub (a.getD i 0) (b.getD i 0) := by
  unfold mldsaPolySub
  rw [List.getD_eq_getElem?_getD]
  have hlen : ((List.range 256).map (fun i => mldsaModSub (a.getD i 0) (b.getD i 0))).length = 256 := by
    rw [List.length_map, List.length_range]
  rw [List.getElem?_eq_getElem (by omega)]
  simp

theorem mldsaPolyAdd_all_lt_q {a b : List Nat}
    (ha : ∀ i ∈ List.range 256, a.getD i 0 < mldsaQ)
    (hb : ∀ i ∈ List.range 256, b.getD i 0 < mldsaQ) :
    ∀ x ∈ mldsaPolyAdd a b, x < mldsaQ := by
  intro x hx
  unfold mldsaPolyAdd at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  rw [List.mem_range] at hi
  exact mldsaModAdd_lt (ha i (List.mem_range.mpr hi)) (hb i (List.mem_range.mpr hi))

theorem mldsaPolySub_all_lt_q {a b : List Nat}
    (ha : ∀ i ∈ List.range 256, a.getD i 0 < mldsaQ)
    (hb : ∀ i ∈ List.range 256, b.getD i 0 < mldsaQ) :
    ∀ x ∈ mldsaPolySub a b, x < mldsaQ := by
  intro x hx
  unfold mldsaPolySub at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  rw [List.mem_range] at hi
  exact mldsaModSub_lt (ha i (List.mem_range.mpr hi)) (hb i (List.mem_range.mpr hi))

theorem mldsaPolyAdd_pointwise_comm (a b : List Nat) (i : Nat) (hi : i < 256) :
    (mldsaPolyAdd a b).getD i 0 = (mldsaPolyAdd b a).getD i 0 := by
  rw [mldsaPolyAdd_getD a b i hi, mldsaPolyAdd_getD b a i hi, mldsaModAdd_comm]

theorem mldsaPolySub_pointwise_cancel {a b : List Nat}
    (ha : ∀ i ∈ List.range 256, a.getD i 0 < mldsaQ)
    (hb : ∀ i ∈ List.range 256, b.getD i 0 < mldsaQ)
    (i : Nat) (hi : i < 256) :
    (mldsaPolyAdd (mldsaPolySub a b) b).getD i 0 = a.getD i 0 := by
  have h1 : i ∈ List.range 256 := List.mem_range.mpr hi
  rw [mldsaPolyAdd_getD _ _ i hi, mldsaPolySub_getD a b i hi]
  exact mldsaModSub_cancel (ha i h1) (hb i h1)

def mldsaMask (bits : Nat) : Nat := 2 ^ bits - 1

theorem mldsaMask_lt (bits : Nat) (hb : 0 < bits) : mldsaMask bits < 2 ^ bits := by
  unfold mldsaMask
  have : 0 < 2 ^ bits := Nat.two_pow_pos bits
  omega

theorem mldsaMask_zero : mldsaMask 0 = 0 := by decide
theorem mldsaMask_10 : mldsaMask 10 = 1023 := by decide
theorem mldsaMask_18 : mldsaMask 18 = 262143 := by decide
theorem mldsaMask_20 : mldsaMask 20 = 1048575 := by decide
theorem mldsaMask_6 : mldsaMask 6 = 63 := by decide
theorem mldsaMask_4 : mldsaMask 4 = 15 := by decide

def mldsaPackChunks : List Nat → Nat → Nat
  | [], _ => 0
  | v :: rest, bits => (v % 2 ^ bits) + 2 ^ bits * mldsaPackChunks rest bits

theorem mldsaPackChunks_head_mod (v : Nat) (rest : List Nat) (bits : Nat) :
    mldsaPackChunks (v :: rest) bits % 2 ^ bits = v % 2 ^ bits := by
  unfold mldsaPackChunks
  rw [Nat.add_mul_mod_self_left, Nat.mod_mod]

theorem mldsaPackChunks_head_div (v : Nat) (rest : List Nat) (bits : Nat)
    (hb : 0 < bits) :
    mldsaPackChunks (v :: rest) bits / 2 ^ bits = mldsaPackChunks rest bits := by
  unfold mldsaPackChunks
  have hpow : 0 < 2 ^ bits := Nat.two_pow_pos bits
  rw [Nat.add_mul_div_left _ _ hpow]
  have hlt : v % 2 ^ bits < 2 ^ bits := Nat.mod_lt _ hpow
  rw [Nat.div_eq_of_lt hlt, Nat.zero_add]
  rw [mldsaPackChunks.eq_def]

theorem mldsaPackChunks_lt (vals : List Nat) (bits : Nat) :
    mldsaPackChunks vals bits < (2 ^ bits) ^ vals.length := by
  induction vals with
  | nil =>
      simp [mldsaPackChunks]
  | cons v rest ih =>
      unfold mldsaPackChunks
      have hpow : 0 < 2 ^ bits := Nat.two_pow_pos bits
      have hv : v % 2 ^ bits ≤ 2 ^ bits - 1 := by
        have := Nat.mod_lt v hpow
        omega
      have ih' : mldsaPackChunks rest bits + 1 ≤ (2 ^ bits) ^ rest.length := by
        have hpos : 0 < (2 ^ bits) ^ rest.length := Nat.pow_pos (Nat.two_pow_pos bits)
        omega
      have hmul : 2 ^ bits * mldsaPackChunks rest bits + 2 ^ bits ≤
          2 ^ bits * (2 ^ bits) ^ rest.length := by
        have := Nat.mul_le_mul_left (2 ^ bits) ih'
        omega
      have hp : (2 ^ bits) ^ (v :: rest).length =
          2 ^ bits * (2 ^ bits) ^ rest.length := by
        rw [List.length_cons, Nat.pow_succ]
        rw [Nat.mul_comm]
      rw [hp]
      omega

theorem mldsaPackChunks_tail_div (x B D R : Nat)
    (hx : x < B) (hB : 0 < B) (hD : 0 < D) :
    (x + B * R) / (B * D) = R / D := by
  have hR := Nat.div_add_mod R D
  have hmodlt := Nat.mod_lt R hD
  have hR' : R = D * (R / D) + R % D := by omega
  have hBD : 0 < B * D := Nat.mul_pos hB hD
  have hsplit : x + B * R = (x + B * (R % D)) + (B * D) * (R / D) := by
    have hstep1 : x + B * R = x + B * (D * (R / D) + R % D) :=
      congrArg (fun z => x + B * z) hR'
    calc x + B * R = x + B * (D * (R / D) + R % D) := hstep1
      _ = x + (B * (D * (R / D)) + B * (R % D)) := by rw [Nat.mul_add]
      _ = x + ((B * D) * (R / D) + B * (R % D)) := by rw [Nat.mul_assoc]
      _ = (x + B * (R % D)) + (B * D) * (R / D) := by omega
  rw [hsplit, Nat.add_mul_div_left _ _ hBD]
  have hsmall : x + B * (R % D) < B * D := by
    have h1 : B * (R % D) + B ≤ B * D := by
      have hle : R % D + 1 ≤ D := by omega
      have := Nat.mul_le_mul_left B hle
      rw [Nat.mul_add, Nat.mul_one] at this
      exact this
    omega
  rw [Nat.div_eq_of_lt hsmall, Nat.zero_add]

theorem mldsaPackChunks_extract (vals : List Nat) (bits i : Nat)
    (hi : i < vals.length) :
    (mldsaPackChunks vals bits / 2 ^ (i * bits)) % 2 ^ bits = vals[i] % 2 ^ bits := by
  induction vals generalizing i with
  | nil => simp at hi
  | cons v rest ih =>
      cases i with
      | zero =>
          simp only [List.getElem_cons_zero, Nat.zero_mul, Nat.pow_zero, Nat.div_one]
          exact mldsaPackChunks_head_mod v rest bits
      | succ k =>
          have hk : k < rest.length := by
            simp at hi
            omega
          have hstep : (k + 1) * bits = k * bits + bits := by
            rw [Nat.add_mul, Nat.one_mul]
          rw [hstep]
          have hpowadd : 2 ^ (k * bits + bits) = 2 ^ (k * bits) * 2 ^ bits := by
            rw [Nat.pow_add]
          rw [hpowadd]
          have hB : 0 < 2 ^ bits := Nat.two_pow_pos bits
          have hD : 0 < 2 ^ (k * bits) := Nat.two_pow_pos (k * bits)
          unfold mldsaPackChunks
          -- reorder divisor to B * D
          rw [Nat.mul_comm (2 ^ (k * bits)) (2 ^ bits)]
          have hmodlt : v % 2 ^ bits < 2 ^ bits := Nat.mod_lt _ hB
          have hdiv := mldsaPackChunks_tail_div (v % 2 ^ bits) (2 ^ bits)
            (2 ^ (k * bits)) (mldsaPackChunks rest bits) hmodlt hB hD
          rw [hdiv]
          have hrec := ih k hk
          have hpowcomm : 2 ^ (k * bits) = 2 ^ (k * bits) := rfl
          exact hrec

def mldsaNatBytes (n : Nat) : Nat → List Nat
  | 0 => []
  | c + 1 => (n % 256) :: mldsaNatBytes (n / 256) c

def mldsaBytesNat : List Nat → Nat
  | [] => 0
  | b :: bs => b + 256 * mldsaBytesNat bs

theorem mldsaNatBytes_length (n count : Nat) :
    (mldsaNatBytes n count).length = count := by
  induction count generalizing n with
  | zero => rfl
  | succ c ih =>
      rw [mldsaNatBytes.eq_def]
      simp [ih]

theorem mldsaBytesNat_natBytes (n count : Nat) :
    mldsaBytesNat (mldsaNatBytes n count) = n % 256 ^ count := by
  induction count generalizing n with
  | zero =>
      rw [mldsaNatBytes.eq_def]
      simp only [mldsaBytesNat, Nat.pow_zero]
      exact (Nat.mod_one n).symm
  | succ c ih =>
      rw [mldsaNatBytes.eq_def]
      simp only [mldsaBytesNat]
      rw [ih (n / 256)]
      have hdm := Nat.div_add_mod n 256
      have hMpos : 0 < 256 ^ c := Nat.pow_pos (by decide : 0 < 256)
      have hq := Nat.div_add_mod (n / 256) (256 ^ c)
      have hq' : n / 256 = 256 ^ c * (n / 256 / 256 ^ c) + n / 256 % 256 ^ c := by
        omega
      have hrlt : n % 256 < 256 := Nat.mod_lt n (by decide)
      have hmodlt : n / 256 % 256 ^ c < 256 ^ c := Nat.mod_lt _ hMpos
      have hA : n % 256 + 256 * (n / 256 % 256 ^ c) < 256 * 256 ^ c := by
        have hle : n / 256 % 256 ^ c + 1 ≤ 256 ^ c := by omega
        have hmul := Nat.mul_le_mul_left 256 hle
        rw [Nat.mul_add, Nat.mul_one] at hmul
        omega
      have hn : n = (n % 256 + 256 * (n / 256 % 256 ^ c)) +
          (256 * 256 ^ c) * (n / 256 / 256 ^ c) := by
        have h1 : n = 256 * (n / 256) + n % 256 := by omega
        rw [hq'] at h1
        rw [Nat.mul_add] at h1
        rw [← Nat.mul_assoc] at h1
        omega
      have hpow : 256 ^ (c + 1) = 256 * 256 ^ c := by
        rw [Nat.pow_succ, Nat.mul_comm]
      have hnmod : n % 256 ^ (c + 1) =
          n % 256 + 256 * (n / 256 % 256 ^ c) := by
        rw [hpow]
        have hEq := congrArg (fun z => z % (256 * 256 ^ c)) hn
        rw [hEq, Nat.add_mul_mod_self_left]
        exact Nat.mod_eq_of_lt hA
      exact hnmod.symm

theorem mldsaNatBits_le_ceil8 (x : Nat) : x ≤ 8 * ((x + 7) / 8) := by
  have h := Nat.div_add_mod (x + 7) 8
  have hmod := Nat.mod_lt (x + 7) (show 0 < 8 by decide)
  omega

theorem mldsaPackChunks_lt_256pow (vals : List Nat) (bits : Nat) :
    mldsaPackChunks vals bits < 256 ^ ((vals.length * bits + 7) / 8) := by
  have h1 := mldsaPackChunks_lt vals bits
  have hpow1 : (2 ^ bits) ^ vals.length = 2 ^ (vals.length * bits) := by
    rw [Nat.mul_comm vals.length bits]
    exact (Nat.pow_mul 2 bits vals.length).symm
  have h2 : mldsaPackChunks vals bits < 2 ^ (vals.length * bits) := by
    rw [← hpow1]
    exact h1
  have hleExp := mldsaNatBits_le_ceil8 (vals.length * bits)
  have hlePow : 2 ^ (vals.length * bits) ≤ 2 ^ (8 * ((vals.length * bits + 7) / 8)) :=
    Nat.pow_le_pow_right (by decide : 0 < 2) hleExp
  have h256 : 256 ^ ((vals.length * bits + 7) / 8) =
      2 ^ (8 * ((vals.length * bits + 7) / 8)) := by
    rw [show (256 : Nat) = 2 ^ 8 by decide]
    exact (Nat.pow_mul 2 8 ((vals.length * bits + 7) / 8)).symm
  rw [h256]
  omega

def mldsaPackValues (vals : List Nat) (bits : Nat) : List Nat :=
  mldsaNatBytes (mldsaPackChunks vals bits) ((vals.length * bits + 7) / 8)

theorem mldsaPackValues_length (vals : List Nat) (bits : Nat) :
    (mldsaPackValues vals bits).length = (vals.length * bits + 7) / 8 := by
  unfold mldsaPackValues
  exact mldsaNatBytes_length _ _

theorem mldsaPackValues_length_256 (vals : List Nat) (bits : Nat)
    (hlen : vals.length = 256) :
    (mldsaPackValues vals bits).length = 32 * bits := by
  rw [mldsaPackValues_length, hlen]
  have h : (256 * bits + 7) / 8 = 32 * bits := by
    have hdm := Nat.div_add_mod (256 * bits + 7) 8
    have hmod := Nat.mod_lt (256 * bits + 7) (show 0 < 8 by decide)
    -- 256*bits = 8*(32*bits)
    have hmul : 256 * bits = 8 * (32 * bits) := by omega
    omega
  exact h

theorem mldsaBytesNat_packValues (vals : List Nat) (bits : Nat) :
    mldsaBytesNat (mldsaPackValues vals bits) = mldsaPackChunks vals bits := by
  unfold mldsaPackValues
  rw [mldsaBytesNat_natBytes]
  exact Nat.mod_eq_of_lt (mldsaPackChunks_lt_256pow vals bits)

def mldsaUnpackValues (data : List Nat) (offset count bits : Nat) : List Nat :=
  let natVal := mldsaBytesNat (data.drop offset)
  (List.range count).map (fun i => (natVal >>> (i * bits)) &&& mldsaMask bits)

theorem mldsaUnpackValues_length (data : List Nat) (offset count bits : Nat) :
    (mldsaUnpackValues data offset count bits).length = count := by
  unfold mldsaUnpackValues
  rw [List.length_map, List.length_range]

theorem mldsaUnpackValues_getD (data : List Nat) (offset count bits i : Nat)
    (hi : i < count) :
    (mldsaUnpackValues data offset count bits).getD i 0 =
      ((mldsaBytesNat (data.drop offset) >>> (i * bits)) &&& mldsaMask bits) := by
  unfold mldsaUnpackValues
  dsimp only
  rw [List.getD_eq_getElem?_getD]
  have hlen : ((List.range count).map
      (fun i => (mldsaBytesNat (data.drop offset) >>> (i * bits)) &&& mldsaMask bits)).length = count := by
    rw [List.length_map, List.length_range]
  rw [List.getElem?_eq_getElem (by omega)]
  simp [List.getElem_map, List.getElem_range, hi]

theorem mldsaUnpackValues_packValues_getD (vals : List Nat) (bits i : Nat)
    (hi : i < vals.length) :
    (mldsaUnpackValues (mldsaPackValues vals bits) 0 vals.length bits).getD i 0 =
      vals[i] % 2 ^ bits := by
  rw [mldsaUnpackValues_getD _ _ _ _ _ hi]
  rw [List.drop_zero, mldsaBytesNat_packValues]
  rw [Nat.shiftRight_eq_div_pow]
  have hmask : mldsaMask bits = 2 ^ bits - 1 := rfl
  rw [hmask, Nat.and_two_pow_sub_one_eq_mod]
  exact mldsaPackChunks_extract vals bits i hi

theorem mldsaUnpackValues_packValues (vals : List Nat) (bits : Nat) :
    mldsaUnpackValues (mldsaPackValues vals bits) 0 vals.length bits =
      vals.map (fun v => v % 2 ^ bits) := by
  apply List.ext_getElem
  · rw [mldsaUnpackValues_length, List.length_map]
  · intro i hi1 hi2
    have hiV : i < vals.length := by
      rw [mldsaUnpackValues_length] at hi1
      exact hi1
    have h1 := mldsaUnpackValues_packValues_getD vals bits i hiV
    rw [List.getD_eq_getElem?_getD] at h1
    rw [List.getElem?_eq_getElem hi1] at h1
    simp only [Option.getD_some] at h1
    rw [h1]
    rw [List.getElem_map]

/-! ### Centered polynomial packing (z coefficients) -/

def mldsaPackCenteredValue (x gamma1Bits : Nat) : Nat :=
  if mldsaHalf < x then 2 ^ gamma1Bits + mldsaQ - x else 2 ^ gamma1Bits - x

def mldsaUnpackCenteredValue (w b : Nat) : Nat :=
  if w ≤ b then b - w else mldsaQ + b - w

def mldsaPackCenteredPoly (poly : List Nat) (gamma1Bits : Nat) : List Nat :=
  mldsaPackValues
    ((List.range 256).map (fun i => mldsaPackCenteredValue (poly.getD i 0) gamma1Bits))
    (gamma1Bits + 1)

def mldsaUnpackCenteredPoly (data : List Nat) (offset gamma1Bits : Nat) : List Nat :=
  let b := 2 ^ gamma1Bits
  (mldsaUnpackValues data offset 256 (gamma1Bits + 1)).map
    (fun w => mldsaUnpackCenteredValue w b)

theorem mldsaPackCenteredPoly_length (poly : List Nat) (gamma1Bits : Nat) :
    (mldsaPackCenteredPoly poly gamma1Bits).length = 32 * (gamma1Bits + 1) := by
  unfold mldsaPackCenteredPoly
  apply mldsaPackValues_length_256
  rw [List.length_map, List.length_range]

theorem mldsaUnpackCenteredPoly_length (data : List Nat) (offset gamma1Bits : Nat) :
    (mldsaUnpackCenteredPoly data offset gamma1Bits).length = 256 := by
  unfold mldsaUnpackCenteredPoly
  dsimp only
  rw [List.length_map, mldsaUnpackValues_length]

theorem mldsaUnpackCenteredValue_lt_q {w g : Nat}
    (hw : w < 2 ^ (g + 1)) (hg : g = 17 ∨ g = 19) :
    mldsaUnpackCenteredValue w (2 ^ g) < mldsaQ := by
  unfold mldsaUnpackCenteredValue
  rcases hg with rfl | rfl
  · have hp : 2 ^ (17 + 1) = 262144 := by decide
    have hb : 2 ^ 17 = 131072 := by decide
    have hq : mldsaQ = 8380417 := rfl
    rw [hb, hq]
    rw [hp] at hw
    split <;> omega
  · have hp : 2 ^ (19 + 1) = 1048576 := by decide
    have hb : 2 ^ 19 = 524288 := by decide
    have hq : mldsaQ = 8380417 := rfl
    rw [hb, hq]
    rw [hp] at hw
    split <;> omega

theorem mldsaUnpackCenteredPoly_getD (data : List Nat) (offset g i : Nat)
    (hi : i < 256) :
    (mldsaUnpackCenteredPoly data offset g).getD i 0 =
      mldsaUnpackCenteredValue
        ((mldsaUnpackValues data offset 256 (g + 1)).getD i 0) (2 ^ g) := by
  unfold mldsaUnpackCenteredPoly
  dsimp only
  have hlen1 : (mldsaUnpackValues data offset 256 (g + 1)).length = 256 :=
    mldsaUnpackValues_length data offset 256 (g + 1)
  have hlen2 : ((mldsaUnpackValues data offset 256 (g + 1)).map
      (fun w => mldsaUnpackCenteredValue w (2 ^ g))).length = 256 := by
    rw [List.length_map, hlen1]
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem (by omega)]
  rw [List.getElem_map]
  simp only [Option.getD_some]
  have hg1 : (mldsaUnpackValues data offset 256 (g + 1))[i] =
      (mldsaUnpackValues data offset 256 (g + 1)).getD i 0 := by
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem (by omega)]
    rfl
  exact congrArg (fun w => mldsaUnpackCenteredValue w (2 ^ g)) hg1

theorem mldsaUnpackCenteredPoly_all_lt_q (data : List Nat) (offset g : Nat)
    (hg : g = 17 ∨ g = 19) :
    ∀ x ∈ mldsaUnpackCenteredPoly data offset g, x < mldsaQ := by
  intro x hx
  unfold mldsaUnpackCenteredPoly at hx
  dsimp only at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨w, hwmem, rfl⟩
  unfold mldsaUnpackValues at hwmem
  dsimp only at hwmem
  rw [List.mem_map] at hwmem
  rcases hwmem with ⟨i, hi, rfl⟩
  rw [List.mem_range] at hi
  have hltmask : ((mldsaBytesNat (data.drop offset) >>> (i * (g + 1))) &&& mldsaMask (g + 1)) <
      2 ^ (g + 1) := by
    rw [mldsaMask, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (Nat.two_pow_pos (g + 1))
  exact mldsaUnpackCenteredValue_lt_q hltmask hg

theorem mldsaCenterInt_eq_self_of_nonneg {x : Nat} (hx : x < mldsaQ)
    (h : 0 ≤ mldsaCenterInt x) : mldsaCenterInt x = (x : Int) := by
  unfold mldsaCenterInt at h ⊢
  by_cases hw : mldsaHalf < x
  · simp [hw] at h
    omega
  · simp [hw]

theorem mldsaPackCenteredValue_lt_pow {x g : Nat} (hx : x < mldsaQ)
    (hlo : -((2 ^ g - 1 : Nat) : Int) ≤ mldsaCenterInt x)
    (hhi : mldsaCenterInt x ≤ ((2 ^ g - 1 : Nat) : Int)) :
    mldsaPackCenteredValue x g < 2 ^ (g + 1) := by
  unfold mldsaPackCenteredValue
  have hbpos : 0 < 2 ^ g := Nat.two_pow_pos g
  have hpow : 2 ^ (g + 1) = 2 ^ g * 2 := by rw [Nat.pow_succ]
  by_cases hw : mldsaHalf < x
  · have hc : mldsaCenterInt x = (x : Int) - (mldsaQ : Int) := by
      unfold mldsaCenterInt; simp [hw]
    rw [hc] at hlo
    have hxq : x ≤ mldsaQ := by omega
    have hqx : mldsaQ - x ≤ 2 ^ g - 1 := by omega
    rw [if_pos hw, hpow]
    omega
  · have hc : mldsaCenterInt x = (x : Int) := by
      unfold mldsaCenterInt; simp [hw]
    rw [hc] at hhi
    have hxb : x ≤ 2 ^ g - 1 := by omega
    rw [if_neg hw, hpow]
    omega

theorem mldsaPackCenteredValue_roundtrip {x g : Nat}
    (hx : x < mldsaQ)
    (hlo : -((2 ^ g - 1 : Nat) : Int) ≤ mldsaCenterInt x)
    (hhi : mldsaCenterInt x ≤ ((2 ^ g - 1 : Nat) : Int)) :
    mldsaUnpackCenteredValue (mldsaPackCenteredValue x g) (2 ^ g) = x := by
  unfold mldsaPackCenteredValue mldsaUnpackCenteredValue
  have hbpos : 0 < 2 ^ g := Nat.two_pow_pos g
  by_cases hw : mldsaHalf < x
  · have hc : mldsaCenterInt x = (x : Int) - (mldsaQ : Int) := by
      unfold mldsaCenterInt; simp [hw]
    rw [hc] at hlo
    have hxq : x ≤ mldsaQ := by omega
    have hqx : mldsaQ - x ≤ 2 ^ g - 1 := by omega
    have hnot : ¬ (2 ^ g + mldsaQ - x ≤ 2 ^ g) := by omega
    rw [if_pos hw, if_neg hnot]
    omega
  · have hc : mldsaCenterInt x = (x : Int) := by
      unfold mldsaCenterInt; simp [hw]
    rw [hc] at hhi
    have hxb : x ≤ 2 ^ g - 1 := by omega
    have hle : 2 ^ g - x ≤ 2 ^ g := by omega
    rw [if_neg hw, if_pos hle]
    omega

theorem mldsaUnpackValues_packValues_getD_256 (vals : List Nat) (bits i : Nat)
    (hlen : vals.length = 256) (hi : i < 256) :
    (mldsaUnpackValues (mldsaPackValues vals bits) 0 256 bits).getD i 0 =
      vals[i] % 2 ^ bits := by
  have hiv : i < vals.length := by omega
  have h := mldsaUnpackValues_packValues_getD vals bits i hiv
  rw [hlen] at h
  exact h

theorem mldsaPackCenteredPoly_roundtrip (poly : List Nat) (g : Nat)
    (hlen : poly.length = 256)
    (hg : g = 17 ∨ g = 19)
    (hx : ∀ i < 256, poly.getD i 0 < mldsaQ)
    (hlo : ∀ i < 256, -((2 ^ g - 1 : Nat) : Int) ≤ mldsaCenterInt (poly.getD i 0))
    (hhi : ∀ i < 256, mldsaCenterInt (poly.getD i 0) ≤ ((2 ^ g - 1 : Nat) : Int)) :
    mldsaUnpackCenteredPoly (mldsaPackCenteredPoly poly g) 0 g = poly := by
  let wList := (List.range 256).map (fun i => mldsaPackCenteredValue (poly.getD i 0) g)
  have hwlen : wList.length = 256 := by
    dsimp [wList]
    rw [List.length_map, List.length_range]
  have hwlt : ∀ i < 256, mldsaPackCenteredValue (poly.getD i 0) g < 2 ^ (g + 1) := by
    intro i hi
    exact mldsaPackCenteredValue_lt_pow (hx i hi) (hlo i hi) (hhi i hi)
  have hpack_eq : mldsaPackCenteredPoly poly g = mldsaPackValues wList (g + 1) := rfl
  rw [hpack_eq]
  apply List.ext_getElem
  · rw [mldsaUnpackCenteredPoly_length, hlen]
  · intro i hi1 hi2
    have hi : i < 256 := by omega
    have hiPoly : i < poly.length := by omega
    have hgetL : (mldsaUnpackCenteredPoly (mldsaPackValues wList (g + 1)) 0 g)[i] =
        (mldsaUnpackCenteredPoly (mldsaPackValues wList (g + 1)) 0 g).getD i 0 := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem (by
        rw [mldsaUnpackCenteredPoly_length]; exact hi)]
      rfl
    have h2 : (mldsaUnpackCenteredPoly (mldsaPackValues wList (g + 1)) 0 g).getD i 0 =
        poly.getD i 0 := by
      rw [mldsaUnpackCenteredPoly_getD _ 0 g i hi]
      rw [mldsaUnpackValues_packValues_getD_256 wList (g + 1) i hwlen hi]
      have hwElem : wList[i] = mldsaPackCenteredValue (poly.getD i 0) g := by
        dsimp [wList]
        simp [List.getElem_range, hi]
      calc
        mldsaUnpackCenteredValue (wList[i] % 2 ^ (g + 1)) (2 ^ g)
            = mldsaUnpackCenteredValue
                (mldsaPackCenteredValue (poly.getD i 0) g % 2 ^ (g + 1)) (2 ^ g) :=
              congrArg (fun v => mldsaUnpackCenteredValue (v % 2 ^ (g + 1)) (2 ^ g)) hwElem
        _ = mldsaUnpackCenteredValue (mldsaPackCenteredValue (poly.getD i 0) g) (2 ^ g) := by
              rw [Nat.mod_eq_of_lt (hwlt i hi)]
        _ = poly.getD i 0 :=
              mldsaPackCenteredValue_roundtrip (hx i hi) (hlo i hi) (hhi i hi)
    have h3 : poly.getD i 0 = poly[i] := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hiPoly]
      rfl
    exact hgetL.trans (h2.trans h3)

/-! ### ML-DSA hint row helpers and encode/decode -/

def mldsaRowPositionsGo (row : List Nat) : Nat → List Nat
  | 0 => []
  | c + 1 =>
      if row.getD c 0 ≠ 0 then mldsaRowPositionsGo row c ++ [c]
      else mldsaRowPositionsGo row c

def mldsaRowPositions (row : List Nat) : List Nat :=
  mldsaRowPositionsGo row 256

theorem mldsaRowPositionsGo_lt (row : List Nat) :
    ∀ c x, x ∈ mldsaRowPositionsGo row c → x < c := by
  intro c
  induction c with
  | zero =>
      intro x hx
      simp [mldsaRowPositionsGo] at hx
  | succ c ih =>
      intro x hx
      rw [mldsaRowPositionsGo.eq_2] at hx
      by_cases h : row.getD c 0 ≠ 0
      · rw [if_pos h] at hx
        rw [List.mem_append] at hx
        rcases hx with hx | hx
        · have := ih x hx
          omega
        · simp at hx
          omega
      · rw [if_neg h] at hx
        have := ih x hx
        omega

theorem mldsaRowPositionsGo_mem (row : List Nat) :
    ∀ c x, x ∈ mldsaRowPositionsGo row c ↔ x < c ∧ row.getD x 0 ≠ 0 := by
  intro c
  induction c with
  | zero =>
      intro x
      simp [mldsaRowPositionsGo]
  | succ c ih =>
      intro x
      rw [mldsaRowPositionsGo.eq_2]
      by_cases h : row.getD c 0 ≠ 0
      · rw [if_pos h]
        rw [List.mem_append]
        constructor
        · intro hx
          rcases hx with hx | hx
          · have := (ih x).mp hx
            omega
          · simp at hx
            subst hx
            exact ⟨by omega, h⟩
        · intro hx
          by_cases hxc : x = c
          · subst hxc
            exact Or.inr (by simp)
          · left
            exact (ih x).mpr ⟨by omega, hx.2⟩
      · rw [if_neg h]
        constructor
        · intro hx
          have := (ih x).mp hx
          omega
        · intro hx
          apply (ih x).mpr
          constructor
          · by_cases hxc : x = c
            · subst hxc; exact absurd hx.2 h
            · omega
          · exact hx.2

theorem mldsaRowPositions_mem_iff (row : List Nat) (x : Nat) :
    x ∈ mldsaRowPositions row ↔ x < 256 ∧ row.getD x 0 ≠ 0 := by
  unfold mldsaRowPositions
  exact mldsaRowPositionsGo_mem row 256 x

def mldsaStrictIncB : List Nat → Bool
  | [] => true
  | [_] => true
  | a :: b :: rest => decide (a < b) && mldsaStrictIncB (b :: rest)

theorem mldsaStrictIncB_append_single {l : List Nat} {c : Nat}
    (h : mldsaStrictIncB l = true) (hb : ∀ x ∈ l, x < c) :
    mldsaStrictIncB (l ++ [c]) = true := by
  induction l with
  | nil =>
      rfl
  | cons a rest ih =>
      cases rest with
      | nil =>
          have hac : a < c := hb a (by simp)
          show decide (a < c) && mldsaStrictIncB [c] = true
          rw [decide_eq_true hac]
          rfl
      | cons b rest2 =>
          have hle : decide (a < b) = true ∧ mldsaStrictIncB (b :: rest2) = true := by
            simpa [mldsaStrictIncB] using h
          have hrest : mldsaStrictIncB ((b :: rest2) ++ [c]) = true :=
            ih hle.2 (fun x hx => hb x (by simp [hx]))
          show decide (a < b) && mldsaStrictIncB ((b :: rest2) ++ [c]) = true
          rw [hle.1]
          exact hrest

theorem mldsaRowPositionsGo_strict (row : List Nat) :
    ∀ c, mldsaStrictIncB (mldsaRowPositionsGo row c) = true := by
  intro c
  induction c with
  | zero => rfl
  | succ c ih =>
      rw [mldsaRowPositionsGo.eq_2]
      by_cases h : row.getD c 0 ≠ 0
      · rw [if_pos h]
        apply mldsaStrictIncB_append_single ih
        intro x hx
        have := mldsaRowPositionsGo_lt row c x hx
        omega
      · rw [if_neg h]
        exact ih

theorem mldsaRowPositions_strict (row : List Nat) :
    mldsaStrictIncB (mldsaRowPositions row) = true :=
  mldsaRowPositionsGo_strict row 256

theorem mldsaRowPositions_all_lt (row : List Nat) :
    listAllLt (mldsaRowPositions row) 256 = true := by
  rw [listAllLt_iff]
  intro x hx
  exact (mldsaRowPositions_mem_iff row x).mp hx |>.1

def mldsaHintRowFromSegment (seg : List Nat) : Option (List Nat) :=
  if mldsaStrictIncB seg = true ∧ listAllLt seg 256 = true then
    some ((List.range 256).map (fun c => if c ∈ seg then 1 else 0))
  else none

theorem mldsaHintRowFromSegment_rowPositions {row : List Nat}
    (hlen : row.length = 256)
    (h01 : ∀ i < 256, row.getD i 0 = 0 ∨ row.getD i 0 = 1) :
    mldsaHintRowFromSegment (mldsaRowPositions row) = some row := by
  have hcond : (mldsaStrictIncB (mldsaRowPositions row) = true ∧
      listAllLt (mldsaRowPositions row) 256 = true) :=
    ⟨mldsaRowPositions_strict row, mldsaRowPositions_all_lt row⟩
  unfold mldsaHintRowFromSegment
  rw [if_pos hcond]
  congr 1
  apply List.ext_getElem
  · simp [hlen]
  · intro i hi1 hi2
    have hi : i < 256 := by
      rw [hlen] at hi2
      exact hi2
    rw [List.getElem_map, List.getElem_range]
    have hmem := (mldsaRowPositions_mem_iff row i)
    have hget : row[i] = row.getD i 0 := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hi2]
      rfl
    rw [hget]
    rcases h01 i hi with h0 | h1
    · have hnotmem : ¬ i ∈ mldsaRowPositions row := by
        intro hm
        have h1' := (hmem.mp hm).2
        rw [h0] at h1'
        exact h1' rfl
      rw [if_neg hnotmem, h0]
    · have hmem' : i ∈ mldsaRowPositions row := by
        apply hmem.mpr
        exact ⟨hi, by rw [h1]; decide⟩
      rw [if_pos hmem', h1]


def mldsaSlice (data : List Nat) (start len : Nat) : List Nat :=
  (data.drop start).take len

def mldsaAllZero (bs : List Nat) : Bool :=
  bs.all (fun b => decide (b = 0))

theorem mldsaAllZero_iff (bs : List Nat) :
    mldsaAllZero bs = true ↔ ∀ b ∈ bs, b = 0 := by
  unfold mldsaAllZero
  rw [List.all_eq_true]
  constructor
  · intro h b hb
    exact of_decide_eq_true (h b hb)
  · intro h b hb
    exact decide_eq_true (h b hb)

def mldsaCumulativeFrom (start : Nat) : List Nat → List Nat
  | [] => []
  | x :: rest => (start + x) :: mldsaCumulativeFrom (start + x) rest

theorem mldsaCumulativeFrom_length (start : Nat) (xs : List Nat) :
    (mldsaCumulativeFrom start xs).length = xs.length := by
  induction xs generalizing start with
  | nil => rfl
  | cons x rest ih =>
      simp [mldsaCumulativeFrom, ih]

def mldsaHintRowsPositions (h : List (List Nat)) (k : Nat) : List (List Nat) :=
  (List.range k).map (fun r => mldsaRowPositions (h.getD r []))

theorem mldsaHintRowsPositions_length (h : List (List Nat)) (k : Nat) :
    (mldsaHintRowsPositions h k).length = k := by
  unfold mldsaHintRowsPositions
  rw [List.length_map, List.length_range]

def mldsaHintIndices (h : List (List Nat)) (k : Nat) : List Nat :=
  (mldsaHintRowsPositions h k).flatten

def mldsaHintZeros (h : List (List Nat)) (k omega : Nat) : List Nat :=
  List.replicate (omega - (mldsaHintIndices h k).length) 0

def mldsaHintEnds (h : List (List Nat)) (k : Nat) : List Nat :=
  mldsaCumulativeFrom 0 ((mldsaHintRowsPositions h k).map List.length)

def mldsaHintEncode (h : List (List Nat)) (k omega : Nat) : List Nat :=
  mldsaHintIndices h k ++ mldsaHintZeros h k omega ++ mldsaHintEnds h k

theorem mldsaHintEnds_length (h : List (List Nat)) (k : Nat) :
    (mldsaHintEnds h k).length = k := by
  unfold mldsaHintEnds
  rw [mldsaCumulativeFrom_length, List.length_map, mldsaHintRowsPositions_length]

theorem mldsaHintZeros_length (h : List (List Nat)) (k omega : Nat) :
    (mldsaHintZeros h k omega).length = omega - (mldsaHintIndices h k).length := by
  unfold mldsaHintZeros
  rw [List.length_replicate]

theorem mldsaHintIndices_length (h : List (List Nat)) (k : Nat) :
    (mldsaHintIndices h k).length =
      ((mldsaHintRowsPositions h k).map List.length).sum := by
  unfold mldsaHintIndices
  exact List.length_flatten

def mldsaHintDecodeRows (data : List Nat) (offset omega : Nat) :
    Nat → List Nat → Option (List (List Nat) × Nat)
  | idx, [] => some ([], idx)
  | idx, limit :: rest =>
      if limit < idx ∨ omega < limit then none
      else
        let seg := mldsaSlice data (offset + idx) (limit - idx)
        match mldsaHintRowFromSegment seg with
        | none => none
        | some row =>
            match mldsaHintDecodeRows data offset omega limit rest with
            | none => none
            | some res => some (row :: res.1, res.2)

def mldsaHintDecode (data : List Nat) (offset k omega : Nat) : Option (List (List Nat)) :=
  if offset + omega + k ≠ data.length then none
  else
    let limits := mldsaSlice data (offset + omega) k
    match mldsaHintDecodeRows data offset omega 0 limits with
    | none => none
    | some res =>
        if res.2 ≤ omega ∧
            mldsaAllZero (mldsaSlice data (offset + res.2) (omega - res.2)) = true then
          some res.1
        else none

theorem mldsaHintEncode_length (h : List (List Nat)) (k omega : Nat)
    (hle : (mldsaHintIndices h k).length ≤ omega) :
    (mldsaHintEncode h k omega).length = omega + k := by
  unfold mldsaHintEncode
  rw [List.length_append, List.length_append, mldsaHintZeros_length,
    mldsaHintEnds_length]
  omega

theorem mldsaHintEncode_length_bad (h : List (List Nat)) (k omega : Nat)
    (hgt : omega < (mldsaHintIndices h k).length) :
    ((mldsaHintEncode h k omega).length ≠ omega + k) := by
  unfold mldsaHintEncode
  rw [List.length_append, List.length_append, mldsaHintZeros_length,
    mldsaHintEnds_length]
  have hzero : omega - (mldsaHintIndices h k).length = 0 := by omega
  rw [hzero]
  intro heq
  omega


theorem mldsaHintDecodeRows_flat (rows : List (List Nat)) (data tail : List Nat)
    (offset idx omega : Nat)
    (hrowLen : ∀ r ∈ rows, r.length = 256)
    (hrow01 : ∀ r ∈ rows, ∀ i < 256, r.getD i 0 = 0 ∨ r.getD i 0 = 1)
    (hdrop : data.drop (offset + idx) =
        (rows.map mldsaRowPositions).flatten ++ tail)
    (homega : ∀ l ∈ mldsaCumulativeFrom idx
        ((rows.map mldsaRowPositions).map List.length), l ≤ omega) :
    mldsaHintDecodeRows data offset omega idx
        (mldsaCumulativeFrom idx ((rows.map mldsaRowPositions).map List.length)) =
      some (rows, idx + (rows.map mldsaRowPositions).flatten.length) := by
  induction rows generalizing idx tail with
  | nil =>
      simp [mldsaHintDecodeRows, mldsaCumulativeFrom]
  | cons row rest ih =>
      have hrowLenRow : row.length = 256 := hrowLen row (by simp)
      have hrow01Row : ∀ i < 256, row.getD i 0 = 0 ∨ row.getD i 0 = 1 :=
        hrow01 row (by simp)
      have hrowLenRest : ∀ r ∈ rest, r.length = 256 :=
        fun r hr => hrowLen r (by simp [hr])
      have hrow01Rest : ∀ r ∈ rest, ∀ i < 256, r.getD i 0 = 0 ∨ r.getD i 0 = 1 :=
        fun r hr => hrow01 r (by simp [hr])
      have hposCons : (row :: rest).map mldsaRowPositions =
          mldsaRowPositions row :: rest.map mldsaRowPositions := rfl
      have hflatCons : ((row :: rest).map mldsaRowPositions).flatten =
          mldsaRowPositions row ++ (rest.map mldsaRowPositions).flatten := by
        rw [hposCons, List.flatten_cons]
      have hdrop' : data.drop (offset + idx) =
          mldsaRowPositions row ++ ((rest.map mldsaRowPositions).flatten ++ tail) := by
        rw [hdrop, hflatCons, List.append_assoc]
      have hdropRest : data.drop (offset + (idx + (mldsaRowPositions row).length)) =
          (rest.map mldsaRowPositions).flatten ++ tail := by
        have hsplit : offset + (idx + (mldsaRowPositions row).length) =
            (offset + idx) + (mldsaRowPositions row).length := by omega
        rw [hsplit, ← List.drop_drop, hdrop', List.drop_left]
      have hlimitsHead : mldsaCumulativeFrom idx
          (((row :: rest).map mldsaRowPositions).map List.length) =
          (idx + (mldsaRowPositions row).length) ::
          mldsaCumulativeFrom (idx + (mldsaRowPositions row).length)
            ((rest.map mldsaRowPositions).map List.length) := by
        rw [hposCons]
        rfl
      have homegaRest : ∀ l ∈ mldsaCumulativeFrom
          (idx + (mldsaRowPositions row).length)
          ((rest.map mldsaRowPositions).map List.length), l ≤ omega := by
        intro l hl
        apply homega l
        rw [hlimitsHead]
        exact List.mem_cons_of_mem _ hl
      have hfirstLe : idx + (mldsaRowPositions row).length ≤ omega := by
        apply homega
        rw [hlimitsHead]
        simp
      have hcond : ¬ (idx + (mldsaRowPositions row).length < idx ∨
          omega < idx + (mldsaRowPositions row).length) := by omega
      rw [hlimitsHead]
      rw [mldsaHintDecodeRows.eq_2]
      rw [if_neg hcond]
      have hseg : mldsaSlice data (offset + idx) ((idx + (mldsaRowPositions row).length) - idx) =
          mldsaRowPositions row := by
        unfold mldsaSlice
        have hsub : (idx + (mldsaRowPositions row).length) - idx =
            (mldsaRowPositions row).length := by omega
        rw [hsub, hdrop', List.take_left]
      rw [hseg]
      dsimp only
      rw [mldsaHintRowFromSegment_rowPositions hrowLenRow hrow01Row]
      have hrec := ih tail (idx + (mldsaRowPositions row).length)
        hrowLenRest hrow01Rest hdropRest homegaRest
      rw [hrec]
      simp only [List.map_cons, List.flatten_cons, List.length_append, Nat.add_assoc]


theorem mldsaHintRowsPositions_eq_map (h : List (List Nat)) (k : Nat)
    (hlen : h.length = k) :
    mldsaHintRowsPositions h k = h.map mldsaRowPositions := by
  unfold mldsaHintRowsPositions
  apply List.ext_getElem
  · rw [List.length_map, List.length_range, List.length_map, hlen]
  · intro i hi1 hi2
    have hi : i < k := by
      rw [List.length_map, List.length_range] at hi1
      exact hi1
    have hiH : i < h.length := by omega
    have hleft : ((List.range k).map (fun r => mldsaRowPositions (h.getD r [])))[i] =
        mldsaRowPositions (h.getD i []) := by
      simp [List.getElem_range, hi]
    rw [hleft, List.getElem_map]
    congr 1
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hiH]
    rfl

theorem mldsaCumulativeFrom_le_sum (start : Nat) (xs : List Nat) :
    ∀ l ∈ mldsaCumulativeFrom start xs, l ≤ start + xs.sum := by
  induction xs generalizing start with
  | nil =>
      intro l hl
      simp [mldsaCumulativeFrom] at hl
  | cons x rest ih =>
      intro l hl
      simp only [mldsaCumulativeFrom, List.mem_cons] at hl
      rcases hl with rfl | hl
      · simp [List.sum_cons]
      · have := ih (start + x) l hl
        simp only [List.sum_cons] at this ⊢
        omega

theorem mldsaHintDecode_encode (h : List (List Nat)) (k omega : Nat)
    (hlen : h.length = k)
    (hrowLen : ∀ r ∈ h, r.length = 256)
    (hrow01 : ∀ r ∈ h, ∀ i < 256, r.getD i 0 = 0 ∨ r.getD i 0 = 1)
    (htotal : (mldsaHintIndices h k).length ≤ omega) :
    mldsaHintDecode (mldsaHintEncode h k omega) 0 k omega = some h := by
  have hposEq : mldsaHintRowsPositions h k = h.map mldsaRowPositions :=
    mldsaHintRowsPositions_eq_map h k hlen
  have hendsLen : (mldsaHintEnds h k).length = k := mldsaHintEnds_length h k
  have hzerosLen : (mldsaHintZeros h k omega).length =
      omega - (mldsaHintIndices h k).length := mldsaHintZeros_length h k omega
  have hprefLen : ((mldsaHintIndices h k) ++ (mldsaHintZeros h k omega)).length = omega := by
    rw [List.length_append, hzerosLen]
    omega
  have hencLen : (mldsaHintEncode h k omega).length = omega + k :=
    mldsaHintEncode_length h k omega htotal
  have hencPrefix : mldsaHintEncode h k omega =
      (mldsaHintIndices h k ++ mldsaHintZeros h k omega) ++ mldsaHintEnds h k := rfl
  have hlenCond : ¬ (0 + omega + k ≠ (mldsaHintEncode h k omega).length) := by
    rw [hencLen]
    omega
  unfold mldsaHintDecode
  rw [if_neg hlenCond]
  dsimp only
  have hlimits : mldsaSlice (mldsaHintEncode h k omega) (0 + omega) k =
      mldsaHintEnds h k := by
    unfold mldsaSlice
    have hdrop : (mldsaHintEncode h k omega).drop (0 + omega) = mldsaHintEnds h k := by
      rw [hencPrefix]
      have hpos : 0 + omega = (mldsaHintIndices h k ++ mldsaHintZeros h k omega).length := by
        omega
      rw [hpos]
      exact List.drop_left
    rw [hdrop]
    exact Eq.trans
      (congrArg (fun n => List.take n (mldsaHintEnds h k)) hendsLen.symm)
      List.take_length
  rw [hlimits]
  have hdropFlat : (mldsaHintEncode h k omega).drop (0 + 0) =
      (h.map mldsaRowPositions).flatten ++
        (mldsaHintZeros h k omega ++ mldsaHintEnds h k) := by
    have hzero0 : 0 + 0 = 0 := by omega
    rw [hzero0, List.drop_zero, hencPrefix, List.append_assoc]
    unfold mldsaHintIndices
    rw [hposEq]
  have homegaCum : ∀ l ∈ mldsaCumulativeFrom 0
      ((h.map mldsaRowPositions).map List.length), l ≤ omega := by
    intro l hl
    have hl' : l ∈ mldsaCumulativeFrom 0
        ((mldsaHintRowsPositions h k).map List.length) := by
      rwa [← hposEq] at hl
    have hle := mldsaCumulativeFrom_le_sum 0
      ((mldsaHintRowsPositions h k).map List.length) l hl'
    have hsumFlat : ((mldsaHintRowsPositions h k).map List.length).sum =
        (mldsaHintIndices h k).length := by
      unfold mldsaHintIndices
      exact (List.length_flatten).symm
    omega
  have hrowsEndsEq : mldsaCumulativeFrom 0
      ((h.map mldsaRowPositions).map List.length) = mldsaHintEnds h k := by
    unfold mldsaHintEnds
    rw [hposEq]
  have hdecRows := mldsaHintDecodeRows_flat h (mldsaHintEncode h k omega)
    (mldsaHintZeros h k omega ++ mldsaHintEnds h k) 0 0 omega hrowLen hrow01 hdropFlat homegaCum
  rw [hrowsEndsEq] at hdecRows
  rw [hdecRows]
  dsimp only
  have hidxLenEq : (mldsaHintIndices h k).length =
      (h.map mldsaRowPositions).flatten.length := by
    unfold mldsaHintIndices
    rw [hposEq]
  have hresLe : 0 + (h.map mldsaRowPositions).flatten.length ≤ omega := by
    rw [← hidxLenEq]
    omega
  have htrail : mldsaSlice (mldsaHintEncode h k omega)
      (0 + (0 + (h.map mldsaRowPositions).flatten.length))
      (omega - (0 + (h.map mldsaRowPositions).flatten.length)) =
      mldsaHintZeros h k omega := by
    unfold mldsaSlice
    have hstart : 0 + (0 + (h.map mldsaRowPositions).flatten.length) =
        (mldsaHintIndices h k).length := by omega
    rw [hstart, hencPrefix, List.append_assoc]
    rw [List.drop_left]
    have htlen : omega - (0 + (h.map mldsaRowPositions).flatten.length) =
        (mldsaHintZeros h k omega).length := by
      rw [hzerosLen, hidxLenEq]
      omega
    rw [htlen, List.take_left]
  have hzero : mldsaAllZero (mldsaSlice (mldsaHintEncode h k omega)
      (0 + (0 + (h.map mldsaRowPositions).flatten.length))
      (omega - (0 + (h.map mldsaRowPositions).flatten.length))) = true := by
    rw [htrail]
    rw [mldsaAllZero_iff]
    intro b hb
    unfold mldsaHintZeros at hb
    rw [List.mem_replicate] at hb
    exact hb.2
  rw [if_pos ⟨hresLe, hzero⟩]


/-! ## 5. ML-DSA sampling helpers, message framing, encodings, and input gates -/

def mldsaCoeffEta2 (b : Nat) : Int :=
  if b > 14 then -1000000 else 2 - ((b % 5 : Nat) : Int)

def mldsaCoeffEta4 (b : Nat) : Int :=
  if b > 8 then -1000000 else 4 - (b : Int)

def mldsaCoeffFromHalfByte (b eta : Nat) : Int :=
  if eta = 2 then mldsaCoeffEta2 b
  else if eta = 4 then mldsaCoeffEta4 b
  else -1000000

theorem mldsaCoeffFromHalfByte_two (b : Nat) :
    mldsaCoeffFromHalfByte b 2 = mldsaCoeffEta2 b := by
  unfold mldsaCoeffFromHalfByte
  simp

theorem mldsaCoeffFromHalfByte_four (b : Nat) :
    mldsaCoeffFromHalfByte b 4 = mldsaCoeffEta4 b := by
  unfold mldsaCoeffFromHalfByte
  simp

theorem mldsaCoeffEta2_accept (b : Nat) :
    mldsaCoeffEta2 b > -1000000 ↔ b ≤ 14 := by
  unfold mldsaCoeffEta2
  by_cases h : b > 14
  · rw [if_pos h]
    constructor
    · intro hp; omega
    · intro hle; omega
  · rw [if_neg h]
    have hm := Nat.mod_lt b (show 0 < 5 by decide)
    have hmI : ((b % 5 : Nat) : Int) < 5 := by exact_mod_cast hm
    constructor
    · intro hp; omega
    · intro hle; omega

theorem mldsaCoeffEta4_accept (b : Nat) :
    mldsaCoeffEta4 b > -1000000 ↔ b ≤ 8 := by
  unfold mldsaCoeffEta4
  by_cases h : b > 8
  · rw [if_pos h]
    constructor
    · intro hp; omega
    · intro hle; omega
  · rw [if_neg h]
    constructor
    · intro hp; omega
    · intro hle; omega

theorem mldsaCoeffFromHalfByte_eta2_accept (b : Nat) :
    mldsaCoeffFromHalfByte b 2 > -1000000 ↔ b ≤ 14 := by
  rw [mldsaCoeffFromHalfByte_two]
  exact mldsaCoeffEta2_accept b

theorem mldsaCoeffFromHalfByte_eta4_accept (b : Nat) :
    mldsaCoeffFromHalfByte b 4 > -1000000 ↔ b ≤ 8 := by
  rw [mldsaCoeffFromHalfByte_four]
  exact mldsaCoeffEta4_accept b

theorem mldsaCoeffEta2_bounds (b : Nat) (hb : b ≤ 14) :
    -2 ≤ mldsaCoeffEta2 b ∧ mldsaCoeffEta2 b ≤ 2 := by
  unfold mldsaCoeffEta2
  have hnot : ¬ b > 14 := by omega
  rw [if_neg hnot]
  have hm := Nat.mod_lt b (show 0 < 5 by decide)
  have hmI : ((b % 5 : Nat) : Int) < 5 := by exact_mod_cast hm
  omega

theorem mldsaCoeffEta4_bounds (b : Nat) (hb : b ≤ 8) :
    -4 ≤ mldsaCoeffEta4 b ∧ mldsaCoeffEta4 b ≤ 4 := by
  unfold mldsaCoeffEta4
  have hnot : ¬ b > 8 := by omega
  rw [if_neg hnot]
  omega

theorem mldsaCoeffFromHalfByte_eta2_bounds (b : Nat) (hb : b ≤ 14) :
    -2 ≤ mldsaCoeffFromHalfByte b 2 ∧ mldsaCoeffFromHalfByte b 2 ≤ 2 := by
  rw [mldsaCoeffFromHalfByte_two]
  exact mldsaCoeffEta2_bounds b hb

theorem mldsaCoeffFromHalfByte_eta4_bounds (b : Nat) (hb : b ≤ 8) :
    -4 ≤ mldsaCoeffFromHalfByte b 4 ∧ mldsaCoeffFromHalfByte b 4 ≤ 4 := by
  rw [mldsaCoeffFromHalfByte_four]
  exact mldsaCoeffEta4_bounds b hb

theorem mldsaCoeffFromHalfByte_eta15 (b : Nat) :
    mldsaCoeffFromHalfByte b 15 = -1000000 := by
  unfold mldsaCoeffFromHalfByte
  simp

def mldsaBoundedCoeffEta2 (b : Nat) : Option Nat :=
  if b > 14 then none
  else if b % 5 ≤ 2 then some (2 - b % 5)
  else some (mldsaQ + 2 - b % 5)

def mldsaBoundedCoeffEta4 (b : Nat) : Option Nat :=
  if b > 8 then none
  else if b ≤ 4 then some (4 - b)
  else some (mldsaQ + 4 - b)

def mldsaBoundedCoeff (b eta : Nat) : Option Nat :=
  if eta = 2 then mldsaBoundedCoeffEta2 b
  else if eta = 4 then mldsaBoundedCoeffEta4 b
  else none

theorem mldsaBoundedCoeff_two (b : Nat) :
    mldsaBoundedCoeff b 2 = mldsaBoundedCoeffEta2 b := by
  unfold mldsaBoundedCoeff
  simp

theorem mldsaBoundedCoeff_four (b : Nat) :
    mldsaBoundedCoeff b 4 = mldsaBoundedCoeffEta4 b := by
  unfold mldsaBoundedCoeff
  simp

theorem mldsaBoundedCoeffEta2_none_iff (b : Nat) :
    mldsaBoundedCoeffEta2 b = none ↔ b > 14 := by
  constructor
  · intro heq
    by_cases h : b > 14
    · exact h
    · unfold mldsaBoundedCoeffEta2 at heq
      rw [if_neg h] at heq
      split at heq <;> simp at heq
  · intro h
    unfold mldsaBoundedCoeffEta2
    rw [if_pos h]

theorem mldsaBoundedCoeffEta4_none_iff (b : Nat) :
    mldsaBoundedCoeffEta4 b = none ↔ b > 8 := by
  constructor
  · intro heq
    by_cases h : b > 8
    · exact h
    · unfold mldsaBoundedCoeffEta4 at heq
      rw [if_neg h] at heq
      split at heq <;> simp at heq
  · intro h
    unfold mldsaBoundedCoeffEta4
    rw [if_pos h]

theorem mldsaBoundedCoeff_eta2_none_iff (b : Nat) :
    mldsaBoundedCoeff b 2 = none ↔ b > 14 := by
  rw [mldsaBoundedCoeff_two]
  exact mldsaBoundedCoeffEta2_none_iff b

theorem mldsaBoundedCoeff_eta4_none_iff (b : Nat) :
    mldsaBoundedCoeff b 4 = none ↔ b > 8 := by
  rw [mldsaBoundedCoeff_four]
  exact mldsaBoundedCoeffEta4_none_iff b

theorem mldsaBoundedCoeffEta2_lt_q {b x : Nat}
    (h : mldsaBoundedCoeffEta2 b = some x) : x < mldsaQ := by
  unfold mldsaBoundedCoeffEta2 at h
  by_cases hgt : b > 14
  · rw [if_pos hgt] at h
    simp at h
  · rw [if_neg hgt] at h
    split at h
    · rename_i hle5
      injection h with hx
      rw [← hx]
      have hm := Nat.mod_lt b (show 0 < 5 by decide)
      have hQ : mldsaQ = 8380417 := by decide
      omega
    · rename_i hgt5
      injection h with hx
      rw [← hx]
      have hm := Nat.mod_lt b (show 0 < 5 by decide)
      have hQ : mldsaQ = 8380417 := by decide
      omega

theorem mldsaBoundedCoeffEta4_lt_q {b x : Nat}
    (h : mldsaBoundedCoeffEta4 b = some x) : x < mldsaQ := by
  unfold mldsaBoundedCoeffEta4 at h
  by_cases hgt : b > 8
  · rw [if_pos hgt] at h
    simp at h
  · rw [if_neg hgt] at h
    split at h
    · injection h with hx
      rw [← hx]
      have hQ : mldsaQ = 8380417 := by decide
      omega
    · injection h with hx
      rw [← hx]
      have hQ : mldsaQ = 8380417 := by decide
      omega

theorem mldsaBoundedCoeff_eta2_lt_q {b x : Nat}
    (h : mldsaBoundedCoeff b 2 = some x) : x < mldsaQ := by
  rw [mldsaBoundedCoeff_two] at h
  exact mldsaBoundedCoeffEta2_lt_q h

theorem mldsaBoundedCoeff_eta4_lt_q {b x : Nat}
    (h : mldsaBoundedCoeff b 4 = some x) : x < mldsaQ := by
  rw [mldsaBoundedCoeff_four] at h
  exact mldsaBoundedCoeffEta4_lt_q h

theorem mldsaBoundedCoeff_samples :
    mldsaBoundedCoeff 0 2 = some 2 ∧
    mldsaBoundedCoeff 4 2 = some (mldsaQ - 2) ∧
    mldsaBoundedCoeff 0 4 = some 4 ∧
    mldsaBoundedCoeff 8 4 = some (mldsaQ - 4) := by
  unfold mldsaBoundedCoeff
  decide

def mldsaNttCandidate (b0 b1 b2 : Nat) : Nat :=
  (b0 % 256) + 256 * (b1 % 256) + 65536 * (b2 % 128)

theorem mldsaNttCandidate_lt_pow23 (b0 b1 b2 : Nat) :
    mldsaNttCandidate b0 b1 b2 < 2 ^ 23 := by
  unfold mldsaNttCandidate
  have h0 := Nat.mod_lt b0 (show 0 < 256 by decide)
  have h1 := Nat.mod_lt b1 (show 0 < 256 by decide)
  have h2 := Nat.mod_lt b2 (show 0 < 128 by decide)
  omega

theorem mldsaNttCandidate_mask_top_bit (b0 b1 b2 : Nat) :
    mldsaNttCandidate b0 b1 b2 =
      mldsaNttCandidate b0 b1 (b2 % 128) := by
  unfold mldsaNttCandidate
  simp

theorem mldsaNttCandidate_accept_lt_q {b0 b1 b2 : Nat}
    (h : mldsaNttCandidate b0 b1 b2 < mldsaQ) :
    mldsaNttCandidate b0 b1 b2 < mldsaQ ∧
      mldsaNttCandidate b0 b1 b2 < 2 ^ 23 :=
  ⟨h, mldsaNttCandidate_lt_pow23 b0 b1 b2⟩

theorem mldsaNttCandidate_reject_ge_q {b0 b1 b2 : Nat}
    (h : ¬ mldsaNttCandidate b0 b1 b2 < mldsaQ) :
    mldsaQ ≤ mldsaNttCandidate b0 b1 b2 := by omega

def mldsaExpandMaskByteLen (gamma1Bits : Nat) : Nat := (gamma1Bits + 1) * 32

theorem mldsaExpandMaskByteLen_17 : mldsaExpandMaskByteLen 17 = 576 := by decide
theorem mldsaExpandMaskByteLen_19 : mldsaExpandMaskByteLen 19 = 640 := by decide
theorem mldsaExpandMaskByteLen_44 : mldsaExpandMaskByteLen mldsaParams44.gamma1Bits = 576 := by decide
theorem mldsaExpandMaskByteLen_65 : mldsaExpandMaskByteLen mldsaParams65.gamma1Bits = 640 := by decide
theorem mldsaExpandMaskByteLen_87 : mldsaExpandMaskByteLen mldsaParams87.gamma1Bits = 640 := by decide

theorem mldsaExpandMaskPoly_length (data : List Nat) (offset gamma1Bits : Nat) :
    (mldsaUnpackCenteredPoly data offset gamma1Bits).length = 256 :=
  mldsaUnpackCenteredPoly_length data offset gamma1Bits

theorem mldsaExpandMask_valid_gamma1 (p : MldsaParams) (hk : mldsaParamsKind p ≠ 0) :
    p.gamma1Bits = 17 ∨ p.gamma1Bits = 19 := by
  rcases mldsaParamsKind_pos_of_valid p hk with h | h | h
  · rcases mldsaParamsKind_44_sound p h with ⟨_,_,_,_,_,_,hg1,_,_,_,_⟩; rw [hg1]; exact Or.inl rfl
  · rcases mldsaParamsKind_65_sound p h with ⟨_,_,_,_,_,_,hg1,_,_,_,_⟩; rw [hg1]; exact Or.inr rfl
  · rcases mldsaParamsKind_87_sound p h with ⟨_,_,_,_,_,_,hg1,_,_,_,_⟩; rw [hg1]; exact Or.inr rfl

def mldsaSetAt : List Nat → Nat → Nat → List Nat
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, n + 1, v => x :: mldsaSetAt xs n v

theorem mldsaSetAt_length (xs : List Nat) (idx v : Nat) :
    (mldsaSetAt xs idx v).length = xs.length := by
  induction xs generalizing idx with
  | nil => rfl
  | cons x rest ih =>
      cases idx with
      | zero => rfl
      | succ n => simp [mldsaSetAt, ih]

theorem mldsaSetAt_mem (xs : List Nat) (idx v x : Nat)
    (h : x ∈ mldsaSetAt xs idx v) : x ∈ xs ∨ x = v := by
  induction xs generalizing idx x with
  | nil => simp [mldsaSetAt] at h
  | cons a rest ih =>
      cases idx with
      | zero =>
          simp only [mldsaSetAt, List.mem_cons] at h
          rcases h with rfl | hrest
          · simp
          · simp [hrest]
      | succ n =>
          simp only [mldsaSetAt, List.mem_cons] at h
          rcases h with rfl | hrest
          · simp
          · rcases ih n x hrest with hmem | hv
            · simp [hmem]
            · simp [hv]

theorem mldsaSetAt_preserves (xs : List Nat) (idx v : Nat) (P : Nat → Prop)
    (hxs : ∀ x ∈ xs, P x) (hv : P v) :
    ∀ x ∈ mldsaSetAt xs idx v, P x := by
  intro x hx
  rcases mldsaSetAt_mem xs idx v x hx with hmem | rfl
  · exact hxs x hmem
  · exact hv

structure MldsaBallStep where
  i : Nat
  j : Nat
  sign : Nat

def mldsaBallStep (out : List Nat) (st : MldsaBallStep) : List Nat :=
  mldsaSetAt (mldsaSetAt out st.i (out.getD st.j 0)) st.j st.sign

def mldsaBallFold (out : List Nat) : List MldsaBallStep → List Nat
  | [] => out
  | st :: rest => mldsaBallFold (mldsaBallStep out st) rest

theorem mldsaBallStep_length (out : List Nat) (st : MldsaBallStep) :
    (mldsaBallStep out st).length = out.length := by
  unfold mldsaBallStep
  rw [mldsaSetAt_length, mldsaSetAt_length]

theorem mldsaBallFold_length (out : List Nat) (steps : List MldsaBallStep)
    (hlen : out.length = 256) :
    (mldsaBallFold out steps).length = 256 := by
  induction steps generalizing out with
  | nil => exact hlen
  | cons st rest ih =>
      apply ih
      rw [mldsaBallStep_length]
      exact hlen

theorem mldsaBallStep_preserves (out : List Nat) (st : MldsaBallStep)
    (P : Nat → Prop) (hout : ∀ x ∈ out, P x) (hzero : P 0)
    (hsign : P st.sign) :
    ∀ x ∈ mldsaBallStep out st, P x := by
  unfold mldsaBallStep
  apply mldsaSetAt_preserves _ _ _ P
  · apply mldsaSetAt_preserves _ _ _ P hout
    by_cases hj : st.j < out.length
    · have hval : out.getD st.j 0 = out[st.j] := by
        rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
        rfl
      rw [hval]
      exact hout _ (List.getElem_mem hj)
    · have hval : out.getD st.j 0 = 0 := by
        rw [List.getD_eq_getElem?_getD,
            List.getElem?_eq_none (by omega : out.length ≤ st.j)]
        rfl
      rw [hval]
      exact hzero
  · exact hsign

theorem mldsaBallFold_preserves (out : List Nat) (steps : List MldsaBallStep)
    (P : Nat → Prop) (hout : ∀ x ∈ out, P x) (hzero : P 0)
    (hsign : ∀ st ∈ steps, P st.sign) :
    ∀ x ∈ mldsaBallFold out steps, P x := by
  induction steps generalizing out with
  | nil => exact hout
  | cons st rest ih =>
      apply ih (mldsaBallStep out st)
      · exact mldsaBallStep_preserves out st P hout hzero
          (hsign st (by simp))
      · intro st' hs'
        exact hsign st' (by simp [hs'])

theorem mldsaBallFold_valid (out : List Nat) (steps : List MldsaBallStep)
    (hlen : out.length = 256)
    (hinit : ∀ x ∈ out, x = 0)
    (hsign : ∀ st ∈ steps, st.sign = 1 ∨ st.sign = mldsaQ - 1) :
    (mldsaBallFold out steps).length = 256 ∧
      ∀ x ∈ mldsaBallFold out steps,
        x = 0 ∨ x = 1 ∨ x = mldsaQ - 1 := by
  constructor
  · exact mldsaBallFold_length out steps hlen
  · apply mldsaBallFold_preserves out steps
      (fun x => x = 0 ∨ x = 1 ∨ x = mldsaQ - 1)
    · intro x hx
      exact Or.inl (hinit x hx)
    · exact Or.inl rfl
    · intro st hst
      rcases hsign st hst with h | h
      · exact Or.inr (Or.inl h)
      · exact Or.inr (Or.inr h)

def mldsaMessageHashInput (tr msg ctx : List Nat) : List Nat :=
  tr ++ [0] ++ [ctx.length] ++ ctx ++ msg

def mldsaMessageHashGate (tr ctx : List Nat) : Bool :=
  decide (ctx.length ≤ 255) && decide (tr.length = 64)

theorem mldsaMessageHashGate_iff (tr ctx : List Nat) :
    mldsaMessageHashGate tr ctx = true ↔
      ctx.length ≤ 255 ∧ tr.length = 64 := by
  unfold mldsaMessageHashGate
  rw [Bool.and_eq_true, decide_eq_true_eq, decide_eq_true_eq]

theorem mldsaMessageHashInput_length (tr msg ctx : List Nat) (htr : tr.length = 64) :
    (mldsaMessageHashInput tr msg ctx).length = 66 + ctx.length + msg.length := by
  unfold mldsaMessageHashInput
  simp only [List.length_append, List.length_cons, List.length_nil]
  omega

theorem mldsaMessageHashInput_eq_prefix (tr msg ctx : List Nat) :
    mldsaMessageHashInput tr msg ctx =
      tr ++ (0 :: ctx.length :: (ctx ++ msg)) := by
  unfold mldsaMessageHashInput
  simp [List.append_assoc]

theorem mldsaMessageHashInput_getD64 (tr msg ctx : List Nat) (htr : tr.length = 64) :
    (mldsaMessageHashInput tr msg ctx).getD 64 0 = 0 := by
  rw [mldsaMessageHashInput_eq_prefix, List.getD_eq_getElem?_getD,
      List.getElem?_append]
  have hnot : ¬ 64 < tr.length := by omega
  rw [if_neg hnot]
  have hidx : 64 - tr.length = 0 := by omega
  rw [hidx]
  simp

theorem mldsaMessageHashInput_getD65 (tr msg ctx : List Nat) (htr : tr.length = 64) :
    (mldsaMessageHashInput tr msg ctx).getD 65 0 = ctx.length := by
  rw [mldsaMessageHashInput_eq_prefix, List.getD_eq_getElem?_getD,
      List.getElem?_append]
  have hnot : ¬ 65 < tr.length := by omega
  rw [if_neg hnot]
  have hidx : 65 - tr.length = 1 := by omega
  rw [hidx]
  simp

theorem mldsaMessageHashInput_drop_message (tr msg ctx : List Nat)
    (htr : tr.length = 64) :
    (mldsaMessageHashInput tr msg ctx).drop (66 + ctx.length) = msg := by
  rw [mldsaMessageHashInput_eq_prefix]
  have hprefixLen : (tr ++ (0 :: ctx.length :: ctx)).length = 66 + ctx.length := by
    simp only [List.length_append, List.length_cons, List.length_nil]
    omega
  have hsplit : tr ++ (0 :: ctx.length :: (ctx ++ msg)) =
      (tr ++ (0 :: ctx.length :: ctx)) ++ msg := by
    simp [List.append_assoc]
  rw [hsplit, ← hprefixLen, List.drop_left]

def mldsaPkEncode (rho : List Nat) (t1 : List (List Nat)) : List Nat :=
  rho ++ (t1.map (fun poly => mldsaPackValues poly 10)).flatten

def mldsaPkDecode (k : Nat) (raw : List Nat) : List Nat × List (List Nat) :=
  (raw.take 32,
    (List.range k).map (fun i => mldsaUnpackValues raw (32 + i * 320) 256 10))

theorem mldsaPkEncode_length (rho : List Nat) (t1 : List (List Nat))
    (hrho : rho.length = 32)
    (hpoly : ∀ poly ∈ t1, poly.length = 256) :
    (mldsaPkEncode rho t1).length = 32 + 320 * t1.length := by
  induction t1 with
  | nil =>
      unfold mldsaPkEncode
      simp [hrho]
  | cons poly rest ih =>
      have hpolyLen : poly.length = 256 := hpoly poly (by simp)
      have hrest : ∀ q ∈ rest, q.length = 256 :=
        fun q hq => hpoly q (by simp [hq])
      have hih := ih hrest
      have hrestLen : rho.length +
          ((List.map (fun poly => mldsaPackValues poly 10) rest).flatten).length =
          32 + 320 * rest.length := by
        have htmp := hih
        unfold mldsaPkEncode at htmp
        rw [List.length_append] at htmp
        exact htmp
      have hpack : (mldsaPackValues poly 10).length = 320 := by
        rw [mldsaPackValues_length_256 poly 10 hpolyLen]
      unfold mldsaPkEncode
      simp only [List.map_cons, List.flatten_cons, List.length_append]
      rw [hpack, Nat.add_comm 320
        ((List.map (fun poly => mldsaPackValues poly 10) rest).flatten).length]
      rw [← Nat.add_assoc, hrestLen]
      simp only [List.length_cons]
      rw [Nat.mul_add, Nat.mul_one]
      omega

theorem mldsaPkEncode_size_44 (rho : List Nat) (t1 : List (List Nat))
    (hrho : rho.length = 32) (hlen : t1.length = 4)
    (hpoly : ∀ poly ∈ t1, poly.length = 256) :
    (mldsaPkEncode rho t1).length = mldsaParams44.pkSize := by
  rw [mldsaPkEncode_length rho t1 hrho hpoly, hlen]; decide

theorem mldsaPkEncode_size_65 (rho : List Nat) (t1 : List (List Nat))
    (hrho : rho.length = 32) (hlen : t1.length = 6)
    (hpoly : ∀ poly ∈ t1, poly.length = 256) :
    (mldsaPkEncode rho t1).length = mldsaParams65.pkSize := by
  rw [mldsaPkEncode_length rho t1 hrho hpoly, hlen]; decide

theorem mldsaPkEncode_size_87 (rho : List Nat) (t1 : List (List Nat))
    (hrho : rho.length = 32) (hlen : t1.length = 8)
    (hpoly : ∀ poly ∈ t1, poly.length = 256) :
    (mldsaPkEncode rho t1).length = mldsaParams87.pkSize := by
  rw [mldsaPkEncode_length rho t1 hrho hpoly, hlen]; decide

theorem mldsaPkDecode_t1_length (k : Nat) (raw : List Nat) :
    (mldsaPkDecode k raw).2.length = k := by
  unfold mldsaPkDecode
  simp only [List.length_map, List.length_range]

theorem mldsaPkDecode_rho_length (k : Nat) (raw : List Nat)
    (h : 32 ≤ raw.length) :
    (mldsaPkDecode k raw).1.length = 32 := by
  unfold mldsaPkDecode
  simp only [List.length_take]
  omega

def mldsaSigZLen (p : MldsaParams) : Nat := (p.gamma1Bits + 1) * 32
def mldsaSigHintOffset (p : MldsaParams) : Nat :=
  p.lambda / 4 + p.l * mldsaSigZLen p
def mldsaSigLayoutLength (p : MldsaParams) : Nat :=
  mldsaSigHintOffset p + p.omega + p.k

theorem mldsaSigLayoutLength_eq_sigSize (p : MldsaParams)
    (hk : mldsaParamsKind p ≠ 0) :
    mldsaSigLayoutLength p = p.sigSize := by
  unfold mldsaSigLayoutLength mldsaSigHintOffset mldsaSigZLen
  rw [mldsaParams_sig_size_formula p hk]
  rw [← Nat.mul_assoc p.l (p.gamma1Bits + 1) 32]

theorem mldsaSigHintOffset_44 : mldsaSigHintOffset mldsaParams44 = 2336 := by decide
theorem mldsaSigHintOffset_65 : mldsaSigHintOffset mldsaParams65 = 3248 := by decide
theorem mldsaSigHintOffset_87 : mldsaSigHintOffset mldsaParams87 = 4544 := by decide

theorem mldsaSigLayoutLength_44 : mldsaSigLayoutLength mldsaParams44 = 2420 := by decide
theorem mldsaSigLayoutLength_65 : mldsaSigLayoutLength mldsaParams65 = 3309 := by decide
theorem mldsaSigLayoutLength_87 : mldsaSigLayoutLength mldsaParams87 = 4627 := by decide

def mldsaSignInternalGate (p : MldsaParams) (mu rnd : List Nat) : Bool :=
  decide (mldsaParamsKind p ≠ 0) && decide (mu.length = 64) &&
    decide (rnd.length = 32)

theorem mldsaSignInternalGate_iff (p : MldsaParams) (mu rnd : List Nat) :
    mldsaSignInternalGate p mu rnd = true ↔
      mldsaParamsKind p ≠ 0 ∧ mu.length = 64 ∧ rnd.length = 32 := by
  unfold mldsaSignInternalGate
  rw [Bool.and_eq_true, Bool.and_eq_true]
  simp only [decide_eq_true_eq, and_assoc]

def mldsaDeterministicRnd : List Nat := List.replicate 32 0

theorem mldsaDeterministicRnd_length : mldsaDeterministicRnd.length = 32 := by decide

theorem mldsaDeterministicRnd_all_zero :
    ∀ b ∈ mldsaDeterministicRnd, b = 0 := by
  intro b hb
  unfold mldsaDeterministicRnd at hb
  rw [List.mem_replicate] at hb
  exact hb.2

theorem mldsaSignDeterministicGate (p : MldsaParams) (mu : List Nat) :
    mldsaSignInternalGate p mu mldsaDeterministicRnd = true ↔
      mldsaParamsKind p ≠ 0 ∧ mu.length = 64 := by
  rw [mldsaSignInternalGate_iff, mldsaDeterministicRnd_length]
  simp

def mldsaVerifyInternalGate (p : MldsaParams) (mu pk sig : List Nat) : Bool :=
  decide (mldsaParamsKind p ≠ 0) && decide (mu.length = 64) &&
    decide (pk.length = p.pkSize) && decide (sig.length = p.sigSize)

theorem mldsaVerifyInternalGate_iff (p : MldsaParams) (mu pk sig : List Nat) :
    mldsaVerifyInternalGate p mu pk sig = true ↔
      mldsaParamsKind p ≠ 0 ∧ mu.length = 64 ∧
        pk.length = p.pkSize ∧ sig.length = p.sigSize := by
  unfold mldsaVerifyInternalGate
  rw [Bool.and_eq_true, Bool.and_eq_true, Bool.and_eq_true]
  simp only [decide_eq_true_eq]
  constructor
  · intro h
    rcases h with ⟨⟨⟨ha, hb⟩, hc⟩, hd⟩
    exact ⟨ha, hb, hc, hd⟩
  · intro h
    rcases h with ⟨ha, hb, hc, hd⟩
    exact ⟨⟨⟨ha, hb⟩, hc⟩, hd⟩

theorem mldsaVerifyInternalGate_implies_params (p : MldsaParams) (mu pk sig : List Nat)
    (h : mldsaVerifyInternalGate p mu pk sig = true) :
    mldsaParamsKind p ≠ 0 :=
  ((mldsaVerifyInternalGate_iff p mu pk sig).mp h).1

theorem mldsaVerifyInternalGate_signature_layout (p : MldsaParams) (mu pk sig : List Nat)
    (h : mldsaVerifyInternalGate p mu pk sig = true) :
    sig.length = mldsaSigLayoutLength p := by
  have hk := mldsaVerifyInternalGate_implies_params p mu pk sig h
  have hs := ((mldsaVerifyInternalGate_iff p mu pk sig).mp h).2.2.2
  rw [hs, mldsaSigLayoutLength_eq_sigSize p hk]

/-! ### ML-DSA public-key decode roundtrip -/

theorem mldsaExtractAddPow2 (x y s bits e : Nat) :
    (((x + 2 ^ (s + bits + e) * y) >>> s) &&& (2 ^ bits - 1)) =
    ((x >>> s) &&& (2 ^ bits - 1)) := by
  rw [Nat.shiftRight_eq_div_pow, Nat.shiftRight_eq_div_pow,
      Nat.and_two_pow_sub_one_eq_mod, Nat.and_two_pow_sub_one_eq_mod]
  have hpow : 2 ^ (s + bits + e) = 2 ^ s * 2 ^ (bits + e) := by
    rw [Nat.add_assoc, Nat.pow_add]
  rw [hpow]
  rw [Nat.mul_assoc]
  have hpos : 0 < 2 ^ s := Nat.pow_pos (by decide : 0 < 2)
  rw [Nat.add_mul_div_left x (2 ^ (bits + e) * y) hpos]
  have hpow2 : 2 ^ (bits + e) = 2 ^ bits * 2 ^ e := Nat.pow_add 2 bits e
  rw [hpow2]
  rw [Nat.mul_assoc]
  rw [Nat.add_mul_mod_self_left (x / 2 ^ s) (2 ^ bits) (2 ^ e * y)]

theorem mldsaBytesNat_append : ∀ (a b : List Nat),
    mldsaBytesNat (a ++ b) =
      mldsaBytesNat a + 256 ^ a.length * mldsaBytesNat b
  | [], b => by simp [mldsaBytesNat]
  | x :: xs, b => by
      have ih := mldsaBytesNat_append xs b
      simp only [List.cons_append, mldsaBytesNat, List.length_cons]
      rw [ih, Nat.mul_add, Nat.pow_succ]
      rw [Nat.mul_left_comm 256 (256 ^ xs.length) (mldsaBytesNat b)]
      rw [← Nat.add_assoc, Nat.mul_assoc (256 ^ xs.length) 256]

theorem mldsaBytesNat_lt_pow : ∀ (bs : List Nat), bytesOk bs →
    mldsaBytesNat bs < 256 ^ bs.length
  | [], _ => by simp [mldsaBytesNat]
  | b :: bs, h => by
      have hb : b < 256 := h b (by simp)
      have hrest := mldsaBytesNat_lt_pow bs (fun x hx => h x (by simp [hx]))
      simp only [mldsaBytesNat, List.length_cons, Nat.pow_succ]
      have hpos : 0 < 256 ^ bs.length := Nat.pow_pos (by decide : 0 < 256)
      have hstep : mldsaBytesNat bs + 1 ≤ 256 ^ bs.length := by omega
      have hmul := Nat.mul_le_mul_left 256 hstep
      rw [Nat.mul_add, Nat.mul_one] at hmul
      rw [Nat.mul_comm (256 ^ bs.length) 256]
      omega

theorem mldsaUnpackValues_append_tail_getD (a b : List Nat) (j : Nat)
    (ha : a.length = 320)
    (hx : mldsaBytesNat a < 2 ^ (256 * 10))
    (hj : j < 256) :
    (mldsaUnpackValues (a ++ b) 0 256 10).getD j 0 =
      (mldsaUnpackValues a 0 256 10).getD j 0 := by
  rw [mldsaUnpackValues_getD (a ++ b) 0 256 10 j hj,
      mldsaUnpackValues_getD a 0 256 10 j hj]
  simp only [List.drop_zero]
  have hpow : 256 ^ a.length = 2 ^ (256 * 10) := by
    rw [ha]
    calc
      256 ^ 320 = (2 ^ 8) ^ 320 := by rw [show (256 : Nat) = 2 ^ 8 by decide]
      _ = 2 ^ (8 * 320) := (Nat.pow_mul 2 8 320).symm
      _ = 2 ^ (256 * 10) := rfl
  rw [mldsaBytesNat_append, hpow]
  have hcount : 256 = j + 1 + (255 - j) := by omega
  have hK : 256 * 10 = j * 10 + 10 + (255 - j) * 10 := by
    calc
      256 * 10 = (j + 1 + (255 - j)) * 10 := by rw [hcount]
      _ = (j + 1) * 10 + (255 - j) * 10 := by rw [Nat.add_mul]
      _ = (j * 10 + 1 * 10) + (255 - j) * 10 := by rw [Nat.add_mul]
      _ = j * 10 + 10 + (255 - j) * 10 := by rw [Nat.one_mul]
  rw [hK]
  have hmain := mldsaExtractAddPow2 (mldsaBytesNat a) (mldsaBytesNat b)
    (j * 10) 10 ((255 - j) * 10)
  simpa only [mldsaMask] using hmain

theorem mldsaFlatten_drop_chunks (cs : List (List Nat)) (i : Nat)
    (hconst : ∀ c ∈ cs, c.length = 320) (hi : i < cs.length) :
    cs.flatten.drop (i * 320) =
      cs.getD i [] ++ (cs.drop (i + 1)).flatten := by
  induction cs generalizing i with
  | nil => simp at hi
  | cons c rest ih =>
      have hc : c.length = 320 := hconst c (by simp)
      cases i with
      | zero =>
          simp [List.flatten]
      | succ n =>
          have hrest : ∀ d ∈ rest, d.length = 320 :=
            fun d hd => hconst d (by simp [hd])
          have hiRest : n < rest.length := by
            simp only [List.length_cons] at hi
            omega
          have hih := ih n hrest hiRest
          simp only [List.flatten_cons]
          rw [List.drop_append]
          have hnil : List.drop ((n + 1) * 320) c = [] := by
            apply List.drop_eq_nil_of_le
            rw [hc]
            have hpos : 1 ≤ n + 1 := by omega
            have hm := Nat.mul_le_mul_right 320 hpos
            rw [Nat.one_mul] at hm
            omega
          rw [hnil, List.nil_append]
          have hidx : (n + 1) * 320 - c.length = n * 320 := by
            rw [Nat.add_mul, Nat.one_mul, hc]
            rw [Nat.add_sub_cancel]
          rw [hidx, hih]
          simp only [List.getD_cons_succ, List.drop_succ_cons]

theorem mldsaUnpackValues_drop_offset (data : List Nat) (offset count bits j : Nat) :
    (mldsaUnpackValues data offset count bits).getD j 0 =
      (mldsaUnpackValues (data.drop offset) 0 count bits).getD j 0 := by
  unfold mldsaUnpackValues
  simp only [List.drop_zero]

theorem mldsaPkDecode_encode (rho : List Nat) (t1 : List (List Nat)) (k : Nat)
    (hrho : rho.length = 32) (hlen : t1.length = k)
    (hpolyLen : ∀ poly ∈ t1, poly.length = 256)
    (hpolyLt : ∀ poly ∈ t1, ∀ x ∈ poly, x < 1024) :
    mldsaPkDecode k (mldsaPkEncode rho t1) = (rho, t1) := by
  unfold mldsaPkDecode
  apply Prod.ext
  · unfold mldsaPkEncode
    rw [← hrho, List.take_left]
  · -- t1 list equality
    have hcsLen : ((List.map (fun poly => mldsaPackValues poly 10) t1)).length = k := by
      rw [List.length_map, hlen]
    have hchunkLen : ∀ c ∈ List.map (fun poly => mldsaPackValues poly 10) t1,
        c.length = 320 := by
      intro c hc
      rw [List.mem_map] at hc
      rcases hc with ⟨poly, hpoly, rfl⟩
      have hp := hpolyLen poly hpoly
      rw [mldsaPackValues_length_256 poly 10 hp]
    apply List.ext_getElem
    · rw [List.length_map, List.length_range, hlen]
    · intro i hi1 hi2
      have hi : i < k := by
        rw [List.length_map, List.length_range] at hi1
        exact hi1
      have hiT : i < t1.length := by omega
      have hiCS : i < (List.map (fun poly => mldsaPackValues poly 10) t1).length := by
        rw [List.length_map, hlen]
        exact hi
      rw [List.getElem_map, List.getElem_range]
      -- prove unpackValues raw offset 256 10 = t1[i]
      have hpLenI : (t1[i]).length = 256 := hpolyLen (t1[i]) (List.getElem_mem hiT)
      apply List.ext_getElem
      · rw [mldsaUnpackValues_length, hpLenI]
      · intro j hj1 hj2
        have hj : j < 256 := by
          rw [mldsaUnpackValues_length] at hj1
          exact hj1
        change (mldsaUnpackValues (mldsaPkEncode rho t1) (32 + i * 320) 256 10)[j] =
          (t1[i])[j]
        have hlGet : (mldsaUnpackValues (mldsaPkEncode rho t1) (32 + i * 320) 256 10)[j] =
            (mldsaUnpackValues (mldsaPkEncode rho t1) (32 + i * 320) 256 10).getD j 0 := by
          rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj1]
          rfl
        have hrGet : (t1[i])[j] = (t1[i]).getD j 0 := by
          rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj2]
          rfl
        rw [hlGet, hrGet]
        -- raw drop decomposition
        have hcsGet : (List.map (fun poly => mldsaPackValues poly 10) t1).getD i [] =
            mldsaPackValues (t1[i]) 10 := by
          rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hiCS]
          rw [List.getElem_map]
          rfl
        have hDrop : (mldsaPkEncode rho t1).drop (32 + i * 320) =
            mldsaPackValues (t1[i]) 10 ++
              ((List.map (fun poly => mldsaPackValues poly 10) t1).drop (i + 1)).flatten := by
          unfold mldsaPkEncode
          rw [List.drop_append]
          have hdropRho : List.drop (32 + i * 320) rho = [] := by
            apply List.drop_eq_nil_of_le
            omega
          rw [hdropRho, List.nil_append]
          have hidx : 32 + i * 320 - rho.length = i * 320 := by
            rw [hrho]
            omega
          rw [hidx]
          rw [mldsaFlatten_drop_chunks
            (List.map (fun poly => mldsaPackValues poly 10) t1) i hchunkLen hiCS]
          rw [hcsGet]
        have hOff := mldsaUnpackValues_drop_offset
          (mldsaPkEncode rho t1) (32 + i * 320) 256 10 j
        rw [hOff, hDrop]
        have hAppend := mldsaUnpackValues_append_tail_getD
          (mldsaPackValues (t1[i]) 10)
          ((List.map (fun poly => mldsaPackValues poly 10) t1).drop (i + 1)).flatten
          j
          (by rw [mldsaPackValues_length_256 (t1[i]) 10 hpLenI])
          (by
            rw [mldsaBytesNat_packValues]
            have hlt := mldsaPackChunks_lt_256pow (t1[i]) 10
            have hlenPack : (mldsaPackValues (t1[i]) 10).length = 320 := by
              rw [mldsaPackValues_length_256 (t1[i]) 10 hpLenI]
            have hpowEq : 256 ^ (( (t1[i]).length * 10 + 7) / 8) = 2 ^ (256 * 10) := by
              rw [hpLenI]
              calc
                256 ^ ((256 * 10 + 7) / 8) = 256 ^ 320 := by decide
                _ = (2 ^ 8) ^ 320 := by rw [show (256 : Nat) = 2 ^ 8 by decide]
                _ = 2 ^ (8 * 320) := (Nat.pow_mul 2 8 320).symm
                _ = 2 ^ (256 * 10) := rfl
            rw [hpowEq] at hlt
            exact hlt)
          hj
        rw [hAppend]
        -- unpack packed poly gives t1[i][j]
        have hPackGet := mldsaUnpackValues_packValues_getD (t1[i]) 10 j
          (by omega : j < (t1[i]).length)
        have hCountEq : (t1[i]).length = 256 := hpLenI
        have hLeftEq : (mldsaUnpackValues (mldsaPackValues (t1[i]) 10) 0 256 10).getD j 0 =
            (mldsaUnpackValues (mldsaPackValues (t1[i]) 10) 0 (t1[i]).length 10).getD j 0 := by
          rw [hpLenI]
        rw [hLeftEq, hPackGet]
        have hjElem : (t1[i])[j] ∈ t1[i] := List.getElem_mem hj2
        have hmod : (t1[i])[j] % 2 ^ 10 = (t1[i])[j] := by
          rw [show 2 ^ 10 = 1024 by decide]
          exact Nat.mod_eq_of_lt (hpolyLt (t1[i]) (List.getElem_mem hiT) _ hjElem)
        rw [hmod, ← hrGet]

/-! ## 6. DSA: FIPS 186 digest truncation and input gates -/

def dsaBytesToNatBE : List Nat → Nat
  | [] => 0
  | b :: bs => (b % 256) * 256 ^ bs.length + dsaBytesToNatBE bs

theorem dsaBytesToNatBE_lt : ∀ (bs : List Nat),
    dsaBytesToNatBE bs < 256 ^ bs.length
  | [] => by decide
  | b :: bs => by
      have ih := dsaBytesToNatBE_lt bs
      simp only [dsaBytesToNatBE, List.length_cons, Nat.pow_succ]
      have hb := Nat.mod_lt b (show 0 < 256 by decide)
      have hpos : 0 < 256 ^ bs.length := Nat.pow_pos (by decide)
      have hle : (b % 256) * 256 ^ bs.length ≤ 255 * 256 ^ bs.length :=
        Nat.mul_le_mul_right _ (by omega)
      omega

def dsaHashPrefixBytes (digest : List Nat) (nBits : Nat) : List Nat :=
  digest.take ((nBits + 7) / 8)

def dsaHashTruncated (digest : List Nat) (nBits : Nat) : Nat :=
  dsaBytesToNatBE (dsaHashPrefixBytes digest nBits)

def dsaHashToIntGeneral (digest : List Nat) (nBits : Nat) : Nat :=
  let h := dsaHashPrefixBytes digest nBits
  let value := dsaBytesToNatBE h
  let excess := h.length * 8 - nBits
  if excess > 0 then value / 2 ^ excess else value

theorem dsaHashTruncated_lt_pow (digest : List Nat) (nBits : Nat) :
    dsaHashTruncated digest nBits < 256 ^ ((nBits + 7) / 8) := by
  unfold dsaHashTruncated dsaHashPrefixBytes
  have hlt := dsaBytesToNatBE_lt (digest.take ((nBits + 7) / 8))
  have hle : (digest.take ((nBits + 7) / 8)).length ≤ (nBits + 7) / 8 :=
    List.length_take_le _ _
  have hpowle : 256 ^ (digest.take ((nBits + 7) / 8)).length ≤
      256 ^ ((nBits + 7) / 8) :=
    Nat.pow_le_pow_right (by decide : 0 < 256) hle
  omega

theorem dsaHashTruncated_lt_two_pow (digest : List Nat) (nBits : Nat)
    (hmod : nBits % 8 = 0) :
    dsaHashTruncated digest nBits < 2 ^ nBits := by
  have hlt := dsaHashTruncated_lt_pow digest nBits
  have hdiv : (nBits + 7) / 8 = nBits / 8 := by omega
  rw [hdiv] at hlt
  have hpow : 256 ^ (nBits / 8) = 2 ^ nBits := by
    rw [show (256 : Nat) = 2 ^ 8 by decide, ← Nat.pow_mul]
    congr 1
    have hdm := Nat.div_add_mod nBits 8
    omega
  rwa [hpow] at hlt

theorem dsaHashTruncated_mod_lt (digest : List Nat) (nBits q : Nat) (hq : 0 < q) :
    dsaHashTruncated digest nBits % q < q :=
  Nat.mod_lt _ hq

theorem dsaHashTruncated_short (digest : List Nat) (nBits : Nat)
    (h : digest.length ≤ (nBits + 7) / 8) :
    dsaHashTruncated digest nBits = dsaBytesToNatBE digest := by
  unfold dsaHashTruncated dsaHashPrefixBytes
  rw [List.take_of_length_le h]

theorem dsaHashPrefixBytes_append (a b : List Nat) (nBits : Nat)
    (h : (nBits + 7) / 8 ≤ a.length) :
    dsaHashPrefixBytes (a ++ b) nBits = dsaHashPrefixBytes a nBits := by
  unfold dsaHashPrefixBytes
  exact List.take_append_of_le_length h

theorem dsaHashTruncated_append_ignored (a b : List Nat) (nBits : Nat)
    (h : (nBits + 7) / 8 ≤ a.length) :
    dsaHashTruncated (a ++ b) nBits = dsaHashTruncated a nBits := by
  unfold dsaHashTruncated
  rw [dsaHashPrefixBytes_append a b nBits h]

theorem dsaHashToIntGeneral_eq_truncated {digest : List Nat} {nBits : Nat}
    (hmod : nBits % 8 = 0) :
    dsaHashToIntGeneral digest nBits = dsaHashTruncated digest nBits := by
  unfold dsaHashToIntGeneral dsaHashTruncated dsaHashPrefixBytes
  dsimp only
  have hdiv : (nBits + 7) / 8 = nBits / 8 := by omega
  have hlen : (digest.take ((nBits + 7) / 8)).length ≤ nBits / 8 := by
    have ht := List.length_take_le ((nBits + 7) / 8) digest
    omega
  have h8 : (digest.take ((nBits + 7) / 8)).length * 8 ≤ nBits := by
    have hmul := Nat.mul_le_mul_right 8 hlen
    have hdm := Nat.div_add_mod nBits 8
    omega
  have hexcess : (digest.take ((nBits + 7) / 8)).length * 8 - nBits = 0 := by omega
  rw [hexcess]
  simp

theorem dsaHashTruncated_regression_zero :
    dsaHashTruncated (List.replicate 20 0 ++ [1]) 160 = 0 := by decide

theorem dsaBytesToNatBE_regression_full :
    dsaBytesToNatBE (List.replicate 20 0 ++ [1]) = 1 := by decide

theorem dsaHashTruncated_regression_differs (q : Nat) (hq : 1 < q) :
    dsaHashTruncated (List.replicate 20 0 ++ [1]) 160 = 0 ∧
      dsaBytesToNatBE (List.replicate 20 0 ++ [1]) % q = 1 := by
  constructor
  · exact dsaHashTruncated_regression_zero
  · rw [dsaBytesToNatBE_regression_full]
    exact Nat.mod_eq_of_lt hq

def dsaVerifyPrecheckOldP (p : Int) : Bool := decide (p ≠ 0)
def dsaVerifyPrecheckNewP (p : Int) : Bool := decide (0 < p)

theorem dsaVerifyPrecheckNewP_iff (p : Int) :
    dsaVerifyPrecheckNewP p = true ↔ 0 < p := by
  unfold dsaVerifyPrecheckNewP
  constructor
  · exact of_decide_eq_true
  · exact decide_eq_true

theorem dsaVerifyPrecheckNewP_neg (p : Int) (h : p < 0) :
    dsaVerifyPrecheckNewP p = false := by
  unfold dsaVerifyPrecheckNewP
  have hnot : ¬ 0 < p := by omega
  simp [hnot]

theorem dsaVerifyPrecheckNewP_zero :
    dsaVerifyPrecheckNewP 0 = false := by decide

theorem dsaVerifyPrecheckNewP_pos (p : Int) (h : 0 < p) :
    dsaVerifyPrecheckNewP p = true := by
  unfold dsaVerifyPrecheckNewP
  exact decide_eq_true h

theorem dsaVerifyPrecheckOldP_accepts_negative (p : Int) (h : p < 0) :
    dsaVerifyPrecheckOldP p = true := by
  unfold dsaVerifyPrecheckOldP
  have hne : p ≠ 0 := by omega
  exact decide_eq_true hne

def dsaVerifyRangeOk (q r s : Nat) : Bool :=
  decide (1 ≤ r ∧ r < q ∧ 1 ≤ s ∧ s < q)

theorem dsaVerifyRangeOk_iff (q r s : Nat) :
    dsaVerifyRangeOk q r s = true ↔ 1 ≤ r ∧ r < q ∧ 1 ≤ s ∧ s < q := by
  unfold dsaVerifyRangeOk
  constructor
  · exact of_decide_eq_true
  · exact decide_eq_true

theorem dsaVerifyRangeOk_r_zero (q s : Nat) :
    dsaVerifyRangeOk q 0 s = false := by
  unfold dsaVerifyRangeOk
  have h : ¬ (1 ≤ 0 ∧ 0 < q ∧ 1 ≤ s ∧ s < q) := by omega
  simp [h]

theorem dsaVerifyRangeOk_r_ge_q (q r s : Nat) (h : q ≤ r) :
    dsaVerifyRangeOk q r s = false := by
  unfold dsaVerifyRangeOk
  have hn : ¬ (1 ≤ r ∧ r < q ∧ 1 ≤ s ∧ s < q) := by omega
  simp [hn]

theorem dsaVerifyRangeOk_s_zero (q r : Nat) :
    dsaVerifyRangeOk q r 0 = false := by
  unfold dsaVerifyRangeOk
  have h : ¬ (1 ≤ r ∧ r < q ∧ 1 ≤ 0 ∧ 0 < q) := by omega
  simp [h]

theorem dsaVerifyRangeOk_s_ge_q (q r s : Nat) (h : q ≤ s) :
    dsaVerifyRangeOk q r s = false := by
  unfold dsaVerifyRangeOk
  have hn : ¬ (1 ≤ r ∧ r < q ∧ 1 ≤ s ∧ s < q) := by omega
  simp [hn]

theorem dsaVerifyRangeOk_accepts (q r s : Nat)
    (hr1 : 1 ≤ r) (hrq : r < q) (hs1 : 1 ≤ s) (hsq : s < q) :
    dsaVerifyRangeOk q r s = true := by
  unfold dsaVerifyRangeOk
  exact decide_eq_true ⟨hr1, hrq, hs1, hsq⟩

def dsaVerifyGate (p : Int) (q r s : Nat) : Bool :=
  dsaVerifyPrecheckNewP p && dsaVerifyRangeOk q r s

theorem dsaVerifyGate_iff (p : Int) (q r s : Nat) :
    dsaVerifyGate p q r s = true ↔
      0 < p ∧ 1 ≤ r ∧ r < q ∧ 1 ≤ s ∧ s < q := by
  unfold dsaVerifyGate
  rw [Bool.and_eq_true, dsaVerifyPrecheckNewP_iff, dsaVerifyRangeOk_iff]

theorem dsaVerifyGate_neg_p (p : Int) (h : p < 0) (q r s : Nat) :
    dsaVerifyGate p q r s = false := by
  unfold dsaVerifyGate
  rw [dsaVerifyPrecheckNewP_neg p h]
  rfl

def dsaSignGate (p q g x : Int) (qBits : Nat) : Bool :=
  decide (0 < p ∧ 0 < q ∧ 0 < g ∧ 0 < x ∧ qBits % 8 = 0)

theorem dsaSignGate_iff (p q g x : Int) (qBits : Nat) :
    dsaSignGate p q g x qBits = true ↔
      0 < p ∧ 0 < q ∧ 0 < g ∧ 0 < x ∧ qBits % 8 = 0 := by
  unfold dsaSignGate
  constructor
  · exact of_decide_eq_true
  · exact decide_eq_true

theorem dsaSignGate_neg_p (p : Int) (h : p < 0) (q g x : Int) (qBits : Nat) :
    dsaSignGate p q g x qBits = false := by
  unfold dsaSignGate
  have hn : ¬ (0 < p ∧ 0 < q ∧ 0 < g ∧ 0 < x ∧ qBits % 8 = 0) := by omega
  simp [hn]

/-! ## 7. X25519: limb encoding, clamping bits, and ladder swap schedule -/

def x25519LimbFromPair (lo hi : Nat) : Nat :=
  (lo % 256) + 256 * (hi % 256)

def x25519EncodeLimbs : Nat → List Nat → List Nat
  | 0, _ => []
  | n + 1, [] => 0 :: 0 :: x25519EncodeLimbs n []
  | n + 1, a :: rest => (a % 256) :: ((a / 256) % 256) :: x25519EncodeLimbs n rest

def x25519DecodeLimbs : List Nat → Nat → List Nat
  | _, 0 => []
  | lo :: hi :: rest, n + 1 =>
      x25519LimbFromPair lo hi :: x25519DecodeLimbs rest n
  | _, _ => []

theorem x25519EncodeLimbs_length : ∀ (n : Nat) (limbs : List Nat),
    (x25519EncodeLimbs n limbs).length = 2 * n := by
  intro n
  induction n with
  | zero => intro limbs; rfl
  | succ n ih =>
      intro limbs
      cases limbs with
      | nil =>
          simp only [x25519EncodeLimbs, List.length_cons, ih]
          omega
      | cons a rest =>
          simp only [x25519EncodeLimbs, List.length_cons, ih]
          omega

theorem x25519EncodeLimbs_bytes : ∀ (n : Nat) (limbs : List Nat),
    bytesOk (x25519EncodeLimbs n limbs) := by
  intro n
  induction n with
  | zero => intro limbs; exact bytesOk_nil
  | succ n ih =>
      intro limbs
      cases limbs with
      | nil =>
          simp only [x25519EncodeLimbs]
          apply bytesOk_cons (by decide)
          apply bytesOk_cons (by decide)
          exact ih []
      | cons a rest =>
          simp only [x25519EncodeLimbs]
          apply bytesOk_cons (Nat.mod_lt a (by decide))
          apply bytesOk_cons (Nat.mod_lt (a / 256) (by decide))
          exact ih rest

theorem x25519DecodeLimbs_length_le (bs : List Nat) :
    ∀ (n : Nat), (x25519DecodeLimbs bs n).length ≤ n := by
  intro n
  induction n generalizing bs with
  | zero => simp [x25519DecodeLimbs]
  | succ n ih =>
      cases bs with
      | nil => simp [x25519DecodeLimbs]
      | cons lo rest =>
          cases rest with
          | nil => simp [x25519DecodeLimbs]
          | cons hi tail =>
              simp only [x25519DecodeLimbs, List.length_cons]
              have h := ih tail
              omega

theorem x25519DecodeLimbs_length_eq (bs : List Nat) :
    ∀ (n : Nat), 2 * n ≤ bs.length →
      (x25519DecodeLimbs bs n).length = n := by
  intro n
  induction n generalizing bs with
  | zero =>
      intro h
      simp [x25519DecodeLimbs]
  | succ n ih =>
      intro h
      cases bs with
      | nil =>
          simp only [List.length_nil] at h
          omega
      | cons lo rest =>
          cases rest with
          | nil =>
              simp only [List.length_cons, List.length_nil] at h
              omega
          | cons hi tail =>
              have htail : 2 * n ≤ tail.length := by
                simp only [List.length_cons] at h
                omega
              simp only [x25519DecodeLimbs, List.length_cons]
              rw [ih tail htail]

theorem x25519LimbFromPair_encode (a : Nat) (ha : a < 65536) :
    x25519LimbFromPair (a % 256) ((a / 256) % 256) = a := by
  unfold x25519LimbFromPair
  have hdm := Nat.div_add_mod a 256
  have hq : a / 256 < 256 := by
    have hlt : a < 256 * 256 := by
      have h65536 : 256 * 256 = 65536 := by decide
      omega
    exact (Nat.div_lt_iff_lt_mul (show 0 < 256 by decide)).mpr hlt
  have hmodq : (a / 256) % 256 = a / 256 := Nat.mod_eq_of_lt hq
  have hmoda : a % 256 < 256 := Nat.mod_lt _ (by decide)
  rw [hmodq]
  have hmoda' : a % 256 % 256 = a % 256 := Nat.mod_eq_of_lt hmoda
  rw [hmoda']
  omega

theorem x25519DecodeLimbs_encodeLimbs (n : Nat) (limbs : List Nat)
    (hlen : n ≤ limbs.length)
    (hlt : ∀ a ∈ limbs.take n, a < 65536) :
    x25519DecodeLimbs (x25519EncodeLimbs n limbs) n = limbs.take n := by
  induction n generalizing limbs with
  | zero => simp [x25519EncodeLimbs, x25519DecodeLimbs]
  | succ n ih =>
      cases limbs with
      | nil => simp at hlen
      | cons a rest =>
          have ha : a < 65536 := by
            apply hlt a
            rw [List.take_succ_cons]
            simp
          have hrestlen : n ≤ rest.length := by
            simp only [List.length_cons] at hlen
            omega
          have hrestlt : ∀ x ∈ rest.take n, x < 65536 := by
            intro x hx
            apply hlt x
            rw [List.take_succ_cons]
            exact List.mem_cons_of_mem a hx
          have hih := ih rest hrestlen hrestlt
          simp only [x25519EncodeLimbs, x25519DecodeLimbs]
          rw [x25519LimbFromPair_encode a ha, hih, List.take_succ_cons]

theorem x25519EncodeLimbs_16_length (limbs : List Nat) :
    (x25519EncodeLimbs 16 limbs).length = 32 := by
  rw [x25519EncodeLimbs_length]

theorem x25519DecodeLimbs_16_length (bs : List Nat) (h : 32 ≤ bs.length) :
    (x25519DecodeLimbs bs 16).length = 16 :=
  x25519DecodeLimbs_length_eq bs 16 (by omega)

theorem x25519FeBytes_roundtrip (limbs : List Nat)
    (hlen : limbs.length = 16)
    (hlt : ∀ a ∈ limbs, a < 65536) :
    x25519DecodeLimbs (x25519EncodeLimbs 16 limbs) 16 = limbs := by
  have htake : limbs.take 16 = limbs := by
    rw [← hlen]
    exact List.take_length
  have h := x25519DecodeLimbs_encodeLimbs 16 limbs (by omega) (by rwa [htake])
  rwa [htake] at h

def x25519ClampByteC5 (i b : Nat) : Nat :=
  let v := b &&& 255
  if i = 0 then v &&& 248
  else if i = 31 then (v &&& 127) ||| 64
  else v

theorem x25519ClampByteC5_low3 (b : Nat) :
    x25519ClampByteC5 0 b &&& 7 = 0 := by
  unfold x25519ClampByteC5
  dsimp only
  simp only [show (0 : Nat) = 0 from rfl, if_true]
  rw [Nat.and_assoc]
  have h : 248 &&& 7 = 0 := by decide
  rw [h, Nat.and_zero]

theorem x25519ClampByteC5_lowbit (b : Nat) :
    x25519ClampByteC5 0 b &&& 1 = 0 := by
  unfold x25519ClampByteC5
  dsimp only
  simp only [if_true]
  rw [Nat.and_assoc]
  have h : 248 &&& 1 = 0 := by decide
  rw [h, Nat.and_zero]

theorem x25519ClampByteC5_31_high_bit (b : Nat) :
    x25519ClampByteC5 31 b &&& 128 = 0 := by
  unfold x25519ClampByteC5
  dsimp only
  have h0 : (31 : Nat) ≠ 0 := by decide
  have h31 : (31 : Nat) = 31 := rfl
  simp only [h0, if_false, h31, if_true]
  rw [Nat.and_or_distrib_right]
  have hpart : (b &&& 255 &&& 127) &&& 128 = 0 := by
    rw [Nat.and_assoc]
    have h : 127 &&& 128 = 0 := by decide
    rw [h, Nat.and_zero]
  rw [hpart]
  have h64 : (64 : Nat) &&& 128 = 0 := by decide
  rw [h64, Nat.or_zero]

theorem x25519ClampByteC5_31_lt_128 (b : Nat) :
    x25519ClampByteC5 31 b < 128 := by
  unfold x25519ClampByteC5
  dsimp only
  have h0 : (31 : Nat) ≠ 0 := by decide
  simp only [h0, if_false, if_true]
  have h1 : ((b &&& 255) &&& 127) < 2 ^ 7 := by
    apply Nat.lt_of_le_of_lt Nat.and_le_right
    decide
  have h2 : (64 : Nat) < 2 ^ 7 := by decide
  have hor := Nat.or_lt_two_pow h1 h2
  have h128 : (2 ^ 7 : Nat) = 128 := by decide
  rwa [h128] at hor

theorem x25519MaskHighBit_idempotent (b : Nat) :
    (b &&& 127) &&& 127 = b &&& 127 := by
  rw [Nat.and_assoc]
  have h : 127 &&& 127 = 127 := by decide
  rw [h]

theorem x25519MaskHighBit_clears (b : Nat) :
    (b &&& 127) &&& 128 = 0 := by
  rw [Nat.and_assoc]
  have h : 127 &&& 128 = 0 := by decide
  rw [h, Nat.and_zero]

def x25519LadderSwapStepC5 (sw bit : Nat) : Nat :=
  (sw ^^^ bit) &&& 1

def x25519LadderSwapRunC5 : Nat → List Nat → List Nat × Nat
  | sw, [] => ([], sw)
  | sw, b :: rest =>
      let d := x25519LadderSwapStepC5 sw b
      let res := x25519LadderSwapRunC5 (b &&& 1) rest
      (d :: res.1, res.2)

theorem x25519LadderSwapRunC5_length (sw : Nat) (bits : List Nat) :
    (x25519LadderSwapRunC5 sw bits).1.length = bits.length := by
  induction bits generalizing sw with
  | nil => rfl
  | cons b rest ih =>
      simp only [x25519LadderSwapRunC5, List.length_cons]
      rw [ih]

theorem x25519LadderSwapRunC5_values (sw : Nat) (bits : List Nat) :
    ∀ d ∈ (x25519LadderSwapRunC5 sw bits).1, d = 0 ∨ d = 1 := by
  induction bits generalizing sw with
  | nil => simp [x25519LadderSwapRunC5]
  | cons b rest ih =>
      intro d hd
      simp only [x25519LadderSwapRunC5, List.mem_cons] at hd
      rcases hd with rfl | hd
      · unfold x25519LadderSwapStepC5
        have h : ((sw ^^^ b) &&& 1) ≤ 1 := Nat.and_le_right
        omega
      · exact ih (b &&& 1) d hd

theorem x25519LadderSwapRunC5_append_single (sw : Nat) (bits : List Nat) (b : Nat) :
    (x25519LadderSwapRunC5 sw (bits ++ [b])).2 = b &&& 1 := by
  induction bits generalizing sw with
  | nil =>
      simp [x25519LadderSwapRunC5]
  | cons x rest ih =>
      simp only [List.cons_append, x25519LadderSwapRunC5]
      exact ih (x &&& 1)

def x25519ScalarBitC5 (scalar : List Nat) (t : Nat) : Nat :=
  (scalar.getD (t / 8) 0 >>> (t % 8)) &&& 1

theorem x25519ScalarBitC5_zero (scalar : List Nat) :
    x25519ScalarBitC5 scalar 0 = scalar.getD 0 0 &&& 1 := by
  unfold x25519ScalarBitC5
  simp

def x25519ClampListC5 (scalar : List Nat) : List Nat :=
  (List.range scalar.length).map (fun i => x25519ClampByteC5 i (scalar.getD i 0))

theorem x25519ClampListC5_length (scalar : List Nat) :
    (x25519ClampListC5 scalar).length = scalar.length := by
  simp [x25519ClampListC5]

theorem x25519ClampListC5_getD_zero (scalar : List Nat) (h : 0 < scalar.length) :
    (x25519ClampListC5 scalar).getD 0 0 = x25519ClampByteC5 0 (scalar.getD 0 0) := by
  unfold x25519ClampListC5
  rw [List.getD_eq_getElem?_getD]
  have hlen : ((List.range scalar.length).map
      (fun i => x25519ClampByteC5 i (scalar.getD i 0))).length = scalar.length := by
    simp
  rw [List.getElem?_eq_getElem (by omega)]
  simp only [List.getElem_map, List.getElem_range, Option.getD_some]

theorem x25519ClampedScalarBit0 (scalar : List Nat) (h : 0 < scalar.length) :
    x25519ScalarBitC5 (x25519ClampListC5 scalar) 0 = 0 := by
  rw [x25519ScalarBitC5_zero, x25519ClampListC5_getD_zero scalar h]
  exact x25519ClampByteC5_lowbit (scalar.getD 0 0)

def x25519ScalarBitsDownC5 (scalar : List Nat) : List Nat :=
  (List.range 254).map (fun k => x25519ScalarBitC5 scalar (254 - k)) ++
    [x25519ScalarBitC5 scalar 0]

theorem x25519LadderFinalSwapClamped (scalar : List Nat) (h : 0 < scalar.length) :
    (x25519LadderSwapRunC5 0
      (x25519ScalarBitsDownC5 (x25519ClampListC5 scalar))).2 = 0 := by
  unfold x25519ScalarBitsDownC5
  rw [x25519LadderSwapRunC5_append_single]
  rw [x25519ClampedScalarBit0 scalar h]
  rfl

/-! ## 8. ECDSA: digest truncation, curve-aware equality, strict DER parsing -/

def ecdsaDigestTakeBits (lenBytes nBits : Nat) : Nat :=
  min (lenBytes * 8) nBits

def ecdsaDigestShiftBits (lenBytes nBits : Nat) : Nat :=
  lenBytes * 8 - ecdsaDigestTakeBits lenBytes nBits

theorem ecdsaDigestTakeBits_le_len (lenBytes nBits : Nat) :
    ecdsaDigestTakeBits lenBytes nBits ≤ lenBytes * 8 :=
  Nat.min_le_left _ _

theorem ecdsaDigestTakeBits_le_bits (lenBytes nBits : Nat) :
    ecdsaDigestTakeBits lenBytes nBits ≤ nBits :=
  Nat.min_le_right _ _

theorem ecdsaDigestShiftBits_eq_zero_of_le (lenBytes nBits : Nat)
    (h : lenBytes * 8 ≤ nBits) :
    ecdsaDigestShiftBits lenBytes nBits = 0 := by
  unfold ecdsaDigestShiftBits ecdsaDigestTakeBits
  rw [Nat.min_eq_left h, Nat.sub_self]

theorem ecdsaDigestShiftBits_eq_sub_of_le (lenBytes nBits : Nat)
    (h : nBits ≤ lenBytes * 8) :
    ecdsaDigestShiftBits lenBytes nBits = lenBytes * 8 - nBits := by
  unfold ecdsaDigestShiftBits ecdsaDigestTakeBits
  rw [Nat.min_eq_right h]

theorem ecdsaDigestShift_sha256_p256 :
    ecdsaDigestTakeBits 32 256 = 256 ∧ ecdsaDigestShiftBits 32 256 = 0 := by decide
theorem ecdsaDigestShift_sha384_p256 :
    ecdsaDigestTakeBits 48 256 = 256 ∧ ecdsaDigestShiftBits 48 256 = 128 := by decide
theorem ecdsaDigestShift_sha512_p256 :
    ecdsaDigestTakeBits 64 256 = 256 ∧ ecdsaDigestShiftBits 64 256 = 256 := by decide
theorem ecdsaDigestShift_sha384_p384 :
    ecdsaDigestTakeBits 48 384 = 384 ∧ ecdsaDigestShiftBits 48 384 = 0 := by decide
theorem ecdsaDigestShift_sha512_p384 :
    ecdsaDigestTakeBits 64 384 = 384 ∧ ecdsaDigestShiftBits 64 384 = 128 := by decide
theorem ecdsaDigestShift_sha512_p521 :
    ecdsaDigestTakeBits 64 521 = 512 ∧ ecdsaDigestShiftBits 64 521 = 0 := by decide

def ecdsaBytesToNatBEC5 : List Nat → Nat := dsaBytesToNatBE

theorem ecdsaBytesToNatBEC5_lt : ∀ (bs : List Nat),
    ecdsaBytesToNatBEC5 bs < 256 ^ bs.length :=
  dsaBytesToNatBE_lt

def ecdsaDigestScalarModel (digest : List Nat) (nBits : Nat) : Nat :=
  ecdsaBytesToNatBEC5 digest / 2 ^ (ecdsaDigestShiftBits digest.length nBits)

theorem ecdsaDivPowLt (x K s : Nat) (hx : x < 2 ^ K) (hs : s ≤ K) :
    x / 2 ^ s < 2 ^ (K - s) := by
  rw [Nat.div_lt_iff_lt_mul (Nat.pow_pos (by decide : 0 < 2))]
  rw [Nat.pow_sub_mul_pow 2 hs]
  exact hx

theorem ecdsaDigestScalarModel_lt (digest : List Nat) (nBits : Nat) :
    ecdsaDigestScalarModel digest nBits < 2 ^ nBits := by
  unfold ecdsaDigestScalarModel
  have hx := ecdsaBytesToNatBEC5_lt digest
  have hpow256 : 256 ^ digest.length = 2 ^ (digest.length * 8) := by
    rw [show (256 : Nat) = 2 ^ 8 by decide, ← Nat.pow_mul, Nat.mul_comm 8 digest.length]
  rw [hpow256] at hx
  by_cases hle : digest.length * 8 ≤ nBits
  · rw [ecdsaDigestShiftBits_eq_zero_of_le _ _ hle]
    simp only [Nat.pow_zero, Nat.div_one]
    have hpowle : 2 ^ (digest.length * 8) ≤ 2 ^ nBits :=
      Nat.pow_le_pow_right (by decide : 0 < 2) hle
    omega
  · have hge : nBits ≤ digest.length * 8 := by omega
    rw [ecdsaDigestShiftBits_eq_sub_of_le _ _ hge]
    have hres := ecdsaDivPowLt (ecdsaBytesToNatBEC5 digest) (digest.length * 8)
      (digest.length * 8 - nBits) hx (by omega)
    have hsub : digest.length * 8 - (digest.length * 8 - nBits) = nBits := by omega
    rwa [hsub] at hres

structure EcdsaCurveId where
  name : String
  p : Nat
  n : Nat
  b : Nat
  gx : Nat
  gy : Nat
  bits : Nat

def ecdsaCurveEqual (a b : EcdsaCurveId) : Bool :=
  (a.name == b.name) && (a.bits == b.bits) && (a.p == b.p) &&
    (a.n == b.n) && (a.b == b.b) && (a.gx == b.gx) && (a.gy == b.gy)

theorem ecdsaCurveEqual_iff (a b : EcdsaCurveId) :
    ecdsaCurveEqual a b = true ↔
      a.name = b.name ∧ a.bits = b.bits ∧ a.p = b.p ∧
        a.n = b.n ∧ a.b = b.b ∧ a.gx = b.gx ∧ a.gy = b.gy := by
  unfold ecdsaCurveEqual
  simp only [Bool.and_eq_true, beq_iff_eq]
  constructor
  · intro h
    rcases h with ⟨⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩, h7⟩
    exact ⟨h1, h2, h3, h4, h5, h6, h7⟩
  · intro h
    rcases h with ⟨h1, h2, h3, h4, h5, h6, h7⟩
    exact ⟨⟨⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩, h6⟩, h7⟩

theorem ecdsaCurveEqual_refl (a : EcdsaCurveId) : ecdsaCurveEqual a a = true := by
  rw [ecdsaCurveEqual_iff]
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

def ecdsaPointEqualModel (inf1 : Bool) (x1 y1 : Nat)
    (inf2 : Bool) (x2 y2 : Nat) : Bool :=
  if inf1 || inf2 then (inf1 && inf2)
  else (x1 == x2) && (y1 == y2)

theorem ecdsaPointEqualModel_both_inf (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualModel true x1 y1 true x2 y2 = true := by
  simp [ecdsaPointEqualModel]

theorem ecdsaPointEqualModel_first_inf (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualModel true x1 y1 false x2 y2 = false := by
  simp [ecdsaPointEqualModel]

theorem ecdsaPointEqualModel_second_inf (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualModel false x1 y1 true x2 y2 = false := by
  simp [ecdsaPointEqualModel]

theorem ecdsaPointEqualModel_finite (x1 y1 x2 y2 : Nat) :
    ecdsaPointEqualModel false x1 y1 false x2 y2 =
      ((x1 == x2) && (y1 == y2)) := by
  simp [ecdsaPointEqualModel]

def ecdsaPublicKeyEqualModel (c1 : EcdsaCurveId) (inf1 : Bool) (x1 y1 : Nat)
    (c2 : EcdsaCurveId) (inf2 : Bool) (x2 y2 : Nat) : Bool :=
  ecdsaCurveEqual c1 c2 && ecdsaPointEqualModel inf1 x1 y1 inf2 x2 y2

theorem ecdsaPublicKeyEqualModel_curve_mismatch
    (c1 c2 : EcdsaCurveId) (inf1 : Bool) (x1 y1 : Nat)
    (inf2 : Bool) (x2 y2 : Nat)
    (h : ecdsaCurveEqual c1 c2 = false) :
    ecdsaPublicKeyEqualModel c1 inf1 x1 y1 c2 inf2 x2 y2 = false := by
  unfold ecdsaPublicKeyEqualModel
  rw [h]
  rfl

theorem ecdsaPublicKeyEqualModel_same_curve
    (c : EcdsaCurveId) (inf1 : Bool) (x1 y1 : Nat)
    (inf2 : Bool) (x2 y2 : Nat) :
    ecdsaPublicKeyEqualModel c inf1 x1 y1 c inf2 x2 y2 =
      ecdsaPointEqualModel inf1 x1 y1 inf2 x2 y2 := by
  unfold ecdsaPublicKeyEqualModel
  rw [ecdsaCurveEqual_refl]
  rfl

def ecdsaCurveM256 : EcdsaCurveId :=
  { name := "P-256", p := 115792089210356248762697446949407573530086143415290314195533631308867097853951,
    n := 115792089210356248762697446949407573529996955224135760342422259061068512044369,
    b := 41058363725152142129326129780047268409114441015993725554835256314039467401291,
    gx := 48439561293906451759052585252797914202762949526041747995844080717082404635286,
    gy := 36134250956749795798585127919587881956611106672985015071877198253568414405109,
    bits := 256 }

def ecdsaCurveM384 : EcdsaCurveId :=
  { name := "P-384", p := 39402006196394479212279040100143613805079739270465446667948293404245721771496870329047266088258938001861606973112319,
    n := 39402006196394479212279040100143613805079739270465446667946905279627659399113263569398956308152294913554433653942643,
    b := 27580193559959705877849011840389048093056905856361568521428707301988689241309860865136260764883745107765439761230575,
    gx := 26247035095799689268623156744566981891852923491109213387815615900925518854738050089022388053975719786650872476732087,
    gy := 8325710961489029985546751289520108179287853048861315594709205902480503199884419224438643760392947333078086511627871,
    bits := 384 }

theorem ecdsaCurves_p256_p384_distinct :
    ecdsaCurveEqual ecdsaCurveM256 ecdsaCurveM384 = false := by decide

theorem ecdsaPublicKeyEqualModel_diff_curves_finite :
    ecdsaPublicKeyEqualModel ecdsaCurveM256 false 7 11
      ecdsaCurveM384 false 7 11 = false := by decide

theorem ecdsaPublicKeyEqualModel_diff_curves_inf :
    ecdsaPublicKeyEqualModel ecdsaCurveM256 true 0 0
      ecdsaCurveM384 true 0 0 = false := by decide

def ecdsaDerLengthModel (length : Nat) : List Nat :=
  if length < 128 then [length]
  else if length < 256 then [129, length]
  else [130, (length / 256) % 256, length % 256]

def ecdsaDerDecodeLengthModel : List Nat → Option (Nat × List Nat)
  | [] => none
  | b0 :: rest =>
      let b := b0 &&& 255
      if b < 128 then some (b, rest)
      else
        let nbytes := b &&& 127
        if nbytes = 0 ∨ nbytes > 2 then none
        else if nbytes = 1 then
          match rest with
          | [] => none
          | x :: rest2 =>
              let v := x &&& 255
              if v < 128 then none else some (v, rest2)
        else
          match rest with
          | x :: y :: rest2 =>
              let vx := x &&& 255
              let vy := y &&& 255
              if vx = 0 then none
              else
                let v := vx * 256 + vy
                if v < 128 then none else some (v, rest2)
          | _ => none

theorem ecdsaDerLengthModel_short (n : Nat) (h : n < 128) :
    ecdsaDerLengthModel n = [n] := by
  unfold ecdsaDerLengthModel
  rw [if_pos h]

theorem ecdsaDerLengthModel_medium (n : Nat) (h1 : 128 ≤ n) (h2 : n < 256) :
    ecdsaDerLengthModel n = [129, n] := by
  unfold ecdsaDerLengthModel
  have hnot : ¬ n < 128 := by omega
  rw [if_neg hnot, if_pos h2]

theorem ecdsaDerLengthModel_long (n : Nat) (h : 256 ≤ n) :
    ecdsaDerLengthModel n = [130, (n / 256) % 256, n % 256] := by
  unfold ecdsaDerLengthModel
  have hn1 : ¬ n < 128 := by omega
  have hn2 : ¬ n < 256 := by omega
  rw [if_neg hn1, if_neg hn2]

theorem ecdsaDerLengthModel_bytes (n : Nat) (h : n < 65536) :
    bytesOk (ecdsaDerLengthModel n) := by
  unfold ecdsaDerLengthModel
  by_cases h1 : n < 128
  · rw [if_pos h1]
    exact bytesOk_cons (by omega) bytesOk_nil
  · rw [if_neg h1]
    by_cases h2 : n < 256
    · rw [if_pos h2]
      exact bytesOk_cons (by decide) (bytesOk_cons (by omega) bytesOk_nil)
    · rw [if_neg h2]
      have hq : n / 256 < 256 := by
        exact (Nat.div_lt_iff_lt_mul (show 0 < 256 by decide)).mpr (by omega)
      have hmod : n % 256 < 256 := Nat.mod_lt _ (by decide)
      exact bytesOk_cons (by decide)
        (bytesOk_cons (by
          have := Nat.mod_lt (n / 256) (show 0 < 256 by decide)
          omega) (bytesOk_cons hmod bytesOk_nil))

theorem ecdsaDerLengthModel_length_le (n : Nat) :
    (ecdsaDerLengthModel n).length ≤ 3 := by
  unfold ecdsaDerLengthModel
  split
  · simp
  · split
    · simp
    · simp

theorem ecdsaDerLengthDecode_short (n : Nat) (h : n < 128) :
    ∀ rest, ecdsaDerDecodeLengthModel (ecdsaDerLengthModel n ++ rest) =
      some (n, rest) := by
  intro rest
  rw [ecdsaDerLengthModel_short n h]
  unfold ecdsaDerDecodeLengthModel
  have hb : (n &&& 255) = n := by
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_eq_of_lt (by omega)
  simp [hb, h]

theorem ecdsaDerLengthDecode_medium (n : Nat) (h1 : 128 ≤ n) (h2 : n < 256) :
    ∀ rest, ecdsaDerDecodeLengthModel (ecdsaDerLengthModel n ++ rest) =
      some (n, rest) := by
  intro rest
  rw [ecdsaDerLengthModel_medium n h1 h2]
  unfold ecdsaDerDecodeLengthModel
  have hb : (129 &&& 255) = 129 := by decide
  have hnb : (129 &&& 127) = 1 := by decide
  have hv : (n &&& 255) = n := by
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_eq_of_lt (by omega)
  simp only [List.cons_append, List.nil_append, hb, hnb, hv]
  have hnot0 : ¬ (1 : Nat) = 0 := by decide
  have hnotg : ¬ (1 : Nat) > 2 := by decide
  have hlen : ¬ (n < 128) := by omega
  simp [hnot0, hnotg, hlen, h1]

theorem ecdsaDerLengthDecode_long (n : Nat) (h1 : 256 ≤ n) (h2 : n < 65536) :
    ∀ rest, ecdsaDerDecodeLengthModel (ecdsaDerLengthModel n ++ rest) =
      some (n, rest) := by
  intro rest
  rw [ecdsaDerLengthModel_long n h1]
  unfold ecdsaDerDecodeLengthModel
  have hb : (130 &&& 255) = 130 := by decide
  have hnb : (130 &&& 127) = 2 := by decide
  have hvx : (((n / 256) % 256) &&& 255) = (n / 256) % 256 := by
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hvy : ((n % 256) &&& 255) = n % 256 := by
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hqpos : (n / 256) % 256 ≠ 0 := by
    have hq : 1 ≤ n / 256 := by
      exact (Nat.le_div_iff_mul_le (show 0 < 256 by decide)).mpr (by omega)
    have hqlt : n / 256 < 256 :=
      (Nat.div_lt_iff_lt_mul (show 0 < 256 by decide)).mpr (by omega)
    have hmod : (n / 256) % 256 = n / 256 := Nat.mod_eq_of_lt hqlt
    omega
  have hval : (n / 256) % 256 * 256 + n % 256 = n := by
    have hlt : n / 256 < 256 :=
      (Nat.div_lt_iff_lt_mul (show 0 < 256 by decide)).mpr (by omega)
    have hmod : (n / 256) % 256 = n / 256 := Nat.mod_eq_of_lt hlt
    rw [hmod, Nat.mul_comm (n / 256) 256]
    exact Nat.div_add_mod n 256
  have hnotlt : ¬ ((n / 256) % 256 * 256 + n % 256 < 128) := by omega
  simp only [List.cons_append, List.nil_append, hb, hnb, hvx, hvy]
  have hn0 : ¬ (2 : Nat) = 0 := by decide
  have hng : ¬ (2 : Nat) > 2 := by decide
  have hn1 : ¬ (2 : Nat) = 1 := by decide
  have hnlt : ¬ n < 128 := by omega
  simp [hn0, hng, hn1, hqpos, hval, hnlt]

theorem ecdsaDerDecodeLength_rejects_nonminimal_1 :
    ecdsaDerDecodeLengthModel [129, 5] = none := by decide
theorem ecdsaDerDecodeLength_rejects_nonminimal_2 :
    ecdsaDerDecodeLengthModel [130, 0, 128] = none := by decide
theorem ecdsaDerDecodeLength_rejects_zero_nbytes :
    ecdsaDerDecodeLengthModel [128] = none := by decide
theorem ecdsaDerDecodeLength_rejects_three_nbytes :
    ecdsaDerDecodeLengthModel [131, 1, 0, 0] = none := by decide
theorem ecdsaDerDecodeLength_rejects_truncated :
    ecdsaDerDecodeLengthModel [130, 1] = none := by decide

def ecdsaDerIntContentOk : List Nat → Bool
  | [] => false
  | b0 :: rest =>
      let b := b0 &&& 255
      if b < 128 then
        if b = 0 then
          match rest with
          | [] => true
          | b2 :: _ => decide (128 ≤ (b2 &&& 255))
        else true
      else false

theorem ecdsaDerIntContentOk_empty : ecdsaDerIntContentOk [] = false := by decide

theorem ecdsaDerIntContentOk_negative (b : Nat) (rest : List Nat)
    (h : 128 ≤ (b &&& 255)) :
    ecdsaDerIntContentOk (b :: rest) = false := by
  unfold ecdsaDerIntContentOk
  have hnot : ¬ (b &&& 255) < 128 := by omega
  simp [hnot]

theorem ecdsaDerIntContentOk_redundant_zero (b2 : Nat) (rest : List Nat)
    (h : (b2 &&& 255) < 128) :
    ecdsaDerIntContentOk (0 :: b2 :: rest) = false := by
  unfold ecdsaDerIntContentOk
  have hlt : (0 &&& 255) < 128 := by decide
  simp [hlt, h]

theorem ecdsaDerIntContentOk_sign_pad (b2 : Nat) (rest : List Nat)
    (h : 128 ≤ (b2 &&& 255)) :
    ecdsaDerIntContentOk (0 :: b2 :: rest) = true := by
  unfold ecdsaDerIntContentOk
  have hlt : (0 &&& 255) < 128 := by decide
  simp [hlt, h]

theorem ecdsaDerIntContentOk_single_zero : ecdsaDerIntContentOk [0] = true := by decide

theorem ecdsaDerIntContentOk_single_pos (b : Nat)
    (h1 : 0 < (b &&& 255)) (h2 : (b &&& 255) < 128) :
    ecdsaDerIntContentOk [b] = true := by
  unfold ecdsaDerIntContentOk
  have hne : (b &&& 255) ≠ 0 := by omega
  simp [h2, hne]

theorem ecdsaDerIntContentOk_nonzero_high_ok (b : Nat) (rest : List Nat)
    (h1 : 0 < (b &&& 255)) (h2 : (b &&& 255) < 128) :
    ecdsaDerIntContentOk (b :: rest) = true := by
  unfold ecdsaDerIntContentOk
  have hne : (b &&& 255) ≠ 0 := by omega
  simp [h2, hne]

def ecdsaDerSeqMax (bits : Nat) : Nat :=
  let rawLen := (bits + 7) / 8
  let intLen := 2 + rawLen + 1
  let body := 2 * intLen
  let seqHeader := if body < 128 then 2 else if body < 256 then 3 else 4
  seqHeader + body

theorem ecdsaDerSeqMax_p256 : ecdsaDerSeqMax 256 = 72 := by decide
theorem ecdsaDerSeqMax_p384 : ecdsaDerSeqMax 384 = 104 := by decide
theorem ecdsaDerSeqMax_p521 : ecdsaDerSeqMax 521 = 141 := by decide


/-! ## 9. cipherx: CTR stream involution, counter increment, CBC gate, writer state -/

theorem cipherxByteMaskIdC5 (x : Nat) (h : x < 256) : x &&& 255 = x := by
  rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_eq_of_lt h

theorem cipherxAnd255LtC5 (x : Nat) : (x &&& 255) < 256 := by
  have h : x &&& 255 ≤ 255 := Nat.and_le_right
  omega

theorem cipherxXorLt256C5 (a b : Nat) (ha : a < 256) (hb : b < 256) :
    (a ^^^ b) < 256 := by
  have hp : (2 ^ 8 : Nat) = 256 := by decide
  rw [← hp]
  exact Nat.xor_lt_two_pow (by rwa [hp]) (by rwa [hp])

def cipherxIncRevC5 : List Nat → Nat → List Nat
  | [], _ => []
  | b :: rest, carry =>
      let v := (b &&& 255) + carry
      (v % 256) :: cipherxIncRevC5 rest (v / 256)

def cipherxInc128C5 (counter : List Nat) : List Nat :=
  (cipherxIncRevC5 counter.reverse 1).reverse

theorem cipherxIncRevC5_length (rev : List Nat) :
    ∀ carry, (cipherxIncRevC5 rev carry).length = rev.length := by
  induction rev with
  | nil => intro carry; rfl
  | cons b rest ih =>
      intro carry
      simp only [cipherxIncRevC5, List.length_cons]
      rw [ih]

theorem cipherxInc128C5_length (counter : List Nat) :
    (cipherxInc128C5 counter).length = counter.length := by
  unfold cipherxInc128C5
  rw [List.length_reverse, cipherxIncRevC5_length, List.length_reverse]

theorem cipherxInc128C5_vector_last :
    cipherxInc128C5 [0, 0, 5] = [0, 0, 6] := by decide
theorem cipherxInc128C5_vector_carry :
    cipherxInc128C5 [0, 0, 255] = [0, 1, 0] := by decide
theorem cipherxInc128C5_vector_wrap :
    cipherxInc128C5 [255, 255] = [0, 0] := by decide

theorem cipherxIncRevC5_bytes (rev : List Nat) :
    ∀ carry, bytesOk (cipherxIncRevC5 rev carry) := by
  induction rev with
  | nil => intro carry; exact bytesOk_nil
  | cons b rest ih =>
      intro carry
      simp only [cipherxIncRevC5]
      apply bytesOk_cons (Nat.mod_lt _ (by decide))
      exact ih _

theorem cipherxInc128C5_bytes (counter : List Nat) :
    bytesOk (cipherxInc128C5 counter) := by
  unfold cipherxInc128C5
  have h := cipherxIncRevC5_bytes counter.reverse 1
  -- reverse preserves bytesOk
  have hrev : bytesOk ((cipherxIncRevC5 counter.reverse 1).reverse) := by
    intro x hx
    rw [List.mem_reverse] at hx
    exact h x hx
  exact hrev

structure CipherxCtrStateC5 where
  counter : List Nat
  keyStream : List Nat
  position : Nat

def cipherxCtrStepC5 (E : List Nat → List Nat) (st : CipherxCtrStateC5) :
    Nat × CipherxCtrStateC5 :=
  let st1 :=
    if st.position ≥ st.keyStream.length then
      let block := E st.counter
      { counter := cipherxInc128C5 st.counter, keyStream := block, position := 0 }
    else st
  let keyByte := st1.keyStream.getD st1.position 0 &&& 255
  (keyByte, { st1 with position := st1.position + 1 })

def cipherxCtrCryptC5 (E : List Nat → List Nat) (st : CipherxCtrStateC5) :
    List Nat → List Nat × CipherxCtrStateC5
  | [] => ([], st)
  | b :: rest =>
      match cipherxCtrStepC5 E st with
      | (k, st1) =>
          let res := cipherxCtrCryptC5 E st1 rest
          (((b &&& 255) ^^^ k) :: res.1, res.2)

theorem cipherxCtrStepC5_key_lt (E : List Nat → List Nat) (st : CipherxCtrStateC5) :
    (cipherxCtrStepC5 E st).1 < 256 := by
  unfold cipherxCtrStepC5
  dsimp only
  split <;> exact cipherxAnd255LtC5 _

theorem cipherxCtrCryptC5_length (E : List Nat → List Nat) (st : CipherxCtrStateC5) :
    ∀ input : List Nat, (cipherxCtrCryptC5 E st input).1.length = input.length := by
  intro input
  induction input generalizing st with
  | nil => rfl
  | cons b rest ih =>
      rw [cipherxCtrCryptC5]
      cases h : cipherxCtrStepC5 E st with
      | mk k st1 =>
          simp only [h]
          simp only [List.length_cons]
          rw [ih st1]

theorem cipherxCtrCryptC5_bytes (E : List Nat → List Nat) (st : CipherxCtrStateC5) :
    ∀ input : List Nat, bytesOk input →
      bytesOk (cipherxCtrCryptC5 E st input).1 := by
  intro input
  induction input generalizing st with
  | nil => intro h; exact bytesOk_nil
  | cons b rest ih =>
      intro hin
      have hb : b < 256 := hin b (by simp)
      have hrest : bytesOk rest := by intro x hx; exact hin x (by simp [hx])
      rw [cipherxCtrCryptC5]
      cases h : cipherxCtrStepC5 E st with
      | mk k st1 =>
          simp only [h]
          have hk : k < 256 := by
            have hlt := cipherxCtrStepC5_key_lt E st
            rw [h] at hlt
            exact hlt
          apply bytesOk_cons
          · exact cipherxXorLt256C5 (b &&& 255) k (cipherxAnd255LtC5 b) hk
          · exact ih st1 hrest

theorem cipherxCtrCryptC5_state_independent (E : List Nat → List Nat)
    (st : CipherxCtrStateC5) :
    ∀ a b : List Nat, a.length = b.length →
      (cipherxCtrCryptC5 E st a).2 = (cipherxCtrCryptC5 E st b).2 := by
  intro a
  induction a generalizing st with
  | nil =>
      intro b h
      cases b with
      | nil => rfl
      | cons y ys => simp at h
  | cons x xs ih =>
      intro b h
      cases b with
      | nil => simp at h
      | cons y ys =>
          have hlen : xs.length = ys.length := by
            simp only [List.length_cons] at h
            omega
          rw [cipherxCtrCryptC5, cipherxCtrCryptC5]
          cases hstep : cipherxCtrStepC5 E st with
          | mk k st1 =>
              simp only [hstep]
              exact ih st1 ys hlen

theorem cipherxXorCancelMaskC5 (b k : Nat) (hb : b < 256) (hk : k < 256) :
    (((b ^^^ k) &&& 255) ^^^ k) = b := by
  have hx : (b ^^^ k) < 256 := cipherxXorLt256C5 b k hb hk
  rw [cipherxByteMaskIdC5 (b ^^^ k) hx]
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem cipherxCtrCryptC5_involutive (E : List Nat → List Nat)
    (st : CipherxCtrStateC5) :
    ∀ input : List Nat,
      (cipherxCtrCryptC5 E st (cipherxCtrCryptC5 E st input).1).1 =
        input.map (fun b => b &&& 255) := by
  intro input
  induction input generalizing st with
  | nil => rfl
  | cons b rest ih =>
      rw [cipherxCtrCryptC5]
      cases hstep : cipherxCtrStepC5 E st with
      | mk k st1 =>
          simp only [hstep]
          have hk : k < 256 := by
            have hlt := cipherxCtrStepC5_key_lt E st
            rw [hstep] at hlt
            exact hlt
          have hb : b &&& 255 < 256 := cipherxAnd255LtC5 b
          rw [cipherxCtrCryptC5]
          simp only [hstep]
          rw [ih st1]
          simp only [List.map_cons]
          congr 1
          exact cipherxXorCancelMaskC5 (b &&& 255) k hb hk

def cipherxCbcGateC5 (ivLen srcLen : Nat) : Bool :=
  decide (ivLen = 16) && decide (srcLen % 16 = 0)

theorem cipherxCbcGateC5_iff (ivLen srcLen : Nat) :
    cipherxCbcGateC5 ivLen srcLen = true ↔
      ivLen = 16 ∧ srcLen % 16 = 0 := by
  unfold cipherxCbcGateC5
  rw [Bool.and_eq_true]
  constructor
  · intro h
    rcases h with ⟨h1, h2⟩
    exact ⟨of_decide_eq_true h1, of_decide_eq_true h2⟩
  · intro h
    rcases h with ⟨h1, h2⟩
    exact ⟨decide_eq_true h1, decide_eq_true h2⟩

theorem cipherxCbcGateC5_bad_iv (ivLen srcLen : Nat) (h : ivLen ≠ 16) :
    cipherxCbcGateC5 ivLen srcLen = false := by
  unfold cipherxCbcGateC5
  have hd : decide (ivLen = 16) = false := by
    exact decide_eq_false h
  rw [hd]
  rfl

theorem cipherxCbcGateC5_bad_len (ivLen srcLen : Nat) (h : srcLen % 16 ≠ 0) :
    cipherxCbcGateC5 ivLen srcLen = false := by
  unfold cipherxCbcGateC5
  have hd : decide (srcLen % 16 = 0) = false := by
    exact decide_eq_false h
  rw [hd]
  simp

theorem cipherxCbcGateC5_ok (ivLen srcLen : Nat)
    (h1 : ivLen = 16) (h2 : srcLen % 16 = 0) :
    cipherxCbcGateC5 ivLen srcLen = true :=
  (cipherxCbcGateC5_iff ivLen srcLen).mpr ⟨h1, h2⟩

structure CipherxWriterC5 where
  closed : Bool
  hasErr : Bool

def cipherxWriterWriteC5 (w : CipherxWriterC5) (ioOk : Bool) :
    Option Bool × CipherxWriterC5 :=
  if w.closed then (none, { w with hasErr := true })
  else if ioOk then (some true, w)
  else (none, { w with hasErr := true })

def cipherxWriterCloseC5 (w : CipherxWriterC5) (ioOk : Bool) :
    Option Unit × CipherxWriterC5 :=
  if w.closed then (some (), w)
  else if ioOk then (some (), { w with closed := true })
  else (none, { w with closed := true, hasErr := true })

theorem cipherxWriterWriteC5_closed (w : CipherxWriterC5)
    (hw : w.closed = true) (ioOk : Bool) :
    (cipherxWriterWriteC5 w ioOk).1 = none ∧
      (cipherxWriterWriteC5 w ioOk).2.hasErr = true ∧
      (cipherxWriterWriteC5 w ioOk).2.closed = true := by
  unfold cipherxWriterWriteC5
  rw [if_pos hw]
  exact ⟨rfl, rfl, hw⟩

theorem cipherxWriterWriteC5_open_ok (w : CipherxWriterC5)
    (hw : w.closed = false) :
    (cipherxWriterWriteC5 w true).1 = some true ∧
      (cipherxWriterWriteC5 w true).2 = w := by
  unfold cipherxWriterWriteC5
  simp [hw]

theorem cipherxWriterWriteC5_open_fail (w : CipherxWriterC5)
    (hw : w.closed = false) :
    (cipherxWriterWriteC5 w false).1 = none ∧
      (cipherxWriterWriteC5 w false).2.hasErr = true := by
  unfold cipherxWriterWriteC5
  simp [hw]

theorem cipherxWriterWriteC5_after_close (w : CipherxWriterC5)
    (firstOk : Bool) (secondOk : Bool) :
    let w1 := (cipherxWriterWriteC5 w firstOk).2;
    (cipherxWriterWriteC5 w1 secondOk).2.closed = w.closed := by
  by_cases hc : w.closed = true
  · simp [cipherxWriterWriteC5, hc]
  · have hf : w.closed = false := by cases h : w.closed <;> simp_all
    cases firstOk <;> cases secondOk <;> simp [cipherxWriterWriteC5, hf]

theorem cipherxWriterCloseC5_closed (w : CipherxWriterC5) (ioOk : Bool) :
    (cipherxWriterCloseC5 w ioOk).2.closed = true := by
  by_cases hc : w.closed = true
  · simp [cipherxWriterCloseC5, hc]
  · have hf : w.closed = false := by cases h : w.closed <;> simp_all
    cases ioOk <;> simp [cipherxWriterCloseC5, hf]

theorem cipherxWriterCloseC5_already_closed (w : CipherxWriterC5)
    (hw : w.closed = true) (ioOk : Bool) :
    cipherxWriterCloseC5 w ioOk = (some (), w) := by
  unfold cipherxWriterCloseC5
  rw [if_pos hw]

theorem cipherxWriterCloseC5_idempotent (w : CipherxWriterC5) (ioOk : Bool) :
    cipherxWriterCloseC5 (cipherxWriterCloseC5 w ioOk).2 ioOk =
      (some (), (cipherxWriterCloseC5 w ioOk).2) := by
  rw [cipherxWriterCloseC5_already_closed _ (cipherxWriterCloseC5_closed w ioOk)]

theorem cipherxWriterCloseC5_open_fail (w : CipherxWriterC5)
    (hw : w.closed = false) :
    (cipherxWriterCloseC5 w false).1 = none ∧
      (cipherxWriterCloseC5 w false).2.closed = true ∧
      (cipherxWriterCloseC5 w false).2.hasErr = true := by
  unfold cipherxWriterCloseC5
  simp [hw]

/-! ## 10. ML-KEM (FIPS 203): parameters, Zetas/Gammas, encoding, NTT primitives -/

theorem c5GetDMapRange (n i : Nat) (f : Nat → Nat) :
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

theorem c5And255Lt (x : Nat) : (x &&& 255) < 256 := by
  rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem c5GetDLt {l : List Nat} {i : Nat} (h : i < l.length) :
    l.getD i 0 = l[i] := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
  rfl

def mlkemQ : Nat := 3329
def mlkemN : Nat := 256
def mlkemInv128 : Nat := 3303

def mlkemZetas : List Nat := [1, 1729, 2580, 3289, 2642, 630, 1897, 848, 1062, 1919, 193, 797, 2786, 3260, 569, 1746, 296, 2447, 1339, 1476, 3046, 56, 2240, 1333, 1426, 2094, 535, 2882, 2393, 2879, 1974, 821, 289, 331, 3253, 1756, 1197, 2304, 2277, 2055, 650, 1977, 2513, 632, 2865, 33, 1320, 1915, 2319, 1435, 807, 452, 1438, 2868, 1534, 2402, 2647, 2617, 1481, 648, 2474, 3110, 1227, 910, 17, 2761, 583, 2649, 1637, 723, 2288, 1100, 1409, 2662, 3281, 233, 756, 2156, 3015, 3050, 1703, 1651, 2789, 1789, 1847, 952, 1461, 2687, 939, 2308, 2437, 2388, 733, 2337, 268, 641, 1584, 2298, 2037, 3220, 375, 2549, 2090, 1645, 1063, 319, 2773, 757, 2099, 561, 2466, 2594, 2804, 1092, 403, 1026, 1143, 2150, 2775, 886, 1722, 1212, 1874, 1029, 2110, 2935, 885, 2154]

def mlkemGammas : List Nat := [17, 3312, 2761, 568, 583, 2746, 2649, 680, 1637, 1692, 723, 2606, 2288, 1041, 1100, 2229, 1409, 1920, 2662, 667, 3281, 48, 233, 3096, 756, 2573, 2156, 1173, 3015, 314, 3050, 279, 1703, 1626, 1651, 1678, 2789, 540, 1789, 1540, 1847, 1482, 952, 2377, 1461, 1868, 2687, 642, 939, 2390, 2308, 1021, 2437, 892, 2388, 941, 733, 2596, 2337, 992, 268, 3061, 641, 2688, 1584, 1745, 2298, 1031, 2037, 1292, 3220, 109, 375, 2954, 2549, 780, 2090, 1239, 1645, 1684, 1063, 2266, 319, 3010, 2773, 556, 757, 2572, 2099, 1230, 561, 2768, 2466, 863, 2594, 735, 2804, 525, 1092, 2237, 403, 2926, 1026, 2303, 1143, 2186, 2150, 1179, 2775, 554, 886, 2443, 1722, 1607, 1212, 2117, 1874, 1455, 1029, 2300, 2110, 1219, 2935, 394, 885, 2444, 2154, 1175]

theorem mlkemQ_eq : mlkemQ = 3329 := rfl
theorem mlkemN_eq : mlkemN = 256 := rfl
theorem mlkemQ_pos : 0 < mlkemQ := by decide
theorem mlkemQ_mod256 : mlkemQ % 256 = 1 := by decide
theorem mlkemQ_eq_13_mul_256_add_one : mlkemQ = 13 * 256 + 1 := by decide
theorem mlkemInv128_mul : (mlkemInv128 * 128) % mlkemQ = 1 := by decide
theorem mlkemZetas_length : mlkemZetas.length = 128 := by decide
theorem mlkemGammas_length : mlkemGammas.length = 128 := by decide

theorem mlkemZetas_all_lt_q : ∀ x ∈ mlkemZetas, x < mlkemQ := by
  have hall : listAllLt mlkemZetas mlkemQ = true := by decide
  exact listAllLt_forall_of_eq hall

theorem mlkemGammas_all_lt_q : ∀ x ∈ mlkemGammas, x < mlkemQ := by
  have hall : listAllLt mlkemGammas mlkemQ = true := by decide
  exact listAllLt_forall_of_eq hall

theorem mlkemZetas_first : mlkemZetas.getD 0 0 = 1 := by decide
theorem mlkemZetas_second : mlkemZetas.getD 1 0 = 1729 := by decide
theorem mlkemZetas_last : mlkemZetas.getD 127 0 = 2154 := by decide

theorem mlkemZeta_second_square :
    (mlkemZetas.getD 1 0 * mlkemZetas.getD 1 0) % mlkemQ = mlkemQ - 1 := by decide

theorem mlkemGammas_formula : ∀ i < 128,
    mlkemGammas.getD i 0 =
      (17 * (mlkemZetas.getD i 0 * mlkemZetas.getD i 0)) % mlkemQ := by
  have hall : (List.range 128).all (fun i =>
      decide (mlkemGammas.getD i 0 =
        (17 * (mlkemZetas.getD i 0 * mlkemZetas.getD i 0)) % mlkemQ)) = true := by decide
  intro i hi
  exact of_decide_eq_true (List.all_eq_true.mp hall i (List.mem_range.mpr hi))

def mlkemModAdd (a b : Nat) : Nat :=
  let s := a + b
  if mlkemQ ≤ s then s - mlkemQ else s

def mlkemModSub (a b : Nat) : Nat :=
  if a < b then a + mlkemQ - b else a - b

def mlkemModMul (a b : Nat) : Nat := (a * b) % mlkemQ

theorem mlkemModAdd_eq_mod {a b : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModAdd a b = (a + b) % mlkemQ := by
  unfold mlkemModAdd
  by_cases h : mlkemQ ≤ a + b
  · simp [h]
    rw [Nat.mod_eq_sub_mod h, Nat.mod_eq_of_lt]
    omega
  · simp [h]
    exact (Nat.mod_eq_of_lt (by omega)).symm

theorem mlkemModAdd_lt {a b : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModAdd a b < mlkemQ := by
  rw [mlkemModAdd_eq_mod ha hb]
  exact Nat.mod_lt _ mlkemQ_pos

theorem mlkemModSub_eq_mod {a b : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModSub a b = (a + mlkemQ - b) % mlkemQ := by
  unfold mlkemModSub
  by_cases h : a < b
  · simp [h]
    exact (Nat.mod_eq_of_lt (by omega)).symm
  · simp [h]
    have hsum : a + mlkemQ - b = (a - b) + mlkemQ := by omega
    rw [hsum, Nat.add_mod_right]
    exact (Nat.mod_eq_of_lt (by omega)).symm

theorem mlkemModSub_lt {a b : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModSub a b < mlkemQ := by
  rw [mlkemModSub_eq_mod ha hb]
  exact Nat.mod_lt _ mlkemQ_pos

theorem mlkemModMul_lt (a b : Nat) : mlkemModMul a b < mlkemQ :=
  Nat.mod_lt _ mlkemQ_pos

theorem mlkemModAdd_comm (a b : Nat) :
    mlkemModAdd a b = mlkemModAdd b a := by
  unfold mlkemModAdd
  rw [Nat.add_comm a b]

theorem mlkemModAdd_zero_left (a : Nat) (ha : a < mlkemQ) :
    mlkemModAdd 0 a = a := by
  rw [mlkemModAdd_eq_mod (by decide) ha]
  rw [Nat.zero_add, Nat.mod_eq_of_lt ha]

theorem mlkemModAdd_zero_right (a : Nat) (ha : a < mlkemQ) :
    mlkemModAdd a 0 = a := by
  rw [mlkemModAdd_comm, mlkemModAdd_zero_left a ha]

theorem mlkemModSub_self (a : Nat) (ha : a < mlkemQ) :
    mlkemModSub a a = 0 := by
  unfold mlkemModSub
  simp

theorem mlkemModSub_cancel {a b : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModAdd (mlkemModSub a b) b = a := by
  have hs := mlkemModSub_lt ha hb
  rw [mlkemModAdd_eq_mod hs hb, mlkemModSub_eq_mod ha hb]
  rw [Nat.mod_add_mod]
  have hsum : a + mlkemQ - b + b = a + mlkemQ := by omega
  rw [hsum, Nat.add_mod_right, Nat.mod_eq_of_lt ha]

theorem mlkemModMul_comm (a b : Nat) :
    mlkemModMul a b = mlkemModMul b a := by
  unfold mlkemModMul
  rw [Nat.mul_comm a b]

theorem mlkemModMul_zero_right (a : Nat) : mlkemModMul a 0 = 0 := by
  unfold mlkemModMul
  simp

theorem mlkemModMul_zero_left (b : Nat) : mlkemModMul 0 b = 0 := by
  rw [mlkemModMul_comm, mlkemModMul_zero_right]

theorem mlkemModMul_one_right (a : Nat) (ha : a < mlkemQ) :
    mlkemModMul a 1 = a := by
  unfold mlkemModMul
  rw [Nat.mul_one, Nat.mod_eq_of_lt ha]

theorem mlkemModMul_one_left (a : Nat) (ha : a < mlkemQ) :
    mlkemModMul 1 a = a := by
  rw [mlkemModMul_comm, mlkemModMul_one_right a ha]

theorem mlkemModAdd_mod (a b : Nat) :
    mlkemModAdd (a % mlkemQ) (b % mlkemQ) = (a + b) % mlkemQ := by
  have h1 := Nat.mod_lt a mlkemQ_pos
  have h2 := Nat.mod_lt b mlkemQ_pos
  rw [mlkemModAdd_eq_mod h1 h2, ← Nat.add_mod]

theorem mlkemModMul_mod_left (a b : Nat) :
    mlkemModMul (a % mlkemQ) b = mlkemModMul a b := by
  unfold mlkemModMul
  rw [Nat.mod_mul_mod]

theorem mlkemModMul_mod_right (a b : Nat) :
    mlkemModMul a (b % mlkemQ) = mlkemModMul a b := by
  rw [mlkemModMul_comm, mlkemModMul_mod_left, mlkemModMul_comm]

theorem mlkemModMul_mod_both (a b : Nat) :
    mlkemModMul (a % mlkemQ) (b % mlkemQ) = mlkemModMul a b := by
  rw [mlkemModMul_mod_left, mlkemModMul_mod_right]

def mlkemButterfly (a b z : Nat) : Nat × Nat :=
  let t := mlkemModMul z b
  (mlkemModAdd a t, mlkemModSub a t)

def mlkemButterflyInv (u v zInv : Nat) : Nat × Nat :=
  (mlkemModAdd u v, mlkemModMul zInv (mlkemModSub v u))

theorem mlkemButterfly_lt {a b z : Nat} (ha : a < mlkemQ) :
    (mlkemButterfly a b z).1 < mlkemQ ∧ (mlkemButterfly a b z).2 < mlkemQ := by
  unfold mlkemButterfly
  dsimp only
  have ht := mlkemModMul_lt z b
  exact ⟨mlkemModAdd_lt ha ht, mlkemModSub_lt ha ht⟩

def mlkemNttMul (f g : List Nat) : List Nat :=
  (List.range 256).map (fun j =>
    let i := j / 2
    let a0 := f.getD (2 * i) 0
    let a1 := f.getD (2 * i + 1) 0
    let b0 := g.getD (2 * i) 0
    let b1 := g.getD (2 * i + 1) 0
    let gamma := mlkemGammas.getD i 0
    if j % 2 = 0 then (a0 * b0 + a1 * b1 * gamma) % mlkemQ
    else (a0 * b1 + a1 * b0) % mlkemQ)

theorem mlkemNttMul_length (f g : List Nat) : (mlkemNttMul f g).length = 256 := by
  simp [mlkemNttMul]

theorem mlkemNttMul_getD (f g : List Nat) (j : Nat) (hj : j < 256) :
    (mlkemNttMul f g).getD j 0 =
      (let i := j / 2
       let a0 := f.getD (2 * i) 0
       let a1 := f.getD (2 * i + 1) 0
       let b0 := g.getD (2 * i) 0
       let b1 := g.getD (2 * i + 1) 0
       let gamma := mlkemGammas.getD i 0
       if j % 2 = 0 then (a0 * b0 + a1 * b1 * gamma) % mlkemQ
       else (a0 * b1 + a1 * b0) % mlkemQ) := by
  unfold mlkemNttMul
  rw [c5GetDMapRange]
  rw [if_pos hj]

theorem mlkemNttMul_all_lt_q (f g : List Nat) :
    ∀ x ∈ mlkemNttMul f g, x < mlkemQ := by
  intro x hx
  unfold mlkemNttMul at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨j, hj, rfl⟩
  dsimp only
  split <;> exact Nat.mod_lt _ mlkemQ_pos

theorem mlkemNttMul_comm (f g : List Nat) :
    mlkemNttMul f g = mlkemNttMul g f := by
  apply List.ext_getElem
  · rw [mlkemNttMul_length, mlkemNttMul_length]
  · intro j hj1 hj2
    have hj : j < 256 := by rw [mlkemNttMul_length] at hj1; exact hj1
    rw [← c5GetDLt hj1, ← c5GetDLt hj2]
    rw [mlkemNttMul_getD f g j hj, mlkemNttMul_getD g f j hj]
    dsimp only
    split
    · rw [Nat.mul_comm (f.getD (2 * (j / 2)) 0) (g.getD (2 * (j / 2)) 0),
          Nat.mul_comm (f.getD (2 * (j / 2) + 1) 0) (g.getD (2 * (j / 2) + 1) 0)]
    · rw [Nat.add_comm]
      rw [Nat.mul_comm (f.getD (2 * (j / 2) + 1) 0) (g.getD (2 * (j / 2)) 0),
          Nat.mul_comm (f.getD (2 * (j / 2)) 0) (g.getD (2 * (j / 2) + 1) 0)]

theorem mlkemNttMul_zero_right (f : List Nat) :
    mlkemNttMul f (List.replicate 256 0) =
      List.replicate 256 0 := by
  apply List.ext_getElem
  · rw [mlkemNttMul_length, List.length_replicate]
  · intro j hj1 hj2
    have hj : j < 256 := by rw [mlkemNttMul_length] at hj1; exact hj1
    have hrep : (List.replicate 256 0).length = 256 := by simp
    rw [← c5GetDLt hj1, ← c5GetDLt (by rw [hrep]; exact hj)]
    rw [mlkemNttMul_getD f _ j hj]
    dsimp only
    have hz : ∀ k, (List.replicate 256 0).getD k 0 = 0 := by
      intro k
      by_cases hk : k < 256
      · rw [List.getD_eq_getElem?_getD, List.getElem?_replicate, if_pos hk]; rfl
      · rw [List.getD_eq_getElem?_getD, List.getElem?_eq_none]
        · rfl
        · simp; omega
    rw [hz, hz, hz]
    split <;> simp

def mlkemCompress (x d : Nat) : Nat :=
  let quotient := ((x <<< d) + 1664) / mlkemQ
  quotient &&& (2 ^ d - 1)

def mlkemDecompress (y d : Nat) : Nat :=
  let dividend := y * mlkemQ
  let quotient := dividend >>> d
  quotient + ((dividend >>> (d - 1)) &&& 1)

theorem mlkemCompress_lt_pow (x d : Nat) : mlkemCompress x d < 2 ^ d := by
  unfold mlkemCompress
  dsimp only
  rw [Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos d)

theorem mlkemDecompress_bound_d4 (y : Nat) (hy : y < 2 ^ 4) :
    mlkemDecompress y 4 < mlkemQ := by
  have hall : (List.range (2 ^ 4)).all (fun y =>
      decide (mlkemDecompress y 4 < mlkemQ)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall y (List.mem_range.mpr hy))

theorem mlkemDecompress_bound_d5 (y : Nat) (hy : y < 2 ^ 5) :
    mlkemDecompress y 5 < mlkemQ := by
  have hall : (List.range (2 ^ 5)).all (fun y =>
      decide (mlkemDecompress y 5 < mlkemQ)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall y (List.mem_range.mpr hy))

theorem mlkemDecompress_bound_d10 (y : Nat) (hy : y < 2 ^ 10) :
    mlkemDecompress y 10 < mlkemQ := by
  have hall : (List.range (2 ^ 10)).all (fun y =>
      decide (mlkemDecompress y 10 < mlkemQ)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall y (List.mem_range.mpr hy))

theorem mlkemDecompress_bound_d11 (y : Nat) (hy : y < 2 ^ 11) :
    mlkemDecompress y 11 < mlkemQ := by
  have hall : (List.range (2 ^ 11)).all (fun y =>
      decide (mlkemDecompress y 11 < mlkemQ)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall y (List.mem_range.mpr hy))

theorem mlkemCompress_lt_256_d4 (x : Nat) : mlkemCompress x 4 < 256 := by
  have h := mlkemCompress_lt_pow x 4
  have h16 : (2 ^ 4 : Nat) = 16 := by decide
  rw [h16] at h; omega

theorem mlkemCompress_lt_256_d5 (x : Nat) : mlkemCompress x 5 < 256 := by
  have h := mlkemCompress_lt_pow x 5
  have h32 : (2 ^ 5 : Nat) = 32 := by decide
  rw [h32] at h; omega

def mlkemPolyEncode12 (f : List Nat) : List Nat := mldsaPackValues f 12

def mlkemPolyDecode12 (data : List Nat) (offset : Nat) : Option (List Nat) :=
  if offset + 384 > data.length then none
  else
    let vals := mldsaUnpackValues (data.drop offset) 0 256 12
    if listAllLt vals mlkemQ then some vals else none

theorem mlkemPolyEncode12_length (f : List Nat) (hf : f.length = 256) :
    (mlkemPolyEncode12 f).length = 384 := by
  unfold mlkemPolyEncode12
  rw [mldsaPackValues_length, hf]

-- Simpler byte-bound proof via induction on natBytes length.
theorem mldsaNatBytes_bytes (n count : Nat) : bytesOk (mldsaNatBytes n count) := by
  induction count generalizing n with
  | zero => exact bytesOk_nil
  | succ c ih =>
      rw [mldsaNatBytes.eq_def]
      apply bytesOk_cons (Nat.mod_lt _ (by decide))
      exact ih (n / 256)

theorem mlkemPolyEncode12_bytes' {f : List Nat} : bytesOk (mlkemPolyEncode12 f) := by
  intro x hx
  unfold mlkemPolyEncode12 mldsaPackValues at hx
  exact mldsaNatBytes_bytes (mldsaPackChunks f 12) _ x hx

theorem mlkemPolyDecode12_encode (f : List Nat) (hf : f.length = 256)
    (hq : listAllLt f mlkemQ = true) :
    mlkemPolyDecode12 (mlkemPolyEncode12 f) 0 = some f := by
  unfold mlkemPolyDecode12 mlkemPolyEncode12
  have hlen : (mldsaPackValues f 12).length = 384 := by
    rw [mldsaPackValues_length, hf]
  have hnot : ¬ (0 + 384 > (mldsaPackValues f 12).length) := by omega
  rw [if_neg hnot]
  have hvals : mldsaUnpackValues (mldsaPackValues f 12) 0 256 12 =
      f.map (fun v => v % 2 ^ 12) := by
    have h := mldsaUnpackValues_packValues f 12
    rw [hf] at h
    exact h
  rw [List.drop_zero, hvals]
  have hmod : f.map (fun v => v % 2 ^ 12) = f := by
    have hmap := List.map_congr_left (l := f)
      (f := fun v => v % 2 ^ 12) (g := id) (fun v hv => by
        have hvlt : v < mlkemQ := listAllLt_forall_of_eq hq v hv
        have hv3329 : v < 3329 := by simpa [mlkemQ] using hvlt
        have h4096 : (2 ^ 12 : Nat) = 4096 := by decide
        rw [h4096]
        exact Nat.mod_eq_of_lt (by omega))
    rw [hmap, List.map_id]
  rw [hmod]
  have hlt : listAllLt f mlkemQ = true := hq
  simp [hlt]

theorem mlkemPolyDecode12_length (data : List Nat) (offset : Nat) (out : List Nat)
    (h : mlkemPolyDecode12 data offset = some out) : out.length = 256 := by
  unfold mlkemPolyDecode12 at h
  dsimp only at h
  by_cases hshort : offset + 384 > data.length
  · simp [hshort] at h
  · rw [if_neg hshort] at h
    by_cases hlt : listAllLt (mldsaUnpackValues (data.drop offset) 0 256 12) mlkemQ = true
    · rw [if_pos hlt] at h
      simp only [Option.some.injEq] at h
      rw [← h]
      exact mldsaUnpackValues_length _ _ _ _
    · simp [hlt] at h

theorem mlkemPolyDecode12_all_lt_q (data : List Nat) (offset : Nat) (out : List Nat)
    (h : mlkemPolyDecode12 data offset = some out) :
    ∀ x ∈ out, x < mlkemQ := by
  unfold mlkemPolyDecode12 at h
  dsimp only at h
  by_cases hshort : offset + 384 > data.length
  · simp [hshort] at h
  · rw [if_neg hshort] at h
    by_cases hlt : listAllLt (mldsaUnpackValues (data.drop offset) 0 256 12) mlkemQ = true
    · rw [if_pos hlt] at h
      simp only [Option.some.injEq] at h
      rw [← h]
      intro x hx
      exact listAllLt_forall_of_eq hlt x hx
    · simp [hlt] at h

theorem mlkemPolyDecode12_rejects_short (data : List Nat) (offset : Nat)
    (h : data.length < offset + 384) :
    mlkemPolyDecode12 data offset = none := by
  unfold mlkemPolyDecode12
  rw [if_pos (by omega)]

def mlkemCbdPair (byte : Nat) : Nat × Nat :=
  let b := byte &&& 255
  let b0 := b &&& 1
  let b1 := (b >>> 1) &&& 1
  let b2 := (b >>> 2) &&& 1
  let b3 := (b >>> 3) &&& 1
  let b4 := (b >>> 4) &&& 1
  let b5 := (b >>> 5) &&& 1
  let b6 := (b >>> 6) &&& 1
  let b7 := (b >>> 7) &&& 1
  (mlkemModSub (b0 + b1) (b2 + b3), mlkemModSub (b4 + b5) (b6 + b7))

theorem mlkemCbdPair_mod (byte : Nat) :
    mlkemCbdPair byte = mlkemCbdPair (byte % 256) := by
  unfold mlkemCbdPair
  have h1 : byte &&& 255 = byte % 256 := by
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
  have h2 : (byte % 256) &&& 255 = byte % 256 := by
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod, Nat.mod_mod]
  rw [h1, h2]

theorem mlkemCbdPair_bounds (byte : Nat) :
    (mlkemCbdPair byte).1 < mlkemQ ∧ (mlkemCbdPair byte).2 < mlkemQ ∧
    ((mlkemCbdPair byte).1 ≤ 2 ∨ mlkemQ - 2 ≤ (mlkemCbdPair byte).1) ∧
    ((mlkemCbdPair byte).2 ≤ 2 ∨ mlkemQ - 2 ≤ (mlkemCbdPair byte).2) := by
  have hall : (List.range 256).all (fun b =>
      decide (
        (mlkemCbdPair b).1 < mlkemQ ∧ (mlkemCbdPair b).2 < mlkemQ ∧
        ((mlkemCbdPair b).1 ≤ 2 ∨ mlkemQ - 2 ≤ (mlkemCbdPair b).1) ∧
        ((mlkemCbdPair b).2 ≤ 2 ∨ mlkemQ - 2 ≤ (mlkemCbdPair b).2))) = true := by decide
  have hb : byte % 256 < 256 := Nat.mod_lt _ (by decide)
  have h := List.all_eq_true.mp hall (byte % 256) (List.mem_range.mpr hb)
  rw [mlkemCbdPair_mod]
  exact of_decide_eq_true h

def mlkemSampleNttD1 (b0 b1 : Nat) : Nat :=
  (b0 &&& 255) ||| (((b1 &&& 255) &&& 15) <<< 8)

def mlkemSampleNttD2 (b1 b2 : Nat) : Nat :=
  ((b1 &&& 255) >>> 4) ||| ((b2 &&& 255) <<< 4)

theorem mlkemSampleNttD1_lt_4096 (b0 b1 : Nat) : mlkemSampleNttD1 b0 b1 < 4096 := by
  unfold mlkemSampleNttD1
  have h1 : (b0 &&& 255) < 2 ^ 12 := by
    have := c5And255Lt b0
    have h4096 : (2 ^ 12 : Nat) = 4096 := by decide
    omega
  have hlow : ((b1 &&& 255) &&& 15) < 16 := by
    rw [show (15 : Nat) = 2 ^ 4 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_lt _ (by decide)
  have h2 : (((b1 &&& 255) &&& 15) <<< 8) < 2 ^ 12 := by
    rw [Nat.shiftLeft_eq]
    have hm := Nat.mul_lt_mul_of_pos_right hlow (show 0 < 2 ^ 8 by decide)
    have hpow : (2 ^ 8 : Nat) * 16 = 4096 := by decide
    have h4096 : (2 ^ 12 : Nat) = 4096 := by decide
    omega
  have hor := Nat.or_lt_two_pow h1 h2
  exact hor

theorem mlkemSampleNttD2_lt_4096 (b1 b2 : Nat) : mlkemSampleNttD2 b1 b2 < 4096 := by
  unfold mlkemSampleNttD2
  have h1 : ((b1 &&& 255) >>> 4) < 2 ^ 12 := by
    rw [Nat.shiftRight_eq_div_pow]
    have h16 : (2 ^ 4 : Nat) = 16 := by decide
    rw [h16]
    have hlt : b1 &&& 255 < 256 := c5And255Lt b1
    have hdiv : (b1 &&& 255) / 16 < 16 := by
      rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 16)]
      omega
    have h4096 : (2 ^ 12 : Nat) = 4096 := by decide
    omega
  have h2 : ((b2 &&& 255) <<< 4) < 2 ^ 12 := by
    rw [Nat.shiftLeft_eq]
    have hlt : b2 &&& 255 < 256 := c5And255Lt b2
    have hm := Nat.mul_lt_mul_of_pos_right hlt (show 0 < 2 ^ 4 by decide)
    have h16 : (2 ^ 4 : Nat) = 16 := by decide
    have h4096 : (2 ^ 12 : Nat) = 4096 := by decide
    omega
  exact Nat.or_lt_two_pow h1 h2

theorem mlkemSampleNttD1_accept_lt_q {b0 b1 : Nat} (h : mlkemSampleNttD1 b0 b1 < mlkemQ) :
    mlkemSampleNttD1 b0 b1 < mlkemQ := h

theorem mlkemSampleNttD1_reject_ge_q {b0 b1 : Nat} (h : ¬ mlkemSampleNttD1 b0 b1 < mlkemQ) :
    mlkemQ ≤ mlkemSampleNttD1 b0 b1 := by omega

theorem mlkemSampleNttD2_accept_lt_q {b1 b2 : Nat} (h : mlkemSampleNttD2 b1 b2 < mlkemQ) :
    mlkemSampleNttD2 b1 b2 < mlkemQ := h

theorem mlkemSampleNttD2_reject_ge_q {b1 b2 : Nat} (h : ¬ mlkemSampleNttD2 b1 b2 < mlkemQ) :
    mlkemQ ≤ mlkemSampleNttD2 b1 b2 := by omega

/-! ### ML-DSA NTT-domain multiplication and butterfly primitives -/

def mldsaButterfly (a b z : Nat) : Nat × Nat :=
  let t := mldsaModMul z b
  (mldsaModAdd a t, mldsaModSub a t)

def mldsaNttMul (a b : List Nat) : List Nat :=
  (List.range 256).map (fun i => mldsaModMul (a.getD i 0) (b.getD i 0))

theorem mldsaNttMul_length (a b : List Nat) : (mldsaNttMul a b).length = 256 := by
  simp [mldsaNttMul]

theorem mldsaNttMul_getD (a b : List Nat) (i : Nat) (hi : i < 256) :
    (mldsaNttMul a b).getD i 0 = mldsaModMul (a.getD i 0) (b.getD i 0) := by
  unfold mldsaNttMul
  rw [c5GetDMapRange, if_pos hi]

theorem mldsaNttMul_all_lt_q (a b : List Nat) :
    ∀ x ∈ mldsaNttMul a b, x < mldsaQ := by
  intro x hx
  rw [mldsaNttMul, List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact mldsaModMul_lt _ _

theorem mldsaNttMul_comm (a b : List Nat) :
    mldsaNttMul a b = mldsaNttMul b a := by
  apply List.ext_getElem
  · rw [mldsaNttMul_length, mldsaNttMul_length]
  · intro i hi1 hi2
    have hi : i < 256 := by rw [mldsaNttMul_length] at hi1; exact hi1
    rw [← c5GetDLt hi1, ← c5GetDLt hi2]
    rw [mldsaNttMul_getD a b i hi, mldsaNttMul_getD b a i hi, mldsaModMul_comm]

theorem mldsaNttMul_zero_right (a : List Nat) :
    mldsaNttMul a (List.replicate 256 0) = List.replicate 256 0 := by
  apply List.ext_getElem
  · rw [mldsaNttMul_length, List.length_replicate]
  · intro i hi1 hi2
    have hi : i < 256 := by rw [mldsaNttMul_length] at hi1; exact hi1
    have hrep : (List.replicate 256 0).length = 256 := by simp
    rw [← c5GetDLt hi1, ← c5GetDLt (by rw [hrep]; exact hi)]
    rw [mldsaNttMul_getD a _ i hi]
    have hz : (List.replicate 256 0).getD i 0 = 0 := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_replicate, if_pos hi]; rfl
    rw [hz, mldsaModMul_zero_right]

theorem mldsaModMul_assoc (a b c : Nat) :
    mldsaModMul (mldsaModMul a b) c = mldsaModMul a (mldsaModMul b c) := by
  unfold mldsaModMul
  rw [Nat.mod_mul_mod, Nat.mul_assoc, ← Nat.mul_mod_mod]

theorem mldsaNttMul_assoc (a b c : List Nat) :
    mldsaNttMul (mldsaNttMul a b) c = mldsaNttMul a (mldsaNttMul b c) := by
  apply List.ext_getElem
  · rw [mldsaNttMul_length, mldsaNttMul_length]
  · intro i hi1 hi2
    have hi : i < 256 := by rw [mldsaNttMul_length] at hi1; exact hi1
    rw [← c5GetDLt hi1, ← c5GetDLt hi2]
    rw [mldsaNttMul_getD (mldsaNttMul a b) c i hi,
      mldsaNttMul_getD a (mldsaNttMul b c) i hi,
      mldsaNttMul_getD a b i hi,
      mldsaNttMul_getD b c i hi]
    exact mldsaModMul_assoc (a.getD i 0) (b.getD i 0) (c.getD i 0)

theorem mldsaButterfly_lt {a b z : Nat} (ha : a < mldsaQ) :
    (mldsaButterfly a b z).1 < mldsaQ ∧ (mldsaButterfly a b z).2 < mldsaQ := by
  unfold mldsaButterfly
  dsimp only
  have ht := mldsaModMul_lt z b
  exact ⟨mldsaModAdd_lt ha ht, mldsaModSub_lt ha ht⟩

/-! ### DSA/DER/cipherx supporting roundtrips -/

theorem c5And255EqMod (a : Nat) : a &&& 255 = a % 256 := by
  rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod]
theorem c5XorMod256 (a b : Nat) :
    (a ^^^ b) &&& 255 = (a % 256) ^^^ (b % 256) := by
  rw [c5And255EqMod]
  have h : (256 : Nat) = 2 ^ 8 := by decide
  rw [h, Nat.xor_mod_two_pow]

theorem c5XorCancelRight (a b : Nat) : (a ^^^ b) ^^^ b = a := by
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem c5XorCancelMask (x y : Nat) :
    ((((x ^^^ y) &&& 255) ^^^ y) &&& 255) = x &&& 255 := by
  rw [c5XorMod256, c5XorMod256]
  have h256 : (256 : Nat) = 2 ^ 8 := by decide
  have hx8 : x % 256 < 2 ^ 8 := by rw [← h256]; exact Nat.mod_lt _ (by decide)
  have hy8 : y % 256 < 2 ^ 8 := by rw [← h256]; exact Nat.mod_lt _ (by decide)
  have hab8 := Nat.xor_lt_two_pow hx8 hy8
  have hab : ((x % 256) ^^^ (y % 256)) < 256 := by rw [h256]; exact hab8
  rw [Nat.mod_eq_of_lt hab]
  rw [c5XorCancelRight, c5And255EqMod]

def cipherxXor16C5 (first second : List Nat) : List Nat :=
  (List.range 16).map (fun i =>
    ((first.getD i 0) ^^^ (second.getD i 0)) &&& 255)

theorem cipherxXor16C5_length (first second : List Nat) :
    (cipherxXor16C5 first second).length = 16 := by
  simp [cipherxXor16C5]

theorem cipherxXor16C5_bytes (first second : List Nat) :
    bytesOk (cipherxXor16C5 first second) := by
  intro x hx
  unfold cipherxXor16C5 at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  exact c5And255Lt _

theorem cipherxXor16C5_getD (first second : List Nat) (i : Nat) (hi : i < 16) :
    (cipherxXor16C5 first second).getD i 0 =
      ((first.getD i 0) ^^^ (second.getD i 0)) &&& 255 := by
  unfold cipherxXor16C5
  rw [c5GetDMapRange, if_pos hi]

theorem cipherxXor16C5_involutive (first second : List Nat)
    (h1 : first.length = 16) (h2 : second.length = 16) :
    cipherxXor16C5 (cipherxXor16C5 first second) second =
      (List.range 16).map (fun i => first.getD i 0 &&& 255) := by
  apply List.ext_getElem
  · rw [cipherxXor16C5_length, List.length_map, List.length_range]
  · intro i hi1 hi2
    have hi : i < 16 := by rw [cipherxXor16C5_length] at hi1; exact hi1
    rw [← c5GetDLt hi1, ← c5GetDLt hi2]
    rw [cipherxXor16C5_getD _ _ i hi, cipherxXor16C5_getD first second i hi]
    rw [c5GetDMapRange, if_pos hi]
    exact c5XorCancelMask (first.getD i 0) (second.getD i 0)

theorem cipherxXor16C5_cancel_blocks (block iv : List Nat)
    (hbLen : block.length = 16) (hb : bytesOk block)
    (hivLen : iv.length = 16) :
    cipherxXor16C5 (cipherxXor16C5 block iv) iv = block := by
  rw [cipherxXor16C5_involutive block iv hbLen hivLen]
  apply List.ext_getElem
  · rw [List.length_map, List.length_range, hbLen]
  · intro i hi1 hi2
    have hi : i < 16 := by rw [List.length_map, List.length_range] at hi1; exact hi1
    rw [← c5GetDLt hi1, ← c5GetDLt hi2]
    rw [c5GetDMapRange, if_pos hi]
    have hmem : block.getD i 0 ∈ block := by
      rw [c5GetDLt hi2]
      exact List.getElem_mem hi2
    have hlt : block.getD i 0 < 256 := hb _ hmem
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide, Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt hlt]

def cipherxCbcEncC5 (E : List Nat → List Nat) (iv : List Nat) :
    List (List Nat) → List (List Nat)
  | [] => []
  | b :: bs =>
      let c := E (cipherxXor16C5 b iv)
      c :: cipherxCbcEncC5 E c bs

def cipherxCbcDecC5 (D : List Nat → List Nat) (iv : List Nat) :
    List (List Nat) → List (List Nat)
  | [] => []
  | c :: cs =>
      let p := cipherxXor16C5 (D c) iv
      p :: cipherxCbcDecC5 D c cs

theorem cipherxCbcEncC5_length (E : List Nat → List Nat) (iv : List Nat)
    (blocks : List (List Nat)) :
    (cipherxCbcEncC5 E iv blocks).length = blocks.length := by
  induction blocks generalizing iv with
  | nil => rfl
  | cons b bs ih => simp [cipherxCbcEncC5, ih]

theorem cipherxCbcDecC5_length (D : List Nat → List Nat) (iv : List Nat)
    (blocks : List (List Nat)) :
    (cipherxCbcDecC5 D iv blocks).length = blocks.length := by
  induction blocks generalizing iv with
  | nil => rfl
  | cons b bs ih => simp [cipherxCbcDecC5, ih]

theorem cipherxCbcDecC5_encC5
    (E D : List Nat → List Nat) (blocks : List (List Nat))
    (iv : List Nat) (hivLen : iv.length = 16) (hivOk : bytesOk iv)
    (hblocks : ∀ b ∈ blocks, b.length = 16 ∧ bytesOk b)
    (hInv : ∀ x, x.length = 16 → bytesOk x → D (E x) = x)
    (hELen : ∀ x, x.length = 16 → (E x).length = 16)
    (hEOk : ∀ x, x.length = 16 → bytesOk (E x)) :
    cipherxCbcDecC5 D iv (cipherxCbcEncC5 E iv blocks) = blocks := by
  induction blocks generalizing iv with
  | nil => rfl
  | cons b bs ih =>
      have hb := hblocks b (by simp)
      have hbs : ∀ x ∈ bs, x.length = 16 ∧ bytesOk x := by
        intro x hx; exact hblocks x (by simp [hx])
      have hxLen : (cipherxXor16C5 b iv).length = 16 := cipherxXor16C5_length _ _
      have hxOk : bytesOk (cipherxXor16C5 b iv) := cipherxXor16C5_bytes _ _
      have hcLen : (E (cipherxXor16C5 b iv)).length = 16 := hELen _ hxLen
      have hcOk : bytesOk (E (cipherxXor16C5 b iv)) := hEOk _ hxLen
      have hdec : D (E (cipherxXor16C5 b iv)) = cipherxXor16C5 b iv :=
        hInv _ hxLen hxOk
      have hcancel : cipherxXor16C5 (D (E (cipherxXor16C5 b iv))) iv = b := by
        rw [hdec]
        exact cipherxXor16C5_cancel_blocks b iv hb.1 hb.2 hivLen
      have hrec := ih (E (cipherxXor16C5 b iv)) hcLen hcOk hbs
      simp only [cipherxCbcEncC5, cipherxCbcDecC5, hcancel, hrec]

-- ============================================================================
-- Section 11: Combined DER length roundtrip, ML-KEM/ML-DSA ring laws,
--             and butterfly inverse bounds
-- ============================================================================

theorem ecdsaDerDecodeLength_roundtrip (n : Nat) (hn : n < 65536) :
    ∀ rest, ecdsaDerDecodeLengthModel (ecdsaDerLengthModel n ++ rest) = some (n, rest) := by
  intro rest
  by_cases h1 : n < 128
  · exact ecdsaDerLengthDecode_short n h1 rest
  · by_cases h2 : n < 256
    · exact ecdsaDerLengthDecode_medium n (by omega) h2 rest
    · exact ecdsaDerLengthDecode_long n (by omega) hn rest

theorem mldsaModAdd_assoc {a b c : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ)
    (hc : c < mldsaQ) :
    mldsaModAdd (mldsaModAdd a b) c = mldsaModAdd a (mldsaModAdd b c) := by
  have hab : mldsaModAdd a b < mldsaQ := mldsaModAdd_lt ha hb
  have hbc : mldsaModAdd b c < mldsaQ := mldsaModAdd_lt hb hc
  rw [mldsaModAdd_eq_mod hab hc, mldsaModAdd_eq_mod ha hbc]
  rw [mldsaModAdd_eq_mod ha hb, mldsaModAdd_eq_mod hb hc]
  have h1 : ((a + b) % mldsaQ + c) % mldsaQ = (a + b + c) % mldsaQ :=
    Nat.mod_add_mod (a + b) mldsaQ c
  have h2 : (a + (b + c) % mldsaQ) % mldsaQ = (a + (b + c)) % mldsaQ :=
    Nat.add_mod_mod a (b + c) mldsaQ
  rw [h1, h2, Nat.add_assoc]

theorem mldsaModMul_mod_both (a b : Nat) :
    mldsaModMul (a % mldsaQ) (b % mldsaQ) = mldsaModMul a b := by
  rw [mldsaModMul_mod_left, mldsaModMul_mod_right]

theorem mldsaModMul_add_left {a b c : Nat} (hb : b < mldsaQ) (hc : c < mldsaQ) :
    mldsaModMul a (mldsaModAdd b c) =
      mldsaModAdd (mldsaModMul a b) (mldsaModMul a c) := by
  have hbc : mldsaModAdd b c < mldsaQ := mldsaModAdd_lt hb hc
  have hbm := mldsaModMul_lt a b
  have hcm := mldsaModMul_lt a c
  rw [mldsaModAdd_eq_mod hbm hcm]
  unfold mldsaModMul
  rw [mldsaModAdd_eq_mod hb hc]
  have h1 : (a * ((b + c) % mldsaQ)) % mldsaQ = (a * (b + c)) % mldsaQ :=
    Nat.mul_mod_mod a (b + c) mldsaQ
  have h2 : (a * (b + c)) % mldsaQ = (a * b + a * c) % mldsaQ := by rw [Nat.mul_add]
  have h3 : (a * b + a * c) % mldsaQ =
      (a * b % mldsaQ + a * c % mldsaQ) % mldsaQ :=
    Nat.add_mod (a * b) (a * c) mldsaQ
  rw [h1, h2, h3]

theorem mldsaModMul_add_right {a b c : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModMul (mldsaModAdd a b) c =
      mldsaModAdd (mldsaModMul a c) (mldsaModMul b c) := by
  have hmac := mldsaModMul_lt a c
  have hmbc := mldsaModMul_lt b c
  rw [mldsaModAdd_eq_mod hmac hmbc]
  unfold mldsaModMul
  rw [mldsaModAdd_eq_mod ha hb]
  have h1 : ((a + b) % mldsaQ * c) % mldsaQ = ((a + b) * c) % mldsaQ :=
    Nat.mod_mul_mod (a + b) c mldsaQ
  have h2 : ((a + b) * c) % mldsaQ = (a * c + b * c) % mldsaQ := by rw [Nat.add_mul]
  have h3 : (a * c + b * c) % mldsaQ =
      (a * c % mldsaQ + b * c % mldsaQ) % mldsaQ :=
    Nat.add_mod (a * c) (b * c) mldsaQ
  rw [h1, h2, h3]

theorem mlkemModAdd_assoc {a b c : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ)
    (hc : c < mlkemQ) :
    mlkemModAdd (mlkemModAdd a b) c = mlkemModAdd a (mlkemModAdd b c) := by
  have hab : mlkemModAdd a b < mlkemQ := mlkemModAdd_lt ha hb
  have hbc : mlkemModAdd b c < mlkemQ := mlkemModAdd_lt hb hc
  rw [mlkemModAdd_eq_mod hab hc, mlkemModAdd_eq_mod ha hbc]
  rw [mlkemModAdd_eq_mod ha hb, mlkemModAdd_eq_mod hb hc]
  have h1 : ((a + b) % mlkemQ + c) % mlkemQ = (a + b + c) % mlkemQ :=
    Nat.mod_add_mod (a + b) mlkemQ c
  have h2 : (a + (b + c) % mlkemQ) % mlkemQ = (a + (b + c)) % mlkemQ :=
    Nat.add_mod_mod a (b + c) mlkemQ
  rw [h1, h2, Nat.add_assoc]

theorem mlkemModMul_assoc (a b c : Nat) :
    mlkemModMul (mlkemModMul a b) c = mlkemModMul a (mlkemModMul b c) := by
  unfold mlkemModMul
  have h1 : ((a * b) % mlkemQ * c) % mlkemQ = (a * b * c) % mlkemQ :=
    Nat.mod_mul_mod (a * b) c mlkemQ
  have h2 : (a * (b * c % mlkemQ)) % mlkemQ = (a * (b * c)) % mlkemQ :=
    Nat.mul_mod_mod a (b * c) mlkemQ
  rw [h1, h2, Nat.mul_assoc]

theorem mlkemModMul_add_left {a b c : Nat} (hb : b < mlkemQ) (hc : c < mlkemQ) :
    mlkemModMul a (mlkemModAdd b c) =
      mlkemModAdd (mlkemModMul a b) (mlkemModMul a c) := by
  have hbm := mlkemModMul_lt a b
  have hcm := mlkemModMul_lt a c
  rw [mlkemModAdd_eq_mod hbm hcm]
  unfold mlkemModMul
  rw [mlkemModAdd_eq_mod hb hc]
  have h1 : (a * ((b + c) % mlkemQ)) % mlkemQ = (a * (b + c)) % mlkemQ :=
    Nat.mul_mod_mod a (b + c) mlkemQ
  have h2 : (a * (b + c)) % mlkemQ = (a * b + a * c) % mlkemQ := by rw [Nat.mul_add]
  have h3 : (a * b + a * c) % mlkemQ =
      (a * b % mlkemQ + a * c % mlkemQ) % mlkemQ :=
    Nat.add_mod (a * b) (a * c) mlkemQ
  rw [h1, h2, h3]

theorem mlkemModMul_add_right {a b c : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModMul (mlkemModAdd a b) c =
      mlkemModAdd (mlkemModMul a c) (mlkemModMul b c) := by
  have hmac := mlkemModMul_lt a c
  have hmbc := mlkemModMul_lt b c
  rw [mlkemModAdd_eq_mod hmac hmbc]
  unfold mlkemModMul
  rw [mlkemModAdd_eq_mod ha hb]
  have h1 : ((a + b) % mlkemQ * c) % mlkemQ = ((a + b) * c) % mlkemQ :=
    Nat.mod_mul_mod (a + b) c mlkemQ
  have h2 : ((a + b) * c) % mlkemQ = (a * c + b * c) % mlkemQ := by rw [Nat.add_mul]
  have h3 : (a * c + b * c) % mlkemQ =
      (a * c % mlkemQ + b * c % mlkemQ) % mlkemQ :=
    Nat.add_mod (a * c) (b * c) mlkemQ
  rw [h1, h2, h3]

theorem mldsaNttMul_zero_left (b : List Nat) :
    mldsaNttMul (List.replicate 256 0) b = List.replicate 256 0 := by
  rw [mldsaNttMul_comm]
  exact mldsaNttMul_zero_right b

theorem mlkemButterflyInv_lt {u v zInv : Nat} (hu : u < mlkemQ) (hv : v < mlkemQ) :
    (mlkemButterflyInv u v zInv).1 < mlkemQ ∧
      (mlkemButterflyInv u v zInv).2 < mlkemQ := by
  unfold mlkemButterflyInv
  dsimp only
  have hsub : mlkemModSub v u < mlkemQ := mlkemModSub_lt hv hu
  exact ⟨mlkemModAdd_lt hu hv, mlkemModMul_lt zInv _⟩

theorem mlkemButterfly_zero_b {a z : Nat} (ha : a < mlkemQ) :
    mlkemButterfly a 0 z = (a, a) := by
  unfold mlkemButterfly
  dsimp only
  rw [mlkemModMul_zero_right]
  apply Prod.ext
  · rw [mlkemModAdd_eq_mod ha (by decide : 0 < mlkemQ)]
    simp [Nat.mod_eq_of_lt ha]
  · rw [mlkemModSub_eq_mod ha (by decide : 0 < mlkemQ)]
    have h1 : (a + mlkemQ - 0) % mlkemQ = (a + mlkemQ) % mlkemQ := by
      rw [Nat.sub_zero]
    rw [h1, Nat.add_mod_right, Nat.mod_eq_of_lt ha]

theorem mlkemButterflyInv_zero_b {a zInv : Nat} (ha : a < mlkemQ) :
    mlkemButterflyInv a a zInv = (mlkemModAdd a a, 0) := by
  unfold mlkemButterflyInv
  have hsub : mlkemModSub a a = 0 := mlkemModSub_self a ha
  rw [hsub, mlkemModMul_zero_right]

-- ============================================================================
-- Section 12: Deepening pass 2 - NTT loop equivalence, algebraic sign/verify,
-- DER sequences, limb carry/normalize, and extended-coordinate laws
-- ============================================================================

/-! ### 12.1 ML-KEM: general butterfly inverse and full 7-layer NTT/inverse -/

theorem mlkemModSub_zero_right (a : Nat) : mlkemModSub a 0 = a := by
  unfold mlkemModSub
  simp

theorem mlkemModSub_eq_add_neg {a b : Nat} (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModSub a b = mlkemModAdd a (mlkemModSub 0 b) := by
  by_cases hb0 : b = 0
  · subst b
    rw [mlkemModSub_zero_right a, mlkemModSub_zero_right 0, mlkemModAdd_zero_right a ha]
  · have hbpos : 0 < b := by omega
    have h0b : mlkemModSub 0 b = mlkemQ - b := by
      unfold mlkemModSub
      simp [hbpos]
    rw [h0b]
    unfold mlkemModSub mlkemModAdd
    dsimp only
    by_cases hab : a < b
    · rw [if_pos hab]
      have hnot : ¬ mlkemQ ≤ a + (mlkemQ - b) := by omega
      rw [if_neg hnot]
      omega
    · rw [if_neg hab]
      have hqle : mlkemQ ≤ a + (mlkemQ - b) := by omega
      rw [if_pos hqle]
      omega

theorem mlkemModMul_two (a : Nat) (ha : a < mlkemQ) :
    mlkemModMul 2 a = if 2 * a < mlkemQ then 2 * a else 2 * a - mlkemQ := by
  unfold mlkemModMul
  by_cases h : 2 * a < mlkemQ
  · rw [if_pos h, Nat.mod_eq_of_lt h]
  · rw [if_neg h]
    have hge : 2 * a ≥ mlkemQ := by omega
    rw [Nat.mod_eq_sub_mod hge]
    rw [Nat.mod_eq_of_lt]
    omega

theorem mlkemModSub_zero_eq_neg_mul (v : Nat) (hv : v < mlkemQ) :
    mlkemModSub 0 v = mlkemModMul (mlkemQ - 1) v := by
  unfold mlkemModSub mlkemModMul
  by_cases h0 : 0 < v
  · rw [if_pos h0]
    have hsplit : (mlkemQ - 1) * v = (mlkemQ - v) + mlkemQ * (v - 1) := by
      have hq : mlkemQ = 3329 := rfl
      rw [hq]
      omega
    rw [hsplit, Nat.add_mul_mod_self_left]
    rw [Nat.mod_eq_of_lt (by omega : mlkemQ - v < mlkemQ)]
    omega
  · have hv0 : v = 0 := by omega
    subst hv0
    simp

theorem mlkemModAdd_sub_cancel_pair {a t : Nat} (ha : a < mlkemQ) (ht : t < mlkemQ) :
    mlkemModAdd (mlkemModAdd a t) (mlkemModSub a t) = mlkemModMul 2 a := by
  rw [mlkemModMul_two a ha]
  by_cases h2 : 2 * a < mlkemQ
  · rw [if_pos h2]
    unfold mlkemModAdd mlkemModSub
    dsimp only
    split <;> split <;> split <;> omega
  · rw [if_neg h2]
    unfold mlkemModAdd mlkemModSub
    dsimp only
    split <;> split <;> split <;> omega

theorem mlkemModMul_sub_pair {a b z zInv : Nat}
    (ha : a < mlkemQ) (hb : b < mlkemQ)
    (hpair : (z * zInv) % mlkemQ = mlkemQ - 1) :
    mlkemModMul zInv (mlkemModSub (mlkemModSub a (mlkemModMul z b))
      (mlkemModAdd a (mlkemModMul z b))) = mlkemModMul 2 b := by
  have ht : mlkemModMul z b < mlkemQ := mlkemModMul_lt z b
  have h1 : mlkemModSub (mlkemModSub a (mlkemModMul z b))
      (mlkemModAdd a (mlkemModMul z b)) =
      mlkemModSub 0 (mlkemModAdd (mlkemModMul z b) (mlkemModMul z b)) := by
    unfold mlkemModSub mlkemModAdd
    dsimp only
    split <;> split <;> split <;> split <;> split <;> omega
  rw [h1]
  have hv : mlkemModAdd (mlkemModMul z b) (mlkemModMul z b) < mlkemQ :=
    mlkemModAdd_lt ht ht
  rw [mlkemModSub_zero_eq_neg_mul _ hv]
  have hself : mlkemModAdd (mlkemModMul z b) (mlkemModMul z b) =
      mlkemModMul 2 (mlkemModMul z b) := by
    rw [mlkemModAdd_eq_mod ht ht]
    unfold mlkemModMul
    congr 1
    omega
  rw [hself]
  have hA : ∀ X, mlkemModMul zInv (mlkemModMul (mlkemQ - 1) X) =
      mlkemModMul (mlkemQ - 1) (mlkemModMul zInv X) := by
    intro X
    rw [← mlkemModMul_assoc, mlkemModMul_comm zInv (mlkemQ - 1), mlkemModMul_assoc]
  rw [hA]
  have hB : mlkemModMul zInv (mlkemModMul 2 (mlkemModMul z b)) =
      mlkemModMul 2 (mlkemModMul (mlkemModMul zInv z) b) := by
    rw [← mlkemModMul_assoc, mlkemModMul_comm zInv 2, mlkemModMul_assoc,
      mlkemModMul_assoc]
  rw [hB]
  have hziz : mlkemModMul zInv z = (z * zInv) % mlkemQ := by
    unfold mlkemModMul
    rw [Nat.mul_comm zInv z]
  rw [hziz, hpair]
  have hC : mlkemModMul (mlkemQ - 1)
      (mlkemModMul 2 (mlkemModMul (mlkemQ - 1) b)) =
      mlkemModMul 2 (mlkemModMul (mlkemModMul (mlkemQ - 1) (mlkemQ - 1)) b) := by
    rw [← mlkemModMul_assoc, mlkemModMul_comm (mlkemQ - 1) 2, mlkemModMul_assoc,
      mlkemModMul_assoc]
  rw [hC]
  have hsq : mlkemModMul (mlkemQ - 1) (mlkemQ - 1) = 1 := by
    unfold mlkemModMul
    decide
  rw [hsq, mlkemModMul_one_left b hb]

theorem mlkemButterflyInv_butterfly (a b z zInv : Nat)
    (ha : a < mlkemQ) (hb : b < mlkemQ) (hzi : zInv < mlkemQ)
    (hpair : (z * zInv) % mlkemQ = mlkemQ - 1) :
    mlkemButterflyInv (mlkemButterfly a b z).1 (mlkemButterfly a b z).2 zInv =
      (mlkemModMul 2 a, mlkemModMul 2 b) := by
  have ht : mlkemModMul z b < mlkemQ := mlkemModMul_lt z b
  apply Prod.ext
  · unfold mlkemButterfly mlkemButterflyInv
    dsimp only
    exact mlkemModAdd_sub_cancel_pair ha ht
  · unfold mlkemButterfly mlkemButterflyInv
    dsimp only
    exact mlkemModMul_sub_pair ha hb hpair

theorem mlkemModNeg_scale (c b : Nat) (hb : b < mlkemQ) :
    mlkemModSub 0 (mlkemModMul c b) = mlkemModMul c (mlkemModSub 0 b) := by
  rw [mlkemModSub_zero_eq_neg_mul _ (mlkemModMul_lt c b),
    mlkemModSub_zero_eq_neg_mul b hb]
  rw [← mlkemModMul_assoc, mlkemModMul_comm (mlkemQ - 1) c, mlkemModMul_assoc]

theorem mlkemModSub_scale (c a b : Nat) (ha : a < mlkemQ) (hb : b < mlkemQ) :
    mlkemModSub (mlkemModMul c a) (mlkemModMul c b) =
      mlkemModMul c (mlkemModSub a b) := by
  have hca : mlkemModMul c a < mlkemQ := mlkemModMul_lt c a
  have hcb : mlkemModMul c b < mlkemQ := mlkemModMul_lt c b
  rw [mlkemModSub_eq_add_neg hca hcb, mlkemModNeg_scale c b hb,
    mlkemModSub_eq_add_neg ha hb]
  have hnegb : mlkemModSub 0 b < mlkemQ :=
    mlkemModSub_lt (by decide : 0 < mlkemQ) hb
  rw [mlkemModMul_add_left ha hnegb]

def mlkemButterflyLayer (L : Nat) (zetaAt : Nat → Nat) (f : List Nat) : List Nat :=
  (List.range 256).map (fun i =>
    if i % (2 * L) < L then
      (mlkemButterfly (f.getD i 0) (f.getD (i + L) 0)
        (zetaAt (i / (2 * L)))).1
    else
      (mlkemButterfly (f.getD (i - L) 0) (f.getD i 0)
        (zetaAt (i / (2 * L)))).2)

def mlkemButterflyInvLayer (L : Nat) (zetaInvAt : Nat → Nat)
    (f : List Nat) : List Nat :=
  (List.range 256).map (fun i =>
    if i % (2 * L) < L then
      (mlkemButterflyInv (f.getD i 0) (f.getD (i + L) 0)
        (zetaInvAt (i / (2 * L)))).1
    else
      (mlkemButterflyInv (f.getD (i - L) 0) (f.getD i 0)
        (zetaInvAt (i / (2 * L)))).2)

def mlkemZetaForward (L b : Nat) : Nat :=
  mlkemZetas.getD (128 / L + b) 0

def mlkemZetaInverse (L b : Nat) : Nat :=
  mlkemZetas.getD (2 * (128 / L) - 1 - b) 0

def mlkemNttLayers : List Nat := [128, 64, 32, 16, 8, 4, 2]

def mlkemNttLayer (L : Nat) (f : List Nat) : List Nat :=
  mlkemButterflyLayer L (fun b => mlkemZetaForward L b) f

def mlkemInvNttLayer (L : Nat) (f : List Nat) : List Nat :=
  mlkemButterflyInvLayer L (fun b => mlkemZetaInverse L b) f

theorem mlkemNttLayers_length : mlkemNttLayers.length = 7 := by decide

theorem mlkemLayerProps_of_mem {L : Nat} (hL : L ∈ mlkemNttLayers) :
    0 < L ∧ (256 / (2 * L)) * (2 * L) = 256 ∧
      ∀ b < 256 / (2 * L),
        (mlkemZetaForward L b * mlkemZetaInverse L b) % mlkemQ = mlkemQ - 1 ∧
        mlkemZetaForward L b < mlkemQ ∧ mlkemZetaInverse L b < mlkemQ := by
  have hall : (mlkemNttLayers.all (fun L =>
      decide (0 < L) &&
      decide ((256 / (2 * L)) * (2 * L) = 256) &&
      (List.range (256 / (2 * L))).all (fun b =>
        decide ((mlkemZetaForward L b * mlkemZetaInverse L b) % mlkemQ =
          mlkemQ - 1) &&
        decide (mlkemZetaForward L b < mlkemQ) &&
        decide (mlkemZetaInverse L b < mlkemQ)))) = true := by decide
  have hl := List.all_eq_true.mp hall L hL
  simp only [Bool.and_eq_true] at hl
  rcases hl with ⟨⟨hpos, hdiv⟩, hpairAll⟩
  refine ⟨of_decide_eq_true hpos, of_decide_eq_true hdiv, ?_⟩
  intro b hb
  have hb' := List.all_eq_true.mp hpairAll b (List.mem_range.mpr hb)
  simp only [Bool.and_eq_true] at hb'
  rcases hb' with ⟨⟨hprod, hlt1⟩, hlt2⟩
  exact ⟨of_decide_eq_true hprod, of_decide_eq_true hlt1, of_decide_eq_true hlt2⟩

theorem mlkemButterflyLayer_length (L : Nat) (zetaAt : Nat → Nat) (f : List Nat) :
    (mlkemButterflyLayer L zetaAt f).length = 256 := by
  simp [mlkemButterflyLayer]

theorem mlkemButterflyInvLayer_length (L : Nat) (zetaInvAt : Nat → Nat)
    (f : List Nat) :
    (mlkemButterflyInvLayer L zetaInvAt f).length = 256 := by
  simp [mlkemButterflyInvLayer]

theorem mlkemNttLayer_length (L : Nat) (f : List Nat) :
    (mlkemNttLayer L f).length = 256 := by
  unfold mlkemNttLayer
  exact mlkemButterflyLayer_length L (fun b => mlkemZetaForward L b) f

theorem mlkemInvNttLayer_length (L : Nat) (f : List Nat) :
    (mlkemInvNttLayer L f).length = 256 := by
  unfold mlkemInvNttLayer
  exact mlkemButterflyInvLayer_length L (fun b => mlkemZetaInverse L b) f

theorem mlkemNttLayer_getD (L : Nat) (f : List Nat) (i : Nat) (hi : i < 256) :
    (mlkemNttLayer L f).getD i 0 =
      if i % (2 * L) < L then
        (mlkemButterfly (f.getD i 0) (f.getD (i + L) 0)
          (mlkemZetaForward L (i / (2 * L)))).1
      else
        (mlkemButterfly (f.getD (i - L) 0) (f.getD i 0)
          (mlkemZetaForward L (i / (2 * L)))).2 := by
  unfold mlkemNttLayer mlkemButterflyLayer
  rw [c5GetDMapRange, if_pos hi]

theorem mlkemInvNttLayer_getD (L : Nat) (f : List Nat) (i : Nat) (hi : i < 256) :
    (mlkemInvNttLayer L f).getD i 0 =
      if i % (2 * L) < L then
        (mlkemButterflyInv (f.getD i 0) (f.getD (i + L) 0)
          (mlkemZetaInverse L (i / (2 * L)))).1
      else
        (mlkemButterflyInv (f.getD (i - L) 0) (f.getD i 0)
          (mlkemZetaInverse L (i / (2 * L)))).2 := by
  unfold mlkemInvNttLayer mlkemButterflyInvLayer
  rw [c5GetDMapRange, if_pos hi]

theorem c5GetDOfLt {l : List Nat} {i : Nat} (h : i < l.length) :
    l.getD i 0 = l[i] := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
  rfl

theorem c5ListEqOfGetD {a b : List Nat} (h : a.length = b.length)
    (hd : ∀ i < a.length, a.getD i 0 = b.getD i 0) : a = b := by
  apply List.ext_getElem?
  intro i
  by_cases hi : i < a.length
  · have hbi : i < b.length := by omega
    rw [List.getElem?_eq_getElem hi, List.getElem?_eq_getElem hbi]
    have hda : a[i] = a.getD i 0 := (c5GetDOfLt hi).symm
    have hdb : b[i] = b.getD i 0 := (c5GetDOfLt hbi).symm
    rw [hda, hdb, hd i hi]
  · have hbi : ¬ i < b.length := by omega
    rw [List.getElem?_eq_none (by omega), List.getElem?_eq_none (by omega)]

theorem c5GetDMapLt {f : List Nat} {g : Nat → Nat} {i : Nat}
    (hi : i < f.length) :
    (f.map g).getD i 0 = g (f.getD i 0) := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_map, List.getD_eq_getElem?_getD]
  rw [List.getElem?_eq_getElem hi]
  rfl

theorem c5GetDLtBound {f : List Nat} {bound : Nat} (hpos : 0 < bound)
    (hf : ∀ x ∈ f, x < bound) (i : Nat) : f.getD i 0 < bound := by
  induction f generalizing i with
  | nil => simpa using hpos
  | cons x xs ih =>
    cases i with
    | zero =>
      simp only [List.getD_cons_zero]
      exact hf x (by simp)
    | succ i =>
      simp only [List.getD_cons_succ]
      apply ih
      intro y hy
      exact hf y (by simp [hy])

theorem c5LayerBlockLt {L i : Nat} (hLpos : 0 < L)
    (hdiv : (256 / (2 * L)) * (2 * L) = 256) (hi : i < 256) :
    i / (2 * L) < 256 / (2 * L) := by
  have hd : 0 < 2 * L := by omega
  rw [Nat.div_lt_iff_lt_mul hd, hdiv]
  exact hi

theorem c5LayerAddLt {L i : Nat} (hLpos : 0 < L)
    (hdiv : (256 / (2 * L)) * (2 * L) = 256)
    (hi : i < 256) (hpos : i % (2 * L) < L) : i + L < 256 := by
  have hd : 0 < 2 * L := by omega
  have hb := c5LayerBlockLt hLpos hdiv hi
  have hrd : i % (2 * L) < 2 * L := Nat.mod_lt i hd
  have hiEq : i = (2 * L) * (i / (2 * L)) + i % (2 * L) :=
    (Nat.div_add_mod i (2 * L)).symm
  have hb1 : i / (2 * L) + 1 ≤ 256 / (2 * L) := by omega
  have hmul := Nat.mul_le_mul_left (2 * L) hb1
  rw [Nat.mul_add, Nat.mul_one] at hmul
  have hdiveq : (2 * L) * (256 / (2 * L)) = 256 := by
    rw [Nat.mul_comm]
    exact hdiv
  rw [hdiveq] at hmul
  omega

theorem c5LayerAddIndex {i L : Nat} (hL : 0 < L) (hpos : i % (2 * L) < L) :
    (i + L) / (2 * L) = i / (2 * L) ∧
      (i + L) % (2 * L) = i % (2 * L) + L := by
  have hd : 0 < 2 * L := by omega
  have hrd : i % (2 * L) < 2 * L := Nat.mod_lt i hd
  have hlt : i % (2 * L) + L < 2 * L := by omega
  have hdecomp : i + L = (i % (2 * L) + L) + (2 * L) * (i / (2 * L)) := by
    let b := i / (2 * L)
    let r := i % (2 * L)
    change i + L = (r + L) + (2 * L) * b
    have hi : i = (2 * L) * b + r := (Nat.div_add_mod i (2 * L)).symm
    omega
  constructor
  · rw [hdecomp, Nat.add_mul_div_left _ _ hd, Nat.div_eq_of_lt hlt, Nat.zero_add]
  · rw [hdecomp, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hlt]

theorem c5LayerSubIndex {i L : Nat} (hL : 0 < L) (hpos : ¬ i % (2 * L) < L) :
    (i - L) / (2 * L) = i / (2 * L) ∧
      (i - L) % (2 * L) = i % (2 * L) - L := by
  have hd : 0 < 2 * L := by omega
  have hrd : i % (2 * L) < 2 * L := Nat.mod_lt i hd
  have hge : L ≤ i % (2 * L) := by omega
  have hgei : L ≤ i := by
    let b := i / (2 * L)
    let r := i % (2 * L)
    change L ≤ i
    have hi : i = (2 * L) * b + r := (Nat.div_add_mod i (2 * L)).symm
    omega
  have hlt : i % (2 * L) - L < 2 * L := by omega
  have hdecomp : i - L = (i % (2 * L) - L) + (2 * L) * (i / (2 * L)) := by
    let b := i / (2 * L)
    let r := i % (2 * L)
    change i - L = (r - L) + (2 * L) * b
    have hi : i = (2 * L) * b + r := (Nat.div_add_mod i (2 * L)).symm
    omega
  constructor
  · rw [hdecomp, Nat.add_mul_div_left _ _ hd, Nat.div_eq_of_lt hlt, Nat.zero_add]
  · rw [hdecomp, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hlt]

theorem mlkemNttLayer_all_lt_q (L : Nat) (f : List Nat)
    (hlt : ∀ x ∈ f, x < mlkemQ) :
    ∀ x ∈ mlkemNttLayer L f, x < mlkemQ := by
  intro x hx
  unfold mlkemNttLayer mlkemButterflyLayer at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hiMem, rfl⟩
  have hi : i < 256 := List.mem_range.mp hiMem
  by_cases hpos : i % (2 * L) < L
  · simp only [hpos, if_true]
    exact (mlkemButterfly_lt (c5GetDLtBound (by decide) hlt i)).1
  · simp only [hpos, if_false]
    exact (mlkemButterfly_lt (c5GetDLtBound (by decide) hlt (i - L))).2

theorem mlkemInvNttLayer_nttLayer (L : Nat) (hL : L ∈ mlkemNttLayers)
    (f : List Nat) (hlen : f.length = 256) (hlt : ∀ x ∈ f, x < mlkemQ) :
    mlkemInvNttLayer L (mlkemNttLayer L f) =
      f.map (fun x => mlkemModMul 2 x) := by
  obtain ⟨hLpos, hLdiv, hpair⟩ := mlkemLayerProps_of_mem hL
  apply c5ListEqOfGetD
  · rw [mlkemInvNttLayer_length, List.length_map, hlen]
  · intro i hi
    rw [mlkemInvNttLayer_length] at hi
    have hi256 : i < 256 := hi
    have hMapGet : (f.map (fun x => mlkemModMul 2 x)).getD i 0 =
        mlkemModMul 2 (f.getD i 0) := by
      rw [c5GetDMapLt (f := f) (g := fun x => mlkemModMul 2 x) (i := i) (by omega)]
    rw [hMapGet]
    rw [mlkemInvNttLayer_getD L (mlkemNttLayer L f) i hi256]
    have hblock : i / (2 * L) < 256 / (2 * L) :=
      c5LayerBlockLt hLpos hLdiv hi256
    have hp := hpair (i / (2 * L)) hblock
    have ha : f.getD i 0 < mlkemQ := c5GetDLtBound (by decide) hlt i
    by_cases hpos : i % (2 * L) < L
    · rw [if_pos hpos]
      have hiL : i + L < 256 := c5LayerAddLt hLpos hLdiv hi256 hpos
      have hF_i := mlkemNttLayer_getD L f i hi256
      rw [if_pos hpos] at hF_i
      have hidx := c5LayerAddIndex (i := i) (L := L) hLpos hpos
      have hnot : ¬ (i + L) % (2 * L) < L := by
        rw [hidx.2]
        omega
      have hF_iL := mlkemNttLayer_getD L f (i + L) hiL
      rw [if_neg hnot, hidx.1] at hF_iL
      have hsubeq : i + L - L = i := by omega
      rw [hsubeq] at hF_iL
      rw [hF_i, hF_iL]
      have hb : f.getD (i + L) 0 < mlkemQ := c5GetDLtBound (by decide) hlt (i + L)
      have hzi : mlkemZetaInverse L (i / (2 * L)) < mlkemQ := hp.2.2
      have hinv := mlkemButterflyInv_butterfly (f.getD i 0) (f.getD (i + L) 0)
        (mlkemZetaForward L (i / (2 * L))) (mlkemZetaInverse L (i / (2 * L)))
        ha hb hzi hp.1
      exact congrArg Prod.fst hinv
    · rw [if_neg hpos]
      have hidx := c5LayerSubIndex (i := i) (L := L) hLpos hpos
      have hrd : i % (2 * L) < 2 * L := Nat.mod_lt i (by omega)
      have hge : L ≤ i % (2 * L) := by omega
      have hgei : L ≤ i := by
        have hiEq : i = (2 * L) * (i / (2 * L)) + i % (2 * L) :=
          (Nat.div_add_mod i (2 * L)).symm
        omega
      have hsubpos : (i - L) % (2 * L) < L := by
        rw [hidx.2]
        omega
      have hF_i := mlkemNttLayer_getD L f i hi256
      rw [if_neg hpos] at hF_i
      have hF_iSub := mlkemNttLayer_getD L f (i - L) (by omega)
      rw [if_pos hsubpos, hidx.1] at hF_iSub
      have haddsub : i - L + L = i := by omega
      rw [haddsub] at hF_iSub
      rw [hF_iSub, hF_i]
      have hb : f.getD i 0 < mlkemQ := ha
      have ha' : f.getD (i - L) 0 < mlkemQ :=
        c5GetDLtBound (by decide) hlt (i - L)
      have hzi : mlkemZetaInverse L (i / (2 * L)) < mlkemQ := hp.2.2
      have hinv := mlkemButterflyInv_butterfly (f.getD (i - L) 0) (f.getD i 0)
        (mlkemZetaForward L (i / (2 * L))) (mlkemZetaInverse L (i / (2 * L)))
        ha' hb hzi hp.1
      exact congrArg Prod.snd hinv

def mlkemScaleAll (c : Nat) (f : List Nat) : List Nat :=
  f.map (fun x => mlkemModMul c x)

theorem mlkemScaleAll_length (c : Nat) (f : List Nat) :
    (mlkemScaleAll c f).length = f.length := by
  simp [mlkemScaleAll]

theorem mlkemScaleAll_all_lt_q (c : Nat) (f : List Nat) :
    ∀ x ∈ mlkemScaleAll c f, x < mlkemQ := by
  intro x hx
  unfold mlkemScaleAll at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨y, hy, rfl⟩
  exact mlkemModMul_lt c y

theorem mlkemModMul_swap_left (a b c : Nat) :
    mlkemModMul a (mlkemModMul b c) = mlkemModMul b (mlkemModMul a c) := by
  rw [← mlkemModMul_assoc, mlkemModMul_comm a b, mlkemModMul_assoc]

theorem mlkemScaleAll_scale (c d : Nat) (f : List Nat) :
    mlkemScaleAll c (mlkemScaleAll d f) = mlkemScaleAll (c * d) f := by
  unfold mlkemScaleAll
  rw [List.map_map]
  apply List.map_congr_left
  intro x hx
  change mlkemModMul c (mlkemModMul d x) = mlkemModMul (c * d) x
  unfold mlkemModMul
  rw [Nat.mul_mod_mod, Nat.mul_assoc]

theorem mlkemInvNttLayer_scale (L c : Nat) (hL : L ∈ mlkemNttLayers)
    (f : List Nat) (hlen : f.length = 256) (hlt : ∀ x ∈ f, x < mlkemQ) :
    mlkemInvNttLayer L (mlkemScaleAll c f) =
      mlkemScaleAll c (mlkemInvNttLayer L f) := by
  obtain ⟨hLpos, hLdiv, hpair⟩ := mlkemLayerProps_of_mem hL
  have hsfLen : (mlkemScaleAll c f).length = 256 := by
    rw [mlkemScaleAll_length, hlen]
  apply c5ListEqOfGetD
  · rw [mlkemInvNttLayer_length, mlkemScaleAll_length, mlkemInvNttLayer_length]
  · intro i hi
    rw [mlkemInvNttLayer_length] at hi
    have hi256 : i < 256 := hi
    have hRGet : (mlkemScaleAll c (mlkemInvNttLayer L f)).getD i 0 =
        mlkemModMul c ((mlkemInvNttLayer L f).getD i 0) := by
      unfold mlkemScaleAll
      rw [c5GetDMapLt (f := mlkemInvNttLayer L f)
        (g := fun x => mlkemModMul c x) (i := i)]
      · rw [mlkemInvNttLayer_length]; exact hi256
    rw [hRGet, mlkemInvNttLayer_getD L (mlkemScaleAll c f) i hi256]
    have hblock : i / (2 * L) < 256 / (2 * L) :=
      c5LayerBlockLt hLpos hLdiv hi256
    have hp := hpair (i / (2 * L)) hblock
    by_cases hpos : i % (2 * L) < L
    · rw [if_pos hpos]
      have hiL : i + L < 256 := c5LayerAddLt hLpos hLdiv hi256 hpos
      have ha : f.getD i 0 < mlkemQ := c5GetDLtBound (by decide) hlt i
      have hb : f.getD (i + L) 0 < mlkemQ := c5GetDLtBound (by decide) hlt (i + L)
      have hsa : (mlkemScaleAll c f).getD i 0 = mlkemModMul c (f.getD i 0) := by
        unfold mlkemScaleAll
        rw [c5GetDMapLt (by omega : i < f.length)]
      have hsb : (mlkemScaleAll c f).getD (i + L) 0 =
          mlkemModMul c (f.getD (i + L) 0) := by
        unfold mlkemScaleAll
        rw [c5GetDMapLt (by omega : i + L < f.length)]
      rw [hsa, hsb]
      rw [mlkemInvNttLayer_getD L f i hi256, if_pos hpos]
      exact (mlkemModMul_add_left ha hb).symm
    · rw [if_neg hpos]
      have hidx := c5LayerSubIndex (i := i) (L := L) hLpos hpos
      have hrd : i % (2 * L) < 2 * L := Nat.mod_lt i (by omega)
      have hge : L ≤ i % (2 * L) := by omega
      have hgei : L ≤ i := by
        have hiEq : i = (2 * L) * (i / (2 * L)) + i % (2 * L) :=
          (Nat.div_add_mod i (2 * L)).symm
        omega
      have ha : f.getD (i - L) 0 < mlkemQ := c5GetDLtBound (by decide) hlt (i - L)
      have hb : f.getD i 0 < mlkemQ := c5GetDLtBound (by decide) hlt i
      have hsa : (mlkemScaleAll c f).getD (i - L) 0 =
          mlkemModMul c (f.getD (i - L) 0) := by
        unfold mlkemScaleAll
        rw [c5GetDMapLt (by omega : i - L < f.length)]
      have hsb : (mlkemScaleAll c f).getD i 0 = mlkemModMul c (f.getD i 0) := by
        unfold mlkemScaleAll
        rw [c5GetDMapLt (by omega : i < f.length)]
      rw [hsa, hsb]
      rw [mlkemInvNttLayer_getD L f i hi256, if_neg hpos]
      unfold mlkemButterflyInv
      dsimp only
      have hsubscale := mlkemModSub_scale c (f.getD i 0) (f.getD (i - L) 0) hb ha
      rw [hsubscale]
      rw [mlkemModMul_swap_left (mlkemZetaInverse L (i / (2 * L))) c]

def mlkemNttGo : List Nat → List Nat → List Nat
  | [], f => f
  | L :: Ls, f => mlkemNttGo Ls (mlkemNttLayer L f)

def mlkemInvNttGo : List Nat → List Nat → List Nat
  | [], f => f
  | L :: Ls, f => mlkemInvNttGo Ls (mlkemInvNttLayer L f)

theorem mlkemInvNttGo_append (a b : List Nat) (f : List Nat) :
    mlkemInvNttGo (a ++ b) f = mlkemInvNttGo b (mlkemInvNttGo a f) := by
  induction a generalizing f with
  | nil => rfl
  | cons L Ls ih =>
    simp only [List.cons_append, mlkemInvNttGo]
    exact ih (mlkemInvNttLayer L f)

theorem mlkemScaleAll_one (f : List Nat) (hlt : ∀ x ∈ f, x < mlkemQ) :
    mlkemScaleAll 1 f = f := by
  unfold mlkemScaleAll
  induction f with
  | nil => rfl
  | cons x xs ih =>
    have hx : x < mlkemQ := hlt x (by simp)
    have hxs : ∀ y ∈ xs, y < mlkemQ := by
      intro y hy
      exact hlt y (by simp [hy])
    have hx1 : mlkemModMul 1 x = x := mlkemModMul_one_left x hx
    simp only [List.map_cons, hx1, ih hxs]

theorem mlkemInvNttGo_reverse (layers : List Nat)
    (hvalid : ∀ L ∈ layers, L ∈ mlkemNttLayers)
    (f : List Nat) (hlen : f.length = 256) (hlt : ∀ x ∈ f, x < mlkemQ) :
    mlkemInvNttGo layers.reverse (mlkemNttGo layers f) =
      mlkemScaleAll (2 ^ layers.length) f := by
  induction layers generalizing f with
  | nil =>
    simp only [List.reverse_nil, mlkemNttGo, mlkemInvNttGo, List.length_nil, Nat.pow_zero]
    exact (mlkemScaleAll_one f hlt).symm
  | cons L Ls ih =>
    have hL : L ∈ mlkemNttLayers := hvalid L (by simp)
    have hvalidLs : ∀ x ∈ Ls, x ∈ mlkemNttLayers := by
      intro x hx
      exact hvalid x (by simp [hx])
    have hF : mlkemNttGo (L :: Ls) f =
        mlkemNttGo Ls (mlkemNttLayer L f) := rfl
    have hrev : (L :: Ls).reverse = Ls.reverse ++ [L] := by simp
    rw [hrev, mlkemInvNttGo_append, hF]
    have hLayerLen : (mlkemNttLayer L f).length = 256 := mlkemNttLayer_length L f
    have hLayerLt : ∀ x ∈ mlkemNttLayer L f, x < mlkemQ :=
      mlkemNttLayer_all_lt_q L f hlt
    have hIH := ih hvalidLs (mlkemNttLayer L f) hLayerLen hLayerLt
    change mlkemInvNttLayer L (mlkemInvNttGo Ls.reverse
      (mlkemNttGo Ls (mlkemNttLayer L f))) = mlkemScaleAll (2 ^ (L :: Ls).length) f
    rw [hIH]
    rw [mlkemInvNttLayer_scale L (2 ^ Ls.length) hL (mlkemNttLayer L f)
      hLayerLen hLayerLt]
    rw [mlkemInvNttLayer_nttLayer L hL f hlen hlt]
    change mlkemScaleAll (2 ^ Ls.length) (mlkemScaleAll 2 f) =
      mlkemScaleAll (2 ^ (L :: Ls).length) f
    rw [mlkemScaleAll_scale]
    rw [List.length_cons, Nat.pow_succ]

theorem mlkemScaleAll_one_mul_inv (f : List Nat) (hlt : ∀ x ∈ f, x < mlkemQ) :
    mlkemScaleAll (mlkemInv128 * 128) f = f := by
  have hprod : (mlkemInv128 * 128) % mlkemQ = 1 := mlkemInv128_mul
  have hmul : ∀ x < mlkemQ, mlkemModMul (mlkemInv128 * 128) x = x := by
    intro x hx
    unfold mlkemModMul
    rw [Nat.mul_mod, hprod, Nat.one_mul, Nat.mod_eq_of_lt hx, Nat.mod_eq_of_lt hx]
  unfold mlkemScaleAll
  induction f with
  | nil => rfl
  | cons x xs ih =>
    have hx : x < mlkemQ := hlt x (by simp)
    have hxs : ∀ y ∈ xs, y < mlkemQ := by
      intro y hy
      exact hlt y (by simp [hy])
    simp only [List.map_cons, hmul x hx, ih hxs]

def mlkemNtt (f : List Nat) : List Nat :=
  mlkemNttGo mlkemNttLayers f

def mlkemInvNttRaw (f : List Nat) : List Nat :=
  mlkemInvNttGo mlkemNttLayers.reverse f

def mlkemInvNtt (f : List Nat) : List Nat :=
  mlkemScaleAll mlkemInv128 (mlkemInvNttRaw f)

theorem mlkemNttGo_length_eq (layers : List Nat) (f : List Nat)
    (hlen : f.length = 256) :
    (mlkemNttGo layers f).length = 256 := by
  induction layers generalizing f with
  | nil => exact hlen
  | cons L Ls ih =>
    exact ih (mlkemNttLayer L f) (mlkemNttLayer_length L f)

theorem mlkemNtt_length (f : List Nat) : (mlkemNtt f).length = 256 := by
  unfold mlkemNtt
  have h := mlkemNttGo_length_eq mlkemNttLayers.tail (mlkemNttLayer 128 f)
    (mlkemNttLayer_length 128 f)
  exact h

theorem mlkemInvNtt_ntt (f : List Nat) (hlen : f.length = 256)
    (hlt : ∀ x ∈ f, x < mlkemQ) :
    mlkemInvNtt (mlkemNtt f) = f := by
  unfold mlkemInvNtt mlkemInvNttRaw mlkemNtt
  have h := mlkemInvNttGo_reverse mlkemNttLayers (fun L hL => hL) f hlen hlt
  rw [h]
  rw [mlkemNttLayers_length]
  change mlkemScaleAll mlkemInv128 (mlkemScaleAll (2 ^ 7) f) = f
  rw [show (2 : Nat) ^ 7 = 128 by decide]
  rw [mlkemScaleAll_scale]
  exact mlkemScaleAll_one_mul_inv f hlt

/-! ### 12.2 ML-DSA: butterfly inverse and full 8-layer NTT/inverse loop equivalence -/

def mldsaButterflyInv (u v zInv : Nat) : Nat × Nat :=
  (mldsaModAdd u v, mldsaModMul zInv (mldsaModSub v u))

theorem mldsaModSub_zero_right (a : Nat) : mldsaModSub a 0 = a := by
  unfold mldsaModSub
  simp

theorem mldsaModSub_eq_add_neg {a b : Nat} (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModSub a b = mldsaModAdd a (mldsaModSub 0 b) := by
  by_cases hb0 : b = 0
  · subst b
    rw [mldsaModSub_zero_right a, mldsaModSub_zero_right 0, mldsaModAdd_zero_right a ha]
  · have hbpos : 0 < b := by omega
    have h0b : mldsaModSub 0 b = mldsaQ - b := by
      unfold mldsaModSub
      simp [hbpos]
    rw [h0b]
    unfold mldsaModSub mldsaModAdd
    dsimp only
    by_cases hab : a < b
    · rw [if_pos hab]
      have hnot : ¬ mldsaQ ≤ a + (mldsaQ - b) := by omega
      rw [if_neg hnot]
      omega
    · rw [if_neg hab]
      have hqle : mldsaQ ≤ a + (mldsaQ - b) := by omega
      rw [if_pos hqle]
      omega

theorem mldsaModMul_two (a : Nat) (ha : a < mldsaQ) :
    mldsaModMul 2 a = if 2 * a < mldsaQ then 2 * a else 2 * a - mldsaQ := by
  unfold mldsaModMul
  by_cases h : 2 * a < mldsaQ
  · rw [if_pos h, Nat.mod_eq_of_lt h]
  · rw [if_neg h]
    have hge : 2 * a ≥ mldsaQ := by omega
    rw [Nat.mod_eq_sub_mod hge]
    rw [Nat.mod_eq_of_lt]
    omega

theorem mldsaModSub_zero_eq_neg_mul (v : Nat) (hv : v < mldsaQ) :
    mldsaModSub 0 v = mldsaModMul (mldsaQ - 1) v := by
  unfold mldsaModSub mldsaModMul
  by_cases h0 : 0 < v
  · rw [if_pos h0]
    have hsplit : (mldsaQ - 1) * v = (mldsaQ - v) + mldsaQ * (v - 1) := by
      have hq : mldsaQ = 8380417 := rfl
      rw [hq]
      omega
    rw [hsplit, Nat.add_mul_mod_self_left]
    rw [Nat.mod_eq_of_lt (by omega : mldsaQ - v < mldsaQ)]
    omega
  · have hv0 : v = 0 := by omega
    subst hv0
    simp

theorem mldsaModAdd_sub_cancel_pair {a t : Nat} (ha : a < mldsaQ) (ht : t < mldsaQ) :
    mldsaModAdd (mldsaModAdd a t) (mldsaModSub a t) = mldsaModMul 2 a := by
  rw [mldsaModMul_two a ha]
  by_cases h2 : 2 * a < mldsaQ
  · rw [if_pos h2]
    unfold mldsaModAdd mldsaModSub
    dsimp only
    split <;> split <;> split <;> omega
  · rw [if_neg h2]
    unfold mldsaModAdd mldsaModSub
    dsimp only
    split <;> split <;> split <;> omega

theorem mldsaModMul_sub_pair {a b z zInv : Nat}
    (ha : a < mldsaQ) (hb : b < mldsaQ)
    (hpair : (z * zInv) % mldsaQ = mldsaQ - 1) :
    mldsaModMul zInv (mldsaModSub (mldsaModSub a (mldsaModMul z b))
      (mldsaModAdd a (mldsaModMul z b))) = mldsaModMul 2 b := by
  have ht : mldsaModMul z b < mldsaQ := mldsaModMul_lt z b
  have h1 : mldsaModSub (mldsaModSub a (mldsaModMul z b))
      (mldsaModAdd a (mldsaModMul z b)) =
      mldsaModSub 0 (mldsaModAdd (mldsaModMul z b) (mldsaModMul z b)) := by
    unfold mldsaModSub mldsaModAdd
    dsimp only
    split <;> split <;> split <;> split <;> split <;> omega
  rw [h1]
  have hv : mldsaModAdd (mldsaModMul z b) (mldsaModMul z b) < mldsaQ :=
    mldsaModAdd_lt ht ht
  rw [mldsaModSub_zero_eq_neg_mul _ hv]
  have hself : mldsaModAdd (mldsaModMul z b) (mldsaModMul z b) =
      mldsaModMul 2 (mldsaModMul z b) := by
    rw [mldsaModAdd_eq_mod ht ht]
    unfold mldsaModMul
    congr 1
    omega
  rw [hself]
  have hA : ∀ X, mldsaModMul zInv (mldsaModMul (mldsaQ - 1) X) =
      mldsaModMul (mldsaQ - 1) (mldsaModMul zInv X) := by
    intro X
    rw [← mldsaModMul_assoc, mldsaModMul_comm zInv (mldsaQ - 1), mldsaModMul_assoc]
  rw [hA]
  have hB : mldsaModMul zInv (mldsaModMul 2 (mldsaModMul z b)) =
      mldsaModMul 2 (mldsaModMul (mldsaModMul zInv z) b) := by
    rw [← mldsaModMul_assoc, mldsaModMul_comm zInv 2, mldsaModMul_assoc,
      mldsaModMul_assoc]
  rw [hB]
  have hziz : mldsaModMul zInv z = (z * zInv) % mldsaQ := by
    unfold mldsaModMul
    rw [Nat.mul_comm zInv z]
  rw [hziz, hpair]
  have hC : mldsaModMul (mldsaQ - 1)
      (mldsaModMul 2 (mldsaModMul (mldsaQ - 1) b)) =
      mldsaModMul 2 (mldsaModMul (mldsaModMul (mldsaQ - 1) (mldsaQ - 1)) b) := by
    rw [← mldsaModMul_assoc, mldsaModMul_comm (mldsaQ - 1) 2, mldsaModMul_assoc,
      mldsaModMul_assoc]
  rw [hC]
  have hsq : mldsaModMul (mldsaQ - 1) (mldsaQ - 1) = 1 := by
    unfold mldsaModMul
    decide
  rw [hsq, mldsaModMul_one_left b hb]

theorem mldsaButterflyInv_butterfly (a b z zInv : Nat)
    (ha : a < mldsaQ) (hb : b < mldsaQ) (hzi : zInv < mldsaQ)
    (hpair : (z * zInv) % mldsaQ = mldsaQ - 1) :
    mldsaButterflyInv (mldsaButterfly a b z).1 (mldsaButterfly a b z).2 zInv =
      (mldsaModMul 2 a, mldsaModMul 2 b) := by
  have ht : mldsaModMul z b < mldsaQ := mldsaModMul_lt z b
  apply Prod.ext
  · unfold mldsaButterfly mldsaButterflyInv
    dsimp only
    exact mldsaModAdd_sub_cancel_pair ha ht
  · unfold mldsaButterfly mldsaButterflyInv
    dsimp only
    exact mldsaModMul_sub_pair ha hb hpair

theorem mldsaModNeg_scale (c b : Nat) (hb : b < mldsaQ) :
    mldsaModSub 0 (mldsaModMul c b) = mldsaModMul c (mldsaModSub 0 b) := by
  rw [mldsaModSub_zero_eq_neg_mul _ (mldsaModMul_lt c b),
    mldsaModSub_zero_eq_neg_mul b hb]
  rw [← mldsaModMul_assoc, mldsaModMul_comm (mldsaQ - 1) c, mldsaModMul_assoc]

theorem mldsaModSub_scale (c a b : Nat) (ha : a < mldsaQ) (hb : b < mldsaQ) :
    mldsaModSub (mldsaModMul c a) (mldsaModMul c b) =
      mldsaModMul c (mldsaModSub a b) := by
  have hca : mldsaModMul c a < mldsaQ := mldsaModMul_lt c a
  have hcb : mldsaModMul c b < mldsaQ := mldsaModMul_lt c b
  rw [mldsaModSub_eq_add_neg hca hcb, mldsaModNeg_scale c b hb,
    mldsaModSub_eq_add_neg ha hb]
  have hnegb : mldsaModSub 0 b < mldsaQ :=
    mldsaModSub_lt (by decide : 0 < mldsaQ) hb
  rw [mldsaModMul_add_left ha hnegb]

def mldsaButterflyLayer (L : Nat) (zetaAt : Nat → Nat) (f : List Nat) : List Nat :=
  (List.range 256).map (fun i =>
    if i % (2 * L) < L then
      (mldsaButterfly (f.getD i 0) (f.getD (i + L) 0)
        (zetaAt (i / (2 * L)))).1
    else
      (mldsaButterfly (f.getD (i - L) 0) (f.getD i 0)
        (zetaAt (i / (2 * L)))).2)

def mldsaButterflyInvLayer (L : Nat) (zetaInvAt : Nat → Nat)
    (f : List Nat) : List Nat :=
  (List.range 256).map (fun i =>
    if i % (2 * L) < L then
      (mldsaButterflyInv (f.getD i 0) (f.getD (i + L) 0)
        (zetaInvAt (i / (2 * L)))).1
    else
      (mldsaButterflyInv (f.getD (i - L) 0) (f.getD i 0)
        (zetaInvAt (i / (2 * L)))).2)

def mldsaZetaForward (L b : Nat) : Nat :=
  mldsaZetas.getD (128 / L + b) 0

def mldsaZetaInverse (L b : Nat) : Nat :=
  mldsaZetas.getD (2 * (128 / L) - 1 - b) 0

def mldsaNttLayers : List Nat := [128, 64, 32, 16, 8, 4, 2, 1]

def mldsaNttLayer (L : Nat) (f : List Nat) : List Nat :=
  mldsaButterflyLayer L (fun b => mldsaZetaForward L b) f

def mldsaInvNttLayer (L : Nat) (f : List Nat) : List Nat :=
  mldsaButterflyInvLayer L (fun b => mldsaZetaInverse L b) f

theorem mldsaNttLayers_length : mldsaNttLayers.length = 8 := by decide

theorem mldsaLayerProps_of_mem {L : Nat} (hL : L ∈ mldsaNttLayers) :
    0 < L ∧ (256 / (2 * L)) * (2 * L) = 256 ∧
      ∀ b < 256 / (2 * L),
        (mldsaZetaForward L b * mldsaZetaInverse L b) % mldsaQ = mldsaQ - 1 ∧
        mldsaZetaForward L b < mldsaQ ∧ mldsaZetaInverse L b < mldsaQ := by
  have hall : (mldsaNttLayers.all (fun L =>
      decide (0 < L) &&
      decide ((256 / (2 * L)) * (2 * L) = 256) &&
      (List.range (256 / (2 * L))).all (fun b =>
        decide ((mldsaZetaForward L b * mldsaZetaInverse L b) % mldsaQ =
          mldsaQ - 1) &&
        decide (mldsaZetaForward L b < mldsaQ) &&
        decide (mldsaZetaInverse L b < mldsaQ)))) = true := by decide
  have hl := List.all_eq_true.mp hall L hL
  simp only [Bool.and_eq_true] at hl
  rcases hl with ⟨⟨hpos, hdiv⟩, hpairAll⟩
  refine ⟨of_decide_eq_true hpos, of_decide_eq_true hdiv, ?_⟩
  intro b hb
  have hb' := List.all_eq_true.mp hpairAll b (List.mem_range.mpr hb)
  simp only [Bool.and_eq_true] at hb'
  rcases hb' with ⟨⟨hprod, hlt1⟩, hlt2⟩
  exact ⟨of_decide_eq_true hprod, of_decide_eq_true hlt1, of_decide_eq_true hlt2⟩

theorem mldsaButterflyLayer_length (L : Nat) (zetaAt : Nat → Nat) (f : List Nat) :
    (mldsaButterflyLayer L zetaAt f).length = 256 := by
  simp [mldsaButterflyLayer]

theorem mldsaButterflyInvLayer_length (L : Nat) (zetaInvAt : Nat → Nat)
    (f : List Nat) :
    (mldsaButterflyInvLayer L zetaInvAt f).length = 256 := by
  simp [mldsaButterflyInvLayer]

theorem mldsaNttLayer_length (L : Nat) (f : List Nat) :
    (mldsaNttLayer L f).length = 256 := by
  unfold mldsaNttLayer
  exact mldsaButterflyLayer_length L (fun b => mldsaZetaForward L b) f

theorem mldsaInvNttLayer_length (L : Nat) (f : List Nat) :
    (mldsaInvNttLayer L f).length = 256 := by
  unfold mldsaInvNttLayer
  exact mldsaButterflyInvLayer_length L (fun b => mldsaZetaInverse L b) f

theorem mldsaNttLayer_getD (L : Nat) (f : List Nat) (i : Nat) (hi : i < 256) :
    (mldsaNttLayer L f).getD i 0 =
      if i % (2 * L) < L then
        (mldsaButterfly (f.getD i 0) (f.getD (i + L) 0)
          (mldsaZetaForward L (i / (2 * L)))).1
      else
        (mldsaButterfly (f.getD (i - L) 0) (f.getD i 0)
          (mldsaZetaForward L (i / (2 * L)))).2 := by
  unfold mldsaNttLayer mldsaButterflyLayer
  rw [c5GetDMapRange, if_pos hi]

theorem mldsaInvNttLayer_getD (L : Nat) (f : List Nat) (i : Nat) (hi : i < 256) :
    (mldsaInvNttLayer L f).getD i 0 =
      if i % (2 * L) < L then
        (mldsaButterflyInv (f.getD i 0) (f.getD (i + L) 0)
          (mldsaZetaInverse L (i / (2 * L)))).1
      else
        (mldsaButterflyInv (f.getD (i - L) 0) (f.getD i 0)
          (mldsaZetaInverse L (i / (2 * L)))).2 := by
  unfold mldsaInvNttLayer mldsaButterflyInvLayer
  rw [c5GetDMapRange, if_pos hi]

theorem mldsaNttLayer_all_lt_q (L : Nat) (f : List Nat)
    (hlt : ∀ x ∈ f, x < mldsaQ) :
    ∀ x ∈ mldsaNttLayer L f, x < mldsaQ := by
  intro x hx
  unfold mldsaNttLayer mldsaButterflyLayer at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hiMem, rfl⟩
  have hi : i < 256 := List.mem_range.mp hiMem
  by_cases hpos : i % (2 * L) < L
  · simp only [hpos, if_true]
    exact (mldsaButterfly_lt (c5GetDLtBound (by decide) hlt i)).1
  · simp only [hpos, if_false]
    exact (mldsaButterfly_lt (c5GetDLtBound (by decide) hlt (i - L))).2

theorem mldsaInvNttLayer_nttLayer (L : Nat) (hL : L ∈ mldsaNttLayers)
    (f : List Nat) (hlen : f.length = 256) (hlt : ∀ x ∈ f, x < mldsaQ) :
    mldsaInvNttLayer L (mldsaNttLayer L f) =
      f.map (fun x => mldsaModMul 2 x) := by
  obtain ⟨hLpos, hLdiv, hpair⟩ := mldsaLayerProps_of_mem hL
  apply c5ListEqOfGetD
  · rw [mldsaInvNttLayer_length, List.length_map, hlen]
  · intro i hi
    rw [mldsaInvNttLayer_length] at hi
    have hi256 : i < 256 := hi
    have hMapGet : (f.map (fun x => mldsaModMul 2 x)).getD i 0 =
        mldsaModMul 2 (f.getD i 0) := by
      rw [c5GetDMapLt (f := f) (g := fun x => mldsaModMul 2 x) (i := i) (by omega)]
    rw [hMapGet]
    rw [mldsaInvNttLayer_getD L (mldsaNttLayer L f) i hi256]
    have hblock : i / (2 * L) < 256 / (2 * L) :=
      c5LayerBlockLt hLpos hLdiv hi256
    have hp := hpair (i / (2 * L)) hblock
    have ha : f.getD i 0 < mldsaQ := c5GetDLtBound (by decide) hlt i
    by_cases hpos : i % (2 * L) < L
    · rw [if_pos hpos]
      have hiL : i + L < 256 := c5LayerAddLt hLpos hLdiv hi256 hpos
      have hF_i := mldsaNttLayer_getD L f i hi256
      rw [if_pos hpos] at hF_i
      have hidx := c5LayerAddIndex (i := i) (L := L) hLpos hpos
      have hnot : ¬ (i + L) % (2 * L) < L := by
        rw [hidx.2]
        omega
      have hF_iL := mldsaNttLayer_getD L f (i + L) hiL
      rw [if_neg hnot, hidx.1] at hF_iL
      have hsubeq : i + L - L = i := by omega
      rw [hsubeq] at hF_iL
      rw [hF_i, hF_iL]
      have hb : f.getD (i + L) 0 < mldsaQ := c5GetDLtBound (by decide) hlt (i + L)
      have hzi : mldsaZetaInverse L (i / (2 * L)) < mldsaQ := hp.2.2
      have hinv := mldsaButterflyInv_butterfly (f.getD i 0) (f.getD (i + L) 0)
        (mldsaZetaForward L (i / (2 * L))) (mldsaZetaInverse L (i / (2 * L)))
        ha hb hzi hp.1
      exact congrArg Prod.fst hinv
    · rw [if_neg hpos]
      have hidx := c5LayerSubIndex (i := i) (L := L) hLpos hpos
      have hrd : i % (2 * L) < 2 * L := Nat.mod_lt i (by omega)
      have hge : L ≤ i % (2 * L) := by omega
      have hgei : L ≤ i := by
        have hiEq : i = (2 * L) * (i / (2 * L)) + i % (2 * L) :=
          (Nat.div_add_mod i (2 * L)).symm
        omega
      have hsubpos : (i - L) % (2 * L) < L := by
        rw [hidx.2]
        omega
      have hF_i := mldsaNttLayer_getD L f i hi256
      rw [if_neg hpos] at hF_i
      have hF_iSub := mldsaNttLayer_getD L f (i - L) (by omega)
      rw [if_pos hsubpos, hidx.1] at hF_iSub
      have haddsub : i - L + L = i := by omega
      rw [haddsub] at hF_iSub
      rw [hF_iSub, hF_i]
      have hb : f.getD i 0 < mldsaQ := ha
      have ha' : f.getD (i - L) 0 < mldsaQ :=
        c5GetDLtBound (by decide) hlt (i - L)
      have hzi : mldsaZetaInverse L (i / (2 * L)) < mldsaQ := hp.2.2
      have hinv := mldsaButterflyInv_butterfly (f.getD (i - L) 0) (f.getD i 0)
        (mldsaZetaForward L (i / (2 * L))) (mldsaZetaInverse L (i / (2 * L)))
        ha' hb hzi hp.1
      exact congrArg Prod.snd hinv

def mldsaScaleAll (c : Nat) (f : List Nat) : List Nat :=
  f.map (fun x => mldsaModMul c x)

theorem mldsaScaleAll_length (c : Nat) (f : List Nat) :
    (mldsaScaleAll c f).length = f.length := by
  simp [mldsaScaleAll]

theorem mldsaScaleAll_all_lt_q (c : Nat) (f : List Nat) :
    ∀ x ∈ mldsaScaleAll c f, x < mldsaQ := by
  intro x hx
  unfold mldsaScaleAll at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨y, hy, rfl⟩
  exact mldsaModMul_lt c y

theorem mldsaModMul_swap_left (a b c : Nat) :
    mldsaModMul a (mldsaModMul b c) = mldsaModMul b (mldsaModMul a c) := by
  rw [← mldsaModMul_assoc, mldsaModMul_comm a b, mldsaModMul_assoc]

theorem mldsaScaleAll_scale (c d : Nat) (f : List Nat) :
    mldsaScaleAll c (mldsaScaleAll d f) = mldsaScaleAll (c * d) f := by
  unfold mldsaScaleAll
  rw [List.map_map]
  apply List.map_congr_left
  intro x hx
  change mldsaModMul c (mldsaModMul d x) = mldsaModMul (c * d) x
  unfold mldsaModMul
  rw [Nat.mul_mod_mod, Nat.mul_assoc]

theorem mldsaInvNttLayer_scale (L c : Nat) (hL : L ∈ mldsaNttLayers)
    (f : List Nat) (hlen : f.length = 256) (hlt : ∀ x ∈ f, x < mldsaQ) :
    mldsaInvNttLayer L (mldsaScaleAll c f) =
      mldsaScaleAll c (mldsaInvNttLayer L f) := by
  obtain ⟨hLpos, hLdiv, hpair⟩ := mldsaLayerProps_of_mem hL
  have hsfLen : (mldsaScaleAll c f).length = 256 := by
    rw [mldsaScaleAll_length, hlen]
  apply c5ListEqOfGetD
  · rw [mldsaInvNttLayer_length, mldsaScaleAll_length, mldsaInvNttLayer_length]
  · intro i hi
    rw [mldsaInvNttLayer_length] at hi
    have hi256 : i < 256 := hi
    have hRGet : (mldsaScaleAll c (mldsaInvNttLayer L f)).getD i 0 =
        mldsaModMul c ((mldsaInvNttLayer L f).getD i 0) := by
      unfold mldsaScaleAll
      rw [c5GetDMapLt (f := mldsaInvNttLayer L f)
        (g := fun x => mldsaModMul c x) (i := i)]
      · rw [mldsaInvNttLayer_length]; exact hi256
    rw [hRGet, mldsaInvNttLayer_getD L (mldsaScaleAll c f) i hi256]
    have hblock : i / (2 * L) < 256 / (2 * L) :=
      c5LayerBlockLt hLpos hLdiv hi256
    have hp := hpair (i / (2 * L)) hblock
    by_cases hpos : i % (2 * L) < L
    · rw [if_pos hpos]
      have hiL : i + L < 256 := c5LayerAddLt hLpos hLdiv hi256 hpos
      have ha : f.getD i 0 < mldsaQ := c5GetDLtBound (by decide) hlt i
      have hb : f.getD (i + L) 0 < mldsaQ := c5GetDLtBound (by decide) hlt (i + L)
      have hsa : (mldsaScaleAll c f).getD i 0 = mldsaModMul c (f.getD i 0) := by
        unfold mldsaScaleAll
        rw [c5GetDMapLt (by omega : i < f.length)]
      have hsb : (mldsaScaleAll c f).getD (i + L) 0 =
          mldsaModMul c (f.getD (i + L) 0) := by
        unfold mldsaScaleAll
        rw [c5GetDMapLt (by omega : i + L < f.length)]
      rw [hsa, hsb]
      rw [mldsaInvNttLayer_getD L f i hi256, if_pos hpos]
      exact (mldsaModMul_add_left ha hb).symm
    · rw [if_neg hpos]
      have hidx := c5LayerSubIndex (i := i) (L := L) hLpos hpos
      have hrd : i % (2 * L) < 2 * L := Nat.mod_lt i (by omega)
      have hge : L ≤ i % (2 * L) := by omega
      have hgei : L ≤ i := by
        have hiEq : i = (2 * L) * (i / (2 * L)) + i % (2 * L) :=
          (Nat.div_add_mod i (2 * L)).symm
        omega
      have ha : f.getD (i - L) 0 < mldsaQ := c5GetDLtBound (by decide) hlt (i - L)
      have hb : f.getD i 0 < mldsaQ := c5GetDLtBound (by decide) hlt i
      have hsa : (mldsaScaleAll c f).getD (i - L) 0 =
          mldsaModMul c (f.getD (i - L) 0) := by
        unfold mldsaScaleAll
        rw [c5GetDMapLt (by omega : i - L < f.length)]
      have hsb : (mldsaScaleAll c f).getD i 0 = mldsaModMul c (f.getD i 0) := by
        unfold mldsaScaleAll
        rw [c5GetDMapLt (by omega : i < f.length)]
      rw [hsa, hsb]
      rw [mldsaInvNttLayer_getD L f i hi256, if_neg hpos]
      unfold mldsaButterflyInv
      dsimp only
      have hsubscale := mldsaModSub_scale c (f.getD i 0) (f.getD (i - L) 0) hb ha
      rw [hsubscale]
      rw [mldsaModMul_swap_left (mldsaZetaInverse L (i / (2 * L))) c]

def mldsaNttGo : List Nat → List Nat → List Nat
  | [], f => f
  | L :: Ls, f => mldsaNttGo Ls (mldsaNttLayer L f)

def mldsaInvNttGo : List Nat → List Nat → List Nat
  | [], f => f
  | L :: Ls, f => mldsaInvNttGo Ls (mldsaInvNttLayer L f)

theorem mldsaInvNttGo_append (a b : List Nat) (f : List Nat) :
    mldsaInvNttGo (a ++ b) f = mldsaInvNttGo b (mldsaInvNttGo a f) := by
  induction a generalizing f with
  | nil => rfl
  | cons L Ls ih =>
    simp only [List.cons_append, mldsaInvNttGo]
    exact ih (mldsaInvNttLayer L f)

theorem mldsaScaleAll_one (f : List Nat) (hlt : ∀ x ∈ f, x < mldsaQ) :
    mldsaScaleAll 1 f = f := by
  unfold mldsaScaleAll
  induction f with
  | nil => rfl
  | cons x xs ih =>
    have hx : x < mldsaQ := hlt x (by simp)
    have hxs : ∀ y ∈ xs, y < mldsaQ := by
      intro y hy
      exact hlt y (by simp [hy])
    have hx1 : mldsaModMul 1 x = x := mldsaModMul_one_left x hx
    simp only [List.map_cons, hx1, ih hxs]

theorem mldsaInvNttGo_reverse (layers : List Nat)
    (hvalid : ∀ L ∈ layers, L ∈ mldsaNttLayers)
    (f : List Nat) (hlen : f.length = 256) (hlt : ∀ x ∈ f, x < mldsaQ) :
    mldsaInvNttGo layers.reverse (mldsaNttGo layers f) =
      mldsaScaleAll (2 ^ layers.length) f := by
  induction layers generalizing f with
  | nil =>
    simp only [List.reverse_nil, mldsaNttGo, mldsaInvNttGo, List.length_nil, Nat.pow_zero]
    exact (mldsaScaleAll_one f hlt).symm
  | cons L Ls ih =>
    have hL : L ∈ mldsaNttLayers := hvalid L (by simp)
    have hvalidLs : ∀ x ∈ Ls, x ∈ mldsaNttLayers := by
      intro x hx
      exact hvalid x (by simp [hx])
    have hF : mldsaNttGo (L :: Ls) f =
        mldsaNttGo Ls (mldsaNttLayer L f) := rfl
    have hrev : (L :: Ls).reverse = Ls.reverse ++ [L] := by simp
    rw [hrev, mldsaInvNttGo_append, hF]
    have hLayerLen : (mldsaNttLayer L f).length = 256 := mldsaNttLayer_length L f
    have hLayerLt : ∀ x ∈ mldsaNttLayer L f, x < mldsaQ :=
      mldsaNttLayer_all_lt_q L f hlt
    have hIH := ih hvalidLs (mldsaNttLayer L f) hLayerLen hLayerLt
    change mldsaInvNttLayer L (mldsaInvNttGo Ls.reverse
      (mldsaNttGo Ls (mldsaNttLayer L f))) = mldsaScaleAll (2 ^ (L :: Ls).length) f
    rw [hIH]
    rw [mldsaInvNttLayer_scale L (2 ^ Ls.length) hL (mldsaNttLayer L f)
      hLayerLen hLayerLt]
    rw [mldsaInvNttLayer_nttLayer L hL f hlen hlt]
    change mldsaScaleAll (2 ^ Ls.length) (mldsaScaleAll 2 f) =
      mldsaScaleAll (2 ^ (L :: Ls).length) f
    rw [mldsaScaleAll_scale]
    rw [List.length_cons, Nat.pow_succ]

theorem mldsaScaleAll_one_mul_inv (f : List Nat) (hlt : ∀ x ∈ f, x < mldsaQ) :
    mldsaScaleAll (mldsaInv256 * 256) f = f := by
  have hprod : (mldsaInv256 * 256) % mldsaQ = 1 := mldsaInv256_mul
  have hmul : ∀ x < mldsaQ, mldsaModMul (mldsaInv256 * 256) x = x := by
    intro x hx
    unfold mldsaModMul
    rw [Nat.mul_mod, hprod, Nat.one_mul, Nat.mod_eq_of_lt hx, Nat.mod_eq_of_lt hx]
  unfold mldsaScaleAll
  induction f with
  | nil => rfl
  | cons x xs ih =>
    have hx : x < mldsaQ := hlt x (by simp)
    have hxs : ∀ y ∈ xs, y < mldsaQ := by
      intro y hy
      exact hlt y (by simp [hy])
    simp only [List.map_cons, hmul x hx, ih hxs]

def mldsaNtt (f : List Nat) : List Nat :=
  mldsaNttGo mldsaNttLayers f

def mldsaInvNttRaw (f : List Nat) : List Nat :=
  mldsaInvNttGo mldsaNttLayers.reverse f

def mldsaInvNtt (f : List Nat) : List Nat :=
  mldsaScaleAll mldsaInv256 (mldsaInvNttRaw f)

theorem mldsaNttGo_length_eq (layers : List Nat) (f : List Nat)
    (hlen : f.length = 256) :
    (mldsaNttGo layers f).length = 256 := by
  induction layers generalizing f with
  | nil => exact hlen
  | cons L Ls ih =>
    exact ih (mldsaNttLayer L f) (mldsaNttLayer_length L f)

theorem mldsaNtt_length (f : List Nat) : (mldsaNtt f).length = 256 := by
  unfold mldsaNtt
  have h := mldsaNttGo_length_eq mldsaNttLayers.tail (mldsaNttLayer 128 f)
    (mldsaNttLayer_length 128 f)
  exact h

theorem mldsaInvNtt_ntt (f : List Nat) (hlen : f.length = 256)
    (hlt : ∀ x ∈ f, x < mldsaQ) :
    mldsaInvNtt (mldsaNtt f) = f := by
  unfold mldsaInvNtt mldsaInvNttRaw mldsaNtt
  have h := mldsaInvNttGo_reverse mldsaNttLayers (fun L hL => hL) f hlen hlt
  rw [h]
  rw [mldsaNttLayers_length]
  change mldsaScaleAll mldsaInv256 (mldsaScaleAll (2 ^ 8) f) = f
  rw [show (2 : Nat) ^ 8 = 256 by decide]
  rw [mldsaScaleAll_scale]
  exact mldsaScaleAll_one_mul_inv f hlt

/-! ### 12.3 ML-DSA negacyclic convolution schoolbook model -/

def mldsaModSum : Nat → (Nat → Nat) → Nat
  | 0, _ => 0
  | n + 1, h => mldsaModAdd (mldsaModSum n h) (h n % mldsaQ)

theorem mldsaModSum_lt (n : Nat) (h : Nat → Nat) :
    mldsaModSum n h < mldsaQ := by
  induction n with
  | zero => exact (by decide : (0 : Nat) < mldsaQ)
  | succ n ih =>
    simp only [mldsaModSum]
    exact mldsaModAdd_lt ih (Nat.mod_lt _ (by decide))

theorem mldsaModSum_zero (n : Nat) (h : Nat → Nat)
    (hz : ∀ i < n, h i % mldsaQ = 0) : mldsaModSum n h = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [mldsaModSum]
    have h1 : mldsaModSum n h = 0 :=
      ih (by intro i hi; exact hz i (by omega))
    have h2 : h n % mldsaQ = 0 := hz n (by omega)
    rw [h1, h2]
    exact mldsaModAdd_zero_left 0 (by decide)

theorem mldsaModSum_congr (n : Nat) (h k : Nat → Nat)
    (heq : ∀ i < n, h i % mldsaQ = k i % mldsaQ) :
    mldsaModSum n h = mldsaModSum n k := by
  induction n with
  | zero => rfl
  | succ n ih =>
    simp only [mldsaModSum]
    rw [ih (by intro i hi; exact heq i (by omega)), heq n (by omega)]

theorem mldsaModSum_single (n m : Nat) (h : Nat → Nat) (hm : m < n)
    (hzero : ∀ i < n, i ≠ m → h i % mldsaQ = 0) :
    mldsaModSum n h = h m % mldsaQ := by
  induction n with
  | zero => omega
  | succ n ih =>
    simp only [mldsaModSum]
    by_cases hmn : m < n
    · have hn0 : h n % mldsaQ = 0 := hzero n (by omega) (by omega)
      have hrec : mldsaModSum n h = h m % mldsaQ :=
        ih hmn (by intro i hi hne; exact hzero i (by omega) hne)
      rw [hrec, hn0]
      exact mldsaModAdd_zero_right _ (Nat.mod_lt _ (by decide))
    · have hmeq : m = n := by omega
      subst m
      have hrec : mldsaModSum n h = 0 :=
        mldsaModSum_zero n h (by intro i hi; exact hzero i (by omega) (by omega))
      rw [hrec]
      exact mldsaModAdd_zero_left _ (Nat.mod_lt _ (by decide))

theorem mldsaGetDReplicateZero (n i : Nat) :
    (List.replicate n (0 : Nat)).getD i 0 = 0 := by
  induction n generalizing i with
  | zero => simp [List.replicate]
  | succ n ih =>
    cases i with
    | zero => simp [List.replicate]
    | succ i => simpa [List.replicate] using ih i

def mldsaConvCoeff (f g : List Nat) (k : Nat) : Nat :=
  let pos := mldsaModSum (k + 1)
    (fun i => mldsaModMul (f.getD i 0) (g.getD (k - i) 0))
  let neg := mldsaModSum (255 - k)
    (fun j => mldsaModMul (f.getD (k + 1 + j) 0) (g.getD (255 - j) 0))
  mldsaModSub pos neg

def mldsaNegConv (f g : List Nat) : List Nat :=
  (List.range 256).map (fun k => mldsaConvCoeff f g k)

theorem mldsaNegConv_length (f g : List Nat) :
    (mldsaNegConv f g).length = 256 := by
  simp [mldsaNegConv]

theorem mldsaNegConv_all_lt_q (f g : List Nat) :
    ∀ x ∈ mldsaNegConv f g, x < mldsaQ := by
  intro x hx
  unfold mldsaNegConv at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨k, hk, rfl⟩
  unfold mldsaConvCoeff
  dsimp only
  exact mldsaModSub_lt (mldsaModSum_lt _ _) (mldsaModSum_lt _ _)

theorem mldsaNegConv_getD (f g : List Nat) (k : Nat) (hk : k < 256) :
    (mldsaNegConv f g).getD k 0 = mldsaConvCoeff f g k := by
  unfold mldsaNegConv
  rw [c5GetDMapRange, if_pos hk]

theorem mldsaConvCoeff_zero_left (g : List Nat) (k : Nat) :
    mldsaConvCoeff (List.replicate 256 0) g k = 0 := by
  unfold mldsaConvCoeff
  dsimp only
  have hpos : mldsaModSum (k + 1)
      (fun i => mldsaModMul ((List.replicate 256 0).getD i 0)
        (g.getD (k - i) 0)) = 0 := by
    apply mldsaModSum_zero
    intro i hi
    rw [mldsaGetDReplicateZero]
    unfold mldsaModMul
    simp
  have hneg : mldsaModSum (255 - k)
      (fun j => mldsaModMul ((List.replicate 256 0).getD (k + 1 + j) 0)
        (g.getD (255 - j) 0)) = 0 := by
    apply mldsaModSum_zero
    intro j hj
    rw [mldsaGetDReplicateZero]
    unfold mldsaModMul
    simp
  rw [hpos, hneg]
  exact mldsaModSub_zero_right 0

theorem mldsaConvCoeff_zero_right (f : List Nat) (k : Nat) :
    mldsaConvCoeff f (List.replicate 256 0) k = 0 := by
  unfold mldsaConvCoeff
  dsimp only
  have hpos : mldsaModSum (k + 1)
      (fun i => mldsaModMul (f.getD i 0)
        ((List.replicate 256 0).getD (k - i) 0)) = 0 := by
    apply mldsaModSum_zero
    intro i hi
    rw [mldsaGetDReplicateZero]
    unfold mldsaModMul
    simp
  have hneg : mldsaModSum (255 - k)
      (fun j => mldsaModMul (f.getD (k + 1 + j) 0)
        ((List.replicate 256 0).getD (255 - j) 0)) = 0 := by
    apply mldsaModSum_zero
    intro j hj
    rw [mldsaGetDReplicateZero]
    unfold mldsaModMul
    simp
  rw [hpos, hneg]
  exact mldsaModSub_zero_right 0

theorem mldsaNegConv_zero_left (g : List Nat) :
    mldsaNegConv (List.replicate 256 0) g = List.replicate 256 0 := by
  apply c5ListEqOfGetD
  · rw [mldsaNegConv_length]; simp
  · intro i hi
    rw [mldsaNegConv_length] at hi
    rw [mldsaNegConv_getD _ _ i hi, mldsaConvCoeff_zero_left,
      mldsaGetDReplicateZero]

theorem mldsaNegConv_zero_right (f : List Nat) :
    mldsaNegConv f (List.replicate 256 0) = List.replicate 256 0 := by
  apply c5ListEqOfGetD
  · rw [mldsaNegConv_length]; simp
  · intro i hi
    rw [mldsaNegConv_length] at hi
    rw [mldsaNegConv_getD _ _ i hi, mldsaConvCoeff_zero_right,
      mldsaGetDReplicateZero]

def mldsaDeltaList (idx : Nat) : List Nat :=
  (List.range 256).map (fun i => if i = idx then 1 else 0)

theorem mldsaDeltaList_length (idx : Nat) : (mldsaDeltaList idx).length = 256 := by
  simp [mldsaDeltaList]

theorem mldsaDeltaList_getD (idx i : Nat) (hi : i < 256) :
    (mldsaDeltaList idx).getD i 0 = if i = idx then 1 else 0 := by
  unfold mldsaDeltaList
  rw [c5GetDMapRange, if_pos hi]

theorem mldsaDeltaList_all_lt_q (idx : Nat) :
    ∀ x ∈ mldsaDeltaList idx, x < mldsaQ := by
  intro x hx
  unfold mldsaDeltaList at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  split <;> decide

theorem mldsaModMul_one_mod {x : Nat} (hx : x < mldsaQ) :
    mldsaModMul 1 x % mldsaQ = x := by
  unfold mldsaModMul
  rw [Nat.one_mul, Nat.mod_mod, Nat.mod_eq_of_lt hx]

theorem mldsaConvCoeff_delta_zero_left (g : List Nat) (hlen : g.length = 256)
    (hlt : ∀ x ∈ g, x < mldsaQ) (k : Nat) (hk : k < 256) :
    mldsaConvCoeff (mldsaDeltaList 0) g k = g.getD k 0 := by
  have hgk : g.getD k 0 < mldsaQ := c5GetDLtBound (by decide) hlt k
  unfold mldsaConvCoeff
  dsimp only
  have hpos : mldsaModSum (k + 1)
      (fun i => mldsaModMul ((mldsaDeltaList 0).getD i 0)
        (g.getD (k - i) 0)) = g.getD k 0 := by
    rw [mldsaModSum_single (k + 1) 0 _ (by omega)]
    · have hsub : k - 0 = k := by omega
      have h0 := mldsaDeltaList_getD 0 0 (by decide)
      rw [h0]
      simp only [if_true]
      rw [hsub, mldsaModMul_one_mod hgk]
    · intro i hi hne
      have hi256 : i < 256 := by omega
      rw [mldsaDeltaList_getD 0 i hi256, if_neg (by omega : i ≠ 0)]
      unfold mldsaModMul
      simp
  have hneg : mldsaModSum (255 - k)
      (fun j => mldsaModMul ((mldsaDeltaList 0).getD (k + 1 + j) 0)
        (g.getD (255 - j) 0)) = 0 := by
    apply mldsaModSum_zero
    intro j hj
    have hj256 : k + 1 + j < 256 := by omega
    rw [mldsaDeltaList_getD 0 (k + 1 + j) hj256]
    have hne : k + 1 + j ≠ 0 := by omega
    rw [if_neg hne]
    unfold mldsaModMul
    simp
  rw [hpos, hneg, mldsaModSub_zero_right]

theorem mldsaConvCoeff_delta_zero_right (f : List Nat) (hlen : f.length = 256)
    (hlt : ∀ x ∈ f, x < mldsaQ) (k : Nat) (hk : k < 256) :
    mldsaConvCoeff f (mldsaDeltaList 0) k = f.getD k 0 := by
  have hfk : f.getD k 0 < mldsaQ := c5GetDLtBound (by decide) hlt k
  unfold mldsaConvCoeff
  dsimp only
  have hpos : mldsaModSum (k + 1)
      (fun i => mldsaModMul (f.getD i 0)
        ((mldsaDeltaList 0).getD (k - i) 0)) = f.getD k 0 := by
    rw [mldsaModSum_single (k + 1) k _ (by omega)]
    · have h0 := mldsaDeltaList_getD 0 0 (by decide)
      have hsub : k - k = 0 := by omega
      rw [hsub, h0]
      simp only [if_true]
      unfold mldsaModMul
      rw [Nat.mul_one, Nat.mod_mod]
      exact Nat.mod_eq_of_lt hfk
    · intro i hi hne
      have hki_pos : k - i ≠ 0 := by omega
      have hki_lt : k - i < 256 := by omega
      rw [mldsaDeltaList_getD 0 (k - i) hki_lt, if_neg hki_pos]
      unfold mldsaModMul
      simp
  have hneg : mldsaModSum (255 - k)
      (fun j => mldsaModMul (f.getD (k + 1 + j) 0)
        ((mldsaDeltaList 0).getD (255 - j) 0)) = 0 := by
    apply mldsaModSum_zero
    intro j hj
    have hjlt : 255 - j < 256 := by omega
    have hne : 255 - j ≠ 0 := by omega
    rw [mldsaDeltaList_getD 0 (255 - j) hjlt, if_neg hne]
    unfold mldsaModMul
    simp
  rw [hpos, hneg, mldsaModSub_zero_right]

theorem mldsaNegConv_delta_left (g : List Nat) (hlen : g.length = 256)
    (hlt : ∀ x ∈ g, x < mldsaQ) :
    mldsaNegConv (mldsaDeltaList 0) g = g := by
  apply c5ListEqOfGetD
  · rw [mldsaNegConv_length, hlen]
  · intro i hi
    rw [mldsaNegConv_length] at hi
    rw [mldsaNegConv_getD _ _ i hi]
    rw [mldsaConvCoeff_delta_zero_left g hlen hlt i hi]

theorem mldsaNegConv_delta_right (f : List Nat) (hlen : f.length = 256)
    (hlt : ∀ x ∈ f, x < mldsaQ) :
    mldsaNegConv f (mldsaDeltaList 0) = f := by
  apply c5ListEqOfGetD
  · rw [mldsaNegConv_length, hlen]
  · intro i hi
    rw [mldsaNegConv_length] at hi
    rw [mldsaNegConv_getD _ _ i hi]
    rw [mldsaConvCoeff_delta_zero_right f hlen hlt i hi]

def mldsaShiftWrap (g : List Nat) : List Nat :=
  (List.range 256).map (fun k =>
    if k = 0 then mldsaModSub 0 (g.getD 255 0) else g.getD (k - 1) 0)

theorem mldsaShiftWrap_length (g : List Nat) : (mldsaShiftWrap g).length = 256 := by
  simp [mldsaShiftWrap]

theorem mldsaShiftWrap_getD (g : List Nat) (k : Nat) (hk : k < 256) :
    (mldsaShiftWrap g).getD k 0 =
      if k = 0 then mldsaModSub 0 (g.getD 255 0) else g.getD (k - 1) 0 := by
  unfold mldsaShiftWrap
  rw [c5GetDMapRange, if_pos hk]

theorem mldsaConvCoeff_delta_one_left (g : List Nat) (hlen : g.length = 256)
    (hlt : ∀ x ∈ g, x < mldsaQ) (k : Nat) (hk : k < 256) :
    mldsaConvCoeff (mldsaDeltaList 1) g k =
      if k = 0 then mldsaModSub 0 (g.getD 255 0) else g.getD (k - 1) 0 := by
  have hgk : g.getD 255 0 < mldsaQ := c5GetDLtBound (by decide) hlt 255
  unfold mldsaConvCoeff
  dsimp only
  by_cases hk0 : k = 0
  · subst k
    have hpos : mldsaModSum (0 + 1)
        (fun i => mldsaModMul ((mldsaDeltaList 1).getD i 0)
          (g.getD (0 - i) 0)) = 0 := by
      apply mldsaModSum_zero
      intro i hi
      have hi0 : i = 0 := by omega
      subst i
      have hd := mldsaDeltaList_getD 1 0 (by decide)
      rw [hd]
      simp only [if_neg (by decide : (0 : Nat) ≠ 1)]
      unfold mldsaModMul
      simp
    have hneg : mldsaModSum (255 - 0)
        (fun j => mldsaModMul ((mldsaDeltaList 1).getD (0 + 1 + j) 0)
          (g.getD (255 - j) 0)) = g.getD 255 0 := by
      rw [mldsaModSum_single (255 - 0) 0 _ (by omega)]
      · have hd := mldsaDeltaList_getD 1 1 (by decide)
        rw [hd]
        simp only [if_true]
        rw [mldsaModMul_one_mod hgk]
      · intro j hj hne
        have hjlt : 1 + j < 256 := by omega
        rw [mldsaDeltaList_getD 1 (1 + j) hjlt]
        have hne1 : 1 + j ≠ 1 := by omega
        rw [if_neg hne1]
        unfold mldsaModMul
        simp
    rw [hpos, hneg]
    simp only [if_true]
  · have hkpos : 1 ≤ k := by omega
    have hpos : mldsaModSum (k + 1)
        (fun i => mldsaModMul ((mldsaDeltaList 1).getD i 0)
          (g.getD (k - i) 0)) = g.getD (k - 1) 0 := by
      rw [mldsaModSum_single (k + 1) 1 _ (by omega)]
      · have hgk1 : g.getD (k - 1) 0 < mldsaQ := c5GetDLtBound (by decide) hlt (k - 1)
        have hd := mldsaDeltaList_getD 1 1 (by decide)
        rw [hd]
        simp only [if_true]
        rw [mldsaModMul_one_mod hgk1]
      · intro i hi hne
        have hi256 : i < 256 := by omega
        rw [mldsaDeltaList_getD 1 i hi256]
        have hne1 : i ≠ 1 := by omega
        rw [if_neg hne1]
        unfold mldsaModMul
        simp
    have hneg : mldsaModSum (255 - k)
        (fun j => mldsaModMul ((mldsaDeltaList 1).getD (k + 1 + j) 0)
          (g.getD (255 - j) 0)) = 0 := by
      apply mldsaModSum_zero
      intro j hj
      have hjlt : k + 1 + j < 256 := by omega
      rw [mldsaDeltaList_getD 1 (k + 1 + j) hjlt]
      have hne1 : k + 1 + j ≠ 1 := by omega
      rw [if_neg hne1]
      unfold mldsaModMul
      simp
    rw [hpos, hneg, mldsaModSub_zero_right]
    simp only [if_neg hk0]

theorem mldsaNegConv_shiftWrap (g : List Nat) (hlen : g.length = 256)
    (hlt : ∀ x ∈ g, x < mldsaQ) :
    mldsaNegConv (mldsaDeltaList 1) g = mldsaShiftWrap g := by
  apply c5ListEqOfGetD
  · rw [mldsaNegConv_length, mldsaShiftWrap_length]
  · intro i hi
    rw [mldsaNegConv_length] at hi
    rw [mldsaNegConv_getD _ _ i hi, mldsaShiftWrap_getD g i hi]
    exact mldsaConvCoeff_delta_one_left g hlen hlt i hi


-- Section 12.4: algebraic signature verification toolkit and DSA

def c5MEq (m a b : Nat) : Prop := a % m = b % m
theorem c5MEq_refl (m a : Nat) : c5MEq m a a := rfl
theorem c5MEq_symm {m a b : Nat} (h : c5MEq m a b) : c5MEq m b a := h.symm
theorem c5MEq_trans {m a b c : Nat} (h1 : c5MEq m a b) (h2 : c5MEq m b c) : c5MEq m a c := h1.trans h2
theorem c5MEq_add {m a b c d : Nat} (h1 : c5MEq m a b) (h2 : c5MEq m c d) :
    c5MEq m (a + c) (b + d) := by
  unfold c5MEq at *
  calc (a + c) % m = (a % m + c % m) % m := Nat.add_mod a c m
    _ = (b % m + d % m) % m := by rw [h1, h2]
    _ = (b + d) % m := (Nat.add_mod b d m).symm
theorem c5MEq_mul {m a b c d : Nat} (h1 : c5MEq m a b) (h2 : c5MEq m c d) :
    c5MEq m (a * c) (b * d) := by
  unfold c5MEq at *
  calc (a * c) % m = a % m * (c % m) % m := Nat.mul_mod a c m
    _ = b % m * (d % m) % m := by rw [h1, h2]
    _ = (b * d) % m := (Nat.mul_mod b d m).symm
theorem c5MEq_mul_left {m a b : Nat} (h : c5MEq m a b) (c : Nat) :
    c5MEq m (a * c) (b * c) := by
  unfold c5MEq at *
  calc (a * c) % m = a % m * (c % m) % m := Nat.mul_mod a c m
    _ = b % m * (c % m) % m := by rw [h]
    _ = (b * c) % m := (Nat.mul_mod b c m).symm
theorem c5MEq_mul_right {m a b : Nat} (h : c5MEq m a b) (c : Nat) :
    c5MEq m (c * a) (c * b) := by
  unfold c5MEq at *
  calc (c * a) % m = c % m * (a % m) % m := Nat.mul_mod c a m
    _ = c % m * (b % m) % m := by rw [h]
    _ = (c * b) % m := (Nat.mul_mod c b m).symm
theorem c5MEq_eq_of_lt {m a b : Nat} (ha : a < m) (hb : b < m) (h : c5MEq m a b) : a = b := by
  unfold c5MEq at h
  rw [Nat.mod_eq_of_lt ha, Nat.mod_eq_of_lt hb] at h
  exact h

def algPow (b e m : Nat) : Nat :=
  match e with
  | 0 => 1 % m
  | e + 1 => (b * algPow b e m) % m
theorem algPow_lt (b e m : Nat) (hm : 0 < m) : algPow b e m < m := by
  induction e with
  | zero => simp [algPow]; exact Nat.mod_lt _ hm
  | succ e ih => simp only [algPow]; exact Nat.mod_lt _ hm
theorem algPow_add (b x y m : Nat) (hm : 0 < m) :
    algPow b (x + y) m = (algPow b x m * algPow b y m) % m := by
  induction x with
  | zero =>
    rw [Nat.zero_add]
    show algPow b y m = (1 % m * algPow b y m) % m
    rw [Nat.mod_mul_mod, Nat.one_mul, Nat.mod_eq_of_lt (algPow_lt b y m hm)]
  | succ x ih =>
    have hxy : x + 1 + y = x + y + 1 := by omega
    rw [hxy]
    simp only [algPow]
    rw [ih, Nat.mul_mod_mod]
    rw [← Nat.mul_assoc]
    exact (Nat.mod_mul_mod (b * algPow b x m) (algPow b y m) m).symm
theorem algPow_mul_exp (b e f m : Nat) (hm : 0 < m) :
    algPow (algPow b e m) f m = algPow b (e * f) m := by
  induction f with
  | zero => rfl
  | succ f ih =>
    show (algPow b e m * algPow (algPow b e m) f m) % m = algPow b (e * (f + 1)) m
    rw [ih, ← algPow_add b e (e * f) m hm]
    congr 1
    rw [Nat.mul_succ]
    omega
theorem algPow_period (b q e m : Nat) (hm : 0 < m) (hq : 0 < q)
    (hper : algPow b q m = 1 % m) :
    algPow b e m = algPow b (e % q) m := by
  have hqk : ∀ k, algPow b (q * k) m = 1 % m := by
    intro k
    induction k with
    | zero => simp [algPow]
    | succ k ih =>
      have h : q * (k + 1) = q * k + q := by rw [Nat.mul_add, Nat.mul_one]
      rw [h, algPow_add b (q*k) q m hm, ih, hper]
      rw [Nat.mod_mul_mod, Nat.one_mul, Nat.mod_mod]
  let k := e / q
  let r := e % q
  have he' : e = r + q * k := by
    dsimp [k, r]
    calc e = q * (e / q) + e % q := (Nat.div_add_mod e q).symm
      _ = e % q + q * (e / q) := by rw [Nat.add_comm]
  change algPow b e m = algPow b r m
  rw [he', algPow_add b r (q * k) m hm, hqk k]
  rw [Nat.mul_mod_mod, Nat.mul_one, Nat.mod_eq_of_lt (algPow_lt b r m hm)]
theorem c5SchnorrScalarCongruence (m z x r k kinv sinv s : Nat)
    (hs : s = (kinv * ((z + x * r) % m)) % m)
    (hsinv : (s * sinv) % m = 1 % m)
    (hkinv : (k * kinv) % m = 1 % m) :
    ((z * sinv) % m + x * ((r * sinv) % m)) % m = k % m := by
  let A := (z + x * r) % m
  have hsA : s = (kinv * A) % m := by dsimp [A]; exact hs
  have hprod : c5MEq m (((kinv * A) % m) * sinv) 1 := by
    show (((kinv * A) % m) * sinv) % m = 1 % m
    rw [← hsA]
    exact hsinv
  have hka : c5MEq m (k * (((kinv * A) % m) * sinv)) (k * 1) :=
    c5MEq_mul_right hprod k
  have h_inner : c5MEq m (((kinv * A) % m) * sinv) (kinv * A * sinv) :=
    Nat.mod_mul_mod (kinv * A) sinv m
  have h_mul : c5MEq m (k * (((kinv * A) % m) * sinv)) (k * (kinv * A * sinv)) :=
    c5MEq_mul_right h_inner k
  have h_rearr : k * (kinv * A * sinv) = (k * kinv) * (A * sinv) := by ac_rfl
  have h_rearrM : c5MEq m (k * (kinv * A * sinv)) ((k * kinv) * (A * sinv)) := by
    rw [h_rearr]
    exact c5MEq_refl m _
  have hkinvM : c5MEq m (k * kinv) 1 := hkinv
  have hkinvMul : c5MEq m ((k * kinv) * (A * sinv)) (A * sinv) := by
    have h := c5MEq_mul_left hkinvM (A * sinv)
    simpa [Nat.one_mul] using h
  have hA : c5MEq m (k * (((kinv * A) % m) * sinv)) (A * sinv) :=
    c5MEq_trans (c5MEq_trans h_mul h_rearrM) hkinvMul
  have hk : c5MEq m (k * 1) k := by
    unfold c5MEq
    rw [Nat.mul_one]
  have hAs : c5MEq m (A * sinv) k :=
    c5MEq_trans (c5MEq_symm hA) (c5MEq_trans hka hk)
  have hu1 : c5MEq m ((z * sinv) % m) (z * sinv) := Nat.mod_mod (z * sinv) m
  have hu2 : c5MEq m ((r * sinv) % m) (r * sinv) := Nat.mod_mod (r * sinv) m
  have hU0 : c5MEq m ((z * sinv) % m + x * ((r * sinv) % m))
      (z * sinv + x * (r * sinv)) := c5MEq_add hu1 (c5MEq_mul_right hu2 x)
  have hdist : z * sinv + x * (r * sinv) = (z + x * r) * sinv := by
    rw [← Nat.mul_assoc x r sinv, ← Nat.add_mul]
  have hAmod : c5MEq m A (z + x * r) := Nat.mod_mod (z + x * r) m
  have hU1 : c5MEq m (z * sinv + x * (r * sinv)) (A * sinv) := by
    rw [hdist]
    exact c5MEq_symm (c5MEq_mul_left hAmod sinv)
  have hUk : c5MEq m ((z * sinv) % m + x * ((r * sinv) % m)) k :=
    c5MEq_trans (c5MEq_trans hU0 hU1) hAs
  unfold c5MEq at hUk
  exact hUk

def dsaSignR (p q g k : Nat) : Nat := (algPow g k p) % q
def dsaSignS (q kinv z x r : Nat) : Nat := (kinv * ((z + x * r) % q)) % q
def dsaVerifyU1 (q z sinv : Nat) : Nat := (z * sinv) % q
def dsaVerifyU2 (q r sinv : Nat) : Nat := (r * sinv) % q
def dsaVerifyV (p q g y u1 u2 : Nat) : Nat :=
  ((algPow g u1 p * algPow y u2 p) % p) % q

theorem dsaVerifyAlgebraic (p q g x k kinv sinv z r s : Nat)
    (hp : 0 < p) (hq : 0 < q)
    (hgq : algPow g q p = 1 % p)
    (hr : r = dsaSignR p q g k)
    (hs : s = dsaSignS q kinv z x r)
    (hkinv : (k * kinv) % q = 1 % q)
    (hsinv : (s * sinv) % q = 1 % q) :
    dsaVerifyV p q g (algPow g x p) (dsaVerifyU1 q z sinv)
      (dsaVerifyU2 q r sinv) = r := by
  let u1 := dsaVerifyU1 q z sinv
  let u2 := dsaVerifyU2 q r sinv
  have hcong : (u1 + x * u2) % q = k % q := by
    dsimp [u1, u2, dsaVerifyU1, dsaVerifyU2]
    exact c5SchnorrScalarCongruence q z x r k kinv sinv s hs hsinv hkinv
  have hpow : algPow g (u1 + x * u2) p = algPow g k p := by
    have h1 := algPow_period g q (u1 + x * u2) p hp hq hgq
    have h2 := algPow_period g q k p hp hq hgq
    rw [h1, h2, hcong]
  have hexp : algPow g (u1 + x * u2) p =
      (algPow g u1 p * algPow (algPow g x p) u2 p) % p := by
    rw [algPow_add g u1 (x * u2) p hp, ← algPow_mul_exp g x u2 p hp]
  have hpow2 : (algPow g u1 p * algPow (algPow g x p) u2 p) % p =
      algPow g k p := by
    rw [← hexp]
    exact hpow
  unfold dsaVerifyV
  change ((algPow g u1 p * algPow (algPow g x p) u2 p) % p) % q = r
  rw [hpow2]
  unfold dsaSignR at hr
  rw [hr]


-- Section 12.5: ECDSA group-scalar algebraic verification

structure EcdsaGroupModel where
  Pt : Type
  zero : Pt
  add : Pt → Pt → Pt
  smul : Nat → Pt → Pt
  add_zero : ∀ P, add P zero = P
  zero_add : ∀ P, add zero P = P
  smul_zero : ∀ P, smul 0 P = zero
  smul_zero_pt : ∀ a, smul a zero = zero
  smul_add : ∀ a b P, smul (a + b) P = add (smul a P) (smul b P)
  smul_mul : ∀ a b P, smul (a * b) P = smul a (smul b P)

def ecdsaU1 (n z sinv : Nat) : Nat := (z * sinv) % n
def ecdsaU2 (n r sinv : Nat) : Nat := (r * sinv) % n

theorem ecdsaSmul_period (G : EcdsaGroupModel) (n a : Nat) (P : G.Pt)
    (hn : 0 < n) (hord : G.smul n P = G.zero) :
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

theorem ecdsaVerifyPoint_eq_signingPoint (G : EcdsaGroupModel)
    (n z r d k kinv sinv s : Nat) (Gbase : G.Pt)
    (hn : 0 < n)
    (hord : G.smul n Gbase = G.zero)
    (hs : s = (kinv * ((z + r * d) % n)) % n)
    (hkinv : (k * kinv) % n = 1 % n)
    (hsinv : (s * sinv) % n = 1 % n) :
    G.add (G.smul (ecdsaU1 n z sinv) Gbase)
          (G.smul (ecdsaU2 n r sinv) (G.smul d Gbase)) =
      G.smul k Gbase := by
  let u1 := ecdsaU1 n z sinv
  let u2 := ecdsaU2 n r sinv
  have hs' : s = (kinv * ((z + d * r) % n)) % n := by
    rw [← Nat.mul_comm r d]
    exact hs
  have hcong : (u1 + d * u2) % n = k % n := by
    dsimp [u1, u2, ecdsaU1, ecdsaU2]
    exact c5SchnorrScalarCongruence n z d r k kinv sinv s hs' hsinv hkinv
  have hsub : G.smul (d * u2) Gbase = G.smul u2 (G.smul d Gbase) := by
    rw [Nat.mul_comm d u2]
    exact G.smul_mul u2 d Gbase
  have hstep : G.add (G.smul u1 Gbase) (G.smul u2 (G.smul d Gbase)) =
      G.smul (u1 + d * u2) Gbase := by
    rw [← hsub, ← G.smul_add u1 (d * u2) Gbase]
  change G.add (G.smul u1 Gbase) (G.smul u2 (G.smul d Gbase)) = G.smul k Gbase
  rw [hstep]
  have hp1 := ecdsaSmul_period G n (u1 + d * u2) Gbase hn hord
  have hp2 := ecdsaSmul_period G n k Gbase hn hord
  rw [hp1, hp2, hcong]


-- Section 12.6: full DER integer and sequence parsing roundtrip

def ecdsaRawBytesBE (v : Nat) : List Nat :=
  if v = 0 then []
  else if v < 256 then [v]
  else ecdsaRawBytesBE (v / 256) ++ [v % 256]
termination_by v
decreasing_by
  have hpos : 0 < v := Nat.pos_of_ne_zero (by assumption)
  exact Nat.div_lt_self hpos (by decide)

theorem getD_append_left {xs ys : List Nat} {i : Nat} (h : i < xs.length) :
    (xs ++ ys).getD i 0 = xs.getD i 0 := by
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD]
  rw [List.getElem?_append_left h]

theorem ecdsaRawBytesBE_length_pos (v : Nat) (hv : 0 < v) :
    0 < (ecdsaRawBytesBE v).length := by
  rw [ecdsaRawBytesBE]
  have hvne : ¬ v = 0 := by omega
  simp only [hvne, ite_false]
  split
  · simp
  · simp only [List.length_append, List.length_singleton]
    omega

theorem ecdsaRawBytesBE_head_pos (v0 : Nat) : 0 < v0 →
    0 < (ecdsaRawBytesBE v0).getD 0 0 := by
  apply Nat.strongRecOn (motive := fun v => 0 < v → 0 < (ecdsaRawBytesBE v).getD 0 0) v0
  intro v ih hv
  rw [ecdsaRawBytesBE]
  have hvne : ¬ v = 0 := by omega
  simp only [hvne, ite_false]
  split
  · rename_i hs
    simp only [List.getD_cons_zero]
    omega
  · rename_i hns
    have hqpos : 0 < v / 256 := by
      apply Nat.pos_of_ne_zero
      intro h
      have hlt : v < 256 := by
        rw [Nat.div_eq_zero_iff_lt (by decide)] at h
        omega
      exact hns hlt
    have hqlt : v / 256 < v := Nat.div_lt_self hv (by decide)
    have hih := ih (v / 256) hqlt hqpos
    have hlen := ecdsaRawBytesBE_length_pos (v / 256) hqpos
    rw [getD_append_left (i := 0) (by omega : 0 < (ecdsaRawBytesBE (v / 256)).length)]
    exact hih

theorem ecdsaRawBytesBE_lt256 : ∀ v, ∀ b ∈ ecdsaRawBytesBE v, b < 256 := by
  intro v
  apply Nat.strongRecOn (motive := fun v => ∀ b ∈ ecdsaRawBytesBE v, b < 256) v
  intro v ih b hb
  rw [ecdsaRawBytesBE] at hb
  split at hb
  · simp at hb
  · split at hb
    · simp at hb
      subst hb
      omega
    · simp only [List.mem_append, List.mem_singleton] at hb
      rcases hb with hb | rfl
      · exact ih (v / 256) (Nat.div_lt_self (Nat.pos_of_ne_zero (by assumption)) (by decide))
          b hb
      · exact Nat.mod_lt v (by decide)


theorem dsaBytesToNatBE_append : ∀ (xs ys : List Nat),
    dsaBytesToNatBE (xs ++ ys) =
      dsaBytesToNatBE xs * 256 ^ ys.length + dsaBytesToNatBE ys := by
  intro xs ys
  induction xs with
  | nil => simp [dsaBytesToNatBE]
  | cons b bs ih =>
    simp only [List.cons_append, dsaBytesToNatBE, List.length_append, Nat.pow_add]
    rw [ih, ← Nat.mul_assoc, Nat.add_mul, Nat.add_assoc]

theorem ecdsaRawBytesBE_value (v0 : Nat) :
    dsaBytesToNatBE (ecdsaRawBytesBE v0) = v0 := by
  apply Nat.strongRecOn
    (motive := fun v => dsaBytesToNatBE (ecdsaRawBytesBE v) = v) v0
  intro v ih
  rw [ecdsaRawBytesBE]
  by_cases h0 : v = 0
  · simp [h0, dsaBytesToNatBE]
  · simp only [h0, ite_false]
    by_cases hs : v < 256
    · simp only [hs, ite_true, dsaBytesToNatBE, List.length_nil, Nat.pow_zero,
        Nat.mul_one, Nat.add_zero]
      exact Nat.mod_eq_of_lt hs
    · simp only [hs, ite_false]
      rw [dsaBytesToNatBE_append,
        ih (v / 256) (Nat.div_lt_self (Nat.pos_of_ne_zero h0) (by decide))]
      simp only [List.length_singleton, Nat.pow_one]
      have hsingle : dsaBytesToNatBE [v % 256] = v % 256 := by
        simp only [dsaBytesToNatBE, List.length_nil, Nat.pow_zero, Nat.mul_one,
          Nat.add_zero]
        exact Nat.mod_eq_of_lt (Nat.mod_lt v (by decide))
      rw [hsingle, Nat.mul_comm]
      exact Nat.div_add_mod v 256

theorem ecdsaRawBytesBE_length_le_pow (v0 : Nat) :
    ∀ (k : Nat), v0 < 256 ^ k → (ecdsaRawBytesBE v0).length ≤ k := by
  apply Nat.strongRecOn
    (motive := fun v => ∀ k, v < 256 ^ k → (ecdsaRawBytesBE v).length ≤ k) v0
  intro v ih k h
  rw [ecdsaRawBytesBE]
  cases k with
  | zero =>
      simp at h
      have hv0 : v = 0 := by omega
      subst hv0
      simp [ecdsaRawBytesBE]
  | succ k' =>
      simp only [Nat.pow_succ] at h
      by_cases h0 : v = 0
      · simp [h0]
      · simp only [h0, ite_false]
        by_cases hs : v < 256
        · simp only [hs, ite_true, List.length_singleton]
          omega
        · simp only [hs, ite_false, List.length_append, List.length_singleton]
          have hdiv : v / 256 < 256 ^ k' := by
            exact (Nat.div_lt_iff_lt_mul (by decide : 0 < 256)).mpr h
          have hih := ih (v / 256)
            (Nat.div_lt_self (Nat.pos_of_ne_zero h0) (by decide)) k' hdiv
          omega

def c5DerIntContent (v : Nat) : List Nat :=
  let raw := ecdsaRawBytesBE v
  if v = 0 then [0]
  else if 128 ≤ (raw.getD 0 0 &&& 255) then 0 :: raw else raw

theorem c5DerIntContent_zero : c5DerIntContent 0 = [0] := by
  unfold c5DerIntContent
  simp

theorem c5And255Eq (b : Nat) (hb : b < 256) : b &&& 255 = b := by
  rw [show (255 : Nat) = 2 ^ 8 - 1 by decide,
    Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt hb]

theorem ecdsaRawBytesBE_getD_lt256 (v : Nat) :
    (ecdsaRawBytesBE v).getD 0 0 < 256 := by
  rw [List.getD_eq_getElem?_getD]
  cases hraw : ecdsaRawBytesBE v with
  | nil => simp
  | cons b bs =>
      simp only [List.getElem?_cons_zero, Option.getD_some]
      exact ecdsaRawBytesBE_lt256 v b (by rw [hraw]; simp)

theorem c5DerIntContent_value (v : Nat) :
    dsaBytesToNatBE (c5DerIntContent v) = v := by
  unfold c5DerIntContent
  by_cases h0 : v = 0
  · subst h0
    simp [dsaBytesToNatBE]
  · simp only [h0, ite_false]
    by_cases hp : 128 ≤ (ecdsaRawBytesBE v).getD 0 0 &&& 255
    · simp only [hp, ite_true]
      simp only [dsaBytesToNatBE]
      rw [Nat.zero_mod, Nat.zero_mul, Nat.zero_add]
      exact ecdsaRawBytesBE_value v
    · simp only [hp, ite_false]
      exact ecdsaRawBytesBE_value v

theorem c5DerIntContent_length_le (v k : Nat) (h : v < 256 ^ k) :
    (c5DerIntContent v).length ≤ k + 1 := by
  unfold c5DerIntContent
  have hraw := ecdsaRawBytesBE_length_le_pow v k h
  by_cases h0 : v = 0
  · subst h0
    simp
  · simp only [h0, ite_false]
    by_cases hp : 128 ≤ (ecdsaRawBytesBE v).getD 0 0 &&& 255
    · simp only [hp, ite_true, List.length_cons]; omega
    · simp only [hp, ite_false]; omega

theorem c5DerIntContent_bytesOk (v : Nat) : bytesOk (c5DerIntContent v) := by
  unfold c5DerIntContent
  by_cases h0 : v = 0
  · subst h0
    exact bytesOk_cons (by decide) bytesOk_nil
  · simp only [h0, ite_false]
    by_cases hp : 128 ≤ (ecdsaRawBytesBE v).getD 0 0 &&& 255
    · simp only [hp, ite_true]
      apply bytesOk_cons (by decide)
      intro b hb
      exact ecdsaRawBytesBE_lt256 v b hb
    · simp only [hp, ite_false]
      intro b hb
      exact ecdsaRawBytesBE_lt256 v b hb

theorem c5DerIntContent_ok (v : Nat) : ecdsaDerIntContentOk (c5DerIntContent v) = true := by
  unfold c5DerIntContent
  by_cases h0 : v = 0
  · subst h0
    simp [ecdsaDerIntContentOk]
  · simp only [h0, ite_false]
    have hheadpos := ecdsaRawBytesBE_head_pos v (Nat.pos_of_ne_zero h0)
    have hheadlt := ecdsaRawBytesBE_getD_lt256 v
    cases hraw : ecdsaRawBytesBE v with
    | nil =>
        rw [hraw] at hheadpos
        simp at hheadpos
    | cons b bs =>
        have hb : b = (ecdsaRawBytesBE v).getD 0 0 := by
          rw [hraw]; simp
        have hget2 : (b :: bs).getD 0 0 = b := by simp
        rw [hget2]
        have hbpos : 0 < b := by rw [hb]; exact hheadpos
        have hblt : b < 256 := by rw [hb]; exact hheadlt
        have hand : b &&& 255 = b := c5And255Eq b hblt
        by_cases hp : 128 ≤ (b &&& 255)
        · simp only [hp, ite_true]
          have hp' : 128 ≤ (b &&& 255) := hp
          unfold ecdsaDerIntContentOk
          simp [hand]
          rw [hand] at hp
          exact hp
        · simp only [hp, ite_false]
          unfold ecdsaDerIntContentOk
          have hlt128 : (b &&& 255) < 128 := by omega
          have hne : (b &&& 255) ≠ 0 := by
            rw [hand]; omega
          simp [hlt128, hne]

theorem c5TakeAppendSelf (xs ys : List Nat) :
    (xs ++ ys).take xs.length = xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      simp only [List.length_cons, List.cons_append]
      simp [List.take, ih]

theorem c5DropAppendSelf (xs ys : List Nat) :
    (xs ++ ys).drop xs.length = ys := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      simp only [List.length_cons, List.cons_append]
      simp [List.drop, ih]

theorem c5DerIntContent_length_pos (v : Nat) : 0 < (c5DerIntContent v).length := by
  unfold c5DerIntContent
  by_cases h0 : v = 0
  · subst h0
    simp
  · simp only [h0, ite_false]
    have hp := ecdsaRawBytesBE_length_pos v (Nat.pos_of_ne_zero h0)
    split
    · simp only [List.length_cons]; omega
    · omega

def c5DerDecodeInt : List Nat → Option (Nat × List Nat)
  | [] => none
  | tag :: rest =>
      if (tag &&& 255) ≠ 2 then none
      else
        match ecdsaDerDecodeLengthModel rest with
        | none => none
        | some (len, rest2) =>
            if len = 0 then none
            else
              let content := rest2.take len
              let after := rest2.drop len
              if content.length = len ∧ ecdsaDerIntContentOk content = true then
                some (dsaBytesToNatBE content, after)
              else none

def c5DerIntEnc (v : Nat) : List Nat :=
  2 :: (ecdsaDerLengthModel (c5DerIntContent v).length ++ c5DerIntContent v)

theorem c5DerDecodeInt_enc (v : Nat) :
    ∀ rest, (c5DerIntContent v).length < 65536 →
      c5DerDecodeInt (c5DerIntEnc v ++ rest) = some (v, rest) := by
  intro rest hlen
  unfold c5DerDecodeInt c5DerIntEnc
  simp only [List.cons_append]
  have htag : ¬ ((2 : Nat) &&& 255 ≠ 2) := by decide
  rw [if_neg htag]
  rw [List.append_assoc]
  rw [ecdsaDerDecodeLength_roundtrip (c5DerIntContent v).length hlen
      ((c5DerIntContent v) ++ rest)]
  have hpos := c5DerIntContent_length_pos v
  have hne : ¬ (c5DerIntContent v).length = 0 := by omega
  simp only [hne, ite_false]
  have htake : (c5DerIntContent v ++ rest).take (c5DerIntContent v).length =
      c5DerIntContent v := c5TakeAppendSelf _ _
  have hdrop : (c5DerIntContent v ++ rest).drop (c5DerIntContent v).length =
      rest := c5DropAppendSelf _ _
  have hok := c5DerIntContent_ok v
  simp only [htake, hdrop, hok, and_true]
  simp
  rw [c5DerIntContent_value v]

def c5DerDecodeSig : List Nat → Option (Nat × Nat)
  | [] => none
  | tag :: rest =>
      if (tag &&& 255) ≠ 48 then none
      else
        match ecdsaDerDecodeLengthModel rest with
        | none => none
        | some (seqLen, rest2) =>
            if seqLen ≠ rest2.length then none
            else
              match c5DerDecodeInt rest2 with
              | none => none
              | some (r, rest3) =>
                  match c5DerDecodeInt rest3 with
                  | none => none
                  | some (s, rest4) =>
                      if rest4.length = 0 then some (r, s) else none

def c5DerSigEnc (r s : Nat) : List Nat :=
  let body := c5DerIntEnc r ++ c5DerIntEnc s
  48 :: (ecdsaDerLengthModel body.length ++ body)

theorem c5DerIntEnc_length_le (v : Nat) :
    (c5DerIntEnc v).length ≤ (c5DerIntContent v).length + 4 := by
  unfold c5DerIntEnc
  have h := ecdsaDerLengthModel_length_le (c5DerIntContent v).length
  simp only [List.length_cons, List.length_append]
  omega

theorem c5DerDecodeSig_enc (r s : Nat)
    (hr : r < 256 ^ 128) (hs : s < 256 ^ 128) :
    c5DerDecodeSig (c5DerSigEnc r s) = some (r, s) := by
  have hcr := c5DerIntContent_length_le r 128 hr
  have hcs := c5DerIntContent_length_le s 128 hs
  have hlenR : (c5DerIntContent r).length < 65536 := by omega
  have hlenS : (c5DerIntContent s).length < 65536 := by omega
  have hbodyLen : (c5DerIntEnc r ++ c5DerIntEnc s).length < 65536 := by
    rw [List.length_append]
    have h1 := c5DerIntEnc_length_le r
    have h2 := c5DerIntEnc_length_le s
    omega
  unfold c5DerSigEnc c5DerDecodeSig
  have htag : ¬ ((48 : Nat) &&& 255 ≠ 48) := by decide
  simp only [htag, ite_false]
  rw [ecdsaDerDecodeLength_roundtrip _ hbodyLen]
  dsimp only
  have hne : ¬ ((c5DerIntEnc r ++ c5DerIntEnc s).length ≠
      (c5DerIntEnc r ++ c5DerIntEnc s).length) := by
    intro h
    exact h rfl
  rw [if_neg hne]
  rw [c5DerDecodeInt_enc r (c5DerIntEnc s) hlenR]
  dsimp only
  have hdecS : c5DerDecodeInt (c5DerIntEnc s) = some (s, []) := by
    have h := c5DerDecodeInt_enc s [] hlenS
    simpa using h
  rw [hdecS]
  simp


-- Section 12.7: X25519 16-limb carry passes preserve value modulo p

def x25519P : Nat := 2 ^ 255 - 19

def x25519FeVal : List Nat → Nat
  | [] => 0
  | a :: rest => a + 65536 * x25519FeVal rest

def x25519CarryScan : Nat → List Nat → List Nat × Nat
  | carry, [] => ([], carry)
  | carry, a :: rest =>
      let v := a + carry
      let r := x25519CarryScan (v / 65536) rest
      (v % 65536 :: r.1, r.2)

def x25519CarryPass (limbs : List Nat) : List Nat :=
  match x25519CarryScan 0 limbs with
  | ([], _) => []
  | (a :: rest, c) => (a + 38 * c) :: rest

def x25519CarryPasses : Nat → List Nat → List Nat
  | 0, limbs => limbs
  | n + 1, limbs => x25519CarryPasses n (x25519CarryPass limbs)

theorem x25519CarryScan_length (carry : Nat) :
    ∀ (limbs : List Nat), (x25519CarryScan carry limbs).1.length = limbs.length := by
  intro limbs
  induction limbs generalizing carry with
  | nil => rfl
  | cons a rest ih =>
      unfold x25519CarryScan
      dsimp only
      rw [List.length_cons, ih ((a + carry) / 65536), List.length_cons]

theorem x25519CarryScan_val (carry : Nat) :
    ∀ (limbs : List Nat),
      x25519FeVal (x25519CarryScan carry limbs).1 +
        65536 ^ limbs.length * (x25519CarryScan carry limbs).2 =
      x25519FeVal limbs + carry := by
  intro limbs
  induction limbs generalizing carry with
  | nil => simp [x25519CarryScan, x25519FeVal]
  | cons a rest ih =>
      unfold x25519CarryScan
      dsimp only
      simp only [List.length_cons, x25519FeVal]
      let r := x25519CarryScan ((a + carry) / 65536) rest
      have hrec := ih ((a + carry) / 65536)
      have hpow : 65536 ^ (rest.length + 1) = 65536 * 65536 ^ rest.length := by
        rw [Nat.pow_succ, Nat.mul_comm]
      rw [hpow, Nat.mul_assoc]
      have hcombine : 65536 * x25519FeVal r.1 +
          65536 * (65536 ^ rest.length * r.2) =
          65536 * (x25519FeVal r.1 + 65536 ^ rest.length * r.2) := by
        rw [Nat.mul_add]
      change (a + carry) % 65536 + 65536 * x25519FeVal r.1 +
        65536 * (65536 ^ rest.length * r.2) = a + 65536 * x25519FeVal rest + carry
      rw [Nat.add_assoc, hcombine]
      have hrec' : x25519FeVal r.1 + 65536 ^ rest.length * r.2 =
          x25519FeVal rest + (a + carry) / 65536 := hrec
      rw [hrec']
      rw [Nat.mul_add]
      have hdm := Nat.mod_add_div (a + carry) 65536
      have hperm : (a + carry) % 65536 +
          (65536 * x25519FeVal rest + 65536 * ((a + carry) / 65536)) =
          ((a + carry) % 65536 + 65536 * ((a + carry) / 65536)) +
            65536 * x25519FeVal rest := by ac_rfl
      rw [hperm, hdm]
      ac_rfl

theorem x25519CarryPass_length (limbs : List Nat) :
    (x25519CarryPass limbs).length = limbs.length := by
  unfold x25519CarryPass
  have hlen := x25519CarryScan_length 0 limbs
  cases hscan : x25519CarryScan 0 limbs with
  | mk out c =>
      rw [hscan] at hlen
      cases out with
      | nil =>
          simp only [List.length_nil] at hlen ⊢
          omega
      | cons a rest =>
          simp only [List.length_cons] at hlen ⊢
          exact hlen

theorem x25519Pow65536_16 : (65536 : Nat) ^ 16 = 2 ^ 256 := by
  rw [show (65536 : Nat) = 2 ^ 16 by decide, ← Nat.pow_mul]

theorem x25519TwoPow256_eq : (2 : Nat) ^ 256 = 2 * x25519P + 38 := by
  have h255 : (2 : Nat) ^ 255 = x25519P + 19 := by
    unfold x25519P
    have hpos : 19 ≤ (2 : Nat) ^ 255 := by decide
    omega
  rw [show (256 : Nat) = 255 + 1 by decide, Nat.pow_succ, h255]
  omega

theorem x25519CarryPass_val_mod (limbs : List Nat) (hlen : limbs.length = 16) :
    x25519FeVal (x25519CarryPass limbs) % x25519P =
      x25519FeVal limbs % x25519P := by
  have hscanlen := x25519CarryScan_length 0 limbs
  have hscanval := x25519CarryScan_val 0 limbs
  cases hscan : x25519CarryScan 0 limbs with
  | mk out c =>
      rw [hscan] at hscanlen hscanval
      cases out with
      | nil =>
          simp only [List.length_nil] at hscanlen
          omega
      | cons a rest =>
          simp only [List.length_cons] at hscanlen
          simp only [x25519FeVal] at hscanval
          rw [hlen, x25519Pow65536_16, x25519TwoPow256_eq] at hscanval
          simp only [Nat.add_zero] at hscanval
          have hpass : x25519CarryPass limbs = (a + 38 * c) :: rest := by
            unfold x25519CarryPass
            rw [hscan]
          rw [hpass]
          simp only [x25519FeVal]
          -- hscanval: a + 65536*val rest + (2*p+38)*c = val limbs
          have hval : x25519FeVal limbs = (a + 38 * c + 65536 * x25519FeVal rest) +
              x25519P * (2 * c) := by
            rw [← hscanval]
            have hdist : (2 * x25519P + 38) * c = x25519P * (2 * c) + 38 * c := by
              rw [Nat.add_mul]
              have hmul : (2 : Nat) * x25519P * c = x25519P * (2 * c) := by ac_rfl
              rw [hmul]
            rw [hdist]
            ac_rfl
          rw [hval]
          have hmod := Nat.add_mul_mod_self_left
            (a + 38 * c + 65536 * x25519FeVal rest) x25519P (2 * c)
          rw [hmod]

theorem x25519CarryPasses_length (n : Nat) (limbs : List Nat) :
    (x25519CarryPasses n limbs).length = limbs.length := by
  induction n generalizing limbs with
  | zero => rfl
  | succ n ih =>
      rw [x25519CarryPasses, ih (x25519CarryPass limbs), x25519CarryPass_length]

theorem x25519CarryPasses_val_mod (n : Nat) (limbs : List Nat)
    (hlen : limbs.length = 16) :
    x25519FeVal (x25519CarryPasses n limbs) % x25519P =
      x25519FeVal limbs % x25519P := by
  induction n generalizing limbs with
  | zero => rfl
  | succ n ih =>
      rw [x25519CarryPasses]
      have hlen' : (x25519CarryPass limbs).length = 16 := by
        rw [x25519CarryPass_length, hlen]
      have h1 := ih (x25519CarryPass limbs) hlen'
      have h2 := x25519CarryPass_val_mod limbs hlen
      exact h1.trans h2

/-! ## 13. ML-KEM KEM loop/layout model and ML-DSA sign/verify loops -/

def mlkemPkSizeM (k : Nat) : Nat := 384 * k + 32
def mlkemSkSizeM (k : Nat) : Nat := 768 * k + 96
def mlkemCtSizeM (k du dv : Nat) : Nat := 32 * (du * k + dv)

theorem mlkemPkSizeM_512 : mlkemPkSizeM 2 = 800 := by decide
theorem mlkemPkSizeM_768 : mlkemPkSizeM 3 = 1184 := by decide
theorem mlkemPkSizeM_1024 : mlkemPkSizeM 4 = 1568 := by decide
theorem mlkemSkSizeM_512 : mlkemSkSizeM 2 = 1632 := by decide
theorem mlkemSkSizeM_768 : mlkemSkSizeM 3 = 2400 := by decide
theorem mlkemSkSizeM_1024 : mlkemSkSizeM 4 = 3168 := by decide
theorem mlkemCtSizeM_512 : mlkemCtSizeM 2 10 4 = 768 := by decide
theorem mlkemCtSizeM_768 : mlkemCtSizeM 3 10 4 = 1088 := by decide
theorem mlkemCtSizeM_1024 : mlkemCtSizeM 4 11 5 = 1568 := by decide

structure MlkemKemPrimitivesM where
  H : List Nat → List Nat
  G : List Nat → List Nat
  enc : List Nat → List Nat → List Nat → List Nat
  dec : List Nat → List Nat → List Nat
  rej : List Nat → List Nat → List Nat

def mlkemFoSsM (P : MlkemKemPrimitivesM) (pk m : List Nat) : List Nat :=
  (P.G (m ++ P.H pk)).take 32

def mlkemFoRSeedM (P : MlkemKemPrimitivesM) (pk m : List Nat) : List Nat :=
  (P.G (m ++ P.H pk)).drop 32 |>.take 32

def mlkemFoCiphertextM (P : MlkemKemPrimitivesM) (pk m : List Nat) : List Nat :=
  P.enc pk m (mlkemFoRSeedM P pk m)

def mlkemEncapsM (P : MlkemKemPrimitivesM) (pk m : List Nat) :
    List Nat × List Nat :=
  (mlkemFoSsM P pk m, mlkemFoCiphertextM P pk m)

def mlkemDecapsM (P : MlkemKemPrimitivesM) (sk pk c : List Nat) : List Nat :=
  let m' := P.dec sk c
  if mlkemFoCiphertextM P pk m' = c then mlkemFoSsM P pk m' else P.rej sk c

theorem mlkemFoSsM_length (P : MlkemKemPrimitivesM) (pk m : List Nat)
    (hG : ∀ x, 32 ≤ (P.G x).length) :
    (mlkemFoSsM P pk m).length = 32 := by
  unfold mlkemFoSsM
  rw [List.length_take, Nat.min_eq_left (hG _)]

theorem mlkemDecaps_encaps (P : MlkemKemPrimitivesM) (sk pk m : List Nat)
    (hdec : P.dec sk (mlkemFoCiphertextM P pk m) = m) :
    mlkemDecapsM P sk pk (mlkemFoCiphertextM P pk m) =
      mlkemFoSsM P pk m := by
  unfold mlkemDecapsM
  rw [hdec]
  simp [mlkemFoCiphertextM]

theorem mlkemDecaps_implicit_reject (P : MlkemKemPrimitivesM) (sk pk c m : List Nat)
    (hdec : P.dec sk c = m)
    (hmis : mlkemFoCiphertextM P pk m ≠ c) :
    mlkemDecapsM P sk pk c = P.rej sk c := by
  unfold mlkemDecapsM
  rw [hdec]
  simp [hmis]

theorem mlkemDecapsM_length (P : MlkemKemPrimitivesM) (sk pk c : List Nat)
    (hG : ∀ x, 32 ≤ (P.G x).length)
    (hrej : ∀ x y, (P.rej x y).length = 32) :
    (mlkemDecapsM P sk pk c).length = 32 := by
  unfold mlkemDecapsM
  dsimp only
  split
  · exact mlkemFoSsM_length P pk (P.dec sk c) hG
  · exact hrej sk c

theorem mlkemEncapsM_fst_length (P : MlkemKemPrimitivesM) (pk m : List Nat)
    (hG : ∀ x, 32 ≤ (P.G x).length) :
    (mlkemEncapsM P pk m).1.length = 32 :=
  mlkemFoSsM_length P pk m hG

def mlkemDecapsBatchM (P : MlkemKemPrimitivesM) (sk pk : List Nat) :
    List (List Nat) → List (List Nat)
  | [] => []
  | c :: cs => mlkemDecapsM P sk pk c :: mlkemDecapsBatchM P sk pk cs

theorem mlkemDecapsBatchM_length (P : MlkemKemPrimitivesM) (sk pk : List Nat)
    (cts : List (List Nat)) :
    (mlkemDecapsBatchM P sk pk cts).length = cts.length := by
  induction cts with
  | nil => rfl
  | cons c cs ih => simp [mlkemDecapsBatchM, ih]

theorem mlkemDecapsBatchM_all_length (P : MlkemKemPrimitivesM) (sk pk : List Nat)
    (cts : List (List Nat)) (hG : ∀ x, 32 ≤ (P.G x).length)
    (hrej : ∀ x y, (P.rej x y).length = 32) :
    ∀ out ∈ mlkemDecapsBatchM P sk pk cts, out.length = 32 := by
  induction cts with
  | nil => intro out ho; simp [mlkemDecapsBatchM] at ho
  | cons c cs ih =>
      intro out ho
      simp only [mlkemDecapsBatchM, List.mem_cons] at ho
      rcases ho with rfl | ho
      · exact mlkemDecapsM_length P sk pk c hG hrej
      · exact ih out ho

/-- Rejection-sampling sign loop: try counters until one attempt succeeds. -/
def mldsaSignLoopM (attempt : Nat → Option (List Nat)) :
    Nat → Nat → Option (List Nat)
  | 0, _ => none
  | fuel + 1, ctr =>
      match attempt ctr with
      | some sig => some sig
      | none => mldsaSignLoopM attempt fuel (ctr + 1)

theorem mldsaSignLoopM_sound (attempt : Nat → Option (List Nat)) :
    ∀ (fuel ctr : Nat) (sig : List Nat),
      mldsaSignLoopM attempt fuel ctr = some sig →
        ∃ c, ctr ≤ c ∧ c < ctr + fuel ∧ attempt c = some sig := by
  intro fuel
  induction fuel with
  | zero =>
      intro ctr sig h
      simp [mldsaSignLoopM] at h
  | succ fuel ih =>
      intro ctr sig h
      unfold mldsaSignLoopM at h
      cases hatt : attempt ctr with
      | none =>
          simp only [hatt] at h
          obtain ⟨d, hd1, hd2, hd3⟩ := ih (ctr + 1) sig h
          refine ⟨d, ?_, ?_, hd3⟩
          · exact Nat.le_trans (Nat.le_succ ctr) hd1
          · exact Nat.lt_of_lt_of_le hd2 (by omega)
      | some s =>
          simp only [hatt, Option.some.injEq] at h
          subst h
          exact ⟨ctr, by omega, by omega, hatt⟩

theorem mldsaSignLoopM_none_of_all_none (attempt : Nat → Option (List Nat))
    (fuel ctr : Nat) (hall : ∀ c, ctr ≤ c → c < ctr + fuel → attempt c = none) :
    mldsaSignLoopM attempt fuel ctr = none := by
  induction fuel generalizing ctr with
  | zero => rfl
  | succ fuel ih =>
      unfold mldsaSignLoopM
      have hctr : attempt ctr = none := hall ctr (by omega) (by omega)
      simp only [hctr]
      apply ih (ctr + 1)
      intro c hc1 hc2
      exact hall c (by omega) (by omega)

def mldsaSigSplitM (p : MldsaParams) (sig : List Nat) : List Nat × List Nat :=
  (sig.take (mldsaSigHintOffset p), sig.drop (mldsaSigHintOffset p))

theorem mldsaSigSplitM_reassemble (p : MldsaParams) (sig : List Nat) :
    (mldsaSigSplitM p sig).1 ++ (mldsaSigSplitM p sig).2 = sig :=
  List.take_append_drop _ _

theorem mldsaSigSplitM_fst_length (p : MldsaParams) (sig : List Nat) :
    (mldsaSigSplitM p sig).1.length =
      Nat.min (mldsaSigHintOffset p) sig.length := by
  simp [mldsaSigSplitM]

theorem mldsaSigSplitM_fst_length_of_gate (p : MldsaParams) (mu pk sig : List Nat)
    (h : mldsaVerifyInternalGate p mu pk sig = true) :
    (mldsaSigSplitM p sig).1.length = mldsaSigHintOffset p := by
  have hk := mldsaVerifyInternalGate_implies_params p mu pk sig h
  have hs := ((mldsaVerifyInternalGate_iff p mu pk sig).mp h).2.2.2
  rw [mldsaSigSplitM_fst_length, hs,
    ← mldsaSigLayoutLength_eq_sigSize p hk]
  exact Nat.min_eq_left (by unfold mldsaSigLayoutLength; omega)

def mldsaVerifyLoopM (verifySig : List Nat → Bool) (p : MldsaParams)
    (mu pk sig : List Nat) : Bool :=
  mldsaVerifyInternalGate p mu pk sig && verifySig sig

theorem mldsaVerifyLoopM_iff (verifySig : List Nat → Bool) (p : MldsaParams)
    (mu pk sig : List Nat) :
    mldsaVerifyLoopM verifySig p mu pk sig = true ↔
      mldsaVerifyInternalGate p mu pk sig = true ∧ verifySig sig = true := by
  unfold mldsaVerifyLoopM
  rw [Bool.and_eq_true]

theorem mldsaVerifyLoopM_gate (verifySig : List Nat → Bool) (p : MldsaParams)
    (mu pk sig : List Nat)
    (h : mldsaVerifyLoopM verifySig p mu pk sig = true) :
    mldsaVerifyInternalGate p mu pk sig = true :=
  ((mldsaVerifyLoopM_iff verifySig p mu pk sig).mp h).1

theorem mldsaVerifyLoopM_layout (verifySig : List Nat → Bool) (p : MldsaParams)
    (mu pk sig : List Nat)
    (h : mldsaVerifyLoopM verifySig p mu pk sig = true) :
    sig.length = mldsaSigLayoutLength p :=
  mldsaVerifyInternalGate_signature_layout p mu pk sig
    (mldsaVerifyLoopM_gate verifySig p mu pk sig h)

theorem mldsaVerifyLoopM_bad_sig_length (verifySig : List Nat → Bool)
    (p : MldsaParams) (mu pk sig : List Nat)
    (h : sig.length ≠ p.sigSize) :
    mldsaVerifyLoopM verifySig p mu pk sig = false := by
  unfold mldsaVerifyLoopM
  have hg : mldsaVerifyInternalGate p mu pk sig = false := by
    unfold mldsaVerifyInternalGate
    simp [h]
  rw [hg]
  rfl

theorem mldsaVerifyLoopM_accept (verifySig : List Nat → Bool) (p : MldsaParams)
    (mu pk sig : List Nat)
    (hg : mldsaVerifyInternalGate p mu pk sig = true)
    (hv : verifySig sig = true) :
    mldsaVerifyLoopM verifySig p mu pk sig = true :=
  (mldsaVerifyLoopM_iff verifySig p mu pk sig).mpr ⟨hg, hv⟩

theorem mldsaSignLoopM_some_gate (attempt : Nat → Option (List Nat))
    (verifySig : List Nat → Bool) (p : MldsaParams) (mu pk : List Nat)
    (sig : List Nat) (fuel : Nat)
    (hloop : mldsaSignLoopM attempt fuel 0 = some sig)
    (hgate : mldsaVerifyInternalGate p mu pk sig = true)
    (hverify : verifySig sig = true) :
    mldsaVerifyLoopM verifySig p mu pk sig = true :=
  mldsaVerifyLoopM_accept verifySig p mu pk sig hgate hverify
