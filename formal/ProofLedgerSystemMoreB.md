# Proof Ledger: StdlibSystemMoreB

**File:** `formal/XDesign/StdlibSystemMoreB.lean` (1778 lines)
**Namespace:** `XDesign.Stdlib.SystemMoreB` (sub-namespaces `RuntimeExtMoreB`,
`GoPrinterMoreB`, `GoFstestMoreB`, `GoRuntimeMoreB`, `ExecExtMoreB`,
`GoWinFfiMoreB`, `GoSysWinMoreB`, `GoSysWin2MoreB`)
**Toolchain:** Lean 4.37.1 (core `Init` only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibSystemMoreB.lean
```
**Check result:** exit 0, no errors, no warnings. The file is UTF-8 without BOM,
LF line endings, with a trailing newline. Only this file and this ledger were
created; `formal/XDesign.lean`, existing Lean files/ledgers, and `stdlib/`
sources were not modified; no commit or push was made.
**Checks:** 49 `theorem` declarations (`grep -c theorem` = 49;
`grep -c '^theorem '` = 49); no unfinished proof, user-declared assumption,
`native_decide`, `List.set`, or `split_ifs` in the Lean file. Finite checks use
the kernel `decide` only; conditional proofs use `by_cases` with
`ite_eq_left`/`ite_eq_right`, and arithmetic uses `omega`.
`#print axioms` on eight representative theorems (temporary checker under
`C:/Users/ixion/workspace/tmp/`, removed afterwards) reports only subsets of
`[propext, Classical.choice, Quot.sound]`:
- `RuntimeExtMoreB.runtimeExt_cleanupRunLocals_laws`: `[propext, Quot.sound]`
- `GoPrinterMoreB.goprinterBlock_laws`: `[propext, Classical.choice, Quot.sound]`
- `GoFstestMoreB.gofstestReadFile_laws`: `[propext, Classical.choice, Quot.sound]`
- `GoRuntimeMoreB.goruntimeProfileRecord_laws`: `[propext, Classical.choice, Quot.sound]`
- `ExecExtMoreB.execReadAll_accumulates`: `[propext]`
- `GoWinFfiMoreB.gowinffiRead_guards_laws`: `[propext]`
- `GoSysWinMoreB.gosyswinEnvParse_laws`: `[propext]`
- `GoSysWin2MoreB.gosyswin2RegQueryGate_laws`: `[propext, Classical.choice, Quot.sound]`

## Existing coverage checked (non-duplication)

The following ledgers and actual Lean files were inspected before selecting
slices:

- `formal/ProofLedgerSysDebugMore.md` / `StdlibSysDebugMore.lean`: covers
  `binmax`, `buildinfo`, `rcover`, `goplugin`, `synctest`, `testx`, `profile`,
  `progressx`, `rmetrics`, `rdebug`; none of the modules below is in it.
- `formal/ProofLedgerCompatGoMoreC.md`, `...D.md`, `...E.md` and actual Lean
  files: `GoMoreC` covers Go rand/tmpl/expvar/token/sym/fmtx/constant and the
  gowinffi/gosyswin/gosyswin2 layout/guard subsets (struct layouts, env layout,
  result classification, account guards, net-user pointers, capacity limits);
  `GoMoreD` covers sort/log/bytes/strconv/rand; `GoMoreE` covers goruntime
  profile-state fields, frame cursor, `func_file_line`, pbuf uint/bytes/packed
  layout, duration/period, gowinnet service-port/resolve/list guards, gowinffi
  error/library/lazy-proc/call-arity, gosyswin set-file-time/duplicate-handle/
  device-io/process-times, and gosyswin2 retry/convert-error/token layout.
  This file adds complementary pure slices: goruntime CPU profile start/record
  gates and sample-weight clamps; gowinffi read guards and callback arity/status;
  gosyswin environment parsing and startup-info error gate; gosyswin2 registry
  query gate/copy clamp/grow and final-error laws.
- `formal/ProofLedgerExtMop.md` / `StdlibExtMop.lean`: has runtime_ext baseline
  shims (version/compiler/cgo, profile-rate set, GOMAXPROCS set/keep/avail,
  cleanup add and stop cases, TLS lock cases, mem-in-use add); it also models
  many unrelated `ext/*` modules. This file targets uncovered runtime_ext slices
  (Pinner, MemStats snapshot/pause-copy, cleanup mark/run locals and state,
  synthetic profile records/containers, type-assertion error kind/message).
