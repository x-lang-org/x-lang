# X Stdlib Crypto (second group) - Lean 4 Proof Ledger

This ledger records the Lean 4 models and machine-checked proofs for the pure
algorithmic core of the second group of X crypto modules in
`formal/XDesign/StdlibCrypto2.lean` (namespace `XDesign.Stdlib.Crypto2`).
It is a companion to `formal/ProofLedgerCrypto.md`; that ledger covers
CRC/FNV/Adler/SHA-256/SHA-512/RC4/ChaCha20/ASN.1 DER, and this file does not
repeat those models. The initial pass added `formal/XDesign/StdlibCrypto2.lean`
and `formal/ProofLedgerCrypto2.md`; the follow-up pass fixed eight source
issues in `stdlib/ext/crypto` (aes.x, ed25519.x, rsa.x, hpke.x, sha3.x) and
added regression tests in `test/stdlib/crypto_fix_regression_test.x`.
`formal/XDesign.lean` and the compiler/runtime were not edited.

## Build and verification status

- Toolchain: Lean 4.37.1, core library only (`import Init`, no Mathlib).
- File: `formal/XDesign/StdlibCrypto2.lean`, 11860 lines, 1269 named theorems,
  436 definitions, 11 structures. (Initial pass: 8409 lines, 974 theorems,
  369 definitions, 8 structures; first deepening pass added 85 theorems and
  19 definitions; deepening pass 2, sections 22-24, added 35 theorems,
  8 definitions and 1 structure, `Ed25519GroupModel`; deepening pass 3,
  sections 25-36, added 175 theorems, 40 definitions and 2 structures,
  `X25519LadderStateM` and `ScalarGroupModel`.)
- Required check command:

```
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibCrypto2.lean
```

- Observed result after deepening pass 3: exit code 0, 0 errors, 375 warning
  lines (mostly deprecated `if_pos`/`if_neg` aliases, unused simp arguments,
  and large exponent-literal warnings); no warning is an error.
- Forbidden-construct scan over `XDesign/StdlibCrypto2.lean`: no `sorry`, no
  `admit`, no `native_decide`, no `decide?`, no `axiom` declaration, no
  `partial`, no `unsafe`. No Mathlib import and no custom axioms are declared.
  Concrete evaluations use kernel `decide`/`rfl` or executable definitions;
  no trusted native oracle is used. The initial pass's axiom audit printed
  `#print axioms` for all 974 initial theorems (temporary checker removed):
  every initial theorem depends only on Lean core axioms `propext`,
  `Classical.choice`, `Quot.sound` (or a subset) or on no axioms; no `sorryAx`
  or custom axiom appears. The 85 deepening-pass theorems use only the same
  core proof constructs and the current forbidden-construct scan is clean;
  `#print axioms` was not rerun over all 1094 theorems.
- Regression tests: `test/stdlib/crypto_fix_regression_test.x` was added and
  passed; targeted existing crypto tests also passed (see report at the end).
  No `lake build` was run and `formal/XDesign.lean` / runtime were not touched.

## How source correspondence is organized

Each model mirrors the source control flow, constants, and return/rejection
gates listed below. The section numbering follows the comments in the Lean
file. Each section inventories every theorem name by module.

### 1. Core byte helpers, constant-time helpers, subtle, FIPS 140 (`crypto.x`, `subtle.x`, `fips140.x`)

Source lines:
- `stdlib/ext/crypto/crypto.x:924-976`: `crypto_constant_time_byte_equal`,
  `crypto_constant_time_integer_equal`, `crypto_constant_time_less_or_equal`,
  `crypto_constant_time_select`, `crypto_constant_time_copy`,
  `crypto_xor_bytes`.
- `stdlib/ext/crypto/subtle.x:8-10`: `subtle_with_data_independent_timing`.
- `stdlib/ext/crypto/fips140.x:9-24`: `fips140_enabled`, `fips140_enforced`,
  `fips140_version`, `fips140_without_enforcement`.

Lean model: `BytesOk`, byte/list helpers, `word64`, `ctByteEqual`,
`ctIntegerEqual`, `ctLessOrEqual`, `ctMask`, `ctSelect`, `ctCopyBytes`,
`ctXorBytes`, `subtleWithDataIndependentTiming`, `fips140Enabled`,
`fips140Enforced`, `fips140Version`, `fips140WithoutEnforcement`.

Key laws:
- Byte-string validity closure (nil/cons/append/map/replicate/range) and
  getD/range helper lemmas used by every later module.
- Constant-time byte and 64-bit integer equality return 0/1, are symmetric,
  are 1 exactly on equal inputs, and selectors/masks obey `ctMask`/`ctSelect`
  boolean arithmetic. `ctLessOrEqual` is specified for nonnegative values
  below `2^63` and for sign-bit cases; `ctCopyBytes` rejects length mismatch
  and copies only when selector is odd; `ctXorBytes` XORs byte lists,
  rejects length mismatch, and is involutive.
- Subtle callback executes immediately; FIPS flags currently model the source
  build defaults `false/false/"latest"` and enforcement implies enabled; the
  callback wrapper simply applies the callback.

Gaps: constant-time properties are algebraic model properties, not a
hardware timing/leakage proof; `ctLessOrEqual` does not model every signed
64-bit X edge beyond the stated sign/nonnegative cases; FIPS self-test
vectors and runtime status transitions are not modeled because the source
only exposes those constants/callbacks.

**Theorems (69):**

```text
xor_zero_iff_eq, xor_cancel_right, and255_eq_mod, xor_mod256, xor_zero_mod256_iff
mask_xor_byte_cancel, BytesOk_nil, BytesOk_cons, BytesOk_append, BytesOk_map, BytesOk_replicate
BytesOk_range, zipWith_fst_of_length, zipWith_snd_of_length, two_pow64_sub_one_div_two_pow63
div_two_pow63_of_lt, div_two_pow63_eq_one, mod_two_pow64_add, two_pow64_sub_lt
two_pow63_le_two_pow64_sub, mod_two_pow64_sub_neg, ct_shift63, ctByteEqual_spec
ctByteEqual_eq_one_iff, ctByteEqual_self, ctByteEqual_symm, ctByteEqual_lt_two, testBit63_iff_ge
mod_two_pow63_eq_testBit, bit63_val, or_bit63_val, ctIntegerEqual_spec, ctIntegerEqual_eq_one_iff
ctIntegerEqual_self, ctIntegerEqual_symm, ctIntegerEqual_lt_two, ctLessOrEqual_negative_left
ctLessOrEqual_positive_negative, le_nonneg_mod63, ctLessOrEqual_spec, ctLessOrEqual_self
ctMask_one, ctMask_zero, ctMask_even, ctMask_odd, and_all_eq_mod, ctSelect_eq_one
ctSelect_eq_zero, ctSelect_spec, ctCopyBytes_mismatch, ctCopyBytes_length, zipWith_mask_zero_eq
zipWith_mask_all_eq, ctCopyBytes_even, ctCopyBytes_odd, ctXorBytes_length, ctXorBytes_mismatch
zipWith_xor_self_cancel, ctXorBytes_involutive, subtle_callback_apply, fips140_enabled_false
fips140_enforced_false, fips140_version_latest, fips140_enforced_implies_enabled
fips140_without_enforcement_apply, and255_lt, xor_lt_256, getD_lt_of_BytesOk, getD_map_range
```

### 2. AES base: GF(256), S-box, key schedule, rounds (`aes.x:47-346`)

Source lines:
- `stdlib/ext/crypto/aes.x:47-125`: `aes_gf_mul`, `aes_gf_inverse`, `aes_xtime`,
  `aes_rotl8`, `aes_rcon`, `aes_build_sbox`, `aes_build_inv_sbox`.
- `stdlib/ext/crypto/aes.x:131-176`: `aes_new_cipher` key expansion.
- `stdlib/ext/crypto/aes.x:177-284`: `aes_add_round_key`, `aes_sub_bytes`,
  `aes_shift_rows`, `aes_inv_shift_rows`, `aes_mix_columns`,
  `aes_inv_mix_columns`.
- `stdlib/ext/crypto/aes.x:285-346`: `aes_encrypt_block`,
  `aes_decrypt_block`.

Lean model: `aesXtime`, `aesRotl8`, `aesGfMulGo/aesGfMul`,
`aesGfInvGo/aesGfInv`, S-box builders and exact tables, `aesRcon`,
`aesRoundsForKeyLen`, `aesKeyExpandNext/Go`, `aesExpandKey`,
`aesAddRoundKey`, `aesSubBytesWith`, `aesPermute16`, shift/inverse-shift,
mix/inverse-mix columns, `aesEncRound`, `aesEncryptRounds`, `aesDecStep`,
`aesDecryptRounds`, `aesEncryptBlockM`, `aesDecryptBlockM`.

Key laws:
- GF multiplication stays below 256; zero/one/two identities and the
  FIPS-197 `0x57 * 0x83 = 0xc1` vector; inverse entries `0 -> 0`, `1 -> 1`,
  `0x53 -> 0xca`; S-box and inverse S-box length 256, byte-valued, and
  concrete entries `0x63`, `0x7c`, `0xed` with inverse entries.
- Key expansion accepts exactly 16/24/32-byte keys, rejects other lengths,
  preserves byte validity, and keeps the original key bytes as prefix.
- AddRoundKey is byte-valued and involutive; SubBytes, ShiftRows,
  InvShiftRows, MixColumns, InvMixColumns length/byte laws; shift rows and
  inverse shift rows are mutual inverses in both directions on 16-byte states;
  concrete MixColumn/inverse vectors (`0x8e,0x4d,0xa1,0xbc`).
- Round/block correctness: `aesEncRound_eq`, `aesDecStep_eq`,
  `aesDecStep_P_encRound`; AES decrypt-after-encrypt roundtrip
  `aesDecryptBlock_encryptBlock` under explicit inverse-S-box and
  inverse-MixColumns hypotheses (and state length/byte hypotheses).

Gaps: the full block roundtrip is conditional on the S-box inverse and
MixColumns inverse hypotheses; it is not instantiated with a proof that the
computed `aesBuildSbox`/`aesBuildInvSbox` satisfy those hypotheses at the
block level (individual entries/vectors are proved, not the universal table
inverse). CBC/GCM/CTR/CFB wrappers in `aes.x` are covered in the AES extra
section below.

**Theorems (99):**

```text
aesXtime_lt, aesXtime_zero, aesRotl8_lt, aesGfMulGo_succ, aesGfMulGo_lt, aesGfMul_lt
aesGfMulGo_zero_y, aesGfMulGo_zero_x, aesGfMul_zero_right, aesGfMul_zero_left, aesGfMul_one_right
aesGfMul_two, aesGfMul_vector_57_83, aesGfInv_zero, aesGfInv_one, aesGfInv_53
aesBuildSboxAux_length, aesBuildSbox_length, aesBuildSboxAux_bytes, aesBuildSbox_bytes
aesBuildSbox_entry_00, aesBuildSbox_entry_01, aesBuildSbox_entry_53, aesBuildInvSboxAux_length
aesBuildInvSbox_length, aesBuildInvSbox_entry_63, aesBuildInvSbox_entry_7c
aesBuildInvSbox_entry_ed, aesRcon_length, aesRcon_bytes, aesRoundsForKeyLen_16
aesRoundsForKeyLen_24, aesRoundsForKeyLen_32, aesRoundsForKeyLen_bad, aesKeyExpandNext_length
aesKeyExpandGo_length, aesKeyExpandNext_prefix, aesKeyExpandGo_prefix, aesKeyExpandNext_bytes
aesKeyExpandGo_bytes, aesExpandKey_bad_length, aesExpandKey_16, aesExpandKey_24, aesExpandKey_32
map_and255_eq_self, aesExpandKey_prefix, aesExpandKey_bytes, and255_of_lt, getD_of_lt_length
list_eq_of_len16_getD, aesAddRoundKey_length, aesAddRoundKey_getD, aesAddRoundKey_involutive
aesAddRoundKey_bytes, aesSubBytesWith_length, aesSubBytesWith_bytes, aesSubBytes_inv
aesShiftRowsTable_lt, aesInvShiftRowsTable_lt, aesPermute16_length, aesPermute16_getD
aesPermute16_bytes, aesPermute16_comp, map_range_getD_eq_self, aesInvShiftRows_shiftRows
aesShiftRows_invShiftRows, aesInvShiftRows_shiftRows_len16, aesShiftRows_invShiftRows_len16
aesShiftRows_length, aesInvShiftRows_length, aesShiftRows_bytes, aesInvShiftRows_bytes
aesMixColumn_length, aesInvMixColumn_length, xor4_lt_256, aesMixColumn_bytes
aesInvMixColumn_bytes, aesMixColumns_length, aesInvMixColumns_length, aesColumn_bytes
aesMixColumns_bytes, aesInvMixColumns_bytes, aesMixColumn_vector, aesInvMixColumn_vector
aesBuildInvSboxAux_bytes, aesBuildInvSbox_bytes, aesSubShift_length, aesSubShift_bytes
aesInvSubShift_length, aesInvSubShift_bytes, aesInvSubShift_subShift, aesEncryptRounds_stateOk
aesDecStep_stateOk, aesDecryptRounds_stateOk, aesEncRound_eq, aesDecStep_eq, aesDecStep_P_encRound
aesDecryptRounds_P_encryptRounds, aesDecryptBlock_encryptBlock
```

### 3. DES / Triple DES base (`des.x:40-274`, `des.x:28-36`)

Source lines: `stdlib/ext/crypto/des.x:40-70` exact IP/FP/expansion/P/PC1/PC2/
S-box/shift tables; `72-122` bytes/bits, bit permutation, rotate; `124-182`
make keys/new cipher; `183-223` subkey/XOR/F; `225-274` Feistel crypt bits,
encrypt/decrypt block. Lean model reflects the tables, `desBytesToBits`,
`desBitsToBytes8`, `desPermute`, `desKeyScheduleRec`, `desMakeKeys`,
`desSubkey`, `desSBoxSub`, `desF`, Feistel round/fold/enc/dec,
`desCryptBits`, `desEncryptBlockM`, `desDecryptBlockM`.

