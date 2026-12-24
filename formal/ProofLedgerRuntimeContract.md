# Proof Ledger: StdlibRuntimeContract

**File:** `formal/XDesign/StdlibRuntimeContract.lean`
**Namespace:** `XDesign.Stdlib.RuntimeContract`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibRuntimeContract.lean
```
**Check result:** exit 0, no errors and no warnings.
**Checks:** 44 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, or `split_ifs`. `#print axioms` on representative theorems (`statusToKind_known_low`, `fromRuntime_statusOfKind`, `statusFromErrno_kind`, `wrapString_error_contract`, `wrapReadLine_ok_some_iff`, `andThen_aborted`, `positiveGuard_laws`) reports subsets of `[propext, Classical.choice, Quot.sound]` (four report no axioms, `wrapReadLine_ok_some_iff` reports `[propext]`, and `positiveGuard_laws` reports `[propext, Classical.choice, Quot.sound]`).

## Source under proof

The model is a contract for the runtime error/status boundary shared by the
following source locations, not a verification of the C runtime implementation:

- `stdlib/core/lang/errors.x`:
  - `ErrorKind` declaration (lines 8–21), `Error` record (23–27),
    `Option<T>` (29–32), `Result<T, E>` (34–37), `errors_new` (39–41).
  - `errors_kind_code` (65–80): `ErrorKind` constructor order encodes
    `not_found = 0` through `other = 11`.
  - `errors_kind_from_code` (82–95): exact checks for 0..10, everything else
    returns `ErrorKind.other`.
  - Status convention comment (97–98): runtime status 0 is success; recoverable
    failures carry `errors_kind_code(kind) + 1`, so every failure status is
    non-zero.
  - `errors_from_runtime` (99–101): calls
    `errors_new(kind: errors_kind_from_code(status - 1), message: message)`,
    leaving the default `code = 0`.
- `compiler/lib/runtime_source.ml`:
  - `x_builtin_fail` (3477–3483): requires a string, `fflush(stdout)`,
    `fprintf(stderr, "X runtime error: %.*s\n", ...)`, `exit(1)`, and an
    unreachable `return XV_UNIT`.
  - `x_rt_result2` (4388–4395) and `x_rt_errmsg` (4397–4399): runtime tuples
    are `(status, payload)` pairs; error payloads are strings.
  - Shared status comment and `x_rt_status_from_errno` (4401–4420): 0 is
    success; non-zero status is `ErrorKind` code plus one. The errno mapper
    returns `ENOENT -> 1`, `EACCES/EPERM -> 2`, `EEXIST -> 3`,
    `EINVAL -> 4`, `ERANGE -> 6`, `ENOSYS -> 7`, `EINTR -> 8`,
    `EAGAIN/EWOULDBLOCK -> 9`, everything else `-> 10`.
  - `x_rt_errno_error` (4422–4425), `x_ok_int` / `x_ok_unit` (4427–4428), and
    `x_raw_unsupported` (4429–4433, status 7) instantiate the same convention.
  - `x_net_status_from_code` (9693–9755) documents the same "kind code + 1"
    convention (including status 11 for `invalid_state`), but its platform
    numeric switch is not separately tabulated in this file.
- `stdlib/core/lang/testing.x`: `testing_fail` (11–13) calls
  `_runtime_fail(message)`; other assertions (15–98) route failures through
  `_runtime_fail`.
- `stdlib/platform/os/os.x`: `os_environment` (27–33) and
  `os_home_directory` (82–88) unpack `(found, value)`; `os_set_environment`
  (35–41), `os_remove_environment` (58–64), `os_current_directory` (66–72),
  `os_change_directory` (74–80), and `os_executable_path` (94–100) unpack
  `(status, payload)` and call `errors.from_runtime` on non-zero status.
- `stdlib/platform/io/io.x`: `io_read` (46–52), `io_write` (54–60),
  `io_flush` (89–95), `io_close` (97–103), and the three-tuple
  `io_read_line` (142–159); `_runtime_fail` guards in `io_buffered_reader`
  (190–199), `io_buffered_read` (201–204), and `io_buffered_writer`
  (276–284).
- `stdlib/platform/fs/filesystem.x`: validation and status-composed
  `filesystem_open` (38–83), `filesystem_read_bytes` (173–179),
  `filesystem_write_bytes` (193–199), `filesystem_metadata` (229–243),
  `filesystem_list_directory` (261–274), create/remove/rename wrappers
  (276–314), and handle wrappers (475–519).
