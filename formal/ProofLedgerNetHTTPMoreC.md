# Proof Ledger: StdlibNetHTTPMoreC

**File:** `formal/XDesign/StdlibNetHTTPMoreC.lean`
**Namespace:** `XDesign.Stdlib.NetHTTPMoreC`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNetHTTPMoreC.lean
```
**Check result:** exit 0, no errors, no warnings (zero diagnostics). The file is
standalone (`import Init` only); `formal/XDesign.lean`, README and all existing
files/docs were not modified.
**Checks:** 49 `theorem` declarations; no `sorry`, `admit`, custom `axiom`,
`native_decide`, `List.set`, `split_ifs`, `if_pos` or `if_neg`; proofs use
structural recursion, `by decide` only on concrete closed terms, `by_cases`,
`ite_eq_left` / `ite_eq_right`, and `omega`. File is UTF-8 without BOM, LF line
endings, trailing newline.

**Axiom check:** a temporary copy appended `#print axioms` for all **49**
fully qualified theorem names and was checked with Lean 4.37.1 (exit 0; the
temporary copy lives outside the repository under
`C:/Users/ixion/workspace/tmp/nethttp_c/` and is not part of the deliverable).
Results: no `sorryAx`, no user axioms. Axiom-set distribution across the 49
theorems:

| Axiom set | Count |
| --- | ---: |
| `[propext, Classical.choice, Quot.sound]` | 36 |
| `[propext]` | 8 |
| `[propext, Quot.sound]` | 2 |
| `[propext, Classical.choice]` | 2 |
| `[]` (no axioms) | 1 |

