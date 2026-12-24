# X Stdlib Crypto and Checksums — Lean 4 Proof Ledger

This ledger records the machine-checked Lean 4 models and proofs for the pure
CHECKSUM/CRYPTO algorithms added in `formal/XDesign/StdlibCrypto.lean`
(namespace `XDesign.Stdlib.Crypto`). It follows the same contract-oriented
style as `formal/StdlibProofs.md`: each Lean theorem is a model of an X
source function or invariant, with explicit assumptions and honest gaps.

## Build and verification status

- Toolchain: Lean 4.37.1 (core library only, no Mathlib).
- File: `formal/XDesign/StdlibCrypto.lean`, 189 public named theorems at the original round, now **214** (see section 9; plus 5 private helper theorems).
- Imports only `XDesign.StdlibChecksum` (to relate IEEE CRC-32 to the existing
  bitwise checksum model); no existing file was edited, and `XDesign.lean` was
  not edited.
- Target build command:

```
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake build XDesign.StdlibCrypto
```

Observed result: `Build completed successfully (6 jobs).`

- Source scan: no `sorry`, no `admit`, no `axiom` declaration. All 171
  first-round theorems were checked with `#print axioms` (temporary checker
  removed):
  - 121 depend on `[propext, Classical.choice, Quot.sound]`
  - 39 depend on `[propext, Classical.choice]`
  - 3 depend on `[propext]`
  - 8 are axiom-free (`fnvPrime128_def`, `fnvOffset64_signed`,
    `fnvOffset128_def`, `adlerLoopP_range`, `sha256Init_length`,
    `sha256K_length`, `sha512Init_length`, `sha512K_length`)
  - no `sorryAx`, no custom axiom, and no `bv_decide`/native-decide axiom is
    introduced.
- The 23 second-round theorems (ASN.1 Base-128 bounds/examples and
  constant-time byte select/copy laws) were checked with
  `lake env lean XDesign/StdlibCrypto.lean` (exit 0); no `sorry`, `admit`,
  `native_decide`, or custom axioms are present.

## Source correspondence and contracts

### 1. CRC-32 and CRC-64 — `crc32.x`, `crc64.x`

X source: `stdlib/core/data/crc32.x` (`crc32_checksum`,
`crc32_checksum_ieee`, `crc32_koopman_update`, `crc32_update`,
`crc32_make_table`, `crc32_new*`) and `stdlib/core/data/crc64.x`
(`crc64_poly`, `crc64_update_with_poly`, `crc64_checksum`, `crc64_update`,
`crc64_checksum_poly`, `crc64_update_poly`, `crc64_new*`).

Lean model:
- `crcBitP`, `crcBitsP`, `crcByteP`, `crcLoopP`, `crcFull` are the reflected
  bit-at-a-time CRC recurrence parameterized by width and polynomial, matching
  the update equation used by `crc32_update`/`crc64_update` (previous value is
  XORed with the all-ones mask, fed through the message bytes, then XORed with
  the mask again). `crc32p`/`crc64p` are the checksum entry points;
  `crc32Update`/`crc64Update` are the incremental update models.
- The CRC-32 bridge proves the bit-minus-32 recurrence `crcBitsP 32 POLY32`
  is equal to the existing `XDesign.Stdlib.Checksum.crcBits` model, and
  `crc32_ieee_checksum_eq` relates `crc32p`/`crcUpdateP` to
  `Checksum.crc32`/`crc32_update`.

Main contracts proved:
- Width bounds: `crcBitP_lt`, `crcBitsP_lt`, `crcByteP_lt`, `crcLoopP_lt`,
  `crc32p_lt`, `crc64p_lt`.
- Append / incremental laws: `crcLoopP_append`, `crcFull_append_update`,
  `crc32p_update_append`, `crc64p_update_append` (the update of a checksum with
  a suffix equals the checksum of the concatenated input), plus empty-input
  identity laws `crcUpdateP_nil`, `crc32p_nil`, `crc64p_nil`.
