/-
  XDesign.Stdlib.QUIC
  -------------------
  Lean 4 models and machine-checked laws for the pure wire codec added to
  `stdlib/ext/tls/tls_quic.x`:

  * variable-length integers (RFC 9000 Section 16): minimal encoding,
    decode/encode roundtrip, truncation and non-minimal rejection, bounds;
  * QUIC frames (RFC 9000 Section 19): PADDING, PING, ACK/ACK-ECN,
    RESET_STREAM, STOP_SENDING, CRYPTO, NEW_TOKEN, STREAM, flow-control,
    NEW_CONNECTION_ID, RETIRE_CONNECTION_ID, PATH_CHALLENGE/PATH_RESPONSE,
    CONNECTION_CLOSE and HANDSHAKE_DONE encode/decode with validation;
  * transport parameters (RFC 9000 Section 18 / RFC 9001 Section 8.2):
    ordered unique parameter sequence encode/decode, duplicate rejection,
    and bounds checks for the defined parameters;
  * QUIC packet protection (RFC 9001 Sections 5.1-5.4, Appendix A):
    packet number length selection, truncated encode/decode roundtrip and
    bounds, nonce XOR construction and involution, HKDF-Expand-Label info
    encoding, header protection bit operations, key phase bit handling,
    and key/IV derivation structure and validation gates.

  Conventions
  * Bytes are `List Nat`; mask bytes with `% 256` where the X source uses
    `& 255`.
  * `Option` models X `Result` where only success/failure matters.
  * No Mathlib, no `sorry`, no `admit`, no `native_decide`, no custom axioms.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.QUIC

abbrev Bytes := List Nat

def ByteList (bs : Bytes) : Prop := ∀ b ∈ bs, b < 256

-- ===========================================================================
-- 1. Variable-length integers (RFC 9000 Section 16)
-- ===========================================================================

def varIntMax : Nat := 4611686018427387903 -- 2^62 - 1

def varIntLen (v : Nat) : Nat :=
  if v < 64 then 1
  else if v < 16384 then 2
  else if v < 1073741824 then 4
  else if v <= varIntMax then 8
  else 0

def encodeVarint (v : Nat) : Bytes :=
  if v < 64 then
    [v]
  else if v < 16384 then
    [64 + v / 256, v % 256]
  else if v < 1073741824 then
    [128 + v / 16777216, (v / 65536) % 256, (v / 256) % 256, v % 256]
  else if v <= varIntMax then
    [192 + v / 72057594037927936,
     (v / 281474976710656) % 256,
     (v / 1099511627776) % 256,
     (v / 4294967296) % 256,
     (v / 16777216) % 256,
     (v / 65536) % 256,
     (v / 256) % 256,
     v % 256]
  else
    []

def decodeVarint2 (b b1 : Nat) (rest : Bytes) : Option (Nat × Bytes) :=
  let hb := b % 256
  let v := (hb % 64) * 256 + (b1 % 256)
  if v < 64 then none else some (v, rest)

def decodeVarint4 (b b1 b2 b3 : Nat) (rest : Bytes) : Option (Nat × Bytes) :=
  let hb := b % 256
  let v := (hb % 64) * 16777216 + (b1 % 256) * 65536 +
           (b2 % 256) * 256 + (b3 % 256)
  if v < 16384 then none else some (v, rest)

def decodeVarint8 (b b1 b2 b3 b4 b5 b6 b7 : Nat) (rest : Bytes) : Option (Nat × Bytes) :=
  let hb := b % 256
  let v := (hb % 64) * 72057594037927936 +
           (b1 % 256) * 281474976710656 +
           (b2 % 256) * 1099511627776 +
           (b3 % 256) * 4294967296 +
           (b4 % 256) * 16777216 +
           (b5 % 256) * 65536 +
           (b6 % 256) * 256 +
           (b7 % 256)
  if v < 1073741824 then none else some (v, rest)

def decodeVarintRest1 (b : Nat) (rest : Bytes) : Option (Nat × Bytes) :=
  match rest with
  | b1 :: r => decodeVarint2 b b1 r
  | [] => none

def decodeVarintRest3 (b : Nat) (rest : Bytes) : Option (Nat × Bytes) :=
  match rest with
  | b1 :: b2 :: b3 :: r => decodeVarint4 b b1 b2 b3 r
  | _ => none

def decodeVarintRest7 (b : Nat) (rest : Bytes) : Option (Nat × Bytes) :=
  match rest with
  | b1 :: b2 :: b3 :: b4 :: b5 :: b6 :: b7 :: r => decodeVarint8 b b1 b2 b3 b4 b5 b6 b7 r
  | _ => none

def decodeVarint : Bytes → Option (Nat × Bytes)
  | [] => none
  | b :: rest =>
    let hb := b % 256
    let p := hb / 64
    if p = 0 then some (hb % 64, rest)
    else if p = 1 then decodeVarintRest1 b rest
    else if p = 2 then decodeVarintRest3 b rest
    else decodeVarintRest7 b rest

theorem varIntLen_one (v : Nat) (h : v < 64) : varIntLen v = 1 := by
  unfold varIntLen; simp [h]

theorem varIntLen_two (v : Nat) (h1 : ¬ v < 64) (h2 : v < 16384) : varIntLen v = 2 := by
  unfold varIntLen; simp [h1, h2]

theorem varIntLen_four (v : Nat) (h1 : ¬ v < 64) (h2 : ¬ v < 16384) (h3 : v < 1073741824) :
    varIntLen v = 4 := by
  unfold varIntLen; simp [h1, h2, h3]

theorem varIntLen_eight (v : Nat) (h1 : ¬ v < 64) (h2 : ¬ v < 16384)
    (h3 : ¬ v < 1073741824) (h4 : v <= varIntMax) : varIntLen v = 8 := by
  unfold varIntLen; simp [h1, h2, h3, h4]

theorem varIntLen_zero (v : Nat) (h : ¬ v <= varIntMax) : varIntLen v = 0 := by
  unfold varIntLen
  unfold varIntMax at h ⊢
  have h1 : ¬ v < 64 := by omega
  have h2 : ¬ v < 16384 := by omega
  have h3 : ¬ v < 1073741824 := by omega
  simp [h1, h2, h3, h]

theorem decodeVarint_enc1 (v : Nat) (rest : Bytes) (h : v < 64) :
    decodeVarint (encodeVarint v ++ rest) = some (v, rest) := by
  have he : encodeVarint v = [v] := by
    unfold encodeVarint; simp [h]
  rw [he]
  simp only [List.singleton_append, decodeVarint]
  have hv256 : v % 256 = v := Nat.mod_eq_of_lt (by omega)
  have hv64 : v % 64 = v := Nat.mod_eq_of_lt h
  have hdiv : v / 64 = 0 := Nat.div_eq_of_lt h
  simp [hv256, hv64, hdiv]

theorem decodeVarint_enc2 (v : Nat) (rest : Bytes) (h1 : ¬ v < 64) (h2 : v < 16384) :
    decodeVarint (encodeVarint v ++ rest) = some (v, rest) := by
  have he : encodeVarint v = [64 + v / 256, v % 256] := by
    unfold encodeVarint; simp [h1, h2]
  rw [he]
  simp only [List.cons_append, List.nil_append, decodeVarint, decodeVarintRest1, decodeVarint2]
  have hq : v / 256 < 64 := by omega
  have hb : (64 + v / 256) % 256 = 64 + v / 256 := Nat.mod_eq_of_lt (by omega)
  have hp : (64 + v / 256) / 64 = 1 := by omega
  have hm : (64 + v / 256) % 64 = v / 256 := by omega
  have hmod : (v % 256) % 256 = v % 256 := Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hv : (v / 256) * 256 + v % 256 = v := by omega
  simp [hb, hp, hm, hmod, hv]
  omega

theorem decodeVarint_enc4 (v : Nat) (rest : Bytes) (h1 : ¬ v < 64) (h2 : ¬ v < 16384)
    (h3 : v < 1073741824) :
    decodeVarint (encodeVarint v ++ rest) = some (v, rest) := by
  have he : encodeVarint v =
      [128 + v / 16777216, (v / 65536) % 256, (v / 256) % 256, v % 256] := by
    unfold encodeVarint; simp [h1, h2, h3]
  rw [he]
  simp only [List.cons_append, List.nil_append, decodeVarint, decodeVarintRest3, decodeVarint4]
  have hq : v / 16777216 < 64 := by omega
  have hb : (128 + v / 16777216) % 256 = 128 + v / 16777216 := Nat.mod_eq_of_lt (by omega)
  have hp : (128 + v / 16777216) / 64 = 2 := by omega
  have hm : (128 + v / 16777216) % 64 = v / 16777216 := by omega
  have hb1 : ((v / 65536) % 256) % 256 = (v / 65536) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb2 : ((v / 256) % 256) % 256 = (v / 256) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb3 : (v % 256) % 256 = v % 256 := Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hv : (v / 16777216) * 16777216 + ((v / 65536) % 256) * 65536 +
      ((v / 256) % 256) * 256 + v % 256 = v := by omega
  simp [hb, hp, hm, hb1, hb2, hb3, hv]
  omega

theorem decodeVarint_enc8 (v : Nat) (rest : Bytes) (h1 : ¬ v < 64) (h2 : ¬ v < 16384)
    (h3 : ¬ v < 1073741824) (h4 : v <= varIntMax) :
    decodeVarint (encodeVarint v ++ rest) = some (v, rest) := by
  have h4n : v <= 4611686018427387903 := by simpa [varIntMax] using h4
  have he : encodeVarint v =
      [192 + v / 72057594037927936,
       (v / 281474976710656) % 256,
       (v / 1099511627776) % 256,
       (v / 4294967296) % 256,
       (v / 16777216) % 256,
       (v / 65536) % 256,
       (v / 256) % 256,
       v % 256] := by
    unfold encodeVarint; simp [h1, h2, h3, h4]
  rw [he]
  simp only [List.cons_append, List.nil_append, decodeVarint, decodeVarintRest7, decodeVarint8]
  have hq : v / 72057594037927936 < 64 := by omega
  have hb : (192 + v / 72057594037927936) % 256 = 192 + v / 72057594037927936 :=
    Nat.mod_eq_of_lt (by omega)
  have hp : (192 + v / 72057594037927936) / 64 = 3 := by omega
  have hm : (192 + v / 72057594037927936) % 64 = v / 72057594037927936 := by omega
  have hb1 : ((v / 281474976710656) % 256) % 256 = (v / 281474976710656) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb2 : ((v / 1099511627776) % 256) % 256 = (v / 1099511627776) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb3 : ((v / 4294967296) % 256) % 256 = (v / 4294967296) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb4 : ((v / 16777216) % 256) % 256 = (v / 16777216) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb5 : ((v / 65536) % 256) % 256 = (v / 65536) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb6 : ((v / 256) % 256) % 256 = (v / 256) % 256 :=
    Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hb7 : (v % 256) % 256 = v % 256 := Nat.mod_eq_of_lt (Nat.mod_lt _ (by decide))
  have hv : (v / 72057594037927936) * 72057594037927936 +
      ((v / 281474976710656) % 256) * 281474976710656 +
      ((v / 1099511627776) % 256) * 1099511627776 +
      ((v / 4294967296) % 256) * 4294967296 +
      ((v / 16777216) % 256) * 16777216 +
      ((v / 65536) % 256) * 65536 +
      ((v / 256) % 256) * 256 + v % 256 = v := by omega
  simp [hb, hp, hm, hb1, hb2, hb3, hb4, hb5, hb6, hb7, hv]
  omega

theorem decodeVarint_encodeVarint (v : Nat) (rest : Bytes) (h : v <= varIntMax) :
    decodeVarint (encodeVarint v ++ rest) = some (v, rest) := by
  by_cases h1 : v < 64
  · exact decodeVarint_enc1 v rest h1
  · by_cases h2 : v < 16384
    · exact decodeVarint_enc2 v rest h1 h2
    · by_cases h3 : v < 1073741824
      · exact decodeVarint_enc4 v rest h1 h2 h3
      · exact decodeVarint_enc8 v rest h1 h2 h3 h

theorem encodeVarint_length (v : Nat) (h : v <= varIntMax) :
    (encodeVarint v).length = varIntLen v := by
  by_cases h1 : v < 64
  · unfold encodeVarint varIntLen
    simp [h1]
  · by_cases h2 : v < 16384
    · unfold encodeVarint varIntLen
      simp [h1, h2]
    · by_cases h3 : v < 1073741824
      · unfold encodeVarint varIntLen
        simp [h1, h2, h3]
      · unfold encodeVarint varIntLen
        simp [h1, h2, h3, h]

theorem encodeVarint_invalid (v : Nat) (h : ¬ v <= varIntMax) : encodeVarint v = [] := by
  unfold encodeVarint
  unfold varIntMax at h ⊢
  have h1 : ¬ v < 64 := by omega
  have h2 : ¬ v < 16384 := by omega
  have h3 : ¬ v < 1073741824 := by omega
  simp [h1, h2, h3, h]

theorem decodeVarint_nil : decodeVarint [] = none := by
  simp [decodeVarint]

theorem decodeVarint_trunc2 (b : Nat) :
    decodeVarint [b] = if ((b % 256) / 64) = 0 then some ((b % 256) % 64, []) else none := by
  unfold decodeVarint
  by_cases hp0 : (b % 256) / 64 = 0
  · simp [hp0]
  · simp [hp0, decodeVarintRest1, decodeVarintRest3, decodeVarintRest7]

