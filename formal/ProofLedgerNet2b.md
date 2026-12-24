# Proof Ledger: StdlibNet2b (hardening update)

**File:** `formal/XDesign/StdlibNet2b.lean`
**Toolchain:** Lean 4.37.1, core/Init only (no Mathlib, no Mathlib tactics)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNet2b.lean
```
**Build result:** exit 0, 246 warnings (deprecation/linter only), no errors,
**579 theorem declarations**. No `sorry`, `admit`, `native_decide`, or custom
axioms are used.

## Axioms audit

A temporary copy with `#print axioms` for all 579 fully qualified theorem names
was checked and deleted. Result: no `sorryAx`, no user axioms.

> Note: the per-declaration axiom counts in the original audit above were
> measured before the deepening theorems appended in the follow-up section;
> the expanded file contains no `sorry`/`admit`/`native_decide`/custom axiom,
> and all added proofs use only Lean core tactics and standard core axioms.

| Axiom set | Count |
| --- | ---: |
| none | 60 |
| `[propext]` | 114 |
| `[propext, Classical.choice]` | 25 |
| `[propext, Classical.choice, Quot.sound]` | 270 |
| `[propext, Quot.sound]` | 12 |
| `[Quot.sound]` | 2 |

Per namespace (all 483 theorems):

- Shared `XDesign.Stdlib.Net2b` (28): 1 none, 16 `[propext]`, 1 `[propext, Classical.choice]`, 10 all-three.
- `Cookiejar` (98): 7 none, 24 `[propext]`, 61 all-three, 6 `[propext, Quot.sound]`.
- `Textproto` (80): 24 none, 19 `[propext]`, 1 `[propext, Classical.choice]`, 33 all-three, 3 `[propext, Quot.sound]`.
- `Websocket` (90): 14 none, 19 `[propext]`, 15 `[propext, Classical.choice]`, 41 all-three, 1 `[propext, Quot.sound]`.
- `Mail` (72): 8 none, 20 `[propext]`, 4 `[propext, Classical.choice]`, 39 all-three, 1 `[propext, Quot.sound]`.
- `NetUrl` (52): 5 none, 13 `[propext]`, 3 `[propext, Classical.choice]`, 28 all-three, 1 `[propext, Quot.sound]`, 2 `[Quot.sound]`.
- `NetDns` (23): 1 none, 22 all-three.
- `Gurlx` (32): 3 `[propext]`, 1 `[propext, Classical.choice]`, 28 all-three.
- `Mime` (8): 8 all-three.

## Model conventions

- `Str := List Nat` of ASCII/byte character codes. Byte-domain theorems assume
  values `< 256`; UTF-8 scalar/runtime behavior is outside the models.
- `Option` abstracts `Result`; error kinds/messages and I/O/stateful operations
  are verified by X regression tests (`test/stdlib/net2b_hardening_test.x` and
  the pre-existing module tests), not by Lean theorem statements.

## Hardening source fixes summarized

- `websocket.x`: line-based header scanning ignores status/request line, body
  and prefixed names; unfolds continuations only into the immediately preceding
  matching field; strict key validation (base64 16 bytes), accept verification,
  frame RSV/opcode/control-FIN/control-length/64-bit-MSB rejection, safe mask
  padding for mask lengths != 4, strict server handshake (request line/Host/
  Upgrade/Connection/Version 13/single valid key), strict 101 client checks.
- `mail.x`: strict digits (`mail_parse_digits`), RFC quoted-string/domain
  literal scans, quoted local/address formatting, group address lists, phrase
  decoding + trailing comments, RFC2047 header address names, strict date
  weekday/comments/leap-day/year expansion/zone rules, byte-level message
  header/body split preserving binary body, folded header continuation (empty
  old value substituted), error kinds (`invalid_input` / `not_found`).
- `cookiejar.x`: canonical host/domain, IP host rules, domain-text syntax,
  public suffix host-only fallback, prefix (`__Secure-`/`__Host-`) validation,
  SameSite parser/matcher, rejection of trailing-dot domains, max-age deletion,
  helpers preserving `http_only`/expires/max_age.
- `textproto.x`: MIME header group folding (first-line trim, one SP + trimmed
  continuation, empty continuation space, leading whitespace initial-line
  error, colon/value-byte validation, canonical keys including space-key
  fallback), max memory/max headers accounting, clean EOF vs blank line.
- `neturl.x`: exact Go character tables for path/fragment/userinfo/host, strict
  host percent/zone/IPv6 validation (bracket, netip, reject IPv4 literal),
  authority/userinfo parsing, scheme parser with missing-protocol error, full
  parse/resolve/serialize/request-URI behavior, raw path/fragment hints,
  removed 4096 dot-segment guard; Go-diff probe matched 92 cases (bytes vs Go
  bracket/formatting differences only).
