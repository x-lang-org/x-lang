# Proof Ledger: StdlibCryptoCoreMore

**File:** `formal/XDesign/StdlibCryptoCoreMore.lean`
**Namespace:** `XDesign.Stdlib.CryptoCoreMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCryptoCoreMore.lean
```
**Check result:** exit 0, no errors and no linter warnings (`EXIT=0`, empty output).
**Checks:** 49 `theorem` declarations (`grep -c "^theorem "` = 49); no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on representative theorems reports only subsets of `[propext, Classical.choice, Quot.sound]` (`edAddPointM_comm` → `[propext]`, `cipherxModeConstructors_spec` → no axioms, `a85Digits_value`/`lInsert_spec` → `[propext, Classical.choice]`, `a85DecodeStep_spec`/`listRemoveM_spec`/`rsubPatch_spec`/`hxMul32_distrib_add`/`desKeySchedule_roundtrip`/`edLeVal_natToLe`/`x25519NegBorrowAux_spec` → `[propext, Classical.choice, Quot.sound]`).

No existing file (`XDesign.lean`, `README.md`, other `Stdlib*.lean` or ledgers, stdlib sources, compiler/runtime) was modified. Only this file and this ledger were added.

## Existing coverage and what this pass adds

The requested modules already had partial coverage in the ledger set; this pass deliberately targets complementary surface and does not restate those proofs:

- `stdlib/ext/crypto/des.x`: `StdlibCrypto2.lean` sections 3/9/17 already prove bit conversion, permutations, key-schedule length/bits, S-box nibble lengths, Feistel inverse and 3DES inverse. New here: table domain bounds, all S-box entries `< 16`, in-range S-box lookup index, `des_rotate_left` getD/length/rotation-composition, and the 16-round key-schedule half rotation returns to itself.
- `stdlib/ext/crypto/ed25519.x`: `StdlibCrypto2.lean` sections 12/15/20/23 cover constants, encoding/decoding gates, point-add bounds, scalar-loop abstractions and ring laws. New here: little-endian scalar codec roundtrips, `p`/`l` arithmetic facts, and commutativity of the extended-coordinate addition formula.
- `stdlib/ext/crypto/x25519.x`: `StdlibCrypto2.lean` sections 10/20 and `StdlibCrypto5.lean` sections 5/13 cover field value laws, byte encode/decode roundtrip, clamping bit laws, ladder swaps and carry passes. New here: bytewise clamping idempotence on byte lists, exact `p` limb value, borrow-phase subtraction value law, and the inverse-exponent bit pattern.
- `stdlib/ext/crypto/cipherx.x`: `StdlibCrypto2.lean` section 14 and `StdlibCrypto5.lean` section 7 cover XOR16, CBC block transforms and roundtrips, CTR increment/XOR/involution, reader and writer state gates. New here: constructor IV gates with copied initial state, full-block gate, exact error messages and closed-writer error recording.
- `stdlib/core/text/rsub.x`: `StdlibText2.lean` section 10 covers `rsub_is_digit` and `rsub_parse_number` only. New here: opcode table, compiler emit/patch invariants, simple-node compilation shape, escape code table, and capture-array submatch slicing bounds/validity.
- `stdlib/core/data/hashx.x`: `StdlibData2.lean` section 6 covers 32-bit bounds and bounds of Murmur2/3 state loops. New here: modular algebraic laws (multiply/add associativity, distributive law, rotate direction duality).
- `stdlib/core/encoding/ascii85.x` and `stdlib/core/data/list.x`: no prior Lean model found in the existing `Stdlib*.lean` files; modelled here.

## Source under proof

- `stdlib/core/encoding/ascii85.x` (module `ascii85`, 377 lines):
  `ascii85_max_encoded_len` (47–52), `ascii85_encoded_len` (54–56),
  `ascii85_encode_bytes` chunk/digit branch and `z` shorthand (63–110),
  `ascii85_decode_raw` step/flush rules (123–169), `ascii85_corrupt_error`
  (171–176), `ascii85_decoder_write`/`read`/`finish` state shape (251–363),
  `ascii85_encoder_write`/`close` buffering (198–237).