Key laws:
- Exact table lengths/range and inverse permutation laws
  (`desIpAfterFp`, `desFpAfterIp`, `desFp_ip_permute`, `desIp_fp_permute`).
- Byte/bits conversion roundtrips (`desBitsToBytes8_desBytesToBits`,
  `desBytesToBits_desBitsToBytes8`), bit-validity preservation, rotate and
  key-schedule length/validity laws, S-box entry values.
- Feistel round inversion, XOR cancellation, split/join roundtrips, and
  `desCryptBits_decrypt_encrypt`: decrypting an encrypted 64-bit block with
  the same key schedule recovers the plaintext; `desDecryptBlock_encryptBlock`
  lifts this to 8-byte byte blocks.

Gaps: DES wrapper error messages/records and key-size error text are not
modeled beyond the key/block acceptance behavior; 3DES wrappers are covered
in the separate DES wrapper section with length/bit laws only.

**Theorems (94):**

```text
BitsOk_nil, BitsOk_cons, BitsOk_append, BitsOk_flatMap, getD_lt_of_BitsOk, and_one_lt_two
and_one_and_one, and_one_eq_of_lt_two, xor_lt_two, list_eq_of_length_getD, getD_append_left
getD_append_right, desPermute_length, desPermute_getD, desPermute_bits, desPermute_comp_bits
desByteBits_length, desByteBits_getD, desByteBits_bits, desBytesToBits_length, desBytesToBits_bits
desBitsToBytes8_length, desBitsToByte_byteBits, desBytesToBits_getD, step_mask, step_shift
foldBits_shift, foldBits_getBit, desBitsToByte_eq_foldBits, desMask8_getD, desBitsToByte_getBit
desBitsToBytes8_desBytesToBits, desBytesToBits_desBitsToBytes8, desIpTable_length
desFpTable_length, desExpansionTable_length, desPTable_length, desPc1Table_length
desPc2Table_length, desSboxes_length, desShifts_length, desIpTable_lt, desFpTable_lt, desIpAfterFp
desFpAfterIp, desFp_ip_permute, desIp_fp_permute, desRotateLeft_length, desKeyScheduleRec_length
desKeyScheduleRec_bits, desMakeKeys_length, desMakeKeys_bits, desSubkey_length, desSubkey_bits
desNibbleBits_length, desNibbleBits_bits, desSBoxSub_length, desSBoxSub_bits, desSboxEntry_0
desSboxEntry_1, desSboxEntry_63, desSboxEntry_511, desNibbleBits_14, desXorBits_length
desXorBits_bits, desXorBits_cancel, desF_length, desF_bits, desRoundFns_length, desRoundFns_len
desRoundFns_bits, desFeistelDec_cons, desFeistelRound_inv, desFeistelDec_enc, desFeistelRound_ok
desFeistelFold_ok, desFeistelEnc_ok, desFeistelDec_ok, desTakeHalf_length, desDropHalf_length
desTakeHalf_bits, desDropHalf_bits, desSplit64_ok, desJoinHalves_length, desJoinHalves_bits
desJoinSwap_ok, desJoin_split, desSplit_join, desCryptBits_false_eq, desCryptBits_true_eq
desCryptBits_length, desCryptBits_bits, desCryptBits_decrypt_encrypt, desDecryptBlock_encryptBlock
```

### 4. Keccak-f[1600], SHA3, SHAKE, cSHAKE, streaming state (`crypto.x:978-1075`, `sha3.x:20-410`)

Source lines: `stdlib/ext/crypto/crypto.x:978-1075` (`crypto_read_u64_le`,
`crypto_rotl64`, `crypto_keccak_permute`); `stdlib/ext/crypto/sha3.x:20-410`
(`sha3_absorb`, `sha3_squeeze`, left/right encode, `encode_string`, `bytepad`,
Shake128/256, cSHAKE with rate, hash kind rate/size, init/write/sum/reset/
size/block size/clone, marshal/unmarshal/append, shake init/write/read/reset/
block size/marshal/unmarshal/append, new hash/shake kind).

Lean model: exact `keccakOffsets`, `keccakRoundConstants`, theta/rho-pi/chi,
24-round `keccakF1600`; `sha3Absorb`, `sha3Squeeze`, tail helpers,
`sha3LeftEncode`, fixed `sha3RightEncode`, `sha3EncodeString`, `sha3Bytepad`,
Shake/cSHAKE option gates, `Sha3HashM`/`ShakeHashM` state transitions,
`sha3MarshalState`, `sha3HashUnmarshalM` (rejects nonzero byte 6),
option-returning `sha3ShakeMarshalBinaryM`/`sha3ShakeAppendBinaryM` (reject
`read_offset > 255`), and stream wrapper functions.

Key laws:
- Lane/state shape: all Keccak stages preserve length 25 and 64-bit lanes;
  round/round-constants/offset table lengths; concrete rotation/zero/theta/chi
  examples and absorb/squeeze/tail length and byte laws.
- Encoding: left_encode vectors (`0 -> [1,0]`, `1 -> [1,1]`,
  `256 -> [2,1,0]`), left_encode byte/length facts; fixed SP800-185
  right_encode vectors `sha3RightEncode 0 = [0,1]`,
  `sha3RightEncode 1 = [1,1]`, `sha3RightEncode 256 = [1,0,2]`, plus
  right_encode length/byte laws; bytepad length and modulus; cSHAKE domain
  and output-length rejection rules.
- Hash/shake state: kind rate/size tables and unknown-kind rejection;
  init idempotence and nonzero output size; write/sum lengths; reset clears
  data; marshal/unmarshal header length/byte laws, short/bad-kind/bad-length
  rejection, hash unmarshal nonzero byte-6 rejection, marshal/unmarshal
  vector on chosen state; Shake read/write/reset/stream-length/rejection
  gates; shake marshal rejects `read_offset > 255` (vectors 256 rejected,
  255 accepted), conditional length/append laws; new-kind validators.

Gaps: the model does not prove collision/preimage resistance or any
cryptographic security property of SHA3/SHAKE; sponge absorption/squeezing is
modeled as list/byte transformations, not connected to an external spec
proof. The 7-byte marshal format still stores read_offset in one byte, but
shake marshal now rejects values >255 and hash unmarshal rejects nonzero
byte 6 (Sha3Hash has no read offset); no lossless roundtrip exists for
offsets >255 because those states are rejected rather than truncated.
Section 22 now proves general marshal/unmarshal roundtrips for canonical
SHA3 hash and SHAKE states (`sha3HashUnmarshalM_marshalBinaryM`,
`sha3ShakeUnmarshalM_marshalBinaryM`), including big-endian kind/length
recombination (`or_recombine4`, `sha3ReadLen_recombine`, `sha3ReadKind_marshalState_eq`),
slice recovery, and offset-byte masking, under data length `< 2^32` and
canonical kind/rate/size (plus read offset `≤ 255` for SHAKE).

**Theorems (135):**

```text
word64_id_of_lt, keccakRotl64_lt, keccakThetaD_length, keccakTheta_length, keccakTheta_lanesOk
keccakRhoPi_length, keccakRhoPi_lanesOk, keccakChi_length, keccakChi_lanesOk, keccakSetLane_length
keccakSetLane_lanesOk, keccakRound_length, keccakRound_lanesOk, keccakRounds_length
keccakRounds_lanesOk, keccakRoundConstants_length, keccakOffsets_length, keccakF1600_length
keccakF1600_lanesOk, keccakRotl64_one_one, keccakRotl64_zero_count, keccakRotl64_high_bit
keccakTheta_zero, keccakChi_zero, byte_shift_lt64, cryptoReadU64Le_lt, sha3TailBase_lt_256
sha3TailBlockByte_lt_256, sha3TailBlock_length, sha3TailBlock_bytes, sha3XorLanes_length
sha3XorLanes_lanesOk, sha3Absorb_length, sha3Absorb_lanesOk, sha3BlockOutput_length
sha3BlockOutput_bytes, sha3SqueezeGo_length, sha3Squeeze_length, sha3SqueezeGo_bytes
sha3Squeeze_bytes, sha3ByteLenAux_le, sha3ByteLen_le_8, sha3LeftEncode_zero, sha3LeftEncode_one
sha3LeftEncode_256, sha3RightEncode_zero, sha3RightEncode_one, sha3RightEncode_256
sha3RightEncode_length_of_ne_zero, sha3RightEncode_bytes, sha3LeftEncode_length_of_ne_zero
sha3LeftEncode_bytes, sha3EncodeString_length, sha3EncodeString_bytes, sha3Bytepad_mod
sha3Bytepad_length_ge_base, sha3Bytepad_bytes, sha3CheckOutputLength_neg
sha3CheckOutputLength_nonneg, sha3CheckOutputLength_neg_one, sha3CshakeDomain_empty
sha3CshakeDomain_nonempty, sha3CshakeWithRateM_negative, sha3CshakeWithRateM_empty
sha3ShakeOpt_negative, sha3ShakeOpt_nonneg, sha3ShakeOpt_output_length, sha3Shake128M_negative
sha3Shake256M_negative, sha3Shake256M_output_length, sha3Shake128M_output_length
sha3HashKindRate_224, sha3HashKindRate_256, sha3HashKindRate_384, sha3HashKindRate_512
sha3HashKindSize_224, sha3HashKindSize_256, sha3HashKindSize_384, sha3HashKindSize_512
sha3HashKindRate_bad, sha3HashKindSize_bad, sha3HashInitIfNeeded_zero
sha3HashInitIfNeeded_nonzero, sha3HashInitIfNeeded_outputSize_ne_zero
sha3HashInitIfNeeded_idempotent, sha3HashWriteM_count, sha3HashWriteM_data_length
sha3HashSumM_length, sha3HashResetM_data, sha3HashResetM_outputSize, sha3HashSizeM_ne_zero
sha3MarshalState_length, sha3MarshalState_bytes, sha3HashUnmarshalM_short
sha3HashUnmarshalM_nonzero_offset, sha3HashUnmarshalM_bad_kind, sha3HashUnmarshalM_bad_length
sha3HashUnmarshalM_rejects_offset_vector, sha3MarshalState_unmarshal_vector
sha3HashMarshalBinaryM_length, sha3HashAppendBinaryM_length, sha3ShakeRateOfKind_128
sha3ShakeRateOfKind_256, sha3ShakeRateOfKind_bad, sha3ShakeInitIfNeeded_zero
sha3ShakeInitIfNeeded_nonzero, sha3ShakeInitIfNeeded_rate_pos, sha3ShakeInitIfNeeded_idempotent
sha3ShakeWriteM_none_after_read, sha3ShakeWriteM_some_zero_offset, sha3Slice_length
sha3ShakeChunkM_length, sha3CheckReadCount_neg, sha3CheckReadCount_nonneg, sha3ShakeReadM_negative
sha3ShakeReadM_nonneg_length, sha3ShakeReadM_output_length, sha3ShakeResetM_state
sha3ShakeResetM_rate_pos, sha3ShakeBlockSizeM_pos, sha3ShakeMarshalBinaryM_offset_too_large
sha3ShakeMarshalBinaryM_some_of_le, sha3ShakeMarshalBinaryM_length
sha3ShakeMarshalBinaryM_offset_vectors, sha3ShakeAppendBinaryM_too_large
sha3ShakeAppendBinaryM_length, sha3ShakeUnmarshalM_short, sha3ShakeUnmarshalM_bad_kind
sha3ShakeUnmarshalM_bad_length, sha3ShakeMarshal_unmarshal_vector, sha3NewHashKind_256
sha3NewShakeKind_128, sha3NewShakeKind_256, sha3NewShakeKind_rate_pos
sha3NewHashKind_256_rate_pos
```

### 5. RSA arithmetic, padding, OAEP/PSS helpers, key checks (`rsa.x:135-840`, `bigint_pow_mod`)

Source lines: `stdlib/ext/crypto/rsa.x:135-170` i2osp/PKCS#1 v1.5
signature block; `185-209` verify PKCS#1 v1.5 (with `s < n` check at
`:195`); `542-...` verify PSS (with `s < n` check at `:555`); `221-288`
PKCS#1 v1.5 encrypt/decrypt helpers; `289-355` key equality/accessors, hash
lengths, xor, MGF1; `355-455` OAEP encrypt/decrypt masks and DB checks;
`473-633` PSS clear-top-bits/sign/verify salt checks; `634-764` growth/
prime/key-generation bit checks and private-key validation; modular exponentiation
reflected from `bigint_pow_mod`.

Lean model: `rsaPowModGo/rsaPowMod`, hash length table, `rsaXorBytes`,
`rsaI2osp`, `rsaPkcs1v15Block/Unpad`, OAEP mask/unmask/buildDB/fits,
`rsaSetByte`, `rsaPssClearTopBitsM`, `rsaPssSaltOk`, `rsaPssTrailer`,
`rsaShouldRetryPrimeM`, key-gen p/q bit helpers, `rsaListProduct/Phi/NoDup`,
`rsaValidateM`, and verification range gates `rsaPkcs1v15SigCheckM` /
`rsaPssSigCheckM` (mirroring the RSAVP1 `s < n` checks in both verifiers).

Key laws:
- Square-and-multiply bounds: `rsaPowModGo_lt` and `rsaPowMod_lt` prove
  results stay below modulus; concrete exponentiations (`2^10 mod ...`,
  `7^13 mod ...`), exponent-zero law.
- PKCS#1 v1.5 block builder/reversal/parser bounds, byte validity, concrete
  block vector, too-short rejection and unpadding rejection/vector laws;
  i2osp length/bytes/too-large and vector.
- OAEP mask/unmask roundtrip, mask/buildDB lengths, fits predicate boundary
  (`rsaOaepFits_false_of_small`, `true_of_le`), byte validity.
