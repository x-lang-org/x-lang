# X Stdlib Formal Proofs (Lean 4.37.1)

This document records the machine-checked Lean 4 models and proofs for key pure
algorithms in X's standard library, written under `formal/XDesign/Stdlib*.lean`.
It follows the Rattle-style framing: each Lean theorem is a functional
spec/contract matched to an X source function, with explicit assumptions and
honest gaps.

All files build with Lean 4.37.1 / Lake (core standard library only, no Mathlib).
The first-round targets can be checked individually with:

```
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake build XDesign.StdlibErrors XDesign.StdlibUtf8 XDesign.StdlibBase64 \
  XDesign.StdlibHex XDesign.StdlibSort XDesign.StdlibBits XDesign.StdlibBigint \
  XDesign.StdlibChecksum XDesign.StdlibBinary
```

The full integrated build is `cd formal && lake build` (see `formal/README.md`).

This document is the first-round proof ledger (nine core modules). It has been
extended by later proof rounds whose per-module ledgers are
`ProofLedgerStrings.md`, `ProofLedgerFormats.md`, `ProofLedgerSerialization.md`,
`ProofLedgerNumerics.md`, `ProofLedgerCollections.md`, `ProofLedgerCrypto.md`,
`ProofLedgerNetPath.md`, plus the later-round `ProofLedger*.md` files listed in
`formal/README.md` (130 `ProofLedger*.md` in total; among the newest are `ProofLedgerCompatZigMoreM.md`, `ProofLedgerCryptoMoreC.md`, `ProofLedgerCompatGoMoreL.md`, `ProofLedgerCompatGoMoreK.md`, `ProofLedgerCompatGoMoreJ.md`, `ProofLedgerCompatGoMoreI.md`, `ProofLedgerCoreAlgMoreD.md`, `ProofLedgerCompatGoMoreH.md`, `ProofLedgerCoreTextMoreC.md`, `ProofLedgerPlatformMoreC.md`, `ProofLedgerNetHTTPMoreF.md`, `ProofLedgerCompatRustMoreF.md`, `ProofLedgerArchMoreG.md`, `ProofLedgerCompatGoMoreG.md`, the Stage1 XIR well-formedness/rendering model `ProofLedgerStage1XIR.md` and the deepening ledgers `ProofLedgerBytesMore.md`, `ProofLedgerFormatParseMore.md`, `ProofLedgerBigintMore.md`, `ProofLedgerIOFSMore.md`, `ProofLedgerListMapMore.md`, `ProofLedgerProcessTimeMore.md`, `ProofLedgerStringsUnicodeMore.md`, `ProofLedgerPathMore.md`, alongside `ProofLedgerBytes.md`, `ProofLedgerTesting.md` and `ProofLedgerOS.md` for the stage0 closure helpers). The current full `lake build`
snapshot recorded in `formal/README.md` is 301 jobs and 26,733 theorem declarations
overall (26,587 in `Stdlib*.lean`), with 138 `Stdlib*.lean` files (after the
wave-7 deepening pass: HTTP2, Crypto2/Crypto5, PlatformFS, Compression/IO2,
Data2/Text2/Net2/Net2b, Math2/Strings/Formats/Serialization/Numerics/Crypto/NetPath,
CompatGo2/CompatRust2, CompatLang/PlatformNetSync/ExtMop/Zig*, Image/DebugFormats,
and Base64/Base32/Ascii85 notes, plus the UnicodeData16, Floattext, MathFloat,
CString and Channel modules). The first-round
deepening added 234 theorem declarations to six first-round files (Bits +43,
Base64 +46, Checksum +61, Binary +32, Utf8 +16, Bigint +36), and later waves
deepened Compression, Image, DebugFormats, Net2/Net2b, TLS, QUIC, HTTP2, the
compatibility/platform groups, and Crypto2/Crypto3/Crypto5. The verified
`lake build` checks everything together and the proof files contain no `sorry`,
`admit`, `native_decide`, or custom `axiom` declaration. `lakefile.toml` was not
modified; `XDesign.lean` imports all `Stdlib*` and `Lang*` modules so a full
`lake build` checks everything together.

Axiom dependencies were checked with `#print axioms` (temporary checker removed
after running). Results use only Lean's standard logical axioms
`propext`, `Classical.choice`, `Quot.sound`; several theorems are axiom-free.
No axiom of choice/classical reasoning is used to manufacture any statement;
these axioms arise from Lean core library lemmas (`omega`, `decide`, list
lemmas, `BitVec`, `Int`/`Nat` arithmetic). Representative output is listed at
the end.

---

## 1. Errors / Option / Result combinators — `XDesign/StdlibErrors.lean`

X source: `stdlib/core/lang/errors.x` (`errors.new`, `ErrorKind`, and the
`option_*` / `result_*` combinators, including `is_ok`, `is_error`,
`value_or`, `map`, `map_error`, `and_then`, `map_or`, `ok`, `err`, `is_kind`,
`option_is_some`, `option_or`, `option_is_none`).

Lean correspondence:
- `Result α ε` (inductive `ok` / `error`) models X's `Result`.
- `ErrorKind` reproduces the 12 X error kinds in source order;
  `kindCode : ErrorKind → Int` is the numeric code range `0..11` used by
  serialization, and `kindFromCode : Int → ErrorKind` is its decoder
  (unknown codes map to `.other`).