-- A non-minimal 2-byte encoding of a value below 64 is rejected.
theorem decodeVarint_nonminimal_two (v : Nat) (rest : Bytes) (h : v < 64) :
    decodeVarint ((64 + v / 256) :: (v % 256) :: rest) = none := by
  have hv256 : v / 256 = 0 := Nat.div_eq_of_lt (by omega)
  have hb : (64 + v / 256) % 256 = 64 := by rw [hv256]
  have hmod : v % 256 = v := Nat.mod_eq_of_lt (by omega)
  simp [decodeVarint, decodeVarintRest1, decodeVarint2, hb, hmod, h]

theorem decodeVarint_nonminimal_four (v : Nat) (rest : Bytes) (h : v < 16384) :
    decodeVarint (128 :: (v / 65536) % 256 :: (v / 256) % 256 :: v % 256 :: rest) = none := by
  have hb : (128 : Nat) % 256 = 128 := by decide
  have hp : (128 : Nat) / 64 = 2 := by decide
  have hm : (128 : Nat) % 64 = 0 := by decide
  simp [decodeVarint, decodeVarintRest3, decodeVarint4, hb, hp, hm, h]
  omega

theorem decodeVarint_nonminimal_eight (v : Nat) (rest : Bytes) (h : v < 1073741824) :
    decodeVarint ((192 : Nat) :: (v / 281474976710656) % 256 :: (v / 1099511627776) % 256 ::
      (v / 4294967296) % 256 :: (v / 16777216) % 256 :: (v / 65536) % 256 ::
      (v / 256) % 256 :: v % 256 :: rest) = none := by
  have hb : (192 : Nat) % 256 = 192 := by decide
  have hp : (192 : Nat) / 64 = 3 := by decide
  have hm : (192 : Nat) % 64 = 0 := by decide
  simp [decodeVarint, decodeVarintRest7, decodeVarint8, hb, hp, hm, h]
  omega

