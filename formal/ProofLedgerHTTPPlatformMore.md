# Proof Ledger: StdlibHTTPPlatformMore

**File:** `formal/XDesign/StdlibHTTPPlatformMore.lean`
**Namespace:** `XDesign.Stdlib.HTTPPlatformMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibHTTPPlatformMore.lean
```
**Check result:** exit 0, no errors, no warnings (zero diagnostics). `grep -c '^theorem' XDesign/StdlibHTTPPlatformMore.lean` = **49**; no `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, or `split_ifs`.
**Axiom check:** `#print axioms` on representative theorems reports only subsets of `[propext, Classical.choice, Quot.sound]`:
- `http_host_header_laws`: `[propext, Classical.choice, Quot.sound]`
- `httputil_conn_state_laws`: `[propext]`
- `neturl_request_uri_laws`: `[propext, Classical.choice]`
- `netfinal_pipe_write_guards`: `[propext]`
- `exec_wait_status_rule`: `[propext]`
- `timex_subsec_micros_millis_bounds`: `[propext, Classical.choice, Quot.sound]`
- `timex_duration_new_checked_agrees`: `[propext]`

## Source under proof

- `stdlib/ext/http/http.x` — `http_is_token_char` (159-168), `http_query_get_all`/`add`/`set`/`remove` (2255-2313), `http_canonical_header_key` (2357-2396), `http_join_path` (2182-2200), `http_default_port` (444-452), `http_format_host` (461-466), `http_url_host_header` (493-500).
- `stdlib/ext/http/httputil.x` — `httputil_proxy_request_set_url` (102-119) and the identical director path merge (364-374), `httputil_host_only` (154-179), `httputil_hop_header` (390-399), chunked-writer state (`new`/`write`/`close`, 623-654), closed/hijacked client/server connection guards and hijack/close state (658-668, 677-793).
- `stdlib/platform/net/neturl.x` — `NeturlUrl` (21-34), `neturl_from_url` (330-344), `neturl_to_url` (346-356), clone/setters (358-378, 1196-1212), `neturl_escaped_path` (412-423), `neturl_format_host_port` (437-452), `neturl_request_uri` (514-526).
- `stdlib/platform/net/netfinal.x` — `NetfinalKeepAliveConfig` fields in `stdlib/platform/net/netconn.x:36-41` and accessors/constructor (`netfinal.x:111-133`), `NetfinalDialer` and defaults/multipath (144-182), `NetfinalListenConfig` and defaults/multipath (435-457), `net.Pipe` records/direction/constructor/write guards (769-794, 796-808, 818-839, 936-1036).
- `stdlib/platform/process/exec_ext.x` — `ExecCmd` (17-34), `exec_ext_start_command` (36-71), `exec_ext_wait` (159-185), `exec_ext_try_wait` (187-199), `exec_ext_start_new_group` (212-247), `CmdReaderPipe`/pipe accessors (382-428), command field setters (529-551).
- `stdlib/platform/time/timex.x` — `timex_duration_new` (44-62), subsecond helpers (104-114), checked add/sub (122-136), duration floor/ceil division (195-210, 326-343), `timex_duration_saturating_mul` (262-264), checked neg/abs (277-289), checked constructor from secs/nanos (312-324).

## Existing coverage cross-check (avoided duplication)

