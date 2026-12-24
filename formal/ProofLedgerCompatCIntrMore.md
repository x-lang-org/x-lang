# Proof Ledger: CompatCIntrMore

**File:** `formal/XDesign/StdlibCompatCIntrMore.lean`
**Namespace:** `XDesign.Stdlib.CompatCIntrMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatCIntrMore.lean
```
**Check result:** exit 0, no errors, no warnings (no linter warnings emitted). `grep -c '^theorem ' XDesign/StdlibCompatCIntrMore.lean` reports **49** `theorem` declarations. No `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, or `split_ifs` in declarations; conditional reasoning uses `by_cases` with `ite_eq_left`/`ite_eq_right` and `omega`. UTF-8 without BOM, LF line endings, trailing newline.

**Axiom audit:** a temporary copy outside the repository appended `#print axioms` for five representative theorems (same check command, exit 0):
- `XDesign.Stdlib.CompatCIntrMore.cstdioVbufModel_ok_iff`: `[propext, Classical.choice, Quot.sound]`
- `XDesign.Stdlib.CompatCIntrMore.cthreadsJoinModel_preconditions`: `[propext]`
- `XDesign.Stdlib.CompatCIntrMore.fenvApplyMask_spec`: `[propext]`
- `XDesign.Stdlib.CompatCIntrMore.cinttypes_wrapper_tables_complete`: `[propext]`
- `XDesign.Stdlib.CompatCIntrMore.simdxRotate_spec`: `[propext, Classical.choice, Quot.sound]`

All are subsets of `[propext, Classical.choice, Quot.sound]`.

## Relationship to existing ledgers (avoiding duplication)

Before choosing surfaces, these existing models/ledgers were read:
- `formal/ProofLedgerCompatLang.md` / `StdlibCompatLang.lean` already covers `cerrno` kind mapping + per-thread cells; `cstdio` flag/size/length parsing, padding, zero stripping, integer magnitude/uint text, float special words, skip-space, hex value, scan integer/float; `cstdlib` zero/realloc/div/exit handlers/getenv_s/wctomb_s/mbstowcs_s/bsearch/predicates; `cwchar` mbrtoc16 state, c16rtomb/c8rtomb, wcslen/wcsnlen, safe copies, wcsncmp/wmemcmp/wcsncat, wcsspn/wcscspn, wctype/wctrans; `cthreads` thrd_equal, sleep status/nanoseconds, TSS, mutex kinds, wave-6 mutex lock/once/timeout; `fenv` exception-bit translation/round translation/decimal mapping/wanted flag/state; `cstdver` basic constants/header accepts; `stdint` identity wrappers; `cinttypes` generic `PRI`/`SCN` fragments, `cDivMod`, family collapse; `intrinsics` all 24 functions at contract level.
- `formal/ProofLedgerCompatCMore.md` / `StdlibCompatCMore.lean` covers `fenvx`, `cfloat`, `cstddef`, `ciso646`, `stdint` pass-through/no-truncation.
- `formal/ProofLedgerCoreMathMore.md` / `StdlibCoreMathMore.lean` covers `miscx` include intrinsics and feature detection, not `stdlib/core/lang/intrinsics.x` or `simdx.x`.
- `formal/ProofLedgerCollections.md` explicitly lists `stdlib/core/algorithms/simdx.x` under “Sources not formally covered”; this pass adds its first Lean model.
- No `StdlibSI` ledger/model exists in `formal/` at the time of writing.

This file is self-contained (`import Init` only) and deliberately targets **complementary** contracts: constants and state machines not previously modelled (`fwide`, `freopen` mode grammar, `thrd_join`/`thrd_detach`, `mtx_unlock`, absolute-deadline wait conversion, `wcsncpy`, `mbrtowc` empty path, `memalignment` exact partition, `aligned_alloc` outcome routing, all C23 header version constants/functions, full PRI/SCN wrapper tables, explicit-vs-generic `i` fragment nuance), plus the entire `simdx` helper surface. No theorem name is reused from the existing ledgers.

## Sources under proof

All paths are relative to the workspace repository root.