- `Error`, `errors_new`, `is_kind` model the error record and kind query.
- `option_*` and `result_*` definitions follow the X combinator bodies.

Main contracts proved:
- `kindFromCode_kindCode` (`∀ k, kindFromCode (kindCode k) = k`),
  `kindFromCode_kindCode_inj`, `kindCode_kindFromCode` (inverse on codes
  `0..11`), `kindFromCode_other`.
- Option functor/monad laws: `option_is_none_eq_not`, `option_is_none_iff`,
  `option_map_id`, `option_map_comp`, `option_and_then_assoc`,
  `option_else_some/none`, `option_or_some/none`.
- Result laws: `is_error_eq_not_is_ok`, `value_or_ok/error`,
  `result_map_id`, `result_map_comp`, `result_map_apply_ok/error`,
  `result_map_error_apply_ok/error`, `result_and_then_ok/error/assoc`,
  `result_map_or_ok/error`, `result_ok/err`, `result_ok_isSome_iff_is_ok`,
  `is_kind_iff`.

Assumptions/gaps: `Error.message` is arbitrary `String` and not interpreted;
`errors_new` code assignment follows the `code : Int := 0` default; X's
`Result` runtime representation is not modelled (only the algebraic type).

---

## 2. Strict UTF-8 validation and scalar encoding — `XDesign/StdlibUtf8.lean`

X source: `stdlib/core/text/utf8.x` (`utf8_is_continuation`,
`utf8_validation_error_offset`, `utf8_is_valid`, `utf8_decode_scalar`,
`utf8_encoded_length`, `utf8_is_valid_scalar`, `utf8_encode_scalar`).

Lean model:
- Bytes are `Nat`; `IsByte b := b < 256`; `isCont b` is `128 ≤ b ≤ 191`.
- `ValidScalar c := c ≤ 0x10FFFF ∧ ¬ (0xD800 ≤ c ∧ c ≤ 0xDFFF)` mirrors
  `utf8_is_valid_scalar`.
- `encodeScalar c` gives the canonical 1/2/3/4-byte UTF-8 encoding (explicit
  byte equations; X delegates encoding to string-builder `append_char`, whose
  runtime behavior is canonical UTF-8).
- `decodeOne` mirrors `utf8_decode_scalar` branch for branch, including lead
  ranges (`194..223`, `224`, `225..236`/`238..239`, `237`, `240`,
  `241..243`, `244`) and arithmetic decode formulas.
- `validUTF8` mirrors `utf8_validation_error_offset` with offset erasure:
  `validUTF8 bs = true` iff the X validator would return `-1`.
- `DecodesAll bs cs` is the inductive relation expressing "parse `bs` via
  `decodeOne` into the scalar list `cs`".
- `decodeAllFuel`/`decodeAll` are the fuel-bounded strict whole-buffer decoder
  (`utf8_decode_all`); `encodeScalars cs` is `cs.flatMap encodeScalar`;
  `scalarCount?` returns `some cs.length` when strict decoding succeeds and
  `none` on invalid input; `byteLength` sums `encodedLength` over a scalar
  list (`utf8_byte_length`).

Main contracts proved:
- Encoder/decoder inverse: `decodeOne_encodeScalar` (valid scalar + rest),
  `decodeOne_sound` (any successful decode yields a valid scalar and
  `bs = encodeScalar c ++ rest`), `decodeOne_eq_some_iff` (exact iff).
- Encoder byte decompositions: `encodeScalar_one/two/three/four`,
  `encodeScalar_of_two_bytes`, `encodeScalar_of_three_bytes`,
  `encodeScalar_of_four_bytes`; length `encodedLength_encodeScalar`.
- Validator acceptance: `validUTF8_encodeScalar` (appending an encoded valid
  scalar preserves validity), `validUTF8_flatMap_append`, `validUTF8_flatMap`
  (any list of valid scalars encoded and concatenated is accepted).
- Whole-input contract: `validUTF8_iff_decodesAll` (`validUTF8 bs = true ↔
  ∃ cs, DecodesAll bs cs`), `decodesAll_valid` (each decoded scalar is
  `ValidScalar`), `decodesAll_unique` (decoded scalar list is unique),
  `validUTF8_step` and `validUTF8_cons_of_decode` (single-step soundness and
  completeness).
- Rejection theorems: `validUTF8_rejects_bad_lead` (`0x80..0xC1` leads),
  `validUTF8_rejects_high_lead` (`0xF5..0xFF`),
  `validUTF8_rejects_bad_continuation`, `validUTF8_rejects_overlong_224`,
  `validUTF8_rejects_surrogate` (`0xED A0..BF`),
  `validUTF8_rejects_overlong_240`, `validUTF8_rejects_above_max`
  (`0xF4 90..BF`). Concrete `by decide` examples at the end of the file.
- Whole-buffer decoding and encoding: `decodeAllFuel_sound`,
  `decodeAllFuel_complete`, `decodeAll_eq_some_iff` (`decodeAll bs = some cs ↔
  DecodesAll bs cs`), `decodesAll_length_le`, `decodeAll_encodeScalars`,
  `validUTF8_encodeScalars`, `encodeScalars_length`, `encodedLength_pos`,
  `encodeScalar_length_pos`.