- `ProofLedgerHTTP2.md` (`StdlibHTTP2.lean`) covers HTTP/1.1 persistence, status/body rules, chunk-size parsing and HTTP/2 HPACK; none of the helpers here.
- `ProofLedgerHTTPSmallMore.md` covers `http_reason_phrase`, percent-decode/query helpers, cgi/pprof/httptrace/nethttptest; this file adds canonical header keys, `QueryValues` pair operations, `join_path` and URL Host-header rules.
- `ProofLedgerNetPath.md` / `ProofLedgerNet2b.md` cover `neturl` character tables, escape validation/escaping, port/host:port parsing, scheme prefix, dot-segment removal, `mergePath` and `resolveReference`; this file adds `format_host_port`, request-URI selection, escaped-path raw selection, `from_url`/`to_url` defaults and clone-setters. Remaining `neturl` parse/resolve gaps stay documented there.
- `ProofLedgerPlatformFS.md` covers `timex` constants, checked constructors, `abs`, subsec-nanos, checked add/saturating add/sub/floor-div, and `exec_ext` start/error/environ/signal/pipe-dispatch; this file adds `exec` wait/try-wait state updates, pipe kinds, field setters, start-group record fields and `timex` checked neg/abs/from-nanos/sub/div-duration, subsec micros/millis bounds, saturating mul and constructor agreement.
- `ProofLedgerPlatformNetSync.md` covers `netfinal` deadlines, min-deadline, cancel, control, pipe read state/deadlines/close, multicast checks and dial-local checks; this file adds config defaults/accessors, multipath setters, pipe construction/direction/write guards.
- `StdlibExtMop.lean` only has example-only checks for `httputil_host_only`, `httputil_abs_request_uri`, `httputil_hop_header` and `httputil_hex_nibble`; this file proves structural laws for host-only extraction, hop-header iff, path combination, chunked-writer state and connection guards. `httputil_host_only_examples` intentionally includes the old example inputs and extra cases.

## Model conventions and assumptions

- `Str := List Nat` of character/byte codes; `lit` encodes literals via `String.toList`.
- Records are functional values: mutating X records are modelled as updated copies and property laws state old-field preservation; no aliasing, shared `[T]` mutable cells, GC or thread races are modelled.
- Runtime/OS boundaries (spawn/wait/pipe fds, sockets, dial/listen, monotonic clock, mutex/condvar, streams) are parameters or omitted; only pure branching, record shaping and arithmetic is proved.
- `Option`/`Result` payloads are simplified where only occurrence matters: `httputil_host_only` uses `splitLastColon`/`bracketHost`; `neturl_format_host_port` takes the escaping function `esc` as a parameter (source `neturl_escape_host`); `neturl_escaped_path` takes `useRaw` for the source condition `raw_path ≠ "" ∧ valid_encoded ∧ unescape = path`; `request_uri` takes precomputed `pathEsc`; chunked writer takes `hex : Nat → Str` for `nethttp.hex_lower`.
- `netfinal` durations are `Nat` nanoseconds (`fallback_delay = 300 * 1000000`), hooks/callbacks are `Option Bool`/`Option Nat` presence placeholders, and `NetfinalPipeDirectionM.id` is an abstract identity tag standing for the two distinct mutex/condvar allocations.
- `timex` models use `Int` with int64 limits `tMin = -2^63`, `tMax = 2^63-1`; `tdiv`/`tmod` are `Int.tdiv`/`Int.tmod` (truncating X division), matching `timex_floor_div`/`ceil` formulas. `checkedNeg` bounds are explicitly assumed inside int64 range for double-negation.

## Theorem list (49)

**Shared helpers (2):** `containsChar_true_iff`, `containsChar_false_iff`.

**`stdlib/ext/http/http.x` (8):** `http_canonical_header_key_invalid`, `http_canonical_header_key_examples`, `http_query_set_getAll`, `http_query_remove_getAll_nil`, `http_join_path_prefix`, `http_join_path_empty_piece`, `http_join_path_examples`, `http_host_header_laws`.

**`stdlib/ext/http/httputil.x` (10):** `httputil_host_only_basic`, `httputil_host_only_bracketed`, `httputil_host_only_port_split`, `httputil_host_only_examples`, `httputil_hop_header_iff`, `httputil_combine_path_laws`, `httputil_combine_path_examples`, `httputil_chunk_write_laws`, `httputil_chunk_close_laws`, `httputil_conn_state_laws`.

