# X Stdlib Formal Proof Ledger — Text / Bytes (`XDesign/StdlibStrings.lean`)

Lean 4.37.1 (core library only, no Mathlib). File: `formal/XDesign/StdlibStrings.lean`,
namespace `XDesign.Stdlib.Strings`, importing the existing `XDesign.StdlibUtf8`.
This ledger covers the TEXT/BYTES group: `strings.x`, the remaining UTF-16 /
replacement pieces of `utf8.x`, `bytes.x`, `goutf8.x`, `goutf16.x`, `htmlescape.x`,
`ascii_char.x`, and `asctab.x`.

Total at the time of the second round: **324 public theorems** (now **384**, see third-round section) and **150 definitions** (counting public `theorem`/`def` declarations; the file also has 4 private helper theorems).

## Build and axiom check

```
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake build XDesign.StdlibStrings
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibStrings.lean
```

Observed result: `Build completed successfully (6 jobs).` and `lake env lean`
reports no errors (re-verified for the second-round additions). The only messages are deprecation warnings for `if_pos`/`if_neg`
and a few unused simp-argument warnings; there are no `sorry`, `admit`, or custom
`axiom` declarations in the file.

Axiom dependencies checked with `#print axioms` on representative theorems:

```
'XDesign.Stdlib.Strings.htmlUnescape_escape' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.htmlEscape_injective' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.utf16DecodeList_encodeList' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.utf16LEDecode_encode' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.bytesToString_fromString' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.bytesAppendChar_eq_encodeScalar' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.goUtf16Encode_valid' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.goDecodeRune_encodeScalar' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.goRuneCount_encodeList' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.goValidString_true_iff' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.asciiEscapeAscii_length_le' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.asctabHexEscape_digits_valid' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.join_split' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.count_eq_split_length_sub_one' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.trim_idem' depends on axioms: [propext, Classical.choice, Quot.sound]
'XDesign.Stdlib.Strings.indexOf_some_iff' depends on axioms: [propext, Classical.choice, Quot.sound]
```

All sampled theorems use only the standard core axioms `propext`, `Classical.choice`,
`Quot.sound`; no theorem relies on a custom axiom, `sorry`, or `admit`.

## Modeling conventions and simplifications

- X `string` values are modelled as `List Nat` of Unicode scalar code points;
  X `Bytes` values are modelled as `List Nat` with the predicate `ByteList`
  (`b < 256` for all members). Mutating builders are modelled functionally as list
  concatenation. The runtime decoder/encoder of `bytes_from_string` is modelled as
  the canonical `Utf8.encodeScalar`/`Utf8.decodeOne` mapping.
- The functions in the X standard library take signed `integer` values in several
  places (rune code points, offsets, byte values). The models use `Nat` for these
  inputs; the negative-input branches are omitted and this is noted at the
  affected definitions. This is an explicit domain restriction, not a claim about
  negative inputs.
- Runtime failures (`_runtime_fail`) and `Result.error` values are not exceptions in
  Lean. Successful paths are total functions, error paths return `Option.none`, and
  specifications carry the necessary range/validity hypotheses.
- `htmlUnescape` is a well-founded structural model of the source loop. Its action
  function is capped with `min consumed rest.length`; every source branch already
  consumes a suffix of `rest`, so this cap is intended to be a no-op, but the raw
  bound is not separately proved for arbitrary non-token inputs (see gaps below).

## Module and function coverage