- `formal/ProofLedgerPlatformSmallMore.md`: signal/pty/atomic/context/user/flagx/
  netfile/netif; no overlap.
- `formal/ProofLedgerPlatformNetSync.md` / `StdlibPlatformNetSync.lean`: has a
  large runtime_ext section (identity, goroot, GOMAXPROCS, cleanup add/stop/
  clear-pending/runnable-count, lock/unlock, profile settings/trace, mem-record
  in-use, panic/error/type-assertion text) and goruntime parse/normalize/pc/
  symbolized/intern/find/pbuf/frames, gowinnet sockaddr/list/state, gowinffi
  readers/error/library/call, gosyswin console/env-layout/startup-cb/argv/exec,
  gosyswin2 SID/DNS. Those statements are not repeated. The complementary parts
  here are: runtime_ext Pinner and MemStats fields/copy loop, cleanup items being
  marked runnable->ran in the loop (PlatformNetSync only counts and clears the
  list), synthetic profile record containers, and the type-assertion error kind
  `3` rather than only message text; the general cleanup-stop law adds field
  preservation and sticky-false behavior beyond the three specialized cases;
  goruntime `cpu_profile_start`/`record` state/error gates; gowinffi pointer and
  nonpositive-units guards for the read helpers plus callback arity 4/status
  mapping; gosyswin environment string list parsing/offset and startup-info
  error gate; gosyswin2 registry-query copy clamp/grow/gate/final error.
- `formal/ProofLedgerPlatformFS.md` / `StdlibPlatformFS.lean` and
  `ProofLedgerHTTPPlatformMore.md` / `StdlibHTTPPlatformMore.lean`: cover
  exec_ext spawn/wait/try-wait/status/error/environ/signal/pipes/field setters/
  start-group and generic wait/try-wait models. Neither defines the read-all
  accumulation loop (`exec_ext_read_all_stdout`/`stderr`) nor the
  `exec_ext_command_context` error/registration guard proved here. PlatformFS's
  `winffi.x` little-endian memory helpers concern `stdlib/platform/os/winffi.x`,
  not `stdlib/ext/system/gowinffi.x`; the gowinffi read/callback contracts here
  are new.
- `formal/ProofLedgerCompatGo2.md` / `StdlibCompatGo2.lean` and
  `StdlibCompatGoReflectMore.lean`: Go2's `GoPrinter` covers config/unit/indent/
  ident-names/expr-list/import-spec; its `GoFstest` covers mode bits, slash
  split, starts-with and pattern-valid examples. GoReflectMore's `GoFstestMore`
  covers `split_compat`, first child segment, child-prefix scan and pattern
  validation. Its ledger prose also lists goprinter `comment_lines` etc., but the
  actual Lean file contains no goprinter definitions or theorems beyond a
  comment mention (verified by searching the file); the goprinter combinator
  slice below therefore fills an actual gap rather than duplicating code. No
  standalone unit/indent/ident-names/expr-list/import-spec theorem from Go2 is
  repeated; the gofstest map-FS read/stat/search/file-info/glob contracts are
  new.

## Source under proof

All paths are relative to the repository root.

