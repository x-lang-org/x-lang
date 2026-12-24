# Proof Ledger: StdlibHTTPSmallMore

**File:** `formal/XDesign/StdlibHTTPSmallMore.lean`
**Namespace:** `XDesign.Stdlib.HTTPSmallMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibHTTPSmallMore.lean
```
**Check result:** exit 0, no errors, no warnings. The file is standalone
(`import Init` only); `formal/XDesign.lean`, README and existing files were not
modified.
**Checks:** 45 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or
`native_decide`; no `List.set` or `split_ifs`. `#print axioms` on
`httptestWrites_bodySequence`, `profileDescription_contracts`,
`cgiRequestFromMap_includedProto`, `composeTrace_assoc`,
`nethttptestRemoveHandle_laws` (plus `parseCgiHeaders_statusAndErrors` and
`percentDecode_hex`) reports only subsets of
`[propext, Classical.choice, Quot.sound]`. A temporary full sweep over all 45
theorems (deleted after checking) gave: 1 no axioms (`composeHook_laws`),
16 only `[propext]`, 1 `[propext, Quot.sound]`, 27
`[propext, Classical.choice, Quot.sound]`; no `sorryAx` and no user axioms.

## Existing coverage check

- `formal/ProofLedgerHTTP2.md` / `StdlibHTTP2.lean` cover `nethttp.x` HPACK
  integers/Huffman/dynamic table, HTTP/2 flow control and multiplexing,
  HTTP/1.1 chunked framing/pipelining and HEADERS/CONTINUATION reassembly; it
  does not model `httptest`, `httppprof`, `nethttptest`, `cgi` or `httptrace`
  (the ledger mentions `nethttptest` only as an untested server scenario in the
  source notes).
- `formal/ProofLedgerNet2.md` / `ProofLedgerNet2b.md` cover `multipart`,
  `qprint`, `html`, `guuid`, `cookiejar`, `textproto`, `websocket`, `mail`,
  `neturl`, `netdns`, `gurlx`, `mime`; none of the five modules here.
- `formal/ProofLedgerExtMop.md` contains small earlier slices: `cgi.x` (6
  theorems: upper-underscore length/examples, env-add length, host/port
  examples), `httppprof.x` (7: hex/escape/parse-seconds/description examples),
  `httptest.x` (8: recorder new/header/write/flush basics), `httptrace.x` (8:
  abstract callback/put-id skeleton) and `nethttptest.x` (3: socket-text
  examples). This file deepens those contracts in a separate namespace and has
  **no exact theorem-name overlap** with any existing `Stdlib*.lean` theorem
  (checked across `formal/XDesign/*.lean`); definitions such as
  `profileDescription`, `parseCgiHeaders`, `cgiRequestFromMap` and the
  trace-registry laws are new here.

## Source under proof

- `stdlib/ext/http/httptest.x` (module `httptest`, 74 lines): recorder record
  (15-22), `httptest_new_recorder` (24-26), `httptest_recorder_header`
  (28-31), `httptest_recorder_write_header` (33-37), `httptest_recorder_write`
  (39-45), `httptest_recorder_write_string` (47-53),
  `httptest_recorder_flush` (55-60), `httptest_recorder_result` (62-64),
  `httptest_new_request` (66-74); `http_reason_phrase` in `http.x` (904-922).
- `stdlib/ext/http/httppprof.x` (module `httppprof`, 393 lines):
  `httppprof_html_escape` (27-33), `httppprof_query_value` (35-59),
  `neturl_unescape_helper` (61-63), `strings_percent_decode_helper` (65-89),
  `httppprof_hex` (91-96), `httppprof_parse_seconds` (120-130), profile/trace
  sleep-cap construction in `httppprof_profile` (137-151) and
  `httppprof_trace` (177-187), `httppprof_symbol` (192-230),
  `httppprof_profile_description` (232-244).
- `stdlib/ext/http/cgi.x` (module `cgi`, 741 lines):
  `cgi_upper_underscore` (79-95), `cgi_env_add` (97-99),
  `cgi_remove_leading_duplicates` (101-126), `HTTP_*` header grouping in
  `cgi_build_env` (218-243), `cgi_parse_response_headers` (289-370),
  `cgi_request_from_map_params` (540-647), `cgi_environment_map` (653-675).
- `stdlib/ext/http/httptrace.x` (module `httptrace`, 458 lines):
  `HttptraceClientTrace` (40-57), `HttptraceRegistry` and constants (59-65),
  `httptrace_new_client_trace` (67-85), `httptrace_registry_put` (87-92),
  `httptrace_register` (94-96), `httptrace_lookup` (98-103),
  `httptrace_compose` (105-315), `httptrace_with_client_trace` /
  `httptrace_context_client_trace` (317-341), hook helpers (345-458).