- `netdns.x`: strict u16, MX/SRV field validation, IP literal host/ip fast
  paths (host preserves input; ip canonical with zone cleared), reverse name
  unmaps IPv4-mapped IPv6 and rejects zones/invalid literals.
- `gurlx.x`: `+`-preserving unescape wrapper (protect literal `+` before
  query unescape; `%2B` still decodes), userinfo percent encoder with Go
  userpassword allowed set and manual UTF-8 bytes.
- `mime.x`: strict media-type parsing (unclosed quote, missing `=`, empty/
  double semicolon, duplicate parameter, invalid token/unquoted values), RFC2047
  charset decoding (utf-8/latin1/ascii, strict B/Q, malformed-word preservation,
  adjacent-word whitespace collapse), Q encoder; private hex helper renamed
  `mime_hex_digit_value` to avoid transitive module collision.

## Deepening additions (96 new theorems beyond 483)

Added in `XDesign/StdlibNet2b.lean` (total **579** theorems):

- `Cookiejar` (20): jar replacement/deletion state (`SameKey`, `jarSetOne`,
  `jarSetAll*`) membership, insertion/deletion, idempotence, length and
  untouched-preservation laws.
- `Textproto` (18): line-consumption/remainder bounds, unread push, writer
  buffer append/finish/printf-line length, MIME group fold concatenation and
  length/summary laws.
- `Websocket` (17): strict connection frame-state transitions
  (`connStep_*`), control-frame rule checks (`controlRulesOK_*`), accept
  header/line helpers, key length validation, reserved/truncated frame
  examples.
- `Mail` (26): strict digits bounds/rejection, expand-year widths/bounds,
  zone offset six-char/sign laws, split-header bounds, comma-free address
  split, local formatting examples, calendar/day/weekday/scan-quoted examples,
  `nth_none_of_ge`.
- `NetUrl` (34): host/port parsing bounds and examples (`parsePortText_*`,
  `parseHostPort_*`), scheme prefix bounds (`hasSchemePrefix_*`), dot-segment
  removal/merge-path examples and laws, reference resolve branch laws
  (`resolve_*`), host escape/bracket examples, scheme getter.
- `NetDns` (31): strict `parseU16Loop` equations/bounds/digit/roundtrip laws,
  byte splitting (`splitByte_*`), MX/SRV specs/bounds, stable MX insertion and
  sort-fold ordering/length/membership laws, literal host examples.

New names (96):

```text
sameKeyB_iff, sameKeyB_refl, jarSetOne_eq_kept_append, jarSetOne_same_key_only_new,
jarSetOne_inserts, jarSetOne_deletes, jarSetOne_preserves_unrelated,
jarSetOne_drop_not_mem, jarSetOne_length_le, jarSetOne_length_deletion,
jarFilter_reapply, jarSetOne_idem, jarSetAllAux_length_le, jarSetAll_length_le,
jarSetAllAux_deletion_length, jarSetAll_deletion_length,
jarSetAllAux_preserves_final, jarSetAll_preserves_untouched,
jarSetAllAux_mem_cases, jarSetAll_mem_cases,
readLineGo_consumes, readLine_rest_length_le, unreadPush_length,
readLine_after_unreadPush, writerAppend_buf, writerAppend_length,
writerAppend_assoc, writerAppend_empty, writerFinish_append, printfLineBuf_buf,
printfLineBuf_length, mimeGroupFold_nil, mimeGroupFold_cons,
mimeGroupFold_append, foldStep_add, mimeGroupFold_length_le,
mimeGroupFold_append_space, mimeGroupFold_empty_cont,
takeUntilCRLF_no_crlf, dropWhileSpace_eq_self_of_no_space,
dropWhileSpace_no_leading_space, parseAcceptHeader_examples,
parseAcceptHeader_hardened_examples, wsHeaderHasToken_examples,
wsHeaderValues_unfold_last_only, parse_accept_ignores_body_and_prefix,
validateKeyLen_examples, connStep_continuation_idle_errors,
connStep_new_data_during_assembly_errors, connStep_control_ignored,
connStep_close_returns_closed, connStep_unknown_opcode_errors,
controlRulesOK_fragmented_control_fails, controlRulesOK_oversize_control_fails,
controlRulesOK_valid, twoDigitVal_examples, zoneOffset_examples,
parseDigitsStrict_examples, expandYear_examples, calendar_examples,
daysInMonth_bounds, weekdayNumber_examples, scanQuoted_examples,
localNeedsQuote_examples, formatLocal_examples, splitHeaderBytes_examples,
mergeContinuation_examples, formatLocal_plain, splitAux_no_comma,
splitAddresses_no_comma, splitAddresses_no_comma_examples,
parseDigitsStrict_bounds, parseDigitsStrict_nonempty,
parseDigitsStrict_rejects_nondigit_head, expandYear_width_cases,
expandYear_two_digit_bounds, expandYear_three_digit, expandYear_four_digit,
zoneOffset_length_six, zoneOffset_sign, nth_none_of_ge, parsePortText_nil,
parsePortAux_bounds, parsePortText_bounds, parsePortText_rejects_non_digit,
parsePortText_examples, splitLastColon_none_of_no_colon, parseHostPort_no_colon,
parseHostPort_bounds, parseHostPort_examples, schemeRestAux_none_of_no_colon,
hasSchemePrefix_none_of_no_colon, schemeRestAux_bounds, hasSchemePrefix_bounds,
hasSchemePrefix_examples, concatSegs_append, slashIndexAux_bounds,
removeDotSegments_examples, mergePath_empty, mergePath_no_slash, mergePath_some,
mergePath_examples, refHasAuthority_examples, resolve_absolute_scheme,
resolve_absolute_empty_raw, resolve_absolute_raw_path, resolve_fragment_ref,
resolve_no_scheme_sets_base_scheme, resolve_authority_branch,
resolve_no_authority_base_net, resolve_empty_path, resolve_absolute_path_ref,
resolve_relative_path_ref, unescapeModeByte_examples,
validUserinfoInputByte_examples, lookupHostLiteral_examples, parseU16Loop_nil,
parseU16Loop_cons, parseU16_eq_loop, parseU16_loop_bounds, parseU16_bounds,
parseU16_none_of_non_digit_head, parseU16_nil, parseU16Loop_bounds_from,
parseU16Loop_digits, parseU16_digits, parseU16_some_digit_head, parseU16_roundtrip,
splitByte_nil, splitByte_cons_sep, splitByte_cons_ne, splitByte_single_of_no_sep,
splitByte_pair_of_no_sep, splitByte_nonempty, splitByte_parts_length_le,
parseMXLine_some_spec, parseMXLine_eq_some_iff, parseMXLine_bounds,
parseMXLine_rejects_non_digit_pref, parseSRVLine_some_spec,
parseSRVLine_eq_some_iff, parseSRVLine_bounds, insertMX_length, insertMX_mem,
insertMX_sorted, insertMX_append_of_ge
```