- `stdlib/core/data/list.x` (module `list`, 119 lines):
  `list_new`/`list_len`/`list_front`/`list_back` (16–32),
  `list_push_front`/`list_push_back` (39–47),
  `list_insert_before`/`list_insert_after` (49–62), `list_remove` (64–69),
  `list_move_to_front`/`list_move_to_back` (71–85),
  `list_move_before`/`list_move_after` (87–109),
  `list_next_index`/`list_prev_index` (111–119).  `lists.insert`/`lists.remove`
  calls are modelled by the local `lInsert`/`lRemoveAt` structural functions.
- `stdlib/core/text/rsub.x` (module `rsub`, 551 lines):
  `RSUB_OP_*` constants (52–60), `rsub_emit`/`rsub_patch_first`/
  `rsub_patch_second` (66–79), `rsub_emit_node` atoms/capture (81–132),
  `rsub_compile_ast` prologue/epilogue (178–187), `rsub_parse_atom` escape
  mapping (262–278), `rsub_find_string_submatch` capture slicing (496–516).
- `stdlib/core/data/hashx.x` (module `hashx`, 219 lines):
  `HASHX_MASK32`/default seed (12–13), `hashx_mul32` (27–29),
  `hashx_add32` (31–33), `hashx_rotl32`/`hashx_rotr32` (35–43); Murmur2/3
  state helpers in the same file give context but are not re-proved here.
- `stdlib/ext/crypto/des.x` (module `des`, 294 lines):
  permutation/S-box/shift tables (40–70), S-box lookup index in `des_f`
  (204–223), `des_rotate_left` (113–122), `des_make_keys` rotation loop
  (124–163).
- `stdlib/ext/crypto/ed25519.x` (module `ed25519`, 521 lines):
  parameter construction `p = 2^255 - 19`, `l` (119–122),
  `ed25519_le_to_big` (52–62), `ed25519_big_to_le` (64–76),
  `ed25519_point_add` formula (152–167).
- `stdlib/ext/crypto/x25519.x` (module `x25519`, 336 lines):
  `x25519_fe_p` (22–32), `x25519_fe_neg` borrow loop (137–154),
  `x25519_fe_inv` exponent loop and `i != 2 and i != 4` test (209–220),
  `x25519_clamp` (236–241).
- `stdlib/ext/crypto/cipherx.x` (module `cipherx`, 183 lines):
  CBC/CTR constructor gates and messages (38–43, 95–101), full-block gate
  (59–63), closed-writer write branch and messages (143–148), error strings
  (40, 62, 97, 145).

## Model conventions and assumptions

- Bytes are `List Nat`; values read from bytes are masked with `&&& 255`.
  Mathematical arithmetic uses `Nat`; source signed `integer` indices/lengths
  are modelled as `Int` where out-of-range/negative checks matter, with
  bounds converted to `Nat` via `toNat` only after the check (and `omega`
  proves the side conditions).
- The source `Result<T, Error>` is modelled as `Option` for constructors and
  gates, or as explicit `Opt`/tuple returns; error payloads are modelled by
  small records carrying the source kind string and message string. Runtime
  error allocation and `ErrorKind` constructors themselves are not modelled.
- Loops become structural recursion over lists/fuel/index; mutable records
  become pure updated values returned alongside results. No aliasing, heap
  identity, concurrency, GC, or actual runtime FFI is modelled.
- `a85EncodeChunk` models one source chunk of length 1–4 (`remaining` case);
  the `z` shorthand is modelled only for a full 4-byte zero group, matching
  `if v == 0 and remaining >= 4` when `remaining <= 4`. `a85ChunkValue`
  accumulates big-endian bytes modulo `2^32`; `a85Digits` is the base-85
  expansion; `a85DecodeStep` models one `while i < n` iteration and returns
  `none` for the corrupt branch. `a85PadAux`/`a85FlushBytes` model the flush
  padding and high-byte output of `ascii85_decode_raw`.
