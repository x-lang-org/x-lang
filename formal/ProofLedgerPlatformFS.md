# Proof Ledger: StdlibPlatformFS

**File:** `formal/XDesign/StdlibPlatformFS.lean`
**Namespace:** `XDesign.Stdlib.PlatformFS` (with nested module namespaces)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibPlatformFS.lean
```
**Check result:** exit 0, no errors (only deprecation/linter/unused-variable warnings). `lake build` was not run and the build root was not edited.
**Checks:** 726 `theorem` declarations (627 in the base namespaces plus 99 in the later `PlatformDeep` namespace covering TZif, Go layout lex/format/parse, ctime strptime, flagmore parser state machine, path lexical/glob/volume helpers, fs walk/mode helpers, process env/which/shell/exec, osx/user text models, syscall/slog/reflect helpers); no `sorry`, `admit`, custom `axiom`, or `native_decide`. An earlier temporary `#print axioms` sweep over 538 declarations found no `sorryAx` and no user axioms; every theorem in that sweep depended only on subsets of `[propext, Classical.choice, Quot.sound]`: 158 depend on no axioms, 223 only on `[propext]`, 108 on `[propext, Classical.choice, Quot.sound]`, 33 on `[propext, Classical.choice]`, and 16 on `[propext, Quot.sound]` (total 538). The 18 wave-3 additions (4 osstr, 4 TimeCore, 10 TimeExt) and the 71 Time/OS full-pass additions (66 in `TimeOsFull`, plus 1 `Quick`, 2 `Slog`, 2 `Syscall`) are ordinary kernel proofs in the same file; the file compiles exit 0 without `sorry`/`admit`/custom axioms/`native_decide`, but the full `#print axioms` sweep was not recomputed for the 627 total. Four concrete `decide` checks in `TimeOsFull` (`parse_rfc2822_model_comment_example`, `layout_parse_offset_examples`, `ctime_scan_offset_examples`, `ctime_scan_offset_error_examples`) use a declaration-local `set_option maxRecDepth 10000 in` solely to elaborate concrete reduction; no theorem uses `native_decide` or unsafe evaluation.

## Model conventions and assumptions

- Strings and byte sequences are `List Nat` of character/byte codes (`Str`), matching X's character-as-integer view. `/` = 47, `\` = 92, `.` = 46, `*` = 42, `?` = 63, `:` = 58, `;` = 59, `=` = 61, `-` = 45, `+` = 43, `%` = 37, `"` = 34, `[` = 91, `]` = 93.
- `Res α := ok α | err kind msg` models X `Result`; `kind` is the integer code of `errors.kind_code` (0 not_found, 1 permission_denied, 2 already_exists, 3 invalid_input, 4 invalid_data, 5 out_of_range, 6 unsupported, 7 interrupted, 8 would_block, 9 io_failure, 10 invalid_state, 11 other). `runtimeErrKind status = if status > 0 then status - 1 else other`, matching `errors.from_runtime`'s positive status -> kind code convention used by most modules. `Winffi` uses the source's different `status == 0` success convention explicitly.
- X integer `/` and `%` truncate toward zero (`xdiv` / `xmod`, defined via `Int.tdiv` / `Int.tmod`); floor division/modulo are separate `floorDiv` / `floorMod` (`Int.fdiv` / `Int.fmod`) with supporting lemmas. This distinction is exercised by `TimeExt` rounding/truncation, `Timex` floor/ceil division, and `Ctime` formatting.
- **X string interpolation semantics:** X double-quoted string literals support `{expr}` interpolation (and `{{`/`}}` literal braces). This is reflected in the models of `flagx_getter_string` (`"{current}"` interpolates the getter value), `quick_any_text` (`"{value}"` renders the value), `syscall_errno_error` (`"errno {errno}"`), and `syscall_dll_error_error` (`"{problem.objname}: ..."`). The ledger notes this explicitly because treating those literals as raw text would change the contracts.
- OS syscalls, file/process metadata, environment lookup, randomness, floating-point conversions, and non-ASCII UTF-8/UTF-16 encodings are modeled as documented abstract state/contracts where indicated below; the Lean model proves the deterministic control flow, formatting, validation, and error-classification laws over those abstractions rather than runtime internals.
- `timeepoch.x` and the Gregorian/floor-division portion of `time.x` (`isLeap`, `daysInMonth`, `daysFromCivil`, `floorDiv`/`floorMod`) were already covered in `StdlibNetPath.lean` / `ProofLedgerNetPath.md`; this file focuses on previously uncovered functions and only restates the helpers needed as dependencies. No duplicate ledger claim is made for those already-proved contracts.

## Coverage and theorem list (by source module)

### Shared root helpers — namespace `XDesign.Stdlib.PlatformFS` (13 theorems)
Modeled: padding (`padLeft`), truncating and floor division/modulo lemmas (`floorDiv`/`floorMod`, `xdiv`/`xmod`), and list-all character predicates (`allChars`, `containsByte`).
Key laws: padding length/no-op/exactness; floor modulo nonnegativity/< divisor and `q*b + r = a`; agreement of floor helpers with Euclidean `ediv`/`emod`; truncating `xdiv`/`xmod` multiplication identity and nonnegative specialization; `allChars` and byte-membership iff characterizations.
Gaps / assumptions: these are shared model utilities, not standalone X source functions; restrictions on divisor sign are explicit in theorem hypotheses.
Theorems: padLeft_length, padLeft_id_of_ge, padLeft_exact, floorMod_nonneg, floorMod_lt, floorDiv_mul_add, floorDiv_eq_ediv, floorMod_eq_emod, xdiv_mul_add, xdiv_of_nonneg, xmod_of_nonneg, allChars_true_iff, contains_byte_true_iff

### `stdlib/platform/fs/osstr.x` — namespace `Osstr` (13 theorems)
Modeled: `osstr_split_at_checked` (index validity, slice concatenation), `osstr_is_ascii` (exact all-bytes <= 127 characterization and 7-bit/8-bit examples), `osstr_eq_ignore_ascii_case` (ASCII case-folding equivalence, reflexivity, examples), the encoded-byte slice length invariant (`slice_encoded_bytes_length`), the `osstr_new`/`osstr_as_encoded_bytes`/`osstr_from_encoded_bytes_unchecked`/`osstr_into_encoded_bytes`/`osstr_as_os_str`/`osstr_to_os_string`/`osstr_into_os_string`/`osstr_into_boxed_os_str` copy/alias identities, and `osstr_split_at` panic behavior as a checked-split guard (`osstrSplitAtPanicModel`).
Key laws: split succeeds iff the index is within bounds and concatenates back to the input; ASCII accepts exactly bytes <= 127; ASCII case-insensitive equality is equivalent to per-byte case-folded equality and is reflexive.
Gaps / assumptions: `osstr_to_str`/`into_string` UTF-8 validation and `to_string_lossy`/`display` UTF-8 repair are not modeled. `osstr_new`/copy aliases and the `osstr_split_at` panic contract are now modeled as identity/checked-split wrappers. `bytes.equal_fold` is assumed to implement ASCII-only case folding; non-ASCII bytes are not folded.
Theorems: split_at_checked_none_iff, split_at_checked_concat, is_ascii_iff, is_ascii_rejects_high_byte,
is_ascii_accepts_utf8_ascii, eq_ignore_ascii_case_iff, eq_ignore_ascii_case_refl,
eq_ignore_ascii_case_example, slice_encoded_bytes_length, osstr_copy_aliases,
osstr_copy_alias_examples, osstr_split_at_panic_matches_checked, osstr_split_at_panic_none_iff

### `stdlib/platform/fs/filelock.x` — namespace `Filelock` (6 theorems)
Modeled: `filelock_open`, `filelock_try_open` (nonblocking=true), `filelock_unlock`, and accessors `path`/`is_exclusive`; runtime lock state is abstracted by a status/payload contract with `runtimeErrKind`.
Key laws: `open` returns `ok` exactly when runtime status is 0 and populates `handle`/`path`/`exclusive` from arguments; failure maps the status to the error kind; `try_open` is nonblocking; accessors round-trip fields; `unlock` succeeds iff status is 0.
Gaps / assumptions: actual advisory locking, cross-process exclusivity, `filelock_is_open`, blocking waits, and OS handle lifecycles are runtime effects and are not modeled.
Theorems: open_ok_iff, open_success_fields, open_failure_kind, try_open_uses_nonblocking, accessor_roundtrip,
unlock_ok_iff

### `stdlib/platform/fs/filesystem.x` — namespace `Filesystem` (18 theorems)
Modeled: `filesystem_open` mode selection and validation over `OpenMode` (`openMode`), including explicit rejection of `truncate` without `write`; string insertion/sorting helpers (`insertStr`, `sortStrings`); `fileInfoMode` (directory bit only).
Key laws: exact characterization of every open-mode branch (append selects `a+`/`a`, append ignores truncate when write is permitted, truncate selects `w+`/`w`, create-new selects `w+`/`w`, existing write selects `r+`, read-only selects `r`); create requires write/append/truncate; `truncate` without `write` is rejected including with `append`; the truncate validation branch is reachable; valid combinations return a mode; sorted strings preserve membership and length; file-info mode reports the directory bit.
Gaps / assumptions: actual `_runtime_fs_open`, reads/writes, directory walking, metadata fields, `exists`, and file permissions are abstracted; `fileInfoMode` deliberately ignores stored `mode_value` (only the directory bit is returned by source).
Theorems: open_no_access_error, open_create_requires_write, open_truncate_requires_write,
open_append_selects_read, open_append_selects_no_read, open_append_ignores_truncate,
open_truncate_selects_read, open_create_new_selects, open_create_existing_is_rplus,
open_existing_write_is_rplus, open_read_only_is_r, open_truncate_branch_reachable,
open_valid_returns_ok, insertStr_mem, sortStrings_mem, sortStrings_length, file_info_mode_examples,
open_create_branch_only_when_writing

