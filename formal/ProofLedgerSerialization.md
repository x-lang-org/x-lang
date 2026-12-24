# X Stdlib Serialization Proof Ledger (Lean 4.37.1)

Machine-checked Lean 4 models and proofs for X's serialization and encoding
standard-library modules, in:

- `formal/XDesign/StdlibSerialization.lean` (namespace `XDesign.Stdlib.Serialization`, 139 public theorems/lemmas at the original round, now **194**; plus 3 private helper theorems)

Target X sources:

- `stdlib/core/encoding/base32.x`
- `stdlib/core/encoding/ascii85.x`
- `stdlib/core/encoding/pem.x`
- `stdlib/core/data/csv.x`
- `stdlib/core/data/json.x` (number grammar / string escaping counterparts)
- `stdlib/core/data/jsoncore.x` (quote/unquote, HTML escaping)

No Mathlib; no `sorry`, no `admit`, no custom `axiom`. The file uses only
Lean 4 core and was built with Lean 4.37.1 / Lake.

## Build and axiom check

Exact build command (from `formal/`):

```
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake build XDesign.StdlibSerialization
```

Result: `Build completed successfully (4 jobs).` Only style warnings
(deprecated `if_pos`/`if_neg`/`if_true`/`if_false` names and a few unused simp
arguments) are emitted; there are no errors. The second-round additions were
also checked directly with `lake env lean XDesign/StdlibSerialization.lean`
(exit 0).

Axiom dependencies were inspected with `#print axioms` in a temporary file
(removed afterwards). Every theorem depends at most on Lean's standard logical
axioms `[propext, Classical.choice, Quot.sound]`; several are axiom-free.
Representative output:

- `b32DecVal_encVal`: `[propext, Classical.choice]`
- `b32DecodeDigits_block5`: `[propext, Classical.choice, Quot.sound]`
- `b32Encode_std_A`: `[propext, Classical.choice]`
- `b32Decode_std_A`: no axioms
- `a85FoldFacts`, `a85DecodeChunk_block4`: `[propext, Classical.choice, Quot.sound]`
- `a85Decode_Man`, `a85Decode_reject_overflow`: no axioms
- `csvParseField_format_eof`, `csvParseField_format_delim`,
  `csvQuotedAux_escape`: `[propext, Classical.choice, Quot.sound]`
- `jsonUnquote_quote`, `jsonEscapeHtml_no_specials`: `[propext, Classical.choice, Quot.sound]`
- `jsonTakeDigits_split`: no axioms
- `jsonParseNumber_accepts`, `jsonParseNumber_rejects`: `[propext, Classical.choice]`
- `pemSplitLines_render`, `pemParseHeaders_format`: `[propext]`
- `pemChunks64_flatten`, `pemDecodeLines_encode_no_headers`,
  `pemDecodeBlock_roundtrip`: `[propext, Classical.choice, Quot.sound]`

## Model conventions

- Bytes, character codes and encoded text are `List Nat`.
- Errors (`Result.error`, invalid input) are represented as `none`; success as
  `some`.
- X loops over indices and mutable buffers are reformulated as structural
  recursion over lists, with explicit state threaded through parameters.
- Byte-range hypotheses (`b < 256`) are explicit theorem premises.
- Models follow the X source branch-for-branch at the level documented below;
  simplifications and gaps are listed per module.

## 1. Base32 (`stdlib/core/encoding/base32.x`)

Modelled functions/definitions:

- `b32FindIdx`, `b32DecVal` (`base32_decode_value`, including lowercase
  fallback), `b32EncVal` (`base32_encode_value`).