- Standard check vectors (`"123456789"`): IEEE CRC-32 `0xcbf43926`, CRC-32C
  Castagnoli `0xe3069283`, CRC-32 Koopman `0x2d3dd0ae`, CRC-64 ISO
  `0xb90956c775a41001`, CRC-64 ECMA `0x995dc9bbdf1939fa`.
- Bridge to `StdlibChecksum`: `crcBitsP_ieee_eq`, `crcLoopP_ieee_eq`,
  `crc32_ieee_checksum_eq`, `crc32_ieee_checksum_vector`.

Assumptions/gaps:
- X's table-generation and table-lookup paths remain unproved; the model is
  the mathematically equivalent bitwise recurrence, not the 256-entry table
  loop.
- Only the three CRC-32 polynomials and the two CRC-64 polynomials are
  instantiated with vectors; the parametrized lemmas cover arbitrary width and
  polynomial bits satisfying the model's shift step.
- X `integer` signed representations and error records for invalid table
  selectors are not modelled.

### 2. Adler-32 — `adler32.x`

X source: `stdlib/core/data/adler32.x` (`adler32_checksum`, `adler32_new`).

Lean model: `adlerLoopP` accumulates bytes with modulus `65521`; `sumList` and
`weightedSum` give the closed form.

Main contracts proved:
- Range invariant: `adlerLoopP_range` (both accumulators stay below `65521`).
- Closed form: `adlerLoopP_fst` and `adlerLoopP_snd` prove, under
  `a < 65521`, `b < 65521`, that the low accumulator is
  `(a + sum(bytes)) % 65521` and the high accumulator is
  `(b + n*a + weighted sum of bytes) % 65521`.
- Congruence helpers: `mod_add_congr`, `mod_mul_congr_left`.
- Entry point closed form: `adler32p_closed`; vectors `adler32p_abc`
  (`0x024d0127`) and `adler32p_123456789` (`0x091e01de`).

Assumptions/gaps: the input accumulator hypotheses are explicit in the closed
forms; negative/overflowing `integer` inputs are not modelled.

### 3. FNV-1 and FNV-1a (32/64/128) — `fnv.x`

X source: `stdlib/core/data/fnv.x` (`fnv_write`, `fnv_mul_128`,
`fnv_write_128`, `fnv_hash32*`, `fnv_hash64*`, `fnv_hash128*`).

Lean model: `fnvStepA` (FNV-1a: multiply then XOR), `fnvStep1` (FNV-1:
XOR then multiply), parameterized by width, prime, offset and mask; concrete
instances `fnv1a32`, `fnv132`, `fnv1a64`, `fnv164`, `fnv1a128`, `fnv1128`.
FNV-128 is modelled directly over `Nat` modulo `2^128`; constants are
connected to their decimal/limb definitions by `fnvPrime128_def`,
`fnvOffset128_def`, and `fnvOffset64_signed`.

Main contracts proved:
- Append laws for all six variants (`fnv1a32_append`, `fnv132_append`,
  `fnv1a64_append`, `fnv164_append`, `fnv1a128_append`, `fnv1128_append`).
- Range preservation: `fnvStepA_lt`, `and255_lt`, `fnvStep1_lt`.
- Multiplicative cancellation modulo a power of two:
  `coprime_two_pow_of_odd`, `add_mod_eq_left`, `mul_mod_cancel`.
- Step and fold injectivity (the FNV step is a permutation of the state
  space): `fnvStepA_inj`, `fnvStep1_inj`, `fnvFold_inj`, and per-variant
  `*_fold_inj` theorems.
- Standard vectors for empty input, `"a"`, and `"123456789"` for all six
  variants (e.g. `fnv1a32_123456789`, `fnv164_123456789`,
  `fnv1a128_123456789`).

Assumptions/gaps:
- `fnv_mul_128`'s split-limb implementation is **not** modelled; the proof
  works with the high-level `Nat` multiplication modulo `2^128`. An
  implementation-refinement proof from limbs to the `Nat` model remains open.
- X `integer` signed bit-pattern conventions are represented by nonnegative
  residues; `fnvOffset64_signed` records the signed `FNV_OFFSET_64` constant
  relation only.