Representative `#print axioms` checks (all subsets of
`[propext, Classical.choice, Quot.sound]`):
- `XDesign.Stdlib.NetHTTPMoreC.nethttp_validMethod_iff` — `[propext, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreC.nethttp_matchRoutePath_single_wildcard` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreC.nethttp_cookieQuoteValue_safe` —
  `[propext, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreC.nethttp_pathValueSet_get_self` — `[propext]`
- `XDesign.Stdlib.NetHTTPMoreC.nethttp_chunkHeader_length` — `[propext]`

## Relation to existing ledgers (overlap avoidance)

The existing ledgers already cover substantial parts of `nethttp.x` and its
sibling HTTP modules. This file deliberately models pure helper families that
were not given contracts there; no exact theorem name overlaps any existing
`formal/XDesign/*.lean` theorem (checked across all files) and no earlier
contract is repeated.

- `ProofLedgerHTTP2.md` / `StdlibHTTP2.lean` cover `nethttp.x` HPACK prefix
  integers, Huffman table/decoder, HPACK dynamic table/encoder growth, HTTP/2
  flow control and multiplexing, HEADERS/CONTINUATION reassembly, wire frame
  codecs, HTTP/1.1 chunked scanning (`chunkSizeFromLine`, `scanChunks`,
  `scanTrailers`), pipelining/keep-alive, and parser-side `statusBodyless` /
  `statusIsInterim`. **Here** we model disjoint pure helpers: the
  `nethttp_status_text` reason-phrase table and `nethttp_status_code_text` /
  `nethttp_status_line_parse` (not covered there), the writer-side body
  predicate `nethttp_status_allows_body` (distinct from parser-side
  `statusBodyless`, which also handles HEAD), the concrete
  `nethttp_hex_lower` / `nethttp_chunk_header` writer chunk-size header (the
  HTTP/2-ledger chunked scanner and `StdlibHTTPPlatformMore`'s `httputil`
  chunk writer take hex as an abstract argument), ServeMux route patterns,
  cookie quoting/serialization, byte matching and header token lookup.
- `ProofLedgerHTTPSmallMore.md` covers `httptest`, `httppprof`, `cgi`,
  `httptrace`, `nethttptest`, percent-encoding/query-value helpers and
  `http_reason_phrase`. None of its source functions or theorem names are in
  this file; `nethttp_status_text` is the net/http-specific map rather than
  `http_reason_phrase`.
- `ProofLedgerHTTPPlatformMore.md` covers `http.x` canonical header keys,
  `http.x` `QueryValues` set/getAll, `join_path`, URL Host-header formatting,
  `httputil` host-only/hop-by-hop/combine-path/chunk writer (with abstract
  `hex`), `neturl` host-port/request-URI/escaped-path, netfinal/exec/timex
  helpers. **Here** we model `nethttp.x`-local contracts: `nethttp_valid_method`
  token validation, `nethttp_header_token_present` comma-separated token
  search (its `headers_get_all` boundary is modeled by lower-case name filter
  matching `http.x:567-579`), `nethttp_query_values_append` (plain pair-list
  append), the `request_host_only` / `route_host_matches` route-host rules,
  `request_target_path_only` composition (URL pieces abstracted), and the
  concrete `hexLower` / `chunkHeader` implementations.
- `ProofLedgerNet2.md` / `ProofLedgerNet2b.md` cover multipart, textproto,
  websocket, mail, neturl/netdns/gurlx/mime/cookiejar and neturl path cleaning.
  `StdlibNet2b` contains a helper named `joinSegments` for `neturl` path
  cleaning; our `joinSegments` models `nethttp_join_segments` with distinct
  namespace and distinct `nethttp_joinSegments_*` theorem names. `nethttp`
  cookie quoting/unquoting/`Set-Cookie` serialization is distinct from
  `cookiejar` jar storage/expiry contracts covered in `Net2b`.
- `ProofLedgerNetHTTPMoreB.md` covers `textproto`, `rpc`, `mail`, `multipart`,
  `smtp`, `websocket`, `fcgi`, `netunix`, `netext`, `network`, `netsock`,
  `netraw`; none of these modules or functions are touched here.
- `ProofLedgerExtMop.md` covers earlier slices of `nethttptest`/`httppprof`/
  `httptest`/`httptrace`/`cgi` and small examples elsewhere; this file is in a
  separate namespace with new models and no theorem-name overlap.

## Source under proof

All paths are relative to the repository root. `stdlib/ext/http/nethttp.x`
declares 489 top-level `function` declarations (verified by
`grep -c '^function ' stdlib/ext/http/nethttp.x`); this file models 30 of them
(individually or, for `nethttp_same_site_text`, as the field renderer inside
`cookieString`).

| Source file (lines) | Functions modeled here |
| --- | --- |
| `stdlib/ext/http/nethttp.x` | `nethttp_valid_method` (507-524), `nethttp_status_text` (555-620), `nethttp_parse_http_version` (621-635), `nethttp_same_site_text` (636-645), `nethttp_cookie_quote_value` (692-720), `nethttp_cookie_string` (721-759), `nethttp_unquote_cookie_value` (760-778), `nethttp_chunk_header` (1057-1061), `nethttp_hex_lower` (1062-1080), `nethttp_writer_status_line` (1081-1086), `nethttp_status_allows_body` (1087-1092), `nethttp_query_values_append` (1665-1679), `nethttp_request_path_value` (2006-2015), `nethttp_request_set_path_value` (2016-2029), `nethttp_split_route_pattern` (2312-2345), `nethttp_path_segments` (2370-2380), `nethttp_join_segments` (2381-2391), `nethttp_match_route_path` (2392-2428), `nethttp_route_specificity` (2429-2449), `nethttp_request_host_only` (2450-2458), `nethttp_route_host_matches` (2459-2476), `nethttp_request_target_path_only` (2663-2683), `nethttp_html_escape_attr` (2684-2706), `nethttp_bytes_match` (3320-3343), `nethttp_bytes_match_ci` (3344-3371), `nethttp_status_code_text` (4043-4062), `nethttp_status_line_parse` (4063-4092), `nethttp_header_token_present` (5395-5411), `nethttp_no_proxy_matches` (9257-9287), `nethttp_redirect_method` (9377-9385). |
| `stdlib/ext/http/http.x` (boundary semantics only) | `http_headers_get_all` (567-579) is modeled as lower-case header-name filtering and value projection inside `headerValues`; no `http.x` theorem is claimed. |

## Model conventions and assumptions

- `Str := List Nat` of character/byte codes; `lit` converts fixed string
  literals. Bytes in `bytesMatch`/`bytesMatchCI` are likewise `List Nat`.
  `Except Str α` models `Result<T, Error>` with diagnostic text; `Option` is
  used where presence/absence is all that is observed. Runtime/FFI, clock,
  socket, URL parsing and filesystem effects are abstract boundaries.
- Source `integer` values used as status codes, lengths, offsets, route
  indices and ports are modeled as `Nat` (nonnegative); `Cookie.maxAge` stays
  `Int` to model the `< 0` sentinel branch. Source error strings are reproduced
  exactly where the model emits them, but `ErrorKind`/codes are not modeled.
- **Method/version/status.** `isTchar` reproduces the source tchar set and
  `validMethod` is nonempty-all-tchar. `parseHttpVersion` mirrors source branch
  order (`HTTP/1.1`, `HTTP/1.0`, prefix `HTTP/`, length 8, dot at 6, two
  digit checks) and returns `(major, minor, ok)`. `statusCodeText` checks
  length 3, ASCII digits, range 100..599 and returns the three source error
  texts; `statusLineParse` splits at the first space, restricts the version to
  `HTTP/1.1`/`HTTP/1.0`, then reaches the code/reason through the second
  space when present. `statusText` transcribes the full source reason table
  with `[]` fallback. `writerStatusLine` renders `HTTP/1.1 <code> <reason>\r\n`
  and uses `status code <n>` when the reason table is empty; `natStr` is a
  decimal renderer.
- **ServeMux routes.** Runtime route strings use single braces: the source
  literal `"{{"` decodes to `"{"` and `"}}"` to `"}"` (`compiler/stage1/README.md`
  string-literal rule), matching the `{name}` / `{name...}` patterns exercised
  by `test/stdlib/http_core_test.x`. `splitRoutePattern` reproduces the source
  split order: optional method only when the text after the first space starts
  with `/`; host only when the remaining pattern does not start with `/`;
  missing host slash yields path `/`. `pathSegments` models
  `strings.split("/")` followed by nonempty filtering using `splitOn`.
  `joinSegments` takes a `Nat` start and joins the suffix with `/`.
  `matchRoutePath` computes trailing slash and runs a structural matcher:
  `{name...}` captures the remaining joined segments, `{name}` captures one
  segment, empty capture names/literals fail, and trailing slash accepts
  leftover request segments as in the source. `routeSpecificity` scores 10 per
  non-`/`, non-wildcard path char by skipping to the first `}` after `{`, adds
  1000 without trailing `/`, +1 for nonempty method, +2 for nonempty host; the
  skip loop is fuel-indexed by `path.length + 1`. `HostReq` holds only
  `host`/`urlHost`/`urlPort`; `requestHostOnly` applies ASCII lower-case and
  appends `:port` only in the URL fallback. `routeHostMatches` lower-cases the
  pattern, accepts the full match, and otherwise compares the host before the
  last `:` only when the pattern has no `:`.
- **Bytes/headers/cookies.** `bytesMatch` models the source bounds precheck
  `offset + n > length` and compares the slice; `bytesMatchCI` applies
  `lowerChar` (ASCII `A-Z` only) to both sides. `headerTokenPresent` filters
  header pairs by lower-case name (matching `http_headers_get_all`), splits
  each value on `,`, trims ASCII space/tab/CR/LF and lower-cases both token and
  wanted text. `needsQuoteChar` simplifies the source's `code < 33 or code == 32`
  to `code < 33`; `quoteBody` escapes `"`/`\` and keeps only 32..126 bytes when
  quoting, matching the source guard and drop behavior. `cookieUnquoteValue`
  strips surrounding quotes and unescapes backslash pairs; `unquoteBody` is
  its inner scanner. `Cookie` carries the fields relevant to serialization
  (`name`, `value`, `path`, `domain`, `expires`, `rawExpires`, `maxAge`,
  `secure`, `httpOnly`, `sameSite`, `partitioned`); `cookieString` follows the
  source field order and `maxAge` sign branches, using `natStr` for positive
  `max-age`.
- **Forms/paths/target/formatting.** `queryValuesAppend` is pair-list
  concatenation. `pathValueGet` returns the first matching value or `[]`;
  `pathValueSet` replaces the first matching pair or appends. `UrlParts`
  abstracts neturl's escaped path/fragment; `requestTargetPathOnly` composes
  scheme/host/port prefix, escapedPath, optional `?query`, and `#fragment`.
  `htmlEscapeChar`/`htmlEscapeAttr` implement the `& < > " '` replacements.
  `hexLower` uses fuel `n + 1` with `hexDigit` (`0-9a-f`); `chunkHeader` is
  `hexLower n ++ "\r\n"`. `redirectMethod` upper-cases ASCII for the
  301/302/303 GET rule and otherwise preserves the original method.
  `noProxyMatches` lower-cases/trims comma entries, handles `*`, exact host,
  leading-dot / suffix match, and host-before-colon matching.

## Theorem list (49)

**Status, method, version, response line (9):**
`nethttp_validMethod_iff`, `nethttp_validMethod_examples`,
`nethttp_parseHttpVersion_laws`, `nethttp_statusText_examples`,
`nethttp_statusCodeText_examples`, `nethttp_statusCodeText_not_three`,
`nethttp_statusLineParse_laws`, `nethttp_statusAllowsBody_iff`,
`nethttp_statusOutput_examples`.

**ServeMux pattern, segments, matching, specificity, host (18):**
`nethttp_splitRoutePattern_empty_root`,
`nethttp_splitRoutePattern_method_path`,
`nethttp_splitRoutePattern_host_only_path`,
`nethttp_splitRoutePattern_method_host_quirk`,
`nethttp_pathSegments_examples`, `nethttp_pathSegments_no_empty`,
`nethttp_joinSegments_examples`, `nethttp_joinSegments_start_ge`,
`nethttp_matchRoutePath_root`, `nethttp_matchRoutePath_literal_laws`,
`nethttp_matchRoutePath_trailing_slash`,
`nethttp_matchRoutePath_single_wildcard`,
`nethttp_matchRoutePath_rest_wildcard`,
`nethttp_matchRoutePath_rest_empty`, `nethttp_routeSpecificity_examples`,
`nethttp_routeSpecificity_no_trailing_ge`, `nethttp_requestHostOnly_laws`,
`nethttp_routeHostMatches_examples`.

**Byte matching, header tokens, cookie quoting/serialization (9):**
`nethttp_bytesMatch_oob`, `nethttp_bytesMatch_self_append`,
`nethttp_bytesMatchCI_laws`, `nethttp_headerTokenPresent_examples`,
`nethttp_headerTokenPresent_empty`, `nethttp_cookieQuoteValue_safe`,
`nethttp_cookieValue_examples`, `nethttp_unquoteBody_quoteBody`,
`nethttp_cookieString_examples`.

**Query/path/target/escaping/chunk header/redirect/NO_PROXY (13):**
`nethttp_queryValuesAppend_laws`, `nethttp_pathValueSet_get_self`,
`nethttp_pathValueSet_preserves_other`, `nethttp_pathValueSet_idempotent`,
`nethttp_requestTargetPathOnly_examples`,
`nethttp_requestTargetPathOnly_no_scheme`,
`nethttp_htmlEscapeAttr_examples`, `nethttp_htmlEscapeAttr_length_ge`,
`nethttp_hexLower_chunkHeader_examples`, `nethttp_chunkHeader_length`,
`nethttp_redirectMethod_examples`, `nethttp_redirectMethod_preserved`,
`nethttp_noProxyMatches_examples`.

## Key laws

- **Method/version/status.** `nethttp_validMethod_iff` characterizes acceptance
  exactly as nonempty plus every byte satisfying `isTchar`; examples pin
  `GET`/`POST`/`M-SEARCH` true, empty and `GET POST` false.
  `nethttp_parseHttpVersion_laws` pins `HTTP/1.1 -> (1,1,true)`,
  `HTTP/1.0 -> (1,0,true)`, single-digit `HTTP/9.9 -> (9,9,true)`, and rejects
  `HTTP/10.1`, lowercase prefix, bad dot and non-digit versions.
  `nethttp_statusCodeText_not_three` gives the general non-3-byte malformed
  error; examples pin 200/599 ok and malformed/invalid/out-of-range errors.
  `nethttp_statusLineParse_laws` pins two successful parses (including empty
  reason) and four error branches with exact messages.
  `nethttp_statusAllowsBody_iff` is the exact Boole characterization
  `((code < 100 ∨ 200 ≤ code) ∧ code ≠ 204) ∧ code ≠ 304`;
  `nethttp_statusOutput_examples` checks 1xx/204/304 false, 200/600 true, and
  the writer status line for known `200` and unknown `599`.
- **ServeMux patterns.** `nethttp_splitRoutePattern_*` pin empty/root,
  method-path, host-only/host-path, and the source quirk that
  `GET example.com/x` is not split as a method because the text after the
  space does not start with `/`. `nethttp_pathSegments_no_empty` proves no
  empty segment is ever produced. `nethttp_joinSegments_start_ge` proves a
  start at/past the segment count yields `[]`, with concrete join examples.
  `nethttp_matchRoutePath_root` proves `/` matches any request with `some []`;
  literal laws pin exact match/mismatch/missing segment; trailing slash
  accepts both `/a` and `/a/x`; wildcard laws pin single `{name}` capture,
  missing segment rejection, `{}` rejection, `{path...}` remainder capture
  (`a/b.txt`) and empty remainder capture.
  `nethttp_routeSpecificity_no_trailing_ge` proves a path without trailing `/`
  scores at least 1000, and examples pin 1020/20/1050/50 and method/host
  bonuses. Host laws pin lower-casing, URL fallback with/without port, exact
  match, port-ignoring pattern match, port-bearing pattern exactness, and
  mismatch.
- **Bytes and headers.** `nethttp_bytesMatch_oob` proves both exact and
  case-insensitive matches return false whenever the declared window exceeds
  data length; `nethttp_bytesMatch_self_append` proves a pattern at offset 0 of
  itself-plus-rest matches. `nethttp_bytesMatchCI_laws` pins case-insensitive
  success/failure and out-of-window failure.
  `nethttp_headerTokenPresent_empty` proves no matching header name means no
  token is present; examples pin comma splitting, ASCII trim, name/token
  case-insensitivity, and non-prefix matching.
- **Cookies.** `nethttp_cookieQuoteValue_safe` proves a value with no
  quote-triggering byte is returned unchanged; examples pin unchanged safe
  value, quoted space, control-byte dropping, and `"`/`\` escaping.
  `nethttp_unquoteBody_quoteBody` proves the quoting/unquoting core is a
  roundtrip for every value whose bytes lie in 32..126. `nethttp_cookieString_examples`
  pins empty name -> `[]`, minimal `sid=xyz`, quoted value, negative max-age
  `Max-Age=0`, and the full source-style `session=...; Path=...; Domain=...;
  Max-Age=3600; HttpOnly; Secure; Partitioned; SameSite=Strict` rendering.
- **Query/path/target/formatting.** `nethttp_queryValuesAppend_laws` gives
  append length and membership iff. `nethttp_pathValueSet_get_self` proves
  read-after-write returns the set value; `preserves_other` proves other names
  are unchanged; `idempotent` proves a second set of the same name is absorbed.
  `nethttp_requestTargetPathOnly_no_scheme` proves the scheme-less shape omits
  host/port prefix; examples pin full URL, default-port, and force-query
  formatting. `nethttp_htmlEscapeAttr_examples` pins all five replacements;
  `nethttp_htmlEscapeAttr_length_ge` proves escaping never shortens the text.
  `nethttp_hexLower_chunkHeader_examples` pins 0/f/10/ff/1000 and `a\r\n`/
  `0\r\n`; `nethttp_chunkHeader_length` proves the two-byte CRLF suffix growth.
  `nethttp_redirectMethod_preserved` proves non-301/302/303 statuses keep the
  original method; examples pin POST->GET, lowercase upcasing, HEAD-preserving
  and 307/308 preservation. `nethttp_noProxyMatches_examples` pins empty,
  `*`, exact/case-insensitive, dot-suffix positive/negative, port-bearing
  entry, comma list, and non-suffix rejection.

## Honest gaps

### Top-level functions not modeled

`stdlib/ext/http/nethttp.x` declares **489** top-level functions. This file
models **30** of them (listed in the source table above); the remaining **459**
functions are **not modeled** here. They are enumerated below explicitly in
source order:

- nethttp_kind_error, nethttp_invalid, nethttp_io_error, nethttp_verify_sentinel,
  nethttp_header_get, nethttp_header_set, nethttp_headers_add, nethttp_header_map_copy,
  nethttp_default_headers, nethttp_cookie_new, nethttp_cookie_valid, nethttp_parse_cookie,
  nethttp_parse_same_site, nethttp_parse_set_cookie, nethttp_cookie_to_jar_cookie,
  nethttp_cookie_from_jar_cookie, nethttp_new_cookie_jar, nethttp_cookie_jar_cookies,
  nethttp_cookie_jar_set_cookies, nethttp_new_response_writer, nethttp_new_stream_writer,
  nethttp_new_tls_stream_writer, nethttp_response_writer_header,
  nethttp_response_writer_set_header, nethttp_response_writer_add_header,
  nethttp_response_writer_write_header, nethttp_response_writer_write,
  nethttp_response_writer_write_string, nethttp_send_stream_bytes, nethttp_send_writer_bytes,
  nethttp_writer_header_bytes, nethttp_flush, nethttp_response_writer_result,
  nethttp_response_writer_finish, nethttp_hijack, nethttp_hijacker, nethttp_hijacker_hijack,
  nethttp_close_notifier, nethttp_close_notify, nethttp_format_time, nethttp_month_number,
  nethttp_parse_clock_token, nethttp_parse_time, nethttp_blank_request, nethttp_request_copy,
  nethttp_request_from_http, nethttp_request_to_http, nethttp_new_request,
  nethttp_new_request_with_context, nethttp_parse_request_bytes,
  nethttp_read_request_from_stream, nethttp_parse_form_body, nethttp_request_parse_form,
  nethttp_query_first, nethttp_request_form_value, nethttp_request_post_form_value,
  nethttp_multipart_boundary, nethttp_request_multipart_reader,
  nethttp_request_parse_multipart_form, nethttp_request_form_file,
  nethttp_parse_cookie_header_tolerant, nethttp_request_cookies, nethttp_request_cookie,
  nethttp_request_cookies_named, nethttp_request_add_cookie, nethttp_request_basic_auth,
  nethttp_request_set_basic_auth, nethttp_request_referer, nethttp_request_user_agent,
  nethttp_request_proto_at_least, nethttp_request_with_context, nethttp_request_clone,
  nethttp_request_context, nethttp_request_target, nethttp_serialize_request,
  nethttp_request_write, nethttp_request_write_proxy, nethttp_blank_response,
  nethttp_response_from_http, nethttp_response_to_http, nethttp_response_cookies,
  nethttp_response_location, nethttp_response_proto_at_least, nethttp_serialize_response,
  nethttp_response_write, nethttp_handler_noop, nethttp_handler_fn, nethttp_handler_serve_http,
  nethttp_new_serve_mux, nethttp_mux_handle, nethttp_mux_handle_func, nethttp_mux_select,
  nethttp_mux_not_allowed_handler, nethttp_mux_handler_for, nethttp_mux_serve_http,
  nethttp_handle, nethttp_handle_func, nethttp_default_serve_mux, nethttp_error,
  nethttp_not_found, nethttp_not_found_handler, nethttp_redirect, nethttp_redirect_handler,
  nethttp_set_cookie, nethttp_serve_stripped, nethttp_strip_prefix, nethttp_serve_timeout,
  nethttp_timeout_handler, nethttp_max_bytes_handler, nethttp_allow_query_semicolons,
  nethttp_new_max_bytes_reader, nethttp_max_bytes_reader_error, nethttp_max_bytes_reader_read,
  nethttp_max_bytes_reader_read_all, nethttp_max_bytes_reader_close,
  nethttp_max_bytes_error_error, nethttp_new_cross_origin_protection, nethttp_normalize_origin,
  nethttp_cors_add_trusted_origin, nethttp_cors_add_bypass_pattern, nethttp_path_pattern_match,
  nethttp_cors_path_bypassed, nethttp_cors_origin_trusted, nethttp_cors_check,
  nethttp_cors_set_deny_handler, nethttp_cors_handler, nethttp_new_response_controller,
  nethttp_response_controller_enable_full_duplex, nethttp_response_controller_flush,
  nethttp_response_controller_hijack, nethttp_deadline_to_timeout_ms,
  nethttp_response_controller_set_read_deadline, nethttp_response_controller_set_write_deadline,
  nethttp_new_protocols, nethttp_protocols_http1, nethttp_protocols_http2,
  nethttp_protocols_unencrypted_http2, nethttp_protocols_set_http1, nethttp_protocols_set_http2,
  nethttp_protocols_set_unencrypted_http2, nethttp_protocols_string, nethttp_new_http2_config,
  nethttp_conn_state_string, nethttp_protocol_error_error, nethttp_protocol_error_is,
  nethttp_new_protocol_error, nethttp_push_options_default, nethttp_pusher, nethttp_pusher_push,
  nethttp_headers_write, nethttp_headers_write_subset, nethttp_err_abort_handler,
  nethttp_err_body_not_allowed, nethttp_err_body_read_after_close, nethttp_err_content_length,
  nethttp_err_handler_timeout, nethttp_err_header_too_long, nethttp_err_hijacked,
  nethttp_err_line_too_long, nethttp_err_missing_boundary, nethttp_err_missing_content_length,
  nethttp_err_missing_file, nethttp_err_no_cookie, nethttp_err_no_location,
  nethttp_err_not_multipart, nethttp_err_not_supported, nethttp_err_scheme_mismatch,
  nethttp_err_server_closed, nethttp_err_short_body, nethttp_err_skip_alt_protocol,
  nethttp_err_unexpected_trailer, nethttp_err_use_last_response, nethttp_err_write_after_flush,
  nethttp_no_body, nethttp_server_context_key, nethttp_local_addr_context_key,
  nethttp_mime_by_extension, nethttp_detect_content_type, nethttp_instant_to_datetime,
  nethttp_clean_fs_name, nethttp_sort_entries, nethttp_dir_open, nethttp_file_read,
  nethttp_file_seek, nethttp_file_close, nethttp_file_readdir, nethttp_file_stat,
  nethttp_file_name, nethttp_fs, nethttp_file_system_open, nethttp_dir_serve_content_type,
  nethttp_serve_content, nethttp_list_directory, nethttp_serve_opened_file,
  nethttp_serve_file_system, nethttp_file_server, nethttp_file_server_dispatch,
  nethttp_file_server_fs, nethttp_serve_file, nethttp_serve_file_fs,
  nethttp_file_transport_response, nethttp_file_transport_missing,
  nethttp_file_transport_round_trip, nethttp_new_file_transport, nethttp_new_file_transport_fs,
  nethttp_response_reader_read_more, nethttp_new_response_reader_from_stream,
  nethttp_response_reader_read_header, nethttp_response_reader_read_chunk_line,
  nethttp_response_reader_read, nethttp_response_reader_read_all,
  nethttp_response_reader_result, nethttp_response_reader_close, nethttp_response_read_stream,
  nethttp_sse_line, nethttp_new_sse_reader, nethttp_sse_next, nethttp_sse_close,
  nethttp_sse_format_event, nethttp_new_stream_response_reader, nethttp_stream_response_read,
  nethttp_stream_response_read_all, nethttp_stream_response_result,
  nethttp_stream_response_close, nethttp_new_sse_reader_for, nethttp_new_transport,
  nethttp_global_init, nethttp_default_client, nethttp_default_transport_record,
  nethttp_transport_clone, nethttp_transport_cancel_request, nethttp_idle_pool_ensure,
  nethttp_idle_pool_lock, nethttp_idle_pool_unlock, nethttp_idle_pool_close_entry,
  nethttp_idle_pool_clear, nethttp_transport_close_idle_connections, nethttp_idle_pool_take,
  nethttp_idle_pool_put, nethttp_idle_pool_count, nethttp_idle_pool_handles,
  nethttp_transport_register_protocol, nethttp_transport_lookup_protocol,
  nethttp_round_tripper_round_trip, nethttp_transport_round_tripper, nethttp_format_host_port,
  nethttp_context_timeout_ms, nethttp_apply_timeout, nethttp_resolve_host, nethttp_dial_stream,
  nethttp_tls_config_for, nethttp_failed_tls_state, nethttp_tls_config_for_alpn,
  nethttp_handshake_tls_with_alpn, nethttp_handshake_tls, nethttp_custom_dial_tls,
  nethttp_conn_write, nethttp_conn_read, nethttp_conn_close, nethttp_proxy_authorization,
  nethttp_proxy_connect, nethttp_find_header_end, nethttp_consume_interim,
  nethttp_parse_client_response, nethttp_parse_response_head, nethttp_response_is_bodyless,
  nethttp_find_crlf_from, nethttp_scan_chunked_end, nethttp_client_response_end,
  nethttp_parse_client_response_exact, nethttp_response_can_reuse, nethttp_trace_header_fields,
  nethttp_protocols_allow_http2, nethttp_protocols_allow_h2c, nethttp_transport_alpn_protos,
  nethttp_request_wants_close, nethttp_request_is_replayable, nethttp_transport_dial_conn,
  nethttp_transport_acquire_conn, nethttp_error_option_present,
  nethttp_transport_http1_exchange, nethttp_transport_round_trip, nethttp_h2_static_name_index,
  nethttp_h2_static_exact_index, nethttp_h2_goaway_last_stream_id, nethttp_h2_apply_goaway,
  nethttp_h2_goaway_payload, nethttp_h2_send_goaway, nethttp_h2_send_rst_stream,
  nethttp_h2_prepend_frames, nethttp_h2_next_stream_frame, nethttp_h2_sync_conn_encoder,
  nethttp_h2_session_key, nethttp_h2_lock_mutex, nethttp_h2_unlock_mutex,
  nethttp_h2_session_lock, nethttp_h2_session_unlock, nethttp_h2_session_wait,
  nethttp_h2_active_readers, nethttp_h2_pool_ensure, nethttp_h2_pool_lock,
  nethttp_h2_pool_unlock, nethttp_h2_pool_setup_lock, nethttp_h2_pool_setup_unlock,
  nethttp_h2_session_shutdown, nethttp_h2_pool_close_session, nethttp_h2_session_capacity_ok,
  nethttp_h2_pool_add, nethttp_h2_pool_clear, nethttp_h2_pool_count, nethttp_h2_pool_take,
  nethttp_h2_pool_put, nethttp_hpack_decode_int, nethttp_h2_huffman_decode,
  nethttp_hpack_decode_string, nethttp_hpack_lookup, nethttp_hpack_evict,
  nethttp_hpack_add_dynamic, nethttp_hpack_decode_headers, nethttp_hpack_append_int,
  nethttp_hpack_append_string, nethttp_h2_huffman_encoded_length, nethttp_h2_huffman_encode,
  nethttp_hpack_append_string_huffman, nethttp_hpack_append_string_auto,
  nethttp_hpack_encoder_new, nethttp_hpack_encoder_new_with_limit, nethttp_hpack_encoder_evict,
  nethttp_hpack_encoder_add_dynamic, nethttp_hpack_encoder_set_max_size,
  nethttp_hpack_encoder_sync_limit, nethttp_hpack_encoder_find_dynamic,
  nethttp_hpack_encoder_find_dynamic_name, nethttp_hpack_encode_literal,
  nethttp_hpack_is_sensitive, nethttp_hpack_encoder_encode_headers,
  nethttp_hpack_encode_headers, nethttp_h2_write_frame, nethttp_h2_read_frame,
  nethttp_h2_next_frame, nethttp_h2_settings_payload, nethttp_h2_window_update_payload,
  nethttp_h2_send_settings_ack, nethttp_h2_send_ping_ack, nethttp_h2_parse_settings,
  nethttp_h2_read_preface, nethttp_h2_apply_response_headers, nethttp_h2_client_send_body,
  nethttp_h2_stream_error, nethttp_h2_new_client_session, nethttp_h2_client_exchange_on_conn,
  nethttp_h2_client_exchange, nethttp_h2_blank_response_state, nethttp_h2_client_stream_new,
  nethttp_h2_client_find_stream, nethttp_h2_client_remove_stream,
  nethttp_h2_mark_stream_failed_locked, nethttp_h2_mark_stream_done_locked,
  nethttp_h2_fail_all_locked, nethttp_h2_apply_client_settings_locked,
  nethttp_h2_apply_client_goaway_locked, nethttp_h2_apply_client_header_block_locked,
  nethttp_h2_stash_has_stream, nethttp_h2_fail_session, nethttp_h2_reader_write_frames,
  nethttp_h2_reader_main, nethttp_h2_timeout_error, nethttp_h2_request_deadline_ns,
  nethttp_h2_mux_discard_stream, nethttp_h2_mux_force_fail_stream, nethttp_h2_mux_begin_request,
  nethttp_h2_mux_send_body, nethttp_h2_client_take_stashed,
  nethttp_h2_apply_stashed_frames_locked, nethttp_h2_mux_replay_stashed,
  nethttp_h2_build_response_outcome, nethttp_h2_mux_take_outcome, nethttp_h2_mux_wait_response,
  nethttp_h2_mux_exchange, nethttp_h2_run_session, nethttp_h2_try_pooled_session,
  nethttp_h2_transport_round_trip, nethttp_proxy_from_environment, nethttp_proxy_url,
  nethttp_client_transport_round_trip, nethttp_cookie_header_from_jar, nethttp_client_do,
  nethttp_client_get, nethttp_client_head, nethttp_client_post, nethttp_client_post_form,
  nethttp_client_close_idle_connections, nethttp_get, nethttp_head, nethttp_post,
  nethttp_post_form, nethttp_transport_new_client_conn, nethttp_client_conn_available,
  nethttp_client_conn_close, nethttp_client_conn_err, nethttp_client_conn_in_flight,
  nethttp_client_conn_release, nethttp_client_conn_reserve, nethttp_client_conn_round_trip,
  nethttp_client_conn_set_state_hook, nethttp_server_h2_enabled, nethttp_server_allow_h2c,
  nethttp_h2_server_stream_reset, nethttp_h2_server_stream_new, nethttp_h2_server_find_stream,
  nethttp_h2_server_next_ready, nethttp_h2_server_sync_stream_windows,
  nethttp_h2_server_remove_stream, nethttp_h2_server_finish_headers,
  nethttp_h2_server_finalize_headers, nethttp_h2_send_header_block, nethttp_h2_server_send_body,
  nethttp_h2_server_send_response, nethttp_h2_server_dispatch, nethttp_h2_server_serve_legacy,
  nethttp_h2_rst_payload_local, nethttp_h2_server_apply_settings_locked,
  nethttp_h2_server_send_control_frames, nethttp_h2_server_write_header_block,
  nethttp_h2_server_send_body_mux, nethttp_h2_server_send_response_mux,
  nethttp_h2_server_make_worker, nethttp_h2_server_worker, nethttp_h2_server_reap_workers,
  nethttp_h2_server_serve, nethttp_new_server, nethttp_mux_as_handler,
  nethttp_server_effective_handler, nethttp_read_request_tls, nethttp_server_call_state_hook,
  nethttp_read_request_buffered, nethttp_server_request_keep_alive,
  nethttp_server_handle_connection_addr, nethttp_server_handle_connection,
  nethttp_server_serve_stream, nethttp_server_serve, nethttp_split_listen_addr,
  nethttp_listen_tcp, nethttp_server_listen_and_serve, nethttp_listen_and_serve,
  nethttp_load_tls_config, nethttp_server_serve_tls, nethttp_server_listen_and_serve_tls,
  nethttp_serve, nethttp_serve_tls, nethttp_listen_and_serve_tls, nethttp_server_close,
  nethttp_server_shutdown, nethttp_server_register_on_shutdown,
  nethttp_server_set_keep_alives_enabled, nethttp_default_transport,
  nethttp_transport_has_tls_dialer, nethttp_eof_error, nethttp_new_default_handler

### Behavioral simplifications and boundaries

- **Method/status/version.** `valid_method` is modeled over byte codes; no
  locale/Unicode case behavior is involved. `parse_http_version` models the
  source exact-byte branches, including accepting any single digits; error
  results are `(0,0,false)` only. `status_code_text` and `status_line_parse`
  model error messages as `Str` (`ErrorKind` and runtime error identity not
  modeled); `status_text` transcribes all source branches, and unknown codes
  fall back to `[]`. `writer_status_line` uses `Nat` status codes; negative
  source integers (not produced by normal response writing) are not modeled.
- **Routes/host/specificity.** `split_route_pattern` assumes the source
  `strings.find`/slice behavior on normal byte strings; the model returns
  `([],[],[47])` for empty pattern whereas the source indexes
  `pattern_path[length-1]` in `match_route_path`/`route_specificity` (empty
  route paths are rejected by `mux_handle`, so that runtime edge is not
  modeled). `joinSegments` requires a nonnegative `Nat` start; negative start
  values are not modeled. `matchRoutePath` models `{name}`/`{name...}` using
  the runtime single-brace spelling (source `{{`/`}}` escapes), trailing slash
  acceptance, and empty-name skipping; nested braces beyond the first `}`,
  malformed patterns and runtime slice panics are not modeled.
  `routeSpecificity` skips to the first `}` after `{` without escape parsing;
  its fuel is `path.length + 1`, and no completeness/optimality of scores
  beyond the proved lower bound/examples is claimed. `requestHostOnly` models
  only `HostReq` (`host`, `urlHost`, `urlPort`) with nonnegative port;
  `routeHostMatches` uses ASCII lower-case and colon scan, not DNS/IDNA.
- **Bytes/headers.** `bytes_match`/`bytes_match_ci` use `List Nat` bytes and
  `Nat` offsets; negative offsets or byte buffers with values ≥ 256 are not
  modeled. `headerTokenPresent` models `http.headers_get_all` as lower-case
  name filtering and `trimAscii` trims only ASCII `TAB/LF/CR/SPACE`; source
  `strings.trim` may trim additional Unicode whitespace. Header storage order
  is preserved by the pair-list model.
- **Cookies.** `cookieQuoteValue`/`cookieUnquoteValue` operate on byte-code
  lists; source uses X `string` character codes, and the model's printable
  roundtrip theorem is proved only for values in 32..126 (values containing
  control/high bytes that are dropped while quoting are not given a general
  roundtrip law). `cookieString` models the serialization fields and
  order/sign branches; `cookie_parse_cookie`, `cookie_parse_set_cookie`,
  `cookie_valid`, `cookie_new` and jar conversions are not modeled. Positive
  `Max-Age` rendering uses decimal `natStr` for nonnegative `Int`.
- **Query/path/target/formatting.** `queryValuesAppend` models only ordered
  pair-list concatenation (not `http.query_parse` or form decoding).
  `pathValueSet` models first-match replacement/append; duplicate-name
  behavior after the first match follows source loop semantics. `UrlParts`
  abstracts URL parsing/escaping (`neturl.escaped_path`, `escaped_fragment`
  are fields); no URL parser correctness is claimed. `htmlEscapeAttr` proofs
  cover examples and a length lower bound, not injectivity or absence of raw
  `&<>"'` in all outputs. `hexLower` models nonnegative `Nat` inputs with
  fuel `n + 1`; negative integers are not modeled. `chunkHeader` models only
  the chunk-size line header; full chunked body framing/scanning is covered
  separately by `StdlibHTTP2`. `redirectMethod` models ASCII upper-casing and
  the 301/302/303 rule only; redirect location/body handling is outside this
  file. `noProxyMatches` models only the host-matching predicate; environment
  lookup (`HTTP_PROXY`, `NO_PROXY`), proxy URL parsing and transport dialing
  are not modeled.
- **Out of scope/full-stack functions.** The 459 unmodeled functions above
  include all request/response stream parsing and serialization, client,
  transport, connection pools, TLS/dial/proxy plumbing, HTTP/2 client/server
  session machinery and HPACK (partially covered in `StdlibHTTP2`), SSE,
  multipart/form parsing, filesystem serving and range/content serving,
  middleware (`StripPrefix`, timeout, max-bytes, semicolon), CORS origin
  normalization/path globbing, cookie parsing/validation/Set-Cookie parse,
  MIME/content sniffing, time formatting/parsing, server listen/shutdown,
  static directory listing/sorting, and error constructors. No concurrency,
  mutable aliasing, socket/OS effects or WebAssembly/native runtime behavior
  is modeled in this file.