- PSS salt rules (soundness, key-too-small, auto, vector), trailer value,
  clear-top-bits length/bytes/vectors; prime retry divisibility conditions;
  key-gen bits/pbits/qbits checks and vectors; private-key validation
  soundness `rsaValidateM_sound` (primality/distinctness/product/odd exponent
  consequences under supplied `isPrime`).
- Verification range gates: `rsaPkcs1v15SigCheckM_accepts` /
  `rsaPkcs1v15SigCheckM_rejects_ge` and `rsaPssSigCheckM_accepts` /
  `rsaPssSigCheckM_rejects_ge` plus bad-length/key-too-small and vector
  theorems prove both verifiers reject `s >= n` (RSAVP1) and accept `s < n`.

Gaps: OAEP/PSS full encrypt/decrypt/sign/verify control flow and MGF1
byte generation are only partially modeled (helpers and gates, not complete
interactive DER/OS2IP/crypto hash wiring); `rsa_generate_key` random
primality search and multi-prime generation are not modeled; `rsaValidateM_sound`
takes primality predicate as an assumption and does not prove primality.
Section 24 now adds the RSA-OAEP DB parser `rsaOaepSkipZeros`/`rsaOaepDecodeDB`,
proves `rsaOaepDecodeDB_build` (recovering the message after `lHash`,
zero padding and `0x01`), and combines it with `rsaOaepMask`/`rsaOaepUnmask`
in `rsaOaepEncodeDecode`. PSS salt/recovery loops and full MGF1/hash wiring
remain unmodeled.
Both verifier `s < n` range checks are modeled by the gate definitions above;
no model theorem claims a full signature security or cryptographic-proof
security property.

**Theorems (77):**

```text
rsaPowModGo_lt, rsaPowMod_lt, rsaPowMod_vector_2_10, rsaPowMod_vector_7_13, rsaPowMod_exp_zero
rsaHashLen_sha1, rsaHashLen_sha224, rsaHashLen_sha384, rsaHashLen_sha512, rsaHashLen_default
rsaHashLen_unknown, rsaXorBytes_length_min, rsaXorBytes_length, rsaXorBytes_bytes
rsaXorBytes_cancel, BytesOk_single, BytesOk_pair, rsaI2osp_length, rsaI2osp_bytes
rsaI2osp_too_large, rsaI2osp_vector, rsaI2osp_too_large_vector, rsaPkcs1v15Block_none_of_small
rsaPkcs1v15Block_some_of_ge, rsaPkcs1v15Block_length, rsaPkcs1v15Block_bytes
rsaPkcs1v15Block_vector, rsaPkcs1v15Unpad_short, rsaPkcs1v15Unpad_bad_prefix
rsaPkcs1v15Unpad_no_zero, rsaPkcs1v15Unpad_vector, rsaPkcs1v15Unpad_block_vector
rsaOaepUnmask_mask, rsaOaepMask_length, rsaOaepBuildDB_length, rsaOaepFits_false_of_small
rsaOaepFits_true_of_le, rsaOaepBuildDB_bytes, rsaSetByte_length, rsaSetByte_bytes, rsaSetByte_getD
rsaPssClearTopBitsM_length, rsaPssClearTopBitsM_bytes, rsaPssClearTopBitsM_vector1
rsaPssClearTopBitsM_vector4, rsaPssClearTopBitsM_empty, rsaPssSaltOk_sound
rsaPssSaltOk_key_too_small, rsaPssSaltOk_auto, rsaPssSaltOk_vector, rsaPssTrailer_value
rsaShouldRetryPrimeM_spec, rsaShouldRetryPrimeM_vector, rsaShouldRetryPrimeM_divides_pminus
rsaShouldRetryPrimeM_e_divides, rsaKeyGenBitsCheck_lt, rsaKeyGenBitsCheck_ge
rsaKeyGenBitsCheck_vector_127, rsaKeyGenBitsCheck_vector_128, rsaKeyGenPbits_128
rsaKeyGenQbits_128, rsaKeyGenPbits_256, rsaKeyGenQbits_256, rsaKeyGenPbits_pos, rsaKeyGenPbits_le
rsaKeyGenPbits_add_qbits, rsaKeyGenQbits_pos, rsaValidateM_sound, rsaPkcs1v15SigCheckM_accepts
rsaPkcs1v15SigCheckM_bad_length, rsaPkcs1v15SigCheckM_rejects_ge, rsaPssSigCheckM_accepts
rsaPssSigCheckM_bad_length, rsaPssSigCheckM_key_too_small, rsaPssSigCheckM_rejects_ge
rsaPkcs1v15SigCheckM_vectors, rsaPssSigCheckM_vectors
```

### 6. DSA parameters, signing and verification (`dsa.x:52-230`)

Source lines: `stdlib/ext/crypto/dsa.x:52-58` parameter validation;
`149-199` sign; `201-230` verify; key generation helper predicates around
`122-148`. Lean model: `dsaParamSizes`, `dsaParametersValidM`,
`dsaSignInputsValidM`, `dsaZ`, `dsaPublicY`, `dsaSignWithNonce`,
`dsaVerifyM`, `dsaKeyGenCandidateOk`, `dsaKeyGenXOk`.

Key laws:
- Parameter size table (0/1/2/3 valid, others invalid, bit sizes multiple of
  8), validity iff and zero-rejection for p/q/g, accept case.
- Signing: z and public y bounds; nonce signing range and zero-r rejection;
  concrete signature vector; input validity rejection for zero private key.
- Verification: rejects p=0, r=0, r>=q, s=0, s>=q, and accepts when the DSA
  verification equation with modular powers holds (`dsaVerifyM_accepts_of_v_eq`);
  key-generation candidate and x checks.

Gaps: DSA generation random search, hash-to-integer conversion, DER/
nonce generation, and primality/factorization assumptions are not modeled;
verification soundness is conditional on the modular-power equation, not a
cryptographic reduction.

**Theorems (28):**

```text
dsaParamSizes_0, dsaParamSizes_1, dsaParamSizes_2, dsaParamSizes_3, dsaParamSizes_bad
dsaParamSizes_nbits_mult8, dsaParametersValidM_iff, dsaParametersValidM_p_zero
dsaParametersValidM_q_zero, dsaParametersValidM_g_zero, dsaParametersValidM_accept
dsaSignInputsValidM_x_zero, dsaSignInputsValidM_accept, dsaZ_lt, dsaPublicY_lt
dsaSignWithNonce_range, dsaSignWithNonce_none_zero_r, dsaSignWithNonce_vector, dsaVerifyM_p_zero
dsaVerifyM_r_zero, dsaVerifyM_r_ge_q, dsaVerifyM_s_zero, dsaVerifyM_s_ge_q
dsaVerifyM_accepts_of_v_eq, dsaKeyGenCandidateOk_zero, dsaKeyGenCandidateOk_pos
dsaKeyGenXOk_sound, dsaKeyGenXOk_zero
```

### 7. ECDSA digest scalar, DER, signing/verification gates, key checks (`ecdsa.x:54-434`)

Source lines: `stdlib/ext/crypto/ecdsa.x:54-67` digest scalar; `85-129`
private key byte/field checks and public marshaling helpers; `131-202`
sign/verify digest core; `213-336` DER length/integer/signature marshal and
unmarshal helpers; `337-434` ASN.1 wrappers/point helpers and ECDH support
checks. Lean model: `ecdsaBytesToNatBE`, `ecdsaDigestScalar`, `ecdsaDerLength`,
`ecdsaDerIntegerM`, `ecdsaMarshalSignatureM`, `ecdsaSigBasicCheck`,
`ecdsaSignM`, `ecdsaVerifyM`, `ecdsaPrivateKeyFieldLen`,
`ecdsaPrivateKeyBytesCheck`, `ecdsaCurveSupportsEcdh`, `ecdsaPointEqualM`.

Key laws:
- Digest scalar big-endian conversion bound and full/truncated vectors;
  DER length encodings for short/medium/long (127/128/300 vectors) and byte
  validity; DER integer encoding of zero/positive/padded with concrete
  vectors; signature marshal length/bytes/vector and basic-check rejection of
  short/bad-tag inputs.
- Signing range result under zero/infinity branches and concrete sign vector;
  verification rejects r=0/r>=n/s=0/s>=n/infinity and accepts when x-coordinate
  reduced equals r (`ecdsaVerifyM_accepts`); field lengths for curves
  256/384/521; private-key byte checks reject bad length/zero/out-of-range
  and accept valid vector; curve ECDH-support table and point equality
  behavior (both/first/second/infinity and finite).

Gaps: full ECDSA scalar multiplication/point arithmetic is abstract
through the `ecdsaSignM`/`ecdsaVerifyM` interface; DER parser/unmarshal full
recursion and ASN.1 wrapper behavior are not fully modeled; ECDSA unforgeability
and hash-security assumptions are not proved; nonce generation and private key
generation randomness are unmodeled.

**Theorems (51):**

```text
ecdsaBytesToNatBE_lt, ecdsaBytesToNatBE_256_pow, ecdsaDigestScalar_full, ecdsaDigestScalar_lt
ecdsaDigestScalar_vector_full, ecdsaDigestScalar_vector_trunc, ecdsaDerLength_short
ecdsaDerLength_medium, ecdsaDerLength_long, ecdsaDerLength_bytes, ecdsaDerLength_vector_127
ecdsaDerLength_vector_128, ecdsaDerLength_vector_300, ecdsaDerIntegerM_zero
ecdsaDerIntegerM_bytes, ecdsaDerIntegerM_vector_pos, ecdsaDerIntegerM_vector_pad
ecdsaDerIntegerM_vector_zero, ecdsaMarshalSignatureM_length, ecdsaMarshalSignatureM_bytes
ecdsaMarshalSignatureM_vector, ecdsaSigBasicCheck_short, ecdsaSigBasicCheck_bad_tag
ecdsaSigBasicCheck_ok, ecdsaSigBasicCheck_marshal_vector, ecdsaSignM_range, ecdsaSignM_k_zero
ecdsaSignM_inf, ecdsaSignM_vector, ecdsaVerifyM_r_zero, ecdsaVerifyM_r_ge_n, ecdsaVerifyM_s_zero
ecdsaVerifyM_s_ge_n, ecdsaVerifyM_inf, ecdsaVerifyM_accepts, ecdsaFieldLen_256, ecdsaFieldLen_384
ecdsaFieldLen_521, ecdsaPrivateKeyBytesCheck_bad_len, ecdsaPrivateKeyBytesCheck_d_zero
ecdsaPrivateKeyBytesCheck_d_ge_n, ecdsaPrivateKeyBytesCheck_sound
ecdsaPrivateKeyBytesCheck_vector_ok, ecdsaPrivateKeyBytesCheck_vector_bad_len
ecdsaCurveSupportsEcdh_p256, ecdsaCurveSupportsEcdh_p384, ecdsaCurveSupportsEcdh_p521
ecdsaPointEqualM_both_inf, ecdsaPointEqualM_first_inf, ecdsaPointEqualM_second_inf
ecdsaPointEqualM_finite
```

### 8. AES CTR/OFB/CFB wrappers and GCM helper models (`aes.x:406-880`)

Source lines: `stdlib/ext/crypto/aes.x:406-444` `aes_inc128`,
`aes_ctr_xor` (dead `remaining` logic removed); `479-548`
`aes_cfb_encrypt`, `aes_cfb_decrypt` (fixed shift feedback at `:488`, `:527`);
`551-592` `aes_shr64`, `aes_gf128_mul`, `aes_u128_zero/equal`; `639-685`
`aes_gcm_j0`, `aes_gcm_inc32`; `763-824` AEAD size/overhead/seal/open
(`aes_aead_open` now validates tag size at `:802`); `841-884` random-nonce
AEAD gates. Lean model: `aesSetByteList`, `aesShr64M`,
`inc128Rev/aesInc128M`, `aesGf128Step/Go/MulM`, `aesU128Equal_iff`,
`aesReadU32BE`, `aesGcmInc32M`, `aesGcmJ0ShortModel`, `aesAeadSealGate`,
`aesAeadOpenGate` (with tag-size range gate), `aesRandomNonceOverheadM`,
`aesRandomNonceOpenGate`, and fixed CFB feedback model `aesCfbFeedbackIndex`,
`aesCfbFeedbackNew`.

Key laws:
- Byte-list setter length/getD/byte laws; 64-bit shift vectors; 128-bit
  increment length/byte/vector laws including last-byte carry and wrap;
  GCM inc32 length/bytes/prefix/carry/wrap vectors; short 12-byte J0 model
  length/not-12/byte/vector; U128 equality iff; GF128 zero-v multiplication
  and zero-right multiplication; GCM helper byte validity.
- AEAD gate behavior: seal and open both reject bad nonce and tag sizes
  outside `[12,16]`; open additionally rejects short sealed input and
  accepts valid lengths. `aesAeadOpenGate_rejects_unvalidated_tag_size`
  records tag 0/20 rejection (matching the fixed source), and
  `aesAeadOpenGate_vectors` records valid tag boundaries. Random-nonce
  overhead = 28 and open gate requires at least 28 bytes.
- CFB feedback model (fixed source): `aesCfbFeedbackNew` implements the
  shift `i < 16-written -> feedback[i+written]`, else `block[i-(16-written)]`.
  Laws: length 16, byte preservation, full-block identity
  `aesCfbFeedbackNew_full`, partial vectors for written 1 and 5, and
  `aesCfbFeedbackIndex_safe` proving all feedback indices stay below 16 for
  written <= 16 and i < 16; index vectors 1/15 -> 0 and 5/15 -> 4 record the
  fixed non-overflowing shift.

Gaps: full GCM GHASH/J0/tag/AEAD encryption/decryption byte loops and
OFB/CFB keystream generation are not fully modeled; only helpers/gates and
the fixed CFB feedback shift model are modeled. CTR dead-code removal is
covered by source/regression tests (`17/31`-byte KATs), not by a new Lean
execution model of the CTR loop. GCM authentication security is not proved.

