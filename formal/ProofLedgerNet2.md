# Proof Ledger: StdlibNet2 (hardening update)

**File:** `formal/XDesign/StdlibNet2.lean`
**Namespace:** `XDesign.Stdlib.Net2`
**Toolchain:** Lean 4.37.1, core/Init only (no Mathlib, no Mathlib tactics)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNet2.lean
```
**Build result:** exit 0, 69 warnings (deprecation/linter only), no errors, **287 theorem declarations**.
No `sorry`, `admit`, `native_decide`, or custom axioms are used.

## Honest scope audit

This file models the shared ASCII string helpers plus four modules:
`Multipart` (51 theorems), `Qprint` (97), `Html` (37), and `Guuid` (31).
It does **not** declare models for `Cookiejar`, `Textproto`, `Websocket`,
`Mail`, `NetUrl`, `NetDns`, `Gurlx`, `Mime`, or `NetHttp`; those are covered
(where modeled) in `formal/XDesign/StdlibNet2b.lean` and the NetPath ledger.
The 287 theorems are genuine machine-checked facts, but the gaps listed below
remain and the header comment is not a coverage claim.

## Hardening follow-up: source fixes and regression tests

The source modules were hardened to close the earlier ledger gaps:

- `stdlib/ext/http/multipart.x`: header continuation folding, segment/quote
  aware parameter extraction (no `name=` match inside `filename=`), escaped
  quoted values, CR/LF/EOF-aware blank-line header/body split, line-anchored
  delimiter with transport padding and `--` close validation (rejects `--bx`
  and `--b--extra`), reader/form limits and message-too-large accounting,
  closed-part/file state errors, writer boundary length 1..70/character/trailing
  space validation and quoting of content-type boundaries.
- `stdlib/ext/http/qprint.x`: line-based decoder preserving raw CRLF/LF,
  trimming trailing whitespace, accepting soft breaks with trailing SP/TAB and
  EOF `abc=` only with content before `=`, rejecting bare `=`/`= ` EOF and
  invalid unescaped controls, treating non-hex `=zz`/`=4` and trailing `=A` as
  literal, strict reader position advance; encoder generic 75-byte data-line
  wrap (`=` soft break, max 76 columns), trailing space/tab encoding, binary
  non-trailing tab raw vs text tab encoded, CR `=0D`.
- `stdlib/ext/http/html.x`: expanded named entity table (123 source entries),
  ASCII-alnum scanner, semicolonless legacy rules (not `apos`), longest legacy
  prefix fallback (`&notit;` -> `¬it;`), numeric remaining<=3 literal rule,
  `&#x;` replacement, CP1252 0x80..0x9F remap only after invalid checks,
  surrogate/out-of-range/zero replacement, saturating overflow to 1114112.
- `stdlib/ext/system/guuid.x`: case-insensitive `urn:uuid:` prefix; version/
  variant setter guards (`len <= 6` unchanged, `len 7..8` updates byte 6 only).

New regression tests: `test/stdlib/net2_hardening_test.x` exercises multipart,
qprint, html and guuid; `test/stdlib/net2b_hardening_test.x` exercises MIME
(plus the other Net2b modules). All pre-existing targeted tests pass.

## Axioms audit

A temporary copy with `#print axioms` for all 287 fully qualified theorem names
was checked and deleted. Result: no `sorryAx`, no user axioms.

> Note: the per-declaration axiom counts in the original audit above were
> measured before the deepening theorems appended in the follow-up section;
> the expanded file contains no `sorry`/`admit`/`native_decide`/custom axiom,
> and all added proofs use only Lean core tactics and standard core axioms.

| Axiom set | Count |
| --- | ---: |
| none | 26 |
| `[propext]` | 84 |
| `[propext, Classical.choice]` | 20 |
| `[propext, Classical.choice, Quot.sound]` | 125 |

Per namespace:

- Shared (`XDesign.Stdlib.Net2`, 39): 24 `[propext]`, 15 all-three.
- `Multipart` (51): 4 none, 28 `[propext]`, 2 `[propext, Classical.choice]`, 17 all-three.
- `Qprint` (97): 20 none, 25 `[propext]`, 18 `[propext, Classical.choice]`, 34 all-three.
- `Html` (37): 2 none, 3 `[propext]`, 32 all-three.
- `Guuid` (31): 4 `[propext]`, 27 all-three.

## Model conventions

