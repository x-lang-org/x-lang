import Init

set_option maxRecDepth 200000
set_option maxHeartbeats 1000000

namespace XDesign.Stdlib.Crypto3

/-!
# X stdlib crypto, third round: ECDH, encoding marshaler interfaces, Go crypto wrappers

Self-contained Lean 4 core-only models and machine-checked contracts for:

* `stdlib/ext/crypto/ecdh.x` (curve constants, range validation, point/key
  parsing and serialization gates, key generation candidate masking, all-zero
  check, key equality, ECDH operation dispatch and rejection conditions)
* `stdlib/core/encoding/encx.x` (binary/text/JSON/XML marshaler capability
  records, callback wrappers/constructors, dummy marshalers)
* `stdlib/ext/crypto/gocryptox.x` (Go crypto.Hash constants, size/name/
  availability tables, hash dispatch, streaming state, RegisterHash gates,
  signer/decrypter/encapsulator callback wrappers and SignMessage dispatch)

Cryptographic primitives supplied by imported modules (`elliptic`,
`x25519`, `crypto` hash implementations) are abstracted behind explicit
primitive structures; the models capture the local control flow, constants,
length/serialization formats, range validation and rejection gates.  See
`formal/ProofLedgerCrypto3.md` for the function correspondence table and the
list of unmodeled gaps.
-/

/-! ## 0. Common helpers -/

inductive Res (α : Type) : Type where
  | ok (value : α)
  | err (message : String)
deriving Repr, DecidableEq

def Res.isErrB {α : Type} : Res α → Bool
  | .err _ => true
  | .ok _ => false

theorem Res.isErrB_ok {α : Type} (a : α) : (Res.ok a : Res α).isErrB = false := rfl

theorem Res.isErrB_err {α : Type} (m : String) : (Res.err m : Res α).isErrB = true := rfl

theorem bool_eq_false_iff {b : Bool} {P : Prop} (h : b = true ↔ P) :
    b = false ↔ ¬ P := by
  cases b with
  | false =>
    have hnp : ¬ P := fun hp => by
      have hft : (false : Bool) = true := h.mpr hp
      simp at hft
    exact ⟨fun _ => hnp, fun _ => rfl⟩
  | true =>
    constructor
    · intro hf
      simp at hf
    · intro hn
      exact absurd (h.mp rfl) hn

def BytesOk (bs : List Nat) : Prop := ∀ b ∈ bs, b < 256

theorem BytesOk_nil : BytesOk [] := by
  intro b hb
  simp at hb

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

theorem BytesOk_take {bs : List Nat} (h : BytesOk bs) (n : Nat) : BytesOk (bs.take n) := by
  intro x hx
  exact h x (List.mem_of_mem_take hx)

theorem BytesOk_drop {bs : List Nat} (h : BytesOk bs) (n : Nat) : BytesOk (bs.drop n) := by
  intro x hx
  exact h x (List.mem_of_mem_drop hx)

theorem BytesOk_replicate (n a : Nat) (ha : a < 256) : BytesOk (List.replicate n a) := by
  intro x hx
  rw [List.mem_replicate] at hx
  rcases hx with ⟨_, rfl⟩
  exact ha

theorem BytesOk_cons_iff {b : Nat} {bs : List Nat} :
    BytesOk (b :: bs) ↔ b < 256 ∧ BytesOk bs := by
  constructor
  · intro h
    exact ⟨h b (by simp), fun x hx => h x (by simp [hx])⟩
  · intro h
    exact BytesOk_cons h.1 h.2

theorem and255_eq_mod (a : Nat) : a &&& 255 = a % 256 := by
  have h : (255 : Nat) = 2 ^ 8 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod]

theorem and255_eq_self_of_lt {a : Nat} (ha : a < 256) : a &&& 255 = a := by
  rw [and255_eq_mod]
  exact Nat.mod_eq_of_lt ha

theorem and255_lt (a : Nat) : a &&& 255 < 256 := by
  rw [and255_eq_mod]
  exact Nat.mod_lt _ (by decide)

def bytesEqual : List Nat → List Nat → Bool
  | [], [] => true
  | a :: as, b :: bs => decide (a = b) && bytesEqual as bs
  | _, _ => false

theorem bytesEqual_eq_true_iff : ∀ (a b : List Nat), bytesEqual a b = true ↔ a = b := by
  intro a
  induction a with
  | nil =>
    intro b
    cases b with
    | nil => simp [bytesEqual]
    | cons y ys => simp [bytesEqual]
  | cons x xs ih =>
    intro b
    cases b with
    | nil => simp [bytesEqual]
    | cons y ys =>
      simp [bytesEqual, ih]

theorem bytesEqual_refl (a : List Nat) : bytesEqual a a = true :=
  (bytesEqual_eq_true_iff a a).mpr rfl

theorem bytesEqual_symm {a b : List Nat} : bytesEqual a b = bytesEqual b a := by
  by_cases h : a = b
  · subst h
    rfl
  · have h' : b ≠ a := fun hb => h hb.symm
    have h1 : bytesEqual a b ≠ true := fun ht => h ((bytesEqual_eq_true_iff a b).mp ht)
    have h2 : bytesEqual b a ≠ true := fun ht => h' ((bytesEqual_eq_true_iff b a).mp ht)
    cases hb : bytesEqual a b <;> cases hb' : bytesEqual b a <;> simp_all

theorem bytesEqual_false_iff {a b : List Nat} :
    bytesEqual a b = false ↔ a ≠ b := by
  constructor
  · intro h heq
    subst heq
    rw [bytesEqual_refl] at h
    simp at h
  · intro hne
    cases h : bytesEqual a b
    · rfl
    · exact absurd ((bytesEqual_eq_true_iff a b).mp h) hne

/-! ## 1. ECDH (`stdlib/ext/crypto/ecdh.x`) -/

structure EcdhCurveM where
  id : Int
deriving Repr, DecidableEq

structure CurveParamsM where
  name : String
  p : Nat
  n : Nat
  b : Nat
  bits : Nat
deriving Repr, DecidableEq

structure EcdhPublicKeyM where
  curve : EcdhCurveM
  raw : List Nat
deriving Repr, DecidableEq

structure EcdhPrivateKeyM where
  curve : EcdhCurveM
  scalar : List Nat
  pub : EcdhPublicKeyM
deriving Repr, DecidableEq

def ecdhX25519M : EcdhCurveM := { id := 0 }
def ecdhP256M : EcdhCurveM := { id := 1 }
def ecdhP384M : EcdhCurveM := { id := 2 }
def ecdhP521M : EcdhCurveM := { id := 3 }

def ecdhP256ParamsM : CurveParamsM :=
  { name := "P-256"
    p := 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff
    n := 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551
    b := 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b
    bits := 256 }

def ecdhP384ParamsM : CurveParamsM :=
  { name := "P-384"
    p := 0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff
    n := 0xffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973
    b := 0xb3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef
    bits := 384 }

def ecdhP521ParamsM : CurveParamsM :=
  { name := "P-521"
    p := 0x01ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff
    n := 0x01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409
    b := 0x0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef451fd46b503f00
    bits := 521 }

def ecdhNistParamsM (curve : EcdhCurveM) : CurveParamsM :=
  if curve.id = 2 then ecdhP384ParamsM
  else if curve.id = 3 then ecdhP521ParamsM
  else ecdhP256ParamsM

def ecdhNistFieldBytesM (curve : EcdhCurveM) : Nat :=
  if curve.id = 2 then 48
  else if curve.id = 3 then 66
  else 32

theorem ecdhP256Params_name : ecdhP256ParamsM.name = "P-256" := rfl
theorem ecdhP256Params_bits : ecdhP256ParamsM.bits = 256 := rfl
theorem ecdhP256Params_p :
    ecdhP256ParamsM.p = 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff := rfl
theorem ecdhP256Params_n :
    ecdhP256ParamsM.n = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551 := rfl
theorem ecdhP256Params_b :
    ecdhP256ParamsM.b = 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b := rfl

theorem ecdhP384Params_name : ecdhP384ParamsM.name = "P-384" := rfl
theorem ecdhP384Params_bits : ecdhP384ParamsM.bits = 384 := rfl
theorem ecdhP384Params_p :
    ecdhP384ParamsM.p = 0xfffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff := rfl
theorem ecdhP384Params_n :
    ecdhP384ParamsM.n = 0xffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973 := rfl
theorem ecdhP384Params_b :
    ecdhP384ParamsM.b = 0xb3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef := rfl

theorem ecdhP521Params_name : ecdhP521ParamsM.name = "P-521" := rfl
theorem ecdhP521Params_bits : ecdhP521ParamsM.bits = 521 := rfl
theorem ecdhP521Params_p :
    ecdhP521ParamsM.p = 0x01ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff := rfl
theorem ecdhP521Params_n :
    ecdhP521ParamsM.n = 0x01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409 := rfl
theorem ecdhP521Params_b :
    ecdhP521ParamsM.b = 0x0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef451fd46b503f00 := rfl

theorem ecdhP256Params_n_pos : 0 < ecdhP256ParamsM.n := by decide
theorem ecdhP256Params_n_gt_one : 1 < ecdhP256ParamsM.n := by decide
theorem ecdhP256Params_n_lt_field : ecdhP256ParamsM.n < 256 ^ 32 := by decide
theorem ecdhP256Params_p_lt_field : ecdhP256ParamsM.p < 256 ^ 32 := by decide
theorem ecdhP256Params_p_gt_three : 3 < ecdhP256ParamsM.p := by decide

theorem ecdhP384Params_n_pos : 0 < ecdhP384ParamsM.n := by decide
theorem ecdhP384Params_n_gt_one : 1 < ecdhP384ParamsM.n := by decide
theorem ecdhP384Params_n_lt_field : ecdhP384ParamsM.n < 256 ^ 48 := by decide
theorem ecdhP384Params_p_lt_field : ecdhP384ParamsM.p < 256 ^ 48 := by decide
theorem ecdhP384Params_p_gt_three : 3 < ecdhP384ParamsM.p := by decide

theorem ecdhP521Params_n_pos : 0 < ecdhP521ParamsM.n := by decide
theorem ecdhP521Params_n_gt_one : 1 < ecdhP521ParamsM.n := by decide
theorem ecdhP521Params_n_lt_field : ecdhP521ParamsM.n < 256 ^ 66 := by decide
theorem ecdhP521Params_p_lt_field : ecdhP521ParamsM.p < 256 ^ 66 := by decide
theorem ecdhP521Params_p_gt_three : 3 < ecdhP521ParamsM.p := by decide

theorem ecdhNistParamsM_id0 : ecdhNistParamsM ecdhX25519M = ecdhP256ParamsM := rfl
theorem ecdhNistParamsM_id1 : ecdhNistParamsM ecdhP256M = ecdhP256ParamsM := rfl
theorem ecdhNistParamsM_id2 : ecdhNistParamsM ecdhP384M = ecdhP384ParamsM := rfl
theorem ecdhNistParamsM_id3 : ecdhNistParamsM ecdhP521M = ecdhP521ParamsM := rfl
theorem ecdhNistParamsM_unknown (c : EcdhCurveM) (h1 : c.id ≠ 2) (h2 : c.id ≠ 3) :
    ecdhNistParamsM c = ecdhP256ParamsM := by
  unfold ecdhNistParamsM
  simp [h1, h2]

theorem ecdhNistFieldBytesM_id0 : ecdhNistFieldBytesM ecdhX25519M = 32 := rfl
theorem ecdhNistFieldBytesM_id1 : ecdhNistFieldBytesM ecdhP256M = 32 := rfl
theorem ecdhNistFieldBytesM_id2 : ecdhNistFieldBytesM ecdhP384M = 48 := rfl
theorem ecdhNistFieldBytesM_id3 : ecdhNistFieldBytesM ecdhP521M = 66 := rfl
theorem ecdhNistFieldBytesM_unknown (c : EcdhCurveM) (h1 : c.id ≠ 2) (h2 : c.id ≠ 3) :
    ecdhNistFieldBytesM c = 32 := by
  unfold ecdhNistFieldBytesM
  simp [h1, h2]

theorem ecdhNistFieldBytesM_eq_ceil_bits_id1 :
    (ecdhNistParamsM ecdhP256M).bits / 8 = ecdhNistFieldBytesM ecdhP256M := by decide
theorem ecdhNistFieldBytesM_eq_ceil_bits_id2 :
    (ecdhNistParamsM ecdhP384M).bits / 8 = ecdhNistFieldBytesM ecdhP384M := by decide
theorem ecdhNistFieldBytesM_eq_ceil_bits_id3 :
    ((ecdhNistParamsM ecdhP521M).bits + 7) / 8 = ecdhNistFieldBytesM ecdhP521M := by decide

def ecdhCurveValidM (curve : EcdhCurveM) : Bool :=
  decide (0 ≤ curve.id ∧ curve.id ≤ 3)

theorem ecdhCurveValidM_iff (curve : EcdhCurveM) :
    ecdhCurveValidM curve = true ↔ 0 ≤ curve.id ∧ curve.id ≤ 3 := by
  simp [ecdhCurveValidM]

theorem ecdhCurveValidM_x25519 : ecdhCurveValidM ecdhX25519M = true := rfl
theorem ecdhCurveValidM_p256 : ecdhCurveValidM ecdhP256M = true := rfl
theorem ecdhCurveValidM_p384 : ecdhCurveValidM ecdhP384M = true := rfl
theorem ecdhCurveValidM_p521 : ecdhCurveValidM ecdhP521M = true := rfl
theorem ecdhCurveValidM_neg_one : ecdhCurveValidM { id := -1 } = false := rfl
theorem ecdhCurveValidM_four : ecdhCurveValidM { id := 4 } = false := rfl
theorem ecdhCurveValidM_far : ecdhCurveValidM { id := 99 } = false := by decide

def ecdhCurveNameM (curve : EcdhCurveM) : String :=
  if curve.id = 0 then "X25519"
  else if curve.id = 1 then "P-256"
  else if curve.id = 2 then "P-384"
  else if curve.id = 3 then "P-521"
  else "unknown"

theorem ecdhCurveNameM_x25519 : ecdhCurveNameM ecdhX25519M = "X25519" := rfl
theorem ecdhCurveNameM_p256 : ecdhCurveNameM ecdhP256M = "P-256" := rfl
theorem ecdhCurveNameM_p384 : ecdhCurveNameM ecdhP384M = "P-384" := rfl
theorem ecdhCurveNameM_p521 : ecdhCurveNameM ecdhP521M = "P-521" := rfl
theorem ecdhCurveNameM_neg_one : ecdhCurveNameM { id := -1 } = "unknown" := rfl
theorem ecdhCurveNameM_four : ecdhCurveNameM { id := 4 } = "unknown" := rfl

/-- Fixed source semantics: a valid NIST scalar is strictly positive and less
than the curve order `n`.  The original helper only tested nonzero and `< n`,
which accepted negative BigInt values; both helpers now reject negatives. -/
def ecdhCurveScalarValidM (curve : EcdhCurveM) (scalar : Int) : Bool :=
  decide (scalar ≠ 0) && decide (0 < scalar) &&
    decide (scalar < Int.ofNat (ecdhNistParamsM curve).n)

def ecdhP256ScalarValidM (scalar : Int) : Bool :=
  decide (scalar ≠ 0) && decide (0 < scalar) &&
    decide (scalar < Int.ofNat ecdhP256ParamsM.n)

theorem ecdhCurveScalarValidM_iff (curve : EcdhCurveM) (scalar : Int) :
    ecdhCurveScalarValidM curve scalar = true ↔
      0 < scalar ∧ scalar < Int.ofNat (ecdhNistParamsM curve).n := by
  unfold ecdhCurveScalarValidM
  simp [Bool.and_eq_true, decide_eq_true_eq]
  omega

theorem ecdhP256ScalarValidM_iff (scalar : Int) :
    ecdhP256ScalarValidM scalar = true ↔
      0 < scalar ∧ scalar < Int.ofNat ecdhP256ParamsM.n := by
  unfold ecdhP256ScalarValidM
  simp [Bool.and_eq_true, decide_eq_true_eq]
  omega

theorem ecdhCurveScalarValidM_zero (curve : EcdhCurveM) :
    ecdhCurveScalarValidM curve 0 = false := by
  rw [bool_eq_false_iff (ecdhCurveScalarValidM_iff curve 0)]
  simp

theorem ecdhCurveScalarValidM_neg (curve : EcdhCurveM) (s : Int) (hs : s < 0) :
    ecdhCurveScalarValidM curve s = false := by
  cases h : ecdhCurveScalarValidM curve s
  · rfl
  · have hh := (ecdhCurveScalarValidM_iff curve s).mp h
    omega

theorem ecdhCurveScalarValidM_neg_one (curve : EcdhCurveM) :
    ecdhCurveScalarValidM curve (-1) = false := by
  apply ecdhCurveScalarValidM_neg
  decide

theorem ecdhP256ScalarValidM_neg (s : Int) (hs : s < 0) :
    ecdhP256ScalarValidM s = false := by
  cases h : ecdhP256ScalarValidM s
  · rfl
  · have hh := (ecdhP256ScalarValidM_iff s).mp h
    omega

theorem ecdhP256ScalarValidM_neg_one :
    ecdhP256ScalarValidM (-1) = false := by
  apply ecdhP256ScalarValidM_neg
  decide

theorem ecdhCurveScalarValidM_one (curve : EcdhCurveM)
    (hn : 1 < (ecdhNistParamsM curve).n) :
    ecdhCurveScalarValidM curve 1 = true := by
  rw [ecdhCurveScalarValidM_iff]
  constructor
  · decide
  · exact Int.ofNat_lt.mpr hn

theorem ecdhCurveScalarValidM_n (curve : EcdhCurveM) :
    ecdhCurveScalarValidM curve (Int.ofNat (ecdhNistParamsM curve).n) = false := by
  rw [bool_eq_false_iff (ecdhCurveScalarValidM_iff curve (Int.ofNat (ecdhNistParamsM curve).n))]
  simp

theorem ecdhCurveScalarValidM_n_minus_one (curve : EcdhCurveM)
    (hn : 1 < (ecdhNistParamsM curve).n) :
    ecdhCurveScalarValidM curve (Int.ofNat ((ecdhNistParamsM curve).n - 1)) = true := by
  rw [ecdhCurveScalarValidM_iff]
  constructor
  · exact Int.ofNat_lt.mpr (show 0 < (ecdhNistParamsM curve).n - 1 by omega)
  · exact Int.ofNat_lt.mpr (show (ecdhNistParamsM curve).n - 1 < (ecdhNistParamsM curve).n by omega)

theorem ecdhCurveScalarValidM_gt_n (curve : EcdhCurveM) (s : Int)
    (hs : Int.ofNat (ecdhNistParamsM curve).n < s) :
    ecdhCurveScalarValidM curve s = false := by
  rw [bool_eq_false_iff (ecdhCurveScalarValidM_iff curve s)]
  omega

theorem ecdhP256ScalarValidM_one : ecdhP256ScalarValidM 1 = true := by
  rw [ecdhP256ScalarValidM_iff]
  constructor
  · decide
  · exact Int.ofNat_lt.mpr ecdhP256Params_n_gt_one

theorem ecdhP256ScalarValidM_n :
    ecdhP256ScalarValidM (Int.ofNat ecdhP256ParamsM.n) = false := by
  rw [bool_eq_false_iff (ecdhP256ScalarValidM_iff (Int.ofNat ecdhP256ParamsM.n))]
  simp

theorem ecdhP256ScalarValidM_n_minus_one :
    ecdhP256ScalarValidM (Int.ofNat (ecdhP256ParamsM.n - 1)) = true := by
  have hn := ecdhP256Params_n_gt_one
  rw [ecdhP256ScalarValidM_iff]
  constructor
  · exact Int.ofNat_lt.mpr (show 0 < ecdhP256ParamsM.n - 1 by omega)
  · exact Int.ofNat_lt.mpr (show ecdhP256ParamsM.n - 1 < ecdhP256ParamsM.n by omega)

/-! ### Big-endian byte conversion helpers used by point keys and ECDH output -/

/-- Byte-list big-endian fold as used by `elliptic_to_big_be` (masked to 8 bits). -/
def ecdhBeNat : List Nat → Nat
  | [] => 0
  | b :: bs => (b &&& 255) * 256 ^ bs.length + ecdhBeNat bs

theorem ecdhBeNat_nil : ecdhBeNat [] = 0 := rfl

theorem ecdhBeNat_cons (b : Nat) (bs : List Nat) :
    ecdhBeNat (b :: bs) = (b &&& 255) * 256 ^ bs.length + ecdhBeNat bs := rfl

theorem ecdhBeNat_append (xs ys : List Nat) :
    ecdhBeNat (xs ++ ys) = ecdhBeNat xs * 256 ^ ys.length + ecdhBeNat ys := by
  induction xs with
  | nil => simp [ecdhBeNat]
  | cons x xs ih =>
    simp only [List.cons_append, ecdhBeNat_cons, List.length_append, Nat.pow_add, ih]
    rw [← Nat.mul_assoc, ← Nat.add_assoc, Nat.add_mul]