**Theorems (53):**

```text
aesSetByteList_length, aesSetByteList_getD, aesSetByteList_getD_other, aesSetByteList_bytes
aesShr64M_nonpos, aesShr64M_vector_zero_count, aesShr64M_vector_one, aesShr64M_vector_four
inc128Rev_length, inc128Rev_bytes, aesInc128M_length, aesInc128M_bytes, aesInc128M_vector_last
aesInc128M_vector_carry, aesInc128M_vector_wrap, aesGf128Step_zero_v, aesGf128Go_zero_v
aesGf128MulM_zero_right, aesU128Equal_iff, aesGcmInc32M_length, aesGcmInc32M_bytes
aesGcmInc32M_prefix, aesGcmInc32M_vector_carry, aesGcmInc32M_vector_wrap, aesGcmJ0ShortModel_len12
aesGcmJ0ShortModel_not_len12, aesGcmJ0ShortModel_output_length, aesGcmJ0ShortModel_bytes
aesGcmJ0ShortModel_vector, aesAeadSealGate_bad_nonce, aesAeadSealGate_bad_tag_low
aesAeadSealGate_bad_tag_high, aesAeadSealGate_ok, aesAeadSealGate_vectors
aesAeadOpenGate_bad_nonce, aesAeadOpenGate_bad_tag_low, aesAeadOpenGate_bad_tag_high
aesAeadOpenGate_short, aesAeadOpenGate_ok, aesAeadOpenGate_rejects_unvalidated_tag_size
aesAeadOpenGate_vectors, aesRandomNonceOverheadM_eq, aesRandomNonceOpenGate_short
aesRandomNonceOpenGate_enough, aesCfbFeedbackIndex_full_block
aesCfbFeedbackIndex_partial_safe_one, aesCfbFeedbackIndex_partial_safe_five
aesCfbFeedbackIndex_safe, aesCfbFeedbackNew_length, aesCfbFeedbackNew_bytes
aesCfbFeedbackNew_full, aesCfbFeedbackNew_partial_one, aesCfbFeedbackNew_partial_five
```

### 9. Triple DES wrappers (`des.x:276-294`)

Source lines: `stdlib/ext/crypto/des.x:276-294`
(`des_triple_encrypt_block`, `des_triple_decrypt_block`). Lean model:
`desTripleEncryptBitsM`, `desTripleDecryptBitsM`, `desTripleEncryptBlockM`,
`desTripleDecryptBlockM`.

Key laws: triple-encrypt/decrypt bit vectors have expected lengths,
preserve bit validity, and block wrappers convert 8-byte blocks with byte
lengths preserved. The wrapper composition is modeled in terms of the
underlying DES bit transform.

Gaps: no triple-DES decrypt-after-encrypt theorem was proved; the
wrapper only models length/bit behavior and relies on the single-DES
roundtrip in Section 3, not a full 3DES key-schedule composition proof.

**Theorems (4):**

```text
desTripleEncryptBitsM_length, desTripleEncryptBitsM_bits, desTripleDecryptBitsM_length
desTripleDecryptBitsM_bits
```

### 10. X25519 field/encoding/clamping/wrapper models (`x25519.x:22-336`)

Source lines: `stdlib/ext/crypto/x25519.x:22-48` p/zero/one; `104-125`
from/to little-endian; `127-220` add/neg/sub/mul/sq/mul_small/inv; `222-234`
is_zero; `236-252` clamp and base point; `254-336` scalarmult wrappers.
Lean model: `x25519P`, `x25519FeP`, `x25519EvalLimbs`, zero/one,
`x25519FeFromLe/ToLe`, `x25519Clamp/ClampByte`, `x25519BasePoint`,
`x25519FeAddV/NegV/SubV/MulV/SqV/MulSmallV`, `x25519FeInvLoop/V`,
`x25519FeIsZero`, `x25519AllZero`, `x25519ScalarMultM`,
`x25519ScalarMultBaseM`.

Key laws:
- Prime/limb and encoding: p > 1, limb list length 16, zero/one limb
  vectors, little-endian decode/encode length and byte bounds, 16-limb
  constant-2 summation identity, clamp length/getD/bytes and low-three-bit
  clearing, all-0xff and all-zero clamp vectors; base point length, leading
  zero, bytes and parse-head vector.
- Field value operations: add/neg/sub/mul/sq/mul_small results below p;
  commutativity of add/mul; zero/one/121665 identities and zero results;
  inverse loop bound, inverse result bound, inverse of one equals one.
- Checks/wrappers: is-zero iff all limbs zero; zero/one checks; all-zero list
  iff, nil/replicate/single vectors; scalar-mult rejects bad scalar/point,
  rejects all-zero shared result, rejects zero secret, and accepts valid
  inputs; base wrapper rejects bad scalar and accepts valid scalar.

Gaps: the source 16x16-limb carry/normalization algorithm and the
Montgomery ladder algebra are not modeled in this file; field operations are
value-level models over `Nat` modulo p. (Crypto5 Section 12.7 now models the
radix-2^16 carry passes and proves value preservation modulo
`p = 2^255-19`.) The all-zero shared-secret check is modeled at list level,
and actual X25519 key agreement/SHA security is not proved.

**Theorems (65):**

```text
x25519P_pos, x25519P_gt_one, x25519FeP_length, x25519FeP_value, x25519FeZero_length
x25519FeOne_length, x25519FeZero_bytes, x25519FeOne_bytes, x25519FeZero_value, x25519FeOne_value
x25519FeOne_getD_zero, x25519FeOne_getD_one, x25519FeFromLe_length, x25519FeFromLe_getD_lt
x25519SumReplicateTwo, x25519FeToLe_length, x25519FeToLe_bytes, x25519Clamp_length
x25519Clamp_getD, x25519Clamp_bytes, x25519ClampByte_zero_low3, x25519Clamp_vector_all_ff
x25519Clamp_vector_zero, x25519BasePoint_length, x25519BasePoint_getD_zero, x25519BasePoint_bytes
x25519BasePoint_parse_head, x25519FeAddV_lt, x25519FeNegV_lt, x25519FeSubV_lt, x25519FeMulV_lt
x25519FeSqV_lt, x25519FeMulSmallV_lt, x25519FeAddV_comm, x25519FeAddV_zero, x25519FeMulV_comm
x25519FeMulV_zero_right, x25519FeMulV_zero_left, x25519FeMulV_one_left, x25519FeMulV_one_right
x25519P_one_mod, x25519FeSqV_one, x25519FeSqV_zero, x25519FeMulSmallV_zero, x25519FeMulSmallV_one
x25519FeMulSmallV_121665, x25519FeNegV_zero, x25519FeSubV_zero_right, x25519FeInvLoop_lt
x25519FeInvV_lt, x25519FeInvV_one, x25519FeIsZero_iff, x25519FeIsZero_zero, x25519FeIsZero_one
x25519AllZero_iff, x25519AllZero_nil, x25519AllZero_replicate_zero, x25519AllZero_single_one
x25519ScalarMultM_bad_scalar, x25519ScalarMultM_bad_point, x25519ScalarMultM_all_zero_rejected
x25519ScalarMultM_accepts, x25519ScalarMultM_zero_secret_rejected
x25519ScalarMultBaseM_bad_scalar, x25519ScalarMultBaseM_accepts
```

### 11. Elliptic curve field/point/marshal helpers (`elliptic.x:52-420`)

Source lines: `stdlib/ext/crypto/elliptic.x:52-58` mod/mulmod; `60-90`
big-endian bytes; `91-134` exact P-256/P-224/P-384/P-521 constants;
`139-151` on-curve; `152-239` affine/Jacobian/infinity/to-affine/double/add;
`240-278` affine add/double/scalar-mult precheck; `279-323` identity/marshal/
unmarshal; `324-340` key generation; `341-420` sqrt mod and compressed
unmarshal. Lean model: `EllipticCurveM`, `EllipticPointM`, `EllipticJacM`,
`ellipticP256M/P224M/P384M/P521M`, `ellipticModV/MulModV`, `ellipticOnCurveM`,
`ellipticJacInfinityM/FromAffineM/ToAffineM/DoubleM/AddM`,
`ellipticInfinityPointCheckM`, `ellipticScalarMultPreM`, byte conversion,
marshal/unmarshal/compressed/sqrt helpers.

Key laws:
- Exact curve constants: bit lengths, `p = 2^n - ...` forms and range checks
  for all four curves; base points on curve proved by kernel evaluation.
- Modular helpers: product below p, commutativity, zero/one identities.
- Jacobian/affine: infinity conversion, from-affine infinity/finite,
  to-affine infinity/z-zero/inverse-none and inverse roundtrip
  (`ellipticJacToAffineM_fromAffine`), double infinity/y-zero/coordinate
  bounds/finite stays non-infinity, add left/right infinity laws, infinity
  point check iff, scalar-mult precheck on infinity/zero/continue.
- Bytes: BE conversion length/bytes/vectors, from-bytes bound; marshal length
  for all curves and compressed length/prefix/bytes; uncompressed unmarshal
  rejects bad length/prefix/out-of-range coordinates/off-curve and
  `ellipticUnmarshalM_sound` gives length, prefix, finite, bounds, and
  decoded-coordinate equations; sqrt_mod zero/sound and concrete vectors for
  zero/four/nonresidue; compressed unmarshal rejects bad length/prefix/range.

Gaps: the general Tonelli-Shanks branch of `elliptic_sqrt_mod` is not
modeled (only v=0 and p % 4 = 3 branch are covered); compressed unmarshal
soundness is limited to rejection gates, and no proof shows a compressed
point decodes correctly; no general Jacobian group-law/associativity or
scalar multiplication correctness theorem beyond double bounds and infinity
laws; affine add/double/scalar-mult actual loop behavior is not modeled;
ECDH/ECDSA cryptographic assumptions are unproved.

**Theorems (73):**

```text
ellipticP256M_bits, ellipticP224M_bits, ellipticP384M_bits, ellipticP521M_bits
ellipticP256M_p_form, ellipticP224M_p_form, ellipticP384M_p_form, ellipticP521M_p_form
ellipticP256M_range_ok, ellipticP224M_range_ok, ellipticP384M_range_ok, ellipticP521M_range_ok
ellipticMulModV_lt, ellipticMulModV_comm, ellipticMulModV_zero_left, ellipticMulModV_zero_right
ellipticMulModV_one_left, ellipticOnCurveM_inf, ellipticP256M_base_on_curve
ellipticP224M_base_on_curve, ellipticP384M_base_on_curve, ellipticP521M_base_on_curve
ellipticJacFromAffineM_inf, ellipticJacFromAffineM_finite, ellipticJacToAffineM_inf
ellipticJacToAffineM_z_zero, ellipticJacToAffineM_inv_none, ellipticJacToAffineM_fromAffine
ellipticJacDoubleM_inf, ellipticJacDoubleM_y_zero, ellipticJacDoubleM_x_lt
ellipticJacDoubleM_y_lt, ellipticJacDoubleM_z_lt, ellipticJacDoubleM_finite_infinity_false
ellipticJacAddM_left_inf, ellipticJacAddM_right_inf, ellipticInfinityPointCheckM_iff
ellipticScalarMultPreM_inf, ellipticScalarMultPreM_zero, ellipticScalarMultPreM_continue
ellipticToBytesBEAux_length, ellipticToBytesBE_length, ellipticToBytesBEAux_bytes
ellipticToBytesBE_bytes, ellipticFromBytesBERec_lt, ellipticFromBytesBE_lt
ellipticToBytesBE_vector, ellipticFromBytesBE_vector, ellipticMarshalM_length
ellipticMarshalM_length_p256, ellipticMarshalM_length_p224, ellipticMarshalM_length_p384
ellipticMarshalM_length_p521, ellipticMarshalM_prefix, ellipticMarshalM_bytes
ellipticMarshalCompressedM_length, ellipticMarshalCompressedM_length_p256
ellipticMarshalCompressedM_prefix, ellipticMarshalCompressedM_bytes, ellipticUnmarshalM_bad_length
ellipticUnmarshalM_bad_prefix, ellipticUnmarshalM_out_of_range_x
ellipticUnmarshalM_out_of_range_y, ellipticUnmarshalM_not_on_curve, ellipticUnmarshalM_sound
ellipticSqrtModM_zero, ellipticSqrtModM_sound, ellipticSqrtModM_vector_zero
ellipticSqrtModM_vector_four, ellipticSqrtModM_vector_nonresidue
ellipticUnmarshalCompressedM_bad_length, ellipticUnmarshalCompressedM_bad_prefix
ellipticUnmarshalCompressedM_out_of_range
```

### 12. Ed25519 field encoding, point decode/recover, clamping, sign/verify gates (`ed25519.x:44-518`)

Source lines: `stdlib/ext/crypto/ed25519.x:44-86` error/mod/LE
conversion/mod inverse; `87-115` recover_x; `116-148` make_params constants;
`149-225` point add/mult/encode/decode formulas (point add formulas listed
in Section 15); `226-317` expand seed/public/sign helpers; `421-518` domain/
verify options gates. Lean model: exact p/l, `EdPointM`, LE conversions,
`ed25519ModInverseM`, modular add/sub/mul, parameters `ed25519ByM` etc.,
recover-x helpers `ed25519RecoverX1M/2M/CheckFromX0M/CheckM` (the fixed
source rejects `x = 0` with nonzero sign bit before sign adjustment), clamp/
seed/sign-bit/encode helpers, signature S/assemble/domain, verify gate/options.

Key laws:
- p/l constants: p > 1 odd, p mod 4 = 3, l > 0 and l < p; LE conversion
  bound/vector and Nat-to-LE length/bytes/vector; mod inverse rejects zero
  and non-coprime, result below modulus; modular add/sub/mul bounds and
  multiplication commutativity; parameter constants below p.