- `Str := List Nat`, character/byte codes (ASCII; bytes `< 256` in byte theorems).
- Loops are structural recursion mirroring source branches and constants.
- `trim`/`lowerStr`/`upperStr` are ASCII-only (Unicode whitespace/case gaps below).
- `Option` abstracts `Result` in older models; error kinds/messages are covered
  by the X regression tests, not by Lean theorem statements.

## Coverage by module

### Shared helpers (namespace `XDesign.Stdlib.Net2`, 39 theorems)

ASCII whitespace `isWS`, `trimL`/`trimR`/`trim`, head/tail predicates,
`lowerChar`/`upperChar`, `lowerStr`/`upperStr`, `memB`, `splitOn`, `findChar`,
`isPrefix`.

Theorems: `trimL_headOK`, `headOK_reverse_iff`, `tailOK_reverse_iff`, `trimL_preserves_tailOK`, `trimR_tailOK`, `trimR_preserves_headOK`, `trim_headOK`, `trim_tailOK`, `trimL_eq_self_of_headOK`, `trimR_eq_self_of_tailOK`, `headOK_of_no_ws`, `tailOK_of_no_ws`, `trim_eq_self_of_no_ws`, `trim_idempotent`, `trimL_length_le`, `trim_length_le`, `lowerChar_idempotent`, `upperChar_idempotent`, `lowerChar_upperChar`, `upperChar_lowerChar`, `lowerStr_idempotent`, `lowerStr_upperStr`, `lowerStr_length`, `lowerStr_eq_self_of_no_upper`, `memB_iff`, `memB_eq_false_iff`, `splitOnAux_ne_nil`, `splitOn_ne_nil`, `splitOn_cons_sep`, `splitOnAux_eq`, `splitOn_cons_nonsep`, `splitOn_no_sep`, `findChar_none_iff`, `findChar_some_mem`, `lowerStr_append`, `isPrefix_append_self`, `isPrefix_self`, `isPrefix_length_le`, `isPrefix_exists`.

### 1. `stdlib/ext/http/multipart.x` — `Multipart` (51 theorems)

Modeled: header get/parse and folded continuation `headerParseFold` with
`mergeHeaderValue` (always folds continuation SP insertion), segment-aware
`splitParams`/`parseParamSegment`/`multipartParam` honoring quoted semicolons
and backslash escapes, boundary raw search plus line-anchored delimiter model
`boundaryTailOK`/`boundaryLineMatch`/`findLineBoundaryAux` (first line start,
optional `--`, transport padding, line end/EOF), writer boundary character and
length whitelist `boundaryTextOK`, content-type quoting predicate, `seekWhenceOK`,
and boundary/close framing emit laws.

Theorems: `headerGet_nil`, `headerGet_cons_hit`, `headerGet_cons_miss`, `headerGet_single_iff`, `headerGetAux_some_mem`, `headerGet_some_mem`, `splitFirstColonAux_no_colon`, `splitFirstColonAux_append`, `headerParseLine_no_colon`, `headerParseLine_leading_colon`, `headerParseLine_split`, `headerParse_nil`, `headerParse_invalid_skip`, `headerParse_valid_cons`, `headerParse_mem_origin`, `headerParse_example`, `mergeHeaderValue_empty_cont`, `mergeHeaderValue_empty_old`, `mergeHeaderValue_nonempty`, `headerParseFold_example`, `headerParseFold_leading_continuation`, `findSubstr_head`, `takeUntilQuote_of_no_quote`, `takeUntilQuote_append_quote`, `takeUntilSemi_of_no_semi`, `multipartParam_boundary_quoted`, `multipartParam_quoted`, `multipartParam_quoted_escape`, `multipartParam_unquoted`, `multipartParam_case_insensitive`, `multipartParam_first_wins`, `multipartParam_disposition_only`, `splitParams_quoted_semicolon`, `findBoundary_empty_needle`, `findBoundary_at_head`, `findBoundaryAux_some_ge`, `findBoundary_some_ge`, `boundaryTailOK_examples`, `boundaryLineMatch_examples`, `findLineBoundaryAux_some_mem`, `findLineBoundary_some_mem`, `boundaryTextOK_examples`, `boundaryNeedsQuote_examples`, `seekWhenceOK_examples`, `emitBoundary_nonempty`, `emitBoundary_marker`, `emitBoundary_empty_starts_dash`, `closeBody_nonempty`, `closeBody_closing`, `closeBody_nonempty_buf_prefix`, `boundary_set_empty_rejected`.