theorem ecdhBeNat_append_single (xs : List Nat) (b : Nat) :
    ecdhBeNat (xs ++ [b]) = ecdhBeNat xs * 256 + (b &&& 255) := by
  rw [ecdhBeNat_append]
  simp [ecdhBeNat]

theorem ecdhBeNat_lt_pow {bs : List Nat} (h : BytesOk bs) :
    ecdhBeNat bs < 256 ^ bs.length := by
  induction bs with
  | nil => simp [ecdhBeNat]
  | cons b bs ih =>
    rw [BytesOk_cons_iff] at h
    rw [ecdhBeNat_cons, List.length_cons, Nat.pow_succ]
    have hb : b &&& 255 = b := and255_eq_self_of_lt h.1
    rw [hb]
    have ihh := ih h.2
    have hb256 : b + 1 ≤ 256 := by omega
    have hstep : (b + 1) * 256 ^ bs.length ≤ 256 * 256 ^ bs.length :=
      Nat.mul_le_mul_right _ hb256
    have hsum : b * 256 ^ bs.length + ecdhBeNat bs <
        b * 256 ^ bs.length + 256 ^ bs.length := by omega
    have heq : (b + 1) * 256 ^ bs.length = b * 256 ^ bs.length + 256 ^ bs.length := by
      rw [Nat.add_mul, Nat.one_mul]
    omega

theorem ecdhBeNat_replicate_zero (n : Nat) : ecdhBeNat (List.replicate n 0) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [List.replicate_succ, ecdhBeNat_cons]
    simp [ih]