- `stdlib/ext/compat-c/cstdio.x` (1256 lines, module `cstdio`):
  - stream constants `CSTDIO_IOFBF..CSTDIO_SEEK_END` (lines 776–787) and `CSTDIO_L_TMPNAM_S`, `CSTDIO_TMP_MAX_S`, `CSTDIO_PRINTF_NAN_LEN_MAX`, `CSTDIO_FPOS_TYPE` (lines 1253–1256);
  - `cstdio_setvbuf` (789–797), `cstdio_setbuf` (799–806), `cstdio_freopen` mode grammar `r/w/a`, `b/x`, single `+` and flag derivation (1182–1247; `freopen_s` delegates at 1249–1251);
  - `cstdio_value_int` (509–520) and `cstdio_parse_int_or_zero` (522–527).
- `stdlib/ext/compat-c/cwchar.x` (680 lines, module `cwchar`):
  - `OrientationEntry` / `CWCHAR_ORIENTATIONS` and `cwchar_fwide` (623–652);
  - `cwchar_wcsncpy` capacity/zero-fill contract (279–302; related `cwchar_copy_into` 256–277);
  - `cwchar_mbrtowc` empty-input NUL path and decode delegation (88–98).
- `stdlib/ext/compat-c/cstdlib.x` (349 lines, module `cstdlib`):
  - `cstdlib_zero_buffer` (49–56), `cstdlib_malloc` (58–60), `cstdlib_calloc` overflow check (62–70), `cstdlib_aligned_alloc` alignment/size checks (72–83);
  - `cstdlib_memalignment` size heuristic (117–125).
- `stdlib/ext/compat-c/cthreads.x` (518 lines, module `cthreads`):
  - `cthreads_thrd_join` precondition order and result-slot copy (167–202);
  - `cthreads_thrd_detach` state checks (204–222);
  - `cthreads_mtx_unlock` owner/depth recursive downgrade and sync handoff (372–383);
  - `cthreads_cnd_timedwait` (403–411) and `cthreads_mtx_timedlock` (329–370) absolute-deadline conversion (`deadline_ns = sec*1e9 + ns`, `remaining_ns = deadline_ns - now_ns`, non-positive returns `false`).
- `stdlib/ext/compat-c/fenv.x` (276 lines, module `fenv`):
  - `fenv_platform_kind` family/arch selection (43–52);
  - `fenv_set_except_flag` (246–257) and `fenv_test_except_flag` (259–262) capture/restore semantics;
  - `fenv_update_environment` handle-0 save/clear/default/restore sequence (224–237), with `fenv_set_environment` (210–222) and `fenv_apply_default_round` (206–208).
- `stdlib/ext/compat-c/cstdver.x` (62 lines, module `cstdver`):
  - `CSTDVER_VERSION`, `CSTDVER_LIB_EXT1`, `CSTDVER_WANT_LIB_EXT1` (14–16);
  - all 15 header constants (21–35) and 15 header functions (37–51);
  - `cstdver_endian_native` (55–61).
- `stdlib/ext/compat-c/cerrno.x` (139 lines, module `cerrno`):
  - errno code constants (14–35); cell mapping functions are already covered by `StdlibCompatLang`, not re-modelled here.
- `stdlib/ext/compat-c/stdint.x` (49 lines, module `stdint`):
  - 28 aliases (9–36) and 10 pass-through conversion functions (40–49).
- `stdlib/ext/compat-c/cinttypes.x` (245 lines, module `cinttypes`):
  - generic `cinttypes_pri`/`cinttypes_scn` (37–76); explicit PRI wrappers by conversion/family (82–170); explicit SCN wrappers (172–245).
- `stdlib/core/lang/intrinsics.x` (134 lines, module `intrinsics`):
  - `intrinsics_select_unpredictable` (63–66), `intrinsics_raw_eq` (76–78), `intrinsics_prefetch_*` / `intrinsics_nontemporal_store` (104–122), `intrinsics_is_val_statically_known` (132–134).
- `stdlib/core/algorithms/simdx.x` (304 lines, module `simdx`):
  - `simdx_iota` (16–24), `simdx_repeat` (26–34), `simdx_zeros` (296–304), `simdx_extract` (36–41), `simdx_join` (43–56), `simdx_interlace` (58–68), `simdx_deinterlace` (70–83), `simdx_count_trues` (85–95), `simdx_first_true` (97–106), `simdx_reverse_order` (153–161), `simdx_rotate_elements_left` (163–179), `simdx_rotate_elements_right` (181–192), `simdx_shift_elements_left` (194–214), `simdx_shift_elements_right` (216–233), `simdx_prefix_scan` (235–245), `simdx_merge_shift` (261–274), `simdx_suggest_vector_length` (276–285).