- Curve recovery: recover_x helper bounds, inverse-none rejection, from-x0
  bound, result bound; `ed25519RecoverXCheckM_zero_x_sign_odd_rejected`
  proves that y=1 with odd sign returns `none` under the explicit pow-zero
  premise (matching the fixed negative-zero rejection).
- Encoding/signatures: clamp byte low-three-bit/vectors/length; expand seed
  rejects bad length, prefix length, scalar below 2^256; set sign bit
  length/bytes; encode point length/bytes and p=17 identity/odd-x vectors;
  signature S < l and concrete value; signature assembly length/bytes/vector;
  domain prefix 32 bytes and domain length/bytes/prefix; verify gate rejects
  bad pk/sig, s too large, and accepts/rejects by curve check; verify options
  rejects bad pk/context/unknown hash/ph message length and accepts plain/
  context/ph vectors.

Gaps: Ed25519 scalar multiplication/ladder, full verify curve equation
and SHA-512 hashing are abstracted; `ed25519_point_add` is covered as an
extended-coordinate formula in Section 15 (bounds/vectors/step) but no
concrete group law proof. Section 23 now proves scalar-loop and verification
algebra in an abstract group (`Ed25519GroupModel`, `ed25519VerifyEq`,
`ed25519GroupAcc_smul`). The negative-zero rejection theorem is conditional
on `rsaPowMod 0 ((p+3)/8) p = 0` rather than an unconditional evaluation of
that pow; full signing/verification correctness and security are not proved.

**Theorems (67):**

```text
ed25519P_pos, ed25519P_gt_one, ed25519P_odd, ed25519P_mod4, ed25519L_pos, ed25519L_lt_p
ed25519LeToNat_lt, ed25519LeToNat_vector, ed25519NatToLeAux_length, ed25519NatToLe_length
ed25519NatToLeAux_bytes, ed25519NatToLe_bytes, ed25519NatToLe_vector
ed25519ModInverseM_zero_value, ed25519ModInverseM_non_coprime, ed25519ModInverseM_some_lt
ed25519AddModV_lt, ed25519SubModV_lt, ed25519MulModV_lt, ed25519MulModV_comm, ed25519ByM_lt
ed25519DM_lt, ed25519D2M_lt, ed25519SqrtM1M_lt, ed25519RecoverXCheckM_inv_none
ed25519RecoverX1M_lt, ed25519RecoverX2M_lt, ed25519RecoverXCheckFromX0M_lt
ed25519RecoverXCheckM_result_lt, ed25519RecoverXCheckM_zero_x_sign_odd_rejected
ed25519ClampBytes_length, ed25519ClampBytes_getD, ed25519ClampBytes_bytes
ed25519ClampByte_zero_low3, ed25519ClampBytes_vector_zero, ed25519ClampBytes_vector_all_ff
ed25519ExpandSeedWithHashM_bad_length, ed25519ExpandSeedWithHashM_prefix_length
ed25519ExpandSeedWithHashM_scalar_lt, ed25519SetSignBitM_length, ed25519SetSignBitM_bytes
ed25519EncodePointM_length, ed25519EncodePointM_bytes, ed25519EncodePointM_vector_identity_p17
ed25519EncodePointM_vector_odd_x_p17, ed25519SignatureSM_lt, ed25519SignatureSM_concrete
ed25519AssembleSignatureM_length, ed25519AssembleSignatureM_length_32
ed25519AssembleSignatureM_bytes, ed25519AssembleSignatureM_vector, ed25519DomainPrefix_length
ed25519DomainM_length, ed25519DomainM_bytes, ed25519DomainM_prefix, ed25519VerifyGateM_bad_pk
ed25519VerifyGateM_bad_sig, ed25519VerifyGateM_s_too_large, ed25519VerifyGateM_accept_curve_ok
ed25519VerifyGateM_reject_curve_bad, ed25519VerifyOptionsM_bad_pk
ed25519VerifyOptionsM_bad_context, ed25519VerifyOptionsM_unknown_hash
ed25519VerifyOptionsM_ph_bad_msg_len, ed25519VerifyOptionsM_plain_empty_ok
ed25519VerifyOptionsM_plain_context_ok, ed25519VerifyOptionsM_ph_ok
```

### 13. HPKE helpers, tables, labeled KDF, nonce, context gates (`hpke.x:77-1155`)

Source lines: `stdlib/ext/crypto/hpke.x:77-123` zeros/be16/concat/cat4/
cat5; `129-223` hash sizes/bytes, HKDF extract/expand, KDF table/new KDF;
`232-261` labeled extract/expand/derive; `263-331` AEAD IDs/sizes/seal/open;
`333-405` DHKEM/KEM tables, ML-KEM/hybrid sizes; `532-1155` KEM records,
suite ID, sender/recipient/export/open gates and nonce helpers. Lean model:
`hpkeZerosM`, `hpkeBe16M`, `hpkeConcatM/cat4/cat5`, hash/KDF tables and
new constructors, HKDF effective salt/extract/expand bounds, AEAD gates,
`HpkeKemM`/DHKEM exact records and constants, ML-KEM sizes, suite ID,
labeled KDF wrappers, fixed `hpkeNextNonceM` with
`hpkeNextNonceStart` (preserves RFC last-8-byte XOR for n>=8 and uses safe
nonnegative start 0 for n<8), sender/recipient step models,
`hpkeContextExportM`, `hpkeOpenCheckM`, clamp/private-key byte helpers.

Key laws:
- Byte helpers: zeros length/bytes/zero, be16 length/bytes/vectors,
  concat/cat4/cat5 lengths/vectors; hash size table and supported iff;
  hash bytes unsupported/length/supported; HKDF salt/extract/expand
  rejection/length/bounds including zero-length and max-boundary cases.
- KDF/AEAD: exact KDF hash/one-stage tables, new KDF accept/reject; AEAD
  key/nonce size tables, supported iff, new AEAD accept/reject, seal/open
  gates for export-only, bad ID and valid suites; exact DHKEM constants for
  X25519/P-256/P-384/P-521, unsupported rejection, valid proof; KEM kind and
  ML-KEM/hybrid size table equalities, PQ flag values, suite prefix/ID
  length/prefix/bytes/vector.
- Labeled KDF and nonce: label length, labeled extract/expand/derive
  lengths/prefixes and one-stage rejection; next_nonce safe start
  (`hpkeNextNonceStart_ge`, `_lt`, `_le`, vectors), length/bytes/getD/prefix,
  zero-sequence identity, concrete seq 1/prefix/xor vectors and short-base
  vectors for 7/4/2/0-byte bases; sender seal/recipient open
  export-only/success/failure gates; export
  length gate vectors and bad-length/one-stage/two-stage/unsupported-KDF
  rejection; open-short/ok/exact; X25519 clamp length/vector and private-key
  byte model lengths.

Gaps: actual HKDF/HMAC/SHA/SHAKE computations, ML-KEM encap/decap/
derive, hybrid key derivation, ECDH KEM operations, and AEAD encryption/
decryption wiring are not modeled; the model covers structural tables,
labeled inputs, lengths, validation gates, fixed nonce logic (including
nonnegative handling of base_nonce shorter than 8 bytes; RFC behavior is
preserved for n>=8), and state-step conditions. HPKE cryptographic security
and SHA/SHAKE collision resistance are not proved.

**Theorems (116):**

```text
hpkeZerosM_length, hpkeZerosM_bytes, hpkeZerosM_zero, hpkeBe16M_length, hpkeBe16M_bytes
hpkeBe16M_vector, hpkeBe16M_vector_trunc, hpkeConcatM_nil, hpkeConcatM_length, hpkeCat4M_length
hpkeCat5M_length, hpkeCat4M_vector, hpkeCat5M_vector, hpkeHashSize_1, hpkeHashSize_2
hpkeHashSize_3, hpkeHashSize_16, hpkeHashSize_17, hpkeHashSize_0, hpkeHashSize_4
hpkeHashBytesSupported_iff, hpkeHashBytesSupported_pos, hpkeHashBytesM_unsupported
hpkeHashBytesM_length, hpkeHashBytesM_supported, hpkeHkdfEffectiveSaltM_empty_length
hpkeHkdfEffectiveSaltM_nonempty, hpkeHkdfExtractM_unsupported, hpkeHkdfExtractM_length
hpkeHkdfExpandOkM_boundary_sha256, hpkeHkdfExpandOkM_zero_unsupported, hpkeHkdfExpandM_too_long
hpkeHkdfExpandM_zero_length, hpkeHkdfExpandM_length, hpkeKdfHashSize_table, hpkeKdfOneStage_10
hpkeKdfOneStage_11, hpkeKdfOneStage_1, hpkeKdfOneStage_2, hpkeKdfOneStage_3, hpkeNewKdfM_ok
hpkeNewKdfM_bad_zero, hpkeNewKdfM_bad_12, hpkeAeadKeySize_table, hpkeAeadNonceSize_table
hpkeAeadSupported_iff, hpkeNewAeadM_ok, hpkeNewAeadM_bad, hpkeAeadSealGateM_export_only
hpkeAeadOpenGateM_export_only, hpkeAeadSealGateM_bad, hpkeAeadOpenGateM_bad, hpkeAeadSealGateM_ok
hpkeAeadOpenGateM_ok, hpkeDhkemM_x25519, hpkeDhkemM_p256, hpkeDhkemM_p384, hpkeDhkemM_p521
hpkeDhkemM_unsupported, hpkeDhkemM_valid, hpkeKemKindM_table, hpkeMlkem_sizes
hpkePqIs1024M_values, hpkeKemSizes_table, hpkeHybridEncSize_p256, hpkeHybridPubSize_p384
hpkeSuitePrefixM_length, hpkeSuiteIdM_length, hpkeSuiteIdM_prefix, hpkeSuiteIdM_bytes
hpkeSuiteIdM_vector, hpkeLabelV1M_length, hpkeLabeledExtractIkmM_length
hpkeLabeledExtractM_one_stage_reject, hpkeLabeledExtractM_kind1, hpkeLabeledExpandInfoM_length
hpkeLabeledExpandInfoM_prefix, hpkeLabeledExpandM_one_stage_reject, hpkeLabeledExpandM_length
hpkeLabeledDeriveDataM_length, hpkeLabeledDeriveM_two_stage_reject, hpkeLabeledDeriveM_one_stage
hpkeLabeledDeriveM_length, hpkeNextNonceStart_ge, hpkeNextNonceStart_lt, hpkeNextNonceStart_le
hpkeNextNonceStart_vectors, hpkeNextNonceM_length, hpkeNextNonceM_bytes, hpkeNextNonceM_getD
hpkeNextNonceM_prefix, hpkeNextNonceM_zero_seq, hpkeNextNonceM_vector_seq1
hpkeNextNonceM_vector_prefix, hpkeNextNonceM_vector_xor, hpkeNextNonceM_vector_short_four
hpkeNextNonceM_vector_short_two, hpkeNextNonceM_vector_empty, hpkeSenderSealStepM_export_only
hpkeSenderSealStepM_success, hpkeSenderSealStepM_failure, hpkeRecipientOpenStepM_export_only
hpkeRecipientOpenStepM_success, hpkeRecipientOpenStepM_failure, hpkeExportLenOkM_vectors
hpkeContextExportM_bad_length, hpkeContextExportM_one_stage, hpkeContextExportM_two_stage
hpkeContextExportM_unsupported_kdf, hpkeOpenCheckM_short, hpkeOpenCheckM_ok, hpkeOpenCheckM_exact
hpkeClampX25519M_length, hpkeClampX25519M_vector, hpkePrivateKeyBytesM_non_x25519
hpkePrivateKeyBytesM_x25519_length
```

### 14. cipherx CBC/CTR/stream wrappers (`cipherx.x:38-183`)

Source lines: `stdlib/ext/crypto/cipherx.x:38-94` CBC block mode and
XOR/length gating; `95-183` CTR stream, xor loop, reader/writer close.
Lean model: `cipherxBlockSizeM`, `cipherxXor16`, `cipherxCbcIvOkM`,
`cipherxCbcEncBlocks/DecBlocks`, `cipherxIncRev/Inc128M`, `CipherStreamM`,
`cipherxCtrXorGo`, `cipherxStreamXorM`, `cipherxNewCtrStreamM`,
`cipherxReaderReadM`, `cipherxWriterWriteM`, `cipherxWriterCloseM`.

Key laws:
- Block size 16, XOR16 length/bytes/getD/vector, mask idempotence, XOR16
  involution and block cancellation, CBC IV gate accept/reject, CBC enc/dec
  lengths, and full CBC decrypt-after-encrypt roundtrip under abstract
  block-inverse/closure hypotheses.
- 128-bit increment length/vectors (last/carry), CTR xor loop length/bytes,
  stream xor length, new CTR stream accept/reject.
- Reader: nonpositive count and vectors, I/O error propagation, empty-data
  and data behavior; writer: closed rejection, write ok/fail; close:
  already-closed rejection, open ok/fail, closed-after, idempotent close.

Gaps: actual block cipher encryption/decryption is abstracted (provided
as E/D hypotheses in the CBC roundtrip); CBC/CTR wrapper source lines are
modeled for structure/gates/byte operations, not cryptographic security;
reader/writer mutation side effects are modeled as state-result transitions,
not a full resource/affine effect system.

**Theorems (35):**

```text
cipherxBlockSizeM_eq, cipherxXor16_length, cipherxXor16_bytes, cipherxXor16_getD
cipherxXor16_vector, cipherxMapAnd255_eq_self, cipherxXor16_involutive, cipherxXor16_cancel_blocks
cipherxCbcIvOkM_ok, cipherxCbcIvOkM_bad, cipherxCbcEncBlocks_length, cipherxCbcDecBlocks_length
cipherxCbcDecBlocks_encBlocks, cipherxIncRev_length, cipherxInc128M_length
cipherxInc128M_vector_last, cipherxInc128M_vector_carry, cipherxCtrXorGo_length
cipherxCtrXorGo_bytes, cipherxStreamXorM_length, cipherxNewCtrStreamM_ok, cipherxNewCtrStreamM_bad
cipherxReaderReadM_nonpositive, cipherxReaderReadM_nonpositive_vectors
cipherxReaderReadM_io_error, cipherxReaderReadM_empty_data, cipherxReaderReadM_data
cipherxWriterWriteM_closed, cipherxWriterWriteM_ok, cipherxWriterWriteM_fail
cipherxWriterCloseM_already_closed, cipherxWriterCloseM_open_ok, cipherxWriterCloseM_open_fail
cipherxWriterCloseM_closed_after, cipherxWriterCloseM_idempotent
```