- Standard and extended-hex alphabets `b32StdAlphabet`, `b32HexAlphabet`.
- `b32DigitAt`, `b32DigitsOf`: 5-bit fields of a 40-bit value.
- `B32Phase` and `b32DecodeLoop`: exact pending-bit accumulation loop of
  `base32_decode` (`buffer := buffer * 32 + d; bits += 5`, emit
  `(buffer >> (bits - 8)) & 255` when `bits >= 8`), with the phase constructor
  encoding the pending bit count `0..7`. `b32DecodeDigits` implements the
  final `bits >= 5` and non-zero trailing-bit checks.
- `b32BlockVal`, `b32BlockValue`, `b32EncodeBlock`, `b32Encode` (5-byte
  chunking and `=` padding), `b32StripText` (newline/padding skipping and
  alphabet lookup), `b32DecodeText`.

Main theorems:

- `b32DecVal_encVal`: alphabet round-trip for any `Nodup` alphabet
  (`decode(encode i) = some i`); `b32StdAlphabet_valid` and
  `b32HexAlphabet_valid` verify both alphabets are duplicate-free of length 32.
- `b32DecodeLoop_block1`..`b32DecodeLoop_block5`: for every block of 1..5
  bytes, the decoder loop from any initial buffer `A` emits exactly the
  original bytes, leaves the expected pending phase (`b2`, `b4`, `b1`, `b3`,
  `b0` respectively), and its pending bits are zero. These are proven by
  unfolding the actual loop and linear/modular arithmetic (`omega`) on the
  40-bit block value.
- `b32DecodeDigits_block1`..`b32DecodeDigits_block5`: block-level acceptance
  through the full final checks.
- Rejection: `b32DecodeDigits_reject_single` (`bits >= 5`),
  `b32DecodeDigits_reject_trailing_bits` (non-zero trailing bits), and
  `b32Decode_reject_invalid_char_std` (invalid character).
- RFC 4648 test vector: `b32Encode_std_A` (`"A"` -> `"IE======"`) and
  `b32Decode_std_A` (`"IE======"` -> `some [65]`).
- Second-round text-level round-trip: `b32EncVal_getElem`,
  `b32StripText_cons`, `b32StripText_replicate_pad`, `b32StripText_append`,
  `b32StripText_encDigits`, `b32DigitsOf_lt`, `b32StripText_encodeBlock`,
  `b32StripText_encode` show that stripping the encoded text (including
  padding) yields exactly `b32DigitsChunks data` for arbitrary byte lists.
  `b32DecodeLoop_cons`, `b32DecodeLoop_eight`, `b32_fold_eight`,
  `b32DecodeLoop_block5_append`, `b32DecodeLoop_chunks`, and
  `b32DecodeText_encode` lift the block decoder through arbitrary sequences of
  blocks/partial final blocks: `b32DecodeText alpha pad true
  (b32Encode alpha pad true data) = some data` for every byte list `data`
  (with a valid 32-character `Nodup` alphabet whose characters are neither
  padding nor CR/LF).

Assumptions and simplifications:

- `b32EncodeBlock` uses the equivalent closed form "top `ceil(8k/5)` base-32
  digits of the left-aligned 40-bit value" instead of the nested bit-buffer
  loop; equivalence of this formula with the loop for every `k` was not
  separately proved (it is checked by the block decode lemmas and vectors).
- `b32DecodeLoop` models the decoder's bit accumulator exactly, but
  `b32StripText` validation order (e.g. `saw_padding` with `NO_PADDING`) is
  simplified.
- Not proved: lowercase-input decoding path (the alphabet model supports it
  but round-trip is stated for caller-supplied `Nodup` alphabets);
  `base32_new_encoding` uniqueness; negative length guards in
  `base32_encoded_len`/`base32_decoded_len`; `append_*` and `decode_string`
  wrappers; padding-length formula beyond the block theorem.

## 2. Ascii85 (`stdlib/core/encoding/ascii85.x`)

Modelled functions/definitions:

- `a85DigitAt`, `a85RawDigits`, `a85Digits`: base-85 digits of a 32-bit group.
- `a85BlockVal`, `a85BlockValue`, `a85EncodeBlock`, `a85Encode`: 4-byte groups,
  `'z'` shorthand for an all-zero full group, `k+1` digits for a final partial
  group of `k` bytes.
