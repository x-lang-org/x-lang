# Proof Ledger: StdlibNetHTTPMoreE

**File:** `formal/XDesign/StdlibNetHTTPMoreE.lean`
**Namespace:** `XDesign.Stdlib.NetHTTPMoreE`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNetHTTPMoreE.lean
```
**Check result:** exit 0, no errors, no warnings (zero diagnostics). The file is
standalone (`import Init` only); `formal/XDesign.lean`, README and all existing
files/docs were not modified.
**Checks:** 49 `theorem` declarations (49 `grep -c theorem` lines as well);
no `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos` or `if_neg` uses in code. File is UTF-8 without BOM, LF line endings,
trailing newline, 1702 lines. All 49 theorem names are distinct from every
existing `formal/XDesign/*.lean` theorem name. Proofs use structural induction,
`by_cases` with `ite_eq_left` / `ite_eq_right` and `omega`; concrete example
equalities use kernel `decide` / `rfl` (not `native_decide`).

**Axiom check:** a temporary copy appended `#print axioms` for all **49**
fully qualified theorem names and was checked with Lean 4.37.1 (exit 0; the
temporary copy lives outside the repository under
`C:/Users/ixion/workspace/tmp/nethttpE/` and is not part of the deliverable).
Results: no `sorryAx`, no user axioms. Axiom-set distribution across all 49
theorems:

| Axiom set | Count |
| --- | ---: |
| `[propext, Classical.choice, Quot.sound]` | 31 |
| `[propext]` | 10 |
| `[propext, Quot.sound]` | 5 |
| `[propext, Classical.choice]` | 1 |
| `[]` (no axioms) | 2 |

Representative `#print axioms` checks (5; all subsets of
`[propext, Classical.choice, Quot.sound]`):
- `XDesign.Stdlib.NetHTTPMoreE.nethttp_sseFormatEvent_endsBlank` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreE.moreE_findHeaderEnd_sound` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreE.nethttp_sortEntries_perm` — `[propext]`
- `XDesign.Stdlib.NetHTTPMoreE.nethttp_normalizeOrigin_ok_iff` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreE.nethttp_protocolsSetters_laws` — `[]`

## Relation to existing ledgers (overlap avoidance)

The existing ledgers already cover substantial parts of `nethttp.x` and its
sibling HTTP modules. This file deliberately targets pure helper families that
were not given contracts there; no exact theorem name overlaps any existing
`formal/XDesign/*.lean` theorem, and no earlier contract is repeated.

- `ProofLedgerNetHTTPMoreC.md` / `StdlibNetHTTPMoreC.lean` cover method/version/
  status helpers, ServeMux patterns/matching/specificity/host matching, cookie
  quoting/unquoting and `Set-Cookie` serialization, header token lookup, query
  append/path values, request target path, HTML escaping, hex/chunk header,
  redirect method and NO_PROXY matching. **Here** we model disjoint families:
  SSE event formatting, byte header/CRLF scanning, bodyless-response predicate,
  directory-entry sorting, CORS protection logic, request target/basic-auth
  helpers, filesystem name cleaning and protocol configuration/rendering.
- `ProofLedgerNetHTTPMoreD.md` / `StdlibNetHTTPMoreD.lean` cover cookie
  parsing/validation/tolerant parsing, Set-Cookie attribute folding, cookie-jar
  conversion, multipart boundary extraction, MIME-by-extension, content
  sniffing, inline range/conditional handling in `nethttp_serve_content`,
  host-port/listen-address splitting, HTTP/2 session key, CORS bypass glob
  matching `nethttp_path_pattern_match`, HTTP date helpers and HTTP/2/protocol
  configuration predicates. **Here** `nethttp_cors_path_bypassed` takes the
  match predicate as a callback standing for that already-modeled
  `nethttp_path_pattern_match`, and `nethttp_protocols_*` model the
  `NethttpProtocols` flags/rendering distinct from the transport-side
  `nethttp_protocols_allow_http2` / `_allow_h2c` / ALPN predicates in MoreD.
  `nethttp_status_allows_body` is referenced only as boundary semantics via a
  local mirror in the bodyless-response relation; no new contract is claimed
  for it.
- `ProofLedgerNetHTTPMoreB.md` covers `textproto`, `rpc`, `mail`, `multipart`,
  `smtp`, `websocket`, `fcgi`, `netunix`, `netext`, `network`, `netsock`,
  `netraw`. None of those functions are modeled here.
- `ProofLedgerHTTP2.md` / `StdlibHTTP2.lean` cover HPACK/HTTP2 framing, flow
  control, muxing, chunked scanning `scanChunks`, and parser-side
  `statusBodyless` / `statusIsInterim`. None of those HTTP/2 or chunk-scanner
  functions is re-modeled here; our byte scan is net/http's
  `nethttp_find_header_end` / `nethttp_find_crlf_from` / bodyless predicate.
- `ProofLedgerHTTPMoreC.md` / `StdlibHTTPMoreC.lean` cover `http.x` token/header
  value helpers, header-list algebra, port/chunk/content-length parsers, body
  framing, plus `httputil`, `textproto`, `rpc`, `mail`, `multipart`,
  `websocket`. Our basic-auth/request-target helpers are net/http-local
  functions, not `http.x` serializers; no `http.x` contract is claimed here.
- `ProofLedgerHTTPSmallMore.md` covers `httptest`, `httppprof`, `cgi`,
  `httptrace`, `nethttptest`, percent-encoding/query-value helpers and
  `http_reason_phrase`; none of its source functions or theorem names are used.
- `ProofLedgerHTTPPlatformMore.md` covers `http.x` canonical header keys,
  `http.x` `QueryValues`, `join_path`, URL Host-header formatting, `neturl`
  helpers and `httputil` host/hop-header/chunked-writer state. Our CORS model
  treats `neturl.parse` as an abstract parser and does not claim URL parsing
  correctness; `nethttp_request_target` treats URL string/request-URI values
  as supplied fields.
- `ProofLedgerNet2.md` / `ProofLedgerNet2b.md` cover `html`, `qprint`,
  `multipart`, `cookiejar`, `mail`, `mime`, `textproto`, `websocket` and
  `neturl` parsers/escapers. **Here** `corsOriginTrusted` is net/http's
  trusted-origin lookup layer over the abstract parser/normalizer, and
  `nethttp_sort_entries` is a net/http-local insertion-sort contract over an
  abstract total order.
- `ProofLedgerExtMop.md` and `ProofLedgerTimeNetTextMore.md` cover earlier
  sweeps and `jsonrpc`/`rpc`/time/text helpers elsewhere; they contain no
  contract for SSE event formatting, header-end scanning, directory-entry
  sorting, CORS protection branching or the Basic-auth/protocol rendering
  helpers modeled here, and no theorem name is shared.

## Source under proof

All paths are relative to the repository root. `stdlib/ext/http/nethttp.x`
declares 489 top-level `function` declarations (verified by
`grep -c '^function ' stdlib/ext/http/nethttp.x`); this file gives new
contracts for 23 of them (plus `nethttp_status_allows_body` only as boundary
semantics already covered by `StdlibNetHTTPMoreC`), leaving 466 top-level
functions of `nethttp.x` without a contract in this file. Prior ledgers cover
some of those 466 separately.

| Source file (lines) | Functions / logic modeled here |
| --- | --- |
| `stdlib/ext/http/nethttp.x` | `nethttp_sse_format_event` (4588-4627): header lines, payload line splitting with per-line trailing CR stripping, empty-payload branch and final blank line; `nethttp_find_header_end` (5317-5327) and `findHeaderEndInt` -1 wrapper; `nethttp_find_crlf_from` (5455-5469, nonnegative position); `nethttp_response_is_bodyless` (5448-5453); `nethttp_sort_entries` (3518-3530) insertion sort over `DirEntry.name`; `nethttp_normalize_origin` (2855-2879); `nethttp_cors_path_bypassed` (2929-2938); `nethttp_cors_origin_trusted` (2940-2953); `nethttp_cors_check` (2955-2998); `nethttp_request_basic_auth` (1936-1962); `nethttp_request_set_basic_auth` (1964-1974); `nethttp_request_target` (2030-2043); `nethttp_proxy_authorization` (5243-5253); `nethttp_clean_fs_name` (3501-3516); `nethttp_new_protocols` (3078-3080); `nethttp_protocols_http1` (3082-3084); `nethttp_protocols_http2` (3086-3088); `nethttp_protocols_unencrypted_http2` (3090-3092); `nethttp_protocols_set_http1` (3094-3096); `nethttp_protocols_set_http2` (3098-3100); `nethttp_protocols_set_unencrypted_http2` (3102-3104); `nethttp_protocols_string` (3106-3118); `nethttp_transport_has_tls_dialer` (11748-11758). |
| `stdlib/ext/http/nethttp.x` (boundary semantics only) | `nethttp_status_allows_body` (1087-1091) is mirrored locally as `statusAllowsBody` solely for the relation law `nethttp_responseIsBodyless_eq_head_or_not_allows`; its own contract stays with `StdlibNetHTTPMoreC`. `nethttp_path_pattern_match` is passed as the callback `matchPat` to `corsPathBypassed`; its glob contract stays with `StdlibNetHTTPMoreD`. |
| `stdlib/ext/http/http.x`, `httputil.x`, `textproto.x`, `rpc.x`, `mail.x`, `multipart.x`, `websocket.x`, `cgi.x`, `httptrace.x`, `httptest.x`, `nethttptest.x`, `httppprof.x` | Scanned against existing ledgers; this file adds no contracts for these modules (their pure families are covered in `StdlibNetHTTPMoreB/C/D`, `StdlibHTTPMoreC`, `StdlibHTTPSmallMore`, `StdlibHTTPPlatformMore`, `StdlibNet2`, `StdlibNet2b`, `StdlibExtMop`, `StdlibTimeNetTextMore`). Residual unmodeled examples are recorded under Honest gaps. |
| `stdlib/platform/net/neturl.x` and `stdlib/core/lang/path.x` (boundary semantics only) | `neturl.parse` / `url_string` / `request_uri` and `path.clean_style` are abstract parameters/records; no neturl/path theorem is claimed. |

## Model conventions and assumptions

- `Str := List Nat` of character/byte codes; `Bytes := List Nat`; `lit`
  converts fixed string literals via `String.toList`. `Except Str α` models
  `Result<T, Error>` with diagnostic text; `Option` is used where
  presence/absence is all that matters. `lowerChar`/`upperChar` and
  `lowerStr`/`upperStr` are ASCII-only case transforms; `natStr` is a decimal
  renderer for nonnegative ports/retries.
- **SSE:** `sseLinesAux` mirrors the source's left-to-right scan with an
  accumulator for the current line reversed; a newline emits the current line
  (with at most one trailing CR stripped by `stripTrailingCR`), and the final
  unterminated line is emitted if nonempty. `sseDataLines` preserves the
  source's special empty-payload branch (`[]` becomes one empty data line).
  `formatSseEvent` concatenates `event:`, `id:`, `retry:` and `data:` lines in
  source order and terminates with the source's extra blank newline; the
  string builder is modeled extensionally as list concatenation.
- **Header/CRLF scanning:** the source's index loop is modeled as structural
  recursion at the front of the remaining suffix (`findHeaderEnd`,
  `findCrlfAt`), returning relative offsets; `findHeaderEndInt` maps `none` to
  `-1` matching the source `integer`. `findCrlfFrom data pos` drops a
  nonnegative `Nat` prefix; negative source positions cannot occur in its
  callers (guarded by prior bounds) and are not modeled. `isHeaderSepAt`
  matches the exact 4-byte CRLFCRLF sequence and `isCrlfAt` the 2-byte CRLF.
- **Bodyless responses:** `responseIsBodyless method code` uses ASCII uppercase
  method comparison to `"HEAD"` and the `Nat` status ranges `100..199`, `204`,
  `304`. `statusAllowsBody` is a local mirror of the source predicate; status
  values are `Nat` (source `integer` negatives are impossible on this path).
- **Directory-entry sort:** `DirEntry` carries only `name` and `isDir`;
  sorting compares names under an abstract `TotalOrder Str` supplied as a
  parameter/argument (`le_refl`, `le_trans`, `le_total`, and `lt_iff` are
  structure fields, not axioms). `insertBy`/`sortGo`/`sortBy` model the
  source's insertion step and left-to-right scan (inserting each entry into a
  sorted prefix), preserving relative order for equal names under the modeled
  comparator. `SortedBy` is the all-pairs `ord.le` predicate on lists.
- **CORS protection:** `OriginParts` records the parsed scheme/host/port/path/
  query/fragment; `parse` is an abstract parameter standing for `neturl.parse`.
  `normalizeOriginParts` mirrors the four validation branches and renders
  `scheme://lower(host)(:port iff port > 0)`; scheme comparison is exact
  `"http"`/`"https"` as in the source. `corsPathBypassed` folds `matchPat` over
  the bypass patterns (`matchPat` represents `nethttp_path_pattern_match`).
  `corsOriginTrusted` returns `false` immediately on normalization error and
  otherwise tests normalized text membership in the trusted list.
  `corsCheckWith` mirrors the method-safe, path-bypass, nonempty lowercased
  `Sec-Fetch-Site` branch (`same-origin`/`none`, trusted origin, denial), the
  no-fetch-site origin branch (trusted, same-host fallback, denial), and the
  no-origin allow branch; the permission error is represented by the sentinel
  text `"http: cross-origin request forbidden"` (error kind is abstracted).
  Same-host comparison lowercases the parsed origin host and compares with
  the supplied request hostname without a port, matching the source's
  `nethttp_request_host_only` + last-colon stripping boundary.
- **Request target and Basic authorization:** `UrlTarget` supplies
  `url_string` / `request_uri` values; absolute-form strips from the first
  `#` (`findChar 35` + `take`), origin-form returns request-URI or `"/"` on
  empty. `basicAuthWith` takes an abstract `decode : Str → Except Str Str`
  standing for base64 decoding plus `bytes.to_string`; it checks the `"Basic "`
  prefix, drops 6 bytes, splits decoded text at the first `:` using `take` /
  `drop (i + 1)`, and fails closed on any decode or missing-colon path.
  `setBasicAuthWith` and `proxyAuthorizationWith` take an abstract `encode`
  standing for base64 encoding of UTF-8 bytes; credentials are
  `username + ":" + password` (empty password when absent), matching source.
- **Filesystem names:** `hasNul` scans for byte `0`; `cleanFsNameWith` takes
  `cleanStyle : Str → Str` standing for `path.clean_style("/" + name, false)`
  and strips all leading `/` bytes repeatedly, falling back to `"."` when
  empty. `invalidFileName` is the source error text; `ErrorKind` is abstracted.
- **Protocols and TLS dialer:** `Protocols` is a three-flag `Bool` record;
  `newProtocols`, accessors and setters are pure record copies. `protocolsString`
  builds the comma-separated rendering in source order (`HTTP/1.1`,
  `HTTP/2`, `unencrypted HTTP/2`). `TransportDialer` abstracts the two dialer
  callbacks to `Option Nat` presence; `transportHasTlsDialer` is the OR of
  their presence checks.
- **Proof conventions:** no `List.set`, `split_ifs`, `if_pos`, `if_neg`,
  `native_decide`, custom `axiom`, `sorry` or `admit`; branches are split with
  `by_cases` and rewritten with `ite_eq_left` / `ite_eq_right`; arithmetic is
  discharged with `omega`; example theorems use kernel `decide` / `rfl`.

## Theorem list (49)

**Shared string/list helpers (4):** `moreE_strPrefix_iff`,
`moreE_findChar_some_bounds`, `moreE_findChar_some_recompose`,
`moreE_reverse_eq_nil`.

**SSE formatting (7):** `moreE_sseLines_single`, `moreE_sseDataLines_ne_nil`,
`moreE_renderSseLines_ends_nl`, `nethttp_sseFormatEvent_empty`,
`nethttp_sseFormatEvent_headerPrefixes`, `nethttp_sseFormatEvent_endsBlank`,
`nethttp_sseFormatEvent_examples`.

**Header/CRLF byte scanning and bodyless responses (12):**
`moreE_findHeaderEnd_some_bounds`, `moreE_findHeaderEnd_some_match`,
`moreE_findHeaderEnd_some_min`, `moreE_findHeaderEnd_none_iff`,
`moreE_findHeaderEnd_sound`, `nethttp_findHeaderEnd_examples`,
`moreE_findCrlfAt_some_laws`, `moreE_findCrlfAt_none_iff`,
`nethttp_findCrlfFrom_laws`, `nethttp_responseIsBodyless_iff`,
`nethttp_responseIsBodyless_eq_head_or_not_allows`,
`nethttp_responseIsBodyless_examples`.

**Directory-entry insertion sort (11):** `moreE_not_lt_le`,
`moreE_insertBy_perm`, `moreE_insertBy_sorted`,
`moreE_insertBy_append_of_no_lt`, `moreE_sortGo_perm`, `moreE_sortGo_sorted`,
`moreE_sortedBy_append`, `moreE_sortBy_of_sorted`,
`nethttp_sortEntries_perm`, `nethttp_sortEntries_sorted`,
`nethttp_sortEntries_idempotent`.

**CORS protection (7):** `nethttp_normalizeOrigin_examples`,
`nethttp_normalizeOrigin_ok_iff`, `nethttp_corsPathBypassed_laws`,
`nethttp_corsOriginTrusted_laws`, `nethttp_corsCheck_safe_and_bypass`,
`nethttp_corsCheck_fetchSite_laws`, `nethttp_corsCheck_origin_laws`.

**Request target and authorization (4):** `nethttp_requestTarget_laws`,
`nethttp_requestBasicAuth_laws`, `nethttp_requestSetBasicAuth_laws`,
`nethttp_proxyAuthorization_laws`.

**Filesystem name cleaning (1):** `nethttp_cleanFsName_laws`.

**Protocol configuration and TLS dialer detection (3):**
`nethttp_protocolsString_laws`, `nethttp_protocolsSetters_laws`,
`nethttp_transportHasTlsDialer_laws`.

## Key laws

- **SSE formatting:** empty event renders exactly `data: \n\n`
  (`nethttp_sseFormatEvent_empty`); an event with nonempty type/id/retry
  starts with the corresponding `event:`, `id:` or `retry:` line in source
  order (`nethttp_sseFormatEvent_headerPrefixes`); every formatted event ends
  with a blank line, i.e. two trailing newlines
  (`nethttp_sseFormatEvent_endsBlank`); payload lines are emitted with a
  `data: ` prefix, CRLF line endings are stripped to the CR-free line, and
  trailing newlines do not create an extra data line (exercised in
  `nethttp_sseFormatEvent_examples`). The line splitter is nonempty for every
  payload (`moreE_sseDataLines_ne_nil`), agrees with `stripTrailingCR` for a
  single no-newline line (`moreE_sseLines_single`), and any nonempty rendered
  line list ends in `\n` (`moreE_renderSseLines_ends_nl`).
- **Header-end scanning:** every `some i` returned by `findHeaderEnd` is
  in bounds (`i + 3 < length`), matches CRLFCRLF at `drop i`, and is the
  minimum such offset (`some_bounds`, `some_match`, `some_min`); `none` is
  equivalent to no CRLFCRLF at any drop (`none_iff`); conversely a matching
  offset with no earlier match forces `some i` (`sound`). The `-1` wrapper is
  checked by examples. `findCrlfFrom` reports offsets at or after `pos`, in
  bounds, matching a CRLF at `drop i`, and `none` iff no CRLF occurs at any
  `pos + j`; CRLF scan helpers have their own matching bounds and `none` iff
  laws (`moreE_findCrlfAt_some_laws`, `moreE_findCrlfAt_none_iff`,
  `nethttp_findCrlfFrom_laws`).
- **Bodyless responses:** `responseIsBodyless method code = true` iff the
  ASCII-uppercased method is `HEAD`, status is 100–199, or status is 204/304
  (`nethttp_responseIsBodyless_iff`), equivalently iff the method is `HEAD` or
  `statusAllowsBody code = false`
  (`nethttp_responseIsBodyless_eq_head_or_not_allows`). Concrete GET/HEAD/
  1xx/204/304 and `statusAllowsBody` examples are checked.
- **Insertion sort:** `insertBy` preserves permutation of `x :: ys`,
  preserves sortedness, and appends at the end when no existing element
  satisfies the strict comparator (`insertBy_perm`, `insertBy_sorted`,
  `insertBy_append_of_no_lt`); the left-to-right `sortGo` loop is a
  permutation of `xs ++ acc` and preserves sortedness; splitting a sorted
  `a ++ b` yields sorted `a`, sorted `b`, and the cross order
  (`sortedBy_append`); therefore sorting a sorted list is the identity
  (`sortBy_of_sorted`). For the net/http entry sort:
  `nethttp_sortEntries_perm` gives `List.Perm` plus length and membership
  equivalence, `nethttp_sortEntries_sorted` gives `SortedBy` under the
  name-pullback order, and `nethttp_sortEntries_idempotent` gives
  `sortEntries (sortEntries entries) = sortEntries entries`.
- **CORS:** origin normalization succeeds exactly when the abstract parse
  yields a record with `http`/`https` scheme, nonempty host, path empty or
  `/`, empty query and empty fragment, in which case the output is
  `scheme://lower(host)` with `:port` appended iff `port > 0`
  (`nethttp_normalizeOrigin_ok_iff`; concrete lowercase/port-zero/bad-path
  cases in `nethttp_normalizeOrigin_examples`). Path bypass is true iff some
  bypass pattern matches and is false for an empty pattern list
  (`nethttp_corsPathBypassed_laws`). An origin is trusted iff normalization
  succeeds with text in the trusted list; a normalization error is always
  untrusted even if the raw lowercased origin appears in the trusted list
  (`nethttp_corsOriginTrusted_laws`). The CORS check laws cover: safe
  method or bypassed path allows (`nethttp_corsCheck_safe_and_bypass`);
  nonempty `Sec-Fetch-Site` allows `same-origin`/`none`, allows a trusted
  origin, and otherwise denies (`nethttp_corsCheck_fetchSite_laws`); with no
  fetch-site, missing origin allows, trusted origin allows, same-host origin
  allows, and an untrusted origin whose parse fails or whose host differs
  denies (`nethttp_corsCheck_origin_laws`).
- **Request target and auth:** absolute-form targets equal `stripFragment` of
  the URL string, origin-form targets equal request URI or `/`; fragment
  stripping returns the input when no `#` exists and the prefix before the
  first `#` otherwise (`nethttp_requestTarget_laws`). Basic auth fails closed
  without `"Basic "`, on decode error, or with no colon; with a colon at `i`
  it returns `(take i, drop (i+1), true)` and the two parts reinsert the
  colon to reconstruct the decoded text (`nethttp_requestBasicAuth_laws`).
  Set-basic-auth produces a header starting with `"Basic "` and equal to
  `"Basic " + encode(username + ":" + password)` (`nethttp_requestSetBasicAuth_laws`).
  Proxy authorization is empty without userinfo and encodes
  `username:password` or `username:` when no password is present
  (`nethttp_proxyAuthorization_laws`).
- **Filesystem names:** cleaning returns the invalid-file-name error exactly
  when the name contains byte 0, returns the cleaned relative name exactly when
  no NUL is present, and every successful result is nonempty and has no
  leading `/` byte (`nethttp_cleanFsName_laws`).
- **Protocols:** `nethttp_protocolsString_laws` checks all eight flag
  combinations for the exact comma-separated rendering (single, pair, triple
  and empty) and proves the output is empty iff all three flags are false;
  `nethttp_protocolsSetters_laws` proves the new-protocols defaults and that
  each setter updates its flag while preserving the other two.
  `nethttp_transportHasTlsDialer_laws` proves true iff either dialer option is
  present and false when both are `none`.

## Honest gaps

### Top-level functions not modeled

`stdlib/ext/http/nethttp.x` declares **489** top-level functions. This file
gives new contracts for **23** (plus `nethttp_status_allows_body` as boundary
semantics only); the remaining **466** top-level functions are not modeled in
this file (some are covered by earlier ledgers as noted above). Principal
unmodeled families, in source order, include:

- Error/constants and trivial wrappers: `nethttp_kind_error`, `nethttp_invalid`,
  `nethttp_io_error`, `nethttp_verify_sentinel`, `nethttp_header_get/set`,
  `nethttp_headers_add`, `nethttp_header_map_copy`, `nethttp_default_headers`,
  `nethttp_cookie_new`, `nethttp_new_cookie_jar`,
  `nethttp_cookie_jar_cookies/set_cookies`, all `nethttp_err_*` constructors,
  `nethttp_no_body`, context-key helpers, `nethttp_blank_*`, `*_from_http`,
  `*_to_http`, `nethttp_request_copy/clone`, `nethttp_response_cookies`,
  `nethttp_response_location`, `nethttp_new_http2_config`,
  `nethttp_conn_state_string`, `nethttp_protocol_error_*`,
  `nethttp_push_options_default`, `nethttp_pusher*`, `nethttp_headers_write*`,
  `nethttp_deadline_to_timeout_ms`, `nethttp_eof_error`,
  `nethttp_new_default_handler`.
- Request path: `nethttp_new_request(_with_context)`,
  `nethttp_parse_request_bytes`, `nethttp_read_request_from_stream`,
  `nethttp_read_request_tls`, `nethttp_read_request_buffered`,
  `nethttp_parse_form_body`, `nethttp_request_parse_form`,
  `nethttp_query_first`, `nethttp_request_form_value/post_form_value`,
  multipart reader/form parsing and file access, cookie request helpers
  (`request_cookies*`, `request_cookie`, `request_add_cookie`),
  `request_referer/user_agent`, context/clone helpers, `request_write(_proxy)`,
  `nethttp_serialize_request`, `nethttp_request_write`, and the actual URL
  extraction inside `nethttp_request_target` (modeled only over supplied
  fields).
- Response/writer path: `nethttp_writer_header_bytes`, `nethttp_flush`,
  `nethttp_response_writer_result`, hijack/close-notify helpers,
  `nethttp_parse_time`, blank/from/to response helpers,
  `nethttp_serialize_response`, `nethttp_response_write`,
  `nethttp_new_response_controller*`, `nethttp_response_controller_*`,
  `nethttp_response_reader_*`, `nethttp_response_read_stream`,
  `nethttp_sse_line`, `nethttp_sse_next`, SSE reader lifecycle
  (`nethttp_new_sse_reader*`, `nethttp_sse_close`), `nethttp_new_sse_reader_for`
  — note only `nethttp_sse_format_event` formatting is modeled here.
- Routing/handler layer: mux construction/handle/select/not-allowed/handler-for/
  serve, `nethttp_handle*`, default mux, error/not-found/redirect helpers,
  strip-prefix/timeout/max-bytes/allow-query-semicolons handlers, max-bytes
  reader state, CORS mutation/handler (`cors_add_trusted_origin`,
  `cors_add_bypass_pattern`, `cors_set_deny_handler`, `cors_handler`), and the
  actual URL/header/tracing host extraction behind `nethttp_cors_origin_trusted`
  and `nethttp_cors_check`.
- Filesystem serving: `nethttp_instant_to_datetime`, dir/file operations,
  `nethttp_dir_open`, `nethttp_file_*`, `nethttp_fs`, `nethttp_file_system_open`,
  directory listing, file serving/dispatch/transport, `nethttp_dir_serve_content_type`
  wrapper (MIME/detection already in MoreD), and the in-place mutation effects
  of `nethttp_sort_entries`.
- Transport/client/HTTP2/server paths: transport construction/cloning/idle
  pools/protocol registry/roundtrip, context/timeout/dial/TLS helpers,
  connection read/write/close, proxy CONNECT, client response parsing/interim
  consumption/chunk-end scanning/response-head parsing, header tracing,
  HTTP/1.1 exchange/roundtrip, HPACK/Huffman/static tables, HTTP/2 frames,
  settings, flow control, mux/reader/session/pool, GOAWAY/RST helpers, client
  helpers (`client_do/get/head/post*`, `transport_new_client_conn`,
  `client_conn_*`), server config/connection handling/serve/TLS/listen/
  shutdown/hooks, and `nethttp_protocols_allow_http2` / `_allow_h2c` / ALPN /
  transport protocol predicates (MoreD covers the latter); `nethttp_protocols_*`
  accessors/setters/string modeled here are the `NethttpProtocols` record only.
- Related HTTP modules: this file adds no contracts for `http.x`, `httputil.x`,
  `textproto.x`, `rpc.x`, `mail.x`, `multipart.x`, `websocket.x`, `cgi.x`,
  `httptrace.x`, `httptest.x`, `nethttptest.x` or `httppprof.x`. Their existing
  coverage is summarized above; examples of residual unmodeled pure helpers
  found while checking the ledgers include `textproto_canonical_mime_key`,
  `textproto_read_dot_lines`, `httputil_dump_request` and
  `httputil_dump_response` (plus the rest of each module's reader/writer and
  formatting paths as recorded in the respective ledger gap sections).

### Behavioral simplifications and boundaries

- **Common.** `Str`/`Bytes` are `List Nat`; malformed UTF-8, bytes ≥ 256,
  runtime string indexing panics and allocation failure are not modeled.
  `Except` carries error text only; error kinds and source `_runtime_fail`
  paths are abstracted except the local permission-denied sentinel text.
  No I/O, clocks, channels, locks, TLS state, syscalls, GC or concurrency are
  modeled; runtime/parse/base64/filesystem/URL boundaries are parameters.
  `TotalOrder` fields are explicit hypotheses passed to theorems, not axioms;
  no theorem assumes an unproven ordering property of the runtime string `<`.
- **SSE.** The string builder is modeled by list concatenation; line splitter
  behavior matches the source loop on ordinary byte lists, including one CR
  stripped per line and the empty-payload special case; field names/values
  containing newlines or NULs are not validated (source does not validate
  them either), and UTF-8 validation is outside the model. The general
  trailing-newline identity is not stated as a separate theorem, though the
  line-splitting helper definitions and examples exercise it.
- **Header/CRLF scanning.** `_runtime_bytes_get` out-of-bounds panic and
  `Integer` overflow are not modeled; `findHeaderEnd` returns the offset of the
  first CR of CRLFCRLF (matching source) and `findHeaderEndInt` models the
  source `-1` sentinel. `findCrlfFrom` takes a nonnegative `Nat`; negative
  source positions and the later response/chunk parsing helpers
  (`nethttp_consume_interim`, `nethttp_scan_chunked_end`,
  `nethttp_parse_response_head`, `nethttp_client_response_end`,
  `nethttp_parse_client_response_exact`) are not modeled here.
- **Bodyless responses.** Status codes are nonnegative `Nat` (source integer
  negatives cannot occur); ASCII uppercase logic is limited to ASCII letters;
  writer effects (suppressing body writes/headers) are not modeled; the
  relation to `nethttp_status_allows_body` uses a local boundary mirror of a
  predicate already modeled in `StdlibNetHTTPMoreC`.
- **Sort.** The actual runtime comparison `current.name < entries[b-1].name`
  is represented by an abstract `TotalOrder Str`; proving that runtime string
  comparison is such an order (and its lexicographic semantics) is outside this
  file. The source mutates an array in place; the model proves list-level
  permutation/sortedness/idempotence for the equivalent functional insertion
  sort and omits array aliasing, index bounds panics, and other `DirEntry`
  fields. `SortedBy` is stated as all-pairs order rather than adjacent order.
- **CORS.** `neturl.parse` is an abstract parser returning `OriginParts`; URL
  syntax, percent-escapes, IPv6 bracket handling, default ports and scheme
  case normalization are outside this file. Normalization errors retain only
  four source message strings and drop `ErrorKind`. `corsPathBypassed` does
  not re-prove glob matching (callback parameter); `corsOriginTrusted` uses
  decidable list membership as the loop predicate; `corsCheckWith` models the
  branch logic but not `nethttp_cors_handler` response/deny-handler effects,
  trusted-list deduplication/mutation, or `nethttp_request_host_only`'s own
  header extraction/port stripping (summary request hostname supplied).
  The model keeps the source's case-sensitive scheme check and only
  lowercases the parsed host and `Sec-Fetch-Site` where the source does.
- **Request target/auth.** URL string/request-URI are supplied fields; actual
  `neturl.url_string`, `neturl.request_uri` and fragment encoding/decoding are
  not modeled. Base64 encode/decode and UTF-8 conversion are abstract
  `encode`/`decode` parameters; malformed base64, invalid UTF-8, missing
  `bytes.to_string` errors, multiple colons (first colon wins per source),
  header-set failures, and validation of empty credentials are abstract or
  omitted. Proxy authorization takes already-extracted optional userinfo
  rather than `gurlx` URL user parsing.
- **Filesystem names.** `path.clean_style("/" + name, false)` is an abstract
  `cleanStyle`; Windows/Unix separator rules, `.`/`..` cleaning, drive letters,
  actual file opening, error kinds, and source `_runtime` indexing are outside
  the model. The NUL scan, leading-slash removal loop, `.` fallback and
  nonempty/no-leading-slash laws are proved.
- **Protocols.** `protocolsString` models source builder output by pure
  concatenation; the transport dialer callback values are abstracted to
  `Option Nat` presence, so no callback identity/behavior is modeled.
  `nethttp_protocols_allow_http2`, `_allow_h2c`, `nethttp_transport_alpn_protos`
  and transport protocol configuration remain with `StdlibNetHTTPMoreD`.
