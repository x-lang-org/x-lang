# Proof Ledger: StdlibProcessTimeMore

**File:** `formal/XDesign/StdlibProcessTimeMore.lean`
**Namespace:** `XDesign.Stdlib.ProcessTimeMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib; imports the existing
`XDesign.StdlibPlatformFS` model for shared `Str`/`Res`/`DateTime`/`Process`
types)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibProcessTimeMore.lean
```
**Check result:** exit 0, no errors, no warnings. After integration (`import XDesign.StdlibProcessTimeMore` added to `formal/XDesign.lean`), `lake build` succeeds: `Build completed successfully (143 jobs)`.
**Checks:** 50 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or
`native_decide`; no `List.set`, `split_ifs`, deprecated `if_pos`/`if_neg`.
`#print axioms` on representative theorems
(`time_checked_add_eq_checkedAddInt`, `to_unix_nanos_checked_matches_unchecked`,
`days_from_civil_400_cycle`, `parse_duration_examples`,
`process_exit_status_laws`) reports only subsets of
`[propext, Classical.choice, Quot.sound]`. A sweep over all 50 declarations
found: 10 axiom-free, 16 only `[propext]`, 6 `[propext, Classical.choice]`, and
18 `[propext, Classical.choice, Quot.sound]`; no `sorryAx` or user axioms.

## Source under proof

- `stdlib/platform/process/process.x` (module `process`, 238 lines).
- `stdlib/platform/time/time.x` (module `time`, 1641 lines).

The earlier `formal/XDesign/StdlibPlatformFS.lean` /
`formal/ProofLedgerPlatformFS.md` already model and claim:
`TimeCore` duration/instant constructors and arithmetic, `isLeapYear`,
`daysInMonth`, `validDate`/`validTime`, `daysFromCivil`, `toUnixSeconds`,
ISO-8601 format/parse, weekday/day-of-year, duration round/truncate/string and
Unix ms/us parts; `TimeOsFull` `civilFromDays` samples, `fromUnixSecondsModel`,
RFC3339/RFC2822 formatting/parsing and zone tokens; and `Process` status/output/
command decoding, exit/signal/succeeded predicates, command builders, `which`
contracts and shell wrapper, plus `PlatformDeep` env parsing, candidate
generation and `which_in` fixtures.  This file does **not** re-claim those; it
models previously unmodelled pure functions and adds deeper universal laws:

- `time.x` lines 85-142: `time_checked_add`, `time_checked_sub`,
  `time_checked_mul` (signed 64-bit overflow guards).
- `time.x` lines 1087-1117, 1145-1181, 1119-1143, 1290-1341:
  `time_datetime_to_unix_nanoseconds`, `time_datetime_add_duration`,
  `time_datetime_add_days`, `time_datetime_compare`, `time_datetime_subtract`,
  `time_datetime_equal`, `time_datetime_before`, `time_datetime_after`, including
  their checked-overflow error paths and floor-normalised nanosecond split.
- `time.x` lines 1347-1521: full pure `time_parse_duration` control flow
  (sign, zero short-cut, 9/12-digit guards, `ns/us/µs/μs/ms/s/m/h`, fractional
  scaling, overflow checks, recursive multi-component loop).
- `time.x` lines 255-332, 1052-1078: Gregorian calendar laws built on
  `isLeapYear`, `daysInMonth`, `daysFromCivil`, `weekday`, `dayOfYear`, plus
  extended `civilFromDays` samples (leap/century/negative-year boundaries).
- `time.x` lines 621-669: `time_ascii_lower`/`time_ascii_upper`,
  `time_is_letter`, `time_is_space_char`, `time_skip_spaces`,
  `time_require_space`.
- `process.x` lines 96-134, 36-94, 136-190: exit/signal/success result algebra;
  `process_run_with_input`/`process_execute` argv/stdin/working-directory
  forwarding and `Command` builder composition; PATHEXT extension-list
  construction and ordering inside `process_which_in`.

## Model conventions and assumptions

- Strings are `Str := List Nat` of character/scalar codes and `Res α` is the
  shared `ok | err kind msg` model; error messages from source are abstracted to
  `[]`, while error kinds (`invalid_input = 3`, `out_of_range = 5`) are exact.
- X integer `/` and `%` truncate toward zero; new models call `xdiv`/`xmod`
  (`Int.tdiv`/`Int.tmod`) explicitly, and calendar laws reuse PlatformFS
  `floorDiv`/`floorMod` (`Int.fdiv`/`Int.fmod`).  `iMin`/`iMax` abbreviate
  `Timex.int64Min`/`Timex.int64Max` (`-2^63`, `2^63-1`).
