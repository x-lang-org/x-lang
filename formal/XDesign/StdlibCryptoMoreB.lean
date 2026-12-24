import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 1200000

namespace XDesign.Stdlib.CryptoMoreB

/-!
# X stdlib crypto contracts: low-coverage modules complementary pass

Lean 4 core-only (Init) models and machine-checked contracts for pure
computable pieces of:

* `stdlib/ext/crypto/rsa.x`
* `stdlib/ext/crypto/ecdsa.x`
* `stdlib/ext/crypto/sha3.x`
* `stdlib/ext/crypto/elliptic.x`
* `stdlib/core/data/hashif.x`
* `stdlib/core/data/hash2x.x`

All six modules have substantial coverage in `StdlibCrypto2/3/5.lean`,
`StdlibCompatLang.lean` and `StdlibData2.lean`.  This file deliberately targets
complementary surface: RSA hash dispatch and DigestInfo prefixes, session-key
fallback, key equality fields, PSS em-length/top-bit/DB-view/separator/salt
checks, precomputation and multi-prime gate/first-prime-bit scheduling; ECDSA
digest dispatch, nonce input framing and scalar reduction, retry-loop
success/failure/soundness, verify-flow characterization, ECDH and private-key
byte-length/range gates; SHA3 rate/size table and lane counts, absorb block and
remainder decomposition, SHAKE init/write/reset/read state contracts, state
marshaling/header layout, SHAKE unmarshal offset byte and new kind tables;
elliptic curve shape/encoded lengths, `p mod 4` branch table, Jacobian add
branch classification and affine conversion contracts, scalar bit schedule and
preconditions, `p - r` square congruence, compressed-y selection/parity and
compressed on-curve law; hashif cross-interface Sum32/Sum64 equalities and XOF
prefix-fill byte-index/tail-preservation laws; and hash2x byte-masking
equivalence, writer key preservation, string-write append composition and
key-swap state symmetry.

Cryptographic hardness, Keccak permutation internals, bigint field arithmetic
below the modular model, mutable aliasing, constant-time behavior and runtime
FFI are not modelled.  See `formal/ProofLedgerCryptoMoreB.md` for conventions,
source citations and the full gap list.
-/

/-! ## Part 1. RSA (`stdlib/ext/crypto/rsa.x`) -/

/-! ### 1.1 Hash algorithm dispatch and DigestInfo prefixes -/

/-- `rsa_digest_prefix` / `rsa_hash` / `rsa_hash_len` algorithm selection
(`rsa.x:79-112`, `319-325`).  1, 224, 256, 384, 512 denote SHA families; unknown
kinds default to SHA-256 as in every source branch. -/
def rsaHashAlgM (hashKind : String) : Nat :=
  if hashKind = "SHA-1" ∨ hashKind = "SHA1" then 1
  else if hashKind = "SHA-224" ∨ hashKind = "SHA224" then 224
  else if hashKind = "SHA-256" ∨ hashKind = "SHA256" then 256
  else if hashKind = "SHA-384" ∨ hashKind = "SHA384" then 384
  else if hashKind = "SHA-512" ∨ hashKind = "SHA512" then 512
  else 256

theorem rsaHashAlg_spec :
    rsaHashAlgM "SHA-1" = 1 ∧ rsaHashAlgM "SHA1" = 1 ∧
    rsaHashAlgM "SHA-224" = 224 ∧ rsaHashAlgM "SHA224" = 224 ∧
    rsaHashAlgM "SHA-256" = 256 ∧ rsaHashAlgM "SHA256" = 256 ∧
    rsaHashAlgM "SHA-384" = 384 ∧ rsaHashAlgM "SHA384" = 384 ∧
    rsaHashAlgM "SHA-512" = 512 ∧ rsaHashAlgM "SHA512" = 512 ∧
    (∀ k : String, k ≠ "SHA-1" → k ≠ "SHA1" → k ≠ "SHA-224" →
      k ≠ "SHA224" → k ≠ "SHA-256" → k ≠ "SHA256" → k ≠ "SHA-384" →
      k ≠ "SHA384" → k ≠ "SHA-512" → k ≠ "SHA512" →
      rsaHashAlgM k = 256) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, ?_⟩
  intro k h1 h2 h3 h4 h5 h6 h7 h8 h9 h10
  unfold rsaHashAlgM
  by_cases c1 : k = "SHA-1" ∨ k = "SHA1"
  · rcases c1 with h | h
    · exact False.elim (h1 h)
    · exact False.elim (h2 h)
  rw [ite_eq_right c1]
  by_cases c2 : k = "SHA-224" ∨ k = "SHA224"
  · rcases c2 with h | h
    · exact False.elim (h3 h)
    · exact False.elim (h4 h)
  rw [ite_eq_right c2]
  by_cases c3 : k = "SHA-256" ∨ k = "SHA256"
  · rcases c3 with h | h
    · exact False.elim (h5 h)
    · exact False.elim (h6 h)
  rw [ite_eq_right c3]
  by_cases c4 : k = "SHA-384" ∨ k = "SHA384"
  · rcases c4 with h | h
    · exact False.elim (h7 h)
    · exact False.elim (h8 h)
  rw [ite_eq_right c4]
  by_cases c5 : k = "SHA-512" ∨ k = "SHA512"
  · rcases c5 with h | h
    · exact False.elim (h9 h)
    · exact False.elim (h10 h)
  rw [ite_eq_right c5]

/-- DigestInfo DER prefix bytes (`rsa_digest_prefix`, `rsa.x:79-96`). -/
def rsaDigestPrefixM (hashKind : String) : List Nat :=
  if hashKind = "SHA-1" ∨ hashKind = "SHA1" then
    [48, 33, 48, 9, 6, 5, 43, 14, 3, 2, 26, 5, 0, 4, 20]
  else if hashKind = "SHA-224" ∨ hashKind = "SHA224" then
    [48, 45, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 4, 5, 0, 4, 28]
  else if hashKind = "SHA-256" ∨ hashKind = "SHA256" then
    [48, 49, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 1, 5, 0, 4, 32]
  else if hashKind = "SHA-384" ∨ hashKind = "SHA384" then
    [48, 65, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 2, 5, 0, 4, 48]
  else if hashKind = "SHA-512" ∨ hashKind = "SHA512" then
    [48, 81, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 3, 5, 0, 4, 64]
  else
    [48, 49, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 1, 5, 0, 4, 32]

/-- `rsa_digest_prefix` exact bytes, DER tag and digest-size suffix. -/
theorem rsaDigestPrefix_spec :
    rsaDigestPrefixM "SHA-1" =
      [48, 33, 48, 9, 6, 5, 43, 14, 3, 2, 26, 5, 0, 4, 20] ∧
    rsaDigestPrefixM "SHA1" = rsaDigestPrefixM "SHA-1" ∧
    rsaDigestPrefixM "SHA-224" =
      [48, 45, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 4, 5, 0, 4, 28] ∧
    rsaDigestPrefixM "SHA224" = rsaDigestPrefixM "SHA-224" ∧
    rsaDigestPrefixM "SHA-256" =
      [48, 49, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 1, 5, 0, 4, 32] ∧
    rsaDigestPrefixM "SHA256" = rsaDigestPrefixM "SHA-256" ∧
    rsaDigestPrefixM "SHA-384" =
      [48, 65, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 2, 5, 0, 4, 48] ∧
    rsaDigestPrefixM "SHA384" = rsaDigestPrefixM "SHA-384" ∧
    rsaDigestPrefixM "SHA-512" =
      [48, 81, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 3, 5, 0, 4, 64] ∧
    rsaDigestPrefixM "SHA512" = rsaDigestPrefixM "SHA-512" ∧
    rsaDigestPrefixM "MD5" = rsaDigestPrefixM "SHA-256" ∧
    (∀ b : Nat, b ∈ rsaDigestPrefixM "SHA-1" → b < 256) ∧
    (∀ b : Nat, b ∈ rsaDigestPrefixM "SHA-224" → b < 256) ∧
    (∀ b : Nat, b ∈ rsaDigestPrefixM "SHA-256" → b < 256) ∧
    (∀ b : Nat, b ∈ rsaDigestPrefixM "SHA-384" → b < 256) ∧
    (∀ b : Nat, b ∈ rsaDigestPrefixM "SHA-512" → b < 256) ∧
    (rsaDigestPrefixM "SHA-1").length = 15 ∧
    (rsaDigestPrefixM "SHA-224").length = 19 ∧
    (rsaDigestPrefixM "SHA-256").length = 19 ∧
    (rsaDigestPrefixM "SHA-384").length = 19 ∧
    (rsaDigestPrefixM "SHA-512").length = 19 := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide, by decide⟩
  · intro b hb
    have hall : [48, 33, 48, 9, 6, 5, 43, 14, 3, 2, 26, 5, 0, 4, 20].all
        (fun x => decide (x < 256)) = true := by decide
    exact of_decide_eq_true (List.all_eq_true.mp hall b hb)
  · intro b hb
    have hall : [48, 45, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 4, 5, 0, 4, 28].all
        (fun x => decide (x < 256)) = true := by decide
    exact of_decide_eq_true (List.all_eq_true.mp hall b hb)
  · intro b hb
    have hall : [48, 49, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 1, 5, 0, 4, 32].all
        (fun x => decide (x < 256)) = true := by decide
    exact of_decide_eq_true (List.all_eq_true.mp hall b hb)
  · intro b hb
    have hall : [48, 65, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 2, 5, 0, 4, 48].all
        (fun x => decide (x < 256)) = true := by decide
    exact of_decide_eq_true (List.all_eq_true.mp hall b hb)
  · intro b hb
    have hall : [48, 81, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 3, 5, 0, 4, 64].all
        (fun x => decide (x < 256)) = true := by decide
    exact of_decide_eq_true (List.all_eq_true.mp hall b hb)

/-! ### 1.2 Session key fallback and key equality -/

/-- `rsa_decrypt_pkcs1v15_session_key` selection (`rsa.x:462-474`): decrypt
correctness is abstracted to `Option`; fallback is returned on error or length
mismatch. -/
def rsaSessionKeyPickM (decrypted : Option (List Nat)) (keyLen : Int)
    (fallback : List Nat) : List Nat :=
  match decrypted with
  | none => fallback
  | some plain => if (plain.length : Int) = keyLen then plain else fallback

theorem rsaSessionKeyPick_spec (keyLen : Int) (fallback plain : List Nat) :
    rsaSessionKeyPickM none keyLen fallback = fallback ∧
    ((plain.length : Int) = keyLen →
      rsaSessionKeyPickM (some plain) keyLen fallback = plain) ∧
    ((plain.length : Int) ≠ keyLen →
      rsaSessionKeyPickM (some plain) keyLen fallback = fallback) ∧
    (keyLen < 0 → rsaSessionKeyPickM (some plain) keyLen fallback = fallback) := by
  refine ⟨rfl, ?_, ?_, ?_⟩
  · intro h
    simp [rsaSessionKeyPickM, h]
  · intro h
    simp [rsaSessionKeyPickM, h]
  · intro hneg
    have hne : (plain.length : Int) ≠ keyLen := by omega
    simp [rsaSessionKeyPickM, hne]

structure RsaPubKeyB where
  n : Nat
  e : Nat
  deriving DecidableEq

structure RsaPrivKeyB where
  public_key : RsaPubKeyB
  d : Nat
  p : Nat
  q : Nat
  deriving DecidableEq

/-- `rsa_public_key_equal` (`rsa.x:292-294`). -/
def rsaPublicKeyEqualM (a b : RsaPubKeyB) : Bool :=
  (a.n == b.n) && (a.e == b.e)

/-- `rsa_private_key_equal` (`rsa.x:296-298`). -/
def rsaPrivateKeyEqualM (a b : RsaPrivKeyB) : Bool :=
  rsaPublicKeyEqualM a.public_key b.public_key && (a.d == b.d)

theorem rsaPublicKeyEqual_spec (a b : RsaPubKeyB) :
    rsaPublicKeyEqualM a b = true ↔ a.n = b.n ∧ a.e = b.e := by
  unfold rsaPublicKeyEqualM
  simp only [Bool.and_eq_true, beq_iff_eq]

theorem rsaPrivateKeyEqual_spec (a b : RsaPrivKeyB) :
    rsaPrivateKeyEqualM a b = true ↔
      a.public_key.n = b.public_key.n ∧
      a.public_key.e = b.public_key.e ∧
      a.d = b.d := by
  unfold rsaPrivateKeyEqualM rsaPublicKeyEqualM
  simp only [Bool.and_eq_true, beq_iff_eq]
  constructor
  · intro h
    rcases h with ⟨⟨h1, h2⟩, h3⟩
    exact ⟨h1, h2, h3⟩
  · intro h
    rcases h with ⟨h1, h2, h3⟩
    exact ⟨⟨h1, h2⟩, h3⟩

/-! ### 1.3 PSS em-length, unused bits, top-bit clearing and DB view -/

/-- `em_bits = mod_bits - 1` (`rsa.x:487-489`, `547-549`). -/
def rsaPssEmBitsM (modBits : Nat) : Nat := modBits - 1

/-- `em_len = (em_bits + 7) / 8`. -/
def rsaPssEmLenM (modBits : Nat) : Nat := (rsaPssEmBitsM modBits + 7) / 8

/-- `unused = 8 * em_len - em_bits`. -/
def rsaPssUnusedM (modBits : Nat) : Nat :=
  8 * rsaPssEmLenM modBits - rsaPssEmBitsM modBits