- `list.x`: `List` records carry a vestigial `head : integer` field that is
  only initialised to 0 in source and never read; the model ignores `head`
  and treats the item sequence as the state. `lInsert` is structural list
  insertion at `idx` (append when `idx > length`, as enforced by source
  clamps for `insert_before`/`insert_after` and used by the move helpers).
  `lRemoveAt` returns `none` out of range. Source-level clamp computations are
  encoded in `lIdxBefore`, `lIdxAfter`, `lIdxMoveBefore`, `lIdxMoveAfter`.
- `rsub.x`: `RSubSimple` and `rsubEmitSimple` model only the atomic/capture
  subset of `RSubExpr` (`empty`, `set`, `bol`, `eol`, `capture`), not `seq`,
  `alt` or `repeat`. `rsubPatchFirstList`/`rsubPatchSecondList` model the two
  mutable-instruction patch operations via recursive list update. The escape
  mapping models the single-character `\n \r \t \f \v \x` branch of
  `rsub_parse_atom` (not shorthand classes). `rsubSubmatchGroup` models the
  capture-array `group*2`/`group*2+1` slice selection in
  `rsub_find_string_submatch` (`text[from start until end]` as
  `take (stop - start) (drop start text)`), keeping the source's
  validity guard.
- `hashx.x`: 32-bit operations are modelled as masked `Nat` arithmetic;
  `hxMul32_eq_mod`/`hxAdd32_eq_mod` establish correspondence with mod-2^32
  arithmetic. The source's signed 64-bit `integer`/`wrapping_mul` and
  arithmetic-shift conventions are abstracted to these 32-bit bit-pattern
  operations; rotation counts are restricted to `0 ≤ c ≤ 32` in the
  duality theorem.
- `des.x`: tables are copied byte-for-byte from source. `desRotateLeft` is
  the source's index-map rotation `(i + count) % length`; `desShiftSum` is
  the fold of `desShifts` (1,1,2,2,...,1,2,2,2,2,2,2,1); `desRotateFold`
  models the repeated `c = rotate_left(c, shift); d = rotate_left(d, shift)`
  updates for the two 28-bit halves (PC-2 subkey emission is not included in
  this model). `desSBoxIndex` models `box*64 + row*16 + col`.
- `ed25519.x`: `edLeVal` models the little-endian fold of
  `ed25519_le_to_big`, `edNatToLeAux` the repeated `%256`/`/256` emission of
  `ed25519_big_to_le`; the roundtrips assume byte entries `< 256`.
  `edAddPointM` models the extended-coordinate formulas modulo `p`, with the
  source's `(first.t * d2) * second.t` re-associated to `d2 * (P.t * Q.t)`
  modulo `p` (equivalent under the modular reduction performed by the
  source); coordinates are `Nat` representatives.
- `x25519.x`: `xClampByte i b` models position `0`/`31` masks and identity
  elsewhere on masked bytes; `xClampList` applies it over a list
  (source scalars are 32 bytes; the list theorem holds for arbitrary list
  length). `x25519FePList` is the source 16-limb prime
  `[65517] ++ replicate 14 65535 ++ [32767]`, with value sum
  `Σ limb_i · 65536^i`. `x25519NegBorrowAux` models only the borrow-loop phase
  of `x25519_fe_neg` (before the call to `x25519_fe_normalize`), using
  `ai + borrow ≤ pi` as the Nat-side non-negative test. `x25519InvExpBits`
  models the loop indices `254..0` on which `x25519_fe_inv` multiplies by `a`
  (all except `i = 2` and `i = 4`).
- `cipherx.x`: `CxModeM`, `CxStreamM` and `CxWriterM` model only the record
  fields needed by constructor/gate contracts; `iv` is copied by value in
  the pure model (snapshot semantics of `bytes.copy`). Error records model
  `kind`/`message` strings exactly, not the full `Error` structure.