| X module | Modelled functions / algorithms | Proved properties (selected) | Honest gaps |
| --- | --- | --- | --- |
| `stdlib/core/text/strings.x` | `strings_matches_at`, `strings_find_from`, `strings_find`, `strings_contains`, `strings_starts_with`, `strings_ends_with`, `strings_split`, `strings_join`, `strings_count`, `strings_repeat`, `strings_reverse`, `strings_is_space`, `strings_trim_start/end/trim`, `strings_cut_prefix/suffix`, `strings_trim_prefix/suffix`, `strings_last_index`, `strings_cut`, `strings_cut_last`, `strings_split_at`, `strings_truncate`, `strings_compare`, `strings_index_char`-style `indexOf`, `strings_char_in_set`, `strings_contains_char`, `strings_contains_any`, ASCII case helpers (`strings_to_ascii_lower/upper`, `strings_equal_ignore_ascii_case`) | Search/bounds exactness (`find_some_iff`, `find_none_iff`, `startsWith_true_iff`, `endsWith_true_iff`), `join_split`, `count_eq_split_length_sub_one`, `count_empty_needle`, `trim_idem`, `trim_length_le`, `trimStart_split`, `trimEnd_suffix`, cut/trim prefix/suffix decomposition laws, `lastIndex_some_iff`, `cutFirst_join`, `cutLast_join`, `splitAt_join`, `splitAt_fst/snd_length`, `truncate_prefix/length/idem`, `compareList_eq_zero_iff`, `indexOf_some_iff`, `indexOf_none_iff`, `ascii*_idem`, `equalIgnoreAsciiCase_iff` and equivalence relation laws | Not modelled: `strings_pad_left/right/center`, `strings_lines`, `strings_replace`, `strings_split_n`, `strings_split_after*`, `strings_fields*`, `strings_to_upper/lower/title` (Unicode tables), `strings_index_char/last_index_char/index_any/last_index_any` (only `indexOf`/`containsChar`/`containsAny` boolean forms are covered), `strings_*_ignore_ascii_case` compare/starts/ends/find/trim, `strings_rsplit*`, `strings_split_terminator/inclusive/ascii_whitespace`, trim-set and func-predicate variants, `strings_map`, `strings_clone`; `strings_append`/length are not given separate wrappers because strings are lists and use List lemmas directly |
| `stdlib/core/text/utf8.x` (remaining pieces; base validation/encoding is in `StdlibUtf8.lean`) | `utf8_replacement_character` constant, `utf8_is_valid_scalar`, `utf8_encoded_length`, `utf8_is_surrogate`, `utf8_byte_length`, `utf8_utf16_length`, `utf8_to_utf16`, `utf8_from_utf16`, `utf8_scalar_utf16_length`, `utf8_utf16_is_high/low_surrogate`, `utf8_utf16_decode_pair`, `utf8_utf16_encode_scalar`, `utf8_utf16_le_encode`, `utf8_utf16_le_decode`, `utf8_utf16_surrogate` predicate | `isValidScalar_true_iff`, `utf16EncodeScalar_length`, high/low surrogate ranges, `utf16DecodePair_eq`, `utf16EncodeList_length`, `utf16DecodeList_encodeList` (complete UTF-16 roundtrip for every valid-scalar list), concrete lone-high/lone-low/bad-pair/out-of-range rejections, `utf16DecodePair_encodeScalar`, `lePair_recombine`, `utf16LEUnits_pair`, `utf16LEDecode_encode` (LE byte roundtrip), `utf16LEDecode_rejects_odd`, `utf8ByteLength_encodeList`, `utf8IsUtf16Surrogate_eq` | Not modelled: `utf8_validate`, `utf8_validate_text` (Result plumbing), `utf8_scalar_count`, `utf8_decode_scalar`/`utf8_decode_all` (already represented by `Utf8.decodeOne`/`validUTF8`), `utf8_encode_scalar_to_bytes`, `utf8_append_scalar`, `utf8_to_valid_string` / `utf8_to_valid_bytes` (maximal-invalid-run replacement policy), `utf8_utf16_append` (append loop; follows from encode scalar/list lemmas), `utf8_utf16_le_decode` error message/Result wrapping |
| `stdlib/core/data/bytes.x` | `ByteList`, `bytes_from_string`, `bytes_to_string` (decoder model `decodeAll`), `bytes_append_char` bitwise UTF-8 encoder, `bytes_get`, `bytes_starts_with`, `bytes_ends_with`, `bytes_find`, `bytes_equal`, `bytes_compare`, `bytes_count`, `bytes_internal_space`, `bytes_trim_space`, `bytes_slice` | `bytesFromString_valid`, `decodesAll_fromString`, `bytesFromString_length`, `decodeAllAux_flatMap`/`decodeAll_flatMap`, `bytesToString_fromString` (encode→decode roundtrip for valid scalars), `bytesToString_invalid`, `bytesAppendChar_eq_encodeScalar` (bitwise encoder equals canonical encoder for all valid scalars), `bytesAppendChar_bytes` (preserves byte invariant), `bytesStartsWith_true_iff`, `bytesEndsWith_true_iff`, `bytesEqual_true_iff`, `bytesCompare_eq_zero_iff`, `bytesTrimSpace_idem/length_le/all`, `bytesSlice_length`, `bytesGet_some_iff` | Not modelled: byte mutation operations (`new/copy/clear/set/append/append_bytes/append_string/truncate/fill`), `bytes_cut*`, `bytes_trim_prefix/suffix/set/func`, `bytes_find` index lemmas beyond alias, `bytes_last_index*`, `bytes_index_func`, `bytes_index_any/last_index_any/contains_any`, `bytes_replace*`, `bytes_split*`, `bytes_fields`, `bytes_lines`, `bytes_equal_fold`, `bytes_to_lower/upper/title`, `bytes_index_rune`, `bytes_contains_rune`, `bytes_map`; aliases `bytesStartsWith` etc. share the `strings.x` list algorithms and are not separately re-derived |
| `stdlib/core/text/goutf16.x` | `goutf16_is_surrogate`, `goutf16_rune_len`, `goutf16_decode_rune`, `goutf16_encode_rune`, `goutf16_append_rune`, `goutf16_encode`, `goutf16_decode` | `goUtf16RuneLen_*` range lemmas, `goUtf16EncodeRune_supplementary`, `goUtf16DecodeRune_encodeRune`, `goUtf16Decode_appendRune`, `goUtf16Encode_valid` (encode→decode roundtrip for every valid rune list), concrete replacement/acceptance tests (`goUtf16Encode_replaces_surrogate`, `...above_max`, `goUtf16Decode_replaces_lone_high/low`, `goUtf16Decode_decodes_pair`, `goUtf16Decode_high_then_ascii`) | Negative rune inputs omitted (`Nat` domain); `goutf16_is_surrogate` has definition but no dedicated theorem; canonical decode→encode inversion for arbitrary valid UTF-16 unit lists is not proved (only encode→decode and concrete surrogate cases); no runtime `[integer]` mutation model |
| `stdlib/core/text/goutf8.x` | `goutf8_rune_width`, `goutf8_valid_rune`, `goutf8_rune_len`, `goutf8_rune_start`, `goutf8_is_cont_byte`, `goutf8_decode_at` (suffix/offset model), `goutf8_decode_rune`, `goutf8_encode_text`, `goutf8_encode_rune`, `goutf8_decode_rune_in_string`, `goutf8_full_rune`, `goutf8_rune_count` (fuel model), `goutf8_valid`, `goutf8_valid_string` | `goValidRune_true_iff` (`goRuneWidth > 0 ↔ ValidScalar`), `goRuneLen_valid`, `goRuneStart_eq_not_cont` for bytes `< 256`, `goDecodeAtSuffix_of_decodeOne`, `goDecodeAtSuffix_encodeScalar`, `goDecodeAt_zero`, `goDecodeRune_eq_suffix`, `goDecodeRune_encodeScalar`, `goEncodeRune_valid/invalid`, `goDecodeRuneInString_valid/invalid`, `goFullRune_encodeScalar`, `goRuneCount_encodeList` (rune count of canonical encodings equals scalar count), `goValidString_true_iff` | Negative rune/offset domain omitted; `goDecodeAtSuffix` is expressed through the verified strict `Utf8.decodeOne` rather than duplicating the source’s byte branches (the branch outcomes are intended to be identical and documented in the definition); not modelled: `goutf8_byte_at`, `goutf8_decode_last_rune`, `goutf8_decode_last_rune_in_string`, `goutf8_full_rune_in_string`, `goutf8_rune_count_in_string`, `goutf8_append_rune`; `goutf8_decode_rune_in_string` preserves the source quirk of returning UTF-8 width as the string `size` |
| `stdlib/core/text/htmlescape.x` | `htmlEscape`/`htmlEscapeScalar`, `htmlShouldEscape`, `htmlIsAsciiAlnum`, full 85-name `htmlNamedEntities` table + `htmlLookupNamed`/`htmlNamedEntity`, full Windows-1252 `htmlReplacementCode` table, `htmlParseNumber`, `htmlDigitVal`, `htmlTakeAlnum`, `htmlLegacyLen`, `htmlAmpLegacy`, `htmlAmpFallback`, `htmlAmpActionRaw`, `htmlAmpAction`, `htmlUnescape` | `htmlShouldEscape_true_iff`, token action lemmas (`htmlAmpAction_amp/lt/gt/num34/num39`), token unescape lemmas, **`htmlUnescape_escape` (escape/unescape mutual inverse on all scalar lists)**, **`htmlEscape_injective`**, `htmlLegacyLen_le`, legacy `gt` dead-code branch reproduced, bounds lemmas for action/fallback/legacy | Full unescape behaviour on arbitrary non-escaped inputs is only modelled, not exhaustively specified; `htmlAmpAction` uses `min consumed rest.length` (preserves all token/source branches, but the raw uncapped bound is not separately proven for arbitrary inputs); negative string indices are outside the `Nat` domain; numeric-reference rejection/Windows-1252 behavior is modelled but not exhaustively verified for every code; runtime builder failure not modelled |
| `stdlib/core/text/ascii_char.x` | `ascii_char_from_u8`, `ascii_char_from_u8_unchecked`, `ascii_char_to_u8`, `ascii_char_to_lower/upper`, `ascii_char_eq_ignore_case`, `ascii_char_is_digit/ascii/control/whitespace`, `ascii_char_digit_value`, `ascii_char_digit`, `ascii_char_hex_digit`, `ascii_char_escape_ascii`, `ascii_char_escape_default` | `asciiFromU8_some_iff`, `asciiFromU8_none_iff`, `asciiFromU8_toU8`, case idempotence/absorption (`asciiToLower_idem`, `asciiToUpper_idem`, `asciiToUpper_toLower`, `asciiToLower_toUpper`), `asciiEqIgnoreCase_iff/refl/comm/trans`, classification iff lemmas, digit-value range lemmas, `asciiDigit_digit/lower_hex/upper_hex/none`, `asciiDigit_sound` (`d < 16`), hex digit branch lemmas, `asciiEscapeAscii_*` concrete escapes, printable/control characterization, `asciiEscapeAscii_length_le` | Negative integer domain omitted; `ascii_char_to_char` runtime failure branch omitted; `ascii_char_digit_unchecked` (`_runtime_fail`) not modelled; `ascii_char_hex_digit` is total (source indexes a 16-char string, precondition `value < 16` documented); `ASCII_CHAR_*` numeric constants are not individually enumerated; `escape_default` is an alias theorem |
| `stdlib/core/text/asctab.x` | `asctabLetters`, `asctabLowercase`, `asctabUppercase`, `asctabWhitespace`, `asctabClamp`, `asctabHexEscape` + uppercase/lowercase digit mappings | `asctabClamp_le/eq/above`, `asctabHexEscape_length`, `asctabHexEscape_prefix`, lowercase/uppercase digit equations, `asctabHexEscape_clamps`/`_clamps_upper`, `asctabHexEscape_digits_valid`, digit range lemmas | Negative-byte clamp omitted (`Nat`); source string-indexing runtime errors for malformed inputs not modelled (the helper produces the expected two hex digits) |