**`stdlib/platform/net/neturl.x` (8):** `neturl_format_host_port_no_colon`, `neturl_format_host_port_bracket`, `neturl_format_host_port_port_rules`, `neturl_format_host_port_examples`, `neturl_request_uri_laws`, `neturl_escaped_path_rules`, `neturl_to_from_url_laws`, `neturl_with_setters_preserve`.

**`stdlib/platform/net/netfinal.x` (7):** `netfinal_keepalive_config_new_fields`, `netfinal_dialer_new_fields`, `netfinal_listen_config_new_fields`, `netfinal_multipath_setter_laws`, `netfinal_pipe_construction`, `netfinal_pipe_direction_initial`, `netfinal_pipe_write_guards`.

**`stdlib/platform/process/exec_ext.x` (6):** `exec_try_wait_state_laws`, `exec_wait_status_rule`, `exec_wait_finish_fields`, `exec_pipe_kinds_and_routes`, `exec_cmd_field_setters`, `exec_start_group_fields`.

**`stdlib/platform/time/timex.x` (8):** `timex_checked_neg_laws`, `timex_checked_abs_laws`, `timex_checked_from_nanos_laws`, `timex_checked_div_duration_laws`, `timex_subsec_micros_millis_bounds`, `timex_checked_sub_laws`, `timex_saturating_mul_bounds`, `timex_duration_new_checked_agrees`.

## Key laws

- **Header key canonicalization:** non-token keys are returned unchanged; token keys upper-case the first and post-`-` ASCII letters and lower-case other ASCII letters (`ETag` → `Etag` is exercised explicitly); invalid examples are unchanged.
- **Query pair algebra:** `querySet` yields exactly `[value]` for the key regardless of duplicates; `queryRemove` yields no values for the key; both filter operations preserve list structure.
- **Path joining:** `httpJoinPath` always keeps `base` as a prefix of its result, skips empty pieces, and avoids doubling `/` at boundaries.
- **Host header:** `http_default_port` is 80/443/0; `httpFormatHost` brackets hosts containing `:`; `httpUrlHostHeader` omits `:port` for port 0 or the scheme default and appends `:port` otherwise.
- **Host-only extraction:** empty/no-colon/unbracketed inputs are unchanged; `[... ]` returns the bracket contents; a last-colon split with an all-digit non-empty suffix strips the port; mismatch/empty suffix preserves the input.
- **Hop headers:** `httputilHopHeader` is true iff the ASCII-lowered name is one of the nine canonical hop-by-hop names.
- **Proxy path combine:** empty components become `/`; a trailing target `/` plus leading request `/` is merged to one; results are never empty; concrete combinations are listed.
- **Chunked writer:** a closed writer rejects all writes; an open writer returns 0 and leaves state untouched on an empty chunk; non-empty writes append `hex(len) CRLF chunk CRLF` and report `len`; close appends `0 CRLF CRLF` once and is idempotent.
- **Connection guards:** close is idempotent and preserves hijacked/pending/buffered; guard true iff both closed/hijacked are false; hijack rejects closed/hijacked and otherwise sets `hijacked` while preserving other fields.
- **URL formatting:** `:port` suffix is present iff port > 0; hosts are bracketed iff host contains `:` and is not already `[...]`; request URI uses opaque or escaped path (falling back to `/`), prefixes opaque `//` with scheme, appends `?query` when forced or non-empty; `to_url` maps empty path to `/`; `from_url` sets all extended defaults; immutable setters preserve unrelated fields.
- **netfinal defaults and pipe:** KeepAlive/Dialer/ListenConfig defaults match source values (including 300 ms fallback delay); multipath setters update and read back the flag while preserving fields; the pipe pair cross-wires directions tagged 0/1, uses `"pipe"` addresses and zero deadlines/unclosed state; write startup gives closed > active > zero-length > bulk precedence.
- **exec_ext state:** `try_wait` updates finish/exit fields only when finished; wait status maps `exit_kind = 0` to `exited` and non-zero to `signaled`; wait finish preserves command metadata; stdout/stderr pipes have kinds 1/2 and dispatch kind 2 to stderr; setters update target fields and preserve others; `start_new_group` record has `sys_proc_attr = 1` and expected start defaults.
- **timex arithmetic:** checked neg rejects int64 min, returns negation otherwise and round-trips; checked abs returns non-negative input or negated negative input (none at min); checked constructor composes checked mul/add and agrees with raw multiplication+addition when in range; checked duration floor/ceil return none for zero divisor, match `floorDivT`/`ceilDivT`, and coincide with truncating quotient when remainder is zero; subsecond micros/millis satisfy 0 ≤ x < 1,000,000 and 0 ≤ x < 1,000; checked sub and saturating mul bounds hold.

