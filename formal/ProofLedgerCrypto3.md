# X Stdlib Crypto (third group) - Lean 4 Proof Ledger

This ledger records the Lean 4 models and machine-checked contracts for three
smaller stdlib modules in `formal/XDesign/StdlibCrypto3.lean`
(namespace `XDesign.Stdlib.Crypto3`):

- `stdlib/ext/crypto/ecdh.x` (Elliptic Curve Diffie-Hellman wrapper)
- `stdlib/core/encoding/encx.x` (Go encoding marshaler capability records)
- `stdlib/ext/crypto/gocryptox.x` (Go `crypto` constants and callback wrappers)

No other formal file was edited (`formal/XDesign.lean` was not touched), and no
compiler/runtime code or repository commit was made. Three concrete source
defects were found and fixed in the three target modules; the new regression
test `test/stdlib/crypto_extra3_test.x` covers them.

## Build and verification status

- Toolchain: Lean 4.37.1, core-only (`import Init`, no Mathlib).
- File: `formal/XDesign/StdlibCrypto3.lean`, 3029 lines, **468 named
  theorems**, 116 definitions/functions, 30 structures, 1 abbreviation.
- Required check command (run from `formal/`):

```sh
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibCrypto3.lean
```

- Observed result: exit code 0, **0 errors**. 13 linter/deprecation warnings
  only (unused binder names, unused simp arguments, the large exponent
  threshold warning, and deprecated `if_pos` aliases); none is an error.
- Forbidden-construct scan over `XDesign/StdlibCrypto3.lean`: no `sorry`, no
  `admit`, no `native_decide`, no `decide?`, no `axiom` declaration, no
  `partial`, no `unsafe`. Concrete evaluations use kernel `decide`/`rfl`.
- UTF-8 without BOM, LF line endings, trailing newline verified for the three
  source modules, the Lean file, the regression test, and this ledger.
- Targeted X tests run with `./compiler/_build/default/bin/x.exe run <test>`
  (all exit 0):
  - `test/stdlib/crypto_extra3_test.x` (new)
  - `test/stdlib/stub_cleanup2_test.x` (registry dispatch/registration probes)
  - `test/stdlib/ecdh_test.x`
  - `test/stdlib/ecdh_more_test.x`
  - `test/stdlib/partb_extra_test.x`
  - `test/stdlib/go_extra_test.x`
  - `test/stdlib/crypto_extra_test.x`

## Source defects found and fixed (regression-covered)

1. **Negative BigInt scalars accepted by ECDH scalar validation**
   - Fixed in `stdlib/ext/crypto/ecdh.x` in both
     `ecdh_curve_scalar_valid` and `ecdh_p256_scalar_valid`: the old test
     checked only `not bigint_is_zero(scalar)` and `compare(scalar, n) < 0`,
     so `-1` passed. Both now also require `not bigint_is_negative(scalar)`.
   - Modeled (fixed semantics) by `ecdhCurveScalarValidM`,
     `ecdhP256ScalarValidM`, their `_iff` theorems, and the rejection
     theorems `ecdhCurveScalarValidM_neg`, `ecdhCurveScalarValidM_neg_one`,
     `ecdhP256ScalarValidM_neg`, `ecdhP256ScalarValidM_neg_one`, plus the
     boundary laws `_zero`, `_one`, `_n`, `_n_minus_one`, `_gt_n`.
   - Regression test checks negative rejection for P-256/P-384/P-521 and
     both scalar helpers, zero rejection, and `1` / `n-1` / `n` boundaries.