## Theorem list (49)

**ascii85 length, chunk and decode helpers (11):** `a85MaxEncodedLen_spec` (negative guard + non-negative formula), `a85EncodedLen_laws` (monotonicity and `n ≤ encoded_len`), `a85Digits_lt_85`, `a85Digits_value` (base-85 reconstruction for `v < 85^5`), `a85EncodeChunk_zero_cases` (`[0,0,0,0] → "z"`, `[0] → "!!"`), `a85EncodeChunk_length`, `a85EncodeChunk_chars` (output is `z` or digits `33..117`), `a85DecodeStep_spec` (space, `z` boundary/mid-group, digit accumulation, invalid byte cases), `a85FlushBytes_spec` (length `nb - 1` and byte range for `2 ≤ nb ≤ 4`), `a85CorruptError_spec` (exact kind/message/code), `a85EncWriteAux_buf_lt_four` (encoder residual buffer stays `< 4`).

**list operations and clamps (7):** `lInsert_spec` (length, membership, inserted-at-`idx` read-back), `lRemoveAt_spec` (successful removal length/read-back and `isSome ↔ in range`), `listRemoveM_spec` (in-range length/read-back and out-of-range `(0,l)`), `listMoveToFrontM_spec` (length and head = returned value), `listMoveToBackM_spec` (length and last = returned value), `listInsertMove_lengths` (source insert before/after and move before/after length laws), `listNextPrev_spec` (next/prev formulas and in-range inverse).

**rsub compiler, escapes and submatch slicing (6):** `rsubOpTable_spec` (opcode table equals `range 9`, membership `↔ op ≤ 8`), `rsubEmit_spec` (emitted instruction appended, index/length/nextLoop), `rsubPatch_spec` (arg1/arg2 patch length/read-back/nextLoop for first and second fields), `rsubCompileSimple_spec` (SAVE/emit/SAVE/MATCH shape, groups, loop count, capture emission shape), `rsubEscapeCode_spec` (`\n\r\t\f\v` codes and identity otherwise), `rsubSubmatchStrings_spec` (group count, slice length bound, valid-capture exact slice).

**hashx 32-bit algebra (6):** `hxMul32_eq_mod`, `hxAdd32_eq_mod`, `hxMul32_assoc`, `hxAdd32_assoc`, `hxMul32_distrib_add`, `hxRotr32_eq_rotl32_comp`.

**DES tables, S-box index and key-schedule rotation (6):** `desPermutationTable_domains` (expansion `< 32`, P `< 32`, PC-1 `< 64`, PC-2 `< 56`), `desSboxes_lt_16` (all 512 entries `< 16`), `desSboxIndex_lt` (8 boxes over bits `< 2` yield index `< 512`), `desRotateLeft_spec` (length and `getD` index map), `desRotateLeft_comp` (rotation composition), `desKeySchedule_roundtrip` (16 shift rounds sum to 28 and return a 28-bit half to itself).

**Ed25519 constants, scalar codec and point addition (4):** `ed25519_constants_spec` (`p % 8 = 5`, `2^252 < l < 2^253`, `(p-1)/4 = 2^253 - 5`), `edLeVal_natToLe`, `edNatToLeAux_leVal`, `edAddPointM_comm`.

**X25519 clamping, limbs, borrow and inverse exponent (5):** `xClampByte_spec` (byte range and idempotence), `xClampList_idempotent`, `x25519FePList_spec` (length 16 and limb value `2^255 - 19`), `x25519NegBorrowAux_spec` (limbwise `a ≤ p` borrow phase yields zero borrow and value difference), `x25519InvExponent_spec` (253 multiply bits and exponent `2^255 - 21`).

**cipherx constructor gates and errors (4):** `cipherxModeConstructors_spec` (CBC/CTR IV length gates, copied IV/counter, decrypt flag, empty keystream/position 0), `cipherxErrorMessages_spec` (IV/full-block/closed-writer kind and message strings), `cipherxCbcBlockGate_spec` (block-length `% 16` gate), `cipherxWriterWriteGate_spec` (closed writer sets `err` and returns none; open passes through).

