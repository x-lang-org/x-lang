# Proof Ledger - StdlibCrypto5

## 1. Scope, method, and verification

- Target workspace: `C:\Users\ixion\workspace\x-lang-org\x-lang`.
- Formalization file: `formal/XDesign/StdlibCrypto5.lean`.
- Namespace: `XDesign.Stdlib.Crypto5`; imports: `import Init` only (Lean 4.37.1 core, no Mathlib).
- Modules inspected and modeled: `stdlib/ext/crypto/mldsa.x`, `stdlib/ext/crypto/mlkem.x`, `stdlib/ext/crypto/ecdsa.x`, `stdlib/ext/crypto/x25519.x`, `stdlib/ext/crypto/dsa.x`, `stdlib/ext/crypto/cipherx.x`.
- Source edits: only `stdlib/ext/crypto/dsa.x` and `stdlib/ext/crypto/ecdsa.x` (concrete bugs/fixes below), plus new regression test `test/stdlib/crypto_core_fixes_test.x`.
- Explicitly untouched: `stdlib/ext/crypto/ecdh.x`, `encx.x`, `gocryptox.x`, `mlkem.x`, `formal/XDesign.lean`, compiler and runtime, and no commit was made.
- Machine-checked inventory: 672 `theorem` declarations (409 from the initial pass, 98 in the deepening pass sections 10-11, 138 in the deepening pass 2 sections 12.1-12.7, and 27 in the deepening pass 3 section 13), 206 `def` declarations (119 plus 23 plus 52 plus 12), 7 `structure` declarations (`MldsaParams`, `MldsaBallStep`, `EcdsaCurveId`, `CipherxCtrStateC5`, `CipherxWriterC5`, `EcdsaGroupModel`, `MlkemKemPrimitivesM`). File size: 7492 lines.
- No `sorry`, `admit`, `native_decide`, or custom `axiom` appears in the file. `decide` is used only as kernel reduction (never `native_decide`).
- Encoding: UTF-8, LF line endings, no BOM, trailing newline.

### Verification commands and results

- Lean compilation:
  `cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCrypto5.lean`
  -> exit 0 (only deprecation/unused-variable/unused-simp-argument warnings from Lean core names; no errors; latest run had 205 warning lines).
- Target X tests (compiler `./compiler/_build/default/bin/x.exe run`):
  - `test/stdlib/gomldsa_test.x` -> `mldsa ok`
  - `test/stdlib/dsa_test.x` -> `dsa ok`
  - `test/stdlib/cipherx_test.x` -> `cipherx ok`
  - `test/stdlib/ecdsa_more_test.x` -> `ecdsa more ok`
  - `test/stdlib/ecdh_test.x` -> `ecdh ok`
  - `test/stdlib/crypto_net_test.x` -> `aes ok`
  - `test/stdlib/crypto_core_fixes_test.x` (new) -> `crypto core fixes ok`
  All exited 0.

### Source findings and fixes (summary)

| Module | Finding | Repair | Regression test |
| --- | --- | --- | --- |
| DSA (`dsa.x`) | `sign` and `verify` computed `z` from the entire digest modulo `q`; FIPS 186 requires the leftmost `min(N, outlen)` bits, which for multiple-of-8 `N` (all supported parameter sets) means using only the first `N/8` digest bytes. Wrong for e.g. SHA-256 with 160-bit `q`. | Added `dsa_hash_to_int` (`dsa.x:64`) implementing FIPS truncation (including the generic excess-bit right shift), and used it in `dsa_sign` (`dsa.x:173`) and `dsa_verify` (`dsa.x:231`). Short digests are unchanged. | `crypto_core_fixes_test.x` checks a SHA-256/160-bit signature against manually computed leftmost-160-bit `z`, and verifies that changing the last (discarded) digest byte still verifies. |
| DSA (`dsa.x`) | `dsa_verify` guarded only `bigint_sign(p) == 0`; a negative `p` with otherwise valid range parameters reached `bigint_pow_mod`, which runtime-fails (`modulus must not be negative`) instead of returning `false`. | Changed guard to `bigint_sign(params.p) <= 0` (`dsa.x:220`). | `crypto_core_fixes_test.x` calls `dsa.verify` with `p = -p` and `r = s = 1`, expecting `false` without a runtime crash. |
| ECDSA (`ecdsa.x`) | `ecdsa_public_key_equal` ignored the curve: finite points with the same coordinates on different curves compared equal, and two infinity points on different curves compared equal. | Added `ecdsa_curves_equal` comparing `name`, `bits`, `p`, `n`, `b`, `gx`, `gy` and called it from `ecdsa_public_key_equal` (`ecdsa.x:116`, `ecdsa.x:132`). | `crypto_core_fixes_test.x` checks P-256 vs P-384 equality for finite and infinity keys. |
| ECDSA (`ecdsa.x`) | DER parser accepted negative INTEGER encodings (high bit set without leading `0x00`), redundant leading zero bytes, and non-minimal long-form lengths for both sequence and INTEGER. | Added strict DER checks in `ecdsa_unmarshal_signature`: minimal long length (`ecdsa.x:304`, `ecdsa.x:336`), reject sign-bit-set first byte (`ecdsa.x:347`), reject redundant leading zero (`ecdsa.x:349`). | `crypto_core_fixes_test.x` checks rejection of negative, redundant-zero and non-minimal length forms; acceptance of valid sign padding and valid minimal long-form sequence; real marshal/unmarshal roundtrip and verify_asn1. |
| ML-DSA / X25519 / cipherx | No confirmed source bug found in the targeted scans; residual limitations are documented below rather than patched. | none | existing tests above |

Note: ECDSA `ecdsa_der_length` still encodes only two length bytes and would truncate values >= 65536; actual ECDSA DER signatures are at most 72 bytes (P-256), 104 (P-384), or 141 (P-521) in this implementation, so this source limitation is unreachable for valid signatures and is recorded as a gap/limitation rather than changed.

## 2. Shared helper layer

- Definitions (4): `byteOk, bytesOk, listAllLt, listAnyGe`.
- Theorems (11): `bytesOk_nil, bytesOk_cons, bytesOk_append, bytesOk_map, bytesOk_replicate, bytesOk_range, bytesOk_iff_all, listAllLt_iff, listAllLt_of_forall, listAllLt_forall_of_eq, listAnyGe_iff`.
- Purpose: byte-range predicates `byteOk`/`bytesOk` with append/map/replicate/range closure lemmas, and `listAllLt`/`listAnyGe` bridge lemmas used by module models.

## 3. ML-DSA (`stdlib/ext/crypto/mldsa.x`)

### 3.1 Modeled definitions (77 defs plus `MldsaParams`)

- Constants, Zetas, parameter sets and equality/kind (16): `mldsaQ, mldsaN, mldsaD, mldsaInv256, mldsaHalf, mldsaZetas, mldsaParams44, mldsaParams65, mldsaParams87, mldsaMatch44, mldsaMatch65, mldsaMatch87, mldsaParamsKind, mldsaParamsEqual, mldsaPkSize, mldsaSigSize`.
- Modular arithmetic, centered representatives, bounds (6): `mldsaModAdd, mldsaModSub, mldsaModMul, mldsaCenterInt, mldsaAbsCentered, mldsaPolyExceedsBound`.
- Decompose, high/low bits, UseHint, Power2Round (7): `mldsaGamma2, mldsaDecomposeCore, mldsaDecompose, mldsaHighBits, mldsaUseHint, mldsaLowBitsExceed, mldsaPower2Round`.
- Polynomial helpers, bit packing/unpacking, centered packing (13): `mldsaZeroPoly, mldsaPolyAdd, mldsaPolySub, mldsaMask, mldsaPackChunks, mldsaNatBytes, mldsaBytesNat, mldsaPackValues, mldsaUnpackValues, mldsaPackCenteredValue, mldsaUnpackCenteredValue, mldsaPackCenteredPoly, mldsaUnpackCenteredPoly`.
- Hint row/positions/encode/decode helpers (14): `mldsaRowPositionsGo, mldsaRowPositions, mldsaStrictIncB, mldsaHintRowFromSegment, mldsaSlice, mldsaAllZero, mldsaCumulativeFrom, mldsaHintRowsPositions, mldsaHintIndices, mldsaHintZeros, mldsaHintEnds, mldsaHintEncode, mldsaHintDecodeRows, mldsaHintDecode`.
- Sampling, NTT candidate, sample-in-ball structural fold, message framing, pk/sig encoding, gates (21): `mldsaCoeffEta2, mldsaCoeffEta4, mldsaCoeffFromHalfByte, mldsaBoundedCoeffEta2, mldsaBoundedCoeffEta4, mldsaBoundedCoeff, mldsaNttCandidate, mldsaExpandMaskByteLen, mldsaSetAt, mldsaBallStep, mldsaBallFold, mldsaMessageHashInput, mldsaMessageHashGate, mldsaPkEncode, mldsaPkDecode, mldsaSigZLen, mldsaSigHintOffset, mldsaSigLayoutLength, mldsaSignInternalGate, mldsaDeterministicRnd, mldsaVerifyInternalGate`.