Residual gaps: cursor/streaming reader (`next_part`/`read_form`), mutable form
map state, byte buffer/part read limits beyond `seekWhenceOK`, actual error
payloads/kinds, full writer assembly bytes, `multipart_find_boundary` byte-level
index equivalence beyond the modeled substring helper. Header folding model is
pure over lines, not the mutable array update.

### 2. `stdlib/ext/http/qprint.x` — `Qprint` (97 theorems)

Modeled: hex helpers, `isDiscardWS`, line-based decoder `decodeSpan` (escape,
literal non-hex/trailing `=`, raw controls vs high bytes) with fuel-aware
token decoding (`TokenOK`/`tcat`/`tbytes`, `decodeSpanFuel_token`,
`decodeSpan_tcat`), trailing whitespace trimming and physical line splitting
(`decodeLine`, `splitPhysical`, `qpDecode`) including soft-prepend and no-LF
split lemmas, line decode laws for soft breaks, LF lines and final lines;
soft breaks with SP/TAB and CRLF, EOF soft `=` rules, raw CRLF preservation;
encoder `needsEncode`/`qpEncodeAux`/`qpEncode` with exact 75-byte data-line
wrap, trailing whitespace encoding, binary non-trailing tab, text tab, `=0D`
CR, no raw CR output theorem, encoder token laws and step equations; `encDec`
mirrors the encoder into completed `(encoded line, decoded chunk)` pairs plus
pending tokens, with `encDec_spec` proving physical-line split equality,
decodability of every emitted line, token validity, final tail validity and
decoded concatenation equality. The top-level general roundtrip
`qpDecode_qpEncode : qpDecode (qpEncode binary s) = some s` is proved for all
byte lists with every byte `< 256`.

Theorems: `hexVal_hexU`, `hexU_ge_48`, `hexU_ne_specials`, `hexU_ne_eq`, `chCR_ne_eq`, `chCR_ne_lf`, `chCR_ne_48`, `chCR_ne_68`, `chCR_ne_hexU`, `isDiscardWS_iff`, `tokenOK_nonempty`, `tokenOK_length`, `decodeSpanFuel_token`, `tcat_append_snoc`, `tbytes_append_snoc`, `tcat_eq_nil_iff`, `decodeSpanFuel_tokens_ge`, `decodeSpan_tcat`, `isWS_chLF_true`, `isWS_chCR_true`, `isWS_chEq_false`, `getLast?_append_single`, `splitPhysicalAux_prepend_lf`, `splitPhysical_prepend_lf`, `splitPhysicalAux_of_no_lf`, `splitPhysical_of_no_lf`, `trimR_append_lf_of_tailOK`, `endsCRLF_append_false_of_tailOK`, `hasFinalLF_append_true`, `hasFinalLF_false_of_no_lf`, `decodeLine_soft`, `decodeLine_lf`, `decodeLine_final`, `needsEncode_false_lit`, `isWS_false_of_ge_33`, `needsEncode_false_tail`, `encTok_tokenOK`, `encTok_tail`, `tokenOK_no_lf`, `encTok_no_lf`, `toksOK_append_single`, `toksOK_single`, `toksOK_no_lf_tcat`, `atLineEnd_of_nil_or_head_lf`, `tailOK_append_of_last`, `qpEncodeAux_lf_cons`, `qpEncodeAux_escape_wrap`, `qpEncodeAux_escape_nowrap`, `qpEncodeAux_lit_wrap`, `qpEncodeAux_lit_nowrap`, `encTok_escape`, `encTok_lit`, `qpDecodeLines_cons_some`, `qpDecodeLines_pairs`, `qpDecodeLines_pairs_final`, `decodeSpan_escape_example`, `decodeSpan_truncated_eq`, `decodeSpan_trailing_nonhex_literal`, `decodeSpan_bad_after_equals_literal`, `decodeSpan_leading_zero_hex`, `decodeSpan_control_rejected`, `decodeSpan_high_byte_accepted`, `qpDecode_nil`, `qpDecode_soft_lf`, `qpDecode_soft_spaces`, `qpDecode_soft_crlf`, `qpDecode_trailing_ws_trimmed`, `qpDecode_preserves_raw_crlf`, `qpDecode_eof_soft_equals`, `qpDecode_invalid_control`, `qpDecode_high_byte`, `qpDecode_cr_lone`, `needsEncode_text_tab`, `needsEncode_binary_tab_mid`, `needsEncode_binary_tab_end`, `needsEncode_trailing_space`, `qpEncode_binary_tab_mid`, `qpEncode_binary_tab_trailing`, `qpEncode_text_tab`, `qpEncode_equals`, `qpEncode_trailing_space`, `qpEncode_wrap_escape`, `qpEncode_wrap_literal`, `qpEncode_cr_lone`, `qpEncode_cr_followed_a`, `qpEncodeAux_no_cr`, `qpEncode_no_cr`, `splitPhysical_soft_prepend`, `encDec_lf_eq`, `encDec_escape_wrap_eq`, `encDec_escape_nowrap_eq`, `encDec_lit_wrap_eq`, `encDec_lit_nowrap_eq`, `token_tail_single`, `token_tail_appendToks`, `encDec_spec`, `qpDecode_qpEncode`.