## Key laws

- **ascii85:** max length is `0` for negative source lengths and the guarded `(n+3)/4*5` formula otherwise; encoded length is monotone and a lower bound on itself; 5 base-85 digits of a `< 85^5` value reconstruct it exactly (`a85Digits_value`); a full zero group uses `z` while a partial zero group does not; chunk output characters stay in the Go ASCII85 alphabet; decode step reproduces whitespace skip, boundary-only `z`, uint32 wraparound accumulation and corrupt rejection; partial flush emits exactly `nb-1` high bytes; encoder streaming keeps the residual buffer below 4 bytes.
- **list:** insert adds one element and preserves membership (up to the new value), with read-back at a valid clamped index; removal returns the value at an in-range index, shrinks by one, leaves out-of-range calls as `(0, l)`; move-to-front/back preserve length and expose the moved value at head/back; source insert-before/after and move-before/after preserve `+1` / same length; next/prev index are mutual inverses in the valid range.
- **rsub:** opcode table is `0..8`; emit appends and returns the old length without losing next-loop state; patches preserve instruction count and nextLoop and rewrite only the selected `arg1`/`arg2` at the target index; simple-node compilation has the exact `SAVE 0; body; SAVE 1; MATCH` skeleton; `\n\r\t\f\v` map to `10,13,9,12,11` and other bytes pass through; submatch strings enumerate `caps.length / 2` groups, each piece is within text length, and a valid capture pair slices exactly `drop start |> take (stop - start)`.
- **hashx:** masked multiply/add correspond to multiplication/addition modulo `2^32`; both are associative, multiplication distributes over addition, and rotation right by `c` equals rotation left by `32 - c` for `c ≤ 32`.
- **des:** every permutation table stays within its source bit width; S-box entries all fit a nibble; valid 6-bit chunk inputs stay inside the 512-entry S-box array; rotate is the expected indexed rotation, composes additively in the count, and the 16 DES shifts sum to 28, so a 28-bit half returns unchanged after the key schedule's shift passes.
- **ed25519:** parameter arithmetic facts hold; little-endian bytes `< 256` serialize and deserialize back to the original bytes, and the little-endian fold of the serialization is modular (`v % 256^n`); the extended-coordinate addition formula is symmetric in its two point arguments modulo `p`.
- **x25519:** byte clamping is idempotent and stays in byte range; source `p` limbs evaluate to `2^255 - 19`; the negative-limb borrow loop over limbwise-bounded inputs returns zero borrow and the exact limbwise difference value; the inversion loop's multiply bits enumerate 253 bits whose powers sum to `2^255 - 21` (`p - 2`).
- **cipherx:** CBC/CTR constructors accept only 16-byte IVs, snapshot the IV/counter and set empty keystream/zero position; full-block mode accepts multiples of 16; error records carry the exact source strings; closed-writer write records the error and returns no write result while open writers pass through.

## Gaps / simplifications (honest)