### 3.2 Theorems (274)

#### Constants, Zetas, parameters, and sizes (52)
`mldsaQ_eq_formula, mldsaQ_pos, mldsaQ_gt_half, mldsaQ_half_eq, mldsaQ_mod_256, mldsaQ_odd, mldsaInv256_mul, mldsaInv256_lt, mldsaZetas_length, mldsaZetas_all_lt_q, mldsaZetas_nil_not_mem, mldsaZetas_first, mldsaZetas_last, mldsaZetas_index0, mldsaMatch44_20, mldsaMatch65_20, mldsaMatch87_20, mldsaParamsKind_44, mldsaParamsKind_65, mldsaParamsKind_87, mldsaParamsKind_44_sound, mldsaParamsKind_65_sound, mldsaParamsKind_87_sound, mldsaParamsKind_zero_iff, mldsaParamsKind_pos_of_valid, mldsaParamsEqual_iff, mldsaParamsEqual_refl, mldsaParams_pk_size_pos, mldsaParams_sig_size_pos, mldsaParams_k_pos, mldsaParams_l_pos, mldsaParams_eta_cases, mldsaParams_gamma1Bits_pos, mldsaParams_gamma2Div_cases, mldsaParams_lambda_cases, mldsaParams_pk_size_formula, mldsaParams_sig_size_formula, mldsaParams_pk_44, mldsaParams_pk_65, mldsaParams_pk_87, mldsaParams_sig_44, mldsaParams_sig_65, mldsaParams_sig_87, mldsaParams_tau_le_omega, mldsaParams_beta_lt_gamma1, mldsaParams_beta_lt_gamma2, mldsaParams_chLen_44, mldsaParams_chLen_65, mldsaParams_chLen_87, mldsaParams_zLen_44, mldsaParams_zLen_65, mldsaParams_zLen_87`

#### Modular arithmetic, centered representatives, and bound predicates (41)
`mldsaModAdd_eq_mod, mldsaModAdd_lt, mldsaModSub_eq_mod, mldsaModSub_lt, mldsaModMul_lt, mldsaModAdd_comm, mldsaModAdd_comm_lt, mldsaModAdd_zero_left, mldsaModAdd_zero_right, mldsaModSub_self, mldsaModSub_eq_zero_iff, mldsaModSub_cancel, mldsaModSub_add_cancel, mldsaModMul_comm, mldsaModMul_zero_left, mldsaModMul_zero_right, mldsaModMul_one_left, mldsaModMul_one_right, mldsaModMul_eq_mod, mldsaModMul_mod_left, mldsaModMul_mod_right, mldsaModAdd_mod, mldsaQ_eq_two_half_add_one, mldsaCenterInt_bounds, mldsaAbsCentered_le_half, mldsaAbsCentered_lt_q, mldsaAbsCentered_eq_centerInt_natAbs, mldsaAbsCentered_zero_iff, mldsaAbsCentered_pos_iff, mldsaCenterInt_zero_iff, mldsaCenterInt_wrap, mldsaCenterInt_no_wrap, mldsaAbsCentered_half, mldsaAbsCentered_half_add_one, mldsaAbsCentered_q_minus_one, mldsaAbsCentered_zero, mldsaAbsCentered_q_minus_two, mldsaPolyExceedsBound_iff, mldsaPolyExceedsBound_false_iff, mldsaPolyExceedsBound_accepts, mldsaPolyExceedsBound_rejects`

#### Decompose, UseHint, LowBits, and Power2Round (44)
`mldsaGamma2_88, mldsaGamma2_32, mldsaGamma2_88_pos, mldsaGamma2_32_pos, mldsaGamma2_88_lt_q, mldsaGamma2_32_lt_q, mldsaTwoGamma2_88, mldsaTwoGamma2_32, mldsaQm1_eq_44_twoGamma2, mldsaQm1_eq_16_twoGamma2, mldsaDecompose_sample_88_0, mldsaDecompose_sample_32_0, mldsaDecompose_sample_88_qm1, mldsaDecompose_sample_32_qm1, mldsaDecompose_sample_88_g2, mldsaDecompose_sample_88_g2_add_one, mldsaDecompose_sample_32_g2, mldsaDecompose_sample_32_g2_add_one, mldsaDecomposeCore_bounds, mldsaDecomposeCore_r1_lt, mldsaDecomposeCore_r0_bounds, mldsaDecompose_r1_lt, mldsaDecompose_r0_bounds, mldsaUseHint_hint_zero, mldsaUseHint_lt, mldsaUseHint_hint_ne_zero_formula, mldsaUseHint_sample_0, mldsaUseHint_sample_1, mldsaUseHint_sample_2, mldsaLowBitsExceed_iff, mldsaLowBitsExceed_false_iff, mldsaLowBitsExceed_accepts, mldsaLowBitsExceed_rejects, mldsaLowBitsAbs_le_gamma2, mldsaLowBitsExceed_bound_above_gamma2, mldsaPower2Round_sample_0, mldsaPower2Round_sample_4096, mldsaPower2Round_sample_4097, mldsaPower2Round_sample_8191, mldsaPower2Round_sample_8192, mldsaPower2Round_sample_qm1, mldsaPower2Round_r0_bounds, mldsaPower2Round_reconstruct, mldsaPower2Round_r1_lt_1024`

#### Polynomials, bit packing, centered packing, hint rows (43)
`mldsaZeroPoly_length, mldsaZeroPoly_all_lt_q, mldsaPolyAdd_length, mldsaPolySub_length, mldsaPolyAdd_getD, mldsaPolySub_getD, mldsaPolyAdd_all_lt_q, mldsaPolySub_all_lt_q, mldsaPolyAdd_pointwise_comm, mldsaPolySub_pointwise_cancel, mldsaMask_lt, mldsaMask_zero, mldsaMask_10, mldsaMask_18, mldsaMask_20, mldsaMask_6, mldsaMask_4, mldsaPackChunks_head_mod, mldsaPackChunks_head_div, mldsaPackChunks_lt, mldsaPackChunks_tail_div, mldsaPackChunks_extract, mldsaNatBytes_length, mldsaBytesNat_natBytes, mldsaNatBits_le_ceil8, mldsaPackChunks_lt_256pow, mldsaPackValues_length, mldsaPackValues_length_256, mldsaBytesNat_packValues, mldsaUnpackValues_length, mldsaUnpackValues_getD, mldsaUnpackValues_packValues_getD, mldsaUnpackValues_packValues, mldsaPackCenteredPoly_length, mldsaUnpackCenteredPoly_length, mldsaUnpackCenteredValue_lt_q, mldsaUnpackCenteredPoly_getD, mldsaUnpackCenteredPoly_all_lt_q, mldsaCenterInt_eq_self_of_nonneg, mldsaPackCenteredValue_lt_pow, mldsaPackCenteredValue_roundtrip, mldsaUnpackValues_packValues_getD_256, mldsaPackCenteredPoly_roundtrip`

#### Hint encoding/decoding and canonical roundtrip (20)
`mldsaRowPositionsGo_lt, mldsaRowPositionsGo_mem, mldsaRowPositions_mem_iff, mldsaStrictIncB_append_single, mldsaRowPositionsGo_strict, mldsaRowPositions_strict, mldsaRowPositions_all_lt, mldsaHintRowFromSegment_rowPositions, mldsaAllZero_iff, mldsaCumulativeFrom_length, mldsaHintRowsPositions_length, mldsaHintEnds_length, mldsaHintZeros_length, mldsaHintIndices_length, mldsaHintEncode_length, mldsaHintEncode_length_bad, mldsaHintDecodeRows_flat, mldsaHintRowsPositions_eq_map, mldsaCumulativeFrom_le_sum, mldsaHintDecode_encode`