| Source file (lines) | Functions / records / model targets |
| --- | --- |
| `stdlib/ext/system/runtime_ext.x` (573) | `MemStats`/`RuntimeExtMemStatsSize` records (50-95), `runtime_ext_new_mem_stats` (97-107), `runtime_ext_read_mem_stats` (109-136), `Pinner`/`runtime_ext_new_pinner`/`runtime_ext_pinner_pin`/`..._unpin` (161-176), `runtime_ext_type_assertion_error`/`..._error_string`/`..._runtime_error` (258-270), `Cleanup`/`RuntimeExtCleanupState`/`cleanup_state_store`/add/`cleanup_set_stopped`/`cleanup_stop`/`cleanup_mark_ran`/`runtime_ext_run_cleanups` (279-350), `StackRecord`/`BlockProfileRecord`/`MemProfileRecord` accessors (484-520), `runtime_ext_current_thread_stack` (522-526), `runtime_ext_gomaxprocs_value` (528-530), `runtime_ext_mem_profile`/`block_profile`/`mutex_profile`/`thread_create_profile`/`goroutine_profile` (532-566). |
| `stdlib/ext/compat-go/goprinter.x` (508) | `GoPrinterConfig`/default (21-34), `goprinter_repeat` (36-44), `goprinter_unit` (46-54), `goprinter_indent` (56-62), `goprinter_comment_lines` (64-73), `goprinter_comment_group` (75-83), `goprinter_opt_doc` (85-92), `goprinter_opt_expr` (98-105), `goprinter_field_list` (129-142), `goprinter_block` (148-161), `goprinter_clause_body` (234-245), `goprinter_block_contents` (247-265), `goprinter_switch` (267-279), `goprinter_type_switch` (281-289), `goprinter_for` (291-332), `goprinter_range` (334-361), `goprinter_gen_decl` (375-392), `goprinter_spec` (403-416), `goprinter_import_spec` (418-425), `goprinter_func_decl` (453-472, prefix-trimming part), `goprinter_file_with` (474-491), `goprinter_fprint` (493-500), `goprinter_print` (506-508). String line splitting models `strings.split(text, "\n")` in `stdlib/core/text/strings.x:107-132`. |
| `stdlib/ext/compat-go/gofstest.x` (867) | mode constants (19-21), records (35-61), constructors (63-93), error (95-97), `is_dir_mode`/`is_symlink_mode` (99-105), `resolve` (121-182, abstracted), `split_compat`/`split_slash`/`has_child_prefix`/`starts_with` (184-238, covered elsewhere), `list_dir`/`list_dir_sorted` (240-341, abstracted), `dir_mode_for` (343-352), `map_fs_open` (354-404), `map_fs_read_file` (406-433), `map_fs_read_dir` (435-466), `file_info`/`synth_info` (468-486), `map_fs_stat` (488-513), `map_fs_lstat` (515-534), `map_fs_read_link` (536-562), `all_names` (564-588), `contains_text` (590-599), `pattern_valid` (601-630, covered elsewhere), `map_fs_glob` (632-650), `map_fs_sub` (652-698), `open_file_read` (700-717), `open_file_close` (719-723), `test_fs` (725-867). |
| `stdlib/ext/system/goruntime.x` (773) | `GoruntimeProfileState` (100-119), `goruntime_state_begin` (125-136), `goruntime_state_add_sample` (138-149), `goruntime_cpu_profile_start` (434-446), `goruntime_cpu_profile_record` (448-469), sample/start/stop wrappers (471-487). |
| `stdlib/platform/process/exec_ext.x` (565) | `ExecCmd` (17-34), `exec_ext_read_all_stdout` (105-122), `exec_ext_read_all_stderr` (124-141), `exec_ext_command_context` (442-465). |
| `stdlib/ext/system/gowinffi.x` (1133) | `gowinffi_read_wstr` (192-195), `gowinffi_read_utf16` (197-205), `gowinffi_read_cstr` (217-220), `gowinffi_new_callback_arity`/`new_callback`/`new_callback_cdecl`/`callback_release` (938-956), `gowinffi_read_utf8` (1119-1125), `gowinffi_read_wide` (1127-1133). |
| `stdlib/ext/system/gosyswin.x` (1101) | `gosyswin_get_environment_strings` (121-148), `gosyswin_get_startup_info` (184-217). |
| `stdlib/ext/system/gosyswin2.x` (1166) | `gosyswin2_reg_query_value_ex` (744-809). |

## Model conventions and assumptions

- **Shared:** strings/bytes are `List Nat` of character/byte codes (`strC` maps
  Lean literals; finite checks use `decide`). `Int` models runtime integers,
  `Nat` models nonnegative lengths/offsets/modes/bit patterns. `Except` models
  `Result` with small numeric-kind error records; `Option` models optional
  records. Mutation is represented by state-in/state-out or returned updated
  records. Runtime, OS, FFI, memory, file and callback effects are abstract
  parameters or gaps; no runtime effect is assumed beyond the documented branch
  behavior.