- Scalar count and byte length: `scalarCount?_eq_some_iff` (`scalarCount? bs =
  some n ↔ ∃ cs, DecodesAll bs cs ∧ cs.length = n`),
  `scalarCount?_encodeScalars`, concrete `scalarCount?_concrete_ascii_latin_euro`
  and `scalarCount?_concrete_invalid`, `byteLength_append`,
  `byteLength_eq_encodeScalars_length`, `byteLength_le_four_mul`.

Assumptions/gaps:
- UTF-16 conversion functions (`utf8_to_utf16`, `utf8_from_utf16`,
  `utf8_utf16_encode_scalar`, LE encode/decode) are not modelled in
  `StdlibUtf8.lean`; UTF-16 codecs are proved separately in
  `StdlibStrings.lean` (see `ProofLedgerStrings.md`). Replacement-character
  policy (`utf8_to_valid_string`, `utf8_to_valid_bytes`) is still not modelled.
- `scalarCount?` models `utf8_scalar_count` extensionally through the strict
  decoder: valid input returns the scalar count, invalid input returns `none`
  instead of the source's `invalid_data` error; the internal width-scan loop is
  not separately modelled. String-builder append is not modelled.
- The validator model erases the error offset; the offset position returned
  by `utf8_validation_error_offset` is not part of the contract.
- X `Bytes` and strings are runtime objects; the model uses `List Nat` byte
  lists and assumes bytes are in `0..255` where noted.

---

## 3. Base64 — `XDesign/StdlibBase64.lean`

X source: `stdlib/core/encoding/base64.x` (`base64_encode_value`,
`base64_decode_value`, `base64_encode`, `base64_decode`,
`base64_encoded_length`, `base64_decoded_length`, padding/alphabet rules).

Lean model: `encVal`/`decVal` for standard and URL-safe alphabets with `-1`
invalid mapped to `none`; `encDigits` for a 24-bit triple; `encodeAux` over
3-byte groups with optional padding; `decodeAux` over 4-character groups and
the two-/three-character final groups with trailing-bit checks; `decode`
padded length multiple-of-4 rule, pad count, and unpadded remainder-1 rule;
`encodedLen`/`decodedLen`.

Main contracts proved:
- Alphabet round-trip and range: `decVal_encVal` (`decVal (encVal i u) u =
  some i` for `i < 64`), `encVal_lt_256`.
- 24-bit group value reconstruction: `digits_value`.
- Group decoder round-trip: `decodeAux_encDigits` (`decodeAux (encDigits t u)
  u = some [b3, b2, b1]` for each byte of `t < 2^24`) and its
  rest-preserving form `decodeAux_encDigits_rest`.
- Padding: `padCount_pair`, `padCount_one`, `padCount_eq_zero_no61`,
  `padCount_append_no61`, `padCount_le_two`, `padCount_encodeAux_le_length`,
  `encDigits_no61`, `encDigits_length`, `encVal_ne_61`.
- Final groups and arithmetic helpers: `decodeAux_single`, `decodeAux_two`,
  `encodeAux_single`, `encodeAux_two`, the true/false padding shape lemmas
  `encodeAux_single_true/false` and `encodeAux_two_true/false`,
  `take_strip_single_true`, `take_strip_two_true`, `decodeAux_strip_encodeAux`,
  plus the 24-bit byte division/modulo helper lemmas.
- Top-level round-trips: `decode_encodeAux_true`, `decode_encodeAux_false`,
  `decodeAux_encodeAux_false`, `encodeAux_true_length`,
  `encodeAux_false_length_mod`, `encodeAux_single_length`,
  `encodeAux_two_length`, `encodedLen_add_three`,
  `encodeAux_length_true_eq`, `encodeAux_length_false_eq` (both padded and
  unpadded modes, final 1/2-byte groups, and exact encoded length).

`base64x` extension (same file, namespace `Base64X`, 17 theorems):
- Arbitrary 64-byte alphabet model: `digitIndex` lookup with `digitIndex_lt`
  (index always in range) and `digitIndex_getD` (unique alphabet round-trips
  every alphabet byte to its index); `encodeDigits`, `encodeDigits_value`,
  `encodeDigits_indices_lt` (24-bit word reassembly and index bounds) and the
  four-way `decodeGroup_roundtrip` via `digitIndex` on `abc.getD`.
- Strict trailing-bit tails: `tail2` (`tail2_strict_rejects` for
  `v1 % 16 ≠ 0`, `tail2_strict_ok` otherwise) and `tail3`
  (`tail3_strict_rejects` for `v2 % 4 ≠ 0`, `tail3_strict_ok` otherwise).
- Newline skipping: `stripNewlines`, `stripNewlines_append` (homomorphism over
  append), `stripNewlines_length_le`, `stripNewlines_mem` (members are never
  CR/LF and do belong to the original input).
- Go length formulas: `base64x_encoded_len_padded/unpadded` agreeing with
  `encodedLen`, `decoded_group_mod8` and `base64x_decoded_len_padded/unpadded`
  agreeing with `decodedLen`.
  Gaps: the imperative `base64x_decode_quantum` fuel loop, `CorruptInputError`
  byte-offset sequences, and partial-output-before-error are covered by
  `test/stdlib/base64x_go_test.x` rather than a single Lean loop proof.

Assumptions/gaps (honest):
- `decodedLen` exactness for arbitrary input and a standalone decoder-success
  soundness characterization (beyond the round-trip/strip lemmas) are not
  proved. Error records/messages of `base64_decode` are represented only by
  `none`.