#### Half-byte sampling, NTT candidate, sample-in-ball model, message framing, pk/sig sizes, input gates (67)
`mldsaCoeffFromHalfByte_two, mldsaCoeffFromHalfByte_four, mldsaCoeffEta2_accept, mldsaCoeffEta4_accept, mldsaCoeffFromHalfByte_eta2_accept, mldsaCoeffFromHalfByte_eta4_accept, mldsaCoeffEta2_bounds, mldsaCoeffEta4_bounds, mldsaCoeffFromHalfByte_eta2_bounds, mldsaCoeffFromHalfByte_eta4_bounds, mldsaCoeffFromHalfByte_eta15, mldsaBoundedCoeff_two, mldsaBoundedCoeff_four, mldsaBoundedCoeffEta2_none_iff, mldsaBoundedCoeffEta4_none_iff, mldsaBoundedCoeff_eta2_none_iff, mldsaBoundedCoeff_eta4_none_iff, mldsaBoundedCoeffEta2_lt_q, mldsaBoundedCoeffEta4_lt_q, mldsaBoundedCoeff_eta2_lt_q, mldsaBoundedCoeff_eta4_lt_q, mldsaBoundedCoeff_samples, mldsaNttCandidate_lt_pow23, mldsaNttCandidate_mask_top_bit, mldsaNttCandidate_accept_lt_q, mldsaNttCandidate_reject_ge_q, mldsaExpandMaskByteLen_17, mldsaExpandMaskByteLen_19, mldsaExpandMaskByteLen_44, mldsaExpandMaskByteLen_65, mldsaExpandMaskByteLen_87, mldsaExpandMaskPoly_length, mldsaExpandMask_valid_gamma1, mldsaSetAt_length, mldsaSetAt_mem, mldsaSetAt_preserves, mldsaBallStep_length, mldsaBallFold_length, mldsaBallStep_preserves, mldsaBallFold_preserves, mldsaBallFold_valid, mldsaMessageHashGate_iff, mldsaMessageHashInput_length, mldsaMessageHashInput_eq_prefix, mldsaMessageHashInput_getD64, mldsaMessageHashInput_getD65, mldsaMessageHashInput_drop_message, mldsaPkEncode_length, mldsaPkEncode_size_44, mldsaPkEncode_size_65, mldsaPkEncode_size_87, mldsaPkDecode_t1_length, mldsaPkDecode_rho_length, mldsaSigLayoutLength_eq_sigSize, mldsaSigHintOffset_44, mldsaSigHintOffset_65, mldsaSigHintOffset_87, mldsaSigLayoutLength_44, mldsaSigLayoutLength_65, mldsaSigLayoutLength_87, mldsaSignInternalGate_iff, mldsaDeterministicRnd_length, mldsaDeterministicRnd_all_zero, mldsaSignDeterministicGate, mldsaVerifyInternalGate_iff, mldsaVerifyInternalGate_implies_params, mldsaVerifyInternalGate_signature_layout`

#### Public-key decode roundtrip and byte/Nat arithmetic lemmas (7)
`mldsaExtractAddPow2, mldsaBytesNat_append, mldsaBytesNat_lt_pow, mldsaUnpackValues_append_tail_getD, mldsaFlatten_drop_chunks, mldsaUnpackValues_drop_offset, mldsaPkDecode_encode`

### 3.3 Key proven results in ML-DSA

- `q = 2^23 - 2^13 + 1`, `q % 256 = 1`, `inv256 * 256 = 1 (mod q)`, all 256 Zetas are present and `< q`.
- Parameter classification soundness/completeness, size formulas `pkSize = 32 + 320*k`, `sigSize = chLen + l*zLen + omega + k`, beta bounds versus gamma1/gamma2, and concrete sizes for ML-DSA-44/65/87.
- Modular add/sub/mul range/cancellation/commutativity laws; centered representative absolute-value bounds and `polyExceedsBound`/`lowBitsExceed` acceptance/rejection gates.
- Full generic decompose bounds: for `Q - 1 = M * 2*g2`, `r1 < M` and `r0 in [-g2, g2]`, instantiated for gamma2 divisors 88 and 32; UseHint formulas; Power2Round bounds, reconstruction, and `r1 < 1024`; low-bit absolute bounds.
- Bit packing: little-endian chunk recursion, extraction/division lemmas, `packValues`/`unpackValues` length and full roundtrip, and centered `z` packing roundtrip for valid bounded coefficients (`packCenteredValue` is a Nat model valid on the FIPS `z` domain; see gaps).
- Hint rows: strict increasing positions in bounds, row reconstruction from segments, flattened decode lemma, and full canonical hint encode/decode roundtrip `mldsaHintDecode_encode` under row length 256, 0/1 entries, and total hint count `<= omega`.
- Sampling/validation layer: half-byte accept/reject gates for eta=2 (`b <= 14`) and eta=4 (`b <= 8`), accepted coefficient bounds `< q`; NTT candidate 23-bit bound and top-bit masking; expand-mask byte lengths 576/640 and output length 256; structural sample-in-ball fold preserves length 256 and values in `{0, 1, q-1}`; message framing length `66 + |ctx| + |msg|`, delimiter/context-length bytes and message drop, with context `<= 255` and `tr.length = 64` gate iff; pk encode length and concrete 1312/1952/2592 sizes; signature layout offset and size equalities; sign/verify input gates and deterministic 32-zero `rnd` properties.
- Public-key decode roundtrip `mldsaPkDecode_encode`: for canonical 32-byte rho, `k` polynomials of length 256 with all entries `< 1024`, decoding the encoded key returns `(rho, t1)`. This relies on new lemmas for concatenated little-endian byte values, tail independence of 10-bit extraction, and dropping 320-byte chunks.

### 3.4 ML-DSA gaps and assumptions

- Deepening pass 2 (sections 12.1-12.3) now proves pointwise NTT multiplication laws (`mldsaNttMul_comm`, `mldsaNttMul_assoc`, `mldsaNttMul_zero_left/right`), butterfly bounds and inverse (`mldsaButterflyInv_butterfly`), the full 8-layer ML-DSA NTT/inverse-NTT list-model loop equivalence with Zeta sign pairing and final `inv256` normalization (`mldsaInvNtt_ntt`), and the schoolbook negacyclic convolution length/bounds/zero/delta/shift-wrap laws (`mldsaNegConv_*`, `mldsaShiftWrap`). Remaining gap: conversion of the functional list-layer schedule to the source in-place mutable-array implementation, and the connection of the convolution model to a proved inverse NTT multiplication theorem, are not formalized.
- SHAKE128/SHAKE256, Keccak internals, CSPRNG (`crand`), and `sha3` error paths are trusted primitives; rejection-sampling loop termination and exact stream consumption are not proved.
- `sample_in_ball` is modeled as `mldsaBallFold` over abstract `MldsaBallStep` choices; length and value-set invariants are proved, but the stream-driven `while j > i` rejection loop, exact Fisher-Yates index distribution, and the nonzero count bound `<= tau` are not formally proved.
- `mldsaPackCenteredValue` is a Nat-domain model of two's-complement signed packing; it roundtrips on the bounded valid `z` domain but does not model arbitrary out-of-range integers or the source masking of negative `Int` values outside the valid domain.
- Full FIPS 204 KeyGen/Sign/Verify loops, rejection branches after z/r0/ct0/hint weight, deterministic/hedged RNG behavior, SHAKE input memory layout, and error-result plumbing are not proved in Lean; only the parameter/length gates, pure arithmetic/packing primitives, and key encode/decode roundtrip are modeled.
- `mldsa_pk_decode` does not validate canonicality of `t1` values beyond the modeled `< 1024` range; `tr` trust, public-key validation, and side-channel/constant-time properties are uncovered.

## 4. ECDSA (`stdlib/ext/crypto/ecdsa.x`)

