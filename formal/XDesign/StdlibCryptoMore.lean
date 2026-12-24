import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 1200000

namespace XDesign.Stdlib.CryptoMore

/-!
# X stdlib crypto contracts: HPKE and ML-DSA complementary pass

Lean 4 core-only (Init) models and machine-checked contracts for pure
computable pieces of:

* `stdlib/ext/crypto/hpke.x` (RFC 9180 HPKE + draft PQ/hybrid KEMs)
* `stdlib/ext/crypto/mldsa.x` (FIPS 204 ML-DSA-44/65/87)

The two modules already have broad algebraic coverage in
`StdlibCrypto2.lean` (HPKE tables, labeled KDF lengths, nonce XOR, context
export gates) and `StdlibCrypto5.lean` (ML-DSA parameter sets, modular
arithmetic, decompose/use-hint, pack/unpack, NTT, hint codecs, sign/verify
gates).  This file deliberately models complementary surface:

* HPKE: `hpke_new_kem` construction dispatch, hybrid X-Wing/NIST labels,
  KEM suite-id and derive/generate output sizes, P-521 candidate clamping,
  key length/curve gates, hybrid encap/decap framing and sizes, hybrid
  derive seed slicing, one-stage secrets/context framing and split,
  two-stage context prefix, key-schedule label ASCII bytes, AEAD error
  routing, public/private key route dispatch, and seal/open framing.
* ML-DSA: copy and NTT multiply-accumulate/subtract pure list operations,
  NTT butterfly and zeta-index safety (forward/inverse layer offsets and
  block counts), `append_w1` 4/6-bit packing layout and bounds, sampler
  seed/nonce framing, sample-in-ball bit-address/sign laws, bit-unpack
  byte addressing, exact error gate messages for message hash / keygen /
  key/public-key / sign / verify / signature length, keygen `xi` and
  expanded-seed splits, sign nonce input framing, `expand_a` matrix shape,
  and key equality under byte-list equality semantics.

Cryptographic operators (SHA-2, SHA-3/SHAKE, HKDF, AEAD, ECDH, ML-KEM,
ML-DSA NTT over large arrays), mutable heap effects, constant-time timing,
and rejection-loop termination are not modelled.  See
`formal/ProofLedgerCryptoMore.md` for conventions, source citations, and
the full gap list.
-/

inductive ResM (α : Type) where
  | ok : α → ResM α
  | error : String → ResM α
  deriving DecidableEq

/-! ## Part 1. HPKE (`stdlib/ext/crypto/hpke.x`) -/

/-! ### 1.1 KEM construction and metadata -/

structure HpkeKemMore where
  id : Nat
  hashKind : Nat
  kdfId : Nat
  nsecret : Nat
  nsk : Nat
  nenc : Nat
  deriving DecidableEq

def hpkeDhX25519MoreM : HpkeKemMore :=
  { id := 0x0020, hashKind := 1, kdfId := 0x0001,
    nsecret := 32, nsk := 32, nenc := 32 }

def hpkeDhP256MoreM : HpkeKemMore :=
  { id := 0x0010, hashKind := 1, kdfId := 0x0001,
    nsecret := 32, nsk := 32, nenc := 65 }

def hpkeDhP384MoreM : HpkeKemMore :=
  { id := 0x0011, hashKind := 2, kdfId := 0x0002,
    nsecret := 48, nsk := 48, nenc := 97 }

def hpkeDhP521MoreM : HpkeKemMore :=
  { id := 0x0012, hashKind := 3, kdfId := 0x0003,
    nsecret := 64, nsk := 66, nenc := 133 }

def hpkeMlkem768MoreM : HpkeKemMore :=
  { id := 0x0041, hashKind := 0, kdfId := 0x0011,
    nsecret := 32, nsk := 64, nenc := 1088 }

def hpkeMlkem1024MoreM : HpkeKemMore :=
  { id := 0x0042, hashKind := 0, kdfId := 0x0011,
    nsecret := 32, nsk := 64, nenc := 1568 }

def hpkeMlkem768x25519MoreM : HpkeKemMore :=
  { id := 0x647a, hashKind := 0, kdfId := 0x0011,
    nsecret := 32, nsk := 32, nenc := 1120 }

def hpkeMlkem768p256MoreM : HpkeKemMore :=
  { id := 0x0050, hashKind := 0, kdfId := 0x0011,
    nsecret := 32, nsk := 32, nenc := 1153 }

def hpkeMlkem1024p384MoreM : HpkeKemMore :=
  { id := 0x0051, hashKind := 0, kdfId := 0x0011,
    nsecret := 32, nsk := 32, nenc := 1665 }

/-- `hpke_new_kem` (`hpke.x:532`–`543`), routing all nine KEM ids. -/
def hpkeNewKemMoreM (id : Nat) : ResM HpkeKemMore :=
  if id = 0x0020 then .ok hpkeDhX25519MoreM
  else if id = 0x0010 then .ok hpkeDhP256MoreM
  else if id = 0x0011 then .ok hpkeDhP384MoreM
  else if id = 0x0012 then .ok hpkeDhP521MoreM
  else if id = 0x0041 then .ok hpkeMlkem768MoreM
  else if id = 0x0042 then .ok hpkeMlkem1024MoreM
  else if id = 0x647a then .ok hpkeMlkem768x25519MoreM
  else if id = 0x0050 then .ok hpkeMlkem768p256MoreM
  else if id = 0x0051 then .ok hpkeMlkem1024p384MoreM
  else .error "hpke: unsupported KEM"

theorem hpkeNewKem_supported :
    hpkeNewKemMoreM 0x0020 = .ok hpkeDhX25519MoreM ∧
    hpkeNewKemMoreM 0x0010 = .ok hpkeDhP256MoreM ∧
    hpkeNewKemMoreM 0x0011 = .ok hpkeDhP384MoreM ∧
    hpkeNewKemMoreM 0x0012 = .ok hpkeDhP521MoreM ∧
    hpkeNewKemMoreM 0x0041 = .ok hpkeMlkem768MoreM ∧
    hpkeNewKemMoreM 0x0042 = .ok hpkeMlkem1024MoreM ∧
    hpkeNewKemMoreM 0x647a = .ok hpkeMlkem768x25519MoreM ∧
    hpkeNewKemMoreM 0x0050 = .ok hpkeMlkem768p256MoreM ∧
    hpkeNewKemMoreM 0x0051 = .ok hpkeMlkem1024p384MoreM := by decide

theorem hpkeNewKem_unsupported (id : Nat)
    (h1 : id ≠ 0x0020) (h2 : id ≠ 0x0010) (h3 : id ≠ 0x0011)
    (h4 : id ≠ 0x0012) (h5 : id ≠ 0x0041) (h6 : id ≠ 0x0042)
    (h7 : id ≠ 0x647a) (h8 : id ≠ 0x0050) (h9 : id ≠ 0x0051) :
    hpkeNewKemMoreM id = .error "hpke: unsupported KEM" := by
  unfold hpkeNewKemMoreM
  rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3,
      ite_eq_right h4, ite_eq_right h5, ite_eq_right h6,
      ite_eq_right h7, ite_eq_right h8, ite_eq_right h9]

def hpkeKemKindMoreM (id : Nat) : Nat :=
  if id = 0x0041 then 1
  else if id = 0x0042 then 2
  else if id = 0x647a then 3
  else if id = 0x0050 then 4
  else if id = 0x0051 then 5
  else 0

/-- Shared size law from `hpke_kem_generate_key` (`hpke.x:632`–`634`) and
`hpke_kem_derive_key_pair` (`hpke.x:658`–`659`): PQ KEMs use 64 bytes of
seed/derived material, hybrid KEMs 32 bytes; non-PQ KEMs have no such
sized branch (0). -/
def hpkeKemOutputSizeMoreM (id : Nat) : Nat :=
  let k := hpkeKemKindMoreM id
  if k = 0 then 0
  else if 3 ≤ k then 32
  else 64

theorem hpkeKemOutputSizes_spec :
    hpkeKemOutputSizeMoreM 0x0041 = 64 ∧
    hpkeKemOutputSizeMoreM 0x0042 = 64 ∧
    hpkeKemOutputSizeMoreM 0x647a = 32 ∧
    hpkeKemOutputSizeMoreM 0x0050 = 32 ∧
    hpkeKemOutputSizeMoreM 0x0051 = 32 ∧
    hpkeKemOutputSizeMoreM 0x0020 = 0 ∧
    hpkeKemOutputSizeMoreM 0x0010 = 0 ∧
    hpkeKemOutputSizeMoreM 0x0011 = 0 ∧
    hpkeKemOutputSizeMoreM 0x0012 = 0 ∧
    hpkeKemOutputSizeMoreM 0x1234 = 0 := by decide

/-! ### 1.2 Hybrid labels, KEM suite id, candidate clamp -/