- Bitwise `<<`, `>>`, `|`, `&` on non-negative 24-bit chunk values are
  modelled by `/ 2^k` and `%`; equivalence with signed 64-bit X integers is
  assumed for the non-negative ranges used.

---

## 4. Hex — `XDesign/StdlibHex.lean`

X source: `stdlib/core/encoding/hex.x` (`hex_digit_code`, `hex_digit_value`,
`hex_encode`, `hex_decode`, `hex_encoded_length`, `hex_decoded_length`).

Lean model: `digitCode`/`digitValue`, `byteDigits` (two hex chars per byte),
`encodeAux` (list flat-map), `decodeAux` (pair loop), `decode` (odd-length
rejection then pair loop). `ByteList bs` records byte range `< 256`.

Main contracts proved:
- `digitValue_digitCode` (nibble round-trip for `v < 16`),
  `digitValue_lt_16`.
- `encodeAux_length` (encoding `n` bytes yields `2*n` chars),
  `byteDigits_length`, `encodeAux_cons`.
- `decode_encodeAux` (for lowercase OR uppercase flag: decoding
  `hex_encode bs` returns `some bs`) and `decodeAux_encodeAux`.
- Rejection: `decode_rejects_odd`, `decode_rejects_invalid` (invalid digit in
  a pair when total length is even), `decodeAux_some_valid`/`decode_some_valid`
  (any successfully decoded character has a valid digit value).

Assumptions/gaps:
- `decode` returns bytes as `List Nat`; `hex_decode`'s exact `Error` payloads
  are represented by `none`.
- `hex_append_encode`/`hex_append_decode` buffer-append functions are not
  modelled.
- The uppercase/lowercase distinction in the decoder is irrelevant to
  `digitValue`, which accepts both letter cases as in the X source.

---

## 5. Binary fixed-width integer encoding — `XDesign/StdlibBinary.lean`

X source: `stdlib/core/encoding/binary.x` (`binary_put_bytes`,
`binary_read_unsigned`, `binary_encode_u16/u32/u64/i8/i16/i32/i64`,
`binary_decode_u16/u32/u64/i8/i16/i32/i64`, `binary_bounds_ok`).

Lean model: `putLE`/`readLE` (little-endian byte loops), `putBE`/`readBE`
(big-endian), `putBytes`/`readBytes`, `toSigned w raw` for two's-complement
sign extension, `ByteOrder`; `boundsOk`/`readAt` for bounds-checked framed
reads; `varintEncode`/`varintDecodeAux`/`varintDecode` for unsigned LEB128;
`int64Pattern`/`putSigned64` for signed 64-bit two's-complement patterns;
`f32BitsBytes`/`f64BitsBytes` for float bit-payload transport.

Main contracts proved:
- Length: `putBytes_length` (`width` bytes emitted).
- Byte range: `putBytes_lt_256` (every encoded byte `< 256`, so the runtime
  `& 255` mask is vacuous on encoded output).
- Round-trip: `readLE_putLE` (`readLE (putLE v w) = v % 256^w`),
  `readLE_putLE_of_lt`, `readBE_putBE`, `readBE_putBE_of_lt`,
  `readBytes_putBytes_of_lt` (for any `v < 256^w` and either byte order,
  encode then decode recovers `v`).
- Signed decode range: `toSigned_i8_range`, `toSigned_i16_range`,
  `toSigned_i32_range`, `toSigned_i64_range`.
- Bounds and framing: `boundsOk_true_iff`, `readAt_short`,
  `readAt_append_putBytes` (bounds-checked field read at an offset in a larger
  buffer), `readLE_lt`, `readBE_lt`, `readBytes_lt`.
- Varints: `varintEncode_of_lt/ge`, `varintEncode_lt_256`,
  `varintEncode_length_le_pow_succ`, `varintEncode_length_le_10` (at most 10
  bytes below `2^64`), `varintDecodeAux_encode_63`, `varintDecodeAux_encode`,
  `varintDecode_encode` (round-trip below `2^64`), and concrete truncation /
  64-bit-overflow rejection (`varintDecode_nil`,
  `varintDecode_concrete_128`, `varintDecode_truncated`,
  `varintDecode_rejects_overflow_byte`).
- Signed 64-bit and float bit payloads: `int64Pattern_lt`,
  `toSigned_64_pattern`, `decode_i64_encode_i64`, `putSigned64_length`,
  `putSigned64_lt_256`; `f32BitsBytes_length`, `f64BitsBytes_length`,
  `f32BitsBytes_lt_256`, `f64BitsBytes_lt_256`, `read_f32BitsBytes`,
  `read_f64BitsBytes`.

Assumptions/gaps:
- Unsigned/range-error payloads are represented by `none`/propositions rather
  than X `Error` values; unsigned encoder range checks appear as hypotheses
  (`v < 256^w`) on value theorems.
- Float runtime conversions (`_runtime_binary_f32/f64_*`) remain opaque: only
  the 4/8-byte bit-payload transport and bounds are modelled; NaN payloads and
  signed-zero/float value semantics are not modelled.
- `binary_shift_right_logical` is not separately modelled; varints are
  modelled over unsigned `Nat` patterns below `2^64`, so negative X integer
  two's-complement inputs are only covered through their unsigned bit pattern.
  Signed 64-bit pattern round-trip is proved only within the signed range
  `[-2^63, 2^63-1]`; overflow outside it is not modelled.

