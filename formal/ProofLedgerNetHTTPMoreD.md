# Proof Ledger: StdlibNetHTTPMoreD

**File:** `formal/XDesign/StdlibNetHTTPMoreD.lean`
**Namespace:** `XDesign.Stdlib.NetHTTPMoreD`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNetHTTPMoreD.lean
```
**Check result:** exit 0, no errors, no warnings (zero diagnostics). The file is
standalone (`import Init` only); `formal/XDesign.lean`, README and all existing
files/docs were not modified.
**Checks:** 49 `theorem` declarations (including `@[simp] theorem ite_same_self`);
no `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos` or `if_neg` uses in code. File is UTF-8 without BOM, LF line endings,
trailing newline. All 49 theorem names are distinct from existing
`formal/XDesign/*.lean` theorem names (the two shared ASCII helper names were
renamed to `moreD_lowerChar_upperChar` / `moreD_lowerStr_upperStr`).

**Axiom check:** a temporary copy appended `#print axioms` for all **49**
fully qualified theorem names and was checked with Lean 4.37.1 (exit 0; the
temporary copy lives outside the repository under
`C:/Users/ixion/workspace/tmp/nethttpD/` and is not part of the deliverable).
Results: no `sorryAx`, no user axioms. Axiom-set distribution across the 49
theorems:

| Axiom set | Count |
| --- | ---: |
| `[propext, Classical.choice, Quot.sound]` | 43 |
| `[propext]` | 4 |
| `[propext, Quot.sound]` | 1 |
| `[]` (no axioms) | 1 |

Representative `#print axioms` checks (all subsets of
`[propext, Classical.choice, Quot.sound]`):
- `XDesign.Stdlib.NetHTTPMoreD.ite_same_self` — `[]`
- `XDesign.Stdlib.NetHTTPMoreD.validToken_true_iff` —
  `[propext, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreD.nethttp_parseCookieHeader_names` — `[propext]`
- `XDesign.Stdlib.NetHTTPMoreD.nethttp_parseRange_partial_bounds` —
  `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.NetHTTPMoreD.nethttp_pathPatternMatch_no_star` —
  `[propext, Classical.choice, Quot.sound]`

## Relation to existing ledgers (overlap avoidance)

The existing ledgers already cover substantial parts of `nethttp.x` and its
sibling HTTP modules. This file deliberately targets pure helper families that
were not given contracts there; no exact theorem name overlaps any existing
`formal/XDesign/*.lean` theorem, and no earlier contract is repeated.

- `ProofLedgerNetHTTPMoreC.md` / `StdlibNetHTTPMoreC.lean` cover method/version/
  status helpers, ServeMux patterns/matching/specificity/host matching, cookie
  quoting/unquoting and `Set-Cookie` serialization, header token lookup, query
  append/path values, request target path, HTML escaping, hex/chunk header,
  redirect method and NO_PROXY matching. **Here** we model disjoint cookie
  parsing/validation/tolerant-header parsing/Set-Cookie attribute folding/
  cookie-jar conversion/cookie-header construction, multipart Content-Type
  boundary extraction, MIME/sniffing, inline range/conditional logic, listen
  address / host-port / session-key helpers, CORS path glob matching, HTTP
  date helpers, protocol/replay/keep-alive/reuse predicates, ALPN selection
  and response-writer finish action. Cookie quoting/unquoting is defined
  locally for standalone use but its quoting laws remain with MoreC; no MoreC
  theorem is restated.
- `ProofLedgerNetHTTPMoreB.md` covers `textproto`, `rpc`, `mail`, `multipart`,
  `smtp`, `websocket`, `fcgi`, `netunix`, `netext`, `network`, `netsock`,
  `netraw`. None of those modules/functions are touched here.
- `ProofLedgerHTTP2.md` / `StdlibHTTP2.lean` cover HPACK/HTTP2 framing,
  flow control, muxing, chunked scanning `scanChunks`, and parser-side
  `statusBodyless` / `statusIsInterim`. **Here** the range parser is the inline
  `Range` block of `nethttp_serve_content`, `nethttp_path_pattern_match` is the
  CORS bypass glob, and `nethttp_response_can_reuse` is the net/http client
  reuse predicate (distinct from `http_response_keep_alive`); none of the
  HTTP/2 functions or chunk scanners are re-modeled.
- `ProofLedgerHTTPMoreC.md` / `StdlibHTTPMoreC.lean` cover `http.x` token/header
  value helpers, header-list algebra, port/chunk/content-length parsers,
  body framing, plus `httputil`, `textproto`, `rpc`, `mail`, `multipart`,
  `websocket`. Our `validToken` / `validHeaderValue` / `headerTokenPresent`
  are local boundary models mirroring `http.x:170-198` / `http.x:567-579` and
  `http_headers_get_all`; no `http.x` theorem is claimed as new here.
- `ProofLedgerHTTPSmallMore.md` covers `httptest`, `httppprof`, `cgi`,
  `httptrace`, `nethttptest`, percent-encoding/query-value helpers and
  `http_reason_phrase`; none of its source functions or theorem names are used.
- `ProofLedgerHTTPPlatformMore.md` covers `http.x` canonical header keys,
  `http.x` `QueryValues`, `join_path`, URL Host-header formatting, `neturl`
  helpers. **Here** `nethttp_format_host_port` and
  `nethttp_split_listen_addr` are net/http-local helpers, not `neturl`
  formatting; no `neturl` parser correctness is claimed.
- `ProofLedgerNet2.md` / `ProofLedgerNet2b.md` cover `multipart` boundary
  character/whitelist and reader/writer depth, `textproto`, `websocket`, `mail`,
  `neturl`, `mime`, `cookiejar`, etc. **Here**
  `nethttp_multipart_boundary` extracts the boundary from a request
  `Content-Type` header (line 1750), and cookie jar rules are net/http's
  conversion/header/validation layer over the jar result, not `cookiejar`
  storage/expiry internals.
- `ProofLedgerExtMop.md` and `ProofLedgerTimeNetTextMore.md` cover earlier
  sweeps and time/network/text helpers elsewhere; they contain no contract for
  `nethttp_format_time`, `nethttp_month_number` or
  `nethttp_parse_clock_token`, and no theorem name is shared.

## Source under proof

All paths are relative to the repository root. `stdlib/ext/http/nethttp.x`
declares 489 top-level `function` declarations (verified by
`grep -c '^function ' stdlib/ext/http/nethttp.x`); this file touches 29 of them
(28 function-level models plus the inline range/conditional block of
`nethttp_serve_content`; the writer-visible effects of `nethttp_serve_content`
are not modeled), leaving 460 top-level functions without any contract here.

| Source file (lines) | Functions / inline logic modeled here |
| --- | --- |
| `stdlib/ext/http/nethttp.x` | `nethttp_cookie_valid` (664-690), `nethttp_parse_cookie` (779-811), `nethttp_parse_same_site` (813-819), `nethttp_parse_set_cookie` (821-890), `nethttp_cookie_to_jar_cookie` (892-906), `nethttp_cookie_from_jar_cookie` (908-918), `nethttp_cookie_header_from_jar` (9363-9375); cookie quote/unquote boundary helpers (692-777, laws in MoreC), multipart `nethttp_multipart_boundary` (1750-1785), `nethttp_mime_by_extension` (3372-3395), `nethttp_detect_content_type` (3397-3485), `nethttp_dir_serve_content_type` (3683-3690), inline range/conditional block of `nethttp_serve_content` (3692-3782; If-Modified-Since 3698-3709, `Range` 3710-3768, payload/status/headers 3770-3777), `nethttp_format_host_port` (4979-4984), `nethttp_h2_session_key` (6421-6425), `nethttp_path_pattern_match` (2902-2927), `nethttp_format_time` (1294-1314), `nethttp_month_number` (1316-1331), `nethttp_parse_clock_token` (1333-1355), `nethttp_request_proto_at_least` (1984-1988), `nethttp_response_proto_at_least` (2237-2241), `nethttp_request_wants_close` (5725-5728), `nethttp_request_is_replayable` (5730-5741), `nethttp_server_request_keep_alive` (11297-11305), `nethttp_response_can_reuse` (5661-5669), `nethttp_protocols_allow_http2` (5688-5699), `nethttp_protocols_allow_h2c` (5701-5707), `nethttp_transport_alpn_protos` (5709-5723), `nethttp_response_writer_finish` (1241-1261), `nethttp_split_listen_addr` (11490-11531). |
| `stdlib/ext/http/http.x` (boundary semantics only) | `http_is_token_char`/`http_valid_token` (159-182), `http_valid_header_value` (184-198), `http_headers_get_all` (567-579), `http_canonical_header_key` (2357-2395) referenced only as boundary semantics already covered by `StdlibHTTPMoreC`/`StdlibHTTPPlatformMore`; no `http.x` theorem is claimed here. |
| `stdlib/core/lang/parse.x` (boundary semantics only) | `parse_integer` (10-86) base-10 shape for ordinary small signed/unsigned inputs; overflow/range bounds are abstracted by `parseIntDec`. |

## Model conventions and assumptions

- `Str := List Nat` of character/byte codes; `Bytes := List Nat`; `lit` converts
  fixed string literals. `Except Str α` models `Result<T, Error>` with
  diagnostic text; `Option` is used where presence/absence is all that is
  observed. Runtime/parse/base64/URL/filesystem/clock/socket effects are
  abstract or supplied as parameters.
- `trimAscii` trims only ASCII SPACE/TAB/LF/CR (9/10/13/32); X `strings.trim`
  may trim additional whitespace/Unicode. `splitOn`, `findChar`,
  `lastIndexChar`, `lowerStr`, `upperStr`, `natStr` are structural recursive
  counterparts of the source helpers. `lowerStr`/`upperStr` affect ASCII
  `A-Z`/`a-z` only.
- **Cookies.** `Cookie` carries `name`, `value`, `quoted`, `path`, `domain`,
  `expires`, `rawExpires`, `maxAge : Int`, `secure`, `httpOnly`, `sameSite`,
  `partitioned`, `raw`, `unparsed`; `SameSite` has four constructors.
  `cookieValid` mirrors source check order (empty name, token, value control/
  DEL, path/domain header value, negative max-age other than `-1`) and returns
  the exact source error strings. `parseCookie` splits on `;`, trims, handles
  empty parts, requires `='` and valid token, unquotes values into
  `cookieUnquoteValue` (quoted flag), and preserves `raw` part text.
  `parseCookieHeaderTolerant` skips empty/malformed/invalid-name parts instead
  of erroring. `parseSetCookieWith` takes the decimal `.max-age` parser as a
  parameter; `parseSetCookie` fixes it to `parseIntDec` (optional `+`/`-`,
  decimal digits, no overflow modeling). Attribute names are trimmed/lowered;
  `path`, `domain`, `expires` (sets both `expires` and `rawExpires`),
  `max-age`, `samesite`, `secure`, `httponly`, `partitioned` are modeled;
  unknown/parse-failed attributes append the trimmed part to `unparsed` in
  source order. `cookieToJar` uses `expires` falling back to `rawExpires` and
  `hostOnly := domain = []`; `cookieFromJar` restores fields used by net/http.
  `cookieHeader` joins source-order cookies with `"; "` and quotes values via
  the local nethttp cookie quoting helper (`cookie_jar_cookies` result is
  abstract).
- **Multipart/MIME/sniffing.** `multipartBoundary` checks the lowercase
  `multipart/` prefix, finds the first `;` in the *original* content type,
  splits the remainder on `;`, trims each param, lowercases/trim names, accepts
  the first nonempty `boundary` value (quoted values are unquoted), and skips
  empty boundary values to later params as in the source loop. `mimeByExtension`
  transcribes the full extension table with `lowerStr`; `lowerStr (upperStr s) =
  lowerStr s` proves case invariance. `detectContentType` models empty input,
  leading whitespace skip (9/10/12/13/32), the 17-entry HTML tag table at the
  skipped offset (ASCII case-insensitive), XML/PDF/PS/GIF/PNG/JPEG/BM/RIFF
  WEBP/MThd/ID3/OggS/RIFF WAVE/AVI/PK/Rar/gzip/wasm/wOFF/wOF2/OTTO/ttf/webm/
  ftyp (offset 4, `n ≥ 12` guard), UTF-8/UTF-16 BOMs, and the binary heuristic
  over the first `min(n,512)` bytes: control bytes other than 9/10/12/13 and
  127 are binary; high bytes require 2/3/4-byte UTF-8 lead (194-244) with
  continuation bytes 128-191, and a multibyte sequence truncated at EOF is
  treated as text-like (matching the source inner-loop `break`). `dirServeContentType`
  takes an already-extracted extension (source `path.extension` abstract) and
  falls back to sniffing when the extension is empty or the MIME table yields
  `application/octet-stream`.
- **Range/conditional (inline in `nethttp_serve_content`).** `total : Int`
  mirrors the source integer length so the empty-content `e = total - 1 = -1`
  branch is preserved. Only a `bytes=` prefix with a `-` in the first
  comma-separated spec produces a range; suffix ranges (`-N`), open-ended
  (`N-`), trimming, signed decimal parsing, clamping `e` to `total - 1`, and
  rejection (`s < 0`, `s ≥ total`, `e < s`, nonpositive/absent suffix,
  malformed integers) follow the source. Outcomes are `.full`, `.slice start
  stop`, `.unsatisfiable`; `rangePayload` uses `(drop start).take (stop+1-start)`,
  `rangeContentRange` renders `bytes s-e/total` and `bytes */total` via
  `natStr`. `modifiedSinceStatus` returns `some 304` iff the header is nonempty
  and exactly equals the formatted `Last-Modified` value. Writer side effects
  (headers, body write, HEAD suppression, 416 error call) are abstracted by the
  outcome/status/header/payload helpers.
- **Addresses/host-port/key.** `formatHostPort` brackets a host containing `:`
  and renders port via `natStr`. `splitListenAddr` defaults empty input to
  `":http"`, handles bracketed `[host]` with optional `:port` after `]` and
  unbracketed last-colon split, maps `http`/`https` to 80/443, parses numeric
  ports via `parseIntDec`, accepts 0..65535, and emits the exact invalid
  listen/missing-port error strings. `h2SessionKey` renders
  `scheme://host:port|protocol|0/1` (argument order `scheme host protocol port
  isTls`).
- **CORS glob.** `globMatch` is a structurally recursive specification of the
  classic `*`-wildcard language (byte 42), used to model the source in-place
  two-pointer/backtracking loop; termination is by
  `p.length + t.length`. The model is observationally equivalent on examples
  and has single-star / no-star theorems; equivalence to the exact backtracking
  loop implementation is not separately proved here.
- **Date helpers.** `TimeParts` supplies weekday (0..6), day, month (1..12),
  year, hour, minute, second; out-of-range weekday/month map to `[]` in the
  model (source table indexing could panic). `pad2 n` is two ASCII digits for
  `n < 10` (`[48, 48+n]`) and `natStr n` otherwise. `formatTime` mirrors the
  `"Www, dd Mon yyyy hh:mm:ss GMT"` field order with source punctuation.
  `monthNumber` lowercases and maps `jan`..`dec` to 1..12, else 0.
  `parseClockToken` splits on `:`, requires exactly 3 parts, and parses each
  with `parseIntDec` (signs/leading zeros accepted; whitespace and calendar/
  range validation are not modeled).
- **State predicates.** `headerValues` filters header pairs by ASCII-lowercase
  name; `headerTokenPresent` splits comma values, trims ASCII whitespace and
  lowercases tokens (mirroring MoreC's `nethttp_header_token_present`
  boundary). `protoAtLeast` models both request/response `*_proto_at_least`
  with `(major, minor)` lexicographic order. `ReqState.bodyLen` is `Nat` (source
  byte length nonnegative); `methodIsSafeForReplay` uppercases ASCII and lists
  GET/HEAD/OPTIONS/TRACE/PUT/DELETE; `get_body` presence is a `Bool`.
  `ServerKeepState` records `keepAlives`, `reqClose`, `proto` string and
  headers; `serverRequestKeepAlive` follows the source guard order (disabled,
  request close, `Connection: close` token, HTTP/1.0 keep-alive token, default
  true). `RespReuseState` follows `responseCanReuse`: request keep-alive,
  `resp.close`, status 101, bodyless (HEAD or 1xx/204/304), chunked
  `Transfer-Encoding` token, any `Content-Length` header. `ProtocolConfig`
  represents `protocols : Option (http2, h2c)`, `forceAttemptHttp2`,
  `hasTlsClientConfig`; `wantHttp2`/`protocolsAllowHttp2`,
  `protocolsAllowH2c`, and `transportAlpnProtos` mirror the source option/
  fallback rules. `WriterState` and `writerFinishAction` model only the branch
  selection in `nethttp_response_writer_finish` (no-op if stream handle is zero
  or hijacked; chunk terminator if header already sent chunked; no-op if
  header sent; otherwise final header(+optional body) send with
  `includeBody = !headOnly && bodyAllowed`); actual byte building/sending is
  abstract.
- No mutable aliasing, thread/lock state, streams, OS/filesystem/clock/FFI,
  URL parser or full HTTP header/body parser semantics are modeled. All
  theorems are pure contracts over the stated branches/records.

## Theorem list (49)

**Shared helpers (6):**
`ite_same_self`, `moreD_lowerChar_upperChar`, `moreD_lowerStr_upperStr`,
`validToken_true_iff`, `validHeaderValue_true_iff`, `cookieValueOk_true_iff`.

**`nethttp.x` cookies — validation, parsing, Set-Cookie, jar rules (12):**
`nethttp_cookieValid_ok_iff`, `nethttp_cookieValid_examples`,
`nethttp_parseCookie_empty`, `nethttp_parseCookie_examples`,
`nethttp_parseCookieHeader_examples`, `nethttp_parseCookieHeader_names`,
`nethttp_parseSameSite_examples`, `nethttp_parseSetCookie_examples`,
`nethttp_parseSetCookie_errors`, `nethttp_cookieToJar_laws`,
`nethttp_cookieJar_roundtrip`, `nethttp_cookieHeader_laws`.

**`nethttp.x` multipart boundary, MIME, sniffing and file content type (9):**
`findBoundaryParam_some_nonempty`, `nethttp_multipartBoundary_examples`,
`nethttp_multipartBoundary_some_nonempty`, `nethttp_mimeByExtension_examples`,
`nethttp_mimeByExtension_case`, `nethttp_detectContentType_empty_html`,
`nethttp_detectContentType_magic_bom`,
`nethttp_detectContentType_text_binary`,
`nethttp_dirServeContentType_examples`.

**`nethttp.x` inline range and conditional handling (4):**
`nethttp_parseRange_examples`, `nethttp_parseRange_invalid`,
`nethttp_rangeOutput_laws`, `nethttp_parseRange_partial_bounds`.

**`nethttp.x` listen address, host-port and session key (5):**
`nethttp_formatHostPort_laws`, `nethttp_h2SessionKey_laws`,
`nethttp_splitListenAddr_examples`, `nethttp_splitListenAddr_errors`,
`nethttp_splitListenAddr_port_bound`.

**`nethttp.x` CORS path glob (3):**
`nethttp_pathPatternMatch_single_star`,
`nethttp_pathPatternMatch_no_star`, `nethttp_pathPatternMatch_examples`.

**`nethttp.x` date formatting / clock helper (3):**
`nethttp_formatTime_laws`, `nethttp_monthNumber_examples`,
`nethttp_parseClockToken_laws`.

**`nethttp.x` protocol, client/server state and writer finish action (7):**
`nethttp_protoAtLeast_laws`, `nethttp_requestWantsClose_laws`,
`nethttp_requestIsReplayable_laws`, `nethttp_serverRequestKeepAlive_laws`,
`nethttp_responseCanReuse_laws`, `nethttp_protocolConfig_laws`,
`nethttp_writerFinishAction_laws`.

## Key laws

- **Helpers.** `ite_same_self` proves `(if p then a else a) = a` with no
  axioms. `moreD_lowerChar_upperChar`/`moreD_lowerStr_upperStr` establish ASCII
  lowercasing after uppercasing is unchanged; used for MIME case invariance.
  `validToken_true_iff` characterizes nonempty all-tchar tokens (RFC token
  set); `validHeaderValue_true_iff` characterizes bytes that are TAB or
  `32..126` excluding 127; `cookieValueOk_true_iff` characterizes cookie value
  bytes excluding `< 32` and `127`.
- **Cookies.** `nethttp_cookieValid_ok_iff` gives the exact conjunction for
  `cookieValid c = .ok ()` (nonempty name, valid token, cookie value bytes,
  valid path/domain header values, max-age not negative-other-than-`-1`).
  `nethttp_cookieValid_examples` pins all five error branches and accepted
  tab path / negative-one max-age. `nethttp_parseCookie_empty` gives the empty
  header error; `nethttp_parseCookie_examples` pins simple pairs, semicolon
  splitting/trimming, quoted/escaped values, empty header, missing `=`,
  malformed later parts and invalid/empty names. `nethttp_parseCookieHeader_examples`
  pins tolerant skipping of malformed/invalid-name/empty parts and quote
  unescaping; `nethttp_parseCookieHeader_names` proves every returned cookie
  has a nonempty token-valid name. `nethttp_parseSameSite_examples` pins
  case-insensitive lax/strict/none and default fallback. `nethttp_parseSetCookie_examples`
  pins minimal, quoted-value, all-attribute (Path/Domain/Expires/Max-Age/Secure/
  HttpOnly/Partitioned/SameSite), unknown/parse-failed attribute ordering, and
  whitespace/case normalization; `nethttp_parseSetCookie_errors` pins empty/
  missing-`=`/bad-name errors. `nethttp_cookieToJar_laws` gives expires fallback,
  host-only flag and field preservation; `nethttp_cookieJar_roundtrip` proves
  `cookieToJar (cookieFromJar jc) = jc` whenever `jc.hostOnly = (jc.domain = [])`
  (defaults reset `quoted`/`raw` are not part of `JarCookie`). `nethttp_cookieHeader_laws`
  pins empty header, single-cookie `name=quotedValue` form, and `; ` joining
  with quoting for two cookies.
- **Multipart/MIME/sniffing.** `findBoundaryParam_some_nonempty` and
  `nethttp_multipartBoundary_some_nonempty` prove any returned boundary is
  nonempty; `nethttp_multipartBoundary_examples` pins lowercase prefix matching,
  quoted and trimmed values, param-name case-insensitivity, first-boundary-wins,
  empty-boundary skipping (`boundary=; boundary=ok`, `boundary=""; boundary=ok`),
  missing-`=` skipping, trailing `;`, and non-multipart/no-semicolon/empty-value
  none cases. `nethttp_mimeByExtension_examples` pins the table and default;
  `nethttp_mimeByExtension_case` proves `mimeByExtension (upperStr ext) =
  mimeByExtension ext` for every byte string. `nethttp_detectContentType_empty_html`
  pins empty/plain/whitespace-only text, leading-whitespace HTML and `<!--`,
  and that a later `<html>` does not trigger HTML. `nethttp_detectContentType_magic_bom`
  pins XML, PDF, PS, GIF87a/89a, PNG, JPEG, BMP, RIFF WEBP/WAVE/AVI, MIDI, MP3,
  OggS, ZIP, RAR, gzip, wasm, WOFF/WOFF2/OTF/TTF, WebM, MP4 `ftyp` at offset 4,
  and all three BOM results. `nethttp_detectContentType_text_binary` pins
  allowed whitespace/control behavior, NUL/DEL/invalid lead/invalid
  continuation/overlong-range rejection, valid 2/3/4-byte UTF-8 (including
  U+10FFFF and truncated-at-EOF acceptance), and the `n ≥ 12` MP4 guard.
  `nethttp_dirServeContentType_examples` pins known extension preference over
  content bytes and empty/unknown-extension sniff fallback.
- **Range/conditional.** `nethttp_parseRange_examples` pins full cases (no
  header, non-`bytes=`, no dash) and partial prefix/open/suffix/empty/overlong/
  whitespace/comma-first cases; `nethttp_parseRange_invalid` pins out-of-range
  start, reversed range, zero suffix, empty suffix, malformed integers, extra
  dash, empty content and suffix on empty content. `nethttp_parseRange_partial_bounds`
  proves for `0 ≤ total` that any `.slice s e` satisfies `s ≤ e`, `e < total`,
  `s < total`. `nethttp_rangeOutput_laws` proves payload length
  `e + 1 - s` inside content bounds, full payload identity, concrete slice,
  status 200/206/416, `Content-Range` strings `bytes s-e/total` and
  `bytes */total`, and combined If-Modified-Since 304 examples.
- **Address/key.** `nethttp_formatHostPort_laws` pins IPv4/IPv6/empty examples
  and proves the bracketed/unbracketed forms under `containsChar 58 host`.
  `nethttp_h2SessionKey_laws` pins TLS/non-TLS examples and a general length
  formula independent of the TLS flag. `nethttp_splitListenAddr_examples` pins
  empty default, `:http`/`:https`, numeric/zero/max ports, IPv6 last-colon and
  bracketed hosts; `nethttp_splitListenAddr_errors` pins missing-port, unclosed
  bracket, out-of-range/negative/non-numeric/empty ports and bracketed missing
  colon; `nethttp_splitListenAddr_port_bound` proves every successful port is
  `≤ 65535` (through both bracket/unbracket paths and both named/numeric port
  parsing paths).
- **CORS glob.** `nethttp_pathPatternMatch_examples` pins empty patterns,
  trailing/leading/multiple/trailing stars, `.js` suffix matching, `/api/*`,
  `/api/*/edit`, and negative cases. `nethttp_pathPatternMatch_single_star`
  proves `globMatch [42] t = true` for every target; `nethttp_pathPatternMatch_no_star`
  proves that a pattern with no byte 42 matches exactly the equal target.
- **Date helpers.** `nethttp_formatTime_laws` pins three RFC-style renderings
  including zero-padded day/hour/minute/second and proves the `pad2` law for
  `n < 10` (prefix `0` and length 2). `nethttp_monthNumber_examples` pins all
  twelve month names case-insensitively plus invalid/empty/untrimmed inputs.
  `nethttp_parseClockToken_laws` pins valid zero/padded/signed tokens, wrong
  part counts, nonnumeric/empty/leading-space rejection, and the general law
  that any successful parse implies `(splitOn 58 text).length = 3`.
- **State predicates.** `nethttp_protoAtLeast_laws` characterizes the
  comparison as major greater or equal major with minor ≥ wanted, with concrete
  1.1/1.0/2.0 examples. `nethttp_requestWantsClose_laws` characterizes/uses
  `close || Connection: close` token examples. `nethttp_requestIsReplayable_laws`
  characterizes empty-body/safe-method/get-body replayability and pins all six
  safe methods, lowercased `get`, body+non-safe rejection and get-body
  acceptance. `nethttp_serverRequestKeepAlive_laws` characterizes the full
  conjunction (enabled, not req-close, no close token, HTTP/1.0 requires
  keep-alive token) and pins six configurations. `nethttp_responseCanReuse_laws`
  characterizes reuse (keep-alive, not resp close, not 101, then bodyless or
  chunked token or Content-Length present) and pins nine examples.
  `nethttp_protocolConfig_laws` pins allow-http2 option/force/TLS cases,
  allow-h2c option/none cases, and proves ALPN protocol list selection and
  nonempty-length law. `nethttp_writerFinishAction_laws` proves the branch
  priority of `nethttp_response_writer_finish`: zero handle or hijacked ->
  noop; already chunked header -> chunk terminator; already sent header ->
  noop; otherwise final send with `includeBody` exactly
  `!headOnly && bodyAllowed`, with five concrete state examples.

## Honest gaps

### Top-level functions not modeled

`stdlib/ext/http/nethttp.x` declares **489** top-level functions. This file
touches **29** (28 function-level contracts plus the inline range/conditional
block of `nethttp_serve_content`); the remaining **460** top-level functions
are not modeled here and are listed below in source order. Note that even for
the 29 touched functions, boundaries/side effects listed in the next subsection
are abstracted; in particular, `nethttp_serve_content`'s writer-visible header
and body emission, HEAD handling and 416 error call are not modeled, and
`nethttp_parse_set_cookie`'s `.max-age` parse uses the `parseIntDec` model
rather than the source `parse.integer` overflow boundaries.

- nethttp_kind_error, nethttp_invalid, nethttp_io_error,
  nethttp_verify_sentinel, nethttp_valid_method, nethttp_header_get,
  nethttp_header_set, nethttp_headers_add, nethttp_header_map_copy,
  nethttp_default_headers, nethttp_status_text, nethttp_parse_http_version,
  nethttp_same_site_text, nethttp_cookie_new, nethttp_cookie_quote_value,
  nethttp_cookie_string, nethttp_unquote_cookie_value, nethttp_new_cookie_jar,
  nethttp_cookie_jar_cookies, nethttp_cookie_jar_set_cookies,
  nethttp_new_response_writer, nethttp_new_stream_writer,
  nethttp_new_tls_stream_writer, nethttp_response_writer_header,
  nethttp_response_writer_set_header, nethttp_response_writer_add_header,
  nethttp_response_writer_write_header, nethttp_response_writer_write,
  nethttp_response_writer_write_string, nethttp_send_stream_bytes,
  nethttp_send_writer_bytes, nethttp_chunk_header, nethttp_hex_lower,
  nethttp_writer_status_line, nethttp_status_allows_body,
  nethttp_writer_header_bytes, nethttp_flush, nethttp_response_writer_result,
  nethttp_hijack, nethttp_hijacker, nethttp_hijacker_hijack,
  nethttp_close_notifier, nethttp_close_notify, nethttp_parse_time,
  nethttp_blank_request, nethttp_request_copy, nethttp_request_from_http,
  nethttp_request_to_http, nethttp_new_request,
  nethttp_new_request_with_context, nethttp_parse_request_bytes,
  nethttp_read_request_from_stream, nethttp_query_values_append,
  nethttp_parse_form_body, nethttp_request_parse_form, nethttp_query_first,
  nethttp_request_form_value, nethttp_request_post_form_value,
  nethttp_request_multipart_reader, nethttp_request_parse_multipart_form,
  nethttp_request_form_file, nethttp_parse_cookie_header_tolerant,
  nethttp_request_cookies, nethttp_request_cookie,
  nethttp_request_cookies_named, nethttp_request_add_cookie,
  nethttp_request_basic_auth, nethttp_request_set_basic_auth,
  nethttp_request_referer, nethttp_request_user_agent,
  nethttp_request_with_context, nethttp_request_clone,
  nethttp_request_context, nethttp_request_path_value,
  nethttp_request_set_path_value, nethttp_request_target,
  nethttp_serialize_request, nethttp_request_write,
  nethttp_request_write_proxy, nethttp_blank_response,
  nethttp_response_from_http, nethttp_response_to_http,
  nethttp_response_cookies, nethttp_response_location,
  nethttp_serialize_response, nethttp_response_write, nethttp_handler_noop,
  nethttp_handler_fn, nethttp_handler_serve_http, nethttp_new_serve_mux,
  nethttp_split_route_pattern, nethttp_mux_handle, nethttp_mux_handle_func,
  nethttp_path_segments, nethttp_join_segments, nethttp_match_route_path,
  nethttp_route_specificity, nethttp_request_host_only,
  nethttp_route_host_matches, nethttp_mux_select,
  nethttp_mux_not_allowed_handler, nethttp_mux_handler_for,
  nethttp_mux_serve_http, nethttp_handle, nethttp_handle_func,
  nethttp_default_serve_mux, nethttp_error, nethttp_not_found,
  nethttp_not_found_handler, nethttp_redirect,
  nethttp_request_target_path_only, nethttp_html_escape_attr,
  nethttp_redirect_handler, nethttp_set_cookie, nethttp_serve_stripped,
  nethttp_strip_prefix, nethttp_serve_timeout, nethttp_timeout_handler,
  nethttp_max_bytes_handler, nethttp_allow_query_semicolons,
  nethttp_new_max_bytes_reader, nethttp_max_bytes_reader_error,
  nethttp_max_bytes_reader_read, nethttp_max_bytes_reader_read_all,
  nethttp_max_bytes_reader_close, nethttp_max_bytes_error_error,
  nethttp_new_cross_origin_protection, nethttp_normalize_origin,
  nethttp_cors_add_trusted_origin, nethttp_cors_add_bypass_pattern,
  nethttp_cors_path_bypassed, nethttp_cors_origin_trusted, nethttp_cors_check,
  nethttp_cors_set_deny_handler, nethttp_cors_handler,
  nethttp_new_response_controller,
  nethttp_response_controller_enable_full_duplex,
  nethttp_response_controller_flush, nethttp_response_controller_hijack,
  nethttp_deadline_to_timeout_ms,
  nethttp_response_controller_set_read_deadline,
  nethttp_response_controller_set_write_deadline, nethttp_new_protocols,
  nethttp_protocols_http1, nethttp_protocols_http2,
  nethttp_protocols_unencrypted_http2, nethttp_protocols_set_http1,
  nethttp_protocols_set_http2, nethttp_protocols_set_unencrypted_http2,
  nethttp_protocols_string, nethttp_new_http2_config,
  nethttp_conn_state_string, nethttp_protocol_error_error,
  nethttp_protocol_error_is, nethttp_new_protocol_error,
  nethttp_push_options_default, nethttp_pusher, nethttp_pusher_push,
  nethttp_headers_write, nethttp_headers_write_subset,
  nethttp_err_abort_handler, nethttp_err_body_not_allowed,
  nethttp_err_body_read_after_close, nethttp_err_content_length,
  nethttp_err_handler_timeout, nethttp_err_header_too_long,
  nethttp_err_hijacked, nethttp_err_line_too_long,
  nethttp_err_missing_boundary, nethttp_err_missing_content_length,
  nethttp_err_missing_file, nethttp_err_no_cookie, nethttp_err_no_location,
  nethttp_err_not_multipart, nethttp_err_not_supported,
  nethttp_err_scheme_mismatch, nethttp_err_server_closed,
  nethttp_err_short_body, nethttp_err_skip_alt_protocol,
  nethttp_err_unexpected_trailer, nethttp_err_use_last_response,
  nethttp_err_write_after_flush, nethttp_no_body, nethttp_server_context_key,
  nethttp_local_addr_context_key, nethttp_bytes_match, nethttp_bytes_match_ci,
  nethttp_instant_to_datetime, nethttp_clean_fs_name, nethttp_sort_entries,
  nethttp_dir_open, nethttp_file_read, nethttp_file_seek, nethttp_file_close,
  nethttp_file_readdir, nethttp_file_stat, nethttp_file_name, nethttp_fs,
  nethttp_file_system_open, nethttp_list_directory, nethttp_serve_opened_file,
  nethttp_serve_file_system, nethttp_file_server,
  nethttp_file_server_dispatch, nethttp_file_server_fs, nethttp_serve_file,
  nethttp_serve_file_fs, nethttp_file_transport_response,
  nethttp_file_transport_missing, nethttp_file_transport_round_trip,
  nethttp_new_file_transport, nethttp_new_file_transport_fs,
  nethttp_status_code_text, nethttp_status_line_parse,
  nethttp_response_reader_read_more, nethttp_new_response_reader_from_stream,
  nethttp_response_reader_read_header,
  nethttp_response_reader_read_chunk_line, nethttp_response_reader_read,
  nethttp_response_reader_read_all, nethttp_response_reader_result,
  nethttp_response_reader_close, nethttp_response_read_stream,
  nethttp_sse_line, nethttp_new_sse_reader, nethttp_sse_next,
  nethttp_sse_close, nethttp_sse_format_event,
  nethttp_new_stream_response_reader, nethttp_stream_response_read,
  nethttp_stream_response_read_all, nethttp_stream_response_result,
  nethttp_stream_response_close, nethttp_new_sse_reader_for,
  nethttp_new_transport, nethttp_global_init, nethttp_default_client,
  nethttp_default_transport_record, nethttp_transport_clone,
  nethttp_transport_cancel_request, nethttp_idle_pool_ensure,
  nethttp_idle_pool_lock, nethttp_idle_pool_unlock,
  nethttp_idle_pool_close_entry, nethttp_idle_pool_clear,
  nethttp_transport_close_idle_connections, nethttp_idle_pool_take,
  nethttp_idle_pool_put, nethttp_idle_pool_count, nethttp_idle_pool_handles,
  nethttp_transport_register_protocol, nethttp_transport_lookup_protocol,
  nethttp_round_tripper_round_trip, nethttp_transport_round_tripper,
  nethttp_context_timeout_ms, nethttp_apply_timeout, nethttp_resolve_host,
  nethttp_dial_stream, nethttp_tls_config_for, nethttp_failed_tls_state,
  nethttp_tls_config_for_alpn, nethttp_handshake_tls_with_alpn,
  nethttp_handshake_tls, nethttp_custom_dial_tls, nethttp_conn_write,
  nethttp_conn_read, nethttp_conn_close, nethttp_proxy_authorization,
  nethttp_proxy_connect, nethttp_find_header_end, nethttp_consume_interim,
  nethttp_parse_client_response, nethttp_header_token_present,
  nethttp_parse_response_head, nethttp_response_is_bodyless,
  nethttp_find_crlf_from, nethttp_scan_chunked_end,
  nethttp_client_response_end, nethttp_parse_client_response_exact,
  nethttp_trace_header_fields, nethttp_transport_dial_conn,
  nethttp_transport_acquire_conn, nethttp_error_option_present,
  nethttp_transport_http1_exchange, nethttp_transport_round_trip,
  nethttp_h2_static_name_index, nethttp_h2_static_exact_index,
  nethttp_h2_goaway_last_stream_id, nethttp_h2_apply_goaway,
  nethttp_h2_goaway_payload, nethttp_h2_send_goaway,
  nethttp_h2_send_rst_stream, nethttp_h2_prepend_frames,
  nethttp_h2_next_stream_frame, nethttp_h2_sync_conn_encoder,
  nethttp_h2_lock_mutex, nethttp_h2_unlock_mutex, nethttp_h2_session_lock,
  nethttp_h2_session_unlock, nethttp_h2_session_wait,
  nethttp_h2_active_readers, nethttp_h2_pool_ensure, nethttp_h2_pool_lock,
  nethttp_h2_pool_unlock, nethttp_h2_pool_setup_lock,
  nethttp_h2_pool_setup_unlock, nethttp_h2_session_shutdown,
  nethttp_h2_pool_close_session, nethttp_h2_session_capacity_ok,
  nethttp_h2_pool_add, nethttp_h2_pool_clear, nethttp_h2_pool_count,
  nethttp_h2_pool_take, nethttp_h2_pool_put, nethttp_hpack_decode_int,
  nethttp_h2_huffman_decode, nethttp_hpack_decode_string,
  nethttp_hpack_lookup, nethttp_hpack_evict, nethttp_hpack_add_dynamic,
  nethttp_hpack_decode_headers, nethttp_hpack_append_int,
  nethttp_hpack_append_string, nethttp_h2_huffman_encoded_length,
  nethttp_h2_huffman_encode, nethttp_hpack_append_string_huffman,
  nethttp_hpack_append_string_auto, nethttp_hpack_encoder_new,
  nethttp_hpack_encoder_new_with_limit, nethttp_hpack_encoder_evict,
  nethttp_hpack_encoder_add_dynamic, nethttp_hpack_encoder_set_max_size,
  nethttp_hpack_encoder_sync_limit, nethttp_hpack_encoder_find_dynamic,
  nethttp_hpack_encoder_find_dynamic_name, nethttp_hpack_encode_literal,
  nethttp_hpack_is_sensitive, nethttp_hpack_encoder_encode_headers,
  nethttp_hpack_encode_headers, nethttp_h2_write_frame, nethttp_h2_read_frame,
  nethttp_h2_next_frame, nethttp_h2_settings_payload,
  nethttp_h2_window_update_payload, nethttp_h2_send_settings_ack,
  nethttp_h2_send_ping_ack, nethttp_h2_parse_settings,
  nethttp_h2_read_preface, nethttp_h2_apply_response_headers,
  nethttp_h2_client_send_body, nethttp_h2_stream_error,
  nethttp_h2_new_client_session, nethttp_h2_client_exchange_on_conn,
  nethttp_h2_client_exchange, nethttp_h2_blank_response_state,
  nethttp_h2_client_stream_new, nethttp_h2_client_find_stream,
  nethttp_h2_client_remove_stream, nethttp_h2_mark_stream_failed_locked,
  nethttp_h2_mark_stream_done_locked, nethttp_h2_fail_all_locked,
  nethttp_h2_apply_client_settings_locked,
  nethttp_h2_apply_client_goaway_locked,
  nethttp_h2_apply_client_header_block_locked, nethttp_h2_stash_has_stream,
  nethttp_h2_fail_session, nethttp_h2_reader_write_frames,
  nethttp_h2_reader_main, nethttp_h2_timeout_error,
  nethttp_h2_request_deadline_ns, nethttp_h2_mux_discard_stream,
  nethttp_h2_mux_force_fail_stream, nethttp_h2_mux_begin_request,
  nethttp_h2_mux_send_body, nethttp_h2_client_take_stashed,
  nethttp_h2_apply_stashed_frames_locked, nethttp_h2_mux_replay_stashed,
  nethttp_h2_build_response_outcome, nethttp_h2_mux_take_outcome,
  nethttp_h2_mux_wait_response, nethttp_h2_mux_exchange,
  nethttp_h2_run_session, nethttp_h2_try_pooled_session,
  nethttp_h2_transport_round_trip, nethttp_no_proxy_matches,
  nethttp_proxy_from_environment, nethttp_proxy_url,
  nethttp_client_transport_round_trip, nethttp_redirect_method,
  nethttp_client_do, nethttp_client_get, nethttp_client_head,
  nethttp_client_post, nethttp_client_post_form,
  nethttp_client_close_idle_connections, nethttp_get, nethttp_head,
  nethttp_post, nethttp_post_form, nethttp_transport_new_client_conn,
  nethttp_client_conn_available, nethttp_client_conn_close,
  nethttp_client_conn_err, nethttp_client_conn_in_flight,
  nethttp_client_conn_release, nethttp_client_conn_reserve,
  nethttp_client_conn_round_trip, nethttp_client_conn_set_state_hook,
  nethttp_server_h2_enabled, nethttp_server_allow_h2c,
  nethttp_h2_server_stream_reset, nethttp_h2_server_stream_new,
  nethttp_h2_server_find_stream, nethttp_h2_server_next_ready,
  nethttp_h2_server_sync_stream_windows, nethttp_h2_server_remove_stream,
  nethttp_h2_server_finish_headers, nethttp_h2_server_finalize_headers,
  nethttp_h2_send_header_block, nethttp_h2_server_send_body,
  nethttp_h2_server_send_response, nethttp_h2_server_dispatch,
  nethttp_h2_server_serve_legacy, nethttp_h2_rst_payload_local,
  nethttp_h2_server_apply_settings_locked,
  nethttp_h2_server_send_control_frames, nethttp_h2_server_write_header_block,
  nethttp_h2_server_send_body_mux, nethttp_h2_server_send_response_mux,
  nethttp_h2_server_make_worker, nethttp_h2_server_worker,
  nethttp_h2_server_reap_workers, nethttp_h2_server_serve, nethttp_new_server,
  nethttp_mux_as_handler, nethttp_server_effective_handler,
  nethttp_read_request_tls, nethttp_server_call_state_hook,
  nethttp_read_request_buffered, nethttp_server_handle_connection_addr,
  nethttp_server_handle_connection, nethttp_server_serve_stream,
  nethttp_server_serve, nethttp_listen_tcp, nethttp_server_listen_and_serve,
  nethttp_listen_and_serve, nethttp_load_tls_config, nethttp_server_serve_tls,
  nethttp_server_listen_and_serve_tls, nethttp_serve, nethttp_serve_tls,
  nethttp_listen_and_serve_tls, nethttp_server_close, nethttp_server_shutdown,
  nethttp_server_register_on_shutdown, nethttp_server_set_keep_alives_enabled,
  nethttp_default_transport, nethttp_transport_has_tls_dialer,
  nethttp_eof_error, nethttp_new_default_handler

### Behavioral simplifications and boundaries

- **Common string/parse boundaries.** `parseIntDec` models optional sign and
  ASCII decimal digits without `parse.integer`'s overflow/range errors or base
  prefix logic; `trimAscii` models ASCII SPACE/TAB/CR/LF rather than Unicode
  trimming; `splitOn`/`findChar` assume ordinary byte lists and do not model
  malformed UTF-8 or runtime panics. `Except Str α` omits `ErrorKind` and
  error-code identity (exact source messages are retained only where modeled).
- **Cookies.** `cookieValid` models byte predicates; `parseCookie` accepts
  valid token names via the local tchar set and trims only ASCII; quoted cookie
  values/unquoting are local mirrors whose generic quoting roundtrip remains
  in `StdlibNetHTTPMoreC`. `parseSetCookie` attribute folding models only the
  listed attributes; duplicate attributes overwrite in source order; unknown
  and bad-integer attributes append to `unparsed`; quoted/escaped value
  semantics are the local helper's. `cookieHeader` assumes the jar's cookie
  list is already supplied (jar lookup/URL/cookie jar expiry rules are
  abstract in `cookiejar`/`StdlibNet2b`). `cookieToJar`/`cookieFromJar` do not
  preserve `quoted`, `raw`, `unparsed`, `sameSite`, or `partitioned` because
  `JarCookie` lacks those fields; the roundtrip theorem requires the source's
  `host_only = (domain == "")` invariant.
- **Multipart/MIME/sniffing.** `multipartBoundary` uses `splitOn 59`/`trimAscii`
  and lowercase ASCII; nested quotes, escaped semicolons inside quoted params,
  Unicode trimming and panics are not modeled. `mimeByExtension` omits newer
  MIME entries beyond the source table; matching is ASCII lowercase only.
  `detectContentType` models the exact signature list/ordering and the
  512-byte UTF-8 heuristic including the source's truncated-sequence acceptance
  quirk; it does not model `bytes.to_string` validation, runtime byte access
  panics, or bytes with values ≥ 256. `dirServeContentType` takes an
  already-extracted extension; `path.extension` path parsing is abstract.
- **Range/conditional.** The range parser is an extracted inline model; it does
  not model writer header mutations, `nethttp_error(writer,...,416)`, HEAD
  suppression, body byte writing or response-header ordering. `total` is
  assumed nonnegative for the general bounds theorem; negative length values
  cannot occur in source. Multiple comma range specs are modeled by taking the
  first spec only, matching source. Suffix/end clamping behavior is modeled;
  no theorem claims exact byte content beyond the length law and examples.
  `modifiedSinceStatus` assumes the formatted time string is supplied; time
  zone/date validity and `time.date` failures are not modeled.
- **Addresses/host-port/key.** `formatHostPort` uses decimal `natStr` for
  nonnegative `Nat` ports; negative source ports are not modeled.
  `splitListenAddr` uses `parseIntDec` (no overflow), ASCII `http`/`https`
  names only, first `]` bracket search and last-colon fallback; host emptiness/
  DNS validity, IPv6 syntactic validation, and socket binding are not modeled.
  `h2SessionKey` assumes port is `Nat`; its string escaping/separator collisions
  are not analyzed beyond the format/length examples.
- **CORS glob.** `globMatch` is a recursive semantic model of the source
  backtracking loop, not a proof that the specific in-place pointer algorithm
  computes the same language; concrete examples and single-star/no-star laws
  are proved. Path patterns with escapes/other metacharacters are outside this
  source function's `*`-only logic.
- **Date helpers.** `TimeParts` abstracts `DateTime` and weekday; invalid
  weekday/month indices return `[]` in the model whereas source table indexing
  could panic. `formatTime` ignores the source's `time.weekday` computation and
  date range/leap/calendar validation. `monthNumber` matches untrimmed ASCII
  lowercased three-letter names; `parseClockToken` accepts signed integers and
  does not validate hour/minute/second ranges; `nethttp_parse_time` (RFC 1123/
  RFC 850/ANSIC multi-format date parser) is **not** modeled (only month number
  and clock-token helpers are).
- **State predicates.** `ReqState`/`RespReuseState`/`ServerKeepState`/
  `ProtocolConfig`/`WriterState` are pure record abstractions: header storage
  order is pair-list order; `headerTokenPresent` uses ASCII lowercase/trim and
  comma splitting, not full `http` parsing; `get_body` option presence is a
  Bool; `responseIsBodyless` covers HEAD/1xx/204/304; `serverRequestKeepAlive`
  compares the exact `"HTTP/1.0"` string; protocol config collapses the source
  record/option/TLS-config presence into `Option (Bool × Bool)`, force bool and
  TLS-config-presence bool (no TLS object contents); `writerFinishAction`
  omits header/body byte assembly, `writer_header_bytes`, flush state and send
  I/O. No concurrency, mutable aliasing, socket/OS/clock effects are modeled.
- **Not modeled at all:** the full request/response stream parsing and
  serialization, client/transport/connection pools, TLS/dial/proxy plumbing
  (including proxy auth base64), HTTP/2 client/server session machinery/HPACK
  framing beyond prior ledgers, SSE, full multipart/form/body parsing, static
  directory serving/HTML listing/sorting, CORS protection state records and
  handlers, middleware (StripPrefix/timeout/max-bytes/semicolon), time
  `parse_time`/full date formatting via `time` APIs, MIME sniffing beyond the
  listed signatures, filesystem abstraction/wrappers, server listen/shutdown
  and error constructors.