### 4. SHA-256 and SHA-512 — `crypto.x`

X source: `stdlib/ext/crypto/crypto.x` (`crypto_sha256_initial`,
`crypto_sha256_constants`, `crypto_sha512_initial`,
`crypto_sha512_constants`, `crypto_sha256_with_initial`,
`crypto_sha512_with_initial`, `crypto_sha256`, `crypto_sha512`,
`crypto_read_u32_be`, `crypto_read_u64_be`).

Lean model:
- Exact 32-bit and 64-bit SHA-256 / SHA-512 compression functions:
  message schedule (`sha256ScheduleStep`/`buildSchedule256`, SHA-512
  counterparts), rounds (`sha256Round`/`sha256Rounds`, `sha512Round`/
  `sha512Rounds`), compression (`compress256`, `compress512`), block reading
  (`readBlock256`, `readBlock512`), and Merkle-Damgård block processing
  (`processBlocks256`, `processBlocks512`).
- Padding (`pad256`, `pad512`) mirrors the X padding loop (append `0x80`,
  zero padding, 64-bit/128-bit big-endian bit length).
- Entry points `sha256`, `sha512` feed all blocks through `processBlocks*`.

Main contracts proved:
- Schedule/block/compression length lemmas: `buildSchedule256_length`,
  `compress256_length`, `processBlocks256_length`, `buildSchedule512_length`,
  `compress512_length`, `processBlocks512_length`.
- Padding length and content laws: `pad256_length_formula` (total padded
  length is `64 * ((n + 72) / 64)` as a multiple of 64),
  `pad256_length_mod`, `pad256_length_ge`, `pad256_length_le`,
  `pad256_prefix`; analogous `pad512_length_formula/mod/ge/le` for 128-byte
  blocks.
- Digest length: `sha256_length` and `sha512_length` (via `flatMap4_length`,
  `flatMap8_length`, and initial/constant length lemmas).
- Standard vectors: `sha256_empty`, `sha256_abc`, `sha512_empty`,
  `sha512_abc`, checked by kernel reduction (`decide`).

Assumptions/gaps:
- No cryptographic security/collision-resistance statement is attempted (it
  would be false/unprovable unconditionally in this setting).
- The SHA round function itself is not proved invertible, and the full
  compression permutation's injectivity is not proved; the proofs establish
  the functional model, padding/block-length laws, and standard vectors.
- Only SHA-256 and SHA-512 are modelled; SHA-1, SHA-224/384, truncated
  variants, MD5, HMAC, HKDF, PBKDF2, and SHA-3/Keccak are not.
- Messages are `List Nat` byte lists; the `n < 2^61` guard/overflow error
  paths of the X bit-length encoding are not formalized.

### 5. RC4 KSA/PRGA and keystream XOR — `rc4.x`

X source: `stdlib/ext/crypto/rc4.x` (`rc4_init_state`, `rc4_reset`,
`rc4_xor_key_stream`).

Lean model:
- `swapAt` swaps two indices of a 256-byte state; `IsPerm256` records length
  256, `Nodup`, and range `< 256`.
- `ksaFrom`/`ksa` model the key-scheduling loop; `prgaStep`/`prga` model the
  PRGA loop; `prgaInv` is the explicit one-step inverse;
  `rc4Keystream`/`rc4Xor` model keystream generation and XORing.

Main contracts proved:
- S-box/permutation invariants: `swapAt_length`, `swapAt_getD_i`,
  `swapAt_getD_j`, `swapAt_getD_other`, `swapAt_getElem`, `swapAt_swapAt`,
  `swapAt_self`, `swapAt_nodup`, `swapAt_isPerm`, `range256_isPerm`,
  `ksaFrom_isPerm`, `ksa_isPerm`, `prgaStep_isPerm`, `prgaStep_k_lt`,
  `prgaStep_i_lt`, `prgaStep_j_lt`.