theorem rsaPssEmParams_spec :
    (∀ modBits : Nat, 1 ≤ modBits →
      rsaPssEmBitsM modBits = modBits - 1 ∧
      rsaPssEmBitsM modBits ≤ 8 * rsaPssEmLenM modBits ∧
      8 * rsaPssEmLenM modBits < rsaPssEmBitsM modBits + 8 ∧
      rsaPssUnusedM modBits < 8 ∧
      rsaPssEmLenM modBits = (modBits + 6) / 8) ∧
    rsaPssEmBitsM 1024 = 1023 ∧ rsaPssEmLenM 1024 = 128 ∧
      rsaPssUnusedM 1024 = 1 ∧
    rsaPssEmBitsM 2048 = 2047 ∧ rsaPssEmLenM 2048 = 256 ∧
      rsaPssUnusedM 2048 = 1 ∧
    rsaPssEmBitsM 2049 = 2048 ∧ rsaPssEmLenM 2049 = 256 ∧
      rsaPssUnusedM 2049 = 0 ∧
    rsaPssEmBitsM 3072 = 3071 ∧ rsaPssEmLenM 3072 = 384 ∧
      rsaPssUnusedM 3072 = 1 ∧
    rsaPssEmBitsM 521 = 520 ∧ rsaPssEmLenM 521 = 65 ∧
      rsaPssUnusedM 521 = 0 ∧
    rsaPssEmBitsM 1 = 0 ∧ rsaPssEmLenM 1 = 0 ∧ rsaPssUnusedM 1 = 0 := by
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  intro modBits h
  have he : rsaPssEmBitsM modBits = modBits - 1 := rfl
  have hel : rsaPssEmLenM modBits = (modBits - 1 + 7) / 8 := rfl
  have hu : rsaPssUnusedM modBits =
      8 * ((modBits - 1 + 7) / 8) - (modBits - 1) := rfl
  rw [he, hel, hu]
  have hsub : modBits - 1 + 7 = modBits + 6 := by omega
  rw [hsub]
  have hdm := Nat.div_add_mod (modBits + 6) 8
  have hmod : (modBits + 6) % 8 < 8 := Nat.mod_lt _ (by decide)
  refine ⟨rfl, ?_, ?_, ?_, rfl⟩
  · omega
  · omega
  · omega

/-- `rsa_pss_clear_top_bits` (`rsa.x:476-482`): clear the high `unused` bits of
the first byte. -/
def rsaPssClearTopBitsB : List Nat → Nat → List Nat
  | [], _ => []
  | b :: rest, unused =>
      if unused > 0 then ((b &&& 255) &&& (255 >>> unused)) :: rest
      else b :: rest