## Theorem list (first round; 300 listed)

### ## Generic list search helpers (shared by `strings.x` and `bytes.x`)

- `matchesAux_true_iff`
- `matchesAux_false_iff`
- `matchesAt_true_iff`
- `matchesAt_false_iff`
- `matchesAt_bounds`
- `matchesAt_false_of_gt`
- `matchesAt_append_self`
- `matchesAt_nil`
- `matchesAt_substr`

### ### starts-with / ends-with (`strings.x:90`, `strings.x:97`)

- `startsWith_true_iff`
- `startsWith_false_iff`
- `endsWith_true_iff`
- `endsWith_false_iff`

### ### first-occurrence search (`strings_find_from`, `strings_find`, `strings.x:58`)

- `findFromAux_some_iff`
- `findFromAux_none_iff`
- `findFrom_some_iff`
- `findFrom_none_iff`
- `find_some_iff`
- `find_none_iff`
- `contains_true_iff`
- `contains_false_iff`

### ### splitting, joining, and counting occurrences (`strings.x:106`, `strings.x:154`, `strings.x:365`)

- `join_nil`
- `join_single`
- `join_cons_cons`
- `join_cons_of_ne_nil`
- `join_append_single`
- `splitAux_nonempty`
- `split_nonempty`
- `findFrom_decomp`
- `join_split`
- `join_flatMap`
- `countAux_add_one`
- `count_eq_split_length_sub_one`
- `count_empty_needle`