### 4.1 Modeled definitions (13 defs plus `EcdsaCurveId`)
- `ecdsaDigestTakeBits, ecdsaDigestShiftBits, ecdsaBytesToNatBEC5, ecdsaDigestScalarModel, ecdsaCurveEqual, ecdsaPointEqualModel, ecdsaPublicKeyEqualModel, ecdsaCurveM256, ecdsaCurveM384, ecdsaDerLengthModel, ecdsaDerDecodeLengthModel, ecdsaDerIntContentOk, ecdsaDerSeqMax`.

### 4.2 Theorems (47)

#### Digest truncation and scalar model (13)
`ecdsaDigestTakeBits_le_len, ecdsaDigestTakeBits_le_bits, ecdsaDigestShiftBits_eq_zero_of_le, ecdsaDigestShiftBits_eq_sub_of_le, ecdsaDigestShift_sha256_p256, ecdsaDigestShift_sha384_p256, ecdsaDigestShift_sha512_p256, ecdsaDigestShift_sha384_p384, ecdsaDigestShift_sha512_p384, ecdsaDigestShift_sha512_p521, ecdsaBytesToNatBEC5_lt, ecdsaDivPowLt, ecdsaDigestScalarModel_lt`

#### Curve-aware equality and point model (11)
`ecdsaCurveEqual_iff, ecdsaCurveEqual_refl, ecdsaPointEqualModel_both_inf, ecdsaPointEqualModel_first_inf, ecdsaPointEqualModel_second_inf, ecdsaPointEqualModel_finite, ecdsaPublicKeyEqualModel_curve_mismatch, ecdsaPublicKeyEqualModel_same_curve, ecdsaCurves_p256_p384_distinct, ecdsaPublicKeyEqualModel_diff_curves_finite, ecdsaPublicKeyEqualModel_diff_curves_inf`

#### DER length encoding/decoding and minimal-form rejection (13)
`ecdsaDerLengthModel_short, ecdsaDerLengthModel_medium, ecdsaDerLengthModel_long, ecdsaDerLengthModel_bytes, ecdsaDerLengthModel_length_le, ecdsaDerLengthDecode_short, ecdsaDerLengthDecode_medium, ecdsaDerLengthDecode_long, ecdsaDerDecodeLength_rejects_nonminimal_1, ecdsaDerDecodeLength_rejects_nonminimal_2, ecdsaDerDecodeLength_rejects_zero_nbytes, ecdsaDerDecodeLength_rejects_three_nbytes, ecdsaDerDecodeLength_rejects_truncated`

#### DER INTEGER content validation and signature size bounds (10)
`ecdsaDerIntContentOk_empty, ecdsaDerIntContentOk_negative, ecdsaDerIntContentOk_redundant_zero, ecdsaDerIntContentOk_sign_pad, ecdsaDerIntContentOk_single_zero, ecdsaDerIntContentOk_single_pos, ecdsaDerIntContentOk_nonzero_high_ok, ecdsaDerSeqMax_p256, ecdsaDerSeqMax_p384, ecdsaDerSeqMax_p521`

### 4.3 Key proven results in ECDSA

- Digest-to-scalar bit policy: `takeBits = min(8*len, nBits)`, shift `8*len - takeBits`; concrete shifts for SHA-256/384/512 on P-256/P-384/P-521; big-endian scalar model `< 2^nBits` for all byte lists, using `ecdsaDivPowLt`.
- Fixed key equality model: `ecdsaCurveEqual_iff` relates equality to all seven curve fields, reflexivity holds, public key equality requires curve equality, and a concrete P-256/P-384 pair with equal coordinates (finite and infinity) compares false.
- Strict DER length model: short/medium/long encode lemmas, byte-range bounds, inverse decode for every `n < 65536`, rejection of non-minimal long forms (`[129,5]`, `[130,0,128]`), zero length-byte count, three-byte length, and truncated length.
- Strict DER INTEGER content model: rejects empty, high-bit-set negative first byte, and redundant leading zero (`[0, small]`); accepts single zero, single positive `< 128`, valid sign padding `[0, >=128]`, and nonzero small-leading content. Maximal sequence size arithmetic: P-256 72 bytes, P-384 104, P-521 141 (matching `ECDSA_P256_SIGNATURE_MAX = 72`).

### 4.4 ECDSA gaps and assumptions

- Elliptic curve arithmetic (`elliptic.x`: field mul/inv, point add/double/scalar multiplication, curve constants, on-curve and uncompress/unmarshal validation), bigint arithmetic, SHA-2 compression, and the deterministic RFC6979-like nonce loop (`counter < 256`, SHA-512 input) are not formalized in this file. Section 12.5 proves the algebraic ECDSA verification identity in an abstract group model (`EcdsaGroupModel`, `ecdsaVerifyPoint_eq_signingPoint`) once the group scalar laws and order are assumed.
- Section 12.6 extends the DER model to full canonical INTEGER encoding/decoding and full two-INTEGER SEQUENCE parsing: raw big-endian bytes roundtrip (`ecdsaRawBytesBE_value`), content canonicality/sign padding (`c5DerIntContent_ok`), integer decoder roundtrip (`c5DerDecodeInt_enc`), and signature sequence decoder roundtrip (`c5DerDecodeSig_enc`) for `r,s < 256^128`. The decoder reproduces the source tag/length/offset/trailing guards; exhaustive rejection proofs for every malformed input are not enumerated, and lengths `>= 65536` remain outside the encoded domain.
- `ecdsa_der_length` truncation at lengths >= 65536 remains a documented source limitation; the formal DER length model matches it only for the reachable `< 65536` range.
- Source `ecdsa_sign_digest`/`ecdsa_verify_digest` full probabilistic nonce/retry behavior, ECDH wrapper conversions, and constant-time/side-channel resistance are not proved.

## 5. X25519 (`stdlib/ext/crypto/x25519.x`)

### 5.1 Modeled definitions (9 defs)
- `x25519LimbFromPair, x25519EncodeLimbs, x25519DecodeLimbs, x25519ClampByteC5, x25519LadderSwapStepC5, x25519LadderSwapRunC5, x25519ScalarBitC5, x25519ClampListC5, x25519ScalarBitsDownC5`.

### 5.2 Theorems (23)

#### Limb encoding/decoding roundtrip and byte bounds (9)
`x25519EncodeLimbs_length, x25519EncodeLimbs_bytes, x25519DecodeLimbs_length_le, x25519DecodeLimbs_length_eq, x25519LimbFromPair_encode, x25519DecodeLimbs_encodeLimbs, x25519EncodeLimbs_16_length, x25519DecodeLimbs_16_length, x25519FeBytes_roundtrip`

#### Clamp and top-bit mask bit properties (6)
`x25519ClampByteC5_low3, x25519ClampByteC5_lowbit, x25519ClampByteC5_31_high_bit, x25519ClampByteC5_31_lt_128, x25519MaskHighBit_idempotent, x25519MaskHighBit_clears`

#### Ladder swap schedule and clamped scalar bit behavior (8)
`x25519LadderSwapRunC5_length, x25519LadderSwapRunC5_values, x25519LadderSwapRunC5_append_single, x25519ScalarBitC5_zero, x25519ClampListC5_length, x25519ClampListC5_getD_zero, x25519ClampedScalarBit0, x25519LadderFinalSwapClamped`

### 5.3 Key proven results in X25519

- Limb byte modeling: `x25519EncodeLimbs` produces exactly `2*n` bytes with all bytes `< 256`; `x25519DecodeLimbs` length is bounded by `n` and equals `n` when at least `2*n` bytes are available; `decode(encode n limbs) = limbs.take n` for limbs with entries `< 65536`; full 16-limb roundtrip `x25519FeBytes_roundtrip`.
- Clamp byte model: byte 0 low 3 bits and low bit are zero; byte 31 has high bit clear and value `< 128`; high-bit mask `&&& 127` is idempotent and clears bit 128.
- Ladder swap schedule: abstract swap run length equals bit-list length, every emitted swap flag is 0 or 1, appending a final bit makes final state `bit &&& 1`; clamped scalar's bit 0 is zero, so the modeled ladder final swap state is zero.
- No source bug was found; the source file was not edited.

### 5.4 X25519 gaps and assumptions