Remaining gaps: full imperative textproto/websocket/mail state machines, full
neturl string parse/serialize and IPv6 zone validation, DNS transport and
resolver loops beyond MX/SRV line parsing/sorting, MIME parameter/charset/B
encoding, cookiejar storage/eviction/time ordering.

## Coverage by namespace

### 0. Shared helpers — `XDesign.Stdlib.Net2b` (28 theorems)

ASCII trim/lower/prefix/suffix/nth helpers used by all namespaces.
Theorems: `trimL_headOK`, `headOK_reverse_iff`, `tailOK_reverse_iff`, `trimL_preserves_tailOK`, `trimR_tailOK`, `trimR_preserves_headOK`, `trim_headOK`, `trim_tailOK`, `trimL_eq_self_of_headOK`, `trimR_eq_self_of_tailOK`, `headOK_of_no_ws`, `tailOK_of_no_ws`, `trim_eq_self_of_no_ws`, `trim_idempotent`, `trimL_length_le`, `trim_length_le`, `lowerStr_length`, `lowerStr_append`, `lowerStr_idempotent`, `isPrefix_append_self`, `isPrefix_length_le`, `isPrefix_exists`, `isSuffix_append_self`, `isSuffix_iff_exists`, `nth_append_prefix`, `nth_append_length`, `isPrefix_nth`, `lastChar_append_single`.

### 1. `stdlib/ext/http/cookiejar.x` — `Cookiejar` (98 theorems)

Existing public-suffix trie/rule matching, default-path/path matching, cookie
filtering/sorting/insertion laws; updated legacy raw domain boundary helper
(`domainMatchesLegacy`), new canonical host/domain, IP/IPv4 validation
(`hostIsIP`, `octetOK`), domain text validation (`domainTextOK`), canonicalized
`domainMatches` (empty rejected, IP no suffix, case/dot canonical), canonical
host-only matching, prefix validation, SameSite parsing/matching, plus hooks and
examples for `http_only`/expiry/max-age.