- PRGA step invertibility: `prgaStep_inv` (`prgaInv` recovers `(s, i, j)`).
- Stream/keystream lengths and XOR round-trip: `prga_length`,
  `xorBytes_length`, `xorBytes_length_eq`, `xorBytes_involutive`,
  `rc4Xor_length`, `rc4Xor_involutive` (XORing the same keystream twice
  recovers the plaintext).
- Standard vectors: `rc4_key_vector` (key `"Key"`, plaintext `"Plaintext"` =>
  `bbf316e8d940af0ad3`) and `rc4_wiki_vector` (key `"Wiki"`, plaintext
  `"pedia"` => `1021bf0420`).

Assumptions/gaps: X's mutable cipher struct, key-length validation errors and
runtime byte buffers are not modelled; only the pure state machine and its
algebraic invariants are proved. Empty-key behavior is excluded by the
`key.length` divisor in KSA (the X API rejects invalid key sizes).

### 6. ChaCha20 quarter round, block and stream XOR — `chacha.x`

X source: `stdlib/ext/crypto/chacha.x` (`chacha_quarter_round`,
`chacha_block`, `chacha_xor`) with helpers in `crypto.x`
(`crypto_rotl32`, `crypto_read_u32_le`, `crypto_append_u32_le`).

Lean model:
- `qr` is the ChaCha quarter round on four `BitVec 32` words; `qrInv` its
  algebraic inverse; `qrState`, `doubleRound`, `rounds` model the 16-word
  state, 8 quarter-round double round and 10 double rounds.
- `chachaInitial`, `chachaBlockWords`, `wordToLE`, `chachaBlock` model the
  initial state (constants, 8 key words little-endian, counter, 3 nonce
  words), 10 double rounds plus feed-forward addition, and 64-byte
  serialization.
- `chachaKeystream`/`chachaKeystreamTake`/`chachaXor` model counter-mode
  keystream generation and input-length truncation.

Main contracts proved:
- Quarter-round invertibility: `rotr32_rotl32` (bit-level rotation inverse) and
  `qr_inv` (`qrInv (qr x y z w) = (x, y, z, w)`).
- State/length invariants: `qrState_length`, `doubleRound_length`,
  `rounds_length`, `wordToLE_length`, `flatMap_wordToLE_length`,
  `chachaInitial_length`, `chachaBlockWords_length`, `chachaBlock_length`,
  `chachaKeystream_length`, `chachaKeystreamTake_length`.
- Stream XOR round-trip: `chachaXor_length`, `chachaXor_involutive`.
- RFC 8439 block vector: `chacha_rfc8439_block` (key `0..31`, counter 1,
  nonce `000000090000004a00000000`, expected 64-byte block `10f1e7e4...`).

Assumptions/gaps:
- Poly1305, ChaCha20-Poly1305 AEAD, and the full X key/nonce `Result` error
  branches are not modelled.
- Counter wrap behavior beyond `Nat` incrementing (X masks with `& 0xffffffff`)
  is not separately proved; the block model takes a `Nat` counter.

### 7. ASN.1 DER length and TLV parsing — `asn1.x`

X source: `stdlib/ext/crypto/asn1.x` (`asn1_u8`, `asn1_parse_length`,
`asn1_append_length`, `asn1_parse_tlv`, `asn1_marshal_tlv`,
`asn1_parse_base128`).

Lean model:
- `asn1U8`, `parseLenBytes`, `parseLength` mirror `asn1_parse_length`
  including short form (`< 128`), long form count checks (`count = 0`,
  `count > 4`, truncation), and big-endian length accumulation.
- `encodeLength` mirrors `asn1_append_length` (1-byte `< 128`, `0x81` for
  `< 256`, `0x82` for `< 65536`).
- `parseBase128Aux`, `Asn1TLV`, `parseTLV` mirror `asn1_parse_tlv` and
  `asn1_parse_base128` (including the 5-octet base-128 tag fuel bound),
  `marshalTLV` mirrors `asn1_marshal_tlv` for one-octet tags.

Main contracts proved:
- Length encode/decode round-trip: `parseLength_encodeLength` for all lengths
  `< 65536` with arbitrary trailing bytes.