- `timeCheckedAdd/Sub/Mul` mirror the source branch structure literally; the
  source assumes 64-bit inputs, so the equivalence with `Timex.checked*Int` and
  in-range boundary characterisations carry explicit input-range hypotheses.
  The unconditional `*_some_value` laws show any `some c` equals the exact
  mathematical result (they do not require input range).
- `toUnixNanosChecked` reuses `TimeCore.toUnixSeconds` and validates through it,
  then applies checked multiply by `1e9` and checked add of the nanosecond
  field; overflow produces `Res.err ekOutOfRange []`.  `datetimeSubtract`,
  `datetimeEqualModel`, `datetimeBeforeModel`, `datetimeAfterModel`,
  `datetimeCompareChecked`, `datetimeAddDuration` and `datetimeAddDays` all use
  this checked model; civil reconstruction reuses `TimeOsFull.fromUnixSecondsModel`
  and `floorSplitNanos` (floor quotient + remainder in `[0, 1e9)`).
- `parseDurationModel` is a structural-recursion port of the source `while`
  loops: `scanWholeDigits` tracks the negative accumulator, the source overflow
  flag and `has_digits`; `scanFractionDigits` caps accumulated digits at 12;
  `parseDurationUnit` checks two-character units before single-character `s/m/h`
  (including U+00B5 and U+03BC micro signs); `computeFractionNs` reproduces the
  trailing-zero reduction of unit/scale and the `MAX / fraction` guard;
  `combineDurationComponent` reproduces the separate negative/positive overflow
  checks; `parseDurationLoop` is fuel-indexed by `rest.length + 1`.  The source
  quirk `"1.s"` (dot with no fractional digits, `has_digits` already true from
  the whole part) is modelled and tested; a dot with no digits and no whole
  digits (`"."`) is rejected.
- `asciiLower`/`asciiUpper` are character maps over `Nat` scalar codes;
  `timeIsLetter`/`timeIsSpaceChar` are Boolean predicates; `timeSkipSpaces`
  returns `start + skip` on `text.drop start`; `timeRequireSpace` uses the `-1`
  sentinel as an `Int`.
- Process models keep the runtime call as the record `RunCall`
  (`program`, `arguments`, `stdin`, `workingDirectory`), so wrapper laws are
  purely about exact argv/stdin/working-directory forwarding.
  `processRunWithInputCall` takes the byte-conversion function `fromString`
  abstractly.  `processExtensions` mirrors `process_which_in`'s extension list:
  non-Windows `[""]`; Windows splits `PATHEXT` with
  `PlatformDeep.pathSplitListStyle true` (Windows `;` separator), filters empty
  entries and appends `""`; missing `PATHEXT` yields `.COM/.EXE/.BAT/.CMD` plus
  `""`.

## Theorem list (50)

**Checked integer arithmetic (15):** `time_checked_add_spec`,
`time_checked_add_eq_checkedAddInt`, `time_checked_sub_spec`,
`time_checked_sub_eq_checkedSubInt`, `time_checked_add_examples`,
`time_checked_sub_examples`, `time_checked_add_boundary_complements`,
`time_checked_mul_zero_left`, `time_checked_mul_zero_right`,
`time_checked_mul_one`, `time_checked_mul_neg_one`, `time_checked_mul_examples`,
`time_checked_add_some_value`, `time_checked_sub_some_value`,
`time_checked_mul_some_value`.

**Checked datetime conversion, ordering and addition (19):**
`to_unix_nanos_checked_invalid`, `to_unix_nanos_checked_ok`,
`to_unix_nanos_checked_overflow`, `to_unix_nanos_checked_matches_unchecked`,
`floor_split_nanos_bounds`, `floor_split_nanos_reconstruct`,
`datetime_subtract_ok_value`, `datetime_subtract_propagates_left`,
`datetime_subtract_propagates_right`, `datetime_subtract_overflow`,
`datetime_equal_iff`, `datetime_before_iff`, `datetime_after_iff`,
`datetime_compare_sign`, `datetime_compare_self_checked`,
`datetime_add_duration_zero_parts`, `datetime_add_days_equals_duration`,
`datetime_add_matches_examples`, `datetime_add_days_examples`.

**Go-style duration parser (6):** `parse_duration_empty_and_sign_errors`,
`parse_duration_zero_forms`, `parse_duration_unit_values`,
`parse_duration_examples`, `parse_duration_fraction_examples`,
`parse_duration_rejects_and_overflow`.

**Calendar / weekday laws (5):** `days_from_civil_day_step`,
`days_from_civil_400_cycle`, `days_in_month_bounds`, `weekday_day_step`,
`calendar_examples`.

