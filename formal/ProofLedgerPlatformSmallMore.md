# Proof Ledger: Platform Small Modules (Signal, PTY, Atomics, Context, User, Flags, Netfile, Netif)

**File:** `formal/XDesign/StdlibPlatformSmallMore.lean`
**Namespace:** `XDesign.Stdlib.PlatformSmallMore`
**Toolchain:** Lean 4.37.1 (core `Init` only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibPlatformSmallMore.lean
```
**Check result:** exit 0, no errors or warnings. 50 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` or `split_ifs`. Finite tables/examples use kernel `decide` only. File is UTF-8 without BOM, LF line endings, trailing newline.
**Axiom check:** a temporary copy appended `#print axioms XDesign.Stdlib.PlatformSmallMore.<name>` for all **50** theorems and was checked with Lean 4.37.1 (exit 0; temporary copy kept outside the repository). Results: 6 depend on no axioms; 10 only on `propext`; 5 only on `propext`/`Classical.choice`; 1 only on `propext`/`Quot.sound`; 28 on subsets of `[propext, Classical.choice, Quot.sound]` (all three). No theorem uses `sorryAx` or any nonstandard axiom. Representative checks: `signal_code_table` (none), `pty_size_valid_iff` (`propext`), `opt_eq_cases` (`propext`), `ctx_child_inherits_state` and `netif_select_ifaces_spec` (`propext`, `Classical.choice`, `Quot.sound`).

## Relation to existing ledgers (overlap avoidance)

`ProofLedgerPlatformFS.md` already models the `Signal` code/decode table and result
wrappers, `Pty` wait/`resize`/`write_all` models, `Flagx` constructor/accessor/
setter/global fields, and `User` current-user/lookup/group-id models.
`ProofLedgerPlatformNetSync.md` already models `Netfile` kind classification and
Unix remote name, `Netif` MAC normalization/find/family/dedupe/mask-ones/MTU,
`Atomic_ext` Nat-specific Option cells, and the `Context` chain lookup/deadline/
done/cause/cancel/after-func models. `ProofLedgerOS.md` covers environment and
platform records. This addendum deliberately targets complementary laws and
uncovered pure helpers in the same eight modules: signal name/operation tables
and operation-result routing; PTY dimension lattice and resize contract; generic
`Option` equality/CAS laws; context child inheritance, exact deadline cause,
callback-list ordering and timeout boundary; `user` colon splitting, passwd/group
line parsers, member-list trimming and group-id merging; `flagx` inverse handling
mapping/labels, accessor updates, callback-tag preservation and global state
transitions; `netfile` detailed branch plans, listener/packet plans and cleanup
counts; `netif` line parsing/defaults, full interface-selection specification,
interface record projection, mask parse boundary and entry-to-address shaping.
Where behavior is shared, the existing ledger remains the primary reference.

## Source under proof

All paths are relative to the repository root.

| Source file (lines) | Functions / records / choices modeled here |
| --- | --- |
| `stdlib/platform/process/signal.x` (15–80) | `Signal` (15–22), `signal_code` (24–33), `signal_watch`/`raise`/`pending`/`take`/`ignore`/`default` (35–80). |
| `stdlib/platform/process/pty.x` (32–174) | `PtyPair`/`PtyProcess` (32–45), `pty_process_wait` (72–82), `pty_resize` (100–115), `pty_read`/`write`/`close` (121–174). |
| `stdlib/platform/sync/atomic_ext.x` (13–133) | `AtomicRef`/`AtomicValue` (13–21), `atomic_ext_option_equal` (39–54), pointer/value constructors (56–102), load/store/swap/compare-and-swap (64–133). |
| `stdlib/platform/sync/context.x` (15–259) | records (15–31), errors and value constructors (33–51), root/child/without-cancel/with-value (53–159), callbacks/cancel (97–121), deadline/timeout (122–139), value/deadline/done/cause/err/after-func (161–259). |
| `stdlib/platform/os/user.x` (16–404) | records (16–27), group-id merge (154–190), `user_split_colon` (193–205), passwd/group line parsing (207–238), text-level find loops (282–328), `user_group_line_gid_if_member` (330–359), `/etc/passwd`/`/etc/group` boundaries (382–404). |
| `stdlib/platform/os/flagx.x` (12–190) | `ErrorHandling`/constants (12–20), records (22–44), `flagx_handling_code`/`new`/`init`/accessors (49–94), value/getter setters (96–149), global state (152–190). |
| `stdlib/platform/net/netfile.x` (19–303) | `NetfileConn`/`Listener`/`PacketConn` choices (19–34), invalid/fd/dup/type/unix-remote helpers (36–70), `netfile_file_conn` (72–185), `netfile_file_listener` (187–239), `netfile_file_packet_conn` (241–303). |
| `stdlib/platform/net/netif.x` (17–337) | records (17–42), `netif_fetch_entries` line parsing (44–86), `netif_interfaces` selection (197–221), `netif_interface_from_entry` (173–184), `netif_mask_from_text` (126–140), `netif_entry_to_addr` (258–277). |

## Model conventions and assumptions

- Text is `List Nat` of character codes; `Res α` is `Result<T, Error>` with a
  numeric error-kind code and message text. Error codes mirror `errors.kind_code`
  for the kinds used (`not_found`, `invalid_input`, `io_failure`, `interrupted`,
  `other`).
- Runtime, OS, clock, file-descriptor, socket-constructor, mutex and callback
  calls are abstract boundaries: their status/payload values are parameters or
  supplied functions, and only the surrounding pure branching, state transition
  and record shaping are proved. No runtime effect is assumed deterministic
  beyond the documented branch contract.
- Runtime status `status` maps to error kind via `if status > 0 then status - 1
  else other` and keeps the runtime message; status zero follows the success branch.
- `Signal` names are the six choice-constructor identifiers; `decodeSignal`
  is a model-side inverse for the numeric table. `signalRun` returns
  `unitOk` for watch/raise/ignore/default and `boolOk payload` for pending/take,
  or `failed (runtimeErrKind status) msg` on nonzero status.
- PTY size validity is `0 ≤ rows ≤ maxDim ∧ 0 ≤ cols ≤ maxDim`; Windows uses
  32767 and POSIX 65535 (the source's mutable `max_dimension`). `ptyResizeContract`
  checks bounds before the abstract runtime status and returns the source's
  `invalid_input` message.
- Atomic cells are modeled once generically over `α` with a supplied element
  equality `eq : α → α → Bool`; `atomicLoad`/`Store`/`Swap`/`casStep` model the
  lock-protected Option cell. Laws requiring equality behavior assume
  reflexivity or `eq x y = true ↔ x = y` as theorem hypotheses, never global
  axioms. `atomic_ext.x` has no memory-order parameter; the source's operations
  are mutex-guarded sequential transitions.
- Context chains are `List CtxFrame` with the current frame at the head and the
  root as `[emptyCtxFrame]`. `deadline`/`done`/`cause` are copied from the source
  recursion, including source ordering: own deadline, then detached check, then
  parent; `cause` checks local cancellation, then inherited deadline passed, then
  detached, then parent. Callbacks are represented by `List Nat` identifiers; a
  `cancelStep` returns the exact callback list that `context_run_callbacks`
  would invoke once. Clocks are supplied as `now`; `ctxWithTimeout` models
  `time.instant_add(monotonic(), timeout)` by integer addition `now + timeout`
  (no overflow model).
- User parsing uses a structurally recursive colon splitter that preserves empty
  fields (`""` splits to `[""]`, a trailing colon yields a final empty part).
  `parsePasswdParts`/`parseGroupParts` mirror the source's minimum field counts
  (6 and 3), empty username/gid checks and field projections; line wrappers reject
  empty/comment lines before splitting. `memberGid` captures the member-list scan:
  comma-separated fields, surrounding space trimming, and a nonempty-username
  guard. Group-id merge models the base runtime ids plus `account.gid` plus
  supplemental ids with append-if-absent semantics.
- Flagx models `FlagSet` with an abstract output handle (`2` for `io.stderr()`),
  error-handling enum, parsed flag, and an abstract usage-callback tag. Callback
  setters take an abstract `apply : Str → Res Unit`; on success the text is
  replaced, on error the record is unchanged, and callback tags are preserved.
  `FLAGX_GLOBAL` is modeled as pure state transitions on parsed/configured/tag
  fields.
- Netfile plans encode the pure branch decisions of `netfile_file_conn` and
  friends: socket type 1/5/2/3 and `family_code = 1` (Unix), the literal network
  labels (`unix`, `unixpacket`, `unixgram`), and the record's `connected` value
  (`true` for Unix stream/seqpacket, peer-connectivity for Unix datagram, UDP and
  raw IP). Runtime constructors/conversion errors are boundaries summarized in
  the ledger. Cleanup counts model the explicit `socket_close` on pre-constructor
  type/local-address failures after `netfile_duplicate_socket`.
- Netif entry parsing consumes a `|`-split field list with at least 9 fields:
  fields 1/2/8 go through a local signed-decimal parser defaulting to `0`, family
  field 3 is lowercased, and remaining fields are preserved. `selectIfaces`
  models `netif_interfaces` deduplication/filtering: skip `multicast` and already
  seen indices, keep first occurrences. Mask text and address conversion are
  parameterized by abstract parse/mask/ones callbacks matching the source's
  `parse_ip`/`netif_mask_from_text`/`netif_mask_ones` boundaries; string rendering
  of mask ones uses the modeled signed decimal renderer.

## Theorem list (50)

**Signal (6):** `signal_name_injective`, `signal_code_table`,
`decode_signal_out_of_range`, `signal_run_failed_all_ops`,
`signal_run_bool_ops`, `signal_run_unit_ops`.

**PTY (6):** `pty_max_dim_windows_le_posix`, `pty_size_valid_iff`,
`pty_size_valid_windows_subset_posix`, `pty_size_valid_examples`,
`pty_resize_contract_invalid`, `pty_resize_contract_valid`.

**Atomic_ext (6):** `opt_eq_cases`, `opt_eq_true_iff`, `opt_eq_self`,
`cas_step_success_iff`, `cas_step_failure`, `atomic_cell_laws`.

**Context (6):** `ctx_child_inherits_state`, `ctx_with_deadline_done`,
`ctx_deadline_exceeded_cause`, `ctx_cancel_runs_callbacks_exact`,
`ctx_after_func_enqueue_then_cancel`, `ctx_with_timeout_zero_immediate`.

**User (8):** `split_colon_length`, `split_colon_no_colon`,
`parse_passwd_parts_accept`, `parse_passwd_line_rejects`,
`parse_group_parts_line`, `member_gid_spec`, `find_user_by_name_none_iff`,
`merge_group_ids_spec`.

**Flagx (6):** `flag_handling_decode`, `flag_handling_label_injective`,
`flag_fs_new_accessors`, `flag_fs_update_sequence`,
`flag_value_getter_set_tags`, `flag_global_state_laws`.

**Netfile (6):** `netfile_conn_plan_stream`, `netfile_conn_plan_seqpacket`,
`netfile_conn_plan_datagram`, `netfile_conn_plan_raw_and_unknown`,
`netfile_listener_packet_plan`, `netfile_unix_remote_and_cleanup`.

**Netif (6):** `netif_entry_from_parts_accept`,
`netif_entry_parts_reject_and_parse_defaults`, `netif_select_ifaces_spec`,
`netif_interface_from_entry_spec`, `netif_mask_from_text_spec`,
`netif_entry_to_addr_spec`.

## Key laws

- **Signal table and routing:** `signal_name_injective` proves the six names
  uniquely identify the choice values; `signal_code_table` fixes codes 0..5;
  `decode_signal_out_of_range` proves decoding is `none` above 5. The three
  `signal_run_*` laws show nonzero runtime status yields the mapped runtime
  error for every operation, status zero yields the payload for `pending`/`take`,
  and the four unit operations ignore payload.
- **PTY sizing:** `pty_size_valid_iff` states the exact bounds predicate;
  `pty_max_dim_windows_le_posix` and `pty_size_valid_windows_subset_posix` prove
  every Windows-valid window is POSIX-valid; examples pin 32767/32768 and
  65535/65536 boundaries and rejection of negative dimensions. The two contract
  laws show invalid dimensions never reach the runtime, while valid dimensions
  succeed on status zero and propagate runtime error otherwise.
- **Generic atomics:** `opt_eq_cases` gives the constructor case table;
  `opt_eq_true_iff` and `opt_eq_self` connect `optEq` to equality under stated
  hypotheses; `cas_step_success_iff` and `cas_step_failure` characterize CAS by
  the equality result and show success writes desired/failure preserves the cell;
  `atomic_cell_laws` bundles load/store/swap observations and CAS of the current
  value.
- **Context state:** `ctx_child_inherits_state` proves a child inherits parent
  deadline and done status, and carefully records a precedence subtlety: cause
  equals the parent's cause only when the parent's deadline has not passed;
  when the inherited deadline has passed, the child's own cause is the deadline
  error even if the parent was cancelled (source checks deadline before parent
  cause). `ctx_with_deadline_done` gives the exact cutoff (`now ≥ deadline`
  true, `now < deadline` inherits parent); `ctx_deadline_exceeded_cause` fixes the
  deadline error record; cancel laws return the exact stored callback list on
  first cancellation and none on a second; after-func on a non-done context
  appends the callback, and cancellation then returns callbacks in append order;
  a zero timeout is immediately done with the deadline error.
- **User parsing/lookup:** `split_colon_length` proves the part count equals the
  colon count plus one; `split_colon_no_colon` proves the no-colon identity;
  passwd/group laws establish minimum field counts, nonempty username/gid checks,
  exact record field mapping, and comment/empty/short-line rejection. Member-list
  laws prove `memberGid` returns `some gid` iff the username is nonempty and
  appears as a trimmed comma-separated field (with concrete trimmed examples),
  and fail on empty gid/username. `find_user_by_name_none_iff` characterizes
  lookup failure as absence of a matching username. `merge_group_ids_spec`
  characterizes merged membership and bounds merged length by base plus one plus
  supplemental count.
- **Flagx state/value contracts:** `flag_handling_decode` gives codes/round-trip
  and out-of-range `none`; labels are injective; new/default and accessor laws
  match `flagx_new`; the update-sequence law shows `set_output`/`set_parsed`
  last-writer behavior and `init` resetting name/parsed/handling while preserving
  output and usage tag. Setter laws preserve record tags and update text exactly
  on success while preserving the record on error; global laws cover initial
  state, read-after-write, sticky configured flag, and commutation of parsed and
  usage stores.
- **Netfile plans:** stream/seqpacket/datagram/raw/unknown laws enumerate
  accepted and rejected socket-type/family cases, literal network labels, and
  the record `connected` value; listener/packet laws cover the listener labels
  (`unix` vs `unixpacket`) and that packet connections require type 2; remote and
  cleanup laws prove connected Unix peer path extraction/empty fallback on
  disconnection/error and exact explicit-close counts on post-duplicate failures.
- **Netif parsing/selection/records:** entry accept/reject laws show nine-field
  acceptance, short-field rejection, field positions, integer defaulting on parse
  failure and family lowercasing. `netif_select_ifaces_spec` proves soundness
  (every selected entry is from the source and non-multicast), completeness (every
  requested index with a non-multicast source entry appears in the selection),
  and `Nodup` of selected indices. Interface projection laws preserve
  name/flags/index/hardware and select entry MTU when positive, lookup MTU when
  non-positive. Mask parsing laws preserve octets on success and yield empty on
  failure; entry-to-address laws reject non-IPv4/IPv6 and parse failure and
  construct the `ip+net` network name and `ip/ones` text on success.

## Honest gaps

- **Signal:** hander installation, atomic pending flags, `pending`/`take`
  clearing behavior and asynchronous signal safety are runtime effects; only the
  status/payload routing contract is modeled. The six signals are the documented
  cross-platform subset; no other OS signal numbers are claimed.
- **PTY:** descriptor ownership, `/dev/ptmx`/ConPTY behavior, `pty_open`/`pty_spawn`
  payload tuples, wait status kind decoding beyond the source branch, read/write
  blocking and EOF semantics, and IO-handle aliasing are abstract boundaries.
  `pty_write_all` is covered by the existing PlatformFS ledger and not re-proved.
- **Atomic_ext:** native mutex acquisition/release failures (`_runtime_fail`),
  blocking/scheduling, pointer identity and garbage collection are not modeled.
  There is no memory-order argument in `atomic_ext.x`; `sync.x` memory-order
  mappings are already covered in `ProofLedgerPlatformNetSync.md`. Generic
  equality laws rely on hypotheses about `eq`, not on a global extensionality or
  axiom; concrete `==` behavior for arbitrary X values is outside the model.
- **Context:** callback bodies and side effects are replaced by identifier lists;
  exact ordering of callback execution is represented by the returned list, not
  by executing functions. `Instant` arithmetic is modeled with mathematical
  integers, so clock overflow/TTL saturation is not covered. `CtxVal` value
  constructors (`context_text_value` etc.) are represented in the model but not
  given separate theorem entries; parent-pointer aliasing/cycles and concurrent
  cancellation races are not modeled. Value lookup/deadline/done/cause basics are
  intentionally left to the existing PlatformNetSync ledger.
- **User:** `/etc/passwd`, `/etc/group`, OS uid/gid/groups and environment reads
  are abstractions. Text-level splitting into lines with trailing `\r` removal
  and `user_parse_passwd_text`/`group_text` loops are not separately proved;
  `parsePasswdParts`/`parseGroupParts` operate on already colon-split fields.
  `user_group_line_gid_if_member`'s line framing (comment/short/parts[2] checks)
  is represented by `memberGid` plus the parser laws rather than a separate
  full-line model; malformed lines with fewer than four fields are covered by
  parser rejection, not by a dedicated `groupMemberParts` theorem. Numeric
  string conversion/comparison of runtime group ids is abstracted as base string
  lists. Unicode/UTF-8 account names are outside the byte-code model.
- **Flagx:** there is no flag registry, argument tokenizer or default-printing
  formatter in `flagx.x` (default usage is a no-op placeholder), so parsing and
  formatting of command-line arguments are not modeled. Callback invocation is
  abstract (`apply`), and output writer values are abstract handles. The labels
  proved injective are model names matching the source constructor identifiers,
  not additional runtime output. Global mutation concurrency is not modeled.
- **Netfile:** fd extraction, `_runtime_socket_dup`, `get_option_int`, `get_addr`
  and `tcp_conn_from_fd`/`udp_conn_from_fd`/`tcp_listener_from_fd` conversions are
  abstract; plans describe accepted branch shapes and invalid preconditions, not
  conversion failures or fd leaks on constructor error paths. `Netfinal*` record
  details beyond kind, network label and `connected` (closed/unlink/bound path,
  keepalive configs, timeouts) are not proved. Cleanup laws cover explicit
  post-duplicate `socket_close` on type/local-address lookup errors only.
- **Netif:** `_runtime_net_interfaces`, `parse.integer`, `parse_ip`,
  `netif_normalize_mac`, `netif_mask_from_text`, `netif_mask_ones` and
  `netsock.interface_mtu` are abstract boundaries or already covered in the
  existing ledger; only the line-to-entry shaping, selection specification,
  interface projection, mask result boundary and entry-to-address shaping are
  proved here. Actual `|`/newline splitting of runtime lines, interface ordering
  beyond first-occurrence dedupe, multicast-address collection,
  `netif_interface_by_name/index` error messages, and malformed-byte handling are
  not separately modeled. `intToStr` is the file-local decimal renderer used for
  the derived address text, not a proof of the X runtime's `string(integer)`.