## Gaps / simplifications (honest)

- **General:** this is a contract model over pure fragments, not a verification of the runtime/FFI or of the X implementation's loops line-by-line. Panic/`_runtime_fail` paths, error-kind/message values, allocation failure, aliasing and concurrency are not modelled.
- **http.x:** header containers are abstracted to pair lists in the query model; header iteration/validation, URL parsing, chunked decoding, serialization, stream I/O and keep-alive are outside this file (partly in `StdlibHTTP2`/`StdlibHTTPSmallMore`). `httpHostHeader` uses a simple `natStr`; letter case logic is ASCII only.
- **httputil.x:** `httputil_host_only` laws are structural plus concrete examples; split-based suffix stripping is stated conditionally on `splitLastColon` output, and IPv6 literal validation is not repeated. Path combination ignores `scheme`, `host`, `raw_path`, `X-Forwarded-*` mutation and reverse-proxy error/modify hooks. Chunked reader/decoder and `dump_*` wire formatting are not modelled. Connection state abstracts streams, actual close/write results, `last_error` and the returned hijack `(stream, buffered)` tuple.
- **neturl.x:** ports are `Nat` (source port 0/negative treated as omitted); escaping is a parameter; `escaped_path` abstracts the raw-path validity/unescape gate; `request_uri` takes a precomputed escaped path. Full `neturl_parse_core`/authority/userinfo/host parsing, `url_string`, `redacted`, binary marshaling, query parse/encode and resolve-path loops remain outside this file (existing `StdlibNet2b`/`StdlibNetPath` cover the shared sub-helpers and document residual parse gaps).
- **netfinal.x:** callbacks/hooks are presence placeholders; config durations use `Nat` nanoseconds; setters elide the always-`Result.ok` wrapper; pipe directions use identity tags rather than real mutex/condvar objects; pipe write modelling omits waiting/notify, reader-consumption waits, timeout errors and partial-count/blocking behavior. Dial/listen/spawn socket logic, multicast options and keepalive OS calls are unverified runtime behavior; existing `StdlibPlatformNetSync` documents deadline-overflow gaps.
- **exec_ext.x:** spawn/wait/read/write/kill runtime syscalls and file descriptors are abstract; process status has only `exited`/`signaled`; `try_wait`/`wait` record updates are proved but output draining loops, context cancellation hooks, `exec_ext_cmd_environ` inheritance, error formatting and signal mapping are covered by `StdlibPlatformFS` or remain unmodelled; `start_new_group`'s runtime flag 15 and Windows job-object/process-group semantics are not modelled.
- **timex.x:** floating-point paths (`duration_mul_f64`/`div_f64`, `from_secs_f64`, `from_millis_f64`, `as_*_f64`, ratio floats) are not modelled (existing `ProofLedgerPlatformFS.md` also records floats as abstracted); checked `neg` round-trip assumes int64-bounded input; `checked_from_nanos` models Option branches rather than runtime failure; `saturating_mul` proves range bounds only, not saturation-case equations; non-checked division runtime-fail on zero is represented only by checked variants returning `none`.