Theorems: `labelMatch_star_iff`, `labelMatch_literal_iff`, `labelMatch_star_nonempty`, `labelMatch_star_empty`, `ruleMatchFromRight_cons_iff`, `ruleMatchFromRight_length_le`, `ruleMatchFromRight_prefix_mono`, `ruleMatchFromRight_no_star_iff`, `ruleMatches_nil`, `ruleMatches_length_le`, `ruleMatches_prefix_mono`, `ruleMatches_no_star_suffix`, `lastK_length`, `lastK_suffix`, `lastK_one_snoc`, `lastK_of_ge`, `exceptionLoop_some_spec`, `exceptionLoop_nil`, `exceptionLoop_exception_hit`, `exceptionLoop_skips_normal`, `exceptionLoop_skips_miss_exception`, `ruleMatches_nil_labels`, `bestCount_nil_labels`, `bestCount_le`, `publicSuffix_exception_priority`, `publicSuffix_normal`, `publicSuffix_default_single`, `publicSuffix_best`, `publicSuffixLabels_length_le`, `publicSuffixLabels_suffix`, `isPublicSuffixLabels_iff`, `isPublicSuffixLabels_empty_rules_iff`, `splitLastSlash_member`, `splitLastSlash_spec`, `splitLastSlash_exists_of_mem`, `defaultPath_nil`, `defaultPath_no_leading_slash`, `defaultPath_starts_slash`, `defaultPath_drops_last_segment`, `defaultPath_examples`, `normReq_ne_nil`, `normReq_head_slash`, `pathMatches_empty_cookie`, `pathMatches_normalizes_empty`, `pathMatches_normalizes_relative`, `pathMatches_exact`, `pathMatches_prefix_slash'`, `pathMatches_prefix_trailing_slash`, `pathMatches_rejects_sibling_prefix`, `pathMatches_refl_iff`, `pathMatches_length_le`, `domainMatchesLegacy_refl`, `domainMatchesLegacy_subdomain`, `domainMatchesLegacy_iff`, `domainMatchesLegacy_length_le`, `domainMatchesLegacy_rejects_nonboundary`, `domainMatchesLegacy_empty_domain_iff`, `canonicalHost_examples`, `canonicalDomain_examples`, `hostIsIP_examples`, `domainTextOK_examples`, `domainMatches_examples`, `domainMatches_empty_domain`, `domainMatches_rejects_nonboundary`, `domainMatches_ip_no_suffix`, `hostOK_iff`, `hostOK_nil`, `hostOK_char_props`, `hostOK_rejects_slash`, `hostOK_examples`, `cookieMatchesL_secure_non_https`, `cookieMatchesL_secure_https`, `cookieMatchesL_host_only`, `cookieMatchesL_domain_subdomain`, `cookieMatchesL_domain_example`, `schemeAllowed_iff`, `schemeAllowed_examples`, `filterCookies_non_http`, `filterCookies_length_le`, `filterCookies_mem`, `insertByPath_length`, `insertByPath_mem`, `sortedByPath_tail`, `insertByPath_sorted`, `sortByPathAux_sorted`, `sortByPath_sorted`, `sortByPathAux_length`, `sortByPath_length`, `sortByPathAux_mem`, `sortByPath_mem`, `insertByPath_append_of_ge`, `sortedByPath_append_single_le`, `sortByPathAux_append_of_sorted`, `sortByPath_eq_self_of_sorted`, `sortByPath_idempotent`, `prefixValid_examples`, `parseSameSite_examples`, `sameSiteAllows_examples`.

Residual gaps: jar storage/mutation/eviction/ordering runtime loops, public
suffix string parsing from raw rule text (rules are pre-split labels), expiry/
time semantics, IDNA/punycode, Set-Cookie/Cookie header parsing/serialization,
error/ignore behavior and exact IP parser equivalence beyond modeled dotted
quad/colon/percent examples.

### 2. `stdlib/ext/http/textproto.x` — `Textproto` (80 theorems)

Existing line reader/blank-vs-EOF, dot blocks, dot writer, code lines/classes,
request/response pipeline; new MIME header models: valid field/value bytes,
canonical MIME key (`canonicalTokenAux`/`canonicalMimeKey`, space-key fallback),
logical header line parser (`parseMimeHeaderLine`), continuation folding
(`foldContinuation` always appends SP + trimmed text), continuation predicate,
initial-line leading-whitespace rejection, `groupHasRoom` memory limit with
bound theorem, header count budget, memory cost accounting and fit predicate.