2. **`encx.JSONMarshaler` double-wrapped its error result**
   - Fixed in `stdlib/core/encoding/encx.x`: `JSONMarshaler.marshal` and
     `encx_json_marshaler_marshal` now return `Result<string, Error>` (like
     `TextMarshaler`/`XMLMarshaler`) instead of
     `Result<(string, Error), Error>`, and `encx_json_dummy` now returns a
     plain successful `"null"` instead of `ok ("null", errors.new(...))`.
   - Modeled by `JSONMarshalerM`, `encxJsonMarshalerMarshal`,
     `encxJsonDummy`, and theorems `encxJsonMarshalerMarshal_apply`,
     `encxJsonMarshalerMarshal_err`, `encxJsonDummy_marshal`,
     `encxJsonDummy_not_err`, `encxJsonDummy_string_length`,
     `encxJsonDummy_value`.
   - Regression test checks the dummy returns `ok` with `"null"` and that
     callback errors propagate.
3. **`gocryptox.hash_string(20)` did not match Go's `crypto.Hash.String()`**
   - Fixed in `stdlib/ext/crypto/gocryptox.x`: `"ML-DSA mu message
     representative"` was changed to Go's exact
     `"ML-DSA μ message representative"` (Greek small letter mu, U+03BC), as
     returned by Go 1.27.5 `crypto/crypto.go`.
   - Modeled by `gocryptoxHashString_20` and `gocryptoxHashString_neg`.
   - Regression test asserts the exact Unicode string for hash 20, plus size
     64 and unavailable status.

## How source correspondence is organized

Every model mirrors the source constants, control flow, length checks, range
checks, and result branches. Error results are modeled as `.err message`
strings; the structured `ErrorKind.invalid_input` tag from `ecdh_error` is not
modeled separately (all ECDH model errors correspond to that kind). The Lean
section numbering below follows the file.

### 0. Common helpers (`Res`, byte predicates, byte equality)

`Res α` (`ok`/`err`), `Res.isErrB`, `BytesOk`, byte-bounded list helpers,
`and255_eq_mod`/`and255_eq_self_of_lt`/`and255_lt`, and `bytesEqual` with
exact `= true ↔ =` / false / symmetry laws. 17 theorems, 3 defs.

### 1. ECDH (`stdlib/ext/crypto/ecdh.x`)

Source scope (all 23 module functions plus 3 records):
- `EcdhCurve`, `EcdhPublicKey`, `EcdhPrivateKey`, curve constructors
  `ecdh_x25519/p256/p384/p521` -> `EcdhCurveM`, `ecdhX25519M` etc.
- `ecdh_nist_params`, `ecdh_nist_field_bytes` -> `ecdhNistParamsM`,
  `ecdhNistFieldBytesM` with exact P-256/P-384/P-521 `name/p/n/b/bits`
  constants and range/field-size bounds.
- `ecdh_curve_valid`, `ecdh_curve_name`, `ecdh_curve_scalar_valid`,
  `ecdh_p256_scalar_valid` -> `ecdhCurveValidM`, `ecdhCurveNameM`,
  `ecdhCurveScalarValidM` (fixed positive range), `ecdhP256ScalarValidM`.
- Big-endian helpers `ecdhBeNat`, `ecdhToBytesBEGo`/`ecdhToBytesBE` mirroring
  `elliptic_to_big_be`/`elliptic_to_bytes_be` masking and fixed-length
  serialization; proofs cover length, byte validity, append algebra, bound
  `< 256^length`, and roundtrip `ecdhBeNat_ecdhToBytesBE` for in-range values.