- Section 12.7 models the 16-limb radix-2^16 carry pass (`x25519CarryScan`, `x25519CarryPass`, `x25519CarryPasses`) and proves each pass preserves the limb-array value modulo `p = 2^255-19` via the 38 wraparound (`x25519CarryScan_val`, `x25519CarryPass_val_mod`, `x25519CarryPasses_val_mod`). The canonical final conditional subtraction loop, field add/sub/mul/inverse limb implementations, and the full Montgomery ladder recurrence are still not proved at the limb-array level; `StdlibCrypto2.lean` value-level field add/mul laws abstract limb arrays as Nat values.
- The full Montgomery ladder recurrence, point doubling/differential addition formulas, inversion exponentiation `a^(p-2)`, RFC 7748 test vectors, low-order all-zero secret rejection, and full `x25519_scalarmult` Result logic are not proved in this file.
- Point high-bit clearing is represented by byte-mask lemmas, not by a complete list-update model of `u_bytes[31] &= 127`; clamp idempotence for all bytes and side-channel/constant-time behavior are not proved.

## 6. DSA (`stdlib/ext/crypto/dsa.x`)

### 6.1 Modeled definitions (9 defs)
- `dsaBytesToNatBE, dsaHashPrefixBytes, dsaHashTruncated, dsaHashToIntGeneral, dsaVerifyPrecheckOldP, dsaVerifyPrecheckNewP, dsaVerifyRangeOk, dsaVerifyGate, dsaSignGate`.

### 6.2 Theorems (26)

#### Corrected FIPS digest truncation (11)
`dsaBytesToNatBE_lt, dsaHashTruncated_lt_pow, dsaHashTruncated_lt_two_pow, dsaHashTruncated_mod_lt, dsaHashTruncated_short, dsaHashPrefixBytes_append, dsaHashTruncated_append_ignored, dsaHashToIntGeneral_eq_truncated, dsaHashTruncated_regression_zero, dsaBytesToNatBE_regression_full, dsaHashTruncated_regression_differs`

#### Negative-p verify gate (old vs fixed) (5)
`dsaVerifyPrecheckNewP_iff, dsaVerifyPrecheckNewP_neg, dsaVerifyPrecheckNewP_zero, dsaVerifyPrecheckNewP_pos, dsaVerifyPrecheckOldP_accepts_negative`

#### Signature range checks and combined gates (10)
`dsaVerifyRangeOk_iff, dsaVerifyRangeOk_r_zero, dsaVerifyRangeOk_r_ge_q, dsaVerifyRangeOk_s_zero, dsaVerifyRangeOk_s_ge_q, dsaVerifyRangeOk_accepts, dsaVerifyGate_iff, dsaVerifyGate_neg_p, dsaSignGate_iff, dsaSignGate_neg_p`

### 6.3 Key proven results in DSA

- Big-endian digest Nat value strictly below `256^length`; truncated hash value below `256^ceil(8N/8)` and below `2^N` when `N % 8 = 0`; modulo `q` result `< q`; short digests are unchanged; appending digest bytes beyond the prefix is ignored.
- General FIPS hash-to-int (`dsaHashToIntGeneral`) equals the prefix-byte truncated model when `N % 8 = 0`.
- Regression witness: `dsaHashTruncated (replicate 20 0 ++ [1]) 160 = 0` while the old full-digest value is `1`; for every `q > 1` the old/new residues are `1` vs `0`.
- Old negative-p check (`p != 0`) accepted negative `p`; new check (`0 < p`) rejects it; zero and negative rejections, positive acceptance, range rejections for `r=0`, `r>=q`, `s=0`, `s>=q`, and combined verify/sign gate iff theorems.
- Both DSA source fixes are exercised by `test/stdlib/crypto_core_fixes_test.x`.

### 6.4 DSA gaps and assumptions

- BigInt representation/arithmetic (`bigint_pow_mod`, `bigint_mod_inverse`, division/remainder, byte conversion), CSPRNG and primality testing in parameter/key generation, and prime parameter loops are trusted and not proved.
- Section 12.4 proves the DSA verification algebraic identity (`dsaVerifyAlgebraic`) for a linear modular power model `algPow` with period `q`: given `r = g^k mod p mod q`, `s = k^{-1}(z + x r) mod q`, and valid inverses, `g^{u1} y^{u2} mod p mod q = r`. Remaining gaps: nonce retry loop (`attempts=10`), bigint representation, inverse-failure branches, and integration of the truncated-hash `z` with this algebraic model are not formalized.
- Signed `BigInt` range semantics for `r`, `s` and negative `q`/`g`/`y` are not fully modeled: the Crypto5 range gate uses Nat `q,r,s`, and only the concrete `p` signed check is modeled. `dsa_verify` still does not validate `g`/`y` positivity beyond the source's existing behavior; numeric safety of subsequent `pow_mod` for exotic invalid parameters is not proved.
- Side-channel and constant-time properties are not analyzed.

## 7. cipherx (`stdlib/ext/crypto/cipherx.x`)

### 7.1 Modeled definitions (7 defs plus `CipherxCtrStateC5`, `CipherxWriterC5`)
- `cipherxIncRevC5, cipherxInc128C5, cipherxCtrStepC5, cipherxCtrCryptC5, cipherxCbcGateC5, cipherxWriterWriteC5, cipherxWriterCloseC5` plus state structures.

### 7.2 Theorems (28)

#### Byte mask, XOR bounds, and cancellation (3, `cipherxXorCancelMaskC5`)
`cipherxByteMaskIdC5, cipherxAnd255LtC5, cipherxXorLt256C5, cipherxXorCancelMaskC5`

#### 128-bit counter increment model (7)
`cipherxIncRevC5_length, cipherxInc128C5_length, cipherxInc128C5_vector_last, cipherxInc128C5_vector_carry, cipherxInc128C5_vector_wrap, cipherxIncRevC5_bytes, cipherxInc128C5_bytes`

#### CTR key step, stream crypt length/bytes/state independence/involution (4, `cipherxCtrCryptC5_involutive`)
`cipherxCtrStepC5_key_lt, cipherxCtrCryptC5_length, cipherxCtrCryptC5_bytes, cipherxCtrCryptC5_state_independent, cipherxCtrCryptC5_involutive`

#### CBC IV/input-length gate (4)
`cipherxCbcGateC5_iff, cipherxCbcGateC5_bad_iv, cipherxCbcGateC5_bad_len, cipherxCbcGateC5_ok`

#### Writer closed/error state machine (8)
`cipherxWriterWriteC5_closed, cipherxWriterWriteC5_open_ok, cipherxWriterWriteC5_open_fail, cipherxWriterWriteC5_after_close, cipherxWriterCloseC5_closed, cipherxWriterCloseC5_already_closed, cipherxWriterCloseC5_idempotent, cipherxWriterCloseC5_open_fail`

### 7.3 Key proven results in cipherx

- `cipherxByteMaskIdC5` and `cipherxXorLt256C5`: masking 8-bit bytes and XOR of two bytes remain `< 256`.
- Counter increment reverse-carry model: length preserved (`cipherxInc128C5_length`), output bytes `< 256`, concrete vectors for no-carry, carry propagation, and 16-bit wrap (`[0,0,5] -> [0,0,6]`, `[0,0,255] -> [0,1,0]`, `[255,255] -> [0,0]`).
- CTR stream model `cipherxCtrCryptC5`: output length equals input length, bytes remain bytes, final state depends only on input length (not byte contents), and encryption is involutive for arbitrary block function `E`: encrypting the ciphertext with the same initial state returns `input.map (fun b => b &&& 255)`. This proves the stream XOR/key-refill/counter logic is self-inverse structurally.
- CBC mode gate `cipherxCbcGateC5` accepts iff `ivLen = 16` and `srcLen % 16 = 0`; invalid IV and non-block lengths are rejected.
- Writer state machine: write on closed sets error and returns none while remaining closed; successful write on open leaves state unchanged; failed write sets error; closing sets closed true even on I/O failure; closing an already-closed writer returns `(some (), w)` and close is idempotent.

### 7.4 cipherx gaps and assumptions