### `stdlib/platform/fs/fstest.x` — namespace `Fstest` (34 theorems)
Modeled: path text helpers (`baseName`, `parentName`, `join`), slash splitting/normalization (`splitSlash`, `normPath`), meta-character detection and `segmentMatch` (`*`/`?` matcher), directory/symlink entry predicates, absolute/relative symlink-target normalization (`resolveSymlinkTarget`), simulated handle read/read-at/seek behavior including negative-count validation.
Key laws: slash-free names are their own base names and have no parent slash split; join unit/identity and non-root prefix behavior; `hasMeta` iff a `*` or `?` occurs (brackets and backslash are literal, matching `segment_match`); entry predicates classify dir/symlink; normalized-path examples and leading-`..` clamping; absolute targets normalize from the MapFS root and relative targets from the parent; segment matching examples; read-at directory/offset/negative-count contracts; negative `max_bytes` rejection; zero-count/at-end reads and step non-overshoot; seek end/current/invalid-bound and committed-target rules.
Gaps / assumptions: real filesystem state, symlink resolution cycles/depth cap (40) and complete virtual resolver behavior, wildcard character classes/backslash escapes (intentionally not supported), and OS handle mutation are not modeled. `has_meta` now only recognizes `*` and `?`, and `fstest_handle_read`/`read_at` reject negative counts as `invalid_input`; `fstest_norm_path` clamps leading `..` at root (differs from Go `path.Clean`), and `fstest_lstat` error-message prefixing remains a source quirk.
Theorems: indexOfSlash_eq_none_of_no_slash, slice_text_properties, dropWhileSlash_eq_self,
takeUntilSlash_eq_self, base_name_no_slash, parent_name_no_slash, join_dot, join_empty,
join_nonroot_prefix, join_parent_base_no_slash, base_name_examples, parent_name_examples,
allChars_false_iff, isMetaChar_iff, has_meta_iff, has_meta_examples, dir_entry_not_symlink,
symlink_entry_not_dir, norm_path_examples, norm_path_clamps_leading_dotdot,
resolve_symlink_target_examples, segment_match_examples, handle_read_at_dir_error,
handle_read_at_offset_range, handle_read_at_negative_count, handle_read_at_full,
handle_read_at_zero_count, handle_read_negative_max_bytes, handle_read_step_at_end,
handle_read_step_no_overshoot, handle_seek_end_zero, handle_seek_current_zero,
handle_seek_invalid_bound, handle_seek_committed_target

### `stdlib/platform/time/time.x` + `timeepoch.x` — namespaces `TimeCore` (63 theorems) and `TimeEpochExtra` (6 theorems)
Modeled: `Duration`/`Instant`/`DateTime` core arithmetic and comparison; date/time validity and construction (`makeDate`, `toUnixSeconds`, `dateValid`); ISO-8601 formatting/parsing (`formatDate`, `formatClock`, `iso8601`, `parseIso8601` with fractional seconds and timezone offsets including optional `:SS` seconds and `±24:00`); weekday/day-of-year; Unix nanosecond conversion; `durationRound`/`durationTruncate`; `formatDurationFraction`/`durationString`; Unix millisecond/microsecond part decomposition; `timeFloorModM` (source `time_floor_mod` exact truncating-remainder plus single correction); epoch extra helpers (`calcMonthDay`, `calcYearDay`, hours/minutes/seconds/day decomposition, month numbering).
Key laws: Duration addition commutative/associative, subtraction/add cancellation, negate involutive, comparison reflexive/antisymmetric, zero/negative/abs laws; Instant add/sub cancellation and difference symmetry; valid date/time exact iff conditions including Feb 29; date conversion success/rejection and epoch/offset cancellation; ISO examples, parser rejection and roundtrip samples including second-bearing offsets and `±24:00`; floor-mod/div properties for positive divisor; `timeFloorModM` equals mathematical floor modulo for positive divisors and retains the single-correction quirk for non-positive divisors (examples `time_floor_mod_examples`, `time_floor_mod_nonpositive_quirk`); weekday bounds/epoch/names; day-of-year Jan 1 and examples; datetime comparison/equality laws; rounding/truncation multiples, non-positive units, half-away-from-zero and examples; duration-string reconstruction for nonnegative values; Unix ms/us part bounds including `-1`; epoch decomposition and calendar helper identities (`epochDayDecompose`, month/day and year/day examples).
Gaps / assumptions: runtime `now`/local-zone/`gmtime` hooks and every parser edge case are not modeled line-by-line. The updated parser uses the `+ 6` bounds check, accepts optional `:SS` offset seconds and `±24:00`, matching the formatter for second-bearing offsets and offset `±86400`; `timeFloorModM` now models both positive-divisor equality with floor-mod and the source's non-positive-divisor quirk, and `time_format_duration_fraction` is documented for magnitude-positive callers. Civil-date inverse conversion, `from_unix_seconds` offset validation, strict RFC3339 bounds, RFC2822 formatting/token parsing, checked datetime/duration overflow paths, and microsecond duration parsing are implemented in source and synced in `TimeOsFull` below; full duration parser coverage and overflow semantics of all datetime helpers are not modeled there. Existing `StdlibNetPath` proofs already cover leap/month/daysFromCivil/floorDiv basics.
Theorems (TimeCore): duration_add_comm, duration_add_assoc, duration_sub_add_cancel, duration_negate_involutive,
duration_compare_self, duration_compare_antisym, duration_is_zero_iff, duration_is_negative_iff,
duration_abs_nonneg, duration_abs_neg, duration_total_seconds_trunc_nonneg,
duration_total_seconds_examples, instant_add_sub_cancel, instant_difference_antisym, valid_date_iff,
valid_time_iff, valid_date_feb29, valid_date_rejects_bad_month, make_date_ok_iff,
to_unix_seconds_success, to_unix_seconds_rejects_invalid_date, to_unix_seconds_rejects_invalid_time,
to_unix_seconds_rejects_offset, to_unix_seconds_epoch, to_unix_seconds_offset_cancels,
iso8601_epoch, iso8601_nanos, iso8601_offset_examples, iso8601_offset_86400_emits_24,
parse_digits_examples, parse_iso8601_examples, parse_iso8601_rejects, parse_iso8601_offset_examples,
parse_iso8601_roundtrip_samples, floor_mod_properties_positive, weekday_bounds, weekday_epoch,
weekday_name_epoch, day_of_year_jan1, day_of_year_examples, date_valid_iff, datetime_compare_self,
datetime_compare_antisym_on_nanos, datetime_compare_invalid_left, datetime_equal_refl,
duration_round_nonpositive_unit, duration_truncate_nonpositive_unit, duration_round_is_multiple,
duration_round_exact_multiple, duration_round_examples, duration_truncate_examples,
duration_round_half_away_from_zero, format_duration_fraction_examples,
format_duration_fraction_reconstruct_nonneg, duration_string_zero, duration_string_examples,
unix_milliseconds_parts_bounds, unix_microseconds_parts_bounds, unix_milliseconds_negative_one,
time_floor_mod_eq_floorMod_positive, time_floor_mod_positive_bounds, time_floor_mod_examples,
time_floor_mod_nonpositive_quirk
Theorems (TimeEpochExtra): month_numeric_identity, day_seconds_bounds, epoch_day_decompose, hours_minutes_seconds_bounds,
calc_month_day_examples, calc_year_day_examples

### `stdlib/platform/time/time_ext.x` — namespace `TimeExt` (43 theorems)
Modeled: `locationString`, `datetimeIsZero` (all fields including offset), `monthName`, week/ISO-week calculations, `roundNanos` (including symmetry), Unix nanosecond normalization/splitting/application, truncation-toward-zero examples, parse-error text selection, number padding, timezone abbreviation lookup, substring matching, offset text formatting, big-endian `readU32`/`readI32` helpers, and the fractional-second run/format segment model (`timeExtFracRunCountAux`/`timeExtFracRunCount`, `timeExtFormatFractionPart`).
Key laws: location name precedence and examples; zero datetime iff every field including `offset_seconds` is zero; month/week examples and week-count bounds; rounding zero/unit-multiple/symmetry/examples and non-positive-unit datetime behavior; truncation toward zero examples matching `duration_truncate`; normalize/split/apply reconstruct Unix nanos and parts; parse-error branches/defaults; pad length/no-op/examples; abbreviation length bound and examples; match-at iff/out-of-range/examples; offset examples; big-endian 32-bit bounds and sign extension/examples; fractional run cap `<= 9`, zero-digit padding, nine-digit trimming and zero-nine omission with length bounds and examples.
Gaps / assumptions: the full `time_ext_format_layout` Go-style layout interpreter and `time_ext_parse_layout` body are not formally modeled line-by-line; only the fractional-run count, zero/nine fraction segment helpers (here), and the offset/fraction/has-fraction parser helpers plus transition-offset/`datetime_in` models (`TimeOsFull` below) are modeled. Local-time zone database/TZif binary parsing, filesystem probing, and runtime clock/channel effects are abstracted; `load_location` name validation/UTC aliases are modeled in `TimeOsFull`. `datetime_is_zero` requires zero offset and `datetime_truncate` uses truncating division toward zero rather than floor; `datetime_in` now selects the transition offset (DST-aware) in source and in the `TimeOsFull` model, and `offset_text_seconds` always emits `±HH:MM:SS`.
Theorems: location_string_name_precedence, location_string_examples, datetime_is_zero_iff,
datetime_is_zero_requires_zero_offset, month_name_examples, weeks_in_year_cases,
weeks_in_year_examples, iso_week_examples, round_nanos_zero, round_nanos_symm, round_nanos_examples,
round_nanos_multiple, normalize_unix_nanos_bounds, split_unix_nanos_reconstruct,
apply_nanos_parts_reconstruct, datetime_round_nonpositive_unit, datetime_truncate_nonpositive_unit,
datetime_truncate_toward_zero_examples, parse_error_text_branches, parse_error_text_default,
pad_number_length, pad_number_noop, pad_number_examples, tz_abbrev_examples, tz_abbrev_length_le,
match_at_true_iff, match_at_out_of_range, match_at_examples, offset_text_examples,
read_u32_be_bounds, readI32Val_bounds, read_i32_be_sign_extension, read_i32_be_examples,
timeExtFracRunCountAux_le, timeExtFracRunCount_le, timeExtFracRunCount_cons, timeExtFracRunCount_examples,
time_ext_format_fraction_zero_digit, time_ext_format_fraction_zero_length_le,
time_ext_format_fraction_nine_length_le, time_ext_format_fraction_zero_nine,
time_ext_format_fraction_examples, time_ext_format_fraction_at_length_le