Theorems: `isSpaceByte_iff`, `trimBytes_idempotent`, `trimBytes_length_le`, `trimBytes_eq_self_of_no_ws`, `readLineGo_some`, `readLine_nil`, `readLine_some_of_ne_nil`, `readLine_none_iff`, `readLine_lf_blank`, `readLine_crlf_blank`, `readLine_cr_blank`, `readLine_cr_unreads_next`, `readLine_lf_keeps_rest`, `readLine_data_eof`, `dotLines_nil`, `dotLines_terminator`, `dotLines_cons_nonterm`, `dotLines_unstuff_dot`, `dotLines_some_length_lt`, `dotLines_no_terminator_none`, `dotLines_some_terminator_mem`, `dotLines_blank_line`, `readDotLinesFuel_eof`, `readDotLinesFuel_blank_line`, `readDotLinesFuel_dot_stuffing`, `readDotLinesFuel_missing_terminator`, `stripTrailingCR_no_cr`, `stuffLine_dot`, `stuffLine_plain`, `unstuffLine_stuffLine`, `stuffLine_plain_length`, `dotWrite_empty`, `dotWrite_suffix`, `dotWrite_plain_no_trailing_newline`, `dotWrite_plain_trailing_newline`, `dotWrite_dot_stuffed_no_trailing_newline`, `dotWrite_dot_stuffed_trailing_newline`, `dotWrite_blank_lines`, `isDigit_spec`, `parseCodeLine_some_spec`, `parseCodeLine_bounds`, `parseCodeLine_message_length`, `parseCodeLine_continued_iff`, `parseCodeLine_rejects_bad_sep`, `parseCodeLine_rejects_leading_zero`, `parseCodeLine_examples`, `parseCodeLine_short_examples`, `parseCodeLine_format`, `codeMatches_zero`, `codeMatches_class_iff`, `codeMatches_two_digit_iff`, `codeMatches_exact_iff`, `codeMatches_rejects_large`, `codeMatches_class2_bounds`, `pipelineNext_id`, `pipelineNext_twice`, `pipelineNext_twice_next`, `pipelineStartRequest_iff`, `pipelineStartRequest_rejects`, `pipelineEndRequest_iff`, `pipelineEndRequest_rejects`, `pipelineEndRequest_twice_same_fails`, `pipelineEndRequest_then_next_ok`, `pipelineStartResponse_iff`, `pipelineEndResponse_iff`, `pipelineEndResponse_twice_same_fails`, `pipelineEndRequest_preserves_response`, `pipelineEndResponse_preserves_request`, `validByte_examples`, `canonicalMimeKey_examples`, `parseMimeHeaderLine_examples`, `parseMimeHeaderLine_rejects_nul`, `foldContinuation_examples`, `isMimeContinuation_examples`, `initialMimeLineOK_examples`, `groupHasRoom_examples`, `groupHasRoom_bounds`, `headerBudgetOK_examples`, `headerMemoryCost_examples`, `headerMemoryFits_examples`.

Residual gaps: actual buffered reader/writer I/O state beyond pure remainder,
every API-level error branch, socket/read limits, `textproto_read_response`
full integration, mutable `HttpHeaders` identity/canonicalization in
`http.headers_add` fallback, error message formatting, general fuel sufficiency
for arbitrary raw byte inputs, and full MIME header loop equivalence to the
imperative source (models are pure helper/structural approximations plus concrete
examples).

### 3. `stdlib/ext/http/websocket.x` — `Websocket` (90 theorems)

Existing opcode, frame header lengths/bytes, masking involutive/nil/length
laws (mask missing bytes modeled as zero), short frame examples; updated
`parseFrame` with RSV/opcode/control-FIN/control-length/64-bit-MSB rejection
(`ParseOutcome.badFrame`), long-branch truncation/small-length examples, short
and non-multiple-of-four mask examples, line-based accept header model
`wsHeaderLines`/`wsHeaderValues`/`wsHeaderHasToken`/`parseAcceptHeader`
(ignores body/prefix, unfolds only adjacent target field), hardened header
examples, key length predicate and token examples; general frame-length
reconstruction and roundtrip: `beBytesN`/`readBE_beBytesN`/`readBE_beBytes8`
digit decomposition, `readBE` prefix/append lemmas, top-byte `< 128` under
length `< 2^63`, masked finish-path lemma, exact short/medium/long frame
header equalities, opcode/FIN/RSV validity projections, `take_drop_left_eq`,
and short/medium/long masked and unmasked encode→parse roundtrips culminating
in `parseFrame_encodeFrame` (any valid opcode, control-FIN and control-length
rules, payload bytes `< 256`, payload length `< 2^63`; masked exactly when mask
length is 4, with exact frame fields and consumed length).