---

## 6. Fixed-width bits and small integer helpers — `XDesign/StdlibBits.lean`

X source: `stdlib/core/math/bits.x` (`bits_rotate_left/right`,
`bits_rotate_left_u8/u16/u32`, `bits_rotate_right_u8/u16/u32`,
`bits_reverse_*`, `bits_mask`, `bits_is_power_of_two`,
`bits_div_ceil`, `bits_next_multiple_of`, `bits_midpoint`, `bits_abs_diff`,
`bits_is_multiple_of`); runtime implementations in
`compiler/lib/runtime_source.ml`.

Lean model: 64-bit rotations as `BitVec 64` (`rotateLeft64`,
`rotateRight64`); `mask` on `Int`; `isPowerOfTwo` on `Nat` for non-negative
values; `divCeil`, `nextMultipleOf`, `midpoint`, `absDiff`, `isMultipleOf`
on `Int` following the source branches.

Main contracts proved:
- Rotation semantics: `rotateLeft64_def`, `rotateRight64_def` (shift/or
  expansion matching the runtime `(x << r) | (x >> (64-r))` after reducing
  `r` modulo 64), `shiftRight64_full_zero`, `rotateLeft64_zero`,
  `rotateLeft64_64`, `rotateLeft64_mod`.
- Mask: `mask_le_zero`, `mask_ge_64`, `mask_63`,
  `mask_positive_lt_64`, `mask_eq_minus_one_or_nonneg`.
- Power-of-two: `isPowerOfTwo_zero`, `isPowerOfTwo_one`.
- Arithmetic helpers: `divCeil_ge` (positive divisor: `a ≤ b * ceil(a/b)`),
  `nextMultipleOf_is_multiple` (positive factor result divisible by factor),
  `absDiff_nonneg`, `isMultipleOf_zero_factor`.
- Popcount, width, leading/trailing zeros: `popcountWidth_le/mod/zero/one`,
  `countZerosWidth_add_popcount`, `countZerosWidth_le`, `bitWidthAux_le/zero/pos`,
  `leadingZerosWidth_le/zero/add_bitWidth/pos_of_ne_zero`, `ctzAux_le/zero/two_mul/odd`,
  `trailingZerosWidth_le/zero/odd`.
- Reversal: `reverseAux_add_r`, `reverseAux_lt_zero`,
  `reverseWidth_lt/zero/step/mod/high/involutive/involutive_mod`,
  `reverseU8_involutive`, `reverseU8_one`, `reverseU8_128`.
- Width-bounded rotations and explicit u8/u16/u32 ranges:
  `rotateLeftWidth_def/toNat/mod/add_w`, `rotateRightWidth_def/toNat/mod/add_w`,
  `rotateLeftU8_range`, `rotateLeftU16_range`, `rotateLeftU32_range`.

Assumptions/gaps:
- The source `stdlib/core/math/bits.x` was later rewritten to pure X 16-bit
  limb arithmetic (no `_runtime_bits_*` or `_runtime_math_wrapping_*`
  primitives) for self-hosting; this model predates that rewrite and models
  the equivalent bit-pattern contracts (rotation, mask, counts, reversal),
  not the limb implementation itself.  The pure-X implementation is
  differentially tested against the historical runtime primitives by
  `test/stdlib/bits_diff_test.x`.
- `bits_reverse_bits` is covered by `reverseWidth` (including involution on
  width-bounded values), and explicit u8/u16/u32 rotations/reversals are covered
  by the width models; `reverse_bytes` and the `first leading/trailing bit`
  builtins are not modelled.
- `isPowerOfTwo`/`midpoint` branch semantics on negative X integers and
  signed 64-bit overflow are not modelled; `isPowerOfTwo` is given a `Nat`
  model for non-negative values, and `midpoint` is defined but no theorem is
  proved about it.

---

## 7. BigInt sign-magnitude arithmetic — `XDesign/StdlibBigint.lean`

X source: `stdlib/core/math/bigint.x` (`BIGINT_BASE = 1000000000`,
`bigint_trim_limbs`, `bigint_from_limbs`, `bigint_mag_add`, `bigint_mag_sub`,
`bigint_mag_mul`, `bigint_from_integer`, sign handling).

Lean model: `B = 1000000000`; `Limbs = List Nat` little-endian base-`B`
limbs; `rawVal` evaluates limbs to `Nat`; `trimCore`/`trimLimbs` mirror
`bigint_trim_limbs`; `fromLimbs` mirrors `bigint_from_limbs`; `addLimbs`
mirrors `bigint_mag_add` with a carry argument.

Main contracts proved:
- Limb value semantics: `rawVal_nonneg`, `rawVal_eq_zero_iff`.
- Normalization: `trimCore_nil_iff`, `rawVal_trimCore`,
  `rawVal_trimLimbs` (normalization preserves numeric magnitude),
  `trimLimbs_zero_iff` (normalized limbs are `[0]` iff value is zero).
- `fromLimbs`: `rawVal_fromLimbs` (conversion preserves magnitude),
  `fromLimbs_zero` (zero normalizes to `(false, [0])`),
  `fromLimbs_nonzero`.
- Magnitude addition: `addLimbs_val` (`rawVal (addLimbs xs ys c) = rawVal xs
  + rawVal ys + c`, carry entering the low limb).