- `stdlib/platform/process/process.x`: `process_run` (36–50) checks status and
  unpacks the `(kind, code, stdout, stderr)` payload, treating `kind == 1` as
  signaled and every other kind as exited; `process_shell` (232–238) is the
  other status wrapper.

## Model conventions and assumptions

- Statuses and error codes are `Int` (abstracting X `integer`, signed 64-bit).
  `statusSuccess = 0`; the twelve failure statuses are the constants
  `statusNotFound = 1` through `statusOther = 12` (`statusOfKind kind :=
  kindCode kind + 1`).
- `statusToKind` is the explicit status-domain if-chain matching
  `errors_kind_from_code(status - 1)`: statuses 1..12 map in constructor order
  to the twelve `ErrorKind` values; status 0 and every status outside 1..12
  map to `other`.  The unshifted `kindFromCode` is also included to mirror
  `errors.x:82-95`.
- Consequence of the source convention: `fromRuntime statusSuccess message`
  has kind `other` because `errors_kind_from_code(-1)` is `other`.  All
  wrappers guard `status == 0` before calling `fromRuntime`; this edge case is
  recorded by `fromRuntime_zero` rather than hidden.
- `fromRuntime status message` returns an `Error` with kind
  `statusToKind status`, message equal to `message`, and `code = 0`.
- `ErrnoClass` abstracts the named errno branches of
  `x_rt_status_from_errno`; `statusFromErrno` reproduces its exact status
  table, and `errnoKind` is the kind each status should decode to.  The
  platform-specific numeric errno macros and `#ifdef ENOSYS/EAGAIN/EWOULDBLOCK`
  availability are abstracted, not assumed.
- `(found, value)` is modelled by `unpackFound found value`, i.e.
  `if found then some value else none`.
- `(status, payload)` is modelled by the generic `wrapStatus ok err status
  payload`: success yields `Result.ok (ok payload)`, failure yields
  `Result.error (fromRuntime status (err payload))`.  `wrapUnit` specializes
  to unit-returning calls using the payload as error message; `wrapString`
  specializes to payload-as-value string calls.  Bytes-valued wrappers use
  the generic `wrapStatus` with an appropriate carrier/decoder.
- `composeValidation check runtimeResult` models validation-first wrappers
  (`filesystem_open`): a validation error wins and the runtime result is not
  observed; a successful validation defers to the runtime result.
- `wrapReadLine` models `io_read_line`'s `(status, has_line, data)` tuple with
  `bytes.to_string` abstracted as a conversion callback
  `convert : String -> Result String Error`.  A non-zero status wins, then
  `has_line = false` yields `ok none`, otherwise conversion success yields
  `ok (some text)` and conversion errors propagate unchanged.
- `ProcessStatus` / `decodeProcessStatus` model the payload unpacking of
  `process_run`: only `kind = 1` produces `signaled code`; every other kind
  produces `exited code`.
- `RuntimeOutcome α` is either `.returned value` or `.aborted message`.
  `runtimeFail` is always `.aborted`; `andThen` sequences actions and
  short-circuits on an abort; `positiveGuard` models the
  `capacity <= 0`/`max_bytes <= 0` guards that call `_runtime_fail`; and
  `testingFail` models `testing_fail`'s call to `_runtime_fail`.
- Existing proofs are not duplicated: pure `Result`/`Option` combinators and
  `kind_code`/`kind_from_code` round trips are in `XDesign.Stdlib.Errors`,
  assertion outcomes in `XDesign.Stdlib.Testing`, environment lookup in
  `XDesign.Stdlib.OS`, and generic `statusResult`/`runtimeErrKind` helpers in
  `XDesign.Stdlib.IOFSMore`.  Note that the older `runtimeErrKind` helper maps
  every positive status to `(status - 1).toNat`, whereas this file implements
  the source's `errors_kind_from_code` clamp: only 1..12 decode distinctly and
  statuses above 12 map to `other` (`statusToKind_outside`,
  `statusOfKind_statusToKind`).

## Status, errno, and kind tables