- Byte/length helpers: `and127_eq_self`, `and255_eq_self`,
  `parseLenBytes_one`, `parseLenBytes_two_pair`, `parseLenBytes_next`,
  `encodeLength_pos`, `asn1U8_append_right`, `parseLenBytes_shift`,
  `parseLength_shift` (offset-shift lemma used to parse the length field after
  the tag byte).
- TLV marshal/parse round-trip: `parseTLV_marshalTLV` for tags `< 256` with
  short-form low five bits (`tag &&& 31 ≠ 31`) and content length `< 65536`:
  parsing `marshalTLV tag content ++ rest` at offset 0 returns the same tag,
  class, compound flag, content, and `next = (marshalTLV tag content).length`.
- Length validation/rejection: `parseLength_none_of_offset_ge`,
  `parseLength_none_of_long_form` (count 0, count > 4, or truncated long
  form), `parseLength_some_bounds` (any successful parse satisfies
  `offset < next ≤ data.length`), `parseTLV_none_of_header_truncated`,
  `parseTLV_none_of_truncated_content`, plus concrete `by decide` rejection
  examples for truncated headers, truncated content, indefinite length,
  truncated long-form length, count 0, and count over 4.
- Second-round Base-128 high-tag parser facts: `parseBase128Aux_pos_ge`
  (out-of-range position returns none), `parseBase128Aux_bounds` (every
  successful parse satisfies `pos < next ∧ next ≤ pos + fuel ∧ next ≤
  data.length`), and concrete decode examples `parseBase128Aux_128_example`,
  `parseBase128Aux_16384_example`, and `parseTLV_high_tag_example`
  (`tag = 128` encoded by `[31, 129, 0]`).

Assumptions/gaps:
- Only short-form tags are proved for `parseTLV_marshalTLV`; `parseBase128Aux`
  now has position/bounds safety and concrete high-tag examples, but no
  general Base-128 encoder/decode round-trip or high-tag `marshalTLV`
  round-trip is proved.
- X's parser accepts non-minimal BER long-form lengths; this model matches
  that behavior and does not prove strict DER canonical-length rejection.
- `encodeLength` covers only lengths `< 65536` (matching X's
  `asn1_append_length` branches); larger lengths wrap/truncate in X and are
  not modelled here.
- `asn1_parse_integer`, `asn1_parse_oid`, `asn1_parse_bit_string`,
  `asn1_marshal_integer`, `asn1_marshal_oid`, `asn1_marshal_boolean`,
  `asn1_marshal_sequence`, OID/base-128 number encoders, and structural error
  records are not modelled.

### 8. Constant-time byte equality — `crypto.x` (`subtle.x`)

X source: `stdlib/ext/crypto/crypto.x` (`crypto_constant_time_equal`) and
`stdlib/ext/crypto/subtle.x` (`subtle_with_data_independent_timing`).

Lean model: `ctDiff` is the fold of `OR` over `(a[i] ^ b[i]) & 255`;
`ctEqual` returns true iff lengths match and `ctDiff = 0`.
Second-round model: `ctMask selector` (255 when `selector % 2 = 1`, else 0),
`ctSelectByte selector old src = old ^^^ ((old ^^^ src) &&& ctMask selector)`,
and `ctCopy selector destination source` (a length-checked `Option` zip of the
byte selector, mirroring the per-byte masked XOR copy loop).

Main contracts proved:
- `xor_eq_zero_iff'`, `and255_eq_self'`, `foldl_or_zero`,
  `byte_xor_zero_iff`, `zipWith_all_zero_iff` establish that a byte-XOR
  difference is zero exactly when byte values match.
- `ctDiff_eq_zero_iff` and `ctEqual_eq_true_iff`: for byte-valued lists,
  `ctEqual a b = true ↔ a = b`.