- **`RuntimeExtMoreB`:** `RlError.kind` uses `errors.kind_code` numeric tags
  (`invalid_input = 3`); the assertion message is rendered with an already
  rendered `valueText` plus `target`. `GCSnapM` mirrors the snapshot indices read
  by source: [0] num GC, [1] pause total, [2] last GC, [3] alloc, [4] total
  alloc, [5] next GC, [6] heap objects, [9] live thread/goroutine count (indices
  7-8 are unused by the modeled fields); `MemStatsM` is the subset of
  `MemStats` updated by `read_mem_stats` plus `sys`/`debugGc` preservation
  witnesses. `reCopyInts` is the functional push-loop used for `pause_ns` and
  `pause_end`; `runtimeExt_copyPauseLoop_eq` proves it returns `acc ++ xs`.
  Cleanup items are immutable values updated by `reCleanupMarkRan`/`reCleanupStep`
  inside a structural loop; `run_cleanups` clears the pending list while
  retaining `nextId`. Pinner is the list of pinned values. Profile records are
  synthetic single/empty lists exactly as returned by the source.
- **`GoPrinterMoreB`:** strings use literal X output semantics (`{{`/`}}` in X
  source are single literal braces, so block delimiters are `"{" + "\n"` and
  `"}"`). `gpModeUsesSpaces` tests bit 4 (`GOPRINTER_USESPACES`). `gpUnit`
  mirrors `tabwidth <= 0` as `tabwidth = 0` on `Nat` and picks spaces (8 for zero
  width) or tab. `gpSplitLines` models `strings.split(text, "\n")` preserving
  empty pieces, including a trailing empty piece. Statement/expression/spec
  rendering (`goprinter_stmt`, `goprinter_expr`, `value_spec`/`type_spec`
  bodies, declaration renderers) are abstract functions or `GpSpecNode`
  constructors; the theorems prove the printer combinators' exact string layout,
  branch selection, joining, indentation placement, prefix trimming, newline
  fixing, and Fprint/Print dispatch. `gpIndent`/`gpUnit` are shared definitions,
  not re-proved as standalone laws (Go2 already covers them).
- **`GoFstestMoreB`:** `GFMapFS.files` is an association list; `gfLookup`
  returns the first matching key (map order abstracted). `valid` path predicate,
  `resolve`, `childPrefix`, `listDir`, `baseName`, and `matchPath` are supplied
  callbacks matching the source's `iofs`/`path`/directory helpers. Error kinds
  are `not_found = 0`, `invalid_input = 3`, `invalid_data = 4` with source
  message text; `GFError`/`GFFileInfo`/`GFOpenFileM` mirror the fields relevant
  to the proved branch laws. `gfOpenFileRead` uses `Nat` offset and
  `maxBytes` (a negative source `max_bytes` is represented by the zero guard),
  slices with `drop`/`take`, and clamps the new offset to
  `min length (offset + maxBytes)`. `gfReadLink` treats file data as already
  valid UTF-8 text and returns it as `List Nat`; `gfGlob` takes pattern validity
  and path matching as parameters and filters names.
- **`GoRuntimeMoreB`:** `GrProfileStateM` holds `active`, start/last wall/cpu
  times and the two sample-weight lists. `grProfileStart` models the active
  guard (`already_exists`, kind 2) and otherwise writes the begin fields with
  fresh empty weight lists; `grProfileRecord` models the inactive guard
  (`invalid_state`, kind 10), the `skip < 0 -> 0` normalization passed to the
  abstract `_runtime_profile_record` callback, propagation of its error, and on
  success the CPU (`max 0`) and wall (`max 1`) weight calculations plus appending
  and last-time updates. `goruntime_ensure_symbol_path` and
  `_runtime_profile_reset` are abstracted; timings are parameters.
- **`ExecExtMoreB`:** `ExecReadChunk` models each 65536-byte read result:
  `chunk data` (empty data terminates the loop, mirroring `bytes.length(data) ==
  0`), or `fail err` (runtime error propagated). `execReadAllAux` accumulates
  chunks in order; list exhaustion is treated as termination (fuel proxy).
  `execCommandContext` models context-error short-circuit, `exec_ext_start`
  error propagation, and successful `context.after_func` installation as a
  boolean `true` in the returned pair; the actual kill callback is abstract.