## Model conventions and assumptions

- Integer values use `Int`; vector lane values use `List α`, `List Int`, or `List Nat`. Counts/amounts that are source `integer` are `Int` so negative values are represented; `Nat` is used for indices/lengths after bounds.
- `Option`/custom result inductives model `Result<T, Error>`; error messages, `ErrorKind` distinctions, and runtime status payloads are abstracted (except where a constructor names a distinct route, e.g. `invalidInput` vs `outOfRange`).
- cstdio:
  - `CstdioVbufResult` is `ok 0 | invalidInput`; `cstdioVbufModel` checks `mode ∈ {0,1,2}` then `handle > 0` (source ignores `size` on success). `cstdioSetbufModel` is the `setvbuf(handle, 0, size)` special case, so only `handle > 0`.
  - `CstdioMode` captures the flag booleans computed after `freopen`'s mode validation; `cstdioModeRest` models the loop over characters after the first (`+` at most once; `b`,`x` free; anything else rejects).
  - `CstdioArg` tags format args; `cstdioValueInt` takes abstract `parse : List Char → Option Int` and `floor : Int → Int` parameters for `parse.integer`/`math.floor`, so only the default-to-0 and tagged dispatch behavior are asserted.
- cwchar:
  - `cwcharFwideLookup` scans left-to-right keeping the last match (source loop overwrites `index` on each match). States start empty and source only appends when handle absent; model states are arbitrary lists with last-match semantics.
  - `cwcharFwideModel` returns `(returnedOrientation, newState)`: existing orientation returned unchanged; absent handle with mode 0 returns 0 without insertion; mode > 0 or < 0 inserts orientation 1 or -1. Orientation is never changed once present.
  - `cwcharWcsncpyModel` only models the returned result (`count <= 0 -> ok 0`; positive count requires `dstBytes ≥ count * 2` else `outOfRange`; success returns `count`), not the UTF-16LE bytes written or NUL padding.
  - `cwcharMbrtowcModel` abstracts the input as `inputLen` plus optional decoded `(Char, nextOffset)` from `utf8.decode_scalar`; empty input yields `('\0', 0)`, nonempty failure maps to `invalidData` (other `Error` details abstracted).
- cstdlib:
  - `cstdlibMemalignment` reproduces the source size heuristic (`<=0 -> 0`, `>=16 -> 16`, else `8`).
  - `cstdlibCalloc` follows the source guard order (`count < 0 ∨ size < 0`; `count ≠ 0 ∧ size > INTEGER_MAX_STDLIB / count`; then zero buffer). Integer division is Lean `Int.ediv` (`/`); overflow checks are over unbounded `Int`.
  - `cstdlibAlignedAllocModel` uses `alignment.toNat &&& (alignment.toNat - 1)` for the power-of-two bit test after `0 < alignment`; it returns `invalidInput` for bad alignment, `outOfRange` for negative size (from `zero_buffer`), and `ok size.toNat` otherwise. Buffer contents/zero fill are not represented beyond size.
- cthreads:
  - `CthreadsThreadState` tracks `started`, `detached`, `joined`, `hasHandle`, and optional result value. `cthreadsJoinModel` mirrors source check order (not started, detached, already joined, missing handle), copies `result.getD 0` on success, sets `joined`, and abstracts `threadx.join` success via a `Bool` (failure maps to `runtimeFailure`).
  - `cthreadsDetachModel` mirrors source order (already detached, already joined, missing handle, success sets `detached`, runtime failure).
  - `cthreadsMtxUnlockModel` models owner as `Option Nat` and depth as `Nat`; owner==tid with depth>1 decrements depth and reports no sync call; owner==tid with depth≤1 clears owner/depth and reports sync unlock needed; non-owner leaves state unchanged and reports sync unlock needed. `kind` is retained in the record but unlock does not branch on it (matching source). Actual `sync.mutex_unlock` result is not modelled.
  - `cthreadsTimedWaitDecision` computes `timeoutSeconds*1000000000 + timeoutNanoseconds - nowNanoseconds`; non-positive => `none` (false), positive => `some remaining`; no overflow/bound is assumed on `Int` and no wall-clock/yield effect is modelled.