- Actual AES block encryption/decryption correctness, key expansion, `aes.inc128` runtime equivalence to the modeled counter increment (beyond small vectors), and block error propagation remain unproved. The CBC xor16 block-list model is now proved in both directions: `cipherxCbcDecC5_encC5` here and `cipherxCbcEncBlocks_decBlocks` in `StdlibCrypto2.lean`; this file also adds CTR state/involution and richer writer error-state proofs. The block cipher `E`/`D` stays abstract with inverse/length/byte hypotheses.
- The writer model abstracts `io.write`/`io.close` results to Bool and the `Option<Error>` field to a `hasErr` bit; actual error values, last-error overwrite semantics, partial writes, and `io` buffering are not modeled. Stream reader (`io.read`, empty read, negative/zero count) is not extended beyond Crypto2 coverage.
- No constant-time/side-channel claims are made for block operations or state transitions.

## 8.1 Deepening pass inventory (`StdlibCrypto5.lean` sections 10-11)

This pass added 98 theorems and 23 definitions (507 theorems / 142 defs total).
It does not edit any stdlib source.

### Section 10: ML-KEM constants/encoding/NTT primitives and ML-DSA/cipherx extensions

New definitions (20):
`mlkemQ, mlkemN, mlkemInv128, mlkemZetas, mlkemGammas, mlkemModAdd, mlkemModSub, mlkemModMul, mlkemButterfly, mlkemButterflyInv, mlkemNttMul, mlkemCompress, mlkemDecompress, mlkemPolyEncode12, mlkemPolyDecode12, mlkemCbdPair, mlkemSampleNttD1, mlkemSampleNttD2, mldsaButterfly, mldsaNttMul`.
New definitions in the section-10 cipherx part (3): `cipherxXor16C5, cipherxCbcEncC5, cipherxCbcDecC5`.

Theorem groups (85 in section 10):
- Helper range lemmas (3): `c5GetDMapRange, c5And255Lt, c5GetDLt`.
- ML-KEM constants, Zetas/Gammas (15): `mlkemQ_eq, mlkemN_eq, mlkemQ_pos, mlkemQ_mod256, mlkemQ_eq_13_mul_256_add_one, mlkemInv128_mul, mlkemZetas_length, mlkemGammas_length, mlkemZetas_all_lt_q, mlkemGammas_all_lt_q, mlkemZetas_first, mlkemZetas_second, mlkemZetas_last, mlkemZeta_second_square, mlkemGammas_formula`.
- ML-KEM modular arithmetic and butterfly bounds (20): `mlkemModAdd_eq_mod, mlkemModAdd_lt, mlkemModSub_eq_mod, mlkemModSub_lt, mlkemModMul_lt, mlkemModAdd_comm, mlkemModAdd_zero_left, mlkemModAdd_zero_right, mlkemModSub_self, mlkemModSub_cancel, mlkemModMul_comm, mlkemModMul_zero_right, mlkemModMul_zero_left, mlkemModMul_one_right, mlkemModMul_one_left, mlkemModAdd_mod, mlkemModMul_mod_left, mlkemModMul_mod_right, mlkemModMul_mod_both, mlkemButterfly_lt`.
- ML-KEM NTT multiplication, compression/decompression, polynomial 12-bit encoding (19): `mlkemNttMul_length, mlkemNttMul_getD, mlkemNttMul_all_lt_q, mlkemNttMul_comm, mlkemNttMul_zero_right, mlkemCompress_lt_pow, mlkemDecompress_bound_d4, mlkemDecompress_bound_d5, mlkemDecompress_bound_d10, mlkemDecompress_bound_d11, mlkemCompress_lt_256_d4, mlkemCompress_lt_256_d5, mlkemPolyEncode12_length, mldsaNatBytes_bytes, mlkemPolyEncode12_bytes', mlkemPolyDecode12_encode, mlkemPolyDecode12_length, mlkemPolyDecode12_all_lt_q, mlkemPolyDecode12_rejects_short`.
- ML-KEM CBD and NTT sampling (8): `mlkemCbdPair_mod, mlkemCbdPair_bounds, mlkemSampleNttD1_lt_4096, mlkemSampleNttD2_lt_4096, mlkemSampleNttD1_accept_lt_q, mlkemSampleNttD1_reject_ge_q, mlkemSampleNttD2_accept_lt_q, mlkemSampleNttD2_reject_ge_q`.
- ML-DSA pointwise NTT multiplication and butterfly (8): `mldsaNttMul_length, mldsaNttMul_getD, mldsaNttMul_all_lt_q, mldsaNttMul_comm, mldsaNttMul_zero_right, mldsaModMul_assoc, mldsaNttMul_assoc, mldsaButterfly_lt`.
- cipherx byte/XOR helpers and CBC C5 block lists (12): `c5And255EqMod, c5XorMod256, c5XorCancelRight, c5XorCancelMask, cipherxXor16C5_length, cipherxXor16C5_bytes, cipherxXor16C5_getD, cipherxXor16C5_involutive, cipherxXor16C5_cancel_blocks, cipherxCbcEncC5_length, cipherxCbcDecC5_length, cipherxCbcDecC5_encC5`.

### Section 11: DER length roundtrip, ML-KEM/ML-DSA ring laws, butterfly inverse bounds

New theorems (13):
`ecdsaDerDecodeLength_roundtrip, mldsaModAdd_assoc, mldsaModMul_mod_both, mldsaModMul_add_left, mldsaModMul_add_right, mlkemModAdd_assoc, mlkemModMul_assoc, mlkemModMul_add_left, mlkemModMul_add_right, mldsaNttMul_zero_left, mlkemButterflyInv_lt, mlkemButterfly_zero_b, mlkemButterflyInv_zero_b`.

Key new results:
- ML-KEM constants/Zetas: `q = 3329`, `n = 256`, `128^{-1} = 3303`, 128 Zetas/Gammas with length/bounds and `1729^2 mod 3329 = q-1`; Gamma table formula `gamma_i = 17 * zeta_i^2 mod q` for all 128 indices.
- ML-KEM modular arithmetic laws with bounds; `mlkemCompress` range `< 2^d`, decompression bounds for d=4/5/10/11; 12-bit polynomial encode length 384 and `decode(encode f)=some f` for length 256 and all entries `< q`; rejection of truncated data; CBD pair and NTT sampling range/accept-reject lemmas.
- ML-DSA pointwise NTT multiplication comm/assoc/zero and all-coefficient `< q`, butterfly bounds, modular associativity/distributivity; no NTT inverse cancellation or convolution theorem.
- cipherx CBC block-list XOR model: xor16 involutive/cancel, CBC encrypt-after-decrypt roundtrip `cipherxCbcDecC5_encC5` under block-cipher inverse/length/byte hypotheses.
- `ecdsaDerDecodeLength_roundtrip`: DER length decode inverts encode for every `n < 65536` and arbitrary trailing bytes.
- `mlkemButterflyInv_lt`, `mlkemButterfly_zero_b`, `mlkemButterflyInv_zero_b`: inverse butterfly range and degenerate b=0 behavior. The general inverse identity with `zInv` (including the 128^{-1} scaling and Zeta pairing) is not yet proved.

Remaining gaps specific to this pass:
- Full ML-KEM NTT/inverse NTT loop reindexing, 7-layer butterfly schedule, Zeta sign pairing, and final `*3303` normalization are not proved equivalent to the model; `mlkemButterflyInv` inverse main theorem is not supplied.
- ML-DSA full NTT/inverse NTT loops, coefficient growth, and negacyclic convolution correctness remain uncovered (pointwise list multiplication laws are algebraic only).
- No full ML-KEM KEM/encapsulation/decapsulation or ML-DSA signing/verification correctness; sampling streams/Keccak remain trusted.
- CBC correctness remains parametric in the block cipher inverse/length/byte hypotheses; no actual AES roundtrip is connected in Crypto5.

## 8.2 Deepening pass 2 inventory (`StdlibCrypto5.lean` sections 12.1-12.7)

This pass added 138 theorems, 52 definitions, and 1 structure (`EcdsaGroupModel`), bringing the file to 645 theorems / 194 defs / 6 structures. No stdlib source was edited, no commit was made, and no `sorry`/`admit`/`native_decide`/custom axiom appears.