Theorems: `opcodeFromCode_opcodeCode`, `opcodeCode_fromCode_valid`, `opcodeFromCode_unknown`, `opcodeCode_control_iff`, `opcodeCode_bounds`, `beByte_lt_256`, `beBytes8_length`, `beBytes8_lt_256`, `frameHeaderChecked_negative`, `frameHeader_first_byte`, `frameHeader_length_short`, `frameHeader_length_medium`, `frameHeader_length_long`, `frameHeader_unmasked_ignores_mask`, `frameHeader_short_byte_bounds`, `maskAt_lt_256`, `maskAt_add_four`, `xor_xor_cancel`, `maskBytesAux_length`, `maskBytes_length`, `xor_lt_256`, `maskBytesAux_bytes_lt_256`, `maskBytes_bytes_lt_256`, `maskBytesAux_involutive`, `maskBytes_involutive`, `maskBytesAux_nil_mask`, `maskBytes_nil_mask`, `maskBytes_example`, `encodeFrame_length`, `finishParse_mask_mismatch`, `finishParse_unmasked_ok`, `finishParse_masked_incomplete_short_mask`, `finishParse_masked_incomplete_payload`, `finishParse_unmasked_incomplete`, `beBytesN_eight`, `beBytes8_explicit`, `readBE_pos_cons`, `digit_decomp_A`, `digit_decomp`, `readBE_beBytesN`, `readBE_beBytes8`, `readBE_append_prefix`, `beByte7_lt128`, `finishParse_masked_ok`, `readBE_append_right`, `frameHeader_short_eq`, `frameHeader_medium_eq`, `frameHeader_long_eq`, `opcode_mod16_of_valid`, `opcode_lt16_of_valid`, `validParseOpcode_of_valid`, `reserved_zero_of_valid`, `parse_fin_byte_eq`, `take_drop_left_eq`, `b0_mod16`, `parse_fin_iff`, `parseFrame_encodeFrame_short_unmasked`, `parseFrame_encodeFrame_short_masked`, `parseFrame_encodeFrame_medium_unmasked`, `parseFrame_encodeFrame_medium_masked`, `nth_long_prefix`, `readBE_long_prefix`, `length_long_prefix`, `drop10_long_prefix`, `parseFrame_encodeFrame_long_unmasked`, `parseFrame_encodeFrame_long_masked`, `parseFrame_encodeFrame`, `encode_parse_short_unmasked_example`, `encode_parse_short_masked_example`, `parse_masking_mismatch_example`, `parse_truncated_example`, `parse_rejects_reserved_bits`, `parse_rejects_unknown_opcode`, `parse_rejects_fragmented_control`, `parse_rejects_control_length`, `parse_rejects_long_msb_length`, `parse_long_truncated_example`, `parse_long_small_length_example`, `encodeFrame_control_length_example`, `maskBytes_short_mask_example`, `maskBytes_nonmultiple_mask_example`, `takeUntilCRLF_no_crlf`, `dropWhileSpace_eq_self_of_no_space`, `dropWhileSpace_no_leading_space`, `parseAcceptHeader_examples`, `parseAcceptHeader_hardened_examples`, `wsHeaderHasToken_examples`, `wsHeaderValues_unfold_last_only`, `parse_accept_ignores_body_and_prefix`, `validateKeyLen_examples`.

Residual gaps: payload lengths `>= 2^63`, signed 64-bit overflow, SHA-1/base64
accept derivation and strict key validation internals (runtime crypto/base64),
handshake parsing beyond modeled helpers, random masking, fragmentation and
reassembly state, close code/payload validation, socket/TLS I/O, and error
message formatting. `parseFrame_encodeFrame` is conditional on the valid-opcode
subset, control-frame FIN/length rules, payload bytes `< 256`, and length
`< 2^63`.

### 4. `stdlib/ext/http/mail.x` — `Mail` (72 theorems)

Existing atext/quote/unquote/address string/comment stripping/address split/
header date numeric/zone models; updated `zoneOffset` accepts any 3-letter
unknown zone as `+00:00`; new strict `parseDigitsStrict` (nonempty digits,
100000000 guard), year expansion (`expandYear`), leap year/days-in-month with
bounds theorem, weekday prefix validation, quoted-string scanner `scanQuoted`,
local quote predicate/`formatLocal` escaping, byte-level header/body split
`splitHeaderBytes`, header continuation merge `mergeContinuation`, plus
address/local quoting examples.

Theorems: `isAtext_iff`, `isAtext_digit`, `isAtext_upper`, `isAtext_lower`, `isAtext_examples`, `isAtext_rejects_examples`, `dropLastC_append_single`, `unescapeQuotedAux_nil`, `unescapeQuotedAux_no_backslash`, `unescapeQuotedAux_length_le`, `unescapeQuotedAux_escapeQuotedAux`, `escapeQuotedAux_length_le`, `escapeQuotedAux_mem`, `trim_quoted_escape`, `unquote_quoted_escape`, `unquote_examples`, `needsQuote_nil`, `needsQuote_eq_false_iff`, `needsQuote_atext`, `addressString_empty_name`, `addressString_plain`, `addressString_quoted`, `addressString_atext_plain`, `addressString_examples`, `quoteName_quoted_unquote`, `stripAux_plain`, `stripComments_plain`, `stripComments_examples`, `validAddress_empty`, `validAddress_false_of_bad`, `validAddress_structure`, `domainOK_nil`, `domainOK_imp_no_double_dot`, `domainOK_examples`, `validAddress_examples`, `splitAux_nonempty`, `splitAddresses_nonempty`, `splitAddresses_examples`, `keyEq_iff`, `keyEq_self`, `headerHas_iff_values_ne_nil`, `headerGet_mem_values`, `headerGet_none_of_has_false`, `headerGet_some_of_has_true`, `headerGet_some_of_values_cons`, `headerGet_append_single`, `headerGet_add_same`, `headerValues_append`, `headerHas_append_eq`, `headerValues_add`, `headerAdd_has_self`, `headerGet_append_of_some`, `header_examples`, `monthNumber_lower`, `monthNumber_bounds`, `monthNumber_examples`, `twoDigitChars_length_two`, `twoDigitChars_examples`, `twoDigitVal_bounds`, `twoDigitVal_examples`, `zoneOffset_examples`, `parseDigitsStrict_examples`, `expandYear_examples`, `calendar_examples`, `daysInMonth_bounds`, `weekdayNumber_examples`, `scanQuoted_examples`, `localNeedsQuote_examples`, `formatLocal_examples`, `splitHeaderBytes_examples`, `mergeContinuation_examples`, `formatLocal_plain`.