**ASCII case and whitespace scanning (2):** `ascii_case_laws`,
`space_scan_laws`.

**Process result, command plumbing and PATHEXT (3):**
`process_exit_status_laws`, `process_command_plumbing_laws`,
`process_extensions_laws`.

## Key laws

- **Checked add/sub are exact within int64:** `time_checked_add_spec` and
  `time_checked_sub_spec` give the exact in-range result or `none` with the
  mathematical sum/difference outside `[iMin, iMax]`;
  `time_checked_add_eq_checkedAddInt` / `time_checked_sub_eq_checkedSubInt`
  identify them with `Timex.checkedAddInt` / `Timex.checkedSubInt` on in-range
  operands; `time_checked_add_boundary_complements` characterises `some` by the
  two inequalities.  `time_checked_add_some_value`,
  `time_checked_sub_some_value` and `time_checked_mul_some_value` extract the
  exact result value unconditionally.
- **Checked multiply basics:** zero on either side gives `some 0`, multiplying
  by `1` is identity in range, multiplying by `-1` gives `some (-a)` except
  `a = iMin` which overflows (`none`); concrete boundary examples cover overflow
  and sign combinations.
- **Nanosecond conversion:** `to_unix_nanos_checked_invalid`,
  `_overflow` and `_ok` decompose the three stages;
  `to_unix_nanos_checked_matches_unchecked` proves the checked path equals
  `toUnixSeconds * 1e9 + nanosecond` and agrees with `TimeCore.toUnixNanos` on
  in-range samples.  `floor_split_nanos_bounds` (remainder in `[0, 1e9)`) and
  `floor_split_nanos_reconstruct` (`seconds * 1e9 + remainder = ns`) establish
  the normalization used by `datetime_add_duration`.
- **Datetime order and subtraction:** `datetime_subtract_ok_value` gives
  `Duration(la - lb)` on success; the two propagation theorems preserve
  validation errors and `datetime_subtract_overflow` maps checked-subtraction
  overflow to `out_of_range`.  `datetime_equal_iff`, `datetime_before_iff`,
  `datetime_after_iff` characterise the predicates by the nanosecond values
  (`la = lb`, `d < 0`, `d > 0`) when the subtraction succeeds;
  `datetime_compare_sign` and `datetime_compare_self_checked` give comparison
  signs and reflexivity.  `datetime_add_days_equals_duration` shows
  `time_datetime_add_days` is checked day-scale multiplication followed by
  `datetimeAddDuration`; examples cover sub-second rollover, negative
  nanosecond floor, leap-day rollover, preserved offsets and day-overflow.
- **Duration parser:** empty/sign-only/bare `x`/`s` are rejected
  (`invalid_input`); `0`, `+0`, `-0`, `0s`, `000ms` all yield zero; each single
  unit `ns/us/µs/μs/ms/s/m/h` yields its exact nanosecond scale; canonical
  examples cover `300ms`, `2h45m`, `-1.5h`, `1h30m`, `+5s`; fractional examples
  cover exact fractions, 9-digit nanoseconds, truncation of a tenth digit
  (`0.0000000009s -> 0`), leading-dot input and the source quirk `1.s`;
  malformed inputs and int64 boundary overflows (`iMax` accepted, `iMax+1`
  rejected, `iMin` accepted, `iMin-1` rejected) are checked.
- **Calendar:** `days_from_civil_day_step` proves every civil day increments the
  day count by one for all `y, m, d`; `days_from_civil_400_cycle` proves the
  Gregorian 146097-day 400-year shift for all `y, m, d`;
  `days_in_month_bounds` proves `28 ≤ daysInMonth y m ≤ 31` for all inputs;
  `weekday_day_step` proves the weekday advances by one modulo 7;
  `calendar_examples` covers leap-year century rules, month lengths, epoch and
  negative day offsets, `daysFromCivil`/`civilFromDays` round-trips across leap
  days and century boundaries (1900/2000/2100, year 1), modern known weekdays
  and day-of-year values.
- **ASCII/whitespace:** `ascii_case_laws` proves length preservation,
  idempotence, upper∘lower = upper, lower∘upper = lower and concrete fold
  examples; `space_scan_laws` characterises the letter/space predicates and
  proves `timeSkipSpaces` stays in `[start, max start len]`, is idempotent, and
  matches `timeRequireSpace`'s `-1` sentinel iff the prefix lacks a space or the
  start is out of range.