### ### repeat / reverse (`strings.x:306`, `strings.x:322`)

- `repeatStr_zero`
- `repeatStr_succ`
- `repeatStr_length`
- `repeatStr_add`
- `reverseStr_reverse`
- `reverseStr_length`
- `reverseStr_append`

### ### whitespace and trimming (`strings.x:27`, `strings.x:241`–`273`, `strings.x:839`–`873`)

- `isSpace_true_iff`
- `dropWhileP_nil`
- `dropWhileP_cons_true`
- `dropWhileP_cons_false`
- `dropWhileP_length_le`
- `dropWhileP_prefix`
- `dropWhileP_append_all`
- `dropWhileP_idem`
- `dropWhileP_cons_self_iff`
- `trimStart_nil`
- `trimStart_cons_true`
- `trimStart_cons_false`
- `trimStart_length_le`
- `trimStart_idem`
- `trimStart_all`
- `trimStart_split`
- `trimEnd_reverse`
- `trimEnd_idem`
- `trimEnd_suffix`
- `trimEnd_length_le`
- `trimEnd_append_nonspace`
- `trimEnd_append_space`
- `trimStart_trimEnd_fixed`
- `trim_idem`
- `trim_nil`
- `trim_length_le`
- `trim_all`

### ### cutting and trimming prefixes / suffixes (`strings.x:513`–`581`)

- `cutPrefix_some_iff`
- `cutPrefix_none_iff`
- `trimPrefix_eq_of_startsWith`
- `trimPrefix_eq_of_not`
- `trimPrefix_append`
- `cutPrefix_append`
- `take_suffix_eq`
- `cutSuffix_some_iff`
- `cutSuffix_none_iff`
- `trimSuffix_eq_of_endsWith`
- `trimSuffix_eq_of_not`
- `trimSuffix_append`
- `cutSuffix_append`
- `startsWith_append_prefix`
- `endsWith_append_suffix`

### ### first / last occurrence slicing (`strings_cut`, `strings_cut_last`)