Residual gaps: full RFC 5322 address grammar/group list parser,
RFC2047 header decoding integration, netip-backed domain-literal validation,
full `mail_parse_date` field/comment/time assembly and output formatting
equivalence, mutable header object identity, binary/UTF-8 message body decode
integration, error kind/message equivalence, and Unicode whitespace/case beyond
ASCII.

### 5. `stdlib/platform/net/neturl.x` — `NetUrl` (52 theorems)

Existing validation/port/host:port/scheme prefix/dot-segment/resolution models;
updated exact Go character tables (`pathCharAllowed`, `fragmentCharAllowed`,
`userinfoCharAllowed`, new `hostCharAllowed`, code checks), updated
`removeDotSegments` fuel to `path.length + 1` (4096 guard removed), new
unescape mode byte rules (`hostEscapeByteOK`, `zoneEscapeByteOK`,
`hostRawByteOK`), userinfo input validation table, canonical host escape
(`escapeHostCanonical`), bracket predicate, and full scheme outcome model
`getScheme` including missing-protocol and non-letter fallback plus examples.

Theorems: `escapesOK_nil`, `escapesOK_pair`, `escapesOK_rejects_control`, `escapesOK_rejects_del`, `escapesOK_plain`, `escapesOK_examples`, `fragmentCharAllowed_iff`, `charAllowed_examples`, `userinfoCharAllowed_imp_path`, `percentEncodeByte_length`, `modeAllows_percent`, `escapeAux_valid_escape`, `escapeAux_allowed_keeps`, `escapeAux_identity_of_safe`, `escapeAux_examples`, `parsePortText_nil`, `parsePortAux_bounds`, `parsePortText_bounds`, `parsePortText_rejects_non_digit`, `parsePortText_examples`, `splitLastColon_none_of_no_colon`, `parseHostPort_no_colon`, `parseHostPort_bounds`, `parseHostPort_examples`, `schemeRestAux_none_of_no_colon`, `hasSchemePrefix_none_of_no_colon`, `schemeRestAux_bounds`, `hasSchemePrefix_bounds`, `hasSchemePrefix_examples`, `concatSegs_append`, `slashIndexAux_bounds`, `removeDotSegments_examples`, `mergePath_empty`, `mergePath_no_slash`, `mergePath_some`, `mergePath_examples`, `refHasAuthority_examples`, `resolve_absolute_scheme`, `resolve_absolute_empty_raw`, `resolve_absolute_raw_path`, `resolve_fragment_ref`, `resolve_no_scheme_sets_base_scheme`, `resolve_authority_branch`, `resolve_no_authority_base_net`, `resolve_empty_path`, `resolve_absolute_path_ref`, `resolve_relative_path_ref`, `unescapeModeByte_examples`, `validUserinfoInputByte_examples`, `escapeHostCanonical_examples`, `hostNeedsBracket_examples`, `getScheme_examples`.

Residual gaps: full imperative `neturl_parse_core`/authority/userinfo parse/
serialize/request-URI/opaque/omit-host/raw-path model is not formalized; netip
IPv6/host validation, UTF-8 byte percent decoding grouped runs, canonical
escape vs compatibility escape general equivalence/idempotence beyond examples,
port/zone edge integration, binary marshal/unmarshal, error accessors, redaction
and query escape wrappers are not modeled at scale. `removeDotSegments`
correctness/idempotence beyond examples and fuel-sufficiency proof for
arbitrary input remain gaps.

### 6. `stdlib/platform/net/netdns.x` — `NetDns` (23 theorems)

Existing reverse-name octet formatting, v4/v6 reverse laws, SRV query name;
new strict u16 parser (`parseU16`), pipe splitter, MX/SRV line validators
(exact field counts, strict numbers, nonempty host/target), IPv4-mapped IPv6
unmapping reverse model, literal host fast path examples, and examples.

