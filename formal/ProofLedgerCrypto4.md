# Proof Ledger: StdlibCrypto4 (ML-KEM / mlkemtest)

**Lean file:** `formal/XDesign/StdlibCrypto4.lean`
**Namespace:** `XDesign.Stdlib.Crypto4`
**Toolchain:** Lean 4.37.1, core library only (`import Init`, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCrypto4.lean
```
**Observed result:** exit 0, no errors. Only non-fatal warnings (deprecated `if_pos`/`if_neg`/`if_true`/`if_false` aliases and a few linter warnings; no `sorry`/`admit` warnings).

**Size / counts:** 2752 lines, 286 `theorem` declarations, 94 `def` declarations, 1 `structure` (`BOp`). All 286 theorems are named and machine-checked; no `sorry`, `admit`, `native_decide`, `partial`, `unsafe`, custom `axiom`, or Mathlib import occurs.

## Module scope

This file models the pure algorithm logic of:

- `stdlib/ext/crypto/mlkem.x` (806 lines): constants, bit reversal and zeta/gamma tables, modular arithmetic, polynomial helpers, NTT/inverse-NTT scheduling and multiplication, compress/decompress, 12-bit coefficient encode/decode, generic `comp_encode`/`comp_decode` bit packing, CBD and NTT sampling helpers, message conversion, public-key/ciphertext parsing/validation, seed/transcript splitting, encapsulation/decapsulation state machines, and ML-KEM-768/1024 wrapper length gates.
- `stdlib/ext/crypto/mlkemtest.x` (31 lines): deterministic `mlkemtest_encapsulate768` / `mlkemtest_encapsulate1024` 32-byte randomness length check and forwarding to `mlkem.encaps_state(..., 3/4, random)`, including the two error-message byte strings.

`formal/XDesign.lean`, the compiler/runtime, and all other files were not edited. No source bug was found in `mlkem.x` or `mlkemtest.x`, so no source or test file was changed. Existing targeted tests (`test/stdlib/mlkem_test.x`, `test/stdlib/go_sys6_agent1_test.x`, and related crypto suites) pass.

## Model correspondence and key laws

The model uses `List Nat` for byte arrays/polynomials, `Option`/`Bool` for source `Result`/length gates, and abstracts only opaque runtime primitives (SHAKE/SHA-3/XOF/PRF/KDF/hash random-oracle calls) as parameters. Source constants and table entries are represented literally; table membership, lengths, bounds and formulas are proved by kernel reduction (`decide`) or arithmetic lemmas.


### ## 0. Shared list, index and byte helpers

Defined: `Bytes`, `BytesOk`, `getD`, `setAt`.

Key laws: byte-validity closure for lists (`BytesOk` nil/cons/append/take/drop/range); `getD` reduction, out-of-bounds `none`, membership and all-elements bounds; `setAt` length/self/neighbor preservation and bound lemma; all-true membership conversions used throughout the file.

**Theorems (20):**

```text
BytesOk_nil, BytesOk_cons, BytesOk_append, BytesOk_take, BytesOk_drop, BytesOk_range, getD_nil
getD_zero, getD_succ, getD_oob, getD_head, getD_nthLe, getD_in_list, getD_lt_of_all, setAt_length
setAt_getD_self, setAt_getD_ne, setAt_bound, mem_of_all_true, all_true_of_forall
```

### ## 1. ML-KEM constants

Defined: `MLKEM_Q`, `MLKEM_N`, shared key/seed sizes, encap/decap/ciphertext sizes 768/1024, `ekSizeK`, `duFor`, `dvFor`, `decapsCtSize`, `kpkeCtSize`, `kpkeDecryptDU`, `kpkeDecryptDV`, `kpkeDecryptCtSize`.

Key laws: all constants equal their FIPS 203 values; positivity of `Q=3329` and `N=256`; ML-KEM-768 has `k=3`, `du=10`, `dv=4`, `ek=1184`, `ct=1088`; ML-KEM-1024 has `k=4`, `du=11`, `dv=5`, `ek=1568`, `ct=1568`; `ekSizeK` formula (`384*k+32`); K-PKE ciphertext sizes agree with decapsulation ciphertext sizes and with `mlkem_kpke_decrypt`'s bounds.

**Theorems (28):**

```text
MLKEM_Q_eq, MLKEM_N_eq, MLKEM_Q_pos, MLKEM_N_pos, shared_key_size_eq, seed_size_eq
ciphertextSize768_eq, encapsulationKeySize768_eq, ciphertextSize1024_eq
encapsulationKeySize1024_eq, ekSizeK_3, ekSizeK_4, ekSizeK_eq, duFor_3, dvFor_3, duFor_4, dvFor_4
decapsCtSize_3, decapsCtSize_4, kpkeCtSize_3, kpkeCtSize_4, decapsCtSize_eq_kpke_3
decapsCtSize_eq_kpke_4, kpkeDecryptDU_eq_duFor, kpkeDecryptDV_eq_dvFor, kpkeDecryptCtSize_3
kpkeDecryptCtSize_4, kpkeDecryptCtSize_eq_kpke
```

### ## 2. Bit reversal and the zeta/gamma tables

Defined: `bitRev7`, `modPow`, `zetas`, `gammas` (exact 128-entry tables from primitive root 17 / `bitRev7`).

Key laws: `bitRev7` values at 0, 1, 64, 127 and the full 0..127 table are correct; it is injective, involutive and bounded `<128`; exponentiation spec for `modPow`; both `zetas` and `gammas` have length 128 and entries in `1..Q-1`; exact formulas `17^(bitRev7 i) mod Q` and `17^(2*bitRev7 i+1) mod Q`; `gammas[i]` equals `zetas[64+i/2]` or `Q - ...` depending on parity; primitive-root identities (`256`-th root, `128` inverse scalar) used by NTT bounds.

**Theorems (28):**

```text
bitRev7_zero, bitRev7_one, bitRev7_64, bitRev7_127, bitRev7_table_ok, bitRev7_lt
bitRev7_involutive, bitRev7_inj, modPow_spec, zetas_length, gammas_length, zetas_all_lt
gammas_all_lt, zetas_mem_lt, gammas_mem_lt, zetas_nonzero_all, zetas_mem_pos, zetas_formula
gammas_formula, gammas_eq_zeta_sign, zetas_kth_lt, zetas_kth_pos, gammas_kth_lt, root_order_256
root_order_128, inv_128_scalar, inv_128_scalar_alt, root_nonzero
```

### ## 3. Modular arithmetic and polynomial operations

Defined: `modAdd`, `modSub`, `modMul`, `zeroPoly`, `copyPoly`, `polyZip`, `polyAdd`, `polySub`.

Key laws: `modAdd`, `modSub`, `modMul` are bounded below `Q` and equal the corresponding `Nat` modular arithmetic; ring identities (commutativity, associativity, zero/one, subtraction cancel/adjust, multiplication distributivity); `zeroPoly` shape/bounds; `polyZip`, `polyAdd`, `polySub` preserve lengths under equal inputs, stay bounded below `Q`, commute where appropriate; zero polynomial identities and cancellation laws.

**Theorems (42):**

```text
modAdd_lt, modSub_lt, modMul_lt, modAdd_eq_mod, modSub_eq_mod, modMul_eq_mod, modAdd_comm
modAdd_zero_left, modAdd_zero_right, modSub_self, modSub_zero, modAdd_sub_add, modSub_add_sub
modAdd_assoc, modMul_comm, modMul_zero_left, modMul_zero_right, modMul_one_left, modMul_one_right
modMul_assoc, modMul_add_distrib, zeroPoly_length, zeroPoly_map_eq, zeroPoly_bound, zeroPoly_zero
polyZip_length_eq, polyZip_bound, polyZip_comm, polyAdd_length, polySub_length, polyAdd_bound
polySub_bound, polyAdd_comm, polyZip_replicate_zero_left, polyZip_replicate_zero_right
polyZip_replicate_sub_right, polyAdd_zero_left, polyAdd_zero_right, polySub_zero_right
polyAdd_polySub_cancel, polySub_polyAdd_cancel, polyAdd_assoc
```

### ## 4. NTT, inverse NTT and NTT multiplication

Defined: `BOp`, `zetaAt`, `butterfly`, `invButterfly`, `nttStages`, `inttStages`, `nttStageOps`, `inttStageOps`, `nttOps`, `inttOps`, `runNtt`, `runInttRaw`, `ntt`, `inttRaw`, `intt`, `nttMulPair0`, `nttMulPair1`, `nttMul`.

Key laws: `zetaAt` extracts valid zetas; butterfly and inverse butterfly preserve length and widen/restore coefficient bounds; both NTT and inverse-NTT operation schedules have length 896 with all indices in range and zeta operands below `Q`; `runNtt`/`runInttRaw` preserve length and bounds, map all-zero polynomials to all-zero; `ntt`, `intt` preserve length/bounds and annihilate zero; `nttMul` has length 256, bounded coefficients, is commutative, and obeys zero/auxiliary pair bounds; `nttMulPair0/1` bounds. This is a structural/safety theorem set for the scheduled butterflies, not an algebraic inverse theorem.

**Theorems (46):**

```text
zetaAt_eq, zetaAt_lt, butterfly_length, invButterfly_length, getD_zero_of_all_zero, setAt_zero
butterfly_bound, invButterfly_bound, butterfly_zero, invButterfly_zero, nttOps_length
inttOps_length, nttOps_zeta_ok, inttOps_zeta_ok, nttOps_index_ok, inttOps_index_ok, nttOps_zeta_lt
inttOps_zeta_lt, nttOps_index_bound, inttOps_index_bound, runNtt_length, runInttRaw_length
runNtt_bound, runInttRaw_bound, runNtt_zero, runInttRaw_zero, ntt_length, inttRaw_length
intt_length, ntt_bound, inttRaw_bound, intt_bound, eq_replicate_zero_of_all_zero
eq_zeroPoly_of_all_zero, ntt_zeroPoly, inttRaw_zeroPoly, intt_zeroPoly, intt_ntt_zeroPoly
nttMulPair0_lt, nttMulPair1_lt, flatMap_pair_length, nttMul_length, nttMul_bound, nttMul_comm
nttMul_zero_aux, gammas_pair_lt
```

### ## 5. Compress / decompress

Defined: `compress`, `decompress`.

Key laws: exact source formulas for `compress(x,d)` and `decompress(y,d)`; compress result `< 2^d`; decompress result `< Q` whenever `2^d < Q` and reduces to exact quotient/remainder rounding; roundtrip `compress(decompress(y,d),d)=y` for all `1≤d`, `y<2^d`, `2^d≤Q`; canonical in-range roundtrip and idempotence `compress(compress(x,d),d)=compress(x,d)`; decompress-after-compress `< Q`; concrete corollaries for d=1,4,5,10,11 used by ML-KEM-768/1024.

**Theorems (22):**

```text
one_shiftLeft_eq, compress_eq_mod, compress_lt, andOne_lt_two, div_pow2_bit
decompress_eq_quot_rem, decompress_lt_q, decompress_lt_q_1, decompress_lt_q_4, decompress_lt_q_5
decompress_lt_q_10, decompress_lt_q_11, compress_decompress_id, compress_decompress_id_1
compress_decompress_id_4, compress_decompress_id_5, compress_decompress_id_10
compress_decompress_id_11, compress_compress_id, decompress_compress_lt, compress_compress_id_10
compress_compress_id_11
```

### ## 6. Coefficient encode/decode (`ByteEncode_12` / `mlkem_comp_encode` in mlkem.x)

Defined: `encode12X`, `encode12Pair`, `polyEncode12`, `decode12PairBytes`, `polyDecode12Aux`, `polyDecode12`, helpers `and255_eq_mod`, `decode24_eq`.

Key laws: 12-bit coefficient pair packing and unpacking (`encode12X`, `encode12Pair`, `polyEncode12`, `decode12PairBytes`, `polyDecode12`) match `ByteEncode_12`/`ByteDecode_12`; encoded pair bytes satisfy the 12-bit packing identities, low/high 12-bit extraction, full successful roundtrip `polyDecode12_encode12` (with canonical range `<Q`), rejection examples when either packed 12-bit value is `≥Q`, output length 256 and bounds, short-input rejection and length accounting for 384-byte encoding.

**Theorems (29):**

```text
and255_eq_mod, and255_lt, and255_idem, decode24_eq, getD_append_left, getD_append_right
encode12Pair_length, encode12Pair_lt, polyEncode12_length, polyEncode12_bytes_ok, encode12X_eq
encode12X_lt_24, encode12X_low12, encode12X_high12, getD_encode12Pair_0, getD_encode12Pair_1
getD_encode12Pair_2, decode12PairBytes_encode12Pair, decode12PairBytes_reject_low
decode12PairBytes_reject_high, decode12PairBytes_some_lt, getD_encode12Pair_append
polyDecode12Aux_encodeFrom, polyDecode12_encode12, polyDecode12Aux_some_length
polyDecode12_some_length, polyDecode12Aux_some_lt, polyDecode12_some_lt, polyDecode12_some_imp_len
```

### ## 7. Generic bit-level coefficient packing (`mlkem_comp_encode` / `mlkem_comp_decode`)

Defined: `coeffBits`, `packedByteFromBits`, `bitsToBytes`, `polyBits`, `compEncode`, `packedBitAt`, `assembleBits`, `decodeCoeff`, `compDecode`.

Key laws: `coeffBits` produces `d` bits per coefficient and each bit is `0/1`; flattening length formula; `bitsToBytes` byte validity and length; `compEncode` output length and byte validity; `packedBitAt`/`assembleBits`/`decodeCoeff` bounds; `compDecode` rejects short inputs, returns length 256 on success, keeps decoded coefficients below `2^d`, and preserves input length information; `compress_zero_one` for d=1 edge. The imperative source accumulator loop is represented by its exact bitstream semantics (not line-by-line state machine).

**Theorems (17):**

```text
coeffBits_length, coeffBits_lt, flatMap_len_const, packedByteFromBits_lt, bitsToBytes_length
bitsToBytes_bytes_ok, polyBits_length, compEncode_length, compEncode_bytes_ok, packedBitAt_lt
assembleBits_lt, decodeCoeff_lt, compDecode_none_of_short, compDecode_some_length
compDecode_some_lt, compDecode_some_imp_len, compress_zero_one
```

### ## 8. Sampling, parsing and validation helpers

Defined: `slice`, `messageToPoly`, `polyToMessage`, `cbdPair`, `sampleCBDPoly`, `prfInput`, `xofInput`, `sampleNTTPair`, `sampleNTTFrom`.

Key laws: `messageToPoly` length 256 and coefficients `0/1`; `polyToMessage` produces 32 valid bytes and length 32; CBD pair values and `sampleCBDPoly` length 256/bounds `<Q`; PRF input length and last byte/nonce placement; XOF input length and `ii`/`jj` byte placement; NTT pair bounds and examples; `sampleNTTFrom_props` establishes that whenever the rejection sampler returns 256 coefficients, every coefficient is `<Q` (strong induction over the stream), with short-stream failure examples.

**Theorems (23):**

```text
slice_length, messageToPoly_length, messageToPoly_bound, polyToMessage_bytes_ok
polyToMessage_length, cbdPair_fst_lt, cbdPair_snd_lt, cbdPair_examples, prfInput_length
xofInput_length, prfInput_last, xofInput_ii, xofInput_jj, sampleCBDPoly_length
sampleCBDPoly_bound, and15_lt, sampleNTTPair_bounds, sampleNTTPair_examples, sampleNTTFrom_props
sampleNTTFrom_some_length, sampleNTTFrom_some_bound, sampleNTTFrom_none_short
sampleNTTFrom_none_short2
```

### ## 9. Key/ciphertext parsing, validation and `mlkemtest`

Defined: `parsePublicPolysAux`, `rhoSlice`, `parsePublic`, `ekLengthOk`, `seedLengthOk`, `seedD`, `seedZ`, `gInput`, `gSplit`, `ctLengthOk`, `encapsStateModel`, `decapsSelect`, `decapsModel`, `mlkemtestEncapsulateModel`, `mlkemtestEncapsulate768`, `mlkemtestEncapsulate1024`, `mlkemtestMsg768`, `mlkemtestMsg1024`.

Key laws: `parsePublicPolysAux`/`parsePublic` reject wrong `ek` length (`32+384*k`) and, on success, produce exactly `k` polynomials of 256 coefficients each decoded by `polyDecode12` (hence canonical `<Q`); `ekLengthOk` iff length matches 768/1024 formula; `seedLengthOk` iff 64 bytes; seed split lengths (`seedD`/`seedZ` 32 each); `gInput`/`gSplit` transcript split lengths 32/64; `kpke_ciphertext_size_compose`; `ctLengthOk` iff 1088/1568; decapsulation length gates 3/4; `encapsStateModel_spec` gives shared-key/ciphertext shapes; `decapsSelect` equal/reject/length laws (implicit rejection selects `kBar` on mismatch); `decapsModel` length gate, matching-ciphertext acceptance, mismatch rejection, output length; `mlkemtestEncapsulateModel` wraps `encaps_state` with exactly-32-byte randomness gate, wrappers 768/1024 specs, and the fixed error-message byte lengths (50/51).

**Theorems (31):**

```text
parsePublicPolysAux_spec, parsePublic_reject_length, parsePublic_some_spec, ekLengthOk_3
ekLengthOk_4, seedLengthOk_iff, seed_split_lengths, gInput_length, gSplit_lengths
g_encap_input_length, kpke_ciphertext_size_compose, ctLengthOk_3, ctLengthOk_4
decaps_length_gate_3, decaps_length_gate_4, encapsStateModel_spec, decapsSelect_equal
decapsSelect_reject, decapsSelect_length, mlkemtestEncapsulateModel_none_iff
mlkemtestEncapsulateModel_spec, mlkemtest768_none_iff, mlkemtest1024_none_iff, mlkemtest768_spec
mlkemtest1024_spec, decapsModel_none_iff, decapsModel_accepts_matching
decapsModel_rejects_mismatch, decapsModel_some_length, mlkemtestMsg768_len, mlkemtestMsg1024_len
```

## Coverage summary and theorem count

Total: **286 theorems**, grouped by section: 20 + 28 + 28 + 42 + 46 + 22 + 29 + 17 + 23 + 31 = 286. Every theorem name is listed above. Representative high-value results:

- Full concrete table validation: `zetas_length`, `gammas_length`, `zetas_formula`, `gammas_formula`, `gammas_eq_zeta_sign`, `zetas_all_lt`, `gammas_all_lt`, `zetas_nonzero_all`, `root_order_256`, `root_order_128`, `inv_128_scalar`.
- Compression/decompression exactness: `compress_eq_mod`, `compress_lt`, `decompress_eq_quot_rem`, `decompress_lt_q`, `compress_decompress_id`, `compress_compress_id`, `decompress_compress_lt` (plus d=1/4/5/10/11 corollaries).
- 12-bit codec full roundtrip and rejection: `decode12PairBytes_encode12Pair`, `decode12PairBytes_reject_low`, `decode12PairBytes_reject_high`, `polyDecode12_encode12`, `polyDecode12_some_length`, `polyDecode12_some_lt`, `polyDecode12_some_imp_len`.
- Sampling safety: `sampleNTTFrom_props`, `sampleNTTFrom_some_length`, `sampleNTTFrom_some_bound`, `sampleNTTFrom_none_short`, `sampleCBD_poly` bounds.
- Parsing/validation: `parsePublic_reject_length`, `parsePublic_some_spec`, `ekLengthOk_3/4`, `ctLengthOk_3/4`, `seedLengthOk_iff`, `seed_split_lengths`, `gSplit_lengths`, `decaps_length_gate_3/4`, `encapsStateModel_spec`, `decapsSelect_equal`, `decapsSelect_reject`, `decapsSelect_length`, `decapsModel_none_iff`, `decapsModel_accepts_matching`, `decapsModel_rejects_mismatch`, `mlkemtestEncapsulateModel_none_iff`, `mlkemtestEncapsulateModel_spec`, `mlkemtest768_spec`, `mlkemtest1024_spec`.

## Uncovered functions and honest gaps

- **Full NTT algebra:** The model proves schedule shape/length (896 operations), index bounds, zeta safety, coefficient bounds, zero preservation, `nttMul` length/commutativity/zero, and structural butterfly laws. It does **not** prove the mathematical ring identity `intt(ntt(p)) = p mod (X^256+1, Q)` or full pointwise-multiplication convolution correctness; those require polynomial-ring algebra not attempted here.
- **Key generation and private expansion execution:** `mlkem_expand_private` is modeled only for its input-length gate (`seedLengthOk`) and seed split (`seedD`/`seedZ`); `mlkem_generate_key*`, key-object wrappers, and the actual SHAKE-derived matrix/vector computation are not modeled operationally. `gInput`/`gSplit` model transcript lengths/split, not SHAKE outputs.
- **K-PKE encrypt/decrypt and full FIPS encap/decap correctness:** `mlkem_kpke_encrypt`, `mlkem_kpke_decrypt`, `mlkem_encaps_state`, and `mlkem_decaps_state` are modeled at their pure shape/gate/selection level (`encapsStateModel`, `decapsSelect`, `decapsModel`), not as end-to-end cryptographic algorithms with hash/PRF/XOF expansion and NTT arithmetic. No semantic security or IND-CCA proof is attempted.
- **Generic `mlkem_comp_encode` / `mlkem_comp_decode`:** proven length, byte-validity, short-input rejection, decoded bound `< 2^d`, output length and `compress_zero_one`; no universal full roundtrip theorem for arbitrary `d`/polynomial was proved (unlike the 12-bit codec). The source imperative accumulator loop is represented by exact bitstream semantics, not a line-by-line loop-state invariant.
- **Sampling:** `sample_ntt`'s rejection loop is modeled by `sampleNTTFrom` with early stop; the proof shows that any successful 256-coefficient output has all entries `<Q`, with short-stream failure examples. It does not prove that the fixed 1024-byte SHAKE128 stream used by source always produces 256 accepted coefficients (probabilistic), nor does it model the actual SHAKE sponge.
- **Message/key serialization wrappers:** `messageToPoly`/`polyToMessage` shapes and bounds are modeled; full FIPS byte-layout equality for every field of `MlkemPubState`/`MlkemPrivState` struct representations is not modeled.
- **Constant-time and runtime behavior:** `decapsSelect`/`decapsModel` capture pure selection semantics; timing/constant-time leakage, runtime allocation, error text rendering beyond lengths, and test printing are not modeled. `mlkemtest` error messages are modeled only by byte length, not full string equality in the X runtime.
- **Wrapper structs and constants beyond `mlkem.x`:** Go/X wrapper objects (`MlkemEncapsulationKey*, MlkemDecapsulationKey*`) are represented only where their pure size/length semantics are needed; struct layout/ABI and FFI are outside scope.

## Source findings

- `stdlib/ext/crypto/mlkem.x`: reviewed all 806 lines against FIPS 203 constants/formulas and existing reference-vector tests. No concrete bug found. The zeta/gamma tables, NTT operation schedules, compress/decompress formulas, 12-bit codec, sampling bounds, `parse_public` canonical rejection, length gates and implicit-rejection selection all match the intended source behavior under the model. Potential limitations are documented above rather than silently repaired.
- `stdlib/ext/crypto/mlkemtest.x`: reviewed all 31 lines. Length-32 gate and forwarding to `encaps_state` for `k=3`/`k=4` modeled, including both exact error-message byte lengths (50 and 51). No bug found.
- Existing tests: `test/stdlib/mlkem_test.x`, `test/stdlib/go_sys6_agent1_test.x`, and related mlkem/zalg tests were run with the built compiler and exited 0. No source fix or regression test addition was needed.
- Forbidden-construct scan: no `sorry`, `admit`, `native_decide`, `partial`, `unsafe`, custom `axiom`, or Mathlib import in this Lean file.