theorem rsaPssClearTopBits_mask (data : List Nat) (unused : Nat)
    (hbytes : ∀ b ∈ data, b < 256) :
    (rsaPssClearTopBitsB data unused).length = data.length ∧
    (∀ b ∈ rsaPssClearTopBitsB data unused, b < 256) ∧
    (∀ b rest, data = b :: rest → 1 ≤ unused → unused < 8 →
      (((rsaPssClearTopBitsB data unused).getD 0 0) &&&
        (255 <<< (8 - unused))) = 0) ∧
    rsaPssClearTopBitsB (rsaPssClearTopBitsB data unused) unused =
      rsaPssClearTopBitsB data unused := by
  have hand255lt : ∀ x : Nat, x &&& 255 < 256 := by
    intro x
    have h255 : (255 : Nat) = 2 ^ 8 - 1 := by decide
    have hx : x &&& 255 = x % 2 ^ 8 := by
      change x &&& (2 ^ 8 - 1) = x % 2 ^ 8
      exact Nat.and_two_pow_sub_one_eq_mod x 8
    rw [hx]
    exact Nat.mod_lt _ (by decide)
  cases data with
  | nil =>
    simp [rsaPssClearTopBitsB]
  | cons b rest =>
    by_cases hpos : unused > 0
    · have hclear : rsaPssClearTopBitsB (b :: rest) unused =
          ((b &&& 255) &&& (255 >>> unused)) :: rest := by
        simp [rsaPssClearTopBitsB, hpos]
      have hnewlt : ((b &&& 255) &&& (255 >>> unused)) < 256 := by
        have hle : ((b &&& 255) &&& (255 >>> unused)) ≤ (b &&& 255) :=
          Nat.and_le_left
        have hb := hand255lt b
        omega
      refine ⟨by simp [hclear], ?_, ?_, ?_⟩
      · intro x hx
        rw [hclear] at hx
        simp only [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact hnewlt
        · exact hbytes x (by simp [hx])
      · intro b' rest' hd h1 h8
        rw [hclear]
        simp only [List.getD_cons_zero]
        have hcand : ((255 >>> unused) &&& (255 <<< (8 - unused))) = 0 := by
          have hu : unused = 1 ∨ unused = 2 ∨ unused = 3 ∨ unused = 4 ∨
              unused = 5 ∨ unused = 6 ∨ unused = 7 := by omega
          rcases hu with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide
        rw [Nat.and_assoc, hcand, Nat.and_zero]
      · rw [hclear]
        have hshiftlt : (255 >>> unused) < 256 := by
          rw [Nat.shiftRight_eq_div_pow]
          have hdiv : 255 / 2 ^ unused ≤ 255 := Nat.div_le_self _ _
          omega
        have hcomm : (255 >>> unused) &&& 255 = 255 >>> unused := by
          have h2 : (255 : Nat) = 2 ^ 8 - 1 := by decide
          rw [h2]
          rw [show ((2 ^ 8 - 1) >>> unused) &&& (2 ^ 8 - 1) =
              ((2 ^ 8 - 1) >>> unused) % 2 ^ 8 from
            Nat.and_two_pow_sub_one_eq_mod ((2 ^ 8 - 1) >>> unused) 8]
          have hlt' : ((2 ^ 8 - 1) >>> unused) < 2 ^ 8 := by
            simpa [show (2 ^ 8 : Nat) = 256 by decide] using hshiftlt
          rw [Nat.mod_eq_of_lt hlt']
        have hmaskidem :
            (((b &&& 255) &&& (255 >>> unused)) &&& 255) &&& (255 >>> unused) =
              ((b &&& 255) &&& (255 >>> unused)) := by
          have hcomm' : 255 &&& (255 >>> unused) = 255 >>> unused := by
            rw [Nat.and_comm]
            exact hcomm
          rw [Nat.and_assoc ((b &&& 255) &&& (255 >>> unused)) 255
            (255 >>> unused)]
          rw [hcomm']
          rw [Nat.and_assoc (b &&& 255) (255 >>> unused) (255 >>> unused)]
          rw [Nat.and_self]
        simp [rsaPssClearTopBitsB, hpos, hmaskidem]
    · have hno : ¬ unused > 0 := hpos
      have hsame : rsaPssClearTopBitsB (b :: rest) unused = b :: rest := by
        simp [rsaPssClearTopBitsB, hno]
      rw [hsame]
      refine ⟨rfl, hbytes, ?_, ?_⟩
      · intro b' rest' hd h1 h8
        omega
      · rw [hsame]

/-- Scan `k - em_len` leading zero bytes of a PSS encoded message
(`rsa.x:566-576`).  `fuel` is the number of bytes checked; `i` the current
offset. -/
def rsaLeadingZeroGo (em : List Nat) : Nat → Nat → Bool
  | 0, _ => true
  | f + 1, i =>
      if (em.getD i 0 &&& 255) = 0 then rsaLeadingZeroGo em f (i + 1)
      else false

/-- `rsa_verify_pss` view of `em_full` when `k > em_len`: leading zeros are
required, then the last `em_len` bytes are used (`rsa.x:565-579`). -/
def rsaPssEmViewM (k emLen : Nat) (emFull : List Nat) : Option (List Nat) :=
  if k < emLen then none
  else if k = emLen then some emFull
  else if rsaLeadingZeroGo emFull (k - emLen) 0 then
    some (emFull.drop (k - emLen))
  else none

theorem rsaPssEmView_spec (k emLen : Nat) (emFull : List Nat) :
    (k < emLen → rsaPssEmViewM k emLen emFull = none) ∧
    (k = emLen → rsaPssEmViewM k emLen emFull = some emFull) ∧
    (emLen < k → emFull.length = k →
      (∀ i : Nat, i < k - emLen → (emFull.getD i 0 &&& 255) = 0) →
      rsaPssEmViewM k emLen emFull = some (emFull.drop (k - emLen)) ∧
      (emFull.drop (k - emLen)).length = emLen) ∧
    (emLen < k → emFull.length = k →
      (∃ i : Nat, i < k - emLen ∧ (emFull.getD i 0 &&& 255) ≠ 0) →
      rsaPssEmViewM k emLen emFull = none) := by
  have hgo : ∀ (f i : Nat),
      rsaLeadingZeroGo emFull f i = true ↔
        ∀ j : Nat, i ≤ j → j < i + f →
          (emFull.getD j 0 &&& 255) = 0 := by
    intro f
    induction f with
    | zero =>
      intro i
      constructor
      · intro _ j h1 h2
        omega
      · intro _; rfl
    | succ f ih =>
      intro i
      unfold rsaLeadingZeroGo
      by_cases hz : (emFull.getD i 0 &&& 255) = 0
      · rw [ite_eq_left hz]
        constructor
        · intro ht j h1 h2
          by_cases hj : j = i
          · subst hj
            exact hz
          · have h1' : i + 1 ≤ j := by omega
            have h2' : j < (i + 1) + f := by omega
            exact (ih (i + 1)).mp ht j h1' h2'
        · intro hall
          apply (ih (i + 1)).mpr
          intro j h1 h2
          exact hall j (by omega) (by omega)
      · rw [ite_eq_right hz]
        constructor
        · intro ht
          exact False.elim (Bool.noConfusion ht)
        · intro hall
          exact False.elim (hz (hall i (by omega) (by omega)))
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hlt
    unfold rsaPssEmViewM
    rw [ite_eq_left hlt]
  · intro heq
    unfold rsaPssEmViewM
    have hnlt : ¬ k < emLen := by omega
    rw [ite_eq_right hnlt, ite_eq_left heq]
  · intro hgt hlen hall
    unfold rsaPssEmViewM
    have hnlt : ¬ k < emLen := by omega
    have hneq : ¬ k = emLen := by omega
    rw [ite_eq_right hnlt, ite_eq_right hneq]
    have hgot : rsaLeadingZeroGo emFull (k - emLen) 0 = true := by
      apply (hgo (k - emLen) 0).mpr
      intro j _ hj
      have hj' : j < k - emLen := by omega
      exact hall j hj'
    rw [ite_eq_left hgot]
    refine ⟨rfl, ?_⟩
    rw [List.length_drop, hlen]
    omega
  · intro hgt hlen hex
    unfold rsaPssEmViewM
    have hnlt : ¬ k < emLen := by omega
    have hneq : ¬ k = emLen := by omega
    rw [ite_eq_right hnlt, ite_eq_right hneq]
    have hfalse : rsaLeadingZeroGo emFull (k - emLen) 0 ≠ true := by
      intro ht
      have hall := (hgo (k - emLen) 0).mp ht
      rcases hex with ⟨i, hi, hne⟩
      have hi' : i < 0 + (k - emLen) := by omega
      exact hne (hall i (by omega) hi')
    have hnot : ¬ rsaLeadingZeroGo emFull (k - emLen) 0 = true := hfalse
    rw [ite_eq_right hnot]

/-! ### 1.4 PSS DB separator scan and salt acceptance -/

/-- Source PSS DB verification scan (`rsa.x:596-611`): scan from index 0 for
first `0x01`, requiring every earlier byte to be zero.  Structural list model
of the `while i < bytes.length(db)` loop. -/
def rsaPssScanFrom (db : List Nat) (i : Nat) : Option Nat :=
  match db with
  | [] => none
  | b :: rest =>
      if (b &&& 255) = 1 then some i
      else if (b &&& 255) = 0 then rsaPssScanFrom rest (i + 1)
      else none

def rsaPssScanDB (db : List Nat) : Option Nat := rsaPssScanFrom db 0

theorem rsaPssScanDB_spec (db : List Nat) :
    (∀ sep : Nat, rsaPssScanDB db = some sep →
      sep < db.length ∧
      (db.getD sep 0 &&& 255) = 1 ∧
      (∀ j : Nat, j < sep → (db.getD j 0 &&& 255) = 0) ∧
      (db.drop (sep + 1)).length = db.length - sep - 1) ∧
    (∀ n : Nat, ∀ rest : List Nat,
      rsaPssScanDB (List.replicate n 0 ++ [1] ++ rest) = some n) ∧
    (∀ n : Nat, ∀ v : Nat, ∀ rest : List Nat,
      (v &&& 255) ≠ 0 → (v &&& 255) ≠ 1 →
      rsaPssScanDB (List.replicate n 0 ++ [v] ++ rest) = none) := by
  have hsound : ∀ (l : List Nat) (i sep : Nat),
      rsaPssScanFrom l i = some sep →
      i ≤ sep ∧ sep - i < l.length ∧
      (l.getD (sep - i) 0 &&& 255) = 1 ∧
      (∀ j : Nat, j < sep - i → (l.getD j 0 &&& 255) = 0) := by
    intro l
    induction l with
    | nil =>
      intro i sep h
      simp [rsaPssScanFrom] at h
    | cons b rest ih =>
      intro i sep h
      unfold rsaPssScanFrom at h
      by_cases h1 : (b &&& 255) = 1
      · rw [ite_eq_left h1] at h
        simp only [Option.some.injEq] at h
        subst h
        refine ⟨by omega, by simp, ?_, ?_⟩
        · simp only [Nat.sub_self]
          exact h1
        · intro j hj
          omega
      · rw [ite_eq_right h1] at h
        by_cases h0 : (b &&& 255) = 0
        · rw [ite_eq_left h0] at h
          have hi := ih (i + 1) sep h
          rcases hi with ⟨hle, hlt, hbyte, hzeros⟩
          refine ⟨by omega, ?_, ?_, ?_⟩
          · have hsub : sep - i = (sep - (i + 1)) + 1 := by omega
            rw [hsub]
            simp only [List.length_cons]
            omega
          · have hsub : sep - i = (sep - (i + 1)) + 1 := by omega
            rw [hsub, List.getD_cons_succ]
            exact hbyte
          · intro j hj
            cases j with
            | zero =>
              simp only [List.getD_cons_zero]
              exact h0
            | succ j' =>
              simp only [List.getD_cons_succ]
              apply hzeros j'
              omega
        · rw [ite_eq_right h0] at h
          simp at h
  have hrep : ∀ (n : Nat), ∀ (rest : List Nat), ∀ (i : Nat),
      rsaPssScanFrom (List.replicate n 0 ++ [1] ++ rest) i = some (i + n) := by
    intro n
    induction n with
    | zero =>
      intro rest i
      have hlist : List.replicate 0 0 ++ [1] ++ rest = 1 :: rest := by simp
      rw [hlist]
      unfold rsaPssScanFrom
      have h1 : (1 &&& 255) = 1 := by decide
      rw [ite_eq_left h1]
      rfl
    | succ n ih =>
      intro rest i
      have hlist : List.replicate (n + 1) 0 ++ [1] ++ rest =
          0 :: (List.replicate n 0 ++ [1] ++ rest) := by
        rw [List.replicate_succ]
        simp [List.cons_append]
      rw [hlist]
      dsimp only [rsaPssScanFrom]
      have hzero : (0 &&& 255) = 0 := by decide
      have hne : (0 &&& 255) ≠ 1 := by decide
      rw [ite_eq_right hne, ite_eq_left hzero]
      have hcall := ih rest (i + 1)
      rw [hcall]
      congr 1
      omega
  have hbad : ∀ (n : Nat), ∀ (v : Nat), ∀ (rest : List Nat),
      (v &&& 255) ≠ 0 → (v &&& 255) ≠ 1 → ∀ (i : Nat),
      rsaPssScanFrom (List.replicate n 0 ++ [v] ++ rest) i = none := by
    intro n
    induction n with
    | zero =>
      intro v rest hv0 hv1 i
      have hlist : List.replicate 0 0 ++ [v] ++ rest = v :: rest := by simp
      rw [hlist]
      unfold rsaPssScanFrom
      by_cases h1 : (v &&& 255) = 1
      · exact False.elim (hv1 h1)
      rw [ite_eq_right h1]
      by_cases h0 : (v &&& 255) = 0
      · exact False.elim (hv0 h0)
      rw [ite_eq_right h0]
    | succ n ih =>
      intro v rest hv0 hv1 i
      have hlist : List.replicate (n + 1) 0 ++ [v] ++ rest =
          0 :: (List.replicate n 0 ++ [v] ++ rest) := by
        rw [List.replicate_succ]
        simp [List.cons_append]
      rw [hlist]
      dsimp only [rsaPssScanFrom]
      have hzero : (0 &&& 255) = 0 := by decide
      have hne : (0 &&& 255) ≠ 1 := by decide
      rw [ite_eq_right hne, ite_eq_left hzero]
      exact ih v rest hv0 hv1 (i + 1)
  refine ⟨?_, ?_, ?_⟩
  · intro sep hsep
    have hs := hsound db 0 sep hsep
    rcases hs with ⟨hle, hlt, hbyte, hzeros⟩
    refine ⟨?_, ?_, ?_, ?_⟩
    · have : sep - 0 = sep := by omega
      rw [this] at hlt
      exact hlt
    · have : sep - 0 = sep := by omega
      rw [this] at hbyte
      exact hbyte
    · intro j hj
      have h := hzeros j
      have : sep - 0 = sep := by omega
      rw [this] at h
      exact h hj
    · rw [List.length_drop]
      omega
  · intro n rest
    unfold rsaPssScanDB
    have h := hrep n rest 0
    have h0 : 0 + n = n := by omega
    rw [h0] at h
    exact h
  · intro n v rest hv0 hv1
    unfold rsaPssScanDB
    exact hbad n v rest hv0 hv1 0

/-- Expected PSS salt length (`rsa.x:613-615`): `-1` means equal to hash
length. -/
def rsaPssExpectedSaltM (saltParam : Int) (hLen : Nat) : Int :=
  if saltParam = -1 then (hLen : Int) else saltParam

/-- `rsa_verify_pss` salt-length acceptance (`rsa.x:615-617`): only positive
expected lengths are enforced. -/
def rsaPssSaltAcceptM (saltParam : Int) (hLen saltLen : Nat) : Bool :=
  if rsaPssExpectedSaltM saltParam hLen ≤ 0 then true
  else if (saltLen : Int) = rsaPssExpectedSaltM saltParam hLen then true
  else false

theorem rsaPssSaltCheck_spec (hLen saltLen : Nat) :
    (rsaPssSaltAcceptM (-1) hLen saltLen = true ↔
      0 < hLen → saltLen = hLen) ∧
    (rsaPssSaltAcceptM 0 hLen saltLen = true) ∧
    (∀ p : Int, 1 ≤ p →
      (rsaPssSaltAcceptM p hLen saltLen = true ↔ (saltLen : Int) = p)) ∧
    (∀ p : Int, p < -1 → rsaPssSaltAcceptM p hLen saltLen = true) := by
  have hneg1 : rsaPssExpectedSaltM (-1) hLen = (hLen : Int) := by
    unfold rsaPssExpectedSaltM
    rw [ite_eq_left rfl]
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [rsaPssSaltAcceptM, hneg1]
    by_cases hpos : 0 < hLen
    · have hnotle : ¬ (hLen : Int) ≤ 0 := by omega
      rw [ite_eq_right hnotle]
      by_cases heq : (saltLen : Int) = (hLen : Int)
      · rw [ite_eq_left heq]
        constructor
        · intro _ _; exact Int.ofNat.inj heq
        · intro _; rfl
      · rw [ite_eq_right heq]
        constructor
        · intro h; exact False.elim (Bool.noConfusion h)
        · intro h; exact False.elim (heq (by rw [h hpos]))
    · have hle : (hLen : Int) ≤ 0 := by omega
      rw [ite_eq_left hle]
      constructor
      · intro _ h; exact False.elim (hpos h)
      · intro _; rfl
  · have hval0 : rsaPssExpectedSaltM 0 hLen = 0 := by
      unfold rsaPssExpectedSaltM
      rw [ite_eq_right (by decide : ¬ (0 : Int) = -1)]
    rw [rsaPssSaltAcceptM, hval0]
    have hle0 : (0 : Int) ≤ 0 := by omega
    rw [ite_eq_left hle0]
  · intro p hp
    have hne : p ≠ -1 := by omega
    have hval : rsaPssExpectedSaltM p hLen = p := by
      unfold rsaPssExpectedSaltM
      rw [ite_eq_right hne]
    rw [rsaPssSaltAcceptM, hval]
    have hnotle : ¬ p ≤ 0 := by omega
    rw [ite_eq_right hnotle]
    by_cases heq : (saltLen : Int) = p
    · rw [ite_eq_left heq]
      constructor
      · intro _; exact heq
      · intro _; rfl
    · rw [ite_eq_right heq]
      constructor
      · intro h; exact False.elim (Bool.noConfusion h)
      · intro h; exact False.elim (heq h)
  · intro p hp
    have hne : p ≠ -1 := by omega
    have hval : rsaPssExpectedSaltM p hLen = p := by
      unfold rsaPssExpectedSaltM
      rw [ite_eq_right hne]
    rw [rsaPssSaltAcceptM, hval]
    have hle : p ≤ 0 := by omega
    rw [ite_eq_left hle]

/-! ### 1.5 Precomputation and multi-prime scheduling -/

structure RsaPrecompB where
  dp : Nat
  dq : Nat
  qinv : Nat
  deriving DecidableEq

/-- Common precomputation body of `rsa_private_key_precompute` and
`rsa_precomputed_values` (`rsa.x:689-721`): `qinv` falls back to 0 when the
modular inverse fails. -/
def rsaPrecomputeValuesM (p q d : Nat) (qinvOpt : Option Nat) : RsaPrecompB :=
  { dp := d % (p - 1)
    dq := d % (q - 1)
    qinv :=
      match qinvOpt with
      | some v => v
      | none => 0 }

theorem rsaPrecomputeValues_spec (p q d : Nat) (qinvOpt : Option Nat) :
    (1 < p → (rsaPrecomputeValuesM p q d qinvOpt).dp < p - 1) ∧
    (1 < q → (rsaPrecomputeValuesM p q d qinvOpt).dq < q - 1) ∧
    (∀ v : Nat, qinvOpt = some v →
      (rsaPrecomputeValuesM p q d qinvOpt).qinv = v) ∧
    (qinvOpt = none → (rsaPrecomputeValuesM p q d qinvOpt).qinv = 0) := by
  unfold rsaPrecomputeValuesM
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hp
    exact Nat.mod_lt _ (by omega)
  · intro hq
    exact Nat.mod_lt _ (by omega)
  · intro v hv
    rw [hv]
  · intro hn
    rw [hn]

inductive RsaMpRouteB where
  | delegate
  | error (message : String)
  | proceed
  deriving DecidableEq

/-- `rsa_generate_multi_prime_key` top-level gates (`rsa.x:770-779`). -/
def rsaMpRouteM (nprimes bits : Nat) : RsaMpRouteB :=
  if nprimes = 2 then .delegate
  else if nprimes < 2 then
    .error "crypto/rsa: GenerateMultiPrimeKey: nprimes must be >= 2"
  else if bits < 64 ∧ bits / nprimes < 2 then
    .error "crypto/rsa: too few primes of given length to generate an RSA key"
  else .proceed

theorem rsaMultiPrimeGate_spec :
    (∀ bits : Nat, rsaMpRouteM 2 bits = .delegate) ∧
    (∀ nprimes bits : Nat, nprimes < 2 →
      rsaMpRouteM nprimes bits =
        .error "crypto/rsa: GenerateMultiPrimeKey: nprimes must be >= 2") ∧
    (∀ nprimes bits : Nat, 3 ≤ nprimes → bits < 64 → bits / nprimes < 2 →
      rsaMpRouteM nprimes bits =
        .error "crypto/rsa: too few primes of given length to generate an RSA key") ∧
    (∀ nprimes bits : Nat, 3 ≤ nprimes →
      ¬ (bits < 64 ∧ bits / nprimes < 2) →
      rsaMpRouteM nprimes bits = .proceed) ∧
    rsaMpRouteM 2 1 = .delegate ∧
    rsaMpRouteM 1 64 =
      .error "crypto/rsa: GenerateMultiPrimeKey: nprimes must be >= 2" ∧
    rsaMpRouteM 3 5 =
      .error "crypto/rsa: too few primes of given length to generate an RSA key" ∧
    rsaMpRouteM 100 63 =
      .error "crypto/rsa: too few primes of given length to generate an RSA key" ∧
    rsaMpRouteM 3 63 = .proceed ∧
    rsaMpRouteM 3 64 = .proceed := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide⟩
  · intro bits
    unfold rsaMpRouteM
    rw [ite_eq_left rfl]
  · intro nprimes bits hlt
    unfold rsaMpRouteM
    have hne2 : ¬ nprimes = 2 := by omega
    rw [ite_eq_right hne2, ite_eq_left hlt]
  · intro nprimes bits hn hbits hdiv
    unfold rsaMpRouteM
    have hne2 : ¬ nprimes = 2 := by omega
    have hnlt : ¬ nprimes < 2 := by omega
    have hcond : bits < 64 ∧ bits / nprimes < 2 := ⟨hbits, hdiv⟩
    rw [ite_eq_right hne2, ite_eq_right hnlt, ite_eq_left hcond]
  · intro nprimes bits hn hnot
    unfold rsaMpRouteM
    have hne2 : ¬ nprimes = 2 := by omega
    have hnlt : ¬ nprimes < 2 := by omega
    rw [ite_eq_right hne2, ite_eq_right hnlt, ite_eq_right hnot]

/-- Multi-prime `todo` adjustment and first-prime bit request (`rsa.x:786-795`). -/
def rsaMpTodoM (nprimes bits : Nat) : Nat :=
  if 7 ≤ nprimes then bits + (nprimes - 2) / 5 else bits

def rsaMpFirstPbitsM (nprimes bits : Nat) : Nat :=
  rsaMpTodoM nprimes bits / nprimes

theorem rsaMultiPrimeFirstPbits_spec :
    (∀ nprimes bits : Nat, bits ≤ rsaMpTodoM nprimes bits) ∧
    (∀ nprimes bits : Nat, 2 ≤ nprimes → 64 ≤ bits →
      2 ≤ bits / nprimes → 2 ≤ rsaMpFirstPbitsM nprimes bits) ∧
    rsaMpTodoM 3 128 = 128 ∧ rsaMpFirstPbitsM 3 128 = 42 ∧
    rsaMpTodoM 7 128 = 129 ∧ rsaMpFirstPbitsM 7 128 = 18 ∧
    rsaMpTodoM 10 256 = 257 ∧ rsaMpFirstPbitsM 10 256 = 25 ∧
    rsaMpTodoM 7 63 = 64 ∧ rsaMpFirstPbitsM 7 63 = 9 := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩
  · intro nprimes bits
    unfold rsaMpTodoM
    by_cases h7 : 7 ≤ nprimes
    · rw [ite_eq_left h7]
      omega
    · rw [ite_eq_right h7]
      omega
  · intro nprimes bits hn hbits hdiv
    unfold rsaMpFirstPbitsM
    have htodo : bits ≤ rsaMpTodoM nprimes bits := by
      unfold rsaMpTodoM
      by_cases h7 : 7 ≤ nprimes
      · rw [ite_eq_left h7]
        omega
      · rw [ite_eq_right h7]
        omega
    have hdivle : bits / nprimes ≤ rsaMpTodoM nprimes bits / nprimes :=
      Nat.div_le_div_right htodo
    omega

/-! ## Part 2. ECDSA (`stdlib/ext/crypto/ecdsa.x`) -/

/-! ### 2.1 Digest dispatch and nonce framing -/

/-- `ecdsa_hash_digest` dispatch (`ecdsa.x:41-52`). -/
def ecdsaHashAlgM (hashKind : String) : Nat :=
  if hashKind = "SHA-256" ∨ hashKind = "SHA256" then 256
  else if hashKind = "SHA-384" ∨ hashKind = "SHA384" then 384
  else if hashKind = "SHA-512" ∨ hashKind = "SHA512" then 512
  else 256

theorem ecdsaHashDigest_spec :
    ecdsaHashAlgM "SHA-256" = 256 ∧ ecdsaHashAlgM "SHA256" = 256 ∧
    ecdsaHashAlgM "SHA-384" = 384 ∧ ecdsaHashAlgM "SHA384" = 384 ∧
    ecdsaHashAlgM "SHA-512" = 512 ∧ ecdsaHashAlgM "SHA512" = 512 ∧
    ecdsaHashAlgM "MD5" = 256 ∧
    (∀ k : String, k ≠ "SHA-256" → k ≠ "SHA256" → k ≠ "SHA-384" →
      k ≠ "SHA384" → k ≠ "SHA-512" → k ≠ "SHA512" →
      ecdsaHashAlgM k = 256) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, ?_⟩
  intro k h1 h2 h3 h4 h5 h6
  unfold ecdsaHashAlgM
  by_cases c1 : k = "SHA-256" ∨ k = "SHA256"
  · rcases c1 with h | h
    · exact False.elim (h1 h)
    · exact False.elim (h2 h)
  rw [ite_eq_right c1]
  by_cases c2 : k = "SHA-384" ∨ k = "SHA384"
  · rcases c2 with h | h
    · exact False.elim (h3 h)
    · exact False.elim (h4 h)
  rw [ite_eq_right c2]
  by_cases c3 : k = "SHA-512" ∨ k = "SHA512"
  · rcases c3 with h | h
    · exact False.elim (h5 h)
    · exact False.elim (h6 h)
  rw [ite_eq_right c3]

/-- Signing nonce input `d_bytes || digest || counter & 255`
(`ecdsa.x:164-169`). -/
def ecdsaNonceInputM (dBytes digest : List Nat) (counter : Nat) : List Nat :=
  (dBytes ++ digest) ++ [counter &&& 255]

theorem ecdsaNonceInput_spec (dBytes digest : List Nat) (counter : Nat) :
    (ecdsaNonceInputM dBytes digest counter).length =
      dBytes.length + digest.length + 1 ∧
    (ecdsaNonceInputM dBytes digest counter).drop
        (dBytes.length + digest.length) = [counter &&& 255] ∧
    (counter < 256 →
      ecdsaNonceInputM dBytes digest counter =
        dBytes ++ digest ++ [counter]) ∧
    counter &&& 255 < 256 := by
  have hdrop : (ecdsaNonceInputM dBytes digest counter).drop
      (dBytes.length + digest.length) = [counter &&& 255] := by
    unfold ecdsaNonceInputM
    rw [show dBytes.length + digest.length = (dBytes ++ digest).length by
      rw [List.length_append]]
    rw [List.drop_left]
  refine ⟨?_, hdrop, ?_, ?_⟩
  · unfold ecdsaNonceInputM
    simp [Nat.add_assoc]
  · intro hlt
    unfold ecdsaNonceInputM
    have hmask : counter &&& 255 = counter := by
      have h2 : (255 : Nat) = 2 ^ 8 - 1 := by decide
      change counter &&& (2 ^ 8 - 1) = counter
      rw [Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt hlt]
    rw [hmask]
  · have hlt : counter &&& 255 < 2 ^ 8 := by
      change counter &&& (2 ^ 8 - 1) < 2 ^ 8
      rw [Nat.and_two_pow_sub_one_eq_mod]
      exact Nat.mod_lt _ (by decide)
    simpa using hlt

/-- Horner model of `elliptic.to_big_be(data, offset, length)`
(`elliptic.x:60-70`, called at `ecdsa.x:170` and `48`). -/
def ecdsaToBigBEGoM (data : List Nat) (offset : Nat) : Nat → Nat → Nat
  | 0, acc => acc
  | len + 1, acc =>
      ecdsaToBigBEGoM data (offset + 1) len
        (acc * 256 + (data.getD offset 0 &&& 255))

def ecdsaToBigBEM (data : List Nat) (offset len : Nat) : Nat :=
  ecdsaToBigBEGoM data offset len 0

/-- Deterministic nonce scalar `k = to_big_be(SHA-512(input),0,64) mod n`
(`ecdsa.x:170`). -/
def ecdsaNonceScalarM (n : Nat) (nonceHash : List Nat) : Nat :=
  ecdsaToBigBEM nonceHash 0 64 % n

theorem ecdsaNonceScalar_spec (n : Nat) (nonceHash : List Nat) :
    ecdsaToBigBEM nonceHash 0 64 < 256 ^ 64 ∧
    (0 < n → ecdsaNonceScalarM n nonceHash < n) ∧
    (∀ v : Nat, ecdsaToBigBEM nonceHash 0 64 = v → v < n →
      ecdsaNonceScalarM n nonceHash = v) ∧
    ecdsaNonceScalarM 11 (List.replicate 64 0) = 0 ∧
    ecdsaNonceScalarM 11 (List.replicate 63 0 ++ [1]) = 1 := by
  have hbounded : ∀ (len acc off : Nat),
      ecdsaToBigBEGoM nonceHash off len acc < (acc + 1) * 256 ^ len := by
    intro len
    induction len with
    | zero =>
      intro acc off
      unfold ecdsaToBigBEGoM
      rw [Nat.pow_zero, Nat.mul_one]
      omega
    | succ len ih =>
      intro acc off
      unfold ecdsaToBigBEGoM
      have hb : (nonceHash.getD off 0 &&& 255) < 256 := by
        change nonceHash.getD off 0 &&& (2 ^ 8 - 1) < 2 ^ 8
        rw [Nat.and_two_pow_sub_one_eq_mod]
        exact Nat.mod_lt _ (by decide)
      have hacc : acc * 256 + (nonceHash.getD off 0 &&& 255) <
          (acc + 1) * 256 := by
        have : acc * 256 + (nonceHash.getD off 0 &&& 255) <
            acc * 256 + 256 := by omega
        simpa [Nat.add_mul, Nat.one_mul] using this
      have hstep := ih (acc * 256 + (nonceHash.getD off 0 &&& 255)) (off + 1)
      have hpow : 256 ^ (len + 1) = 256 ^ len * 256 := Nat.pow_succ 256 len
      rw [hpow]
      have hle : (acc * 256 + (nonceHash.getD off 0 &&& 255) + 1) * 256 ^ len ≤
          (acc + 1) * (256 ^ len * 256) := by
        have h1 : acc * 256 + (nonceHash.getD off 0 &&& 255) + 1 ≤
            (acc + 1) * 256 := by omega
        calc
          (acc * 256 + (nonceHash.getD off 0 &&& 255) + 1) * 256 ^ len
              ≤ ((acc + 1) * 256) * 256 ^ len :=
                Nat.mul_le_mul_right _ h1
          _ = (acc + 1) * (256 * 256 ^ len) := by rw [Nat.mul_assoc]
          _ = (acc + 1) * (256 ^ len * 256) := by
                rw [Nat.mul_comm 256 (256 ^ len)]
      exact Nat.lt_of_lt_of_le hstep hle
  refine ⟨?_, ?_, ?_, by decide, by decide⟩
  · unfold ecdsaToBigBEM
    have h := hbounded 64 0 0
    simpa using h
  · intro hn
    unfold ecdsaNonceScalarM
    exact Nat.mod_lt _ hn
  · intro v hv hlt
    unfold ecdsaNonceScalarM
    rw [hv, Nat.mod_eq_of_lt hlt]

/-! ### 2.2 Signing retry loop -/

inductive EcdsaSignResM where
  | ok (r s : Nat)
  | err (message : String)
  deriving DecidableEq

/-- Counter loop of `ecdsa_sign_digest` (`ecdsa.x:163-193`): at most 256
attempts (counters 0..255), returning the first success or the exact error. -/
def ecdsaSignTryM (attempt : Nat → Option (Nat × Nat)) :
    Nat → Nat → EcdsaSignResM
  | 0, _ => .err "ecdsa: unable to derive signature nonce"
  | f + 1, c =>
      match attempt c with
      | some (r, s) => .ok r s
      | none => ecdsaSignTryM attempt f (c + 1)

theorem ecdsaSignTry_success (attempt : Nat → Option (Nat × Nat))
    (c r s : Nat) (hc : c < 256) (hat : attempt c = some (r, s))
    (hnone : ∀ i : Nat, i < c → attempt i = none) :
    ecdsaSignTryM attempt 256 0 = .ok r s := by
  have gen : ∀ (k start fuel : Nat), start + fuel = 256 →
      start + k < 256 →
      (∀ i : Nat, start ≤ i → i < start + k → attempt i = none) →
      attempt (start + k) = some (r, s) →
      ecdsaSignTryM attempt fuel start = .ok r s := by
    intro k
    induction k with
    | zero =>
      intro start fuel hsum hbound hnoneS hatS
      have hstart : start < 256 := by omega
      have hfuel : fuel ≠ 0 := by omega
      cases fuel with
      | zero => omega
      | succ f =>
        unfold ecdsaSignTryM
        have hat' : attempt (start + 0) = some (r, s) := hatS
        have hat0 : attempt start = some (r, s) := by simpa using hat'
        rw [hat0]
    | succ k ih =>
      intro start fuel hsum hbound hnoneS hatS
      have hstart : start < 256 := by omega
      have hfuel : fuel ≠ 0 := by omega
      cases fuel with
      | zero => omega
      | succ f =>
        have hnone0 : attempt start = none := by
          apply hnoneS start (by omega) (by omega)
        unfold ecdsaSignTryM
        rw [hnone0]
        apply ih (start + 1) f (by omega) (by omega)
        · intro i hi1 hi2
          apply hnoneS i (by omega) (by omega)
        · have hidx : start + 1 + k = start + (k + 1) := by omega
          rw [hidx]
          exact hatS
  apply gen c 0 256 (by omega) (by omega)
  · intro i _ hi
    have hi' : i < c := by omega
    exact hnone i hi'
  · simpa using hat

theorem ecdsaSignTry_failure (attempt : Nat → Option (Nat × Nat)) :
    (∀ i : Nat, i < 256 → attempt i = none) →
    ecdsaSignTryM attempt 256 0 = .err "ecdsa: unable to derive signature nonce" := by
  intro hall
  have gen : ∀ (fuel start : Nat),
      (∀ i : Nat, start ≤ i → i < start + fuel → attempt i = none) →
      ecdsaSignTryM attempt fuel start =
        .err "ecdsa: unable to derive signature nonce" := by
    intro fuel
    induction fuel with
    | zero =>
      intro start _
      rfl
    | succ f ih =>
      intro start hnoneS
      have h0 : attempt start = none :=
        hnoneS start (by omega) (by omega)
      unfold ecdsaSignTryM
      rw [h0]
      apply ih (start + 1)
      intro i hi1 hi2
      apply hnoneS i (by omega) (by omega)
  apply gen 256 0
  intro i _ hi
  exact hall i hi

theorem ecdsaSignTry_sound (attempt : Nat → Option (Nat × Nat))
    (r s : Nat) (h : ecdsaSignTryM attempt 256 0 = .ok r s) :
    ∃ c : Nat, c < 256 ∧ attempt c = some (r, s) := by
  have gen : ∀ (fuel start r' s' : Nat),
      ecdsaSignTryM attempt fuel start = .ok r' s' →
      ∃ c : Nat, start ≤ c ∧ c < start + fuel ∧
        attempt c = some (r', s') := by
    intro fuel
    induction fuel with
    | zero =>
      intro start r' s' hok
      unfold ecdsaSignTryM at hok
      exact False.elim (EcdsaSignResM.noConfusion hok)
    | succ f ih =>
      intro start r' s' hok
      cases ha : attempt start with
      | none =>
        unfold ecdsaSignTryM at hok
        rw [ha] at hok
        rcases ih (start + 1) r' s' hok with ⟨c, h1, h2, h3⟩
        exact ⟨c, by omega, by omega, h3⟩
      | some p =>
        rcases p with ⟨rp, sp⟩
        unfold ecdsaSignTryM at hok
        rw [ha] at hok
        simp only [EcdsaSignResM.ok.injEq] at hok
        rcases hok with ⟨hr, hs⟩
        subst hr
        subst hs
        exact ⟨start, by omega, by omega, ha⟩
  rcases gen 256 0 r s h with ⟨c, h1, h2, h3⟩
  exact ⟨c, by omega, h3⟩

/-! ### 2.3 Verification flow, ECDH gate and private-key bytes gate -/

/-- Verification gate and comparison of `ecdsa_verify_digest`
(`ecdsa.x:196-226`), with modular inverse existence and point-addition infinity
abstracted as `Option`/`Bool` parameters. -/
def ecdsaVerifyFlowM (n r s xSum : Nat) (pubInf : Bool)
    (sInv : Option Nat) (sumInf : Bool) : Bool :=
  if r = 0 ∨ n ≤ r then false
  else if s = 0 ∨ n ≤ s then false
  else if pubInf then false
  else
    match sInv with
    | none => false
    | some _ =>
        if sumInf then false else decide (xSum % n = r)

theorem ecdsaVerifyDigestFlow_iff (n r s xSum : Nat) (pubInf : Bool)
    (sInv : Option Nat) (sumInf : Bool) :
    ecdsaVerifyFlowM n r s xSum pubInf sInv sumInf = true ↔
      0 < r ∧ r < n ∧ 0 < s ∧ s < n ∧
      pubInf = false ∧ (∃ w : Nat, sInv = some w) ∧
      sumInf = false ∧ xSum % n = r := by
  unfold ecdsaVerifyFlowM
  by_cases hr : r = 0 ∨ n ≤ r
  · rw [ite_eq_left hr]
    constructor
    · intro h; exact False.elim (Bool.noConfusion h)
    · intro h
      rcases hr with h0 | hle
      · omega
      · omega
  rw [ite_eq_right hr]
  by_cases hs : s = 0 ∨ n ≤ s
  · rw [ite_eq_left hs]
    constructor
    · intro h; exact False.elim (Bool.noConfusion h)
    · intro h
      rcases hs with h0 | hle
      · omega
      · omega
  rw [ite_eq_right hs]
  by_cases hp : pubInf = true
  · rw [ite_eq_left hp]
    constructor
    · intro h; exact False.elim (Bool.noConfusion h)
    · intro h
      have hE : pubInf = false := h.2.2.2.2.1
      rw [hp] at hE
      exact Bool.noConfusion hE
  have hpf : pubInf = false := by
    cases pubInf with
    | false => rfl
    | true => exact False.elim (hp rfl)
  rw [ite_eq_right (by intro h; exact hp h)]
  cases sInv with
  | none =>
    constructor
    · intro h; exact False.elim (Bool.noConfusion h)
    · intro h
      rcases h with ⟨_, _, _, _, _, hinv, _, _⟩
      rcases hinv with ⟨w, hw⟩
      simp at hw
  | some w =>
    by_cases hsum : sumInf = true
    · rw [ite_eq_left hsum]
      constructor
      · intro h; exact False.elim (Bool.noConfusion h)
      · intro h
        have hG : sumInf = false := h.2.2.2.2.2.2.1
        rw [hsum] at hG
        exact Bool.noConfusion hG
    have hsumf : sumInf = false := by
      cases sumInf with
      | false => rfl
      | true => exact False.elim (hsum rfl)
    rw [ite_eq_right (by intro h; exact hsum h)]
    have hdec : decide (xSum % n = r) = true ↔ xSum % n = r := by
      simp
    rw [hdec]
    constructor
    · intro hx
      have hr0 : r ≠ 0 := by intro h0; exact hr (Or.inl h0)
      have hrn : ¬ n ≤ r := by intro hle; exact hr (Or.inr hle)
      have hs0 : s ≠ 0 := by intro h0; exact hs (Or.inl h0)
      have hsn : ¬ n ≤ s := by intro hle; exact hs (Or.inr hle)
      exact ⟨by omega, by omega, by omega, by omega, hpf, ⟨w, rfl⟩,
        hsumf, hx⟩
    · intro h
      exact h.2.2.2.2.2.2.2

inductive EcdsaEcdhResM where
  | ok (keyKind : Nat)
  | err (message : String)
  deriving DecidableEq

/-- Curve gate shared by `ecdsa_public_key_ecdh` and `ecdsa_private_key_ecdh`
(`ecdsa.x:461-474`): only P-256 is accepted; key conversion is abstracted to a
key-kind tag (0 public, 1 private). -/
def ecdsaEcdhGateM (isPrivate : Bool) (curveName : String) : EcdsaEcdhResM :=
  if curveName = "P-256" then .ok (if isPrivate then 1 else 0)
  else .err "ecdsa: unsupported curve for ECDH"

theorem ecdsaEcdhGate_spec :
    (∀ isPrivate : Bool,
      ecdsaEcdhGateM isPrivate "P-256" =
        .ok (if isPrivate then 1 else 0)) ∧
    (∀ isPrivate : Bool, ∀ name : String, name ≠ "P-256" →
      ecdsaEcdhGateM isPrivate name =
        .err "ecdsa: unsupported curve for ECDH") ∧
    ecdsaEcdhGateM false "P-256" = .ok 0 ∧
    ecdsaEcdhGateM true "P-256" = .ok 1 ∧
    ecdsaEcdhGateM false "P-384" =
      .err "ecdsa: unsupported curve for ECDH" ∧
    ecdsaEcdhGateM true "P-224" =
      .err "ecdsa: unsupported curve for ECDH" := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro isPrivate
    unfold ecdsaEcdhGateM
    rw [ite_eq_left rfl]
  · intro isPrivate name hne
    unfold ecdsaEcdhGateM
    rw [ite_eq_right hne]

inductive EcdsaPrivKeyRouteM where
  | ok (d : Nat)
  | badLen (message : String)
  | badRange (message : String)
  deriving DecidableEq

/-- `ecdsa_private_key_from_bytes` gates and messages (`ecdsa.x:85-96`). -/
def ecdsaPrivKeyFromBytesM (curveName : String) (bits dataLen n d : Nat) :
    EcdsaPrivKeyRouteM :=
  let fieldLen := (bits + 7) / 8
  if dataLen ≠ fieldLen then
    .badLen ("ecdsa: private scalar must be " ++ toString fieldLen ++
      " bytes for " ++ curveName)
  else if d = 0 ∨ n ≤ d then
    .badRange "ecdsa: private scalar out of range"
  else .ok d

theorem ecdsaPrivateKeyFromBytesGate_spec :
    (∀ (curveName : String) (bits dataLen n d : Nat),
      dataLen ≠ (bits + 7) / 8 →
      ecdsaPrivKeyFromBytesM curveName bits dataLen n d =
        .badLen ("ecdsa: private scalar must be " ++
          toString ((bits + 7) / 8) ++ " bytes for " ++ curveName)) ∧
    (∀ (curveName : String) (bits dataLen n : Nat),
      dataLen = (bits + 7) / 8 →
      ecdsaPrivKeyFromBytesM curveName bits dataLen n 0 =
        .badRange "ecdsa: private scalar out of range") ∧
    (∀ (curveName : String) (bits dataLen n d : Nat),
      dataLen = (bits + 7) / 8 → d ≠ 0 → n ≤ d →
      ecdsaPrivKeyFromBytesM curveName bits dataLen n d =
        .badRange "ecdsa: private scalar out of range") ∧
    (∀ (curveName : String) (bits dataLen n d : Nat),
      dataLen = (bits + 7) / 8 → 0 < d → d < n →
      ecdsaPrivKeyFromBytesM curveName bits dataLen n d = .ok d) ∧
    (224 + 7) / 8 = 28 ∧ (256 + 7) / 8 = 32 ∧
    (384 + 7) / 8 = 48 ∧ (521 + 7) / 8 = 66 ∧
    ecdsaPrivKeyFromBytesM "P-256" 256 31 0 0 =
      .badLen "ecdsa: private scalar must be 32 bytes for P-256" := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide⟩
  · intro curveName bits dataLen n d hne
    unfold ecdsaPrivKeyFromBytesM
    dsimp only
    rw [ite_eq_left hne]
  · intro curveName bits dataLen n hlen
    unfold ecdsaPrivKeyFromBytesM
    dsimp only
    have hnne : ¬ dataLen ≠ (bits + 7) / 8 := by omega
    rw [ite_eq_right hnne]
    rw [ite_eq_left (Or.inl rfl)]
  · intro curveName bits dataLen n d hlen hd0 hle
    unfold ecdsaPrivKeyFromBytesM
    dsimp only
    have hnne : ¬ dataLen ≠ (bits + 7) / 8 := by omega
    rw [ite_eq_right hnne]
    have hcond : d = 0 ∨ n ≤ d := Or.inr hle
    rw [ite_eq_left hcond]
  · intro curveName bits dataLen n d hlen hdpos hdn
    unfold ecdsaPrivKeyFromBytesM
    dsimp only
    have hnne : ¬ dataLen ≠ (bits + 7) / 8 := by omega
    rw [ite_eq_right hnne]
    have hnot : ¬ (d = 0 ∨ n ≤ d) := by omega
    rw [ite_eq_right hnot]

/-! ## Part 3. SHA-3 / SHAKE (`stdlib/ext/crypto/sha3.x`) -/

/-! ### 3.1 Rate/size table, sponge capacity and soak decomposition -/

/-- SHA-3 kind-to-rate lookup (`sha3.x:221-227`). -/
def sha3HashRateBM (kind : Nat) : Nat :=
  if kind = 224 then 144
  else if kind = 256 then 136
  else if kind = 384 then 104
  else if kind = 512 then 72
  else 0

/-- SHA-3 kind-to-output-size lookup (`sha3.x:229-235`). -/
def sha3HashSizeBM (kind : Nat) : Nat :=
  if kind = 224 then 28
  else if kind = 256 then 32
  else if kind = 384 then 48
  else if kind = 512 then 64
  else 0

/-- SHAKE kind-to-rate lookup (`sha3.x:395-396`, `416-417`). -/
def sha3ShakeRateBM (kind : Nat) : Nat :=
  if kind = 128 then 168
  else if kind = 256 then 136
  else 0

/-- Lane count `rate / 8` used by `sha3_absorb` / `sha3_squeeze`
(`sha3.x:28`, `63`). -/
def sha3LanesBM (rate : Nat) : Nat := rate / 8

theorem sha3AlgorithmTable_spec :
    sha3HashRateBM 224 = 144 ∧ sha3HashSizeBM 224 = 28 ∧
    sha3HashRateBM 256 = 136 ∧ sha3HashSizeBM 256 = 32 ∧
    sha3HashRateBM 384 = 104 ∧ sha3HashSizeBM 384 = 48 ∧
    sha3HashRateBM 512 = 72 ∧ sha3HashSizeBM 512 = 64 ∧
    sha3HashRateBM 7 = 0 ∧ sha3HashSizeBM 7 = 0 ∧
    sha3ShakeRateBM 128 = 168 ∧ sha3ShakeRateBM 256 = 136 ∧
    sha3ShakeRateBM 7 = 0 ∧
    sha3LanesBM 168 = 21 ∧ sha3LanesBM 136 = 17 ∧
    (∀ k : Nat, (k = 224 ∨ k = 256 ∨ k = 384 ∨ k = 512) →
      sha3HashRateBM k + 2 * sha3HashSizeBM k = 200 ∧
      sha3HashRateBM k % 8 = 0 ∧ 0 < sha3HashSizeBM k) ∧
    (∀ r : Nat, (r = 168 ∨ r = 136) → r % 8 = 0 ∧ 0 < r) := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, ?_, ?_⟩
  · intro k hk
    rcases hk with rfl | rfl | rfl | rfl <;> decide
  · intro r hr
    rcases hr with rfl | rfl <;> decide

/-- Number of full rate-sized blocks absorbed before the tail
(`sha3.x:29-31`), their byte offset (`sha3.x:37`), and the tail length. -/
def sha3BlocksBM (count rate : Nat) : Nat := count / rate

def sha3BlocksOffsetBM (count rate : Nat) : Nat :=
  (count / rate) * rate

def sha3RemainingBM (count rate : Nat) : Nat :=
  count - sha3BlocksOffsetBM count rate

theorem sha3SoakDecomp_spec (count rate : Nat) (hrate : 0 < rate) :
    sha3BlocksOffsetBM count rate ≤ count ∧
    sha3RemainingBM count rate < rate ∧
    count = sha3BlocksOffsetBM count rate + sha3RemainingBM count rate ∧
    count % rate = sha3RemainingBM count rate ∧
    (sha3RemainingBM count rate = 0 →
      count = sha3BlocksBM count rate * rate) := by
  have hdm0 := Nat.div_add_mod count rate
  have hdm : (count / rate) * rate + count % rate = count := by
    rw [Nat.mul_comm]
    exact hdm0
  have hmod : count % rate < rate := Nat.mod_lt _ hrate
  have hoffle : (count / rate) * rate ≤ count := Nat.le.intro hdm
  have hrem : count - (count / rate) * rate = count % rate :=
    Nat.sub_eq_of_eq_add' hdm.symm
  simp only [sha3BlocksBM, sha3BlocksOffsetBM, sha3RemainingBM]
  refine ⟨hoffle, ?_, ?_, hrem.symm, ?_⟩
  · rw [hrem]
    exact hmod
  · rw [hrem]
    exact hdm.symm
  · intro hzero
    have hrs : count % rate = 0 := by
      rw [← hrem]
      exact hzero
    rw [hrs] at hdm
    simpa using hdm.symm

/-! ### 3.2 Streaming state, marshal header and SHAKE read cursor -/

/-- SHAKE state record (`sha3.x:199-204`). -/
structure ShakeStateBM where
  kind : Nat
  rate : Nat
  data : List Nat
  readOffset : Nat
  deriving DecidableEq

/-- `sha3_shake_init_if_needed` (`sha3.x:325-332`). -/
def sha3ShakeInitBM (h : ShakeStateBM) : ShakeStateBM :=
  if h.rate = 0 then { kind := 256, rate := 136, data := [], readOffset := 0 }
  else h

theorem sha3ShakeInit_spec (h : ShakeStateBM) :
    (h.rate = 0 → sha3ShakeInitBM h =
      { kind := 256, rate := 136, data := [], readOffset := 0 }) ∧
    (h.rate ≠ 0 → sha3ShakeInitBM h = h) ∧
    (0 < (sha3ShakeInitBM h).rate) ∧
    sha3ShakeInitBM (sha3ShakeInitBM h) = sha3ShakeInitBM h := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hz
    unfold sha3ShakeInitBM
    rw [ite_eq_left hz]
  · intro hz
    unfold sha3ShakeInitBM
    rw [ite_eq_right hz]
  · unfold sha3ShakeInitBM
    by_cases hz : h.rate = 0
    · rw [ite_eq_left hz]
      decide
    · rw [ite_eq_right hz]
      exact Nat.pos_of_ne_zero hz
  · unfold sha3ShakeInitBM
    by_cases hz : h.rate = 0
    · rw [ite_eq_left hz]
      rfl
    · rw [ite_eq_right hz, ite_eq_right hz]

/-- `sha3_shake_write` (`sha3.x:334-341`): write-after-read rejection and
append.  Returns updated state and byte count. -/
def sha3ShakeWriteBM (h : ShakeStateBM) (data : List Nat) :
    Option (ShakeStateBM × Nat) :=
  let h' := sha3ShakeInitBM h
  if h'.readOffset > 0 then
    none
  else some ({ h' with data := h'.data ++ data }, data.length)

theorem sha3ShakeWrite_spec (h : ShakeStateBM) (data : List Nat) :
    ((sha3ShakeInitBM h).readOffset > 0 →
      sha3ShakeWriteBM h data = none) ∧
    ((sha3ShakeInitBM h).readOffset = 0 →
      sha3ShakeWriteBM h data =
        some ({ sha3ShakeInitBM h with
                  data := (sha3ShakeInitBM h).data ++ data }, data.length)) ∧
    (∀ h' count, sha3ShakeWriteBM h data = some (h', count) →
      count = data.length ∧ h'.data = (sha3ShakeInitBM h).data ++ data ∧
      0 < h'.rate ∧ h'.readOffset = 0) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hpos
    unfold sha3ShakeWriteBM
    dsimp only
    rw [ite_eq_left hpos]
  · intro hzero
    unfold sha3ShakeWriteBM
    dsimp only
    have hnot : ¬ (sha3ShakeInitBM h).readOffset > 0 := by omega
    rw [ite_eq_right hnot]
  · intro h' count hw
    unfold sha3ShakeWriteBM at hw
    dsimp only at hw
    by_cases hpos : (sha3ShakeInitBM h).readOffset > 0
    · rw [ite_eq_left hpos] at hw
      simp at hw
    · rw [ite_eq_right hpos] at hw
      simp only [Option.some.injEq, Prod.mk.injEq] at hw
      rcases hw with ⟨heq, hcnt⟩
      subst heq
      subst hcnt
      refine ⟨rfl, rfl, ?_, ?_⟩
      · exact (sha3ShakeInit_spec h).2.2.1
      · have hro : (sha3ShakeInitBM h).readOffset ≤ 0 := by omega
        have heq0 : (sha3ShakeInitBM h).readOffset = 0 := by omega
        rw [heq0]

/-- `sha3_shake_reset` (`sha3.x:356-360`). -/
def sha3ShakeResetBM (h : ShakeStateBM) : ShakeStateBM :=
  { sha3ShakeInitBM h with data := [], readOffset := 0 }

theorem sha3ShakeReset_spec (h : ShakeStateBM) :
    (sha3ShakeResetBM h).data = [] ∧
    (sha3ShakeResetBM h).readOffset = 0 ∧
    0 < (sha3ShakeResetBM h).rate ∧
    (sha3ShakeResetBM h).kind = (sha3ShakeInitBM h).kind := by
  refine ⟨rfl, rfl, (sha3ShakeInit_spec h).2.2.1, rfl⟩

/-- `sha3_shake_read` cursor advance and returned chunk length
(`sha3.x:343-354`), with absorb/squeeze abstracted by `squeeze : Nat → List Nat`. -/
def sha3ShakeReadBM (h : ShakeStateBM) (count : Nat)
    (squeeze : List Nat → Nat → List Nat) :
    ShakeStateBM × List Nat :=
  let h' := sha3ShakeInitBM h
  let total := h'.readOffset + count
  let all := squeeze h'.data total
  let chunk := (List.range count).map (fun i => all.getD (h'.readOffset + i) 0)
  ({ h' with readOffset := total }, chunk)

theorem sha3ShakeRead_spec (h : ShakeStateBM) (count : Nat)
    (squeeze : List Nat → Nat → List Nat) :
    (sha3ShakeReadBM h count squeeze).2.length = count ∧
    (sha3ShakeReadBM h count squeeze).1.readOffset =
      (sha3ShakeInitBM h).readOffset + count ∧
    (sha3ShakeReadBM h count squeeze).1.data =
      (sha3ShakeInitBM h).data ∧
    (sha3ShakeReadBM h count squeeze).1.rate =
      (sha3ShakeInitBM h).rate ∧
    (sha3ShakeReadBM h count squeeze).1.kind =
      (sha3ShakeInitBM h).kind ∧
    (∀ i : Nat, i < count →
      (sha3ShakeReadBM h count squeeze).2.getD i 0 =
        (squeeze (sha3ShakeInitBM h).data
          ((sha3ShakeInitBM h).readOffset + count)).getD
            ((sha3ShakeInitBM h).readOffset + i) 0) := by
  unfold sha3ShakeReadBM
  dsimp only
  have hlen : ((List.range count).map (fun i =>
      (squeeze (sha3ShakeInitBM h).data
        ((sha3ShakeInitBM h).readOffset + count)).getD
          ((sha3ShakeInitBM h).readOffset + i) 0)).length = count := by
    simp [List.length_map]
  refine ⟨hlen, rfl, rfl, rfl, rfl, ?_⟩
  intro i hi
  have hrange : i < (List.range count).length := by
    rw [List.length_range]
    exact hi
  rw [List.getD_eq_getElem?_getD]
  rw [List.getElem?_map]
  rw [List.getElem?_range hi]
  simp

/-- Header bytes of `sha3_marshal_state` (`sha3.x:268-280`). -/
def sha3HeaderBM (kind n readOffset : Nat) : List Nat :=
  [(kind >>> 8) &&& 255, kind &&& 255,
   (n >>> 24) &&& 255, (n >>> 16) &&& 255,
   (n >>> 8) &&& 255, n &&& 255, readOffset &&& 255]

def sha3MarshalStateBM (kind : Nat) (data : List Nat) (readOffset : Nat) :
    List Nat :=
  sha3HeaderBM kind data.length readOffset ++ data

/-- `sha3_marshal_state` header and payload law: 7-byte big-endian kind and
4-byte length, low byte of read offset, then payload unchanged. -/
theorem sha3MarshalState_spec (kind : Nat) (data : List Nat)
    (readOffset : Nat) :
    (sha3MarshalStateBM kind data readOffset).length = 7 + data.length ∧
    (sha3MarshalStateBM kind data readOffset).getD 0 0 =
      (kind >>> 8) &&& 255 ∧
    (sha3MarshalStateBM kind data readOffset).getD 1 0 = kind &&& 255 ∧
    (sha3MarshalStateBM kind data readOffset).getD 2 0 =
      (data.length >>> 24) &&& 255 ∧
    (sha3MarshalStateBM kind data readOffset).getD 3 0 =
      (data.length >>> 16) &&& 255 ∧
    (sha3MarshalStateBM kind data readOffset).getD 4 0 =
      (data.length >>> 8) &&& 255 ∧
    (sha3MarshalStateBM kind data readOffset).getD 5 0 =
      data.length &&& 255 ∧
    (sha3MarshalStateBM kind data readOffset).getD 6 0 =
      readOffset &&& 255 ∧
    (sha3MarshalStateBM kind data readOffset).drop 7 = data ∧
    (∀ b ∈ sha3HeaderBM kind data.length readOffset, b < 256) := by
  have hlt : ∀ x : Nat, x &&& 255 < 256 := by
    intro x
    have h1 : x &&& 255 = x % 2 ^ 8 := by
      change x &&& (2 ^ 8 - 1) = x % 2 ^ 8
      rw [Nat.and_two_pow_sub_one_eq_mod]
    rw [h1]
    exact Nat.mod_lt _ (by decide)
  have hlen : (sha3MarshalStateBM kind data readOffset).length =
      7 + data.length := by
    unfold sha3MarshalStateBM sha3HeaderBM
    simp only [List.length_append, List.length_cons, List.length_nil]
  refine ⟨hlen, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp
  · unfold sha3MarshalStateBM sha3HeaderBM
    simp only [List.cons_append, List.nil_append]
    rfl
  · intro b hb
    unfold sha3HeaderBM at hb
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hb
    rcases hb with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> exact hlt _

/-- SHAKE unmarshal gate and cursor read (`sha3.x:389-409`), without the
kind/length recombination detail.  The read-offset byte is masked but never
checked to be zero (unlike SHA-3 hash unmarshal). -/
def sha3ShakeUnmarshalOffsetBM (data : List Nat) : Nat :=
  data.getD 6 0 &&& 255

theorem sha3ShakeUnmarshalOffset_spec :
    (∀ data : List Nat, sha3ShakeUnmarshalOffsetBM data < 256) ∧
    (∀ data : List Nat,
      sha3ShakeUnmarshalOffsetBM (sha3MarshalStateBM 128 data 0) = 0) ∧
    (∀ kind : Nat, ∀ data : List Nat, ∀ off : Nat, off < 256 →
      sha3ShakeUnmarshalOffsetBM (sha3MarshalStateBM kind data off) = off) ∧
    (sha3ShakeUnmarshalOffsetBM (sha3MarshalStateBM 256 [1, 2, 3] 255) = 255) := by
  have hlt : ∀ x : Nat, x &&& 255 < 256 := by
    intro x
    have h1 : x &&& 255 = x % 2 ^ 8 := by
      change x &&& (2 ^ 8 - 1) = x % 2 ^ 8
      rw [Nat.and_two_pow_sub_one_eq_mod]
    rw [h1]
    exact Nat.mod_lt _ (by decide)
  refine ⟨fun data => hlt _, ?_, ?_, by decide⟩
  · intro data
    unfold sha3ShakeUnmarshalOffsetBM
    have hget : (sha3MarshalStateBM 128 data 0).getD 6 0 =
        (0 : Nat) &&& 255 := by
      unfold sha3MarshalStateBM sha3HeaderBM
      simp
    rw [hget]
    decide
  · intro kind data off hoff
    unfold sha3ShakeUnmarshalOffsetBM
    have hget : (sha3MarshalStateBM kind data off).getD 6 0 =
        off &&& 255 := by
      unfold sha3MarshalStateBM sha3HeaderBM
      simp
    rw [hget]
    have h1 : off &&& 255 = off := by
      change off &&& (2 ^ 8 - 1) = off
      rw [Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt hoff]
    rw [Nat.and_assoc, Nat.and_self, h1]

/-- `sha3_new_hash_kind` (`sha3.x:411-413`). -/
structure Sha3HashRecBM where
  kind : Nat
  rate : Nat
  outputSize : Nat
  data : List Nat
  deriving DecidableEq

def sha3NewHashKindBM (kind : Nat) : Sha3HashRecBM :=
  { kind := kind, rate := sha3HashRateBM kind,
    outputSize := sha3HashSizeBM kind, data := [] }

/-- `sha3_new_shake_kind` (`sha3.x:415-419`). -/
def sha3NewShakeKindBM (kind : Nat) : ShakeStateBM :=
  { kind := kind, rate := (if kind = 128 then 168 else 136),
    data := [], readOffset := 0 }

theorem sha3NewKinds_spec :
    (∀ kind : Nat, (sha3NewHashKindBM kind).kind = kind ∧
      (sha3NewHashKindBM kind).data = [] ∧
      ((kind = 224 ∨ kind = 256 ∨ kind = 384 ∨ kind = 512) →
        0 < (sha3NewHashKindBM kind).outputSize ∧
        0 < (sha3NewHashKindBM kind).rate)) ∧
    (∀ kind : Nat, (sha3NewShakeKindBM kind).kind = kind ∧
      (sha3NewShakeKindBM kind).data = [] ∧
      (sha3NewShakeKindBM kind).readOffset = 0 ∧
      0 < (sha3NewShakeKindBM kind).rate) ∧
    (sha3NewShakeKindBM 128).rate = 168 ∧
    (sha3NewShakeKindBM 256).rate = 136 ∧
    (sha3NewShakeKindBM 7).rate = 136 ∧
    (sha3NewHashKindBM 384).outputSize = 48 := by
  refine ⟨?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro kind
    refine ⟨rfl, rfl, ?_⟩
    intro hk
    unfold sha3NewHashKindBM
    dsimp only
    rcases hk with rfl | rfl | rfl | rfl <;> decide
  · intro kind
    refine ⟨rfl, rfl, rfl, ?_⟩
    unfold sha3NewShakeKindBM
    dsimp only
    by_cases h : kind = 128
    · rw [ite_eq_left h]
      decide
    · rw [ite_eq_right h]
      decide

/-! ## Part 4. Elliptic curves (`stdlib/ext/crypto/elliptic.x`) -/

/-! ### 4.1 Curve shape table and `p mod 4` branch selection -/

structure EllipticShapeBM where
  bits : Nat
  fieldLen : Nat
  deriving DecidableEq

def ellipticFieldLenBM (bits : Nat) : Nat := (bits + 7) / 8

def ellipticCompressedLenBM (bits : Nat) : Nat :=
  1 + ellipticFieldLenBM bits

def ellipticUncompressedLenBM (bits : Nat) : Nat :=
  1 + 2 * ellipticFieldLenBM bits

/-- Curve name to bit-size / field-byte lookup (`elliptic.x:91-133`). -/
def ellipticCurveShapeBM (name : String) : Option EllipticShapeBM :=
  if name = "P-224" then some { bits := 224, fieldLen := 28 }
  else if name = "P-256" then some { bits := 256, fieldLen := 32 }
  else if name = "P-384" then some { bits := 384, fieldLen := 48 }
  else if name = "P-521" then some { bits := 521, fieldLen := 66 }
  else none

theorem ellipticCurveShape_spec :
    ellipticCurveShapeBM "P-224" = some { bits := 224, fieldLen := 28 } ∧
    ellipticCurveShapeBM "P-256" = some { bits := 256, fieldLen := 32 } ∧
    ellipticCurveShapeBM "P-384" = some { bits := 384, fieldLen := 48 } ∧
    ellipticCurveShapeBM "P-521" = some { bits := 521, fieldLen := 66 } ∧
    ellipticCurveShapeBM "P-999" = none ∧
    ellipticFieldLenBM 224 = 28 ∧ ellipticFieldLenBM 256 = 32 ∧
    ellipticFieldLenBM 384 = 48 ∧ ellipticFieldLenBM 521 = 66 ∧
    ellipticCompressedLenBM 224 = 29 ∧
    ellipticCompressedLenBM 256 = 33 ∧
    ellipticCompressedLenBM 384 = 49 ∧
    ellipticCompressedLenBM 521 = 67 ∧
    ellipticUncompressedLenBM 224 = 57 ∧
    ellipticUncompressedLenBM 256 = 65 ∧
    ellipticUncompressedLenBM 384 = 97 ∧
    ellipticUncompressedLenBM 521 = 133 := by
  decide

def ellipticP224PB : Nat :=
  0xffffffffffffffffffffffffffffffff000000000000000000000001
def ellipticP256PB : Nat :=
  0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff
def ellipticP384PB : Nat :=
  0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff
def ellipticP521PB : Nat :=
  0x01ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff

def ellipticP224NB : Nat :=
  0xffffffffffffffffffffffffffff16a2e0b8f03e13dd29455c5c2a3d
def ellipticP256NB : Nat :=
  0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551
def ellipticP384NB : Nat :=
  0xffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973
def ellipticP521NB : Nat :=
  0x01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409

/-- `elliptic_sqrt_mod` branches on `p % 4 = 3` (`elliptic.x:350-357`;
else path is Tonelli-Shanks).  P-256/P-384/P-521 take the shortcut, while
P-224 takes the general branch; all prime moduli and all curve orders are odd. -/
theorem ellipticPMod4Branch_spec :
    ellipticP256PB % 4 = 3 ∧ ellipticP384PB % 4 = 3 ∧
    ellipticP521PB % 4 = 3 ∧ ellipticP224PB % 4 = 1 ∧
    ellipticP224PB % 2 = 1 ∧ ellipticP256PB % 2 = 1 ∧
    ellipticP384PB % 2 = 1 ∧ ellipticP521PB % 2 = 1 ∧
    ellipticP224NB % 2 = 1 ∧ ellipticP256NB % 2 = 1 ∧
    ellipticP384NB % 2 = 1 ∧ ellipticP521NB % 2 = 1 := by
  decide

/-! ### 4.2 Jacobian addition branch and affine conversion -/

/-- Reduced modular difference `(a - b) mod p` as a nonnegative remainder
(`elliptic_mod`, `elliptic.x:52-54`). -/
def ellipticModSubBM (a b p : Nat) : Nat := (a + p - b) % p

inductive EllipticAddBranchBM where
  | dbl
  | inf
  | fin
  deriving DecidableEq

/-- Branch selection of `elliptic_jac_add` (`elliptic.x:220-227`) on reduced
projected coordinates `u1,u2,s1,s2`: `h = 0, r = 0` doubles, `h = 0, r ≠ 0`
returns infinity, `h ≠ 0` takes the general addition formula. -/
def ellipticJacAddBranchBM (u1 u2 s1 s2 p : Nat) : EllipticAddBranchBM :=
  let h := ellipticModSubBM u2 u1 p
  let r := ellipticModSubBM s2 s1 p
  if h = 0 then
    if r = 0 then .dbl else .inf
  else .fin

theorem ellipticJacAddBranch_spec (u1 u2 s1 s2 p : Nat)
    (hp : 0 < p) (hu1 : u1 < p) (hu2 : u2 < p)
    (hs1 : s1 < p) (hs2 : s2 < p) :
    (ellipticJacAddBranchBM u1 u2 s1 s2 p = .dbl ↔
      u1 = u2 ∧ s1 = s2) ∧
    (ellipticJacAddBranchBM u1 u2 s1 s2 p = .inf ↔
      u1 = u2 ∧ s1 ≠ s2) ∧
    (ellipticJacAddBranchBM u1 u2 s1 s2 p = .fin ↔ u1 ≠ u2) := by
  have hsub : ∀ (a b : Nat), a < p → b < p →
      ((a + p - b) % p = 0 ↔ a = b) := by
    intro a b ha hb
    constructor
    · intro hzero
      by_cases heq : a = b
      · exact heq
      · exfalso
        by_cases hba : b < a
        · have hexpr : a + p - b = (a - b) + p * 1 := by omega
          rw [hexpr, Nat.add_mul_mod_self_left] at hzero
          have hlt : a - b < p := by omega
          rw [Nat.mod_eq_of_lt hlt] at hzero
          omega
        · have hab : a < b := by omega
          have hlt : a + p - b < p := by omega
          have hpos : 0 < a + p - b := by omega
          rw [Nat.mod_eq_of_lt hlt] at hzero
          omega
    · intro heq
      subst heq
      have hexpr : a + p - a = p := by omega
      rw [hexpr, Nat.mod_self]
  have hu := hsub u2 u1 hu2 hu1
  have hs := hsub s2 s1 hs2 hs1
  unfold ellipticJacAddBranchBM ellipticModSubBM
  dsimp only
  by_cases hh : (u2 + p - u1) % p = 0
  · by_cases hr : (s2 + p - s1) % p = 0
    · have h12 : u2 = u1 := hu.mp hh
      have hss : s2 = s1 := hs.mp hr
      have hbr : (if (u2 + p - u1) % p = 0 then
          (if (s2 + p - s1) % p = 0 then EllipticAddBranchBM.dbl
           else EllipticAddBranchBM.inf)
        else EllipticAddBranchBM.fin) = EllipticAddBranchBM.dbl := by
        rw [ite_eq_left hh, ite_eq_left hr]
      rw [hbr]
      refine ⟨?_, ?_, ?_⟩
      · simp only [true_iff]
        exact ⟨h12.symm, hss.symm⟩
      · simp only [reduceCtorEq, false_iff]
        intro h
        exact h.2 hss.symm
      · simp only [reduceCtorEq, false_iff]
        intro h
        exact h h12.symm
    · have h12 : u2 = u1 := hu.mp hh
      have hss : s2 ≠ s1 := by
        intro heq
        exact hr (hs.mpr heq)
      have hbr : (if (u2 + p - u1) % p = 0 then
          (if (s2 + p - s1) % p = 0 then EllipticAddBranchBM.dbl
           else EllipticAddBranchBM.inf)
        else EllipticAddBranchBM.fin) = EllipticAddBranchBM.inf := by
        rw [ite_eq_left hh, ite_eq_right hr]
      rw [hbr]
      refine ⟨?_, ?_, ?_⟩
      · simp only [reduceCtorEq, false_iff]
        intro h
        exact hss (h.2.symm)
      · simp only [true_iff]
        exact ⟨h12.symm, hss.symm⟩
      · simp only [reduceCtorEq, false_iff]
        intro h
        exact h h12.symm
  · have h12 : u2 ≠ u1 := by
      intro heq
      exact hh (hu.mpr heq)
    have hbr : (if (u2 + p - u1) % p = 0 then
        (if (s2 + p - s1) % p = 0 then EllipticAddBranchBM.dbl
         else EllipticAddBranchBM.inf)
      else EllipticAddBranchBM.fin) = EllipticAddBranchBM.fin := by
      rw [ite_eq_right hh]
    rw [hbr]
    refine ⟨?_, ?_, ?_⟩
    · simp only [reduceCtorEq, false_iff]
      intro h
      exact h12 h.1.symm
    · simp only [reduceCtorEq, false_iff]
      intro h
      exact h12 h.1.symm
    · simp only [true_iff]
      exact fun heq => h12 heq.symm

structure EllipticPointBM where
  x : Nat
  y : Nat
  infinity : Bool
  deriving DecidableEq

structure EllipticJacBM where
  x : Nat
  y : Nat
  z : Nat
  infinity : Bool
  deriving DecidableEq

/-- `elliptic_jac_to_affine` when `bigint_mod_inverse` succeeded
(`elliptic.x:167-182`). -/
def ellipticJacToAffineSomeBM (jac : EllipticJacBM) (zInv p : Nat) :
    EllipticPointBM :=
  if jac.infinity then { x := 0, y := 0, infinity := true }
  else if jac.z = 0 then { x := 0, y := 0, infinity := true }
  else
    let zInv2 := (zInv * zInv) % p
    let zInv3 := (zInv2 * zInv) % p
    { x := (jac.x * zInv2) % p,
      y := (jac.y * zInv3) % p,
      infinity := false }

theorem ellipticJacToAffine_some_spec (jac : EllipticJacBM) (zInv p : Nat) :
    (jac.infinity = true →
      ellipticJacToAffineSomeBM jac zInv p =
        { x := 0, y := 0, infinity := true }) ∧
    (jac.infinity = false → jac.z = 0 →
      ellipticJacToAffineSomeBM jac zInv p =
        { x := 0, y := 0, infinity := true }) ∧
    (jac.infinity = false → jac.z ≠ 0 → 0 < p →
      let out := ellipticJacToAffineSomeBM jac zInv p
      out.infinity = false ∧ out.x < p ∧ out.y < p ∧
      out.x = (jac.x * ((zInv * zInv) % p)) % p ∧
      out.y = (jac.y * ((((zInv * zInv) % p) * zInv) % p)) % p) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hinf
    unfold ellipticJacToAffineSomeBM
    rw [ite_eq_left hinf]
  · intro hinf hz
    unfold ellipticJacToAffineSomeBM
    rw [ite_eq_right (by intro h; exact Bool.noConfusion (h.symm.trans hinf))]
    rw [ite_eq_left hz]
  · intro hinf hz hp
    unfold ellipticJacToAffineSomeBM
    have hnotinf : ¬ jac.infinity = true := by
      intro h; exact Bool.noConfusion (h.symm.trans hinf)
    rw [ite_eq_right hnotinf]
    rw [ite_eq_right hz]
    dsimp only
    refine ⟨rfl, Nat.mod_lt _ hp, Nat.mod_lt _ hp, rfl, rfl⟩

/-! ### 4.3 Scalar bit schedule, scalar precondition, square of `p - r` -/

/-- Bit schedule of `elliptic_scalar_mult` (`elliptic.x:257-271`): byte index
`k / 8`, bit position `7 - k % 8`, total `8 * bytes.length` steps. -/
def ellipticScalarStepByteBM (bytes : List Nat) (k : Nat) : Nat :=
  bytes.getD (k / 8) 0 &&& 255

def ellipticScalarStepBitBM (k : Nat) : Nat := 7 - k % 8

def ellipticScalarStepValBM (bytes : List Nat) (k : Nat) : Nat :=
  (ellipticScalarStepByteBM bytes k >>> ellipticScalarStepBitBM k) &&& 1

def ellipticScalarLenBM (bytes : List Nat) : Nat := 8 * bytes.length

theorem ellipticScalarSchedule_spec (bytes : List Nat) :
    (∀ k : Nat, k < ellipticScalarLenBM bytes →
      ellipticScalarStepByteBM bytes k < 256 ∧
      ellipticScalarStepBitBM k < 8 ∧
      ellipticScalarStepBitBM k ≤ 7 ∧
      ellipticScalarStepValBM bytes k < 2 ∧
      ellipticScalarStepValBM bytes k =
        ((bytes.getD (k / 8) 0 &&& 255) >>> (7 - k % 8)) &&& 1) ∧
    ellipticScalarStepValBM [1, 128] 0 = 0 ∧
    ellipticScalarStepValBM [1, 128] 7 = 1 ∧
    ellipticScalarStepValBM [1, 128] 8 = 1 ∧
    ellipticScalarStepValBM [1, 128] 15 = 0 ∧
    ellipticScalarStepBitBM 0 = 7 ∧
    ellipticScalarStepBitBM 7 = 0 := by
  have and255lt : ∀ x : Nat, x &&& 255 < 256 := by
    intro x
    have hx : x &&& 255 = x % 2 ^ 8 := by
      change x &&& (2 ^ 8 - 1) = x % 2 ^ 8
      rw [Nat.and_two_pow_sub_one_eq_mod]
    rw [hx]
    exact Nat.mod_lt _ (by decide)
  have and1lt : ∀ x : Nat, x &&& 1 < 2 := by
    intro x
    have hx : x &&& 1 = x % 2 := by
      change x &&& (2 ^ 1 - 1) = x % 2 ^ 1
      rw [Nat.and_two_pow_sub_one_eq_mod]
    rw [hx]
    exact Nat.mod_lt _ (by decide)
  refine ⟨?_, by decide, by decide, by decide, by decide, by decide,
    by decide⟩
  intro k hk
  have hmod8 : k % 8 < 8 := Nat.mod_lt _ (by decide)
  have hdm : 8 * (k / 8) + k % 8 = k := by
    have h := Nat.div_add_mod k 8
    omega
  have hidx : k / 8 < bytes.length := by
    unfold ellipticScalarLenBM at hk
    omega
  unfold ellipticScalarStepBitBM
  refine ⟨and255lt _, by omega, by omega, ?_, rfl⟩
  unfold ellipticScalarStepValBM
  exact and1lt _

/-- `elliptic_scalar_mult` precondition (`elliptic.x:251-253`): infinity
point, zero scalar or negative scalar all return infinity. -/
def ellipticScalarPreBM (scalar : Int) (pointInf : Bool) : Bool :=
  pointInf || (scalar == 0) || decide (scalar < 0)

theorem ellipticScalarPre_spec (scalar : Int) (pointInf : Bool) :
    ellipticScalarPreBM scalar pointInf = true ↔
      pointInf = true ∨ scalar = 0 ∨ scalar < 0 := by
  unfold ellipticScalarPreBM
  simp only [Bool.or_eq_true, beq_iff_eq, decide_eq_true_eq]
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

/-- Field arithmetic helper for compressed decoding: for `0 < r < p`,
`(p - r)^2 ≡ r^2 (mod p)`. -/
theorem ellipticSquareNeg_spec (p r : Nat) (hp : 0 < p) (hr : r < p) :
    ((p - r) * (p - r)) % p = (r * r) % p := by
  have sq_expand : ∀ (a d : Nat),
      (a + d) * (a + d) = a * a + d * (2 * a + d) := by
    intro a d
    have h2 : 2 * a = a + a := by omega
    rw [h2, Nat.mul_add d (a + a) d, Nat.mul_add d a a]
    rw [Nat.add_mul, Nat.mul_add a a d, Nat.mul_add d a d]
    rw [Nat.mul_comm a d]
    omega
  by_cases h2 : 2 * r ≤ p
  · let d := p - 2 * r
    have hpd : p = 2 * r + d := by omega
    have hpr : p - r = r + d := by omega
    have hident : (p - r) * (p - r) = r * r + d * p := by
      rw [hpr]
      have hexp := sq_expand r d
      rw [← hpd] at hexp
      exact hexp
    rw [hident, Nat.mul_comm d p, Nat.add_mul_mod_self_left]
  · have h2' : p < 2 * r := by omega
    let s := 2 * r - p
    have hps : p = 2 * r - s := by omega
    have hpr : p - r = r - s := by omega
    have hrs : r = (r - s) + s := by omega
    have hp2 : p = 2 * (r - s) + s := by omega
    have hsq : (r - s) * (r - s) = (p - r) * (p - r) := by
      rw [hpr]
    have hsp : s * (2 * (r - s) + s) = s * p := by
      rw [← hp2]
    have hident : r * r = (p - r) * (p - r) + s * p := by
      have hstep : r * r = ((r - s) + s) * ((r - s) + s) := by
        calc
          r * r = ((r - s) + s) * r :=
            congrArg (fun x => x * r) hrs
          _ = ((r - s) + s) * ((r - s) + s) :=
            congrArg (fun x => ((r - s) + s) * x) hrs
      calc
        r * r = ((r - s) + s) * ((r - s) + s) := hstep
        _ = (r - s) * (r - s) + s * (2 * (r - s) + s) :=
          sq_expand (r - s) s
        _ = (p - r) * (p - r) + s * p := by rw [hsq, hsp]
    rw [hident, Nat.mul_comm s p, Nat.add_mul_mod_self_left]

/-! ### 4.4 Compressed y recovery and on-curve law -/

/-- Compressed-point y recovery (`elliptic.x:426-435`): zero root with odd
prefix is invalid; otherwise parity selects `root` or `p - root`. -/
def ellipticCompressedYBM (p root : Nat) (wantOdd : Bool) : Option Nat :=
  if root = 0 then
    if wantOdd then none else some 0
  else if wantOdd then
    if root % 2 = 1 then some root else some ((p - root) % p)
  else
    if root % 2 = 1 then some ((p - root) % p) else some root

theorem ellipticCompressedY_spec (p root : Nat) (wantOdd : Bool)
    (hp : 0 < p) (hroot : root < p) :
    (root = 0 →
      (wantOdd = true → ellipticCompressedYBM p root wantOdd = none) ∧
      (wantOdd = false → ellipticCompressedYBM p root wantOdd = some 0)) ∧
    (0 < root → p % 2 = 1 →
      ∃ y : Nat, ellipticCompressedYBM p root wantOdd = some y ∧
        0 < y ∧ y < p ∧
        y % 2 = (if wantOdd then 1 else 0) ∧
        (y * y) % p = (root * root) % p) := by
  have parity_comp : ∀ r : Nat, 0 < r → r < p → p % 2 = 1 →
      ((p - r) % p) % 2 = 1 - r % 2 := by
    intro r hr0 hrlt hp2
    have hprpos : 0 < p - r := by omega
    have hprlt : p - r < p := by omega
    have hmodp : (p - r) % p = p - r := Nat.mod_eq_of_lt hprlt
    rw [hmodp]
    have hdmr := Nat.div_add_mod r 2
    have hdmp := Nat.div_add_mod p 2
    have hdmpr := Nat.div_add_mod (p - r) 2
    have hmodr : r % 2 < 2 := Nat.mod_lt _ (by decide)
    have hmodpr : (p - r) % 2 < 2 := Nat.mod_lt _ (by decide)
    by_cases hr : r % 2 = 0
    · omega
    · omega
  refine ⟨?_, ?_⟩
  · intro hr0
    unfold ellipticCompressedYBM
    rw [ite_eq_left hr0]
    constructor
    · intro hodd
      rw [ite_eq_left hodd]
    · intro heven
      rw [ite_eq_right (by simp [heven])]
  · intro hpos hp2
    unfold ellipticCompressedYBM
    have hrne : ¬ root = 0 := by omega
    rw [ite_eq_right hrne]
    have hprpos : 0 < p - root := by omega
    have hprlt : p - root < p := by omega
    have hyval : (p - root) % p = p - root := Nat.mod_eq_of_lt hprlt
    have hmodroot : root % 2 < 2 := Nat.mod_lt _ (by decide)
    have hpre : ((p - root) % p) % 2 = 1 - root % 2 :=
      parity_comp root hpos hroot hp2
    by_cases hw : wantOdd = true
    · rw [ite_eq_left hw]
      by_cases hodd : root % 2 = 1
      · rw [ite_eq_left hodd]
        refine ⟨root, rfl, hpos, hroot, ?_, rfl⟩
        rw [ite_eq_left hw]
        exact hodd
      · rw [ite_eq_right hodd]
        have hzero : root % 2 = 0 := by omega
        refine ⟨(p - root) % p, rfl, ?_, ?_, ?_, ?_⟩
        · rw [hyval]
          exact hprpos
        · exact Nat.mod_lt _ hp
        · simp [hpre, hzero, hw]
        · rw [hyval]
          exact ellipticSquareNeg_spec p root hp hroot
    · rw [ite_eq_right hw]
      by_cases hodd : root % 2 = 1
      · rw [ite_eq_left hodd]
        refine ⟨(p - root) % p, rfl, ?_, ?_, ?_, ?_⟩
        · rw [hyval]
          exact hprpos
        · exact Nat.mod_lt _ hp
        · simp [hpre, hodd, hw]
        · rw [hyval]
          exact ellipticSquareNeg_spec p root hp hroot
      · rw [ite_eq_right hodd]
        have hzero : root % 2 = 0 := by omega
        refine ⟨root, rfl, hpos, hroot, ?_, rfl⟩
        simp [hzero, hw]

/-- On-curve right-hand side `x^3 - 3x + b (mod p)` (`elliptic.x:143-149`,
`419-422`). -/
def ellipticOnCurveRhsBM (p x b : Nat) : Nat :=
  let x2 := (x * x) % p
  let x3 := (x2 * x) % p
  let threeX := (3 * x) % p
  (x3 + p + b - threeX) % p

def ellipticOnCurveBM (p x y b : Nat) : Bool :=
  decide ((y * y) % p = ellipticOnCurveRhsBM p x b)

theorem ellipticCompressedPoint_onCurve_spec (p x b root : Nat)
    (wantOdd : Bool) (hp : 0 < p) (hroot : root < p)
    (hrootSq : (root * root) % p = ellipticOnCurveRhsBM p x b) :
    ∀ y : Nat, ellipticCompressedYBM p root wantOdd = some y →
      y < p ∧ (y * y) % p = ellipticOnCurveRhsBM p x b ∧
      ellipticOnCurveBM p x y b = true := by
  intro y hy
  have root_ok :
      root < p ∧ (root * root) % p = ellipticOnCurveRhsBM p x b ∧
      ellipticOnCurveBM p x root b = true := by
    refine ⟨hroot, hrootSq, ?_⟩
    unfold ellipticOnCurveBM
    simp [hrootSq]
  by_cases hr0 : root = 0
  · have zero_ok :
        0 < p ∧ (0 * 0) % p = ellipticOnCurveRhsBM p x b ∧
        ellipticOnCurveBM p x 0 b = true := by
      have hsq0 : (0 * 0) % p = ellipticOnCurveRhsBM p x b := by
        simpa [hr0] using hrootSq
      refine ⟨hp, hsq0, ?_⟩
      unfold ellipticOnCurveBM
      simp [hsq0]
    unfold ellipticCompressedYBM at hy
    rw [ite_eq_left hr0] at hy
    by_cases hw : wantOdd = true
    · rw [ite_eq_left hw] at hy
      simp at hy
    · rw [ite_eq_right hw] at hy
      simp only [Option.some.injEq] at hy
      subst hy
      exact zero_ok
  · unfold ellipticCompressedYBM at hy
    rw [ite_eq_right hr0] at hy
    have pminus_ok :
        (p - root) % p < p ∧
        (((p - root) % p) * ((p - root) % p)) % p =
          ellipticOnCurveRhsBM p x b ∧
        ellipticOnCurveBM p x ((p - root) % p) b = true := by
      have hprlt : p - root < p := by omega
      have hyval : (p - root) % p = p - root := Nat.mod_eq_of_lt hprlt
      have hsq : (((p - root) % p) * ((p - root) % p)) % p =
          (root * root) % p := by
        rw [hyval]
        exact ellipticSquareNeg_spec p root hp hroot
      refine ⟨Nat.mod_lt _ hp, ?_, ?_⟩
      · rw [hsq]
        exact hrootSq
      · unfold ellipticOnCurveBM
        simp [hsq, hrootSq]
    by_cases hw : wantOdd = true
    · rw [ite_eq_left hw] at hy
      by_cases hodd : root % 2 = 1
      · rw [ite_eq_left hodd] at hy
        simp only [Option.some.injEq] at hy
        subst hy
        exact root_ok
      · rw [ite_eq_right hodd] at hy
        simp only [Option.some.injEq] at hy
        subst hy
        exact pminus_ok
    · rw [ite_eq_right hw] at hy
      by_cases hodd : root % 2 = 1
      · rw [ite_eq_left hodd] at hy
        simp only [Option.some.injEq] at hy
        subst hy
        exact pminus_ok
      · rw [ite_eq_right hodd] at hy
        simp only [Option.some.injEq] at hy
        subst hy
        exact root_ok

/-! ## 5. `hashif.x` — cross-interface sums and XOF fixed-stream properties -/

/-- `digest` abstracts the shared `hash_fnv1a_64_value` (`hashif.x:69-71`). -/
def hashifHashSum32BM (digest : List Nat → Nat) (data : List Nat) : Nat :=
  digest data &&& 0xffffffff

def hashifHashSum64BM (digest : List Nat → Nat) (data : List Nat) : Nat :=
  digest data

def hashifHash32Sum32BM (digest : List Nat → Nat) (data : List Nat) : Nat :=
  digest data &&& 0xffffffff

def hashifHash64Sum64BM (digest : List Nat → Nat) (data : List Nat) : Nat :=
  digest data

theorem hashifCrossInterface_spec (digest : List Nat → Nat) (data : List Nat) :
    hashifHashSum32BM digest data = hashifHash32Sum32BM digest data ∧
    hashifHashSum64BM digest data = hashifHash64Sum64BM digest data ∧
    hashifHashSum32BM digest data =
      hashifHashSum64BM digest data % 2 ^ 32 := by
  refine ⟨rfl, rfl, ?_⟩
  unfold hashifHashSum32BM hashifHashSum64BM
  rw [show (0xffffffff : Nat) = 2 ^ 32 - 1 by decide,
    Nat.and_two_pow_sub_one_eq_mod]

/-- Prefix-filling model of `hashif_xof_read` (`hashif.x:125-138`): writes
`n` stream bytes into the prefix of `out`, with stream byte index
`(offset + k + j) % 8` at output position `j` after `k` already-consumed
elements. -/
def hashifXofFillFromBM (digest offset : Nat) :
    Nat → Nat → List Nat → List Nat
  | 0, _, out => out
  | _ + 1, _, [] => []
  | n + 1, k, _ :: rest =>
      ((digest / 256 ^ ((offset + k) % 8)) % 256) ::
        hashifXofFillFromBM digest offset n (k + 1) rest

theorem hashifXofFill_getD_spec (digest offset n : Nat) :
    ∀ (out : List Nat) (k j : Nat), j < n → j < out.length →
      (hashifXofFillFromBM digest offset n k out).getD j 0 =
        (digest / 256 ^ ((offset + k + j) % 8)) % 256 := by
  induction n with
  | zero =>
      intro out k j hj
      omega
  | succ n ih =>
      intro out k j hj hlt
      cases out with
      | nil => simp at hlt
      | cons b rest =>
          cases j with
          | zero =>
              simp only [hashifXofFillFromBM, List.getD_cons_zero]
              have hidx : offset + k + 0 = offset + k := by omega
              rw [hidx]
          | succ j =>
              simp only [hashifXofFillFromBM, List.getD_cons_succ]
              have hjn : j < n := by omega
              have hjrest : j < rest.length := by simp at hlt; omega
              rw [ih rest (k + 1) j hjn hjrest]
              have hidx : offset + (k + 1) + j = offset + k + (j + 1) := by
                omega
              rw [hidx]

theorem hashifXofFill_tail_spec (digest offset n : Nat) :
    ∀ (out : List Nat) (k : Nat), n ≤ out.length →
      (hashifXofFillFromBM digest offset n k out).drop n = out.drop n ∧
      (hashifXofFillFromBM digest offset n k out).length = out.length := by
  induction n with
  | zero =>
      intro out k h
      exact ⟨rfl, rfl⟩
  | succ n ih =>
      intro out k h
      cases out with
      | nil =>
          exact ⟨rfl, rfl⟩
      | cons b rest =>
          have hrest : n ≤ rest.length := by simp at h; omega
          have ih' := ih rest (k + 1) hrest
          simp only [hashifXofFillFromBM]
          constructor
          · rw [List.drop_succ_cons, ih'.1, List.drop_succ_cons]
          · simp only [List.length_cons]
            rw [ih'.2]

/-! ## 6. `hash2x.x` — writer key preservation, byte masking, string append,
and key-swap symmetry -/

structure Hash2xSipHasherBM where
  state : Nat
  key0 : Nat
  key1 : Nat

def hash2xOffsetBasisBM : Nat := 2166136261
def hash2xPrimeBM : Nat := 16777619

def hash2xFoldBM (acc value : Nat) : Nat :=
  let base := (acc ^^^ value) &&& 4294967295
  (base * hash2xPrimeBM) &&& 4294967295

def hash2xHasherWriteBM (h : Hash2xSipHasherBM) (v : Nat) :
    Hash2xSipHasherBM :=
  { h with state := hash2xFoldBM h.state v }

def hash2xHasherWriteByteBM (h : Hash2xSipHasherBM) (v : Nat) :
    Hash2xSipHasherBM :=
  { h with state := hash2xFoldBM h.state (v &&& 255) }

def hash2xStrFoldBM (state : Nat) (text : List Nat) : Nat :=
  text.foldl (fun acc c => hash2xFoldBM acc (c &&& 255)) state

def hash2xHasherWriteStrBM (h : Hash2xSipHasherBM) (text : List Nat) :
    Hash2xSipHasherBM :=
  { h with state := hash2xStrFoldBM h.state text }

def hash2xHasherWriteLengthPrefixBM (h : Hash2xSipHasherBM) (length : Nat) :
    Hash2xSipHasherBM :=
  hash2xHasherWriteBM h length

def hash2xSipHasherNewWithKeysBM (key0 key1 : Nat) : Hash2xSipHasherBM :=
  ⟨hash2xOffsetBasisBM ^^^ key0 ^^^ key1, key0, key1⟩

theorem hash2xHasherWriteByte_mod_spec (h : Hash2xSipHasherBM) (v : Nat) :
    hash2xHasherWriteByteBM h v = hash2xHasherWriteBM h (v % 256) := by
  have h255 : v &&& 255 = v % 256 := by
    rw [show (255 : Nat) = 2 ^ 8 - 1 by decide,
      Nat.and_two_pow_sub_one_eq_mod]
  cases h with
  | mk state key0 key1 =>
      simp [hash2xHasherWriteByteBM, hash2xHasherWriteBM, h255]

theorem hash2xHasherWriters_preserve_keys_spec
    (h : Hash2xSipHasherBM) (v len : Nat) (text : List Nat) :
    (hash2xHasherWriteBM h v).key0 = h.key0 ∧
    (hash2xHasherWriteBM h v).key1 = h.key1 ∧
    (hash2xHasherWriteByteBM h v).key0 = h.key0 ∧
    (hash2xHasherWriteByteBM h v).key1 = h.key1 ∧
    (hash2xHasherWriteStrBM h text).key0 = h.key0 ∧
    (hash2xHasherWriteStrBM h text).key1 = h.key1 ∧
    (hash2xHasherWriteLengthPrefixBM h len).key0 = h.key0 ∧
    (hash2xHasherWriteLengthPrefixBM h len).key1 = h.key1 := by
  cases h with
  | mk state key0 key1 =>
      refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

theorem hash2xStrFoldBM_append (state : Nat) (a b : List Nat) :
    hash2xStrFoldBM state (a ++ b) =
      hash2xStrFoldBM (hash2xStrFoldBM state a) b := by
  unfold hash2xStrFoldBM
  rw [List.foldl_append]

theorem hash2xWriteStr_append_spec (h : Hash2xSipHasherBM) (a b : List Nat) :
    hash2xHasherWriteStrBM (hash2xHasherWriteStrBM h a) b =
      hash2xHasherWriteStrBM h (a ++ b) := by
  cases h with
  | mk state key0 key1 =>
      simp only [hash2xHasherWriteStrBM, hash2xStrFoldBM_append]

theorem hash2xSipHasherNewWithKeys_symm_spec (key0 key1 : Nat) :
    (hash2xSipHasherNewWithKeysBM key0 key1).state =
      (hash2xSipHasherNewWithKeysBM key1 key0).state ∧
    (hash2xSipHasherNewWithKeysBM key0 key1).key0 =
      (hash2xSipHasherNewWithKeysBM key1 key0).key1 ∧
    (hash2xSipHasherNewWithKeysBM key0 key1).key1 =
      (hash2xSipHasherNewWithKeysBM key1 key0).key0 := by
  have hxor : ∀ a b c : Nat, a ^^^ b ^^^ c = a ^^^ c ^^^ b := by
    intro a b c
    rw [Nat.xor_assoc, Nat.xor_assoc, Nat.xor_comm b c]
  unfold hash2xSipHasherNewWithKeysBM
  refine ⟨?_, rfl, rfl⟩
  exact hxor hash2xOffsetBasisBM key0 key1

end XDesign.Stdlib.CryptoMoreB