- fenv:
  - `FenvFlagSet` has one `Bool` per defined exception flag (`invalid`, `divByZero`, `overflow`, `underflow`, `inexact`); `FenvFlagMask` selects which are captured. `fenvApplyMask` sets masked fields from `captured` and leaves others from `current`; the bit-level `FENV_*` mask encoding is covered by the earlier `StdlibCompatLang` model, not duplicated here.
  - `fenvUpdateDefault` abstracts handle-0 `fenv_set_environment`: source saves flags, clears all exceptions and resets rounding to nearest, then re-raises saved flags, so final flags equal input flags and final round is 0.
  - `fenvPlatformKindModel` uses equality on `String` (`family = "windows"` first, then `arch ∈ {"arm64","aarch64"}`, else `"unix_x86"`), matching the source returned names.
- cstdver: all 15 header constants and 15 functions are `202311`; `cstdverEndianNativeModel` returns `"big"` exactly when the input endian string equals `"big"`, otherwise `"little"` (source's non-big branch).
- cerrno: 18 code constants with exact values; distinctness/positivity is expressed by `List.Nodup` of the 17 non-EOK codes plus the value table.
- stdint: 28 alias names listed verbatim; wrappers are identity; we prove involutive composition (complementing existing identity/no-truncation theorems).
- cinttypes: wrapper tables are generated from the 14 source family suffixes and conversion groups; `cinttypesPriWrapperNames` has 6 groups (`d,i,o,u,x,X`) = 84 unique names, `cinttypesScnWrapperNames` has 5 groups (`d,i,o,u,x`) = 70 unique names. `cinttypesPriGenericFrag`/`cinttypesScnGenericFrag` mirror `cinttypes_pri`/`cinttypes_scn` collapsing `"i"` to `"d"`; `cinttypesExplicitFrag` models the explicit wrappers returning their own conversion char (so `prii*`/`scni*` return `"i"` in source while generic `pri("i")` returns `"d"`).
- intrinsics: new generic `intrinsicsSelectMore`, `intrinsicsRawEqMore`, prefetch/static-known models; unrelated to existing `StdlibCompatLang` models except same source functions, and theorem statements differ (same-value select, generic raw_eq symmetry/false, generic prefetch + static-known false).
- simdx:
  - `simdxIota`/`simdxRepeat`/`simdxZeros` treat non-positive counts as empty and positive counts via `List.range`/`List.replicate`; `Nat` lane values for iota/zeros.
  - `simdxExtract` checks `index < 0 ∨ items.length ≤ index` then `items[index.toNat]?`; index result uses explicit proof binder `items[index.toNat]'hlt`.
  - `simdxInterlace` recursively pairs elements while both lists have elements; membership law is subset (`x ∈ interlace → x ∈ first ∨ x ∈ second`) since elements beyond the shorter list are dropped.
  - `simdxDeinterlace` splits by alternating positions (`even`/`odd` in source pushes every second index); `simdxDeinterlace.induct` gives length sum and alternating-size bounds.
  - `simdxCountTrues` counts `true`; `simdxFirstTrue` returns an `Option Nat` index recursively with successor shift; laws characterize none iff all false, and a some result's index bound/bit and all earlier bits false.
  - `simdxReverseOrder` is modelled by `List.reverse`; `simdxShiftNorm` mirrors source `amount % count` truncating modulo (Lean `Int.tmod`) then adds `count` when negative; `simdxRotateLeft` uses `drop shift ++ take shift`; `simdxRotateRight` normalizes and delegates to `simdxRotateLeft` with `len - shift`.
  - `simdxShiftElementsLeft`/`Right` use `amount < 0 -> shift = 0`, positive `amount.toNat`; left high amount returns all zeros, right high shift returns all zeros; list contents otherwise copied/zero-filled as in source.
  - `simdxPrefixScanFrom` carries `running + x` right-recursively; `simdxMergeShiftFrom` computes `j = i + shift`, uses `second.getD j.toNat x` when `0 ≤ j < second.length`, else keeps `x`, and recurses over `first` with `i+1`.
  - `simdxSuggestVectorLength` clamps `suggested <= 0` to width 1 then clamps width above `bitSize` to `bitSize` (so non-positive `bitSize < 1` yields `bitSize`).

## Theorem list (49)

**`cstdio.x` (7):**
`cstdio_stream_constants`, `cstdioVbufModel_ok_iff`, `cstdioSetbufModel_ok_iff`, `cstdioModeParse_invalid`, `cstdioModeParse_valid`, `cstdioParseIntOrZero_spec`, `cstdioValueInt_spec`.

**`cwchar.x` (6):**
`cwcharFwideLookup_append_self`, `cwcharFwideModel_existing`, `cwcharFwideModel_absent`, `cwcharFwideModel_sticky`, `cwcharWcsncpyModel_spec`, `cwcharMbrtowcModel_spec`.

**`cstdlib.x` (4):**
`cstdlibMemalignment_partition`, `cstdlibCalloc_overflow`, `cstdlibCalloc_zero_count`, `cstdlibAlignedAllocModel_spec`.

**`cthreads.x` (5):**
`cthreadsJoinModel_preconditions`, `cthreadsJoinModel_completion`, `cthreadsDetachModel_spec`, `cthreadsMtxUnlockModel_spec`, `cthreadsTimedWaitDecision_spec`.

**`fenv.x` (4):**
`fenvApplyMask_spec`, `fenvApplyMask_examples`, `fenvUpdateDefault_spec`, `fenvPlatformKindModel_spec`.

**`cstdver.x` (2):**
`cstdver_header_versions`, `cstdverEndianNativeModel_spec`.

**`cerrno.x` (1):**
`cerrno_codes_table_distinct`.

**`stdint.x` (1):**
`stdint_aliases_and_involutions`.

**`cinttypes.x` (2):**
`cinttypes_wrapper_tables_complete`, `cinttypes_generic_vs_explicit_fragments`.

**`intrinsics.x` (3):**
`intrinsicsSelectMore_same`, `intrinsicsRawEqMore_symm_false`, `intrinsicsPrefetch_static_spec`.

**`simdx.x` (14):**
`simdxGenerators_spec`, `simdxJoin_spec`, `simdxDeinterlace_spec`, `simdxReverseOrder_spec`, `simdxExtract_spec`, `simdxInterlace_spec`, `simdxCountTrues_spec`, `simdxFirstTrue_spec`, `simdxShiftNorm_lt`, `simdxRotate_spec`, `simdxShiftElements_spec`, `simdxPrefixScan_spec`, `simdxMergeShift_spec`, `simdxSuggestVectorLength_spec`.

## Key laws

- **cstdio constants and validation:** exact values of all 16 stream constants (`cstdio_stream_constants`), including mode/seek distinctness, `BUFSIZ = 2 * 4096`, `TMP_MAX = 62^3 = TMP_MAX_S`, `EOF + 1 = 0`, and `FPOS_TYPE = "integer"`. `setvbuf` succeeds iff mode is an allowed buffering mode and handle is positive (`cstdioVbufModel_ok_iff`); `setbuf` succeeds iff handle is positive (`cstdioSetbufModel_ok_iff`). `freopen` mode grammar rejects empty/bad first char/duplicate `+`/invalid char (`cstdioModeParse_invalid`), accepts `r/r+/w/w+/a/a+` with the exact read/write/append/truncate/create flag tuple, and ignores `b`/`x` placement (`cstdioModeParse_valid`). `parse_int_or_zero` returns the parsed value on success and 0 on failure (`cstdioParseIntOrZero_spec`); `value_int` dispatches int/float/char/bool exactly (`cstdioValueInt_spec`).
- **cwchar orientation and conversion contracts:** `fwide` on an existing handle is sticky — any later mode returns the recorded orientation unchanged (`cwcharFwideModel_sticky`, using last-match lookup `cwcharFwideLookup_append_self`); existing lookup returns pair with unchanged state (`cwcharFwideModel_existing`); absent handle returns 0/no state change for mode 0 and appends ±1 otherwise (`cwcharFwideModel_absent`). `wcsncpy` returns `ok 0` for non-positive count, `outOfRange` when `count > 0` and `dstBytes < 2*count`, else `ok count.toNat` (`cwcharWcsncpyModel_spec`). `mbrtowc` yields NUL/0 on empty input, forwards decoded pairs on nonempty success, and maps nonempty decode failure to `invalidData` (`cwcharMbrtowcModel_spec`).
- **cstdlib allocation contracts:** `memalignment` is exactly partitioned (`=0 ↔ size≤0`, `=16 ↔ 16≤size`, `=8 ↔ 0<size<16`, `cstdlibMemalignment_partition`). `calloc` rejects nonzero count with `size > INTEGER_MAX / count` (`cstdlibCalloc_overflow`), and count 0 with nonnegative size yields `some []` (`cstdlibCalloc_zero_count`). `aligned_alloc` routes bad alignment to `invalidInput`, negative size (after valid alignment) to `outOfRange`, and valid alignment/nonnegative size to `ok size.toNat` (`cstdlibAlignedAllocModel_spec`).
- **cthreads state machines:** join precondition priority is not-started > detached > already-joined > missing-handle and errors leave state untouched (`cthreadsJoinModel_preconditions`); otherwise success returns `ok (result.getD 0)` and marks joined while runtime failure returns `runtimeFailure` unchanged (`cthreadsJoinModel_completion`). Detach errors already-detached/already-joined/missing-handle and success marks detached (`cthreadsDetachModel_spec`). Recursive unlock decrements depth and skips sync when depth>1; final owner-depth unlock resets owner/depth and requests sync; non-owner delegates without changing state (`cthreadsMtxUnlockModel_spec`). Absolute deadline conversion returns none for `deadline ≤ now` and `some (deadline - now)` otherwise (`cthreadsTimedWaitDecision_spec`).
- **fenv flag/environment/platform:** `fenvApplyMask` is componentwise `if mask then captured else current`, and is idempotent when reapplied with the same captured flags (`fenvApplyMask_spec`); concrete set/clear example (`fenvApplyMask_examples`). Default-environment update preserves flags and resets round to 0 (`fenvUpdateDefault_spec`). Platform-kind selection gives windows priority, then arm64/aarch64 to unix_arm64, else unix_x86 (`fenvPlatformKindModel_spec`).
- **cstdver / cerrno / stdint / cinttypes:** all 15 C23 header constants and 15 header functions are 202311 (`cstdver_header_versions`); endian returns big iff input is `"big"` (`cstdverEndianNativeModel_spec`). All 18 errno codes match their exact table and the 17 non-EOK codes are pairwise distinct (`cerrno_codes_table_distinct`). The 28 stdint alias names are complete/nodup and all wrappers are involutions (`stdint_aliases_and_involutions`). The PRI/SCN wrapper-name tables account for 84 and 70 unique wrappers (`cinttypes_wrapper_tables_complete`); generic `pri/scn` collapse `i -> d` while explicit wrappers preserve `i`, and `d/u/o/x/X` map to themselves (`cinttypes_generic_vs_explicit_fragments`).
- **intrinsics:** `select_unpredictable` with identical branches returns that value for either condition (`intrinsicsSelectMore_same`); `raw_eq` is symmetric and false iff arguments differ (`intrinsicsRawEqMore_symm_false`); all prefetch/nontemporal-store operations are `Unit` no-ops for any value type and `is_val_statically_known` is always false (`intrinsicsPrefetch_static_spec`).
- **simdx:** generators have conditional lengths and element laws (`simdxGenerators_spec`); `join` appends and has length/sum and membership laws (`simdxJoin_spec`); `interlace` length is `2 * min` and elements are drawn from inputs, dropping the unmatched tail (`simdxInterlace_spec`); `deinterlace` splits alternating elements with sum of lengths equal to input length and sizes differing by at most one (`simdxDeinterlace_spec`); `extract` returns none for negative/out-of-range indices and the exact element in range (`simdxExtract_spec`); mask count is bounded and zero iff all false (`simdxCountTrues_spec`); first-true is none iff all false, and some index is in bounds with true bit and all prior bits false (`simdxFirstTrue_spec`); reverse preserves length and is involutive (`simdxReverseOrder_spec`); normalization produces a value `< len` for positive lengths (`simdxShiftNorm_lt`); rotate left/right preserve length, act as identity for amount 0, and match positive/overflow/negative examples (`simdxRotate_spec`); element shifts preserve length, are identity for amount 0 and negative amounts, and produce all-zero vectors at/over length (`simdxShiftElements_spec`); prefix scan preserves length, exposes the first accumulated value, and matches examples (`simdxPrefixScan_spec`); merge shift preserves first length and is identity when second is empty (`simdxMergeShift_spec`); vector-length suggestion matches positive, clamped-high, non-positive-suggested and small-bit-size branches plus examples (`simdxSuggestVectorLength_spec`).

## Gaps / simplifications (honest)

- **cstdio:** full printf/scanf formatting/scanning pipelines (including float/hex-float rendering and `cstdio_uint_text` bigint path) remain outside this pass; they are partially covered by the earlier `StdlibCompatLang` model. `setvbuf` actual buffering/state and `freopen` filesystem open/flush/close effects, `errno`/error messages and stream handles are abstracted. Mode model matches the source grammar but does not model `freopen` empty-path/handle reuse behavior.
- **cwchar:** actual UTF-8 encode/decode tables, byte writes, NUL padding, and capacity-byte manipulation are not modelled; `wcsncpy` result only, not destination contents; `mbrtowc` error kind/message only mapped to `invalidData`; `fwide` global table thread-safety and stream orientation interactions are abstracted; `wcsncpy_s`, `wcsncat_s`, `wide_from_bytes`, and wide I/O remain unmodelled here (some safe-copy functions are in the existing ledger).
- **cstdlib:** allocation/GC/aliasing, buffer contents beyond zero-fill abstraction, actual `Result<Bytes, Error>` payloads, `free*`, `qsort_s`/`bsearch_s`, `getenv_s`, `wctomb_s`/`mbstowcs_s` already covered elsewhere. `calloc` overflow division uses unbounded `Int`; no platform allocation failure is modelled. Aligned allocation does not model a concrete aligned address (X has no raw pointers).
- **cthreads:** real thread spawn/join/detach scheduling, OS mutex/condvar outcomes, wall clock, and `thread.yield` are not modelled; `joinSucceeds`/`detachSucceeds` are parameters. Result slots are abstracted to `Option Int`; TSS destructors, call_once, timed-lock spin/yield timing, and condition variable wait outcomes are not re-modelled here (existing ledger covers TSS/sleep/once/mutex lock).
- **fenv:** no actual FPU environment get/set/raise/clear, platform detection (`_runtime_os_platform_info`), or bit-level mask translation (already in `StdlibCompatLang`/`StdlibCompatCMore`). Flag state is a five-Bool record rather than raw integer bits; `fenvApplyMask` is idempotence only for the same captured flags; handle nonzero `set_environment`/`update_environment`, error paths and rounding hardware are abstracted. `fenv_get_round_decimal`/`fenv_decimal_to_round` mappings are already in existing ledger.
- **cstdver:** platform runtime info is a string parameter; only the source's big-vs-not-big branch is modelled. Header version constants/functions are constant-equal; all 15 are verified explicitly, but runtime macro availability beyond these constants is not modelled.
- **cerrno:** per-thread cell storage/update, `cerrno_from_kind`/`to_kind` mapping and `set_from_error` are covered by the existing `StdlibCompatLang` ledger and not duplicated; this pass adds only the full literal table + distinctness law.
- **stdint:** aliases and functions are compile-time/pass-through; fixed-width two's-complement bit semantics for e.g. `int8` bit patterns are not modelled (existing ledger covers identity/no-truncation).
- **cinttypes:** wrapper tables verify name set cardinality/uniqueness and fragment mapping at the table level; each of the 154 explicit functions is represented by the uniform table construction rather than separate Lean definitions, and `imaxdiv` quotient/remainder contracts remain covered by existing `cDivMod` model (not duplicated). No actual printf/scanf execution is modelled; generic `SCN` accepts `X` in source but there is no explicit `scnX` wrapper group, reflected in the 5-group/70 table.
- **intrinsics:** trap/unreachable/panic behavior, assume/assert, hints, catch_unwind, caller_location, ub/overflow checks, breakpoint/cold path are already covered by the existing `StdlibCompatLang` model; this pass only adds same-value select, generic raw_eq symmetry/false, and generic prefetch/static-known laws. Compiler backend semantics, UB, unwinding ABI and actual prefetch effects are not modelled.
- **simdx:** vectors are ordinary lists (no hardware lanes, fixed-width wrap, or vector width); `simdx_len`, `simdx_last_true`, value count/first/last index, `simdx_prefix_scan_with_func`, `simdx_suggest_vector_length_for_cpu`, `simdx_min_int`, and `simdx_zeros`'s direct loop (we model it as `simdxRepeat 0 count`) are not separately theorem-proved here. Rotate normalization uses Lean `Int.tmod` (truncating remainder) and assumes non-empty lists for length-bound theorem; empty-list behavior is covered by length/zero laws and examples. `merge_shift` destination uses `getD` fallback; no mutation/aliasing of vectors is modelled.
- **Global:** no runtime FFI (`_runtime_*`) bodies are verified; all models are pure contracts over abstract data. No 64-bit signed overflow, float arithmetic/rounding, filesystem/OS, concurrency or GC effects are captured.