-- Decoding never produces a value above the 62-bit maximum.
theorem decodeVarint2_value_le (b b1 : Nat) (rest : Bytes) (v : Nat) (r : Bytes)
    (h : decodeVarint2 b b1 rest = some (v, r)) : v <= varIntMax := by
  unfold varIntMax
  dsimp only [decodeVarint2] at h
  by_cases hlt : (b % 256) % 64 * 256 + b1 % 256 < 64
  · rw [if_pos hlt] at h
    cases h
  · simp only [if_neg hlt, Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨hv, _⟩
    have h1 : (b % 256) % 64 < 64 := Nat.mod_lt _ (by decide)
    have h2 : b1 % 256 < 256 := Nat.mod_lt _ (by decide)
    omega

theorem decodeVarint4_value_le (b b1 b2 b3 : Nat) (rest : Bytes) (v : Nat) (r : Bytes)
    (h : decodeVarint4 b b1 b2 b3 rest = some (v, r)) : v <= varIntMax := by
  unfold varIntMax
  dsimp only [decodeVarint4] at h
  by_cases hlt : (b % 256) % 64 * 16777216 + (b1 % 256) * 65536 +
      (b2 % 256) * 256 + b3 % 256 < 16384
  · rw [if_pos hlt] at h
    cases h
  · simp only [if_neg hlt, Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨hv, _⟩
    have h0 : (b % 256) % 64 < 64 := Nat.mod_lt _ (by decide)
    have h1 : b1 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h2 : b2 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h3 : b3 % 256 < 256 := Nat.mod_lt _ (by decide)
    omega

theorem decodeVarint8_value_le (b b1 b2 b3 b4 b5 b6 b7 : Nat) (rest : Bytes) (v : Nat) (r : Bytes)
    (h : decodeVarint8 b b1 b2 b3 b4 b5 b6 b7 rest = some (v, r)) : v <= varIntMax := by
  unfold varIntMax
  dsimp only [decodeVarint8] at h
  by_cases hlt : (b % 256) % 64 * 72057594037927936 +
      (b1 % 256) * 281474976710656 + (b2 % 256) * 1099511627776 +
      (b3 % 256) * 4294967296 + (b4 % 256) * 16777216 +
      (b5 % 256) * 65536 + (b6 % 256) * 256 + b7 % 256 < 1073741824
  · rw [if_pos hlt] at h
    cases h
  · simp only [if_neg hlt, Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨hv, _⟩
    have h0 : (b % 256) % 64 < 64 := Nat.mod_lt _ (by decide)
    have h1 : b1 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h2 : b2 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h3 : b3 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h4 : b4 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h5 : b5 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h6 : b6 % 256 < 256 := Nat.mod_lt _ (by decide)
    have h7 : b7 % 256 < 256 := Nat.mod_lt _ (by decide)
    omega

theorem decodeVarintRest1_value_le (b : Nat) (rest : Bytes) (v : Nat) (r : Bytes)
    (h : decodeVarintRest1 b rest = some (v, r)) : v <= varIntMax := by
  cases rest with
  | nil => simp [decodeVarintRest1] at h
  | cons b1 r1 =>
    simp only [decodeVarintRest1] at h
    exact decodeVarint2_value_le b b1 r1 v r h

theorem decodeVarintRest3_value_le (b : Nat) (rest : Bytes) (v : Nat) (r : Bytes)
    (h : decodeVarintRest3 b rest = some (v, r)) : v <= varIntMax := by
  cases rest with
  | nil => simp [decodeVarintRest3] at h
  | cons b1 r1 =>
    cases r1 with
    | nil => simp [decodeVarintRest3] at h
    | cons b2 r2 =>
      cases r2 with
      | nil => simp [decodeVarintRest3] at h
      | cons b3 r3 =>
        simp only [decodeVarintRest3] at h
        exact decodeVarint4_value_le b b1 b2 b3 r3 v r h

theorem decodeVarintRest7_value_le (b : Nat) (rest : Bytes) (v : Nat) (r : Bytes)
    (h : decodeVarintRest7 b rest = some (v, r)) : v <= varIntMax := by
  cases rest with
  | nil => simp [decodeVarintRest7] at h
  | cons b1 r1 =>
    cases r1 with
    | nil => simp [decodeVarintRest7] at h
    | cons b2 r2 =>
      cases r2 with
      | nil => simp [decodeVarintRest7] at h
      | cons b3 r3 =>
        cases r3 with
        | nil => simp [decodeVarintRest7] at h
        | cons b4 r4 =>
          cases r4 with
          | nil => simp [decodeVarintRest7] at h
          | cons b5 r5 =>
            cases r5 with
            | nil => simp [decodeVarintRest7] at h
            | cons b6 r6 =>
              cases r6 with
              | nil => simp [decodeVarintRest7] at h
              | cons b7 r7 =>
                simp only [decodeVarintRest7] at h
                exact decodeVarint8_value_le b b1 b2 b3 b4 b5 b6 b7 r7 v r h

theorem decodeVarint_value_le (bs : Bytes) (v : Nat) (rest : Bytes)
    (h : decodeVarint bs = some (v, rest)) : v <= varIntMax := by
  cases bs with
  | nil => simp [decodeVarint] at h
  | cons b rest' =>
    unfold decodeVarint at h
    dsimp only at h
    by_cases hp0 : (b % 256) / 64 = 0
    · simp only [if_pos hp0, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hv, _⟩
      have hb64 : (b % 256) % 64 < 64 := Nat.mod_lt _ (by decide)
      rw [← hv]
      unfold varIntMax
      omega
    · by_cases hp1 : (b % 256) / 64 = 1
      · simp only [if_neg hp0, if_pos hp1] at h
        exact decodeVarintRest1_value_le b rest' v rest h
      · by_cases hp2 : (b % 256) / 64 = 2
        · simp only [if_neg hp0, if_neg hp1, if_pos hp2] at h
          exact decodeVarintRest3_value_le b rest' v rest h
        · simp only [if_neg hp0, if_neg hp1, if_neg hp2] at h
          exact decodeVarintRest7_value_le b rest' v rest h

theorem decodeVarint_enc_rest (v : Nat) (rest : Bytes) (h : v <= varIntMax) :
    decodeVarint (encodeVarint v ++ rest) = some (v, rest) :=
  decodeVarint_encodeVarint v rest h

theorem decodeVarint_encodeVarint_nil (v : Nat) (h : v <= varIntMax) :
    decodeVarint (encodeVarint v) = some (v, []) := by
  simpa using decodeVarint_encodeVarint v [] h

-- ===========================================================================
-- 2. QUIC frames (RFC 9000 Section 19)
-- ===========================================================================

def maxStreamsLimit : Nat := 1152921504606846976 -- 2^60

inductive Frame where
  | padding
  | ping
  | ack (largest delay firstRange : Nat) (ranges : List (Nat × Nat))
      (ect0 ect1 ce : Nat) (ecn : Bool)
  | resetStream (streamId err finalSize : Nat)
  | stopSending (streamId err : Nat)
  | crypto (offset : Nat) (data : Bytes)
  | newToken (token : Bytes)
  | stream (flags : Nat) (streamId offset : Nat) (data : Bytes)
  | maxData (v : Nat)
  | maxStreamData (streamId v : Nat)
  | maxStreams (v : Nat) (bidi : Bool)
  | dataBlocked (v : Nat)
  | streamDataBlocked (streamId v : Nat)
  | streamsBlocked (v : Nat) (bidi : Bool)
  | newConnectionId (seq retire : Nat) (cid token : Bytes)
  | retireConnectionId (seq : Nat)
  | pathChallenge (data : Bytes)
  | pathResponse (data : Bytes)
  | connectionClose (err frameType : Nat) (reason : Bytes) (app : Bool)
  | handshakeDone

def ackRangesStep : Nat → List (Nat × Nat) → Bool
  | _, [] => true
  | smallest, (gap, len) :: rs =>
      if smallest < gap + 2 then false
      else
        let nextLargest := smallest - gap - 2
        if len > nextLargest then false
        else ackRangesStep (nextLargest - len) rs

def ackRangesValid (largest firstRange : Nat) (ranges : List (Nat × Nat)) : Bool :=
  decide (firstRange <= largest) && ackRangesStep (largest - firstRange) ranges

def encodeAckRanges : List (Nat × Nat) → Bytes
  | [] => []
  | (g, l) :: tl => encodeVarint g ++ encodeVarint l ++ encodeAckRanges tl

def encodeFrame : Frame → Bytes
  | Frame.padding => [0]
  | Frame.ping => [1]
  | Frame.handshakeDone => [30]
  | Frame.ack largest delay firstRange ranges ect0 ect1 ce ecn =>
      [if ecn then 3 else 2] ++ encodeVarint largest ++ encodeVarint delay ++
      encodeVarint ranges.length ++ encodeVarint firstRange ++
      encodeAckRanges ranges ++
      (if ecn then encodeVarint ect0 ++ encodeVarint ect1 ++ encodeVarint ce else [])
  | Frame.resetStream sid err fs =>
      [4] ++ encodeVarint sid ++ encodeVarint err ++ encodeVarint fs
  | Frame.stopSending sid err => [5] ++ encodeVarint sid ++ encodeVarint err
  | Frame.crypto off data => [6] ++ encodeVarint off ++ encodeVarint data.length ++ data
  | Frame.newToken token => [7] ++ encodeVarint token.length ++ token
  | Frame.stream flags sid off data =>
      [8 + flags] ++ encodeVarint sid ++
      (if flags / 4 % 2 = 1 then encodeVarint off else []) ++
      (if flags / 2 % 2 = 1 then encodeVarint data.length else []) ++ data
  | Frame.maxData v => [16] ++ encodeVarint v
  | Frame.maxStreamData sid v => [17] ++ encodeVarint sid ++ encodeVarint v
  | Frame.maxStreams v bidi => [if bidi then 18 else 19] ++ encodeVarint v
  | Frame.dataBlocked v => [20] ++ encodeVarint v
  | Frame.streamDataBlocked sid v => [21] ++ encodeVarint sid ++ encodeVarint v
  | Frame.streamsBlocked v bidi => [if bidi then 22 else 23] ++ encodeVarint v
  | Frame.newConnectionId seq retire cid token =>
      [24] ++ encodeVarint seq ++ encodeVarint retire ++ [cid.length] ++ cid ++ token
  | Frame.retireConnectionId seq => [25] ++ encodeVarint seq
  | Frame.pathChallenge data => [26] ++ data
  | Frame.pathResponse data => [27] ++ data
  | Frame.connectionClose err ftype reason app =>
      [if app then 29 else 28] ++ encodeVarint err ++
      (if app then [] else encodeVarint ftype) ++
      encodeVarint reason.length ++ reason

def takeBytes (n : Nat) (bs : Bytes) : Option (Bytes × Bytes) :=
  if bs.length >= n then some (bs.take n, bs.drop n) else none

theorem takeBytes_append (a b : Bytes) :
    takeBytes a.length (a ++ b) = some (a, b) := by
  unfold takeBytes
  have hlen : (a ++ b).length >= a.length := by simp
  simp [hlen, List.take_left, List.drop_left]

theorem takeBytes_self (a : Bytes) : takeBytes a.length a = some (a, []) := by
  unfold takeBytes
  simp

theorem takeBytes_of_length (n : Nat) (a : Bytes) (h : a.length = n) :
    takeBytes n a = some (a, []) := by
  rw [← h]
  exact takeBytes_self a

def decodeOne (k : Nat → Frame) (rest : Bytes) : Option (Frame × Bytes) :=
  match decodeVarint rest with
  | none => none
  | some (a, r1) => some (k a, r1)

def decodeTwo (k : Nat → Nat → Frame) (rest : Bytes) : Option (Frame × Bytes) :=
  match decodeVarint rest with
  | none => none
  | some (a, r1) =>
    match decodeVarint r1 with
    | none => none
    | some (b, r2) => some (k a b, r2)

def decodeThree (k : Nat → Nat → Nat → Frame) (rest : Bytes) : Option (Frame × Bytes) :=
  match decodeVarint rest with
  | none => none
  | some (a, r1) =>
    match decodeVarint r1 with
    | none => none
    | some (b, r2) =>
      match decodeVarint r2 with
      | none => none
      | some (c, r3) => some (k a b c, r3)

def decodeAckRanges : Nat → Bytes → Option (List (Nat × Nat) × Bytes)
  | 0, bs => some ([], bs)
  | n + 1, bs =>
    match decodeVarint bs with
    | none => none
    | some (gap, r1) =>
      match decodeVarint r1 with
      | none => none
      | some (len, r2) =>
        match decodeAckRanges n r2 with
        | none => none
        | some (rs, r3) => some ((gap, len) :: rs, r3)

def decodeAck (ecn : Bool) (rest : Bytes) : Option (Frame × Bytes) :=
  match decodeVarint rest with
  | none => none
  | some (largest, r1) =>
    match decodeVarint r1 with
    | none => none
    | some (delay, r2) =>
      match decodeVarint r2 with
      | none => none
      | some (count, r3) =>
        match decodeVarint r3 with
        | none => none
        | some (firstRange, r4) =>
          match decodeAckRanges count r4 with
          | none => none
          | some (ranges, r5) =>
            if !ackRangesValid largest firstRange ranges then none
            else if ecn then
              match decodeVarint r5 with
              | none => none
              | some (ect0, r6) =>
                match decodeVarint r6 with
                | none => none
                | some (ect1, r7) =>
                  match decodeVarint r7 with
                  | none => none
                  | some (ce, r8) =>
                    some (Frame.ack largest delay firstRange ranges ect0 ect1 ce true, r8)
            else some (Frame.ack largest delay firstRange ranges 0 0 0 false, r5)

def decodeStream (flags : Nat) (rest : Bytes) : Option (Frame × Bytes) :=
  match decodeVarint rest with
  | none => none
  | some (sid, r1) =>
    if flags / 4 % 2 = 1 then
      match decodeVarint r1 with
      | none => none
      | some (off, r2) =>
        if flags / 2 % 2 = 1 then
          match decodeVarint r2 with
          | none => none
          | some (dlen, r3) =>
            match takeBytes dlen r3 with
            | none => none
            | some (data, r4) => some (Frame.stream flags sid off data, r4)
        else some (Frame.stream flags sid off r2, [])
    else if flags / 2 % 2 = 1 then
      match decodeVarint r1 with
      | none => none
      | some (dlen, r2) =>
        match takeBytes dlen r2 with
        | none => none
        | some (data, r3) => some (Frame.stream flags sid 0 data, r3)
    else some (Frame.stream flags sid 0 r1, [])

def decodeNewConnectionId (rest : Bytes) : Option (Frame × Bytes) :=
  match decodeVarint rest with
  | none => none
  | some (seq, r1) =>
    match decodeVarint r1 with
    | none => none
    | some (retire, r2) =>
      if retire > seq then none
      else match r2 with
        | [] => none
        | b :: r3 =>
          let cidLen := b % 256
          if cidLen < 1 then none
          else if cidLen > 20 then none
          else match takeBytes cidLen r3 with
            | none => none
            | some (cid, r4) =>
              match takeBytes 16 r4 with
              | none => none
              | some (token, r5) =>
                some (Frame.newConnectionId seq retire cid token, r5)

def decodeConnectionClose (app : Bool) (rest : Bytes) : Option (Frame × Bytes) :=
  match decodeVarint rest with
  | none => none
  | some (err, r1) =>
    match (if app then some (0, r1) else
      match decodeVarint r1 with
      | none => none
      | some (ft, r2) => some (ft, r2)) with
    | none => none
    | some (ft, r2) =>
      match decodeVarint r2 with
      | none => none
      | some (rlen, r3) =>
        if rlen > 1023 then none
        else match takeBytes rlen r3 with
          | none => none
          | some (reason, r4) => some (Frame.connectionClose err ft reason app, r4)

def decodeFrame : Bytes → Option (Frame × Bytes)
  | [] => none
  | b :: rest =>
    let t := b % 256
    if 8 <= t ∧ t <= 15 then decodeStream (t - 8) rest
    else match t with
      | 0 => some (Frame.padding, rest)
      | 1 => some (Frame.ping, rest)
      | 2 => decodeAck false rest
      | 3 => decodeAck true rest
      | 4 => decodeThree (fun sid err fs => Frame.resetStream sid err fs) rest
      | 5 => decodeTwo (fun sid err => Frame.stopSending sid err) rest
      | 6 =>
        match decodeVarint rest with
        | none => none
        | some (off, r1) =>
          match decodeVarint r1 with
          | none => none
          | some (dlen, r2) =>
            match takeBytes dlen r2 with
            | none => none
            | some (data, r3) => some (Frame.crypto off data, r3)
      | 7 =>
        match decodeVarint rest with
        | none => none
        | some (tlen, r1) =>
          if tlen = 0 then none
          else match takeBytes tlen r1 with
            | none => none
            | some (token, r2) => some (Frame.newToken token, r2)
      | 16 => decodeOne (fun v => Frame.maxData v) rest
      | 17 => decodeTwo (fun sid v => Frame.maxStreamData sid v) rest
      | 18 =>
        match decodeVarint rest with
        | none => none
        | some (v, r1) =>
          if v > maxStreamsLimit then none else some (Frame.maxStreams v true, r1)
      | 19 =>
        match decodeVarint rest with
        | none => none
        | some (v, r1) =>
          if v > maxStreamsLimit then none else some (Frame.maxStreams v false, r1)
      | 20 => decodeOne (fun v => Frame.dataBlocked v) rest
      | 21 => decodeTwo (fun sid v => Frame.streamDataBlocked sid v) rest
      | 22 =>
        match decodeVarint rest with
        | none => none
        | some (v, r1) =>
          if v > maxStreamsLimit then none else some (Frame.streamsBlocked v true, r1)
      | 23 =>
        match decodeVarint rest with
        | none => none
        | some (v, r1) =>
          if v > maxStreamsLimit then none else some (Frame.streamsBlocked v false, r1)
      | 24 => decodeNewConnectionId rest
      | 25 => decodeOne (fun seq => Frame.retireConnectionId seq) rest
      | 26 =>
        match takeBytes 8 rest with
        | none => none
        | some (data, r1) => some (Frame.pathChallenge data, r1)
      | 27 =>
        match takeBytes 8 rest with
        | none => none
        | some (data, r1) => some (Frame.pathResponse data, r1)
      | 28 => decodeConnectionClose false rest
      | 29 => decodeConnectionClose true rest
      | 30 => some (Frame.handshakeDone, rest)
      | _ => none

def FrameValid : Frame → Prop
  | Frame.padding => True
  | Frame.ping => True
  | Frame.handshakeDone => True
  | Frame.ack largest delay firstRange ranges ect0 ect1 ce ecn =>
      largest <= varIntMax ∧ delay <= varIntMax ∧ firstRange <= varIntMax ∧
      ect0 <= varIntMax ∧ ect1 <= varIntMax ∧ ce <= varIntMax ∧
      ranges.length <= varIntMax ∧
      ackRangesValid largest firstRange ranges = true ∧
      ∀ g l, (g, l) ∈ ranges → g <= varIntMax ∧ l <= varIntMax
  | Frame.resetStream sid err fs => sid <= varIntMax ∧ err <= varIntMax ∧ fs <= varIntMax
  | Frame.stopSending sid err => sid <= varIntMax ∧ err <= varIntMax
  | Frame.crypto off data => off <= varIntMax ∧ data.length <= varIntMax
  | Frame.newToken token => token ≠ [] ∧ token.length <= varIntMax
  | Frame.stream flags sid off data =>
      flags <= 7 ∧ sid <= varIntMax ∧ off <= varIntMax ∧ data.length <= varIntMax ∧
      (flags / 4 % 2 = 0 → off = 0)
  | Frame.maxData v => v <= varIntMax
  | Frame.maxStreamData sid v => sid <= varIntMax ∧ v <= varIntMax
  | Frame.maxStreams v bidi => v <= maxStreamsLimit
  | Frame.dataBlocked v => v <= varIntMax
  | Frame.streamDataBlocked sid v => sid <= varIntMax ∧ v <= varIntMax
  | Frame.streamsBlocked v bidi => v <= maxStreamsLimit
  | Frame.newConnectionId seq retire cid token =>
      seq <= varIntMax ∧ retire <= varIntMax ∧ retire <= seq ∧
      1 <= cid.length ∧ cid.length <= 20 ∧ token.length = 16
  | Frame.retireConnectionId seq => seq <= varIntMax
  | Frame.pathChallenge data => data.length = 8
  | Frame.pathResponse data => data.length = 8
  | Frame.connectionClose err ftype reason app =>
      err <= varIntMax ∧ ftype <= varIntMax ∧ reason.length <= 1023 ∧
      (app = true → ftype = 0)

-- Frame encode/decode laws.

theorem decodeFrame_padding : decodeFrame (encodeFrame Frame.padding) = some (Frame.padding, []) := by
  simp [encodeFrame, decodeFrame]

theorem decodeFrame_ping : decodeFrame (encodeFrame Frame.ping) = some (Frame.ping, []) := by
  simp [encodeFrame, decodeFrame]

theorem decodeFrame_handshakeDone :
    decodeFrame (encodeFrame Frame.handshakeDone) = some (Frame.handshakeDone, []) := by
  simp [encodeFrame, decodeFrame]

theorem decodeFrame_maxData (v : Nat) (h : v <= varIntMax) :
    decodeFrame (encodeFrame (Frame.maxData v)) = some (Frame.maxData v, []) := by
  simp [encodeFrame, decodeFrame, decodeOne, decodeVarint_encodeVarint_nil v h]

theorem decodeFrame_maxStreamData (sid v : Nat) (hs : sid <= varIntMax) (hv : v <= varIntMax) :
    decodeFrame (encodeFrame (Frame.maxStreamData sid v)) =
      some (Frame.maxStreamData sid v, []) := by
  simp [encodeFrame, decodeFrame, decodeTwo, decodeVarint_encodeVarint sid (encodeVarint v) hs,
    decodeVarint_encodeVarint_nil v hv]

theorem decodeFrame_dataBlocked (v : Nat) (h : v <= varIntMax) :
    decodeFrame (encodeFrame (Frame.dataBlocked v)) = some (Frame.dataBlocked v, []) := by
  simp [encodeFrame, decodeFrame, decodeOne, decodeVarint_encodeVarint_nil v h]

theorem decodeFrame_streamDataBlocked (sid v : Nat) (hs : sid <= varIntMax) (hv : v <= varIntMax) :
    decodeFrame (encodeFrame (Frame.streamDataBlocked sid v)) =
      some (Frame.streamDataBlocked sid v, []) := by
  simp [encodeFrame, decodeFrame, decodeTwo, decodeVarint_encodeVarint sid (encodeVarint v) hs,
    decodeVarint_encodeVarint_nil v hv]

theorem decodeFrame_retireConnectionId (seq : Nat) (h : seq <= varIntMax) :
    decodeFrame (encodeFrame (Frame.retireConnectionId seq)) =
      some (Frame.retireConnectionId seq, []) := by
  simp [encodeFrame, decodeFrame, decodeOne, decodeVarint_encodeVarint_nil seq h]

theorem decodeFrame_maxStreams (v : Nat) (bidi : Bool) (h : v <= maxStreamsLimit) :
    decodeFrame (encodeFrame (Frame.maxStreams v bidi)) =
      some (Frame.maxStreams v bidi, []) := by
  have hv' : v <= varIntMax := by
    have hmax : maxStreamsLimit <= varIntMax := by
      unfold maxStreamsLimit varIntMax; omega
    omega
  have hnot : ¬ v > maxStreamsLimit := Nat.not_lt.mpr h
  cases bidi <;> simp [encodeFrame, decodeFrame, hnot, decodeVarint_encodeVarint_nil v hv']

theorem decodeFrame_resetStream (sid err fs : Nat) (hs : sid <= varIntMax)
    (he : err <= varIntMax) (hf : fs <= varIntMax) :
    decodeFrame (encodeFrame (Frame.resetStream sid err fs)) =
      some (Frame.resetStream sid err fs, []) := by
  simp [encodeFrame, decodeFrame, decodeThree,
    decodeVarint_encodeVarint sid (encodeVarint err ++ encodeVarint fs) hs,
    decodeVarint_encodeVarint err (encodeVarint fs) he,
    decodeVarint_encodeVarint_nil fs hf]

theorem decodeFrame_stopSending (sid err : Nat) (hs : sid <= varIntMax)
    (he : err <= varIntMax) :
    decodeFrame (encodeFrame (Frame.stopSending sid err)) =
      some (Frame.stopSending sid err, []) := by
  simp [encodeFrame, decodeFrame, decodeTwo,
    decodeVarint_encodeVarint sid (encodeVarint err) hs,
    decodeVarint_encodeVarint_nil err he]

theorem decodeFrame_crypto (off : Nat) (data : Bytes) (ho : off <= varIntMax)
    (hd : data.length <= varIntMax) :
    decodeFrame (encodeFrame (Frame.crypto off data)) =
      some (Frame.crypto off data, []) := by
  simp [encodeFrame, decodeFrame, takeBytes_self,
    decodeVarint_encodeVarint off (encodeVarint data.length ++ data) ho,
    decodeVarint_encodeVarint data.length data hd]

theorem decodeFrame_newToken (token : Bytes) (hne : token ≠ [])
    (hlen : token.length <= varIntMax) :
    decodeFrame (encodeFrame (Frame.newToken token)) =
      some (Frame.newToken token, []) := by
  have hlen_ne : token.length ≠ 0 := by
    cases token with
    | nil => exact absurd rfl hne
    | cons _ _ => simp
  simp [encodeFrame, decodeFrame, takeBytes_self, hlen_ne,
    decodeVarint_encodeVarint token.length token hlen]

theorem decodeFrame_newConnectionId (seq retire : Nat) (cid token : Bytes)
    (hs : seq <= varIntMax) (hr : retire <= varIntMax) (hle : retire <= seq)
    (hcl : 1 <= cid.length) (hch : cid.length <= 20) (htok : token.length = 16) :
    decodeFrame (encodeFrame (Frame.newConnectionId seq retire cid token)) =
      some (Frame.newConnectionId seq retire cid token, []) := by
  have hnot : ¬ retire > seq := Nat.not_lt.mpr hle
  have hmod : cid.length % 256 = cid.length := Nat.mod_eq_of_lt (by omega)
  have h1 : ¬ cid.length < 1 := Nat.not_lt.mpr hcl
  have h2 : ¬ cid.length > 20 := Nat.not_lt.mpr hch
  have hseq := decodeVarint_encodeVarint seq
    (encodeVarint retire ++ (cid.length :: (cid ++ token))) hs
  have hret := decodeVarint_encodeVarint retire (cid.length :: (cid ++ token)) hr
  simp [encodeFrame, decodeFrame, decodeNewConnectionId, takeBytes_append,
    takeBytes_of_length 16 token htok, hnot, hmod, h1, h2, hseq, hret]

theorem decodeFrame_pathChallenge (data : Bytes) (h : data.length = 8) :
    decodeFrame (encodeFrame (Frame.pathChallenge data)) =
      some (Frame.pathChallenge data, []) := by
  simp [encodeFrame, decodeFrame, takeBytes_of_length 8 data h]

theorem decodeFrame_pathResponse (data : Bytes) (h : data.length = 8) :
    decodeFrame (encodeFrame (Frame.pathResponse data)) =
      some (Frame.pathResponse data, []) := by
  simp [encodeFrame, decodeFrame, takeBytes_of_length 8 data h]

theorem decodeFrame_connectionClose_transport (err ftype : Nat) (reason : Bytes)
    (he : err <= varIntMax) (hf : ftype <= varIntMax) (hr : reason.length <= 1023)
    (hrv : reason.length <= varIntMax) :
    decodeFrame (encodeFrame (Frame.connectionClose err ftype reason false)) =
      some (Frame.connectionClose err ftype reason false, []) := by
  have hnot : ¬ reason.length > 1023 := Nat.not_lt.mpr hr
  simp [encodeFrame, decodeFrame, decodeConnectionClose, takeBytes_self, hnot,
    decodeVarint_encodeVarint err (encodeVarint ftype ++ (encodeVarint reason.length ++ reason)) he,
    decodeVarint_encodeVarint ftype (encodeVarint reason.length ++ reason) hf,
    decodeVarint_encodeVarint reason.length reason hrv]

theorem decodeFrame_connectionClose_app (err : Nat) (reason : Bytes)
    (he : err <= varIntMax) (hr : reason.length <= 1023) (hrv : reason.length <= varIntMax) :
    decodeFrame (encodeFrame (Frame.connectionClose err 0 reason true)) =
      some (Frame.connectionClose err 0 reason true, []) := by
  have hnot : ¬ reason.length > 1023 := Nat.not_lt.mpr hr
  simp [encodeFrame, decodeFrame, decodeConnectionClose, takeBytes_self, hnot,
    decodeVarint_encodeVarint err (encodeVarint reason.length ++ reason) he,
    decodeVarint_encodeVarint reason.length reason hrv]

theorem decodeFrame_maxStreams_bidi (v : Nat) (h : v <= maxStreamsLimit) :
    decodeFrame (encodeFrame (Frame.maxStreams v true)) =
      some (Frame.maxStreams v true, []) :=
  decodeFrame_maxStreams v true h

theorem decodeFrame_streamsBlocked (v : Nat) (bidi : Bool) (h : v <= maxStreamsLimit) :
    decodeFrame (encodeFrame (Frame.streamsBlocked v bidi)) =
      some (Frame.streamsBlocked v bidi, []) := by
  have hv' : v <= varIntMax := by
    have hmax : maxStreamsLimit <= varIntMax := by
      unfold maxStreamsLimit varIntMax; omega
    omega
  have hnot : ¬ v > maxStreamsLimit := Nat.not_lt.mpr h
  cases bidi <;> simp [encodeFrame, decodeFrame, hnot, decodeVarint_encodeVarint_nil v hv']

theorem decodeFrame_stream (flags sid off : Nat) (data : Bytes)
    (hflags : flags <= 7) (hs : sid <= varIntMax) (ho : off <= varIntMax)
    (hd : data.length <= varIntMax) (hoff : flags / 4 % 2 = 0 → off = 0) :
    decodeFrame (encodeFrame (Frame.stream flags sid off data)) =
      some (Frame.stream flags sid off data, []) := by
  have hbyte : (8 + flags) % 256 = 8 + flags := Nat.mod_eq_of_lt (by omega)
  have hcond : 8 <= 8 + flags ∧ 8 + flags <= 15 := by omega
  have hsub : 8 + flags - 8 = flags := by omega
  by_cases h4 : flags / 4 % 2 = 1
  · by_cases h2 : flags / 2 % 2 = 1
    · have hs1 := decodeVarint_encodeVarint sid
        (encodeVarint off ++ (encodeVarint data.length ++ data)) hs
      have ho1 := decodeVarint_encodeVarint off (encodeVarint data.length ++ data) ho
      have hd1 := decodeVarint_encodeVarint data.length data hd
      simp [encodeFrame, decodeFrame, decodeStream, hbyte, hcond, hsub, h4, h2,
        hs1, ho1, hd1, takeBytes_self]
    · have hs1 := decodeVarint_encodeVarint sid (encodeVarint off ++ data) hs
      have ho1 := decodeVarint_encodeVarint off data ho
      simp [encodeFrame, decodeFrame, decodeStream, hbyte, hcond, hsub, h4, h2, hs1, ho1]
  · have hlt := Nat.mod_lt (flags / 4) (by decide : 0 < 2)
    have h4z : flags / 4 % 2 = 0 := by omega
    have hoff0 : off = 0 := hoff h4z
    subst hoff0
    by_cases h2 : flags / 2 % 2 = 1
    · have hs1 := decodeVarint_encodeVarint sid (encodeVarint data.length ++ data) hs
      have hd1 := decodeVarint_encodeVarint data.length data hd
      simp [encodeFrame, decodeFrame, decodeStream, hbyte, hcond, hsub, h4, h2,
        hs1, hd1, takeBytes_self]
    · have hs1 := decodeVarint_encodeVarint sid data hs
      simp [encodeFrame, decodeFrame, decodeStream, hbyte, hcond, hsub, h4, h2, hs1]

theorem decodeAckRanges_encode (ranges : List (Nat × Nat)) (rest : Bytes)
    (h : ∀ g l, (g, l) ∈ ranges → g <= varIntMax ∧ l <= varIntMax) :
    decodeAckRanges ranges.length (encodeAckRanges ranges ++ rest) = some (ranges, rest) := by
  induction ranges generalizing rest with
  | nil => simp [encodeAckRanges, decodeAckRanges]
  | cons hd tl ih =>
    rcases hd with ⟨g, l⟩
    have hg : g <= varIntMax := (h g l (by simp)).1
    have hl : l <= varIntMax := (h g l (by simp)).2
    have htl : ∀ g' l', (g', l') ∈ tl → g' <= varIntMax ∧ l' <= varIntMax := by
      intro g' l' hm
      exact h g' l' (by simp [hm])
    have hg_step := decodeVarint_encodeVarint g
      (encodeVarint l ++ (encodeAckRanges tl ++ rest)) hg
    have hl_step := decodeVarint_encodeVarint l (encodeAckRanges tl ++ rest) hl
    simp [encodeAckRanges, decodeAckRanges, hg_step, hl_step, ih rest htl]

theorem decodeFrame_ack_plain (largest delay firstRange : Nat) (ranges : List (Nat × Nat))
    (hl : largest <= varIntMax) (hd : delay <= varIntMax) (hf : firstRange <= varIntMax)
    (hlen : ranges.length <= varIntMax)
    (hvalid : ackRangesValid largest firstRange ranges = true)
    (hranges : ∀ g l, (g, l) ∈ ranges → g <= varIntMax ∧ l <= varIntMax) :
    decodeFrame (encodeFrame (Frame.ack largest delay firstRange ranges 0 0 0 false)) =
      some (Frame.ack largest delay firstRange ranges 0 0 0 false, []) := by
  have hv' := hvalid
  simp [ackRangesValid] at hv'
  rcases hv' with ⟨hle, hstep⟩
  have hlargest := decodeVarint_encodeVarint largest
    (encodeVarint delay ++ (encodeVarint ranges.length ++
      (encodeVarint firstRange ++ encodeAckRanges ranges))) hl
  have hdelay := decodeVarint_encodeVarint delay
    (encodeVarint ranges.length ++ (encodeVarint firstRange ++ encodeAckRanges ranges)) hd
  have hcount := decodeVarint_encodeVarint ranges.length
    (encodeVarint firstRange ++ encodeAckRanges ranges) hlen
  have hfirst := decodeVarint_encodeVarint firstRange (encodeAckRanges ranges) hf
  have hr0 : decodeAckRanges ranges.length (encodeAckRanges ranges) = some (ranges, []) := by
    simpa using decodeAckRanges_encode ranges [] hranges
  simp [encodeFrame, decodeFrame, decodeAck, hlargest, hdelay, hcount, hfirst,
    hr0, hle, hstep, hvalid]

theorem decodeFrame_ack_ecn (largest delay firstRange ect0 ect1 ce : Nat)
    (ranges : List (Nat × Nat))
    (hl : largest <= varIntMax) (hd : delay <= varIntMax) (hf : firstRange <= varIntMax)
    (he0 : ect0 <= varIntMax) (he1 : ect1 <= varIntMax) (hec : ce <= varIntMax)
    (hlen : ranges.length <= varIntMax)
    (hvalid : ackRangesValid largest firstRange ranges = true)
    (hranges : ∀ g l, (g, l) ∈ ranges → g <= varIntMax ∧ l <= varIntMax) :
    decodeFrame (encodeFrame (Frame.ack largest delay firstRange ranges ect0 ect1 ce true)) =
      some (Frame.ack largest delay firstRange ranges ect0 ect1 ce true, []) := by
  have hv' := hvalid
  simp [ackRangesValid] at hv'
  rcases hv' with ⟨hle, hstep⟩
  have hlargest := decodeVarint_encodeVarint largest
    (encodeVarint delay ++ (encodeVarint ranges.length ++
      (encodeVarint firstRange ++ (encodeAckRanges ranges ++
        (encodeVarint ect0 ++ (encodeVarint ect1 ++ encodeVarint ce)))))) hl
  have hdelay := decodeVarint_encodeVarint delay
    (encodeVarint ranges.length ++ (encodeVarint firstRange ++ (encodeAckRanges ranges ++
      (encodeVarint ect0 ++ (encodeVarint ect1 ++ encodeVarint ce))))) hd
  have hcount := decodeVarint_encodeVarint ranges.length
    (encodeVarint firstRange ++ (encodeAckRanges ranges ++
      (encodeVarint ect0 ++ (encodeVarint ect1 ++ encodeVarint ce)))) hlen
  have hfirst := decodeVarint_encodeVarint firstRange
    (encodeAckRanges ranges ++ (encodeVarint ect0 ++ (encodeVarint ect1 ++ encodeVarint ce))) hf
  have hr1 := decodeAckRanges_encode ranges
    (encodeVarint ect0 ++ (encodeVarint ect1 ++ encodeVarint ce)) hranges
  have he0s := decodeVarint_encodeVarint ect0 (encodeVarint ect1 ++ encodeVarint ce) he0
  have he1s := decodeVarint_encodeVarint ect1 (encodeVarint ce) he1
  have hecs := decodeVarint_encodeVarint_nil ce hec
  simp [encodeFrame, decodeFrame, decodeAck, hlargest, hdelay, hcount, hfirst,
    hr1, he0s, he1s, hecs, hle, hstep, hvalid]

-- Negative / boundary frame decoding laws.

theorem decodeFrame_nil : decodeFrame [] = none := by
  simp [decodeFrame]

theorem decodeFrame_unknown_type : decodeFrame [31] = none := by
  simp [decodeFrame]

theorem decodeFrame_nonminimal_type : decodeFrame [64, 1] = none := by
  simp [decodeFrame]

theorem decodeFrame_truncated_maxData : decodeFrame [16] = none := by
  simp [decodeFrame, decodeOne, decodeVarint]

theorem decodeFrame_truncated_maxStreamData : decodeFrame [17] = none := by
  simp [decodeFrame, decodeTwo, decodeVarint]

theorem decodeFrame_empty_newToken : decodeFrame [7, 0] = none := by
  simp [decodeFrame, decodeVarint]

theorem decodeFrame_stream_limit_rejected (v : Nat) (h : v > maxStreamsLimit)
    (hv : v <= varIntMax) :
    decodeFrame (18 :: encodeVarint v) = none := by
  have hstep := decodeVarint_encodeVarint_nil v hv
  have hgt : v > maxStreamsLimit := h
  simp [decodeFrame, hstep, hgt]

-- ===========================================================================
-- 3. Transport parameters (RFC 9000 Section 18 / RFC 9001 Section 8.2)
-- ===========================================================================

def minMaxUdpPayloadSize : Nat := 1200
def maxAckDelay : Nat := 16383
def maxAckDelayExponent : Nat := 20
def maxCidLength : Nat := 20
def resetTokenLength : Nat := 16

def decodeExactVarint (v : Bytes) : Option Nat :=
  match decodeVarint v with
  | none => none
  | some (x, rest) => if rest = [] then some x else none

def preferredAddressValid (v : Bytes) : Bool :=
  if v.length < 41 then false
  else
    let cidLen := v.getD 24 0 % 256
    decide (cidLen <= maxCidLength) && decide (25 + cidLen + resetTokenLength = v.length)

def paramValueValid (id : Nat) (v : Bytes) : Bool :=
  match id with
  | 0 => decide (v.length <= maxCidLength)
  | 1 => decide (decodeExactVarint v).isSome
  | 2 => decide (v.length = resetTokenLength)
  | 3 =>
    match decodeExactVarint v with
    | none => false
    | some x => decide (minMaxUdpPayloadSize <= x)
  | 4 => decide (decodeExactVarint v).isSome
  | 5 => decide (decodeExactVarint v).isSome
  | 6 => decide (decodeExactVarint v).isSome
  | 7 => decide (decodeExactVarint v).isSome
  | 8 =>
    match decodeExactVarint v with
    | none => false
    | some x => decide (x <= maxStreamsLimit)
  | 9 =>
    match decodeExactVarint v with
    | none => false
    | some x => decide (x <= maxStreamsLimit)
  | 10 =>
    match decodeExactVarint v with
    | none => false
    | some x => decide (x <= maxAckDelayExponent)
  | 11 =>
    match decodeExactVarint v with
    | none => false
    | some x => decide (x <= maxAckDelay)
  | 12 => decide (v = [])
  | 13 => preferredAddressValid v
  | 14 =>
    match decodeExactVarint v with
    | none => false
    | some x => decide (2 <= x)
  | 15 => decide (v.length <= maxCidLength)
  | 16 => decide (v.length <= maxCidLength)
  | _ => true

def encodeParams : List (Nat × Bytes) → Bytes
  | [] => []
  | (id, value) :: rest =>
      encodeVarint id ++ encodeVarint value.length ++ value ++ encodeParams rest

def decodeParamsRaw : Nat → Bytes → Option (List (Nat × Bytes))
  | 0, bs => if bs = [] then some [] else none
  | n + 1, bs =>
    if bs = [] then some []
    else
      match decodeVarint bs with
      | none => none
      | some (id, r1) =>
        match decodeVarint r1 with
        | none => none
        | some (len, r2) =>
          if len > r2.length then none
          else
            match decodeParamsRaw n (r2.drop len) with
            | none => none
            | some ps => some ((id, r2.take len) :: ps)

def strictlyIncreasing : List Nat → Bool
  | [] => true
  | [_] => true
  | x :: y :: rest => decide (x < y) && strictlyIncreasing (y :: rest)

def allParamsValid (ps : List (Nat × Bytes)) : Bool :=
  ps.all (fun p => paramValueValid p.1 p.2)

def decodeParams (bs : Bytes) : Option (List (Nat × Bytes)) :=
  match decodeParamsRaw bs.length bs with
  | none => none
  | some ps =>
    if strictlyIncreasing (ps.map (fun p => p.1)) && allParamsValid ps then some ps else none

-- Transport parameter laws.

theorem varIntLen_pos (v : Nat) (h : v <= varIntMax) : 1 <= varIntLen v := by
  by_cases h1 : v < 64
  · rw [varIntLen_one v h1]; decide
  · by_cases h2 : v < 16384
    · rw [varIntLen_two v h1 h2]; decide
    · by_cases h3 : v < 1073741824
      · rw [varIntLen_four v h1 h2 h3]; decide
      · rw [varIntLen_eight v h1 h2 h3 h]; decide

theorem encodeVarint_ne_nil (v : Nat) (h : v <= varIntMax) : encodeVarint v ≠ [] := by
  intro heq
  have hlen := encodeVarint_length v h
  have hpos := varIntLen_pos v h
  rw [heq] at hlen
  simp at hlen
  omega

theorem decodeParamsRaw_encode (ps : List (Nat × Bytes)) :
    ∀ n, ps.length <= n →
    (∀ id v, (id, v) ∈ ps → id <= varIntMax ∧ v.length <= varIntMax) →
    decodeParamsRaw n (encodeParams ps) = some ps := by
  induction ps with
  | nil =>
    intro n hn hvals
    cases n with
    | zero => simp [decodeParamsRaw, encodeParams]
    | succ n' => simp [decodeParamsRaw, encodeParams]
  | cons hd tl ih =>
    rcases hd with ⟨id, v⟩
    intro n hn hvals
    have hid : id <= varIntMax := (hvals id v (by simp)).1
    have hv : v.length <= varIntMax := (hvals id v (by simp)).2
    have htlvals : ∀ id' v', (id', v') ∈ tl → id' <= varIntMax ∧ v'.length <= varIntMax := by
      intro id' v' hm
      exact hvals id' v' (by simp [hm])
    cases n with
    | zero => simp at hn
    | succ n' =>
      have hlen_tl : tl.length <= n' := by simp at hn; omega
      have hid_step := decodeVarint_encodeVarint id
        (encodeVarint v.length ++ (v ++ encodeParams tl)) hid
      have hv_step := decodeVarint_encodeVarint v.length (v ++ encodeParams tl) hv
      have hident : encodeParams ((id, v) :: tl) =
          encodeVarint id ++ (encodeVarint v.length ++ (v ++ encodeParams tl)) := by
        simp [encodeParams]
      have hne : encodeVarint id ++ (encodeVarint v.length ++ (v ++ encodeParams tl)) ≠ [] := by
        intro h0
        have hnil := List.append_eq_nil_iff.mp h0
        exact encodeVarint_ne_nil id hid hnil.1
      rw [hident]
      simp only [decodeParamsRaw, hne, if_false, hid_step]
      simp only [hv_step]
      have hnot : ¬ v.length > (v ++ encodeParams tl).length := by simp
      rw [if_neg hnot]
      have htail : (v ++ encodeParams tl).drop v.length = encodeParams tl := by
        simp [List.drop_left]
      have htake : (v ++ encodeParams tl).take v.length = v := by
        simp [List.take_left]
      rw [htail, htake]
      rw [ih n' hlen_tl htlvals]

theorem encodeParams_length_ge (ps : List (Nat × Bytes))
    (h : ∀ id v, (id, v) ∈ ps → id <= varIntMax ∧ v.length <= varIntMax) :
    ps.length <= (encodeParams ps).length := by
  induction ps with
  | nil => simp [encodeParams]
  | cons hd tl ih =>
    rcases hd with ⟨id, v⟩
    have hid : id <= varIntMax := (h id v (by simp)).1
    have hv : v.length <= varIntMax := (h id v (by simp)).2
    have htl : ∀ id' v', (id', v') ∈ tl → id' <= varIntMax ∧ v'.length <= varIntMax := by
      intro id' v' hm
      exact h id' v' (by simp [hm])
    have hid_len : 1 <= (encodeVarint id).length := by
      rw [encodeVarint_length id hid]
      exact varIntLen_pos id hid
    have hv_len : 1 <= (encodeVarint v.length).length := by
      rw [encodeVarint_length v.length hv]
      exact varIntLen_pos v.length hv
    have ihn := ih htl
    simp [encodeParams, List.length_append]
    omega

theorem decodeParams_encodeParams (ps : List (Nat × Bytes))
    (hvals : ∀ id v, (id, v) ∈ ps → id <= varIntMax ∧ v.length <= varIntMax)
    (hstrict : strictlyIncreasing (ps.map (fun p => p.1)) = true)
    (hvalid : allParamsValid ps = true) :
    decodeParams (encodeParams ps) = some ps := by
  have hraw := decodeParamsRaw_encode ps (encodeParams ps).length
    (encodeParams_length_ge ps hvals) hvals
  unfold decodeParams
  rw [hraw]
  simp [hstrict, hvalid]

theorem strictlyIncreasing_pair (a b : Nat) :
    strictlyIncreasing [a, b] = true ↔ a < b := by
  simp [strictlyIncreasing]

theorem decodeParams_rejects_duplicate (id : Nat) (v w : Bytes)
    (hid : id <= varIntMax) (hv : v.length <= varIntMax) (hw : w.length <= varIntMax) :
    decodeParams (encodeParams [(id, v), (id, w)]) = none := by
  have hvals : ∀ id' v', (id', v') ∈ [(id, v), (id, w)] → id' <= varIntMax ∧ v'.length <= varIntMax := by
    intro id' v' hm
    simp at hm
    rcases hm with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩
    · exact ⟨hid, hv⟩
    · exact ⟨hid, hw⟩
  have hraw := decodeParamsRaw_encode [(id, v), (id, w)]
    (encodeParams [(id, v), (id, w)]).length
    (encodeParams_length_ge _ hvals) hvals
  unfold decodeParams
  rw [hraw]
  dsimp only
  have hfalse : (strictlyIncreasing ([(id, v), (id, w)].map (fun p => p.1)) &&
      allParamsValid [(id, v), (id, w)]) = false := by
    simp [strictlyIncreasing]
  rw [hfalse]
  simp

theorem decodeParams_rejects_out_of_order (a b : Nat) (va vb : Bytes)
    (hid : a <= varIntMax) (hvb : vb.length <= varIntMax)
    (hva : va.length <= varIntMax) (hba : b < a) (hb : b <= varIntMax) :
    decodeParams (encodeParams [(a, va), (b, vb)]) = none := by
  have hvals : ∀ id' v', (id', v') ∈ [(a, va), (b, vb)] →
      id' <= varIntMax ∧ v'.length <= varIntMax := by
    intro id' v' hm
    simp at hm
    rcases hm with ⟨rfl, rfl⟩ | ⟨rfl, rfl⟩
    · exact ⟨hid, hva⟩
    · exact ⟨hb, hvb⟩
  have hraw := decodeParamsRaw_encode [(a, va), (b, vb)]
    (encodeParams [(a, va), (b, vb)]).length
    (encodeParams_length_ge _ hvals) hvals
  unfold decodeParams
  rw [hraw]
  dsimp only
  have hnot : ¬ a < b := by omega
  have hfalse : (strictlyIncreasing ([(a, va), (b, vb)].map (fun p => p.1)) &&
      allParamsValid [(a, va), (b, vb)]) = false := by
    simp [strictlyIncreasing, hnot]
  rw [hfalse]
  simp

theorem paramValueValid_maxUdpPayload (v : Nat) (hv : v <= varIntMax) :
    paramValueValid 3 (encodeVarint v) = true ↔ minMaxUdpPayloadSize <= v := by
  simp [paramValueValid, decodeExactVarint, decodeVarint_encodeVarint_nil v hv,
    minMaxUdpPayloadSize]
  exact decide_eq_true_iff

theorem paramValueValid_ackDelayExponent (v : Nat) (hv : v <= varIntMax) :
    paramValueValid 10 (encodeVarint v) = true ↔ v <= maxAckDelayExponent := by
  simp [paramValueValid, decodeExactVarint, decodeVarint_encodeVarint_nil v hv,
    maxAckDelayExponent]
  exact decide_eq_true_iff

theorem paramValueValid_maxAckDelay (v : Nat) (hv : v <= varIntMax) :
    paramValueValid 11 (encodeVarint v) = true ↔ v <= maxAckDelay := by
  simp [paramValueValid, decodeExactVarint, decodeVarint_encodeVarint_nil v hv,
    maxAckDelay]
  exact decide_eq_true_iff

theorem paramValueValid_maxStreams (id : Nat) (hid : id = 8 ∨ id = 9) (v : Nat)
    (hv : v <= maxStreamsLimit) :
    paramValueValid id (encodeVarint v) = true ↔ v <= maxStreamsLimit := by
  have hvmax : v <= varIntMax := by
    have hmax : maxStreamsLimit <= varIntMax := by
      unfold maxStreamsLimit varIntMax; omega
    omega
  rcases hid with rfl | rfl <;>
    simp [paramValueValid, decodeExactVarint, decodeVarint_encodeVarint_nil v hvmax]

theorem paramValueValid_activeConnectionIdLimit (v : Nat) (hv : v <= varIntMax) :
    paramValueValid 14 (encodeVarint v) = true ↔ 2 <= v := by
  simp [paramValueValid, decodeExactVarint, decodeVarint_encodeVarint_nil v hv]

theorem paramValueValid_disableActiveMigration (v : Bytes) :
    paramValueValid 12 v = true ↔ v = [] := by
  simp [paramValueValid]

theorem paramValueValid_resetToken (v : Bytes) :
    paramValueValid 2 v = true ↔ v.length = resetTokenLength := by
  simp [paramValueValid, resetTokenLength]
  exact decide_eq_true_iff

theorem paramValueValid_cidLength (id : Nat) (hid : id = 0 ∨ id = 15 ∨ id = 16) (v : Bytes) :
    paramValueValid id v = true ↔ v.length <= maxCidLength := by
  rcases hid with rfl | rfl | rfl <;>
    simp [paramValueValid, maxCidLength] <;>
    exact decide_eq_true_iff

theorem preferredAddressValid_short (v : Bytes) (h : v.length < 41) :
    preferredAddressValid v = false := by
  unfold preferredAddressValid
  simp [h]

theorem preferredAddressValid_implies (v : Bytes) (h : preferredAddressValid v = true) :
    41 <= v.length ∧ v.getD 24 0 % 256 <= maxCidLength ∧
      25 + v.getD 24 0 % 256 + resetTokenLength = v.length := by
  unfold preferredAddressValid at h
  by_cases hlen : v.length < 41
  · simp [hlen] at h
  · simp only [hlen, if_false] at h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    omega

-- ===========================================================================
-- 4. Packet numbers (RFC 9001 Section 5.1 / Appendix A)
-- ===========================================================================

def maxPacketNumber : Nat := 4611686018427387903 -- 2^62 - 1

def pnLenFromUnacked (n : Nat) : Nat :=
  if n <= 255 then 1
  else if n <= 65535 then 2
  else if n <= 16777215 then 3
  else 4

theorem pnLenFromUnacked_bounds (n : Nat) :
    1 <= pnLenFromUnacked n ∧ pnLenFromUnacked n <= 4 := by
  unfold pnLenFromUnacked
  by_cases h1 : n <= 255
  · simp [h1]
  · by_cases h2 : n <= 65535
    · simp [h1, h2]
    · by_cases h3 : n <= 16777215
      · simp [h1, h2, h3]
      · simp [h1, h2, h3]

def packetNumberLength (pn : Nat) (largestAcked : Option Nat) : Option Nat :=
  if pn > maxPacketNumber then none
  else
    match largestAcked with
    | none => some (pnLenFromUnacked (pn + 1))
    | some la =>
      if la > maxPacketNumber then none
      else if la > pn then none
      else if la = pn then some 1
      else some (pnLenFromUnacked (pn - la))

theorem packetNumberLength_bounds (pn : Nat) (largest : Option Nat) (len : Nat)
    (h : packetNumberLength pn largest = some len) :
    1 <= len ∧ len <= 4 := by
  unfold packetNumberLength at h
  split at h
  · simp at h
  · rename_i hp
    cases largest with
    | none =>
      simp only [Option.some.injEq] at h
      rw [← h]
      exact pnLenFromUnacked_bounds (pn + 1)
    | some la =>
      dsimp only at h
      split at h
      · simp at h
      · rename_i hl
        split at h
        · simp at h
        · rename_i ha
          split at h
          · rename_i he
            simp only [Option.some.injEq] at h
            omega
          · rename_i hne
            simp only [Option.some.injEq] at h
            rw [← h]
            exact pnLenFromUnacked_bounds (pn - la)

theorem packetNumberLength_first : packetNumberLength 0 none = some 1 := by
  decide

theorem packetNumberLength_rejects_oversized (pn : Nat) (largest : Option Nat)
    (h : pn > maxPacketNumber) : packetNumberLength pn largest = none := by
  unfold packetNumberLength
  simp [h]

theorem packetNumberLength_rejects_ack_ahead (pn la : Nat) (h : la > pn) :
    packetNumberLength pn (some la) = none := by
  unfold packetNumberLength
  split
  · rfl
  · rename_i hp
    dsimp only
    by_cases hl : la > maxPacketNumber
    · simp [hl]
    · simp [hl, h]

def encodePnBytes : Nat → Nat → Bytes
  | 0, _ => []
  | len + 1, pn => encodePnBytes len (pn / 256) ++ [pn % 256]

theorem encodePnBytes_length (len pn : Nat) :
    (encodePnBytes len pn).length = len := by
  induction len generalizing pn with
  | zero => simp [encodePnBytes]
  | succ len ih =>
    simp [encodePnBytes, ih]

def encodePacketNumber (pn len : Nat) : Option Bytes :=
  if pn > maxPacketNumber ∨ len < 1 ∨ len > 4 then none
  else some (encodePnBytes len pn)

theorem encodePacketNumber_length (pn len : Nat) (bs : Bytes)
    (h : encodePacketNumber pn len = some bs) : bs.length = len := by
  unfold encodePacketNumber at h
  split at h
  · simp at h
  · simp only [Option.some.injEq] at h
    rw [← h]
    exact encodePnBytes_length len pn

theorem encodePacketNumber_invalid (pn len : Nat)
    (h : pn > maxPacketNumber ∨ len < 1 ∨ len > 4) :
    encodePacketNumber pn len = none := by
  unfold encodePacketNumber
  split
  · rfl
  · rename_i hn
    exact absurd h hn

theorem encodePacketNumber_example :
    encodePacketNumber 0x12345678 4 = some [0x12, 0x34, 0x56, 0x78] := by
  decide

def decodePnValue (bs : Bytes) : Nat :=
  bs.foldl (fun acc b => acc * 256 + (b % 256)) 0

theorem decodePnValue_append (bs : Bytes) (b : Nat) :
    decodePnValue (bs ++ [b]) = decodePnValue bs * 256 + (b % 256) := by
  simp [decodePnValue, List.foldl_append]

theorem decodePnValue_encodePnBytes_mod (len pn : Nat) :
    decodePnValue (encodePnBytes len pn) = pn % 256 ^ len := by
  induction len generalizing pn with
  | zero => simp [encodePnBytes, decodePnValue, Nat.mod_one]
  | succ len ih =>
    rw [encodePnBytes, decodePnValue_append, ih]
    rw [Nat.mod_mod]
    rw [Nat.pow_succ, Nat.mul_comm (256 ^ len) 256, Nat.mod_mul]
    rw [Nat.mul_comm 256 (pn / 256 % 256 ^ len)]
    rw [Nat.add_comm]

def decodePnCandidate (truncated expected win : Nat) : Nat :=
  (expected / win) * win + truncated

def adjustPnCandidate (cand expected win : Nat) : Nat :=
  if cand + win / 2 <= expected ∧ cand < 2 ^ 62 - win then cand + win
  else if cand > expected + win / 2 ∧ cand >= win then cand - win
  else cand

def decodePnValueCalc (truncated expected nbits : Nat) : Nat :=
  let win := 2 ^ nbits
  adjustPnCandidate (decodePnCandidate truncated expected win) expected win

theorem two_pow_pos (k : Nat) : 0 < 2 ^ k := by
  induction k with
  | zero => decide
  | succ k ih => rw [Nat.pow_succ]; omega

theorem pow_two_div_two_pos (nbits : Nat) (h : 1 <= nbits) : 0 < 2 ^ nbits / 2 := by
  cases nbits with
  | zero => omega
  | succ k => rw [Nat.pow_succ]; simp [two_pow_pos k]

theorem decodePnValueCalc_self (pn nbits : Nat) (hbits : 1 <= nbits) :
    decodePnValueCalc (pn % 2 ^ nbits) pn nbits = pn := by
  unfold decodePnValueCalc decodePnCandidate
  dsimp only
  have hdiv := Nat.div_add_mod pn (2 ^ nbits)
  have hcand : pn / 2 ^ nbits * 2 ^ nbits + pn % 2 ^ nbits = pn := by
    rw [Nat.mul_comm]
    exact hdiv
  rw [hcand]
  unfold adjustPnCandidate
  have hhalf : 0 < 2 ^ nbits / 2 := pow_two_div_two_pos nbits hbits
  have h1 : ¬ (pn + 2 ^ nbits / 2 <= pn ∧ pn < 2 ^ 62 - 2 ^ nbits) := by
    intro h; omega
  have h2 : ¬ (pn > pn + 2 ^ nbits / 2 ∧ pn >= 2 ^ nbits) := by
    intro h; omega
  simp only [h1, h2]
  simp

def decodePacketNumber (encoded : Bytes) (largestPn : Option Nat) : Option Nat :=
  if encoded.length < 1 ∨ encoded.length > 4 then none
  else
    match largestPn with
    | none =>
      let result := decodePnValueCalc (decodePnValue encoded) 0 (encoded.length * 8)
      if result > maxPacketNumber then none else some result
    | some l =>
      if l > maxPacketNumber then none
      else
        let result := decodePnValueCalc (decodePnValue encoded) (l + 1) (encoded.length * 8)
        if result > maxPacketNumber then none else some result

theorem decodePacketNumber_invalid_length (encoded : Bytes) (largest : Option Nat)
    (h : encoded.length < 1 ∨ encoded.length > 4) :
    decodePacketNumber encoded largest = none := by
  unfold decodePacketNumber
  split
  · rfl
  · rename_i hn
    exact absurd h hn

theorem decodePacketNumber_rejects_largest (encoded : Bytes) (l : Nat)
    (h : l > maxPacketNumber) :
    decodePacketNumber encoded (some l) = none := by
  unfold decodePacketNumber
  split
  · rfl
  · rename_i hlen
    dsimp only
    split
    · rfl
    · rename_i hle
      exact absurd h hle

theorem decodePacketNumber_roundtrip (pn len : Nat)
    (hpn : 0 < pn) (hmax : pn <= maxPacketNumber) (hlen1 : 1 <= len) (hlen4 : len <= 4) :
    decodePacketNumber (encodePnBytes len pn) (some (pn - 1)) = some pn := by
  unfold decodePacketNumber
  have hlen : (encodePnBytes len pn).length = len := encodePnBytes_length len pn
  rw [hlen]
  have hnot : ¬ (len < 1 ∨ len > 4) := by omega
  simp only [hnot]
  have hlcheck : ¬ (pn - 1 > maxPacketNumber) := by omega
  simp only [hlcheck]
  have hval : decodePnValue (encodePnBytes len pn) = pn % 256 ^ len :=
    decodePnValue_encodePnBytes_mod len pn
  rw [hval]
  have hnbits : len * 8 = 8 * len := Nat.mul_comm len 8
  rw [hnbits]
  have hpow : 256 ^ len = 2 ^ (8 * len) := by
    rw [show (256 : Nat) = 2 ^ 8 by decide, ← Nat.pow_mul]
  rw [hpow]
  have hexp : pn - 1 + 1 = pn := by omega
  rw [hexp]
  have hbits : 1 <= 8 * len := by omega
  rw [decodePnValueCalc_self pn (8 * len) hbits]
  have hcheck : ¬ (pn > maxPacketNumber) := by omega
  simp only [hcheck, ite_false]

theorem decodePacketNumber_some_le_max (encoded : Bytes) (largest : Option Nat) (r : Nat)
    (h : decodePacketNumber encoded largest = some r) : r <= maxPacketNumber := by
  unfold decodePacketNumber at h
  split at h
  · simp at h
  · rename_i hlen
    cases largest with
    | none =>
      dsimp only at h
      split at h
      · simp at h
      · rename_i hbig
        simp only [Option.some.injEq] at h
        rw [← h]
        omega
    | some l =>
      dsimp only at h
      split at h
      · simp at h
      · rename_i hl
        split at h
        · simp at h
        · rename_i hbig
          simp only [Option.some.injEq] at h
          rw [← h]
          omega

-- ===========================================================================
-- 5. Nonce construction and HKDF-Expand-Label encoding
-- ===========================================================================

def xorBytes : Bytes → Bytes → Bytes
  | [], _ => []
  | _, [] => []
  | a :: as, b :: bs => ((a ^^^ b) % 256) :: xorBytes as bs

theorem xorBytes_length (a b : Bytes) (h : a.length = b.length) :
    (xorBytes a b).length = a.length := by
  induction a generalizing b with
  | nil => cases b <;> simp [xorBytes]
  | cons x xs ih =>
    cases b with
    | nil => simp at h
    | cons y ys =>
      simp [xorBytes]; simp at h; exact ih ys h

theorem xorBytes_byteList (a b : Bytes) : ByteList (xorBytes a b) := by
  induction a generalizing b with
  | nil => intro z hz; simp [xorBytes] at hz
  | cons x xs ih =>
    cases b with
    | nil => intro z hz; simp [xorBytes] at hz
    | cons y ys =>
      intro z hz
      simp [xorBytes] at hz
      rcases hz with rfl | hz
      · exact Nat.mod_lt _ (by decide)
      · exact ih ys z hz

theorem xorByte_involution (a b : Nat) (ha : a < 256) (hb : b < 256) :
    (((a ^^^ b) % 256) ^^^ b) % 256 = a := by
  have hx : a ^^^ b < 256 := by
    have ha2 : a < 2 ^ 8 := by simpa using ha
    have hb2 : b < 2 ^ 8 := by simpa using hb
    simpa using Nat.xor_lt_two_pow ha2 hb2
  rw [Nat.mod_eq_of_lt hx]
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
  exact Nat.mod_eq_of_lt ha

theorem xorBytes_involution (a b : Bytes) (ha : ByteList a) (hb : ByteList b)
    (hlen : a.length = b.length) :
    xorBytes (xorBytes a b) b = a := by
  induction a generalizing b with
  | nil => cases b <;> simp [xorBytes] at hlen ⊢
  | cons x xs ih =>
    cases b with
    | nil => simp at hlen
    | cons y ys =>
      simp [xorBytes]
      constructor
      · exact xorByte_involution x y (ha x (by simp)) (hb y (by simp))
      · apply ih ys
        · intro z hz; exact ha z (by simp [hz])
        · intro z hz; exact hb z (by simp [hz])
        · simpa using hlen

def pnBytes (pn : Nat) : Bytes :=
  [ pn / 72057594037927936 % 256,
    pn / 281474976710656 % 256,
    pn / 1099511627776 % 256,
    pn / 4294967296 % 256,
    pn / 16777216 % 256,
    pn / 65536 % 256,
    pn / 256 % 256,
    pn % 256 ]

theorem pnBytes_length (pn : Nat) : (pnBytes pn).length = 8 := by simp [pnBytes]

theorem pnBytes_byteList (pn : Nat) : ByteList (pnBytes pn) := by
  intro b hb
  simp only [pnBytes, List.mem_cons, List.not_mem_nil, or_false] at hb
  rcases hb with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    exact Nat.mod_lt _ (by decide)

def nonceXor (iv : Bytes) (pn : Nat) : Bytes :=
  iv.take 4 ++ xorBytes (iv.drop 4) (pnBytes pn)

theorem nonceXor_length (iv : Bytes) (pn : Nat) (h : iv.length = 12) :
    (nonceXor iv pn).length = 12 := by
  unfold nonceXor
  have htake : (iv.take 4).length = 4 := by simp; omega
  have hdrop : (iv.drop 4).length = 8 := by simp; omega
  have hpn : (pnBytes pn).length = 8 := pnBytes_length pn
  have hxor : (xorBytes (iv.drop 4) (pnBytes pn)).length = 8 := by
    rw [xorBytes_length _ _ (by omega)]
    omega
  simp [List.length_append, htake, hxor]

theorem nonceXor_involution (iv : Bytes) (pn : Nat) (hiv : iv.length = 12) (hbytes : ByteList iv) :
    nonceXor (nonceXor iv pn) pn = iv := by
  unfold nonceXor
  have htake : (iv.take 4).length = 4 := by simp; omega
  have hdrop : (iv.drop 4).length = 8 := by simp; omega
  have hxorlen : (xorBytes (iv.drop 4) (pnBytes pn)).length = 8 := by
    rw [xorBytes_length _ _ (by rw [hdrop, pnBytes_length])]
    exact hdrop
  have htake' : (iv.take 4 ++ xorBytes (iv.drop 4) (pnBytes pn)).take 4 = iv.take 4 := by
    rw [List.take_append_of_le_length (l₁ := iv.take 4) (by omega)]
    exact List.take_of_length_le (by omega)
  have hdrop' : (iv.take 4 ++ xorBytes (iv.drop 4) (pnBytes pn)).drop 4 =
      xorBytes (iv.drop 4) (pnBytes pn) := by
    rw [List.drop_append_of_le_length (l₁ := iv.take 4) (by omega)]
    have hempty : List.drop 4 (iv.take 4) = [] := by
      apply List.drop_of_length_le
      omega
    rw [hempty]
    simp
  rw [htake', hdrop']
  rw [xorBytes_involution (iv.drop 4) (pnBytes pn)]
  · exact List.take_append_drop 4 iv
  · intro z hz
    exact hbytes z (List.mem_of_mem_drop hz)
  · exact pnBytes_byteList pn
  · rw [hdrop, pnBytes_length]

def nonce (iv : Bytes) (pn : Nat) : Option Bytes :=
  if iv.length = 12 ∧ pn <= maxPacketNumber then some (nonceXor iv pn) else none

theorem nonce_rejects_bad_iv (iv : Bytes) (pn : Nat) (h : iv.length ≠ 12) :
    nonce iv pn = none := by
  unfold nonce
  simp [h]

theorem nonce_rejects_bad_pn (iv : Bytes) (pn : Nat) (h : pn > maxPacketNumber) :
    nonce iv pn = none := by
  unfold nonce
  have hle : ¬ pn <= maxPacketNumber := by omega
  simp [hle]

theorem nonce_some_length (iv : Bytes) (pn : Nat) (out : Bytes)
    (h : nonce iv pn = some out) : out.length = 12 := by
  unfold nonce at h
  by_cases hc : iv.length = 12 ∧ pn <= maxPacketNumber
  · simp [hc] at h
    rw [← h]
    exact nonceXor_length iv pn hc.1
  · simp [hc] at h

def labelClientIn : Bytes := [0x63, 0x6c, 0x69, 0x65, 0x6e, 0x74, 0x20, 0x69, 0x6e]
def labelServerIn : Bytes := [0x73, 0x65, 0x72, 0x76, 0x65, 0x72, 0x20, 0x69, 0x6e]
def labelQuicKey : Bytes := [0x71, 0x75, 0x69, 0x63, 0x20, 0x6b, 0x65, 0x79]
def labelQuicIv : Bytes := [0x71, 0x75, 0x69, 0x63, 0x20, 0x69, 0x76]
def labelQuicHp : Bytes := [0x71, 0x75, 0x69, 0x63, 0x20, 0x68, 0x70]
def labelQuicKu : Bytes := [0x71, 0x75, 0x69, 0x63, 0x20, 0x6b, 0x75]
def tls13Prefix : Bytes := [0x74, 0x6c, 0x73, 0x31, 0x33, 0x20]

def encodeU16 (v : Nat) : Bytes := [v / 256 % 256, v % 256]

def hkdfExpandLabelInfo (label : Bytes) (context : Bytes) (len : Nat) : Bytes :=
  encodeU16 len ++ [(6 + label.length) % 256] ++ tls13Prefix ++ label ++ [context.length % 256] ++ context

theorem hkdfExpandLabelInfo_length (label context : Bytes) (len : Nat) :
    (hkdfExpandLabelInfo label context len).length = 10 + label.length + context.length := by
  simp [hkdfExpandLabelInfo, encodeU16, tls13Prefix, List.length_append]
  omega

theorem hkdfExpandLabelInfo_prefix (label context : Bytes) (len : Nat) :
    (hkdfExpandLabelInfo label context len).take 3 =
      encodeU16 len ++ [(6 + label.length) % 256] := by
  simp [hkdfExpandLabelInfo, encodeU16]

theorem hkdfLabel_client_in :
    hkdfExpandLabelInfo labelClientIn [] 32 =
      [0x00, 0x20, 0x0f, 0x74, 0x6c, 0x73, 0x31, 0x33, 0x20,
       0x63, 0x6c, 0x69, 0x65, 0x6e, 0x74, 0x20, 0x69, 0x6e, 0x00] := by
  decide

theorem hkdfLabel_server_in :
    hkdfExpandLabelInfo labelServerIn [] 32 =
      [0x00, 0x20, 0x0f, 0x74, 0x6c, 0x73, 0x31, 0x33, 0x20,
       0x73, 0x65, 0x72, 0x76, 0x65, 0x72, 0x20, 0x69, 0x6e, 0x00] := by
  decide

theorem hkdfLabel_quic_key :
    hkdfExpandLabelInfo labelQuicKey [] 16 =
      [0x00, 0x10, 0x0e, 0x74, 0x6c, 0x73, 0x31, 0x33, 0x20,
       0x71, 0x75, 0x69, 0x63, 0x20, 0x6b, 0x65, 0x79, 0x00] := by
  decide

theorem hkdfLabel_quic_iv :
    hkdfExpandLabelInfo labelQuicIv [] 12 =
      [0x00, 0x0c, 0x0d, 0x74, 0x6c, 0x73, 0x31, 0x33, 0x20,
       0x71, 0x75, 0x69, 0x63, 0x20, 0x69, 0x76, 0x00] := by
  decide

theorem hkdfLabel_quic_hp :
    hkdfExpandLabelInfo labelQuicHp [] 16 =
      [0x00, 0x10, 0x0d, 0x74, 0x6c, 0x73, 0x31, 0x33, 0x20,
       0x71, 0x75, 0x69, 0x63, 0x20, 0x68, 0x70, 0x00] := by
  decide

theorem hkdfLabel_quic_ku :
    hkdfExpandLabelInfo labelQuicKu [] 32 =
      [0x00, 0x20, 0x0d, 0x74, 0x6c, 0x73, 0x31, 0x33, 0x20,
       0x71, 0x75, 0x69, 0x63, 0x20, 0x6b, 0x75, 0x00] := by
  decide

def rfcClientIv : Bytes :=
  [0xfa, 0x04, 0x4b, 0x2f, 0x42, 0xa3, 0xfd, 0x3b, 0x46, 0xfb, 0x25, 0x5c]

theorem nonce_client_initial_example :
    nonceXor rfcClientIv 2 =
      [0xfa, 0x04, 0x4b, 0x2f, 0x42, 0xa3, 0xfd, 0x3b, 0x46, 0xfb, 0x25, 0x5e] := by
  decide

def rfcA5Iv : Bytes :=
  [0xe0, 0x45, 0x9b, 0x34, 0x74, 0xbd, 0xd0, 0xe4, 0x4a, 0x41, 0xc1, 0x44]

def rfcA5Nonce : Bytes :=
  [0xe0, 0x45, 0x9b, 0x34, 0x74, 0xbd, 0xd0, 0xe4, 0x6d, 0x41, 0x7e, 0xb0]

theorem nonce_chacha_short_example :
    nonceXor rfcA5Iv 654360564 = rfcA5Nonce := by
  decide

-- ===========================================================================
-- 6. Header protection bit operations and key phase (RFC 9001 Section 5.4)
-- ===========================================================================

def hpMaskBits (isLong : Bool) : Nat := if isLong then 0x0f else 0x1f

theorem hpMaskBits_lt (isLong : Bool) : hpMaskBits isLong < 256 := by
  cases isLong <;> decide

theorem hpMaskBits_le_31 (isLong : Bool) : hpMaskBits isLong <= 31 := by
  cases isLong <;> decide

theorem hpMaskBits_long : hpMaskBits true = 0x0f := rfl

theorem hpMaskBits_short : hpMaskBits false = 0x1f := rfl

def hpXorFirst (isLong : Bool) (first mask0 : Nat) : Nat :=
  first ^^^ (mask0 &&& hpMaskBits isLong)

theorem hpXorFirst_involution (isLong : Bool) (first mask0 : Nat) :
    hpXorFirst isLong (hpXorFirst isLong first mask0) mask0 = first := by
  unfold hpXorFirst
  rw [Nat.xor_assoc]
  rw [Nat.xor_self]
  simp

theorem hpXorFirst_lt (isLong : Bool) (first mask0 : Nat) (hf : first < 256) :
    hpXorFirst isLong first mask0 < 256 := by
  unfold hpXorFirst
  have hbits : hpMaskBits isLong < 2 ^ 8 := by cases isLong <;> decide
  have hmasked : (mask0 &&& hpMaskBits isLong) < 2 ^ 8 := Nat.and_lt_two_pow mask0 hbits
  have hf2 : first < 2 ^ 8 := by simpa using hf
  simpa using Nat.xor_lt_two_pow hf2 hmasked

theorem hpXorFirst_div_32 (isLong : Bool) (first mask0 : Nat) :
    hpXorFirst isLong first mask0 / 32 = first / 32 := by
  unfold hpXorFirst
  change (first ^^^ (mask0 &&& hpMaskBits isLong)) / 2 ^ 5 = first / 2 ^ 5
  rw [Nat.xor_div_two_pow]
  have hbits : hpMaskBits isLong < 2 ^ 5 := by cases isLong <;> decide
  have hmasked : (mask0 &&& hpMaskBits isLong) < 2 ^ 5 := Nat.and_lt_two_pow mask0 hbits
  have hzero : (mask0 &&& hpMaskBits isLong) / 2 ^ 5 = 0 := Nat.div_eq_of_lt hmasked
  rw [hzero, Nat.xor_zero]

theorem hpXorFirst_div_64 (isLong : Bool) (first mask0 : Nat) :
    hpXorFirst isLong first mask0 / 64 = first / 64 := by
  unfold hpXorFirst
  change (first ^^^ (mask0 &&& hpMaskBits isLong)) / 2 ^ 6 = first / 2 ^ 6
  rw [Nat.xor_div_two_pow]
  have hbits : hpMaskBits isLong < 2 ^ 6 := by cases isLong <;> decide
  have hmasked : (mask0 &&& hpMaskBits isLong) < 2 ^ 6 := Nat.and_lt_two_pow mask0 hbits
  have hzero : (mask0 &&& hpMaskBits isLong) / 2 ^ 6 = 0 := Nat.div_eq_of_lt hmasked
  rw [hzero, Nat.xor_zero]

theorem hpXorFirst_long_div_16 (first mask0 : Nat) :
    hpXorFirst true first mask0 / 16 = first / 16 := by
  unfold hpXorFirst
  change (first ^^^ (mask0 &&& hpMaskBits true)) / 2 ^ 4 = first / 2 ^ 4
  rw [Nat.xor_div_two_pow]
  have hbits : hpMaskBits true < 2 ^ 4 := by decide
  have hmasked : (mask0 &&& hpMaskBits true) < 2 ^ 4 := Nat.and_lt_two_pow mask0 hbits
  have hzero : (mask0 &&& hpMaskBits true) / 2 ^ 4 = 0 := Nat.div_eq_of_lt hmasked
  rw [hzero, Nat.xor_zero]

def hpPnByte (pnByte maskByte : Nat) : Nat := (pnByte ^^^ maskByte) % 256

theorem hpPnByte_involution (a b : Nat) (ha : a < 256) (hb : b < 256) :
    hpPnByte (hpPnByte a b) b = a := xorByte_involution a b ha hb

theorem pnLenFromFirst_range (first : Nat) :
    1 <= first % 4 + 1 ∧ first % 4 + 1 <= 4 := by
  have h := Nat.mod_lt first (by decide : 0 < 4)
  omega

def keyPhaseBit (first : Nat) : Bool := decide ((first / 4) % 2 = 1)

def setKeyPhase (first : Nat) (phase : Bool) : Nat :=
  (first / 8) * 8 + (if phase then 4 else 0) + first % 4

theorem setKeyPhase_lt (first : Nat) (h : first < 256) (phase : Bool) :
    setKeyPhase first phase < 256 := by
  unfold setKeyPhase
  have hm := Nat.mod_lt first (by decide : 0 < 8)
  have hm4 := Nat.mod_lt first (by decide : 0 < 4)
  have hd : 8 * (first / 8) + first % 8 = first := Nat.div_add_mod first 8
  have hq32 : first / 8 < 32 := Nat.div_lt_of_lt_mul (n := 8) (k := 32) (by omega)
  cases phase <;> simp <;> omega

theorem keyPhaseBit_setKeyPhase (first : Nat) (phase : Bool) :
    keyPhaseBit (setKeyPhase first phase) = phase := by
  unfold keyPhaseBit setKeyPhase
  have hm8 := Nat.mod_lt first (by decide : 0 < 8)
  have hm4 := Nat.mod_lt first (by decide : 0 < 4)
  have hdiv8 := Nat.div_add_mod first 8
  have h84 : (first % 8) % 4 = first % 4 := by
    have h := Nat.mod_mul_right_mod first 4 2
    rwa [show (4 * 2 : Nat) = 8 by decide] at h
  have hmod : first % 8 = 4 * ((first % 8) / 4) + first % 4 := by
    have h := Nat.div_add_mod (first % 8) 4
    rw [h84] at h
    exact h.symm
  cases phase
  · simp
    omega
  · simp
    omega

def longReservedBits (first : Nat) : Nat := (first / 4) % 4

def shortReservedBits (first : Nat) : Nat := (first / 8) % 4

def reservedValid (isLong : Bool) (first : Nat) : Bool :=
  if isLong then decide (longReservedBits first = 0)
  else decide (shortReservedBits first = 0)

theorem reservedValid_iff_long (first : Nat) :
    reservedValid true first = true ↔ longReservedBits first = 0 := by
  simp [reservedValid]

theorem reservedValid_iff_short (first : Nat) :
    reservedValid false first = true ↔ shortReservedBits first = 0 := by
  simp [reservedValid]

theorem reservedValid_long_false_of_nonzero (first : Nat)
    (h : longReservedBits first ≠ 0) : reservedValid true first = false := by
  simp [reservedValid, h]

theorem reservedValid_short_false_of_nonzero (first : Nat)
    (h : shortReservedBits first ≠ 0) : reservedValid false first = false := by
  simp [reservedValid, h]

theorem reservedValid_examples :
    reservedValid true 0xc3 = true ∧ reservedValid true 0xc4 = false ∧
      reservedValid false 0x42 = true ∧ reservedValid false 0x48 = false := by
  decide

-- ===========================================================================
-- 7. Key/IV derivation structure and validation gates (RFC 9001 Section 5.1-5.2)
-- ===========================================================================

def ivLength : Nat := 12
def tagLength : Nat := 16
def hpSampleLength : Nat := 16
def trafficSecretLength : Nat := 32

theorem protection_constants :
    ivLength = 12 ∧ tagLength = 16 ∧ hpSampleLength = 16 ∧
      trafficSecretLength = 32 ∧ maxPacketNumber = 4611686018427387903 := by
  decide

def suiteKeyLength (suite : Nat) : Option Nat :=
  if suite = 4865 then some 16
  else if suite = 4867 then some 32
  else none

theorem suiteKeyLength_aes128 : suiteKeyLength 4865 = some 16 := rfl

theorem suiteKeyLength_chacha : suiteKeyLength 4867 = some 32 := rfl

theorem suiteKeyLength_unknown (suite : Nat) (h1 : suite ≠ 4865) (h2 : suite ≠ 4867) :
    suiteKeyLength suite = none := by
  unfold suiteKeyLength
  simp [h1, h2]

theorem suiteKeyLength_some (suite kl : Nat) (h : suiteKeyLength suite = some kl) :
    kl = 16 ∨ kl = 32 := by
  unfold suiteKeyLength at h
  by_cases h1 : suite = 4865
  · simp [h1] at h
    left
    exact h.symm
  · by_cases h2 : suite = 4867
    · simp [h2] at h
      right
      exact h.symm
    · simp [h1, h2] at h

structure TrafficKeyPlan where
  keyLabel : Bytes
  ivLabel : Bytes
  hpLabel : Bytes
  keyLength : Nat
  ivLength : Nat
  hpLength : Nat

def deriveTrafficKeyPlan (secret : Bytes) (suite : Nat) : Option TrafficKeyPlan :=
  match suiteKeyLength suite with
  | none => none
  | some kl =>
    if secret.length ≠ 32 then none
    else some {
      keyLabel := hkdfExpandLabelInfo labelQuicKey [] kl,
      ivLabel := hkdfExpandLabelInfo labelQuicIv [] 12,
      hpLabel := hkdfExpandLabelInfo labelQuicHp [] kl,
      keyLength := kl,
      ivLength := 12,
      hpLength := kl
    }

theorem deriveTrafficKeyPlan_aes (secret : Bytes) (h : secret.length = 32) :
    ∃ p, deriveTrafficKeyPlan secret 4865 = some p ∧
      p.keyLength = 16 ∧ p.ivLength = 12 ∧ p.hpLength = 16 ∧
      p.keyLabel = hkdfExpandLabelInfo labelQuicKey [] 16 ∧
      p.ivLabel = hkdfExpandLabelInfo labelQuicIv [] 12 ∧
      p.hpLabel = hkdfExpandLabelInfo labelQuicHp [] 16 := by
  refine ⟨{
    keyLabel := hkdfExpandLabelInfo labelQuicKey [] 16,
    ivLabel := hkdfExpandLabelInfo labelQuicIv [] 12,
    hpLabel := hkdfExpandLabelInfo labelQuicHp [] 16,
    keyLength := 16,
    ivLength := 12,
    hpLength := 16 }, ?_, rfl, rfl, rfl, rfl, rfl, rfl⟩
  simp [deriveTrafficKeyPlan, suiteKeyLength, h]

theorem deriveTrafficKeyPlan_chacha (secret : Bytes) (h : secret.length = 32) :
    ∃ p, deriveTrafficKeyPlan secret 4867 = some p ∧
      p.keyLength = 32 ∧ p.ivLength = 12 ∧ p.hpLength = 32 ∧
      p.keyLabel = hkdfExpandLabelInfo labelQuicKey [] 32 ∧
      p.ivLabel = hkdfExpandLabelInfo labelQuicIv [] 12 ∧
      p.hpLabel = hkdfExpandLabelInfo labelQuicHp [] 32 := by
  refine ⟨{
    keyLabel := hkdfExpandLabelInfo labelQuicKey [] 32,
    ivLabel := hkdfExpandLabelInfo labelQuicIv [] 12,
    hpLabel := hkdfExpandLabelInfo labelQuicHp [] 32,
    keyLength := 32,
    ivLength := 12,
    hpLength := 32 }, ?_, rfl, rfl, rfl, rfl, rfl, rfl⟩
  simp [deriveTrafficKeyPlan, suiteKeyLength, h]

theorem deriveTrafficKeyPlan_shape (secret : Bytes) (suite : Nat) (p : TrafficKeyPlan)
    (hs : deriveTrafficKeyPlan secret suite = some p) :
    p.ivLength = 12 ∧ p.hpLength = p.keyLength ∧
    (p.keyLength = 16 ∨ p.keyLength = 32) ∧
    p.keyLabel = hkdfExpandLabelInfo labelQuicKey [] p.keyLength ∧
    p.ivLabel = hkdfExpandLabelInfo labelQuicIv [] 12 ∧
    p.hpLabel = hkdfExpandLabelInfo labelQuicHp [] p.keyLength := by
  unfold deriveTrafficKeyPlan at hs
  split at hs
  · simp at hs
  · rename_i kl hkl
    split at hs
    · simp at hs
    · simp at hs
      subst p
      have hk := suiteKeyLength_some suite kl hkl
      simp [hk]

theorem deriveTrafficKeyPlan_bad_secret (secret : Bytes) (suite : Nat)
    (h : secret.length ≠ 32) :
    deriveTrafficKeyPlan secret suite = none := by
  unfold deriveTrafficKeyPlan
  split
  · rfl
  · simp [h]

theorem deriveTrafficKeyPlan_unsupported (secret : Bytes) (suite : Nat)
    (h1 : suite ≠ 4865) (h2 : suite ≠ 4867) :
    deriveTrafficKeyPlan secret suite = none := by
  unfold deriveTrafficKeyPlan suiteKeyLength
  simp [h1, h2]

def versionSupported (version : Nat) : Bool := version = 1

theorem versionSupported_one : versionSupported 1 = true := rfl

theorem versionSupported_other (version : Nat) (h : version ≠ 1) :
    versionSupported version = false := by
  unfold versionSupported
  simp [h]

def initialDcidValid (dcid : Bytes) : Bool :=
  decide (8 <= dcid.length ∧ dcid.length <= 20)

theorem initialDcidValid_iff (dcid : Bytes) :
    initialDcidValid dcid = true ↔ 8 <= dcid.length ∧ dcid.length <= 20 := by
  simp [initialDcidValid]

theorem initialDcidValid_rejects_short (dcid : Bytes) (h : dcid.length < 8) :
    initialDcidValid dcid = false := by
  simp [initialDcidValid]
  omega

theorem initialDcidValid_rejects_long (dcid : Bytes) (h : dcid.length > 20) :
    initialDcidValid dcid = false := by
  simp [initialDcidValid]
  omega

structure InitialSecretPlan where
  clientLabel : Bytes
  serverLabel : Bytes
  secretLength : Nat

def initialSecretPlan (version : Nat) (dcid : Bytes) : Option InitialSecretPlan :=
  if version ≠ 1 then none
  else if dcid.length < 8 ∨ dcid.length > 20 then none
  else some {
    clientLabel := hkdfExpandLabelInfo labelClientIn [] 32,
    serverLabel := hkdfExpandLabelInfo labelServerIn [] 32,
    secretLength := 32
  }

theorem initialSecretPlan_bad_version (version : Nat) (dcid : Bytes) (h : version ≠ 1) :
    initialSecretPlan version dcid = none := by
  simp [initialSecretPlan, h]

theorem initialSecretPlan_short_dcid (version : Nat) (dcid : Bytes) (h : dcid.length < 8) :
    initialSecretPlan version dcid = none := by
  simp [initialSecretPlan]
  intro _; omega

theorem initialSecretPlan_long_dcid (version : Nat) (dcid : Bytes) (h : dcid.length > 20) :
    initialSecretPlan version dcid = none := by
  simp [initialSecretPlan]
  intro _; omega

theorem initialSecretPlan_valid (dcid : Bytes) (h8 : 8 <= dcid.length) (h20 : dcid.length <= 20) :
    ∃ p, initialSecretPlan 1 dcid = some p ∧ p.secretLength = 32 ∧
      p.clientLabel = hkdfExpandLabelInfo labelClientIn [] 32 ∧
      p.serverLabel = hkdfExpandLabelInfo labelServerIn [] 32 := by
  refine ⟨{
    clientLabel := hkdfExpandLabelInfo labelClientIn [] 32,
    serverLabel := hkdfExpandLabelInfo labelServerIn [] 32,
    secretLength := 32 }, ?_, rfl, rfl, rfl⟩
  simp [initialSecretPlan, h8, h20]

theorem initialSecretPlan_some_shape (version : Nat) (dcid : Bytes) (p : InitialSecretPlan)
    (hs : initialSecretPlan version dcid = some p) :
    p.secretLength = 32 ∧
    p.clientLabel = hkdfExpandLabelInfo labelClientIn [] 32 ∧
    p.serverLabel = hkdfExpandLabelInfo labelServerIn [] 32 := by
  unfold initialSecretPlan at hs
  split at hs
  · simp at hs
  · split at hs
    · simp at hs
    · simp at hs
      subst p
      simp

def updateSecretPlan (suite : Nat) (secret : Bytes) : Option Bytes :=
  match suiteKeyLength suite with
  | none => none
  | some _ =>
    if secret.length ≠ 32 then none
    else some (hkdfExpandLabelInfo labelQuicKu [] 32)

theorem updateSecretPlan_unsupported (suite : Nat) (secret : Bytes)
    (h1 : suite ≠ 4865) (h2 : suite ≠ 4867) :
    updateSecretPlan suite secret = none := by
  unfold updateSecretPlan suiteKeyLength
  simp [h1, h2]

theorem updateSecretPlan_bad_secret (suite : Nat) (secret : Bytes) (h : secret.length ≠ 32) :
    updateSecretPlan suite secret = none := by
  unfold updateSecretPlan
  split
  · rfl
  · simp [h]

theorem updateSecretPlan_valid (secret : Bytes) (h : secret.length = 32) :
    updateSecretPlan 4867 secret = some (hkdfExpandLabelInfo labelQuicKu [] 32) := by
  simp [updateSecretPlan, suiteKeyLength, h]

theorem updateSecretPlan_some_eq (suite : Nat) (secret : Bytes) (info : Bytes)
    (h : updateSecretPlan suite secret = some info) :
    info = hkdfExpandLabelInfo labelQuicKu [] 32 := by
  unfold updateSecretPlan at h
  cases hs : suiteKeyLength suite with
  | none => simp [hs] at h
  | some kl =>
    simp only [hs] at h
    by_cases hlen : secret.length ≠ 32
    · simp [hlen] at h
    · simp [hlen] at h
      exact h.symm

structure KeyPhasePlan where
  nextPhase : Bool
  secretLabel : Bytes

def nextKeyPhasePlan (phase : Bool) (suite : Nat) (secret : Bytes) : Option KeyPhasePlan :=
  match updateSecretPlan suite secret with
  | none => none
  | some info => some { nextPhase := !phase, secretLabel := info }

theorem nextKeyPhasePlan_toggles (phase : Bool) (suite : Nat) (secret : Bytes) (p : KeyPhasePlan)
    (h : nextKeyPhasePlan phase suite secret = some p) : p.nextPhase = !phase := by
  unfold nextKeyPhasePlan at h
  cases hu : updateSecretPlan suite secret with
  | none => simp [hu] at h
  | some info =>
    simp [hu] at h
    subst p
    rfl

theorem nextKeyPhasePlan_secret_label (phase : Bool) (suite : Nat) (secret : Bytes) (p : KeyPhasePlan)
    (h : nextKeyPhasePlan phase suite secret = some p) :
    p.secretLabel = hkdfExpandLabelInfo labelQuicKu [] 32 := by
  unfold nextKeyPhasePlan at h
  cases hu : updateSecretPlan suite secret with
  | none => simp [hu] at h
  | some info =>
    simp [hu] at h
    subst p
    exact updateSecretPlan_some_eq suite secret info hu

theorem toggleKeyPhase_twice (phase : Bool) : (!(!phase)) = phase := by
  cases phase <;> rfl

end XDesign.Stdlib.QUIC
