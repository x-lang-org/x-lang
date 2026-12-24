# Proof Ledger: StdlibPlatformNetPathMore

**File:** `formal/XDesign/StdlibPlatformNetPathMore.lean`
**Namespace:** `XDesign.Stdlib.PlatformNetPathMore` (sections `PathxMore`, `NetUrlMore`, `NetIpMore`, `NetConnMore`, `TimeExtMore`, `UserMore`)
**Toolchain:** Lean 4.37.1 (core `Init` only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibPlatformNetPathMore.lean
```
**Check result:** exit 0, no output, no errors or warnings. The file is standalone
(no imports beyond core `Init`) and `formal/XDesign.lean` was not modified.
**Checks:** 50 `theorem` declarations; no incomplete proofs, no user axioms,
no host-side evaluation, no mutable list update primitive and no `split_ifs`.
Branch reasoning uses `by_cases` with `ite_eq_left` / `ite_eq_right`; arithmetic
uses `omega`; finite checks use kernel `decide`. File is UTF-8 without BOM, LF
line endings, trailing newline.
**Axiom sweep:** a temporary copy (under `C:/Users/ixion/workspace/tmp/`,
removed afterwards) appended `#print axioms` for all **50** theorem names and
was checked with Lean 4.37.1 (exit 0). Result: 10 depend on no axioms, 6 only on
`[propext]`, 6 on `[propext, Classical.choice]`, 6 on `[propext, Quot.sound]`,
and 22 on subsets of `[propext, Classical.choice, Quot.sound]` (all three); 0
use any other axiom. Representative checks: `pathx_is_sep_iff`
(`[propext]`), `splitLastSep?_none_iff` (`[propext, Quot.sound]`),
`neturl_validEncoded_iff`, `netip_addrUnmarshalBinary_roundtrip_v6`,
`netconn_send_all_positive_progress`, `time_ext_read_i64_be_bounds`,
`time_ext_append_binary_offset_rules`, `user_parse_text_mem_iff` (all
`[propext, Classical.choice, Quot.sound]`), and `neturl_url_join_path_fields`
(no axioms).

## Relation to existing ledgers (overlap avoidance)

The following existing ledgers were inspected before choosing slices:

- `ProofLedgerPlatformNetSync.md` covers `netconn_matches_family`,
  `netconn_seconds_ceil`, `netconn_resolve_parsed`, address projections,
  keep-alive configuration predicates, read/write outcome tables, and netip
  uncovered helpers (`parse_port_text`, `parse_bits_text`, prefix masking,
  `AddrPort` compare, `v4-in-v6`, zone split, etc.).
- `ProofLedgerNet2.md` / `ProofLedgerNet2b.md` cover `neturl` escape modes and
  character predicates (`escapeAux` = `neturl_escape_with_mode`), `colons`
  port parsing, `parseHostPort`, scheme parsing, dot-segment removal,
  resolution, plus `gurlx`/`mime`; `ProofLedgerHTTPPlatformMore.md` covers
  `neturl_format_host_port`, request URI, escaped path, URL argument
  conversion and record setters.
- `ProofLedgerNetPath.md` covers `pathx` trailing-separator helpers and an
  abstract `addExtension`, `netip` dotted-quad parsing/formatting, IPv6 group
  expansion, prefix mask/containment/overlap, next/prev, and `neturl` percent
  encode/decode and escape validation.
- `ProofLedgerPlatformFS.md` covers `time_ext` locations, months, ISO weeks,
  rounding/truncation, Unix nanos normalization, parse-error text, padding,
  timezone abbreviation, match-at, offset text, `read_u32_be`/`read_i32_be`,
  fractional layout runs, transition offsets, TZif parsing and layout
  lex/parse helpers; also `user` current-account/env, line parse examples,
  member lookup, and `path`/`pathx` adjacent helpers.
- `ProofLedgerPlatformSmallMore.md` covers `user` colon split, passwd/group
  parts, member gid specification, find-by-name over lists, and group-id merge.
- `ProofLedgerTimeNetTextMore.md` covers `timeepoch.x`, `fmt2x`, `jsonrpc`,
  `thread`, not `time_ext.x`.

This file therefore deliberately adds the remaining pure slices: pathx
basename/parent/extension decomposition, neturl canonical escaping,
validators/redaction/path-setting, netip binary marshalling, netconn send-all
and raw-callback loops, time_ext floor division / i64 reader / binary time
encoding and validation, and user text-parse/finder specification laws.

## Source under proof

All paths are relative to the repository root.

### `stdlib/platform/fs/pathx.x` (136 lines)
- `pathx_is_sep` (lines 11-14)
- `pathx_last_sep_index` (lines 16-24), modelled as `splitLastSep?` / `splitLastSep`
- trailing-separator trimming loop shared by `pathx_file_name` / `pathx_parent_part`
  (lines 26-48), modelled as `trimTrailing` over `dropSepsKeepOne`
- `pathx_file_name` (lines 26-36)
- `pathx_parent_part` (lines 38-48)
- `pathx_with_file_name` (lines 50-53)
- `pathx_without_extension` (lines 59-75), modelled with `splitLastDot?`
- `pathx_with_extension` (lines 77-82)

### `stdlib/platform/net/neturl.x` (1237 lines)
- host/path/fragment/userinfo character predicates (lines 93-130)
- `neturl_valid_userinfo` (lines 132-147)
- `neturl_mode_allows` (lines 229-237)
- `neturl_escape_canonical` (lines 239-253)
- `neturl_valid_encoded` (lines 284-300)
- `neturl_redacted` password-masking branch (lines 528-540)
- `neturl_set_path` (lines 818-833)
- `neturl_url_join_path` (lines 1232-1237)
- `NeturlUrl` record fields (lines 21-35), restricted to modelled fields

### `stdlib/platform/net/netip.x` (1169 lines)
- `NetipAddrRaw` / `NetipPrefix` records (lines 15-26)
- `netip_addr_append_binary`, `netip_addr_marshal_binary`,
  `netip_addr_unmarshal_binary` (lines 662-690)
- `netip_is_v4_in6_raw` / raw predicates are context only; binary address
  round-trip is modelled through `IpRaw`
- `netip_prefix_from` (lines 790-797), `netip_prefix_bits` (lines 817-820)
- `netip_prefix_append_binary`, `netip_prefix_marshal_binary`,
  `netip_prefix_unmarshal_binary` (lines 980-1019)
- `netip_addr_port_append_binary`, `netip_addr_port_marshal_binary`,
  `netip_addr_port_unmarshal_binary` (lines 1126-1154)

### `stdlib/platform/net/netconn.x` (962 lines)
- `netconn_closed_error` exact kind/message (lines 22-24)
- `netconn_raw_conn_read` / `netconn_raw_conn_write` loop structure
  (lines 85-110)
- `netconn_socket_send_all` loop (lines 173-191), calling
  `netconn_socket_send` (lines 165-171)

### `stdlib/platform/time/time_ext.x` (1671 lines)
- `time_ext_floor_div` (lines 240-247)
- `time_ext_byte_at` (lines 555-557), `time_ext_read_u32_be` (lines 559-561),
  `time_ext_read_i64_be` (lines 571-579)
- `time_ext_datetime_append_binary` version/offset logic and payload layout
  (lines 871-914), `time_ext_datetime_marshal_binary` (lines 916-918),
  `time_ext_datetime_unmarshal_binary` validation/body (lines 920-956)

### `stdlib/platform/os/user.x` (404 lines)
- `User` / `Group` records (lines 16-27)
- `user_split_colon` (lines 193-205)
- `user_parse_passwd_line` / `user_parse_group_line` (lines 207-238)
- `user_parse_passwd_text` / `user_parse_group_text` (lines 240-280)
- `user_find_user_in_text` first-match loop (lines 282-292)
- `user_group_line_gid_if_member` (lines 330-359)
- `user_group_ids_from_text` (lines 361-380)

## Model conventions and assumptions

- **Shared types.** `Str := List Nat` and `Bytes := List Nat` of character/byte
  codes, matching sibling ledgers. `Res α := ok α | err kind msg` models
  `Result<T, Error>` with numeric kind codes (`ekInvalidInput = 3`,
  `ekInvalidData = 4`, `ekOutOfRange = 5`, `ekIOFailure = 9`,
  `ekInvalidState = 10`, `ekOther = 11`). `litM` converts ASCII string literals
  to code lists for exact error messages.
- **pathx.** `dropSepsKeepOne` removes leading separators from the reversed
  path while keeping at least one character, exactly mirroring the two
  `end > 1` loops; `trimTrailing` is its reverse. `splitLastSep?` searches from
  the right for the last `/` or `\` and returns a prefix that includes the
  separator plus a separator-free suffix; `splitLastSep` falls back to
  `("", s)`. `withoutExtension` uses `splitLastDot?`, which splits at the last
  `.` and rejects a dot at basename index 0 (empty prefix), mirroring the
  source `i > 0` loop. `withExtension` inserts `.` only for nonempty
  extensions not already starting with `.`. Aliases (`set_file_name`,
  `set_extension`, `with_added_extension`, `add_extension`, trailing-separator
  setters, `reserve`) are not re-proved here (some are in `ProofLedgerNetPath.md`).
- **neturl.** `UrlMode` abstracts the source string mode names (`path`,
  `fragment`, `userinfo`, `host`/`zone`, default path). Character predicates
  mirror lines 93-130. `validUserinfoAux` and `validEncodedAux` are structural
  scans of the source loops; `validEncodedByte_true_iff` states the exact
  per-character acceptance condition. `escapeCanonicalAux` treats character
  codes as byte values and uses `%XX` for non-kept bytes; the source's
  UTF-8 expansion of non-ASCII characters in `neturl_percent_encode_char` is
  abstracted, so only byte-range/percent and allowed-character laws are
  claimed. `escapeCanonicalAux` always escapes `%` (unlike the existing
  `neturl_escape_with_mode` model in `StdlibNet2b`). `redactedUrlM` models the
  password-masking decision (`"xxxxx"`); URL string rendering is not modelled.
  `setPathM` and `joinPathM` take unescape/escape/join callbacks as abstract
  parameters and prove the observable field updates and error propagation.
- **netip.** `IpRaw` mirrors `NetipAddrRaw` (`valid`, `is6`, `octets`,
  `zone`); byte lists are assumed to hold byte values when interpreted as wire
  data. `addrAppendBinary` appends octets for valid IPv4, octets+zone for valid
  IPv6, and nothing for invalid addresses. `addrUnmarshalBinary` follows the
  source size table: `0 -> invalid`, `4 -> IPv4`, `16 -> IPv6 (no zone)`,
  `>16 -> IPv6 with zone bytes from offset 16`, other sizes error. Prefix
  unmarshalling reads the trailing bits byte and re-runs `prefixFromM`, which
  strips the zone on success and returns `bits = -1, valid = false` on failure.
  `AddrPortM` uses a natural port and stores low/high bytes; byte masking is
  implicit in the byte-list convention (the pair theorem is stated for arbitrary
  `low`/`high` in the model). The text/IPv6-body parser and prefix masking
  implementation are outside this slice (see existing `StdlibNetPath` ledger).
- **netconn.** `sendAllAux` is fuel-indexed to model the unbounded `while
  written < total` loop; fuel exhaustion with work remaining yields a distinct
  model-only `io_failure` marker and is not a source claim. The send callback
  returns `Res Int`; non-positive counts yield the exact source message
  `"net: write made no progress"`. The progress theorem requires a callback
  returning positive natural counts and enough fuel (`data.length ≤ written +
  fuel`). `rawLoopAux` models the read/write hook loop with a fixed closed flag
  and a pure `hook fd iter` callback; `iter` is an iteration index so stateful
  hook sequences (false then true) can be expressed. The mutable shared
  `closed` array, real descriptor state and blocking are abstract.
- **time_ext.** `floorDivX` mirrors `time_ext_floor_div` using truncating
  `Int.tdiv`/`Int.tmod`; the source's `r < 0` test is simplified to `a < 0`,
  valid for nonzero truncating remainders (proved equal to `a.fdiv b` for
  `0 < b`). `readI64BE` combines two big-endian `readU32BE` halves with sign
  extension of the high 32-bit word. `appendBinaryTime` operates on
  `(seconds, nanos, offset)` after `time_ext_split_unix_nanos`, not on civil
  `DateTime`; it encodes the version byte, 8-byte seconds, 4-byte nanos,
  signed 16-bit offset minutes and optional version-2 signed offset seconds.
  The offset encoder reproduces the source's special cases: offset `0` uses the
  `0xFFFF` sentinel and version 1; non-multiples of 60 use version 2; an offset
  minute of `-1` (for example offset `-60`) is rejected with `out_of_range`.
  `decodeTimeBinary` reproduces the no-data / unsupported-version /
  invalid-length messages and the `-60 -> 0` offset alias; `decodeBody` extracts
  seconds, nanos and offset. Full civil-date conversion validation and
  arbitrary-value binary roundtrip are not claimed.
- **user.** `splitLinesAuxM` models the source `index <= text.length` line loop:
  lines end at LF or end of text, trailing CR is stripped, and a final LF
  yields a final empty line. `parsePasswdTextM` / `parseGroupTextM` /
  `groupIdsFromTextM` are `filterMap` over that line list; the source mutable
  loops are modelled in this equivalent fold form (the equivalence of the
  imperative append loop itself is not separately proved). `groupLineGidM`
  mirrors the line framing (empty/comment/short fields/empty gid/empty
  username), trims ASCII spaces around comma members and compares to the
  username. `findUserByNameM` is the first-match scan over parsed users.
  Account file reading, Windows skip, environment and real uid/gid values are
  outside this model.

## Theorem list (50)

### PathxMore — `stdlib/platform/fs/pathx.x` (17)
**Separator / last-separator split (7):** `pathx_is_sep_iff`,
`dropSepsKeepOne_eq_self`, `splitLastSep?_none_iff`,
`splitLastSep?_some_spec`, `splitLastSep_concat`,
`splitLastSep_suffix_no_sep`, `splitLastSep_prefix_empty_or_ends_sep`.

**Trailing trim / filename / parent (6):** `trimTrailing_of_no_sep`,
`parent_file_decompose`, `fileName_no_sep`,
`parentPart_empty_or_ends_sep`, `fileName_no_sep_input`,
`parentPart_no_sep_input`.

**With-file-name / extensions (4):** `withFileName_no_sep_input`,
`withoutExtension_strip`, `withExtension_dot`, `withExtension_plain`.

### NetUrlMore — `stdlib/platform/net/neturl.x` (11)
**Validators and escaping (7):** `modeAllows_percent_false`,
`neturl_validUserinfo_iff`, `validEncodedByte_true_iff`,
`neturl_validEncoded_iff`, `pctEncodeByte_percent`,
`neturl_escapeCanonical_percent`, `neturl_escapeCanonical_keeps`.

**Redaction (1):** `neturl_redacted_password_replaced`.

**Path setting / join (3):** `neturl_set_path_success_fields`,
`neturl_set_path_error_propagates`, `neturl_url_join_path_fields`.

### NetIpMore — `stdlib/platform/net/netip.x` (9)
**Address binary (4):** `netip_addrAppendBinary_length`,
`netip_addrUnmarshalBinary_rejects_bad_size`,
`netip_addrUnmarshalBinary_roundtrip_v4`,
`netip_addrUnmarshalBinary_roundtrip_v6`.

**Prefix binary (2):** `netip_prefixAppendBinary_length`,
`netip_prefixUnmarshalBinary_rejects_empty`.

**AddrPort binary (3):** `netip_addrPortAppendBinary_length`,
`netip_addrPortUnmarshalBinary_rejects_short`,
`netip_addrPortUnmarshalBinary_roundtrip_pair`.

### NetConnMore — `stdlib/platform/net/netconn.x` (5)
**Send-all loop (3):** `netconn_send_all_empty`,
`netconn_send_all_errors`, `netconn_send_all_positive_progress`.

**Raw callback loop (2):** `netconn_raw_loop_closed`,
`netconn_raw_loop_contract`.

### TimeExtMore — `stdlib/platform/time/time_ext.x` (5)
**Floor division (1):** `time_ext_floor_div_eq_fdiv`.

**Big-endian i64 reader (1):** `time_ext_read_i64_be_bounds`.

**Binary marshal/unmarshal (3):** `time_ext_append_binary_offset_rules`,
`time_ext_unmarshal_binary_rejects`,
`time_ext_unmarshal_binary_offset_alias`.

### UserMore — `stdlib/platform/os/user.x` (3)
**Text parsing / group ids / lookup (3):** `user_parse_text_mem_iff`,
`user_parse_text_length_le`, `user_find_user_in_text_none_iff`.

## Key laws

- **Path decomposition:** `parent_file_decompose` proves
  `parentPart p ++ fileName p = trimTrailing p`; the filename contains no
  separator (`fileName_no_sep`), and the parent is either empty or ends with a
  separator (`parentPart_empty_or_ends_sep`). `splitLastSep?_some_spec` fixes
  the exact concatenation, trailing-separator prefix and separator-free suffix
  for the splitter. Separator-free inputs are fixed points of trimming and
  filename (`trimTrailing_of_no_sep`, `fileName_no_sep_input`), and their parent
  is empty. `withoutExtension_strip` removes exactly the last dot suffix when
  its prefix is nonempty; `withExtension_dot` / `withExtension_plain` cover the
  two extension styles.
- **Validation and canonical escaping:** `neturl_validUserinfo_iff` and
  `neturl_validEncoded_iff` give exact per-character acceptance conditions
  (`33 ≤ c < 127` plus sub-delim/mode rules for encoded input). Every mode
  rejects `%` as a directly allowed character
  (`modeAllows_percent_false`); consequently canonical escaping always emits
  `%25` for a percent byte (`neturl_escapeCanonical_percent`), while visible
  allowed characters are preserved (`neturl_escapeCanonical_keeps`). Redaction
  replaces the password with `"xxxxx"` while preserving the username
  (`neturl_redacted_password_replaced`). `setPath` updates `path` to the decoded
  text, stores `raw_path` only when it differs from the canonical escape, and
  propagates unescape errors (`neturl_set_path_success_fields`,
  `neturl_set_path_error_propagates`). `joinPath` clears `raw_path` and updates
  `path` while preserving all other modelled fields
  (`neturl_url_join_path_fields`).
- **NetIP binary framing:** marshalling length laws distinguish invalid (no
  append), IPv4 (4 octets), IPv6 (16 octets + zone) and prefix (payload + 1
  bits byte) and AddrPort (+2 port bytes). `addrUnmarshalBinary` rejects sizes
  1–3 and 5–15, and round-trips IPv4 4-octet addresses and IPv6 16-octet
  addresses with arbitrary zone bytes. Prefix unmarshalling rejects empty input;
  AddrPort unmarshalling rejects fewer than two bytes and reconstructs
  `{ip, port := low + high*256}` from a decoded address prefix followed by the
  two port bytes.
- **Netconn loop contracts:** empty send-all is `ok 0`; a non-positive count
  yields the exact `io_failure` `"net: write made no progress"` and a send error
  propagates unchanged (`netconn_send_all_errors`). If every nonempty chunk
  yields a positive count and fuel covers the remaining bytes, the loop
  terminates with `ok w` where `written ≤ w` and `data.length ≤ w`
  (`netconn_send_all_positive_progress`). Raw read/write loops return the exact
  closed error when closed (`netconn_raw_loop_closed`), accept `ok true`
  immediately, iterate through `ok false` until `ok true`, and propagate hook
  errors (`netconn_raw_loop_contract`).
- **Time_ext:** floor division equals `Int.fdiv` for positive divisors
  (`time_ext_floor_div_eq_fdiv`). Reading eight bytes with the modeled big-endian
  reader stays inside signed-64 range
  (`time_ext_read_i64_be_bounds`). Binary offset rules pin the 15-byte version-1
  layout with the `255,255` sentinel for offset 0, 15-byte version-1 `[0,1]`
  minutes for offset 60, 16-byte version-2 layout with trailing second byte 1
  for offset 61, and the exact `out_of_range` message for offset `-60`
  (`time_ext_append_binary_offset_rules`). Unmarshalling reports the exact
  no-data, unsupported-version and invalid-length messages
  (`time_ext_unmarshal_binary_rejects`); a version-1 payload with the `0xFFFF`
  offset sentinel decodes to offset `0` via the `-60 -> 0` alias
  (`time_ext_unmarshal_binary_offset_alias`).
- **User text laws:** membership in parsed users/groups/group ids is exactly
  existence of a source line whose parser returns that item
  (`user_parse_text_mem_iff`); parsed output lengths are bounded by the number
  of split lines (`user_parse_text_length_le`); and `findUserByNameM` returns
  `none` exactly when no split line parses to a user with the requested
  username (`user_find_user_in_text_none_iff`).

## Gaps / simplifications (honest)

- **pathx:** `pathx_set_file_name`, `pathx_set_extension`,
  `pathx_with_added_extension`, full `pathx_add_extension` (existing
  `ProofLedgerNetPath.md` models its extension-append part), `pathx_set_trailing_sep`,
  `pathx_with_trailing_sep` and `pathx_reserve` are aliases/wrappers or already
  covered and are not re-proved here. The separator scan is a structural split
  rather than an index loop; overlapping `\` and `/` behaviour is captured by
  `pathx_is_sep_iff` and the split laws. Backslash in theorem statements is code
  92 via `isSepX`, not Windows drive/UNC semantics.
- **neturl:** URL parsing/serialization/redaction string rendering, query and
  path segment resolution, host/userinfo authority parsing, and percent decode
  are not modelled in this file (they are in `StdlibNet2b`/`StdlibNetPath`).
  `percentEncodeChar`'s UTF-8 byte expansion for non-ASCII scalars and the
  `127`/control gating inside `neturl_escape_with_mode` are not re-proved;
  `escapeCanonicalAux` is a byte-level model. `validUserinfoAux` and
  `validEncodedAux` are direct recursive scans; their source loops use mutable
  indices. field-level redaction across `url_string` and URL clone fields
  beyond the model record are abstract.
- **netip:** Text parsing (`netip_parse_v6_body`, full `parse_text`), zone
  stripping/formatting integration, IPv4-in-IPv6 formatting, prefix
  containment/masking and `AddrPort` comparison are not proved here (parts are
  covered in `ProofLedgerNetPath.md` and `ProofLedgerNetSync.md`). Binary
  roundtrip is stated for well-formed octet lengths (4/16) and normalized zones;
  arbitrary malformed byte lists, `Result` error payloads of unmarshal on bad
  sizes other than `none`, and pointer/runtime behavior are not modelled.
  `prefixUnmarshalBinary` masks the trailing byte with `% 256`, while the
  AddrPort model assumes bytes are already in byte range.
- **netconn:** All socket calls, `_runtime_socket_*`, `netsock.*` options,
  blocking, deadlines, half-close and keep-alive application are runtime
  boundaries. `netconn_resolve_host`, `parse_host_port`, `matches_family`,
  `seconds_ceil` and outcome records are covered in `ProofLedgerPlatformNetSync.md`.
  The send-all model is fuel-indexed and treats callback counts as integer;
  the raw-loop model uses a pure callback with an iteration index and a fixed
  closed flag, so concurrent mutation of the shared `closed` array is not
  modelled. No theorem claims the source's loop termination without the
  positive-count hypothesis.
- **time_ext:** The model starts after `datetime_to_unix_nanoseconds` and
  `split_unix_nanos`; civil date validation, timezone location/transition
  application, `datetime_in`, layout parsing/formatting and local-time hooks
  are not re-proved here (see `ProofLedgerPlatformFS.md`). The offset rules and
  decode error laws cover version/length/metadata and the `-60` alias; a general
  byte-level roundtrip theorem for arbitrary seconds/nanos and all valid
  offsets is not proved. `decodeBody` arithmetic for offset bytes is modelled
  with `Int` modulo/truncation but not linked to concrete wire roundtrip beyond
  the alias example. The source's error return from
  `datetime_to_unix_nanoseconds` is abstracted because the model takes seconds
  and nanos directly; `time_ext_read_i64_be_bounds` assumes the eight input
  bytes are `≤ 255` (bytes) and uses default-0 `getD` outside that bound.
- **user:** File reads (`user_read_passwd_text`, `user_read_group_text`),
  Windows empty-text behavior, environment/username and uid/gid runtime
  values, real `osx.groups()` integration and the mutable merge loop in
  `user_group_ids` are not modelled here; `ProofLedgerPlatformFS.md` and
  `ProofLedgerPlatformSmallMore.md` cover current-account/environment and group
  merge specifications respectively. The text parser model uses `splitLinesM`
  and `filterMap` as an equivalent declarative form; the imperative loop
  equivalence is argued structurally but not extracted/proved step-by-step.
  `groupLineGidM` models the membership result but does not separately prove
  the exact trimmed-member scan equivalence beyond its definition; malformed
  lines beyond the source field count are handled by the model's pattern match.
