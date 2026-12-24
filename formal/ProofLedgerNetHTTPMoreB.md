# Proof Ledger: StdlibNetHTTPMoreB

**File:** `formal/XDesign/StdlibNetHTTPMoreB.lean`
**Namespace:** `XDesign.Stdlib.NetHTTPMoreB` with per-module sub-namespaces
(`TextprotoMore`, `RpcMore`, `MailMore`, `MultipartMore`, `SmtpMore`,
`WebsocketMore`, `FcgiMore`, `NetunixMore`, `NetextMore`, `NetworkMore`,
`NetsockMore`, `NetrawMore`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibNetHTTPMoreB.lean
```
**Check result:** exit 0, no errors, no warnings (zero diagnostics). The file is
standalone (`import Init` only); `formal/XDesign.lean`, README and all existing
files/docs were not modified.
**Checks:** 50 `theorem` declarations; no `sorry`, `admit`, custom `axiom`,
`native_decide`, `List.set`, or `split_ifs`; no deprecated `if_pos`/`if_neg`
uses. File is UTF-8 without BOM, LF line endings, trailing newline.

**Axiom check:** a temporary copy appended `#print axioms` for all **50**
fully qualified theorem names and was checked with Lean 4.37.1 (exit 0; the
temporary copy lives outside the repository under
`C:/Users/ixion/workspace/tmp/` and is not part of the deliverable). Results:
no `sorryAx`, no user axioms. Axiom-set distribution across the 50 theorems:

| Axiom set | Count |
| --- | ---: |
| `[propext, Classical.choice, Quot.sound]` | 43 |
| `[propext]` | 4 |
| `[propext, Classical.choice]` | 2 |
| `[propext, Quot.sound]` | 1 |

Representative `#print axioms` checks (all subsets of
`[propext, Classical.choice, Quot.sound]`):
`XDesign.Stdlib.NetHTTPMoreB.TextprotoMore.tp_continuedLine_spec`,
`RpcMore.rpc_callResult_laws`, `FcgiMore.fcgi_head_roundtrip`,
`NetworkMore.networkWriteAll_const_progress`,
`NetsockMore.netsockSockUnixPath_length_le` — each reports
`[propext, Classical.choice, Quot.sound]`.

## Relation to existing ledgers (overlap avoidance)

The already-present proofs cover substantial parts of these modules; this file
deliberately targets complementary pure slices, with no exact theorem-name
overlap and no repeat of the earlier theorem contracts.

- `ProofLedgerNet2.md` / `StdlibNet2.lean` cover `multipart` header
  get/parse/fold, segment-aware `multipartParam`, raw/line-anchored boundary
  search, `boundaryTextOK`/`boundaryNeedsQuote`, `emitBoundary`, `closeBody`,
  and boundary validation; also qprint/html/guuid.  **Here (`MultipartMore`)**
  adds `multipart_part_read` / `part_read_from` offset/closed state, the
  writer's content-type quoting rule, and the content-disposition builders.
- `ProofLedgerNet2b.md` / `StdlibNet2b.lean` cover `textproto` trimming, line
  reading, dot blocks, code-line parse/match, pipeline state, MIME header
  grouping/folding/budgets and writer buffers; `websocket` opcodes, frame
  header/mask/encode/parse roundtrips, accept-header helpers and read-state
  machine; `mail` atext/quoting/display names/comment stripping/address
  validation/splitting/header lookup/date sub-helpers; plus neturl/netdns/
  gurlx/mime/cookiejar.  **Here** `TextprotoMore` adds the continued-line
  join fold and the multi-line response message fold; `WebsocketMore` adds
  upgrade-request/handshake-response text construction, the close-frame
  payload/control-length guard, and the server-handshake validation branch
  order; `MailMore` adds the domain-literal lexical scanner.
- `ProofLedgerExtMop.md` section 26 covers FastCGI header encode/decode,
  encode/decode-size examples, pad length and excluded env keys; sections
  33/34 and wave-3 cover RPC message framing/trim/drop/default/JSON string
  extraction, SMTP localhost/auth/parse-code/dot-stuffing/extension matching.
  `ProofLedgerTimeNetTextMore.md` covers jsonrpc codecs plus RPC JSON wire
  helpers.  **Here** `RpcMore` adds server registry/find/dispatch, HTTP route
  branching and call-result slot selection; `FcgiMore` adds 8-byte header
  roundtrip/short errors, size-encoding shape/lengths, stream chunk sizing,
  keep-conn low-bit test, and the `HTTP_` env-prefix law; `SmtpMore` adds the
  multi-line reply reader and MAIL/RCPT command text.
- `ProofLedgerPlatformNetSync.md` / `StdlibPlatformNetSync.lean` cover
  `network` family/port/address-text/join-host-port/loopback/equality,
  `netext` MX/SRV line mapping and interface line length/MTU probes,
  `netraw` dial validation/zero addr/write-msg/close, `netsock` byte
  readers/writers, hex/Ipv6 formatting, IPv4 checker, addr class, timeout/
  linger/buffer/keepalive option tables, and `netunix` kind/unlink/dial/listen
  validation/closed guard.  **Here** `NetworkMore` adds write-all progress and
  termination, shutdown direction validation and resolve-row mapping;
  `NetextMore` adds full 8/9-field interface record projection, filter-map
  membership/length and error-preserving lookup mapping; `NetrawMore` adds
  raw socket family choice and the listen plan/invariant; `NetsockMore` adds
  parsed sockaddr branch semantics, limit clamping, Unix path scanning/bound
  and concrete examples; `NetunixMore` adds read/write/write-to/write-msg
  guard precedence and address-from-fd fallback.
- `ProofLedgerHTTP2.md`, `ProofLedgerHTTPSmallMore.md`,
  `ProofLedgerHTTPPlatformMore.md` cover other HTTP modules (`nethttp`,
  `http`, `httputil`, `httptest`, `httppprof`, `cgi`, `httptrace`, etc.);
  `ProofLedgerSerialization.md` covers base32/ascii85/pem/csv/json; neither
  overlaps this file's modules.

## Source under proof

All paths are relative to the repository root.

| Source file (lines) | Functions / records / constants modeled here |
| --- | --- |
| `stdlib/ext/http/textproto.x` | `TextprotoCodeLine`/`TextprotoResponse` (61-69), `textproto_is_space_byte`/trim (86-112), `textproto_read_continued_line_bytes` (316-374), `textproto_read_response` (800-861); `parse_code_line`/`code_matches` (741-769) are referenced via pre-parsed outcomes (covered in `StdlibNet2b`). |
| `stdlib/ext/http/rpc.x` | `RpcCall` (37-46), `RpcMethodEntry` (48-51), `RpcServer` (53-55), `RpcHTTPHandler` (74-78), `rpc_server_register_name` (386-396), `rpc_register_name`/`rpc_register` (398-404), `rpc_server_find` (406-415), `rpc_server_dispatch` (417-426), `rpc_http_handler_serve_http`/`rpc_server_serve_http` (513-538), `rpc_call_result` (710-723). |
| `stdlib/ext/http/mail.x` | `mail_scan_domain_literal` (135-177), including bad-character/unclosed/invalid-IP errors (145,149,156,173) and the `[`/`]`/escaped/printable loop. |
| `stdlib/ext/http/multipart.x` | `multipart_content_disposition_form_data` (178-183), `multipart_file_content_disposition` (185-189), `multipart_part_read` (215-228), `multipart_part_read_from` (230-244), `multipart_part_close` (246-250), `multipart_writer_form_data_content_type` (609-624). |
| `stdlib/ext/http/smtp.x` | `smtp_parse_code` three-digit rule (139-150, referenced; modeled `smtpCode3`), `smtp_read_response` multi-line loop (152-187), `smtp_client_mail` (557-572), `smtp_client_rcpt` (574-586); `smtp_client_send_line` (294-296) CRLF suffix is abstracted. |
| `stdlib/ext/http/websocket.x` | `websocket_build_upgrade_request` (93-104), `websocket_build_handshake_response` (106-110), `websocket_frame_header`/`websocket_encode_frame` control-length guard (225-255, 273-294), `websocket_encode_close_frame` (304-314), `websocket_server_handshake` validation order and messages (726-772). |
| `stdlib/ext/http/fcgi.x` | constants `FCGI_VERSION_1`/`FCGI_FLAG_KEEP_CONN`/`FCGI_MAX_CONTENT` (19,31,39), `fcgi_encode_header`/`fcgi_decode_header` (89-120), `fcgi_encode_size`/`fcgi_decode_size` (177-202), `fcgi_write_stream_records` (335-349), `fcgi_new_request_state` keep-conn field (416-425), `fcgi_filter_env` (303-321). |
| `stdlib/platform/net/netunix.x` | `netunix_closed_error`/`netunix_invalid` (40-46), `netunix_addr_from_fd` (55-65), `netunix_unix_conn_read` (361-366), `netunix_unix_conn_write` (368-375), `netunix_unix_conn_write_to` (405-415), `netunix_unix_conn_write_msg_unix` (421-431). |
| `stdlib/platform/net/netext.x` | `netext_parse_int` (38-45, abstract `parseInt`), `netext_lookup_mx`/`netext_lookup_srv` (77-119), `netext_interfaces` line projection (265-292). |
| `stdlib/platform/net/network.x` | `network_resolve` payload rows (114-128), `network_stream_write_all` loop (181-202), `network_stream_shutdown` direction guard (229-238). |
| `stdlib/platform/net/netsock.x` | `netsock_byte`/`netsock_u16`/`netsock_be16` (64-86), `netsock_format_ipv4`/`ipv6` (104-164, abstract formatters), `netsock_sockaddr_from_bytes` (214-262: clamp 243-249, Unix path 219-241, family branches 250-261). |
| `stdlib/platform/net/netraw.x` | `netraw_parse_network` error surface (65-88), `netraw_zero_ip_addr` (98-103), `netraw_open_socket` (115-119), `netraw_listen_ip` plan (222-279). |

## Model conventions and assumptions

- `Str := List Nat` of character/byte codes (`lit` converts fixed string
  literals). `Except Str α` models `Result<T, Error>` with diagnostic text;
  `Option` is used where only presence/absence matters. `Fam` (`v4`/`v6`) with
  `famCode` models `IpFamily`; `lastMaybe` matches X's `slot[len-1]` on
  nonempty slot lists; `natStr` is a decimal renderer for the CGI status line.
- Loops in the sources are represented as structural recursion (sometimes with
  explicit fuel) mirroring source branch order and constants. Source error
  strings are reproduced exactly where the model emits them; model-only
  guards/placeholders are listed in the gaps below.
- Runtime, stream, OS, socket, FFI, base64/SHA-1, `netip`, and callback
  boundaries are parameters or abstract predicates: `acceptKey` (WebSocket
  accept digest), `fmt4`/`fmt6` (IPv4/IPv6 host formatting), `parseInt`
  (`netext_parse_int`), `valid`/`isV4`/`isV6` (domain-literal IP validation),
  `step` (per-write callback in `network_stream_write_all`), and handler
  `Nat → Except Str Nat` in RPC dispatch. Only branch/record/arithmetic
  contracts around those boundaries are claimed.
- `netsock_sockaddr_from_bytes` bytes-to-string conversion is modeled as the
  identity on `Str`; `sockFindEnd` is fuel-indexed by `limit + 1`; `sockLimit`
  models the integer clamp and converts to `Nat`. `fcgiEncodeSize` models the
  four-byte branch as `128 + (v / 2^24) % 128` and the remaining base-256
  bytes (equivalent to the source bit-or for `v < 2^31`; see gaps).
- `multipart` part offsets/lengths are `Nat`; `maxBytes` remains `Int` and is
  converted with `toNat` only under `0 ≤ maxBytes`. `fcgiKeepConn` models the
  `flags & 1` test as `flags % 2 == 1` for nonnegative flags. The WebSocket
  handshake check takes precomputed request facts (`lineOK`, `targetOK`,
  `hostOK`, `upgradeOK`, `connectionOK`, `versions`, `keys`, `versionTrim`,
  `keyTrim`, `keyValid`) rather than re-parsing headers; `rpc` dispatch uses
  handler indices/results abstractly.
- No mutable aliasing, shared slots, threads, locks, allocation failure, GC,
  OS effects or actual stream I/O is modeled. All theorems are pure contracts
  over the listed branches.

## Theorem list (50)

**`textproto.x` — `TextprotoMore` (4):**
`tp_continuedLine_spec`, `tp_responseMessage_terminal`,
`tp_responseMessage_mismatch`, `tp_responseMessage_eof`.

**`rpc.x` — `RpcMore` (5):**
`rpc_find_register_same`, `rpc_register_length_and_other`,
`rpc_dispatch_laws`, `rpc_route_laws`, `rpc_callResult_laws`.

**`mail.x` — `MailMore` (4):**
`mail_dLitScan_closed`, `mail_dLitScan_unclosed`, `mail_dLitScan_bad`,
`mail_scanDomainLiteral_laws`.

**`multipart.x` — `MultipartMore` (4):**
`mpPart_read_guards`, `mpPart_read_chunk`, `mp_formDataContentType_laws`,
`mp_disposition_builders`.

**`smtp.x` — `SmtpMore` (4):**
`smtpReadResponse_single`, `smtpReadResponse_multiline`,
`smtpReadResponse_errors`, `smtpCommands_laws`.

**`websocket.x` — `WebsocketMore` (5):**
`wsUpgradeRequest_laws`, `wsHandshakeResponse_laws`, `wsClosePayload_laws`,
`wsHandshakeCheck_early`, `wsHandshakeCheck_cases`.

**`fcgi.x` — `FcgiMore` (7):**
`fcgi_head_roundtrip`, `fcgi_head_short`, `fcgi_size_laws`,
`fcgi_nextChunk_laws`, `fcgi_keepConn_laws`, `fcgi_envExcluded_laws`,
`fcgi_envExcluded_http_prefix`.

**`netunix.x` — `NetunixMore` (3):**
`netunixReadWriteGuard_laws`, `netunixWriteToGuard_laws`,
`netunixAddrFromFd_laws`.

**`netext.x` — `NetextMore` (3):**
`netextIfaceOfParts_laws`, `netextInterfacesModel_laws`,
`netextMappedLookup_laws`.

**`network.x` — `NetworkMore` (4):**
`networkWriteAll_guard_laws`, `networkWriteAll_const_progress`,
`networkShutdownDir_laws`, `networkResolveRows_laws`.

**`netsock.x` — `NetsockMore` (4):**
`netsockSockAddrParsed_laws`, `netsockSockAddrFromBytes_examples`,
`netsockSockLimit_laws`, `netsockSockUnixPath_length_le`.

**`netraw.x` — `NetrawMore` (3):**
`netrawOpenSocket_laws`, `netrawListenPlan_laws`,
`netrawListenPlan_ip6_invariant`.

## Key laws

- **Textproto continued line & response fold:** `tp_continuedLine_spec` gives
  the nil/cons recursion of the continuation join (one SP + trimmed
  continuation), distributivity over `++` for the accumulator fold, and a
  concrete fold example. `tp_responseMessage_terminal` shows a non-continued
  first line returns its message unchanged and a matching non-continued
  continuation appends `"\n" ++ msg`; `tp_responseMessage_mismatch` shows a
  code-mismatched parsed line contributes its raw text and continues to a
  matching terminal; `tp_responseMessage_eof` gives the exact EOF error on an
  empty or still-continued final line.
- **RPC registry/dispatch/route/call:** registering a method makes `rpcFind`
  return that handler, adds at most one entry, and leaves lookups of other
  names unchanged; dispatch calls the found handler and otherwise emits the
  exact `"rpc: can't find service " ++ name` error; the HTTP route checks the
  debug path first, then 404 for a foreign path, 405 for non-POST, and 200 with
  the serve body; `rpc_call_result` errors when no done flag exists, surfaces
  the last non-empty error slot, otherwise returns the last reply slot or the
  null default.
- **Mail domain literal:** closed scan reconstructs `acc ++ xs` with the exact
  end index when all chars are printable and not `[`/`\`/`]`; no closing `]`
  yields `unclosed`; `[`/`\`, bytes `< 33`, and bytes `> 126` yield `badChar`;
  `mail_scanDomainLiteral_laws` lifts these to `ok`/invalid-IP/unclosed/bad-char
  outcomes with the exact source error strings.
- **Multipart part & writer text:** closed parts reject both reads with the
  exact closed error; at/past end both return empty and preserve state;
  otherwise chunk equality and `offset ≤ end ≤ body.length` hold and
  `read_from` advances to `end` (a zero `max_bytes` leaves offset unchanged).
  Content-type quoting is true iff a listed special character occurs; quoted
  and unquoted forms match the source; disposition builders match the
  `form-data`/`file` strings.
- **SMTP replies & commands:** concrete single- and multi-line reply folding
  (including newline joins), code mismatch/EOF/short/invalid failures, and
  MAIL-FROM wrapping (`<>`, already-bracketed, or `<addr>`) plus RCPT-TO text.
- **WebSocket:** exact upgrade request with `/` default for empty path, exact
  101 response decomposition with abstract accept digest, close payload
  two-byte big-endian code + reason with length/reconstruction laws and 1000 ->
  `[3,232]`; control-payload >125 rejection vs acceptance; handshake check
  early error branches (line, target, host, upgrade, connection) and
  version/key branch order plus success returning the trimmed key.
- **FastCGI:** 8-byte header encode/decode roundtrip under byte/16-bit bounds
  and short-header errors; size encoding yields one byte for `v ≤ 127`,
  four bytes otherwise; stream chunk size is `min(65535, remaining)` (zero at
  zero, bounds); `keep_conn` is the low-bit parity test and periodic mod 2;
  every listed env key and every `HTTP_` prefixed key is excluded.
- **Netunix guards:** closed beats negative read size in read, closed beats
  unconnected in write; write-to orders closed > pre-connected > missing
  address > sendto; nonempty OOB beats all write-to guards with the unsupported
  error; address-from-fd uses the path iff the runtime lookup succeeded with
  family 1, else the fallback, always preserving the network name.
- **Netext:** 8-field lines project all fields with `mtu = 0`, 9-field lines
  take the 9th MTU via `parseInt`, short lines yield `none`; the interface map
  preserves order, has length ≤ input and exact membership characterization;
  mapped lookups preserve ok/error shapes and map length ≤ source lines.
- **Network:** write-all returns immediately once `written ≥ total`, propagates
  step errors, rejects zero progress with the exact message, and for a
  constant positive step terminates with `total ≤ w ≤ (total+1)*k`; shutdown
  accepts only directions 0..2 and otherwise returns the exact error; resolve
  rows preserve length/membership and map code 6 to IPv6, all others to IPv4.
- **Netsock sockaddr:** family 1 yields host empty/port 0/Unix path, family 2
  formats IPv4 at offset 4, families 10/23/30/28 format IPv6 at offset 8, and
  other families keep the port with empty host; limit clamp rules (`<2 -> 2`,
  in-range unchanged, above data length -> data length, small data length ->
  2); Unix path length ≤ `limit - 2` for `limit ≥ 2`; concrete abstract-`@`,
  normal, truncated-length, negative-length and IPv4 examples.
- **Netraw:** `open_socket` chooses `inet6` iff v6 with kind `raw` and the given
  protocol; listen plan cases for ip4/ip6 defaults, ip4+IPv6 rejection,
  local-address override/empty fallback, and unknown-network error; for
  `ip6`, every plan is ok with `v6 = true`, `inet6`, remote `"::"`, and
  nonempty bind text.

## Honest gaps

- **General:** this file proves partial pure contracts for the twelve modules,
  not a full verification of their 520 functions. Runtime stream I/O, FFI,
  OS-dependent calls, socket/filesystem effects, mutexes, threads, allocation
  and mutable slot aliasing are outside the models. Several error messages are
  representative model constants (notably `textproto` fuel limit, SMTP
  transport read failures, and abstract runtime-result failures), while
  source-visible parse/validation messages are reproduced exactly.
- **textproto:** `parse_code_line` and `code_matches` are not re-proved (covered
  by `StdlibNet2b`); the response fold starts after the first line has been
  decoded/matched, so first-line EOF/parse-error branches, `reader.unread`
  byte-level mechanics, dot blocks and MIME reader remain with the existing
  ledger; `tpLimitMsg` is unreachable for the caller's sufficient fuel
  (`rest.length + 1`).
- **rpc:** registry is a list of `(name, handler index)`; handler execution is
  an abstract `Nat → Except Str Nat`, not arbitrary JSON values; duplicate
  names beyond the first match follow the source's first-match replacement;
  `rpc_http_handler_serve_http`'s debug listing string is an abstract
  `debugBody`; `rpc_call_result` keeps slot contents abstract (lists supplied
  directly) and `rpc_client_go`/threads/streams/wire JSON are not modeled here
  (`TimeNetTextMore` covers the wire helpers).
- **mail:** only the domain-literal lexical scanner and its outer validity
  branch are modeled; `netip.parse_addr` semantics (IPv4/IPv6 validation) is an
  abstract predicate. RFC quoted strings, addr-spec parsing, groups, phrase
  decoding, headers and full date parsing remain covered only where earlier
  ledgers modeled helpers or are unverified.
- **multipart:** only the part read state and writer text helpers are modeled;
  the mutable form map, boundary delimiter scanner, form limits, file
  read-at/seek and full reader/writer byte assembly remain with
  `StdlibNet2` (`MultipartDeep`). Offsets are `Nat`; negative integer offsets
  are not represented.
- **smtp:** multi-line reader is tested on concrete line lists and modeled with
  structural recursion, not an actual stream; `parse_code` rules are restated
  as `smtpCode3`; CRAM-MD5/HMAC, TLS, AUTH loops and network commands are not
  modeled; errors when the abstract stream read fails use model placeholder
  text. Continuation-code matching is numeric via `smtpCode3`, agreeing with
  the source's three-character prefix comparison for standard three-digit reply
  codes (100..999); zero-padded codes below 100 compare against the source's
  unpadded `string(code)` and are not modeled.
- **websocket:** accept-key SHA-1/base64 is an abstract function; framing
  header/mask/parse roundtrips remain in `StdlibNet2b`; the server handshake
  check takes boolean request facts instead of parsing header lines, so token
  scanning/folding and key base64 validation remain with `StdlibNet2b`;
  control-length guard models `encode_frame`'s check for close frames but not
  the full frame emission path. `lineOK = false` aggregates the source's empty
  request and malformed request-line branches into the invalid-request-line
  error (the separate empty-request message is not modeled).
- **fcgi:** header decode is modeled only on an exact 8-byte slice (offset
  handling remains unmodeled); `fcgiEncodeSize`'s large branch is a documented
  base-256 formulation equivalent to source bit-31 behavior for `v < 2^31`
  (no theorem claims larger values); only encode shape/lengths are proved, not
  a new decode-size roundtrip (existing ExtMop examples cover decode); chunk
  plan proves chunk-size laws, not the complete record stream/empty final
  record; env filtering is a predicate only; request state only covers
  `keep_conn` parity for nonnegative flags (full record role/flags/stdin not
  modeled here).
- **netunix:** guard precedence is modeled, but actual syscall results, dual
  read/write deadlines, listener accept/unlink-on-close and file conversion are
  not modeled here; `write_msg` success maps to the guard result rather than
  the `(n, 0)` tuple; `addr_from_fd` abstracts the runtime lookup result.
- **netext:** `parseInt` is abstract (diagnostics/overflow remain with
  `netext_parse_int`), MX/SRV field parsing is already in
  `StdlibPlatformNetSync`, and the mapped lookup model covers only the
  ok/error propagation and mapped length (the wire type is the MX pair; SRV is
  the same shape); `parseInt` returns `Nat`, so negative parsed fields are
  outside the model; runtime interface enumeration and socket wrappers are
  abstract.
- **network:** `write_all` abstracts per-write callbacks by (written-index,
  count); byte slicing/chunk content, actual stream failures after partial
  writes, `resolve` error/runtime payload construction and IPv4/IPv6 text
  formatting of the returned rows are outside the model; `shutdown` models
  only direction validation, not the syscall; `resolvedRows` code 6 -> v6 map
  matches `network_family_from_code`, and string formatting is not restated.
- **netsock:** `netsock_sockaddr_from_bytes` host formatting is abstract
  (`fmt4`/`fmt6`); bytes-to-string is identity (source silently keeps the
  prefix if UTF-8 conversion fails), byte access out-of-range returns 0 as in
  `netsock_byte`, and platform selection is a boolean `winLinux` (Windows and
  Linux vs other); `sockLimit` converts negative lengths to the source's
  clamped `2`; sockaddr padding/alignment beyond `length` and `netsock_get_addr`
  wrappers are not modeled.
- **netraw:** listen plan takes an already-lowercased network label (source
  lowercases inside `netraw_parse_network`), abstracts socket/bind/control
  side effects, and models the pure error/fallback decisions; dial paths,
  `NetfinalIPConn` methods, raw address-from-fd, deadlines and message I/O are
  not modeled here.
- **Cross-cutting:** finite concrete examples are used where exhaustive
  parser/language semantics would be needed (e.g., `smtp` reply lists,
  `netsock` sockaddr byte layouts, `wsClosePayload 1000`); these are
  machine-checked examples, not complete character-level specifications for
  every malformed input. No theorem claims runtime termination of the actual X
  loops beyond the structural/fuel arguments shown.