- Scalar limb multiplication: `carryLimbs_val`, `mulLimbLoop_val`
  (`rawVal (mulLimbLoop xs factor carry) = rawVal xs * factor + carry`),
  `mulLimb_val`, `mulLimb_zero`, `mulLimb_one`.
- Exponentiation by squaring: `powLoop_zero`, `pow_fact_two_mul`,
  `pow_fact_two_mul_succ`, `powLoop_eq` (`powLoop r f n = r * f ^ n`),
  `powLoop_base`.
- Euclidean gcd: `gcdLoop_eq` (`gcdLoop x y = Nat.gcd x y`), `gcdLoop_symm`,
  `gcdLoop_zero_right`.
- Shift magnitudes: `shiftLeftMag_zero`, `shiftRightMag_zero`,
  `shiftLeftMag_add`, `shiftRightMag_add`, `shiftRightMag_shiftLeftMag`,
  `shiftLeftMag_lt`.
- Decimal chunk parsing/formatting (the 9-digit base-`10^9` chunk loops in
  `bigint_parse` / `bigint_to_string`): `digitsValueAux_append_single`,
  `digitsValueAux_lt`, `digitsValue_lt_pow`, `digitsValue_lt_B`,
  `digitsValueAux_reverse`, `digitsValue_reverse`, `littleValue_digitsLeast`,
  `digitsLeast_length`, `digitsLeast_digits`, `formatChunkDigits_length`,
  `formatChunkDigits_digits`, `formatChunkDigits_value`, `chunkChars_length`,
  `chunkChars_valid`, `parseDigitsAux_map`, `parseChunk_chunkChars`
  (`parseChunk (chunkChars v) = some v` for `v < B`),
  `parseChunk_rejects_non_digit`.

Assumptions/gaps:
- Still not modelled/proved: magnitude subtraction (`bigint_mag_sub`), the full
  schoolbook multi-limb multiplication (`bigint_mag_mul`; only scalar-limb
  multiplication is proved), signed add/sub dispatch (`bigint_add_signed`,
  `bigint_add`, `bigint_sub`), negation/abs, division/modulo (`divmod`,
  `mag_divmod`, Knuth algorithm D), `pow_mod`/lcm/sqrt, full arbitrary-base
  parse/format, bit_length/bit/bytes, and `bigint_to_integer` /
  `from_integer`. `powLoop`, `gcdLoop`, and shift models are on `Nat`
  magnitudes rather than signed `BigInt` records; decimal chunk round-trip
  covers the fixed 9-digit chunk operations, not whole-text sign/validation
  and limb-list assembly.
- The theorem `addLimbs_val` assumes input limbs may be arbitrary `Nat`s
  (unbounded, no `< B` invariant needed because carries use division by
  `B`); the canonical-limb `< B` invariant of `fromLimbs` (no leading zero
  limb / normalized length) is not separately stated/proved as a reusable
  predicate.
- X integer division truncation semantics for `bigint_to_integer` /
  `from_integer` are not modelled.

---

## 8. Sorting — `XDesign/StdlibSort.lean`

X source: `stdlib/core/algorithms/sort.x` (`sort_by` / stable insertion sort inner loop,
`sort_is_sorted_by`) and related `sort_integers` behavior.

Lean model: generic `insertWith le x` and `insertionSort le` on `List α` with
a `Bool` comparator; `Sorted le l` is an inductive adjacency predicate
matching `sort_is_sorted_by`; `intLe a b := decide (a ≤ b)` is the concrete
integer comparator.

Main contracts proved:
- Permutation preservation: `insertWith_perm`, `insertionSort_perm`
  (`List.Perm l (insertionSort le l)`).
- Length preservation: `insertWith_length`, `insertionSort_length`.
- Sortedness: `insertWith_sorted_of_split` and `insertionSort_sorted` for a
  transitive and total preorder comparator (`le` total: `le a b ∨ le b a`);
  concrete `intLe_trans`, `intLe_refl`, `intLe_total`, and
  `sort_int_sorted` (`Sorted intLe (insertionSort intLe l)` for all
  `List Int`).

Assumptions/gaps:
- The X source is an in-place imperative insertion sort over arrays/bytes and
  has multiple specialized entry points (`sort_integers`, `sort_strings`,
  `sort_floats`, `sort_stable_by`, `sort_binary_search_*`, `sortx.x`
  arg-min/max/equal-range). Only the abstract stable insertion-sort structure
  over lists is modelled; binary search, float NaN ordering, and `sortx.x`
  are not modelled.
- `Sorted` is defined via adjacent comparison; the equivalence with pairwise
  sortedness is standard but no theorem is provided beyond the inductive
  predicate.
- Stability (equal keys keep relative order) is not separately stated as a
  theorem; the insertion order of `insertWith` matches stable insertion of
  the X inner loop.

---

## 9. Checksums (CRC-32 / Adler-32) — `XDesign/StdlibChecksum.lean`

X source: `stdlib/core/data/hash.x` (`hash_crc32`, `hash_adler32`), used by
`stdlib/core/data/crc32.x` (`crc32_checksum`) and `stdlib/core/data/adler32.x`
(`adler32_checksum`).