Residual gaps: a standalone theorem bounding every emitted physical line
length (≤ 76 columns) is not separately stated, though wrap decisions are
covered by the encoder step/roundtrip invariant; streaming `QpReader`/`QpWriter`
state (position, write-after-close), error kinds/messages, inputs with bytes
>= 256, and a full input-length/termination theorem for arbitrary malformed
decoder inputs are unmodeled.

### 3. `stdlib/ext/http/html.x` — `Html` (37 theorems)

Modeled: escape table/string laws; complete 123-entry source `namedTable` and
`namedCodepoint`; `htmlCode` invalid scalar replacement + full CP1252
0x80..0x9F remap; `parseEntityNumber` strict digit sequence and saturation;
`unescapeEntity` named-first then numeric; `legacyNamed`; ASCII alnum scanner
`spanAlnum`; longest legacy prefix `legacyPrefixAux`/`legacyPrefix`; numeric
scanner `scanEntityDigits`; hardened `htmlUnescapeFuel`/`htmlUnescape` for
semicolon/legacy/numeric quirks and concrete examples.

Theorems: `escapeChar_nonempty`, `escapeChar_length_ge`, `escapeChar_no_zero`, `escapeChar_no_markup`, `escapeChar_eq_self_of_safe`, `htmlEscape_length_ge`, `htmlEscape_no_nul`, `htmlEscape_no_raw_markup`, `htmlEscape_eq_self_of_safe`, `htmlEscape_example`, `unescapeEntity_named_basic`, `unescapeEntity_named_quotes`, `unescapeEntity_named_extra`, `unescapeEntity_named_extended`, `unescapeEntity_unknown`, `parseEntityNumber_decimal`, `parseEntityNumber_hex`, `parseEntityNumber_bad`, `parseEntityNumber_saturates`, `unescapeEntity_decimal`, `unescapeEntity_hex`, `unescapeEntity_zero_replacement`, `unescapeEntity_out_of_range`, `htmlCode_laws`, `legacyNamed_examples`, `spanAlnum_amp`, `legacyPrefix_notit`, `htmlUnescape_named_examples`, `htmlUnescape_hex_example`, `htmlUnescape_unknown_preserved`, `htmlUnescape_zero_and_replacement`, `htmlUnescape_legacy_quirks`, `htmlUnescape_numeric_quirks`, `htmlUnescape_cp1252_quirks`, `htmlUnescape_longest_prefix_and_repeat`, `htmlEscape_char_roundtrip`, `htmlUnescape_fuel_of_no_amp`.

Residual gaps: positions are Unicode scalar `Nat`s, not UTF-8 bytes; source
string/runtime encoding remains unmodeled. The named table is mirrored
structurally, but scanner correctness is established by the structural model
plus concrete theorem examples rather than a full input-length/fuel theorem for
all malformed inputs; `html_entity_name` reverse table beyond examples and
`code_to_string` runtime conversions are not separately proved.

### 4. `stdlib/ext/system/guuid.x` — `Guuid` (31 theorems)

Modeled: lower-hex helpers, `formatUuid`, hex-pair decode/strip hyphens
(including dash positions), brace/URN unwrap with case-insensitive
`lowerStr (take 9) = "urn:uuid:"`, parse examples (including uppercase URN,
braces, whitespace, dashless, nil, rejects), `getAt`/`setAt`, and
`setVersionVariant` with source length guards (`<=6` unchanged, `7..8` byte 6
only, `>=9` version nibble + variant bits, preserving other indices).

