# Proof Ledger: StdlibSysDebugMore

**File:** `formal/XDesign/StdlibSysDebugMore.lean`
**Namespace:** `XDesign.Stdlib.SysDebugMore` (sub-namespaces `Binmax`, `Buildinfo`,
`Rcover`, `Goplugin`, `Synctest`, `Testx`, `Profile`, `Progressx`, `Rmetrics`, `Rdebug`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibSysDebugMore.lean
```
**Check result:** exit 0, no errors, no warnings. The file is UTF-8 without BOM,
LF line endings, with a trailing newline. Only this file and this ledger were
created; `formal/XDesign.lean`, existing Lean files, ledgers, and stdlib sources
were not modified.
**Checks:** 49 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or
`native_decide`, no `List.set`, no `split_ifs`. `#print axioms` on five
representative theorems reports:
- `XDesign.Stdlib.SysDebugMore.errorKindFromCode_code`: does not depend on any axioms
- `Binmax.binmaxEncode_roundtrip_be`: `[propext, Classical.choice, Quot.sound]`
- `Buildinfo.biProcessParts_dep_arrow`: `[propext, Classical.choice, Quot.sound]`
- `Rmetrics.readValue_known_dispatch`: `[propext, Classical.choice, Quot.sound]`
- `Rdebug.rdebug_quantile_sort_laws`: `[propext, Classical.choice, Quot.sound]`

All are subsets of `[propext, Classical.choice, Quot.sound]`.

## Existing coverage and non-duplication

`formal/XDesign/StdlibDebugFormats.lean` (`ProofLedgerDebugFormats.md`, 973
theorems) already covers `hexdump`, `elf`, `pe`, `macho`, `dwarf`, `plan9obj`,
`objcx`, `stacktrace`, `zigdebug`, `zigdebug2`, and `zigllvm`; none of the ten
modules here is in that file. `formal/XDesign/StdlibExtMop.lean`
(`ProofLedgerExtMop.md`) contains baseline shims for several of these modules
(notably field readbacks for `progressx`, constructors/dispatch examples for
`rmetrics`, examples for `binmax`/`buildinfo`, open/lookup result cases for
`goplugin`, config readback for `rdebug`). This file proves deeper laws that are
not stated there: general width-bounded encode/decode roundtrips, byte-sum
bounds and writer/reader state, magic-scan soundness, ULEB/uvarint bounds, the
modinfo replacement state machine, header admission gates, FFI call-count
contracts, prefix/suffix decomposition iff laws, histogram partition/sum
invariants, full snapshot-index dispatch, build-info formatting, quantile
index bounds/endpoints, and config transition laws. Names were kept distinct;
no exact baseline theorem statement is repeated.

## Source under proof

All sources are in `stdlib/ext/` in the X workspace (`x-lang-org/x-lang`):

- `stdlib/ext/system/binmax.x` (176 lines): `EndianOrder`/`BinNativeState`,
  `binmax_native_is_big`/`binmax_native_order` (23-32), `binmax_order_string`
  (34-39), `binmax_size` (45-47), `binmax_append` (49-61), `binmax_encode`
  (63-66), `binmax_decode` (68-81), `BinaryWriter`/`BinaryReader` (85-94),
  `binmax_new_writer`/`binmax_writer_write_int`/`binmax_writer_bytes`
  (96-108), `binmax_new_reader`/`binmax_reader_read_int` (110-123),
  `binmax_encode_fields`/`binmax_decode_fields` (126-154), `binmax_write`
  (174-176).
- `stdlib/ext/system/buildinfo.x` (261 lines): `buildinfo_find_magic` (37-54),
  `buildinfo_uleb128` (56-69), `buildinfo_uvarint_size` (71-83),
  `buildinfo_split_tabs` (85-101), `buildinfo_bytes_match` (103-112),
  `buildinfo_parse_modinfo` (114-187), `buildinfo_parse_blob` (189-245),
  `buildinfo_read`/`buildinfo_read_file` (247-258).
- `stdlib/ext/system/rcover.x` (35 lines): `rcover_no_data_error` (11-15),
  `rcover_clear_counters` (17-19), `rcover_write_counters` (21-23),
  `rcover_write_counters_dir` (25-27), `rcover_write_meta` (29-31),
  `rcover_write_meta_dir` (33-35).
- `stdlib/ext/system/goplugin.x` (68 lines): `GoPlugin`/`GoPluginSymbol`
  (19-26), `goplugin_open` (28-36), `goplugin_lookup` (38-51),
  `goplugin_close` (53-64), `goplugin_symbol_address` (66-68).
- `stdlib/ext/system/synctest.x` (28 lines): `synctest_sleep` (14-16),
  `synctest_wait` (18-21), `synctest_test` (23-28).
- `stdlib/ext/debug/testx.x` (35 lines): `testx_expect_string_starts_with`
  (12-16), `testx_expect_string_ends_with` (18-22),
  `testx_expect_error` (24-35).
- `stdlib/ext/debug/profile.x` (48 lines): `profile_cpu_ns`/`profile_thread_ns`/
  `profile_reset` (12-22), `profile_record` (24-28), `profile_take`/
  `profile_take_raw` (30-40), `profile_sample` (42-44),
  `profile_cpu_delta_ns` (46-48).
- `stdlib/ext/debug/progressx.x` (56 lines): `ProgressNode` (10-16),
  `progressx_node` (18-20), `progressx_start`/`progressx_end` (22-28),
  `progressx_start_fmt` (30-32), `progressx_complete_one` (34-36),
  `progressx_get_name`/`progressx_set_name` (38-44),
  `progressx_set_completed_items` (46-48),
  `progressx_set_estimated_total_items` (50-52),
  `progressx_increase_estimated_total_items` (54-56).
- `stdlib/ext/debug/rmetrics.x` (291 lines): descriptors (29-56), value
  constructors/getters (58-107), `rmetrics_pause_buckets` (109-123),
  `rmetrics_pause_histogram` (125-153), `rmetrics_all` (155-208),
  `rmetrics_read_value` (210-248), `rmetrics_read` (250-259), accessors
  (261-291).
- `stdlib/ext/debug/rdebug.x` (428 lines): build-info records/dispatch (41-103),
  `rdebug_empty_module`/`rdebug_convert_module`/`rdebug_convert_build_info`
  (94-135), `rdebug_parse_build_info` fallback (137-161),
  `rdebug_read_build_info` (163-178), `rdebug_module_replace` (180-192),
  `rdebug_build_info_string` (194-224), `rdebug_append_module` (226-246),
  GC stats/sort/quantiles (250-309), GC setters (311-321), config setters and
  validation (325-381), stack/heap dump formatting (385-428).

Related core model: `stdlib/core/lang/errors.x:8-95` supplies the twelve
`ErrorKind` constructors and `errors_kind_code`/`errors_kind_from_code` used by
`XDesign.Stdlib.SysDebugMore.ErrorKind`/`errorKindCode`/`errorKindFromCode`.

## Model conventions and assumptions

- `Bytes` and `Str` are `List Nat` of byte/character codes. `cstr` lowers an
  ASCII `String` literal via `String.toList.map Char.toNat`, so text constants
  reduce inside kernel `decide` proofs without importing Mathlib.
- `ErrorKind` has the twelve source constructors; `errorKindCode` matches
  `errors_kind_code` exactly (0..11) and `errorKindFromCode` mirrors
  `errors_kind_from_code` (fallback `other`). `XErr := { kind, message : Str }`
  and `XRes α := Except XErr α` model `Result<T, Error>` where the error payload
  is observable (`rcover`, `goplugin`, `buildinfo` admission, `profile`).
- Immutable record data (`BMod`, `BIState`, `ProgressNode`, `MValue`, `DMod`,
  `DConfig`, etc.) is modelled directly. Source `mutable` parameters and
  globals become pure state-transition functions returning the updated state;
  the old value is returned alongside when the source API returns it.
- Runtime FFI (`_runtime_os_dlopen/dlsym/dlclose`, `_runtime_profile_*`,
  `_runtime_gc_*`, `_runtime_bytes_get`, `os.available_parallelism`,
  `os.executable_path`, `filesystem.*`, `time.*`, `testing_ext.*`) is abstracted
  as function parameters, effect counters, or model constants; no theorem claims
  properties of the native implementation.
- Integer models are unbounded `Nat`/`Int`. The source's signed shift/masking
  in `binmax_append` is represented by little-endian byte decomposition modulo
  256; decode offsets are `Nat` (the source's negative-offset rejection is
  recorded as an explicit gap). ULEB128 uses addition of non-overlapping 7-bit
  fields instead of bitwise OR; the model is exact for the byte domain.
- Pause bucket boundaries (`float` seconds in `rmetrics.x:109-123`) are mapped
  to integer nanoseconds (`100 .. 10^9`), preserving the source's strict `<`
  comparisons for non-negative integer nanosecond durations. `MLValue.floatValue`
  is a `Nat` payload placeholder; `Float64Histogram` is `MHist`.
- Rdebug `dep_index = -1` is modelled as `Option Nat` (`none`); `BMod`
  replacement fields are explicit strings; `GcStats` uses `Nat` nanoseconds
  instead of `Instant`/`Duration` wrapper types; `FileRef` models the source
  `File` by `{ handle, closed }`.
- `decide` is used only for closed concrete facts/examples (string constant
  comparisons, small numeric boundaries, the concrete histogram example).
  General laws are proved symbolically; no host-side evaluation is used.
- Proof style: `by_cases` with `ite_true`/`ite_false` (and `ite_eq_left`) rather
  than `split_ifs`; helper inductions live inside theorem proofs as local
  `have`s; no `List.set` (custom `listSetAt`/`bumpAt` recursions are used).

## Theorem list (49)

**Shared error-kind model (2):** `errorKindCode_lt_12`, `errorKindFromCode_code`.

**`binmax.x` (10):** `leBytes_length`, `decLEList_leBytes`,
`decLEList_append`, `decBEList_eq_decLEList_reverse`,
`binmaxEncode_roundtrip_le`, `binmaxEncode_roundtrip_be`, `decLEList_lt`,
`binmaxDecode_ok_lt`, `binmax_type_width_limits`, `binmaxWriterReader_spec`.

**`buildinfo.x` (12):** `matchBytes_true_iff`, `findMagic_sound`,
`splitTabs_trailing_tab`, `splitTabs_skips_newlines`, `uleb128_one_byte`,
`uleb128_two_bytes`, `uvarintSize_bounds`, `biProcessParts_path`,
`biProcessParts_mod`, `biProcessParts_dep_arrow`, `biProcessParts_build`,
`biAdmitHeader_spec`.

**`rcover.x` (1):** `rcover_spec`.

**`goplugin.x` (2):** `goplugin_open_spec`, `goplugin_lookup_close_spec`.

**`synctest.x` (2):** `synctest_rt_traces`, `synctest_test_spec`.

**`testx.x` (3):** `isPrefix_true_iff`, `isSuffix_true_iff`,
`testx_expect_error_spec`.

**`profile.x` (3):** `profileDecode_ok`, `profileDecode_error_kind`,
`profile_helper_laws`.

**`progressx.x` (2):** `progressx_start_end_laws`, `progressx_completeOne_laws`.

**`rmetrics.x` (6):** `pauseBuckets_bucketIndex_laws`, `pauseHistogram_laws`,
`allDescriptions_layout`, `readValue_known_dispatch`,
`readValue_unknown_resets`, `readSamples_laws`.

**`rdebug.x` (6):** `rdebug_module_laws`, `appendModule_format_laws`,
`buildInfoString_laws`, `rdebug_quantile_sort_laws`, `rdebug_gc_stats_laws`,
`rdebug_config_laws`.

## Key laws

- **Error kinds:** `errorKindCode` is always `< 12` and
  `errorKindFromCode` is a left inverse on all twelve constructors
  (`errorKindCode_lt_12`, `errorKindFromCode_code`); `rcover_spec` pins the
  unsupported code to `6`, `goplugin` pins not-found/invalid-state/other to
  `0/10/11`, and `rdebug_config_laws` pins invalid-input to `3`.
- **binmax roundtrips and limits:** `leBytes` has length `width` and little-endian
  decoding of `leBytes v width` returns `v` for `v < 256^width`
  (`decLEList_leBytes`); big-endian byte lists are reversed little-endian lists
  and decode identically (`decBEList_eq_decLEList_reverse`), giving both
  endianness roundtrips (`binmaxEncode_roundtrip_le/be`). Any decoded value is
  below `256^width` (`binmaxDecode_ok_lt`), with explicit 1/2/4/8-byte limits
  (`binmax_type_width_limits`). `binmaxWriterReader_spec` proves writer writes
  always succeed, extend `out` by exactly `width` bytes and preserve its prefix,
  while reading a freshly encoded value returns `v` and advances `pos` by
  `width`.
- **buildinfo parsing:** `matchBytes_true_iff` characterizes pattern matching
  as pointwise byte equality; `findMagic_sound` says any nonnegative scan result
  is an in-bounds matching offset (`matchBytes` true and `offset + 14 ≤ length`).
  Tab splitting keeps a trailing empty field after a trailing tab and drops
  leading CR/LF (`splitTabs_trailing_tab`, `splitTabs_skips_newlines`). ULEB128
  yields `b` for a single `<128` byte and `(b0-128) + b1*128` for a two-byte
  continuation+terminator (`uleb128_one_byte`, `uleb128_two_bytes`); uvarint
  size is bounded by the remaining slice length and positive on non-empty input
  (`uvarintSize_bounds`). The modinfo line processor sets path, main (with
  replacement fields cleared and pending replace armed), appends `dep` and
  replaces the last dependency's replacement fields on `=>` without touching
  main, parses `build key=value` at the first `=`, and clears pending state on
  non-`mod`/`dep`/`=>` lines (`biProcessParts_path/mod/dep_arrow/build`).
  `biAdmitHeader_spec` records all four blob admission outcomes: missing magic,
  truncated 32-byte header, pointer-format flags rejection (`flags &&& 2 = 0`),
  and accepted header with offset/flags.
- **rcover/goplugin:** All six coverage operations return the same unsupported
  error (kind code 6, non-empty message) regardless of arguments (`rcover_spec`).
  `goplugin_open_spec` counts one `dlopen` call, maps handle `0` to a not-found
  error whose message length is `path.length + 42`, and nonzero handles to the
  open plugin; `goplugin_lookup_close_spec` proves closed lookups report
  invalid-state with zero `dlsym` calls, missing/found lookups call `dlsym`
  once and return the corresponding not-found/ok symbol, closing handle `0` is
  ok with zero `dlclose` calls, and nonzero close success/failure calls `dlclose`
  once with ok/other results.
- **synctest/testx/profile/progressx:** `synctest_rt_traces` fixes the trace
  order (`wait` = yield then sleep 0; `sleep d` = single sleep trace);
  `synctest_test_spec` proves cleanups run exactly once after the body, result is
  `!failed` after cleanup (so cleanup can clear a body failure), and fail/clear
  examples. `testx` prefix/suffix iff decompositions
  (`isPrefix_true_iff`, `isSuffix_true_iff`) characterize the boolean checks as
  `∃ rest, text = pre ++ rest` and `∃ pre, text = pre ++ suf`;
  `testx_expect_error_spec` proves `ok` always fails, matching kind codes pass,
  mismatches prepend the fixed message and report the error message unchanged in
  length. `profileDecode_ok` and `profileDecode_error_kind` prove status `0` is
  ok and status `code+1` yields the corresponding `ErrorKind`;
  `profile_helper_laws` gives sample skip `+1`, CPU-delta translation
  invariance, antisymmetry, and zero self-delta. `progressx` start/end are
  idempotent and commute, and `completeOne` increments completed while preserving
  name/flags/estimate and commuting with `setName`/`increaseEstimated`
  (`progressx_start_end_laws`, `progressx_completeOne_laws`).
- **rmetrics:** `pauseBuckets_bucketIndex_laws` lists the ten bounds
  (`-inf`, eight finite ns bounds, `+inf`), proves `bucketIndexFor d < 9`, both
  boundary ranges, and concrete threshold transitions (including 100/999/1000/
  10^9 and >1s). `pauseHistogram_laws` proves counts always have length 9, the
  empty-duration histogram is nine zeros, total counts equal the number of
  durations (every duration is placed in exactly one bucket), and the concrete
  five-duration example yields `[2,1,1,0,0,0,0,0,1]`. `allDescriptions_layout`
  fixes the 10 metric names, kinds (`...3` at pauses) and cumulative flags.
  `readValue_known_dispatch` gives all ten named snapshot mappings (cycles 0,
  gogc 7, memlimit 8, allocs 4, live 3, goal 5, objects 6, pauses histogram,
  gomaxprocs passed value, heap objects snapshot 3), while
  `readValue_unknown_resets` proves any other name produces the zeroed bad
  value. `readSamples_laws` proves mapping read over samples preserves length,
  names and value mapping.
- **rdebug:** `rdebug_module_laws` proves conversion preserves all six module
  fields, sets `hasReplace` iff a replacement field is nonempty, and replacing a
  converted replaced module swaps in the replacement fields, clears them, and is
  idempotent (`moduleReplace r = none`). `appendModule_format_laws` gives the
  exact line format with/without `=>` replacement and its length equation.
  `buildInfoString_laws` proves empty info formats to empty, go-only and
  settings-only formatting, omits a main module whose path/version/sum are all
  empty even with replacement data, and formats a dependency via `appendModule`
  with `dep`. `rdebug_quantile_sort_laws` proves quantile index is 0 for 0/1
  quantile counts, `< n` for `q < qc`, endpoints 0 and `n-1`, insertion sort
  length preservation, and membership iff (`x ∈ sortNat l ↔ x ∈ l`).
  `rdebug_gc_stats_laws` proves new stats are zero/empty, read maps
  `snap[0]/[1]/[2]` to `numGc/pauseTotalNs/lastGcNs`, preserves pause/end lists,
  and fills `qc` quantile entries (empty when `qc = 0`). `rdebug_config_laws`
  proves nonnegative stack limits return old value and update, negative stack
  limits and `<1` thread counts panic (`none`), panic-on-fault returns old and
  updates, traceback preserves other fields, closed crash-output files return
  invalid-input without changing config, open files set `crashOutput` to the
  handle, and invalid-input has code 3.

## Gaps / simplifications (honest)

- **binmax:** `binmax_size(width) = width` and the reflection-free width-code
  table are trivial in the source and only captured via the concrete 1/2/4/8
  limits; `BinaryWriter`/`BinaryReader` are modelled as immutable state records
  (no aliasing/mutation), and the source's always-ok writer result is proved only
  for the modelled `writerWriteInt`. `binmax_encode_fields`/`binmax_decode_fields`
  field-list loops, `binmax_read`, and `binmax_encode_write` are not separately
  modelled. Signed 64-bit X right-shift/wraparound, negative offsets (rejected by
  the source guard), buffer capacity/growth and runtime errors are not modelled.
- **buildinfo:** UTF-8 validation of `bytes.to_string` and the surrounding
  `buildinfo_parse_blob` version/module extraction (framing sentinels, slice
  bounds after header admission, `read_file` error propagation) are not modelled;
  only header admission gates, magic scan, ULEB/uvarint helpers, tab splitting
  and the per-line modinfo processor/state are proved. The source's outer line
  splitter (`i`/`j` scan and string-builder append) is abstracted into
  `biProcessLine`/`biProcessParts`; malformed lines shorter than the required
  field counts are covered by the model's reset/unchanged behavior but full text
  integration is not proved. Bitwise OR in `uleb128` is modelled by addition of
  disjoint 7-bit fields.
- **rcover:** The module is itself an unsupported stub; only the uniform error
  record/message/kind is modelled. No coverage data collection exists in the
  source and none is modelled.
- **goplugin:** `dlopen`/`dlsym`/`dlclose` are abstract functions; native
  `LoadLibraryW`/`dlopen` behaviour, symbol visibility, handle reuse, thread
  safety, path encoding and OS error text are not modelled. `goplugin_symbol_address`
  is trivial projection and only its record representation appears.
- **synctest:** Wall-clock sleeps, `thread.yield`, real time and actual
  `TestState` cleanups are represented by trace lists and abstract state
  functions; scheduling, concurrency and the testing_ext runtime are not
  modelled.
- **testx:** `testing.fail` abort/exit behavior is represented as an
  `Except.error` outcome; `strings`/`errors` runtime implementations are
  abstracted by the list prefix/suffix and kind-code model. The error message
  string concatenation is modelled, not runtime symbolization.
- **profile:** `_runtime_profile_cpu_ns`, `_runtime_profile_thread_ns`,
  `_runtime_profile_reset`, `_runtime_profile_record`, `_runtime_profile_take`
  and `_runtime_profile_take_raw` are abstract FFI; only status decoding
  (status 0 / error-kind mapping), skip+1 and CPU delta arithmetic are modelled.
  `profile_record`'s `Result<unit,Error>` vs list payload mismatch is abstracted
  with a generic payload type; runtime sampling and symbolization are not
  modelled.
- **progressx:** Terminal rendering is explicitly left to callers in the source
  and not modelled; node state transitions are pure, so shared mutable aliasing
  and concurrency are not modelled.
- **rmetrics:** Floating-point bucket comparisons are mapped to integer
  nanosecond thresholds for finite non-negative integer durations; NaN,
  infinities, rounding, `Float64` payloads and exact `+/-Inf` float values are
  abstracted (`Bound.negInf`/`posInf` are tags, `floatValue` is a `Nat`
  placeholder). Runtime GC statistics, pause duration collection and
  `available_parallelism` are abstract inputs; `_runtime_fail` panics are not
  modelled as process aborts (getter panics are omitted from the model). The
  in-place sample update loop is modelled by `List.map` via `readSamples`, not
  aliasing.
- **rdebug:** `rdebug_parse_build_info`'s first-line `go\t` fallback,
  `rdebug_read_build_info` OS/filesystem inspection, stack/heap-dump text
  formatting, and runtime GC setters are not modelled in this file (the fallback
  had baseline laws in `StdlibExtMop.lean`). `Instant`/`Duration` wrappers are
  modelled as `Nat` nanoseconds; runtime GC snapshots are list inputs.
  Insertion sort proves length and membership preservation but not sortedness or
  multiset equality; quantile value membership and exact bucket-content
  preservation are not proved. Global `RDEBUG_CONFIG` is modelled as an explicit
  `DConfig` parameter; file closed checks are modelled by `FileRef.closed`, not
  by the real filesystem handle table; `_runtime_fail` panics are represented by
  `Option.none` or error results rather than process abort.
- In general, allocation failure, integer width overflow/truncation beyond the
  modelled `Nat`/`Int` domains, GC finalizers, process exits, and OS-specific
  behavior are outside the formal model.