- `lastIndexAux_some_iff`
- `lastIndex_some_iff`
- `findFrom_decomp'`
- `cutFirst_join`
- `cutFirst_none_iff`
- `cutLast_join`
- `cutLast_none_iff`

### ### split_at and truncate (`strings.x:771`, `strings.x:1348`)

- `splitAt_join`
- `splitAt_fst_length`
- `splitAt_snd_length`
- `splitAtChecked_none_iff`
- `splitAtChecked_some_iff`
- `truncate_prefix`
- `truncate_length`
- `truncate_ge`
- `truncate_idem`

### ### lexicographic comparison (`strings_compare`, `strings.x:343`)

- `compareList_self`
- `compareList_eq_zero_iff`

### ### scalar indexing and sets (`strings.x:389`–`470`)

- `indexOf_none_iff`
- `indexOf_some_iff`
- `indexOf_cons_zero`
- `containsChar_true_iff`
- `charInSet_true_iff`
- `containsAny_true_iff`

### ### ASCII case helpers (`strings.x:927`–`1078`)

- `asciiLowerCode_idem`
- `asciiUpperCode_idem`
- `asciiUpperCode_asciiLowerCode`
- `asciiLowerCode_asciiUpperCode`
- `asciiLowerMap_length`
- `asciiUpperMap_length`
- `asciiLowerMap_idem`
- `asciiUpperMap_idem`
- `asciiUpperMap_asciiLowerMap`
- `asciiLowerMap_asciiUpperMap`
- `bool_eq_of_iff`
- `equalIgnoreAux_iff`
- `equalIgnoreAsciiCase_iff`
- `equalIgnoreAsciiCase_refl`
- `equalIgnoreAsciiCase_comm`
- `equalIgnoreAsciiCase_trans`

### ## UTF-16 conversion and UTF-8 helpers (`utf8.x`)

- `utf16IsSurrogate_true_iff`
- `isValidScalar_true_iff`
- `utf8EncodedLength_eq`
- `shiftRight10_eq`
- `shiftRight8_eq`
- `and1023_eq`
- `and255_eq`
- `utf16EncodeScalar_bmp`
- `utf16EncodeScalar_supp`
- `utf16EncodeScalar_length`
- `utf16High_range`
- `utf16Low_range`
- `utf16DecodePair_eq`
- `utf16EncodeList_length`
- `utf16DecodeList_encodeList`
- `utf16DecodeList_rejects_lone_high`
- `utf16DecodeList_rejects_lone_low`
- `utf16DecodeList_rejects_unpaired_high_followed_by_ascii`
- `utf16DecodeList_rejects_high_then_high`
- `utf16DecodeList_rejects_out_of_range`
- `utf16DecodeList_accepts_pair`
- `utf16DecodePair_encodeScalar`
- `lePair_recombine`
- `utf16LEUnits_pair`
- `utf16LEUnits_flatMap_lePair`
- `utf16EncodeList_units_lt`
- `flatMap_lePairForUnit_length`
- `utf16LEDecode_encode`
- `utf16LEDecode_rejects_odd`
- `utf8ByteLength_encodeList`
- `utf8IsUtf16Surrogate_eq`

### ## Byte strings and conversions (`bytes.x`)

- `bytesFromString_valid`
- `decodesAll_fromString`
- `bytesFromString_length`
- `encodedLength_pos`
- `decodeAllAux_flatMap`
- `decodeAll_flatMap`
- `bytesToString_fromString`
- `bytesToString_invalid`

### ### `bytes_append_char` (`bytes.x:810`)

- `shiftRight6_eq`
- `shiftRight12_eq`
- `shiftRight18_eq`
- `and63_eq`
- `or_eq_add_of_base`
- `or192_shift6`
- `or128_and63`
- `or128_shift6_and63`
- `or224_shift12`
- `or128_shift12_and63`
- `or240_shift18`
- `bytesAppendChar_eq_encodeScalar`
- `encodeScalar_bytes_lt`
- `bytesAppendChar_bytes`

### ### Basic byte list predicates and operations

- `bytesGet_some_iff`
- `bytesStartsWith_true_iff`
- `bytesEndsWith_true_iff`
- `bytesFind_eq_stringsFind`
- `bytesEqual_true_iff`
- `bytesCompare_eq_zero_iff`
- `bytesSpace_true_iff`
- `bytesTrimSpace_idem`
- `bytesTrimSpace_length_le`
- `bytesTrimSpace_all`
- `bytesSlice_length`

### ## Go `unicode/utf16` compatibility (`goutf16.x`)