- **ascii85:** the full decode loop `ascii85_decode_raw` and `ascii85_decode_partial` error-offset convention (including `nb == 1` reporting `n = len(raw)`) are not proved as a whole-loop theorem; only the per-step rules, flush bytes and corrupt error record are modelled. The streaming decoder state machine (`ascii85_decoder_read`/`finish`) and reader/writer IO results are not modelled in this file. `ascii85_encode`'s `bytes.to_string` failure branch and UTF-8 validation are omitted. `a85EncodeChunk` is stated for arbitrary lists but matches source chunks only for 1–4 bytes; the source `remaining >= 4` condition is represented as `length = 4` (equivalent in that chunk domain). `a85EncodeChunk_length` is stated for all list lengths but the `z` condition uses `length = 4`; source loop-level output concatenation order is not proved. Byte masking is applied through `&&& 255`; values >255 are outside source byte invariants.
- **list:** the unread `head` record field is not modelled; `list_init`, `list_new` and `list_len` are only represented by empty-list/length definitions without separate contracts. `listMoveBeforeM`/`MoveAfterM` only prove length preservation, not the exact relative ordering after moves or the clamped target position; insert-before/after only prove length (and `lInsert_spec` gives insert semantics before clamping, but the clamp bound `lIdxBefore/After ≤ length` is not separately proved as a theorem). `list_push_front`/`list_push_back` return records are represented by returned list constructors without separate element/record contracts. Integer arithmetic is unbounded `Int`; 64-bit signed overflow is not modelled. `lists.insert`/`lists.remove` implementations are abstracted by `lInsert`/`lRemoveAt`.
- **rsub:** only the simple AST subset is compiled; `seq`, `alt`, `repeat` (marked/check loops, SPLIT/JUMP patching, minimum/maximum optionals), group parsing in `rsub_parse_atom`, `rsub_parse_repeat`, full parser control flow and the backtracking VM `rsub_run_at`/`rsub_find_captures` are not proved here. Escape shorthand classes (`\d \w \s` and negations) are not modelled; only the single-character escape code mapping. `rsubSubmatchGroup` uses the capture array after matching (the source groups loop) but does not model capture initialization to `-1`, trailing missing pairs or string/bytes conversion; no engine soundness/completeness for regex matching is claimed.
- **hashx:** the Murmur2/Murmur3 block/tail loops and byte loads are not re-proved in this pass (bounds were covered in `StdlibData2.lean`); only helper algebra modulo `2^32` is proved. Signed X `integer` behavior (negative values, arithmetic right shifts), rotation counts outside `0..32`, and `hashx_load_le32` bit-disjointness equality are not modelled. `hxRotl32`/`hxRotr32` use `Nat` shifts followed by mask; equivalence to a 32-bit rotate for counts >32 is not claimed.
- **des:** only pure table domains, S-box entry bound/index, rotation spec/composition and the 16-round shift-sum roundtrip are proved here. Exact S-box substitution, PC-1/PC-2 permutation compositions, subkey contents, Feistel round inverses, DES/3DES encryption correctness and key-size error construction are left to `StdlibCrypto2.lean` or not modelled in this pass. `desKeySchedule_roundtrip` tracks only the 28-bit half rotation; it does not show emitted subkey bytes. Table domain proofs use bounded `List.range` + `decide` checks on literal copied tables. Empty-list rotation is vacuous and not separately discussed.
- **ed25519:** scalar codec roundtrips assume every input byte is `< 256`; no sign/scalar canonicality, `expand_seed` SHA-512 behavior, point encoding/decoding, scalar multiplication loop, curve equation or group-law completeness is proved in this file (some are in `StdlibCrypto2.lean`, but not imported). `edAddPointM_comm` is formula symmetry only, assuming the source's modulo-`p` representative arithmetic; it does not prove associativity or identity/inverse laws. `ed25519_constants_spec` verifies decimal literal/arithmetic facts by kernel reduction.
- **x25519:** clamping list idempotence does not require length 32 and is not a full scalar-mult input contract; the borrow theorem is restricted to limbwise `a_i ≤ p_i` and models the pre-normalization subtraction loop only (`x25519_fe_neg` then calls `x25519_fe_normalize`; normalization value preservation is in `StdlibCrypto5.lean`). The inverse exponent theorem checks bit positions/length and exponent sum, not the correctness of the field inversion algorithm or ladder scalar multiplication. `x25519FePList_spec` verifies the source limb literal vs `2^255 - 19`.
- **cipherx:** constructor and gate contracts do not model the full CBC/CTR encryption loops in this file (covered in `StdlibCrypto2.lean`/`StdlibCrypto5.lean`); copied IV/counter is value snapshot semantics, not `bytes.copy` aliasing. Writer gate covers the closed branch only; open-write IO failure, error propagation from block cipher/IO, and close idempotence remain in the existing ledgers. Error kind strings are modelled as `"invalid_input"` labels, not the full `ErrorKind` type.