### `stdlib/platform/time/ctime.x` — namespace `Ctime` (12 theorems)
Modeled: `ctimePad2`/`ctimePadDay`, short weekday/month names, `ctimeAsctime`, offset formatting, 12-hour conversion, `ctimeSpec` conversion-specifier table, fueled `ctimeStrftime`, and `ctimeWcsftime` alias.
Key laws: 12-hour conversion bounds and examples; offset formatting examples; day padding examples; short-name/asctime epoch examples; strftime basic/AM-PM/zone examples; trailing `%` and unsupported `%Q` error contracts; `wcsftime` equals `strftime`.
Gaps / assumptions: runtime time-zone/local-time conversion, `ctime_clock` OS CPU timer, `ctime_timespec_getres` platform probing, and full C-locale `strftime` corner cases/overflow are not modeled. Source added `%V`/`%G`/`%g` strftime conversions, `ctime_mktime_local` (fixed-point local-zone conversion; kept `ctime_mktime` offset-field semantics for compatibility), and full `ctime_strptime`/`ctime_parse_asctime`/`ctime_parse_ctime`; `TimeOsFull` models format expansion, `%z` offset scanning, asctime newline stripping and token parsing, while the full strptime conversion body/date defaults are covered by tests rather than a line-by-line Lean model. `%C` uses truncating division for negative years (quirk); the source's millisecond-style `cpu_ns * 1000000 / 1000000000` overflow is noted below.
Theorems: ctime_hour12_examples, ctime_hour12_bounds, ctime_format_offset_examples, ctime_pad_day_examples,
ctime_short_names, ctime_asctime_epoch, ctime_strftime_basic_examples, ctime_strftime_ampm_examples,
ctime_strftime_zone_examples, ctime_strftime_trailing_percent, ctime_strftime_unsupported,
ctime_wcsftime_eq

### `stdlib/platform/time/timex.x` — namespace `Timex` (27 theorems)
Modeled: int64 bounds and checked add/sub/mul/div, saturating add/sub/mul, duration constructors/constants/max, overflow-checked constructors (`durationNewChecked`, `durationFromDaysChecked`, `durationFromWeeksChecked`, `durationFromMicrosChecked`), `durationNanosAbs`, subsecond nanos/micros/millis, `durationAbsDiff`, checked/saturating duration arithmetic, `timexFloorDiv`/`timexCeilDiv`.
Key laws: constants/constructors examples; overflow-checked constructors return `some` for in-range values (boundary examples) and `none` on overflow; checked constructors equal the mathematical formula in range; absolute-value nonnegativity and zero characterization; subsecond bounds/examples; abs-diff nonnegativity/symmetry/zero iff; checked operations return `some`/`none` at representable/overflow boundaries and examples; checked multiply by one; division by zero rejection; saturating add/sub bounds and examples; floor division equals the shared `floorDiv`; floor/ceil examples.
Gaps / assumptions: floating-point `as_secs_f64`/`from_secs_f64`/`as_millis_f*` conversions and float rounding are unmodeled (the source now rejects out-of-range float mul/div results by runtime failure; the Lean model does not formalize float arithmetic); actual machine two's-complement overflow width is represented by explicit `int64Min`/`int64Max` bounds; the fixed integer constructors check multiplication/addition before forming a duration and abort via `_runtime_fail` on overflow (modeled as `none`). Checked negation/abs (including `INTEGER_MIN` `none`), checked nanosecond construction, and checked division-duration floor/ceil are modeled in `TimeOsFull` below.
Theorems: timex_duration_constants_examples, timex_duration_constructors_examples,
timex_duration_constructors_checked_examples, timex_duration_from_days_checked_some,
timex_duration_from_weeks_checked_some, timex_duration_from_micros_checked_some,
timex_nanos_abs_nonneg, timex_nanos_abs_of_nonneg, timex_nanos_abs_zero_iff,
timex_subsec_nanos_bounds, timex_subsec_examples, timex_abs_diff_nonneg, timex_abs_diff_symm,
timex_abs_diff_zero_iff, timex_checked_add_int_some, timex_checked_add_int_none,
timex_checked_add_duration_some, timex_checked_add_duration_none, timex_checked_overflow_examples,
timex_checked_mul_one, timex_checked_div_zero, timex_saturating_add_bounds,
timex_saturating_sub_bounds, timex_saturating_add_examples, timex_floor_div_eq_floor_div,
timex_floor_div_examples, timex_ceil_div_examples

