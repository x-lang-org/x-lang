# Proof Ledger: StdlibNetPath

**File:** `formal/XDesign/StdlibNetPath.lean`
**Namespace:** `XDesign.Stdlib.NetPath`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Build command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake build XDesign.StdlibNetPath
```
**Build result:** success (4 jobs). Warnings are only deprecation/linter warnings, no errors.
**Checks:** 125 `theorem` declarations at the original round (now 215, see the deepening round below); no `sorry`, `admit`, or custom `axiom`. Temporary `#print axioms` checking (original round) shows every theorem depends only on subsets of `[propext, Classical.choice, Quot.sound]` (16 no axioms, 38 only `[propext]`, 24 `[propext, Classical.choice]`, 14 `[propext, Quot.sound]`, 33 `[propext, Classical.choice, Quot.sound]`; total 125; no `sorryAx` or user axioms).

## Model conventions

- Strings are `List Nat` of ASCII/byte character codes (`Str`), matching X's character-as-integer view. `/` = 47, `\` = 92, `.` = 46, `*` = 42, `?` = 63, `:` = 58, `;` = 59, `=` = 61, `-` = 45, `+` = 43, `%` = 37, `"` = 34.
- `Option` models X `Result` where only success/failure (not the error payload) matters.
- Models are faithful reductions of the source control flow, sometimes restricted to a well-behaved domain for roundtrip theorems (e.g. bytes `< 256`, decimal output of bytes, delimiter-free components). Restrictions and unmodeled pieces are listed below.

## Coverage and theorem list (by source module)

### `stdlib/platform/fs/path.x` — namespace `Path` (29 theorems)
Modeled: separator predicates, `split`, `baseName`, `extension` (reverse last-dot scan), `joinStyle`/`joinGo`, wildcard matcher `pmatchFuel`/`pmatch` (fueled counterpart of `path_match_from`).

- Separators/split: `sepChar_isSep`, `isSep_dot`, `isSep_ne_of_not`, `split_concat`, `split_file_no_sep`, `split_dir_ends_sep`
- Base name: `takeNonSep_no_sep`, `dropWhile_isSep_cases`, `baseName_nonempty`, `baseName_all_nonsep_or_root`, `baseName_snoc_sep`
- Extension: `extRevAux_none_of_no_dot`, `extRevAux_some_decomp`, `extension_dot_split`
- Join: `joinStyle_nil`, `joinStyle_single`, `joinGo_append_empty`, `joinStyle_append_empty`, `joinStyle_leading_empty`, `joinStyle_pair_nosep`, `joinStyle_pair_sep_left`, `joinStyle_pair_sep_right`, `lastOf_append_single`
- Wildcard: `dropStars_len`, `pmatch_doublestar`, `starSuffixes_empty_iff`, `pmatch_star_iff`, `pmatch_qmark_iff`, `pmatch_cons_literal`, `pmatch_literal`

Key laws: join is unit on empty input, ignores empty parts, and inserts a separator exactly at the non-separator boundary; wildcard `**` matches arbitrarily (including separators/empty), `*` matches separator-free strings (characterized iff), `?` matches one non-separator character, and literal wildcard-free separator-free patterns match exactly the equal string.

### `stdlib/platform/fs/pathx.x` — namespace `Pathx` (10 theorems)
Modeled: trailing separator normalization/push/pop and `addExtension`.

`hasTrailingSep_append_single`, `pushTrailingSep_idempotent`, `hasTrailingSep_pushTrailingSep`, `popTrailingSep_pushTrailingSep`, `popTrailingSep_single_slash`, `popTrailingSep_empty`, `addExtension_empty`, `addExtension_dot`, `addExtension_nodot`, `addExtension_prefix_exists`.

### `stdlib/platform/time/timeepoch.x` + `time.x` — namespace `TimeEpoch` (13 theorems)
Modeled: Gregorian `isLeap`, `daysInYear`, `daysInMonth`, floor division/modulo wrappers (`Int.fdiv`/`Int.fmod`), epoch second decomposition, Howard Hinnant `daysFromCivil`.

`isLeap_add_400`, `daysInMonth_bounds`, `leap_examples`, `isLeap_iff`, `floorDiv_eq_ediv`, `floorMod_eq_emod`, `floorMod_nonneg`, `floorMod_lt`, `floorDiv_mul_add`, `epoch_decompose`, `dfc_epoch`, `dfc_succ_day`, `dfc_mar_apr`.

