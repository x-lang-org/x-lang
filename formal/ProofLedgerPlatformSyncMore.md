# Proof Ledger: Platform Sync and OS Helpers (NetDNS, Logging, Context, Atomics, Sync, Flags, CLI, Syscall, WinFFI)

**File:** `formal/XDesign/StdlibPlatformSyncMore.lean`
**Namespace:** `XDesign.Stdlib.PlatformSyncMore`
**Toolchain:** Lean 4.37.1 (core `Init` only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibPlatformSyncMore.lean
```
**Check result:** exit 0, no errors or warnings. 50 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` or `split_ifs`. Finite tables/examples use kernel `decide` only. File is UTF-8 without BOM, LF line endings, trailing newline.
**Axiom check:** a temporary copy appended `#print axioms XDesign.Stdlib.PlatformSyncMore.<name>` for all **50** theorems and was checked with Lean 4.37.1 (exit 0; temporary copy kept outside the repository). Results: 8 depend on no axioms; 13 only on `propext`; 1 on `propext`/`Quot.sound`; 28 on subsets of `[propext, Classical.choice, Quot.sound]` (all three). No theorem uses `sorryAx` or any nonstandard axiom. Representative checks: `netdns_insert_mx_empty` and `sync_atomic_cas_cases` (none), `netdns_resolver_defaults` and `command_line_require_value_cases` (`propext`), `netdns_parse_u16_bounds`, `netdns_host_error_selection`, `logging_lowercase_laws` (all three).

## Relation to existing ledgers (overlap avoidance)

`ProofLedgerPlatformNetSync.md` already models `sync.x` memory-order codes and
atomic OR/AND/XOR read-modify-write algebra, `atomic_ext.x` Option-cell
load/store/swap/CAS, `context.x` value-chain lookup/deadline/done/cause/cancel/
after-func and wave-6 child-deadline laws, `sync_ext.x` map store/delete/swap/
CAS/loadOrStore, LIFO pool, OnceValue/OnceFunc and WaitGroup.Go, `sync3x.x`
cells, guard mapping, gated write-guard downgrade, Once caching, condvar
`wait_timeout_while`, reentrant lock owner/depth, SyncView, oneshot/mpsc
send/recv/capacity and gate/raw-bracket models, and `threadx.x` thread name,
builder fields/spawn mode, scope first-error retention, barrier state,
LazyLock and OnceLock set/getOrInit/tryInit/take/isInitialized.

`ProofLedgerPlatformSmallMore.md` additionally models generic `Option` equality
and atomic cell `load`/`store`/`swap`/`casStep`, generic atomic constructors,
and `context.x` child inheritance, deadline cutoff, deadline cause, callback
ordering and timeout boundary.

`ProofLedgerPlatformFS.md` models `logging.x` level code/name/enabled/valid
field name/quotes/escaping/format/log plus TimeOsFull `logging_level_from_code`
and `logging_field_float`; `flagmore.x` unquote/global state/bool/inline
split/spec validate/find/defaults plus the full PlatformDeep parser state
machine; `syscall.x` argument escaping, byte slices, ntohs, filetime/timespec/
timeval conversions, errno predicates/messages, signal names, UTF-16 helpers,
DLL error formatting and wait-status stubs; and `winffi.x` result decoding,
load/lookup/close/callback/call dispatch, little-endian memory write/read
models, `mem_set`/`mem_copy` and zeroed allocation. `ProofLedgerNetPath.md`
models `command_line.x` long/short name syntax, `validate_specs`, inline
splitting, arg classification, `find_option_index`, `provided_count`,
`add_option` and SPEC-default handling, and explicitly lists option accessors
and integer accessors as uncovered.

This addendum targets complementary, previously uncovered pure helpers in the
same twelve modules: the whole `netdns.x` public record/parser/formatting/
selection surface; `logging_lowercase` and `logging_level_parse`;
`context_*_value` record constructors; `atomic_ext_*` constructor field
shaping; `sync_ext_map_range` visitor stopping; `PoisonError` and MpscSender
accessors; `threadx_scope_spawn` handle-list branch and handle/barrier
accessors; `sync.x` atomic add/compare-exchange value transitions and the
`add_i32` alias; `flagmore_print_defaults` placeholder/default suffix shapes;
`command_line` parsed accessors (`value`, `value_or`, `require_value`,
`integer_result`, `positional`); `syscall` lazy-DLL load state transitions; and
`winffi_mem_write_u64` low/high decomposition. Existing ledgers remain primary
references wherever behavior overlaps.

## Source under proof

All paths are relative to the repository root.

| Source file (lines) | Functions / records / choices modeled here |
| --- | --- |
| `stdlib/platform/net/netdns.x` (20–374) | `NetfinalResolver` (20–24), resolver new/default/accessors/setters (26–56), `netdns_parse_u16` (70–88), `netdns_lookup_cname` (94–129), `netdns_lookup_mx` (146–182), `netdns_lookup_srv` (184–223), `netdns_reverse_name` (225–264), `netdns_resolver_lookup_host` (299–343), `netdns_resolver_lookup_ip` (345–374). |
| `stdlib/platform/os/logging.x` (260–292) | `logging_lowercase` (260–273), `logging_level_parse` (275–292), `logging_level_from_name` delegation (256–258). |
| `stdlib/platform/sync/context.x` (41–51) | `context_text_value`, `context_integer_value`, `context_flag_value`. |
| `stdlib/platform/sync/atomic_ext.x` (13–102) | `AtomicRef`/`AtomicValue` records (13–21), `atomic_ext_pointer`, `atomic_ext_pointer_with` (56–62), `atomic_ext_value`, `atomic_ext_value_with` (96–102). |
| `stdlib/platform/sync/sync_ext.x` (145–164) | `sync_ext_map_range` snapshot-and-visit loop. |
| `stdlib/platform/sync/sync3x.x` (88–93, 125–130, 493–499, 716–722) | `PoisonError` and constructor/accessors (`sync3x_poisonerror_*`), `MpscSender` and `sync3x_mpsc_sender_len`/`is_empty`/`is_disconnected`, `sync3x_mpsc_receiver_same_channel`. |
| `stdlib/platform/sync/threadx.x` (15–22, 175–209, 282–303, 425–431) | `ThreadHandle`/`Thread` (15–22), `threadx_scope_spawn` (175–184), scope join loop (186–209), `threadx_barrier_wait`/`threadx_barrier_is_leader` (282–303, 425–427), `threadx_handle_thread` (429–431). |
| `stdlib/platform/sync/sync.x` (33–35, 183–206, 353–359) | `SyncAtomicInteger`, `sync_atomic_integer_add` (183–189), `sync_atomic_integer_compare_exchange` (199–206), `sync_atomic_integer_add_i32` and `compare_exchange_weak` aliases (353–359). |
| `stdlib/platform/os/flagmore.x` (462–504) | `flagmore_parse_flags`/`flagmore_parse_gnu` wrappers (462–468), `flagmore_print_defaults` placeholder and default suffix construction (470–504). |
| `stdlib/platform/os/command_line.x` (314–497) | `command_line_has`/`count`/`value`/`value_or`/`values` (314–372), `command_line_option` (414–429), `command_line_positional`/`_or` (435–448), `command_line_require_value` (450–462), `command_line_integer_result` (480–497). |
| `stdlib/platform/os/syscall.x` (892–900, 1595–1620) | `LazyDLL`/`LazyProc` records (892–900), `syscall_new_lazy_dll` (1595–1597), `syscall_lazy_dll_load` (1599–1612), `syscall_lazy_dll_handle` (1614–1620). |
| `stdlib/platform/os/winffi.x` (134–162) | `winffi_mem_read_u64` (134–138), `winffi_mem_write_u64` low/high split (156–162). |

## Model conventions and assumptions

- Text/bytes are `List Nat` of character/byte codes (`Str`). The numeric error
  kinds mirror `errors.kind_code`: `not_found = 0`, `invalid_input = 3`,
  `invalid_data = 4`, `out_of_range = 5`, `interrupted = 7`, `other = 11`.
  `Res α` models `Result<T, Error>`; runtime `status == 0` success/failure
  branches and payloads are supplied as abstract values.
- Runtime, DNS resolver transport, OS file/clock, FFI, dynamic-loader, mutex,
  condition-variable, thread-scheduler and callback effects are abstract
  boundaries. Only the pure branching, record shaping, list processing and
  documented state transitions around them are proved.
- `NetfinalResolver`'s `dial` callback is modeled as an opaque `Option Nat`;
  boolean accessors/setters are field-preserving record updates.
- `netdns_parse_u16` is modeled as a digit loop returning `invalid_data` with
  an empty-model message on empty/non-digit/overflow; concrete accepted and
  rejected inputs are kernel-reduced. `netdns_reverse_name` is modeled as the
  pure IPv4/IPv6 text rendering over four octets or a byte list; address
  parsing, zone rejection and v4-in-v6 unmapping are abstract pre-steps.
- MX insertion is modeled over `(preference, host)` pairs; the source's
  `"|"` field split and malformed-record error branch are abstract, while the
  stable `pref < existing.pref` insertion position is modeled.
- CNAME and host lookup outcomes take abstract `Res (List Str)` inputs and
  model the source's fallback and error-selection control flow; the host
  default error text is `lookup <host>: no such host`.
- `netdnsLookupIp` takes an opaque `parseLiteral : Option Nat` (already zone
  cleaned) and abstract host results; host-result parse filtering is a gap.
- Logging lowercasing maps ASCII `A..Z` to `a..z`; other codes pass through.
  Level parsing matches lowercase `debug`, `info`, `warn`, `warning`, `error`
  and otherwise returns `invalid_input` with an empty-model message.
- Context value constructors model `kind`/`text`/`integer_value`/`flag`;
  integer and boolean text use the shared `natToStr`/`intToStrM` model.
- `syncExtRangeVisit` models the entries for which `visit` is invoked,
  including the first entry whose callback returns `false` (the source invokes
  `visit` once on that entry before returning).
- `MpscSenderM` models the queue list, capacity and `open` flag (renamed
  `openFlag` in Lean); `PoisonErrorM` models value and `"poisoned"` message.
- `threadx_scope_spawn` models only the spawn-result branch: success appends
  the handle to the scope's handle list, failure preserves it. The runtime
  spawn result is an abstract `Res Nat`.
- `syncAtomicAddStep`/`syncAtomicCASStep` model the value-level atomic
  read-modify-write results over unbounded `Int` (previous value, new value;
  CAS `swapped`/`actual`/`next`), not hardware ordering or fixed-width wrap.
- Lazy DLL load takes an abstract `load : Str → Res Nat`; a cached
  `loaded = true ∧ handle ≠ 0` returns immediately without loading.
- WinFFI u64 split uses `Nat` modulo/division by `2^32`, proving
  recombination and 32-bit bounds for `v < 2^64`; signed/negative bit-mask
  behavior in the source is outside the model.

## Theorem list (50)

**NetDNS (`stdlib/platform/net/netdns.x`, 22):** `netdns_resolver_defaults`,
`netdns_resolver_set_prefer_go_fields`,
`netdns_resolver_set_strict_errors_fields`, `netdns_resolver_set_dial_fields`,
`netdns_parse_u16_bounds`, `netdns_parse_u16_rejects_non_digit`,
`netdns_parse_u16_examples`, `netdns_reverse_v4_example`,
`netdns_reverse_v6_laws`, `netdns_insert_mx_empty`,
`netdns_insert_mx_length_mem`, `netdns_srv_query_examples`,
`netdns_cname_primary_hit`, `netdns_cname_a_fallback`,
`netdns_cname_aaaa_fallback`, `netdns_cname_primary_error_precedence`,
`netdns_cname_not_found`, `netdns_host_combines_a`,
`netdns_host_combines_aaaa`, `netdns_host_both_errors_uses_aaaa`,
`netdns_host_error_selection`, `netdns_lookup_ip_cases`.

**Logging (`stdlib/platform/os/logging.x`, 3):** `logging_lowercase_laws`,
`logging_lowercase_examples`, `logging_parse_level_examples`.

**Context (`stdlib/platform/sync/context.x`, 3):** `context_text_value_fields`,
`context_integer_value_fields`, `context_flag_value_fields`.

**Atomic_ext (`stdlib/platform/sync/atomic_ext.x`, 1):**
`atomic_ext_constructors`.

**Sync_ext (`stdlib/platform/sync/sync_ext.x`, 2):**
`sync_ext_map_range_visits_all`, `sync_ext_map_range_stops_after_false`.

**Sync3x (`stdlib/platform/sync/sync3x.x`, 2):** `sync3x_poisonerror_laws`,
`sync3x_mpsc_sender_accessors`.

**Threadx (`stdlib/platform/sync/threadx.x`, 2):** `threadx_scope_spawn_laws`,
`threadx_handle_thread_fields`.

**Sync (`stdlib/platform/sync/sync.x`, 3):**
`sync_atomic_add_rmw_returns_previous`, `sync_atomic_add_i32_alias`,
`sync_atomic_cas_cases`.

**Flagmore (`stdlib/platform/os/flagmore.x`, 2):** `flagmore_placeholder_laws`,
`flagmore_default_suffix_laws`.

**Command_line (`stdlib/platform/os/command_line.x`, 4):**
`command_line_value_last_wins`, `command_line_require_value_cases`,
`command_line_integer_result_cases`, `command_line_positional_or_laws`.

**Syscall (`stdlib/platform/os/syscall.x`, 4):**
`syscall_lazy_dll_new_defaults`, `syscall_lazy_dll_load_cached`,
`syscall_lazy_dll_load_success_updates`,
`syscall_lazy_dll_load_error_unchanged`.

**Winffi (`stdlib/platform/os/winffi.x`, 2):** `winffi_u64_split_recombine`,
`winffi_u64_split_bounds`.

## Key laws

- **Resolver updates:** `netdns_resolver_defaults` fixes `prefer_go = false`,
  `strict_errors = false`, `dial = none`, default resolver equals new;
  `netdns_resolver_set_*_fields` prove each setter updates its field while
  preserving the other two.
- **Decimal u16 parsing:** `netdns_parse_u16_bounds` proves every successful
  parse is `≤ 65535`; `netdns_parse_u16_rejects_non_digit` rejects a leading
  non-digit; `netdns_parse_u16_examples` covers empty, `0`, `65535`, leading
  zeros (`0080`), overflow (`65536`) and embedded non-digit (`12a`).
- **Reverse DNS rendering:** `netdns_reverse_v4_example` gives
  `1.0.168.192.in-addr.arpa` for octets `192,168,0,1`;
  `netdns_reverse_v6_laws` proves a byte list of length `n` renders to
  `4n + 8` characters (`ip6.arpa` suffix included) and checks the low/high
  nibble order on a concrete 16-byte address.
- **MX insertion:** `netdns_insert_mx_empty` is the singleton case;
  `netdns_insert_mx_length_mem` proves length increases by one, the new entry
  is present, and every existing entry is preserved.
- **SRV query and CNAME outcome:** `netdns_srv_query_examples` covers empty
  service/proto (unchanged name), both present, and single-sided `_` join
  shapes. `netdns_cname_*` prove primary-record hit precedence, IPv4/IPv6
  fallback returning the queried name, primary error precedence when no
  address exists, and the `not_found` default.
- **Host lookup selection:** `netdns_host_combines_a` and
  `netdns_host_combines_aaaa` prove nonempty records win regardless of the
  other query's error; `netdns_host_both_errors_uses_aaaa` shows the AAAA
  error replaces the A error when both fail; `netdns_host_error_selection`
  fixes the asymmetric quirk where an AAAA error is ignored (default
  `not_found` returned) when the A query succeeded empty.
- **Resolver literal lookup:** `netdns_lookup_ip_cases` proves empty host is
  `not_found` and a successful literal parse short-circuits to the cleaned
  address without consulting host results.
- **Logging:** `logging_lowercase_laws` proves length preservation and
  idempotence, with examples; `logging_parse_level_examples` proves
  case-insensitive parsing, `warn`/`warning` aliasing and unknown-level error.
- **Context values:** `context_*_value_fields` fix kind, text, integer and
  flag fields for text/integer/boolean value constructors.
- **Atomic constructors:** `atomic_ext_constructors` fixes `none`/`some` initial
  values and opaque mutex ids for pointer/value cells.
- **Sync_ext range:** `sync_ext_map_range_visits_all` proves all-true visit
  reproduces the snapshot list in order; `sync_ext_map_range_stops_after_false`
  proves a false callback stops at that entry.
- **Sync3x/threadx accessors:** `sync3x_poisonerror_laws` fixes the `poisoned`
  message and identical value projections through all accessors;
  `sync3x_mpsc_sender_accessors` proves `is_empty` iff queue `[]` and
  `is_disconnected` iff `open = false`; `threadx_scope_spawn_laws` proves
  success appends the handle and failure leaves handles unchanged;
  `threadx_handle_thread_fields` fixes thread id/name and barrier leader.
- **Sync atomics:** `sync_atomic_add_rmw_returns_previous` proves add returns
  the old value and stores `v + delta`; `sync_atomic_add_i32_alias` proves the
  i32 wrapper is the same transition; `sync_atomic_cas_cases` proves success
  stores desired and reports `swapped = true` with observed value, while
  mismatch leaves the value unchanged with `swapped = false`.
- **Flagmore printing helpers:** `flagmore_placeholder_laws` proves empty and
  literal `"value"` placeholders render as `"value"`, otherwise the placeholder
  is kept; `flagmore_default_suffix_laws` proves empty defaults omit the
  suffix and nonempty defaults render ` (default "<d>")`.
- **Command-line accessors:** `command_line_value_last_wins` proves the last
  named option's value wins (ignoring `provided`) and `value_or` fallback;
  `command_line_require_value_cases` proves provided/unprovided/absent results;
  `command_line_integer_result_cases` proves absent `ok none`, parse success
  `ok (some n)` and parse-error propagation; `command_line_positional_or_laws`
  proves in-range positionals return the stored item and out-of-range uses the
  fallback.
- **Lazy DLL load:** `syscall_lazy_dll_new_defaults` fixes
  `handle = 0, loaded = false`; `syscall_lazy_dll_load_cached` returns without
  loading when loaded and handle nonzero; success stores handle and sets
  loaded; failure leaves the record unchanged.
- **WinFFI u64 split:** `winffi_u64_split_recombine` proves
  `high * 2^32 + low = v` for `v < 2^64`; `winffi_u64_split_bounds` proves
  both halves are `< 2^32`.

## Source observations and quirks

- `netdns_resolver_lookup_host` (`netdns.x:299-343`) initializes the error to
  the default `not_found`; an A error sets `last_error`, but an AAAA error only
  overwrites it when the A query had already failed. Thus A success (empty)
  plus AAAA error returns the default error, not the AAAA error
  (`netdns_host_error_selection`). If both queries error, the AAAA error is
  returned (`netdns_host_both_errors_uses_aaaa`).
- `netdns_lookup_cname` (`netdns.x:94-129`) tries CNAME, then A, then AAAA;
  a nonempty A/AAAA record list returns the requested name even when the CNAME
  query failed, so the primary error is only surfaced after both address
  queries produce no addresses (`netdns_cname_primary_error_precedence`).
- `netdns_parse_u16` (`netdns.x:70-88`) accepts leading zeros and restricts
  values to `0..65535` (`netdns_parse_u16_examples`); empty, non-digit and
  overflow inputs return `invalid_data`.
- `netdns_resolver_lookup_ip` (`netdns.x:349-355`) strips a zone from a
  literal via `netip.addr_with_zone(ip, "")` before returning a singleton list;
  the model takes that cleaned value as `parseLiteral : Option Nat`.
- `command_line_value`/`command_line_option` (`command_line.x:337-352`,
  `414-429`) scan left to right and overwrite on every matching option, so the
  last matching option wins even when `provided = false`;
  `command_line_require_value` checks the last matching option's `provided`
  flag, whereas `command_line_integer_result` parses the last matching option
  without checking `provided`. These behaviours are reflected in `clValueAux`,
  `clOptionAux`, `command_line_value_last_wins` and the single-option cases.
- `sync3x_mpsc_sender_is_empty`/`is_disconnected` (`sync3x.x:718-720`) compare
  queue length to zero and negate the shared open flag;
  `sync3x_mpsc_receiver_same_channel` compares the backing queue arrays (modeled
  gap: pointer identity not represented).
- `flagmore_print_defaults` (`flagmore.x:487-497`) prints `"value"` when the
  usage placeholder is empty or literally `"value"`, and appends
  ` (default "<default>")` only for nonempty defaults.
- `syscall_lazy_dll_load` (`syscall.x:1599-1612`) returns immediately only
  when both `loaded` and `handle != 0`; otherwise it reloads by name and sets
  both on success, preserving the record on error.
- `winffi_mem_write_u64` (`winffi.x:156-162`) computes
  `low = value & 4294967295` and
  `high = (value / 4294967296) & 4294967295`, writes two little-endian u32s,
  and sums the written counts; the model proves decomposition for nonnegative
  `v < 2^64`.

## Honest gaps

- DNS transport (`_runtime_net_dns_lookup`), socket dialing, record splitting
  on `"|"` for MX/SRV, malformed-record error text, `parse_addr` errors, zone
  rejection and v4-in-v6 unmapping are abstract; `netdns_lookup_host`'s
  parseable-IP filter is not modeled (`netdnsLookupIp` returns host results
  unchanged). `netdns_lookup_raw` status-to-error mapping is abstract.
- `logging.x` formatting, escaping, field validation and level-code mapping
  remain in `ProofLedgerPlatformFS.md`; this file only adds ASCII lowercasing
  and level-name parsing (errors use empty model messages).
- Context constructor text for integers/booleans is modeled by shared decimal
  helpers; time, callbacks, cancellation and chain semantics remain covered by
  the existing ledgers and are not re-proved here.
- `atomic_ext.x` constructor theorems cover record field shaping only; mutex
  handles are opaque `Nat`s and the generic cell operation laws remain in
  `ProofLedgerPlatformSmallMore.md`/`ProofLedgerPlatformNetSync.md`.
- `sync_ext_map_range` releases the map lock before invoking callbacks; the
  snapshot is abstracted as a list and callbacks as pure Bool functions. The
  modeled "visited" list includes the first entry that returns `false`, since
  the source invokes `visit` on it before stopping.
- `sync3x.x` poison propagation and actual locking are abstract;
  `sync3x_mpsc_receiver_same_channel` pointer/array identity and channel
  iterators are not modeled. `threadx.x` spawn/join outcomes, condition waits,
  scheduler effects and full scope join error propagation remain abstract or in
  `ProofLedgerPlatformNetSync.md`; only the handle-list append/preserve branch
  and accessors are proved here.
- `sync.x` fixed-width overflow, hardware ordering and failure status paths are
  abstract; the add/CAS models are unbounded-`Int` value transitions.
  `sync_atomic_integer_compare_exchange_weak` delegates to the strong CAS in
  source (`sync.x:357-359`) but is not given a separate named theorem.
- `flagmore_print_defaults` full line layout (indentation, newlines, usage
  text, parse wrappers) is not proved; only placeholder selection and default
  suffix construction are modeled. The parser remains covered by
  the `PlatformDeep` section of `ProofLedgerPlatformFS.md`.
- `command_line.x` `has`/`count`/`values`/`option`/`option_pairs`/
  `spec_names`/`all_provided`/`usage` are not modeled beyond `clOption`; the
  integer lexer (`parse.integer`) is an abstract `parse : Str → Res Int`
  parameter in `command_line_integer_result_cases`, and `command_line_integer`
  fallback behaviour plus negative integer positional indices are gaps. Error
  messages are represented by empty model message text.
- `syscall.x` `LazyProc` lazy resolution, OID constants, fork-state helpers and
  Win32/POSIX loader FFI are not modeled; `syscall_load_library`'s nonzero
  handle rule is an external precondition on the abstract `load` function.
- `winffi.x` u64 split is proved only over `Nat` values below `2^64`;
  signed 64-bit wrapping, negative two's-complement masks, pointer/memory
  effects and FFI are outside the model. Other WinFFI helpers remain covered by
  `ProofLedgerPlatformFS.md`.