- Second-round select/copy facts: `ctMask_lt256`, `ctMask_odd`,
  `ctMask_even`, `xor_lt256`, `ctSelectByte_lt`,
  `ctSelectByte_odd` (odd selector outputs `src`),
  `ctSelectByte_even` (even selector outputs `old`), `ctSelectByte_self`,
  `zipWith_ctSelectByte_self/odd/even`, `map_ctSelectByte_self`,
  `ctCopy_self`, `ctCopy_selector_odd` (`some src`),
  `ctCopy_selector_even` (`some dest`), `ctCopy_length_some`,
  `ctCopy_length_none` (mismatched lengths return `none`).

Assumptions/gaps:
- `crypto_constant_time_less_or_equal`,
  `crypto_constant_time_integer_equal`, and `crypto_xor_bytes` (X
  result/error wrapper) are not modelled. The signed-mask arithmetic of those
  integer helpers is not proved; the select/copy model is stated for byte
  values (`< 256`) and selector parity, not full signed 64-bit masks.
- `subtle.x`'s `subtle_with_data_independent_timing` is simply a callback
  invocation; no compiler/hardware timing property is formalized.

## Honest coverage summary

Covered with machine-checked models and non-trivial theorems:
- CRC-32 (IEEE/Castagnoli/Koopman) and CRC-64 (ISO/ECMA), incremental append
  laws, range bounds, standard vectors, and IEEE bridge to `StdlibChecksum`.
- Adler-32 closed form and range invariant, standard vectors.
- FNV-1/FNV-1a 32/64/128 recurrences, append laws, injectivity, standard
  vectors (FNV-128 at the `Nat` modulo `2^128` specification level).
- SHA-256/SHA-512 exact padding/schedule/compression/block models, padding
  length laws, digest lengths, standard vectors.
- RC4 KSA permutation preservation, PRGA step inverse, stream/XOR lengths and
  involutive round-trip, standard vectors.
- ChaCha20 quarter-round invertibility, block/stream length laws, stream XOR
  round-trip, RFC 8439 block vector.
- ASN.1 length encode/decode round-trip `< 65536`, shift lemmas, TLV
  marshal/parse round-trip for short tags, parser rejection/bounds laws,
  Base-128 high-tag parser safety bounds and concrete decode examples.
- Constant-time byte equality exactness, byte select/copy laws
  (`ctSelectByte`/`ctCopy`).

Not covered (gaps):
- AES (S-box/GF arithmetic/key schedule/encrypt-decrypt block round-trip,
  CBC/CTR/OFB/CFB/GCM), DES/3DES.
- SHA-3/Keccak permutation/absorb/squeeze; SHA-1/MD5; HMAC/HKDF/PBKDF2.
- `hash.x` wrapper functions and `maphash.x` (seeded hashing/mutable state).
- FNV-128 limb-level `fnv_mul_128` implementation refinement; CRC table-driven
  implementation refinement; X runtime error records, mutable `Bytes`
  storage, and general `integer` signed overflow behavior.
- ASN.1 general high-tag encode/decode round-trip and high-tag TLV
  marshalling, strict DER canonicality checks, numeric integer/OID/bit-string
  marshalling, and content lengths `≥ 65536`.
- Constant-time less-equal/integer-equal, full signed-mask select/copy on
  arbitrary 64-bit integers, and subtle callback timing semantics.

## Theorem list by section (189 public theorems at the first two rounds; 25 more in section 9)

CRC: `xor_xor_self`, `crcBitP_lt`, `crcBitsP_lt`, `crcByteP_lt`,
`crcLoopP_lt`, `crcLoopP_append`, `crcFull_append_update`,
`crc32p_update_append`, `crc64p_update_append`, `crcUpdateP_nil`,
`crc32p_nil`, `crc64p_nil`, `crc32p_lt`, `crc64p_lt`,
`crc32_ieee_123456789`, `crc32_castagnoli_123456789`,
`crc32_koopman_123456789`, `crc64_iso_123456789`,
`crc64_ecma_123456789`, `crcBitsP_ieee_eq`, `crcLoopP_ieee_eq`,
`crc32_ieee_checksum_eq`, `crc32_ieee_checksum_vector`.