### 15. Ed25519 extended-coordinate point formulas supplement (`ed25519.x:149-165`)

Source lines: `stdlib/ext/crypto/ed25519.x:149-165` `ed25519_point_add`
(`a,b,c,d,e,f,g,h` extended-coordinate formulas) and `166-185`
`ed25519_point_mult` inner step allocation. Lean model: `ed25519PointIdentityM`,
`ed25519PointAddM` (mirrors the eight product/sum/difference intermediates and
final `x,y,t,z` with modular value operations), `ed25519PointMultStepM`.

Key laws: identity coordinates; all four result coordinates below p;
concrete p=17, d2=2 addition vector for identity+identity (`(0,4,4,0)`);
bit-0 and bit-1 point-mult step reduction laws.

Gaps: no associativity/group identity/on-curve preservation theorem for
the concrete extended-coordinate formula and no concrete full scalar-mult
ladder; formulas are represented with `ed25519SubModV` and `ed25519MulModV`
over `Nat` rather than source BigInt limb arithmetic. Section 23 supplies an
abstract group scalar-loop/verification model only.

**Theorems (8):**

```text
ed25519PointIdentityM_coords, ed25519PointAddM_x_lt, ed25519PointAddM_y_lt, ed25519PointAddM_t_lt
ed25519PointAddM_z_lt, ed25519PointAddM_vector_same_small, ed25519PointMultStepM_bit0
ed25519PointMultStepM_bit1
```

## Summary of machine-checked laws across modules

The 974 theorems include: algebraic helper bounds/commutativity/zero/one
laws; exact table and constant reflection; concrete standard/library vectors;
encoder/decoder length and byte-validity preservation; roundtrip theorems for
XOR/copy/bytes-bits/Feistel/DES/CBC-under-inverse/AES-under-hypotheses/LE
encoding; security-gate rejection and acceptance boundaries; hash/keystream
length bounds and state-reset/idempotence laws; and fixed-source regression
contracts (CFB shift safety/full-block identity, GCM open/seal tag-size
validation, SHA3 SP800-185 right_encode vectors, Ed25519 negative-zero
rejection, RSA `s < n` gates, HPKE short-base nonce safety). The models are
algorithmic/contract models and do not prove cryptographic hardness,
collision resistance, IND-CCA/INT-CTXT, unforgeability, or side-channel/timing
independence.

## Source defects fixed in this pass (regression-covered)

The first modeling pass surfaced the following source issues. The source
files were then fixed in `stdlib/ext/crypto` and regression tests were added
in `test/stdlib/crypto_fix_regression_test.x` (all targeted tests passed; see
below). No runtime or `formal/XDesign.lean` code was touched.

1. **AES CFB partial-block feedback shift** - fixed in
   `stdlib/ext/crypto/aes.x:488` (`aes_cfb_encrypt`) and `:527`
   (`aes_cfb_decrypt`). For a partial final block of `written` bytes the
   feedback rebuild now uses `i < 16-written -> feedback[i+written]`, else
   `block[i-(16-written)]` (full block 16 returns block directly); the old
   `written + i` read was out of range. Modeled by `aesCfbFeedbackNew`,
   `aesCfbFeedbackNew_full`, `_partial_one`, `_partial_five`,
   `aesCfbFeedbackIndex_safe`. Regression KATs cover 1, 4, 15, 17 and 31-byte
   encrypt/decrypt.
2. **AES CTR dead/inverted `remaining` logic** - removed from
   `stdlib/ext/crypto/aes.x:417-444`; the loop uses its direct `offset+i <
   data.length` bound. Regression KATs cover 17 and 31-byte CTR roundtrips.
3. **AES GCM AEAD open tag-size validation** - `aes_aead_open` now applies
   `tag_size in [12,16]` at `stdlib/ext/crypto/aes.x:802` before slicing and
   verification, matching seal. Modeled by the updated `aesAeadOpenGate`,
   `aesAeadOpenGate_bad_tag_low/high`, `aesAeadOpenGate_short/ok`,
   `aesAeadOpenGate_rejects_unvalidated_tag_size`, `aesAeadOpenGate_vectors`.
   Regression tests reject tag sizes 0, 11, 17 and 20 with invalid input.
4. **Ed25519 recover_x non-canonical negative zero** - fixed in
   `stdlib/ext/crypto/ed25519.x:106-109`: when recovered `x = 0` and
   `sign != 0`, recover_x returns an invalid-point error before sign
   adjustment (canonical `x=0, sign=0` remains accepted). Modeled by the
   updated `ed25519RecoverXCheckFromX0M` and
   `ed25519RecoverXCheckM_zero_x_sign_odd_rejected`; regression tests check
   both reject and canonical-accept cases.
