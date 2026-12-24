# Proof Ledger: StdlibHTTPMoreC

**File:** `formal/XDesign/StdlibHTTPMoreC.lean`
**Namespace:** `XDesign.Stdlib.HTTPMoreC` with per-module sub-namespaces
(`HttpMoreC`, `HttputilMoreC`, `TextprotoMoreC`, `RpcMoreC`, `MailMoreC`,
`MultipartMoreC`, `WebsocketMoreC`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibHTTPMoreC.lean
```
**Check result:** exit 0, no errors, no warnings (zero diagnostics). The file is
standalone (`import Init` only; it sets `set_option maxRecDepth 8000` for the
concrete date-example reduction); `formal/XDesign.lean`, README and all existing
files/docs were not modified.
**Checks:** 49 `theorem` declarations; no incomplete proofs, extra axioms, or
host-side evaluation; no `List.set` or `split_ifs`. The file is UTF-8 without
BOM, LF line endings, trailing newline. Theorem names were checked against every
other `formal/XDesign/*.lean` file: zero unqualified-name collisions.

**Axiom check:** a temporary copy appended `#print axioms` for all **49**
fully qualified theorem names and was checked with Lean 4.37.1 (exit 0; the
temporary copy lives outside the repository under
`C:/Users/ixion/workspace/tmp/` and is not part of the deliverable). No
`sorryAx` and no user axioms. Axiom-set distribution across all 49 theorems:

| Axiom set | Count |
| --- | ---: |
| none | 6 |
| `[propext]` | 4 |
| `[propext, Classical.choice, Quot.sound]` | 39 |

Representative `#print axioms` checks (all subsets of
`[propext, Classical.choice, Quot.sound]`):
`XDesign.Stdlib.HTTPMoreC.HttpMoreC.httpBodyFraming_laws`,
`XDesign.Stdlib.HTTPMoreC.HttputilMoreC.httputilChunkedDecode_extends`,
`XDesign.Stdlib.HTTPMoreC.TextprotoMoreC.tpConnCmd_laws`,
`XDesign.Stdlib.HTTPMoreC.MailMoreC.mailParseDate_valid_examples`,
`XDesign.Stdlib.HTTPMoreC.MultipartMoreC.mpReadForm_laws`,
`XDesign.Stdlib.HTTPMoreC.WebsocketMoreC.wsFrameStep_sequence_laws` - each
reports `[propext, Classical.choice, Quot.sound]`. The axiom-free theorems are
`tpWriteBytes_laws`, `tpWriterPrintfLine_laws`, `rpcServeRequest_laws`,
`wsValidateKey_laws`, `wsConnSend_laws` and `wsConnClose_laws`.

## Relation to existing ledgers (overlap avoidance)

The already-present proofs cover substantial parts of these modules; this file
targets complementary pure slices, with no exact theorem-name overlap and no
repeat of earlier theorem contracts.

- `ProofLedgerHTTP2.md` / `StdlibHTTP2.lean` cover `nethttp.x` HPACK/HTTP2
  framing and the `http.x` chunked *prefix scanner* / pipelining model. They do
  not model header validation, `http_headers_*` algebra, port/hex/Content-Length
  parsers or body-framing branch selection.
- `ProofLedgerNet2.md` / `StdlibNet2.lean` cover `multipart` header get/parse,
  parameter parsing, boundary search/validation and writer framing emit/close;
  `ProofLedgerNet2b.md` / `StdlibNet2b.lean` cover `textproto` trimming, line
  reading, dot blocks, code lines, pipeline state and MIME headers, `websocket`
  opcodes, frame header/mask/encode/parse roundtrips and accept-header helpers,
  and `mail` address/quoting/comment/header/date helpers (including
  `zoneOffset` examples). None covers the `multipart` file read/read-at/seek
  state, writer boundary/part emission, `ReadForm` budgets, the `textproto`
  byte reader/colon scan/writer dispatch, or the full `mail_parse_date` model.
- `ProofLedgerHTTPSmallMore.md` covers `http_reason_phrase`, percent decoding,
  query helpers, `httppprof`, `cgi`, `httptrace` and `nethttptest`;
  `ProofLedgerHTTPPlatformMore.md` covers `http_canonical_header_key`, query
  pair ops, `http_join_path`, URL Host header, `httputil_host_only`,
  `httputil_hop_header`, proxy path combination, chunked writer state and
  connection guards. This file instead covers `http` header-add/set/remove/lookup
  algebra, `http_parse_port`/`http_parse_hex_size`/`http_parse_content_length`/
  `http_body_framing`, and `httputil_chunked_decode`/reader.
- `ProofLedgerNetHTTPMoreB.md` covers `textproto` continued-line/response folds,
  `rpc` server registry/find/dispatch/HTTP routing/call-result slots, `mail`
  domain-literal scanning, `multipart_part_read`/content-type quoting, and
  `websocket` upgrade/close-payload/handshake check order. This file adds the
  `textproto` byte reader/colon scan/writer dispatch, `rpc_client_call` state and
  result selection, client close, call construction, sync slots and
  `rpc_server_serve_request` composition, `mail_last_at` and full date parsing,
  `multipart` file/seek/writer/ReadForm, and the `websocket` conn send/close
  branch order and message frame state machine.
- `ProofLedgerTimeNetTextMore.md` covers JSON-RPC request/response codecs and
  `rpc.x` wire helpers; `ProofLedgerExtMop.md` covers `rpc_message_end`,
  whitespace trimming/drop-prefix and JSON field extraction, plus earlier
  `httputil_host_only`/`hop_header` examples. This file does not re-prove those
  wire helpers; RPC theorems use an abstract exchange outcome.

## Source under proof

All paths are relative to the repository root.

| Source file (lines) | Functions / constants modeled here |
| --- | --- |
| `stdlib/ext/http/http.x` | `http_is_token_char` (159-168), `http_valid_token` (170-182), `http_valid_header_value` (184-198), `http_trim_ows` (200-220), `http_ascii_lower` (222-238), `http_parse_port` (240-258), headers API `http_headers`, `http_headers_add`, `http_headers_set`, `http_headers_has`, `http_headers_get_all`, `http_headers_get`, `http_headers_count`, `http_headers_clone`, `http_headers_remove`, `http_single_header` (515-626), `http_parse_hex_size` (628-650), `http_parse_content_length` (699-718), `http_body_framing` (720-751). |
| `stdlib/ext/http/httputil.x` | `httputil_hex_nibble` (502-508), `httputil_chunked_decode` (510-581, incl. inline size-line scan/parse), `httputil_new_chunked_reader` (583-585), `httputil_chunked_reader_read` (587-621). |
| `stdlib/ext/http/textproto.x` | `textproto_read_byte` (195-254, in-memory data branch), `textproto_find_colon` (449-456), `textproto_valid_field_byte` (458-466), `textproto_valid_value_byte` (468-473), `textproto_write_bytes` (862-892, sink-priority branch), `textproto_writer_printf_line` (894-902), `textproto_conn_cmd` (1088-1109). |
| `stdlib/ext/http/rpc.x` | `rpc_server_serve_request` (428-448), `rpc_client_close` (559-563), `rpc_client_call` (569-625, result/seq branches), `rpc_client_go_run_sync` (675-689, slot append actions), `rpc_call_new` (691-704), `rpc_call_is_done` (706-708), shutdown/mismatch text constants (22, 603-611 region). |
| `stdlib/ext/http/mail.x` | `mail_last_at` (478-486), `mail_strip_comments` (547-578), `mail_zone_offset` (1014-1048), `mail_parse_date` (1077-1190) with helpers: `mail_parse_digits` (78-96), `mail_month_number` (971-986), `mail_two_digits`/`mail_four_digits` (988-998), `mail_leap_year`/`mail_days_in_month` (1050-1063), `mail_weekday_number` (1065-1075). Inline CRLF removal/field/time splits of `mail_parse_date`. |
| `stdlib/ext/http/multipart.x` | `multipart_reader_read_form` (435-489), `multipart_file_read` (496-510), `multipart_file_read_at` (512-523), `multipart_file_seek` (525-540), `multipart_boundary_char_ok` (572-579), `multipart_writer_set_boundary` (581-603), `multipart_writer_emit_boundary` (626-631), `multipart_writer_write_part` (654-669), `multipart_writer_write_field` (671-674). |
| `stdlib/ext/http/websocket.x` | `websocket_validate_key` (210-219), `websocket_verify_accept` (221-223), `websocket_conn_send_text`/`_binary`/`_ping` (519-562), `websocket_conn_close` (564-591), `websocket_conn_read` message dispatch (593-724, including inline close code/reason parsing and fragment reassembly); `websocket_encode_close_frame` payload construction (304-314) is referenced through an abstract encode callback. |

## Model conventions and assumptions

- **Shared.** `Str := List Nat` of character/byte codes; `lit` encodes fixed
  strings (ASCII only modeled). `Except Str α` models `Result<T, Error>` with
  diagnostic message text; `Option` abstracts presence. `Nat`/`Int` follow X
  integer arithmetic in the restricted ranges noted per module; overflow/wrapping
  of 64-bit X integers is not modeled. Loops are structural or fuel-indexed
  counterparts of source control flow. Exact source error strings are reproduced
  where modeled; runtime/transport failures use abstract error payloads.
- **http.** Headers are `List (Str x Str)`; case-insensitive key matching is
  `lowerStr` equality (ASCII A-Z lowercasing). `headersGetAll` preserves order
  and duplicates, `headersAdd` is list append, `headersRemove` filters by key,
  `headersSet?` filters then appends, and `headersSingle` counts values.
  `parsePortModel` mirrors the 1..5 digit and 1..65535 checks; `parseHexSize`
  mirrors 1..8 hex digits and the `268435455` guard; `parseContentLength` trims
  SP/TAB then parses digits with the `922337203685477580` guard. `bodyFramingFrom`
  takes precomputed `Transfer-Encoding`/`Content-Length` value lists (the
  case-insensitive header lookup that produces them is proven separately in the
  header list algebra), returning an `Except Str FramingKind` for none, fixed
  length, or chunked.
- **httputil.** Chunked decoding is modeled by `splitLine` (first LF, optional
  trailing CR stripped), `parseSizeLine` (skip SP/TAB, stop at `;`, hex digits,
  missing/invalid errors) and `chunkedDecodeAux` (fuel-indexed structural
  recursion). A size-0 chunk returns the accumulated bytes immediately; the
  source's subsequent trailer-scanning loop does not alter the returned bytes
  and is not modeled. `stripOneCRLF` strips at most one CR followed by at most
  one LF, matching the two sequential `if` statements. Reader state tracks
  `data`, `offset`, cached `decoded` and `done`; `maxBytes` is an `Int` with
  the source's `<= 0 -> 65536` fallback; slicing uses drop/take. The aborting
  fuel error uses a model-only message.
- **textproto.** `tpReadByte` models only the in-memory `reader.data` branch
  (`tls_conn`, stream and handle branches are abstracted away); `unread >= 0`
  takes precedence and clears to -1, otherwise bytes are read modulo 256 with
  `pos` advance or EOF -1. `tpFindColon` scans bytes modulo 256 for 58 and
  returns the first index. Writer state carries optional abstract TLS/handle/
  stream write callbacks and a buffer; `tpWriteBytes` dispatches TLS > handle >
  stream > buffer append. `tpWriterPrintfLine` threads writer state between the
  line write and the CRLF write, stopping on the first error. `tpConnCmdModel`
  abstracts the start/write/end actions as callbacks and models the closed guard,
  id capture and error precedence.
- **rpc.** Values are abstract `Nat`; the exchange input to `rpcClientCallStep`
  is an inductive outcome (`failure msg`, `eof`, `reply respSeq errText reply`).
  A non-closed call increments `nextSeq` on every outcome; `errText` is checked
  before sequence mismatch; EOF yields `"connection is shut down"`, mismatch
  yields `"rpc: response sequence mismatch"`. Client close uses an abstract
  close result and marks `closed` even when the result is an error. Call records
  keep all observable fields; `rpcCallNewModel` uses `0`/empty values; sync
  launch appends to all three slot lists; `rpcServeRequestModel` composes
  abstract decode/dispatch/encode callbacks with the source's sequence-0 decode
  error branch.
- **mail.** Strings are ASCII byte lists. `mailIsWsByte` models ASCII whitespace
  as space plus 9..13 (the source `strings_is_space` also includes Unicode
  spaces; those are outside the model). `mailRemoveCRLF` mirrors repeated
  `strings.replace(text, "\r\n", "")` for CRLF pairs. `mailStripComments`
  mirrors the depth/in-quote/escape state machine and exact error strings
  (`unmatched ')'`, `unclosed comment`, `unclosed quoted string`).
  `mailParseDateRest` transcribes the field/day/month/year/time/zone branch
  order, digit-length and calendar checks, two/three-digit year expansion
  (2-digit 00..68 -> 2000s, 69..99 -> 1900s; 3-digit +1900), the one-to-three
  part colon time split with 0..2 digit parts and 23/59/60 bounds, and zone
  formatting via `mailZoneOffset` (named zones, plus/minus HHMM with 23/59 range,
  three-letter unknown -> `+00:00`, otherwise `mail: unknown timezone: ...`).
  `mailZoneOffset` propagates exact `mail_parse_digits` messages; other
  `mail_parse_date` branches emit the fixed source messages. `mailLastAtAux`
  scans left-to-right tracking the last index of byte 64.
- **multipart.** `mpFileRead`, `mpFileReadAt` and `mpFileSeek` model only the
  pure guards/slice/offset arithmetic; `mpFinish` is the source max-byte clamp
  and `mpClampTarget` the 0..length clamp. `MPWriter` models the boundary/buffer/
  closed/last-open fields; `mpBoundaryLoopOK` mirrors the per-character whitelist
  loop including rejecting a trailing space; `mpSetBoundary` reproduces the
  closed/used, empty, >70, invalid-character precedence. `mpEmitBoundary` and
  `mpHeaderLines` transcribe writer serialization; body values are `Str` directly
  (byte/string conversion is identity on ASCII). `mpReadFormFrom` uses
  association lists for the form value/file maps, effective max
  `max maxMemory 0`, part count `> 1000`, memory `body.length > eff - memory`,
  unnamed-part skipping and separate value/file updates; `textOK` abstracts
  whether `bytes.to_string` succeeds for a value part.
- **websocket.** Base64 decoding for key validation is an abstract callback
  `Str -> Except Str (List Nat)`; accept-key generation is an abstract
  `Str -> Str` function (SHA-1/base64 not modeled). `wsConnSendModel` abstracts
  mask/encode/write results; `wsConnCloseModel` mirrors the source attempt order
  (mask, encode, write, close) and returns booleans recording that write/close
  were attempted. `wsFrameStep` models the post-`parse_frame` message state
  machine over opcode/FIN/payload with an abstract UTF-8 text decoder callback;
  `wsCloseInfo` mirrors `1005` fallback, two-byte big-endian close code and
  reason decoding fallback to empty on decode error. Ping/pong/close outcomes
  represent control-frame handling without modeling pong/close reply writes.
- No mutable aliasing, shared slots, threads, locks, socket/stream I/O,
  allocation/GC, OS effects or FFI is modeled. All theorems are pure contracts
  over the stated model.

## Theorem list (49)

**Shared ASCII helpers + `http.x` - `HttpMoreC` (11):**
`sharedLower_laws`, `sharedTrimOws_laws`, `httpBytePredicate_laws`,
`httpParsePort_laws`, `httpParseHexSize_laws`, `httpParseContentLength_laws`,
`httpHeaders_list_laws`, `httpHeaders_add_laws`, `httpHeaders_set_laws`,
`httpHeaders_lookup_laws`, `httpBodyFraming_laws`.

**`httputil.x` - `HttputilMoreC` (7):**
`httputilHexNibble_laws`, `httputilParseSizeLine_laws`,
`httputilChunkedDecode_examples`, `httputilChunkedDecode_extends`,
`httputilChunkedDecode_unfold_laws`, `httputilChunkedReader_slice_laws`,
`httputilChunkedReader_read_laws`.

**`textproto.x` - `TextprotoMoreC` (6):**
`tpReadByte_laws`, `tpFindColon_laws`, `tpBytePredicate_laws`,
`tpWriteBytes_laws`, `tpWriterPrintfLine_laws`, `tpConnCmd_laws`.

**`rpc.x` - `RpcMoreC` (6):**
`rpcClientCall_state_laws`, `rpcClientCall_result_laws`,
`rpcClientClose_laws`, `rpcCallNew_laws`, `rpcGoRunSync_laws`,
`rpcServeRequest_laws`.

**`mail.x` - `MailMoreC` (5):**
`mailLastAt_laws`, `mailParseDate_newline_error`, `mailParseDate_empty_error`,
`mailParseDate_valid_examples`, `mailParseDate_error_examples`.

**`multipart.x` - `MultipartMoreC` (8):**
`mpFileRead_laws`, `mpFileReadAt_laws`, `mpClampTarget_le`,
`mpFileSeek_laws`, `mpWriterSetBoundary_laws`, `mpWriterWritePart_laws`,
`mpWriterWriteField_laws`, `mpReadForm_laws`.

**`websocket.x` - `WebsocketMoreC` (6):**
`wsValidateKey_laws`, `wsVerifyAccept_laws`, `wsConnSend_laws`,
`wsConnClose_laws`, `wsFrameStep_message_laws`, `wsFrameStep_sequence_laws`.

## Key laws

- **Shared ASCII helpers:** `lowerByte` idempotence, `lowerStr` idempotence,
  length preservation and identity on uppercase-free inputs, plus `AbC-09 ->
  abc-09`; `trimOws` length `<=`, identity when no leading/trailing SP/TAB, and
  concrete trims of `" \t hi \t "` and `" \t "`.
- **`http.x`:**
  - Predicate characterizations: token-byte iff the exact RFC token ranges plus
    the 17 allowed punctuation bytes; `validToken` iff nonempty and every byte
    is a token byte; header-value byte iff tab or `32 <= c` and `c != 127`;
    `validHeaderValue` iff every byte satisfies that predicate.
  - Parsers: port results are in 1..65535, reject empty/>5 digits and reject
    non-digits (plus `80`, `00080`, `65535`, `65536`, `0`, `8a`); hex sizes have
    digits <= 15, reject length 0/>8 and invalid digits (plus `0`, `a`, `FF`,
    `ffffffff`, 9-digit, `g`); Content-Length trims OWS, rejects empty/non-digit
    (plus `42`, padded `7`, `0`, `12a`, `-1`).
  - Header algebra: `headersGetAll` distributes over `++`; add appends and
    length grows by 1 with getAll `old ++ [v]`; remove drops the key completely
    and leaves other keys' getAll unchanged; has iff getAll nonempty; single
    returns `ok none`/`ok (some v)`/`error ()` for 0/1/>1 values; add?/set?
    characterize `some` by validity and exact resulting list; set replaces all
    case-insensitive matches with one new entry; examples check valid/invalid
    add and case-insensitive set.
  - Body framing: single `chunked` TE (case-insensitive, OWS-trimmed) yields
    `chunked`; single valid CL yields its parsed length; no headers yields
    `none`; TE+CL conflict, multiple TE, unsupported TE, invalid CL and multiple
    CL return the exact source error messages.
- **`httputil.x`:**
  - Nibble mapping covers digit/upper/lower ranges with results <= 15 and
    concrete examples; size-line parsing skips SP/TAB, stops at `;`, accepts
    case-insensitive hex, rejects empty/missing digits and invalid bytes; decode
    examples cover single/multiple chunks, extensions, padded size lines,
    CR-only separator, and missing-LF/bad-size/missing-size/short-body/
    unterminated errors.
  - Decoder soundness: `httputilChunkedDecode_extends` proves every successful
    fuel decode extends the accumulator (`out = acc ++ tail`); the unfold laws
    give exact outcomes for missing LF, size parse error, zero size (returns
    accumulator) and short body.
  - Reader: slice laws prove done/at-end emptiness, exact finish offset
    `min length (offset + count)` with `count = maxBytes` when positive and
    65536 when non-positive, piece length `finish - offset`, and offset
    bounds; read laws prove done short-circuit (state unchanged), decode-error
    propagation, first-read decode caching, and cached-read slicing without
    re-decoding.
- **`textproto.x`:**
  - `tpReadByte`: unread precedence clears unread; negative unread reads
    `data[pos] % 256` and increments `pos`; EOF returns -1 unchanged; concrete
    unread/data reads.
  - `tpFindColon`: none iff no byte (mod 256) equals 58; a `some j` result has
    `i <= j` and a prefix decomposition `pre ++ c :: suf` with
    `pre.length = j - i` and `c % 256 = 58`; concrete first-colon examples.
  - Byte predicates: field-byte set equals the exact token set; value-byte set
    is tab, space, 33..126 or 128..255, with boundary examples.
  - Writer: TLS > handle > stream > buffer dispatch precedence with exact
    returned result and unchanged state for sink branches; buffer fallback
    appends; printf-line propagates first write errors unchanged, delegates
    success to the CRLF write, and in buffer fallback appends `line ++ CRLF`
    exactly.
  - Conn command: closed guard returns exact `"textproto: connection closed"`;
    open commands propagate start/write/end errors in order and on success return
    `(old nextId, final state)`.
- **`rpc.x`:**
  - Client call: closed calls return shutdown error with state unchanged; any
    non-closed call advances `nextSeq` by one and preserves `closed`; failure
    messages propagate; EOF yields shutdown; nonempty error text yields that
    error regardless of sequence; empty error text with mismatched respSeq yields
    the mismatch error; matching respSeq yields the reply.
  - Client close: already-closed close is `ok` with state unchanged; open close
    returns the abstract close result and sets `closed = true` while preserving
    `nextSeq`; concrete error close example.
  - Call construction: method/args/reply 0/empty error/slots/seq 0, and is-done
    iff the done list is nonempty.
  - Sync launch: ok appends `true`, reply, empty error; error appends `true`,
    null value, error message; all three slot lengths grow by one.
  - Serve request: decode failure encodes `(0, null, message)`; dispatch success
    encodes `(seq, reply, "")`; dispatch error encodes `(seq, null, message)`.
- **`mail.x`:**
  - Last-at: `none` iff 64 is absent; a returned index is `< length` and 64
    occurs in the string; concrete lists including repeated 64 and empty.
  - Date structural: newline/CR in the CRLF-folded text yields the exact
    invalid-newline error; successful comment stripping to an all-whitespace
    trimmed result yields the exact empty-date error.
  - Date examples: valid RFC-style dates with weekday, comments, named zones,
    numeric offsets, 2/3-digit year expansion, leap day, leap second, unknown
    3-letter zone, CRLF-folded date, 2-part time and default zone all produce
    exact ISO-style output; 18 malformed inputs check exact error messages for
    empty, newline, weekday, field count, trailing tokens, day/month/year,
    month-specific day, time shape/range, zone offset/name, comment/quote errors.
- **`multipart.x`:**
  - File read: closed error; at/past-end `ok ([], f)` unchanged; within range
    exact slice and pos advance using `mpFinish`; `maxBytes >= 0` gives
    `mpFinish = min length (pos + maxBytes)`; negative max reads the rest;
    concrete slicing/at-end/closed examples.
  - Read-at and seek: guards for closed/negative/out-of-range offset; read-at
    exact slice formula; seek computes clamp of raw position for whence 0/1/2,
    returns clamped target and sets pos; target bound `<= length`; concrete
    negative and past-end seeks.
  - Writer boundary: exact precedence for closed/used, empty, >70 and invalid
    character (including trailing space), acceptance sets only `boundary`;
    concrete valid/trailing-space examples.
  - Writer part/field: closed error; open write sets buffer to
    `emitBoundary old ++ headerLines ++ CRLF ++ body` and `lastPartOpen = true`;
    field form builds the exact `Content-Disposition: form-data; name="..."` line
    and delegates to write-part.
  - ReadForm: empty form, single value append, single file stored in files with
    byte size, unnamed part ignored, memory overflow exact error; structural
    bound proves for any starting `c <= 1000` and `mem <= eff`, a successful
    `mpReadFormFrom` keeps `c + parts.length <= 1000`, never decreases memory
    and keeps `mem' <= eff`.
- **`websocket.x`:**
  - Key validation: empty trimmed key false; successful decode returns whether
    raw length is 16; decode error false; concrete 16-byte with surrounding
    whitespace true, short false, decode error false.
  - Accept verification: `true` iff OWS-trimmed accept equals the abstract accept
    key, `false` iff unequal; concrete trimmed match/mismatch.
  - Send branch order: mask error short-circuits; encode error propagates with no
    write; encode success returns the write result.
  - Close branch order: mask error and encode error return early with
    `(false, false)` attempt flags; after successful encode both write and close
    are attempted `(true, true)`; write error takes precedence, and write success
    returns the close result.
  - Frame message layer: final text/binary data frames; oversized data frame;
    data frame during assembly error; ping/pong routing; continuation without
    assembly error; continuation overflow; fragment start state and binary
    fragment completion; close info length<2 -> `(1005, [])`, two-byte code and
    reason decode/fallback; opcode 8 close routing.

## Honest gaps / simplifications

- **General:** this file proves partial pure contracts for seven modules, not a
  full verification of their ~392 functions. Runtime I/O, FFI, allocation,
  mutation/aliasing, threads and concurrency are outside the models. Error kinds
  are collapsed to message text; runtime/transport failures not emitted by source
  parsing code use abstract payloads or model-only messages.
- **http:** headers are pair lists rather than the mutable/owned `HttpHeaders`
  record; clone/count are modeled structurally (no clone theorem is separately
  stated; count is not separately named). `http_parse_hex_size`'s overflow guard
  is modeled in Nat and no upper-bound theorem for its accepted value is proved
  (only digit/len/bad-digit rejection and examples). `http_parse_content_length`
  does not claim 64-bit overflow behavior. `bodyFramingFrom` takes precomputed
  value lists; complete URL parsing, chunked scanning/decoding, serialization,
  stream I/O and header-line parsing remain outside this file (earlier/other
  ledgers cover parts).
- **httputil:** zero-chunk trailer consumption is omitted (returned bytes are
  unaffected, but trailer validation/behavior is not claimed); the fuel error
  message is model-only and no theorem proves fuel sufficiency for all inputs,
  only concrete vectors and structural unfold/extends laws. Reader Int `maxBytes`
  conversion assumes values fit in `Nat` after the positivity test; file/dump/
  reverse-proxy functionality is unmodeled; hex nibble returns `Option` (the
  source -1 sentinel is not separately characterized).
- **textproto:** `read_byte` covers only the in-memory `data` branch; TLS,
  handle and stream branches, `read_line_bytes` and the full reader state
  machine are not modeled here (line reading and MIME/dot blocks are in
  `StdlibNet2b`/`NetHTTPMoreB`). Writer sinks are abstract callbacks; no actual
  I/O is modeled. `tpConnCmdModel` omits the `nextId` field update from returned
  state (it returns the captured id) and abstracts start/write/end actions; its
  error precedence is conditional on callback results. `bytes.to_string` /
  `textproto_bytes_debug` are not modeled here.
- **rpc:** JSON values are `Nat`; client exchange outcome abstracts all wire
  I/O, decoding and mutex lock/unlock; connection close result is abstract;
  `rpc_server_serve_request` abstracts decode/dispatch/encode rather than
  re-proving the JSON wire helpers (covered by `TimeNetTextMore`/`NetHTTPMoreB`);
  stream codec/accept/dial/HTTP headers are unmodeled; error strings for
  transport failures are abstract; `RpcCallModel.reply` default uses 0.
- **mail:** ASCII-only whitespace/case (Unicode spaces outside); `mailLastAt_laws`
  proves absence iff none, index bound, membership and examples, but does NOT
  prove the returned index is the greatest occurrence nor a prefix/suffix
  decomposition (the model tracks last occurrence, so stronger laws remain
  unstated). `mail_parse_date` is a direct transcription proved by structural
  laws plus kernel-reduced examples (the file raises `maxRecDepth` to 8000 for
  those examples); it does not prove a general parse/format inverse. Date digit
  parse error text is propagated only through zone offset; other date digit
  failures map to the fixed source messages as modeled. Full RFC 5322 address
  grammar, `mail_parse_addr_spec`, address lists, `mail_read_message`, RFC 2047
  decoding and header/date integration are not modeled. Comments/quotes inside
  dates are modeled only via `mailStripComments` exact state machine.
- **multipart:** form maps are association lists with first-match lookup and
  order-preserving put, not the full X map implementation; `ReadForm` files store
  only key and content length (not file headers/content), and `textOK` abstracts
  UTF-8 decode success; unnamed parts are skipped before memory charging exactly
  as source; `mpReadFormFrom` returns memory/form but `mpReadForm` wrapper's
  count bound is not separately stated (the structural bound covers
  `mpReadFormFrom`). File `Open`/`Close`, form remove/get, writer defaults/
  content-type quoting, create_part, append_body, writer close/bytes, part
  reader next/parse headers and boundary delimiter scanning are not modeled here
  (covered partly by `StdlibNet2`/`NetHTTPMoreB`). Max-byte clamping uses Int toNat
  on nonnegative values; negative offset/seek edge overflow beyond Int is out of
  scope. `mpClampTarget_le` is a separate helper theorem for seek bounds.
- **websocket:** Base64 key decoding, SHA-1 accept generation and random masks are
  abstract callbacks (no acceptance of real Base64/SHA-1); `wsConnSendModel`
  collapses text/binary/ping into one branch order and does not compute frame
  bytes; `wsConnCloseModel` records attempts with booleans rather than modeling
  actual close/echo writes; `wsFrameStep` starts after frame header/parsing
  validation (opcode/RSV/control/mask rules are in `StdlibNet2b`), abstracts
  UTF-8 decoding, ignores ping pong-reply write failures and close reply send
  effects, and does not model stream buffering/max frame buffer limits; fragment
  reassembly theorems are single-step/sequence laws, not a full loop termination
  proof; handshake construction/validation remains in `NetHTTPMoreB`/`StdlibNet2b`.
- **Cross-cutting:** finite concrete examples are machine-checked by kernel
  reduction, not host-side evaluation; no completeness of parsers, termination
  of source loops beyond structural/fuel arguments, integer overflow semantics,
  or equivalence with the X compiler/runtime is claimed.