Adler-32: `adlerLoopP_range`, `adlerLoopP_fst`, `mod_add_congr`,
`mod_mul_congr_left`, `adlerLoopP_snd`, `adler32p_closed`, `adler32p_abc`,
`adler32p_123456789`.

FNV: `fnvPrime128_def`, `fnvOffset128_def`, `fnvOffset64_signed`,
`fnv1a32_append`, `fnv132_append`, `fnv1a64_append`, `fnv164_append`,
`fnv1a128_append`, `fnv1128_append`, `fnvStepA_lt`, `and255_lt`,
`fnvStep1_lt`, `coprime_two_pow_of_odd`, `add_mod_eq_left`,
`mul_mod_cancel`, `fnvStepA_inj`, `fnvStep1_inj`, `fnvFold_inj`,
`fnv1a32_fold_inj`, `fnv132_fold_inj`, `fnv1a64_fold_inj`,
`fnv164_fold_inj`, `fnv1a128_fold_inj`, `fnv1128_fold_inj`, all
`*_empty`/`*_a`/`*_123456789` vector theorems.

SHA-256/SHA-512: `buildSchedule256_length`, `pad256_length_formula`,
`pad256_length_mod`, `pad256_length_ge`, `pad256_length_le`,
`pad256_prefix`, `compress256_length`, `processBlocks256_length`,
`sha256Init_length`, `sha256K_length`, `flatMap4_length`, `sha256_length`,
`sha256_empty`, `sha256_abc`, `buildSchedule512_length`,
`pad512_length_formula`, `pad512_length_mod`, `pad512_length_ge`,
`pad512_length_le`, `compress512_length`, `processBlocks512_length`,
`sha512Init_length`, `sha512K_length`, `flatMap8_length`, `sha512_length`,
`sha512_empty`, `sha512_abc`.

RC4: `getD_eq_getElem`, `swapAt_length`, `getD_set`, `swapAt_getD_i`,
`swapAt_getD_j`, `swapAt_getD_other`, `swapAt_getElem`, `swapAt_swapAt`,
`swapAt_self`, `swapAt_nodup`, `swapAt_isPerm`, `range256_isPerm`,
`ksaFrom_isPerm`, `ksa_isPerm`, `prga_length`, `prgaStep_isPerm`,
`prgaStep_k_lt`, `prgaStep_i_lt`, `prgaStep_j_lt`, `prgaStep_inv`,
`xorBytes_length`, `xorBytes_length_eq`, `xorBytes_involutive`,
`rc4Xor_length`, `rc4Xor_involutive`, `rc4_key_vector`,
`rc4_wiki_vector`.

ChaCha20: `rotr32_rotl32`, `qr_inv`, `qrState_length`,
`doubleRound_length`, `rounds_length`, `wordToLE_length`,
`flatMap_wordToLE_length`, `chachaInitial_length`,
`chachaBlockWords_length`, `chachaBlock_length`,
`chachaKeystream_length`, `chachaKeystreamTake_length`,
`chachaXor_length`, `chachaXor_involutive`, `chacha_rfc8439_block`.

ASN.1 DER: `and127_eq_self`, `and255_eq_self`, `parseLenBytes_one`,
`parseLenBytes_two_pair`, `parseLength_encodeLength`,
`parseLenBytes_next`, `encodeLength_pos`, `asn1U8_append_right`,
`parseLenBytes_shift`, `parseLength_shift`, `parseTLV_marshalTLV`,
`parseLength_none_of_offset_ge`, `parseLength_none_of_long_form`,
`parseLength_some_bounds`, `parseTLV_none_of_header_truncated`,
`parseTLV_none_of_truncated_content`, `parseTLV_header_truncated_example`,
`parseTLV_content_truncated_example`, `parseTLV_indefinite_length_example`,
`parseTLV_long_form_truncated_example`, `parseLength_count_zero_example`,
`parseLength_count_over_four_example`.

Constant-time equality: `xor_eq_zero_iff'`, `and255_eq_self'`,
`foldl_or_zero`, `byte_xor_zero_iff`, `zipWith_all_zero_iff`,
`ctDiff_eq_zero_iff`, `ctEqual_eq_true_iff`.