- **Process:** `process_exit_status_laws` gives exact `some`/`none`
  characterisations of `process_exit_code`/`process_signal`, reconstructs status
  cases, and proves `process_succeeded` is `c == 0` for exited status and
  `false` for signaled status.  `process_command_plumbing_laws` proves
  `process_run_with_input` sets only `stdin` via `fromString`,
  `process_execute` forwards all `Command` fields, and each
  `process_command_*` builder changes only its targeted field.
  `process_extensions_laws` proves the non-Windows/Windows-default/PATHEXT
  extension lists, that every Windows PATHEXT result is a prefix of non-empty
  extensions followed by the bare `""` fallback, and that every branch ends in
  `""` and is nonempty.

## Gaps / simplifications (honest)

- Runtime FFI/OS calls are unmodelled: `_runtime_process_run`,
  `_runtime_process_shell`, `_runtime_time_monotonic_ns`,
  `_runtime_time_sleep_ns`, `_runtime_time_wall_ns`, `_runtime_time_local_parts`,
  `filesystem.metadata`, `os.environment`, `os.is_windows` and `path.split_list`
  are abstract contracts or parameters.  Actual spawning, argv passing to the
  kernel, signal delivery, clocks, sleeps, executable probing and timezone data
  are not verified.
- `process.x` has no argument quoting, parsing or splitting helper (it passes an
  explicit argument array and never invokes a shell).  Accordingly no shell
  quoting/escaping or argv-splitting function is modelled; the command plumbing
  theorems track the argv array unchanged.  `process_run_with_input`'s
  `bytes.from_string` is modelled abstractly as `fromString` (no UTF-8 or NUL
  validation here); `process_stdout_text`/`stderr_text` bytes-to-string
  conversion is not newly modelled.  `process_which_in`'s directory loop and
  metadata probing are not re-proved; only the PATHEXT extension-list
  construction and ordering are added.
- Floating-point helpers are unmodelled: `time_duration_seconds`,
  `time_monotonic_seconds`, and any IEEE-754 rounding/conversion semantics.
  Runtime clock functions `time_monotonic`, `time_since`, `time_until`,
  `time_sleep`, `time_now_utc`, `time_now_local` are not modelled; negative
  sleep rejection and wall-clock/local-time OS data remain runtime contracts.
- `time_parse_rfc2822`, `time_parse_rfc1123`, `time_parse_iso8601`,
  `time_parse_rfc3339`, `time_parse_zone_token`, month/weekday name tables,
  `time_format_rfc2822`, `time_to_iso8601`, `time_to_rfc3339` were covered (at
  varying depth) in `StdlibPlatformFS`/`TimeOsFull` and are not duplicated here.
  `time_parse_digit_run`, `time_parse_alpha_token` and
  `time_datetime_to_offset`/`time_datetime_to_unix_milliseconds` (beyond earlier
  samples), and the remaining duration total-unit conversions, are not given new
  universal laws here.
- `time_checked_mul` is proved for zero/one/negative-one, boundary examples and
  the unconditional value law, but a full characterisation
  (`some c ↔ c = a*b ∧ in-range`) for arbitrary in-range operands is not proved.
  Checked add/sub do have full in-range specifications.
- `civilFromDays ∘ daysFromCivil = id` is proved only on concrete samples; a
  universal inverse for all valid Gregorian dates and a guarantee that
  `civilFromDays` returns valid dates for all integer day counts are not
  proved.  `daysFromCivil` on months outside 1..12 is only constrained by the
  universal step/cycle laws, not by validity.
- `datetimeAddDuration`/`datetimeAddDays` correctness is proved at the
  normalized-nanosecond and wrapper level plus concrete examples; a universal
  round-trip of civic fields for all valid DateTimes is not proved (it depends on
  the general civil inverse).  Error-message strings are abstracted to `[]`;
  only error kinds are proved.
- `parseDurationModel` reproduces the parser control flow and is checked by
  concrete/examples and boundary overflows, but no universal parse-correctness
  theorem ("every accepted string denotes the exact sum of navigated units") is
  proved, and error-message ordering is abstracted to matching error kinds.  The
  model assumes mathematical `Int` arithmetic with the source's explicit int64
  guards; metadata like `has_digits` for digits beyond the 12-fraction cap is
  modelled, but internal overflow of the source's temporary `int64` values in
  every exotic branch is not exhaustively proved.
- `asciiLower`/`asciiUpper` cover ASCII letters only and leave other scalar
  codes unchanged; Unicode case folding is out of scope.  `timeSkipSpaces` uses
  `Nat` indices (negative starting positions in source `integer` are not
  modelled).
- Error-message payloads for `time_require_space` (which uses the sentinel
  `-1` rather than an error record) and all `Result.error` messages are
  abstracted; no runtime panic/abort behavior (`_runtime_fail`) is modelled.