def ecdhToBytesBEGo (value : Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => ecdhToBytesBEGo (value / 256) n ++ [value % 256]

def ecdhToBytesBE (value length : Nat) : List Nat :=
  ecdhToBytesBEGo value length

theorem ecdhToBytesBEGo_length (value : Nat) : ∀ length, (ecdhToBytesBEGo value length).length = length := by
  intro length
  induction length generalizing value with
  | zero => rfl
  | succ n ih =>
    simp [ecdhToBytesBEGo, ih]

theorem ecdhToBytesBE_length (value length : Nat) :
    (ecdhToBytesBE value length).length = length :=
  ecdhToBytesBEGo_length value length

theorem ecdhToBytesBEGo_bytes (value : Nat) : ∀ length, BytesOk (ecdhToBytesBEGo value length) := by
  intro length
  induction length generalizing value with
  | zero => exact BytesOk_nil
  | succ n ih =>
    apply BytesOk_append (ih (value / 256))
    exact BytesOk_cons (Nat.mod_lt _ (by decide)) BytesOk_nil

theorem ecdhToBytesBE_bytes (value length : Nat) :
    BytesOk (ecdhToBytesBE value length) :=
  ecdhToBytesBEGo_bytes value length

theorem div256_lt_of_lt_pow {value n : Nat} (h : value < 256 ^ (n + 1)) :
    value / 256 < 256 ^ n := by
  have hpow : (256 : Nat) ^ (n + 1) = 256 * 256 ^ n := by
    rw [Nat.pow_succ, Nat.mul_comm]
  rw [hpow] at h
  have hr := Nat.div_add_mod value 256
  have hmod : value % 256 < 256 := Nat.mod_lt _ (by decide)
  by_cases hlt : value / 256 < 256 ^ n
  · exact hlt
  · have hge : 256 ^ n ≤ value / 256 := Nat.le_of_not_lt hlt
    have hmul : 256 * 256 ^ n ≤ 256 * (value / 256) := Nat.mul_le_mul_left _ hge
    omega

theorem ecdhBeNat_ecdhToBytesBEGo (value : Nat) :
    ∀ length, value < 256 ^ length → ecdhBeNat (ecdhToBytesBEGo value length) = value := by
  intro length
  induction length generalizing value with
  | zero =>
    intro h
    have : value = 0 := by
      have : value < 1 := by simpa using h
      omega
    subst this
    rfl
  | succ n ih =>
    intro h
    simp only [ecdhToBytesBEGo]
    rw [ecdhBeNat_append_single]
    have hdiv := div256_lt_of_lt_pow h
    rw [ih (value / 256) hdiv]
    have hmod : value % 256 < 256 := Nat.mod_lt _ (by decide)
    rw [and255_eq_self_of_lt hmod]
    have hdm := Nat.div_add_mod value 256
    omega

theorem ecdhBeNat_ecdhToBytesBE (value length : Nat) (h : value < 256 ^ length) :
    ecdhBeNat (ecdhToBytesBE value length) = value :=
  ecdhBeNat_ecdhToBytesBEGo value length h

/-! ### NIST uncompressed point parse/marshal gates -/

/-- Uncompressed SEC 1 curve equation `y^2 = x^3 - 3x + b (mod p)`. -/
def ecdhOnCurve (params : CurveParamsM) (x y : Nat) : Bool :=
  let lhs := (y * y) % params.p
  let x2 := (x * x) % params.p
  let x3 := (x2 * x) % params.p
  let threeX := (3 * x) % params.p
  let rhs := (x3 + params.p - threeX + params.b) % params.p
  decide (lhs = rhs)

def ecdhHeadMasked : List Nat → Option Nat
  | [] => none
  | b :: _ => some (b &&& 255)

def ecdhNistPointX (fb : Nat) (key : List Nat) : Nat :=
  ecdhBeNat ((key.drop 1).take fb)

def ecdhNistPointY (fb : Nat) (key : List Nat) : Nat :=
  ecdhBeNat ((key.drop (1 + fb)).take fb)

def ecdhNistPointOk (params : CurveParamsM) (fb : Nat) (key : List Nat) : Bool :=
  if key.length ≠ 1 + 2 * fb then false
  else if ecdhHeadMasked key ≠ some 4 then false
  else if params.p ≤ ecdhNistPointX fb key then false
  else if params.p ≤ ecdhNistPointY fb key then false
  else ecdhOnCurve params (ecdhNistPointX fb key) (ecdhNistPointY fb key)

theorem ecdhNistPointOk_eq_true_iff (params : CurveParamsM) (fb : Nat) (key : List Nat) :
    ecdhNistPointOk params fb key = true ↔
      key.length = 1 + 2 * fb ∧
      ecdhHeadMasked key = some 4 ∧
      ecdhNistPointX fb key < params.p ∧
      ecdhNistPointY fb key < params.p ∧
      ecdhOnCurve params (ecdhNistPointX fb key) (ecdhNistPointY fb key) = true := by
  unfold ecdhNistPointOk
  by_cases hlen : key.length = 1 + 2 * fb
  · by_cases hhead : ecdhHeadMasked key = some 4
    · by_cases hx : ecdhNistPointX fb key < params.p
      · by_cases hy : ecdhNistPointY fb key < params.p
        · have hleX : ¬ params.p ≤ ecdhNistPointX fb key := by omega
          have hleY : ¬ params.p ≤ ecdhNistPointY fb key := by omega
          simp [hlen, hhead, hleX, hleY, hx, hy]
        · have hleX : ¬ params.p ≤ ecdhNistPointX fb key := by omega
          have hleY : params.p ≤ ecdhNistPointY fb key := by omega
          simp [hlen, hhead, hleX, hleY, hy]
      · have hleX : params.p ≤ ecdhNistPointX fb key := by omega
        simp [hlen, hhead, hleX, hx]
    · have hne : ecdhHeadMasked key ≠ some 4 := hhead
      simp [hlen, hne]
  · have hne : key.length ≠ 1 + 2 * fb := hlen
    simp [hne]

theorem ecdhNistPointOk_bad_length (params : CurveParamsM) (fb : Nat) (key : List Nat)
    (h : key.length ≠ 1 + 2 * fb) : ecdhNistPointOk params fb key = false := by
  unfold ecdhNistPointOk
  simp [h]

theorem ecdhNistPointOk_bad_prefix (params : CurveParamsM) (fb : Nat) (key : List Nat)
    (h : ecdhHeadMasked key ≠ some 4) : ecdhNistPointOk params fb key = false := by
  unfold ecdhNistPointOk
  by_cases hlen : key.length ≠ 1 + 2 * fb
  · simp [hlen]
  · simp [hlen, h]

theorem ecdhNistPointOk_x_out_of_range (params : CurveParamsM) (fb : Nat) (key : List Nat)
    (hlen : key.length = 1 + 2 * fb) (hhead : ecdhHeadMasked key = some 4)
    (hx : params.p ≤ ecdhNistPointX fb key) :
    ecdhNistPointOk params fb key = false := by
  unfold ecdhNistPointOk
  simp [hlen, hhead, hx]

theorem ecdhNistPointOk_y_out_of_range (params : CurveParamsM) (fb : Nat) (key : List Nat)
    (hlen : key.length = 1 + 2 * fb) (hhead : ecdhHeadMasked key = some 4)
    (hx : ¬ params.p ≤ ecdhNistPointX fb key)
    (hy : params.p ≤ ecdhNistPointY fb key) :
    ecdhNistPointOk params fb key = false := by
  unfold ecdhNistPointOk
  simp [hlen, hhead, hx, hy]

theorem ecdhNistPointOk_off_curve (params : CurveParamsM) (fb : Nat) (key : List Nat)
    (hlen : key.length = 1 + 2 * fb) (hhead : ecdhHeadMasked key = some 4)
    (hx : ¬ params.p ≤ ecdhNistPointX fb key)
    (hy : ¬ params.p ≤ ecdhNistPointY fb key)
    (hc : ecdhOnCurve params (ecdhNistPointX fb key) (ecdhNistPointY fb key) = false) :
    ecdhNistPointOk params fb key = false := by
  unfold ecdhNistPointOk
  simp [hlen, hhead, hx, hy, hc]

theorem ecdhNistPointOk_sound (params : CurveParamsM) (fb : Nat) (key : List Nat)
    (h : ecdhNistPointOk params fb key = true) :
    key.length = 1 + 2 * fb ∧
    ecdhHeadMasked key = some 4 ∧
    ecdhNistPointX fb key < params.p ∧
    ecdhNistPointY fb key < params.p ∧
    ecdhOnCurve params (ecdhNistPointX fb key) (ecdhNistPointY fb key) = true :=
  (ecdhNistPointOk_eq_true_iff params fb key).mp h

theorem ecdhHeadMasked_cons (b : Nat) (bs : List Nat) :
    ecdhHeadMasked (b :: bs) = some (b &&& 255) := rfl

theorem ecdhHeadMasked_nil : ecdhHeadMasked [] = none := rfl

theorem ecdhHeadMasked_bytes_ok {key : List Nat} (hkey : BytesOk key)
    (hhead : ecdhHeadMasked key = some 4) :
    ∃ rest, key = 4 :: rest := by
  cases key with
  | nil => simp [ecdhHeadMasked] at hhead
  | cons b rest =>
    rw [ecdhHeadMasked_cons] at hhead
    have hb : b < 256 := hkey b (by simp)
    have hb4 : b &&& 255 = 4 := Option.some.inj hhead
    have hbeq : b = 4 := by
      rw [and255_eq_self_of_lt hb] at hb4
      exact hb4
    exact ⟨rest, by simp [hbeq]⟩

def ecdhMarshalPoint (fb x y : Nat) : List Nat :=
  4 :: (ecdhToBytesBE x fb ++ ecdhToBytesBE y fb)

theorem ecdhMarshalPoint_length (fb x y : Nat) :
    (ecdhMarshalPoint fb x y).length = 1 + 2 * fb := by
  simp [ecdhMarshalPoint, ecdhToBytesBE_length]
  omega

theorem ecdhMarshalPoint_head (fb x y : Nat) :
    ecdhHeadMasked (ecdhMarshalPoint fb x y) = some 4 := rfl

theorem ecdhMarshalPoint_bytes (fb x y : Nat) :
    BytesOk (ecdhMarshalPoint fb x y) := by
  unfold ecdhMarshalPoint
  apply BytesOk_cons (by decide)
  exact BytesOk_append (ecdhToBytesBE_bytes x fb) (ecdhToBytesBE_bytes y fb)

theorem ecdhNistPointX_marshal (fb x y : Nat) (hx : x < 256 ^ fb) :
    ecdhNistPointX fb (ecdhMarshalPoint fb x y) = x := by
  unfold ecdhNistPointX ecdhMarshalPoint
  have hlen : (ecdhToBytesBE x fb).length = fb := ecdhToBytesBE_length x fb
  have hdrop : (4 :: (ecdhToBytesBE x fb ++ ecdhToBytesBE y fb)).drop 1 =
      ecdhToBytesBE x fb ++ ecdhToBytesBE y fb := by simp
  rw [hdrop]
  have htake : (ecdhToBytesBE x fb ++ ecdhToBytesBE y fb).take fb = ecdhToBytesBE x fb := by
    have h := List.take_left (l₁ := ecdhToBytesBE x fb) (l₂ := ecdhToBytesBE y fb)
    rw [hlen] at h
    exact h
  rw [htake]
  exact ecdhBeNat_ecdhToBytesBE x fb hx

theorem ecdhNistPointY_marshal (fb x y : Nat) (hy : y < 256 ^ fb) :
    ecdhNistPointY fb (ecdhMarshalPoint fb x y) = y := by
  unfold ecdhNistPointY ecdhMarshalPoint
  have hlenx : (ecdhToBytesBE x fb).length = fb := ecdhToBytesBE_length x fb
  have hleny : (ecdhToBytesBE y fb).length = fb := ecdhToBytesBE_length y fb
  have hdrop : (4 :: (ecdhToBytesBE x fb ++ ecdhToBytesBE y fb)).drop (1 + fb) =
      ecdhToBytesBE y fb := by
    rw [show 1 + fb = fb + 1 by omega]
    rw [List.drop_succ_cons]
    have h := List.drop_left (l₁ := ecdhToBytesBE x fb) (l₂ := ecdhToBytesBE y fb)
    rw [hlenx] at h
    exact h
  rw [hdrop]
  have htake : (ecdhToBytesBE y fb).take fb = ecdhToBytesBE y fb := by
    have h := List.take_left (l₁ := ecdhToBytesBE y fb) (l₂ := [])
    rw [hleny] at h
    simpa using h
  rw [htake]
  exact ecdhBeNat_ecdhToBytesBE y fb hy

theorem ecdhNistPointOk_marshal_iff (params : CurveParamsM) (fb x y : Nat)
    (hx : x < 256 ^ fb) (hy : y < 256 ^ fb) :
    ecdhNistPointOk params fb (ecdhMarshalPoint fb x y) = true ↔
      x < params.p ∧ y < params.p ∧ ecdhOnCurve params x y = true := by
  rw [ecdhNistPointOk_eq_true_iff]
  rw [ecdhNistPointX_marshal fb x y hx, ecdhNistPointY_marshal fb x y hy]
  simp [ecdhMarshalPoint_length, ecdhMarshalPoint_head]

theorem ecdhNistPointOk_marshal (params : CurveParamsM) (fb x y : Nat)
    (hx : x < 256 ^ fb) (hy : y < 256 ^ fb)
    (hpx : x < params.p) (hpy : y < params.p)
    (hc : ecdhOnCurve params x y = true) :
    ecdhNistPointOk params fb (ecdhMarshalPoint fb x y) = true :=
  (ecdhNistPointOk_marshal_iff params fb x y hx hy).mpr ⟨hpx, hpy, hc⟩

theorem ecdhNistPointOk_marshal_off_curve (params : CurveParamsM) (fb x y : Nat)
    (hx : x < 256 ^ fb) (hy : y < 256 ^ fb)
    (hpx : x < params.p) (hpy : y < params.p)
    (hc : ecdhOnCurve params x y = false) :
    ecdhNistPointOk params fb (ecdhMarshalPoint fb x y) = false := by
  cases h : ecdhNistPointOk params fb (ecdhMarshalPoint fb x y)
  · rfl
  · have hh := (ecdhNistPointOk_marshal_iff params fb x y hx hy).mp h
    rw [hc] at hh
    simp at hh

/-! ### Key constructors and rejection gates -/

def ecdhNewPublicKeyM (curve : EcdhCurveM) (key : List Nat) : Res EcdhPublicKeyM :=
  if curve.id = 0 then
    if key.length = 32 then
      .ok { curve := curve, raw := key }
    else
      .err "ecdh: X25519 public key must be 32 bytes"
  else if curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3 then
    let params := ecdhNistParamsM curve
    let fb := ecdhNistFieldBytesM curve
    if ecdhNistPointOk params fb key then
      .ok { curve := curve,
            raw := ecdhMarshalPoint fb (ecdhNistPointX fb key) (ecdhNistPointY fb key) }
    else
      .err ("ecdh: invalid " ++ ecdhCurveNameM curve ++ " public key")
  else
    .err "ecdh: unknown curve"

theorem ecdhNewPublicKeyM_x25519_ok (key : List Nat) (h : key.length = 32) :
    ecdhNewPublicKeyM ecdhX25519M key = .ok { curve := ecdhX25519M, raw := key } := by
  unfold ecdhNewPublicKeyM
  simp [ecdhX25519M, h]

theorem ecdhNewPublicKeyM_x25519_bad_length (key : List Nat) (h : key.length ≠ 32) :
    ecdhNewPublicKeyM ecdhX25519M key =
      .err "ecdh: X25519 public key must be 32 bytes" := by
  unfold ecdhNewPublicKeyM
  simp [ecdhX25519M, h]

theorem ecdhNewPublicKeyM_x25519_short_31 (key : List Nat) (h : key.length = 31) :
    (ecdhNewPublicKeyM ecdhX25519M key).isErrB = true := by
  rw [ecdhNewPublicKeyM_x25519_bad_length key (by omega)]
  rfl

theorem ecdhNewPublicKeyM_x25519_long_33 (key : List Nat) (h : key.length = 33) :
    (ecdhNewPublicKeyM ecdhX25519M key).isErrB = true := by
  rw [ecdhNewPublicKeyM_x25519_bad_length key (by omega)]
  rfl

theorem ecdhNewPublicKeyM_nist_ok (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hgate : ecdhNistPointOk (ecdhNistParamsM curve) (ecdhNistFieldBytesM curve) key = true) :
    ecdhNewPublicKeyM curve key =
      .ok { curve := curve,
            raw := ecdhMarshalPoint (ecdhNistFieldBytesM curve)
              (ecdhNistPointX (ecdhNistFieldBytesM curve) key)
              (ecdhNistPointY (ecdhNistFieldBytesM curve) key) } := by
  unfold ecdhNewPublicKeyM
  have h0 : curve.id ≠ 0 := by omega
  have hc' : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3 := hc
  simp [h0, hc', hgate]

theorem ecdhNewPublicKeyM_nist_err (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hgate : ecdhNistPointOk (ecdhNistParamsM curve) (ecdhNistFieldBytesM curve) key = false) :
    ecdhNewPublicKeyM curve key =
      .err ("ecdh: invalid " ++ ecdhCurveNameM curve ++ " public key") := by
  unfold ecdhNewPublicKeyM
  have h0 : curve.id ≠ 0 := by omega
  simp [h0, hc, hgate]

theorem ecdhNewPublicKeyM_nist_ok_length (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hgate : ecdhNistPointOk (ecdhNistParamsM curve) (ecdhNistFieldBytesM curve) key = true) :
    ∃ pk : EcdhPublicKeyM,
      ecdhNewPublicKeyM curve key = .ok pk ∧
      pk.curve = curve ∧
      pk.raw.length = 1 + 2 * ecdhNistFieldBytesM curve ∧
      BytesOk pk.raw := by
  refine ⟨_, ecdhNewPublicKeyM_nist_ok curve key hc hgate, rfl, ?_, ?_⟩
  · simp [ecdhMarshalPoint_length]
  · exact ecdhMarshalPoint_bytes _ _ _

theorem ecdhNewPublicKeyM_nist_rejects_bad_length (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hlen : key.length ≠ 1 + 2 * ecdhNistFieldBytesM curve) :
    (ecdhNewPublicKeyM curve key).isErrB = true := by
  rw [ecdhNewPublicKeyM_nist_err curve key hc (ecdhNistPointOk_bad_length _ _ _ hlen)]
  rfl

theorem ecdhNewPublicKeyM_nist_rejects_bad_prefix (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hhead : ecdhHeadMasked key ≠ some 4) :
    (ecdhNewPublicKeyM curve key).isErrB = true := by
  rw [ecdhNewPublicKeyM_nist_err curve key hc (ecdhNistPointOk_bad_prefix _ _ _ hhead)]
  rfl

theorem ecdhNewPublicKeyM_nist_rejects_x_range (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hlen : key.length = 1 + 2 * ecdhNistFieldBytesM curve)
    (hhead : ecdhHeadMasked key = some 4)
    (hx : (ecdhNistParamsM curve).p ≤ ecdhNistPointX (ecdhNistFieldBytesM curve) key) :
    (ecdhNewPublicKeyM curve key).isErrB = true := by
  rw [ecdhNewPublicKeyM_nist_err curve key hc
    (ecdhNistPointOk_x_out_of_range _ _ _ hlen hhead hx)]
  rfl

theorem ecdhNewPublicKeyM_nist_rejects_y_range (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hlen : key.length = 1 + 2 * ecdhNistFieldBytesM curve)
    (hhead : ecdhHeadMasked key = some 4)
    (hx : ¬ (ecdhNistParamsM curve).p ≤ ecdhNistPointX (ecdhNistFieldBytesM curve) key)
    (hy : (ecdhNistParamsM curve).p ≤ ecdhNistPointY (ecdhNistFieldBytesM curve) key) :
    (ecdhNewPublicKeyM curve key).isErrB = true := by
  rw [ecdhNewPublicKeyM_nist_err curve key hc
    (ecdhNistPointOk_y_out_of_range _ _ _ hlen hhead hx hy)]
  rfl

theorem ecdhNewPublicKeyM_nist_rejects_off_curve (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hlen : key.length = 1 + 2 * ecdhNistFieldBytesM curve)
    (hhead : ecdhHeadMasked key = some 4)
    (hx : ¬ (ecdhNistParamsM curve).p ≤ ecdhNistPointX (ecdhNistFieldBytesM curve) key)
    (hy : ¬ (ecdhNistParamsM curve).p ≤ ecdhNistPointY (ecdhNistFieldBytesM curve) key)
    (hoff : ecdhOnCurve (ecdhNistParamsM curve)
      (ecdhNistPointX (ecdhNistFieldBytesM curve) key)
      (ecdhNistPointY (ecdhNistFieldBytesM curve) key) = false) :
    (ecdhNewPublicKeyM curve key).isErrB = true := by
  rw [ecdhNewPublicKeyM_nist_err curve key hc
    (ecdhNistPointOk_off_curve _ _ _ hlen hhead hx hy hoff)]
  rfl

theorem ecdhNewPublicKeyM_nist_marshal_roundtrip (curve : EcdhCurveM) (x y : Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hx : x < 256 ^ ecdhNistFieldBytesM curve)
    (hy : y < 256 ^ ecdhNistFieldBytesM curve)
    (hpx : x < (ecdhNistParamsM curve).p)
    (hpy : y < (ecdhNistParamsM curve).p)
    (hon : ecdhOnCurve (ecdhNistParamsM curve) x y = true) :
    ecdhNewPublicKeyM curve (ecdhMarshalPoint (ecdhNistFieldBytesM curve) x y) =
      .ok { curve := curve, raw := ecdhMarshalPoint (ecdhNistFieldBytesM curve) x y } := by
  have hgate := ecdhNistPointOk_marshal (ecdhNistParamsM curve) (ecdhNistFieldBytesM curve)
    x y hx hy hpx hpy hon
  rw [ecdhNewPublicKeyM_nist_ok curve _ hc hgate]
  have hX := ecdhNistPointX_marshal (ecdhNistFieldBytesM curve) x y hx
  have hY := ecdhNistPointY_marshal (ecdhNistFieldBytesM curve) x y hy
  simp [hX, hY]

theorem ecdhNewPublicKeyM_unknown (curve : EcdhCurveM) (key : List Nat)
    (h0 : curve.id ≠ 0) (h1 : curve.id ≠ 1) (h2 : curve.id ≠ 2) (h3 : curve.id ≠ 3) :
    ecdhNewPublicKeyM curve key = .err "ecdh: unknown curve" := by
  unfold ecdhNewPublicKeyM
  simp [h0, h1, h2, h3]

theorem ecdhNewPublicKeyM_unknown_four (key : List Nat) :
    ecdhNewPublicKeyM { id := 4 } key = .err "ecdh: unknown curve" := by
  apply ecdhNewPublicKeyM_unknown <;> decide

/-- Abstract primitives supplied by the `x25519` and `elliptic` modules. -/
structure EcdhPrimitivesM where
  x25519Public : List Nat → List Nat
  x25519Shared : List Nat → List Nat → Res (List Nat)
  nistBasePublic : CurveParamsM → Nat → List Nat
  nistScalarMultX : CurveParamsM → Nat → Nat → Nat → Res (Option Nat)

def ecdhNewPrivateKeyM (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (key : List Nat) : Res EcdhPrivateKeyM :=
  if curve.id = 0 then
    if key.length = 32 then
      let pk : EcdhPublicKeyM := { curve := curve, raw := prims.x25519Public key }
      .ok { curve := curve, scalar := key, pub := pk }
    else
      .err "ecdh: X25519 private key must be 32 bytes"
  else if curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3 then
    let fb := ecdhNistFieldBytesM curve
    let params := ecdhNistParamsM curve
    if key.length ≠ fb then
      .err ("ecdh: " ++ ecdhCurveNameM curve ++ " private key must be " ++
        toString fb ++ " bytes")
    else
      let scalar := ecdhBeNat key
      if !(ecdhCurveScalarValidM curve (Int.ofNat scalar)) then
        .err ("ecdh: " ++ ecdhCurveNameM curve ++ " private key out of range")
      else
        let pk : EcdhPublicKeyM :=
          { curve := curve, raw := prims.nistBasePublic params scalar }
        .ok { curve := curve, scalar := key, pub := pk }
  else
    .err "ecdh: unknown curve"

theorem ecdhNewPrivateKeyM_x25519_ok (prims : EcdhPrimitivesM) (key : List Nat)
    (h : key.length = 32) :
    ecdhNewPrivateKeyM prims ecdhX25519M key =
      .ok { curve := ecdhX25519M, scalar := key,
            pub := { curve := ecdhX25519M, raw := prims.x25519Public key } } := by
  unfold ecdhNewPrivateKeyM
  simp [ecdhX25519M, h]

theorem ecdhNewPrivateKeyM_x25519_bad_length (prims : EcdhPrimitivesM) (key : List Nat)
    (h : key.length ≠ 32) :
    ecdhNewPrivateKeyM prims ecdhX25519M key =
      .err "ecdh: X25519 private key must be 32 bytes" := by
  unfold ecdhNewPrivateKeyM
  simp [ecdhX25519M, h]

theorem ecdhNewPrivateKeyM_nist_ok (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hlen : key.length = ecdhNistFieldBytesM curve)
    (hvalid : ecdhCurveScalarValidM curve (Int.ofNat (ecdhBeNat key)) = true) :
    ecdhNewPrivateKeyM prims curve key =
      .ok { curve := curve, scalar := key,
            pub := { curve := curve,
                        raw := prims.nistBasePublic (ecdhNistParamsM curve)
                          (ecdhBeNat key) } } := by
  unfold ecdhNewPrivateKeyM
  have h0 : curve.id ≠ 0 := by omega
  have hlen' : ¬ key.length ≠ ecdhNistFieldBytesM curve := by omega
  simp [h0, hc, hlen']
  exact hvalid

theorem ecdhNewPrivateKeyM_nist_bad_length (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hlen : key.length ≠ ecdhNistFieldBytesM curve) :
    ecdhNewPrivateKeyM prims curve key =
      .err ("ecdh: " ++ ecdhCurveNameM curve ++ " private key must be " ++
        toString (ecdhNistFieldBytesM curve) ++ " bytes") := by
  unfold ecdhNewPrivateKeyM
  have h0 : curve.id ≠ 0 := by omega
  simp [h0, hc, hlen]

theorem ecdhNewPrivateKeyM_nist_out_of_range (prims : EcdhPrimitivesM)
    (curve : EcdhCurveM) (key : List Nat)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hlen : key.length = ecdhNistFieldBytesM curve)
    (hbad : ecdhCurveScalarValidM curve (Int.ofNat (ecdhBeNat key)) = false) :
    ecdhNewPrivateKeyM prims curve key =
      .err ("ecdh: " ++ ecdhCurveNameM curve ++ " private key out of range") := by
  unfold ecdhNewPrivateKeyM
  have h0 : curve.id ≠ 0 := by omega
  have hlen' : ¬ key.length ≠ ecdhNistFieldBytesM curve := by omega
  simp [h0, hc, hlen']
  exact hbad

theorem ecdhNewPrivateKeyM_nist_zero_rejected (prims : EcdhPrimitivesM)
    (curve : EcdhCurveM)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3) :
    ecdhNewPrivateKeyM prims curve (List.replicate (ecdhNistFieldBytesM curve) 0) =
      .err ("ecdh: " ++ ecdhCurveNameM curve ++ " private key out of range") := by
  apply ecdhNewPrivateKeyM_nist_out_of_range prims curve _ hc
  · simp [ecdhToBytesBE_length]
  · rw [ecdhBeNat_replicate_zero]
    exact ecdhCurveScalarValidM_zero curve

theorem ecdhNewPrivateKeyM_nist_n_rejected (prims : EcdhPrimitivesM)
    (curve : EcdhCurveM)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hn : (ecdhNistParamsM curve).n < 256 ^ ecdhNistFieldBytesM curve) :
    ecdhNewPrivateKeyM prims curve
        (ecdhToBytesBE (ecdhNistParamsM curve).n (ecdhNistFieldBytesM curve)) =
      .err ("ecdh: " ++ ecdhCurveNameM curve ++ " private key out of range") := by
  apply ecdhNewPrivateKeyM_nist_out_of_range prims curve _ hc
  · exact ecdhToBytesBE_length _ _
  · rw [ecdhBeNat_ecdhToBytesBE _ _ hn]
    exact ecdhCurveScalarValidM_n curve

theorem ecdhNewPrivateKeyM_nist_one_ok (prims : EcdhPrimitivesM)
    (curve : EcdhCurveM)
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hn1 : 1 < (ecdhNistParamsM curve).n)
    (hn2 : 1 < 256 ^ ecdhNistFieldBytesM curve) :
    ecdhNewPrivateKeyM prims curve (ecdhToBytesBE 1 (ecdhNistFieldBytesM curve)) =
      .ok { curve := curve, scalar := ecdhToBytesBE 1 (ecdhNistFieldBytesM curve),
            pub := { curve := curve,
                        raw := prims.nistBasePublic (ecdhNistParamsM curve) 1 } } := by
  have hlen : (ecdhToBytesBE 1 (ecdhNistFieldBytesM curve)).length =
      ecdhNistFieldBytesM curve := ecdhToBytesBE_length _ _
  have hvalid : ecdhCurveScalarValidM curve
      (Int.ofNat (ecdhBeNat (ecdhToBytesBE 1 (ecdhNistFieldBytesM curve)))) = true := by
    rw [ecdhBeNat_ecdhToBytesBE 1 _ hn2]
    exact ecdhCurveScalarValidM_one curve hn1
  have hok := ecdhNewPrivateKeyM_nist_ok prims curve
    (ecdhToBytesBE 1 (ecdhNistFieldBytesM curve)) hc hlen hvalid
  rw [ecdhBeNat_ecdhToBytesBE 1 _ hn2] at hok
  exact hok

theorem ecdhNewPrivateKeyM_unknown (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (key : List Nat)
    (h0 : curve.id ≠ 0) (h1 : curve.id ≠ 1) (h2 : curve.id ≠ 2) (h3 : curve.id ≠ 3) :
    ecdhNewPrivateKeyM prims curve key = .err "ecdh: unknown curve" := by
  unfold ecdhNewPrivateKeyM
  simp [h0, h1, h2, h3]

theorem ecdhNewPrivateKeyM_unknown_four (prims : EcdhPrimitivesM) (key : List Nat) :
    ecdhNewPrivateKeyM prims { id := 4 } key = .err "ecdh: unknown curve" := by
  apply ecdhNewPrivateKeyM_unknown <;> decide

/-! ### Key generation candidate masking and 32-attempt search -/

def ecdhTopMaskM (fieldBytes bits : Nat) : Nat :=
  2 ^ (8 - (fieldBytes * 8 - bits)) - 1

theorem ecdhTopMaskM_p256 :
    ecdhTopMaskM (ecdhNistFieldBytesM ecdhP256M) (ecdhNistParamsM ecdhP256M).bits = 255 := by
  decide

theorem ecdhTopMaskM_p384 :
    ecdhTopMaskM (ecdhNistFieldBytesM ecdhP384M) (ecdhNistParamsM ecdhP384M).bits = 255 := by
  decide

theorem ecdhTopMaskM_p521 :
    ecdhTopMaskM (ecdhNistFieldBytesM ecdhP521M) (ecdhNistParamsM ecdhP521M).bits = 1 := by
  decide

def ecdhMaskFirstByte (mask : Nat) (bs : List Nat) : List Nat :=
  match bs with
  | [] => []
  | b :: rest => ((b &&& 255) &&& mask) :: rest

theorem ecdhMaskFirstByte_nil (mask : Nat) : ecdhMaskFirstByte mask [] = [] := rfl

theorem ecdhMaskFirstByte_cons (mask b : Nat) (rest : List Nat) :
    ecdhMaskFirstByte mask (b :: rest) = ((b &&& 255) &&& mask) :: rest := rfl

theorem ecdhMaskFirstByte_length (mask : Nat) (bs : List Nat) :
    (ecdhMaskFirstByte mask bs).length = bs.length := by
  cases bs <;> rfl

theorem ecdhMaskFirstByte_bytes_ok (mask : Nat) (hmask : mask < 256) {bs : List Nat}
    (h : BytesOk bs) : BytesOk (ecdhMaskFirstByte mask bs) := by
  cases bs with
  | nil => exact BytesOk_nil
  | cons b rest =>
    rw [ecdhMaskFirstByte_cons]
    apply BytesOk_cons
    · exact Nat.lt_of_le_of_lt Nat.and_le_right hmask
    · exact (BytesOk_cons_iff.mp h).2

theorem and_one_lt_two (x : Nat) : x &&& 1 < 2 := by
  have h : (1 : Nat) = 2 ^ 1 - 1 := by decide
  rw [h, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (by decide)

theorem ecdhMaskFirstByte_p521_head_le_one (b : Nat) (rest : List Nat) :
    (((b &&& 255) &&& 1) ≤ 1) := by
  have h := and_one_lt_two (b &&& 255)
  omega

theorem ecdhMaskFirstByte_255_eq_self {bs : List Nat} (h : BytesOk bs) :
    ecdhMaskFirstByte 255 bs = bs := by
  cases bs with
  | nil => rfl
  | cons b rest =>
    rw [ecdhMaskFirstByte_cons]
    have hb : b < 256 := h b (by simp)
    have hb1 : b &&& 255 < 256 := and255_lt b
    rw [and255_eq_self_of_lt hb1, and255_eq_self_of_lt hb]

def ecdhNistCandidate (params : CurveParamsM) (fb : Nat) (raw : List Nat) : List Nat :=
  ecdhMaskFirstByte (ecdhTopMaskM fb params.bits) raw

theorem ecdhNistCandidate_p256_id (raw : List Nat) (h : BytesOk raw) :
    ecdhNistCandidate (ecdhNistParamsM ecdhP256M) (ecdhNistFieldBytesM ecdhP256M) raw = raw := by
  unfold ecdhNistCandidate
  rw [ecdhTopMaskM_p256]
  exact ecdhMaskFirstByte_255_eq_self h

theorem ecdhNistCandidate_p384_id (raw : List Nat) (h : BytesOk raw) :
    ecdhNistCandidate (ecdhNistParamsM ecdhP384M) (ecdhNistFieldBytesM ecdhP384M) raw = raw := by
  unfold ecdhNistCandidate
  rw [ecdhTopMaskM_p384]
  exact ecdhMaskFirstByte_255_eq_self h

theorem ecdhNistCandidate_p521 (raw : List Nat) :
    ecdhNistCandidate (ecdhNistParamsM ecdhP521M) (ecdhNistFieldBytesM ecdhP521M) raw =
      ecdhMaskFirstByte 1 raw := by
  unfold ecdhNistCandidate
  rw [ecdhTopMaskM_p521]

theorem ecdhNistCandidate_length (params : CurveParamsM) (fb : Nat) (raw : List Nat) :
    (ecdhNistCandidate params fb raw).length = raw.length := by
  unfold ecdhNistCandidate
  exact ecdhMaskFirstByte_length _ raw

theorem ecdhNistCandidate_bytes_ok (params : CurveParamsM) (fb : Nat)
    (hmask : ecdhTopMaskM fb params.bits < 256) {raw : List Nat}
    (h : BytesOk raw) : BytesOk (ecdhNistCandidate params fb raw) := by
  unfold ecdhNistCandidate
  exact ecdhMaskFirstByte_bytes_ok _ hmask h

theorem ecdhNistCandidate_p521_bytes_ok {raw : List Nat} (h : BytesOk raw) :
    BytesOk (ecdhNistCandidate (ecdhNistParamsM ecdhP521M)
      (ecdhNistFieldBytesM ecdhP521M) raw) := by
  apply ecdhNistCandidate_bytes_ok
  · rw [ecdhTopMaskM_p521]
    decide
  · exact h

theorem ecdhBeNat_p521_masked_lt {raw : List Nat} (h : BytesOk raw)
    (hlen : raw.length = 66) :
    ecdhBeNat (ecdhMaskFirstByte 1 raw) < 2 ^ 521 := by
  cases raw with
  | nil => simp at hlen
  | cons b rest =>
    rw [BytesOk_cons_iff] at h
    have hrestlen : rest.length = 65 := by simp at hlen; omega
    rw [ecdhMaskFirstByte_cons, ecdhBeNat_cons]
    have hhead_lt : ((b &&& 255) &&& 1) < 256 := by
      have hh := and_one_lt_two (b &&& 255)
      omega
    rw [and255_eq_self_of_lt hhead_lt, hrestlen]
    have hb : ((b &&& 255) &&& 1) ≤ 1 := ecdhMaskFirstByte_p521_head_le_one b rest
    have htail := ecdhBeNat_lt_pow h.2
    rw [hrestlen] at htail
    have hp256 : (256 : Nat) ^ 65 = 2 ^ 520 := by
      rw [show (256 : Nat) = 2 ^ 8 by decide]
      rw [← Nat.pow_mul 2 8 65]
    have hp521 : (2 : Nat) ^ 521 = 2 * 256 ^ 65 := by
      rw [hp256]
      rw [show (521 : Nat) = 520 + 1 by decide, Nat.pow_succ]
      rw [Nat.mul_comm]
    rw [hp521]
    have h1 : ((b &&& 255) &&& 1) * 256 ^ 65 ≤ 1 * 256 ^ 65 :=
      Nat.mul_le_mul_right _ hb
    rw [Nat.one_mul] at h1
    have h2 : ((b &&& 255) &&& 1) * 256 ^ 65 + ecdhBeNat rest <
        1 * 256 ^ 65 + 256 ^ 65 := by
      apply Nat.add_lt_add_of_le_of_lt
      · exact h1
      · exact htail
    rw [Nat.one_mul] at h2
    have h3 : (256 : Nat) ^ 65 + 256 ^ 65 = 2 * 256 ^ 65 := by omega
    rw [h3] at h2
    exact h2

def ecdhFindValid (pred : List Nat → Bool) : List (List Nat) → Option (List Nat)
  | [] => none
  | c :: cs => if pred c then some c else ecdhFindValid pred cs

theorem ecdhFindValid_nil (pred : List Nat → Bool) :
    ecdhFindValid pred [] = none := rfl

theorem ecdhFindValid_cons_pos (pred : List Nat → Bool) (c : List Nat)
    (cs : List (List Nat)) (h : pred c = true) :
    ecdhFindValid pred (c :: cs) = some c := by
  simp [ecdhFindValid, h]

theorem ecdhFindValid_cons_neg (pred : List Nat → Bool) (c : List Nat)
    (cs : List (List Nat)) (h : pred c = false) :
    ecdhFindValid pred (c :: cs) = ecdhFindValid pred cs := by
  simp [ecdhFindValid, h]

theorem ecdhFindValid_some_mem (pred : List Nat → Bool) :
    ∀ (cs : List (List Nat)) (c : List Nat),
      ecdhFindValid pred cs = some c → c ∈ cs ∧ pred c = true := by
  intro cs
  induction cs with
  | nil =>
    intro c h
    simp [ecdhFindValid] at h
  | cons x xs ih =>
    intro c h
    unfold ecdhFindValid at h
    by_cases hx : pred x = true
    · simp [hx] at h
      subst h
      exact ⟨by simp, hx⟩
    · have hxf : pred x = false := by
        cases hh : pred x <;> simp_all
      simp [hx] at h
      rcases ih c h with ⟨hmem, hp⟩
      exact ⟨by simp [hmem], hp⟩

theorem ecdhFindValid_none_all (pred : List Nat → Bool) :
    ∀ (cs : List (List Nat)), ecdhFindValid pred cs = none →
      ∀ c ∈ cs, pred c = false := by
  intro cs
  induction cs with
  | nil => intro _ c hc; simp at hc
  | cons x xs ih =>
    intro h c hc
    unfold ecdhFindValid at h
    by_cases hx : pred x = true
    · simp [hx] at h
    · have hxf : pred x = false := by
        cases hh : pred x <;> simp_all
      simp [hx] at h
      rw [List.mem_cons] at hc
      rcases hc with rfl | hc'
      · exact hxf
      · exact ih h c hc'

theorem ecdhFindValid_length_le (pred : List Nat → Bool) (cs : List (List Nat))
    (c : List Nat) (h : ecdhFindValid pred cs = some c) : c ∈ cs :=
  (ecdhFindValid_some_mem pred cs c h).1

def ecdhNistScalarValidPred (curve : EcdhCurveM) (c : List Nat) : Bool :=
  ecdhCurveScalarValidM curve (Int.ofNat (ecdhBeNat c))

def ecdhNistCandidates (curve : EcdhCurveM) (raws : List (List Nat)) : List (List Nat) :=
  (raws.take 32).map (ecdhNistCandidate (ecdhNistParamsM curve)
    (ecdhNistFieldBytesM curve))

def ecdhGenerateNistM (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (raws : List (List Nat)) : Res EcdhPrivateKeyM :=
  match ecdhFindValid (ecdhNistScalarValidPred curve) (ecdhNistCandidates curve raws) with
  | none => .err "ecdh: key generation failed"
  | some key => ecdhNewPrivateKeyM prims curve key

def ecdhGenerateKeyM (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (raws : List (List Nat)) : Res EcdhPrivateKeyM :=
  if curve.id = 0 then
    match raws with
    | raw :: _ => ecdhNewPrivateKeyM prims curve raw
    | [] => .err "ecdh: key generation failed"
  else if curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3 then
    ecdhGenerateNistM prims curve raws
  else
    .err "ecdh: unknown curve"

theorem ecdhGenerateNistM_none (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (raws : List (List Nat))
    (hnone : ecdhFindValid (ecdhNistScalarValidPred curve)
      (ecdhNistCandidates curve raws) = none) :
    ecdhGenerateNistM prims curve raws = .err "ecdh: key generation failed" := by
  unfold ecdhGenerateNistM
  rw [hnone]

theorem ecdhGenerateNistM_all_invalid (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (raws : List (List Nat))
    (hinv : ∀ c ∈ ecdhNistCandidates curve raws,
      ecdhCurveScalarValidM curve (Int.ofNat (ecdhBeNat c)) = false) :
    ecdhGenerateNistM prims curve raws = .err "ecdh: key generation failed" := by
  apply ecdhGenerateNistM_none
  cases hfind : ecdhFindValid (ecdhNistScalarValidPred curve)
      (ecdhNistCandidates curve raws) with
  | none => rfl
  | some c =>
    have hmem := (ecdhFindValid_some_mem _ _ c hfind)
    have hfalse := hinv c hmem.1
    have hpred : ecdhNistScalarValidPred curve c = true := hmem.2
    unfold ecdhNistScalarValidPred at hpred
    rw [hpred] at hfalse
    simp at hfalse

theorem ecdhGenerateNistM_first_valid (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (raw : List Nat) (rest : List (List Nat))
    (hc : curve.id = 1 ∨ curve.id = 2 ∨ curve.id = 3)
    (hrawlen : raw.length = ecdhNistFieldBytesM curve)
    (hvalid : ecdhCurveScalarValidM curve
      (Int.ofNat (ecdhBeNat (ecdhNistCandidate (ecdhNistParamsM curve)
        (ecdhNistFieldBytesM curve) raw))) = true) :
    ecdhGenerateNistM prims curve (raw :: rest) =
      .ok { curve := curve,
            scalar := ecdhNistCandidate (ecdhNistParamsM curve)
              (ecdhNistFieldBytesM curve) raw,
            pub := { curve := curve,
                        raw := prims.nistBasePublic (ecdhNistParamsM curve)
                          (ecdhBeNat (ecdhNistCandidate (ecdhNistParamsM curve)
                            (ecdhNistFieldBytesM curve) raw)) } } := by
  unfold ecdhGenerateNistM
  have hfind : ecdhFindValid (ecdhNistScalarValidPred curve)
      (ecdhNistCandidates curve (raw :: rest)) =
      some (ecdhNistCandidate (ecdhNistParamsM curve) (ecdhNistFieldBytesM curve) raw) := by
    unfold ecdhNistCandidates
    have htake : List.take 32 (raw :: rest) = raw :: List.take 31 rest := by
      simp
    rw [htake, List.map_cons]
    exact ecdhFindValid_cons_pos _ _ _ (by
      unfold ecdhNistScalarValidPred
      exact hvalid)
  rw [hfind]
  have hlen : (ecdhNistCandidate (ecdhNistParamsM curve) (ecdhNistFieldBytesM curve) raw).length =
      ecdhNistFieldBytesM curve := by
    rw [ecdhNistCandidate_length, hrawlen]
  exact ecdhNewPrivateKeyM_nist_ok prims curve _ hc hlen hvalid

def ecdhGenerateX25519M (prims : EcdhPrimitivesM) (raw : List Nat) : Res EcdhPrivateKeyM :=
  ecdhNewPrivateKeyM prims ecdhX25519M raw

theorem ecdhGenerateKeyM_x25519 (prims : EcdhPrimitivesM) (raw : List Nat)
    (rest : List (List Nat)) (h : raw.length = 32) :
    ecdhGenerateKeyM prims ecdhX25519M (raw :: rest) =
      .ok { curve := ecdhX25519M, scalar := raw,
            pub := { curve := ecdhX25519M, raw := prims.x25519Public raw } } := by
  unfold ecdhGenerateKeyM
  have hcond : ecdhX25519M.id = 0 := rfl
  rw [if_pos hcond]
  exact ecdhNewPrivateKeyM_x25519_ok prims raw h

theorem ecdhGenerateKeyM_x25519_bad (prims : EcdhPrimitivesM) (raw : List Nat)
    (rest : List (List Nat)) (h : raw.length ≠ 32) :
    ecdhGenerateKeyM prims ecdhX25519M (raw :: rest) =
      .err "ecdh: X25519 private key must be 32 bytes" := by
  unfold ecdhGenerateKeyM
  have hcond : ecdhX25519M.id = 0 := rfl
  rw [if_pos hcond]
  exact ecdhNewPrivateKeyM_x25519_bad_length prims raw h

theorem ecdhGenerateKeyM_unknown (prims : EcdhPrimitivesM) (curve : EcdhCurveM)
    (raws : List (List Nat))
    (h0 : curve.id ≠ 0) (h1 : curve.id ≠ 1) (h2 : curve.id ≠ 2) (h3 : curve.id ≠ 3) :
    ecdhGenerateKeyM prims curve raws = .err "ecdh: unknown curve" := by
  unfold ecdhGenerateKeyM
  simp [h0, h1, h2, h3]

/-! ### Accessors, equality, all-zero predicate -/

def ecdhPrivateKeyPublicM (key : EcdhPrivateKeyM) : EcdhPublicKeyM := key.pub
def ecdhPrivateKeyBytesM (key : EcdhPrivateKeyM) : List Nat := key.scalar
def ecdhPrivateKeyCurveM (key : EcdhPrivateKeyM) : EcdhCurveM := key.curve

def ecdhPrivateKeyEqualM (a b : EcdhPrivateKeyM) : Bool :=
  decide (a.curve.id = b.curve.id) && bytesEqual a.scalar b.scalar

def ecdhPublicKeyBytesM (key : EcdhPublicKeyM) : List Nat := key.raw
def ecdhPublicKeyCurveM (key : EcdhPublicKeyM) : EcdhCurveM := key.curve

def ecdhPublicKeyEqualM (a b : EcdhPublicKeyM) : Bool :=
  decide (a.curve.id = b.curve.id) && bytesEqual a.raw b.raw

theorem ecdhPrivateKeyPublicM_apply (k : EcdhPrivateKeyM) :
    ecdhPrivateKeyPublicM k = k.pub := rfl
theorem ecdhPrivateKeyBytesM_apply (k : EcdhPrivateKeyM) :
    ecdhPrivateKeyBytesM k = k.scalar := rfl
theorem ecdhPrivateKeyCurveM_apply (k : EcdhPrivateKeyM) :
    ecdhPrivateKeyCurveM k = k.curve := rfl
theorem ecdhPublicKeyBytesM_apply (k : EcdhPublicKeyM) :
    ecdhPublicKeyBytesM k = k.raw := rfl
theorem ecdhPublicKeyCurveM_apply (k : EcdhPublicKeyM) :
    ecdhPublicKeyCurveM k = k.curve := rfl

theorem ecdhPrivateKeyEqualM_eq_true_iff (a b : EcdhPrivateKeyM) :
    ecdhPrivateKeyEqualM a b = true ↔ a.curve.id = b.curve.id ∧ a.scalar = b.scalar := by
  unfold ecdhPrivateKeyEqualM
  rw [Bool.and_eq_true, decide_eq_true_eq, bytesEqual_eq_true_iff]

theorem ecdhPrivateKeyEqualM_refl (a : EcdhPrivateKeyM) :
    ecdhPrivateKeyEqualM a a = true := by
  rw [ecdhPrivateKeyEqualM_eq_true_iff]
  exact ⟨rfl, rfl⟩

theorem ecdhPrivateKeyEqualM_symm (a b : EcdhPrivateKeyM) :
    ecdhPrivateKeyEqualM a b = ecdhPrivateKeyEqualM b a := by
  have eqiff : ∀ x y : EcdhPrivateKeyM,
      ecdhPrivateKeyEqualM x y = true ↔ ecdhPrivateKeyEqualM y x = true := by
    intro x y
    rw [ecdhPrivateKeyEqualM_eq_true_iff, ecdhPrivateKeyEqualM_eq_true_iff]
    constructor
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
  cases h1 : ecdhPrivateKeyEqualM a b <;> cases h2 : ecdhPrivateKeyEqualM b a
  · rfl
  · exfalso
    have h : ecdhPrivateKeyEqualM a b = true := (eqiff b a).mp h2
    rw [h1] at h
    simp at h
  · exfalso
    have h : ecdhPrivateKeyEqualM b a = true := (eqiff a b).mp h1
    rw [h2] at h
    simp at h
  · rfl

theorem ecdhPrivateKeyEqualM_ignores_public (a b : EcdhPrivateKeyM)
    (hp : a.curve.id = b.curve.id) (hs : a.scalar = b.scalar) :
    ecdhPrivateKeyEqualM a b = true := by
  rw [ecdhPrivateKeyEqualM_eq_true_iff]
  exact ⟨hp, hs⟩

theorem ecdhPrivateKeyEqualM_diff_curve (a b : EcdhPrivateKeyM)
    (h : a.curve.id ≠ b.curve.id) : ecdhPrivateKeyEqualM a b = false := by
  cases hb : ecdhPrivateKeyEqualM a b
  · rfl
  · rw [ecdhPrivateKeyEqualM_eq_true_iff] at hb
    exact absurd hb.1 h

theorem ecdhPrivateKeyEqualM_diff_scalar (a b : EcdhPrivateKeyM)
    (h : a.scalar ≠ b.scalar) : ecdhPrivateKeyEqualM a b = false := by
  cases hb : ecdhPrivateKeyEqualM a b
  · rfl
  · rw [ecdhPrivateKeyEqualM_eq_true_iff] at hb
    exact absurd hb.2 h

theorem ecdhPublicKeyEqualM_eq_true_iff (a b : EcdhPublicKeyM) :
    ecdhPublicKeyEqualM a b = true ↔ a.curve.id = b.curve.id ∧ a.raw = b.raw := by
  unfold ecdhPublicKeyEqualM
  rw [Bool.and_eq_true, decide_eq_true_eq, bytesEqual_eq_true_iff]

theorem ecdhPublicKeyEqualM_refl (a : EcdhPublicKeyM) :
    ecdhPublicKeyEqualM a a = true := by
  rw [ecdhPublicKeyEqualM_eq_true_iff]
  exact ⟨rfl, rfl⟩

theorem ecdhPublicKeyEqualM_symm (a b : EcdhPublicKeyM) :
    ecdhPublicKeyEqualM a b = ecdhPublicKeyEqualM b a := by
  have eqiff : ∀ x y : EcdhPublicKeyM,
      ecdhPublicKeyEqualM x y = true ↔ ecdhPublicKeyEqualM y x = true := by
    intro x y
    rw [ecdhPublicKeyEqualM_eq_true_iff, ecdhPublicKeyEqualM_eq_true_iff]
    constructor
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
    · intro h; exact ⟨h.1.symm, h.2.symm⟩
  cases h1 : ecdhPublicKeyEqualM a b <;> cases h2 : ecdhPublicKeyEqualM b a
  · rfl
  · exfalso
    have h : ecdhPublicKeyEqualM a b = true := (eqiff b a).mp h2
    rw [h1] at h
    simp at h
  · exfalso
    have h : ecdhPublicKeyEqualM b a = true := (eqiff a b).mp h1
    rw [h2] at h
    simp at h
  · rfl

theorem ecdhPublicKeyEqualM_diff_curve (a b : EcdhPublicKeyM)
    (h : a.curve.id ≠ b.curve.id) : ecdhPublicKeyEqualM a b = false := by
  cases hb : ecdhPublicKeyEqualM a b
  · rfl
  · rw [ecdhPublicKeyEqualM_eq_true_iff] at hb
    exact absurd hb.1 h

theorem ecdhPublicKeyEqualM_diff_raw (a b : EcdhPublicKeyM)
    (h : a.raw ≠ b.raw) : ecdhPublicKeyEqualM a b = false := by
  cases hb : ecdhPublicKeyEqualM a b
  · rfl
  · rw [ecdhPublicKeyEqualM_eq_true_iff] at hb
    exact absurd hb.2 h

def ecdhAllZeroM : List Nat → Bool
  | [] => true
  | b :: rest => decide ((b &&& 255) = 0) && ecdhAllZeroM rest

theorem ecdhAllZeroM_nil : ecdhAllZeroM [] = true := rfl

theorem ecdhAllZeroM_cons (b : Nat) (rest : List Nat) :
    ecdhAllZeroM (b :: rest) = true ↔ (b &&& 255 = 0 ∧ ecdhAllZeroM rest = true) := by
  have hdef : ecdhAllZeroM (b :: rest) =
      (decide (b &&& 255 = 0) && ecdhAllZeroM rest) := rfl
  rw [hdef, Bool.and_eq_true, decide_eq_true_eq]

theorem ecdhAllZeroM_eq_true_iff (bs : List Nat) :
    ecdhAllZeroM bs = true ↔ ∀ b ∈ bs, b &&& 255 = 0 := by
  induction bs with
  | nil =>
    constructor
    · intro _ b hb; simp at hb
    · intro _; rfl
  | cons x xs ih =>
    rw [ecdhAllZeroM_cons]
    constructor
    · intro h b hb
      rw [List.mem_cons] at hb
      rcases hb with rfl | hb
      · exact h.1
      · exact (ih.mp h.2) b hb
    · intro h
      constructor
      · exact h x (by simp)
      · exact ih.mpr (fun b hb => h b (by simp [hb]))

theorem ecdhAllZeroM_eq_false_iff (bs : List Nat) :
    ecdhAllZeroM bs = false ↔ ∃ b ∈ bs, b &&& 255 ≠ 0 := by
  constructor
  · intro hf
    by_cases hex : ∃ b ∈ bs, b &&& 255 ≠ 0
    · exact hex
    · exfalso
      have ht : ecdhAllZeroM bs = true := (ecdhAllZeroM_eq_true_iff bs).mpr (fun b hb => by
        by_cases hz : b &&& 255 = 0
        · exact hz
        · exact absurd ⟨b, hb, hz⟩ hex)
      rw [ht] at hf
      simp at hf
  · intro ⟨b, hb, hne⟩
    cases h : ecdhAllZeroM bs
    · rfl
    · have hall := (ecdhAllZeroM_eq_true_iff bs).mp h
      exact absurd (hall b hb) hne

theorem ecdhAllZeroM_bytes_ok_iff {bs : List Nat} (h : BytesOk bs) :
    ecdhAllZeroM bs = true ↔ ∀ b ∈ bs, b = 0 := by
  rw [ecdhAllZeroM_eq_true_iff]
  constructor
  · intro hm b hb
    have hz := hm b hb
    rw [and255_eq_self_of_lt (h b hb)] at hz
    exact hz
  · intro hz b hb
    rw [hz b hb]
    rfl

theorem ecdhAllZeroM_replicate_zero (n : Nat) :
    ecdhAllZeroM (List.replicate n 0) = true := by
  rw [ecdhAllZeroM_eq_true_iff]
  intro b hb
  rw [List.mem_replicate] at hb
  rcases hb with ⟨_, rfl⟩
  rfl

theorem ecdhAllZeroM_replicate_nonzero {n : Nat} (hn : 0 < n) :
    ecdhAllZeroM (List.replicate n 1) = false := by
  apply (ecdhAllZeroM_eq_false_iff _).mpr
  refine ⟨1, ?_, by decide⟩
  rw [List.mem_replicate]
  exact ⟨Nat.pos_iff_ne_zero.mp hn, rfl⟩

theorem ecdhAllZeroM_masks_byte (b : Nat) :
    ecdhAllZeroM [b] = ecdhAllZeroM [b &&& 255] := by
  have h : (b &&& 255) &&& 255 = b &&& 255 := and255_eq_self_of_lt (and255_lt b)
  simp [ecdhAllZeroM, h]

theorem ecdhAllZeroM_single_zero : ecdhAllZeroM [0] = true := rfl
theorem ecdhAllZeroM_single_255 : ecdhAllZeroM [255] = false := rfl
theorem ecdhAllZeroM_single_256_masked : ecdhAllZeroM [256] = true := rfl
theorem ecdhAllZeroM_single_one : ecdhAllZeroM [1] = false := rfl

theorem ecdhAllZeroM_append (a b : List Nat) :
    ecdhAllZeroM (a ++ b) = true ↔ ecdhAllZeroM a = true ∧ ecdhAllZeroM b = true := by
  rw [ecdhAllZeroM_eq_true_iff, ecdhAllZeroM_eq_true_iff, ecdhAllZeroM_eq_true_iff]
  constructor
  · intro h
    constructor
    · intro x hx; exact h x (by simp [hx])
    · intro x hx; exact h x (by simp [hx])
  · intro h x hx
    rw [List.mem_append] at hx
    rcases hx with hx | hx
    · exact h.1 x hx
    · exact h.2 x hx

theorem ecdhAllZeroM_length32_reject (b : Nat) (rest : List Nat)
    (hb : b &&& 255 ≠ 0) : ecdhAllZeroM (b :: rest) = false := by
  apply (ecdhAllZeroM_eq_false_iff _).mpr
  exact ⟨b, by simp, hb⟩

/-! ### ECDH operation dispatch and rejection gates -/

def ecdhEcdhM (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM) : Res (List Nat) :=
  if priv.curve.id ≠ peer.curve.id then
    .err "ecdh: mismatched curves"
  else if priv.curve.id = 0 then
    match prims.x25519Shared priv.scalar peer.raw with
    | .err e => .err e
    | .ok secret =>
      if ecdhAllZeroM secret then .err "ecdh: low order X25519 point"
      else .ok secret
  else if priv.curve.id = 1 ∨ priv.curve.id = 2 ∨ priv.curve.id = 3 then
    let params := ecdhNistParamsM priv.curve
    let fb := ecdhNistFieldBytesM priv.curve
    if !(ecdhNistPointOk params fb peer.raw) then
      .err ("ecdh: invalid " ++ ecdhCurveNameM priv.curve ++ " public key")
    else
      let scalar := ecdhBeNat (priv.scalar.take fb)
      match prims.nistScalarMultX params scalar
          (ecdhNistPointX fb peer.raw) (ecdhNistPointY fb peer.raw) with
      | .err e => .err e
      | .ok none => .err ("ecdh: " ++ ecdhCurveNameM priv.curve ++ " point at infinity")
      | .ok (some x) => .ok (ecdhToBytesBE x fb)
  else
    .err "ecdh: unknown curve"

theorem ecdhEcdhM_mismatch (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM) (h : priv.curve.id ≠ peer.curve.id) :
    ecdhEcdhM prims priv peer = .err "ecdh: mismatched curves" := by
  unfold ecdhEcdhM
  simp [h]

theorem ecdhEcdhM_x25519_shared_err (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM) (hcid : priv.curve.id = 0) (hpeer : peer.curve.id = 0)
    (e : String) (hshared : prims.x25519Shared priv.scalar peer.raw = .err e) :
    ecdhEcdhM prims priv peer = .err e := by
  unfold ecdhEcdhM
  simp [hcid, hpeer, hshared]

theorem ecdhEcdhM_x25519_all_zero (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM) (hcid : priv.curve.id = 0) (hpeer : peer.curve.id = 0)
    (secret : List Nat)
    (hshared : prims.x25519Shared priv.scalar peer.raw = .ok secret)
    (hz : ecdhAllZeroM secret = true) :
    ecdhEcdhM prims priv peer = .err "ecdh: low order X25519 point" := by
  unfold ecdhEcdhM
  simp [hcid, hpeer, hshared, hz]

theorem ecdhEcdhM_x25519_ok (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM) (hcid : priv.curve.id = 0) (hpeer : peer.curve.id = 0)
    (secret : List Nat)
    (hshared : prims.x25519Shared priv.scalar peer.raw = .ok secret)
    (hz : ecdhAllZeroM secret = false) :
    ecdhEcdhM prims priv peer = .ok secret := by
  unfold ecdhEcdhM
  simp [hcid, hpeer, hshared, hz]

theorem ecdhEcdhM_x25519_length (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM) (hcid : priv.curve.id = 0) (hpeer : peer.curve.id = 0)
    (secret : List Nat)
    (hshared : prims.x25519Shared priv.scalar peer.raw = .ok secret)
    (hz : ecdhAllZeroM secret = false)
    (hlen : secret.length = 32) :
    ∃ out, ecdhEcdhM prims priv peer = .ok out ∧ out.length = 32 :=
  ⟨secret, ecdhEcdhM_x25519_ok prims priv peer hcid hpeer secret hshared hz, hlen⟩

theorem ecdhEcdhM_x25519_low_order_point (prims : EcdhPrimitivesM)
    (priv : EcdhPrivateKeyM) (peer : EcdhPublicKeyM)
    (hcid : priv.curve.id = 0) (hpeer : peer.curve.id = 0)
    (hshared : prims.x25519Shared priv.scalar peer.raw = .ok (List.replicate 32 0)) :
    ecdhEcdhM prims priv peer = .err "ecdh: low order X25519 point" := by
  apply ecdhEcdhM_x25519_all_zero prims priv peer hcid hpeer (List.replicate 32 0) hshared
  exact ecdhAllZeroM_replicate_zero 32

theorem ecdhEcdhM_nist_invalid_peer (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM)
    (hc : priv.curve.id = 1 ∨ priv.curve.id = 2 ∨ priv.curve.id = 3)
    (heq : priv.curve.id = peer.curve.id)
    (hgate : ecdhNistPointOk (ecdhNistParamsM priv.curve)
      (ecdhNistFieldBytesM priv.curve) peer.raw = false) :
    ecdhEcdhM prims priv peer =
      .err ("ecdh: invalid " ++ ecdhCurveNameM priv.curve ++ " public key") := by
  unfold ecdhEcdhM
  have h0 : priv.curve.id ≠ 0 := by omega
  have hm : ¬ priv.curve.id ≠ peer.curve.id := by simp [heq]
  simp [hm, h0, hc, hgate]

theorem ecdhEcdhM_nist_mul_err (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM)
    (hc : priv.curve.id = 1 ∨ priv.curve.id = 2 ∨ priv.curve.id = 3)
    (heq : priv.curve.id = peer.curve.id)
    (hgate : ecdhNistPointOk (ecdhNistParamsM priv.curve)
      (ecdhNistFieldBytesM priv.curve) peer.raw = true)
    (e : String)
    (hmul : prims.nistScalarMultX (ecdhNistParamsM priv.curve)
      (ecdhBeNat (priv.scalar.take (ecdhNistFieldBytesM priv.curve)))
      (ecdhNistPointX (ecdhNistFieldBytesM priv.curve) peer.raw)
      (ecdhNistPointY (ecdhNistFieldBytesM priv.curve) peer.raw) = .err e) :
    ecdhEcdhM prims priv peer = .err e := by
  unfold ecdhEcdhM
  have h0 : priv.curve.id ≠ 0 := by omega
  have hm : ¬ priv.curve.id ≠ peer.curve.id := by simp [heq]
  simp [hm, h0, hc, hgate, hmul]

theorem ecdhEcdhM_nist_identity (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM)
    (hc : priv.curve.id = 1 ∨ priv.curve.id = 2 ∨ priv.curve.id = 3)
    (heq : priv.curve.id = peer.curve.id)
    (hgate : ecdhNistPointOk (ecdhNistParamsM priv.curve)
      (ecdhNistFieldBytesM priv.curve) peer.raw = true)
    (hmul : prims.nistScalarMultX (ecdhNistParamsM priv.curve)
      (ecdhBeNat (priv.scalar.take (ecdhNistFieldBytesM priv.curve)))
      (ecdhNistPointX (ecdhNistFieldBytesM priv.curve) peer.raw)
      (ecdhNistPointY (ecdhNistFieldBytesM priv.curve) peer.raw) = .ok none) :
    ecdhEcdhM prims priv peer =
      .err ("ecdh: " ++ ecdhCurveNameM priv.curve ++ " point at infinity") := by
  unfold ecdhEcdhM
  have h0 : priv.curve.id ≠ 0 := by omega
  have hm : ¬ priv.curve.id ≠ peer.curve.id := by simp [heq]
  simp [hm, h0, hc, hgate, hmul]

theorem ecdhEcdhM_nist_ok (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM)
    (hc : priv.curve.id = 1 ∨ priv.curve.id = 2 ∨ priv.curve.id = 3)
    (heq : priv.curve.id = peer.curve.id)
    (hgate : ecdhNistPointOk (ecdhNistParamsM priv.curve)
      (ecdhNistFieldBytesM priv.curve) peer.raw = true)
    (x : Nat)
    (hmul : prims.nistScalarMultX (ecdhNistParamsM priv.curve)
      (ecdhBeNat (priv.scalar.take (ecdhNistFieldBytesM priv.curve)))
      (ecdhNistPointX (ecdhNistFieldBytesM priv.curve) peer.raw)
      (ecdhNistPointY (ecdhNistFieldBytesM priv.curve) peer.raw) = .ok (some x)) :
    ecdhEcdhM prims priv peer = .ok (ecdhToBytesBE x (ecdhNistFieldBytesM priv.curve)) := by
  unfold ecdhEcdhM
  have h0 : priv.curve.id ≠ 0 := by omega
  have hm : ¬ priv.curve.id ≠ peer.curve.id := by simp [heq]
  simp [hm, h0, hc, hgate, hmul]

theorem ecdhEcdhM_nist_ok_length (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM)
    (hc : priv.curve.id = 1 ∨ priv.curve.id = 2 ∨ priv.curve.id = 3)
    (heq : priv.curve.id = peer.curve.id)
    (hgate : ecdhNistPointOk (ecdhNistParamsM priv.curve)
      (ecdhNistFieldBytesM priv.curve) peer.raw = true)
    (x : Nat)
    (hmul : prims.nistScalarMultX (ecdhNistParamsM priv.curve)
      (ecdhBeNat (priv.scalar.take (ecdhNistFieldBytesM priv.curve)))
      (ecdhNistPointX (ecdhNistFieldBytesM priv.curve) peer.raw)
      (ecdhNistPointY (ecdhNistFieldBytesM priv.curve) peer.raw) = .ok (some x)) :
    ∃ out, ecdhEcdhM prims priv peer = .ok out ∧
      out.length = ecdhNistFieldBytesM priv.curve ∧ BytesOk out := by
  refine ⟨ecdhToBytesBE x (ecdhNistFieldBytesM priv.curve),
    ecdhEcdhM_nist_ok prims priv peer hc heq hgate x hmul, ?_, ?_⟩
  · exact ecdhToBytesBE_length x _
  · exact ecdhToBytesBE_bytes x _

theorem ecdhEcdhM_unknown (prims : EcdhPrimitivesM) (priv : EcdhPrivateKeyM)
    (peer : EcdhPublicKeyM) (heq : priv.curve.id = peer.curve.id)
    (h0 : priv.curve.id ≠ 0) (h1 : priv.curve.id ≠ 1)
    (h2 : priv.curve.id ≠ 2) (h3 : priv.curve.id ≠ 3) :
    ecdhEcdhM prims priv peer = .err "ecdh: unknown curve" := by
  unfold ecdhEcdhM
  have hm : ¬ priv.curve.id ≠ peer.curve.id := by simp [heq]
  simp [hm, h0, h1, h2, h3]

/-! ## 2. Encoding marshaler interfaces (`stdlib/core/encoding/encx.x`) -/

structure BinaryMarshalerM where
  marshal : Unit → Res (List Nat)

structure BinaryUnmarshalerM where
  unmarshal : List Nat → Res Unit

structure BinaryAppenderM where
  append : List Nat → Res (List Nat)

structure TextMarshalerM where
  marshal : Unit → Res String

structure TextUnmarshalerM where
  unmarshal : String → Res Unit

structure TextAppenderM where
  append : List Nat → Res (List Nat)

/-- Fixed source: the JSON marshaler callback has shape `Result<string, Error>`,
matching the text/XML marshalers; it no longer nests an extra `Error` inside an
`ok` string pair. -/
structure JSONMarshalerM where
  marshal : Unit → Res String

structure JSONMarshalerToM where
  marshal : Unit → Res String

structure JSONUnmarshalerM where
  unmarshal : String → Res Unit

structure JSONUnmarshalerFromM where
  unmarshal : String → Res Unit

structure XMLMarshalerM where
  marshal : Unit → Res String

structure XMLUnmarshalerM where
  unmarshal : String → Res Unit

def encxBinaryMarshalerMarshal (m : BinaryMarshalerM) : Res (List Nat) := m.marshal ()
def encxBinaryUnmarshalerUnmarshal (m : BinaryUnmarshalerM) (data : List Nat) : Res Unit :=
  m.unmarshal data
def encxBinaryAppenderAppend (m : BinaryAppenderM) (pre : List Nat) : Res (List Nat) :=
  m.append pre
def encxTextMarshalerMarshal (m : TextMarshalerM) : Res String := m.marshal ()
def encxTextUnmarshalerUnmarshal (m : TextUnmarshalerM) (text : String) : Res Unit :=
  m.unmarshal text
def encxTextAppenderAppend (m : TextAppenderM) (pre : List Nat) : Res (List Nat) :=
  m.append pre
def encxJsonMarshalerMarshal (m : JSONMarshalerM) : Res String := m.marshal ()
def encxJsonMarshalerToMarshal (m : JSONMarshalerToM) : Res String := m.marshal ()
def encxJsonUnmarshalerUnmarshal (m : JSONUnmarshalerM) (text : String) : Res Unit :=
  m.unmarshal text
def encxJsonUnmarshalerFromUnmarshal (m : JSONUnmarshalerFromM) (text : String) : Res Unit :=
  m.unmarshal text

def encxMarshalerNew (f : Unit → Res (List Nat)) : BinaryMarshalerM := ⟨f⟩
def encxUnmarshalerNew (f : List Nat → Res Unit) : BinaryUnmarshalerM := ⟨f⟩
def encxMarshalerDummy : BinaryMarshalerM := ⟨fun _ => .ok []⟩
def encxJsonDummy : JSONMarshalerM := ⟨fun _ => .ok "null"⟩

theorem encxBinaryMarshalerMarshal_apply (m : BinaryMarshalerM) :
    encxBinaryMarshalerMarshal m = m.marshal () := rfl
theorem encxBinaryUnmarshalerUnmarshal_apply (m : BinaryUnmarshalerM) (d : List Nat) :
    encxBinaryUnmarshalerUnmarshal m d = m.unmarshal d := rfl
theorem encxBinaryAppenderAppend_apply (m : BinaryAppenderM) (p : List Nat) :
    encxBinaryAppenderAppend m p = m.append p := rfl
theorem encxTextMarshalerMarshal_apply (m : TextMarshalerM) :
    encxTextMarshalerMarshal m = m.marshal () := rfl
theorem encxTextUnmarshalerUnmarshal_apply (m : TextUnmarshalerM) (t : String) :
    encxTextUnmarshalerUnmarshal m t = m.unmarshal t := rfl
theorem encxTextAppenderAppend_apply (m : TextAppenderM) (p : List Nat) :
    encxTextAppenderAppend m p = m.append p := rfl
theorem encxJsonMarshalerMarshal_apply (m : JSONMarshalerM) :
    encxJsonMarshalerMarshal m = m.marshal () := rfl
theorem encxJsonMarshalerToMarshal_apply (m : JSONMarshalerToM) :
    encxJsonMarshalerToMarshal m = m.marshal () := rfl
theorem encxJsonUnmarshalerUnmarshal_apply (m : JSONUnmarshalerM) (t : String) :
    encxJsonUnmarshalerUnmarshal m t = m.unmarshal t := rfl
theorem encxJsonUnmarshalerFromUnmarshal_apply (m : JSONUnmarshalerFromM) (t : String) :
    encxJsonUnmarshalerFromUnmarshal m t = m.unmarshal t := rfl

theorem encxBinaryMarshalerMarshal_err (msg : String) (f : Unit → Res (List Nat))
    (h : f () = .err msg) : encxBinaryMarshalerMarshal ⟨f⟩ = .err msg := h
theorem encxBinaryUnmarshalerUnmarshal_err (msg : String) (f : List Nat → Res Unit)
    (d : List Nat) (h : f d = .err msg) :
    encxBinaryUnmarshalerUnmarshal ⟨f⟩ d = .err msg := h
theorem encxBinaryAppenderAppend_err (msg : String) (f : List Nat → Res (List Nat))
    (p : List Nat) (h : f p = .err msg) :
    encxBinaryAppenderAppend ⟨f⟩ p = .err msg := h
theorem encxTextMarshalerMarshal_err (msg : String) (f : Unit → Res String)
    (h : f () = .err msg) : encxTextMarshalerMarshal ⟨f⟩ = .err msg := h
theorem encxTextUnmarshalerUnmarshal_err (msg : String) (f : String → Res Unit)
    (t : String) (h : f t = .err msg) :
    encxTextUnmarshalerUnmarshal ⟨f⟩ t = .err msg := h
theorem encxTextAppenderAppend_err (msg : String) (f : List Nat → Res (List Nat))
    (p : List Nat) (h : f p = .err msg) :
    encxTextAppenderAppend ⟨f⟩ p = .err msg := h
theorem encxJsonMarshalerMarshal_err (msg : String) (f : Unit → Res String)
    (h : f () = .err msg) : encxJsonMarshalerMarshal ⟨f⟩ = .err msg := h
theorem encxJsonMarshalerToMarshal_err (msg : String) (f : Unit → Res String)
    (h : f () = .err msg) : encxJsonMarshalerToMarshal ⟨f⟩ = .err msg := h
theorem encxJsonUnmarshalerUnmarshal_err (msg : String) (f : String → Res Unit)
    (t : String) (h : f t = .err msg) :
    encxJsonUnmarshalerUnmarshal ⟨f⟩ t = .err msg := h
theorem encxJsonUnmarshalerFromUnmarshal_err (msg : String)
    (f : String → Res Unit) (t : String) (h : f t = .err msg) :
    encxJsonUnmarshalerFromUnmarshal ⟨f⟩ t = .err msg := h

theorem encxMarshalerNew_apply (f : Unit → Res (List Nat)) :
    (encxMarshalerNew f).marshal = f := rfl
theorem encxUnmarshalerNew_apply (f : List Nat → Res Unit) :
    (encxUnmarshalerNew f).unmarshal = f := rfl
theorem encxMarshalerNew_marshal (f : Unit → Res (List Nat)) :
    encxBinaryMarshalerMarshal (encxMarshalerNew f) = f () := rfl
theorem encxUnmarshalerNew_unmarshal (f : List Nat → Res Unit) (d : List Nat) :
    encxBinaryUnmarshalerUnmarshal (encxUnmarshalerNew f) d = f d := rfl
theorem encxMarshalerNew_marshal_ok (f : Unit → Res (List Nat)) (d : List Nat)
    (h : f () = .ok d) :
    encxBinaryMarshalerMarshal (encxMarshalerNew f) = .ok d := h
theorem encxMarshalerNew_marshal_err (f : Unit → Res (List Nat)) (msg : String)
    (h : f () = .err msg) :
    encxBinaryMarshalerMarshal (encxMarshalerNew f) = .err msg := h
theorem encxUnmarshalerNew_unmarshal_ok (f : List Nat → Res Unit) (d : List Nat)
    (h : f d = .ok ()) :
    encxBinaryUnmarshalerUnmarshal (encxUnmarshalerNew f) d = .ok () := h
theorem encxUnmarshalerNew_unmarshal_err (f : List Nat → Res Unit) (d : List Nat)
    (msg : String) (h : f d = .err msg) :
    encxBinaryUnmarshalerUnmarshal (encxUnmarshalerNew f) d = .err msg := h

theorem encxBinaryMarshalerMarshal_dummy :
    encxBinaryMarshalerMarshal encxMarshalerDummy = .ok [] := rfl
theorem encxMarshalerDummy_length :
    match encxBinaryMarshalerMarshal encxMarshalerDummy with
    | .ok d => d.length = 0
    | .err _ => False := by
  rw [encxBinaryMarshalerMarshal_dummy]
  rfl
theorem encxMarshalerDummy_not_err :
    (encxBinaryMarshalerMarshal encxMarshalerDummy).isErrB = false := rfl

theorem encxJsonDummy_marshal :
    encxJsonMarshalerMarshal encxJsonDummy = .ok "null" := rfl
theorem encxJsonDummy_not_err :
    (encxJsonMarshalerMarshal encxJsonDummy).isErrB = false := rfl
theorem encxJsonDummy_string_length : "null".length = 4 := rfl
theorem encxJsonDummy_value :
    match encxJsonMarshalerMarshal encxJsonDummy with
    | .ok s => s = "null"
    | .err _ => False := by
  rw [encxJsonDummy_marshal]

def encxTestAppend (pre : List Nat) : Res (List Nat) := .ok (pre ++ [9])

theorem encxBinaryAppenderAppend_vector (p : List Nat) :
    encxBinaryAppenderAppend ⟨encxTestAppend⟩ p = .ok (p ++ [9]) := rfl
theorem encxBinaryAppenderAppend_vector_length (p : List Nat) :
    p.length < (match encxBinaryAppenderAppend ⟨encxTestAppend⟩ p with
      | .ok d => d.length | .err _ => 0) := by
  have h : (match encxBinaryAppenderAppend ⟨encxTestAppend⟩ p with
      | .ok d => d.length | .err _ => 0) = p.length + 1 := by
    simp [encxBinaryAppenderAppend, encxTestAppend, List.length_append]
  rw [h]
  omega

theorem encxTextAppenderAppend_vector (p : List Nat) :
    encxTextAppenderAppend ⟨encxTestAppend⟩ p = .ok (p ++ [9]) := rfl

theorem encxXmlMarshaler_field (f : Unit → Res String) :
    (XMLMarshalerM.mk f).marshal = f := rfl
theorem encxXmlUnmarshaler_field (f : String → Res Unit) :
    (XMLUnmarshalerM.mk f).unmarshal = f := rfl

/-! ## 3. Go crypto constants and wrappers (`stdlib/ext/crypto/gocryptox.x`) -/

abbrev GoCryptoHashM := Int

def GOCRYPTOX_MD4 : Int := 1
def GOCRYPTOX_MD5 : Int := 2
def GOCRYPTOX_SHA1 : Int := 3
def GOCRYPTOX_SHA224 : Int := 4
def GOCRYPTOX_SHA256 : Int := 5
def GOCRYPTOX_SHA384 : Int := 6
def GOCRYPTOX_SHA512 : Int := 7
def GOCRYPTOX_MD5SHA1 : Int := 8
def GOCRYPTOX_RIPEMD160 : Int := 9
def GOCRYPTOX_SHA3_224 : Int := 10
def GOCRYPTOX_SHA3_256 : Int := 11
def GOCRYPTOX_SHA3_384 : Int := 12
def GOCRYPTOX_SHA3_512 : Int := 13
def GOCRYPTOX_SHA512_224 : Int := 14
def GOCRYPTOX_SHA512_256 : Int := 15
def GOCRYPTOX_BLAKE2S_256 : Int := 16
def GOCRYPTOX_BLAKE2B_256 : Int := 17
def GOCRYPTOX_BLAKE2B_384 : Int := 18
def GOCRYPTOX_BLAKE2B_512 : Int := 19
def GOCRYPTOX_MLDSAMU : Int := 20

def gocryptoxHashConstants : List Int :=
  [GOCRYPTOX_MD4, GOCRYPTOX_MD5, GOCRYPTOX_SHA1, GOCRYPTOX_SHA224,
   GOCRYPTOX_SHA256, GOCRYPTOX_SHA384, GOCRYPTOX_SHA512, GOCRYPTOX_MD5SHA1,
   GOCRYPTOX_RIPEMD160, GOCRYPTOX_SHA3_224, GOCRYPTOX_SHA3_256,
   GOCRYPTOX_SHA3_384, GOCRYPTOX_SHA3_512, GOCRYPTOX_SHA512_224,
   GOCRYPTOX_SHA512_256, GOCRYPTOX_BLAKE2S_256, GOCRYPTOX_BLAKE2B_256,
   GOCRYPTOX_BLAKE2B_384, GOCRYPTOX_BLAKE2B_512, GOCRYPTOX_MLDSAMU]

theorem gocryptoxHashConstants_eq :
    gocryptoxHashConstants = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20] := rfl
theorem gocryptoxHashConstants_length : gocryptoxHashConstants.length = 20 := rfl
theorem GOCRYPTOX_MD4_value : GOCRYPTOX_MD4 = 1 := rfl
theorem GOCRYPTOX_MD5_value : GOCRYPTOX_MD5 = 2 := rfl
theorem GOCRYPTOX_SHA1_value : GOCRYPTOX_SHA1 = 3 := rfl
theorem GOCRYPTOX_SHA256_value : GOCRYPTOX_SHA256 = 5 := rfl
theorem GOCRYPTOX_MD5SHA1_value : GOCRYPTOX_MD5SHA1 = 8 := rfl
theorem GOCRYPTOX_SHA3_256_value : GOCRYPTOX_SHA3_256 = 11 := rfl
theorem GOCRYPTOX_SHA512_256_value : GOCRYPTOX_SHA512_256 = 15 := rfl
theorem GOCRYPTOX_BLAKE2B_512_value : GOCRYPTOX_BLAKE2B_512 = 19 := rfl
theorem GOCRYPTOX_MLDSAMU_value : GOCRYPTOX_MLDSAMU = 20 := rfl

def gocryptoxHashSize (h : Int) : Nat :=
  if h = 1 then 16
  else if h = 2 then 16
  else if h = 3 then 20
  else if h = 4 then 28
  else if h = 5 then 32
  else if h = 6 then 48
  else if h = 7 then 64
  else if h = 8 then 36
  else if h = 9 then 20
  else if h = 10 then 28
  else if h = 11 then 32
  else if h = 12 then 48
  else if h = 13 then 64
  else if h = 14 then 28
  else if h = 15 then 32
  else if h = 16 then 32
  else if h = 17 then 32
  else if h = 18 then 48
  else if h = 19 then 64
  else if h = 20 then 64
  else 0

theorem gocryptoxHashSize_1 : gocryptoxHashSize 1 = 16 := rfl
theorem gocryptoxHashSize_2 : gocryptoxHashSize 2 = 16 := rfl
theorem gocryptoxHashSize_3 : gocryptoxHashSize 3 = 20 := rfl
theorem gocryptoxHashSize_4 : gocryptoxHashSize 4 = 28 := rfl
theorem gocryptoxHashSize_5 : gocryptoxHashSize 5 = 32 := rfl
theorem gocryptoxHashSize_6 : gocryptoxHashSize 6 = 48 := rfl
theorem gocryptoxHashSize_7 : gocryptoxHashSize 7 = 64 := rfl
theorem gocryptoxHashSize_8 : gocryptoxHashSize 8 = 36 := rfl
theorem gocryptoxHashSize_9 : gocryptoxHashSize 9 = 20 := rfl
theorem gocryptoxHashSize_10 : gocryptoxHashSize 10 = 28 := rfl
theorem gocryptoxHashSize_11 : gocryptoxHashSize 11 = 32 := rfl
theorem gocryptoxHashSize_12 : gocryptoxHashSize 12 = 48 := rfl
theorem gocryptoxHashSize_13 : gocryptoxHashSize 13 = 64 := rfl
theorem gocryptoxHashSize_14 : gocryptoxHashSize 14 = 28 := rfl
theorem gocryptoxHashSize_15 : gocryptoxHashSize 15 = 32 := rfl
theorem gocryptoxHashSize_16 : gocryptoxHashSize 16 = 32 := rfl
theorem gocryptoxHashSize_17 : gocryptoxHashSize 17 = 32 := rfl
theorem gocryptoxHashSize_18 : gocryptoxHashSize 18 = 48 := rfl
theorem gocryptoxHashSize_19 : gocryptoxHashSize 19 = 64 := rfl
theorem gocryptoxHashSize_20 : gocryptoxHashSize 20 = 64 := rfl
theorem gocryptoxHashSize_0 : gocryptoxHashSize 0 = 0 := rfl
theorem gocryptoxHashSize_21 : gocryptoxHashSize 21 = 0 := rfl
theorem gocryptoxHashSize_neg : gocryptoxHashSize (-7) = 0 := rfl

def gocryptoxHashString (h : Int) : String :=
  if h = 1 then "MD4"
  else if h = 2 then "MD5"
  else if h = 3 then "SHA-1"
  else if h = 4 then "SHA-224"
  else if h = 5 then "SHA-256"
  else if h = 6 then "SHA-384"
  else if h = 7 then "SHA-512"
  else if h = 8 then "MD5+SHA1"
  else if h = 9 then "RIPEMD-160"
  else if h = 10 then "SHA3-224"
  else if h = 11 then "SHA3-256"
  else if h = 12 then "SHA3-384"
  else if h = 13 then "SHA3-512"
  else if h = 14 then "SHA-512/224"
  else if h = 15 then "SHA-512/256"
  else if h = 16 then "BLAKE2s-256"
  else if h = 17 then "BLAKE2b-256"
  else if h = 18 then "BLAKE2b-384"
  else if h = 19 then "BLAKE2b-512"
  else if h = 20 then "ML-DSA μ message representative"
  else "unknown hash value " ++ toString h

theorem gocryptoxHashString_1 : gocryptoxHashString 1 = "MD4" := rfl
theorem gocryptoxHashString_2 : gocryptoxHashString 2 = "MD5" := rfl
theorem gocryptoxHashString_3 : gocryptoxHashString 3 = "SHA-1" := rfl
theorem gocryptoxHashString_4 : gocryptoxHashString 4 = "SHA-224" := rfl
theorem gocryptoxHashString_5 : gocryptoxHashString 5 = "SHA-256" := rfl
theorem gocryptoxHashString_6 : gocryptoxHashString 6 = "SHA-384" := rfl
theorem gocryptoxHashString_7 : gocryptoxHashString 7 = "SHA-512" := rfl
theorem gocryptoxHashString_8 : gocryptoxHashString 8 = "MD5+SHA1" := rfl
theorem gocryptoxHashString_9 : gocryptoxHashString 9 = "RIPEMD-160" := rfl
theorem gocryptoxHashString_10 : gocryptoxHashString 10 = "SHA3-224" := rfl
theorem gocryptoxHashString_11 : gocryptoxHashString 11 = "SHA3-256" := rfl
theorem gocryptoxHashString_12 : gocryptoxHashString 12 = "SHA3-384" := rfl
theorem gocryptoxHashString_13 : gocryptoxHashString 13 = "SHA3-512" := rfl
theorem gocryptoxHashString_14 : gocryptoxHashString 14 = "SHA-512/224" := rfl
theorem gocryptoxHashString_15 : gocryptoxHashString 15 = "SHA-512/256" := rfl
theorem gocryptoxHashString_16 : gocryptoxHashString 16 = "BLAKE2s-256" := rfl
theorem gocryptoxHashString_17 : gocryptoxHashString 17 = "BLAKE2b-256" := rfl
theorem gocryptoxHashString_18 : gocryptoxHashString 18 = "BLAKE2b-384" := rfl
theorem gocryptoxHashString_19 : gocryptoxHashString 19 = "BLAKE2b-512" := rfl
theorem gocryptoxHashString_20 :
    gocryptoxHashString 20 = "ML-DSA μ message representative" := rfl
theorem gocryptoxHashString_0 :
    gocryptoxHashString 0 = "unknown hash value " ++ toString (0 : Int) := rfl
theorem gocryptoxHashString_21 :
    gocryptoxHashString 21 = "unknown hash value " ++ toString (21 : Int) := rfl
theorem gocryptoxHashString_neg (h : Int) (hne : ∀ k, 1 ≤ k → k ≤ 20 → h ≠ k) :
    gocryptoxHashString h = "unknown hash value " ++ toString h := by
  unfold gocryptoxHashString
  have h1 : h ≠ 1 := hne 1 (by decide) (by decide)
  have h2 : h ≠ 2 := hne 2 (by decide) (by decide)
  have h3 : h ≠ 3 := hne 3 (by decide) (by decide)
  have h4 : h ≠ 4 := hne 4 (by decide) (by decide)
  have h5 : h ≠ 5 := hne 5 (by decide) (by decide)
  have h6 : h ≠ 6 := hne 6 (by decide) (by decide)
  have h7 : h ≠ 7 := hne 7 (by decide) (by decide)
  have h8 : h ≠ 8 := hne 8 (by decide) (by decide)
  have h9 : h ≠ 9 := hne 9 (by decide) (by decide)
  have h10 : h ≠ 10 := hne 10 (by decide) (by decide)
  have h11 : h ≠ 11 := hne 11 (by decide) (by decide)
  have h12 : h ≠ 12 := hne 12 (by decide) (by decide)
  have h13 : h ≠ 13 := hne 13 (by decide) (by decide)
  have h14 : h ≠ 14 := hne 14 (by decide) (by decide)
  have h15 : h ≠ 15 := hne 15 (by decide) (by decide)
  have h16 : h ≠ 16 := hne 16 (by decide) (by decide)
  have h17 : h ≠ 17 := hne 17 (by decide) (by decide)
  have h18 : h ≠ 18 := hne 18 (by decide) (by decide)
  have h19 : h ≠ 19 := hne 19 (by decide) (by decide)
  have h20 : h ≠ 20 := hne 20 (by decide) (by decide)
  simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, h15,
    h16, h17, h18, h19, h20]

def gocryptoxHashBuiltinAvailable (h : Int) : Bool :=
  decide (h = 2 ∨ h = 3 ∨ h = 4 ∨ h = 5 ∨ h = 6 ∨ h = 7 ∨ h = 8 ∨
    h = 10 ∨ h = 11 ∨ h = 12 ∨ h = 13 ∨ h = 14 ∨ h = 15)

theorem gocryptoxHashBuiltinAvailable_true_iff (h : Int) :
    gocryptoxHashBuiltinAvailable h = true ↔
      h = 2 ∨ h = 3 ∨ h = 4 ∨ h = 5 ∨ h = 6 ∨ h = 7 ∨ h = 8 ∨
        h = 10 ∨ h = 11 ∨ h = 12 ∨ h = 13 ∨ h = 14 ∨ h = 15 := by
  simp [gocryptoxHashBuiltinAvailable]

theorem gocryptoxHashBuiltinAvailable_false_iff (h : Int) :
    gocryptoxHashBuiltinAvailable h = false ↔
      h ≠ 2 ∧ h ≠ 3 ∧ h ≠ 4 ∧ h ≠ 5 ∧ h ≠ 6 ∧ h ≠ 7 ∧ h ≠ 8 ∧
        h ≠ 10 ∧ h ≠ 11 ∧ h ≠ 12 ∧ h ≠ 13 ∧ h ≠ 14 ∧ h ≠ 15 := by
  rw [bool_eq_false_iff (gocryptoxHashBuiltinAvailable_true_iff h)]
  simp [not_or]

theorem gocryptoxHashBuiltinAvailable_2 : gocryptoxHashBuiltinAvailable 2 = true := by decide
theorem gocryptoxHashBuiltinAvailable_3 : gocryptoxHashBuiltinAvailable 3 = true := by decide
theorem gocryptoxHashBuiltinAvailable_4 : gocryptoxHashBuiltinAvailable 4 = true := by decide
theorem gocryptoxHashBuiltinAvailable_5 : gocryptoxHashBuiltinAvailable 5 = true := by decide
theorem gocryptoxHashBuiltinAvailable_6 : gocryptoxHashBuiltinAvailable 6 = true := by decide
theorem gocryptoxHashBuiltinAvailable_7 : gocryptoxHashBuiltinAvailable 7 = true := by decide
theorem gocryptoxHashBuiltinAvailable_8 : gocryptoxHashBuiltinAvailable 8 = true := by decide
theorem gocryptoxHashBuiltinAvailable_10 : gocryptoxHashBuiltinAvailable 10 = true := by decide
theorem gocryptoxHashBuiltinAvailable_11 : gocryptoxHashBuiltinAvailable 11 = true := by decide
theorem gocryptoxHashBuiltinAvailable_12 : gocryptoxHashBuiltinAvailable 12 = true := by decide
theorem gocryptoxHashBuiltinAvailable_13 : gocryptoxHashBuiltinAvailable 13 = true := by decide
theorem gocryptoxHashBuiltinAvailable_14 : gocryptoxHashBuiltinAvailable 14 = true := by decide
theorem gocryptoxHashBuiltinAvailable_15 : gocryptoxHashBuiltinAvailable 15 = true := by decide
theorem gocryptoxHashBuiltinAvailable_1 : gocryptoxHashBuiltinAvailable 1 = false := by decide
theorem gocryptoxHashBuiltinAvailable_9 : gocryptoxHashBuiltinAvailable 9 = false := by decide
theorem gocryptoxHashBuiltinAvailable_16 : gocryptoxHashBuiltinAvailable 16 = false := by decide
theorem gocryptoxHashBuiltinAvailable_17 : gocryptoxHashBuiltinAvailable 17 = false := by decide
theorem gocryptoxHashBuiltinAvailable_18 : gocryptoxHashBuiltinAvailable 18 = false := by decide
theorem gocryptoxHashBuiltinAvailable_19 : gocryptoxHashBuiltinAvailable 19 = false := by decide
theorem gocryptoxHashBuiltinAvailable_20 : gocryptoxHashBuiltinAvailable 20 = false := by decide
theorem gocryptoxHashBuiltinAvailable_0 : gocryptoxHashBuiltinAvailable 0 = false := by decide
theorem gocryptoxHashBuiltinAvailable_21 : gocryptoxHashBuiltinAvailable 21 = false := by decide
theorem gocryptoxHashBuiltinAvailable_neg : gocryptoxHashBuiltinAvailable (-1) = false := by decide

def gocryptoxHashHashFunc (h : Int) : Int := h

theorem gocryptoxHashHashFunc_apply (h : Int) : gocryptoxHashHashFunc h = h := rfl
theorem gocryptoxHashHashFunc_idempotent (h : Int) :
    gocryptoxHashHashFunc (gocryptoxHashHashFunc h) = h := rfl

structure CryptoHashImplsM where
  md5 : List Nat → List Nat
  sha1 : List Nat → List Nat
  sha224 : List Nat → List Nat
  sha256 : List Nat → List Nat
  sha384 : List Nat → List Nat
  sha512 : List Nat → List Nat
  sha3_224 : List Nat → List Nat
  sha3_256 : List Nat → List Nat
  sha3_384 : List Nat → List Nat
  sha3_512 : List Nat → List Nat
  sha512_224 : List Nat → List Nat
  sha512_256 : List Nat → List Nat

def gocryptoxHashSumM (impl : CryptoHashImplsM) (h : Int) (data : List Nat) :
    Res (List Nat) :=
  if h = 2 then .ok (impl.md5 data)
  else if h = 3 then .ok (impl.sha1 data)
  else if h = 4 then .ok (impl.sha224 data)
  else if h = 5 then .ok (impl.sha256 data)
  else if h = 6 then .ok (impl.sha384 data)
  else if h = 7 then .ok (impl.sha512 data)
  else if h = 8 then .ok (impl.md5 data ++ impl.sha1 data)
  else if h = 10 then .ok (impl.sha3_224 data)
  else if h = 11 then .ok (impl.sha3_256 data)
  else if h = 12 then .ok (impl.sha3_384 data)
  else if h = 13 then .ok (impl.sha3_512 data)
  else if h = 14 then .ok (impl.sha512_224 data)
  else if h = 15 then .ok (impl.sha512_256 data)
  else .err ("crypto: requested hash function unavailable: " ++ gocryptoxHashString h)

theorem gocryptoxHashSumM_2 (impl data) :
    gocryptoxHashSumM impl 2 data = .ok (impl.md5 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_3 (impl data) :
    gocryptoxHashSumM impl 3 data = .ok (impl.sha1 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_4 (impl data) :
    gocryptoxHashSumM impl 4 data = .ok (impl.sha224 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_5 (impl data) :
    gocryptoxHashSumM impl 5 data = .ok (impl.sha256 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_6 (impl data) :
    gocryptoxHashSumM impl 6 data = .ok (impl.sha384 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_7 (impl data) :
    gocryptoxHashSumM impl 7 data = .ok (impl.sha512 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_8 (impl data) :
    gocryptoxHashSumM impl 8 data = .ok (impl.md5 data ++ impl.sha1 data) := by
  simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_10 (impl data) :
    gocryptoxHashSumM impl 10 data = .ok (impl.sha3_224 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_11 (impl data) :
    gocryptoxHashSumM impl 11 data = .ok (impl.sha3_256 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_12 (impl data) :
    gocryptoxHashSumM impl 12 data = .ok (impl.sha3_384 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_13 (impl data) :
    gocryptoxHashSumM impl 13 data = .ok (impl.sha3_512 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_14 (impl data) :
    gocryptoxHashSumM impl 14 data = .ok (impl.sha512_224 data) := by simp [gocryptoxHashSumM]
theorem gocryptoxHashSumM_15 (impl data) :
    gocryptoxHashSumM impl 15 data = .ok (impl.sha512_256 data) := by simp [gocryptoxHashSumM]

theorem gocryptoxHashSumM_ok_of_builtin (impl : CryptoHashImplsM) (h : Int)
    (data : List Nat) (ha : gocryptoxHashBuiltinAvailable h = true) :
    ∃ d, gocryptoxHashSumM impl h data = .ok d := by
  rw [gocryptoxHashBuiltinAvailable_true_iff] at ha
  rcases ha with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
  · exact ⟨impl.md5 data, gocryptoxHashSumM_2 impl data⟩
  · exact ⟨impl.sha1 data, gocryptoxHashSumM_3 impl data⟩
  · exact ⟨impl.sha224 data, gocryptoxHashSumM_4 impl data⟩
  · exact ⟨impl.sha256 data, gocryptoxHashSumM_5 impl data⟩
  · exact ⟨impl.sha384 data, gocryptoxHashSumM_6 impl data⟩
  · exact ⟨impl.sha512 data, gocryptoxHashSumM_7 impl data⟩
  · exact ⟨impl.md5 data ++ impl.sha1 data, gocryptoxHashSumM_8 impl data⟩
  · exact ⟨impl.sha3_224 data, gocryptoxHashSumM_10 impl data⟩
  · exact ⟨impl.sha3_256 data, gocryptoxHashSumM_11 impl data⟩
  · exact ⟨impl.sha3_384 data, gocryptoxHashSumM_12 impl data⟩
  · exact ⟨impl.sha3_512 data, gocryptoxHashSumM_13 impl data⟩
  · exact ⟨impl.sha512_224 data, gocryptoxHashSumM_14 impl data⟩
  · exact ⟨impl.sha512_256 data, gocryptoxHashSumM_15 impl data⟩

theorem gocryptoxHashSumM_err_of_unavailable (impl : CryptoHashImplsM) (h : Int)
    (data : List Nat) (ha : gocryptoxHashBuiltinAvailable h = false) :
    gocryptoxHashSumM impl h data =
      .err ("crypto: requested hash function unavailable: " ++ gocryptoxHashString h) := by
  have hn := (gocryptoxHashBuiltinAvailable_false_iff h).mp ha
  rcases hn with ⟨h2, h3, h4, h5, h6, h7, h8, h10, h11, h12, h13, h14, h15⟩
  unfold gocryptoxHashSumM
  simp [h2, h3, h4, h5, h6, h7, h8, h10, h11, h12, h13, h14, h15]

theorem gocryptoxHashSumM_err_1 (impl data) :
    gocryptoxHashSumM impl 1 data =
      .err ("crypto: requested hash function unavailable: " ++ gocryptoxHashString 1) :=
  gocryptoxHashSumM_err_of_unavailable impl 1 data gocryptoxHashBuiltinAvailable_1

theorem gocryptoxHashSumM_err_9 (impl data) :
    gocryptoxHashSumM impl 9 data =
      .err ("crypto: requested hash function unavailable: " ++ gocryptoxHashString 9) :=
  gocryptoxHashSumM_err_of_unavailable impl 9 data gocryptoxHashBuiltinAvailable_9

theorem gocryptoxHashSumM_err_16 (impl data) :
    gocryptoxHashSumM impl 16 data =
      .err ("crypto: requested hash function unavailable: " ++ gocryptoxHashString 16) :=
  gocryptoxHashSumM_err_of_unavailable impl 16 data gocryptoxHashBuiltinAvailable_16

theorem gocryptoxHashSumM_err_20 (impl data) :
    gocryptoxHashSumM impl 20 data =
      .err ("crypto: requested hash function unavailable: " ++ gocryptoxHashString 20) :=
  gocryptoxHashSumM_err_of_unavailable impl 20 data gocryptoxHashBuiltinAvailable_20

theorem gocryptoxHashSumM_md5sha1_length (impl : CryptoHashImplsM) (data : List Nat)
    (h1 : (impl.md5 data).length = 16) (h2 : (impl.sha1 data).length = 20) :
    ∃ d, gocryptoxHashSumM impl 8 data = .ok d ∧ d.length = 36 := by
  refine ⟨impl.md5 data ++ impl.sha1 data, ?_, ?_⟩
  · simp [gocryptoxHashSumM]
  · rw [List.length_append, h1, h2]

structure GoCryptoHashStateM where
  algo : Int
  data : List Nat
deriving Repr, DecidableEq

structure GoCryptoHashEntryM where
  hash : Int
  factory : Unit → GoCryptoHashStateM

structure GoCryptoHashRegistryM where
  entries : List GoCryptoHashEntryM

def gocryptoxEmptyRegistry : GoCryptoHashRegistryM :=
  { entries := [] }

def gocryptoxRegistryLookupEntries (h : Int) :
    List GoCryptoHashEntryM → Option (Unit → GoCryptoHashStateM)
  | [] => none
  | e :: es => if e.hash = h then some e.factory else gocryptoxRegistryLookupEntries h es

def gocryptoxRegistryLookup (registry : GoCryptoHashRegistryM) (h : Int) :
    Option (Unit → GoCryptoHashStateM) :=
  gocryptoxRegistryLookupEntries h registry.entries

def gocryptoxRegistryStoreEntries (h : Int) (f : Unit → GoCryptoHashStateM) :
    List GoCryptoHashEntryM → List GoCryptoHashEntryM
  | [] => [{ hash := h, factory := f }]
  | e :: es =>
      if e.hash = h then { hash := h, factory := f } :: es
      else e :: gocryptoxRegistryStoreEntries h f es

def gocryptoxRegistryStore (registry : GoCryptoHashRegistryM) (h : Int)
    (f : Unit → GoCryptoHashStateM) : GoCryptoHashRegistryM :=
  { entries := gocryptoxRegistryStoreEntries h f registry.entries }

theorem gocryptoxRegistryLookup_empty (h : Int) :
    gocryptoxRegistryLookup gocryptoxEmptyRegistry h = none := rfl

theorem gocryptoxRegistryLookupEntries_store_self (h : Int)
    (f : Unit → GoCryptoHashStateM) :
    ∀ entries : List GoCryptoHashEntryM,
      gocryptoxRegistryLookupEntries h (gocryptoxRegistryStoreEntries h f entries) =
        some f := by
  intro entries
  induction entries with
  | nil => simp [gocryptoxRegistryStoreEntries, gocryptoxRegistryLookupEntries]
  | cons e es ih =>
    by_cases he : e.hash = h
    · simp [gocryptoxRegistryStoreEntries, gocryptoxRegistryLookupEntries, he]
    · simp [gocryptoxRegistryStoreEntries, gocryptoxRegistryLookupEntries, he, ih]

theorem gocryptoxRegistryLookup_store_self (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegistryLookup (gocryptoxRegistryStore registry h f) h = some f :=
  gocryptoxRegistryLookupEntries_store_self h f registry.entries

theorem gocryptoxRegistryLookupEntries_store_other (h h' : Int)
    (f : Unit → GoCryptoHashStateM) (hne : h' ≠ h) :
    ∀ entries : List GoCryptoHashEntryM,
      gocryptoxRegistryLookupEntries h'
          (gocryptoxRegistryStoreEntries h f entries) =
        gocryptoxRegistryLookupEntries h' entries := by
  intro entries
  induction entries with
  | nil =>
    have hh' : h ≠ h' := fun hh => hne hh.symm
    simp [gocryptoxRegistryStoreEntries, gocryptoxRegistryLookupEntries, hh']
  | cons e es ih =>
    by_cases he : e.hash = h
    · have hh' : h ≠ h' := fun hh => hne hh.symm
      have he' : e.hash ≠ h' := by rw [he]; exact hh'
      simp [gocryptoxRegistryStoreEntries, gocryptoxRegistryLookupEntries, he, he', hh', ih]
    · by_cases he' : e.hash = h'
      · simp [gocryptoxRegistryStoreEntries, gocryptoxRegistryLookupEntries, he, he', hne]
      · simp [gocryptoxRegistryStoreEntries, gocryptoxRegistryLookupEntries, he, he', ih]

theorem gocryptoxRegistryLookup_store_other (registry : GoCryptoHashRegistryM)
    (h h' : Int) (f : Unit → GoCryptoHashStateM) (hne : h' ≠ h) :
    gocryptoxRegistryLookup (gocryptoxRegistryStore registry h f) h' =
      gocryptoxRegistryLookup registry h' :=
  gocryptoxRegistryLookupEntries_store_other h h' f hne registry.entries

theorem gocryptoxRegistryStoreEntries_length_le (h : Int)
    (f : Unit → GoCryptoHashStateM) :
    ∀ entries : List GoCryptoHashEntryM,
      (gocryptoxRegistryStoreEntries h f entries).length ≤ entries.length + 1 := by
  intro entries
  induction entries with
  | nil => simp [gocryptoxRegistryStoreEntries]
  | cons e es ih =>
    by_cases he : e.hash = h
    · simp [gocryptoxRegistryStoreEntries, he]
    · simp [gocryptoxRegistryStoreEntries, he]
      omega

theorem gocryptoxRegistryStoreEntries_length_ge (h : Int)
    (f : Unit → GoCryptoHashStateM) :
    ∀ entries : List GoCryptoHashEntryM,
      entries.length ≤ (gocryptoxRegistryStoreEntries h f entries).length := by
  intro entries
  induction entries with
  | nil => simp [gocryptoxRegistryStoreEntries]
  | cons e es ih =>
    by_cases he : e.hash = h
    · simp [gocryptoxRegistryStoreEntries, he]
    · simp [gocryptoxRegistryStoreEntries, he]
      omega

theorem gocryptoxRegistryStore_length_bounds (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) :
    registry.entries.length ≤
        (gocryptoxRegistryStore registry h f).entries.length ∧
      (gocryptoxRegistryStore registry h f).entries.length ≤
        registry.entries.length + 1 :=
  ⟨gocryptoxRegistryStoreEntries_length_ge h f registry.entries,
    gocryptoxRegistryStoreEntries_length_le h f registry.entries⟩

theorem gocryptoxRegistryStoreEntries_idem (h : Int)
    (f : Unit → GoCryptoHashStateM) :
    ∀ entries : List GoCryptoHashEntryM,
      gocryptoxRegistryStoreEntries h f
          (gocryptoxRegistryStoreEntries h f entries) =
        gocryptoxRegistryStoreEntries h f entries := by
  intro entries
  induction entries with
  | nil => simp [gocryptoxRegistryStoreEntries]
  | cons e es ih =>
    by_cases he : e.hash = h
    · simp [gocryptoxRegistryStoreEntries, he]
    · simp [gocryptoxRegistryStoreEntries, he, ih]

theorem gocryptoxRegistryStore_idem (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegistryStore (gocryptoxRegistryStore registry h f) h f =
      gocryptoxRegistryStore registry h f := by
  unfold gocryptoxRegistryStore
  rw [gocryptoxRegistryStoreEntries_idem]

def gocryptoxHashAvailableM (registry : GoCryptoHashRegistryM) (h : Int) : Bool :=
  if gocryptoxHashBuiltinAvailable h then true
  else
    match gocryptoxRegistryLookup registry h with
    | some _ => true
    | none => false

theorem gocryptoxHashAvailableM_builtin (registry : GoCryptoHashRegistryM)
    (h : Int) (hb : gocryptoxHashBuiltinAvailable h = true) :
    gocryptoxHashAvailableM registry h = true := by
  simp [gocryptoxHashAvailableM, hb]

theorem gocryptoxHashAvailableM_registered (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM)
    (hlook : gocryptoxRegistryLookup registry h = some f) :
    gocryptoxHashAvailableM registry h = true := by
  unfold gocryptoxHashAvailableM
  cases hb : gocryptoxHashBuiltinAvailable h <;> simp [hb, hlook]

theorem gocryptoxHashAvailableM_unregistered (registry : GoCryptoHashRegistryM)
    (h : Int) (hb : gocryptoxHashBuiltinAvailable h = false)
    (hlook : gocryptoxRegistryLookup registry h = none) :
    gocryptoxHashAvailableM registry h = false := by
  simp [gocryptoxHashAvailableM, hb, hlook]

theorem gocryptoxHashAvailableM_empty (h : Int) :
    gocryptoxHashAvailableM gocryptoxEmptyRegistry h =
      gocryptoxHashBuiltinAvailable h := by
  unfold gocryptoxHashAvailableM
  cases hb : gocryptoxHashBuiltinAvailable h <;>
    simp [hb, gocryptoxEmptyRegistry, gocryptoxRegistryLookup,
      gocryptoxRegistryLookupEntries]

theorem gocryptoxHashAvailableM_store_self (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) :
    gocryptoxHashAvailableM (gocryptoxRegistryStore registry h f) h = true := by
  unfold gocryptoxHashAvailableM
  by_cases hb : gocryptoxHashBuiltinAvailable h = true
  · simp [hb]
  · have hbf : gocryptoxHashBuiltinAvailable h = false := by
      cases hh : gocryptoxHashBuiltinAvailable h <;> simp_all
    simp [hbf, gocryptoxRegistryLookup_store_self]

theorem gocryptoxHashAvailableM_store_other (registry : GoCryptoHashRegistryM)
    (h h' : Int) (f : Unit → GoCryptoHashStateM) (hne : h' ≠ h) :
    gocryptoxHashAvailableM (gocryptoxRegistryStore registry h f) h' =
      gocryptoxHashAvailableM registry h' := by
  unfold gocryptoxHashAvailableM
  by_cases hb : gocryptoxHashBuiltinAvailable h' = true
  · simp [hb]
  · have hbf : gocryptoxHashBuiltinAvailable h' = false := by
      cases hh : gocryptoxHashBuiltinAvailable h' <;> simp_all
    simp [hbf, gocryptoxRegistryLookup_store_other registry h h' f hne]

theorem gocryptoxHashAvailableM_empty_5 :
    gocryptoxHashAvailableM gocryptoxEmptyRegistry 5 = true := by
  rw [gocryptoxHashAvailableM_empty]
  exact gocryptoxHashBuiltinAvailable_5

theorem gocryptoxHashAvailableM_empty_1 :
    gocryptoxHashAvailableM gocryptoxEmptyRegistry 1 = false := by
  rw [gocryptoxHashAvailableM_empty]
  exact gocryptoxHashBuiltinAvailable_1

theorem gocryptoxHashAvailableM_empty_9 :
    gocryptoxHashAvailableM gocryptoxEmptyRegistry 9 = false := by
  rw [gocryptoxHashAvailableM_empty]
  exact gocryptoxHashBuiltinAvailable_9

theorem gocryptoxHashAvailableM_empty_16 :
    gocryptoxHashAvailableM gocryptoxEmptyRegistry 16 = false := by
  rw [gocryptoxHashAvailableM_empty]
  exact gocryptoxHashBuiltinAvailable_16

theorem gocryptoxHashAvailableM_empty_20 :
    gocryptoxHashAvailableM gocryptoxEmptyRegistry 20 = false := by
  rw [gocryptoxHashAvailableM_empty]
  exact gocryptoxHashBuiltinAvailable_20

theorem gocryptoxHashAvailableM_store_empty_16 (f : Unit → GoCryptoHashStateM) :
    gocryptoxHashAvailableM (gocryptoxRegistryStore gocryptoxEmptyRegistry 16 f) 16 =
      true :=
  gocryptoxHashAvailableM_store_self gocryptoxEmptyRegistry 16 f

theorem gocryptoxHashAvailableM_store_empty_16_17 (f : Unit → GoCryptoHashStateM) :
    gocryptoxHashAvailableM (gocryptoxRegistryStore gocryptoxEmptyRegistry 16 f) 17 =
      false := by
  rw [gocryptoxHashAvailableM_store_other gocryptoxEmptyRegistry 16 17 f (by decide)]
  rw [gocryptoxHashAvailableM_empty]
  exact gocryptoxHashBuiltinAvailable_17

def gocryptoxHashNewM (registry : GoCryptoHashRegistryM) (h : Int) :
    GoCryptoHashStateM :=
  match gocryptoxRegistryLookup registry h with
  | some factory => factory ()
  | none => { algo := h, data := [] }

def gocryptoxHashStateWriteM (state : GoCryptoHashStateM) (data : List Nat) :
    GoCryptoHashStateM × Res Nat :=
  ({ state with data := state.data ++ data }, .ok data.length)

def gocryptoxHashStateSumM (impl : CryptoHashImplsM)
    (state : GoCryptoHashStateM) : List Nat :=
  match gocryptoxHashSumM impl state.algo state.data with
  | .ok digest => digest
  | .err _ => []

def gocryptoxHashStateResetM (state : GoCryptoHashStateM) : GoCryptoHashStateM :=
  { state with data := [] }

def gocryptoxHashStateSizeM (state : GoCryptoHashStateM) : Nat :=
  gocryptoxHashSize state.algo

theorem gocryptoxHashNewM_unregistered (registry : GoCryptoHashRegistryM)
    (h : Int) (hlook : gocryptoxRegistryLookup registry h = none) :
    gocryptoxHashNewM registry h = { algo := h, data := [] } := by
  simp [gocryptoxHashNewM, hlook]

theorem gocryptoxHashNewM_registered (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM)
    (hlook : gocryptoxRegistryLookup registry h = some f) :
    gocryptoxHashNewM registry h = f () := by
  simp [gocryptoxHashNewM, hlook]

theorem gocryptoxHashNewM_empty (h : Int) :
    gocryptoxHashNewM gocryptoxEmptyRegistry h = { algo := h, data := [] } :=
  gocryptoxHashNewM_unregistered gocryptoxEmptyRegistry h
    (gocryptoxRegistryLookup_empty h)

theorem gocryptoxHashNewM_store_self (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) :
    gocryptoxHashNewM (gocryptoxRegistryStore registry h f) h = f () :=
  gocryptoxHashNewM_registered _ h f (gocryptoxRegistryLookup_store_self registry h f)

theorem gocryptoxHashNewM_store_other (registry : GoCryptoHashRegistryM)
    (h h' : Int) (f : Unit → GoCryptoHashStateM) (hne : h' ≠ h) :
    gocryptoxHashNewM (gocryptoxRegistryStore registry h f) h' =
      gocryptoxHashNewM registry h' := by
  unfold gocryptoxHashNewM
  rw [gocryptoxRegistryLookup_store_other registry h h' f hne]

theorem gocryptoxHashNewM_store_replaces (registry : GoCryptoHashRegistryM)
    (h : Int) (f g : Unit → GoCryptoHashStateM) :
    gocryptoxHashNewM
        (gocryptoxRegistryStore (gocryptoxRegistryStore registry h f) h g) h =
      g () :=
  gocryptoxHashNewM_store_self (gocryptoxRegistryStore registry h f) h g

theorem gocryptoxHashNewM_empty_algo (h : Int) :
    (gocryptoxHashNewM gocryptoxEmptyRegistry h).algo = h := rfl
theorem gocryptoxHashNewM_empty_data (h : Int) :
    (gocryptoxHashNewM gocryptoxEmptyRegistry h).data = [] := rfl
theorem gocryptoxHashNewM_empty_size (h : Int) :
    gocryptoxHashStateSizeM (gocryptoxHashNewM gocryptoxEmptyRegistry h) =
      gocryptoxHashSize h := rfl

theorem gocryptoxHashStateWriteM_result (state : GoCryptoHashStateM) (data : List Nat) :
    (gocryptoxHashStateWriteM state data).2 = .ok data.length := rfl
theorem gocryptoxHashStateWriteM_not_err (state : GoCryptoHashStateM) (data : List Nat) :
    (gocryptoxHashStateWriteM state data).2.isErrB = false := rfl
theorem gocryptoxHashStateWriteM_state (state : GoCryptoHashStateM) (data : List Nat) :
    (gocryptoxHashStateWriteM state data).1 = { state with data := state.data ++ data } := rfl
theorem gocryptoxHashStateWriteM_algo (state : GoCryptoHashStateM) (data : List Nat) :
    (gocryptoxHashStateWriteM state data).1.algo = state.algo := rfl
theorem gocryptoxHashStateWriteM_data_length (state : GoCryptoHashStateM) (data : List Nat) :
    (gocryptoxHashStateWriteM state data).1.data.length =
      state.data.length + data.length := by
  simp [gocryptoxHashStateWriteM]
theorem gocryptoxHashStateWriteM_empty (state : GoCryptoHashStateM) :
    (gocryptoxHashStateWriteM state []).1.data = state.data ∧
    (gocryptoxHashStateWriteM state []).2 = .ok 0 := by
  simp [gocryptoxHashStateWriteM]
theorem gocryptoxHashStateWriteM_double (state : GoCryptoHashStateM) (a b : List Nat) :
    (gocryptoxHashStateWriteM
      (gocryptoxHashStateWriteM state a).1 b).1.data = state.data ++ (a ++ b) := by
  simp [gocryptoxHashStateWriteM, List.append_assoc]

theorem gocryptoxHashStateResetM_data (state : GoCryptoHashStateM) :
    (gocryptoxHashStateResetM state).data = [] := rfl
theorem gocryptoxHashStateResetM_algo (state : GoCryptoHashStateM) :
    (gocryptoxHashStateResetM state).algo = state.algo := rfl
theorem gocryptoxHashStateResetM_idempotent (state : GoCryptoHashStateM) :
    gocryptoxHashStateResetM (gocryptoxHashStateResetM state) =
      gocryptoxHashStateResetM state := rfl

theorem gocryptoxHashStateSizeM_reset (state : GoCryptoHashStateM) :
    gocryptoxHashStateSizeM (gocryptoxHashStateResetM state) =
      gocryptoxHashStateSizeM state := rfl
theorem gocryptoxHashStateSizeM_write (state : GoCryptoHashStateM) (data : List Nat) :
    gocryptoxHashStateSizeM (gocryptoxHashStateWriteM state data).1 =
      gocryptoxHashStateSizeM state := rfl
theorem gocryptoxHashStateSizeM_sha256 (state : GoCryptoHashStateM)
    (h : state.algo = 5) : gocryptoxHashStateSizeM state = 32 := by
  unfold gocryptoxHashStateSizeM
  rw [h]
  exact gocryptoxHashSize_5
theorem gocryptoxHashStateSizeM_unknown (state : GoCryptoHashStateM)
    (h : state.algo = 0) : gocryptoxHashStateSizeM state = 0 := by
  unfold gocryptoxHashStateSizeM
  rw [h]
  exact gocryptoxHashSize_0

theorem gocryptoxHashStateSumM_of_ok (impl : CryptoHashImplsM)
    (state : GoCryptoHashStateM) (digest : List Nat)
    (h : gocryptoxHashSumM impl state.algo state.data = .ok digest) :
    gocryptoxHashStateSumM impl state = digest := by
  simp [gocryptoxHashStateSumM, h]

theorem gocryptoxHashStateSumM_of_err (impl : CryptoHashImplsM)
    (state : GoCryptoHashStateM) (msg : String)
    (h : gocryptoxHashSumM impl state.algo state.data = .err msg) :
    gocryptoxHashStateSumM impl state = [] := by
  simp [gocryptoxHashStateSumM, h]

theorem gocryptoxHashStateSumM_unavailable (impl : CryptoHashImplsM)
    (state : GoCryptoHashStateM)
    (ha : gocryptoxHashBuiltinAvailable state.algo = false) :
    gocryptoxHashStateSumM impl state = [] := by
  apply gocryptoxHashStateSumM_of_err
  exact gocryptoxHashSumM_err_of_unavailable impl state.algo state.data ha

theorem gocryptoxHashStateSumM_reset (impl : CryptoHashImplsM)
    (state : GoCryptoHashStateM) :
    gocryptoxHashStateSumM impl (gocryptoxHashStateResetM state) =
      (match gocryptoxHashSumM impl state.algo [] with
       | .ok d => d
       | .err _ => []) := rfl

theorem gocryptoxHashStateSumM_new_empty (impl : CryptoHashImplsM) (h : Int) :
    gocryptoxHashStateSumM impl (gocryptoxHashNewM gocryptoxEmptyRegistry h) =
      (match gocryptoxHashSumM impl h [] with
       | .ok d => d
       | .err _ => []) := rfl

theorem gocryptoxHashStateSumM_unregistered_16 (impl : CryptoHashImplsM)
    (registry : GoCryptoHashRegistryM)
    (hlook : gocryptoxRegistryLookup registry 16 = none) :
    gocryptoxHashStateSumM impl (gocryptoxHashNewM registry 16) = [] := by
  rw [gocryptoxHashNewM_unregistered registry 16 hlook]
  apply gocryptoxHashStateSumM_of_err
  exact gocryptoxHashSumM_err_16 impl []

theorem gocryptoxHashStateSumM_sha256 (impl : CryptoHashImplsM)
    (state : GoCryptoHashStateM) (h : state.algo = 5) :
    gocryptoxHashStateSumM impl state = impl.sha256 state.data := by
  apply gocryptoxHashStateSumM_of_ok
  rw [h]
  exact gocryptoxHashSumM_5 impl state.data

theorem gocryptoxHashStateSumM_store_factory_sha256 (impl : CryptoHashImplsM)
    (registry : GoCryptoHashRegistryM) (h : Int)
    (f : Unit → GoCryptoHashStateM) (data : List Nat)
    (hf : f () = { algo := 5, data := data }) :
    gocryptoxHashStateSumM impl
        (gocryptoxHashNewM (gocryptoxRegistryStore registry h f) h) =
      impl.sha256 data := by
  rw [gocryptoxHashNewM_store_self, hf]
  exact gocryptoxHashStateSumM_sha256 impl
    ({ algo := 5, data := data } : GoCryptoHashStateM) rfl

def gocryptoxRegisterHashM (registry : GoCryptoHashRegistryM) (h : Int)
    (f : Unit → GoCryptoHashStateM) : GoCryptoHashRegistryM × Res Unit :=
  if h ≤ 0 ∨ 21 ≤ h then
    (registry, .err "crypto: RegisterHash of unknown hash function")
  else if h = 20 then
    (registry, .err "crypto: cannot RegisterHash for MLDSAMu")
  else
    (gocryptoxRegistryStore registry h f, .ok ())

theorem gocryptoxRegisterHashM_zero (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegisterHashM registry 0 f =
      (registry, .err "crypto: RegisterHash of unknown hash function") := by
  simp [gocryptoxRegisterHashM]

theorem gocryptoxRegisterHashM_neg (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegisterHashM registry (-3) f =
      (registry, .err "crypto: RegisterHash of unknown hash function") := by
  simp [gocryptoxRegisterHashM]

theorem gocryptoxRegisterHashM_21 (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegisterHashM registry 21 f =
      (registry, .err "crypto: RegisterHash of unknown hash function") := by
  simp [gocryptoxRegisterHashM]

theorem gocryptoxRegisterHashM_22 (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegisterHashM registry 22 f =
      (registry, .err "crypto: RegisterHash of unknown hash function") := by
  simp [gocryptoxRegisterHashM]

theorem gocryptoxRegisterHashM_mldsamu (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegisterHashM registry 20 f =
      (registry, .err "crypto: cannot RegisterHash for MLDSAMu") := by
  simp [gocryptoxRegisterHashM]

theorem gocryptoxRegisterHashM_reject_keeps_registry
    (registry : GoCryptoHashRegistryM) (h : Int)
    (f : Unit → GoCryptoHashStateM) (hbad : h ≤ 0 ∨ 21 ≤ h) :
    (gocryptoxRegisterHashM registry h f).1 = registry ∧
    (gocryptoxRegisterHashM registry h f).2 =
      .err "crypto: RegisterHash of unknown hash function" := by
  simp [gocryptoxRegisterHashM, hbad]

theorem gocryptoxRegisterHashM_mldsamu_keeps_registry
    (registry : GoCryptoHashRegistryM) (f : Unit → GoCryptoHashStateM) :
    (gocryptoxRegisterHashM registry 20 f).1 = registry ∧
    (gocryptoxRegisterHashM registry 20 f).2 =
      .err "crypto: cannot RegisterHash for MLDSAMu" := by
  simp [gocryptoxRegisterHashM]

theorem gocryptoxRegisterHashM_accept_iff (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) :
    (gocryptoxRegisterHashM registry h f).2 = .ok () ↔ 1 ≤ h ∧ h ≤ 19 := by
  constructor
  · intro heq
    unfold gocryptoxRegisterHashM at heq
    by_cases h1 : h ≤ 0 ∨ 21 ≤ h
    · simp [h1] at heq
    · by_cases h20 : h = 20
      · simp [h1, h20] at heq
      · omega
  · intro hb
    unfold gocryptoxRegisterHashM
    have h1 : ¬ (h ≤ 0 ∨ 21 ≤ h) := by omega
    have h20 : h ≠ 20 := by omega
    simp [h1, h20]

theorem gocryptoxRegisterHashM_store (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) (hvalid : 1 ≤ h ∧ h ≤ 19) :
    gocryptoxRegisterHashM registry h f =
      (gocryptoxRegistryStore registry h f, .ok ()) := by
  unfold gocryptoxRegisterHashM
  have h1 : ¬ (h ≤ 0 ∨ 21 ≤ h) := by omega
  have h20 : h ≠ 20 := by omega
  simp [h1, h20]

theorem gocryptoxRegisterHashM_accept_one (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegisterHashM registry 1 f =
      (gocryptoxRegistryStore registry 1 f, .ok ()) := by
  rw [gocryptoxRegisterHashM_store registry 1 f (by decide)]

theorem gocryptoxRegisterHashM_accept_nineteen (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxRegisterHashM registry 19 f =
      (gocryptoxRegistryStore registry 19 f, .ok ()) := by
  rw [gocryptoxRegisterHashM_store registry 19 f (by decide)]

theorem gocryptoxRegisterHashM_available (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) (hvalid : 1 ≤ h ∧ h ≤ 19) :
    gocryptoxHashAvailableM (gocryptoxRegisterHashM registry h f).1 h = true := by
  rw [gocryptoxRegisterHashM_store registry h f hvalid]
  exact gocryptoxHashAvailableM_store_self registry h f

theorem gocryptoxRegisterHashM_available_other (registry : GoCryptoHashRegistryM)
    (h h' : Int) (f : Unit → GoCryptoHashStateM) (hvalid : 1 ≤ h ∧ h ≤ 19)
    (hne : h' ≠ h) :
    gocryptoxHashAvailableM (gocryptoxRegisterHashM registry h f).1 h' =
      gocryptoxHashAvailableM registry h' := by
  rw [gocryptoxRegisterHashM_store registry h f hvalid]
  exact gocryptoxHashAvailableM_store_other registry h h' f hne

theorem gocryptoxRegisterHashM_new (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) (hvalid : 1 ≤ h ∧ h ≤ 19) :
    gocryptoxHashNewM (gocryptoxRegisterHashM registry h f).1 h = f () := by
  rw [gocryptoxRegisterHashM_store registry h f hvalid]
  exact gocryptoxHashNewM_store_self registry h f

theorem gocryptoxRegisterHashM_new_other (registry : GoCryptoHashRegistryM)
    (h h' : Int) (f : Unit → GoCryptoHashStateM) (hvalid : 1 ≤ h ∧ h ≤ 19)
    (hne : h' ≠ h) :
    gocryptoxHashNewM (gocryptoxRegisterHashM registry h f).1 h' =
      gocryptoxHashNewM registry h' := by
  rw [gocryptoxRegisterHashM_store registry h f hvalid]
  exact gocryptoxHashNewM_store_other registry h h' f hne

theorem gocryptoxRegisterHashM_reregister_new (registry : GoCryptoHashRegistryM)
    (h : Int) (f g : Unit → GoCryptoHashStateM) (hvalid : 1 ≤ h ∧ h ≤ 19) :
    gocryptoxHashNewM
        (gocryptoxRegisterHashM
          (gocryptoxRegisterHashM registry h f).1 h g).1 h =
      g () := by
  rw [gocryptoxRegisterHashM_store
    (gocryptoxRegisterHashM registry h f).1 h g hvalid]
  exact gocryptoxHashNewM_store_self
    (gocryptoxRegisterHashM registry h f).1 h g

theorem gocryptoxRegisterHashM_new_follows_factory
    (registry : GoCryptoHashRegistryM) (h : Int)
    (f g : Unit → GoCryptoHashStateM) (hvalid : 1 ≤ h ∧ h ≤ 19) :
    gocryptoxHashNewM (gocryptoxRegisterHashM registry h f).1 h = f () ∧
    gocryptoxHashNewM (gocryptoxRegisterHashM registry h g).1 h = g () :=
  ⟨gocryptoxRegisterHashM_new registry h f hvalid,
   gocryptoxRegisterHashM_new registry h g hvalid⟩

theorem gocryptoxRegisterHashM_new_sum_sha256
    (impl : CryptoHashImplsM) (registry : GoCryptoHashRegistryM)
    (h : Int) (f : Unit → GoCryptoHashStateM) (data : List Nat)
    (hvalid : 1 ≤ h ∧ h ≤ 19)
    (hf : f () = { algo := 5, data := data }) :
    gocryptoxHashStateSumM impl
        (gocryptoxHashNewM (gocryptoxRegisterHashM registry h f).1 h) =
      impl.sha256 data := by
  rw [gocryptoxRegisterHashM_new registry h f hvalid, hf]
  exact gocryptoxHashStateSumM_sha256 impl
    ({ algo := 5, data := data } : GoCryptoHashStateM) rfl

theorem gocryptoxRegisterHashM_16_available (registry : GoCryptoHashRegistryM)
    (f : Unit → GoCryptoHashStateM) :
    gocryptoxHashAvailableM (gocryptoxRegisterHashM registry 16 f).1 16 = true :=
  gocryptoxRegisterHashM_available registry 16 f (by decide)

structure GoCryptoPublicKeyM where
  data : List Nat

structure GoCryptoPrivateKeyM where
  data : List Nat

structure GoCryptoSignerOptsM where
  hash : Int

structure GoCryptoSignerM where
  pub : GoCryptoPublicKeyM
  sign : List Nat → GoCryptoSignerOptsM → Res (List Nat)

structure GoCryptoMessageSignerM where
  signer : GoCryptoSignerM
  signMessage : List Nat → GoCryptoSignerOptsM → Res (List Nat)

structure GoCryptoDecrypterOptsM where
  data : List Nat

structure GoCryptoDecrypterM where
  pub : GoCryptoPublicKeyM
  decrypt : List Nat → GoCryptoDecrypterOptsM → Res (List Nat)

structure GoCryptoEncapsulatorM where
  keyBytes : List Nat
  encapsulate : Unit → Res (List Nat × List Nat)

structure GoCryptoDecapsulatorM where
  encapsulator : GoCryptoEncapsulatorM
  decapsulate : List Nat → Res (List Nat)

theorem gocryptoxPrivateKey_data (data : List Nat) :
    (GoCryptoPrivateKeyM.mk data).data = data := rfl

def gocryptoxSignerOptsHashFuncM (opts : GoCryptoSignerOptsM) : Int := opts.hash
def gocryptoxSignerPublicM (signer : GoCryptoSignerM) : GoCryptoPublicKeyM := signer.pub

def gocryptoxApplySignM (f : List Nat → GoCryptoSignerOptsM → Res (List Nat))
    (digest : List Nat) (opts : GoCryptoSignerOptsM) : Res (List Nat) := f digest opts
def gocryptoxApplySignMessageM (f : List Nat → GoCryptoSignerOptsM → Res (List Nat))
    (message : List Nat) (opts : GoCryptoSignerOptsM) : Res (List Nat) := f message opts
def gocryptoxApplyDecryptM (f : List Nat → GoCryptoDecrypterOptsM → Res (List Nat))
    (message : List Nat) (opts : GoCryptoDecrypterOptsM) : Res (List Nat) := f message opts
def gocryptoxApplyEncapsulateM (f : Unit → Res (List Nat × List Nat)) :
    Res (List Nat × List Nat) := f ()
def gocryptoxApplyDecapsulateM (f : List Nat → Res (List Nat))
    (ciphertext : List Nat) : Res (List Nat) := f ciphertext

def gocryptoxSignerSignM (signer : GoCryptoSignerM) (digest : List Nat)
    (opts : GoCryptoSignerOptsM) : Res (List Nat) :=
  gocryptoxApplySignM signer.sign digest opts

def gocryptoxMessageSignerPublicM (signer : GoCryptoMessageSignerM) : GoCryptoPublicKeyM :=
  signer.signer.pub

def gocryptoxMessageSignerSignM (signer : GoCryptoMessageSignerM) (digest : List Nat)
    (opts : GoCryptoSignerOptsM) : Res (List Nat) :=
  gocryptoxApplySignM signer.signer.sign digest opts

def gocryptoxMessageSignerSignMessageM (signer : GoCryptoMessageSignerM)
    (message : List Nat) (opts : GoCryptoSignerOptsM) : Res (List Nat) :=
  gocryptoxApplySignMessageM signer.signMessage message opts

def gocryptoxSignMessageM (impl : CryptoHashImplsM) (signer : GoCryptoSignerM)
    (message : List Nat) (opts : GoCryptoSignerOptsM) : Res (List Nat) :=
  if opts.hash ≠ 0 then
    match gocryptoxHashSumM impl opts.hash message with
    | .ok digest => gocryptoxApplySignM signer.sign digest opts
    | .err e => .err e
  else
    gocryptoxApplySignM signer.sign message opts

def gocryptoxDecrypterPublicM (decrypter : GoCryptoDecrypterM) : GoCryptoPublicKeyM :=
  decrypter.pub

def gocryptoxDecrypterDecryptM (decrypter : GoCryptoDecrypterM)
    (message : List Nat) (opts : GoCryptoDecrypterOptsM) : Res (List Nat) :=
  gocryptoxApplyDecryptM decrypter.decrypt message opts

def gocryptoxEncapsulatorBytesM (encapsulator : GoCryptoEncapsulatorM) : List Nat :=
  encapsulator.keyBytes

def gocryptoxEncapsulatorEncapsulateM (encapsulator : GoCryptoEncapsulatorM) :
    Res (List Nat × List Nat) :=
  gocryptoxApplyEncapsulateM encapsulator.encapsulate

def gocryptoxDecapsulatorEncapsulatorM (decapsulator : GoCryptoDecapsulatorM) :
    GoCryptoEncapsulatorM :=
  decapsulator.encapsulator

def gocryptoxDecapsulatorDecapsulateM (decapsulator : GoCryptoDecapsulatorM)
    (ciphertext : List Nat) : Res (List Nat) :=
  gocryptoxApplyDecapsulateM decapsulator.decapsulate ciphertext

theorem gocryptoxSignerOptsHashFuncM_apply (opts : GoCryptoSignerOptsM) :
    gocryptoxSignerOptsHashFuncM opts = opts.hash := rfl
theorem gocryptoxSignerPublicM_apply (signer : GoCryptoSignerM) :
    gocryptoxSignerPublicM signer = signer.pub := rfl
theorem gocryptoxSignerPublicM_data (signer : GoCryptoSignerM) :
    (gocryptoxSignerPublicM signer).data = signer.pub.data := rfl
theorem gocryptoxMessageSignerPublicM_apply (signer : GoCryptoMessageSignerM) :
    gocryptoxMessageSignerPublicM signer = signer.signer.pub := rfl
theorem gocryptoxMessageSignerPublicM_data (signer : GoCryptoMessageSignerM) :
    (gocryptoxMessageSignerPublicM signer).data = signer.signer.pub.data := rfl
theorem gocryptoxDecrypterPublicM_apply (decrypter : GoCryptoDecrypterM) :
    gocryptoxDecrypterPublicM decrypter = decrypter.pub := rfl
theorem gocryptoxDecrypterPublicM_data (decrypter : GoCryptoDecrypterM) :
    (gocryptoxDecrypterPublicM decrypter).data = decrypter.pub.data := rfl
theorem gocryptoxEncapsulatorBytesM_apply (encapsulator : GoCryptoEncapsulatorM) :
    gocryptoxEncapsulatorBytesM encapsulator = encapsulator.keyBytes := rfl
theorem gocryptoxDecapsulatorEncapsulatorM_apply (decapsulator : GoCryptoDecapsulatorM) :
    gocryptoxDecapsulatorEncapsulatorM decapsulator = decapsulator.encapsulator := rfl

theorem gocryptoxApplySignM_apply (f : List Nat → GoCryptoSignerOptsM → Res (List Nat))
    (d : List Nat) (o : GoCryptoSignerOptsM) :
    gocryptoxApplySignM f d o = f d o := rfl
theorem gocryptoxApplySignMessageM_apply
    (f : List Nat → GoCryptoSignerOptsM → Res (List Nat))
    (m : List Nat) (o : GoCryptoSignerOptsM) :
    gocryptoxApplySignMessageM f m o = f m o := rfl
theorem gocryptoxApplyDecryptM_apply
    (f : List Nat → GoCryptoDecrypterOptsM → Res (List Nat))
    (m : List Nat) (o : GoCryptoDecrypterOptsM) :
    gocryptoxApplyDecryptM f m o = f m o := rfl
theorem gocryptoxApplyEncapsulateM_apply
    (f : Unit → Res (List Nat × List Nat)) :
    gocryptoxApplyEncapsulateM f = f () := rfl
theorem gocryptoxApplyDecapsulateM_apply (f : List Nat → Res (List Nat))
    (ct : List Nat) :
    gocryptoxApplyDecapsulateM f ct = f ct := rfl

theorem gocryptoxApplySignM_err (f : List Nat → GoCryptoSignerOptsM → Res (List Nat))
    (d : List Nat) (o : GoCryptoSignerOptsM) (msg : String)
    (h : f d o = .err msg) : gocryptoxApplySignM f d o = .err msg := h
theorem gocryptoxApplySignMessageM_err
    (f : List Nat → GoCryptoSignerOptsM → Res (List Nat))
    (m : List Nat) (o : GoCryptoSignerOptsM) (msg : String)
    (h : f m o = .err msg) : gocryptoxApplySignMessageM f m o = .err msg := h
theorem gocryptoxApplyDecryptM_err
    (f : List Nat → GoCryptoDecrypterOptsM → Res (List Nat))
    (m : List Nat) (o : GoCryptoDecrypterOptsM) (msg : String)
    (h : f m o = .err msg) : gocryptoxApplyDecryptM f m o = .err msg := h
theorem gocryptoxApplyEncapsulateM_err (f : Unit → Res (List Nat × List Nat))
    (msg : String) (h : f () = .err msg) :
    gocryptoxApplyEncapsulateM f = .err msg := h
theorem gocryptoxApplyDecapsulateM_err (f : List Nat → Res (List Nat))
    (ct : List Nat) (msg : String) (h : f ct = .err msg) :
    gocryptoxApplyDecapsulateM f ct = .err msg := h

theorem gocryptoxSignerSignM_apply (signer : GoCryptoSignerM)
    (digest : List Nat) (opts : GoCryptoSignerOptsM) :
    gocryptoxSignerSignM signer digest opts = signer.sign digest opts := rfl
theorem gocryptoxMessageSignerSignM_apply (signer : GoCryptoMessageSignerM)
    (digest : List Nat) (opts : GoCryptoSignerOptsM) :
    gocryptoxMessageSignerSignM signer digest opts =
      signer.signer.sign digest opts := rfl
theorem gocryptoxMessageSignerSignMessageM_apply (signer : GoCryptoMessageSignerM)
    (message : List Nat) (opts : GoCryptoSignerOptsM) :
    gocryptoxMessageSignerSignMessageM signer message opts =
      signer.signMessage message opts := rfl
theorem gocryptoxDecrypterDecryptM_apply (decrypter : GoCryptoDecrypterM)
    (message : List Nat) (opts : GoCryptoDecrypterOptsM) :
    gocryptoxDecrypterDecryptM decrypter message opts =
      decrypter.decrypt message opts := rfl
theorem gocryptoxEncapsulatorEncapsulateM_apply (encapsulator : GoCryptoEncapsulatorM) :
    gocryptoxEncapsulatorEncapsulateM encapsulator = encapsulator.encapsulate () := rfl
theorem gocryptoxDecapsulatorDecapsulateM_apply (decapsulator : GoCryptoDecapsulatorM)
    (ct : List Nat) :
    gocryptoxDecapsulatorDecapsulateM decapsulator ct =
      decapsulator.decapsulate ct := rfl

theorem gocryptoxSignMessageM_hash_zero (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) :
    gocryptoxSignMessageM impl signer message { hash := 0 } =
      signer.sign message { hash := 0 } := by
  simp [gocryptoxSignMessageM, gocryptoxApplySignM]

theorem gocryptoxSignMessageM_hash_zero_result (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) (res : Res (List Nat))
    (h : signer.sign message { hash := 0 } = res) :
    gocryptoxSignMessageM impl signer message { hash := 0 } = res := by
  rw [gocryptoxSignMessageM_hash_zero]
  exact h

theorem gocryptoxSignMessageM_hashed (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) (opts : GoCryptoSignerOptsM)
    (h : opts.hash ≠ 0) :
    gocryptoxSignMessageM impl signer message opts =
      (match gocryptoxHashSumM impl opts.hash message with
       | .ok digest => signer.sign digest opts
       | .err e => .err e) := by
  simp [gocryptoxSignMessageM, gocryptoxApplySignM, h]

theorem gocryptoxSignMessageM_sha256 (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) :
    gocryptoxSignMessageM impl signer message { hash := 5 } =
      signer.sign (impl.sha256 message) { hash := 5 } := by
  simp [gocryptoxSignMessageM, gocryptoxHashSumM, gocryptoxApplySignM]

theorem gocryptoxSignMessageM_md5 (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) :
    gocryptoxSignMessageM impl signer message { hash := 2 } =
      signer.sign (impl.md5 message) { hash := 2 } := by
  simp [gocryptoxSignMessageM, gocryptoxHashSumM, gocryptoxApplySignM]

theorem gocryptoxSignMessageM_md5sha1 (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) :
    gocryptoxSignMessageM impl signer message { hash := 8 } =
      signer.sign (impl.md5 message ++ impl.sha1 message) { hash := 8 } := by
  simp [gocryptoxSignMessageM, gocryptoxHashSumM, gocryptoxApplySignM]

theorem gocryptoxSignMessageM_sha256_err (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) (msg : String)
    (h : signer.sign (impl.sha256 message) { hash := 5 } = .err msg) :
    gocryptoxSignMessageM impl signer message { hash := 5 } = .err msg := by
  rw [gocryptoxSignMessageM_sha256]
  exact h

theorem gocryptoxSignMessageM_sha256_ok (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message sig : List Nat)
    (h : signer.sign (impl.sha256 message) { hash := 5 } = .ok sig) :
    gocryptoxSignMessageM impl signer message { hash := 5 } = .ok sig := by
  rw [gocryptoxSignMessageM_sha256]
  exact h

theorem gocryptoxSignMessageM_unavailable (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) (opts : GoCryptoSignerOptsM)
    (h0 : opts.hash ≠ 0) (ha : gocryptoxHashBuiltinAvailable opts.hash = false) :
    gocryptoxSignMessageM impl signer message opts =
      .err ("crypto: requested hash function unavailable: " ++
        gocryptoxHashString opts.hash) := by
  rw [gocryptoxSignMessageM_hashed impl signer message opts h0]
  rw [gocryptoxHashSumM_err_of_unavailable impl opts.hash message ha]

theorem gocryptoxSignMessageM_unavailable_md4 (impl : CryptoHashImplsM)
    (signer : GoCryptoSignerM) (message : List Nat) :
    gocryptoxSignMessageM impl signer message { hash := 1 } =
      .err ("crypto: requested hash function unavailable: " ++
        gocryptoxHashString 1) :=
  gocryptoxSignMessageM_unavailable impl signer message { hash := 1 }
    (by decide) gocryptoxHashBuiltinAvailable_1

end XDesign.Stdlib.Crypto3