Second-round additions (23): `parseBase128Aux_succ`,
`parseBase128Aux_pos_ge`, `parseBase128Aux_bounds`,
`parseBase128Aux_128_example`, `parseBase128Aux_16384_example`,
`parseTLV_high_tag_example`, `ctMask_lt256`, `ctMask_odd`, `ctMask_even`,
`xor_lt256`, `ctSelectByte_lt`, `ctSelectByte_odd`, `ctSelectByte_even`,
`ctSelectByte_self`, `zipWith_ctSelectByte_self`,
`zipWith_ctSelectByte_odd`, `zipWith_ctSelectByte_even`,
`map_ctSelectByte_self`, `ctCopy_self`, `ctCopy_selector_odd`,
`ctCopy_selector_even`, `ctCopy_length_some`, `ctCopy_length_none`.

---

## 9. Deepening round: Base-128 value/encode, TLV next bounds, OID/bit-string, constant-time signed laws

`StdlibCrypto.lean` now contains **214 theorem declarations** (up from 189;
+25). All additions compile with `lake env lean XDesign/StdlibCrypto.lean`
(exit 0) using Lean core only; no `sorry`/`admit`/custom axioms.

New definitions: `b128Groups` (low-group-first base-128 groups of a number),
`b128Val`, `b128FoldBE`, `b128Mark`, `base128Encode`, `b128Decode`,
`oidFirst`, `bitStringAt`, `derIntContent`, `ctMaskSigned`.

Theorems added (25):
- Base-128 (`asn1.x`): `b128Groups_lt128`, `b128Val_groups`, `m_lt_128_succ`,
  `b128Val_groups_succ`, `b128FoldBE_append`, `b128FoldBE_reverse`,
  `base128Encode_zero`, `and127_of_lt128`, `b128_and127_marked`,
  `b128Mark_lt256`, `base128Encode_bytes`, `base128Encode_examples`,
  `b128DecodeMark_eq`, `b128Decode_base128Encode` (round-trip
  `base128Decode (base128Encode n) = n`, with continuation-bit marking and the
  `n = 0 → [0]` special case).
- TLV bounds: `parseTLV_next_bounds` (any successful TLV parse has
  `offset < next ≤ data.length`).
- OID first byte (`asn1.x:212`): `oidFirst_sections`, `oidFirst_examples`
  (`< 40 → (0,b)`, `< 80 → (1,b−40)`, else `(2,b−80)`).
- Bit-string bit access (`asn1.x:269`): `bitStringAt_out`, `bitStringAt_oob`,
  `bitStringAt_byte_examples` (out-of-range bit length or byte index gives 0;
  concrete single-bit reads).
- DER integer content: `derIntContent_msb`, `derIntContent_neg_content`.
- Constant-time signed byte laws: `ctMaskSigned_eq_neg`,
  `ctSelectByte_mask_choice` (byte XOR selection equals the
  parity-dependent choice of source/destination), `ctMask_low8` (low 8 bits
  of the signed mask equal `ctMask`).

Honest remaining gaps:
- Base-128: the general `parseBase128Aux` decode-completeness theorem (decoder
  consumes exactly the marked byte list and returns `b128Val`) is not proved
  for all marked lists; only the encoder/decoder round-trip of the rewrite-free
  `b128Decode` fold is proved, plus bounds on `parseBase128Aux`. General
  high-tag `marshalTLV`/`parseTLV` round-trip, `asn1_parse_integer` full
  sign-stripping loop, full `asn1_marshal_integer` negative encoding,
  `asn1_marshal_oid` multi-component encoding, and `asn1_bit_string_right_align`
  shifts are not modeled.
- `oidFirst` covers the first two OID ids only; subsequent base-128 subids and
  truncation errors are not modeled.
- Constant-time: `ctCopy` parity theorem over zip lists and signed 64-bit
  mask select (`crypto_constant_time_less_or_equal`) remain unmodeled;
  `derIntContent` only models the MSB-prefix rule of non-negative marshalling.