- `a85IsSpace`, `a85Pad` (pad final partial chunk with digit 84), `a85Val`,
  `a85BytesFrom`, `a85Bytes`, `a85DecodeChunk` (length-1 rejection and
  `> 2^32 - 1` overflow rejection), `a85DecodeAux`, `a85Decode` (with
  `flush = true` fixed).

Main theorems:

- `a85FoldFacts`: exact base-85 fold identities for the top 2..5 digits of a
  value below `85^5`.
- `a85Val_raw2`..`a85Val_raw5`: padded partial-chunk value equals
  `v - v % 85^(5-m) + (85^(5-m) - 1)`; full 5-digit value equals `v`.
- `a85DecodeChunk_raw2`..`a85DecodeChunk_raw5`: for any 32-bit-representable
  value below `85^5` satisfying the `2^32 - 1` bound, the decoder chunk
  result is the corresponding big-endian bytes.
- `a85DecodeChunk_block1`..`a85DecodeChunk_block4`: full round-trip of the
  encoder's digit groups (1, 2, 3, and 4 input bytes) through `a85DecodeChunk`,
  including padded-final-chunk handling.
- Rejection: `a85Decode_z` (`'z'` -> four zero bytes),
  `a85Decode_reject_char`, `a85Decode_reject_char_high` (outside `'!'..'u'`),
  `a85Decode_reject_overflow` (five `'u'` digits overflow), and
  `a85Decode_reject_single_33` (single trailing digit).
- Vector: `a85Encode_Man` and `a85Decode_Man` (`"Man "` <-> `"9jqo^"`).
- Second-round text-level round-trip: `a85IsSpace_false_of_range`,
  `a85DigitAt_lt_85`, `a85Digits_eq_five/two/three/four`,
  `a85DecodeAux_digit_step`, `a85DecodeAux_fifth`,
  `a85DecodeAux_block4_zero`, `a85DecodeAux_block4_nonzero`,
  `a85DecodeAux_block4`, `a85DecodeAux_partial1/2/3`, and
  `a85Decode_encode` establish `a85Decode (a85Encode data) = some data` for
  arbitrary byte lists `data` (`∀ b ∈ data, b < 256`).

Assumptions and gaps:

- `flush = false` behaviour, stream encoder/decoder records
  (`Ascii85Encoder`, `Ascii85Decoder`), `ascii85_encoded_len` /
  `ascii85_max_encoded_len`, and whitespace-skipping behaviour on arbitrary
  malformed input are not fully proved. The text-level round-trip above covers
  the encoder's own output (which contains no whitespace).
- The encoder formula again uses the closed-form base-85 digits rather than
  the source's intermediate digit loop; equivalence is covered by block lemmas
  rather than a separate encoder-loop theorem.

**Later source update (Go semantics):** `stdlib/core/encoding/ascii85.x` was rewritten after this Lean model to match Go `encoding/ascii85` more closely: decoding now ignores only bytes `<= 32`, returns Go's `CorruptInputError` text and 0-based offset in `Error.code` (flush-time single-digit offset is `len(text)`), rejects `z` except at group boundaries, allows Go's `uint32` wraparound during digit accumulation (no overflow rejection), returns no partial output on error, and adds Go-style streaming encoder/decoder records (`encoder_write`/`encoder_close`, `decoder_write`/`decoder_read`/`decoder_close`). The Lean model's `a85Decode_reject_overflow` and partial-output / error-offset assumptions predate the rewrite and no longer describe the new source behavior; the new behavior is covered by `test/stdlib/ascii85_go_test.x` (Go reference vectors) and has not yet been re-formalized.

## 3. CSV (`stdlib/core/data/csv.x`)

Modelled functions/definitions:

- `csvValidateDelimiter` (`csv_validate_delimiter`).
- `csvNeedsQuote`, `csvClean`, `csvEscape`, `csvFormatField`: quoting decision,
  quote doubling, and field formatting.
- `csvAfterClose`, `csvQuotedAux`, `csvBareAux`, `csvParseField`: exact
  field-level scanner branches for quoted fields (doubled quotes, CRLF/LF/EOF
  termination, unexpected-character rejection), unquoted fields (bare-quote
  rejection, lone CR copied, CRLF/LF delimiter termination), and field
  dispatch.

Main theorems:

- `csvValidateDelimiter_iff`: delimiter is valid iff it is not `"`, LF, or CR.
- `csvNeedsQuote_false_of_clean` and `csvClean_of_needsQuote_false`: a field
  needs quoting exactly when it contains delimiter/quote/LF/CR.
- `csvQuotedAux_escape`: scanning an escaped quoted field body followed by its
  closing quote and a terminator yields the original field and hands the
  terminator to `csvAfterClose`.
- `csvBareAux_clean`: an unquoted clean field is copied verbatim and scanning
  resumes at the terminator.
- `csvParseField_format_eof`: field round-trip at end of input.
- `csvParseField_format_delim`: field round-trip before a delimiter.
- Rejection: `csvQuotedAux_unterminated` (unterminated quote),
  `csvBareAux_reject_quote` (bare quote in unquoted field),
  `csvAfterClose_reject` (unexpected character after closing quote).

Assumptions and gaps:

- The parser model starts at the field level. Full record parsing
  (`csv_parse` record loop, row assembly, equal-width validation), record
  separators/trailing-terminator rules, and the whole-row
  `parse(format(rows))` round-trip are not modeled/proved.
- Only LF-line-ending formatting is modeled; `csv_format`'s `line_ending`
  parameter, CRLF output, and delimiter/line-ending runtime failure wrapper are
  not modeled. CR-bearing fields are accepted inside quotes by the scanner,
  but complete CRLF matrix coverage is not proved.
- Theorems require delimiter `d != 34` and `d != 10` (as ensured by
  `csvValidateDelimiter`); the invalid-delimiter error return of `csv_parse`
  is proved separately at the boolean check level.

## 4. JSON (`stdlib/core/data/json.x`, `jsoncore.x`)

Modelled functions/definitions:

- `jsonQuoteChar`, `jsonQuoteEsc`, `jsonQuote`: exact `jsoncore_quote`
  escaping (`"`, `\`, LF, CR, TAB only; other characters copied raw).
- `jsonUnquoteBody`, `jsonUnquote`, `jsonUnescapeChar`: string scanner and
  unescape table for the modeled escape set.
- `jsonEscapeHtml`: `jsoncore_escape_for_html` (`<`, `>`, `&` to `\u003c`,
  `\u003e`, `\u0026`).
- JSON number grammar model: `jsonIsDigit`, `jsonTakeDigits`,
  `jsonParseIntPart`, `jsonParseFrac`, `jsonParseExp`, `jsonParseNumber`
  (optional sign, leading-zero rejection, fraction, exponent with optional
  sign, digit-preserving prefix/suffix output).

Main theorems:

- `jsonUnquoteBody_cons_ne`, `jsonUnquoteBody_quoteChar`,
  `jsonUnquoteBody_quoteEsc`: unescaping the quoted body recovers the original
  characters.
- `jsonUnquote_quote`: `jsonUnquote (jsonQuote s) = some s` for arbitrary
  character lists (all quoting/unescaping pairs round-trip).
- `jsonQuote_delimited`: quoted output is enclosed in double quotes.
- `jsonEscapeHtml_no_specials`: HTML-escaped output contains no raw `<`, `>`,
  or `&`.
- `jsonTakeDigits_split`: digit scanning returns a prefix/suffix split of the
  input.
- `jsonParseNumber_accepts`: concrete acceptance of `"0"`, `"12"`,
  `"-12.5e+3"`, `"1E9"`, `"0.5"`.
- `jsonParseNumber_rejects`: concrete rejection of `"01"`, `"+1"`, `"-"`,
  `"1."`, `"1e"`, `"1e+"`, `"-00"`.
- Second-round grammar characterization: predicate definitions
  `jsonNotDigitStart`, `JsonIntPart`, `JsonOptFrac`, `JsonExpDigits`,
  `JsonOptExp`, `JsonNumberTail`, `JsonNumberText`, and helpers
  `jsonExpSignSplit`, `jsonParseNumberTail`. Theorems
  `jsonIsDigit_true_iff'`, `jsonIsDigit_false_iff`,
  `jsonTakeDigits_digits_stop/digits/notDigitStart`,
  `jsonParseIntPart_some_props/accepts_append/complete`,
  `jsonParseFrac_some_props/accepts_append/complete/notDigitStart`,
  `jsonParseExp_cons_eq/some_props/notDigitStart/accepts_append/complete`,
  `jsonParseNumber_some_props`, `jsonParseNumberTail_some_props`,
  `jsonParseNumberTail_accepts`, and `jsonParseNumber_complete_iff` show:
  any successful parse splits `input = num ++ r` with `JsonNumberText num` and
  a non-digit-start suffix `r`, and `jsonParseNumber input = some (input, [])`
  iff `input` satisfies the complete JSON number grammar.

Assumptions and gaps:

- `\uXXXX` escapes and surrogate pairs in `json_parse_string` /
  `jsoncore_unquote` are not modeled. The model's unquote treats an unknown
  escape (including `\u`) as the raw escaped letter sequence (matching
  `jsoncore_unquote`'s fallback branch for non-`u` escapes), so JSON inputs
  with `\u` are outside the proved round-trip domain (quotes produced by
  `jsoncore_quote` never emit `\u`, so the quote/unquote round-trip is
  unaffected).
- `json_write_string`'s extra `\b`, `\f`, `\u00XX` escaping (used by
  `json_stringify`) is not modeled; `jsoncore_quote` is the modeled source.
- The number grammar is a syntactic acceptance/split characterization only:
  numeric range/value conversion, exponent overflow, whitespace/context
  checks, and the full `json_parse` number pipeline are not modelled or proved.
  The former arbitrary-number split/round-trip gap is closed by
  `jsonParseNumber_some_props` and `jsonParseNumber_complete_iff`.
- The full JSON value parser/serializer (`json_parse`, arrays, objects,
  duplicate-key rejection, whitespace/trailing-input checks, string
  parse/write, pretty printing), `jsoncore` error records/strings,
  `jsoncore_escape_for_js`, `jsonio`, `jsontext`, `jsonx`, `jsoncompat`, and
  `jsonv2` are not covered.

## 5. PEM (`stdlib/core/encoding/pem.x`)

Modelled functions/definitions:

- `pemBeginPrefix`, `pemEndPrefix`, `pemDashes`, `PemBlock`,
  `pemHeaderLine`.
- `pemChunks64Aux`, `pemChunks64` (64-column body wrapping),
  `pemRenderLines`, `pemSplitLinesAux`, `pemSplitLines` (LF line rendering and
  splitting).
- `pemEncodeLines`: BEGIN line, formatted headers, blank separator when
  headers exist, body lines, END line.
- `pemDropPrefix`, `pemBeginType` (BEGIN-line type extraction and ending
  dashes check), `pemDropSpaces`, `pemSplitColon` (colon split + space
  skipping), `pemParseHeaders`, `pemEndLine`, `pemCollectBody`,
  `pemFindBegin`, `pemDecodeLines`, and `pemDecodeBlock` (final `base64`
  decode parameterized as a function).

Main theorems:

- `pemChunks64Aux_flatten`, `pemChunks64_flatten`: concatenating the 64-column
  body chunks recovers the base64 body exactly.
- `pemChunks64Aux_chars`, `pemChunks64_chars`,
  `pemChunks64Aux_nonempty`, `pemChunks64_nonempty`: chunk characters come
  from the input body and chunks are non-empty.
- `pemSplitLinesAux_line`, `pemSplitLines_render`: rendering lines with LF and
  splitting on LF recovers the line list for LF-free lines.
- `pemDropPrefix_append`, `pemDashes_reverse`, `pemBeginType_begin`: a
  BEGIN line built by the encoder extracts its block type exactly.
- `pemDropSpaces_of_not_space`, `pemSplitColon_append`,
  `pemSplitColon_none_of_no_colon`: header-line colon/space splitting is the
  inverse of formatted `key: value` lines, and colon-free lines are rejected
  as headers.
- `pemParseHeaders_format`: the header parser inverts the formatted header
  block (header lines, optional blank separator, then either end of input or a
  non-header line) for arbitrary header lists satisfying the key/leading-space
  conditions.
- `pemCollectBody_chunks`: body collection stops at the matching END line and
  concatenates preceding chunks.
- `pemDecodeLines_encode_no_headers`: `pemDecodeLines` inverts
  `pemEncodeLines typ [] b64` for headerless blocks, returning the original
  type, empty header list, and exact base64 body text.
- `pemDecodeBlock_roundtrip`: end-to-end PEM round-trip for headerless blocks
  conditional on the base64 decoding contract
  `b64decode b64 = some data`.
- Second-round header-bearing round-trip: `pemChunks64_nil`,
  `pemDecodeLines_encode_headers`, and `pemDecodeBlock_roundtrip_headers`
  extend the line-level and conditional block-level round-trip to arbitrary
  header lists satisfying the parser's key/leading-space conditions (with the
  encoded header block including the blank separator line).