Key laws: leap status is 400-periodic; exact Gregorian characterization; every month has 28..31 days; floor div/mod satisfy `q*b + r = a`, `0 ≤ r < b` for positive `b` and agree with Lean's Euclidean `/` `%`; epoch seconds decompose uniquely into day quotient + remainder in `[0,86400)`; `daysFromCivil 1970 1 1 = 0`; incrementing the day parameter increments the civil-day count; March 1 + 31 days = April 1.

### `stdlib/platform/net/netip.x` — namespace `NetIp` (19 theorems)
Modeled: dotted-quad IPv4 splitting/byte parsing/formatting, generic prefix masking/containment/overlap, abstract address successor/predecessor boundary checks.

- Dotted quad: `splitDots_cons_nodot`, `splitDots_ne_nil`, `splitDots_cons_dot`, `splitDots_concat_dot`, `splitDots_nodot_list`, `fmtByte_nodot`, `parseByteChars_fmtByte`, `parseV4_formatV4`
- Prefix/CIDR: `prefixContains_iff_mask`, `prefixContains_refl`, `prefixContains_symm`, `prefixContains_trans`, `prefixContains_mask_left`, `prefixContains_mask_both`, `prefixOverlap_symm`, `prefixOverlap_refl`, `prefixContains_overlap`
- Next/prev: `addrPrev_next`, `addrNext_prev`, `addrNext_overflow`

Key laws: for each byte `< 256`, the range-decomposed decimal formatter has no `.` and parses back exactly (including leading-zero rejection/`≤255` check); `parseV4 (formatV4 [a,b,c,d]) = some [a,b,c,d]`; prefix containment is an equivalence-like reflexive/symmetric/transitive relation equal to equality of masked addresses, invariant under masking, implies overlap, and overlap is symmetric/reflexive; next/prev roundtrip on in-range addresses and overflow returns `none`.

### `stdlib/platform/net/neturl.x` + `stdlib/ext/http/http.x` — namespace `NetUrl` (14 theorems)
Modeled: uppercase percent encoding/decoding, `http_percent_encode`/`http_percent_decode` core, and query escape/unescape with normalized `space ↔ +` behavior.

`hexVal_hexChar`, `isUnreserved_true_iff`, `isUnreserved_ne_percent`, `isUnreserved_ne_plus`, `isUnreserved_ne_space`, `pctDecode_pctEncode`, `queryDecode_queryEncode`, `query_space_plus`, `query_plus_roundtrip`, `component_plus_kept`, `decode_truncated_percent`, `decode_truncated_hex1`, `decode_bad_hex`, `decode_upper_hex`.

Key laws: hex digit format/parse roundtrip for nibbles `< 16`; percent decode recovers every input byte string `< 256` after percent encoding; query encode/decode roundtrip for byte strings `< 256`; `+` maps to space only in query mode, stays `+` in component mode; truncated/malformed escapes are rejected.

### `stdlib/ext/http/mime.x` — namespace `Mime` (13 theorems)
Modeled: token-character predicate, `needsQuote`, quoted-value escaping, unquoting parser core, space/tab filtering, unquoting roundtrip, and `splitQuoted` behavior.

`isTokenChar_iff`, `needsQuote_false_iff`, `token_not_space`, `escapeQuoted_eq_self`, `readQuotedAux_append_close`, `filterSpacesTabs_eq_self`, `isTokenChar_ne_quote`, `parseValue_formatValue`, `readQuotedAux_escapeQuoted_append_close`, `parseValue_formatValue_roundtrip`, `splitQuoted_preserves_backslash`, `splitQuoted_splits_semicolon`, `splitQuoted_escaped_quote_not_delimiter`.