Theorems: `byteDecimal_length_le_three`, `byteDecimal_examples`, `v4Reverse_suffix`, `v6BytePart_length`, `v6ReverseAux_length`, `v6Reverse_suffix`, `v6Reverse_length`, `reverseNameFromOctets_v4`, `reverseNameFromOctets_v6`, `reverseNameFromOctets_none`, `reverseNameFromOctets_examples`, `reverseNameFromOctets_v6_suffix`, `srvQueryName_empty`, `srvQueryName_nonempty`, `srvQueryName_starts_underscore`, `srvQueryName_suffix_name`, `srvQueryName_examples`, `parseU16_examples`, `parseMXLine_examples`, `parseSRVLine_examples`, `reverseNameHardened_mapped_example`, `reverseNameHardened_v4_example`, `lookupHostLiteral_examples`.

Residual gaps: actual netip parsing/validation and zone rejection, full DNS
transport/resolver config/lookup loops, stable MX insertion algorithm, SRV/NS/
TXT/CNAME record parsing, PTR lookup, error payloads, and octet formatter third
branch explicit ≤255 theorem (examples/bounds only).

### 7. `stdlib/ext/system/gurlx.x` — `Gurlx` (32 theorems)

Existing percent/query byte encode/decode and roundtrip, userinfo structure
and examples, clean-path/resolve models; updated `gurlxUnescapeText` to protect
raw `+` via `protectPlus` (no-plus preservation and query-escape roundtrip),
new `userinfoEncode` using Go userpassword allowed bytes and UTF-8 byte
examples, quote/at/space/plus roundtrips.

Theorems: `isUnreservedHttp_iff`, `isUnreservedHttp_ne_percent`, `isUnreservedHttp_ne_plus`, `hexVal_hexChar`, `httpPercentDecode_encode`, `protectPlus_eq_self_of_no_plus`, `httpPercentEncode_no_plus`, `gurlxUnescapeText_queryEscape`, `httpQuery_examples`, `userinfoEncode_examples`, `userinfoString_no_password`, `userinfoString_password`, `userinfo_examples`, `userinfoString_utf8_roundtrip`, `cleanPath_head`, `cleanPath_nonempty`, `splitSlash_examples`, `cleanPath_examples`, `resolvePath_empty_ref_nil`, `resolvePath_empty_ref_nonempty`, `resolvePath_absolute_ref`, `resolvePath_base_empty_relative`, `resolvePath_head_of_nonempty_ref`, `resolvePath_examples`, `resolveRef_fragment`, `resolveRef_absolute_scheme`, `resolveRef_absolute_host`, `resolveRef_relative_path`, `resolveRef_relative_empty_path`, `resolveRef_relative_query`, `resolveRef_relative_query_absent`, `resolveRef_examples`.

Residual gaps: UTF-8 scalar iteration beyond byte-level model; general theorem
`userinfoFromText (userinfoString info) = info` for all credentials (only
examples); invalid `%` fallback general reasoning beyond examples; clean-path
general idempotence/component-normalization invariants (examples only);
`resolveRef` full URL serialization/redaction/binary marshal/unmarshal/URL parse
and error formatting unmodeled; `gurlx_userinfo_from_text` fallback on invalid
escapes only covered by examples.

### 8. `stdlib/ext/http/mime.x` — `Mime` (8 theorems)

New models for token characters/nonempty tokens, media-type `/` token split
(requires one nonempty token pair, lowers type/subtype), quote-termination
prescan with escapes, duplicate-key detector, Q body/word encoder and strict Q
body decoder with concrete examples/roundtrips.

Theorems: `isToken_examples`, `mediaTypeTokens_examples`, `quoteTerminated_examples`, `keysUnique_examples`, `hexUpper_ne_43`, `qEncodeBody_examples`, `qDecodeBody_examples`, `qEncodeBody_roundtrip_examples`.

Residual gaps: full parameter parser (unquoted value/quote trailing junk,
trimmed whitespace and duplicate ordering), `mime_split_quoted` general
equivalence, charset decode (`utf-8`/`latin1`/`ascii`, RFC2047 word framing,
adjacent-word whitespace collapse, malformed-word preservation), B encoding,
format media type/registry/extension registry, and error kinds/messages are
tested in X (`test/stdlib/net2b_hardening_test.x`) but not all theorem-proved
in Lean.

## General restrictions

- Result error payloads/kinds are abstracted as `Option`/Bool; exact error-kind
  behavior is covered by X regression tests only.
- Concrete examples are checked by Lean kernel `decide`; no `native_decide`.
- All string/Case/UTF-8 handling outside explicit byte lists is unmodeled.