Assumptions and gaps:

- The base64 layer is abstracted: `pemDecodeBlock_roundtrip` takes an arbitrary
  `b64decode : List Nat -> Option (List Nat)` and a hypothesis
  `b64decode b64 = some data`; it is not instantiated with a proved base64
  encoder/decoder round-trip (Base64 remains in `StdlibBase64.lean`, which has
  only partial proofs, now extended with 17 `Base64X` theorems for arbitrary
  alphabets, strict tails, newline stripping, and Go length formulas; the
  stateful quantum offset loop is covered by `test/stdlib/base64x_go_test.x`).
- Header-bearing decode is now assembled in `pemDecodeLines_encode_headers`
  and `pemDecodeBlock_roundtrip_headers` under the stated key/value character
  restrictions; blocks with headers/type/text containing line breaks or
  colons outside those hypotheses remain outside the model.
- Simplifications in the line-level decoder model: END-line detection uses
  exact line equality `l == pemEndLine typ` (X uses a prefix check), body
  lines are concatenated directly instead of filtering only base64 alphabet
  characters (`pem.x:169-176`), and CR stripping from CRLF lines is not
  modeled (theorems assume LF-only rendered lines / line lists).
- The string-level `pem_encode_block_text`/`pem_decode` wrappers' string
  builder mechanics, `Option` error-reporting detail, and blocks whose
  headers/type/data contain line-breaking or colon characters outside the
  stated hypotheses are not modeled.

## Coverage summary

| X module | Modeled | Main proved contracts | Key gaps |
| --- | --- | --- | --- |
| `encoding/base32.x` | alphabet lookup/encode values; phase-based decode loop; block encoder; text strip/decode helpers | alphabet round-trip; 1..5-byte block encode/decode round-trip; invalid length/trailing-bits/char rejection; RFC 4648 vector; arbitrary-length text-level encode/decode round-trip `b32DecodeText_encode` | lowercase decode path; length helpers; `new_encoding`; append/string wrappers; encoder-loop equivalence; Go-style CorruptInputError byte offsets, padding-at-end `end` flag, partial output before error, and no trailing-bit rejection (`base32_go_test.x`) |