### `stdlib/platform/process/process.x` — namespace `Process` (24 theorems)
Modeled: `ProcessStatus`/`ProcessOutput`/`Command`; runtime run-result decoding; exit-code/signal/success predicates; status names; command builders/accessors; path-separator predicate; `firstExisting`, `whichIn`, `which`, and shell wrapper contract.
Key laws: run failure/signaled/exited decoding; exit-code/signal None for opposite status; success iff exited with code 0 and false for signaled; status-name examples; command field/builders preserve untouched fields and set requested fields; path separator iff `/` or the platform separator occurs and examples (Windows accepts both `/` and `\`); first-existing some/none; which empty/some/none/in-path and separator-specific results; shell failure/success contract.
Gaps / assumptions: actual process spawning, argv/env handling, executable permission checks, Windows PATHEXT filesystem probing, and shell invocation are abstracted via `Process`/`firstExisting`/runtime statuses.
Theorems: process_run_failure, process_run_signaled, process_run_exited, process_exit_code_signaled_none,
process_signal_exited_none, process_succeeded_iff, process_succeeded_signaled_false,
process_status_name_examples, process_command_fields, command_with_arguments_preserves,
command_with_stdin_preserves, command_with_stdin_text, command_with_working_directory_preserves,
process_has_path_separator_iff, process_has_path_separator_examples, first_existing_some,
first_existing_none, process_which_in_empty, process_which_in_some, process_which_in_none,
process_which_empty, process_which_with_separator, process_shell_failure, process_shell_success

### `stdlib/platform/process/signal.x` — namespace `Signal` (12 theorems)
Modeled: six `Signal` constructors, `signalCode`, `decodeSignal`, runtime status wrappers (`signalUnitResult`, `signalBoolResult`), and `watch`/`raise`/`ignore`/`default`/`pending`/`take` wrappers.
Key laws: codes lie in 0..5; code is injective and round-trips through decode; examples/status mapping; each wrapper's success/failure contract under status 0 vs nonzero.
Gaps / assumptions: actual signal delivery, pending queues, handler registration, and platform signal numbering are abstract runtime effects; only the wrapper status/error mapping and enum codec are proved.
Theorems: signal_code_bounds, signal_code_injective, signal_code_decode, decode_signal_some,
signal_watch_success, signal_watch_failure, signal_raise_failure, signal_ignore_success,
signal_default_success, signal_pending_success, signal_take_success, signal_pending_failure

### `stdlib/platform/process/pty.x` — namespace `Pty` (13 theorems)
Modeled: `ptyWaitResult` process-wait decoding, `ptyResizeModel` with local dimension validation (negative rejected; max 32767 on Windows, 65535 on POSIX), `ptyNoProgressMsg`, and fueled `ptyWriteAll` loop.
Key laws: wait decoding for signaled/exited/failure; resize rejects negative/oversized rows or columns with `invalid_input` before runtime, forwards valid dimensions and reports runtime failure, and accepts zero/valid dimensions when runtime succeeds; examples cover both platform limits; write-all empty succeeds, zero progress yields the exact `io_failure` message, runtime errors propagate, and positive/unit progress terminates successfully.
Gaps / assumptions: actual PTY allocation/read/write/close/ConPTY handles are runtime effects and are not modeled; local validation mirrors the runtime limits and platform branch, while handle validity and zero-size semantics remain runtime concerns.
Theorems: pty_process_wait_signaled, pty_process_wait_exited, pty_process_wait_failure,
pty_resize_invalid_dimensions, pty_resize_forwards_valid_dimensions,
pty_resize_negative_rejected_at_model, pty_resize_examples, pty_resize_failure, pty_write_all_empty,
pty_write_all_zero_progress, pty_write_all_error_propagates, pty_write_all_unit_success_aux,
pty_write_all_unit_success

### `stdlib/platform/process/exec_ext.x` — namespace `ExecExt` (26 theorems)
Modeled: `ExecCmd`/`ExecError`/`ExitError`, `exec_ext_start` result/field contracts, error formatting/unwrapping, exit-error predicates/status string/times/sys, command field setters, explicit environment-set tracking (`envSet`), `cmdEnvironResult`/`cmdEnviron` inheritance and error behavior, `cmdSuccess`, pipe reader dispatch, signal-number mapping and `execProcessSignal` dispatch for all six signal kinds.
Key laws: start success/failure; error format examples and unwrap identity; exited iff; exit code for exited/signaled (-1); success iff code 0; signaled properties; `system_time`/`user_time` always zero; sys identity; explicit env (including empty) is returned and `cmdWithEnv` sets `envSet`; empty/unset env inherits; inherited environment errors propagate through `cmdEnvironResult` and map to `[]` in compatibility wrapper `cmdEnviron`; setters preserve other fields; success iff; pipe read stderr/other; all six signals map to fixed POSIX numbers (`interrupt=2`, `terminate=15`, `abort_process=6`, `fpe=8`, `ill=4`, `segv=11`) and dispatch to the runtime signal primitive.
Gaps / assumptions: OS spawn/kill/wait/file-descriptor behavior and timings are abstracted; the compatibility `cmd_environ` signature still collapses inherited-environment errors to `[]`, while the added `exec_ext_cmd_environ_result` exposes errors; on Windows the runtime signal primitive ignores the numeric signal and terminates the process tree.
Theorems: exec_ext_start_success, exec_ext_start_failure, exec_ext_new_cmd_fields, exec_error_error_format,
exec_error_unwrap_fields, exit_error_message_examples, exit_error_exited_iff,
exit_error_exit_code_exited, exit_error_signaled_properties, exit_error_success_iff,
exit_error_status_string_eq, exit_error_sys_identity, exit_error_times_zero, cmd_environ_uses_env,
cmd_environ_explicit_empty, cmd_environ_inherits, cmd_environ_error_empty, cmd_environ_result_error,
cmd_env_update_preserves, cmd_wait_delay_update, cmd_success_iff, pipe_read_stderr, pipe_read_other,
exec_signal_number_examples, exec_process_signal_dispatches, exec_ext_signal_cases

### `stdlib/platform/os/flagx.x` — namespace `Flagx` (17 theorems)
Modeled: `ErrorHandling` code bounds/injectivity, `FlagSet` new/init/output/parsed mutation, `FlagValue` set, `FlagGetter` get/set/string formatting, and global registration state.
Key laws: handling code bounds/injective; new field defaults; init field updates and idempotence; output/parsed setters; value set ok/error; getter set ok/error; getter string nonempty and empty-interpolation behavior returning the getter value; global initial/store fields.
Gaps / assumptions: actual flag parsing (delegated to `command_line`), callbacks, usage output, and printing are not modeled; getter result is an abstract function value.
Theorems: flagx_handling_code_bounds, flagx_handling_code_injective, flagx_new_fields, flagx_init_fields,
flagx_init_idempotent, flagx_set_output_fields, flagx_set_parsed_fields, flagx_value_set_ok,
flagx_value_set_error, flagx_getter_set_ok, flagx_getter_set_error, flagx_getter_string_nonempty,
flagx_getter_string_empty, flagx_getter_string_empty_example, flagx_global_initial_flags,
flagx_global_store_fields, flagx_global_usage_store_fields

### `stdlib/platform/os/flagmore.x` — namespace `Flagmore` (12 theorems)
Modeled: `ParsedOption`/`ParsedCommandLine`, `errorFree`, `countProvided`, `nflag`, `args`, global store/setParsed/setArgs, backtick search, `unquoteUsageText` and wrappers.
Key laws: `errorFree` always true (source behavior); `nflag` bounds/count of provided options and all-provided example; nflag empty/example; setParsed/setArgs fields; args returns positionals; backtick-none and usage-unquoting no-backtick/examples/wrappers.
Gaps / assumptions: real command-line parsing/option value validation, custom `FlagValue` mutation effects, usage rendering templates, and the full Go/GNU parser loop (interspersed/stop-at-first-positional, clusters, repeated flags) are not modeled line-by-line; the model faithfully records `error_free` as constant true and the first-two-backtick unquote behavior. Go-style boolean value parsing, inline `=` splitting, flag-spec validation, long/short lookup, and default-option insertion are modeled in `TimeOsFull` below, with full parser behavior exercised by tests.
Theorems: flagmore_error_free_true, flagmore_nflag_le_length, flagmore_nflag_empty, flagmore_nflag_example,
flagmore_nflag_all_provided, flagmore_set_parsed_fields, flagmore_set_args_fields,
flagmore_args_returns_positionals, index_of_backtick_none, flagmore_unquote_usage_no_backticks,
flagmore_unquote_usage_examples, flagmore_unquote_wrappers

### `stdlib/platform/os/logging.x` — namespace `Logging` (33 theorems)
Modeled: `LogLevel` code/name, `Logger` construction/setters/enabled, field-name validation, quoting/escaping, `formatMessageCore`, log model dispatch, field constructors, and enabled aliases.
Key laws: level code bounds/injectivity; level-name injectivity/examples; logger fields and setter idempotence/fields; enabled iff/monotonicity/examples; valid field-name exact character set; needs-quotes iff and examples; escape empty/examples/length bounds; format-message ok iff/empty/examples/invalid-field error; logging disabled ok, enabled error propagation, write success/error propagation; boolean/string field helpers; enabled aliases.
Gaps / assumptions: writer I/O, timestamp source, floating/other field types beyond string/integer/boolean, and runtime clock are abstracted; escaping models control characters below 32 and 127 with `\u00xx` plus the five named escapes (the 127 case and `logging_level_from_code`/`logging_field_float` wrapper are also synced in `TimeOsFull` below).
Theorems: logging_level_code_bounds, logging_level_code_injective, logging_level_name_injective,
logging_level_name_examples, logging_new_logger_fields, logging_enabled_iff, logging_enabled_mono,
logging_enabled_examples, logging_with_level_fields, logging_with_level_idempotent,
logging_with_pfx_fields, logging_with_timestamps_fields, logging_with_writer_fields,
logging_valid_field_name_iff, logging_valid_field_name_examples, logging_needs_quotes_iff,
logging_needs_quotes_examples, logging_escape_value_empty, logging_escape_value_examples,
logging_escape_char_length_ge_one, logging_escape_chars_length_ge, logging_escape_value_length_ge,
logging_format_message_ok_iff, logging_format_message_empty, logging_format_message_examples,
logging_format_message_invalid_field, logging_log_disabled_ok, logging_log_enabled_error_propagates,
logging_log_enabled_writes, logging_log_write_error_propagates, logging_field_boolean_examples,
logging_field_string_fields, logging_is_enabled_aliases

### `stdlib/platform/os/logx.x` — namespace `Logx` (6 theorems)
Modeled: logging flag constants (`ldate`, `ltime`, `lmicroseconds`, `llongfile`, `lshortfile`, `lutc`, `lmsgprefix`, `lstdflags`) and `logxPanicModel`.
Key laws: flag bit values; pairwise distinctness; stdflags includes date and time; panic preserves message and returns a raising outcome even if logging fails, preserving the log result separately.
Gaps / assumptions: actual output formatting/stack traces/process exit and runtime logging side effects are not modeled; panic is represented as an abstract throwing contract.
Theorems: logx_flag_values, logx_flags_pairwise_distinct, logx_stdflags_ldate_ltime,
logx_panic_message_preserved, logx_panic_log_result_preserved, logx_panic_throws_even_if_log_fails

### `stdlib/platform/os/osx.x` — namespace `Osx` (28 theorems)
Modeled: `devNull`, name-character predicate, environment expansion (`osxExpandFuel`), error predicates (`isNotExist`/`isExist`/`isPermission`), signal names, error structures/formatting/constructors, same-file predicate, integer membership, signal ignored/stop models, last-star splitting and temp-name generation.
Key laws: `/dev/null` examples; name-char iff/examples; expansion with no `$` unchanged and concrete `${}`, `$A`, `$`, unclosed interpolation examples; error predicate iff/examples/exclusivity; signal string nonempty/examples; link/syscall error formatting/types; new syscall error preserves kind and prefixes message; same-file iff/reflexive/symmetric/examples; containsInt iff; signal-ignored iff/examples; stop model; split-last-star none and temp-name no-star/examples.
Gaps / assumptions: OS file metadata, environment lookups, signal masks, process state, directory/root FS operations, `syscallErrorTimeout` (delegated to `errorx.is_timeout`), and runtime temp-token generation are abstracted; `same_file` compares size/kind/mtime only because X `FileInfo` has no inode identity. Source changes to `hostname` (runtime-first then `COMPUTERNAME`/`HOSTNAME` fallback) and macOS cache/config directories (`~/Library/Caches`, `~/Library/Application Support`) are runtime/environment behavior and are exercised by tests, not separately modeled here.
Theorems: osx_dev_null_examples, osx_is_name_char_iff, osx_is_name_char_examples, osx_expand_no_dollar,
osx_expand_no_dollar_result, osx_expand_examples, osx_is_not_exist_iff, osx_is_exist_iff,
osx_is_permission_iff, osx_error_predicates_examples, osx_error_predicates_exclusive,
osx_signal_string_examples, osx_signal_string_nonempty, osx_link_error_formatting,
osx_syscall_error_formatting, osx_new_syscall_error_fields, osx_link_error_example,
osx_same_file_iff, osx_same_file_refl, osx_same_file_symm, osx_same_file_examples,
contains_int_true_iff, osx_signal_ignored_iff, osx_signal_ignored_examples, osx_signal_stop_model,
split_last_star_none, osx_temp_name_no_star, osx_temp_name_examples

### `stdlib/platform/os/quick.x` — namespace `Quick` (23 theorems)
Modeled: `QuickSample` rendering (`quickAnyText` with interpolation, `quickValuesText`), error-message formatting, `quickMaxCount`, `quickValue`, `quickGenerateArgument`, check/check-equal loops with failure/setup outcomes.
Key laws: text examples; setup/error message identity/examples; max-count explicit/positive-scale/default and non-positive-scale fallback examples; supported-value iff and opaque unsupported/examples; generator custom/default; check zero iterations/setup failure/property failure/all-pass; check-equal zero/setup failure/mismatch. `QuickConfigModel` constructors with scale/values and their fields/max-count interaction are modeled in `TimeOsFull` below.
Gaps / assumptions: RNG implementation/distribution, property function panics, size growth schedule, printing/logging, and floating `max_count_scale` truncation are abstracted. The model treats property callbacks as abstract predicate/function results; source `quick_max_count` uses scale only when `max_count_scale > 0.0` (negative/zero falls back to 100).
Theorems: quick_any_text_examples, quick_values_text_examples, quick_check_error_message_example,
quick_check_equal_error_message_example, quick_setup_error_message_identity,
quick_max_count_explicit, quick_max_count_scale, quick_max_count_default,
quick_max_count_nonpositive_scale_examples, quick_max_count_examples,
quick_value_supported_iff, quick_value_opaque_unsupported, quick_value_supported_examples,
quick_generate_argument_custom, quick_generate_argument_default, quick_check_zero,
quick_check_setup_failed, quick_check_property_failed, quick_check_all_pass_aux,
quick_check_all_pass, quick_check_equal_zero, quick_check_equal_setup_failed,
quick_check_equal_mismatch

### `stdlib/platform/os/slog.x` — namespace `Slog` (49 theorems)
Modeled: `SlogLevel` rank/name/enabled/parse/from-rank/marshal and text/JSON level conversion; `SlogValue` constructors/accessors/equality; attrs/group/rendering; Logger/Record updates; attribute context prefix application (`slogPrefixAttr`, `slogApplyAttrContext`); JSON escaping (`\b`/`\f`, `<32` -> `\u00xx`, 127 -> `\u007f`) and record/line rendering; kind names; text/JSON handlers; discard/multi handlers; level var unmarshal; append text.
Key laws: level rank values, enabled iff, uppercase parse roundtrip/examples, from-rank roundtrip/examples, conversion to `Logging.LogLevel`; value equality iff (ignores metadata) and reflexivity; attr/group formatting examples; logger fields/new/enabled/with/withGroup nesting and first group, plus empty group name returning the logger unchanged; record add/num_attrs/clone; apply-attr-context ordering and key prefixing; JSON escape/control/record/line examples; text-line empty/group prefix; JSON handler and line apply group prefix to attribute keys; discard disabled; any-level-enabled iff and multi-handler iff/examples; level text/JSON roundtrips; level-var unmarshal preserves old level on error; append text. New accessors, timestamp/PC setters, level-var JSON marshal/unmarshal, and replace-attr models are in `TimeOsFull` below.
Gaps / assumptions: writer I/O, timestamp values (modeled as presence boolean in `SlogRecord`), source PC capture, runtime attribute context, and handler synchronization are abstracted. The model records that `slog_apply_attr_context` prefixes all attr keys (and the text handler no longer adds a second prefix), so both text and JSON handlers honor `group_prefix`; `slog_with_group` now returns the logger unchanged for an empty group name and only appends `prefix.` for nonempty names; JSON escaping now escapes `\b`/`\f`, controls below 32, and DEL (127) char-by-char instead of sequential replace.
Theorems: slogLevelRankValues, slog_level_enabled_iff, slog_level_parse_roundtrip, slog_level_parse_examples,
slog_level_from_rank_roundtrip, slog_level_from_rank_examples, slog_to_logging_level_examples,
slog_value_equal_iff, slog_value_equal_ignores_metadata, slog_value_equal_refl,
slog_value_constructors, slog_value_duration_time_kind, slog_attr_equal_iff,
slog_attr_string_format, slog_group_fields, slog_group_examples, slog_new_logger_fields,
slog_enabled_iff, slog_with_attrs_fields, slog_with_group_first, slog_with_group_nested,
slog_with_group_empty, slog_new_record_fields, slog_record_add_fields, slog_record_num_attrs_add, slog_record_clone_attrs,
slog_apply_attr_context_fields, slog_json_escape_empty, slog_json_escape_examples,
slog_json_escape_control_examples, slog_record_json_empty_example,
slog_record_json_numeric_quoted_example, slog_record_json_escape_example,
slog_numeric_kind_examples, slog_kind_name_examples, slog_text_line_empty,
slog_text_line_group_example, slog_json_line_group_example, slog_json_line_applies_group_prefix,
slog_discard_enabled_false, any_level_enabled_iff, slog_multi_enabled_iff,
slog_multi_enabled_examples, slog_level_marshal_text_roundtrip,
slog_level_marshal_json_roundtrip, slog_level_unmarshal_json_numeric_examples,
slog_level_var_unmarshal_ok, slog_level_var_unmarshal_error, slog_level_append_text

### `stdlib/platform/os/syscall.x` — namespace `Syscall` (43 theorems)
Modeled: argument escaping (`escape_arg` special chars, slash doubling, quoting), NUL-rejecting byte slice and UTF-16 conversion helpers, `ntohs`, epoch/filetime/timespec/timeval conversions and roundtrips, normalized nanosecond-to-timeval conversion (negative remainder adjustment and microsecond rounding), errno predicates/messages (including interrupted/would-block/io-failure/invalid-input/out-of-range mappings and additional errno error texts), signal-string mapping (signals 1..31), DLL error formatting/unwrap, wait-status stubs.
Key laws: escape empty/plain/quoted/examples; byte-slice NUL rejection/acceptance/examples; `ntohs` examples/bounds; nsec-to-filetime roundtrip/example; nsec-to-timespec roundtrip/examples; timeval nanoseconds equality; normalized negative/positive timeval examples (`-2000 -> (-1, 999998)`, `-1500/-1000 -> (-1, 999999)`, `-1 -> (0, 0)`); errno-is per-kind iff and other false, extended-kind examples; timeout/temporary iff and timeout implies temporary; errno predicate examples; signal names/examples including 16..31 and unknown-range; UTF-16 NUL termination fuel/examples, from-string NUL rejection/acceptance/examples, string-to-UTF16 examples; errno-error base and extended examples; DLL error message/interpolation and unwrap fields; wait-status stub contracts.
Gaps / assumptions: actual OS ABI values beyond the modeled constants, real syscall handles, complete Windows NTSTATUS/errno tables, non-BMP locale encoding details, and runtime process/wait behavior are abstracted. `syscall_nsec_to_timeval` now normalizes `nsec % 1e9` before rounding microseconds and carrying `usec >= 1e6` into seconds; UTF-16 lone surrogates still model replacement 65533 at the scalar-code level. `syscall_errno_is` adds interrupted/would_block/io_failure/invalid_input/out_of_range branches, `syscall_errno_error` adds TIMEDOUT/EAGAIN/EIO/ENOSPC/EPIPE/ENOMEM/EMFILE/EBADF/ENOTDIR/EISDIR/ENAMETOOLONG/ERANGE/EOVERFLOW/unsupported texts, and `syscall_signal_string` covers 16..31; the tables remain modeled only for constants present in source.
Theorems: any_char_true_iff, any_char_false_iff, syscall_escape_arg_empty, syscall_escape_arg_plain,
syscall_escape_arg_quoted, syscall_escape_arg_examples, syscall_byte_slice_rejects_nul,
syscall_byte_slice_accepts_no_nul, syscall_byte_slice_examples, syscall_ntohs_examples,
syscall_ntohs_bounds, syscall_nsec_to_filetime_roundtrip, syscall_nsec_to_filetime_example,
syscall_nsec_to_timespec_roundtrip, syscall_nsec_to_timespec_examples,
syscall_timeval_nanoseconds_eq, syscall_nsec_to_timeval_examples,
syscall_nsec_to_timeval_normalized_examples, syscall_errno_is_permission_iff,
syscall_errno_is_exists_iff, syscall_errno_is_not_found_iff, syscall_errno_is_unsupported_iff,
syscall_errno_is_extended_examples, syscall_errno_is_other_false, syscall_errno_timeout_iff,
syscall_errno_timeout_temporary, syscall_errno_temporary_iff, syscall_errno_predicates_examples,
syscall_signal_string_examples, syscall_signal_string_unknown, syscall_utf16_to_string_nul_fuel,
syscall_utf16_to_string_nul, syscall_utf16_to_string_examples,
syscall_utf16_from_string_rejects_nul, syscall_utf16_from_string_accepts,
syscall_utf16_from_string_examples, syscall_string_to_utf16_model_examples,
syscall_errno_error_examples, syscall_errno_error_extended_examples, syscall_dll_error_error_msg,
syscall_dll_error_error_errno, syscall_dll_error_unwrap_fields, syscall_wait_status_stub_contracts

### `stdlib/platform/os/winffi.x` — namespace `Winffi` (17 theorems)
Modeled: FFI int/unit result decoding with `status == 0` success, load/load-current/lookup/lookup-ordinal/close/callback/release contracts, and `winffiCallModel` dispatch for 0..8 arguments.
Key laws: int/unit success iff status 0 and failure kind mapping; load success/failure and load-current delegates empty path; lookup/lookup-ordinal success and failure; close/callback/release success; callback/release failure; call supports 0..8 arguments and rejects >8 with failure; argument-dispatch examples.
Gaps / assumptions: actual native loading/symbol resolution/Windows ABI/memory allocation and callback lifetime are runtime effects; dereferencing native pointers and OS allocation are abstracted, while little-endian `mem_read_u16/u32/u64`, `mem_write_u16/u32/u64`, bulk `mem_copy`/`mem_set` byte models, and zeroed-allocation result shape are modeled in `TimeOsFull` below. The source's `status == 0` convention is opposite the usual positive-error convention and is modeled explicitly.
Theorems: winffi_int_result_success, winffi_int_result_failure, winffi_unit_result_success,
winffi_unit_result_failure, winffi_load_success, winffi_load_failure, winffi_load_current_delegates,
winffi_lookup_success, winffi_lookup_ordinal_success, winffi_lookup_failure, winffi_close_success,
winffi_close_failure, winffi_callback_success, winffi_callback_release_failure,
winffi_call_supported, winffi_call_too_many, winffi_call_examples

### `stdlib/platform/os/user.x` — namespace `User` (23 theorems)
Modeled: `User`/`Group` records, environment-based current username/home selection (Windows/non-Windows precedence with nonempty checks and fallback), `userCurrent`, `userLookup`, `userLookupId`, `userLookupGroup` (matching current gid name), `userLookupGroupId`, and `userGroupIds` merge behavior.
Key laws: Windows nonempty `USERNAME` early return, empty `USERNAME` falls back to nonempty `USER`/`USERNAME`; non-Windows `USER` nonempty preference then `USERNAME` fallback only when nonempty; home examples; current error on empty username and ok record fields; lookup error propagation/match/mismatch; lookup-id match/mismatch; group lookup matches current nonempty gid name and returns `not_found` for unknown names; group-id match/mismatch; group-ids empty-gid, membership, and length bound.
Gaps / assumptions: actual account/group database files, UID/GID values, platform runtime `os.is_windows`, and environment lookup are abstracted. The abstract `userLookup`/`userLookupGroup` current-path models retain the current-gid behavior and fallback; source now reads and parses `/etc/passwd` and `/etc/group` text, and those line/text parsers, lookups, and member-based group-id extraction are modeled in `TimeOsFull` below (file reading and Windows skip remain runtime effects). `user_group_ids` appends the account gid if nonempty and not already present.
Theorems: user_current_username_windows_early, user_current_username_windows_empty,
user_current_username_windows_empty_falls_back, user_current_username_nonwindows_user,
user_current_username_fallback_username, user_current_username_empty,
user_current_username_empty_username_value, user_current_home_examples, user_current_model_empty,
user_current_model_ok, user_lookup_error_propagates, user_lookup_match, user_lookup_mismatch,
user_lookup_id_match, user_lookup_id_mismatch, user_lookup_group_match,
user_lookup_group_error_kind, user_lookup_group_unavailable, user_lookup_group_id_match,
user_lookup_group_id_mismatch, user_group_ids_empty_gid, user_group_ids_membership,
user_group_ids_length_bound

### `stdlib/platform/time/*.x` + `stdlib/platform/os/*.x` full-pass helpers — namespace `TimeOsFull` (66 theorems)
Modeled: `time.x` civil-from-days inverse (`civilFromDays`) and `fromUnixSecondsModel` (nanosecond/offset bounds and pure civil conversion); strict RFC3339 wrapper (`parseRfc3339Model`, rejecting `|offset| > 86399` while `parseIso8601` still accepts `±24:00`); RFC 2822 zone-token parser (numeric `±HHMM`/`±HH:MM`/`±HHMMSS`, named zones, military letters), RFC 2822 formatter and token-level parser (optional weekday/comma, 2/4-digit year with 69 pivot, comments stripped, time/zone validation); timex checked neg/abs/from-nanos/div-duration floor/ceil; time_ext `offsetTextSecondsModel`, layout offset parser (colon/optional minutes/seconds/`Z`), fractional-second parser and fraction-run detector; transition offset fold (`offsetAtModel`) and DST-aware `datetimeInModel`; `load_location` name/alias/path validation model; ctime `strptime` format expansion (`%F/%T/%X/%R/%D/%x/%r/%c/%h/%n/%t`, E/O modifiers), `%z` offset scanner, trailing newline strip, token-level asctime parser; flagmore boolean value parsing, inline `=` splitting, flag-spec validation, long/short lookup, and default-option insertion; logging `level_from_code` and abstract float-field wrapper; slog attr/value/accessors, timestamp-presence/PC setters, level-var marshal/unmarshal JSON, and replace-attr callback behavior; user passwd/group line/text parsing, CRLF handling, lookup by name/id, member-based group-id extraction; winffi little-endian u16/u32/u64 read/write models, bulk memory set/copy byte models, zeroed-allocation result shape; quick config constructors/fields and scale max-count interaction.
Key laws: civil inverse roundtrip on epoch/negative/leap/century samples; `from_unix_seconds` boundary/epoch/negative/offset examples and rejection laws; RFC3339 strict bound and error propagation; zone-token examples; RFC2822 format/parse examples and invalid/comments cases; timex checked examples and division floor/ceil relation; offset-text/layout-offset/layout-fraction/has-fraction examples; transition lookup/DST examples and error propagation; strptime expansion/offset/error/asctime examples; flagmore bool/split/validation/lookup/default examples; logging level mapping/field wrapper; slog accessors/level-var roundtrip/replace-attr none/identity/drop laws; load-location validation examples; user passwd/group parse/find/group-id/comment laws; winffi roundtrip/endianness/length/set/copy/alloc-zero examples; quick config field/max-count examples.
Gaps / assumptions: the RFC2822 parser is token-level and abstracts exact source error messages; `parseIso8601`/RFC3339 rely on the existing ISO model; duration parser body is not modeled beyond tests; time_ext TZif binary parsing/filesystem probing and the full Go-style layout interpreter/parser body are not modeled line-by-line (only offset/fraction/has-fraction helpers and transition-offset/name pieces); ctime strptime's full conversion/date-default loop and `mktime_local` fixed-point runtime timezone conversion are not modeled line-by-line; flagmore full parser state machine/custom Value calls/usage printing are not modeled beyond helper laws and tests; user file reads/Windows skip/env fallback and winffi native pointer/memory effects are abstracted; slog timestamps are abstracted to presence booleans in the existing `SlogRecord` model; floating-point timex conversions remain abstracted.
Theorems: civil_from_days_roundtrip_samples, from_unix_seconds_examples, from_unix_seconds_rejects_nanos,
from_unix_seconds_rejects_offset, parse_rfc3339_examples, parse_rfc3339_iso8601_boundary,
parse_rfc3339_preserves_errors, zone_token_examples, format_rfc2822_examples, split_colon_model_examples,
parse_rfc2822_model_examples, parse_rfc2822_model_comment_example, parse_rfc2822_model_error_examples,
timex_checked_neg_examples, timex_checked_abs_examples, timex_checked_from_nanos_examples,
timex_checked_div_duration_examples, timex_checked_div_floor_ceil_relation,
offset_text_seconds_examples, layout_parse_offset_examples, layout_parse_offset_boundary_examples,
layout_parse_offset_invalid_examples, layout_parse_fraction_examples, layout_has_fraction_examples,
offset_at_transitions_examples, datetime_in_dst_examples, datetime_in_invalid_propagates,
strptime_expand_examples, strptime_expand_modifier_examples, ctime_scan_offset_examples,
ctime_scan_offset_error_examples, strip_trailing_newline_examples, parse_asctime_model_examples,
parse_asctime_model_errors, flagmore_bool_value_examples, flagmore_split_inline_examples,
flagmore_valid_spec_examples, flagmore_find_examples, flagmore_default_options_examples,
logging_level_from_code_examples, logging_field_float_model_fields, slog_accessor_examples,
slog_record_timestamp_pc_fields, slog_level_var_marshal_json_roundtrip,
slog_level_var_unmarshal_json_error, slog_replace_attr_none_preserves,
slog_replace_attr_identity_preserves, slog_replace_attr_drop_all_empty,
load_location_name_examples, load_location_name_errors, parse_passwd_line_examples,
parse_group_line_examples, parse_passwd_text_examples, parse_group_text_examples,
find_user_group_text_examples, group_ids_from_text_examples, parse_passwd_line_comment,
parse_group_line_comment, winffi_write_lengths, winffi_le_roundtrip_examples,
winffi_mem_set_examples, winffi_mem_copy_examples, winffi_mem_alloc_zeroed_examples,
quick_config_with_scale_fields, quick_config_with_values_fields,
quick_config_scale_max_count_examples

### Later full-pass models — namespace `PlatformDeep` (99 theorems)

Added after the 627 base theorems; all definitions live in `namespace PlatformDeep` at the end of `StdlibPlatformFS.lean` (helpers are private to that namespace, except shared root `Str`, `Res`, `charCodes`, `splitOnChar`, etc.).

- **TZif binary parser** (`time_ext_load_location_from_tzdata`, 12 theorems): `tzifByte`, `tzifMagicOk`, `tzifReadU32/I32/I64`, `TzifHeader`, `tzifHeaderAt`, `tzifIsV2Version`, `tzifV1SizeNat`, `tzifNeededNat`, `tzifCountsValid`, `TzifLayout`, `tzifResolveLayout`, `TzifType`, `tzifTypeAt`, `tzifTypes`, `tzifTransitionTime`, `tzifTransitionsFuel`, `TzifParsed`, `loadTzifModel`. Theorems: `tzif_magic_ok_examples`, `tzif_read_i64_bounds`, `tzif_read_i64_examples`, `tzif_counts_valid_examples`, `tzif_v1_size_examples`, `tzif_types_length`, `tzif_transitions_ok_example`, `tzif_transitions_bad_index_example`, `load_tzif_too_short_rejects`, `load_tzif_bad_magic_rejects`, `tzif_v1_minimal_length`, `load_tzif_v1_example`.
  Gaps: v1-only TZif parsing is modeled; v2/v3 64-bit transition tables, leap-second tables, POSIX TZ footer strings, and real filesystem probing are outside the model.
- **Go-style time layout lexer/formatter** (`time_ext_format_layout`, 4 theorems): `LayoutTok`, `layoutMatch`, `layoutStep`, `layoutLexFuel`, `layoutLex`, `layoutTokensText`, `hour12Of`, `renderLayoutTok`, `layoutRender`, `formatLayoutModel`. Theorems: `layout_lex_examples`, `layout_lex_roundtrip_lit_examples`, `format_layout_examples`, `layout_lex_lit_only`.
  Gaps: not a proof that every layout token reconstructs byte-for-byte; only the lexed literal round-trip and concrete examples are proved. Fractional seconds are modeled via `isFracStart`/`fracAt`; zone offsets and numeric layouts are concrete examples.
- **Go-style layout parser** (`time_ext_parse_layout`, 13 theorems): `layoutScanDigitsFuel/Model`, `LayoutParseState`, `skipSpacesFuel/Model` (bounds and stabilization lemmas `skip_spaces_le_length`, `skip_spaces_ge_start`, `skip_spaces_fuel_eq_of_ge`, `skip_spaces_model_bounds`, `skip_spaces_model_eq_of_ge`), `parseNamedLayout`, `alphaTokenModel`, `layoutMonthNameModel`, `applyLayoutTok`, `applySecondWithNext`, `layoutParseTokens`, `layoutFinalize`, `parseLayoutModel`. Theorems: `layout_scan_digits_examples`, `skip_spaces_examples`, `skip_spaces_le_length`, `skip_spaces_ge_start`, `skip_spaces_fuel_eq_of_ge`, `skip_spaces_model_bounds`, `skip_spaces_model_eq_of_ge`, `layout_month_name_examples`, `alpha_token_examples`, `parse_layout_examples`, `parse_layout_time_examples`, `parse_layout_year_example`, `parse_layout_error_examples`.
  Gaps: parser model is exercised by concrete examples and whitespace lemmas; a full round-trip theorem between `formatLayoutModel` and `parseLayoutModel` on all layouts is not proved.
- **ctime strptime conversion loops** (`ctime_strptime`, 8 theorems): `ctimeScanDigitsFuel`, `ctimeScanDigitsModel`, `ctimeScanSignedDigitsModel`, `ctimeScanWeekdayModel`, `StrpField`, `applyStrpField`, `strpReadField`, `strpLoopFuel`, `strpInitState`, `ctimeStrptimeModel`. Theorems: `ctime_scan_digits_examples`, `ctime_scan_signed_examples`, `ctime_scan_weekday_examples`, `ctime_strptime_examples`, `ctime_strptime_time_examples`, `ctime_strptime_errors`, `layout_finalize_yday_example`, `ctime_strftime_strptime_roundtrip_sample`.
  Gaps: modeled on a few formats/fields with fuel; arbitrary format expansion and all leap/year edge combinations are not proved.
- **Complete ctime strftime v2 spec table including `%V`/`%G`/`%g`** (3 theorems): `ctimeSpecFull`, `ctimeStrftimeFuelFull`, `ctimeStrftimeFull`; `ctime_spec_full_examples`, `ctime_strftime_full_unknown_spec`, `ctime_strftime_full_matches_old_on_known_specs`.
  Gaps: the spec table's `%V`/`%G`/`%g` are modeled in the full table; equivalence to the older table is proved only on known specs as named.
- **flagmore full parser state machine** (`flagmore_parse_impl`, 10 theorems): `FMFlag`, `FMOption`, `FMResult`, `fmSpecOf`, `fmNameValid`, `fmShortValid`, `fmUnique`, `fmValidate`, `fmOkSetter`, `fmFindLong`, `fmFindShort`, `fmReplaceOption`, `fmUpsertOption`, `fmApplyFlag`, `fmParseNamed`, `fmValueIndexOf`, `fmClusterCheck`, `fmApplyClusterEnd`, `fmAddDefaults`, `fmClusterStep`, `fmParseCluster`, `fmParseImplFuel`, `fmParseImpl`. Theorems: `fm_validate_examples`, `fm_apply_flag_replaces_existing`, `fm_apply_flag_appends_new`, `fm_apply_flag_setter_error_propagates`, `fm_apply_flag_bool_error_examples`, `fm_validate_stops_on_duplicate`, `fm_parse_gnu_example`, `fm_parse_go_stop_example`, `fm_parse_terminator_example`, `fm_parse_cluster_example`.
  Gaps: flag validation and option apply laws are proved; parser coverage is by representative GNU/Go/terminator/cluster examples rather than a universal parse-with-defaults theorem.
- **path.x lexical normalization / list splitting / glob / volume / relative** (12 theorems): `pathIsSep`, `isAsciiLetterC`, `pathSepChar`, `pathJoin2`, `pathJoinListStyle`, `splitOnChar`, `pathSplitListStyle`, `pathRootLengthStyle`, `foldAsciiCase`, `pathComponentEqual`, `cleanSegmentsStyle`, `cleanStyle`, `nextStar`, `pathMatchFuel`, `pathMatchStyle`, `pathVolumeNameStyle`. Theorems: `path_join_list_single`, `path_join_list_examples`, `path_split_list_empty`, `path_root_length_examples`, `path_root_length_examples2`, `path_component_equal_refl`, `path_component_equal_windows_case_examples`, `clean_style_empty`, `clean_style_examples`, `clean_style_dot_examples`, `path_match_examples`, `path_volume_name_examples`.
  Gaps: representative examples plus reflexivity/length lemmas; universal clean/join/glob canonicalization laws and Windows drive-relative edge cases are not proved.
- **filesystem walk, remove-all, and file mode bits** (6 theorems): `fsJoin`, `justChildren`, `fsIsDirIn`, `fsWalkFuel`, `fsWalkSimple`, `fsWalkFixture`, `fsModePred`, `fstestIsDirEntry`, `fstestIsSymlinkEntry`, `absPathModel`, `fsTempNames`. Theorems: `fs_walk_step_example`, `just_children_examples`, `fstest_mode_predicates_examples`, `fstest_mode_predicates_complement`, `abs_path_model_examples`, `fs_temp_names_examples`.
  Gaps: walk/remove-all and random temp names are modeled on fixtures; actual directory I/O and full remove-all error propagation are runtime contracts.
- **process.x env parsing, exec lookup, shell/wait, command composition** (11 theorems): `EnvEntry`, `splitEqGo` (`split_eq_go_append` proving exact parse of `name "=" value` with no `=` in name), `parseEnvEntry`, `clearEnvModel`, `environFromMap`, `processPathCandidates`, `processWhichInFull`, `processShellModel`, `execWaitModel`, `execOutputModel`. Theorems: `split_eq_go_append`, `parse_env_entry_roundtrip`, `parse_env_entry_examples`, `clear_env_model_examples`, `environ_from_map_roundtrip`, `process_path_candidates_examples`, `process_which_in_full_examples`, `process_shell_model_examples`, `exec_wait_model_examples`, `exec_output_model_propagates`, `exec_output_model_success`.
  Gaps: shadowed environment names are not modeled; process spawn and OS lookup abstractions remain contracts.
- **osx.x hostname/env expansion and user.x passwd/group parsing** (9 theorems): `OsEnv`, `pickNonEmptyOpt`, `osxHostnameModel`, `osxUserHomeModel`, `OsPlatformEnv`, `joinElem`, `osxUserCacheDirModel`, `osxUserConfigDirModel`, `osxExpandFuelM`, `osxExpandM`, `stripCR`, `splitLinesCR`, `parsePasswdLines`, `parseGroupLines`, `groupLineMemberGid`, `groupIdsFromTextModel2`, `userLookupGroupFull`. Theorems: `osx_hostname_examples`, `osx_user_home_examples`, `osx_user_cache_examples`, `osx_user_config_examples`, `osx_expand_model_examples`, `parse_passwd_lines_examples`, `parse_group_lines_examples`, `group_ids_from_text_examples2`, `user_lookup_group_full_examples`.
  Gaps: only concrete fixture examples; `/etc/passwd`/`/etc/group` line variations beyond the fixtures remain untested in Lean; env expansion is bounded fuel examples.
- **syscall env/errno/signal mapping, slog/logging escapes and structure** (11 theorems): `errnoKindOf`, `errnoMessageModel`, `signalNameModel`, `logMessageWithFieldsM`, `reflectKindString`, `reflectQuoteEscapes`. Theorems: `errno_kind_examples`, `errno_message_examples`, `signal_name_examples`, `slog_json_escape_plain_roundtrip` (characterized escaping of printable text), `slog_json_escape_plain_example`, `slog_record_json_numeric_and_string_examples`, `log_message_fields_render_example`, `log_message_invalid_field_errors`, `quick_values_nested_text_example`, `reflect_kind_examples`, `reflect_quote_example`.
  Gaps: errno/signal tables cover only modeled constants; reflection quote escaping is example-based; runtime formatting of floats/structs remains unmodeled.

## Honest gaps (cross-cutting)

- Runtime OS primitives (`_runtime_fs_*`, `_runtime_process_*`, `_runtime_pty_*`, `_runtime_ffi_*`, `_runtime_filelock_*`, clocks, environment, signals, CPU timer) are modeled as documented status/payload contracts or abstract state, not as executable syscalls. Roundtrip and bounds proofs apply only under the stated model conventions (ASCII/byte strings, explicit integer ranges, fuel bounds).
- Full UTF-8/UTF-16 conversion and Unicode case folding are out of scope; conversions operate on `List Nat` scalar/byte values, with NUL/surrogate behavior proved only on the modeled domains.
- Floating-point formatting/rounding (timex float duration conversions, quick `max_count_scale` fractional truncation) remains unformalized. The full Go-style layout interpreter/parser and the full `ctime_strptime` conversion loop are not modeled line-by-line; helper models in `TimeOsFull` cover layout offset/fraction parsing, zone transition offsets/`datetime_in`, format expansion, `%z` scanning, and token-level RFC2822/asctime parsing.
- Parser completeness for ISO-8601 is limited to the modeled forms (fractional seconds, `Z`/`±HH:MM`/`±HH:MM:SS`, and `±24:00`); strict RFC3339 rejects magnitudes over 86399 in `TimeOsFull`. RFC2822 parsing is modeled at token level (weekday/day/month/2-or-4-digit year/time/zone with comments stripped). Exotic ISO forms, RFC2822 folding/obs syntax, and leap-second handling remain outside the proved fragment. `timeFloorModM` models `time_floor_mod` for positive divisors (equal to floor modulo) and the source's single-correction quirk for non-positive divisors.
- File-system/glob matching supports only the `*`/`?` segment algorithm; wildcard classes/escapes, real directory traversal, symlink cycles and the depth-40 resolver cut-off, and OS metadata mutation are not modeled. `/etc/passwd`/`/etc/group` reading, TZif binary files, and timezone database probing are runtime filesystem effects abstracted by text/name models.
- Process/PTY/FFI models prove dispatch, validation, formatting, error classification, and state-update laws, not kernel execution, scheduling, signal delivery semantics beyond the dispatch mapping, handle ownership, native pointer dereferencing, or memory safety of native calls.
- Environment/account database lookups are abstract; `exec_ext_cmd_environ`'s compatibility wrapper still maps inherited-environment errors to `[]` (the result-returning helper exposes them); `user_lookup`/`user_lookup_group` current-path abstractions remain separate from the modeled passwd/group text parsers.
- Several source quirks remain intentionally mirrored: `flagx_getter_string` and `quick_any_text` `{expr}` interpolation, `user_group_ids` gid append, `slog_record_json` unquoted numeric kinds, `syscall_wait_status_*` stubs, and `time_floor_mod` non-positive-divisor behavior.

## Source findings, fixed defects, and remaining quirks (not committed)

Fixed in this pass (with focused regressions in `test/stdlib/platform_fixes_test.x` and `test/stdlib/platform_fixes_syscall_test.x`):
- `stdlib/platform/fs/filesystem.x`: added explicit `truncate && !write` validation (`filesystem.open: truncate requires write access`) and removed the unreachable `else if not read` branch; `truncate` now requires `write` even with `append`.
- `stdlib/platform/fs/fstest.x`: aligned `fstest_has_meta` with `segment_match` (`*`/`?` only), resolved absolute symlink targets from the MapFS root, and made `fstest_handle_read`/`read_at` reject negative counts as `invalid_input`.
- `stdlib/platform/time/time.x`: fixed the timezone bounds check from `position + 5 > length` to `position + 6 > length`; parser now accepts optional `:SS` offset seconds and `±24:00`, matching the formatter for second-bearing offsets and offset `±86400`.
- `stdlib/platform/time/time_ext.x`: `datetime_is_zero` now requires `offset_seconds == 0`; `datetime_truncate` truncates Unix nanoseconds toward zero (`/`) rather than flooring.
- `stdlib/platform/time/timex.x`: duration constructors (`duration_new`, `duration_from_days`, `duration_from_weeks`, `duration_from_micros`) now use `math.checked_mul`/`checked_add` with overflow failure instead of unchecked intermediate multiplication.
- `stdlib/platform/process/process.x`: `process_has_path_separator` now treats `/` as a separator on Windows as well as on POSIX.
- `stdlib/platform/process/pty.x`: `pty_resize` validates rows/cols locally (negative or above platform max 32767 Windows / 65535 POSIX returns `invalid_input`).
- `stdlib/platform/process/exec_ext.x`: all six `Signal` kinds map to POSIX signal numbers and dispatch through the process-group signal primitive (Windows runtime terminates the tree); added `env_set` tracking and `cmd_environ_result` so an explicitly empty environment is preserved and inherited-environment errors are observable.
- `stdlib/platform/os/syscall.x`: `nsec_to_timeval` now normalizes negative nanoseconds before microsecond rounding and carries `usec == 1000000` into seconds, fixing `-2000 -> (-1, 999998)` and related cases.
- `stdlib/platform/os/slog.x`: `slog_apply_attr_context` now prefixes attribute keys with `prefix.`; the text handler uses the prefixed attrs without double-prefixing, and the JSON handler/line honors the group prefix.
- `stdlib/platform/os/user.x`: empty `USERNAME` on Windows no longer short-circuits fallback, all username candidates require nonempty values, and `user_lookup_group` resolves the current nonempty gid name instead of always returning unavailable.

Wave-3 formal sync (no additional source edit): modeled osstr copy/alias wrappers and the `osstr_split_at` panic contract; modeled `timeFloorModM` for negative/positive divisors; and modeled the time_ext fractional-second run/format segment helpers.

Time/OS full-pass changes (current pass; focused tests in `test/stdlib/platform_time_os_full_test.x`, plus `test/stdlib/user_test.x` and `test/stdlib/osx_more_test.x`):
- `stdlib/platform/time/time.x`: added pure `time_civil_from_days` used by `time_from_unix_seconds` (which now validates offset `±86400`), checked-overflow arithmetic in datetime-to-nanos/add/subtract/add-days, microsecond (`µs`/`μs`) duration units, RFC2822 formatting/parser (`time_parse_rfc1123` alias), strict `time_parse_rfc3339` (`|offset| <= 86399`), and RFC3339 alias `time_to_rfc3339`.
- `stdlib/platform/time/time_ext.x`: `load_location` validates names and loads TZif files from `$TZDIR`/`/usr/share/zoneinfo` on non-Windows; `datetime_in` selects transition offsets (DST-aware); added `load_location_file`, zone offset/name helpers, `offset_text_seconds`, `Z07:00:00` formatting, and the full Go-style `time_ext_parse_layout`/`time_ext_parse` plus offset/fraction helpers.
- `stdlib/platform/time/ctime.x`: added `ctime_mktime_local` fixed-point conversion (kept `ctime_mktime` offset-field compatibility), `%V`/`%G`/`%g` strftime, and `ctime_strptime`/`ctime_parse_asctime`/`ctime_parse_ctime` with format expansion and `%z` scanning.
- `stdlib/platform/time/timex.x`: added checked negation/abs/from-days/weeks/micros/nanos and checked division-duration floor/ceil plus float accessors/constructors; float mul/div now reject out-of-range results.
- `stdlib/platform/os/flagmore.x`: added full parser with flag definitions (bool/custom `FlagValue` setters), Go stop-at-first-positional and GNU interspersed modes, short clusters, `--` terminator, defaults, validation, usage errors, and `flagmore_print_defaults`.
- `stdlib/platform/os/logging.x`: escape value also escapes DEL 127 as `\u007f`; added `logging_field_float` and `logging_level_from_code`/`logging_level_from_name`.
- `stdlib/platform/os/slog.x`: empty group names now return the logger unchanged; JSON escaping handles `\b`, `\f`, controls `<32`, and DEL 127 char-by-char; added attr/value/record accessors, timestamp/PC setters, level-var JSON marshal/unmarshal, default handler options, replace-attr callback, and level-aware handlers; handler group helpers ignore empty group names.
- `stdlib/platform/os/quick.x`: added `quick_config_with_scale` and `quick_config_with_values`; `quick_max_count` applies scale only when positive (non-positive falls back to 100).
- `stdlib/platform/os/syscall.x`: extended `syscall_errno_is` (interrupted/would_block/io_failure/invalid_input/out_of_range), `syscall_errno_error` messages, and `syscall_signal_string` names 16..31.
- `stdlib/platform/os/winffi.x`: added little-endian u16/u32/u64 memory read/write, `mem_copy`, `mem_set`, and zeroed allocation wrappers.
- `stdlib/platform/os/user.x`: added `/etc/passwd`/`/etc/group` parsing/lookup helpers and text-based group-id extraction, wiring `user_lookup*`/`user_group_ids` to file fallbacks; `stdlib/platform/os/osx.x`: hostname now tries runtime hostname then env fallback, and adds macOS cache/config directories.

Remaining source notes/quirks (not fixed in this pass; no source edits beyond the above):
- `stdlib/platform/fs/fstest.x`: `iofs_norm_path` clamps leading `..` at root (differs from Go `path.Clean`); `resolve_symlinks` keeps a depth-40 cap and does not model cycles; `fstest_lstat` (lines 331-345) routes errors through `fstest_path_error` which can double-prefix messages.
- `stdlib/platform/time/time.x`: `time_valid_date` imposes no year range; `time_floor_mod` adds `b` only once (modeled exactly by `timeFloorModM` and `time_floor_mod_nonpositive_quirk`); `time_format_duration_fraction` is intended for magnitude-positive callers; `time_parse_rfc2822` is token-based with source-specific error messages that are abstracted in the Lean model.
- `stdlib/platform/time/ctime.x:31-35`: `ctime_clock` computes `(cpu_ns * 1000000) / 1000000000`, which can overflow 64-bit before division; `%C` uses truncating `/100` for negative years rather than floor; `ctime_timespec_getres` is runtime-dependent; `ctime_mktime` preserves offset-field behavior while `ctime_mktime_local` performs local-zone fixed-point conversion.
- `stdlib/platform/time/time_ext.x`: full `time_ext_parse_layout`/`time_ext_format_layout` interpreters are implemented in source and covered by tests, but Lean models only the offset/fraction/has-fraction helpers and transition-offset/`datetime_in` fragment; TZif binary parsing and filesystem probing remain runtime; `time_ext_datetime_round`/`truncate` overflow behavior is abstract; local-zone transitions are data.
- `stdlib/platform/time/timex.x`: negative durations use `duration_nanos_abs` for subsecond fields (magnitude semantics); float constructors/conversions remain unmodeled, though source rejects out-of-range float mul/div results.
- `stdlib/platform/process/process.x`: `process_which_in` depends on runtime PATHEXT/metadata probing; actual spawn/IO behavior is abstract.
- `stdlib/platform/process/pty.x`: zero dimensions remain accepted by local validation and forwarded to the runtime; actual PTY/handle behavior is runtime-specific.
- `stdlib/platform/process/exec_ext.x`: `exit_error_system_time`/`user_time` always return zero; `cmd_environ` compatibility wrapper maps inherited-environment errors to `[]`; Windows signal dispatch ignores the numeric number and terminates the tree.
- `stdlib/platform/os/flagx.x:144-150`: `flagx_getter_string` uses `"{current}"` interpolation, returning the getter value when `text_value` is empty. `flagmore.x:74-96` unquotes using the first two backticks; `flagmore_error_free` is always true even with the new parser API.
- `stdlib/platform/os/logging.x:64-123`: field-name validation accepts ASCII alnum plus `_`, `-`, `.`; `escape_value` uses `\u00xx` for controls below 32 and DEL 127.
- `stdlib/platform/os/slog.x`: `slog_with_group` returns the logger unchanged for an empty group name (fixed; nonempty names append `prefix.`); `slog_record_json` leaves int64/uint64/float64/bool unquoted; `slog_json_escape` uses char-by-char `\b`/`\f`/`\u00xx`/`\u007f` escapes; `slog_level_unmarshal_json` trims and accepts quoted names or `-4`/`0`/`4`/`8`; `slog_level_var_unmarshal_text` retains old level on error.
- `stdlib/platform/os/syscall.x`: `syscall_wait_status_*` are stubs; UTF-16 conversion maps lone surrogates to replacement 65533 and stops at NUL; errno predicates/messages and signal names cover only the modeled constants (extended in this pass).
- `stdlib/platform/os/quick.x:68-136`: `quick_any_text` `"{value}"` interpolates; `quick_max_count` uses positive float scale*100 via integer cast, defaults to 100 for zero/non-positive scale; check loops report setup failures before property failures and use iteration index+1.
- `stdlib/platform/os/osx.x:1189-1191`: `same_file` compares size, is_directory, is_file, modified only (no device/inode identity); `osx_temp_name` replaces the last `*`; `osx_syscall_error_timeout` delegates to `errorx.is_timeout`; hostname/macOS directory helpers depend on runtime environment/platform.
- `stdlib/platform/os/winffi.x:14-40`: runtime status convention is `status == 0` success (opposite of the usual positive-status convention); `winffi_call` dispatches 0..8 args and runtime-fails above 8; memory/callback implementation is abstract.
- `stdlib/platform/os/user.x`: file database reads return empty on Windows/read error; passwd/group line parsers are text models; environment/account fallback and arbitrary OS database lookups remain runtime-dependent.