- `stdlib/ext/http/nethttptest.x` (module `nethttptest`, 358 lines):
  `nethttptest_socket_text` (55-61), non-concurrent handle cleanup inside
  `nethttptest_server_accept_loop` (134-144),
  `nethttptest_server_start_common` (156-245), `nethttptest_server_close`
  (319-330) and the related close/client/certificate helpers (332-354).

## Model conventions and assumptions

- **Shared.** `Str := List Nat` of byte/character codes. `strLit` renders
  fixed diagnostic/description constants; byte-level comparisons and concrete
  examples use explicit numeric lists or `decide` (not `native_decide`).
  `Option` abstracts `Result` where only success/failure matters; `Except` is
  used with small error inductives (`CgiParseError`, `CgiReqError`) for
  parser/request outcomes. Fatal runtime errors, error messages and error
  kinds are not modelled.
- **httptest.** `HttptestRecorder` mirrors the record fields (`code = 200`,
  empty headers/body, flags false, `headerCalls = 0`). `httptestHeader` returns
  `(updated recorder, headers)` for the mutating header accessor. Write and
  write-string append a `Str` directly to `body` (the `Bytes`/UTF-8 conversion
  in `bytes.append_*` is abstracted to list append) and return the byte/text
  length. `reasonPhrase` transcribes `http_reason_phrase`. `httptestNewRequest`
  abstracts `http.parse_url` to `parseUrl : Str -> Option Str`; `none` models
  any URL-parse error being propagated unchanged, and a successful result has
  the source's method, parsed URL, empty headers and body.
- **httppprof.** `hexVal` maps `httppprof_hex`'s `-1` sentinel to `none`.
  `percentDecode` is total (the source decode helper always returns
  `Result.ok`): `+` becomes space, well-formed `%HH` consumes three bytes into
  one, malformed or short `%` stays literal and advances one byte.
  `splitAmp` models `strings.split(query, "&")` including `"" -> [""]`.
  `queryValueAux`/`queryValue` scan parts left-to-right, split at the first
  `=`, compare the key by exact bytes, return the decoded value on first match
  (or `""` for a bare `name` flag), and `""` when missing. `parseSeconds`
  treats `parse.integer` as an abstract `parseInt : Str -> Option Int`; empty
  text wins first, then positive results are kept, non-positive/error results
  fall back. `pprofSleepNs` is `min (seconds * 1000000000) 1000000000` on
  `Nat`, matching the positive-seconds integer profile/trace cap; float trace
  conversion is outside it. `profileDescription` pattern-matches the ten exact
  byte names and returns the corresponding `strLit` constants, otherwise `""`.
  `trimWs` mirrors `strings.trim` via the byte codes of `strings_is_space`
  (`trimLeftWs` then `trimRightWs`). `stripHexPrefix` drops `0x`/`0X`;
  `symbolLine` models one `httppprof_symbol` word (trim, skip empty, strip
  prefix, abstract `parseHex` for `parse.integer(..., 16, false)` and
  `hexLower` for `nethttp.hex_lower`, skip zero/error, otherwise
  `0x<hex> x.runtime\n`).
- **cgi.** `upperByte` and `cgiUpperUnderscore` map each byte; `envHeaders`
  is a `foldl` model of the `cgi_build_env` header-grouping loop: uppercase
  ASCII, `-`/`=` to `_`, skip key `PROXY`, prefix `HTTP_`, join duplicates
  with `", "` except `COOKIE` with `"; "`, first-occurrence order. Fixed CGI
  variables, TLS/port/remote-address splitting, `neturl.request_uri`, OS
  environment and the process launch in `cgi_build_env` are abstract or
  unmodelled. `envKeyPrefix` includes the first `=` in the prefix;
  `stripDups` models `cgi_remove_leading_duplicates` (drop an item when a
  later item starts with the same prefix; items without `=` are kept).
  `splitLf`/`stripCr` model the LF search and CR removal (CR is removed only
  on LF-terminated lines). `trimWs`, `validToken`, `validHeaderValue` mirror
  `strings.trim`, `http_valid_token` and `http_valid_header_value` byte
  predicates. `parseStatus` uses a canonical three-digit non-negative parser
  for `parse.integer` on the first three value bytes; `Status:` names are
  compared ASCII-case-insensitively. The scanner is fuel-indexed with
  `fuel = data.length + 1` and stores `bodyOffset` initially at `total`,
  updating it at the blank line, exactly like the source. `CgiEnv` abstracts
  the map to a `lookup` function plus a `keys` iteration list; `cgiReqDeps`
  abstracts `nethttp.parse_http_version`, `parse.integer`, URL parsing and
  `net.join_host_port`. `cgiEnvHeaderName` implements the `HTTP_*` child
  header transformation (`HTTP_HOST` excluded, prefix dropped, `_` to `-`),
  `uriFromEnv` the `REQUEST_URI`/`SCRIPT_NAME+PATH_INFO+?QUERY_STRING`
  fallback, and `isHttpsOn` the `on`/`ON`/`1` truth test.