5. **RSA PKCS#1 v1.5 and PSS `s >= n`** - both verifiers now check
   `bigint_compare(s, public.n) >= 0` before modular exponentiation:
   `stdlib/ext/crypto/rsa.x:195` (PKCS#1 v1.5) and `:555` (PSS). Modeled by
   `rsaPkcs1v15SigCheckM` and `rsaPssSigCheckM` with accept/reject/length
   theorems and vectors. Regression tests use a fixed 511-bit key: valid
   signatures pass, while `s+n` padded to key size is rejected by both
   verifiers.
6. **HPKE `next_nonce` short `base_nonce`** - fixed in
   `stdlib/ext/crypto/hpke.x:1095-1111`: `start` is `n - 8` for `n >= 8`
   else 0, so the loop index `start + i` is always nonnegative; for `n >= 8`
   the RFC last-8-byte big-endian sequence XOR is unchanged, and short bases
   safely XOR the available prefix bytes. Modeled by `hpkeNextNonceStart`
   (`_ge`, `_lt`, `_le`, vectors) and updated `hpkeNextNonceM` getD/bytes/
   prefix/short-vector theorems. Regression tests cover lengths 0, 2, 4, 7
   and the 12-byte RFC case.
7. **SHA3 `right_encode` byte order** - fixed in
   `stdlib/ext/crypto/sha3.x:108-127`: nonzero values now append big-endian
   value bytes followed by the length byte (`0 -> [0,1]`,
   `256 -> [1,0,2]`). Modeled by `sha3RightEncode` with zero/one/256 vectors,
   length and byte-validity theorems. Regression tests check 0, 1, 256, 258.
8. **SHA3 marshal/unmarshal offset truncation/ignoring** - hash unmarshal
   rejects nonzero byte 6 at `stdlib/ext/crypto/sha3.x:305` (Sha3Hash has no
   read offset), and shake marshal rejects `read_offset > 255` at
   `stdlib/ext/crypto/sha3.x:369` before the 7-byte single-byte format is
   written. Modeled by `sha3HashUnmarshalM_nonzero_offset`,
   `sha3HashUnmarshalM_rejects_offset_vector`, option-returning
   `sha3ShakeMarshalBinaryM`/`sha3ShakeAppendBinaryM` with offset-too-large
   and boundary vectors and conditional length laws. Regression tests reject
   hash byte6=1 and shake offset 256, and accept shake offset 255.

Targeted tests run and passed:

```
test/stdlib/crypto_fix_regression_test.x
test/stdlib/crypto_net_test.x
test/stdlib/crypto_extra_test.x
test/stdlib/cipherx_test.x
test/stdlib/ed25519_extra_test.x
test/stdlib/ed25519_options_test.x
test/stdlib/hpke_test.x
test/stdlib/hpke_pq_test.x
test/stdlib/rsa_more_test.x
test/stdlib/rsa_multi_test.x
test/stdlib/sha3_stream_test.x
```

## Deepening pass inventory (file sections 16-21)

The deepening pass added 85 theorems and 19 definitions (1059 theorems / 388
definitions / 8 structures total), with `import Init` only and no edits to
stdlib sources, tests, compiler/runtime, `formal/XDesign.lean`, or other formal
files. All new proofs use kernel `decide`/`rfl` or structural induction; no
`sorry`/`admit`/`native_decide`/custom axiom was introduced.

### Section 16: Concrete AES inverse S-box, mode loops and GHASH helpers (21 theorems, 10 defs)

Definitions (10): `aesXorChunk, aesOfbChunksGo, aesOfbChunks,
aesCfbEncChunksGo, aesCfbDecChunksGo, aesCtrChunksGo, aesGcmCtrChunksGo,
aesGcmReadU64BE, aesGcmGhashStep, aesGcmGhashBlocks`.

Theorems (21):
`aesBuildInvSbox_sbox, aesSubBytes_actual_roundtrip, aesXorChunk_length,
aesXorChunk_getD, aesXorChunk_getD', aesXorChunk_bytes,
aesXorChunk_involutive, aesOfbChunksGo_length, aesOfbChunksGo_chunk_ok,
aesOfbChunksGo_involutive, aesOfbChunks_involutive,
aesCfbEncChunksGo_length, aesCfbDecChunksGo_length,
aesCfbDecChunksGo_encChunksGo, aesCfbEncChunksGo_decChunksGo,
aesCtrChunksGo_length, aesCtrChunksGo_involutive,
aesGcmCtrChunksGo_length, aesGcmCtrChunksGo_involutive,
aesGcmGhashBlocks_nil, aesGcmGhashBlocks_zero_h`.

Key results: the concrete computed inverse S-box inverts the concrete forward
S-box on all 256 byte values (checked by kernel reduction over `List.range
256`), giving unconditional `aesSubBytes_actual_roundtrip`; byte-chunk XOR
length/byte/involution laws; OFB, CFB (both encrypt/decrypt histories), CTR
and GCM counter-mode chunk-list models preserve chunk lengths and are
involutive on byte-valid blocks; GHASH block fold returns `(0,0)` for the zero
hash key and on the empty block list.

### Section 17: DES Feistel inverse and Triple-DES composition inverse (7 theorems)

`desFeistelRound_inv_right, desFeistelEnc_dec, desCryptBits_encrypt_decrypt,
desEncryptBlock_decryptBlock, desTripleDecryptBits_encryptBits,
desTripleEncryptBits_decryptBits, desTripleDecryptBlock_encryptBlock`.

Key results: the right Feistel inverse law is derived from the existing left
inverse; `desFeistelEnc_dec` gives encryption after decryption for a full
round-function list; `desCryptBits_encrypt_decrypt` and
`desEncryptBlock_decryptBlock` complete the single-DES direction dual to the
existing decrypt-after-encrypt theorems; Triple-DES bit composition and the
block wrapper roundtrip (`desBitsToBytes8 (D(E(bits))) = block`) are now
proved.

### Section 18: RSA PKCS#1 v1.5 type-2 padding/parser and OAEP bytes (11 theorems, 1 def)

Definition: `rsaPkcs1v15EncryptBlock`.
Theorems: `rsaPkcs1v15EncryptBlock_none_of_small,
rsaPkcs1v15EncryptBlock_some_of_ge, rsaPkcs1v15EncryptBlock_length,
rsaPkcs1v15EncryptBlock_bytes, rsaPkcs1v15EncryptBlock_vector,
rsaFirstZeroGo_mono_fuel, rsaFirstZeroGo_rep255, rsaFirstZero_encryptBlock,
rsaPkcs1v15Unpad_type2_block, rsaPkcs1v15Unpad_encryptBlock,
rsaOaepMask_bytes`.

Key results: the first-zero scanner over `[0,2] ++ 0xFF^ps ++ 0 :: msg` finds
the separator at `2 + ps` regardless of extra fuel; `rsaPkcs1v15Unpad`
recovers the message from every type-2 encoded block with at least 8 padding
bytes (`size >= msg.length + 11`); block length/byte closure and a concrete
vector are proved; OAEP mask output components preserve byte validity under
mask-function length/byte hypotheses.

### Section 19: Parametric HMAC/HKDF construction and HPKE labeled wiring (9 theorems, 7 defs)

Definitions: `hpkeHmacPad, hpkeHmacWith, hpkeHkdfExtractWith,
hpkeHkdfExpandGo, hpkeHkdfExpandWith, hpkeLabeledExtractWith,
hpkeLabeledExpandWith`.
Theorems: `hpkeHmacPad_length, hpkeHmacWith_length, hpkeHmacWith_bytes,
hpkeHkdfExtractWith_length, hpkeHkdfExpandGo_length,
hpkeHkdfExpandWith_length, hpkeHkdfExpandWith_zero,
hpkeLabeledExtractWith_length, hpkeLabeledExpandWith_length`.

Key results: real HMAC ipad/opad construction over an arbitrary hash function
`H` with block size, pad-length and byte closure; HKDF extract with zero-salt
fallback; recursive HKDF expand loop with truncation and output length equal
to every admissible requested length (under `(H x).length = hashLen`), plus
the zero-length case; labeled extract/expand wrappers delegate to the HKDF
constructs with their already-proved labeled input lengths.

### Section 20: Field/scalar ring laws for X25519, Ed25519 and elliptic curves (36 theorems, 1 def)

Definition: `ellipticAddModV`.
X25519 (8): `x25519FeAddV_assoc, x25519FeMulV_assoc,
x25519FeMulV_add_left, x25519FeMulV_add_right, x25519FeAddV_mod_left,
x25519FeAddV_mod_right, x25519FeMulV_mod_left, x25519FeMulV_mod_right`.
Elliptic generic and per-curve (19): `ellipticAddModV_lt,
ellipticAddModV_comm, ellipticAddModV_assoc, ellipticMulModV_assoc,
ellipticMulModV_add_left, ellipticMulModV_add_right,
ellipticAddModV_mod_left, ellipticAddModV_mod_right,
ellipticMulModV_mod_left, ellipticMulModV_mod_right,
ellipticP256M_add_assoc, ellipticP256M_mul_assoc,
ellipticP256M_mul_add_left, ellipticP384M_add_assoc,
ellipticP384M_mul_assoc, ellipticP384M_mul_add_left,
ellipticP521M_add_assoc, ellipticP521M_mul_assoc,
ellipticP521M_mul_add_left`.
Ed25519 (9): `ed25519AddModV_comm, ed25519AddModV_assoc,
ed25519MulModV_assoc, ed25519MulModV_add_left, ed25519MulModV_add_right,
ed25519AddModV_mod_left, ed25519AddModV_mod_right,
ed25519MulModV_mod_left, ed25519MulModV_mod_right`.

Key results: commutativity/associativity, distributivity, and reduction
invariance for the modular add/mul value models used by X25519, Ed25519, and
generic elliptic curve parameters; concrete P-256/P-384/P-521 instances of
add associativity, mul associativity, and left distributivity.

### Section 21: cipherx CBC encryption after decryption (1 theorem)

`cipherxCbcEncBlocks_decBlocks`: dual to the existing decrypt-after-encrypt
block-list theorem, under block cipher inverse/length/byte hypotheses.

## Deepening pass 2 inventory (file sections 22-24)

This pass added 35 theorems, 8 definitions and 1 structure, bringing the
file to 1094 theorems / 396 definitions / 9 structures. It edits no stdlib
source, does not touch `formal/XDesign.lean`, and contains no
`sorry`/`admit`/`native_decide`/custom axiom.

### Section 22: SHA-3/SHAKE general binary marshal/unmarshal roundtrip (28 theorems, 2 defs)

Defs: `sha3HashCanonicalM`, `sha3ShakeCanonicalM`.
Theorems:
`or_shiftLeft_add, shiftLeft_or_shiftLeft, shiftLeft_shiftLeft, or_recombine4, and255_idem, sha3MarshalState_getD0, sha3MarshalState_getD1, sha3MarshalState_getD2, sha3MarshalState_getD3, sha3MarshalState_getD4, sha3MarshalState_getD5, sha3MarshalState_getD6, sha3SliceFrom_marshalState, sha3ReadKind_marshalState, sha3ReadKind_marshalState_eq, sha3ReadLen_recombine, sha3ReadLen_marshalState, sha3ReadOffsetByte_marshalState, sha3HashCanonicalM_kind_lt, sha3HashCanonicalM_rate, sha3HashCanonicalM_size, sha3HashCanonicalM_rate_ne_zero, sha3HashUnmarshalM_marshalBinaryM, sha3ShakeCanonicalM_kind_lt, sha3ShakeCanonicalM_rate, sha3ShakeCanonicalM_rate_ne_zero, sha3ShakeUnmarshalM_marshalState, sha3ShakeUnmarshalM_marshalBinaryM`.

Key results: bit-level shift/OR recombination lemmas (`or_shiftLeft_add`,
`or_recombine4`), header `getD` projection for the 7-byte state header,
`sha3SliceFrom_marshalState`, big-endian kind/length/offset readback,
canonical-state predicates for SHA3-224/256/384/512 and SHAKE128/256, and
end-to-end marshal→unmarshal roundtrips for all canonical hash states and
SHAKE states (offset `≤ 255`, data length `< 2^32`). The model keeps the
source restrictions on unsupported kinds, nonminimal length encodings,
truncated data and nonzero hash offset byte.

### Section 23: Ed25519 abstract group scalar loop and verification algebra (4 theorems, 4 defs, 1 structure)

Defs: `ed25519BitsValFrom, ed25519BitsVal, ed25519GroupAccFrom, ed25519GroupAcc`; structure: `Ed25519GroupModel`.
Theorems: `ed25519SmulPeriod, ed25519VerifyEq, ed25519GroupAccFrom_smul, ed25519GroupAcc_smul`.

Key results: an abstract additive group with scalar-action laws has scalar
periodicity mod group order (`ed25519SmulPeriod`), the Ed25519 verification
equation `[S]B = [r]B + [k]([a]B)` from `S = (r + k a) mod n` and `[n]B = 0`
(`ed25519VerifyEq`), and the MSB-first double-and-add bit accumulator over
bits in `{0,1}` equals scalar multiplication by the folded bit value
(`ed25519GroupAcc_smul`). This is algebraic and abstract; the concrete
extended-coordinate `ed25519PointAddM` is not proved to inhabit this group.

### Section 24: RSA-OAEP DB parser and encode/decode recovery (3 theorems, 2 defs)

Defs: `rsaOaepSkipZeros, rsaOaepDecodeDB`.
Theorems: `rsaOaepSkipZeros_replicate_cons, rsaOaepDecodeDB_build, rsaOaepEncodeDecode`.

Key results: the DB parser skips the zero PS run, finds the `0x01`
separator, recovers the message, and rejects missing separators/other bytes
by returning `none`; `rsaOaepDecodeDB_build` inverts `rsaOaepBuildDB`; and
`rsaOaepEncodeDecode` combines the OAEP mask/unmask involution with the DB
parser to recover `msg` from `rsaOaepMask` output for byte-valid lHash,
message and seed and matching MGF mask lengths.

### Remaining gaps after pass 2

- Concrete SHA-3/SHAKE sponge/Permutation equivalence, full SHA-256/384/512
  and SHAKE HKDF/HMAC wiring in HPKE, and GCM/GHASH with nonzero H and AEAD
  tag verification remain unproved.
- PSS full encode/recovery loops and mask generation, full DER parser loops
  (RFC 8017 certificate/key structures), bigint modular exponentiation, and
  primality/key generation remain unproved; OAEP/PSS security is not claimed.
- Elliptic Jacobian group laws/associativity, affine scalar multiplication
  loop correctness, general Tonelli-Shanks, and compressed-unmarshal
  soundness remain unproved; elliptic field facts stay at value-level ring
  laws.
- Ed25519 concrete extended-coordinate group laws, on-curve preservation
  and full verify loop remain unproved; Section 23 is abstract-algebra only.
- AES key expansion/round-composition and MixColumns hypotheses remain
  conditional; DES/3DES, X25519 Montgomery ladder and side-channel/timing
  claims remain outside the model.

## Explicit unmodeled gaps

> Deepening pass 3 (sections 25-36) closes several items below; the
> authoritative pass-3 status is the "Deepening pass 3 inventory" and
> "Remaining gaps after pass 3" sections at the end of this ledger.

- **Cryptographic security assumptions are unproved:** collision/preimage
  resistance (SHA3/SHAKE), AES/GCM/ChaCha/SHA pseudorandomness, RSA/DSA/ECDSA
  hardness and unforgeability, X25519/Ed25519 Diffie-Hellman/signature
  security, HPKE AEAD/KEM security, and constant-time/timing side-channel
  freedom. Models establish algorithmic control-flow/constant/length/gate
  contracts only.
- **AES:** the concrete inverse S-box inversion and SubBytes roundtrip are now
  proved by kernel checking (`aesBuildInvSbox_sbox`,
  `aesSubBytes_actual_roundtrip`), and OFB/CFB/CTR/GCM chunk-loop
  length/byte/involution laws and the zero-hash-key GHASH block fold are
  added. Full AES key expansion/round-composition equivalence to the source
  loops, full GCM GHASH block arithmetic with nonzero H/tag verification,
  and random-nonce AEAD sealing remain unmodeled or conditional on existing
  gate/MixColumns hypotheses.
- **DES/3DES:** single-DES encrypt-after-decrypt and Triple-DES bit
  composition plus the block-wrapper roundtrip are now proved; the block
  wrapper returns bits so the stated roundtrip converts through
  `desBitsToBytes8`. Error records and mutability side effects remain
  unmodeled; key schedule equivalences are still algebraic models, not
  bit-level FIPS verification.
- **SHA3/SHAKE:** sponge security is not proved; right_encode is modeled in
  fixed SP800-185 order, marshal/read_offset range guards are modeled
  (offsets >255 are rejected, not truncated; hash byte 6 must be zero), and
  Section 22 adds general canonical-state marshal/unmarshal roundtrips.
- **RSA/DSA/ECDSA:** PKCS#1 v1.5 type-2 padding/unpadding roundtrip for
  arbitrary padding length >= 8, first-zero scan fuel monotonicity, OAEP
  mask byte closure, and block length/byte laws are now proved. Full
  Section 24 adds the OAEP DB parser and full OAEP scramble/unscramble
  message recovery; PSS encode/decode flows and salt/recovery loops, DER
  parser loops, hash/random generation, primality/key generation, and
  DSA/ECDSA algebraic verification remain unmodeled in this file (Crypto5
  Sections 12.4-12.6 cover algebraic DSA/ECDSA and DER sequence models); RSA
  verification `s < n` range gates are modeled, while verification theorems
  remain conditional on modular equations, not security reductions.
- **X25519/Ed25519:** value-level modular add/mul associativity,
  commutativity, distributivity, and reduction laws are proved for both
  X25519 and Ed25519 scalar fields; Crypto5 Section 12.7 adds the radix-2^16
  carry-pass value-preservation model, while the Montgomery ladder byte/limb
  algebra remains unmodeled; SHA-512 is abstract; Section 23 adds an abstract
  Ed25519 scalar-loop/verification model, but concrete extended-coordinate
  group laws and full verification remain unmodeled; negative-zero rejection
  is still modeled with the explicit pow-zero premise.
- **Elliptic:** generic and P-256/P-384/P-521 field modular add/mul
  associativity, commutativity, distributivity, and reduction-invariance laws
  are now proved via `ellipticAddModV`/`ellipticMulModV`. General
  Tonelli-Shanks branch, compressed unmarshal soundness beyond rejection
  gates, general Jacobian group laws, and the affine scalar multiplication
  loop remain unmodeled.
- **HPKE:** parametric real HMAC (ipad/opad) and HKDF extract/expand loop
  models with labeled extract/expand wrappers and length/byte theorems are
  now proved for an arbitrary hash function `H`; the concrete SHA-256/384/512
  and SHAKE hash computations, existing zero-output gate placeholders
  (`hpkeHkdfExtractM`/`hpkeHkdfExpandM` remain for prior gate theorems),
  ML-KEM/hybrid KEM encap/decap, and full suite context remain unmodeled or
  abstract.
- **cipherx:** block-list CBC now has both decrypt-after-encrypt and
  encrypt-after-decrypt history theorems, and CTR chunk involution is added;
  the underlying block cipher remains abstract and reader/writer side effects
  are state-transition models.
- **FIPS/subtle:** hardware constant-time/timing model and FIPS self-test
  runtime logic are unmodeled; static default flags/callbacks only.


## Deepening pass 3 inventory (file sections 25-36)

### Section 25: Modular exponentiation correctness and DSA verification loop (32 theorems, 2 defs)
Theorems:
`c2_pow_congr, c2_mul_congr, c2_add_congr, c2_mod_mul_eq, rsaPowModGo_spec,
rsaPowMod_spec, rsaPowMod_pow_mod, rsaPowMod_zero, rsaPowMod_one,
rsaPowMod_mul_exp, rsaPowMod_exp_mul, one_mod_pow, c2_mul_one_mod,
rsaPowMod_period, rsaPowMod_mod_eq, dsaSearchInv_spec, dsaSearchInv_none,
dsaSearchInv_complete, dsaVerifyLoopM_eq_of_some, dsaVerifyLoopM_none,
dsaVerifyLoopM_sound, dsaVerifyLoopM_iff, c2_add_mod_q, c2_mul_mod_q,
c2_mul_mod_mod_eq, c2_add_mod_mod_eq, c2_add_mod_congr, c2_mul_mod_congr,
dsa_u_sum_congruence, rsaPowMod_y_pow, dsa_verify_product,
dsaVerifyLoopM_complete`.
Defs: `dsaSearchInv, dsaVerifyLoopM`.
Key results: square-and-multiply `rsaPowModGo` and `rsaPowMod` compute
`base^exp % mod` for `0 < mod`; exponent period reduction under
`g^q % mod = 1`; the concrete DSA verify loop searches the inverse of `s`
by bounded `List.range` scan, rejects zero/out-of-range `r,s`, and is proved
sound (`dsaVerifyLoopM_sound`) and complete
(`dsaVerifyLoopM_complete`) from the FIPS/DSA scalar congruence and
`y = g^x mod p` with `g^q = 1 mod p`.

### Section 26: Concrete DSA verification loop composition (included above)
The two namespace blocks of the pass are merged in the final file; the
scalar-congruence lemmas and `dsaVerifyLoopM_complete` are the composition
layer of Section 25.

### Section 27: RSA MGF1 and PSS encode/recovery model (25 theorems, 15 defs)
Theorems:
`BytesOk_take, BytesOk_drop, rsaBe32Bytes_length, rsaBe32Bytes_bytes,
rsaBe32Bytes_zero_0, rsaBe32Bytes_zero_3, rsaMgf1Blocks_nil,
rsaMgf1Blocks_succ, rsaMgf1Blocks_length, rsaMgf1Blocks_bytes,
rsaMgf1Blocks_getD, rsaMgf1WithLen_zero, rsaMgf1WithLen_length,
rsaMgf1WithLen_bytes, rsaMgf1WithLen_getD, rsaPssDbMake_length,
rsaPssDbMake_bytes, rsaPssMaskModel_length, rsaPssMaskedDbModel_length,
rsaPssEncodeEmModel_length, rsaPssEncodeEmModel_take_masked,
rsaPssEncodeEmModel_drop_hash, rsaPssDbFromMasked_encode,
rsaPssSaltOfDb_dbMake, rsaPssEncodeRecoverSalt`.
Defs: `rsaBe32Bytes, rsaMgf1Blocks, rsaMgf1WithLen, rsaPssDbMake,
rsaPssDbMaskedMake, rsaPssDbMasked, rsaPssDb, rsaPssDbFromMasked,
rsaPssTrailerByte, rsaPssEmOf, rsaPssMPrimeModel, rsaPssMaskModel,
rsaPssMaskedDbModel, rsaPssEncodeEmModel, rsaPssSaltOfDbModel`.
Key results: MGF1 block concatenation with 4-byte big-endian counter has
length `n*hLen`, byte closure and exact `getD` index formula; `rsaPssDbMake`
is `PS || 0x01 || salt` with length `emLen-hLen-1`; masked DB
`DB xor MGF1(H(mHash), emLen-hLen-1)` has the right length; taking the
masked DB and the hash field from `maskedDB ++ H(mHash) ++ 0xBC` and
unmasking recovers the original DB (`rsaPssDbFromMasked_encode`), and the
salt extracted at `emLen-sLen-hLen-1` is exactly the original salt
(`rsaPssEncodeRecoverSalt`).

### Section 28: Keccak-f sponge component and absorption/squeeze laws (20 theorems)
Theorems:
`sha3XorLanes_getD, sha3TailBlock_getD, sha3TailBase_of_lt,
sha3TailBase_of_eq, sha3TailBase_of_gt, sha3Absorb_of_lt_rate,
sha3Absorb_nil, sha3SqueezeGo_zero, sha3SqueezeGo_of_le_rate,
sha3SqueezeGo_succ_of_gt, sha3SqueezeGo_fuel_mono,
sha3SqueezeGo_fuel_mono_left, sha3Squeeze_first, sha3Squeeze_cons_block,
sha3Squeeze_empty, sha3Squeeze_zero_state_zero_len, sha3_256_empty_vector,
shake128_empty_vector, shake256_empty_vector, sha3_256_empty_length`.
Key results: explicit lane/byte `getD` laws for the absorb state and padded
tail block; when `|data| < rate`, absorption is the single padded-block
Keccak call; squeeze is independent of surplus fuel above
`remaining <= fuel*rate`; the first squeeze block returns
`sha3BlockOutput state length`, and `rate + rest` output decomposes as one
full block plus the squeezed state (`sha3Squeeze_cons_block`); kernel-checked
NIST empty-message vectors for SHA3-256, SHAKE128 and SHAKE256.

### Section 29: AES key-expansion schedule prefix and round-key extraction (12 theorems, 1 def)
Theorems:
`getD_map_and255, aesKeyExpandNext_getD_lt, aesKeyExpandGo_getD_lt,
aesExpandKey_16_roundKey_getD, aesRoundKeySlice_length,
aesRoundKeySlice_getD, aesRoundKeySlice_bytes, aesRoundKeySlice_zero_eq,
aesExpandKey_16_slice_zero_getD, aesEncryptRounds_succ,
aesDecryptRounds_succ, aesRoundKeySlice_length_of_schedule`.
Def: `aesRoundKeySlice`.
Key results: every expansion step preserves all earlier word bytes
(`aesKeyExpandNext_getD_lt` and `aesKeyExpandGo_getD_lt`), so the 16-byte
AES-128 key survives masked as the first round key
(`aesExpandKey_16_roundKey_getD`, `aesExpandKey_16_slice_zero_getD`);
round-key extraction is a 16-byte list with the expected `getD` and byte
closure; encryption/decryption round unfoldings are recorded. The existing
round-level inverse model `aesDecStep_P_encRound` and block theorem
`aesDecryptBlock_encryptBlock` remain the round-composition inverse laws,
conditional on the S-box inverse and `MixColumns` inverse hypotheses.

### Section 30: GHASH fold laws and GCM tag/AEAD layout (17 theorems, 3 defs)
Theorems:
`aesGcmGhashBlocksFrom_nil, aesGcmGhashBlocksFrom_cons,
aesGcmGhashBlocksFrom_append, aesGcmGhashBlocks_eq_from,
aesGcmGhashBlocks_append, aesGcmGhashBlocks_cons,
aesGcmGhashBlocks_snoc, aesGcmGhashBlocks_singleton,
aesGcmGhashBlocksFrom_snoc, aesGcmSealedLayout_length,
aesGcmSealedSplit_layout, aesGcmSealedSplit_fst_length,
aesGcmSealedSplit_snd_length, aesGcmSealedSplit_reassemble,
aesGcmSealedSplit_snd_of_layout, aesAeadOpenGate_layout_length,
aesAeadSealOpen_compatible`.
Defs: `aesGcmGhashBlocksFrom, aesGcmSealedLayout, aesGcmSealedSplit`.
Key results: GHASH is a left fold with monoid-style append/snoc/cons laws;
the GCM tag layout `ct || tag` splits at `length - tagSize` back to
`(ct, tag)`, split pieces reassemble to the sealed input, and opening a
`ct.length + tagSize` sealing with a 12..16-byte tag returns exactly
`ct.length`; seal and open gates agree on the same nonce/tag sizes.

### Section 31: HMAC/HKDF wiring at SHA-256 sizes (17 theorems, 8 defs)
Theorems:
`sha256BlockSizeM_eq, sha256DigestLenM_eq, getD_map_nat_of_lt,
hpkeHmacSha256With_length, hpkeHmacSha256Pad_length,
hpkeHmacSha256Pad_length_of_short, hpkeHmacSha256Pad_length_of_hashed,
hpkeHmacSha256Ipad_length, hpkeHmacSha256Opad_length,
hpkeHmacSha256Ipad_getD, hpkeHmacSha256Opad_getD,
hpkeHmacSha256_outer_inner, hkdfExtractSha256_length,
hkdfExpandSha256_max_output, hkdfExpandSha256_length,
hkdfExpandSha256_too_long, hkdfSha256_length`.
Defs: `sha256BlockSizeM, sha256DigestLenM, hpkeHmacSha256With,
hpkeHmacSha256Ipad, hpkeHmacSha256Opad, hkdfExtractSha256,
hkdfExpandSha256, hkdfSha256`.
Key results: with block size 64 and digest length 32, HMAC pad/ipad/opad
have length 64 and the exact XOR-`0x36`/`0x5C` byte formulas; HMAC output
has length 32; HKDF-Extract returns 32 bytes; HKDF-Expand returns exactly
the requested length whenever it is at most `255*32 = 8160`, and rejects
longer requests; the combined extract-then-expand `hkdfSha256` preserves
the output length.

### Section 32: X25519 field subtraction, pow/inversion loop semantics (23 theorems, 2 defs)
Theorems:
`x25519FeSubV_self_of_lt, x25519FeSubV_add_cancel,
x25519FeNegV_neg_of_lt, x25519FePowV_zero, x25519FePowV_succ,
x25519FeMulV_one_mod_right, x25519FePowV_one, x25519FePowV_lt,
x25519FePowV_one_base, nat_mul_mod_rearrange, x25519FePowV_mul,
x25519FePowV_add, x25519FePowV_pow, x25519FePowV_inv_of_fermat,
x25519InvExpAux_zero, x25519InvExpAux_succ, x25519InvExpAux_254,
x25519FePowV_two, x25519FePowV_sq, x25519FeMulV_left_comm,
x25519FeInvLoop_spec, x25519FeInvV_eq_pow, x25519FeInvV_correct`.
Defs: `x25519FePowV, x25519InvExpAux`.
Key results: reduced field subtraction cancels (`a - a = 0`,
`(a - b) + b = a mod p`), double negation is identity; modular
exponentiation satisfies add/mul/pow laws; `x25519InvExpAux 254 = p-2` is
kernel-checked (`decision` on the 254-step addition chain); the ref10
inversion loop is proved equal to `a^(p-2)` for all inputs
(`x25519FeInvLoop_spec`, `x25519FeInvV_eq_pow`), and under the Fermat
premise `a^(p-1) = 1` the loop result is a multiplicative inverse
(`x25519FeInvV_correct`).

### Section 33: X25519 Montgomery ladder state and loop model (6 theorems, 3 defs, 1 structure)
Theorems: `x25519LadderCSwapM_idem, x25519LadderCSwapM_bounds,
x25519LadderStepM_swap, x25519LadderStepM_bounds,
x25519LadderLoopM_bounds, x25519LadderStepM_bit_zero`.
Defs: `x25519LadderCSwapM, x25519LadderStepM, x25519LadderLoopM`.
Structure: `X25519LadderStateM`.
Key results: a differential-ladder state `(x1,x2,z2,x3,z3,swap)` with
RFC-style conditional swap, double-and-add step formulas, and a bit-list
loop; conditional swap is involutive on states; every field component of a
step and of an arbitrary bit-list loop stays below `p`; the step swap flag
is exactly `bit != 0`.

### Section 34: Ed25519 extended-coordinate scalar bit loop (8 theorems, 2 defs)
Theorems: `ed25519PointAddM_bounds, ed25519PointMultStepM_bounds,
ed25519ScalarLoopM_bounds, ed25519ScalarLoopM_single_zero,
ed25519ScalarLoopM_single_one, ed25519ScalarLoopM_replicate_zero,
ed25519PointIdentityM_bounds, ed25519ScalarLoopM_identity_bounds`.
Defs: `ed25519ScalarLoopM, ed25519DoubleLoopM`.
Key results: extended-coordinate addition and double-and-add step preserve
all four coordinate bounds; the scalar bit loop preserves bounds; one-bit
loops reduce exactly to doubling or doubling-plus-addition; an all-zero bit
list equals repeated doubling (`ed25519ScalarLoopM_replicate_zero`), and the
identity point is in bounds for `p > 1`.

### Section 35: Jacobian self-addition and Tonelli-Shanks search model (8 theorems, 1 def)
Theorems: `ellipticJacAddM_inf_inf, ellipticJacAddM_self,
ellipticJacDoubleM_bounds, ellipticJacAddM_bounds,
ellipticSqrtScan_sound, ellipticSqrtScan_lt, ellipticSqrtScan_complete,
ellipticSqrtScan_none_iff`.
Def: `ellipticSqrtScan`.
Key results: Jacobian addition of infinity with infinity is infinity;
adding a finite point to itself equals the doubling formula
(`ellipticJacAddM_self`); doubled and added points keep coordinates below
`p`; a bounded square-root search is sound, returns a root below its bound,
is complete whenever a root exists below the bound, and is `none` exactly
when no value in `[0,bound)` squares to `a mod p`.

### Section 36: Generic scalar-multiplication and ECDSA group verification (7 theorems, 3 defs, 1 structure)
Theorems: `scalarLoopAcc_spec, scalarLoop_spec, scalarSmul_period,
ecdsa_add_mod_congr, ecdsa_mul_mod_congr, ecdsa_verify_scalar_congruence,
ecdsaGroupVerify_complete`.
Defs: `scalarLoopAcc, scalarLoop, bitsValFrom`.
Structure: `ScalarGroupModel`.
Key results: a generic additive group with scalar action computes the
binary scalar value on any `0/1` bit list (`scalarLoop_spec`); scalar
multiplication has period `n` when `n*P = 0`; scalar-congruence arithmetic
shows `u1 + u2*d` is congruent to `w*(z+r*d)` from `u1 = z*w`,
`u2 = r*w`; hence the ECDSA verification point
`[u1]B + [u2]([d]B)` equals `[k]B` for `k = w*(z+r*d)` when `[n]B = 0`
(`ecdsaGroupVerify_complete`).

## Remaining gaps after pass 3

- **AES:** the schedule prefix/round-key extraction laws and round
  unfoldings are proved, but full FIPS-197 key-schedule equivalence to the
  source loop and the unproved `MixColumns` inverse hypothesis remain. The
  round-level inverse still requires `aesInvMixColumns (aesMixColumns st) = st`
  for all 16-byte states.
- **Keccak/sponge:** only block-level absorption/squeeze laws and empty-input
  NIST vectors are proved; the streaming SHA3/SHAKE write/read state
  machine, arbitrary-message KAT equivalence, and sponge
  indifferentiability/security are not formalized.
- **GHASH/GCM:** the fold algebra and seal/open tag layout are proved, but
  the full 128-bit GF multiplication (`aesGf128MulM`) correctness,
  GHASH-based tag computation for nonzero `H`, and AEAD ciphertext/tag
  verification are not.
- **RSA PSS:** MGF1 and the encode/recover salt roundtrip are proved, but
  the source-level EMSA-PSS verify gates (top-bit clearing, `0xBC` trailer
  and `0x01` separator validation), key generation, primality, and RSA
  security are not modeled.
- **DSA/ECDSA:** the DSA bigint verification loop is proved sound and
  complete from explicit modular equations; ECDSA verification is proved at
  the generic group level. Neither is connected to concrete bigint/curve
  point arithmetic, source-level hash truncation/DER loops, or security
  reductions; ECDSA has no concrete `P-256` instantiation.
- **X25519:** field subtraction, exponentiation, inversion-loop equality to
  `a^(p-2)` and ladder state bounds are proved; the Fermat premise
  `a^(p-1) = 1` is assumed rather than derived from primality, the ladder
  recurrence is not yet connected to the RFC 7748 scalar-multiplication
  output, and limb-level field operations/canonical final reduction remain
  unproved.
- **Ed25519:** extended-coordinate bounds and scalar bit-loop structural
  laws are proved; concrete group associativity/identity/commutativity for
  the extended formulas and the full verification equation remain open.
- **Jacobian/Tonelli-Shanks:** self-addition equals doubling and the generic
  bounded square-root scan is specified/proved; general Jacobian addition
  and doubling group laws for arbitrary points, and the `p % 4 = 3`
  exponent branch connection to the scan, remain open.
- **HMAC/HKDF:** SHA-256 is an abstract hash `H` with a 32-byte length
  contract in this core-only file; concrete SHA-256 compression is in
  `StdlibCrypto.lean`, not imported here, and no RFC 4231/5869 KAT is proved.
- **Security and side channels:** all results are functional, algebraic,
  length/bounds or control-flow laws. There are no confidentiality,
  unforgeability, collision-resistance, IND-CCA, or constant-time proofs.