| Status | Constant | `statusToKind` |
| --- | --- | --- |
| 0 | `statusSuccess` (success) | `other` if passed to `fromRuntime` |
| 1 | `statusNotFound` | `not_found` |
| 2 | `statusPermissionDenied` | `permission_denied` |
| 3 | `statusAlreadyExists` | `already_exists` |
| 4 | `statusInvalidInput` | `invalid_input` |
| 5 | `statusInvalidData` | `invalid_data` |
| 6 | `statusOutOfRange` | `out_of_range` |
| 7 | `statusUnsupported` | `unsupported` |
| 8 | `statusInterrupted` | `interrupted` |
| 9 | `statusWouldBlock` | `would_block` |
| 10 | `statusIoFailure` | `io_failure` |
| 11 | `statusInvalidState` | `invalid_state` |
| 12 | `statusOther` | `other` |
| other | outside 1..12 | `other` |

`statusFromErrno` (`runtime_source.ml:4403-4420`): `enoent -> 1`
(`not_found`), `eacces/eperm -> 2` (`permission_denied`), `eexist -> 3`
(`already_exists`), `einval -> 4` (`invalid_input`), `erange -> 6`
(`out_of_range`), `enosys -> 7` (`unsupported`), `eintr -> 8`
(`interrupted`), `eagain/ewouldblock -> 9` (`would_block`), `other -> 10`
(`io_failure`).

## Theorem list (44)

**Status mapping (9):** `statusToKind_known_low`, `statusToKind_known_high`,
`statusToKind_zero`, `statusToKind_outside`, `statusToKind_statusOfKind`,
`statusOfKind_statusToKind`, `statusOfKind_range`, `statusOfKind_injective`,
`statusToKind_injective_on_failures`.

**`errors.from_runtime` contract (5):** `fromRuntime_kind`,
`fromRuntime_message`, `fromRuntime_code`, `fromRuntime_statusOfKind`,
`fromRuntime_zero`.

**Runtime errno mapper (3):** `statusFromErrno_table`,
`statusFromErrno_range`, `statusFromErrno_kind`.

**`(found, value)` Option unpacking (5):** `unpackFound_true`,
`unpackFound_false`, `unpackFound_eq_some_iff`, `unpackFound_eq_none_iff`,
`unpackFound_isSome`.

**`(status, payload)` Result wrappers (7):** `wrapStatus_ok_value`,
`wrapStatus_ok_iff`, `wrapStatus_error_eq`, `wrapUnit_ok_iff`,
`wrapUnit_error_contract`, `wrapString_eq_ok_iff`,
`wrapString_error_contract`.

**Validation, read-line, and process wrappers (9):**
`composeValidation_error`, `composeValidation_ok`,
`wrapReadLine_status_error`, `wrapReadLine_eof_none`,
`wrapReadLine_convert_ok`, `wrapReadLine_convert_error`,
`wrapReadLine_ok_some_iff`, `decodeProcessStatus_kind_one`,
`decodeProcessStatus_not_one`.

**`_runtime_fail` abort outcome (6):** `runtimeFail_never_returned`,
`andThen_returned`, `andThen_aborted`, `andThen_assoc`,
`positiveGuard_laws`, `testingFail_aborts`.

## Key laws

- **Known statuses and ranges:** `statusToKind_known_low` and
  `statusToKind_known_high` give the exact 1..12 table;
  `statusToKind_zero` and `statusToKind_outside` show every other status maps
  to `other`; `statusOfKind_range` bounds every failure status to 1..12.
- **Round trips and injectivity:** `statusToKind_statusOfKind` recovers every
  `ErrorKind` from its failure status; `statusOfKind_statusToKind` clamps:
  `statusOfKind (statusToKind status) = status` inside 1..12 and equals
  `statusOther` outside; `statusOfKind_injective` and
  `statusToKind_injective_on_failures` give injectivity in both directions.
- **Errno mapping:** `statusFromErrno_table` is the exact eleven-branch table;
  `statusFromErrno_range` proves every mapped status lies in 1..10;
  `statusFromErrno_kind` proves `statusToKind (statusFromErrno e) = errnoKind
  e` for every errno class.
- **`fromRuntime` contract:** `fromRuntime_kind`, `fromRuntime_message`, and
  `fromRuntime_code` fix all three `Error` fields; `fromRuntime_statusOfKind`
  proves a failure status of kind `k` reconstructs kind `k` with the message
  unchanged and `code = 0`; `fromRuntime_zero` records the success-status
  decoding edge case (`other`).
- **Option unpacking:** `unpackFound_true`/`false`, the `some`/`none`
  equivalences `unpackFound_eq_some_iff`/`unpackFound_eq_none_iff`, and
  `unpackFound_isSome` show that `(found, value)` preserves the flag as
  `isSome` and discards the value on `found = false`.
