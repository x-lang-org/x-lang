# Proof Ledger: StdlibDebugPlatformMore

**File:** `formal/XDesign/StdlibDebugPlatformMore.lean`
**Namespace:** `XDesign.Stdlib.DebugPlatformMore` (sub-namespaces `Rpprof`,
`Rtrace`, `SyncMore`, `OsMore`)
**Toolchain:** Lean 4.37.1 (core `Init` only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibDebugPlatformMore.lean
```
**Check result:** exit 0, no errors, no warnings. 45 `theorem` declarations; no
`sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` and no
`split_ifs`. The file is UTF-8 without BOM, LF line endings, with a trailing
newline. Only this file and this ledger were created; `formal/XDesign.lean`,
other Lean files, ledgers, and stdlib sources were not modified.
**Axiom check:** a temporary copy outside the repository appended `#print
axioms` for all 45 theorems and was checked with Lean 4.37.1 (exit 0). All
dependencies are subsets of `[propext, Classical.choice, Quot.sound]`: 21 depend
only on `propext`, 6 on `propext`/`Quot.sound`, 1 on
`propext`/`Classical.choice`, and 17 on all three; none depends on `sorryAx` or
any nonstandard axiom. Representative checks:
- `XDesign.Stdlib.DebugPlatformMore.Rpprof.labelSort_laws`: `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.DebugPlatformMore.Rpprof.labelMerge_laws`: `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.DebugPlatformMore.Rpprof.intern_laws`: `[propext, Quot.sound]`
- `XDesign.Stdlib.DebugPlatformMore.Rtrace.rtrace_recorder_push_laws`: `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.DebugPlatformMore.SyncMore.threadx_once_try_init_laws`: `[propext]`
- `XDesign.Stdlib.DebugPlatformMore.OsMore.command_line_integer_fallback_laws`: `[propext]`

## Relation to existing ledgers (overlap avoidance)

`ProofLedgerDebugFormats.md` already covers `zigdebug.x`, `zigdebug2.x`,
`zigllvm.x` and the other binary debug formats; `ProofLedgerCompatZigMoreG.md`
adds remaining `zigdebug`/`zigdebug2` helpers.  No `zigdebug` theorem is added
here because no uncovered pure gap was selected.

`ProofLedgerExtMop.md` sections 21–22 contain baseline shims for `rpprof.x`
(single label, pre-sort merge helper, encode/decode, value-key prefixes,
`pprofVarint`, builtin-name constants) and `rtrace.x` (event bytes, trim
helpers, default constants, recorder start/stop, write guard, escape, format,
next-id).  This file adds deeper, complementary laws not stated there:
ordering/nodup/last-wins for label sort/upsert/merge, string-table interning,
protobuf framing/omission/sample prefix, profile-count branch dispatch, label
search/visit and goroutine-label restore; rtrace state lifecycle, flight
recorder defaults including negative inputs, recorder start/stop list effects,
push suffix/length/byte-bound, emit guards, task/region end-once and cleanup,
trace line layout and write-to branching.

Platform coverage in `ProofLedgerPlatformNetSync.md`,
`ProofLedgerPlatformSmallMore.md`, `ProofLedgerPlatformSyncMore.md`,
`ProofLedgerPlatformFS.md`, and `ProofLedgerNetPath.md` is extensive (context
chains, sync atomics/cells/guards/Once/condition variables, thread builder and
barrier/LazyLock/OnceLock, flagmore parser/printing, logging formatting and
escaping, command-line validation/splitting/accessors, winffi load/lookup/call
and memory helpers).  This file targets only remaining uncovered pure slices:
runtime-status wrapper contracts for threadx/sync, `OnceLock` get-or-try-init
and take/get-mut, sync3x poison clearing and OnceLock/MPSC iterator wrappers,
value-level boolean atomics, command-line provided views/integer fallback/long
value step/view list functions, flag name/short predicates, stderr-logger
record shape, and winffi non-positive memory boundaries.  Existing theorem
statements are not repeated.

## Source under proof

All paths are relative to the repository root.

| Source file (lines) | Functions / records / choices modeled here |
| --- | --- |
| `stdlib/ext/debug/rpprof.x` (84–119, 125–160, 266–287, 289–329, 345–427, 631–644) | `rpprof_labels` dedupe/insertion sort (84–119), `rpprof_merge_labels` override+sort (125–160), `rpprof_label` linear lookup and `rpprof_for_labels` visit-prefix (266–287), `rpprof_state_set/remove_goroutine_labels`/`rpprof_do` restore (289–329), `rpprof_pb_uint`/`_varint`/`_bytes`/`_packed`/`_value_type`/`_sample` and `rpprof_intern` (345–427), `rpprof_profile_count` branches (631–644). |
| `stdlib/ext/debug/rtrace.x` (100–175, 188–211, 275–288, 292–330, 349–403, 407–482) | state start/stop and recorder list helpers (100–135), recorder set started/stopped and push trim (137–175), `rtrace_emit` (188–211), `rtrace_build_trace` lines (275–288), `rtrace_start`/`stop`/`is_enabled` (292–330), task end (357–368), region start/end/with-region (370–403), flight recorder constructor/start/stop/write-to (407–482). |
| `stdlib/platform/sync/context.x` (53–73, 89–95, 128–139, 249–251) | `context_root`/`background`/`todo` defaults (53–73), `with_cancel`/`with_cancel_cause` child aliases (89–95), `with_deadline_cause`/`with_timeout_cause` (128–139), `context_err` delegation to cause (249–251). |
| `stdlib/platform/sync/threadx.x` (83–109, 216–272, 376–423) | join/join-unit/detach status wrappers (83–109), condvar timeout/fence/atomic sub/and/or/xor wrappers (216–272), `threadx_oncelock_get_or_try_init` (376–399), `threadx_oncelock_take`/`into_inner`/`get_mut` (401–423). |
| `stdlib/platform/sync/sync3x.x` (220–225, 441–446, 514–534, 726–743) | mutex/RwLock poison flag clear (220–225, 441–446), OnceLock new-init/try-insert/get-mut-or-init/get-mut-or-try-init/wait (514–534), MPSC iterator constructors/next (726–743). |
| `stdlib/platform/sync/sync.x` (95–359, 208–239) | runtime result wrappers across mutex/RwLock/atomic/WaitGroup/Once/destroy functions (95–359), boolean atomic load/store/swap/compare-exchange (208–239). |
| `stdlib/platform/os/command_line.x` (180–256, 314–335, 337–352, 362–372, 464–478, 499–529) | `command_line_has`/`count`/`values` (314–335, 362–372), `command_line_value` last-wins scan (337–352), `command_line_integer` fallback (464–478), long/short value-consumption branch (180–256), `command_line_spec_names`/`all_provided`/`option_pairs` (499–529). |
| `stdlib/platform/os/flagmore.x` (173–212) | flag-name/short-name character admission predicates inside `flagmore_validate_flags` (177–193). |
| `stdlib/platform/os/logging.x` (56–58, 219–225) | `logging_stderr_logger` writer/level/prefix/timestamps shape (56–58), `logging_with_writer` field preservation (219–225). |
| `stdlib/platform/os/winffi.x` (164–188) | `winffi_mem_copy` and `winffi_mem_set` non-positive-length guards (164–180), `winffi_mem_alloc_zeroed` zero-size/null-pointer guard (182–188). |

Related error-kind definitions: `stdlib/core/lang/errors.x:8–96` supplies the
twelve error-kind codes; `errors_from_runtime(status, message)` maps
`status != 0` through `errors_kind_from_code(status - 1)`.

## Model conventions and assumptions

- `Str` and `Bytes` are `List Nat` of byte/character codes. `lit` lowers ASCII
  `String` literals via `toList.map Char.toNat`; concrete finite facts and
  examples use kernel `decide` only.
- `Res α` models `Result<T, Error>` with a numeric kind and message text.
  `runtimeErrKind status` mirrors `errors_from_runtime`: positive statuses
  `1..11` map to codes `0..10`, all other statuses to `other = 11`; status `0`
  is handled by the successful branch. Numeric statuses are `Int`.
- **rpprof keys:** label keys are abstract ordered identifiers `Key := Nat`
  for the sort/merge/upsert/search model; the string key codec and wire
  encoding are covered in `StdlibExtMop.lean`. Values remain `Str`.
  `SortedKeys` is adjacent nondecreasing key order; `keysNodup` is pairwise
  key distinctness; `keyMem` is first-match existence. `labelInsert` inserts
  before the first strictly greater key (equal keys go after), matching the
  source insertion loop; `labelSort` recursively inserts. `labelUpsert`
  replaces the first equal-key entry or appends; `upsertPairs` folds pairs in
  source order. `labelPreMerge` is `dropOverridden right left ++ right`, a
  recursive form of the source `left.filter` loop.
- **rpprof protobuf:** `pbVarint` is a fuel-indexed base-128 encoder;
  `pbUint`, `pbBytes`, `pbPacked`/`pbPackedPayload` are pure list appends
  matching the mutable `Bytes` writes. Framing theorems are stated for small
  tags/lengths (`< 128`) where a varint is one byte. `pbValueType` omits zero
  indices exactly as the source; `pbSample` writes packed field 1 `[1]` then
  packed field 2 values.
- `profileCount` takes an abstract `snap : Nat → Nat` GC snapshot, entry count
  and builtin name; builtin names are lowercase `lit` constants. `labelSearch`
  scans left to right; `rpprofLabel` returns `(value, true)` on hit and
  `([], false)` on miss. `labelForEach` returns the prefix of labels visited
  (including the first whose callback returns false). `rpprofDoWith` models the
  goroutine-label map as `Nat → Option Str`; it sets the thread entry during
  the body and restores the previous entry (or removes it) on both success and
  exceptional outcome, returning the outcome unchanged.
- **rtrace:** events/tasks/regions/recorders/states are immutable records with
  `Int` times and ids. `stateStart`/`stateStop` copy the source field resets.
  `isEnabled` is `enabled || 0 < recorders.length`. `newRecorder` maps
  `maxBytes`/`minAgeNs <= 0` to `10485760`/`10000000000`, handling zero and
  negative `Int` inputs. `recorderStart` either returns the source's
  `already_exists` error (code 2) or appends a started recorder to the state;
  `stopRecorder` removes by id and clears enabled/events. `dropAge` drops a
  front prefix while `offsetNs < newest - minAgeNs` (matching the source loop,
  which stops at the first non-old event); `trimBytes` drops front events while
  total modeled size exceeds `maxBytes`; `recorderPush` composes them and
  appends the new event before both trims. `emitState` appends a main event
  when the main trace is enabled and maps every enabled recorder through
  `recorderPush` with recorder-relative offsets. `durMsg` and `natToStr` /
  `intToStr` are simple decimal text models used only for event message shape.
  `taskEnd`, `regionStart`, `regionEnd`, and `withRegionModel` model the
  source's end-once/zero-id guards and cleanup. `traceLines` produces the four
  header lines plus one tab-separated line per event (message escaped like
  `rtrace_escape`). `flightWriteToModel` abstracts the write callback as
  `Bytes → Res Unit`; disabled snapshots return invalid-state code 10, and a
  successful write returns the trace byte count.
- **context:** `CtxRecordM` is an immutable context record whose parent chain is
  abstracted to an opaque `parentId : Option Nat`; `ctxRootMFields` fixes the
  all-default root record and `ctxChildM` the empty child template.
  `ctxBackgroundM`/`ctxTodoM` alias the root; `ctxWithCancelM`/
  `ctxWithCancelCauseM` alias `ctxChildM`; `ctxWithDeadlineCauseM` and
  `ctxWithTimeoutCauseM` set the deadline in the child; `ctxErrM` returns the
  cause option unchanged. Chain lookup/deadline/cancel/callback laws remain in
  the existing context ledgers.
- **sync:** runtime status wrappers return `Res.ok payload`/`Res.ok ()` exactly
  when `status = 0`, otherwise `Res.err (runtimeErrKind status) msg`.
  `onceGetOrTryInit` models `threadx_oncelock_get_or_try_init` over an
  `Option Nat` cell and an `init : Unit → Res Nat`; cached values ignore init.
  `onceTakeModel`/`onceGetMutModel` model take/into-inner clearing and get-mut
  readback. `PoisonCell` carries a cell list and poison flag; `poisonClear`
  clears only the flag. `sync3x_oncelock_*` models new-init and the
  get-mut-or-init/try-init/wait branches. `MpscIterM` preserves queue/open and
  `mpscIterNextIter` returns the queue head when nonempty. Boolean atomics are
  value-level sequential `load`/`store`/`swap`/`CAS` transitions (hardware
  memory order is abstracted; `sync.x` memory-order code tables remain in the
  existing ledger).
- **OS:** `CLOption` is a parsed option; `clHas`/`clCount`/`clValues` mirror
  the source loops for matching provided options. `clValueLastAux` scans left
  to right with an accumulator so the last matching option wins (matching
  `command_line_value`); `clIntegerModel` parses an abstract `parse : Str → Res
  Nat` and falls back on absence/parse error (matching `command_line_integer`,
  which does not check `provided`). `longValueStep` models the value/cursor
  branch of long-option parsing for takes-value and boolean options; error
  messages are simplified (`option requires a value` / `does not take a
  value`) with invalid-input kind 3. `clSpecNames`/`clAllProvided`/
  `clOptionPairs` are `map`/`filter` models of the source loops.
  `flagNameValid`/`flagShortValid` encode the character checks in
  `flagmore_validate_flags` (`-`, `=`, space and one-character short rules).
  `LoggerM` renames the source field `prefix` to `pfx` (Lean keyword) and
  models the stderr logger and writer update only. `winffiMemCopyModel`,
  `winffiMemSetModel`, and `winffiMemAllocZeroedModel` take abstract memory
  callbacks and prove only the `length <= 0` / null-pointer / non-positive-size
  guard result.
- `decide` is used only for closed concrete facts/examples (builtin-name
  distinction, varint/example bytes, flag character predicates, message/prefix
  constants). General laws are symbolic.

## Theorem list (45)

**`rpprof.x` (16):** `labelSort_laws`, `labelUpsert_laws`,
`upsertPairs_laws`, `labelMerge_laws`, `intern_laws`, `pbVarint_small`,
`pb_uint_small`, `pb_bytes_small`, `pb_packed_laws`, `pb_value_type_laws`,
`pb_sample_prefix`, `profile_count_branches`, `labelSearch_laws`,
`rpprof_label_contract`, `rpprof_for_labels_laws`, `rpprof_do_laws`.

**`rtrace.x` (13):** `rtrace_state_lifecycle`, `rtrace_is_enabled_iff`,
`rtrace_new_recorder_defaults`, `rtrace_recorder_start_laws`,
`rtrace_recorder_stop_laws`, `rtrace_recorder_push_laws`, `rtrace_emit_laws`,
`rtrace_task_end_laws`, `rtrace_region_start_laws`, `rtrace_region_end_laws`,
`rtrace_with_region_laws`, `rtrace_trace_lines_laws`,
`rtrace_flight_write_laws`.

**`context.x` / `threadx.x` / `sync3x.x` / `sync.x` (9):**
`context_root_alias_laws`, `threadx_status_wrappers_laws`,
`threadx_once_try_init_laws`, `threadx_once_take_laws`,
`sync3x_poison_clear_laws`, `sync3x_oncelock_variant_laws`,
`sync3x_mpsc_iter_laws`, `sync_atomic_bool_value_laws`,
`sync_result_wrapper_laws`.

**`command_line.x` / `flagmore.x` / `logging.x` / `winffi.x` (7):**
`command_line_provided_views_laws`, `command_line_integer_fallback_laws`,
`command_line_long_value_step_laws`, `command_line_view_functions_laws`,
`flagmore_flag_name_laws`, `logging_stderr_logger_laws`,
`winffi_mem_nonpositive_laws`.

## Key laws

- **Label sorting/upsert/merge (`rpprof.x`):**
  `labelSort_laws` proves insertion sort preserves length, yields `SortedKeys`,
  and preserves exact label membership (`x ∈ labelSort l ↔ x ∈ l`).
  `labelUpsert_laws` proves key-membership updates by
  `decide (k = p.key) || keyMem k l`, every post-upsert label is either the new
  label or preexisting, lookup of the new key returns its value, and lookups of
  other keys are unchanged. `upsertPairs_laws` proves pair-fold append
  composition, that the final pair's value always wins for its key, and that
  key-nodup inputs stay key-nodup. `labelMerge_laws` proves the merged label
  list is sorted, contains a key iff either input does, and retains every right
  label.
- **Interning and protobuf (`rpprof.x`):** `intern_laws` proves absent text is
  appended at the old length, interning is idempotent on its own result, and
  every result contains the text at an in-length index. `pbVarint_small` /
  `pb_uint_small` / `pb_bytes_small` prove one-byte varint and framed
  tag/length/payload equalities and length sums for small values;
  `pb_packed_laws` gives packed payload/length equations; `pb_value_type_laws`
  proves zero-index omission plus the concrete `[8,2,16,3]` encoding;
  `pb_sample_prefix` fixes the `[10,1,1]` field-1 prefix of a sample.
- **Profile counts and label context (`rpprof.x`):**
  `profile_count_branches` proves heap/allocs use `snap 6`, goroutine/
  threadcreate use `snap 9`, block/mutex use `0`, and other names use the entry
  count. `labelSearch_laws` characterizes miss as no matching key and hit as
  some matching label; `rpprof_label_contract` links the source pair result to
  label existence/value. `rpprof_for_labels_laws` proves the visited labels are
  a prefix of the input and all-true callbacks visit the entire list.
  `rpprof_do_laws` proves the temporary label is installed for the current
  thread, the previous map is restored pointwise, and the body outcome is
  preserved.
- **rtrace state and flight recorder:**
  `rtrace_state_lifecycle` fixes start/stop fields; `rtrace_is_enabled_iff`
  proves enabled or nonempty recorders; `rtrace_new_recorder_defaults` covers
  both zero and negative config values plus initial recorder fields;
  `rtrace_recorder_start_laws` shows already-enabled rejection and appends a
  started recorder when disabled; `rtrace_recorder_stop_laws` proves removal,
  disabled/cleared events, unchanged id, and recorder-list length monotonicity
  of removal. `rtrace_recorder_push_laws` proves pushed events are a suffix of
  old-events-plus-new, length grows by at most one, total modeled size either
  vanishes or fits `maxBytes`, and recorder identity/config fields are kept.
  `rtrace_emit_laws` proves the disabled guard is a no-op and enabled main
  trace appends the event with offset `now - startNs`.
- **rtrace task/region/trace output:** `rtrace_task_end_laws` and
  `rtrace_region_end_laws` prove once-only ending, guard behavior for ended or
  id-zero regions, emitted kind/category/task/duration fields, and idempotent
  second end; `rtrace_region_start_laws` covers disabled id-zero vs enabled
  allocation and next-id increment; `rtrace_with_region_laws` proves cleanup
  marks ended, preserves body outcome, and emits exactly one end event when
  enabled (zero when disabled); `rtrace_trace_lines_laws` fixes the four header
  lines and exact `4 + events.length` line count; `rtrace_flight_write_laws`
  proves disabled invalid-state error, enabled successful byte-count result,
  and write-error propagation.
- **Context aliases (`context.x`):** `context_root_alias_laws` fixes the root
  record defaults (empty name, no parent/cause/deadline, not cancelled/detached,
  empty values/callbacks), proves background and todo equal the root,
  `with_cancel`/`with_cancel_cause` return a fresh child template,
  `with_deadline_cause`/`with_timeout_cause` set that child's deadline, and
  `context_err` returns its cause unchanged.
- **Sync runtime wrappers/state (`threadx.x`, `sync3x.x`, `sync.x`):**
  `threadx_status_wrappers_laws` and `sync_result_wrapper_laws` prove all
  modeled status-wrapped operations return success payloads at status `0` and
  `Res.err (runtimeErrKind status) msg` otherwise. `threadx_once_try_init_laws`
  proves cached reads ignore init, empty-success stores/returns the value, and
  empty-error leaves the cell empty and propagates the error.
  `threadx_once_take_laws` proves take returns the old option, clears the cell,
  a second take is none, and get-mut reads without clearing.
  `sync3x_poison_clear_laws` proves poison clear sets the flag false, preserves
  cells, and is idempotent. `sync3x_oncelock_variant_laws` proves new-init
  stores some, get-mut-or-init/try-init return cached values or delegate on
  empty, and wait reads the cell. `sync3x_mpsc_iter_laws` proves iterator
  construction preserves queue/open and next returns the head or none.
  `sync_atomic_bool_value_laws` proves sequential load/store/swap/CAS success
  and mismatch transitions.
- **OS helper slices (`command_line.x`, `flagmore.x`, `logging.x`,
  `winffi.x`):** `command_line_provided_views_laws` proves `has ↔ 0 < count`,
  `values.length = count`, and `!has ↔ count = 0`. `command_line_integer_fallback_laws` proves absence returns fallback, and an appended last matching
  option parses to its number or falls back on parse error (nonmatching
  appended options leave the previous result). `command_line_long_value_step_laws` proves the four takes-value/has-inline cases including
  next-argument consumption and missing-value error.
  `command_line_view_functions_laws` proves spec-name/option-pair lengths and
  membership plus the provided-only filter laws. `flagmore_flag_name_laws`
  proves empty long names false, nonempty names accepted iff first char is not
  `-`/`=`, empty short names true, one-char short names accepted iff not
  `-`/`=`/space, and longer short names false. `logging_stderr_logger_laws`
  fixes stderr-logger fields and writer-update field preservation.
  `winffi_mem_nonpositive_laws` proves non-positive copy/set lengths return
  zero without invoking memory callbacks and non-positive size or null pointer
  alloc-zeroed returns the pointer unchanged.

## Honest gaps

- **rpprof:** Label keys are abstract `Nat` identifiers; real string
  lexicographic comparison and UTF-8/code-point ordering are not proved (string
  codec only in `StdlibExtMop.lean`). `rpprof_labels` odd-argument panic and
  flat argument-pair splitting are not modelled; `upsertPairs` models the
  sequential pair loop. `labelUpsert`/`labelSort` are not proved to be a
  permutation (only membership/length/sortedness/nodup), so stable-order
  details for equal keys and arbitrary duplicate inputs are outside the model;
  `labelPreMerge` uses `dropOverridden` instead of `List.filter` and
  `labelMerge_laws` proves key membership/sortedness/right retention but not
  exact left values after overrides. Protobuf framing is proved only for
  one-byte tags/lengths (`< 128`) and non-negative values; multi-byte varint
  tags, the source negative-value panic, packed value lengths beyond 127 bytes,
  gzip compression, and the full `rpprof_encode_profile` message order are not
  proved. `rpprof_intern` proves missing append, idempotence, membership and
  index bound, but not exact first-match index content for arbitrary
  preexisting duplicate tables. `rpprof_profile_text`, `rpprof_encode_profile_bytes` branch plans, profile registry maps, `rpprof_new_profile` validation,
  `rpprof_profile_add`/`remove`, CPU profile start/stop state and write-heap
  wrapper are not modelled. `rpprof_value_key` formatting is not modelled beyond
  the existing ExtMop prefix laws. `rpprof_do` abstracts throw/catch into an
  outcome value and uses an abstract map; no actual `maps` aliasing or thread
  scheduler is modelled. `labelForEach` collects a visited prefix rather than
  executing callbacks; current-goroutine-label decoding is not separately
  proved.
- **rtrace:** All clocks/offsets/durations are abstract `Int`s; monotonicity of
  event offsets is assumed by the source age-drop loop and not proved.
  `dropAge` duplicates the source's front-prefix loop (it stops at the first
  non-old event rather than filtering later out-of-order old events), so the
  age bound only gives suffix/length/byte-trim properties, not a global
  min-age invariant. `removeRecorderById` proves length monotonicity, not exact
  removal of every matching id; `rtrace_recorder_stop_laws` covers first-match
  removal behavior via the recursive helper. `rtrace_task_from_context`,
  `rtrace_new_task` next-id assignment, `rtrace_log`/`logf` wrapper guards,
  `rtrace_any_string`, `rtrace_next_id`, and the exact text/byte conversion of
  `rtrace_build_trace` are not separately proved; `traceLines` uses a simple
  decimal model and abstracts away `new_string_builder`/byte concatenation.
  `rtrace_stop` file writing and `rtrace_flight_recorder_count`/enabled
  accessors are trivial and not separately named. `flightWriteToModel` treats
  the built trace as an abstract byte list and the write result as `Res Unit`;
  actual IO errors, truncation, and `bytes.length` implementation are
  abstract.
- **Sync/platform:** For `context.x` only root/default and alias record shaping
  is proved; parent-chain value lookup, deadline/done/cause recursion,
  cancellation callbacks, timeout arithmetic and `without_cancel` remain in the
  existing context ledgers and are not repeated. Runtime thread creation/joining, locks, condition
  variables, mutex poisoning causes, scheduler effects and callbacks are
  abstract; status wrappers model only the pure status/payload branch and the
  numeric `runtimeErrKind` formula, not runtime error message content or actual
  hardware ordering. `OnceLock`/`LazyLock`/`PoisonCell`/`MpscIterM` use `Nat`
  placeholder payloads or lists and do not model shared mutable cell aliasing,
  blocking, channel buffer pointers, or concurrency. `threadx_scope`,
  `threadx_barrier`, `threadx_lazylock_force` and other OnceLock operations
  remain in existing ledgers and are not re-proved. `sync3x_mutex`/RwLock cell
  get/set/replace/with-mut methods are not added here; only poison clearing and
  the listed OnceLock/iterator slices. Boolean atomic value laws are sequential
  transitions, not hardware atomics or memory-order correctness.
- **OS/platform:** `longValueStep` models only value/cursor consumption and
  simplified messages; name splitting (`=`), spec lookup, duplicate-option
  checks, short-option parsing, missing-name errors, and full `parse` loop are
  not modelled (existing `StdlibNetPath.lean` covers validation/splitting and
  `StdlibPlatformFS.lean` covers flagmore parsing). `command_line_integer_fallback_laws` uses an abstract parser and does not model overflow/base
  parsing; `command_line_usage` formatting, `command_line_require_value`,
  `command_line_option`/`value` and `command_line_parse` default insertion are
  left to existing ledgers or uncovered. `flagmore_flag_name_laws` covers the
  character predicates but not duplicate-name/short rejection across a flag
  list (existing PlatformFS has examples/parser laws). `logging_stderr_logger_laws` covers record shape only; runtime `io.stderr` handle identity and all
  formatting/escaping/level logic remain in existing ledgers. `winffi_mem_nonpositive_laws` covers only non-positive/zero guard branches; actual
  pointer reads/writes, allocation, byte encoding, and platform FFI remain
  abstract or covered by existing Winffi ledgers.
- In general, allocation failure, GC movement, integer overflow beyond the
  modeled domains, process exits/panics, filesystem/OS/FFI behavior, and
  concurrency are outside the formal model.