- **`GoWinFfiMoreB`:** `ffiReadCstr` models both `read_cstr` and `read_wstr`
  (pointer-zero guard then runtime read); `ffiReadUtf16` guards
  `pointer == 0 or units <= 0` then decodes a `Result` supplied as a callback;
  `ffiReadUtf8` models both `read_utf8` and `read_wide` (pointer-zero guard,
  status `0` success selecting payload, otherwise empty). `ffiCallbackStatus`
  maps status `0` to `ok payload` and nonzero via `mkErr`; `ffiNewCallback` and
  `ffiNewCallbackCdecl` pass arity 4; release is modeled by the same status map.
- **`GoSysWinMoreB`:** `gsStartupInfoResult` captures the `result.r1 == 0 and
  result.errno != 0` error gate (`errno` passed through) and otherwise returns
  the read info payload. Environment parsing models the loop over NUL-terminated
  wide strings as a list of nonempty `Str` entries followed by the `[]`
  sentinel; `gsEnvOffset` advances by `(length + 1) * 2` per entry; block `0`
  yields error `1` when errno is zero and `errno` otherwise.
- **`GoSysWin2MoreB`:** registry query models the first-call rejection
  (`firstRc != 0 /\ firstRc != 234`), capacity cap `67108864` (reject code 87),
  copy clamp `min actual capacity`, capacity growth only when
  `capacity < needed <= 67108864`, and final error default (`0 -> 2`). The
  four-attempt retry loop and buffer allocation/read/free calls are abstracted.

## Theorem list (49)

**`RuntimeExtMoreB` (11):** `runtimeExt_typeAssertionError_contract`,
`runtimeExt_pinner_laws`, `runtimeExt_newMemStats_defaults`,
`runtimeExt_copyPauseLoop_eq`, `runtimeExt_readMemStats_fields`,
`runtimeExt_cleanupStop_laws`, `runtimeExt_cleanupMarkRan_laws`,
`runtimeExt_cleanupRunLocals_laws`, `runtimeExt_runCleanupsState_laws`,
`runtimeExt_memProfile_laws`, `runtimeExt_profileContainers_laws`.

**`GoPrinterMoreB` (17):** `goprinterSplitLines_no_newline`,
`goprinterCommentLines_single`, `goprinterCommentLines_example`,
`goprinterCommentGroup_laws`, `goprinterOpt_laws`, `goprinterFieldList_laws`,
`goprinterBlock_laws`, `goprinterClauseBody_laws`, `goprinterSwitch_laws`,
`goprinterFor_laws`, `goprinterRange_laws`, `goprinterSpec_laws`,
`goprinterGenDecl_laws`, `goprinterStripFunc_laws`,
`goprinterFileAppend_laws`, `goprinterFileWith_laws`, `goprinterFprint_laws`.

**`GoFstestMoreB` (9):** `gofstestReadFile_laws`, `gofstestReadDir_laws`,
`gofstestStat_laws`, `gofstestLstat_laws`, `gofstestReadLink_laws`,
`gofstestOpenFileRead_laws`, `gofstestContainsText_iff`, `gofstestGlob_laws`,
`gofstestFileInfo_laws`.

**`GoRuntimeMoreB` (2):** `goruntimeProfileStart_laws`,
`goruntimeProfileRecord_laws`.

**`ExecExtMoreB` (3):** `execReadAll_accumulates`,
`execReadAll_fail_propagates`, `execCommandContext_laws`.

**`GoWinFfiMoreB` (2):** `gowinffiRead_guards_laws`,
`gowinffiCallback_laws`.

**`GoSysWinMoreB` (3):** `gosyswinStartupInfoResult_laws`,
`gosyswinEnvParse_laws`, `gosyswinEnvBlock_gating_laws`.

**`GoSysWin2MoreB` (2):** `gosyswin2RegQueryCopy_laws`,
`gosyswin2RegQueryGate_laws`.

## Key laws