- **Result wrapper equivalences:** `wrapStatus_ok_value` and
  `wrapStatus_ok_iff` show success iff `status = 0` and expose the decoded
  value; `wrapStatus_error_eq` fixes the failure branch; `wrapUnit_ok_iff` and
  `wrapUnit_error_contract` give the unit-wrapper equivalence and exact
  kind/message/code error; `wrapString_eq_ok_iff` and
  `wrapString_error_contract` give the payload-as-value equivalence and error
  contract.
- **Validation and multi-field wrappers:** `composeValidation_error` shows a
  validation error wins over the runtime result and `composeValidation_ok`
  defers to it; `wrapReadLine_status_error`, `wrapReadLine_eof_none`,
  `wrapReadLine_convert_ok`, `wrapReadLine_convert_error`, and
  `wrapReadLine_ok_some_iff` cover all three outcomes of the read-line tuple;
  `decodeProcessStatus_kind_one` and `decodeProcessStatus_not_one` cover
  process payload decoding.
- **Abort short-circuiting:** `runtimeFail_never_returned` shows an abort
  never produces `.returned`; `andThen_returned` and `andThen_aborted` show
  sequencing returns the continuation's result on success and ignores the
  continuation on abort; `andThen_assoc` gives sequencing associativity;
  `positiveGuard_laws` gives the abort/return split for non-positive and
  positive guards; `testingFail_aborts` ties `testing_fail` to an abort.

## Gaps / simplifications (honest)

- The C runtime bodies in `compiler/lib/runtime_source.ml` (and the platform
  syscall/FFI implementations they call) are not directly verified; this file
  proves properties of an abstract contract model.  The compiler/typechecker
  insertion of runtime primitives and their generated call sites are not
  modelled.
- Panic abort side effects are not modelled: `fflush(stdout)`, the stderr
  prefix `"X runtime error: "` and newline, `exit(1)` and its exit-code
  semantics, process termination, destructors/atexit/handle cleanup, and
  concurrency interaction are all absent.  `x_require_string` type-check
  panics inside `x_builtin_fail` are not modelled (messages are always
  strings in the model).  `RuntimeOutcome.aborted` records only the message.
- Allocation failure, out-of-memory handling, GC movement/suppression,
  `longjmp`/exceptions, stack overflow, C undefined behavior, and 64-bit
  overflow of status arithmetic are not modelled; Lean `Int` is unbounded.
- Dynamic payloads are simplified to uniform carriers: runtime `(status,
  payload)` tuples carry different types on success and failure (bytes or
  integers/records versus error message strings).  `wrapStatus` uses one
  carrier type with explicit `ok`/`err` projections; `wrapReadLine` uses
  `String` data with an abstract conversion callback instead of the distinct
  success-bytes/error-string carrier, and does not model byte conversion
  internals (`StdlibUtf8`/`StdlibBytes` cover those separately).
- `process_run` decoding models only the `kind == 1` signal versus exit
  mapping; stdout/stderr capture, stdin feeding, spawn failures, timeouts,
  cancellation, and full `ProcessOutput` construction are not modelled.
- The errno mapper abstracts platform numeric errno/Win32 values and
  `#ifdef` guards into `ErrnoClass`; other runtime status producers
  (`x_rt_status_from_winerror`, `x_net_status_from_code`, direct numeric
  statuses in runtime files) are not individually tabulated or proven, and
  `x_net_status_from_code` statuses 11/12 are covered only by the generic
  `statusToKind` table.  The table also does not prove that C `errno` values
  are distinct on any platform.
- Higher-level wrapper logic (`io_write_all`, `io_read_all`, `io_copy`,
  `filesystem_remove_all`, buffered read/write loops, validation flag logic in
  `filesystem_open`, etc.) is not re-proved here; several are covered by
  `StdlibIO2`, `StdlibIOFSMore`, and `StdlibPlatformFS`.  Only the shared
  status/found unpacking boundary is modelled.
- `errors_is_kind`, nonzero `Error.code` values set by other `errors.new` call
  sites, error display/formatting, and propagation through user combinators
  beyond `composeValidation` are not modelled here (`StdlibErrors` covers the
  pure `Error`/`Result` combinators).
- The model does not assert that every runtime FFI returns only known statuses
  1..12; unknown statuses are totalized to `other` by contract.  It does not
  model status values returned for unsupported platform operations beyond
  the single `x_raw_unsupported` status-7 convention.