- **httptrace.** A hook is `Hook := Option (List Nat)`, where the list records
  hook events in invocation order. `composeHook new old` preserves unset
  sides, and when both are set concatenates `new ++ old` (new-trace callback
  runs before old-trace callback); this abstracts closure identity/function
  equality while preserving presence and ordering. `Trace` has all 16 fields
  of `HttptraceClientTrace`; `composeTrace` applies `composeHook` pointwise.
  `TraceRegistry` models the map as an association list with `nextId`;
  `traceRegistryPut` prepends `(nextId, trace)` and increments `nextId`;
  `traceRegistryLookup` scans the list. Actual registry mutation, context
  values and callback argument construction in the 16 hook helpers are
  abstracted away.
- **nethttptest.** `socketText` models `nethttptest_socket_text` with abstract
  `portText` for `string(port)`: IPv6 hosts are bracketed then `:port`.
  `NethttptestState` keeps the observable lifecycle fields
  (`listener`, `port`, `started`, `closed`, `url`, `concurrent`,
  `connections`, `handles`). `serverStartCommon` is a no-op when started or
  closed, otherwise sets `started`, builds `http://`/`https://` + address text
  and updates `concurrent` (`if state.concurrent then true else spawnOk`);
  listener creation, TLS config, transport setup and accept-loop spawning are
  abstract. `serverClose` sets `closed` once. `removeHandle` filters out every
  occurrence of the closed connection handle, mirroring the non-concurrent
  cleanup loop.

## Theorem list (45)

**httptest.x (9):** `httptestResult_fields`,
`httptestResult_afterWriteHeader`, `httptestWrite_autoStatus`,
`httptestWrite_preservesCustomStatus`,
`httptestWriteString_preservesCustomStatus`, `httptestFlush_idempotent`,
`httptestWrites_bodySequence`, `httptestNewRequest_failure`,
`httptestNewRequest_success`.

**httppprof.x (14):** `percentDecode_plus`, `percentDecode_hex`,
`percentDecode_malformed`, `hexVal_lt_sixteen`, `htmlEscape_append`,
`htmlEscape_length_bounds`, `queryValueAux_rules`, `queryValue_examples`,
`parseSeconds_contracts`, `pprofSleepNs_laws`, `profileDescription_contracts`,
`stripHexPrefix_laws`, `symbolLine_active`, `symbolLine_silent`.

**cgi.x (14):** `cgiUpperUnderscore_idempotent`,
`cgiUpperUnderscore_invariants`, `envHeaders_single`, `envHeaders_proxySkipped`,
`envHeaders_duplicate`, `stripDups_pairDuplicate`, `stripDups_length_le`,
`parseCgiHeaders_blankFirst`, `parseCgiHeaders_normal`,
`parseCgiHeaders_statusAndErrors`, `cgiEnvHeaderName_laws`,
`uriFromEnv_laws`, `cgiRequestFromMap_errorCases`,
`cgiRequestFromMap_includedProto`.

**httptrace.x (5):** `composeHook_laws`, `composeHook_assoc`,
`composeTrace_identity`, `composeTrace_assoc`, `traceRegistryPut_laws`.

**nethttptest.x (3):** `nethttptestSocketText_laws`,
`nethttptestServer_lifecycle`, `nethttptestRemoveHandle_laws`.

## Key laws

- **httptest recorder result and writes:** `httptestResult_fields` gives all
  result projections including `reason = reasonPhrase code`;
  `httptestResult_afterWriteHeader` pins a fresh recorder's first 404 to
  status 404 / reason `"Not Found"`. `httptestWrite_autoStatus` (not yet
  written header: status becomes 200, header written, body appended, return
  `data.length`) and
  `httptestWrite_preservesCustomStatus` / `httptestWriteString_preservesCustomStatus`
  (custom status/header flag preserved, body appended, return length) split
  the two recorder branches. `httptestWrites_bodySequence` shows two writes
  always yield `r.body ++ (d1 ++ d2)`, `wroteHeader = true`, second return
  `d2.length`. `httptestFlush_idempotent` and the two `NewRequest` laws
  (parse failure -> `none`, parse success -> exact method/url/empty headers/body)
  complete the module contracts.