- **Runtime extension:** type-assertion errors carry kind `3` and the exact
  interpolated message; `Pinner` starts empty, appends in order, preserves old
  elements, drops to the last element at the old length, and unpins to empty;
  new `MemStats` fields are zero/false/empty; the two pause-copy push loops are
  identity on the input lists (`reCopyInts acc xs = acc ++ xs`), and
  `read_mem_stats` writes all snapshot fields (`heap_alloc = alloc`), enables GC,
  copies pause lists with exact lengths, and preserves `sys`/`debug_gc`.
  Cleanup stop sets stopped, returns whether the item was runnable, preserves
  id/ran, and is false/sticky on repeat; mark-ran sets ran and makes the item
  non-runnable. The run loop counts exactly the runnable items, preserves list
  length and id order, marks every runnable item ran, and leaves every item
  either ran or stopped; the state transition clears pending, preserves next id,
  and a second run counts zero. Synthetic profile records give one mem entry
  with exact snapshot fields and `in_use` differences, empty block/mutex
  profiles, exact thread-create/goroutine stack lists and GOMAXPROCS-value list.
- **Go printer:** line splitting without newlines returns the singleton string;
  comment rendering of a newline-free text is `indent ++ text ++ "\n"`, and the
  two-line example checks concrete output; comment groups concatenate in order;
  optional doc/expr render to empty/full exactly; field lists emit `()`/named
  fields with `", "` joining and trailing space before a type; blocks and block
  contents agree, skip empty statements, and emit `{`/`}` lines around the
  indented statement list; clause bodies emit `"\n" ++ indent ++ stmt` for
  nonempty statements only; switch/type-switch, for (init/post branch,
  condition-only branch, empty branch) and range (no key, key only, key+value)
  headers follow the exact separator/space rules; spec nodes prepend optional
  doc plus indent and append `"\n"` (fallback spec has no doc); gen-decl selects
  parenthesized concat, single inline spec, or no-spec layouts; func-decl strips
  a leading `"func"` exactly when present and never increases length; file
  appending skips empty declarations, adds a leading newline, and adds a trailing
  newline unless the printed declaration already ends in newline; file-with has
  the exact doc/package header and declaration fold; Fprint dispatches file/
  func/gen/other at level 0 and Print uses the default config.
- **Go fstest:** read-file returns `not_found` for invalid path, unresolved path
  or missing lookup; `invalid_input` with `"is a directory"` for a directory
  entry; and `ok data` for a non-directory entry. Readdir preserves invalid-path
  `not_found`, non-directory `invalid_input`, successful listing, and missing
  listing errors; stat resolves and returns entry info or synthesized directory
  info when `.`/has-child-prefix, otherwise `not_found`; lstat bypasses resolve
  and returns direct entry info (including symlink/dir) or synthesized info;
  readlink propagates lstat errors, rejects non-symlinks with `"not a symlink"`,
  returns symlink target data when directly present, and reports missing when
  not. Open-file read rejects directories, returns empty unchanged for at/beyond
  EOF or zero request, and otherwise returns the exact `drop`/`take` slice with
  clamped new offset; `contains_text` is true iff value is in the list; Glob
  rejects invalid patterns with the syntax-error message and otherwise filters
  names by the match predicate with `mem_filter` semantics; file-info copies
  base name, data length, mode, mod time, sys tag and dir flag; synth info is
  zero-size default directory mode with name from base.
- **Go runtime:** CPU profile start rejects an active state with kind `2` and the
  exact message, and starts an inactive state with begin fields and empty weight
  lists; record rejects an inactive state with kind `10`, propagates the
  runtime-record error unchanged when active, and on success computes normalized
  skip, nonnegative CPU weight (`max 0`), wall weight at least `1`, updates
  last times, and appends exactly one weight to each list.
- **Exec extension:** read-all over nonempty chunk streams followed by an empty
  chunk returns the exact concatenation of chunks in order; a failing chunk
  after a nonempty chunk propagates its error, while an empty chunk stops
  successfully and ignores following chunks; command-context returns the
  context error before looking at start, propagates start errors, and marks
  registration true on success.
- **Windows FFI / system:** read guards return empty on null pointers, utf16
  nonpositive unit counts, and failed decodes/statuses; successful runtime
  payloads are returned; callback status zero returns the payload and nonzero
  uses the supplied error builder; both callback constructors pass arity 4;
  startup-info errors only when `r1 = 0` and `errno != 0`; environment parse
  keeps nonempty entries until the empty sentinel and computes total offset
  `(len + 1) * 2`; block zero selects error `1` or `errno`; registry query gate
  rejects nonzero/non-234 first codes, rejects capacity over `67108864` with
  code `87`, clamps copies to capacity, grows only within the cap and keeps
  capacity otherwise, and maps zero final error to `2`.