### Section 12.1: ML-KEM full 7-layer NTT/inverse loop equivalence (39 theorems, 13 defs)
Theorems:
`mlkemModSub_zero_right, mlkemModSub_eq_add_neg, mlkemModMul_two, mlkemModSub_zero_eq_neg_mul, mlkemModAdd_sub_cancel_pair, mlkemModMul_sub_pair, mlkemButterflyInv_butterfly, mlkemModNeg_scale, mlkemModSub_scale, mlkemNttLayers_length, mlkemLayerProps_of_mem, mlkemButterflyLayer_length, mlkemButterflyInvLayer_length, mlkemNttLayer_length, mlkemInvNttLayer_length, mlkemNttLayer_getD, mlkemInvNttLayer_getD, c5GetDOfLt, c5ListEqOfGetD, c5GetDMapLt, c5GetDLtBound, c5LayerBlockLt, c5LayerAddLt, c5LayerAddIndex, c5LayerSubIndex, mlkemNttLayer_all_lt_q, mlkemInvNttLayer_nttLayer, mlkemScaleAll_length, mlkemScaleAll_all_lt_q, mlkemModMul_swap_left, mlkemScaleAll_scale, mlkemInvNttLayer_scale, mlkemInvNttGo_append, mlkemScaleAll_one, mlkemInvNttGo_reverse, mlkemScaleAll_one_mul_inv, mlkemNttGo_length_eq, mlkemNtt_length, mlkemInvNtt_ntt`.
Defs: `mlkemButterflyLayer, mlkemButterflyInvLayer, mlkemZetaForward, mlkemZetaInverse, mlkemNttLayers, mlkemNttLayer, mlkemInvNttLayer, mlkemScaleAll, mlkemNttGo, mlkemInvNttGo, mlkemNtt, mlkemInvNttRaw, mlkemInvNtt`.
Key result: general inverse butterfly `mlkemButterflyInv_butterfly`, each of the 7 layers (`L = 128,64,32,16,8,4,2`) is inverted exactly (`mlkemInvNttLayer_nttLayer`), inverse-layer scaling factors `2` accumulate and fold reversal yields `mlkemInvNttGo_reverse`, and the final `* 3303 = 128^{-1}` normalization gives full `mlkemInvNtt (mlkemNtt f) = f` for coefficient lists of length 256 with entries `< q` (`mlkemInvNtt_ntt`) and length/range preservation.

### Section 12.2: ML-DSA full 8-layer NTT/inverse loop equivalence (31 theorems, 14 defs)
Theorems: `mldsaModSub_zero_right, mldsaModSub_eq_add_neg, mldsaModMul_two, mldsaModSub_zero_eq_neg_mul, mldsaModAdd_sub_cancel_pair, mldsaModMul_sub_pair, mldsaButterflyInv_butterfly, mldsaModNeg_scale, mldsaModSub_scale, mldsaNttLayers_length, mldsaLayerProps_of_mem, mldsaButterflyLayer_length, mldsaButterflyInvLayer_length, mldsaNttLayer_length, mldsaInvNttLayer_length, mldsaNttLayer_getD, mldsaInvNttLayer_getD, mldsaNttLayer_all_lt_q, mldsaInvNttLayer_nttLayer, mldsaScaleAll_length, mldsaScaleAll_all_lt_q, mldsaModMul_swap_left, mldsaScaleAll_scale, mldsaInvNttLayer_scale, mldsaInvNttGo_append, mldsaScaleAll_one, mldsaInvNttGo_reverse, mldsaScaleAll_one_mul_inv, mldsaNttGo_length_eq, mldsaNtt_length, mldsaInvNtt_ntt`.
Defs: `mldsaButterflyInv, mldsaButterflyLayer, mldsaButterflyInvLayer, mldsaZetaForward, mldsaZetaInverse, mldsaNttLayers, mldsaNttLayer, mldsaInvNttLayer, mldsaScaleAll, mldsaNttGo, mldsaInvNttGo, mldsaNtt, mldsaInvNttRaw, mldsaInvNtt`.
Key result: full 8-layer (`L = 128,...,1`) ML-DSA NTT/inverse loop equivalence with final `inv256 * 256 = 1 mod q` normalization (`mldsaInvNtt_ntt`), using 256-entry Zeta tables and q = 8380417.

### Section 12.3: ML-DSA negacyclic convolution schoolbook model (24 theorems, 5 defs)
Theorems: `mldsaModSum_lt, mldsaModSum_zero, mldsaModSum_congr, mldsaModSum_single, mldsaGetDReplicateZero, mldsaNegConv_length, mldsaNegConv_all_lt_q, mldsaNegConv_getD, mldsaConvCoeff_zero_left, mldsaConvCoeff_zero_right, mldsaNegConv_zero_left, mldsaNegConv_zero_right, mldsaDeltaList_length, mldsaDeltaList_getD, mldsaDeltaList_all_lt_q, mldsaModMul_one_mod, mldsaConvCoeff_delta_zero_left, mldsaConvCoeff_delta_zero_right, mldsaNegConv_delta_left, mldsaNegConv_delta_right, mldsaShiftWrap_length, mldsaShiftWrap_getD, mldsaConvCoeff_delta_one_left, mldsaNegConv_shiftWrap`.
Defs: `mldsaModSum, mldsaConvCoeff, mldsaNegConv, mldsaDeltaList, mldsaShiftWrap`.
Key result: recursive modular-sum convolution coefficient model, negacyclic convolution length 256/all-below-q/getD formula, zero and delta unit laws, and cyclically shifted negacyclic convolution `mldsaNegConv_shiftWrap` (multiplying by `x` mod `x^256+1`), plus explicit delta-list and shift-wrap models.

### Section 12.4: algebraic signature toolkit and DSA verify (14 theorems, 7 defs)
Theorems: `c5MEq_refl, c5MEq_symm, c5MEq_trans, c5MEq_add, c5MEq_mul, c5MEq_mul_left, c5MEq_mul_right, c5MEq_eq_of_lt, algPow_lt, algPow_add, algPow_mul_exp, algPow_period, c5SchnorrScalarCongruence, dsaVerifyAlgebraic`.
Defs: `c5MEq, algPow, dsaSignR, dsaSignS, dsaVerifyU1, dsaVerifyU2, dsaVerifyV`.
Key result: modular-equality algebra and period of linear `algPow`; DSA scalar congruence `(z*s^{-1} + x*r*s^{-1}) mod q = k mod q` and full `dsaVerifyAlgebraic` derived verification equality under `g^q = 1 mod p`, `k*k^{-1}=1`, `s*s^{-1}=1`.

### Section 12.5: ECDSA group-scalar algebraic verification (2 theorems, 2 defs, 1 structure)
Theorems: `ecdsaSmul_period, ecdsaVerifyPoint_eq_signingPoint`.
Defs: `ecdsaU1, ecdsaU2`; structure: `EcdsaGroupModel`.
Key result: if the group scalar action has `n*B = 0`, `s = k^{-1}(z + r d) mod n`, and inverses exist, then `u1*B + u2*(d*B) = k*B`, i.e. the ECDSA verification point equals the signing nonce point algebraically.

### Section 12.6: full DER integer and sequence parsing roundtrip (20 theorems, 6 defs)
Theorems: `getD_append_left, ecdsaRawBytesBE_length_pos, ecdsaRawBytesBE_head_pos, ecdsaRawBytesBE_lt256, dsaBytesToNatBE_append, ecdsaRawBytesBE_value, ecdsaRawBytesBE_length_le_pow, c5DerIntContent_zero, c5And255Eq, ecdsaRawBytesBE_getD_lt256, c5DerIntContent_value, c5DerIntContent_length_le, c5DerIntContent_bytesOk, c5DerIntContent_ok, c5TakeAppendSelf, c5DropAppendSelf, c5DerIntContent_length_pos, c5DerDecodeInt_enc, c5DerIntEnc_length_le, c5DerDecodeSig_enc`.
Defs: `ecdsaRawBytesBE, c5DerIntContent, c5DerDecodeInt, c5DerIntEnc, c5DerDecodeSig, c5DerSigEnc`.
Key result: minimal big-endian raw-byte Nat model with value roundtrip and length bound; canonical DER INTEGER content (single zero, sign padding `0x00` before high-bit-set byte), content canonicality and bytesOk; `c5DerDecodeInt_enc` inverts integer encoding with arbitrary trailing bytes for canonical content lengths `< 65536`; `c5DerDecodeSig_enc` parses full two-INTEGER SEQUENCE and inverts `c5DerSigEnc` for `r,s < 256^128`.