- `goUtf16RuneLen_bmp`
- `goUtf16RuneLen_surrogate`
- `goUtf16RuneLen_upper_bmp`
- `goUtf16RuneLen_supplementary`
- `goUtf16RuneLen_above_max`
- `goUtf16EncodeRune_supplementary`
- `goUtf16DecodeRune_encodeRune`
- `goUtf16Decode_appendRune`
- `goUtf16Encode_valid`
- `goUtf16Encode_replaces_surrogate`
- `goUtf16Encode_replaces_above_max`
- `goUtf16Decode_replaces_lone_high`
- `goUtf16Decode_replaces_lone_low`
- `goUtf16Decode_decodes_pair`
- `goUtf16Decode_high_then_ascii`

### ## Go `unicode/utf8` compatibility (`goutf8.x`)

- `goRuneWidth_eq_zero_gt`
- `goRuneWidth_eq_zero_surrogate`
- `goRuneWidth_of_valid`
- `goValidRune_true_iff`
- `goRuneLen_valid`
- `goRuneStart_eq_not_cont`
- `goIsContByte_eq`
- `goDecodeAtSuffix_of_decodeOne`
- `goDecodeAtSuffix_encodeScalar`
- `goDecodeAt_zero`
- `goDecodeRune_eq_suffix`
- `goDecodeRune_encodeScalar`
- `goRuneWidth_runeError`
- `validScalar_runeError`
- `goEncodeText_valid`
- `goEncodeText_invalid`
- `goEncodeRune_valid`
- `goEncodeRune_invalid`
- `goDecodeRuneInString_valid`
- `goDecodeRuneInString_invalid`
- `goFullRune_encodeScalar`
- `goRuneCount_encodeList`
- `goValidString_true_iff`
- `goRuneCount_encodeList'`

### ## HTML escaping and unescaping (`htmlescape.x`)

- `htmlShouldEscape_true_iff`
- `htmlLegacyLen_le`
- `htmlAmpLegacy_snd_le`
- `htmlAmpFallback_snd_le`
- `htmlAmpAction_snd_le`
- `htmlAmpActionRaw_amp`
- `htmlAmpActionRaw_lt`
- `htmlAmpActionRaw_gt`
- `htmlAmpActionRaw_num34`
- `htmlAmpActionRaw_num39`
- `htmlAmpAction_of_raw`
- `htmlAmpAction_amp`
- `htmlAmpAction_lt`
- `htmlAmpAction_gt`
- `htmlAmpAction_num34`
- `htmlAmpAction_num39`
- `htmlUnescape_non_amp`
- `htmlUnescape_amp`
- `htmlUnescape_lt`
- `htmlUnescape_gt`
- `htmlUnescape_num34`
- `htmlUnescape_num39`
- `htmlUnescape_escape`
- `htmlEscape_injective`

### ## ASCII character helpers (`ascii_char.x`)

- `asciiFromU8_some_iff`
- `asciiFromU8_none_iff`
- `asciiFromU8_toU8`
- `asciiToLower_idem`
- `asciiToUpper_idem`
- `asciiToUpper_toLower`
- `asciiToLower_toUpper`
- `asciiEqIgnoreCase_iff`
- `asciiEqIgnoreCase_refl`
- `asciiEqIgnoreCase_comm`
- `asciiEqIgnoreCase_trans`
- `asciiIsDigit_true_iff`
- `asciiIsAscii_true_iff`
- `asciiIsControl_true_iff`
- `asciiIsWhitespace_true_iff`
- `asciiDigitValue_digit`
- `asciiDigitValue_lower_hex`
- `asciiDigitValue_upper_hex`
- `asciiDigitValue_other`
- `asciiDigit_digit`
- `asciiDigit_lower_hex`
- `asciiDigit_upper_hex`
- `asciiDigit_none`
- `asciiDigit_sound`
- `asciiHexDigit_lower`
- `asciiHexDigit_alpha`
- `asciiEscapeAscii_tab`
- `asciiEscapeAscii_cr`
- `asciiEscapeAscii_lf`
- `asciiEscapeAscii_backslash`
- `asciiEscapeAscii_apostrophe`
- `asciiEscapeAscii_quote`
- `asciiEscapeAscii_printable`
- `asciiEscapeAscii_control`
- `asciiEscapeAscii_length_le`
- `asciiEscapeDefault_eq`

### ## ASCII tables and hex escaping (`asctab.x`)

- `asciiHexDigitUpper_lower`
- `asciiHexDigitUpper_alpha`
- `asciibHexDigit_range`
- `asciiHexDigitUpper_range`
- `asctabClamp_le`
- `asctabClamp_eq`
- `asctabClamp_above`
- `asctabHexEscape_length`
- `asctabHexEscape_prefix`
- `asctabHexEscape_lower_digits`
- `asctabHexEscape_upper_digits`
- `asctabHexEscape_clamps`
- `asctabHexEscape_clamps_upper`
- `asctabHexEscape_digits_valid`

## Second-round additions: padding, replacement, limited splitting