Key laws: exact token-character characterization; needing quotes iff some char is not a token; quoting/escaping plus the value parser roundtrips for **all** values (`parseValue (formatValue v) = some v`), including values containing `"`/`\` (escaped quote/backslash is preserved by `splitQuoted` and unescaped exactly once by the value parser); `splitQuoted` preserves backslash escape sequences, does not treat an escaped quote as closing a quoted string, and splits on unquoted semicolons.

### `stdlib/platform/os/command_line.x` — namespace `CommandLine` (26 theorems)
Modeled: long/short name validation, provided-option counting, `addOption` repeatability rules, defaults insertion, and argument classification/scanning (`--` terminator).

- Names: `validLongName_nil`, `validLongName_cons_iff`, `validLongName_nonempty`, `validLongName_head`, `validLongName_tail`, `validLongName_examples`, `validShortName_empty`, `validShortName_single_iff`, `validShortName_long_false`, `validShortName_examples`
- Options/repeatability: `providedCount_nil`, `providedCount_append_same`, `addOption_none_implies`, `addOption_some_append`, `addOption_repeatable_some`, `addOption_fresh_some`, `addOption_duplicate_none`
- Defaults: `hasName_append_single`, `hasName_of_true`, `applyDefaults_preserves`, `applyDefaults_head_added`
- Scanner: `scanArgs_terminator`, `scanArgs_true_all_positional`, `classify_short_body_nonempty`, `classify_long_body_nonempty`

Key laws: `--` is recognized as the option terminator and everything after it is positional; long/short bodies are nonempty; non-repeatable duplicate options are rejected iff a provided occurrence exists; repeatable options always succeed; fresh options append; adding a default preserves all existing present names, and a head spec with nonempty default adds its name when absent.

## Honest gaps (unmodeled or restricted)

- **`path.x`**: Windows-specific separator handling (`\` and drive/UNC logic) is only partly represented by the style parameter; lexical `clean`, `relative`, volume name, component equality/case folding, `root_length`, `components`, `split_list`, `is_clean`, `to_slash`/`from_slash`, `is_local` are not formally modeled. The wildcard matcher is modeled with explicit fuel (`pat.length + 1`); the source while-loop's step/termination argument is argued structurally but the executable loop itself is not extracted.
- **`osstr.x`**: `split_at_checked`, ASCII check, and `eq_ignore_ascii_case` are not modeled.
- **`timeepoch.x`/`time.x`/`timex.x`/`ctime.x`**: not modeled: the looping `calculate_year_day`/`calculate_month_day` (only Hinnant `daysFromCivil` and epoch decomposition are proved), full inverse civil-date conversion/roundtrip, 64-bit overflow/truncation semantics, duration parse/format/rounding, local-time/UTC runtime hooks (`gmtime_s`/`gmtime_r`), `timex` relative time text, and `ctime` formatting.
- **`netip.x`**: IPv6 hex-group parse/format, `::` compression longest-zero-run tie rules, mapped IPv4-in-IPv6 rendering, zone handling and zone-stripping in prefix conversion, prefix text parsing, `AddrPort` parsing, `prefix_compare`, and actual byte-array `next`/`prev` are not modeled. IPv4 formatting is modeled by explicit range decomposition (decimal digits for bytes `< 256`); byte values ≥256 are out of model. Prefix laws use an abstract width/block `Nat` mask rather than concrete 32/128-bit byte arrays.
- **`neturl.x` + `http.x`**: `neturl_escape_with_mode` (preserving valid `%XX` triples, path/fragment/userinfo character sets, UTF-8 scalar expansion), `validate_escapes`, RFC 3986 dot-segment removal, merge/resolve reference, full URL parse/serialize, host:port formatting, and query-list parsing are not modeled. Query escape is modeled as a single normalized function (space → `+` directly) equivalent to the source's two-step encode + `%20` replacement on well-formed encoded output; the replacement-equivalence proof itself is not formalized. `http_percent_encode` now percent-encodes the UTF-8 bytes of the input (`bytes.from_string`), so the byte-level model (`pctEncode` on bytes `< 256`) matches the source per byte; the UTF-8 scalar-to-byte conversion itself and the definition of `http_hex_value` are not separately modeled, and roundtrip is stated for byte strings `< 256`.
- **`mime.x`**: full `parse_media_type`/`format_media_type` assembly (splitting header/params, trimming, lowercasing, slash validation, parameter `k=v` parsing, semicolon/quote interaction outside simple split tests, charset/registry, RFC 2047 word decoding/encoding) is not modeled. `splitQuoted` now preserves backslash escape sequences (matching the fixed source; theorem `splitQuoted_preserves_backslash`), so escaped quotes/backslashes survive splitting and are unescaped exactly once by the value parser; `parseValue_formatValue_roundtrip` proves roundtrip for all values. Full splitter-to-parameter-list assembly is still unproved.
- **`mail.x`**: address/header/date helpers are not modeled.
- **`command_line.x`**: `validate_specs` duplicate-name/short checks are not proved as a whole (only name syntax and per-option behavior are modeled); full parse loop cursor/value consumption, `--name=value`, short options, unknown/missing-value error branches, option accessors (`has`/`count`/`value`/`values`/`usage`/`integer`/`require_value`), positional accessors, and `flagx` callback semantics are not modeled. `netdns.x` (reverse DNS names), `netaddr.x` (does not exist), `flagx.x` have no Lean model here.

---

## Deepening round (path clean, calendar, IPv6, URL/query, MIME, CLI)

The file now contains **215 theorem declarations** (up from 125; +90), organized
in the original namespaces (`Path`, `Pathx`, `TimeEpoch`, `NetIp`, `NetUrl`,
`Mime`, `CommandLine`) plus the appended deepening namespaces `Path2`,
`TimeEpoch2`, `NetIp2`, `NetUrl2`, `Mime2`, `CommandLine2` (all definitions/theorems live in `XDesign.Stdlib.NetPath`).
All 90 new theorems compile with `lake env lean XDesign/StdlibNetPath.lean`
(exit 0) using Lean core only; no `sorry`/`admit`/custom axioms.

### `Path2` (17 path/clean-component theorems)
Modeled: `isAsciiLetter`, Unix `isAbsUnix`, reversed-accumulator separator split
`splitGo`/`splitSep`/`compsU`, and the `path_clean_style` component stack
`cleanStep`/`cleanFold`/`cleanUnix` (`.` dropped, `..` cancels previous
non-`..` component or is kept relative; output `.` for empty relative,
leading `/` preserved).

New theorems: `isAsciiLetter_iff`, `isAbsUnix_iff`, `splitGo_ne_nil`,
`splitGo_prefix`, `splitGo_flush`, `splitSep_concat_sep`,
`splitSep_nosep_list`, `compsU_ne_nil_elem`, `splitSep_noslash`,
`cleanStep_nonempty`, `cleanFold_nonempty`, `cleanStep_abs_no_dotdot`,
`cleanFold_abs_no_dotdot`, `cleanUnix_empty`, `cleanUnix_slash`,
`cleanUnix_abs_dotdot`, `cleanUnix_examples`.

### `TimeEpoch2` (15 calendar/time-field theorems)
Modeled: Gregorian 400-year periodicity of `daysFromCivil`, leap/day-of-month
examples, seconds-of-day decomposition (`secOfDay`/`hourOf`/`minuteOf`/
`secondOf`), weekday offset/bounds/period (1970-01-01 = Thursday, index 4),
and inverse civil-date algorithm `civilFromDays` (Hinnant, `time.x:253`) with
epoch/example/roundtrip checks.

New theorems: `floorDiv_add_400`, `daysFromCivil_add_400`,
`dfc_2000_feb29_mar1`, `dfc_1900_not_leap`, `dfc_2000_leap`, `dfc_2024_mar1`,
`daysInMonth_examples`, `time_fields_bounds`, `time_fields_reconstruct`,
`weekday_bounds`, `weekday_epoch`, `weekday_period`, `civilFromDays_epoch`,
`civilFromDays_examples`, `civilFromDays_roundtrip_examples`.

### `NetIp2` (19 IPv6/IP/prefix/next theorems)
Modeled: `netip_hex_digit`, 1..4-digit hex group fold with `< 65536` bound,
two-byte grouping (`groupsToBytes`, 16 bytes for 8 groups), `::` zero-group
expansion (`v6Expand` length/prefix/right-take), prefix byte mask
(`maskByte` bounds/idempotence), IPv4-style byte parsing helpers, byte-list
increment with carry (`incBytes`/`incLast` length, byte bound, all-0xFF
overflow).

New theorems: `hexDigit_range`, `hexDigit_examples`,
`parseHexGroup_examples`, `foldHex_le`, `parseHexGroup_lt`,
`groupsToBytes_length`, `groupsToBytes_bytes`, `groupsToBytes_eight`,
`groupBytes_recombine`, `v6Expand_length`, `v6Expand_prefix`,
`v6Expand_right_take`, `maskByte_lt`, `maskByte_idem`, `incBytes_length`,
`incBytes_bytes`, `incBytes_all_ff_none`, `incLast_length`,
`incLast_all_ff_none`.

### `NetUrl2` (10 URL parser theorems)
Modeled: `neturl_parse_port_text` digit accumulator (empty → 0, ≤ 65535,
non-digits fail), `neturl_valid_optional_port_text` (`:` followed by digits),
`neturl_validate_escapes` (`%XX` pairs; rejects control chars and truncated or
invalid hex).

New theorems: `portText_examples`, `parsePortGo_lt`, `portText_lt`,
`portText_digit_some`, `validOptionalPortText_colon`,
`validOptionalPortText_ne`, `validOptionalPortText_examples`,
`validateEscapes_cons_ctrl`, `validateEscapes_examples`,
`validateEscapes_append_pct_free`.

### `Mime2` (13 MIME helper theorems)
Modeled: `mime_linear_ws_only`, `mime_hex_digit_value`, Q-encoding decoder
`qDecodeAux`/`qDecode` (`_` → space, `=XX` hex byte, printable/HTAB/LF/CR
literal, others rejected; output bytes < 256), and ASCII case mapping helpers.

New theorems: `wsOr_iff`, `linearWsOnly_true_iff`, `linearWsOnly_examples`,
`mimeHexVal_lt16`, `qDecode_examples`, `qDecodeAux_bytes_gen`,
`qDecodeAux_bytes`, `qDecode_bytes`, `asciiLowerNat_idempotent`,
`asciiLowerNat_lower`, `asciiUpperNat_upper`, `asciiLowerNat_upper`,
`asciiUpperNat_lower`.

### `CommandLine2` (16 CLI parser theorems)
Modeled: `command_line_validate_specs` duplicate long/short checks, `--name=value`
splitting (`splitInline`, concatenation reconstruction and no-`=` property),
long/short argument shape predicates, single-character short body, option lookup
`findOption?`, `providedCount` filter identity, and `scanArgs` `--` terminator.

New theorems: `validateSpecs_cons_true`, `validateSpecs_nil`,
`validateSpecs_examples`, `splitInline_cons_ne`, `splitInline_cons_eq`,
`splitInline_concat`, `splitInline_none_has_no_eq`, `splitInline_examples`,
`isLongArg_examples`, `isShortArg_examples`, `shortBodyOk_iff`,
`findOption?_name`, `findOption?_mem`, `findOption?_none_iff`,
`providedCount_eq_length_filter`, `scanArgs_has_no_opts_after_terminator`.

### Remaining gaps after the deepening round
- `path.x`: Windows drive/UNC `clean`, `relative`, `volume_name`,
  `component_equal`, `is_local`, `split_list`, `to_slash`/`from_slash`,
  `root_length`, `components` remain unmixed; the clean model is Unix-only and
  uses components with single separator `chSlash`.
- `time.x`: ISO-8601/RFC-2822/RFC-3339 parsing/formatting, `time_parse_zone_token`,
  month/weekday name tables, duration arithmetic/rounding, and localtime hooks
  remain unmodeled.
- `netip.x`: full IPv6 text parser (`netip_parse_v6_body`, `::` tie rules,
  zone stripping, IPv4-mapped forms), prefix text parsing, `AddrPort`,
  `prefix_compare`, and real byte-array `next`/`prev` remain unmodeled (only
  the group/expansion/mask/increment algebra is proved).
- `neturl.x`: `neturl_get_scheme`, `neturl_parse_host`/`parse_authority`,
  `neturl_parse_core` full assembly, `neturl_remove_dot_segments`,
  `neturl_resolve_reference`, `neturl_format_host_port`, and
  `neturl_unescape_with_mode` byte-run decoding remain unmodeled; only port,
  optional-port and escape-validation mechanics are added.
- `mime.x`: full `mime_parse_media_type`/`mime_format_media_type` parameter
  assembly, `mime_decode_charset`, RFC 2047 word decoding/encoding, registry,
  and quoted-parameter value parsing remain unmodeled; `qDecode` models the
  Q-encoding centre without charset decoding.
- `command_line.x`: full `command_line_parse` cursor loop, short option
  bundles, unknown/missing value errors, usage text, accessors
  (`has`/`count`/`value`/`values`/`integer`/`require_value`), and `flagx`
  remain unmodeled.