Lean model: `crcBit`/`crcBits`/`crcByte`/`crcLoop`/`crc32` mirror the
reflected polynomial `0xEDB88320` (3988292384), init/final `0xFFFFFFFF`, 8
bit steps per byte; `adlerLoop`/`adler32` mirror `a=1, b=0`, per-byte
`a = (a+x) % 65521`, `b = (b+a) % 65521`, packed `(b << 16) | a`. `^^^` and
`&&&` are `Nat` bitwise operations on non-negative 32-bit registers.

Main contracts proved:
- Empty-input values: `crc32_empty` (`crc32 [] = 0`),
  `adler32_empty` (`adler32 [] = 1`).
- 32-bit range bounds: `crcBit_lt`, `crcBits_lt`, `crcByte_lt`,
  `crcLoop_lt`, `crc32_lt` (CRC-32 result in `0..2^32-1` for byte inputs);
  `adlerLoop_range`, `adler32_lt` (Adler-32 packed result `< 2^32`).
- Incremental laws: `crc32_cons`, `crcLoop_append_one`,
  `crc32_incremental` (append-one-byte transition in terms of internal CRC
  loop state), `adlerLoop_a_eq`, `adlerAFold_append`, `adler32_cons`.
- Helper: `adlerLoop_a_eq` shows the Adler `a` accumulator equals a running
  mod-65521 byte sum fold `adlerAFold`; `adlerLoop_b_eq` and `adler32_closed`
  give the closed form for the `b` accumulator and packed result, and
  `adlerLoop_append` gives the compose law (with modulo-preservation helpers).
- Generic reflected CRC and instances: `crcBitPoly`, `crcBitsPoly`,
  `crcBytePoly`, `crcLoopPoly`, `crcParam`; bounds
  `crcBitPoly_lt_two_pow` through `crcParam_lt_two_pow`; append/incremental
  laws `crcLoopPoly_append`, `crcLoopPoly_append_one`, `crcParam_incremental`,
  `crcParam_append`, `crcParam_self_empty`, `crc32_eq_param`. Instances
  `crc32c`, `crc32Koopman`, `crc64` with range (`crc32c_lt`,
  `crc32Koopman_lt`, `crc64_lt`), empty, and incremental laws; `crcUpdate`,
  `crcUpdate_concat`, `crc32Update_lt`, `crc32_update_concat`,
  `crc32c_update_concat`.
- GF(2) linearity: `xor_div_two`, `xor_parity`, `crcBitPoly_xor`,
  `crcBitsPoly_xor`, `crcBytePoly_decomp`, `crcBytePoly_xor_zero`,
  `crcBytePoly_xor`, `crcLoopPoly_zero_xor_state`,
  `crcLoopPoly_state_decomp`, `crcLoopPoly_xor`, `xorLists_length`,
  `xor_triple_self`, `xor_linear_form`, `crcLoopPoly_zero_state_translation`,
  `crcParam_xor_lists`, `crc32_xor_lists` (CRC-32 is XOR-linear over
  equal-length byte lists).
- FNV-1a and Murmur finalizer: `fnv32Loop_lt/append`, `fnv64Loop_lt/append`,
  `fnv1a32_empty/lt/append`, `fnv1a64_empty/lt/append`,
  `murmurFinalize_lt`, `hashBytes_lt`.

Assumptions/gaps:
- The `^^^`/`/ 2` model matches X's `^` and logical-right-shift only for
  non-negative values in the represented widths; signed 64-bit bit-pattern
  interpretation of results wider than 63 bits is not modelled. In
  particular, the X note "Results wider than 63 bits are returned as signed
  64-bit bit patterns" is not part of the model.
- The CRC results are characterized by the generic reflected loop, range,
  append/incremental and XOR-linear laws; an explicit polynomial-quotient
  closed form (direct GF(2) polynomial division) is not proved. Concrete
  hash/CRC vectors and the `core/data/crc32.x` / `core/data/adler32.x`
  buffer wrappers themselves (buffers, error handling, `adler32_new() -> 1`)
  are not separately modelled; they are direct delegations to the `hash`
  functions modelled here.

---

## 10. Build, axioms, and verification record

Exact build command (from `formal/`):

```
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
lake build XDesign.StdlibErrors XDesign.StdlibUtf8 XDesign.StdlibBase64 \
XDesign.StdlibHex XDesign.StdlibSort XDesign.StdlibBits XDesign.StdlibBigint \
XDesign.StdlibChecksum XDesign.StdlibBinary
```

Earlier full-build output (tail): `Build completed successfully (20 jobs).`
In this deepening round the six modified files were checked individually with
`lake env lean XDesign/<File>.lean` (`StdlibBits`, `StdlibBase64`,
`StdlibChecksum`, `StdlibBinary`, `StdlibUtf8`, `StdlibBigint`), all exiting 0;
a full `lake build` was not rerun.

The six modified proof files contain no `sorry`, `admit`, `native_decide`, or
custom `axiom` declaration.

Earlier `#print axioms` results (representative; every checked theorem uses at
most Lean's standard `[propext, Classical.choice, Quot.sound]`; new theorems
from this deepening were not individually rechecked with `#print axioms`):

- `XDesign.Stdlib.Errors.kindFromCode_kindCode`, `option_map_id`,
  `result_and_then_assoc`: no axioms.
- `XDesign.Stdlib.Utf8.decodeOne_encodeScalar`, `decodeOne_sound`,
  `decodeOne_eq_some_iff`, `validUTF8_encodeScalar`, `validUTF8_flatMap`,
  `validUTF8_iff_decodesAll`, `decodesAll_valid`: `[propext, Classical.choice,
  Quot.sound]`; `decodesAll_unique`: `[propext, Classical.choice]`.