New definitions: `padPrefix`, `padLeft`, `padRight`, `padCenter` (exact
functional forms of `strings_pad_left`, `strings_pad_right`,
`strings_center` with explicit `pad`); `replace` (the left-to-right
non-overlapping replacement loop as `join replacement (split text old)`);
`splitNPos`, `splitAfterPos`, `splitN`, `splitAfterN` (exact count-limited
split loops, including the signed `Int` count branches: `0 -> []`, negative
-> all pieces, positive -> at most `count` pieces).

Main contracts:

- Padding (`strings.x:168-239`):
  - `padPrefix_length`: the repeated/trailing-take prefix has exact length
    `n` for nonempty `pad`.
  - `padLeft_eq_of_le`, `padRight_eq_of_le`, `padCenter_eq_of_le`: widths at
    most the text length return the text unchanged.
  - `padLeft_length_of_gt`, `padRight_length_of_ge`,
    `padLeft_length_ge`, `padRight_length_ge`,
    `padCenter_length_of_gt`, `padCenter_length_ge`: output length equals or
    exceeds the requested width (and equals `width` whenever padding occurs).
  - `padLeft_idem`, `padRight_idem`, `padCenter_idem`: padding is idempotent
    at the same width.
- Replacement (`strings.x:275`):
  - `replace_eq_join` (definitional characterization),
    `replace_self` (`replace text old old = text` for nonempty `old`),
    and `replace_of_not_found` (when `find text old = none` and `old ≠ []`,
    replacement leaves the text unchanged, via `splitAux_of_find_none`).
- Limited splitting (`strings.x:587-655`):
  - `splitNPos_nonempty`, `splitAfterPos_nonempty`: positive-count split
    lists are nonempty.
  - `join_splitNPos`: for `sep ≠ []` and `k ≥ 1`,
    `join sep (splitNPos text sep k) = text` (at-most-`k` pieces rejoin with
    the separator).
  - `join_splitAfterPos`: for `k ≥ 1`,
    `join [] (splitAfterPos text sep k) = text` (pieces keep trailing
    separators, so empty-separator concatenation reconstructs the text).
  - `splitNPos_length_le`, `splitAfterPos_length_le`: at most `k` pieces.
  - `join_splitN`, `join_splitAfterN`: the signed-count wrappers round-trip
    for every nonzero `count` (`int_pos_toNat_pos` handles the positive
    branch); `splitNPos_succ_succ` / `splitAfterPos_succ_succ` are the
    recursive equation lemmas.

Remaining gaps after this round (now addressed by the third-round section below
for fields/lines/replace_n/set-trimming/bytes helpers; still open here):
Unicode case/classification tables, `strings_center`
exact left/right split choice beyond the proved length/idempotence laws, and
`bytes.x` mutation helpers remain outside the model.

## Honest remaining gaps summary

- `strings.x`: the pure core listed in the table plus padding (`padLeft`/`padRight`/`padCenter`), `replace`, and signed limited split (`splitN`/`splitAfterN`) are modelled and proved; fields, CRLF line handling, count-limited replacement, set-based trimming, Unicode case/classification tables, and formatting variants are not yet proved here. `strings_append` is just list `++` in this model, so no separate
  wrapper theorem is given.
- `bytes.x`: the model is the pure list view of the byte buffer; mutation and the
  split/replace/field/line/case helper families are not modelled.
- `utf8.x`: replacement-string policy (`utf8_to_valid_string`,
  `utf8_to_valid_bytes`) and scalar counting are not modelled; UTF-16 conversion
  and LE encode/decode are covered (including roundtrip/rejection theorems).
- `goutf8.x`: `decode_at` follows the byte behavior of the already-verified
  `Utf8.decodeOne`; backward last-rune decoding and a few string trivial wrappers are
  not modelled. `goutf16.x`: surrogate replacement and valid-rune roundtrip are
  covered; arbitrary-unit canonical decode→encode inversion is not.
- `htmlescape.x`: escape/unescape roundtrip and injectivity are proved; the full
  named/Windows-1252 tables and the source legacy `gt` dead-code quirk are modelled,
  while arbitrary malformed unescape inputs are not exhaustively characterized.
- `ascii_char.x` / `asctab.x`: negative inputs and `_runtime_fail` paths are outside
  the `Nat` model; `ASCII_CHAR_*` constants are not enumerated.


## Third-round deepening (fields, lines, replace_n, set trimming, bytes helpers)

The file now contains **384 theorem declarations** (up from 324; +60). All added
theorems compile with `lake env lean XDesign/StdlibStrings.lean` (exit 0) using
Lean core only; no `sorry`/`admit`/custom axioms.

Modeled and added:

- `strings_fields` / `strings_fields_func` (`strings.x:669, 877`) — modeled by
  the fuel-indexed scan `takeRun`/`fieldStep`/`fieldsAux`/`fieldsFunc`
  (`fieldsSpace`, `fieldsFunc`). Theorems: `takeRun_cons_sep`,
  `takeRun_cons_nonsep`, `takeRun_correct`, `takeRun_rest_lt`,
  `fieldStep_skip_sep`, `fieldStep_nonsep`, `fieldStep_none_iff`,
  `fieldStep_some_fields`, `fieldsAux_spec`, `fieldsFunc_spec`,
  `fieldsFunc_all_sep`, `fieldsFunc_nil`, `fieldsFunc_nonempty`,
  `fieldsFunc_free`, `fieldsFunc_all_sep_nil`, `fieldsFunc_no_sep`. (Every
  returned field is nonempty and separator-free; separator-only input gives no
  fields; a separator-free nonempty input yields a singleton field.)
- `strings_lines` (`strings.x:130`) — modeled by one-pass `stripCR` and
  `linesGo`/`linesModel` (`\n` splitting, single trailing `\r` removal, no final
  empty line for a trailing newline). Theorems: `stripCR_len_le`,
  `stripCR_empty`, `stripCR_single_cr`, `stripCR_no_cr`, `linesModel_nil`,
  `linesModel_examples`, `linesModel_append_nl`, `linesModel_append_nl_cons`,
  `linesModel_no_nl`.
- Set-based trimming (`strings.x:1219-1261`, `bytes.x:480-504`) — `trimStartSet`,
  `trimEndSet`, `trimSet`, `bytesTrimLeftSet`, `bytesTrimRightSet`,
  `bytesTrimSet`. Theorems: `trimStartSet_eq`, `trimEndSet_eq`, `trimSet_eq`,
  `trimStartSet_idem`, `trimEndSet_idem`, `trimSet_idem`,
  `trimStartSet_length_le`, `trimEndSet_length_le`, `trimSet_length_le`,
  `trimStartSet_empty_cutset`, `trimEndSet_empty_cutset`,
  `trimSet_empty_cutset`, `trimStartSet_all`, `trimEndSet_all`, `trimSet_all`,
  `trimStartSet_examples`, `trimEndSet_examples`, `trimSet_examples`,
  `bytesTrimSet_idem`, `bytesTrimSet_length_le`, `bytesTrimSet_empty_cutset`,
  `bytesTrimSet_examples`. (Idempotence, length monotonicity, empty cutset
  identity, all-in-cutset emptiness; they delegate to the existing `trim*`
  lemmas under the membership predicate `charInSet cutset`.)
- `strings_replace_n` / `replace_first` / `replace_last` (`strings.x:731-1330`) —
  positive-count model `replaceNPos` plus signed wrapper `replaceNM` (`count = 0`
  returns text, negative replaces all via `replace`, positive replaces at most
  `count.toNat` leftmost occurrences). Theorems: `replaceNPos_zero`,
  `replaceNPos_one_of_cut`, `replaceNPos_none`, `replaceNM_zero`,
  `replaceNM_neg`, `replaceNM_self_neg`, `replaceNM_self_zero`,
  `replaceNM_one`, `replaceNM_not_found`, `replaceNM_none_effect`,
  `replaceNM_examples`. (`replaceNM` uses `cutFirst`/`find` so a missing `old`
  leaves the text unchanged for every count value.)
- `bytes.x` case helpers: `bytesLowerUpper_cancel` (`upper(lower x) = upper x`)
  and `bytesEqualFold_eq_lower` (`equalIgnoreAsciiCase` agrees with equality of
  ASCII-lowercased maps).

Honest remaining gaps after this round:

- `strings_fields` is modeled with a fuel count `length+1`; the source uses an
  index loop; the two agree on all well-formed inputs in the model but the
  proof works on the fuel recursion, and `fields_n` (the limited field split
  with remainder field) is not modeled.
- `strings_lines` is modeled with `stripCR`/`linesGo` rather than calling
  `strings_split`; equivalence with the source's `split(text, "\n")` loop is not
  proved, and `\r\n` inside quoted CSV rows is outside this `strings` model.
- `replaceNPos` is defined by structural recursion on the count with `cutFirst`
  rather than the source's `find_from` mutable-position loop; it is not proved
  equivalent to `join replacement (splitN text old (count+1))`.
- `strings_replace_last` (single last occurrence) and `replace_first` as a
  separate function are represented through `replaceNM` with count 1/-1;
  `strings_replace_last`'s own `last_find_before` body is not separately
  modeled.
- Unicode case/classification tables (`unicode.x`, `unicode_casetables.x`)
  remain covered in `StdlibText2` rather than here; byte-level mutation
  (`bytes_set`, `bytes_append_bytes` mutability) is still the functional list
  view only; `bytes_split`/`bytes_fields`/`bytes_lines` themselves remain
  unmodeled (only their trim/case helpers are added here).