- Uncompressed point parse/marshal: `ecdhOnCurve` (exact `y^2 = x^3 - 3x + b
  mod p` with each curve's `p`,`b`), `ecdhHeadMasked`, `ecdhNistPointX/Y`,
  `ecdhNistPointOk` (length `1+2*fb`, masked prefix `4`, coordinate ranges,
  curve equation), `ecdhMarshalPoint` (prefix `4 || x || y`); marshal
  length/prefix/byte laws, extraction roundtrips, and marshal parse iff
  theorems.
- `ecdh_new_public_key` -> `ecdhNewPublicKeyM`: X25519 exact 32-byte gate,
  NIST parse/re-marshal path, rejection theorems for bad length, prefix,
  x/y range, off-curve point; marshal roundtrip theorem; unknown curve error.
- `ecdh_new_private_key` -> `ecdhNewPrivateKeyM` parameterized over abstract
  `EcdhPrimitivesM`: X25519 32-byte accept gate, NIST field-byte length gate,
  scalar `0 < d < n` validation (zero and `n` rejected, one accepted),
  public key via `nistBasePublic`, unknown curve error.
- `ecdh_generate_key` -> `ecdhTopMaskM` (255/255/1 for P-256/P-384/P-521),
  `ecdhMaskFirstByte` (`(b & 255) & mask`), `ecdhNistCandidate`,
  `ecdhNistScalarValidPred`, `ecdhNistCandidates` (first 32 raws masked),
  `ecdhFindValid` (first accepted candidate, membership/all-false laws),
  `ecdhGenerateNistM` (32-attempt bound, "key generation failed" when none,
  first-valid acceptance), `ecdhGenerateKeyM`/`ecdhGenerateX25519M`.
  The P-521 masked candidate bound `< 2^521` is proved.
- Accessors/equality `ecdhPrivateKeyPublicM/BytesM/CurveM`,
  `ecdhPublicKeyBytesM/CurveM`, `ecdhPrivateKeyEqualM`,
  `ecdhPublicKeyEqualM`: curve-id + byte equality iff, reflexivity, symmetry,
  difference rejection; private equality ignores the public key field.
- `ecdh_all_zero` -> `ecdhAllZeroM`: mask behavior (`& 255`), true iff every
  masked byte is zero, BytesOk equivalent all-zero, replicate/append/vector
  laws, low-order rejection.
- `ecdh_ecdh` -> `ecdhEcdhM`: mismatched-curve error; X25519 shared error
  propagation, all-zero low-order rejection, success passthrough and length;
  NIST invalid peer rejection before scalar multiplication, scalar-mult error
  propagation, infinity rejection, success returning `to_bytes_be(x, fb)`
  with length = field bytes and byte validity; unknown curve error.

Modeled: 198 theorems, 42 defs, 5 structures (`EcdhCurveM`, `CurveParamsM`,
`EcdhPublicKeyM`, `EcdhPrivateKeyM`, `EcdhPrimitivesM`).

Gaps for ECDH:
- The actual `x25519` scalar multiplication/public/shared and `elliptic`
  Jacobian scalar multiplication/base-point multiplication are abstracted in
  `EcdhPrimitivesM`; no theorem proves X25519/P-256/P-384/P-521 key agreement,
  scalar multiplication correctness, or cryptographic security. P-256/P-384/
  P-521 group laws are not proved here.
- Randomness (`crypto.random_bytes`) is modeled as a supplied raw candidate
  list; random failure propagation and RNG entropy/uniformity are unmodeled.
  An empty raw list in the X25519 generation model returns "key generation
  failed" as a modeling sentinel, not a source RNG error string.
- A hand-constructed `EcdhPrivateKey` with a malformed scalar (shorter than
  `field_bytes`) is not rejected by `ecdh_ecdh` in source; the model uses
  `scalar.take fb` for NIST scalar decoding rather than modeling out-of-bounds
  runtime behavior. Key constructors are the intended validation boundary.
- Error kinds/strings are not all proved individually; models expose the
  literal error messages used by the source branches but do not carry
  `ErrorKind`.
- `ecdh_curve_scalar_valid` with curve id 0/unknown still selects P-256
  parameters via the source default `ecdh_nist_params`; this quirk is modeled
  by `ecdhNistParamsM_unknown` but not changed.
- `ecdh_new_public_key` canonicalization is modeled with exact marshal
  construction and roundtrip theorems; full elliptic unmarshal internals are
  represented by the explicit length/prefix/range/on-curve gate.

### 2. Encoding marshaler interfaces (`stdlib/core/encoding/encx.x`)

Source scope (12 records, 14 functions):
- BinaryMarshaler / BinaryUnmarshaler / BinaryAppender / TextMarshaler /
  TextUnmarshaler / TextAppender / JSONMarshaler / JSONMarshalerTo /
  JSONUnmarshaler / JSONUnmarshalerFrom / XMLMarshaler / XMLUnmarshaler
  records -> the 12 `*M` structures with callback function fields.
- All 10 callback wrapper functions -> `encxBinaryMarshalerMarshal`,
  `encxBinaryUnmarshalerUnmarshal`, `encxBinaryAppenderAppend`,
  `encxTextMarshalerMarshal`, `encxTextUnmarshalerUnmarshal`,
  `encxTextAppenderAppend`, `encxJsonMarshalerMarshal`,
  `encxJsonMarshalerToMarshal`, `encxJsonUnmarshalerUnmarshal`,
  `encxJsonUnmarshalerFromUnmarshal`. Each has an apply theorem and an error
  propagation theorem.
- Constructors/dummies `encx_marshaler_new`, `encx_unmarshaler_new`,
  `encx_marshaler_dummy`, `encx_json_dummy` -> `encxMarshalerNew`,
  `encxUnmarshalerNew`, `encxMarshalerDummy`, `encxJsonDummy`; constructor
  callback preservation, binary dummy `ok []` length 0, JSON dummy `ok
  "null"` length 4 after the fix.
- Prefix forwarding vector `encxTestAppend` proves binary/text appenders
  receive and extend the supplied prefix. XML records have field-projection
  theorems because the source exposes no XML wrapper functions.

Modeled: 40 theorems, 15 defs, 12 structures. No algebraic encoding algorithms
exist in this module.

Gaps: callback semantics are abstract Lean functions; the module performs no
actual marshaling/encoding itself. XML marshaler/unmarshaler records are
defined, but source provides no wrapper functions for them (only record
fields). Error kinds/messages inside callback results are opaque.

### 3. Go crypto constants and wrappers (`stdlib/ext/crypto/gocryptox.x`)

Source scope (31 functions, 21 constants, 12 records):
- Go `crypto.Hash` constants 1..20 -> twenty `GOCRYPTOX_*` defs,
  `gocryptoxHashConstants` exact list equality and selected named value
  theorems (`MD4`, `MD5`, `SHA1`, `SHA256`, `MD5SHA1`, `SHA3_256`,
  `SHA512_256`, `BLAKE2B_512`, `MLDSAMU`); `GOCRYPTOX_HASH_REGISTRY` ->
  `gocryptoxEmptyRegistry`.
- `gocryptox_hash_size` -> `gocryptoxHashSize`: all 20 table entries plus
  unknown `0`, `21`, `-7` -> 0.
- `gocryptox_hash_string` -> `gocryptoxHashString`: all 20 exact names
  (including fixed Unicode MLDSAMu name), unknown `0`/`21` and general
  outside-1..20 fallback `"unknown hash value " ++ toString h`.
- `gocryptox_hash_registry_store` / `gocryptox_hash_registry_lookup` ->
  `gocryptoxRegistryStoreEntries` / `gocryptoxRegistryStore` and
  `gocryptoxRegistryLookupEntries` / `gocryptoxRegistryLookup` over
  `GoCryptoHashRegistryM` (list of `GoCryptoHashEntryM { hash, factory }`):
  lookup returns the first matching factory or `none`, store replaces the
  first matching entry or appends a new one. Proved lookup/store laws:
  `_lookup_empty`, `_lookup_store_self` (both entries/store levels),
  `_lookup_store_other`, store length lower/upper bounds, and store
  idempotence.
- `gocryptox_hash_available` -> registry-aware `gocryptoxHashAvailableM
  registry h`: true iff the builtin set {2..8, 10..15} or a registry lookup
  finds a factory. The builtin predicate is modeled separately as
  `gocryptoxHashBuiltinAvailable` with true/false-iff and per-constant table
  theorems for 0..21 and `-1`; registry-aware theorems cover `_builtin`,
  `_registered`, `_unregistered`, `_empty`, `_store_self`, `_store_other`,
  concrete empty-registry checks at 1/5/9/16/20, and store checks at 16/17.
- `gocryptox_hash_sum` -> `gocryptoxHashSumM` parameterized by
  `CryptoHashImplsM` (13 abstract hash implementations: MD5, SHA-1, SHA-224,
  SHA-256, SHA-384, SHA-512, SHA3-224/256/384/512, SHA-512/224, SHA-512/256):
  exact dispatch for 2..8 and 10..15, MD5+SHA1 concatenation, supported
  builtin => ok, unavailable builtin => exact error string with hash name,
  MD5SHA1 length 36 under 16/20-byte implementation hypotheses. Source
  `gocryptox_hash_sum` is builtin-only and does not consult the registry;
  the model mirrors that (`_ok_of_builtin`, `_err_of_unavailable`, `_err_1`,
  `_err_9`, `_err_16`, `_err_20`).
- `gocryptox_hash_hash_func` -> `gocryptoxHashHashFunc` identity/idempotence.
- `gocryptox_hash_new` -> `gocryptoxHashNewM registry h`: dispatches to the
  registered factory result when lookup returns `some`, otherwise returns
  the default state `{ algo := h, data := [] }` (size 0). Theorems cover
  unregistered/registered/empty cases, store-self/store-other/store-replaces
  dispatch, and default `algo`/`data`/`size`.
- `gocryptox_hash_state_write`, `_sum`, `_reset`, `_size` ->
  `gocryptoxHashStateWriteM` (returns updated state plus `ok (length data)`),
  `gocryptoxHashStateSumM` (digest on ok, empty bytes on error; uses builtin
  `hash_sum` on `state.algo`/`state.data`), `gocryptoxHashStateResetM`,
  `gocryptoxHashStateSizeM`: state write result/state/algo/length/empty/
  double-write laws, reset idempotence/algo/data laws, size preservation and
  SHA-256/unknown vectors, sum ok/err/unavailable/reset/new-empty/
  unregistered-16/SHA-256/registered-factory laws.
- `gocryptox_register_hash` -> `gocryptoxRegisterHashM registry h f :
  GoCryptoHashRegistryM × Res Unit`: rejects `<=0` or `>=21` with
  `"crypto: RegisterHash of unknown hash function"`, rejects 20 with
  `"crypto: cannot RegisterHash for MLDSAMu"`, both leaving the registry
  unchanged; accepts iff `1 <= h <= 19`, returning
  `gocryptoxRegistryStore registry h f` and `ok ()`. Theorems cover rejection
  boundaries/messages, registry preservation, acceptance/store, one and
  nineteen, availability after registration (including other hashes), new
  dispatch to the stored factory, re-registration replacing the factory, and
  state sum through a registered SHA-256 factory.
- Signer/MessageSigner/Decrypter/Encapsulator/Decapsulator records and all
  wrappers (`signer_opts_hash_func`, `signer_public`, `apply_sign`,
  `apply_sign_message`, `apply_decrypt`, `apply_encapsulate`,
  `apply_decapsulate`, `signer_sign`, `message_signer_public`,
  `message_signer_sign`, `message_signer_sign_message`, `sign_message`,
  `decrypter_public`, `decrypter_decrypt`, `encapsulator_bytes`,
  `encapsulator_encapsulate`, `decapsulator_encapsulator`,
  `decapsulator_decapsulate`) -> corresponding `*M` functions: accessor
  laws, callback apply/error-propagation laws, callback dispatch laws.
  `gocryptoxSignMessageM` covers hash=0 direct message signing, nonzero
  hashed dispatch, concrete MD5/SHA-256/MD5+SHA1 dispatch, SHA-256 ok/error
  propagation, unavailable-hash error (including MD4 concrete case).

Modeled: 213 theorems, 56 defs, 13 structures, 1 abbrev (`GoCryptoHashM`).

Gaps for gocryptox:
- Actual hash computations come from `CryptoHashImplsM` and are abstract; no
  digest values/collision resistance are proved here. The MD5SHA1 length
  theorem is conditional on implementation output lengths 16 and 20.
- The registry is modeled as a pure `List GoCryptoHashEntryM` value threaded
  explicitly through lookup/store/availability/new/register; runtime mutation
  aliasing of the global `GOCRYPTOX_HASH_REGISTRY`, function-pointer identity,
  and side effects of `_runtime_fail` / `_runtime_fail` panics are not
  modeled. `gocryptox_hash_sum` intentionally remains builtin-only in source
  and model; it does not dispatch through registered factories.
- `gocryptox_hash_size` returns 0 for unknown values rather than Go's panic;
  `gocryptox_hash_state_sum` returns empty bytes for unavailable algorithms
  rather than propagating an error. Both source-specific totalizations are
  mirrored honestly.
- `hash_state_write` mutation is modeled as a pure state/result pair rather
  than runtime byte-buffer aliasing; signer/decrypter/KEM callbacks are
  abstract functions; encapsulate pair contents have no structural
  invariants.
- Builtin availability is hardcoded to the X crypto implementation set
  {2..8, 10..15}, with registry lookup layered on top; Go build-time linked
  hash registration is represented only by the explicit registry model.

## Machine-checked theorem list (grouped)

Full declaration names grouped by section; repeated table entries use
brace/range notation. Counts: common 17 + ecdh 198 + encx 40 + gocryptox 213
= **468 theorems**.

### Common (17)

```text
Res.isErrB_ok, Res.isErrB_err, bool_eq_false_iff, BytesOk_nil, BytesOk_cons
BytesOk_append, BytesOk_take, BytesOk_drop, BytesOk_replicate, BytesOk_cons_iff
and255_eq_mod, and255_eq_self_of_lt, and255_lt, bytesEqual_eq_true_iff
bytesEqual_refl, bytesEqual_symm, bytesEqual_false_iff
```

### ECDH (198)

```text
Curve constants:
  ecdhP{256,384,521}Params_{name,bits,p,n,b}
  ecdhP{256,384,521}Params_{n_pos,n_gt_one,n_lt_field,p_lt_field,p_gt_three}
  ecdhNistParamsM_{id0,id1,id2,id3,unknown}
  ecdhNistFieldBytesM_{id0,id1,id2,id3,unknown}
  ecdhNistFieldBytesM_eq_ceil_bits_id{1,2,3}
  ecdhCurveValidM_{iff,x25519,p256,p384,p521,neg_one,four,far}
  ecdhCurveNameM_{x25519,p256,p384,p521,neg_one,four}
Scalar validation (fixed):
  ecdhCurveScalarValidM_iff, ecdhP256ScalarValidM_iff
  ecdhCurveScalarValidM_{zero,neg,neg_one,one,n,n_minus_one,gt_n}
  ecdhP256ScalarValidM_{neg,neg_one,one,n,n_minus_one}
Byte conversion:
  ecdhBeNat_{nil,cons,append,append_single,lt_pow,replicate_zero}
  ecdhToBytesBEGo_length, ecdhToBytesBE_length
  ecdhToBytesBEGo_bytes, ecdhToBytesBE_bytes
  div256_lt_of_lt_pow, ecdhBeNat_ecdhToBytesBEGo, ecdhBeNat_ecdhToBytesBE
Point gates/marshal:
  ecdhNistPointOk_{eq_true_iff,bad_length,bad_prefix,x_out_of_range,
    y_out_of_range,off_curve,sound}
  ecdhHeadMasked_{cons,nil,bytes_ok}
  ecdhMarshalPoint_{length,head,bytes}
  ecdhNistPoint{X,Y}_marshal
  ecdhNistPointOk_marshal_{iff,off_curve}, ecdhNistPointOk_marshal
Public keys:
  ecdhNewPublicKeyM_x25519_{ok,bad_length,short_31,long_33}
  ecdhNewPublicKeyM_nist_{ok,err,ok_length,rejects_bad_length,
    rejects_bad_prefix,rejects_x_range,rejects_y_range,rejects_off_curve,
    marshal_roundtrip}
  ecdhNewPublicKeyM_{unknown,unknown_four}
Private keys:
  ecdhNewPrivateKeyM_x25519_{ok,bad_length}
  ecdhNewPrivateKeyM_nist_{ok,bad_length,out_of_range,zero_rejected,
    n_rejected,one_ok}
  ecdhNewPrivateKeyM_{unknown,unknown_four}
Candidate masking/generation:
  ecdhTopMaskM_{p256,p384,p521}
  ecdhMaskFirstByte_{nil,cons,length,bytes_ok,p521_head_le_one,255_eq_self}
  and_one_lt_two
  ecdhNistCandidate_{p256_id,p384_id,p521,length,bytes_ok,p521_bytes_ok}
  ecdhBeNat_p521_masked_lt
  ecdhFindValid_{nil,cons_pos,cons_neg,some_mem,none_all,length_le}
  ecdhGenerateNistM_{none,all_invalid,first_valid}
  ecdhGenerateKeyM_{x25519,x25519_bad,unknown}
Accessors/equality:
  ecdhPrivateKey{Public,Bytes,Curve}M_apply
  ecdhPublicKey{Bytes,Curve}M_apply
  ecdhPrivateKeyEqualM_{eq_true_iff,refl,symm,ignores_public,diff_curve,diff_scalar}
  ecdhPublicKeyEqualM_{eq_true_iff,refl,symm,diff_curve,diff_raw}
All-zero:
  ecdhAllZeroM_{nil,cons,eq_true_iff,eq_false_iff,bytes_ok_iff,
    replicate_zero,replicate_nonzero,masks_byte,single_zero,single_255,
    single_256_masked,single_one,append,length32_reject}
ECDH operation:
  ecdhEcdhM_mismatch
  ecdhEcdhM_x25519_{shared_err,all_zero,ok,length,low_order_point}
  ecdhEcdhM_nist_{invalid_peer,mul_err,identity,ok,ok_length}
  ecdhEcdhM_unknown
```

### encx (40)

```text
Wrapper callbacks:
  encx{BinaryMarshalerMarshal,BinaryUnmarshalerUnmarshal,BinaryAppenderAppend,
    TextMarshalerMarshal,TextUnmarshalerUnmarshal,TextAppenderAppend,
    JsonMarshalerMarshal,JsonMarshalerToMarshal,JsonUnmarshalerUnmarshal,
    JsonUnmarshalerFromUnmarshal}_apply
  same ten *_err theorems
Constructors:
  encxMarshalerNew_{apply,marshal,marshal_ok,marshal_err}
  encxUnmarshalerNew_{apply,unmarshal,unmarshal_ok,unmarshal_err}
Dummies/vectors:
  encxBinaryMarshalerMarshal_dummy, encxMarshalerDummy_{length,not_err}
  encxJsonDummy_{marshal,not_err,string_length,value}
  encxBinaryAppenderAppend_vector, encxBinaryAppenderAppend_vector_length
  encxTextAppenderAppend_vector
XML records:
  encxXmlMarshaler_field, encxXmlUnmarshaler_field
```

### gocryptox (213)

```text
Constants:
  gocryptoxHashConstants_{eq,length}
  GOCRYPTOX_{MD4,MD5,SHA1,SHA256,MD5SHA1,SHA3_256,SHA512_256,BLAKE2B_512,MLDSAMU}_value
Hash size/name:
  gocryptoxHashSize_{1..20,0,21,neg}
  gocryptoxHashString_{1..20,0,21,neg}
Builtin availability:
  gocryptoxHashBuiltinAvailable_{true_iff,false_iff,2..8,10..15,1,9,16..20,0,21,neg}
Hash func and registry:
  gocryptoxHashHashFunc_{apply,idempotent}
  gocryptoxRegistryLookup_empty
  gocryptoxRegistryLookupEntries_store_{self,other}
  gocryptoxRegistryLookup_store_{self,other}
  gocryptoxRegistryStoreEntries_length_{le,ge}
  gocryptoxRegistryStore_length_bounds
  gocryptoxRegistryStoreEntries_idem
  gocryptoxRegistryStore_idem
Hash dispatch:
  gocryptoxHashSumM_{2,3,4,5,6,7,8,10,11,12,13,14,15}
  gocryptoxHashSumM_{ok_of_builtin,err_of_unavailable,err_1,err_9,err_16,err_20}
  gocryptoxHashSumM_md5sha1_length
Registry-aware availability:
  gocryptoxHashAvailableM_{builtin,registered,unregistered,empty,store_self,store_other}
  gocryptoxHashAvailableM_empty_{5,1,9,16,20}
  gocryptoxHashAvailableM_store_empty_16
  gocryptoxHashAvailableM_store_empty_16_17
Registry-aware hash_new:
  gocryptoxHashNewM_{unregistered,registered,empty,store_self,store_other,store_replaces}
  gocryptoxHashNewM_empty_{algo,data,size}
Hash state:
  gocryptoxHashStateWriteM_{result,not_err,state,algo,data_length,empty,double}
  gocryptoxHashStateResetM_{data,algo,idempotent}
  gocryptoxHashStateSizeM_{reset,write,sha256,unknown}
  gocryptoxHashStateSumM_{of_ok,of_err,unavailable,reset,new_empty,unregistered_16,sha256,store_factory_sha256}
RegisterHash:
  gocryptoxRegisterHashM_{zero,neg,21,22,mldsamu,reject_keeps_registry,
    mldsamu_keeps_registry,accept_iff,store,accept_one,accept_nineteen,
    available,available_other,new,new_other,reregister_new,new_follows_factory,
    new_sum_sha256,16_available}
Signer/decrypter/KEM wrappers:
  gocryptoxPrivateKey_data
  gocryptoxSignerOptsHashFuncM_apply
  gocryptoxSignerPublicM_{apply,data}
  gocryptoxMessageSignerPublicM_{apply,data}
  gocryptoxDecrypterPublicM_{apply,data}
  gocryptoxEncapsulatorBytesM_apply
  gocryptoxDecapsulatorEncapsulatorM_apply
  gocryptoxApply{Sign,SignMessage,Decrypt,Encapsulate,Decapsulate}M_apply
  gocryptoxApply{Sign,SignMessage,Decrypt,Encapsulate,Decapsulate}M_err
  gocryptoxSignerSignM_apply
  gocryptoxMessageSignerSignM_apply
  gocryptoxMessageSignerSignMessageM_apply
  gocryptoxDecrypterDecryptM_apply
  gocryptoxEncapsulatorEncapsulateM_apply
  gocryptoxDecapsulatorDecapsulateM_apply
SignMessage dispatch:
  gocryptoxSignMessageM_{hash_zero,hash_zero_result,hashed,sha256,md5,
    md5sha1,sha256_err,sha256_ok,unavailable,unavailable_md4}
```

## Explicit unmodeled gaps / trust boundary

- **Cryptographic security is unproved.** No collision/preimage resistance,
  Diffie-Hellman hardness, signature unforgeability, IND-CCA, or side-channel
  timing property is claimed. The models establish control flow, constant
  tables, byte/length formats, validation gates, roundtrips of pure byte
  helpers, and rejection/acceptance conditions.
- **External primitives are abstract.** `x25519` public/shared operations,
  `elliptic` base/scalar multiplication, and all 13 `crypto` hash functions
  (`CryptoHashImplsM`) are parameters/opaque implementations; their own
  correctness and security are out of scope here (some are modeled separately
  in the earlier crypto proof rounds).
- **Runtime/FFI effects are unmodeled.** `crypto.random_bytes` entropy and
  failure paths, `_runtime_fail` panics, mutable `Bytes` buffer aliasing,
  and `ErrorKind` tags are represented only by pure results/strings.
- **Core-only Lean.** `import Init` only; no Mathlib, no `native_decide`, no
  custom axioms, no `sorry`/`admit`. Concrete constant/table evaluations use
  kernel reduction (`rfl`/`decide`), with no external oracle.
