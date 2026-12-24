# Proof Ledger: StdlibNetHTTPMoreF

**File:** `formal/XDesign/StdlibNetHTTPMoreF.lean`
**Namespace:** `XDesign.Stdlib.NetHTTPMoreF`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNetHTTPMoreF.lean
```
**Check result:** exit 0, no errors, no warnings (zero diagnostics, empty stderr/stdout capture). The file is standalone (`import Init` only); `formal/XDesign.lean`, README and all existing files/docs were not modified.
**Checks:** 49 `theorem` declarations (49 `grep -c theorem` lines as well); no `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`, `if_pos` or `if_neg` uses in code. File is UTF-8 without BOM, LF line endings (0 CRLF bytes), trailing newline, 1996 lines. All 49 theorem names are distinct from every existing `formal/XDesign/*.lean` theorem name. Proofs use structural induction, `by_cases` with `ite_eq_left` / `ite_eq_right`, `omega`, and kernel `decide` for small literal header-name inequalities (never `native_decide`).

**Axiom check:** a temporary copy appended `#print axioms` for all **49** fully qualified theorem names and was checked with Lean 4.37.1 (exit 0; the temporary copy lives outside the repository under `C:/Users/ixion/workspace/tmp/nethttpF/` and is not part of the deliverable). Results: no `sorryAx`, no user axioms. Axiom-set distribution across all 49 theorems:

| Axiom set | Count |
| --- | ---: |
| `[propext, Classical.choice, Quot.sound]` | 42 |
| `[propext, Classical.choice]` | 6 |
| `[]` (no axioms) | 1 |

Representative `#print axioms` checks (5; all subsets of `[propext, Classical.choice, Quot.sound]`):
- `XDesign.Stdlib.NetHTTPMoreF.nethttp_serializeRequest_output_laws` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreF.nethttp_writerHeaders_date_laws` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreF.nethttp_parseTimeWith_fallback` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreF.nethttp_tryRfc1123_success` —
  `[propext, Classical.choice]`
- `XDesign.Stdlib.NetHTTPMoreF.nethttp_queryFirstWith_laws` — `[]`
  (does not depend on any axioms)

## Relation to existing ledgers (overlap avoidance)

The existing ledgers cover substantial parts of `nethttp.x` and its sibling HTTP modules. This file deliberately targets additional pure helper families not given contracts there; no exact theorem name overlaps any existing `formal/XDesign/*.lean` theorem, and no earlier contract is repeated.

- `ProofLedgerNetHTTPMoreC.md` / `StdlibNetHTTPMoreC.lean` cover method/version/status helpers, ServeMux patterns/matching/specificity/host matching, cookie quoting/unquoting and `Set-Cookie` serialization, header token lookup, query append/path values, request target path, HTML escaping, hex/chunk header, redirect method and NO_PROXY matching. **Here** request serialization takes `valid_method`, `target` and `header_token_present` as boundary callbacks rather than re-proving them; `cookie_quote_value` is an abstract `quote` parameter in add-cookie; `query_values_append` is modeled only as pair-list concatenation inside form parsing. No MoreC theorem is restated.
- `ProofLedgerNetHTTPMoreD.md` / `StdlibNetHTTPMoreD.lean` cover cookie parsing/validation/tolerant parsing, Set-Cookie attribute folding, cookie-jar conversion, multipart boundary extraction, MIME-by-extension, content sniffing, inline range/conditional handling, host-port/listen-address splitting, HTTP/2 session key, CORS bypass glob, HTTP date formatting helpers (`nethttp_format_time`, `nethttp_month_number`, `nethttp_parse_clock_token`), protocol/client/server state and writer finish action. **Here** `parseTimeWith` composes `monthNumber` and `parseClock` as abstract parameters (no new contract on `nethttp_month_number` / `nethttp_parse_clock_token`); `requestCookiesWith` takes `parse_cookie_header_tolerant` as an abstract line parser; `writerHeaderModel` models header preparation decisions, distinct from `writerFinishAction`. `nethttp_parse_time` itself was not modeled in MoreD and is modeled here.
- `ProofLedgerNetHTTPMoreE.md` / `StdlibNetHTTPMoreE.lean` cover SSE event formatting, header-end/CRLF byte scanning, bodyless-response predicate, directory-entry sort, CORS protection logic, request-target and Basic-authorization helpers, filesystem name cleaning, protocol config rendering and TLS dialer detection. **Here** `serializeRequestWith` takes `request_target` as an abstract callback; `writerBodyAllowed` is a local boundary mirror of `nethttp_status_allows_body` (already covered by MoreC/MoreE) used only for writer decision laws; `serializeResponseWith` HTTP/1.0 status rewrite, request header preparation/output, writer header block decisions, date parsing, form parsing and request-cookie helpers are disjoint.
- `ProofLedgerHTTP2.md` / `StdlibHTTP2.lean` cover HPACK/HTTP2 framing, flow control, muxing and chunked scanning `scanChunks`, plus parser-side `statusBodyless` / `statusIsInterim`. No HTTP/2 or chunk-scanner function is re-modeled here; the writer header decisions and HTTP/1.0 response rewrite are net/http-local.
- `ProofLedgerHTTPMoreC.md` / `StdlibHTTPMoreC.lean` cover `http.x` token/header-value helpers, header-list algebra, port/chunk/content-length parsers, body framing, and pure slices of `httputil`, `textproto`, `rpc`, `mail`, `multipart`, `websocket`. **Here** the local `Hdrs` algebra models mutable `http.headers_*` calls for net/http contracts (value-level laws only), without claiming a new `http.x` contract; `http.validate_outgoing_headers`, `http.query_parse`, `http.query_get_all` and `http.serialize_response` are abstract boundaries.
- `ProofLedgerHTTPSmallMore.md` covers `httptest`, `httppprof`, `cgi`, `httptrace`, `nethttptest`, percent-encoding/query-value helpers and `http_reason_phrase`; none of its source functions or theorem names are used.
- `ProofLedgerHTTPPlatformMore.md` covers `http.x` canonical header keys/`query_set`/`join_path`/host header, `httputil` host/hop-header/chunked writer, `neturl`, `netfinal`, `exec` and `timex`. Here `neturl`, `http.headers_*`, `http.query_parse` and `http.canonical_header_key` are boundary operations; no neturl/http.x theorem is claimed.
- `ProofLedgerNet2.md` / `ProofLedgerNet2b.md` cover `html`, `qprint`, `multipart`, `cookiejar`, `mail`, `mime`, `textproto`, `websocket` and `neturl` parsers/escapers. Here `requestCookiesWith` / `requestCookieWith` / `requestCookiesNamedWith` / `requestAddCookieWith` are net/http-local request extraction/filtering/append layers over an abstract line parser; no `cookiejar` or `neturl` contract is repeated.
- `ProofLedgerExtMop.md` and `ProofLedgerTimeNetTextMore.md` cover earlier sweeps (including other `jsonrpc`/`rpc`/time/text helpers) and contain no contract for the functions modeled here.

## Source under proof

All paths are relative to the repository root. `stdlib/ext/http/nethttp.x` declares **489** top-level `function` declarations (verified by `grep -c '^function ' stdlib/ext/http/nethttp.x`). This file gives new contracts for **11** top-level functions (some as branch/decision models rather than full serialization semantics) and uses **8** already-covered functions only as boundary semantics; **478** top-level functions of `nethttp.x` remain without a contract in this file (some are covered by earlier ledgers as noted above).

| Source file (lines) | Functions / inline logic modeled here |
| --- | --- |
| `stdlib/ext/http/nethttp.x` | `nethttp_serialize_request` (2045-2112): invalid-method guard 2046-2048, Host derivation/set 2049-2063, bodyless/Content-Length guard 2064-2073, Connection negotiation 2074-2084, header validation boundary 2085-2089, protocol default and request framing/header/body concatenation 2090-2111; `nethttp_serialize_response` (2243-2264): to-HTTP/serialize boundary 2244-2245, HTTP/1.0 status-line rewrite 2246-2261, error propagation 2262; `nethttp_writer_header_bytes` (1093-1153): Date default 1094-1100, body-allowed/chunked framing and Content-Length selection 1101-1124, Connection close/keep-alive 1125-1139, status-line + header block rendering 1140-1152; `nethttp_parse_time` (1357-1467): trimmed input and RFC 1123 comma branch 1358-1397, RFC 850 dash/two-digit-year branch 1398-1435, ANSIC five-token branch 1436-1465, invalid-time fallback 1466; `nethttp_parse_form_body` (1680-1696); `nethttp_request_parse_form` (1698-1724); `nethttp_query_first` (1726-1730); `nethttp_request_cookies` (1881-1897); `nethttp_request_cookie` (1899-1909); `nethttp_request_cookies_named` (1911-1920); `nethttp_request_add_cookie` (1922-1934). |
| `stdlib/ext/http/nethttp.x` (boundary semantics only) | `nethttp_valid_method` (507-524, MoreC) supplied as `validMethod` callback; `nethttp_cookie_quote_value` (692-720, MoreC) supplied as `quote` callback; `nethttp_status_allows_body` (1087-1091, MoreC/MoreE) mirrored locally as `writerBodyAllowed` only for writer decisions; `nethttp_format_time` (1294-1314, MoreD) abstracted to supplied `dateValue`; `nethttp_month_number` (1316-1331, MoreD) and `nethttp_parse_clock_token` (1333-1355, MoreD) supplied as `monthNumber` / `parseClock` callbacks; `nethttp_parse_cookie_header_tolerant` (1853-1879, MoreD) supplied as `parseLine` callback; `nethttp_request_target` (2030-2043, MoreE) supplied as `target` callback; `nethttp_header_token_present` (5395-5411, MoreC) supplied as `tokPresent` callback. |
| `stdlib/ext/http/nethttp.x` (abstract library boundaries) | `http.headers_*` (`get`/`set`/`add`/`remove`/`has`/`clone`) modeled by local value-level `Hdrs` algebra; `http.validate_outgoing_headers`, `http.serialize_response`, `http.query_parse`, `http.query_get_all`, `bytes.to_string` / `bytes.from_string`, `time.now_utc`, `time.date`, `parse.integer`, `strings.trim`/`fields`/`split`/`starts_with`/`find` are abstract parameters/callbacks or local structural helpers. |
| `stdlib/ext/http/{http,httputil,textproto,rpc,mail,multipart,websocket,cgi,httptrace,httptest,nethttptest,httppprof}.x` | Scanned against existing ledgers; this file adds no contracts for these modules. No source function from those modules is re-proved here. |

## Model conventions and assumptions

- `Str := List Nat` of character/byte codes; `Bytes := List Nat`; `lit` converts fixed string literals via `String.toList`. `lowerStr`/`upperStr` affect ASCII letters only; `natStr` renders nonnegative `Nat`; `crlf := [13, 10]`; `findChar` returns the first offset of a target byte; `strPrefix` tests prefix equality. `Except Str α` models `Result<T, Error>` with diagnostic text; `Option` is used where only presence/absence matters. Source `integer` bounds/positions are folded to `Nat` where negative values do not arise, or `Int` where signed two-digit-year arithmetic matters.
- **Header algebra (`Hdrs`).** `Hdrs := List (Str × Str)`. `hNameEq` compares ASCII-lowercased names; `hGetAll` returns all values in list order, `hGetStr` the first value or empty, `hRemove` filters matching names, `hSet` replaces all matching pairs with one new pair (remove-then-append if absent), and `renderHeaders` emits `name ++ ": " ++ value ++ CRLF` for each pair plus no terminating blank line (callers append `CRLF`). This models the observable value-level behavior of `http.headers_get/set/add/remove/has/clone`: header storage/iteration order, duplicate add semantics, canonical key reordering and header-validation failure branches inside `http.headers_*` are abstracted (in writer decisions, `headers_add` is invoked only when the key is absent, so add and set coincide on the observed value; header operations are assumed to succeed). `tokPresent` is an uninterpreted predicate standing for MoreC's already-modeled `nethttp_header_token_present`.
- **Request serialization.** `SerReq` supplies `method`, `proto`, `host`, `urlHost`, `urlPort`, `body`, `headers`. `bodylessMethod` checks exact-case equality with `GET`, `HEAD`, `DELETE`, `CONNECT`, `OPTIONS` or `TRACE` (source does not uppercase here). `requestHostValue` mirrors the source order exactly: use `req.host` if nonempty, otherwise use `req.url.host` and append `":" ++ natStr port` iff `port > 0`; consequently an empty `urlHost` with `port > 0` yields `":port"` and sets a Host header (preserved as an explicit quirk law). `prepareHostHeaders` sets Host only when the derived value is nonempty. `needContentLength` is true unless the method is bodyless and the body is empty. Content-Length is added iff needed and neither `Content-Length` nor `Transfer-Encoding` is present, rendered as `natStr body.length`. Connection logic: if no `Connection` header exists and not (`keepAlive` and (`proto` empty or `"HTTP/1.1"`)), set `"close"` when `keepAlive` is false and `"keep-alive"` when true; existing Connection is untouched. `prepareRequestHeaders` composes Host, Content-Length and Connection stages in source order. `serializeRequestWith` takes abstract `validMethod`, `target`, and `validate` callbacks; invalid method yields exact `"net/http: invalid method"`, validation errors propagate, otherwise protocol defaults to `"HTTP/1.1"` and the result bytes are `method ++ SP ++ target ++ SP ++ proto ++ CRLF ++ renderHeaders hs ++ CRLF ++ body` (string-builder and bytes conversions modeled extensionally as list concatenation). The default `keep_alive = false` parameter is modeled as an explicit Bool argument.
- **Response serialization.** `serializeResponseWith` takes abstract `toText : Bytes → Except Str Str`, `fromText : Str → Bytes`, an already-serialized `Except Str Bytes` value, and `protoMajor`/`protoMinor`. It returns the serialization error unchanged; on `.ok data`, only when protocol is `(1, 0)`, `toText` succeeds with `text`, and `strPrefix "HTTP/1.1 " text = true` does it rewrite to `fromText ("HTTP/1.0 " ++ text.drop 9)`; non-HTTP/1.0 responses, non-prefixed text, decode errors and non-1.0 protocol versions all return `.ok data` unchanged. `nethttp_response_to_http`, `http.serialize_response`, UTF-8 text conversion and bytes round-tripping are boundary abstractions.
- **Writer header decisions.** `WriterState` carries `statusCode`, `headOnly`, `http10`, `flushed`, `closeAfter`, `body`, `header`. `writerBodyAllowed code` is the local mirror of `nethttp_status_allows_body` (`not (100 ≤ code < 200 or code = 204 or code = 304)`). Stage functions keep proofs compositional: `writerDateHeaders` inserts Date iff absent; `writerFramingHeaders` follows source branch order — bodyless removes `Transfer-Encoding` and `Content-Length`; otherwise chunked (`chunked && bodyAllowed && !headOnly`) sets `Transfer-Encoding: chunked` and removes `Content-Length`; otherwise `http10 && flushed` removes `Content-Length` (close-delimited); otherwise adds `Content-Length: natStr body.length` iff absent. `writerConnectionHeaders` sets `Connection: close` when `closeAfter` and the close token is absent, else sets `Connection: keep-alive` when `http10` and that token is absent, else preserves headers. `writerHeaderModel` returns `(finalHeaders, statusLineFor statusCode ++ renderHeaders finalHeaders ++ CRLF)` using abstract `dateValue` (standing for `nethttp_format_time(time.now_utc())`), `statusLineFor` (standing for `nethttp_writer_status_line`) and `tokPresent`. Header mutation failures and status-line formatting are abstracted; the model returns headers/bytes unconditionally. Body emission, writer `flushed`/`wrote_header` state updates and stream writes are outside the model.
- **Date parsing (`parseTimeWith`).** `trim`, `fields`, `splitDash`, `parseInt : Str → Option Int`, `monthNumber : Str → Nat`, `parseClock : Str → Option (Nat × Nat × Nat)` and `mkDate : Int → Nat → Int → Nat → Nat → Nat → Except Str DateTime` are abstract boundaries (the last stands for `time.date(year, month, day, hour, minute, second, 0, 0)`; `DateTime` is abstract `Nat`). `tryRfc1123` requires a comma via `findChar 44`, trims the suffix, requires at least 4 fields, parses days/year/clock and requires month > 0; `tryRfc850` requires at least 3 fields and a dash-split of `fields[1]` into exactly 3 parts, applies `adjustYear` (`< 100` then `≥ 69 → +1900`, else `+2000`; `≥ 100` unchanged), and parses clock from field 2; `tryAnsic` requires at least 5 fields and uses fields 1,2,3,4. Each attempt returns `Option (Except Str DateTime)`: parse failure, zero month or absent clock returns `none` (falling through to the next format), a successful date construction returns `some (.ok dt)`, and a date-construction error returns `some (.error e)` (committing to that error rather than falling through). `parseTimeWith` tries RFC 1123, then RFC 850, then ANSIC, then returns exact `"http: invalid Time header"`. Calendar/range validation, timezone names, parse overflow and `parse.integer` error text are outside the model.
- **Form and query helpers.** `QueryValues := List (Str × Str)`; `qvAppend` is list concatenation (modeling `nethttp_query_values_append` only as the append used by form parsing). `parseFormBodyWith` returns `.ok []` for an empty body, maps nonempty body decode failure to exact `"http: invalid form body"`, and otherwise passes decoded text to abstract `parseQuery`. `ReqFormState` carries `method`, `headers`, `urlQuery`, `body`, `form`, `postForm`, `formParsed`, `postFormParsed`. `formContentType` is `lowerStr (hGetStr headers "Content-Type")`. `parseRequestFormWith` returns the state unchanged when `formParsed = true` (preserving the source early-return quirk even if `postFormParsed` is false); otherwise URL-query parse errors propagate; for uppercase method `POST`/`PUT`/`PATCH` it lowercases Content-Type, treats empty or `application/x-www-form-urlencoded` prefix as form content, parses the body and propagates its error, otherwise post values stay empty; on success it sets `form = qvAppend query post`, `postForm = post`, both flags true. `queryFirstWith` uses an abstract `getAll` and returns the first value or empty.
- **Cookie request helpers.** `Cookie` records only `name` and `value`. `requestCookiesWith` folds header pairs selecting names whose ASCII lowercase equals `"cookie"` and concatenates `parseLine value` results in header order; `parseLine : Str → List Cookie` stands for MoreD's already-modeled `nethttp_parse_cookie_header_tolerant`. `findCookie` returns the first cookie with exact name equality; `requestCookieWith` returns `.ok c` or exact error `"http: named cookie not present"`. `namedCookies` / `requestCookiesNamedWith` filter by exact name preserving order; membership and append laws are proved. `requestAddCookieWith` takes `quote : Str → Str` standing for `nethttp_cookie_quote_value`; it forms `name ++ "=" ++ quote value`, reads existing `Cookie` via `hGetStr`, uses `existing ++ "; " ++ part` iff existing is nonempty, and returns `hSet hs "Cookie" value`; `hGetStr` after the set is proved for empty and nonempty existing cases.
- **Proof conventions:** no `List.set`, `split_ifs`, `if_pos`, `if_neg`, `native_decide`, custom `axiom`, `sorry` or `admit`. Branching uses `by_cases` plus `ite_eq_left` / `ite_eq_right`; arithmetic uses `omega`; header-name inequality facts use kernel `decide` on concrete literals; list/record equalities use structural definitions and `rfl`/rewrite chains.

## Theorem list (49)

**Shared header-list algebra helpers (8):** `moreF_hNameEq_true`,
`moreF_hNameEq_true_of_eq`, `moreF_hNameEq_false_of_false`,
`moreF_hNameEq_self`, `moreF_hGetAll_remove_laws`,
`moreF_hGetAll_set_laws`, `moreF_hGetStr_set_self`,
`moreF_hGetStr_remove_self`.

**Writer-stage preservation helpers (3):**
`moreF_writerDateHeaders_preserves_other`,
`moreF_writerFramingHeaders_preserves_date`,
`moreF_writerConnectionHeaders_preserves_other`.

**Request header preparation and serialization (5):**
`nethttp_requestHostHeader_laws`,
`nethttp_prepareRequestHeaders_contentLength_laws`,
`nethttp_prepareRequestHeaders_connection_laws`,
`nethttp_serializeRequest_invalidMethod`,
`nethttp_serializeRequest_output_laws`.

**Response serialization HTTP/1.0 rewrite (2):**
`nethttp_serializeResponse_http10_rewrite`,
`nethttp_serializeResponse_unchanged_laws`.

**Response writer header decisions (10):**
`nethttp_writerHeaders_date_laws`,
`nethttp_writerHeaders_bodyless_removesFraming`,
`nethttp_writerHeaders_chunked_setsTeRemovesCl`,
`nethttp_writerHeaders_headDisablesChunked`,
`nethttp_writerHeaders_http10FlushedRemovesCl`,
`nethttp_writerHeaders_contentLength_laws`,
`nethttp_writerHeaders_closeAfter_laws`,
`nethttp_writerHeaders_http10KeepAlive_laws`,
`nethttp_writerHeaders_http11PreservesConnection`,
`nethttp_writerHeaders_output_laws`.

**HTTP date parsing (11):**
`nethttp_adjustYear_laws`, `nethttp_tryRfc1123_success`,
`nethttp_tryRfc1123_dateError`, `nethttp_tryRfc850_success`,
`nethttp_tryRfc850_dateError`, `nethttp_tryAnsic_success`,
`nethttp_tryAnsic_dateError`, `nethttp_parseTimeWith_first`,
`nethttp_parseTimeWith_second`, `nethttp_parseTimeWith_third`,
`nethttp_parseTimeWith_fallback`.

**Form parsing and query-first helpers (6):**
`nethttp_parseFormBody_laws`, `nethttp_queryFirstWith_laws`,
`nethttp_requestParseForm_already`, `nethttp_requestParseForm_queryError`,
`nethttp_requestParseForm_postSkipped_laws`,
`nethttp_requestParseForm_postBody_laws`.

**Cookie request helpers (4):**
`nethttp_requestCookiesWith_laws`, `nethttp_requestCookieWith_laws`,
`nethttp_requestCookiesNamedWith_laws`, `nethttp_requestAddCookieWith_laws`.

## Key laws

- **Header-list algebra.** `moreF_hNameEq_true` characterizes ASCII-lowercase
  name equality; `moreF_hNameEq_false_of_false` propagates inequality through
  matching names; `moreF_hGetAll_remove_laws` proves removing a name yields no
  values for it and preserves all other names; `moreF_hGetAll_set_laws` proves
  setting a name yields exactly `[value]` and preserves all other names;
  `moreF_hGetStr_set_self` / `moreF_hGetStr_remove_self` give the corresponding
  first-value/empty laws used by writer and add-cookie proofs.
- **Request Host derivation and preparation.** `nethttp_requestHostHeader_laws`
  proves: nonempty `req.host` wins; empty `req.host` with `urlPort = 0` yields
  `urlHost`; empty `req.host` with `urlPort > 0` yields
  `urlHost ++ ":" ++ natStr urlPort` (including the empty-host `":port"` quirk);
  nonempty derived host sets `Host` to `[requestHostValue r]`; empty derived
  host leaves `Host` unchanged.
  `nethttp_prepareRequestHeaders_contentLength_laws` proves a bodyless method
  with empty body makes `needContentLength` false; need=false and existing
  nonempty `Content-Length` and nonempty `Transfer-Encoding` all leave headers
  unchanged; need=true with both headers absent adds `[natStr body.length]`.
  `nethttp_prepareRequestHeaders_connection_laws` proves existing nonempty
  `Connection` is preserved; with absent Connection and `keepAlive = false`,
  Connection becomes `["close"]`; with `keepAlive = true` and protocol empty or
  `"HTTP/1.1"`, headers are unchanged; with `keepAlive = true` and any other
  protocol, Connection becomes `["keep-alive"]` (matching the source's
  `if keep_alive then "keep-alive"` final assignment).
  `nethttp_serializeRequest_invalidMethod` returns the exact invalid-method
  error when `validMethod = false`.
  `nethttp_serializeRequest_output_laws` proves: on valid method and validation
  `.ok ()`, successful bytes equal
  `method ++ " " ++ target absoluteForm ++ " " ++ protoDefault ++ CRLF ++
  renderHeaders preparedHeaders ++ CRLF ++ body`, with `protoDefault` equal to
  `"HTTP/1.1"` when `req.proto` is empty and `req.proto` otherwise; validation
  `.error e` propagates exactly.
- **Response serialization.** `nethttp_serializeResponse_http10_rewrite`
  proves that serialization `.ok data`, protocol `(1, 0)`, successful
  `toText data = .ok text` and prefix `"HTTP/1.1 "` rewrite to
  `.ok (fromText ("HTTP/1.0 " ++ text.drop 9))`.
  `nethttp_serializeResponse_unchanged_laws` proves: serialization errors pass
  through; any non-`(1, 0)` protocol returns `.ok data`; `(1, 0)` with a
  non-matching prefix or a `toText` error returns `.ok data`.
- **Writer header decisions.** `nethttp_writerHeaders_date_laws` proves Date is
  inserted as `[dateValue]` when absent and preserved when present, including
  after framing and Connection stages (via the three preservation helpers).
  `nethttp_writerHeaders_bodyless_removesFraming` proves a false
  `writerBodyAllowed` removes both `Transfer-Encoding` and `Content-Length`
  from the final headers. `nethttp_writerHeaders_chunked_setsTeRemovesCl`
  proves body-allowed, non-HEAD chunked responses get
  `Transfer-Encoding = ["chunked"]` and no Content-Length.
  `nethttp_writerHeaders_headDisablesChunked` proves HEAD (with body allowed,
  not HTTP/1.0-flushed, and Content-Length initially absent) falls through to
  the default branch and gets `Content-Length = [natStr body.length]`.
  `nethttp_writerHeaders_http10FlushedRemovesCl` proves body-allowed,
  non-chunked HTTP/1.0 flushed responses remove Content-Length.
  `nethttp_writerHeaders_contentLength_laws` proves the default non-chunked,
  non-flushed branch adds `[natStr body.length]` when absent and preserves an
  existing list when present.
  `nethttp_writerHeaders_closeAfter_laws` proves `closeAfter` sets
  `Connection = ["close"]` iff the close token is absent and returns headers
  unchanged when the token is present.
  `nethttp_writerHeaders_http10KeepAlive_laws` proves non-close HTTP/1.0 sets
  `Connection = ["keep-alive"]` iff the keep-alive token is absent and returns
  headers unchanged when present.
  `nethttp_writerHeaders_http11PreservesConnection` proves non-close,
  non-HTTP/1.0 responses leave Connection headers untouched.
  `nethttp_writerHeaders_output_laws` gives the exact output pair: final
  headers plus `statusLineFor statusCode ++ renderHeaders finalHeaders ++ CRLF`.
- **Date parsing.** `nethttp_adjustYear_laws` proves the two-digit year window:
  `< 69 -> +2000`, `69 ≤ y < 100 -> +1900`, `≥ 100 -> unchanged`.
  `nethttp_tryRfc1123_success` / `_dateError` prove that a comma position,
  matching day-part field list, successful day/month/year/clock and positive
  month yield `some (.ok dt)` / `some (.error err)` according to `mkDate`.
  `nethttp_tryRfc850_success` / `_dateError` prove the dash-split exactly-three
  branch with `adjustYear shortYear` and its date outcome. `nethttp_tryAnsic_success`
  / `_dateError` prove the five-field ANSIC branch outcome. `nethttp_parseTimeWith_first`
  / `_second` / `_third` prove branch precedence: a first/second/third attempt
  returning `some r` makes `parseTimeWith` return `r` without consulting later
  formats; `nethttp_parseTimeWith_fallback` proves all three attempts returning
  `none` yields exact `"http: invalid Time header"`.
- **Form and query.** `nethttp_parseFormBody_laws` proves empty-body success,
  decode-failure mapping to the exact invalid-form-body error, and
  parse-success/error propagation from abstract query parsing.
  `nethttp_queryFirstWith_laws` proves empty `getAll` yields empty and a
  cons result yields its head. `nethttp_requestParseForm_already` proves the
  `formParsed = true` early return returns the state unchanged;
  `nethttp_requestParseForm_queryError` propagates URL-query parse errors.
  `nethttp_requestParseForm_postSkipped_laws` proves both skipped-post cases
  (non-body method, and body method with nonempty non-form Content-Type) set
  `postForm = []`, `form = append query []`, and both parsed flags true.
  `nethttp_requestParseForm_postBody_laws` proves an active body form parse
  propagates its error, or on success sets `postForm = post`,
  `form = append query post`, and both flags true.
- **Cookie request helpers.** `nethttp_requestCookiesWith_laws` proves empty
  header list yields empty, non-`cookie` names are skipped, case-insensitive
  `cookie` headers concatenate `parseLine` results, and extraction distributes
  over header-list append. `nethttp_requestCookieWith_laws` proves the found
  cookie is returned as `.ok`, missing cookie returns the exact sentinel error,
  `findCookie` results are members of the list with matching name, and when
  `findCookie` is `none` no member has that name.
  `nethttp_requestCookiesNamedWith_laws` proves membership iff member of the
  parsed cookies with matching name, and that named filtering distributes over
  cookie-list append preserving order. `nethttp_requestAddCookieWith_laws`
  proves `Cookie` becomes `[name ++ "=" ++ quote value]` when the existing
  header is empty, and `[existing ++ "; " ++ name ++ "=" ++ quote value]` when
  an existing nonempty value is present.

## Honest gaps

### Top-level functions not modeled

`stdlib/ext/http/nethttp.x` declares **489** top-level functions. This file
gives new contracts for **11** of them; **478** top-level functions remain
without a contract in this file (some are covered by earlier ledgers as noted
above).

Unmodeled families in `nethttp.x`, in source order, include:

- Error/constants/header wrappers: `nethttp_kind_error`, `nethttp_invalid`,
  `nethttp_io_error`, `nethttp_verify_sentinel`, `nethttp_header_get/set`,
  `nethttp_headers_add`, `nethttp_header_map_copy`, `nethttp_default_headers`,
  `nethttp_status_text`, `nethttp_parse_http_version`, `nethttp_same_site_text`,
  cookie construction/validation/parsing/jar helpers, response writer
  construction/accessors/flush/result/finish/hijack/close-notify, chunk header
  and hex/status-line helpers (several in MoreC), `nethttp_format_time` /
  `month_number` / `parse_clock_token` (MoreD), `nethttp_parse_time` is modeled
  here but the surrounding time/format helpers are only boundaries.
- Request path: blank/copy/from-http/to-http constructors, `nethttp_new_request*`,
  `nethttp_parse_request_bytes`, `nethttp_read_request_from_stream`,
  form/multipart parsing beyond `parse_form_body` / `request_parse_form`,
  form value accessors (`request_form_value`, `request_post_form_value`),
  request path values, request cookies extraction is modeled here, but request
  add-cookie mutation boundary is modeled without header validation; request
  serialization is modeled here while `request_write` / `request_write_proxy`
  are not; `nethttp_request_target` is a callback boundary.
- Response/writer path: `nethttp_writer_header_bytes` decisions are modeled
  here, but `nethttp_writer_status_line`, `nethttp_status_allows_body`,
  `nethttp_writer_header_bytes` error/status-line construction, `nethttp_flush`,
  response writer result/finish/hijack, blank/from/to HTTP helpers,
  `nethttp_response_cookies`, `nethttp_response_location`,
  `nethttp_parse_client_response`, `nethttp_response_reader_*`,
  `nethttp_response_read_stream`, SSE reader lifecycle, `nethttp_sse_line`,
  `nethttp_sse_next`, `nethttp_new_sse_reader*` and `nethttp_sse_close` are not
  modeled here (SSE formatting is in MoreE).
- Routing/handler layer: `nethttp_split_route_pattern`, `nethttp_path_segments`,
  `nethttp_join_segments`, `nethttp_match_route_path`,
  `nethttp_route_specificity`, `nethttp_request_host_only`,
  `nethttp_route_host_matches` (MoreC), ServeMux construction/selection/serving
  (`nethttp_new_serve_mux`, `nethttp_mux_*`, `nethttp_handle*`,
  `nethttp_default_serve_mux`), error/not-found/redirect handlers, strip-prefix/
  timeout/max-bytes/allow-query-semicolons handlers, max-bytes reader state, and
  CORS mutation/handler layers (`nethttp_cors_add_*`, `cors_set_deny_handler`,
  `cors_handler`; protection decisions are in MoreE).
- Filesystem serving: `nethttp_instant_to_datetime`, directory/file operations,
  `nethttp_dir_open`, `nethttp_file_*`, `nethttp_fs`,
  `nethttp_file_system_open`, directory listing, file serving/dispatch/
  transport (`nethttp_serve_content`, `nethttp_serve_opened_file`,
  `nethttp_file_transport_*`, `nethttp_new_file_transport*`), and the
  in-place mutation effects of `nethttp_sort_entries`.
- Transport/client/HTTP2/server paths: transport construction/cloning/idle
  pools/protocol registry/roundtrip, context/timeout/dial/TLS helpers,
  connection read/write/close, proxy CONNECT, client response parsing/end
  scanning (`nethttp_consume_interim`, `nethttp_parse_response_head`,
  `nethttp_scan_chunked_end`, `nethttp_client_response_end`,
  `nethttp_parse_client_response_exact`), header tracing, HTTP/1.1 exchange,
  HPACK/Huffman/static tables, HTTP/2 frames/settings/flow control/mux/reader/
  session/pool, GOAWAY/RST helpers, client helpers, server config/connection
  handling/serve/TLS/listen/shutdown/hooks, `nethttp_protocols_allow_http2` /
  `_allow_h2c` / ALPN predicates (MoreD).
- Related HTTP modules: this file adds no contracts for `http.x`, `httputil.x`,
  `textproto.x`, `rpc.x`, `mail.x`, `multipart.x`, `websocket.x`, `cgi.x`,
  `httptrace.x`, `httptest.x`, `nethttptest.x` or `httppprof.x`. Across the 20
  files under `stdlib/ext/http/` there are 1109 top-level `function`
  declarations; their existing coverage is summarized in the relation section
  above, and residual pure examples recorded while checking ledgers include
  `textproto_canonical_mime_key`, `textproto_read_dot_lines`,
  `httputil_dump_request` and `httputil_dump_response` (plus each module's
  reader/writer/formatting paths as recorded in the respective ledger gap
  sections).

### Behavioral simplifications and boundaries

- **Common.** `Str`/`Bytes` are `List Nat`; malformed UTF-8, bytes ≥ 256,
  runtime string indexing panics and allocation failure are not modeled.
  `Except` carries error text only; error kinds/codes and source `_runtime_fail`
  paths are abstracted except the local sentinel strings
  `"net/http: invalid method"`, `"http: invalid form body"`,
  `"http: invalid Time header"` and `"http: named cookie not present"`.
  No I/O, clocks, sockets, locks, TLS state, syscalls, GC or concurrency are
  modeled; runtime/parse/date/URL/header-validation boundaries are parameters.
- **Header algebra and request/response serialization.** `Hdrs` models
  `http.headers_*` only at the value level: header insertion/iteration order
  may not match the runtime canonical ordering, duplicate `headers_add`
  multiplicity is not represented beyond `hGetAll`/`hSet` semantics, and
  `http.headers_*`/`http.headers_clone` validation errors are assumed not to
  occur (the request path's `http.validate_outgoing_headers` is an abstract
  `validate` callback). String-builder appends and `bytes.from_string` /
  `bytes.to_string` conversion are modeled extensionally as `List Nat`
  concatenation; UTF-8 correctness of the byte/text round trip is not proved.
  In `serializeResponseWith`, `nethttp_response_to_http` and
  `http.serialize_response` are replaced by a supplied serialized result; the
  HTTP/1.0 rewrite only models the status-line prefix replacement.
  `nethttp_serialize_request`'s URL target is a callback; URL resolution and
  fragment stripping stay with MoreE's `nethttp_request_target` contract.
- **Writer header decisions.** `WriterState` abstracts the mutable writer:
  body writes, chunk framing, flush state transitions, `sent_header`,
  `headers_sent_chunked`, hijack/close-notify state and `nethttp_response_writer_result`
  construction are not modeled. `dateValue`, `statusLineFor` and `tokPresent`
  are uninterpreted boundaries; `nethttp_format_time`/`time.now_utc`,
  `nethttp_writer_status_line` and `nethttp_header_token_present` are already
  contracted in MoreD/MoreC and are not re-proved. Header add/set failures
  inside `writer_header_bytes` are assumed absent; status codes are nonnegative
  `Nat`; `writerBodyAllowed` is a local mirror used only in these laws.
- **Date parsing.** `trim`, field splitting, dash splitting, signed integer
  parsing, month lookup, clock-token parsing and `time.date` are abstract
  parameters; `nethttp_parse_time`'s branch structure, token-count guards,
  month-positive gate, two-digit year window, branch precedence and date-result
  propagation are proved, but actual calendar validation (leap years, weekday
  matching, timezone token validation, overflow) and `parse.integer` error
  messages are outside the model. `DateTime` is an abstract `Nat`; field values
  are not projected. `findChar 44` models the comma search; `strings.find` error
  behavior is abstracted by the `Option` return.
- **Form parsing.** `bytes.to_string`, `http.query_parse` and
  `http.query_get_all` are abstract boundaries; URL percent-decoding, query
  ordering/duplicate semantics and query parse error text are not re-proved.
  The model covers the empty-body shortcut, invalid-form-body mapping, method
  gate (`POST`/`PUT`/`PATCH` after ASCII uppercase), Content-Type gate (empty or
  `application/x-www-form-urlencoded` prefix after lowercase),
  `formParsed` early return and assignment/flag updates on success. Multipart
  forms, `request_form_value` wrappers that swallow parse errors, and mutable
  request aliasing are not modeled.
- **Cookie request helpers.** `parseLine` stands for MoreD's already-modeled
  `nethttp_parse_cookie_header_tolerant`; cookie parsing, quoting/validation and
  `Cookie` fields other than `name`/`value` (`quoted`, `raw`, attributes) are
  abstracted. Header name matching uses ASCII lowercasing as in source; cookie
  name matching is case-sensitive exact equality. `requestCookiesWith` preserves
  source header/cookie order; `requestCookieWith` returns the first match.
  `requestAddCookieWith` abstracts `nethttp_cookie_quote_value` as `quote`, and
  models header set as `hSet`; header validation failures and response-side
  Set-Cookie/CookieJar logic remain with their existing ledgers.
- **Axioms.** No theorem assumes an unproven ordering property or uses a custom
  axiom; all axiom sets are subsets of `[propext, Classical.choice, Quot.sound]`
  (42 triple, 6 `[propext, Classical.choice]`, 1 empty). The six
  `tryRfc*` theorems use only `[propext, Classical.choice]`; `queryFirstWith_laws`
  uses no axioms.