- **pprof query/escape/decode:** `percentDecode_plus` (`+` -> space),
  `percentDecode_hex` (well-formed `%HH` -> `a*16+b` and continuation),
  `percentDecode_malformed` (bad high nibble stays literal; trailing `%` and
  `%A` remain literal), `hexVal_lt_sixteen` (valid nibbles are `< 16`).
  `htmlEscape_append` is a homomorphism over append and
  `htmlEscape_length_bounds` bounds output length between `length` and
  `6 * length`. `queryValueAux_rules` states the first-`=` key match returns
  the decoded suffix (later parts ignored) and a bare exact name returns `""`;
  `queryValue_examples` checks first-match-wins, plus and `%2B` decoding,
  prefix-miss (`sec` vs `seconds`) and bare flag cases.
  `parseSeconds_contracts` covers default on empty/error/non-positive and
  positive pass-through; `pprofSleepNs_laws` gives the `1e9` cap both as an
  upper bound and as exact min branches; `profileDescription_contracts` maps
  all ten profile names to their descriptions and unknown names to `""`;
  `stripHexPrefix_laws` strips `0x`/`0X` and never lengthens;
  `symbolLine_active` builds the exact `0x<hex> x.runtime\n` line for a
  non-zero parsed address and `symbolLine_silent` returns `[]` for empty,
  zero-address and parse-failure cases.
- **CGI normalization and duplicate removal:**
  `cgiUpperUnderscore_idempotent` and
  `cgiUpperUnderscore_invariants` (length-preserving; output has no lowercase
  ASCII `97..122`). `envHeaders_single` / `envHeaders_proxySkipped` /
  `envHeaders_duplicate` establish `PROXY` dropping, `HTTP_` prefixing,
  first-occurrence order and the `", "` vs `"; "` (Cookie) duplicate join
  rule. `stripDups_pairDuplicate` keeps only the later item when a later item
  shares the `KEY=` prefix; `stripDups_length_le` bounds output length by
  input length.
- **CGI response headers:** `parseCgiHeaders_blankFirst` shows a leading LF
  terminates headers with `sawBlank = true`, `bodyOffset = 1`, zero counts;
  `parseCgiHeaders_normal` checks CRLF splitting, OWS trimming of values,
  ordered header append and exact `bodyOffset` (header + blank prefix length);
  `parseCgiHeaders_statusAndErrors` checks `Status: 201 Created` with a
  following header, short status -> `bogusStatusShort`, and an invalid header
  value byte (127) -> `invalidHeader`.
- **CGI child request helpers:** `cgiEnvHeaderName_laws` fixes `HTTP_HOST`
  exclusion, `HTTP_X_FORWARDED_FOR -> X-FORWARDED-FOR`, and the general `none`
  characterization. `uriFromEnv_laws` gives `REQUEST_URI` precedence and the
  `SCRIPT_NAME ++ PATH_INFO ++ "?" ++ QUERY_STRING` fallback with/without
  query. `cgiRequestFromMap_errorCases` proves missing method -> `noMethod`
  and nonempty method with `INCLUDED` protocol + unparsable nonempty content
  length -> `badContentLength`. `cgiRequestFromMap_includedProto` shows an
  `INCLUDED` protocol request yields `(major, minor) = (1, 0)`, `close = true`,
  `uriText` from `REQUEST_URI`, empty headers/body, TLS false for empty
  `HTTPS`, remote address `joinHostPort [] 0`, and the parsed URL; the proto
  version is `1.0` regardless of the abstract parser.
- **httptrace hook composition and registry:** `composeHook_laws` gives
  left/right identity for unset hooks and `some n ++ some o` event order;
  `composeHook_assoc` and `composeTrace_assoc` show pointwise composition is
  associative; `composeTrace_identity` shows `emptyTrace` is a two-sided
  identity on all 16 hooks. `traceRegistryPut_laws` states the returned id is
  the old `nextId`, `nextId` increments, lookup of the new id returns the
  inserted trace, and lookups of other ids are unchanged.
- **nethttptest socket/state/cleanup:** `nethttptestSocketText_laws` pins
  IPv4/IPv6 formats and IPv6 length `host + port + 3`.
  `nethttptestServer_lifecycle` proves started/closed guard no-op, fresh-state
  `started = true` and `http://`/`https://` URLs, and close idempotence with
  `closed = true`. `nethttptestRemoveHandle_laws` proves cleanup never grows
  the handle list, removes the target handle, and only retains handles that
  were already present.