**Later source update (Go semantics):** `stdlib/core/encoding/base32.x` was rewritten after this Lean model to follow Go `encoding/base32` more closely: `base32_decode` now rejects padding outside a final quantum, requires sufficient/exact padding, stops at the padding quantum ignoring trailing bytes, rejects missing padding with offset `si - j`, and (like Go) does not reject non-zero unused trailing bits; `base32_decode_partial` reports partial output and offsets; `base32_with_padding` validates its padding byte; `base32_new_encoding` validates 32 unique non-CRLF bytes; streaming `Base32Encoder`/`Base32Decoder` records (`base32_new_encoder`/`encoder_write`/`encoder_close`, `base32_new_decoder`/`decoder_write`/`decoder_read`/`decoder_close`) mirror Go's NewEncoder/NewDecoder buffering. The existing Lean model `b32DecodeText`/`b32DecodeDigits` here predates that rewrite (it skips padding characters anywhere and applies trailing-bit checks for every mode), so its lemmas are retained as model-level results for the prior algorithm and are **not** claimed to match the new padding/offset rules; the source also now decodes case-sensitively like Go, so the `b32DecVal_lowercase`/`b32DecVal_std_lower_A` results (which model the old lowercase fallback kept in `base32_decode_value` only) no longer describe the decoder's input path. The new behavior is covered by `test/stdlib/base32_go_test.x` (Go reference vectors) and has not yet been re-formalized.
| `encoding/ascii85.x` | block encoder incl. `z`; chunk decoder, padding, overflow/space/single-char checks; text-level `a85Decode`/`a85Encode` | base-85 digit/pad fold identities; 1..4-byte block chunk decode round-trip; `z`; overflow/invalid/single rejection; `"Man "` vector; arbitrary-length text-level round-trip `a85Decode_encode` | whitespace on malformed input; `flush=false`; stream records; length formulas |
| `data/csv.x` | delimiter validation; quoting/escape; field-level quoted/bare scanners; terminator handling | field format/parse round-trip (EOF and delimiter); quote doubling/unescaping; bare-quote/unterminated/unexpected-char rejection | record/row parser and width check; full `parse(format(rows))`; CRLF/line-ending matrix; row-level format wrapper |
| `data/json.x` + `jsoncore.x` | `jsoncore_quote`/unquote escape set; HTML escape; number grammar predicates and parser | full quote/unquote round-trip (without `\u`); quote delimiting; HTML escape removes raw `<>&`; digit split; concrete accept/reject numbers; total number split (`jsonParseNumber_some_props`) and complete iff (`jsonParseNumber_complete_iff`) | `\uXXXX`/surrogates; numeric value/range conversion; full value parser/serializer; `json_write_string`; JS escape; error records; jsonio/jsontext/jsonx |
| `encoding/pem.x` | line/chunk encoding; prefix/type extraction; header colon splitting; header parser; body collection; decode assembly | chunk flatten; render/split lines; BEGIN type round-trip; header line/block parse round-trip; headerless and header-bearing full decode round-trips with exact body text; conditional end-to-end block round-trips (headerless and with headers) | base64 implementation instantiation; CRLF handling; exact END prefix vs equality; base64-character filtering; base64x |

## Scratch files

All temporary `_*.lean` files created for proof development and axiom checking
were removed. (`formal/_check.lean` and `formal/_scratch.lean` existed from
concurrent activity and were left untouched.)

## Deepening round: Base32 lowercase, Ascii85 lengths/streaming, CSV rows, JSON escapes, PEM headers

`StdlibSerialization.lean` now contains **194 theorem declarations** (up from
139; +55). All additions compile with
`lake env lean XDesign/StdlibSerialization.lean` (exit 0) using Lean core
only; no `sorry`/`admit`/custom axioms.