Theorems: `hexVal_hexLow`, `hexLow_ge_48`, `hexLow_ne_dash`, `hexLow_lower_hex`, `formatUuidAux_chars`, `decodeHexPairs_fmtByte_append`, `stripHyphensAux_no_dash`, `stripHyphensAux_bad_dash`, `formatUuid_sample`, `parseUuid_format_sample`, `parseUuid_accepts_uppercase`, `parseUuid_accepts_braces`, `parseUuid_accepts_urn`, `parseUuid_trims_whitespace`, `parseUuid_no_dash_form`, `parseUuid_rejects_misplaced_dash`, `parseUuid_rejects_short`, `parseUuid_rejects_nonhex`, `parseUuid_nil`, `setAt_length`, `getAt_setAt_same`, `getAt_setAt_ne`, `setVersionVariant_eq_core`, `setVersionVariant_short_unchanged`, `setVersionVariant_len7_8`, `setVersionVariant_version_nibble`, `setVersionVariant_low_nibble`, `setVersionVariant_variant_bits`, `setVersionVariant_preserves_other`, `parseUuid_accepts_urn_uppercase`, `setVersionVariant_len8_updates_byte6_only`.

Residual gaps: `guuid_format` exact 16-iteration padding for undersized byte
lists is still not modeled (`formatUuid` recurses over supplied bytes);
`guuid_from_bytes` validation, `compare`, binary/string marshal/unmarshal,
`new_v4`/`new_v7` randomness/time, `must_parse` errors, and Unicode
trimming/case outside ASCII are unmodeled.

## General restrictions

- All `Result.error` payloads/kinds are abstracted away in Lean; error-kind and
  message behavior is tested by X regression tests.
- `decide` is kernel reduction only; no `native_decide` or extra axioms.
- Unicode whitespace/case/UTF-8 is outside all ASCII models.

## Deepened follow-up (32 new theorems)

Added in `XDesign/StdlibNet2.lean` (`QprintDeep`, `MultipartDeep`, `HtmlDeep`,
`GuuidDeep`):

- Qprint CR handling: LF-only physical split with CR content
  (`splitPhysicalCR_*`), CR-encoding model `qpEncodeCR` (`=0D` policy,
  no raw CR), and writer state contracts (`qpWriterWrite_after_close`,
  `qpWriterWrite_appends`, `qpWriterClose_sets_closed`, `qpWriterClose_no_cr`).
- Multipart scanner/state: delimiter transport-padding scanner
  `mpDelimTail_all_padding`/`rejects_text`, examples, sticky `done` reader
  (`mpReaderNext_done_sticky`, `mpReaderNext_pos_increases`), blank-line
  header/body split soundness (`mpSplitHeaderBody_spec`).
- HTML: reverse entity name table (`htmlEntityNameModel_*`), legacy entity
  predicate (`htmlLegacyNamedModel_*`), trailing-`&`/short-numeric/unescape
  entity examples.
- Guuid: v4 version/variant bits and length preservation (`guuid_v4_bits`),
  v7 48-bit timestamp bytes (`guuidV7TimestampBytes_*`), v7 layout version/
  variant/preservation laws (`guuidV7Raw_version/variant/other_bytes`), and
  version nibble consequences for v8/15 (`setVersionVariant_v8_nibble`,
  `setVersionVariant_v15_nibble`). No `new_v5`/`new_v8` source functions
  exist in `guuid.x`; v8 is covered only via the general version nibble setter.

New theorem names (32):

```text
splitPhysicalCR_cr_lf_example, splitPhysicalCR_lone_cr, splitPhysicalCR_trailing_lf,
splitPhysicalCR_nonempty, qpEncodeCR_no_raw_cr, qpEncodeCR_examples,
qpWriterWrite_after_close, qpWriterWrite_appends, qpWriterClose_sets_closed,
qpWriterClose_no_cr, mpDelimTail_all_padding, mpDelimTail_rejects_text,
mpDelimEndOK_examples, mpReaderNext_done_sticky, mpReaderNext_pos_increases,
mpSplitHeaderBody_spec, htmlEntityNameModel_examples,
htmlEntityNameModel_empty_of_other, htmlLegacyNamedModel_examples,
htmlLegacyNamedModel_apos, htmlUnescape_trailing_amp, htmlUnescape_short_numeric,
htmlUnescape_entity_examples, guuid_v4_bits, guuidV7TimestampBytes_length,
guuidV7TimestampBytes_example, guuidV7TimestampBytes_head, guuidV7Raw_version,
guuidV7Raw_variant, guuidV7Raw_other_bytes, setVersionVariant_v8_nibble,
setVersionVariant_v15_nibble
```

Remaining gaps: full multipart delimiter line-slice reader/parts/writers and
form limits; qprint line-length/state reader loops beyond CR model; full HTML
named table reverse mappings and scanner fuel proof; guuid from_bytes/compare/
marshal/unmarshal/randomness and exact format padding.