### Section 12.7: X25519 16-limb carry passes preserve value modulo p (8 theorems, 5 defs)
Theorems: `x25519CarryScan_length, x25519CarryScan_val, x25519CarryPass_length, x25519Pow65536_16, x25519TwoPow256_eq, x25519CarryPass_val_mod, x25519CarryPasses_length, x25519CarryPasses_val_mod`.
Defs: `x25519P, x25519FeVal, x25519CarryScan, x25519CarryPass, x25519CarryPasses`.
Key result: limb-array value `sum a_i * 2^(16 i)`; scanning limbs propagates carries with exact invariant `val(out) + 65536^len * carry = val(limbs) + carry`; one carry pass wraps final carry by `*38` into limb 0 and preserves value mod `p = 2^255-19` (`2^256 = 2p + 38`), repeated for arbitrary pass counts including the source's 4 passes.

### Section 8.2 remaining gaps

> Deepening pass 3 (section 13) adds the ML-KEM KEM loop model and the
> ML-DSA sign/verify loop models; see the section-13 inventory and the
> pass-3 gaps at the end of this ledger for their exact scope.
- ML-KEM/ML-DSA NTT equivalence is proved for functional list schedules over Nat, not yet connected to the source's in-place mutable-array loops; ML-DSA negacyclic convolution is not yet combined with a proved `invNtt(ntt(a)*ntt(b))` theorem.
- DSA/ECDSA algebraic theorems are conditional on abstract modular period/inverse and group-scalar laws; concrete bigint/field/elliptic curve arithmetic and source-level sign/verify loops remain trusted.
- DER parser roundtrip covers canonical values and the modeled guard structure; full malformed-input rejection completeness and values >= 2^1024 are not proved.
- X25519 canonical final subtraction loop, field operation limb implementations, inversion, and full Montgomery ladder recurrence remain uncovered; only carry pass value invariance is proved.

## 8. Cross-cutting uncovered gaps and security assumptions

- Trusted primitives: SHA-2/SHA-3/SHAKE/Keccak, AES, CSPRNG `crand`, bigint arithmetic (`bigint.x`), elliptic curve arithmetic (`elliptic.x`), filesystem/IO runtime, and memory safety are assumptions; no full cryptographic primitive correctness proofs are supplied.
- No side-channel/constant-time proofs, no fault-injection proofs, and no proof that the X compiler/runtime preserves the Lean model semantics.
- No end-to-end functional correctness theorem for ML-DSA, ECDSA, X25519, or DSA sign/verify/keygen; this ledger records pure algorithmic cores, canonical encodings, roundtrips, bounds, and rejection gates only.
- Random/probabilistic behavior (rejection sampling loops, nonce loops, prime generation, hedged signing RNG) is treated abstractly or left uncovered.
- All concrete vectors in Crypto5 are small deterministic `decide` checks of gates/encodings; full KAT/RFC vector coverage remains in the X test suite, not re-proved in Lean.

## 9. Deepening pass 3 inventory (`StdlibCrypto5.lean` section 13)

### Section 13: ML-KEM KEM loop/layout model and ML-DSA sign/verify loops (27 theorems, 12 defs, 1 structure)
Theorems:
`mlkemPkSizeM_512, mlkemPkSizeM_768, mlkemPkSizeM_1024, mlkemSkSizeM_512,
mlkemSkSizeM_768, mlkemSkSizeM_1024, mlkemCtSizeM_512, mlkemCtSizeM_768,
mlkemCtSizeM_1024, mlkemFoSsM_length, mlkemDecaps_encaps,
mlkemDecaps_implicit_reject, mlkemDecapsM_length,
mlkemEncapsM_fst_length, mlkemDecapsBatchM_length,
mlkemDecapsBatchM_all_length, mldsaSignLoopM_sound,
mldsaSignLoopM_none_of_all_none, mldsaSigSplitM_reassemble,
mldsaSigSplitM_fst_length, mldsaSigSplitM_fst_length_of_gate,
mldsaVerifyLoopM_iff, mldsaVerifyLoopM_gate, mldsaVerifyLoopM_layout,
mldsaVerifyLoopM_bad_sig_length, mldsaVerifyLoopM_accept,
mldsaSignLoopM_some_gate`.
Defs: `mlkemPkSizeM, mlkemSkSizeM, mlkemCtSizeM, mlkemFoSsM,
mlkemFoRSeedM, mlkemFoCiphertextM, mlkemEncapsM, mlkemDecapsM,
mlkemDecapsBatchM, mldsaSignLoopM, mldsaSigSplitM, mldsaVerifyLoopM`.
Structure: `MlkemKemPrimitivesM` (abstract `H`, `G`, `enc`, `dec`, `rej`).

Key results:
- ML-KEM layout sizes are kernel-checked: ML-KEM-512 pk/sk/ct =
  800/1632/768, ML-KEM-768 = 1184/2400/1088, ML-KEM-1024 =
  1568/3168/1568 (`mlkemPkSizeM_*`, `mlkemSkSizeM_*`, `mlkemCtSizeM_*`).
- The Fujisaki-Okamoto KEM model derives `(K,r) = G(m || H(pk))`, encrypts
  `ct = enc(pk,m,r)`, and decapsulates by `m' = dec(sk,ct)`, re-encrypting
  `ct'`, returning `K` on a match and implicit rejection `rej(sk,ct)`
  otherwise.
- `mlkemDecaps_encaps` proves decapsulation of an honestly generated
  ciphertext returns the encapsulated shared secret whenever
  `dec(sk, enc(pk,m,r)) = m`; `mlkemDecaps_implicit_reject` proves the
  rejection path on ciphertext mismatch; decapsulation and batch
  decapsulation preserve 32-byte output lengths under `H/G` length and
  rejection-length contracts (`mlkemDecapsM_length`,
  `mlkemDecapsBatchM_all_length`).
- Rejection-sampling signing is modeled by `mldsaSignLoopM`: a successful
  result has a witness counter inside the tried range whose attempt
  produced the signature (`mldsaSignLoopM_sound`), and exhaustion is proved
  when all attempts in the range return `none`
  (`mldsaSignLoopM_none_of_all_none`).
- The ML-DSA signature layout splits as the first `mldsaSigHintOffset p`
  bytes (the `c`-tilde and `z` part) plus the hint tail; the two parts
  reassemble to the signature, and the first part has length
  `mldsaSigHintOffset p` under the verify gate
  (`mldsaSigSplitM_reassemble`, `mldsaSigSplitM_fst_length_of_gate`).
- The verify loop is `gate && verifySig`; it is true exactly when the
  internal gate and the functional signature check succeed
  (`mldsaVerifyLoopM_iff`), implies the gate and the full signature-layout
  length (`mldsaVerifyLoopM_gate`, `mldsaVerifyLoopM_layout`), rejects any
  wrong signature length (`mldsaVerifyLoopM_bad_sig_length`), and accepts
  when gate and check both hold (`mldsaVerifyLoopM_accept`,
  `mldsaSignLoopM_some_gate`).

### Remaining gaps after section 13

- **ML-KEM:** the FO model is abstract in `H/G/enc/dec/rej`; it is not yet
  connected to the concrete ML-KEM key generation, polynomial
  encoding/NTT/decompression functions already modeled in sections 10-12,
  and correctness assumes `dec sk (enc pk m r) = m` and a 32-byte `G`
  output. Implicit-rejection/IND-CCA security is not proved; the batch loop
  is only a length/structural model.
- **ML-DSA:** the sign loop treats the per-counter signing attempt as an
  abstract `Option` oracle; it does not formalize the concrete
  `ExpandS`/`ExpandMask`, rejection bounds, hint computation, or the
  source's sign loop. The verify loop is a gate-plus-functional-check
  wrapper; soundness is relative to the uninterpreted `verifySig`, and no
  unforgeability result is claimed.
- **KEM/DSA KATs:** the size theorems are kernel-checked arithmetic, but no
  full FIPS 203/204 known-answer test is proved inside Lean; the X test
  suite remains the executable KAT layer.
- All earlier section 8 gaps remain unless explicitly superseded above; in
  particular, side-channel/constant-time behavior and compiler/runtime
  refinement are out of scope.