Added theorems:
- Base32 (`base32.x`): public `b32FindIdx_nodup_getElem`,
  `b32FindIdx_none_of_absent`, `b32DecVal_lowercase` (lowercase fallback
  decodes `alpha[i]+32` back to index `i`), `b32StdAlphabet_nodup`,
  `b32StdAlphabet_range`, `b32HexAlphabet_nodup`, `b32HexAlphabet_range`,
  `b32DecVal_std_lower_A`, `b32DecVal_hex_lower_a`, `b32EncodedLen_neg`,
  `b32EncodedLen_examples`, `b32EncodedLen_nonneg`, `b32DecodedLen_examples`,
  `b32DecodedLen_encodedLen` (encoded length then decoded length recovers the
  byte count for 1..5).
- Ascii85 (`ascii85.x`): `ascii85_stream_decode_eq` (stream decode is
  `a85Decode`), `ascii85_stream_empty_ok`, `a85_is_space_six`,
  `a85_is_space_false_33_117`, `a85EncodedLen_examples`,
  `a85MaxEncodedLen_nonneg`, `a85MaxEncodedLen_neg`, `a85EncodedLen_mul5`,
  `a85EncodedLen_ge`, `a85Encode_length_one` (non-zero 4-byte block emits 5
  chars).
- CSV (`csv.x`): fuel-driven row parser `csvRowAux`, newline field parse
  `csvParseField_format_nl`; theorems `csvRowAux_nil`,
  `csvRowAux_format_eof`, `csvRowAux_format_delim`, `csvRowAux_format_nl`,
  `csvRowAux_two_fields`, `csvValidateDelimiter_examples`,
  `csvEscape_length_ge`, `csvEscape_length_eq_quotes`, `csvEscape_quote_cons`,
  `csvEscape_cons`, `csvEscape_injective`.
- JSON (`jsoncore.x`): `jsonQuoteChar_escaped_length`, `jsonQuoteChar_plain`,
  `jsonQuoteEsc_printable`, `jsonQuote_printable`,
  `jsonUnescapeChar_roundtrip`, `jsonUnquote_plain`, `json_quote_unquote_id`,
  `jsonEscapeHtml_length_ge`, `jsonEscapeHtml_escapes_lt`.
- PEM (`pem.x`): `pemBeginPrefix_length`, `pemEndPrefix_length`,
  `pemDashes_length`, `pemEndLine_length`, `pemDropSpaces_cons_nospace`,
  `pemDropSpaces_step`, `pemDropSpaces_append_spaces`, `pemSplitColon_format`,
  `pemSplitColon_none_of_no_colon2`, `pemParseHeaders_single`.

Honest remaining gaps after this round:
- Base32: the post-rewrite Go-semantics padding/offset rules (noted in the
  coverage table) are still not re-formalized; the uppercase-only
  `b32DecVal_lowercase` theorem is stated for alphabets all in `A..Z`.
- Ascii85: `flush=false` is not modeled; stream record fields
  (`read_mode`/`is_end`) and partial-chunk state across calls are not modeled
  (stream API is the identity on whole-buffer `a85Decode`).
- CSV: `csvRowAux` models one row plus separator; `csvRowsAux` main `parse`
  loop, expected-width mismatch, CRLF in quoted fields and `csv_format`'s
  `line_ending` parameter remain unmodeled; the fuel bound `fuel+1` limits
  fields to fuel count.
- JSON: `\uXXXX` and surrogate pairs remain unmodeled (the `jsonUnquote_plain`
  theorem is restricted to plain characters avoiding quote/backslash);
  numeric value/range conversion and jsonio wrappers remain.
- PEM: the full `pem_decode` text scanner (`BEGIN`/`END` marker scanning,
  CRLF trimming, line length errors) and the actual base64 call remain
  unmodeled; `pemParseHeaders_single` composes with the earlier formatted
  header theorem.