- `XDesign.Stdlib.Base64.decVal_encVal`, `encVal_lt_256`,
  `decodeAux_encDigits`: `[propext, Classical.choice, Quot.sound]`;
  `padCount_pair`: `[propext, Classical.choice]`.
- `XDesign.Stdlib.Hex.digitValue_digitCode`, `encodeAux_length`,
  `decode_encodeAux`, `decode_rejects_odd`, `decode_some_valid`:
  `[propext, Classical.choice, Quot.sound]`.
- `XDesign.Stdlib.Sort.insertionSort_perm`, `insertionSort_length`,
  `insertionSort_sorted`: `[propext]`; `sort_int_sorted`: `[propext,
  Classical.choice, Quot.sound]`.
- `XDesign.Stdlib.Bits.rotateLeft64_zero`, `rotateLeft64_64`,
  `rotateLeft64_mod`, `mask_ge_64`, `divCeil_ge`,
  `nextMultipleOf_is_multiple`, `absDiff_nonneg`: `[propext,
  Classical.choice, Quot.sound]`.
- `XDesign.Stdlib.Bigint.rawVal_trimLimbs`, `trimLimbs_zero_iff`,
  `rawVal_fromLimbs`, `addLimbs_val`: `[propext, Classical.choice,
  Quot.sound]`.
- `XDesign.Stdlib.Checksum.crc32_empty`, `crc32_incremental`:
  `[propext, Classical.choice]`; `adler32_empty`, `adlerLoop_a_eq`: no
  axioms; `crc32_lt`, `adler32_lt`: `[propext, Classical.choice,
  Quot.sound]`.
- `XDesign.Stdlib.Binary.readLE_putLE`, `readLE_putLE_of_lt`,
  `readBE_putBE_of_lt`, `readBytes_putBytes_of_lt`, `toSigned_i8/i16/i32_range`:
  `[propext, Classical.choice, Quot.sound]`; `putBytes_length`,
  `putBytes_lt_256`: `[propext]`.

## 11. Coverage ledger (honest summary)

| X module | Lean file | Proved | Not proved / gap |
| --- | --- | --- | --- |
| `stdlib/core/lang/errors.x` | `StdlibErrors.lean` | ErrorKind code round-trip; Option/Result combinator laws | String messages, runtime representation |
| `stdlib/core/text/utf8.x` | `StdlibUtf8.lean` | Strict scalar encode/decode inverse, validator iff decodesAll, rejection classes, length, whole-buffer decodeAll iff DecodesAll, scalarCount? and byteLength laws, encoded-list validation | UTF-16 codecs (proved in `StdlibStrings.lean`), replacement policy, error offset, width-scan loop |
| `stdlib/core/encoding/base64.x` | `StdlibBase64.lean` | Alphabet round-trip, 24-bit group decode, padding count/pair/one/append laws, final 1/2-byte groups, padded and unpadded top-level round-trips, encoded-length mod/eq laws | `decodedLen` exactness, standalone decoder-success characterization, error payloads |
| `stdlib/core/encoding/hex.x` | `StdlibHex.lean` | Digit round-trip, encode length, decode encode round-trip, odd/invalid rejection, success validity | Error payloads, append helpers |
| `stdlib/core/encoding/binary.x` | `StdlibBinary.lean` | LE/BE put/read round-trip, byte range, signed i8/i16/i32/i64 ranges, bounds/framing read laws, LEB128 varint encode/decode round-trip/length/rejection, signed-64 pattern and f32/f64 bit-payload transport | Runtime float conversions/NaN semantics, signed 64-bit overflow outside pattern range, error payloads |
| `stdlib/core/math/bits.x` | `StdlibBits.lean` | BitVec64 rotate defs/zero/full/mod, mask, power-of-two base cases, divCeil, nextMultiple, absDiff, popcount/zero-count/bitwidth/leading-trailing-zero models, reverse width involution, explicit u8/u16/u32 rotations | midpoint theorem, `reverse_bytes`/first-bit builtins, negative/signed overflow semantics |
| `stdlib/core/math/bigint.x` | `StdlibBigint.lean` | Limb normalization, fromLimbs, magnitude addition, scalar limb multiply, exponentiation-by-squaring law, Euclidean gcd law, shift laws, decimal 9-digit chunk format/parse round-trip | Full multi-limb schoolbook multiply, magnitude subtraction/sign dispatch, divmod/div/mod, pow_mod/lcm/sqrt, arbitrary-base parse/format, bit/bytes/to_integer, canonical `< B` limit invariant |
| `stdlib/core/algorithms/sort.x` | `StdlibSort.lean` | Stable insertion sort permutation, length, sortedness (generic preorder + Int) | Binary search, float/string specializations, `sortx.x`, stability theorem |
| `stdlib/core/data/hash.x` + `core/data/crc32.x`/`adler32.x` | `StdlibChecksum.lean` | CRC-32/32C/32K/64 reflected loop bounds, append/incremental and update laws, CRC-32 GF(2) XOR-linearity, Adler a/b closed forms and append, FNV-1a range/append, Murmur finalizer/hashBytes range | Signed 64-bit pattern above 63 bits, explicit polynomial-quotient closed form, concrete hash vectors, crc32.x/adler32.x buffer wrappers |