## Gaps / simplifications (honest)

- **httptest.** `httptest_recorder_header` is modelled (`httptestHeader`) but
  has no dedicated theorem here (the earlier `StdlibExtMop` ledger covers the
  header-call increment); its interaction with result snapshots is not
  proved. `http.parse_url` and reason-phrase lookup are abstract/transcribed;
  real URL validation, `HttpResponse`/`HttpRequest` construction, body type
  conversions, trailers and concurrent recorder use (`httptest.ResponseRecorder`
  concurrency) are unmodelled.
- **httppprof.** `parse.integer` / `parse.float` are abstract (only
  `parseInt : Str -> Option Int` branch laws are proved), so concrete decimal
  overflow/sign behavior is not verified. The `httppprof_query_value`
  "return raw value when decode errors" branch is dead in the current source
  because `strings_percent_decode_helper` never returns an error; the total
  model therefore omits that branch. `httppprof_profile`, `httppprof_trace`,
  `httppprof_index`, `httppprof_serve_named_profile` and `httppprof_handler`
  HTTP serving, `rpprof`/`rtrace` encoding, HTML template rendering, sorting,
  query error statuses, `num_symbols` header/splitting of the full symbol
  input, `nethttp.hex_lower` formatting and `strings.trim` Unicode scalar
  beyond the byte table are not proved. `symbolLine_silent` states empty/zero/
  parse-failure cases (whitespace-only input reduces to empty by the modeled
  trim but is not a separate theorem).
- **cgi.** `cgi_build_env` fixed variables, `net.split_host_port`,
  `neturl.request_uri`, OS environment inheritance/default PATH, TLS state,
  URL resolution in `cgi_handler_serve_http`, `cgi_handle_internal_redirect`,
  child process stdin/cwd/run/restore-env and writer output are unmodelled.
  `cgi_remove_leading_duplicates` has the pair-duplicate and length bound laws
  but not a general no-remaining-prefix-duplicate invariant. Response header
  parsing models ASCII bytes only: `bytes.to_string` UTF-8 validation,
  exact error message strings, `http.headers_add` internal validation beyond
  our predicates, and `parse.integer`'s full signed/overflow behavior are
  abstracted (`parseStatus` accepts exactly three ASCII digits); header names
  failing `valid_token` are skipped while still counted, matching the source
  branch. `cgi_request_from_map` models map lookup as a function plus key list
  (map duplicate/order semantics beyond the list order and `http.headers_add`
  valid-token filtering are simplified); invalid protocol and URL-parse error
  branches, header population with non-empty keys, `CONTENT_TYPE`/`HTTPS`
  header effects and `net.join_host_port` formatting are not separately
  proved. `cgi_request` stdin reading, `cgi_serve` output framing and
  `cgi_environment_map` are unmodelled. `cgi_trailing_port` /
  `cgi_host_without_port` are already covered by the earlier `StdlibExtMop`
  examples and are not repeated here except through the env-build gap.
- **httptrace.** Hook identity/function equality and actual callback
  invocation semantics are represented by event lists, not Lean function
  equality; argument payloads (DNS/conn/TLS/header/error records) and their
  construction helpers are not modelled. `httptrace_with_client_trace` context
  installation/retrieval, the global `HTTPTRACE_REGISTRY` initial state and
  concurrent registry mutation, `httptrace_new_client_trace` field reset laws,
  and the 16 hook wrappers' no-op-on-`none`/dispatch behavior are left to
  source review/regression tests.
- **nethttptest.** Only `socket_text`, the start/close guard + URL/scheme +
  close-idempotence slice and the non-concurrent handle cleanup are proved.
  Listener creation/port allocation, `nethttptest_empty_client`,
  `new_unstarted_server`, TLS server/key loading and certificates, HTTP/2
  protocol wiring, accept loop concurrency/connection counters, request copy
  default remote address (`"127.0.0.1:1234"`), response writer round trip,
  server client/certificate accessors and `new_request_with_context` are
  unmodelled. `serverStartCommon` models the concurrent flag update but the
  lifecycle theorem does not assert it, and `socketText` takes formatted port
  text rather than formatting `Nat` port digits.
- **General.** Runtime primitives, FFI/C runtime implementations, threads,
  concurrency, allocation/GC, I/O errors and process termination are outside
  these pure models. The file is not imported into `formal/XDesign.lean` as
  requested; the standalone check command above is authoritative.