## Honest gaps and assumptions

- **Runtime extension:** actual GC/profile/trace/cleanup callback side effects,
  thread ids, OS parallelism, real cleanup reference mutation, real snapshot
  array bounds/indices 7-8, and the many untracked `MemStats` fields
  (span/cache/stack/by-size) are abstracted. `runtime_ext_keep_alive`,
  `runtime_ext_gc`, `set_finalizer`, `goexit`, `breakpoint`, cgo-traceback,
  `goroot`, `goos/goarch`, profile-rate setters, GOMAXPROCS/effective/set-default,
  profile trace helpers and `runtime_ext_stack` formatting are already covered
  elsewhere or are runtime-effect stubs and are not re-proved; only the modeled
  subset of record fields is stated.
- **Go printer:** actual Go AST rendering (`goprinter_expr`/`goast.stringify`,
  `goprinter_tok`, `goprinter_stmt` dispatch, `goprinter_if`, value/type spec
  body construction, full func body assembly, and `goprinter_config_fprint`'s
  trivial delegation) is abstracted. `goprinter_unit`/`indent` and ident/expr/
  import standalone laws are intentionally not repeated because Go2 covers
  them. `gpSplitLines` works on code points, not UTF-8 byte positions; source
  `strings.split` panics on an empty separator (here the separator is fixed
  `"\n"`). Declaration/statement callbacks are parameters, so the theorems do
  not prove AST traversal itself.
- **Go fstest:** the symlink resolution loop with its 40-iteration guard, the
  full `list_dir` child scan and insertion sort, `all_names` parent walking,
  `map_fs_sub` map rebuild, `open_file_close`, `test_fs` consistency checker and
  byte-copy/UTF-8 conversion are not modeled. `valid`, `resolve`, `listDir`,
  `childPrefix`, `baseName` and `matchPath` are abstract callbacks; `gfLookup`
  assumes first-match association-list order; error kind numbers are assumed to
  match `errors.kind_code`; open-file offset arithmetic is modeled with `Nat`
  and does not represent negative/int overflow edge cases; `read_link` assumes
  valid UTF-8 data.
- **Go runtime:** symbol-path readiness, `_runtime_profile_reset`, actual
  `_runtime_profile_record` status-to-error mapping, wall/cpu clock sources,
  and the wrapper delegations (`cpu_profile_sample`, `profile_start`,
  `profile_sample`, `profile_stop`) are not modeled. `grProfileStart` only
  branches on `active`; source also calls `ensure_symbol_path` (effect
  abstracted). Parse/symbolized/pbuf/frames search laws already live in
  PlatformNetSync/GoMoreE and are not repeated.
- **Exec extension:** only the read-all loop and command-context control flow are
  modeled; the 65536-byte read size, actual spawn/read/kill syscalls, process
  handles, callback invocation, context error construction, and list exhaustion
  behavior (outside an explicit empty chunk sentinel) are abstracted. Other
  exec_ext functions are covered by PlatformFS/HTTPPlatformMore.
- **Windows FFI:** read helpers abstract native memory/decode calls and their
  failure statuses; UTF-16/UTF-8 validation and byte layout are not modeled;
  `read_wstr` and `read_cstr` share the pointer-guard model, and `read_wide`
  shares the `read_utf8` status model rather than being separately named.
  Callback release returns `Nat` payload in the model while the source type is
  `unit`; statuses are nonnegative `Nat`; actual FPU/ABI call, callback lifetime
  and error construction are abstract.
- **Windows system:** startup-info only proves the error gate, not reading the
  104-byte buffer or constructing the full `StartupInfo` fields (layout is
  covered in GoMoreC/PlatformNetSync); environment parsing models entries and
  offsets, not wide memory reads, handle ownership or `FreeEnvironmentStringsW`.
  Registry query models the gate/clamp/grow/final-error decisions, not the
  four-iteration retry loop, buffer allocation/copy, actual `RegQueryValueExW`
  calls, free calls, or registry value type dispatch.