/-- `hpke_kem_hybrid_label` (`hpke.x:406`–`411`).  The source literal
`"\\.//^\\"` decodes to the RFC X-Wing label `\.//^\` (6 bytes). -/
def hpkeHybridLabelMoreM (kemId : Nat) : List Nat :=
  if kemId = 0x647a then [92, 46, 47, 47, 94, 92]
  else if kemId = 0x0050 then [77, 76, 75, 69, 77, 55, 54, 56, 45, 80, 50, 53, 54]
  else if kemId = 0x0051 then [77, 76, 75, 69, 77, 49, 48, 50, 52, 45, 80, 51, 56, 52]
  else []

theorem hpkeHybridLabel_spec :
    hpkeHybridLabelMoreM 0x647a = [92, 46, 47, 47, 94, 92] ∧
    hpkeHybridLabelMoreM 0x0050 =
      [77, 76, 75, 69, 77, 55, 54, 56, 45, 80, 50, 53, 54] ∧
    hpkeHybridLabelMoreM 0x0051 =
      [77, 76, 75, 69, 77, 49, 48, 50, 52, 45, 80, 51, 56, 52] ∧
    hpkeHybridLabelMoreM 0x0020 = [] ∧
    (hpkeHybridLabelMoreM 0x647a).length = 6 ∧
    (hpkeHybridLabelMoreM 0x0050).length = 13 ∧
    (hpkeHybridLabelMoreM 0x0051).length = 14 ∧
    (hpkeHybridLabelMoreM 0x0020).length = 0 := by decide

/-- Two-byte big-endian encoding `hpke_be16` (`hpke.x:87`–`92`), modelled
with division/modulo on `Nat`. -/
def hpkeBe16MoreM (value : Nat) : List Nat :=
  [(value / 256) % 256, value % 256]

def hpkeKemLabelMoreM : List Nat := [75, 69, 77]

/-- KEM suite id `hpke_concat([bytes.from_string("KEM"), hpke_be16(kem.id)])`
(`hpke.x:657`, `666`, `755`). -/
def hpkeKemSuiteIdMoreM (kemId : Nat) : List Nat :=
  hpkeKemLabelMoreM ++ hpkeBe16MoreM kemId

theorem hpkeKemSuiteId_spec (kemId : Nat) :
    hpkeKemSuiteIdMoreM kemId =
      [75, 69, 77, (kemId / 256) % 256, kemId % 256] ∧
    (hpkeKemSuiteIdMoreM kemId).length = 5 ∧
    hpkeKemSuiteIdMoreM 0x647a = [75, 69, 77, 100, 122] ∧
    hpkeKemSuiteIdMoreM 0x0020 = [75, 69, 77, 0, 32] := by
  have heq : hpkeKemSuiteIdMoreM kemId =
      [75, 69, 77, (kemId / 256) % 256, kemId % 256] := by
    simp [hpkeKemSuiteIdMoreM, hpkeKemLabelMoreM, hpkeBe16MoreM]
  refine ⟨heq, ?_, by decide, by decide⟩
  rw [heq]
  simp

/-- P-521 seed candidate mapping at `hpke.x:689`–`692`: source sets
`sk[0] = (_runtime_bytes_get(sk, 0) & 255) & 1`, i.e. `b % 2`. -/
def hpkeP521ClampSkMoreM (sk : List Nat) : List Nat :=
  match sk with
  | [] => []
  | b :: rest => (b % 2) :: rest

theorem hpkeP521ClampSk_spec (sk : List Nat) :
    (hpkeP521ClampSkMoreM sk).length = sk.length ∧
    (∀ b rest, hpkeP521ClampSkMoreM (b :: rest) = (b % 2) :: rest) ∧
    (∀ b rest, (hpkeP521ClampSkMoreM (b :: rest)).getD 0 0 < 2) ∧
    hpkeP521ClampSkMoreM (hpkeP521ClampSkMoreM sk) =
      hpkeP521ClampSkMoreM sk := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · cases sk with
    | nil => rfl
    | cons b rest => simp [hpkeP521ClampSkMoreM]
  · intro b rest; rfl
  · intro b rest
    simp [hpkeP521ClampSkMoreM]
    exact Nat.mod_lt _ (by decide : 0 < 2)
  · cases sk with
    | nil => rfl
    | cons b rest =>
        simp [hpkeP521ClampSkMoreM]

/-! ### 1.3 Hybrid key constructors, sizes and length gates -/

/-- Curve-to-KEM selection shared by `hpke_new_hybrid_public_key`
(`hpke.x:792`–`797`) and `hpke_new_hybrid_private_key`
(`hpke.x:811`–`816`). -/
def hpkeHybridKemForCurveMoreM (curveId : Nat) : ResM Nat :=
  if curveId = 0 then .ok 0x647a
  else if curveId = 1 then .ok 0x0050
  else if curveId = 2 then .ok 0x0051
  else .error "hpke: unsupported curve"

theorem hpkeHybridKemForCurve_spec (c : Nat) :
    (c = 0 → hpkeHybridKemForCurveMoreM c = .ok 0x647a) ∧
    (c = 1 → hpkeHybridKemForCurveMoreM c = .ok 0x0050) ∧
    (c = 2 → hpkeHybridKemForCurveMoreM c = .ok 0x0051) ∧
    (c ≠ 0 → c ≠ 1 → c ≠ 2 →
      hpkeHybridKemForCurveMoreM c = .error "hpke: unsupported curve") := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; subst h; unfold hpkeHybridKemForCurveMoreM
    rw [ite_eq_left rfl]
  · intro h; subst h; unfold hpkeHybridKemForCurveMoreM
    rw [ite_eq_right (by decide : ¬ (1 : Nat) = 0),
        ite_eq_left rfl]
  · intro h; subst h; unfold hpkeHybridKemForCurveMoreM
    rw [ite_eq_right (by decide : ¬ (2 : Nat) = 0),
        ite_eq_right (by decide : ¬ (2 : Nat) = 1),
        ite_eq_left rfl]
  · intro h0 h1 h2
    unfold hpkeHybridKemForCurveMoreM
    rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2]

/-- `hpke_new_mlkem_public_key` (`hpke.x:765`–`778`) length selection. -/
def hpkeNewMlkemPublicKeyKemMoreM (len : Nat) : ResM Nat :=
  if len = 1184 then .ok 0x0041
  else if len = 1568 then .ok 0x0042
  else .error "hpke: unsupported public key type"

theorem hpkeNewMlkemPublicKeyKem_spec (len : Nat) :
    (len = 1184 → hpkeNewMlkemPublicKeyKemMoreM len = .ok 0x0041) ∧
    (len = 1568 → hpkeNewMlkemPublicKeyKemMoreM len = .ok 0x0042) ∧
    (len ≠ 1184 → len ≠ 1568 →
      hpkeNewMlkemPublicKeyKemMoreM len =
        .error "hpke: unsupported public key type") := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; subst h; unfold hpkeNewMlkemPublicKeyKemMoreM
    rw [ite_eq_left rfl]
  · intro h; subst h; unfold hpkeNewMlkemPublicKeyKemMoreM
    rw [ite_eq_right (by decide : ¬ (1568 : Nat) = 1184),
        ite_eq_left rfl]
  · intro h1 h2
    unfold hpkeNewMlkemPublicKeyKemMoreM
    rw [ite_eq_right h1, ite_eq_right h2]

/-- `hpke_new_mlkem_private_key` (`hpke.x:780`–`784`) kind selection.
The source reuses the `"unsupported public key type"` message here. -/
def hpkeNewMlkemPrivateKeyKemMoreM (kind : Nat) : ResM Nat :=
  if kind = 768 then .ok 0x0041
  else if kind = 1024 then .ok 0x0042
  else .error "hpke: unsupported public key type"

theorem hpkeNewMlkemPrivateKeyKem_spec (kind : Nat) :
    (kind = 768 → hpkeNewMlkemPrivateKeyKemMoreM kind = .ok 0x0041) ∧
    (kind = 1024 → hpkeNewMlkemPrivateKeyKemMoreM kind = .ok 0x0042) ∧
    (kind ≠ 768 → kind ≠ 1024 →
      hpkeNewMlkemPrivateKeyKemMoreM kind =
        .error "hpke: unsupported public key type") := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; subst h; unfold hpkeNewMlkemPrivateKeyKemMoreM
    rw [ite_eq_left rfl]
  · intro h; subst h; unfold hpkeNewMlkemPrivateKeyKemMoreM
    rw [ite_eq_right (by decide : ¬ (1024 : Nat) = 768),
        ite_eq_left rfl]
  · intro h1 h2
    unfold hpkeNewMlkemPrivateKeyKemMoreM
    rw [ite_eq_right h1, ite_eq_right h2]

def hpkePqPublicSizeMoreM (kemId : Nat) : Nat :=
  if kemId = 0x0042 ∨ kemId = 0x0051 then 1568 else 1184

def hpkePqCiphertextSizeMoreM (kemId : Nat) : Nat :=
  if kemId = 0x0042 ∨ kemId = 0x0051 then 1568 else 1088

def hpkeCurvePointSizeMoreM (kemId : Nat) : Nat :=
  if kemId = 0x647a then 32
  else if kemId = 0x0050 then 65
  else if kemId = 0x0051 then 97
  else 0

theorem hpkeHybridSizes_spec :
    hpkePqPublicSizeMoreM 0x647a + hpkeCurvePointSizeMoreM 0x647a = 1216 ∧
    hpkePqCiphertextSizeMoreM 0x647a + hpkeCurvePointSizeMoreM 0x647a = 1120 ∧
    hpkePqPublicSizeMoreM 0x0050 + hpkeCurvePointSizeMoreM 0x0050 = 1249 ∧
    hpkePqCiphertextSizeMoreM 0x0050 + hpkeCurvePointSizeMoreM 0x0050 = 1153 ∧
    hpkePqPublicSizeMoreM 0x0051 + hpkeCurvePointSizeMoreM 0x0051 = 1665 ∧
    hpkePqCiphertextSizeMoreM 0x0051 + hpkeCurvePointSizeMoreM 0x0051 = 1665 := by
  decide

/-- `hpke_hybrid_encap` public-key length gate and slice split
(`hpke.x:827`–`834`). -/
def hpkeHybridEncapCheckMoreM (kemId : Nat) (raw : List Nat) :
    ResM (List Nat × List Nat) :=
  if raw.length ≠ hpkePqPublicSizeMoreM kemId +
      hpkeCurvePointSizeMoreM kemId then
    .error "hpke: invalid public key size"
  else
    .ok (raw.take (hpkePqPublicSizeMoreM kemId),
      raw.drop (hpkePqPublicSizeMoreM kemId))

theorem hpkeHybridEncapGate_spec (kemId : Nat) (raw : List Nat)
    (pq pt : Nat)
    (hpq : hpkePqPublicSizeMoreM kemId = pq)
    (hpt : hpkeCurvePointSizeMoreM kemId = pt) :
    (raw.length ≠ pq + pt →
      hpkeHybridEncapCheckMoreM kemId raw =
        .error "hpke: invalid public key size") ∧
    (raw.length = pq + pt →
      ∃ first second,
        hpkeHybridEncapCheckMoreM kemId raw = .ok (first, second) ∧
        first.length = pq ∧ second.length = pt ∧ first ++ second = raw) := by
  constructor
  · intro hne
    unfold hpkeHybridEncapCheckMoreM
    rw [hpq, hpt, ite_eq_left hne]
  · intro heq
    have hnot : ¬ (raw.length ≠ pq + pt) := by intro h; exact h heq
    unfold hpkeHybridEncapCheckMoreM
    rw [hpq, hpt, ite_eq_right hnot]
    have hle : pq ≤ raw.length := by omega
    refine ⟨raw.take pq, raw.drop pq, rfl, ?_, ?_, ?_⟩
    · rw [List.length_take, Nat.min_eq_left hle]
    · rw [List.length_drop]; omega
    · exact List.take_append_drop pq raw

/-- `hpke_hybrid_decap` encapsulated-key length gate and slice split
(`hpke.x:872`–`879`). -/
def hpkeHybridDecapCheckMoreM (kemId : Nat) (enc : List Nat) :
    ResM (List Nat × List Nat) :=
  if enc.length ≠ hpkePqCiphertextSizeMoreM kemId +
      hpkeCurvePointSizeMoreM kemId then
    .error "hpke: invalid encapsulated key size"
  else
    .ok (enc.take (hpkePqCiphertextSizeMoreM kemId),
      enc.drop (hpkePqCiphertextSizeMoreM kemId))

theorem hpkeHybridDecapGate_spec (kemId : Nat) (enc : List Nat)
    (pqCt pt : Nat)
    (hpq : hpkePqCiphertextSizeMoreM kemId = pqCt)
    (hpt : hpkeCurvePointSizeMoreM kemId = pt) :
    (enc.length ≠ pqCt + pt →
      hpkeHybridDecapCheckMoreM kemId enc =
        .error "hpke: invalid encapsulated key size") ∧
    (enc.length = pqCt + pt →
      ∃ first second,
        hpkeHybridDecapCheckMoreM kemId enc = .ok (first, second) ∧
        first.length = pqCt ∧ second.length = pt ∧ first ++ second = enc) := by
  constructor
  · intro hne
    unfold hpkeHybridDecapCheckMoreM
    rw [hpq, hpt, ite_eq_left hne]
  · intro heq
    have hnot : ¬ (enc.length ≠ pqCt + pt) := by intro h; exact h heq
    unfold hpkeHybridDecapCheckMoreM
    rw [hpq, hpt, ite_eq_right hnot]
    have hle : pqCt ≤ enc.length := by omega
    refine ⟨enc.take pqCt, enc.drop pqCt, rfl, ?_, ?_, ?_⟩
    · rw [List.length_take, Nat.min_eq_left hle]
    · rw [List.length_drop]; omega
    · exact List.take_append_drop pqCt enc

/-! ### 1.4 Hybrid derive seed framing -/

def hpkeHybridDeriveGateMoreM (seedLen : Nat) : ResM Nat :=
  if seedLen ≠ 32 then .error "hpke: invalid hybrid KEM secret length"
  else .ok 32

theorem hpkeHybridDeriveGate_spec (seedLen : Nat) :
    (seedLen ≠ 32 →
      hpkeHybridDeriveGateMoreM seedLen =
        .error "hpke: invalid hybrid KEM secret length") ∧
    (seedLen = 32 → hpkeHybridDeriveGateMoreM seedLen = .ok 32) := by
  constructor
  · intro hne
    unfold hpkeHybridDeriveGateMoreM
    rw [ite_eq_left hne]
  · intro heq
    have hnot : ¬ (seedLen ≠ 32) := by intro h; exact h heq
    unfold hpkeHybridDeriveGateMoreM
    rw [ite_eq_right hnot]

def hpkeHybridDeriveNeededMoreM (curveSeedSize attempt : Nat) : Nat :=
  64 + curveSeedSize * (attempt + 1)

def hpkeHybridDeriveStartMoreM (curveSeedSize attempt : Nat) : Nat :=
  64 + curveSeedSize * attempt

def hpkeHybridDerivePqSeedMoreM (stream : List Nat) : List Nat :=
  stream.take 64

def hpkeHybridDeriveCandidateMoreM (stream : List Nat)
    (curveSeedSize attempt : Nat) : List Nat :=
  (stream.drop (hpkeHybridDeriveStartMoreM curveSeedSize attempt)).take
    curveSeedSize

theorem hpkeHybridDerive_slices (curveSeedSize attempt : Nat)
    (stream : List Nat)
    (hlen : stream.length =
      hpkeHybridDeriveNeededMoreM curveSeedSize attempt) :
    (hpkeHybridDerivePqSeedMoreM stream).length = 64 ∧
    (hpkeHybridDeriveCandidateMoreM stream curveSeedSize attempt).length =
      curveSeedSize ∧
    hpkeHybridDeriveStartMoreM curveSeedSize attempt + curveSeedSize =
      hpkeHybridDeriveNeededMoreM curveSeedSize attempt := by
  have hmul : curveSeedSize * (attempt + 1) =
      curveSeedSize * attempt + curveSeedSize := by
    rw [Nat.mul_add, Nat.mul_one]
  have hlen64 : 64 ≤ stream.length := by
    rw [hlen]; unfold hpkeHybridDeriveNeededMoreM; omega
  have hstartLen : hpkeHybridDeriveStartMoreM curveSeedSize attempt ≤
      stream.length := by
    rw [hlen]; unfold hpkeHybridDeriveStartMoreM hpkeHybridDeriveNeededMoreM
    rw [hmul]; omega
  have hdrop : stream.length -
      hpkeHybridDeriveStartMoreM curveSeedSize attempt = curveSeedSize := by
    rw [hlen]; unfold hpkeHybridDeriveStartMoreM hpkeHybridDeriveNeededMoreM
    rw [hmul]; omega
  refine ⟨?_, ?_, ?_⟩
  · unfold hpkeHybridDerivePqSeedMoreM
    rw [List.length_take, Nat.min_eq_left hlen64]
  · unfold hpkeHybridDeriveCandidateMoreM
    rw [List.length_take, List.length_drop, hdrop]
    exact Nat.min_self curveSeedSize
  · unfold hpkeHybridDeriveStartMoreM hpkeHybridDeriveNeededMoreM
    rw [hmul]; omega

/-! ### 1.5 Key schedule framing and labels -/

/-- One-stage `secrets` prefix at `hpke.x:1003`:
`be16(0) || be16(len(ss)) || ss`. -/
def hpkeOneStageSecretsMoreM (sharedSecret : List Nat) : List Nat :=
  [0, 0] ++ hpkeBe16MoreM sharedSecret.length ++ sharedSecret

theorem hpkeOneStageSecrets_spec (ss : List Nat) :
    hpkeOneStageSecretsMoreM ss =
      [0, 0, (ss.length / 256) % 256, ss.length % 256] ++ ss ∧
    (hpkeOneStageSecretsMoreM ss).length = 4 + ss.length ∧
    (hpkeOneStageSecretsMoreM ss).drop 4 = ss := by
  have heq : hpkeOneStageSecretsMoreM ss =
      [0, 0, (ss.length / 256) % 256, ss.length % 256] ++ ss := by
    simp [hpkeOneStageSecretsMoreM, hpkeBe16MoreM]
  refine ⟨heq, ?_, ?_⟩
  · rw [heq]; simp; omega
  · rw [heq]
    simp

/-- One-stage `ks_context` prefix at `hpke.x:1004`:
`0x00 || be16(0) || be16(len(info)) || info`. -/
def hpkeOneStageKsContextMoreM (info : List Nat) : List Nat :=
  [0, 0, 0] ++ hpkeBe16MoreM info.length ++ info

theorem hpkeOneStageKsContext_spec (info : List Nat) :
    hpkeOneStageKsContextMoreM info =
      [0, 0, 0, (info.length / 256) % 256, info.length % 256] ++ info ∧
    (hpkeOneStageKsContextMoreM info).length = 5 + info.length ∧
    (hpkeOneStageKsContextMoreM info).drop 5 = info := by
  have heq : hpkeOneStageKsContextMoreM info =
      [0, 0, 0, (info.length / 256) % 256, info.length % 256] ++ info := by
    simp [hpkeOneStageKsContextMoreM, hpkeBe16MoreM]
  refine ⟨heq, ?_, ?_⟩
  · rw [heq]; simp; omega
  · rw [heq]
    simp

def hpkeSliceMoreM (xs : List Nat) (start stop : Nat) : List Nat :=
  (xs.drop start).take (stop - start)

structure HpkeOneStagePartsMore where
  key : List Nat
  nonce : List Nat
  exporter : List Nat
  deriving DecidableEq

/-- Slices performed on the one-stage derived secret at `hpke.x:1009`–`1011`. -/
def hpkeOneStageSplitMoreM (secret : List Nat) (keySize nonceSize : Nat) :
    HpkeOneStagePartsMore where
  key := hpkeSliceMoreM secret 0 keySize
  nonce := hpkeSliceMoreM secret keySize (keySize + nonceSize)
  exporter := hpkeSliceMoreM secret (keySize + nonceSize) secret.length

theorem hpkeOneStageSplit_spec (secret : List Nat)
    (keySize nonceSize nh : Nat)
    (hlen : secret.length = keySize + nonceSize + nh) :
    (hpkeOneStageSplitMoreM secret keySize nonceSize).key.length = keySize ∧
    (hpkeOneStageSplitMoreM secret keySize nonceSize).nonce.length = nonceSize ∧
    (hpkeOneStageSplitMoreM secret keySize nonceSize).exporter.length = nh ∧
    ((hpkeOneStageSplitMoreM secret keySize nonceSize).key ++
      (hpkeOneStageSplitMoreM secret keySize nonceSize).nonce) ++
      (hpkeOneStageSplitMoreM secret keySize nonceSize).exporter = secret := by
  have hkey : (hpkeOneStageSplitMoreM secret keySize nonceSize).key =
      secret.take keySize := by
    simp [hpkeOneStageSplitMoreM, hpkeSliceMoreM]
  have hnon : (hpkeOneStageSplitMoreM secret keySize nonceSize).nonce =
      (secret.drop keySize).take nonceSize := by
    have hsub : keySize + nonceSize - keySize = nonceSize := by omega
    simp [hpkeOneStageSplitMoreM, hpkeSliceMoreM, hsub]
  have hexp : (hpkeOneStageSplitMoreM secret keySize nonceSize).exporter =
      secret.drop (keySize + nonceSize) := by
    unfold hpkeOneStageSplitMoreM hpkeSliceMoreM
    have hlenDrop : (secret.drop (keySize + nonceSize)).length =
        secret.length - (keySize + nonceSize) := List.length_drop
    rw [← hlenDrop, List.take_length]
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [hkey, List.length_take]
    have hle : keySize ≤ secret.length := by omega
    rw [Nat.min_eq_left hle]
  · rw [hnon, List.length_take, List.length_drop]
    have hle : nonceSize ≤ secret.length - keySize := by omega
    rw [Nat.min_eq_left hle]
  · rw [hexp, List.length_drop]
    omega
  · rw [hkey, hnon, hexp]
    have h1 : secret.take keySize ++ secret.drop keySize = secret :=
      List.take_append_drop keySize secret
    have h2 : (secret.drop keySize).take nonceSize ++
        (secret.drop keySize).drop nonceSize = secret.drop keySize :=
      List.take_append_drop nonceSize (secret.drop keySize)
    have hdrop : (secret.drop keySize).drop nonceSize =
        secret.drop (keySize + nonceSize) := by
      rw [List.drop_drop]
    calc
      (secret.take keySize ++ (secret.drop keySize).take nonceSize) ++
          secret.drop (keySize + nonceSize)
          = (secret.take keySize ++ (secret.drop keySize).take nonceSize) ++
              (secret.drop keySize).drop nonceSize := by rw [hdrop]
      _ = secret.take keySize ++
              ((secret.drop keySize).take nonceSize ++
                (secret.drop keySize).drop nonceSize) := by
            rw [List.append_assoc]
      _ = secret.take keySize ++ secret.drop keySize := by rw [h2]
      _ = secret := h1

/-- Two-stage `ks_context` prefix at `hpke.x:1027`:
`0x00 || psk_id_hash || info_hash`. -/
def hpkeTwoStageKsContextMoreM (pskIdHash infoHash : List Nat) : List Nat :=
  0 :: (pskIdHash ++ infoHash)

theorem hpkeTwoStageKsContext_spec (pskIdHash infoHash : List Nat) :
    hpkeTwoStageKsContextMoreM pskIdHash infoHash =
      0 :: (pskIdHash ++ infoHash) ∧
    (hpkeTwoStageKsContextMoreM pskIdHash infoHash).length =
      1 + pskIdHash.length + infoHash.length ∧
    (hpkeTwoStageKsContextMoreM pskIdHash infoHash).getD 0 99 = 0 ∧
    (hpkeTwoStageKsContextMoreM pskIdHash infoHash).drop 1 =
      pskIdHash ++ infoHash := by
  refine ⟨rfl, ?_, ?_, ?_⟩
  · simp [hpkeTwoStageKsContextMoreM]; omega
  · simp [hpkeTwoStageKsContextMoreM]
  · simp [hpkeTwoStageKsContextMoreM]

/-! ASCII byte lists for the RFC 9180 labels used by the key schedule,
KEM extract/expand, and DHKEM derive-key-pair paths. -/

def hpkeLabelPskIdHashMoreM : List Nat :=
  [112, 115, 107, 95, 105, 100, 95, 104, 97, 115, 104]
def hpkeLabelInfoHashMoreM : List Nat :=
  [105, 110, 102, 111, 95, 104, 97, 115, 104]
def hpkeLabelSecretMoreM : List Nat := [115, 101, 99, 114, 101, 116]
def hpkeLabelKeyMoreM : List Nat := [107, 101, 121]
def hpkeLabelBaseNonceMoreM : List Nat :=
  [98, 97, 115, 101, 95, 110, 111, 110, 99, 101]
def hpkeLabelExpMoreM : List Nat := [101, 120, 112]
def hpkeLabelSecMoreM : List Nat := [115, 101, 99]
def hpkeLabelEaePrkMoreM : List Nat := [101, 97, 101, 95, 112, 114, 107]
def hpkeLabelSharedSecretMoreM : List Nat :=
  [115, 104, 97, 114, 101, 100, 95, 115, 101, 99, 114, 101, 116]
def hpkeLabelDkpPrkMoreM : List Nat := [100, 107, 112, 95, 112, 114, 107]
def hpkeLabelSkMoreM : List Nat := [115, 107]
def hpkeLabelCandidateMoreM : List Nat :=
  [99, 97, 110, 100, 105, 100, 97, 116, 101]
def hpkeLabelDeriveKeyPairMoreM : List Nat :=
  [68, 101, 114, 105, 118, 101, 75, 101, 121, 80, 97, 105, 114]

theorem hpkeKeyScheduleLabels_spec :
    hpkeLabelPskIdHashMoreM =
      [112, 115, 107, 95, 105, 100, 95, 104, 97, 115, 104] ∧
    hpkeLabelPskIdHashMoreM.length = 11 ∧
    hpkeLabelInfoHashMoreM =
      [105, 110, 102, 111, 95, 104, 97, 115, 104] ∧
    hpkeLabelInfoHashMoreM.length = 9 ∧
    hpkeLabelSecretMoreM = [115, 101, 99, 114, 101, 116] ∧
    hpkeLabelSecretMoreM.length = 6 ∧
    hpkeLabelKeyMoreM = [107, 101, 121] ∧
    hpkeLabelKeyMoreM.length = 3 ∧
    hpkeLabelBaseNonceMoreM =
      [98, 97, 115, 101, 95, 110, 111, 110, 99, 101] ∧
    hpkeLabelBaseNonceMoreM.length = 10 ∧
    hpkeLabelExpMoreM = [101, 120, 112] ∧
    hpkeLabelExpMoreM.length = 3 ∧
    hpkeLabelSecMoreM = [115, 101, 99] ∧
    hpkeLabelSecMoreM.length = 3 ∧
    hpkeLabelEaePrkMoreM = [101, 97, 101, 95, 112, 114, 107] ∧
    hpkeLabelEaePrkMoreM.length = 7 ∧
    hpkeLabelSharedSecretMoreM =
      [115, 104, 97, 114, 101, 100, 95, 115, 101, 99, 114, 101, 116] ∧
    hpkeLabelSharedSecretMoreM.length = 13 ∧
    hpkeLabelDkpPrkMoreM = [100, 107, 112, 95, 112, 114, 107] ∧
    hpkeLabelDkpPrkMoreM.length = 7 ∧
    hpkeLabelSkMoreM = [115, 107] ∧
    hpkeLabelSkMoreM.length = 2 ∧
    hpkeLabelCandidateMoreM = [99, 97, 110, 100, 105, 100, 97, 116, 101] ∧
    hpkeLabelCandidateMoreM.length = 9 ∧
    hpkeLabelDeriveKeyPairMoreM =
      [68, 101, 114, 105, 118, 101, 75, 101, 121, 80, 97, 105, 114] ∧
    hpkeLabelDeriveKeyPairMoreM.length = 13 := by decide

/-! ### 1.6 AEAD routes, encap/decap dispatch, seal/open framing -/

/-- AEAD precondition/gate shared by `hpke_aead_seal` (`hpke.x:291`–`309`)
and `hpke_aead_open` (`hpke.x:311`–`331`); `ok` carries the key size. -/
def hpkeAeadGateMoreM (id : Nat) : ResM Nat :=
  if id = 0xFFFF then .error "export-only instantiation"
  else if id = 0x0001 then .ok 16
  else if id = 0x0002 then .ok 32
  else if id = 0x0003 then .ok 32
  else .error "hpke: unsupported AEAD"

theorem hpkeAeadGate_spec :
    hpkeAeadGateMoreM 0xFFFF = .error "export-only instantiation" ∧
    hpkeAeadGateMoreM 0x0001 = .ok 16 ∧
    hpkeAeadGateMoreM 0x0002 = .ok 32 ∧
    hpkeAeadGateMoreM 0x0003 = .ok 32 ∧
    hpkeAeadGateMoreM 0x0004 = .error "hpke: unsupported AEAD" ∧
    (∀ id, id ≠ 0xFFFF → id ≠ 0x0001 → id ≠ 0x0002 → id ≠ 0x0003 →
      hpkeAeadGateMoreM id = .error "hpke: unsupported AEAD") := by
  refine ⟨by decide, by decide, by decide, by decide, by decide, ?_⟩
  intro id h1 h2 h3 h4
  unfold hpkeAeadGateMoreM
  rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3, ite_eq_right h4]

inductive HpkeKemRouteMoreM where
  | dhkem
  | pq
  | hybrid
  deriving DecidableEq

/-- Shared branch classifier for `hpke_kem_new_private_key`
(`hpke.x:590`–`625`), `hpke_public_key_encap` (`hpke.x:910`–`913`) and
`hpke_private_key_decap` (`hpke.x:952`–`955`). -/
def hpkeKemRouteMoreM (kemId : Nat) : HpkeKemRouteMoreM :=
  let k := hpkeKemKindMoreM kemId
  if k = 1 ∨ k = 2 then .pq
  else if 3 ≤ k then .hybrid
  else .dhkem

theorem hpkeKemRoute_spec :
    hpkeKemRouteMoreM 0x0041 = .pq ∧
    hpkeKemRouteMoreM 0x0042 = .pq ∧
    hpkeKemRouteMoreM 0x647a = .hybrid ∧
    hpkeKemRouteMoreM 0x0050 = .hybrid ∧
    hpkeKemRouteMoreM 0x0051 = .hybrid ∧
    hpkeKemRouteMoreM 0x0020 = .dhkem ∧
    hpkeKemRouteMoreM 0x0010 = .dhkem ∧
    hpkeKemRouteMoreM 0x0011 = .dhkem ∧
    hpkeKemRouteMoreM 0x0012 = .dhkem := by decide

def hpkeSealFrameMoreM (enc ciphertext : List Nat) : List Nat :=
  enc ++ ciphertext

theorem hpkeSealFrame_spec (enc ciphertext : List Nat) :
    (hpkeSealFrameMoreM enc ciphertext).length =
      enc.length + ciphertext.length ∧
    (hpkeSealFrameMoreM enc ciphertext).take enc.length = enc ∧
    (hpkeSealFrameMoreM enc ciphertext).drop enc.length = ciphertext := by
  unfold hpkeSealFrameMoreM
  exact ⟨by simp, List.take_left, List.drop_left⟩

/-- `hpke_open` prefix gate and split (`hpke.x:1180`–`1187`). -/
def hpkeOpenFrameMoreM (encSize : Nat) (ciphertext : List Nat) :
    ResM (List Nat × List Nat) :=
  if ciphertext.length < encSize then .error "ciphertext too short"
  else .ok (ciphertext.take encSize, ciphertext.drop encSize)

theorem hpkeOpenFrame_spec (encSize : Nat) (ciphertext : List Nat) :
    (ciphertext.length < encSize →
      hpkeOpenFrameMoreM encSize ciphertext = .error "ciphertext too short") ∧
    (encSize ≤ ciphertext.length →
      ∃ enc ct,
        hpkeOpenFrameMoreM encSize ciphertext = .ok (enc, ct) ∧
        enc.length = encSize ∧
        ct.length = ciphertext.length - encSize ∧
        enc ++ ct = ciphertext) := by
  constructor
  · intro hlt
    unfold hpkeOpenFrameMoreM
    rw [ite_eq_left hlt]
  · intro hle
    have hnot : ¬ ciphertext.length < encSize := by omega
    unfold hpkeOpenFrameMoreM
    rw [ite_eq_right hnot]
    refine ⟨ciphertext.take encSize, ciphertext.drop encSize, rfl, ?_, ?_, ?_⟩
    · rw [List.length_take, Nat.min_eq_left hle]
    · rw [List.length_drop]
    · exact List.take_append_drop encSize ciphertext

/-! ## Part 2. ML-DSA (`stdlib/ext/crypto/mldsa.x`) -/

def mldsaQ : Nat := 8380417
def mldsaN : Nat := 256

/-! ### 2.1 Pure array-operation helpers (`copy`, multiply-accumulate) -/

theorem mldsaGetDMapRange (n : Nat) (f : Nat → Nat) (i : Nat) (hi : i < n) :
    ((List.range n).map f).getD i 0 = f i := by
  rw [List.getD_eq_getElem?_getD]
  change (List.map f (List.range n))[i]?.getD 0 = f i
  rw [List.getElem?_map, List.getElem?_range hi]
  rfl

/-- `mldsa_copy_poly` (`mldsa.x:158`–`166`). -/
def mldsaCopyPolyMoreM (p : List Nat) : List Nat :=
  (List.range 256).map (fun i => p.getD i 0)

theorem mldsaCopyPoly_spec (p : List Nat) :
    (mldsaCopyPolyMoreM p).length = 256 ∧
    (∀ i < 256, (mldsaCopyPolyMoreM p).getD i 0 = p.getD i 0) ∧
    (p.length = 256 → mldsaCopyPolyMoreM p = p) := by
  refine ⟨by simp [mldsaCopyPolyMoreM], ?_, ?_⟩
  · intro i hi
    unfold mldsaCopyPolyMoreM
    exact mldsaGetDMapRange 256 (fun i => p.getD i 0) i hi
  · intro hlen
    apply List.ext_getElem?
    intro i
    by_cases hi : i < 256
    · have h1 : (List.map (fun i => p.getD i 0) (List.range 256))[i]? =
          some (p.getD i 0) := by
        rw [List.getElem?_map, List.getElem?_range hi]
        rfl
      have h2 : p[i]? = some (p.getD i 0) := by
        rw [List.getElem?_eq_getElem (by omega : i < p.length)]
        rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem (by omega : i < p.length)]
        simp
      unfold mldsaCopyPolyMoreM
      rw [h1, h2]
    · have h1 : (List.map (fun i => p.getD i 0) (List.range 256))[i]? = none := by
        apply List.getElem?_eq_none
        rw [List.length_map, List.length_range]
        omega
      have h2 : p[i]? = none := List.getElem?_eq_none (by omega)
      unfold mldsaCopyPolyMoreM
      rw [h1, h2]

/-- `mldsa_ntt_mul_addto` (`mldsa.x:246`–`252`), pointwise list model. -/
def mldsaMulAddToMoreM (acc a b : List Nat) : List Nat :=
  (List.range 256).map (fun i =>
    (acc.getD i 0 + a.getD i 0 * b.getD i 0) % mldsaQ)

theorem mldsaMulAddTo_spec (acc a b : List Nat) :
    (mldsaMulAddToMoreM acc a b).length = 256 ∧
    (∀ i < 256, (mldsaMulAddToMoreM acc a b).getD i 0 =
      (acc.getD i 0 + a.getD i 0 * b.getD i 0) % mldsaQ) ∧
    (∀ x ∈ mldsaMulAddToMoreM acc a b, x < mldsaQ) := by
  refine ⟨by simp [mldsaMulAddToMoreM], ?_, ?_⟩
  · intro i hi
    unfold mldsaMulAddToMoreM
    exact mldsaGetDMapRange 256
      (fun i => (acc.getD i 0 + a.getD i 0 * b.getD i 0) % mldsaQ) i hi
  · intro x hx
    unfold mldsaMulAddToMoreM at hx
    rw [List.mem_map] at hx
    rcases hx with ⟨i, _, rfl⟩
    exact Nat.mod_lt _ (by decide : 0 < mldsaQ)

/-- One coefficient of `mldsa_ntt_mul_subfrom` (`mldsa.x:254`–`262`):
`term = (a*b) % q; d = acc - term; d + q if d < 0 else d`.  On `Nat` this
is `if acc < term then acc + q - term else acc - term`. -/
def mldsaMulSubFromStepMoreM (acc a b : Nat) : Nat :=
  if acc < (a * b) % mldsaQ then
    acc + mldsaQ - (a * b) % mldsaQ
  else acc - (a * b) % mldsaQ

def mldsaMulSubFromMoreM (acc a b : List Nat) : List Nat :=
  (List.range 256).map (fun i =>
    mldsaMulSubFromStepMoreM (acc.getD i 0) (a.getD i 0) (b.getD i 0))

theorem mldsaMulSubFrom_spec (acc a b : List Nat)
    (hacc : ∀ i < 256, acc.getD i 0 < mldsaQ) :
    (mldsaMulSubFromMoreM acc a b).length = 256 ∧
    (∀ i < 256, (mldsaMulSubFromMoreM acc a b).getD i 0 =
      mldsaMulSubFromStepMoreM (acc.getD i 0) (a.getD i 0) (b.getD i 0)) ∧
    (∀ i < 256, (mldsaMulSubFromMoreM acc a b).getD i 0 < mldsaQ) := by
  refine ⟨by simp [mldsaMulSubFromMoreM], ?_, ?_⟩
  · intro i hi
    unfold mldsaMulSubFromMoreM
    exact mldsaGetDMapRange 256
      (fun i => mldsaMulSubFromStepMoreM (acc.getD i 0)
        (a.getD i 0) (b.getD i 0)) i hi
  · intro i hi
    have hget : (mldsaMulSubFromMoreM acc a b).getD i 0 =
        mldsaMulSubFromStepMoreM (acc.getD i 0)
          (a.getD i 0) (b.getD i 0) := by
      unfold mldsaMulSubFromMoreM
      exact mldsaGetDMapRange 256
        (fun i => mldsaMulSubFromStepMoreM (acc.getD i 0)
          (a.getD i 0) (b.getD i 0)) i hi
    rw [hget]
    unfold mldsaMulSubFromStepMoreM
    have hterm : (a.getD i 0 * b.getD i 0) % mldsaQ < mldsaQ :=
      Nat.mod_lt _ (by decide : 0 < mldsaQ)
    have hai : acc.getD i 0 < mldsaQ := hacc i hi
    by_cases hlt : acc.getD i 0 < (a.getD i 0 * b.getD i 0) % mldsaQ
    · rw [ite_eq_left hlt]
      omega
    · rw [ite_eq_right hlt]
      omega

/-! ### 2.2 NTT layer indices and zeta-table bounds -/

def mldsaNttLayersMoreM : List Nat := [128, 64, 32, 16, 8, 4, 2, 1]
def mldsaNttBlockCountsMoreM : List Nat := [1, 2, 4, 8, 16, 32, 64, 128]

/-- Butterfly index safety in either loop (`mldsa.x:197`–`202`,
`218`–`223`): with `L` a layer length from the schedule, `start` a
multiple of `2*L` below 256, and `j < L`, both operands are in `0..255`. -/
theorem mldsaNttButterflyIndex_bounds (L start j k : Nat)
    (hL : L ∈ mldsaNttLayersMoreM)
    (hk : start = (2 * L) * k)
    (hstart : start < 256)
    (hj : j < L) :
    start + j < 256 ∧ start + j + L < 256 := by
  simp [mldsaNttLayersMoreM] at hL
  rcases hL with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> omega

/-- Forward NTT zeta index at block `b` of layer `L`: `m` starts at
`128 / L` for each layer and increments per block (`mldsa.x:190`–`195`). -/
def mldsaNttZetaIndexMoreM (L b : Nat) : Nat := 128 / L + b

/-- Inverse NTT zeta index at block `b` of layer `L`: `m` starts at
`2 * (128 / L) - 1` and decrements per block (`mldsa.x:211`–`216`). -/
def mldsaInvNttZetaIndexMoreM (L b : Nat) : Nat :=
  2 * (128 / L) - 1 - b

theorem mldsaNttZetaIndex_bounds (L b : Nat)
    (hL : L ∈ mldsaNttLayersMoreM)
    (hb : b < 256 / (2 * L)) :
    1 ≤ mldsaNttZetaIndexMoreM L b ∧
      mldsaNttZetaIndexMoreM L b < 256 := by
  unfold mldsaNttZetaIndexMoreM
  simp [mldsaNttLayersMoreM] at hL
  rcases hL with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp at hb ⊢ <;> omega

theorem mldsaInvNttZetaIndex_bounds (L b : Nat)
    (hL : L ∈ mldsaNttLayersMoreM)
    (hb : b < 256 / (2 * L)) :
    1 ≤ mldsaInvNttZetaIndexMoreM L b ∧
      mldsaInvNttZetaIndexMoreM L b < 256 := by
  unfold mldsaInvNttZetaIndexMoreM
  simp [mldsaNttLayersMoreM] at hL
  rcases hL with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp at hb ⊢ <;> omega

theorem mldsaNttZetaOffsets_spec :
    mldsaNttLayersMoreM.length = 8 ∧
    mldsaNttBlockCountsMoreM.length = 8 ∧
    mldsaNttBlockCountsMoreM.sum = 255 ∧
    mldsaNttZetaIndexMoreM 128 0 = 1 ∧
    mldsaNttZetaIndexMoreM 1 0 = 128 ∧
    mldsaNttZetaIndexMoreM 1 127 = 255 ∧
    mldsaInvNttZetaIndexMoreM 128 0 = 1 ∧
    mldsaInvNttZetaIndexMoreM 1 0 = 255 ∧
    mldsaInvNttZetaIndexMoreM 1 127 = 128 := by decide

/-! ### 2.3 `append_w1` packing layout -/

/-- One byte of the 6-bit packing branch of `mldsa_append_w1`
(`mldsa.x:405`–`421`): group `g` (4 values) maps to byte position `p` in
`0..2`.  This is the direct base-2 layout of the source low-bit-first
accumulator. -/
def mldsaPack6ByteMoreM (vals : List Nat) (g p : Nat) : Nat :=
  let v0 := vals.getD (4 * g) 0 % 64
  let v1 := vals.getD (4 * g + 1) 0 % 64
  let v2 := vals.getD (4 * g + 2) 0 % 64
  let v3 := vals.getD (4 * g + 3) 0 % 64
  if p = 0 then v0 + (v1 % 4) * 64
  else if p = 1 then v1 / 4 + (v2 % 16) * 16
  else v2 / 16 + v3 * 4

/-- `mldsa_append_w1` (`mldsa.x:404`–`438`): `gamma2_div = 88` packs 256
values at 6 bits each (192 bytes); the other branch packs at 4 bits each
(128 bytes). -/
def mldsaPackW1MoreM (vals : List Nat) (gamma2Div : Nat) : List Nat :=
  if gamma2Div = 88 then
    (List.range 192).map (fun j =>
      mldsaPack6ByteMoreM vals (j / 3) (j % 3))
  else
    (List.range 128).map (fun j =>
      let v0 := vals.getD (2 * j) 0 % 16
      let v1 := vals.getD (2 * j + 1) 0 % 16
      v0 + v1 * 16)

theorem mldsaPackW1_length_bytes (vals : List Nat) (gamma2Div : Nat) :
    (gamma2Div = 88 → (mldsaPackW1MoreM vals gamma2Div).length = 192) ∧
    (gamma2Div ≠ 88 → (mldsaPackW1MoreM vals gamma2Div).length = 128) ∧
    (∀ x ∈ mldsaPackW1MoreM vals gamma2Div, x < 256) := by
  have hb6 : ∀ g p, mldsaPack6ByteMoreM vals g p < 256 := by
    intro g p
    unfold mldsaPack6ByteMoreM
    have hv0 : vals.getD (4 * g) 0 % 64 < 64 :=
      Nat.mod_lt _ (by decide : 0 < 64)
    have hv1 : vals.getD (4 * g + 1) 0 % 64 < 64 :=
      Nat.mod_lt _ (by decide : 0 < 64)
    have hv2 : vals.getD (4 * g + 2) 0 % 64 < 64 :=
      Nat.mod_lt _ (by decide : 0 < 64)
    have hv3 : vals.getD (4 * g + 3) 0 % 64 < 64 :=
      Nat.mod_lt _ (by decide : 0 < 64)
    by_cases hp0 : p = 0
    · rw [ite_eq_left hp0]
      have hmod : vals.getD (4 * g + 1) 0 % 64 % 4 < 4 :=
        Nat.mod_lt _ (by decide : 0 < 4)
      omega
    · rw [ite_eq_right hp0]
      by_cases hp1 : p = 1
      · rw [ite_eq_left hp1]
        have hdiv : vals.getD (4 * g + 1) 0 % 64 / 4 < 16 := by
          rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 4)]
          omega
        have hmod : vals.getD (4 * g + 2) 0 % 64 % 16 < 16 :=
          Nat.mod_lt _ (by decide : 0 < 16)
        omega
      · rw [ite_eq_right hp1]
        have hdiv : vals.getD (4 * g + 2) 0 % 64 / 16 < 4 := by
          rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 16)]
          omega
        omega
  have hb4 : ∀ j : Nat,
      let v0 := vals.getD (2 * j) 0 % 16
      let v1 := vals.getD (2 * j + 1) 0 % 16
      v0 + v1 * 16 < 256 := by
    intro j
    dsimp only
    have hv0 : vals.getD (2 * j) 0 % 16 < 16 :=
      Nat.mod_lt _ (by decide : 0 < 16)
    have hv1 : vals.getD (2 * j + 1) 0 % 16 < 16 :=
      Nat.mod_lt _ (by decide : 0 < 16)
    omega
  constructor
  · intro h88
    unfold mldsaPackW1MoreM
    rw [ite_eq_left h88]
    simp [List.length_map, List.length_range]
  constructor
  · intro hne
    unfold mldsaPackW1MoreM
    rw [ite_eq_right hne]
    simp [List.length_map, List.length_range]
  · intro x hx
    unfold mldsaPackW1MoreM at hx
    by_cases h88 : gamma2Div = 88
    · rw [ite_eq_left h88] at hx
      rw [List.mem_map] at hx
      rcases hx with ⟨j, _, rfl⟩
      exact hb6 (j / 3) (j % 3)
    · rw [ite_eq_right h88] at hx
      rw [List.mem_map] at hx
      rcases hx with ⟨j, _, rfl⟩
      exact hb4 j

theorem mldsaPackW1_head_samples :
    (mldsaPackW1MoreM [1, 2, 3, 4] 88).getD 0 0 = 129 ∧
    (mldsaPackW1MoreM [1, 2, 3, 4] 88).getD 1 0 = 48 ∧
    (mldsaPackW1MoreM [1, 2, 3, 4] 88).getD 2 0 = 16 ∧
    (mldsaPackW1MoreM [1, 2] 32).getD 0 0 = 33 := by
  have h0 : (mldsaPackW1MoreM [1, 2, 3, 4] 88).getD 0 0 =
      mldsaPack6ByteMoreM [1, 2, 3, 4] 0 0 := by
    unfold mldsaPackW1MoreM
    rw [ite_eq_left rfl]
    exact mldsaGetDMapRange 192
      (fun j => mldsaPack6ByteMoreM [1, 2, 3, 4] (j / 3) (j % 3)) 0 (by decide)
  have h1 : (mldsaPackW1MoreM [1, 2, 3, 4] 88).getD 1 0 =
      mldsaPack6ByteMoreM [1, 2, 3, 4] 0 1 := by
    unfold mldsaPackW1MoreM
    rw [ite_eq_left rfl]
    simp
  have h2 : (mldsaPackW1MoreM [1, 2, 3, 4] 88).getD 2 0 =
      mldsaPack6ByteMoreM [1, 2, 3, 4] 0 2 := by
    unfold mldsaPackW1MoreM
    rw [ite_eq_left rfl]
    exact mldsaGetDMapRange 192
      (fun j => mldsaPack6ByteMoreM [1, 2, 3, 4] (j / 3) (j % 3)) 2 (by decide)
  have h3 : (mldsaPackW1MoreM [1, 2] 32).getD 0 0 =
      let v0 := [1, 2].getD (2 * 0) 0 % 16
      let v1 := [1, 2].getD (2 * 0 + 1) 0 % 16
      v0 + v1 * 16 := by
    unfold mldsaPackW1MoreM
    rw [ite_eq_right (by decide : ¬ (32 : Nat) = 88)]
    exact mldsaGetDMapRange 128
      (fun j =>
        let v0 := [1, 2].getD (2 * j) 0 % 16
        let v1 := [1, 2].getD (2 * j + 1) 0 % 16
        v0 + v1 * 16) 0 (by decide)
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [h0]; decide
  · rw [h1]; decide
  · rw [h2]; decide
  · rw [h3]; decide

/-! ### 2.4 Sampler seed/nonce framing and sample-in-ball bits -/

/-- `mldsa_sample_ntt` seed framing (`mldsa.x:441`–`444`):
`rho || (s & 255) || (r & 255)`. -/
def mldsaSampleNttSeedMoreM (rho : List Nat) (s r : Nat) : List Nat :=
  rho ++ [s % 256, r % 256]

theorem mldsaSampleNttSeed_spec (rho : List Nat) (s r : Nat) :
    mldsaSampleNttSeedMoreM rho s r =
      rho ++ [s % 256, r % 256] ∧
    (mldsaSampleNttSeedMoreM rho s r).length = rho.length + 2 ∧
    (mldsaSampleNttSeedMoreM rho s r).drop rho.length =
      [s % 256, r % 256] := by
  refine ⟨rfl, ?_, ?_⟩
  · simp [mldsaSampleNttSeedMoreM]
  · simp [mldsaSampleNttSeedMoreM]

/-- Nonce framing shared by `mldsa_sample_bounded_poly`
(`mldsa.x:479`–`482`) and `mldsa_expand_mask` (`mldsa.x:545`–`548`):
`rho || (nonce & 255) || ((nonce >> 8) & 255)`, i.e. little-endian low
then high byte. -/
def mldsaNonceSeedMoreM (rho : List Nat) (nonce : Nat) : List Nat :=
  rho ++ [nonce % 256, (nonce / 256) % 256]

theorem mldsaSampleNonceSeed_spec (rho : List Nat) (nonce : Nat) :
    mldsaNonceSeedMoreM rho nonce =
      rho ++ [nonce % 256, (nonce / 256) % 256] ∧
    (mldsaNonceSeedMoreM rho nonce).length = rho.length + 2 ∧
    (mldsaNonceSeedMoreM rho nonce).drop rho.length =
      [nonce % 256, (nonce / 256) % 256] ∧
    (nonce < 65536 →
      nonce = (nonce % 256) + ((nonce / 256) % 256) * 256) := by
  refine ⟨rfl, ?_, ?_, ?_⟩
  · simp [mldsaNonceSeedMoreM]
  · simp [mldsaNonceSeedMoreM]
  · intro hsmall
    have hdivlt : nonce / 256 < 256 := by
      rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 256)]
      omega
    have hmod : (nonce / 256) % 256 = nonce / 256 :=
      Nat.mod_eq_of_lt hdivlt
    rw [hmod]
    have hdm := Nat.div_add_mod nonce 256
    omega

/-- Sample-in-ball bit address (`mldsa.x:568`–`570`): the sign bit index
is `bit_idx = i + tau - 256` for `i` in `[256 - tau, 256)`. -/
def mldsaBallBitIndexMoreM (i tau : Nat) : Nat := i + tau - 256

def mldsaBallBitByteIndexMoreM (i tau : Nat) : Nat :=
  (i + tau - 256) / 8

/-- Bit extraction from `stream[bit_idx / 8] >> (bit_idx % 8) & 1`
(`mldsa.x:569`–`570`) with byte masking and division/modulo arithmetic. -/
def mldsaBallBitMoreM (stream : List Nat) (i tau : Nat) : Nat :=
  let bitIdx := mldsaBallBitIndexMoreM i tau
  let byteVal := stream.getD (bitIdx / 8) 0 % 256
  (byteVal / 2 ^ (bitIdx % 8)) % 2

def mldsaBallSignMoreM (bit : Nat) : Nat :=
  if bit = 0 then 1 else mldsaQ - 1

theorem mldsaBallBitAddress_spec (i tau : Nat)
    (htau : tau ≤ 64) (hi1 : 256 - tau ≤ i) (hi2 : i < 256) :
    mldsaBallBitIndexMoreM i tau < tau ∧
    mldsaBallBitByteIndexMoreM i tau < 8 := by
  unfold mldsaBallBitIndexMoreM mldsaBallBitByteIndexMoreM
  have hlt : i + tau - 256 < tau := by omega
  have hbyte : (i + tau - 256) / 8 < 8 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 8)]
    omega
  exact ⟨hlt, hbyte⟩

theorem mldsaBallBitSign_spec (stream : List Nat) (i tau : Nat) :
    mldsaBallBitMoreM stream i tau < 2 ∧
    (mldsaBallSignMoreM (mldsaBallBitMoreM stream i tau) = 1 ∨
      mldsaBallSignMoreM (mldsaBallBitMoreM stream i tau) = mldsaQ - 1) := by
  constructor
  · unfold mldsaBallBitMoreM
    exact Nat.mod_lt _ (by decide : 0 < 2)
  · by_cases hb : mldsaBallBitMoreM stream i tau = 0
    · left
      unfold mldsaBallSignMoreM
      rw [ite_eq_left hb]
    · right
      unfold mldsaBallSignMoreM
      rw [ite_eq_right hb]

/-! ### 2.5 Bit-unpack byte addressing (`mldsa_bit_unpack_values`) -/

/-- Byte address read for coefficient `idx` at bit `bit` within the
unpacked field (`mldsa.x:340`–`364`): `offset + (idx * bits + bit) / 8`. -/
def mldsaBitUnpackByteIndexMoreM (offset bits idx bit : Nat) : Nat :=
  offset + (idx * bits + bit) / 8

theorem mldsaBitUnpackByteIndex_bounds (offset bits idx bit : Nat)
    (hbits : bits = 10 ∨ bits = 18 ∨ bits = 20)
    (hidx : idx < 256) (hbit : bit < bits) :
    offset ≤ mldsaBitUnpackByteIndexMoreM offset bits idx bit ∧
    mldsaBitUnpackByteIndexMoreM offset bits idx bit <
      offset + 256 * bits / 8 := by
  unfold mldsaBitUnpackByteIndexMoreM
  have hdiv : (idx * bits + bit) / 8 < 256 * bits / 8 := by
    rcases hbits with rfl | rfl | rfl <;>
      rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 8)] <;> omega
  rcases hbits with rfl | rfl | rfl <;> omega

/-! ### 2.6 Error gates and framing for message hash, keys, sign, verify -/

/-- `mldsa_compute_message_hash` checks (`mldsa.x:756`–`772`), including
context-length priority over the `tr` length check; `ok 64` models the
64-byte SHAKE-256 output. -/
def mldsaComputeMessageHashGateMoreM (trLen ctxLen : Nat) :
    ResM Nat :=
  if ctxLen > 255 then .error "mldsa: context too long"
  else if trLen ≠ 64 then .error "mldsa: invalid public key hash"
  else .ok 64

theorem mldsaComputeMessageHashGate_spec (trLen ctxLen : Nat) :
    (255 < ctxLen →
      mldsaComputeMessageHashGateMoreM trLen ctxLen =
        .error "mldsa: context too long") ∧
    (ctxLen ≤ 255 → trLen ≠ 64 →
      mldsaComputeMessageHashGateMoreM trLen ctxLen =
        .error "mldsa: invalid public key hash") ∧
    (ctxLen ≤ 255 → trLen = 64 →
      mldsaComputeMessageHashGateMoreM trLen ctxLen = .ok 64) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; unfold mldsaComputeMessageHashGateMoreM; rw [ite_eq_left h]
  · intro h1 h2
    have hnot1 : ¬ ctxLen > 255 := by omega
    unfold mldsaComputeMessageHashGateMoreM
    rw [ite_eq_right hnot1, ite_eq_left h2]
  · intro h1 h2
    have hnot1 : ¬ ctxLen > 255 := by omega
    have hnot2 : ¬ trLen ≠ 64 := by intro h; exact h h2
    unfold mldsaComputeMessageHashGateMoreM
    rw [ite_eq_right hnot1, ite_eq_right hnot2]

/-- `mldsa_keygen_internal` checks (`mldsa.x:774`–`780`): parameter kind
is checked before seed length; `ok 32` is the accepted seed length. -/
def mldsaKeygenGateMoreM (paramKind seedLen : Nat) : ResM Nat :=
  if paramKind = 0 then .error "mldsa: invalid parameters"
  else if seedLen ≠ 32 then .error "mldsa: invalid seed length"
  else .ok 32

theorem mldsaKeygenGate_spec (paramKind seedLen : Nat) :
    (paramKind = 0 →
      mldsaKeygenGateMoreM paramKind seedLen =
        .error "mldsa: invalid parameters") ∧
    (paramKind ≠ 0 → seedLen ≠ 32 →
      mldsaKeygenGateMoreM paramKind seedLen =
        .error "mldsa: invalid seed length") ∧
    (paramKind ≠ 0 → seedLen = 32 →
      mldsaKeygenGateMoreM paramKind seedLen = .ok 32) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; subst h; unfold mldsaKeygenGateMoreM; rw [ite_eq_left rfl]
  · intro h1 h2
    unfold mldsaKeygenGateMoreM
    rw [ite_eq_right h1, ite_eq_left h2]
  · intro h1 h2
    have hnot : ¬ seedLen ≠ 32 := by intro h; exact h h2
    unfold mldsaKeygenGateMoreM
    rw [ite_eq_right h1, ite_eq_right hnot]

/-- `mldsa_keygen_internal` `xi = seed || (k & 255) || (l & 255)`
(`mldsa.x:783`–`786`). -/
def mldsaKeygenXiMoreM (seed : List Nat) (k l : Nat) : List Nat :=
  seed ++ [k % 256, l % 256]

theorem mldsaKeygenXi_spec (seed : List Nat) (k l : Nat) :
    mldsaKeygenXiMoreM seed k l = seed ++ [k % 256, l % 256] ∧
    (mldsaKeygenXiMoreM seed k l).length = seed.length + 2 ∧
    (mldsaKeygenXiMoreM seed k l).take seed.length = seed ∧
    (mldsaKeygenXiMoreM seed k l).drop seed.length = [k % 256, l % 256] ∧
    (seed.length = 32 → (mldsaKeygenXiMoreM seed k l).length = 34) := by
  refine ⟨rfl, ?_, ?_, ?_, ?_⟩
  · simp [mldsaKeygenXiMoreM]
  · rw [show mldsaKeygenXiMoreM seed k l = seed ++ [k % 256, l % 256] from rfl]
    exact List.take_left
  · rw [show mldsaKeygenXiMoreM seed k l = seed ++ [k % 256, l % 256] from rfl]
    exact List.drop_left
  · intro hseed
    rw [show mldsaKeygenXiMoreM seed k l = seed ++ [k % 256, l % 256] from rfl]
    simp [hseed]

/-- Expanded 128-byte SHAKE output split at `mldsa.x:788`–`790`:
`rho = [0,32)`, `rho_prime = [32,96)`, `k_seed = [96,128)`. -/
def mldsaKeygenRhoMoreM (expanded : List Nat) : List Nat :=
  (expanded.drop 0).take 32
def mldsaKeygenRhoPrimeMoreM (expanded : List Nat) : List Nat :=
  (expanded.drop 32).take 64
def mldsaKeygenKSeedMoreM (expanded : List Nat) : List Nat :=
  (expanded.drop 96).take 32

theorem mldsaKeygenSplit_spec (expanded : List Nat)
    (hlen : expanded.length = 128) :
    (mldsaKeygenRhoMoreM expanded).length = 32 ∧
    (mldsaKeygenRhoPrimeMoreM expanded).length = 64 ∧
    (mldsaKeygenKSeedMoreM expanded).length = 32 ∧
    mldsaKeygenRhoMoreM expanded ++ mldsaKeygenRhoPrimeMoreM expanded ++
      mldsaKeygenKSeedMoreM expanded = expanded := by
  have hrho : mldsaKeygenRhoMoreM expanded = expanded.take 32 := by
    simp [mldsaKeygenRhoMoreM]
  have hprime : mldsaKeygenRhoPrimeMoreM expanded =
      (expanded.drop 32).take 64 := rfl
  have hseed : mldsaKeygenKSeedMoreM expanded =
      expanded.drop 96 := by
    unfold mldsaKeygenKSeedMoreM
    have hnil : (expanded.drop 96).drop 32 = [] := by
      rw [List.drop_drop]
      apply List.drop_eq_nil_of_le
      omega
    have h := List.take_append_drop 32 (expanded.drop 96)
    rw [hnil, List.append_nil] at h
    exact h
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [hrho, List.length_take, Nat.min_eq_left (by omega)]
  · rw [hprime, List.length_take, List.length_drop, Nat.min_eq_left (by omega)]
  · rw [hseed, List.length_drop]; omega
  · rw [hrho, hprime, hseed]
    have h1 : expanded.take 32 ++ expanded.drop 32 = expanded :=
      List.take_append_drop 32 expanded
    have h2 : (expanded.drop 32).take 64 ++
        (expanded.drop 32).drop 64 = expanded.drop 32 :=
      List.take_append_drop 64 (expanded.drop 32)
    have hdrop64 : (expanded.drop 32).drop 64 = expanded.drop 96 := by
      rw [List.drop_drop]
    calc
      (expanded.take 32 ++ (expanded.drop 32).take 64) ++ expanded.drop 96
          = (expanded.take 32 ++ (expanded.drop 32).take 64) ++
              (expanded.drop 32).drop 64 := by rw [hdrop64]
      _ = expanded.take 32 ++
              ((expanded.drop 32).take 64 ++
                (expanded.drop 32).drop 64) := by
            rw [List.append_assoc]
      _ = expanded.take 32 ++ expanded.drop 32 := by rw [h2]
      _ = expanded := h1

/-- Signing nonce input at `mldsa.x:929`–`933`:
`nonce_input = k_seed || rnd || mu`. -/
def mldsaSignNonceInputMoreM (kSeed rnd mu : List Nat) : List Nat :=
  kSeed ++ rnd ++ mu

theorem mldsaSignNonceInput_spec (kSeed rnd mu : List Nat) :
    (mldsaSignNonceInputMoreM kSeed rnd mu).length =
      kSeed.length + rnd.length + mu.length ∧
    (mldsaSignNonceInputMoreM kSeed rnd mu).take kSeed.length = kSeed ∧
    ((mldsaSignNonceInputMoreM kSeed rnd mu).drop kSeed.length).take
      rnd.length = rnd ∧
    (kSeed.length = 32 → rnd.length = 32 → mu.length = 64 →
      (mldsaSignNonceInputMoreM kSeed rnd mu).length = 128) := by
  have heq : mldsaSignNonceInputMoreM kSeed rnd mu =
      kSeed ++ (rnd ++ mu) := by
    simp [mldsaSignNonceInputMoreM, List.append_assoc]
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [heq]; simp; omega
  · rw [heq]; exact List.take_left
  · rw [heq, List.drop_left]
    exact List.take_left
  · intro h1 h2 h3
    rw [heq]; simp [h1, h2, h3]

/-- `mldsa_sign_internal` preconditions (`mldsa.x:911`–`919`). -/
def mldsaSignGateMoreM (paramKind muLen rndLen : Nat) : ResM Nat :=
  if paramKind = 0 then .error "mldsa: invalid parameters"
  else if muLen ≠ 64 then .error "mldsa: invalid message hash length"
  else if rndLen ≠ 32 then .error "mldsa: invalid random length"
  else .ok 32

theorem mldsaSignGate_spec (paramKind muLen rndLen : Nat) :
    (paramKind = 0 →
      mldsaSignGateMoreM paramKind muLen rndLen =
        .error "mldsa: invalid parameters") ∧
    (paramKind ≠ 0 → muLen ≠ 64 →
      mldsaSignGateMoreM paramKind muLen rndLen =
        .error "mldsa: invalid message hash length") ∧
    (paramKind ≠ 0 → muLen = 64 → rndLen ≠ 32 →
      mldsaSignGateMoreM paramKind muLen rndLen =
        .error "mldsa: invalid random length") ∧
    (paramKind ≠ 0 → muLen = 64 → rndLen = 32 →
      mldsaSignGateMoreM paramKind muLen rndLen = .ok 32) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; subst h; unfold mldsaSignGateMoreM; rw [ite_eq_left rfl]
  · intro h1 h2
    unfold mldsaSignGateMoreM
    rw [ite_eq_right h1, ite_eq_left h2]
  · intro h1 h2 h3
    unfold mldsaSignGateMoreM
    rw [ite_eq_right h1, ite_eq_right (by intro h; exact h h2), ite_eq_left h3]
  · intro h1 h2 h3
    have hn2 : ¬ muLen ≠ 64 := by intro h; exact h h2
    have hn3 : ¬ rndLen ≠ 32 := by intro h; exact h h3
    unfold mldsaSignGateMoreM
    rw [ite_eq_right h1, ite_eq_right hn2, ite_eq_right hn3]

/-- `mldsa_verify_internal` preconditions (`mldsa.x:1115`–`1127`). -/
def mldsaVerifyGateMoreM (paramKind muLen pkLen pkSize sigLen sigSize : Nat) :
    ResM Nat :=
  if paramKind = 0 then .error "mldsa: invalid parameters"
  else if muLen ≠ 64 then .error "mldsa: invalid message hash length"
  else if pkLen ≠ pkSize then .error "mldsa: invalid public key length"
  else if sigLen ≠ sigSize then .error "mldsa: invalid signature length"
  else .ok 0

theorem mldsaVerifyGate_spec
    (paramKind muLen pkLen pkSize sigLen sigSize : Nat) :
    (paramKind = 0 →
      mldsaVerifyGateMoreM paramKind muLen pkLen pkSize sigLen sigSize =
        .error "mldsa: invalid parameters") ∧
    (paramKind ≠ 0 → muLen ≠ 64 →
      mldsaVerifyGateMoreM paramKind muLen pkLen pkSize sigLen sigSize =
        .error "mldsa: invalid message hash length") ∧
    (paramKind ≠ 0 → muLen = 64 → pkLen ≠ pkSize →
      mldsaVerifyGateMoreM paramKind muLen pkLen pkSize sigLen sigSize =
        .error "mldsa: invalid public key length") ∧
    (paramKind ≠ 0 → muLen = 64 → pkLen = pkSize → sigLen ≠ sigSize →
      mldsaVerifyGateMoreM paramKind muLen pkLen pkSize sigLen sigSize =
        .error "mldsa: invalid signature length") ∧
    (paramKind ≠ 0 → muLen = 64 → pkLen = pkSize → sigLen = sigSize →
      mldsaVerifyGateMoreM paramKind muLen pkLen pkSize sigLen sigSize = .ok 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h; subst h; unfold mldsaVerifyGateMoreM; rw [ite_eq_left rfl]
  · intro h1 h2
    unfold mldsaVerifyGateMoreM
    rw [ite_eq_right h1, ite_eq_left h2]
  · intro h1 h2 h3
    unfold mldsaVerifyGateMoreM
    rw [ite_eq_right h1, ite_eq_right (by intro h; exact h h2), ite_eq_left h3]
  · intro h1 h2 h3 h4
    unfold mldsaVerifyGateMoreM
    rw [ite_eq_right h1, ite_eq_right (by intro h; exact h h2),
        ite_eq_right (by intro h; exact h h3), ite_eq_left h4]
  · intro h1 h2 h3 h4
    have hn2 : ¬ muLen ≠ 64 := by intro h; exact h h2
    have hn3 : ¬ pkLen ≠ pkSize := by intro h; exact h h3
    have hn4 : ¬ sigLen ≠ sigSize := by intro h; exact h h4
    unfold mldsaVerifyGateMoreM
    rw [ite_eq_right h1, ite_eq_right hn2, ite_eq_right hn3, ite_eq_right hn4]

/-- `mldsa_new_public_key` length gates (`mldsa.x:862`–`872`). -/
def mldsaNewPublicKeyGateMoreM (paramKind encLen pkSize : Nat) :
    ResM Nat :=
  if paramKind = 0 then .error "mldsa: invalid parameters"
  else if encLen ≠ pkSize then .error "mldsa: invalid public key length"
  else .ok encLen

theorem mldsaNewPublicKeyGate_spec (paramKind encLen pkSize : Nat) :
    (paramKind = 0 →
      mldsaNewPublicKeyGateMoreM paramKind encLen pkSize =
        .error "mldsa: invalid parameters") ∧
    (paramKind ≠ 0 → encLen ≠ pkSize →
      mldsaNewPublicKeyGateMoreM paramKind encLen pkSize =
        .error "mldsa: invalid public key length") ∧
    (paramKind ≠ 0 → encLen = pkSize →
      mldsaNewPublicKeyGateMoreM paramKind encLen pkSize = .ok encLen) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; subst h; unfold mldsaNewPublicKeyGateMoreM; rw [ite_eq_left rfl]
  · intro h1 h2
    unfold mldsaNewPublicKeyGateMoreM
    rw [ite_eq_right h1, ite_eq_left h2]
  · intro h1 h2
    have hn : ¬ encLen ≠ pkSize := by intro h; exact h h2
    unfold mldsaNewPublicKeyGateMoreM
    rw [ite_eq_right h1, ite_eq_right hn]

/-- Signature length gates in `mldsa_hint_decode` (`mldsa.x:582`–`583`)
and `mldsa_sig_decode` (`mldsa.x:669`–`670`). -/
def mldsaHintLengthGateMoreM (offset omega k dataLen : Nat) :
    ResM Nat :=
  if offset + omega + k ≠ dataLen then
    .error "mldsa: invalid signature length"
  else .ok k

def mldsaSigLengthGateMoreM (sigLen sigSize : Nat) : ResM Nat :=
  if sigLen ≠ sigSize then .error "mldsa: invalid signature length"
  else .ok sigLen

theorem mldsaSignatureLengthGates_spec
    (offset omega k dataLen sigLen sigSize : Nat) :
    (offset + omega + k ≠ dataLen →
      mldsaHintLengthGateMoreM offset omega k dataLen =
        .error "mldsa: invalid signature length") ∧
    (offset + omega + k = dataLen →
      mldsaHintLengthGateMoreM offset omega k dataLen = .ok k) ∧
    (sigLen ≠ sigSize →
      mldsaSigLengthGateMoreM sigLen sigSize =
        .error "mldsa: invalid signature length") ∧
    (sigLen = sigSize →
      mldsaSigLengthGateMoreM sigLen sigSize = .ok sigLen) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; unfold mldsaHintLengthGateMoreM; rw [ite_eq_left h]
  · intro h
    have hn : ¬ offset + omega + k ≠ dataLen := by intro hh; exact hh h
    unfold mldsaHintLengthGateMoreM
    rw [ite_eq_right hn]
  · intro h; unfold mldsaSigLengthGateMoreM; rw [ite_eq_left h]
  · intro h
    have hn : ¬ sigLen ≠ sigSize := by intro hh; exact hh h
    unfold mldsaSigLengthGateMoreM
    rw [ite_eq_right hn]

/-! ### 2.7 `expand_a` matrix shape -/

/-- Row-major model of `mldsa_expand_a` (`mldsa.x:518`–`530`), with the
sampler argument normalized as `sample r s` for `mldsa_sample_ntt(rho, s, r)`. -/
def mldsaExpandAFromMoreM (sample : Nat → Nat → List Nat) :
    Nat → Nat → Nat → List (List Nat)
  | _r, 0, _l => []
  | r, k + 1, l =>
      (List.range l).map (fun s => sample r s) ++
        mldsaExpandAFromMoreM sample (r + 1) k l

def mldsaExpandAMoreM (sample : Nat → Nat → List Nat) (k l : Nat) :
    List (List Nat) :=
  mldsaExpandAFromMoreM sample 0 k l

theorem mldsaExpandA_spec (sample : Nat → Nat → List Nat) (k l : Nat)
    (hlen : ∀ r s, (sample r s).length = 256)
    (hlt : ∀ r s x, x ∈ sample r s → x < mldsaQ) :
    (mldsaExpandAMoreM sample k l).length = k * l ∧
    (∀ p ∈ mldsaExpandAMoreM sample k l,
      p.length = 256 ∧ ∀ x ∈ p, x < mldsaQ) ∧
    (∀ r < k, ∀ s < l, sample r s ∈ mldsaExpandAMoreM sample k l) := by
  have hP : ∀ (r0 k0 l0 : Nat),
      (mldsaExpandAFromMoreM sample r0 k0 l0).length = k0 * l0 ∧
      (∀ p ∈ mldsaExpandAFromMoreM sample r0 k0 l0,
        p.length = 256 ∧ ∀ x ∈ p, x < mldsaQ) ∧
      (∀ r s, r0 ≤ r → r < r0 + k0 → s < l0 →
        sample r s ∈ mldsaExpandAFromMoreM sample r0 k0 l0) := by
    intro r0 k0 l0
    induction k0 generalizing r0 with
    | zero =>
        refine ⟨by simp [mldsaExpandAFromMoreM], ?_, ?_⟩
        · intro p hp
          simp [mldsaExpandAFromMoreM] at hp
        · intro r s hr1 hr2 hs
          omega
    | succ k0 ih =>
        have ih' := ih (r0 + 1)
        unfold mldsaExpandAFromMoreM
        refine ⟨?_, ?_, ?_⟩
        · rw [List.length_append, List.length_map, List.length_range,
              ih'.1]
          rw [Nat.right_distrib, Nat.one_mul]
          omega
        · intro p hp
          rw [List.mem_append] at hp
          rcases hp with hp | hp
          · rw [List.mem_map] at hp
            rcases hp with ⟨s, hs, rfl⟩
            have hslt : s < l0 := by simpa using hs
            exact ⟨hlen r0 s, fun x hx => hlt r0 s x hx⟩
          · exact ih'.2.1 p hp
        · intro r s hr1 hr2 hs
          rw [List.mem_append]
          by_cases hr : r = r0
          · left
            rw [List.mem_map]
            refine ⟨s, by simp [hs], ?_⟩
            subst hr
            rfl
          · right
            apply ih'.2.2 r s
            · omega
            · omega
            · exact hs
  have hres := hP 0 k l
  refine ⟨hres.1, hres.2.1, ?_⟩
  intro r hr s hs
  exact hres.2.2 r s (Nat.zero_le r) (by omega) hs

/-! ### 2.8 Key equality under byte-list equality semantics -/

structure MldsaParamsMore where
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

structure MldsaPubKeyMore where
  raw : List Nat
  params : MldsaParamsMore
  tr : List Nat
  deriving DecidableEq

structure MldsaPrivKeyMore where
  seed : List Nat
  params : MldsaParamsMore
  pub : MldsaPubKeyMore
  deriving DecidableEq

def mldsaParamsEqualMoreM (a b : MldsaParamsMore) : Bool :=
  decide (a = b)

/-- `crypto.constant_time_equal` is modelled as byte-list equality;
timing is ignored. -/
def mldsaCtEqualMoreM (a b : List Nat) : Bool :=
  decide (a = b)

def mldsaPubKeyEqualMoreM (a b : MldsaPubKeyMore) : Bool :=
  mldsaParamsEqualMoreM a.params b.params &&
    decide (a.raw.length = b.raw.length) &&
    mldsaCtEqualMoreM a.raw b.raw

def mldsaPrivKeyEqualMoreM (a b : MldsaPrivKeyMore) : Bool :=
  mldsaParamsEqualMoreM a.params b.params &&
    decide (a.seed.length = b.seed.length) &&
    mldsaCtEqualMoreM a.seed b.seed &&
    mldsaPubKeyEqualMoreM a.pub b.pub

theorem mldsaKeyEqual_spec (a b : MldsaPubKeyMore) (c d : MldsaPrivKeyMore) :
    (mldsaPubKeyEqualMoreM a b = true ↔
      a.params = b.params ∧ a.raw = b.raw) ∧
    (mldsaPrivKeyEqualMoreM c d = true ↔
      c.params = d.params ∧ c.seed = d.seed ∧
      c.pub.params = d.pub.params ∧ c.pub.raw = d.pub.raw) := by
  constructor
  · unfold mldsaPubKeyEqualMoreM mldsaParamsEqualMoreM mldsaCtEqualMoreM
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    constructor
    · intro h
      rcases h with ⟨⟨hp, _hlen⟩, hraw⟩
      exact ⟨hp, hraw⟩
    · intro h
      rcases h with ⟨hp, hraw⟩
      exact ⟨⟨hp, by rw [hraw]⟩, hraw⟩
  · unfold mldsaPrivKeyEqualMoreM mldsaPubKeyEqualMoreM
      mldsaParamsEqualMoreM mldsaCtEqualMoreM
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    constructor
    · intro h
      rcases h with ⟨⟨⟨hp, _hlen⟩, hseed⟩, hpub⟩
      rcases hpub with ⟨⟨hpp, _hplen⟩, hraw⟩
      exact ⟨hp, hseed, hpp, hraw⟩
    · intro h
      rcases h with ⟨hp, hseed, hpp, hraw⟩
      refine ⟨⟨⟨hp, by rw [hseed]⟩, hseed⟩, ?_⟩
      exact ⟨⟨hpp, by rw [hraw]⟩, hraw⟩

end XDesign.Stdlib.CryptoMore
